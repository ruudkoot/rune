(* libraries: test/unit *)
(* Unit tests for Unix compress .Z (1F 9D) LSB-first 9..16-bit LZW in Lzw. *)
structure CompressLzwUnixTests =
struct
  val check = Expect.that

  val tests =
    Test.describe "compress/lzw_unix" [
      Test.it "roundtrip-9-10-12-16" (fn () =>
        let
          val payloads = [
            Byte.stringToBytes "",
            Byte.stringToBytes "A",
            Byte.stringToBytes "AAAAAAABBBBBBBAAAAAAACCCCCCC",
            Byte.stringToBytes "ABABABABABABABABABABABABABABAB",
            Byte.stringToBytes (String.concat (List.tabulate (200, fn i =>
              "record-" ^ Int.toString i ^ ": " ^ Int.toString (i * 17 mod 97) ^ "\n")))
          ]
          fun verify mb p =
            let
              val z = Lzw.compressUnix {maxBits = mb} p
              val () = check ("isUnixCompress", Lzw.isUnixCompress z)
              val dec = Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 1048576)} z
            in
              check ("rt mb=" ^ Int.toString mb, dec = p)
            end
        in
          List.app (fn mb => List.app (verify mb) payloads) [9, 10, 12, 16]
        end),

      Test.it "clear-code-group-alignment" (fn () =>
        let
          val state = ref (0wx12345678 : Word32.word)
          fun nextByte _ =
            let
              val s = Word32.+ (Word32.* (!state, 0wx19660D), 0wx3C6EF35F)
            in
              state := s;
              Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (s, 0w16), 0wxFF)))
            end
          val raw = Word8Vector.tabulate (4096, nextByte)
          val z9 = Lzw.compressUnix {maxBits = 9} raw
          val z12 = Lzw.compressUnix {maxBits = 12} raw
          val z16 = Lzw.compressUnix {maxBits = 16} raw
        in
          check ("9-bit clear", Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 8192)} z9 = raw);
          check ("12-bit", Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 8192)} z12 = raw);
          check ("16-bit", Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 8192)} z16 = raw)
        end),

      Test.it "rejects-bad-and-bomb" (fn () =>
        let
          val bombRaw = Word8Vector.tabulate (16384, fn _ => 0wx41)
          val bombZ = Lzw.compressUnix {maxBits = 16} bombRaw
          fun mustFail tag f =
            let val ok = (ignore (f ()); false) handle Deflate.CompressError _ => true
            in check (tag, ok) end
        in
          check ("not .Z", not (Lzw.isUnixCompress (Byte.stringToBytes "PK")));
          mustFail "mb=8" (fn () => Lzw.compressUnix {maxBits = 8} (Byte.stringToBytes "a"));
          mustFail "mb=17" (fn () => Lzw.compressUnix {maxBits = 17} (Byte.stringToBytes "a"));
          mustFail "trunc" (fn () => Lzw.decompressUnix {maxOutput = NONE} (Byte.stringToBytes "\031\157"));
          mustFail "reserved" (fn () => Lzw.decompressUnix {maxOutput = NONE} (Word8Vector.fromList [0wx1F, 0wx9D, 0wxE0]));
          mustFail "bomb" (fn () => Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 256)} bombZ)
        end)
    ]
end

structure CompressLzwUnixMain = Main (struct val name = "compress/lzw_unix" val tests = CompressLzwUnixTests.tests end)
val () = CompressLzwUnixMain.main ()
