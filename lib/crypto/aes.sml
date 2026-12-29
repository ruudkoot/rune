(* Aes: Pure Standard ML FIPS 197 AES-128/192/256 with 32-bit T-tables,
   ECB/CBC/CTR-BE/CTR-LE, constant-time PKCS#7 unpad, W3C XML Enc 1.1 pad,
   NIST SP 800-38D GCM (8-bit Shoup GHASH), RFC 3610 CCM/CCM_8, and RFC 3394 /
   5649 AES Key Wrap (docs/plans/lib/pki.md, M2).

   Note: Table-driven AES trades cache-timing isolation for ~5-10x speed in
   Rune's managed VM; AEAD tag checks and PKCS#7 unpadding remain constant-time.

   Implements: AES *)
structure Aes :> AES =
struct
  fun fail (c, m) = raise CryptoError.CryptoError {code = c, message = m}

  val sboxVec : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16
  ])

  val invSboxVec : Word8.word vector =
    let
      val arr = Word8Array.array (256, 0w0)
      fun fill i =
        if i = 256 then ()
        else (Word8Array.update (arr, Word8.toInt (Vector.sub (sboxVec, i)), Word8.fromInt i); fill (i + 1))
      val () = fill 0
    in Vector.tabulate (256, fn i => Word8Array.sub (arr, i)) end

  val rconVec : Word32.word vector = Vector.fromList [
    0w0,
    0wx01000000, 0wx02000000, 0wx04000000, 0wx08000000, 0wx10000000,
    0wx20000000, 0wx40000000, 0wx80000000, 0wx1b000000, 0wx36000000
  ]

  fun xtime (x : Word8.word) : Word8.word =
    let val hi = Word8.andb (x, 0wx80)
        val sh = Word8.<< (x, 0w1)
    in if hi <> 0w0 then Word8.xorb (sh, 0wx1b) else sh end

  fun gfMul (a : Word8.word, b : Word8.word) : Word8.word =
    let
      fun lp (0, _, _, acc) = acc
        | lp (k, x, y, acc) =
            let val acc' = if Word8.andb (y, 0w1) <> 0w0 then Word8.xorb (acc, x) else acc
            in lp (k - 1, xtime x, Word8.>> (y, 0w1), acc') end
    in lp (8, a, b, 0w0) end

  fun pack4 (b0, b1, b2, b3) : Word32.word =
    Word32.orb (Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt b0), 0w24),
                            Word32.<< (Word32.fromInt (Word8.toInt b1), 0w16)),
                Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt b2), 0w8),
                            Word32.fromInt (Word8.toInt b3)))

  fun rotr32 (w : Word32.word, n : word) : Word32.word =
    Word32.orb (Word32.>> (w, n), Word32.<< (w, Word.- (0w32, n)))

  (* 32-bit T-tables for fast word-level AES encryption and decryption *)
  val te0 : Word32.word vector = Vector.tabulate (256, fn i =>
    let val s = Vector.sub (sboxVec, i)
        val s2 = xtime s
        val s3 = Word8.xorb (s2, s)
    in pack4 (s2, s, s, s3) end)
  val te1 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (te0, i), 0w8))
  val te2 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (te0, i), 0w16))
  val te3 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (te0, i), 0w24))

  val td0 : Word32.word vector = Vector.tabulate (256, fn i =>
    let val s = Vector.sub (invSboxVec, i)
    in pack4 (gfMul (s, 0wx0e), gfMul (s, 0wx09), gfMul (s, 0wx0d), gfMul (s, 0wx0b)) end)
  val td1 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (td0, i), 0w8))
  val td2 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (td0, i), 0w16))
  val td3 : Word32.word vector = Vector.tabulate (256, fn i => rotr32 (Vector.sub (td0, i), 0w24))

  (* InvMixColumns on a single 32-bit key word for Equivalent Inverse Cipher *)
  fun invMixWord (w : Word32.word) : Word32.word =
    let
      val b0 = Word32.toInt (Word32.>> (w, 0w24))
      val b1 = Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))
      val b2 = Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))
      val b3 = Word32.toInt (Word32.andb (w, 0wxFF))
      val s0 = Word8.toInt (Vector.sub (sboxVec, b0))
      val s1 = Word8.toInt (Vector.sub (sboxVec, b1))
      val s2 = Word8.toInt (Vector.sub (sboxVec, b2))
      val s3 = Word8.toInt (Vector.sub (sboxVec, b3))
    in
      Word32.xorb (Word32.xorb (Vector.sub (td0, s0), Vector.sub (td1, s1)),
                   Word32.xorb (Vector.sub (td2, s2), Vector.sub (td3, s3)))
    end

  type key = {
    nr : int,
    encRk : Word32.word vector,
    decRk : Word32.word vector
  }

  fun subWord (w : Word32.word) : Word32.word =
    let
      val b0 = Vector.sub (sboxVec, Word32.toInt (Word32.>> (w, 0w24)))
      val b1 = Vector.sub (sboxVec, Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)))
      val b2 = Vector.sub (sboxVec, Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)))
      val b3 = Vector.sub (sboxVec, Word32.toInt (Word32.andb (w, 0wxFF)))
    in pack4 (b0, b1, b2, b3) end

  fun rotWord (w : Word32.word) : Word32.word =
    Word32.orb (Word32.<< (w, 0w8), Word32.>> (w, 0w24))

  fun expandKey (rawKey : Word8Vector.vector) : key =
    let
      val klen = Word8Vector.length rawKey
      val (nk, nr) =
        case klen of
          16 => (4, 10)
        | 24 => (6, 12)
        | 32 => (8, 14)
        | _ => fail ("AES-KEY-LEN", "AES key must be 16, 24, or 32 bytes, got " ^ Int.toString klen)
      val totalWords = 4 * (nr + 1)
      val rk = Array.array (totalWords, 0w0 : Word32.word)
      fun loadInit i =
        if i >= nk then ()
        else
          (Array.update (rk, i, pack4 (Word8Vector.sub (rawKey, 4*i), Word8Vector.sub (rawKey, 4*i+1),
                                       Word8Vector.sub (rawKey, 4*i+2), Word8Vector.sub (rawKey, 4*i+3)));
           loadInit (i + 1))
      val () = loadInit 0
      fun expand i =
        if i >= totalWords then ()
        else
          let
            val prev = Array.sub (rk, i - 1)
            val tmp =
              if i mod nk = 0 then Word32.xorb (subWord (rotWord prev), Vector.sub (rconVec, i div nk))
              else if nk > 6 andalso i mod nk = 4 then subWord prev
              else prev
          in
            Array.update (rk, i, Word32.xorb (Array.sub (rk, i - nk), tmp));
            expand (i + 1)
          end
      val () = expand nk
      val encRk = Array.vector rk
      (* Equivalent inverse cipher key schedule *)
      val drk = Array.array (totalWords, 0w0 : Word32.word)
      fun buildDec r =
        if r > nr then ()
        else
          let
            val srcOff = 4 * (nr - r)
            val dstOff = 4 * r
            fun cp j =
              if j = 4 then ()
              else
                let val w = Vector.sub (encRk, srcOff + j)
                    val w' = if r = 0 orelse r = nr then w else invMixWord w
                in Array.update (drk, dstOff + j, w'); cp (j + 1) end
          in cp 0; buildDec (r + 1) end
      val () = buildDec 0
    in
      {nr = nr, encRk = encRk, decRk = Array.vector drk}
    end

  fun b0Of (w : Word32.word) = Word32.toInt (Word32.>> (w, 0w24))
  fun b1Of (w : Word32.word) = Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))
  fun b2Of (w : Word32.word) = Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))
  fun b3Of (w : Word32.word) = Word32.toInt (Word32.andb (w, 0wxFF))

  fun encryptWords ({nr, encRk, ...} : key, s0, s1, s2, s3) : Word32.word * Word32.word * Word32.word * Word32.word =
    let
      val x0 = Word32.xorb (s0, Vector.sub (encRk, 0))
      val x1 = Word32.xorb (s1, Vector.sub (encRk, 1))
      val x2 = Word32.xorb (s2, Vector.sub (encRk, 2))
      val x3 = Word32.xorb (s3, Vector.sub (encRk, 3))
      fun rounds (r, a0, a1, a2, a3) =
        let val off = 4 * r
        in
          if r = nr then
            let
              fun sb i = Vector.sub (sboxVec, i)
              val t0 = Word32.xorb (pack4 (sb (b0Of a0), sb (b1Of a1), sb (b2Of a2), sb (b3Of a3)), Vector.sub (encRk, off))
              val t1 = Word32.xorb (pack4 (sb (b0Of a1), sb (b1Of a2), sb (b2Of a3), sb (b3Of a0)), Vector.sub (encRk, off + 1))
              val t2 = Word32.xorb (pack4 (sb (b0Of a2), sb (b1Of a3), sb (b2Of a0), sb (b3Of a1)), Vector.sub (encRk, off + 2))
              val t3 = Word32.xorb (pack4 (sb (b0Of a3), sb (b1Of a0), sb (b2Of a1), sb (b3Of a2)), Vector.sub (encRk, off + 3))
            in (t0, t1, t2, t3) end
          else
            let
              val t0 = Word32.xorb (Word32.xorb (Vector.sub (te0, b0Of a0), Vector.sub (te1, b1Of a1)),
                                    Word32.xorb (Vector.sub (te2, b2Of a2), Word32.xorb (Vector.sub (te3, b3Of a3), Vector.sub (encRk, off))))
              val t1 = Word32.xorb (Word32.xorb (Vector.sub (te0, b0Of a1), Vector.sub (te1, b1Of a2)),
                                    Word32.xorb (Vector.sub (te2, b2Of a3), Word32.xorb (Vector.sub (te3, b3Of a0), Vector.sub (encRk, off + 1))))
              val t2 = Word32.xorb (Word32.xorb (Vector.sub (te0, b0Of a2), Vector.sub (te1, b1Of a3)),
                                    Word32.xorb (Vector.sub (te2, b2Of a0), Word32.xorb (Vector.sub (te3, b3Of a1), Vector.sub (encRk, off + 2))))
              val t3 = Word32.xorb (Word32.xorb (Vector.sub (te0, b0Of a3), Vector.sub (te1, b1Of a0)),
                                    Word32.xorb (Vector.sub (te2, b2Of a1), Word32.xorb (Vector.sub (te3, b3Of a2), Vector.sub (encRk, off + 3))))
            in rounds (r + 1, t0, t1, t2, t3) end
        end
    in rounds (1, x0, x1, x2, x3) end

  fun decryptWords ({nr, decRk, ...} : key, s0, s1, s2, s3) : Word32.word * Word32.word * Word32.word * Word32.word =
    let
      val x0 = Word32.xorb (s0, Vector.sub (decRk, 0))
      val x1 = Word32.xorb (s1, Vector.sub (decRk, 1))
      val x2 = Word32.xorb (s2, Vector.sub (decRk, 2))
      val x3 = Word32.xorb (s3, Vector.sub (decRk, 3))
      fun rounds (r, a0, a1, a2, a3) =
        let val off = 4 * r
        in
          if r = nr then
            let
              fun isb i = Vector.sub (invSboxVec, i)
              val t0 = Word32.xorb (pack4 (isb (b0Of a0), isb (b1Of a3), isb (b2Of a2), isb (b3Of a1)), Vector.sub (decRk, off))
              val t1 = Word32.xorb (pack4 (isb (b0Of a1), isb (b1Of a0), isb (b2Of a3), isb (b3Of a2)), Vector.sub (decRk, off + 1))
              val t2 = Word32.xorb (pack4 (isb (b0Of a2), isb (b1Of a1), isb (b2Of a0), isb (b3Of a3)), Vector.sub (decRk, off + 2))
              val t3 = Word32.xorb (pack4 (isb (b0Of a3), isb (b1Of a2), isb (b2Of a1), isb (b3Of a0)), Vector.sub (decRk, off + 3))
            in (t0, t1, t2, t3) end
          else
            let
              val t0 = Word32.xorb (Word32.xorb (Vector.sub (td0, b0Of a0), Vector.sub (td1, b1Of a3)),
                                    Word32.xorb (Vector.sub (td2, b2Of a2), Word32.xorb (Vector.sub (td3, b3Of a1), Vector.sub (decRk, off))))
              val t1 = Word32.xorb (Word32.xorb (Vector.sub (td0, b0Of a1), Vector.sub (td1, b1Of a0)),
                                    Word32.xorb (Vector.sub (td2, b2Of a3), Word32.xorb (Vector.sub (td3, b3Of a2), Vector.sub (decRk, off + 1))))
              val t2 = Word32.xorb (Word32.xorb (Vector.sub (td0, b0Of a2), Vector.sub (td1, b1Of a1)),
                                    Word32.xorb (Vector.sub (td2, b2Of a0), Word32.xorb (Vector.sub (td3, b3Of a3), Vector.sub (decRk, off + 2))))
              val t3 = Word32.xorb (Word32.xorb (Vector.sub (td0, b0Of a3), Vector.sub (td1, b1Of a2)),
                                    Word32.xorb (Vector.sub (td2, b2Of a1), Word32.xorb (Vector.sub (td3, b3Of a0), Vector.sub (decRk, off + 3))))
            in rounds (r + 1, t0, t1, t2, t3) end
        end
    in rounds (1, x0, x1, x2, x3) end

  fun loadArrWords (arr : Word8Array.array, off : int) =
    (pack4 (Word8Array.sub (arr, off), Word8Array.sub (arr, off+1), Word8Array.sub (arr, off+2), Word8Array.sub (arr, off+3)),
     pack4 (Word8Array.sub (arr, off+4), Word8Array.sub (arr, off+5), Word8Array.sub (arr, off+6), Word8Array.sub (arr, off+7)),
     pack4 (Word8Array.sub (arr, off+8), Word8Array.sub (arr, off+9), Word8Array.sub (arr, off+10), Word8Array.sub (arr, off+11)),
     pack4 (Word8Array.sub (arr, off+12), Word8Array.sub (arr, off+13), Word8Array.sub (arr, off+14), Word8Array.sub (arr, off+15)))

  fun loadVecWords (vec : Word8Vector.vector, off : int) =
    (pack4 (Word8Vector.sub (vec, off), Word8Vector.sub (vec, off+1), Word8Vector.sub (vec, off+2), Word8Vector.sub (vec, off+3)),
     pack4 (Word8Vector.sub (vec, off+4), Word8Vector.sub (vec, off+5), Word8Vector.sub (vec, off+6), Word8Vector.sub (vec, off+7)),
     pack4 (Word8Vector.sub (vec, off+8), Word8Vector.sub (vec, off+9), Word8Vector.sub (vec, off+10), Word8Vector.sub (vec, off+11)),
     pack4 (Word8Vector.sub (vec, off+12), Word8Vector.sub (vec, off+13), Word8Vector.sub (vec, off+14), Word8Vector.sub (vec, off+15)))

  fun storeArrWords (arr : Word8Array.array, off : int, (w0, w1, w2, w3)) =
    let
      fun putW (o0, w) =
        (Word8Array.update (arr, o0, Word8.fromInt (b0Of w));
         Word8Array.update (arr, o0 + 1, Word8.fromInt (b1Of w));
         Word8Array.update (arr, o0 + 2, Word8.fromInt (b2Of w));
         Word8Array.update (arr, o0 + 3, Word8.fromInt (b3Of w)))
    in putW (off, w0); putW (off + 4, w1); putW (off + 8, w2); putW (off + 12, w3) end

  fun encryptBlockInto (k : key, src : Word8Array.array, dst : Word8Array.array) : unit =
    if Word8Array.length src < 16 orelse Word8Array.length dst < 16 then
      fail ("AES-BLOCK-LEN", "AES block buffer must be at least 16 bytes")
    else
      let val (s0, s1, s2, s3) = loadArrWords (src, 0)
      in storeArrWords (dst, 0, encryptWords (k, s0, s1, s2, s3)) end

  fun decryptBlockInto (k : key, src : Word8Array.array, dst : Word8Array.array) : unit =
    if Word8Array.length src < 16 orelse Word8Array.length dst < 16 then
      fail ("AES-BLOCK-LEN", "AES block buffer must be at least 16 bytes")
    else
      let val (s0, s1, s2, s3) = loadArrWords (src, 0)
      in storeArrWords (dst, 0, decryptWords (k, s0, s1, s2, s3)) end

  fun encryptBlock (k : key, plain16 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length plain16 <> 16 then fail ("AES-BLOCK-LEN", "AES block must be 16 bytes")
    else
      let val dst = Word8Array.array (16, 0w0)
          val (s0, s1, s2, s3) = loadVecWords (plain16, 0)
      in storeArrWords (dst, 0, encryptWords (k, s0, s1, s2, s3)); Word8Array.vector dst end

  fun decryptBlock (k : key, cipher16 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length cipher16 <> 16 then fail ("AES-BLOCK-LEN", "AES block must be 16 bytes")
    else
      let val dst = Word8Array.array (16, 0w0)
          val (s0, s1, s2, s3) = loadVecWords (cipher16, 0)
      in storeArrWords (dst, 0, decryptWords (k, s0, s1, s2, s3)); Word8Array.vector dst end

  (* ---- ECB and CBC ---- *)

  fun ecbEncrypt {key, data} =
    let val n = Word8Vector.length data
    in
      if n mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-ECB input must be 16-byte aligned")
      else
        let
          val out = Word8Array.array (n, 0w0)
          fun lp off =
            if off >= n then Word8Array.vector out
            else
              let val (s0, s1, s2, s3) = loadVecWords (data, off)
              in storeArrWords (out, off, encryptWords (key, s0, s1, s2, s3)); lp (off + 16) end
        in lp 0 end
    end

  fun ecbEncryptZeroPad {key, data} =
    let
      val n = Word8Vector.length data
      val paddedLen = if n = 0 then 0 else ((n + 15) div 16) * 16
      val padded = Word8Vector.tabulate (paddedLen, fn i => if i < n then Word8Vector.sub (data, i) else 0w0)
    in ecbEncrypt {key = key, data = padded} end

  fun ecbDecrypt {key, data} =
    let val n = Word8Vector.length data
    in
      if n mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-ECB input must be 16-byte aligned")
      else
        let
          val out = Word8Array.array (n, 0w0)
          fun lp off =
            if off >= n then Word8Array.vector out
            else
              let val (s0, s1, s2, s3) = loadVecWords (data, off)
              in storeArrWords (out, off, decryptWords (key, s0, s1, s2, s3)); lp (off + 16) end
        in lp 0 end
    end

  type cbc_state = {
    key : key,
    iv : Word32.word array (* 4 words *)
  }

  fun newCbcState {key : key, iv : Word8Vector.vector} : cbc_state =
    if Word8Vector.length iv <> 16 then fail ("AES-IV-LEN", "AES-CBC IV must be 16 bytes")
    else
      let val (i0, i1, i2, i3) = loadVecWords (iv, 0)
      in {key = key, iv = Array.fromList [i0, i1, i2, i3]} end

  fun cbcEncryptBlocks ({key, iv} : cbc_state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, start, n) = Word8VectorSlice.base sl
      val () = if n mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-CBC input must be 16-byte aligned") else ()
      val out = Word8Array.array (n, 0w0)
      fun lp (off, c0, c1, c2, c3) =
        if off >= n then
          (Array.update (iv, 0, c0); Array.update (iv, 1, c1); Array.update (iv, 2, c2); Array.update (iv, 3, c3);
           Word8Array.vector out)
        else
          let
            val (p0, p1, p2, p3) = loadVecWords (vec, start + off)
            val (e0, e1, e2, e3) = encryptWords (key, Word32.xorb (p0, c0), Word32.xorb (p1, c1), Word32.xorb (p2, c2), Word32.xorb (p3, c3))
          in storeArrWords (out, off, (e0, e1, e2, e3)); lp (off + 16, e0, e1, e2, e3) end
    in lp (0, Array.sub (iv, 0), Array.sub (iv, 1), Array.sub (iv, 2), Array.sub (iv, 3)) end

  fun cbcDecryptBlocks ({key, iv} : cbc_state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, start, n) = Word8VectorSlice.base sl
      val () = if n mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-CBC input must be 16-byte aligned") else ()
      val out = Word8Array.array (n, 0w0)
      fun lp (off, c0, c1, c2, c3) =
        if off >= n then
          (Array.update (iv, 0, c0); Array.update (iv, 1, c1); Array.update (iv, 2, c2); Array.update (iv, 3, c3);
           Word8Array.vector out)
        else
          let
            val (k0, k1, k2, k3) = loadVecWords (vec, start + off)
            val (d0, d1, d2, d3) = decryptWords (key, k0, k1, k2, k3)
          in
            storeArrWords (out, off, (Word32.xorb (d0, c0), Word32.xorb (d1, c1), Word32.xorb (d2, c2), Word32.xorb (d3, c3)));
            lp (off + 16, k0, k1, k2, k3)
          end
    in lp (0, Array.sub (iv, 0), Array.sub (iv, 1), Array.sub (iv, 2), Array.sub (iv, 3)) end

  fun cbcEncrypt {key, iv, data} = cbcEncryptBlocks (newCbcState {key = key, iv = iv}, Word8VectorSlice.full data)
  fun cbcDecrypt {key, iv, data} = cbcDecryptBlocks (newCbcState {key = key, iv = iv}, Word8VectorSlice.full data)

  fun cbcEncryptZeroPad {key, iv, data} =
    let
      val n = Word8Vector.length data
      val paddedLen = if n = 0 then 0 else ((n + 15) div 16) * 16
      val padded = Word8Vector.tabulate (paddedLen, fn i => if i < n then Word8Vector.sub (data, i) else 0w0)
    in cbcEncrypt {key = key, iv = iv, data = padded} end

  fun cbcEncryptPkcs7 {key, iv, data} =
    let
      val n = Word8Vector.length data
      val padLen = 16 - (n mod 16)
      val padByte = Word8.fromInt padLen
      val padded = Word8Vector.tabulate (n + padLen, fn i => if i < n then Word8Vector.sub (data, i) else padByte)
    in cbcEncrypt {key = key, iv = iv, data = padded} end

  (* Constant-time PKCS#7 unpadding inspecting all 16 bytes of the final block *)
  fun cbcDecryptPkcs7 {key, iv, data} =
    let
      val pt = cbcDecrypt {key = key, iv = iv, data = data}
      val n = Word8Vector.length pt
      val () = if n = 0 orelse n mod 16 <> 0 then fail ("AES-PAD", "PKCS#7 plaintext must be non-empty 16-byte aligned") else ()
      val padByte = Word8Vector.sub (pt, n - 1)
      val padLen = Word8.toInt padByte
      val padW = Word32.fromInt padLen
      (* validRange = (1 <= padLen) and (padLen <= 16) *)
      val validGe1 = ConstantTime.lessThanU32 (0w0, padW)
      val validLe16 = ConstantTime.lessThanU32 (padW, 0w17)
      val rangeOk = Word32.andb (validGe1, validLe16)
      fun checkAll (i, badAcc) =
        if i = 16 then badAcc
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
      else fail ("AES-PAD", "invalid PKCS#7 padding")
    end

  fun cbcEncryptW3cPad {key, iv, padBytes, data} =
    let
      val n = Word8Vector.length data
      val padLen = 16 - (n mod 16)
      val pLen = Word8Vector.length padBytes
      val padded = Word8Vector.tabulate (n + padLen, fn i =>
        if i < n then Word8Vector.sub (data, i)
        else if i = n + padLen - 1 then Word8.fromInt padLen
        else let val j = i - n in if j < pLen then Word8Vector.sub (padBytes, j) else 0w0 end)
    in cbcEncrypt {key = key, iv = iv, data = padded} end

  fun cbcDecryptW3cPad {key, iv, data} =
    let
      val pt = cbcDecrypt {key = key, iv = iv, data = data}
      val n = Word8Vector.length pt
      val () = if n = 0 orelse n mod 16 <> 0 then fail ("AES-PAD", "W3C-padded plaintext must be non-empty 16-byte aligned") else ()
      val padLen = Word8.toInt (Word8Vector.sub (pt, n - 1))
    in
      if padLen < 1 orelse padLen > 16 then fail ("AES-PAD", "invalid W3C padding byte")
      else Word8VectorSlice.vector (Word8VectorSlice.slice (pt, 0, SOME (n - padLen)))
    end

  (* ---- CTR Modes (Big-Endian SP 800-38A & Little-Endian WinZip) ---- *)

  fun ctrCryptBE {key : key, iv16 : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    if Word8Vector.length iv16 <> 16 then fail ("AES-IV-LEN", "AES-CTR IV must be 16 bytes")
    else
      let
        val n = Word8Vector.length data
        val out = Word8Array.array (n, 0w0)
        val ctr = Word8Array.tabulate (16, fn i => Word8Vector.sub (iv16, i))
        val ks = Word8Array.array (16, 0w0)
        fun incBE i =
          if i < 0 then ()
          else
            let val v = Word8.+ (Word8Array.sub (ctr, i), 0w1)
            in Word8Array.update (ctr, i, v); if v = 0w0 then incBE (i - 1) else () end
        fun lp off =
          if off >= n then Word8Array.vector out
          else
            let
              val () = encryptBlockInto (key, ctr, ks)
              val take = Int.min (16, n - off)
              fun xr i =
                if i = take then ()
                else (Word8Array.update (out, off + i, Word8.xorb (Word8Vector.sub (data, off + i), Word8Array.sub (ks, i))); xr (i + 1))
            in xr 0; incBE 15; lp (off + 16) end
      in lp 0 end

  fun ctrCryptLE {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} : Word8Vector.vector =
    if IntInf.< (initialCounter, IntInf.fromInt 0) then
      fail ("AES-IV-LEN", "AES-CTR-LE initial counter must be non-negative")
    else
      let
        val n = Word8Vector.length data
        val out = Word8Array.array (n, 0w0)
        val ctr = Word8Array.array (16, 0w0)
        val ks = Word8Array.array (16, 0w0)
        fun loadCtr (v : IntInf.int) =
          let
            fun lp (16, _) = ()
              | lp (i, x) =
                  (Word8Array.update (ctr, i, Word8.fromInt (IntInf.toInt (IntInf.andb (x, IntInf.fromInt 255))));
                   lp (i + 1, IntInf.~>> (x, 0w8)))
          in lp (0, v) end
        fun incLE i =
          if i = 16 then ()
          else
            let val v = Word8.+ (Word8Array.sub (ctr, i), 0w1)
            in Word8Array.update (ctr, i, v); if v = 0w0 then incLE (i + 1) else () end
        val () = loadCtr initialCounter
        fun lp off =
          if off >= n then Word8Array.vector out
          else
            let
              val () = encryptBlockInto (key, ctr, ks)
              val take = Int.min (16, n - off)
              fun xr i =
                if i = take then ()
                else (Word8Array.update (out, off + i, Word8.xorb (Word8Vector.sub (data, off + i), Word8Array.sub (ks, i))); xr (i + 1))
            in xr 0; incLE 0; lp (off + 16) end
      in lp 0 end

  (* ---- NIST SP 800-38D AES-GCM with 8-bit Shoup GHASH Table ---- *)

  val gcmR : Word64.word = 0wxe100000000000000
  (* SP 800-38D section 5.2.1.1: max plaintext = (2^32 - 2) * 16 bytes; max IV/AAD = 2^61 - 1 bytes. *)
  val gcmMaxMsgBytes : Word64.word = 0wx0000000FFFFFFFE0
  val gcmMaxBitLenBytes : Word64.word = 0wx1FFFFFFFFFFFFFFF

  fun getU64BE (v : Word8Vector.vector, off : int) : Word64.word =
    let
      fun b k = Word64.<< (Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + k))), Word.fromInt ((7 - k) * 8))
    in Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                   Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7))) end

  fun getArrU64BE (arr : Word8Array.array, off : int) : Word64.word =
    let
      fun b k = Word64.<< (Word64.fromInt (Word8.toInt (Word8Array.sub (arr, off + k))), Word.fromInt ((7 - k) * 8))
    in Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                   Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7))) end

  fun putU64BE (arr : Word8Array.array, off : int, w : Word64.word) : unit =
    let
      fun lp 8 = ()
        | lp k =
            (Word8Array.update (arr, off + k, Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((7 - k) * 8)), 0wxFF))));
             lp (k + 1))
    in lp 0 end

  (* 8-bit Shoup reduction table for 8-bit right shifts in GF(2^128) *)
  val shoupRed8 : Word64.word vector = Vector.tabulate (256, fn i =>
    let
      fun lp (0, _, acc) = acc
        | lp (k, x, acc) =
            let
              val bit = Word64.andb (x, 0w1) <> 0w0
              val acc' = if bit then Word64.xorb (acc, Word64.>> (gcmR, Word.fromInt (k - 1))) else acc
            in lp (k - 1, Word64.>> (x, 0w1), acc') end
    in lp (8, Word64.fromInt i, 0w0) end)

  fun makeGhashTable (hVec : Word8Vector.vector) : (Word64.word * Word64.word) vector =
    let
      val h = (getU64BE (hVec, 0), getU64BE (hVec, 8))
      val tbl = Array.array (256, (0w0 : Word64.word, 0w0 : Word64.word))
      fun mulX (vh, vl) =
        let
          val lsb = Word64.andb (vl, 0w1) <> 0w0
          val vl' = Word64.orb (Word64.>> (vl, 0w1), Word64.<< (vh, 0w63))
          val vh' = Word64.>> (vh, 0w1)
        in (if lsb then Word64.xorb (vh', gcmR) else vh', vl') end
      (* In GCM bit ordering, bit 7 (0x80) = x^0 * H, bit 6 (0x40) = x^1 * H, ..., bit 0 (0x01) = x^7 * H *)
      fun fillPowers (bitPos, cur) =
        if bitPos = 0 then ()
        else (Array.update (tbl, bitPos, cur); fillPowers (bitPos div 2, mulX cur))
      val () = fillPowers (128, h)
      fun fillComb p2 =
        if p2 >= 256 then ()
        else
          let
            val (ph, pl) = Array.sub (tbl, p2)
            fun fillJ j =
              if j = p2 then ()
              else
                let val (th, tl) = Array.sub (tbl, j)
                in Array.update (tbl, p2 + j, (Word64.xorb (ph, th), Word64.xorb (pl, tl))); fillJ (j + 1) end
          in fillJ 1; fillComb (p2 * 2) end
      val () = fillComb 1
    in Array.vector tbl end

  fun ghashMul (tbl : (Word64.word * Word64.word) vector, (xh, xl) : Word64.word * Word64.word) : Word64.word * Word64.word =
    let
      fun walk64 (w : Word64.word, i : int, zh : Word64.word, zl : Word64.word) =
        if i = 8 then (zh, zl)
        else
          let
            val byte = Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (8 * i)), 0wxFF))
            val rem = Word64.toInt (Word64.andb (zl, 0wxFF))
            val zl' = Word64.orb (Word64.>> (zl, 0w8), Word64.<< (zh, 0w56))
            val zh' = Word64.xorb (Word64.>> (zh, 0w8), Vector.sub (shoupRed8, rem))
            val (th, tl) = Vector.sub (tbl, byte)
          in walk64 (w, i + 1, Word64.xorb (zh', th), Word64.xorb (zl', tl)) end
      val (z1h, z1l) = walk64 (xl, 0, 0w0, 0w0)
    in walk64 (xh, 0, z1h, z1l) end

  fun ghashUpdateBytes (tbl, (yh0, yl0), data : Word8Vector.vector) : Word64.word * Word64.word =
    let
      val n = Word8Vector.length data
      fun lp (off, yh, yl) =
        if off >= n then (yh, yl)
        else if off + 16 <= n then
          let
            val bh = getU64BE (data, off)
            val bl = getU64BE (data, off + 8)
            val (yh', yl') = ghashMul (tbl, (Word64.xorb (yh, bh), Word64.xorb (yl, bl)))
          in lp (off + 16, yh', yl') end
        else
          let
            val tmp = Word8Array.array (16, 0w0)
            val rem = n - off
            fun cp i = if i = rem then () else (Word8Array.update (tmp, i, Word8Vector.sub (data, off + i)); cp (i + 1))
            val () = cp 0
          in ghashMul (tbl, (Word64.xorb (yh, getArrU64BE (tmp, 0)), Word64.xorb (yl, getArrU64BE (tmp, 8)))) end
    in lp (0, yh0, yl0) end

  fun gcmDeriveJ0 (tbl, iv : Word8Vector.vector) : Word8Vector.vector =
    let val ivLen = Word8Vector.length iv
    in
      if ivLen = 0 orelse Word64.> (Word64.fromInt ivLen, gcmMaxBitLenBytes) then
        fail ("AES-IV-LEN", "AES-GCM IV length out of range")
      else if ivLen = 12 then
        Word8Vector.tabulate (16, fn i => if i < 12 then Word8Vector.sub (iv, i) else if i = 15 then 0w1 else 0w0)
      else
        let
          val (yh1, yl1) = ghashUpdateBytes (tbl, (0w0, 0w0), iv)
          val bitLen = Word64.* (Word64.fromInt ivLen, 0w8)
          val (yh2, yl2) = ghashMul (tbl, (yh1, Word64.xorb (yl1, bitLen)))
          val out = Word8Array.array (16, 0w0)
          val () = putU64BE (out, 0, yh2)
          val () = putU64BE (out, 8, yl2)
        in Word8Array.vector out end
    end

  fun gctr (k : key, icb : Word8Vector.vector, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val out = Word8Array.array (n, 0w0)
      val cb = Word8Array.tabulate (16, fn i => Word8Vector.sub (icb, i))
      val ks = Word8Array.array (16, 0w0)
      fun inc32 () =
        let
          fun lp i =
            if i < 12 then ()
            else
              let val v = Word8.+ (Word8Array.sub (cb, i), 0w1)
              in Word8Array.update (cb, i, v); if v = 0w0 then lp (i - 1) else () end
        in lp 15 end
      fun lp off =
        if off >= n then Word8Array.vector out
        else
          let
            val () = encryptBlockInto (k, cb, ks)
            val take = Int.min (16, n - off)
            fun xr i =
              if i = take then ()
              else (Word8Array.update (out, off + i, Word8.xorb (Word8Vector.sub (data, off + i), Word8Array.sub (ks, i))); xr (i + 1))
          in xr 0; inc32 (); lp (off + 16) end
    in lp 0 end

  fun inc32Vec (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val arr = Word8Array.tabulate (16, fn i => Word8Vector.sub (v, i))
      fun lp i =
        if i < 12 then ()
        else
          let val x = Word8.+ (Word8Array.sub (arr, i), 0w1)
          in Word8Array.update (arr, i, x); if x = 0w0 then lp (i - 1) else () end
    in lp 15; Word8Array.vector arr end

  fun gcmComputeTag (k : key, tbl, j0 : Word8Vector.vector, aad : Word8Vector.vector, ct : Word8Vector.vector) : Word8Vector.vector =
    let
      val (y1h, y1l) = ghashUpdateBytes (tbl, (0w0, 0w0), aad)
      val (y2h, y2l) = ghashUpdateBytes (tbl, (y1h, y1l), ct)
      val aadBits = Word64.* (Word64.fromInt (Word8Vector.length aad), 0w8)
      val ctBits = Word64.* (Word64.fromInt (Word8Vector.length ct), 0w8)
      val (sh, sl) = ghashMul (tbl, (Word64.xorb (y2h, aadBits), Word64.xorb (y2l, ctBits)))
      val sArr = Word8Array.array (16, 0w0)
      val () = putU64BE (sArr, 0, sh)
      val () = putU64BE (sArr, 8, sl)
      val eJ0 = encryptBlock (k, j0)
    in Word8Vector.tabulate (16, fn i => Word8.xorb (Word8Array.sub (sArr, i), Word8Vector.sub (eJ0, i))) end

  type gcm_key = {aesKey : key, ghashTbl : (Word64.word * Word64.word) vector}

  fun expandGcmKey (k : key) : gcm_key =
    let
      val h = encryptBlock (k, Word8Vector.tabulate (16, fn _ => 0w0))
    in {aesKey = k, ghashTbl = makeGhashTable h} end

  fun gcmEncryptWith {gcmKey = {aesKey, ghashTbl}, iv, aad, plaintext} =
    if Word64.> (Word64.fromInt (Word8Vector.length plaintext), gcmMaxMsgBytes)
       orelse Word64.> (Word64.fromInt (Word8Vector.length aad), gcmMaxBitLenBytes)
    then fail ("AES-GCM-LEN", "AES-GCM plaintext or AAD exceeds SP 800-38D length limit")
    else
      let
        val j0 = gcmDeriveJ0 (ghashTbl, iv)
        val ct = gctr (aesKey, inc32Vec j0, plaintext)
        val tag = gcmComputeTag (aesKey, ghashTbl, j0, aad, ct)
      in {ciphertext = ct, tag = tag} end

  fun gcmDecryptWith {gcmKey = {aesKey, ghashTbl}, iv, aad, ciphertext, tag} =
    if Word8Vector.length tag <> 16 then fail ("AES-GCM-TAG", "AES-GCM tag must be 16 bytes")
    else if Word64.> (Word64.fromInt (Word8Vector.length ciphertext), gcmMaxMsgBytes)
            orelse Word64.> (Word64.fromInt (Word8Vector.length aad), gcmMaxBitLenBytes)
    then fail ("AES-GCM-LEN", "AES-GCM ciphertext or AAD exceeds SP 800-38D length limit")
    else
      let
        val j0 = gcmDeriveJ0 (ghashTbl, iv)
        val expected = gcmComputeTag (aesKey, ghashTbl, j0, aad, ciphertext)
      in
        if ConstantTime.equalBytes (expected, tag) then gctr (aesKey, inc32Vec j0, ciphertext)
        else fail ("AES-GCM-TAG", "AES-GCM authentication tag mismatch")
      end

  fun gcmEncrypt {key, iv, aad, plaintext} =
    gcmEncryptWith {gcmKey = expandGcmKey key, iv = iv, aad = aad, plaintext = plaintext}

  fun gcmDecrypt {key, iv, aad, ciphertext, tag} =
    gcmDecryptWith {gcmKey = expandGcmKey key, iv = iv, aad = aad, ciphertext = ciphertext, tag = tag}

  (* ---- RFC 3610 AES-CCM & AES-CCM_8 (TLS 1.3 RFC 8446) ---- *)

  fun ccmValidateParams (nonceLen : int, tagLen : int, msgLen : int) : int =
    let
      val () = if nonceLen < 7 orelse nonceLen > 13 then fail ("AES-CCM-NONCE", "AES-CCM nonce must be 7..13 bytes") else ()
      val () = if tagLen < 4 orelse tagLen > 16 orelse tagLen mod 2 <> 0 then fail ("AES-CCM-TAGLEN", "AES-CCM tagLen must be even in 4..16") else ()
      val L = 15 - nonceLen
      val msgLen64 = Word64.fromInt msgLen
      val () =
        if L < 8 andalso Word64.>= (msgLen64, Word64.<< (0w1, Word.fromInt (8 * L))) then
          fail ("AES-CCM-LEN", "AES-CCM message exceeds nonce length field capacity")
        else ()
    in L end

  fun ccmCbcMac (k : key, nonce : Word8Vector.vector, aad : Word8Vector.vector, pt : Word8Vector.vector, tagLen : int, L : int) : Word8Vector.vector =
    let
      val nLen = Word8Vector.length nonce
      val aLen = Word8Vector.length aad
      val pLen = Word8Vector.length pt
      val flags =
        Word8.orb (if aLen > 0 then 0wx40 else 0w0,
                   Word8.orb (Word8.<< (Word8.fromInt ((tagLen - 2) div 2), 0w3),
                              Word8.fromInt (L - 1)))
      val b0 = Word8Array.array (16, 0w0)
      val () = Word8Array.update (b0, 0, flags)
      fun cpNonce i = if i = nLen then () else (Word8Array.update (b0, 1 + i, Word8Vector.sub (nonce, i)); cpNonce (i + 1))
      val () = cpNonce 0
      fun putLen (i : int, v : Word64.word) =
        if i = 0 then ()
        else
          (Word8Array.update (b0, 15 - (L - i), Word8.fromInt (Word64.toInt (Word64.andb (v, 0wxFF))));
           putLen (i - 1, Word64.>> (v, 0w8)))
      val () = putLen (L, Word64.fromInt pLen)
      val mac = Word8Array.array (16, 0w0)
      val () = encryptBlockInto (k, b0, mac)

      fun feedMacBytes (bytes : Word8Vector.vector) =
        let
          val m = Word8Vector.length bytes
          fun lp off =
            if off >= m then ()
            else
              let
                val take = Int.min (16, m - off)
                fun xr i =
                  if i = take then ()
                  else (Word8Array.update (mac, i, Word8.xorb (Word8Array.sub (mac, i), Word8Vector.sub (bytes, off + i))); xr (i + 1))
                val () = xr 0
                val () = encryptBlockInto (k, mac, mac)
              in lp (off + 16) end
        in lp 0 end

      val () =
        if aLen > 0 then
          let
            val a64 = Word64.fromInt aLen
            fun byteAt sh = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (a64, sh), 0wxFF)))
            val hdr =
              if Word64.< (a64, 0wxFF00) then
                Word8Vector.fromList [byteAt 0w8, byteAt 0w0]
              else if Word64.< (a64, 0wx100000000) then
                Word8Vector.fromList [0wxFF, 0wxFE, byteAt 0w24, byteAt 0w16, byteAt 0w8, byteAt 0w0]
              else
                Word8Vector.fromList [
                  0wxFF, 0wxFF,
                  byteAt 0w56, byteAt 0w48, byteAt 0w40, byteAt 0w32,
                  byteAt 0w24, byteAt 0w16, byteAt 0w8, byteAt 0w0]
          in feedMacBytes (Word8Vector.concat [hdr, aad]) end
        else ()
      val () = feedMacBytes pt
    in Word8Array.vector mac end

  fun ccmCtrCrypt (k : key, nonce : Word8Vector.vector, L : int, data : Word8Vector.vector) : Word8Vector.vector * Word8Vector.vector =
    let
      val nLen = Word8Vector.length nonce
      val m = Word8Vector.length data
      val ctr = Word8Array.array (16, 0w0)
      val () = Word8Array.update (ctr, 0, Word8.fromInt (L - 1))
      fun cpN i = if i = nLen then () else (Word8Array.update (ctr, 1 + i, Word8Vector.sub (nonce, i)); cpN (i + 1))
      val () = cpN 0
      val s0 = Word8Array.array (16, 0w0)
      val () = encryptBlockInto (k, ctr, s0)
      val s0Vec = Word8Array.vector s0
      val out = Word8Array.array (m, 0w0)
      val ks = Word8Array.array (16, 0w0)
      fun incCtr () =
        let
          fun lp i =
            if i < 16 - L then ()
            else
              let val v = Word8.+ (Word8Array.sub (ctr, i), 0w1)
              in Word8Array.update (ctr, i, v); if v = 0w0 then lp (i - 1) else () end
        in lp 15 end
      fun lp off =
        if off >= m then (Word8Array.vector out, s0Vec)
        else
          let
            val () = incCtr ()
            val () = encryptBlockInto (k, ctr, ks)
            val take = Int.min (16, m - off)
            fun xr i =
              if i = take then ()
              else (Word8Array.update (out, off + i, Word8.xorb (Word8Vector.sub (data, off + i), Word8Array.sub (ks, i))); xr (i + 1))
          in xr 0; lp (off + 16) end
    in lp 0 end

  fun ccmEncrypt {key, nonce, aad, plaintext, tagLen} =
    let
      val L = ccmValidateParams (Word8Vector.length nonce, tagLen, Word8Vector.length plaintext)
      val mac = ccmCbcMac (key, nonce, aad, plaintext, tagLen, L)
      val (ct, s0) = ccmCtrCrypt (key, nonce, L, plaintext)
      val tag = Word8Vector.tabulate (tagLen, fn i => Word8.xorb (Word8Vector.sub (mac, i), Word8Vector.sub (s0, i)))
    in {ciphertext = ct, tag = tag} end

  fun ccmDecrypt {key, nonce, aad, ciphertext, tag} =
    let
      val tagLen = Word8Vector.length tag
      val L = ccmValidateParams (Word8Vector.length nonce, tagLen, Word8Vector.length ciphertext)
      val (pt, s0) = ccmCtrCrypt (key, nonce, L, ciphertext)
      val mac = ccmCbcMac (key, nonce, aad, pt, tagLen, L)
      val expected = Word8Vector.tabulate (tagLen, fn i => Word8.xorb (Word8Vector.sub (mac, i), Word8Vector.sub (s0, i)))
    in
      if ConstantTime.equalBytes (expected, tag) then pt
      else fail ("AES-CCM-TAG", "AES-CCM authentication tag mismatch")
    end

  (* ---- RFC 3394 AES-KW and RFC 5649 AES-KWP ---- *)

  fun kwWrapCore (kek : key, iv8 : Word64.word, blocks : Word64.word array, n : int) : Word8Vector.vector =
    let
      val aRef = ref iv8
      val buf = Word8Array.array (16, 0w0)
      val out = Word8Array.array (16, 0w0)
      fun outer j =
        if j = 6 then ()
        else
          let
            fun inner i =
              if i >= n then ()
              else
                let
                  val () = putU64BE (buf, 0, !aRef)
                  val () = putU64BE (buf, 8, Array.sub (blocks, i))
                  val () = encryptBlockInto (kek, buf, out)
                  val t = Word64.fromInt (n * j + i + 1)
                in
                  aRef := Word64.xorb (getArrU64BE (out, 0), t);
                  Array.update (blocks, i, getArrU64BE (out, 8));
                  inner (i + 1)
                end
          in inner 0; outer (j + 1) end
      val () = outer 0
      val res = Word8Array.array ((n + 1) * 8, 0w0)
      val () = putU64BE (res, 0, !aRef)
      fun dump i = if i >= n then Word8Array.vector res else (putU64BE (res, (i + 1) * 8, Array.sub (blocks, i)); dump (i + 1))
    in dump 0 end

  fun kwUnwrapCore (kek : key, ct : Word8Vector.vector) : Word64.word * Word8Vector.vector =
    let
      val cLen = Word8Vector.length ct
      val () = if cLen < 24 orelse cLen mod 8 <> 0 then fail ("AES-KW-LEN", "AES-KW ciphertext must be >= 24 bytes and 8-byte aligned") else ()
      val n = (cLen div 8) - 1
      val aRef = ref (getU64BE (ct, 0))
      val blocks = Array.tabulate (n, fn i => getU64BE (ct, (i + 1) * 8))
      val buf = Word8Array.array (16, 0w0)
      val out = Word8Array.array (16, 0w0)
      fun outer j =
        if j < 0 then ()
        else
          let
            fun inner i =
              if i < 0 then ()
              else
                let
                  val t = Word64.fromInt (n * j + i + 1)
                  val () = putU64BE (buf, 0, Word64.xorb (!aRef, t))
                  val () = putU64BE (buf, 8, Array.sub (blocks, i))
                  val () = decryptBlockInto (kek, buf, out)
                in
                  aRef := getArrU64BE (out, 0);
                  Array.update (blocks, i, getArrU64BE (out, 8));
                  inner (i - 1)
                end
          in inner (n - 1); outer (j - 1) end
      val () = outer 5
      val res = Word8Array.array (n * 8, 0w0)
      fun dump i = if i >= n then (!aRef, Word8Array.vector res) else (putU64BE (res, i * 8, Array.sub (blocks, i)); dump (i + 1))
    in dump 0 end

  val kwDefaultIv : Word64.word = 0wxA6A6A6A6A6A6A6A6

  fun keyWrap {kek, plaintext} =
    let
      val len = Word8Vector.length plaintext
      val () = if len < 16 orelse len mod 8 <> 0 then fail ("AES-KW-LEN", "AES-KW plaintext must be >= 16 bytes and 8-byte aligned") else ()
      val n = len div 8
      val blocks = Array.tabulate (n, fn i => getU64BE (plaintext, i * 8))
    in kwWrapCore (kek, kwDefaultIv, blocks, n) end

  fun keyUnwrap {kek, ciphertext} =
    let val (aiv, pt) = kwUnwrapCore (kek, ciphertext)
    in
      if aiv = kwDefaultIv then pt
      else fail ("AES-KW-TAG", "AES-KW integrity check failed")
    end

  fun keyWrapPad {kek, plaintext} =
    let
      val mLen = Word8Vector.length plaintext
      val () =
        if mLen < 1 orelse Word64.> (Word64.fromInt mLen, 0wxFFFFFFFF) then
          fail ("AES-KWP-LEN", "AES-KWP plaintext length must be in 1..2^32-1")
        else ()
      val aiv = Word64.orb (0wxA65959A600000000, Word64.fromInt mLen)
      val padLen = (8 - (mLen mod 8)) mod 8
      val padded = Word8Vector.tabulate (mLen + padLen, fn i => if i < mLen then Word8Vector.sub (plaintext, i) else 0w0)
    in
      if Word8Vector.length padded = 8 then
        let
          val b = Word8Array.array (16, 0w0)
          val () = putU64BE (b, 0, aiv)
          val () = putU64BE (b, 8, getU64BE (padded, 0))
        in encryptBlock (kek, Word8Array.vector b) end
      else
        let
          val n = Word8Vector.length padded div 8
          val blocks = Array.tabulate (n, fn i => getU64BE (padded, i * 8))
        in kwWrapCore (kek, aiv, blocks, n) end
    end

  fun keyUnwrapPad {kek, ciphertext} =
    let
      val cLen = Word8Vector.length ciphertext
      val () = if cLen < 16 orelse cLen mod 8 <> 0 then fail ("AES-KWP-LEN", "AES-KWP ciphertext must be >= 16 bytes and 8-byte aligned") else ()
      val (aiv, padded) =
        if cLen = 16 then
          let val blk = decryptBlock (kek, ciphertext)
          in (getU64BE (blk, 0), Word8VectorSlice.vector (Word8VectorSlice.slice (blk, 8, SOME 8))) end
        else kwUnwrapCore (kek, ciphertext)
      (* Constant-time validation of RFC 5649 AIV prefix, length range, and zero padding *)
      val prefix = Word64.>> (aiv, 0w32)
      val prefDiff = Word64.xorb (prefix, 0wxA65959A6)
      val prefBad = Word64.>> (Word64.orb (prefDiff, Word64.- (0w0, prefDiff)), 0w63)
      val mLen64 = Word64.andb (aiv, 0wxFFFFFFFF)
      val pLen = Word8Vector.length padded
      val diff64 = Word64.- (Word64.fromInt pLen, mLen64)
      val diffHi = Word64.>> (diff64, 0w3)
      val rangeBad = Word64.>> (Word64.orb (diffHi, Word64.- (0w0, diffHi)), 0w63)
      val padLen32 = Word32.fromInt (Word64.toInt (Word64.andb (diff64, 0w7)))
      fun checkPad (i, badAcc) =
        if i = 7 then badAcc
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (padded, pLen - 1 - i)))
            val inPad = ConstantTime.lessThanU32 (Word32.fromInt i, padLen32)
            val mask = Word32.- (0w0, inPad)
          in checkPad (i + 1, Word32.orb (badAcc, Word32.andb (mask, b))) end
      val padBytesBad = Word64.fromInt (ConstantTime.isNonZeroInt (Word32.toInt (checkPad (0, 0w0))))
      val anyBad = Word64.orb (prefBad, Word64.orb (rangeBad, padBytesBad))
    in
      if anyBad = 0w0 then
        Word8VectorSlice.vector (Word8VectorSlice.slice (padded, 0, SOME (pLen - Word32.toInt padLen32)))
      else fail ("AES-KWP-TAG", "AES-KWP integrity check failed")
    end
end
