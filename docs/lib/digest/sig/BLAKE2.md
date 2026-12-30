# signature BLAKE2

[Digests](../README.md) &rsaquo; Cryptography and digests &rsaquo; **BLAKE2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 2 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/digest/blake2\_sig.sml](../../../../lib/digest/blake2_sig.sml) |

## Synopsis

```sml
signature BLAKE2
structure Blake2b :> BLAKE2
structure Blake2s :> BLAKE2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Blake2b`](../str/Blake2b.md) | Blake2b and Blake2s: RFC 7693 BLAKE2b and BLAKE2s cryptographic hashes and keyed MACs (docs/plans/lib/pki.md, M1). All 64-bit constants parsed via fromHex64 for 32-bit SML/NJ portability. | [lib/digest/blake2.sml](../../../../lib/digest/blake2.sml) |
| [`Blake2s`](../str/Blake2s.md) | Blake2s: RFC 7693 BLAKE2s cryptographic hash and keyed MAC on Word32. | [lib/digest/blake2.sml](../../../../lib/digest/blake2.sml) |

Harmonized RFC 7693 BLAKE2 interface aligned with [`DIGEST`](../sig/DIGEST.md).

## Interface

<pre>
signature BLAKE2 =
sig
  val <a href="#val-name">name</a> : string
  val <a href="#val-maxoutlen">maxOutLen</a> : int
  val <a href="#val-maxkeylen">maxKeyLen</a> : int
  val <a href="#val-blocksize">blockSize</a> : int
  type <a href="#type-context">context</a>
  val <a href="#val-init">init</a> : {<a href="#fld-init.outlen">outLen</a> : int, <a href="#fld-init.key">key</a> : Word8Vector.vector} -&gt; context
  val <a href="#val-update">update</a> : context * Word8Vector.vector -&gt; context
  val <a href="#val-updateslice">updateSlice</a> : context * Word8VectorSlice.slice -&gt; context
  val <a href="#val-updatestring">updateString</a> : context * string -&gt; context
  val <a href="#val-finish">finish</a> : context -&gt; Word8Vector.vector
  val <a href="#val-finishhex">finishHex</a> : context -&gt; string
  val <a href="#val-digest">digest</a> : {<a href="#fld-digest.outlen">outLen</a> : int, <a href="#fld-digest.key">key</a> : Word8Vector.vector, <a href="#fld-digest.data">data</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-digesthex">digestHex</a> : {<a href="#fld-digesthex.outlen">outLen</a> : int, <a href="#fld-digesthex.key">key</a> : Word8Vector.vector, <a href="#fld-digesthex.data">data</a> : Word8Vector.vector} -&gt; string
  val <a href="#val-verify">verify</a> : {<a href="#fld-verify.outlen">outLen</a> : int, <a href="#fld-verify.key">key</a> : Word8Vector.vector, <a href="#fld-verify.data">data</a> : Word8Vector.vector, <a href="#fld-verify.tag">tag</a> : Word8Vector.vector} -&gt; bool
end
</pre>

### <a name="val-name"></a>`name`

```sml
val name : string
```

Standard algorithm name (`"BLAKE2b"` or `"BLAKE2s"`).

### <a name="val-maxoutlen"></a>`maxOutLen`

```sml
val maxOutLen : int
```

Maximum digest size in bytes (`64` for BLAKE2b, `32` for BLAKE2s).

### <a name="val-maxkeylen"></a>`maxKeyLen`

```sml
val maxKeyLen : int
```

Maximum key length in bytes (`64` for BLAKE2b, `32` for BLAKE2s).

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : int
```

Compression block size in bytes (`128` for BLAKE2b, `64` for BLAKE2s).

### <a name="type-context"></a>`context`

```sml
type context
```

Immutable running BLAKE2 context.

### <a name="val-init"></a>`init`

```sml
val init : {outLen : int, key : Word8Vector.vector} -> context
```

`init {outLen, key}` initializes a BLAKE2 context producing `outLen` bytes with optional `key`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `outLen` or `key` length is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.outlen"></a>`outLen` | `int` |  |
| <a name="fld-init.key"></a>`key` | `Word8Vector.vector` |  |

### <a name="val-update"></a>`update`

```sml
val update : context * Word8Vector.vector -> context
```

`update (c, v)` absorbs byte vector `v` into `c`.

### <a name="val-updateslice"></a>`updateSlice`

```sml
val updateSlice : context * Word8VectorSlice.slice -> context
```

`updateSlice (c, sl)` absorbs slice `sl` into `c`.

### <a name="val-updatestring"></a>`updateString`

```sml
val updateString : context * string -> context
```

`updateString (c, s)` absorbs raw string bytes `s` into `c`.

### <a name="val-finish"></a>`finish`

```sml
val finish : context -> Word8Vector.vector
```

`finish c` finalizes `c` and returns the `outLen`\-byte digest vector.

### <a name="val-finishhex"></a>`finishHex`

```sml
val finishHex : context -> string
```

`finishHex c` finalizes `c` and returns the digest as lowercase hex.

### <a name="val-digest"></a>`digest`

```sml
val digest : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
```

`digest {outLen, key, data}` computes the BLAKE2 digest or keyed MAC in one shot.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `outLen` or `key` length is out of range.

**Example** `Word8Vector.length (Blake2b.digest {outLen = 32, key = Word8Vector.fromList [], data = Word8Vector.fromList []}) = 32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-digest.outlen"></a>`outLen` | `int` |  |
| <a name="fld-digest.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-digest.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-digesthex"></a>`digestHex`

```sml
val digestHex : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> string
```

`digestHex {outLen, key, data}` computes the BLAKE2 digest as lowercase hex.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `outLen` or `key` length is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-digesthex.outlen"></a>`outLen` | `int` |  |
| <a name="fld-digesthex.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-digesthex.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-verify"></a>`verify`

```sml
val verify : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector, tag : Word8Vector.vector} -> bool
```

`verify {outLen, key, data, tag}` tests in constant time whether `tag` equals `digest {outLen = outLen, key = key, data = data}`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `outLen` or `key` length is out of range.

**Example** `Blake2b.verify {outLen = 32, key = Byte.stringToBytes "k", data = Byte.stringToBytes "m", tag = Blake2b.digest {outLen = 32, key = Byte.stringToBytes "k", data = Byte.stringToBytes "m"}}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify.outlen"></a>`outLen` | `int` |  |
| <a name="fld-verify.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-verify.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-verify.tag"></a>`tag` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/digest/blake2\_sig.sml; do not edit.</sub>
