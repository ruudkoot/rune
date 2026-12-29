(* ZIP entry encryption and decryption: Traditional PKWARE ZipCrypto
   (APPNOTE section 6.1) and WinZip AE-1 / AE-2 (FIPS 197 AES-128/192/256
   little-endian 1-based CTR + PBKDF2-HMAC-SHA1 via lib/digest's Pbkdf2Sha1 +
   constant-time HMAC-SHA1-80 via lib/digest's Sha1 and ConstantTime.equal).

   Implements: ZIP_CRYPTO *)
structure ZipCrypto :> ZIP_CRYPTO =
struct
  exception CryptoError of {code : string, message : string}

  fun fail (code, msg) = raise CryptoError {code = code, message = msg}

  (* ---- PBKDF2-HMAC-SHA1 (delegated to lib/digest Pbkdf2Sha1) ---- *)

  fun pbkdf2HmacSha1 {password, salt, iterations, dkLen} : Word8Vector.vector =
    if iterations < 1 orelse dkLen < 0 then
      fail ("CRYPTO-PARAM", "invalid PBKDF2 iterations or dkLen")
    else
      Pbkdf2Sha1.derive {
        password = Byte.stringToBytes password,
        salt = salt,
        iterations = iterations,
        dkLen = dkLen
      }

  (* ---- Streaming Cipher Union (delegates FIPS 197 AES to Aes) ---- *)

  datatype cipher =
      TradCipher of {
        encrypting : bool,
        k0 : Word32.word ref,
        k1 : Word32.word ref,
        k2 : Word32.word ref
      }
    | AesCipher of {
        encrypting : bool,
        key : Aes.key,
        ctr : Word8Array.array,
        ks : Word8Array.array,
        ksPos : int ref,
        hmacInit : HmacSha1.context,
        hmac : HmacSha1.context ref,
        preverifiedTag : Word8Vector.vector option ref
      }

  fun tradUpdateKeys (k0 : Word32.word ref, k1 : Word32.word ref, k2 : Word32.word ref, b : Word8.word) =
    let
      val n0 = Crc32.updateByte (!k0, b)
      val n1 = Word32.+ (Word32.* (Word32.+ (!k1, Word32.andb (n0, 0wxFF)), 0w134775813), 0w1)
      val n2 = Crc32.updateByte (!k2, Word8.fromInt (Word32.toInt (Word32.>> (n1, 0w24))))
    in
      k0 := n0; k1 := n1; k2 := n2
    end

  fun tradKeyByte (k2 : Word32.word) : Word8.word =
    let
      val temp = Word32.orb (Word32.andb (k2, 0wxFFFF), 0w2)
      val prod = Word32.>> (Word32.* (temp, Word32.xorb (temp, 0w1)), 0w8)
    in
      Word8.fromInt (Word32.toInt (Word32.andb (prod, 0wxFF)))
    end

  fun initTradKeys (password : string) =
    let
      val k0 = ref (0wx12345678 : Word32.word)
      val k1 = ref (0wx23456789 : Word32.word)
      val k2 = ref (0wx34567890 : Word32.word)
      val n = String.size password
      fun feed i =
        if i >= n then ()
        else (tradUpdateKeys (k0, k1, k2, Word8.fromInt (Char.ord (String.sub (password, i)))); feed (i + 1))
    in
      feed 0;
      (k0, k1, k2)
    end

  fun newTraditionalDecryptor {password, header12, checkByte} : cipher =
    if Word8Vector.length header12 <> 12 then
      fail ("TRUNCATED", "truncated Traditional ZipCrypto 12-byte header")
    else
      let
        val (k0, k1, k2) = initTradKeys password
        val lastPlain = ref 0w0
        fun decHdr i =
          if i >= 12 then ()
          else
            let
              val c = Word8Vector.sub (header12, i)
              val p = Word8.xorb (c, tradKeyByte (!k2))
            in
              tradUpdateKeys (k0, k1, k2, p);
              lastPlain := p;
              decHdr (i + 1)
            end
        val () = decHdr 0
      in
        if !lastPlain <> checkByte then
          fail ("BAD-PASSWORD", "incorrect Traditional ZipCrypto password")
        else
          TradCipher {encrypting = false, k0 = k0, k1 = k1, k2 = k2}
      end

  fun newTraditionalEncryptorWith {password : string, checkByte : Word8.word, rng : Random.gen option} =
    let
      val (k0, k1, k2) = initTradKeys password
      val hdr = Word8Array.array (12, 0w0)
      val (randBytes, rng') =
        case rng of
          NONE => (CryptoRandom.osBytes 11, NONE)
        | SOME g0 =>
            let
              val a = Word8Array.array (11, 0w0)
              fun draw (i, g) =
                if i >= 11 then g
                else
                  let val (r, g') = Random.int (0, 255) g
                  in Word8Array.update (a, i, Word8.fromInt r); draw (i + 1, g') end
              val g1 = draw (0, g0)
            in
              (Word8Array.vector a, SOME g1)
            end
      fun fill i =
        if i >= 11 then ()
        else
          let
            val p = Word8Vector.sub (randBytes, i)
            val c = Word8.xorb (p, tradKeyByte (!k2))
          in
            tradUpdateKeys (k0, k1, k2, p);
            Word8Array.update (hdr, i, c);
            fill (i + 1)
          end
      val () = fill 0
      val c11 = Word8.xorb (checkByte, tradKeyByte (!k2))
      val () = tradUpdateKeys (k0, k1, k2, checkByte)
      val () = Word8Array.update (hdr, 11, c11)
    in
      {cipher = TradCipher {encrypting = true, k0 = k0, k1 = k1, k2 = k2},
       header12 = Word8Array.vector hdr,
       rng = rng'}
    end

  fun newTraditionalEncryptor {password, checkByte, rng} =
    let
      val {cipher, header12, rng = rOpt} =
        newTraditionalEncryptorWith {password = password, checkByte = checkByte, rng = SOME rng}
    in
      {cipher = cipher, header12 = header12, rng = Option.valOf rOpt}
    end

  fun saltLength s =
    case s of
      ZipFormat.Aes128 => 8
    | ZipFormat.Aes192 => 12
    | ZipFormat.Aes256 => 16

  fun keyLength s =
    case s of
      ZipFormat.Aes128 => 16
    | ZipFormat.Aes192 => 24
    | ZipFormat.Aes256 => 32

  fun initCtr () =
    let val a = Word8Array.array (16, 0w0)
    in Word8Array.update (a, 0, 0w1); a end

  fun incrCtrLE (ctr : Word8Array.array) =
    let
      fun go i =
        if i >= 16 then ()
        else
          let val v = Word8.toInt (Word8Array.sub (ctr, i)) + 1
          in
            if v < 256 then Word8Array.update (ctr, i, Word8.fromInt v)
            else (Word8Array.update (ctr, i, 0w0); go (i + 1))
          end
    in
      go 0
    end

  fun newAesDecryptor {password, strength, salt, pwdVerify} : cipher =
    let
      val sLen = saltLength strength
      val kLen = keyLength strength
      val () =
        if Word8Vector.length salt <> sLen orelse Word8Vector.length pwdVerify <> 2 then
          fail ("TRUNCATED", "invalid WinZip AES salt or password verifier length")
        else ()
      val dk = pbkdf2HmacSha1 {password = password, salt = salt, iterations = 1000, dkLen = 2 * kLen + 2}
      val encKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 0, SOME kLen))
      val macKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, kLen, SOME kLen))
      val expectedPv = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 2 * kLen, SOME 2))
    in
      if not (ConstantTime.equal (Byte.bytesToString expectedPv, Byte.bytesToString pwdVerify)) then
        fail ("BAD-PASSWORD", "incorrect WinZip AES password")
      else
        let val h0 = HmacSha1.init macKey
        in
          AesCipher {
            encrypting = false,
            key = Aes.expandKey encKey,
            ctr = initCtr (),
            ks = Word8Array.array (16, 0w0),
            ksPos = ref 16,
            hmacInit = h0,
            hmac = ref h0,
            preverifiedTag = ref NONE
          }
        end
    end

  fun newAesEncryptorWith {password : string, strength : ZipFormat.aes_strength, rng : Random.gen option} =
    let
      val sLen = saltLength strength
      val kLen = keyLength strength
      val (salt, rng') =
        case rng of
          NONE => (CryptoRandom.osBytes sLen, NONE)
        | SOME g0 =>
            let
              val saltArr = Word8Array.array (sLen, 0w0)
              fun drawSalt (i, g) =
                if i >= sLen then g
                else
                  let val (r, g') = Random.int (0, 255) g
                  in Word8Array.update (saltArr, i, Word8.fromInt r); drawSalt (i + 1, g') end
              val g1 = drawSalt (0, g0)
            in
              (Word8Array.vector saltArr, SOME g1)
            end
      val dk = pbkdf2HmacSha1 {password = password, salt = salt, iterations = 1000, dkLen = 2 * kLen + 2}
      val encKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 0, SOME kLen))
      val macKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, kLen, SOME kLen))
      val pwdVerify = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 2 * kLen, SOME 2))
      val h0 = HmacSha1.init macKey
    in
      {cipher = AesCipher {
         encrypting = true,
         key = Aes.expandKey encKey,
         ctr = initCtr (),
         ks = Word8Array.array (16, 0w0),
         ksPos = ref 16,
         hmacInit = h0,
         hmac = ref h0,
         preverifiedTag = ref NONE
       },
       salt = salt,
       pwdVerify = pwdVerify,
       rng = rng'}
    end

  fun newAesEncryptor {password, strength, rng} =
    let
      val {cipher, salt, pwdVerify, rng = rOpt} =
        newAesEncryptorWith {password = password, strength = strength, rng = SOME rng}
    in
      {cipher = cipher, salt = salt, pwdVerify = pwdVerify, rng = Option.valOf rOpt}
    end

  fun processChunk (c : cipher, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, baseOff, len) = Word8VectorSlice.base sl
    in
      if len = 0 then Word8Vector.fromList []
      else
        case c of
          TradCipher {encrypting, k0, k1, k2} =>
            let
              val out = Word8Array.array (len, 0w0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val inp = Word8Vector.sub (vec, baseOff + i)
                    val outB = Word8.xorb (inp, tradKeyByte (!k2))
                    val plain = if encrypting then inp else outB
                  in
                    tradUpdateKeys (k0, k1, k2, plain);
                    Word8Array.update (out, i, outB);
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Word8Array.vector out
            end
        | AesCipher {encrypting, key, ctr, ks, ksPos, hmac, preverifiedTag, ...} =>
            let
              (* On decrypt, authenticate incoming ciphertext BEFORE decrypting
                 (skipped only when `preverifyAesAuthTag` already authenticated the full stream) *)
              val () =
                if not encrypting andalso not (Option.isSome (!preverifiedTag)) then
                  hmac := HmacSha1.updateSlice (!hmac, sl)
                else ()
              val out = Word8Array.array (len, 0w0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val () =
                      if !ksPos >= 16 then
                        (Aes.encryptBlockInto (key, ctr, ks);
                         incrCtrLE ctr;
                         ksPos := 0)
                      else ()
                    val kp = !ksPos
                    val b = Word8.xorb (Word8Vector.sub (vec, baseOff + i), Word8Array.sub (ks, kp))
                  in
                    ksPos := kp + 1;
                    Word8Array.update (out, i, b);
                    loop (i + 1)
                  end
              val () = loop 0
              val outVec = Word8Array.vector out
              (* On encrypt, authenticate outgoing ciphertext *)
              val () = if encrypting then hmac := HmacSha1.updateSlice (!hmac, Word8VectorSlice.full outVec) else ()
            in
              outVec
            end
    end

  fun finishAuthTag (c : cipher) : Word8Vector.vector =
    case c of
      TradCipher _ => Word8Vector.fromList []
    | AesCipher {hmac, preverifiedTag, ...} =>
        (case !preverifiedTag of
           SOME tag10 => tag10
         | NONE =>
             let val full20 = HmacSha1.finish (!hmac)
             in Word8VectorSlice.vector (Word8VectorSlice.slice (full20, 0, SOME 10)) end)

  fun verifyAuthTag (c : cipher, expectedTag10 : Word8Vector.vector) : unit =
    case c of
      TradCipher _ => ()
    | AesCipher _ =>
        if Word8Vector.length expectedTag10 <> 10 then
          fail ("BAD-MAC", "truncated WinZip AES authentication tag")
        else
          let val actual = finishAuthTag c
          in
            if ConstantTime.equal (Byte.bytesToString actual, Byte.bytesToString expectedTag10) then ()
            else fail ("BAD-MAC", "WinZip AES HMAC-SHA1-80 authentication failed")
          end

  fun preverifyAesAuthTag {cipher, feedCiphertext, expectedTag10} : unit =
    case cipher of
      TradCipher _ => ()
    | AesCipher {encrypting, hmacInit, preverifiedTag, ...} =>
        if encrypting then
          fail ("CRYPTO-PARAM", "preverifyAesAuthTag is only valid on decryptors")
        else if Word8Vector.length expectedTag10 <> 10 then
          fail ("BAD-MAC", "truncated WinZip AES authentication tag")
        else
          let
            val h = ref hmacInit
            val () = feedCiphertext (fn sl => h := HmacSha1.updateSlice (!h, sl))
            val full20 = HmacSha1.finish (!h)
            val actual10 = Word8VectorSlice.vector (Word8VectorSlice.slice (full20, 0, SOME 10))
          in
            if ConstantTime.equal (Byte.bytesToString actual10, Byte.bytesToString expectedTag10) then
              preverifiedTag := SOME actual10
            else
              fail ("BAD-MAC", "WinZip AES HMAC-SHA1-80 authentication failed")
          end
end
