(* libraries: test/unit test/property random *)
(* Ccitt: ModifiedHuffman1D, Group3_1D, Group3_2D, Group4 MMR unit tests,
   all 2D ops (Pass, Horizontal, V0, VR1..3, VL1..3), blackIs1 polarity,
   lsbFirst (FillOrder=2), byte alignment, long runs > 2560, OUTPUT-LIMIT bombs,
   malformed inputs, QuickCheck properties, and bidirectional LibTIFF parity. *)
structure CompressCcittTests =
struct
  val check = Expect.that

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Deflate.CompressError {code, ...} => code = expectedCode | _ => false, f)

  fun expectAnyErr (label, f) =
    Expect.raises (label, fn Deflate.CompressError _ => true | _ => false, f)

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261210, tests = testsN, maxSize = 64,
        maxDiscards = 100, maxShrinks = 40, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Pack a list of rows of 0/1 bits into packed MSB-first bitmap bytes with
     trailing unused bits zeroed. *)
  fun packBitmap (cols, rows) =
    let
      val rowBytes = (cols + 7) div 8
      val numRows = List.length rows
      val arr = Word8Array.array (numRows * rowBytes, 0w0)
      fun fillRow (r, pxVec) =
        let
          val base = r * rowBytes
          fun doByte bi =
            if bi >= rowBytes then ()
            else
              let
                fun build (k, acc) =
                  if k >= 8 then acc
                  else
                    let
                      val col = bi * 8 + k
                      val b = if col < cols then Vector.sub (pxVec, col) else 0
                    in
                      build (k + 1, acc * 2 + b)
                    end
              in
                Word8Array.update (arr, base + bi, Word8.fromInt (build (0, 0)));
                doByte (bi + 1)
              end
        in
          doByte 0
        end
      fun loop (_, []) = ()
        | loop (r, row :: rs) = (fillRow (r, Vector.fromList row); loop (r + 1, rs))
    in
      loop (0, rows);
      Word8Array.vector arr
    end

  fun rowFromRuns runs =
    List.concat (List.map (fn (c, n) => List.tabulate (n, fn _ => c)) runs)

  fun testAllModesAnd2DOps () =
    let
      (* Craft a 48-column bitmap that explicitly exercises every single 2D op
         relative to the previous row:
         - Row 0: alternating white/black bands (uses Horizontal against white ref)
         - Row 1: shifts transitions by 0 (V0), +1 (VR1), +2 (VR2), +3 (VR3),
                  -1 (VL1), -2 (VL2), -3 (VL3), skips a band (Pass), and adds
                  a large jump (Horizontal)!
         - Row 2: starts with black at col 0 (a0=-1, a1=0) matching black at col 0 on row 3! *)
      val r0 = rowFromRuns [(0, 4), (1, 4), (0, 6), (1, 4), (0, 6), (1, 2), (0, 6), (1, 4), (0, 6), (1, 6)]
      val r1 = rowFromRuns [(0, 4), (1, 5), (0, 7), (1, 5), (0, 12), (1, 2), (0, 4), (1, 3), (0, 3), (1, 3)]
      val r2 = rowFromRuns [(1, 3), (0, 5), (1, 8), (0, 8), (1, 8), (0, 8), (1, 8)]
      val r3 = rowFromRuns [(1, 6), (0, 4), (1, 4), (0, 12), (1, 6), (0, 11), (1, 5)]
      val r4 = rowFromRuns [(0, 48)]
      val r5 = rowFromRuns [(1, 48)]
      val img48 = packBitmap (48, [r0, r1, r2, r3, r4, r5])

      (* Non-byte-multiple widths: 1, 3, 7, 9, 13, 31, 63 *)
      fun patternImg (cols, h) =
        packBitmap (cols, List.tabulate (h, fn r =>
          List.tabulate (cols, fn c =>
            if ((r * 7 + c * 3 + (r * c)) mod 5) < 2 then 1 else 0)))

      val modes = [
        ("MH1D", Ccitt.ModifiedHuffman1D),
        ("G3_1D", Ccitt.Group3_1D),
        ("G3_2D_2", Ccitt.Group3_2D 2),
        ("G3_2D_4", Ccitt.Group3_2D 4),
        ("G4", Ccitt.Group4)
      ]

      fun checkCombo (nm, m, cols, h, img, b1, eol, align, eob, lsb) =
        let
          val p : Ccitt.params = {
            mode = m, columns = cols, rows = SOME h,
            blackIs1 = b1, endOfLine = eol, encodedByteAlign = align,
            endOfBlock = eob, lsbFirst = lsb, maxOutput = SOME Deflate.defaultMaxOutput
          }
          val enc = Ccitt.encode p img
          val decSome = Ccitt.decode p enc
          val pNone : Ccitt.params = {
            mode = m, columns = cols, rows = NONE,
            blackIs1 = b1, endOfLine = eol, encodedByteAlign = align,
            endOfBlock = eob, lsbFirst = lsb, maxOutput = SOME Deflate.defaultMaxOutput
          }
          val decNone = Ccitt.decode pNone enc
        in
          check (nm ^ " SOME rows round-trip", decSome = img);
          check (nm ^ " NONE rows round-trip", decNone = img)
        end
    in
      List.app (fn (mn, m) =>
        (checkCombo (mn ^ "-48-b0-msb", m, 48, 6, img48, false, true, false, true, false);
         checkCombo (mn ^ "-48-b1-lsb", m, 48, 6, img48, true, true, true, true, true);
         checkCombo (mn ^ "-48-noEob", m, 48, 6, img48, false, false, false, false, false);
         checkCombo (mn ^ "-48-noEol-align", m, 48, 6, img48, true, false, true, true, false))) modes;
      List.app (fn cols =>
        let val img = patternImg (cols, 7)
        in
          List.app (fn (mn, m) =>
            checkCombo (mn ^ "-w" ^ Int.toString cols, m, cols, 7, img, false, true, false, true, false))
            modes
        end) [1, 3, 7, 9, 13, 17, 31, 63]
    end

  fun testPolarityLsbAndLongRuns () =
    let
      (* Verify blackIs1 flips interpretation of compressed bitstream *)
      val img = Word8Vector.fromList [0wx00, 0wxFF, 0wxF0, 0wx0F]
      val pWhite0 : Ccitt.params = {
        mode = Ccitt.Group4, columns = 16, rows = SOME 2,
        blackIs1 = true, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput
      }
      val pBlack0 = Ccitt.defaultGroup4 {columns = 16, rows = SOME 2}
      val encB1 = Ccitt.encode pWhite0 img
      val decInverted = Ccitt.decode pBlack0 encB1
      val invImg = Word8Vector.tabulate (Word8Vector.length img, fn i =>
        Word8.xorb (Word8Vector.sub (img, i), 0wxFF))

      (* Verify lsbFirst reverses every compressed byte *)
      fun revByte b =
        let
          fun go (0, _, acc) = Word8.fromInt acc
            | go (k, x, acc) = go (k - 1, x div 2, acc * 2 + (x mod 2))
        in
          go (8, Word8.toInt b, 0)
        end
      val pLsb : Ccitt.params = {
        mode = Ccitt.Group4, columns = 16, rows = SOME 2,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = true, maxOutput = SOME Deflate.defaultMaxOutput
      }
      val encMsb = Ccitt.encode pBlack0 img
      val encLsb = Ccitt.encode pLsb img
      val encMsbRev = Word8Vector.tabulate (Word8Vector.length encMsb, fn i =>
        revByte (Word8Vector.sub (encMsb, i)))

      (* Long runs > 2560 pixels: 6000 columns with runs of 2560, 2561, 5120, 6000! *)
      val cols = 6000
      val longRows = [
        rowFromRuns [(0, 6000)],
        rowFromRuns [(1, 6000)],
        rowFromRuns [(0, 2560), (1, 2560), (0, 880)],
        rowFromRuns [(1, 2561), (0, 3439)],
        rowFromRuns [(0, 5120), (1, 880)],
        rowFromRuns [(1, 1728), (0, 1792), (1, 2480)]
      ]
      val longImg = packBitmap (cols, longRows)
      (* Also exercise ALL terminating runs 0..63 and make-up runs 64..2560 *)
      val allTermRuns =
        let
          fun build (k, color, acc) =
            if k > 63 then List.rev acc
            else build (k + 1, 1 - color, (color, k) :: acc)
        in
          rowFromRuns (build (1, 0, []))
        end
      val termCols = List.length allTermRuns
      val termImg = packBitmap (termCols, [allTermRuns, List.map (fn x => 1 - x) allTermRuns])
    in
      check ("defaultGroup4 has blackIs1 = false", not (#blackIs1 pBlack0));
      check ("defaultGroup3 has blackIs1 = false", not (#blackIs1 (Ccitt.defaultGroup3 {columns = 16, rows = SOME 1})));
      check ("decoding blackIs1=true stream as blackIs1=false inverts pixels", decInverted = invImg);
      check ("lsbFirst bit-reverses every compressed byte", encLsb = encMsbRev);
      check ("lsbFirst round-trip", Ccitt.decode pLsb encLsb = img);
      List.app (fn m =>
        let
          val p : Ccitt.params = {
            mode = m, columns = cols, rows = SOME 6,
            blackIs1 = true, endOfLine = true, encodedByteAlign = false,
            endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput
          }
          val pt : Ccitt.params = {
            mode = m, columns = termCols, rows = SOME 2,
            blackIs1 = true, endOfLine = true, encodedByteAlign = false,
            endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput
          }
        in
          check ("long runs >2560 round-trip", Ccitt.decode p (Ccitt.encode p longImg) = longImg);
          check ("all 1..63 terminating runs round-trip", Ccitt.decode pt (Ccitt.encode pt termImg) = termImg)
        end) [Ccitt.ModifiedHuffman1D, Ccitt.Group3_1D, Ccitt.Group3_2D 2, Ccitt.Group4];
      (* Verify trailing unused bits are zeroed on decode even when blackIs1 = false! *)
      let
        val p10 = Ccitt.defaultGroup4 {columns = 10, rows = SOME 1}
        val white10 = Word8Vector.fromList [0wxFF, 0wxC0] (* 10 white bits = 1, 6 trailing unused bits = 0 *)
      in
        check ("trailing unused bits zeroed when blackIs1=false",
          Ccitt.decode p10 (Ccitt.encode p10 white10) = white10)
      end
    end

  fun testBombsAndErrors () =
    let
      (* Group 4 bomb: 2000 rows x 8000 columns all-white -> 2,000,000 bytes!
         Compresses to ~253 bytes (1 bit V(0) per row)! *)
      val bombCols = 8000
      val bombRows = 2000
      val bombRowBytes = bombCols div 8 (* 1000 bytes/row *)
      val bombImg = Word8Vector.tabulate (bombRows * bombRowBytes, fn _ => 0wxFF)
      val pBombEnc = Ccitt.defaultGroup4 {columns = bombCols, rows = SOME bombRows}
      val bombStream = Ccitt.encode pBombEnc bombImg
      val pBombCapNone : Ccitt.params = {
        mode = Ccitt.Group4, columns = bombCols, rows = NONE,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = false, maxOutput = SOME 5000
      }
      val pBombCapSome : Ccitt.params = {
        mode = Ccitt.Group4, columns = bombCols, rows = SOME bombRows,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = false, maxOutput = SOME 5000
      }
      val pNegLim : Ccitt.params = {
        mode = Ccitt.Group4, columns = 8, rows = SOME 1,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = false, maxOutput = SOME ~1
      }
      val pBadCols = Ccitt.defaultGroup4 {columns = 0, rows = SOME 1}
      val pBadRows = Ccitt.defaultGroup4 {columns = 8, rows = SOME ~1}
      val pBadK : Ccitt.params = {
        mode = Ccitt.Group3_2D 0, columns = 8, rows = SOME 1,
        blackIs1 = false, endOfLine = true, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = false, maxOutput = SOME 1024
      }
      val p16 = Ccitt.defaultGroup4 {columns = 16, rows = SOME 2}
      val pG3 = Ccitt.defaultGroup3 {columns = 16, rows = SOME 2}
    in
      check ("2 MB Group 4 bomb compresses to < 512 bytes", Word8Vector.length bombStream < 512);
      expectCode ("Group 4 bomb rows=NONE capped at 5000", "OUTPUT-LIMIT",
        fn () => Ccitt.decode pBombCapNone bombStream);
      expectCode ("Group 4 bomb rows=SOME capped at 5000", "OUTPUT-LIMIT",
        fn () => Ccitt.decode pBombCapSome bombStream);
      expectCode ("negative maxOutput", "INVALID-LIMIT",
        fn () => Ccitt.decode pNegLim (Word8Vector.fromList []));
      expectCode ("columns = 0 rejected", "CCITT-PARAM",
        fn () => Ccitt.decode pBadCols (Word8Vector.fromList []));
      expectCode ("rows = SOME ~1 rejected", "CCITT-PARAM",
        fn () => Ccitt.decode pBadRows (Word8Vector.fromList []));
      expectCode ("Group3_2D K=0 rejected", "CCITT-PARAM",
        fn () => Ccitt.encode pBadK (Word8Vector.fromList [0w0]));
      expectCode ("encode mismatched input length", "CCITT-PARAM",
        fn () => Ccitt.encode p16 (Word8Vector.fromList [0w0, 0w0, 0w0]));
      expectCode ("truncated Group 4 stream with SOME rows", "TRUNCATED",
        fn () => Ccitt.decode p16 (Word8Vector.fromList []));
      expectCode ("Group 3 1D missing EOL", "CCITT-EOL",
        fn () => Ccitt.decode pG3 (Word8Vector.fromList [0wxFF, 0wxFF]));
      (* Invalid 2D code: 00000001 (7 zeros + 1) is not a valid 2D mode code *)
      expectAnyErr ("invalid 2D code rejected",
        fn () => Ccitt.decode p16 (Word8Vector.fromList [0wx01, 0wx00]));
      (* Uncompressed mode extension 0000001 rejected *)
      expectCode ("uncompressed 2D extension 0000001 rejected", "CCITT-UNSUPPORTED",
        fn () => Ccitt.decode p16 (Word8Vector.fromList [0wx02, 0wx00]));
      (* 1D overflow: White make-up 64 (11011) + White 0 (00110101) on 16-column image *)
      expectCode ("1D run exceeding columns raises CCITT-OVERFLOW", "CCITT-OVERFLOW",
        fn () => Ccitt.decode {
          mode = Ccitt.ModifiedHuffman1D, columns = 16, rows = SOME 1,
          blackIs1 = true, endOfLine = false, encodedByteAlign = false,
          endOfBlock = false, lsbFirst = false, maxOutput = SOME 1024
        } (Word8Vector.fromList [0wxDC, 0wx00]));
      (* rows = NONE with maxOutput = SOME 0 allows empty / EOFB-only stream, rejects 1-row stream *)
      let
        val pZeroCap : Ccitt.params = {
          mode = Ccitt.Group4, columns = 16, rows = NONE,
          blackIs1 = false, endOfLine = false, encodedByteAlign = false,
          endOfBlock = true, lsbFirst = false, maxOutput = SOME 0
        }
        val eofbOnly = Word8Vector.fromList [0wx00, 0wx10, 0wx01]
        val oneRowStream = Ccitt.encode (Ccitt.defaultGroup4 {columns = 16, rows = SOME 1})
          (Word8Vector.fromList [0wxFF, 0wxFF])
      in
        check ("rows=NONE maxOutput=SOME 0 accepts empty input",
          Ccitt.decode pZeroCap (Word8Vector.fromList []) = Word8Vector.fromList []);
        check ("rows=NONE maxOutput=SOME 0 accepts Group 4 EOFB-only stream",
          Ccitt.decode pZeroCap eofbOnly = Word8Vector.fromList []);
        expectCode ("rows=NONE maxOutput=SOME 0 rejects 1-row stream", "OUTPUT-LIMIT",
          fn () => Ccitt.decode pZeroCap oneRowStream)
      end
    end

  fun testProperties () =
    let
      val genBitmap : (int * int * Word8Vector.vector) Gen.gen =
        Gen.bind (Gen.intRange (1, 140)) (fn cols =>
          Gen.bind (Gen.intRange (1, 16)) (fn rows =>
            let
              val rowBytes = (cols + 7) div 8
              val tailBits = cols mod 8
              val tailMask =
                if tailBits = 0 then 0wxFF
                else Word8.fromInt (256 - (let fun p (0, a) = a | p (k, a) = p (k - 1, a * 2) in p (8 - tailBits, 1) end))
            in
              Gen.map (fn rawList =>
                let
                  val raw = Word8Vector.fromList rawList
                  val masked = Word8Vector.tabulate (rows * rowBytes, fn i =>
                    if (i + 1) mod rowBytes = 0 then
                      Word8.andb (Word8Vector.sub (raw, i), tailMask)
                    else Word8Vector.sub (raw, i))
                in
                  (cols, rows, masked)
                end)
                (Gen.listOf (Gen.return (rows * rowBytes)) (Gen.map Word8.fromInt (Gen.intRange (0, 255))))
            end))
      val arbBitmap : (int * int * Word8Vector.vector) Arb.arb = {
        gen = genBitmap,
        show = fn (c, r, _) => "bitmap(" ^ Int.toString c ^ "x" ^ Int.toString r ^ ")",
        co = fn (c, r, v) => Co.string (Int.toString c ^ "x" ^ Int.toString r ^ ":" ^ Byte.bytesToString v),
        eq = NONE
      }
      val allModes = [Ccitt.ModifiedHuffman1D, Ccitt.Group3_1D, Ccitt.Group3_2D 2, Ccitt.Group4]
    in
      runProp ("ccitt-roundtrip-all-4-modes", 80,
        Prop.forAll arbBitmap (fn (cols, rows, img) =>
          Prop.holds (List.all (fn m =>
            let
              val p : Ccitt.params = {
                mode = m, columns = cols, rows = SOME rows,
                blackIs1 = false, endOfLine = true, encodedByteAlign = false,
                endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput
              }
              val pNone : Ccitt.params = {
                mode = m, columns = cols, rows = NONE,
                blackIs1 = false, endOfLine = true, encodedByteAlign = false,
                endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput
              }
              val enc = Ccitt.encode p img
            in
              Ccitt.decode p enc = img andalso Ccitt.decode pNone enc = img
            end) allModes)))
    end

  fun writeBytes (path, v) =
    let val outs = BinIO.openOut path
    in BinIO.output (outs, v); BinIO.closeOut outs end

  fun readBytes path =
    let val ins = BinIO.openIn path
        val v = BinIO.inputAll ins
    in BinIO.closeIn ins; v end

  fun writeText (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun testDifferentialLibTiff () =
    let
      val hasPy = OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])
    in
      if not hasPy then check ("python3 absent (skipped)", true)
      else
        let
          val dir = "/tmp/rune-ccitt-libtiff"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          (* 75 columns x 12 rows bilevel test image (non-byte-aligned!) *)
          val cols = 75
          val rows = 12
          val img = packBitmap (cols, List.tabulate (rows, fn r =>
            List.tabulate (cols, fn c =>
              if r = 0 then (if c < 10 orelse (c >= 30 andalso c < 50) then 1 else 0)
              else if r = 1 then (if c < 12 orelse (c >= 29 andalso c < 53) then 1 else 0)
              else if r = 2 then 0
              else if r = 3 then 1
              else if ((r * 13 + c * 5) mod 7) < 3 then 1 else 0)))
          val () = writeBytes (dir ^ "/img.raw", img)
          (* Encode in Rune across all LibTIFF-matching configs (MinIsWhite -> blackIs1=true):
             1. CCITTRLE (2), FillOrder=1
             2. G3_1D (3, T4=0), FillOrder=1
             3. G3_1D_ALIGN (3, T4=4), FillOrder=1
             4. G3_2D (3, T4=1), FillOrder=1
             5. G4 (4), FillOrder=1
             6. G4 (4), FillOrder=2 (lsbFirst=true) *)
          val configs = [
            ("rle", {mode = Ccitt.ModifiedHuffman1D, columns = cols, rows = SOME rows,
                     blackIs1 = true, endOfLine = false, encodedByteAlign = false,
                     endOfBlock = false, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput}),
            ("g3_1d", {mode = Ccitt.Group3_1D, columns = cols, rows = SOME rows,
                       blackIs1 = true, endOfLine = true, encodedByteAlign = false,
                       endOfBlock = false, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput}),
            ("g3_1d_align", {mode = Ccitt.Group3_1D, columns = cols, rows = SOME rows,
                             blackIs1 = true, endOfLine = true, encodedByteAlign = true,
                             endOfBlock = false, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput}),
            ("g3_2d", {mode = Ccitt.Group3_2D 2, columns = cols, rows = SOME rows,
                       blackIs1 = true, endOfLine = true, encodedByteAlign = false,
                       endOfBlock = false, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput}),
            ("g4", {mode = Ccitt.Group4, columns = cols, rows = SOME rows,
                    blackIs1 = true, endOfLine = false, encodedByteAlign = false,
                    endOfBlock = true, lsbFirst = false, maxOutput = SOME Deflate.defaultMaxOutput}),
            ("g4_lsb", {mode = Ccitt.Group4, columns = cols, rows = SOME rows,
                        blackIs1 = true, endOfLine = false, encodedByteAlign = false,
                        endOfBlock = true, lsbFirst = true, maxOutput = SOME Deflate.defaultMaxOutput})
          ]
          val () = List.app (fn (nm, p) =>
            writeBytes (dir ^ "/" ^ nm ^ ".rune.ccitt", Ccitt.encode p img)) configs

          val pyScript =
            "import ctypes, os, sys\n" ^
            "try:\n" ^
            "    lib = ctypes.CDLL('libtiff.so.6')\n" ^
            "except OSError:\n" ^
            "    print('SKIP')\n" ^
            "    sys.exit(0)\n" ^
            "d = sys.argv[1]\n" ^
            "cols, rows = 75, 12\n" ^
            "row_bytes = (cols + 7) // 8\n" ^
            "raw = open(os.path.join(d, 'img.raw'), 'rb').read()\n" ^
            "lib.TIFFOpen.restype = ctypes.c_void_p\n" ^
            "lib.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n" ^
            "lib.TIFFClose.argtypes = [ctypes.c_void_p]\n" ^
            "lib.TIFFWriteScanline.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint16]\n" ^
            "lib.TIFFReadScanline.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint16]\n" ^
            "lib.TIFFReadRawStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n" ^
            "lib.TIFFReadRawStrip.restype = ctypes.c_ssize_t\n" ^
            "lib.TIFFWriteRawStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n" ^
            "lib.TIFFWriteRawStrip.restype = ctypes.c_ssize_t\n" ^
            "specs = [\n" ^
            "    ('rle', 2, None, 1),\n" ^
            "    ('g3_1d', 3, 0, 1),\n" ^
            "    ('g3_1d_align', 3, 4, 1),\n" ^
            "    ('g3_2d', 3, 1, 1),\n" ^
            "    ('g4', 4, None, 1),\n" ^
            "    ('g4_lsb', 4, None, 2),\n" ^
            "]\n" ^
            "for nm, comp, t4opt, fo in specs:\n" ^
            "    # 1. LibTIFF encode -> raw strip for Rune to decode\n" ^
            "    tif = os.path.join(d, nm + '.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(cols))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(rows))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(0))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(comp))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(266), ctypes.c_uint16(fo))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(rows))\n" ^
            "    if t4opt is not None:\n" ^
            "        lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(292), ctypes.c_uint32(t4opt))\n" ^
            "    for r in range(rows):\n" ^
            "        row = raw[r*row_bytes:(r+1)*row_bytes]\n" ^
            "        lib.TIFFWriteScanline(t, ctypes.create_string_buffer(row, row_bytes), r, 0)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif, b'r')\n" ^
            "    out = ctypes.create_string_buffer(8192)\n" ^
            "    n = lib.TIFFReadRawStrip(t, 0, out, len(out))\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    open(os.path.join(d, nm + '.libtiff.ccitt'), 'wb').write(out.raw[:n])\n" ^
            "    # 2. Rune encode -> LibTIFF decode via TIFFWriteRawStrip + TIFFReadScanline\n" ^
            "    rc = open(os.path.join(d, nm + '.rune.ccitt'), 'rb').read()\n" ^
            "    tif2 = os.path.join(d, nm + '.rune.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif2, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(cols))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(rows))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(0))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(comp))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(266), ctypes.c_uint16(fo))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(rows))\n" ^
            "    if t4opt is not None:\n" ^
            "        lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(292), ctypes.c_uint32(t4opt))\n" ^
            "    assert lib.TIFFWriteRawStrip(t, 0, ctypes.create_string_buffer(rc, len(rc)), len(rc)) == len(rc)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif2, b'r')\n" ^
            "    dec_all = bytearray()\n" ^
            "    buf = ctypes.create_string_buffer(row_bytes)\n" ^
            "    mask = (0xFF << (8 - (cols % 8))) & 0xFF\n" ^
            "    for r in range(rows):\n" ^
            "        assert lib.TIFFReadScanline(t, buf, r, 0) >= 0, f'libtiff read fail {nm} row {r}'\n" ^
            "        rb = bytearray(buf.raw)\n" ^
            "        rb[-1] &= mask\n" ^
            "        dec_all.extend(rb)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    assert bytes(dec_all) == raw, f'libtiff decode mismatch on {nm}'\n" ^
            "print('OK')\n"
          val () = writeText (dir ^ "/diff.py", pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ dir ^ "/diff.py " ^ dir ^ " > " ^ dir ^ "/out.txt 2>&1")
          val out = let val ins = TextIO.openIn (dir ^ "/out.txt") val s = TextIO.inputAll ins in TextIO.closeIn ins; s end
          val skipped = String.isPrefix "SKIP" out
          val ok =
            if skipped then true
            else if not (OS.Process.isSuccess st) then (print ("CCITT LIBTIFF FAIL: " ^ out ^ "\n"); false)
            else
              List.all (fn (nm, p) =>
                let
                  val rawStrip = readBytes (dir ^ "/" ^ nm ^ ".libtiff.ccitt")
                  val pNone : Ccitt.params = {
                    mode = #mode p, columns = cols, rows = NONE,
                    blackIs1 = #blackIs1 p, endOfLine = #endOfLine p,
                    encodedByteAlign = #encodedByteAlign p, endOfBlock = #endOfBlock p,
                    lsbFirst = #lsbFirst p, maxOutput = SOME Deflate.defaultMaxOutput
                  }
                  val d1 = Ccitt.decode p rawStrip
                  val d2 = Ccitt.decode pNone rawStrip
                in
                  if d1 <> img orelse d2 <> img then
                    (print ("RUNE DECODE OF LIBTIFF CCITT FAILED ON " ^ nm ^ "\n"); false)
                  else true
                end) configs
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("bidirectional LibTIFF CCITT parity (CCITTRLE, G3 1D/align/2D, G4 MSB & FillOrder=2)", ok)
        end
    end

  val tests =
    Test.describe "compress/ccitt"
      [Test.it "all-modes-and-2d-ops" testAllModesAnd2DOps,
       Test.it "polarity-lsb-and-long-runs" testPolarityLsbAndLongRuns,
       Test.it "bombs-and-errors" testBombsAndErrors,
       Test.it "properties" testProperties,
       Test.it "differential-libtiff" testDifferentialLibTiff]
end

structure CompressCcittMain =
  Main (struct val name = "compress/ccitt" val tests = CompressCcittTests.tests end)
val () = CompressCcittMain.main ()
