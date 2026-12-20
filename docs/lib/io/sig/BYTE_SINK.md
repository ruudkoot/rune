# signature BYTE_SINK

[I/O](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **BYTE_SINK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/io/byte\_sink\_sig.sml](../../../../lib/io/byte_sink_sig.sml) |

## Synopsis

```sml
signature BYTE_SINK
structure ByteSink :> BYTE_SINK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ByteSink`](../str/ByteSink.md) | Sequential and seekable byte sinks with bounded in-memory buffers and fixed-memory range copying (promoted from `lib/archive` `ArchiveIo`). | [lib/io/byte\_sink.sml](../../../../lib/io/byte_sink.sml) |

Sequential and seekable byte sinks with bounded in-memory buffers and
fixed-memory range copying (promoted from `lib/archive` `ArchiveIo`).

## Interface

<pre>
signature BYTE_SINK =
sig
  type <a href="#type-sink">sink</a>
  exception <a href="#exn-capacityexceeded">CapacityExceeded</a>
  val <a href="#val-tobytes">toBytes</a> : unit -&gt; sink * (unit -&gt; Word8Vector.vector)
  val <a href="#val-tobytesbounded">toBytesBounded</a> : int -&gt; sink * (unit -&gt; Word8Vector.vector)
  val <a href="#val-tofile">toFile</a> : string -&gt; sink
  val <a href="#val-tooutstream">toOutstream</a> : BinIO.outstream -&gt; sink
  val <a href="#val-towriter">toWriter</a> : {
    <a href="#fld-towriter.write">write</a> : Word8VectorSlice.slice -&gt; unit,
    <a href="#fld-towriter.seekandwrite">seekAndWrite</a> : (IntInf.int * Word8VectorSlice.slice -&gt; unit) option,
    <a href="#fld-towriter.flush">flush</a> : unit -&gt; unit,
    <a href="#fld-towriter.close">close</a> : unit -&gt; unit
  } -&gt; sink
  val <a href="#val-position">position</a> : sink -&gt; IntInf.int
  val <a href="#val-isseekable">isSeekable</a> : sink -&gt; bool
  val <a href="#val-writeslice">writeSlice</a> : sink * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-writebytes">writeBytes</a> : sink * Word8Vector.vector -&gt; unit
  val <a href="#val-writestring">writeString</a> : sink * string -&gt; unit
  val <a href="#val-patchat">patchAt</a> : sink * IntInf.int * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-flush">flush</a> : sink -&gt; unit
  val <a href="#val-close">close</a> : sink -&gt; unit
  val <a href="#val-copyrange">copyRange</a> : {
    <a href="#fld-copyrange.src">src</a> : ByteSource.source,
    <a href="#fld-copyrange.offset">offset</a> : IntInf.int,
    <a href="#fld-copyrange.length">length</a> : IntInf.int,
    <a href="#fld-copyrange.dst">dst</a> : sink
  } -&gt; unit
end
</pre>

### <a name="type-sink"></a>`sink`

```sml
type sink
```

A sequential byte sink with optional random-access backpatching support.

### <a name="exn-capacityexceeded"></a>`CapacityExceeded`

```sml
exception CapacityExceeded
```

Raised when a bounded sink would exceed its configured `maxBytes` cap.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : unit -> sink * (unit -> Word8Vector.vector)
```

`toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

**Example** `let val (s, finish) = ByteSink.toBytes () in ByteSink.writeBytes (s, Byte.stringToBytes "hi"); Byte.bytesToString (finish ()) end = "hi"`

### <a name="val-tobytesbounded"></a>`toBytesBounded`

```sml
val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)
```

`toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`; writes exceeding `maxBytes` raise [`CapacityExceeded`](#exn-capacityexceeded).

### <a name="val-tofile"></a>`toFile`

```sml
val toFile : string -> sink
```

`toFile path` opens or truncates `path` as a seekable binary file sink.

### <a name="val-tooutstream"></a>`toOutstream`

```sml
val toOutstream : BinIO.outstream -> sink
```

`toOutstream out` wraps a sequential non-seekable [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a sink.

### <a name="val-towriter"></a>`toWriter`

```sml
val toWriter : {
  write : Word8VectorSlice.slice -> unit,
  seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
  flush : unit -> unit,
  close : unit -> unit
} -> sink
```

`toWriter {write, seekAndWrite, flush, close}` wraps a custom byte sink.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-towriter.write"></a>`write` | `Word8VectorSlice.slice -> unit` |  |
| <a name="fld-towriter.seekandwrite"></a>`seekAndWrite` | `(IntInf.int * Word8VectorSlice.slice -> unit) option` |  |
| <a name="fld-towriter.flush"></a>`flush` | `unit -> unit` |  |
| <a name="fld-towriter.close"></a>`close` | `unit -> unit` |  |

### <a name="val-position"></a>`position`

```sml
val position : sink -> IntInf.int
```

`position s` returns the total sequential bytes written to `s`.

### <a name="val-isseekable"></a>`isSeekable`

```sml
val isSeekable : sink -> bool
```

`isSeekable s` is `true` iff `s` supports [`patchAt`](#val-patchat).

### <a name="val-writeslice"></a>`writeSlice`

```sml
val writeSlice : sink * Word8VectorSlice.slice -> unit
```

`writeSlice (s, sl)` appends slice `sl` to `s`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : sink * Word8Vector.vector -> unit
```

`writeBytes (s, v)` appends vector `v` to `s`.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : sink * string -> unit
```

`writeString (s, text)` appends the raw bytes of `text` to `s`.

### <a name="val-patchat"></a>`patchAt`

```sml
val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit
```

`patchAt (s, offset, sl)` overwrites bytes at `offset` and restores the cursor.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if `s` is not seekable.

### <a name="val-flush"></a>`flush`

```sml
val flush : sink -> unit
```

`flush s` flushes buffered output to the underlying device.

### <a name="val-close"></a>`close`

```sml
val close : sink -> unit
```

`close s` flushes and closes `s` (idempotent).

### <a name="val-copyrange"></a>`copyRange`

```sml
val copyRange : {
  src : ByteSource.source,
  offset : IntInf.int,
  length : IntInf.int,
  dst : sink
} -> unit
```

`copyRange {src, offset, length, dst}` streams `length` bytes from `src` at `offset` into `dst` in fixed 64 KiB chunks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyrange.src"></a>`src` | `ByteSource.source` |  |
| <a name="fld-copyrange.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-copyrange.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-copyrange.dst"></a>`dst` | `sink` |  |

---

<sub>Generated by runedoc from lib/io/byte\_sink\_sig.sml; do not edit.</sub>
