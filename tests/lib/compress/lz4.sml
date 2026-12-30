(* libraries: test/unit binary *)
(* Unit tests for Lz4 (LZ4 Frame Format v1.6.4 + raw block + XXH32 + linked blocks + bomb caps). *)
structure CompressLz4Tests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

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
          (* Reference vectors from official python-lz4 / liblz4 (contentSize + block/content checksum) *)
          val refPayload = Byte.stringToBytes (String.concat (List.tabulate (10, fn _ => "Hello LZ4 Frame Format v1.6.4! ")))
          val refIndep = fromHex "04224d187c4036010000000000006f2b000000ff1048656c6c6f204c5a34204672616d6520466f726d61742076312e362e3421201f00ff0050362e3421203d8864d000000000c411031c"
          val refLinked = fromHex "04224d186c403601000000000000f32b000000ff1048656c6c6f204c5a34204672616d6520466f726d61742076312e362e3421201f00ff0050362e34212000000000c411031c"
        in
          check ("isLz4 frame", Lz4.isLz4 f1);
          check ("isLz4 skip", Lz4.isLz4 skip);
          check ("ref indep one-shot", Lz4.decompress refIndep = refPayload);
          check ("ref linked one-shot", Lz4.decompress refLinked = refPayload);
          check ("ref indep 1B streaming", inflateByStep 1 Lz4.defaultDecodeOptions refIndep = refPayload);
          check ("ref linked 1B streaming", inflateByStep 1 Lz4.defaultDecodeOptions refLinked = refPayload);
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
          (* 11-byte frame headers claiming a 4 MiB uncompressed / compressed block (no 4 MiB pre-alloc!) *)
          val uncompBomb4M = fromHex "04224d1860707300004080"
          val compTrunc4M = fromHex "04224d1860707300004000"
          (* Crafted raw blocks with huge 0xFF literal/match length extension runs (must not overflow int) *)
          val ffRunLitBlock = Word8Vector.tabulate (1024, fn i => if i = 0 then 0wxF0 else 0wxFF)
          val ffRunMatBlock = Word8Vector.tabulate (1024, fn i =>
            if i = 0 then 0wx1F
            else if i = 1 then 0wx41
            else if i = 2 then 0wx01
            else if i = 3 then 0wx00
            else 0wxFF)
          fun mustFailCode (tag, expectedCode, f) =
            let
              val ok =
                (ignore (f ()); false)
                handle Deflate.CompressError {code, ...} => code = expectedCode
                     | _ => false
            in
              check (tag, ok)
            end
          fun mustFail tag f =
            let val ok = (ignore (f ()); false) handle Deflate.CompressError _ => true
            in check (tag, ok) end
          val latchInf = Lz4.newInflater Lz4.defaultDecodeOptions
          val l1 = (ignore (Lz4.inflateChunk (latchInf, Word8VectorSlice.full (Byte.stringToBytes "BAD!MAGIC!DATA"))); false)
            handle Deflate.CompressError {code = "LZ4-MAGIC", ...} => true | _ => false
          val l2 = (ignore (Lz4.inflateChunk (latchInf, Word8VectorSlice.full (Byte.stringToBytes "MORE_DATA_012345"))); false)
            handle Deflate.CompressError _ => true | _ => false
          val l3 = (Lz4.finishInflate latchInf; false)
            handle Deflate.CompressError _ => true | _ => false
        in
          mustFail "badHdr" (fn () => Lz4.decompress badHdr);
          mustFail "badContentCrc" (fn () => Lz4.decompress badContentCrc);
          mustFail "trunc" (fn () => Lz4.decompress trunc);
          mustFailCode ("maxBlockSize", "LZ4-BLOCK-LIMIT", fn () =>
            Lz4.decompressWith {maxOutput = SOME (IntInf.fromInt 65536), maxBlockSize = SOME 65536, verifyChecksums = true} frame);
          mustFailCode ("output bomb", "OUTPUT-LIMIT", fn () =>
            Lz4.decompressWith {maxOutput = SOME (IntInf.fromInt 256), maxBlockSize = SOME 4194304, verifyChecksums = true} frame);
          mustFailCode ("4 MiB uncompressed block rejected before alloc", "OUTPUT-LIMIT", fn () =>
            Lz4.decompressWith {maxOutput = SOME (IntInf.fromInt 1024), maxBlockSize = SOME 4194304, verifyChecksums = true} uncompBomb4M);
          mustFailCode ("4 MiB truncated compressed block rejected without 4 MiB alloc", "TRUNCATED", fn () =>
            Lz4.decompressWith Lz4.defaultDecodeOptions compTrunc4M);
          mustFailCode ("0xFF literal extension run rejected as TRUNCATED without overflow", "TRUNCATED", fn () =>
            Lz4.decompressBlock {data = ffRunLitBlock, maxOutput = SOME 4096});
          mustFailCode ("0xFF match extension run rejected as OUTPUT-LIMIT without overflow", "OUTPUT-LIMIT", fn () =>
            Lz4.decompressBlock {data = ffRunMatBlock, maxOutput = SOME 4096});
          check ("streaming LZ4 error latching", l1 andalso l2 andalso l3)
        end)
    ]
end

structure CompressLz4Main = Main (struct val name = "compress/lz4" val tests = CompressLz4Tests.tests end)
val () = CompressLz4Main.main ()
