(* Standalone Rune-only example: Multi-HDU FITS 4.0 creation (F32 Primary
   with TAN+SIP WCS, RICE_1 tile-compressed ZIMAGE, and BINTABLE with P-heap
   VLAs + DATASUM/CHECKSUM), lossless surgical Fits.updateHeaders with
   byte-identical untouched payload verification, .fits.gz round-trip, and
   ZScale/Asinh PNG export via AstroImage.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure FitsWcsAndSurgicalEditExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("fits_wcs_and_surgical_edit failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun makeSpec (name, ct, rep, unitOpt) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = unitOpt,
    tscale = NONE,
    tzero = NONE,
    tnull = NONE,
    tdisp = NONE,
    comment = NONE
  }

  fun runExample (outOpt : string option) : unit =
    let
      val width = 128
      val height = 96

      (* 1. Synthesize a 2D F32 sky image with 6 Gaussian stars and smooth sky gradient. *)
      val stars = [
        (32.4, 24.7, 2200.0, 2.0),
        (64.2, 48.3, 4800.0, 2.2),
        (95.8, 31.1, 1650.0, 1.9),
        (44.1, 72.5, 3100.0, 2.1),
        (88.6, 68.9, 2750.0, 2.0),
        (108.3, 80.2, 1300.0, 1.8)
      ]
      val imgArr =
        FitsArray.fromReals2d {width = width, height = height, bitpix = FitsArray.F32}
          (fn (ix, iy) =>
            let
              val x = Real.fromInt ix
              val y = Real.fromInt iy
              val sky = 120.0 + 0.18 * x + 0.12 * y
              val signal =
                List.foldl (fn ((sx, sy, amp, sigma), acc) =>
                  let
                    val dx = x - sx
                    val dy = y - sy
                    val r2 = (dx * dx + dy * dy) / (2.0 * sigma * sigma)
                  in
                    acc + amp * Math.exp (~r2)
                  end) sky stars
            in
              signal
            end)

      (* 2. Construct a TAN+SIP WCS and serialize to FITS header cards. *)
      val sip : Wcs.sip_distortion = {
        aOrder = 2,
        bOrder = 2,
        aCoeffs = [(2, 0, 1.2e~6), (0, 2, ~8.0e~7)],
        bCoeffs = [(1, 1, 9.5e~7), (0, 2, 5.0e~7)],
        apOrder = NONE,
        bpOrder = NONE,
        apCoeffs = [],
        bpCoeffs = []
      }
      val wcs0 =
        Wcs.makeCelestialTan {
          frame = AstroFrame.ICRS,
          crpix = (64.5, 48.5),
          crvalDeg = (180.25, 24.75),
          cdMatrix = ((~0.00028, 0.0), (0.0, 0.00028)),
          distortion = Wcs.Sip sip
        }
      val hdrWcs = AstroIo.wcsToFitsHeader {wcs = wcs0, alt = NONE}
      val longNote =
        "Synthetic observatory calibration frame with Spitzer SIP quadratic distortion " ^
        "and RICE_1 tile-compressed backup HDU generated by Rune lib/astro."
      val hdr0 =
        Fits.addHistory
          (Fits.addComment
             (Fits.setCard
                (Fits.setCard
                   (Fits.setCard
                      (Fits.setCard
                         (Fits.setCard (hdrWcs, "TELESCOP", Fits.ValString "Rune Observatory 1.0m", SOME "Observatory"),
                          "INSTRUME", Fits.ValString "Pure-SML Imager v1", SOME "Detector"),
                       "OBJECT", Fits.ValString "NGC 0001 Calib", SOME "Target name"),
                    "HIERARCH ESO OBS PROG ID", Fits.ValString "M18-SURGICAL-01", SOME "Program"),
                 "NOTES", Fits.ValString longNote, SOME "Long CONTINUE card"),
              "Primary uncompressed F32 sky frame"),
           "Initial synthesis")

      val hdu0 = Fits.primaryHdu (hdr0, SOME imgArr)

      (* 3. Create RICE_1 tile-compressed ZIMAGE extension HDU. *)
      val tileCfg : Fits.tile_config = {
        compression = Fits.TileRice1 {blockSize = 32, bytePix = 4},
        tileShape = SOME [width, 32],
        quantize = Fits.QuantNone
      }
      val hdu1 = Fits.compressedImageHdu (SOME "SCI_RICE", Fits.emptyHeader, tileCfg, imgArr)

      (* 4. Create BINTABLE catalog HDU including a P-heap VLA column. *)
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val skyList =
        List.map (fn (sx, sy, _, _) => Wcs.pixToSky Wcs.ZeroBased wcs0 (sx, sy)) stars
      val idCol : FitsTable.column = {
        spec = makeSpec ("STAR_ID", FitsTable.ColInt32, FitsTable.Fixed 1, NONE),
        cells = Vector.tabulate (List.length stars, fn i =>
          FitsTable.Int32Cell (Vector.fromList [Int32.fromInt (i + 1)]))
      }
      val raCol : FitsTable.column = {
        spec = makeSpec ("RA", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        cells = Vector.fromList (List.map (fn sc =>
          FitsTable.Float64Cell (Vector.fromList [AstroConst.toDeg (#lon sc)])) skyList)
      }
      val decCol : FitsTable.column = {
        spec = makeSpec ("DEC", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        cells = Vector.fromList (List.map (fn sc =>
          FitsTable.Float64Cell (Vector.fromList [AstroConst.toDeg (#lat sc)])) skyList)
      }
      val fluxCol : FitsTable.column = {
        spec = makeSpec ("PEAK_ADU", FitsTable.ColFloat32, FitsTable.Fixed 1, SOME "adu"),
        cells = Vector.fromList (List.map (fn (_, _, amp, _) =>
          FitsTable.Float32Cell (Vector.fromList [amp])) stars)
      }
      val vlaCol : FitsTable.column = {
        spec = makeSpec ("PROFILE", FitsTable.ColFloat32, FitsTable.VarArray32 8, SOME "adu"),
        cells = Vector.tabulate (List.length stars, fn i =>
          let
            val len = 2 + (i mod 4)
            val (_, _, amp, _) = List.nth (stars, i)
          in
            FitsTable.Float32Cell (Vector.tabulate (len, fn k =>
              amp / Real.fromInt (k + 1)))
          end)
      }
      val catTbl = FitsTable.fromColumns [idCol, raCol, decCol, fluxCol, vlaCol]
      val hdu2 = Fits.binTableHdu (SOME "CATALOG", Fits.emptyHeader, catTbl)

      val doc0 = Vector.fromList [hdu0, hdu1, hdu2]
      val writeOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
      val readOpts : Fits.read_options = {
        limits = AstroError.defaultLimits,
        strict = true,
        verifyChecksums = true,
        autoGunzip = true,
        decompressTiles = true
      }

      (* Also verify transparent .fits.gz round-trip in memory. *)
      val gzBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = true} doc0
      val gzDoc = Fits.readBytes readOpts gzBytes
      val () = need (Vector.length gzDoc = 3, "fits.gz HDU count mismatch")

      (* 5. Write, surgically edit HDU 0 header, verify byte-identical HDU 1 & 2 payloads,
            verify checksums & WCS round-trip, and export ZScale/Asinh PNG. *)
      val (origSize, editSize, pngSize, riceBytes, catBytes, wcsResidPix) =
        withOutputDir (outOpt, fn dir =>
          let
            val origPath = OS.Path.concat (dir, "science_field.fits")
            val editPath = OS.Path.concat (dir, "science_field_edited.fits")
            val pngPath = OS.Path.concat (dir, "science_field.png")

            val () = Fits.writeFile writeOpts (origPath, doc0)

            val src0 = ByteSource.fromFile origPath
            val sums0 =
              (Fits.inspectSource readOpts src0)
              handle ex => (ByteSource.close src0; raise ex)
            val () = need (Vector.length sums0 = 3, "expected 3 HDUs before edit")
            val sum0_1 = Vector.sub (sums0, 1)
            val sum0_2 = Vector.sub (sums0, 2)
            val raw1Before =
              ByteSource.readExact (src0, #dataOffset sum0_1, IntInf.toInt (#paddedDataBytes sum0_1))
            val raw2Before =
              ByteSource.readExact (src0, #dataOffset sum0_2, IntInf.toInt (#paddedDataBytes sum0_2))
            val dst = ByteSink.toFile editPath
            val () =
              (Fits.updateHeaders {
                 opts = readOpts,
                 src = src0,
                 dst = dst,
                 transforms = [
                   (0, fn h =>
                     Fits.addHistory
                       (Fits.setCard (h, "OBJECT", Fits.ValString "NGC 0001 Surgical", SOME "Updated"),
                        "Surgical header edit via Fits.updateHeaders"))
                 ]
               };
               ByteSink.close dst;
               ByteSource.close src0)
              handle ex => (ByteSink.close dst handle _ => (); ByteSource.close src0 handle _ => (); raise ex)

            val src1 = ByteSource.fromFile editPath
            val sums1 =
              (Fits.inspectSource readOpts src1)
              handle ex => (ByteSource.close src1; raise ex)
            val () = need (Vector.length sums1 = 3, "expected 3 HDUs after edit")
            val sum1_1 = Vector.sub (sums1, 1)
            val sum1_2 = Vector.sub (sums1, 2)
            val raw1After =
              ByteSource.readExact (src1, #dataOffset sum1_1, IntInf.toInt (#paddedDataBytes sum1_1))
            val raw2After =
              ByteSource.readExact (src1, #dataOffset sum1_2, IntInf.toInt (#paddedDataBytes sum1_2))
            val () = ByteSource.close src1

            val () = need (raw1Before = raw1After, "RICE_1 payload changed during surgical edit")
            val () = need (raw2Before = raw2After, "BINTABLE payload changed during surgical edit")

            val docEdited = Fits.readFile readOpts editPath
            val hdu0' = Vector.sub (docEdited, 0)
            val hdu1' = Vector.sub (docEdited, 1)
            val hdu2' = Vector.sub (docEdited, 2)
            val () = need (Fits.getString (#header hdu0', "OBJECT") = SOME "NGC 0001 Surgical",
                           "edited OBJECT keyword mismatch")
            val () = need (Fits.getString (#header hdu0', "NOTES") = SOME longNote,
                           "long CONTINUE card mismatch")
            val () = need (Fits.getString (#header hdu0', "HIERARCH ESO OBS PROG ID") = SOME "M18-SURGICAL-01",
                           "HIERARCH keyword mismatch")

            val arr0' =
              case #data hdu0' of
                Fits.ImageData a => a
              | _ => raise Fail "expected ImageData in HDU 0"
            val arr1' =
              case #data hdu1' of
                Fits.ImageData a => a
              | _ => raise Fail "expected ImageData in HDU 1"
            val () = need (FitsArray.shape arr1' = [width, height], "RICE_1 shape mismatch")
            val () = need (approx (1.0e~4, FitsArray.getPhysical2d (arr0', 64, 48),
                                   FitsArray.getPhysical2d (arr1', 64, 48)),
                           "RICE_1 pixel mismatch")

            val tbl2' =
              case #data hdu2' of
                Fits.TableData t => t
              | _ => raise Fail "expected TableData in HDU 2"
            val () = need (FitsTable.nrows tbl2' = List.length stars, "BINTABLE row count mismatch")
            val vlaRow3 = FitsTable.getCell (tbl2', 3, "PROFILE")
            val () =
              case vlaRow3 of
                FitsTable.Float32Cell v => need (Vector.length v = 5, "VLA length mismatch")
              | _ => raise Fail "expected Float32Cell for VLA column"

            val wcs' = AstroIo.wcsFromFitsHeader {header = #header hdu0', alt = NONE, docOpt = NONE}
            val skyCtr = Wcs.pixToSky Wcs.ZeroBased wcs' (64.0, 48.0)
            val (pxBack, pyBack) = Wcs.skyToPix Wcs.ZeroBased obsCtx wcs' skyCtr
            val resid = Math.sqrt ((pxBack - 64.0) * (pxBack - 64.0) + (pyBack - 48.0) * (pyBack - 48.0))
            val () = need (resid < 1.0e~5, "WCS round-trip residual too large")

            val baseCfg = AstroImage.defaultRenderConfig
            val renderCfg : AstroImage.render_config = {
              interval = AstroImage.ZScale {contrast = 0.25, nSamples = 600},
              stretch = AstroImage.Asinh {a = 0.1},
              palette = #palette baseCfg,
              invertPalette = false,
              nanColor = #nanColor baseCfg,
              flipY = true
            }
            val rasterImg = AstroImage.toImage renderCfg arr0'
            val pngBytes = Png.encode rasterImg
            val pngHdr = Png.inspectHeader pngBytes
            val () = need (#width pngHdr = width andalso #height pngHdr = height, "PNG dimension mismatch")
            val () = writeBytes (pngPath, pngBytes)

            val sOrig = Position.toInt (OS.FileSys.fileSize origPath)
            val sEdit = Position.toInt (OS.FileSys.fileSize editPath)
            val sPng = Position.toInt (OS.FileSys.fileSize pngPath)
          in
            (sOrig, sEdit, sPng,
             Word8Vector.length raw1Before, Word8Vector.length raw2Before, resid)
          end)
    in
      print "FITS 4.0, TAN+SIP WCS & Surgical Header Edit Example\n";
      print ("  hdus=3 image=" ^ Int.toString width ^ "x" ^ Int.toString height ^
             " stars=" ^ Int.toString (List.length stars) ^
             " wcsRoundTripPix=" ^ fmtFix (8, wcsResidPix) ^ "\n");
      print ("  surgicalEdit: riceBytes=" ^ Int.toString riceBytes ^
             " (byte-identical) bintableBytes=" ^ Int.toString catBytes ^
             " (byte-identical)\n");
      print ("  artifacts: origFits=" ^ Int.toString origSize ^
             "B editedFits=" ^ Int.toString editSize ^
             "B png=" ^ Int.toString pngSize ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (science_field.fits, science_field_edited.fits, science_field.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: fits_wcs_and_surgical_edit [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FitsWcsAndSurgicalEditExample.main ()
