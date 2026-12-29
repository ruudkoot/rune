# structure SevenZip

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **SevenZip**

|  |  |
| --- | --- |
| Signature | [`SEVEN_ZIP`](../sig/SEVEN_ZIP.md) |
| Status | required |
| Members | 56 |
| Tests | not listed |
| Source | [lib/7z/seven\_zip.sml](../../../../lib/7z/seven_zip.sml) |

## Synopsis

```sml
structure SevenZip :> SEVEN_ZIP
```

Safe-by-default random-access 7z archive reader, multi-volume opener,
general Coder DAG executor, single-pass solid-block extractor, validator,
and one-shot creator (docs/plans/lib/7zip.md, M7).

## Members

What each means is on [`SEVEN_ZIP`](../sig/SEVEN_ZIP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`archive`](../sig/SEVEN_ZIP.md#type-archive) | *a type of its own* |
| type | [`entry`](../sig/SEVEN_ZIP.md#type-entry) | `{atime : DateTime.instant option, crc32 : Word32.word option, ctime : DateTime.instant option, encrypted : bool, folderIndex : int option, index : int, kind : SevenZipFormat.entry_kind, methods : SevenZipFormat.method_id list, mtime : DateTime.instant option, name : string, offsetInFolder : IntInf.int, posixMode : Word32.word option, size : IntInf.int, winAttrs : Word32.word option}` |
| type | [`entry_header`](../sig/SEVEN_ZIP.md#type-entry_header) | `{atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option}` |
| type | [`entry_spec`](../sig/SEVEN_ZIP.md#type-entry_spec) | `{data : Word8Vector.vector, header : entry_header}` |
| datatype | [`error_kind`](../sig/SEVEN_ZIP.md#type-error_kind) | `NotA7z` &#124; `Truncated` &#124; `CorruptHeader` &#124; `CorruptFolder` &#124; `DuplicateEntry` &#124; `UnsafePath` &#124; `OutputLimitExceeded` &#124; `RatioLimitExceeded` &#124; `EntryLimitExceeded` &#124; `HeaderLimitExceeded` &#124; `DictLimitExceeded` &#124; `KdfLimitExceeded` &#124; `ChecksumMismatch` &#124; `SizeMismatch` &#124; `PasswordRequired` &#124; `WrongPassword` &#124; `UnsupportedMethod` &#124; `IoError` |
| type | [`folder_info`](../sig/SEVEN_ZIP.md#type-folder_info) | `{encrypted : bool, folder : {bindPairs : {inIndex : int, outIndex : int} list, coders : {method : SevenZipFormat.method_id, numInStreams : int, numOutStreams : int, properties : Word8Vector.vector} list, packedStreamIndices : int list, unpackCrc : Word32.word option, unpackSizes : IntInf.int list}, index : int, methods : SevenZipFormat.method_id list, numEntries : int, packOffset : IntInf.int, packSizes : IntInf.int list, totalPackSize : IntInf.int, unpackSize : IntInf.int}` |
| datatype | [`issue_severity`](../sig/SEVEN_ZIP.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`limits`](../sig/SEVEN_ZIP.md#type-limits) | `{allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}` |
| type | [`read_options`](../sig/SEVEN_ZIP.md#type-read_options) | `{limits : limits, password : string option}` |
| datatype | [`solid_mode`](../sig/SEVEN_ZIP.md#type-solid_mode) | `NonSolid` &#124; `Solid` &#124; `SolidByExtension` &#124; `SolidLimit` |
| type | [`validation_issue`](../sig/SEVEN_ZIP.md#type-validation_issue) | `{entry : string option, kind : error_kind, message : string, severity : issue_severity}` |
| type | [`validation_report`](../sig/SEVEN_ZIP.md#type-validation_report) | `{issues : validation_issue list, valid : bool}` |
| datatype | [`write_filter`](../sig/SEVEN_ZIP.md#type-write_filter) | `NoFilter` &#124; `FilterSingle` &#124; `FilterBcj2` |
| datatype | [`write_method`](../sig/SEVEN_ZIP.md#type-write_method) | `WriteCopy` &#124; `WriteLzma2` &#124; `WriteLzma` &#124; `WritePpmd` &#124; `WriteBzip2` &#124; `WriteDeflate` &#124; `WriteZstd` |
| type | [`write_options`](../sig/SEVEN_ZIP.md#type-write_options) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : solid_mode, sortEntries : bool}` |
| exception | [`SevenZipError`](../sig/SEVEN_ZIP.md#exn-sevenziperror) | `of {entry : string option, kind : error_kind, message : string, offset : IntInf.int option}` |
| val | [`close`](../sig/SEVEN_ZIP.md#val-close) | `archive -> unit` |
| val | [`createBytes`](../sig/SEVEN_ZIP.md#val-createbytes) | `write_options -> entry_spec list -> Word8Vector.vector` |
| val | [`createFile`](../sig/SEVEN_ZIP.md#val-createfile) | `write_options -> string -> entry_spec list -> unit` |
| val | [`createVolumes`](../sig/SEVEN_ZIP.md#val-createvolumes) | `write_options -> {basePath : string, volumeSize : IntInf.int} -> entry_spec list -> string list` |
| val | [`defaultLimits`](../sig/SEVEN_ZIP.md#val-defaultlimits) | `limits` |
| val | [`defaultReadOptions`](../sig/SEVEN_ZIP.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/SEVEN_ZIP.md#val-defaultwriteoptions) | `write_options` |
| val | [`entries`](../sig/SEVEN_ZIP.md#val-entries) | `archive -> entry list` |
| val | [`entryAt`](../sig/SEVEN_ZIP.md#val-entryat) | `archive * int -> entry` |
| val | [`entryCount`](../sig/SEVEN_ZIP.md#val-entrycount) | `archive -> int` |
| val | [`find`](../sig/SEVEN_ZIP.md#val-find) | `archive * string -> entry option` |
| val | [`findAll`](../sig/SEVEN_ZIP.md#val-findall) | `archive * string -> entry list` |
| val | [`folderAt`](../sig/SEVEN_ZIP.md#val-folderat) | `archive * int -> folder_info` |
| val | [`folderCount`](../sig/SEVEN_ZIP.md#val-foldercount) | `archive -> int` |
| val | [`folders`](../sig/SEVEN_ZIP.md#val-folders) | `archive -> folder_info list` |
| val | [`formatListing`](../sig/SEVEN_ZIP.md#val-formatlisting) | `archive -> string` |
| val | [`headerEncrypted`](../sig/SEVEN_ZIP.md#val-headerencrypted) | `archive -> bool` |
| val | [`lenientLimits`](../sig/SEVEN_ZIP.md#val-lenientlimits) | `limits` |
| val | [`makeEntryHeader`](../sig/SEVEN_ZIP.md#val-makeentryheader) | `string -> entry_header` |
| val | [`openBytes`](../sig/SEVEN_ZIP.md#val-openbytes) | `Word8Vector.vector -> archive` |
| val | [`openBytesWith`](../sig/SEVEN_ZIP.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> archive` |
| val | [`openFile`](../sig/SEVEN_ZIP.md#val-openfile) | `string -> archive` |
| val | [`openFileWith`](../sig/SEVEN_ZIP.md#val-openfilewith) | `read_options -> string -> archive` |
| val | [`openSource`](../sig/SEVEN_ZIP.md#val-opensource) | `read_options -> ByteSource.source -> archive` |
| val | [`openVolumes`](../sig/SEVEN_ZIP.md#val-openvolumes) | `read_options -> string list -> archive` |
| val | [`prefixBytes`](../sig/SEVEN_ZIP.md#val-prefixbytes) | `archive -> Word8Vector.vector` |
| val | [`prefixLength`](../sig/SEVEN_ZIP.md#val-prefixlength) | `archive -> IntInf.int` |
| val | [`readEntry`](../sig/SEVEN_ZIP.md#val-readentry) | `archive * entry -> Word8Vector.vector` |
| val | [`readEntryText`](../sig/SEVEN_ZIP.md#val-readentrytext) | `archive * entry -> string` |
| val | [`readSymlinkTarget`](../sig/SEVEN_ZIP.md#val-readsymlinktarget) | `archive * entry -> string` |
| val | [`reproducibleWriteOptions`](../sig/SEVEN_ZIP.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`streamAll`](../sig/SEVEN_ZIP.md#val-streamall) | `archive * (entry -> bool) * (entry -> Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamEntry`](../sig/SEVEN_ZIP.md#val-streamentry) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamRawFolder`](../sig/SEVEN_ZIP.md#val-streamrawfolder) | `archive * int * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`strictLimits`](../sig/SEVEN_ZIP.md#val-strictlimits) | `limits` |
| val | [`toPretty`](../sig/SEVEN_ZIP.md#val-topretty) | `archive -> unit Pretty.doc` |
| val | [`validate`](../sig/SEVEN_ZIP.md#val-validate) | `archive -> validation_report` |
| val | [`verifyAll`](../sig/SEVEN_ZIP.md#val-verifyall) | `archive -> validation_issue list` |
| val | [`withArchive`](../sig/SEVEN_ZIP.md#val-witharchive) | `string -> (archive -> 'a) -> 'a` |
| val | [`withArchiveWith`](../sig/SEVEN_ZIP.md#val-witharchivewith) | `read_options -> string -> (archive -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/7z/seven\_zip.sml; do not edit.</sub>
