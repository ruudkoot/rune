(* RFC 5280 section 5 X.509 v2 Certificate Revocation Lists (CRLs), delta CRL
   merging, reason codes, signature verification, and CRL issuance.

   Area: Cryptography and digests *)
signature X509_CRL =
sig
  (* RFC 5280 section 5.3.1 CRL revocation reason codes. *)
  datatype crl_reason =
      Unspecified
    | KeyCompromise
    | CaCompromise
    | AffiliationChanged
    | Superseded
    | CessationOfOperation
    | CertificateHold
    | RemoveFromCrl
    | PrivilegeWithdrawn
    | AaCompromise

  (* One revoked certificate entry in a CRL. *)
  type revoked_entry = {
    serialNumber : IntInf.int,
    revocationDate : DateTime.instant,
    reason : crl_reason option,
    invalidityDate : DateTime.instant option
  }

  (* Parsed X.509 CRL retaining exact verbatim `tbsDer`. *)
  type crl = {
    version : int,
    signatureAlgorithm : PkiAlg.sig_alg,
    issuer : PkiName.name,
    thisUpdate : DateTime.instant,
    nextUpdate : DateTime.instant option,
    revoked : revoked_entry list,
    crlNumber : IntInf.int option,
    deltaCrlIndicator : IntInf.int option,
    authorityKeyId : X509Ext.authority_key_id option,
    extensions : X509Ext.extension list,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    tbsDer : Word8Vector.vector
  }

  (* Revocation lookup result for a certificate against a CRL. *)
  datatype check_result =
      NotRevoked
    | Revoked of revoked_entry

  (* `parseDerWith (policy, limits) der` parses a DER X.509 CRL enforcing `maxCrlBytes` and `maxCrlEntries`. *)
  val parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> crl

  (* `parseDer der` parses a DER X.509 CRL under `WebPkiCompat` and `defaultLimits`. *)
  val parseDer : Word8Vector.vector -> crl

  (* `parsePem pem` parses an `"X509 CRL"` PEM block. *)
  val parsePem : string -> crl

  (* `encodePem c` emits a canonical RFC 7468 `"X509 CRL"` PEM block. *)
  val encodePem : crl -> string

  (* `verifySignature {crl, issuerKey}` verifies the CRL signature over verbatim `#tbsDer crl`. *)
  val verifySignature : {crl : crl, issuerKey : PkiKey.public_key} -> bool

  (* `isFreshAt (c, t)` checks `thisUpdate <= t` and (when `nextUpdate` is present) `t <= nextUpdate`. *)
  val isFreshAt : crl * DateTime.instant -> bool

  (* `mergeDelta {base, delta}` merges a delta CRL onto `base` (handling `RemoveFromCrl` entries per RFC 5280 section 5.2.4). *)
  val mergeDelta : {base : crl, delta : crl} -> crl

  (* `checkCert (c, serial)` looks up `serial` in `c`. *)
  val checkCert : crl * IntInf.int -> check_result

  (* `issue rng spec` creates and signs a canonical DER X.509 v2 CRL. *)
  val issue : CryptoRandom.source -> {
    issuer : PkiName.name,
    issuerKey : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    thisUpdate : DateTime.instant,
    nextUpdate : DateTime.instant option,
    crlNumber : IntInf.int option,
    revoked : revoked_entry list
  } -> crl
end
