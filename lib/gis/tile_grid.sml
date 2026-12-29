(* Web Mercator Slippy Map (XYZ/TMS/Quadkey), Open Location Code (Plus Codes),
   and Military Grid Reference System (MGRS/UTM/UPS) for `lib/gis`
   (docs/plans/lib/gis.md, M8).

   Implements: TILE_GRID *)
structure TileGrid :> TILE_GRID =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure P = Proj

  fun failCell msg = E.fail (E.InvalidGridCell, msg)
  fun failGeom msg = E.fail (E.InvalidGeometry, msg)

  val pi = Math.pi
  val degToRad = pi / 180.0
  val radToDeg = 180.0 / pi
  val maxMercLat = 85.05112877980659
  val maxZoom = 29

  (* ---- Web Mercator Slippy Map (XYZ / TMS / Quadkey) ---- *)

  type tile = {
    z : int,
    x : int,
    y : int
  }

  fun pow2Int z =
    let
      fun loop (0, acc) = acc
        | loop (k, acc) = loop (k - 1, acc * 2)
    in
      loop (z, 1)
    end

  fun checkZoom z =
    if z < 0 orelse z > maxZoom then
      failCell ("tile zoom must be in 0..29, got " ^ Int.toString z)
    else ()

  fun checkTile ({z, x, y} : tile) =
    let
      val _ = checkZoom z
      val n = pow2Int z
    in
      if x < 0 orelse x >= n orelse y < 0 orelse y >= n then
        failCell ("tile coordinates out of range for zoom " ^ Int.toString z)
      else n
    end

  fun wrapLon lon =
    let
      val r = Real.rem (lon + 180.0, 360.0)
      val r' = if r < 0.0 then r + 360.0 else r
    in
      r' - 180.0
    end

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun sinh x = 0.5 * (Math.exp x - Math.exp (~x))

  fun lonLatToTile z (lonDeg, latDeg) =
    let
      val _ = checkZoom z
      val _ =
        if Real.isFinite lonDeg andalso Real.isFinite latDeg
           andalso latDeg >= ~90.0 andalso latDeg <= 90.0
        then ()
        else failCell "invalid coordinate in TileGrid.lonLatToTile"
      val n = pow2Int z
      val nf = Real.fromInt n
      val lon = wrapLon lonDeg
      val lat = clamp (~maxMercLat, maxMercLat, latDeg)
      val latRad = lat * degToRad
      val fx = (lon + 180.0) / 360.0 * nf
      val tanTerm = Math.sin latRad / Math.cos latRad
      val fy = (1.0 - Math.ln (tanTerm + 1.0 / Math.cos latRad) / pi) * 0.5 * nf
      val ix = Int.max (0, Int.min (n - 1, Real.floor fx))
      val iy = Int.max (0, Int.min (n - 1, Real.floor fy))
    in
      {z = z, x = ix, y = iy}
    end

  fun tileToBounds (t as {z, x, y} : tile) : G.bbox =
    let
      val n = checkTile t
      val nf = Real.fromInt n
      val lonW = Real.fromInt x / nf * 360.0 - 180.0
      val lonE = Real.fromInt (x + 1) / nf * 360.0 - 180.0
      fun yToLat yf =
        let val arg = pi * (1.0 - 2.0 * yf / nf)
        in Math.atan (sinh arg) * radToDeg end
      val latN = yToLat (Real.fromInt y)
      val latS = yToLat (Real.fromInt (y + 1))
    in
      {minX = lonW, minY = latS, maxX = lonE, maxY = latN}
    end

  fun tileToPolygon t =
    let
      val b = tileToBounds t
      val ring = Vector.fromList [
        G.xy (#minX b, #minY b),
        G.xy (#maxX b, #minY b),
        G.xy (#maxX b, #maxY b),
        G.xy (#minX b, #maxY b),
        G.xy (#minX b, #minY b)
      ]
    in
      G.withSrid (SOME 4326) (G.polygon {exterior = ring, holes = Vector.fromList []})
    end

  fun xyzToTms (t as {z, x, y}) =
    let val n = checkTile t
    in {z = z, x = x, y = n - 1 - y} end

  val tmsToXyz = xyzToTms

  fun tileToQuadkey (t as {z, x, y}) =
    let
      val _ = checkTile t
      val buf = CharBuf.new z
      fun loop i =
        if i <= 0 then CharBuf.toString buf
        else
          let
            val mask = pow2Int (i - 1)
            val dx = if (x div mask) mod 2 = 1 then 1 else 0
            val dy = if (y div mask) mod 2 = 1 then 2 else 0
            val digit = Char.chr (Char.ord #"0" + dx + dy)
          in
            CharBuf.pushChar (buf, digit);
            loop (i - 1)
          end
    in
      loop z
    end

  fun quadkeyToTile qk =
    let
      val z = String.size qk
      val _ = checkZoom z
      fun loop (i, x, y) =
        if i >= z then {z = z, x = x, y = y}
        else
          let
            val ch = String.sub (qk, i)
            val bit = pow2Int (z - 1 - i)
          in
            case ch of
              #"0" => loop (i + 1, x, y)
            | #"1" => loop (i + 1, x + bit, y)
            | #"2" => loop (i + 1, x, y + bit)
            | #"3" => loop (i + 1, x + bit, y + bit)
            | _ => failCell ("invalid quadkey character at offset " ^ Int.toString i)
          end
    in
      loop (0, 0, 0)
    end

  fun tilesForBoundsWith (lim : L.limits) z (b : G.bbox) : tile vector =
    let
      val _ = L.validate lim
      val _ = checkZoom z
      val _ =
        if Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
           andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
           andalso #minX b <= #maxX b andalso #minY b <= #maxY b
        then ()
        else failGeom "invalid bounding box in TileGrid.tilesForBounds"
      val n = pow2Int z
      val nf = Real.fromInt n
      val minLat = clamp (~maxMercLat, maxMercLat, #minY b)
      val maxLat = clamp (~maxMercLat, maxMercLat, #maxY b)
      val minLon = clamp (~180.0, 180.0, #minX b)
      val maxLon = clamp (~180.0, 180.0, #maxX b)
      fun xToLon xf = xf / nf * 360.0 - 180.0
      fun yToLat yf = Math.atan (sinh (pi * (1.0 - 2.0 * yf / nf))) * radToDeg
      fun latToYRaw lat =
        let
          val rad = lat * degToRad
          val fy = (1.0 - Math.ln (Math.sin rad / Math.cos rad + 1.0 / Math.cos rad) / pi) * 0.5 * nf
        in
          Real.floor (clamp (0.0, nf, fy))
        end
      val x0Raw = Int.max (0, Int.min (n - 1, Real.floor (clamp (0.0, nf, (minLon + 180.0) / 360.0 * nf))))
      val x0 =
        if x0Raw + 1 < n andalso xToLon (Real.fromInt (x0Raw + 1)) <= minLon then x0Raw + 1
        else x0Raw
      val x1Raw = Real.floor (clamp (0.0, nf, (maxLon + 180.0) / 360.0 * nf))
      val x1 =
        if x1Raw > x0 andalso xToLon (Real.fromInt x1Raw) >= maxLon then
          Int.max (x0, Int.min (n - 1, x1Raw - 1))
        else
          Int.max (x0, Int.min (n - 1, x1Raw))
      val y0Raw = Int.max (0, Int.min (n - 1, latToYRaw maxLat))
      val y0 =
        if y0Raw + 1 < n andalso yToLat (Real.fromInt (y0Raw + 1)) >= maxLat then y0Raw + 1
        else y0Raw
      val y1Raw = latToYRaw minLat
      val y1 =
        if y1Raw > y0 andalso yToLat (Real.fromInt y1Raw) <= minLat then
          Int.max (y0, Int.min (n - 1, y1Raw - 1))
        else
          Int.max (y0, Int.min (n - 1, y1Raw))
      val cols = IntInf.fromInt (x1 - x0 + 1)
      val rows = IntInf.fromInt (y1 - y0 + 1)
      val total = IntInf.* (cols, rows)
      val cap = IntInf.fromInt (#maxGridCells lim)
      val _ =
        if IntInf.> (total, cap) then
          E.failDetail (E.LimitExceeded, "maxGridCells limit exceeded in TileGrid.tilesForBounds",
            IntInf.toString total ^ " > " ^ Int.toString (#maxGridCells lim))
        else ()
      fun buildRow (y, x, acc) =
        if x > x1 then acc
        else buildRow (y, x + 1, {z = z, x = x, y = y} :: acc)
      fun buildAll (y, acc) =
        if y > y1 then Vector.fromList (List.rev acc)
        else buildAll (y + 1, buildRow (y, x0, acc))
    in
      buildAll (y0, [])
    end

  fun tilesForBounds z b = tilesForBoundsWith L.defaults z b

  (* ---- Open Location Code (Plus Codes) ---- *)

  type olc_area = {
    lonDeg : real,
    latDeg : real,
    bbox : G.bbox,
    codeLength : int
  }

  val olcAlphabet = "23456789CFGHJMPQRVWX"
  val olcEncodingBase = 20
  val olcGridCols = 4
  val olcGridRows = 5
  val olcSeparatorPos = 8
  val olcPairCodeLength = 10
  val olcMaxDigitCount = 15

  val olcCharMap : int vector =
    let
      val arr = Array.array (256, ~1)
      fun fill i =
        if i >= 20 then ()
        else
          let
            val ch = String.sub (olcAlphabet, i)
            val lo = Char.toLower ch
          in
            Array.update (arr, Char.ord ch, i);
            Array.update (arr, Char.ord lo, i);
            fill (i + 1)
          end
    in
      fill 0;
      Array.vector arr
    end

  fun olcIndex ch =
    let val c = Char.ord ch
    in if c < 0 orelse c >= 256 then ~1 else Vector.sub (olcCharMap, c) end

  fun olcPairRes step =
    case step of
      0 => 20.0
    | 1 => 1.0
    | 2 => 0.05
    | 3 => 0.0025
    | _ => 0.000125

  fun olcComputeLatPrecision codeLen =
    if codeLen <= 10 then
      let
        val pairExp = (codeLen div ~2) + 2
        fun pow20 p =
          if p = 0 then 1.0
          else if p > 0 then 20.0 * pow20 (p - 1)
          else pow20 (p + 1) / 20.0
      in
        pow20 pairExp
      end
    else
      let
        fun pow5 0 = 1.0
          | pow5 k = 5.0 * pow5 (k - 1)
      in
        0.000125 / pow5 (codeLen - 10)
      end

  fun checkOlcLen len =
    if len < 2 orelse len > olcMaxDigitCount orelse (len < olcPairCodeLength andalso len mod 2 <> 0) then
      failCell ("invalid OLC code length: " ^ Int.toString len)
    else ()

  fun encodeOlc codeLength (lonDeg, latDeg) =
    let
      val _ = checkOlcLen codeLength
      val _ =
        if Real.isFinite lonDeg andalso Real.isFinite latDeg
           andalso latDeg >= ~90.0 andalso latDeg <= 90.0
        then ()
        else failCell "invalid coordinates in TileGrid.encodeOlc"
      val lat0 =
        if Real.>= (latDeg, 90.0) then 90.0 - olcComputeLatPrecision codeLength
        else latDeg
      val lon0 = wrapLon lonDeg
      val latVal = clamp (0.0, 180.0 - 1.0e~15, lat0 + 90.0)
      val lonVal = clamp (0.0, 360.0 - 1.0e~15, wrapLon lon0 + 180.0)
      (* Integer grid units at maximum precision: 20^3*5^5 = 25000000 lat, 20^3*4^5 = 8192000 lon *)
      val gridRowsPow = 3125    (* 5^5 *)
      val gridColsPow = 1024    (* 4^5 *)
      val pairScaleLat = 8000 * gridRowsPow  (* 25000000, < 2^30 *)
      val pairScaleLon = 8000 * gridColsPow  (* 8192000,  < 2^30 *)
      val pairScaleLatInf = IntInf.fromInt pairScaleLat
      val pairScaleLonInf = IntInf.fromInt pairScaleLon
      val latWhole = Int.max (0, Int.min (179, Real.floor latVal))
      val latFrac = Real.max (0.0, latVal - Real.fromInt latWhole)
      val latFracInt = Real.floor (latFrac * Real.fromInt pairScaleLat + 1.0e~9)
      val lonWhole = Int.max (0, Int.min (359, Real.floor lonVal))
      val lonFrac = Real.max (0.0, lonVal - Real.fromInt lonWhole)
      val lonFracInt = Real.floor (lonFrac * Real.fromInt pairScaleLon + 1.0e~9)
      val latRawInf = IntInf.+ (IntInf.* (IntInf.fromInt latWhole, pairScaleLatInf),
                                IntInf.fromInt latFracInt)
      val lonRawInf = IntInf.+ (IntInf.* (IntInf.fromInt lonWhole, pairScaleLonInf),
                                IntInf.fromInt lonFracInt)
      val latInt = IntInf.max (0, IntInf.min (IntInf.- (IntInf.* (180, pairScaleLatInf), 1), latRawInf))
      val lonInt = IntInf.max (0, IntInf.min (IntInf.- (IntInf.* (360, pairScaleLonInf), 1), lonRawInf))
      val baseInf = IntInf.fromInt olcEncodingBase
      val gridRowsInf = IntInf.fromInt olcGridRows
      val gridColsInf = IntInf.fromInt olcGridCols
      val digits = Array.array (15, #"0")
      fun fillGrid (i, lv, cv) =
        if i <= 10 then (lv, cv)
        else
          let
            val r = IntInf.toInt (IntInf.mod (lv, gridRowsInf))
            val c = IntInf.toInt (IntInf.mod (cv, gridColsInf))
            val idx = r * olcGridCols + c
          in
            Array.update (digits, i - 1, String.sub (olcAlphabet, idx));
            fillGrid (i - 1, IntInf.div (lv, gridRowsInf), IntInf.div (cv, gridColsInf))
          end
      val (lv1, cv1) = fillGrid (15, latInt, lonInt)
      fun fillPairs (step, lv, cv) =
        if step < 0 then ()
        else
          let
            val r = IntInf.toInt (IntInf.mod (lv, baseInf))
            val c = IntInf.toInt (IntInf.mod (cv, baseInf))
          in
            Array.update (digits, step * 2, String.sub (olcAlphabet, r));
            Array.update (digits, step * 2 + 1, String.sub (olcAlphabet, c));
            fillPairs (step - 1, IntInf.div (lv, baseInf), IntInf.div (cv, baseInf))
          end
      val () = fillPairs (4, lv1, cv1)
      val buf = CharBuf.new (Int.max (codeLength + 1, olcSeparatorPos + 1))
      fun emit i =
        if i >= Int.max (codeLength, olcSeparatorPos) then CharBuf.toString buf
        else
          let
            val _ = if i = olcSeparatorPos then CharBuf.pushChar (buf, #"+") else ()
            val ch = if i < codeLength then Array.sub (digits, i) else #"0"
          in
            CharBuf.pushChar (buf, ch);
            emit (i + 1)
          end
      val res = emit 0
    in
      if codeLength <= olcSeparatorPos then res ^ "+" else res
    end

  fun findPlusPos s =
    let
      val n = String.size s
      fun loop (i, found) =
        if i >= n then found
        else if String.sub (s, i) = #"+" then
          case found of
            NONE => loop (i + 1, SOME i)
          | SOME _ => SOME ~2  (* multiple '+' *)
        else loop (i + 1, found)
    in
      loop (0, NONE)
    end

  fun isValidOlc s =
    let
      val n = String.size s
    in
      case findPlusPos s of
        NONE => false
      | SOME ~2 => false
      | SOME sep =>
          if sep > olcSeparatorPos orelse sep mod 2 = 1 then false
          else if n - sep - 1 = 1 then false
          else
            let
              (* Strip separator and check prefix padding (even-aligned pairs only) + suffix *)
              fun checkBefore (i, sawZero) : bool option =
                if i >= sep then SOME sawZero
                else
                  let val ch = String.sub (s, i)
                  in
                    if ch = #"0" then
                      if sep < olcSeparatorPos then NONE
                      else if not sawZero andalso (i < 2 orelse i mod 2 <> 0) then NONE
                      else checkBefore (i + 1, true)
                    else if sawZero then NONE
                    else if olcIndex ch >= 0 then checkBefore (i + 1, false)
                    else NONE
                  end
              fun checkAfter i =
                if i >= n then true
                else if olcIndex (String.sub (s, i)) >= 0 then checkAfter (i + 1)
                else false
              val digitCount = n - 1
            in
              digitCount >= 2 andalso (n - sep - 1) <= olcMaxDigitCount - olcSeparatorPos
              andalso
              (case checkBefore (0, false) of
                 NONE => false
               | SOME sawZero =>
                   if sawZero andalso sep <> n - 1 then false
                   else checkAfter (sep + 1))
              andalso
              (if sep = 0 andalso n - 1 < 2 then false else true)
            end
    end

  fun isFullOlc s =
    if not (isValidOlc s) then false
    else
      case findPlusPos s of
        SOME sep =>
          if sep <> olcSeparatorPos then false
          else
            let
              val latFirst = olcIndex (String.sub (s, 0))
              val lonFirst = olcIndex (String.sub (s, 1))
            in
              latFirst >= 0 andalso latFirst * 20 < 180
              andalso lonFirst >= 0 andalso lonFirst * 20 < 360
            end
      | NONE => false

  fun isShortOlc s =
    if not (isValidOlc s) then false
    else
      case findPlusPos s of
        SOME sep => sep < olcSeparatorPos
      | NONE => false

  fun decodeOlc s =
    if not (isFullOlc s) then
      failCell ("invalid or non-full OLC code: " ^ s)
    else
      let
        val clean =
          CharVector.map Char.toUpper (String.translate (fn #"+" => "" | #"0" => "" | c => String.str c) s)
        val n = Int.min (olcMaxDigitCount, String.size clean)
        val pairDigits = Int.min (olcPairCodeLength, n)
        fun accumPairs (i, latLo, lonLo, latRes, lonRes) =
          if i >= pairDigits then (latLo, lonLo, latRes, lonRes)
          else
            let
              val step = i div 2
              val place = olcPairRes step
              val latD = Real.fromInt (olcIndex (String.sub (clean, i))) * place
              val lonD = Real.fromInt (olcIndex (String.sub (clean, i + 1))) * place
            in
              accumPairs (i + 2, latLo + latD, lonLo + lonD, place, place)
            end
        val (lat0, lon0, latRes0, lonRes0) = accumPairs (0, ~90.0, ~180.0, 20.0, 20.0)
        fun accumGrid (i, latLo, lonLo, latRes, lonRes) =
          if i >= n then (latLo, lonLo, latRes, lonRes)
          else
            let
              val idx = olcIndex (String.sub (clean, i))
              val row = idx div olcGridCols
              val col = idx mod olcGridCols
              val lr = latRes / Real.fromInt olcGridRows
              val cr = lonRes / Real.fromInt olcGridCols
            in
              accumGrid (i + 1, latLo + Real.fromInt row * lr, lonLo + Real.fromInt col * cr, lr, cr)
            end
        val (latLo, lonLo, latH, lonW) = accumGrid (olcPairCodeLength, lat0, lon0, latRes0, lonRes0)
        val latHi = Real.min (90.0, latLo + latH)
        val lonHi = Real.min (180.0, lonLo + lonW)
      in
        {
          lonDeg = 0.5 * (lonLo + lonHi),
          latDeg = 0.5 * (latLo + latHi),
          bbox = {minX = lonLo, minY = latLo, maxX = lonHi, maxY = latHi},
          codeLength = n
        }
      end

  fun shortenOlc (code, (refLonDeg, refLatDeg)) =
    if not (isFullOlc code) then
      failCell ("shortenOlc requires a valid full OLC code: " ^ code)
    else if String.isSubstring "0" code then
      failCell "cannot shorten padded OLC code"
    else if not (Real.isFinite refLonDeg) orelse not (Real.isFinite refLatDeg)
            orelse refLatDeg < ~90.0 orelse refLatDeg > 90.0 then
      failCell "invalid reference coordinate in shortenOlc"
    else
      let
        val upper = String.map Char.toUpper code
        val area = decodeOlc upper
      in
        if #codeLength area < 6 then upper
        else
          let
            val refLon = wrapLon refLonDeg
            val range = Real.max (Real.abs (#latDeg area - refLatDeg), Real.abs (#lonDeg area - refLon))
            fun tryTrim [] = upper
              | tryTrim (trim :: rest) =
                  let
                    val res = olcPairRes (trim div 2 - 1)
                  in
                    if range < res * 0.3 then
                      String.extract (upper, trim, NONE)
                    else
                      tryTrim rest
                  end
          in
            tryTrim [8, 6, 4, 2]
          end
      end

  fun recoverNearestOlc (shortCode, (refLonDeg, refLatDeg)) =
    if not (isValidOlc shortCode) then
      failCell ("invalid OLC code in recoverNearestOlc: " ^ shortCode)
    else if not (Real.isFinite refLonDeg) orelse not (Real.isFinite refLatDeg)
            orelse refLatDeg < ~90.0 orelse refLatDeg > 90.0 then
      failCell "invalid reference coordinate in recoverNearestOlc"
    else
      let
        val upper = String.map Char.toUpper shortCode
      in
        if isFullOlc upper then upper
        else
          let
            val sep = Option.valOf (findPlusPos upper)
            val prefixLen = olcSeparatorPos - sep
            val refLon = wrapLon refLonDeg
            val refFull = encodeOlc olcPairCodeLength (refLon, refLatDeg)
            val candidate = String.substring (refFull, 0, prefixLen) ^ upper
            val area = decodeOlc candidate
            val res =
              if prefixLen = 2 then 20.0
              else if prefixLen = 4 then 1.0
              else if prefixLen = 6 then 0.05
              else 0.0025
            val halfRes = 0.5 * res
            val latDiff = #latDeg area - refLatDeg
            val latAdj =
              if latDiff > halfRes andalso #latDeg area - res >= ~90.0 then #latDeg area - res
              else if latDiff < ~halfRes andalso #latDeg area + res <= 90.0 then #latDeg area + res
              else #latDeg area
            val lonDiff = #lonDeg area - refLon
            val lonAdj =
              if lonDiff > halfRes then #lonDeg area - res
              else if lonDiff < ~halfRes then #lonDeg area + res
              else #lonDeg area
          in
            encodeOlc (#codeLength area) (lonAdj, latAdj)
          end
      end

  (* ---- Military Grid Reference System (MGRS / UTM / UPS) ---- *)

  type utm_coord = {
    zone : int,
    isNorth : bool,
    band : char,
    easting : real,
    northing : real
  }

  type mgrs_decoded = {
    lonDeg : real,
    latDeg : real,
    bbox : G.bbox,
    precision : int
  }

  val mgrsBands = "CDEFGHJKLMNPQRSTUVWX"
  val utmRowOdd = "ABCDEFGHJKLMNPQRSTUV"
  val utmRowEven = "FGHJKLMNPQRSTUVABCDE"
  val utmColSets = Vector.fromList ["STUVWXYZ", "ABCDEFGH", "JKLMNPQR"]
  val upsNorthCols = "RSTUXYZABCFGHJ"
  val upsNorthRows = "ABCDEFGHJKLMNP"
  val upsSouthCols = "JKLPQRSTUXYZABCFGHJKLPQR"
  val upsSouthRows = "ABCDEFGHJKLMNPQRSTUVWXYZ"

  fun findChar (s : string, ch : char) : int option =
    let
      val n = String.size s
      fun loop i =
        if i >= n then NONE
        else if String.sub (s, i) = ch then SOME i
        else loop (i + 1)
    in
      loop 0
    end

  fun latToBand latDeg =
    if latDeg < ~80.0 orelse latDeg >= 84.0 then
      failCell ("latitude outside UTM band range [-80, 84): " ^ Real.toString latDeg)
    else if latDeg >= 72.0 then #"X"
    else
      let val idx = Int.max (0, Int.min (18, Real.floor ((latDeg + 80.0) / 8.0)))
      in String.sub (mgrsBands, idx) end

  fun bandLatRange band =
    case findChar (mgrsBands, band) of
      NONE => failCell ("invalid MGRS latitude band: " ^ String.str band)
    | SOME idx =>
        let
          val minLat = ~80.0 + Real.fromInt idx * 8.0
          val maxLat = if idx = 19 then 84.0 else minLat + 8.0
        in
          (minLat, maxLat)
        end

  fun utmZoneFor (lonDeg, latDeg) =
    let
      val lon = wrapLon lonDeg
      val band = latToBand latDeg
      val z0 = ((Real.floor ((lon + 180.0) / 6.0)) mod 60) + 1
    in
      if band = #"V" andalso lon >= 3.0 andalso lon < 12.0 then 32
      else if band = #"X" then
        if lon >= 0.0 andalso lon < 9.0 then 31
        else if lon >= 9.0 andalso lon < 21.0 then 33
        else if lon >= 21.0 andalso lon < 33.0 then 35
        else if lon >= 33.0 andalso lon < 42.0 then 37
        else z0
      else z0
    end

  fun utmParams (zone, isNorth) =
    {
      lat0Deg = 0.0,
      lon0Deg = Real.fromInt (zone - 1) * 6.0 - 177.0,
      lat1Deg = 0.0,
      lat2Deg = 0.0,
      k0 = 0.9996,
      x0 = 500000.0,
      y0 = if isNorth then 0.0 else 10000000.0,
      aziDeg = 0.0,
      rectifiedGridAngleDeg = 0.0,
      heightMeters = 0.0,
      south = not isNorth,
      zone = SOME zone,
      noUoff = false,
      sweep = NONE
    }

  fun upsParams isNorth =
    {
      lat0Deg = if isNorth then 90.0 else ~90.0,
      lon0Deg = 0.0,
      lat1Deg = 0.0,
      lat2Deg = 0.0,
      k0 = 0.994,
      x0 = 2000000.0,
      y0 = 2000000.0,
      aziDeg = 0.0,
      rectifiedGridAngleDeg = 0.0,
      heightMeters = 0.0,
      south = not isNorth,
      zone = NONE,
      noUoff = false,
      sweep = NONE
    }

  fun padDigits (width, n) =
    let
      val s = Int.toString n
      val pad = width - String.size s
      fun zeros 0 acc = acc
        | zeros k acc = zeros (k - 1) (#"0" :: acc)
    in
      if pad <= 0 then s else String.implode (zeros pad []) ^ s
    end

  fun pow10Int p =
    let
      fun loop (0, acc) = acc
        | loop (k, acc) = loop (k - 1, acc * 10)
    in
      loop (p, 1)
    end

  fun formatMgrsDigitsFromMeters (precision, eMeters, nMeters) =
    if precision = 0 then ""
    else
      let
        val divFactor = pow10Int (5 - precision)
        val eRem = (eMeters mod 100000) div divFactor
        val nRem = (nMeters mod 100000) div divFactor
        val modLim = pow10Int precision
      in
        padDigits (precision, eRem mod modLim) ^ padDigits (precision, nRem mod modLim)
      end

  fun checkMgrsPrec p =
    if p < 0 orelse p > 5 then
      failCell ("MGRS precision must be in 0..5, got " ^ Int.toString p)
    else ()

  fun encodeMgrs precision (lonDeg, latDeg) =
    let
      val _ = checkMgrsPrec precision
      val _ =
        if Real.isFinite lonDeg andalso Real.isFinite latDeg
           andalso latDeg >= ~90.0 andalso latDeg <= 90.0
        then ()
        else failCell "invalid coordinates in TileGrid.encodeMgrs"
      val lon = wrapLon lonDeg
    in
      if latDeg >= 84.0 orelse latDeg < ~80.0 then
        let
          val isNorth = latDeg >= 84.0
          val (easting, northing) =
            P.forward (D.wgs84, C.PolarStereographic, upsParams isNorth) (lon, latDeg)
          val _ =
            if Real.isFinite easting andalso Real.isFinite northing
               andalso easting >= 0.0 andalso easting < 4000000.0
               andalso northing >= 0.0 andalso northing < 4000000.0
            then ()
            else failCell "UPS coordinate out of MGRS grid"
          val eMeters = Real.floor easting
          val nMeters = Real.floor northing
          val col = eMeters div 100000
          val row = nMeters div 100000
          val zoneChar =
            if isNorth then (if eMeters < 2000000 then #"Y" else #"Z")
            else (if eMeters < 2000000 then #"A" else #"B")
          val (colChar, rowChar) =
            if isNorth then
              let
                val ci = col - 13
                val ri = row - 13
              in
                if ci < 0 orelse ci >= String.size upsNorthCols
                   orelse ri < 0 orelse ri >= String.size upsNorthRows
                then failCell "UPS north coordinate out of MGRS grid"
                else (String.sub (upsNorthCols, ci), String.sub (upsNorthRows, ri))
              end
            else
              let
                val ci = col - 8
                val ri = row - 8
              in
                if ci < 0 orelse ci >= String.size upsSouthCols
                   orelse ri < 0 orelse ri >= String.size upsSouthRows
                then failCell "UPS south coordinate out of MGRS grid"
                else (String.sub (upsSouthCols, ci), String.sub (upsSouthRows, ri))
              end
        in
          String.str zoneChar ^ String.str colChar ^ String.str rowChar ^
          formatMgrsDigitsFromMeters (precision, eMeters, nMeters)
        end
      else
        let
          val zone = utmZoneFor (lon, latDeg)
          val band = latToBand latDeg
          val isNorth = latDeg >= 0.0
          val (easting, northing0) =
            P.forward (D.wgs84, C.TransverseMercator, utmParams (zone, isNorth)) (lon, latDeg)
          val northing = if northing0 < 0.0 then 0.0 else northing0
          val _ =
            if Real.isFinite easting andalso Real.isFinite northing
               andalso easting >= 100000.0 andalso easting < 900000.0
               andalso northing >= 0.0 andalso northing <= 10000000.0
            then ()
            else failCell "UTM easting out of 100km column range"
          val eMeters = Real.floor easting
          val nMeters = Real.floor northing
          val col = eMeters div 100000
          val row = (nMeters div 100000) mod 20
          val colSet = Vector.sub (utmColSets, zone mod 3)
          val rowAlphabet = if zone mod 2 = 1 then utmRowOdd else utmRowEven
          val ci = col - 1
          val _ =
            if ci < 0 orelse ci >= 8 then
              failCell "UTM easting out of 100km column range"
            else ()
          val colChar = String.sub (colSet, ci)
          val rowChar = String.sub (rowAlphabet, row)
        in
          padDigits (2, zone) ^ String.str band ^ String.str colChar ^ String.str rowChar ^
          formatMgrsDigitsFromMeters (precision, eMeters, nMeters)
        end
    end

  fun fromUtm precision {zone, isNorth, easting, northing} =
    let
      val _ = checkMgrsPrec precision
      val _ =
        if Real.isFinite easting andalso Real.isFinite northing then ()
        else failCell "non-finite UTM/UPS coordinates in TileGrid.fromUtm"
    in
      if zone = 0 then
        let
          val _ =
            if easting >= 0.0 andalso easting < 4000000.0
               andalso northing >= 0.0 andalso northing < 4000000.0
            then ()
            else failCell "UPS coordinates out of MGRS grid bounds"
          val (lon, lat) = P.inverseProj (D.wgs84, C.PolarStereographic, upsParams isNorth) (easting, northing)
        in
          encodeMgrs precision (lon, lat)
        end
      else if zone >= 1 andalso zone <= 60 then
        let
          val _ =
            if easting >= 100000.0 andalso easting < 900000.0
               andalso northing >= 0.0 andalso northing <= 10000000.0
            then ()
            else failCell "UTM coordinates out of MGRS grid bounds"
          val (lon, lat) = P.inverseProj (D.wgs84, C.TransverseMercator, utmParams (zone, isNorth)) (easting, northing)
          val band = latToBand lat
          val eMeters = Real.floor easting
          val nMeters = Real.floor northing
          val col = eMeters div 100000
          val row = (nMeters div 100000) mod 20
          val colSet = Vector.sub (utmColSets, zone mod 3)
          val rowAlphabet = if zone mod 2 = 1 then utmRowOdd else utmRowEven
          val ci = col - 1
          val _ =
            if ci < 0 orelse ci >= 8 then
              failCell "UTM coordinates out of MGRS grid bounds"
            else ()
        in
          padDigits (2, zone) ^ String.str band ^
          String.str (String.sub (colSet, ci)) ^
          String.str (String.sub (rowAlphabet, row)) ^
          formatMgrsDigitsFromMeters (precision, eMeters, nMeters)
        end
      else
        failCell ("invalid UTM zone (expected 0 for UPS or 1..60): " ^ Int.toString zone)
    end

  fun parseDigits s =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then acc
        else
          let val c = Char.ord (String.sub (s, i)) - Char.ord #"0"
          in
            if c < 0 orelse c > 9 then failCell "non-digit in MGRS numeric part"
            else loop (i + 1, acc * 10 + c)
          end
    in
      loop (0, 0)
    end

  fun stripMgrsSpaces s =
    String.translate (fn #" " => "" | #"\t" => "" | c => String.str (Char.toUpper c)) s

  fun parseMgrsRaw raw =
    let
      val s = stripMgrsSpaces raw
      val n = String.size s
      val _ = if n < 3 then failCell ("MGRS string too short: " ^ raw) else ()
      val c0 = String.sub (s, 0)
    in
      if c0 = #"A" orelse c0 = #"B" orelse c0 = #"Y" orelse c0 = #"Z" then
        (* UPS polar zone *)
        let
          val isNorth = (c0 = #"Y" orelse c0 = #"Z")
          val colChar = String.sub (s, 1)
          val rowChar = String.sub (s, 2)
          val rest = String.extract (s, 3, NONE)
          val rLen = String.size rest
          val _ =
            if rLen mod 2 <> 0 orelse rLen > 10 then
              failCell ("invalid MGRS precision digits length: " ^ raw)
            else ()
          val prec = rLen div 2
          val half = prec
          val eDig = if prec = 0 then 0 else parseDigits (String.substring (rest, 0, half))
          val nDig = if prec = 0 then 0 else parseDigits (String.substring (rest, half, half))
          val scale = pow10Int (5 - prec)
          val (colIdx, rowIdx) =
            if isNorth then
              let
                val ci =
                  case findChar (upsNorthCols, colChar) of
                    SOME i => i
                  | NONE => failCell ("invalid UPS north column letter: " ^ String.str colChar)
                val ri =
                  case findChar (upsNorthRows, rowChar) of
                    SOME i => i
                  | NONE => failCell ("invalid UPS north row letter: " ^ String.str rowChar)
              in
                (ci + 13, ri + 13)
              end
            else
              let
                fun findSouthCol () =
                  let
                    val start = if c0 = #"A" then 0 else 12
                    val stop = if c0 = #"A" then 12 else 24
                    fun loop i =
                      if i >= stop then failCell ("invalid UPS south column letter: " ^ String.str colChar)
                      else if String.sub (upsSouthCols, i) = colChar then i
                      else loop (i + 1)
                  in
                    loop start
                  end
                val ci = findSouthCol ()
                val ri =
                  case findChar (upsSouthRows, rowChar) of
                    SOME i => i
                  | NONE => failCell ("invalid UPS south row letter: " ^ String.str rowChar)
              in
                (ci + 8, ri + 8)
              end
          val _ =
            if isNorth andalso ((c0 = #"Y" andalso colIdx >= 20) orelse (c0 = #"Z" andalso colIdx < 20)) then
              failCell "UPS zone/column mismatch"
            else ()
          val eastBase = Real.fromInt colIdx * 100000.0 + Real.fromInt (eDig * scale)
          val northBase = Real.fromInt rowIdx * 100000.0 + Real.fromInt (nDig * scale)
          val cellM = Real.fromInt scale
        in
          ({zone = 0, isNorth = isNorth, band = c0,
            easting = eastBase + 0.5 * cellM, northing = northBase + 0.5 * cellM},
           eastBase, northBase, cellM, prec)
        end
      else
        (* UTM zone 1 or 2 digits followed by band + 2 square letters *)
        let
          val (zone, idxAfterZone) =
            if n >= 5 andalso Char.isDigit c0 andalso Char.isDigit (String.sub (s, 1)) then
              (parseDigits (String.substring (s, 0, 2)), 2)
            else if n >= 4 andalso Char.isDigit c0 then
              (parseDigits (String.substring (s, 0, 1)), 1)
            else
              failCell ("invalid MGRS zone prefix: " ^ raw)
          val _ =
            if zone < 1 orelse zone > 60 then
              failCell ("MGRS zone out of 1..60: " ^ Int.toString zone)
            else ()
          val band = String.sub (s, idxAfterZone)
          val (minBandLat, maxBandLat) = bandLatRange band
          val isNorth = band >= #"N"
          val colChar = String.sub (s, idxAfterZone + 1)
          val rowChar = String.sub (s, idxAfterZone + 2)
          val rest = String.extract (s, idxAfterZone + 3, NONE)
          val rLen = String.size rest
          val _ =
            if rLen mod 2 <> 0 orelse rLen > 10 then
              failCell ("invalid MGRS precision digits length: " ^ raw)
            else ()
          val prec = rLen div 2
          val eDig = if prec = 0 then 0 else parseDigits (String.substring (rest, 0, prec))
          val nDig = if prec = 0 then 0 else parseDigits (String.substring (rest, prec, prec))
          val scale = pow10Int (5 - prec)
          val colSet = Vector.sub (utmColSets, zone mod 3)
          val rowAlphabet = if zone mod 2 = 1 then utmRowOdd else utmRowEven
          val colIdx =
            case findChar (colSet, colChar) of
              SOME i => i + 1
            | NONE => failCell ("invalid MGRS column letter for zone: " ^ String.str colChar)
          val rowMod20 =
            case findChar (rowAlphabet, rowChar) of
              SOME i => i
            | NONE => failCell ("invalid MGRS row letter: " ^ String.str rowChar)
          val eastBase = Real.fromInt colIdx * 100000.0 + Real.fromInt (eDig * scale)
          val rowOffset = Real.fromInt rowMod20 * 100000.0 + Real.fromInt (nDig * scale)
          (* Select the 2,000,000 m cycle that places the northing inside the latitude band *)
          fun pickCycle (k, bestN, bestErr) =
            if k > 6 then bestN
            else
              let
                val candN = Real.fromInt k * 2000000.0 + rowOffset
                val (_, latCand) =
                  P.inverseProj (D.wgs84, C.TransverseMercator, utmParams (zone, isNorth))
                    (eastBase + 0.5 * Real.fromInt scale, candN + 0.5 * Real.fromInt scale)
                val midBand = 0.5 * (minBandLat + maxBandLat)
                val err =
                  if latCand >= minBandLat - 0.1 andalso latCand <= maxBandLat + 0.1 then
                    Real.abs (latCand - midBand)
                  else
                    1000.0 + Real.abs (latCand - midBand)
              in
                if err < bestErr then pickCycle (k + 1, candN, err)
                else pickCycle (k + 1, bestN, bestErr)
              end
          val northBase = pickCycle (0, rowOffset, 1.0e30)
          val cellM = Real.fromInt scale
        in
          ({zone = zone, isNorth = isNorth, band = band,
            easting = eastBase + 0.5 * cellM, northing = northBase + 0.5 * cellM},
           eastBase, northBase, cellM, prec)
        end
    end

  fun toUtm mgrs = #1 (parseMgrsRaw mgrs)

  fun decodeMgrs mgrs =
    let
      val (u, eastBase, northBase, cellM, prec) = parseMgrsRaw mgrs
      val (method, params) =
        if #zone u = 0 then (C.PolarStereographic, upsParams (#isNorth u))
        else (C.TransverseMercator, utmParams (#zone u, #isNorth u))
      fun inv (e, n) = P.inverseProj (D.wgs84, method, params) (e, n)
      val (lonC, latC) = inv (#easting u, #northing u)
      val (lon0, lat0) = inv (eastBase, northBase)
      val (lon1, lat1) = inv (eastBase + cellM, northBase)
      val (lon2, lat2) = inv (eastBase + cellM, northBase + cellM)
      val (lon3, lat3) = inv (eastBase, northBase + cellM)
      val minX = Real.min (Real.min (lon0, lon1), Real.min (lon2, lon3))
      val maxX = Real.max (Real.max (lon0, lon1), Real.max (lon2, lon3))
      val minY = Real.min (Real.min (lat0, lat1), Real.min (lat2, lat3))
      val maxY = Real.max (Real.max (lat0, lat1), Real.max (lat2, lat3))
    in
      {
        lonDeg = lonC,
        latDeg = latC,
        bbox = {minX = minX, minY = minY, maxX = maxX, maxY = maxY},
        precision = prec
      }
    end
end
