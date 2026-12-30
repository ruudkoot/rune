# signature BYTE_READER

[Binary](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **BYTE_READER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/binary/byte\_reader\_sig.sml](../../../../lib/binary/byte_reader_sig.sml) |

## Synopsis

```sml
signature BYTE_READER
structure ByteReader :> BYTE_READER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ByteReader`](../str/ByteReader.md) | Bounds-checked sequential cursor over `Word8VectorSlice.slice` (`lib/binary`). | [lib/binary/byte\_reader.sml](../../../../lib/binary/byte_reader.sml) |

Bounds-checked sequential cursor over [`Word8VectorSlice.slice`](../../basis/sig/MONO_VECTOR_SLICE.md#val-slice) (`lib/binary`).

## Interface

<pre>
signature BYTE_READER =
sig
  type <a href="#type-t">t</a>
  exception <a href="#exn-truncated">Truncated</a> of {<a href="#fld-truncated.offset">offset</a> : int, <a href="#fld-truncated.wanted">wanted</a> : int, <a href="#fld-truncated.remaining">remaining</a> : int}
  val <a href="#val-fromslice">fromSlice</a> : Word8VectorSlice.slice -&gt; t
  val <a href="#val-fromvector">fromVector</a> : Word8Vector.vector -&gt; t
  val <a href="#val-offset">offset</a> : t -&gt; int
  val <a href="#val-remaining">remaining</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-skip">skip</a> : t * int -&gt; t
  val <a href="#val-readslice">readSlice</a> : t * int -&gt; Word8VectorSlice.slice * t
  val <a href="#val-readbytes">readBytes</a> : t * int -&gt; Word8Vector.vector * t
  val <a href="#val-readu8">readU8</a> : t -&gt; int * t
  val <a href="#val-readu16be">readU16BE</a> : t -&gt; int * t
  val <a href="#val-readu16le">readU16LE</a> : t -&gt; int * t
  val <a href="#val-readu32be">readU32BE</a> : t -&gt; Word32.word * t
  val <a href="#val-readu32le">readU32LE</a> : t -&gt; Word32.word * t
  val <a href="#val-readu64be">readU64BE</a> : t -&gt; Word64.word * t
  val <a href="#val-readu64le">readU64LE</a> : t -&gt; Word64.word * t
  val <a href="#val-readf32be">readF32BE</a> : t -&gt; real * t
  val <a href="#val-readf32le">readF32LE</a> : t -&gt; real * t
  val <a href="#val-readf64be">readF64BE</a> : t -&gt; real * t
  val <a href="#val-readf64le">readF64LE</a> : t -&gt; real * t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable cursor over a slice of bytes.

### <a name="exn-truncated"></a>`Truncated`

```sml
exception Truncated of {offset : int, wanted : int, remaining : int}
```

Raised when a read would advance past the end of the slice.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncated.offset"></a>`offset` | `int` |  |
| <a name="fld-truncated.wanted"></a>`wanted` | `int` |  |
| <a name="fld-truncated.remaining"></a>`remaining` | `int` |  |

### <a name="val-fromslice"></a>`fromSlice`

```sml
val fromSlice : Word8VectorSlice.slice -> t
```

`fromSlice sl` creates a cursor at byte `0` of `sl`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : Word8Vector.vector -> t
```

`fromVector v` creates a cursor over all of `v`.

**Example** `let val (w, r) = ByteReader.readU16BE (ByteReader.fromVector (Word8Vector.fromList [0wx12, 0wx34])) in w = 0x1234 andalso ByteReader.isEmpty r end`

### <a name="val-offset"></a>`offset`

```sml
val offset : t -> int
```

`offset r` returns the bytes consumed so far.

### <a name="val-remaining"></a>`remaining`

```sml
val remaining : t -> int
```

`remaining r` returns the unread bytes left in `r`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty r` is `true` iff `remaining r = 0`.

### <a name="val-skip"></a>`skip`

```sml
val skip : t * int -> t
```

`skip (r, n)` advances `r` by `n` bytes.

**Raises** [`Truncated`](#exn-truncated) if `n > remaining r`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-readslice"></a>`readSlice`

```sml
val readSlice : t * int -> Word8VectorSlice.slice * t
```

`readSlice (r, n)` returns the next `n` bytes as a zero-copy slice and advanced cursor.

**Raises** [`Truncated`](#exn-truncated) if `n > remaining r`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-readbytes"></a>`readBytes`

```sml
val readBytes : t * int -> Word8Vector.vector * t
```

`readBytes (r, n)` returns the next `n` bytes as a vector and advanced cursor.

**Raises** [`Truncated`](#exn-truncated) if `n > remaining r`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-readu8"></a>`readU8`

```sml
val readU8 : t -> int * t
```

`readU8 r` reads an unsigned 8-bit integer (`0..255`).

### <a name="val-readu16be"></a>`readU16BE`

```sml
val readU16BE : t -> int * t
```

`readU16BE r` reads an unsigned 16-bit big-endian integer.

### <a name="val-readu16le"></a>`readU16LE`

```sml
val readU16LE : t -> int * t
```

`readU16LE r` reads an unsigned 16-bit little-endian integer.

### <a name="val-readu32be"></a>`readU32BE`

```sml
val readU32BE : t -> Word32.word * t
```

`readU32BE r` reads an unsigned 32-bit big-endian word.

### <a name="val-readu32le"></a>`readU32LE`

```sml
val readU32LE : t -> Word32.word * t
```

`readU32LE r` reads an unsigned 32-bit little-endian word.

### <a name="val-readu64be"></a>`readU64BE`

```sml
val readU64BE : t -> Word64.word * t
```

`readU64BE r` reads an unsigned 64-bit big-endian word.

### <a name="val-readu64le"></a>`readU64LE`

```sml
val readU64LE : t -> Word64.word * t
```

`readU64LE r` reads an unsigned 64-bit little-endian word.

### <a name="val-readf32be"></a>`readF32BE`

```sml
val readF32BE : t -> real * t
```

`readF32BE r` reads an IEEE-754 big-endian binary32 float.

### <a name="val-readf32le"></a>`readF32LE`

```sml
val readF32LE : t -> real * t
```

`readF32LE r` reads an IEEE-754 little-endian binary32 float.

### <a name="val-readf64be"></a>`readF64BE`

```sml
val readF64BE : t -> real * t
```

`readF64BE r` reads an IEEE-754 big-endian binary64 float.

### <a name="val-readf64le"></a>`readF64LE`

```sml
val readF64LE : t -> real * t
```

`readF64LE r` reads an IEEE-754 little-endian binary64 float.

---

<sub>Generated by runedoc from lib/binary/byte\_reader\_sig.sml; do not edit.</sub>
