(* 7z `7zAES` (Method `06 F1 07 01`) encryption and decryption over ArchiveAes
   and lib/digest Sha256 (docs/plans/lib/7zip.md, M6).

   Implements: SEVEN_ZIP_CRYPTO *)
structure SevenZipCrypto :> SEVEN_ZIP_CRYPTO =
struct
  type aes_props = {
    numCyclesPower : int,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector
  }

  exception CryptoError of {code : string, message : string}

  fun fail (code, msg) = raise CryptoError {code = code, message = msg}

  val defaultCyclesPower = 19
  val defaultMaxCyclesPower = 24

  fun padIv16 (v : Word8Vector.vector) : Word8Vector.vector =
    let val n = Word8Vector.length v
    in
      if n > 16 then fail ("CRYPTO-PROPS", "7zAES IV exceeds 16 bytes")
      else if n = 16 then v
      else Word8Vector.tabulate (16, fn i => if i < n then Word8Vector.sub (v, i) else 0w0)
    end

  fun decodeProps (v : Word8Vector.vector) : aes_props =
    let val len = Word8Vector.length v
    in
      if len < 1 then fail ("CRYPTO-PROPS", "empty 7zAES property block")
      else
        let
          val b0 = Word8.toInt (Word8Vector.sub (v, 0))
          val cycles = b0 mod 64
          val ivFlag = (b0 div 64) mod 2
          val saltFlag = (b0 div 128) mod 2
        in
          if ivFlag = 0 andalso saltFlag = 0 then
            {numCyclesPower = cycles, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn _ => 0w0)}
          else if len < 2 then
            fail ("CRYPTO-PROPS", "truncated 7zAES salt/IV length byte")
          else
            let
              val b1 = Word8.toInt (Word8Vector.sub (v, 1))
              val saltLen = saltFlag + (b1 div 16)
              val ivLen = ivFlag + (b1 mod 16)
            in
              if 2 + saltLen + ivLen > len then
                fail ("CRYPTO-PROPS", "truncated 7zAES salt/IV bytes")
              else
                let
                  val salt = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 2, SOME saltLen))
                  val ivRaw = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 2 + saltLen, SOME ivLen))
                in
                  {numCyclesPower = cycles, salt = salt, iv = padIv16 ivRaw}
                end
            end
        end
    end

  fun trimTrailingZeros (v : Word8Vector.vector) : Word8Vector.vector =
    let
      fun findLast i =
        if i < 0 then 0
        else if Word8Vector.sub (v, i) <> 0w0 then i + 1
        else findLast (i - 1)
      val keep = findLast (Word8Vector.length v - 1)
    in Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME keep)) end

  fun encodeProps ({numCyclesPower, salt, iv} : aes_props) : Word8Vector.vector =
    let
      val () = if numCyclesPower < 0 orelse numCyclesPower > 63 then fail ("CRYPTO-PROPS", "numCyclesPower must be 0..63") else ()
      val saltLen = Word8Vector.length salt
      val () = if saltLen > 16 then fail ("CRYPTO-PROPS", "7zAES salt exceeds 16 bytes") else ()
      val ivFull = padIv16 iv
      val ivTrim = trimTrailingZeros ivFull
      val ivLen = Word8Vector.length ivTrim
      val b = ByteBuf.new (2 + saltLen + ivLen)
    in
      if saltLen = 0 andalso ivLen = 0 then
        (ByteBuf.pushIntByte (b, numCyclesPower); ByteBuf.toVector b)
      else
        let
          val saltFlag = if saltLen > 0 then 1 else 0
          val ivFlag = if ivLen > 0 then 1 else 0
          val b0 = numCyclesPower + ivFlag * 64 + saltFlag * 128
          val b1 = (if saltLen > 0 then (saltLen - 1) * 16 else 0) + (if ivLen > 0 then ivLen - 1 else 0)
        in
          ByteBuf.pushIntByte (b, b0);
          ByteBuf.pushIntByte (b, b1);
          ByteBuf.pushBytes (b, salt);
          ByteBuf.pushBytes (b, ivTrim);
          ByteBuf.toVector b
        end
    end

  fun deriveKey {password : string, props : aes_props, maxCyclesPower : int} : Word8Vector.vector =
    let
      val cycles = #numCyclesPower props
      val salt = #salt props
      val pwdBytes = Encoding.encodeString (Encoding.Utf16LE, password)
      val saltLen = Word8Vector.length salt
      val pwdLen = Word8Vector.length pwdBytes
    in
      if cycles = 63 then
        let
          val raw = Word8Vector.concat [salt, pwdBytes]
          val n = Word8Vector.length raw
        in Word8Vector.tabulate (32, fn i => if i < n then Word8Vector.sub (raw, i) else 0w0) end
      else if cycles > maxCyclesPower then
        fail ("KDF-LIMIT", "7zAES numCyclesPower (" ^ Int.toString cycles ^ ") exceeds maxCyclesPower (" ^ Int.toString maxCyclesPower ^ ")")
      else
        let
          val totalRounds = Word.toInt (Word.<< (0w1, Word.fromInt cycles))
          val unitLen = saltLen + pwdLen + 8
          val batchSize = Int.min (totalRounds, 256)
          val buf = Word8Array.array (batchSize * unitLen, 0w0)
          fun initSlot s =
            if s >= batchSize then ()
            else
              let
                val base = s * unitLen
                fun cpS i = if i >= saltLen then () else (Word8Array.update (buf, base + i, Word8Vector.sub (salt, i)); cpS (i + 1))
                fun cpP i = if i >= pwdLen then () else (Word8Array.update (buf, base + saltLen + i, Word8Vector.sub (pwdBytes, i)); cpP (i + 1))
              in cpS 0; cpP 0; initSlot (s + 1) end
          val () = initSlot 0

          fun stampCounter (slotBase, roundNum) =
            let
              val cOff = slotBase + saltLen + pwdLen
              val w = Word32.fromInt roundNum
            in
              Word8Array.update (buf, cOff,     Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (w, 0wxFF))));
              Word8Array.update (buf, cOff + 1, Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
              Word8Array.update (buf, cOff + 2, Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
              Word8Array.update (buf, cOff + 3, Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (Word32.>> (w, 0w24), 0wxFF))))
            end

          fun runBatches (done, ctx) =
            if done >= totalRounds then ctx
            else
              let
                val count = Int.min (batchSize, totalRounds - done)
                fun stamp j = if j >= count then () else (stampCounter (j * unitLen, done + j); stamp (j + 1))
                val () = stamp 0
                val chunk = Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME (count * unitLen)))
                val ctx' = Sha256.updateBytes (ctx, chunk)
              in runBatches (done + count, ctx') end
          val finalCtx = runBatches (0, Sha256.empty)
        in Sha256.finishBytes finalCtx end
    end

  fun encrypt {password : string, props : aes_props, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val keyBytes = deriveKey {password = password, props = props, maxCyclesPower = 62}
      val key = ArchiveAes.expandKey keyBytes
      val iv = padIv16 (#iv props)
    in
      ArchiveAes.cbcEncryptZeroPad {key = key, iv = iv, data = data}
      handle ArchiveAes.AesError {code, message} => fail (code, message)
    end

  fun decrypt {password : string, props : aes_props, maxCyclesPower : int,
               unpackSize : IntInf.int, data : Word8Vector.vector} : Word8Vector.vector =
    if IntInf.< (unpackSize, 0) then fail ("CRYPTO-PARAM", "negative 7zAES unpackSize")
    else if Word8Vector.length data mod 16 <> 0 then
      fail ("AES-BLOCK-LEN", "7zAES ciphertext length is not a multiple of 16")
    else
      let
        val keyBytes = deriveKey {password = password, props = props, maxCyclesPower = maxCyclesPower}
        val key = ArchiveAes.expandKey keyBytes
        val iv = padIv16 (#iv props)
        val plainPad =
          ArchiveAes.cbcDecrypt {key = key, iv = iv, data = data}
          handle ArchiveAes.AesError {code, message} => fail (code, message)
        val pLen = Word8Vector.length plainPad
        val uLen = IntInf.toInt (IntInf.min (unpackSize, IntInf.fromInt pLen))
      in
        if uLen = pLen then plainPad
        else Word8VectorSlice.vector (Word8VectorSlice.slice (plainPad, 0, SOME uLen))
      end

  val nonceSeq = ref (0w1 : Word64.word)

  fun makeRandomProps {cyclesPower : int, saltLen : int, ivLen : int, seed : Word64.word option} : aes_props =
    let
      val () = if cyclesPower < 0 orelse cyclesPower > 63 then fail ("CRYPTO-PROPS", "cyclesPower out of range") else ()
      val () = if saltLen < 0 orelse saltLen > 16 orelse ivLen < 0 orelse ivLen > 16 then
                 fail ("CRYPTO-PROPS", "saltLen/ivLen must be 0..16")
               else ()
      val seedVal =
        case seed of
          SOME s => s
        | NONE =>
            let
              val t = Word64.fromLargeInt (Time.toMicroseconds (Time.now ()))
              val seq = !nonceSeq
              val () = nonceSeq := Word64.+ (seq, 0w1)
            in Word64.xorb (t, Word64.* (seq, 0wx9E3779B97F4A7C15)) end
      val rng0 = Random.fromSeed seedVal
      fun drawVec (0, g) = (Word8Vector.fromList [], g)
        | drawVec (k, g) =
            let
              val arr = Word8Array.array (k, 0w0)
              fun lp (i, r) =
                if i >= k then r
                else let val (b, r') = Random.int (0, 255) r in Word8Array.update (arr, i, Word8.fromInt b); lp (i + 1, r') end
              val g' = lp (0, g)
            in (Word8Array.vector arr, g') end
      val (salt, rng1) = drawVec (saltLen, rng0)
      val (ivRaw, _) = drawVec (ivLen, rng1)
    in {numCyclesPower = cyclesPower, salt = salt, iv = padIv16 ivRaw} end
end
