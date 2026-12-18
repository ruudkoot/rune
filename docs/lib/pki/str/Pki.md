# structure Pki

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **Pki**

|  |  |
| --- | --- |
| Signature | [`PKI`](../sig/PKI.md) |
| Status | required |
| Members | 8 |
| Tests | not listed |
| Source | [lib/pki/pki.sml](../../../../lib/pki/pki.sml) |

## Synopsis

```sml
structure Pki :> PKI
```

Pki: Unified Public Key Infrastructure facade for lib/tls, lib/http, and
general PKI tooling (docs/plans/lib/pki.md, M10).

## Members

What each means is on [`PKI`](../sig/PKI.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`pki_object`](../sig/PKI.md#type-pki_object) | `ObjCertificate` &#124; `ObjCsr` &#124; `ObjCrl` &#124; `ObjPublicKey` &#124; `ObjPrivateKey` |
| type | [`tls_identity`](../sig/PKI.md#type-tls_identity) | `{chain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, privateKey : PkiKey.private_key}` |
| val | [`inspectPem`](../sig/PKI.md#val-inspectpem) | `{password : string option, pem : string} -> pki_object` |
| val | [`loadTlsIdentityPem`](../sig/PKI.md#val-loadtlsidentitypem) | `{certChainPem : string, password : string option, privateKeyPem : string} -> tls_identity` |
| val | [`loadTlsIdentityPkcs12`](../sig/PKI.md#val-loadtlsidentitypkcs12) | `{p12Der : Word8Vector.vector, password : string} -> tls_identity` |
| val | [`toPretty`](../sig/PKI.md#val-topretty) | `pki_object -> unit Pretty.doc` |
| val | [`verifyTlsClient`](../sig/PKI.md#val-verifytlsclient) | `{chain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> {errors : {depth : int, kind : PkiConfig.error_kind, message : string} list, ocspStatus : X509Ocsp.cert_status option, valid : bool, validPolicies : Asn1Oid.oid list, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list}` |
| val | [`verifyTlsServer`](../sig/PKI.md#val-verifytlsserver) | `{chain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, ctLogs : {logId : Word8Vector.vector, publicKey : PkiKey.public_key} list, hostName : string, requireCtScts : int, spkiPinsSha256 : Word8Vector.vector list, stapledOcsp : Word8Vector.vector option, tlsSctList : Word8Vector.vector option, trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> {errors : {depth : int, kind : PkiConfig.error_kind, message : string} list, ocspStatus : X509Ocsp.cert_status option, valid : bool, validPolicies : Asn1Oid.oid list, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list}` |

---

<sub>Generated by runedoc from lib/pki/pki.sml; do not edit.</sub>
