(* LegacyCipher: Quarantined legacy symmetric ciphers (DES, 3DES-EDE-CBC,
   RC2-CBC, RC4, Blowfish-CFB/CBC) for legacy PKCS#12/PKCS#8/ODF interop
   (docs/plans/lib/pki.md, M2).

   Implements: LEGACY_CIPHER *)
structure LegacyCipher :> LEGACY_CIPHER =
struct
  fun fail (c, m) = raise CryptoError.CryptoError {code = c, message = m}

  (* ---- PKCS#7 8-byte block padding helpers ---- *)

  fun pkcs7Pad8 (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val p = 8 - (n mod 8)
      val pb = Word8.fromInt p
    in Word8Vector.tabulate (n + p, fn i => if i < n then Word8Vector.sub (data, i) else pb) end

  (* Constant-time PKCS#7 8-byte unpadding inspecting all 8 bytes of the final block *)
  fun pkcs7Unpad8 (pt : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length pt
      val () = if n = 0 orelse n mod 8 <> 0 then fail ("LEGACY-PAD", "invalid PKCS#7 padding") else ()
      val padByte = Word8Vector.sub (pt, n - 1)
      val padLen = Word8.toInt padByte
      val padW = Word32.fromInt padLen
      val validGe1 = ConstantTime.lessThanU32 (0w0, padW)
      val validLe8 = ConstantTime.lessThanU32 (padW, 0w9)
      val rangeOk = Word32.andb (validGe1, validLe8)
      fun checkAll (i, badAcc) =
        if i = 8 then badAcc
        else
          let
            val b = Word8Vector.sub (pt, n - 1 - i)
            val inPad = ConstantTime.lessThanU32 (Word32.fromInt i, padW)
            val diff = Word32.fromInt (Word8.toInt (Word8.xorb (b, padByte)))
            val mask = Word32.- (0w0, inPad)
          in checkAll (i + 1, Word32.orb (badAcc, Word32.andb (mask, diff))) end
      val bad = checkAll (0, 0w0)
      val ok = Word32.andb (rangeOk, Word32.fromInt (ConstantTime.isZeroInt (Word32.toInt bad)))
    in
      if ok = 0w1 then Word8VectorSlice.vector (Word8VectorSlice.slice (pt, 0, SOME (n - padLen)))
      else fail ("LEGACY-PAD", "invalid PKCS#7 padding")
    end

  fun getU64BE (v : Word8Vector.vector, off : int) : Word64.word =
    let fun b k = Word64.<< (Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + k))), Word.fromInt ((7 - k) * 8))
    in Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                   Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7))) end

  fun u64ToBytesBE (w : Word64.word) : Word8Vector.vector =
    Word8Vector.tabulate (8, fn i => Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((7 - i) * 8)), 0wxFF))))

  (* ---- FIPS 46-3 DES & Triple-DES (3DES-EDE) ---- *)

  val desIp = Vector.fromList [
    58,50,42,34,26,18,10,2, 60,52,44,36,28,20,12,4,
    62,54,46,38,30,22,14,6, 64,56,48,40,32,24,16,8,
    57,49,41,33,25,17,9,1,  59,51,43,35,27,19,11,3,
    61,53,45,37,29,21,13,5, 63,55,47,39,31,23,15,7]

  val desFp = Vector.fromList [
    40,8,48,16,56,24,64,32, 39,7,47,15,55,23,63,31,
    38,6,46,14,54,22,62,30, 37,5,45,13,53,21,61,29,
    36,4,44,12,52,20,60,28, 35,3,43,11,51,19,59,27,
    34,2,42,10,50,18,58,26, 33,1,41,9,49,17,57,25]

  val desE = Vector.fromList [
    32,1,2,3,4,5,    4,5,6,7,8,9,     8,9,10,11,12,13,  12,13,14,15,16,17,
    16,17,18,19,20,21, 20,21,22,23,24,25, 24,25,26,27,28,29, 28,29,30,31,32,1]

  val desP = Vector.fromList [
    16,7,20,21,29,12,28,17, 1,15,23,26,5,18,31,10,
    2,8,24,14,32,27,3,9,    19,13,30,6,22,11,4,25]

  val desPc1 = Vector.fromList [
    57,49,41,33,25,17,9,  1,58,50,42,34,26,18,
    10,2,59,51,43,35,27,  19,11,3,60,52,44,36,
    63,55,47,39,31,23,15, 7,62,54,46,38,30,22,
    14,6,61,53,45,37,29,  21,13,5,28,20,12,4]

  val desPc2 = Vector.fromList [
    14,17,11,24,1,5,  3,28,15,6,21,10, 23,19,12,4,26,8, 16,7,27,20,13,2,
    41,52,31,37,47,55, 30,40,51,45,33,48, 44,49,39,56,34,53, 46,42,50,36,29,32]

  val desShifts = Vector.fromList [1,1,2,2,2,2,2,2,1,2,2,2,2,2,2,1]

  val desSboxes : int vector vector = Vector.fromList (List.map Vector.fromList [
    [14,4,13,1,2,15,11,8,3,10,6,12,5,9,0,7, 0,15,7,4,14,2,13,1,10,6,12,11,9,5,3,8,
     4,1,14,8,13,6,2,11,15,12,9,7,3,10,5,0, 15,12,8,2,4,9,1,7,5,11,3,14,10,0,6,13],
    [15,1,8,14,6,11,3,4,9,7,2,13,12,0,5,10, 3,13,4,7,15,2,8,14,12,0,1,10,6,9,11,5,
     0,14,7,11,10,4,13,1,5,8,12,6,9,3,2,15, 13,8,10,1,3,15,4,2,11,6,7,12,0,5,14,9],
    [10,0,9,14,6,3,15,5,1,13,12,7,11,4,2,8, 13,7,0,9,3,4,6,10,2,8,5,14,12,11,15,1,
     13,6,4,9,8,15,3,0,11,1,2,12,5,10,14,7, 1,10,13,0,6,9,8,7,4,15,14,3,11,5,2,12],
    [7,13,14,3,0,6,9,10,1,2,8,5,11,12,4,15, 13,8,11,5,6,15,0,3,4,7,2,12,1,10,14,9,
     10,6,9,0,12,11,7,13,15,1,3,14,5,2,8,4, 3,15,0,6,10,1,13,8,9,4,5,11,12,7,2,14],
    [2,12,4,1,7,10,11,6,8,5,3,15,13,0,14,9, 14,11,2,12,4,7,13,1,5,0,15,10,3,9,8,6,
     4,2,1,11,10,13,7,8,15,9,12,5,6,3,0,14, 11,8,12,7,1,14,2,13,6,15,0,9,10,4,5,3],
    [12,1,10,15,9,2,6,8,0,13,3,4,14,7,5,11, 10,15,4,2,7,12,9,5,6,1,13,14,0,11,3,8,
     9,14,15,5,2,8,12,3,7,0,4,10,1,13,11,6, 4,3,2,12,9,5,15,10,11,14,1,7,6,0,8,13],
    [4,11,2,14,15,0,8,13,3,12,9,7,5,10,6,1, 13,0,11,7,4,9,1,10,14,3,5,12,2,15,8,6,
     1,4,11,13,12,3,7,14,10,15,6,8,0,5,9,2, 6,11,13,8,1,4,10,7,9,5,0,15,14,2,3,12],
    [13,2,8,4,6,15,11,1,10,9,3,14,5,0,12,7, 1,15,13,8,10,3,7,4,12,5,6,11,0,14,9,2,
     7,11,4,1,9,12,14,2,0,6,10,13,15,3,5,8, 2,1,14,7,4,10,8,13,15,12,9,0,3,5,6,11]])

  fun permuteBits (x : Word64.word, inBits : int, tbl : int vector) : Word64.word =
    let
      val n = Vector.length tbl
      fun lp (i, acc) =
        if i = n then acc
        else
          let
            val bitPos = inBits - Vector.sub (tbl, i)
            val b = Word64.andb (Word64.>> (x, Word.fromInt bitPos), 0w1)
          in lp (i + 1, Word64.orb (Word64.<< (acc, 0w1), b)) end
    in lp (0, 0w0) end

  fun desSubkeys (key8 : Word8Vector.vector) : Word64.word vector =
    let
      val () = if Word8Vector.length key8 <> 8 then fail ("DES-KEY", "DES key must be 8 bytes") else ()
      val k56 = permuteBits (getU64BE (key8, 0), 64, desPc1)
      val c0 = Word64.>> (k56, 0w28)
      val d0 = Word64.andb (k56, 0wx0FFFFFFF)
      fun rot28 (x, sh) = Word64.andb (Word64.orb (Word64.<< (x, Word.fromInt sh), Word64.>> (x, Word.fromInt (28 - sh))), 0wx0FFFFFFF)
      fun gen (16, _, _, acc) = Vector.fromList (List.rev acc)
        | gen (r, c, d, acc) =
            let
              val sh = Vector.sub (desShifts, r)
              val c' = rot28 (c, sh)
              val d' = rot28 (d, sh)
              val cd = Word64.orb (Word64.<< (c', 0w28), d')
            in gen (r + 1, c', d', permuteBits (cd, 56, desPc2) :: acc) end
    in gen (0, c0, d0, []) end

  fun desF (r32 : Word64.word, subkey48 : Word64.word) : Word64.word =
    let
      val er = Word64.xorb (permuteBits (r32, 32, desE), subkey48)
      fun sboxLoop (8, acc) = acc
        | sboxLoop (i, acc) =
            let
              val chunk = Word64.toInt (Word64.andb (Word64.>> (er, Word.fromInt (42 - 6 * i)), 0wx3F))
              val row = ((chunk div 32) * 2) + (chunk mod 2)
              val col = (chunk div 2) mod 16
              val v = Vector.sub (Vector.sub (desSboxes, i), row * 16 + col)
            in sboxLoop (i + 1, Word64.orb (Word64.<< (acc, 0w4), Word64.fromInt v)) end
    in permuteBits (sboxLoop (0, 0w0), 32, desP) end

  fun desCryptWord (subkeys : Word64.word vector, encrypt : bool, blk : Word64.word) : Word64.word =
    let
      val ip = permuteBits (blk, 64, desIp)
      val l0 = Word64.>> (ip, 0w32)
      val r0 = Word64.andb (ip, 0wxFFFFFFFF)
      fun rounds (16, l, r) = permuteBits (Word64.orb (Word64.<< (r, 0w32), l), 64, desFp)
        | rounds (i, l, r) =
            let val sk = Vector.sub (subkeys, if encrypt then i else 15 - i)
            in rounds (i + 1, r, Word64.xorb (l, desF (r, sk))) end
    in rounds (0, l0, r0) end

  fun desEncryptBlock (key8, block8) =
    if Word8Vector.length block8 <> 8 then fail ("DES-BLOCK", "DES block must be 8 bytes")
    else u64ToBytesBE (desCryptWord (desSubkeys key8, true, getU64BE (block8, 0)))

  fun desDecryptBlock (key8, block8) =
    if Word8Vector.length block8 <> 8 then fail ("DES-BLOCK", "DES block must be 8 bytes")
    else u64ToBytesBE (desCryptWord (desSubkeys key8, false, getU64BE (block8, 0)))

  fun tripleDesKeys (key24 : Word8Vector.vector) =
    if Word8Vector.length key24 <> 24 then fail ("3DES-KEY", "3DES key must be 24 bytes")
    else
      (desSubkeys (Word8VectorSlice.vector (Word8VectorSlice.slice (key24, 0, SOME 8))),
       desSubkeys (Word8VectorSlice.vector (Word8VectorSlice.slice (key24, 8, SOME 8))),
       desSubkeys (Word8VectorSlice.vector (Word8VectorSlice.slice (key24, 16, SOME 8))))

  fun tripleDesCbcEncrypt {key24, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("3DES-IV", "3DES IV must be 8 bytes")
    else
      let
        val (k1, k2, k3) = tripleDesKeys key24
        val padded = pkcs7Pad8 data
        val n = Word8Vector.length padded
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then ByteBuf.toVector buf
          else
            let
              val x = Word64.xorb (getU64BE (padded, off), prev)
              val e = desCryptWord (k3, true, desCryptWord (k2, false, desCryptWord (k1, true, x)))
            in ByteBuf.pushBytes (buf, u64ToBytesBE e); lp (off + 8, e) end
      in lp (0, getU64BE (iv8, 0)) end

  fun tripleDesCbcDecrypt {key24, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("3DES-IV", "3DES IV must be 8 bytes")
    else
      let
        val n = Word8Vector.length data
        val () = if n = 0 orelse n mod 8 <> 0 then fail ("3DES-BLOCK", "3DES ciphertext must be non-empty 8-byte aligned") else ()
        val (k1, k2, k3) = tripleDesKeys key24
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then pkcs7Unpad8 (ByteBuf.toVector buf)
          else
            let
              val c = getU64BE (data, off)
              val d = desCryptWord (k1, false, desCryptWord (k2, true, desCryptWord (k3, false, c)))
            in ByteBuf.pushBytes (buf, u64ToBytesBE (Word64.xorb (d, prev))); lp (off + 8, c) end
      in lp (0, getU64BE (iv8, 0)) end

  (* ---- RFC 2268 RC2-CBC (PKCS#12 pbeWithSHAAnd40BitRC2-CBC) ---- *)

  val rc2Pitable : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
    0xd9,0x78,0xf9,0xc4,0x19,0xdd,0xb5,0xed,0x28,0xe9,0xfd,0x79,0x4a,0xa0,0xd8,0x9d,
    0xc6,0x7e,0x37,0x83,0x2b,0x76,0x53,0x8e,0x62,0x4c,0x64,0x88,0x44,0x8b,0xfb,0xa2,
    0x17,0x9a,0x59,0xf5,0x87,0xb3,0x4f,0x13,0x61,0x45,0x6d,0x8d,0x09,0x81,0x7d,0x32,
    0xbd,0x8f,0x40,0xeb,0x86,0xb7,0x7b,0x0b,0xf0,0x95,0x21,0x22,0x5c,0x6b,0x4e,0x82,
    0x54,0xd6,0x65,0x93,0xce,0x60,0xb2,0x1c,0x73,0x56,0xc0,0x14,0xa7,0x8c,0xf1,0xdc,
    0x12,0x75,0xca,0x1f,0x3b,0xbe,0xe4,0xd1,0x42,0x3d,0xd4,0x30,0xa3,0x3c,0xb6,0x26,
    0x6f,0xbf,0x0e,0xda,0x46,0x69,0x07,0x57,0x27,0xf2,0x1d,0x9b,0xbc,0x94,0x43,0x03,
    0xf8,0x11,0xc7,0xf6,0x90,0xef,0x3e,0xe7,0x06,0xc3,0xd5,0x2f,0xc8,0x66,0x1e,0xd7,
    0x08,0xe8,0xea,0xde,0x80,0x52,0xee,0xf7,0x84,0xaa,0x72,0xac,0x35,0x4d,0x6a,0x2a,
    0x96,0x1a,0xd2,0x71,0x5a,0x15,0x49,0x74,0x4b,0x9f,0xd0,0x5e,0x04,0x18,0xa4,0xec,
    0xc2,0xe0,0x41,0x6e,0x0f,0x51,0xcb,0xcc,0x24,0x91,0xaf,0x50,0xa1,0xf4,0x70,0x39,
    0x99,0x7c,0x3a,0x85,0x23,0xb8,0xb4,0x7a,0xfc,0x02,0x36,0x5b,0x25,0x55,0x97,0x31,
    0x2d,0x5d,0xfa,0x98,0xe3,0x8a,0x92,0xae,0x05,0xdf,0x29,0x10,0x67,0x6c,0xba,0xc9,
    0xd3,0x00,0xe6,0xcf,0xe1,0x9e,0xa8,0x2c,0x63,0x16,0x01,0x3f,0x58,0xe2,0x89,0xa9,
    0x0d,0x38,0x34,0x1b,0xab,0x33,0xff,0xb0,0xbb,0x48,0x0c,0x5f,0xb9,0xb1,0xcd,0x2e,
    0xc5,0xf3,0xdb,0x47,0xe5,0xa5,0x9c,0x77,0x0a,0xa6,0x20,0x68,0xfe,0x7f,0xc1,0xad])

  fun rc2ExpandKey (key : Word8Vector.vector, t1 : int) : int vector =
    let
      val t = Word8Vector.length key
      val () = if t < 1 orelse t > 128 orelse t1 < 1 orelse t1 > 1024 then fail ("RC2-KEY", "invalid RC2 key or effectiveBits") else ()
      val l = Word8Array.array (128, 0w0)
      fun cp i = if i = t then () else (Word8Array.update (l, i, Word8Vector.sub (key, i)); cp (i + 1))
      val () = cp 0
      fun exp1 i =
        if i = 128 then ()
        else
          let val idx = (Word8.toInt (Word8Array.sub (l, i - 1)) + Word8.toInt (Word8Array.sub (l, i - t))) mod 256
          in Word8Array.update (l, i, Vector.sub (rc2Pitable, idx)); exp1 (i + 1) end
      val () = exp1 t
      val t8 = (t1 + 7) div 8
      val tm = Word8.>> (0wxFF, Word.fromInt (8 * t8 - t1))
      val () = Word8Array.update (l, 128 - t8, Vector.sub (rc2Pitable, Word8.toInt (Word8.andb (Word8Array.sub (l, 128 - t8), tm))))
      fun exp2 i =
        if i < 0 then ()
        else
          let val idx = Word8.toInt (Word8.xorb (Word8Array.sub (l, i + 1), Word8Array.sub (l, i + t8)))
          in Word8Array.update (l, i, Vector.sub (rc2Pitable, idx)); exp2 (i - 1) end
      val () = exp2 (127 - t8)
    in
      Vector.tabulate (64, fn i =>
        Word8.toInt (Word8Array.sub (l, 2 * i)) + 256 * Word8.toInt (Word8Array.sub (l, 2 * i + 1)))
    end

  fun rol16 (x : int, s : int) : int =
    let val w = Word32.andb (Word32.fromInt x, 0wxFFFF)
    in Word32.toInt (Word32.andb (Word32.orb (Word32.<< (w, Word.fromInt s), Word32.>> (w, Word.fromInt (16 - s))), 0wxFFFF)) end

  fun ror16 (x : int, s : int) : int = rol16 (x, 16 - s)
  fun band16 (a, b) = Word32.toInt (Word32.andb (Word32.fromInt a, Word32.fromInt b))
  fun bnot16 a = Word32.toInt (Word32.andb (Word32.notb (Word32.fromInt a), 0wxFFFF))

  fun rc2CryptBlock (k : int vector, encrypt : bool, blk : Word8Vector.vector) : Word8Vector.vector =
    let
      val r = Array.tabulate (4, fn i =>
        Word8.toInt (Word8Vector.sub (blk, 2 * i)) + 256 * Word8.toInt (Word8Vector.sub (blk, 2 * i + 1)))
      val jRef = ref (if encrypt then 0 else 63)
      fun mixRound () =
        let
          fun step (i, s) =
            let
              val j = !jRef
              val () = jRef := j + 1
              val ri = Array.sub (r, i)
              val r1 = Array.sub (r, (i + 3) mod 4)
              val r2 = Array.sub (r, (i + 2) mod 4)
              val r3 = Array.sub (r, (i + 1) mod 4)
              val sum = (ri + Vector.sub (k, j) + band16 (r1, r2) + band16 (bnot16 r1, r3)) mod 65536
            in Array.update (r, i, rol16 (sum, s)) end
        in step (0, 1); step (1, 2); step (2, 3); step (3, 5) end
      fun mashRound () =
        let
          fun step i =
            let val idx = Array.sub (r, (i + 3) mod 4) mod 64
            in Array.update (r, i, (Array.sub (r, i) + Vector.sub (k, idx)) mod 65536) end
        in step 0; step 1; step 2; step 3 end
      fun rMixRound () =
        let
          fun step (i, s) =
            let
              val j = !jRef
              val () = jRef := j - 1
              val ri = ror16 (Array.sub (r, i), s)
              val r1 = Array.sub (r, (i + 3) mod 4)
              val r2 = Array.sub (r, (i + 2) mod 4)
              val r3 = Array.sub (r, (i + 1) mod 4)
              val diff = (ri - Vector.sub (k, j) - band16 (r1, r2) - band16 (bnot16 r1, r3)) mod 65536
            in Array.update (r, i, if diff < 0 then diff + 65536 else diff) end
        in step (3, 5); step (2, 3); step (1, 2); step (0, 1) end
      fun rMashRound () =
        let
          fun step i =
            let val idx = Array.sub (r, (i + 3) mod 4) mod 64
                val d = (Array.sub (r, i) - Vector.sub (k, idx)) mod 65536
            in Array.update (r, i, if d < 0 then d + 65536 else d) end
        in step 3; step 2; step 1; step 0 end
      fun rep (0, _) = () | rep (m, f) = (f (); rep (m - 1, f))
      val () =
        if encrypt then (rep (5, mixRound); mashRound (); rep (6, mixRound); mashRound (); rep (5, mixRound))
        else (rep (5, rMixRound); rMashRound (); rep (6, rMixRound); rMashRound (); rep (5, rMixRound))
    in
      Word8Vector.tabulate (8, fn i =>
        let val w = Array.sub (r, i div 2)
        in Word8.fromInt (if i mod 2 = 0 then w mod 256 else w div 256) end)
    end

  fun xorVec8 (a, b) = Word8Vector.tabulate (8, fn i => Word8.xorb (Word8Vector.sub (a, i), Word8Vector.sub (b, i)))

  fun rc2CbcEncrypt {key, effectiveBits, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("RC2-IV", "RC2 IV must be 8 bytes")
    else
      let
        val ek = rc2ExpandKey (key, effectiveBits)
        val padded = pkcs7Pad8 data
        val n = Word8Vector.length padded
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then ByteBuf.toVector buf
          else
            let
              val blk = Word8VectorSlice.vector (Word8VectorSlice.slice (padded, off, SOME 8))
              val ct = rc2CryptBlock (ek, true, xorVec8 (blk, prev))
            in ByteBuf.pushBytes (buf, ct); lp (off + 8, ct) end
      in lp (0, iv8) end

  fun rc2CbcDecrypt {key, effectiveBits, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("RC2-IV", "RC2 IV must be 8 bytes")
    else
      let
        val n = Word8Vector.length data
        val () = if n = 0 orelse n mod 8 <> 0 then fail ("RC2-BLOCK", "RC2 ciphertext must be non-empty 8-byte aligned") else ()
        val ek = rc2ExpandKey (key, effectiveBits)
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then pkcs7Unpad8 (ByteBuf.toVector buf)
          else
            let
              val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (data, off, SOME 8))
              val pt = xorVec8 (rc2CryptBlock (ek, false, ct), prev)
            in ByteBuf.pushBytes (buf, pt); lp (off + 8, ct) end
      in lp (0, iv8) end

  (* ---- RC4 (ARC4) ---- *)

  fun rc4Crypt {key : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val kLen = Word8Vector.length key
      val () = if kLen < 1 orelse kLen > 256 then fail ("RC4-KEY", "RC4 key must be 1..256 bytes") else ()
      val s = Array.tabulate (256, fn i => i)
      fun ksa (256, _) = ()
        | ksa (i, j) =
            let
              val j' = (j + Array.sub (s, i) + Word8.toInt (Word8Vector.sub (key, i mod kLen))) mod 256
              val ti = Array.sub (s, i)
            in Array.update (s, i, Array.sub (s, j')); Array.update (s, j', ti); ksa (i + 1, j') end
      val () = ksa (0, 0)
      val n = Word8Vector.length data
      val out = Word8Array.array (n, 0w0)
      fun prga (k, i, j) =
        if k = n then Word8Array.vector out
        else
          let
            val i' = (i + 1) mod 256
            val j' = (j + Array.sub (s, i')) mod 256
            val ti = Array.sub (s, i') val tj = Array.sub (s, j')
            val () = (Array.update (s, i', tj); Array.update (s, j', ti))
            val ks = Word8.fromInt (Array.sub (s, (ti + tj) mod 256))
          in Word8Array.update (out, k, Word8.xorb (Word8Vector.sub (data, k), ks)); prga (k + 1, i', j') end
    in prga (0, 0, 0) end

  (* ---- Blowfish (Schneier pi-3 tables via Machin's IntInf formula, lazy cached) ---- *)

  val blowfishInitCache : Word32.word vector option ref = ref NONE

  fun getBlowfishPiWords () : Word32.word vector =
    case !blowfishInitCache of
      SOME v => v
    | NONE =>
        let
          val needWords = 1042
          val scaleBits = needWords * 32 + 128
          val scale = IntInf.<< (IntInf.fromInt 1, Word.fromInt scaleBits)
          fun arccot (x : int) : IntInf.int =
            let
              val xBig = IntInf.fromInt x
              val xSq = IntInf.* (xBig, xBig)
              val t0 = IntInf.div (scale, xBig)
              val z = IntInf.fromInt 0
              fun lp (term, k, sign, acc) =
                if term = z then acc
                else
                  let
                    val contrib = IntInf.div (term, IntInf.fromInt k)
                    val acc' = if sign then IntInf.+ (acc, contrib) else IntInf.- (acc, contrib)
                  in lp (IntInf.div (term, xSq), k + 2, not sign, acc') end
            in lp (t0, 1, true, z) end
          val piScaled = IntInf.- (IntInf.* (IntInf.fromInt 16, arccot 5), IntInf.* (IntInf.fromInt 4, arccot 239))
          val frac = IntInf.- (piScaled, IntInf.* (IntInf.fromInt 3, scale))
          val mask32 = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)
          val v = Vector.tabulate (needWords, fn i =>
            let
              val sh = scaleBits - (i + 1) * 32
              val wInf = IntInf.andb (IntInf.~>> (frac, Word.fromInt sh), mask32)
              val hi = IntInf.toInt (IntInf.~>> (wInf, 0w16))
              val lo = IntInf.toInt (IntInf.andb (wInf, IntInf.fromInt 0xFFFF))
            in Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo) end)
          val () = blowfishInitCache := SOME v
        in v end

  fun bfEncryptWords (p : Word32.word array, s : Word32.word array, xl0 : Word32.word, xr0 : Word32.word) =
    let
      fun f (x : Word32.word) : Word32.word =
        let
          val a = Word32.toInt (Word32.andb (Word32.>> (x, 0w24), 0wxFF))
          val b = Word32.toInt (Word32.andb (Word32.>> (x, 0w16), 0wxFF))
          val c = Word32.toInt (Word32.andb (Word32.>> (x, 0w8), 0wxFF))
          val d = Word32.toInt (Word32.andb (x, 0wxFF))
        in Word32.+ (Word32.xorb (Word32.+ (Array.sub (s, a), Array.sub (s, 256 + b)), Array.sub (s, 512 + c)), Array.sub (s, 768 + d)) end
      fun rnd (16, xl, xr) = (Word32.xorb (xr, Array.sub (p, 17)), Word32.xorb (xl, Array.sub (p, 16)))
        | rnd (i, xl, xr) =
            let val xl' = Word32.xorb (xl, Array.sub (p, i))
            in rnd (i + 1, Word32.xorb (xr, f xl'), xl') end
    in rnd (0, xl0, xr0) end

  fun bfDecryptWords (p : Word32.word array, s : Word32.word array, xl0 : Word32.word, xr0 : Word32.word) =
    let
      fun f (x : Word32.word) : Word32.word =
        let
          val a = Word32.toInt (Word32.andb (Word32.>> (x, 0w24), 0wxFF))
          val b = Word32.toInt (Word32.andb (Word32.>> (x, 0w16), 0wxFF))
          val c = Word32.toInt (Word32.andb (Word32.>> (x, 0w8), 0wxFF))
          val d = Word32.toInt (Word32.andb (x, 0wxFF))
        in Word32.+ (Word32.xorb (Word32.+ (Array.sub (s, a), Array.sub (s, 256 + b)), Array.sub (s, 512 + c)), Array.sub (s, 768 + d)) end
      fun rnd (1, xl, xr) = (Word32.xorb (xr, Array.sub (p, 0)), Word32.xorb (xl, Array.sub (p, 1)))
        | rnd (i, xl, xr) =
            let val xl' = Word32.xorb (xl, Array.sub (p, i))
            in rnd (i - 1, Word32.xorb (xr, f xl'), xl') end
    in rnd (17, xl0, xr0) end

  fun blowfishSetup (key : Word8Vector.vector) : Word32.word array * Word32.word array =
    let
      val kLen = Word8Vector.length key
      val () = if kLen < 1 orelse kLen > 56 then fail ("BF-KEY", "Blowfish key must be 1..56 bytes") else ()
      val init = getBlowfishPiWords ()
      val p = Array.tabulate (18, fn i => Vector.sub (init, i))
      val s = Array.tabulate (1024, fn i => Vector.sub (init, 18 + i))
      fun xorP (18, _) = ()
        | xorP (i, ki) =
            let
              fun kb m = Word32.fromInt (Word8.toInt (Word8Vector.sub (key, (ki + m) mod kLen)))
              val w = Word32.orb (Word32.orb (Word32.<< (kb 0, 0w24), Word32.<< (kb 1, 0w16)),
                                  Word32.orb (Word32.<< (kb 2, 0w8), kb 3))
            in Array.update (p, i, Word32.xorb (Array.sub (p, i), w)); xorP (i + 1, (ki + 4) mod kLen) end
      val () = xorP (0, 0)
      fun fillP (18, _, _) = (0w0 : Word32.word, 0w0 : Word32.word)
        | fillP (i, l, r) =
            let val (l', r') = bfEncryptWords (p, s, l, r)
            in Array.update (p, i, l'); Array.update (p, i + 1, r');
               if i + 2 = 18 then (l', r') else fillP (i + 2, l', r') end
      val (sl0, sr0) = fillP (0, 0w0, 0w0)
      fun fillS (1024, _, _) = ()
        | fillS (i, l, r) =
            let val (l', r') = bfEncryptWords (p, s, l, r)
            in Array.update (s, i, l'); Array.update (s, i + 1, r'); fillS (i + 2, l', r') end
      val () = fillS (0, sl0, sr0)
    in (p, s) end

  fun bfCfb64 (encrypt : bool, key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector) =
    if Word8Vector.length iv8 <> 8 then fail ("BF-IV", "Blowfish IV must be 8 bytes")
    else
      let
        val (p, s) = blowfishSetup key
        val sr = Word8Array.tabulate (8, fn i => Word8Vector.sub (iv8, i))
        val n = Word8Vector.length data
        val out = Word8Array.array (n, 0w0)
        fun srU32 o0 =
          Word32.orb (Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, o0))), 0w24),
                                  Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, o0+1))), 0w16)),
                      Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, o0+2))), 0w8),
                                  Word32.fromInt (Word8.toInt (Word8Array.sub (sr, o0+3)))))
        fun lp off =
          if off >= n then Word8Array.vector out
          else
            let
              val (el, er) = bfEncryptWords (p, s, srU32 0, srU32 4)
              val ks = Word8Vector.tabulate (8, fn i =>
                let val w = if i < 4 then el else er
                    val sh = Word.fromInt ((3 - (i mod 4)) * 8)
                in Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF))) end)
              val take = Int.min (8, n - off)
              fun step i =
                if i = take then ()
                else
                  let
                    val inB = Word8Vector.sub (data, off + i)
                    val outB = Word8.xorb (inB, Word8Vector.sub (ks, i))
                    val cB = if encrypt then outB else inB
                  in Word8Array.update (out, off + i, outB); Word8Array.update (sr, i, cB); step (i + 1) end
            in step 0; lp (off + 8) end
      in lp 0 end

  fun blowfishCfb64Encrypt {key, iv8, data} = bfCfb64 (true, key, iv8, data)
  fun blowfishCfb64Decrypt {key, iv8, data} = bfCfb64 (false, key, iv8, data)

  fun bfBlock (p, s, enc, blk : Word8Vector.vector) : Word8Vector.vector =
    let
      fun u32 o0 =
        Word32.orb (Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (blk, o0))), 0w24),
                                Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (blk, o0+1))), 0w16)),
                    Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (blk, o0+2))), 0w8),
                                Word32.fromInt (Word8.toInt (Word8Vector.sub (blk, o0+3)))))
      val (a, b) = if enc then bfEncryptWords (p, s, u32 0, u32 4) else bfDecryptWords (p, s, u32 0, u32 4)
    in
      Word8Vector.tabulate (8, fn i =>
        let val w = if i < 4 then a else b
            val sh = Word.fromInt ((3 - (i mod 4)) * 8)
        in Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF))) end)
    end

  fun blowfishCbcEncrypt {key, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("BF-IV", "Blowfish IV must be 8 bytes")
    else
      let
        val (p, s) = blowfishSetup key
        val padded = pkcs7Pad8 data
        val n = Word8Vector.length padded
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then ByteBuf.toVector buf
          else
            let val blk = Word8VectorSlice.vector (Word8VectorSlice.slice (padded, off, SOME 8))
                val ct = bfBlock (p, s, true, xorVec8 (blk, prev))
            in ByteBuf.pushBytes (buf, ct); lp (off + 8, ct) end
      in lp (0, iv8) end

  fun blowfishCbcDecrypt {key, iv8, data} =
    if Word8Vector.length iv8 <> 8 then fail ("BF-IV", "Blowfish IV must be 8 bytes")
    else
      let
        val n = Word8Vector.length data
        val () = if n = 0 orelse n mod 8 <> 0 then fail ("BF-BLOCK", "Blowfish ciphertext must be non-empty 8-byte aligned") else ()
        val (p, s) = blowfishSetup key
        val buf = ByteBuf.new n
        fun lp (off, prev) =
          if off >= n then pkcs7Unpad8 (ByteBuf.toVector buf)
          else
            let val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (data, off, SOME 8))
                val pt = xorVec8 (bfBlock (p, s, false, ct), prev)
            in ByteBuf.pushBytes (buf, pt); lp (off + 8, ct) end
      in lp (0, iv8) end
end
