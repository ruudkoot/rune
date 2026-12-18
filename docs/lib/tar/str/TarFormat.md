# structure TarFormat

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **TarFormat**

|  |  |
| --- | --- |
| Signature | [`TAR_FORMAT`](../sig/TAR_FORMAT.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/tar/tar\_format.sml](../../../../lib/tar/tar_format.sml) |

## Synopsis

```sml
structure TarFormat :> TAR_FORMAT
```

TAR wire-format codecs for V7, USTAR, OldGNU, GNU, PAX, and STAR.

## Members

What each means is on [`TAR_FORMAT`](../sig/TAR_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`entry_type`](../sig/TAR_FORMAT.md#type-entry_type) | `TypeRegular` &#124; `TypeHardlink` &#124; `TypeSymlink` &#124; `TypeCharDev` &#124; `TypeBlockDev` &#124; `TypeDirectory` &#124; `TypeFifo` &#124; `TypeContiguous` &#124; `TypeGnuSparse` &#124; `TypeVolumeHeader` &#124; `TypeOther` |
| datatype | [`format`](../sig/TAR_FORMAT.md#type-format) | `FormatV7` &#124; `FormatUstar` &#124; `FormatOldGnu` &#124; `FormatGnu` &#124; `FormatPax` &#124; `FormatStar` |
| type | [`header`](../sig/TAR_FORMAT.md#type-header) | `{atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : entry_type, format : format, gid : IntInf.int, gname : string, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : sparse_entry list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}` |
| datatype | [`path_check`](../sig/TAR_FORMAT.md#type-path_check) | `SafePath` &#124; `UnsafePath` |
| datatype | [`path_issue`](../sig/TAR_FORMAT.md#type-path_issue) | `EmptyPath` &#124; `NulByte` &#124; `AbsolutePath` &#124; `DrivePrefix` &#124; `ParentTraversal` &#124; `ControlCharacter` |
| datatype | [`raw_block`](../sig/TAR_FORMAT.md#type-raw_block) | `ZeroBlock` &#124; `PaxLocalBlock` &#124; `PaxGlobalBlock` &#124; `GnuLongNameBlock` &#124; `GnuLongLinkBlock` &#124; `EntryBlock` |
| type | [`sparse_entry`](../sig/TAR_FORMAT.md#type-sparse_entry) | `{length : IntInf.int, offset : IntInf.int}` |
| exception | [`FormatError`](../sig/TAR_FORMAT.md#exn-formaterror) | `of {kind : string, message : string}` |
| val | [`applyMetadata`](../sig/TAR_FORMAT.md#val-applymetadata) | `{base : header, globalPax : (string * string) list, localPax : (string * string) list, longLink : string option, longName : string option, maxSparseEntries : int, oldGnuRealSize : IntInf.int option, oldGnuSparse : sparse_entry list} -> header * {isPaxSparse10 : bool}` |
| val | [`blockSize`](../sig/TAR_FORMAT.md#val-blocksize) | `int` |
| val | [`encodeHeaderBlocks`](../sig/TAR_FORMAT.md#val-encodeheaderblocks) | `{format : format, header : header} -> Word8Vector.vector` |
| val | [`encodePaxRecords`](../sig/TAR_FORMAT.md#val-encodepaxrecords) | `(string * string) list -> Word8Vector.vector` |
| val | [`encodePaxSparse10Prefix`](../sig/TAR_FORMAT.md#val-encodepaxsparse10prefix) | `sparse_entry list -> Word8Vector.vector` |
| val | [`endOfArchiveBlocks`](../sig/TAR_FORMAT.md#val-endofarchiveblocks) | `Word8Vector.vector` |
| val | [`entryTypeChar`](../sig/TAR_FORMAT.md#val-entrytypechar) | `entry_type -> char` |
| val | [`formatName`](../sig/TAR_FORMAT.md#val-formatname) | `format -> string` |
| val | [`formatPaxTimestamp`](../sig/TAR_FORMAT.md#val-formatpaxtimestamp) | `DateTime.instant -> string` |
| val | [`hasPayloadData`](../sig/TAR_FORMAT.md#val-haspayloaddata) | `entry_type -> bool` |
| val | [`isRootDotPath`](../sig/TAR_FORMAT.md#val-isrootdotpath) | `string -> bool` |
| val | [`isSafeRelativeSymlinkTarget`](../sig/TAR_FORMAT.md#val-issaferelativesymlinktarget) | `{entryPath : string, linkTarget : string} -> bool` |
| val | [`isZeroBlock`](../sig/TAR_FORMAT.md#val-iszeroblock) | `Word8Vector.vector -> bool` |
| val | [`padToBlock`](../sig/TAR_FORMAT.md#val-padtoblock) | `IntInf.int -> IntInf.int` |
| val | [`parseOldGnuSparseExt`](../sig/TAR_FORMAT.md#val-parseoldgnusparseext) | `Word8Vector.vector -> {entries : sparse_entry list, extended : bool}` |
| val | [`parsePaxRecords`](../sig/TAR_FORMAT.md#val-parsepaxrecords) | `{data : Word8Vector.vector, maxRecords : int} -> (string * string) list` |
| val | [`parsePaxSparse10Prefix`](../sig/TAR_FORMAT.md#val-parsepaxsparse10prefix) | `{data : Word8Vector.vector, maxEntries : int} -> sparse_entry list * int` |
| val | [`parsePaxTimestamp`](../sig/TAR_FORMAT.md#val-parsepaxtimestamp) | `string -> DateTime.instant option` |
| val | [`parseRawBlock`](../sig/TAR_FORMAT.md#val-parserawblock) | `Word8Vector.vector -> raw_block` |
| val | [`validateSafePath`](../sig/TAR_FORMAT.md#val-validatesafepath) | `string -> path_check` |
| val | [`validateSparseMap`](../sig/TAR_FORMAT.md#val-validatesparsemap) | `{entries : sparse_entry list, maxEntries : int, physicalSize : IntInf.int, realSize : IntInf.int} -> unit` |

---

<sub>Generated by runedoc from lib/tar/tar\_format.sml; do not edit.</sub>
