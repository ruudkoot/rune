# signature PKI_ALG

[Public Key Infrastructure](../README.md) &rsaquo; Cryptography and digests &rsaquo; **PKI_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/pki/pki\_alg\_sig.sml](../../../../lib/pki/pki_alg_sig.sml) |

## Synopsis

```sml
signature PKI_ALG
structure PkiAlg :> PKI_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PkiAlg`](../str/PkiAlg.md) | PkiAlg: PKIX AlgorithmIdentifier codecs and RFC 8446 TLS 1.3 SignatureScheme mappings (docs/plans/lib/pki.md, M5). | [lib/pki/pki\_alg.sml](../../../../lib/pki/pki_alg.sml) |

PKIX `AlgorithmIdentifier` codecs for digest, signature, and PBE algorithms,
plus exact 1-to-1 RFC 8446 TLS 1.3 `SignatureScheme` mappings.

## Interface

<pre>
signature PKI_ALG =
sig
  datatype <a href="#type-hash_alg">hash_alg</a> =
      <a href="#con-md5">Md5</a>
    | <a href="#con-sha1">Sha1</a>
    | <a href="#con-sha224">Sha224</a>
    | <a href="#con-sha256">Sha256</a>
    | <a href="#con-sha384">Sha384</a>
    | <a href="#con-sha512">Sha512</a>
    | <a href="#con-sha3_256">Sha3_256</a>
    | <a href="#con-sha3_384">Sha3_384</a>
    | <a href="#con-sha3_512">Sha3_512</a>
  datatype <a href="#type-sig_alg">sig_alg</a> =
      <a href="#con-rsapkcs1">RsaPkcs1</a> of hash_alg
    | <a href="#con-rsapss">RsaPss</a> of {<a href="#fld-rsapss.hash">hash</a> : hash_alg, <a href="#fld-rsapss.mgfhash">mgfHash</a> : hash_alg, <a href="#fld-rsapss.saltlen">saltLen</a> : int}
    | <a href="#con-ecdsa">Ecdsa</a> of hash_alg
    | <a href="#con-ed25519">Ed25519</a>
    | <a href="#con-ed448">Ed448</a>
  datatype <a href="#type-tls_sig_scheme">tls_sig_scheme</a> =
      <a href="#con-tlsrsapkcs1sha256">TlsRsaPkcs1Sha256</a>
    | <a href="#con-tlsrsapkcs1sha384">TlsRsaPkcs1Sha384</a>
    | <a href="#con-tlsrsapkcs1sha512">TlsRsaPkcs1Sha512</a>
    | <a href="#con-tlsecdsasecp256r1sha256">TlsEcdsaSecp256r1Sha256</a>
    | <a href="#con-tlsecdsasecp384r1sha384">TlsEcdsaSecp384r1Sha384</a>
    | <a href="#con-tlsecdsasecp521r1sha512">TlsEcdsaSecp521r1Sha512</a>
    | <a href="#con-tlsrsapssrsaesha256">TlsRsaPssRsaeSha256</a>
    | <a href="#con-tlsrsapssrsaesha384">TlsRsaPssRsaeSha384</a>
    | <a href="#con-tlsrsapssrsaesha512">TlsRsaPssRsaeSha512</a>
    | <a href="#con-tlsed25519">TlsEd25519</a>
    | <a href="#con-tlsed448">TlsEd448</a>
    | <a href="#con-tlsrsapsspsssha256">TlsRsaPssPssSha256</a>
    | <a href="#con-tlsrsapsspsssha384">TlsRsaPssPssSha384</a>
    | <a href="#con-tlsrsapsspsssha512">TlsRsaPssPssSha512</a>
  val <a href="#val-hashbytes">hashBytes</a> : hash_alg * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-hashsize">hashSize</a> : hash_alg -&gt; int
  val <a href="#val-hashoid">hashOid</a> : hash_alg -&gt; Asn1Oid.oid
  val <a href="#val-hashfromoid">hashFromOid</a> : Asn1Oid.oid -&gt; hash_alg option
  val <a href="#val-encodehashalgid">encodeHashAlgId</a> : hash_alg -&gt; Asn1.tlv
  val <a href="#val-parsehashalgid">parseHashAlgId</a> : Asn1.tlv -&gt; hash_alg
  val <a href="#val-parsesigalgid">parseSigAlgId</a> : PkiConfig.parse_policy -&gt; Asn1.tlv -&gt; sig_alg
  val <a href="#val-encodesigalgid">encodeSigAlgId</a> : sig_alg -&gt; Asn1.tlv
  val <a href="#val-isweaksigalg">isWeakSigAlg</a> : sig_alg -&gt; bool
  val <a href="#val-sigalgtostring">sigAlgToString</a> : sig_alg -&gt; string
  val <a href="#val-tlsschemecode">tlsSchemeCode</a> : tls_sig_scheme -&gt; Word16.word
  val <a href="#val-tlsschemefromcode">tlsSchemeFromCode</a> : Word16.word -&gt; tls_sig_scheme option
  val <a href="#val-tlsschemetosigalg">tlsSchemeToSigAlg</a> : tls_sig_scheme -&gt; sig_alg
