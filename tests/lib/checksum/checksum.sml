(* libraries: test/unit *)
(* Unit tests and known-answer test vectors for lib/checksum:
   Crc8, Crc16Ibm, Crc16Ccitt, Crc16Buypass, Crc32 (+ combine), Crc32Ogg,
   Crc32Bzip2, Crc64Xz, Adler32, Xxh32, Xxh64, Fnv1a32, Fnv1a64, and Murmur2.
   100% 6-host SML '97 portable (runtime hex parsing for Word64 constants). *)
structure ChecksumTest =
struct
  val check = Expect.that

  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => raise Fail ("bad hex64: " ^ s)

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Domain => true

  fun sliceOf (pfx : string, body : string, sfx : string) : Word8VectorSlice.slice =
    let
      val full = Byte.stringToBytes (pfx ^ body ^ sfx)
    in
      Word8VectorSlice.slice (full, String.size pfx, SOME (String.size body))
    end

  fun testCrc8And16 () =
    let
      val kat = "123456789"
      val katBytes = Byte.stringToBytes kat
      val emptyBytes = Byte.stringToBytes ""
      val sl = sliceOf ("XX", kat, "YY")
      val hiCrc : Word32.word = 0wx12340000
      val oneByteVec = Word8Vector.fromList [0wxA5]
      val oneByteSl = Word8VectorSlice.full oneByteVec
    in
      check ("Crc8 empty & KAT",
        Crc8.compute emptyBytes = (0w0 : Word8.word)
        andalso Crc8.compute katBytes = (0wxF4 : Word8.word)
        andalso Crc8.computeString kat = (0wxF4 : Word8.word)
        andalso Crc8.computeSlice sl = (0wxF4 : Word8.word));
      check ("Crc16Ibm empty, KAT, MODBUS init & high-bits masking",
        Crc16Ibm.compute emptyBytes = (0w0 : Word32.word)
        andalso Crc16Ibm.compute katBytes = (0wxBB3D : Word32.word)
        andalso Crc16Ibm.computeString kat = (0wxBB3D : Word32.word)
        andalso Crc16Ibm.computeSlice sl = (0wxBB3D : Word32.word)
        andalso Crc16Ibm.finish (Crc16Ibm.update (0wxFFFF, katBytes)) = (0wx4B37 : Word32.word)
        andalso Crc16Ibm.updateByte (hiCrc, 0wxA5) = Crc16Ibm.updateSlice (hiCrc, oneByteSl));
      check ("Crc16Ccitt empty, KAT & high-bits masking",
        Crc16Ccitt.compute emptyBytes = (0w0 : Word32.word)
        andalso Crc16Ccitt.compute katBytes = (0wx31C3 : Word32.word)
        andalso Crc16Ccitt.computeString kat = (0wx31C3 : Word32.word)
        andalso Crc16Ccitt.computeSlice sl = (0wx31C3 : Word32.word)
        andalso Crc16Ccitt.updateByte (hiCrc, 0wxA5) = Crc16Ccitt.updateSlice (hiCrc, oneByteSl));
      check ("Crc16Buypass empty, KAT & high-bits masking",
        Crc16Buypass.compute emptyBytes = (0w0 : Word32.word)
        andalso Crc16Buypass.compute katBytes = (0wxFEE8 : Word32.word)
        andalso Crc16Buypass.computeString kat = (0wxFEE8 : Word32.word)
        andalso Crc16Buypass.computeSlice sl = (0wxFEE8 : Word32.word)
        andalso Crc16Buypass.updateByte (hiCrc, 0wxA5) = Crc16Buypass.updateSlice (hiCrc, oneByteSl))
    end

  fun testCrc32Family () =
    let
      val kat = "123456789"
      val katBytes = Byte.stringToBytes kat
      val emptyBytes = Byte.stringToBytes ""
      val sl = sliceOf ("PRE", kat, "POST")
      val c1 = Crc32.computeString "1234"
      val c2 = Crc32.computeString "56789"
      val combined = Crc32.combine (c1, c2, IntInf.fromInt 5)
      val period = IntInf.fromLarge (Word32.toLargeInt 0wxFFFFFFFF)
      val big64 = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 12345)
      val huge1000 = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w1000), IntInf.fromInt 5)
      val c32Arr = Word8Array.tabulate (13, fn i =>
        if i >= 2 andalso i < 11 then Byte.charToByte (String.sub (kat, i - 2)) else 0wxAA)
      val stArr = Crc32.finish (Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (c32Arr, 2, SOME 9)))
      val stOggArr = Crc32Ogg.finish (Crc32Ogg.updateArraySlice (Crc32Ogg.init, Word8ArraySlice.slice (c32Arr, 2, SOME 9)))
      val stBz2Arr = Crc32Bzip2.finish (Crc32Bzip2.updateArraySlice (Crc32Bzip2.init, Word8ArraySlice.slice (c32Arr, 2, SOME 9)))
    in
      check ("Crc32 empty & KAT & streaming",
        Crc32.compute emptyBytes = 0w0
        andalso Crc32.compute katBytes = 0wxCBF43926
        andalso Crc32.computeString kat = 0wxCBF43926
        andalso Crc32.computeSlice sl = 0wxCBF43926
        andalso Crc32.finish (Crc32.update (Crc32.init, katBytes)) = 0wxCBF43926
        andalso stArr = 0wxCBF43926);
      check ("Crc32.combine basic, period & huge IntInf",
        combined = 0wxCBF43926
        andalso Crc32.combine (c1, 0w0, IntInf.fromInt 0) = c1
        andalso Crc32.combine (0w0, c2, IntInf.fromInt 5) = c2
        andalso Crc32.combine (c1, c2, period) = Word32.xorb (c1, c2)
        andalso Crc32.combine (c1, c2, IntInf.+ (period, IntInf.fromInt 5)) = 0wxCBF43926
        andalso Crc32.combine (c1, c2, big64) = 0wx7A60B49E
        andalso Crc32.combine (c1, c2, huge1000) = 0wxF00FD4EC
        andalso Crc32.combine (c1, c2, huge1000) = Crc32.combine (c1, c2, IntInf.fromInt 261)
        andalso raisesDomain (fn () => Crc32.combine (c1, c2, IntInf.fromInt (~1)))
        andalso raisesDomain (fn () => Crc32.combine (0w0, c2, IntInf.fromInt (~1))));
      check ("Crc32Ogg empty, KAT & array slice",
        Crc32Ogg.compute emptyBytes = 0w0
        andalso Crc32Ogg.compute katBytes = 0wx89A1897F
        andalso Crc32Ogg.computeString kat = 0wx89A1897F
        andalso Crc32Ogg.computeSlice sl = 0wx89A1897F
        andalso stOggArr = 0wx89A1897F);
      check ("Crc32Bzip2 empty, KAT & array slice",
        Crc32Bzip2.compute emptyBytes = 0wx00000000
        andalso Crc32Bzip2.compute katBytes = 0wxFC891918
        andalso Crc32Bzip2.computeString kat = 0wxFC891918
        andalso Crc32Bzip2.computeSlice sl = 0wxFC891918
        andalso stBz2Arr = 0wxFC891918)
    end

  fun testCrc64AndAdler () =
    let
      val kat = "123456789"
      val katBytes = Byte.stringToBytes kat
      val emptyBytes = Byte.stringToBytes ""
      val sl = sliceOf ("__", kat, "__")
      val want64 = fromHex64 "995DC9BBDF1939FA"
      val ff2651 = Word8Vector.tabulate (2651, fn _ => 0wxFF)
      val ff2652 = Word8Vector.tabulate (2652, fn _ => 0wxFF)
      val ff2653 = Word8Vector.tabulate (2653, fn _ => 0wxFF)
      val ff3854 = Word8Vector.tabulate (3854, fn _ => 0wxFF)
      val ff3855 = Word8Vector.tabulate (3855, fn _ => 0wxFF)
      val ff5552 = Word8Vector.tabulate (5552, fn _ => 0wxFF)
      val ff12000 = Word8Vector.tabulate (12000, fn _ => 0wxFF)
      val ones65521 = Word8Vector.tabulate (65521, fn _ => 0wx01)
      val arr5552 = Word8Array.tabulate (5556, fn i =>
        if i >= 2 andalso i < 5554 then 0wxFF else 0wx00)
      val arr64 = Word8Array.tabulate (13, fn i =>
        if i >= 2 andalso i < 11 then Byte.charToByte (String.sub (kat, i - 2)) else 0wxCC)
    in
      check ("Crc64Xz empty, KAT & array slice",
        Crc64Xz.compute emptyBytes = (0w0 : Word64.word)
        andalso Crc64Xz.compute katBytes = want64
        andalso Crc64Xz.computeString kat = want64
        andalso Crc64Xz.computeSlice sl = want64
        andalso Crc64Xz.finish (Crc64Xz.updateArraySlice (Crc64Xz.init, Word8ArraySlice.slice (arr64, 2, SOME 9))) = want64);
      check ("Adler32 empty, Wikipedia & 123456789",
        Adler32.compute emptyBytes = 0w1
        andalso Adler32.computeString "Wikipedia" = 0wx11E60398
        andalso Adler32.compute katBytes = 0wx091E01DE
        andalso Adler32.computeSlice sl = 0wx091E01DE);
      check ("Adler32 large all-0xFF chunks (31-bit/32-bit NMAX overflow regression)",
        Adler32.compute ff2651 = 0wxE291513C
        andalso Adler32.compute ff2652 = 0wx34DB523B
        andalso Adler32.compute ff2653 = 0wx8815533A
        andalso Adler32.compute ff3854 = 0wx3C26FFC5
        andalso Adler32.compute ff3855 = 0wx3CF900D3
        andalso Adler32.compute ff5552 = 0wxF18F9B8C
        andalso Adler32.compute ff12000 = 0wx09B1B3D3
        andalso Adler32.compute ones65521 = 0wx00000001
        andalso Adler32.updateArraySlice (Adler32.init, Word8ArraySlice.slice (arr5552, 2, SOME 5552)) = 0wxF18F9B8C
        andalso Adler32.update (0wxFFFFFFFF, ff2652) = 0wxBB955248
        andalso Adler32.update (0wxFFFFFFFF, ff5552) = 0wx0BAB9B99)
    end

  fun testXxHash () =
    let
      val emptyBytes = Byte.stringToBytes ""
      val msg = "1234567890123456789012345678901234567890" (* 40 bytes, crosses 16/32B stripes *)
      val msgBytes = Byte.stringToBytes msg
      val fox = "The quick brown fox jumps over the lazy dog"
      val full256 = Word8Vector.tabulate (256, fn i => Word8.fromInt ((i * 73 + 19) mod 256))
      val sl = sliceOf ("ABC", msg, "XYZ")
      val seed64 = fromHex64 "123456789ABCDEF0"

      val st32_0 = Xxh32.init 0w0
      val st32_1 = Xxh32.update (st32_0, Byte.stringToBytes (String.substring (msg, 0, 17)))
      val d32_snap = Xxh32.finish st32_1
      val st32_2 = Xxh32.update (st32_1, Byte.stringToBytes (String.extract (msg, 17, NONE)))
      val d32_after = Xxh32.finish st32_1
      val d32_full = Xxh32.hash (0w0, msgBytes)

      val st64_0 = Xxh64.init (0w0 : Word64.word)
      val st64_1 = Xxh64.update (st64_0, Byte.stringToBytes (String.substring (msg, 0, 19)))
      val d64_snap = Xxh64.finish st64_1
      val st64_2 = Xxh64.update (st64_1, Byte.stringToBytes (String.extract (msg, 19, NONE)))
      val d64_after = Xxh64.finish st64_1
      val d64_full = Xxh64.hash (0w0 : Word64.word, msgBytes)

      (* Mutable array snapshot safety: mutating array after updateArraySlice must not affect state *)
      val mutArr = Word8Array.tabulate (44, fn i =>
        if i >= 2 andalso i < 42 then Byte.charToByte (String.sub (msg, i - 2)) else 0wxEE)
      val st32Arr = Xxh32.updateArraySlice (Xxh32.init 0w0, Word8ArraySlice.slice (mutArr, 2, SOME 40))
      val st64Arr = Xxh64.updateArraySlice (Xxh64.init (0w0 : Word64.word), Word8ArraySlice.slice (mutArr, 2, SOME 40))
      val () = Word8Array.update (mutArr, 5, 0wx00)
      val () = Word8Array.update (mutArr, 40, 0wx00)
    in
      check ("Xxh32 KATs (libxxhash ground truth across stripe boundaries)",
        Xxh32.hash (0w0, emptyBytes) = 0wx02CC5D05
        andalso Xxh32.hash (0wx9E3779B1, emptyBytes) = 0wx36B78AE7
        andalso Xxh32.hashString (0w0, "123456789") = 0wx937BAD67
        andalso Xxh32.hashString (0wx9E3779B1, "123456789") = 0wx9355E7EC
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 15)) = 0wxDA7B17E8
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 16)) = 0wx03BF5152
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 17)) = 0wxC6BC7CFC
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 31)) = 0wx73E7476C
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 32)) = 0wxE0337E4B
        andalso Xxh32.hashString (0w0, String.substring (msg, 0, 33)) = 0wx456AC806
        andalso d32_full = 0wx765D8C05
        andalso Xxh32.hashString (0wx9E3779B1, msg) = 0wxC47A1767
        andalso Xxh32.hashString (0w0, fox) = 0wxE85EA4DE
        andalso Xxh32.hash (0w0, full256) = 0wxE634EC9E
        andalso Xxh32.hash (0wx9E3779B1, full256) = 0wxFDCBFDC1
        andalso Xxh32.hashSlice (0w0, sl) = d32_full
        andalso Xxh32.hashString (0w0, msg) = d32_full);
      check ("Xxh32 streaming, array-mutation safety & snapshot immutability",
        d32_snap = d32_after
        andalso d32_snap = 0wxC6BC7CFC
        andalso Xxh32.finish st32_2 = d32_full
        andalso Xxh32.finish st32Arr = d32_full
        andalso Xxh32.finish (Word8Vector.foldl (fn (b, st) => Xxh32.updateByte (st, b)) (Xxh32.init 0w0) msgBytes) = d32_full
        andalso Xxh32.finish (Word8Vector.foldl (fn (b, st) => Xxh32.updateByte (st, b)) (Xxh32.init 0w0) full256) = 0wxE634EC9E);
      check ("Xxh64 KATs (libxxhash ground truth across stripe boundaries)",
        Xxh64.hash (0w0 : Word64.word, emptyBytes) = fromHex64 "EF46DB3751D8E999"
        andalso Xxh64.hash (fromHex64 "000000009E3779B1", emptyBytes) = fromHex64 "AC75FDA2929B17EF"
        andalso Xxh64.hash (seed64, emptyBytes) = fromHex64 "7FEF5B0C316777ED"
        andalso Xxh64.hashString (0w0 : Word64.word, "123456789") = fromHex64 "8CB841DB40E6AE83"
        andalso Xxh64.hashString (seed64, "123456789") = fromHex64 "E7D756004ABAC3A0"
        andalso Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 15)) = fromHex64 "C377D78ADE001A3C"
        andalso Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 16)) = fromHex64 "B61C33DC6C59F270"
        andalso Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 31)) = fromHex64 "8F367CB873A5376E"
        andalso Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 32)) = fromHex64 "40FD1AA52D98274C"
        andalso Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 33)) = fromHex64 "774E12510D8734AD"
        andalso d64_full = fromHex64 "5F3AF5E23EEB431D"
        andalso Xxh64.hashString (seed64, msg) = fromHex64 "D2441F4AC21ED934"
        andalso Xxh64.hashString (0w0 : Word64.word, fox) = fromHex64 "0B242D361FDA71BC"
        andalso Xxh64.hash (0w0 : Word64.word, full256) = fromHex64 "EE251915270855A0"
        andalso Xxh64.hash (seed64, full256) = fromHex64 "ED19FE8EBE056B8D"
        andalso Xxh64.hashSlice (0w0 : Word64.word, sl) = d64_full
        andalso Xxh64.hashString (0w0 : Word64.word, msg) = d64_full);
      check ("Xxh64 streaming, array-mutation safety & snapshot immutability",
        d64_snap = d64_after
        andalso d64_snap = Xxh64.hashString (0w0 : Word64.word, String.substring (msg, 0, 19))
        andalso Xxh64.finish st64_2 = d64_full
        andalso Xxh64.finish st64Arr = d64_full
        andalso Xxh64.finish (Word8Vector.foldl (fn (b, st) => Xxh64.updateByte (st, b)) (Xxh64.init (0w0 : Word64.word)) msgBytes) = d64_full
        andalso Xxh64.finish (Word8Vector.foldl (fn (b, st) => Xxh64.updateByte (st, b)) (Xxh64.init seed64) full256) = fromHex64 "ED19FE8EBE056B8D")
    end

  fun testFnv1aAndMurmur2 () =
    let
      fun times (n, s) = String.concat (List.tabulate (n, fn _ => s))
      val sl = sliceOf ("**", "foobar", "##")
      val m2Cases =
        [("", 0w0, 0w0),
         ("a", 0w0, 0w2456313694),
         ("ab", 0w1, 0w1692487918),
         ("abc", 0w2, 0w3876204518),
         ("abcd", 0w3, 0w1741750889),
         ("val x = 1 + 2", 0w3339675911, 0w641062586),
         ("fun f x =\n  x * 2\n", 0w3339675911, 0w2832423594),
         ("h\195\169llo w\195\182rld", 0w42, 0w4111791591),
         (times (100, "x"), 0wxFFFFFFFF, 0w1188873513)]
    in
      check ("Fnv1a32 KATs",
        Fnv1a32.computeString "" = Fnv1a32.init
        andalso Fnv1a32.computeString "a" = 0wxE40C292C
        andalso Fnv1a32.computeString "foobar" = 0wxBF9CF968
        andalso Fnv1a32.computeString "chongo <Landon Curt Noll> /\\../\\" = 0wx9A4E92E6
        andalso Fnv1a32.computeString "chongo was here!\n" = 0wxD49930D5
        andalso Fnv1a32.compute (Byte.stringToBytes "foobar") = 0wxBF9CF968
        andalso Fnv1a32.computeSlice sl = 0wxBF9CF968
        andalso Fnv1a32.finish (Fnv1a32.updateSlice (Fnv1a32.init, sl)) = 0wxBF9CF968
        andalso Fnv1a32.finish (Fnv1a32.update (Fnv1a32.updateByte (Fnv1a32.update (Fnv1a32.init, Byte.stringToBytes "foo"), Word8.fromInt (Char.ord #"b")), Byte.stringToBytes "ar")) = Fnv1a32.computeString "foobar"
        andalso List.foldl (fn (b, h) => Fnv1a32.updateByte (h, b)) Fnv1a32.init [0wx78, 0wx56, 0wx34, 0wx12] = Fnv1a32.compute (Word8Vector.fromList [0wx78, 0wx56, 0wx34, 0wx12])
        andalso List.foldl (fn (b, h) => Fnv1a32.updateByte (h, b)) Fnv1a32.init [0wxFF, 0wxFF, 0wxFF, 0wxFF] = Fnv1a32.compute (Word8Vector.fromList [0wxFF, 0wxFF, 0wxFF, 0wxFF]));
      check ("Fnv1a64 KATs",
        Fnv1a64.computeString "" = Fnv1a64.init
        andalso Fnv1a64.computeString "a" = fromHex64 "AF63DC4C8601EC8C"
        andalso Fnv1a64.computeString "foobar" = fromHex64 "85944171F73967E8"
        andalso Fnv1a64.computeString "chongo <Landon Curt Noll> /\\../\\" = fromHex64 "2C8F4C9AF81BCF06"
        andalso Fnv1a64.computeString "chongo was here!\n" = fromHex64 "46810940EFF5F915"
        andalso Fnv1a64.compute (Byte.stringToBytes "foobar") = fromHex64 "85944171F73967E8"
        andalso Fnv1a64.computeSlice sl = fromHex64 "85944171F73967E8"
        andalso Fnv1a64.finish (Fnv1a64.updateSlice (Fnv1a64.init, sl)) = fromHex64 "85944171F73967E8"
        andalso Fnv1a64.finish (Fnv1a64.update (Fnv1a64.updateByte (Fnv1a64.update (Fnv1a64.init, Byte.stringToBytes "foo"), Word8.fromInt (Char.ord #"b")), Byte.stringToBytes "ar")) = Fnv1a64.computeString "foobar");
      List.app (fn (s, seed, want) =>
        let
          val bv = Byte.stringToBytes s
          val slM = sliceOf ("__", s, "__")
          val arrM = Word8Array.tabulate (String.size s + 4, fn i =>
            if i >= 2 andalso i < String.size s + 2 then Byte.charToByte (String.sub (s, i - 2)) else 0wx5A)
          val aslM = Word8ArraySlice.slice (arrM, 2, SOME (String.size s))
          val stArrM = Murmur2.updateArraySlice (Murmur2.init seed, aslM)
          (* Mutate backing array after updateArraySlice to verify snapshot safety *)
          val () = if String.size s > 0 then Word8Array.update (arrM, 2, 0wxFF) else ()
          val stByte = Word8Vector.foldl (fn (b, st) => Murmur2.updateByte (st, b)) (Murmur2.init seed) bv
        in
          check ("Murmur2 " ^ String.toString s,
            Murmur2.hash (seed, bv) = want
            andalso Murmur2.hashString (seed, s) = want
            andalso Murmur2.hashSlice (seed, slM) = want
            andalso Murmur2.finish (Murmur2.update (Murmur2.init seed, bv)) = want
            andalso Murmur2.finish (Murmur2.updateSlice (Murmur2.init seed, slM)) = want
            andalso Murmur2.finish stArrM = want
            andalso Murmur2.finish stByte = want)
        end) m2Cases;
      let
        (* Interleaved updateByte + updateSlice + empty slice + updateArraySlice + snapshot *)
        val seed : Word32.word = 0wxDEADBEEF
        val a0 = Murmur2.init seed
        val a1 = Murmur2.updateByte (a0, Byte.charToByte #"f")
        val a2 = Murmur2.updateSlice (a1, sliceOf ("!", "oo", "!"))
        val a3 = Murmur2.updateSlice (a2, sliceOf ("!", "", "!"))
        val a4 = Murmur2.updateByte (a3, Byte.charToByte #"b")
        val a5 = Murmur2.updateByte (a4, Byte.charToByte #"a")
        val a6 = Murmur2.updateByte (a5, Byte.charToByte #"r")
        val a7 = Murmur2.updateByte (a6, Byte.charToByte #"!")
        val snap = Murmur2.finish a4
        val arr = Word8Array.tabulate (5, fn i =>
          if i >= 1 andalso i < 4 then Byte.charToByte (String.sub ("XYZ", i - 1)) else 0wx00)
        val a8 = Murmur2.updateArraySlice (a7, Word8ArraySlice.slice (arr, 1, SOME 3))
        val () = Word8Array.update (arr, 1, 0wx42)
      in
        check ("Murmur2 interleaved streaming & snapshot immutability",
          snap = Murmur2.hashString (seed, "foob")
          andalso Murmur2.finish a4 = snap
          andalso Murmur2.finish a7 = Murmur2.hashString (seed, "foobar!")
          andalso Murmur2.finish a8 = Murmur2.hashString (seed, "foobar!XYZ"))
      end
    end

  val tests =
    Test.describe "checksum"
      [Test.it "crc8-and-crc16" testCrc8And16,
       Test.it "crc32-family" testCrc32Family,
       Test.it "crc64-and-adler32" testCrc64AndAdler,
       Test.it "xxhash" testXxHash,
       Test.it "fnv1a-and-murmur2" testFnv1aAndMurmur2]
end

structure ChecksumMain = Main (struct val name = "checksum" val tests = ChecksumTest.tests end)
val () = ChecksumMain.main ()
