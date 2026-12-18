(* RFC 7292 PKCS#12 (`.p12` / `.pfx`) Personal Information Exchange keystore
   reader and writer supporting both modern OpenSSL 3 PBES2 + AES-256-CBC +
   HMAC-SHA256 and legacy 3DES-CBC / RC2-40-CBC + HMAC-SHA1.

   Area: Cryptography and digests *)
signature PKI_PKCS12 =
sig
  (* Decoded contents of a PKCS#12 keystore bundle. *)
  type bundle = {
    privateKey : PkiKey.private_key option,
    leafCert : X509.certificate option,
    caCerts : X509.certificate list,
    friendlyName : string option
  }

  (* `parse {password, der, limits}` verifies the PKCS#12 MAC (if present) and decrypts all private keys and certificates from `der`.

     Raises: `PkiConfig.PkiError` (`WrongPassword`, `MalformedDer`, `SecurityLimitExceeded`, or `UnsupportedAlgorithm`). *)
  val parse : {password : string, der : Word8Vector.vector, limits : PkiConfig.limits} -> bundle

  (* `encode rng spec` builds a password-protected RFC 7292 `.p12` archive (`modernPbes2 = true` for OpenSSL 3 AES-256-CBC; `false` for legacy 3DES/RC2). *)
  val encode : CryptoRandom.source -> {
    password : string,
    privateKey : PkiKey.private_key option,
    leafCert : X509.certificate option,
    caCerts : X509.certificate list,
    friendlyName : string option,
    modernPbes2 : bool
  } -> Word8Vector.vector
end
