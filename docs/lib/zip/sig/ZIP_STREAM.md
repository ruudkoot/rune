# signature ZIP_STREAM

[ZIP archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ZIP_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_stream\_sig.sml](../../../../lib/zip/zip_stream_sig.sml) |

## Synopsis

```sml
signature ZIP_STREAM
structure ZipStream :> ZIP_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipStream`](../str/ZipStream.md) | Constant-memory sequential ZIP streaming writer and pull-based reader. | [lib/zip/zip\_stream.sml](../../../../lib/zip/zip_stream.sml) |

Constant-memory sequential ZIP streaming writer and pull-based reader.

Writes arbitrarily large archives to seekable files or non-seekable pipes
(automatically switching to Data Descriptors and ZIP64 when needed), copies
unmodified entries raw with zero recompression, and reads sequential ZIP
streams including signatured and signatureless 32/64-bit Data Descriptors
across Store, Deflate, Deflate64, BZip2, LZMA (EOPM), and Zstd.

## Contents

[Streaming Writer](#streaming-writer) &middot;
[Streaming Pull Reader](#streaming-pull-reader)

## Interface

<pre>
signature ZIP_STREAM =
sig
  type <a href="#type-writer">writer</a>
  type <a href="#type-entry_writer">entry_writer</a>
  type <a href="#type-reader">reader</a>
  type <a href="#type-stream_entry">stream_entry</a>
  type <a href="#type-local_entry_info">local_entry_info</a> = {
    <a href="#fld-local_entry_info.name">name</a> : string,
    <a href="#fld-local_entry_info.rawname">rawName</a> : Word8Vector.vector,
    <a href="#fld-local_entry_info.method">method</a> : ZipFormat.method,
    <a href="#fld-local_entry_info.encryption">encryption</a> : ZipFormat.encryption,
    <a href="#fld-local_entry_info.flags">flags</a> : ZipFormat.flags,
    <a href="#fld-local_entry_info.crc32">crc32</a> : Word32.word,
    <a href="#fld-local_entry_info.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-local_entry_info.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-local_entry_info.dostime">dosTime</a> : DateTime.plain,
    <a href="#fld-local_entry_info.utctime">utcTime</a> : DateTime.instant option,
    <a href="#fld-local_entry_info.extra">extra</a> : ZipFormat.extra_field list,
    <a href="#fld-local_entry_info.hasdatadescriptor">hasDataDescriptor</a> : bool
  }
  type <a href="#type-stream_summary">stream_summary</a> = {
    <a href="#fld-stream_summary.entriesread">entriesRead</a> : int,
    <a href="#fld-stream_summary.comment">comment</a> : string,
    <a href="#fld-stream_summary.centraldirectoryverified">centralDirectoryVerified</a> : bool
  }
  val <a href="#val-newwriter">newWriter</a> : Zip.write_options -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writetofile">writeToFile</a> : Zip.write_options -&gt; string -&gt; writer
  val <a href="#val-writetooutstream">writeToOutstream</a> : Zip.write_options -&gt; BinIO.outstream -&gt; writer
  val <a href="#val-writetobytes">writeToBytes</a> : Zip.write_options -&gt; writer * (unit -&gt; Word8Vector.vector)
  val <a href="#val-addentry">addEntry</a> : writer -&gt; Zip.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addstoredraw">addStoredRaw</a> : writer -&gt; {<a href="#fld-addstoredraw.name">name</a> : string, <a href="#fld-addstoredraw.data">data</a> : Word8Vector.vector, <a href="#fld-addstoredraw.dostime">dosTime</a> : DateTime.plain option} -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : writer -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : writer -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-beginentry">beginEntry</a> : writer -&gt; Zip.entry_header -&gt; entry_writer
  val <a href="#val-writechunk">writeChunk</a> : entry_writer * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-endentry">endEntry</a> : entry_writer -&gt; unit
  val <a href="#val-copyrawentry">copyRawEntry</a> : writer -&gt; Zip.archive * Zip.entry -&gt; unit
  val <a href="#val-copyrawentrywith">copyRawEntryWith</a> :
    writer -&gt; Zip.archive * Zip.entry * {
      <a href="#fld-copyrawentrywith.name">name</a> : string option,
      <a href="#fld-copyrawentrywith.comment">comment</a> : string option,
      <a href="#fld-copyrawentrywith.mtime">mtime</a> : DateTime.instant option,
      <a href="#fld-copyrawentrywith.unixmode">unixMode</a> : Word32.word option,
      <a href="#fld-copyrawentrywith.extra">extra</a> : ZipFormat.extra_field list option
    } -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; unit
  val <a href="#val-newreader">newReader</a> : Zip.read_options -&gt; (unit -&gt; Word8Vector.vector) -&gt; reader
  val <a href="#val-readfrominstream">readFromInstream</a> : Zip.read_options -&gt; BinIO.instream -&gt; reader
  val <a href="#val-readfrombytes">readFromBytes</a> : Zip.read_options -&gt; Word8Vector.vector -&gt; reader
  val <a href="#val-nextentry">nextEntry</a> : reader -&gt; stream_entry option
  val <a href="#val-entryinfo">entryInfo</a> : stream_entry -&gt; local_entry_info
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

Mutable streaming archive writer.

### <a name="type-entry_writer"></a>`entry_writer`

```sml
type entry_writer
```

Mutable streaming handle for writing one entry's chunks.

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable pull-based sequential archive reader.

### <a name="type-stream_entry"></a>`stream_entry`

```sml
type stream_entry
```

Handle for reading one streamed entry's chunks sequentially.

### <a name="type-local_entry_info"></a>`local_entry_info`

```sml
type local_entry_info = {
  name : string,
  rawName : Word8Vector.vector,
  method : ZipFormat.method,
  encryption : ZipFormat.encryption,
  flags : ZipFormat.flags,
  crc32 : Word32.word,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  dosTime : DateTime.plain,
  utcTime : DateTime.instant option,
  extra : ZipFormat.extra_field list,
  hasDataDescriptor : bool
}
```

Local-header metadata available immediately when [`nextEntry`](#val-nextentry) yields an entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_entry_info.name"></a>`name` | `string` |  |
| <a name="fld-local_entry_info.rawname"></a>`rawName` | `Word8Vector.vector` |  |
| <a name="fld-local_entry_info.method"></a>`method` | `ZipFormat.method` |  |
| <a name="fld-local_entry_info.encryption"></a>`encryption` | `ZipFormat.encryption` |  |
| <a name="fld-local_entry_info.flags"></a>`flags` | `ZipFormat.flags` |  |
| <a name="fld-local_entry_info.crc32"></a>`crc32` | `Word32.word` |  |
| <a name="fld-local_entry_info.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-local_entry_info.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-local_entry_info.dostime"></a>`dosTime` | `DateTime.plain` |  |
| <a name="fld-local_entry_info.utctime"></a>`utcTime` | `DateTime.instant option` |  |
| <a name="fld-local_entry_info.extra"></a>`extra` | `ZipFormat.extra_field list` |  |
| <a name="fld-local_entry_info.hasdatadescriptor"></a>`hasDataDescriptor` | `bool` |  |

### <a name="type-stream_summary"></a>`stream_summary`

```sml
type stream_summary = {
  entriesRead : int,
  comment : string,
  centralDirectoryVerified : bool
}
```

Summary returned by [`finishReader`](#val-finishreader) after reading the Central Directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_summary.entriesread"></a>`entriesRead` | `int` |  |
| <a name="fld-stream_summary.comment"></a>`comment` | `string` |  |
| <a name="fld-stream_summary.centraldirectoryverified"></a>`centralDirectoryVerified` | `bool` |  |

## Streaming Writer

### <a name="val-newwriter"></a>`newWriter`

```sml
val newWriter : Zip.write_options -> ByteSink.sink -> writer
```

`newWriter opts sink` creates a streaming ZIP archive writer writing to `sink`.

### <a name="val-writetofile"></a>`writeToFile`

```sml
val writeToFile : Zip.write_options -> string -> writer
```

`writeToFile opts path` opens `path` and returns a streaming ZIP archive writer.

### <a name="val-writetooutstream"></a>`writeToOutstream`

```sml
val writeToOutstream : Zip.write_options -> BinIO.outstream -> writer
```

`writeToOutstream opts outs` wraps a non-seekable [`BinIO.outstream`](../../basis/sig/IMPERATIVE_IO.md#type-outstream) as a streaming ZIP archive writer.

### <a name="val-writetobytes"></a>`writeToBytes`

```sml
val writeToBytes : Zip.write_options -> writer * (unit -> Word8Vector.vector)
```

`writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the written ZIP bytes.

**Example** `let val (w, done) = writeToBytes Zip.defaultWriteOptions in addEntry w (Zip.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Zip.entryCount (Zip.openBytes (done ())) end = 1`

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : writer -> Zip.entry_header * Word8Vector.vector -> unit
```

`addEntry w (hdr, data)` writes one whole entry to `w`.

### <a name="val-addstoredraw"></a>`addStoredRaw`

```sml
val addStoredRaw : writer -> {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} -> unit
```

`addStoredRaw w {name, data, dosTime}` writes an uncompressed entry with zero extra fields and no Data Descriptor (ODF/EPUB offset-30 `mimetype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addstoredraw.name"></a>`name` | `string` |  |
| <a name="fld-addstoredraw.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-addstoredraw.dostime"></a>`dosTime` | `DateTime.plain option` |  |

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : writer -> string -> unit
```

`addDirectory w name` writes an empty directory entry (appending `/` if absent).

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink w {name, target, mtime}` writes a POSIX symbolic link entry pointing to `target`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-beginentry"></a>`beginEntry`

```sml
val beginEntry : writer -> Zip.entry_header -> entry_writer
```

`beginEntry w hdr` begins streaming a new entry into `w`.

### <a name="val-writechunk"></a>`writeChunk`

```sml
val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
```

`writeChunk (ew, sl)` compresses and streams uncompressed slice `sl` into `ew`.

### <a name="val-endentry"></a>`endEntry`

```sml
val endEntry : entry_writer -> unit
```

`endEntry ew` finalizes the entry's compressed stream and writes its Data Descriptor or backpatches its Local File Header.

### <a name="val-copyrawentry"></a>`copyRawEntry`

```sml
val copyRawEntry : writer -> Zip.archive * Zip.entry -> unit
```

`copyRawEntry w (arch, e)` streams compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression.

### <a name="val-copyrawentrywith"></a>`copyRawEntryWith`

```sml
val copyRawEntryWith :
  writer -> Zip.archive * Zip.entry * {
    name : string option,
    comment : string option,
    mtime : DateTime.instant option,
    unixMode : Word32.word option,
    extra : ZipFormat.extra_field list option
  } -> unit
```

`copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating entry name, comment, timestamps, mode, or extra fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyrawentrywith.name"></a>`name` | `string option` |  |
| <a name="fld-copyrawentrywith.comment"></a>`comment` | `string option` |  |
| <a name="fld-copyrawentrywith.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-copyrawentrywith.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-copyrawentrywith.extra"></a>`extra` | `ZipFormat.extra_field list option` |  |

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> unit
```

`finishWriter w` writes the Central Directory, optional ZIP64 EOCD/Locator, and EOCD, then flushes and closes the sink.

## Streaming Pull Reader

### <a name="val-newreader"></a>`newReader`

```sml
val newReader : Zip.read_options -> (unit -> Word8Vector.vector) -> reader
```

`newReader opts pullChunk` creates a sequential pull-based ZIP reader over chunk producer `pullChunk`.

### <a name="val-readfrominstream"></a>`readFromInstream`

```sml
val readFromInstream : Zip.read_options -> BinIO.instream -> reader
```

`readFromInstream opts ins` creates a sequential pull-based ZIP reader over [`BinIO.instream`](../../basis/sig/IMPERATIVE_IO.md#type-instream).

### <a name="val-readfrombytes"></a>`readFromBytes`

```sml
val readFromBytes : Zip.read_options -> Word8Vector.vector -> reader
```

`readFromBytes opts data` creates a sequential pull-based ZIP reader over `data`.

### <a name="val-nextentry"></a>`nextEntry`

```sml
val nextEntry : reader -> stream_entry option
```

`nextEntry r` advances to the next Local File Header in `r`, returning `NONE` at the Central Directory.

### <a name="val-entryinfo"></a>`entryInfo`

```sml
val entryInfo : stream_entry -> local_entry_info
```

`entryInfo se` returns the Local File Header metadata of `se`.

### <a name="val-setpassword"></a>`setPassword`

```sml
val setPassword : stream_entry * string -> unit
```

`setPassword (se, pw)` supplies the decryption password for encrypted stream entry `se` prior to reading chunks.

### <a name="val-readchunk"></a>`readChunk`

```sml
val readChunk : stream_entry * int -> Word8Vector.vector
```

`readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at entry EOF, verifying CRC-32 and Data Descriptor).

### <a name="val-readall"></a>`readAll`

```sml
val readAll : stream_entry -> Word8Vector.vector
```

`readAll se` drains and verifies all remaining bytes of `se`.

### <a name="val-skipentry"></a>`skipEntry`

```sml
val skipEntry : stream_entry -> unit
```

`skipEntry se` advances past any unread bytes (and Data Descriptor) of `se`.

### <a name="val-finishreader"></a>`finishReader`

```sml
val finishReader : reader -> stream_summary
```

`finishReader r` reads the trailing Central Directory and EOCD and audits them against the streamed entries.

---

<sub>Generated by runedoc from lib/zip/zip\_stream\_sig.sml; do not edit.</sub>
