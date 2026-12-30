(* ESRI ASCII Grid (.asc), ESRI World files (.tfw/.pgw/.jgw/.wld), and NASA
   SRTM .hgt digital elevation tile readers and writers (docs/plans/lib/gis.md, M13).

   Implements: ASCII_GRID *)
structure AsciiGrid :> ASCII_GRID =
struct
  structure E = GisError
  structure GR = GeoRaster
  structure B = Binary

  val srtm1Size = 3601
  val srtm3Size = 1201
  val srtmVoidValue = ~32768.0

  fun fmtReal (prec : int) (x : real) : string =
    let
      val y = if Real.== (x, 0.0) then 0.0 else x
      val p = Int.min (17, Int.max (1, prec))
      val s = Real.fmt (StringCvt.GEN (SOME p)) y
      val s1 = String.map (fn #"~" => #"-" | c => c) s
    in
      if String.isSuffix ".0" s1 then String.substring (s1, 0, String.size s1 - 2)
      else s1
    end

  fun parseRealTok (s : string) : real option =
    let
      val trimmed = Ascii.trim s
    in
      if String.size trimmed = 0 orelse CharVector.exists (fn c => c = #"~") trimmed then NONE
      else
        case Real.scan Substring.getc (Substring.full trimmed) of
          SOME (v, rest) =>
            if Substring.isEmpty rest andalso Real.isFinite v then SOME v else NONE
        | NONE => NONE
    end

  fun parseIntInfTok (s : string) : IntInf.int option =
    let
      val trimmed = Ascii.trim s
    in
      if String.size trimmed = 0 orelse CharVector.exists (fn c => c = #"~") trimmed then NONE
      else
        case IntInf.scan StringCvt.DEC Substring.getc (Substring.full trimmed) of
          SOME (v, rest) => if Substring.isEmpty rest then SOME v else NONE
        | NONE => NONE
    end

  fun parseIntTok (s : string) : int option =
    case parseIntInfTok s of
      NONE => NONE
    | SOME v =>
        (SOME (IntInf.toInt v) handle Overflow => NONE)

  fun splitTokens (text : string) : string list =
    String.tokens Ascii.isSpace text

  (* ---- ESRI ASCII Grid (.asc) ---- *)

  fun readAscWithLimits (lim : GR.limits) (text : string) : GR.t =
    let
      val byteLen = String.size text
      val () =
        if byteLen > #maxInputBytes lim then
          E.failDetail (E.LimitExceeded, "ASCII Grid input exceeds maxInputBytes",
            Int.toString byteLen)
        else ()
      val n = byteLen
      fun skipWs i =
        if i < n andalso Ascii.isSpace (String.sub (text, i)) then skipWs (i + 1) else i
      fun nextTok i =
        let
          val s = skipWs i
          fun scan j =
            if j < n andalso not (Ascii.isSpace (String.sub (text, j))) then scan (j + 1) else j
          val e = scan s
        in
          if s >= e then NONE
          else SOME (String.substring (text, s, e - s), e)
        end

      val ncolsOpt : IntInf.int option ref = ref NONE
      val nrowsOpt : IntInf.int option ref = ref NONE
      val xllCornerOpt : real option ref = ref NONE
      val xllCenterOpt : real option ref = ref NONE
      val yllCornerOpt : real option ref = ref NONE
      val yllCenterOpt : real option ref = ref NONE
      val cellsizeOpt : real option ref = ref NONE
      val dxOpt : real option ref = ref NONE
      val dyOpt : real option ref = ref NONE
      val nodataVal : real ref = ref ~9999.0

      fun reqVal (pos, kw) =
        case nextTok pos of
          SOME (v, p2) => (v, p2)
        | NONE => E.fail (E.FormatError, "missing value after ASCII Grid header " ^ kw)

      fun parseHeader (pos : int) : int =
        let
          val pos1 = skipWs pos
        in
          case nextTok pos1 of
            NONE => pos1
          | SOME (tok, afterTok) =>
              let
                val upper = Ascii.toUpper tok
              in
                if upper = "NCOLS" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseIntInfTok vs of
                      SOME v => (ncolsOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid NCOLS value")
                  end
                else if upper = "NROWS" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseIntInfTok vs of
                      SOME v => (nrowsOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid NROWS value")
                  end
                else if upper = "XLLCORNER" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (xllCornerOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid XLLCORNER value")
                  end
                else if upper = "XLLCENTER" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (xllCenterOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid XLLCENTER value")
                  end
                else if upper = "YLLCORNER" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (yllCornerOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid YLLCORNER value")
                  end
                else if upper = "YLLCENTER" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (yllCenterOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid YLLCENTER value")
                  end
                else if upper = "CELLSIZE" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (cellsizeOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid CELLSIZE value")
                  end
                else if upper = "DX" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (dxOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid DX value")
                  end
                else if upper = "DY" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (dyOpt := SOME v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid DY value")
                  end
                else if upper = "NODATA_VALUE" then
                  let val (vs, p2) = reqVal (afterTok, upper) in
                    case parseRealTok vs of
                      SOME v => (nodataVal := v; parseHeader p2)
                    | NONE => E.fail (E.FormatError, "invalid NODATA_VALUE")
                  end
                else
                  pos1
              end
        end

      val dataPos = parseHeader 0
      val ncolsInf =
        case !ncolsOpt of
          SOME c => c
        | NONE => E.fail (E.FormatError, "ASCII Grid missing NCOLS header")
      val nrowsInf =
        case !nrowsOpt of
          SOME r => r
        | NONE => E.fail (E.FormatError, "ASCII Grid missing NROWS header")
      val () =
        if IntInf.<= (ncolsInf, IntInf.fromInt 0) orelse IntInf.<= (nrowsInf, IntInf.fromInt 0) then
          E.fail (E.InvalidGeometry, "ASCII Grid NCOLS and NROWS must be positive")
        else if #maxWidth lim <= 0 orelse IntInf.> (ncolsInf, IntInf.fromInt (#maxWidth lim)) then
          E.failDetail (E.LimitExceeded, "ASCII Grid NCOLS exceeds maxWidth", IntInf.toString ncolsInf)
        else if #maxHeight lim <= 0 orelse IntInf.> (nrowsInf, IntInf.fromInt (#maxHeight lim)) then
          E.failDetail (E.LimitExceeded, "ASCII Grid NROWS exceeds maxHeight", IntInf.toString nrowsInf)
        else ()
      val ncols = IntInf.toInt ncolsInf
      val nrows = IntInf.toInt nrowsInf
      val () = GR.checkDimensions (lim, ncols, nrows, 1)
      val (dx, dy) =
        case (!cellsizeOpt, !dxOpt, !dyOpt) of
          (SOME cs, _, _) => (cs, cs)
        | (NONE, SOME dx, SOME dy) => (dx, dy)
        | _ => E.fail (E.FormatError, "ASCII Grid missing CELLSIZE or DX/DY header")
      val () =
        if dx <= 0.0 orelse dy <= 0.0 then
          E.fail (E.FormatError, "ASCII Grid cell spacing must be positive")
        else ()
      val originX =
        case (!xllCornerOpt, !xllCenterOpt) of
          (SOME x, _) => x
        | (NONE, SOME xc) => xc - 0.5 * dx
        | (NONE, NONE) => E.fail (E.FormatError, "ASCII Grid missing XLLCORNER/XLLCENTER")
      val yllCorner =
        case (!yllCornerOpt, !yllCenterOpt) of
          (SOME y, _) => y
        | (NONE, SOME yc) => yc - 0.5 * dy
        | (NONE, NONE) => E.fail (E.FormatError, "ASCII Grid missing YLLCORNER/YLLCENTER")
      val originY = yllCorner + Real.fromInt nrows * dy
      val () =
        if not (Real.isFinite originX andalso Real.isFinite originY) then
          E.fail (E.FormatError, "ASCII Grid origin coordinates overflowed")
        else ()
      val gt = GR.northUpGeotransform {
        originX = originX,
        originY = originY,
        pixelWidth = dx,
        pixelHeightAbs = dy
      }

      val total = ncols * nrows
      val arr = Array.array (total, 0.0)
      fun readBody (idx : int, pos : int) : unit =
        if idx >= total then
          case nextTok pos of
            NONE => ()
          | SOME _ => E.fail (E.FormatError, "trailing data beyond NCOLS * NROWS in ASCII Grid")
        else
          case nextTok pos of
            NONE => E.fail (E.FormatError, "ASCII Grid body shorter than NCOLS * NROWS")
          | SOME (tok, nextP) =>
              (case parseRealTok tok of
                 SOME v => (Array.update (arr, idx, v); readBody (idx + 1, nextP))
               | NONE => E.failDetail (E.FormatError, "invalid numeric cell in ASCII Grid", tok))
      val () = readBody (0, dataPos)
      val vec = Array.vector arr
    in
      GR.makeWithLimits lim {
        width = ncols,
        height = nrows,
        geotransform = gt,
        crs = NONE,
        bands = Vector.fromList [Tiff.BandF64 vec],
        meta = SOME (Vector.fromList [{
          name = NONE,
          noData = SOME (!nodataVal),
          scale = 1.0,
          offset = 0.0,
          unit = NONE
        }]),
        overviews = []
      }
    end

  fun readAsc (text : string) : GR.t =
    readAscWithLimits GR.defaultLimits text

  fun readAscFileWithLimits (lim : GR.limits) (path : string) : GR.t =
    let
      val text = FileIo.readTextBounded (IntInf.fromInt (#maxInputBytes lim), path)
        handle FileIo.FileTooLarge {path = p, ...} =>
          E.failDetail (E.LimitExceeded, "ASCII Grid file exceeds maxInputBytes", p)
    in
      readAscWithLimits lim text
    end

  fun readAscFile (path : string) : GR.t =
    readAscFileWithLimits GR.defaultLimits path

  fun writeAscWith {band : int, useCenter : bool, precision : int} (r : GR.t) : string =
    let
      val w = GR.width r
      val h = GR.height r
      val gt = GR.geotransform r
      val () =
        if Real.abs (#rotX gt) > 1.0e~12 orelse Real.abs (#rotY gt) > 1.0e~12
           orelse #pixelWidth gt <= 0.0 orelse #pixelHeight gt >= 0.0
        then E.fail (E.FormatError, "ESRI ASCII Grid requires an unrotated north-up geotransform")
        else ()
      val dx = #pixelWidth gt
      val dy = ~(#pixelHeight gt)
      val xllCorner = #originX gt
      val yllCorner = #originY gt - Real.fromInt h * dy
      val ndOpt = GR.noData (r, band)
      val ndVal =
        case ndOpt of
          SOME v => if Real.isFinite v then v else ~9999.0
        | NONE => ~9999.0
      val vals = GR.getBandReals (r, band)
      val fmt = fmtReal precision
      val initCap = Int.min (10000, w * h) * 6 + 128
      val buf = CharBuf.new initCap
      fun pushLn s = (CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))
      val () = (
        pushLn ("NCOLS " ^ Int.toString w);
        pushLn ("NROWS " ^ Int.toString h);
        if useCenter then (
          pushLn ("XLLCENTER " ^ fmt (xllCorner + 0.5 * dx));
          pushLn ("YLLCENTER " ^ fmt (yllCorner + 0.5 * dy))
        ) else (
          pushLn ("XLLCORNER " ^ fmt xllCorner);
          pushLn ("YLLCORNER " ^ fmt yllCorner)
        );
        if Real.abs (dx - dy) <= 1.0e~12 * dx then
          pushLn ("CELLSIZE " ^ fmt dx)
        else (
          pushLn ("DX " ^ fmt dx);
          pushLn ("DY " ^ fmt dy)
        );
        pushLn ("NODATA_VALUE " ^ fmt ndVal)
      )
      fun writeRow row =
        if row >= h then ()
        else
          let
            val rowOff = row * w
            fun writeCol col =
              if col >= w then ()
              else
                let
                  val v = Vector.sub (vals, rowOff + col)
                  val vOut =
                    if GR.isNoDataValue (ndOpt, v) orelse not (Real.isFinite v) then ndVal
                    else v
                in
                  if col > 0 then CharBuf.pushChar (buf, #" ") else ();
                  CharBuf.pushString (buf, fmt vOut);
                  writeCol (col + 1)
                end
          in
            writeCol 0;
            CharBuf.pushChar (buf, #"\n");
            writeRow (row + 1)
          end
    in
      writeRow 0;
      CharBuf.toString buf
    end

  fun writeAsc (r : GR.t) : string =
    writeAscWith {band = 0, useCenter = false, precision = 15} r

  fun writeAscFile (path : string, r : GR.t) : unit =
    FileIo.writeText (path, writeAsc r)

  (* ---- ESRI World Files ---- *)

  fun parseWorldFile (text : string) : GR.geotransform =
    let
      val toks = splitTokens text
      val () =
        if List.length toks <> 6 then
          E.failDetail (E.FormatError, "ESRI World file must contain exactly 6 numbers",
            Int.toString (List.length toks))
        else ()
      fun parseOne s =
        case parseRealTok s of
          SOME v => v
        | NONE => E.failDetail (E.FormatError, "invalid number in ESRI World file", s)
    in
      case List.map parseOne toks of
        [a, d, b, e, c, f] =>
          let
            val ox = c - 0.5 * a - 0.5 * b
            val oy = f - 0.5 * d - 0.5 * e
          in
            if not (Real.isFinite ox andalso Real.isFinite oy) then
              E.fail (E.FormatError, "ESRI World file origin overflowed")
            else
              {
                originX = ox,
                pixelWidth = a,
                rotX = b,
                originY = oy,
                rotY = d,
                pixelHeight = e
              }
          end
      | _ => E.fail (E.FormatError, "invalid ESRI World file")
    end

  fun formatWorldFile (gt : GR.geotransform) : string =
    let
      val a = #pixelWidth gt
      val d = #rotY gt
      val b = #rotX gt
      val e = #pixelHeight gt
      val ox = #originX gt
      val oy = #originY gt
      val c = ox + 0.5 * a + 0.5 * b
      val f = oy + 0.5 * d + 0.5 * e
      val () =
        if not (Real.isFinite a andalso Real.isFinite d andalso Real.isFinite b
                andalso Real.isFinite e andalso Real.isFinite c andalso Real.isFinite f)
        then E.fail (E.InvalidGeometry, "geotransform parameters must be finite")
        else ()
      val fmt = fmtReal 15
    in
      String.concatWith "\n" [fmt a, fmt d, fmt b, fmt e, fmt c, fmt f] ^ "\n"
    end

  fun readWorldFile (path : string) : GR.geotransform =
    let
      val text = FileIo.readTextBounded (IntInf.fromInt 65536, path)
        handle FileIo.FileTooLarge {path = p, ...} =>
          E.failDetail (E.LimitExceeded, "ESRI World file exceeds 64 KiB limit", p)
    in
      parseWorldFile text
    end

  fun writeWorldFile (path : string, gt : GR.geotransform) : unit =
    FileIo.writeText (path, formatWorldFile gt)

  fun worldFileExtension (imagePath : string) : string =
    let
      val ext = Ascii.toLower (Option.getOpt (OS.Path.ext imagePath, ""))
    in
      if ext = "tif" orelse ext = "tiff" then ".tfw"
      else if ext = "png" then ".pgw"
      else if ext = "jpg" orelse ext = "jpeg" then ".jgw"
      else if ext = "jp2" then ".j2w"
      else if ext = "bmp" then ".bpw"
      else if ext = "gif" then ".gfw"
      else ".wld"
    end

  fun companionWorldFile (imagePath : string) : string =
    let
      val {base, ...} = OS.Path.splitBaseExt imagePath
    in
      base ^ worldFileExtension imagePath
    end

  (* ---- NASA SRTM .hgt ---- *)

  fun parseHgtTileName (path : string) : {latDeg : int, lonDeg : int} option =
    let
      val fname = OS.Path.file path
      val base = Ascii.toUpper (#base (OS.Path.splitBaseExt fname))
      fun digitsVal s =
        if String.size s = 0 then NONE
        else if List.all Ascii.isDigit (String.explode s) then parseIntTok s
        else NONE
    in
      if String.size base <> 7 then NONE
      else
        let
          val ns = String.sub (base, 0)
          val latStr = String.substring (base, 1, 2)
          val ew = String.sub (base, 3)
          val lonStr = String.substring (base, 4, 3)
        in
          case (digitsVal latStr, digitsVal lonStr) of
            (SOME latAbs, SOME lonAbs) =>
              if (ns = #"N" orelse ns = #"S")
                 andalso (ew = #"E" orelse ew = #"W")
                 andalso latAbs <= 90 andalso lonAbs <= 180
              then
                SOME {
                  latDeg = if ns = #"N" then latAbs else ~latAbs,
                  lonDeg = if ew = #"E" then lonAbs else ~lonAbs
                }
              else NONE
          | _ => NONE
        end
    end

  fun inferHgtSize (byteLen : IntInf.int, sizeOpt : int option) : int =
    case sizeOpt of
      SOME n =>
        if n < 2 then E.fail (E.FormatError, "SRTM .hgt size must be >= 2")
        else if byteLen <> IntInf.* (IntInf.fromInt 2, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)) then
          E.failDetail (E.FormatError, "SRTM .hgt byte length does not match 2 * size * size",
            IntInf.toString byteLen)
        else n
    | NONE =>
        if byteLen = IntInf.fromInt (2 * srtm1Size * srtm1Size) then srtm1Size
        else if byteLen = IntInf.fromInt (2 * srtm3Size * srtm3Size) then srtm3Size
        else
          E.failDetail (E.FormatError,
            "SRTM .hgt file size is neither SRTM-1 (3601x3601) nor SRTM-3 (1201x1201)",
            IntInf.toString byteLen)

  fun readHgtFromSource {limits = lim : GR.limits, swLatDeg, swLonDeg, size} (src : ByteSource.source)
      : GR.t =
    let
      val () =
        if not (Real.isFinite swLatDeg andalso Real.isFinite swLonDeg)
           orelse Real.abs swLatDeg > 90.0 orelse Real.abs swLonDeg > 180.0
        then E.fail (E.InvalidGeometry, "SRTM SW corner coordinates out of bounds")
        else ()
      val totalBytes = ByteSource.size src
      val () =
        if totalBytes > IntInf.fromInt (#maxInputBytes lim) then
          E.failDetail (E.LimitExceeded, "SRTM .hgt size exceeds maxInputBytes",
            IntInf.toString totalBytes)
        else ()
      val n = inferHgtSize (totalBytes, size)
      val () = GR.checkDimensions (lim, n, n, 1)
      val bytes = ByteSource.readExact (src, IntInf.fromInt 0, IntInf.toInt totalBytes)
        handle IO.Io _ => E.fail (E.FormatError, "truncated SRTM .hgt data")
      val npix = n * n
      val samples = Vector.tabulate (npix, fn i => B.getI16BE (bytes, i * 2))
      val d = 1.0 / Real.fromInt (n - 1)
      val gt = GR.northUpGeotransform {
        originX = swLonDeg - 0.5 * d,
        originY = swLatDeg + 1.0 + 0.5 * d,
        pixelWidth = d,
        pixelHeightAbs = d
      }
    in
      GR.makeWithLimits lim {
        width = n,
        height = n,
        geotransform = gt,
        crs = SOME Crs.wgs84,
        bands = Vector.fromList [Tiff.BandS16 samples],
        meta = SOME (Vector.fromList [{
          name = SOME "elevation",
          noData = SOME srtmVoidValue,
          scale = 1.0,
          offset = 0.0,
          unit = SOME "m"
        }]),
        overviews = []
      }
    end

  fun readHgtWith {limits, swLatDeg, swLonDeg, size} (bytes : Word8Vector.vector) : GR.t =
    let
      val src = ByteSource.fromBytes bytes
      val res =
        readHgtFromSource {limits = limits, swLatDeg = swLatDeg, swLonDeg = swLonDeg, size = size} src
        handle e => (ByteSource.close src handle _ => (); raise e)
      val () = ByteSource.close src handle _ => ()
    in
      res
    end

  fun readHgt {bytes, swLatDeg, swLonDeg} : GR.t =
    readHgtWith {limits = GR.defaultLimits, swLatDeg = swLatDeg, swLonDeg = swLonDeg, size = NONE} bytes

  fun readHgtFileAt {path, swLatDeg, swLonDeg} : GR.t =
    let
      val src = ByteSource.fromFile path
      val res =
        readHgtFromSource {
          limits = GR.defaultLimits, swLatDeg = swLatDeg, swLonDeg = swLonDeg, size = NONE
        } src
        handle e => (ByteSource.close src handle _ => (); raise e)
      val () = ByteSource.close src handle _ => ()
    in
      res
    end

  fun readHgtFile (path : string) : GR.t =
    case parseHgtTileName path of
      SOME {latDeg, lonDeg} =>
        readHgtFileAt {path = path, swLatDeg = Real.fromInt latDeg, swLonDeg = Real.fromInt lonDeg}
    | NONE =>
        E.failDetail (E.FormatError, "cannot infer SRTM coordinates from filename", path)

  fun writeHgt (r : GR.t) : Word8Vector.vector =
    let
      val w = GR.width r
      val h = GR.height r
      val () =
        if w <> h orelse w < 2 then
          E.fail (E.InvalidGeometry, "SRTM .hgt requires a square raster with side >= 2")
        else ()
      val npix = w * h
      val arr = Word8Array.array (npix * 2, 0w0)
      val ndOpt = GR.noData (r, 0)
      val vals = GR.getBandReals (r, 0)
      fun writeIdx i =
        if i >= npix then ()
        else
          let
            val v = Vector.sub (vals, i)
            val iv =
              if GR.isNoDataValue (ndOpt, v) orelse not (Real.isFinite v) then ~32768
              else if v <= ~32767.0 then ~32767
              else if v >= 32767.0 then 32767
              else Real.round v
          in
            B.setI16BE (arr, i * 2, iv);
            writeIdx (i + 1)
          end
    in
      writeIdx 0;
      Word8Array.vector arr
    end

  fun writeHgtFile (path : string, r : GR.t) : unit =
    FileIo.writeBytes (path, writeHgt r)
end
