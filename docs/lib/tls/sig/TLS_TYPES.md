# signature TLS_TYPES

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_TYPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_types\_sig.sml](../../../../lib/tls/tls_types_sig.sml) |

## Synopsis

```sml
signature TLS_TYPES
structure TlsTypes :> TLS_TYPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsTypes`](../str/TlsTypes.md) | TlsTypes: TLS 1.3 and TLS 1.2 versions, cipher suites, key-exchange groups, signature schemes, and connection metadata (docs/plans/lib/tls.md, M2). | [lib/tls/tls\_types.sml](../../../../lib/tls/tls_types.sml) |

TLS protocol versions, cipher suites, named key-exchange groups, signature
schemes, and established connection metadata for TLS 1.3 and TLS 1.2.

## Interface

<pre>
signature TLS_TYPES =
sig
  datatype <a href="#type-version">version</a> = <a href="#con-tls12">Tls12</a> | <a href="#con-tls13">Tls13</a>
  datatype <a href="#type-cipher_suite">cipher_suite</a> =
      <a href="#con-tls13aes128gcmsha256">Tls13Aes128GcmSha256</a>
    | <a href="#con-tls13aes256gcmsha384">Tls13Aes256GcmSha384</a>
    | <a href="#con-tls13chacha20poly1305sha256">Tls13ChaCha20Poly1305Sha256</a>
    | <a href="#con-tls13aes128ccmsha256">Tls13Aes128CcmSha256</a>
    | <a href="#con-tls13aes128ccm8sha256">Tls13Aes128Ccm8Sha256</a>
    | <a href="#con-tls12ecdheecdsaaes128gcmsha256">Tls12EcdheEcdsaAes128GcmSha256</a>
    | <a href="#con-tls12ecdhersaaes128gcmsha256">Tls12EcdheRsaAes128GcmSha256</a>
    | <a href="#con-tls12ecdheecdsaaes256gcmsha384">Tls12EcdheEcdsaAes256GcmSha384</a>
    | <a href="#con-tls12ecdhersaaes256gcmsha384">Tls12EcdheRsaAes256GcmSha384</a>
    | <a href="#con-tls12ecdheecdsachacha20poly1305sha256">Tls12EcdheEcdsaChaCha20Poly1305Sha256</a>
    | <a href="#con-tls12ecdhersachacha20poly1305sha256">Tls12EcdheRsaChaCha20Poly1305Sha256</a>
  datatype <a href="#type-named_group">named_group</a> =
      <a href="#con-x25519">X25519</a>
    | <a href="#con-secp256r1">Secp256r1</a>
    | <a href="#con-secp384r1">Secp384r1</a>
    | <a href="#con-secp521r1">Secp521r1</a>
    | <a href="#con-x448">X448</a>
    | <a href="#con-ffdhe2048">Ffdhe2048</a>
    | <a href="#con-ffdhe3072">Ffdhe3072</a>
    | <a href="#con-ffdhe4096">Ffdhe4096</a>
  type <a href="#type-sig_scheme">sig_scheme</a> = PkiAlg.tls_sig_scheme
  datatype <a href="#type-auth_type">auth_type</a> = <a href="#con-authany">AuthAny</a> | <a href="#con-authecdsa">AuthEcdsa</a> | <a href="#con-authrsa">AuthRsa</a>
  type <a href="#type-connection_info">connection_info</a> = {
    <a href="#fld-connection_info.version">version</a> : version,
    <a href="#fld-connection_info.ciphersuite">cipherSuite</a> : cipher_suite,
    <a href="#fld-connection_info.namedgroup">namedGroup</a> : named_group option,
    <a href="#fld-connection_info.alpnprotocol">alpnProtocol</a> : string option,
    <a href="#fld-connection_info.servername">serverName</a> : string option,
    <a href="#fld-connection_info.peercertificates">peerCertificates</a> : X509.certificate list,
    <a href="#fld-connection_info.verifiedchain">verifiedChain</a> : X509.certificate list,
    <a href="#fld-connection_info.ocspresponse">ocspResponse</a> : Word8Vector.vector option,
    <a href="#fld-connection_info.ocspstatus">ocspStatus</a> : X509Ocsp.cert_status option,
    <a href="#fld-connection_info.sctlist">sctList</a> : Word8Vector.vector option,
    <a href="#fld-connection_info.validscts">validScts</a> : int,
    <a href="#fld-connection_info.resumed">resumed</a> : bool,
    <a href="#fld-connection_info.earlydataaccepted">earlyDataAccepted</a> : bool,
    <a href="#fld-connection_info.extendedmastersecret">extendedMasterSecret</a> : bool,
    <a href="#fld-connection_info.keyupdates">keyUpdates</a> : int
  }
  val <a href="#val-defaulttls13suites">defaultTls13Suites</a> : cipher_suite list
  val <a href="#val-defaulttls12suites">defaultTls12Suites</a> : cipher_suite list
  val <a href="#val-defaultsuites">defaultSuites</a> : cipher_suite list
  val <a href="#val-defaultgroups">defaultGroups</a> : named_group list
  val <a href="#val-defaultsigschemes">defaultSigSchemes</a> : sig_scheme list
  val <a href="#val-versioncode">versionCode</a> : version -&gt; Word16.word
  val <a href="#val-versionfromcode">versionFromCode</a> : Word16.word -&gt; version option
  val <a href="#val-versiontostring">versionToString</a> : version -&gt; string
  val <a href="#val-versionorder">versionOrder</a> : version * version -&gt; order
  val <a href="#val-suitecode">suiteCode</a> : cipher_suite -&gt; Word16.word
  val <a href="#val-suitefromcode">suiteFromCode</a> : Word16.word -&gt; cipher_suite option
  val <a href="#val-suiteversion">suiteVersion</a> : cipher_suite -&gt; version
  val <a href="#val-suitehash">suiteHash</a> : cipher_suite -&gt; CryptoHash.alg
  val <a href="#val-suitehashlen">suiteHashLen</a> : cipher_suite -&gt; int
  val <a href="#val-suiteaead">suiteAead</a> : cipher_suite -&gt; CryptoAead.alg
  val <a href="#val-suiteauth">suiteAuth</a> : cipher_suite -&gt; auth_type
  val <a href="#val-suitetostring">suiteToString</a> : cipher_suite -&gt; string
  val <a href="#val-groupcode">groupCode</a> : named_group -&gt; Word16.word
  val <a href="#val-groupfromcode">groupFromCode</a> : Word16.word -&gt; named_group option
  val <a href="#val-grouptostring">groupToString</a> : named_group -&gt; string
  val <a href="#val-isffdhegroup">isFfdheGroup</a> : named_group -&gt; bool
  val <a href="#val-connectioninfotopretty">connectionInfoToPretty</a> : connection_info -&gt; unit Pretty.doc
