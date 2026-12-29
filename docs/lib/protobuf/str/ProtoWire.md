# structure ProtoWire

[Protobuf](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **ProtoWire**

|  |  |
| --- | --- |
| Signature | [`PROTO_WIRE`](../sig/PROTO_WIRE.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/protobuf/proto\_wire.sml](../../../../lib/protobuf/proto_wire.sml) |

## Synopsis

```sml
structure ProtoWire :> PROTO_WIRE
```

Bounded pure-SML Protobuf v2/v3 wire-format codec over ByteBuf,
BinaryFloat, Leb128, and ByteSource.

## Members

What each means is on [`PROTO_WIRE`](../sig/PROTO_WIRE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/PROTO_WIRE.md#type-cursor) | *a type of its own* |
| datatype | [`error_code`](../sig/PROTO_WIRE.md#type-error_code) | `InvalidVarint` &#124; `InvalidTag` &#124; `InvalidWireType` &#124; `TruncatedInput` &#124; `TrailingBytes` &#124; `IntRangeOverflow` &#124; `UnsupportedGroup` &#124; `LimitExceeded` |
| type | [`info`](../sig/PROTO_WIRE.md#type-info) | `{code : error_code, message : string}` |
| type | [`limits`](../sig/PROTO_WIRE.md#type-limits) | `{allowGroups : bool, maxBytes : IntInf.int, maxDepth : int, maxFieldBytes : IntInf.int, maxRepeated : int}` |
| type | [`stream_cursor`](../sig/PROTO_WIRE.md#type-stream_cursor) | *a type of its own* |
| datatype | [`wire_type`](../sig/PROTO_WIRE.md#type-wire_type) | `Varint` &#124; `Fixed64` &#124; `Bytes` &#124; `StartGroup` &#124; `EndGroup` &#124; `Fixed32` |
| exception | [`Error`](../sig/PROTO_WIRE.md#exn-error) | `of info` |
| val | [`codeToString`](../sig/PROTO_WIRE.md#val-codetostring) | `error_code -> string` |
| val | [`defaultLimits`](../sig/PROTO_WIRE.md#val-defaultlimits) | `limits` |
| val | [`fail`](../sig/PROTO_WIRE.md#val-fail) | `error_code * string -> 'a` |
| val | [`format`](../sig/PROTO_WIRE.md#val-format) | `info -> string` |
| val | [`fromSlice`](../sig/PROTO_WIRE.md#val-fromslice) | `limits -> Word8VectorSlice.slice -> cursor` |
| val | [`fromVector`](../sig/PROTO_WIRE.md#val-fromvector) | `limits -> Word8Vector.vector -> cursor` |
| val | [`isEmpty`](../sig/PROTO_WIRE.md#val-isempty) | `cursor -> bool` |
| val | [`openStream`](../sig/PROTO_WIRE.md#val-openstream) | `limits * ByteSource.source -> stream_cursor` |
| val | [`pushFieldBool`](../sig/PROTO_WIRE.md#val-pushfieldbool) | `ByteBuf.t * IntInf.int * bool -> unit` |
| val | [`pushFieldBytes`](../sig/PROTO_WIRE.md#val-pushfieldbytes) | `ByteBuf.t * IntInf.int * Word8Vector.vector -> unit` |
| val | [`pushFieldFixed32`](../sig/PROTO_WIRE.md#val-pushfieldfixed32) | `ByteBuf.t * IntInf.int * Word32.word -> unit` |
| val | [`pushFieldFixed64`](../sig/PROTO_WIRE.md#val-pushfieldfixed64) | `ByteBuf.t * IntInf.int * Word64.word -> unit` |
| val | [`pushFieldFloat32`](../sig/PROTO_WIRE.md#val-pushfieldfloat32) | `ByteBuf.t * IntInf.int * real -> unit` |
| val | [`pushFieldFloat64`](../sig/PROTO_WIRE.md#val-pushfieldfloat64) | `ByteBuf.t * IntInf.int * real -> unit` |
| val | [`pushFieldSint64`](../sig/PROTO_WIRE.md#val-pushfieldsint64) | `ByteBuf.t * IntInf.int * IntInf.int -> unit` |
| val | [`pushFieldString`](../sig/PROTO_WIRE.md#val-pushfieldstring) | `ByteBuf.t * IntInf.int * string -> unit` |
| val | [`pushFieldVarint`](../sig/PROTO_WIRE.md#val-pushfieldvarint) | `ByteBuf.t * IntInf.int * IntInf.int -> unit` |
| val | [`pushTag`](../sig/PROTO_WIRE.md#val-pushtag) | `ByteBuf.t * IntInf.int * wire_type -> unit` |
| val | [`pushVarint`](../sig/PROTO_WIRE.md#val-pushvarint) | `ByteBuf.t * IntInf.int -> unit` |
| val | [`readBool`](../sig/PROTO_WIRE.md#val-readbool) | `cursor -> bool * cursor` |
| val | [`readBytesSlice`](../sig/PROTO_WIRE.md#val-readbytesslice) | `limits -> cursor -> Word8VectorSlice.slice * cursor` |
| val | [`readFixed32`](../sig/PROTO_WIRE.md#val-readfixed32) | `cursor -> Word32.word * cursor` |
| val | [`readFixed64`](../sig/PROTO_WIRE.md#val-readfixed64) | `cursor -> Word64.word * cursor` |
| val | [`readFloat32`](../sig/PROTO_WIRE.md#val-readfloat32) | `cursor -> real * cursor` |
| val | [`readFloat64`](../sig/PROTO_WIRE.md#val-readfloat64) | `cursor -> real * cursor` |
| val | [`readPackedFloat32`](../sig/PROTO_WIRE.md#val-readpackedfloat32) | `limits -> cursor -> real vector * cursor` |
| val | [`readPackedFloat64`](../sig/PROTO_WIRE.md#val-readpackedfloat64) | `limits -> cursor -> real vector * cursor` |
| val | [`readPackedVarints`](../sig/PROTO_WIRE.md#val-readpackedvarints) | `limits -> cursor -> IntInf.int vector * cursor` |
| val | [`readSigned32`](../sig/PROTO_WIRE.md#val-readsigned32) | `cursor -> Int32.int * cursor` |
| val | [`readSigned64`](../sig/PROTO_WIRE.md#val-readsigned64) | `cursor -> IntInf.int * cursor` |
| val | [`readSint64`](../sig/PROTO_WIRE.md#val-readsint64) | `cursor -> IntInf.int * cursor` |
| val | [`readString`](../sig/PROTO_WIRE.md#val-readstring) | `limits -> cursor -> string * cursor` |
| val | [`readTag`](../sig/PROTO_WIRE.md#val-readtag) | `limits -> cursor -> (IntInf.int * wire_type * cursor) option` |
| val | [`readVarint`](../sig/PROTO_WIRE.md#val-readvarint) | `cursor -> IntInf.int * cursor` |
| val | [`remaining`](../sig/PROTO_WIRE.md#val-remaining) | `cursor -> int` |
| val | [`skipField`](../sig/PROTO_WIRE.md#val-skipfield) | `limits * int * wire_type * cursor -> cursor` |
| val | [`skipGroup`](../sig/PROTO_WIRE.md#val-skipgroup) | `limits * int * IntInf.int * cursor -> cursor` |
| val | [`streamAtEnd`](../sig/PROTO_WIRE.md#val-streamatend) | `stream_cursor -> bool` |
| val | [`streamReadBytes`](../sig/PROTO_WIRE.md#val-streamreadbytes) | `stream_cursor -> Word8Vector.vector` |
| val | [`streamReadTag`](../sig/PROTO_WIRE.md#val-streamreadtag) | `stream_cursor -> (IntInf.int * wire_type) option` |
| val | [`streamReadVarint`](../sig/PROTO_WIRE.md#val-streamreadvarint) | `stream_cursor -> IntInf.int` |
| val | [`streamSkipField`](../sig/PROTO_WIRE.md#val-streamskipfield) | `stream_cursor * int * wire_type -> unit` |
| val | [`streamSkipGroup`](../sig/PROTO_WIRE.md#val-streamskipgroup) | `stream_cursor * int * IntInf.int -> unit` |
| val | [`strictLimits`](../sig/PROTO_WIRE.md#val-strictlimits) | `limits` |
| val | [`validateLimits`](../sig/PROTO_WIRE.md#val-validatelimits) | `limits -> unit` |
| val | [`zigzagDecode`](../sig/PROTO_WIRE.md#val-zigzagdecode) | `IntInf.int -> IntInf.int` |
| val | [`zigzagEncode`](../sig/PROTO_WIRE.md#val-zigzagencode) | `IntInf.int -> IntInf.int` |

---

<sub>Generated by runedoc from lib/protobuf/proto\_wire.sml; do not edit.</sub>
