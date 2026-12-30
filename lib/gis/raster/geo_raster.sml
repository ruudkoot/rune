(* Multi-band georeferenced raster data model, affine geotransforms,
   NoData metadata, overview pyramids, and lossless Image.t bridges
   (docs/plans/lib/gis.md, M13).

   Implements: GEO_RASTER *)
structure GeoRaster :> GEO_RASTER =
struct
  structure E = GisError
  structure G = GeoGeom
  structure B = Binary
  structure BF = BinaryFloat

  datatype band_type = U8 | S8 | U16 | S16 | U32 | S32 | F32 | F64
  datatype band_data = datatype Tiff.band_data

  type geotransform = {
    originX : real,
    pixelWidth : real,
    rotX : real,
    originY : real,
    rotY : real,
    pixelHeight : real
  }

  type band_meta = {
    name : string option,
    noData : real option,
    scale : real,
    offset : real,
    unit : string option
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxBands : int,
    maxTotalSamples : int,
    maxInputBytes : int
  }

  datatype t = Raster of {
    width : int,
    height : int,
    geotransform : geotransform,
    crs : Crs.t option,
    bands : band_data vector,
    meta : band_meta vector,
    overviews : t list
  }

  val defaultLimits : limits = {
    maxWidth = 65535,
    maxHeight = 65535,
    maxPixels = 16777216,
    maxBands = 256,
    maxTotalSamples = 16777216,
    maxInputBytes = 67108864
  }

  val strictLimits : limits = {
    maxWidth = 4096,
    maxHeight = 4096,
    maxPixels = 1048576,
    maxBands = 64,
    maxTotalSamples = 1048576,
    maxInputBytes = 4194304
  }

  fun fromTiffLimits (tl : Tiff.limits) : limits =
    let
      val mp = Int.max (1, #maxPixels tl)
    in
      {
        maxWidth = Int.max (1, #maxWidth tl),
        maxHeight = Int.max (1, #maxHeight tl),
        maxPixels = mp,
        maxBands = 256,
        maxTotalSamples = mp,
        maxInputBytes = Int.max (1024, #maxMetadataBytes tl)
      }
    end

  fun toTiffLimits (lim : limits) : Tiff.limits = {
    maxWidth = #maxWidth lim,
    maxHeight = #maxHeight lim,
    maxPixels = #maxPixels lim,
    maxPages = 1024,
    maxMetadataBytes = #maxInputBytes lim
  }

  fun fromGisLimits (gl : GisLimits.limits) : limits =
    let
      val cells = Int.max (1, #maxGridCells gl)
      val maxPlatInt =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)
      val clampedBytes =
        IntInf.toInt (IntInf.min (maxPlatInt, IntInf.max (IntInf.fromInt 1, #maxInputBytes gl)))
    in
      {
        maxWidth = 65535,
        maxHeight = 65535,
        maxPixels = cells,
        maxBands = 256,
        maxTotalSamples = cells,
        maxInputBytes = clampedBytes
      }
    end

  val maxPlatformIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun checkDimensions (lim : limits, w : int, h : int, b : int) : unit =
    if w <= 0 orelse h <= 0 orelse b <= 0 then
      E.fail (E.InvalidGeometry, "raster dimensions and band count must be positive")
    else if #maxWidth lim <= 0 orelse w > #maxWidth lim then
      E.failDetail (E.LimitExceeded, "raster width exceeds maxWidth",
        Int.toString w ^ " > " ^ Int.toString (#maxWidth lim))
    else if #maxHeight lim <= 0 orelse h > #maxHeight lim then
      E.failDetail (E.LimitExceeded, "raster height exceeds maxHeight",
        Int.toString h ^ " > " ^ Int.toString (#maxHeight lim))
    else if #maxBands lim <= 0 orelse b > #maxBands lim then
      E.failDetail (E.LimitExceeded, "raster bandCount exceeds maxBands",
        Int.toString b ^ " > " ^ Int.toString (#maxBands lim))
    else
      let
        val npixInf = IntInf.* (IntInf.fromInt w, IntInf.fromInt h)
        val totalInf = IntInf.* (npixInf, IntInf.fromInt b)
      in
        if #maxPixels lim <= 0
           orelse IntInf.> (npixInf, IntInf.fromInt (#maxPixels lim))
           orelse IntInf.> (npixInf, maxPlatformIntInf)
        then
          E.failDetail (E.LimitExceeded, "raster pixel count exceeds maxPixels",
            Int.toString w ^ "x" ^ Int.toString h)
        else if #maxTotalSamples lim <= 0
                orelse IntInf.> (totalInf, IntInf.fromInt (#maxTotalSamples lim))
        then
          E.failDetail (E.LimitExceeded, "raster total samples exceed maxTotalSamples",
            IntInf.toString npixInf ^ " * " ^ Int.toString b)
        else ()
      end

  fun validateBandMeta (m : band_meta) : unit =
    if Real.isFinite (#scale m) andalso Real.isFinite (#offset m) then ()
    else E.fail (E.InvalidGeometry, "band scale and offset must be finite")

  val defaultBandMeta : band_meta = {
    name = NONE,
    noData = NONE,
    scale = 1.0,
    offset = 0.0,
    unit = NONE
  }

  val identityGeotransform : geotransform = {
    originX = 0.0,
    pixelWidth = 1.0,
    rotX = 0.0,
    originY = 0.0,
    rotY = 0.0,
    pixelHeight = ~1.0
  }

  fun validateGeotransform (gt : geotransform) : unit =
    if Real.isFinite (#originX gt)
       andalso Real.isFinite (#pixelWidth gt)
       andalso Real.isFinite (#rotX gt)
       andalso Real.isFinite (#originY gt)
       andalso Real.isFinite (#rotY gt)
       andalso Real.isFinite (#pixelHeight gt)
    then ()
    else E.fail (E.InvalidGeometry, "geotransform parameters must be finite")

  fun northUpGeotransform {originX, originY, pixelWidth, pixelHeightAbs} : geotransform =
    if not (Real.isFinite originX andalso Real.isFinite originY
            andalso Real.isFinite pixelWidth andalso Real.isFinite pixelHeightAbs)
       orelse pixelWidth <= 0.0 orelse pixelHeightAbs <= 0.0
    then E.fail (E.InvalidGeometry, "northUpGeotransform requires finite positive pixel sizes")
    else
      {
        originX = originX,
        pixelWidth = pixelWidth,
        rotX = 0.0,
        originY = originY,
        rotY = 0.0,
        pixelHeight = ~pixelHeightAbs
      }

  fun bandType (bd : band_data) : band_type =
    case bd of
      Tiff.BandU8 _ => U8
    | Tiff.BandS8 _ => S8
    | Tiff.BandU16 _ => U16
    | Tiff.BandS16 _ => S16
    | Tiff.BandU32 _ => U32
    | Tiff.BandS32 _ => S32
    | Tiff.BandF32 _ => F32
    | Tiff.BandF64 _ => F64

  fun bandLength (bd : band_data) : int =
    case bd of
      Tiff.BandU8 v => Word8Vector.length v
    | Tiff.BandS8 v => Vector.length v
    | Tiff.BandU16 v => Vector.length v
    | Tiff.BandS16 v => Vector.length v
    | Tiff.BandU32 v => Vector.length v
    | Tiff.BandS32 v => Vector.length v
    | Tiff.BandF32 v => Vector.length v
    | Tiff.BandF64 v => Vector.length v

  fun bandTypeName bt =
    case bt of
      U8 => "U8"
    | S8 => "S8"
    | U16 => "U16"
    | S16 => "S16"
    | U32 => "U32"
    | S32 => "S32"
    | F32 => "F32"
    | F64 => "F64"

  fun clampRoundInt (lo : int, hi : int, x : real) : int =
    if Real.isNan x then lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else
      let val r = Real.round x in
        if r < lo then lo else if r > hi then hi else r
      end

  fun realToWord32 (x : real) : Word32.word =
    if Real.isNan x orelse x <= 0.0 then 0w0
    else if x >= 4294967295.0 then 0wxFFFFFFFF
    else
      let
        val iv = Real.toLargeInt IEEEReal.TO_NEAREST x
        val lo = IntInf.toInt (IntInf.mod (iv, IntInf.fromInt 65536))
        val hi = IntInf.toInt (IntInf.div (iv, IntInf.fromInt 65536))
      in
        Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
      end

  fun realToInt32 (x : real) : Int32.int =
    if Real.isNan x then Int32.fromInt 0
    else if x <= ~2147483648.0 then valOf Int32.minInt
    else if x >= 2147483647.0 then valOf Int32.maxInt
    else Int32.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)

  fun readBandAt (bd : band_data, idx : int) : real =
    case bd of
      Tiff.BandU8 v => Real.fromInt (Word8.toInt (Word8Vector.sub (v, idx)))
    | Tiff.BandS8 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandS16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU32 v => B.word32ToReal (Vector.sub (v, idx))
    | Tiff.BandS32 v => Real.fromLargeInt (Int32.toLarge (Vector.sub (v, idx)))
    | Tiff.BandF32 v => Vector.sub (v, idx)
    | Tiff.BandF64 v => Vector.sub (v, idx)

  fun buildBand (bt : band_type, n : int, f : int -> real) : band_data =
    case bt of
      U8 => Tiff.BandU8 (Word8Vector.tabulate (n, fn i => Word8.fromInt (clampRoundInt (0, 255, f i))))
    | S8 => Tiff.BandS8 (Vector.tabulate (n, fn i => clampRoundInt (~128, 127, f i)))
    | U16 => Tiff.BandU16 (Vector.tabulate (n, fn i => clampRoundInt (0, 65535, f i)))
    | S16 => Tiff.BandS16 (Vector.tabulate (n, fn i => clampRoundInt (~32768, 32767, f i)))
    | U32 => Tiff.BandU32 (Vector.tabulate (n, fn i => realToWord32 (f i)))
    | S32 => Tiff.BandS32 (Vector.tabulate (n, fn i => realToInt32 (f i)))
    | F32 => Tiff.BandF32 (Vector.tabulate (n, f))
    | F64 => Tiff.BandF64 (Vector.tabulate (n, f))

  fun makeWithLimits (lim : limits) {width, height, geotransform, crs, bands, meta, overviews} : t =
    let
      val nb = Vector.length bands
      val () = checkDimensions (lim, width, height, nb)
      val () = validateGeotransform geotransform
      val npix = width * height
      val () =
        Vector.app (fn bd =>
          if bandLength bd <> npix then
            E.fail (E.InvalidGeometry, "band length does not match width * height")
          else ()) bands
      val metaVec =
        case meta of
          NONE => Vector.tabulate (nb, fn _ => defaultBandMeta)
        | SOME mv =>
            if Vector.length mv <> nb then
              E.fail (E.InvalidGeometry, "band meta length does not match band count")
            else (Vector.app validateBandMeta mv; mv)
    in
      Raster {
        width = width,
        height = height,
        geotransform = geotransform,
        crs = crs,
        bands = bands,
        meta = metaVec,
        overviews = overviews
      }
    end

  fun make spec = makeWithLimits defaultLimits spec

  fun tabulateWithLimits (lim : limits)
      {width, height, bandCount, bandType = bt, geotransform, crs, noData} f =
    let
      val () = checkDimensions (lim, width, height, bandCount)
      val () = validateGeotransform geotransform
      val npix = width * height
      val bands = Vector.tabulate (bandCount, fn b =>
        buildBand (bt, npix, fn i => f (b, i mod width, i div width)))
      val m : band_meta = {
        name = NONE, noData = noData, scale = 1.0, offset = 0.0, unit = NONE
      }
      val metaVec = Vector.tabulate (bandCount, fn _ => m)
    in
      Raster {
        width = width,
        height = height,
        geotransform = geotransform,
        crs = crs,
        bands = bands,
        meta = metaVec,
        overviews = []
      }
    end

  fun tabulate spec f = tabulateWithLimits defaultLimits spec f

  fun constant {width, height, bandCount, bandType, geotransform, crs, noData, value} =
    tabulate {
      width = width, height = height, bandCount = bandCount,
      bandType = bandType, geotransform = geotransform,
      crs = crs, noData = noData
    } (fn _ => value)

  fun fromRawBands {raw : Tiff.raw_bands, geotransform, crs, noData} =
    let
      val nb = Vector.length (#bands raw)
      val metaOpt =
        case noData of
          NONE => NONE
        | SOME ndv =>
            if Vector.length ndv <> nb then
              E.fail (E.InvalidGeometry, "noData vector length does not match band count")
            else
              SOME (Vector.map (fn nd => {
                name = NONE, noData = nd, scale = 1.0, offset = 0.0, unit = NONE
              }) ndv)
    in
      make {
        width = #width raw,
        height = #height raw,
        geotransform = geotransform,
        crs = crs,
        bands = #bands raw,
        meta = metaOpt,
        overviews = []
      }
    end

  fun toRawBands (Raster r) : Tiff.raw_bands = {
    width = #width r,
    height = #height r,
    samplesPerPixel = Vector.length (#bands r),
    planar = Vector.length (#bands r) > 1,
    bands = #bands r
  }

  fun width (Raster r) = #width r
  fun height (Raster r) = #height r
  fun bandCount (Raster r) = Vector.length (#bands r)
  fun bandTypes (Raster r) = Vector.map bandType (#bands r)
  fun geotransform (Raster r) = #geotransform r
  fun crs (Raster r) = #crs r
  fun bands (Raster r) = #bands r
  fun overviews (Raster r) = #overviews r

  fun withGeotransform gt (Raster r) =
    (validateGeotransform gt;
     Raster {
       width = #width r, height = #height r, geotransform = gt,
       crs = #crs r, bands = #bands r, meta = #meta r, overviews = #overviews r
     })

  fun withCrs c (Raster r) =
    Raster {
      width = #width r, height = #height r, geotransform = #geotransform r,
      crs = c, bands = #bands r, meta = #meta r, overviews = #overviews r
    }

  fun checkBandIdx (r, idx) =
    if idx < 0 orelse idx >= bandCount r then
      E.failDetail (E.InvalidGeometry, "band index out of bounds", Int.toString idx)
    else ()

  fun checkPixelIdx (r, col, row) =
    if col < 0 orelse col >= width r orelse row < 0 orelse row >= height r then
      E.failDetail (E.InvalidGeometry, "pixel coordinate out of bounds",
        Int.toString col ^ "," ^ Int.toString row)
    else ()

  fun band (r as Raster rr, idx) = (checkBandIdx (r, idx); Vector.sub (#bands rr, idx))

  fun withBands bs (r as Raster rr) =
    let
      val nb = Vector.length (#bands rr)
      val npix = #width rr * #height rr
    in
      if Vector.length bs <> nb then
        E.fail (E.InvalidGeometry, "band count does not match raster")
      else
        (Vector.app (fn bd =>
           if bandLength bd <> npix then
             E.fail (E.InvalidGeometry, "band length does not match width * height")
           else ()) bs;
         Raster {
           width = #width rr,
           height = #height rr,
           geotransform = #geotransform rr,
           crs = #crs rr,
           bands = bs,
           meta = #meta rr,
           overviews = #overviews rr
         })
    end

  fun bandMeta (r as Raster rr, idx) = (checkBandIdx (r, idx); Vector.sub (#meta rr, idx))

  fun withBandMeta (idx, m) (r as Raster rr) =
    let
      val () = checkBandIdx (r, idx)
      val () = validateBandMeta m
      val meta' = Vector.tabulate (Vector.length (#meta rr), fn i =>
        if i = idx then m else Vector.sub (#meta rr, i))
    in
      Raster {
        width = #width rr, height = #height rr, geotransform = #geotransform rr,
        crs = #crs rr, bands = #bands rr, meta = meta', overviews = #overviews rr
      }
    end

  fun noData (r, idx) = #noData (bandMeta (r, idx))

  fun withNoData (idx, nd) r =
    let val m = bandMeta (r, idx) in
      withBandMeta (idx, {
        name = #name m, noData = nd, scale = #scale m,
        offset = #offset m, unit = #unit m
      }) r
    end

  fun withOverviews ovs (Raster r) =
    Raster {
      width = #width r, height = #height r, geotransform = #geotransform r,
      crs = #crs r, bands = #bands r, meta = #meta r, overviews = ovs
    }

  fun isNoDataValue (ndOpt : real option, v : real) : bool =
    case ndOpt of
      NONE => Real.isNan v
    | SOME nd =>
        if Real.isNan nd then Real.isNan v
        else Real.isNan v orelse Real.== (v, nd)

  fun downsampleByFactor (r as Raster rr, factor : int) : t =
    let
      val () =
        if factor < 2 then E.fail (E.InvalidGeometry, "overview factor must be >= 2")
        else ()
      val w = #width rr
      val h = #height rr
      val ow = Int.max (1, w div factor)
      val oh = Int.max (1, h div factor)
      val gt = #geotransform rr
      val sx = Real.fromInt w / Real.fromInt ow
      val sy = Real.fromInt h / Real.fromInt oh
      val ogt : geotransform = {
        originX = #originX gt,
        pixelWidth = #pixelWidth gt * sx,
        rotX = #rotX gt * sy,
        originY = #originY gt,
        rotY = #rotY gt * sx,
        pixelHeight = #pixelHeight gt * sy
      }
      val wInf = IntInf.fromInt w
      val hInf = IntInf.fromInt h
      val owInf = IntInf.fromInt ow
      val ohInf = IntInf.fromInt oh
      val nb = Vector.length (#bands rr)
      val obands = Vector.tabulate (nb, fn b =>
        let
          val bd = Vector.sub (#bands rr, b)
          val nd = #noData (Vector.sub (#meta rr, b))
          val bt = bandType bd
          val fillNd = case nd of SOME x => x | NONE => 0.0
          fun sampleCell i =
            let
              val ox = i mod ow
              val oy = i div ow
              val x0 = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt ox, wInf), owInf))
              val x1 = Int.min (w, Int.max (x0 + 1,
                IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt (ox + 1), wInf), owInf))))
              val y0 = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt oy, hInf), ohInf))
              val y1 = Int.min (h, Int.max (y0 + 1,
                IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt (oy + 1), hInf), ohInf))))
              fun loopY (y, sum, cnt) =
                if y >= y1 then (sum, cnt)
                else
                  let
                    fun loopX (x, s, c) =
                      if x >= x1 then (s, c)
                      else
                        let val v = readBandAt (bd, y * w + x) in
                          if isNoDataValue (nd, v) then loopX (x + 1, s, c)
                          else loopX (x + 1, s + v, c + 1)
                        end
                    val (s', c') = loopX (x0, sum, cnt)
                  in
                    loopY (y + 1, s', c')
                  end
              val (sum, cnt) = loopY (y0, 0.0, 0)
            in
              if cnt = 0 then fillNd else sum / Real.fromInt cnt
            end
        in
          buildBand (bt, ow * oh, sampleCell)
        end)
    in
      Raster {
        width = ow,
        height = oh,
        geotransform = ogt,
        crs = #crs rr,
        bands = obands,
        meta = #meta rr,
        overviews = []
      }
    end

  fun buildOverviews (r, factors) =
    let
      val ovs = List.map (fn f => downsampleByFactor (r, f)) factors
    in
      withOverviews ovs r
    end

  fun getSample (r as Raster rr, bandIdx, col, row) =
    let
      val () = checkBandIdx (r, bandIdx)
      val () = checkPixelIdx (r, col, row)
      val bd = Vector.sub (#bands rr, bandIdx)
    in
      readBandAt (bd, row * #width rr + col)
    end

  fun isNoData (r as Raster rr, bandIdx, col, row) =
    let
      val v = getSample (r, bandIdx, col, row)
      val nd = #noData (Vector.sub (#meta rr, bandIdx))
    in
      isNoDataValue (nd, v)
    end

  fun getScaled (r as Raster rr, bandIdx, col, row) =
    let
      val v = getSample (r, bandIdx, col, row)
      val m = Vector.sub (#meta rr, bandIdx)
    in
      if isNoDataValue (#noData m, v) then NONE
      else SOME (v * #scale m + #offset m)
    end

  fun mapBand (bandIdx, f) (r as Raster rr) =
    let
      val () = checkBandIdx (r, bandIdx)
      val w = #width rr
      val h = #height rr
      val npix = w * h
      val oldBd = Vector.sub (#bands rr, bandIdx)
      val bt = bandType oldBd
      val newBd = buildBand (bt, npix, fn i =>
        f (i mod w, i div w, readBandAt (oldBd, i)))
      val bands' = Vector.tabulate (Vector.length (#bands rr), fn b =>
        if b = bandIdx then newBd else Vector.sub (#bands rr, b))
    in
      Raster {
        width = w, height = h, geotransform = #geotransform rr,
        crs = #crs rr, bands = bands', meta = #meta rr, overviews = #overviews rr
      }
    end

  fun setSample (r as Raster rr, bandIdx, col, row, v) =
    let
      val () = checkBandIdx (r, bandIdx)
      val () = checkPixelIdx (r, col, row)
      val target = row * #width rr + col
      val oldBd = Vector.sub (#bands rr, bandIdx)
      val newBd =
        case oldBd of
          Tiff.BandU8 vec =>
            let val bv = Word8.fromInt (clampRoundInt (0, 255, v)) in
              Tiff.BandU8 (Word8Vector.tabulate (Word8Vector.length vec, fn i =>
                if i = target then bv else Word8Vector.sub (vec, i)))
            end
        | Tiff.BandS8 vec =>
            let val iv = clampRoundInt (~128, 127, v) in
              Tiff.BandS8 (Vector.tabulate (Vector.length vec, fn i =>
                if i = target then iv else Vector.sub (vec, i)))
            end
        | Tiff.BandU16 vec =>
            let val iv = clampRoundInt (0, 65535, v) in
              Tiff.BandU16 (Vector.tabulate (Vector.length vec, fn i =>
                if i = target then iv else Vector.sub (vec, i)))
            end
        | Tiff.BandS16 vec =>
            let val iv = clampRoundInt (~32768, 32767, v) in
              Tiff.BandS16 (Vector.tabulate (Vector.length vec, fn i =>
                if i = target then iv else Vector.sub (vec, i)))
            end
        | Tiff.BandU32 vec =>
            let val wv = realToWord32 v in
              Tiff.BandU32 (Vector.tabulate (Vector.length vec, fn i =>
                if i = target then wv else Vector.sub (vec, i)))
            end
        | Tiff.BandS32 vec =>
            let val iv = realToInt32 v in
              Tiff.BandS32 (Vector.tabulate (Vector.length vec, fn i =>
                if i = target then iv else Vector.sub (vec, i)))
            end
        | Tiff.BandF32 vec =>
            Tiff.BandF32 (Vector.tabulate (Vector.length vec, fn i =>
              if i = target then v else Vector.sub (vec, i)))
        | Tiff.BandF64 vec =>
            Tiff.BandF64 (Vector.tabulate (Vector.length vec, fn i =>
              if i = target then v else Vector.sub (vec, i)))
      val bands' = Vector.tabulate (Vector.length (#bands rr), fn b =>
        if b = bandIdx then newBd else Vector.sub (#bands rr, b))
    in
      Raster {
        width = #width rr, height = #height rr, geotransform = #geotransform rr,
        crs = #crs rr, bands = bands', meta = #meta rr, overviews = #overviews rr
      }
    end

  fun getBandReals (r as Raster rr, bandIdx) =
    let
      val () = checkBandIdx (r, bandIdx)
      val bd = Vector.sub (#bands rr, bandIdx)
      val n = bandLength bd
    in
      case bd of
        Tiff.BandF32 v => v
      | Tiff.BandF64 v => v
      | _ => Vector.tabulate (n, fn i => readBandAt (bd, i))
    end

  fun pixelToWorld (gt : geotransform) (col : real, row : real) : real * real =
    (
      #originX gt + col * #pixelWidth gt + row * #rotX gt,
      #originY gt + col * #rotY gt + row * #pixelHeight gt
    )

  fun pixelCenterToWorld (gt : geotransform) (col : int, row : int) : real * real =
    pixelToWorld gt (Real.fromInt col + 0.5, Real.fromInt row + 0.5)

  fun worldToPixel (gt : geotransform) (wx : real, wy : real) : real * real =
    let
      val a = #pixelWidth gt
      val b = #rotX gt
      val c = #rotY gt
      val d = #pixelHeight gt
      val ox = #originX gt
      val oy = #originY gt
    in
      if not (Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
              andalso Real.isFinite d andalso Real.isFinite ox andalso Real.isFinite oy) then
        E.fail (E.TopologyError, "singular geotransform matrix")
      else if Real.== (b, 0.0) andalso Real.== (c, 0.0) then
        if Real.== (a, 0.0) orelse Real.== (d, 0.0) then
          E.fail (E.TopologyError, "singular geotransform matrix")
        else
          ((wx - ox) / a, (wy - oy) / d)
      else
        let
          val det = a * d - b * c
        in
          if not (Real.isFinite det) orelse Real.abs det <= 1.0e~30 then
            E.fail (E.TopologyError, "singular geotransform matrix")
          else
            let
              val dx = wx - ox
              val dy = wy - oy
            in
              ((d * dx - b * dy) / det, (~c * dx + a * dy) / det)
            end
        end
    end

  fun bounds (Raster r) : G.bbox =
    let
      val gt = #geotransform r
      val w = Real.fromInt (#width r)
      val h = Real.fromInt (#height r)
      val (x0, y0) = pixelToWorld gt (0.0, 0.0)
      val (x1, y1) = pixelToWorld gt (w, 0.0)
      val (x2, y2) = pixelToWorld gt (0.0, h)
      val (x3, y3) = pixelToWorld gt (w, h)
    in
      {
        minX = Real.min (Real.min (x0, x1), Real.min (x2, x3)),
        minY = Real.min (Real.min (y0, y1), Real.min (y2, y3)),
        maxX = Real.max (Real.max (x0, x1), Real.max (x2, x3)),
        maxY = Real.max (Real.max (y0, y1), Real.max (y2, y3))
      }
    end

  (* ---- Lossless Image.t bridges ---- *)

  fun toImage (r as Raster rr) : Image.t =
    let
      val w = #width rr
      val h = #height rr
      val npix = w * h
      val nb = Vector.length (#bands rr)
      val () =
        if nb > 4 then
          E.failDetail (E.InvalidGeometry, "toImage supports at most 4 bands", Int.toString nb)
        else ()
      val bt0 = bandType (Vector.sub (#bands rr, 0))
      val sameType = Vector.all (fn bd => bandType bd = bt0) (#bands rr)
      fun checkAllocBytes (bytesPerPix : int) : int =
        let
          val total = IntInf.* (IntInf.fromInt npix, IntInf.fromInt bytesPerPix)
        in
          if IntInf.> (total, maxPlatformIntInf) then
            E.fail (E.LimitExceeded, "toImage output buffer exceeds maximum allocation size")
          else IntInf.toInt total
        end
      fun packU8 () =
        let
          val (lay, cs, am) =
            case nb of
              1 => (Image.Gray8, Image.SGray, Image.Opaque)
            | 2 => (Image.GrayAlpha8, Image.SGray, Image.Unassociated)
            | 3 => (Image.Rgb8, Image.SRgb, Image.Opaque)
            | _ => (Image.Rgba8, Image.SRgb, Image.Unassociated)
          val arr = Word8Array.array (checkAllocBytes nb, 0w0)
          fun copyB b =
            if b >= nb then ()
            else
              let
                val v = case Vector.sub (#bands rr, b) of
                    Tiff.BandU8 vec => vec
                  | _ => Word8Vector.tabulate (npix, fn i =>
                      Word8.fromInt (clampRoundInt (0, 255, readBandAt (Vector.sub (#bands rr, b), i))))
                fun go i =
                  if i >= npix then ()
                  else (Word8Array.update (arr, i * nb + b, Word8Vector.sub (v, i)); go (i + 1))
              in
                go 0;
                copyB (b + 1)
              end
          val () = copyB 0
        in
          Image.fromBytes {
            width = w, height = h, layout = lay, colorSpace = cs, alpha = am,
            bytes = Word8Array.vector arr
          }
        end
      fun packU16 () =
        let
          val (lay, cs, am) =
            case nb of
              1 => (Image.Gray16, Image.SGray, Image.Opaque)
            | 2 => (Image.GrayAlpha16, Image.SGray, Image.Unassociated)
            | 3 => (Image.Rgb16, Image.SRgb, Image.Opaque)
            | _ => (Image.Rgba16, Image.SRgb, Image.Unassociated)
          val arr = Word8Array.array (checkAllocBytes (nb * 2), 0w0)
          fun copyB b =
            if b >= nb then ()
            else
              let
                val bd = Vector.sub (#bands rr, b)
                fun go i =
                  if i >= npix then ()
                  else
                    let
                      val v = case bd of
                          Tiff.BandU16 vec => Vector.sub (vec, i)
                        | _ => clampRoundInt (0, 65535, readBandAt (bd, i))
                    in
                      B.setU16LE (arr, (i * nb + b) * 2, v);
                      go (i + 1)
                    end
              in
                go 0;
                copyB (b + 1)
              end
          val () = copyB 0
        in
          Image.fromBytes {
            width = w, height = h, layout = lay, colorSpace = cs, alpha = am,
            bytes = Word8Array.vector arr
          }
        end
      fun packFloat (use64 : bool) =
        let
          val lay = if use64 then Image.Float64x4 else Image.Float32x4
          val (cs, am, chans) =
            case nb of
              1 => (Image.LinearGray, Image.Opaque, [0])
            | 2 => (Image.LinearGray, Image.Unassociated, [0, 3])
            | 3 => (Image.LinearSRgb, Image.Opaque, [0, 1, 2])
            | _ => (Image.LinearSRgb, Image.Unassociated, [0, 1, 2, 3])
          val elemBytes = if use64 then 8 else 4
          val pixBytes = elemBytes * 4
          val arr = Word8Array.array (checkAllocBytes pixBytes, 0w0)
          val writeF = if use64 then BF.setF64LE else BF.setF32LE
          fun initDefault i =
            if i >= npix then ()
            else
              (if nb = 1 orelse nb = 3 then writeF (arr, i * pixBytes + 3 * elemBytes, 1.0)
               else ();
               initDefault (i + 1))
          val () = initDefault 0
          fun copyList (_, []) = ()
            | copyList (b, ch :: rest) =
                let
                  val bd = Vector.sub (#bands rr, b)
                  fun go i =
                    if i >= npix then ()
                    else
                      (writeF (arr, i * pixBytes + ch * elemBytes, readBandAt (bd, i));
                       go (i + 1))
                in
                  go 0;
                  copyList (b + 1, rest)
                end
          val () = copyList (0, chans)
        in
          Image.fromBytes {
            width = w, height = h, layout = lay, colorSpace = cs, alpha = am,
            bytes = Word8Array.vector arr
          }
        end
    in
      if sameType andalso bt0 = U8 then packU8 ()
      else if sameType andalso bt0 = U16 then packU16 ()
      else if sameType andalso (bt0 = S8 orelse bt0 = S16 orelse bt0 = F32) then packFloat false
      else packFloat true
    end

  fun fromImage {image = img, geotransform = gt, crs = c, noData = nd} : t =
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val am = Image.alphaMode img
      fun floatChans () =
        let
          val isGray =
            case cs of
              Image.SGray => true
            | Image.LinearGray => true
            | Image.GrayGamma _ => true
            | _ => false
        in
          if isGray then
            if am = Image.Opaque then [0] else [0, 3]
          else
            if am = Image.Opaque then [0, 1, 2] else [0, 1, 2, 3]
        end
      val expectedBands =
        case lay of
          Image.Gray8 => 1
        | Image.GrayAlpha8 => 2
        | Image.Rgb8 => 3
        | Image.Rgba8 => 4
        | Image.Cmyk8 => 4
        | Image.Bgra8 => 4
        | Image.Indexed8 _ => 4
        | Image.Gray16 => 1
        | Image.GrayAlpha16 => 2
        | Image.Rgb16 => 3
        | Image.Rgba16 => 4
        | Image.Cmyk16 => 4
        | Image.Float32x4 => List.length (floatChans ())
        | Image.Float64x4 => List.length (floatChans ())
      val () = checkDimensions (defaultLimits, w, h, expectedBands)
      val () = validateGeotransform gt
      val npix = w * h
      val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes img
      val bpp = Image.bytesPerPixel lay
      fun extractU8 chans =
        Vector.fromList (List.map (fn ch =>
          let
            val arr = Word8Array.array (npix, 0w0)
            fun rowLoop y =
              if y >= h then ()
              else
                let
                  val srcRow = sOff + y * sPitch + ch
                  val dstRow = y * w
                  fun colLoop x =
                    if x >= w then ()
                    else (
                      Word8Array.update (arr, dstRow + x, Word8Vector.sub (srcVec, srcRow + x * bpp));
                      colLoop (x + 1)
                    )
                in
                  colLoop 0;
                  rowLoop (y + 1)
                end
          in
            rowLoop 0;
            Tiff.BandU8 (Word8Array.vector arr)
          end) chans)
      fun extractU16 chans =
        Vector.fromList (List.map (fn ch =>
          let
            val arr = Array.array (npix, 0)
            fun rowLoop y =
              if y >= h then ()
              else
                let
                  val srcRow = sOff + y * sPitch + ch * 2
                  val dstRow = y * w
                  fun colLoop x =
                    if x >= w then ()
                    else (
                      Array.update (arr, dstRow + x, B.getU16LE (srcVec, srcRow + x * bpp));
                      colLoop (x + 1)
                    )
                in
                  colLoop 0;
                  rowLoop (y + 1)
                end
          in
            rowLoop 0;
            Tiff.BandU16 (Array.vector arr)
          end) chans)
      fun extractRgba8ViaAccessor () =
        let
          val a0 = Word8Array.array (npix, 0w0)
          val a1 = Word8Array.array (npix, 0w0)
          val a2 = Word8Array.array (npix, 0w0)
          val a3 = Word8Array.array (npix, 0w0)
          fun rowLoop y =
            if y >= h then ()
            else
              let
                val dstRow = y * w
                fun colLoop x =
                  if x >= w then ()
                  else
                    let
                      val (r, g, b, a) = Image.getRgba8 (img, x, y)
                      val idx = dstRow + x
                    in
                      Word8Array.update (a0, idx, r);
                      Word8Array.update (a1, idx, g);
                      Word8Array.update (a2, idx, b);
                      Word8Array.update (a3, idx, a);
                      colLoop (x + 1)
                    end
              in
                colLoop 0;
                rowLoop (y + 1)
              end
          val () = rowLoop 0
        in
          Vector.fromList [
            Tiff.BandU8 (Word8Array.vector a0),
            Tiff.BandU8 (Word8Array.vector a1),
            Tiff.BandU8 (Word8Array.vector a2),
            Tiff.BandU8 (Word8Array.vector a3)
          ]
        end
      val bands =
        case lay of
          Image.Gray8 => extractU8 [0]
        | Image.GrayAlpha8 => extractU8 [0, 1]
        | Image.Rgb8 => extractU8 [0, 1, 2]
        | Image.Rgba8 => extractU8 [0, 1, 2, 3]
        | Image.Cmyk8 => extractU8 [0, 1, 2, 3]
        | Image.Bgra8 => extractRgba8ViaAccessor ()
        | Image.Indexed8 _ => extractRgba8ViaAccessor ()
        | Image.Gray16 => extractU16 [0]
        | Image.GrayAlpha16 => extractU16 [0, 1]
        | Image.Rgb16 => extractU16 [0, 1, 2]
        | Image.Rgba16 => extractU16 [0, 1, 2, 3]
        | Image.Cmyk16 => extractU16 [0, 1, 2, 3]
        | Image.Float32x4 =>
            Vector.fromList (List.map (fn ch =>
              let
                val arr = Array.array (npix, 0.0)
                fun rowLoop y =
                  if y >= h then ()
                  else
                    let
                      val srcRow = sOff + y * sPitch + ch * 4
                      val dstRow = y * w
                      fun colLoop x =
                        if x >= w then ()
                        else (
                          Array.update (arr, dstRow + x, BF.getF32LE (srcVec, srcRow + x * 16));
                          colLoop (x + 1)
                        )
                    in
                      colLoop 0;
                      rowLoop (y + 1)
                    end
              in
                rowLoop 0;
                Tiff.BandF32 (Array.vector arr)
              end) (floatChans ()))
        | Image.Float64x4 =>
            Vector.fromList (List.map (fn ch =>
              let
                val arr = Array.array (npix, 0.0)
                fun rowLoop y =
                  if y >= h then ()
                  else
                    let
                      val srcRow = sOff + y * sPitch + ch * 8
                      val dstRow = y * w
                      fun colLoop x =
                        if x >= w then ()
                        else (
                          Array.update (arr, dstRow + x, BF.getF64LE (srcVec, srcRow + x * 32));
                          colLoop (x + 1)
                        )
                    in
                      colLoop 0;
                      rowLoop (y + 1)
                    end
              in
                rowLoop 0;
                Tiff.BandF64 (Array.vector arr)
              end) (floatChans ()))
      val nb = Vector.length bands
      val meta = Vector.tabulate (nb, fn _ => {
        name = NONE, noData = nd, scale = 1.0, offset = 0.0, unit = NONE
      })
    in
      make {
        width = w,
        height = h,
        geotransform = gt,
        crs = c,
        bands = bands,
        meta = SOME meta,
        overviews = []
      }
    end
end
