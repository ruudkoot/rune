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
  fun sha1 s = Hex.fromBytes (Sha1.digest s)
  fun sha s = Hex.fromBytes (Sha256.digest s)
  fun sha384 s = Hex.fromBytes (Sha384.digest s)
  fun sha512 s = Hex.fromBytes (Sha512.digest s)
  fun md5 s = Hex.fromBytes (Md5.digest s)
  fun hmac1 (k, m) = Hex.fromBytes (HmacSha1.mac {key = k, message = m})
  fun hmac (k, m) = Hex.fromBytes (HmacSha256.mac {key = k, message = m})
  fun hmac384 (k, m) = Hex.fromBytes (HmacSha384.mac {key = k, message = m})
  fun hmac512 (k, m) = Hex.fromBytes (HmacSha512.mac {key = k, message = m})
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

  fun sha1AndSha2 () =
    let
      val long112 =
        "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqr"
        ^ "lmnopqrsmnopqrstnopqrstu"
    in
      check ("SHA-1 meta", Sha1.name = "SHA-1" andalso Sha1.size = 20 andalso Sha1.blockSize = 64);
      check ("SHA-1 empty", sha1 "" = "da39a3ee5e6b4b0d3255bfef95601890afd80709");
      check ("SHA-1 abc", sha1 "abc" = "a9993e364706816aba3e25717850c26c9cd0d89d");
      check ("SHA-1 112", sha1 long112 = "a49b2446a02c645bf419f995b67091253a04a259");
      check ("SHA-1 128a", sha1 (times (128, "a")) = "ad5b3fdbcb526778c2839d2f151ea753995e26a0");
      check ("SHA-384 meta", Sha384.name = "SHA-384" andalso Sha384.size = 48 andalso Sha384.blockSize = 128);
      check ("SHA-384 empty",
             sha384 "" = "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b");
      check ("SHA-384 abc",
             sha384 "abc" = "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7");
      check ("SHA-384 112",
             sha384 long112 = "09330c33f71147e83d192fc782cd1b4753111b173b3b05d22fa08086e3b0f712fcc7c71a557e2db966c3e9fa91746039");
      check ("SHA-384 128a",
             sha384 (times (128, "a")) = "edb12730a366098b3b2beac75a3bef1b0969b15c48e2163c23d96994f8d1bef760c7e27f3c464d3829f56c0d53808b0b");
      check ("SHA-512 meta", Sha512.name = "SHA-512" andalso Sha512.size = 64 andalso Sha512.blockSize = 128);
      check ("SHA-512 empty",
             sha512 "" = "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e");
      check ("SHA-512 abc",
             sha512 "abc" = "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f");
      check ("SHA-512 112",
             sha512 long112 = "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909");
      check ("SHA-512 128a",
             sha512 (times (128, "a")) = "b73d1929aa615934e61a871596b3f3b33359f42b8175602e89f7e06e5f658a243667807ed300314b95cacdd579f3e33abdfbe351909519a846d465c59582f321");
      check ("HMAC-SHA-1 c1", hmac1 (times (20, "\011"), "Hi There") = "b617318655057264e28bc0b6fb378c8ef146be00");
      check ("HMAC-SHA-1 c2", hmac1 ("Jefe", "what do ya want for nothing?") = "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79");
      check ("HMAC-SHA-1 c6", hmac1 (times (80, "\170"), "Test Using Larger Than Block-Size Key - Hash Key First")
                              = "aa4ae5e15272d00e95705637ce8a3b55ed402112");
      check ("HMAC-SHA-384 c1",
             hmac384 (times (20, "\011"), "Hi There")
             = "afd03944d84895626b0825f4ab46907f15f9dadbe4101ec682aa034c7cebc59cfaea9ea9076ede7f4af152e8b2fa9cb6");
      check ("HMAC-SHA-384 c2",
             hmac384 ("Jefe", "what do ya want for nothing?")
             = "af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649");
      check ("HMAC-SHA-384 c6",
             hmac384 (times (131, "\170"), "Test Using Larger Than Block-Size Key - Hash Key First")
             = "4ece084485813e9088d2c63a041bc5b44f9ef1012a2b588f3cd11f05033ac4c60c2ef6ab4030fe8296248df163f44952");
      check ("HMAC-SHA-512 c1",
             hmac512 (times (20, "\011"), "Hi There")
             = "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cdedaa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854");
      check ("HMAC-SHA-512 c2",
             hmac512 ("Jefe", "what do ya want for nothing?")
             = "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737");
      check ("HMAC-SHA-512 c6",
             hmac512 (times (131, "\170"), "Test Using Larger Than Block-Size Key - Hash Key First")
             = "80b24263c7c1a3ebb71493c1dd7be8b49b46d1f41b4aeec1121b013783f8f3526b56d037e05f2598bd0fd2215d6a1e5295e64f73f63f0aec8b915a985d786598");
      check ("SHA-1 chunked slice parity",
             Sha1.finishBytes (Sha1.updateSlice (Sha1.update (Sha1.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha1.digestBytes (Byte.stringToBytes "abc"));
      check ("SHA-384 chunked slice parity",
             Sha384.finishBytes (Sha384.updateSlice (Sha384.update (Sha384.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha384.digestBytes (Byte.stringToBytes "abc"));
      check ("SHA-512 chunked slice parity",
             Sha512.finishBytes (Sha512.updateSlice (Sha512.update (Sha512.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha512.digestBytes (Byte.stringToBytes "abc"))
    end

  fun pbkdf2 () =
    let
      fun hexV v = Hex.fromBytes (Byte.bytesToString v)
      fun p1 (pw, s, it, dk) = hexV (Pbkdf2Sha1.derive {password = Byte.stringToBytes pw, salt = Byte.stringToBytes s, iterations = it, dkLen = dk})
      fun p256 (pw, s, it, dk) = hexV (Pbkdf2Sha256.derive {password = Byte.stringToBytes pw, salt = Byte.stringToBytes s, iterations = it, dkLen = dk})
      fun p512 (pw, s, it, dk) = hexV (Pbkdf2Sha512.derive {password = Byte.stringToBytes pw, salt = Byte.stringToBytes s, iterations = it, dkLen = dk})
    in
      check ("PBKDF2-SHA1 c=1", p1 ("password", "salt", 1, 20) = "0c60c80f961f0e71f3a9b524af6012062fe037a6");
      check ("PBKDF2-SHA1 c=2", p1 ("password", "salt", 2, 20) = "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957");
      check ("PBKDF2-SHA1 c=4096 dk=32", p1 ("password", "salt", 4096, 32) = "4b007901b765489abead49d926f721d065a429c12e463f6c4cd79401085b03db");
      check ("PBKDF2-SHA1 multi-block", p1 ("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096, 40)
                                        = "3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038b6b89a48612c5a25284e6605e12329");
      check ("PBKDF2-SHA256 c=1", p256 ("password", "salt", 1, 20) = "120fb6cffcf8b32c43e7225256c4f837a86548c9");
      check ("PBKDF2-SHA256 c=2", p256 ("password", "salt", 2, 20) = "ae4d0c95af6b46d32d0adff928f06dd02a303f8e");
      check ("PBKDF2-SHA256 c=4096 dk=32", p256 ("password", "salt", 4096, 32) = "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a");
      check ("PBKDF2-SHA256 multi-block", p256 ("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096, 40)
                                          = "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1c635518c7dac47e9");
      check ("PBKDF2-SHA512 c=1", p512 ("password", "salt", 1, 20) = "867f70cf1ade02cff3752599a3a53dc4af34c7a6");
      check ("PBKDF2-SHA512 c=2", p512 ("password", "salt", 2, 20) = "e1d9c16aa681708a45f5c7c4e215ceb66e011a2e");
      check ("PBKDF2-SHA512 dk=0", p512 ("password", "salt", 1, 0) = "")
    end

  fun sha224Sha3Blake2Hkdf () =
    let
      fun hexV v = Hex.fromBytes (Byte.bytesToString v)
      fun unhex s = Byte.stringToBytes (Option.valOf (Hex.toBytes s))
    in
      (* FIPS 180-4 SHA-224 *)
      check ("SHA-224 empty", Hex.fromBytes (Sha224.digest "") = "d14a028c2a3a2bc9476102bb288234c415a2b01f828ea62ac5b3e42f");
      check ("SHA-224 abc", Hex.fromBytes (Sha224.digest "abc") = "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7");

      (* FIPS 202 SHA3-224/256/384/512 & SHAKE128/256 *)
      check ("SHA3-224 empty", Hex.fromBytes (Sha3_224.digest "") = "6b4e03423667dbb73b6e15454f0eb1abd4597f9a1b078e3f5b5a6bc7");
      check ("SHA3-256 empty", Hex.fromBytes (Sha3_256.digest "") = "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a");
      check ("SHA3-256 abc", Hex.fromBytes (Sha3_256.digest "abc") = "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532");
      check ("SHA3-384 abc",
             Hex.fromBytes (Sha3_384.digest "abc")
             = "ec01498288516fc926459f58e2c6ad8df9b473cb0fc08c2596da7cf0e49be4b298d88cea927ac7f539f1edf228376d25");
      check ("SHA3-512 abc",
             Hex.fromBytes (Sha3_512.digest "abc")
             = "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0");
      check ("SHAKE128 empty 32",
             hexV (Shake128.hashBytes (Byte.stringToBytes "", 32))
             = "7f9c2ba4e88f827d616045507605853ed73b8093f6efbc88eb1a6eacfa66ef26");
      check ("SHAKE256 abc 64",
             hexV (Shake256.hashBytes (Byte.stringToBytes "abc", 64))
             = "483366601360a8771c6863080cc4114d8db44530f8f1e1ee4f94ea37e78b5739d5a15bef186a5386c75744c0527e1faa9f8726e462a12a4feb06bd8801e751e4");

      (* RFC 7693 BLAKE2b & BLAKE2s *)
      check ("BLAKE2b-512 abc",
             Hex.fromBytes (Blake2b512.digest "abc")
             = "ba80a53f981c4d0d6a2797b69f12f6e94c212f14685ac4b74b12bb6fdbffa2d17d87c5392aab792dc252d5de4533cc9518d38aa8dbf1925ab92386edd4009923");
      check ("BLAKE2b-256 empty",
             Hex.fromBytes (Blake2b256.digest "")
             = "0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8");
      check ("BLAKE2s-256 abc",
             Hex.fromBytes (Blake2s256.digest "abc")
             = "508c5e8c327c14e2e1a72ba34eeb452f37458b209ed63a294d999b4c86675982");
      check ("BLAKE2b chunked parity",
             Blake2b512.finishBytes (Blake2b512.updateBytes (Blake2b512.update (Blake2b512.empty, times (200, "a")), Byte.stringToBytes (times (150, "b"))))
             = Blake2b512.digestBytes (Byte.stringToBytes (times (200, "a") ^ times (150, "b"))));

      (* RFC 5869 HKDF-SHA-256 Test Case 1 *)
      let
        val ikm1  = unhex "0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b"
        val salt1 = unhex "000102030405060708090a0b0c"
        val info1 = unhex "f0f1f2f3f4f5f6f7f8f9"
        val prk1  = HkdfSha256.extract {salt = salt1, ikm = ikm1}
        val okm1  = HkdfSha256.expand {prk = prk1, info = info1, length = 42}
      in
        check ("RFC 5869 TC1 PRK", hexV prk1 = "077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5");
        check ("RFC 5869 TC1 OKM", hexV okm1 = "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865")
      end;

      (* RFC 5869 Test Case 3 (empty salt & info) *)
      let
        val ikm3 = unhex "0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b"
        val okm3 = HkdfSha256.derive {salt = Word8Vector.fromList [], ikm = ikm3, info = Word8Vector.fromList [], length = 42}
      in
        check ("RFC 5869 TC3 OKM", hexV okm3 = "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8")
      end;

      (* ConstantTime branchless helpers *)
      check ("ConstantTime.isZeroByte", ConstantTime.isZeroByte 0w0 = 0w1 andalso ConstantTime.isZeroByte 0w1 = 0w0 andalso ConstantTime.isZeroByte 0wxFF = 0w0);
      check ("ConstantTime.selectByte", ConstantTime.selectByte (0w1, 0wxAB, 0wxCD) = 0wxAB andalso ConstantTime.selectByte (0w0, 0wxAB, 0wxCD) = 0wxCD);
      check ("ConstantTime.lessThanU32", ConstantTime.lessThanU32 (0w3, 0w4) = 0w1 andalso ConstantTime.lessThanU32 (0w4, 0w4) = 0w0 andalso ConstantTime.lessThanU32 (0w5, 0w4) = 0w0)
    end

  val tests =
    Test.describe "digest"
      [Test.it "fips" fips, Test.it "sha1-sha384-sha512" sha1AndSha2,
       Test.it "pbkdf2" pbkdf2, Test.it "sha224-sha3-blake2-hkdf" sha224Sha3Blake2Hkdf,
       Test.it "rfc1321" rfc1321, Test.it "rfc4231" rfc4231,
       Test.it "rfc2202" rfc2202, Test.it "python" python, Test.it "pieces" pieces,
       Test.it "fnv1a" fnv1a, Test.it "constant-time-and-hex" constantTimeAndHex,
       Test.it "murmur2" murmur2]
end

structure DigestMain = Main (struct val name = "digest" val tests = DigestTest.tests end)
val () = DigestMain.main ()
