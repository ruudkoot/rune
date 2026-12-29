# signature CRYPTO_HASH

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography and digests &rsaquo; **CRYPTO_HASH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/crypto/crypto\_hash\_sig.sml](../../../../lib/crypto/crypto_hash_sig.sml) |

## Synopsis

```sml
signature CRYPTO_HASH
structure CryptoHash :> CRYPTO_HASH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CryptoHash`](../str/CryptoHash.md) | CryptoHash: cryptographic hash algorithm identifiers and digest/HMAC dispatch. | [lib/crypto/crypto\_hash.sml](../../../../lib/crypto/crypto_hash.sml) |

Cryptographic hash algorithm identifiers shared across RSA, ECDSA, and KDFs.

## Interface

<pre>
signature CRYPTO_HASH =
sig
  datatype <a href="#type-alg">alg</a> =
      <a href="#con-sha1">Sha1</a>
    | <a href="#con-sha224">Sha224</a>
    | <a href="#con-sha256">Sha256</a>
    | <a href="#con-sha384">Sha384</a>
    | <a href="#con-sha512">Sha512</a>
  val <a href="#val-digestsize">digestSize</a> : alg -&gt; int
  val <a href="#val-blocksize">blockSize</a> : alg -&gt; int
  val <a href="#val-digest">digest</a> : alg * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-hmac">hmac</a> : alg * {<a href="#fld-hmac.key">key</a> : Word8Vector.vector, <a href="#fld-hmac.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-hkdfextract">hkdfExtract</a> : {<a href="#fld-hkdfextract.hash">hash</a> : alg, <a href="#fld-hkdfextract.salt">salt</a> : Word8Vector.vector, <a href="#fld-hkdfextract.ikm">ikm</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-hkdfexpand">hkdfExpand</a> : {<a href="#fld-hkdfexpand.hash">hash</a> : alg, <a href="#fld-hkdfexpand.prk">prk</a> : Word8Vector.vector, <a href="#fld-hkdfexpand.info">info</a> : Word8Vector.vector, <a href="#fld-hkdfexpand.length">length</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-tls13expandlabel">tls13ExpandLabel</a> : {<a href="#fld-tls13expandlabel.hash">hash</a> : alg, <a href="#fld-tls13expandlabel.secret">secret</a> : Word8Vector.vector, <a href="#fld-tls13expandlabel.label">label</a> : string, <a href="#fld-tls13expandlabel.context">context</a> : Word8Vector.vector, <a href="#fld-tls13expandlabel.length">length</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-alg"></a>`alg`

```sml
datatype alg =
    Sha1
  | Sha224
  | Sha256
  | Sha384
  | Sha512
```

Supported cryptographic hash algorithms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sha1"></a>`Sha1` |  | SHA-1 (160-bit, legacy). |
| <a name="con-sha224"></a>`Sha224` |  | SHA-224 (224-bit). |
| <a name="con-sha256"></a>`Sha256` |  | SHA-256 (256-bit). |
| <a name="con-sha384"></a>`Sha384` |  | SHA-384 (384-bit). |
| <a name="con-sha512"></a>`Sha512` |  | SHA-512 (512-bit). |

### <a name="val-digestsize"></a>`digestSize`

```sml
val digestSize : alg -> int
```

`digestSize a` returns the digest output size in bytes (`20`, `28`, `32`, `48`, or `64`).

**Example** `CryptoHash.digestSize CryptoHash.Sha256 = 32`

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : alg -> int
```

`blockSize a` returns the compression block size in bytes (`64` or `128`).

### <a name="val-digest"></a>`digest`

```sml
val digest : alg * Word8Vector.vector -> Word8Vector.vector
```

`digest (a, data)` computes the one-shot digest of `data` under `a`.

### <a name="val-hmac"></a>`hmac`

```sml
val hmac : alg * {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector
```

`hmac (a, {key, message})` computes the HMAC of `message` under `key` using `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmac.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-hmac.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-hkdfextract"></a>`hkdfExtract`

```sml
val hkdfExtract : {hash : alg, salt : Word8Vector.vector, ikm : Word8Vector.vector} -> Word8Vector.vector
```

`hkdfExtract {hash, salt, ikm}` computes the RFC 5869 HKDF-Extract pseudorandom key from `salt` and `ikm` under `hash`.

**Example** `Word8Vector.length (CryptoHash.hkdfExtract {hash = CryptoHash.Sha256, salt = Word8Vector.fromList [], ikm = Byte.stringToBytes "ikm"}) = 32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hkdfextract.hash"></a>`hash` | `alg` |  |
| <a name="fld-hkdfextract.salt"></a>`salt` | `Word8Vector.vector` |  |
| <a name="fld-hkdfextract.ikm"></a>`ikm` | `Word8Vector.vector` |  |

### <a name="val-hkdfexpand"></a>`hkdfExpand`

```sml
val hkdfExpand : {hash : alg, prk : Word8Vector.vector, info : Word8Vector.vector, length : int} -> Word8Vector.vector
```

`hkdfExpand {hash, prk, info, length}` expands `prk` to `length` bytes per RFC 5869 HKDF-Expand.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `length < 0` or `length > 255 * digestSize hash`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hkdfexpand.hash"></a>`hash` | `alg` |  |
| <a name="fld-hkdfexpand.prk"></a>`prk` | `Word8Vector.vector` |  |
| <a name="fld-hkdfexpand.info"></a>`info` | `Word8Vector.vector` |  |
| <a name="fld-hkdfexpand.length"></a>`length` | `int` |  |

### <a name="val-tls13expandlabel"></a>`tls13ExpandLabel`

```sml
val tls13ExpandLabel : {hash : alg, secret : Word8Vector.vector, label : string, context : Word8Vector.vector, length : int} -> Word8Vector.vector
```

`tls13ExpandLabel {hash, secret, label, context, length}` computes RFC 8446 section 7.1 HKDF-Expand-Label.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `length < 0`, `length > 65535`, `length > 255 * digestSize hash`, `label` is empty, `"tls13 " ^ label` exceeds 255 bytes, or `context` exceeds 255 bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tls13expandlabel.hash"></a>`hash` | `alg` |  |
| <a name="fld-tls13expandlabel.secret"></a>`secret` | `Word8Vector.vector` |  |
| <a name="fld-tls13expandlabel.label"></a>`label` | `string` |  |
| <a name="fld-tls13expandlabel.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-tls13expandlabel.length"></a>`length` | `int` |  |

---

<sub>Generated by runedoc from lib/crypto/crypto\_hash\_sig.sml; do not edit.</sub>
