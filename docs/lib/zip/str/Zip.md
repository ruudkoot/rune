# structure Zip

[ZIP archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **Zip**

|  |  |
| --- | --- |
| Signature | [`ZIP`](../sig/ZIP.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/zip/zip.sml](../../../../lib/zip/zip.sml) |

## Synopsis

```sml
structure Zip :> ZIP
```

Safe-by-default random-access ZIP archive reader, validator, inspector,
and one-shot creator (PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1,
Store / Deflate / Deflate64 / BZip2 / LZMA / Zstd).

## Members

What each means is on [`ZIP`](../sig/ZIP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`archive`](../sig/ZIP.md#type-archive) | *a type of its own* |
| type | [`codec`](../sig/ZIP.md#type-codec) | `{name : string, newDecoder : IntInf.int option -> stream_decoder, newEncoder : (Deflate.level -> stream_encoder) option}` |
| type | [`entry`](../sig/ZIP.md#type-entry) | `{comment : string, compressedSize : IntInf.int, crc32 : Word32.word, dosTime : DateTime.plain, encryption : ZipFormat.encryption, externalAttrs : Word32.word, extra : ZipFormat.extra_field list, flags : {centralDirEncrypted : bool, dataDescriptor : bool, encrypted : bool, lzmaEosMarker : bool, raw : Word32.word, strongEncryption : bool, utf8 : bool}, gid : IntInf.int option, hostOs : ZipFormat.host_os, index : int, internalAttrs : int, isZip64 : bool, kind : ZipFormat.entry_kind, localHeaderOffset : IntInf.int, method : ZipFormat.method, name : string, rawComment : Word8Vector.vector, rawExtra : Word8Vector.vector, rawName : Word8Vector.vector, uid : IntInf.int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, utcTime : DateTime.instant option, versionMadeBy : int, versionNeeded : int}` |
| type | [`entry_header`](../sig/ZIP.md#type-entry_header) | `{comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option}` |
| type | [`entry_spec`](../sig/ZIP.md#type-entry_spec) | `{data : Word8Vector.vector, header : entry_header}` |
| datatype | [`error_kind`](../sig/ZIP.md#type-error_kind) | `NotAZip` &#124; `Truncated` &#124; `CorruptHeader` &#124; `CorruptCentralDirectory` &#124; `CorruptExtraField` &#124; `LocalCentralMismatch` &#124; `OverlappingEntries` &#124; `DuplicateEntry` &#124; `UnsafePath` &#124; `OutputLimitExceeded` &#124; `RatioLimitExceeded` &#124; `EntryLimitExceeded` &#124; `CodecLimitExceeded` &#124; `ChecksumMismatch` &#124; `SizeMismatch` &#124; `UnsupportedMethod` &#124; `UnsupportedEncryption` &#124; `MultiDiskUnsupported` &#124; `PasswordRequired` &#124; `WrongPassword` &#124; `AuthenticationFailed` &#124; `Iso21320Violation` &#124; `IoError` |
| datatype | [`issue_severity`](../sig/ZIP.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`limits`](../sig/ZIP.md#type-limits) | `{allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}` |
| type | [`read_options`](../sig/ZIP.md#type-read_options) | `{codecs : (int * codec) list, legacyEncoding : Encoding.scheme, limits : limits, utf8Mode : Encoding.error_mode}` |
| type | [`stream_decoder`](../sig/ZIP.md#type-stream_decoder) | `{feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}` |
| type | [`stream_encoder`](../sig/ZIP.md#type-stream_encoder) | `{feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}` |
| type | [`validation_issue`](../sig/ZIP.md#type-validation_issue) | `{entry : string option, kind : error_kind, message : string, severity : issue_severity}` |
| type | [`validation_report`](../sig/ZIP.md#type-validation_report) | `{iso21320Valid : bool, issues : validation_issue list, valid : bool}` |
| type | [`write_options`](../sig/ZIP.md#type-write_options) | `{bzip2BlockSize : int, codecs : (int * codec) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}` |
| exception | [`ZipError`](../sig/ZIP.md#exn-ziperror) | `of {entry : string option, kind : error_kind, message : string, offset : IntInf.int option}` |
| val | [`close`](../sig/ZIP.md#val-close) | `archive -> unit` |
| val | [`comment`](../sig/ZIP.md#val-comment) | `archive -> string` |
| val | [`createBytes`](../sig/ZIP.md#val-createbytes) | `write_options -> entry_spec list -> Word8Vector.vector` |
| val | [`createFile`](../sig/ZIP.md#val-createfile) | `write_options -> string -> entry_spec list -> unit` |
| val | [`defaultLimits`](../sig/ZIP.md#val-defaultlimits) | `limits` |
| val | [`defaultReadOptions`](../sig/ZIP.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/ZIP.md#val-defaultwriteoptions) | `write_options` |
| val | [`effectiveUtcTime`](../sig/ZIP.md#val-effectiveutctime) | `entry -> DateTime.instant` |
| val | [`entries`](../sig/ZIP.md#val-entries) | `archive -> entry list` |
| val | [`entryAt`](../sig/ZIP.md#val-entryat) | `archive * int -> entry` |
| val | [`entryCount`](../sig/ZIP.md#val-entrycount) | `archive -> int` |
| val | [`find`](../sig/ZIP.md#val-find) | `archive * string -> entry option` |
| val | [`findAll`](../sig/ZIP.md#val-findall) | `archive * string -> entry list` |
| val | [`formatListing`](../sig/ZIP.md#val-formatlisting) | `archive -> string` |
| val | [`isZip64`](../sig/ZIP.md#val-iszip64) | `archive -> bool` |
| val | [`iso21320Limits`](../sig/ZIP.md#val-iso21320limits) | `limits` |
| val | [`lenientLimits`](../sig/ZIP.md#val-lenientlimits) | `limits` |
| val | [`makeEntryHeader`](../sig/ZIP.md#val-makeentryheader) | `string -> entry_header` |
| val | [`openBytes`](../sig/ZIP.md#val-openbytes) | `Word8Vector.vector -> archive` |
| val | [`openBytesWith`](../sig/ZIP.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> archive` |
| val | [`openFile`](../sig/ZIP.md#val-openfile) | `string -> archive` |
| val | [`openFileWith`](../sig/ZIP.md#val-openfilewith) | `read_options -> string -> archive` |
| val | [`openSource`](../sig/ZIP.md#val-opensource) | `read_options -> ByteSource.source -> archive` |
| val | [`prefixBytes`](../sig/ZIP.md#val-prefixbytes) | `archive -> Word8Vector.vector` |
| val | [`prefixLength`](../sig/ZIP.md#val-prefixlength) | `archive -> IntInf.int` |
| val | [`rawComment`](../sig/ZIP.md#val-rawcomment) | `archive -> Word8Vector.vector` |
| val | [`readEntry`](../sig/ZIP.md#val-readentry) | `archive * entry -> Word8Vector.vector` |
| val | [`readEntryText`](../sig/ZIP.md#val-readentrytext) | `archive * entry -> string` |
| val | [`readEntryWithPassword`](../sig/ZIP.md#val-readentrywithpassword) | `archive * entry * string -> Word8Vector.vector` |
| val | [`readRawCompressed`](../sig/ZIP.md#val-readrawcompressed) | `archive * entry -> Word8Vector.vector` |
| val | [`reproducibleWriteOptions`](../sig/ZIP.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`streamEntry`](../sig/ZIP.md#val-streamentry) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamEntryWithPassword`](../sig/ZIP.md#val-streamentrywithpassword) | `archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamRawCompressed`](../sig/ZIP.md#val-streamrawcompressed) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`strictLimits`](../sig/ZIP.md#val-strictlimits) | `limits` |
| val | [`toPretty`](../sig/ZIP.md#val-topretty) | `archive -> unit Pretty.doc` |
| val | [`validate`](../sig/ZIP.md#val-validate) | `archive -> validation_report` |
| val | [`verifyAll`](../sig/ZIP.md#val-verifyall) | `archive -> validation_issue list` |
| val | [`withArchive`](../sig/ZIP.md#val-witharchive) | `string -> (archive -> 'a) -> 'a` |
| val | [`withArchiveWith`](../sig/ZIP.md#val-witharchivewith) | `read_options -> string -> (archive -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/zip/zip.sml; do not edit.</sub>
