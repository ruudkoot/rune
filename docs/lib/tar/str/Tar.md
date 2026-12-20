# structure Tar

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **Tar**

|  |  |
| --- | --- |
| Signature | [`TAR`](../sig/TAR.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/tar/tar.sml](../../../../lib/tar/tar.sml) |

## Synopsis

```sml
structure Tar :> TAR
```

Safe-by-default random-access TAR archive reader, sparse handler,
validator, inspector, and one-shot creator.

## Members

What each means is on [`TAR`](../sig/TAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`archive`](../sig/TAR.md#type-archive) | *a type of its own* |
| type | [`entry`](../sig/TAR.md#type-entry) | `{atime : DateTime.instant option, ctime : DateTime.instant option, dataOffset : IntInf.int, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int, gname : string, header : {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, format : TarFormat.format, gid : IntInf.int, gname : string, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}, headerOffset : IntInf.int, index : int, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}` |
| type | [`entry_header`](../sig/TAR.md#type-entry_header) | `{atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list}` |
| type | [`entry_spec`](../sig/TAR.md#type-entry_spec) | `{data : Word8Vector.vector, header : entry_header}` |
| datatype | [`error_kind`](../sig/TAR.md#type-error_kind) | `NotATar` &#124; `Truncated` &#124; `CorruptHeader` &#124; `CorruptPax` &#124; `CorruptSparse` &#124; `DuplicateEntry` &#124; `UnsafePath` &#124; `OutputLimitExceeded` &#124; `RatioLimitExceeded` &#124; `EntryLimitExceeded` &#124; `HeaderLimitExceeded` &#124; `DictLimitExceeded` &#124; `ChecksumMismatch` &#124; `SizeMismatch` &#124; `UnsupportedFeature` &#124; `IoError` |
| datatype | [`issue_severity`](../sig/TAR.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`limits`](../sig/TAR.md#type-limits) | `{allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}` |
| type | [`read_options`](../sig/TAR.md#type-read_options) | `{compressionOverride : TarCodec.compression option, limits : limits}` |
| type | [`validation_issue`](../sig/TAR.md#type-validation_issue) | `{entry : string option, kind : error_kind, message : string, severity : issue_severity}` |
| type | [`validation_report`](../sig/TAR.md#type-validation_report) | `{issues : validation_issue list, valid : bool}` |
| type | [`write_options`](../sig/TAR.md#type-write_options) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool}` |
| exception | [`TarError`](../sig/TAR.md#exn-tarerror) | `of {entry : string option, kind : error_kind, message : string, offset : IntInf.int option}` |
| val | [`close`](../sig/TAR.md#val-close) | `archive -> unit` |
| val | [`compression`](../sig/TAR.md#val-compression) | `archive -> TarCodec.compression` |
| val | [`createBytes`](../sig/TAR.md#val-createbytes) | `write_options -> entry_spec list -> Word8Vector.vector` |
| val | [`createFile`](../sig/TAR.md#val-createfile) | `write_options -> string -> entry_spec list -> unit` |
| val | [`defaultLimits`](../sig/TAR.md#val-defaultlimits) | `limits` |
| val | [`defaultReadOptions`](../sig/TAR.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/TAR.md#val-defaultwriteoptions) | `write_options` |
| val | [`entries`](../sig/TAR.md#val-entries) | `archive -> entry list` |
| val | [`entryAt`](../sig/TAR.md#val-entryat) | `archive * int -> entry` |
| val | [`entryCount`](../sig/TAR.md#val-entrycount) | `archive -> int` |
| val | [`eoaOffset`](../sig/TAR.md#val-eoaoffset) | `archive -> IntInf.int` |
| val | [`find`](../sig/TAR.md#val-find) | `archive * string -> entry option` |
| val | [`findAll`](../sig/TAR.md#val-findall) | `archive * string -> entry list` |
| val | [`formatListing`](../sig/TAR.md#val-formatlisting) | `archive -> string` |
| val | [`hasGlobalPax`](../sig/TAR.md#val-hasglobalpax) | `archive -> bool` |
| val | [`lenientLimits`](../sig/TAR.md#val-lenientlimits) | `limits` |
| val | [`makeEntryHeader`](../sig/TAR.md#val-makeentryheader) | `string -> entry_header` |
| val | [`openBytes`](../sig/TAR.md#val-openbytes) | `Word8Vector.vector -> archive` |
| val | [`openBytesWith`](../sig/TAR.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> archive` |
| val | [`openFile`](../sig/TAR.md#val-openfile) | `string -> archive` |
| val | [`openFileWith`](../sig/TAR.md#val-openfilewith) | `read_options -> string -> archive` |
| val | [`openSource`](../sig/TAR.md#val-opensource) | `read_options -> ByteSource.source -> archive` |
| val | [`readEntry`](../sig/TAR.md#val-readentry) | `archive * entry -> Word8Vector.vector` |
| val | [`readEntryText`](../sig/TAR.md#val-readentrytext) | `archive * entry -> string` |
| val | [`reproducibleWriteOptions`](../sig/TAR.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`streamEntry`](../sig/TAR.md#val-streamentry) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamRawPayload`](../sig/TAR.md#val-streamrawpayload) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`strictLimits`](../sig/TAR.md#val-strictlimits) | `limits` |
| val | [`toPretty`](../sig/TAR.md#val-topretty) | `archive -> unit Pretty.doc` |
| val | [`uncompressedSize`](../sig/TAR.md#val-uncompressedsize) | `archive -> IntInf.int` |
| val | [`validate`](../sig/TAR.md#val-validate) | `archive -> validation_report` |
| val | [`verifyAll`](../sig/TAR.md#val-verifyall) | `archive -> validation_issue list` |
| val | [`withArchive`](../sig/TAR.md#val-witharchive) | `string -> (archive -> 'a) -> 'a` |
| val | [`withArchiveWith`](../sig/TAR.md#val-witharchivewith) | `read_options -> string -> (archive -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/tar/tar.sml; do not edit.</sub>
