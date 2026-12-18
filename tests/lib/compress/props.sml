(* libraries: test/unit test/property random checksum *)
(* QuickCheck property laws across all four compression levels (Deflate, Zlib,
   Gzip, Crc32, Adler32) plus live differential checks against Python zlib/gzip
   and /bin/gzip when available. *)
structure CompressPropsTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261207, tests = testsN, maxSize = 64,
        maxDiscards = 100, maxShrinks = 40, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Generator producing realistic mixes: arbitrary bytes, RLE runs,
     small-alphabet repetitive text, and repeated chunks. *)
  val genBytes : Word8Vector.vector Gen.gen =
    Gen.oneOf [
      (* Arbitrary bytes of length 0..200 *)
      Gen.map Word8Vector.fromList
        (Gen.listOf (Gen.intRange (0, 200)) (Gen.map Word8.fromInt (Gen.intRange (0, 255)))),
      (* Repetitive small-alphabet text (triggers LZ77 + dynamic Huffman) *)
      Gen.bind (Gen.intRange (1, 8)) (fn alpha =>
        Gen.map Word8Vector.fromList
          (Gen.listOf (Gen.intRange (0, 500))
            (Gen.map (fn b => Word8.fromInt (65 + b)) (Gen.intRange (0, alpha - 1))))),
      (* Repeated chunk (exercises overlapping copies and distances) *)
      Gen.bind (Gen.listOf (Gen.intRange (1, 16)) (Gen.map Word8.fromInt (Gen.intRange (0, 255)))) (fn chunk =>
        Gen.map (fn reps =>
          Word8Vector.concat (List.tabulate (reps, fn _ => Word8Vector.fromList chunk)))
          (Gen.intRange (1, 40)))
    ]

  fun showBytes v =
    "bytes(len=" ^ Int.toString (Word8Vector.length v) ^ ")"

  fun coBytes v = Co.string (Byte.bytesToString v)

  val arbBytes : Word8Vector.vector Arb.arb = {
    gen = genBytes,
    show = showBytes,
    co = coBytes,
    eq = NONE
  }

  val allLevels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]

  fun lawDeflateRoundTrip () =
    runProp ("deflate-roundtrip-all-levels", 120,
      Prop.forAll arbBytes (fn v =>
        Prop.holds (List.all (fn lvl =>
          Deflate.decompress (Deflate.compress lvl v) = v) allLevels)))

  fun lawZlibRoundTrip () =
    runProp ("zlib-roundtrip-all-levels", 120,
      Prop.forAll arbBytes (fn v =>
        Prop.holds (List.all (fn (lvl, fl) =>
          let
            val z = Zlib.compress lvl v
            val okHdr = Zlib.inspectHeader z = SOME {windowBits = 15, flevel = fl, hasDict = false}
          in
            okHdr andalso Zlib.decompress z = v
          end)
          [(Deflate.Store, 0), (Deflate.Fast, 1), (Deflate.Default, 2), (Deflate.Best, 3)])))

  fun lawGzipRoundTripAndDeterminism () =
    runProp ("gzip-roundtrip-and-determinism", 120,
      Prop.forAll arbBytes (fn v =>
        Prop.holds (List.all (fn lvl =>
          let
            val g1 = Gzip.compress lvl v
            val g2 = Gzip.compress lvl v
          in
            g1 = g2 andalso Gzip.isGzip g1 andalso Gzip.decompress g1 = v
          end) allLevels)))

  fun lawGzipMultiMemberAndChecksums () =
    let
      val arbPair : (Word8Vector.vector * Word8Vector.vector) Arb.arb = {
        gen = Gen.pair (genBytes, genBytes),
        show = fn (a, b) => "(" ^ showBytes a ^ ", " ^ showBytes b ^ ")",
        co = fn (a, b) => Co.string (Byte.bytesToString a ^ "|" ^ Byte.bytesToString b),
        eq = NONE
      }
    in
      runProp ("gzip-multimember-and-checksum-split", 80,
        Prop.forAll arbPair (fn (a, b) =>
          let
            val ab = Word8Vector.concat [a, b]
            val gm = Word8Vector.concat [Gzip.compress Deflate.Fast a, Gzip.compress Deflate.Best b]
            val crcOk = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, a), b)) = Crc32.compute ab
            val adlerOk = Adler32.update (Adler32.update (Adler32.init, a), b) = Adler32.compute ab
          in
            Prop.holds (Gzip.decompress gm = ab andalso crcOk andalso adlerOk)
          end))
    end

  (* ---- Live differential checks against python3 (zlib/gzip) and /bin/gzip ---- *)

  fun writeBytes (path, v) =
    let val outs = BinIO.openOut path
    in BinIO.output (outs, v); BinIO.closeOut outs end

  fun readBytes path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins
    in
      BinIO.closeIn ins;
      v
    end

  fun writeText (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun readText path =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun makeDiffCorpus () =
    let
      fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))
      val svg =
        Byte.stringToBytes (repeatStr (220,
          "<svg viewBox=\"0 0 100 100\"><circle cx=\"50\" cy=\"50\" r=\"40\" fill=\"#2a9d8f\"/></svg>\n"))
      val prng =
        let
          fun gen (0, _, acc) = Word8Vector.fromList (List.rev acc)
            | gen (k, s, acc) =
                let val s' = (s * 1664525 + 1013904223) mod 4294967296
                in gen (k - 1, s', Word8.fromInt ((s' div 65536) mod 256) :: acc) end
        in
          gen (5000, 987654321, [])
        end
      val fibSkewed =
        let
          fun fibs (0, _, _, acc) = List.rev acc
            | fibs (k, a, b, acc) = fibs (k - 1, b, a + b, a :: acc)
          fun build (_, [], acc) = Word8Vector.concat (List.rev acc)
            | build (sym, w :: ws, acc) =
                build (sym + 1, ws, Word8Vector.tabulate (w, fn _ => Word8.fromInt (sym + 40)) :: acc)
          val raw = build (0, fibs (19, 1, 1, []), [])
          val n = Word8Vector.length raw
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (raw, i))
          fun shuffle (i, s) =
            if i <= 1 then ()
            else
              let
                val s' = (s * 1103515245 + 12345) mod 2147483648
                val j = s' mod i
                val tmp = Word8Array.sub (arr, i - 1)
              in
                Word8Array.update (arr, i - 1, Word8Array.sub (arr, j));
                Word8Array.update (arr, j, tmp);
                shuffle (i - 1, s')
              end
          val () = shuffle (n, 777)
        in
          Word8Array.vector arr
        end
      val big70k =
        Byte.stringToBytes (String.concat (List.tabulate (1800, fn i =>
          "row=" ^ Int.toString i ^ ",val=" ^ Int.toString ((i * 37) mod 997) ^ ",tag=alpha-beta\n")))
    in
      [("empty", Byte.stringToBytes ""),
       ("one", Byte.stringToBytes "A"),
       ("short", Byte.stringToBytes "The quick brown fox jumps over the lazy dog."),
       ("rle", Byte.stringToBytes (repeatStr (6000, "z"))),
       ("all256", Word8Vector.tabulate (256, Word8.fromInt)),
       ("svg18k", svg),
       ("prng5k", prng),
       ("fibSkewed", fibSkewed),
       ("big70k", big70k)]
    end

  fun testDifferentialPythonZlibGzip () =
    let
      val hasPy = OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])
    in
      if not hasPy then
        check ("python3 absent (skipped)", true)
      else
        let
          val dir = "/tmp/rune-compress-diff-py"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          val corpus = makeDiffCorpus ()
          val levelNames = [
            ("store", Deflate.Store),
            ("fast", Deflate.Fast),
            ("default", Deflate.Default),
            ("best", Deflate.Best)
          ]
          (* Write raw inputs, Rune-compressed Deflate/Zlib/Gzip, and Rune checksums *)
          val manifestLines = ref ([] : string list)
          val () =
            List.app (fn (nm, raw) =>
              let
                val rawPath = dir ^ "/" ^ nm ^ ".raw"
                val () = writeBytes (rawPath, raw)
                val crcHex = Word32.toString (Crc32.compute raw)
                val adlHex = Word32.toString (Adler32.compute raw)
                val () = manifestLines := (nm ^ " " ^ crcHex ^ " " ^ adlHex) :: !manifestLines
              in
                List.app (fn (lnm, lvl) =>
                  (writeBytes (dir ^ "/" ^ nm ^ "." ^ lnm ^ ".deflate", Deflate.compress lvl raw);
                   writeBytes (dir ^ "/" ^ nm ^ "." ^ lnm ^ ".zlib", Zlib.compress lvl raw);
                   writeBytes (dir ^ "/" ^ nm ^ "." ^ lnm ^ ".gzip", Gzip.compress lvl raw)))
                  levelNames
              end) corpus
          val () = writeText (dir ^ "/manifest.txt", String.concatWith "\n" (List.rev (!manifestLines)) ^ "\n")

          (* Python script:
             1. Verify Rune CRC-32 & Adler-32 match Python zlib.crc32 / zlib.adler32.
             2. Decompress all Rune deflate/zlib/gzip outputs across all 4 levels and verify byte equality.
             3. Produce Python deflate/zlib/gzip outputs (levels 0, 1, 6, 9) + multi-member gzip for Rune to decode. *)
          val pyScript =
            "import os, sys, zlib, gzip\n" ^
            "d = sys.argv[1]\n" ^
            "levels = ['store', 'fast', 'default', 'best']\n" ^
            "py_levels = [0, 1, 6, 9]\n" ^
            "checked = 0\n" ^
            "with open(os.path.join(d, 'manifest.txt')) as f:\n" ^
            "    rows = [line.strip().split() for line in f if line.strip()]\n" ^
            "for nm, crc_hex, adl_hex in rows:\n" ^
            "    raw = open(os.path.join(d, nm + '.raw'), 'rb').read()\n" ^
            "    assert (zlib.crc32(raw) & 0xffffffff) == int(crc_hex, 16), f'crc {nm}'\n" ^
            "    assert (zlib.adler32(raw) & 0xffffffff) == int(adl_hex, 16), f'adler {nm}'\n" ^
            "    for lnm in levels:\n" ^
            "        df = open(os.path.join(d, f'{nm}.{lnm}.deflate'), 'rb').read()\n" ^
            "        assert zlib.decompress(df, -15) == raw, f'deflate {nm}.{lnm}'\n" ^
            "        zl = open(os.path.join(d, f'{nm}.{lnm}.zlib'), 'rb').read()\n" ^
            "        assert zlib.decompress(zl) == raw, f'zlib {nm}.{lnm}'\n" ^
            "        gz = open(os.path.join(d, f'{nm}.{lnm}.gzip'), 'rb').read()\n" ^
            "        assert gzip.decompress(gz) == raw, f'gzip {nm}.{lnm}'\n" ^
            "        checked += 3\n" ^
            "    for pl in py_levels:\n" ^
            "        co = zlib.compressobj(pl, zlib.DEFLATED, -15)\n" ^
            "        open(os.path.join(d, f'{nm}.py{pl}.deflate'), 'wb').write(co.compress(raw) + co.flush())\n" ^
            "        open(os.path.join(d, f'{nm}.py{pl}.zlib'), 'wb').write(zlib.compress(raw, pl))\n" ^
            "        open(os.path.join(d, f'{nm}.py{pl}.gzip'), 'wb').write(gzip.compress(raw, pl, mtime=0))\n" ^
            "mm = gzip.compress(b'member-one-', 6, mtime=0) + gzip.compress(b'member-two!', 9, mtime=0)\n" ^
            "open(os.path.join(d, 'multi.py.gzip'), 'wb').write(mm)\n" ^
            "print(f'OK {checked}')\n"
          val pyPath = dir ^ "/diff.py"
          val outPath = dir ^ "/diff.out"
          val () = writeText (pyPath, pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir ^ " > " ^ outPath ^ " 2>&1")
          val pyOk = OS.Process.isSuccess st
          val () =
            if not pyOk then
              print ("PYTHON DIFF FAIL: " ^ readText outPath ^ "\n")
            else ()
          (* Now decode every Python-produced deflate/zlib/gzip stream in Rune *)
          val runeOk = ref true
          val () =
            if pyOk then
              (List.app (fn (nm, raw) =>
                 List.app (fn pl =>
                   let
                     val pls = Int.toString pl
                     val dOk = Deflate.decompress (readBytes (dir ^ "/" ^ nm ^ ".py" ^ pls ^ ".deflate")) = raw
                     val zOk = Zlib.decompress (readBytes (dir ^ "/" ^ nm ^ ".py" ^ pls ^ ".zlib")) = raw
                     val gOk = Gzip.decompress (readBytes (dir ^ "/" ^ nm ^ ".py" ^ pls ^ ".gzip")) = raw
                   in
                     if not (dOk andalso zOk andalso gOk) then
                       (runeOk := false;
                        print ("RUNE DECODE DIFF FAIL on " ^ nm ^ " py" ^ pls ^ "\n"))
                     else ()
                   end) [0, 1, 6, 9]) corpus;
               if Byte.bytesToString (Gzip.decompress (readBytes (dir ^ "/multi.py.gzip"))) <> "member-one-member-two!" then
                 runeOk := false
               else ())
            else runeOk := false
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("Python zlib/gzip decoded all Rune outputs (9 payloads x 4 levels x 3 formats) and matched checksums", pyOk);
          check ("Rune decoded all Python zlib/gzip outputs (9 payloads x 4 levels x 3 formats + multi-member)", !runeOk)
        end
    end

  fun testDifferentialBinGzip () =
    let
      val gzipBin =
        if OS.FileSys.access ("/bin/gzip", [OS.FileSys.A_EXEC]) then SOME "/bin/gzip"
        else if OS.FileSys.access ("/usr/bin/gzip", [OS.FileSys.A_EXEC]) then SOME "/usr/bin/gzip"
        else NONE
    in
      case gzipBin of
        NONE => check ("/bin/gzip absent (skipped)", true)
      | SOME gz =>
          let
            val dir = "/tmp/rune-compress-diff-gzip"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            val corpus = makeDiffCorpus ()
            val levels = [
              ("store", Deflate.Store),
              ("fast", Deflate.Fast),
              ("default", Deflate.Default),
              ("best", Deflate.Best)
            ]
            val allOk = ref true
            val () =
              List.app (fn (nm, raw) =>
                let
                  val rawPath = dir ^ "/" ^ nm ^ ".raw"
                  val () = writeBytes (rawPath, raw)
                in
                  (* Rune -> /bin/gzip -dc *)
                  List.app (fn (lnm, lvl) =>
                    let
                      val gzPath = dir ^ "/" ^ nm ^ "." ^ lnm ^ ".gz"
                      val outPath = dir ^ "/" ^ nm ^ "." ^ lnm ^ ".out"
                      val () = writeBytes (gzPath, Gzip.compress lvl raw)
                      val st = OS.Process.system (gz ^ " -dc " ^ gzPath ^ " > " ^ outPath ^ " 2>/dev/null")
                    in
                      if not (OS.Process.isSuccess st) orelse readBytes outPath <> raw then
                        (allOk := false;
                         print ("BIN GZIP DECODE FAIL on " ^ nm ^ "." ^ lnm ^ "\n"))
                      else ()
                    end) levels;
                  (* /bin/gzip -c -1/-6/-9 -> Rune Gzip.decompress *)
                  List.app (fn flag =>
                    let
                      val gzPath = dir ^ "/" ^ nm ^ ".bin" ^ flag ^ ".gz"
                      val st = OS.Process.system (gz ^ " -c -" ^ flag ^ " " ^ rawPath ^ " > " ^ gzPath ^ " 2>/dev/null")
                    in
                      if not (OS.Process.isSuccess st) orelse Gzip.decompress (readBytes gzPath) <> raw then
                        (allOk := false;
                         print ("RUNE DECODE OF BIN GZIP FAIL on " ^ nm ^ " -" ^ flag ^ "\n"))
                      else ()
                    end) ["1", "6", "9"]
                end) corpus
            (* Also test Rune custom header -> /bin/gzip -dc *)
            val customHdr : Gzip.header = {
              mtime = 0w1700000000, os = 0w3,
              filename = SOME "diagram.svg",
              comment = SOME "diff test comment",
              extra = SOME (Word8Vector.fromList [0w82, 0w78, 0w2, 0w0, 0w1, 0w2])
            }
            val sample = Byte.stringToBytes "<svg><rect width=\"100\" height=\"50\"/></svg>"
            val customGz = dir ^ "/custom.gz"
            val customOut = dir ^ "/custom.out"
            val () = writeBytes (customGz, Gzip.compressWithHeader (Deflate.Best, customHdr) sample)
            val stCustom = OS.Process.system (gz ^ " -dc " ^ customGz ^ " > " ^ customOut ^ " 2>/dev/null")
            val customOk = OS.Process.isSuccess stCustom andalso readBytes customOut = sample
            (* Also test concatenated /bin/gzip multi-member -> Rune Gzip.decompress *)
            val mm1 = dir ^ "/mm1.raw"
            val mm2 = dir ^ "/mm2.raw"
            val mmGz = dir ^ "/mm.gz"
            val () = writeBytes (mm1, Byte.stringToBytes "first-member-")
            val () = writeBytes (mm2, Byte.stringToBytes "second-member")
            val stMm = OS.Process.system (
              "(" ^ gz ^ " -c " ^ mm1 ^ "; " ^ gz ^ " -c " ^ mm2 ^ ") > " ^ mmGz ^ " 2>/dev/null")
            val mmOk =
              OS.Process.isSuccess stMm andalso
              Byte.bytesToString (Gzip.decompress (readBytes mmGz)) = "first-member-second-member"
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("bidirectional /bin/gzip agreement across 9 payloads x 4 Rune levels & 3 gzip levels", !allOk);
            check ("/bin/gzip decodes Rune Gzip.compressWithHeader", customOk);
            check ("Rune decodes multi-member concatenated /bin/gzip stream", mmOk)
          end
    end

  val tests =
    Test.describe "compress/props"
      [Test.it "deflate-roundtrip-all-levels" lawDeflateRoundTrip,
       Test.it "zlib-roundtrip-all-levels" lawZlibRoundTrip,
       Test.it "gzip-roundtrip-and-determinism" lawGzipRoundTripAndDeterminism,
       Test.it "gzip-multimember-and-checksum-split" lawGzipMultiMemberAndChecksums,
       Test.it "differential-python-zlib-gzip" testDifferentialPythonZlibGzip,
       Test.it "differential-bin-gzip" testDifferentialBinGzip]
end

structure CompressPropsMain =
  Main (struct val name = "compress/props" val tests = CompressPropsTests.tests end)
val () = CompressPropsMain.main ()
