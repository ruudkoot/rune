# signature SEVEN_ZIP

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_sig.sml](../../../../lib/7z/seven_zip_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP
structure SevenZip :> SEVEN_ZIP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZip`](../str/SevenZip.md) | Safe-by-default random-access 7z archive reader, multi-volume opener, general Coder DAG executor, single-pass solid-block extractor, validator, and one-shot creator (docs/plans/lib/7zip.md, M7). | [lib/7z/seven\_zip.sml](../../../../lib/7z/seven_zip.sml) |

Safe-by-default random-access 7z archive reader, multi-volume opener,
validator, single-pass solid extractor, and creator.

Supports LZMA2, LZMA1, PPMd, BZip2, Deflate, Deflate64, Zstd, Copy,
11 BCJ/Delta/Swap filters plus 4-stream BCJ2, 7zAES encrypted payloads and
headers, POSIX symlinks, SFX stubs, and reproducible builds.

## Contents

[Opening, Inspection &amp; Validation](#opening-inspection--validation) &middot;
[Reading &amp; Single-Pass Solid Streaming](#reading--single-pass-solid-streaming) &middot;
[One-Shot Archive Creation](#one-shot-archive-creation)

## Interface

<pre>
signature SEVEN_ZIP =
sig
  type <a href="#type-archive">archive</a>
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-nota7z">NotA7z</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptfolder">CorruptFolder</a>
    | <a href="#con-duplicateentry">DuplicateEntry</a>
    | <a href="#con-unsafepath">UnsafePath</a> of ArchivePath.path_issue
    | <a href="#con-outputlimitexceeded">OutputLimitExceeded</a>
    | <a href="#con-ratiolimitexceeded">RatioLimitExceeded</a>
    | <a href="#con-entrylimitexceeded">EntryLimitExceeded</a>
    | <a href="#con-headerlimitexceeded">HeaderLimitExceeded</a>
    | <a href="#con-dictlimitexceeded">DictLimitExceeded</a>
    | <a href="#con-kdflimitexceeded">KdfLimitExceeded</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-sizemismatch">SizeMismatch</a>
    | <a href="#con-passwordrequired">PasswordRequired</a>
    | <a href="#con-wrongpassword">WrongPassword</a>
    | <a href="#con-unsupportedmethod">UnsupportedMethod</a> of string
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-sevenziperror">SevenZipError</a> of {
    <a href="#fld-sevenziperror.kind">kind</a> : error_kind,
    <a href="#fld-sevenziperror.entry">entry</a> : string option,
    <a href="#fld-sevenziperror.offset">offset</a> : IntInf.int option,
    <a href="#fld-sevenziperror.message">message</a> : string
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxfolderuncompressed">maxFolderUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : int,
    <a href="#fld-limits.maxheaderchaindepth">maxHeaderChainDepth</a> : int,
    <a href="#fld-limits.maxcodersperfolder">maxCodersPerFolder</a> : int,
    <a href="#fld-limits.maxdictsize">maxDictSize</a> : int,
    <a href="#fld-limits.maxppmdmembytes">maxPpmdMemBytes</a> : int,
    <a href="#fld-limits.maxkdfcyclespower">maxKdfCyclesPower</a> : int,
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
    <a href="#fld-read_options.password">password</a> : string option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  type <a href="#type-folder_info">folder_info</a> = {
    <a href="#fld-folder_info.index">index</a> : int,
    <a href="#fld-folder_info.packoffset">packOffset</a> : IntInf.int,
    <a href="#fld-folder_info.packsizes">packSizes</a> : IntInf.int list,
    <a href="#fld-folder_info.totalpacksize">totalPackSize</a> : IntInf.int,
    <a href="#fld-folder_info.unpacksize">unpackSize</a> : IntInf.int,
    <a href="#fld-folder_info.methods">methods</a> : SevenZipFormat.method_id list,
    <a href="#fld-folder_info.encrypted">encrypted</a> : bool,
    <a href="#fld-folder_info.numentries">numEntries</a> : int,
    <a href="#fld-folder_info.folder">folder</a> : SevenZipFormat.folder
  }
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.index">index</a> : int,
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.kind">kind</a> : SevenZipFormat.entry_kind,
    <a href="#fld-entry.size">size</a> : IntInf.int,
    <a href="#fld-entry.crc32">crc32</a> : Word32.word option,
    <a href="#fld-entry.folderindex">folderIndex</a> : int option,
    <a href="#fld-entry.offsetinfolder">offsetInFolder</a> : IntInf.int,
    <a href="#fld-entry.methods">methods</a> : SevenZipFormat.method_id list,
    <a href="#fld-entry.encrypted">encrypted</a> : bool,
    <a href="#fld-entry.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry.winattrs">winAttrs</a> : Word32.word option,
    <a href="#fld-entry.posixmode">posixMode</a> : Word32.word option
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
  datatype <a href="#type-solid_mode">solid_mode</a> =
      <a href="#con-nonsolid">NonSolid</a>
    | <a href="#con-solid">Solid</a>
    | <a href="#con-solidbyextension">SolidByExtension</a>
    | <a href="#con-solidlimit">SolidLimit</a> of {<a href="#fld-solidlimit.maxfiles">maxFiles</a> : int, <a href="#fld-solidlimit.maxbytes">maxBytes</a> : IntInf.int}
  datatype <a href="#type-write_method">write_method</a> =
      <a href="#con-writecopy">WriteCopy</a>
    | <a href="#con-writelzma2">WriteLzma2</a> of Lzma.props * Deflate.level
    | <a href="#con-writelzma">WriteLzma</a> of Lzma.props * Deflate.level
    | <a href="#con-writeppmd">WritePpmd</a> of Ppmd.params
    | <a href="#con-writebzip2">WriteBzip2</a> of int
    | <a href="#con-writedeflate">WriteDeflate</a> of Deflate.level
    | <a href="#con-writezstd">WriteZstd</a> of Zstd.encode_options
  datatype <a href="#type-write_filter">write_filter</a> =
      <a href="#con-nofilter">NoFilter</a>
    | <a href="#con-filtersingle">FilterSingle</a> of Bcj.filter
    | <a href="#con-filterbcj2">FilterBcj2</a>
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.method">method</a> : write_method,
    <a href="#fld-write_options.filter">filter</a> : write_filter,
    <a href="#fld-write_options.solid">solid</a> : solid_mode,
    <a href="#fld-write_options.compressheaders">compressHeaders</a> : bool,
    <a href="#fld-write_options.password">password</a> : string option,
    <a href="#fld-write_options.encryptheaders">encryptHeaders</a> : bool,
    <a href="#fld-write_options.kdfcyclespower">kdfCyclesPower</a> : int,
    <a href="#fld-write_options.prefix">prefix</a> : Word8Vector.vector,
    <a href="#fld-write_options.reproducible">reproducible</a> : bool,
    <a href="#fld-write_options.fixedtime">fixedTime</a> : DateTime.instant option,
    <a href="#fld-write_options.sortentries">sortEntries</a> : bool,
    <a href="#fld-write_options.deterministiccryptoseed">deterministicCryptoSeed</a> : Word64.word option
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  type <a href="#type-entry_header">entry_header</a> = {
    <a href="#fld-entry_header.name">name</a> : string,
    <a href="#fld-entry_header.kind">kind</a> : SevenZipFormat.entry_kind,
    <a href="#fld-entry_header.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-entry_header.atime">atime</a> : DateTime.instant option,
    <a href="#fld-entry_header.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-entry_header.winattrs">winAttrs</a> : Word32.word option,
    <a href="#fld-entry_header.posixmode">posixMode</a> : Word32.word option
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
  val <a href="#val-openvolumes">openVolumes</a> : read_options -&gt; string list -&gt; archive
  val <a href="#val-opensource">openSource</a> : read_options -&gt; ByteSource.source -&gt; archive
  val <a href="#val-close">close</a> : archive -&gt; unit
  val <a href="#val-witharchive">withArchive</a> : string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-witharchivewith">withArchiveWith</a> : read_options -&gt; string -&gt; (archive -&gt; 'a) -&gt; 'a
  val <a href="#val-headerencrypted">headerEncrypted</a> : archive -&gt; bool
  val <a href="#val-prefixlength">prefixLength</a> : archive -&gt; IntInf.int
  val <a href="#val-prefixbytes">prefixBytes</a> : archive -&gt; Word8Vector.vector
  val <a href="#val-foldercount">folderCount</a> : archive -&gt; int
  val <a href="#val-folders">folders</a> : archive -&gt; folder_info list
  val <a href="#val-folderat">folderAt</a> : archive * int -&gt; folder_info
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
  val <a href="#val-readsymlinktarget">readSymlinkTarget</a> : archive * entry -&gt; string
  val <a href="#val-streamentry">streamEntry</a> : archive * entry * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-streamall">streamAll</a> : archive * (entry -&gt; bool) * (entry -&gt; Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-streamrawfolder">streamRawFolder</a> : archive * int * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-createbytes">createBytes</a> : write_options -&gt; entry_spec list -&gt; Word8Vector.vector
  val <a href="#val-createfile">createFile</a> : write_options -&gt; string -&gt; entry_spec list -&gt; unit
  val <a href="#val-createvolumes">createVolumes</a> : write_options -&gt; {<a href="#fld-createvolumes.basepath">basePath</a> : string, <a href="#fld-createvolumes.volumesize">volumeSize</a> : IntInf.int} -&gt; entry_spec list -&gt; string list
end
</pre>

### <a name="type-archive"></a>`archive`

```sml
type archive
```

An open random-access 7z archive backed by [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotA7z
  | Truncated
  | CorruptHeader
  | CorruptFolder
  | DuplicateEntry
  | UnsafePath of ArchivePath.path_issue
  | OutputLimitExceeded
  | RatioLimitExceeded
  | EntryLimitExceeded
  | HeaderLimitExceeded
  | DictLimitExceeded
  | KdfLimitExceeded
  | ChecksumMismatch
  | SizeMismatch
  | PasswordRequired
  | WrongPassword
  | UnsupportedMethod of string
  | IoError
```

Structured failure categories raised by [`SevenZip`](../str/SevenZip.md), [`SevenZipStream`](../str/SevenZipStream.md), [`SevenZipEditor`](../str/SevenZipEditor.md), and [`SevenZipFs`](../str/SevenZipFs.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nota7z"></a>`NotA7z` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptfolder"></a>`CorruptFolder` |  |  |
| <a name="con-duplicateentry"></a>`DuplicateEntry` |  |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `ArchivePath.path_issue` |  |
| <a name="con-outputlimitexceeded"></a>`OutputLimitExceeded` |  |  |
| <a name="con-ratiolimitexceeded"></a>`RatioLimitExceeded` |  |  |
| <a name="con-entrylimitexceeded"></a>`EntryLimitExceeded` |  |  |
| <a name="con-headerlimitexceeded"></a>`HeaderLimitExceeded` |  |  |
| <a name="con-dictlimitexceeded"></a>`DictLimitExceeded` |  |  |
| <a name="con-kdflimitexceeded"></a>`KdfLimitExceeded` |  |  |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  |  |
| <a name="con-sizemismatch"></a>`SizeMismatch` |  |  |
| <a name="con-passwordrequired"></a>`PasswordRequired` |  |  |
| <a name="con-wrongpassword"></a>`WrongPassword` |  |  |
| <a name="con-unsupportedmethod"></a>`UnsupportedMethod` | `string` |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-sevenziperror"></a>`SevenZipError`

```sml
exception SevenZipError of {
  kind : error_kind,
  entry : string option,
  offset : IntInf.int option,
  message : string
}
```

Raised on malformed archives, security-limit violations, bad passwords, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sevenziperror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-sevenziperror.entry"></a>`entry` | `string option` |  |
| <a name="fld-sevenziperror.offset"></a>`offset` | `IntInf.int option` |  |
| <a name="fld-sevenziperror.message"></a>`message` | `string` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxEntries : int option,
  maxEntryUncompressed : IntInf.int option,
  maxFolderUncompressed : IntInf.int option,
  maxTotalUncompressed : IntInf.int option,
  maxCompressionRatio : int option,
  ratioMinBytes : IntInf.int,
  maxHeaderBytes : int,
  maxHeaderChainDepth : int,
  maxCodersPerFolder : int,
  maxDictSize : int,
  maxPpmdMemBytes : int,
  maxKdfCyclesPower : int,
  maxScanBytes : IntInf.int,
  allowPrefixBytes : bool,
  allowTrailingBytes : bool,
  allowDuplicateNames : bool
}
```

Resource and security limits enforced during open, decode, stream, and extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-limits.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxfolderuncompressed"></a>`maxFolderUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-limits.maxcompressionratio"></a>`maxCompressionRatio` | `int option` |  |
| <a name="fld-limits.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxheaderbytes"></a>`maxHeaderBytes` | `int` |  |
| <a name="fld-limits.maxheaderchaindepth"></a>`maxHeaderChainDepth` | `int` |  |
| <a name="fld-limits.maxcodersperfolder"></a>`maxCodersPerFolder` | `int` |  |
| <a name="fld-limits.maxdictsize"></a>`maxDictSize` | `int` |  |
| <a name="fld-limits.maxppmdmembytes"></a>`maxPpmdMemBytes` | `int` |  |
| <a name="fld-limits.maxkdfcyclespower"></a>`maxKdfCyclesPower` | `int` |  |
| <a name="fld-limits.maxscanbytes"></a>`maxScanBytes` | `IntInf.int` |  |
| <a name="fld-limits.allowprefixbytes"></a>`allowPrefixBytes` | `bool` |  |
| <a name="fld-limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe general-purpose default limits (allows SFX scan \<= 4 MiB, caps dict/PPMd/KDF/header/folder/ratio).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict limits (forbids SFX prefix, trailing bytes, and duplicate names).

### <a name="val-lenientlimits"></a>`lenientLimits`

```sml
val lenientLimits : limits
```

Lenient recovery limits (larger SFX scan and caps while preserving OOM &amp; KDF guards).

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : limits,
  password : string option
}
```

Options for opening and reading a 7z archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `limits` |  |
| <a name="fld-read_options.password"></a>`password` | `string option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options: [`defaultLimits`](#val-defaultlimits), `password = NONE`.

### <a name="type-folder_info"></a>`folder_info`

```sml
type folder_info = {
  index : int,
  packOffset : IntInf.int,
  packSizes : IntInf.int list,
  totalPackSize : IntInf.int,
  unpackSize : IntInf.int,
  methods : SevenZipFormat.method_id list,
  encrypted : bool,
  numEntries : int,
  folder : SevenZipFormat.folder
}
```

Metadata for one solid or non-solid Folder inside an open 7z archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-folder_info.index"></a>`index` | `int` |  |
| <a name="fld-folder_info.packoffset"></a>`packOffset` | `IntInf.int` |  |
| <a name="fld-folder_info.packsizes"></a>`packSizes` | `IntInf.int list` |  |
| <a name="fld-folder_info.totalpacksize"></a>`totalPackSize` | `IntInf.int` |  |
| <a name="fld-folder_info.unpacksize"></a>`unpackSize` | `IntInf.int` |  |
| <a name="fld-folder_info.methods"></a>`methods` | `SevenZipFormat.method_id list` |  |
| <a name="fld-folder_info.encrypted"></a>`encrypted` | `bool` |  |
| <a name="fld-folder_info.numentries"></a>`numEntries` | `int` |  |
| <a name="fld-folder_info.folder"></a>`folder` | `SevenZipFormat.folder` |  |

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  index : int,
  name : string,
  kind : SevenZipFormat.entry_kind,
  size : IntInf.int,
  crc32 : Word32.word option,
  folderIndex : int option,
  offsetInFolder : IntInf.int,
  methods : SevenZipFormat.method_id list,
  encrypted : bool,
  ctime : DateTime.instant option,
  atime : DateTime.instant option,
  mtime : DateTime.instant option,
  winAttrs : Word32.word option,
  posixMode : Word32.word option
}
```

Metadata for one member entry indexed in a 7z archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.index"></a>`index` | `int` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |
| <a name="fld-entry.kind"></a>`kind` | `SevenZipFormat.entry_kind` |  |
| <a name="fld-entry.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-entry.crc32"></a>`crc32` | `Word32.word option` |  |
| <a name="fld-entry.folderindex"></a>`folderIndex` | `int option` |  |
| <a name="fld-entry.offsetinfolder"></a>`offsetInFolder` | `IntInf.int` |  |
| <a name="fld-entry.methods"></a>`methods` | `SevenZipFormat.method_id list` |  |
| <a name="fld-entry.encrypted"></a>`encrypted` | `bool` |  |
| <a name="fld-entry.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry.winattrs"></a>`winAttrs` | `Word32.word option` |  |
| <a name="fld-entry.posixmode"></a>`posixMode` | `Word32.word option` |  |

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

### <a name="type-solid_mode"></a>`solid_mode`

```sml
datatype solid_mode =
    NonSolid
  | Solid
  | SolidByExtension
  | SolidLimit of {maxFiles : int, maxBytes : IntInf.int}
