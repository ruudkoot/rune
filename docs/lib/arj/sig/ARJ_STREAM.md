# signature ARJ_STREAM

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ARJ_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_stream\_sig.sml](../../../../lib/arj/arj_stream_sig.sml) |

## Synopsis

```sml
signature ARJ_STREAM
structure ArjStream :> ARJ_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjStream`](../str/ArjStream.md) | Constant-memory sequential ARJ streaming writer and pull-based reader (docs/plans/lib/arj.md, M8). | [lib/arj/arj\_stream.sml](../../../../lib/arj/arj_stream.sml) |

Constant-memory sequential ARJ streaming writer (including multi-volume
splitting and zero-recompression raw entry copying) and pull-based reader.

## Contents

[Streaming Writer](#streaming-writer) &middot;
[Streaming Pull Reader](#streaming-pull-reader)

## Interface

<pre>
signature ARJ_STREAM =
sig
  type <a href="#type-writer">writer</a>
  type <a href="#type-entry_writer">entry_writer</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-stream_entry">stream_entry</a>
  type <a href="#type-stream_summary">stream_summary</a> = {
    <a href="#fld-stream_summary.entriesread">entriesRead</a> : int,
    <a href="#fld-stream_summary.mainheader">mainHeader</a> : ArjFormat.main_header,
    <a href="#fld-stream_summary.trailingbytes">trailingBytes</a> : IntInf.int
  }
  val <a href="#val-newwriter">newWriter</a> : Arj.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writetofile">writeToFile</a> : Arj.write_options -&gt; string -&gt; writer
  val <a href="#val-writetooutstream">writeToOutstream</a> : Arj.write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : Arj.write_options -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-addentry">addEntry</a> : writer -&gt; Arj.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : writer -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : writer -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-addchaptermark">addChapterMark</a> : writer -&gt; {<a href="#fld-addchaptermark.chapter">chapter</a> : int, <a href="#fld-addchaptermark.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-beginentry">beginEntry</a> : writer -&gt; Arj.entry_header -&gt; entry_writer
  val <a href="#val-writechunk">writeChunk</a> : entry_writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-endentry">endEntry</a> : entry_writer -&gt; unit
  val <a href="#val-copyrawentry">copyRawEntry</a> : writer -&gt; Arj.archive * Arj.entry -&gt; unit
  val <a href="#val-copyrawentrywith">copyRawEntryWith</a> :
    writer -&gt; Arj.archive * Arj.entry * {
      <a href="#fld-copyrawentrywith.name">name</a> : string option,
      <a href="#fld-copyrawentrywith.comment">comment</a> : string option,
      <a href="#fld-copyrawentrywith.mtime">mtime</a> : DateTime.instant option,
      <a href="#fld-copyrawentrywith.filemode">fileMode</a> : Word32.word option,
      <a href="#fld-copyrawentrywith.firstchapter">firstChapter</a> : int option,
      <a href="#fld-copyrawentrywith.lastchapter">lastChapter</a> : int option,
      <a href="#fld-copyrawentrywith.extendedheaders">extendedHeaders</a> : ArjFormat.ext_header list option
    } -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-writevolumes">writeVolumes</a> : Arj.write_options -&gt; {
    <a href="#fld-writevolumes.maxvolumebytes">maxVolumeBytes</a> : IntInf.int,
    <a href="#fld-writevolumes.openvolumesink">openVolumeSink</a> : int -&gt; ByteSink.sink,
    <a href="#fld-writevolumes.entries">entries</a> : Arj.entry_spec list
  } -&gt; int
  val <a href="#val-newreader">newReader</a> : Arj.read_options -&gt; (unit -&gt; Word8Vector.vector) -&gt; reader
  val <a href="#val-readfrominstream">readFromInstream</a> : Arj.read_options -&gt; BinIO.instream -&gt; reader
  val <a href="#val-readfrombytes">readFromBytes</a> : Arj.read_options -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-mainheader">mainHeader</a> : reader -&gt; ArjFormat.main_header
  val <a href="#val-nextentry">nextEntry</a> : reader -&gt; stream_entry option
  val <a href="#val-entryinfo">entryInfo</a> : stream_entry -&gt; ArjFormat.local_header
  val <a href="#val-setpassword">setPassword</a> : stream_entry * string -&gt; unit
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

Mutable streaming single-volume ARJ writer.

### <a name="type-entry_writer"></a>`entry_writer`

```sml
type entry_writer
```

Mutable streaming handle for writing one entry's chunks.

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable pull-based sequential ARJ reader.

### <a name="type-stream_entry"></a>`stream_entry`

```sml
type stream_entry
```

Handle for reading one streamed entry's chunks sequentially.

### <a name="type-stream_summary"></a>`stream_summary`

```sml
type stream_summary = {
  entriesRead : int,
  mainHeader : ArjFormat.main_header,
  trailingBytes : IntInf.int
}
```

Summary returned by [`finishReader`](#val-finishreader) after consuming the End-Of-Archive marker.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_summary.entriesread"></a>`entriesRead` | `int` |  |
| <a name="fld-stream_summary.mainheader"></a>`mainHeader` | `ArjFormat.main_header` |  |
| <a name="fld-stream_summary.trailingbytes"></a>`trailingBytes` | `IntInf.int` |  |

## Streaming Writer

### <a name="val-newwriter"></a>`newWriter`

```sml
val newWriter : Arj.write_options -> ByteSink.sink -> writer
```

`newWriter opts sink` creates a streaming ARJ writer targeting `sink`.

Backpatches local headers on seekable sinks, or buffers one entry up to
`maxStreamBufferBytes` on non-seekable pipes.

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : Arj.write_options -> string -> writer
```

`writeToFile opts path` opens `path` and returns a streaming ARJ writer.

### <a name="val-writetooutstream"></a>`writeToOutstream`

```sml
val writeToOutstream : Arj.write_options -> BinIO.outstream -> writer
```

`writeToOutstream opts outs` wraps a non-seekable [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a streaming ARJ writer.

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : Arj.write_options -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the ARJ bytes.

**Example** `let val (w, done) = writeToBytes Arj.defaultWriteOptions in addEntry w (Arj.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Arj.entryCount (Arj.openBytes (done ())) end = 1`

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : writer -> Arj.entry_header * Word8Vector.vector -> unit
```

`addEntry w (hdr, data)` writes one whole entry to `w`.

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : writer -> string -> unit
```

`addDirectory w name` writes an [`ArjFormat.Directory`](../sig/ARJ_FORMAT.md#con-directory) entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink w {name, target, mtime}` writes an [`ArjFormat.UnixSpecial`](../sig/ARJ_FORMAT.md#con-unixspecial) entry carrying a `'U'` `UxSymlink` extended header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-addchaptermark"></a>`addChapterMark`

```sml
val addChapterMark : writer -> {chapter : int, mtime : DateTime.instant option} -> unit
```

`addChapterMark w {chapter, mtime}` writes an ARJ 2.50+ `<<<NNN>>>` chapter marker header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addchaptermark.chapter"></a>`chapter` | `int` |  |
| <a name="fld-addchaptermark.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-beginentry"></a>`beginEntry`

```sml
val beginEntry : writer -> Arj.entry_header -> entry_writer
```

`beginEntry w hdr` begins streaming a new entry into `w`.

### <a name="val-writechunk"></a>`writeChunk`

```sml
val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
```

`writeChunk (ew, sl)` compresses (and encrypts if configured) slice `sl` into `ew`.

### <a name="val-endentry"></a>`endEntry`

```sml
val endEntry : entry_writer -> unit
```

`endEntry ew` finalizes the entry's stream, writes/backpatches its local header and CRC-32, and closes `ew`.

### <a name="val-copyrawentry"></a>`copyRawEntry`

```sml
val copyRawEntry : writer -> Arj.archive * Arj.entry -> unit
```

`copyRawEntry w (arch, e)` copies compressed bytes of single-fragment entry `e` directly from `arch` into `w` with zero decompression or recompression.

### <a name="val-copyrawentrywith"></a>`copyRawEntryWith`

```sml
val copyRawEntryWith :
  writer -> Arj.archive * Arj.entry * {
    name : string option,
    comment : string option,
    mtime : DateTime.instant option,
    fileMode : Word32.word option,
    firstChapter : int option,
    lastChapter : int option,
    extendedHeaders : ArjFormat.ext_header list option
  } -> unit
```

`copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, comment, timestamps, mode, chapter range, or extended headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyrawentrywith.name"></a>`name` | `string option` |  |
| <a name="fld-copyrawentrywith.comment"></a>`comment` | `string option` |  |
| <a name="fld-copyrawentrywith.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-copyrawentrywith.filemode"></a>`fileMode` | `Word32.word option` |  |
| <a name="fld-copyrawentrywith.firstchapter"></a>`firstChapter` | `int option` |  |
| <a name="fld-copyrawentrywith.lastchapter"></a>`lastChapter` | `int option` |  |
| <a name="fld-copyrawentrywith.extendedheaders"></a>`extendedHeaders` | `ArjFormat.ext_header list option` |  |

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` writes the 4-byte EOA marker, backpatches main-header metadata on seekable sinks, flushes, and closes the sink.

### <a name="val-writevolumes"></a>`writeVolumes`

```sml
val writeVolumes : Arj.write_options -> {
  maxVolumeBytes : IntInf.int,
  openVolumeSink : int -> ByteSink.sink,
  entries : Arj.entry_spec list
} -> int
```

`writeVolumes opts {maxVolumeBytes, openVolumeSink, entries}` streams entries across multiple volumes.

Invokes `openVolumeSink volIndex` for each volume (`0, 1, 2, ...`) and returns the volume count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writevolumes.maxvolumebytes"></a>`maxVolumeBytes` | `IntInf.int` |  |
| <a name="fld-writevolumes.openvolumesink"></a>`openVolumeSink` | `int -> ByteSink.sink` |  |
| <a name="fld-writevolumes.entries"></a>`entries` | `Arj.entry_spec list` |  |

## Streaming Pull Reader

### <a name="val-newreader"></a>`newReader`

```sml
val newReader : Arj.read_options -> (unit -> Word8Vector.vector) -> reader
```

`newReader opts pullChunk` creates a sequential pull-based ARJ reader over `pullChunk`.

### <a name="val-readfrominstream"></a>`readFromInstream`

```sml
val readFromInstream : Arj.read_options -> BinIO.instream -> reader
```

`readFromInstream opts ins` creates a sequential pull-based ARJ reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream).

### <a name="val-readfrombytes"></a>`readFromBytes`

```sml
val readFromBytes : Arj.read_options -> Word8Vector.vector -> reader
```

`readFromBytes opts data` creates a sequential pull-based ARJ reader over `data`.

### <a name="val-mainheader"></a>`mainHeader`

```sml
val mainHeader : reader -> ArjFormat.main_header
```

`mainHeader r` returns the parsed Archive Main Header of `r`.

### <a name="val-nextentry"></a>`nextEntry`

```sml
val nextEntry : reader -> stream_entry option
```

`nextEntry r` advances to the next Local File Header in `r`, returning `NONE` at the EOA marker.

### <a name="val-entryinfo"></a>`entryInfo`

```sml
val entryInfo : stream_entry -> ArjFormat.local_header
```

`entryInfo se` returns the parsed Local File Header of `se`.

### <a name="val-setpassword"></a>`setPassword`

```sml
val setPassword : stream_entry * string -> unit
```

`setPassword (se, pw)` supplies the decryption password for encrypted stream entry `se` prior to reading chunks.

### <a name="val-readchunk"></a>`readChunk`

```sml
val readChunk : stream_entry * int -> Word8Vector.vector
```

`readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at entry EOF, verifying CRC-32 and exact size).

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

`finishReader r` asserts the EOA marker was reached and returns [`stream_summary`](#type-stream_summary).

---

<sub>Generated by runedoc from lib/arj/arj\_stream\_sig.sml; do not edit.</sub>
