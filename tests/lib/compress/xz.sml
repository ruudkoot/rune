(* libraries: test/unit binary checksum *)
(* Unit tests for Xz (XZ File Format v1.1.0 over Lzma2, Bcj, Crc32, Crc64, Sha256). *)
structure CompressXzTests =
struct
  val check = Expect.that

  fun inflateByStep (step : int) (opts : Xz.decode_options) (xz : Word8Vector.vector) =
    let
      val inf = Xz.newInflater opts
      val n = Word8Vector.length xz
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= n then ()
        else
          let
            val take = Int.min (step, n - pos)
            val {out, consumed, ...} = Xz.inflateChunk (inf, Word8VectorSlice.slice (xz, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if consumed <> take then raise Fail "expected full slice consumption"
            else loop (pos + consumed)
          end
      val () = loop 0
      val () = Xz.finishInflate inf
      val st = Xz.inflaterStats inf
    in
      check ("inf finished", #finished st);
      check ("inf totalIn", #totalIn st = IntInf.fromInt n);
      Word8Vector.concat (List.rev (!acc))
    end

  val tests =
    Test.describe "compress/xz" [
      Test.it "all-4-check-types-and-empty" (fn () =>
        let
          val empty = Byte.stringToBytes ""
          val sample = Byte.stringToBytes (String.concat (List.tabulate (80, fn i =>
            "XZ block payload line " ^ Int.toString i ^ " abcdefghijklmnopqrstuvwxyz\n")))
          fun checkMode (lbl, chk) =
            let
              val opts = {lzma2 = Lzma2.defaultEncodeOptions, filters = [], check = chk, blockSize = NONE}
              val encE = Xz.compress opts empty
              val encS = Xz.compress opts sample
            in
              check ("isXz " ^ lbl, Xz.isXz encS);
              check ("empty " ^ lbl, Xz.decompress encE = empty);
              check ("sample " ^ lbl, Xz.decompress encS = sample);
              check ("1B " ^ lbl, inflateByStep 1 Xz.defaultDecodeOptions encS = sample)
            end
        in
          List.app checkMode [
            ("none", Xz.CheckNone),
            ("crc32", Xz.CheckCrc32),
            ("crc64", Xz.CheckCrc64),
            ("sha256", Xz.CheckSha256)
          ]
        end),

      Test.it "chained-filters-multiblock-and-multistream" (fn () =>
        let
          val x86Bin = Word8Vector.tabulate (512, fn i =>
            if i mod 16 = 0 then 0wxE8
            else if i mod 16 = 5 then 0wxE9
            else Word8.fromInt ((i * 31 + 7) mod 256))
          val optsX86 = {lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.X86], check = Xz.CheckCrc64, blockSize = SOME 200}
          val optsArm64 = {lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.Arm64], check = Xz.CheckSha256, blockSize = NONE}
          val optsDelta = {lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.Delta 4], check = Xz.CheckCrc32, blockSize = NONE}
          val optsChain = {lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.X86, Bcj.Delta 1], check = Xz.CheckCrc64, blockSize = SOME 180}

          val s1 = Xz.compress optsX86 x86Bin
          val s2 = Xz.compress optsArm64 x86Bin
          val s3 = Xz.compress optsDelta x86Bin
          val s4 = Xz.compress optsChain x86Bin
          val pad4 = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
          val multi = Word8Vector.concat [s1, pad4, s2, pad4, pad4, s3, s4]
          val expected = Word8Vector.concat [x86Bin, x86Bin, x86Bin, x86Bin]
        in
          check ("x86 multi-block", Xz.decompress s1 = x86Bin);
          check ("arm64", Xz.decompress s2 = x86Bin);
          check ("delta 4", Xz.decompress s3 = x86Bin);
          check ("chained x86+delta", Xz.decompress s4 = x86Bin);
          check ("multi-stream 7B", inflateByStep 7 Xz.defaultDecodeOptions multi = expected)
        end),

      Test.it "rejects-corrupt-check-bad-dict-oom-and-output-bomb" (fn () =>
        let
          val big = Word8Vector.tabulate (32768, fn _ => 0wx42)
          val xz = Xz.compress Xz.defaultEncodeOptions big
          val n = Word8Vector.length xz
          (* Corrupt check byte just before Index+Footer (Footer=12, Index=12 for 1 block -> ~26 bytes from end) *)
          val badBody = Word8Vector.tabulate (n, fn i =>
            if i = n - 26 then Word8.xorb (Word8Vector.sub (xz, i), 0wxFF) else Word8Vector.sub (xz, i))
          val trunc = Word8VectorSlice.vector (Word8VectorSlice.slice (xz, 0, SOME (n - 5)))

          (* Craft an XZ stream whose Block Header asks for dictProp = 40 (4 GiB dictionary!) *)
          val dictBomb =
            let
              val flags = Word8Vector.fromList [0w0, 0w4]
              val shCrc = Crc32.compute flags
              val bhPre = Word8Vector.fromList [0w1, 0w0, 0wx21, 0w1, 0w40, 0w0, 0w0]
              val bhCrc = Crc32.compute bhPre
              val b = ByteBuf.new 32
            in
              ByteBuf.pushBytes (b, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0w0]);
              ByteBuf.pushBytes (b, flags);
              ByteBuf.pushU32LE (b, shCrc);
              ByteBuf.pushBytes (b, bhPre);
              ByteBuf.pushU32LE (b, bhCrc);
              ByteBuf.pushByte (b, 0w0);
              ByteBuf.toVector b
            end

          fun mustFail tag f =
            let val ok = (ignore (f ()); false) handle Deflate.CompressError _ => true
            in check (tag, ok) end
        in
          mustFail "corrupt" (fn () => Xz.decompress badBody);
          mustFail "trunc" (fn () => Xz.decompress trunc);
          mustFail "output bomb" (fn () =>
            Xz.decompressWith {maxOutput = SOME (IntInf.fromInt 256), maxDictSize = SOME 1048576,
                               verifyCheck = true, concatenated = true} xz);
          mustFail "4 GiB dict OOM" (fn () =>
            Xz.decompressWith {maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 65536,
                               verifyCheck = true, concatenated = true} dictBomb)
        end)
    ]
end

structure CompressXzMain = Main (struct val name = "compress/xz" val tests = CompressXzTests.tests end)
val () = CompressXzMain.main ()
