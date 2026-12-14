# signature KDF

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **KDF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/crypto/kdf\_sig.sml](../../../../lib/crypto/kdf_sig.sml) |

## Synopsis

```sml
signature KDF
structure Kdf :> KDF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Kdf`](../str/Kdf.md) | Kdf: RFC 9106 Argon2 (over lib/digest Blake2b), RFC 7914 scrypt, RFC 7292 PKCS\#12 KDF, RFC 5246 TLS 1.2 PRF, and RFC 8446 TLS 1.3 HKDF-Expand-Label (docs/plans/lib/pki.md, M2). | [lib/crypto/kdf.sml](../../../../lib/crypto/kdf.sml) |

Key Derivation Functions: RFC 9106 Argon2 (Argon2id/Argon2i/Argon2d),
RFC 7914 scrypt, RFC 7292 PKCS\#12 KDF, RFC 5246 TLS 1.2 PRF, and RFC 8446
TLS 1.3 `HKDF-Expand-Label` / `Derive-Secret`.

## Interface

<pre>
signature KDF =
sig
  exception <a href="#exn-kdferror">KdfError</a> of {<a href="#fld-kdferror.code">code</a> : string, <a href="#fld-kdferror.message">message</a> : string}
  datatype <a href="#type-argon2_variant">argon2_variant</a> = <a href="#con-argon2d">Argon2d</a> | <a href="#con-argon2i">Argon2i</a> | <a href="#con-argon2id">Argon2id</a>
  datatype <a href="#type-kdf_hash">kdf_hash</a> = <a href="#con-kdfsha1">KdfSha1</a> | <a href="#con-kdfsha256">KdfSha256</a> | <a href="#con-kdfsha384">KdfSha384</a> | <a href="#con-kdfsha512">KdfSha512</a>
  datatype <a href="#type-pkcs12_id">pkcs12_id</a> = <a href="#con-pkcs12key">Pkcs12Key</a> | <a href="#con-pkcs12iv">Pkcs12Iv</a> | <a href="#con-pkcs12mac">Pkcs12Mac</a>
  type <a href="#type-kdf_limits">kdf_limits</a> = {
    <a href="#fld-kdf_limits.maxargon2memorykib">maxArgon2MemoryKiB</a> : int,
    <a href="#fld-kdf_limits.maxargon2iterations">maxArgon2Iterations</a> : int,
    <a href="#fld-kdf_limits.maxargon2lanes">maxArgon2Lanes</a> : int,
    <a href="#fld-kdf_limits.maxscryptn">maxScryptN</a> : int,
    <a href="#fld-kdf_limits.maxscryptr">maxScryptR</a> : int,
    <a href="#fld-kdf_limits.maxscryptp">maxScryptP</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : kdf_limits
  val <a href="#val-argon2">argon2</a> : kdf_limits -&gt; {
    <a href="#fld-argon2.variant">variant</a> : argon2_variant,
    <a href="#fld-argon2.password">password</a> : Word8Vector.vector,
    <a href="#fld-argon2.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-argon2.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-argon2.associateddata">associatedData</a> : Word8Vector.vector,
    <a href="#fld-argon2.iterations">iterations</a> : int,
    <a href="#fld-argon2.memorykib">memoryKiB</a> : int,
    <a href="#fld-argon2.lanes">lanes</a> : int,
    <a href="#fld-argon2.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-argon2id">argon2id</a> : kdf_limits -&gt; {
    <a href="#fld-argon2id.password">password</a> : Word8Vector.vector,
    <a href="#fld-argon2id.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-argon2id.iterations">iterations</a> : int,
    <a href="#fld-argon2id.memorykib">memoryKiB</a> : int,
    <a href="#fld-argon2id.lanes">lanes</a> : int,
    <a href="#fld-argon2id.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-scrypt">scrypt</a> : kdf_limits -&gt; {
    <a href="#fld-scrypt.password">password</a> : Word8Vector.vector,
    <a href="#fld-scrypt.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-scrypt.n">n</a> : int,
    <a href="#fld-scrypt.r">r</a> : int,
    <a href="#fld-scrypt.p">p</a> : int,
    <a href="#fld-scrypt.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-pkcs12derive">pkcs12Derive</a> : {
    <a href="#fld-pkcs12derive.hash">hash</a> : kdf_hash,
    <a href="#fld-pkcs12derive.password">password</a> : string,
    <a href="#fld-pkcs12derive.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-pkcs12derive.iterations">iterations</a> : int,
    <a href="#fld-pkcs12derive.id">id</a> : pkcs12_id,
    <a href="#fld-pkcs12derive.dklen">dkLen</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-tls12prf">tls12Prf</a> : {
    <a href="#fld-tls12prf.hash">hash</a> : kdf_hash,
    <a href="#fld-tls12prf.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-tls12prf.label">label</a> : string,
    <a href="#fld-tls12prf.seed">seed</a> : Word8Vector.vector,
    <a href="#fld-tls12prf.length">length</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-tls13extract">tls13Extract</a> : {
    <a href="#fld-tls13extract.hash">hash</a> : kdf_hash,
    <a href="#fld-tls13extract.salt">salt</a> : Word8Vector.vector,
    <a href="#fld-tls13extract.ikm">ikm</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-tls13expandlabel">tls13ExpandLabel</a> : {
    <a href="#fld-tls13expandlabel.hash">hash</a> : kdf_hash,
    <a href="#fld-tls13expandlabel.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-tls13expandlabel.label">label</a> : string,
    <a href="#fld-tls13expandlabel.context">context</a> : Word8Vector.vector,
    <a href="#fld-tls13expandlabel.length">length</a> : int
  } -&gt; Word8Vector.vector
  val <a href="#val-tls13derivesecret">tls13DeriveSecret</a> : {
    <a href="#fld-tls13derivesecret.hash">hash</a> : kdf_hash,
    <a href="#fld-tls13derivesecret.secret">secret</a> : Word8Vector.vector,
    <a href="#fld-tls13derivesecret.label">label</a> : string,
    <a href="#fld-tls13derivesecret.transcripthash">transcriptHash</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
end
</pre>

### <a name="exn-kdferror"></a>`KdfError`

```sml
exception KdfError of {code : string, message : string}
```

Raised on invalid parameters or exceeded DoS limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kdferror.code"></a>`code` | `string` |  |
| <a name="fld-kdferror.message"></a>`message` | `string` |  |

### <a name="type-argon2_variant"></a>`argon2_variant`

```sml
datatype argon2_variant = Argon2d | Argon2i | Argon2id
```

RFC 9106 Argon2 variant.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-argon2d"></a>`Argon2d` |  |  |
| <a name="con-argon2i"></a>`Argon2i` |  |  |
| <a name="con-argon2id"></a>`Argon2id` |  |  |

### <a name="type-kdf_hash"></a>`kdf_hash`

```sml
datatype kdf_hash = KdfSha1 | KdfSha256 | KdfSha384 | KdfSha512
```

Hash algorithms supported by PKCS\#12 KDF, TLS 1.2 PRF, and TLS 1.3 HKDF.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kdfsha1"></a>`KdfSha1` |  |  |
| <a name="con-kdfsha256"></a>`KdfSha256` |  |  |
| <a name="con-kdfsha384"></a>`KdfSha384` |  |  |
| <a name="con-kdfsha512"></a>`KdfSha512` |  |  |

### <a name="type-pkcs12_id"></a>`pkcs12_id`

```sml
datatype pkcs12_id = Pkcs12Key | Pkcs12Iv | Pkcs12Mac
```

RFC 7292 Appendix B PKCS\#12 derivation purpose byte.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pkcs12key"></a>`Pkcs12Key` |  |  |
| <a name="con-pkcs12iv"></a>`Pkcs12Iv` |  |  |
| <a name="con-pkcs12mac"></a>`Pkcs12Mac` |  |  |

### <a name="type-kdf_limits"></a>`kdf_limits`

```sml
type kdf_limits = {
  maxArgon2MemoryKiB : int,
  maxArgon2Iterations : int,
  maxArgon2Lanes : int,
  maxScryptN : int,
  maxScryptR : int,
  maxScryptP : int
}
```

Resource caps protecting against KDF CPU and RAM denial-of-service attacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kdf_limits.maxargon2memorykib"></a>`maxArgon2MemoryKiB` | `int` |  |
| <a name="fld-kdf_limits.maxargon2iterations"></a>`maxArgon2Iterations` | `int` |  |
| <a name="fld-kdf_limits.maxargon2lanes"></a>`maxArgon2Lanes` | `int` |  |
| <a name="fld-kdf_limits.maxscryptn"></a>`maxScryptN` | `int` |  |
| <a name="fld-kdf_limits.maxscryptr"></a>`maxScryptR` | `int` |  |
| <a name="fld-kdf_limits.maxscryptp"></a>`maxScryptP` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : kdf_limits
```

Default safe KDF limits (`256 MiB` Argon2, `N <= 1048576` scrypt).

**Example** `#maxArgon2MemoryKiB Kdf.defaultLimits = 262144`

### <a name="val-argon2"></a>`argon2`

```sml
val argon2 : kdf_limits -> {
  variant : argon2_variant,
  password : Word8Vector.vector,
  salt : Word8Vector.vector,
  secret : Word8Vector.vector,
  associatedData : Word8Vector.vector,
  iterations : int,
  memoryKiB : int,
  lanes : int,
  dkLen : int
} -> Word8Vector.vector
```

`argon2 limits spec` derives `dkLen` bytes under RFC 9106 Argon2d/i/id over `lib/digest` [`Blake2b`](../../digest/str/Blake2b.md).

**Raises** [`KdfError`](#exn-kdferror) (`"KDF-LIMIT"` or `"KDF-PARAM"`) if limits are exceeded or parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argon2.variant"></a>`variant` | `argon2_variant` |  |
| <a name="fld-argon2.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-argon2.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-argon2.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-argon2.associateddata"></a>`associatedData` | `Word8Vector.vector` |  |
| <a name="fld-argon2.iterations"></a>`iterations` | `int` |  |
| <a name="fld-argon2.memorykib"></a>`memoryKiB` | `int` |  |
| <a name="fld-argon2.lanes"></a>`lanes` | `int` |  |
| <a name="fld-argon2.dklen"></a>`dkLen` | `int` |  |

### <a name="val-argon2id"></a>`argon2id`

```sml
val argon2id : kdf_limits -> {
  password : Word8Vector.vector,
  salt : Word8Vector.vector,
  iterations : int,
  memoryKiB : int,
  lanes : int,
  dkLen : int
} -> Word8Vector.vector
```

`argon2id limits spec` derives `dkLen` bytes under RFC 9106 Argon2id with empty secret and associated data.

**Example** `Word8Vector.length (Kdf.argon2id Kdf.defaultLimits {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "12345678", iterations = 1, memoryKiB = 32, lanes = 1, dkLen = 32}) = 32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argon2id.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-argon2id.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-argon2id.iterations"></a>`iterations` | `int` |  |
| <a name="fld-argon2id.memorykib"></a>`memoryKiB` | `int` |  |
| <a name="fld-argon2id.lanes"></a>`lanes` | `int` |  |
| <a name="fld-argon2id.dklen"></a>`dkLen` | `int` |  |

### <a name="val-scrypt"></a>`scrypt`

```sml
val scrypt : kdf_limits -> {
  password : Word8Vector.vector,
  salt : Word8Vector.vector,
  n : int,
  r : int,
  p : int,
  dkLen : int
} -> Word8Vector.vector
```

`scrypt limits {password, salt, n, r, p, dkLen}` derives `dkLen` bytes under RFC 7914 scrypt (`n` a power of two `>= 2`).

**Raises** [`KdfError`](#exn-kdferror) (`"KDF-LIMIT"` or `"KDF-PARAM"`) if `n`, `r`, `p` are invalid or exceed `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scrypt.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-scrypt.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-scrypt.n"></a>`n` | `int` |  |
| <a name="fld-scrypt.r"></a>`r` | `int` |  |
| <a name="fld-scrypt.p"></a>`p` | `int` |  |
| <a name="fld-scrypt.dklen"></a>`dkLen` | `int` |  |

### <a name="val-pkcs12derive"></a>`pkcs12Derive`

```sml
val pkcs12Derive : {
  hash : kdf_hash,
  password : string,
  salt : Word8Vector.vector,
  iterations : int,
  id : pkcs12_id,
  dkLen : int
} -> Word8Vector.vector
```

`pkcs12Derive {hash, password, salt, iterations, id, dkLen}` derives key/IV/MAC material per RFC 7292 Appendix B.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pkcs12derive.hash"></a>`hash` | `kdf_hash` |  |
| <a name="fld-pkcs12derive.password"></a>`password` | `string` |  |
| <a name="fld-pkcs12derive.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-pkcs12derive.iterations"></a>`iterations` | `int` |  |
| <a name="fld-pkcs12derive.id"></a>`id` | `pkcs12_id` |  |
| <a name="fld-pkcs12derive.dklen"></a>`dkLen` | `int` |  |

### <a name="val-tls12prf"></a>`tls12Prf`

```sml
val tls12Prf : {
  hash : kdf_hash,
  secret : Word8Vector.vector,
  label : string,
  seed : Word8Vector.vector,
  length : int
} -> Word8Vector.vector
```

`tls12Prf {hash, secret, label, seed, length}` computes the RFC 5246 section 5 TLS 1.2 PRF (`P_SHA256`/`P_SHA384`/`P_SHA512`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls12prf.hash"></a>`hash` | `kdf_hash` |  |
| <a name="fld-tls12prf.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-tls12prf.label"></a>`label` | `string` |  |
| <a name="fld-tls12prf.seed"></a>`seed` | `Word8Vector.vector` |  |
| <a name="fld-tls12prf.length"></a>`length` | `int` |  |

### <a name="val-tls13extract"></a>`tls13Extract`

```sml
val tls13Extract : {
  hash : kdf_hash,
  salt : Word8Vector.vector,
  ikm : Word8Vector.vector
} -> Word8Vector.vector
```

`tls13Extract {hash, salt, ikm}` computes RFC 8446 section 7.1 `HKDF-Extract(salt, ikm)` under `hash`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls13extract.hash"></a>`hash` | `kdf_hash` |  |
| <a name="fld-tls13extract.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-tls13extract.ikm"></a>`ikm` | `Word8Vector.vector` |  |

### <a name="val-tls13expandlabel"></a>`tls13ExpandLabel`

```sml
val tls13ExpandLabel : {
  hash : kdf_hash,
  secret : Word8Vector.vector,
  label : string,
  context : Word8Vector.vector,
  length : int
} -> Word8Vector.vector
```

`tls13ExpandLabel {hash, secret, label, context, length}` computes RFC 8446 section 7.1 `HKDF-Expand-Label` (automatically prepending `"tls13 "`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls13expandlabel.hash"></a>`hash` | `kdf_hash` |  |
| <a name="fld-tls13expandlabel.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-tls13expandlabel.label"></a>`label` | `string` |  |
| <a name="fld-tls13expandlabel.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-tls13expandlabel.length"></a>`length` | `int` |  |

### <a name="val-tls13derivesecret"></a>`tls13DeriveSecret`

```sml
val tls13DeriveSecret : {
  hash : kdf_hash,
  secret : Word8Vector.vector,
  label : string,
  transcriptHash : Word8Vector.vector
} -> Word8Vector.vector
```

`tls13DeriveSecret {hash, secret, label, transcriptHash}` computes RFC 8446 section 7.1 `Derive-Secret(Secret, Label, Messages)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls13derivesecret.hash"></a>`hash` | `kdf_hash` |  |
| <a name="fld-tls13derivesecret.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-tls13derivesecret.label"></a>`label` | `string` |  |
| <a name="fld-tls13derivesecret.transcripthash"></a>`transcriptHash` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/kdf\_sig.sml; do not edit.</sub>