end
</pre>

### <a name="type-hash_alg"></a>`hash_alg`

```sml
datatype hash_alg =
    Md5
  | Sha1
  | Sha224
  | Sha256
  | Sha384
  | Sha512
  | Sha3_256
  | Sha3_384
  | Sha3_512
```

Cryptographic digest algorithms used across X.509, OCSP, CMS, and TLS.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-md5"></a>`Md5` |  |  |
| <a name="con-sha1"></a>`Sha1` |  |  |
| <a name="con-sha224"></a>`Sha224` |  |  |
| <a name="con-sha256"></a>`Sha256` |  |  |
| <a name="con-sha384"></a>`Sha384` |  |  |
| <a name="con-sha512"></a>`Sha512` |  |  |
| <a name="con-sha3_256"></a>`Sha3_256` |  |  |
| <a name="con-sha3_384"></a>`Sha3_384` |  |  |
| <a name="con-sha3_512"></a>`Sha3_512` |  |  |

### <a name="type-sig_alg"></a>`sig_alg`

```sml
datatype sig_alg =
    RsaPkcs1 of hash_alg
  | RsaPss of {hash : hash_alg, mgfHash : hash_alg, saltLen : int}
  | Ecdsa of hash_alg
  | Ed25519
  | Ed448
```

Signature algorithms encoded in X.509 / CRL / CSR / OCSP / CMS `AlgorithmIdentifier`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rsapkcs1"></a>`RsaPkcs1` | `hash_alg` |  |
| <a name="con-rsapss"></a>`RsaPss` | `{hash : hash_alg, mgfHash : hash_alg, saltLen : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsapss.hash"></a>`hash` | `hash_alg` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsapss.mgfhash"></a>`mgfHash` | `hash_alg` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsapss.saltlen"></a>`saltLen` | `int` |  |
| <a name="con-ecdsa"></a>`Ecdsa` | `hash_alg` |  |
| <a name="con-ed25519"></a>`Ed25519` |  |  |
| <a name="con-ed448"></a>`Ed448` |  |  |

### <a name="type-tls_sig_scheme"></a>`tls_sig_scheme`

```sml
datatype tls_sig_scheme =
    TlsRsaPkcs1Sha256
  | TlsRsaPkcs1Sha384
  | TlsRsaPkcs1Sha512
  | TlsEcdsaSecp256r1Sha256
  | TlsEcdsaSecp384r1Sha384
  | TlsEcdsaSecp521r1Sha512
  | TlsRsaPssRsaeSha256
  | TlsRsaPssRsaeSha384
  | TlsRsaPssRsaeSha512
  | TlsEd25519
  | TlsEd448
  | TlsRsaPssPssSha256
  | TlsRsaPssPssSha384
  | TlsRsaPssPssSha512