```

Solid block grouping strategy when creating or updating a 7z archive.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonsolid"></a>`NonSolid` |  |  |
| <a name="con-solid"></a>`Solid` |  |  |
| <a name="con-solidbyextension"></a>`SolidByExtension` |  |  |
| <a name="con-solidlimit"></a>`SolidLimit` | `{maxFiles : int, maxBytes : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-solidlimit.maxfiles"></a>`maxFiles` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-solidlimit.maxbytes"></a>`maxBytes` | `IntInf.int` |  |

### <a name="type-write_method"></a>`write_method`

```sml
datatype write_method =
    WriteCopy
  | WriteLzma2 of Lzma.props * Deflate.level
  | WriteLzma of Lzma.props * Deflate.level
  | WritePpmd of Ppmd.params
  | WriteBzip2 of int
  | WriteDeflate of Deflate.level
  | WriteZstd of Zstd.encode_options
```

High-level compression method configuration for archive creation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-writecopy"></a>`WriteCopy` |  |  |
| <a name="con-writelzma2"></a>`WriteLzma2` | `Lzma.props * Deflate.level` |  |
| <a name="con-writelzma"></a>`WriteLzma` | `Lzma.props * Deflate.level` |  |
| <a name="con-writeppmd"></a>`WritePpmd` | `Ppmd.params` |  |
| <a name="con-writebzip2"></a>`WriteBzip2` | `int` |  |
| <a name="con-writedeflate"></a>`WriteDeflate` | `Deflate.level` |  |
| <a name="con-writezstd"></a>`WriteZstd` | `Zstd.encode_options` |  |

### <a name="type-write_filter"></a>`write_filter`

```sml
datatype write_filter =
    NoFilter
  | FilterSingle of Bcj.filter
  | FilterBcj2
```

Optional pre-compression filter pipeline prepended before the compressor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nofilter"></a>`NoFilter` |  |  |
| <a name="con-filtersingle"></a>`FilterSingle` | `Bcj.filter` |  |
| <a name="con-filterbcj2"></a>`FilterBcj2` |  |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  method : write_method,
  filter : write_filter,
  solid : solid_mode,
  compressHeaders : bool,
  password : string option,
  encryptHeaders : bool,
  kdfCyclesPower : int,
  prefix : Word8Vector.vector,
  reproducible : bool,
  fixedTime : DateTime.instant option,
  sortEntries : bool,
  deterministicCryptoSeed : Word64.word option
}
```

Options for creating or writing a 7z archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.method"></a>`method` | `write_method` |  |
| <a name="fld-write_options.filter"></a>`filter` | `write_filter` |  |
| <a name="fld-write_options.solid"></a>`solid` | `solid_mode` |  |
| <a name="fld-write_options.compressheaders"></a>`compressHeaders` | `bool` |  |
| <a name="fld-write_options.password"></a>`password` | `string option` |  |
| <a name="fld-write_options.encryptheaders"></a>`encryptHeaders` | `bool` |  |
| <a name="fld-write_options.kdfcyclespower"></a>`kdfCyclesPower` | `int` |  |
| <a name="fld-write_options.prefix"></a>`prefix` | `Word8Vector.vector` |  |
| <a name="fld-write_options.reproducible"></a>`reproducible` | `bool` |  |
| <a name="fld-write_options.fixedtime"></a>`fixedTime` | `DateTime.instant option` |  |
| <a name="fld-write_options.sortentries"></a>`sortEntries` | `bool` |  |
| <a name="fld-write_options.deterministiccryptoseed"></a>`deterministicCryptoSeed` | `Word64.word option` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: [`WriteLzma2`](#con-writelzma2) (1 MiB dict), [`NoFilter`](#con-nofilter), `SolidLimit {256, 16 MiB}`, `compressHeaders = true`.

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible write options: sorted entries, [`LZMA2`](../../compress/sig/LZMA2.md), [`Solid`](#con-solid), pinned 1980-01-01 epoch, canonical POSIX perms.

### <a name="type-entry_header"></a>`entry_header`

```sml
type entry_header = {
  name : string,
  kind : SevenZipFormat.entry_kind,
  ctime : DateTime.instant option,
  atime : DateTime.instant option,
  mtime : DateTime.instant option,
  winAttrs : Word32.word option,
  posixMode : Word32.word option
}
```

Per-entry metadata for creation, streaming, and editing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_header.name"></a>`name` | `string` |  |
| <a name="fld-entry_header.kind"></a>`kind` | `SevenZipFormat.entry_kind` |  |
| <a name="fld-entry_header.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-entry_header.winattrs"></a>`winAttrs` | `Word32.word option` |  |
| <a name="fld-entry_header.posixmode"></a>`posixMode` | `Word32.word option` |  |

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

`openBytes data` opens an in-memory 7z archive under [`defaultReadOptions`](#val-defaultreadoptions).

**Example** `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0`

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> archive
```

