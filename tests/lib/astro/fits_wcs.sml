(* libraries: test/unit test/property binary io compress pretty math/float astro astro/io *)
(* Unit and QuickCheck property tests for FitsArray, FitsTable, Fits,
   FitsStream, and Wcs. *)
structure AstroFitsWcsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun isAstroErr expectedCode (AstroError.Error {code, ...}) = (code = expectedCode)
    | isAstroErr _ _ = false

  (* ---- FitsArray Tests ---- *)

  fun testFitsArray () =
    let
      val bps = [
        FitsArray.U8, FitsArray.I16, FitsArray.I32,
        FitsArray.I64, FitsArray.F32, FitsArray.F64
      ]
      val allBpOk =
        List.all (fn bp =>
          let
            val a = FitsArray.fromReals2d {width = 8, height = 6, bitpix = bp}
              (fn (x, y) => Real.fromInt (x + 10 * y))
            val wire = FitsArray.toBigEndianBytes a
            val b = FitsArray.fromBigEndianBytes AstroLimits.default {
              bitpix = bp,
              shape = [8, 6],
              scaling = FitsArray.unitScaling,
              bytes = wire
            }
            val v34 = FitsArray.getPhysical (b, [3, 4])
          in
            FitsArray.bitpixOf b = bp
            andalso FitsArray.shape b = [8, 6]
            andalso FitsArray.rank b = 2
            andalso FitsArray.length b = 48
            andalso FitsArray.isCompact b
            andalso (case v34 of SOME v => approx (1.0e~4, v, 43.0) | NONE => false)
          end) bps

      (* BZERO / BSCALE / BLANK + u16Scaling + O(1) slice / extractPlane2d / rawDescriptor *)
      val scBlank : FitsArray.scaling = {
        bscale = 2.5,
        bzero = 100.0,
        blank = SOME (Int64.fromInt ~32768)
      }
      val arr3d = FitsArray.Buffer.withBuffer {bitpix = FitsArray.I16, shape = [4, 5, 3], scaling = scBlank}
        (fn buf =>
          let
            fun fillZ z =
              if z >= 3 then ()
              else
                let
                  fun fillY y =
                    if y >= 5 then ()
                    else
                      let
                        fun fillX x =
                          if x >= 4 then ()
                          else (
                            if x = 1 andalso y = 2 andalso z = 1 then
                              FitsArray.Buffer.setRawInt64 (buf, [x, y, z], Int64.fromInt ~32768)
                            else
                              FitsArray.Buffer.setRawInt64 (buf, [x, y, z], Int64.fromInt (x + y * 4 + z * 20));
                            fillX (x + 1)
                          )
                      in
                        fillX 0; fillY (y + 1)
                      end
                in
                  fillY 0; fillZ (z + 1)
                end
          in
            fillZ 0
          end)
      val plane1 = FitsArray.extractPlane2d (arr3d, [1])
      val subView = FitsArray.slice (plane1, [(1, 4, 1), (1, 4, 2)])
      val descOrig = FitsArray.rawDescriptor arr3d
      val descSub = FitsArray.rawDescriptor subView
      val blankCell = FitsArray.getPhysical (plane1, [1, 2])
      val validCell = FitsArray.getPhysical (subView, [1, 0]) (* x=2, y=1, z=1 -> raw=26 -> 100 + 2.5*26 = 165 *)

      (* Buffer setPhysical2d / setRawReal + stats + sigmaClipStats + percentiles *)
      val buf2 = FitsArray.Buffer.create {bitpix = FitsArray.F64, shape = [10, 10], scaling = FitsArray.unitScaling}
      val () =
        let
          fun loopY y =
            if y >= 10 then ()
            else
              let
                fun loopX x =
                  if x >= 10 then ()
                  else (
                    FitsArray.Buffer.setPhysical2d (buf2, x, y,
                      if x = 5 andalso y = 5 then 1000.0 else 10.0 + Real.fromInt ((x + y) mod 3));
                    loopX (x + 1)
                  )
              in
                loopX 0; loopY (y + 1)
              end
        in
          loopY 0
        end
      val () = FitsArray.Buffer.setRawReal (buf2, [0, 0], 10.0)
      val arrStats = FitsArray.Buffer.snapshot buf2
      val st = FitsArray.computeStats arrStats
      val clip = FitsArray.sigmaClipStats {sigmaLow = 3.0, sigmaHigh = 3.0, maxIters = 5} arrStats
      val pcts = FitsArray.percentiles ([0.0, 50.0, 100.0], arrStats)
      val u16Arr = FitsArray.withScaling (FitsArray.u16Scaling,
        FitsArray.fromRealVector {shape = [2, 2], bitpix = FitsArray.I16}
          (Vector.fromList [0.0, 1.0, ~1.0, ~32768.0]))
    in
      check ("all 6 BITPIX types round-trip", allBpOk);
      check ("BLANK returns NONE and O(1) extractPlane2d/slice shares backing buffer",
        (case blankCell of NONE => true | SOME _ => false)
        andalso (case validCell of SOME v => approx (1.0e~12, v, 165.0) | NONE => false)
        andalso FitsArray.shape subView = [3, 2]
        andalso not (FitsArray.isCompact subView)
        andalso #offsetBytes descSub > #offsetBytes descOrig
        andalso Word8Vector.length (#bytes descSub) = Word8Vector.length (#bytes descOrig));
      check ("computeStats, sigmaClipStats rejects outlier, percentiles",
        #validCount st = 100 andalso #nanOrBlankCount st = 0
        andalso approx (1.0e~12, #maxVal st, 1000.0)
        andalso #count clip = 99
        andalso #mean clip < 12.0
        andalso List.length pcts = 3 andalso approx (1.0e~12, List.nth (pcts, 2), 1000.0));
      check ("u16Scaling shifts -32768 to 0.0",
        approx (1.0e~12, FitsArray.getPhysical2d (u16Arr, 1, 1), 0.0));
      let
        val minStepView = FitsArray.slice (plane1, [(3, ~1, Option.valOf Int.minInt), (0, 5, 1)])
      in
        check ("FitsArray.slice with Int.minInt step succeeds",
          FitsArray.shape minStepView = [1, 5])
      end
    end

  (* ---- FitsTable Tests (all 11 TFORMs, P/Q VLAs, TDIM, Pretty) ---- *)

  fun colSpec (name, ct, rep, tdim, tscale, tzero, tnull) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = tdim,
    unit = NONE,
    tscale = tscale,
    tzero = tzero,
    tnull = tnull,
    tdisp = NONE,
    comment = NONE
  }

  fun makeAll11TformTable () : FitsTable.t =
    let
      val cL : FitsTable.column = {
        spec = colSpec ("FLAG", FitsTable.ColLogical, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.LogicalCell (Vector.fromList [true]),
          FitsTable.LogicalCell (Vector.fromList [false])
        ]
      }
      val cX : FitsTable.column = {
        spec = colSpec ("BITS", FitsTable.ColBit, FitsTable.Fixed 4, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.BitCell (Vector.fromList [true, false, true, false]),
          FitsTable.BitCell (Vector.fromList [false, true, true, true])
        ]
      }
      val cB : FitsTable.column = {
        spec = colSpec ("U8COL", FitsTable.ColByte, FitsTable.Fixed 1, NONE, NONE, NONE, SOME (Int64.fromInt 255)),
        cells = Vector.fromList [
          FitsTable.ByteCell (Word8Vector.fromList [0w42]),
          FitsTable.ByteCell (Word8Vector.fromList [0w255])
        ]
      }
      val cI : FitsTable.column = {
        spec = colSpec ("I16COL", FitsTable.ColInt16, FitsTable.Fixed 1, NONE, SOME 0.5, SOME 10.0, NONE),
        cells = Vector.fromList [
          FitsTable.Int16Cell (Vector.fromList [20]),
          FitsTable.Int16Cell (Vector.fromList [~4])
        ]
      }
      val cJ : FitsTable.column = {
        spec = colSpec ("I32COL", FitsTable.ColInt32, FitsTable.Fixed 4, SOME [2, 2], NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Int32Cell (Vector.tabulate (4, Int32.fromInt)),
          FitsTable.Int32Cell (Vector.tabulate (4, fn k => Int32.fromInt (k + 10)))
        ]
      }
      val cK : FitsTable.column = {
        spec = colSpec ("I64COL", FitsTable.ColInt64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Int64Cell (Vector.fromList [Int64.fromInt 123456789]),
          FitsTable.Int64Cell (Vector.fromList [Int64.fromInt ~987654321])
        ]
      }
      val cA : FitsTable.column = {
        spec = colSpec ("NAME", FitsTable.ColAscii, FitsTable.Fixed 8, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.AsciiCell "Vega    ",
          FitsTable.AsciiCell "Sirius  "
        ]
      }
      val cE : FitsTable.column = {
        spec = colSpec ("MAG32", FitsTable.ColFloat32, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Float32Cell (Vector.fromList [0.03]),
          FitsTable.Float32Cell (Vector.fromList [~1.46])
        ]
      }
      val cD : FitsTable.column = {
        spec = colSpec ("RA64", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Float64Cell (Vector.fromList [279.23473479]),
          FitsTable.Float64Cell (Vector.fromList [101.28715533])
        ]
      }
      val cC : FitsTable.column = {
        spec = colSpec ("CPLX32", FitsTable.ColComplex32, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Complex32Cell (Vector.fromList [Complex.rect (1.5, ~2.5)]),
          FitsTable.Complex32Cell (Vector.fromList [Complex.rect (~3.0, 4.0)])
        ]
      }
      val cM : FitsTable.column = {
        spec = colSpec ("CPLX64", FitsTable.ColComplex64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Complex64Cell (Vector.fromList [Complex.rect (10.25, ~0.75)]),
          FitsTable.Complex64Cell (Vector.fromList [Complex.rect (0.0, 1.0)])
        ]
      }
      val cP : FitsTable.column = {
        spec = colSpec ("VLAP", FitsTable.ColInt32, FitsTable.VarArray32 4, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 1, Int32.fromInt 2]),
          FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 7, Int32.fromInt 8, Int32.fromInt 9])
        ]
      }
      val cQ : FitsTable.column = {
        spec = colSpec ("VLAQ", FitsTable.ColFloat64, FitsTable.VarArray64 3, NONE, NONE, NONE, NONE),
        cells = Vector.fromList [
          FitsTable.Float64Cell (Vector.fromList [1.25]),
          FitsTable.Float64Cell (Vector.fromList [2.5, 3.75])
        ]
      }
    in
      FitsTable.fromColumns [cL, cX, cB, cI, cJ, cK, cA, cE, cD, cC, cM, cP, cQ]
    end

  fun testFitsTable () =
    let
      val tbl = makeAll11TformTable ()
      val doc = Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.binTableHdu (SOME "ALLTYPES", Fits.emptyHeader, tbl)
      ]
      val bytes = Fits.writeBytes Fits.defaultWriteOptions doc
      val docBack = Fits.readBytes Fits.defaultReadOptions bytes
      val tblBack =
        case #data (Vector.sub (docBack, 1)) of
          Fits.TableData t => t
        | _ => raise Fail "expected TableData"
      val bools = FitsTable.getBools (tblBack, "FLAG")
      val i64s = FitsTable.getInt64s (tblBack, "I64COL")
      val names = FitsTable.getStrings (tblBack, "NAME")
      val scaledI = FitsTable.getReals (tblBack, "I16COL")
      val u8Reals = FitsTable.getReals (tblBack, "U8COL")
      val vlaP0 = FitsTable.getCell (tblBack, 0, "VLAP")
      val vlaQ1 = FitsTable.getCell (tblBack, 1, "VLAQ")
      val cplx64 = FitsTable.getCell (tblBack, 0, "CPLX64")
      val prettyStr = Pretty.render 100 (FitsTable.toPretty {maxRows = 10, maxColWidth = 20} tblBack)
      val (pt1, pr1) = FitsTable.parseTform "1PJ(120)"
      val (pt2, pr2) = FitsTable.parseTform "1QD(64)"
      val tdimBack = Option.mapPartial #tdim (FitsTable.columnSpec (tblBack, "I32COL"))
    in
      check ("FitsTable dimensions and all 11 TFORM + P/Q VLA round-trip",
        FitsTable.nrows tblBack = 2 andalso FitsTable.ncols tblBack = 13
        andalso Vector.sub (bools, 0) = SOME true andalso Vector.sub (bools, 1) = SOME false
        andalso Vector.sub (i64s, 0) = SOME (Int64.fromInt 123456789)
        andalso Vector.sub (names, 0) = "Vega" andalso Vector.sub (names, 1) = "Sirius"
        andalso (case Vector.sub (scaledI, 0) of SOME v => approx (1.0e~12, v, 20.0) | NONE => false)
        andalso (case Vector.sub (u8Reals, 1) of NONE => true | SOME _ => false) (* TNULL = 255 *)
        andalso tdimBack = SOME [2, 2]);
      check ("P/Q VLA heap cells round-trip",
        (case vlaP0 of FitsTable.Int32Cell v => Vector.length v = 2 andalso Int32.toInt (Vector.sub (v, 1)) = 2 | _ => false)
        andalso (case vlaQ1 of FitsTable.Float64Cell v => Vector.length v = 2 andalso approx (1.0e~12, Vector.sub (v, 1), 3.75) | _ => false)
        andalso (case cplx64 of FitsTable.Complex64Cell v => approx (1.0e~12, #re (Vector.sub (v, 0)), 10.25) | _ => false));
      check ("parseTform / formatTform / toPretty / sliceRows / selectColumns",
        pt1 = FitsTable.ColInt32 andalso pr1 = FitsTable.VarArray32 120
        andalso pt2 = FitsTable.ColFloat64 andalso pr2 = FitsTable.VarArray64 64
        andalso FitsTable.formatTform (pt1, pr1) = "1PJ(120)"
        andalso String.isSubstring "Vega" prettyStr
        andalso FitsTable.nrows (FitsTable.sliceRows (tblBack, 1, 1)) = 1
        andalso FitsTable.ncols (FitsTable.selectColumns (tblBack, ["NAME", "RA64"])) = 2);
      Expect.raises ("FitsTable.sliceRows with Int.maxInt raises OutOfRange (never Overflow)",
        isAstroErr AstroError.OutOfRange,
        fn () => FitsTable.sliceRows (tblBack, Option.valOf Int.maxInt, 1))
    end

  (* ---- Fits Container, CONTINUE/HIERARCH, Checksums, Tile Compression, Gzip, Surgical Edit ---- *)

  fun testFitsAndCompression () =
    let
      val longVal = String.concat (List.tabulate (180, fn i => Char.toString (Char.chr (65 + (i mod 26)))))
      val h0 = Fits.emptyHeader
      val h1 = Fits.setCard (h0, "LONGSTR", Fits.ValString longVal, SOME "long continue string")
      val h2 = Fits.setCard (h1, "HIERARCH ESO TEL AIRM START", Fits.ValReal 1.234, SOME "airmass")
      val h3 = Fits.addComment (Fits.addHistory (h2, "calibrated"), "synthetic FITS test")

      val arrI16 = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.I16}
        (fn (x, y) => Real.fromInt ((x * 7 + y * 13) mod 1000))
      val arrF32 = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.F32}
        (fn (x, y) => 100.0 + 10.0 * Math.sin (0.2 * Real.fromInt x) * Math.cos (0.2 * Real.fromInt y))
      val arrI32 = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.I32}
        (fn (x, y) => Real.fromInt (x * 3 + y * 5))

      val codecs : (string * Fits.tile_compression * FitsArray.t * Fits.tile_quantize * real) list = [
        ("NOCOMPRESS", Fits.TileNoCompress, arrI16, Fits.QuantNone, 1.0e~12),
        ("GZIP_1", Fits.TileGzip1, arrI16, Fits.QuantNone, 1.0e~12),
        ("GZIP_2", Fits.TileGzip2, arrI32, Fits.QuantNone, 1.0e~12),
        ("RICE_1", Fits.TileRice1 {blockSize = 32, bytePix = 2}, arrI16, Fits.QuantNone, 1.0e~12),
        ("PLIO_1", Fits.TilePlio1, arrI16, Fits.QuantNone, 1.0e~12),
        ("HCOMPRESS_1", Fits.TileHcompress1 {scale = 0.0, smooth = false}, arrI16, Fits.QuantNone, 1.0e~12),
        ("RICE_1+DITHER1", Fits.TileRice1 {blockSize = 32, bytePix = 4}, arrF32,
          Fits.QuantSubtractiveDither1 {qLevel = 16.0, seed = 1}, 0.5),
        ("GZIP_2+DITHER2", Fits.TileGzip2, arrF32,
          Fits.QuantSubtractiveDither2 {qLevel = 16.0, seed = 2}, 0.5)
      ]

      val tileOk =
        List.all (fn (_, cmp, srcArr, quant, tol) =>
          let
            val cfg : Fits.tile_config = {
              compression = cmp,
              tileShape = SOME [16, 16],
              quantize = quant
            }
            val doc = Vector.fromList [
              Fits.primaryHdu (h3, NONE),
              Fits.compressedImageHdu (SOME "ZIMG", Fits.emptyHeader, cfg, srcArr)
            ]
            val bytes = Fits.writeBytes {writeChecksums = true, gzipOutput = false} doc
            val readOpts : Fits.read_options = {
              limits = AstroLimits.default,
              strict = true,
              verifyChecksums = true,
              autoGunzip = true,
              decompressTiles = true
            }
            val docBack = Fits.readBytes readOpts bytes
            val gotArr =
              case #data (Vector.sub (docBack, 1)) of
                Fits.ImageData a => a
              | _ => raise Fail "expected decompressed ImageData"
            val s0 = FitsArray.toPhysicalReals srcArr
            val s1 = FitsArray.toPhysicalReals gotArr
          in
            Vector.length s0 = Vector.length s1
            andalso List.all (fn i => approx (tol, Vector.sub (s0, i), Vector.sub (s1, i)))
              (List.tabulate (Vector.length s0, fn i => i))
          end) codecs

      (* .fits.gz + CHECKSUM corruption check + surgical updateHeaders *)
      val docRaw = Vector.fromList [
        Fits.primaryHdu (h3, SOME arrI16),
        Fits.imageHdu (SOME "SCI", Fits.emptyHeader, arrI32)
      ]
      val gzBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = true} docRaw
      val docGzBack = Fits.readBytes {
        limits = AstroLimits.default,
        strict = true,
        verifyChecksums = true,
        autoGunzip = true,
        decompressTiles = true
      } gzBytes

      val plainBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = false} docRaw
      val sums = Fits.inspectSource Fits.defaultReadOptions (ByteSource.fromBytes plainBytes)
      val sciSum = Vector.sub (sums, 1)
      val (dstBuf, getEditedBytes) = ByteSink.toBytes ()
      val () = Fits.updateHeaders {
        opts = Fits.defaultReadOptions,
        src = ByteSource.fromBytes plainBytes,
        dst = dstBuf,
        transforms = [(0, fn hdr => Fits.setCard (hdr, "OBJECT", Fits.ValString "M42", SOME "edited"))]
      }
      val editedBytes = getEditedBytes ()
      val editedSums = Fits.inspectSource Fits.defaultReadOptions (ByteSource.fromBytes editedBytes)
      val editedSciSum = Vector.sub (editedSums, 1)
      val origSciPayload = Word8VectorSlice.vector (Word8VectorSlice.slice (
        plainBytes, IntInf.toInt (#dataOffset sciSum), SOME (IntInf.toInt (#paddedDataBytes sciSum))))
      val editSciPayload = Word8VectorSlice.vector (Word8VectorSlice.slice (
        editedBytes, IntInf.toInt (#dataOffset editedSciSum), SOME (IntInf.toInt (#paddedDataBytes editedSciSum))))
      val editedDoc = Fits.readBytes Fits.defaultReadOptions editedBytes

      (* Corrupt a byte in data of plainBytes and check verifyChecksums fails *)
      val corruptBytes = Word8Vector.tabulate (Word8Vector.length plainBytes, fn i =>
        if i = IntInf.toInt (#dataOffset sciSum) then
          Word8.xorb (Word8Vector.sub (plainBytes, i), 0wxFF)
        else Word8Vector.sub (plainBytes, i))
    in
      check ("CONTINUE + HIERARCH + .fits.gz round-trip",
        Fits.getString (#header (Vector.sub (docGzBack, 0)), "LONGSTR") = SOME longVal
        andalso (case Fits.getReal (#header (Vector.sub (docGzBack, 0)), "HIERARCH ESO TEL AIRM START") of
                   SOME r => approx (1.0e~9, r, 1.234) | NONE => false));
      check ("all 5 tile codecs + dithering round-trip", tileOk);
      check ("surgical updateHeaders edits HDU 0 and copies HDU 1 payload verbatim",
        Fits.getString (#header (Vector.sub (editedDoc, 0)), "OBJECT") = SOME "M42"
        andalso origSciPayload = editSciPayload);
      Expect.raises ("corrupted FITS payload fails CHECKSUM verification",
        isAstroErr AstroError.ChecksumMismatch,
        fn () => Fits.readBytes {
          limits = AstroLimits.default,
          strict = true,
          verifyChecksums = true,
          autoGunzip = false,
          decompressTiles = true
        } corruptBytes);

      (* Gate 2 Challenger regressions: PLIO_1 on F32 + 200x200 checkerboard, RICE_1 bytePix=4 on I16,
         truncated 22/23-byte HCOMPRESS_1, ASCII TABLE huge TBCOL1, 76-char HIERARCH keyword *)
      let
        val plioF32Ok =
          let
            val srcArr = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F32}
              (fn (x, y) => 100.0 + 0.5 * Real.fromInt (x + y))
            val doc = Vector.fromList [
              Fits.primaryHdu (Fits.emptyHeader, NONE),
              Fits.compressedImageHdu (SOME "PLIOF32", Fits.emptyHeader,
                {compression = Fits.TilePlio1, tileShape = SOME [16, 16], quantize = Fits.QuantNone}, srcArr)
            ]
            val back = Fits.readBytes Fits.defaultReadOptions (Fits.writeBytes Fits.defaultWriteOptions doc)
            val got = case #data (Vector.sub (back, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"
            val v0 = FitsArray.toPhysicalReals srcArr
            val v1 = FitsArray.toPhysicalReals got
          in
            Vector.length v0 = Vector.length v1
            andalso List.all (fn i => approx (0.5, Vector.sub (v0, i), Vector.sub (v1, i)))
              (List.tabulate (Vector.length v0, fn i => i))
          end

        val plioCheckerOk =
          let
            val cb = FitsArray.fromReals2d {width = 200, height = 200, bitpix = FitsArray.I16}
              (fn (x, y) => if (x + y) mod 2 = 0 then 0.0 else 500.0)
            val doc = Vector.fromList [
              Fits.primaryHdu (Fits.emptyHeader, NONE),
              Fits.compressedImageHdu (SOME "CB", Fits.emptyHeader,
                {compression = Fits.TilePlio1, tileShape = SOME [200, 200], quantize = Fits.QuantNone}, cb)
            ]
            val back = Fits.readBytes Fits.defaultReadOptions (Fits.writeBytes Fits.defaultWriteOptions doc)
            val got = case #data (Vector.sub (back, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"
          in
            approx (1.0e~12, FitsArray.getPhysical2d (got, 199, 199), 0.0)
            andalso approx (1.0e~12, FitsArray.getPhysical2d (got, 199, 198), 500.0)
            andalso approx (1.0e~12, FitsArray.getPhysical2d (got, 0, 0), 0.0)
          end

        val riceB4I16Ok =
          let
            val doc = Vector.fromList [
              Fits.primaryHdu (Fits.emptyHeader, NONE),
              Fits.compressedImageHdu (SOME "R4", Fits.emptyHeader,
                {compression = Fits.TileRice1 {blockSize = 16, bytePix = 4},
                 tileShape = SOME [16, 16], quantize = Fits.QuantNone}, arrI16)
            ]
            val back = Fits.readBytes Fits.defaultReadOptions (Fits.writeBytes Fits.defaultWriteOptions doc)
            val got = case #data (Vector.sub (back, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"
          in
            approx (1.0e~12, FitsArray.getPhysical2d (got, 7, 11), FitsArray.getPhysical2d (arrI16, 7, 11))
          end

        fun makeTruncatedHcompressDoc (nBytes : int) : Word8Vector.vector =
          let
            val baseDoc = Vector.fromList [
              Fits.primaryHdu (Fits.emptyHeader, NONE),
              Fits.compressedImageHdu (SOME "Z", Fits.emptyHeader,
                {compression = Fits.TileHcompress1 {scale = 0.0, smooth = false},
                 tileShape = SOME [16, 16], quantize = Fits.QuantNone}, arrI16)
            ]
            val rawBytes = Fits.writeBytes Fits.defaultWriteOptions baseDoc
            val noDecompOpts : Fits.read_options = {
              limits = AstroLimits.default, strict = false,
              verifyChecksums = false, autoGunzip = false, decompressTiles = false
            }
            val rawDoc = Fits.readBytes noDecompOpts rawBytes
            val zHdu = Vector.sub (rawDoc, 1)
            val tbl = case #data zHdu of Fits.TableData t => t | _ => raise Fail "expected TableData"
            val truncPay = Word8Vector.fromList (0wxDD :: 0wx99 :: List.tabulate (nBytes - 2, fn _ => 0w0))
            val newCols = List.map (fn sp =>
              if String.map Char.toUpper (#name sp) = "COMPRESSED_DATA" then
                {spec = sp, cells = Vector.fromList [FitsTable.ByteCell truncPay]}
              else
                {spec = sp, cells = FitsTable.getColumn (tbl, #name sp)}) (FitsTable.schema tbl)
            val newHdu : Fits.hdu = {
              kind = Fits.BinTableExt,
              header = #header zHdu,
              data = Fits.TableData (FitsTable.fromColumns newCols)
            }
          in
            Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [Vector.sub (rawDoc, 0), newHdu])
          end

        val hier75Key = "HIERARCH ESO INS OPTI1 DET CHIP1 LONG KEYWORD NAME WITH MANY WORDS 1234567"
        val hier78Key = "HIERARCH ESO INS OPTI1 DET CHIP1 LONG KEYWORD NAME WITH MANY WORDS 1234567890"
        val hierDoc = Vector.fromList [
          Fits.primaryHdu (Fits.setCard (Fits.emptyHeader, hier75Key, Fits.ValString "ABCDEFGH", NONE), NONE)
        ]
        val hierBytes = Fits.writeBytes Fits.defaultWriteOptions hierDoc
        val hierBack = Fits.readBytes {
          limits = AstroLimits.default, strict = true,
          verifyChecksums = false, autoGunzip = false, decompressTiles = true
        } hierBytes

        (* ASCII TABLE with huge TBCOL1 = 99999999999999999999 *)
        fun padCard s =
          if String.size s >= 80 then String.substring (s, 0, 80)
          else s ^ CharVector.tabulate (80 - String.size s, fn _ => #" ")
        fun pad2880 s =
          let val r = String.size s mod 2880
          in if r = 0 then s else s ^ CharVector.tabulate (2880 - r, fn _ => #" ") end
        val badAsciiTblStr =
          pad2880 (String.concat (List.map padCard [
            "SIMPLE  =                    T",
            "BITPIX  =                    8",
            "NAXIS   =                    0",
            "EXTEND  =                    T",
            "END"
          ])) ^
          pad2880 (String.concat (List.map padCard [
            "XTENSION= 'TABLE   '",
            "BITPIX  =                    8",
            "NAXIS   =                    2",
            "NAXIS1  =                    4",
            "NAXIS2  =                    1",
            "PCOUNT  =                    0",
            "GCOUNT  =                    1",
            "TFIELDS =                    1",
            "TBCOL1  = 99999999999999999999",
            "TFORM1  = 'I4      '",
            "END"
          ])) ^
          pad2880 "   1"
        fun isAnyAstroErr (AstroError.Error _) = true | isAnyAstroErr _ = false
      in
        check ("PLIO_1 non-constant F32 round-trip", plioF32Ok);
        check ("PLIO_1 200x200 I16 checkerboard round-trip at (199,199)", plioCheckerOk);
        check ("RICE_1 blockSize=16 bytePix=4 on I16 round-trip", riceB4I16Ok);
        Expect.raises ("HCOMPRESS_1 22-byte truncated 0xDD 0x99 rejected with AstroError",
          isAnyAstroErr,
          fn () => Fits.readBytes Fits.defaultReadOptions (makeTruncatedHcompressDoc 22));
        Expect.raises ("HCOMPRESS_1 23-byte truncated 0xDD 0x99 rejected with AstroError",
          isAnyAstroErr,
          fn () => Fits.readBytes Fits.defaultReadOptions (makeTruncatedHcompressDoc 23));
        Expect.raises ("ASCII TABLE huge TBCOL1 raises AstroError (never Overflow)",
          isAnyAstroErr,
          fn () => Fits.readBytes Fits.defaultReadOptions (Byte.stringToBytes badAsciiTblStr));
        check ("75-char HIERARCH keyword + ValString ABCDEFGH strict round-trip",
          Fits.getString (#header (Vector.sub (hierBack, 0)), hier75Key) = SOME "ABCDEFGH");
        Expect.raises ("78-char HIERARCH keyword + ValString ABCDEFGH (> 80 bytes) raises InvalidArgument",
          isAstroErr AstroError.InvalidArgument,
          fn () => Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Fits.primaryHdu (Fits.setCard (Fits.emptyHeader, hier78Key, Fits.ValString "ABCDEFGH", NONE), NONE)
          ]))
      end
    end

  (* ---- FitsStream Reader & Backpatching Writer ---- *)

  fun testFitsStream () =
    let
      val (sink, getStreamBytes) = ByteSink.toBytes ()
      val w = FitsStream.openWriter {writeChecksums = true, gzipOutput = false} sink
      val () = FitsStream.writePrimaryEmpty (w, Fits.setCard (Fits.emptyHeader, "ORIGIN", Fits.ValString "RUNE", NONE))

      val imgSt = FitsStream.beginImage {
        writer = w,
        isPrimary = false,
        extname = SOME "STREAMIMG",
        header = Fits.emptyHeader,
        bitpix = FitsArray.I16,
        shape = [16, 10],
        scaling = FitsArray.unitScaling
      }
      val slab1 = FitsArray.fromReals2d {width = 16, height = 5, bitpix = FitsArray.I16}
        (fn (x, y) => Real.fromInt (x + 100 * y))
      val slab2 = FitsArray.fromReals2d {width = 16, height = 5, bitpix = FitsArray.I16}
        (fn (x, y) => Real.fromInt (x + 100 * (y + 5)))
      val () = FitsStream.writeImageChunk (imgSt, slab1)
      val () = FitsStream.writeImageChunk (imgSt, slab2)
      val () = FitsStream.finishImage imgSt

      val tblSpec = [
        colSpec ("ID", FitsTable.ColInt32, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
        colSpec ("VAL", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE)
      ]
      val tblSt = FitsStream.beginBinTable {
        writer = w,
        extname = SOME "STREAMTBL",
        header = Fits.emptyHeader,
        schema = tblSpec,
        expectedRows = NONE (* forces NAXIS2 backpatch *)
      }
      fun makeChunk startId n =
        FitsTable.fromColumns [
          {spec = List.nth (tblSpec, 0),
           cells = Vector.tabulate (n, fn i => FitsTable.Int32Cell (Vector.fromList [Int32.fromInt (startId + i)]))},
          {spec = List.nth (tblSpec, 1),
           cells = Vector.tabulate (n, fn i => FitsTable.Float64Cell (Vector.fromList [Real.fromInt (startId + i) * 0.5]))}
        ]
      val () = FitsStream.writeTableChunk (tblSt, makeChunk 0 4)
      val () = FitsStream.writeTableChunk (tblSt, makeChunk 4 6)
      val () = FitsStream.finishBinTable tblSt
      val () = FitsStream.closeWriter w

      val bytes = getStreamBytes ()
      val docVerify = Fits.readBytes {
        limits = AstroLimits.default,
        strict = true,
        verifyChecksums = true,
        autoGunzip = false,
        decompressTiles = true
      } bytes
      val r = FitsStream.openReader Fits.defaultReadOptions (ByteSource.fromBytes bytes)
      val rowAcc = ref 0
      val () = FitsStream.streamImageRows {reader = r, hduIndex = 1, chunkRows = 3}
        (fn (_, chunk) => rowAcc := !rowAcc + List.nth (FitsArray.shape chunk, 1))
      val tblAcc = ref 0
      val () = FitsStream.streamTableRows {reader = r, hduIndex = 2, chunkRows = 4}
        (fn (_, chunk) => tblAcc := !tblAcc + FitsTable.nrows chunk)
      val () = FitsStream.closeReader r
    in
      check ("FitsStream backpatches NAXIS2 and checksums cleanly",
        Vector.length docVerify = 3
        andalso Fits.getInt (#header (Vector.sub (docVerify, 2)), "NAXIS2") = SOME 10);
      check ("FitsStream reader streams all image rows and table rows",
        FitsStream.hduCount r = 3
        andalso !rowAcc = 10 andalso !tblAcc = 10);

      (* Gate 2 Challenger regression: non-4-byte chunks with checksums + NAXIS3 stripped for 2D image *)
      let
        val (sinkNon4, getNon4Bytes) = ByteSink.toBytes ()
        val w2 = FitsStream.openWriter {writeChecksums = true, gzipOutput = false} sinkNon4
        val () = FitsStream.writePrimaryEmpty (w2, Fits.emptyHeader)
        val hdrWithNaxis3 = Fits.setCard (Fits.emptyHeader, "NAXIS3", Fits.ValInt 99, NONE)
        val imgSt2 = FitsStream.beginImage {
          writer = w2, isPrimary = false, extname = SOME "U8NON4",
          header = hdrWithNaxis3, bitpix = FitsArray.U8, shape = [3, 2],
          scaling = FitsArray.unitScaling
        }
        val row0 = FitsArray.fromReals2d {width = 3, height = 1, bitpix = FitsArray.U8} (fn (x, _) => Real.fromInt (x + 1))
        val row1 = FitsArray.fromReals2d {width = 3, height = 1, bitpix = FitsArray.U8} (fn (x, _) => Real.fromInt (x + 10))
        val () = FitsStream.writeImageChunk (imgSt2, row0)
        val () = FitsStream.writeImageChunk (imgSt2, row1)
        val () = FitsStream.finishImage imgSt2

        val spec5 = [
          colSpec ("B", FitsTable.ColByte, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
          colSpec ("F", FitsTable.ColFloat32, FitsTable.Fixed 1, NONE, NONE, NONE, NONE)
        ]
        val tblSt2 = FitsStream.beginBinTable {
          writer = w2, extname = SOME "B5NON4", header = Fits.emptyHeader,
          schema = spec5, expectedRows = NONE
        }
        fun mk5Row (b, f) = FitsTable.fromColumns [
          {spec = List.nth (spec5, 0), cells = Vector.fromList [FitsTable.ByteCell (Word8Vector.fromList [b])]},
          {spec = List.nth (spec5, 1), cells = Vector.fromList [FitsTable.Float32Cell (Vector.fromList [f])]}
        ]
        val () = FitsStream.writeTableChunk (tblSt2, mk5Row (0w7, 1.5))
        val () = FitsStream.writeTableChunk (tblSt2, mk5Row (0w9, 2.5))
        val () = FitsStream.finishBinTable tblSt2
        val () = FitsStream.closeWriter w2

        val bytes2 = getNon4Bytes ()
        val optsVerify : Fits.read_options = {
          limits = AstroLimits.default, strict = true,
          verifyChecksums = true, autoGunzip = false, decompressTiles = true
        }
        val sums2 = Fits.inspectSource optsVerify (ByteSource.fromBytes bytes2)
        val doc2 = Fits.readBytes optsVerify bytes2
        val imgHdr2 = #header (Vector.sub (doc2, 1))
      in
        check ("FitsStream non-4-byte chunks verifyChecksums and strip stale NAXIS3",
          Vector.length sums2 = 3
          andalso Vector.length doc2 = 3
          andalso Fits.getInt (imgHdr2, "NAXIS") = SOME 2
          andalso Fits.getInt (imgHdr2, "NAXIS3") = NONE)
      end
    end

  (* ---- Wcs Tests (all 28 projections, SIP, TPV, -TAB, Paper III, Paper IV, WCSa, footprint, fitTanSip) ---- *)

  fun testWcsProjectionsAndDistortions () =
    let
      val projs : (Wcs.projection * (int * real) list * real * real) list = [
        (Wcs.AZP, [(1, 2.0), (2, 10.0)], 0.3, 1.1),
        (Wcs.SZP, [(1, 2.0), (2, 15.0), (3, 75.0)], 0.3, 1.1),
        (Wcs.TAN, [], 0.25, 1.3),
        (Wcs.STG, [], 0.4, 0.9),
        (Wcs.SIN, [(1, 0.05), (2, ~0.05)], 0.2, 1.2),
        (Wcs.ARC, [], ~0.5, 0.8),
        (Wcs.ZPN, [(1, 1.0), (3, 0.02)], 0.2, 1.35),
        (Wcs.ZEA, [], 0.6, 0.7),
        (Wcs.AIR, [(1, 45.0)], 0.3, 1.0),
        (Wcs.CYP, [(1, 1.0), (2, 1.0)], 0.7, 0.4),
        (Wcs.CEA, [(1, 1.0)], ~0.8, 0.35),
        (Wcs.CAR, [], 1.1, ~0.45),
        (Wcs.MER, [], ~1.0, 0.5),
        (Wcs.SFL, [], 0.9, ~0.3),
        (Wcs.PAR, [], ~0.7, 0.4),
        (Wcs.MOL, [], 0.8, ~0.35),
        (Wcs.AIT, [], ~0.9, 0.3),
        (Wcs.COP, [(1, 45.0), (2, 15.0)], 0.3, 0.8),
        (Wcs.COE, [(1, 45.0), (2, 15.0)], 0.3, 0.8),
        (Wcs.COD, [(1, 45.0), (2, 15.0)], 0.3, 0.8),
        (Wcs.COO, [(1, 45.0), (2, 15.0)], 0.3, 0.8),
        (Wcs.BON, [(1, 45.0)], 0.35, 0.75),
        (Wcs.PCO, [], 0.4, 0.6),
        (Wcs.TSC, [], 0.2, 0.7),
        (Wcs.CSC, [], ~0.25, 0.65),
        (Wcs.QSC, [], 0.15, ~0.55),
        (Wcs.HPX, [(1, 4.0), (2, 3.0)], 0.4, 0.3),
        (Wcs.XPH, [], 0.4, 0.3)
      ]
      val allProjOk =
        List.all (fn (pr, pvs, phi, theta) =>
          let
            val (xDeg, yDeg) = Wcs.projectNative (pr, pvs) (phi, theta)
            val (phi2, theta2) = Wcs.deprojectNative (pr, pvs) (xDeg, yDeg)
            val dPhi = Real.abs (Math.sin (0.5 * (phi2 - phi)))
            val dTheta = Real.abs (theta2 - theta)
          in
            dPhi < 1.0e~11 andalso dTheta < 1.0e~11
          end) projs

      val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT

      (* SIP distortion *)
      val sip : Wcs.sip_distortion = {
        aOrder = 2, bOrder = 2,
        aCoeffs = [(2, 0, 1.5e~5), (1, 1, ~0.8e~5), (0, 2, 0.5e~5)],
        bCoeffs = [(2, 0, ~0.6e~5), (1, 1, 1.2e~5), (0, 2, ~1.1e~5)],
        apOrder = NONE, bpOrder = NONE, apCoeffs = [], bpCoeffs = []
      }
      val wSip = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (512.0, 512.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~2.7777778e~4, 0.0), (0.0, 2.7777778e~4)),
        distortion = Wcs.Sip sip
      }
      val skySip = Wcs.pixToSky Wcs.ZeroBased wSip (620.0, 410.0)
      val (pxSip, pySip) = Wcs.skyToPix Wcs.ZeroBased ctx wSip skySip

      (* SIP order-3 large-offset round-trip regression (|u| ~ 500, |v| ~ 500) *)
      val sip3 : Wcs.sip_distortion = {
        aOrder = 3, bOrder = 3,
        aCoeffs = [(2, 0, 1.2e~5), (1, 1, ~0.7e~5), (0, 2, 0.5e~5), (3, 0, 1.5e~8), (1, 2, ~1.0e~8)],
        bCoeffs = [(2, 0, ~0.5e~5), (1, 1, 1.1e~5), (0, 2, ~0.9e~5), (2, 1, 1.2e~8), (0, 3, ~1.4e~8)],
        apOrder = NONE, bpOrder = NONE, apCoeffs = [], bpCoeffs = []
      }
      val wSip3 = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (512.0, 512.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~2.7777778e~4, 0.0), (0.0, 2.7777778e~4)),
        distortion = Wcs.Sip sip3
      }
      val largeSipPts = [(12.0, 999.0), (999.0, 12.0), (12.0, 12.0), (1012.0, 1012.0)]
      val largeSipOk =
        List.all (fn (px, py) =>
          let
            val wCoord = Wcs.pixToWorld Wcs.ZeroBased wSip3 (Vector.fromList [px, py])
            val pBack = Wcs.worldToPix Wcs.ZeroBased wSip3 wCoord
          in
            approx (1.0e~8, Vector.sub (pBack, 0), px)
            andalso approx (1.0e~8, Vector.sub (pBack, 1), py)
          end) largeSipPts

      (* TPV distortion *)
      val tpv : Wcs.tpv_distortion = {
        pv1 = [(0, 0.0), (1, 1.0), (2, 0.0), (4, 1.0e~3)],
        pv2 = [(0, 0.0), (1, 1.0), (2, 0.0), (4, ~1.0e~3)]
      }
      val wTpv = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (256.0, 256.0),
        crvalDeg = (120.0, ~25.0),
        cdMatrix = ((~5.5555556e~4, 0.0), (0.0, 5.5555556e~4)),
        distortion = Wcs.Tpv tpv
      }
      val skyTpv = Wcs.pixToSky Wcs.ZeroBased wTpv (300.0, 210.0)
      val (pxTpv, pyTpv) = Wcs.skyToPix Wcs.ZeroBased ctx wTpv skyTpv

      (* -TAB distortion *)
      val wTab = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (50.0, 50.0),
        crvalDeg = (45.0, 15.0),
        cdMatrix = ((~5.0e~4, 0.0), (0.0, 5.0e~4)),
        distortion = Wcs.TabLookup {
          extName = "DISTAB",
          xGrid = Vector.fromList [0.0, 100.0],
          yGrid = Vector.fromList [0.0, 100.0],
          dxTable = Vector.fromList [0.0, 0.2, 0.1, 0.3],
          dyTable = Vector.fromList [0.0, ~0.1, 0.2, 0.1]
        }
      }
      val skyTab = Wcs.pixToSky Wcs.FitsOneBased wTab (60.0, 40.0)
      val (pxTab, pyTab) = Wcs.skyToPix Wcs.FitsOneBased ctx wTab skyTab

      (* Paper III Spectral + Paper IV Time + Alternating WCSa *)
      val hdrSpecTime = Fits.headerFromCards [
        Fits.KeyCard {keyword = "WCSAXES", value = Fits.ValInt 2, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE1", value = Fits.ValString "WAVE-LOG", comment = NONE},
        Fits.KeyCard {keyword = "CUNIT1", value = Fits.ValString "m", comment = NONE},
        Fits.KeyCard {keyword = "CRPIX1", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL1", value = Fits.ValReal 5.0e~7, comment = NONE},
        Fits.KeyCard {keyword = "CDELT1", value = Fits.ValReal 1.0e~9, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE2", value = Fits.ValString "TIME", comment = NONE},
        Fits.KeyCard {keyword = "TIMESYS", value = Fits.ValString "TT", comment = NONE},
        Fits.KeyCard {keyword = "TIMEUNIT", value = Fits.ValString "s", comment = NONE},
        Fits.KeyCard {keyword = "MJDREF", value = Fits.ValReal 59000.0, comment = NONE},
        Fits.KeyCard {keyword = "CRPIX2", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL2", value = Fits.ValReal 100.0, comment = NONE},
        Fits.KeyCard {keyword = "CDELT2", value = Fits.ValReal 30.0, comment = NONE},
        (* Alternating WCSA *)
        Fits.KeyCard {keyword = "WCSAXESA", value = Fits.ValInt 2, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE1A", value = Fits.ValString "GLON-AIT", comment = NONE},
        Fits.KeyCard {keyword = "CTYPE2A", value = Fits.ValString "GLAT-AIT", comment = NONE},
        Fits.KeyCard {keyword = "CRPIX1A", value = Fits.ValReal 10.0, comment = NONE},
        Fits.KeyCard {keyword = "CRPIX2A", value = Fits.ValReal 10.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL1A", value = Fits.ValReal 120.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL2A", value = Fits.ValReal 30.0, comment = NONE},
        Fits.KeyCard {keyword = "CDELT1A", value = Fits.ValReal ~0.1, comment = NONE},
        Fits.KeyCard {keyword = "CDELT2A", value = Fits.ValReal 0.1, comment = NONE}
      ]
      val wSpecTime = AstroIo.wcsFromFitsHeader {header = hdrSpecTime, alt = NONE, docOpt = NONE}
      val wAltA = AstroIo.wcsFromFitsHeader {header = hdrSpecTime, alt = SOME #"A", docOpt = NONE}
      val worldST = Wcs.pixToWorld Wcs.FitsOneBased wSpecTime (Vector.fromList [11.0, 5.0])
      val pixSTBack = Wcs.worldToPix Wcs.FitsOneBased wSpecTime worldST
      val tAxis = Wcs.pixToTime Wcs.FitsOneBased wSpecTime 5.0

      (* Footprint & fitTanSip *)
      val fp = Wcs.calcFootprint wSip {width = 1024, height = 1024}
      val tiePts = Vector.tabulate (25, fn i =>
        let
          val x = 100.0 + Real.fromInt ((i mod 5) * 200)
          val y = 100.0 + Real.fromInt ((i div 5) * 200)
          val sky = Wcs.pixToSky Wcs.ZeroBased wSip (x, y)
        in
          ((x, y), sky)
        end)
      val fitted = Wcs.fitTanSip {
        frame = AstroFrame.ICRS,
        pairs = tiePts,
        sipOrder = SOME 2,
        crpixOpt = SOME (512.0, 512.0)
      }
      val hdrSipRound = AstroIo.wcsToFitsHeader {wcs = wSip, alt = NONE}
      val wSipBack = AstroIo.wcsFromFitsHeader {header = hdrSipRound, alt = NONE, docOpt = NONE}
      val (sx, sy) = Wcs.pixelScaleArcsec wSipBack
    in
      check ("all 28 Paper II projections round-trip < 1e-11 rad", allProjOk);
      check ("SIP, TPV, and -TAB distortions round-trip",
        approx (1.0e~6, pxSip, 620.0) andalso approx (1.0e~6, pySip, 410.0)
        andalso largeSipOk
        andalso approx (1.0e~4, pxTpv, 300.0) andalso approx (1.0e~4, pyTpv, 210.0)
        andalso approx (1.0e~4, pxTab, 60.0) andalso approx (1.0e~4, pyTab, 40.0));
      check ("Paper III spectral WAVE-LOG + Paper IV time + WCSa",
        Wcs.spectralType wSpecTime = SOME Wcs.SpecWave
        andalso Wcs.timeScale wSpecTime = SOME AstroTime.TT
        andalso approx (1.0e~9, Vector.sub (pixSTBack, 0), 11.0)
        andalso approx (1.0e~9, Vector.sub (pixSTBack, 1), 5.0)
        andalso approx (1.0e~8, AstroTime.toMjd tAxis, 59000.0 + 220.0 / 86400.0)
        andalso Wcs.celestialProjection wAltA = SOME Wcs.AIT
        andalso (case Wcs.celestialFrame wAltA of SOME AstroFrame.Galactic => true | _ => false));
      check ("calcFootprint, pixelScaleArcsec, and fitTanSip",
        List.length fp = 4
        andalso approx (1.0e~4, sx, 1.0) andalso approx (1.0e~4, sy, 1.0)
        andalso #rmsArcsec fitted < 0.05);

      (* Gate 2 Challenger regressions: 1-row CPDIS/D2IM XGRID/YGRID rejected, -TAB COORDS with NaN rejected *)
      let
        val cpdisHdr = Fits.headerFromCards [
          Fits.KeyCard {keyword = "WCSAXES", value = Fits.ValInt 2, comment = NONE},
          Fits.KeyCard {keyword = "CTYPE1", value = Fits.ValString "RA---TAN", comment = NONE},
          Fits.KeyCard {keyword = "CTYPE2", value = Fits.ValString "DEC--TAN", comment = NONE},
          Fits.KeyCard {keyword = "CRPIX1", value = Fits.ValReal 10.0, comment = NONE},
          Fits.KeyCard {keyword = "CRPIX2", value = Fits.ValReal 10.0, comment = NONE},
          Fits.KeyCard {keyword = "CRVAL1", value = Fits.ValReal 180.0, comment = NONE},
          Fits.KeyCard {keyword = "CRVAL2", value = Fits.ValReal 30.0, comment = NONE},
          Fits.KeyCard {keyword = "CDELT1", value = Fits.ValReal ~0.01, comment = NONE},
          Fits.KeyCard {keyword = "CDELT2", value = Fits.ValReal 0.01, comment = NONE},
          Fits.KeyCard {keyword = "CPDIS1", value = Fits.ValString "Lookup", comment = NONE},
          Fits.KeyCard {keyword = "DP1", value = Fits.ValString "EXTVER: 1", comment = NONE},
          Fits.KeyCard {keyword = "D2IM1", value = Fits.ValString "D2IM", comment = NONE}
        ]
        val oneRowGridTbl = FitsTable.fromColumns [
          {spec = colSpec ("XGRID", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
           cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [0.0])]},
          {spec = colSpec ("YGRID", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
           cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [0.0])]},
          {spec = colSpec ("DX", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
           cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [0.0])]},
          {spec = colSpec ("DY", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
           cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [0.0])]}
        ]
        val cpdisDoc = Vector.fromList [
          Fits.primaryHdu (cpdisHdr, NONE),
          Fits.binTableHdu (SOME "WCSDVARR", Fits.emptyHeader, oneRowGridTbl)
        ]

        val tabHdr = Fits.headerFromCards [
          Fits.KeyCard {keyword = "WCSAXES", value = Fits.ValInt 1, comment = NONE},
          Fits.KeyCard {keyword = "CTYPE1", value = Fits.ValString "WAVE-TAB", comment = NONE},
          Fits.KeyCard {keyword = "CRPIX1", value = Fits.ValReal 1.0, comment = NONE},
          Fits.KeyCard {keyword = "CRVAL1", value = Fits.ValReal 0.0, comment = NONE},
          Fits.KeyCard {keyword = "CDELT1", value = Fits.ValReal 1.0, comment = NONE},
          Fits.KeyCard {keyword = "PS1_0", value = Fits.ValString "WCS-TAB", comment = NONE},
          Fits.KeyCard {keyword = "PS1_1", value = Fits.ValString "COORDS", comment = NONE}
        ]
        val nanCoordsTbl = FitsTable.fromColumns [
          {spec = colSpec ("COORDS", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
           cells = Vector.fromList [
             FitsTable.Float64Cell (Vector.fromList [500.0]),
             FitsTable.Float64Cell (Vector.fromList [0.0 / 0.0])
           ]}
        ]
        val tabNanDoc = Vector.fromList [
          Fits.primaryHdu (tabHdr, NONE),
          Fits.binTableHdu (SOME "WCS-TAB", Fits.emptyHeader, nanCoordsTbl)
        ]
      in
        Expect.raises ("1-row CPDIS/D2IM XGRID/YGRID rejected with FormatError",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.wcsFromFitsHeader {header = cpdisHdr, alt = NONE, docOpt = SOME cpdisDoc});
        Expect.raises ("-TAB COORDS with NaN rejected with FormatError",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.wcsFromFitsHeader {header = tabHdr, alt = NONE, docOpt = SOME tabNanDoc});

        (* Audit regressions: AIR derivative/Taylor series, Euler r=0 degeneracy, 3D cube cdMatrix2d,
           date-only DATEREF, AP_ORDER DoS, HPX overflow, and -TAB binary search *)
        let
          val airCases = [
            (90.0, 0.3, 89.9999 * AstroConst.degToRad),
            (90.0, 0.5, 89.5 * AstroConst.degToRad),
            (45.0, ~0.7, 89.995 * AstroConst.degToRad),
            (45.0, 1.1, 10.0 * AstroConst.degToRad),
            (0.0, ~0.4, 89.999 * AstroConst.degToRad),
            (0.0, 0.8, ~30.0 * AstroConst.degToRad)
          ]
          val airOk =
            List.all (fn (tb, phi, th) =>
              let
                val (xd, yd) = Wcs.projectNative (Wcs.AIR, [(1, tb)]) (phi, th)
                val (phi2, th2) = Wcs.deprojectNative (Wcs.AIR, [(1, tb)]) (xd, yd)
              in
                Real.abs (Math.sin (0.5 * (phi2 - phi))) < 1.0e~12
                andalso Real.abs (th2 - th) < 1.0e~12
              end) airCases

          (* Degenerate Euler pole: CAR (theta0=0) at CRVAL=(0,0) with LONPOLE=90, LATPOLE=30 *)
          val wDegen = Wcs.fromHeaderCards {
            cards = [
              ("WCSAXES", Wcs.HdrInt 2),
              ("CTYPE1", Wcs.HdrString "RA---CAR"),
              ("CTYPE2", Wcs.HdrString "DEC--CAR"),
              ("CRPIX1", Wcs.HdrReal 10.0),
              ("CRPIX2", Wcs.HdrReal 10.0),
              ("CRVAL1", Wcs.HdrReal 0.0),
              ("CRVAL2", Wcs.HdrReal 0.0),
              ("CDELT1", Wcs.HdrReal ~0.1),
              ("CDELT2", Wcs.HdrReal 0.1),
              ("LONPOLE", Wcs.HdrReal 90.0),
              ("LATPOLE", Wcs.HdrReal 30.0)
            ],
            alt = NONE,
            resolveTab = fn _ => NONE
          }
          val skyDegen = Wcs.pixToSky Wcs.FitsOneBased wDegen (15.0, 12.0)
          val (pxDegen, pyDegen) = Wcs.skyToPix Wcs.FitsOneBased ctx wDegen skyDegen

          (* 3D spectral-celestial cube (FREQ, RA, DEC): celestial axes at indices (1, 2) *)
          val wCube3d = Wcs.fromHeaderCards {
            cards = [
              ("WCSAXES", Wcs.HdrInt 3),
              ("CTYPE1", Wcs.HdrString "FREQ"),
              ("CTYPE2", Wcs.HdrString "RA---TAN"),
              ("CTYPE3", Wcs.HdrString "DEC--TAN"),
              ("CRPIX1", Wcs.HdrReal 1.0),
              ("CRPIX2", Wcs.HdrReal 50.0),
              ("CRPIX3", Wcs.HdrReal 50.0),
              ("CRVAL1", Wcs.HdrReal 1.42e9),
              ("CRVAL2", Wcs.HdrReal 180.0),
              ("CRVAL3", Wcs.HdrReal 30.0),
              ("CDELT1", Wcs.HdrReal 1.0e5),
              ("CDELT2", Wcs.HdrReal ~0.001),
              ("CDELT3", Wcs.HdrReal 0.001)
            ],
            alt = NONE,
            resolveTab = fn _ => NONE
          }
          val (sc3x, sc3y) = Wcs.pixelScaleArcsec wCube3d

          (* Paper IV date-only DATEREF *)
          val wDateOnly = Wcs.fromHeaderCards {
            cards = [
              ("WCSAXES", Wcs.HdrInt 1),
              ("CTYPE1", Wcs.HdrString "TIME"),
              ("TIMESYS", Wcs.HdrString "TT"),
              ("TIMEUNIT", Wcs.HdrString "s"),
              ("DATEREF", Wcs.HdrString "2020-01-01"),
              ("CRPIX1", Wcs.HdrReal 1.0),
              ("CRVAL1", Wcs.HdrReal 0.0),
              ("CDELT1", Wcs.HdrReal 60.0)
            ],
            alt = NONE,
            resolveTab = fn _ => NONE
          }
          val tDateOnly = Wcs.pixToTime Wcs.FitsOneBased wDateOnly 2.0

          (* 100-point non-uniform -TAB binary search round-trip *)
          val tab100 = Wcs.fromHeaderCards {
            cards = [
              ("WCSAXES", Wcs.HdrInt 1),
              ("CTYPE1", Wcs.HdrString "WAVE-TAB"),
              ("CRPIX1", Wcs.HdrReal 1.0),
              ("CRVAL1", Wcs.HdrReal 0.0),
              ("CDELT1", Wcs.HdrReal 1.0),
              ("PS1_0", Wcs.HdrString "WCS-TAB"),
              ("PS1_1", Wcs.HdrString "COORDS")
            ],
            alt = NONE,
            resolveTab = fn _ => SOME {
              columns = [("COORDS", Vector.tabulate (100, fn i => 4000.0 + Real.fromInt i * 10.0 + 0.05 * Real.fromInt (i * i)))]
            }
          }
          val wTab57 = Wcs.pixToWorld Wcs.FitsOneBased tab100 (Vector.fromList [57.3])
          val pTab57 = Wcs.worldToPix Wcs.FitsOneBased tab100 wTab57
        in
          check ("AIR projection small-angle & general round-trip < 1e-12 rad", airOk);
          check ("computeEulerPole degenerate r=0 case finite and invertible",
            approx (1.0e~9, pxDegen, 15.0) andalso approx (1.0e~9, pyDegen, 12.0));
          check ("3D cube (FREQ, RA, DEC) pixelScaleArcsec reads celestial columns (1, 2)",
            approx (1.0e~6, sc3x, 3.6) andalso approx (1.0e~6, sc3y, 3.6));
          check ("Paper IV date-only DATEREF parsed cleanly",
            approx (1.0e~9, AstroTime.toMjd tDateOnly, 58849.0 + 60.0 / 86400.0));
          check ("100-point -TAB binary search round-trips",
            approx (1.0e~9, Vector.sub (pTab57, 0), 57.3));
          Expect.raises ("SIP huge AP_ORDER=1000000 rejected with FormatError (no DoS)",
            isAstroErr AstroError.FormatError,
            fn () => Wcs.fromHeaderCards {
              cards = [
                ("WCSAXES", Wcs.HdrInt 2),
                ("CTYPE1", Wcs.HdrString "RA---TAN-SIP"),
                ("CTYPE2", Wcs.HdrString "DEC--TAN-SIP"),
                ("CRPIX1", Wcs.HdrReal 10.0), ("CRPIX2", Wcs.HdrReal 10.0),
                ("CRVAL1", Wcs.HdrReal 0.0), ("CRVAL2", Wcs.HdrReal 0.0),
                ("CD1_1", Wcs.HdrReal ~0.001), ("CD2_2", Wcs.HdrReal 0.001),
                ("A_ORDER", Wcs.HdrInt 2), ("B_ORDER", Wcs.HdrInt 2),
                ("AP_ORDER", Wcs.HdrInt 1000000)
              ],
              alt = NONE,
              resolveTab = fn _ => NONE
            });
          Expect.raises ("HPX huge PV2_1=1e20 raises SingularTransform (never Overflow)",
            isAstroErr AstroError.SingularTransform,
            fn () => Wcs.projectNative (Wcs.HPX, [(1, 1.0e20), (2, 3.0)]) (0.1, 0.2));
          Expect.raises ("huge WCSAXES IntInf raises OutOfRange (never Overflow)",
            isAstroErr AstroError.OutOfRange,
            fn () => Wcs.fromHeaderCards {
              cards = [("WCSAXES", Wcs.HdrInt (IntInf.pow (10, 30)))],
              alt = NONE,
              resolveTab = fn _ => NONE
            })
        end
      end
    end

  fun propWcsTanRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (0, 359), Gen.intRange (~80, 80), Gen.intRange (~300, 300))
      fun show (raD, decD, dPix) =
        "ra=" ^ Int.toString raD ^ " dec=" ^ Int.toString decD ^ " dpix=" ^ Int.toString dPix
    in
      runProp ("wcs-tan-roundtrip", 80,
        Prop.forAllGen (gen, show) (fn (raD, decD, dPix) =>
          let
            val w = Wcs.makeCelestialTan {
              frame = AstroFrame.ICRS,
              crpix = (500.0, 500.0),
              crvalDeg = (Real.fromInt raD, Real.fromInt decD),
              cdMatrix = ((~2.7777778e~4, 0.0), (0.0, 2.7777778e~4)),
              distortion = Wcs.NoDistortion
            }
            val px = 500.0 + Real.fromInt dPix
            val py = 500.0 - Real.fromInt (dPix div 2)
            val sky = Wcs.pixToSky Wcs.ZeroBased w (px, py)
            val (px2, py2) = Wcs.skyToPix Wcs.ZeroBased (AstroFrame.defaultObsContext AstroTime.j2000TT) w sky
          in
            Prop.holds (approx (1.0e~8, px2, px) andalso approx (1.0e~8, py2, py))
          end))
    end

  fun testFitsIoAuditRegressions () =
    let
      fun padCard s =
        if String.size s >= 80 then String.substring (s, 0, 80)
        else s ^ CharVector.tabulate (80 - String.size s, fn _ => #" ")
      fun pad2880 s =
        let val r = String.size s mod 2880
        in if r = 0 then s else s ^ CharVector.tabulate (2880 - r, fn _ => #" ") end
      fun makeFitsHdrBlock cards =
        pad2880 (String.concat (List.map padCard cards))

      (* 1. FitsArray: Inf * bscale=0 -> NONE (not SOME NaN), sigmaClipStats large scale, clampToInt64 extreme float *)
      val infArr = FitsArray.withScaling (
        {bscale = 0.0, bzero = 5.0, blank = NONE},
        FitsArray.fromRealVector {shape = [2, 1], bitpix = FitsArray.F64}
          (Vector.fromList [1.0 / 0.0, 2.0]))
      val infPhys0 = FitsArray.getPhysical (infArr, [0, 0])
      val infPhys1 = FitsArray.getPhysical (infArr, [1, 0])

      val bigArr = FitsArray.fromRealVector {shape = [10, 1], bitpix = FitsArray.F64}
        (Vector.fromList [1.0e200, 1.01e200, 0.99e200, 1.0e200, 1.02e200,
                          0.98e200, 1.0e200, 1.01e200, 0.99e200, 5.0e201])
      val bigClip = FitsArray.sigmaClipStats {sigmaLow = 3.0, sigmaHigh = 3.0, maxIters = 5} bigArr

      val clampArr = FitsArray.fromRealVector {shape = [2, 1], bitpix = FitsArray.I64}
        (Vector.fromList [1.0e308, ~1.0e308])
      val clampMax = FitsArray.getRawInt64 (clampArr, [0, 0])
      val clampMin = FitsArray.getRawInt64 (clampArr, [1, 0])

      (* 2. FitsTable: Inf * tscale=0 -> NONE, parseTform rAw substring convention *)
      val infTbl = FitsTable.fromColumns [
        {spec = colSpec ("X", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, SOME 0.0, SOME 1.0, NONE),
         cells = Vector.fromList [
           FitsTable.Float64Cell (Vector.fromList [1.0 / 0.0]),
           FitsTable.Float64Cell (Vector.fromList [3.0])
         ]}
      ]
      val infReals = FitsTable.getReals (infTbl, "X")
      val (rawCt, rawRep) = FitsTable.parseTform "16A8"

      (* 3. Fits header real parsing: "1.E5", "1.D-03", ".5D+2", BZERO=2^63 on BITPIX=64, 300-card CONTINUE *)
      val sciHdrBytes = Byte.stringToBytes (makeFitsHdrBlock [
        "SIMPLE  =                    T",
        "BITPIX  =                   64",
        "NAXIS   =                    1",
        "NAXIS1  =                    2",
        "BZERO   =  9223372036854775808",
        "BSCALE  =                    1",
        "V1      =                1.E5 ",
        "V2      =              1.D-03 ",
        "V3      =              .5D+2  ",
        "END"
      ])
      val i64Payload = Word8Array.array (2880, 0w0)
      val () = Binary.setI64BE (i64Payload, 0, Int64.toLarge (Option.valOf Int64.minInt))
      val () = Binary.setI64BE (i64Payload, 8, IntInf.fromInt ~1)
      val sciDoc = Fits.readBytes Fits.defaultReadOptions (Word8Vector.concat [sciHdrBytes, Word8Array.vector i64Payload])
      val sciHdr = #header (Vector.sub (sciDoc, 0))
      val sciImg = case #data (Vector.sub (sciDoc, 0)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"

      val badRealBytes = Byte.stringToBytes (makeFitsHdrBlock [
        "SIMPLE  =                    T",
        "BITPIX  =                    8",
        "NAXIS   =                    0",
        "BADVAL  =              1.5XYZ ",
        "END"
      ])

      val longContStr = String.concat (List.tabulate (300, fn i =>
        "SEG" ^ Int.toString (i mod 10) ^ "0123456789ABCDEF"))
      val contDoc = Vector.fromList [
        Fits.primaryHdu (Fits.setCard (Fits.emptyHeader, "BIGSTR", Fits.ValString longContStr, NONE), NONE)
      ]
      val contBack = Fits.readBytes Fits.defaultReadOptions (Fits.writeBytes Fits.defaultWriteOptions contDoc)

      (* 4. ASCII TABLE round-trip with Byte, Int16, Float32 tiny exponents *)
      val ascTbl = FitsTable.fromColumns [
        {spec = colSpec ("B", FitsTable.ColByte, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.ByteCell (Word8Vector.fromList [0w200]), FitsTable.ByteCell (Word8Vector.fromList [0w5])]},
        {spec = colSpec ("I16", FitsTable.ColInt16, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.Int16Cell (Vector.fromList [~12345]), FitsTable.Int16Cell (Vector.fromList [32000])]},
        {spec = colSpec ("F32", FitsTable.ColFloat32, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.Float32Cell (Vector.fromList [1.234567e~11]), FitsTable.Float32Cell (Vector.fromList [~9.8765e~20])]},
        {spec = colSpec ("F64", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [~1.23456789012345e~250]), FitsTable.Float64Cell (Vector.fromList [42.5])]}
      ]
      val ascDocBytes = Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.asciiTableHdu (SOME "ASCAUDIT", Fits.emptyHeader, ascTbl)
      ])
      val ascDocBack = Fits.readBytes Fits.defaultReadOptions ascDocBytes
      val ascTblBack = case #data (Vector.sub (ascDocBack, 1)) of Fits.TableData t => t | _ => raise Fail "expected TableData"
      val ascB = FitsTable.getInt64s (ascTblBack, "B")
      val ascI16 = FitsTable.getInt64s (ascTblBack, "I16")
      val ascF32 = FitsTable.getReals (ascTblBack, "F32")
      val ascF64 = FitsTable.getReals (ascTblBack, "F64")

      (* 5. BINTABLE NullCell preserves NaN for Float64 and TNULL for Int32; rejects bad fixed vector len *)
      val nullBinTbl = FitsTable.fromColumns [
        {spec = colSpec ("F", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [2.5]), FitsTable.NullCell]},
        {spec = colSpec ("K", FitsTable.ColInt32, FitsTable.Fixed 1, NONE, NONE, NONE, SOME (Int64.fromInt ~999)),
         cells = Vector.fromList [FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 7]), FitsTable.NullCell]}
      ]
      val nullBinBack = Fits.readBytes Fits.defaultReadOptions (Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.binTableHdu (SOME "NULLBIN", Fits.emptyHeader, nullBinTbl)
      ]))
      val nullBinTblBack = case #data (Vector.sub (nullBinBack, 1)) of Fits.TableData t => t | _ => raise Fail "expected TableData"
      val nullBinF = FitsTable.getReals (nullBinTblBack, "F")
      val nullBinK = FitsTable.getInt64s (nullBinTblBack, "K")

      val badLenTbl = FitsTable.fromColumns [
        {spec = colSpec ("V", FitsTable.ColInt32, FitsTable.Fixed 3, NONE, NONE, NONE, NONE),
         cells = Vector.fromList [FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 1])]}
      ]

      (* 6. BINTABLE VLA heap aliasing OOM bomb rejected by Fits.readBytes and FitsStream.streamTableRows *)
      val vlaBombBytes =
        let
          val hdr1 = makeFitsHdrBlock [
            "SIMPLE  =                    T",
            "BITPIX  =                    8",
            "NAXIS   =                    0",
            "EXTEND  =                    T",
            "END"
          ]
          val hdr2 = makeFitsHdrBlock [
            "XTENSION= 'BINTABLE'",
            "BITPIX  =                    8",
            "NAXIS   =                    2",
            "NAXIS1  =                    8",
            "NAXIS2  =                  200",
            "PCOUNT  =                  200",
            "GCOUNT  =                    1",
            "TFIELDS =                    1",
            "TTYPE1  = 'VLA     '",
            "TFORM1  = '1PB(200)'",
            "END"
          ]
          val dataArr = Word8Array.array (2880, 0w0)
          fun setRow r =
            if r >= 200 then ()
            else (
              Binary.setI32BE (dataArr, r * 8, Int32.fromInt 200);
              Binary.setI32BE (dataArr, r * 8 + 4, Int32.fromInt 0);
              setRow (r + 1)
            )
          val () = setRow 0
        in
          Word8Vector.concat [Byte.stringToBytes (hdr1 ^ hdr2), Word8Array.vector dataArr]
        end
      val tightHeapLim : AstroLimits.t = {
        maxFileBytes = #maxFileBytes AstroLimits.default,
        maxHeaderCards = #maxHeaderCards AstroLimits.default,
        maxHdus = #maxHdus AstroLimits.default,
        maxAxes = #maxAxes AstroLimits.default,
        maxElements = #maxElements AstroLimits.default,
        maxHeapBytes = 10000,
        maxTileBytes = #maxTileBytes AstroLimits.default,
        maxTableRows = #maxTableRows AstroLimits.default,
        maxTableCols = #maxTableCols AstroLimits.default,
        maxSpkSegments = #maxSpkSegments AstroLimits.default,
        maxMocRanges = #maxMocRanges AstroLimits.default,
        maxSources = #maxSources AstroLimits.default,
        maxXmlDepth = #maxXmlDepth AstroLimits.default
      }
      val tightHeapOpts : Fits.read_options = {
        limits = tightHeapLim, strict = false,
        verifyChecksums = false, autoGunzip = false, decompressTiles = true
      }

      (* 7. Crafted overflowing ASCII TABLE Int32 & bad TFORM F10.abc.xyz *)
      val overflowAsciiBytes = Byte.stringToBytes (
        makeFitsHdrBlock [
          "SIMPLE  =                    T",
          "BITPIX  =                    8",
          "NAXIS   =                    0",
          "EXTEND  =                    T",
          "END"
        ] ^
        makeFitsHdrBlock [
          "XTENSION= 'TABLE   '",
          "BITPIX  =                    8",
          "NAXIS   =                    2",
          "NAXIS1  =                   10",
          "NAXIS2  =                    1",
          "PCOUNT  =                    0",
          "GCOUNT  =                    1",
          "TFIELDS =                    1",
          "TBCOL1  =                    1",
          "TFORM1  = 'I10     '",
          "END"
        ] ^
        pad2880 "9999999999")

      val badAsciiTformBytes = Byte.stringToBytes (
        makeFitsHdrBlock [
          "SIMPLE  =                    T",
          "BITPIX  =                    8",
          "NAXIS   =                    0",
          "EXTEND  =                    T",
          "END"
        ] ^
        makeFitsHdrBlock [
          "XTENSION= 'TABLE   '",
          "BITPIX  =                    8",
          "NAXIS   =                    2",
          "NAXIS1  =                   10",
          "NAXIS2  =                    1",
          "PCOUNT  =                    0",
          "GCOUNT  =                    1",
          "TFIELDS =                    1",
          "TBCOL1  =                    1",
          "TFORM1  = 'F10.2.3 '",
          "END"
        ] ^
        pad2880 "       1.0")

      (* 8. HCOMPRESS_1 wide 2048x1 row tile (active-region quadtree O(npix) memory) *)
      val row2048 = FitsArray.fromReals2d {width = 2048, height = 1, bitpix = FitsArray.I16}
        (fn (x, _) => Real.fromInt ((x * 37) mod 500 - 250))
      val hcompRowBytes = Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.compressedImageHdu (SOME "HROW", Fits.emptyHeader,
          {compression = Fits.TileHcompress1 {scale = 0.0, smooth = false},
           tileShape = SOME [2048, 1], quantize = Fits.QuantNone}, row2048)
      ])
      val hcompRowBack = Fits.readBytes Fits.defaultReadOptions hcompRowBytes
      val hcompRowImg = case #data (Vector.sub (hcompRowBack, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"

      (* 9. ZIMAGE RICE_1 + QuantSubtractiveDither2 on extreme F64 (~1e308, 0.0, +1e308, NaN) *)
      val extF64 = FitsArray.fromRealVector {shape = [4, 1], bitpix = FitsArray.F64}
        (Vector.fromList [~1.0e308, 0.0, 1.0e308, 0.0 / 0.0])
      val extZBytes = Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.compressedImageHdu (SOME "ZEXT", Fits.emptyHeader,
          {compression = Fits.TileRice1 {blockSize = 4, bytePix = 4},
           tileShape = SOME [4, 1],
           quantize = Fits.QuantSubtractiveDither2 {qLevel = 16.0, seed = 1}}, extF64)
      ])
      val extZBack = Fits.readBytes Fits.defaultReadOptions extZBytes
      val extZImg = case #data (Vector.sub (extZBack, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"

      (* 10. NOCOMPRESS F64 ZIMAGE with stray ZSCALE/ZZERO cards still decodes raw F64 (not I32) *)
      val nocompF64 = FitsArray.fromRealVector {shape = [2, 2], bitpix = FitsArray.F64}
        (Vector.fromList [1.25, ~2.5, 3.75, 4.5])
      val nocompRawDoc = Fits.readBytes {
        limits = AstroLimits.default, strict = false,
        verifyChecksums = false, autoGunzip = false, decompressTiles = false
      } (Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.compressedImageHdu (SOME "ZNC", Fits.emptyHeader,
          {compression = Fits.TileNoCompress, tileShape = SOME [2, 2], quantize = Fits.QuantNone}, nocompF64)
      ]))
      val nocompZHdu = Vector.sub (nocompRawDoc, 1)
      val nocompWithZscaleHdr =
        Fits.setCard (Fits.setCard (#header nocompZHdu, "ZSCALE", Fits.ValReal 2.0, NONE), "ZZERO", Fits.ValReal 10.0, NONE)
      val nocompWithZscaleBytes = Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
        Vector.sub (nocompRawDoc, 0),
        {kind = Fits.BinTableExt, header = nocompWithZscaleHdr, data = #data nocompZHdu}
      ])
      val nocompDecoded = Fits.readBytes Fits.defaultReadOptions nocompWithZscaleBytes
      val nocompImg = case #data (Vector.sub (nocompDecoded, 1)) of Fits.ImageData a => a | _ => raise Fail "expected ImageData"

      (* 11. Crafted RICE_1 huge unary zero run & crafted PLIO_1 negative pvRef *)
      val riceZeroBombBytes =
        let
          val rawDoc = Fits.readBytes {
            limits = AstroLimits.default, strict = false,
            verifyChecksums = false, autoGunzip = false, decompressTiles = false
          } (Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Fits.primaryHdu (Fits.emptyHeader, NONE),
            Fits.compressedImageHdu (SOME "ZR", Fits.emptyHeader,
              {compression = Fits.TileRice1 {blockSize = 16, bytePix = 2},
               tileShape = SOME [16, 1], quantize = Fits.QuantNone},
              FitsArray.fromReals2d {width = 16, height = 1, bitpix = FitsArray.I16} (fn _ => 0.0))
          ]))
          val zHdu = Vector.sub (rawDoc, 1)
          val tbl = case #data zHdu of Fits.TableData t => t | _ => raise Fail "expected TableData"
          (* bytePix=2: 2 header bytes (0,0), fsField=1 (k=0) = 0001 in top 4 bits, then 20000 zero bytes -> >160000 unary zeros *)
          val badRice = Word8Vector.tabulate (20004, fn i => if i = 2 then 0wx10 else 0w0)
          val newCols = List.map (fn sp =>
            if String.map Char.toUpper (#name sp) = "COMPRESSED_DATA" then
              {spec = sp, cells = Vector.fromList [FitsTable.ByteCell badRice]}
            else {spec = sp, cells = FitsTable.getColumn (tbl, #name sp)}) (FitsTable.schema tbl)
        in
          Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Vector.sub (rawDoc, 0),
            {kind = Fits.BinTableExt,
             header = Fits.setCard (#header zHdu, "PCOUNT", Fits.ValInt 20004, NONE),
             data = Fits.TableData (FitsTable.fromColumns newCols)}
          ])
        end

      val plioNegBombBytes =
        let
          val rawDoc = Fits.readBytes {
            limits = AstroLimits.default, strict = false,
            verifyChecksums = false, autoGunzip = false, decompressTiles = false
          } (Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Fits.primaryHdu (Fits.emptyHeader, NONE),
            Fits.compressedImageHdu (SOME "ZP", Fits.emptyHeader,
              {compression = Fits.TilePlio1, tileShape = SOME [4, 1], quantize = Fits.QuantNone},
              FitsArray.fromReals2d {width = 4, height = 1, bitpix = FitsArray.I16} (fn _ => 0.0))
          ]))
          val zHdu = Vector.sub (rawDoc, 1)
          val tbl = case #data zHdu of Fits.TableData t => t | _ => raise Fail "expected TableData"
          (* 8 16-bit words: llFirst=7, 0, llLen=8, 0,0,0,0, op=3 (sub) data=10 -> pv = 1 - 10 = -9 *)
          val plioArr = Word8Array.array (16, 0w0)
          val () = Binary.setI16BE (plioArr, 0, 7)
          val () = Binary.setI16BE (plioArr, 4, 8)
          val () = Binary.setI16BE (plioArr, 14, 3 * 4096 + 10)
          val newCols = List.map (fn sp =>
            if String.map Char.toUpper (#name sp) = "COMPRESSED_DATA" then
              {spec = sp, cells = Vector.fromList [FitsTable.ByteCell (Word8Array.vector plioArr)]}
            else {spec = sp, cells = FitsTable.getColumn (tbl, #name sp)}) (FitsTable.schema tbl)
        in
          Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Vector.sub (rawDoc, 0),
            {kind = Fits.BinTableExt,
             header = Fits.setCard (#header zHdu, "PCOUNT", Fits.ValInt 16, NONE),
             data = Fits.TableData (FitsTable.fromColumns newCols)}
          ])
        end

      (* 12. FitsStream.beginImage with non-empty user header preserves FITS mandatory keyword order under strict=true *)
      val (streamSink, getStreamOut) = ByteSink.toBytes ()
      val sw = FitsStream.openWriter {writeChecksums = true, gzipOutput = false} streamSink
      val () = FitsStream.writePrimaryEmpty (sw, Fits.emptyHeader)
      val userObjHdr = Fits.setCard (Fits.emptyHeader, "OBJECT", Fits.ValString "M31", SOME "target")
      val imgS = FitsStream.beginImage {
        writer = sw, isPrimary = false, extname = SOME "ORDERED",
        header = userObjHdr, bitpix = FitsArray.I16, shape = [4, 2],
        scaling = FitsArray.unitScaling
      }
      val () = FitsStream.writeImageChunk (imgS, FitsArray.fromReals2d {width = 4, height = 2, bitpix = FitsArray.I16} (fn (x, y) => Real.fromInt (x + y)))
      val () = FitsStream.finishImage imgS
      val () = FitsStream.closeWriter sw
      val orderedDoc = Fits.readBytes {
        limits = AstroLimits.default, strict = true,
        verifyChecksums = true, autoGunzip = false, decompressTiles = true
      } (getStreamOut ())
    in
      check ("FitsArray Inf * bscale=0 returns NONE (not SOME NaN)",
        not (Option.isSome infPhys0) andalso (case infPhys1 of SOME v => approx (1.0e~12, v, 5.0) | NONE => false));
      check ("FitsArray sigmaClipStats handles 1e200 magnitude without overflow",
        #count bigClip = 9 andalso approxRel (1.0e~6, 0.0, #mean bigClip, 1.0e200));
      check ("FitsArray extreme floats clamp cleanly to Int64 bounds",
        clampMax = Option.valOf Int64.maxInt andalso clampMin = Option.valOf Int64.minInt);
      check ("FitsTable Inf * tscale=0 returns NONE and parseTform accepts rAw",
        not (Option.isSome (Vector.sub (infReals, 0)))
        andalso (case Vector.sub (infReals, 1) of SOME v => approx (1.0e~12, v, 1.0) | NONE => false)
        andalso rawCt = FitsTable.ColAscii andalso rawRep = FitsTable.Fixed 16);
      Expect.raises ("FitsTable.parseTform rejects 16A0", isAstroErr AstroError.FormatError,
        fn () => FitsTable.parseTform "16A0");
      Expect.raises ("FitsTable.parseTform rejects 4J2", isAstroErr AstroError.FormatError,
        fn () => FitsTable.parseTform "4J2");
      check ("FITS header scientific notation (1.E5, 1.D-03, .5D+2) and BITPIX=64 BZERO=2^63",
        (case Fits.getReal (sciHdr, "V1") of SOME v => approx (1.0e~9, v, 1.0e5) | NONE => false)
        andalso (case Fits.getReal (sciHdr, "V2") of SOME v => approx (1.0e~12, v, 1.0e~3) | NONE => false)
        andalso (case Fits.getReal (sciHdr, "V3") of SOME v => approx (1.0e~9, v, 50.0) | NONE => false)
        andalso (case FitsArray.getPhysical (sciImg, [0]) of SOME v => approx (1.0e~12, v, 0.0) | NONE => false));
      Expect.raises ("FITS header rejects trailing junk 1.5XYZ in strict mode",
        isAstroErr AstroError.FormatError,
        fn () => Fits.readBytes {
          limits = AstroLimits.default, strict = true,
          verifyChecksums = false, autoGunzip = false, decompressTiles = true
        } badRealBytes);
      check ("300-card CONTINUE string parses cleanly",
        Fits.getString (#header (Vector.sub (contBack, 0)), "BIGSTR") = SOME longContStr);
      check ("ASCII TABLE round-trips Byte, Int16, Float32 small exponents, and Float64",
        Vector.sub (ascB, 0) = SOME (Int64.fromInt 200)
        andalso Vector.sub (ascI16, 0) = SOME (Int64.fromInt ~12345)
        andalso (case Vector.sub (ascF32, 0) of SOME v => approxRel (1.0e~5, 0.0, v, 1.234567e~11) | NONE => false)
        andalso (case Vector.sub (ascF32, 1) of SOME v => approxRel (1.0e~5, 0.0, v, ~9.8765e~20) | NONE => false)
        andalso (case Vector.sub (ascF64, 0) of SOME v => approxRel (1.0e~12, 0.0, v, ~1.23456789012345e~250) | NONE => false));
      check ("BINTABLE NullCell preserves NaN for Float64 and TNULL for Int32",
        (case Vector.sub (nullBinF, 0) of SOME v => approx (1.0e~12, v, 2.5) | NONE => false)
        andalso not (Option.isSome (Vector.sub (nullBinF, 1)))
        andalso Vector.sub (nullBinK, 0) = SOME (Int64.fromInt 7)
        andalso not (Option.isSome (Vector.sub (nullBinK, 1))));
      Expect.raises ("BINTABLE write rejects mismatched fixed vector length",
        isAstroErr AstroError.InvalidArgument,
        fn () => Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
          Fits.primaryHdu (Fits.emptyHeader, NONE),
          Fits.binTableHdu (SOME "BADLEN", Fits.emptyHeader, badLenTbl)
        ]));
      Expect.raises ("Fits.readBytes rejects VLA heap aliasing OOM bomb with LimitExceeded",
        isAstroErr AstroError.LimitExceeded,
        fn () => Fits.readBytes tightHeapOpts vlaBombBytes);
      Expect.raises ("FitsStream.streamTableRows rejects VLA heap aliasing OOM bomb with LimitExceeded",
        isAstroErr AstroError.LimitExceeded,
        fn () =>
          let val r = FitsStream.openReader tightHeapOpts (ByteSource.fromBytes vlaBombBytes)
          in (FitsStream.streamTableRows {reader = r, hduIndex = 1, chunkRows = 200} (fn _ => ());
              FitsStream.closeReader r) end);
      Expect.raises ("ASCII TABLE overflowing Int32 raises FormatError (never Overflow)",
        isAstroErr AstroError.FormatError,
        fn () => Fits.readBytes Fits.defaultReadOptions overflowAsciiBytes);
      Expect.raises ("ASCII TABLE malformed F10.2.3 raises FormatError",
        isAstroErr AstroError.FormatError,
        fn () => Fits.readBytes Fits.defaultReadOptions badAsciiTformBytes);
      check ("HCOMPRESS_1 2048x1 row tile round-trips bit-exact",
        approx (1.0e~12, FitsArray.getPhysical2d (hcompRowImg, 0, 0), FitsArray.getPhysical2d (row2048, 0, 0))
        andalso approx (1.0e~12, FitsArray.getPhysical2d (hcompRowImg, 2047, 0), FitsArray.getPhysical2d (row2048, 2047, 0)));
      check ("ZIMAGE RICE_1+DITHER2 handles extreme ~1e308/+1e308/0.0/NaN without overflow",
        (case FitsArray.getPhysical (extZImg, [1, 0]) of SOME v => approx (1.0e~12, v, 0.0) | NONE => false)
        andalso not (Option.isSome (FitsArray.getPhysical (extZImg, [3, 0])))
        andalso (case FitsArray.getPhysical (extZImg, [0, 0]) of SOME v => v < ~0.99e308 | NONE => false)
        andalso (case FitsArray.getPhysical (extZImg, [2, 0]) of SOME v => v > 0.99e308 | NONE => false));
      check ("NOCOMPRESS F64 ZIMAGE ignores stray ZSCALE/ZZERO cards",
        approx (1.0e~12, FitsArray.getPhysical2d (nocompImg, 0, 0), 1.25)
        andalso approx (1.0e~12, FitsArray.getPhysical2d (nocompImg, 1, 1), 4.5));
      Expect.raises ("RICE_1 huge unary zero bomb raises FormatError",
        isAstroErr AstroError.FormatError,
        fn () => Fits.readBytes Fits.defaultReadOptions riceZeroBombBytes);
      Expect.raises ("PLIO_1 negative pixel value bomb raises FormatError",
        isAstroErr AstroError.FormatError,
        fn () => Fits.readBytes Fits.defaultReadOptions plioNegBombBytes);
      check ("FitsStream.beginImage with user OBJECT card keeps XTENSION first under strict=true",
        Fits.getString (#header (Vector.sub (orderedDoc, 1)), "OBJECT") = SOME "M31")
    end

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

  val tests =
    Test.describe "astro/fits_wcs"
      [Test.it "fits-array" (fn () => wrapDiag testFitsArray),
       Test.it "fits-table" (fn () => wrapDiag testFitsTable),
       Test.it "fits-container-tile-surgical" (fn () => wrapDiag testFitsAndCompression),
       Test.it "fits-stream" (fn () => wrapDiag testFitsStream),
       Test.it "fits-io-audit-regressions" (fn () => wrapDiag testFitsIoAuditRegressions),
       Test.it "wcs-projections-and-distortions" (fn () => wrapDiag testWcsProjectionsAndDistortions),
       Test.it "prop-wcs-tan-roundtrip" propWcsTanRoundTrip]
end

structure AstroFitsWcsTestsMain =
  Main (struct val name = "astro/fits_wcs" val tests = AstroFitsWcsTests.tests end)
val () = AstroFitsWcsTestsMain.main ()
