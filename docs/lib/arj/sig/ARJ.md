# signature ARJ

[ARJ archives](../README.md) &rsaquo; Compression &rsaquo; **ARJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 62 of 62 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_sig.sml](../../../../lib/arj/arj_sig.sml) |

## Synopsis

```sml
signature ARJ
structure Arj :> ARJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Arj`](../str/Arj.md) | Safe-by-default random-access ARJ archive reader, validator, inspector, multi-volume and chapter query engine, and one-shot creator (docs/plans/lib/arj.md, M7). | [lib/arj/arj.sml](../../../../lib/arj/arj.sml) |

Safe-by-default random-access ARJ archive reader, validator, inspector,
multi-volume and chapter query engine, and one-shot creator.

## Contents

[Opening, Inspection &amp; Validation](#opening-inspection--validation) &middot;
[Reading &amp; Streaming Entry Payloads](#reading--streaming-entry-payloads) &middot;
[One-Shot Archive Creation](#one-shot-archive-creation)

## Interface

<pre>
signature ARJ =
sig
  type <a href="#type-archive">archive</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notanarj">NotAnArj</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptextendedheader">CorruptExtendedHeader</a>
    | <a href="#con-corruptmultivolume">CorruptMultiVolume</a>
    | <a href="#con-corruptchapter">CorruptChapter</a>
    | <a href="#con-duplicateentry">DuplicateEntry</a>
    | <a href="#con-unsafepath">UnsafePath</a> of ArjFormat.path_issue
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
    | <a href="#con-ratiolimitexceeded">RatioLimitExceeded</a>
    | <a href="#con-entrylimitexceeded">EntryLimitExceeded</a>
    | <a href="#con-headerlimitexceeded">HeaderLimitExceeded</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-sizemismatch">SizeMismatch</a>
    | <a href="#con-unsupportedmethod">UnsupportedMethod</a> of int
    | <a href="#con-unsupportedencryption">UnsupportedEncryption</a> of int
    | <a href="#con-passwordrequired">PasswordRequired</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-securityenvelopeerror">SecurityEnvelopeError</a>
    | <a href="#con-protecterrorkind">ProtectErrorKind</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-arjerror">ArjError</a> of {
    <a href="#fld-arjerror.kind">kind</a> : error_kind,
    <a href="#fld-arjerror.entry">entry</a> : string option,
    <a href="#fld-arjerror.offset">offset</a> : IntInf.int option,
    <a href="#fld-arjerror.message">message</a> : string
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : int,
    <a href="#fld-limits.maxextendedheaders">maxExtendedHeaders</a> : int,
    <a href="#fld-limits.maxextendedheaderbytes">maxExtendedHeaderBytes</a> : int,
    <a href="#fld-limits.maxscanbytes">maxScanBytes</a> : IntInf.int,
    <a href="#fld-limits.allowprefixbytes">allowPrefixBytes</a> : bool,
    <a href="#fld-limits.allowtrailingbytes">allowTrailingBytes</a> : bool,
    <a href="#fld-limits.allowduplicatenames">allowDuplicateNames</a> : bool,
    <a href="#fld-limits.allowencrypted">allowEncrypted</a> : bool,
    <a href="#fld-limits.strictlzssdistances">strictLzssDistances</a> : bool
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-lenientlimits">lenientLimits</a> : limits
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : limits,
    <a href="#fld-read_options.encodingoverride">encodingOverride</a> : Encoding.scheme option,
    <a href="#fld-read_options.texterrormode">textErrorMode</a> : Encoding.error_mode,
    <a href="#fld-read_options.normalizetextmode">normalizeTextMode</a> : bool
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  type <a href="#type-fragment">fragment</a> = {
    <a href="#fld-fragment.volumeindex">volumeIndex</a> : int,
    <a href="#fld-fragment.headeroffset">headerOffset</a> : IntInf.int,
    <a href="#fld-fragment.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-fragment.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-fragment.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-fragment.extfilepos">extFilePos</a> : IntInf.int,
    <a href="#fld-fragment.crc32">crc32</a> : Word32.word,
    <a href="#fld-fragment.continuedfromprev">continuedFromPrev</a> : bool,
    <a href="#fld-fragment.continuedtonext">continuedToNext</a> : bool
  }
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.index">index</a> : int,
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.rawname">rawName</a> : Word8Vector.vector,
    <a href="#fld-entry.altname">altName</a> : string option,
    <a href="#fld-entry.comment">comment</a> : string,
    <a href="#fld-entry.rawcomment">rawComment</a> : Word8Vector.vector,
    <a href="#fld-entry.filetype">fileType</a> : ArjFormat.file_type,
    <a href="#fld-entry.method">method</a> : ArjFormat.method,
    <a href="#fld-entry.encryption">encryption</a> : ArjFormat.encryption,
    <a href="#fld-entry.flags">flags</a> : ArjFormat.local_flags,
    <a href="#fld-entry.hostos">hostOs</a> : ArjFormat.host_os,
    <a href="#fld-entry.archiverver">archiverVer</a> : int,
    <a href="#fld-entry.minvertoextract">minVerToExtract</a> : int,
    <a href="#fld-entry.passwordmodifier">passwordModifier</a> : Word8.word,
    <a href="#fld-entry.rawmtime">rawMtime</a> : Word32.word,
    <a href="#fld-entry.mtimedos">mtimeDos</a> : DateTime.plain option,
    <a href="#fld-entry.mtimeutc">mtimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.atimeutc">atimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.ctimeutc">ctimeUtc</a> : DateTime.instant option,
    <a href="#fld-entry.crc32">crc32</a> : Word32.word,
    <a href="#fld-entry.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-entry.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-entry.filemode">fileMode</a> : Word32.word,
    <a href="#fld-entry.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-entry.firstchapter">firstChapter</a> : int,
    <a href="#fld-entry.lastchapter">lastChapter</a> : int,
    <a href="#fld-entry.extendedheaders">extendedHeaders</a> : ArjFormat.ext_header list,
    <a href="#fld-entry.unixspecial">unixSpecial</a> : ArjFormat.ux_special option,
    <a href="#fld-entry.ownername">ownerName</a> : {user : string, group : string option} option,
    <a href="#fld-entry.ownernumeric">ownerNumeric</a> : {uid : Word32.word, gid : Word32.word} option,
    <a href="#fld-entry.fragments">fragments</a> : fragment list
  }
  type <a href="#type-chapter_info">chapter_info</a> = {
    <a href="#fld-chapter_info.chapter">chapter</a> : int,
    <a href="#fld-chapter_info.label">label</a> : string,
    <a href="#fld-chapter_info.timestamp">timestamp</a> : DateTime.instant option,
    <a href="#fld-chapter_info.entrycount">entryCount</a> : int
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
    <a href="#fld-validation_report.hasprotection">hasProtection</a> : bool,
    <a href="#fld-validation_report.hassecurityenvelope">hasSecurityEnvelope</a> : bool,
    <a href="#fld-validation_report.volumecount">volumeCount</a> : int,
    <a href="#fld-validation_report.chaptercount">chapterCount</a> : int,
    <a href="#fld-validation_report.issues">issues</a> : validation_issue list
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.archivename">archiveName</a> : string,
    <a href="#fld-write_options.comment">comment</a> : string,
    <a href="#fld-write_options.defaultmethod">defaultMethod</a> : ArjFormat.method,
    <a href="#fld-write_options.fallbacktostore">fallbackToStore</a> : bool,
    <a href="#fld-write_options.hostos">hostOs</a> : ArjFormat.host_os,
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.ansicodepage">ansiCodepage</a> : bool,
    <a href="#fld-write_options.emitr9timestamps">emitR9Timestamps</a> : bool,
    <a href="#fld-write_options.prefix">prefix</a> : Word8Vector.vector,
    <a href="#fld-write_options.reproducible">reproducible</a> : bool,
    <a href="#fld-write_options.fixedtime">fixedTime</a> : DateTime.instant option,
    <a href="#fld-write_options.sortentries">sortEntries</a> : bool,
    <a href="#fld-write_options.encryption">encryption</a> : (ArjFormat.encryption * string) option,
    <a href="#fld-write_options.passwordmodifier">passwordModifier</a> : Word8.word option,
    <a href="#fld-write_options.protectionfactor">protectionFactor</a> : int option,
    <a href="#fld-write_options.maxstreambufferbytes">maxStreamBufferBytes</a> : int
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  type <a href="#type-entry_header">entry_header</a> = {
    <a href="#fld-entry_header.name">name</a> : string,
    <a href="#fld-entry_header.filetype">fileType</a> : ArjFormat.file_type,
    <a href="#fld-entry_header.method">method</a> : ArjFormat.method option,
    <a href="#fld-entry_header.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry_header.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry_header.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry_header.dostime">dosTime</a> : DateTime.plain option,
    <a href="#fld-entry_header.filemode">fileMode</a> : Word32.word option,
    <a href="#fld-entry_header.comment">comment</a> : string,
    <a href="#fld-entry_header.extendedheaders">extendedHeaders</a> : ArjFormat.ext_header list,
    <a href="#fld-entry_header.firstchapter">firstChapter</a> : int,
    <a href="#fld-entry_header.lastchapter">lastChapter</a> : int,
    <a href="#fld-entry_header.encryption">encryption</a> : (ArjFormat.encryption * string) option,
    <a href="#fld-entry_header.passwordmodifier">passwordModifier</a> : Word8.word option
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
  val <a href="#val-openvolumes">openVolumes</a> : read_options -&gt; ArchiveIo.source list -&gt; archive
  val <a href="#val-openvolumefiles">openVolumeFiles</a> : read_options -&gt; string list -&gt; archive
  val <a href="#val-discovervolumepaths">discoverVolumePaths</a> : string -&gt; string list
  val <a href="#val-close">close</a> : archive -&gt; unit
  val <a href="#val-witharchive">withArchive</a> : string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-witharchivewith">withArchiveWith</a> : read_options -&gt; string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-mainheader">mainHeader</a> : archive -&gt; ArjFormat.main_header
  val <a href="#val-volumemainheaders">volumeMainHeaders</a> : archive -&gt; ArjFormat.main_header list
  val <a href="#val-archivename">archiveName</a> : archive -&gt; string
  val <a href="#val-comment">comment</a> : archive -&gt; string
  val <a href="#val-prefixlength">prefixLength</a> : archive -&gt; IntInf.int
  val <a href="#val-prefixbytes">prefixBytes</a> : archive -&gt; Word8Vector.vector
  val <a href="#val-protectioninfo">protectionInfo</a> : archive -&gt; ArjProtect.info option
  val <a href="#val-chaptercount">chapterCount</a> : archive -&gt; int
  val <a href="#val-chapters">chapters</a> : archive -&gt; chapter_info list
  val <a href="#val-entrycount">entryCount</a> : archive -&gt; int
  val <a href="#val-entries">entries</a> : archive -&gt; entry list
  val <a href="#val-entriesinchapter">entriesInChapter</a> : archive * int -&gt; entry list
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
  val <a href="#val-createvolumes">createVolumes</a> : write_options -&gt; {<a href="#fld-createvolumes.maxvolumebytes">maxVolumeBytes</a> : IntInf.int, <a href="#fld-createvolumes.specs">specs</a> : entry_spec list} -&gt; Word8Vector.vector list
end
</pre>

### <a name="type-archive"></a>`archive`

```sml
type archive
```

An open random-access single- or multi-volume ARJ archive backed by [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotAnArj
  | Truncated
  | CorruptHeader
  | CorruptExtendedHeader
  | CorruptMultiVolume
  | CorruptChapter
  | DuplicateEntry
  | UnsafePath of ArjFormat.path_issue
  | OutputLimitExceeded
  | RatioLimitExceeded
  | EntryLimitExceeded
  | HeaderLimitExceeded
  | ChecksumMismatch
  | SizeMismatch
  | UnsupportedMethod of int
  | UnsupportedEncryption of int
  | PasswordRequired
  | WrongPassword
  | SecurityEnvelopeError
  | ProtectErrorKind
  | IoError
```

Structured failure categories raised by [`Arj`](../str/Arj.md), [`ArjStream`](../str/ArjStream.md), [`ArjEditor`](../str/ArjEditor.md), and [`ArjFs`](../str/ArjFs.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notanarj"></a>`NotAnArj` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptextendedheader"></a>`CorruptExtendedHeader` |  |  |
| <a name="con-corruptmultivolume"></a>`CorruptMultiVolume` |  |  |
| <a name="con-corruptchapter"></a>`CorruptChapter` |  |  |
| <a name="con-duplicateentry"></a>`DuplicateEntry` |  |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `ArjFormat.path_issue` |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |
| <a name="con-ratiolimitexceeded"></a>`RatioLimitExceeded` |  |  |
| <a name="con-entrylimitexceeded"></a>`EntryLimitExceeded` |  |  |
| <a name="con-headerlimitexceeded"></a>`HeaderLimitExceeded` |  |  |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  |  |
| <a name="con-sizemismatch"></a>`SizeMismatch` |  |  |
| <a name="con-unsupportedmethod"></a>`UnsupportedMethod` | `int` |  |
| <a name="con-unsupportedencryption"></a>`UnsupportedEncryption` | `int` |  |
| <a name="con-passwordrequired"></a>`PasswordRequired` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-securityenvelopeerror"></a>`SecurityEnvelopeError` |  |  |
| <a name="con-protecterrorkind"></a>`ProtectErrorKind` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-arjerror"></a>`ArjError`

```sml
exception ArjError of {
  kind : error_kind,
  entry : string option,
  offset : IntInf.int option,
  message : string
}
```

Raised on malformed archives, security-limit violations, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arjerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-arjerror.entry"></a>`entry` | `string option` |  |
| <a name="fld-arjerror.offset"></a>`offset` | `IntInf.int option` |  |
| <a name="fld-arjerror.message"></a>`message` | `string` |  |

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
  maxExtendedHeaderBytes : int,
  maxScanBytes : IntInf.int,
  allowPrefixBytes : bool,
  allowTrailingBytes : bool,
  allowDuplicateNames : bool,
  allowEncrypted : bool,
  strictLzssDistances : bool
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
| <a name="fld-limits.maxextendedheaderbytes"></a>`maxExtendedHeaderBytes` | `int` |  |
| <a name="fld-limits.maxscanbytes"></a>`maxScanBytes` | `IntInf.int` |  |
| <a name="fld-limits.allowprefixbytes"></a>`allowPrefixBytes` | `bool` |  |
| <a name="fld-limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |
| <a name="fld-limits.allowencrypted"></a>`allowEncrypted` | `bool` |  |
| <a name="fld-limits.strictlzssdistances"></a>`strictLzssDistances` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe general-purpose default limits (allows SFX scan \<= 1 MiB, caps sizes/ratio/headers).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict limits (forbids SFX prefix, trailing bytes, and non-chapter duplicate names).

### <a name="val-lenientlimits"></a>`lenientLimits`

```sml
val lenientLimits : limits
```

Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk and legacy quirks while keeping memory caps).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : limits,
  encodingOverride : Encoding.scheme option,
  textErrorMode : Encoding.error_mode,
  normalizeTextMode : bool
}
```

Options for opening and reading an ARJ archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `limits` |  |
| <a name="fld-read_options.encodingoverride"></a>`encodingOverride` | `Encoding.scheme option` |  |
| <a name="fld-read_options.texterrormode"></a>`textErrorMode` | `Encoding.error_mode` |  |
| <a name="fld-read_options.normalizetextmode"></a>`normalizeTextMode` | `bool` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options: [`defaultLimits`](#val-defaultlimits), auto CP437/Windows-1252 per `ANSICP_FLAG`, [`Encoding.Strict`](../../encoding/sig/ENCODING.md#con-strict), raw bytes by default.

### <a name="type-fragment"></a>`fragment`

```sml
type fragment = {
  volumeIndex : int,
  headerOffset : IntInf.int,
  dataOffset : IntInf.int,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  extFilePos : IntInf.int,
  crc32 : Word32.word,
  continuedFromPrev : bool,
  continuedToNext : bool
}
```

One physical volume fragment of a (possibly split) archive entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fragment.volumeindex"></a>`volumeIndex` | `int` |  |
| <a name="fld-fragment.headeroffset"></a>`headerOffset` | `IntInf.int` |  |
| <a name="fld-fragment.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-fragment.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-fragment.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-fragment.extfilepos"></a>`extFilePos` | `IntInf.int` |  |
| <a name="fld-fragment.crc32"></a>`crc32` | `Word32.word` |  |
| <a name="fld-fragment.continuedfromprev"></a>`continuedFromPrev` | `bool` |  |
| <a name="fld-fragment.continuedtonext"></a>`continuedToNext` | `bool` |  |

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  index : int,
  name : string,
  rawName : Word8Vector.vector,
  altName : string option,
  comment : string,
  rawComment : Word8Vector.vector,
  fileType : ArjFormat.file_type,
  method : ArjFormat.method,
  encryption : ArjFormat.encryption,
  flags : ArjFormat.local_flags,
  hostOs : ArjFormat.host_os,
  archiverVer : int,
  minVerToExtract : int,
  passwordModifier : Word8.word,
  rawMtime : Word32.word,
  mtimeDos : DateTime.plain option,
  mtimeUtc : DateTime.instant option,
  atimeUtc : DateTime.instant option,
  ctimeUtc : DateTime.instant option,
  crc32 : Word32.word,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  fileMode : Word32.word,
  unixMode : Word32.word option,
  firstChapter : int,
  lastChapter : int,
  extendedHeaders : ArjFormat.ext_header list,
  unixSpecial : ArjFormat.ux_special option,
  ownerName : {user : string, group : string option} option,
  ownerNumeric : {uid : Word32.word, gid : Word32.word} option,
  fragments : fragment list
}
```

One logical entry in an ARJ archive (reassembled across volumes when split).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.index"></a>`index` | `int` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |
| <a name="fld-entry.rawname"></a>`rawName` | `Word8Vector.vector` |  |
| <a name="fld-entry.altname"></a>`altName` | `string option` |  |
| <a name="fld-entry.comment"></a>`comment` | `string` |  |
| <a name="fld-entry.rawcomment"></a>`rawComment` | `Word8Vector.vector` |  |
| <a name="fld-entry.filetype"></a>`fileType` | `ArjFormat.file_type` |  |
| <a name="fld-entry.method"></a>`method` | `ArjFormat.method` |  |
| <a name="fld-entry.encryption"></a>`encryption` | `ArjFormat.encryption` |  |
| <a name="fld-entry.flags"></a>`flags` | `ArjFormat.local_flags` |  |
| <a name="fld-entry.hostos"></a>`hostOs` | `ArjFormat.host_os` |  |
| <a name="fld-entry.archiverver"></a>`archiverVer` | `int` |  |
| <a name="fld-entry.minvertoextract"></a>`minVerToExtract` | `int` |  |
| <a name="fld-entry.passwordmodifier"></a>`passwordModifier` | `Word8.word` |  |
| <a name="fld-entry.rawmtime"></a>`rawMtime` | `Word32.word` |  |
| <a name="fld-entry.mtimedos"></a>`mtimeDos` | `DateTime.plain option` |  |
| <a name="fld-entry.mtimeutc"></a>`mtimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.atimeutc"></a>`atimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.ctimeutc"></a>`ctimeUtc` | `DateTime.instant option` |  |
| <a name="fld-entry.crc32"></a>`crc32` | `Word32.word` |  |
| <a name="fld-entry.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-entry.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-entry.filemode"></a>`fileMode` | `Word32.word` |  |
| <a name="fld-entry.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-entry.firstchapter"></a>`firstChapter` | `int` |  |
| <a name="fld-entry.lastchapter"></a>`lastChapter` | `int` |  |
| <a name="fld-entry.extendedheaders"></a>`extendedHeaders` | `ArjFormat.ext_header list` |  |
| <a name="fld-entry.unixspecial"></a>`unixSpecial` | `ArjFormat.ux_special option` |  |
| <a name="fld-entry.ownername"></a>`ownerName` | `{user : string, group : string option} option` |  |
| <a name="fld-entry.ownernumeric"></a>`ownerNumeric` | `{uid : Word32.word, gid : Word32.word} option` |  |
| <a name="fld-entry.fragments"></a>`fragments` | `fragment list` |  |

### <a name="type-chapter_info"></a>`chapter_info`

```sml
type chapter_info = {
  chapter : int,
  label : string,
  timestamp : DateTime.instant option,
  entryCount : int
}
```

Chapter metadata recorded in an ARJ 2.50+ chapter archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chapter_info.chapter"></a>`chapter` | `int` |  |
| <a name="fld-chapter_info.label"></a>`label` | `string` |  |
| <a name="fld-chapter_info.timestamp"></a>`timestamp` | `DateTime.instant option` |  |
| <a name="fld-chapter_info.entrycount"></a>`entryCount` | `int` |  |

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
  hasProtection : bool,
  hasSecurityEnvelope : bool,
  volumeCount : int,
  chapterCount : int,
  issues : validation_issue list
}
```

Summary returned by [`validate`](#val-validate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_report.valid"></a>`valid` | `bool` |  |
| <a name="fld-validation_report.hasprotection"></a>`hasProtection` | `bool` |  |
| <a name="fld-validation_report.hassecurityenvelope"></a>`hasSecurityEnvelope` | `bool` |  |
| <a name="fld-validation_report.volumecount"></a>`volumeCount` | `int` |  |
| <a name="fld-validation_report.chaptercount"></a>`chapterCount` | `int` |  |
| <a name="fld-validation_report.issues"></a>`issues` | `validation_issue list` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  archiveName : string,
  comment : string,
  defaultMethod : ArjFormat.method,
  fallbackToStore : bool,
  hostOs : ArjFormat.host_os,
  encoding : Encoding.scheme,
  ansiCodepage : bool,
  emitR9Timestamps : bool,
  prefix : Word8Vector.vector,
  reproducible : bool,
  fixedTime : DateTime.instant option,
  sortEntries : bool,
  encryption : (ArjFormat.encryption * string) option,
  passwordModifier : Word8.word option,
  protectionFactor : int option,
  maxStreamBufferBytes : int
}
```

Options for creating or writing an ARJ archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.archivename"></a>`archiveName` | `string` |  |
| <a name="fld-write_options.comment"></a>`comment` | `string` |  |
| <a name="fld-write_options.defaultmethod"></a>`defaultMethod` | `ArjFormat.method` |  |
| <a name="fld-write_options.fallbacktostore"></a>`fallbackToStore` | `bool` |  |
| <a name="fld-write_options.hostos"></a>`hostOs` | `ArjFormat.host_os` |  |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.ansicodepage"></a>`ansiCodepage` | `bool` |  |
| <a name="fld-write_options.emitr9timestamps"></a>`emitR9Timestamps` | `bool` |  |
| <a name="fld-write_options.prefix"></a>`prefix` | `Word8Vector.vector` |  |
| <a name="fld-write_options.reproducible"></a>`reproducible` | `bool` |  |
| <a name="fld-write_options.fixedtime"></a>`fixedTime` | `DateTime.instant option` |  |
| <a name="fld-write_options.sortentries"></a>`sortEntries` | `bool` |  |
| <a name="fld-write_options.encryption"></a>`encryption` | `(ArjFormat.encryption * string) option` |  |
| <a name="fld-write_options.passwordmodifier"></a>`passwordModifier` | `Word8.word option` |  |
| <a name="fld-write_options.protectionfactor"></a>`protectionFactor` | `int option` |  |
| <a name="fld-write_options.maxstreambufferbytes"></a>`maxStreamBufferBytes` | `int` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: `CompressedMost` (Method 1), `fallbackToStore = true`, [`Unix`](../../basis/str/Unix.md) host OS, `R9_HDR_SIZE` timestamps.

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible write options: sorted entries, pinned 1980-01-01 DOS epoch, canonical permissions, deterministic modifier.

### <a name="type-entry_header"></a>`entry_header`

```sml
type entry_header = {
  name : string,
  fileType : ArjFormat.file_type,
  method : ArjFormat.method option,
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  dosTime : DateTime.plain option,
  fileMode : Word32.word option,
  comment : string,
  extendedHeaders : ArjFormat.ext_header list,
  firstChapter : int,
  lastChapter : int,
  encryption : (ArjFormat.encryption * string) option,
  passwordModifier : Word8.word option
}
```

Per-entry metadata for creation, streaming, and editing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_header.name"></a>`name` | `string` |  |
| <a name="fld-entry_header.filetype"></a>`fileType` | `ArjFormat.file_type` |  |
| <a name="fld-entry_header.method"></a>`method` | `ArjFormat.method option` |  |
| <a name="fld-entry_header.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.dostime"></a>`dosTime` | `DateTime.plain option` |  |
| <a name="fld-entry_header.filemode"></a>`fileMode` | `Word32.word option` |  |
| <a name="fld-entry_header.comment"></a>`comment` | `string` |  |
| <a name="fld-entry_header.extendedheaders"></a>`extendedHeaders` | `ArjFormat.ext_header list` |  |
| <a name="fld-entry_header.firstchapter"></a>`firstChapter` | `int` |  |
| <a name="fld-entry_header.lastchapter"></a>`lastChapter` | `int` |  |
| <a name="fld-entry_header.encryption"></a>`encryption` | `(ArjFormat.encryption * string) option` |  |
| <a name="fld-entry_header.passwordmodifier"></a>`passwordModifier` | `Word8.word option` |  |

### <a name="val-makeentryheader"></a>`makeEntryHeader`

```sml
val makeEntryHeader : string -> entry_header
```

`makeEntryHeader name` builds a default binary-file [`entry_header`](#type-entry_header) for `name`.

**Example** `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"`

### <a name="type-entry_spec"></a>`entry_spec`

```sml
type entry_spec = {
  header : entry_header,
  data : Word8Vector.vector
}
```

One entry specification for one-shot [`createBytes`](#val-createbytes) / [`createFile`](#val-createfile) / [`createVolumes`](#val-createvolumes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_spec.header"></a>`header` | `entry_header` |  |
| <a name="fld-entry_spec.data"></a>`data` | `Word8Vector.vector` |  |

## Opening, Inspection &amp; Validation

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> archive
```

`openBytes data` opens an in-memory ARJ archive under [`defaultReadOptions`](#val-defaultreadoptions).

**Example** `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0`

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> archive
```

`openBytesWith opts data` opens an in-memory ARJ archive under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> archive
```

`openFile path` opens a single-volume on-disk ARJ archive under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> archive
```

`openFileWith opts path` opens a single-volume on-disk ARJ archive under `opts`.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : read_options -> ArchiveIo.source -> archive
```

`openSource opts src` opens an ARJ archive backed by `src` under `opts`.

### <a name="val-openvolumes"></a>`openVolumes`

```sml
val openVolumes : read_options -> ArchiveIo.source list -> archive
```

`openVolumes opts srcs` opens an ordered multi-volume ARJ archive sequence (`[.arj, .a01, .a02, ...]`).

### <a name="val-openvolumefiles"></a>`openVolumeFiles`

```sml
val openVolumeFiles : read_options -> string list -> archive
```

`openVolumeFiles opts paths` opens an ordered list of on-disk ARJ volume files.

### <a name="val-discovervolumepaths"></a>`discoverVolumePaths`

```sml
val discoverVolumePaths : string -> string list
```

`discoverVolumePaths firstPath` locates `firstPath` and any consecutive sibling volumes (`.a01`, `.a02`, ..., `.a99`, `.b00`, ...).

### <a name="val-close"></a>`close`

```sml
val close : archive -> unit
```

`close arch` closes all underlying [`ArchiveIo.source`](../../archive/sig/ARCHIVE_IO.md#type-source) handles (idempotent).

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

### <a name="val-mainheader"></a>`mainHeader`

```sml
val mainHeader : archive -> ArjFormat.main_header
```

`mainHeader arch` returns the parsed Archive Main Header of volume 0.

### <a name="val-volumemainheaders"></a>`volumeMainHeaders`

```sml
val volumeMainHeaders : archive -> ArjFormat.main_header list
```

`volumeMainHeaders arch` returns the parsed Main Headers of all opened volumes in order.

### <a name="val-archivename"></a>`archiveName`

```sml
val archiveName : archive -> string
```

`archiveName arch` returns the archive filename recorded in the Main Header.

### <a name="val-comment"></a>`comment`

```sml
val comment : archive -> string
```

`comment arch` returns the decoded archive comment from the Main Header.

### <a name="val-prefixlength"></a>`prefixLength`

```sml
val prefixLength : archive -> IntInf.int
```

`prefixLength arch` returns the byte length of any prepended SFX stub before the Main Header.

### <a name="val-prefixbytes"></a>`prefixBytes`

```sml
val prefixBytes : archive -> Word8Vector.vector
```

`prefixBytes arch` returns any prepended SFX stub bytes.

### <a name="val-protectioninfo"></a>`protectionInfo`

```sml
val protectionInfo : archive -> ArjProtect.info option
```

`protectionInfo arch` inspects any embedded ARJ-PROTECT recovery record on volume 0.

### <a name="val-chaptercount"></a>`chapterCount`

```sml
val chapterCount : archive -> int
```

`chapterCount arch` returns the number of chapters recorded in `arch` (`0` for non-chapter archives).

### <a name="val-chapters"></a>`chapters`

```sml
val chapters : archive -> chapter_info list
```

`chapters arch` returns metadata for each chapter present in `arch`.

### <a name="val-entrycount"></a>`entryCount`

```sml
val entryCount : archive -> int
```

`entryCount arch` returns the number of logical entries in `arch` in O(1).

### <a name="val-entries"></a>`entries`

```sml
val entries : archive -> entry list
```

`entries arch` returns all logical entries of `arch` in archive order.

### <a name="val-entriesinchapter"></a>`entriesInChapter`

```sml
val entriesInChapter : archive * int -> entry list
```

`entriesInChapter (arch, chap)` returns all logical entries active in chapter `chap`.

### <a name="val-entryat"></a>`entryAt`

```sml
val entryAt : archive * int -> entry
```

`entryAt (arch, i)` returns the `i`\-th logical entry (0-based).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= entryCount arch`.

### <a name="val-find"></a>`find`

```sml
val find : archive * string -> entry option
```

`find (arch, name)` returns the last logical entry named `name`, or `NONE`.

### <a name="val-findall"></a>`findAll`

```sml
val findAll : archive * string -> entry list
```

`findAll (arch, name)` returns all logical entries named `name` in order.

### <a name="val-effectiveutctime"></a>`effectiveUtcTime`

```sml
val effectiveUtcTime : entry -> DateTime.instant
```

`effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch).

### <a name="val-validate"></a>`validate`

```sml
val validate : archive -> validation_report
```

`validate arch` performs a non-throwing structural, multi-volume, chapter, and security audit of `arch`.

### <a name="val-verifyall"></a>`verifyAll`

```sml
val verifyAll : archive -> validation_issue list
```

`verifyAll arch` streams and verifies CRC-32 and sizes for every unencrypted entry in `arch`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : archive -> unit Pretty.doc
```

`toPretty arch` renders an `arj v`\-style inspection listing as a `unit Pretty.doc`.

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

`readEntry (arch, e)` decompresses, reassembles fragments if multi-volume, verifies CRC-32 and size, and returns the payload of `e`.

**Example** `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"`

### <a name="val-readentrywithpassword"></a>`readEntryWithPassword`

```sml
val readEntryWithPassword : archive * entry * string -> Word8Vector.vector
```

`readEntryWithPassword (arch, e, pw)` decrypts, decompresses, and verifies `e` with password `pw`.

### <a name="val-readentrytext"></a>`readEntryText`

```sml
val readEntryText : archive * entry -> string
```

`readEntryText (arch, e)` reads `e`, applies CRLF-\>LF normalization when `#fileType e = ArjFormat.Text`, and returns UTF-8 text.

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

`readRawCompressed (arch, e)` returns the raw compressed (and possibly encrypted) payload bytes of a single-fragment entry `e`.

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

`createBytes opts specs` builds a complete single-volume ARJ archive in memory.

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : write_options -> string -> entry_spec list -> unit
```

`createFile opts path specs` writes a complete single-volume ARJ archive directly to `path`.

### <a name="val-createvolumes"></a>`createVolumes`

```sml
val createVolumes : write_options -> {maxVolumeBytes : IntInf.int, specs : entry_spec list} -> Word8Vector.vector list
```

`createVolumes opts {maxVolumeBytes, specs}` builds a multi-volume ARJ archive split at `maxVolumeBytes` (`>= 10000`).

Returns the ordered volume byte vectors `[vol0, vol1, ...]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createvolumes.maxvolumebytes"></a>`maxVolumeBytes` | `IntInf.int` |  |
| <a name="fld-createvolumes.specs"></a>`specs` | `entry_spec list` |  |

---

<sub>Generated by runedoc from lib/arj/arj\_sig.sml; do not edit.</sub>
