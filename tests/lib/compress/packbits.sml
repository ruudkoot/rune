(* libraries: test/unit test/property random *)
(* PackBits: TIFF 6.0 PackBits and PDF RunLengthDecode reference vectors,
   0x80 NOP vs EOD divergence, QuickCheck round-trip laws, OUTPUT-LIMIT bombs,
   malformed input checks, and LibTIFF PackBits differential tests. *)
structure CompressPackBitsTests =
struct
  val check = Expect.that

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Deflate.CompressError {code, ...} => code = expectedCode | _ => false, f)

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1))))
    end

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261208, tests = testsN, maxSize = 64,
        maxDiscards = 100, maxShrinks = 40, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun testReferenceAndBoundaries () =
    let
      (* Classic Apple TN1023 / TIFF 6.0 PackBits vector *)
      val tn1023Enc = fromHex "feaa0280002afdaa0380002a22f7aa"
      val tn1023Dec = fromHex "aaaaaa80002aaaaaaaaa80002a22aaaaaaaaaaaaaaaaaaaa"
      val empty = Word8Vector.fromList []
      val one = Byte.stringToBytes "X"
      val twoSame = Byte.stringToBytes "AA"
      val twoDiff = Byte.stringToBytes "AB"
      val threeSame = Byte.stringToBytes "AAA"
      val lit128 = Word8Vector.tabulate (128, fn i => Word8.fromInt i)
      val lit129 = Word8Vector.tabulate (129, fn i => Word8.fromInt i)
      val run128 = Word8Vector.tabulate (128, fn _ => 0wx5A)
      val run129 = Word8Vector.tabulate (129, fn _ => 0wx5A)
      val run260 = Word8Vector.tabulate (260, fn _ => 0wx80)
      val pdfEmpty = PackBits.compressPdfRunLength empty
      val tiffEmpty = PackBits.compress empty
      val samples = [
        ("empty", empty), ("one", one), ("twoSame", twoSame), ("twoDiff", twoDiff),
        ("threeSame", threeSame), ("lit128", lit128), ("lit129", lit129),
        ("run128", run128), ("run129", run129), ("run260-0x80", run260)
      ]
    in
      check ("TN1023 vector decode", PackBits.decompress tn1023Enc = tn1023Dec);
      check ("TN1023 vector decode PDF mode", PackBits.decompressPdfRunLength tn1023Enc = tn1023Dec);
      check ("TIFF empty compress is 0 bytes", Word8Vector.length tiffEmpty = 0);
      check ("PDF empty compress is [0x80]", pdfEmpty = Word8Vector.fromList [0wx80]);
      check ("run128 compresses to 2 bytes", Word8Vector.length (PackBits.compress run128) = 2);
      check ("run129 compresses to 4 bytes", Word8Vector.length (PackBits.compress run129) = 4);
      List.app (fn (nm, v) =>
        let
          val ct = PackBits.compress v
          val cp = PackBits.compressPdfRunLength v
          val cpLen = Word8Vector.length cp
        in
          check (nm ^ " TIFF round-trip", PackBits.decompress ct = v);
          check (nm ^ " PDF round-trip", PackBits.decompressPdfRunLength cp = v);
          check (nm ^ " PDF ends with 0x80", cpLen > 0 andalso Word8Vector.sub (cp, cpLen - 1) = 0wx80);
          check (nm ^ " TIFF decodes PDF stream", PackBits.decompress cp = v);
          check (nm ^ " PDF decodes TIFF stream", PackBits.decompressPdfRunLength ct = v)
        end) samples
    end

  fun testByte128Divergence () =
    let
      (* 0xFE 0x41 -> "AAA", then 0x80, then 0x01 0x42 0x43 -> "BC" *)
      val stream = Word8Vector.fromList [0wxFE, 0wx41, 0wx80, 0wx01, 0wx42, 0wx43]
      (* Multiple 0x80 NOPs at start, middle, end *)
      val multiNop = Word8Vector.fromList [0wx80, 0wx80, 0wx00, 0wx58, 0wx80, 0wxFF, 0wx59, 0wx80]
      (* Trailing truncated garbage AFTER 0x80 must be ignored in PDF mode, rejected in TIFF mode *)
      val trailingTrunc = Word8Vector.fromList [0wx00, 0wx41, 0wx80, 0wxFE]
    in
      check ("TIFF mode treats 0x80 as NOP",
        Byte.bytesToString (PackBits.decompress stream) = "AAABC");
      check ("PDF mode stops at 0x80 EOD",
        Byte.bytesToString (PackBits.decompressPdfRunLength stream) = "AAA");
      check ("TIFF mode skips multiple 0x80 NOPs",
        Byte.bytesToString (PackBits.decompress multiNop) = "XYY");
      check ("PDF mode stops at leading 0x80",
        Byte.bytesToString (PackBits.decompressPdfRunLength multiNop) = "");
      check ("PDF mode ignores garbage after 0x80",
        Byte.bytesToString (PackBits.decompressPdfRunLength trailingTrunc) = "A");
      expectCode ("TIFF mode sees truncated run after 0x80", "TRUNCATED",
        fn () => PackBits.decompress trailingTrunc)
    end

  fun testBombsAndErrors () =
    let
      (* 1000 repeat-128 pairs -> 2000 input bytes expanding to 128000 output bytes *)
      val bomb =
        Word8Vector.tabulate (2000, fn i => if i mod 2 = 0 then 0wx81 else 0wx41)
      val lit10 = Word8Vector.fromList [0wx09, 0w0, 0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8, 0w9]
      val eodOnly = Word8Vector.fromList [0wx80]
    in
      expectCode ("repeat bomb capped at 1000", "OUTPUT-LIMIT",
        fn () => PackBits.decompressWith {eodOn128 = false, maxOutput = SOME 1000} bomb);
      expectCode ("repeat bomb capped at 127 rejects first 128-run", "OUTPUT-LIMIT",
        fn () => PackBits.decompressWith {eodOn128 = false, maxOutput = SOME 127} bomb);
      check ("repeat bomb succeeds at exact cap 128000",
        Word8Vector.length (PackBits.decompressWith {eodOn128 = false, maxOutput = SOME 128000} bomb) = 128000);
      expectCode ("literal run exceeds maxOutput", "OUTPUT-LIMIT",
        fn () => PackBits.decompressWith {eodOn128 = false, maxOutput = SOME 5} lit10);
      check ("SOME 0 allows empty stream",
        PackBits.decompressWith {eodOn128 = true, maxOutput = SOME 0} eodOnly = Word8Vector.fromList []);
      expectCode ("SOME 0 rejects non-empty", "OUTPUT-LIMIT",
        fn () => PackBits.decompressWith {eodOn128 = false, maxOutput = SOME 0} (Word8Vector.fromList [0wx00, 0wx41]));
      expectCode ("negative maxOutput", "INVALID-LIMIT",
        fn () => PackBits.decompressWith {eodOn128 = false, maxOutput = SOME ~1} eodOnly);
      expectCode ("truncated literal run", "TRUNCATED",
        fn () => PackBits.decompress (Word8Vector.fromList [0wx05, 0wx41, 0wx42]));
      expectCode ("truncated repeat run", "TRUNCATED",
        fn () => PackBits.decompress (Word8Vector.fromList [0wxFE]));
      (* Streaming 1-byte inflateInto + live inflaterStats inside emit + error latching *)
      let
        val sample = Word8Vector.concat [
          Word8Vector.tabulate (300, fn _ => 0wx41),
          Word8Vector.tabulate (256, Word8.fromInt),
          Word8Vector.tabulate (500, fn _ => 0wx5A)
        ]
        val enc = PackBits.compress sample
        val inf = PackBits.newInflater PackBits.defaultDecodeOptions
        val seenOut = ref (IntInf.fromInt 0)
        val syncOk = ref true
        val chunks = ref ([] : Word8Vector.vector list)
        val () = Word8Vector.appi (fn (i, _) =>
          let
            val _ = PackBits.inflateInto (inf, Word8VectorSlice.slice (enc, i, SOME 1), fn sl =>
              let
                val () = chunks := Word8VectorSlice.vector sl :: !chunks
                val () = seenOut := IntInf.+ (!seenOut, IntInf.fromInt (Word8VectorSlice.length sl))
                val st = PackBits.inflaterStats inf
              in
                if #totalOut st <> !seenOut then syncOk := false else ()
              end)
          in () end) enc
        val () = PackBits.finishInflate inf
        val latchInf = PackBits.newInflater {eodOn128 = false, maxOutput = SOME (IntInf.fromInt 100)}
        val l1 = (ignore (PackBits.inflateChunk (latchInf, Word8VectorSlice.full bomb)); false)
          handle Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false
        val l2 = (ignore (PackBits.inflateChunk (latchInf, Word8VectorSlice.full (Word8Vector.fromList [0wx00, 0wx41]))); false)
          handle Deflate.CompressError _ => true | _ => false
        val l3 = (PackBits.finishInflate latchInf; false)
          handle Deflate.CompressError _ => true | _ => false
      in
        check ("streaming 1B PackBits round-trip", Word8Vector.concat (List.rev (!chunks)) = sample);
        check ("PackBits inflaterStats live inside emit", !syncOk andalso !seenOut = IntInf.fromInt (Word8Vector.length sample));
        check ("streaming PackBits error latching", l1 andalso l2 andalso l3)
      end
    end

  fun testProperties () =
    let
      val genBytes : Word8Vector.vector Gen.gen =
        Gen.oneOf [
          Gen.map Word8Vector.fromList
            (Gen.listOf (Gen.intRange (0, 300)) (Gen.map Word8.fromInt (Gen.intRange (0, 255)))),
          Gen.bind (Gen.intRange (1, 5)) (fn alpha =>
            Gen.map Word8Vector.fromList
              (Gen.listOf (Gen.intRange (0, 400))
                (Gen.map (fn b => if b = 0 then 0wx80 else Word8.fromInt (64 + b)) (Gen.intRange (0, alpha - 1))))),
          Gen.bind (Gen.listOf (Gen.intRange (1, 8)) (Gen.map Word8.fromInt (Gen.intRange (0, 255)))) (fn chunk =>
            Gen.map (fn reps =>
              Word8Vector.concat (List.tabulate (reps, fn _ => Word8Vector.fromList chunk)))
              (Gen.intRange (0, 30)))
        ]
      val arbBytes : Word8Vector.vector Arb.arb = {
        gen = genBytes,
        show = fn v => "bytes(len=" ^ Int.toString (Word8Vector.length v) ^ ")",
        co = fn v => Co.string (Byte.bytesToString v),
        eq = NONE
      }
    in
      runProp ("packbits-roundtrip-tiff-and-pdf", 120,
        Prop.forAll arbBytes (fn v =>
          let
            val ct = PackBits.compress v
            val cp = PackBits.compressPdfRunLength v
          in
            Prop.holds (
              PackBits.decompress ct = v andalso
              PackBits.decompressPdfRunLength cp = v andalso
              PackBits.decompress cp = v
            )
          end))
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
          val dir = "/tmp/rune-packbits-libtiff"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          val raw1 = Word8Vector.tabulate (256, Word8.fromInt)
          val raw2 = Word8Vector.concat [
            Word8Vector.tabulate (130, fn _ => 0wx80),
            Byte.stringToBytes "Hello PackBits!",
            Word8Vector.tabulate (200, fn _ => 0wxFF)
          ]
          val raw3 = Word8Vector.tabulate (1024, fn i => Word8.fromInt ((i * 73 + 19) mod 256))
          val cases = [("ramp256", raw1), ("mixed", raw2), ("prng1k", raw3)]
          val () = List.app (fn (nm, raw) =>
            (writeBytes (dir ^ "/" ^ nm ^ ".raw", raw);
             writeBytes (dir ^ "/" ^ nm ^ ".rune.pb", PackBits.compress raw))) cases
          val pyScript =
            "import ctypes, os, sys\n" ^
            "try:\n" ^
            "    lib = ctypes.CDLL('libtiff.so.6')\n" ^
            "except OSError:\n" ^
            "    print('SKIP')\n" ^
            "    sys.exit(0)\n" ^
            "d = sys.argv[1]\n" ^
            "lib.TIFFOpen.restype = ctypes.c_void_p\n" ^
            "lib.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n" ^
            "lib.TIFFClose.argtypes = [ctypes.c_void_p]\n" ^
            "lib.TIFFWriteScanline.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint16]\n" ^
            "lib.TIFFReadScanline.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint16]\n" ^
            "lib.TIFFReadRawStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n" ^
            "lib.TIFFReadRawStrip.restype = ctypes.c_ssize_t\n" ^
            "lib.TIFFWriteRawStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n" ^
            "lib.TIFFWriteRawStrip.restype = ctypes.c_ssize_t\n" ^
            "for nm in ['ramp256', 'mixed', 'prng1k']:\n" ^
            "    raw = open(os.path.join(d, nm + '.raw'), 'rb').read()\n" ^
            "    tif = os.path.join(d, nm + '.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(len(raw)))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(8))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(32773))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFWriteScanline(t, ctypes.create_string_buffer(raw, len(raw)), 0, 0)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif, b'r')\n" ^
            "    out = ctypes.create_string_buffer(len(raw) * 2 + 64)\n" ^
            "    n = lib.TIFFReadRawStrip(t, 0, out, len(out))\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    open(os.path.join(d, nm + '.libtiff.pb'), 'wb').write(out.raw[:n])\n" ^
            "    # Also feed Rune PackBits bytes into LibTIFF via TIFFWriteRawStrip and read back!\n" ^
            "    rpb = open(os.path.join(d, nm + '.rune.pb'), 'rb').read()\n" ^
            "    tif2 = os.path.join(d, nm + '.rune.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif2, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(len(raw)))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(8))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(32773))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(1))\n" ^
            "    assert lib.TIFFWriteRawStrip(t, 0, ctypes.create_string_buffer(rpb, len(rpb)), len(rpb)) == len(rpb)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif2, b'r')\n" ^
            "    dec = ctypes.create_string_buffer(len(raw))\n" ^
            "    assert lib.TIFFReadScanline(t, dec, 0, 0) >= 0\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    assert dec.raw == raw, f'libtiff decode of rune packbits failed on {nm}'\n" ^
            "print('OK')\n"
          val () = writeText (dir ^ "/diff.py", pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ dir ^ "/diff.py " ^ dir ^ " > " ^ dir ^ "/out.txt 2>&1")
          val out = let val ins = TextIO.openIn (dir ^ "/out.txt") val s = TextIO.inputAll ins in TextIO.closeIn ins; s end
          val skipped = String.isPrefix "SKIP" out
          val ok =
            if skipped then true
            else if not (OS.Process.isSuccess st) then (print ("PACKBITS LIBTIFF FAIL: " ^ out ^ "\n"); false)
            else
              List.all (fn (nm, raw) =>
                PackBits.decompress (readBytes (dir ^ "/" ^ nm ^ ".libtiff.pb")) = raw) cases
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("bidirectional LibTIFF PackBits parity", ok)
        end
    end

  val tests =
    Test.describe "compress/packbits"
      [Test.it "reference-and-boundaries" testReferenceAndBoundaries,
       Test.it "byte-128-divergence" testByte128Divergence,
       Test.it "bombs-and-errors" testBombsAndErrors,
       Test.it "properties" testProperties,
       Test.it "differential-libtiff" testDifferentialLibTiff]
end

structure CompressPackBitsMain =
  Main (struct val name = "compress/packbits" val tests = CompressPackBitsTests.tests end)
val () = CompressPackBitsMain.main ()
