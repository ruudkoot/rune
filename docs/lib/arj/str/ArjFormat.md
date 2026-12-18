# structure ArjFormat

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **ArjFormat**

|  |  |
| --- | --- |
| Signature | [`ARJ_FORMAT`](../sig/ARJ_FORMAT.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/arj/arj\_format.sml](../../../../lib/arj/arj_format.sml) |

## Synopsis

```sml
structure ArjFormat :> ARJ_FORMAT
```

ARJ wire-format types, main/local header codecs, extended header sub-blocks,
DOS/Unix timestamp dispatch via [`ArchiveTime`](../../archive/str/ArchiveTime.md), and path hygiene via [`ArchivePath`](../../archive/str/ArchivePath.md).

## Members

What each means is on [`ARJ_FORMAT`](../sig/ARJ_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`encryption`](../sig/ARJ_FORMAT.md#type-encryption) | `NoEncryption` &#124; `StandardGarble` &#124; `Gost256` &#124; `Gost256Long` &#124; `Gost40` &#124; `UnknownEncryption` |
| datatype | [`ext_header`](../sig/ARJ_FORMAT.md#type-ext_header) | `ExtUnixSpecial` &#124; `ExtOwnerName` &#124; `ExtOwnerNumeric` &#124; `ExtOs2Ea` &#124; `ExtUnknown` |
| datatype | [`file_type`](../sig/ARJ_FORMAT.md#type-file_type) | `Binary` &#124; `Text` &#124; `CommentHeader` &#124; `Directory` &#124; `VolumeLabel` &#124; `ChapterLabel` &#124; `UnixSpecial` &#124; `OtherFileType` |
| datatype | [`host_os`](../sig/ARJ_FORMAT.md#type-host_os) | `Dos` &#124; `Primos` &#124; `Unix` &#124; `Amiga` &#124; `MacOs` &#124; `Os2` &#124; `AppleGs` &#124; `AtariSt` &#124; `NeXt` &#124; `Vms` &#124; `Win95` &#124; `Win32` &#124; `OtherOs` |
| type | [`local_flags`](../sig/ARJ_FORMAT.md#type-local_flags) | `{backup : bool, dualName : bool, extFile : bool, garbled : bool, pathSym : bool, raw : Word8.word, volume : bool}` |
| type | [`local_header`](../sig/ARJ_FORMAT.md#type-local_header) | `{altName : string option, archiverVer : int, atimeDos : DateTime.plain option, atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc32 : Word32.word, ctimeDos : DateTime.plain option, ctimeUtc : DateTime.instant option, extFilePos : IntInf.int, extendedHeaders : ext_header list, fileMode : Word32.word, fileType : file_type, filespecPos : int, firstChapter : int, firstHeaderSize : int, flags : local_flags, headerCrc32 : Word32.word, hostOs : host_os, lastChapter : int, method : method, minVerToExtract : int, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, origSizeFull : IntInf.int option, passwordModifier : Word8.word, rawComment : Word8Vector.vector, rawExtraData : Word8Vector.vector, rawMtime : Word32.word, rawName : Word8Vector.vector, uncompressedSize : IntInf.int}` |
| type | [`main_flags`](../sig/ARJ_FORMAT.md#type-main_flags) | `{ansiCodepage : bool, arjProtect : bool, backup : bool, dualName : bool, garbled : bool, oldSecured : bool, pathSym : bool, raw : Word8.word, secured : bool, volume : bool}` |
| type | [`main_header`](../sig/ARJ_FORMAT.md#type-main_header) | `{archiveName : string, archiveSize : IntInf.int, archiverVer : int, comment : string, createdDos : DateTime.plain option, createdUtc : DateTime.instant option, encryption : encryption, extendedHeaders : ext_header list, filespecPos : int, firstHeaderSize : int, flags : main_flags, flags2 : Word8.word, headerCrc32 : Word32.word, hostOs : host_os, lastChapter : int, minVerToExtract : int, modifiedDos : DateTime.plain option, modifiedUtc : DateTime.instant option, protectionFactor : int, rawArchiveName : Word8Vector.vector, rawComment : Word8Vector.vector, rawCreatedTime : Word32.word, rawExtraData : Word8Vector.vector, rawModifiedTime : Word32.word, reserved : Word8.word, securityEnvelopeLen : int, securityEnvelopePos : IntInf.int, securityVer : int}` |
| datatype | [`method`](../sig/ARJ_FORMAT.md#type-method) | `Store` &#124; `CompressedMost` &#124; `Compressed` &#124; `CompressedFaster` &#124; `CompressedFastest` &#124; `NoDataNoCrc` &#124; `NoData` &#124; `UnknownMethod` |
| datatype | [`path_check`](../sig/ARJ_FORMAT.md#type-path_check) | `SafePath` &#124; `UnsafePath` |
| datatype | [`path_issue`](../sig/ARJ_FORMAT.md#type-path_issue) | `EmptyPath` &#124; `NulByte` &#124; `AbsolutePath` &#124; `DrivePrefix` &#124; `ParentTraversal` &#124; `ControlCharacter` |
| datatype | [`ux_special`](../sig/ARJ_FORMAT.md#type-ux_special) | `UxFifo` &#124; `UxHardlink` &#124; `UxSymlink` &#124; `UxBlockDev` &#124; `UxCharDev` &#124; `UxUnknown` |
| val | [`decodeExtHeader`](../sig/ARJ_FORMAT.md#val-decodeextheader) | `Word8.word * Word8Vector.vector -> ext_header` |
| val | [`encodeExtHeader`](../sig/ARJ_FORMAT.md#val-encodeextheader) | `ext_header -> Word8.word * Word8Vector.vector` |
| val | [`encodeLocalHeader`](../sig/ARJ_FORMAT.md#val-encodelocalheader) | `{encoding : Encoding.scheme, header : local_header} -> Word8Vector.vector` |
| val | [`encodeMainHeader`](../sig/ARJ_FORMAT.md#val-encodemainheader) | `{encoding : Encoding.scheme, header : main_header} -> Word8Vector.vector` |
| val | [`encryptionFromCode`](../sig/ARJ_FORMAT.md#val-encryptionfromcode) | `int -> encryption` |
| val | [`encryptionToCode`](../sig/ARJ_FORMAT.md#val-encryptiontocode) | `encryption -> int` |
| val | [`endOfArchiveMarker`](../sig/ARJ_FORMAT.md#val-endofarchivemarker) | `Word8Vector.vector` |
| val | [`extendedMainFirstHeaderSize`](../sig/ARJ_FORMAT.md#val-extendedmainfirstheadersize) | `int` |
| val | [`fileTypeFromCode`](../sig/ARJ_FORMAT.md#val-filetypefromcode) | `int -> file_type` |
| val | [`fileTypeToCode`](../sig/ARJ_FORMAT.md#val-filetypetocode) | `file_type -> int` |
| val | [`headerId`](../sig/ARJ_FORMAT.md#val-headerid) | `int` |
| val | [`hostOsFromCode`](../sig/ARJ_FORMAT.md#val-hostosfromcode) | `int -> host_os` |
| val | [`hostOsName`](../sig/ARJ_FORMAT.md#val-hostosname) | `host_os -> string` |
| val | [`hostOsToCode`](../sig/ARJ_FORMAT.md#val-hostostocode) | `host_os -> int` |
| val | [`isSafeRelativeSymlinkTarget`](../sig/ARJ_FORMAT.md#val-issaferelativesymlinktarget) | `{entryPath : string, linkTarget : string} -> bool` |
| val | [`maxBasicHeaderSize`](../sig/ARJ_FORMAT.md#val-maxbasicheadersize) | `int` |
| val | [`methodFromCode`](../sig/ARJ_FORMAT.md#val-methodfromcode) | `int -> method` |
| val | [`methodName`](../sig/ARJ_FORMAT.md#val-methodname) | `method -> string` |
| val | [`methodToCode`](../sig/ARJ_FORMAT.md#val-methodtocode) | `method -> int` |
| val | [`minFirstHeaderSize`](../sig/ARJ_FORMAT.md#val-minfirstheadersize) | `int` |
| val | [`parseLocalFlags`](../sig/ARJ_FORMAT.md#val-parselocalflags) | `Word8.word -> local_flags` |
| val | [`parseLocalHeaderBasic`](../sig/ARJ_FORMAT.md#val-parselocalheaderbasic) | `{basicBytes : Word8Vector.vector, encodingOverride : Encoding.scheme option, extendedHeaders : ext_header list, headerCrc32 : Word32.word, mainAnsiCodepage : bool, mainDualName : bool, textErrorMode : Encoding.error_mode} -> local_header` |
| val | [`parseMainFlags`](../sig/ARJ_FORMAT.md#val-parsemainflags) | `{archiverVer : int, raw : Word8.word} -> main_flags` |
| val | [`parseMainHeaderBasic`](../sig/ARJ_FORMAT.md#val-parsemainheaderbasic) | `{basicBytes : Word8Vector.vector, encodingOverride : Encoding.scheme option, extendedHeaders : ext_header list, headerCrc32 : Word32.word, textErrorMode : Encoding.error_mode} -> main_header` |
| val | [`r9LocalFirstHeaderSize`](../sig/ARJ_FORMAT.md#val-r9localfirstheadersize) | `int` |
| val | [`usesUnixTimestamps`](../sig/ARJ_FORMAT.md#val-usesunixtimestamps) | `{archiverVer : int, hostOs : host_os} -> bool` |
| val | [`validateSafePath`](../sig/ARJ_FORMAT.md#val-validatesafepath) | `string -> path_check` |

---

<sub>Generated by runedoc from lib/arj/arj\_format.sml; do not edit.</sub>
