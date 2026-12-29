# signature BINARY_FLOAT

[Binary](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **BINARY_FLOAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/binary/binary\_float\_sig.sml](../../../../lib/binary/binary_float_sig.sml) |

## Synopsis

```sml
signature BINARY_FLOAT
structure BinaryFloat :> BINARY_FLOAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinaryFloat`](../str/BinaryFloat.md) | BinaryFloat: pure-SML IEEE-754 binary32 and binary64 byte packing with exact round-to-nearest-even, subnormals, signed zero, infinity, and NaN across all six native SML hosts and Rune. | [lib/binary/binary\_float.sml](../../../../lib/binary/binary_float.sml) |

Portable IEEE-754 binary32 and binary64 big- and little-endian byte packing.

Uses pure-SML round-to-nearest-even binary32/binary64 bit conversion so all
native SML hosts (including hosts lacking `PackReal32*`) agree bit-for-bit.

## Interface

<pre>
signature BINARY_FLOAT =
sig
  val <a href="#val-getf32be">getF32BE</a> : Word8Vector.vector * int -&gt; real
  val <a href="#val-getf32le">getF32LE</a> : Word8Vector.vector * int -&gt; real
  val <a href="#val-getf64be">getF64BE</a> : Word8Vector.vector * int -&gt; real
  val <a href="#val-getf64le">getF64LE</a> : Word8Vector.vector * int -&gt; real
  val <a href="#val-getf32">getF32</a> : Binary.order -&gt; Word8Vector.vector * int -&gt; real
  val <a href="#val-getf64">getF64</a> : Binary.order -&gt; Word8Vector.vector * int -&gt; real
  val <a href="#val-getf32bearr">getF32BEArr</a> : Word8Array.array * int -&gt; real
  val <a href="#val-getf32learr">getF32LEArr</a> : Word8Array.array * int -&gt; real
  val <a href="#val-getf64bearr">getF64BEArr</a> : Word8Array.array * int -&gt; real
  val <a href="#val-getf64learr">getF64LEArr</a> : Word8Array.array * int -&gt; real
  val <a href="#val-getf32arr">getF32Arr</a> : Binary.order -&gt; Word8Array.array * int -&gt; real
  val <a href="#val-getf64arr">getF64Arr</a> : Binary.order -&gt; Word8Array.array * int -&gt; real
  val <a href="#val-setf32be">setF32BE</a> : Word8Array.array * int * real -&gt; unit
  val <a href="#val-setf32le">setF32LE</a> : Word8Array.array * int * real -&gt; unit
  val <a href="#val-setf64be">setF64BE</a> : Word8Array.array * int * real -&gt; unit
  val <a href="#val-setf64le">setF64LE</a> : Word8Array.array * int * real -&gt; unit
  val <a href="#val-setf32">setF32</a> : Binary.order -&gt; Word8Array.array * int * real -&gt; unit
  val <a href="#val-setf64">setF64</a> : Binary.order -&gt; Word8Array.array * int * real -&gt; unit
  val <a href="#val-encodef32">encodeF32</a> : Binary.order * real -&gt; Word8Vector.vector
  val <a href="#val-encodef64">encodeF64</a> : Binary.order * real -&gt; Word8Vector.vector
end
</pre>

### <a name="val-getf32be"></a>`getF32BE`

```sml
val getF32BE : Word8Vector.vector * int -> real
```

