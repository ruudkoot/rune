# signature PROTO_WIRE

[Protobuf](../README.md) &rsaquo; Data formats &rsaquo; **PROTO_WIRE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/protobuf/proto\_wire\_sig.sml](../../../../lib/protobuf/proto_wire_sig.sml) |

## Synopsis

```sml
signature PROTO_WIRE
structure ProtoWire :> PROTO_WIRE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ProtoWire`](../str/ProtoWire.md) | Bounded pure-SML Protobuf v2/v3 wire-format codec over ByteBuf, BinaryFloat, Leb128, and ByteSource. | [lib/protobuf/proto\_wire.sml](../../../../lib/protobuf/proto_wire.sml) |

Bounded pure-SML Protobuf v2/v3 wire-format codec over slices and streams.

Supports in-memory byte slices, O(1)-memory [`ByteSource`](../../io/str/ByteSource.md) streaming, ZigZag
signed integers, packed repeated fields, 31-bit-safe [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) tags and
lengths, adversarial resource limits, and [`ByteBuf`](../../binary/str/ByteBuf.md) wire encoding.

**Equivalents** Google `protobuf` wire format (`CodedInputStream`/`CodedOutputStream`);
Rust `prost::encoding`; Go `google.golang.org/protobuf/encoding/protowire`.

## Contents

