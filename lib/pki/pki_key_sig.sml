(* PKI asymmetric key codecs (SPKI, PKCS#8 v1/v2, PKCS#1, SEC 1, RFC 8410,
   PBES2 encrypted PKCS#8, legacy OpenSSL encrypted PEM), JWK export, and
   unified signing/verification including TLS 1.3 `SignatureScheme` dispatch.

   Area: Cryptography and digests *)
signature PKI_KEY =
sig
  (* Public key decoded from `SubjectPublicKeyInfo` or generated from a private key. *)
  datatype public_key =
      PubRsa of Rsa.public_key
    | PubEc of {curve : Ec.curve, point : Ec.point}
    | PubEd25519 of Word8Vector.vector
    | PubEd448 of Word8Vector.vector
    | PubX25519 of Word8Vector.vector
    | PubX448 of Word8Vector.vector

  (* Private key decoded from PKCS#8 / PKCS#1 / SEC 1 or freshly generated. *)
  datatype private_key =
      PrivRsa of Rsa.private_key
    | PrivEc of {curve : Ec.curve, d : IntInf.int, pub : Ec.point}
    | PrivEd25519 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivEd448 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivX25519 of {priv : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivX448 of {priv : Word8Vector.vector, pub : Word8Vector.vector}

  (* `publicOf priv` projects the corresponding `public_key`. *)
  val publicOf : private_key -> public_key

  (* `keyBits pub` returns the nominal bit strength (`n` bit length for RSA, curve bits for EC/Ed/X). *)
  val keyBits : public_key -> int

  (* `equalPublic (a, b)` tests exact structural equality of two public keys. *)
  val equalPublic : public_key * public_key -> bool

  (* ---- SPKI & Public Key Codecs ---- *)

  (* `parseSpkiTlv limits tlv` decodes a DER `SubjectPublicKeyInfo` TLV enforcing `maxRsaBits`. *)
  val parseSpkiTlv : PkiConfig.limits -> Asn1.tlv -> public_key

  (* `parseSpkiDer limits der` decodes a DER `SubjectPublicKeyInfo`. *)
  val parseSpkiDer : PkiConfig.limits -> Word8Vector.vector -> public_key

  (* `encodeSpkiTlv pub` encodes `pub` as a canonical DER `SubjectPublicKeyInfo` TLV. *)
  val encodeSpkiTlv : public_key -> Asn1.tlv

  (* `encodeSpkiDer pub` encodes `pub` as canonical DER `SubjectPublicKeyInfo` bytes. *)
  val encodeSpkiDer : public_key -> Word8Vector.vector

  (* `parsePublicPem limits pem` decodes a `"PUBLIC KEY"` or `"RSA PUBLIC KEY"` PEM block. *)
  val parsePublicPem : PkiConfig.limits -> string -> public_key

  (* `encodePublicPem pub` emits a canonical RFC 7468 `"PUBLIC KEY"` PEM block. *)
  val encodePublicPem : public_key -> string

  (* `spkiSha256 pub` computes the SHA-256 fingerprint of `encodeSpkiDer pub` (used for HPKP / SPKI pinning).

     Example: `let val kp = Ec.ed25519GenerateKey (CryptoRandom.drbgFromSeed (Byte.stringToBytes "spki")) in Word8Vector.length (PkiKey.spkiSha256 (PkiKey.PubEd25519 (#publicKey kp))) = 32 end` *)
  val spkiSha256 : public_key -> Word8Vector.vector

  (* `subjectKeyIdSha1 pub` computes RFC 5280 section 4.2.1.2 method 1 SKID (SHA-1 of the `subjectPublicKey` bit string bytes). *)
  val subjectKeyIdSha1 : public_key -> Word8Vector.vector

  (* `toJwkParams pub` exports RFC 7517 / RFC 8037 base64url JWK fields (`kty`, `crv`/`n`/`e`/`x`/`y`) for ACME and HTTP Signatures. *)
  val toJwkParams : public_key -> (string * string) list

  (* ---- Private Key Codecs (PKCS#8, PKCS#1, SEC 1, PBES2, Encrypted PEM) ---- *)

  (* `parsePrivateDer limits der` decodes unencrypted PKCS#8, PKCS#1 RSA, or SEC 1 EC private key DER. *)
  val parsePrivateDer : PkiConfig.limits -> Word8Vector.vector -> private_key

  (* `parseEncryptedPrivateDer {password, der, limits}` decrypts an RFC 5958 / RFC 8018 PBES2 `EncryptedPrivateKeyInfo`. *)
  val parseEncryptedPrivateDer : {password : string, der : Word8Vector.vector, limits : PkiConfig.limits} -> private_key

  (* `parsePrivatePem spec` parses PEM private keys (PKCS#8, PBES2 encrypted PKCS#8, PKCS#1, SEC 1, and legacy OpenSSL `Proc-Type: 4,ENCRYPTED`). *)
  val parsePrivatePem : {password : string option, pem : string, limits : PkiConfig.limits} -> private_key

  (* `encodePkcs8Der priv` encodes `priv` as canonical unencrypted RFC 5958 PKCS#8 `PrivateKeyInfo` DER. *)
  val encodePkcs8Der : private_key -> Word8Vector.vector

  (* `encodeEncryptedPkcs8Der rng {password, iterations, priv}` encrypts `priv` as RFC 8018 PBES2 (PBKDF2-HMAC-SHA256 + AES-256-CBC) `EncryptedPrivateKeyInfo` DER. *)
  val encodeEncryptedPkcs8Der : CryptoRandom.source -> {password : string, iterations : int, priv : private_key} -> Word8Vector.vector

  (* `encodePrivatePem priv` emits a canonical RFC 7468 `"PRIVATE KEY"` PEM block. *)
  val encodePrivatePem : private_key -> string

  (* `encodeEncryptedPrivatePem rng {password, iterations, priv}` emits a PBES2 `"ENCRYPTED PRIVATE KEY"` PEM block. *)
  val encodeEncryptedPrivatePem : CryptoRandom.source -> {password : string, iterations : int, priv : private_key} -> string

  (* ---- Unified Signing & Verification (X.509/PKIX, Raw, and TLS 1.3 SignatureScheme) ---- *)

  (* `sign rng {key, alg, data}` signs `data` using X.509/TLS wire format (DER `Ecdsa-Sig-Value` for ECDSA). *)
  val sign : CryptoRandom.source -> {key : private_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector} -> Word8Vector.vector

  (* `verify {key, alg, data, sigBytes}` verifies an X.509/TLS signature (strict canonical DER for ECDSA). *)
  val verify : {key : public_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool

  (* `signRaw rng {key, alg, data}` signs `data` using fixed-width `r || s` for ECDSA (XMLDSig / JWS). *)
  val signRaw : CryptoRandom.source -> {key : private_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector} -> Word8Vector.vector

  (* `verifyRaw {key, alg, data, sigBytes}` verifies a raw signature (`r || s` for ECDSA). *)
  val verifyRaw : {key : public_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool

  (* `signTlsScheme rng {key, scheme, data}` signs `data` under RFC 8446 TLS 1.3 `SignatureScheme`, checking key-curve compatibility. *)
  val signTlsScheme : CryptoRandom.source -> {key : private_key, scheme : PkiAlg.tls_sig_scheme, data : Word8Vector.vector} -> Word8Vector.vector

  (* `verifyTlsScheme {key, scheme, data, sigBytes}` verifies a TLS 1.3 `CertificateVerify` signature, enforcing strict key-curve binding. *)
  val verifyTlsScheme : {key : public_key, scheme : PkiAlg.tls_sig_scheme, data : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool
end