```

All 14 RFC 8446 section 4.2.3 TLS 1.3 `SignatureScheme` values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tlsrsapkcs1sha256"></a>`TlsRsaPkcs1Sha256` |  |  |
| <a name="con-tlsrsapkcs1sha384"></a>`TlsRsaPkcs1Sha384` |  |  |
| <a name="con-tlsrsapkcs1sha512"></a>`TlsRsaPkcs1Sha512` |  |  |
| <a name="con-tlsecdsasecp256r1sha256"></a>`TlsEcdsaSecp256r1Sha256` |  |  |
| <a name="con-tlsecdsasecp384r1sha384"></a>`TlsEcdsaSecp384r1Sha384` |  |  |
| <a name="con-tlsecdsasecp521r1sha512"></a>`TlsEcdsaSecp521r1Sha512` |  |  |
| <a name="con-tlsrsapssrsaesha256"></a>`TlsRsaPssRsaeSha256` |  |  |
| <a name="con-tlsrsapssrsaesha384"></a>`TlsRsaPssRsaeSha384` |  |  |
| <a name="con-tlsrsapssrsaesha512"></a>`TlsRsaPssRsaeSha512` |  |  |
| <a name="con-tlsed25519"></a>`TlsEd25519` |  |  |
| <a name="con-tlsed448"></a>`TlsEd448` |  |  |
| <a name="con-tlsrsapsspsssha256"></a>`TlsRsaPssPssSha256` |  |  |
| <a name="con-tlsrsapsspsssha384"></a>`TlsRsaPssPssSha384` |  |  |
| <a name="con-tlsrsapsspsssha512"></a>`TlsRsaPssPssSha512` |  |  |

### <a name="val-hashbytes"></a>`hashBytes`

```sml
val hashBytes : hash_alg * Word8Vector.vector -> Word8Vector.vector
```

`hashBytes (alg, data)` computes the cryptographic digest of `data` under `alg`.

### <a name="val-hashsize"></a>`hashSize`

```sml
val hashSize : hash_alg -> int
```

`hashSize alg` returns the digest output width in bytes.

**Example** `PkiAlg.hashSize PkiAlg.Sha256 = 32`

### <a name="val-hashoid"></a>`hashOid`

```sml
val hashOid : hash_alg -> Asn1Oid.oid
```

`hashOid alg` returns the standard OID for `alg`.

### <a name="val-hashfromoid"></a>`hashFromOid`

```sml
val hashFromOid : Asn1Oid.oid -> hash_alg option
```

`hashFromOid oid` decodes a digest OID.

### <a name="val-encodehashalgid"></a>`encodeHashAlgId`

```sml
val encodeHashAlgId : hash_alg -> Asn1.tlv
```

`encodeHashAlgId alg` encodes a DER `AlgorithmIdentifier` for digest `alg`.

### <a name="val-parsehashalgid"></a>`parseHashAlgId`

```sml
val parseHashAlgId : Asn1.tlv -> hash_alg
```

`parseHashAlgId tlv` parses a digest `AlgorithmIdentifier`.

### <a name="val-parsesigalgid"></a>`parseSigAlgId`

```sml
val parseSigAlgId : PkiConfig.parse_policy -> Asn1.tlv -> sig_alg
```

`parseSigAlgId policy tlv` parses a signature `AlgorithmIdentifier` (`RSA-PKCS1v15`, `RSASSA-PSS`, `ECDSA`, [`Ed25519`](#con-ed25519), [`Ed448`](#con-ed448)).

### <a name="val-encodesigalgid"></a>`encodeSigAlgId`

```sml
val encodeSigAlgId : sig_alg -> Asn1.tlv
```

`encodeSigAlgId alg` encodes a canonical DER signature `AlgorithmIdentifier`.

### <a name="val-isweaksigalg"></a>`isWeakSigAlg`

```sml
val isWeakSigAlg : sig_alg -> bool
```

`isWeakSigAlg alg` is `true` for MD5- and SHA-1-based signature algorithms.

**Example** `PkiAlg.isWeakSigAlg (PkiAlg.RsaPkcs1 PkiAlg.Sha1) andalso not (PkiAlg.isWeakSigAlg PkiAlg.Ed25519)`

### <a name="val-sigalgtostring"></a>`sigAlgToString`

```sml
val sigAlgToString : sig_alg -> string
```

`sigAlgToString alg` returns a human-readable algorithm label.

### <a name="val-tlsschemecode"></a>`tlsSchemeCode`

```sml
val tlsSchemeCode : tls_sig_scheme -> Word16.word
```

`tlsSchemeCode s` returns the 16-bit IANA TLS 1.3 `SignatureScheme` wire code (e.g. `0x0807` for [`Ed25519`](#con-ed25519)).

**Example** `PkiAlg.tlsSchemeCode PkiAlg.TlsEd25519 = 0wx0807`

### <a name="val-tlsschemefromcode"></a>`tlsSchemeFromCode`

```sml
val tlsSchemeFromCode : Word16.word -> tls_sig_scheme option
```

`tlsSchemeFromCode w` decodes a 16-bit TLS 1.3 `SignatureScheme` wire code.

### <a name="val-tlsschemetosigalg"></a>`tlsSchemeToSigAlg`

```sml
val tlsSchemeToSigAlg : tls_sig_scheme -> sig_alg
```

`tlsSchemeToSigAlg s` converts a TLS 1.3 `SignatureScheme` to its underlying [`sig_alg`](#type-sig_alg).

---

<sub>Generated by runedoc from lib/pki/pki\_alg\_sig.sml; do not edit.</sub>
