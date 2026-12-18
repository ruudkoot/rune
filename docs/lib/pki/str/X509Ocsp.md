# structure X509Ocsp

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **X509Ocsp**

|  |  |
| --- | --- |
| Signature | [`X509_OCSP`](../sig/X509_OCSP.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/pki/x509\_ocsp.sml](../../../../lib/pki/x509_ocsp.sml) |

## Synopsis

```sml
structure X509Ocsp :> X509_OCSP
```

X509Ocsp: RFC 6960 / RFC 5019 OCSP request builder, response parser,
delegated responder verifier, TLS stapling validator, and responder signer
(docs/plans/lib/pki.md, M9).

## Members

What each means is on [`X509_OCSP`](../sig/X509_OCSP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`basic_response`](../sig/X509_OCSP.md#type-basic_response) | `{certs : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, nonce : Word8Vector.vector option, producedAt : DateTime.instant, responses : single_response list, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, tbsResponseDataDer : Word8Vector.vector}` |
| type | [`cert_id`](../sig/X509_OCSP.md#type-cert_id) | `{hashAlgorithm : PkiAlg.hash_alg, issuerKeyHash : Word8Vector.vector, issuerNameHash : Word8Vector.vector, serialNumber : IntInf.int}` |
| datatype | [`cert_status`](../sig/X509_OCSP.md#type-cert_status) | `Good` &#124; `Revoked` &#124; `Unknown` |
| type | [`response`](../sig/X509_OCSP.md#type-response) | `{basic : basic_response option, status : response_status}` |
| datatype | [`response_status`](../sig/X509_OCSP.md#type-response_status) | `Successful` &#124; `MalformedRequest` &#124; `InternalError` &#124; `TryLater` &#124; `SigRequired` &#124; `Unauthorized` |
| type | [`single_response`](../sig/X509_OCSP.md#type-single_response) | `{certId : cert_id, nextUpdate : DateTime.instant option, status : cert_status, thisUpdate : DateTime.instant}` |
| val | [`buildRequest`](../sig/X509_OCSP.md#val-buildrequest) | `{certIds : cert_id list, nonce : Word8Vector.vector option} -> Word8Vector.vector` |
| val | [`issueBasicResponse`](../sig/X509_OCSP.md#val-issuebasicresponse) | `CryptoRandom.source -> {includeCerts : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, nonce : Word8Vector.vector option, producedAt : DateTime.instant, responderCert : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, responderKey : PkiKey.private_key, responses : single_response list, sigAlg : PkiAlg.sig_alg} -> Word8Vector.vector` |
| val | [`makeCertId`](../sig/X509_OCSP.md#val-makecertid) | `{hash : PkiAlg.hash_alg, issuer : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, subject : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}} -> cert_id` |
| val | [`parseResponse`](../sig/X509_OCSP.md#val-parseresponse) | `Word8Vector.vector -> response` |
| val | [`verifyStapled`](../sig/X509_OCSP.md#val-verifystapled) | `{expectedNonce : Word8Vector.vector option, issuer : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, responseDer : Word8Vector.vector, subject : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, verifyTime : DateTime.instant} -> cert_status option` |

---

<sub>Generated by runedoc from lib/pki/x509\_ocsp.sml; do not edit.</sub>
