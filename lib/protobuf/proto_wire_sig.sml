(* Bounded pure-SML Protobuf v2/v3 wire-format codec over slices and streams.

   Supports in-memory byte slices, O(1)-memory `ByteSource` streaming, ZigZag
   signed integers, packed repeated fields, 31-bit-safe `IntInf.int` tags and
   lengths, adversarial resource limits, and `ByteBuf` wire encoding.

   Area: Data formats

   Equivalents: Google `protobuf` wire format (`CodedInputStream`/`CodedOutputStream`);
   Rust `prost::encoding`; Go `google.golang.org/protobuf/encoding/protowire`. *)
signature PROTO_WIRE =
sig
  (* ---- Wire types, errors, and limits ---- *)

  (* Protobuf wire-type discriminant (`0`..`5`). *)
  datatype wire_type =
      Varint
    | Fixed64
    | Bytes
    | StartGroup
    | EndGroup
    | Fixed32

  (* Structured diagnostic classification for Protobuf wire decoding and limits. *)
  datatype error_code =
      InvalidVarint
    | InvalidTag
    | InvalidWireType
    | TruncatedInput
    | TrailingBytes
    | IntRangeOverflow
    | UnsupportedGroup
    | LimitExceeded

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on malformed Protobuf wire data or exceeded limits. *)
  exception Error of info

  (* Resource ceilings protecting decoders against nesting and pre-allocation bombs. *)
  type limits = {
    maxBytes : IntInf.int,
    maxDepth : int,
    maxFieldBytes : IntInf.int,
    maxRepeated : int,
    allowGroups : bool
  }

  (* Default workstation resource limits (`allowGroups = false`). *)
  val defaultLimits : limits

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strictLimits : limits

  (* `validateLimits lim` raises `Error` if any cap in `lim` is non-positive.

     Raises: `Error` with `LimitExceeded` if any numeric cap is `<= 0`. *)
  val validateLimits : limits -> unit

  (* `codeToString c` returns the canonical ASCII name of error code `c`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a

  (* ---- ZigZag and signed integer conversions ---- *)

  (* `zigzagEncode n` encodes signed integer `n` using Protobuf ZigZag mapping. *)
  val zigzagEncode : IntInf.int -> IntInf.int

  (* `zigzagDecode u` decodes unsigned ZigZag integer `u` to a signed integer.

     Raises: `Error` with `IntRangeOverflow` if `u < 0`. *)
  val zigzagDecode : IntInf.int -> IntInf.int

  (* ---- In-memory slice cursor ---- *)

  (* Immutable cursor over a bounded byte slice. *)
  type cursor

  (* `fromVector lim v` constructs a bounded cursor over `v` enforcing `lim`.

     Raises: `Error` with `LimitExceeded` if `Word8Vector.length v > #maxBytes lim`. *)
  val fromVector : limits -> Word8Vector.vector -> cursor

  (* `fromSlice lim sl` constructs a bounded cursor over `sl` enforcing `lim`.

     Raises: `Error` with `LimitExceeded` if `Word8VectorSlice.length sl > #maxBytes lim`. *)
  val fromSlice : limits -> Word8VectorSlice.slice -> cursor

  (* `remaining c` returns the number of unread bytes in `c`. *)
  val remaining : cursor -> int

  (* `isEmpty c` returns `true` iff `remaining c = 0`. *)
  val isEmpty : cursor -> bool

  (* `readTag lim c` reads the next `(fieldNumber, wireType)` tag using 31-bit-safe `IntInf.int` field numbers, or `NONE` at end-of-cursor.

     Raises: `Error` on malformed tag, unsupported group, or invalid wire type. *)
  val readTag : limits -> cursor -> (IntInf.int * wire_type * cursor) option

  (* `readVarint c` reads an unsigned 64-bit base-128 varint (at most 10 bytes).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readVarint : cursor -> IntInf.int * cursor

  (* `readSigned64 c` reads a two's-complement 64-bit varint (`int64`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readSigned64 : cursor -> IntInf.int * cursor

  (* `readSint64 c` reads a ZigZag-encoded signed 64-bit varint (`sint64`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readSint64 : cursor -> IntInf.int * cursor

  (* `readSigned32 c` reads a 32-bit signed varint validated to `[-2^31, 2^31 - 1]`.

     Raises: `Error` with `IntRangeOverflow` or `InvalidVarint`. *)
  val readSigned32 : cursor -> Int32.int * cursor

  (* `readBool c` reads a boolean varint (`0` = `false`, non-zero = `true`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readBool : cursor -> bool * cursor

  (* `readFixed32 c` reads a little-endian 32-bit unsigned word.

     Raises: `Error` with `TruncatedInput`. *)
  val readFixed32 : cursor -> Word32.word * cursor

  (* `readFixed64 c` reads a little-endian 64-bit unsigned word.

     Raises: `Error` with `TruncatedInput`. *)
  val readFixed64 : cursor -> Word64.word * cursor

  (* `readFloat32 c` reads a little-endian IEEE-754 binary32 float promoted to `real`.

     Raises: `Error` with `TruncatedInput`. *)
  val readFloat32 : cursor -> real * cursor

  (* `readFloat64 c` reads a little-endian IEEE-754 binary64 float.

     Raises: `Error` with `TruncatedInput`. *)
  val readFloat64 : cursor -> real * cursor

  (* `readBytesSlice lim c` reads a length-delimited payload slice bounded by `#maxFieldBytes lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readBytesSlice : limits -> cursor -> Word8VectorSlice.slice * cursor

  (* `readString lim c` reads a length-delimited string bounded by `#maxFieldBytes lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readString : limits -> cursor -> string * cursor

  (* `readPackedVarints lim c` reads a packed repeated varint field bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded`, `InvalidVarint`, or `TruncatedInput`. *)
  val readPackedVarints : limits -> cursor -> IntInf.int vector * cursor

  (* `readPackedFloat32 lim c` reads a packed repeated IEEE-754 binary32 vector bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readPackedFloat32 : limits -> cursor -> real vector * cursor

  (* `readPackedFloat64 lim c` reads a packed repeated IEEE-754 binary64 vector bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readPackedFloat64 : limits -> cursor -> real vector * cursor

  (* `skipField (lim, depth, wt, c)` skips one field of wire type `wt` respecting `#maxDepth lim`.

     Raises: `Error` on depth overflow, malformed payload, mismatched nested group tags, or disallowed group. *)
  val skipField : limits * int * wire_type * cursor -> cursor

  (* `skipGroup (lim, depth, fieldNum, c)` skips a `StartGroup` body until matching `EndGroup` for `fieldNum`.

     Raises: `Error` on depth overflow, mismatched `EndGroup` field number, truncation, or disallowed group. *)
  val skipGroup : limits * int * IntInf.int * cursor -> cursor

  (* ---- O(1)-memory streaming cursor over `ByteSource` ---- *)

  (* Bounded streaming Protobuf reader over a `ByteSource.source`. *)
  type stream_cursor

  (* `openStream (lim, src)` opens a streaming cursor over `src` bounded by `lim`.

     Raises: `Error` with `LimitExceeded` if `lim` is invalid. *)
  val openStream : limits * ByteSource.source -> stream_cursor

  (* `streamAtEnd sc` returns `true` iff `sc` has reached end-of-stream. *)
  val streamAtEnd : stream_cursor -> bool

  (* `streamReadTag sc` reads the next `(fieldNumber, wireType)` tag from `sc`, or `NONE` at EOF.

     Raises: `Error` on malformed tag or exceeded limits. *)
  val streamReadTag : stream_cursor -> (IntInf.int * wire_type) option

  (* `streamReadVarint sc` reads an unsigned 64-bit varint from `sc`.

     Raises: `Error` on malformed or truncated varint. *)
  val streamReadVarint : stream_cursor -> IntInf.int

  (* `streamReadBytes sc` reads a length-delimited byte vector bounded by `#maxFieldBytes`.

     Raises: `Error` on oversized or truncated payload. *)
  val streamReadBytes : stream_cursor -> Word8Vector.vector

  (* `streamSkipField (sc, depth, wt)` skips one field of wire type `wt` without buffering its payload.

     Raises: `Error` on depth overflow, malformed payload, mismatched nested group tags, or disallowed group. *)
  val streamSkipField : stream_cursor * int * wire_type -> unit

  (* `streamSkipGroup (sc, depth, fieldNum)` skips a `StartGroup` body until matching `EndGroup` for `fieldNum`.

     Raises: `Error` on depth overflow, mismatched `EndGroup` field number, truncation, or disallowed group. *)
  val streamSkipGroup : stream_cursor * int * IntInf.int -> unit

  (* ---- Wire encoding into `ByteBuf` ---- *)

  (* `pushTag (buf, fieldNum, wt)` appends an encoded Protobuf `(fieldNum, wt)` tag to `buf`.

     Raises: `Error` with `InvalidTag` if `fieldNum <= 0` or `fieldNum >= 2^29`. *)
  val pushTag : ByteBuf.t * IntInf.int * wire_type -> unit

  (* `pushVarint (buf, u)` appends unsigned 64-bit varint `u` to `buf`.

     Raises: `Error` with `IntRangeOverflow` if `u < 0` or `u >= 2^64`. *)
  val pushVarint : ByteBuf.t * IntInf.int -> unit

  (* `pushFieldVarint (buf, fieldNum, u)` appends a varint field `(fieldNum, u)` to `buf`. *)
  val pushFieldVarint : ByteBuf.t * IntInf.int * IntInf.int -> unit

  (* `pushFieldSint64 (buf, fieldNum, n)` appends a ZigZag-encoded `sint64` field to `buf`. *)
  val pushFieldSint64 : ByteBuf.t * IntInf.int * IntInf.int -> unit

  (* `pushFieldBool (buf, fieldNum, b)` appends a boolean field to `buf`. *)
  val pushFieldBool : ByteBuf.t * IntInf.int * bool -> unit

  (* `pushFieldFixed32 (buf, fieldNum, w)` appends a 32-bit fixed field to `buf`. *)
  val pushFieldFixed32 : ByteBuf.t * IntInf.int * Word32.word -> unit

  (* `pushFieldFixed64 (buf, fieldNum, w)` appends a 64-bit fixed field to `buf`. *)
  val pushFieldFixed64 : ByteBuf.t * IntInf.int * Word64.word -> unit

  (* `pushFieldFloat32 (buf, fieldNum, x)` appends an IEEE-754 binary32 field to `buf`. *)
  val pushFieldFloat32 : ByteBuf.t * IntInf.int * real -> unit

  (* `pushFieldFloat64 (buf, fieldNum, x)` appends an IEEE-754 binary64 field to `buf`. *)
  val pushFieldFloat64 : ByteBuf.t * IntInf.int * real -> unit

  (* `pushFieldBytes (buf, fieldNum, bytes)` appends a length-delimited byte vector field to `buf`. *)
  val pushFieldBytes : ByteBuf.t * IntInf.int * Word8Vector.vector -> unit

  (* `pushFieldString (buf, fieldNum, s)` appends a length-delimited string field to `buf`. *)
  val pushFieldString : ByteBuf.t * IntInf.int * string -> unit
end
