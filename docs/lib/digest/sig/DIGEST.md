# signature DIGEST

[Digests](../README.md) &rsaquo; Cryptography and digests &rsaquo; **DIGEST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 13 |
| Documentation | 12 of 12 entries documented |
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

Extended streaming cryptographic digest signature supporting both `string` and [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

## Interface

<pre>
signature DIGEST =
sig
  val <a href="#val-name">name</a> : string
  val <a href="#val-size">size</a> : int
  val <a href="#val-blocksize">blockSize</a> : int
  type <a href="#type-context">context</a>
  val <a href="#val-empty">empty</a> : context
  val <a href="#val-update">update</a> : context * string -&gt; context
  val <a href="#val-updatebytes">updateBytes</a> : context * Word8Vector.vector -&gt; context
  val <a href="#val-updateslice">updateSlice</a> : context * Word8VectorSlice.slice -&gt; context
  val <a href="#val-finish">finish</a> : context -&gt; string
  val <a href="#val-finishbytes">finishBytes</a> : context -&gt; Word8Vector.vector
  val <a href="#val-digest">digest</a> : string -&gt; string
  val <a href="#val-digestbytes">digestBytes</a> : Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

### <a name="val-name"></a>`name`

```sml
val name : string
```

The algorithm's standard name (e.g. `"SHA-256"`, `"MD5"`).

### <a name="val-size"></a>`size`

```sml
val size : int
```

The digest output size in bytes (32 for SHA-256, 16 for MD5).

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : int
```

The compression block size in bytes (64 for SHA-256 and MD5).

### <a name="type-context"></a>`context`

```sml
type context
```

Immutable running hash state.

### <a name="val-empty"></a>`empty`

```sml
val empty : context
```

Fresh initial context before reading any message bytes.

### <a name="val-update"></a>`update`

```sml
val update : context * string -> context
```

`update (c, s)` feeds raw string bytes `s` into `c`.

### <a name="val-updatebytes"></a>`updateBytes`

```sml
val updateBytes : context * Word8Vector.vector -> context
```

`updateBytes (c, v)` feeds [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) `v` into `c`.

### <a name="val-updateslice"></a>`updateSlice`

```sml
val updateSlice : context * Word8VectorSlice.slice -> context
```

`updateSlice (c, sl)` feeds [`Word8VectorSlice.slice`](../../basis/sig/MONO_VECTOR_SLICE.md#val-slice) `sl` into `c` without copying.

### <a name="val-finish"></a>`finish`

```sml
val finish : context -> string
```

`finish c` finalizes `c` and returns the raw digest byte string.

### <a name="val-finishbytes"></a>`finishBytes`

```sml
val finishBytes : context -> Word8Vector.vector
```

`finishBytes c` finalizes `c` and returns the raw digest as a [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

### <a name="val-digest"></a>`digest`

```sml
val digest : string -> string
```

`digest s` hashes raw byte string `s` in one shot.

**Example** `String.size (Md5.digest "") = 16 andalso Char.ord (String.sub (Md5.digest "", 0)) = 0xd4`

### <a name="val-digestbytes"></a>`digestBytes`

```sml
val digestBytes : Word8Vector.vector -> Word8Vector.vector
```

`digestBytes v` hashes [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) `v` in one shot.

---

<sub>Generated by runedoc from lib/digest/digest\_sig.sml; do not edit.</sub>
