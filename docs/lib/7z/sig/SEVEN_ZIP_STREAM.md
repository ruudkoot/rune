# signature SEVEN_ZIP_STREAM

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_stream\_sig.sml](../../../../lib/7z/seven_zip_stream_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP_STREAM
structure SevenZipStream :> SEVEN_ZIP_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZipStream`](../str/SevenZipStream.md) | Constant-memory 7z streaming writer and single-pass solid-block pull reader (docs/plans/lib/7zip.md, M8). | [lib/7z/seven\_zip\_stream.sml](../../../../lib/7z/seven_zip_stream.sml) |

Constant-memory 7z streaming writer and single-pass solid-block pull reader.

Supports seek-backpatched SignatureHeader, solid and non-solid folder
streaming, zero-recompression raw folder copying, and lazy single-folder
sequential reading.

## Contents

[Streaming Writer](#streaming-writer) &middot;
[Single-Pass Solid Sequential Pull Reader](#single-pass-solid-sequential-pull-reader)

## Interface

<pre>
signature SEVEN_ZIP_STREAM =
sig
  type <a href="#type-writer">writer</a>
  type <a href="#type-entry_writer">entry_writer</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-stream_entry">stream_entry</a>
  type <a href="#type-stream_summary">stream_summary</a> = {
    <a href="#fld-stream_summary.entriesread">entriesRead</a> : int,
    <a href="#fld-stream_summary.foldersdecoded">foldersDecoded</a> : int
  }
  val <a href="#val-newwriter">newWriter</a> : SevenZip.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writetofile">writeToFile</a> : SevenZip.write_options -&gt; string -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : SevenZip.write_options -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-writetooutstream">writeToOutstream</a> : SevenZip.write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-addentry">addEntry</a> : writer -&gt; SevenZip.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : writer -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : writer -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-addantiitem">addAntiItem</a> : writer -&gt; string -&gt; unit
  val <a href="#val-beginentry">beginEntry</a> : writer -&gt; SevenZip.entry_header -&gt; entry_writer
  val <a href="#val-writechunk">writeChunk</a> : entry_writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-endentry">endEntry</a> : entry_writer -&gt; unit
  val <a href="#val-flushsolidfolder">flushSolidFolder</a> : writer -&gt; unit
  val <a href="#val-copyrawfolder">copyRawFolder</a> :
    writer -&gt; {
      <a href="#fld-copyrawfolder.archive">archive</a> : SevenZip.archive,
      <a href="#fld-copyrawfolder.folderindex">folderIndex</a> : int,
      <a href="#fld-copyrawfolder.entries">entries</a> : (SevenZip.entry * SevenZip.entry_header) list
    } -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-newreader">newReader</a> : SevenZip.archive -&gt; reader
  val <a href="#val-readfrombytes">readFromBytes</a> : SevenZip.read_options -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-readfromfile">readFromFile</a> : SevenZip.read_options -&gt; string -&gt; reader
  val <a href="#val-readfromsource">readFromSource</a> : SevenZip.read_options -&gt; ByteSource.source -&gt; reader
  val <a href="#val-readfrominstream">readFromInstream</a> : SevenZip.read_options -&gt; BinIO.instream -&gt; reader
  val <a href="#val-nextentry">nextEntry</a> : reader -&gt; stream_entry option
  val <a href="#val-entryinfo">entryInfo</a> : stream_entry -&gt; SevenZip.entry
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

Mutable streaming 7z archive writer.

### <a name="type-entry_writer"></a>`entry_writer`

```sml
type entry_writer
```

Mutable streaming handle for writing one entry's chunks.

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable single-pass sequential 7z reader (decodes each solid block once).

### <a name="type-stream_entry"></a>`stream_entry`

```sml
type stream_entry
```

Handle for reading one streamed entry's chunks sequentially.

### <a name="type-stream_summary"></a>`stream_summary`

```sml
type stream_summary = {
  entriesRead : int,
  foldersDecoded : int
}
```

Summary returned by [`finishReader`](#val-finishreader).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_summary.entriesread"></a>`entriesRead` | `int` |  |
| <a name="fld-stream_summary.foldersdecoded"></a>`foldersDecoded` | `int` |  |

## Streaming Writer

### <a name="val-newwriter"></a>`newWriter`

```sml
val newWriter : SevenZip.write_options -> ByteSink.sink -> writer
```

`newWriter opts sink` creates a streaming 7z writer targeting `sink`.

Writes a placeholder 32-byte `SignatureHeader` on seekable sinks and
backpatches it with the final footer header offset/size/CRCs in
[`finishWriter`](#val-finishwriter).

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : SevenZip.write_options -> string -> writer
```

`writeToFile opts path` opens `path` and returns a streaming 7z writer.

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : SevenZip.write_options -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the 7z bytes.

**Example** `let val (w, done) = writeToBytes SevenZip.defaultWriteOptions in addEntry w (SevenZip.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; SevenZip.entryCount (SevenZip.openBytes (done ())) end = 1`

### <a name="val-writetooutstream"></a>`writeToOutstream`

```sml
val writeToOutstream : SevenZip.write_options -> BinIO.outstream -> writer
```

`writeToOutstream opts out` returns a streaming 7z writer targeting `out`.

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : writer -> SevenZip.entry_header * Word8Vector.vector -> unit
```

`addEntry w (hdr, data)` writes one whole entry to `w` (grouping into solid folders per `#solid opts`).

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : writer -> string -> unit
```

`addDirectory w name` writes a directory entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink w {name, target, mtime}` writes a POSIX `S_IFLNK` symlink entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-addantiitem"></a>`addAntiItem`

```sml
val addAntiItem : writer -> string -> unit
```

`addAntiItem w name` writes a 7z `kAnti` deletion marker entry.

### <a name="val-beginentry"></a>`beginEntry`

```sml
val beginEntry : writer -> SevenZip.entry_header -> entry_writer
```

`beginEntry w hdr` begins streaming uncompressed chunks of a new entry into `w`.

### <a name="val-writechunk"></a>`writeChunk`

```sml
val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
```

`writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`.

### <a name="val-endentry"></a>`endEntry`

```sml
val endEntry : entry_writer -> unit
```

`endEntry ew` finalizes the entry's stream and records its CRC-32 and size.

### <a name="val-flushsolidfolder"></a>`flushSolidFolder`

```sml
val flushSolidFolder : writer -> unit
```

`flushSolidFolder w` closes any currently open solid folder so subsequent entries start a fresh folder.

### <a name="val-copyrawfolder"></a>`copyRawFolder`

```sml
val copyRawFolder :
  writer -> {
    archive : SevenZip.archive,
    folderIndex : int,
    entries : (SevenZip.entry * SevenZip.entry_header) list
  } -> unit
```

`copyRawFolder w {archive, folderIndex, entries}` copies a folder's raw packed bytes from `archive` with zero recompression.

Attaches updated `entry_header` metadata for each member of that folder.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyrawfolder.archive"></a>`archive` | `SevenZip.archive` |  |
| <a name="fld-copyrawfolder.folderindex"></a>`folderIndex` | `int` |  |
| <a name="fld-copyrawfolder.entries"></a>`entries` | `(SevenZip.entry * SevenZip.entry_header) list` |  |

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` closes any open folder, emits the footer header, backpatches `SignatureHeader`, and closes the sink.

## Single-Pass Solid Sequential Pull Reader

### <a name="val-newreader"></a>`newReader`

```sml
val newReader : SevenZip.archive -> reader
```

`newReader arch` creates a sequential pull reader over `arch` that decodes each solid block at most once.

### <a name="val-readfrombytes"></a>`readFromBytes`

```sml
val readFromBytes : SevenZip.read_options -> Word8Vector.vector -> reader
```

`readFromBytes opts data` opens `data` and wraps it as a sequential pull reader.

### <a name="val-readfromfile"></a>`readFromFile`

```sml
val readFromFile : SevenZip.read_options -> string -> reader
```

`readFromFile opts path` opens the 7z file at `path` and wraps it as a sequential pull reader.

### <a name="val-readfromsource"></a>`readFromSource`

```sml
val readFromSource : SevenZip.read_options -> ByteSource.source -> reader
```

`readFromSource opts src` opens `src` and wraps it as a sequential pull reader.

### <a name="val-readfrominstream"></a>`readFromInstream`

```sml
val readFromInstream : SevenZip.read_options -> BinIO.instream -> reader
```

`readFromInstream opts ins` reads all bytes from `ins` and wraps them as a sequential pull reader.

### <a name="val-nextentry"></a>`nextEntry`

```sml
val nextEntry : reader -> stream_entry option
```

`nextEntry r` advances to the next entry in folder-sequential order, returning `NONE` at EOF.

### <a name="val-entryinfo"></a>`entryInfo`

```sml
val entryInfo : stream_entry -> SevenZip.entry
```

`entryInfo se` returns the [`SevenZip.entry`](../sig/SEVEN_ZIP.md#type-entry) metadata of `se`.

### <a name="val-readchunk"></a>`readChunk`

```sml
val readChunk : stream_entry * int -> Word8Vector.vector
```

`readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (verifying CRC-32 at EOF).

### <a name="val-readall"></a>`readAll`

```sml
val readAll : stream_entry -> Word8Vector.vector
```

`readAll se` drains and verifies all remaining bytes of `se`.

### <a name="val-skipentry"></a>`skipEntry`

```sml
val skipEntry : stream_entry -> unit
```

`skipEntry se` skips any unread bytes of `se` (advancing cleanly inside a solid block).

### <a name="val-finishreader"></a>`finishReader`

```sml
val finishReader : reader -> stream_summary
```

`finishReader r` finishes and returns [`stream_summary`](#type-stream_summary).

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_stream\_sig.sml; do not edit.</sub>
