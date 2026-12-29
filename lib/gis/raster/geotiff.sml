(* OGC GeoTIFF 1.1 (19-008r4) and Cloud-Optimized GeoTIFF (COG) codec,
   GeoKey/CRS mapper, O(1) spatial-bbox tile reader, and PROJ shift-grid
   loader (docs/plans/lib/gis.md, M13).

   Implements: GEO_TIFF *)
structure GeoTiff :> GEO_TIFF =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure P = Proj
  structure GR = GeoRaster
  structure B = Binary
  structure BF = BinaryFloat

  datatype raster_type = PixelIsArea | PixelIsPoint

  datatype geokey_value =
      GkShort of int
    | GkDoubles of real list
    | GkAscii of string

  type geokey = {
    keyId : int,
    value : geokey_value
  }

  type rpc_model = {
    errBias : real,
    errRand : real,
    lineOffset : real,
    sampleOffset : real,
    latOffset : real,
    lonOffset : real,
    heightOffset : real,
    lineScale : real,
    sampleScale : real,
    latScale : real,
    lonScale : real,
    heightScale : real,
    lineNumCoeff : real vector,
    lineDenCoeff : real vector,
    sampleNumCoeff : real vector,
    sampleDenCoeff : real vector
  }

  type metadata = {
    width : int,
    height : int,
    bandCount : int,
    bandTypes : GR.band_type vector,
    geotransform : GR.geotransform,
    crs : C.t option,
    rasterType : raster_type,
    noData : real option,
    gdalMetadata : string option,
    rpc : rpc_model option,
    overviewCount : int
  }

  type cog_report = {
    isValid : bool,
    pageCount : int,
    isTiled : bool,
    hasOverviews : bool,
    ifdsBeforeData : bool,
    issues : string list
  }

  type write_options = {
    byteOrder : Tiff.byte_order,
    bigTiff : bool,
    compression : Tiff.compression,
    predictor : Tiff.predictor,
    tileWidth : int,
    tileHeight : int,
    rasterType : raster_type,
    overviewFactors : int list,
    gdalMetadata : string option,
    rpc : rpc_model option
  }

  (* Well-known GeoTIFF and GDAL tag numbers *)
  val tagModelPixelScale = 33550
  val tagModelTiepoint = 33922
  val tagModelTransformation = 34264
  val tagGeoKeyDirectory = 34735
  val tagGeoDoubleParams = 34736
  val tagGeoAsciiParams = 34737
  val tagGdalMetadata = 42112
  val tagGdalNodata = 42113
  val tagRpcCoefficient = 50844

  (* GeoTIFF 1.1 GeoKey IDs *)
  val gkModelType = 1024
  val gkRasterType = 1025
  val gkCitation = 1026
  val gkGeographicType = 2048
  val gkGeogCitation = 2049
  val gkGeogGeodeticDatum = 2050
  val gkGeogPrimeMeridian = 2051
  val gkGeogLinearUnits = 2052
  val gkGeogAngularUnits = 2054
  val gkGeogAngularUnitSize = 2055
  val gkGeogEllipsoid = 2056
  val gkGeogSemiMajorAxis = 2057
  val gkGeogSemiMinorAxis = 2058
  val gkGeogInvFlattening = 2059
  val gkGeogPrimeMeridianLong = 2061
  val gkGeogTowgs84 = 2062
  val gkProjectedCsType = 3072
  val gkPcsCitation = 3073
  val gkProjection = 3074
  val gkProjCoordTrans = 3075
  val gkProjLinearUnits = 3076
  val gkProjLinearUnitSize = 3077
  val gkProjStdParallel1 = 3078
  val gkProjStdParallel2 = 3079
  val gkProjNatOriginLong = 3080
  val gkProjNatOriginLat = 3081
  val gkProjFalseEasting = 3082
  val gkProjFalseNorthing = 3083
  val gkProjFalseOriginLong = 3084
  val gkProjFalseOriginLat = 3085
  val gkProjFalseOriginEasting = 3086
  val gkProjFalseOriginNorthing = 3087
  val gkProjCenterLong = 3088
  val gkProjCenterLat = 3089
  val gkProjCenterEasting = 3090
  val gkProjCenterNorthing = 3091
  val gkProjScaleAtNatOrigin = 3092
  val gkProjScaleAtCenter = 3093
  val gkProjAzimuthAngle = 3094
  val gkProjStraightVertPoleLong = 3095
  val gkProjRectifiedGridAngle = 3096

  val userDefined = 32767

  val defaultWriteOptions : write_options = {
    byteOrder = Tiff.LittleEndian,
    bigTiff = false,
    compression = Tiff.Deflate,
    predictor = Tiff.PredNone,
    tileWidth = 256,
    tileHeight = 256,
    rasterType = PixelIsArea,
    overviewFactors = [2, 4],
    gdalMetadata = NONE,
    rpc = NONE
  }

  fun wrapTiff (f : unit -> 'a) : 'a =
    f ()
    handle Tiff.TiffError {code = Tiff.LimitExceeded, message, ...} =>
             E.fail (E.LimitExceeded, message)
         | Tiff.TiffError {message, ...} =>
             E.fail (E.FormatError, message)

  fun findTag (tags : Tiff.raw_tag list, tid : int) : Tiff.raw_tag option =
    List.find (fn t => #tag t = tid) tags

  fun readAsciiTag (rt : Tiff.raw_tag) : string =
    let
      val bv = #bytes rt
      val n = Word8Vector.length bv
      fun trimEnd i =
        if i <= 0 then 0
        else if Word8Vector.sub (bv, i - 1) = 0w0 then trimEnd (i - 1)
        else i
      val len = trimEnd n
    in
      CharVector.tabulate (len, fn i => Char.chr (Word8.toInt (Word8Vector.sub (bv, i))))
    end

  fun readDoublesTag (order : Tiff.byte_order, rt : Tiff.raw_tag) : real list =
    let
      val () =
        if #fieldType rt <> 12 then
          E.failDetail (E.FormatError, "expected TIFF DOUBLE field type (12)",
            Int.toString (#fieldType rt))
        else ()
      val bv = #bytes rt
      val nBytes = Word8Vector.length bv
      val maxCnt = nBytes div 8
      val cnt = Int.min (#count rt, maxCnt)
    in
      List.tabulate (cnt, fn i => BF.getF64 order (bv, i * 8))
    end

  fun makeAsciiTag (tid : int, s : string) : Tiff.raw_tag =
    let
      val bv = Byte.stringToBytes (s ^ "\000")
    in
      {tag = tid, fieldType = 2, count = Word8Vector.length bv, bytes = bv}
    end

  fun makeShortTag (order : Tiff.byte_order, tid : int, vals : int list) : Tiff.raw_tag =
    let
      val n = List.length vals
      val arr = Word8Array.array (n * 2, 0w0)
      fun go (_, []) = ()
        | go (i, v :: vs) = (B.setU16 order (arr, i * 2, v); go (i + 1, vs))
    in
      go (0, vals);
      {tag = tid, fieldType = 3, count = n, bytes = Word8Array.vector arr}
    end

  fun makeDoubleTag (order : Tiff.byte_order, tid : int, vals : real list) : Tiff.raw_tag =
    let
      val n = List.length vals
      val arr = Word8Array.array (n * 8, 0w0)
      fun go (_, []) = ()
        | go (i, v :: vs) = (BF.setF64 order (arr, i * 8, v); go (i + 1, vs))
    in
      go (0, vals);
      {tag = tid, fieldType = 12, count = n, bytes = Word8Array.vector arr}
    end

  fun fmtReal (x : real) : string =
    let
      val y = if Real.== (x, 0.0) then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 15)) y
      val s1 = String.map (fn #"~" => #"-" | c => c) s
    in
      if String.isSuffix ".0" s1 then String.substring (s1, 0, String.size s1 - 2)
      else s1
    end

  fun parseRealStr (s : string) : real option =
    let
      val trimmed = Ascii.trim s
      val low = Ascii.toLower trimmed
    in
      if String.size trimmed = 0 orelse CharVector.exists (fn c => c = #"~") trimmed then NONE
      else if low = "nan" orelse low = "+nan" orelse low = "-nan" then SOME (0.0 / 0.0)
      else if low = "inf" orelse low = "+inf" orelse low = "infinity" orelse low = "+infinity" then
        SOME Real.posInf
      else if low = "-inf" orelse low = "-infinity" then
        SOME Real.negInf
      else
        case Real.scan Substring.getc (Substring.full trimmed) of
          SOME (v, rest) =>
            if Substring.isEmpty rest andalso Real.isFinite v then SOME v else NONE
        | NONE => NONE
    end

  (* ---- GeoKey directory decoder / encoder ---- *)

  fun decodeGeoKeys (order : Tiff.byte_order, tags : Tiff.raw_tag list) : geokey list =
    case findTag (tags, tagGeoKeyDirectory) of
      NONE => []
    | SOME dirTag =>
        let
          val () =
            if #fieldType dirTag <> 3 then
              E.fail (E.FormatError, "GeoKeyDirectoryTag must have TIFF SHORT type")
            else ()
          val bv = #bytes dirTag
          val byteLen = Word8Vector.length bv
          val () =
            if byteLen < 8 then
              E.fail (E.FormatError, "GeoKeyDirectoryTag truncated before header")
            else ()
          val nShorts = byteLen div 2
          val ver = B.getU16 order (bv, 0)
          val numKeys = B.getU16 order (bv, 6)
          val () =
            if ver <> 1 then
              E.failDetail (E.FormatError, "unsupported GeoKeyDirectory version", Int.toString ver)
            else if numKeys > 4096 then
              E.failDetail (E.LimitExceeded, "GeoKey count exceeds limit", Int.toString numKeys)
            else if 4 + numKeys * 4 > nShorts then
              E.fail (E.FormatError, "GeoKeyDirectoryTag truncated before key entries end")
            else ()
          val dblVec =
            case findTag (tags, tagGeoDoubleParams) of
              NONE => Vector.fromList []
            | SOME dt =>
                let
                  val () =
                    if #fieldType dt <> 12 then
                      E.fail (E.FormatError, "GeoDoubleParamsTag must have TIFF DOUBLE type")
                    else ()
                  val dbv = #bytes dt
                  val dlen = Word8Vector.length dbv
                  val () =
                    if dlen > 1048576 then
                      E.fail (E.LimitExceeded, "GeoDoubleParamsTag exceeds limit")
                    else ()
                in
                  Vector.tabulate (dlen div 8, fn i => BF.getF64 order (dbv, i * 8))
                end
          val asciiStr =
            case findTag (tags, tagGeoAsciiParams) of
              NONE => ""
            | SOME at =>
                let
                  val () =
                    if #fieldType at <> 2 then
                      E.fail (E.FormatError, "GeoAsciiParamsTag must have TIFF ASCII type")
                    else ()
                  val abv = #bytes at
                  val alen = Word8Vector.length abv
                  val () =
                    if alen > 1048576 then
                      E.fail (E.LimitExceeded, "GeoAsciiParamsTag exceeds limit")
                    else ()
                in
                  CharVector.tabulate (alen, fn i => Char.chr (Word8.toInt (Word8Vector.sub (abv, i))))
                end
          fun stripAsciiTail s =
            let
              val n = String.size s
              fun trim i =
                if i <= 0 then 0
                else
                  let val c = String.sub (s, i - 1) in
                    if c = #"\000" orelse c = #"|" then trim (i - 1)
                    else i
                  end
            in
              String.substring (s, 0, trim n)
            end
          fun readKey i =
            let
              val off = 8 + i * 8
              val keyId = B.getU16 order (bv, off)
              val tagLoc = B.getU16 order (bv, off + 2)
              val cnt = B.getU16 order (bv, off + 4)
              val valOff = B.getU16 order (bv, off + 6)
              val v =
                if tagLoc = 0 then
                  if cnt <> 1 then
                    E.fail (E.FormatError, "inline GeoKey count must be 1")
                  else GkShort valOff
                else if tagLoc = tagGeoDoubleParams then
                  if valOff + cnt > Vector.length dblVec then
                    E.fail (E.FormatError, "GeoDoubleParams index out of bounds")
                  else
                    GkDoubles (List.tabulate (cnt, fn j => Vector.sub (dblVec, valOff + j)))
                else if tagLoc = tagGeoAsciiParams then
                  if valOff + cnt > String.size asciiStr then
                    E.fail (E.FormatError, "GeoAsciiParams slice out of bounds")
                  else
                    GkAscii (stripAsciiTail (String.substring (asciiStr, valOff, cnt)))
                else
                  E.failDetail (E.FormatError, "unsupported GeoKey TIFFTagLocation", Int.toString tagLoc)
            in
              {keyId = keyId, value = v}
            end
        in
          List.tabulate (numKeys, readKey)
        end

  fun sortGeoKeys (keys : geokey list) : geokey list =
    ListSort.sort (fn (a : geokey, b : geokey) => Int.compare (#keyId a, #keyId b)) keys

  fun encodeGeoKeys (order : Tiff.byte_order, keys : geokey list) : Tiff.raw_tag list =
    if List.null keys then []
    else
      let
        val sorted = sortGeoKeys keys
        val numKeys = List.length sorted
        val dblRev : real list ref = ref []
        val dblIdx = ref 0
        val ascBuf = CharBuf.new 128
        val ascIdx = ref 0
        val shortsRev : int list ref = ref [numKeys, 0, 1, 1]
        fun pushShorts xs = List.app (fn x => shortsRev := x :: !shortsRev) xs
        fun addKey ({keyId, value} : geokey) =
          let
            val () =
              if keyId < 0 orelse keyId > 65535 then
                E.fail (E.FormatError, "GeoKey ID out of 16-bit range")
              else ()
          in
            case value of
              GkShort v =>
                if v < 0 orelse v > 65535 then
                  E.fail (E.FormatError, "GeoKey SHORT value out of 16-bit range")
                else pushShorts [keyId, 0, 1, v]
            | GkDoubles [] => pushShorts [keyId, tagGeoDoubleParams, 0, !dblIdx]
            | GkDoubles ds =>
                let
                  val off = !dblIdx
                  val cnt = List.length ds
                  val () =
                    if off + cnt > 65535 then
                      E.fail (E.LimitExceeded, "GeoDoubleParams exceeds 16-bit index limit")
                    else ()
                in
                  List.app (fn d => dblRev := d :: !dblRev) ds;
                  dblIdx := off + cnt;
                  pushShorts [keyId, tagGeoDoubleParams, cnt, off]
                end
            | GkAscii s =>
                let
                  val off = !ascIdx
                  val clean = String.map (fn #"|" => #"/" | #"\000" => #" " | c => c) s
                  val entry = clean ^ "|"
                  val cnt = String.size entry
                  val () =
                    if off + cnt > 65535 then
                      E.fail (E.LimitExceeded, "GeoAsciiParams exceeds 16-bit index limit")
                    else ()
                in
                  CharBuf.pushString (ascBuf, entry);
                  ascIdx := off + cnt;
                  pushShorts [keyId, tagGeoAsciiParams, cnt, off]
                end
          end
        val () = List.app addKey sorted
        val dirTag = makeShortTag (order, tagGeoKeyDirectory, List.rev (!shortsRev))
        val dblTagOpt =
          if !dblIdx = 0 then NONE
          else SOME (makeDoubleTag (order, tagGeoDoubleParams, List.rev (!dblRev)))
        val ascTagOpt =
          if !ascIdx = 0 then NONE
          else SOME (makeAsciiTag (tagGeoAsciiParams, CharBuf.toString ascBuf))
      in
        dirTag :: (case dblTagOpt of SOME t => [t] | NONE => [])
               @ (case ascTagOpt of SOME t => [t] | NONE => [])
      end

  (* ---- GeoKey <-> Crs.t bidirectional mapping ---- *)

  fun ellipsoidToEpsg (ell : D.ellipsoid) : int option =
    let
      val a = #a ell
      val invF = #invF ell
      fun close (x, y) = Real.abs (x - y) <= 1.0e~4 * (1.0 + Real.abs x)
    in
      if close (a, 6378137.0) andalso close (invF, 298.257223563) then SOME 7030
      else if close (a, 6378137.0) andalso close (invF, 298.257222101) then SOME 7019
      else if close (a, 6378206.4) andalso close (invF, 294.9786982138982) then SOME 7008
      else if close (a, 6377397.155) andalso close (invF, 299.1528128) then SOME 7004
      else if close (a, 6377563.396) andalso close (invF, 299.3249646) then SOME 7001
      else if close (a, 6378388.0) andalso close (invF, 297.0) then SOME 7022
      else if close (a, 6378245.0) andalso close (invF, 298.3) then SOME 7024
      else if close (a, 6377276.345) andalso close (invF, 300.8017) then SOME 7015
      else if Real.== (invF, 0.0) andalso close (a, 6371008.7714) then SOME 7035
      else NONE
    end

  fun epsgToEllipsoid (code : int) : D.ellipsoid option =
    case code of
      7030 => SOME D.wgs84
    | 7019 => SOME D.grs80
    | 7008 => SOME D.clarke1866
    | 7004 => SOME D.bessel1841
    | 7001 => SOME D.airy1830
    | 7022 => SOME D.intl1924
    | 7024 => SOME D.krassowsky1940
    | 7015 => SOME D.everest1830
    | 7035 => SOME D.sphere
    | 7059 => SOME (D.customEllipsoid {name = "WGS 84 Authalic Sphere", a = 6371007.0, invF = 0.0})
    | _ => NONE

  fun epsgToDatum (code : int) : C.datum option =
    case code of
      6326 => SOME C.wgs84Datum
    | 6258 => SOME C.etrs89Datum
    | 6269 => SOME C.nad83Datum
    | 6267 => SOME C.nad27Datum
    | 6277 => SOME C.osgb36Datum
    | 6289 => SOME C.amersfoortDatum
    | 6314 => SOME C.dhdnDatum
    | 6230 => SOME C.ed50Datum
    | 6275 => SOME C.ntfDatum
    | _ => NONE

  fun epsgToPrimeMeridian (code : int) : C.prime_meridian option =
    case code of
      8901 => SOME C.greenwich
    | 8903 => SOME C.paris
    | 8909 => SOME C.ferro
    | 8906 => SOME C.rome
    | 8905 => SOME C.madrid
    | 8902 => SOME C.lisbon
    | 8911 => SOME C.stockholm
    | _ => NONE

  fun epsgToLinearUnit (code : int) : C.crs_unit option =
    case code of
      9001 => SOME C.metre
    | 9002 => SOME C.foot
    | 9003 => SOME C.usSurveyFoot
    | 9036 => SOME C.kilometre
    | _ => NONE

  fun epsgToAngularUnit (code : int) : C.crs_unit option =
    case code of
      9102 => SOME C.degree
    | 9122 => SOME C.degree
    | 9101 => SOME C.radian
    | 9105 => SOME C.grad
    | _ => NONE

  fun methodToGeoTiffCt (m : C.proj_method) : int option =
    case m of
      C.TransverseMercator => SOME 1
    | C.ObliqueMercator => SOME 3
    | C.CassiniSoldner => SOME 6
    | C.Mercator => SOME 7
    | C.WebMercator => SOME 7
    | C.LambertConformalConic => SOME 8
    | C.LambertAzimuthalEqualArea => SOME 10
    | C.AlbersEqualArea => SOME 11
    | C.AzimuthalEquidistant => SOME 12
    | C.Gnomonic => SOME 13
    | C.Stereographic => SOME 14
    | C.ObliqueStereographic => SOME 14
    | C.PolarStereographic => SOME 15
    | C.Orthographic => SOME 16
    | C.Equirectangular => SOME 17
    | C.Polyconic => SOME 22
    | C.Sinusoidal => SOME 24
    | C.CylindricalEqualArea => SOME 28
    | _ => NONE

  fun geoTiffCtToMethod (ct : int) : C.proj_method option =
    case ct of
      1 => SOME C.TransverseMercator
    | 2 => SOME C.TransverseMercator
    | 3 => SOME C.ObliqueMercator
    | 4 => SOME C.ObliqueMercator
    | 5 => SOME C.Mercator
    | 6 => SOME C.CassiniSoldner
    | 7 => SOME C.Mercator
    | 8 => SOME C.LambertConformalConic
    | 9 => SOME C.LambertConformalConic
    | 10 => SOME C.LambertAzimuthalEqualArea
    | 11 => SOME C.AlbersEqualArea
    | 12 => SOME C.AzimuthalEquidistant
    | 13 => SOME C.Gnomonic
    | 14 => SOME C.Stereographic
    | 15 => SOME C.PolarStereographic
    | 16 => SOME C.Orthographic
    | 17 => SOME C.Equirectangular
    | 22 => SOME C.Polyconic
    | 24 => SOME C.Sinusoidal
    | 28 => SOME C.CylindricalEqualArea
    | _ => NONE

  fun emitDatumKeys (d : C.datum) : geokey list =
    let
      val ell = #ellipsoid d
      val pm = #primeMeridian d
      val dKey = case #epsg d of SOME c => [{keyId = gkGeogGeodeticDatum, value = GkShort c}] | NONE => []
      val ellKeys =
        (case ellipsoidToEpsg ell of
          SOME ec => [{keyId = gkGeogEllipsoid, value = GkShort ec}]
        | NONE => [])
        @ [{keyId = gkGeogSemiMajorAxis, value = GkDoubles [#a ell]},
           {keyId = gkGeogInvFlattening, value = GkDoubles [#invF ell]}]
      val pmKeys =
        (case #epsg pm of SOME pc => [{keyId = gkGeogPrimeMeridian, value = GkShort pc}] | NONE => [])
        @ (if Real.abs (#lonDeg pm) > 1.0e~12 then
             [{keyId = gkGeogPrimeMeridianLong, value = GkDoubles [#lonDeg pm]}]
           else [])
      val shiftKeys =
        case #shift d of
          C.Helmert3 {dx, dy, dz} =>
            [{keyId = gkGeogTowgs84, value = GkDoubles [dx, dy, dz]}]
        | C.Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
            [{keyId = gkGeogTowgs84, value = GkDoubles [dx, dy, dz, rx, ry, rz, ds]}]
        | _ => []
    in
      dKey @ ellKeys @ pmKeys @ shiftKeys
    end

  fun crsToGeoKeys (crs : C.t, rtype : raster_type) : geokey list =
    let
      val rtVal = case rtype of PixelIsArea => 1 | PixelIsPoint => 2
      val baseHead = [
        {keyId = gkRasterType, value = GkShort rtVal},
        {keyId = gkCitation, value = GkAscii (C.name crs)}
      ]
      val epsgOpt = C.epsgCode crs
    in
      case C.kind crs of
        C.Geographic2D {datum, unit, ...} =>
          let
            val gType = Option.getOpt (epsgOpt, userDefined)
            val angCode = case #epsg unit of SOME 9122 => 9102 | SOME c => c | NONE => 9102
          in
            {keyId = gkModelType, value = GkShort 2}
            :: baseHead
            @ [{keyId = gkGeographicType, value = GkShort gType},
               {keyId = gkGeogCitation, value = GkAscii (#name datum)},
               {keyId = gkGeogAngularUnits, value = GkShort angCode}]
            @ (if gType = userDefined then emitDatumKeys datum else [])
          end
      | C.Geographic3D {datum, unit, ...} =>
          let
            val gType = Option.getOpt (epsgOpt, userDefined)
            val angCode = case #epsg unit of SOME 9122 => 9102 | SOME c => c | NONE => 9102
          in
            {keyId = gkModelType, value = GkShort 2}
            :: baseHead
            @ [{keyId = gkGeographicType, value = GkShort gType},
               {keyId = gkGeogAngularUnits, value = GkShort angCode}]
            @ (if gType = userDefined then emitDatumKeys datum else [])
          end
      | C.Geocentric {datum, unit, ...} =>
          let
            val linCode = Option.getOpt (#epsg unit, 9001)
          in
            {keyId = gkModelType, value = GkShort 3}
            :: baseHead
            @ [{keyId = gkGeogLinearUnits, value = GkShort linCode}]
            @ emitDatumKeys datum
          end
      | C.Projected {baseCrs, method, params, unit, ...} =>
          let
            val pType = Option.getOpt (epsgOpt, userDefined)
            val linKeys =
              case #epsg unit of
                SOME c => [{keyId = gkProjLinearUnits, value = GkShort c}]
              | NONE =>
                  [{keyId = gkProjLinearUnits, value = GkShort userDefined},
                   {keyId = gkProjLinearUnitSize, value = GkDoubles [#toBaseFactor unit]}]
            val customProjKeys =
              if pType <> userDefined then []
              else
                let
                  val ctKeys =
                    case methodToGeoTiffCt method of
                      SOME ct => [{keyId = gkProjCoordTrans, value = GkShort ct}]
                    | NONE => []
                in
                  [{keyId = gkGeographicType, value = GkShort userDefined},
                   {keyId = gkProjection, value = GkShort userDefined},
                   {keyId = gkPcsCitation, value = GkAscii (C.projMethodName method)}]
                  @ emitDatumKeys baseCrs
                  @ ctKeys
                  @ [
                    {keyId = gkProjStdParallel1, value = GkDoubles [#lat1Deg params]},
                    {keyId = gkProjStdParallel2, value = GkDoubles [#lat2Deg params]},
                    {keyId = gkProjNatOriginLong, value = GkDoubles [#lon0Deg params]},
                    {keyId = gkProjNatOriginLat, value = GkDoubles [#lat0Deg params]},
                    {keyId = gkProjFalseEasting, value = GkDoubles [#x0 params]},
                    {keyId = gkProjFalseNorthing, value = GkDoubles [#y0 params]},
                    {keyId = gkProjScaleAtNatOrigin, value = GkDoubles [#k0 params]}
                  ]
                  @ (if Real.abs (#aziDeg params) > 1.0e~12 then
                       [{keyId = gkProjAzimuthAngle, value = GkDoubles [#aziDeg params]}]
                     else [])
                  @ (if Real.abs (#rectifiedGridAngleDeg params) > 1.0e~12 then
                       [{keyId = gkProjRectifiedGridAngle, value = GkDoubles [#rectifiedGridAngleDeg params]}]
                     else [])
                end
          in
            {keyId = gkModelType, value = GkShort 1}
            :: baseHead
            @ [{keyId = gkProjectedCsType, value = GkShort pType},
               {keyId = gkPcsCitation, value = GkAscii (C.name crs)}]
            @ linKeys
            @ customProjKeys
          end
      | C.Compound {horizontal, ...} => crsToGeoKeys (horizontal, rtype)
      | _ =>
          {keyId = gkModelType, value = GkShort userDefined} :: baseHead
    end

  fun findKey (keys : geokey list, kid : int) : geokey_value option =
    Option.map #value (List.find (fn k => #keyId k = kid) keys)

  fun keyShort (keys, kid) : int option =
    case findKey (keys, kid) of
      SOME (GkShort v) => SOME v
    | _ => NONE

  fun keyDouble (keys, kid) : real option =
    case findKey (keys, kid) of
      SOME (GkDoubles (v :: _)) => SOME v
    | _ => NONE

  fun keyDoubles (keys, kid) : real list option =
    case findKey (keys, kid) of
      SOME (GkDoubles vs) => SOME vs
    | _ => NONE

  fun keyAscii (keys, kid) : string option =
    case findKey (keys, kid) of
      SOME (GkAscii s) => SOME s
    | _ => NONE

  fun firstSome [] = NONE
    | firstSome (SOME x :: _) = SOME x
    | firstSome (NONE :: xs) = firstSome xs

  fun resolveDatumFromKeys (keys : geokey list) : C.datum =
    let
      val baseDatum =
        case keyShort (keys, gkGeogGeodeticDatum) of
          SOME dc => Option.getOpt (epsgToDatum dc, C.wgs84Datum)
        | NONE =>
            (case keyShort (keys, gkGeographicType) of
               SOME gc =>
                 if gc <> userDefined andalso gc <> 0 then
                   (case C.lookupEpsg C.builtinRegistry gc of
                      SOME crs => Option.getOpt (C.datum crs, C.wgs84Datum)
                    | NONE => C.wgs84Datum)
                 else C.wgs84Datum
             | NONE => C.wgs84Datum)
      val ell =
        case (keyDouble (keys, gkGeogSemiMajorAxis),
              keyDouble (keys, gkGeogInvFlattening),
              keyDouble (keys, gkGeogSemiMinorAxis)) of
          (SOME a, SOME invF, _) =>
            if Real.isFinite a andalso Real.isFinite invF
               andalso a > 0.0 andalso (Real.== (invF, 0.0) orelse invF >= 1.0)
            then
              D.customEllipsoid {name = #name (#ellipsoid baseDatum), a = a, invF = invF}
            else E.fail (E.InvalidCrs, "invalid GeoKey ellipsoid semi-major axis or inverse flattening")
        | (SOME a, NONE, SOME b) =>
            if Real.isFinite a andalso Real.isFinite b andalso a > 0.0 andalso b > 0.0 andalso b <= a then
              let
                val invF = if Real.== (a, b) then 0.0 else a / (a - b)
              in
                if Real.isFinite invF then
                  D.customEllipsoid {name = #name (#ellipsoid baseDatum), a = a, invF = invF}
                else E.fail (E.InvalidCrs, "invalid GeoKey ellipsoid flattening")
              end
            else E.fail (E.InvalidCrs, "invalid GeoKey ellipsoid axes")
        | _ =>
            (case keyShort (keys, gkGeogEllipsoid) of
               SOME ec => Option.getOpt (epsgToEllipsoid ec, #ellipsoid baseDatum)
             | NONE => #ellipsoid baseDatum)
      val pm =
        case keyDouble (keys, gkGeogPrimeMeridianLong) of
          SOME lon =>
            if Real.isFinite lon andalso Real.abs lon <= 360.0 then
              {name = "CustomPM", lonDeg = lon, epsg = NONE}
            else E.fail (E.InvalidCrs, "invalid GeoKey prime meridian longitude")
        | NONE =>
            (case keyShort (keys, gkGeogPrimeMeridian) of
               SOME pc => Option.getOpt (epsgToPrimeMeridian pc, #primeMeridian baseDatum)
             | NONE => #primeMeridian baseDatum)
      val shift =
        case keyDoubles (keys, gkGeogTowgs84) of
          SOME [dx, dy, dz] =>
            if Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz then
              C.Helmert3 {dx = dx, dy = dy, dz = dz}
            else E.fail (E.InvalidCrs, "non-finite GeoKey TOWGS84 parameters")
        | SOME [dx, dy, dz, rx, ry, rz, ds] =>
            if List.all Real.isFinite [dx, dy, dz, rx, ry, rz, ds] then
              C.Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
            else E.fail (E.InvalidCrs, "non-finite GeoKey TOWGS84 parameters")
        | _ => #shift baseDatum
    in
      {
        name = Option.getOpt (keyAscii (keys, gkGeogCitation), #name baseDatum),
        ellipsoid = ell,
        primeMeridian = pm,
        shift = shift,
        gridHint = #gridHint baseDatum,
        epsg = #epsg baseDatum
      }
    end

  fun resolveLinearUnitFromKeys (keys : geokey list) : C.crs_unit =
    case keyShort (keys, gkProjLinearUnits) of
      SOME code =>
        if code = userDefined then
          (case keyDouble (keys, gkProjLinearUnitSize) of
             SOME fac =>
               if Real.isFinite fac andalso fac > 0.0 then
                 C.customUnit {name = "custom", kind = C.Linear, toBaseFactor = fac, epsg = NONE}
               else E.fail (E.InvalidCrs, "invalid GeoKey linear unit size")
           | NONE => C.metre)
        else
          Option.getOpt (epsgToLinearUnit code, C.metre)
    | NONE => C.metre

  fun resolveAngularUnitFromKeys (keys : geokey list) : C.crs_unit =
    case keyShort (keys, gkGeogAngularUnits) of
      SOME code =>
        if code = userDefined then
          (case keyDouble (keys, gkGeogAngularUnitSize) of
             SOME fac =>
               if Real.isFinite fac andalso fac > 0.0 then
                 C.customUnit {name = "custom", kind = C.Angular, toBaseFactor = fac, epsg = NONE}
               else E.fail (E.InvalidCrs, "invalid GeoKey angular unit size")
           | NONE => C.degree)
        else
          Option.getOpt (epsgToAngularUnit code, C.degree)
    | NONE => C.degree

  fun geoKeysToCrs (keys : geokey list) : C.t option =
    if List.null keys then NONE
    else
      let
        val modelOpt = keyShort (keys, gkModelType)
        val pcsOpt = keyShort (keys, gkProjectedCsType)
        val gcsOpt = keyShort (keys, gkGeographicType)
        val cit = firstSome [keyAscii (keys, gkPcsCitation), keyAscii (keys, gkCitation)]
      in
        case pcsOpt of
          SOME code =>
            if code <> userDefined andalso code <> 0 then
              (case C.lookupEpsg C.builtinRegistry code of
                 SOME c => SOME c
               | NONE =>
                   if code >= 32601 andalso code <= 32660 then
                     SOME (C.utmWgs84 (code - 32600, true))
                   else if code >= 32701 andalso code <= 32760 then
                     SOME (C.utmWgs84 (code - 32700, false))
                   else
                     E.failDetail (E.InvalidCrs, "unknown ProjectedCSTypeGeoKey EPSG code",
                       Int.toString code))
            else
              let
                val ctMethod =
                  case keyShort (keys, gkProjCoordTrans) of
                    SOME ct => geoTiffCtToMethod ct
                  | NONE =>
                      (case keyAscii (keys, gkPcsCitation) of
                         SOME s => C.projMethodFromName s
                       | NONE => NONE)
              in
                case ctMethod of
                  SOME method =>
                    let
                      val datum = resolveDatumFromKeys keys
                      val linUnit = resolveLinearUnitFromKeys keys
                      val lat0 = Option.getOpt (firstSome [
                        keyDouble (keys, gkProjNatOriginLat),
                        keyDouble (keys, gkProjFalseOriginLat),
                        keyDouble (keys, gkProjCenterLat)
                      ], 0.0)
                      val lon0 = Option.getOpt (firstSome [
                        keyDouble (keys, gkProjNatOriginLong),
                        keyDouble (keys, gkProjFalseOriginLong),
                        keyDouble (keys, gkProjCenterLong),
                        keyDouble (keys, gkProjStraightVertPoleLong)
                      ], 0.0)
                      val lat1 = Option.getOpt (keyDouble (keys, gkProjStdParallel1), lat0)
                      val lat2 = Option.getOpt (keyDouble (keys, gkProjStdParallel2), lat1)
                      val x0 = Option.getOpt (firstSome [
                        keyDouble (keys, gkProjFalseEasting),
                        keyDouble (keys, gkProjFalseOriginEasting),
                        keyDouble (keys, gkProjCenterEasting)
                      ], 0.0)
                      val y0 = Option.getOpt (firstSome [
                        keyDouble (keys, gkProjFalseNorthing),
                        keyDouble (keys, gkProjFalseOriginNorthing),
                        keyDouble (keys, gkProjCenterNorthing)
                      ], 0.0)
                      val k0 = Option.getOpt (firstSome [
                        keyDouble (keys, gkProjScaleAtNatOrigin),
                        keyDouble (keys, gkProjScaleAtCenter)
                      ], 1.0)
                      val azi = Option.getOpt (keyDouble (keys, gkProjAzimuthAngle), 0.0)
                      val rga = Option.getOpt (keyDouble (keys, gkProjRectifiedGridAngle), 0.0)
                      val () =
                        if not (List.all Real.isFinite [lat0, lon0, lat1, lat2, x0, y0, k0, azi, rga])
                           orelse k0 <= 0.0
                        then E.fail (E.InvalidCrs, "invalid GeoKey projection parameters")
                        else ()
                      val params : C.proj_params = {
                        lat0Deg = lat0, lon0Deg = lon0, lat1Deg = lat1, lat2Deg = lat2,
                        k0 = k0, x0 = x0, y0 = y0, aziDeg = azi,
                        rectifiedGridAngleDeg = rga, heightMeters = 0.0,
                        south = lat0 < 0.0, zone = NONE, noUoff = false, sweep = NONE
                      }
                    in
                      SOME (C.make {
                        name = Option.getOpt (cit, "GeoTIFF Projected CRS"),
                        kind = C.Projected {
                          baseCrs = datum, method = method, params = params,
                          unit = linUnit, axisOrder = C.EastNorth
                        },
                        authority = NONE, scope = NONE, area = NONE
                      })
                    end
                | NONE => NONE
              end
        | NONE =>
            (case gcsOpt of
               SOME code =>
                 if code <> userDefined andalso code <> 0 then
                   (case C.lookupEpsg C.builtinRegistry code of
                      SOME c => SOME c
                    | NONE =>
                        E.failDetail (E.InvalidCrs, "unknown GeographicTypeGeoKey EPSG code",
                          Int.toString code))
                 else
                   let
                     val datum = resolveDatumFromKeys keys
                     val angUnit = resolveAngularUnitFromKeys keys
                   in
                     SOME (C.make {
                       name = Option.getOpt (cit, #name datum),
                       kind = C.Geographic2D {datum = datum, unit = angUnit, axisOrder = C.LonLat},
                       authority = NONE, scope = NONE, area = NONE
                     })
                   end
             | NONE =>
                 (case modelOpt of
                    SOME 2 =>
                      let
                        val datum = resolveDatumFromKeys keys
                        val angUnit = resolveAngularUnitFromKeys keys
                      in
                        SOME (C.make {
                          name = Option.getOpt (cit, #name datum),
                          kind = C.Geographic2D {datum = datum, unit = angUnit, axisOrder = C.LonLat},
                          authority = NONE, scope = NONE, area = NONE
                        })
                      end
                  | SOME 3 =>
                      let
                        val datum = resolveDatumFromKeys keys
                      in
                        SOME (C.make {
                          name = Option.getOpt (cit, "GeoTIFF Geocentric CRS"),
                          kind = C.Geocentric {datum = datum, unit = C.metre, axisOrder = C.GeocentricXYZ},
                          authority = NONE, scope = NONE, area = NONE
                        })
                      end
                  | _ => NONE))
      end

  (* ---- Geotransform, GDAL tags, and RPC tags ---- *)

  fun rasterTypeFromKeys (keys : geokey list) : raster_type =
    case keyShort (keys, gkRasterType) of
      SOME 2 => PixelIsPoint
    | _ => PixelIsArea

  fun parseGeotransform (order : Tiff.byte_order, tags : Tiff.raw_tag list, rtype : raster_type)
      : GR.geotransform =
    let
      val (hasGeo, baseGt) =
        case findTag (tags, tagModelTransformation) of
          SOME trTag =>
            let val xs = readDoublesTag (order, trTag) in
              if List.length xs < 16 then
                E.fail (E.FormatError, "ModelTransformationTag requires 16 doubles")
              else
                case xs of
                  a :: b :: _ :: c :: d :: e :: _ :: f :: _ =>
                    (true, {originX = c, pixelWidth = a, rotX = b, originY = f, rotY = d, pixelHeight = e})
                | _ => E.fail (E.FormatError, "ModelTransformationTag requires 16 doubles")
            end
        | NONE =>
            (case (findTag (tags, tagModelPixelScale), findTag (tags, tagModelTiepoint)) of
               (SOME psTag, SOME tpTag) =>
                 let
                   val ps = readDoublesTag (order, psTag)
                   val tp = readDoublesTag (order, tpTag)
                   val () =
                     if List.length ps < 3 orelse List.length tp < 6 orelse List.length tp mod 6 <> 0 then
                       E.fail (E.FormatError, "malformed ModelPixelScaleTag or ModelTiepointTag")
                     else ()
                 in
                   case (ps, tp) of
                     (sx :: sy :: _, i :: j :: _ :: x :: y :: _ :: _) =>
                       (true, {
                         originX = x - i * sx,
                         pixelWidth = sx,
                         rotX = 0.0,
                         originY = y + j * sy,
                         rotY = 0.0,
                         pixelHeight = ~sy
                       })
                   | _ => E.fail (E.FormatError, "malformed ModelPixelScaleTag or ModelTiepointTag")
                 end
             | _ => (false, GR.identityGeotransform))
      val finalGt =
        if not hasGeo then baseGt
        else
          case rtype of
            PixelIsArea => baseGt
          | PixelIsPoint =>
              {
                originX = #originX baseGt - 0.5 * #pixelWidth baseGt - 0.5 * #rotX baseGt,
                pixelWidth = #pixelWidth baseGt,
                rotX = #rotX baseGt,
                originY = #originY baseGt - 0.5 * #rotY baseGt - 0.5 * #pixelHeight baseGt,
                rotY = #rotY baseGt,
                pixelHeight = #pixelHeight baseGt
              }
      val () =
        if Real.isFinite (#originX finalGt) andalso Real.isFinite (#pixelWidth finalGt)
           andalso Real.isFinite (#rotX finalGt) andalso Real.isFinite (#originY finalGt)
           andalso Real.isFinite (#rotY finalGt) andalso Real.isFinite (#pixelHeight finalGt)
        then ()
        else E.fail (E.FormatError, "non-finite geotransform in GeoTIFF tags")
    in
      finalGt
    end

  fun encodeGeotransformTags (order : Tiff.byte_order, gt : GR.geotransform, rtype : raster_type)
      : Tiff.raw_tag list =
    let
      val (ox, oy) =
        case rtype of
          PixelIsArea => (#originX gt, #originY gt)
        | PixelIsPoint =>
            (#originX gt + 0.5 * #pixelWidth gt + 0.5 * #rotX gt,
             #originY gt + 0.5 * #rotY gt + 0.5 * #pixelHeight gt)
    in
      if Real.== (#rotX gt, 0.0) andalso Real.== (#rotY gt, 0.0)
         andalso #pixelWidth gt > 0.0 andalso #pixelHeight gt < 0.0
      then
        [
          makeDoubleTag (order, tagModelPixelScale, [#pixelWidth gt, ~(#pixelHeight gt), 0.0]),
          makeDoubleTag (order, tagModelTiepoint, [0.0, 0.0, 0.0, ox, oy, 0.0])
        ]
      else
        [
          makeDoubleTag (order, tagModelTransformation, [
            #pixelWidth gt, #rotX gt, 0.0, ox,
            #rotY gt, #pixelHeight gt, 0.0, oy,
            0.0, 0.0, 0.0, 0.0,
            0.0, 0.0, 0.0, 1.0
          ])
        ]
    end

  fun parseRpcTag (order : Tiff.byte_order, tags : Tiff.raw_tag list) : rpc_model option =
    case findTag (tags, tagRpcCoefficient) of
      NONE => NONE
    | SOME rt =>
        let
          val ds = readDoublesTag (order, rt)
        in
          if List.length ds < 92 then NONE
          else if not (List.all Real.isFinite (List.take (ds, 92))) then
            E.fail (E.FormatError, "non-finite coefficient in RPCCoefficientTag")
          else
            let
              val v = Vector.fromList ds
              fun sub i = Vector.sub (v, i)
              fun slice20 off = Vector.tabulate (20, fn i => sub (off + i))
            in
              SOME {
                errBias = sub 0,
                errRand = sub 1,
                lineOffset = sub 2,
                sampleOffset = sub 3,
                latOffset = sub 4,
                lonOffset = sub 5,
                heightOffset = sub 6,
                lineScale = sub 7,
                sampleScale = sub 8,
                latScale = sub 9,
                lonScale = sub 10,
                heightScale = sub 11,
                lineNumCoeff = slice20 12,
                lineDenCoeff = slice20 32,
                sampleNumCoeff = slice20 52,
                sampleDenCoeff = slice20 72
              }
            end
        end

  fun encodeRpcTag (order : Tiff.byte_order, rpc : rpc_model) : Tiff.raw_tag =
    let
      val () =
        if Vector.length (#lineNumCoeff rpc) <> 20
           orelse Vector.length (#lineDenCoeff rpc) <> 20
           orelse Vector.length (#sampleNumCoeff rpc) <> 20
           orelse Vector.length (#sampleDenCoeff rpc) <> 20
        then E.fail (E.InvalidGeometry, "RPC coefficient vectors must each have length 20")
        else ()
      val hdr = [
        #errBias rpc, #errRand rpc,
        #lineOffset rpc, #sampleOffset rpc, #latOffset rpc, #lonOffset rpc, #heightOffset rpc,
        #lineScale rpc, #sampleScale rpc, #latScale rpc, #lonScale rpc, #heightScale rpc
      ]
      fun vecList v = List.tabulate (Vector.length v, fn i => Vector.sub (v, i))
      val all =
        hdr @ vecList (#lineNumCoeff rpc) @ vecList (#lineDenCoeff rpc)
            @ vecList (#sampleNumCoeff rpc) @ vecList (#sampleDenCoeff rpc)
      val () =
        if not (List.all Real.isFinite all) then
          E.fail (E.InvalidGeometry, "RPC parameters must be finite")
        else ()
    in
      makeDoubleTag (order, tagRpcCoefficient, all)
    end

  fun parseMetadataTags (order : Tiff.byte_order, tags : Tiff.raw_tag list) =
    let
      val keys = decodeGeoKeys (order, tags)
      val rtype = rasterTypeFromKeys keys
      val gt = parseGeotransform (order, tags, rtype)
      val crsOpt = geoKeysToCrs keys
      val noDataOpt =
        case findTag (tags, tagGdalNodata) of
          NONE => NONE
        | SOME rt => parseRealStr (readAsciiTag rt)
      val gdalMeta = Option.map readAsciiTag (findTag (tags, tagGdalMetadata))
      val rpcOpt = parseRpcTag (order, tags)
    in
      {
        geotransform = gt,
        crs = crsOpt,
        rasterType = rtype,
        noData = noDataOpt,
        gdalMetadata = gdalMeta,
        rpc = rpcOpt
      }
    end

  fun pageBandTypes (info : Tiff.page_info) : GR.band_type vector =
    let
      val spp = #samplesPerPixel info
      val bpsVec = #bitsPerSample info
      val () =
        if spp <= 0 orelse Vector.length bpsVec = 0 then
          E.fail (E.FormatError, "invalid TIFF SamplesPerPixel or BitsPerSample")
        else ()
      val sf = #sampleFormat info
      fun mapBt bpc =
        case (sf, bpc) of
          (1, 1) => GR.U8
        | (1, 2) => GR.U8
        | (1, 4) => GR.U8
        | (1, 8) => GR.U8
        | (2, 8) => GR.S8
        | (1, 16) => GR.U16
        | (2, 16) => GR.S16
        | (1, 32) => GR.U32
        | (2, 32) => GR.S32
        | (3, 32) => GR.F32
        | (3, 64) => GR.F64
        | _ => E.fail (E.FormatError, "unsupported TIFF sample format or bit depth")
    in
      Vector.tabulate (spp, fn i =>
        let val bpc = Vector.sub (bpsVec, if i < Vector.length bpsVec then i else 0) in
          mapBt bpc
        end)
    end

  (* ---- O(IFDs) TIFF/BigTIFF IFD-order walker for COG validation ---- *)

  fun elemSizeBytes (bigTiff : bool, fieldType : int) : int =
    case fieldType of
      1 => 1   | 2 => 1   | 3 => 2   | 4 => 4   | 5 => 8
    | 6 => 1   | 7 => 1   | 8 => 2   | 9 => 4   | 10 => 8
    | 11 => 4  | 12 => 8
    | 16 => if bigTiff then 8 else 0
    | 17 => if bigTiff then 8 else 0
    | 18 => if bigTiff then 8 else 0
    | _ => 0

  fun inspectCogLayoutFromSource (src : ByteSource.source)
      : {ifdsBeforeData : bool, layoutIssues : string list} =
    let
      val fileSize = ByteSource.size src
    in
      if fileSize < IntInf.fromInt 8 then
        {ifdsBeforeData = false, layoutIssues = ["file shorter than TIFF header"]}
      else
        let
          val hdr8 = ByteSource.readExact (src, IntInf.fromInt 0, 8)
          val b0 = Word8Vector.sub (hdr8, 0)
          val b1 = Word8Vector.sub (hdr8, 1)
          val order =
            if b0 = 0wx49 andalso b1 = 0wx49 then B.LittleEndian
            else if b0 = 0wx4D andalso b1 = 0wx4D then B.BigEndian
            else E.fail (E.FormatError, "invalid TIFF byte-order mark")
          val magic = B.getU16 order (hdr8, 2)
          val bigTiff =
            if magic = 42 then false
            else if magic = 43 then true
            else E.fail (E.FormatError, "invalid TIFF magic number")
          val firstOff =
            if bigTiff then
              if fileSize < IntInf.fromInt 16 then
                E.fail (E.FormatError, "truncated BigTIFF header")
              else
                let val hdr16 = ByteSource.readExact (src, IntInf.fromInt 0, 16)
                in B.getU64 order (hdr16, 8) end
            else
              IntInf.fromLarge (Word32.toLargeInt (B.getU32 order (hdr8, 4)))
          val entrySize = if bigTiff then 20 else 12
          val inlineLimit = if bigTiff then 8 else 4

          fun readOffsetVal (buf, off) : IntInf.int =
            if bigTiff then B.getU64 order (buf, off)
            else IntInf.fromLarge (Word32.toLargeInt (B.getU32 order (buf, off)))

          fun walkIfds (ifdOff : IntInf.int, seen : IntInf.int list,
                        maxIfdEnd : IntInf.int, minTileOff : IntInf.int option) =
            if ifdOff = IntInf.fromInt 0 then
              (maxIfdEnd, minTileOff)
            else if List.exists (fn s => s = ifdOff) seen then
              E.fail (E.FormatError, "cyclic IFD chain")
            else if List.length seen >= 1024 then
              E.fail (E.LimitExceeded, "IFD count exceeds limit")
            else
              let
                val hdrBytes = if bigTiff then 8 else 2
                val () =
                  if ifdOff < IntInf.fromInt 0 orelse IntInf.+ (ifdOff, IntInf.fromInt hdrBytes) > fileSize then
                    E.fail (E.FormatError, "IFD offset extends beyond EOF")
                  else ()
                val cntBuf = ByteSource.readExact (src, ifdOff, hdrBytes)
                val nEntries =
                  if bigTiff then
                    let val n64 = B.getU64 order (cntBuf, 0) in
                      if n64 > IntInf.fromInt 65535 then
                        E.fail (E.LimitExceeded, "IFD entry count exceeds 65535")
                      else IntInf.toInt n64
                    end
                  else B.getU16 order (cntBuf, 0)
                val entriesOff = IntInf.+ (ifdOff, IntInf.fromInt hdrBytes)
                val entriesBytes = nEntries * entrySize
                val nextOffPos = IntInf.+ (entriesOff, IntInf.fromInt entriesBytes)
                val ifdEnd0 = IntInf.+ (nextOffPos, IntInf.fromInt (if bigTiff then 8 else 4))
                val () =
                  if ifdEnd0 > fileSize then
                    E.fail (E.FormatError, "IFD directory extends beyond EOF")
                  else ()
                val bodyBuf = ByteSource.readExact (src, entriesOff, entriesBytes + (if bigTiff then 8 else 4))

                fun scanEntry (i, curMaxEnd, curMinTile) =
                  if i >= nEntries then (curMaxEnd, curMinTile)
                  else
                    let
                      val eOff = i * entrySize
                      val tid = B.getU16 order (bodyBuf, eOff)
                      val ftype = B.getU16 order (bodyBuf, eOff + 2)
                      val cnt64 =
                        if bigTiff then B.getU64 order (bodyBuf, eOff + 4)
                        else IntInf.fromLarge (Word32.toLargeInt (B.getU32 order (bodyBuf, eOff + 4)))
                      val () =
                        if cnt64 < IntInf.fromInt 0 orelse cnt64 > IntInf.fromInt 67108864 then
                          E.fail (E.LimitExceeded, "IFD tag count exceeds limit")
                        else ()
                      val cnt = IntInf.toInt cnt64
                      val valFieldOff = if bigTiff then eOff + 12 else eOff + 8
                      val esz = elemSizeBytes (bigTiff, ftype)
                      val payloadBytesInf = IntInf.* (cnt64, IntInf.fromInt esz)
                      val isExternal = payloadBytesInf > IntInf.fromInt inlineLimit
                      val extOff = if isExternal then readOffsetVal (bodyBuf, valFieldOff) else IntInf.fromInt 0
                      val curMaxEnd' =
                        if isExternal andalso extOff > IntInf.fromInt 0 then
                          let val extEnd = IntInf.+ (extOff, payloadBytesInf) in
                            if extEnd > curMaxEnd then extEnd else curMaxEnd
                          end
                        else curMaxEnd
                      val curMinTile' =
                        if tid = 324 (* TileOffsets *) then
                          let
                            val () =
                              if esz <> 2 andalso esz <> 4 andalso esz <> 8 then
                                E.fail (E.FormatError, "invalid TileOffsets field type")
                              else ()
                            val rawVec =
                              if isExternal then
                                if extOff < IntInf.fromInt 0
                                   orelse IntInf.+ (extOff, payloadBytesInf) > fileSize
                                then
                                  E.fail (E.FormatError, "TileOffsets table extends beyond EOF")
                                else if cnt64 > IntInf.fromInt 1048576
                                        orelse IntInf.> (payloadBytesInf, IntInf.fromInt 8388608)
                                then
                                  E.fail (E.LimitExceeded, "TileOffsets table exceeds COG inspection limit")
                                else
                                  ByteSource.readExact (src, extOff, IntInf.toInt payloadBytesInf)
                              else
                                Word8VectorSlice.vector (
                                  Word8VectorSlice.slice (bodyBuf, valFieldOff, SOME inlineLimit))
                            fun scanOffsets (k, mn) =
                              if k >= cnt then mn
                              else
                                let
                                  val offV =
                                    if esz = 8 then B.getU64 order (rawVec, k * 8)
                                    else if esz = 4 then
                                      IntInf.fromLarge (Word32.toLargeInt (B.getU32 order (rawVec, k * 4)))
                                    else
                                      IntInf.fromInt (B.getU16 order (rawVec, k * 2))
                                  val mn' =
                                    if offV <= IntInf.fromInt 0 then mn
                                    else
                                      case mn of
                                        NONE => SOME offV
                                      | SOME m => if offV < m then SOME offV else SOME m
                                in
                                  scanOffsets (k + 1, mn')
                                end
                          in
                            scanOffsets (0, curMinTile)
                          end
                        else curMinTile
                    in
                      scanEntry (i + 1, curMaxEnd', curMinTile')
                    end

                val (maxEnd', minTile') = scanEntry (0, if ifdEnd0 > maxIfdEnd then ifdEnd0 else maxIfdEnd, minTileOff)
                val nextOff = readOffsetVal (bodyBuf, entriesBytes)
              in
                walkIfds (nextOff, ifdOff :: seen, maxEnd', minTile')
              end

          val (maxIfdEnd, minTileOpt) = walkIfds (firstOff, [], IntInf.fromInt 0, NONE)
          val ifdsBefore =
            case minTileOpt of
              NONE => true
            | SOME mt => IntInf.<= (maxIfdEnd, mt)
          val issues =
            if ifdsBefore then []
            else ["IFD metadata/offset tables do not precede all tile data blocks"]
        in
          {ifdsBeforeData = ifdsBefore, layoutIssues = issues}
        end
    end

  fun validateCogSource (src : ByteSource.source) : cog_report =
    let
      val {ifdsBeforeData, layoutIssues} = inspectCogLayoutFromSource src
      val tr = wrapTiff (fn () => TiffStream.openTiledReaderFromSource Tiff.defaultLimits src)
    in
      (let
         val nPages = TiffStream.tiledPageCount tr
         val pagesInfo = List.tabulate (nPages, fn i => TiffStream.tiledPageInfo (tr, i))
         val geoms = List.tabulate (nPages, fn i => TiffStream.tileGeometry (tr, i))
         val allTiled = List.all Option.isSome geoms
         val hasOverviews = nPages >= 2
         fun checkDesc [] = true
           | checkDesc [_] = true
           | checkDesc ((a : Tiff.page_info) :: (b :: rest)) =
               #width b <= #width a andalso #height b <= #height a
               andalso (#width b < #width a orelse #height b < #height a)
               andalso checkDesc (b :: rest)
         val descOk = checkDesc pagesInfo
         val issues =
           (if nPages >= 1 then [] else ["no IFD pages found"])
           @ (if allTiled then [] else ["one or more IFDs use strips instead of tiles"])
           @ (if descOk then [] else ["overview resolutions do not strictly descend"])
           @ layoutIssues
         val () = TiffStream.closeTiledReader tr
       in
         {
           isValid = List.null issues,
           pageCount = nPages,
           isTiled = allTiled,
           hasOverviews = hasOverviews,
           ifdsBeforeData = ifdsBeforeData,
           issues = issues
         }
       end)
      handle e => (TiffStream.closeTiledReader tr handle _ => (); raise e)
    end

  fun validateCog (bytes : Word8Vector.vector) : cog_report =
    let
      val src = ByteSource.fromBytes bytes
      val rep = validateCogSource src handle e => (ByteSource.close src handle _ => (); raise e)
    in
      ByteSource.close src;
      rep
    end

  fun validateCogFile (path : string) : cog_report =
    let
      val src = ByteSource.fromFile path
      val rep = validateCogSource src handle e => (ByteSource.close src handle _ => (); raise e)
    in
      ByteSource.close src;
      rep
    end

  (* ---- O(1) Windowed spatial-bbox reader ---- *)

  type page_meta = {
    width : int,
    height : int,
    geotransform : GR.geotransform,
    pixelResX : real,
    pixelResY : real
  }

  type reader = {
    tr : TiffStream.tiled_reader,
    limits : GR.limits,
    bandTypes : GR.band_type vector,
    crs : C.t option,
    rasterType : raster_type,
    noData : real option,
    gdalMetadata : string option,
    rpc : rpc_model option,
    pages : page_meta vector,
    closed : bool ref
  }

  fun hypot2 (a : real, b : real) : real = Math.sqrt (a * a + b * b)

  fun openReaderFromSource (lim : GR.limits) (src : ByteSource.source) : reader =
    let
      val tlim = GR.toTiffLimits lim
      val tr = wrapTiff (fn () => TiffStream.openTiledReaderFromSource tlim src)
    in
      (let
         val nPages = wrapTiff (fn () => TiffStream.tiledPageCount tr)
         val () =
           if nPages <= 0 then E.fail (E.FormatError, "TIFF contains no pages")
           else ()
         val info0 = wrapTiff (fn () => TiffStream.tiledPageInfo (tr, 0))
         val hdr4 = ByteSource.readExact (src, IntInf.fromInt 0, 2)
         val byteOrder =
           if Word8Vector.sub (hdr4, 0) = 0wx4D andalso Word8Vector.sub (hdr4, 1) = 0wx4D
           then Tiff.BigEndian else Tiff.LittleEndian
         val tags0 = wrapTiff (fn () => TiffStream.tiledPageRawTags (tr, 0))
         val meta0 = parseMetadataTags (byteOrder, tags0)
         val gt0 = #geotransform meta0
         val w0 = #width info0
         val h0 = #height info0
         val () =
           if w0 <= 0 orelse h0 <= 0 then
             E.fail (E.FormatError, "GeoTIFF base page has non-positive dimensions")
           else ()
         val bt = pageBandTypes info0
         fun mkPageMeta i =
           let
             val pi = wrapTiff (fn () => TiffStream.tiledPageInfo (tr, i))
             val pw = #width pi
             val ph = #height pi
             val () =
               if pw <= 0 orelse ph <= 0 then
                 E.fail (E.FormatError, "GeoTIFF overview page has non-positive dimensions")
               else ()
             val gt =
               if i = 0 then gt0
               else
                 let
                   val pt = wrapTiff (fn () => TiffStream.tiledPageRawTags (tr, i))
                   val hasGeo =
                     Option.isSome (findTag (pt, tagModelTransformation))
                     orelse (Option.isSome (findTag (pt, tagModelPixelScale))
                             andalso Option.isSome (findTag (pt, tagModelTiepoint)))
                 in
                   if hasGeo then
                     let
                       val pRtype =
                         case findTag (pt, tagGeoKeyDirectory) of
                           SOME _ => rasterTypeFromKeys (decodeGeoKeys (byteOrder, pt))
                         | NONE => #rasterType meta0
                     in
                       parseGeotransform (byteOrder, pt, pRtype)
                     end
                   else
                     let
                       val sx = Real.fromInt w0 / Real.fromInt pw
                       val sy = Real.fromInt h0 / Real.fromInt ph
                     in
                       {
                         originX = #originX gt0,
                         pixelWidth = #pixelWidth gt0 * sx,
                         rotX = #rotX gt0 * sy,
                         originY = #originY gt0,
                         rotY = #rotY gt0 * sx,
                         pixelHeight = #pixelHeight gt0 * sy
                       }
                     end
                 end
           in
             {
               width = pw,
               height = ph,
               geotransform = gt,
               pixelResX = hypot2 (#pixelWidth gt, #rotY gt),
               pixelResY = hypot2 (#rotX gt, #pixelHeight gt)
             }
           end
         val pages = Vector.tabulate (nPages, mkPageMeta)
       in
         {
           tr = tr,
           limits = lim,
           bandTypes = bt,
           crs = #crs meta0,
           rasterType = #rasterType meta0,
           noData = #noData meta0,
           gdalMetadata = #gdalMetadata meta0,
           rpc = #rpc meta0,
           pages = pages,
           closed = ref false
         }
       end)
      handle e => (TiffStream.closeTiledReader tr handle _ => (); raise e)
    end

  fun openReaderWithLimits (lim : GR.limits) (path : string) : reader =
    let
      val src = ByteSource.fromFile path
    in
      openReaderFromSource lim src
      handle e => (ByteSource.close src handle _ => (); raise e)
    end

  fun openReader (path : string) : reader =
    openReaderWithLimits GR.defaultLimits path

  fun readerMetadata (r : reader) : metadata =
    let
      val p0 = Vector.sub (#pages r, 0)
    in
      {
        width = #width p0,
        height = #height p0,
        bandCount = Vector.length (#bandTypes r),
        bandTypes = #bandTypes r,
        geotransform = #geotransform p0,
        crs = #crs r,
        rasterType = #rasterType r,
        noData = #noData r,
        gdalMetadata = #gdalMetadata r,
        rpc = #rpc r,
        overviewCount = Vector.length (#pages r) - 1
      }
    end

  fun closeReader (r : reader) : unit =
    if !(#closed r) then ()
    else (#closed r := true; TiffStream.closeTiledReader (#tr r))

  fun readWindowPixels (r : reader, pageIdx : int, rect : Image.rect) : GR.t =
    let
      val () =
        if !(#closed r) then E.fail (E.FormatError, "GeoTiff reader is closed")
        else ()
      val () =
        if pageIdx < 0 orelse pageIdx >= Vector.length (#pages r) then
          E.failDetail (E.InvalidGeometry, "GeoTiff page index out of bounds", Int.toString pageIdx)
        else ()
      val pm = Vector.sub (#pages r, pageIdx)
      val () =
        if #x rect < 0 orelse #y rect < 0 orelse #width rect <= 0 orelse #height rect <= 0
           orelse IntInf.> (IntInf.+ (IntInf.fromInt (#x rect), IntInf.fromInt (#width rect)),
                            IntInf.fromInt (#width pm))
           orelse IntInf.> (IntInf.+ (IntInf.fromInt (#y rect), IntInf.fromInt (#height rect)),
                            IntInf.fromInt (#height pm))
        then E.fail (E.InvalidGeometry, "GeoTiff window rectangle out of page bounds")
        else ()
      val spp = Vector.length (#bandTypes r)
      val () = GR.checkDimensions (#limits r, #width rect, #height rect, spp)
      val raw = wrapTiff (fn () => TiffStream.readWindowBands (#tr r, pageIdx, rect))
      val nb = Vector.length (#bands raw)
      val () = GR.checkDimensions (#limits r, #width raw, #height raw, nb)
      val gt = #geotransform pm
      val (ox, oy) = GR.pixelToWorld gt (Real.fromInt (#x rect), Real.fromInt (#y rect))
      val winGt : GR.geotransform = {
        originX = ox,
        pixelWidth = #pixelWidth gt,
        rotX = #rotX gt,
        originY = oy,
        rotY = #rotY gt,
        pixelHeight = #pixelHeight gt
      }
      val metaVec = Vector.tabulate (nb, fn _ => {
        name = NONE, noData = #noData r, scale = 1.0, offset = 0.0, unit = NONE
      })
    in
      GR.makeWithLimits (#limits r) {
        width = #width raw,
        height = #height raw,
        geotransform = winGt,
        crs = #crs r,
        bands = #bands raw,
        meta = SOME metaVec,
        overviews = []
      }
    end

  fun selectOverviewPage (r : reader, targetResOpt : {targetPixelWidth : real, targetPixelHeight : real} option) : int =
    case targetResOpt of
      NONE => 0
    | SOME {targetPixelWidth, targetPixelHeight} =>
        if not (Real.isFinite targetPixelWidth andalso Real.isFinite targetPixelHeight)
           orelse targetPixelWidth <= 0.0 orelse targetPixelHeight <= 0.0
        then E.fail (E.InvalidGeometry, "target resolution must be finite and positive")
        else
          let
            val n = Vector.length (#pages r)
            val p0 = Vector.sub (#pages r, 0)
            fun pageArea (pm : page_meta) = #pixelResX pm * #pixelResY pm
            fun loop (i, bestIdx, bestArea) =
              if i >= n then bestIdx
              else
                let val pm = Vector.sub (#pages r, i) in
                  if #pixelResX pm <= targetPixelWidth * 1.05
                     andalso #pixelResY pm <= targetPixelHeight * 1.05
                  then
                    let val a = pageArea pm in
                      if bestIdx = 0 orelse a > bestArea then
                        loop (i + 1, i, a)
                      else
                        loop (i + 1, bestIdx, bestArea)
                    end
                  else loop (i + 1, bestIdx, bestArea)
                end
          in
            loop (1, 0, pageArea p0)
          end

  fun readWindowBboxAtResolution (r : reader, bbox : G.bbox, targetResOpt) : GR.t =
    let
      val () =
        if !(#closed r) then E.fail (E.FormatError, "GeoTiff reader is closed")
        else ()
      val () =
        if not (Real.isFinite (#minX bbox) andalso Real.isFinite (#minY bbox)
                andalso Real.isFinite (#maxX bbox) andalso Real.isFinite (#maxY bbox))
           orelse #minX bbox > #maxX bbox orelse #minY bbox > #maxY bbox
        then E.fail (E.InvalidGeometry, "bounding box must be finite and ordered")
        else ()
      val pageIdx = selectOverviewPage (r, targetResOpt)
      val pm = Vector.sub (#pages r, pageIdx)
      val gt = #geotransform pm
      val (c0, r0) = GR.worldToPixel gt (#minX bbox, #minY bbox)
      val (c1, r1) = GR.worldToPixel gt (#maxX bbox, #minY bbox)
      val (c2, r2) = GR.worldToPixel gt (#minX bbox, #maxY bbox)
      val (c3, r3) = GR.worldToPixel gt (#maxX bbox, #maxY bbox)
      val minC = Real.min (Real.min (c0, c1), Real.min (c2, c3))
      val maxC = Real.max (Real.max (c0, c1), Real.max (c2, c3))
      val minR = Real.min (Real.min (r0, r1), Real.min (r2, r3))
      val maxR = Real.max (Real.max (r0, r1), Real.max (r2, r3))
      val wR = Real.fromInt (#width pm)
      val hR = Real.fromInt (#height pm)
    in
      if not (Real.isFinite minC andalso Real.isFinite maxC
              andalso Real.isFinite minR andalso Real.isFinite maxR)
         orelse maxC <= 0.0 orelse minC >= wR orelse maxR <= 0.0 orelse minR >= hR
      then E.fail (E.InvalidGeometry, "requested bounding box does not intersect raster extent")
      else
        let
          val x0 = if minC <= 0.0 then 0 else Real.floor (Real.min (wR, minC + 1.0e~9))
          val y0 = if minR <= 0.0 then 0 else Real.floor (Real.min (hR, minR + 1.0e~9))
          val x1 = if maxC >= wR then #width pm else Real.ceil (Real.max (0.0, maxC - 1.0e~9))
          val y1 = if maxR >= hR then #height pm else Real.ceil (Real.max (0.0, maxR - 1.0e~9))
        in
          if x1 <= x0 orelse y1 <= y0 then
            E.fail (E.InvalidGeometry, "requested bounding box does not intersect raster extent")
          else
            readWindowPixels (r, pageIdx, {x = x0, y = y0, width = x1 - x0, height = y1 - y0})
        end
    end

  fun readWindowBbox (r : reader, bbox : G.bbox) : GR.t =
    readWindowBboxAtResolution (r, bbox, NONE)

  (* ---- Full GeoTIFF reading ---- *)

  fun readFromSource (lim : GR.limits) (src : ByteSource.source) : GR.t =
    let
      val r = openReaderFromSource lim src
    in
      (let
         val nPages = Vector.length (#pages r)
         fun readFullPage i =
           let val pm = Vector.sub (#pages r, i) in
             readWindowPixels (r, i, {x = 0, y = 0, width = #width pm, height = #height pm})
           end
         val base = readFullPage 0
         val ovs = List.tabulate (nPages - 1, fn i => readFullPage (i + 1))
         val () = closeReader r
       in
         GR.withOverviews ovs base
       end)
      handle e => (closeReader r handle _ => (); raise e)
    end

  fun readWithLimits (lim : GR.limits) (bytes : Word8Vector.vector) : GR.t =
    let
      val () =
        if Word8Vector.length bytes > #maxInputBytes lim then
          E.fail (E.LimitExceeded, "GeoTIFF input bytes exceed maxInputBytes")
        else ()
      val src = ByteSource.fromBytes bytes
    in
      readFromSource lim src
      handle e => (ByteSource.close src handle _ => (); raise e)
    end

  fun read (bytes : Word8Vector.vector) : GR.t =
    readWithLimits GR.defaultLimits bytes

  fun readFileWithLimits (lim : GR.limits) (path : string) : GR.t =
    let
      val src = ByteSource.fromFile path
    in
      (if IntInf.> (ByteSource.size src, IntInf.fromInt (#maxInputBytes lim)) then
         E.fail (E.LimitExceeded, "GeoTIFF file size exceeds maxInputBytes")
       else readFromSource lim src)
      handle e => (ByteSource.close src handle _ => (); raise e)
    end

  fun readFile (path : string) : GR.t =
    readFileWithLimits GR.defaultLimits path

  (* ---- GeoTIFF and COG Writing ---- *)

  fun bandTypeSpec (bt : GR.band_type) : int * int =
    case bt of
      GR.U8 => (8, 1)
    | GR.S8 => (8, 2)
    | GR.U16 => (16, 1)
    | GR.S16 => (16, 2)
    | GR.U32 => (32, 1)
    | GR.S32 => (32, 2)
    | GR.F32 => (32, 3)
    | GR.F64 => (64, 3)

  fun sliceBandTile (bd : Tiff.band_data, fullW : int, x0 : int, y0 : int, cw : int, ch : int) : Tiff.band_data =
    let
      val n = cw * ch
      fun copyGeneric (srcVec : 'a vector, dummy : 'a) : 'a vector =
        let
          val arr = Array.array (n, dummy)
          fun rLoop dy =
            if dy >= ch then ()
            else
              let
                val sRow = (y0 + dy) * fullW + x0
                val dRow = dy * cw
                fun cLoop dx =
                  if dx >= cw then ()
                  else (
                    Array.update (arr, dRow + dx, Vector.sub (srcVec, sRow + dx));
                    cLoop (dx + 1)
                  )
              in
                cLoop 0;
                rLoop (dy + 1)
              end
          val () = rLoop 0
        in
          Array.vector arr
        end
    in
      case bd of
        Tiff.BandU8 v =>
          let
            val arr = Word8Array.array (n, 0w0)
            fun rLoop dy =
              if dy >= ch then ()
              else
                let
                  val sl = Word8VectorSlice.slice (v, (y0 + dy) * fullW + x0, SOME cw)
                in
                  Word8ArraySlice.copyVec {src = sl, dst = arr, di = dy * cw};
                  rLoop (dy + 1)
                end
            val () = rLoop 0
          in
            Tiff.BandU8 (Word8Array.vector arr)
          end
      | Tiff.BandS8 v => Tiff.BandS8 (copyGeneric (v, 0))
      | Tiff.BandU16 v => Tiff.BandU16 (copyGeneric (v, 0))
      | Tiff.BandS16 v => Tiff.BandS16 (copyGeneric (v, 0))
      | Tiff.BandU32 v => Tiff.BandU32 (copyGeneric (v, 0w0))
      | Tiff.BandS32 v => Tiff.BandS32 (copyGeneric (v, Int32.fromInt 0))
      | Tiff.BandF32 v => Tiff.BandF32 (copyGeneric (v, 0.0))
      | Tiff.BandF64 v => Tiff.BandF64 (copyGeneric (v, 0.0))
    end

  fun buildExtraTagsForPage (opts : write_options, r : GR.t, isMainPage : bool) : Tiff.raw_tag list =
    let
      val order = #byteOrder opts
      val rtype = #rasterType opts
      val gtTags = encodeGeotransformTags (order, GR.geotransform r, rtype)
      val gkTags =
        if not isMainPage then []
        else
          case GR.crs r of
            SOME crs => encodeGeoKeys (order, crsToGeoKeys (crs, rtype))
          | NONE =>
              if rtype = PixelIsPoint then
                encodeGeoKeys (order, [{keyId = gkRasterType, value = GkShort 2}])
              else []
      val ndTags =
        case GR.noData (r, 0) of
          NONE => []
        | SOME nd =>
            let val s = if Real.isNan nd then "nan" else fmtReal nd
            in [makeAsciiTag (tagGdalNodata, s)] end
      val metaTags =
        if not isMainPage then []
        else
          case #gdalMetadata opts of
            NONE => []
          | SOME m => [makeAsciiTag (tagGdalMetadata, m)]
      val rpcTags =
        if not isMainPage then []
        else
          case #rpc opts of
            NONE => []
          | SOME rpc => [encodeRpcTag (order, rpc)]
    in
      gtTags @ gkTags @ ndTags @ metaTags @ rpcTags
    end

  fun writeInternal (opts : write_options, ifdsBeforeData : bool, sink : ByteSink.sink, raster : GR.t) : unit =
    let
      val tw = #tileWidth opts
      val th = #tileHeight opts
      val () =
        if tw <= 0 orelse th <= 0 then
          E.fail (E.InvalidGeometry, "tileWidth and tileHeight must be positive")
        else ()
      val ovs0 = GR.overviews raster
      val allPages =
        if not (List.null ovs0) then raster :: ovs0
        else if List.null (#overviewFactors opts) then [raster]
        else
          let
            val rw = GR.width raster
            val rh = GR.height raster
            fun validFactors ([], _, _, acc) = List.rev acc
              | validFactors (f :: fs, prevW, prevH, acc) =
                  if f < 2 then validFactors (fs, prevW, prevH, acc)
                  else
                    let
                      val ow = Int.max (1, rw div f)
                      val oh = Int.max (1, rh div f)
                    in
                      if ow < prevW orelse oh < prevH then
                        validFactors (fs, ow, oh, f :: acc)
                      else
                        validFactors (fs, prevW, prevH, acc)
                    end
            val sortedFactors = ListSort.sort Int.compare (#overviewFactors opts)
            val factors = validFactors (sortedFactors, rw, rh, [])
          in
            if List.null factors then [raster]
            else
              let val rWithOvs = GR.buildOverviews (raster, factors)
              in rWithOvs :: GR.overviews rWithOvs end
          end

      fun pageSpec (idx : int, pg : GR.t) =
        let
          val spp = GR.bandCount pg
          val bts = GR.bandTypes pg
          val bt0 = Vector.sub (bts, 0)
          val () =
            if Vector.exists (fn b => b <> bt0) bts then
              E.fail (E.InvalidGeometry, "GeoTIFF requires uniform band types across all bands")
            else ()
          val (bps, sf) = bandTypeSpec bt0
          val photo =
            if sf = 1 andalso (bps = 8 orelse bps = 16) andalso (spp = 3 orelse spp = 4)
            then 2 else 1
          val planar = spp > 1
          val tOpts : TiffStream.tiled_write_options = {
            byteOrder = #byteOrder opts,
            bigTiff = #bigTiff opts,
            compression = #compression opts,
            predictor = #predictor opts,
            tileWidth = tw,
            tileHeight = th,
            photometric = photo,
            planar = planar,
            ifdsBeforeData = ifdsBeforeData,
            dpi = NONE,
            orientation = NONE,
            exif = NONE,
            icc = NONE,
            extraTags = buildExtraTagsForPage (opts, pg, idx = 0)
          }
        in
          {
            width = GR.width pg,
            height = GR.height pg,
            samplesPerPixel = spp,
            bitsPerSample = bps,
            sampleFormat = sf,
            options = tOpts
          }
        end

      fun listMapi f xs =
        let
          fun go (_, [], acc) = List.rev acc
            | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
        in
          go (0, xs, [])
        end
      fun listAppi f xs =
        let
          fun go (_, []) = ()
            | go (i, y :: ys) = (f (i, y); go (i + 1, ys))
        in
          go (0, xs)
        end
      val pageSpecs = listMapi pageSpec allPages
      val wr = wrapTiff (fn () => TiffStream.openTiledWriterToSink {sink = sink, pages = pageSpecs})
    in
      (let
         fun writePage (pageIdx, pg) =
           let
             val pw = GR.width pg
             val ph = GR.height pg
             val spp = GR.bandCount pg
             val planar = spp > 1
             val bs = GR.bands pg
             val tilesX = (pw + tw - 1) div tw
             val tilesY = (ph + th - 1) div th
             fun loopY ty =
               if ty >= tilesY then ()
               else
                 let
                   val y0 = ty * th
                   val ch = Int.min (th, ph - y0)
                   fun loopX tx =
                     if tx >= tilesX then ()
                     else
                       let
                         val x0 = tx * tw
                         val cw = Int.min (tw, pw - x0)
                         val tileBands = Vector.map (fn bd =>
                           sliceBandTile (bd, pw, x0, y0, cw, ch)) bs
                         val rb : Tiff.raw_bands = {
                           width = cw, height = ch, samplesPerPixel = spp,
                           planar = planar, bands = tileBands
                         }
                       in
                         wrapTiff (fn () => TiffStream.writeTileBands (wr, pageIdx, tx, ty, rb));
                         loopX (tx + 1)
                       end
                 in
                   loopX 0;
                   loopY (ty + 1)
                 end
           in
             loopY 0
           end
         val () = listAppi writePage allPages
       in
         wrapTiff (fn () => TiffStream.closeTiledWriter wr)
       end)
      handle e => (TiffStream.closeTiledWriter wr handle _ => (); raise e)
    end

  fun writeCogToSink (opts : write_options) (sink : ByteSink.sink) (r : GR.t) : unit =
    writeInternal (opts, true, sink, r)

  fun writeWith (opts : write_options) (r : GR.t) : Word8Vector.vector =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeInternal (opts, false, sink, r)
    in
      finish ()
    end

  fun write (r : GR.t) : Word8Vector.vector =
    writeWith defaultWriteOptions r

  fun writeFile (path : string, r : GR.t) : unit =
    FileIo.writeBytes (path, write r)

  fun writeCogWith (opts : write_options) (r : GR.t) : Word8Vector.vector =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeCogToSink opts sink r
    in
      finish ()
    end

  fun writeCog (r : GR.t) : Word8Vector.vector =
    writeCogWith defaultWriteOptions r

  fun writeCogFile (path : string, r : GR.t) : unit =
    FileIo.withAtomicFile path (fn sink => writeCogToSink defaultWriteOptions sink r)

  (* ---- PROJ GeoTIFF Shift-Grid Loader ---- *)

  fun detectShiftGridBandLayout (gdalMetaOpt : string option) : {eastBand : int, northBand : int, scale : real} =
    case gdalMetaOpt of
      NONE => {eastBand = 0, northBand = 1, scale = 1.0}
    | SOME xml =>
        let
          val low = Ascii.toLower xml
          val latIs0 = String.isSubstring "sample=\"0\">latitude_offset" low
                       andalso String.isSubstring "sample=\"1\">longitude_offset" low
          val inDegrees = String.isSubstring "degrees" low andalso not (String.isSubstring "arc-seconds" low)
        in
          {
            eastBand = if latIs0 then 1 else 0,
            northBand = if latIs0 then 0 else 1,
            scale = if inDegrees then 3600.0 else 1.0
          }
        end

  fun rasterToShiftGrid (gdalMetaOpt : string option, r : GR.t) : P.shift_grid =
    let
      val w = GR.width r
      val h = GR.height r
      val nb = GR.bandCount r
      val () =
        if nb < 2 then
          E.failDetail (E.DatumUnsupported, "GeoTIFF shift grid requires at least 2 bands",
            Int.toString nb)
        else if w < 2 orelse h < 2 then
          E.fail (E.DatumUnsupported, "GeoTIFF shift grid must be at least 2x2")
        else ()
      val gt = GR.geotransform r
      val () =
        if Real.abs (#rotX gt) > 1.0e~12 orelse Real.abs (#rotY gt) > 1.0e~12 then
          E.fail (E.DatumUnsupported, "rotated GeoTIFF shift grids are unsupported")
        else ()
      val {eastBand, northBand, scale} = detectShiftGridBandLayout gdalMetaOpt
      val flipX = #pixelWidth gt < 0.0
      val flipY = #pixelHeight gt < 0.0
      val (c0x, c0y) = GR.pixelCenterToWorld gt (0, 0)
      val (c1x, c1y) = GR.pixelCenterToWorld gt (w - 1, h - 1)
      val lonMinDeg = if flipX then c1x else c0x
      val latMinDeg = if flipY then c1y else c0y
      val dLonDeg = Real.abs (#pixelWidth gt)
      val dLatDeg = Real.abs (#pixelHeight gt)
      val () =
        if dLonDeg <= 0.0 orelse dLatDeg <= 0.0 then
          E.fail (E.DatumUnsupported, "GeoTIFF shift grid pixel spacing must be positive")
        else ()
      val ndEast = GR.noData (r, eastBand)
      val ndNorth = GR.noData (r, northBand)
      val eastVals = GR.getBandReals (r, eastBand)
      val northVals = GR.getBandReals (r, northBand)
      val n = w * h
      fun buildShiftVec (vals : real vector, ndOpt : real option) : real vector =
        let
          val arr = Array.array (n, 0.0)
          fun rLoop row =
            if row >= h then ()
            else
              let
                val sy = if flipY then h - 1 - row else row
                val srcRow = sy * w
                val dstRow = row * w
                fun cLoop col =
                  if col >= w then ()
                  else
                    let
                      val sx = if flipX then w - 1 - col else col
                      val v = Vector.sub (vals, srcRow + sx)
                      val outV =
                        if GR.isNoDataValue (ndOpt, v) orelse not (Real.isFinite v) then 0.0
                        else v * scale
                    in
                      Array.update (arr, dstRow + col, outV);
                      cLoop (col + 1)
                    end
              in
                cLoop 0;
                rLoop (row + 1)
              end
          val () = rLoop 0
        in
          Array.vector arr
        end
      val dLonVec = buildShiftVec (eastVals, ndEast)
      val dLatVec = buildShiftVec (northVals, ndNorth)
    in
      P.makeShiftGrid {
        lonMinDeg = lonMinDeg,
        latMinDeg = latMinDeg,
        dLonDeg = dLonDeg,
        dLatDeg = dLatDeg,
        cols = w,
        rows = h,
        dLonArcSec = dLonVec,
        dLatArcSec = dLatVec
      }
    end

  fun loadShiftGridFromSource (lim : GR.limits) (src : ByteSource.source) : P.shift_grid =
    let
      val rdr = openReaderFromSource lim src
    in
      (let
         val meta = readerMetadata rdr
         val r = readWindowPixels (rdr, 0, {x = 0, y = 0, width = #width meta, height = #height meta})
         val () = closeReader rdr
       in
         rasterToShiftGrid (#gdalMetadata meta, r)
       end)
      handle e => (closeReader rdr handle _ => (); raise e)
    end

  fun loadShiftGridWithLimits (lim : GR.limits) (bytes : Word8Vector.vector) : P.shift_grid =
    let
      val () =
        if Word8Vector.length bytes > #maxInputBytes lim then
          E.fail (E.LimitExceeded, "GeoTIFF shift-grid input exceeds maxInputBytes")
        else ()
      val src = ByteSource.fromBytes bytes
    in
      loadShiftGridFromSource lim src
      handle e => (ByteSource.close src handle _ => (); raise e)
    end

  fun loadShiftGrid (bytes : Word8Vector.vector) : P.shift_grid =
    loadShiftGridWithLimits GR.defaultLimits bytes

  fun loadShiftGridFile (path : string) : P.shift_grid =
    let
      val src = ByteSource.fromFile path
    in
      loadShiftGridFromSource GR.defaultLimits src
      handle e => (ByteSource.close src handle _ => (); raise e)
    end
end
