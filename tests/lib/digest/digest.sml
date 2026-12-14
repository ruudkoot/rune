(* libraries: test/unit random binary *)
(* SHA-256 against FIPS 180-4's examples and a million a's, MD5 against
   RFC 1321's test suite and block boundaries, HMAC-SHA-256 against RFC 4231
   and HMAC-MD5 against RFC 2104 / RFC 2202's seven cases, SHA-256 and
   HMAC-SHA-256 against Python's hashlib and hmac on messages of every length
   around a block's edges (tests/lib/digest/python.txt), streaming string /
   Word8Vector / Word8VectorSlice parity in random pieces, FNV-1a 32-bit and
   64-bit KATs, ConstantTime.equal / equalBytes, and MurmurHash2 against
   ipykernel's murmur2_x86. *)
structure DigestTest =
struct
  val check = Expect.that

  fun bytes h = valOf (Hex.toBytes h)
  fun sha s = Hex.fromBytes (Sha256.digest s)
  fun md5 s = Hex.fromBytes (Md5.digest s)
  fun hmac (k, m) = Hex.fromBytes (HmacSha256.mac {key = k, message = m})
  fun hmacMd5 (k, m) = Hex.fromBytes (HmacMd5.mac {key = k, message = m})
  fun times (n, s) = String.concat (List.tabulate (n, fn _ => s))
  fun hex32 (w : Word32.word) = StringCvt.padLeft #"0" 8 (Word32.fmt StringCvt.HEX w)
  fun hex64 (w : Word64.word) = StringCvt.padLeft #"0" 16 (Word64.fmt StringCvt.HEX w)

  fun fips () =
    (check ("name", Sha256.name = "SHA-256" andalso Sha256.size = 32 andalso Sha256.blockSize = 64);
     check ("empty", sha "" = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
     check ("abc", sha "abc" = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
     check ("448 bits", sha "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
                        = "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
     check ("896 bits", sha ("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqr"
                             ^ "lmnopqrsmnopqrstnopqrstu")
                        = "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1");
     check ("a million a's", Hex.fromBytes (Sha256.finish (foldl (fn (p, c) => Sha256.update (c, p)) Sha256.empty
                                                                  (List.tabulate (1000, fn _ => times (1000, "a")))))
                             = "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"))

  fun rfc1321 () =
    (check ("name", Md5.name = "MD5" andalso Md5.size = 16 andalso Md5.blockSize = 64);
     check ("empty", md5 "" = "d41d8cd98f00b204e9800998ecf8427e");
     check ("a", md5 "a" = "0cc175b9c0f1b6a831c399e269772661");
     check ("abc", md5 "abc" = "900150983cd24fb0d6963f7d28e17f72");
     check ("message digest", md5 "message digest" = "f96b697d7cb7938d525a2f31aaf161d0");
     check ("a-z", md5 "abcdefghijklmnopqrstuvwxyz" = "c3fcd3d76192e4007dfb496cca67e13b");
     check ("A-Za-z0-9", md5 "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
                         = "d174ab98d277d9f5a5611c2c9f419d9f");
     check ("1234567890 x 8", md5 (times (8, "1234567890")) = "57edf4a22be3c955ac49da2e2107b67a");
     check ("block edge 55", md5 (times (55, "a")) = "ef1772b6dff9a122358552954ad0df65");
     check ("block edge 56", md5 (times (56, "a")) = "3b0c8ac703f828b04c6c197006d17218");
     check ("block edge 63", md5 (times (63, "a")) = "b06521f39153d618550606be297466d5");
     check ("block edge 64", md5 (times (64, "a")) = "014842d480b571495a4a0363793f7367");
     check ("block edge 65", md5 (times (65, "a")) = "c743a45e0d2e6a95cb859adae0248435");
     check ("block edge 119", md5 (times (119, "a")) = "8a7bd0732ed6a28ce75f6dabc90e1613");
     check ("block edge 120", md5 (times (120, "a")) = "5f61c0ccad4cac44c75ff505e1f1e537");
     check ("block edge 128", md5 (times (128, "a")) = "e510683b3f5ffe4093d021808bc6ff70"))

  (* the values ipykernel's murmur2_x86 gives (Python), the code as UTF-8 *)
  fun murmur2 () =
    List.app (fn (data, seed, h) => check ("murmur2 " ^ String.toString data, Murmur2.hash {seed = seed, data = data} = h))
      [("", 0w0, 0w0), ("a", 0w0, 0w2456313694), ("ab", 0w1, 0w1692487918), ("abc", 0w2, 0w3876204518),
       ("abcd", 0w3, 0w1741750889), ("val x = 1 + 2", 0w3339675911, 0w641062586),
       ("fun f x =\n  x * 2\n", 0w3339675911, 0w2832423594), ("h\195\169llo w\195\182rld", 0w42, 0w4111791591),
       (times (100, "x"), 0wxFFFFFFFF, 0w1188873513)]

  fun rfc4231 () =
    let
      val long = "This is a test using a larger than block-size key and a larger than block-size data. "
                 ^ "The key needs to be hashed before being used by the HMAC algorithm."
    in
      check ("case 1", hmac (times (20, "\011"), "Hi There")
                       = "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7");
      check ("case 2", hmac ("Jefe", "what do ya want for nothing?")
                       = "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843");
      check ("case 3", hmac (times (20, "\170"), times (50, "\221"))
                       = "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe");
      check ("case 4", hmac (CharVector.tabulate (25, fn i => Char.chr (i + 1)), times (50, "\205"))
                       = "82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b");
      check ("case 5, truncated", String.substring (hmac (times (20, "\012"), "Test With Truncation"), 0, 32)
                                  = "a3b6167473100ee06e0c796c2955552b");
      check ("case 6", hmac (times (131, "\170"), "Test Using Larger Than Block-Size Key - Hash Key First")
                       = "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54");
      check ("case 7", hmac (times (131, "\170"), long)
                       = "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2")
    end

  fun rfc2202 () =
    (check ("size", HmacMd5.size = 16);
     check ("case 1", hmacMd5 (times (16, "\011"), "Hi There")
                      = "9294727a3638bb1c13f48ef8158bfc9d");
     check ("case 2", hmacMd5 ("Jefe", "what do ya want for nothing?")
                      = "750c783e6ab0b503eaa86e310a5db738");
     check ("case 3", hmacMd5 (times (16, "\170"), times (50, "\221"))
                      = "56be34521d144c88dbb8c733f0e8b3f6");
     check ("case 4", hmacMd5 (CharVector.tabulate (25, fn i => Char.chr (i + 1)), times (50, "\205"))
                      = "697eaf0aca3a3aea3a75164746ffaa79");
     check ("case 5", hmacMd5 (times (16, "\012"), "Test With Truncation")
                      = "56461ef2342edc00f9bab995690efd4c");
     check ("case 5, truncated", String.substring (hmacMd5 (times (16, "\012"), "Test With Truncation"), 0, 24)
                                 = "56461ef2342edc00f9bab995");
     check ("case 6", hmacMd5 (times (80, "\170"), "Test Using Larger Than Block-Size Key - Hash Key First")
                      = "6b1ab7fe4bd7bf8f0b62e6ce61b9d0cd");
     check ("case 7", hmacMd5 (times (80, "\170"),
                               "Test Using Larger Than Block-Size Key and Larger Than One Block-Size Data")
                      = "6f630fad67cda0ee1fb1f562db3aa53e");
     check ("macParts", HmacMd5.macParts {key = "Jefe", parts = ["what ", "do ya ", "want ", "for nothing?"]}
                        = HmacMd5.mac {key = "Jefe", message = "what do ya want for nothing?"}))

  fun python () =
    let
      val i = TextIO.openIn "tests/lib/digest/python.txt"
      fun field "-" = "" | field h = bytes h
      fun go n =
        case TextIO.inputLine i of
          NONE => n
        | SOME l =>
            (case String.tokens Char.isSpace l of
               [m, k, d, h] =>
                 (check ("SHA-256 of " ^ Int.toString (size (field m)) ^ " bytes", sha (field m) = d);
                  check ("HMAC of " ^ Int.toString (size (field m)) ^ " bytes, a key of "
                         ^ Int.toString (size (field k)), hmac (field k, field m) = h))
             | _ => check ("a line of python.txt: " ^ l, false);
             go (n + 1))
      val n = go 0
    in
      TextIO.closeIn i;
      check ("python.txt has its cases", n = 134)
    end

  (* a message read in random pieces via update, updateBytes, and updateSlice
     (with non-zero slice offsets) for both SHA-256 and MD5, and HMAC's parts *)
  fun pieces () =
    let
      fun go (0, _) = true
        | go (n, g) =
            let
              val (len, g) = Random.int (0, 300) g
              val (cs, g) = List.foldl (fn (_, (acc, g)) => let val (b, g) = Random.int (0, 255) g in (Char.chr b :: acc, g) end)
                                       ([], g) (List.tabulate (len, fn i => i))
              val m = String.implode cs
              val bv = Byte.stringToBytes m
              val padded = Byte.stringToBytes ("PREFIX" ^ m ^ "SUFFIX")
              fun cut (s, g) =
                if s = "" then ([], g)
                else
                  let
                    val (k, g) = Random.int (1, Int.min (size s, 70)) g
                    val (rest, g) = cut (String.extract (s, k, NONE), g)
                  in
                    (String.substring (s, 0, k) :: rest, g)
                  end
              val (ps, g) = cut (m, g)
              fun feedSlices (upd, init) =
                let
                  fun step ([], _, c) = c
                    | step (p :: rest, off, c) =
                        let val plen = String.size p
                        in step (rest, off + plen, upd (c, Word8VectorSlice.slice (padded, 6 + off, SOME plen))) end
                in
                  step (ps, 0, init)
                end
              val shaWhole = Sha256.digest m
              val shaParts = Sha256.finish (foldl (fn (p, c) => Sha256.update (c, p)) Sha256.empty ps)
              val shaBytes = Sha256.digestBytes bv
              val shaBytesParts = Sha256.finishBytes (foldl (fn (p, c) => Sha256.updateBytes (c, Byte.stringToBytes p)) Sha256.empty ps)
              val shaSliceParts = Sha256.finishBytes (feedSlices (Sha256.updateSlice, Sha256.empty))
              val md5Whole = Md5.digest m
              val md5Parts = Md5.finish (foldl (fn (p, c) => Md5.update (c, p)) Md5.empty ps)
              val md5Bytes = Md5.digestBytes bv
              val md5BytesParts = Md5.finishBytes (foldl (fn (p, c) => Md5.updateBytes (c, Byte.stringToBytes p)) Md5.empty ps)
              val md5SliceParts = Md5.finishBytes (feedSlices (Md5.updateSlice, Md5.empty))
            in
              shaWhole = shaParts
              andalso Byte.bytesToString shaBytes = shaWhole
              andalso shaBytes = shaBytesParts
              andalso shaBytes = shaSliceParts
              andalso md5Whole = md5Parts
              andalso Byte.bytesToString md5Bytes = md5Whole
              andalso md5Bytes = md5BytesParts
              andalso md5Bytes = md5SliceParts
              andalso HmacSha256.macParts {key = "k", parts = ps} = HmacSha256.mac {key = "k", message = m}
              andalso HmacMd5.macParts {key = "k", parts = ps} = HmacMd5.mac {key = "k", message = m}
              andalso go (n - 1, g)
            end
    in
      check ("in pieces", go (300, Random.fromSeed 0w180));
      check ("empty slice SHA-256", Sha256.finishBytes (Sha256.updateSlice (Sha256.empty, Word8VectorSlice.slice (Byte.stringToBytes "abc", 1, SOME 0)))
                                    = Sha256.digestBytes (Word8Vector.fromList []));
      check ("empty slice MD5", Md5.finishBytes (Md5.updateSlice (Md5.empty, Word8VectorSlice.slice (Byte.stringToBytes "abc", 1, SOME 0)))
                                = Md5.digestBytes (Word8Vector.fromList []))
    end

  fun fnv1a () =
    let
      val vectors = [
        ("", "811C9DC5", "CBF29CE484222325"),
        ("a", "E40C292C", "AF63DC4C8601EC8C"),
        ("foobar", "BF9CF968", "85944171F73967E8"),
        ("chongo <Landon Curt Noll> /\\../\\", "9A4E92E6", "2C8F4C9AF81BCF06"),
        ("chongo was here!\n", "D49930D5", "46810940EFF5F915")
      ]
      fun checkVec (s, exp32, exp64) =
        let
          val bv = Byte.stringToBytes s
          val h32 = Fnv1a.hash32 s
          val h64 = Fnv1a.hash64 s
        in
          check ("fnv1a32 " ^ String.toString s, hex32 h32 = exp32);
          check ("fnv1a32 bytes " ^ String.toString s, Fnv1a.hashBytes32 bv = h32);
          check ("fnv1a64 " ^ String.toString s, hex64 h64 = exp64);
          check ("fnv1a64 bytes " ^ String.toString s, Fnv1a.hashBytes64 bv = h64)
        end
      val stream32 =
        Fnv1a.updateString32 (Fnv1a.updateByte32 (Fnv1a.updateString32 (Fnv1a.init32, "foo"), Word8.fromInt (Char.ord #"b")), "ar")
      val stream64 =
        Fnv1a.updateString64 (Fnv1a.updateByte64 (Fnv1a.updateString64 (Fnv1a.init64, "foo"), Word8.fromInt (Char.ord #"b")), "ar")
      val int32AsBytes = Fnv1a.hashBytes32 (Word8Vector.fromList [0wx78, 0wx56, 0wx34, 0wx12])
      val negInt32AsBytes = Fnv1a.hashBytes32 (Word8Vector.fromList [0wxFF, 0wxFF, 0wxFF, 0wxFF])
    in
      List.app checkVec vectors;
      check ("fnv1a init32", Fnv1a.hash32 "" = Fnv1a.init32);
      check ("fnv1a init64", Fnv1a.hash64 "" = Fnv1a.init64);
      check ("fnv1a32 streaming", stream32 = Fnv1a.hash32 "foobar");
      check ("fnv1a64 streaming", stream64 = Fnv1a.hash64 "foobar");
      check ("fnv1a updateInt32 LE bytes", Fnv1a.updateInt32 (Fnv1a.init32, 0x12345678) = int32AsBytes);
      check ("fnv1a updateInt32 negative", Fnv1a.updateInt32 (Fnv1a.init32, ~1) = negInt32AsBytes)
    end

  fun constantTimeAndHex () =
    let
      val allBytes = Word8Vector.tabulate (256, Word8.fromInt)
      val allBytesCopy = Word8Vector.tabulate (256, Word8.fromInt)
      val allBytesDiffLast = Word8Vector.tabulate (256, fn i => if i = 255 then 0wxFE else Word8.fromInt i)
      val allBytesDiffFirst = Word8Vector.tabulate (256, fn i => if i = 0 then 0wx01 else Word8.fromInt i)
    in
      check ("Hex", Hex.fromBytes "\000\001\127\128\255" = "00017f80ff" andalso Hex.toBytes "00017F80ff" = SOME "\000\001\127\128\255");
      check ("Hex refuses", Hex.toBytes "abc" = NONE andalso Hex.toBytes "zz" = NONE);
      check ("ConstantTime.equal empty", ConstantTime.equal ("", ""));
      check ("ConstantTime.equal same", ConstantTime.equal ("abcd", "abcd"));
      check ("ConstantTime.equal diff first", not (ConstantTime.equal ("abcd", "xbcd")));
      check ("ConstantTime.equal diff mid", not (ConstantTime.equal ("abcd", "abxd")));
      check ("ConstantTime.equal diff last", not (ConstantTime.equal ("abcd", "abcx")));
      check ("ConstantTime.equal diff len", not (ConstantTime.equal ("ab", "abc")) andalso not (ConstantTime.equal ("abc", "ab")));
      check ("ConstantTime.equalBytes empty", ConstantTime.equalBytes (Word8Vector.fromList [], Word8Vector.fromList []));
      check ("ConstantTime.equalBytes all 256", ConstantTime.equalBytes (allBytes, allBytesCopy));
      check ("ConstantTime.equalBytes diff first", not (ConstantTime.equalBytes (allBytes, allBytesDiffFirst)));
      check ("ConstantTime.equalBytes diff last", not (ConstantTime.equalBytes (allBytes, allBytesDiffLast)));
      check ("ConstantTime.equalBytes diff len", not (ConstantTime.equalBytes (allBytes, Word8Vector.fromList [0w0])));
      check ("HmacSha256.equal", HmacSha256.equal ("", "") andalso HmacSha256.equal ("ab", "ab")
                                 andalso not (HmacSha256.equal ("ab", "ac")) andalso not (HmacSha256.equal ("ab", "abc")));
      check ("HmacMd5.equal", HmacMd5.equal ("ab", "ab") andalso not (HmacMd5.equal ("ab", "ac")))
    end

  val tests =
    Test.describe "digest"
      [Test.it "fips" fips, Test.it "rfc1321" rfc1321, Test.it "rfc4231" rfc4231,
       Test.it "rfc2202" rfc2202, Test.it "python" python, Test.it "pieces" pieces,
       Test.it "fnv1a" fnv1a, Test.it "constant-time-and-hex" constantTimeAndHex,
       Test.it "murmur2" murmur2]
end

structure DigestMain = Main (struct val name = "digest" val tests = DigestTest.tests end)
val () = DigestMain.main ()
