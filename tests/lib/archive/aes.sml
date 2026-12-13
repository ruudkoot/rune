(* libraries: test/unit binary *)
(* Unit tests for ArchiveAes (FIPS 197 Appendix B/C AES-128/192/256, NIST SP
   800-38A CBC, LE-CTR) and ArchiveIo.concatSources multi-volume I/O. *)
structure ArchiveAesAndConcatTests =
struct
  val check = Expect.that
  fun hx s = Byte.stringToBytes (Option.valOf (Hex.toBytes s))

  fun testFips197Vectors () =
    let
      (* FIPS 197 Appendix C.1 AES-128 *)
      val k128 = ArchiveAes.expandKey (hx "000102030405060708090a0b0c0d0e0f")
      val pt   = hx "00112233445566778899aabbccddeeff"
      val ct128 = hx "69c4e0d86a7b0430d8cdb78070b4c55a"
      (* FIPS 197 Appendix C.2 AES-192 *)
      val k192 = ArchiveAes.expandKey (hx "000102030405060708090a0b0c0d0e0f1011121314151617")
      val ct192 = hx "dda97ca4864cdfe06eaf70a0ec0d7191"
      (* FIPS 197 Appendix C.3 AES-256 *)
      val k256 = ArchiveAes.expandKey (hx "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
      val ct256 = hx "8ea2b7ca516745bfeafc49904b496089"
    in
      check ("FIPS 197 AES-128 encrypt", ArchiveAes.encryptBlock (k128, pt) = ct128);
      check ("FIPS 197 AES-128 decrypt", ArchiveAes.decryptBlock (k128, ct128) = pt);
      check ("FIPS 197 AES-192 encrypt", ArchiveAes.encryptBlock (k192, pt) = ct192);
      check ("FIPS 197 AES-192 decrypt", ArchiveAes.decryptBlock (k192, ct192) = pt);
      check ("FIPS 197 AES-256 encrypt", ArchiveAes.encryptBlock (k256, pt) = ct256);
      check ("FIPS 197 AES-256 decrypt", ArchiveAes.decryptBlock (k256, ct256) = pt)
    end

  fun testNistCbcAndCtr () =
    let
      (* NIST SP 800-38A F.2.5 CBC-AES256 *)
      val k = ArchiveAes.expandKey (hx "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4")
      val iv = hx "000102030405060708090a0b0c0d0e0f"
      val p1 = hx "6bc1bee22e409f96e93d7e117393172a"
      val p2 = hx "ae2d8a571e03ac9c9eb76fac45af8e51"
      val c1 = hx "f58c4c04d6e5f1ba779eabfb5f7bfbd6"
      val c2 = hx "9cfc4e967edb808d679f777bc6702c7d"
      val ct = ArchiveAes.cbcEncryptZeroPad {key = k, iv = iv, data = Word8Vector.concat [p1, p2]}
      val pt = ArchiveAes.cbcDecrypt {key = k, iv = iv, data = ct}
      (* Streaming CBC across 16-byte chunks *)
      val stD = ArchiveAes.newCbcState {key = k, iv = iv}
      val d1 = ArchiveAes.cbcDecryptBlocks (stD, Word8VectorSlice.full c1)
      val d2 = ArchiveAes.cbcDecryptBlocks (stD, Word8VectorSlice.full c2)
      (* Zero-pad partial block + LE-CTR roundtrip *)
      val msg = Byte.stringToBytes "7zAES zero-padded CBC message!"
      val ctPad = ArchiveAes.cbcEncryptZeroPad {key = k, iv = iv, data = msg}
      val ptPad = ArchiveAes.cbcDecrypt {key = k, iv = iv, data = ctPad}
      val ctrCt = ArchiveAes.ctrCryptLE {key = k, initialCounter = IntInf.fromInt 1, data = msg}
      val ctrPt = ArchiveAes.ctrCryptLE {key = k, initialCounter = IntInf.fromInt 1, data = ctrCt}
      (* Exact 16-byte-aligned CBC & ECB NIST SP 800-38A F.1.5 ECB-AES256 *)
      val ecbOut = ArchiveAes.ecbEncryptZeroPad {key = k, data = Word8Vector.concat [p1, p2]}
      val ecbExp = Word8Vector.concat [
        hx "f3eed1bdb5d2a03c064b5a7e3db181f8",
        hx "591ccb10d410ed26dc5ba74a31362870"
      ]
      val ecbDec = ArchiveAes.ecbDecrypt {key = k, data = ecbOut}
      val cbcExact = ArchiveAes.cbcEncrypt {key = k, iv = iv, data = Word8Vector.concat [p1, p2]}
      val cbcBadLen = (ignore (ArchiveAes.cbcEncrypt {key = k, iv = iv, data = Byte.stringToBytes "short"}); false)
                      handle ArchiveAes.AesError {code = "AES-BLOCK-LEN", ...} => true
      val ecbBadLen = (ignore (ArchiveAes.ecbDecrypt {key = k, data = Byte.stringToBytes "short"}); false)
                      handle ArchiveAes.AesError {code = "AES-BLOCK-LEN", ...} => true
    in
      check ("NIST CBC-AES256 encrypt", ct = Word8Vector.concat [c1, c2]);
      check ("NIST CBC-AES256 exact encrypt", cbcExact = Word8Vector.concat [c1, c2]);
      check ("NIST CBC-AES256 decrypt", pt = Word8Vector.concat [p1, p2]);
      check ("NIST ECB-AES256 encrypt", ecbOut = ecbExp);
      check ("NIST ECB-AES256 decrypt", ecbDec = Word8Vector.concat [p1, p2]);
      check ("CBC exact rejects unaligned", cbcBadLen);
      check ("ECB decrypt rejects unaligned", ecbBadLen);
      check ("streaming CBC decrypt", d1 = p1 andalso d2 = p2);
      check ("CBC zero-pad length 32 and prefix matches",
             Word8Vector.length ctPad = 32 andalso
             Word8VectorSlice.vector (Word8VectorSlice.slice (ptPad, 0, SOME (Word8Vector.length msg))) = msg);
      check ("LE-CTR roundtrip", ctrPt = msg andalso ctrCt <> msg)
    end

  fun testConcatSources () =
    let
      val s1 = ArchiveIo.fromBytes (Byte.stringToBytes "ABC")
      val s2 = ArchiveIo.fromBytes (Byte.stringToBytes "")
      val s3 = ArchiveIo.fromBytes (Byte.stringToBytes "DEFGH")
      val s4 = ArchiveIo.fromBytes (Byte.stringToBytes "IJ")
      val cat = ArchiveIo.concatSources [s1, s2, s3, s4]
    in
      check ("total size 10", ArchiveIo.size cat = IntInf.fromInt 10);
      check ("cross-boundary read 1..8",
             Byte.bytesToString (ArchiveIo.readExact (cat, IntInf.fromInt 1, 8)) = "BCDEFGHI");
      check ("full read",
             Byte.bytesToString (ArchiveIo.readExact (cat, IntInf.fromInt 0, 10)) = "ABCDEFGHIJ");
      check ("read past end clamps cleanly",
             Byte.bytesToString (ArchiveIo.readAt (cat, IntInf.fromInt 7, 10)) = "HIJ");
      ArchiveIo.closeSource cat
    end

  val tests =
    Test.describe "archive/aes" [
      Test.it "fips-197-aes-128-192-256" testFips197Vectors,
      Test.it "nist-cbc-and-le-ctr" testNistCbcAndCtr,
      Test.it "concat-sources-multivolume" testConcatSources
    ]
end

structure ArchiveAesMain = Main (struct val name = "archive/aes" val tests = ArchiveAesAndConcatTests.tests end)
val () = ArchiveAesMain.main ()
