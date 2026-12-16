# signature CRC32

[Compression](../README.md) &rsaquo; Compression &rsaquo; **CRC32**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compress/crc32\_sig.sml](../../../../lib/compress/crc32_sig.sml) |

## Synopsis

```sml
signature CRC32
structure Crc32 : CRC32
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Crc32`](../str/Crc32.md) | IEEE 802.3 CRC-32 (RFC 1952): reflected polynomial 0xEDB88320 with a 256-entry lookup table. | [lib/compress/crc32.sml](../../../../lib/compress/crc32.sml) |

IEEE 802.3 CRC-32 checksum (RFC 1952, reflected polynomial 0xEDB88320).

Incremental state starts at [`init`](#val-init), incorporates bytes via [`updateByte`](#val-updatebyte),
[`updateSlice`](#val-updateslice), or [`update`](#val-update), and is finalised by [`finish`](#val-finish). Whole-buffer
convenience functions [`compute`](#val-compute) and [`computeString`](#val-computestring) run the full sequence.

## Contents

[RFC 3533 Ogg CRC-32 (poly 0x04C11DB7 MSB-first, init 0x00000000, no final XOR)](#rfc-3533-ogg-crc-32-poly-0x04c11db7-msb-first-init-0x00000000-no-final-xor)

## Interface

<pre>
signature CRC32 =
sig
  val <a href="#val-init">init</a> : Word32.word
  val <a href="#val-updatebyte">updateByte</a> : Word32.word * Word8.word -&gt; Word32.word
  val <a href="#val-updateslice">updateSlice</a> : Word32.word * Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-update">update</a> : Word32.word * Word8Vector.vector -&gt; Word32.word
  val <a href="#val-updatearrayslice">updateArraySlice</a> : Word32.word * Word8ArraySlice.slice -&gt; Word32.word
  val <a href="#val-finish">finish</a> : Word32.word -&gt; Word32.word
  val <a href="#val-compute">compute</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-computeslice">computeSlice</a> : Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-computestring">computeString</a> : string -&gt; Word32.word
  val <a href="#val-combine">combine</a> : Word32.word * Word32.word * IntInf.int -&gt; Word32.word
  val <a href="#val-ogginit">oggInit</a> : Word32.word
  val <a href="#val-oggupdatebyte">oggUpdateByte</a> : Word32.word * Word8.word -&gt; Word32.word
  val <a href="#val-oggupdateslice">oggUpdateSlice</a> : Word32.word * Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-oggupdate">oggUpdate</a> : Word32.word * Word8Vector.vector -&gt; Word32.word
  val <a href="#val-oggcompute">oggCompute</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-oggcomputeslice">oggComputeSlice</a> : Word8VectorSlice.slice -&gt; Word32.word
end
</pre>

### <a name="val-init"></a>`init`

```sml
val init : Word32.word
```

Initial running CRC-32 state (`0wxFFFFFFFF`) before any bytes are read.

### <a name="val-updatebyte"></a>`updateByte`

```sml
val updateByte : Word32.word * Word8.word -> Word32.word
```

`updateByte (crc, b)` advances running CRC-32 state `crc` by byte `b`.

### <a name="val-updateslice"></a>`updateSlice`

```sml
val updateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
```

`updateSlice (crc, sl)` advances running CRC-32 state `crc` over `sl`.

### <a name="val-update"></a>`update`

```sml
val update : Word32.word * Word8Vector.vector -> Word32.word
```

`update (crc, v)` advances running CRC-32 state `crc` over vector `v`.

### <a name="val-updatearrayslice"></a>`updateArraySlice`

```sml
val updateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word
```

`updateArraySlice (crc, sl)` advances running CRC-32 state `crc` over mutable slice `sl`.

### <a name="val-finish"></a>`finish`

```sml
val finish : Word32.word -> Word32.word
```

`finish crc` finalises running CRC-32 state `crc` by XOR with 0xFFFFFFFF.

**Example** `finish (update (init, Byte.stringToBytes "123456789")) = 0wxCBF43926`

### <a name="val-compute"></a>`compute`

```sml
val compute : Word8Vector.vector -> Word32.word
```

`compute v` is the IEEE 802.3 CRC-32 checksum of byte vector `v`.

**Example** `compute (Byte.stringToBytes "") = 0wx00000000`

### <a name="val-computeslice"></a>`computeSlice`

```sml
val computeSlice : Word8VectorSlice.slice -> Word32.word
```

`computeSlice sl` is the IEEE 802.3 CRC-32 checksum of slice `sl` without copying.

**Example** `computeSlice (Word8VectorSlice.full (Byte.stringToBytes "123456789")) = 0wxCBF43926`

### <a name="val-computestring"></a>`computeString`

```sml
val computeString : string -> Word32.word
```

`computeString s` is the IEEE 802.3 CRC-32 checksum of raw bytes of `s`.

**Example** `computeString "123456789" = 0wxCBF43926`

### <a name="val-combine"></a>`combine`

```sml
val combine : Word32.word * Word32.word * IntInf.int -> Word32.word
```

`combine (crc1, crc2, len2)` is the CRC-32 of `v1 ^ v2` given `crc1 = compute v1`, `crc2 = compute v2`, and `len2 = length v2`.

Runs in O(log len2) using GF(2) operator matrix squaring over arbitrary
non-negative [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) lengths (supporting ZIP64 streams \> 4 GiB).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `len2 < 0`.

**Example** `combine (computeString "1234", computeString "56789", IntInf.fromInt 5) = computeString "123456789"`

## RFC 3533 Ogg CRC-32 (poly 0x04C11DB7 MSB-first, init 0x00000000, no final XOR)

### <a name="val-ogginit"></a>`oggInit`

```sml
val oggInit : Word32.word
```

Initial running Ogg CRC-32 state (`0wx00000000`).

### <a name="val-oggupdatebyte"></a>`oggUpdateByte`

```sml
val oggUpdateByte : Word32.word * Word8.word -> Word32.word
```

`oggUpdateByte (crc, b)` advances running Ogg CRC-32 state `crc` by byte `b`.

### <a name="val-oggupdateslice"></a>`oggUpdateSlice`

```sml
val oggUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
```

`oggUpdateSlice (crc, sl)` advances running Ogg CRC-32 state `crc` over `sl`.

### <a name="val-oggupdate"></a>`oggUpdate`

```sml
val oggUpdate : Word32.word * Word8Vector.vector -> Word32.word
```

`oggUpdate (crc, v)` advances running Ogg CRC-32 state `crc` over `v`.

### <a name="val-oggcompute"></a>`oggCompute`

```sml
val oggCompute : Word8Vector.vector -> Word32.word
```

`oggCompute v` computes the RFC 3533 Ogg CRC-32 checksum of `v`.

**Example** `oggCompute (Byte.stringToBytes "123456789") = 0wx89A1897F`

### <a name="val-oggcomputeslice"></a>`oggComputeSlice`

```sml
val oggComputeSlice : Word8VectorSlice.slice -> Word32.word
```

`oggComputeSlice sl` computes the RFC 3533 Ogg CRC-32 checksum of slice `sl`.

---

<sub>Generated by runedoc from lib/compress/crc32\_sig.sml; do not edit.</sub>