`openBytesWith opts data` opens an in-memory 7z archive under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> archive
```

`openFile path` opens an on-disk 7z archive (or auto-discovers .7z.001 .. .7z.NNN volumes) under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> archive
```

`openFileWith opts path` opens an on-disk 7z archive under `opts`.

### <a name="val-openvolumes"></a>`openVolumes`

```sml
val openVolumes : read_options -> string list -> archive
```

`openVolumes opts paths` opens an explicit ordered list of multi-volume .7z.001 .. .7z.NNN paths.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : read_options -> ByteSource.source -> archive
```

`openSource opts src` opens a 7z archive backed by `src` under `opts`.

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

### <a name="val-headerencrypted"></a>`headerEncrypted`

```sml
val headerEncrypted : archive -> bool
```

`headerEncrypted arch` is `true` iff the archive's `NextHeader` was encrypted via `7zAES`.

### <a name="val-prefixlength"></a>`prefixLength`

```sml
val prefixLength : archive -> IntInf.int
```

`prefixLength arch` returns the byte length of any prepended SFX stub before `37 7A BC AF 27 1C`.

### <a name="val-prefixbytes"></a>`prefixBytes`

```sml
val prefixBytes : archive -> Word8Vector.vector
```

`prefixBytes arch` returns any prepended SFX stub bytes.

### <a name="val-foldercount"></a>`folderCount`

```sml
val folderCount : archive -> int
```

`folderCount arch` returns the number of solid/non-solid folders in `arch`.

### <a name="val-folders"></a>`folders`

```sml
val folders : archive -> folder_info list
```

`folders arch` returns metadata for all folders in `arch`.

### <a name="val-folderat"></a>`folderAt`

```sml
val folderAt : archive * int -> folder_info
```

`folderAt (arch, i)` returns metadata for the `i`\-th folder (0-based) in O(1).

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= folderCount arch`.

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

