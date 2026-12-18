# structure PkiVerify

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **PkiVerify**

|  |  |
| --- | --- |
| Signature | [`PKI_VERIFY`](../sig/PKI_VERIFY.md) |
| Status | required |
| Members | 9 |
| Tests | not listed |
| Source | [lib/pki/pki\_verify.sml](../../../../lib/pki/pki_verify.sml) |

## Synopsis

```sml
structure PkiVerify :> PKI_VERIFY
```

PkiVerify: Bounded multi-path DAG certificate chain builder and dual
WebPKI (RFC 9525 / CA/B Forum) + RFC 5280 section 6 PKIX verifier
(docs/plans/lib/pki.md, M8).

## Members

What each means is on [`PKI_VERIFY`](../sig/PKI_VERIFY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`profile`](../sig/PKI_VERIFY.md#type-profile) | `WebPkiProfile` &#124; `PkixProfile` |
| datatype | [`revocation_mode`](../sig/PKI_VERIFY.md#type-revocation_mode) | `NoRevocation` &#124; `StapledOcspOnly` &#124; `SoftFail` &#124; `HardFail` |
| type | [`verify_error`](../sig/PKI_VERIFY.md#type-verify_error) | `{depth : int, kind : PkiConfig.error_kind, message : string}` |
| type | [`verify_options`](../sig/PKI_VERIFY.md#type-verify_options) | `{allowCommonNameFallback : bool, allowSha1 : bool, crls : {authorityKeyId : {authorityCertIssuer : PkiName.general_name list, authorityCertSerialNumber : IntInf.int option, keyIdentifier : Word8Vector.vector option} option, crlNumber : IntInf.int option, deltaCrlIndicator : IntInf.int option, extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, nextUpdate : DateTime.instant option, rawDer : Word8Vector.vector, revoked : {invalidityDate : DateTime.instant option, reason : X509Crl.crl_reason option, revocationDate : DateTime.instant, serialNumber : IntInf.int} list, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, tbsDer : Word8Vector.vector, thisUpdate : DateTime.instant, version : int} list, ctLogs : {logId : Word8Vector.vector, publicKey : PkiKey.public_key} list, fetchCrl : (string -> Word8Vector.vector option) option, fetchOcsp : ({requestDer : Word8Vector.vector, url : string} -> Word8Vector.vector option) option, host : PkiHost.host_id option, inhibitAnyPolicy : bool, inhibitPolicyMapping : bool, initialPolicySet : Asn1Oid.oid list, intermediates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, limits : {maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int}, minRsaBits : int, profile : profile, requireCtScts : int, requireExplicitPolicy : bool, requiredEku : Asn1Oid.oid option, revocationMode : revocation_mode, spkiPinsSha256 : Word8Vector.vector list, stapledOcsp : Word8Vector.vector option, tlsSctList : Word8Vector.vector option, trustStore : PkiTrustStore.store, verifyTime : DateTime.instant}` |
| type | [`verify_result`](../sig/PKI_VERIFY.md#type-verify_result) | `{errors : verify_error list, ocspStatus : X509Ocsp.cert_status option, valid : bool, validPolicies : Asn1Oid.oid list, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list}` |
| val | [`defaultPkixOptions`](../sig/PKI_VERIFY.md#val-defaultpkixoptions) | `{trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options` |
| val | [`defaultWebPkiOptions`](../sig/PKI_VERIFY.md#val-defaultwebpkioptions) | `{trustStore : PkiTrustStore.store, verifyTime : DateTime.instant} -> verify_options` |
| val | [`verify`](../sig/PKI_VERIFY.md#val-verify) | `verify_options -> {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} -> verify_result` |
| val | [`verifyPins`](../sig/PKI_VERIFY.md#val-verifypins) | `{chain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, spkiPinsSha256 : Word8Vector.vector list} -> bool` |

---

<sub>Generated by runedoc from lib/pki/pki\_verify.sml; do not edit.</sub>
