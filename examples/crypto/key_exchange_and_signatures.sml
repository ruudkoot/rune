(* Example: TLS 1.3 key exchange (X25519 + HKDF-Expand-Label) and digital
   signatures (Ed25519 + ECDSA P-256) using lib/crypto. *)
structure KeyExchangeAndSignatures =
struct
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "kx-sig-example")
      val alice = Ec.x25519GenerateKey rng
      val bob = Ec.x25519GenerateKey rng
      val ssA = Option.valOf (Ec.x25519 {scalar32 = #privateKey alice, peerPub32 = #publicKey bob})
      val ssB = Option.valOf (Ec.x25519 {scalar32 = #privateKey bob, peerPub32 = #publicKey alice})
      val prk = HkdfSha256.extract {salt = Word8Vector.fromList [], ikm = ssA}
      val trafficKey = Kdf.tls13ExpandLabel {
        hash = Kdf.KdfSha256, secret = prk, label = "key",
        context = Word8Vector.fromList [], length = 16
      }
      val ed = Ec.ed25519GenerateKey rng
      val sigBytes = Ec.ed25519Sign {seed32 = #seed ed, message = trafficKey}
      val ok = Ec.ed25519Verify {publicKey32 = #publicKey ed, message = trafficKey, signature64 = sigBytes}
    in
      print ("x25519_match=" ^ Bool.toString (ssA = ssB) ^ " ed25519_ok=" ^ Bool.toString ok ^ "\n")
    end
end
val () = KeyExchangeAndSignatures.main ()
