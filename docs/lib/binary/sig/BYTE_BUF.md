# signature BYTE_BUF

[Binary](../README.md) &rsaquo; Data structures and binary &rsaquo; **BYTE_BUF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/binary/byte\_buf\_sig.sml](../../../../lib/binary/byte_buf_sig.sml) |

## Synopsis

```sml
signature BYTE_BUF
structure ByteBuf :> BYTE_BUF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ByteBuf`](../str/ByteBuf.md) | ByteBuf: growable mutable Word8Array byte buffer with bomb-resistance cap, endian writes, backpatching, alignment padding, and LZ77 self-copy. | [lib/binary/byte\_buf.sml](../../../../lib/binary/byte_buf.sml) |

Growable mutable [`Word8Array`](../../basis/str/Word8Array.md) byte buffer with bomb-resistance cap and backpatching.

## Interface

<pre>
signature BYTE_BUF =
sig
  type <a href="#type-t">t</a>
  exception <a href="#exn-capacityexceeded">CapacityExceeded</a>
  val <a href="#val-new">new</a> : int -&gt; t
  val <a href="#val-newbounded">newBounded</a> : {<a href="#fld-newbounded.initial">initial</a> : int, <a href="#fld-newbounded.maxbytes">maxBytes</a> : int} -&gt; t
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-reserve">reserve</a> : t * int -&gt; unit
  val <a href="#val-sub">sub</a> : t * int -&gt; Word8.word
  val <a href="#val-update">update</a> : t * int * Word8.word -&gt; unit
  val <a href="#val-pushbyte">pushByte</a> : t * Word8.word -&gt; unit
  val <a href="#val-pushintbyte">pushIntByte</a> : t * int -&gt; unit
  val <a href="#val-pushu16be">pushU16BE</a> : t * int -&gt; unit
  val <a href="#val-pushu16le">pushU16LE</a> : t * int -&gt; unit
  val <a href="#val-pushu24be">pushU24BE</a> : t * int -&gt; unit
  val <a href="#val-pushu24le">pushU24LE</a> : t * int -&gt; unit
  val <a href="#val-pushvlqbe">pushVlqBE</a> : t * IntInf.int -&gt; unit
  val <a href="#val-pushu32be">pushU32BE</a> : t * Word32.word -&gt; unit
  val <a href="#val-pushu32le">pushU32LE</a> : t * Word32.word -&gt; unit
  val <a href="#val-pushu64be">pushU64BE</a> : t * IntInf.int -&gt; unit
  val <a href="#val-pushu64le">pushU64LE</a> : t * IntInf.int -&gt; unit
  val <a href="#val-pushu16">pushU16</a> : Binary.order -&gt; t * int -&gt; unit
  val <a href="#val-pushu32">pushU32</a> : Binary.order -&gt; t * Word32.word -&gt; unit
  val <a href="#val-pushu64">pushU64</a> : Binary.order -&gt; t * IntInf.int -&gt; unit
  val <a href="#val-pushf32be">pushF32BE</a> : t * real -&gt; unit
  val <a href="#val-pushf32le">pushF32LE</a> : t * real -&gt; unit
  val <a href="#val-pushf64be">pushF64BE</a> : t * real -&gt; unit
  val <a href="#val-pushf64le">pushF64LE</a> : t * real -&gt; unit
  val <a href="#val-pushbytes">pushBytes</a> : t * Word8Vector.vector -&gt; unit
  val <a href="#val-pushslice">pushSlice</a> : t * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-pushstring">pushString</a> : t * string -&gt; unit
  val <a href="#val-pushzeros">pushZeros</a> : t * int -&gt; unit
  val <a href="#val-padalign">padAlign</a> : t * int -&gt; unit
  val <a href="#val-setu16be">setU16BE</a> : t * int * int -&gt; unit
  val <a href="#val-setu16le">setU16LE</a> : t * int * int -&gt; unit
  val <a href="#val-setu32be">setU32BE</a> : t * int * Word32.word -&gt; unit
  val <a href="#val-setu32le">setU32LE</a> : t * int * Word32.word -&gt; unit
  val <a href="#val-setu64be">setU64BE</a> : t * int * IntInf.int -&gt; unit
  val <a href="#val-setu64le">setU64LE</a> : t * int * IntInf.int -&gt; unit
  val <a href="#val-copyself">copySelf</a> : t * int * int -&gt; unit
  val <a href="#val-clear">clear</a> : t -&gt; unit
  val <a href="#val-tovector">toVector</a> : t -&gt; Word8Vector.vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A mutable growable byte buffer.

### <a name="exn-capacityexceeded"></a>`CapacityExceeded`