end
</pre>

### <a name="type-version"></a>`version`

```sml
datatype version = Tls12 | Tls13
```

Negotiated TLS protocol version (`TLS 1.2` or `TLS 1.3`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tls12"></a>`Tls12` |  |  |
| <a name="con-tls13"></a>`Tls13` |  |  |

### <a name="type-cipher_suite"></a>`cipher_suite`

```sml
datatype cipher_suite =
    Tls13Aes128GcmSha256
  | Tls13Aes256GcmSha384
  | Tls13ChaCha20Poly1305Sha256
  | Tls13Aes128CcmSha256
  | Tls13Aes128Ccm8Sha256
  | Tls12EcdheEcdsaAes128GcmSha256
  | Tls12EcdheRsaAes128GcmSha256
  | Tls12EcdheEcdsaAes256GcmSha384
  | Tls12EcdheRsaAes256GcmSha384
  | Tls12EcdheEcdsaChaCha20Poly1305Sha256
  | Tls12EcdheRsaChaCha20Poly1305Sha256
```

Supported TLS 1.3 (RFC 8446) and TLS 1.2 PFS+AEAD (RFC 5289/7905/9113) cipher suites.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tls13aes128gcmsha256"></a>`Tls13Aes128GcmSha256` |  |  |
| <a name="con-tls13aes256gcmsha384"></a>`Tls13Aes256GcmSha384` |  |  |
| <a name="con-tls13chacha20poly1305sha256"></a>`Tls13ChaCha20Poly1305Sha256` |  |  |
| <a name="con-tls13aes128ccmsha256"></a>`Tls13Aes128CcmSha256` |  |  |
| <a name="con-tls13aes128ccm8sha256"></a>`Tls13Aes128Ccm8Sha256` |  |  |
| <a name="con-tls12ecdheecdsaaes128gcmsha256"></a>`Tls12EcdheEcdsaAes128GcmSha256` |  |  |
| <a name="con-tls12ecdhersaaes128gcmsha256"></a>`Tls12EcdheRsaAes128GcmSha256` |  |  |
| <a name="con-tls12ecdheecdsaaes256gcmsha384"></a>`Tls12EcdheEcdsaAes256GcmSha384` |  |  |
| <a name="con-tls12ecdhersaaes256gcmsha384"></a>`Tls12EcdheRsaAes256GcmSha384` |  |  |
| <a name="con-tls12ecdheecdsachacha20poly1305sha256"></a>`Tls12EcdheEcdsaChaCha20Poly1305Sha256` |  |  |
| <a name="con-tls12ecdhersachacha20poly1305sha256"></a>`Tls12EcdheRsaChaCha20Poly1305Sha256` |  |  |

### <a name="type-named_group"></a>`named_group`

```sml
datatype named_group =
    X25519
  | Secp256r1
  | Secp384r1
  | Secp521r1
  | X448
  | Ffdhe2048
  | Ffdhe3072
  | Ffdhe4096
```

Supported RFC 8446 / RFC 7919 key-exchange `NamedGroup` values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-x25519"></a>`X25519` |  |  |
| <a name="con-secp256r1"></a>`Secp256r1` |  |  |
| <a name="con-secp384r1"></a>`Secp384r1` |  |  |
| <a name="con-secp521r1"></a>`Secp521r1` |  |  |
| <a name="con-x448"></a>`X448` |  |  |
| <a name="con-ffdhe2048"></a>`Ffdhe2048` |  |  |
| <a name="con-ffdhe3072"></a>`Ffdhe3072` |  |  |
| <a name="con-ffdhe4096"></a>`Ffdhe4096` |  |  |

### <a name="type-sig_scheme"></a>`sig_scheme`

```sml
type sig_scheme = PkiAlg.tls_sig_scheme
```

TLS 1.3 and TLS 1.2 `SignatureScheme` (reusing [`PkiAlg.tls_sig_scheme`](../../pki/sig/PKI_ALG.md#type-tls_sig_scheme)).

### <a name="type-auth_type"></a>`auth_type`

```sml
datatype auth_type = AuthAny | AuthEcdsa | AuthRsa
```

TLS 1.2 server authentication key type bound to a cipher suite.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-authany"></a>`AuthAny` |  |  |
| <a name="con-authecdsa"></a>`AuthEcdsa` |  |  |
| <a name="con-authrsa"></a>`AuthRsa` |  |  |

### <a name="type-connection_info"></a>`connection_info`

```sml
type connection_info = {
  version : version,
  cipherSuite : cipher_suite,
  namedGroup : named_group option,
  alpnProtocol : string option,
  serverName : string option,
  peerCertificates : X509.certificate list,
  verifiedChain : X509.certificate list,
  ocspResponse : Word8Vector.vector option,
  ocspStatus : X509Ocsp.cert_status option,
  sctList : Word8Vector.vector option,
  validScts : int,
  resumed : bool,
  earlyDataAccepted : bool,
  extendedMasterSecret : bool,
  keyUpdates : int
}
```

Negotiated parameters and verified peer identity for an established TLS session.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connection_info.version"></a>`version` | `version` |  |
| <a name="fld-connection_info.ciphersuite"></a>`cipherSuite` | `cipher_suite` |  |
| <a name="fld-connection_info.namedgroup"></a>`namedGroup` | `named_group option` |  |
| <a name="fld-connection_info.alpnprotocol"></a>`alpnProtocol` | `string option` |  |
| <a name="fld-connection_info.servername"></a>`serverName` | `string option` |  |
| <a name="fld-connection_info.peercertificates"></a>`peerCertificates` | `X509.certificate list` |  |
| <a name="fld-connection_info.verifiedchain"></a>`verifiedChain` | `X509.certificate list` |  |
| <a name="fld-connection_info.ocspresponse"></a>`ocspResponse` | `Word8Vector.vector option` |  |
| <a name="fld-connection_info.ocspstatus"></a>`ocspStatus` | `X509Ocsp.cert_status option` |  |
| <a name="fld-connection_info.sctlist"></a>`sctList` | `Word8Vector.vector option` |  |
| <a name="fld-connection_info.validscts"></a>`validScts` | `int` |  |
| <a name="fld-connection_info.resumed"></a>`resumed` | `bool` |  |
| <a name="fld-connection_info.earlydataaccepted"></a>`earlyDataAccepted` | `bool` |  |
| <a name="fld-connection_info.extendedmastersecret"></a>`extendedMasterSecret` | `bool` |  |
| <a name="fld-connection_info.keyupdates"></a>`keyUpdates` | `int` |  |

### <a name="val-defaulttls13suites"></a>`defaultTls13Suites`

```sml
val defaultTls13Suites : cipher_suite list
```

Default ordered TLS 1.3 cipher suites (`AES_128_GCM_SHA256`, `AES_256_GCM_SHA384`, `CHACHA20_POLY1305_SHA256`).

### <a name="val-defaulttls12suites"></a>`defaultTls12Suites`

```sml
val defaultTls12Suites : cipher_suite list
```

Default ordered TLS 1.2 PFS+AEAD cipher suites (all 6 HTTP/2-safe ECDHE-AEAD suites).

### <a name="val-defaultsuites"></a>`defaultSuites`

```sml
val defaultSuites : cipher_suite list
```

Default combined ordered cipher suites (`defaultTls13Suites @ defaultTls12Suites`).

### <a name="val-defaultgroups"></a>`defaultGroups`

```sml
val defaultGroups : named_group list
```

Default ordered key-exchange groups ([`X25519`](#con-x25519), [`Secp256r1`](#con-secp256r1), [`Secp384r1`](#con-secp384r1), [`Secp521r1`](#con-secp521r1), [`X448`](#con-x448)).

### <a name="val-defaultsigschemes"></a>`defaultSigSchemes`

```sml
val defaultSigSchemes : sig_scheme list
```

Default ordered signature schemes (modern EdDSA, ECDSA, RSA-PSS, plus RSA-PKCS1v15 for TLS 1.2 / certs).

### <a name="val-versioncode"></a>`versionCode`

```sml
val versionCode : version -> Word16.word
```

`versionCode v` returns the 16-bit wire version (`0x0303` for TLS 1.2, `0x0304` for TLS 1.3).

**Example** `TlsTypes.versionCode TlsTypes.Tls13 = 0wx0304`

### <a name="val-versionfromcode"></a>`versionFromCode`

```sml
val versionFromCode : Word16.word -> version option
```

`versionFromCode w` decodes a 16-bit wire version code.

### <a name="val-versiontostring"></a>`versionToString`

```sml
val versionToString : version -> string
```

`versionToString v` returns `"TLS 1.2"` or `"TLS 1.3"`.

### <a name="val-versionorder"></a>`versionOrder`

```sml
val versionOrder : version * version -> order
```

`versionOrder (a, b)` orders `Tls12 < Tls13`.

### <a name="val-suitecode"></a>`suiteCode`

```sml
val suiteCode : cipher_suite -> Word16.word
```

`suiteCode s` returns the 16-bit IANA cipher suite code (e.g. `0x1301`).

**Example** `TlsTypes.suiteCode TlsTypes.Tls13Aes128GcmSha256 = 0wx1301`

### <a name="val-suitefromcode"></a>`suiteFromCode`

```sml
val suiteFromCode : Word16.word -> cipher_suite option
```

`suiteFromCode w` decodes a 16-bit IANA cipher suite code if supported.

### <a name="val-suiteversion"></a>`suiteVersion`

```sml
val suiteVersion : cipher_suite -> version
```

`suiteVersion s` returns [`Tls13`](#con-tls13) for TLS 1.3 suites and [`Tls12`](#con-tls12) for TLS 1.2 suites.

### <a name="val-suitehash"></a>`suiteHash`

```sml
val suiteHash : cipher_suite -> CryptoHash.alg
```

`suiteHash s` returns the transcript/PRF/HKDF digest algorithm for `s` ([`CryptoHash.Sha256`](../../crypto/sig/CRYPTO_HASH.md#con-sha256) or [`CryptoHash.Sha384`](../../crypto/sig/CRYPTO_HASH.md#con-sha384)).

### <a name="val-suitehashlen"></a>`suiteHashLen`

```sml
val suiteHashLen : cipher_suite -> int
```

`suiteHashLen s` returns the digest length in bytes (`32` or `48`).

### <a name="val-suiteaead"></a>`suiteAead`

```sml
val suiteAead : cipher_suite -> CryptoAead.alg
```

`suiteAead s` returns the [`CryptoAead.alg`](../../crypto/sig/CRYPTO_AEAD.md#type-alg) used by `s`.

### <a name="val-suiteauth"></a>`suiteAuth`

```sml
val suiteAuth : cipher_suite -> auth_type
```

`suiteAuth s` returns [`AuthAny`](#con-authany) for TLS 1.3 suites, or [`AuthEcdsa`](#con-authecdsa)/[`AuthRsa`](#con-authrsa) for TLS 1.2 suites.

### <a name="val-suitetostring"></a>`suiteToString`

```sml
val suiteToString : cipher_suite -> string
```

`suiteToString s` returns the standard IANA cipher suite name (e.g. `"TLS_AES_128_GCM_SHA256"`).

### <a name="val-groupcode"></a>`groupCode`

```sml
val groupCode : named_group -> Word16.word
```

`groupCode g` returns the 16-bit IANA `NamedGroup` wire code (e.g. `0x001D` for [`X25519`](#con-x25519)).

**Example** `TlsTypes.groupCode TlsTypes.X25519 = 0wx001D`

### <a name="val-groupfromcode"></a>`groupFromCode`

```sml
val groupFromCode : Word16.word -> named_group option
```

`groupFromCode w` decodes a 16-bit `NamedGroup` wire code if supported.

### <a name="val-grouptostring"></a>`groupToString`

```sml
val groupToString : named_group -> string
```

`groupToString g` returns the standard IANA name for `g` (e.g. `"x25519"`).

### <a name="val-isffdhegroup"></a>`isFfdheGroup`

```sml
val isFfdheGroup : named_group -> bool
```

`isFfdheGroup g` is `true` iff `g` is an RFC 7919 finite-field Diffie-Hellman group.

### <a name="val-connectioninfotopretty"></a>`connectionInfoToPretty`

```sml
val connectionInfoToPretty : connection_info -> unit Pretty.doc
```

`connectionInfoToPretty info` renders a human-readable `lib/pretty` summary of `info`.

## See also

[`TLS_ERROR`](../sig/TLS_ERROR.md), [`TLS_CONFIG`](../sig/TLS_CONFIG.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), [`TLS`](../sig/TLS.md)

---

<sub>Generated by runedoc from lib/tls/tls\_types\_sig.sml; do not edit.</sub>
