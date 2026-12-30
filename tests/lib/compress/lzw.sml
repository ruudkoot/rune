(* libraries: test/unit test/property random *)
(* Lzw: MSB-first 9..12-bit variable-width LZW unit tests, exact earlyChange
   width transitions at 511/512, 1023/1024, 2047/2048, table resets at
   4095/4096, KwKwK, missing trailing EOI, multiple Clears, OUTPUT-LIMIT bombs,
   QuickCheck round-trip laws, and bidirectional LibTIFF LZW parity. *)
structure CompressLzwTests =
struct
  val check = Expect.that

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Deflate.CompressError {code, ...} => code = expectedCode | _ => false, f)

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261209, tests = testsN, maxSize = 64,
        maxDiscards = 100, maxShrinks = 40, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* MSB-first bit packer for hand-crafting targeted LZW code streams *)
  fun packMsb items =
    let
      val bytes = ref ([] : Word8.word list)
      val buf = ref (0w0 : Word32.word)
      val cnt = ref 0
      fun flush () =
        if !cnt >= 8 then
          let
            val shift = !cnt - 8
            val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (!buf, Word.fromInt shift), 0wxFF)))
          in
            bytes := b :: !bytes;
            cnt := shift;
            buf := (if shift = 0 then 0w0
                    else Word32.andb (!buf, Word32.- (Word32.<< (0w1, Word.fromInt shift), 0w1)));
            flush ()
          end
        else ()
      fun put (v, w) =
        (buf := Word32.orb (Word32.<< (!buf, Word.fromInt w), Word32.fromInt v);
         cnt := !cnt + w;
         flush ())
      val () = List.app put items
      val () =
        if !cnt > 0 then
          let val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.<< (!buf, Word.fromInt (8 - !cnt)), 0wxFF)))
          in bytes := b :: !bytes end
        else ()
    in
      Word8Vector.fromList (List.rev (!bytes))
    end

  fun prngBytes (len, seed) =
    let
      val arr = Word8Array.array (len, 0w0)
      fun go (i, s) =
        if i >= len then ()
        else
          let
            val s' = (s * 1103515245 + 12345) mod 2147483648
          in
            Word8Array.update (arr, i, Word8.fromInt ((s' div 65536) mod 256));
            go (i + 1, s')
          end
      val () = go (0, seed)
    in
      Word8Array.vector arr
    end

  fun testBasicAndSpecialCases () =
    let
      val empty = Byte.stringToBytes ""
      val one = Byte.stringToBytes "A"
      val classic = Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT"
      val kwkwk = Byte.stringToBytes "ABABABABABABABABABAB"
      val runA = Word8Vector.tabulate (500, fn _ => 0wx41)
      (* Hand-crafted KwKwK stream:
         CLEAR(256), 'A'(65), 258(KwKwK -> "AA", inserts 258="AA"),
         259(KwKwK -> "AAA", inserts 259="AAA"), EOI(257) => "AAAAAA" *)
      val manualKwKwK = packMsb [(256, 9), (65, 9), (258, 9), (259, 9), (257, 9)]
      (* Hand-crafted multiple Clear codes *)
      val multiClear = packMsb [(256, 9), (65, 9), (66, 9), (256, 9), (256, 9), (67, 9), (257, 9)]
      (* Hand-crafted stream with NO trailing EOI *)
      val noEoi = packMsb [(256, 9), (72, 9), (105, 9), (33, 9)]
      (* Hand-crafted stream with NO leading Clear *)
      val noLeadClear = packMsb [(79, 9), (75, 9), (257, 9)]
      (* Empty raw stream (0 bytes) *)
      val rawEmpty = Word8Vector.fromList []
    in
      List.app (fn ec =>
        let
          val opts = {earlyChange = ec, maxOutput = SOME Deflate.defaultMaxOutput}
          val tag = if ec then "ec=true" else "ec=false"
        in
          check ("empty " ^ tag, Lzw.decompress opts (Lzw.compress {earlyChange = ec} empty) = empty);
          check ("one " ^ tag, Lzw.decompress opts (Lzw.compress {earlyChange = ec} one) = one);
          check ("classic " ^ tag, Lzw.decompress opts (Lzw.compress {earlyChange = ec} classic) = classic);
          check ("kwkwk " ^ tag, Lzw.decompress opts (Lzw.compress {earlyChange = ec} kwkwk) = kwkwk);
          check ("runA " ^ tag, Lzw.decompress opts (Lzw.compress {earlyChange = ec} runA) = runA)
        end) [true, false];
      check ("manual KwKwK -> AAAAAA",
        Byte.bytesToString (Lzw.decompress Lzw.defaultOptions manualKwKwK) = "AAAAAA");
      check ("multiple Clear codes -> ABC",
        Byte.bytesToString (Lzw.decompress Lzw.defaultOptions multiClear) = "ABC");
      check ("stream ending cleanly without EOI -> Hi!",
        Byte.bytesToString (Lzw.decompress Lzw.defaultOptions noEoi) = "Hi!");
      check ("stream without leading Clear -> OK",
        Byte.bytesToString (Lzw.decompress Lzw.defaultOptions noLeadClear) = "OK");
      check ("0-byte LZW stream -> empty",
        Lzw.decompress Lzw.defaultOptions rawEmpty = empty)
    end

  (* Generate an incompressible sequence where every adjacent pair of bytes is
     distinct so we hit exact code counts 250..260 (511/512), 760..775 (1023/1024),
     1785..1800 (2047/2048), and 3830..3850 (4095/4096 table resets)! *)
  fun uniquePairStream n =
    let
      (* De Bruijn-like walk over pairs (a, b) using primes avoids repeats *)
      val arr = Word8Array.array (n, 0w0)
      fun fill (i, a, b) =
        if i >= n then ()
        else
          (Word8Array.update (arr, i, Word8.fromInt a);
           if i + 1 < n then Word8Array.update (arr, i + 1, Word8.fromInt b) else ();
           let
             val b' = (b + 1) mod 256
             val a' = if b' = 0 then (a + 1) mod 256 else a
           in
             fill (i + 2, a', b')
           end)
      val () = fill (0, 0, 1)
    in
      Word8Array.vector arr
    end

  fun testWidthTransitionsAndTableResets () =
    let
      (* Test exact lengths around every width transition & Clear boundary:
         9->10 around 253..260, 10->11 around 764..772, 11->12 around 1788..1796,
         table clear around 3835..3845, plus multi-reset 25000 bytes! *)
      val lengths = [
        252, 253, 254, 255, 256, 257, 258,
        764, 765, 766, 767, 768, 769, 770,
        1788, 1789, 1790, 1791, 1792, 1793, 1794,
        3836, 3837, 3838, 3839, 3840, 3841, 3842,
        10000, 25000
      ]
      val allOk = ref true
      val () =
        List.app (fn len =>
          let
            val raw = prngBytes (len, 1000 + len)
            val uniq = uniquePairStream len
          in
            List.app (fn ec =>
              let
                val opts = {earlyChange = ec, maxOutput = SOME Deflate.defaultMaxOutput}
                val c1 = Lzw.compress {earlyChange = ec} raw
                val c2 = Lzw.compress {earlyChange = ec} uniq
              in
                if Lzw.decompress opts c1 <> raw orelse Lzw.decompress opts c2 <> uniq then
                  allOk := false
                else ()
              end) [true, false]
          end) lengths
      (* Also verify earlyChange=true and earlyChange=false produce different bitstreams > 512 codes *)
      val big = prngBytes (1200, 4242)
      val cTrue = Lzw.compress {earlyChange = true} big
      val cFalse = Lzw.compress {earlyChange = false} big
    in
      check ("all width transitions (511/512, 1023/1024, 2047/2048) & table clears (4095/4096) round-trip", !allOk);
      check ("earlyChange=true vs false differ past 511 codes", cTrue <> cFalse);
      check ("earlyChange=true decodes cTrue", Lzw.decompress {earlyChange = true, maxOutput = SOME 4096} cTrue = big);
      check ("earlyChange=false decodes cFalse", Lzw.decompress {earlyChange = false, maxOutput = SOME 4096} cFalse = big)
    end

  fun testBombsAndErrors () =
    let
      val zeros256k = Word8Vector.tabulate (262144, fn _ => 0w0)
      val bombTrue = Lzw.compress {earlyChange = true} zeros256k
      val bombFalse = Lzw.compress {earlyChange = false} zeros256k
      (* Invalid code 258 immediately after Clear (prev = -1, KwKwK invalid!) *)
      val badFirst258 = packMsb [(256, 9), (258, 9), (257, 9)]
      (* Out-of-range code 300 > nextCode *)
      val badCode300 = packMsb [(256, 9), (65, 9), (300, 9), (257, 9)]
      val emptyComp = Lzw.compress {earlyChange = true} (Byte.stringToBytes "")
    in
      check ("256 KiB zero bomb compresses tightly (< 2 KiB)", Word8Vector.length bombTrue < 2048);
      expectCode ("bomb earlyChange=true capped at 1024", "OUTPUT-LIMIT",
        fn () => Lzw.decompress {earlyChange = true, maxOutput = SOME 1024} bombTrue);
      expectCode ("bomb earlyChange=false capped at 1024", "OUTPUT-LIMIT",
        fn () => Lzw.decompress {earlyChange = false, maxOutput = SOME 1024} bombFalse);
      expectCode ("bomb capped at 0 rejects non-empty", "OUTPUT-LIMIT",
        fn () => Lzw.decompress {earlyChange = true, maxOutput = SOME 0} bombTrue);
      check ("SOME 0 allows empty LZW payload",
        Lzw.decompress {earlyChange = true, maxOutput = SOME 0} emptyComp = Byte.stringToBytes "");
      expectCode ("negative maxOutput", "INVALID-LIMIT",
        fn () => Lzw.decompress {earlyChange = true, maxOutput = SOME ~1} emptyComp);
      expectCode ("code 258 immediately after Clear raises LZW-CODE", "LZW-CODE",
        fn () => Lzw.decompress Lzw.defaultOptions badFirst258);
      expectCode ("code > nextCode raises LZW-CODE", "LZW-CODE",
        fn () => Lzw.decompress Lzw.defaultOptions badCode300)
    end

  fun testProperties () =
    let
      val genBytes : Word8Vector.vector Gen.gen =
        Gen.oneOf [
          Gen.map Word8Vector.fromList
            (Gen.listOf (Gen.intRange (0, 600)) (Gen.map Word8.fromInt (Gen.intRange (0, 255)))),
          Gen.bind (Gen.intRange (1, 6)) (fn alpha =>
            Gen.map Word8Vector.fromList
              (Gen.listOf (Gen.intRange (0, 800))
                (Gen.map (fn b => Word8.fromInt (65 + b)) (Gen.intRange (0, alpha - 1))))),
          Gen.map (fn seed => prngBytes (1500, seed)) (Gen.intRange (1, 100000))
        ]
      val arbBytes : Word8Vector.vector Arb.arb = {
        gen = genBytes,
        show = fn v => "bytes(len=" ^ Int.toString (Word8Vector.length v) ^ ")",
        co = fn v => Co.string (Byte.bytesToString v),
        eq = NONE
      }
    in
      runProp ("lzw-roundtrip-both-earlyChange", 120,
        Prop.forAll arbBytes (fn v =>
          Prop.holds (
            Lzw.decompress {earlyChange = true, maxOutput = SOME 8192}
              (Lzw.compress {earlyChange = true} v) = v andalso
            Lzw.decompress {earlyChange = false, maxOutput = SOME 8192}
              (Lzw.compress {earlyChange = false} v) = v
          )))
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
          val dir = "/tmp/rune-lzw-libtiff"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          val cases = [
            ("one", Byte.stringToBytes "Z"),
            ("short", Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT"),
            ("b511", prngBytes (254, 11)),
            ("b512", prngBytes (256, 12)),
            ("b1024", prngBytes (1200, 13)),
            ("b2048", prngBytes (3000, 14)),
            ("multiReset", prngBytes (20000, 15)),
            ("zeros10k", Word8Vector.tabulate (10000, fn _ => 0w0))
          ]
          val () = List.app (fn (nm, raw) =>
            (writeBytes (dir ^ "/" ^ nm ^ ".raw", raw);
             writeBytes (dir ^ "/" ^ nm ^ ".rune.lzw", Lzw.compress {earlyChange = true} raw))) cases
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
            "names = ['one', 'short', 'b511', 'b512', 'b1024', 'b2048', 'multiReset', 'zeros10k']\n" ^
            "for nm in names:\n" ^
            "    raw = open(os.path.join(d, nm + '.raw'), 'rb').read()\n" ^
            "    # 1. LibTIFF encode -> raw strip for Rune to decode\n" ^
            "    tif = os.path.join(d, nm + '.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(len(raw)))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(8))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(5))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(317), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFWriteScanline(t, ctypes.create_string_buffer(raw, len(raw)), 0, 0)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif, b'r')\n" ^
            "    out = ctypes.create_string_buffer(len(raw) * 2 + 1024)\n" ^
            "    n = lib.TIFFReadRawStrip(t, 0, out, len(out))\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    open(os.path.join(d, nm + '.libtiff.lzw'), 'wb').write(out.raw[:n])\n" ^
            "    # 2. Rune encode -> LibTIFF decode via TIFFWriteRawStrip + TIFFReadScanline\n" ^
            "    rlzw = open(os.path.join(d, nm + '.rune.lzw'), 'rb').read()\n" ^
            "    tif2 = os.path.join(d, nm + '.rune.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif2, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(len(raw)))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(8))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(5))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(317), ctypes.c_uint16(1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(1))\n" ^
            "    assert lib.TIFFWriteRawStrip(t, 0, ctypes.create_string_buffer(rlzw, len(rlzw)), len(rlzw)) == len(rlzw)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif2, b'r')\n" ^
            "    dec = ctypes.create_string_buffer(len(raw))\n" ^
            "    assert lib.TIFFReadScanline(t, dec, 0, 0) >= 0\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    assert dec.raw == raw, f'libtiff failed decoding rune lzw on {nm}'\n" ^
            "print('OK')\n"
          val () = writeText (dir ^ "/diff.py", pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ dir ^ "/diff.py " ^ dir ^ " > " ^ dir ^ "/out.txt 2>&1")
          val out = let val ins = TextIO.openIn (dir ^ "/out.txt") val s = TextIO.inputAll ins in TextIO.closeIn ins; s end
          val skipped = String.isPrefix "SKIP" out
          val ok =
            if skipped then true
            else if not (OS.Process.isSuccess st) then (print ("LZW LIBTIFF FAIL: " ^ out ^ "\n"); false)
            else
              List.all (fn (nm, raw) =>
                Lzw.decompress Lzw.defaultOptions (readBytes (dir ^ "/" ^ nm ^ ".libtiff.lzw")) = raw) cases
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("bidirectional LibTIFF LZW parity (8 payloads incl. width transitions & multi-resets)", ok)
        end
    end

  fun testStreamingLzw () =
    let
      val payload = Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT_TOBEORNOTTOBEORTOBEORNOT_STREAMING!"
      val def = Lzw.newDeflater {earlyChange = true}
      val n = Word8Vector.length payload
      val chunks = ref ([] : Word8Vector.vector list)
      fun feedDef i =
        if i >= n then ()
        else
          let val take = Int.min (7, n - i)
              val out = Lzw.deflateChunk (def, Word8VectorSlice.slice (payload, i, SOME take))
          in if Word8Vector.length out > 0 then chunks := out :: !chunks else (); feedDef (i + take) end
      val () = feedDef 0
      val tail = Lzw.finishDeflate def
      val enc = Word8Vector.concat (List.rev (tail :: !chunks))
      val dStats = Lzw.inflaterStats
      val decWhole = Lzw.decompressWith {earlyChange = true, maxOutput = SOME (IntInf.fromInt 1024)} enc

      val inf = Lzw.newInflater {earlyChange = true, maxOutput = SOME (IntInf.fromInt 1024)}
      val outBuf = ref ([] : Word8Vector.vector list)
      val m = Word8Vector.length enc
      fun feedInf i =
        if i >= m then ()
        else
          let val _ = Lzw.inflateInto (inf, Word8VectorSlice.slice (enc, i, SOME 1),
                                       fn sl => outBuf := Word8VectorSlice.vector sl :: !outBuf)
          in feedInf (i + 1) end
      val () = feedInf 0
      val () = Lzw.finishInflate inf
      val stIn = dStats inf
      val stOut = Lzw.deflaterStats def
      (* Streaming error latching after LZW-CODE and OUTPUT-LIMIT *)
      val badStream = packMsb [(256, 9), (300, 9), (257, 9)]
      val errInf = Lzw.newInflater Lzw.defaultDecodeOptions
      val e1 = (ignore (Lzw.inflateChunk (errInf, Word8VectorSlice.full badStream)); false)
        handle Deflate.CompressError {code = "LZW-CODE", ...} => true | _ => false
      val e2 = (ignore (Lzw.inflateChunk (errInf, Word8VectorSlice.full enc)); false)
        handle Deflate.CompressError _ => true | _ => false
      val e3 = (Lzw.finishInflate errInf; false)
        handle Deflate.CompressError _ => true | _ => false
      val limInf = Lzw.newInflater {earlyChange = true, maxOutput = SOME (IntInf.fromInt 5)}
      val o1 = (ignore (Lzw.inflateChunk (limInf, Word8VectorSlice.full enc)); false)
        handle Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false
      val o2 = (ignore (Lzw.inflateChunk (limInf, Word8VectorSlice.full (packMsb [(257, 9)]))); false)
        handle Deflate.CompressError _ => true | _ => false
      val o3 = (Lzw.finishInflate limInf; false)
        handle Deflate.CompressError _ => true | _ => false
    in
      check ("Lzw streaming deflate+inflateInto (1B chunks) round-trip",
        Word8Vector.concat (List.rev (!outBuf)) = payload);
      check ("Lzw.decompressWith matches", decWhole = payload);
      check ("Lzw.inflaterStats counts match",
        #finished stIn andalso #totalOut stIn = IntInf.fromInt n andalso #totalIn stIn = IntInf.fromInt m);
      check ("Lzw.deflaterStats counts match",
        #finished stOut andalso #totalIn stOut = IntInf.fromInt n andalso #totalOut stOut = IntInf.fromInt m);
      check ("Lzw streaming error latching (LZW-CODE)", e1 andalso e2 andalso e3);
      check ("Lzw streaming error latching (OUTPUT-LIMIT)", o1 andalso o2 andalso o3)
    end

  val tests =
    Test.describe "compress/lzw"
      [Test.it "basic-and-special-cases" testBasicAndSpecialCases,
       Test.it "width-transitions-and-table-resets" testWidthTransitionsAndTableResets,
       Test.it "bombs-and-errors" testBombsAndErrors,
       Test.it "properties" testProperties,
       Test.it "differential-libtiff" testDifferentialLibTiff,
       Test.it "streaming-lzw-inflate-into-and-stats" testStreamingLzw]
end

structure CompressLzwMain =
  Main (struct val name = "compress/lzw" val tests = CompressLzwTests.tests end)
val () = CompressLzwMain.main ()
