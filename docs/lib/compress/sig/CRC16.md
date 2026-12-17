# signature CRC16

[Compression](../README.md) &rsaquo; Compression &rsaquo; **CRC16**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compress/crc16\_sig.sml](../../../../lib/compress/crc16_sig.sml) |

## Synopsis

```sml
signature CRC16
structure Crc16 :> CRC16
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Crc16`](../str/Crc16.md) | 16-bit CRC-16-IBM/ARC (0xA001 reflected) and CRC-16-CCITT (0x1021 MSB-first) checksums (docs/plans/lib/lha.md, M1). | [lib/compress/crc16.sml](../../../../lib/compress/crc16.sml) |

16-bit cyclic redundancy checks: CRC-16-IBM / ARC (reflected polynomial
0xA001, init 0x0000, used by LHA / LHarc / LArc / PMarc) and CRC-16-CCITT
(MSB-first polynomial 0x1021, XMODEM).

## Contents

[CRC-16-IBM / ARC (poly 0xA001 reflected, init 0x0000, Check = 0xBB3D)](#crc-16-ibm--arc-poly-0xa001-reflected-init-0x0000-check--0xbb3d) &middot;
[CRC-16-CCITT (poly 0x1021 MSB-first, XMODEM Check = 0x31C3)](#crc-16-ccitt-poly-0x1021-msb-first-xmodem-check--0x31c3) &middot;
[CRC-16-BUYPASS / UMTS / FLAC (poly 0x8005 MSB-first, init 0x0000, Check = 0xFEE8)](#crc-16-buypass--umts--flac-poly-0x8005-msb-first-init-0x0000-check--0xfee8)

## Interface

<pre>
signature CRC16 =
sig
  val <a href="#val-ibminit">ibmInit</a> : Word32.word
  val <a href="#val-ibmupdatebyte">ibmUpdateByte</a> : Word32.word * Word8.word -&gt; Word32.word
  val <a href="#val-ibmupdateslice">ibmUpdateSlice</a> : Word32.word * Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-ibmupdate">ibmUpdate</a> : Word32.word * Word8Vector.vector -&gt; Word32.word
  val <a href="#val-ibmupdatearrayslice">ibmUpdateArraySlice</a> : Word32.word * Word8ArraySlice.slice -&gt; Word32.word
  val <a href="#val-ibmcompute">ibmCompute</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-ibmcomputeslice">ibmComputeSlice</a> : Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-ibmcomputestring">ibmComputeString</a> : string -&gt; Word32.word
  val <a href="#val-ccittinit">ccittInit</a> : Word32.word
  val <a href="#val-ccittupdatebyte">ccittUpdateByte</a> : Word32.word * Word8.word -&gt; Word32.word
  val <a href="#val-ccittupdateslice">ccittUpdateSlice</a> : Word32.word * Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-ccittupdatearrayslice">ccittUpdateArraySlice</a> : Word32.word * Word8ArraySlice.slice -&gt; Word32.word
  val <a href="#val-ccittcompute">ccittCompute</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-buypassinit">buypassInit</a> : Word32.word
  val <a href="#val-buypassupdatebyte">buypassUpdateByte</a> : Word32.word * Word8.word -&gt; Word32.word
  val <a href="#val-buypassupdateslice">buypassUpdateSlice</a> : Word32.word * Word8VectorSlice.slice -&gt; Word32.word
  val <a href="#val-buypassupdate">buypassUpdate</a> : Word32.word * Word8Vector.vector -&gt; Word32.word
  val <a href="#val-buypasscompute">buypassCompute</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-buypasscomputeslice">buypassComputeSlice</a> : Word8VectorSlice.slice -&gt; Word32.word
end
</pre>

## CRC-16-IBM / ARC (poly 0xA001 reflected, init 0x0000, Check = 0xBB3D)

### <a name="val-ibminit"></a>`ibmInit`

```sml
val ibmInit : Word32.word
```

Initial running CRC-16-IBM state (`0wx0000`).

### <a name="val-ibmupdatebyte"></a>`ibmUpdateByte`

```sml
val ibmUpdateByte : Word32.word * Word8.word -> Word32.word
```

`ibmUpdateByte (crc, b)` advances running CRC-16-IBM state `crc` by byte `b`.

### <a name="val-ibmupdateslice"></a>`ibmUpdateSlice`

```sml
val ibmUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
```

`ibmUpdateSlice (crc, sl)` advances running CRC-16-IBM state `crc` over `sl`.

### <a name="val-ibmupdate"></a>`ibmUpdate`

```sml
val ibmUpdate : Word32.word * Word8Vector.vector -> Word32.word
```

`ibmUpdate (crc, v)` advances running CRC-16-IBM state `crc` over `v`.

### <a name="val-ibmupdatearrayslice"></a>`ibmUpdateArraySlice`

```sml
val ibmUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word
```

`ibmUpdateArraySlice (crc, sl)` advances running CRC-16-IBM state `crc` over mutable slice `sl`.

### <a name="val-ibmcompute"></a>`ibmCompute`

```sml
val ibmCompute : Word8Vector.vector -> Word32.word
```

`ibmCompute v` computes the 16-bit CRC-16-IBM checksum of `v` (`0x0000..0xFFFF`).

**Example** `ibmCompute (Byte.stringToBytes "123456789") = 0wxBB3D`

### <a name="val-ibmcomputeslice"></a>`ibmComputeSlice`

```sml
val ibmComputeSlice : Word8VectorSlice.slice -> Word32.word
```

`ibmComputeSlice sl` computes the 16-bit CRC-16-IBM checksum of slice `sl`.

### <a name="val-ibmcomputestring"></a>`ibmComputeString`

```sml
val ibmComputeString : string -> Word32.word
```

`ibmComputeString s` computes the 16-bit CRC-16-IBM checksum of raw bytes of `s`.

**Example** `ibmComputeString "123456789" = 0wxBB3D`

## CRC-16-CCITT (poly 0x1021 MSB-first, XMODEM Check = 0x31C3)

### <a name="val-ccittinit"></a>`ccittInit`

```sml
val ccittInit : Word32.word
```

Initial running CRC-16-CCITT/XMODEM state (`0wx0000`).

### <a name="val-ccittupdatebyte"></a>`ccittUpdateByte`

```sml
val ccittUpdateByte : Word32.word * Word8.word -> Word32.word
```

`ccittUpdateByte (crc, b)` advances running CRC-16-CCITT state `crc` by byte `b`.

### <a name="val-ccittupdateslice"></a>`ccittUpdateSlice`

```sml
val ccittUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
```

`ccittUpdateSlice (crc, sl)` advances running CRC-16-CCITT state `crc` over `sl`.

### <a name="val-ccittupdatearrayslice"></a>`ccittUpdateArraySlice`

```sml
val ccittUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word
```

`ccittUpdateArraySlice (crc, sl)` advances running CRC-16-CCITT state `crc` over mutable slice `sl`.

### <a name="val-ccittcompute"></a>`ccittCompute`

```sml
val ccittCompute : Word8Vector.vector -> Word32.word
```

`ccittCompute v` computes the 16-bit CRC-16-CCITT/XMODEM checksum of `v`.

**Example** `ccittCompute (Byte.stringToBytes "123456789") = 0wx31C3`

## CRC-16-BUYPASS / UMTS / FLAC (poly 0x8005 MSB-first, init 0x0000, Check = 0xFEE8)

### <a name="val-buypassinit"></a>`buypassInit`

```sml
val buypassInit : Word32.word
```

Initial running CRC-16-BUYPASS/FLAC state (`0wx0000`).

### <a name="val-buypassupdatebyte"></a>`buypassUpdateByte`

```sml
val buypassUpdateByte : Word32.word * Word8.word -> Word32.word
```

`buypassUpdateByte (crc, b)` advances running CRC-16-BUYPASS/FLAC state `crc` by byte `b`.

### <a name="val-buypassupdateslice"></a>`buypassUpdateSlice`

```sml
val buypassUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word
```

`buypassUpdateSlice (crc, sl)` advances running CRC-16-BUYPASS/FLAC state `crc` over `sl`.

### <a name="val-buypassupdate"></a>`buypassUpdate`

```sml
val buypassUpdate : Word32.word * Word8Vector.vector -> Word32.word
```

`buypassUpdate (crc, v)` advances running CRC-16-BUYPASS/FLAC state `crc` over `v`.

### <a name="val-buypasscompute"></a>`buypassCompute`

```sml
val buypassCompute : Word8Vector.vector -> Word32.word
```

`buypassCompute v` computes the 16-bit CRC-16-BUYPASS/FLAC checksum of `v`.

**Example** `buypassCompute (Byte.stringToBytes "123456789") = 0wxFEE8`

### <a name="val-buypasscomputeslice"></a>`buypassComputeSlice`

```sml
val buypassComputeSlice : Word8VectorSlice.slice -> Word32.word
```

`buypassComputeSlice sl` computes the 16-bit CRC-16-BUYPASS/FLAC checksum of slice `sl`.

---

<sub>Generated by runedoc from lib/compress/crc16\_sig.sml; do not edit.</sub>
