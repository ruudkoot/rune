# signature SEVEN_ZIP_FORMAT

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_format\_sig.sml](../../../../lib/7z/seven_zip_format_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP_FORMAT
structure SevenZipFormat :> SEVEN_ZIP_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZipFormat`](../str/SevenZipFormat.md) | 7z wire-format types, SignatureHeader (32 B), REAL\_UINT64 codec, all 20+ official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2), StreamsInfo / FilesInfo property trees, UTF-16LE names, and POSIX mode / symlink attributes (docs/plans/lib/7zip.md, M5). | [lib/7z/seven\_zip\_format.sml](../../../../lib/7z/seven_zip_format.sml) |

7z wire-format types, SignatureHeader (32 B), REAL\_UINT64 codec, all 20+
official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2),
StreamsInfo / FilesInfo property trees, UTF-16LE names, POSIX mode /
symlink attributes, and [`ArchivePath`](../../archive/str/ArchivePath.md) / [`ArchiveTime`](../../archive/str/ArchiveTime.md) bridges.

## Contents

[Method ID, SignatureHeader &amp; REAL\_UINT64 Codecs](#method-id-signatureheader--realuint64-codecs)

## Interface

<pre>
signature SEVEN_ZIP_FORMAT =
sig
  datatype <a href="#type-path_issue">path_issue</a> = datatype ArchivePath.path_issue
  datatype <a href="#type-path_check">path_check</a> = datatype ArchivePath.path_check
  val <a href="#val-signaturemagic">signatureMagic</a> : Word8Vector.vector
  type <a href="#type-signature_header">signature_header</a> = {
    <a href="#fld-signature_header.majorversion">majorVersion</a> : int,
    <a href="#fld-signature_header.minorversion">minorVersion</a> : int,
    <a href="#fld-signature_header.startheadercrc">startHeaderCrc</a> : Word32.word,
    <a href="#fld-signature_header.nextheaderoffset">nextHeaderOffset</a> : IntInf.int,
    <a href="#fld-signature_header.nextheadersize">nextHeaderSize</a> : IntInf.int,
    <a href="#fld-signature_header.nextheadercrc">nextHeaderCrc</a> : Word32.word
  }
  datatype <a href="#type-method_id">method_id</a> =
      <a href="#con-copy">Copy</a>
    | <a href="#con-delta">Delta</a>
    | <a href="#con-lzma">Lzma</a>
    | <a href="#con-lzma2">Lzma2</a>
    | <a href="#con-ppmd">Ppmd</a>
    | <a href="#con-bcjx86">BcjX86</a>
    | <a href="#con-bcj2">Bcj2</a>
    | <a href="#con-bcjppc">BcjPpc</a>
    | <a href="#con-bcjia64">BcjIa64</a>
    | <a href="#con-bcjarm">BcjArm</a>
    | <a href="#con-bcjarmthumb">BcjArmThumb</a>
    | <a href="#con-bcjsparc">BcjSparc</a>
    | <a href="#con-bcjarm64">BcjArm64</a>
    | <a href="#con-bcjriscv">BcjRiscV</a>
    | <a href="#con-swap2">Swap2</a>
    | <a href="#con-swap4">Swap4</a>
    | <a href="#con-deflate">Deflate</a>
    | <a href="#con-deflate64">Deflate64</a>
    | <a href="#con-bzip2">Bzip2</a>
    | <a href="#con-zstd">Zstd</a>
    | <a href="#con-aes256sha256">Aes256Sha256</a>
    | <a href="#con-custommethod">CustomMethod</a> of Word8Vector.vector
  type <a href="#type-coder">coder</a> = {
    <a href="#fld-coder.method">method</a> : method_id,
    <a href="#fld-coder.numinstreams">numInStreams</a> : int,
    <a href="#fld-coder.numoutstreams">numOutStreams</a> : int,
    <a href="#fld-coder.properties">properties</a> : Word8Vector.vector
  }
  type <a href="#type-bind_pair">bind_pair</a> = {
    <a href="#fld-bind_pair.inindex">inIndex</a> : int,
    <a href="#fld-bind_pair.outindex">outIndex</a> : int
  }
  type <a href="#type-folder">folder</a> = {
    <a href="#fld-folder.coders">coders</a> : coder list,
    <a href="#fld-folder.bindpairs">bindPairs</a> : bind_pair list,
    <a href="#fld-folder.packedstreamindices">packedStreamIndices</a> : int list,
    <a href="#fld-folder.unpacksizes">unpackSizes</a> : IntInf.int list,
    <a href="#fld-folder.unpackcrc">unpackCrc</a> : Word32.word option
  }
  datatype <a href="#type-entry_kind">entry_kind</a> =
      <a href="#con-file">File</a>
    | <a href="#con-directory">Directory</a>
    | <a href="#con-symlink">Symlink</a>
    | <a href="#con-antiitem">AntiItem</a>
  type <a href="#type-raw_file_info">raw_file_info</a> = {
    <a href="#fld-raw_file_info.name">name</a> : string,
    <a href="#fld-raw_file_info.kind">kind</a> : entry_kind,
    <a href="#fld-raw_file_info.hasstream">hasStream</a> : bool,
    <a href="#fld-raw_file_info.size">size</a> : IntInf.int,
    <a href="#fld-raw_file_info.crc32">crc32</a> : Word32.word option,
    <a href="#fld-raw_file_info.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-raw_file_info.atime">atime</a> : DateTime.instant option,
    <a href="#fld-raw_file_info.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-raw_file_info.winattrs">winAttrs</a> : Word32.word option,
    <a href="#fld-raw_file_info.posixmode">posixMode</a> : Word32.word option,
    <a href="#fld-raw_file_info.startpos">startPos</a> : IntInf.int option
  }
  type <a href="#type-raw_property">raw_property</a> = {
    <a href="#fld-raw_property.id">id</a> : Word8.word,
    <a href="#fld-raw_property.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-streams_info">streams_info</a> = {
    <a href="#fld-streams_info.packpos">packPos</a> : IntInf.int,
    <a href="#fld-streams_info.packsizes">packSizes</a> : IntInf.int list,
    <a href="#fld-streams_info.packcrcs">packCrcs</a> : Word32.word option list,
    <a href="#fld-streams_info.folders">folders</a> : folder list,
    <a href="#fld-streams_info.numunpackstreamsperfolder">numUnpackStreamsPerFolder</a> : int list,
    <a href="#fld-streams_info.substreamsizes">subStreamSizes</a> : IntInf.int list,
    <a href="#fld-streams_info.substreamcrcs">subStreamCrcs</a> : Word32.word option list
  }
  datatype <a href="#type-next_header">next_header</a> =
      <a href="#con-plainheader">PlainHeader</a> of {
        <a href="#fld-plainheader.archiveproperties">archiveProperties</a> : raw_property list,
        <a href="#fld-plainheader.additionalstreams">additionalStreams</a> : streams_info option,
        <a href="#fld-plainheader.mainstreams">mainStreams</a> : streams_info option,
        <a href="#fld-plainheader.files">files</a> : raw_file_info list,
        <a href="#fld-plainheader.unknownfileproperties">unknownFileProperties</a> : raw_property list
      }
    | <a href="#con-encodedheader">EncodedHeader</a> of streams_info
  val <a href="#val-methodtobytes">methodToBytes</a> : method_id -&gt; Word8Vector.vector
  val <a href="#val-methodfrombytes">methodFromBytes</a> : Word8Vector.vector -&gt; method_id
  val <a href="#val-methodname">methodName</a> : method_id -&gt; string
  val <a href="#val-encoderealu64">encodeRealU64</a> : IntInf.int -&gt; Word8Vector.vector
  val <a href="#val-decoderealu64">decodeRealU64</a> : Word8Vector.vector * int -&gt; IntInf.int * int
  val <a href="#val-encodesignatureheader">encodeSignatureHeader</a> : {
    <a href="#fld-encodesignatureheader.nextheaderoffset">nextHeaderOffset</a> : IntInf.int,
    <a href="#fld-encodesignatureheader.nextheadersize">nextHeaderSize</a> : IntInf.int,
    <a href="#fld-encodesignatureheader.nextheadercrc">nextHeaderCrc</a> : Word32.word
  } -&gt; Word8Vector.vector
  val <a href="#val-decodesignatureheader">decodeSignatureHeader</a> : Word8Vector.vector -&gt; signature_header
  val <a href="#val-validatefolderdag">validateFolderDag</a> : {<a href="#fld-validatefolderdag.folder">folder</a> : folder, <a href="#fld-validatefolderdag.maxcoders">maxCoders</a> : int} -&gt; {finalOutIndex : int, order : int list}
  val <a href="#val-folderfinalunpacksize">folderFinalUnpackSize</a> : folder -&gt; IntInf.int
  val <a href="#val-extractposixmode">extractPosixMode</a> : Word32.word -&gt; Word32.word option
  val <a href="#val-packwinandposixattrs">packWinAndPosixAttrs</a> : {<a href="#fld-packwinandposixattrs.winattrs">winAttrs</a> : Word32.word, <a href="#fld-packwinandposixattrs.posixmode">posixMode</a> : Word32.word option} -&gt; Word32.word
  val <a href="#val-decodenextheader">decodeNextHeader</a> : {
    <a href="#fld-decodenextheader.rawbytes">rawBytes</a> : Word8Vector.vector,
    <a href="#fld-decodenextheader.maxentries">maxEntries</a> : int option,
    <a href="#fld-decodenextheader.maxcodersperfolder">maxCodersPerFolder</a> : int
  } -&gt; next_header
  val <a href="#val-encodenextheader">encodeNextHeader</a> : next_header -&gt; Word8Vector.vector
  val <a href="#val-validatesafepath">validateSafePath</a> : string -&gt; path_check
  val <a href="#val-issaferelativesymlinktarget">isSafeRelativeSymlinkTarget</a> : {<a href="#fld-issaferelativesymlinktarget.entrypath">entryPath</a> : string, <a href="#fld-issaferelativesymlinktarget.linktarget">linkTarget</a> : string} -&gt; bool
end
</pre>

### <a name="type-path_issue"></a>`path_issue`

```sml
datatype path_issue = datatype ArchivePath.path_issue
```

Path-safety types shared with [`ArchivePath`](../../archive/str/ArchivePath.md).

### <a name="type-path_check"></a>`path_check`

```sml
datatype path_check = datatype ArchivePath.path_check
```

Result of validating and normalizing an archive member path.

### <a name="val-signaturemagic"></a>`signatureMagic`

```sml
val signatureMagic : Word8Vector.vector
```

6-byte 7z archive signature (`37 7A BC AF 27 1C`).

### <a name="type-signature_header"></a>`signature_header`

```sml
type signature_header = {
  majorVersion : int,
  minorVersion : int,
  startHeaderCrc : Word32.word,
  nextHeaderOffset : IntInf.int,
  nextHeaderSize : IntInf.int,
  nextHeaderCrc : Word32.word
}
```

32-byte 7z SignatureHeader.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signature_header.majorversion"></a>`majorVersion` | `int` |  |
| <a name="fld-signature_header.minorversion"></a>`minorVersion` | `int` |  |
| <a name="fld-signature_header.startheadercrc"></a>`startHeaderCrc` | `Word32.word` |  |
| <a name="fld-signature_header.nextheaderoffset"></a>`nextHeaderOffset` | `IntInf.int` |  |
| <a name="fld-signature_header.nextheadersize"></a>`nextHeaderSize` | `IntInf.int` |  |
| <a name="fld-signature_header.nextheadercrc"></a>`nextHeaderCrc` | `Word32.word` |  |

### <a name="type-method_id"></a>`method_id`

```sml
datatype method_id =
    Copy
  | Delta
  | Lzma
  | Lzma2
  | Ppmd
  | BcjX86
  | Bcj2
  | BcjPpc
  | BcjIa64
  | BcjArm
  | BcjArmThumb
  | BcjSparc
  | BcjArm64
  | BcjRiscV
  | Swap2
  | Swap4
  | Deflate
  | Deflate64
  | Bzip2
  | Zstd
  | Aes256Sha256
  | CustomMethod of Word8Vector.vector
```

Official 7z coder and filter method identifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-copy"></a>`Copy` |  | 00 |
| <a name="con-delta"></a>`Delta` |  | 03 |
| <a name="con-lzma"></a>`Lzma` |  | 03 01 01 |
| <a name="con-lzma2"></a>`Lzma2` |  | 21 |
| <a name="con-ppmd"></a>`Ppmd` |  | 03 04 01 |
| <a name="con-bcjx86"></a>`BcjX86` |  | 03 03 01 03 |
| <a name="con-bcj2"></a>`Bcj2` |  | 03 03 01 1B |
| <a name="con-bcjppc"></a>`BcjPpc` |  | 03 03 02 05 |
| <a name="con-bcjia64"></a>`BcjIa64` |  | 03 03 04 01 |
| <a name="con-bcjarm"></a>`BcjArm` |  | 03 03 05 01 |
| <a name="con-bcjarmthumb"></a>`BcjArmThumb` |  | 03 03 07 01 |
| <a name="con-bcjsparc"></a>`BcjSparc` |  | 03 03 08 05 |
| <a name="con-bcjarm64"></a>`BcjArm64` |  | 0A |
| <a name="con-bcjriscv"></a>`BcjRiscV` |  | 0B |
| <a name="con-swap2"></a>`Swap2` |  | 02 03 02 |
| <a name="con-swap4"></a>`Swap4` |  | 02 03 04 |
| <a name="con-deflate"></a>`Deflate` |  | 04 01 08 |
| <a name="con-deflate64"></a>`Deflate64` |  | 04 01 09 |
| <a name="con-bzip2"></a>`Bzip2` |  | 04 02 02 |
| <a name="con-zstd"></a>`Zstd` |  | 04 F7 11 01 |
| <a name="con-aes256sha256"></a>`Aes256Sha256` |  | 06 F1 07 01 |
| <a name="con-custommethod"></a>`CustomMethod` | `Word8Vector.vector` |  |

### <a name="type-coder"></a>`coder`

```sml
type coder = {
  method : method_id,
  numInStreams : int,
  numOutStreams : int,
  properties : Word8Vector.vector
}
```

One coder node inside a 7z Folder DAG.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coder.method"></a>`method` | `method_id` |  |
| <a name="fld-coder.numinstreams"></a>`numInStreams` | `int` |  |
| <a name="fld-coder.numoutstreams"></a>`numOutStreams` | `int` |  |
| <a name="fld-coder.properties"></a>`properties` | `Word8Vector.vector` |  |

### <a name="type-bind_pair"></a>`bind_pair`

```sml
type bind_pair = {
  inIndex : int,
  outIndex : int
}
```

One directed edge connecting `outIndex` of a coder to `inIndex` of another.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bind_pair.inindex"></a>`inIndex` | `int` |  |
| <a name="fld-bind_pair.outindex"></a>`outIndex` | `int` |  |

### <a name="type-folder"></a>`folder`

```sml
type folder = {
  coders : coder list,
  bindPairs : bind_pair list,
  packedStreamIndices : int list,
  unpackSizes : IntInf.int list,
  unpackCrc : Word32.word option
}
```

One 7z Folder (solid block) specifying its Coder DAG and unpacked sizes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-folder.coders"></a>`coders` | `coder list` |  |
| <a name="fld-folder.bindpairs"></a>`bindPairs` | `bind_pair list` |  |
| <a name="fld-folder.packedstreamindices"></a>`packedStreamIndices` | `int list` |  |
| <a name="fld-folder.unpacksizes"></a>`unpackSizes` | `IntInf.int list` |  |
| <a name="fld-folder.unpackcrc"></a>`unpackCrc` | `Word32.word option` |  |

### <a name="type-entry_kind"></a>`entry_kind`

```sml
datatype entry_kind =
    File
  | Directory
  | Symlink
  | AntiItem
```

Logical entry kind decoded from `kEmptyStream`, `kEmptyFile`, `kAnti`, and POSIX `S_IFLNK`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-file"></a>`File` |  |  |
| <a name="con-directory"></a>`Directory` |  |  |
| <a name="con-symlink"></a>`Symlink` |  |  |
| <a name="con-antiitem"></a>`AntiItem` |  |  |

### <a name="type-raw_file_info"></a>`raw_file_info`

```sml
type raw_file_info = {
  name : string,
  kind : entry_kind,
  hasStream : bool,
  size : IntInf.int,
  crc32 : Word32.word option,
  ctime : DateTime.instant option,
  atime : DateTime.instant option,
  mtime : DateTime.instant option,
  winAttrs : Word32.word option,
  posixMode : Word32.word option,
  startPos : IntInf.int option
}
```

Parsed raw 7z `FilesInfo` record for one archive member.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_file_info.name"></a>`name` | `string` |  |
| <a name="fld-raw_file_info.kind"></a>`kind` | `entry_kind` |  |
| <a name="fld-raw_file_info.hasstream"></a>`hasStream` | `bool` |  |
| <a name="fld-raw_file_info.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-raw_file_info.crc32"></a>`crc32` | `Word32.word option` |  |
| <a name="fld-raw_file_info.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-raw_file_info.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-raw_file_info.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-raw_file_info.winattrs"></a>`winAttrs` | `Word32.word option` |  |
| <a name="fld-raw_file_info.posixmode"></a>`posixMode` | `Word32.word option` |  |
| <a name="fld-raw_file_info.startpos"></a>`startPos` | `IntInf.int option` |  |

### <a name="type-raw_property"></a>`raw_property`

```sml
type raw_property = {
  id : Word8.word,
  data : Word8Vector.vector
}
```

Opaque archive or file property preserved across edits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_property.id"></a>`id` | `Word8.word` |  |
| <a name="fld-raw_property.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-streams_info"></a>`streams_info`

```sml
type streams_info = {
  packPos : IntInf.int,
  packSizes : IntInf.int list,
  packCrcs : Word32.word option list,
  folders : folder list,
  numUnpackStreamsPerFolder : int list,
  subStreamSizes : IntInf.int list,
  subStreamCrcs : Word32.word option list
}
```

Parsed `StreamsInfo` section (`PackInfo`, `UnpackInfo`, `SubStreamsInfo`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streams_info.packpos"></a>`packPos` | `IntInf.int` |  |
| <a name="fld-streams_info.packsizes"></a>`packSizes` | `IntInf.int list` |  |
| <a name="fld-streams_info.packcrcs"></a>`packCrcs` | `Word32.word option list` |  |
| <a name="fld-streams_info.folders"></a>`folders` | `folder list` |  |
| <a name="fld-streams_info.numunpackstreamsperfolder"></a>`numUnpackStreamsPerFolder` | `int list` |  |
| <a name="fld-streams_info.substreamsizes"></a>`subStreamSizes` | `IntInf.int list` |  |
| <a name="fld-streams_info.substreamcrcs"></a>`subStreamCrcs` | `Word32.word option list` |  |

### <a name="type-next_header"></a>`next_header`

```sml
datatype next_header =
    PlainHeader of {
      archiveProperties : raw_property list,
      additionalStreams : streams_info option,
      mainStreams : streams_info option,
      files : raw_file_info list,
      unknownFileProperties : raw_property list
    }
  | EncodedHeader of streams_info
```

Top-level decoded NextHeader: either plaintext `Header` (`0x01`) or [`EncodedHeader`](#con-encodedheader) (`0x17`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plainheader"></a>`PlainHeader` | `{ archiveProperties : raw_property list, additionalStreams : streams_info option, mainStreams : streams_info option, files : raw_file_info list, unknownFileProperties : raw_property list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-plainheader.archiveproperties"></a>`archiveProperties` | `raw_property list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-plainheader.additionalstreams"></a>`additionalStreams` | `streams_info option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-plainheader.mainstreams"></a>`mainStreams` | `streams_info option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-plainheader.files"></a>`files` | `raw_file_info list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-plainheader.unknownfileproperties"></a>`unknownFileProperties` | `raw_property list` |  |
| <a name="con-encodedheader"></a>`EncodedHeader` | `streams_info` |  |

## Method ID, SignatureHeader &amp; REAL\_UINT64 Codecs

### <a name="val-methodtobytes"></a>`methodToBytes`

```sml
val methodToBytes : method_id -> Word8Vector.vector
```

`methodToBytes m` returns the canonical raw 7z method ID bytes (1..15 bytes).

**Example** `methodToBytes Lzma2 = Word8Vector.fromList [0wx21]`

### <a name="val-methodfrombytes"></a>`methodFromBytes`

```sml
val methodFromBytes : Word8Vector.vector -> method_id
```

`methodFromBytes v` decodes raw 7z method ID bytes into [`method_id`](#type-method_id).

**Example** `methodFromBytes (Word8Vector.fromList [0wx03, 0wx01, 0wx01]) = Lzma`

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : method_id -> string
```

`methodName m` returns a human-readable method label matching `7z l -slt`.

### <a name="val-encoderealu64"></a>`encodeRealU64`

```sml
val encodeRealU64 : IntInf.int -> Word8Vector.vector
```

`encodeRealU64 n` encodes unsigned 64-bit integer `n` in 7z variable-length `REAL_UINT64` format.

**Example** `decodeRealU64 (encodeRealU64 (IntInf.fromInt 1000000), 0) = (IntInf.fromInt 1000000, 3)`

### <a name="val-decoderealu64"></a>`decodeRealU64`

```sml
val decodeRealU64 : Word8Vector.vector * int -> IntInf.int * int
```

`decodeRealU64 (v, off)` decodes one `REAL_UINT64` starting at `off`, returning `(value, nextOffset)`.

### <a name="val-encodesignatureheader"></a>`encodeSignatureHeader`

```sml
val encodeSignatureHeader : {
  nextHeaderOffset : IntInf.int,
  nextHeaderSize : IntInf.int,
  nextHeaderCrc : Word32.word
} -> Word8Vector.vector
```

`encodeSignatureHeader hdr` serializes a 32-byte 7z SignatureHeader, computing `startHeaderCrc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodesignatureheader.nextheaderoffset"></a>`nextHeaderOffset` | `IntInf.int` |  |
| <a name="fld-encodesignatureheader.nextheadersize"></a>`nextHeaderSize` | `IntInf.int` |  |
| <a name="fld-encodesignatureheader.nextheadercrc"></a>`nextHeaderCrc` | `Word32.word` |  |

### <a name="val-decodesignatureheader"></a>`decodeSignatureHeader`

```sml
val decodeSignatureHeader : Word8Vector.vector -> signature_header
```

`decodeSignatureHeader v` parses and CRC-verifies a 32-byte 7z SignatureHeader.

### <a name="val-validatefolderdag"></a>`validateFolderDag`

```sml
val validateFolderDag : {folder : folder, maxCoders : int} -> {finalOutIndex : int, order : int list}
```

`validateFolderDag {folder, maxCoders}` validates a Folder's Coder DAG (acyclic, valid indices, single final output).

Returns the final output stream index and topological coder execution order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatefolderdag.folder"></a>`folder` | `folder` |  |
| <a name="fld-validatefolderdag.maxcoders"></a>`maxCoders` | `int` |  |

### <a name="val-folderfinalunpacksize"></a>`folderFinalUnpackSize`

```sml
val folderFinalUnpackSize : folder -> IntInf.int
```

`folderFinalUnpackSize f` returns the final unpacked byte size of `f` (the unbound output stream's size).

### <a name="val-extractposixmode"></a>`extractPosixMode`

```sml
val extractPosixMode : Word32.word -> Word32.word option
```

`extractPosixMode winAttrs` extracts POSIX `st_mode` when the 7-Zip `0x8000` Unix flag bit is set.

### <a name="val-packwinandposixattrs"></a>`packWinAndPosixAttrs`

```sml
val packWinAndPosixAttrs : {winAttrs : Word32.word, posixMode : Word32.word option} -> Word32.word
```

`packWinAndPosixAttrs {winAttrs, posixMode}` combines Windows attributes with optional POSIX `st_mode` (`0x8000` bit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packwinandposixattrs.winattrs"></a>`winAttrs` | `Word32.word` |  |
| <a name="fld-packwinandposixattrs.posixmode"></a>`posixMode` | `Word32.word option` |  |

### <a name="val-decodenextheader"></a>`decodeNextHeader`

```sml
val decodeNextHeader : {
  rawBytes : Word8Vector.vector,
  maxEntries : int option,
  maxCodersPerFolder : int
} -> next_header
```

`decodeNextHeader {rawBytes, maxEntries, maxCodersPerFolder}` parses a `kHeader` (`0x01`) or `kEncodedHeader` (`0x17`) byte buffer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodenextheader.rawbytes"></a>`rawBytes` | `Word8Vector.vector` |  |
| <a name="fld-decodenextheader.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-decodenextheader.maxcodersperfolder"></a>`maxCodersPerFolder` | `int` |  |

### <a name="val-encodenextheader"></a>`encodeNextHeader`

```sml
val encodeNextHeader : next_header -> Word8Vector.vector
```

`encodeNextHeader nh` serializes a [`PlainHeader`](#con-plainheader) or [`EncodedHeader`](#con-encodedheader) into wire bytes.

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` validates and normalizes a 7z member path via [`ArchivePath.validateSafePath`](../../archive/sig/ARCHIVE_PATH.md#val-validatesafepath).

### <a name="val-issaferelativesymlinktarget"></a>`isSafeRelativeSymlinkTarget`

```sml
val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
```

`isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via [`ArchivePath`](../../archive/str/ArchivePath.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issaferelativesymlinktarget.entrypath"></a>`entryPath` | `string` |  |
| <a name="fld-issaferelativesymlinktarget.linktarget"></a>`linkTarget` | `string` |  |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_format\_sig.sml; do not edit.</sub>
