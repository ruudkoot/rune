# structure Binary

[Binary](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; [Structures](../structures.md) &rsaquo; **Binary**

|  |  |
| --- | --- |
| Signature | [`BINARY`](../sig/BINARY.md) |
| Status | required |
| Members | 100 |
| Tests | not listed |
| Source | [lib/binary/binary.sml](../../../../lib/binary/binary.sml) |

## Synopsis

```sml
structure Binary :> BINARY
```

Binary: portable big-endian and little-endian integer codecs, byte swaps,
and 256-byte LUT bit reversal.

## Members

What each means is on [`BINARY`](../sig/BINARY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`order`](../sig/BINARY.md#type-order) | `BigEndian` &#124; `LittleEndian` |
| val | [`fourcc`](../sig/BINARY.md#val-fourcc) | `Word8Vector.vector * int -> string` |
| val | [`getI16`](../sig/BINARY.md#val-geti16) | `Binary.order -> Word8Vector.vector * int -> int` |
| val | [`getI16Arr`](../sig/BINARY.md#val-geti16arr) | `Binary.order -> Word8Array.array * int -> int` |
| val | [`getI16BE`](../sig/BINARY.md#val-geti16be) | `Word8Vector.vector * int -> int` |
| val | [`getI16BEArr`](../sig/BINARY.md#val-geti16bearr) | `Word8Array.array * int -> int` |
| val | [`getI16LE`](../sig/BINARY.md#val-geti16le) | `Word8Vector.vector * int -> int` |
| val | [`getI16LEArr`](../sig/BINARY.md#val-geti16learr) | `Word8Array.array * int -> int` |
| val | [`getI24`](../sig/BINARY.md#val-geti24) | `Binary.order -> Word8Vector.vector * int -> int` |
| val | [`getI24Arr`](../sig/BINARY.md#val-geti24arr) | `Binary.order -> Word8Array.array * int -> int` |
| val | [`getI24BE`](../sig/BINARY.md#val-geti24be) | `Word8Vector.vector * int -> int` |
| val | [`getI24BEArr`](../sig/BINARY.md#val-geti24bearr) | `Word8Array.array * int -> int` |
| val | [`getI24LE`](../sig/BINARY.md#val-geti24le) | `Word8Vector.vector * int -> int` |
| val | [`getI24LEArr`](../sig/BINARY.md#val-geti24learr) | `Word8Array.array * int -> int` |
| val | [`getI32`](../sig/BINARY.md#val-geti32) | `Binary.order -> Word8Vector.vector * int -> Int32.int` |
| val | [`getI32Arr`](../sig/BINARY.md#val-geti32arr) | `Binary.order -> Word8Array.array * int -> Int32.int` |
| val | [`getI32BE`](../sig/BINARY.md#val-geti32be) | `Word8Vector.vector * int -> Int32.int` |
| val | [`getI32BEArr`](../sig/BINARY.md#val-geti32bearr) | `Word8Array.array * int -> Int32.int` |
| val | [`getI32LE`](../sig/BINARY.md#val-geti32le) | `Word8Vector.vector * int -> Int32.int` |
| val | [`getI32LEArr`](../sig/BINARY.md#val-geti32learr) | `Word8Array.array * int -> Int32.int` |
| val | [`getI64`](../sig/BINARY.md#val-geti64) | `Binary.order -> Word8Vector.vector * int -> IntInf.int` |
| val | [`getI64Arr`](../sig/BINARY.md#val-geti64arr) | `Binary.order -> Word8Array.array * int -> IntInf.int` |
| val | [`getI64BE`](../sig/BINARY.md#val-geti64be) | `Word8Vector.vector * int -> IntInf.int` |
| val | [`getI64BEArr`](../sig/BINARY.md#val-geti64bearr) | `Word8Array.array * int -> IntInf.int` |
| val | [`getI64LE`](../sig/BINARY.md#val-geti64le) | `Word8Vector.vector * int -> IntInf.int` |
| val | [`getI64LEArr`](../sig/BINARY.md#val-geti64learr) | `Word8Array.array * int -> IntInf.int` |
| val | [`getI8`](../sig/BINARY.md#val-geti8) | `Word8Vector.vector * int -> int` |
| val | [`getI8Arr`](../sig/BINARY.md#val-geti8arr) | `Word8Array.array * int -> int` |
| val | [`getU16`](../sig/BINARY.md#val-getu16) | `Binary.order -> Word8Vector.vector * int -> int` |
| val | [`getU16Arr`](../sig/BINARY.md#val-getu16arr) | `Binary.order -> Word8Array.array * int -> int` |
| val | [`getU16BE`](../sig/BINARY.md#val-getu16be) | `Word8Vector.vector * int -> int` |
| val | [`getU16BEArr`](../sig/BINARY.md#val-getu16bearr) | `Word8Array.array * int -> int` |
| val | [`getU16LE`](../sig/BINARY.md#val-getu16le) | `Word8Vector.vector * int -> int` |
| val | [`getU16LEArr`](../sig/BINARY.md#val-getu16learr) | `Word8Array.array * int -> int` |
| val | [`getU24`](../sig/BINARY.md#val-getu24) | `Binary.order -> Word8Vector.vector * int -> int` |
| val | [`getU24Arr`](../sig/BINARY.md#val-getu24arr) | `Binary.order -> Word8Array.array * int -> int` |
| val | [`getU24BE`](../sig/BINARY.md#val-getu24be) | `Word8Vector.vector * int -> int` |
| val | [`getU24BEArr`](../sig/BINARY.md#val-getu24bearr) | `Word8Array.array * int -> int` |
| val | [`getU24LE`](../sig/BINARY.md#val-getu24le) | `Word8Vector.vector * int -> int` |
| val | [`getU24LEArr`](../sig/BINARY.md#val-getu24learr) | `Word8Array.array * int -> int` |
| val | [`getU32`](../sig/BINARY.md#val-getu32) | `Binary.order -> Word8Vector.vector * int -> Word32.word` |
| val | [`getU32Arr`](../sig/BINARY.md#val-getu32arr) | `Binary.order -> Word8Array.array * int -> Word32.word` |
| val | [`getU32BE`](../sig/BINARY.md#val-getu32be) | `Word8Vector.vector * int -> Word32.word` |
| val | [`getU32BEArr`](../sig/BINARY.md#val-getu32bearr) | `Word8Array.array * int -> Word32.word` |
| val | [`getU32LE`](../sig/BINARY.md#val-getu32le) | `Word8Vector.vector * int -> Word32.word` |
| val | [`getU32LEArr`](../sig/BINARY.md#val-getu32learr) | `Word8Array.array * int -> Word32.word` |
| val | [`getU64`](../sig/BINARY.md#val-getu64) | `Binary.order -> Word8Vector.vector * int -> IntInf.int` |
| val | [`getU64Arr`](../sig/BINARY.md#val-getu64arr) | `Binary.order -> Word8Array.array * int -> IntInf.int` |
| val | [`getU64BE`](../sig/BINARY.md#val-getu64be) | `Word8Vector.vector * int -> IntInf.int` |
| val | [`getU64BEArr`](../sig/BINARY.md#val-getu64bearr) | `Word8Array.array * int -> IntInf.int` |
| val | [`getU64BEW`](../sig/BINARY.md#val-getu64bew) | `Word8Vector.vector * int -> Word64.word` |
| val | [`getU64BEWArr`](../sig/BINARY.md#val-getu64bewarr) | `Word8Array.array * int -> Word64.word` |
| val | [`getU64LE`](../sig/BINARY.md#val-getu64le) | `Word8Vector.vector * int -> IntInf.int` |
| val | [`getU64LEArr`](../sig/BINARY.md#val-getu64learr) | `Word8Array.array * int -> IntInf.int` |
| val | [`getU64LEW`](../sig/BINARY.md#val-getu64lew) | `Word8Vector.vector * int -> Word64.word` |
| val | [`getU64LEWArr`](../sig/BINARY.md#val-getu64lewarr) | `Word8Array.array * int -> Word64.word` |
| val | [`getU64W`](../sig/BINARY.md#val-getu64w) | `Binary.order -> Word8Vector.vector * int -> Word64.word` |
| val | [`getU64WArr`](../sig/BINARY.md#val-getu64warr) | `Binary.order -> Word8Array.array * int -> Word64.word` |
| val | [`getU8`](../sig/BINARY.md#val-getu8) | `Word8Vector.vector * int -> int` |
| val | [`getU8Arr`](../sig/BINARY.md#val-getu8arr) | `Word8Array.array * int -> int` |
| val | [`getVlqBE`](../sig/BINARY.md#val-getvlqbe) | `{allowNonMinimal : bool, maxBytes : int} -> Word8Vector.vector * int -> (IntInf.int * int) option` |
| val | [`int32ToWord32`](../sig/BINARY.md#val-int32toword32) | `Int32.int -> Word32.word` |
| val | [`reverseBitsByte`](../sig/BINARY.md#val-reversebitsbyte) | `Word8.word -> Word8.word` |
| val | [`reverseBitsVec`](../sig/BINARY.md#val-reversebitsvec) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`setI16`](../sig/BINARY.md#val-seti16) | `Binary.order -> Word8Array.array * int * int -> unit` |
| val | [`setI16BE`](../sig/BINARY.md#val-seti16be) | `Word8Array.array * int * int -> unit` |
| val | [`setI16LE`](../sig/BINARY.md#val-seti16le) | `Word8Array.array * int * int -> unit` |
| val | [`setI24`](../sig/BINARY.md#val-seti24) | `Binary.order -> Word8Array.array * int * int -> unit` |
| val | [`setI24BE`](../sig/BINARY.md#val-seti24be) | `Word8Array.array * int * int -> unit` |
| val | [`setI24LE`](../sig/BINARY.md#val-seti24le) | `Word8Array.array * int * int -> unit` |
| val | [`setI32`](../sig/BINARY.md#val-seti32) | `Binary.order -> Word8Array.array * int * Int32.int -> unit` |
| val | [`setI32BE`](../sig/BINARY.md#val-seti32be) | `Word8Array.array * int * Int32.int -> unit` |
| val | [`setI32LE`](../sig/BINARY.md#val-seti32le) | `Word8Array.array * int * Int32.int -> unit` |
| val | [`setI64`](../sig/BINARY.md#val-seti64) | `Binary.order -> Word8Array.array * int * IntInf.int -> unit` |
| val | [`setI64BE`](../sig/BINARY.md#val-seti64be) | `Word8Array.array * int * IntInf.int -> unit` |
| val | [`setI64LE`](../sig/BINARY.md#val-seti64le) | `Word8Array.array * int * IntInf.int -> unit` |
| val | [`setI8`](../sig/BINARY.md#val-seti8) | `Word8Array.array * int * int -> unit` |
| val | [`setU16`](../sig/BINARY.md#val-setu16) | `Binary.order -> Word8Array.array * int * int -> unit` |
| val | [`setU16BE`](../sig/BINARY.md#val-setu16be) | `Word8Array.array * int * int -> unit` |
| val | [`setU16LE`](../sig/BINARY.md#val-setu16le) | `Word8Array.array * int * int -> unit` |
| val | [`setU24`](../sig/BINARY.md#val-setu24) | `Binary.order -> Word8Array.array * int * int -> unit` |
| val | [`setU24BE`](../sig/BINARY.md#val-setu24be) | `Word8Array.array * int * int -> unit` |
| val | [`setU24LE`](../sig/BINARY.md#val-setu24le) | `Word8Array.array * int * int -> unit` |
| val | [`setU32`](../sig/BINARY.md#val-setu32) | `Binary.order -> Word8Array.array * int * Word32.word -> unit` |
| val | [`setU32BE`](../sig/BINARY.md#val-setu32be) | `Word8Array.array * int * Word32.word -> unit` |
| val | [`setU32LE`](../sig/BINARY.md#val-setu32le) | `Word8Array.array * int * Word32.word -> unit` |
| val | [`setU64`](../sig/BINARY.md#val-setu64) | `Binary.order -> Word8Array.array * int * IntInf.int -> unit` |
| val | [`setU64BE`](../sig/BINARY.md#val-setu64be) | `Word8Array.array * int * IntInf.int -> unit` |
| val | [`setU64BEW`](../sig/BINARY.md#val-setu64bew) | `Word8Array.array * int * Word64.word -> unit` |
| val | [`setU64LE`](../sig/BINARY.md#val-setu64le) | `Word8Array.array * int * IntInf.int -> unit` |
| val | [`setU64LEW`](../sig/BINARY.md#val-setu64lew) | `Word8Array.array * int * Word64.word -> unit` |
| val | [`setU64W`](../sig/BINARY.md#val-setu64w) | `Binary.order -> Word8Array.array * int * Word64.word -> unit` |
| val | [`setU8`](../sig/BINARY.md#val-setu8) | `Word8Array.array * int * int -> unit` |
| val | [`swap16`](../sig/BINARY.md#val-swap16) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`swap24`](../sig/BINARY.md#val-swap24) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`swap32`](../sig/BINARY.md#val-swap32) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`u32ToInt`](../sig/BINARY.md#val-u32toint) | `Word32.word -> int option` |
| val | [`vlqBELength`](../sig/BINARY.md#val-vlqbelength) | `IntInf.int -> int` |
| val | [`word32ToInt32`](../sig/BINARY.md#val-word32toint32) | `Word32.word -> Int32.int` |
| val | [`word32ToReal`](../sig/BINARY.md#val-word32toreal) | `Word32.word -> real` |

---

<sub>Generated by runedoc from lib/binary/binary.sml; do not edit.</sub>
