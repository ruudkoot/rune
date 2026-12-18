(* libraries: test/unit binary *)
(* Unit tests for Lz4 (LZ4 Frame Format v1.6.4 + raw block + XXH32 + linked blocks + bomb caps). *)
structure CompressLz4Tests =
struct
  val check = Expect.that

  fun inflateByStep (step : int) (opts : Lz4.decode_options) (lz4 : Word8Vector.vector) =
    let
      val inf = Lz4.newInflater opts
      val n = Word8Vector.length lz4
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= n then ()
        else
          let
            val take = Int.min (step, n - pos)
            val {out, consumed, ...} = Lz4.inflateChunk (inf, Word8VectorSlice.slice (lz4, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if consumed <> take then raise Fail "expected full slice consumption"
            else loop (pos + consumed)
          end
      val () = loop 0
      val () = Lz4.finishInflate inf
      val st = Lz4.inflaterStats inf
    in
      check ("inf finished", #finished st);
      check ("inf totalIn", #totalIn st = IntInf.fromInt n);
      Word8Vector.concat (List.rev (!acc))
    end

  val tests =
    Test.describe "compress/lz4" [
      Test.it "raw-block-roundtrip" (fn () =>
        let
          val samples = [
            Byte.stringToBytes "",
            Byte.stringToBytes "short",
            Byte.stringToBytes "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            Byte.stringToBytes (String.concat (List.tabulate (100, fn i =>
              "raw block item " ^ Int.toString i ^ " repeating pattern repeating pattern\n")))
          ]
        in
          List.app (fn s =>
            let
              val enc = Lz4.compressBlock s
              val dec = Lz4.decompressBlock {data = enc, maxOutput = SOME (Word8Vector.length s + 64)}
            in
              check ("raw block rt", dec = s)
            end) samples
        end),

      Test.it "frame-independent-linked-skippable-and-multiframe" (fn () =>
        let
          (* 140 KiB payload > 2 x 64 KiB blocks to exercise multi-block independent & linked 64 KiB history! *)
          val big = Byte.stringToBytes (String.concat (List.tabulate (2500, fn i =>
            "lz4-frame-record-" ^ Int.toString (i mod 50) ^ ": shared cross-block dictionary line!\n")))
          val optIndep = {blockMaxSize = Lz4.Block64K, blockIndependent = true, blockChecksum = true, contentChecksum = true}
          val optLinked = {blockMaxSize = Lz4.Block64K, blockIndependent = false, blockChecksum = true, contentChecksum = true}
          val optNoChk = {blockMaxSize = Lz4.Block256K, blockIndependent = true, blockChecksum = false, contentChecksum = false}

          val f1 = Lz4.compress optIndep big
          val f2 = Lz4.compress optLinked big
          val f3 = Lz4.compress optNoChk (Byte.stringToBytes "")
          val skip =
            let val b = ByteBuf.new 16
            in
              ByteBuf.pushU32LE (b, 0wx184D2A53);
              ByteBuf.pushU32LE (b, 0w4);
              ByteBuf.pushString (b, "SKIP");
              ByteBuf.toVector b
            end
          val multi = Word8Vector.concat [skip, f1, f3, f2]
          val expected = Word8Vector.concat [big, big]
        in
          check ("isLz4 frame", Lz4.isLz4 f1);
          check ("isLz4 skip", Lz4.isLz4 skip);
          check ("indep one-shot", Lz4.decompress f1 = big);
          check ("linked one-shot", Lz4.decompress f2 = big);
          check ("linked compresses better than indep", Word8Vector.length f2 <= Word8Vector.length f1);
          check ("empty frame", Lz4.decompress f3 = Byte.stringToBytes "");
          check ("multi+skip 7B chunks", inflateByStep 7 Lz4.defaultDecodeOptions multi = expected);
          check ("1B chunks", inflateByStep 1 Lz4.defaultDecodeOptions (Lz4.compress optIndep (Byte.stringToBytes "one byte chunk test one byte chunk test")) = Byte.stringToBytes "one byte chunk test one byte chunk test")
        end),

      Test.it "rejects-corrupt-checksum-block-limit-and-output-bomb" (fn () =>
        let
          val bombRaw = Word8Vector.tabulate (32768, fn _ => 0wx43)
          val frame = Lz4.compress {
            blockMaxSize = Lz4.Block4M,
            blockIndependent = true,
            blockChecksum = true,
            contentChecksum = true
          } bombRaw
          val n = Word8Vector.length frame
          val badHdr = Word8Vector.tabulate (n, fn i =>
            if i = 6 then Word8.xorb (Word8Vector.sub (frame, i), 0wxFF) else Word8Vector.sub (frame, i))
          val badContentCrc = Word8Vector.tabulate (n, fn i =>
            if i = n - 1 then Word8.xorb (Word8Vector.sub (frame, i), 0wxFF) else Word8Vector.sub (frame, i))
          val trunc = Word8VectorSlice.vector (Word8VectorSlice.slice (frame, 0, SOME (n - 2)))
          fun mustFail tag f =
            let val ok = (ignore (f ()); false) handle Deflate.CompressError _ => true
            in check (tag, ok) end
        in
          mustFail "badHdr" (fn () => Lz4.decompress badHdr);
          mustFail "badContentCrc" (fn () => Lz4.decompress badContentCrc);
          mustFail "trunc" (fn () => Lz4.decompress trunc);
          mustFail "maxBlockSize" (fn () =>
            Lz4.decompressWith {maxOutput = SOME (IntInf.fromInt 65536), maxBlockSize = SOME 65536, verifyChecksums = true} frame);
          mustFail "output bomb" (fn () =>
            Lz4.decompressWith {maxOutput = SOME (IntInf.fromInt 256), maxBlockSize = SOME 4194304, verifyChecksums = true} frame)
        end)
    ]
end

structure CompressLz4Main = Main (struct val name = "compress/lz4" val tests = CompressLz4Tests.tests end)
val () = CompressLz4Main.main ()
