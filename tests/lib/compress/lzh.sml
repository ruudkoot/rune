(* libraries: test/unit *)
(* Unit and security tests for lib/compress Lzh (-lh1-, -lh4-..-lh7-, -lhx-,
   -lzs-, -lz5-, -pm2-, -lk7-). *)
structure CompressLzhTests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

  fun mkRepeat (s : string, n : int) : Word8Vector.vector =
    Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun mkPrng (n : int, seed0 : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed0
      fun next () =
        let val x = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
        in st := x; Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (x, 0w24))) end
    in Word8Vector.tabulate (n, fn _ => next ()) end

  fun inflateByChunks (opts : Lzh.decode_options, comp : Word8Vector.vector, chunkSz : int) =
    let
      val inf = Lzh.newInflater opts
      val n = Word8Vector.length comp
      val acc = ref ([] : Word8Vector.vector list)
      fun loop off =
        if off >= n then ()
        else
          let
            val take = Int.min (chunkSz, n - off)
            val {out, consumed, finished} = Lzh.inflateChunk (inf, Word8VectorSlice.slice (comp, off, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then ()
            else if consumed = 0 then raise Fail "stalled Lzh.inflateChunk"
            else loop (off + consumed)
          end
      val () = loop 0
      val () = Lzh.finishInflate inf
    in Word8Vector.concat (List.rev (!acc)) end

  fun deflateByChunks (m : Lzh.method, plain : Word8Vector.vector, chunkSz : int) =
    let
      val def = Lzh.newDeflater m
      val n = Word8Vector.length plain
      val acc = ref ([] : Word8Vector.vector list)
      fun loop off =
        if off >= n then ()
        else
          let val take = Int.min (chunkSz, n - off)
              val out = Lzh.deflateChunk (def, Word8VectorSlice.slice (plain, off, SOME take))
          in if Word8Vector.length out > 0 then acc := out :: !acc else (); loop (off + take) end
      val () = loop 0
      val tail = Lzh.finishDeflate def
      val () = if Word8Vector.length tail > 0 then acc := tail :: !acc else ()
    in Word8Vector.concat (List.rev (!acc)) end

  fun expectErr (codeWant, f) =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = codeWant

  val encMethods = [Lzh.Lh1, Lzh.Lh4, Lzh.Lh5, Lzh.Lh6, Lzh.Lh7, Lzh.Lhx, Lzh.Lzs, Lzh.Lz5]

  fun testAllMethodsRoundTrip () =
    let
      val payloads = [
        Byte.stringToBytes "",
        Byte.stringToBytes "A",
        Byte.stringToBytes "                          leading spaces test!\nhello\nhello\n",
        mkRepeat ("a", 2048),
        mkRepeat ("LHarc/LHA/LArc-0123456789 ", 300),
        mkPrng (3500, 0wx517CC1B7)
      ]
      fun checkOne m p =
        let val nInf = IntInf.fromInt (Word8Vector.length p)
            val c = Lzh.compress m p
            val d = Lzh.decompress (m, nInf) c
        in check ("roundtrip", d = p) end
    in
      List.app (fn m => List.app (checkOne m) payloads) encMethods
    end

  fun testChunkInvarianceAndTreeReorder () =
    let
      (* > 36 KiB to exercise -lh1- adaptive tree reconstruction at 32 KiB + multi-block -lh5-/-lh7- *)
      val p = Word8Vector.concat [
        mkRepeat ("The quick brown fox jumps over the lazy dog.\n", 700),
        mkPrng (4000, 0wxCAFEBABE),
        mkRepeat ("0123456789abcdef", 200)
      ]
      val nInf = IntInf.fromInt (Word8Vector.length p)
      fun checkM m =
        let
          val c = Lzh.compress m p
          val opts = Lzh.defaultDecodeOptions (m, nInf)
          val d1 = inflateByChunks (opts, c, 1)
          val d7 = inflateByChunks (opts, c, 7)
          val cStream = deflateByChunks (m, p, 97)
          val dStream = Lzh.decompress (m, nInf) cStream
        in
          check ("1-byte inflate", d1 = p);
          check ("7-byte inflate", d7 = p);
          check ("97-byte deflate", dStream = p)
        end
    in
      List.app checkM [Lzh.Lh1, Lzh.Lh4, Lzh.Lh5, Lzh.Lh7, Lzh.Lzs, Lzh.Lz5]
    end

  fun testBombAndErrorGuards () =
    let
      val z64k = mkRepeat ("\000", 65536)
      val c5 = Lzh.compress Lzh.Lh5 z64k
      val c1 = Lzh.compress Lzh.Lh1 z64k
      val cLz5 = Lzh.compress Lzh.Lz5 z64k
      (* Crafted -pm2- with num_codes = 31 (> 29, GHSA-j2m3-h278-rrg9): bit0=0, 5b=31(11111), 3b=1 -> 0x7C 0x80 *)
      val badPm2 = Word8Vector.fromList [0wx7C, 0wx80, 0wx00, 0wx00]
      (* Oversubscribed -lh5- Huffman T-tree: blocksize=1, T count=3, lens=[1,1,1] (3*0.5 = 1.5 > 1.0) *)
      val badTree = Word8Vector.fromList [0wx00, 0wx01, 0wx19, 0wx24, 0wx00, 0wx00]
      (* Crafted -lk7- with P single sym 62 (eb = 30): must raise LZH-BAD-STREAM, NOT uncaught Subscript *)
      val badLk7Dist62 = fromHex "0001000010003e"
      (* Valid incomplete -lh5- P-table [14, 16, ..., 16] needing 34 overflow nodes (> old maxNodes=32) *)
      val validIncompleteP14 = fromHex "00010000041effdffefff7ffbffdffefff7ffbffdffefff7ffbffdffe0"
      (* -lh5- zero block size rejected *)
      val badLh5Bs0 = fromHex "00000000041000"
      (* -pm2- numCodes=0 with minLen=1 and all-zero lengths rejected *)
      val badPm2Num0 = fromHex "0080"
      val badPm2All0 = fromHex "0890"
      (* Finished InfPm2 must return consumed=0 *)
      val pm2Done = Lzh.newInflater (Lzh.defaultDecodeOptions (Lzh.Pm2, IntInf.fromInt 0))
      val pm2DoneRes = Lzh.inflateChunk (pm2Done, Word8VectorSlice.full (Byte.stringToBytes "EXTRA"))
    in
      check ("-lh5- output cap", expectErr ("OUTPUT-LIMIT", fn () =>
        Lzh.decompressWith {method = Lzh.Lh5, expectedSize = IntInf.fromInt 65536, maxOutput = SOME (IntInf.fromInt 512)} c5));
      check ("-lh1- output cap", expectErr ("OUTPUT-LIMIT", fn () =>
        Lzh.decompressWith {method = Lzh.Lh1, expectedSize = IntInf.fromInt 65536, maxOutput = SOME (IntInf.fromInt 512)} c1));
      check ("-lz5- output cap", expectErr ("OUTPUT-LIMIT", fn () =>
        Lzh.decompressWith {method = Lzh.Lz5, expectedSize = IntInf.fromInt 65536, maxOutput = SOME (IntInf.fromInt 512)} cLz5));
      check ("-pm2- GHSA-j2m3-h278-rrg9 num_codes>29 rejected", expectErr ("LZH-BAD-TABLE", fn () =>
        Lzh.decompress (Lzh.Pm2, IntInf.fromInt 16) badPm2));
      check ("-lh5- bad table rejected", expectErr ("LZH-BAD-TABLE", fn () =>
        Lzh.decompress (Lzh.Lh5, IntInf.fromInt 16) badTree));
      check ("encode -pm2- rejected", expectErr ("LZH-UNSUPPORTED", fn () =>
        Lzh.compress Lzh.Pm2 (Byte.stringToBytes "hi")));
      check ("-lk7- distance sym 62 rejected cleanly without Subscript",
        expectErr ("LZH-BAD-STREAM", fn () => Lzh.decompress (Lzh.Lk7, IntInf.fromInt 10) badLk7Dist62));
      check ("-lh5- valid incomplete P-table [14,16,...,16] decodes cleanly",
        Lzh.decompress (Lzh.Lh5, IntInf.fromInt 1) validIncompleteP14 = Byte.stringToBytes "A");
      check ("-lh5- zero blocksize rejected",
        expectErr ("LZH-BAD-TABLE", fn () => Lzh.decompress (Lzh.Lh5, IntInf.fromInt 1) badLh5Bs0));
      check ("-pm2- numCodes=0 rejected",
        expectErr ("LZH-BAD-TABLE", fn () => Lzh.decompress (Lzh.Pm2, IntInf.fromInt 4) badPm2Num0));
      check ("-pm2- all-zero lengths rejected",
        expectErr ("LZH-BAD-TABLE", fn () => Lzh.decompress (Lzh.Pm2, IntInf.fromInt 4) badPm2All0));
      check ("finished -pm2- inflater consumes 0 bytes",
        #consumed pm2DoneRes = 0 andalso #finished pm2DoneRes)
    end

  fun testClassicStaleRingWraparound () =
    let
      (* Adversarial wraparound payloads that previously triggered silent data corruption
         in -lh1- (4096B ring), -lzs- (2048B ring), and -lz5- (4096B ring) on dist=1/dist=2. *)
      fun mkWrap (ringSz : int) : Word8Vector.vector =
        Word8Vector.tabulate (ringSz + 64, fn i =>
          if i = 0 then 0wx58 (* 'X' *)
          else if i = 1 then 0wx59 (* 'Y' *)
          else if i = ringSz - 2 then 0wx42 (* 'B' *)
          else if i = ringSz - 1 then 0wx41 (* 'A' *)
          else if i = ringSz then 0wx41     (* 'A' *)
          else if i = ringSz + 1 then 0wx58 (* 'X' *)
          else if i = ringSz + 2 then 0wx59 (* 'Y' *)
          else if i = ringSz + 3 then 0wx41 (* 'A' *)
          else if i = ringSz + 4 then 0wx58 (* 'X' *)
          else if i = ringSz + 5 then 0wx58 (* 'X' *)
          else Word8.fromInt (33 + (i * 17) mod 90))
      val w4096 = mkWrap 4096
      val w2048 = mkWrap 2048
      fun rt (lbl, m, payload) =
        let
          val c = Lzh.compress m payload
          val d = Lzh.decompress (m, IntInf.fromInt (Word8Vector.length payload)) c
        in check (lbl ^ " stale-ring wraparound roundtrip", d = payload) end
    in
      rt ("-lh1- 4096", Lzh.Lh1, w4096);
      rt ("-lz5- 4096", Lzh.Lz5, w4096);
      rt ("-lzs- 2048", Lzh.Lzs, w2048);
      rt ("-lzs- 4096", Lzh.Lzs, w4096)
    end

  val tests =
    Test.describe "compress/lzh" [
      Test.it "all-methods-roundtrip" testAllMethodsRoundTrip,
      Test.it "chunk-invariance-and-lh1-tree-reorder" testChunkInvarianceAndTreeReorder,
      Test.it "bomb-and-error-guards" testBombAndErrorGuards,
      Test.it "classic-stale-ring-wraparound" testClassicStaleRingWraparound
    ]
end

structure CompressLzhMain =
  Main (struct val name = "compress/lzh" val tests = CompressLzhTests.tests end)
val () = CompressLzhMain.main ()
