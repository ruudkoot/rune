# signature BINARY

[Binary](../README.md) &rsaquo; Data structures and binary &rsaquo; **BINARY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/binary/binary\_sig.sml](../../../../lib/binary/binary_sig.sml) |

## Synopsis

```sml
signature BINARY
structure Binary :> BINARY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Binary`](../str/Binary.md) | Binary: portable big-endian and little-endian integer codecs, byte swaps, and 256-byte LUT bit reversal. | [lib/binary/binary.sml](../../../../lib/binary/binary.sml) |

Portable big-endian and little-endian binary integer codecs, byte swaps, and bit reversal.

## Contents

[Big-Endian Base-128 VLQ &amp; FourCC Helpers](#big-endian-base-128-vlq--fourcc-helpers)

## Interface

<pre>
signature BINARY =
sig
  datatype <a href="#type-order">order</a> = <a href="#con-bigendian">BigEndian</a> | <a href="#con-littleendian">LittleEndian</a>
  val <a href="#val-getu8">getU8</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-geti8">getI8</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-getu16be">getU16BE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-getu16le">getU16LE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-geti16be">getI16BE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-geti16le">getI16LE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-getu24be">getU24BE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-getu24le">getU24LE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-geti24be">getI24BE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-geti24le">getI24LE</a> : Word8Vector.vector * int -&gt; int
  val <a href="#val-getu32be">getU32BE</a> : Word8Vector.vector * int -&gt; Word32.word
  val <a href="#val-getu32le">getU32LE</a> : Word8Vector.vector * int -&gt; Word32.word
  val <a href="#val-geti32be">getI32BE</a> : Word8Vector.vector * int -&gt; Int32.int
  val <a href="#val-geti32le">getI32LE</a> : Word8Vector.vector * int -&gt; Int32.int
  val <a href="#val-getu64be">getU64BE</a> : Word8Vector.vector * int -&gt; IntInf.int
  val <a href="#val-getu64le">getU64LE</a> : Word8Vector.vector * int -&gt; IntInf.int
  val <a href="#val-geti64be">getI64BE</a> : Word8Vector.vector * int -&gt; IntInf.int
  val <a href="#val-geti64le">getI64LE</a> : Word8Vector.vector * int -&gt; IntInf.int
  val <a href="#val-getu16">getU16</a> : order -&gt; Word8Vector.vector * int -&gt; int
  val <a href="#val-geti16">getI16</a> : order -&gt; Word8Vector.vector * int -&gt; int
  val <a href="#val-getu32">getU32</a> : order -&gt; Word8Vector.vector * int -&gt; Word32.word
  val <a href="#val-geti32">getI32</a> : order -&gt; Word8Vector.vector * int -&gt; Int32.int
  val <a href="#val-getu64">getU64</a> : order -&gt; Word8Vector.vector * int -&gt; IntInf.int
  val <a href="#val-setu16be">setU16BE</a> : Word8Array.array * int * int -&gt; unit
  val <a href="#val-setu16le">setU16LE</a> : Word8Array.array * int * int -&gt; unit
  val <a href="#val-setu24be">setU24BE</a> : Word8Array.array * int * int -&gt; unit
  val <a href="#val-setu24le">setU24LE</a> : Word8Array.array * int * int -&gt; unit
  val <a href="#val-setu32be">setU32BE</a> : Word8Array.array * int * Word32.word -&gt; unit
  val <a href="#val-setu32le">setU32LE</a> : Word8Array.array * int * Word32.word -&gt; unit
  val <a href="#val-setu64be">setU64BE</a> : Word8Array.array * int * IntInf.int -&gt; unit
  val <a href="#val-setu64le">setU64LE</a> : Word8Array.array * int * IntInf.int -&gt; unit
  val <a href="#val-setu16">setU16</a> : order -&gt; Word8Array.array * int * int -&gt; unit
  val <a href="#val-setu32">setU32</a> : order -&gt; Word8Array.array * int * Word32.word -&gt; unit
  val <a href="#val-setu64">setU64</a> : order -&gt; Word8Array.array * int * IntInf.int -&gt; unit
  val <a href="#val-u32toint">u32ToInt</a> : Word32.word -&gt; int option
  val <a href="#val-word32toint32">word32ToInt32</a> : Word32.word -&gt; Int32.int
  val <a href="#val-int32toword32">int32ToWord32</a> : Int32.int -&gt; Word32.word
  val <a href="#val-word32toreal">word32ToReal</a> : Word32.word -&gt; real
  val <a href="#val-swap16">swap16</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-swap24">swap24</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-swap32">swap32</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-reversebitsbyte">reverseBitsByte</a> : Word8.word -&gt; Word8.word
  val <a href="#val-reversebitsvec">reverseBitsVec</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-vlqbelength">vlqBELength</a> : IntInf.int -&gt; int
  val <a href="#val-getvlqbe">getVlqBE</a> : {<a href="#fld-getvlqbe.maxbytes">maxBytes</a> : int, <a href="#fld-getvlqbe.allownonminimal">allowNonMinimal</a> : bool} -&gt; Word8Vector.vector * int -&gt; (IntInf.int * int) option
  val <a href="#val-fourcc">fourcc</a> : Word8Vector.vector * int -&gt; string
end
</pre>

### <a name="type-order"></a>`order`

```sml
datatype order = BigEndian | LittleEndian
```

Byte order for multi-byte integer codecs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bigendian"></a>`BigEndian` |  |  |
| <a name="con-littleendian"></a>`LittleEndian` |  |  |

### <a name="val-getu8"></a>`getU8`

```sml
val getU8 : Word8Vector.vector * int -> int
```

`getU8 (v, i)` reads unsigned 8-bit integer at byte offset `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i` is out of bounds.

### <a name="val-geti8"></a>`getI8`

```sml
val getI8 : Word8Vector.vector * int -> int
```

`getI8 (v, i)` reads two's-complement signed 8-bit integer (`~128..127`) at offset `i`.

### <a name="val-getu16be"></a>`getU16BE`

```sml
val getU16BE : Word8Vector.vector * int -> int
```

`getU16BE (v, i)` reads unsigned 16-bit big-endian integer at offset `i`.

**Example** `Binary.getU16BE (Word8Vector.fromList [0wx12, 0wx34], 0) = 0x1234`

### <a name="val-getu16le"></a>`getU16LE`

```sml
val getU16LE : Word8Vector.vector * int -> int
```

`getU16LE (v, i)` reads unsigned 16-bit little-endian integer at offset `i`.

### <a name="val-geti16be"></a>`getI16BE`

```sml
val getI16BE : Word8Vector.vector * int -> int
```

`getI16BE (v, i)` reads signed 16-bit big-endian integer (`~32768..32767`) at offset `i`.

### <a name="val-geti16le"></a>`getI16LE`

```sml
val getI16LE : Word8Vector.vector * int -> int
```

`getI16LE (v, i)` reads signed 16-bit little-endian integer (`~32768..32767`) at offset `i`.

### <a name="val-getu24be"></a>`getU24BE`

```sml
val getU24BE : Word8Vector.vector * int -> int
```

`getU24BE (v, i)` reads unsigned 24-bit big-endian integer at offset `i`.

### <a name="val-getu24le"></a>`getU24LE`

```sml
val getU24LE : Word8Vector.vector * int -> int
```

`getU24LE (v, i)` reads unsigned 24-bit little-endian integer at offset `i`.

**Example** `Binary.getU24LE (Word8Vector.fromList [0wx56, 0wx34, 0wx12], 0) = 0x123456`

### <a name="val-geti24be"></a>`getI24BE`

```sml
val getI24BE : Word8Vector.vector * int -> int
```

`getI24BE (v, i)` reads signed 24-bit big-endian integer (`~8388608..8388607`) at offset `i`.

**Example** `Binary.getI24BE (Word8Vector.fromList [0wxFF, 0wxFF, 0wxFF], 0) = ~1`

### <a name="val-geti24le"></a>`getI24LE`

```sml
val getI24LE : Word8Vector.vector * int -> int
```

`getI24LE (v, i)` reads signed 24-bit little-endian integer (`~8388608..8388607`) at offset `i`.

**Example** `Binary.getI24LE (Word8Vector.fromList [0wx00, 0wx00, 0wx80], 0) = ~8388608`

### <a name="val-getu32be"></a>`getU32BE`

```sml
val getU32BE : Word8Vector.vector * int -> Word32.word
```

`getU32BE (v, i)` reads unsigned 32-bit big-endian word at offset `i`.

### <a name="val-getu32le"></a>`getU32LE`

```sml
val getU32LE : Word8Vector.vector * int -> Word32.word
```

`getU32LE (v, i)` reads unsigned 32-bit little-endian word at offset `i`.

### <a name="val-geti32be"></a>`getI32BE`

```sml
val getI32BE : Word8Vector.vector * int -> Int32.int
```

`getI32BE (v, i)` reads signed 32-bit big-endian [`Int32.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-geti32le"></a>`getI32LE`

```sml
val getI32LE : Word8Vector.vector * int -> Int32.int
```

`getI32LE (v, i)` reads signed 32-bit little-endian [`Int32.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-getu64be"></a>`getU64BE`

```sml
val getU64BE : Word8Vector.vector * int -> IntInf.int
```

`getU64BE (v, i)` reads unsigned 64-bit big-endian [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-getu64le"></a>`getU64LE`

```sml
val getU64LE : Word8Vector.vector * int -> IntInf.int
```

`getU64LE (v, i)` reads unsigned 64-bit little-endian [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-geti64be"></a>`getI64BE`

```sml
val getI64BE : Word8Vector.vector * int -> IntInf.int
```

`getI64BE (v, i)` reads signed 64-bit big-endian [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-geti64le"></a>`getI64LE`

```sml
val getI64LE : Word8Vector.vector * int -> IntInf.int
```

`getI64LE (v, i)` reads signed 64-bit little-endian [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) at offset `i`.

### <a name="val-getu16"></a>`getU16`

```sml
val getU16 : order -> Word8Vector.vector * int -> int
```

`getU16 ord (v, i)` reads unsigned 16-bit integer in byte order `ord`.

### <a name="val-geti16"></a>`getI16`

```sml
val getI16 : order -> Word8Vector.vector * int -> int
```

`getI16 ord (v, i)` reads signed 16-bit integer in byte order `ord`.

### <a name="val-getu32"></a>`getU32`

```sml
val getU32 : order -> Word8Vector.vector * int -> Word32.word
```

`getU32 ord (v, i)` reads unsigned 32-bit word in byte order `ord`.

### <a name="val-geti32"></a>`getI32`

```sml
val getI32 : order -> Word8Vector.vector * int -> Int32.int
```

`getI32 ord (v, i)` reads signed 32-bit integer in byte order `ord`.

### <a name="val-getu64"></a>`getU64`

```sml
val getU64 : order -> Word8Vector.vector * int -> IntInf.int
```

`getU64 ord (v, i)` reads unsigned 64-bit [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) in byte order `ord`.

### <a name="val-setu16be"></a>`setU16BE`

```sml
val setU16BE : Word8Array.array * int * int -> unit
```

`setU16BE (a, i, n)` writes low 16 bits of `n` in big-endian order at `a[i..i+1]`.

### <a name="val-setu16le"></a>`setU16LE`

```sml
val setU16LE : Word8Array.array * int * int -> unit
```

`setU16LE (a, i, n)` writes low 16 bits of `n` in little-endian order at `a[i..i+1]`.

### <a name="val-setu24be"></a>`setU24BE`

```sml
val setU24BE : Word8Array.array * int * int -> unit
```

`setU24BE (a, i, n)` writes low 24 bits of `n` in big-endian order at `a[i..i+2]`.

### <a name="val-setu24le"></a>`setU24LE`

```sml
val setU24LE : Word8Array.array * int * int -> unit
```

`setU24LE (a, i, n)` writes low 24 bits of `n` in little-endian order at `a[i..i+2]`.

### <a name="val-setu32be"></a>`setU32BE`

```sml
val setU32BE : Word8Array.array * int * Word32.word -> unit
```

`setU32BE (a, i, w)` writes 32-bit word `w` in big-endian order at `a[i..i+3]`.

### <a name="val-setu32le"></a>`setU32LE`

```sml
val setU32LE : Word8Array.array * int * Word32.word -> unit
```

`setU32LE (a, i, w)` writes 32-bit word `w` in little-endian order at `a[i..i+3]`.

### <a name="val-setu64be"></a>`setU64BE`

```sml
val setU64BE : Word8Array.array * int * IntInf.int -> unit
```

`setU64BE (a, i, n)` writes low 64 bits of `n` in big-endian order at `a[i..i+7]`.

### <a name="val-setu64le"></a>`setU64LE`

```sml
val setU64LE : Word8Array.array * int * IntInf.int -> unit
```

`setU64LE (a, i, n)` writes low 64 bits of `n` in little-endian order at `a[i..i+7]`.

### <a name="val-setu16"></a>`setU16`

```sml
val setU16 : order -> Word8Array.array * int * int -> unit
```

`setU16 ord (a, i, n)` writes low 16 bits of `n` in byte order `ord`.

### <a name="val-setu32"></a>`setU32`

```sml
val setU32 : order -> Word8Array.array * int * Word32.word -> unit
```

`setU32 ord (a, i, w)` writes 32-bit word `w` in byte order `ord`.

### <a name="val-setu64"></a>`setU64`

```sml
val setU64 : order -> Word8Array.array * int * IntInf.int -> unit
```

`setU64 ord (a, i, n)` writes low 64 bits of `n` in byte order `ord`.

### <a name="val-u32toint"></a>`u32ToInt`

```sml
val u32ToInt : Word32.word -> int option
```

`u32ToInt w` converts `w` to `SOME n` if `w` fits in non-negative [`Int.int`](../../basis/sig/INTEGER.md#type-int), else `NONE`.

### <a name="val-word32toint32"></a>`word32ToInt32`

```sml
val word32ToInt32 : Word32.word -> Int32.int
```

`word32ToInt32 w` reinterprets two's-complement 32-bit word `w` as [`Int32.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-int32toword32"></a>`int32ToWord32`

```sml
val int32ToWord32 : Int32.int -> Word32.word
```

`int32ToWord32 n` reinterprets [`Int32.int`](../../basis/sig/INTEGER.md#type-int) `n` as two's-complement [`Word32.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-word32toreal"></a>`word32ToReal`

```sml
val word32ToReal : Word32.word -> real
```

`word32ToReal w` converts unsigned 32-bit `w` exactly to IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-swap16"></a>`swap16`

```sml
val swap16 : Word8Vector.vector -> Word8Vector.vector
```

`swap16 v` swaps adjacent byte pairs across `v`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `Word8Vector.length v` is odd.

### <a name="val-swap24"></a>`swap24`

```sml
val swap24 : Word8Vector.vector -> Word8Vector.vector
```

`swap24 v` reverses byte order of every 3-byte group in `v`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `Word8Vector.length v` is not a multiple of 3.

**Example** `Binary.swap24 (Word8Vector.fromList [0wx01, 0wx02, 0wx03]) = Word8Vector.fromList [0wx03, 0wx02, 0wx01]`

### <a name="val-swap32"></a>`swap32`

```sml
val swap32 : Word8Vector.vector -> Word8Vector.vector
```

`swap32 v` reverses byte order of every 4-byte group in `v`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `Word8Vector.length v` is not a multiple of 4.

### <a name="val-reversebitsbyte"></a>`reverseBitsByte`

```sml
val reverseBitsByte : Word8.word -> Word8.word
```

`reverseBitsByte b` reverses the 8 bits of `b` via a 256-byte lookup table.

**Example** `Binary.reverseBitsByte 0wx80 = 0wx01`

### <a name="val-reversebitsvec"></a>`reverseBitsVec`

```sml
val reverseBitsVec : Word8Vector.vector -> Word8Vector.vector
```

`reverseBitsVec v` reverses the 8 bits of every byte in `v`.

## Big-Endian Base-128 VLQ &amp; FourCC Helpers

### <a name="val-vlqbelength"></a>`vlqBELength`

```sml
val vlqBELength : IntInf.int -> int
```

`vlqBELength n` returns the canonical encoded byte count of non-negative `n` in big-endian base-128 VLQ (`0x80` continuation bit).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Example** `Binary.vlqBELength (IntInf.fromInt 0) = 1 andalso Binary.vlqBELength (IntInf.fromInt 128) = 2`

### <a name="val-getvlqbe"></a>`getVlqBE`

```sml
val getVlqBE : {maxBytes : int, allowNonMinimal : bool} -> Word8Vector.vector * int -> (IntInf.int * int) option
```

`getVlqBE {maxBytes, allowNonMinimal} (v, i)` decodes a big-endian base-128 VLQ at offset `i`.

Returns `SOME (value, nextOffset)`, or `NONE` on truncation, exceeding
`maxBytes`, or leading `0x80` when `allowNonMinimal` is `false`.

**Example** `Binary.getVlqBE {maxBytes = 4, allowNonMinimal = false} (Word8Vector.fromList [0wx81, 0wx00], 0) = SOME (IntInf.fromInt 128, 2)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-getvlqbe.maxbytes"></a>`maxBytes` | `int` |  |
| <a name="fld-getvlqbe.allownonminimal"></a>`allowNonMinimal` | `bool` |  |

### <a name="val-fourcc"></a>`fourcc`

```sml
val fourcc : Word8Vector.vector * int -> string
```

`fourcc (v, i)` reads a 4-byte ASCII FourCC tag (`MThd`, `MTrk`, `RIFF`, etc.) starting at offset `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if fewer than 4 bytes remain.

**Example** `Binary.fourcc (Byte.stringToBytes "MThd", 0) = "MThd"`

---

<sub>Generated by runedoc from lib/binary/binary\_sig.sml; do not edit.</sub>
