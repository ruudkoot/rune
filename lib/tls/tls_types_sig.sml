(* TLS protocol versions, cipher suites, named key-exchange groups, signature
   schemes, and established connection metadata for TLS 1.3 and TLS 1.2.

   Area: Networking and protocols

   See also: `TLS_ERROR`, `TLS_CONFIG`, `TLS_ENGINE`, `TLS` *)
signature TLS_TYPES =
sig
  (* Negotiated TLS protocol version (`TLS 1.2` or `TLS 1.3`). *)
  datatype version = Tls12 | Tls13

  (* Supported TLS 1.3 (RFC 8446) and TLS 1.2 PFS+AEAD (RFC 5289/7905/9113) cipher suites. *)
  datatype cipher_suite =
      Tls13Aes128GcmSha256
    | Tls13Aes256GcmSha384
    | Tls13ChaCha20Poly1305Sha256
    | Tls13Aes128CcmSha256
    | Tls13Aes128Ccm8Sha256
    | Tls12EcdheEcdsaAes128GcmSha256
    | Tls12EcdheRsaAes128GcmSha256
    | Tls12EcdheEcdsaAes256GcmSha384
    | Tls12EcdheRsaAes256GcmSha384
    | Tls12EcdheEcdsaChaCha20Poly1305Sha256
    | Tls12EcdheRsaChaCha20Poly1305Sha256

  (* Supported RFC 8446 / RFC 7919 key-exchange `NamedGroup` values. *)
  datatype named_group =
      X25519
    | Secp256r1
    | Secp384r1
    | Secp521r1
    | X448
    | Ffdhe2048
    | Ffdhe3072
    | Ffdhe4096

  (* TLS 1.3 and TLS 1.2 `SignatureScheme` (reusing `PkiAlg.tls_sig_scheme`). *)
  type sig_scheme = PkiAlg.tls_sig_scheme

  (* TLS 1.2 server authentication key type bound to a cipher suite. *)
  datatype auth_type = AuthAny | AuthEcdsa | AuthRsa

  (* Negotiated parameters and verified peer identity for an established TLS session. *)
  type connection_info = {
    version : version,
    cipherSuite : cipher_suite,
    namedGroup : named_group option,
    alpnProtocol : string option,
    serverName : string option,
    peerCertificates : X509.certificate list,
    verifiedChain : X509.certificate list,
    ocspResponse : Word8Vector.vector option,
    ocspStatus : X509Ocsp.cert_status option,
    sctList : Word8Vector.vector option,
    validScts : int,
    resumed : bool,
    earlyDataAccepted : bool,
    extendedMasterSecret : bool,
    keyUpdates : int
  }

  (* Default ordered TLS 1.3 cipher suites (`AES_128_GCM_SHA256`, `AES_256_GCM_SHA384`, `CHACHA20_POLY1305_SHA256`). *)
  val defaultTls13Suites : cipher_suite list

  (* Default ordered TLS 1.2 PFS+AEAD cipher suites (all 6 HTTP/2-safe ECDHE-AEAD suites). *)
  val defaultTls12Suites : cipher_suite list

  (* Default combined ordered cipher suites (`defaultTls13Suites @ defaultTls12Suites`). *)
  val defaultSuites : cipher_suite list

  (* Default ordered key-exchange groups (`X25519`, `Secp256r1`, `Secp384r1`, `Secp521r1`, `X448`). *)
  val defaultGroups : named_group list

  (* Default ordered signature schemes (modern EdDSA, ECDSA, RSA-PSS, plus RSA-PKCS1v15 for TLS 1.2 / certs). *)
  val defaultSigSchemes : sig_scheme list

  (* `versionCode v` returns the 16-bit wire version (`0x0303` for TLS 1.2, `0x0304` for TLS 1.3).

     Example: `TlsTypes.versionCode TlsTypes.Tls13 = 0wx0304` *)
  val versionCode : version -> Word16.word

  (* `versionFromCode w` decodes a 16-bit wire version code. *)
  val versionFromCode : Word16.word -> version option

  (* `versionToString v` returns `"TLS 1.2"` or `"TLS 1.3"`. *)
  val versionToString : version -> string

  (* `versionOrder (a, b)` orders `Tls12 < Tls13`. *)
  val versionOrder : version * version -> order

  (* `suiteCode s` returns the 16-bit IANA cipher suite code (e.g. `0x1301`).

     Example: `TlsTypes.suiteCode TlsTypes.Tls13Aes128GcmSha256 = 0wx1301` *)
  val suiteCode : cipher_suite -> Word16.word

  (* `suiteFromCode w` decodes a 16-bit IANA cipher suite code if supported. *)
  val suiteFromCode : Word16.word -> cipher_suite option

  (* `suiteVersion s` returns `Tls13` for TLS 1.3 suites and `Tls12` for TLS 1.2 suites. *)
  val suiteVersion : cipher_suite -> version

  (* `suiteHash s` returns the transcript/PRF/HKDF digest algorithm for `s` (`CryptoHash.Sha256` or `CryptoHash.Sha384`). *)
  val suiteHash : cipher_suite -> CryptoHash.alg

  (* `suiteHashLen s` returns the digest length in bytes (`32` or `48`). *)
  val suiteHashLen : cipher_suite -> int

  (* `suiteAead s` returns the `CryptoAead.alg` used by `s`. *)
  val suiteAead : cipher_suite -> CryptoAead.alg

  (* `suiteAuth s` returns `AuthAny` for TLS 1.3 suites, or `AuthEcdsa`/`AuthRsa` for TLS 1.2 suites. *)
  val suiteAuth : cipher_suite -> auth_type

  (* `suiteToString s` returns the standard IANA cipher suite name (e.g. `"TLS_AES_128_GCM_SHA256"`). *)
  val suiteToString : cipher_suite -> string

  (* `groupCode g` returns the 16-bit IANA `NamedGroup` wire code (e.g. `0x001D` for `X25519`).

     Example: `TlsTypes.groupCode TlsTypes.X25519 = 0wx001D` *)
  val groupCode : named_group -> Word16.word

  (* `groupFromCode w` decodes a 16-bit `NamedGroup` wire code if supported. *)
  val groupFromCode : Word16.word -> named_group option

  (* `groupToString g` returns the standard IANA name for `g` (e.g. `"x25519"`). *)
  val groupToString : named_group -> string

  (* `isFfdheGroup g` is `true` iff `g` is an RFC 7919 finite-field Diffie-Hellman group. *)
  val isFfdheGroup : named_group -> bool

  (* `connectionInfoToPretty info` renders a human-readable `lib/pretty` summary of `info`. *)
  val connectionInfoToPretty : connection_info -> unit Pretty.doc
end
