# structure Lha

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **Lha**

|  |  |
| --- | --- |
| Signature | [`LHA`](../sig/LHA.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/lha/lha.sml](../../../../lib/lha/lha.sml) |

## Synopsis

```sml
structure Lha :> LHA
```

Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader,
validator, inspector, and one-shot creator (docs/plans/lib/lha.md, M5).

## Members

What each means is on [`LHA`](../sig/LHA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`archive`](../sig/LHA.md#type-archive) | *a type of its own* |
| type | [`entry`](../sig/LHA.md#type-entry) | `{atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dataOffset : IntInf.int, gid : int option, groupName : string option, header : {atimeUtc : DateTime.instant option, codepage : int option, comment : string, commonCrc16 : Word32.word option, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dosAttrs : Word8.word, extendedHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, hostOs : LhaFormat.host_os, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, rawDirectory : Word8Vector.vector, rawFilename : Word8Vector.vector, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}, headerOffset : IntInf.int, hostOs : LhaFormat.host_os, index : int, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}` |
| type | [`entry_header`](../sig/LHA.md#type-entry_header) | `{atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option}` |
| type | [`entry_spec`](../sig/LHA.md#type-entry_spec) | `{data : Word8Vector.vector, header : entry_header}` |
| datatype | [`error_kind`](../sig/LHA.md#type-error_kind) | `NotAnLha` &#124; `Truncated` &#124; `CorruptHeader` &#124; `CorruptExtendedHeader` &#124; `DuplicateEntry` &#124; `UnsafePath` &#124; `OutputLimitExceeded` &#124; `RatioLimitExceeded` &#124; `EntryLimitExceeded` &#124; `HeaderLimitExceeded` &#124; `ChecksumMismatch` &#124; `SizeMismatch` &#124; `UnsupportedMethod` &#124; `IoError` |
| datatype | [`issue_severity`](../sig/LHA.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`limits`](../sig/LHA.md#type-limits) | `{allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}` |
| type | [`read_options`](../sig/LHA.md#type-read_options) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : limits, normalizeDosCase : bool, textErrorMode : Encoding.error_mode}` |
| type | [`validation_issue`](../sig/LHA.md#type-validation_issue) | `{entry : string option, kind : error_kind, message : string, severity : issue_severity}` |
| type | [`validation_report`](../sig/LHA.md#type-validation_report) | `{issues : validation_issue list, valid : bool}` |
| type | [`write_options`](../sig/LHA.md#type-write_options) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool}` |
| exception | [`LhaError`](../sig/LHA.md#exn-lhaerror) | `of {entry : string option, kind : error_kind, message : string, offset : IntInf.int option}` |
| val | [`close`](../sig/LHA.md#val-close) | `archive -> unit` |
| val | [`createBytes`](../sig/LHA.md#val-createbytes) | `write_options -> entry_spec list -> Word8Vector.vector` |
| val | [`createFile`](../sig/LHA.md#val-createfile) | `write_options -> string -> entry_spec list -> unit` |
| val | [`defaultLimits`](../sig/LHA.md#val-defaultlimits) | `limits` |
| val | [`defaultReadOptions`](../sig/LHA.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/LHA.md#val-defaultwriteoptions) | `write_options` |
| val | [`effectiveUtcTime`](../sig/LHA.md#val-effectiveutctime) | `entry -> DateTime.instant` |
| val | [`entries`](../sig/LHA.md#val-entries) | `archive -> entry list` |
| val | [`entryAt`](../sig/LHA.md#val-entryat) | `archive * int -> entry` |
| val | [`entryCount`](../sig/LHA.md#val-entrycount) | `archive -> int` |
| val | [`find`](../sig/LHA.md#val-find) | `archive * string -> entry option` |
| val | [`findAll`](../sig/LHA.md#val-findall) | `archive * string -> entry list` |
| val | [`formatListing`](../sig/LHA.md#val-formatlisting) | `archive -> string` |
| val | [`lenientLimits`](../sig/LHA.md#val-lenientlimits) | `limits` |
| val | [`makeEntryHeader`](../sig/LHA.md#val-makeentryheader) | `string -> entry_header` |
| val | [`openBytes`](../sig/LHA.md#val-openbytes) | `Word8Vector.vector -> archive` |
| val | [`openBytesWith`](../sig/LHA.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> archive` |
| val | [`openFile`](../sig/LHA.md#val-openfile) | `string -> archive` |
| val | [`openFileWith`](../sig/LHA.md#val-openfilewith) | `read_options -> string -> archive` |
| val | [`openSource`](../sig/LHA.md#val-opensource) | `read_options -> ByteSource.source -> archive` |
| val | [`prefixBytes`](../sig/LHA.md#val-prefixbytes) | `archive -> Word8Vector.vector` |
| val | [`prefixLength`](../sig/LHA.md#val-prefixlength) | `archive -> IntInf.int` |
| val | [`readEntry`](../sig/LHA.md#val-readentry) | `archive * entry -> Word8Vector.vector` |
| val | [`readEntryText`](../sig/LHA.md#val-readentrytext) | `archive * entry -> string` |
| val | [`readRawCompressed`](../sig/LHA.md#val-readrawcompressed) | `archive * entry -> Word8Vector.vector` |
| val | [`reproducibleWriteOptions`](../sig/LHA.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`streamEntry`](../sig/LHA.md#val-streamentry) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamRawCompressed`](../sig/LHA.md#val-streamrawcompressed) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`strictLimits`](../sig/LHA.md#val-strictlimits) | `limits` |
| val | [`toPretty`](../sig/LHA.md#val-topretty) | `archive -> unit Pretty.doc` |
| val | [`validate`](../sig/LHA.md#val-validate) | `archive -> validation_report` |
| val | [`verifyAll`](../sig/LHA.md#val-verifyall) | `archive -> validation_issue list` |
| val | [`withArchive`](../sig/LHA.md#val-witharchive) | `string -> (archive -> 'a) -> 'a` |
| val | [`withArchiveWith`](../sig/LHA.md#val-witharchivewith) | `read_options -> string -> (archive -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/lha/lha.sml; do not edit.</sub>
