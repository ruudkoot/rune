# structure SevenZipFormat

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **SevenZipFormat**

|  |  |
| --- | --- |
| Signature | [`SEVEN_ZIP_FORMAT`](../sig/SEVEN_ZIP_FORMAT.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_format.sml](../../../../lib/7z/seven_zip_format.sml) |

## Synopsis

```sml
structure SevenZipFormat :> SEVEN_ZIP_FORMAT
```

7z wire-format types, SignatureHeader (32 B), REAL\_UINT64 codec, all 20+
official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2),
StreamsInfo / FilesInfo property trees, UTF-16LE names, and POSIX mode /
symlink attributes (docs/plans/lib/7zip.md, M5).

## Members

What each means is on [`SEVEN_ZIP_FORMAT`](../sig/SEVEN_ZIP_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bind_pair`](../sig/SEVEN_ZIP_FORMAT.md#type-bind_pair) | `{inIndex : int, outIndex : int}` |
| type | [`coder`](../sig/SEVEN_ZIP_FORMAT.md#type-coder) | `{method : method_id, numInStreams : int, numOutStreams : int, properties : Word8Vector.vector}` |
| datatype | [`entry_kind`](../sig/SEVEN_ZIP_FORMAT.md#type-entry_kind) | `File` &#124; `Directory` &#124; `Symlink` &#124; `AntiItem` |
| type | [`folder`](../sig/SEVEN_ZIP_FORMAT.md#type-folder) | `{bindPairs : bind_pair list, coders : coder list, packedStreamIndices : int list, unpackCrc : Word32.word option, unpackSizes : IntInf.int list}` |
| datatype | [`method_id`](../sig/SEVEN_ZIP_FORMAT.md#type-method_id) | `Copy` &#124; `Delta` &#124; `Lzma` &#124; `Lzma2` &#124; `Ppmd` &#124; `BcjX86` &#124; `Bcj2` &#124; `BcjPpc` &#124; `BcjIa64` &#124; `BcjArm` &#124; `BcjArmThumb` &#124; `BcjSparc` &#124; `BcjArm64` &#124; `BcjRiscV` &#124; `Swap2` &#124; `Swap4` &#124; `Deflate` &#124; `Deflate64` &#124; `Bzip2` &#124; `Zstd` &#124; `Aes256Sha256` &#124; `CustomMethod` |
| datatype | [`next_header`](../sig/SEVEN_ZIP_FORMAT.md#type-next_header) | `PlainHeader` &#124; `EncodedHeader` |
| datatype | [`path_check`](../sig/SEVEN_ZIP_FORMAT.md#type-path_check) | `SafePath` &#124; `UnsafePath` |
| datatype | [`path_issue`](../sig/SEVEN_ZIP_FORMAT.md#type-path_issue) | `EmptyPath` &#124; `NulByte` &#124; `AbsolutePath` &#124; `DrivePrefix` &#124; `ParentTraversal` &#124; `ControlCharacter` |
| type | [`raw_file_info`](../sig/SEVEN_ZIP_FORMAT.md#type-raw_file_info) | `{atime : DateTime.instant option, crc32 : Word32.word option, ctime : DateTime.instant option, hasStream : bool, kind : entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, size : IntInf.int, startPos : IntInf.int option, winAttrs : Word32.word option}` |
| type | [`raw_property`](../sig/SEVEN_ZIP_FORMAT.md#type-raw_property) | `{data : Word8Vector.vector, id : Word8.word}` |
| type | [`signature_header`](../sig/SEVEN_ZIP_FORMAT.md#type-signature_header) | `{majorVersion : int, minorVersion : int, nextHeaderCrc : Word32.word, nextHeaderOffset : IntInf.int, nextHeaderSize : IntInf.int, startHeaderCrc : Word32.word}` |
| type | [`streams_info`](../sig/SEVEN_ZIP_FORMAT.md#type-streams_info) | `{folders : folder list, numUnpackStreamsPerFolder : int list, packCrcs : Word32.word option list, packPos : IntInf.int, packSizes : IntInf.int list, subStreamCrcs : Word32.word option list, subStreamSizes : IntInf.int list}` |
| val | [`decodeNextHeader`](../sig/SEVEN_ZIP_FORMAT.md#val-decodenextheader) | `{maxCodersPerFolder : int, maxEntries : int option, rawBytes : Word8Vector.vector} -> next_header` |
| val | [`decodeRealU64`](../sig/SEVEN_ZIP_FORMAT.md#val-decoderealu64) | `Word8Vector.vector * int -> IntInf.int * int` |
| val | [`decodeSignatureHeader`](../sig/SEVEN_ZIP_FORMAT.md#val-decodesignatureheader) | `Word8Vector.vector -> signature_header` |
| val | [`encodeNextHeader`](../sig/SEVEN_ZIP_FORMAT.md#val-encodenextheader) | `next_header -> Word8Vector.vector` |
| val | [`encodeRealU64`](../sig/SEVEN_ZIP_FORMAT.md#val-encoderealu64) | `IntInf.int -> Word8Vector.vector` |
| val | [`encodeSignatureHeader`](../sig/SEVEN_ZIP_FORMAT.md#val-encodesignatureheader) | `{nextHeaderCrc : Word32.word, nextHeaderOffset : IntInf.int, nextHeaderSize : IntInf.int} -> Word8Vector.vector` |
| val | [`extractPosixMode`](../sig/SEVEN_ZIP_FORMAT.md#val-extractposixmode) | `Word32.word -> Word32.word option` |
| val | [`folderFinalUnpackSize`](../sig/SEVEN_ZIP_FORMAT.md#val-folderfinalunpacksize) | `folder -> IntInf.int` |
| val | [`isSafeRelativeSymlinkTarget`](../sig/SEVEN_ZIP_FORMAT.md#val-issaferelativesymlinktarget) | `{entryPath : string, linkTarget : string} -> bool` |
| val | [`methodFromBytes`](../sig/SEVEN_ZIP_FORMAT.md#val-methodfrombytes) | `Word8Vector.vector -> method_id` |
| val | [`methodName`](../sig/SEVEN_ZIP_FORMAT.md#val-methodname) | `method_id -> string` |
| val | [`methodToBytes`](../sig/SEVEN_ZIP_FORMAT.md#val-methodtobytes) | `method_id -> Word8Vector.vector` |
| val | [`packWinAndPosixAttrs`](../sig/SEVEN_ZIP_FORMAT.md#val-packwinandposixattrs) | `{posixMode : Word32.word option, winAttrs : Word32.word} -> Word32.word` |
| val | [`signatureMagic`](../sig/SEVEN_ZIP_FORMAT.md#val-signaturemagic) | `Word8Vector.vector` |
| val | [`validateFolderDag`](../sig/SEVEN_ZIP_FORMAT.md#val-validatefolderdag) | `{folder : folder, maxCoders : int} -> {finalOutIndex : int, order : int list}` |
| val | [`validateSafePath`](../sig/SEVEN_ZIP_FORMAT.md#val-validatesafepath) | `string -> ArchivePath.path_check` |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_format.sml; do not edit.</sub>
