# signature LHA

[LHA archives](../README.md) &rsaquo; Compression &rsaquo; **LHA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/lha/lha\_sig.sml](../../../../lib/lha/lha_sig.sml) |

## Synopsis

```sml
signature LHA
structure Lha :> LHA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lha`](../str/Lha.md) | Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader, validator, inspector, and one-shot creator (docs/plans/lib/lha.md, M5). | [lib/lha/lha.sml](../../../../lib/lha/lha.sml) |

Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader,
validator, inspector, and one-shot creator (Levels 0-3, all standard and
classic codecs, Shift\_JIS-safe filenames, SFX stubs, 64-bit sizes).

## Contents

[Opening, Inspection &amp; Validation](#opening-inspection--validation) &middot;
[Reading &amp; Streaming Entry Payloads](#reading--streaming-entry-payloads) &middot;
[One-Shot Archive Creation](#one-shot-archive-creation)

## Interface

<pre>
signature LHA =
sig
  type <a href="#type-archive">archive</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notanlha">NotAnLha</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptextendedheader">CorruptExtendedHeader</a>
    | <a href="#con-duplicateentry">DuplicateEntry</a>
    | <a href="#con-unsafepath">UnsafePath</a> of LhaFormat.path_issue
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
    | <a href="#con-ratiolimitexceeded">RatioLimitExceeded</a>
    | <a href="#con-entrylimitexceeded">EntryLimitExceeded</a>
    | <a href="#con-headerlimitexceeded">HeaderLimitExceeded</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-sizemismatch">SizeMismatch</a>
    | <a href="#con-unsupportedmethod">UnsupportedMethod</a> of string
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-lhaerror">LhaError</a> of {
    <a href="#fld-lhaerror.kind">kind</a> : error_kind,
    <a href="#fld-lhaerror.entry">entry</a> : string option,
    <a href="#fld-lhaerror.offset">offset</a> : IntInf.int option,
    <a href="#fld-lhaerror.message">message</a> : string
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : int,
    <a href="#fld-limits.maxextendedheaders">maxExtendedHeaders</a> : int,
    <a href="#fld-limits.maxscanbytes">maxScanBytes</a> : IntInf.int,
    <a href="#fld-limits.allowprefixbytes">allowPrefixBytes</a> : bool,
    <a href="#fld-limits.allowtrailingbytes">allowTrailingBytes</a> : bool,
    <a href="#fld-limits.allowduplicatenames">allowDuplicateNames</a> : bool
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-lenientlimits">lenientLimits</a> : limits
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : limits,
    <a href="#fld-read_options.defaultencoding">defaultEncoding</a> : Encoding.scheme,
    <a href="#fld-read_options.encodingoverride">encodingOverride</a> : Encoding.scheme option,
    <a href="#fld-read_options.texterrormode">textErrorMode</a> : Encoding.error_mode,
    <a href="#fld-read_options.normalizedoscase">normalizeDosCase</a> : bool
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.index">index</a> : int,
    <a href="#fld-entry.headeroffset">headerOffset</a> : IntInf.int,
    <a href="#fld-entry.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-entry.header">header</a> : LhaFormat.header,
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.kind">kind</a> : LhaFormat.entry_kind,
    <a href="#fld-entry.method">method</a> : LhaFormat.method,
    <a href="#fld-entry.level">level</a> : LhaFormat.header_level,
    <a href="#fld-entry.hostos">hostOs</a> : LhaFormat.host_os,
    <a href="#fld-entry.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-entry.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-entry.crc16">crc16</a> : Word32.word,
    <a href="#fld-entry.mtimedos">mtimeDos</a> : DateTime.plain option,
    <a href="#fld-entry.mtimeutc">mtimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.atimeutc">atimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.ctimeutc">ctimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-entry.uid">uid</a> : int option,
    <a href="#fld-entry.gid">gid</a> : int option,
    <a href="#fld-entry.username">userName</a> : string option,
    <a href="#fld-entry.groupname">groupName</a> : string option,
    <a href="#fld-entry.comment">comment</a> : string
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
    <a href="#fld-validation_report.issues">issues</a> : validation_issue list
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.headerlevel">headerLevel</a> : LhaFormat.header_level,
    <a href="#fld-write_options.defaultmethod">defaultMethod</a> : LhaFormat.method,
    <a href="#fld-write_options.fallbacktostore">fallbackToStore</a> : bool,
    <a href="#fld-write_options.hostos">hostOs</a> : LhaFormat.host_os,
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.emitcodepage">emitCodepage</a> : bool,
    <a href="#fld-write_options.emitwindowstimestamps">emitWindowsTimestamps</a> : bool,
    <a href="#fld-write_options.emit64bitsizes">emit64BitSizes</a> : bool,
    <a href="#fld-write_options.prefix">prefix</a> : Word8Vector.vector,
    <a href="#fld-write_options.reproducible">reproducible</a> : bool,
    <a href="#fld-write_options.fixedtime">fixedTime</a> : DateTime.instant option,
    <a href="#fld-write_options.sortentries">sortEntries</a> : bool,
    <a href="#fld-write_options.maxstreambufferbytes">maxStreamBufferBytes</a> : int
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  type <a href="#type-entry_header">entry_header</a> = {
    <a href="#fld-entry_header.name">name</a> : string,
    <a href="#fld-entry_header.kind">kind</a> : LhaFormat.entry_kind,
    <a href="#fld-entry_header.method">method</a> : LhaFormat.method option,
    <a href="#fld-entry_header.level">level</a> : LhaFormat.header_level option,
    <a href="#fld-entry_header.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry_header.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry_header.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry_header.dostime">dosTime</a> : DateTime.plain option,
    <a href="#fld-entry_header.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-entry_header.dosattrs">dosAttrs</a> : Word8.word option,
    <a href="#fld-entry_header.uid">uid</a> : int option,
    <a href="#fld-entry_header.gid">gid</a> : int option,
    <a href="#fld-entry_header.username">userName</a> : string option,
    <a href="#fld-entry_header.groupname">groupName</a> : string option,
    <a href="#fld-entry_header.comment">comment</a> : string,
    <a href="#fld-entry_header.extraheaders">extraHeaders</a> : LhaFormat.ext_header list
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
  val <a href="#val-prefixlength">prefixLength</a> : archive -&gt; IntInf.int
  val <a href="#val-prefixbytes">prefixBytes</a> : archive -&gt; Word8Vector.vector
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
  val <a href="#val-readentrytext">readEntryText</a> : archive * entry -&gt; string
  val <a href="#val-streamentry">streamEntry</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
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

An open random-access LHA archive backed by [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotAnLha
  | Truncated
  | CorruptHeader
  | CorruptExtendedHeader
  | DuplicateEntry
  | UnsafePath of LhaFormat.path_issue
  | OutputLimitExceeded
  | RatioLimitExceeded
  | EntryLimitExceeded
  | HeaderLimitExceeded
  | ChecksumMismatch
  | SizeMismatch
  | UnsupportedMethod of string
  | IoError
```

Structured failure categories raised by [`Lha`](../str/Lha.md), [`LhaStream`](../str/LhaStream.md), [`LhaEditor`](../str/LhaEditor.md), and [`LhaFs`](../str/LhaFs.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notanlha"></a>`NotAnLha` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptextendedheader"></a>`CorruptExtendedHeader` |  |  |
| <a name="con-duplicateentry"></a>`DuplicateEntry` |  |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `LhaFormat.path_issue` |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |
| <a name="con-ratiolimitexceeded"></a>`RatioLimitExceeded` |  |  |
| <a name="con-entrylimitexceeded"></a>`EntryLimitExceeded` |  |  |
| <a name="con-headerlimitexceeded"></a>`HeaderLimitExceeded` |  |  |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  |  |
| <a name="con-sizemismatch"></a>`SizeMismatch` |  |  |
| <a name="con-unsupportedmethod"></a>`UnsupportedMethod` | `string` |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-lhaerror"></a>`LhaError`

```sml
exception LhaError of {
  kind : error_kind,
  entry : string option,
  offset : IntInf.int option,
  message : string
}
```

Raised on malformed archives, security-limit violations, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lhaerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-lhaerror.entry"></a>`entry` | `string option` |  |
| <a name="fld-lhaerror.offset"></a>`offset` | `IntInf.int option` |  |
| <a name="fld-lhaerror.message"></a>`message` | `string` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxEntries : int option,
  maxEntryUncompressed : IntInf.int option,
  maxTotalUncompressed : IntInf.int option,
  maxCompressionRatio : int option,
  ratioMinBytes : IntInf.int,
  maxHeaderBytes : int,
  maxExtendedHeaders : int,
  maxScanBytes : IntInf.int,
  allowPrefixBytes : bool,
  allowTrailingBytes : bool,
  allowDuplicateNames : bool
}
```

Resource and security limits enforced during open, read, stream, and extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-limits.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxcompressionratio"></a>`maxCompressionRatio` | `int option` |  |
| <a name="fld-limits.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxheaderbytes"></a>`maxHeaderBytes` | `int` |  |
| <a name="fld-limits.maxextendedheaders"></a>`maxExtendedHeaders` | `int` |  |
| <a name="fld-limits.maxscanbytes"></a>`maxScanBytes` | `IntInf.int` |  |
| <a name="fld-limits.allowprefixbytes"></a>`allowPrefixBytes` | `bool` |  |
| <a name="fld-limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe general-purpose default limits (allows SFX scan \<= 1 MiB, caps sizes/ratio/headers).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict limits (forbids SFX prefix, trailing bytes, and duplicate names).

### <a name="val-lenientlimits"></a>`lenientLimits`

```sml
val lenientLimits : limits
```

Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk while keeping memory caps).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : limits,
  defaultEncoding : Encoding.scheme,
  encodingOverride : Encoding.scheme option,
  textErrorMode : Encoding.error_mode,
  normalizeDosCase : bool
}
```

Options for opening and reading an LHA archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `limits` |  |
| <a name="fld-read_options.defaultencoding"></a>`defaultEncoding` | `Encoding.scheme` |  |
| <a name="fld-read_options.encodingoverride"></a>`encodingOverride` | `Encoding.scheme option` |  |
| <a name="fld-read_options.texterrormode"></a>`textErrorMode` | `Encoding.error_mode` |  |
| <a name="fld-read_options.normalizedoscase"></a>`normalizeDosCase` | `bool` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options: [`defaultLimits`](#val-defaultlimits), [`Encoding.ShiftJis`](../../encoding/sig/ENCODING.md#con-shiftjis) fallback (UTF-8 sniffed first), [`Encoding.Strict`](../../encoding/sig/ENCODING.md#con-strict), case preserved.

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  index : int,
  headerOffset : IntInf.int,
  dataOffset : IntInf.int,
  header : LhaFormat.header,
  name : string,
  kind : LhaFormat.entry_kind,
  method : LhaFormat.method,
  level : LhaFormat.header_level,
  hostOs : LhaFormat.host_os,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  crc16 : Word32.word,
  mtimeDos : DateTime.plain option,
  mtimeUtc : DateTime.instant option,
  atimeUtc : DateTime.instant option,
  ctimeUtc : DateTime.instant option,
  unixMode : Word32.word option,
  uid : int option,
  gid : int option,
  userName : string option,
  groupName : string option,
  comment : string
}
```

Metadata for one entry indexed in an LHA archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.index"></a>`index` | `int` |  |
| <a name="fld-entry.headeroffset"></a>`headerOffset` | `IntInf.int` |  |
| <a name="fld-entry.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-entry.header"></a>`header` | `LhaFormat.header` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |
| <a name="fld-entry.kind"></a>`kind` | `LhaFormat.entry_kind` |  |
| <a name="fld-entry.method"></a>`method` | `LhaFormat.method` |  |
| <a name="fld-entry.level"></a>`level` | `LhaFormat.header_level` |  |
| <a name="fld-entry.hostos"></a>`hostOs` | `LhaFormat.host_os` |  |
| <a name="fld-entry.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-entry.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-entry.crc16"></a>`crc16` | `Word32.word` |  |
| <a name="fld-entry.mtimedos"></a>`mtimeDos` | `DateTime.plain option` |  |
| <a name="fld-entry.mtimeutc"></a>`mtimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.atimeutc"></a>`atimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.ctimeutc"></a>`ctimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-entry.uid"></a>`uid` | `int option` |  |
| <a name="fld-entry.gid"></a>`gid` | `int option` |  |
| <a name="fld-entry.username"></a>`userName` | `string option` |  |
| <a name="fld-entry.groupname"></a>`groupName` | `string option` |  |
| <a name="fld-entry.comment"></a>`comment` | `string` |  |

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
  headerLevel : LhaFormat.header_level,
  defaultMethod : LhaFormat.method,
  fallbackToStore : bool,
  hostOs : LhaFormat.host_os,
  encoding : Encoding.scheme,
  emitCodepage : bool,
  emitWindowsTimestamps : bool,
  emit64BitSizes : bool,
  prefix : Word8Vector.vector,
  reproducible : bool,
  fixedTime : DateTime.instant option,
  sortEntries : bool,
  maxStreamBufferBytes : int
}
```

Options for creating or writing an LHA archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.headerlevel"></a>`headerLevel` | `LhaFormat.header_level` |  |
| <a name="fld-write_options.defaultmethod"></a>`defaultMethod` | `LhaFormat.method` |  |
| <a name="fld-write_options.fallbacktostore"></a>`fallbackToStore` | `bool` |  |
| <a name="fld-write_options.hostos"></a>`hostOs` | `LhaFormat.host_os` |  |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.emitcodepage"></a>`emitCodepage` | `bool` |  |
| <a name="fld-write_options.emitwindowstimestamps"></a>`emitWindowsTimestamps` | `bool` |  |
| <a name="fld-write_options.emit64bitsizes"></a>`emit64BitSizes` | `bool` |  |
| <a name="fld-write_options.prefix"></a>`prefix` | `Word8Vector.vector` |  |
| <a name="fld-write_options.reproducible"></a>`reproducible` | `bool` |  |
| <a name="fld-write_options.fixedtime"></a>`fixedTime` | `DateTime.instant option` |  |
| <a name="fld-write_options.sortentries"></a>`sortEntries` | `bool` |  |
| <a name="fld-write_options.maxstreambufferbytes"></a>`maxStreamBufferBytes` | `int` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: `Level2`, `Lh5`, `fallbackToStore = true`, [`Unix`](../../basis/str/Unix.md), [`Utf8`](../../unicode/str/Utf8.md).

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible write options: sorted entries, `Level2`, `Lh5`, pinned 1980-01-01 epoch, canonical Unix permissions.

### <a name="type-entry_header"></a>`entry_header`

```sml
type entry_header = {
  name : string,
  kind : LhaFormat.entry_kind,
  method : LhaFormat.method option,
  level : LhaFormat.header_level option,
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  dosTime : DateTime.plain option,
  unixMode : Word32.word option,
  dosAttrs : Word8.word option,
  uid : int option,
  gid : int option,
  userName : string option,
  groupName : string option,
  comment : string,
  extraHeaders : LhaFormat.ext_header list
}
```

Per-entry metadata for creation, streaming, and editing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_header.name"></a>`name` | `string` |  |
| <a name="fld-entry_header.kind"></a>`kind` | `LhaFormat.entry_kind` |  |
| <a name="fld-entry_header.method"></a>`method` | `LhaFormat.method option` |  |
| <a name="fld-entry_header.level"></a>`level` | `LhaFormat.header_level option` |  |
| <a name="fld-entry_header.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.dostime"></a>`dosTime` | `DateTime.plain option` |  |
| <a name="fld-entry_header.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-entry_header.dosattrs"></a>`dosAttrs` | `Word8.word option` |  |
| <a name="fld-entry_header.uid"></a>`uid` | `int option` |  |
| <a name="fld-entry_header.gid"></a>`gid` | `int option` |  |
| <a name="fld-entry_header.username"></a>`userName` | `string option` |  |
| <a name="fld-entry_header.groupname"></a>`groupName` | `string option` |  |
| <a name="fld-entry_header.comment"></a>`comment` | `string` |  |
| <a name="fld-entry_header.extraheaders"></a>`extraHeaders` | `LhaFormat.ext_header list` |  |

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

`openBytes data` opens an in-memory LHA archive under [`defaultReadOptions`](#val-defaultreadoptions).

**Example** `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0`

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> archive
```

`openBytesWith opts data` opens an in-memory LHA archive under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> archive
```

`openFile path` opens an on-disk LHA archive under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> archive
```

`openFileWith opts path` opens an on-disk LHA archive under `opts`.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : read_options -> ArchiveIo.source -> archive
```

`openSource opts src` opens an LHA archive backed by `src` under `opts`.

### <a name="val-close"></a>`close`

```sml
val close : archive -> unit
```

`close arch` closes the underlying [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source) (idempotent).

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

### <a name="val-prefixlength"></a>`prefixLength`

```sml
val prefixLength : archive -> IntInf.int
```

`prefixLength arch` returns the byte length of any prepended SFX stub before the first LHA header.

### <a name="val-prefixbytes"></a>`prefixBytes`

```sml
val prefixBytes : archive -> Word8Vector.vector
```

`prefixBytes arch` returns any prepended SFX stub bytes.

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

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= entryCount arch`.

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

### <a name="val-effectiveutctime"></a>`effectiveUtcTime`

```sml
val effectiveUtcTime : entry -> DateTime.instant
```

`effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch).

### <a name="val-validate"></a>`validate`

```sml
val validate : archive -> validation_report
```

`validate arch` performs a non-throwing structural and security audit of `arch`.

### <a name="val-verifyall"></a>`verifyAll`

```sml
val verifyAll : archive -> validation_issue list
```

`verifyAll arch` streams and verifies CRC-16-IBM and sizes for every entry in `arch`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : archive -> unit Pretty.doc
```

`toPretty arch` renders an `lha lv`\-style inspection listing as a `unit Pretty.doc`.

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

`readEntry (arch, e)` decompresses, verifies CRC-16-IBM and size, and returns the payload of `e`.

**Example** `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"`

### <a name="val-readentrytext"></a>`readEntryText`

```sml
val readEntryText : archive * entry -> string
```

`readEntryText (arch, e)` reads `e` and decodes it as UTF-8 text.

### <a name="val-streamentry"></a>`streamEntry`

```sml
val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-16-IBM at completion.

### <a name="val-readrawcompressed"></a>`readRawCompressed`

```sml
val readRawCompressed : archive * entry -> Word8Vector.vector
```

`readRawCompressed (arch, e)` returns the raw compressed payload bytes of `e` without decompressing.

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

`createBytes opts specs` builds a complete LHA archive in memory.

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : write_options -> string -> entry_spec list -> unit
```

`createFile opts path specs` writes a complete LHA archive directly to `path`.

---

<sub>Generated by runedoc from lib/lha/lha\_sig.sml; do not edit.</sub>