`getF32BE (v, i)` decodes 4-byte IEEE-754 big-endian float at offset `i` into [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 4`.

### <a name="val-getf32le"></a>`getF32LE`

```sml
val getF32LE : Word8Vector.vector * int -> real
```

`getF32LE (v, i)` decodes 4-byte IEEE-754 little-endian float at offset `i` into [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 4`.

### <a name="val-getf64be"></a>`getF64BE`

```sml
val getF64BE : Word8Vector.vector * int -> real
```

`getF64BE (v, i)` decodes 8-byte IEEE-754 big-endian double at offset `i` into [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 8`.

### <a name="val-getf64le"></a>`getF64LE`

```sml
val getF64LE : Word8Vector.vector * int -> real
```

`getF64LE (v, i)` decodes 8-byte IEEE-754 little-endian double at offset `i` into [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 8`.

### <a name="val-getf32"></a>`getF32`

```sml
val getF32 : Binary.order -> Word8Vector.vector * int -> real
```

`getF32 ord (v, i)` decodes 4-byte IEEE-754 float in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 4`.

### <a name="val-getf64"></a>`getF64`

```sml
val getF64 : Binary.order -> Word8Vector.vector * int -> real
```

`getF64 ord (v, i)` decodes 8-byte IEEE-754 double in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Vector.length v - 8`.

### <a name="val-getf32bearr"></a>`getF32BEArr`

```sml
val getF32BEArr : Word8Array.array * int -> real
```

`getF32BEArr (a, i)` decodes 4-byte IEEE-754 big-endian float from array `a` at `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-getf32learr"></a>`getF32LEArr`

```sml
val getF32LEArr : Word8Array.array * int -> real
```

`getF32LEArr (a, i)` decodes 4-byte IEEE-754 little-endian float from array `a` at `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-getf64bearr"></a>`getF64BEArr`

```sml
val getF64BEArr : Word8Array.array * int -> real
```

`getF64BEArr (a, i)` decodes 8-byte IEEE-754 big-endian double from array `a` at `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-getf64learr"></a>`getF64LEArr`

```sml
val getF64LEArr : Word8Array.array * int -> real
```

`getF64LEArr (a, i)` decodes 8-byte IEEE-754 little-endian double from array `a` at `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-getf32arr"></a>`getF32Arr`

```sml
val getF32Arr : Binary.order -> Word8Array.array * int -> real
```

`getF32Arr ord (a, i)` decodes 4-byte IEEE-754 float from array `a` in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-getf64arr"></a>`getF64Arr`

```sml
val getF64Arr : Binary.order -> Word8Array.array * int -> real
```

`getF64Arr ord (a, i)` decodes 8-byte IEEE-754 double from array `a` in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-setf32be"></a>`setF32BE`

```sml
val setF32BE : Word8Array.array * int * real -> unit
```

`setF32BE (a, i, x)` encodes `x` as 4-byte IEEE-754 big-endian float at `a[i..i+3]`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-setf32le"></a>`setF32LE`

```sml
val setF32LE : Word8Array.array * int * real -> unit
```

`setF32LE (a, i, x)` encodes `x` as 4-byte IEEE-754 little-endian float at `a[i..i+3]`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-setf64be"></a>`setF64BE`

```sml
val setF64BE : Word8Array.array * int * real -> unit
```

`setF64BE (a, i, x)` encodes `x` as 8-byte IEEE-754 big-endian double at `a[i..i+7]`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-setf64le"></a>`setF64LE`

```sml
val setF64LE : Word8Array.array * int * real -> unit
```

`setF64LE (a, i, x)` encodes `x` as 8-byte IEEE-754 little-endian double at `a[i..i+7]`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-setf32"></a>`setF32`

```sml
val setF32 : Binary.order -> Word8Array.array * int * real -> unit
```

`setF32 ord (a, i, x)` encodes `x` as 4-byte IEEE-754 float at `a[i..i+3]` in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 4`.

### <a name="val-setf64"></a>`setF64`

```sml
val setF64 : Binary.order -> Word8Array.array * int * real -> unit
```

`setF64 ord (a, i, x)` encodes `x` as 8-byte IEEE-754 double at `a[i..i+7]` in byte order `ord`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i > Word8Array.length a - 8`.

### <a name="val-encodef32"></a>`encodeF32`

```sml
val encodeF32 : Binary.order * real -> Word8Vector.vector
```

`encodeF32 (ord, x)` encodes `x` as a 4-byte IEEE-754 [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Example** `Real.== (BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, 1.5), 0), 1.5)`

### <a name="val-encodef64"></a>`encodeF64`

```sml
val encodeF64 : Binary.order * real -> Word8Vector.vector
```

`encodeF64 (ord, x)` encodes `x` as an 8-byte IEEE-754 [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

**Example** `Real.== (BinaryFloat.getF64LE (BinaryFloat.encodeF64 (Binary.LittleEndian, ~2.25), 0), ~2.25)`

---

<sub>Generated by runedoc from lib/binary/binary\_float\_sig.sml; do not edit.</sub>
