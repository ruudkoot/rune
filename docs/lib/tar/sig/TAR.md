# signature TAR

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; **TAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_sig.sml](../../../../lib/tar/tar_sig.sml) |

## Synopsis

```sml
signature TAR
structure Tar :> TAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tar`](../str/Tar.md) | Safe-by-default random-access TAR archive reader, sparse handler, validator, inspector, and one-shot creator. | [lib/tar/tar.sml](../../../../lib/tar/tar.sml) |

Safe-by-default random-access TAR archive reader, validator, and creator.

Supports transparent outer compression auto-detection, sparse-file
inspection and bounded hole expansion, [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) `tar -tv` listing, and
reproducible creation across V7, USTAR, OldGNU, GNU, POSIX PAX, and STAR.

## Contents

[Opening, Inspection &amp; Validation](#opening-inspection--validation) &middot;
[Reading &amp; Streaming Entry Payloads](#reading--streaming-entry-payloads) &middot;
[One-Shot Archive Creation](#one-shot-archive-creation)

## Interface

<pre>
signature TAR =
sig
  type <a href="#type-archive">archive</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notatar">NotATar</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptpax">CorruptPax</a>
    | <a href="#con-corruptsparse">CorruptSparse</a>
    | <a href="#con-duplicateentry">DuplicateEntry</a>
    | <a href="#con-unsafepath">UnsafePath</a> of ArchivePath.path_issue
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
    | <a href="#con-ratiolimitexceeded">RatioLimitExceeded</a>
    | <a href="#con-entrylimitexceeded">EntryLimitExceeded</a>
    | <a href="#con-headerlimitexceeded">HeaderLimitExceeded</a>
    | <a href="#con-dictlimitexceeded">DictLimitExceeded</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-sizemismatch">SizeMismatch</a>
    | <a href="#con-unsupportedfeature">UnsupportedFeature</a> of string
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-tarerror">TarError</a> of {
    <a href="#fld-tarerror.kind">kind</a> : error_kind,
    <a href="#fld-tarerror.entry">entry</a> : string option,
    <a href="#fld-tarerror.offset">offset</a> : IntInf.int option,
    <a href="#fld-tarerror.message">message</a> : string
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxstreambytes">maxStreamBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-limits.maxmetabytes">maxMetaBytes</a> : int,
    <a href="#fld-limits.maxpaxrecords">maxPaxRecords</a> : int,
    <a href="#fld-limits.maxsparseentries">maxSparseEntries</a> : int,
    <a href="#fld-limits.maxdictsize">maxDictSize</a> : int,
    <a href="#fld-limits.maxlz4blocksize">maxLz4BlockSize</a> : int,
    <a href="#fld-limits.allowtrailingbytes">allowTrailingBytes</a> : bool,
    <a href="#fld-limits.allowduplicatenames">allowDuplicateNames</a> : bool,
    <a href="#fld-limits.requiretwozeroblocks">requireTwoZeroBlocks</a> : bool
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-lenientlimits">lenientLimits</a> : limits
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : limits,
    <a href="#fld-read_options.compressionoverride">compressionOverride</a> : TarCodec.compression option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.index">index</a> : int,
    <a href="#fld-entry.headeroffset">headerOffset</a> : IntInf.int,
    <a href="#fld-entry.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-entry.header">header</a> : TarFormat.header,
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.entrytype">entryType</a> : TarFormat.entry_type,
    <a href="#fld-entry.linkname">linkName</a> : string,
    <a href="#fld-entry.mode">mode</a> : Word32.word,
    <a href="#fld-entry.uid">uid</a> : IntInf.int,
    <a href="#fld-entry.gid">gid</a> : IntInf.int,
    <a href="#fld-entry.uname">uname</a> : string,
    <a href="#fld-entry.gname">gname</a> : string,
    <a href="#fld-entry.size">size</a> : IntInf.int,
    <a href="#fld-entry.physicalsize">physicalSize</a> : IntInf.int,
    <a href="#fld-entry.mtime">mtime</a> : DateTime.instant,
    <a href="#fld-entry.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry.devmajor">devMajor</a> : IntInf.int,
    <a href="#fld-entry.devminor">devMinor</a> : IntInf.int,
    <a href="#fld-entry.sparsemap">sparseMap</a> : TarFormat.sparse_entry list option,
    <a href="#fld-entry.xattrs">xattrs</a> : (string * Word8Vector.vector) list,
    <a href="#fld-entry.paxrecords">paxRecords</a> : (string * string) list
  }
  datatype <a href="#type-issue_severity">issue_severity</a> = datatype ArchiveFs.issue_severity
  type <a href="#type-validation_issue">validation_issue</a> = {
    <a href="#fld-validation_issue.severity">severity</a> : issue_severity,
    <a href="#fld-validation_issue.kind">kind</a> : error_kind,
    <a href="#fld-validation_issue.entry">entry</a> : string option,
    <a href="#fld-validation_issue.message">message</a> : string
  }
  type <a href="#type-validation_report">validation_report</a> = {
    <a href="#fld-validation_report.valid">valid</a> : bool,
    <a href="#fld-validation_report.issues">issues</a> : validation_issue list
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.format">format</a> : TarFormat.format,
    <a href="#fld-write_options.compression">compression</a> : TarCodec.compression,
    <a href="#fld-write_options.reproducible">reproducible</a> : bool,
    <a href="#fld-write_options.fixedtime">fixedTime</a> : DateTime.instant option,
    <a href="#fld-write_options.sortentries">sortEntries</a> : bool
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  type <a href="#type-entry_header">entry_header</a> = {
    <a href="#fld-entry_header.name">name</a> : string,
    <a href="#fld-entry_header.entrytype">entryType</a> : TarFormat.entry_type,
    <a href="#fld-entry_header.linkname">linkName</a> : string,
    <a href="#fld-entry_header.mode">mode</a> : Word32.word option,
    <a href="#fld-entry_header.uid">uid</a> : IntInf.int option,
    <a href="#fld-entry_header.gid">gid</a> : IntInf.int option,
    <a href="#fld-entry_header.uname">uname</a> : string,
    <a href="#fld-entry_header.gname">gname</a> : string,
    <a href="#fld-entry_header.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry_header.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry_header.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry_header.devmajor">devMajor</a> : IntInf.int,
    <a href="#fld-entry_header.devminor">devMinor</a> : IntInf.int,
    <a href="#fld-entry_header.xattrs">xattrs</a> : (string * Word8Vector.vector) list,
    <a href="#fld-entry_header.paxrecords">paxRecords</a> : (string * string) list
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
  val <a href="#val-opensource">openSource</a> : read_options -&gt; ByteSource.source -&gt; archive
  val <a href="#val-close">close</a> : archive -&gt; unit
  val <a href="#val-witharchive">withArchive</a> : string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-witharchivewith">withArchiveWith</a> : read_options -&gt; string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-compression">compression</a> : archive -&gt; TarCodec.compression
  val <a href="#val-hasglobalpax">hasGlobalPax</a> : archive -&gt; bool
  val <a href="#val-eoaoffset">eoaOffset</a> : archive -&gt; IntInf.int
  val <a href="#val-uncompressedsize">uncompressedSize</a> : archive -&gt; IntInf.int
  val <a href="#val-entrycount">entryCount</a> : archive -&gt; int
  val <a href="#val-entries">entries</a> : archive -&gt; entry list
  val <a href="#val-entryat">entryAt</a> : archive * int -&gt; entry
  val <a href="#val-find">find</a> : archive * string -&gt; entry option
  val <a href="#val-findall">findAll</a> : archive * string -&gt; entry list
  val <a href="#val-validate">validate</a> : archive -&gt; validation_report
  val <a href="#val-verifyall">verifyAll</a> : archive -&gt; validation_issue list
  val <a href="#val-topretty">toPretty</a> : archive -&gt; unit Pretty.doc
  val <a href="#val-formatlisting">formatListing</a> : archive -&gt; string
  val <a href="#val-readentry">readEntry</a> : archive * entry -&gt; Word8Vector.vector
  val <a href="#val-readentrytext">readEntryText</a> : archive * entry -&gt; string
  val <a href="#val-streamentry">streamEntry</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-streamrawpayload">streamRawPayload</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-createbytes">createBytes</a> : write_options -&gt; entry_spec list -&gt; Word8Vector.vector
  val <a href="#val-createfile">createFile</a> : write_options -&gt; string -&gt; entry_spec list -&gt; unit
end
</pre>

### <a name="type-archive"></a>`archive`

```sml
type archive
```

An open random-access TAR archive (backed by [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) for `.tar` or bounded decoded bytes for compressed tarballs).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotATar
  | Truncated
  | CorruptHeader
  | CorruptPax
  | CorruptSparse
  | DuplicateEntry
  | UnsafePath of ArchivePath.path_issue
  | OutputLimitExceeded
  | RatioLimitExceeded
  | EntryLimitExceeded
  | HeaderLimitExceeded
  | DictLimitExceeded
  | ChecksumMismatch
  | SizeMismatch
  | UnsupportedFeature of string
  | IoError
```

Structured failure categories raised by [`Tar`](../str/Tar.md), [`TarStream`](../str/TarStream.md), [`TarEditor`](../str/TarEditor.md), and [`TarFs`](../str/TarFs.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notatar"></a>`NotATar` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptpax"></a>`CorruptPax` |  |  |
| <a name="con-corruptsparse"></a>`CorruptSparse` |  |  |
| <a name="con-duplicateentry"></a>`DuplicateEntry` |  |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `ArchivePath.path_issue` |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |
| <a name="con-ratiolimitexceeded"></a>`RatioLimitExceeded` |  |  |
| <a name="con-entrylimitexceeded"></a>`EntryLimitExceeded` |  |  |
| <a name="con-headerlimitexceeded"></a>`HeaderLimitExceeded` |  |  |
| <a name="con-dictlimitexceeded"></a>`DictLimitExceeded` |  |  |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  |  |
| <a name="con-sizemismatch"></a>`SizeMismatch` |  |  |
| <a name="con-unsupportedfeature"></a>`UnsupportedFeature` | `string` |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-tarerror"></a>`TarError`

```sml
exception TarError of {
  kind : error_kind,
  entry : string option,
  offset : IntInf.int option,
  message : string
}
```

Raised on malformed tarballs, security-limit violations, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tarerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-tarerror.entry"></a>`entry` | `string option` |  |
| <a name="fld-tarerror.offset"></a>`offset` | `IntInf.int option` |  |
| <a name="fld-tarerror.message"></a>`message` | `string` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxEntries : int option,
  maxEntryUncompressed : IntInf.int option,
  maxTotalUncompressed : IntInf.int option,
  maxStreamBytes : IntInf.int option,
  maxCompressionRatio : int option,
  ratioMinBytes : IntInf.int,
  maxMetaBytes : int,
  maxPaxRecords : int,
  maxSparseEntries : int,
  maxDictSize : int,
  maxLz4BlockSize : int,
  allowTrailingBytes : bool,
  allowDuplicateNames : bool,
  requireTwoZeroBlocks : bool
}
```

Resource and security limits enforced during open, decode, stream, and extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-limits.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxstreambytes"></a>`maxStreamBytes` | `IntInf.int option` |  |
| <a name="fld-limits.maxcompressionratio"></a>`maxCompressionRatio` | `int option` |  |
| <a name="fld-limits.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxmetabytes"></a>`maxMetaBytes` | `int` |  |
| <a name="fld-limits.maxpaxrecords"></a>`maxPaxRecords` | `int` |  |
| <a name="fld-limits.maxsparseentries"></a>`maxSparseEntries` | `int` |  |
| <a name="fld-limits.maxdictsize"></a>`maxDictSize` | `int` |  |
| <a name="fld-limits.maxlz4blocksize"></a>`maxLz4BlockSize` | `int` |  |
| <a name="fld-limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |
| <a name="fld-limits.requiretwozeroblocks"></a>`requireTwoZeroBlocks` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe general-purpose default limits (caps entries, entry/total sizes, sparse holes, PAX meta, XZ/LZ4 memory).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict POSIX limits (forbids trailing non-zero bytes, duplicate names, requires two zero EOA blocks).

### <a name="val-lenientlimits"></a>`lenientLimits`

```sml
val lenientLimits : limits
```

Lenient recovery limits (larger quotas while preserving OOM &amp; sparse bomb guards).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : limits,
  compressionOverride : TarCodec.compression option
}
```

Options for opening and reading a TAR archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `limits` |  |
| <a name="fld-read_options.compressionoverride"></a>`compressionOverride` | `TarCodec.compression option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options: [`defaultLimits`](#val-defaultlimits), auto-detected outer compression.

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  index : int,
  headerOffset : IntInf.int,
  dataOffset : IntInf.int,
  header : TarFormat.header,
  name : string,
  entryType : TarFormat.entry_type,
  linkName : string,
  mode : Word32.word,
  uid : IntInf.int,
  gid : IntInf.int,
  uname : string,
  gname : string,
  size : IntInf.int,
  physicalSize : IntInf.int,
  mtime : DateTime.instant,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  devMajor : IntInf.int,
  devMinor : IntInf.int,
  sparseMap : TarFormat.sparse_entry list option,
  xattrs : (string * Word8Vector.vector) list,
  paxRecords : (string * string) list
}
```

Metadata for one entry indexed in a TAR archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.index"></a>`index` | `int` |  |
| <a name="fld-entry.headeroffset"></a>`headerOffset` | `IntInf.int` |  |
| <a name="fld-entry.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-entry.header"></a>`header` | `TarFormat.header` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |
| <a name="fld-entry.entrytype"></a>`entryType` | `TarFormat.entry_type` |  |
| <a name="fld-entry.linkname"></a>`linkName` | `string` |  |
| <a name="fld-entry.mode"></a>`mode` | `Word32.word` |  |
| <a name="fld-entry.uid"></a>`uid` | `IntInf.int` |  |
| <a name="fld-entry.gid"></a>`gid` | `IntInf.int` |  |
| <a name="fld-entry.uname"></a>`uname` | `string` |  |
| <a name="fld-entry.gname"></a>`gname` | `string` |  |
| <a name="fld-entry.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-entry.physicalsize"></a>`physicalSize` | `IntInf.int` |  |
| <a name="fld-entry.mtime"></a>`mtime` | `DateTime.instant` |  |
| <a name="fld-entry.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry.devmajor"></a>`devMajor` | `IntInf.int` |  |
| <a name="fld-entry.devminor"></a>`devMinor` | `IntInf.int` |  |
| <a name="fld-entry.sparsemap"></a>`sparseMap` | `TarFormat.sparse_entry list option` |  |
| <a name="fld-entry.xattrs"></a>`xattrs` | `(string * Word8Vector.vector) list` |  |
| <a name="fld-entry.paxrecords"></a>`paxRecords` | `(string * string) list` |  |

### <a name="type-issue_severity"></a>`issue_severity`

```sml
datatype issue_severity = datatype ArchiveFs.issue_severity
```

Severity of an archive validation finding (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-validation_issue"></a>`validation_issue`

```sml
type validation_issue = {
  severity : issue_severity,
  kind : error_kind,
  entry : string option,
  message : string
}
```

One structured finding returned by [`validate`](#val-validate).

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
  issues : validation_issue list
}
```

Summary returned by [`validate`](#val-validate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_report.valid"></a>`valid` | `bool` |  |
| <a name="fld-validation_report.issues"></a>`issues` | `validation_issue list` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  format : TarFormat.format,
  compression : TarCodec.compression,
  reproducible : bool,
  fixedTime : DateTime.instant option,
  sortEntries : bool
}
```

Options for creating or writing a TAR archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.format"></a>`format` | `TarFormat.format` |  |
| <a name="fld-write_options.compression"></a>`compression` | `TarCodec.compression` |  |
| <a name="fld-write_options.reproducible"></a>`reproducible` | `bool` |  |
| <a name="fld-write_options.fixedtime"></a>`fixedTime` | `DateTime.instant option` |  |
| <a name="fld-write_options.sortentries"></a>`sortEntries` | `bool` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: `FormatPax`, `Uncompressed`.

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible write options: sorted entries, `FormatPax`, pinned 1970-01-01 epoch, uid/gid 0, canonical perms.

### <a name="type-entry_header"></a>`entry_header`

```sml
type entry_header = {
  name : string,
  entryType : TarFormat.entry_type,
  linkName : string,
  mode : Word32.word option,
  uid : IntInf.int option,
  gid : IntInf.int option,
  uname : string,
  gname : string,
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  devMajor : IntInf.int,
  devMinor : IntInf.int,
  xattrs : (string * Word8Vector.vector) list,
  paxRecords : (string * string) list
}
```

Per-entry metadata for creation, streaming, and editing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_header.name"></a>`name` | `string` |  |
| <a name="fld-entry_header.entrytype"></a>`entryType` | `TarFormat.entry_type` |  |
| <a name="fld-entry_header.linkname"></a>`linkName` | `string` |  |
| <a name="fld-entry_header.mode"></a>`mode` | `Word32.word option` |  |
| <a name="fld-entry_header.uid"></a>`uid` | `IntInf.int option` |  |
| <a name="fld-entry_header.gid"></a>`gid` | `IntInf.int option` |  |
| <a name="fld-entry_header.uname"></a>`uname` | `string` |  |
| <a name="fld-entry_header.gname"></a>`gname` | `string` |  |
| <a name="fld-entry_header.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.devmajor"></a>`devMajor` | `IntInf.int` |  |
| <a name="fld-entry_header.devminor"></a>`devMinor` | `IntInf.int` |  |
| <a name="fld-entry_header.xattrs"></a>`xattrs` | `(string * Word8Vector.vector) list` |  |
| <a name="fld-entry_header.paxrecords"></a>`paxRecords` | `(string * string) list` |  |

### <a name="val-makeentryheader"></a>`makeEntryHeader`

```sml
val makeEntryHeader : string -> entry_header
```

`makeEntryHeader name` builds a default regular-file [`entry_header`](#type-entry_header) for `name`.

**Example** `#name (makeEntryHeader "src/main.sml") = "src/main.sml"`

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

`openBytes data` opens an in-memory `.tar` or compressed tarball under [`defaultReadOptions`](#val-defaultreadoptions).

**Example** `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0`

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> archive
```

`openBytesWith opts data` opens an in-memory tarball under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> archive
```

`openFile path` opens an on-disk `.tar` or compressed tarball under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> archive
```

`openFileWith opts path` opens an on-disk tarball under `opts`.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : read_options -> ByteSource.source -> archive
```

`openSource opts src` opens a tarball backed by `src` under `opts`.

### <a name="val-close"></a>`close`

```sml
val close : archive -> unit
```

`close arch` closes the underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) (idempotent).

### <a name="val-witharchive"></a>`withArchive`

```sml
val withArchive : string -> (archive -> 'a) -> 'a
```

`withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises.

### <a name="val-witharchivewith"></a>`withArchiveWith`

```sml
val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a
```

`withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly.

### <a name="val-compression"></a>`compression`

```sml
val compression : archive -> TarCodec.compression
```

`compression arch` returns the detected or configured outer compression of `arch`.

### <a name="val-hasglobalpax"></a>`hasGlobalPax`

```sml
val hasGlobalPax : archive -> bool
```

`hasGlobalPax arch` is `true` iff `arch` contained at least one global PAX `'g'` header.

### <a name="val-eoaoffset"></a>`eoaOffset`

```sml
val eoaOffset : archive -> IntInf.int
```

`eoaOffset arch` returns the byte offset in the uncompressed TAR stream where End-Of-Archive begins.

### <a name="val-uncompressedsize"></a>`uncompressedSize`

```sml
val uncompressedSize : archive -> IntInf.int
```

`uncompressedSize arch` returns the total byte size of the uncompressed TAR stream.

### <a name="val-entrycount"></a>`entryCount`

```sml
val entryCount : archive -> int
```

`entryCount arch` returns the number of entries in `arch` in O(1).

### <a name="val-entries"></a>`entries`

```sml
val entries : archive -> entry list
```

`entries arch` returns all entries of `arch` in archive order.

### <a name="val-entryat"></a>`entryAt`

```sml
val entryAt : archive * int -> entry
```

`entryAt (arch, i)` returns the `i`\-th entry (0-based).

### <a name="val-find"></a>`find`

```sml
val find : archive * string -> entry option
```

`find (arch, name)` returns the last entry named `name`, or `NONE`.

### <a name="val-findall"></a>`findAll`

```sml
val findAll : archive * string -> entry list
```

`findAll (arch, name)` returns all entries named `name` in order.

### <a name="val-validate"></a>`validate`

```sml
val validate : archive -> validation_report
```

`validate arch` performs a non-throwing structural and security audit of `arch`.

### <a name="val-verifyall"></a>`verifyAll`

```sml
val verifyAll : archive -> validation_issue list
```

`verifyAll arch` streams and verifies payload bounds/readability for every entry in `arch`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : archive -> unit Pretty.doc
```

`toPretty arch` renders a `tar -tv`\-style inspection listing as a `unit Pretty.doc`.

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

`readEntry (arch, e)` reads the logical bytes of `e` (expanding sparse holes with zeros within `maxEntryUncompressed`).

**Example** `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi tar"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi tar"`

### <a name="val-readentrytext"></a>`readEntryText`

```sml
val readEntryText : archive * entry -> string
```

`readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text.

### <a name="val-streamentry"></a>`streamEntry`

```sml
val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntry (arch, e, emit)` streams logical chunks of `e` (expanding sparse holes in O(1) memory) to `emit`.

### <a name="val-streamrawpayload"></a>`streamRawPayload`

```sml
val streamRawPayload : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamRawPayload (arch, e, emit)` streams the raw stored payload bytes of `e` without expanding sparse holes.

## One-Shot Archive Creation

### <a name="val-createbytes"></a>`createBytes`

```sml
val createBytes : write_options -> entry_spec list -> Word8Vector.vector
```

`createBytes opts specs` builds a complete `.tar` (or compressed tarball) in memory.

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : write_options -> string -> entry_spec list -> unit
```

`createFile opts path specs` writes a complete tarball directly to `path`.

---

<sub>Generated by runedoc from lib/tar/tar\_sig.sml; do not edit.</sub>
