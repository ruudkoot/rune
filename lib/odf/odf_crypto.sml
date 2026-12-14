(* OASIS ODF Part 2 per-entry encryption across all 3 ODF eras:
   - Era 1: Pure-SML Blowfish-CFB-64 + PBKDF2-SHA1 + SHA1/1K
   - Era 2: ArchiveAes AES-128/192/256-CBC (W3C pad) + PBKDF2-SHA1/SHA256 + SHA256/1K
   - Era 3: ArchiveAes AES-256-GCM + pure-SML RFC 9106 Argon2id (BLAKE2b-512)
   (docs/plans/lib/odf.md, M3).

   Implements: ODF_CRYPTO *)
structure OdfCrypto :> ODF_CRYPTO =
struct
  datatype cipher_alg =
      BlowfishCfb
    | Aes128Cbc
    | Aes192Cbc
    | Aes256Cbc
    | Aes256Gcm

  datatype kdf_alg =
      Pbkdf2Sha1 of {iterations : int}
    | Pbkdf2Sha256 of {iterations : int}
    | Argon2id of {iterations : int, memoryKiB : int, lanes : int}

  datatype start_key_alg = StartSha1 | StartSha256 | StartNone
  datatype checksum_alg = ChecksumSha1_1K | ChecksumSha256_1K | ChecksumNone

  type entry_encryption = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    startKey : start_key_alg,
    checksum : checksum_alg,
    checksumBytes : Word8Vector.vector option,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector,
    keySize : int,
    uncompressedSize : IntInf.int
  }

  type decrypt_limits = {
    maxPbkdf2Iterations : int,
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxUncompressedBytes : IntInf.int option
  }

  val defaultDecryptLimits : decrypt_limits = {
    maxPbkdf2Iterations = 2000000,
    maxArgon2MemoryKiB = 262144,
    maxArgon2Iterations = 16,
    maxUncompressedBytes = SOME (IntInf.fromInt (256 * 1024 * 1024))
  }

  type encrypt_profile = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    rngSeed : Word64.word option
  }

  val odf13DefaultProfile : encrypt_profile = {
    cipher = Aes256Cbc,
    kdf = Pbkdf2Sha256 {iterations = 100000},
    rngSeed = NONE
  }

  val odf14AeadProfile : encrypt_profile = {
    cipher = Aes256Gcm,
    kdf = Argon2id {iterations = 3, memoryKiB = 65536, lanes = 4},
    rngSeed = NONE
  }

  datatype error_kind =
      UnsupportedAlgorithm
    | CorruptEncryptionData
    | LimitExceeded
    | WrongPassword
    | IntegrityCheckFailed

  exception OdfCryptoError of {kind : error_kind, message : string}

  fun fail (k, msg) = raise OdfCryptoError {kind = k, message = msg}

  (* ---- Pure-SML RFC 7693 BLAKE2b (Unkeyed, 1..64 bytes) ---- *)

  val blake2bIv : Word64.word vector = Vector.fromList [
    0wx6a09e667f3bcc908, 0wxbb67ae8584caa73b, 0wx3c6ef372fe94f82b, 0wxa54ff53a5f1d36f1,
    0wx510e527fade682d1, 0wx9b05688c2b3e6c1f, 0wx1f83d9abfb41bd6b, 0wx5be0cd19137e2179
  ]

  val blake2bSigma : int vector vector = Vector.fromList (List.map Vector.fromList [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
    [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
    [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
    [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
    [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
    [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
    [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
    [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
    [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
    [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0]
  ])

  fun rotr64 (x : Word64.word, n : word) : Word64.word =
    Word64.orb (Word64.>> (x, n), Word64.<< (x, Word.- (0w64, n)))

  fun getU64LE (v : Word8Vector.vector, off : int) : Word64.word =
    let
      val n = Word8Vector.length v
      fun b i = if off + i < n then Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + i))) else 0w0
    in
      Word64.orb (b 0,
      Word64.orb (Word64.<< (b 1, 0w8),
      Word64.orb (Word64.<< (b 2, 0w16),
      Word64.orb (Word64.<< (b 3, 0w24),
      Word64.orb (Word64.<< (b 4, 0w32),
      Word64.orb (Word64.<< (b 5, 0w40),
      Word64.orb (Word64.<< (b 6, 0w48), Word64.<< (b 7, 0w56))))))))
    end

  fun blake2b (outLen : int, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val h = Array.tabulate (8, fn i => Vector.sub (blake2bIv, i))
      val () = Array.update (h, 0, Word64.xorb (Array.sub (h, 0), Word64.orb (0wx01010000, Word64.fromInt outLen)))
      val v = Array.array (16, 0w0 : Word64.word)
      val m = Array.array (16, 0w0 : Word64.word)

      fun g (a, b, c, d, x, y) =
        let
          val va = Word64.+ (Word64.+ (Array.sub (v, a), Array.sub (v, b)), x)
          val vd = rotr64 (Word64.xorb (Array.sub (v, d), va), 0w32)
          val vc = Word64.+ (Array.sub (v, c), vd)
          val vb = rotr64 (Word64.xorb (Array.sub (v, b), vc), 0w24)
          val va2 = Word64.+ (Word64.+ (va, vb), y)
          val vd2 = rotr64 (Word64.xorb (vd, va2), 0w16)
          val vc2 = Word64.+ (vc, vd2)
          val vb2 = rotr64 (Word64.xorb (vb, vc2), 0w63)
        in
          Array.update (v, a, va2); Array.update (v, b, vb2);
          Array.update (v, c, vc2); Array.update (v, d, vd2)
        end

      fun compress (off : int, tLo : Word64.word, isLast : bool) =
        let
          fun loadM i = if i >= 16 then () else (Array.update (m, i, getU64LE (data, off + i * 8)); loadM (i + 1))
          fun initV i =
            if i >= 8 then ()
            else (Array.update (v, i, Array.sub (h, i));
                  Array.update (v, i + 8, Vector.sub (blake2bIv, i));
                  initV (i + 1))
          val () = loadM 0
          val () = initV 0
          val () = Array.update (v, 12, Word64.xorb (Array.sub (v, 12), tLo))
          val () = if isLast then Array.update (v, 14, Word64.notb (Array.sub (v, 14))) else ()
          fun rounds r =
            if r >= 12 then ()
            else
              let
                val s = Vector.sub (blake2bSigma, r mod 10)
                fun ms i = Array.sub (m, Vector.sub (s, i))
              in
                g (0, 4, 8,  12, ms 0,  ms 1);
                g (1, 5, 9,  13, ms 2,  ms 3);
                g (2, 6, 10, 14, ms 4,  ms 5);
                g (3, 7, 11, 15, ms 6,  ms 7);
                g (0, 5, 10, 15, ms 8,  ms 9);
                g (1, 6, 11, 12, ms 10, ms 11);
                g (2, 7, 8,  13, ms 12, ms 13);
                g (3, 4, 9,  14, ms 14, ms 15);
                rounds (r + 1)
              end
          val () = rounds 0
          fun finish i =
            if i >= 8 then ()
            else (Array.update (h, i, Word64.xorb (Array.sub (h, i), Word64.xorb (Array.sub (v, i), Array.sub (v, i + 8))));
                  finish (i + 1))
        in finish 0 end

      val n = Word8Vector.length data
      fun process off =
        if n = 0 then compress (0, 0w0, true)
        else if off + 128 < n then
          (compress (off, Word64.fromInt (off + 128), false); process (off + 128))
        else
          compress (off, Word64.fromInt n, true)
      val () = process 0
    in
      Word8Vector.tabulate (outLen, fn i =>
        let val w = Array.sub (h, i div 8)
        in Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((i mod 8) * 8)), 0wxFF))) end)
    end

  (* ---- Pure-SML RFC 9106 Argon2id ---- *)

  fun le32Bytes (n : int) : Word8Vector.vector =
    let val w = Word32.fromInt n
    in Word8Vector.tabulate (4, fn i => Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt (i * 8)), 0wxFF)))) end

  fun blake2bLong (outLen : int, x : Word8Vector.vector) : Word8Vector.vector =
    let
      val inp = Word8Vector.concat [le32Bytes outLen, x]
    in
      if outLen <= 64 then blake2b (outLen, inp)
      else
        let
          val r = (outLen + 31) div 32 - 2
          val out = ByteBuf.new outLen
          fun loop (i, prev) =
            if i > r then
              let val lastLen = outLen - 32 * r
              in ByteBuf.pushBytes (out, blake2b (lastLen, prev)); ByteBuf.toVector out end
            else
              let
                val vi = if i = 1 then blake2b (64, inp) else blake2b (64, prev)
              in
                ByteBuf.pushSlice (out, Word8VectorSlice.slice (vi, 0, SOME 32));
                loop (i + 1, vi)
              end
        in
          loop (1, inp)
        end
    end

  val mask32 : Word64.word = 0wxFFFFFFFF

  fun gb (arr : Word64.word array, a, b, c, d) : unit =
    let
      val va0 = Array.sub (arr, a)
      val vb0 = Array.sub (arr, b)
      val vc0 = Array.sub (arr, c)
      val vd0 = Array.sub (arr, d)
      val m1 = Word64.* (Word64.andb (va0, mask32), Word64.andb (vb0, mask32))
      val va1 = Word64.+ (Word64.+ (va0, vb0), Word64.<< (m1, 0w1))
      val vd1 = rotr64 (Word64.xorb (vd0, va1), 0w32)
      val m2 = Word64.* (Word64.andb (vc0, mask32), Word64.andb (vd1, mask32))
      val vc1 = Word64.+ (Word64.+ (vc0, vd1), Word64.<< (m2, 0w1))
      val vb1 = rotr64 (Word64.xorb (vb0, vc1), 0w24)
      val m3 = Word64.* (Word64.andb (va1, mask32), Word64.andb (vb1, mask32))
      val va2 = Word64.+ (Word64.+ (va1, vb1), Word64.<< (m3, 0w1))
      val vd2 = rotr64 (Word64.xorb (vd1, va2), 0w16)
      val m4 = Word64.* (Word64.andb (vc1, mask32), Word64.andb (vd2, mask32))
      val vc2 = Word64.+ (Word64.+ (vc1, vd2), Word64.<< (m4, 0w1))
      val vb2 = rotr64 (Word64.xorb (vb1, vc2), 0w63)
    in
      Array.update (arr, a, va2); Array.update (arr, b, vb2);
      Array.update (arr, c, vc2); Array.update (arr, d, vd2)
    end

  fun blake2Round (z : Word64.word array,
                   v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14, v15) =
    (gb (z, v0, v4, v8,  v12); gb (z, v1, v5, v9,  v13);
     gb (z, v2, v6, v10, v14); gb (z, v3, v7, v11, v15);
     gb (z, v0, v5, v10, v15); gb (z, v1, v6, v11, v12);
     gb (z, v2, v7, v8,  v13); gb (z, v3, v4, v9,  v14))

  fun permuteZ (z : Word64.word array) : unit =
    let
      fun rows r =
        if r >= 8 then ()
        else
          let val o0 = r * 16
          in
            blake2Round (z, o0, o0+1, o0+2, o0+3, o0+4, o0+5, o0+6, o0+7,
                            o0+8, o0+9, o0+10, o0+11, o0+12, o0+13, o0+14, o0+15);
            rows (r + 1)
          end
      fun cols c =
        if c >= 8 then ()
        else
          let val k = c * 2
          in
            blake2Round (z, k, k+1, k+16, k+17, k+32, k+33, k+48, k+49,
                            k+64, k+65, k+80, k+81, k+96, k+97, k+112, k+113);
            cols (c + 1)
          end
    in rows 0; cols 0 end

  fun argon2idFull {password, salt, secret, associatedData, iterations, memoryKiB, lanes, dkLen} : Word8Vector.vector =
    let
      val () =
        if iterations < 1 orelse lanes < 1 orelse dkLen < 4 orelse memoryKiB < 8 * lanes then
          fail (CorruptEncryptionData, "invalid Argon2id parameters")
        else ()
      val h0Input = Word8Vector.concat [
        le32Bytes lanes, le32Bytes dkLen, le32Bytes memoryKiB, le32Bytes iterations,
        le32Bytes 0x13, le32Bytes 2, (* version 0x13, type 2 = Argon2id *)
        le32Bytes (Word8Vector.length password), password,
        le32Bytes (Word8Vector.length salt), salt,
        le32Bytes (Word8Vector.length secret), secret,
        le32Bytes (Word8Vector.length associatedData), associatedData
      ]
      val h0 = blake2b (64, h0Input)
      val segLen = memoryKiB div (4 * lanes)
      val laneLen = segLen * 4
      val mPrime = laneLen * lanes
      val mem = Array.array (mPrime * 128, 0w0 : Word64.word)
      val rBuf = Array.array (128, 0w0 : Word64.word)
      val zBuf = Array.array (128, 0w0 : Word64.word)
      val addrInp = Array.array (128, 0w0 : Word64.word)
      val addrBlk = Array.array (128, 0w0 : Word64.word)
      val zeroBlk = Array.array (128, 0w0 : Word64.word)

      fun loadBlockBytes (blkIdx : int, bv : Word8Vector.vector) =
        let
          val base = blkIdx * 128
          fun lp i = if i >= 128 then () else (Array.update (mem, base + i, getU64LE (bv, i * 8)); lp (i + 1))
        in lp 0 end

      (* Initialize first 2 blocks of every lane *)
      fun initLanes l =
        if l >= lanes then ()
        else
          let
            val b0 = blake2bLong (1024, Word8Vector.concat [h0, le32Bytes 0, le32Bytes l])
            val b1 = blake2bLong (1024, Word8Vector.concat [h0, le32Bytes 1, le32Bytes l])
          in
            loadBlockBytes (l * laneLen, b0);
            loadBlockBytes (l * laneLen + 1, b1);
            initLanes (l + 1)
          end
      val () = initLanes 0

      (* G(X, Y) into dst array (XORed if xorDst = true) *)
      fun compressInto (xBase : int, yBase : int, dstBase : int, xorDst : bool) =
        let
          fun prep i =
            if i >= 128 then ()
            else
              let val x = Word64.xorb (Array.sub (mem, xBase + i), Array.sub (mem, yBase + i))
              in Array.update (rBuf, i, x); Array.update (zBuf, i, x); prep (i + 1) end
          val () = prep 0
          val () = permuteZ zBuf
          fun store i =
            if i >= 128 then ()
            else
              let
                val outW = Word64.xorb (Array.sub (zBuf, i), Array.sub (rBuf, i))
                val v = if xorDst then Word64.xorb (Array.sub (mem, dstBase + i), outW) else outW
              in Array.update (mem, dstBase + i, v); store (i + 1) end
        in store 0 end

      fun compressArray (srcA : Word64.word array, dstA : Word64.word array) =
        let
          fun prep i =
            if i >= 128 then ()
            else
              let val x = Array.sub (srcA, i)
              in Array.update (rBuf, i, x); Array.update (zBuf, i, x); prep (i + 1) end
          val () = prep 0
          val () = permuteZ zBuf
          fun store i =
            if i >= 128 then ()
            else (Array.update (dstA, i, Word64.xorb (Array.sub (zBuf, i), Array.sub (rBuf, i))); store (i + 1))
        in store 0 end

      fun genAddrBlock (pass : int, lane : int, slice : int, counter : int) =
        let
          fun clr i = if i >= 128 then () else (Array.update (addrInp, i, 0w0); clr (i + 1))
          val () = clr 0
          val () = (
            Array.update (addrInp, 0, Word64.fromInt pass);
            Array.update (addrInp, 1, Word64.fromInt lane);
            Array.update (addrInp, 2, Word64.fromInt slice);
            Array.update (addrInp, 3, Word64.fromInt mPrime);
            Array.update (addrInp, 4, Word64.fromInt iterations);
            Array.update (addrInp, 5, 0w2); (* Argon2id *)
            Array.update (addrInp, 6, Word64.fromInt counter)
          )
          val () = compressArray (addrInp, zeroBlk)
        in compressArray (zeroBlk, addrBlk) end

      fun indexAlpha (pass : int, slice : int, idxInSeg : int, sameLane : bool, j1 : Word64.word) : int =
        let
          val refAreaSize =
            if pass = 0 then
              if slice = 0 then idxInSeg - 1
              else if sameLane then slice * segLen + idxInSeg - 1
              else slice * segLen + (if idxInSeg = 0 then ~1 else 0)
            else if sameLane then laneLen - segLen + idxInSeg - 1
            else laneLen - segLen + (if idxInSeg = 0 then ~1 else 0)
          val x = Word64.>> (Word64.* (j1, j1), 0w32)
          val y = Word64.>> (Word64.* (Word64.fromInt refAreaSize, x), 0w32)
          val relPos = refAreaSize - 1 - Word64.toInt y
          val startPos = if pass <> 0 andalso slice <> 3 then (slice + 1) * segLen else 0
        in
          (startPos + relPos) mod laneLen
        end

      fun runPass pass =
        if pass >= iterations then ()
        else
          let
            fun runSlice slice =
              if slice >= 4 then ()
              else
                let
                  val dataIndep = (pass = 0 andalso slice < 2)
                  fun runLane lane =
                    if lane >= lanes then ()
                    else
                      let
                        val startIdx = if pass = 0 andalso slice = 0 then 2 else 0
                        val addrCounter = ref 0
                        val () =
                          if dataIndep andalso startIdx > 0 then
                            (addrCounter := 1; genAddrBlock (pass, lane, slice, 1))
                          else ()
                        fun runIdx idx =
                          if idx >= segLen then ()
                          else
                            let
                              val curOff = slice * segLen + idx
                              val prevOff = if curOff = 0 then laneLen - 1 else curOff - 1
                              val (j1, j2) =
                                if dataIndep then
                                  let
                                    val posInAddr = idx mod 128
                                    val () =
                                      if posInAddr = 0 then
                                        (addrCounter := !addrCounter + 1;
                                         genAddrBlock (pass, lane, slice, !addrCounter))
                                      else ()
                                    val w = Array.sub (addrBlk, posInAddr)
                                  in (Word64.andb (w, mask32), Word64.>> (w, 0w32)) end
                                else
                                  let val w = Array.sub (mem, (lane * laneLen + prevOff) * 128)
                                  in (Word64.andb (w, mask32), Word64.>> (w, 0w32)) end
                              val refLane =
                                if pass = 0 andalso slice = 0 then lane
                                else Word64.toInt (Word64.mod (j2, Word64.fromInt lanes))
                              val refIdx = indexAlpha (pass, slice, idx, refLane = lane, j1)
                              val () = compressInto ((lane * laneLen + prevOff) * 128,
                                                     (refLane * laneLen + refIdx) * 128,
                                                     (lane * laneLen + curOff) * 128,
                                                     pass > 0)
                            in runIdx (idx + 1) end
                      in runIdx startIdx; runLane (lane + 1) end
                in runLane 0; runSlice (slice + 1) end
          in runSlice 0; runPass (pass + 1) end

      val () = runPass 0

      (* Final block C = XOR of last block of each lane *)
      val finalBlk = Array.array (128, 0w0 : Word64.word)
      fun xorFinal l =
        if l >= lanes then ()
        else
          let
            val base = (l * laneLen + laneLen - 1) * 128
            fun lp i =
              if i >= 128 then ()
              else (Array.update (finalBlk, i, Word64.xorb (Array.sub (finalBlk, i), Array.sub (mem, base + i))); lp (i + 1))
          in lp 0; xorFinal (l + 1) end
      val () = xorFinal 0

      val finalBytes =
        Word8Vector.tabulate (1024, fn i =>
          let val w = Array.sub (finalBlk, i div 8)
          in Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((i mod 8) * 8)), 0wxFF))) end)
    in
      blake2bLong (dkLen, finalBytes)
    end

  fun deriveArgon2id {password, salt, iterations, memoryKiB, lanes, dkLen} =
    argon2idFull {
      password = password, salt = salt,
      secret = Word8Vector.fromList [], associatedData = Word8Vector.fromList [],
      iterations = iterations, memoryKiB = memoryKiB, lanes = lanes, dkLen = dkLen
    }

  (* ---- Pure-SML Blowfish-CFB-64 (Legacy ODF 1.0-1.2, Schneier pi-3 tables via IntInf) ---- *)

  val blowfishInitCache : Word32.word vector option ref = ref NONE

  fun getBlowfishPiWords () : Word32.word vector =
    case !blowfishInitCache of
      SOME v => v
    | NONE =>
        let
          val nWords = 18 + 1024
          val bits = nWords * 32 + 128
          val one = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
          val mask = IntInf.- (one, IntInf.fromInt 1)
          fun arctan (invX : int) : IntInf.int =
            let
              val x2 = IntInf.fromInt (invX * invX)
              val t0 = IntInf.div (one, IntInf.fromInt invX)
              fun lp (term, k, acc) =
                if term = IntInf.fromInt 0 then acc
                else
                  let
                    val term' = IntInf.div (term, x2)
                    val k' = k + 2
                    val delta = IntInf.div (term', IntInf.fromInt k')
                    val acc' = if (k' div 2) mod 2 = 1 then IntInf.- (acc, delta) else IntInf.+ (acc, delta)
                  in lp (term', k', acc') end
            in lp (t0, 1, t0) end
          val pi = IntInf.* (IntInf.fromInt 4, IntInf.- (IntInf.* (IntInf.fromInt 4, arctan 5), arctan 239))
          val frac0 = IntInf.- (pi, IntInf.<< (IntInf.fromInt 3, Word.fromInt bits))
          val arr = Array.array (nWords, 0w0 : Word32.word)
          fun extract (i, frac) =
            if i >= nWords then ()
            else
              let
                val shifted = IntInf.<< (frac, 0w32)
                val w = Word32.fromLargeInt (IntInf.~>> (shifted, Word.fromInt bits))
              in
                Array.update (arr, i, w);
                extract (i + 1, IntInf.andb (shifted, mask))
              end
          val () = extract (0, frac0)
          val v = Array.vector arr
          val () = blowfishInitCache := SOME v
        in v end

  fun blowfishSetup (key : Word8Vector.vector) : Word32.word array * Word32.word array =
    let
      val init = getBlowfishPiWords ()
      val p = Array.tabulate (18, fn i => Vector.sub (init, i))
      val s = Array.tabulate (1024, fn i => Vector.sub (init, 18 + i))
      val kLen = Word8Vector.length key
      fun keyByte idx = Word32.fromInt (Word8.toInt (Word8Vector.sub (key, idx mod kLen)))
      fun xorP (i, ki) =
        if i >= 18 then ()
        else
          let
            val kw =
              Word32.orb (Word32.<< (keyByte ki, 0w24),
              Word32.orb (Word32.<< (keyByte (ki + 1), 0w16),
              Word32.orb (Word32.<< (keyByte (ki + 2), 0w8), keyByte (ki + 3))))
          in Array.update (p, i, Word32.xorb (Array.sub (p, i), kw)); xorP (i + 1, ki + 4) end
      val () = xorP (0, 0)

      fun f (x : Word32.word) : Word32.word =
        let
          val a = Word32.toInt (Word32.andb (Word32.>> (x, 0w24), 0wxFF))
          val b = Word32.toInt (Word32.andb (Word32.>> (x, 0w16), 0wxFF))
          val c = Word32.toInt (Word32.andb (Word32.>> (x, 0w8), 0wxFF))
          val d = Word32.toInt (Word32.andb (x, 0wxFF))
          val h = Word32.+ (Array.sub (s, a), Array.sub (s, 256 + b))
        in Word32.+ (Word32.xorb (h, Array.sub (s, 512 + c)), Array.sub (s, 768 + d)) end

      fun encBlock (xl0 : Word32.word, xr0 : Word32.word) : Word32.word * Word32.word =
        let
          fun rd (i, xl, xr) =
            if i >= 16 then
              (Word32.xorb (xr, Array.sub (p, 17)), Word32.xorb (xl, Array.sub (p, 16)))
            else
              let
                val xl' = Word32.xorb (xl, Array.sub (p, i))
                val xr' = Word32.xorb (f xl', xr)
              in rd (i + 1, xr', xl') end
        in rd (0, xl0, xr0) end

      fun subP (i, xl, xr) =
        if i >= 18 then (xl, xr)
        else
          let val (l, r) = encBlock (xl, xr)
          in Array.update (p, i, l); Array.update (p, i + 1, r); subP (i + 2, l, r) end
      val (l0, r0) = subP (0, 0w0, 0w0)

      fun subS (i, xl, xr) =
        if i >= 1024 then ()
        else
          let val (l, r) = encBlock (xl, xr)
          in Array.update (s, i, l); Array.update (s, i + 1, r); subS (i + 2, l, r) end
      val () = subS (0, l0, r0)
    in (p, s) end

  fun blowfishEncryptBlock (p : Word32.word array, s : Word32.word array, xl0 : Word32.word, xr0 : Word32.word) =
    let
      fun f (x : Word32.word) : Word32.word =
        let
          val a = Word32.toInt (Word32.andb (Word32.>> (x, 0w24), 0wxFF))
          val b = Word32.toInt (Word32.andb (Word32.>> (x, 0w16), 0wxFF))
          val c = Word32.toInt (Word32.andb (Word32.>> (x, 0w8), 0wxFF))
          val d = Word32.toInt (Word32.andb (x, 0wxFF))
          val h = Word32.+ (Array.sub (s, a), Array.sub (s, 256 + b))
        in Word32.+ (Word32.xorb (h, Array.sub (s, 512 + c)), Array.sub (s, 768 + d)) end
      fun rd (i, xl, xr) =
        if i >= 16 then
          (Word32.xorb (xr, Array.sub (p, 17)), Word32.xorb (xl, Array.sub (p, 16)))
        else
          let val xl' = Word32.xorb (xl, Array.sub (p, i))
              val xr' = Word32.xorb (f xl', xr)
          in rd (i + 1, xr', xl') end
    in rd (0, xl0, xr0) end

  fun blowfishCfb64 (encrypt : bool, key : Word8Vector.vector, iv : Word8Vector.vector, data : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val () = if Word8Vector.length iv <> 8 then fail (CorruptEncryptionData, "Blowfish-CFB requires 8-byte IV") else ()
      val (p, s) = blowfishSetup key
      val n = Word8Vector.length data
      val out = Word8Array.array (n, 0w0)
      val sr = Word8Array.tabulate (8, fn i => Word8Vector.sub (iv, i))
      fun srU32 off =
        Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, off))), 0w24),
        Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, off + 1))), 0w16),
        Word32.orb (Word32.<< (Word32.fromInt (Word8.toInt (Word8Array.sub (sr, off + 2))), 0w8),
                    Word32.fromInt (Word8.toInt (Word8Array.sub (sr, off + 3))))))
      fun loop off =
        if off >= n then ()
        else
          let
            val (el, er) = blowfishEncryptBlock (p, s, srU32 0, srU32 4)
            fun ksByte i =
              let val w = if i < 4 then el else er
              in Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt ((3 - (i mod 4)) * 8)), 0wxFF))) end
            val blkLen = Int.min (8, n - off)
            fun step i =
              if i >= blkLen then ()
              else
                let
                  val inpB = Word8Vector.sub (data, off + i)
                  val outB = Word8.xorb (inpB, ksByte i)
                in
                  Word8Array.update (out, off + i, outB);
                  Word8Array.update (sr, i, if encrypt then outB else inpB);
                  step (i + 1)
                end
          in step 0; loop (off + 8) end
      val () = loop 0
    in Word8Array.vector out end

  (* ---- XML <manifest:encryption-data> Codec ---- *)

  val uriBlowfish   = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#blowfish"
  val uriAes128Cbc  = "http://www.w3.org/2001/04/xmlenc#aes128-cbc"
  val uriAes192Cbc  = "http://www.w3.org/2001/04/xmlenc#aes192-cbc"
  val uriAes256Cbc  = "http://www.w3.org/2001/04/xmlenc#aes256-cbc"
  val uriAes256Gcm  = "http://www.w3.org/2009/xmlenc11#aes256-gcm"
  val uriPbkdf2     = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#PBKDF2"
  val uriArgon2Lo   = "urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0#argon2id"
  val uriArgon2Odf  = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#argon2id"
  val uriStartSha1  = "http://www.w3.org/2000/09/xmldsig#sha1"
  val uriStartSha256 = "http://www.w3.org/2000/09/xmldsig#sha256"
  val uriSha1_1k    = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha1-1k"
  val uriSha256_1k  = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k"

  fun stripWs s = String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode s))

  fun mAttr (el : Xml.element, loc : string) : string option =
    Xml.attrValQ (el, {uri = SOME OdfNs.nsManifest, localName = loc})

  fun loOrMAttr (el : Xml.element, loc : string) : string option =
    case Xml.attrValQ (el, {uri = SOME OdfNs.nsLoext, localName = loc}) of
      SOME v => SOME v
    | NONE => mAttr (el, loc)

  fun parseEncryptionData {elem : Xml.element, uncompressedSize : IntInf.int} : entry_encryption =
    let
      val csumTypeStr = Option.getOpt (mAttr (elem, "checksum-type"), "")
      val checksum =
        if csumTypeStr = "" then ChecksumNone
        else if csumTypeStr = uriSha256_1k orelse csumTypeStr = "SHA256/1K" then ChecksumSha256_1K
        else if csumTypeStr = uriSha1_1k orelse csumTypeStr = "SHA1/1K" then ChecksumSha1_1K
        else fail (UnsupportedAlgorithm, "unsupported ODF checksum-type '" ^ csumTypeStr ^ "'")
      val checksumBytes =
        case mAttr (elem, "checksum") of
          NONE => NONE
        | SOME b64 => Base64.decode (stripWs b64)

      val algEl =
        case Xml.findChild (elem, {uri = SOME OdfNs.nsManifest, localName = "algorithm"}) of
          SOME e => e
        | NONE => fail (CorruptEncryptionData, "missing <manifest:algorithm>")
      val algName = Option.getOpt (mAttr (algEl, "algorithm-name"), "")
      val (cipher, defaultKeySize) =
        if algName = uriAes256Cbc then (Aes256Cbc, 32)
        else if algName = uriAes192Cbc then (Aes192Cbc, 24)
        else if algName = uriAes128Cbc then (Aes128Cbc, 16)
        else if algName = uriAes256Gcm then (Aes256Gcm, 32)
        else if algName = uriBlowfish orelse algName = "Blowfish CFB" then (BlowfishCfb, 16)
        else fail (UnsupportedAlgorithm, "unsupported ODF cipher '" ^ algName ^ "'")
      val iv =
        case Option.mapPartial (Base64.decode o stripWs) (mAttr (algEl, "initialisation-vector")) of
          SOME v => v
        | NONE => fail (CorruptEncryptionData, "missing/invalid initialisation-vector")

      val kdEl =
        case Xml.findChild (elem, {uri = SOME OdfNs.nsManifest, localName = "key-derivation"}) of
          SOME e => e
        | NONE => fail (CorruptEncryptionData, "missing <manifest:key-derivation>")
      val kdName = Option.getOpt (mAttr (kdEl, "key-derivation-name"), "")
      val salt =
        case Option.mapPartial (Base64.decode o stripWs) (mAttr (kdEl, "salt")) of
          SOME v => v
        | NONE => fail (CorruptEncryptionData, "missing/invalid KDF salt")
      val keySize = Option.getOpt (Option.mapPartial Int.fromString (mAttr (kdEl, "key-size")), defaultKeySize)

      val startKey =
        case Xml.findChild (elem, {uri = SOME OdfNs.nsManifest, localName = "start-key-generation"}) of
          NONE => if cipher = BlowfishCfb then StartSha1 else StartSha256
        | SOME skEl =>
            let val skName = Option.getOpt (mAttr (skEl, "start-key-generation-name"), "")
            in
              if skName = uriStartSha256 orelse skName = "SHA256" then StartSha256
              else if skName = uriStartSha1 orelse skName = "SHA1" then StartSha1
              else if skName = "" then StartNone
              else fail (UnsupportedAlgorithm, "unsupported start-key-generation '" ^ skName ^ "'")
            end

      val kdf =
        if kdName = uriPbkdf2 orelse kdName = "PBKDF2" then
          let
            val iters = Option.getOpt (Option.mapPartial Int.fromString (mAttr (kdEl, "iteration-count")), 1024)
            val pbkdfDigest = Option.getOpt (mAttr (kdEl, "key-derivation-digest"), "")
          in
            if pbkdfDigest = uriStartSha256 then Pbkdf2Sha256 {iterations = iters}
            else Pbkdf2Sha1 {iterations = iters}
          end
        else if kdName = uriArgon2Lo orelse kdName = uriArgon2Odf orelse kdName = "argon2id" then
          let
            val t = Option.getOpt (Option.mapPartial Int.fromString (loOrMAttr (kdEl, "argon2-t")), 3)
            val m = Option.getOpt (Option.mapPartial Int.fromString (loOrMAttr (kdEl, "argon2-m")), 65536)
            val p = Option.getOpt (Option.mapPartial Int.fromString (loOrMAttr (kdEl, "argon2-p")), 4)
          in Argon2id {iterations = t, memoryKiB = m, lanes = p} end
        else fail (UnsupportedAlgorithm, "unsupported ODF key-derivation '" ^ kdName ^ "'")
    in
      {cipher = cipher, kdf = kdf, startKey = startKey, checksum = checksum,
       checksumBytes = checksumBytes, salt = salt, iv = iv,
       keySize = keySize, uncompressedSize = uncompressedSize}
    end

  fun writeEncryptionData (m : entry_encryption) : Xml.element =
    let
      val mf = XmlBuild.ns {prefix = SOME "manifest", uri = OdfNs.nsManifest}
      val lo = XmlBuild.ns {prefix = SOME "loext", uri = OdfNs.nsLoext}
      val csumAttrs =
        case (#checksum m, #checksumBytes m) of
          (ChecksumSha256_1K, SOME b) => [#attr mf ("checksum-type", uriSha256_1k), #attr mf ("checksum", Base64.encode b)]
        | (ChecksumSha1_1K, SOME b) => [#attr mf ("checksum-type", uriSha1_1k), #attr mf ("checksum", Base64.encode b)]
        | _ => []
      val algName =
        case #cipher m of
          BlowfishCfb => uriBlowfish
        | Aes128Cbc => uriAes128Cbc
        | Aes192Cbc => uriAes192Cbc
        | Aes256Cbc => uriAes256Cbc
        | Aes256Gcm => uriAes256Gcm
      val algNode =
        #node mf "algorithm" [
          #attr mf ("algorithm-name", algName),
          #attr mf ("initialisation-vector", Base64.encode (#iv m))
        ] []
      val kdNode =
        case #kdf m of
          Pbkdf2Sha1 {iterations} =>
            #node mf "key-derivation" [
              #attr mf ("key-derivation-name", "PBKDF2"),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr mf ("iteration-count", Int.toString iterations),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
        | Pbkdf2Sha256 {iterations} =>
            #node mf "key-derivation" [
              #attr mf ("key-derivation-name", "PBKDF2"),
              #attr mf ("key-derivation-digest", uriStartSha256),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr mf ("iteration-count", Int.toString iterations),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
        | Argon2id {iterations, memoryKiB, lanes} =>
            #node mf "key-derivation" [
              #decl lo,
              #attr mf ("key-derivation-name", uriArgon2Lo),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr lo ("argon2-t", Int.toString iterations),
              #attr lo ("argon2-m", Int.toString memoryKiB),
              #attr lo ("argon2-p", Int.toString lanes),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
      val skNodes =
        case #startKey m of
          StartSha256 => [#node mf "start-key-generation" [#attr mf ("start-key-generation-name", uriStartSha256), #attr mf ("key-size", "32")] []]
        | StartSha1 => [#node mf "start-key-generation" [#attr mf ("start-key-generation-name", uriStartSha1), #attr mf ("key-size", "20")] []]
        | StartNone => []
    in
      #el mf "encryption-data" csumAttrs (algNode :: skNodes @ [kdNode])
    end

  (* ---- High-Level ODF Entry Encryption & Decryption ---- *)

  fun deriveStartKey (sk : start_key_alg, password : string) : Word8Vector.vector =
    let val pwBytes = Byte.stringToBytes password
    in
      case sk of
        StartSha256 => Sha256.digestBytes pwBytes
      | StartSha1 => Sha1.digestBytes pwBytes
      | StartNone => pwBytes
    end

  fun deriveCipherKey (lim : decrypt_limits option, kdf : kdf_alg, startKeyBytes : Word8Vector.vector,
                       salt : Word8Vector.vector, keySize : int) : Word8Vector.vector =
    case kdf of
      Pbkdf2Sha1 {iterations} =>
        let
          val () =
            case lim of
              SOME l => if iterations > #maxPbkdf2Iterations l then fail (LimitExceeded, "PBKDF2 iteration count exceeds limit") else ()
            | NONE => ()
        in Pbkdf2Sha1.derive {password = startKeyBytes, salt = salt, iterations = iterations, dkLen = keySize} end
    | Pbkdf2Sha256 {iterations} =>
        let
          val () =
            case lim of
              SOME l => if iterations > #maxPbkdf2Iterations l then fail (LimitExceeded, "PBKDF2 iteration count exceeds limit") else ()
            | NONE => ()
        in Pbkdf2Sha256.derive {password = startKeyBytes, salt = salt, iterations = iterations, dkLen = keySize} end
    | Argon2id {iterations, memoryKiB, lanes} =>
        let
          val () =
            case lim of
              SOME l =>
                if memoryKiB > #maxArgon2MemoryKiB l then fail (LimitExceeded, "Argon2id memory exceeds maxArgon2MemoryKiB")
                else if iterations > #maxArgon2Iterations l then fail (LimitExceeded, "Argon2id iterations exceed maxArgon2Iterations")
                else ()
            | NONE => ()
        in deriveArgon2id {password = startKeyBytes, salt = salt, iterations = iterations, memoryKiB = memoryKiB, lanes = lanes, dkLen = keySize} end

  fun computeChecksum (alg : checksum_alg, compBytes : Word8Vector.vector) : Word8Vector.vector option =
    let
      val prefixLen = Int.min (1024, Word8Vector.length compBytes)
      val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (compBytes, 0, SOME prefixLen))
    in
      case alg of
        ChecksumSha256_1K => SOME (Sha256.digestBytes prefix)
      | ChecksumSha1_1K => SOME (Sha1.digestBytes prefix)
      | ChecksumNone => NONE
    end

  fun randomBytes (seed : Word64.word, n : int) : Word8Vector.vector =
    let
      val rng = ref (Random.fromSeed seed)
      fun nextB _ =
        let val (w, r') = Random.word64 (!rng)
        in rng := r'; Word8.fromInt (Word64.toInt (Word64.andb (w, 0wxFF))) end
    in Word8Vector.tabulate (n, nextB) end

  fun encryptEntry (prof : encrypt_profile) {password : string, plaintext : Word8Vector.vector}
      : {ciphertext : Word8Vector.vector, meta : entry_encryption} =
    let
      val seed0 = Option.getOpt (#rngSeed prof, 0w20261214)
      val compBytes = Deflate.compress Deflate.Default plaintext
      val (keySize, ivLen, startKey, checksum) =
        case #cipher prof of
          BlowfishCfb => (16, 8, StartSha1, ChecksumSha1_1K)
        | Aes128Cbc => (16, 16, StartSha256, ChecksumSha256_1K)
        | Aes192Cbc => (24, 16, StartSha256, ChecksumSha256_1K)
        | Aes256Cbc => (32, 16, StartSha256, ChecksumSha256_1K)
        | Aes256Gcm => (32, 12, StartSha256, ChecksumNone)
      val salt = randomBytes (Word64.+ (seed0, 0w1), 16)
      val iv = randomBytes (Word64.+ (seed0, 0w2), ivLen)
      val padBytes = randomBytes (Word64.+ (seed0, 0w3), 16)
      val skBytes = deriveStartKey (startKey, password)
      val cKey = deriveCipherKey (NONE, #kdf prof, skBytes, salt, keySize)
      val csumBytes = computeChecksum (checksum, compBytes)
      val ct =
        case #cipher prof of
          BlowfishCfb => blowfishCfb64 (true, cKey, iv, compBytes)
        | Aes128Cbc => ArchiveAes.cbcEncryptW3cPad {key = ArchiveAes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes192Cbc => ArchiveAes.cbcEncryptW3cPad {key = ArchiveAes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes256Cbc => ArchiveAes.cbcEncryptW3cPad {key = ArchiveAes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes256Gcm =>
            let
              val {ciphertext, tag} = ArchiveAes.gcmEncrypt {
                key = ArchiveAes.expandKey cKey, iv = iv,
                aad = Word8Vector.fromList [], plaintext = compBytes
              }
            in Word8Vector.concat [ciphertext, tag] end
    in
      {
        ciphertext = ct,
        meta = {
          cipher = #cipher prof, kdf = #kdf prof, startKey = startKey,
          checksum = checksum, checksumBytes = csumBytes,
          salt = salt, iv = iv, keySize = keySize,
          uncompressedSize = IntInf.fromInt (Word8Vector.length plaintext)
        }
      }
    end

  fun decryptEntry (lim : decrypt_limits) {password : string, ciphertext : Word8Vector.vector, meta : entry_encryption}
      : Word8Vector.vector =
    let
      val () =
        case #maxUncompressedBytes lim of
          SOME cap =>
            if IntInf.> (#uncompressedSize meta, cap) then
              fail (LimitExceeded, "encrypted entry uncompressed size exceeds limit")
            else ()
        | NONE => ()
      val skBytes = deriveStartKey (#startKey meta, password)
      val cKey = deriveCipherKey (SOME lim, #kdf meta, skBytes, #salt meta, #keySize meta)
      val compBytes =
        case #cipher meta of
          BlowfishCfb => blowfishCfb64 (false, cKey, #iv meta, ciphertext)
        | Aes128Cbc =>
            (ArchiveAes.cbcDecryptW3cPad {key = ArchiveAes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle ArchiveAes.AesError _ => fail (WrongPassword, "AES-128-CBC decryption/padding failed"))
        | Aes192Cbc =>
            (ArchiveAes.cbcDecryptW3cPad {key = ArchiveAes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle ArchiveAes.AesError _ => fail (WrongPassword, "AES-192-CBC decryption/padding failed"))
        | Aes256Cbc =>
            (ArchiveAes.cbcDecryptW3cPad {key = ArchiveAes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle ArchiveAes.AesError _ => fail (WrongPassword, "AES-256-CBC decryption/padding failed"))
        | Aes256Gcm =>
            let val n = Word8Vector.length ciphertext
            in
              if n < 16 then fail (CorruptEncryptionData, "AES-256-GCM ciphertext shorter than 16-byte tag")
              else
                let
                  val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, 0, SOME (n - 16)))
                  val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, n - 16, SOME 16))
                in
                  ArchiveAes.gcmDecrypt {
                    key = ArchiveAes.expandKey cKey, iv = #iv meta,
                    aad = Word8Vector.fromList [], ciphertext = ct, tag = tag
                  }
                  handle ArchiveAes.AesError _ => fail (IntegrityCheckFailed, "AES-256-GCM authentication tag mismatch")
                end
            end
      val () =
        case (#checksum meta, #checksumBytes meta) of
          (ChecksumNone, _) => ()
        | (alg, SOME expCsum) =>
            (case computeChecksum (alg, compBytes) of
               SOME actCsum =>
                 if ConstantTime.equalBytes (actCsum, expCsum) then ()
                 else fail (WrongPassword, "ODF entry checksum mismatch (wrong password or tampered ciphertext)")
             | NONE => ())
        | (_, NONE) => ()
      val maxOut = Option.map IntInf.toInt (#maxUncompressedBytes lim)
    in
      Deflate.decompressWithLimit maxOut compBytes
      handle Deflate.CompressError {message, ...} =>
        fail (WrongPassword, "ODF decrypted payload inflate failed: " ^ message)
    end
end
