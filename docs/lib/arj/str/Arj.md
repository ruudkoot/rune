# structure Arj

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **Arj**

|  |  |
| --- | --- |
| Signature | [`ARJ`](../sig/ARJ.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/arj/arj.sml](../../../../lib/arj/arj.sml) |

## Synopsis

```sml
structure Arj :> ARJ
```

Safe-by-default random-access ARJ archive reader, validator, inspector,
multi-volume and chapter query engine, and one-shot creator
(docs/plans/lib/arj.md, M7).

## Members

What each means is on [`ARJ`](../sig/ARJ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`archive`](../sig/ARJ.md#type-archive) | *a type of its own* |
| type | [`chapter_info`](../sig/ARJ.md#type-chapter_info) | `{chapter : int, entryCount : int, label : string, timestamp : DateTime.instant option}` |
| type | [`entry`](../sig/ARJ.md#type-entry) | `{altName : string option, archiverVer : int, atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc32 : Word32.word, ctimeUtc : DateTime.instant option, encryption : ArjFormat.encryption, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word, fileType : ArjFormat.file_type, firstChapter : int, flags : {backup : bool, dualName : bool, extFile : bool, garbled : bool, pathSym : bool, raw : Word8.word, volume : bool}, fragments : fragment list, hostOs : ArjFormat.host_os, index : int, lastChapter : int, method : ArjFormat.method, minVerToExtract : int, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, ownerName : {group : string option, user : string} option, ownerNumeric : {gid : Word32.word, uid : Word32.word} option, passwordModifier : Word8.word, rawComment : Word8Vector.vector, rawMtime : Word32.word, rawName : Word8Vector.vector, uncompressedSize : IntInf.int, unixMode : Word32.word option, unixSpecial : ArjFormat.ux_special option}` |
| type | [`entry_header`](../sig/ARJ.md#type-entry_header) | `{atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option}` |
| type | [`entry_spec`](../sig/ARJ.md#type-entry_spec) | `{data : Word8Vector.vector, header : entry_header}` |
| datatype | [`error_kind`](../sig/ARJ.md#type-error_kind) | `NotAnArj` &#124; `Truncated` &#124; `CorruptHeader` &#124; `CorruptExtendedHeader` &#124; `CorruptMultiVolume` &#124; `CorruptChapter` &#124; `DuplicateEntry` &#124; `UnsafePath` &#124; `OutputLimitExceeded` &#124; `RatioLimitExceeded` &#124; `EntryLimitExceeded` &#124; `HeaderLimitExceeded` &#124; `ChecksumMismatch` &#124; `SizeMismatch` &#124; `UnsupportedMethod` &#124; `UnsupportedEncryption` &#124; `PasswordRequired` &#124; `WrongPassword` &#124; `SecurityEnvelopeError` &#124; `ProtectErrorKind` &#124; `IoError` |
| type | [`fragment`](../sig/ARJ.md#type-fragment) | `{compressedSize : IntInf.int, continuedFromPrev : bool, continuedToNext : bool, crc32 : Word32.word, dataOffset : IntInf.int, extFilePos : IntInf.int, headerOffset : IntInf.int, uncompressedSize : IntInf.int, volumeIndex : int}` |
| datatype | [`issue_severity`](../sig/ARJ.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`limits`](../sig/ARJ.md#type-limits) | `{allowDuplicateNames : bool, allowEncrypted : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaderBytes : int, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, strictLzssDistances : bool}` |
| type | [`read_options`](../sig/ARJ.md#type-read_options) | `{encodingOverride : Encoding.scheme option, limits : limits, normalizeTextMode : bool, textErrorMode : Encoding.error_mode}` |
| type | [`validation_issue`](../sig/ARJ.md#type-validation_issue) | `{entry : string option, kind : error_kind, message : string, severity : issue_severity}` |
| type | [`validation_report`](../sig/ARJ.md#type-validation_report) | `{chapterCount : int, hasProtection : bool, hasSecurityEnvelope : bool, issues : validation_issue list, valid : bool, volumeCount : int}` |
| type | [`write_options`](../sig/ARJ.md#type-write_options) | `{ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool}` |
| exception | [`ArjError`](../sig/ARJ.md#exn-arjerror) | `of {entry : string option, kind : error_kind, message : string, offset : IntInf.int option}` |
| val | [`archiveName`](../sig/ARJ.md#val-archivename) | `archive -> string` |
| val | [`chapterCount`](../sig/ARJ.md#val-chaptercount) | `archive -> int` |
| val | [`chapters`](../sig/ARJ.md#val-chapters) | `archive -> chapter_info list` |
| val | [`close`](../sig/ARJ.md#val-close) | `archive -> unit` |
| val | [`comment`](../sig/ARJ.md#val-comment) | `archive -> string` |
| val | [`createBytes`](../sig/ARJ.md#val-createbytes) | `write_options -> entry_spec list -> Word8Vector.vector` |
| val | [`createFile`](../sig/ARJ.md#val-createfile) | `write_options -> string -> entry_spec list -> unit` |
| val | [`createVolumes`](../sig/ARJ.md#val-createvolumes) | `write_options -> {maxVolumeBytes : IntInf.int, specs : entry_spec list} -> Word8Vector.vector list` |
| val | [`defaultLimits`](../sig/ARJ.md#val-defaultlimits) | `limits` |
| val | [`defaultReadOptions`](../sig/ARJ.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/ARJ.md#val-defaultwriteoptions) | `write_options` |
| val | [`discoverVolumePaths`](../sig/ARJ.md#val-discovervolumepaths) | `string -> string list` |
| val | [`effectiveUtcTime`](../sig/ARJ.md#val-effectiveutctime) | `entry -> DateTime.instant` |
| val | [`entries`](../sig/ARJ.md#val-entries) | `archive -> entry list` |
| val | [`entriesInChapter`](../sig/ARJ.md#val-entriesinchapter) | `archive * int -> entry list` |
| val | [`entryAt`](../sig/ARJ.md#val-entryat) | `archive * int -> entry` |
| val | [`entryCount`](../sig/ARJ.md#val-entrycount) | `archive -> int` |
| val | [`find`](../sig/ARJ.md#val-find) | `archive * string -> entry option` |
| val | [`findAll`](../sig/ARJ.md#val-findall) | `archive * string -> entry list` |
| val | [`formatListing`](../sig/ARJ.md#val-formatlisting) | `archive -> string` |
| val | [`lenientLimits`](../sig/ARJ.md#val-lenientlimits) | `limits` |
| val | [`mainHeader`](../sig/ARJ.md#val-mainheader) | `archive -> {archiveName : string, archiveSize : IntInf.int, archiverVer : int, comment : string, createdDos : DateTime.plain option, createdUtc : DateTime.instant option, encryption : ArjFormat.encryption, extendedHeaders : ArjFormat.ext_header list, filespecPos : int, firstHeaderSize : int, flags : {ansiCodepage : bool, arjProtect : bool, backup : bool, dualName : bool, garbled : bool, oldSecured : bool, pathSym : bool, raw : Word8.word, secured : bool, volume : bool}, flags2 : Word8.word, headerCrc32 : Word32.word, hostOs : ArjFormat.host_os, lastChapter : int, minVerToExtract : int, modifiedDos : DateTime.plain option, modifiedUtc : DateTime.instant option, protectionFactor : int, rawArchiveName : Word8Vector.vector, rawComment : Word8Vector.vector, rawCreatedTime : Word32.word, rawExtraData : Word8Vector.vector, rawModifiedTime : Word32.word, reserved : Word8.word, securityEnvelopeLen : int, securityEnvelopePos : IntInf.int, securityVer : int}` |
| val | [`makeEntryHeader`](../sig/ARJ.md#val-makeentryheader) | `string -> entry_header` |
| val | [`openBytes`](../sig/ARJ.md#val-openbytes) | `Word8Vector.vector -> archive` |
| val | [`openBytesWith`](../sig/ARJ.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> archive` |
| val | [`openFile`](../sig/ARJ.md#val-openfile) | `string -> archive` |
| val | [`openFileWith`](../sig/ARJ.md#val-openfilewith) | `read_options -> string -> archive` |
| val | [`openSource`](../sig/ARJ.md#val-opensource) | `read_options -> ByteSource.source -> archive` |
| val | [`openVolumeFiles`](../sig/ARJ.md#val-openvolumefiles) | `read_options -> string list -> archive` |
| val | [`openVolumes`](../sig/ARJ.md#val-openvolumes) | `read_options -> ByteSource.source list -> archive` |
| val | [`prefixBytes`](../sig/ARJ.md#val-prefixbytes) | `archive -> Word8Vector.vector` |
| val | [`prefixLength`](../sig/ARJ.md#val-prefixlength) | `archive -> IntInf.int` |
| val | [`protectionInfo`](../sig/ARJ.md#val-protectioninfo) | `archive -> {dataOffset : IntInf.int, protectedArchiveSize : IntInf.int, protectionBytes : IntInf.int, sectorSize : int, signatureOffset : IntInf.int, totalBlocks : int} option` |
| val | [`readEntry`](../sig/ARJ.md#val-readentry) | `archive * entry -> Word8Vector.vector` |
| val | [`readEntryText`](../sig/ARJ.md#val-readentrytext) | `archive * entry -> string` |
| val | [`readEntryWithPassword`](../sig/ARJ.md#val-readentrywithpassword) | `archive * entry * string -> Word8Vector.vector` |
| val | [`readRawCompressed`](../sig/ARJ.md#val-readrawcompressed) | `archive * entry -> Word8Vector.vector` |
| val | [`reproducibleWriteOptions`](../sig/ARJ.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`streamEntry`](../sig/ARJ.md#val-streamentry) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamEntryWithPassword`](../sig/ARJ.md#val-streamentrywithpassword) | `archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamRawCompressed`](../sig/ARJ.md#val-streamrawcompressed) | `archive * entry * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`strictLimits`](../sig/ARJ.md#val-strictlimits) | `limits` |
| val | [`toPretty`](../sig/ARJ.md#val-topretty) | `archive -> unit Pretty.doc` |
| val | [`validate`](../sig/ARJ.md#val-validate) | `archive -> validation_report` |
| val | [`verifyAll`](../sig/ARJ.md#val-verifyall) | `archive -> validation_issue list` |
| val | [`volumeMainHeaders`](../sig/ARJ.md#val-volumemainheaders) | `archive -> {archiveName : string, archiveSize : IntInf.int, archiverVer : int, comment : string, createdDos : DateTime.plain option, createdUtc : DateTime.instant option, encryption : ArjFormat.encryption, extendedHeaders : ArjFormat.ext_header list, filespecPos : int, firstHeaderSize : int, flags : {ansiCodepage : bool, arjProtect : bool, backup : bool, dualName : bool, garbled : bool, oldSecured : bool, pathSym : bool, raw : Word8.word, secured : bool, volume : bool}, flags2 : Word8.word, headerCrc32 : Word32.word, hostOs : ArjFormat.host_os, lastChapter : int, minVerToExtract : int, modifiedDos : DateTime.plain option, modifiedUtc : DateTime.instant option, protectionFactor : int, rawArchiveName : Word8Vector.vector, rawComment : Word8Vector.vector, rawCreatedTime : Word32.word, rawExtraData : Word8Vector.vector, rawModifiedTime : Word32.word, reserved : Word8.word, securityEnvelopeLen : int, securityEnvelopePos : IntInf.int, securityVer : int} list` |
| val | [`withArchive`](../sig/ARJ.md#val-witharchive) | `string -> (archive -> 'a) -> 'a` |
| val | [`withArchiveWith`](../sig/ARJ.md#val-witharchivewith) | `read_options -> string -> (archive -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/arj/arj.sml; do not edit.</sub>
