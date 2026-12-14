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

  fun seal {alg, key, nonce, aad, plaintext} =
    case alg of
      Aes128Gcm => Aes.gcmEncrypt {key = Aes.expandKey key, iv = nonce, aad = aad, plaintext = plaintext}
    | Aes256Gcm => Aes.gcmEncrypt {key = Aes.expandKey key, iv = nonce, aad = aad, plaintext = plaintext}
    | ChaCha20Poly1305 => ChaCha20.aeadEncrypt {key = key, nonce12 = nonce, aad = aad, plaintext = plaintext}
    | Aes128Ccm => Aes.ccmEncrypt {key = Aes.expandKey key, nonce = nonce, aad = aad, plaintext = plaintext, tagLen = 16}
    | Aes128Ccm8 => Aes.ccmEncrypt {key = Aes.expandKey key, nonce = nonce, aad = aad, plaintext = plaintext, tagLen = 8}

  fun openBox {alg, key, nonce, aad, ciphertext, tag} =
    (case alg of
       Aes128Gcm => SOME (Aes.gcmDecrypt {key = Aes.expandKey key, iv = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
     | Aes256Gcm => SOME (Aes.gcmDecrypt {key = Aes.expandKey key, iv = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
     | ChaCha20Poly1305 => SOME (ChaCha20.aeadDecrypt {key = key, nonce12 = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
     | Aes128Ccm =>
         if Word8Vector.length tag <> 16 then NONE
         else SOME (Aes.ccmDecrypt {key = Aes.expandKey key, nonce = nonce, aad = aad, ciphertext = ciphertext, tag = tag})
     | Aes128Ccm8 =>
         if Word8Vector.length tag <> 8 then NONE
         else SOME (Aes.ccmDecrypt {key = Aes.expandKey key, nonce = nonce, aad = aad, ciphertext = ciphertext, tag = tag}))
    handle Aes.AesError _ => NONE
         | ChaCha20.ChaChaError _ => NONE
end
