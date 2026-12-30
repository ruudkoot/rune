(* libraries: test/unit binary checksum *)
(* Unit tests for streaming Gzip (single & multi-member, 1-byte chunk invariance, header flags, bomb cap). *)
structure CompressGzipStreamTests =
struct
  val check = Expect.that

  fun inflateByStep (step : int) (maxOut : IntInf.int option) (gz : Word8Vector.vector) : Word8Vector.vector =
    let
      val inf = Gzip.newInflater {maxOutput = maxOut}
      val n = Word8Vector.length gz
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= n then ()
        else
          let
            val take = Int.min (step, n - pos)
            val sl = Word8VectorSlice.slice (gz, pos, SOME take)
            val {out, consumed, ...} = Gzip.inflateChunk (inf, sl)
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if consumed <> take then raise Fail "expected full slice consumption"
            else loop (pos + consumed)
          end
      val () = loop 0
      val () = Gzip.finishInflate inf
      val st = Gzip.inflaterStats inf
    in
      check ("inf finished", #finished st);
      check ("inf totalIn", #totalIn st = IntInf.fromInt n);
      Word8Vector.concat (List.rev (!acc))
    end

  fun deflateByStep (step : int) (level : Deflate.level) (hdr : Gzip.header) (raw : Word8Vector.vector) =
    let
      val def = Gzip.newDeflaterWithHeader (level, hdr)
      val n = Word8Vector.length raw
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= n then ()
        else
          let
            val take = Int.min (step, n - pos)
            val c = Gzip.deflateChunk (def, Word8VectorSlice.slice (raw, pos, SOME take))
            val () = if Word8Vector.length c > 0 then acc := c :: !acc else ()
          in
            loop (pos + take)
          end
      val () = loop 0
      val tail = Gzip.finishDeflate def
      val out = Word8Vector.concat (List.rev (tail :: !acc))
      val st = Gzip.deflaterStats def
    in
      check ("def finished", #finished st);
      check ("def totalIn", #totalIn st = IntInf.fromInt n);
      check ("def totalOut", #totalOut st = IntInf.fromInt (Word8Vector.length out));
      out
    end

  fun makeFhcrcGzip (payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdr = ByteBuf.new 64
      val () = ByteBuf.pushByte (hdr, 0wx1F)
      val () = ByteBuf.pushByte (hdr, 0wx8B)
      val () = ByteBuf.pushByte (hdr, 0wx08)
      val () = ByteBuf.pushByte (hdr, Word8.fromInt (2 + 4 + 8 + 16))
      val () = ByteBuf.pushU32LE (hdr, 0wx12345678)
      val () = ByteBuf.pushByte (hdr, 0w0)
      val () = ByteBuf.pushByte (hdr, 0w3)
      val () = ByteBuf.pushU16LE (hdr, 4)
      val () = ByteBuf.pushString (hdr, "EX01")
      val () = ByteBuf.pushString (hdr, "hello.txt")
      val () = ByteBuf.pushByte (hdr, 0w0)
      val () = ByteBuf.pushString (hdr, "a comment")
      val () = ByteBuf.pushByte (hdr, 0w0)
      val hdrVec = ByteBuf.toVector hdr
      val hcrc = Word32.toInt (Word32.andb (Crc32.compute hdrVec, 0wxFFFF))
      val out = ByteBuf.new 128
    in
      ByteBuf.pushBytes (out, hdrVec);
      ByteBuf.pushU16LE (out, hcrc);
      ByteBuf.pushBytes (out, Deflate.compress Deflate.Default payload);
      ByteBuf.pushU32LE (out, Crc32.compute payload);
      ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
      ByteBuf.toVector out
    end

  val tests =
    Test.describe "compress/gzip_stream" [
      Test.it "chunk-invariance-and-empty" (fn () =>
        let
          val emptyGz = deflateByStep 7 Deflate.Default Gzip.defaultHeader (Byte.stringToBytes "")
          val () = check ("empty stream 1B", inflateByStep 1 NONE emptyGz = Byte.stringToBytes "")
          val () = check ("empty one-shot", Gzip.decompress emptyGz = Byte.stringToBytes "")

          val payload = Byte.stringToBytes (String.concat (List.tabulate (120, fn i =>
            "line " ^ Int.toString i ^ ": streaming gzip round-trip test payload!\n")))
          val hdr = {
            mtime = 0wx65000000,
            os = 0w3,
            filename = SOME "sample.tar",
            comment = SOME "streaming header",
            extra = SOME (Byte.stringToBytes "EXTRA")
          }
          val gz = deflateByStep 13 Deflate.Default hdr payload
        in
          check ("one-shot", Gzip.decompress gz = payload);
          check ("1-byte", inflateByStep 1 NONE gz = payload);
          check ("7-byte", inflateByStep 7 NONE gz = payload);
          check ("251-byte", inflateByStep 251 NONE gz = payload)
        end),

      Test.it "multi-member-and-fhcrc" (fn () =>
        let
          val p1 = Byte.stringToBytes "member one with FHCRC and all flags!"
          val p2 = Byte.stringToBytes ""
          val p3 = Byte.stringToBytes "member three after empty member!"
          val multi = Word8Vector.concat [
            makeFhcrcGzip p1,
            Gzip.compress Deflate.Store p2,
            Gzip.compress Deflate.Best p3
          ]
          val expected = Word8Vector.concat [p1, p2, p3]
        in
          check ("multi 1-byte", inflateByStep 1 NONE multi = expected);
          check ("multi 5-byte", inflateByStep 5 NONE multi = expected)
        end),

      Test.it "rejects-corrupt-and-bomb" (fn () =>
        let
          val raw = Byte.stringToBytes (String.concat (List.tabulate (400, fn _ => "AAAAAAAAAAAAAAAA")))
          val gz = Gzip.compress Deflate.Best raw
          val n = Word8Vector.length gz
          val badCrc = Word8Vector.tabulate (n, fn i =>
            if i = n - 8 then Word8.xorb (Word8Vector.sub (gz, i), 0wxFF) else Word8Vector.sub (gz, i))
          val badIsize = Word8Vector.tabulate (n, fn i =>
            if i = n - 1 then Word8.xorb (Word8Vector.sub (gz, i), 0wx01) else Word8Vector.sub (gz, i))
          val trunc = Word8VectorSlice.vector (Word8VectorSlice.slice (gz, 0, SOME (n - 3)))
          fun mustFail tag f =
            let val ok = (ignore (f ()); false) handle Deflate.CompressError _ => true
            in check (tag, ok) end
          fun checkLatch (tag, firstInput) =
            let
              val inf = Gzip.newInflater {maxOutput = SOME (IntInf.fromInt 128)}
              val f1 = (ignore (Gzip.inflateChunk (inf, Word8VectorSlice.full firstInput)); false)
                handle Deflate.CompressError _ => true
              val f2 = (ignore (Gzip.inflateChunk (inf, Word8VectorSlice.full (Byte.stringToBytes "0123456789ABCDEF"))); false)
                handle Deflate.CompressError _ => true
              val f3 = (Gzip.finishInflate inf; false)
                handle Deflate.CompressError _ => true
            in
              check (tag ^ " error latches across repeated inflateChunk/finishInflate", f1 andalso f2 andalso f3)
            end
        in
          mustFail "badCrc" (fn () => inflateByStep 3 NONE badCrc);
          mustFail "badIsize" (fn () => inflateByStep 3 NONE badIsize);
          mustFail "trunc" (fn () => inflateByStep 3 NONE trunc);
          mustFail "bomb" (fn () => inflateByStep 7 (SOME (IntInf.fromInt 128)) gz);
          checkLatch ("badMagic", Byte.stringToBytes "NOT_GZIP_HEADER!");
          checkLatch ("bomb", gz)
        end)
    ]
end

structure CompressGzipStreamMain = Main (struct val name = "compress/gzip_stream" val tests = CompressGzipStreamTests.tests end)
val () = CompressGzipStreamMain.main ()
