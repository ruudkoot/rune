# structure ByteBuf

[Binary](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; [Structures](../structures.md) &rsaquo; **ByteBuf**

|  |  |
| --- | --- |
| Signature | [`BYTE_BUF`](../sig/BYTE_BUF.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/binary/byte\_buf.sml](../../../../lib/binary/byte_buf.sml) |

## Synopsis

```sml
structure ByteBuf :> BYTE_BUF
```

ByteBuf: growable mutable Word8Array byte buffer with bomb-resistance cap,
endian writes, backpatching, alignment padding, and LZ77 self-copy.

## Members

What each means is on [`BYTE_BUF`](../sig/BYTE_BUF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`t`](../sig/BYTE_BUF.md#type-t) | *a type of its own* |
| exception | [`CapacityExceeded`](../sig/BYTE_BUF.md#exn-capacityexceeded) |  |
| val | [`clear`](../sig/BYTE_BUF.md#val-clear) | `t -> unit` |
| val | [`copySelf`](../sig/BYTE_BUF.md#val-copyself) | `t * int * int -> unit` |
| val | [`ensure`](../sig/BYTE_BUF.md#val-ensure) | `t * int -> unit` |
| val | [`isEmpty`](../sig/BYTE_BUF.md#val-isempty) | `t -> bool` |
| val | [`length`](../sig/BYTE_BUF.md#val-length) | `t -> int` |
| val | [`new`](../sig/BYTE_BUF.md#val-new) | `int -> t` |
| val | [`newBounded`](../sig/BYTE_BUF.md#val-newbounded) | `{initial : int, maxBytes : int} -> t` |
| val | [`padAlign`](../sig/BYTE_BUF.md#val-padalign) | `t * int -> unit` |
| val | [`pushArraySlice`](../sig/BYTE_BUF.md#val-pusharrayslice) | `t * Word8ArraySlice.slice -> unit` |
| val | [`pushByte`](../sig/BYTE_BUF.md#val-pushbyte) | `t * Word8.word -> unit` |
| val | [`pushBytes`](../sig/BYTE_BUF.md#val-pushbytes) | `t * Word8Vector.vector -> unit` |
| val | [`pushF32`](../sig/BYTE_BUF.md#val-pushf32) | `Binary.order -> t * real -> unit` |
| val | [`pushF32BE`](../sig/BYTE_BUF.md#val-pushf32be) | `t * real -> unit` |
| val | [`pushF32LE`](../sig/BYTE_BUF.md#val-pushf32le) | `t * real -> unit` |
| val | [`pushF64`](../sig/BYTE_BUF.md#val-pushf64) | `Binary.order -> t * real -> unit` |
| val | [`pushF64BE`](../sig/BYTE_BUF.md#val-pushf64be) | `t * real -> unit` |
| val | [`pushF64LE`](../sig/BYTE_BUF.md#val-pushf64le) | `t * real -> unit` |
| val | [`pushFourcc`](../sig/BYTE_BUF.md#val-pushfourcc) | `t * string -> unit` |
| val | [`pushIntByte`](../sig/BYTE_BUF.md#val-pushintbyte) | `t * int -> unit` |
| val | [`pushSlice`](../sig/BYTE_BUF.md#val-pushslice) | `t * Word8VectorSlice.slice -> unit` |
| val | [`pushString`](../sig/BYTE_BUF.md#val-pushstring) | `t * string -> unit` |
| val | [`pushU16`](../sig/BYTE_BUF.md#val-pushu16) | `Binary.order -> t * int -> unit` |
| val | [`pushU16BE`](../sig/BYTE_BUF.md#val-pushu16be) | `t * int -> unit` |
| val | [`pushU16LE`](../sig/BYTE_BUF.md#val-pushu16le) | `t * int -> unit` |
| val | [`pushU24`](../sig/BYTE_BUF.md#val-pushu24) | `Binary.order -> t * int -> unit` |
| val | [`pushU24BE`](../sig/BYTE_BUF.md#val-pushu24be) | `t * int -> unit` |
| val | [`pushU24LE`](../sig/BYTE_BUF.md#val-pushu24le) | `t * int -> unit` |
| val | [`pushU32`](../sig/BYTE_BUF.md#val-pushu32) | `Binary.order -> t * Word32.word -> unit` |
| val | [`pushU32BE`](../sig/BYTE_BUF.md#val-pushu32be) | `t * Word32.word -> unit` |
| val | [`pushU32LE`](../sig/BYTE_BUF.md#val-pushu32le) | `t * Word32.word -> unit` |
| val | [`pushU64`](../sig/BYTE_BUF.md#val-pushu64) | `Binary.order -> t * IntInf.int -> unit` |
| val | [`pushU64BE`](../sig/BYTE_BUF.md#val-pushu64be) | `t * IntInf.int -> unit` |
| val | [`pushU64BEW`](../sig/BYTE_BUF.md#val-pushu64bew) | `t * Word64.word -> unit` |
| val | [`pushU64LE`](../sig/BYTE_BUF.md#val-pushu64le) | `t * IntInf.int -> unit` |
| val | [`pushU64LEW`](../sig/BYTE_BUF.md#val-pushu64lew) | `t * Word64.word -> unit` |
| val | [`pushU64W`](../sig/BYTE_BUF.md#val-pushu64w) | `Binary.order -> t * Word64.word -> unit` |
| val | [`pushVlqBE`](../sig/BYTE_BUF.md#val-pushvlqbe) | `t * IntInf.int -> unit` |
| val | [`pushZeros`](../sig/BYTE_BUF.md#val-pushzeros) | `t * int -> unit` |
| val | [`reserve`](../sig/BYTE_BUF.md#val-reserve) | `t * int -> unit` |
| val | [`setU16BE`](../sig/BYTE_BUF.md#val-setu16be) | `t * int * int -> unit` |
| val | [`setU16LE`](../sig/BYTE_BUF.md#val-setu16le) | `t * int * int -> unit` |
| val | [`setU32BE`](../sig/BYTE_BUF.md#val-setu32be) | `t * int * Word32.word -> unit` |
| val | [`setU32LE`](../sig/BYTE_BUF.md#val-setu32le) | `t * int * Word32.word -> unit` |
| val | [`setU64BE`](../sig/BYTE_BUF.md#val-setu64be) | `t * int * IntInf.int -> unit` |
| val | [`setU64LE`](../sig/BYTE_BUF.md#val-setu64le) | `t * int * IntInf.int -> unit` |
| val | [`sub`](../sig/BYTE_BUF.md#val-sub) | `t * int -> Word8.word` |
| val | [`toSlice`](../sig/BYTE_BUF.md#val-toslice) | `t -> Word8VectorSlice.slice` |
| val | [`toString`](../sig/BYTE_BUF.md#val-tostring) | `t -> string` |
| val | [`toVector`](../sig/BYTE_BUF.md#val-tovector) | `t -> Word8Vector.vector` |
| val | [`truncate`](../sig/BYTE_BUF.md#val-truncate) | `t * int -> unit` |
| val | [`update`](../sig/BYTE_BUF.md#val-update) | `t * int * Word8.word -> unit` |

---

<sub>Generated by runedoc from lib/binary/byte\_buf.sml; do not edit.</sub>