```sml
exception CapacityExceeded
```

Raised when a write would exceed `maxBytes` or [`Word8Array.maxLen`](../../basis/sig/MONO_ARRAY.md#val-maxlen).

### <a name="val-new"></a>`new`

```sml
val new : int -> t
```

`new initialCap` allocates an unbounded byte buffer with initial capacity `initialCap`.

**Example** `let val b = ByteBuf.new 8 in ByteBuf.pushU16BE (b, 0x1234); Word8Vector.length (ByteBuf.toVector b) = 2 end`

### <a name="val-newbounded"></a>`newBounded`

```sml
val newBounded : {initial : int, maxBytes : int} -> t
```

`newBounded {initial, maxBytes}` allocates a byte buffer capped at `maxBytes` bytes.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newbounded.initial"></a>`initial` | `int` |  |
| <a name="fld-newbounded.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length b` returns the number of bytes currently written to `b`.

### <a name="val-reserve"></a>`reserve`

```sml
val reserve : t * int -> unit
```

`reserve (b, extra)` ensures space for at least `extra` additional bytes.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if `length b + extra` exceeds the cap.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * int -> Word8.word
```

`sub (b, i)` reads the byte at offset `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length b`.

### <a name="val-update"></a>`update`

```sml
val update : t * int * Word8.word -> unit
```

`update (b, i, w)` overwrites the byte at offset `i` with `w`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length b`.

### <a name="val-pushbyte"></a>`pushByte`

```sml
val pushByte : t * Word8.word -> unit
```

`pushByte (b, w)` appends byte `w` to `b`.

### <a name="val-pushintbyte"></a>`pushIntByte`

```sml
val pushIntByte : t * int -> unit
```

`pushIntByte (b, n)` appends the low 8 bits of `n` to `b`.

### <a name="val-pushu16be"></a>`pushU16BE`

```sml
val pushU16BE : t * int -> unit
```

`pushU16BE (b, n)` appends low 16 bits of `n` in big-endian order.

### <a name="val-pushu16le"></a>`pushU16LE`

```sml
val pushU16LE : t * int -> unit
```

`pushU16LE (b, n)` appends low 16 bits of `n` in little-endian order.

### <a name="val-pushu24be"></a>`pushU24BE`

```sml
val pushU24BE : t * int -> unit
```

`pushU24BE (b, n)` appends low 24 bits of `n` in big-endian order.

### <a name="val-pushu24le"></a>`pushU24LE`

```sml
val pushU24LE : t * int -> unit
```

`pushU24LE (b, n)` appends low 24 bits of `n` in little-endian order.

### <a name="val-pushvlqbe"></a>`pushVlqBE`

```sml
val pushVlqBE : t * IntInf.int -> unit
```

`pushVlqBE (b, n)` appends non-negative `n` in canonical big-endian base-128 VLQ (`0x80` continuation bit).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n < 0`; [`CapacityExceeded`](#exn-capacityexceeded) on cap overflow.

**Example** `let val b = ByteBuf.new 4 in ByteBuf.pushVlqBE (b, IntInf.fromInt 16384); Word8Vector.length (ByteBuf.toVector b) = 3 end`

### <a name="val-pushu32be"></a>`pushU32BE`

```sml
val pushU32BE : t * Word32.word -> unit
```

`pushU32BE (b, w)` appends 32-bit word `w` in big-endian order.

### <a name="val-pushu32le"></a>`pushU32LE`

```sml
val pushU32LE : t * Word32.word -> unit
```

`pushU32LE (b, w)` appends 32-bit word `w` in little-endian order.

### <a name="val-pushu64be"></a>`pushU64BE`

```sml
val pushU64BE : t * IntInf.int -> unit
```

`pushU64BE (b, n)` appends low 64 bits of `n` in big-endian order.

### <a name="val-pushu64le"></a>`pushU64LE`

```sml
val pushU64LE : t * IntInf.int -> unit
```

`pushU64LE (b, n)` appends low 64 bits of `n` in little-endian order.

### <a name="val-pushu16"></a>`pushU16`

```sml
val pushU16 : Binary.order -> t * int -> unit
```

`pushU16 ord (b, n)` appends 16-bit integer in byte order `ord`.

### <a name="val-pushu32"></a>`pushU32`

```sml
val pushU32 : Binary.order -> t * Word32.word -> unit
```

`pushU32 ord (b, w)` appends 32-bit word in byte order `ord`.

### <a name="val-pushu64"></a>`pushU64`

```sml
val pushU64 : Binary.order -> t * IntInf.int -> unit
```

`pushU64 ord (b, n)` appends 64-bit integer in byte order `ord`.

### <a name="val-pushf32be"></a>`pushF32BE`

```sml
val pushF32BE : t * real -> unit
```

`pushF32BE (b, x)` appends 4-byte IEEE-754 big-endian float `x`.

### <a name="val-pushf32le"></a>`pushF32LE`

```sml
val pushF32LE : t * real -> unit
```

`pushF32LE (b, x)` appends 4-byte IEEE-754 little-endian float `x`.

**Example** `let val b = ByteBuf.new 4 in ByteBuf.pushF32LE (b, 1.5); Real.== (BinaryFloat.getF32LE (ByteBuf.toVector b, 0), 1.5) end`

### <a name="val-pushf64be"></a>`pushF64BE`

```sml
val pushF64BE : t * real -> unit
```

`pushF64BE (b, x)` appends 8-byte IEEE-754 big-endian double `x`.

### <a name="val-pushf64le"></a>`pushF64LE`

```sml
val pushF64LE : t * real -> unit
```

`pushF64LE (b, x)` appends 8-byte IEEE-754 little-endian double `x`.

**Example** `let val b = ByteBuf.new 8 in ByteBuf.pushF64LE (b, ~0.25); Real.== (BinaryFloat.getF64LE (ByteBuf.toVector b, 0), ~0.25) end`

### <a name="val-pushbytes"></a>`pushBytes`

```sml
val pushBytes : t * Word8Vector.vector -> unit
```

`pushBytes (b, v)` appends all bytes of `v` to `b`.

### <a name="val-pushslice"></a>`pushSlice`

```sml
val pushSlice : t * Word8VectorSlice.slice -> unit
```

`pushSlice (b, sl)` appends all bytes of slice `sl` to `b`.

### <a name="val-pushstring"></a>`pushString`

```sml
val pushString : t * string -> unit
```

`pushString (b, s)` appends the raw bytes of string `s` to `b`.

### <a name="val-pushzeros"></a>`pushZeros`

```sml
val pushZeros : t * int -> unit
```

`pushZeros (b, n)` appends `n` zero bytes (`0wx00`) to `b`.

### <a name="val-padalign"></a>`padAlign`

```sml
val padAlign : t * int -> unit
```

`padAlign (b, align)` appends zero bytes until `length b mod align = 0`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `align <= 0`.

### <a name="val-setu16be"></a>`setU16BE`

```sml
val setU16BE : t * int * int -> unit
```

`setU16BE (b, i, n)` patches 2 bytes at offset `i` in big-endian order.

### <a name="val-setu16le"></a>`setU16LE`

```sml
val setU16LE : t * int * int -> unit
```

`setU16LE (b, i, n)` patches 2 bytes at offset `i` in little-endian order.

### <a name="val-setu32be"></a>`setU32BE`

```sml
val setU32BE : t * int * Word32.word -> unit
```

`setU32BE (b, i, w)` patches 4 bytes at offset `i` in big-endian order.

### <a name="val-setu32le"></a>`setU32LE`

```sml
val setU32LE : t * int * Word32.word -> unit
```

`setU32LE (b, i, w)` patches 4 bytes at offset `i` in little-endian order.

### <a name="val-setu64be"></a>`setU64BE`

```sml
val setU64BE : t * int * IntInf.int -> unit
```

`setU64BE (b, i, n)` patches 8 bytes at offset `i` in big-endian order.

### <a name="val-setu64le"></a>`setU64LE`

```sml
val setU64LE : t * int * IntInf.int -> unit
```

`setU64LE (b, i, n)` patches 8 bytes at offset `i` in little-endian order.

**Example** `let val b = ByteBuf.new 8 in ByteBuf.pushZeros (b, 8); ByteBuf.setU64LE (b, 0, IntInf.fromInt 123456); Binary.getU64LE (ByteBuf.toVector b, 0) = IntInf.fromInt 123456 end`

### <a name="val-copyself"></a>`copySelf`

```sml
val copySelf : t * int * int -> unit
```

`copySelf (b, dist, len)` appends `len` bytes copied from `length b - dist` (supporting overlap for LZ77).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `dist <= 0`, `dist > length b`, or `len < 0`; [`CapacityExceeded`](#exn-capacityexceeded) on cap overflow.

### <a name="val-clear"></a>`clear`

```sml
val clear : t -> unit
```

`clear b` resets `length b` to `0` while keeping backing capacity.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : t -> Word8Vector.vector
```

`toVector b` snapshots bytes `0 .. length b - 1` into an immutable [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

---

<sub>Generated by runedoc from lib/binary/byte\_buf\_sig.sml; do not edit.</sub>
