(* libraries: binary digest *)
(* Deterministic -O2 --count benchmark for lib/crypto:
   64 KiB AES-256-GCM, 64 KiB ChaCha20-Poly1305, X25519, Ed25519, and P-256 ECDSA
   (docs/plans/lib/pki.md, M14). *)
structure CryptoBench =
struct
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "crypto-bench")
      val k32 = CryptoRandom.bytes rng 32
      val n12 = CryptoRandom.bytes rng 12
      val aad = Byte.stringToBytes "tls-record-hdr"
      val buf64k = Word8Vector.tabulate (65536, fn i => Word8.fromInt (i mod 251))

      val gRes = CryptoAead.seal {alg = CryptoAead.Aes256Gcm, key = k32, nonce = n12, aad = aad, plaintext = buf64k}
      val gOk = isSome (CryptoAead.openBox {alg = CryptoAead.Aes256Gcm, key = k32, nonce = n12, aad = aad, ciphertext = #ciphertext gRes, tag = #tag gRes})

      val cRes = CryptoAead.seal {alg = CryptoAead.ChaCha20Poly1305, key = k32, nonce = n12, aad = aad, plaintext = buf64k}
      val cOk = isSome (CryptoAead.openBox {alg = CryptoAead.ChaCha20Poly1305, key = k32, nonce = n12, aad = aad, ciphertext = #ciphertext cRes, tag = #tag cRes})

      val xA = Ec.x25519GenerateKey rng
      val xB = Ec.x25519GenerateKey rng
      val xOk = Ec.x25519 {scalar32 = #privateKey xA, peerPub32 = #publicKey xB} = Ec.x25519 {scalar32 = #privateKey xB, peerPub32 = #publicKey xA}

      val ed = Ec.ed25519GenerateKey rng
      val edSig = Ec.ed25519Sign {seed32 = #seed ed, message = aad}
      val edOk = Ec.ed25519Verify {publicKey32 = #publicKey ed, message = aad, signature64 = edSig}

      val ec = Ec.generateKey rng Ec.P256
      val ecSig = Ec.ecdsaSign {curve = Ec.P256, hash = CryptoHash.Sha256, privateScalar = #d ec, message = aad}
      val ecOk = Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = #pub ec, message = aad, sigVal = ecSig}
    in
      if gOk andalso cOk andalso xOk andalso edOk andalso ecOk then
        print "PASS crypto/bench: 64KiB AES-256-GCM + 64KiB ChaCha20-Poly1305 + X25519 + Ed25519 + P-256 ECDSA\n"
      else raise Fail "crypto/bench invariant failed"
    end
end
val () = CryptoBench.main ()
