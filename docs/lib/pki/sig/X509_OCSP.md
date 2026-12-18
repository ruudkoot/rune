# signature X509_OCSP

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **X509_OCSP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/pki/x509\_ocsp\_sig.sml](../../../../lib/pki/x509_ocsp_sig.sml) |

## Synopsis

```sml
signature X509_OCSP
structure X509Ocsp :> X509_OCSP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X509Ocsp`](../str/X509Ocsp.md) | X509Ocsp: RFC 6960 / RFC 5019 OCSP request builder, response parser, delegated responder verifier, TLS stapling validator, and responder signer (docs/plans/lib/pki.md, M9). | [lib/pki/x509\_ocsp.sml](../../../../lib/pki/x509_ocsp.sml) |

RFC 6960 / RFC 5019 Online Certificate Status Protocol (OCSP) request
builder, response parser, responder verification, and TLS OCSP Stapling
validator (transport-agnostic; zero socket/HTTP dependency).

## Interface

<pre>
signature X509_OCSP =
sig
  datatype <a href="#type-response_status">response_status</a> =
      <a href="#con-successful">Successful</a>
    | <a href="#con-malformedrequest">MalformedRequest</a>
    | <a href="#con-internalerror">InternalError</a>
    | <a href="#con-trylater">TryLater</a>
    | <a href="#con-sigrequired">SigRequired</a>
    | <a href="#con-unauthorized">Unauthorized</a>
  datatype <a href="#type-cert_status">cert_status</a> =
      <a href="#con-good">Good</a>
    | <a href="#con-revoked">Revoked</a> of {<a href="#fld-revoked.revocationtime">revocationTime</a> : DateTime.instant, <a href="#fld-revoked.reason">reason</a> : X509Crl.crl_reason option}
    | <a href="#con-unknown">Unknown</a>
  type <a href="#type-cert_id">cert_id</a> = {
    <a href="#fld-cert_id.hashalgorithm">hashAlgorithm</a> : PkiAlg.hash_alg,
    <a href="#fld-cert_id.issuernamehash">issuerNameHash</a> : Word8Vector.vector,
    <a href="#fld-cert_id.issuerkeyhash">issuerKeyHash</a> : Word8Vector.vector,
    <a href="#fld-cert_id.serialnumber">serialNumber</a> : IntInf.int
  }
  type <a href="#type-single_response">single_response</a> = {
    <a href="#fld-single_response.certid">certId</a> : cert_id,
    <a href="#fld-single_response.status">status</a> : cert_status,
    <a href="#fld-single_response.thisupdate">thisUpdate</a> : DateTime.instant,
    <a href="#fld-single_response.nextupdate">nextUpdate</a> : DateTime.instant option
  }
  type <a href="#type-basic_response">basic_response</a> = {
    <a href="#fld-basic_response.producedat">producedAt</a> : DateTime.instant,
    <a href="#fld-basic_response.responses">responses</a> : single_response list,
    <a href="#fld-basic_response.nonce">nonce</a> : Word8Vector.vector option,
    <a href="#fld-basic_response.certs">certs</a> : X509.certificate list,
    <a href="#fld-basic_response.signaturealgorithm">signatureAlgorithm</a> : PkiAlg.sig_alg,
    <a href="#fld-basic_response.signaturebytes">signatureBytes</a> : Word8Vector.vector,
    <a href="#fld-basic_response.tbsresponsedatader">tbsResponseDataDer</a> : Word8Vector.vector
  }
  type <a href="#type-response">response</a> = {
    <a href="#fld-response.status">status</a> : response_status,
    <a href="#fld-response.basic">basic</a> : basic_response option
  }
  val <a href="#val-makecertid">makeCertId</a> : {<a href="#fld-makecertid.hash">hash</a> : PkiAlg.hash_alg, <a href="#fld-makecertid.issuer">issuer</a> : X509.certificate, <a href="#fld-makecertid.subject">subject</a> : X509.certificate} -&gt; cert_id
  val <a href="#val-buildrequest">buildRequest</a> : {<a href="#fld-buildrequest.certids">certIds</a> : cert_id list, <a href="#fld-buildrequest.nonce">nonce</a> : Word8Vector.vector option} -&gt; Word8Vector.vector
  val <a href="#val-parseresponse">parseResponse</a> : Word8Vector.vector -&gt; response
  val <a href="#val-verifystapled">verifyStapled</a> : {
    <a href="#fld-verifystapled.responseder">responseDer</a> : Word8Vector.vector,
    <a href="#fld-verifystapled.subject">subject</a> : X509.certificate,
    <a href="#fld-verifystapled.issuer">issuer</a> : X509.certificate,
    <a href="#fld-verifystapled.verifytime">verifyTime</a> : DateTime.instant,
    <a href="#fld-verifystapled.expectednonce">expectedNonce</a> : Word8Vector.vector option
  } -&gt; cert_status option
  val <a href="#val-issuebasicresponse">issueBasicResponse</a> : CryptoRandom.source -&gt; {
    <a href="#fld-issuebasicresponse.respondercert">responderCert</a> : X509.certificate,
    <a href="#fld-issuebasicresponse.responderkey">responderKey</a> : PkiKey.private_key,
    <a href="#fld-issuebasicresponse.sigalg">sigAlg</a> : PkiAlg.sig_alg,
    <a href="#fld-issuebasicresponse.producedat">producedAt</a> : DateTime.instant,
    <a href="#fld-issuebasicresponse.responses">responses</a> : single_response list,
    <a href="#fld-issuebasicresponse.nonce">nonce</a> : Word8Vector.vector option,
    <a href="#fld-issuebasicresponse.includecerts">includeCerts</a> : X509.certificate list
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="type-response_status"></a>`response_status`

```sml
datatype response_status =
    Successful
  | MalformedRequest
  | InternalError
  | TryLater
  | SigRequired
  | Unauthorized
```

Top-level RFC 6960 section 4.2.1 `OCSPResponseStatus`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-successful"></a>`Successful` |  |  |
| <a name="con-malformedrequest"></a>`MalformedRequest` |  |  |
| <a name="con-internalerror"></a>`InternalError` |  |  |
| <a name="con-trylater"></a>`TryLater` |  |  |
| <a name="con-sigrequired"></a>`SigRequired` |  |  |
| <a name="con-unauthorized"></a>`Unauthorized` |  |  |

### <a name="type-cert_status"></a>`cert_status`

```sml
datatype cert_status =
    Good
  | Revoked of {revocationTime : DateTime.instant, reason : X509Crl.crl_reason option}
  | Unknown
```

Per-certificate OCSP revocation status.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-good"></a>`Good` |  |  |
| <a name="con-revoked"></a>`Revoked` | `{revocationTime : DateTime.instant, reason : X509Crl.crl_reason option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-revoked.revocationtime"></a>`revocationTime` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-revoked.reason"></a>`reason` | `X509Crl.crl_reason option` |  |
| <a name="con-unknown"></a>`Unknown` |  |  |

### <a name="type-cert_id"></a>`cert_id`

```sml
type cert_id = {
  hashAlgorithm : PkiAlg.hash_alg,
  issuerNameHash : Word8Vector.vector,
  issuerKeyHash : Word8Vector.vector,
  serialNumber : IntInf.int
}
```

RFC 6960 `CertID`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cert_id.hashalgorithm"></a>`hashAlgorithm` | `PkiAlg.hash_alg` |  |
| <a name="fld-cert_id.issuernamehash"></a>`issuerNameHash` | `Word8Vector.vector` |  |
| <a name="fld-cert_id.issuerkeyhash"></a>`issuerKeyHash` | `Word8Vector.vector` |  |
| <a name="fld-cert_id.serialnumber"></a>`serialNumber` | `IntInf.int` |  |

### <a name="type-single_response"></a>`single_response`

```sml
type single_response = {
  certId : cert_id,
  status : cert_status,
  thisUpdate : DateTime.instant,
  nextUpdate : DateTime.instant option
}
```

One `SingleResponse` inside `BasicOCSPResponse`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-single_response.certid"></a>`certId` | `cert_id` |  |
| <a name="fld-single_response.status"></a>`status` | `cert_status` |  |
| <a name="fld-single_response.thisupdate"></a>`thisUpdate` | `DateTime.instant` |  |
| <a name="fld-single_response.nextupdate"></a>`nextUpdate` | `DateTime.instant option` |  |

### <a name="type-basic_response"></a>`basic_response`

```sml
type basic_response = {
  producedAt : DateTime.instant,
  responses : single_response list,
  nonce : Word8Vector.vector option,
  certs : X509.certificate list,
  signatureAlgorithm : PkiAlg.sig_alg,
  signatureBytes : Word8Vector.vector,
  tbsResponseDataDer : Word8Vector.vector
}
```

Parsed `BasicOCSPResponse` retaining verbatim `tbsResponseDataDer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basic_response.producedat"></a>`producedAt` | `DateTime.instant` |  |
| <a name="fld-basic_response.responses"></a>`responses` | `single_response list` |  |
| <a name="fld-basic_response.nonce"></a>`nonce` | `Word8Vector.vector option` |  |
| <a name="fld-basic_response.certs"></a>`certs` | `X509.certificate list` |  |
| <a name="fld-basic_response.signaturealgorithm"></a>`signatureAlgorithm` | `PkiAlg.sig_alg` |  |
| <a name="fld-basic_response.signaturebytes"></a>`signatureBytes` | `Word8Vector.vector` |  |
| <a name="fld-basic_response.tbsresponsedatader"></a>`tbsResponseDataDer` | `Word8Vector.vector` |  |

### <a name="type-response"></a>`response`

```sml
type response = {
  status : response_status,
  basic : basic_response option
}
```

Parsed outer `OCSPResponse`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-response.status"></a>`status` | `response_status` |  |
| <a name="fld-response.basic"></a>`basic` | `basic_response option` |  |

### <a name="val-makecertid"></a>`makeCertId`

```sml
val makeCertId : {hash : PkiAlg.hash_alg, issuer : X509.certificate, subject : X509.certificate} -> cert_id
```

`makeCertId {hash, issuer, subject}` builds the RFC 6960 `CertID` for `subject` under `issuer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makecertid.hash"></a>`hash` | `PkiAlg.hash_alg` |  |
| <a name="fld-makecertid.issuer"></a>`issuer` | `X509.certificate` |  |
| <a name="fld-makecertid.subject"></a>`subject` | `X509.certificate` |  |

### <a name="val-buildrequest"></a>`buildRequest`

```sml
val buildRequest : {certIds : cert_id list, nonce : Word8Vector.vector option} -> Word8Vector.vector
```

`buildRequest {certIds, nonce}` encodes a DER RFC 6960 `OCSPRequest` (with optional `id-pkix-ocsp-nonce`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildrequest.certids"></a>`certIds` | `cert_id list` |  |
| <a name="fld-buildrequest.nonce"></a>`nonce` | `Word8Vector.vector option` |  |

### <a name="val-parseresponse"></a>`parseResponse`

```sml
val parseResponse : Word8Vector.vector -> response
```

`parseResponse der` decodes a DER `OCSPResponse` (and embedded `BasicOCSPResponse` if [`Successful`](#con-successful)).

### <a name="val-verifystapled"></a>`verifyStapled`

```sml
val verifyStapled : {
  responseDer : Word8Vector.vector,
  subject : X509.certificate,
  issuer : X509.certificate,
  verifyTime : DateTime.instant,
  expectedNonce : Word8Vector.vector option
} -> cert_status option
```

`verifyStapled spec` verifies a TLS stapled OCSP response (signature, delegated responder EKU, CertID, nonce, and freshness), returning `SOME status` or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifystapled.responseder"></a>`responseDer` | `Word8Vector.vector` |  |
| <a name="fld-verifystapled.subject"></a>`subject` | `X509.certificate` |  |
| <a name="fld-verifystapled.issuer"></a>`issuer` | `X509.certificate` |  |
| <a name="fld-verifystapled.verifytime"></a>`verifyTime` | `DateTime.instant` |  |
| <a name="fld-verifystapled.expectednonce"></a>`expectedNonce` | `Word8Vector.vector option` |  |

### <a name="val-issuebasicresponse"></a>`issueBasicResponse`

```sml
val issueBasicResponse : CryptoRandom.source -> {
  responderCert : X509.certificate,
  responderKey : PkiKey.private_key,
  sigAlg : PkiAlg.sig_alg,
  producedAt : DateTime.instant,
  responses : single_response list,
  nonce : Word8Vector.vector option,
  includeCerts : X509.certificate list
} -> Word8Vector.vector
```

`issueBasicResponse rng spec` constructs and signs a DER RFC 6960 `OCSPResponse` (for OCSP responders and integration testing).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuebasicresponse.respondercert"></a>`responderCert` | `X509.certificate` |  |
| <a name="fld-issuebasicresponse.responderkey"></a>`responderKey` | `PkiKey.private_key` |  |
| <a name="fld-issuebasicresponse.sigalg"></a>`sigAlg` | `PkiAlg.sig_alg` |  |
| <a name="fld-issuebasicresponse.producedat"></a>`producedAt` | `DateTime.instant` |  |
| <a name="fld-issuebasicresponse.responses"></a>`responses` | `single_response list` |  |
| <a name="fld-issuebasicresponse.nonce"></a>`nonce` | `Word8Vector.vector option` |  |
| <a name="fld-issuebasicresponse.includecerts"></a>`includeCerts` | `X509.certificate list` |  |

---

<sub>Generated by runedoc from lib/pki/x509\_ocsp\_sig.sml; do not edit.</sub>
