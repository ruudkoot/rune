# signature TAR_STREAM

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; **TAR_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_stream\_sig.sml](../../../../lib/tar/tar_stream_sig.sml) |

## Synopsis

```sml
signature TAR_STREAM
structure TarStream :> TAR_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TarStream`](../str/TarStream.md) | Constant-memory non-seeking TAR streaming writer and 1-byte-chunk-invariant pull reader supporting all dialects, sparse files, and outer compressions. | [lib/tar/tar\_stream.sml](../../../../lib/tar/tar_stream.sml) |

Constant-memory non-seeking TAR streaming writer and 1-byte-chunk pull reader.

Supports raw `.tar` and streaming `.tar.{gz,bz2,xz,zst,lz4}`, PAX 1.0 sparse
entries, raw entry copying, and sequential pull reading directly off pipes.

## Contents

[Streaming Writer](#streaming-writer) &middot;
[Streaming Pull Reader (O(1) Memory, 1-Byte Chunk Invariant)](#streaming-pull-reader-o1-memory-1-byte-chunk-invariant)

## Interface

<pre>
signature TAR_STREAM =
sig
  type <a href="#type-writer">writer</a>
  type <a href="#type-entry_writer">entry_writer</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-stream_entry">stream_entry</a>
  type <a href="#type-stream_summary">stream_summary</a> = {
    <a href="#fld-stream_summary.entriesread">entriesRead</a> : int,
    <a href="#fld-stream_summary.compression">compression</a> : TarCodec.compression
  }
  val <a href="#val-newwriter">newWriter</a> : Tar.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writetofile">writeToFile</a> : Tar.write_options -&gt; string -&gt; writer
  val <a href="#val-writetooutstream">writeToOutstream</a> : Tar.write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : Tar.write_options -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-addentry">addEntry</a> : writer -&gt; Tar.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addsparseentry">addSparseEntry</a> :
    writer -&gt; {
      <a href="#fld-addsparseentry.header">header</a> : Tar.entry_header,
      <a href="#fld-addsparseentry.realsize">realSize</a> : IntInf.int,
      <a href="#fld-addsparseentry.regions">regions</a> : {offset : IntInf.int, data : Word8Vector.vector} list
    } -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : writer -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : writer -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-addhardlink">addHardlink</a> : writer -&gt; {<a href="#fld-addhardlink.name">name</a> : string, <a href="#fld-addhardlink.target">target</a> : string} -&gt; unit
  val <a href="#val-beginentry">beginEntry</a> : writer -&gt; Tar.entry_header * IntInf.int -&gt; entry_writer
  val <a href="#val-writechunk">writeChunk</a> : entry_writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-endentry">endEntry</a> : entry_writer -&gt; unit
  val <a href="#val-copyrawentry">copyRawEntry</a> : writer -&gt; Tar.archive * Tar.entry * Tar.entry_header option -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-newreader">newReader</a> : Tar.read_options -&gt; (unit -&gt; Word8Vector.vector) -&gt; reader
  val <a href="#val-readfrominstream">readFromInstream</a> : Tar.read_options -&gt; BinIO.instream -&gt; reader
  val <a href="#val-readfrombytes">readFromBytes</a> : Tar.read_options -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-nextentry">nextEntry</a> : reader -&gt; stream_entry option
  val <a href="#val-entryinfo">entryInfo</a> : stream_entry -&gt; TarFormat.header
  val <a href="#val-readchunk">readChunk</a> : stream_entry * int -&gt; Word8Vector.vector
  val <a href="#val-readall">readAll</a> : stream_entry -&gt; Word8Vector.vector
  val <a href="#val-skipentry">skipEntry</a> : stream_entry -&gt; unit
  val <a href="#val-finishreader">finishReader</a> : reader -&gt; stream_summary
end
</pre>

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable streaming TAR writer.

### <a name="type-entry_writer"></a>`entry_writer`

```sml
type entry_writer
```

Mutable streaming handle for writing one entry's chunks in O(1) memory.

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable pull-based sequential TAR reader (auto-detects outer compression).

### <a name="type-stream_entry"></a>`stream_entry`

```sml
type stream_entry
```

Handle for reading one streamed entry's logical bytes sequentially.

### <a name="type-stream_summary"></a>`stream_summary`

```sml
type stream_summary = {
  entriesRead : int,
  compression : TarCodec.compression
}
```

Summary returned by [`finishReader`](#val-finishreader).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_summary.entriesread"></a>`entriesRead` | `int` |  |
| <a name="fld-stream_summary.compression"></a>`compression` | `TarCodec.compression` |  |

## Streaming Writer

### <a name="val-newwriter"></a>`newWriter`

```sml
val newWriter : Tar.write_options -> ByteSink.sink -> writer
```

`newWriter opts sink` creates a constant-memory streaming TAR writer targeting `sink` (seekable or non-seekable pipe).

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : Tar.write_options -> string -> writer
```

`writeToFile opts path` opens `path` and returns a streaming TAR writer.

### <a name="val-writetooutstream"></a>`writeToOutstream`

```sml
val writeToOutstream : Tar.write_options -> BinIO.outstream -> writer
```

`writeToOutstream opts outs` wraps a non-seekable [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a streaming TAR writer.

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : Tar.write_options -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the tarball bytes.

**Example** `let val (w, done) = writeToBytes Tar.defaultWriteOptions in addEntry w (Tar.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Tar.entryCount (Tar.openBytes (done ())) end = 1`

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : writer -> Tar.entry_header * Word8Vector.vector -> unit
```

`addEntry w (hdr, data)` writes one whole entry to `w`.

### <a name="val-addsparseentry"></a>`addSparseEntry`

```sml
val addSparseEntry :
  writer -> {
    header : Tar.entry_header,
    realSize : IntInf.int,
    regions : {offset : IntInf.int, data : Word8Vector.vector} list
  } -> unit
```

`addSparseEntry w {header, realSize, regions}` writes a GNU PAX 1.0 sparse file whose allocated data spans are `regions`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsparseentry.header"></a>`header` | `Tar.entry_header` |  |
| <a name="fld-addsparseentry.realsize"></a>`realSize` | `IntInf.int` |  |
| <a name="fld-addsparseentry.regions"></a>`regions` | `{offset : IntInf.int, data : Word8Vector.vector} list` |  |

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : writer -> string -> unit
```

`addDirectory w name` writes a directory entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink w {name, target, mtime}` writes a symbolic link entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-addhardlink"></a>`addHardlink`

```sml
val addHardlink : writer -> {name : string, target : string} -> unit
```

`addHardlink w {name, target}` writes a hard link entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addhardlink.name"></a>`name` | `string` |  |
| <a name="fld-addhardlink.target"></a>`target` | `string` |  |

### <a name="val-beginentry"></a>`beginEntry`

```sml
val beginEntry : writer -> Tar.entry_header * IntInf.int -> entry_writer
```

`beginEntry w (hdr, size)` begins streaming exactly `size` uncompressed bytes in O(1) memory.

### <a name="val-writechunk"></a>`writeChunk`

```sml
val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
```

`writeChunk (ew, sl)` streams uncompressed slice `sl` into `ew`.

### <a name="val-endentry"></a>`endEntry`

```sml
val endEntry : entry_writer -> unit
```

`endEntry ew` asserts exact [`size`](../../basis/sig/STRING.md#val-size) bytes were written, emits 512-byte padding, and closes `ew`.

### <a name="val-copyrawentry"></a>`copyRawEntry`

```sml
val copyRawEntry : writer -> Tar.archive * Tar.entry * Tar.entry_header option -> unit
```

`copyRawEntry w (arch, e, overrideOpt)` copies `e`'s payload directly from `arch` into `w` in constant memory with optional header override.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` emits the 1024-byte zero EOA trailer, finishes outer compression, flushes, and closes the sink.

## Streaming Pull Reader (O(1) Memory, 1-Byte Chunk Invariant)

### <a name="val-newreader"></a>`newReader`

```sml
val newReader : Tar.read_options -> (unit -> Word8Vector.vector) -> reader
```

`newReader opts pullChunk` creates a sequential pull reader over `pullChunk` (auto-detecting outer compression from leading bytes).

### <a name="val-readfrominstream"></a>`readFromInstream`

```sml
val readFromInstream : Tar.read_options -> BinIO.instream -> reader
```

`readFromInstream opts ins` creates a sequential pull reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream).

### <a name="val-readfrombytes"></a>`readFromBytes`

```sml
val readFromBytes : Tar.read_options -> Word8Vector.vector -> reader
```

`readFromBytes opts data` creates a sequential pull reader over `data`.

### <a name="val-nextentry"></a>`nextEntry`

```sml
val nextEntry : reader -> stream_entry option
```

`nextEntry r` advances to the next member header in `r`, returning `NONE` at EOA.

### <a name="val-entryinfo"></a>`entryInfo`

```sml
val entryInfo : stream_entry -> TarFormat.header
```

`entryInfo se` returns the decoded [`TarFormat.header`](../sig/TAR_FORMAT.md#type-header) of `se`.

### <a name="val-readchunk"></a>`readChunk`

```sml
val readChunk : stream_entry * int -> Word8Vector.vector
```

`readChunk (se, maxBytes)` reads up to `maxBytes` logical bytes from `se` (expanding sparse holes in O(1) memory).

### <a name="val-readall"></a>`readAll`

```sml
val readAll : stream_entry -> Word8Vector.vector
```

`readAll se` drains all remaining logical bytes of `se`.

### <a name="val-skipentry"></a>`skipEntry`

```sml
val skipEntry : stream_entry -> unit
```

`skipEntry se` skips any unread payload and padding bytes of `se`.

### <a name="val-finishreader"></a>`finishReader`

```sml
val finishReader : reader -> stream_summary
```

`finishReader r` drains to EOA, verifies outer stream integrity/checksums, and returns [`stream_summary`](#type-stream_summary).

---

<sub>Generated by runedoc from lib/tar/tar\_stream\_sig.sml; do not edit.</sub>
