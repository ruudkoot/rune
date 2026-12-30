(* libraries: test/unit binary checksum *)
(* Unit tests for Xz (XZ File Format v1.1.0 over Lzma2, Bcj, Crc32, Crc64, Sha256). *)
structure CompressXzTests =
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

  fun expectErrCode (want : string, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = want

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
              val bhPre = Word8Vector.fromList [0w2, 0w0, 0wx21, 0w1, 0w40, 0w0, 0w0, 0w0]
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
          check ("4 GiB dict OOM hits LZMA-DICT-LIMIT",
            expectErrCode ("LZMA-DICT-LIMIT", fn () =>
              Xz.decompressWith {maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 65536,
                                 verifyCheck = true, concatenated = true} dictBomb))
        end),

      Test.it "liblzma-vectors-padding-and-header-guards" (fn () =>
        let
          val xzEmpty = fromHex "fd377a585a000004e6d6b446000000001cdf44211fb6f37d010000000004595a"
          val x86Raw = Word8Vector.concat (List.tabulate (16, fn _ => fromHex "e804000000909090"))
          val xzX86Delta = fromHex "fd377a585a00000ae1fb0ca10302040003010321010000000c12bdb7e0007f00425d0074023c175781797898ed23f417b95676d6e003ee85c619f88b3f152c6134a5edee12114e2eb089de6b772cffb40b55d2845b9c3c2471e84eb07280257f3de8881800000000bed66979490c697e2f722ad88f4d65c8574817151d9611e4b7aeeb5f772b07a000017a80010000008d2db660b6e9df1c02000000000a595a"
          val arm64Raw = Word8Vector.concat (List.tabulate (16, fn _ => fromHex "0400009405000090"))
          val xzArm64 = fromHex "fd377a585a0000016922de3603010a040010000021010000383499f9e0007f00275d00025ffd2ec4d86b0b5bfb4eae6ff7975a7fc4fb36df0d356b84444bbaa5088a5515836fc4bccada0000a65f28df0001438001000000e87bc3433e300d8b020000000001595a"

          (* Stream padding non-multiple of 4 rejected; 4 bytes accepted *)
          val pad2 = Word8Vector.concat [xzEmpty, Word8Vector.fromList [0w0, 0w0]]
          val pad4 = Word8Vector.concat [xzEmpty, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]]

          (* Craft Block Header declaring Uncompressed Size = 1000000 (VLI: c0 84 3d) with 64 MiB dictProp=26 *)
          val declaredBomb =
            let
              val flags = Word8Vector.fromList [0w0, 0w0]
              val shCrc = Crc32.compute flags
              (* totalLen = 16 -> b0=3; blkFlags=0x80 (hasUncomp, 1 filter); uncomp VLI 1000000 = c0 84 3d; filter LZMA2(21) len=1 prop=26; 4 zero pad *)
              val bhPre = Word8Vector.fromList [0w3, 0wx80, 0wxC0, 0wx84, 0wx3D, 0wx21, 0w1, 0w26, 0w0, 0w0, 0w0, 0w0]
              val bhCrc = Crc32.compute bhPre
              val b = ByteBuf.new 32
            in
              ByteBuf.pushBytes (b, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0w0]);
              ByteBuf.pushBytes (b, flags);
              ByteBuf.pushU32LE (b, shCrc);
              ByteBuf.pushBytes (b, bhPre);
              ByteBuf.pushU32LE (b, bhCrc);
              ByteBuf.toVector b
            end

          (* Craft Block Header declaring Compressed Size = 1, followed by >1 byte LZMA2 body *)
          val compMismatch =
            let
              val flags = Word8Vector.fromList [0w0, 0w0]
              val shCrc = Crc32.compute flags
              (* totalLen = 12 -> b0=2; blkFlags=0x40 (hasComp, 1 filter); comp VLI=1; filter LZMA2(21) len=1 prop=0; 2 zero pad *)
              val bhPre = Word8Vector.fromList [0w2, 0wx40, 0w1, 0wx21, 0w1, 0w0, 0w0, 0w0]
              val bhCrc = Crc32.compute bhPre
              val b = ByteBuf.new 48
            in
              ByteBuf.pushBytes (b, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0w0]);
              ByteBuf.pushBytes (b, flags);
              ByteBuf.pushU32LE (b, shCrc);
              ByteBuf.pushBytes (b, bhPre);
              ByteBuf.pushU32LE (b, bhCrc);
              ByteBuf.pushBytes (b, Word8Vector.fromList [0w1, 0w0, 0w0, 0wx41, 0w0]);
              ByteBuf.toVector b
            end

          (* 200 empty LZMA2 blocks each requesting 64 MiB dict (prop=26): lazy dict avoids 12.8 GiB alloc *)
          val manyEmptyBlocks =
            let
              val flags = Word8Vector.fromList [0w0, 0w0]
              val shCrc = Crc32.compute flags
              val bhPre = Word8Vector.fromList [0w2, 0w0, 0wx21, 0w1, 0w26, 0w0, 0w0, 0w0]
              val bhCrc = Crc32.compute bhPre
              val b = ByteBuf.new 4096
              val () =
                (ByteBuf.pushBytes (b, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0w0]);
                 ByteBuf.pushBytes (b, flags);
                 ByteBuf.pushU32LE (b, shCrc))
              val nBlks = 200
              fun addBlk 0 = ()
                | addBlk k =
                    (ByteBuf.pushBytes (b, bhPre);
                     ByteBuf.pushU32LE (b, bhCrc);
                     ByteBuf.pushBytes (b, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]); (* LZMA2 0x00 + 3B pad *)
                     addBlk (k - 1))
              val () = addBlk nBlks
              val idxB = ByteBuf.new 1024
              val () = (ByteBuf.pushByte (idxB, 0w0); ByteBuf.pushByte (idxB, 0wxC8); ByteBuf.pushByte (idxB, 0w1)) (* VLI 200 *)
              fun addRec 0 = ()
                | addRec k = (ByteBuf.pushByte (idxB, 0w13); ByteBuf.pushByte (idxB, 0w0); addRec (k - 1)) (* unpad=12+1=13, uncomp=0 *)
              val () = addRec nBlks
              val padLen = (4 - (ByteBuf.length idxB mod 4)) mod 4
              val () = ByteBuf.pushZeros (idxB, padLen)
              val idxPre = ByteBuf.toVector idxB
              val idxCrc = Crc32.compute idxPre
              val idxTotal = Word8Vector.length idxPre + 4
              val () = (ByteBuf.pushBytes (b, idxPre); ByteBuf.pushU32LE (b, idxCrc))
              val ftrIn = ByteBuf.new 6
              val () = (ByteBuf.pushU32LE (ftrIn, Word32.fromInt ((idxTotal div 4) - 1));
                        ByteBuf.pushByte (ftrIn, 0w0); ByteBuf.pushByte (ftrIn, 0w0))
              val ftrVec = ByteBuf.toVector ftrIn
              val () = (ByteBuf.pushU32LE (b, Crc32.compute ftrVec);
                        ByteBuf.pushBytes (b, ftrVec);
                        ByteBuf.pushByte (b, 0wx59); ByteBuf.pushByte (b, 0wx5A))
            in ByteBuf.toVector b end

          val badLz2Opts : Xz.encode_options = {
            lzma2 = {props = {lc = 3, lp = 2, pb = 0, dictSize = 4096}, level = Deflate.Fast},
            filters = [],
            check = Xz.CheckCrc64,
            blockSize = NONE
          }
        in
          check ("liblzma empty XZ", Xz.decompress xzEmpty = Byte.stringToBytes "");
          check ("liblzma X86+Delta(4)+LZMA2+SHA256", Xz.decompress xzX86Delta = x86Raw);
          check ("liblzma ARM64(start=4096)+LZMA2+CRC32", Xz.decompress xzArm64 = arm64Raw);
          check ("4-byte trailing stream padding accepted", Xz.decompress pad4 = Byte.stringToBytes "");
          check ("2-byte trailing stream padding rejected",
            expectErrCode ("XZ-HEADER", fn () => Xz.decompress pad2));
          check ("declared Uncompressed Size > maxOutput rejected before dict alloc",
            expectErrCode ("OUTPUT-LIMIT", fn () =>
              Xz.decompressWith {maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 67108864,
                                 verifyCheck = true, concatenated = true} declaredBomb));
          check ("mismatched Compressed Size rejected mid-block",
            expectErrCode ("XZ-BLOCK", fn () => Xz.decompress compMismatch));
          check ("200 empty 64 MiB-dict blocks decode without OOM",
            Xz.decompress manyEmptyBlocks = Byte.stringToBytes "");
          check ("Xz.compress eagerly rejects lc+lp>4 even on empty data",
            expectErrCode ("LZMA-PARAM", fn () => Xz.compress badLz2Opts (Byte.stringToBytes "")))
        end)
    ]
end

structure CompressXzMain = Main (struct val name = "compress/xz" val tests = CompressXzTests.tests end)
val () = CompressXzMain.main ()
