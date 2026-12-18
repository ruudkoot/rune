(* CryptoError: unified cryptographic error exception shared across lib/crypto.

   Implements: CRYPTO_ERROR *)
structure CryptoError :> CRYPTO_ERROR =
struct
  exception CryptoError of {code : string, message : string}
end
