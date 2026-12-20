# signature DIGEST

[Digests](../README.md) &rsaquo; Cryptography and digests &rsaquo; **DIGEST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 13 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/digest/digest\_sig.sml](../../../../lib/digest/digest_sig.sml) |

## Synopsis

```sml
signature DIGEST
structure Blake2b256 :> DIGEST
structure Blake2b512 :> DIGEST
structure Blake2s256 :> DIGEST
structure Md5 :> DIGEST
structure Sha1 :> DIGEST
structure Sha224 :> DIGEST
structure Sha256 :> DIGEST
structure Sha384 :> DIGEST
structure Sha3_224 :> DIGEST
structure Sha3_256 :> DIGEST
structure Sha3_384 :> DIGEST
structure Sha3_512 :> DIGEST
structure Sha512 :> DIGEST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Blake2b256`](../str/Blake2b256.md) | Blake2b256: unkeyed 256-bit BLAKE2b digest. | [lib/digest/blake2.sml](../../../../lib/digest/blake2.sml) |
| [`Blake2b512`](../str/Blake2b512.md) | Blake2b512: unkeyed 512-bit BLAKE2b digest. | [lib/digest/blake2.sml](../../../../lib/digest/blake2.sml) |
| [`Blake2s256`](../str/Blake2s256.md) | Blake2s256: unkeyed 256-bit BLAKE2s digest. | [lib/digest/blake2.sml](../../../../lib/digest/blake2.sml) |
| [`Md5`](../str/Md5.md) | Md5: MD5 of RFC 1321, on Word32. | [lib/digest/md5.sml](../../../../lib/digest/md5.sml) |
| [`Sha1`](../str/Sha1.md) | Sha1: SHA-1 of FIPS 180-4, on Word32. | [lib/digest/sha1.sml](../../../../lib/digest/sha1.sml) |
| [`Sha224`](../str/Sha224.md) | Sha224: SHA-224 of FIPS 180-4, on Word32. | [lib/digest/sha256.sml](../../../../lib/digest/sha256.sml) |
| [`Sha256`](../str/Sha256.md) | Sha256: SHA-256 of FIPS 180-4, on Word32. | [lib/digest/sha256.sml](../../../../lib/digest/sha256.sml) |
| [`Sha384`](../str/Sha384.md) | Sha384: SHA-384 of FIPS 180-4, on Word64. | [lib/digest/sha512.sml](../../../../lib/digest/sha512.sml) |
| [`Sha3_224`](../str/Sha3_224.md) | Sha3\_224: SHA3-224 of FIPS 202. | [lib/digest/sha3.sml](../../../../lib/digest/sha3.sml) |
| [`Sha3_256`](../str/Sha3_256.md) | Sha3\_256: SHA3-256 of FIPS 202. | [lib/digest/sha3.sml](../../../../lib/digest/sha3.sml) |
| [`Sha3_384`](../str/Sha3_384.md) | Sha3\_384: SHA3-384 of FIPS 202. | [lib/digest/sha3.sml](../../../../lib/digest/sha3.sml) |
| [`Sha3_512`](../str/Sha3_512.md) | Sha3\_512: SHA3-512 of FIPS 202. | [lib/digest/sha3.sml](../../../../lib/digest/sha3.sml) |
| [`Sha512`](../str/Sha512.md) | Sha512: SHA-512 of FIPS 180-4, on Word64. | [lib/digest/sha512.sml](../../../../lib/digest/sha512.sml) |

Harmonized [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector)\-primary streaming cryptographic digest
interface ([`DIGEST`](DIGEST.md)), aligning [`Sha256`](../str/Sha256.md), [`Sha512`](../str/Sha512.md), `Sha3`, [`Sha1`](../str/Sha1.md), and
[`Md5`](../str/Md5.md) with [`HMAC`](../sig/HMAC.md) and [`BLAKE2`](../sig/BLAKE2.md).

## Interface

<pre>
signature DIGEST =
sig
  val <a href="#val-name">name</a> : string
  val <a href="#val-size">size</a> : int
  val <a href="#val-blocksize">blockSize</a> : int
  type <a href="#type-context">context</a>
  val <a href="#val-empty">empty</a> : context
  val <a href="#val-update">update</a> : context * Word8Vector.vector -&gt; context
  val <a href="#val-updateslice">updateSlice</a> : context * Word8VectorSlice.slice -&gt; context
  val <a href="#val-updatestring">updateString</a> : context * string -&gt; context
  val <a href="#val-finish">finish</a> : context -&gt; Word8Vector.vector
  val <a href="#val-finishhex">finishHex</a> : context -&gt; string
  val <a href="#val-digest">digest</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-digestslice">digestSlice</a> : Word8VectorSlice.slice -&gt; Word8Vector.vector
  val <a href="#val-digeststring">digestString</a> : string -&gt; Word8Vector.vector
  val <a href="#val-digesthex">digestHex</a> : Word8Vector.vector -&gt; string
end
</pre>

### <a name="val-name"></a>`name`

```sml
val name : string
```

Standard algorithm name (e.g. `"SHA-256"`).

### <a name="val-size"></a>`size`

```sml
val size : int
```

Digest output length in bytes.

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : int
```

Compression block size in bytes.

### <a name="type-context"></a>`context`

```sml
type context
```

Immutable running hash context.

### <a name="val-empty"></a>`empty`

```sml
val empty : context
```

Fresh initial context before absorbing any bytes.

### <a name="val-update"></a>`update`

```sml
val update : context * Word8Vector.vector -> context
```

`update (c, v)` feeds byte vector `v` into `c`.

### <a name="val-updateslice"></a>`updateSlice`

```sml
val updateSlice : context * Word8VectorSlice.slice -> context
```

`updateSlice (c, sl)` feeds immutable byte slice `sl` into `c` without copying.

### <a name="val-updatestring"></a>`updateString`

```sml
val updateString : context * string -> context
```

`updateString (c, s)` feeds raw string bytes `s` into `c`.

### <a name="val-finish"></a>`finish`

```sml
val finish : context -> Word8Vector.vector
```

`finish c` finalizes `c` and returns the raw [`size`](#val-size)\-byte digest vector.

### <a name="val-finishhex"></a>`finishHex`

```sml
val finishHex : context -> string
```

`finishHex c` finalizes `c` and returns the lowercase hexadecimal digest string.

### <a name="val-digest"></a>`digest`

```sml
val digest : Word8Vector.vector -> Word8Vector.vector
```

`digest v` hashes byte vector `v` in one shot.

**Example** `Word8Vector.length (Sha256.digest (Byte.stringToBytes "")) = Sha256.size`

### <a name="val-digestslice"></a>`digestSlice`

```sml
val digestSlice : Word8VectorSlice.slice -> Word8Vector.vector
```

`digestSlice sl` hashes slice `sl` in one shot without copying.

### <a name="val-digeststring"></a>`digestString`

```sml
val digestString : string -> Word8Vector.vector
```

`digestString s` hashes raw string bytes `s` and returns raw digest bytes.

### <a name="val-digesthex"></a>`digestHex`

```sml
val digestHex : Word8Vector.vector -> string
```

`digestHex v` hashes byte vector `v` and returns the lowercase hexadecimal digest string.

---

<sub>Generated by runedoc from lib/digest/digest\_sig.sml; do not edit.</sub>
