# structure PkiCt

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **PkiCt**

|  |  |
| --- | --- |
| Signature | [`PKI_CT`](../sig/PKI_CT.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/pki/pki\_ct.sml](../../../../lib/pki/pki_ct.sml) |

## Synopsis

```sml
structure PkiCt :> PKI_CT
```

PkiCt: RFC 6962 Certificate Transparency SCT list codec, precertificate TBS
reconstruction, and cryptographic verifier (docs/plans/lib/pki.md, M9).

## Members

What each means is on [`PKI_CT`](../sig/PKI_CT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ct_log`](../sig/PKI_CT.md#type-ct_log) | `{logId : Word8Vector.vector, publicKey : PkiKey.public_key}` |
| type | [`sct`](../sig/PKI_CT.md#type-sct) | `{extensions : Word8Vector.vector, hashAlgId : int, logId : Word8Vector.vector, sigAlgId : int, sigBytes : Word8Vector.vector, timestampMs : IntInf.int, version : int}` |
| datatype | [`sct_origin`](../sig/PKI_CT.md#type-sct_origin) | `EmbeddedPrecert` &#124; `TlsOrOcsp` |
| val | [`countValidScts`](../sig/PKI_CT.md#val-countvalidscts) | `{cert : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, issuerOpt : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} option, logs : ct_log list, tlsSctList : Word8Vector.vector option} -> int` |
| val | [`encodeSctList`](../sig/PKI_CT.md#val-encodesctlist) | `sct list -> Word8Vector.vector` |
| val | [`extractEmbeddedScts`](../sig/PKI_CT.md#val-extractembeddedscts) | `{extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> sct list` |
| val | [`issueSct`](../sig/PKI_CT.md#val-issuesct) | `CryptoRandom.source -> {cert : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, logKey : PkiKey.private_key, origin : sct_origin, timestampMs : IntInf.int} -> sct` |
| val | [`makeLog`](../sig/PKI_CT.md#val-makelog) | `PkiKey.public_key -> ct_log` |
| val | [`parseSctList`](../sig/PKI_CT.md#val-parsesctlist) | `Word8Vector.vector -> sct list` |
| val | [`reconstructPrecertTbs`](../sig/PKI_CT.md#val-reconstructprecerttbs) | `{extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> Word8Vector.vector` |
| val | [`verifySct`](../sig/PKI_CT.md#val-verifysct) | `{cert : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int}, logs : ct_log list, origin : sct_origin, sct : sct} -> bool` |

---

<sub>Generated by runedoc from lib/pki/pki\_ct.sml; do not edit.</sub>