`verifyAll arch` decodes each folder once in a single pass and verifies all folder and per-file CRC-32 checksums.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : archive -> unit Pretty.doc
```

`toPretty arch` renders a `7z l`\-style inspection listing as a `unit Pretty.doc`.

### <a name="val-formatlisting"></a>`formatListing`

```sml
val formatListing : archive -> string
```

`formatListing arch` renders `toPretty arch` to an 80-column string.

## Reading &amp; Single-Pass Solid Streaming

### <a name="val-readentry"></a>`readEntry`

```sml
val readEntry : archive * entry -> Word8Vector.vector
```

`readEntry (arch, e)` decompresses, verifies CRC-32 and size, and returns the payload bytes of `e`.

**Example** `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi 7z"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi 7z"`

### <a name="val-readentrytext"></a>`readEntryText`

```sml
val readEntryText : archive * entry -> string
```

`readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text.

### <a name="val-readsymlinktarget"></a>`readSymlinkTarget`

```sml
val readSymlinkTarget : archive * entry -> string
```

`readSymlinkTarget (arch, e)` reads the UTF-8 link target of a POSIX `Symlink` entry.

### <a name="val-streamentry"></a>`streamEntry`

```sml
val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32.

### <a name="val-streamall"></a>`streamAll`

```sml
val streamAll : archive * (entry -> bool) * (entry -> Word8VectorSlice.slice -> unit) -> unit
```

`streamAll (arch, pred, onEntry)` decodes each needed solid folder ONCE and streams every entry matching `pred`.

### <a name="val-streamrawfolder"></a>`streamRawFolder`

```sml
val streamRawFolder : archive * int * (Word8VectorSlice.slice -> unit) -> unit
```

`streamRawFolder (arch, folderIdx, emit)` streams the raw concatenated packed stream bytes of folder `folderIdx` without decompressing.

## One-Shot Archive Creation

### <a name="val-createbytes"></a>`createBytes`

```sml
val createBytes : write_options -> entry_spec list -> Word8Vector.vector
```

`createBytes opts specs` builds a complete 7z archive in memory.

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : write_options -> string -> entry_spec list -> unit
```

`createFile opts path specs` writes a complete 7z archive to `path`.

### <a name="val-createvolumes"></a>`createVolumes`

```sml
val createVolumes : write_options -> {basePath : string, volumeSize : IntInf.int} -> entry_spec list -> string list
```

`createVolumes opts {basePath, volumeSize} specs` splits a 7z archive across numbered volumes (001, 002, ...), returning created volume paths.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createvolumes.basepath"></a>`basePath` | `string` |  |
| <a name="fld-createvolumes.volumesize"></a>`volumeSize` | `IntInf.int` |  |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_sig.sml; do not edit.</sub>
