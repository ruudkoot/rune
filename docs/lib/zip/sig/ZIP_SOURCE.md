# signature ZIP_SOURCE

[ZIP archives](../README.md) &rsaquo; Compression &rsaquo; **ZIP_SOURCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_source\_sig.sml](../../../../lib/zip/zip_source_sig.sml) |

## Synopsis

```sml
signature ZIP_SOURCE
structure ZipSource :> ZIP_SOURCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipSource`](../str/ZipSource.md) | Cross-platform 64-bit random-access byte sources and seekable/streaming byte sinks over `Word8Vector` and standard Basis `BinPrimIO`. | [lib/zip/zip\_source.sml](../../../../lib/zip/zip_source.sml) |

Cross-platform 64-bit random-access byte sources and seekable/streaming
byte sinks for `lib/zip`.

Supports in-memory [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector), standard Basis [`BinPrimIO`](../../basis/str/BinPrimIO.md) disk
files (portable across Linux, macOS, and Windows), and caller-supplied
custom readers and writers.

## Interface

<pre>
signature ZIP_SOURCE =
sig
  type <a href="#type-source">source</a>
  type <a href="#type-sink">sink</a>
  val <a href="#val-frombytes">fromBytes</a> : Word8Vector.vector -&gt; source
  val <a href="#val-fromfile">fromFile</a> : string -&gt; source
  val <a href="#val-fromreader">fromReader</a> : {
    <a href="#fld-fromreader.size">size</a> : IntInf.int,
    <a href="#fld-fromreader.readat">readAt</a> : IntInf.int * int -&gt; Word8Vector.vector,
    <a href="#fld-fromreader.close">close</a> : unit -&gt; unit
  } -&gt; source
  val <a href="#val-size">size</a> : source -&gt; IntInf.int
  val <a href="#val-readat">readAt</a> : source * IntInf.int * int -&gt; Word8Vector.vector
  val <a href="#val-readexact">readExact</a> : source * IntInf.int * int -&gt; Word8Vector.vector
  val <a href="#val-closesource">closeSource</a> : source -&gt; unit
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
  val <a href="#val-patchat">patchAt</a> : sink * IntInf.int * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-flushsink">flushSink</a> : sink -&gt; unit
  val <a href="#val-closesink">closeSink</a> : sink -&gt; unit
end
</pre>

### <a name="type-source"></a>`source`

```sml
type source
```

A random-access read-only byte source with known total byte size.

### <a name="type-sink"></a>`sink`

```sml
type sink
```

A sequential byte sink with optional random-access backpatching support.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : Word8Vector.vector -> source
```

`fromBytes v` wraps `v` as a zero-copy in-memory random-access source.

**Example** `size (fromBytes (Byte.stringToBytes "PK")) = IntInf.fromInt 2`

### <a name="val-fromfile"></a>`fromFile`

```sml
val fromFile : string -> source
```

`fromFile path` opens `path` for 64-bit random-access reading via [`BinPrimIO`](../../basis/str/BinPrimIO.md).

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) / [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr) if `path` cannot be opened or is not seekable.

### <a name="val-fromreader"></a>`fromReader`

```sml
val fromReader : {
  size : IntInf.int,
  readAt : IntInf.int * int -> Word8Vector.vector,
  close : unit -> unit
} -> source
```

`fromReader {size, readAt, close}` wraps a custom random-access reader.

`readAt (offset, len)` must return up to `len` bytes starting at `offset`
(a shorter vector indicates EOF).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromreader.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-fromreader.readat"></a>`readAt` | `IntInf.int * int -> Word8Vector.vector` |  |
| <a name="fld-fromreader.close"></a>`close` | `unit -> unit` |  |

### <a name="val-size"></a>`size`

```sml
val size : source -> IntInf.int
```

`size src` returns the total byte length of `src`.

### <a name="val-readat"></a>`readAt`

```sml
val readAt : source * IntInf.int * int -> Word8Vector.vector
```

`readAt (src, offset, len)` reads up to `len` bytes from `src` starting at `offset`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `offset < 0` or `len < 0`.

### <a name="val-readexact"></a>`readExact`

```sml
val readExact : source * IntInf.int * int -> Word8Vector.vector
```

`readExact (src, offset, len)` reads exactly `len` bytes starting at `offset`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if fewer than `len` bytes are available.

### <a name="val-closesource"></a>`closeSource`

```sml
val closeSource : source -> unit
```

`closeSource src` releases any underlying OS handle (idempotent).

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : unit -> sink * (unit -> Word8Vector.vector)
```

`toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

**Example** `let val (s, finish) = toBytes () in writeBytes (s, Byte.stringToBytes "ab"); patchAt (s, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "Z")); Byte.bytesToString (finish ()) end = "Zb"`

### <a name="val-tobytesbounded"></a>`toBytesBounded`

```sml
val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)
```

`toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`.

### <a name="val-tofile"></a>`toFile`

```sml
val toFile : string -> sink
```

`toFile path` opens or truncates `path` as a seekable binary file sink.

### <a name="val-tooutstream"></a>`toOutstream`

```sml
val toOutstream : BinIO.outstream -> sink
```

`toOutstream out` wraps a sequential (non-seekable) [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a streaming sink.

Does not close `out` when [`closeSink`](#val-closesink) is called.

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

`position s` returns the total number of sequential bytes written to `s`.

### <a name="val-isseekable"></a>`isSeekable`

```sml
val isSeekable : sink -> bool
```

`isSeekable s` is `true` iff `s` supports [`patchAt`](#val-patchat).

### <a name="val-writeslice"></a>`writeSlice`

```sml
val writeSlice : sink * Word8VectorSlice.slice -> unit
```

`writeSlice (s, sl)` appends `sl` to `s`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : sink * Word8Vector.vector -> unit
```

`writeBytes (s, v)` appends `v` to `s`.

### <a name="val-patchat"></a>`patchAt`

```sml
val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit
```

`patchAt (s, offset, sl)` overwrites bytes at `offset` on a seekable sink and restores the write cursor.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if `s` is not seekable.

### <a name="val-flushsink"></a>`flushSink`

```sml
val flushSink : sink -> unit
```

`flushSink s` flushes buffered output to the underlying device.

### <a name="val-closesink"></a>`closeSink`

```sml
val closeSink : sink -> unit
```

`closeSink s` flushes and closes `s` (idempotent).

---

<sub>Generated by runedoc from lib/zip/zip\_source\_sig.sml; do not edit.</sub>
