(* RFC 6962 Certificate Transparency (CT) Signed Certificate Timestamp (SCT)
   binary list parser, precertificate TBS reconstruction, and signature
   verification for X.509 embedded SCTs, TLS extension 18, and OCSP SCTs.

   Area: Cryptography and digests *)
signature PKI_CT =
sig
  (* A trusted CT log operator key descriptor (`logId = SHA-256(SPKI)`). *)
  type ct_log = {
    logId : Word8Vector.vector,
    publicKey : PkiKey.public_key
  }

  (* Parsed RFC 6962 section 3.2 `SignedCertificateTimestamp`. *)
  type sct = {
    version : int,
    logId : Word8Vector.vector,
    timestampMs : IntInf.int,
    extensions : Word8Vector.vector,
    hashAlgId : int,
    sigAlgId : int,
    sigBytes : Word8Vector.vector
  }

  (* Whether an SCT was delivered via X.509 embedded extension (precert) or TLS/OCSP (x509_entry). *)
  datatype sct_origin =
      EmbeddedPrecert of {issuer : X509.certificate}
    | TlsOrOcsp

  (* `makeLog publicKey` creates a `ct_log` computing `logId = PkiKey.spkiSha256 publicKey`. *)
  val makeLog : PkiKey.public_key -> ct_log

  (* `parseSctList raw` parses an RFC 6962 section 3.3 TLS-encoded `SignedCertificateTimestampList`. *)
  val parseSctList : Word8Vector.vector -> sct list

  (* `encodeSctList scts` encodes `scts` into an RFC 6962 `SignedCertificateTimestampList`. *)
  val encodeSctList : sct list -> Word8Vector.vector

  (* `extractEmbeddedScts cert` extracts and parses all SCTs from X.509 extension `1.3.6.1.4.1.11129.2.4.2`. *)
  val extractEmbeddedScts : X509.certificate -> sct list

  (* `reconstructPrecertTbs cert` rebuilds `TBSCertificate` DER with the embedded CT SCT extension excised per RFC 6962 section 3.2. *)
  val reconstructPrecertTbs : X509.certificate -> Word8Vector.vector

  (* `verifySct {sct, cert, origin, logs}` verifies `sct` cryptographically against matching `logId` in `logs`. *)
  val verifySct : {sct : sct, cert : X509.certificate, origin : sct_origin, logs : ct_log list} -> bool

  (* `countValidScts {cert, issuerOpt, tlsSctList, logs}` counts verified distinct-log SCTs across both embedded X.509 and TLS extension 18 sources. *)
  val countValidScts : {
    cert : X509.certificate,
    issuerOpt : X509.certificate option,
    tlsSctList : Word8Vector.vector option,
    logs : ct_log list
  } -> int

  (* `issueSct rng {logKey, cert, origin, timestampMs}` signs a valid RFC 6962 v1 SCT (for testing & CT log tooling). *)
  val issueSct : CryptoRandom.source -> {
    logKey : PkiKey.private_key,
    cert : X509.certificate,
    origin : sct_origin,
    timestampMs : IntInf.int
  } -> sct
end
