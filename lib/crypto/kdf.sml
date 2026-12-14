(* Kdf: RFC 9106 Argon2 (over lib/digest Blake2b), RFC 7914 scrypt, RFC 7292
   PKCS#12 KDF, RFC 5246 TLS 1.2 PRF, and RFC 8446 TLS 1.3 HKDF-Expand-Label
   (docs/plans/lib/pki.md, M2).

   Implements: KDF *)
structure Kdf :> KDF =
struct
  exception KdfError of {code : string, message : string}
  fun fail (c, m) = raise KdfError {code = c, message = m}

  datatype argon2_variant = Argon2d | Argon2i | Argon2id
  datatype kdf_hash = KdfSha1 | KdfSha256 | KdfSha384 | KdfSha512
  datatype pkcs12_id = Pkcs12Key | Pkcs12Iv | Pkcs12Mac

  type kdf_limits = {
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxArgon2Lanes : int,
    maxScryptN : int,
    maxScryptR : int,
    maxScryptP : int
  }

  val defaultLimits : kdf_limits = {
    maxArgon2MemoryKiB = 262144,
    maxArgon2Iterations = 16,
    maxArgon2Lanes = 16,
    maxScryptN = 1048576,
    maxScryptR = 32,
    maxScryptP = 16
  }

  fun le32Bytes (n : int) : Word8Vector.vector =
    let val w = Word32.fromInt n
    in Word8Vector.tabulate (4, fn i => Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt (8 * i)), 0wxFF)))) end

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []

  (* ---- RFC 9106 Argon2d / Argon2i / Argon2id (reusing lib/digest Blake2b!) ---- *)

  fun blake2bUnkeyed (outLen : int, data : Word8Vector.vector) : Word8Vector.vector =
    Blake2b.hash {outLen = outLen, key = emptyBytes, data = data}

  fun blake2bLong (outLen : int, x : Word8Vector.vector) : Word8Vector.vector =
    let val inp = Word8Vector.concat [le32Bytes outLen, x]
    in
      if outLen <= 64 then blake2bUnkeyed (outLen, inp)
      else
        let
          val r = (outLen + 31) div 32 - 2
          val out = ByteBuf.new outLen
          fun lp (i, prev) =
            if i > r then
              let val lastLen = outLen - 32 * r
              in ByteBuf.pushBytes (out, blake2bUnkeyed (lastLen, prev)); ByteBuf.toVector out end
            else
              let val vi = if i = 1 then blake2bUnkeyed (64, inp) else blake2bUnkeyed (64, prev)
              in
                ByteBuf.pushSlice (out, Word8VectorSlice.slice (vi, 0, SOME 32));
                lp (i + 1, vi)
              end
        in lp (1, emptyBytes) end
    end

  fun rotr64 (x : Word64.word, n : word) : Word64.word =
    Word64.orb (Word64.>> (x, n), Word64.<< (x, Word.- (0w64, n)))

  fun mul32x32to64 (a : Word64.word, b : Word64.word) : Word64.word =
    Word64.* (Word64.andb (a, 0wxFFFFFFFF), Word64.andb (b, 0wxFFFFFFFF))

  fun gArgon (z : Word64.word array, a : int, b : int, c : int, d : int) : unit =
    let
      val va = Array.sub (z, a) val vb = Array.sub (z, b)
      val vc = Array.sub (z, c) val vd = Array.sub (z, d)
      val va1 = Word64.+ (Word64.+ (va, vb), Word64.<< (mul32x32to64 (va, vb), 0w1))
      val vd1 = rotr64 (Word64.xorb (vd, va1), 0w32)
      val vc1 = Word64.+ (Word64.+ (vc, vd1), Word64.<< (mul32x32to64 (vc, vd1), 0w1))
      val vb1 = rotr64 (Word64.xorb (vb, vc1), 0w24)
      val va2 = Word64.+ (Word64.+ (va1, vb1), Word64.<< (mul32x32to64 (va1, vb1), 0w1))
      val vd2 = rotr64 (Word64.xorb (vd1, va2), 0w16)
      val vc2 = Word64.+ (Word64.+ (vc1, vd2), Word64.<< (mul32x32to64 (vc1, vd2), 0w1))
      val vb2 = rotr64 (Word64.xorb (vb1, vc2), 0w63)
    in
      Array.update (z, a, va2); Array.update (z, b, vb2);
      Array.update (z, c, vc2); Array.update (z, d, vd2)
    end

  fun blake2Round (z : Word64.word array,
                   v0, v1, v2, v3, v4, v5, v6, v7,
                   v8, v9, v10, v11, v12, v13, v14, v15) : unit =
    (gArgon (z, v0, v4,  v8, v12); gArgon (z, v1, v5,  v9, v13);
     gArgon (z, v2, v6, v10, v14); gArgon (z, v3, v7, v11, v15);
     gArgon (z, v0, v5, v10, v15); gArgon (z, v1, v6, v11, v12);
     gArgon (z, v2, v7,  v8, v13); gArgon (z, v3, v4,  v9, v14))

  fun permuteArgonBlock (z : Word64.word array) : unit =
    let
      fun rows i =
        if i = 8 then ()
        else
          let val o0 = 16 * i
          in
            blake2Round (z, o0, o0+1, o0+2, o0+3, o0+4, o0+5, o0+6, o0+7,
                            o0+8, o0+9, o0+10, o0+11, o0+12, o0+13, o0+14, o0+15);
            rows (i + 1)
          end
      fun cols i =
        if i = 8 then ()
        else
          let val k = 2 * i
          in
            blake2Round (z, k, k+1, k+16, k+17, k+32, k+33, k+48, k+49,
                            k+64, k+65, k+80, k+81, k+96, k+97, k+112, k+113);
            cols (i + 1)
          end
    in rows 0; cols 0 end

  fun getU64LE (v : Word8Vector.vector, off : int) : Word64.word =
    let fun b k = Word64.<< (Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + k))), Word.fromInt (8 * k))
    in Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                   Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7))) end

  fun argon2 (lim : kdf_limits) {variant, password, salt, secret, associatedData, iterations, memoryKiB, lanes, dkLen} : Word8Vector.vector =
    let
      val () =
        if lanes < 1 orelse iterations < 1 orelse memoryKiB < 8 * lanes orelse dkLen < 4 then
          fail ("KDF-PARAM", "invalid Argon2 parameters")
        else if memoryKiB > #maxArgon2MemoryKiB lim orelse iterations > #maxArgon2Iterations lim orelse lanes > #maxArgon2Lanes lim then
          fail ("KDF-LIMIT", "Argon2 parameters exceed configured DoS limits")
        else ()
      val typeCode = case variant of Argon2d => 0 | Argon2i => 1 | Argon2id => 2
      val h0Input = Word8Vector.concat [
        le32Bytes lanes, le32Bytes dkLen, le32Bytes memoryKiB, le32Bytes iterations,
        le32Bytes 0x13, le32Bytes typeCode,
        le32Bytes (Word8Vector.length password), password,
        le32Bytes (Word8Vector.length salt), salt,
        le32Bytes (Word8Vector.length secret), secret,
        le32Bytes (Word8Vector.length associatedData), associatedData
      ]
      val h0 = blake2bUnkeyed (64, h0Input)
      val mPrime = (memoryKiB div (4 * lanes)) * (4 * lanes)
      val q = mPrime div lanes
      val segLen = q div 4
      val mem = Array.array (mPrime * 128, 0w0 : Word64.word)

      fun loadBlock (blkIdx : int, bytes : Word8Vector.vector) =
        let
          val base = blkIdx * 128
          fun lp w = if w = 128 then () else (Array.update (mem, base + w, getU64LE (bytes, 8 * w)); lp (w + 1))
        in lp 0 end

      fun initLanes l =
        if l = lanes then ()
        else
          let
            val b0 = blake2bLong (1024, Word8Vector.concat [h0, le32Bytes 0, le32Bytes l])
            val b1 = blake2bLong (1024, Word8Vector.concat [h0, le32Bytes 1, le32Bytes l])
          in loadBlock (l * q, b0); loadBlock (l * q + 1, b1); initLanes (l + 1) end
      val () = initLanes 0

      val rBuf = Array.array (128, 0w0 : Word64.word)
      val zBuf = Array.array (128, 0w0 : Word64.word)
      val addrInp = Array.array (128, 0w0 : Word64.word)
      val addrOut = Array.array (128, 0w0 : Word64.word)

      fun compressG (prevOff : int, refOff : int, dstOff : int, xorDst : bool) =
        let
          fun mkR i =
            if i = 128 then ()
            else
              let val x = Word64.xorb (Array.sub (mem, prevOff + i), Array.sub (mem, refOff + i))
              in Array.update (rBuf, i, x); Array.update (zBuf, i, x); mkR (i + 1) end
          val () = mkR 0
          val () = permuteArgonBlock zBuf
          fun writeOut i =
            if i = 128 then ()
            else
              let
                val v = Word64.xorb (Array.sub (rBuf, i), Array.sub (zBuf, i))
                val v' = if xorDst then Word64.xorb (Array.sub (mem, dstOff + i), v) else v
              in Array.update (mem, dstOff + i, v'); writeOut (i + 1) end
        in writeOut 0 end

      fun genAddrBlock (pass : int, lane : int, slice : int, counter : int) =
        let
          fun zero i = if i = 128 then () else (Array.update (addrInp, i, 0w0); zero (i + 1))
          val () = zero 0
          val () = (Array.update (addrInp, 0, Word64.fromInt pass);
                    Array.update (addrInp, 1, Word64.fromInt lane);
                    Array.update (addrInp, 2, Word64.fromInt slice);
                    Array.update (addrInp, 3, Word64.fromInt mPrime);
                    Array.update (addrInp, 4, Word64.fromInt iterations);
                    Array.update (addrInp, 5, Word64.fromInt typeCode);
                    Array.update (addrInp, 6, Word64.fromInt counter))
          fun cp1 i = if i = 128 then () else (Array.update (zBuf, i, Array.sub (addrInp, i)); cp1 (i + 1))
          val () = cp1 0
          val () = permuteArgonBlock zBuf
          fun xr1 i = if i = 128 then () else (valOf (SOME (Array.update (zBuf, i, Word64.xorb (Array.sub (zBuf, i), Array.sub (addrInp, i))))); xr1 (i + 1))
          val () = xr1 0
          fun cp2 i = if i = 128 then () else (Array.update (addrOut, i, Array.sub (zBuf, i)); cp2 (i + 1))
          val () = cp2 0
          val () = permuteArgonBlock zBuf
          fun xr2 i = if i = 128 then () else (Array.update (addrOut, i, Word64.xorb (Array.sub (addrOut, i), Array.sub (zBuf, i))); xr2 (i + 1))
        in xr2 0 end

      fun indexAlpha (pass : int, slice : int, idx : int, sameLane : bool, j1 : Word64.word) : int =
        let
          val refAreaSize =
            if pass = 0 then
              if slice = 0 then idx - 1
              else if sameLane then slice * segLen + idx - 1
              else slice * segLen + (if idx = 0 then ~1 else 0)
            else
              if sameLane then q - segLen + idx - 1
              else q - segLen + (if idx = 0 then ~1 else 0)
          val x = Word64.>> (mul32x32to64 (j1, j1), 0w32)
          val y = Word64.>> (Word64.* (Word64.fromInt refAreaSize, x), 0w32)
          val relPos = refAreaSize - 1 - Word64.toInt y
          val startPos = if pass <> 0 andalso slice <> 3 then (slice + 1) * segLen else 0
        in (startPos + relPos) mod q end

      fun runPass pass =
        if pass = iterations then ()
        else
          let
            fun runSlice slice =
              if slice = 4 then ()
              else
                let
                  fun runLane lane =
                    if lane = lanes then ()
                    else
                      let
                        val dataIndep =
                          case variant of
                            Argon2d => false
                          | Argon2i => true
                          | Argon2id => pass = 0 andalso slice < 2
                        val startIdx = if pass = 0 andalso slice = 0 then 2 else 0
                        val addrCtr = ref 0
                        val () =
                          if dataIndep andalso startIdx > 0 then
                            (addrCtr := 1; genAddrBlock (pass, lane, slice, 1))
                          else ()
                        fun runIdx idx =
                          if idx = segLen then ()
                          else
                            let
                              val curPos = slice * segLen + idx
                              val prevPos = if curPos = 0 then q - 1 else curPos - 1
                              val prevOff = (lane * q + prevPos) * 128
                              val pseudoRand =
                                if dataIndep then
                                  let
                                    val k = idx mod 128
                                    val () =
                                      if k = 0 then
                                        (addrCtr := !addrCtr + 1; genAddrBlock (pass, lane, slice, !addrCtr))
                                      else ()
                                  in Array.sub (addrOut, k) end
                                else Array.sub (mem, prevOff)
                              val j1 = Word64.andb (pseudoRand, 0wxFFFFFFFF)
                              val j2 = Word64.>> (pseudoRand, 0w32)
                              val refLane =
                                if pass = 0 andalso slice = 0 then lane
                                else Word64.toInt (Word64.mod (j2, Word64.fromInt lanes))
                              val refIdx = indexAlpha (pass, slice, idx, refLane = lane, j1)
                              val refOff = (refLane * q + refIdx) * 128
                              val dstOff = (lane * q + curPos) * 128
                            in
                              compressG (prevOff, refOff, dstOff, pass > 0);
                              runIdx (idx + 1)
                            end
                      in runIdx startIdx; runLane (lane + 1) end
                in runLane 0; runSlice (slice + 1) end
          in runSlice 0; runPass (pass + 1) end
      val () = runPass 0

      val finalBlk = Array.array (128, 0w0 : Word64.word)
      fun xorFinal l =
        if l = lanes then ()
        else
          let
            val off = (l * q + (q - 1)) * 128
            fun xr i = if i = 128 then () else (Array.update (finalBlk, i, Word64.xorb (Array.sub (finalBlk, i), Array.sub (mem, off + i))); xr (i + 1))
          in xr 0; xorFinal (l + 1) end
      val () = xorFinal 0
      val finalBytes =
        Word8Vector.tabulate (1024, fn i =>
          let val w = Array.sub (finalBlk, i div 8)
              val sh = Word.fromInt ((i mod 8) * 8)
          in Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF))) end)
    in blake2bLong (dkLen, finalBytes) end

  fun argon2id lim {password, salt, iterations, memoryKiB, lanes, dkLen} =
    argon2 lim {
      variant = Argon2id, password = password, salt = salt,
      secret = emptyBytes, associatedData = emptyBytes,
      iterations = iterations, memoryKiB = memoryKiB, lanes = lanes, dkLen = dkLen
    }

  (* ---- RFC 7914 scrypt (Pbkdf2Sha256 + Salsa20/8 BlockMix + ROMix) ---- *)

  fun rotl32 (x : Word32.word, n : word) : Word32.word =
    Word32.orb (Word32.<< (x, n), Word32.>> (x, Word.- (0w32, n)))

  fun salsa20_8 (b : Word32.word array) : unit =
    let
      val x = Array.tabulate (16, fn i => Array.sub (b, i))
      fun qr (a, bb, c, d) =
        let
          val x1 = Word32.xorb (Array.sub (x, bb), rotl32 (Word32.+ (Array.sub (x, a), Array.sub (x, d)), 0w7))
          val () = Array.update (x, bb, x1)
          val x2 = Word32.xorb (Array.sub (x, c), rotl32 (Word32.+ (x1, Array.sub (x, a)), 0w9))
          val () = Array.update (x, c, x2)
          val x3 = Word32.xorb (Array.sub (x, d), rotl32 (Word32.+ (x2, x1), 0w13))
          val () = Array.update (x, d, x3)
          val x4 = Word32.xorb (Array.sub (x, a), rotl32 (Word32.+ (x3, x2), 0w18))
        in Array.update (x, a, x4) end
      fun rounds 0 = ()
        | rounds k =
            (qr (0, 4, 8, 12); qr (5, 9, 13, 1); qr (10, 14, 2, 6); qr (15, 3, 7, 11);
             qr (0, 1, 2, 3);  qr (5, 6, 7, 4);  qr (10, 11, 8, 9); qr (15, 12, 13, 14);
             rounds (k - 1))
      val () = rounds 4
      fun addBack i = if i = 16 then () else (Array.update (b, i, Word32.+ (Array.sub (b, i), Array.sub (x, i))); addBack (i + 1))
    in addBack 0 end

  fun scryptBlockMix (r : int, src : Word32.word array, srcOff : int, dst : Word32.word array, dstOff : int, tmp : Word32.word array) : unit =
    let
      val twoR = 2 * r
      val lastOff = srcOff + (twoR - 1) * 16
      fun initX j = if j = 16 then () else (Array.update (tmp, j, Array.sub (src, lastOff + j)); initX (j + 1))
      val () = initX 0
      fun loop i =
        if i = twoR then ()
        else
          let
            val bOff = srcOff + i * 16
            fun xr j = if j = 16 then () else (Array.update (tmp, j, Word32.xorb (Array.sub (tmp, j), Array.sub (src, bOff + j))); xr (j + 1))
            val () = xr 0
            val () = salsa20_8 tmp
            val outIdx = if i mod 2 = 0 then i div 2 else r + (i div 2)
            val oOff = dstOff + outIdx * 16
            fun cp j = if j = 16 then () else (Array.update (dst, oOff + j, Array.sub (tmp, j)); cp (j + 1))
          in cp 0; loop (i + 1) end
    in loop 0 end

  fun isPowerOfTwo (n : int) : bool =
    n >= 2 andalso IntInf.andb (IntInf.fromInt n, IntInf.fromInt (n - 1)) = IntInf.fromInt 0

  fun scrypt (lim : kdf_limits) {password, salt, n, r, p, dkLen} : Word8Vector.vector =
    let
      val () =
        if not (isPowerOfTwo n) orelse r < 1 orelse p < 1 orelse dkLen < 0 then
          fail ("KDF-PARAM", "invalid scrypt parameters (N must be power of two >= 2)")
        else if n > #maxScryptN lim orelse r > #maxScryptR lim orelse p > #maxScryptP lim then
          fail ("KDF-LIMIT", "scrypt parameters exceed configured DoS limits")
        else ()
      val blockWords = 32 * r (* 128*r bytes = 32*r Word32s *)
      val blockBytes = 128 * r
      val bBytes = Pbkdf2Sha256.derive {password = password, salt = salt, iterations = 1, dkLen = p * blockBytes}
      val bWords = Array.tabulate (p * blockWords, fn w =>
        let val o0 = 4 * w
        in Word32.orb (Word32.orb (Word32.fromInt (Word8.toInt (Word8Vector.sub (bBytes, o0))),
                                   Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (bBytes, o0 + 1))), 0w8)),
                       Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (bBytes, o0 + 2))), 0w16),
                                   Word32.<< (Word32.fromInt (Word8.toInt (Word8Vector.sub (bBytes, o0 + 3))), 0w24))) end)
      val vMem = Array.array (n * blockWords, 0w0 : Word32.word)
      val xCur = Array.array (blockWords, 0w0 : Word32.word)
      val xTmp = Array.array (blockWords, 0w0 : Word32.word)
      val sTmp = Array.array (16, 0w0 : Word32.word)
      val nMask = Word32.fromInt (n - 1)

      fun romix (lane : int) =
        let
          val base = lane * blockWords
          fun load i = if i = blockWords then () else (Array.update (xCur, i, Array.sub (bWords, base + i)); load (i + 1))
          val () = load 0
          fun fillV k =
            if k = n then ()
            else
              let
                val vOff = k * blockWords
                fun cp i = if i = blockWords then () else (Array.update (vMem, vOff + i, Array.sub (xCur, i)); cp (i + 1))
                val () = cp 0
                val () = scryptBlockMix (r, xCur, 0, xTmp, 0, sTmp)
                fun swap i = if i = blockWords then () else (Array.update (xCur, i, Array.sub (xTmp, i)); swap (i + 1))
              in swap 0; fillV (k + 1) end
          val () = fillV 0
          fun mixV k =
            if k = n then ()
            else
              let
                val j = Word32.toInt (Word32.andb (Array.sub (xCur, (2 * r - 1) * 16), nMask))
                val vOff = j * blockWords
                fun xr i = if i = blockWords then () else (Array.update (xCur, i, Word32.xorb (Array.sub (xCur, i), Array.sub (vMem, vOff + i))); xr (i + 1))
                val () = xr 0
                val () = scryptBlockMix (r, xCur, 0, xTmp, 0, sTmp)
                fun swap i = if i = blockWords then () else (Array.update (xCur, i, Array.sub (xTmp, i)); swap (i + 1))
              in swap 0; mixV (k + 1) end
          val () = mixV 0
          fun store i = if i = blockWords then () else (Array.update (bWords, base + i, Array.sub (xCur, i)); store (i + 1))
        in store 0 end

      fun runLanes i = if i = p then () else (romix i; runLanes (i + 1))
      val () = runLanes 0
      val outSalt = Word8Vector.tabulate (p * blockBytes, fn i =>
        let val w = Array.sub (bWords, i div 4)
            val sh = Word.fromInt ((i mod 4) * 8)
        in Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF))) end)
    in
      Pbkdf2Sha256.derive {password = password, salt = outSalt, iterations = 1, dkLen = dkLen}
    end

  (* ---- RFC 7292 Appendix B PKCS#12 KDF ---- *)

  fun hashProps h =
    case h of
      KdfSha1   => (20, 64, Sha1.digestBytes)
    | KdfSha256 => (32, 64, Sha256.digestBytes)
    | KdfSha384 => (48, 128, Sha384.digestBytes)
    | KdfSha512 => (64, 128, Sha512.digestBytes)

  fun encodeBmpPassword (pw : string) : Word8Vector.vector =
    if pw = "" then emptyBytes
    else
      let
        val buf = ByteBuf.new (String.size pw * 2 + 2)
        val () = Utf8.foldl (fn (cp, ()) =>
          (ByteBuf.pushByte (buf, Word8.fromInt ((cp div 256) mod 256));
           ByteBuf.pushByte (buf, Word8.fromInt (cp mod 256)))) () pw
        val () = (ByteBuf.pushByte (buf, 0w0); ByteBuf.pushByte (buf, 0w0))
      in ByteBuf.toVector buf end

  fun pkcs12Derive {hash, password, salt, iterations, id, dkLen} : Word8Vector.vector =
    if iterations < 1 orelse dkLen < 0 then fail ("KDF-PARAM", "invalid PKCS#12 KDF parameters")
    else if dkLen = 0 then emptyBytes
    else
      let
        val (u, v, doHash) = hashProps hash
        val idByte = case id of Pkcs12Key => 0w1 | Pkcs12Iv => 0w2 | Pkcs12Mac => 0w3
        val D = Word8Vector.tabulate (v, fn _ => idByte)
        fun tile (src : Word8Vector.vector) : Word8Vector.vector =
          let val len = Word8Vector.length src
          in
            if len = 0 then emptyBytes
            else
              let val padded = ((len + v - 1) div v) * v
              in Word8Vector.tabulate (padded, fn i => Word8Vector.sub (src, i mod len)) end
          end
        val S = tile salt
        val P = tile (encodeBmpPassword password)
        val I = Word8Array.tabulate (Word8Vector.length S + Word8Vector.length P, fn i =>
          if i < Word8Vector.length S then Word8Vector.sub (S, i) else Word8Vector.sub (P, i - Word8Vector.length S))
        val c = (dkLen + u - 1) div u
        val out = ByteBuf.new (c * u)

        fun addOneBlock (bVec : Word8Vector.vector, blockOff : int) =
          let
            fun lp (k, carry) =
              if k < 0 then ()
              else
                let
                  val s = Word8.toInt (Word8Array.sub (I, blockOff + k)) + Word8.toInt (Word8Vector.sub (bVec, k)) + carry
                in
                  Word8Array.update (I, blockOff + k, Word8.fromInt (s mod 256));
                  lp (k - 1, s div 256)
                end
          in lp (v - 1, 1) end

        fun iterHash (0, cur) = cur
          | iterHash (k, cur) = iterHash (k - 1, doHash cur)

        fun step i =
          if i >= c then ()
          else
            let
              val ai = iterHash (iterations - 1, doHash (Word8Vector.concat [D, Word8Array.vector I]))
              val () = ByteBuf.pushBytes (out, ai)
              val () =
                if i + 1 < c then
                  let
                    val B = Word8Vector.tabulate (v, fn j => Word8Vector.sub (ai, j mod u))
                    val iLen = Word8Array.length I
                    fun upd off = if off >= iLen then () else (addOneBlock (B, off); upd (off + v))
                  in upd 0 end
                else ()
            in step (i + 1) end
        val () = step 0
        val full = ByteBuf.toVector out
      in
        if Word8Vector.length full = dkLen then full
        else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME dkLen))
      end

  (* ---- RFC 5246 TLS 1.2 PRF & RFC 8446 TLS 1.3 HKDF-Expand-Label ---- *)

  fun hmacBytes (h : kdf_hash, key : Word8Vector.vector, msg : Word8Vector.vector) : Word8Vector.vector =
    let
      val k = Byte.bytesToString key
      val m = Byte.bytesToString msg
    in
      Byte.stringToBytes (case h of
        KdfSha1   => HmacSha1.mac {key = k, message = m}
      | KdfSha256 => HmacSha256.mac {key = k, message = m}
      | KdfSha384 => HmacSha384.mac {key = k, message = m}
      | KdfSha512 => HmacSha512.mac {key = k, message = m})
    end

  fun tls12Prf {hash, secret, label, seed, length} : Word8Vector.vector =
    if length < 0 then fail ("KDF-PARAM", "negative TLS 1.2 PRF length")
    else if length = 0 then emptyBytes
    else
      let
        val fullSeed = Word8Vector.concat [Byte.stringToBytes label, seed]
        val buf = ByteBuf.new length
        fun lp aPrev =
          if ByteBuf.length buf >= length then
            let val v = ByteBuf.toVector buf
            in Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME length)) end
          else
            let
              val aNext = hmacBytes (hash, secret, aPrev)
              val chunk = hmacBytes (hash, secret, Word8Vector.concat [aNext, fullSeed])
            in ByteBuf.pushBytes (buf, chunk); lp aNext end
      in lp fullSeed end

  fun tls13Extract {hash, salt, ikm} : Word8Vector.vector =
    case hash of
      KdfSha256 => HkdfSha256.extract {salt = salt, ikm = ikm}
    | KdfSha384 => HkdfSha384.extract {salt = salt, ikm = ikm}
    | KdfSha512 => HkdfSha512.extract {salt = salt, ikm = ikm}
    | KdfSha1   => fail ("KDF-PARAM", "SHA-1 is forbidden in TLS 1.3 HKDF-Extract")

  fun tls13ExpandLabel {hash, secret, label, context, length} : Word8Vector.vector =
    let
      val fullLabel = "tls13 " ^ label
      val lLen = String.size fullLabel
      val cLen = Word8Vector.length context
      val () = if length < 0 orelse length > 65535 orelse lLen > 255 orelse cLen > 255 then
                 fail ("KDF-PARAM", "invalid TLS 1.3 HkdfLabel lengths")
               else ()
      val hkdfLabel = Word8Vector.concat [
        Word8Vector.fromList [Word8.fromInt (length div 256), Word8.fromInt (length mod 256), Word8.fromInt lLen],
        Byte.stringToBytes fullLabel,
        Word8Vector.fromList [Word8.fromInt cLen],
        context
      ]
    in
      case hash of
        KdfSha256 => HkdfSha256.expand {prk = secret, info = hkdfLabel, length = length}
      | KdfSha384 => HkdfSha384.expand {prk = secret, info = hkdfLabel, length = length}
      | KdfSha512 => HkdfSha512.expand {prk = secret, info = hkdfLabel, length = length}
      | KdfSha1   => fail ("KDF-PARAM", "SHA-1 is forbidden in TLS 1.3 HKDF-Expand-Label")
    end

  fun tls13DeriveSecret {hash, secret, label, transcriptHash} : Word8Vector.vector =
    let
      val hLen =
        case hash of
          KdfSha256 => 32
        | KdfSha384 => 48
        | KdfSha512 => 64
        | KdfSha1   => fail ("KDF-PARAM", "SHA-1 is forbidden in TLS 1.3 Derive-Secret")
    in
      tls13ExpandLabel {hash = hash, secret = secret, label = label, context = transcriptHash, length = hLen}
    end
end
