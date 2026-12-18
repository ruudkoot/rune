# signature KDF

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography and digests &rsaquo; **KDF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/crypto/kdf\_sig.sml](../../../../lib/crypto/kdf_sig.sml) |

## Synopsis

```sml
signature KDF
structure Kdf :> KDF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Kdf`](../str/Kdf.md) | Kdf: RFC 9106 Argon2 (over lib/digest Blake2b) and RFC 7914 scrypt (docs/plans/lib/pki.md, M2). | [lib/crypto/kdf.sml](../../../../lib/crypto/kdf.sml) |

Key Derivation Functions: RFC 9106 Argon2 (Argon2id/Argon2i/Argon2d) and
RFC 7914 scrypt.

## Interface

<pre>
signature KDF =
sig
  datatype <a href="#type-argon2_variant">argon2_variant</a> = <a href="#con-argon2d">Argon2d</a> | <a href="#con-argon2i">Argon2i</a> | <a href="#con-argon2id">Argon2id</a>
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
end
</pre>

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

**Raises** [`CryptoError.CryptoError`](../sig/CRYPTO_ERROR.md#exn-cryptoerror) (`"KDF-LIMIT"` or `"KDF-PARAM"`) if limits are exceeded or parameters are invalid.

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

**Raises** [`CryptoError.CryptoError`](../sig/CRYPTO_ERROR.md#exn-cryptoerror) (`"KDF-LIMIT"` or `"KDF-PARAM"`) if `n`, `r`, `p` are invalid or exceed `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scrypt.password"></a>`password` | `Word8Vector.vector` |  |
| <a name="fld-scrypt.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-scrypt.n"></a>`n` | `int` |  |
| <a name="fld-scrypt.r"></a>`r` | `int` |  |
| <a name="fld-scrypt.p"></a>`p` | `int` |  |
| <a name="fld-scrypt.dklen"></a>`dkLen` | `int` |  |

---

<sub>Generated by runedoc from lib/crypto/kdf\_sig.sml; do not edit.</sub>
