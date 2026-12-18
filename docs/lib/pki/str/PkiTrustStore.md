# structure PkiTrustStore

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **PkiTrustStore**

|  |  |
| --- | --- |
| Signature | [`PKI_TRUST_STORE`](../sig/PKI_TRUST_STORE.md) |
| Status | required |
| Members | 12 |
| Tests | not listed |
| Source | [lib/pki/pki\_trust\_store.sml](../../../../lib/pki/pki_trust_store.sml) |

## Synopsis

```sml
structure PkiTrustStore :> PKI_TRUST_STORE
```

PkiTrustStore: DN- and SKID-indexed X.509 trust anchor store with system CA
bundle auto-discovery and OpenSSL hashed directory support
(docs/plans/lib/pki.md, M8).

## Members

What each means is on [`PKI_TRUST_STORE`](../sig/PKI_TRUST_STORE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`store`](../sig/PKI_TRUST_STORE.md#type-store) | *a type of its own* |
| val | [`addCert`](../sig/PKI_TRUST_STORE.md#val-addcert) | `store * {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> store` |
| val | [`addDirectory`](../sig/PKI_TRUST_STORE.md#val-adddirectory) | `store * string -> store` |
| val | [`addPemBundle`](../sig/PKI_TRUST_STORE.md#val-addpembundle) | `store * string -> store` |
| val | [`addPemFile`](../sig/PKI_TRUST_STORE.md#val-addpemfile) | `store * string -> store` |
| val | [`contains`](../sig/PKI_TRUST_STORE.md#val-contains) | `store * {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> bool` |
| val | [`count`](../sig/PKI_TRUST_STORE.md#val-count) | `store -> int` |
| val | [`empty`](../sig/PKI_TRUST_STORE.md#val-empty) | `store` |
| val | [`findIssuers`](../sig/PKI_TRUST_STORE.md#val-findissuers) | `store * {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list` |
| val | [`fromCerts`](../sig/PKI_TRUST_STORE.md#val-fromcerts) | `{extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list -> store` |
| val | [`loadSystem`](../sig/PKI_TRUST_STORE.md#val-loadsystem) | `unit -> store` |
| val | [`roots`](../sig/PKI_TRUST_STORE.md#val-roots) | `store -> {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list` |

---

<sub>Generated by runedoc from lib/pki/pki\_trust\_store.sml; do not edit.</sub>
