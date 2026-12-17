(* ChaCha20: RFC 8439 ChaCha20, XChaCha20, Poly1305, and ChaCha20-Poly1305 AEAD
   (docs/plans/lib/pki.md, M2).

   Implements: CHACHA20 *)
structure ChaCha20 :> CHACHA20 =
struct
  exception ChaChaError of {code : string, message : string}
  fun fail (c, m) = raise ChaChaError {code = c, message = m}

  fun rotl32 (x : Word32.word, n : word) : Word32.word =
    Word32.orb (Word32.<< (x, n), Word32.>> (x, Word.- (0w32, n)))

  fun getU32LE (v : Word8Vector.vector, off : int) : Word32.word =
    Word32.orb (Word32.orb (Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off))),
                            Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1))), 0w8)),
                Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2))), 0w16),
                            Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3))), 0w24)))

  fun putU32LE (arr : Word8Array.array, off : int, w : Word32.word) : unit =
    (Word8Array.update (arr, off,     Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
     Word8Array.update (arr, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     Word8Array.update (arr, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     Word8Array.update (arr, off + 3, Word8.fromInt (Word32.toInt (Word32.>> (w, 0w24)))))

  fun qr (s : Word32.word array, a, b, c, d) : unit =
    let
      val va = Word32.+ (Array.sub (s, a), Array.sub (s, b))
      val vd = rotl32 (Word32.xorb (Array.sub (s, d), va), 0w16)
      val vc = Word32.+ (Array.sub (s, c), vd)
      val vb = rotl32 (Word32.xorb (Array.sub (s, b), vc), 0w12)
      val va2 = Word32.+ (va, vb)
      val vd2 = rotl32 (Word32.xorb (vd, va2), 0w8)
      val vc2 = Word32.+ (vc, vd2)
      val vb2 = rotl32 (Word32.xorb (vb, vc2), 0w7)
    in
      Array.update (s, a, va2); Array.update (s, b, vb2);
      Array.update (s, c, vc2); Array.update (s, d, vd2)
    end

  fun rounds20 (s : Word32.word array) : unit =
    let
      fun lp 0 = ()
        | lp r =
            (qr (s, 0, 4,  8, 12); qr (s, 1, 5,  9, 13); qr (s, 2, 6, 10, 14); qr (s, 3, 7, 11, 15);
             qr (s, 0, 5, 10, 15); qr (s, 1, 6, 11, 12); qr (s, 2, 7,  8, 13); qr (s, 3, 4,  9, 14);
             lp (r - 1))
    in lp 10 end

  fun initState (key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector) : Word32.word array =
    Array.fromList [
      0wx61707865, 0wx3320646e, 0wx79622d32, 0wx6b206574,
      getU32LE (key, 0),  getU32LE (key, 4),  getU32LE (key, 8),  getU32LE (key, 12),
      getU32LE (key, 16), getU32LE (key, 20), getU32LE (key, 24), getU32LE (key, 28),
      counter, getU32LE (nonce12, 0), getU32LE (nonce12, 4), getU32LE (nonce12, 8)
    ]

  fun blockInto (init : Word32.word array, work : Word32.word array, dst : Word8Array.array) : unit =
    let
      fun cp i = if i = 16 then () else (Array.update (work, i, Array.sub (init, i)); cp (i + 1))
      val () = cp 0
      val () = rounds20 work
      fun dump i = if i = 16 then () else (putU32LE (dst, 4 * i, Word32.+ (Array.sub (work, i), Array.sub (init, i))); dump (i + 1))
    in dump 0 end

  fun block {key, counter, nonce12} =
    if Word8Vector.length key <> 32 then fail ("CHACHA-KEY", "ChaCha20 key must be 32 bytes")
    else if Word8Vector.length nonce12 <> 12 then fail ("CHACHA-NONCE", "ChaCha20 nonce must be 12 bytes")
    else
      let
        val init = initState (key, counter, nonce12)
        val work = Array.array (16, 0w0 : Word32.word)
        val dst = Word8Array.array (64, 0w0)
      in blockInto (init, work, dst); Word8Array.vector dst end

  fun crypt {key, counter, nonce12, data} =
    if Word8Vector.length key <> 32 then fail ("CHACHA-KEY", "ChaCha20 key must be 32 bytes")
    else if Word8Vector.length nonce12 <> 12 then fail ("CHACHA-NONCE", "ChaCha20 nonce must be 12 bytes")
    else
      let
        val n = Word8Vector.length data
        val out = Word8Array.array (n, 0w0)
        val init = initState (key, counter, nonce12)
        val work = Array.array (16, 0w0 : Word32.word)
        val ks = Word8Array.array (64, 0w0)
        fun lp (off, ctr) =
          if off >= n then Word8Array.vector out
          else
            let
              val () = Array.update (init, 12, ctr)
              val () = blockInto (init, work, ks)
              val take = Int.min (64, n - off)
              fun xr i =
                if i = take then ()
                else (Word8Array.update (out, off + i, Word8.xorb (Word8Vector.sub (data, off + i), Word8Array.sub (ks, i))); xr (i + 1))
            in xr 0; lp (off + 64, Word32.+ (ctr, 0w1)) end
      in lp (0, counter) end

  fun hchacha20 {key, nonce16} =
    if Word8Vector.length key <> 32 then fail ("CHACHA-KEY", "HChaCha20 key must be 32 bytes")
    else if Word8Vector.length nonce16 <> 16 then fail ("CHACHA-NONCE", "HChaCha20 nonce must be 16 bytes")
    else
      let
        val s = Array.fromList [
          0wx61707865, 0wx3320646e, 0wx79622d32, 0wx6b206574,
          getU32LE (key, 0),  getU32LE (key, 4),  getU32LE (key, 8),  getU32LE (key, 12),
          getU32LE (key, 16), getU32LE (key, 20), getU32LE (key, 24), getU32LE (key, 28),
          getU32LE (nonce16, 0), getU32LE (nonce16, 4), getU32LE (nonce16, 8), getU32LE (nonce16, 12)
        ]
        val () = rounds20 s
        val out = Word8Array.array (32, 0w0)
        val () = (putU32LE (out, 0, Array.sub (s, 0));  putU32LE (out, 4, Array.sub (s, 1));
                  putU32LE (out, 8, Array.sub (s, 2));  putU32LE (out, 12, Array.sub (s, 3));
                  putU32LE (out, 16, Array.sub (s, 12)); putU32LE (out, 20, Array.sub (s, 13));
                  putU32LE (out, 24, Array.sub (s, 14)); putU32LE (out, 28, Array.sub (s, 15)))
      in Word8Array.vector out end

  fun xchacha20Crypt {key, counter, nonce24, data} =
    if Word8Vector.length nonce24 <> 24 then fail ("CHACHA-NONCE", "XChaCha20 nonce must be 24 bytes")
    else
      let
        val subkey = hchacha20 {key = key, nonce16 = Word8VectorSlice.vector (Word8VectorSlice.slice (nonce24, 0, SOME 16))}
        val n12 = Word8Vector.tabulate (12, fn i => if i < 4 then 0w0 else Word8Vector.sub (nonce24, 12 + i))
      in crypt {key = subkey, counter = counter, nonce12 = n12, data = data} end

  (* ---- RFC 8439 Section 2.5 Poly1305 (exact GMP IntInf arithmetic mod 2^130 - 5) ---- *)

  val polyP : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w130), IntInf.fromInt 5)
  val clampMask : IntInf.int =
    let
      val bs = Word8Vector.fromList [
        0wxFF, 0wxFF, 0wxFF, 0wx0F, 0wxFC, 0wxFF, 0wxFF, 0wx0F,
        0wxFC, 0wxFF, 0wxFF, 0wx0F, 0wxFC, 0wxFF, 0wxFF, 0wx0F]
      fun le (i, acc) =
        if i < 0 then acc
        else le (i - 1, IntInf.+ (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt (Word8Vector.sub (bs, i)))))
    in le (15, IntInf.fromInt 0) end

  fun leBytesToIntInf (v : Word8Vector.vector, off : int, len : int) : IntInf.int =
    let
      fun lp (i, acc) =
        if i < 0 then acc
        else lp (i - 1, IntInf.+ (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt (Word8Vector.sub (v, off + i)))))
    in lp (len - 1, IntInf.fromInt 0) end

  fun poly1305 {key32 : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    if Word8Vector.length key32 <> 32 then fail ("POLY1305-KEY", "Poly1305 key must be 32 bytes")
    else
      let
        val r = IntInf.andb (leBytesToIntInf (key32, 0, 16), clampMask)
        val s = leBytesToIntInf (key32, 16, 16)
        val n = Word8Vector.length data
        val one = IntInf.fromInt 1
        fun lp (off, acc) =
          if off >= n then acc
          else
            let
              val take = Int.min (16, n - off)
              val blk = IntInf.+ (leBytesToIntInf (data, off, take), IntInf.<< (one, Word.fromInt (8 * take)))
              val acc' = IntInf.mod (IntInf.* (IntInf.+ (acc, blk), r), polyP)
            in lp (off + 16, acc') end
        val total = IntInf.+ (lp (0, IntInf.fromInt 0), s)
      in
        Word8Vector.tabulate (16, fn i =>
          Word8.fromInt (IntInf.toInt (IntInf.andb (IntInf.~>> (total, Word.fromInt (8 * i)), IntInf.fromInt 255))))
      end

  fun le64Vec (x : int) : Word8Vector.vector =
    let val w = Word64.fromInt x
    in Word8Vector.tabulate (8, fn i => Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (8 * i)), 0wxFF)))) end

  fun pad16Vec (len : int) : Word8Vector.vector =
    let val r = (16 - (len mod 16)) mod 16
    in Word8Vector.tabulate (r, fn _ => 0w0) end

  fun computeAeadTag (key, nonce12, aad, ct) : Word8Vector.vector =
    let
      val otkFull = block {key = key, counter = 0w0, nonce12 = nonce12}
      val otk = Word8VectorSlice.vector (Word8VectorSlice.slice (otkFull, 0, SOME 32))
      val macData = Word8Vector.concat [
        aad, pad16Vec (Word8Vector.length aad),
        ct, pad16Vec (Word8Vector.length ct),
        le64Vec (Word8Vector.length aad),
        le64Vec (Word8Vector.length ct)
      ]
    in poly1305 {key32 = otk, data = macData} end

  fun aeadEncrypt {key, nonce12, aad, plaintext} =
    let
      val ct = crypt {key = key, counter = 0w1, nonce12 = nonce12, data = plaintext}
      val tag = computeAeadTag (key, nonce12, aad, ct)
    in {ciphertext = ct, tag = tag} end

  fun aeadDecrypt {key, nonce12, aad, ciphertext, tag} =
    if Word8Vector.length tag <> 16 then fail ("CHACHA-TAG", "ChaCha20-Poly1305 tag must be 16 bytes")
    else
      let val expected = computeAeadTag (key, nonce12, aad, ciphertext)
      in
        if ConstantTime.equalBytes (expected, tag) then
          crypt {key = key, counter = 0w1, nonce12 = nonce12, data = ciphertext}
        else fail ("CHACHA-TAG", "ChaCha20-Poly1305 authentication tag mismatch")
      end
end
