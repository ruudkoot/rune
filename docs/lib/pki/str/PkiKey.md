# structure PkiKey

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; [Structures](../structures.md) &rsaquo; **PkiKey**

|  |  |
| --- | --- |
| Signature | [`PKI_KEY`](../sig/PKI_KEY.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/pki/pki\_key.sml](../../../../lib/pki/pki_key.sml) |

## Synopsis

```sml
structure PkiKey :> PKI_KEY
```

PkiKey: SPKI, PKCS\#8 v1/v2, PKCS\#1, SEC 1, RFC 8410, PBES2 + legacy OpenSSL
encrypted PEM codecs, JWK export, and unified X.509/TLS signing &amp; verification
(docs/plans/lib/pki.md, M6).

## Members

What each means is on [`PKI_KEY`](../sig/PKI_KEY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`private_key`](../sig/PKI_KEY.md#type-private_key) | `PrivRsa` &#124; `PrivEc` &#124; `PrivEd25519` &#124; `PrivEd448` &#124; `PrivX25519` &#124; `PrivX448` |
| datatype | [`public_key`](../sig/PKI_KEY.md#type-public_key) | `PubRsa` &#124; `PubEc` &#124; `PubEd25519` &#124; `PubEd448` &#124; `PubX25519` &#124; `PubX448` |
| val | [`encodeEncryptedPkcs8Der`](../sig/PKI_KEY.md#val-encodeencryptedpkcs8der) | `CryptoRandom.source -> {iterations : int, password : string, priv : private_key} -> Word8Vector.vector` |
| val | [`encodeEncryptedPrivatePem`](../sig/PKI_KEY.md#val-encodeencryptedprivatepem) | `CryptoRandom.source -> {iterations : int, password : string, priv : private_key} -> string` |
| val | [`encodePkcs8Der`](../sig/PKI_KEY.md#val-encodepkcs8der) | `private_key -> Word8Vector.vector` |
| val | [`encodePrivatePem`](../sig/PKI_KEY.md#val-encodeprivatepem) | `private_key -> string` |
| val | [`encodePublicPem`](../sig/PKI_KEY.md#val-encodepublicpem) | `public_key -> string` |
| val | [`encodeSpkiDer`](../sig/PKI_KEY.md#val-encodespkider) | `public_key -> Word8Vector.vector` |
| val | [`encodeSpkiTlv`](../sig/PKI_KEY.md#val-encodespkitlv) | `public_key -> Asn1.tlv` |
| val | [`equalPublic`](../sig/PKI_KEY.md#val-equalpublic) | `public_key * public_key -> bool` |
| val | [`keyBits`](../sig/PKI_KEY.md#val-keybits) | `public_key -> int` |
| val | [`parseEncryptedPrivateDer`](../sig/PKI_KEY.md#val-parseencryptedprivateder) | `{der : Word8Vector.vector, limits : {maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int}, password : string} -> private_key` |
| val | [`parsePrivateDer`](../sig/PKI_KEY.md#val-parseprivateder) | `{maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int} -> Word8Vector.vector -> private_key` |
| val | [`parsePrivatePem`](../sig/PKI_KEY.md#val-parseprivatepem) | `{limits : {maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int}, password : string option, pem : string} -> private_key` |
| val | [`parsePublicPem`](../sig/PKI_KEY.md#val-parsepublicpem) | `{maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int} -> string -> public_key` |
| val | [`parseSpkiDer`](../sig/PKI_KEY.md#val-parsespkider) | `{maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int} -> Word8Vector.vector -> public_key` |
| val | [`parseSpkiTlv`](../sig/PKI_KEY.md#val-parsespkitlv) | `{maxArgon2MemoryKiB : int, maxCertBytes : int, maxChainDepth : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxNameConstraintChecks : int, maxPathBuilds : int, maxPbkdf2Iterations : int, maxRsaBits : int, maxScryptN : int} -> Asn1.tlv -> public_key` |
| val | [`publicOf`](../sig/PKI_KEY.md#val-publicof) | `private_key -> public_key` |
| val | [`sign`](../sig/PKI_KEY.md#val-sign) | `CryptoRandom.source -> {alg : PkiAlg.sig_alg, data : Word8Vector.vector, key : private_key} -> Word8Vector.vector` |
| val | [`signRaw`](../sig/PKI_KEY.md#val-signraw) | `CryptoRandom.source -> {alg : PkiAlg.sig_alg, data : Word8Vector.vector, key : private_key} -> Word8Vector.vector` |
| val | [`signTlsScheme`](../sig/PKI_KEY.md#val-signtlsscheme) | `CryptoRandom.source -> {data : Word8Vector.vector, key : private_key, scheme : PkiAlg.tls_sig_scheme} -> Word8Vector.vector` |
| val | [`spkiSha256`](../sig/PKI_KEY.md#val-spkisha256) | `public_key -> Word8Vector.vector` |
| val | [`subjectKeyIdSha1`](../sig/PKI_KEY.md#val-subjectkeyidsha1) | `public_key -> Word8Vector.vector` |
| val | [`toJwkParams`](../sig/PKI_KEY.md#val-tojwkparams) | `public_key -> (string * string) list` |
| val | [`verify`](../sig/PKI_KEY.md#val-verify) | `{alg : PkiAlg.sig_alg, data : Word8Vector.vector, key : public_key, sigBytes : Word8Vector.vector} -> bool` |
| val | [`verifyRaw`](../sig/PKI_KEY.md#val-verifyraw) | `{alg : PkiAlg.sig_alg, data : Word8Vector.vector, key : public_key, sigBytes : Word8Vector.vector} -> bool` |
| val | [`verifyTlsScheme`](../sig/PKI_KEY.md#val-verifytlsscheme) | `{data : Word8Vector.vector, key : public_key, scheme : PkiAlg.tls_sig_scheme, sigBytes : Word8Vector.vector} -> bool` |

---

<sub>Generated by runedoc from lib/pki/pki\_key.sml; do not edit.</sub>
