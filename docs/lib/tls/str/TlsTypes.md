# structure TlsTypes

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **TlsTypes**

|  |  |
| --- | --- |
| Signature | [`TLS_TYPES`](../sig/TLS_TYPES.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/tls/tls\_types.sml](../../../../lib/tls/tls_types.sml) |

## Synopsis

```sml
structure TlsTypes :> TLS_TYPES
```

TlsTypes: TLS 1.3 and TLS 1.2 versions, cipher suites, key-exchange groups,
signature schemes, and connection metadata (docs/plans/lib/tls.md, M2).

## Members

What each means is on [`TLS_TYPES`](../sig/TLS_TYPES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`auth_type`](../sig/TLS_TYPES.md#type-auth_type) | `AuthAny` &#124; `AuthEcdsa` &#124; `AuthRsa` |
| datatype | [`cipher_suite`](../sig/TLS_TYPES.md#type-cipher_suite) | `Tls13Aes128GcmSha256` &#124; `Tls13Aes256GcmSha384` &#124; `Tls13ChaCha20Poly1305Sha256` &#124; `Tls13Aes128CcmSha256` &#124; `Tls13Aes128Ccm8Sha256` &#124; `Tls12EcdheEcdsaAes128GcmSha256` &#124; `Tls12EcdheRsaAes128GcmSha256` &#124; `Tls12EcdheEcdsaAes256GcmSha384` &#124; `Tls12EcdheRsaAes256GcmSha384` &#124; `Tls12EcdheEcdsaChaCha20Poly1305Sha256` &#124; `Tls12EcdheRsaChaCha20Poly1305Sha256` |
| type | [`connection_info`](../sig/TLS_TYPES.md#type-connection_info) | `{alpnProtocol : string option, cipherSuite : cipher_suite, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int, namedGroup : named_group option, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, peerCertificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, resumed : bool, sctList : Word8Vector.vector option, serverName : string option, validScts : int, verifiedChain : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, version : version}` |
| datatype | [`named_group`](../sig/TLS_TYPES.md#type-named_group) | `X25519` &#124; `Secp256r1` &#124; `Secp384r1` &#124; `Secp521r1` &#124; `X448` &#124; `Ffdhe2048` &#124; `Ffdhe3072` &#124; `Ffdhe4096` |
| type | [`sig_scheme`](../sig/TLS_TYPES.md#type-sig_scheme) | `PkiAlg.tls_sig_scheme` |
| datatype | [`version`](../sig/TLS_TYPES.md#type-version) | `Tls12` &#124; `Tls13` |
| val | [`connectionInfoToPretty`](../sig/TLS_TYPES.md#val-connectioninfotopretty) | `connection_info -> unit Pretty.doc` |
| val | [`defaultGroups`](../sig/TLS_TYPES.md#val-defaultgroups) | `named_group list` |
| val | [`defaultSigSchemes`](../sig/TLS_TYPES.md#val-defaultsigschemes) | `PkiAlg.tls_sig_scheme list` |
| val | [`defaultSuites`](../sig/TLS_TYPES.md#val-defaultsuites) | `cipher_suite list` |
| val | [`defaultTls12Suites`](../sig/TLS_TYPES.md#val-defaulttls12suites) | `cipher_suite list` |
| val | [`defaultTls13Suites`](../sig/TLS_TYPES.md#val-defaulttls13suites) | `cipher_suite list` |
| val | [`groupCode`](../sig/TLS_TYPES.md#val-groupcode) | `named_group -> Word16.word` |
| val | [`groupFromCode`](../sig/TLS_TYPES.md#val-groupfromcode) | `Word16.word -> named_group option` |
| val | [`groupToString`](../sig/TLS_TYPES.md#val-grouptostring) | `named_group -> string` |
| val | [`isFfdheGroup`](../sig/TLS_TYPES.md#val-isffdhegroup) | `named_group -> bool` |
| val | [`suiteAead`](../sig/TLS_TYPES.md#val-suiteaead) | `cipher_suite -> CryptoAead.alg` |
| val | [`suiteAuth`](../sig/TLS_TYPES.md#val-suiteauth) | `cipher_suite -> auth_type` |
| val | [`suiteCode`](../sig/TLS_TYPES.md#val-suitecode) | `cipher_suite -> Word16.word` |
| val | [`suiteFromCode`](../sig/TLS_TYPES.md#val-suitefromcode) | `Word16.word -> cipher_suite option` |
| val | [`suiteHash`](../sig/TLS_TYPES.md#val-suitehash) | `cipher_suite -> CryptoHash.alg` |
| val | [`suiteHashLen`](../sig/TLS_TYPES.md#val-suitehashlen) | `cipher_suite -> int` |
| val | [`suiteToString`](../sig/TLS_TYPES.md#val-suitetostring) | `cipher_suite -> string` |
| val | [`suiteVersion`](../sig/TLS_TYPES.md#val-suiteversion) | `cipher_suite -> version` |
| val | [`versionCode`](../sig/TLS_TYPES.md#val-versioncode) | `version -> Word16.word` |
| val | [`versionFromCode`](../sig/TLS_TYPES.md#val-versionfromcode) | `Word16.word -> version option` |
| val | [`versionOrder`](../sig/TLS_TYPES.md#val-versionorder) | `version * version -> order` |
| val | [`versionToString`](../sig/TLS_TYPES.md#val-versiontostring) | `version -> string` |

---

<sub>Generated by runedoc from lib/tls/tls\_types.sml; do not edit.</sub>
