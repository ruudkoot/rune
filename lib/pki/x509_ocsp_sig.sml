(* RFC 6960 / RFC 5019 Online Certificate Status Protocol (OCSP) request
   builder, response parser, responder verification, and TLS OCSP Stapling
   validator (transport-agnostic; zero socket/HTTP dependency).

   Area: Cryptography and digests *)
signature X509_OCSP =
sig
  (* Top-level RFC 6960 section 4.2.1 `OCSPResponseStatus`. *)
  datatype response_status =
      Successful
    | MalformedRequest
    | InternalError
    | TryLater
    | SigRequired
    | Unauthorized

  (* Per-certificate OCSP revocation status. *)
  datatype cert_status =
      Good
    | Revoked of {revocationTime : DateTime.instant, reason : X509Crl.crl_reason option}
    | Unknown

  (* RFC 6960 `CertID`. *)
  type cert_id = {
    hashAlgorithm : PkiAlg.hash_alg,
    issuerNameHash : Word8Vector.vector,
    issuerKeyHash : Word8Vector.vector,
    serialNumber : IntInf.int
  }

  (* One `SingleResponse` inside `BasicOCSPResponse`. *)
  type single_response = {
    certId : cert_id,
    status : cert_status,
    thisUpdate : DateTime.instant,
    nextUpdate : DateTime.instant option
  }

  (* Parsed `BasicOCSPResponse` retaining verbatim `tbsResponseDataDer`. *)
  type basic_response = {
    producedAt : DateTime.instant,
    responses : single_response list,
    nonce : Word8Vector.vector option,
    certs : X509.certificate list,
    signatureAlgorithm : PkiAlg.sig_alg,
    signatureBytes : Word8Vector.vector,
    tbsResponseDataDer : Word8Vector.vector
  }

  (* Parsed outer `OCSPResponse`. *)
  type response = {
    status : response_status,
    basic : basic_response option
  }

  (* `makeCertId {hash, issuer, subject}` builds the RFC 6960 `CertID` for `subject` under `issuer`. *)
  val makeCertId : {hash : PkiAlg.hash_alg, issuer : X509.certificate, subject : X509.certificate} -> cert_id

  (* `buildRequest {certIds, nonce}` encodes a DER RFC 6960 `OCSPRequest` (with optional `id-pkix-ocsp-nonce`). *)
  val buildRequest : {certIds : cert_id list, nonce : Word8Vector.vector option} -> Word8Vector.vector

  (* `parseResponse der` decodes a DER `OCSPResponse` (and embedded `BasicOCSPResponse` if `Successful`). *)
  val parseResponse : Word8Vector.vector -> response

  (* `verifyStapled spec` verifies a TLS stapled OCSP response (signature, delegated responder EKU, CertID, nonce, and freshness), returning `SOME status` or `NONE`. *)
  val verifyStapled : {
    responseDer : Word8Vector.vector,
    subject : X509.certificate,
    issuer : X509.certificate,
    verifyTime : DateTime.instant,
    expectedNonce : Word8Vector.vector option
  } -> cert_status option

  (* `issueBasicResponse rng spec` constructs and signs a DER RFC 6960 `OCSPResponse` (for OCSP responders and integration testing). *)
  val issueBasicResponse : CryptoRandom.source -> {
    responderCert : X509.certificate,
    responderKey : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    producedAt : DateTime.instant,
    responses : single_response list,
    nonce : Word8Vector.vector option,
    includeCerts : X509.certificate list
  } -> Word8Vector.vector
end
