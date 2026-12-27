# signature HMAC

[Digests](../README.md) &rsaquo; Cryptography and digests &rsaquo; **HMAC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 9 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/digest/hmac\_sig.sml](../../../../lib/digest/hmac_sig.sml) |

## Synopsis

```sml
signature HMAC
functor HmacFn (...) :> HMAC
structure HmacMd5 : HMAC
structure HmacSha1 : HMAC
structure HmacSha224 : HMAC
structure HmacSha256 : HMAC
structure HmacSha384 : HMAC
structure HmacSha3_256 : HMAC
structure HmacSha3_512 : HMAC
structure HmacSha512 : HMAC
```

| Implementation |  | Source |
| --- | --- | --- |
| `HmacFn` | HmacFn: HMAC over a hash function; HmacSha256 and HmacMd5 instantiate it. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacMd5`](../str/HmacMd5.md) | HmacMd5: HMAC-MD5, the code RFC 2104 and RFC 2202's vectors check. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha1`](../str/HmacSha1.md) | HmacSha1: HMAC-SHA-1, the code RFC 2202's vectors check. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha224`](../str/HmacSha224.md) | HmacSha224: HMAC-SHA-224. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha256`](../str/HmacSha256.md) | HmacSha256: HMAC-SHA-256, the code RFC 4231's vectors check. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha384`](../str/HmacSha384.md) | HmacSha384: HMAC-SHA-384, the code RFC 4231's vectors check. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha3_256`](../str/HmacSha3_256.md) | HmacSha3\_256: HMAC-SHA3-256. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha3_512`](../str/HmacSha3_512.md) | HmacSha3\_512: HMAC-SHA3-512. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |
| [`HmacSha512`](../str/HmacSha512.md) | HmacSha512: HMAC-SHA-512, the code RFC 4231's vectors check. | [lib/digest/hmac\_fn.sml](../../../../lib/digest/hmac_fn.sml) |

Harmonized [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector)\-primary streaming HMAC interface.

## Interface

<pre>
signature HMAC =
sig
  type <a href="#type-context">context</a>
  val <a href="#val-size">size</a> : int
  val <a href="#val-init">init</a> : Word8Vector.vector -&gt; context
  val <a href="#val-update">update</a> : context * Word8Vector.vector -&gt; context
  val <a href="#val-updateslice">updateSlice</a> : context * Word8VectorSlice.slice -&gt; context
  val <a href="#val-updatestring">updateString</a> : context * string -&gt; context
  val <a href="#val-finish">finish</a> : context -&gt; Word8Vector.vector
  val <a href="#val-finishhex">finishHex</a> : context -&gt; string
  val <a href="#val-mac">mac</a> : {<a href="#fld-mac.key">key</a> : Word8Vector.vector, <a href="#fld-mac.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-macparts">macParts</a> : {<a href="#fld-macparts.key">key</a> : Word8Vector.vector, <a href="#fld-macparts.parts">parts</a> : Word8Vector.vector list} -&gt; Word8Vector.vector
  val <a href="#val-machex">macHex</a> : {<a href="#fld-machex.key">key</a> : Word8Vector.vector, <a href="#fld-machex.message">message</a> : Word8Vector.vector} -&gt; string
  val <a href="#val-macstring">macString</a> : {<a href="#fld-macstring.key">key</a> : string, <a href="#fld-macstring.message">message</a> : string} -&gt; Word8Vector.vector
  val <a href="#val-verify">verify</a> : {<a href="#fld-verify.key">key</a> : Word8Vector.vector, <a href="#fld-verify.message">message</a> : Word8Vector.vector, <a href="#fld-verify.tag">tag</a> : Word8Vector.vector} -&gt; bool
end
</pre>

### <a name="type-context"></a>`context`

```sml
type context
```

Immutable running HMAC context.

### <a name="val-size"></a>`size`

```sml
val size : int
```

Output MAC length in bytes.

### <a name="val-init"></a>`init`

```sml
val init : Word8Vector.vector -> context
```

`init key` initializes a streaming HMAC context keyed by `key`.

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

`finish c` returns the finalized [`size`](#val-size)\-byte MAC vector.

### <a name="val-finishhex"></a>`finishHex`

```sml
val finishHex : context -> string
```

`finishHex c` returns the finalized MAC as lowercase hex.

### <a name="val-mac"></a>`mac`

```sml
val mac : {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector
```

`mac {key, message}` computes the raw [`size`](#val-size)\-byte MAC of `message` under `key`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mac.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-mac.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-macparts"></a>`macParts`

```sml
val macParts : {key : Word8Vector.vector, parts : Word8Vector.vector list} -> Word8Vector.vector
```

`macParts {key, parts}` computes the MAC over the concatenation of `parts` without copying.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macparts.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-macparts.parts"></a>`parts` | `Word8Vector.vector list` |  |

### <a name="val-machex"></a>`macHex`

```sml
val macHex : {key : Word8Vector.vector, message : Word8Vector.vector} -> string
```

`macHex {key, message}` computes the MAC and encodes it as lowercase hex.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-machex.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-machex.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-macstring"></a>`macString`

```sml
val macString : {key : string, message : string} -> Word8Vector.vector
```

`macString {key, message}` computes the raw MAC over string inputs and returns raw bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macstring.key"></a>`key` | `string` |  |
| <a name="fld-macstring.message"></a>`message` | `string` |  |

### <a name="val-verify"></a>`verify`

```sml
val verify : {key : Word8Vector.vector, message : Word8Vector.vector, tag : Word8Vector.vector} -> bool
```

`verify {key, message, tag}` tests in constant time whether `tag` equals `mac {key = key, message = message}`.

**Example** `HmacSha256.verify {key = Byte.stringToBytes "k", message = Byte.stringToBytes "m", tag = HmacSha256.mac {key = Byte.stringToBytes "k", message = Byte.stringToBytes "m"}}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verify.key"></a>`key` | `Word8Vector.vector` |  |
| <a name="fld-verify.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-verify.tag"></a>`tag` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/digest/hmac\_sig.sml; do not edit.</sub>
