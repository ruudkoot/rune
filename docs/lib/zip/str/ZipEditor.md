# structure ZipEditor

[ZIP archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **ZipEditor**

|  |  |
| --- | --- |
| Signature | [`ZIP_EDITOR`](../sig/ZIP_EDITOR.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/zip/zip\_editor.sml](../../../../lib/zip/zip_editor.sml) |

## Synopsis

```sml
structure ZipEditor :> ZIP_EDITOR
```

Surgical lossless ZIP archive updater.

## Members

What each means is on [`ZIP_EDITOR`](../sig/ZIP_EDITOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edit_action`](../sig/ZIP_EDITOR.md#type-edit_action) | `KeepRaw` &#124; `RenameRaw` &#124; `UpdateMetaRaw` &#124; `Recompress` &#124; `Replace` &#124; `Add` &#124; `Remove` |
| type | [`edit_plan`](../sig/ZIP_EDITOR.md#type-edit_plan) | `{actions : edit_action list, commentChanged : bool, prefixChanged : bool, rawCopied : int, removed : int, written : int}` |
| type | [`editor`](../sig/ZIP_EDITOR.md#type-editor) | *a type of its own* |
| type | [`metadata_patch`](../sig/ZIP_EDITOR.md#type-metadata_patch) | `{comment : string option, deflateLevel : Deflate.level option, encryption : (ZipFormat.encryption * string) option, extra : ZipFormat.extra_field list option, method : ZipFormat.method option, mtime : DateTime.instant option, unixMode : Word32.word option}` |
| val | [`addBytes`](../sig/ZIP_EDITOR.md#val-addbytes) | `editor -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} * Word8Vector.vector -> unit` |
| val | [`addDirectory`](../sig/ZIP_EDITOR.md#val-adddirectory) | `editor -> string -> unit` |
| val | [`addFile`](../sig/ZIP_EDITOR.md#val-addfile) | `editor -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} * string -> unit` |
| val | [`addSymlink`](../sig/ZIP_EDITOR.md#val-addsymlink) | `editor -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`appendToFile`](../sig/ZIP_EDITOR.md#val-appendtofile) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> string -> {data : Word8Vector.vector, header : {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option}} list -> unit` |
| val | [`close`](../sig/ZIP_EDITOR.md#val-close) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ZIP_EDITOR.md#val-commitatomic) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ZIP_EDITOR.md#val-committobytes) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ZIP_EDITOR.md#val-committofile) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> editor -> string -> unit` |
| val | [`emptyMetadataPatch`](../sig/ZIP_EDITOR.md#val-emptymetadatapatch) | `metadata_patch` |
| val | [`freshenBytes`](../sig/ZIP_EDITOR.md#val-freshenbytes) | `editor -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} * Word8Vector.vector -> bool` |
| val | [`openArchive`](../sig/ZIP_EDITOR.md#val-openarchive) | `Zip.archive -> editor` |
| val | [`openBytes`](../sig/ZIP_EDITOR.md#val-openbytes) | `Word8Vector.vector -> editor` |
| val | [`openBytesWith`](../sig/ZIP_EDITOR.md#val-openbyteswith) | `{codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, legacyEncoding : Encoding.scheme, limits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}, utf8Mode : Encoding.error_mode} -> Word8Vector.vector -> editor` |
| val | [`openFile`](../sig/ZIP_EDITOR.md#val-openfile) | `string -> editor` |
| val | [`openFileWith`](../sig/ZIP_EDITOR.md#val-openfilewith) | `{codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, legacyEncoding : Encoding.scheme, limits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}, utf8Mode : Encoding.error_mode} -> string -> editor` |
| val | [`plan`](../sig/ZIP_EDITOR.md#val-plan) | `editor -> edit_plan` |
| val | [`prependStoredRaw`](../sig/ZIP_EDITOR.md#val-prependstoredraw) | `editor -> {data : Word8Vector.vector, dosTime : DateTime.plain option, name : string} -> unit` |
| val | [`remove`](../sig/ZIP_EDITOR.md#val-remove) | `editor -> string -> bool` |
| val | [`removeByIndex`](../sig/ZIP_EDITOR.md#val-removebyindex) | `editor -> int -> unit` |
| val | [`removeMatching`](../sig/ZIP_EDITOR.md#val-removematching) | `editor -> ({comment : string, compressedSize : IntInf.int, crc32 : Word32.word, dosTime : DateTime.plain, encryption : ZipFormat.encryption, externalAttrs : Word32.word, extra : ZipFormat.extra_field list, flags : {centralDirEncrypted : bool, dataDescriptor : bool, encrypted : bool, lzmaEosMarker : bool, raw : Word32.word, strongEncryption : bool, utf8 : bool}, gid : IntInf.int option, hostOs : ZipFormat.host_os, index : int, internalAttrs : int, isZip64 : bool, kind : ZipFormat.entry_kind, localHeaderOffset : IntInf.int, method : ZipFormat.method, name : string, rawComment : Word8Vector.vector, rawExtra : Word8Vector.vector, rawName : Word8Vector.vector, uid : IntInf.int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, utcTime : DateTime.instant option, versionMadeBy : int, versionNeeded : int} -> bool) -> int` |
| val | [`rename`](../sig/ZIP_EDITOR.md#val-rename) | `editor -> {from : string, to : string} -> unit` |
| val | [`replaceBytes`](../sig/ZIP_EDITOR.md#val-replacebytes) | `editor -> string * Word8Vector.vector -> unit` |
| val | [`replaceFile`](../sig/ZIP_EDITOR.md#val-replacefile) | `editor -> string * string -> unit` |
| val | [`setArchiveComment`](../sig/ZIP_EDITOR.md#val-setarchivecomment) | `editor -> string -> unit` |
| val | [`setMetadata`](../sig/ZIP_EDITOR.md#val-setmetadata) | `editor -> string * metadata_patch -> unit` |
| val | [`setPrefix`](../sig/ZIP_EDITOR.md#val-setprefix) | `editor -> Word8Vector.vector -> unit` |
| val | [`stripPaths`](../sig/ZIP_EDITOR.md#val-strippaths) | `editor -> int` |
| val | [`updateBytes`](../sig/ZIP_EDITOR.md#val-updatebytes) | `editor -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} * Word8Vector.vector -> bool` |

---

<sub>Generated by runedoc from lib/zip/zip\_editor.sml; do not edit.</sub>