[Wire types, errors, and limits](#wire-types-errors-and-limits) &middot;
[ZigZag and signed integer conversions](#zigzag-and-signed-integer-conversions) &middot;
[In-memory slice cursor](#in-memory-slice-cursor) &middot;
[O(1)-memory streaming cursor over \`ByteSource\`](#o1-memory-streaming-cursor-over-bytesource) &middot;
[Wire encoding into \`ByteBuf\`](#wire-encoding-into-bytebuf)

## Interface

<pre>
signature PROTO_WIRE =
sig
  datatype <a href="#type-wire_type">wire_type</a> =
      <a href="#con-varint">Varint</a>
    | <a href="#con-fixed64">Fixed64</a>
    | <a href="#con-bytes">Bytes</a>
    | <a href="#con-startgroup">StartGroup</a>
    | <a href="#con-endgroup">EndGroup</a>
    | <a href="#con-fixed32">Fixed32</a>
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidvarint">InvalidVarint</a>
    | <a href="#con-invalidtag">InvalidTag</a>
    | <a href="#con-invalidwiretype">InvalidWireType</a>
    | <a href="#con-truncatedinput">TruncatedInput</a>
    | <a href="#con-trailingbytes">TrailingBytes</a>
    | <a href="#con-intrangeoverflow">IntRangeOverflow</a>
    | <a href="#con-unsupportedgroup">UnsupportedGroup</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxbytes">maxBytes</a> : IntInf.int,
    <a href="#fld-limits.maxdepth">maxDepth</a> : int,
    <a href="#fld-limits.maxfieldbytes">maxFieldBytes</a> : IntInf.int,
    <a href="#fld-limits.maxrepeated">maxRepeated</a> : int,
    <a href="#fld-limits.allowgroups">allowGroups</a> : bool
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-validatelimits">validateLimits</a> : limits -&gt; unit
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
  val <a href="#val-zigzagencode">zigzagEncode</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-zigzagdecode">zigzagDecode</a> : IntInf.int -&gt; IntInf.int
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromvector">fromVector</a> : limits -&gt; Word8Vector.vector -&gt; cursor
  val <a href="#val-fromslice">fromSlice</a> : limits -&gt; Word8VectorSlice.slice -&gt; cursor
  val <a href="#val-remaining">remaining</a> : cursor -&gt; int
  val <a href="#val-isempty">isEmpty</a> : cursor -&gt; bool
  val <a href="#val-readtag">readTag</a> : limits -&gt; cursor -&gt; (IntInf.int * wire_type * cursor) option
  val <a href="#val-readvarint">readVarint</a> : cursor -&gt; IntInf.int * cursor
  val <a href="#val-readsigned64">readSigned64</a> : cursor -&gt; IntInf.int * cursor
  val <a href="#val-readsint64">readSint64</a> : cursor -&gt; IntInf.int * cursor
  val <a href="#val-readsigned32">readSigned32</a> : cursor -&gt; Int32.int * cursor
  val <a href="#val-readbool">readBool</a> : cursor -&gt; bool * cursor
  val <a href="#val-readfixed32">readFixed32</a> : cursor -&gt; Word32.word * cursor
  val <a href="#val-readfixed64">readFixed64</a> : cursor -&gt; Word64.word * cursor
  val <a href="#val-readfloat32">readFloat32</a> : cursor -&gt; real * cursor
  val <a href="#val-readfloat64">readFloat64</a> : cursor -&gt; real * cursor
  val <a href="#val-readbytesslice">readBytesSlice</a> : limits -&gt; cursor -&gt; Word8VectorSlice.slice * cursor
  val <a href="#val-readstring">readString</a> : limits -&gt; cursor -&gt; string * cursor
  val <a href="#val-readpackedvarints">readPackedVarints</a> : limits -&gt; cursor -&gt; IntInf.int vector * cursor
  val <a href="#val-readpackedfloat32">readPackedFloat32</a> : limits -&gt; cursor -&gt; real vector * cursor
  val <a href="#val-readpackedfloat64">readPackedFloat64</a> : limits -&gt; cursor -&gt; real vector * cursor
  val <a href="#val-skipfield">skipField</a> : limits * int * wire_type * cursor -&gt; cursor
  val <a href="#val-skipgroup">skipGroup</a> : limits * int * IntInf.int * cursor -&gt; cursor
  type <a href="#type-stream_cursor">stream_cursor</a>
  val <a href="#val-openstream">openStream</a> : limits * ByteSource.source -&gt; stream_cursor
  val <a href="#val-streamatend">streamAtEnd</a> : stream_cursor -&gt; bool
  val <a href="#val-streamreadtag">streamReadTag</a> : stream_cursor -&gt; (IntInf.int * wire_type) option
  val <a href="#val-streamreadvarint">streamReadVarint</a> : stream_cursor -&gt; IntInf.int
  val <a href="#val-streamreadbytes">streamReadBytes</a> : stream_cursor -&gt; Word8Vector.vector
  val <a href="#val-streamskipfield">streamSkipField</a> : stream_cursor * int * wire_type -&gt; unit
  val <a href="#val-streamskipgroup">streamSkipGroup</a> : stream_cursor * int * IntInf.int -&gt; unit
  val <a href="#val-pushtag">pushTag</a> : ByteBuf.t * IntInf.int * wire_type -&gt; unit
  val <a href="#val-pushvarint">pushVarint</a> : ByteBuf.t * IntInf.int -&gt; unit
  val <a href="#val-pushfieldvarint">pushFieldVarint</a> : ByteBuf.t * IntInf.int * IntInf.int -&gt; unit
  val <a href="#val-pushfieldsint64">pushFieldSint64</a> : ByteBuf.t * IntInf.int * IntInf.int -&gt; unit
  val <a href="#val-pushfieldbool">pushFieldBool</a> : ByteBuf.t * IntInf.int * bool -&gt; unit
  val <a href="#val-pushfieldfixed32">pushFieldFixed32</a> : ByteBuf.t * IntInf.int * Word32.word -&gt; unit
  val <a href="#val-pushfieldfixed64">pushFieldFixed64</a> : ByteBuf.t * IntInf.int * Word64.word -&gt; unit
  val <a href="#val-pushfieldfloat32">pushFieldFloat32</a> : ByteBuf.t * IntInf.int * real -&gt; unit
  val <a href="#val-pushfieldfloat64">pushFieldFloat64</a> : ByteBuf.t * IntInf.int * real -&gt; unit
  val <a href="#val-pushfieldbytes">pushFieldBytes</a> : ByteBuf.t * IntInf.int * Word8Vector.vector -&gt; unit
  val <a href="#val-pushfieldstring">pushFieldString</a> : ByteBuf.t * IntInf.int * string -&gt; unit
end
</pre>

## Wire types, errors, and limits

### <a name="type-wire_type"></a>`wire_type`

```sml
datatype wire_type =
    Varint
  | Fixed64
  | Bytes
  | StartGroup
  | EndGroup
  | Fixed32
```

Protobuf wire-type discriminant (`0`..`5`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-varint"></a>`Varint` |  |  |
| <a name="con-fixed64"></a>`Fixed64` |  |  |
| <a name="con-bytes"></a>`Bytes` |  |  |
| <a name="con-startgroup"></a>`StartGroup` |  |  |
| <a name="con-endgroup"></a>`EndGroup` |  |  |
| <a name="con-fixed32"></a>`Fixed32` |  |  |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidVarint
  | InvalidTag
  | InvalidWireType
  | TruncatedInput
  | TrailingBytes
  | IntRangeOverflow
  | UnsupportedGroup
  | LimitExceeded
```

Structured diagnostic classification for Protobuf wire decoding and limits.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidvarint"></a>`InvalidVarint` |  |  |
| <a name="con-invalidtag"></a>`InvalidTag` |  |  |
| <a name="con-invalidwiretype"></a>`InvalidWireType` |  |  |
| <a name="con-truncatedinput"></a>`TruncatedInput` |  |  |
| <a name="con-trailingbytes"></a>`TrailingBytes` |  |  |
| <a name="con-intrangeoverflow"></a>`IntRangeOverflow` |  |  |
| <a name="con-unsupportedgroup"></a>`UnsupportedGroup` |  |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  |  |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured error payload carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on malformed Protobuf wire data or exceeded limits.

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxBytes : IntInf.int,
  maxDepth : int,
  maxFieldBytes : IntInf.int,
  maxRepeated : int,
  allowGroups : bool
}
```

Resource ceilings protecting decoders against nesting and pre-allocation bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxbytes"></a>`maxBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-limits.maxfieldbytes"></a>`maxFieldBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxrepeated"></a>`maxRepeated` | `int` |  |
| <a name="fld-limits.allowgroups"></a>`allowGroups` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default workstation resource limits (`allowGroups = false`).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Tight resource limits proven safe inside a 16 MiB fixed-heap VM.

### <a name="val-validatelimits"></a>`validateLimits`

```sml
val validateLimits : limits -> unit
```

`validateLimits lim` raises [`Error`](#exn-error) if any cap in `lim` is non-positive.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) if any numeric cap is `<= 0`.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString c` returns the canonical ASCII name of error code `c`.

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` formats `info` as `"[<codeToString>] <message>"`.

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (code, msg)` raises `Error {code = code, message = msg}`.

**Raises** [`Error`](#exn-error) unconditionally.

## ZigZag and signed integer conversions

### <a name="val-zigzagencode"></a>`zigzagEncode`

```sml
val zigzagEncode : IntInf.int -> IntInf.int
```

`zigzagEncode n` encodes signed integer `n` using Protobuf ZigZag mapping.

### <a name="val-zigzagdecode"></a>`zigzagDecode`

```sml
val zigzagDecode : IntInf.int -> IntInf.int
```

`zigzagDecode u` decodes unsigned ZigZag integer `u` to a signed integer.

**Raises** [`Error`](#exn-error) with [`IntRangeOverflow`](#con-intrangeoverflow) if `u < 0`.

## In-memory slice cursor

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

Immutable cursor over a bounded byte slice.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : limits -> Word8Vector.vector -> cursor
```

`fromVector lim v` constructs a bounded cursor over `v` enforcing `lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) if `Word8Vector.length v > #maxBytes lim`.

### <a name="val-fromslice"></a>`fromSlice`

```sml
val fromSlice : limits -> Word8VectorSlice.slice -> cursor
```

`fromSlice lim sl` constructs a bounded cursor over `sl` enforcing `lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) if `Word8VectorSlice.length sl > #maxBytes lim`.

### <a name="val-remaining"></a>`remaining`

```sml
val remaining : cursor -> int
```

`remaining c` returns the number of unread bytes in `c`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : cursor -> bool
```

`isEmpty c` returns `true` iff `remaining c = 0`.

### <a name="val-readtag"></a>`readTag`

```sml
val readTag : limits -> cursor -> (IntInf.int * wire_type * cursor) option
```

`readTag lim c` reads the next `(fieldNumber, wireType)` tag using 31-bit-safe [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) field numbers, or `NONE` at end-of-cursor.

**Raises** [`Error`](#exn-error) on malformed tag, unsupported group, or invalid wire type.

### <a name="val-readvarint"></a>`readVarint`

```sml
val readVarint : cursor -> IntInf.int * cursor
```

`readVarint c` reads an unsigned 64-bit base-128 varint (at most 10 bytes).

**Raises** [`Error`](#exn-error) with [`InvalidVarint`](#con-invalidvarint) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readsigned64"></a>`readSigned64`

```sml
val readSigned64 : cursor -> IntInf.int * cursor
```

`readSigned64 c` reads a two's-complement 64-bit varint (`int64`).

**Raises** [`Error`](#exn-error) with [`InvalidVarint`](#con-invalidvarint) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readsint64"></a>`readSint64`

```sml
val readSint64 : cursor -> IntInf.int * cursor
```

`readSint64 c` reads a ZigZag-encoded signed 64-bit varint (`sint64`).

**Raises** [`Error`](#exn-error) with [`InvalidVarint`](#con-invalidvarint) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readsigned32"></a>`readSigned32`

```sml
val readSigned32 : cursor -> Int32.int * cursor
```

`readSigned32 c` reads a 32-bit signed varint validated to `[-2^31, 2^31 - 1]`.

**Raises** [`Error`](#exn-error) with [`IntRangeOverflow`](#con-intrangeoverflow) or [`InvalidVarint`](#con-invalidvarint).

### <a name="val-readbool"></a>`readBool`

```sml
val readBool : cursor -> bool * cursor
```

`readBool c` reads a boolean varint (`0` \= `false`, non-zero = `true`).

**Raises** [`Error`](#exn-error) with [`InvalidVarint`](#con-invalidvarint) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readfixed32"></a>`readFixed32`

```sml
val readFixed32 : cursor -> Word32.word * cursor
```

`readFixed32 c` reads a little-endian 32-bit unsigned word.

**Raises** [`Error`](#exn-error) with [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readfixed64"></a>`readFixed64`

```sml
val readFixed64 : cursor -> Word64.word * cursor
```

`readFixed64 c` reads a little-endian 64-bit unsigned word.

**Raises** [`Error`](#exn-error) with [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readfloat32"></a>`readFloat32`

```sml
val readFloat32 : cursor -> real * cursor
```

`readFloat32 c` reads a little-endian IEEE-754 binary32 float promoted to [`real`](../../basis/sig/REAL.md#val-fromint).

**Raises** [`Error`](#exn-error) with [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readfloat64"></a>`readFloat64`

```sml
val readFloat64 : cursor -> real * cursor
```

`readFloat64 c` reads a little-endian IEEE-754 binary64 float.

**Raises** [`Error`](#exn-error) with [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readbytesslice"></a>`readBytesSlice`

```sml
val readBytesSlice : limits -> cursor -> Word8VectorSlice.slice * cursor
```

`readBytesSlice lim c` reads a length-delimited payload slice bounded by `#maxFieldBytes lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readstring"></a>`readString`

```sml
val readString : limits -> cursor -> string * cursor
```

`readString lim c` reads a length-delimited string bounded by `#maxFieldBytes lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readpackedvarints"></a>`readPackedVarints`

```sml
val readPackedVarints : limits -> cursor -> IntInf.int vector * cursor
```

`readPackedVarints lim c` reads a packed repeated varint field bounded by `#maxRepeated lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded), [`InvalidVarint`](#con-invalidvarint), or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readpackedfloat32"></a>`readPackedFloat32`

```sml
val readPackedFloat32 : limits -> cursor -> real vector * cursor
```

`readPackedFloat32 lim c` reads a packed repeated IEEE-754 binary32 vector bounded by `#maxRepeated lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-readpackedfloat64"></a>`readPackedFloat64`

```sml
val readPackedFloat64 : limits -> cursor -> real vector * cursor
```

`readPackedFloat64 lim c` reads a packed repeated IEEE-754 binary64 vector bounded by `#maxRepeated lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) or [`TruncatedInput`](#con-truncatedinput).

### <a name="val-skipfield"></a>`skipField`

```sml
val skipField : limits * int * wire_type * cursor -> cursor
```

`skipField (lim, depth, wt, c)` skips one field of wire type `wt` respecting `#maxDepth lim`.

**Raises** [`Error`](#exn-error) on depth overflow, malformed payload, mismatched nested group tags, or disallowed group.

### <a name="val-skipgroup"></a>`skipGroup`

```sml
val skipGroup : limits * int * IntInf.int * cursor -> cursor
```

`skipGroup (lim, depth, fieldNum, c)` skips a [`StartGroup`](#con-startgroup) body until matching [`EndGroup`](#con-endgroup) for `fieldNum`.

**Raises** [`Error`](#exn-error) on depth overflow, mismatched [`EndGroup`](#con-endgroup) field number, truncation, or disallowed group.

## O(1)-memory streaming cursor over \`ByteSource\`

### <a name="type-stream_cursor"></a>`stream_cursor`

```sml
type stream_cursor
```

Bounded streaming Protobuf reader over a [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openstream"></a>`openStream`

```sml
val openStream : limits * ByteSource.source -> stream_cursor
```

`openStream (lim, src)` opens a streaming cursor over `src` bounded by `lim`.

**Raises** [`Error`](#exn-error) with [`LimitExceeded`](#con-limitexceeded) if `lim` is invalid.

### <a name="val-streamatend"></a>`streamAtEnd`

```sml
val streamAtEnd : stream_cursor -> bool
```

`streamAtEnd sc` returns `true` iff `sc` has reached end-of-stream.

### <a name="val-streamreadtag"></a>`streamReadTag`

```sml
val streamReadTag : stream_cursor -> (IntInf.int * wire_type) option
```

`streamReadTag sc` reads the next `(fieldNumber, wireType)` tag from `sc`, or `NONE` at EOF.

**Raises** [`Error`](#exn-error) on malformed tag or exceeded limits.

### <a name="val-streamreadvarint"></a>`streamReadVarint`

```sml
val streamReadVarint : stream_cursor -> IntInf.int
```

`streamReadVarint sc` reads an unsigned 64-bit varint from `sc`.

**Raises** [`Error`](#exn-error) on malformed or truncated varint.

### <a name="val-streamreadbytes"></a>`streamReadBytes`

```sml
val streamReadBytes : stream_cursor -> Word8Vector.vector
```

`streamReadBytes sc` reads a length-delimited byte vector bounded by `#maxFieldBytes`.

**Raises** [`Error`](#exn-error) on oversized or truncated payload.

### <a name="val-streamskipfield"></a>`streamSkipField`

```sml
val streamSkipField : stream_cursor * int * wire_type -> unit
```

`streamSkipField (sc, depth, wt)` skips one field of wire type `wt` without buffering its payload.

**Raises** [`Error`](#exn-error) on depth overflow, malformed payload, mismatched nested group tags, or disallowed group.

### <a name="val-streamskipgroup"></a>`streamSkipGroup`

```sml
val streamSkipGroup : stream_cursor * int * IntInf.int -> unit
```

`streamSkipGroup (sc, depth, fieldNum)` skips a [`StartGroup`](#con-startgroup) body until matching [`EndGroup`](#con-endgroup) for `fieldNum`.

**Raises** [`Error`](#exn-error) on depth overflow, mismatched [`EndGroup`](#con-endgroup) field number, truncation, or disallowed group.

## Wire encoding into \`ByteBuf\`

### <a name="val-pushtag"></a>`pushTag`

```sml
val pushTag : ByteBuf.t * IntInf.int * wire_type -> unit
```

`pushTag (buf, fieldNum, wt)` appends an encoded Protobuf `(fieldNum, wt)` tag to `buf`.

**Raises** [`Error`](#exn-error) with [`InvalidTag`](#con-invalidtag) if `fieldNum <= 0` or `fieldNum >= 2^29`.

### <a name="val-pushvarint"></a>`pushVarint`

```sml
val pushVarint : ByteBuf.t * IntInf.int -> unit
```

`pushVarint (buf, u)` appends unsigned 64-bit varint `u` to `buf`.

**Raises** [`Error`](#exn-error) with [`IntRangeOverflow`](#con-intrangeoverflow) if `u < 0` or `u >= 2^64`.

### <a name="val-pushfieldvarint"></a>`pushFieldVarint`

```sml
val pushFieldVarint : ByteBuf.t * IntInf.int * IntInf.int -> unit
```

`pushFieldVarint (buf, fieldNum, u)` appends a varint field `(fieldNum, u)` to `buf`.

### <a name="val-pushfieldsint64"></a>`pushFieldSint64`

```sml
val pushFieldSint64 : ByteBuf.t * IntInf.int * IntInf.int -> unit
```

`pushFieldSint64 (buf, fieldNum, n)` appends a ZigZag-encoded `sint64` field to `buf`.

### <a name="val-pushfieldbool"></a>`pushFieldBool`

```sml
val pushFieldBool : ByteBuf.t * IntInf.int * bool -> unit
```

`pushFieldBool (buf, fieldNum, b)` appends a boolean field to `buf`.

### <a name="val-pushfieldfixed32"></a>`pushFieldFixed32`

```sml
val pushFieldFixed32 : ByteBuf.t * IntInf.int * Word32.word -> unit
```

`pushFieldFixed32 (buf, fieldNum, w)` appends a 32-bit fixed field to `buf`.

### <a name="val-pushfieldfixed64"></a>`pushFieldFixed64`

```sml
val pushFieldFixed64 : ByteBuf.t * IntInf.int * Word64.word -> unit
```

`pushFieldFixed64 (buf, fieldNum, w)` appends a 64-bit fixed field to `buf`.

### <a name="val-pushfieldfloat32"></a>`pushFieldFloat32`

```sml
val pushFieldFloat32 : ByteBuf.t * IntInf.int * real -> unit
```

`pushFieldFloat32 (buf, fieldNum, x)` appends an IEEE-754 binary32 field to `buf`.

### <a name="val-pushfieldfloat64"></a>`pushFieldFloat64`

```sml
val pushFieldFloat64 : ByteBuf.t * IntInf.int * real -> unit
```

`pushFieldFloat64 (buf, fieldNum, x)` appends an IEEE-754 binary64 field to `buf`.

### <a name="val-pushfieldbytes"></a>`pushFieldBytes`

```sml
val pushFieldBytes : ByteBuf.t * IntInf.int * Word8Vector.vector -> unit
```

`pushFieldBytes (buf, fieldNum, bytes)` appends a length-delimited byte vector field to `buf`.

### <a name="val-pushfieldstring"></a>`pushFieldString`

```sml
val pushFieldString : ByteBuf.t * IntInf.int * string -> unit
```

`pushFieldString (buf, fieldNum, s)` appends a length-delimited string field to `buf`.

---

<sub>Generated by runedoc from lib/protobuf/proto\_wire\_sig.sml; do not edit.</sub>
