(* Unified cryptographic error exception shared across all `lib/crypto` modules.

   Area: Cryptography and digests *)
signature CRYPTO_ERROR =
sig
  (* Raised on invalid cryptographic parameters, key/nonce/tag lengths, padding errors, or authentication failures.

     Example: `(raise CryptoError.CryptoError {code = "TEST", message = "err"}) handle CryptoError.CryptoError {code, ...} => code = "TEST"` *)
  exception CryptoError of {code : string, message : string}
end
