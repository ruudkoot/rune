(* Example: Password-protected AEAD vault using Argon2id + AES-256-GCM and
   ChaCha20-Poly1305 (lib/crypto). *)
structure AeadAndKdfVault =
struct
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "vault-example")
      val salt = CryptoRandom.bytes rng 16
      val nonce = CryptoRandom.bytes rng 12
      val key = Kdf.argon2id Kdf.defaultLimits {
        password = Byte.stringToBytes "correct horse battery staple",
        salt = salt, iterations = 2, memoryKiB = 32, lanes = 1, dkLen = 32
      }
      val aad = Byte.stringToBytes "vault-header-v1"
      val secret = Byte.stringToBytes "Rune pure-SML cryptographic vault payload"
      val {ciphertext, tag} = CryptoAead.seal {
        alg = CryptoAead.ChaCha20Poly1305, key = key, nonce = nonce, aad = aad, plaintext = secret
      }
      val opened = CryptoAead.openBox {
        alg = CryptoAead.ChaCha20Poly1305, key = key, nonce = nonce, aad = aad, ciphertext = ciphertext, tag = tag
      }
    in
      print ("vault_roundtrip=" ^ Bool.toString (opened = SOME secret) ^ "\n")
    end
end
val () = AeadAndKdfVault.main ()
