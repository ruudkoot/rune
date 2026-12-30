(* ChaCha20: RFC 8439 ChaCha20, XChaCha20, Poly1305, and ChaCha20-Poly1305 AEAD
   (docs/plans/lib/pki.md, M2).

   Implements: CHACHA20 *)
structure ChaCha20 :> CHACHA20 =
struct
  fun fail (c, m) = raise CryptoError.CryptoError {code = c, message = m}

  fun rotl32 (x : Word32.word, n : word) : Word32.word =
    Word32.orb (Word32.<< (x, n), Word32.>> (x, Word.- (0w32, n)))

  val getU32LE = Binary.getU32LE
  val putU32LE = Binary.setU32LE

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
        val () =
          if n > 0 then
            let
              val blocks = Word64.fromInt ((n + 63) div 64)
              val ctr64 = Word64.fromLarge (Word32.toLarge counter)
            in
              if Word64.> (Word64.+ (ctr64, blocks), 0wx100000000) then
                fail ("CHACHA-CTR", "ChaCha20 32-bit block counter overflow")
              else ()
            end
          else ()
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

  (* ---- RFC 8439 Section 2.5 Poly1305 (constant-time 5x26-bit Word64 arithmetic) ---- *)

  fun u32le64 (v : Word8Vector.vector, off : int) : Word64.word =
    Word64.fromLarge (Word32.toLarge (getU32LE (v, off)))

  fun arrU32le64 (arr : Word8Array.array, off : int) : Word64.word =
    let
      fun b k = Word64.<< (Word64.fromInt (Word8.toInt (Word8Array.sub (arr, off + k))), Word.fromInt (8 * k))
    in Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)) end

  fun poly1305Chunks (key32 : Word8Vector.vector, chunks : (Word8Vector.vector * bool) list) : Word8Vector.vector =
    if Word8Vector.length key32 <> 32 then fail ("POLY1305-KEY", "Poly1305 key must be 32 bytes")
    else
      let
        val t0 = u32le64 (key32, 0)
        val t1 = u32le64 (key32, 4)
        val t2 = u32le64 (key32, 8)
        val t3 = u32le64 (key32, 12)
        val r0 = Word64.andb (t0, 0wx03FFFFFF)
        val r1 = Word64.andb (Word64.orb (Word64.>> (t0, 0w26), Word64.<< (t1, 0w6)), 0wx03FFFF03)
        val r2 = Word64.andb (Word64.orb (Word64.>> (t1, 0w20), Word64.<< (t2, 0w12)), 0wx03FFC0FF)
        val r3 = Word64.andb (Word64.orb (Word64.>> (t2, 0w14), Word64.<< (t3, 0w18)), 0wx03F03FFF)
        val r4 = Word64.andb (Word64.>> (t3, 0w8), 0wx000FFFFF)
        val s1 = Word64.* (r1, 0w5)
        val s2 = Word64.* (r2, 0w5)
        val s3 = Word64.* (r3, 0w5)
        val s4 = Word64.* (r4, 0w5)
        val mask26 : Word64.word = 0wx03FFFFFF

        fun stepBlock (h0, h1, h2, h3, h4, w0, w1, w2, w3, hibit) =
          let
            val a0 = Word64.+ (h0, Word64.andb (w0, mask26))
            val a1 = Word64.+ (h1, Word64.andb (Word64.orb (Word64.>> (w0, 0w26), Word64.<< (w1, 0w6)), mask26))
            val a2 = Word64.+ (h2, Word64.andb (Word64.orb (Word64.>> (w1, 0w20), Word64.<< (w2, 0w12)), mask26))
            val a3 = Word64.+ (h3, Word64.andb (Word64.orb (Word64.>> (w2, 0w14), Word64.<< (w3, 0w18)), mask26))
            val a4 = Word64.+ (h4, Word64.orb (Word64.>> (w3, 0w8), hibit))
            val d0 = Word64.+ (Word64.+ (Word64.+ (Word64.* (a0, r0), Word64.* (a1, s4)), Word64.+ (Word64.* (a2, s3), Word64.* (a3, s2))), Word64.* (a4, s1))
            val d1 = Word64.+ (Word64.+ (Word64.+ (Word64.* (a0, r1), Word64.* (a1, r0)), Word64.+ (Word64.* (a2, s4), Word64.* (a3, s3))), Word64.* (a4, s2))
            val d2 = Word64.+ (Word64.+ (Word64.+ (Word64.* (a0, r2), Word64.* (a1, r1)), Word64.+ (Word64.* (a2, r0), Word64.* (a3, s4))), Word64.* (a4, s3))
            val d3 = Word64.+ (Word64.+ (Word64.+ (Word64.* (a0, r3), Word64.* (a1, r2)), Word64.+ (Word64.* (a2, r1), Word64.* (a3, r0))), Word64.* (a4, s4))
            val d4 = Word64.+ (Word64.+ (Word64.+ (Word64.* (a0, r4), Word64.* (a1, r3)), Word64.+ (Word64.* (a2, r2), Word64.* (a3, r1))), Word64.* (a4, r0))
            val c0 = Word64.>> (d0, 0w26)
            val b0 = Word64.andb (d0, mask26)
            val d1' = Word64.+ (d1, c0)
            val c1 = Word64.>> (d1', 0w26)
            val b1 = Word64.andb (d1', mask26)
            val d2' = Word64.+ (d2, c1)
            val c2 = Word64.>> (d2', 0w26)
            val b2 = Word64.andb (d2', mask26)
            val d3' = Word64.+ (d3, c2)
            val c3 = Word64.>> (d3', 0w26)
            val b3 = Word64.andb (d3', mask26)
            val d4' = Word64.+ (d4, c3)
            val c4 = Word64.>> (d4', 0w26)
            val b4 = Word64.andb (d4', mask26)
            val b0' = Word64.+ (b0, Word64.* (c4, 0w5))
            val c5 = Word64.>> (b0', 0w26)
          in (Word64.andb (b0', mask26), Word64.+ (b1, c5), b2, b3, b4) end

        fun feedChunk (data : Word8Vector.vector, pad16 : bool, st) =
          let
            val n = Word8Vector.length data
            fun lp (off, (h0, h1, h2, h3, h4)) =
              if off >= n then (h0, h1, h2, h3, h4)
              else if off + 16 <= n then
                lp (off + 16,
                    stepBlock (h0, h1, h2, h3, h4,
                               u32le64 (data, off), u32le64 (data, off + 4),
                               u32le64 (data, off + 8), u32le64 (data, off + 12),
                               0wx01000000))
              else
                let
                  val rem = n - off
                  val blk = Word8Array.array (16, 0w0)
                  fun cp i = if i = rem then () else (Word8Array.update (blk, i, Word8Vector.sub (data, off + i)); cp (i + 1))
                  val () = cp 0
                  val hibit =
                    if pad16 then 0wx01000000
                    else (Word8Array.update (blk, rem, 0w1); 0w0)
                in
                  stepBlock (h0, h1, h2, h3, h4,
                             arrU32le64 (blk, 0), arrU32le64 (blk, 4),
                             arrU32le64 (blk, 8), arrU32le64 (blk, 12),
                             hibit)
                end
          in lp (0, st) end

        fun feedAll ([], st) = st
          | feedAll ((d, p) :: rest, st) = feedAll (rest, feedChunk (d, p, st))

        val (h0, h1, h2, h3, h4) = feedAll (chunks, (0w0, 0w0, 0w0, 0w0, 0w0))
        (* Final carry chain *)
        val c1 = Word64.>> (h1, 0w26)
        val h1a = Word64.andb (h1, mask26)
        val h2a = Word64.+ (h2, c1)
        val c2 = Word64.>> (h2a, 0w26)
        val h2b = Word64.andb (h2a, mask26)
        val h3a = Word64.+ (h3, c2)
        val c3 = Word64.>> (h3a, 0w26)
        val h3b = Word64.andb (h3a, mask26)
        val h4a = Word64.+ (h4, c3)
        val c4 = Word64.>> (h4a, 0w26)
        val h4b = Word64.andb (h4a, mask26)
        val h0a = Word64.+ (h0, Word64.* (c4, 0w5))
        val c0 = Word64.>> (h0a, 0w26)
        val h0b = Word64.andb (h0a, mask26)
        val h1b = Word64.+ (h1a, c0)

        (* Constant-time conditional subtraction of 2^130 - 5 *)
        val g0a = Word64.+ (h0b, 0w5)
        val gc0 = Word64.>> (g0a, 0w26)
        val g0 = Word64.andb (g0a, mask26)
        val g1a = Word64.+ (h1b, gc0)
        val gc1 = Word64.>> (g1a, 0w26)
        val g1 = Word64.andb (g1a, mask26)
        val g2a = Word64.+ (h2b, gc1)
        val gc2 = Word64.>> (g2a, 0w26)
        val g2 = Word64.andb (g2a, mask26)
        val g3a = Word64.+ (h3b, gc2)
        val gc3 = Word64.>> (g3a, 0w26)
        val g3 = Word64.andb (g3a, mask26)
        val g4 = Word64.- (Word64.+ (h4b, gc3), 0wx04000000)

        val mask = Word64.- (Word64.>> (g4, 0w63), 0w1)
        val nmask = Word64.notb mask
        val fh0 = Word64.orb (Word64.andb (h0b, nmask), Word64.andb (g0, mask))
        val fh1 = Word64.orb (Word64.andb (h1b, nmask), Word64.andb (g1, mask))
        val fh2 = Word64.orb (Word64.andb (h2b, nmask), Word64.andb (g2, mask))
        val fh3 = Word64.orb (Word64.andb (h3b, nmask), Word64.andb (g3, mask))
        val fh4 = Word64.orb (Word64.andb (h4b, nmask), Word64.andb (g4, mask))

        (* Pack limbs into 4x32-bit words and add s = key32[16..31] *)
        val f0 = Word64.+ (Word64.andb (Word64.orb (fh0, Word64.<< (fh1, 0w26)), 0wxFFFFFFFF), u32le64 (key32, 16))
        val f1 = Word64.+ (Word64.+ (Word64.andb (Word64.orb (Word64.>> (fh1, 0w6), Word64.<< (fh2, 0w20)), 0wxFFFFFFFF), u32le64 (key32, 20)), Word64.>> (f0, 0w32))
        val f2 = Word64.+ (Word64.+ (Word64.andb (Word64.orb (Word64.>> (fh2, 0w12), Word64.<< (fh3, 0w14)), 0wxFFFFFFFF), u32le64 (key32, 24)), Word64.>> (f1, 0w32))
        val f3 = Word64.+ (Word64.+ (Word64.andb (Word64.orb (Word64.>> (fh3, 0w18), Word64.<< (fh4, 0w8)), 0wxFFFFFFFF), u32le64 (key32, 28)), Word64.>> (f2, 0w32))

        val out = Word8Array.array (16, 0w0)
        val () = (putU32LE (out, 0, Word32.fromLarge (Word64.toLarge f0));
                  putU32LE (out, 4, Word32.fromLarge (Word64.toLarge f1));
                  putU32LE (out, 8, Word32.fromLarge (Word64.toLarge f2));
                  putU32LE (out, 12, Word32.fromLarge (Word64.toLarge f3)))
      in Word8Array.vector out end

  fun poly1305 {key32 : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    poly1305Chunks (key32, [(data, false)])

  fun le64PairVec (a : int, b : int) : Word8Vector.vector =
    let
      val wa = Word64.fromInt a
      val wb = Word64.fromInt b
    in
      Word8Vector.tabulate (16, fn i =>
        let
          val w = if i < 8 then wa else wb
          val sh = Word.fromInt (8 * (i mod 8))
        in Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF))) end)
    end

  fun computeAeadTag (key, nonce12, aad, ct) : Word8Vector.vector =
    let
      val otkFull = block {key = key, counter = 0w0, nonce12 = nonce12}
      val otk = Word8VectorSlice.vector (Word8VectorSlice.slice (otkFull, 0, SOME 32))
      val lens = le64PairVec (Word8Vector.length aad, Word8Vector.length ct)
    in poly1305Chunks (otk, [(aad, true), (ct, true), (lens, false)]) end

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
