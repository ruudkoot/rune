# signature ZIP

[ZIP archives](../README.md) &rsaquo; Compression &rsaquo; **ZIP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_sig.sml](../../../../lib/zip/zip_sig.sml) |

## Synopsis

```sml
signature ZIP
structure Zip :> ZIP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Zip`](../str/Zip.md) | Safe-by-default random-access ZIP archive reader, validator, inspector, and one-shot creator (PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1, Store / Deflate / Deflate64 / BZip2 / LZMA / Zstd). | [lib/zip/zip.sml](../../../../lib/zip/zip.sml) |

Safe-by-default random-access ZIP archive reader, validator, inspector,
and one-shot creator (PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1,
Store / Deflate / Deflate64 / BZip2 / LZMA / Zstd).

## Contents

[Opening, Inspection &amp; Validation](#opening-inspection--validation) &middot;
[Reading &amp; Streaming Entry Payloads](#reading--streaming-entry-payloads) &middot;
[One-Shot Archive Creation](#one-shot-archive-creation)

## Interface

<pre>
signature ZIP =
sig
  type <a href="#type-archive">archive</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notazip">NotAZip</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptcentraldirectory">CorruptCentralDirectory</a>
    | <a href="#con-corruptextrafield">CorruptExtraField</a>
    | <a href="#con-localcentralmismatch">LocalCentralMismatch</a>
    | <a href="#con-overlappingentries">OverlappingEntries</a>
    | <a href="#con-duplicateentry">DuplicateEntry</a>
    | <a href="#con-unsafepath">UnsafePath</a> of ZipFormat.path_issue
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
    | <a href="#con-ratiolimitexceeded">RatioLimitExceeded</a>
    | <a href="#con-entrylimitexceeded">EntryLimitExceeded</a>
    | <a href="#con-codeclimitexceeded">CodecLimitExceeded</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-sizemismatch">SizeMismatch</a>
    | <a href="#con-unsupportedmethod">UnsupportedMethod</a> of int
    | <a href="#con-unsupportedencryption">UnsupportedEncryption</a>
    | <a href="#con-multidiskunsupported">MultiDiskUnsupported</a>
    | <a href="#con-passwordrequired">PasswordRequired</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-authenticationfailed">AuthenticationFailed</a>
    | <a href="#con-iso21320violation">Iso21320Violation</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-ziperror">ZipError</a> of {
    <a href="#fld-ziperror.kind">kind</a> : error_kind,
    <a href="#fld-ziperror.entry">entry</a> : string option,
    <a href="#fld-ziperror.offset">offset</a> : IntInf.int option,
    <a href="#fld-ziperror.message">message</a> : string
  }
  type <a href="#type-stream_decoder">stream_decoder</a> = {
    <a href="#fld-stream_decoder.feed">feed</a> : Word8VectorSlice.slice -&gt; {out : Word8Vector.vector, consumed : int, finished : bool},
    <a href="#fld-stream_decoder.finish">finish</a> : unit -&gt; unit
  }
  type <a href="#type-stream_encoder">stream_encoder</a> = {
    <a href="#fld-stream_encoder.feed">feed</a> : Word8VectorSlice.slice -&gt; Word8Vector.vector,
    <a href="#fld-stream_encoder.finish">finish</a> : unit -&gt; Word8Vector.vector
  }
  type <a href="#type-codec">codec</a> = {
    <a href="#fld-codec.name">name</a> : string,
    <a href="#fld-codec.newdecoder">newDecoder</a> : IntInf.int option -&gt; stream_decoder,
    <a href="#fld-codec.newencoder">newEncoder</a> : (Deflate.level -&gt; stream_encoder) option
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-limits.maxlzmadictbytes">maxLzmaDictBytes</a> : int option,
    <a href="#fld-limits.maxzstdwindowbytes">maxZstdWindowBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxextrabytes">maxExtraBytes</a> : int,
    <a href="#fld-limits.maxcommentbytes">maxCommentBytes</a> : int,
    <a href="#fld-limits.allowoverlappingentries">allowOverlappingEntries</a> : bool,
    <a href="#fld-limits.allowduplicatenames">allowDuplicateNames</a> : bool,
    <a href="#fld-limits.allowprefixbytes">allowPrefixBytes</a> : bool,
    <a href="#fld-limits.allowtrailingbytes">allowTrailingBytes</a> : bool,
    <a href="#fld-limits.checklocalcentralconsistency">checkLocalCentralConsistency</a> : bool,
    <a href="#fld-limits.iso21320only">iso21320Only</a> : bool
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-iso21320limits">iso21320Limits</a> : limits
  val <a href="#val-lenientlimits">lenientLimits</a> : limits
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : limits,
    <a href="#fld-read_options.legacyencoding">legacyEncoding</a> : Encoding.scheme,
    <a href="#fld-read_options.utf8mode">utf8Mode</a> : Encoding.error_mode,
    <a href="#fld-read_options.codecs">codecs</a> : (int * codec) list
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.index">index</a> : int,
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.rawname">rawName</a> : Word8Vector.vector,
    <a href="#fld-entry.comment">comment</a> : string,
    <a href="#fld-entry.rawcomment">rawComment</a> : Word8Vector.vector,
    <a href="#fld-entry.kind">kind</a> : ZipFormat.entry_kind,
    <a href="#fld-entry.method">method</a> : ZipFormat.method,
    <a href="#fld-entry.encryption">encryption</a> : ZipFormat.encryption,
    <a href="#fld-entry.flags">flags</a> : ZipFormat.flags,
    <a href="#fld-entry.versionmadeby">versionMadeBy</a> : int,
    <a href="#fld-entry.versionneeded">versionNeeded</a> : int,
    <a href="#fld-entry.hostos">hostOs</a> : ZipFormat.host_os,
    <a href="#fld-entry.crc32">crc32</a> : Word32.word,
    <a href="#fld-entry.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-entry.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-entry.localheaderoffset">localHeaderOffset</a> : IntInf.int,
    <a href="#fld-entry.dostime">dosTime</a> : DateTime.plain,
    <a href="#fld-entry.utctime">utcTime</a> : DateTime.instant option,
    <a href="#fld-entry.internalattrs">internalAttrs</a> : int,
    <a href="#fld-entry.externalattrs">externalAttrs</a> : Word32.word,
    <a href="#fld-entry.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-entry.uid">uid</a> : IntInf.int option,
    <a href="#fld-entry.gid">gid</a> : IntInf.int option,
    <a href="#fld-entry.extra">extra</a> : ZipFormat.extra_field list,
    <a href="#fld-entry.rawextra">rawExtra</a> : Word8Vector.vector,
    <a href="#fld-entry.iszip64">isZip64</a> : bool
  }
  datatype <a href="#type-issue_severity">issue_severity</a> = <a href="#con-severityerror">SeverityError</a> | <a href="#con-severitywarning">SeverityWarning</a>
  type <a href="#type-validation_issue">validation_issue</a> = {
    <a href="#fld-validation_issue.severity">severity</a> : issue_severity,
    <a href="#fld-validation_issue.kind">kind</a> : error_kind,
    <a href="#fld-validation_issue.entry">entry</a> : string option,
    <a href="#fld-validation_issue.message">message</a> : string
  }
  type <a href="#type-validation_report">validation_report</a> = {
    <a href="#fld-validation_report.valid">valid</a> : bool,
    <a href="#fld-validation_report.iso21320valid">iso21320Valid</a> : bool,
    <a href="#fld-validation_report.issues">issues</a> : validation_issue list
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.defaultmethod">defaultMethod</a> : ZipFormat.method,
    <a href="#fld-write_options.deflatelevel">deflateLevel</a> : Deflate.level,
    <a href="#fld-write_options.bzip2blocksize">bzip2BlockSize</a> : int,
    <a href="#fld-write_options.lzmaprops">lzmaProps</a> : Lzma.props,
    <a href="#fld-write_options.zstdoptions">zstdOptions</a> : Zstd.encode_options,
    <a href="#fld-write_options.comment">comment</a> : string,
    <a href="#fld-write_options.prefix">prefix</a> : Word8Vector.vector,
    <a href="#fld-write_options.forcezip64">forceZip64</a> : bool,
    <a href="#fld-write_options.usedatadescriptor">useDataDescriptor</a> : bool,
    <a href="#fld-write_options.emitextendedtimestamp">emitExtendedTimestamp</a> : bool,
    <a href="#fld-write_options.reproducible">reproducible</a> : bool,
    <a href="#fld-write_options.fixedtime">fixedTime</a> : DateTime.instant option,
    <a href="#fld-write_options.sortentries">sortEntries</a> : bool,
    <a href="#fld-write_options.rngseed">rngSeed</a> : Word64.word option,
    <a href="#fld-write_options.codecs">codecs</a> : (int * codec) list
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  type <a href="#type-entry_header">entry_header</a> = {
    <a href="#fld-entry_header.name">name</a> : string,
    <a href="#fld-entry_header.kind">kind</a> : ZipFormat.entry_kind,
    <a href="#fld-entry_header.method">method</a> : ZipFormat.method option,
    <a href="#fld-entry_header.deflatelevel">deflateLevel</a> : Deflate.level option,
    <a href="#fld-entry_header.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry_header.dostime">dosTime</a> : DateTime.plain option,
    <a href="#fld-entry_header.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-entry_header.externalattrs">externalAttrs</a> : Word32.word option,
    <a href="#fld-entry_header.comment">comment</a> : string,
    <a href="#fld-entry_header.extra">extra</a> : ZipFormat.extra_field list,
    <a href="#fld-entry_header.encryption">encryption</a> : (ZipFormat.encryption * string) option
  }
  val <a href="#val-makeentryheader">makeEntryHeader</a> : string -&gt; entry_header
  type <a href="#type-entry_spec">entry_spec</a> = {
    <a href="#fld-entry_spec.header">header</a> : entry_header,
    <a href="#fld-entry_spec.data">data</a> : Word8Vector.vector
  }
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; archive
  val <a href="#val-openbyteswith">openBytesWith</a> : read_options -&gt; Word8Vector.vector -&gt; archive
  val <a href="#val-openfile">openFile</a> : string -&gt; archive
  val <a href="#val-openfilewith">openFileWith</a> : read_options -&gt; string -&gt; archive
  val <a href="#val-opensource">openSource</a> : read_options -&gt; ArchiveIo.source -&gt; archive
  val <a href="#val-close">close</a> : archive -&gt; unit
  val <a href="#val-witharchive">withArchive</a> : string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-witharchivewith">withArchiveWith</a> : read_options -&gt; string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-comment">comment</a> : archive -&gt; string
  val <a href="#val-rawcomment">rawComment</a> : archive -&gt; Word8Vector.vector
  val <a href="#val-prefixlength">prefixLength</a> : archive -&gt; IntInf.int
  val <a href="#val-prefixbytes">prefixBytes</a> : archive -&gt; Word8Vector.vector
  val <a href="#val-iszip64">isZip64</a> : archive -&gt; bool
  val <a href="#val-entrycount">entryCount</a> : archive -&gt; int
  val <a href="#val-entries">entries</a> : archive -&gt; entry list
  val <a href="#val-entryat">entryAt</a> : archive * int -&gt; entry
  val <a href="#val-find">find</a> : archive * string -&gt; entry option
  val <a href="#val-findall">findAll</a> : archive * string -&gt; entry list
  val <a href="#val-effectiveutctime">effectiveUtcTime</a> : entry -&gt; DateTime.instant
  val <a href="#val-validate">validate</a> : archive -&gt; validation_report
  val <a href="#val-verifyall">verifyAll</a> : archive -&gt; validation_issue list
  val <a href="#val-topretty">toPretty</a> : archive -&gt; unit Pretty.doc
  val <a href="#val-formatlisting">formatListing</a> : archive -&gt; string
  val <a href="#val-readentry">readEntry</a> : archive * entry -&gt; Word8Vector.vector
  val <a href="#val-readentrywithpassword">readEntryWithPassword</a> : archive * entry * string -&gt; Word8Vector.vector
  val <a href="#val-readentrytext">readEntryText</a> : archive * entry -&gt; string
  val <a href="#val-streamentry">streamEntry</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-streamentrywithpassword">streamEntryWithPassword</a> : archive * entry * string * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-readrawcompressed">readRawCompressed</a> : archive * entry -&gt; Word8Vector.vector
  val <a href="#val-streamrawcompressed">streamRawCompressed</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-createbytes">createBytes</a> : write_options -&gt; entry_spec list -&gt; Word8Vector.vector
  val <a href="#val-createfile">createFile</a> : write_options -&gt; string -&gt; entry_spec list -&gt; unit
end
</pre>

### <a name="type-archive"></a>`archive`

```sml
type archive
```

An open random-access ZIP archive backed by [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotAZip
  | Truncated
  | CorruptHeader
  | CorruptCentralDirectory
  | CorruptExtraField
  | LocalCentralMismatch
  | OverlappingEntries
  | DuplicateEntry
  | UnsafePath of ZipFormat.path_issue
  | OutputLimitExceeded
  | RatioLimitExceeded
  | EntryLimitExceeded
  | CodecLimitExceeded
  | ChecksumMismatch
  | SizeMismatch
  | UnsupportedMethod of int
  | UnsupportedEncryption
  | MultiDiskUnsupported
  | PasswordRequired
  | WrongPassword
  | AuthenticationFailed
  | Iso21320Violation
  | IoError
```

Structured failure categories raised by [`Zip`](../str/Zip.md), [`ZipStream`](../str/ZipStream.md), [`ZipEditor`](../str/ZipEditor.md), and [`ZipFs`](../str/ZipFs.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notazip"></a>`NotAZip` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptcentraldirectory"></a>`CorruptCentralDirectory` |  |  |
| <a name="con-corruptextrafield"></a>`CorruptExtraField` |  |  |
| <a name="con-localcentralmismatch"></a>`LocalCentralMismatch` |  |  |
| <a name="con-overlappingentries"></a>`OverlappingEntries` |  |  |
| <a name="con-duplicateentry"></a>`DuplicateEntry` |  |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `ZipFormat.path_issue` |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |
| <a name="con-ratiolimitexceeded"></a>`RatioLimitExceeded` |  |  |
| <a name="con-entrylimitexceeded"></a>`EntryLimitExceeded` |  |  |
| <a name="con-codeclimitexceeded"></a>`CodecLimitExceeded` |  |  |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  |  |
| <a name="con-sizemismatch"></a>`SizeMismatch` |  |  |
| <a name="con-unsupportedmethod"></a>`UnsupportedMethod` | `int` |  |
| <a name="con-unsupportedencryption"></a>`UnsupportedEncryption` |  |  |
| <a name="con-multidiskunsupported"></a>`MultiDiskUnsupported` |  |  |
| <a name="con-passwordrequired"></a>`PasswordRequired` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-authenticationfailed"></a>`AuthenticationFailed` |  |  |
| <a name="con-iso21320violation"></a>`Iso21320Violation` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-ziperror"></a>`ZipError`

```sml
exception ZipError of {
  kind : error_kind,
  entry : string option,
  offset : IntInf.int option,
  message : string
}
```

Raised on malformed archives, security-limit violations, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ziperror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-ziperror.entry"></a>`entry` | `string option` |  |
| <a name="fld-ziperror.offset"></a>`offset` | `IntInf.int option` |  |
| <a name="fld-ziperror.message"></a>`message` | `string` |  |

### <a name="type-stream_decoder"></a>`stream_decoder`

```sml
type stream_decoder = {
  feed : Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool},
  finish : unit -> unit
}
```

Pluggable streaming decompression codec for custom/override ZIP methods.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_decoder.feed"></a>`feed` | `Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}` |  |
| <a name="fld-stream_decoder.finish"></a>`finish` | `unit -> unit` |  |

### <a name="type-stream_encoder"></a>`stream_encoder`

```sml
type stream_encoder = {
  feed : Word8VectorSlice.slice -> Word8Vector.vector,
  finish : unit -> Word8Vector.vector
}
```

Pluggable streaming compression codec for custom/override ZIP methods.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_encoder.feed"></a>`feed` | `Word8VectorSlice.slice -> Word8Vector.vector` |  |
| <a name="fld-stream_encoder.finish"></a>`finish` | `unit -> Word8Vector.vector` |  |

### <a name="type-codec"></a>`codec`

```sml
type codec = {
  name : string,
  newDecoder : IntInf.int option -> stream_decoder,
  newEncoder : (Deflate.level -> stream_encoder) option
}
```

Custom compression method registration entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-codec.name"></a>`name` | `string` |  |
| <a name="fld-codec.newdecoder"></a>`newDecoder` | `IntInf.int option -> stream_decoder` |  |
| <a name="fld-codec.newencoder"></a>`newEncoder` | `(Deflate.level -> stream_encoder) option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxEntries : int option,
  maxEntryUncompressed : IntInf.int option,
  maxTotalUncompressed : IntInf.int option,
  maxCompressionRatio : int option,
  ratioMinBytes : IntInf.int,
  maxLzmaDictBytes : int option,
  maxZstdWindowBytes : IntInf.int option,
  maxExtraBytes : int,
  maxCommentBytes : int,
  allowOverlappingEntries : bool,
  allowDuplicateNames : bool,
  allowPrefixBytes : bool,
  allowTrailingBytes : bool,
  checkLocalCentralConsistency : bool,
  iso21320Only : bool
}
```

Resource and security limits enforced during archive open, read, stream, and extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-limits.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxcompressionratio"></a>`maxCompressionRatio` | `int option` |  |
| <a name="fld-limits.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxlzmadictbytes"></a>`maxLzmaDictBytes` | `int option` |  |
| <a name="fld-limits.maxzstdwindowbytes"></a>`maxZstdWindowBytes` | `IntInf.int option` |  |
| <a name="fld-limits.maxextrabytes"></a>`maxExtraBytes` | `int` |  |
| <a name="fld-limits.maxcommentbytes"></a>`maxCommentBytes` | `int` |  |
| <a name="fld-limits.allowoverlappingentries"></a>`allowOverlappingEntries` | `bool` |  |
| <a name="fld-limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |
| <a name="fld-limits.allowprefixbytes"></a>`allowPrefixBytes` | `bool` |  |
| <a name="fld-limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-limits.checklocalcentralconsistency"></a>`checkLocalCentralConsistency` | `bool` |  |
| <a name="fld-limits.iso21320only"></a>`iso21320Only` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe general-purpose default limits (forbids overlaps and local/central mismatches, allows SFX prefix).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict PKWARE limits (also forbids duplicates, prefix bytes, and trailing bytes).

### <a name="val-iso21320limits"></a>`iso21320Limits`

```sml
val iso21320Limits : limits
```

ISO/IEC 21320-1:2015 Document Container File limits (Store/Deflate only, no encryption, no prefix/trailing bytes).

### <a name="val-lenientlimits"></a>`lenientLimits`

```sml
val lenientLimits : limits
```

Lenient forensic recovery limits (permits duplicates and trailing bytes while retaining memory caps).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : limits,
  legacyEncoding : Encoding.scheme,
  utf8Mode : Encoding.error_mode,
  codecs : (int * codec) list
}
```

Options for opening and reading a ZIP archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `limits` |  |
| <a name="fld-read_options.legacyencoding"></a>`legacyEncoding` | `Encoding.scheme` |  |
| <a name="fld-read_options.utf8mode"></a>`utf8Mode` | `Encoding.error_mode` |  |
| <a name="fld-read_options.codecs"></a>`codecs` | `(int * codec) list` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options: [`defaultLimits`](#val-defaultlimits), [`Encoding.Cp437`](../../encoding/sig/ENCODING.md#con-cp437), [`Encoding.Strict`](../../encoding/sig/ENCODING.md#con-strict), no custom codecs.

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  index : int,
  name : string,
  rawName : Word8Vector.vector,
  comment : string,
  rawComment : Word8Vector.vector,
  kind : ZipFormat.entry_kind,
  method : ZipFormat.method,
  encryption : ZipFormat.encryption,
  flags : ZipFormat.flags,
  versionMadeBy : int,
  versionNeeded : int,
  hostOs : ZipFormat.host_os,
  crc32 : Word32.word,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  localHeaderOffset : IntInf.int,
  dosTime : DateTime.plain,
  utcTime : DateTime.instant option,
  internalAttrs : int,
  externalAttrs : Word32.word,
  unixMode : Word32.word option,
  uid : IntInf.int option,
  gid : IntInf.int option,
  extra : ZipFormat.extra_field list,
  rawExtra : Word8Vector.vector,
  isZip64 : bool
}
```

Metadata for one entry from the Central Directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.index"></a>`index` | `int` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |
| <a name="fld-entry.rawname"></a>`rawName` | `Word8Vector.vector` |  |
| <a name="fld-entry.comment"></a>`comment` | `string` |  |
| <a name="fld-entry.rawcomment"></a>`rawComment` | `Word8Vector.vector` |  |
| <a name="fld-entry.kind"></a>`kind` | `ZipFormat.entry_kind` |  |
| <a name="fld-entry.method"></a>`method` | `ZipFormat.method` |  |
| <a name="fld-entry.encryption"></a>`encryption` | `ZipFormat.encryption` |  |
| <a name="fld-entry.flags"></a>`flags` | `ZipFormat.flags` |  |
| <a name="fld-entry.versionmadeby"></a>`versionMadeBy` | `int` |  |
| <a name="fld-entry.versionneeded"></a>`versionNeeded` | `int` |  |
| <a name="fld-entry.hostos"></a>`hostOs` | `ZipFormat.host_os` |  |
| <a name="fld-entry.crc32"></a>`crc32` | `Word32.word` |  |
| <a name="fld-entry.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-entry.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-entry.localheaderoffset"></a>`localHeaderOffset` | `IntInf.int` |  |
| <a name="fld-entry.dostime"></a>`dosTime` | `DateTime.plain` |  |
| <a name="fld-entry.utctime"></a>`utcTime` | `DateTime.instant option` |  |
| <a name="fld-entry.internalattrs"></a>`internalAttrs` | `int` |  |
| <a name="fld-entry.externalattrs"></a>`externalAttrs` | `Word32.word` |  |
| <a name="fld-entry.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-entry.uid"></a>`uid` | `IntInf.int option` |  |
| <a name="fld-entry.gid"></a>`gid` | `IntInf.int option` |  |
| <a name="fld-entry.extra"></a>`extra` | `ZipFormat.extra_field list` |  |
| <a name="fld-entry.rawextra"></a>`rawExtra` | `Word8Vector.vector` |  |
| <a name="fld-entry.iszip64"></a>`isZip64` | `bool` |  |

### <a name="type-issue_severity"></a>`issue_severity`

```sml
datatype issue_severity = SeverityError | SeverityWarning
```

Severity of an archive validation finding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-severityerror"></a>`SeverityError` |  |  |
| <a name="con-severitywarning"></a>`SeverityWarning` |  |  |

### <a name="type-validation_issue"></a>`validation_issue`

```sml
type validation_issue = {
  severity : issue_severity,
  kind : error_kind,
  entry : string option,
  message : string
}
```

One structured finding returned by [`validate`](#val-validate) or [`verifyAll`](#val-verifyall).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_issue.severity"></a>`severity` | `issue_severity` |  |
| <a name="fld-validation_issue.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-validation_issue.entry"></a>`entry` | `string option` |  |
| <a name="fld-validation_issue.message"></a>`message` | `string` |  |

### <a name="type-validation_report"></a>`validation_report`

```sml
type validation_report = {
  valid : bool,
  iso21320Valid : bool,
  issues : validation_issue list
}
```

Summary returned by [`validate`](#val-validate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_report.valid"></a>`valid` | `bool` |  |
| <a name="fld-validation_report.iso21320valid"></a>`iso21320Valid` | `bool` |  |
| <a name="fld-validation_report.issues"></a>`issues` | `validation_issue list` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  defaultMethod : ZipFormat.method,
  deflateLevel : Deflate.level,
  bzip2BlockSize : int,
  lzmaProps : Lzma.props,
  zstdOptions : Zstd.encode_options,
  comment : string,
  prefix : Word8Vector.vector,
  forceZip64 : bool,
  useDataDescriptor : bool,
  emitExtendedTimestamp : bool,
  reproducible : bool,
  fixedTime : DateTime.instant option,
  sortEntries : bool,
  rngSeed : Word64.word option,
  codecs : (int * codec) list
}
```

Options for creating or writing a ZIP archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.defaultmethod"></a>`defaultMethod` | `ZipFormat.method` |  |
| <a name="fld-write_options.deflatelevel"></a>`deflateLevel` | `Deflate.level` |  |
| <a name="fld-write_options.bzip2blocksize"></a>`bzip2BlockSize` | `int` |  |
| <a name="fld-write_options.lzmaprops"></a>`lzmaProps` | `Lzma.props` |  |
| <a name="fld-write_options.zstdoptions"></a>`zstdOptions` | `Zstd.encode_options` |  |
| <a name="fld-write_options.comment"></a>`comment` | `string` |  |
| <a name="fld-write_options.prefix"></a>`prefix` | `Word8Vector.vector` |  |
| <a name="fld-write_options.forcezip64"></a>`forceZip64` | `bool` |  |
| <a name="fld-write_options.usedatadescriptor"></a>`useDataDescriptor` | `bool` |  |
| <a name="fld-write_options.emitextendedtimestamp"></a>`emitExtendedTimestamp` | `bool` |  |
| <a name="fld-write_options.reproducible"></a>`reproducible` | `bool` |  |
| <a name="fld-write_options.fixedtime"></a>`fixedTime` | `DateTime.instant option` |  |
| <a name="fld-write_options.sortentries"></a>`sortEntries` | `bool` |  |
| <a name="fld-write_options.rngseed"></a>`rngSeed` | `Word64.word option` |  |
| <a name="fld-write_options.codecs"></a>`codecs` | `(int * codec) list` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: [`ZipFormat.Deflate`](../sig/ZIP_FORMAT.md#con-deflate), [`Deflate.Default`](../../compress/sig/DEFLATE.md#con-default), extended timestamps enabled.

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible build write options: sorted entries, fixed 1980-01-01 DOS epoch, canonical permissions.

### <a name="type-entry_header"></a>`entry_header`

```sml
type entry_header = {
  name : string,
  kind : ZipFormat.entry_kind,
  method : ZipFormat.method option,
  deflateLevel : Deflate.level option,
  mtime : DateTime.instant option,
  dosTime : DateTime.plain option,
  unixMode : Word32.word option,
  externalAttrs : Word32.word option,
  comment : string,
  extra : ZipFormat.extra_field list,
  encryption : (ZipFormat.encryption * string) option
}
```

Per-entry metadata for creation, streaming, and editing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_header.name"></a>`name` | `string` |  |
| <a name="fld-entry_header.kind"></a>`kind` | `ZipFormat.entry_kind` |  |
| <a name="fld-entry_header.method"></a>`method` | `ZipFormat.method option` |  |
| <a name="fld-entry_header.deflatelevel"></a>`deflateLevel` | `Deflate.level option` |  |
| <a name="fld-entry_header.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.dostime"></a>`dosTime` | `DateTime.plain option` |  |
| <a name="fld-entry_header.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-entry_header.externalattrs"></a>`externalAttrs` | `Word32.word option` |  |
| <a name="fld-entry_header.comment"></a>`comment` | `string` |  |
| <a name="fld-entry_header.extra"></a>`extra` | `ZipFormat.extra_field list` |  |
| <a name="fld-entry_header.encryption"></a>`encryption` | `(ZipFormat.encryption * string) option` |  |

### <a name="val-makeentryheader"></a>`makeEntryHeader`

```sml
val makeEntryHeader : string -> entry_header
```

`makeEntryHeader name` builds a default regular-file [`entry_header`](#type-entry_header) for `name`.

**Example** `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"`

### <a name="type-entry_spec"></a>`entry_spec`

```sml
type entry_spec = {
  header : entry_header,
  data : Word8Vector.vector
}
```

One entry specification for one-shot [`createBytes`](#val-createbytes) / [`createFile`](#val-createfile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_spec.header"></a>`header` | `entry_header` |  |
| <a name="fld-entry_spec.data"></a>`data` | `Word8Vector.vector` |  |

## Opening, Inspection &amp; Validation

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> archive
```

`openBytes data` opens an in-memory ZIP archive under [`defaultReadOptions`](#val-defaultreadoptions).

**Example** `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0`

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> archive
```

`openBytesWith opts data` opens an in-memory ZIP archive under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> archive
```

`openFile path` opens a random-access disk ZIP archive under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> archive
```

`openFileWith opts path` opens a random-access disk ZIP archive under `opts`.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : read_options -> ArchiveIo.source -> archive
```

`openSource opts src` opens a ZIP archive backed by `src` under `opts`.

### <a name="val-close"></a>`close`

```sml
val close : archive -> unit
```

`close arch` closes the underlying [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source) of `arch` (idempotent).

### <a name="val-witharchive"></a>`withArchive`

```sml
val withArchive : string -> (archive -> 'a) -> 'a
```

`withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises.

### <a name="val-witharchivewith"></a>`withArchiveWith`

```sml
val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a
```

`withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes it cleanly.

### <a name="val-comment"></a>`comment`

```sml
val comment : archive -> string
```

`comment arch` returns the decoded archive comment string.

### <a name="val-rawcomment"></a>`rawComment`

```sml
val rawComment : archive -> Word8Vector.vector
```

`rawComment arch` returns the raw archive comment bytes.

### <a name="val-prefixlength"></a>`prefixLength`

```sml
val prefixLength : archive -> IntInf.int
```

`prefixLength arch` returns the byte length of any prepended SFX stub before the first ZIP record.

### <a name="val-prefixbytes"></a>`prefixBytes`

```sml
val prefixBytes : archive -> Word8Vector.vector
```

`prefixBytes arch` reads and returns any prepended SFX stub bytes.

### <a name="val-iszip64"></a>`isZip64`

```sml
val isZip64 : archive -> bool
```

`isZip64 arch` is `true` iff `arch` uses a ZIP64 End of Central Directory record or any ZIP64 entry.

### <a name="val-entrycount"></a>`entryCount`

```sml
val entryCount : archive -> int
```

`entryCount arch` returns the number of entries in `arch` in O(1).

### <a name="val-entries"></a>`entries`

```sml
val entries : archive -> entry list
```

`entries arch` returns all entries of `arch` in Central Directory order.

### <a name="val-entryat"></a>`entryAt`

```sml
val entryAt : archive * int -> entry
```

`entryAt (arch, i)` returns the `i`\-th entry (0-based) of `arch`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= entryCount arch`.

### <a name="val-find"></a>`find`

```sml
val find : archive * string -> entry option
```

`find (arch, name)` returns the last Central Directory entry named `name`, or `NONE`.

### <a name="val-findall"></a>`findAll`

```sml
val findAll : archive * string -> entry list
```

`findAll (arch, name)` returns all Central Directory entries named `name` in order.

### <a name="val-effectiveutctime"></a>`effectiveUtcTime`

```sml
val effectiveUtcTime : entry -> DateTime.instant
```

`effectiveUtcTime e` returns `#utcTime e` if present, otherwise interprets `#dosTime e` as UTC.

### <a name="val-validate"></a>`validate`

```sml
val validate : archive -> validation_report
```

`validate arch` performs a non-throwing structural, security, and ISO/IEC 21320-1 audit of `arch`.

### <a name="val-verifyall"></a>`verifyAll`

```sml
val verifyAll : archive -> validation_issue list
```

`verifyAll arch` streams and verifies CRC-32 and sizes for every unencrypted entry in `arch`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : archive -> unit Pretty.doc
```

`toPretty arch` renders a human-readable `zipinfo`\-style inspection table as a `unit Pretty.doc`.

### <a name="val-formatlisting"></a>`formatListing`

```sml
val formatListing : archive -> string
```

`formatListing arch` renders `toPretty arch` to an 80-column string.

## Reading &amp; Streaming Entry Payloads

### <a name="val-readentry"></a>`readEntry`

```sml
val readEntry : archive * entry -> Word8Vector.vector
```

`readEntry (arch, e)` decompresses, verifies CRC-32 and size, and returns the payload of `e`.

**Example** `let val z = createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}] val a = openBytes z in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"`

### <a name="val-readentrywithpassword"></a>`readEntryWithPassword`

```sml
val readEntryWithPassword : archive * entry * string -> Word8Vector.vector
```

`readEntryWithPassword (arch, e, pw)` decrypts, decompresses, and verifies `e` with password `pw`.

### <a name="val-readentrytext"></a>`readEntryText`

```sml
val readEntryText : archive * entry -> string
```

`readEntryText (arch, e)` reads `e` and validates it as UTF-8 text.

### <a name="val-streamentry"></a>`streamEntry`

```sml
val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32 at completion.

### <a name="val-streamentrywithpassword"></a>`streamEntryWithPassword`

```sml
val streamEntryWithPassword : archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntryWithPassword (arch, e, pw, emit)` decrypts and streams `e` to `emit` in constant memory.

### <a name="val-readrawcompressed"></a>`readRawCompressed`

```sml
val readRawCompressed : archive * entry -> Word8Vector.vector
```

`readRawCompressed (arch, e)` returns the exact raw compressed payload bytes of `e` without decompressing.

### <a name="val-streamrawcompressed"></a>`streamRawCompressed`

```sml
val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory.

## One-Shot Archive Creation

### <a name="val-createbytes"></a>`createBytes`

```sml
val createBytes : write_options -> entry_spec list -> Word8Vector.vector
```

`createBytes opts specs` builds a complete ZIP archive in memory from `specs`.

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : write_options -> string -> entry_spec list -> unit
```

`createFile opts path specs` writes a complete ZIP archive directly to `path`.

---

<sub>Generated by runedoc from lib/zip/zip\_sig.sml; do not edit.</sub>
