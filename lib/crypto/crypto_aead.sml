(* CryptoAead: unified 5-suite TLS 1.3 AEAD facade over Aes and ChaCha20
   (docs/plans/lib/pki.md, M2).

   Implements: CRYPTO_AEAD *)
structure CryptoAead :> CRYPTO_AEAD =
struct
  datatype alg =
      Aes128Gcm
    | Aes256Gcm
    | ChaCha20Poly1305
    | Aes128Ccm
    | Aes128Ccm8

  fun keyLen Aes128Gcm = 16
    | keyLen Aes256Gcm = 32
    | keyLen ChaCha20Poly1305 = 32
    | keyLen Aes128Ccm = 16
    | keyLen Aes128Ccm8 = 16

  fun nonceLen _ = 12

  fun tagLen Aes128Ccm8 = 8
    | tagLen _ = 16

  datatype ctx =
      CtxGcm of alg * Aes.gcm_key
    | CtxChaCha of Word8Vector.vector
    | CtxCcm of alg * Aes.key * int

  fun prepare (alg, key) =
    if Word8Vector.length key <> keyLen alg then
      raise CryptoError.CryptoError {code = "AEAD-KEY-LEN", message = "invalid AEAD key length"}
    else
      case alg of
        Aes128Gcm => CtxGcm (alg, Aes.expandGcmKey (Aes.expandKey key))
      | Aes256Gcm => CtxGcm (alg, Aes.expandGcmKey (Aes.expandKey key))
      | ChaCha20Poly1305 => CtxChaCha key
      | Aes128Ccm => CtxCcm (alg, Aes.expandKey key, 16)
      | Aes128Ccm8 => CtxCcm (alg, Aes.expandKey key, 8)

  fun algOf (CtxGcm (a, _)) = a
    | algOf (CtxChaCha _) = ChaCha20Poly1305
    | algOf (CtxCcm (a, _, _)) = a

  fun sealCtx (c, {nonce, aad, plaintext}) =
    if Word8Vector.length nonce <> 12 then
      raise CryptoError.CryptoError {code = "AEAD-NONCE-LEN", message = "AEAD nonce must be 12 bytes"}
    else
      case c of
        CtxGcm (_, gk) => Aes.gcmEncryptWith {gcmKey = gk, iv = nonce, aad = aad, plaintext = plaintext}
      | CtxChaCha k => ChaCha20.aeadEncrypt {key = k, nonce12 = nonce, aad = aad, plaintext = plaintext}
      | CtxCcm (_, k, tl) => Aes.ccmEncrypt {key = k, nonce = nonce, aad = aad, plaintext = plaintext, tagLen = tl}

  fun openCtx (c, {nonce, aad, ciphertext, tag}) =
    if Word8Vector.length nonce <> 12 orelse Word8Vector.length tag <> tagLen (algOf c) then NONE
    else
      (case c of
         CtxGcm (_, gk) => SOME (Aes.gcmDecryptWith {gcmKey = gk, iv = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
       | CtxChaCha k => SOME (ChaCha20.aeadDecrypt {key = k, nonce12 = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
       | CtxCcm (_, k, _) => SOME (Aes.ccmDecrypt {key = k, nonce = nonce, aad = aad, ciphertext = ciphertext, tag = tag}))
      handle CryptoError.CryptoError _ => NONE

  fun seal {alg, key, nonce, aad, plaintext} =
    sealCtx (prepare (alg, key), {nonce = nonce, aad = aad, plaintext = plaintext})

  fun openBox {alg, key, nonce, aad, ciphertext, tag} =
    (openCtx (prepare (alg, key), {nonce = nonce, aad = aad, ciphertext = ciphertext, tag = tag}))
    handle CryptoError.CryptoError _ => NONE
end
