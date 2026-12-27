(* libraries: test/unit random binary *)
(* SHA-256 against FIPS 180-4's examples and a million a's, MD5 against
   RFC 1321's test suite and block boundaries, HMAC-SHA-256 against RFC 4231
   and HMAC-MD5 against RFC 2104 / RFC 2202's seven cases, SHA-256 and
   HMAC-SHA-256 against Python's hashlib and hmac on messages of every length
   around a block's edges (tests/lib/digest/python.txt), streaming string /
   Word8Vector / Word8VectorSlice parity in random pieces, streaming HMAC,
   Domain/Size boundary exceptions, and ConstantTime primitives. *)
structure HkdfSha1 = HkdfFn (structure Hmac = HmacSha1)

structure DigestTest =
struct
  val check = Expect.that

  fun bytes h = valOf (Hex.decodeString h)
  fun sha1 s = Sha1.digestHex (Byte.stringToBytes s)
  fun sha s = Sha256.digestHex (Byte.stringToBytes s)
  fun sha384 s = Sha384.digestHex (Byte.stringToBytes s)
  fun sha512 s = Sha512.digestHex (Byte.stringToBytes s)
  fun md5 s = Md5.digestHex (Byte.stringToBytes s)
  fun hmac1 (k, m) = HmacSha1.macHex {key = Byte.stringToBytes k, message = Byte.stringToBytes m}
  fun hmac (k, m) = HmacSha256.macHex {key = Byte.stringToBytes k, message = Byte.stringToBytes m}
  fun hmac384 (k, m) = HmacSha384.macHex {key = Byte.stringToBytes k, message = Byte.stringToBytes m}
  fun hmac512 (k, m) = HmacSha512.macHex {key = Byte.stringToBytes k, message = Byte.stringToBytes m}
  fun hmacMd5 (k, m) = HmacMd5.macHex {key = Byte.stringToBytes k, message = Byte.stringToBytes m}
  fun times (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun fips () =
    (check ("name", Sha256.name = "SHA-256" andalso Sha256.size = 32 andalso Sha256.blockSize = 64);
     check ("empty", sha "" = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
     check ("abc", sha "abc" = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
     check ("448 bits", sha "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
                        = "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
     check ("896 bits", sha ("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqr"
                             ^ "lmnopqrsmnopqrstnopqrstu")
                        = "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1");
     check ("a million a's", Sha256.finishHex (foldl (fn (p, c) => Sha256.updateString (c, p)) Sha256.empty
                                                    (List.tabulate (1000, fn _ => times (1000, "a"))))
                             = "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0");
     check ("digestSlice / digestString / finishHex",
            Sha256.digestSlice (Word8VectorSlice.slice (Byte.stringToBytes "xxabcyy", 2, SOME 3))
            = Sha256.digestString "abc"
            andalso Sha256.finishHex (Sha256.updateString (Sha256.empty, "abc")) = sha "abc"))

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
     check ("macParts", HmacMd5.macParts {key = Byte.stringToBytes "Jefe",
                                           parts = List.map Byte.stringToBytes ["what ", "do ya ", "want ", "for nothing?"]}
                        = HmacMd5.mac {key = Byte.stringToBytes "Jefe", message = Byte.stringToBytes "what do ya want for nothing?"}))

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
              val shaWhole = Sha256.digestString m
              val shaParts = Sha256.finish (foldl (fn (p, c) => Sha256.updateString (c, p)) Sha256.empty ps)
              val shaBytes = Sha256.digest bv
              val shaBytesParts = Sha256.finish (foldl (fn (p, c) => Sha256.update (c, Byte.stringToBytes p)) Sha256.empty ps)
              val shaSliceParts = Sha256.finish (feedSlices (Sha256.updateSlice, Sha256.empty))
              val md5Whole = Md5.digestString m
              val md5Parts = Md5.finish (foldl (fn (p, c) => Md5.updateString (c, p)) Md5.empty ps)
              val md5Bytes = Md5.digest bv
              val md5BytesParts = Md5.finish (foldl (fn (p, c) => Md5.update (c, Byte.stringToBytes p)) Md5.empty ps)
              val md5SliceParts = Md5.finish (feedSlices (Md5.updateSlice, Md5.empty))
            in
              shaWhole = shaParts
              andalso shaBytes = shaWhole
              andalso shaBytes = shaBytesParts
              andalso shaBytes = shaSliceParts
              andalso md5Whole = md5Parts
              andalso md5Bytes = md5Whole
              andalso md5Bytes = md5BytesParts
              andalso md5Bytes = md5SliceParts
              andalso HmacSha256.macParts {key = Byte.stringToBytes "k", parts = List.map Byte.stringToBytes ps}
                      = HmacSha256.mac {key = Byte.stringToBytes "k", message = bv}
              andalso HmacMd5.macParts {key = Byte.stringToBytes "k", parts = List.map Byte.stringToBytes ps}
                      = HmacMd5.mac {key = Byte.stringToBytes "k", message = bv}
              andalso go (n - 1, g)
            end
    in
      check ("in pieces", go (300, Random.fromSeed 0w180));
      check ("empty slice SHA-256", Sha256.finish (Sha256.updateSlice (Sha256.empty, Word8VectorSlice.slice (Byte.stringToBytes "abc", 1, SOME 0)))
                                    = Sha256.digest (Word8Vector.fromList []));
      check ("empty slice MD5", Md5.finish (Md5.updateSlice (Md5.empty, Word8VectorSlice.slice (Byte.stringToBytes "abc", 1, SOME 0)))
                                = Md5.digest (Word8Vector.fromList []))
    end

  fun constantTimeAndHex () =
    let
      val allBytes = Word8Vector.tabulate (256, Word8.fromInt)
      val allBytesCopy = Word8Vector.tabulate (256, Word8.fromInt)
      val allBytesDiffLast = Word8Vector.tabulate (256, fn i => if i = 255 then 0wxFE else Word8.fromInt i)
      val allBytesDiffFirst = Word8Vector.tabulate (256, fn i => if i = 0 then 0wx01 else Word8.fromInt i)
    in
      check ("Hex", Hex.encodeString "\000\001\127\128\255" = "00017f80ff" andalso Hex.decodeString "00017F80ff" = SOME "\000\001\127\128\255");
      check ("Hex refuses", Hex.decodeString "abc" = NONE andalso Hex.decodeString "zz" = NONE);
      check ("ConstantTime.equal empty", ConstantTime.equal ("", ""));
      check ("ConstantTime.equal same", ConstantTime.equal ("abcd", "abcd"));
      check ("ConstantTime.equal diff first", not (ConstantTime.equal ("abcd", "xbcd")));
      check ("ConstantTime.equal diff mid", not (ConstantTime.equal ("abcd", "abxd")));
      check ("ConstantTime.equal diff last", not (ConstantTime.equal ("abcd", "abcx")));
      check ("ConstantTime.equal diff len", not (ConstantTime.equal ("ab", "abc")) andalso not (ConstantTime.equal ("abc", "ab")));
      check ("ConstantTime.equal empty vs non-empty",
             not (ConstantTime.equal ("", "a")) andalso not (ConstantTime.equal ("a", "")));
      check ("ConstantTime.equal high bytes",
             ConstantTime.equal ("\128\255", "\128\255") andalso not (ConstantTime.equal ("\128\255", "\128\254")));
      check ("ConstantTime.equalBytes empty", ConstantTime.equalBytes (Word8Vector.fromList [], Word8Vector.fromList []));
      check ("ConstantTime.equalBytes all 256", ConstantTime.equalBytes (allBytes, allBytesCopy));
      check ("ConstantTime.equalBytes diff first", not (ConstantTime.equalBytes (allBytes, allBytesDiffFirst)));
      check ("ConstantTime.equalBytes diff last", not (ConstantTime.equalBytes (allBytes, allBytesDiffLast)));
      check ("ConstantTime.equalBytes diff len",
             not (ConstantTime.equalBytes (allBytes, Word8Vector.fromList [0w0]))
             andalso not (ConstantTime.equalBytes (Word8Vector.fromList [0w0], allBytes))
             andalso not (ConstantTime.equalBytes (Word8Vector.fromList [], Word8Vector.fromList [0w0]))
             andalso not (ConstantTime.equalBytes (Word8Vector.fromList [0w0], Word8Vector.fromList [])));
      check ("ConstantTime.isZeroInt small",
             ConstantTime.isZeroInt 0 = 1
             andalso ConstantTime.isZeroInt 1 = 0
             andalso ConstantTime.isZeroInt ~1 = 0);
      check ("ConstantTime.isNonZeroInt small",
             ConstantTime.isNonZeroInt 0 = 0
             andalso ConstantTime.isNonZeroInt 1 = 1
             andalso ConstantTime.isNonZeroInt ~1 = 1);
      (case Int.maxInt of
         SOME m =>
           check ("ConstantTime.isZeroInt maxInt", ConstantTime.isZeroInt m = 0 andalso ConstantTime.isNonZeroInt m = 1)
       | NONE => ());
      (case Int.minInt of
         SOME m =>
           check ("ConstantTime.isZeroInt minInt", ConstantTime.isZeroInt m = 0 andalso ConstantTime.isNonZeroInt m = 1)
       | NONE => ());
      (case Int.precision of
         SOME p =>
           if p > 33 then
             let
               val pow32 = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w32))
             in
               check ("ConstantTime 63-bit boundary (2^32)",
                      ConstantTime.isZeroInt pow32 = 0
                      andalso ConstantTime.isNonZeroInt pow32 = 1
                      andalso ConstantTime.isZeroInt (pow32 + 1) = 0
                      andalso ConstantTime.isNonZeroInt (pow32 + 1) = 1
                      andalso ConstantTime.isZeroInt (~pow32) = 0
                      andalso ConstantTime.isNonZeroInt (~pow32) = 1)
             end
           else ()
       | NONE =>
           let
             val pow32 = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w32))
             val pow64 = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w64))
             val pow128 = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w128))
           in
             check ("ConstantTime IntInf boundaries (2^32, 2^64, 2^128)",
                    ConstantTime.isZeroInt pow32 = 0
                    andalso ConstantTime.isNonZeroInt pow32 = 1
                    andalso ConstantTime.isZeroInt (pow32 + 1) = 0
                    andalso ConstantTime.isNonZeroInt (pow32 + 1) = 1
                    andalso ConstantTime.isZeroInt pow64 = 0
                    andalso ConstantTime.isNonZeroInt pow64 = 1
                    andalso ConstantTime.isZeroInt (~pow64) = 0
                    andalso ConstantTime.isNonZeroInt (~pow64) = 1
                    andalso ConstantTime.isZeroInt pow128 = 0
                    andalso ConstantTime.isNonZeroInt pow128 = 1)
           end);
      let
        val w64Hi = Word64.<< (0w1, 0w63)
        val w64All = Word64.notb 0w0
      in
        check ("ConstantTime.selectByte all non-zero conds",
               ConstantTime.selectByte (0w0, 0wxAA, 0wx55) = 0wx55
               andalso ConstantTime.selectByte (0w1, 0wxAA, 0wx55) = 0wxAA
               andalso ConstantTime.selectByte (0w2, 0wxAA, 0wx55) = 0wxAA
               andalso ConstantTime.selectByte (0wx80, 0wxAA, 0wx55) = 0wxAA
               andalso ConstantTime.selectByte (0wxFF, 0wxAA, 0wx55) = 0wxAA);
        check ("ConstantTime.selectWord32",
               ConstantTime.selectWord32 (0w0, 0wx12345678, 0wx9ABCDEF0) = 0wx9ABCDEF0
               andalso ConstantTime.selectWord32 (0w1, 0wx12345678, 0wx9ABCDEF0) = 0wx12345678
               andalso ConstantTime.selectWord32 (0w2, 0wx12345678, 0wx9ABCDEF0) = 0wx12345678
               andalso ConstantTime.selectWord32 (0wx80000000, 0wx12345678, 0wx9ABCDEF0) = 0wx12345678
               andalso ConstantTime.selectWord32 (0wxFFFFFFFF, 0wx12345678, 0wx9ABCDEF0) = 0wx12345678);
        check ("ConstantTime.selectWord64",
               ConstantTime.selectWord64 (0w0, w64Hi, w64All) = w64All
               andalso ConstantTime.selectWord64 (0w1, w64Hi, w64All) = w64Hi
               andalso ConstantTime.selectWord64 (0w2, w64Hi, w64All) = w64Hi
               andalso ConstantTime.selectWord64 (w64Hi, w64Hi, w64All) = w64Hi
               andalso ConstantTime.selectWord64 (w64All, w64Hi, w64All) = w64Hi);
        check ("ConstantTime.lessThanU32 boundaries",
               ConstantTime.lessThanU32 (0w0, 0w0) = 0w0
               andalso ConstantTime.lessThanU32 (0w0, 0w1) = 0w1
               andalso ConstantTime.lessThanU32 (0w1, 0w0) = 0w0
               andalso ConstantTime.lessThanU32 (0wx7FFFFFFF, 0wx80000000) = 0w1
               andalso ConstantTime.lessThanU32 (0wx80000000, 0wx7FFFFFFF) = 0w0
               andalso ConstantTime.lessThanU32 (0wx80000000, 0wx80000000) = 0w0
               andalso ConstantTime.lessThanU32 (0wx80000000, 0wxFFFFFFFF) = 0w1
               andalso ConstantTime.lessThanU32 (0wxFFFFFFFF, 0wx80000000) = 0w0
               andalso ConstantTime.lessThanU32 (0w0, 0wxFFFFFFFF) = 0w1
               andalso ConstantTime.lessThanU32 (0wxFFFFFFFF, 0w0) = 0w0
               andalso ConstantTime.lessThanU32 (0wxFFFFFFFF, 0wxFFFFFFFF) = 0w0)
      end
    end

  fun hmacStreamingAndBounds () =
    let
      val key = Byte.stringToBytes "secret-key"
      val part1 = Byte.stringToBytes "hello "
      val part2 = Byte.stringToBytes "streaming "
      val part3 = Byte.stringToBytes "hmac!"
      val full = Byte.stringToBytes "hello streaming hmac!"
      val st0 : HmacSha256.context = HmacSha256.init key
      val st1 = HmacSha256.update (st0, part1)
      val sl2 = Word8VectorSlice.slice (Byte.stringToBytes ("XX" ^ "streaming " ^ "YY"), 2, SOME 10)
      val st2 = HmacSha256.updateSlice (st1, sl2)
      val st3 = HmacSha256.updateString (st2, "hmac!")
      val st1Alt = HmacSha256.update (st1, Byte.stringToBytes "ALT")
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
      fun raisesSize f = (ignore (f ()); false) handle Size => true | _ => false
      val emptyV = Word8Vector.fromList []
    in
      check ("HMAC streaming matches mac", HmacSha256.finish st3 = HmacSha256.mac {key = key, message = full});
      check ("HMAC finishHex & macHex",
             HmacSha256.finishHex st3 = HmacSha256.macHex {key = key, message = full}
             andalso HmacSha256.finishHex st3 = Hex.encode (HmacSha256.finish st3));
      check ("HMAC macString matches mac",
             HmacSha256.macString {key = "secret-key", message = "hello streaming hmac!"} = HmacSha256.finish st3);
      check ("HMAC streaming snapshot immutability",
             HmacSha256.finish st1 = HmacSha256.mac {key = key, message = part1}
             andalso HmacSha256.finish st1Alt = HmacSha256.mac {key = key, message = Byte.stringToBytes "hello ALT"});
      check ("HMAC-SHA1 streaming",
             HmacSha1.finish (HmacSha1.update (HmacSha1.update (HmacSha1.init key, part1), part2))
             = HmacSha1.macParts {key = key, parts = [part1, part2]});
      check ("HMAC-MD5 streaming",
             HmacMd5.finish (HmacMd5.update (HmacMd5.update (HmacMd5.init key, part1), part2))
             = HmacMd5.macParts {key = key, parts = [part1, part2]});
      check ("PBKDF2 Domain on iterations <= 0",
             raisesDomain (fn () => Pbkdf2Sha256.derive {password = key, salt = part1, iterations = 0, dkLen = 32})
             andalso raisesDomain (fn () => Pbkdf2Sha1.derive {password = key, salt = part1, iterations = ~1, dkLen = 20}));
      check ("PBKDF2 Size on dkLen < 0",
             raisesSize (fn () => Pbkdf2Sha256.derive {password = key, salt = part1, iterations = 1, dkLen = ~1}));
      check ("HKDF Size on invalid expand length",
             raisesSize (fn () => HkdfSha256.expand {prk = HkdfSha256.extract {salt = emptyV, ikm = key}, info = emptyV, length = ~1})
             andalso raisesSize (fn () => HkdfSha256.expand {prk = HkdfSha256.extract {salt = emptyV, ikm = key}, info = emptyV, length = 255 * 32 + 1}));
      check ("BLAKE2 Size on invalid outLen/key",
             raisesSize (fn () => Blake2b.init {outLen = 0, key = emptyV})
             andalso raisesSize (fn () => Blake2b.init {outLen = 65, key = emptyV})
             andalso raisesSize (fn () => Blake2b.init {outLen = 32, key = Word8Vector.tabulate (65, fn _ => 0w0)})
             andalso raisesSize (fn () => Blake2s.init {outLen = 0, key = emptyV})
             andalso raisesSize (fn () => Blake2s.init {outLen = 33, key = emptyV})
             andalso raisesSize (fn () => Blake2s.init {outLen = 32, key = Word8Vector.tabulate (33, fn _ => 0w0)}));
      check ("XOF Size on negative outLen",
             raisesSize (fn () => Shake128.squeeze (Shake128.empty, ~1))
             andalso raisesSize (fn () => Shake256.hashBytes (emptyV, ~1)))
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
             Sha1.finish (Sha1.updateSlice (Sha1.updateString (Sha1.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha1.digest (Byte.stringToBytes "abc")
             andalso Sha1.digestSlice (Word8VectorSlice.slice (Byte.stringToBytes "xabc!", 1, SOME 3))
                     = Sha1.digestString "abc"
             andalso Sha1.digestHex (Byte.stringToBytes "abc") = sha1 "abc");
      check ("SHA-384 chunked slice parity",
             Sha384.finish (Sha384.updateSlice (Sha384.updateString (Sha384.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha384.digest (Byte.stringToBytes "abc")
             andalso Sha384.digestSlice (Word8VectorSlice.slice (Byte.stringToBytes "xabc!", 1, SOME 3))
                     = Sha384.digestString "abc"
             andalso Sha384.digestHex (Byte.stringToBytes "abc") = sha384 "abc");
      check ("SHA-512 chunked slice parity",
             Sha512.finish (Sha512.updateSlice (Sha512.updateString (Sha512.empty, "a"), Word8VectorSlice.slice (Byte.stringToBytes "xbc!", 1, SOME 2)))
             = Sha512.digest (Byte.stringToBytes "abc")
             andalso Sha512.digestSlice (Word8VectorSlice.slice (Byte.stringToBytes "xabc!", 1, SOME 3))
                     = Sha512.digestString "abc"
             andalso Sha512.digestHex (Byte.stringToBytes "abc") = sha512 "abc")
    end

  fun pbkdf2 () =
    let
      fun hexV v = Hex.encodeString (Byte.bytesToString v)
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
      fun hexV v = Hex.encodeString (Byte.bytesToString v)
      fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
    in
      (* FIPS 180-4 SHA-224 *)
      check ("SHA-224 empty", Hex.encode (Sha224.digestString "") = "d14a028c2a3a2bc9476102bb288234c415a2b01f828ea62ac5b3e42f");
      check ("SHA-224 abc", Sha224.digestHex (Byte.stringToBytes "abc") = "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7");

      (* FIPS 202 SHA3-224/256/384/512 & SHAKE128/256 *)
      check ("SHA3-224 empty", Hex.encode (Sha3_224.digestString "") = "6b4e03423667dbb73b6e15454f0eb1abd4597f9a1b078e3f5b5a6bc7");
      check ("SHA3-256 empty", Hex.encode (Sha3_256.digestString "") = "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a");
      check ("SHA3-256 abc", Sha3_256.digestHex (Byte.stringToBytes "abc") = "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532");
      check ("SHA3-384 abc",
             Sha3_384.digestHex (Byte.stringToBytes "abc")
             = "ec01498288516fc926459f58e2c6ad8df9b473cb0fc08c2596da7cf0e49be4b298d88cea927ac7f539f1edf228376d25");
      check ("SHA3-512 abc",
             Sha3_512.digestHex (Byte.stringToBytes "abc")
             = "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0");
      check ("SHAKE128 empty 32",
             hexV (Shake128.hashBytes (Byte.stringToBytes "", 32))
             = "7f9c2ba4e88f827d616045507605853ed73b8093f6efbc88eb1a6eacfa66ef26");
      check ("SHAKE256 abc 64",
             hexV (Shake256.hashBytes (Byte.stringToBytes "abc", 64))
             = "483366601360a8771c6863080cc4114d8db44530f8f1e1ee4f94ea37e78b5739d5a15bef186a5386c75744c0527e1faa9f8726e462a12a4feb06bd8801e751e4");

      (* RFC 7693 BLAKE2b & BLAKE2s *)
      check ("BLAKE2 meta",
             Blake2b.name = "BLAKE2b" andalso Blake2b.maxOutLen = 64 andalso Blake2b.maxKeyLen = 64 andalso Blake2b.blockSize = 128
             andalso Blake2s.name = "BLAKE2s" andalso Blake2s.maxOutLen = 32 andalso Blake2s.maxKeyLen = 32 andalso Blake2s.blockSize = 64);
      check ("BLAKE2b-512 abc",
             Blake2b512.digestHex (Byte.stringToBytes "abc")
             = "ba80a53f981c4d0d6a2797b69f12f6e94c212f14685ac4b74b12bb6fdbffa2d17d87c5392aab792dc252d5de4533cc9518d38aa8dbf1925ab92386edd4009923");
      check ("BLAKE2b-256 empty",
             Hex.encode (Blake2b256.digestString "")
             = "0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8");
      check ("BLAKE2s-256 abc",
             Blake2s256.digestHex (Byte.stringToBytes "abc")
             = "508c5e8c327c14e2e1a72ba34eeb452f37458b209ed63a294d999b4c86675982");
      check ("BLAKE2b chunked & hex parity",
             Blake2b512.finish (Blake2b512.update (Blake2b512.updateString (Blake2b512.empty, times (200, "a")), Byte.stringToBytes (times (150, "b"))))
             = Blake2b512.digest (Byte.stringToBytes (times (200, "a") ^ times (150, "b")))
             andalso Blake2b.digestHex {outLen = 32, key = Byte.stringToBytes "k", data = Byte.stringToBytes "abc"}
                     = Blake2b.finishHex (Blake2b.updateString (Blake2b.init {outLen = 32, key = Byte.stringToBytes "k"}, "abc"))
             andalso Blake2s.digest {outLen = 16, key = Byte.stringToBytes "k", data = Byte.stringToBytes "abc"}
                     = Blake2s.finish (Blake2s.updateSlice (Blake2s.init {outLen = 16, key = Byte.stringToBytes "k"}, Word8VectorSlice.full (Byte.stringToBytes "abc")))
             andalso Blake2s.digestHex {outLen = 32, key = Word8Vector.fromList [], data = Byte.stringToBytes "abc"}
                     = Blake2s256.digestHex (Byte.stringToBytes "abc"));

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

  fun paddingBoundaries () =
    let
      fun sha224 s = Sha224.digestHex (Byte.stringToBytes s)
    in
      (* SHA-1 64-byte block boundaries *)
      check ("SHA-1 55", sha1 (times (55, "a")) = "c1c8bbdc22796e28c0e15163d20899b65621d65a");
      check ("SHA-1 56", sha1 (times (56, "a")) = "c2db330f6083854c99d4b5bfb6e8f29f201be699");
      check ("SHA-1 63", sha1 (times (63, "a")) = "03f09f5b158a7a8cdad920bddc29b81c18a551f5");
      check ("SHA-1 64", sha1 (times (64, "a")) = "0098ba824b5c16427bd7a1122a5a442a25ec644d");
      check ("SHA-1 65", sha1 (times (65, "a")) = "11655326c708d70319be2610e8a57d9a5b959d3b");
      check ("SHA-1 119", sha1 (times (119, "a")) = "ee971065aaa017e0632a8ca6c77bb3bf8b1dfc56");
      check ("SHA-1 120", sha1 (times (120, "a")) = "f34c1488385346a55709ba056ddd08280dd4c6d6");
      (* SHA-224 64-byte block boundaries *)
      check ("SHA-224 55", sha224 (times (55, "a")) = "fb0bd626a70c28541dfa781bb5cc4d7d7f56622a58f01a0b1ddd646f");
      check ("SHA-224 56", sha224 (times (56, "a")) = "d40854fc9caf172067136f2e29e1380b14626bf6f0dd06779f820dcd");
      check ("SHA-224 63", sha224 (times (63, "a")) = "1d4e051f4d6fed2a63fd2421e65834cec00d64456553de3496ae8b1d");
      check ("SHA-224 64", sha224 (times (64, "a")) = "a88cd5cde6d6fe9136a4e58b49167461ea95d388ca2bdb7afdc3cbf4");
      check ("SHA-224 65", sha224 (times (65, "a")) = "ff8716f600af42959d0efb52e1f21b01bb328733009344d511c299fb");
      check ("SHA-224 119", sha224 (times (119, "a")) = "e000e6709d26667b631faa7fc1bd404eb4774003c5fb4f51a0184875");
      check ("SHA-224 120", sha224 (times (120, "a")) = "66924e30a9929327e7a6cf03747397226ed2efc180ebe3dea7132a79");
      check ("SHA-224 128", sha224 (times (128, "a")) = "39873a2441c56608137850f4c54dde157710b9a2b83c8bdc756dd643");
      (* SHA-256 64-byte block boundaries *)
      check ("SHA-256 55", sha (times (55, "a")) = "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318");
      check ("SHA-256 56", sha (times (56, "a")) = "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a");
      check ("SHA-256 63", sha (times (63, "a")) = "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34");
      check ("SHA-256 64", sha (times (64, "a")) = "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb");
      check ("SHA-256 65", sha (times (65, "a")) = "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0");
      check ("SHA-256 119", sha (times (119, "a")) = "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb");
      check ("SHA-256 120", sha (times (120, "a")) = "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c");
      check ("SHA-256 128", sha (times (128, "a")) = "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e");
      (* SHA-384 128-byte block boundaries *)
      check ("SHA-384 111", sha384 (times (111, "a")) = "3c37955051cb5c3026f94d551d5b5e2ac38d572ae4e07172085fed81f8466b8f90dc23a8ffcdea0b8d8e58e8fdacc80a");
      check ("SHA-384 112", sha384 (times (112, "a")) = "187d4e07cb306103c69967bf544d0dfbe9042577599c73c330abc0cb64c61236d5ed565ee19119d8c31779a38f791fcd");
      check ("SHA-384 127", sha384 (times (127, "a")) = "9bd06b1763c2cf7aef40e795dc65bc96d59c41b537f3ad72ebdefd485476b5717c1aeb37c327fe9c1831b12b9efd08ae");
      check ("SHA-384 129", sha384 (times (129, "a")) = "39b6f5a7b0e781dbc419f72e49b30eaac10f2c98c4403bc610da31067fd1b48f324138c8615d2b496d08d73d5e865326");
      check ("SHA-384 239", sha384 (times (239, "a")) = "e247c35f4bc1aa38026f8880c8c97305545d00d3f859e00c57d1c1f0a176b3c6b749c4eb081f08bd0fba500969cd056a");
      check ("SHA-384 240", sha384 (times (240, "a")) = "4d86957beab348a29180f02d02564ac1d32f5b4c217ece2b038f7c184f0cafc8c8e438eb82aa03796170e0a7ce8c0675");
      check ("SHA-384 256", sha384 (times (256, "a")) = "ee89d91a5f594f72052c561e5c2458280439eaa77cc1352e27893931c6d9ce5d869fb8a024358c460adc1af9f4fe5b4a");
      (* SHA-512 128-byte block boundaries *)
      check ("SHA-512 111", sha512 (times (111, "a")) = "fa9121c7b32b9e01733d034cfc78cbf67f926c7ed83e82200ef86818196921760b4beff48404df811b953828274461673c68d04e297b0eb7b2b4d60fc6b566a2");
      check ("SHA-512 112", sha512 (times (112, "a")) = "c01d080efd492776a1c43bd23dd99d0a2e626d481e16782e75d54c2503b5dc32bd05f0f1ba33e568b88fd2d970929b719ecbb152f58f130a407c8830604b70ca");
      check ("SHA-512 127", sha512 (times (127, "a")) = "828613968b501dc00a97e08c73b118aa8876c26b8aac93df128502ab360f91bab50a51e088769a5c1eff4782ace147dce3642554199876374291f5d921629502");
      check ("SHA-512 129", sha512 (times (129, "a")) = "4f681e0bd53cda4b5a2041cc8a06f2eabde44fb16c951fbd5b87702f07aeab611565b19c47fde30587177ebb852e3971bbd8d3fd30da18d71037dfbd98420429");
      check ("SHA-512 239", sha512 (times (239, "a")) = "52c853cb8d907f3d4d6b889beb027985d7c273486d75f8baf26f80d24e90c74c6c3de3e22131582380a7d14d43f2941a31385439cd6ddc469f628015e50bf286");
      check ("SHA-512 240", sha512 (times (240, "a")) = "4c296d90c61052a62ffb1dd196f1b7b09373b1f93e71836baebf89690546b7595684dbe9467a8e484fa0d1094272b4344a7c24f5fee8daedeb0bf549c985ab5f");
      check ("SHA-512 256", sha512 (times (256, "a")) = "6a9169eb662f136d87374070e8828b3e615a7eca32a89446e9225b02832709be095e635c824a2bb70213ba2ea0ababac0809827843992c851903b7ac0c136699")
    end

  fun sha3AndShakeBoundaries () =
    let
      fun s224 n = Sha3_224.digestHex (Byte.stringToBytes (times (n, "a")))
      fun s256 n = Sha3_256.digestHex (Byte.stringToBytes (times (n, "a")))
      fun s384 n = Sha3_384.digestHex (Byte.stringToBytes (times (n, "a")))
      fun s512 n = Sha3_512.digestHex (Byte.stringToBytes (times (n, "a")))
      fun k128Hash (mLen, outLen) = Sha256.digestHex (Shake128.hashBytes (Byte.stringToBytes (times (mLen, "a")), outLen))
      fun k256Hash (mLen, outLen) = Sha256.digestHex (Shake256.hashBytes (Byte.stringToBytes (times (mLen, "a")), outLen))
      val st1 = Shake256.absorb (Shake256.empty, times (70, "a"))
      val sl2 = Word8VectorSlice.slice (Byte.stringToBytes ("ZZ" ^ times (71, "a") ^ "YY"), 2, SOME 71)
      val st2 = Shake256.absorbSlice (st1, sl2)
    in
      (* SHA3-224 rate=144, including rate-1 single-byte pad10*1 collision *)
      check ("SHA3-224 1", s224 1 = "9e86ff69557ca95f405f081269685b38e3a819b309ee942f482b6a8b");
      check ("SHA3-224 143", s224 143 = "73b1b22b54f515f626a6abdde6af25cd4801dc6e9dc7fa3f77e1c122");
      check ("SHA3-224 144", s224 144 = "f9019111996dcf160e284e320fd6d8825cabcd41a5ffdc4c5e9d64b6");
      check ("SHA3-224 145", s224 145 = "7f0521c84aeacc8a46aba17171acbdd22522509a71c663257fbdee0e");
      check ("SHA3-224 287", s224 287 = "68f7e02cfc889be847b01fed97dd3ab512e75d067b15a76f358e77df");
      check ("SHA3-224 288", s224 288 = "da3443b7def69a88f105249a0f6cff48e4b94fd4871c9c458405829c");
      (* SHA3-256 rate=136 *)
      check ("SHA3-256 1", s256 1 = "80084bf2fba02475726feb2cab2d8215eab14bc6bdd8bfb2c8151257032ecd8b");
      check ("SHA3-256 135", s256 135 = "8094bb53c44cfb1e67b7c30447f9a1c33696d2463ecc1d9c92538913392843c9");
      check ("SHA3-256 136", s256 136 = "3fc5559f14db8e453a0a3091edbd2bc25e11528d81c66fa570a4efdcc2695ee1");
      check ("SHA3-256 137", s256 137 = "f8d6846cedd2ccfadf15c5879ef95af724d799eed7391fb1c91f95344e738614");
      check ("SHA3-256 271", s256 271 = "e79e5c6fef1bb5fdea2717ca27e88399e9b64699d1b3eb8e30f314fa055214e8");
      check ("SHA3-256 272", s256 272 = "a490357b9b3fb39d0a89a117734e5b020b1f33c7bf3fa3575c396425432003d3");
      (* SHA3-384 rate=104 *)
      check ("SHA3-384 0", s384 0 = "0c63a75b845e4f7d01107d852e4c2485c51a50aaaa94fc61995e71bbee983a2ac3713831264adb47fb6bd1e058d5f004");
      check ("SHA3-384 103", s384 103 = "af61fb4fd1c6afe80857fcba888318a0a1426635b4509f09707e3787630bdb621655ffa54f5884088ccc000f81436414");
      check ("SHA3-384 104", s384 104 = "3a4f3b6284e571238884e95655e8c8a60e068e4059a9734abc08823a900d161592860243f00619ae699a29092ed91a16");
      check ("SHA3-384 105", s384 105 = "cb73ab2f8f5fbb13f0e115a7062ba1644aa16534aa80d076ef27f8550deb900d89bdfa169b45073223acadb6001204d3");
      check ("SHA3-384 207", s384 207 = "17c621a1bbaef3d24eb14b680a42225c5c56b7e27e562eb74eda1e1fc4d9714540dc59f8e322797574014fb42545f2aa");
      check ("SHA3-384 208", s384 208 = "05480f3d469c7859f5e04d3a97d8e00ceddbc1400da0bcacf427f39de104298c67a2bb5ddc988c93002f288b6324b481");
      (* SHA3-512 rate=72 *)
      check ("SHA3-512 0", s512 0 = "a69f73cca23a9ac5c8b567dc185a756e97c982164fe25859e0d1dcc1475c80a615b2123af1f5f94c11e3e9402c3ac558f500199d95b6d3e301758586281dcd26");
      check ("SHA3-512 71", s512 71 = "070faf98d2a8fddf8ed886408744dc06456096c2e045f26f3c7b010530e6bbb3db535a54d636856f4e0e1e982461cb9a7e8e57ff8895cff1619af9f0e486e28c");
      check ("SHA3-512 72", s512 72 = "a8ae722a78e10cbbc413886c02eb5b369a03f6560084aff566bd597bb7ad8c1ccd86e81296852359bf2faddb5153c0a7445722987875e74287adac21adebe952");
      check ("SHA3-512 73", s512 73 = "23e6a8815f8201dbbf6a5463be8dcadb1acea9df5f8998954e59ac9565cf6d29b17aa27a5e8b0fc06343db6122d6e544d27583ddc78504d08203217e7e65b6bd");
      check ("SHA3-512 143", s512 143 = "1dfc536c0ef79e004ec6f18e3b24fd6c4c3076556424ef369e8734312d6594ff9b92a8f02d2980ab51c191a9cc3cf47d06265e81d306d4098cdf2b6bada1db27");
      check ("SHA3-512 144", s512 144 = "446cd4d7ba19510dcc776b21045bc68d424b5b840e14685e149bb238b5f473c0356b69e04f0f5785eefce20ff09e678b080d8aac64568c5edf001cd32b2ed7a8");
      (* SHAKE128 & SHAKE256 zero, 1-byte, rate-1, rate, and multi-block squeeze *)
      check ("SHAKE128 out=0", Word8Vector.length (Shake128.squeeze (Shake128.empty, 0)) = 0);
      check ("SHAKE128 out=1", Hex.encode (Shake128.hashBytes (Byte.stringToBytes "", 1)) = "7f");
      check ("SHAKE128 msg=167 out=32", k128Hash (167, 32) = "2e3b511b3c3018446a281f94c038adbea8571d6edc8fbded69a7c47fcd98877e");
      check ("SHAKE128 msg=168 out=32", k128Hash (168, 32) = "9865764d8f4626902cd9f7046d9c6046e2556a3421fcf3e9a146796446dea792");
      check ("SHAKE128 multi-block squeeze 200", k128Hash (3, 200) = "bc9760cef45dbbde9192dc682684ac8d601a9e420058e34aa36b2a5a97e22319");
      check ("SHAKE128 multi-block absorb+squeeze", k128Hash (173, 353) = "4db6e3ab8986d0e1f25e0d55452d42251c2e2b4d54948f264129af1a336ed9e2");
      check ("SHAKE256 out=0", Word8Vector.length (Shake256.squeeze (Shake256.empty, 0)) = 0);
      check ("SHAKE256 out=1", Hex.encode (Shake256.hashBytes (Byte.stringToBytes "", 1)) = "46");
      check ("SHAKE256 msg=135 out=32", k256Hash (135, 32) = "b039d19030a204440e80a915a280f155779ca79a0317fd50b55b90d43fb8f2f8");
      check ("SHAKE256 msg=136 out=32", k256Hash (136, 32) = "9c4dc2bd5b1b258432633bff3993bca4aa3204c75a1a0cff0bb962a92de3ef51");
      check ("SHAKE256 multi-block squeeze 168", k256Hash (3, 168) = "3b3f2f1bfdf909b71728424fd39b5f83076815fa5e3e9a78baf37c2978f98b25");
      check ("SHAKE256 multi-block absorb+squeeze", k256Hash (141, 289) = "941f657799493f230a243f7bec14edc42daa6b408e1ab2e0b0aef8af8c134bee");
      check ("SHAKE256 streaming slice & snapshot",
             Sha256.digestHex (Shake256.squeeze (st2, 289)) = "941f657799493f230a243f7bec14edc42daa6b408e1ab2e0b0aef8af8c134bee"
             andalso Shake256.squeeze (st1, 32) = Shake256.hashBytes (Byte.stringToBytes (times (70, "a")), 32))
    end

  fun blake2VectorsAndStreaming () =
    let
      val emptyV = Word8Vector.fromList []
      fun b2b (out, k, d) = Blake2b.digestHex {outLen = out, key = k, data = d}
      fun b2s (out, k, d) = Blake2s.digestHex {outLen = out, key = k, data = d}
      val key64 = Word8Vector.tabulate (64, Word8.fromInt)
      val key32 = Word8Vector.tabulate (32, Word8.fromInt)
      val sk = Byte.stringToBytes "secret-key"
      val tagB = Blake2b.digest {outLen = 32, key = sk, data = Byte.stringToBytes (times (129, "a"))}
      val badTagB = Word8Vector.update (tagB, 31, Word8.xorb (Word8Vector.sub (tagB, 31), 0w1))
      val tagS = Blake2s.digest {outLen = 32, key = sk, data = Byte.stringToBytes (times (65, "a"))}
      val badTagS = Word8Vector.update (tagS, 0, Word8.xorb (Word8Vector.sub (tagS, 0), 0w1))
      val b2bCtx1 = Blake2b.updateString (Blake2b.init {outLen = 64, key = emptyV}, times (128, "a"))
      val b2bCtx2 = Blake2b.updateSlice (b2bCtx1, Word8VectorSlice.slice (Byte.stringToBytes ("XX" ^ times (128, "a") ^ "YY"), 2, SOME 128))
      val b2bKeyCtx1 = Blake2b.updateString (Blake2b.init {outLen = 32, key = sk}, times (128, "a"))
      val b2bKeyCtx2 = Blake2b.updateString (b2bKeyCtx1, "a")
      val b2sCtx1 = Blake2s.updateString (Blake2s.init {outLen = 32, key = emptyV}, times (64, "a"))
      val b2sCtx2 = Blake2s.updateSlice (b2sCtx1, Word8VectorSlice.slice (Byte.stringToBytes ("XX" ^ times (64, "a") ^ "YY"), 2, SOME 64))
    in
      check ("BLAKE2b empty 64", b2b (64, emptyV, emptyV) = "786a02f742015903c6c6fd852552d272912f4740e15847618a86e217f71f5419d25e1031afee585313896444934eb04b903a685b1448b755d56f701afe9be2ce");
      check ("BLAKE2b 1B out=1", b2b (1, emptyV, Byte.stringToBytes "a") = "de");
      check ("BLAKE2b 127B", b2b (32, emptyV, Byte.stringToBytes (times (127, "a"))) = "59e2f1aba240f20aa591016f5ef429990bc9c2131dcd0d30f0ffd75ed18f317d");
      check ("BLAKE2b 128B", b2b (32, emptyV, Byte.stringToBytes (times (128, "a"))) = "ae2aa48507885c4c950fb809b2076f959cde9f8ea6da260d9a3587df33dac450");
      check ("BLAKE2b 129B", b2b (32, emptyV, Byte.stringToBytes (times (129, "a"))) = "2f64744a6de0d2c0b56e64cf6e29a5aaa255010d415d51c75ccc82f73dccd865");
      check ("BLAKE2b 256B", b2b (64, emptyV, Byte.stringToBytes (times (256, "a"))) = "0eee13d0c73a2710c5015a8b4be0a16120bb88f826b662951ffe4b3b81441cfdce1f712c58e237dba72a0dad7f9c86b9745ea0b4b3b850ff3a260fb7df9d3e81");
      check ("BLAKE2b keyed empty", b2b (32, sk, emptyV) = "6890f20bb4aae00c40d0af8f0fadccc4f4bfb6cca14e2540e8dfad28e816c5ef");
      check ("BLAKE2b keyed 1B", b2b (32, sk, Byte.stringToBytes "x") = "1e62725e307867673542ef52aa1de92ded78c9c2c47ffae4a82b2165b043dafa");
      check ("BLAKE2b keyed 128B", b2b (32, sk, Byte.stringToBytes (times (128, "a"))) = "1ca6f9ac921fb26db7375b222fa0b5024dcb41bfc6f41f0e69532d0af4ae4952");
      check ("BLAKE2b keyed 129B", b2b (32, sk, Byte.stringToBytes (times (129, "a"))) = "23821d8c0e17d6d9fa5b2694278f45edce538fedf1c07b2f39fac313c257534a");
      check ("BLAKE2b maxKey empty", b2b (64, key64, emptyV) = "10ebb67700b1868efb4417987acf4690ae9d972fb7a590c2f02871799aaa4786b5e996e8f0f4eb981fc214b005f42d2ff4233499391653df7aefcbc13fc51568");
      check ("BLAKE2b maxKey abc", b2b (16, key64, Byte.stringToBytes "abc") = "a9f9ff5c38d7eda4899ab27d41b93372");
      check ("BLAKE2s empty 32", b2s (32, emptyV, emptyV) = "69217a3079908094e11121d042354a7c1f55b6482ca1a51e1b250dfd1ed0eef9");
      check ("BLAKE2s 1B out=1", b2s (1, emptyV, Byte.stringToBytes "a") = "03");
      check ("BLAKE2s 63B", b2s (32, emptyV, Byte.stringToBytes (times (63, "a"))) = "9a4267618070af968ff2a0fdaecc62b5c15ab91cb4a56424ba9fcad20aab417c");
      check ("BLAKE2s 64B", b2s (32, emptyV, Byte.stringToBytes (times (64, "a"))) = "651d2f5f20952eacaea2fba2f2af2bcd633e511ea2d2e4c9ae2ac0d9ffb7b252");
      check ("BLAKE2s 65B", b2s (32, emptyV, Byte.stringToBytes (times (65, "a"))) = "045f8ae18932119bd051ac7ba5c73db59892055fad5c32f82d79a6543d92a497");
      check ("BLAKE2s 128B", b2s (32, emptyV, Byte.stringToBytes (times (128, "a"))) = "3ac477e27353f9019b81694afe60c8049403784f91a58288428ea318bfa82809");
      check ("BLAKE2s keyed empty", b2s (16, sk, emptyV) = "8266415269e828444661f6e06edc735e");
      check ("BLAKE2s keyed 1B", b2s (16, sk, Byte.stringToBytes "x") = "dabdeb622451ced88296b890972c8623");
      check ("BLAKE2s keyed 64B", b2s (32, sk, Byte.stringToBytes (times (64, "a"))) = "155b07d9212224ce16a41fc7d343338cf41b87c69e7f11cfee80c9a1874c87ca");
      check ("BLAKE2s keyed 65B", b2s (32, sk, Byte.stringToBytes (times (65, "a"))) = "f63d65851af316b7129f2d643fb13dca2f3525ac82071367f0a87e69bac88689");
      check ("BLAKE2s maxKey empty", b2s (32, key32, emptyV) = "48a8997da407876b3d79c0d92325ad3b89cbb754d86ab71aee047ad345fd2c49");
      check ("BLAKE2s maxKey abc", b2s (20, key32, Byte.stringToBytes "abc") = "3a2bef77b62bbf673ccf403ad0f8d2110e3147b9");
      check ("BLAKE2b exact-block streaming & immutability",
             Blake2b.finishHex b2bCtx2 = b2b (64, emptyV, Byte.stringToBytes (times (256, "a")))
             andalso Blake2b.finishHex b2bCtx1 = b2b (64, emptyV, Byte.stringToBytes (times (128, "a")))
             andalso Blake2b.finishHex b2bKeyCtx1 = "1ca6f9ac921fb26db7375b222fa0b5024dcb41bfc6f41f0e69532d0af4ae4952"
             andalso Blake2b.finishHex b2bKeyCtx2 = "23821d8c0e17d6d9fa5b2694278f45edce538fedf1c07b2f39fac313c257534a");
      check ("BLAKE2s exact-block streaming & immutability",
             Blake2s.finishHex b2sCtx2 = "3ac477e27353f9019b81694afe60c8049403784f91a58288428ea318bfa82809"
             andalso Blake2s.finishHex b2sCtx1 = "651d2f5f20952eacaea2fba2f2af2bcd633e511ea2d2e4c9ae2ac0d9ffb7b252");
      check ("BLAKE2b.verify",
             Blake2b.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (129, "a")), tag = tagB}
             andalso not (Blake2b.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (129, "a")), tag = badTagB})
             andalso not (Blake2b.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (129, "a")), tag = emptyV}));
      check ("BLAKE2s.verify",
             Blake2s.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (65, "a")), tag = tagS}
             andalso not (Blake2s.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (65, "a")), tag = badTagS})
             andalso not (Blake2s.verify {outLen = 32, key = sk, data = Byte.stringToBytes (times (65, "a")), tag = emptyV}))
    end

  fun hmacAllAndVerify () =
    let
      val msg = Byte.stringToBytes "The quick brown fox jumps over the lazy dog"
      fun k n = Byte.stringToBytes (times (n, "k"))
      fun h224 n = HmacSha224.macHex {key = k n, message = msg}
      fun h3_256 n = HmacSha3_256.macHex {key = k n, message = msg}
      fun h3_512 n = HmacSha3_512.macHex {key = k n, message = msg}
      val tag256 = HmacSha256.mac {key = k 64, message = msg}
      val badFirst = Word8Vector.update (tag256, 0, Word8.xorb (Word8Vector.sub (tag256, 0), 0w1))
      val badLast = Word8Vector.update (tag256, 31, Word8.xorb (Word8Vector.sub (tag256, 31), 0w1))
      val shortTag = Word8VectorSlice.vector (Word8VectorSlice.slice (tag256, 0, SOME 31))
      val longTag = Word8Vector.concat [tag256, Word8Vector.fromList [0w0]]
    in
      check ("HMAC-MD5 key edges",
             HmacMd5.macHex {key = k 0, message = msg} = "ad262969c53bc16032f160081c4a07a0"
             andalso HmacMd5.macHex {key = k 63, message = msg} = "27e6e7f0c88a747209854c58ab6fb92d"
             andalso HmacMd5.macHex {key = k 64, message = msg} = "0982a8d9e739753398bfef0a5d090ce7"
             andalso HmacMd5.macHex {key = k 65, message = msg} = "41f33c98fada410aef73605f26d22dc9");
      check ("HMAC-SHA1 key edges",
             HmacSha1.macHex {key = k 0, message = msg} = "2ba7f707ad5f187c412de3106583c3111d668de8"
             andalso HmacSha1.macHex {key = k 63, message = msg} = "c857d4b3b81bb6cb7b54ff749a1226c4273c28fa"
             andalso HmacSha1.macHex {key = k 64, message = msg} = "e18e57f7347ebf73fae7f230c1f08f2700c9cea6"
             andalso HmacSha1.macHex {key = k 65, message = msg} = "b4c7819e92695aeba571b9cf8c4d4cabbe292091");
      check ("HMAC-SHA224 key edges",
             h224 0 = "7db2472a551b5d5586c194a94863b6277e4bf1266ff6334b8c1d52dd"
             andalso h224 63 = "a5e39559ad1cad4b9dc57d225ca986953cc43032e790e2e9f2794c3f"
             andalso h224 64 = "76eee2b8788707facd37a85c8c487e3e16b16b6f441a5d63a5271c2d"
             andalso h224 65 = "dbe7757c47ed8fc5b0aed3aa97a5f006eaa928d002be36738ed35cbf");
      check ("HMAC-SHA256 key edges",
             HmacSha256.macHex {key = k 0, message = msg} = "fb011e6154a19b9a4c767373c305275a5a69e8b68b0b4c9200c383dced19a416"
             andalso HmacSha256.macHex {key = k 63, message = msg} = "c38bde08615e22a62619ac0f859c5b95577aa9ea8d0214c1ff3d2c23526feaae"
             andalso HmacSha256.macHex {key = k 64, message = msg} = "bbbf90167fe46c7a3fa5b549325ad6428715eae339737730860fcea2c3f43d5c"
             andalso HmacSha256.macHex {key = k 65, message = msg} = "63f1ed5027bf6810091903c27a414315327d40360d0e4c3086c4b303c19efd60");
      check ("HMAC-SHA384 key edges",
             HmacSha384.macHex {key = k 0, message = msg} = "0a3d8f99afb726f97d32cc513f3a5ad51246984fd3e916cefb82fc7967ee42eae547cd88aefd84493d2585e55906e1b0"
             andalso HmacSha384.macHex {key = k 127, message = msg} = "209222741804637ad3dfc3b3c86e29cdc72948b763091d0bd6dcfea8015938dca60aba6ed5cd172876e43ea92b850f89"
             andalso HmacSha384.macHex {key = k 128, message = msg} = "2c4a12dc3817fa49688ab4d85fdd35420610592f0fc82f1c28e3c55edbdc05793adab31888e5846724a86648ae1cd73f"
             andalso HmacSha384.macHex {key = k 129, message = msg} = "d35043cb352a7e6a6823b5a3f6152a689fa399d26f010fed61cf3959e99951d37b1ddc0b74333603f7a1579fb6af7417");
      check ("HMAC-SHA512 key edges",
             HmacSha512.macHex {key = k 0, message = msg} = "1de78322e11d7f8f1035c12740f2b902353f6f4ac4233ae455baccdf9f37791566e790d5c7682aad5d3ceca2feff4d3f3fdfd9a140c82a66324e9442b8af71b6"
             andalso HmacSha512.macHex {key = k 127, message = msg} = "bb8cea3110b9c928f82a9b3d1f090ddde0413a6f35733b6ec70b3060049b5fc271864d080c2957a8650e97dbba1e1579d4ef418b8563cbc067c397590171e587"
             andalso HmacSha512.macHex {key = k 128, message = msg} = "d4835efaf497c0d1fe88eb16df0e805fd68ae5adb623d08b5cea86fd57d7df59cdfe1c7092c4c3629d5a63c0d13a6e1b25cd24c937b10013dd059f05e7a639f9"
             andalso HmacSha512.macHex {key = k 129, message = msg} = "f2bb6096e4943b16dee1bbbfa806aafc2f4d032320f1a9e35bca25d143391b54c22d6b38e6551a213949b5e9b0e618c244803737433593138b7ab7ff5c57726e");
      check ("HMAC-SHA3-256 key edges",
             h3_256 0 = "8c66a596ba2a46a591f5775e90688092dc593f40f9764f59e31870cf2681857b"
             andalso h3_256 135 = "919ccc65d7c4211f54d1922eba1251674a52928d4576df0906f9acc4a0ca5cc6"
             andalso h3_256 136 = "7313195635e75965505962bef5ca163191a65d0f59101ec630a6ccb411297f66"
             andalso h3_256 137 = "1fd45893464778575beb8f3df181f1df02489f2297273ddbd423987461a2e451");
      check ("HMAC-SHA3-512 key edges",
             h3_512 0 = "8a904f5e32ddc346a4f84a6dd2d58d59b68efbed54fc4cf8ff021f1082357e0cce70d3a50b3cab5a87c417785874c6ab0a1fc09e4e128ba648074bc020fa4ffc"
             andalso h3_512 71 = "c5dbb47ced43d96f820c2905af63669aa7d6e320693b027c9cdd64fee6ed07b9c50bb40cdda4c4ead2fe55ba90fa509ecf8cd5a2c1a71832a292a99f9bddf4a9"
             andalso h3_512 72 = "29a5b642cff26e22c16dabf3cbbb71348f90948e8fd5ad336a4ffdbcdb6f6acad7b4d6f445cbf69a56486971a790aef1e7cba9fc8e6e376ca12dae289e0c6d1e"
             andalso h3_512 73 = "5330b8619e6790fbf3003bf7b100e7b9bd64040c56ab1c8ed549ef83b3c54d47a2d6b31944c363d57945ad3cc7939dc2dfe55680c2df2b72932be5750b21675f");
      check ("HMAC.verify constant-time",
             HmacSha256.verify {key = k 64, message = msg, tag = tag256}
             andalso not (HmacSha256.verify {key = k 64, message = msg, tag = badFirst})
             andalso not (HmacSha256.verify {key = k 64, message = msg, tag = badLast})
             andalso not (HmacSha256.verify {key = k 64, message = msg, tag = shortTag})
             andalso not (HmacSha256.verify {key = k 64, message = msg, tag = longTag})
             andalso not (HmacSha256.verify {key = k 64, message = msg, tag = Word8Vector.fromList []}))
    end

  fun hkdfAndPbkdf2Extended () =
    let
      val emptyV = Word8Vector.fromList []
      fun hexV v = Hex.encode v
      fun raisesSize f = (ignore (f ()); false) handle Size => true | _ => false
      val ikm2 = Word8Vector.tabulate (80, Word8.fromInt)
      val salt2 = Word8Vector.tabulate (80, fn i => Word8.fromInt (0x60 + i))
      val info2 = Word8Vector.tabulate (80, fn i => Word8.fromInt (0xb0 + i))
      val prk2 = HkdfSha256.extract {salt = salt2, ikm = ikm2}
      val okm2 = HkdfSha256.expand {prk = prk2, info = info2, length = 82}
      val ikm4 = Word8Vector.tabulate (11, fn _ => 0wx0b)
      val salt4 = Word8Vector.tabulate (13, Word8.fromInt)
      val info4 = Word8Vector.tabulate (10, fn i => Word8.fromInt (0xf0 + i))
      val prk4 = HkdfSha1.extract {salt = salt4, ikm = ikm4}
      val okm4 = HkdfSha1.expand {prk = prk4, info = info4, length = 42}
      val ikm7 = Word8Vector.tabulate (22, fn _ => 0wx0c)
      val prk7 = HkdfSha1.extract {salt = emptyV, ikm = ikm7}
      val okm7 = HkdfSha1.expand {prk = prk7, info = emptyV, length = 42}
      val prk384 = HkdfSha384.extract {salt = Byte.stringToBytes "salt", ikm = Byte.stringToBytes "ikm"}
      val okm384 = HkdfSha384.expand {prk = prk384, info = Byte.stringToBytes "info", length = 100}
      val prk512 = HkdfSha512.extract {salt = Byte.stringToBytes "salt", ikm = Byte.stringToBytes "ikm"}
      val okm512 = HkdfSha512.expand {prk = prk512, info = Byte.stringToBytes "info", length = 100}
      val prkMax = HkdfSha256.extract {salt = Byte.stringToBytes "s", ikm = Byte.stringToBytes "i"}
      val okmMax = HkdfSha256.expand {prk = prkMax, info = Byte.stringToBytes "inf", length = 255 * 32}
      val pbkdf2OverLimitOk =
        case Int.precision of
          SOME p =>
            if p > 40 then
              raisesSize (fn () => Pbkdf2Sha256.derive {
                password = Byte.stringToBytes "pw",
                salt = Byte.stringToBytes "s",
                iterations = 1,
                dkLen = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w38))})
            else true
        | NONE =>
            raisesSize (fn () => Pbkdf2Sha256.derive {
              password = Byte.stringToBytes "pw",
              salt = Byte.stringToBytes "s",
              iterations = 1,
              dkLen = IntInf.toInt (IntInf.<< (IntInf.fromInt 1, 0w38))})
    in
      check ("RFC 5869 TC2 PRK", hexV prk2 = "06a6b88c5853361a06104c9ceb35b45cef760014904671014a193f40c15fc244");
      check ("RFC 5869 TC2 OKM", hexV okm2 = "b11e398dc80327a1c8e7f78c596a49344f012eda2d4efad8a050cc4c19afa97c59045a99cac7827271cb41c65e590e09da3275600c2f09b8367793a9aca3db71cc30c58179ec3e87c14c01d5c1f3434f1d87");
      check ("RFC 5869 TC4 PRK", hexV prk4 = "9b6c18c432a7bf8f0e71c8eb88f4b30baa2ba243");
      check ("RFC 5869 TC4 OKM", hexV okm4 = "085a01ea1b10f36933068b56efa5ad81a4f14b822f5b091568a9cdd4f155fda2c22e422478d305f3f896");
      check ("RFC 5869 TC7 PRK", hexV prk7 = "2adccada18779e7c2077ad2eb19d3f3e731385dd");
      check ("RFC 5869 TC7 OKM", hexV okm7 = "2c91117204d745f3500d636a62f64f0ab3bae548aa53d423b0d1f27ebba6f5e5673a081d70cce7acfc48");
      check ("HKDF-SHA384 PRK/OKM",
             hexV prk384 = "d2be1d1d8a6a32a6e02ff57e1a1d79658aed17eac0a36729c8b1324e90a18fda759f02e3ee851fa84057188bd107f282"
             andalso hexV okm384 = "8a4904829f7acb5fe62bfbce3ed1a2d9428bdcba65d4db11e7471f3b7ab9eaffb058cfdad0c509f3ccd90685666fa8b2b2f6091d3ee2045886335d2ca8524330e16c90401b1abee7254ae0c6b5b131af1911199e43bcd263f5441c7f63e41578237236b6");
      check ("HKDF-SHA512 PRK/OKM",
             hexV prk512 = "56cc15664b2dcaa57ae910751a1c03a80768a7abb0d4bf491d99d7949bc2c3a77d423e8b8c91379f35b9966744d12fbb4440f42bbaa0159fc78cd635983cb506"
             andalso hexV okm512 = "f8666bd3fdd88840c947614272dd065c71c541b0de03ff738644dffc3facec646317f3819f453c7f0c4b4fb70680b07f020c3e26ce190895b104a4f8d4770f076ab726fd6ad78fc6cfd7a5faa507fb5f45a3b0594b286d665b4d31fe8b1325a2010263e3");
      check ("HKDF-SHA256 zero and max 255*HashLen",
             Word8Vector.length (HkdfSha256.expand {prk = prkMax, info = emptyV, length = 0}) = 0
             andalso Word8Vector.length okmMax = 255 * 32
             andalso Sha256.digestHex okmMax = "ff2ce78b514156839c91b438cd969ed677cc9fa56b0e851a007e9cfe729cd2ee");
      check ("PBKDF2-SHA384 c=1 dk=48",
             hexV (Pbkdf2Sha384.derive {password = Byte.stringToBytes "password", salt = Byte.stringToBytes "salt", iterations = 1, dkLen = 48})
             = "c0e14f06e49e32d73f9f52ddf1d0c5c7191609233631dadd76a567db42b78676b38fc800cc53ddb642f5c74442e62be4");
      check ("PBKDF2-SHA384 c=2 dk=60",
             hexV (Pbkdf2Sha384.derive {password = Byte.stringToBytes "password", salt = Byte.stringToBytes "salt", iterations = 2, dkLen = 60})
             = "54f775c6d790f21930459162fc535dbf04a939185127016a04176a0730c6f1f4fb48832ad1261baadd2cedd50814b1c806ad1bbf43ebdc9d047904bf");
      check ("PBKDF2-SHA256 empty pw/salt",
             hexV (Pbkdf2Sha256.derive {password = emptyV, salt = emptyV, iterations = 3, dkLen = 33})
             = "b372796454d37ac042a195b62eeb7cfed38ddd92f757e2fee04210df03ac1d2e60");
      check ("PBKDF2-SHA256 dk=1",
             hexV (Pbkdf2Sha256.derive {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "salt", iterations = 2, dkLen = 1}) = "06");
      check ("PBKDF2-SHA512 dk=70",
             hexV (Pbkdf2Sha512.derive {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "salt", iterations = 2, dkLen = 70})
             = "8816cc3aaf71373639c3415049b2b6572f8d2bad8d7641ff6402939df50db47aefea61bf81b34afa696ccc5d3fe6e55f98827522a407dc5acbcaa0a6023649a6392a0e58baab");
      check ("PBKDF2 RFC 8018 max dkLen check", pbkdf2OverLimitOk)
    end

  fun allHashesRandomStreaming () =
    let
      fun go (0, _) = true
        | go (n, g) =
            let
              val (len, g) = Random.int (0, 320) g
              val (cs, g) = List.foldl (fn (_, (acc, g)) => let val (b, g) = Random.int (0, 255) g in (Char.chr b :: acc, g) end)
                                       ([], g) (List.tabulate (len, fn i => i))
              val m = String.implode cs
              val bv = Byte.stringToBytes m
              val padded = Byte.stringToBytes ("HDR1234" ^ m ^ "TRL")
              fun cut (s, g) =
                if s = "" then ([], g)
                else
                  let
                    val (k, g) = Random.int (1, Int.min (size s, 140)) g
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
                        in step (rest, off + plen, upd (c, Word8VectorSlice.slice (padded, 7 + off, SOME plen))) end
                in
                  step (ps, 0, init)
                end
            in
              Sha1.finish (feedSlices (Sha1.updateSlice, Sha1.empty)) = Sha1.digest bv
              andalso Sha224.finish (feedSlices (Sha224.updateSlice, Sha224.empty)) = Sha224.digest bv
              andalso Sha384.finish (feedSlices (Sha384.updateSlice, Sha384.empty)) = Sha384.digest bv
              andalso Sha512.finish (feedSlices (Sha512.updateSlice, Sha512.empty)) = Sha512.digest bv
              andalso Sha3_256.finish (feedSlices (Sha3_256.updateSlice, Sha3_256.empty)) = Sha3_256.digest bv
              andalso Blake2b512.finish (feedSlices (Blake2b512.updateSlice, Blake2b512.empty)) = Blake2b512.digest bv
              andalso Blake2s256.finish (feedSlices (Blake2s256.updateSlice, Blake2s256.empty)) = Blake2s256.digest bv
              andalso go (n - 1, g)
            end
    in
      check ("all hashes random non-zero slice streaming", go (40, Random.fromSeed 0w2026))
    end

  val tests =
    Test.describe "digest"
      [Test.it "fips" fips, Test.it "sha1-sha384-sha512" sha1AndSha2,
       Test.it "pbkdf2" pbkdf2, Test.it "sha224-sha3-blake2-hkdf" sha224Sha3Blake2Hkdf,
       Test.it "rfc1321" rfc1321, Test.it "rfc4231" rfc4231,
       Test.it "rfc2202" rfc2202, Test.it "python" python, Test.it "pieces" pieces,
       Test.it "constant-time-and-hex" constantTimeAndHex,
       Test.it "hmac-streaming-and-bounds" hmacStreamingAndBounds,
       Test.it "padding-boundaries" paddingBoundaries,
       Test.it "sha3-shake-boundaries" sha3AndShakeBoundaries,
       Test.it "blake2-vectors-and-streaming" blake2VectorsAndStreaming,
       Test.it "hmac-all-and-verify" hmacAllAndVerify,
       Test.it "hkdf-and-pbkdf2-extended" hkdfAndPbkdf2Extended,
       Test.it "all-hashes-random-streaming" allHashesRandomStreaming]
end

structure DigestMain = Main (struct val name = "digest" val tests = DigestTest.tests end)
val () = DigestMain.main ()
