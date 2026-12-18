(* RFC 5280 X.509 v1/v2/v3 certificate parser, inspector, and signature verifier
   preserving exact verbatim `TBSCertificate` wire bytes via `Asn1Doc.rawSlice`.

   Area: Cryptography and digests *)
signature X509 =
sig
  (* A parsed X.509 certificate retaining exact verbatim wire DER slices. *)
  type certificate = {
    version : int,
    serialNumber : IntInf.int,
    signatureAlgorithm : PkiAlg.sig_alg,
    issuer : PkiName.name,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    subject : PkiName.name,
    publicKey : PkiKey.public_key,
    extensions : X509Ext.extension list,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    tbsDer : Word8Vector.vector,
    rawSpkiDer : Word8Vector.vector
  }

  (* `parseDerWith (policy, limits) der` parses a DER X.509 certificate, preserving verbatim `tbsDer` and rejecting algorithm mismatches or duplicate extensions. *)
  val parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> certificate

  (* `parseDer der` parses a strict DER X.509 certificate under `PkiConfig.StrictDer` and `PkiConfig.defaultLimits`. *)
  val parseDer : Word8Vector.vector -> certificate

  (* `parsePemWith (policy, limits) pem` parses a single `"CERTIFICATE"` PEM block. *)
  val parsePemWith : PkiConfig.parse_policy * PkiConfig.limits -> string -> certificate

  (* `parsePem pem` parses a single `"CERTIFICATE"` PEM block under `WebPkiCompat`. *)
  val parsePem : string -> certificate

  (* `parsePemBundleWith (policy, limits) pem` parses all `"CERTIFICATE"` blocks from a multi-certificate PEM bundle (such as a TLS chain or system CA bundle). *)
  val parsePemBundleWith : PkiConfig.parse_policy * PkiConfig.limits -> string -> certificate list

  (* `parsePemBundle pem` parses all `"CERTIFICATE"` blocks from `pem` under `WebPkiCompat`. *)
  val parsePemBundle : string -> certificate list

  (* `encodePem cert` emits a canonical RFC 7468 `"CERTIFICATE"` PEM block from `#rawDer cert`. *)
  val encodePem : certificate -> string

  (* `fingerprintSha256 cert` returns the 32-byte SHA-256 fingerprint of `#rawDer cert`. *)
  val fingerprintSha256 : certificate -> Word8Vector.vector

  (* `fingerprintSha1 cert` returns the 20-byte SHA-1 fingerprint of `#rawDer cert`. *)
  val fingerprintSha1 : certificate -> Word8Vector.vector

  (* `spkiSha256 cert` returns the 32-byte SHA-256 fingerprint of `#rawSpkiDer cert` (for SPKI pinning). *)
  val spkiSha256 : certificate -> Word8Vector.vector

  (* `findExtension (cert, oid)` looks up the extension with `oid` in `cert`. *)
  val findExtension : certificate * Asn1Oid.oid -> X509Ext.extension option

  (* `basicConstraints cert` returns `SOME bc` if `BasicConstraints` is present. *)
  val basicConstraints : certificate -> X509Ext.basic_constraints option

  (* `keyUsage cert` returns `SOME ku` if `KeyUsage` is present. *)
  val keyUsage : certificate -> X509Ext.key_usage option

  (* `extKeyUsage cert` returns `SOME oids` if `ExtendedKeyUsage` is present. *)
  val extKeyUsage : certificate -> Asn1Oid.oid list option

  (* `subjectAltNames cert` returns all `SubjectAlternativeName` entries (empty list if absent). *)
  val subjectAltNames : certificate -> PkiName.general_name list

  (* `subjectKeyId cert` returns the `SubjectKeyIdentifier` bytes if present. *)
  val subjectKeyId : certificate -> Word8Vector.vector option

  (* `authorityKeyId cert` returns the `AuthorityKeyIdentifier` if present. *)
  val authorityKeyId : certificate -> X509Ext.authority_key_id option

  (* `nameConstraints cert` returns `NameConstraints` if present. *)
  val nameConstraints : certificate -> X509Ext.name_constraints option

  (* `ocspUrls cert` extracts all `id-ad-ocsp` HTTP(S) responder URIs from `AuthorityInfoAccess`. *)
  val ocspUrls : certificate -> string list

  (* `crlUrls cert` extracts all URI entries from `CRLDistributionPoints`. *)
  val crlUrls : certificate -> string list

  (* `isCa cert` is `true` iff `BasicConstraints` is present with `isCa = true`. *)
  val isCa : certificate -> bool

  (* `isSelfIssued cert` is `true` iff `PkiName.equal (#issuer cert, #subject cert)`. *)
  val isSelfIssued : certificate -> bool

  (* `verifySignature {cert, issuerKey}` verifies `#signatureBytes cert` over exact verbatim `#tbsDer cert` using `issuerKey`. *)
  val verifySignature : {cert : certificate, issuerKey : PkiKey.public_key} -> bool

  (* `isSelfSigned cert` is `true` iff `isSelfIssued cert` and `verifySignature {cert = cert, issuerKey = #publicKey cert}`. *)
  val isSelfSigned : certificate -> bool

  (* `isValidAt (cert, t)` is `true` iff `notBefore <= t <= notAfter`. *)
  val isValidAt : certificate * DateTime.instant -> bool

  (* `isRsaPssPublicKey cert` is `true` iff `cert`'s SPKI algorithm OID is `id-RSASSA-PSS` (`1.2.840.113549.1.1.10`) rather than `rsaEncryption`. *)
  val isRsaPssPublicKey : certificate -> bool

  (* `toPretty cert` formats a human-readable OpenSSL-style inspection summary via `lib/pretty`. *)
  val toPretty : certificate -> unit Pretty.doc
end
