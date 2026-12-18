(* PKIX `AlgorithmIdentifier` codecs for digest, signature, and PBE algorithms,
   plus exact 1-to-1 RFC 8446 TLS 1.3 `SignatureScheme` mappings.

   Area: Cryptography and digests *)
signature PKI_ALG =
sig
  (* Cryptographic digest algorithms used across X.509, OCSP, CMS, and TLS. *)
  datatype hash_alg =
      Md5
    | Sha1
    | Sha224
    | Sha256
    | Sha384
    | Sha512
    | Sha3_256
    | Sha3_384
    | Sha3_512

  (* Signature algorithms encoded in X.509 / CRL / CSR / OCSP / CMS `AlgorithmIdentifier`. *)
  datatype sig_alg =
      RsaPkcs1 of hash_alg
    | RsaPss of {hash : hash_alg, mgfHash : hash_alg, saltLen : int}
    | Ecdsa of hash_alg
    | Ed25519
    | Ed448

  (* All 14 RFC 8446 section 4.2.3 TLS 1.3 `SignatureScheme` values. *)
  datatype tls_sig_scheme =
      TlsRsaPkcs1Sha256
    | TlsRsaPkcs1Sha384
    | TlsRsaPkcs1Sha512
    | TlsEcdsaSecp256r1Sha256
    | TlsEcdsaSecp384r1Sha384
    | TlsEcdsaSecp521r1Sha512
    | TlsRsaPssRsaeSha256
    | TlsRsaPssRsaeSha384
    | TlsRsaPssRsaeSha512
    | TlsEd25519
    | TlsEd448
    | TlsRsaPssPssSha256
    | TlsRsaPssPssSha384
    | TlsRsaPssPssSha512

  (* `hashBytes (alg, data)` computes the cryptographic digest of `data` under `alg`. *)
  val hashBytes : hash_alg * Word8Vector.vector -> Word8Vector.vector

  (* `hashSize alg` returns the digest output width in bytes.

     Example: `PkiAlg.hashSize PkiAlg.Sha256 = 32` *)
  val hashSize : hash_alg -> int

  (* `hashOid alg` returns the standard OID for `alg`. *)
  val hashOid : hash_alg -> Asn1Oid.oid

  (* `hashFromOid oid` decodes a digest OID. *)
  val hashFromOid : Asn1Oid.oid -> hash_alg option

  (* `encodeHashAlgId alg` encodes a DER `AlgorithmIdentifier` for digest `alg`. *)
  val encodeHashAlgId : hash_alg -> Asn1.tlv

  (* `parseHashAlgId tlv` parses a digest `AlgorithmIdentifier`. *)
  val parseHashAlgId : Asn1.tlv -> hash_alg

  (* `parseSigAlgId policy tlv` parses a signature `AlgorithmIdentifier` (`RSA-PKCS1v15`, `RSASSA-PSS`, `ECDSA`, `Ed25519`, `Ed448`). *)
  val parseSigAlgId : PkiConfig.parse_policy -> Asn1.tlv -> sig_alg

  (* `encodeSigAlgId alg` encodes a canonical DER signature `AlgorithmIdentifier`. *)
  val encodeSigAlgId : sig_alg -> Asn1.tlv

  (* `isWeakSigAlg alg` is `true` for MD5- and SHA-1-based signature algorithms.

     Example: `PkiAlg.isWeakSigAlg (PkiAlg.RsaPkcs1 PkiAlg.Sha1) andalso not (PkiAlg.isWeakSigAlg PkiAlg.Ed25519)` *)
  val isWeakSigAlg : sig_alg -> bool

  (* `sigAlgToString alg` returns a human-readable algorithm label. *)
  val sigAlgToString : sig_alg -> string

  (* `tlsSchemeCode s` returns the 16-bit IANA TLS 1.3 `SignatureScheme` wire code (e.g. `0x0807` for `Ed25519`).

     Example: `PkiAlg.tlsSchemeCode PkiAlg.TlsEd25519 = 0wx0807` *)
  val tlsSchemeCode : tls_sig_scheme -> Word16.word

  (* `tlsSchemeFromCode w` decodes a 16-bit TLS 1.3 `SignatureScheme` wire code. *)
  val tlsSchemeFromCode : Word16.word -> tls_sig_scheme option

  (* `tlsSchemeToSigAlg s` converts a TLS 1.3 `SignatureScheme` to its underlying `sig_alg`. *)
  val tlsSchemeToSigAlg : tls_sig_scheme -> sig_alg
end
