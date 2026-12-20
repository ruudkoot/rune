# signature CHECKSUM

[Checksums](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **CHECKSUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 10 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/checksum/checksum\_sig.sml](../../../../lib/checksum/checksum_sig.sml) |

## Synopsis

```sml
signature CHECKSUM
structure Adler32 :> CHECKSUM where type value = Word32.word
structure Crc16Buypass :> CHECKSUM where type value = Word32.word
structure Crc16Ccitt :> CHECKSUM where type value = Word32.word
structure Crc16Ibm :> CHECKSUM where type value = Word32.word
structure Crc32Bzip2 :> CHECKSUM where type value = Word32.word
structure Crc32Ogg :> CHECKSUM where type value = Word32.word
structure Crc64Xz :> CHECKSUM where type value = Word64.word
structure Crc8 :> CHECKSUM where type value = Word8.word
structure Fnv1a32 :> CHECKSUM where type value = Word32.word
structure Fnv1a64 :> CHECKSUM where type value = Word64.word
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Adler32`](../str/Adler32.md) |  | [lib/checksum/adler32.sml](../../../../lib/checksum/adler32.sml) |
| [`Crc16Buypass`](../str/Crc16Buypass.md) |  | [lib/checksum/crc16.sml](../../../../lib/checksum/crc16.sml) |
| [`Crc16Ccitt`](../str/Crc16Ccitt.md) |  | [lib/checksum/crc16.sml](../../../../lib/checksum/crc16.sml) |
| [`Crc16Ibm`](../str/Crc16Ibm.md) |  | [lib/checksum/crc16.sml](../../../../lib/checksum/crc16.sml) |
| [`Crc32Bzip2`](../str/Crc32Bzip2.md) |  | [lib/checksum/crc32.sml](../../../../lib/checksum/crc32.sml) |
| [`Crc32Ogg`](../str/Crc32Ogg.md) |  | [lib/checksum/crc32.sml](../../../../lib/checksum/crc32.sml) |
| [`Crc64Xz`](../str/Crc64Xz.md) |  | [lib/checksum/crc64.sml](../../../../lib/checksum/crc64.sml) |
| [`Crc8`](../str/Crc8.md) |  | [lib/checksum/crc8.sml](../../../../lib/checksum/crc8.sml) |
| [`Fnv1a32`](../str/Fnv1a32.md) |  | [lib/checksum/fnv1a.sml](../../../../lib/checksum/fnv1a.sml) |
| [`Fnv1a64`](../str/Fnv1a64.md) |  | [lib/checksum/fnv1a.sml](../../../../lib/checksum/fnv1a.sml) |

Uniform incremental and one-shot byte checksum interface.

Implemented by [`Crc8`](../str/Crc8.md), [`Crc16Ibm`](../str/Crc16Ibm.md), [`Crc16Ccitt`](../str/Crc16Ccitt.md), [`Crc16Buypass`](../str/Crc16Buypass.md), [`Crc32`](../str/Crc32.md),
[`Crc32Ogg`](../str/Crc32Ogg.md), [`Crc32Bzip2`](../str/Crc32Bzip2.md), [`Crc64Xz`](../str/Crc64Xz.md), [`Adler32`](../str/Adler32.md), [`Fnv1a32`](../str/Fnv1a32.md), and [`Fnv1a64`](../str/Fnv1a64.md).

## Interface

<pre>
signature CHECKSUM =
sig
  eqtype <a href="#type-value">value</a>
  val <a href="#val-init">init</a> : value
  val <a href="#val-updatebyte">updateByte</a> : value * Word8.word -&gt; value
  val <a href="#val-updateslice">updateSlice</a> : value * Word8VectorSlice.slice -&gt; value
  val <a href="#val-update">update</a> : value * Word8Vector.vector -&gt; value
  val <a href="#val-updatearrayslice">updateArraySlice</a> : value * Word8ArraySlice.slice -&gt; value
  val <a href="#val-finish">finish</a> : value -&gt; value
  val <a href="#val-compute">compute</a> : Word8Vector.vector -&gt; value
  val <a href="#val-computeslice">computeSlice</a> : Word8VectorSlice.slice -&gt; value
  val <a href="#val-computestring">computeString</a> : string -&gt; value
end
</pre>

### <a name="type-value"></a>`value`

```sml
eqtype value
```

Checksum state and output word type ([`Word8.word`](../../basis/sig/WORD.md#type-word), [`Word32.word`](../../basis/sig/WORD.md#type-word), or [`Word64.word`](../../basis/sig/WORD.md#type-word)).

### <a name="val-init"></a>`init`

```sml
val init : value
```

Initial running checksum state before any bytes are incorporated.

### <a name="val-updatebyte"></a>`updateByte`

```sml
val updateByte : value * Word8.word -> value
```

`updateByte (st, b)` advances running checksum state `st` by byte `b`.

### <a name="val-updateslice"></a>`updateSlice`

```sml
val updateSlice : value * Word8VectorSlice.slice -> value
```

`updateSlice (st, sl)` advances running checksum state `st` over immutable slice `sl`.

### <a name="val-update"></a>`update`

```sml
val update : value * Word8Vector.vector -> value
```

`update (st, v)` advances running checksum state `st` over byte vector `v`.

### <a name="val-updatearrayslice"></a>`updateArraySlice`

```sml
val updateArraySlice : value * Word8ArraySlice.slice -> value
```

`updateArraySlice (st, sl)` advances running checksum state `st` over mutable slice `sl`.

### <a name="val-finish"></a>`finish`

```sml
val finish : value -> value
```

`finish st` finalizes running checksum state `st` (identity when no final XOR applies).

**Example** `Crc32.finish (Crc32.update (Crc32.init, Byte.stringToBytes "123456789")) = 0wxCBF43926`

### <a name="val-compute"></a>`compute`

```sml
val compute : Word8Vector.vector -> value
```

`compute v` computes the checksum of byte vector `v`.

**Example** `Crc8.compute (Byte.stringToBytes "123456789") = 0wxF4`

### <a name="val-computeslice"></a>`computeSlice`

```sml
val computeSlice : Word8VectorSlice.slice -> value
```

`computeSlice sl` computes the checksum of slice `sl` without copying.

### <a name="val-computestring"></a>`computeString`

```sml
val computeString : string -> value
```

`computeString s` computes the checksum of the raw bytes of string `s`.

**Example** `Adler32.computeString "Wikipedia" = 0wx11E60398`

---

<sub>Generated by runedoc from lib/checksum/checksum\_sig.sml; do not edit.</sub>
