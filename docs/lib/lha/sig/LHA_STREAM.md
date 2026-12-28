# signature LHA_STREAM

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; **LHA_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/lha/lha\_stream\_sig.sml](../../../../lib/lha/lha_stream_sig.sml) |

## Synopsis

```sml
signature LHA_STREAM
structure LhaStream :> LHA_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LhaStream`](../str/LhaStream.md) | Constant-memory sequential LHA streaming writer and 1-byte-chunk-invariant pull-based reader (docs/plans/lib/lha.md, M6). | [lib/lha/lha\_stream.sml](../../../../lib/lha/lha_stream.sml) |

Constant-memory sequential LHA streaming writer and pull-based reader.

Supports seek-backpatching, bounded pipe buffering, zero-recompression raw
entry copying, and 1-byte-chunk-invariant streaming reads across Levels 0-3.

## Contents

[Streaming Writer](#streaming-writer) &middot;
[Streaming Pull Reader](#streaming-pull-reader)

## Interface

<pre>
signature LHA_STREAM =
sig
  type <a href="#type-writer">writer</a>
  type <a href="#type-entry_writer">entry_writer</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-stream_entry">stream_entry</a>
  type <a href="#type-stream_summary">stream_summary</a> = {
    <a href="#fld-stream_summary.entriesread">entriesRead</a> : int,
    <a href="#fld-stream_summary.trailingbytes">trailingBytes</a> : IntInf.int
  }
  val <a href="#val-newwriter">newWriter</a> : Lha.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writetofile">writeToFile</a> : Lha.write_options -&gt; string -&gt; writer
  val <a href="#val-writetooutstream">writeToOutstream</a> : Lha.write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : Lha.write_options -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-addentry">addEntry</a> : writer -&gt; Lha.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : writer -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : writer -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-beginentry">beginEntry</a> : writer -&gt; Lha.entry_header -&gt; entry_writer
  val <a href="#val-writechunk">writeChunk</a> : entry_writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-endentry">endEntry</a> : entry_writer -&gt; unit
  val <a href="#val-copyrawentry">copyRawEntry</a> : writer -&gt; Lha.archive * Lha.entry -&gt; unit
  val <a href="#val-copyrawentrywith">copyRawEntryWith</a> :
    writer -&gt; Lha.archive * Lha.entry * {
      <a href="#fld-copyrawentrywith.name">name</a> : string option,
      <a href="#fld-copyrawentrywith.level">level</a> : LhaFormat.header_level option,
      <a href="#fld-copyrawentrywith.comment">comment</a> : string option,
      <a href="#fld-copyrawentrywith.mtime">mtime</a> : DateTime.instant option,
      <a href="#fld-copyrawentrywith.unixmode">unixMode</a> : Word32.word option,
      <a href="#fld-copyrawentrywith.extraheaders">extraHeaders</a> : LhaFormat.ext_header list option
    } -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-newreader">newReader</a> : Lha.read_options -&gt; (unit -&gt; Word8Vector.vector) -&gt; reader
  val <a href="#val-readfrominstream">readFromInstream</a> : Lha.read_options -&gt; BinIO.instream -&gt; reader
  val <a href="#val-readfrombytes">readFromBytes</a> : Lha.read_options -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-nextentry">nextEntry</a> : reader -&gt; stream_entry option
  val <a href="#val-entryinfo">entryInfo</a> : stream_entry -&gt; LhaFormat.header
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

Mutable streaming LHA archive writer.

### <a name="type-entry_writer"></a>`entry_writer`

```sml
type entry_writer
```

Mutable streaming handle for writing one entry's chunks.

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable pull-based sequential LHA archive reader.

### <a name="type-stream_entry"></a>`stream_entry`

```sml
type stream_entry
```

Handle for reading one streamed entry's chunks sequentially.

### <a name="type-stream_summary"></a>`stream_summary`

```sml
type stream_summary = {
  entriesRead : int,
  trailingBytes : IntInf.int
}
```

Summary returned by [`finishReader`](#val-finishreader) after reaching the End-Of-Archive byte.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_summary.entriesread"></a>`entriesRead` | `int` |  |
| <a name="fld-stream_summary.trailingbytes"></a>`trailingBytes` | `IntInf.int` |  |

## Streaming Writer

### <a name="val-newwriter"></a>`newWriter`

```sml
val newWriter : Lha.write_options -> ByteSink.sink -> writer
```

`newWriter opts sink` creates a streaming LHA writer targeting `sink`.

Backpatches headers on seekable sinks, or buffers one entry up to
`maxStreamBufferBytes` on non-seekable pipes.

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : Lha.write_options -> string -> writer
```

`writeToFile opts path` opens `path` and returns a streaming LHA writer.

### <a name="val-writetooutstream"></a>`writeToOutstream`

```sml
val writeToOutstream : Lha.write_options -> BinIO.outstream -> writer
```

`writeToOutstream opts outs` wraps a non-seekable [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a streaming LHA writer.

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : Lha.write_options -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the LHA bytes.

**Example** `let val (w, done) = writeToBytes Lha.defaultWriteOptions in addEntry w (Lha.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Lha.entryCount (Lha.openBytes (done ())) end = 1`

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : writer -> Lha.entry_header * Word8Vector.vector -> unit
```

`addEntry w (hdr, data)` writes one whole entry to `w`.

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : writer -> string -> unit
```

`addDirectory w name` writes an `-lhd-` directory entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink w {name, target, mtime}` writes a Unix `-lhd-` `S_IFLNK` `name|target` symlink entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-beginentry"></a>`beginEntry`

```sml
val beginEntry : writer -> Lha.entry_header -> entry_writer
```

`beginEntry w hdr` begins streaming a new entry into `w`.

### <a name="val-writechunk"></a>`writeChunk`

```sml
val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
```

`writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`.

### <a name="val-endentry"></a>`endEntry`

```sml
val endEntry : entry_writer -> unit
```

`endEntry ew` finalizes the entry's stream, writes/backpatches its header and CRC-16-IBM, and closes `ew`.

### <a name="val-copyrawentry"></a>`copyRawEntry`

```sml
val copyRawEntry : writer -> Lha.archive * Lha.entry -> unit
```

`copyRawEntry w (arch, e)` copies compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression.

### <a name="val-copyrawentrywith"></a>`copyRawEntryWith`

```sml
val copyRawEntryWith :
  writer -> Lha.archive * Lha.entry * {
    name : string option,
    level : LhaFormat.header_level option,
    comment : string option,
    mtime : DateTime.instant option,
    unixMode : Word32.word option,
    extraHeaders : LhaFormat.ext_header list option
  } -> unit
```

`copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, header level, comment, timestamps, mode, or extended headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyrawentrywith.name"></a>`name` | `string option` |  |
| <a name="fld-copyrawentrywith.level"></a>`level` | `LhaFormat.header_level option` |  |
| <a name="fld-copyrawentrywith.comment"></a>`comment` | `string option` |  |
| <a name="fld-copyrawentrywith.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-copyrawentrywith.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-copyrawentrywith.extraheaders"></a>`extraHeaders` | `LhaFormat.ext_header list option` |  |

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` writes the trailing `0x00` EOA byte, flushes, and closes the sink.

## Streaming Pull Reader

### <a name="val-newreader"></a>`newReader`

```sml
val newReader : Lha.read_options -> (unit -> Word8Vector.vector) -> reader
```

`newReader opts pullChunk` creates a sequential pull-based LHA reader over `pullChunk`.

### <a name="val-readfrominstream"></a>`readFromInstream`

```sml
val readFromInstream : Lha.read_options -> BinIO.instream -> reader
```

`readFromInstream opts ins` creates a sequential pull-based LHA reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream).

### <a name="val-readfrombytes"></a>`readFromBytes`

```sml
val readFromBytes : Lha.read_options -> Word8Vector.vector -> reader
```

`readFromBytes opts data` creates a sequential pull-based LHA reader over `data`.

### <a name="val-nextentry"></a>`nextEntry`

```sml
val nextEntry : reader -> stream_entry option
```

`nextEntry r` advances to the next member header in `r`, returning `NONE` at the `0x00` EOA byte.

### <a name="val-entryinfo"></a>`entryInfo`

```sml
val entryInfo : stream_entry -> LhaFormat.header
```

`entryInfo se` returns the parsed [`LhaFormat.header`](../sig/LHA_FORMAT.md#type-header) of `se`.

### <a name="val-readchunk"></a>`readChunk`

```sml
val readChunk : stream_entry * int -> Word8Vector.vector
```

`readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at EOF, verifying CRC-16-IBM and size).

### <a name="val-readall"></a>`readAll`

```sml
val readAll : stream_entry -> Word8Vector.vector
```

`readAll se` drains and verifies all remaining bytes of `se`.

### <a name="val-skipentry"></a>`skipEntry`

```sml
val skipEntry : stream_entry -> unit
```

`skipEntry se` skips any unread compressed bytes of `se`.

### <a name="val-finishreader"></a>`finishReader`

```sml
val finishReader : reader -> stream_summary
```

`finishReader r` finishes reading to EOA and returns [`stream_summary`](#type-stream_summary).

---

<sub>Generated by runedoc from lib/lha/lha\_stream\_sig.sml; do not edit.</sub>
