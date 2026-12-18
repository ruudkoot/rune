# signature ARJ_FORMAT

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ARJ_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_format\_sig.sml](../../../../lib/arj/arj_format_sig.sml) |

## Synopsis

```sml
signature ARJ_FORMAT
structure ArjFormat :> ARJ_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjFormat`](../str/ArjFormat.md) | ARJ wire-format types, main/local header codecs, extended header sub-blocks, DOS/Unix timestamp dispatch via `ArchiveTime`, and path hygiene via `ArchivePath`. | [lib/arj/arj\_format.sml](../../../../lib/arj/arj_format.sml) |

ARJ wire-format types, main/local header codecs, extended header sub-blocks
(`'U'` UNIX special, `'O'`/`'o'` owner, `'E'` OS/2 EA, lossless [`ExtUnknown`](#con-extunknown)),
DOS/Unix timestamp dispatch via [`ArchiveTime`](../../archive/str/ArchiveTime.md), and path safety via [`ArchivePath`](../../archive/str/ArchivePath.md).

## Contents

[Method, OS, File Type &amp; Timestamp Codecs](#method-os-file-type--timestamp-codecs)

## Interface

<pre>
signature ARJ_FORMAT =
sig
  datatype <a href="#type-path_issue">path_issue</a> = datatype ArchivePath.path_issue
  datatype <a href="#type-path_check">path_check</a> = datatype ArchivePath.path_check
  val <a href="#val-headerid">headerId</a> : int
  val <a href="#val-minfirstheadersize">minFirstHeaderSize</a> : int
  val <a href="#val-extendedmainfirstheadersize">extendedMainFirstHeaderSize</a> : int
  val <a href="#val-r9localfirstheadersize">r9LocalFirstHeaderSize</a> : int
  val <a href="#val-maxbasicheadersize">maxBasicHeaderSize</a> : int
  datatype <a href="#type-method">method</a> =
      <a href="#con-store">Store</a>
    | <a href="#con-compressedmost">CompressedMost</a>
    | <a href="#con-compressed">Compressed</a>
    | <a href="#con-compressedfaster">CompressedFaster</a>
    | <a href="#con-compressedfastest">CompressedFastest</a>
    | <a href="#con-nodatanocrc">NoDataNoCrc</a>
    | <a href="#con-nodata">NoData</a>
    | <a href="#con-unknownmethod">UnknownMethod</a> of int
  datatype <a href="#type-file_type">file_type</a> =
      <a href="#con-binary">Binary</a>
    | <a href="#con-text">Text</a>
    | <a href="#con-commentheader">CommentHeader</a>
    | <a href="#con-directory">Directory</a>
    | <a href="#con-volumelabel">VolumeLabel</a>
    | <a href="#con-chapterlabel">ChapterLabel</a>
    | <a href="#con-unixspecial">UnixSpecial</a>
    | <a href="#con-otherfiletype">OtherFileType</a> of int
  datatype <a href="#type-host_os">host_os</a> =
      <a href="#con-dos">Dos</a>
    | <a href="#con-primos">Primos</a>
    | <a href="#con-unix">Unix</a>
    | <a href="#con-amiga">Amiga</a>
    | <a href="#con-macos">MacOs</a>
    | <a href="#con-os2">Os2</a>
    | <a href="#con-applegs">AppleGs</a>
    | <a href="#con-atarist">AtariSt</a>
    | <a href="#con-next">NeXt</a>
    | <a href="#con-vms">Vms</a>
    | <a href="#con-win95">Win95</a>
    | <a href="#con-win32">Win32</a>
    | <a href="#con-otheros">OtherOs</a> of int
  datatype <a href="#type-encryption">encryption</a> =
      <a href="#con-noencryption">NoEncryption</a>
    | <a href="#con-standardgarble">StandardGarble</a>
    | <a href="#con-gost256">Gost256</a>
    | <a href="#con-gost256long">Gost256Long</a>
    | <a href="#con-gost40">Gost40</a>
    | <a href="#con-unknownencryption">UnknownEncryption</a> of int
  type <a href="#type-main_flags">main_flags</a> = {
    <a href="#fld-main_flags.raw">raw</a> : Word8.word,
    <a href="#fld-main_flags.garbled">garbled</a> : bool,
    <a href="#fld-main_flags.oldsecured">oldSecured</a> : bool,
    <a href="#fld-main_flags.ansicodepage">ansiCodepage</a> : bool,
    <a href="#fld-main_flags.volume">volume</a> : bool,
    <a href="#fld-main_flags.arjprotect">arjProtect</a> : bool,
    <a href="#fld-main_flags.pathsym">pathSym</a> : bool,
    <a href="#fld-main_flags.backup">backup</a> : bool,
    <a href="#fld-main_flags.secured">secured</a> : bool,
    <a href="#fld-main_flags.dualname">dualName</a> : bool
  }
  type <a href="#type-local_flags">local_flags</a> = {
    <a href="#fld-local_flags.raw">raw</a> : Word8.word,
    <a href="#fld-local_flags.garbled">garbled</a> : bool,
    <a href="#fld-local_flags.volume">volume</a> : bool,
    <a href="#fld-local_flags.extfile">extFile</a> : bool,
    <a href="#fld-local_flags.pathsym">pathSym</a> : bool,
    <a href="#fld-local_flags.backup">backup</a> : bool,
    <a href="#fld-local_flags.dualname">dualName</a> : bool
  }
  datatype <a href="#type-ux_special">ux_special</a> =
      <a href="#con-uxfifo">UxFifo</a>
    | <a href="#con-uxhardlink">UxHardlink</a> of string
    | <a href="#con-uxsymlink">UxSymlink</a> of string
    | <a href="#con-uxblockdev">UxBlockDev</a> of Word8Vector.vector
    | <a href="#con-uxchardev">UxCharDev</a> of Word8Vector.vector
    | <a href="#con-uxunknown">UxUnknown</a> of {<a href="#fld-uxunknown.id">id</a> : int, <a href="#fld-uxunknown.data">data</a> : Word8Vector.vector}
  datatype <a href="#type-ext_header">ext_header</a> =
      <a href="#con-extunixspecial">ExtUnixSpecial</a> of ux_special
    | <a href="#con-extownername">ExtOwnerName</a> of {<a href="#fld-extownername.user">user</a> : string, <a href="#fld-extownername.group">group</a> : string option}
    | <a href="#con-extownernumeric">ExtOwnerNumeric</a> of {<a href="#fld-extownernumeric.uid">uid</a> : Word32.word, <a href="#fld-extownernumeric.gid">gid</a> : Word32.word}
    | <a href="#con-extos2ea">ExtOs2Ea</a> of {<a href="#fld-extos2ea.method">method</a> : int, <a href="#fld-extos2ea.uncompressedsize">uncompressedSize</a> : int, <a href="#fld-extos2ea.data">data</a> : Word8Vector.vector}
    | <a href="#con-extunknown">ExtUnknown</a> of {<a href="#fld-extunknown.id">id</a> : Word8.word, <a href="#fld-extunknown.data">data</a> : Word8Vector.vector}
  type <a href="#type-main_header">main_header</a> = {
    <a href="#fld-main_header.firstheadersize">firstHeaderSize</a> : int,
    <a href="#fld-main_header.archiverver">archiverVer</a> : int,
    <a href="#fld-main_header.minvertoextract">minVerToExtract</a> : int,
    <a href="#fld-main_header.hostos">hostOs</a> : host_os,
    <a href="#fld-main_header.flags">flags</a> : main_flags,
    <a href="#fld-main_header.securityver">securityVer</a> : int,
    <a href="#fld-main_header.reserved">reserved</a> : Word8.word,
    <a href="#fld-main_header.rawcreatedtime">rawCreatedTime</a> : Word32.word,
    <a href="#fld-main_header.rawmodifiedtime">rawModifiedTime</a> : Word32.word,
    <a href="#fld-main_header.createddos">createdDos</a> : DateTime.plain option,
    <a href="#fld-main_header.createdutc">createdUtc</a> : DateTime.instant option,
    <a href="#fld-main_header.modifieddos">modifiedDos</a> : DateTime.plain option,
    <a href="#fld-main_header.modifiedutc">modifiedUtc</a> : DateTime.instant option,
    <a href="#fld-main_header.archivesize">archiveSize</a> : IntInf.int,
    <a href="#fld-main_header.securityenvelopepos">securityEnvelopePos</a> : IntInf.int,
    <a href="#fld-main_header.filespecpos">filespecPos</a> : int,
    <a href="#fld-main_header.securityenvelopelen">securityEnvelopeLen</a> : int,
    <a href="#fld-main_header.encryption">encryption</a> : encryption,
    <a href="#fld-main_header.lastchapter">lastChapter</a> : int,
    <a href="#fld-main_header.protectionfactor">protectionFactor</a> : int,
    <a href="#fld-main_header.flags2">flags2</a> : Word8.word,
    <a href="#fld-main_header.rawextradata">rawExtraData</a> : Word8Vector.vector,
    <a href="#fld-main_header.archivename">archiveName</a> : string,
    <a href="#fld-main_header.rawarchivename">rawArchiveName</a> : Word8Vector.vector,
    <a href="#fld-main_header.comment">comment</a> : string,
    <a href="#fld-main_header.rawcomment">rawComment</a> : Word8Vector.vector,
    <a href="#fld-main_header.headercrc32">headerCrc32</a> : Word32.word,
    <a href="#fld-main_header.extendedheaders">extendedHeaders</a> : ext_header list
  }
  type <a href="#type-local_header">local_header</a> = {
    <a href="#fld-local_header.firstheadersize">firstHeaderSize</a> : int,
    <a href="#fld-local_header.archiverver">archiverVer</a> : int,
    <a href="#fld-local_header.minvertoextract">minVerToExtract</a> : int,
    <a href="#fld-local_header.hostos">hostOs</a> : host_os,
    <a href="#fld-local_header.flags">flags</a> : local_flags,
    <a href="#fld-local_header.method">method</a> : method,
    <a href="#fld-local_header.filetype">fileType</a> : file_type,
    <a href="#fld-local_header.passwordmodifier">passwordModifier</a> : Word8.word,
    <a href="#fld-local_header.rawmtime">rawMtime</a> : Word32.word,
    <a href="#fld-local_header.mtimedos">mtimeDos</a> : DateTime.plain option,
    <a href="#fld-local_header.mtimeutc">mtimeUtc</a> : DateTime.instant option,
    <a href="#fld-local_header.atimedos">atimeDos</a> : DateTime.plain option,
    <a href="#fld-local_header.atimeutc">atimeUtc</a> : DateTime.instant option,
    <a href="#fld-local_header.ctimedos">ctimeDos</a> : DateTime.plain option,
    <a href="#fld-local_header.ctimeutc">ctimeUtc</a> : DateTime.instant option,
    <a href="#fld-local_header.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-local_header.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-local_header.crc32">crc32</a> : Word32.word,
    <a href="#fld-local_header.filespecpos">filespecPos</a> : int,
    <a href="#fld-local_header.filemode">fileMode</a> : Word32.word,
    <a href="#fld-local_header.firstchapter">firstChapter</a> : int,
    <a href="#fld-local_header.lastchapter">lastChapter</a> : int,
    <a href="#fld-local_header.extfilepos">extFilePos</a> : IntInf.int,
    <a href="#fld-local_header.origsizefull">origSizeFull</a> : IntInf.int option,
    <a href="#fld-local_header.rawextradata">rawExtraData</a> : Word8Vector.vector,
    <a href="#fld-local_header.name">name</a> : string,
    <a href="#fld-local_header.rawname">rawName</a> : Word8Vector.vector,
    <a href="#fld-local_header.altname">altName</a> : string option,
    <a href="#fld-local_header.comment">comment</a> : string,
    <a href="#fld-local_header.rawcomment">rawComment</a> : Word8Vector.vector,
    <a href="#fld-local_header.headercrc32">headerCrc32</a> : Word32.word,
    <a href="#fld-local_header.extendedheaders">extendedHeaders</a> : ext_header list
  }
  val <a href="#val-methodtocode">methodToCode</a> : method -&gt; int
  val <a href="#val-methodfromcode">methodFromCode</a> : int -&gt; method
  val <a href="#val-methodname">methodName</a> : method -&gt; string
  val <a href="#val-filetypetocode">fileTypeToCode</a> : file_type -&gt; int
  val <a href="#val-filetypefromcode">fileTypeFromCode</a> : int -&gt; file_type
  val <a href="#val-hostostocode">hostOsToCode</a> : host_os -&gt; int
  val <a href="#val-hostosfromcode">hostOsFromCode</a> : int -&gt; host_os
  val <a href="#val-hostosname">hostOsName</a> : host_os -&gt; string
  val <a href="#val-usesunixtimestamps">usesUnixTimestamps</a> : {<a href="#fld-usesunixtimestamps.hostos">hostOs</a> : host_os, <a href="#fld-usesunixtimestamps.archiverver">archiverVer</a> : int} -&gt; bool
  val <a href="#val-encryptiontocode">encryptionToCode</a> : encryption -&gt; int
  val <a href="#val-encryptionfromcode">encryptionFromCode</a> : int -&gt; encryption
  val <a href="#val-parsemainflags">parseMainFlags</a> : {<a href="#fld-parsemainflags.raw">raw</a> : Word8.word, <a href="#fld-parsemainflags.archiverver">archiverVer</a> : int} -&gt; main_flags
  val <a href="#val-parselocalflags">parseLocalFlags</a> : Word8.word -&gt; local_flags
  val <a href="#val-encodeextheader">encodeExtHeader</a> : ext_header -&gt; Word8.word * Word8Vector.vector
  val <a href="#val-decodeextheader">decodeExtHeader</a> : Word8.word * Word8Vector.vector -&gt; ext_header
  val <a href="#val-encodemainheader">encodeMainHeader</a> : {<a href="#fld-encodemainheader.header">header</a> : main_header, <a href="#fld-encodemainheader.encoding">encoding</a> : Encoding.scheme} -&gt; Word8Vector.vector
  val <a href="#val-encodelocalheader">encodeLocalHeader</a> : {<a href="#fld-encodelocalheader.header">header</a> : local_header, <a href="#fld-encodelocalheader.encoding">encoding</a> : Encoding.scheme} -&gt; Word8Vector.vector
  val <a href="#val-parsemainheaderbasic">parseMainHeaderBasic</a> : {
    <a href="#fld-parsemainheaderbasic.basicbytes">basicBytes</a> : Word8Vector.vector,
    <a href="#fld-parsemainheaderbasic.headercrc32">headerCrc32</a> : Word32.word,
    <a href="#fld-parsemainheaderbasic.extendedheaders">extendedHeaders</a> : ext_header list,
    <a href="#fld-parsemainheaderbasic.encodingoverride">encodingOverride</a> : Encoding.scheme option,
    <a href="#fld-parsemainheaderbasic.texterrormode">textErrorMode</a> : Encoding.error_mode
  } -&gt; main_header
  val <a href="#val-parselocalheaderbasic">parseLocalHeaderBasic</a> : {
    <a href="#fld-parselocalheaderbasic.basicbytes">basicBytes</a> : Word8Vector.vector,
    <a href="#fld-parselocalheaderbasic.headercrc32">headerCrc32</a> : Word32.word,
    <a href="#fld-parselocalheaderbasic.extendedheaders">extendedHeaders</a> : ext_header list,
    <a href="#fld-parselocalheaderbasic.mainansicodepage">mainAnsiCodepage</a> : bool,
    <a href="#fld-parselocalheaderbasic.maindualname">mainDualName</a> : bool,
    <a href="#fld-parselocalheaderbasic.encodingoverride">encodingOverride</a> : Encoding.scheme option,
    <a href="#fld-parselocalheaderbasic.texterrormode">textErrorMode</a> : Encoding.error_mode
  } -&gt; local_header
  val <a href="#val-endofarchivemarker">endOfArchiveMarker</a> : Word8Vector.vector
  val <a href="#val-validatesafepath">validateSafePath</a> : string -&gt; path_check
  val <a href="#val-issaferelativesymlinktarget">isSafeRelativeSymlinkTarget</a> : {<a href="#fld-issaferelativesymlinktarget.entrypath">entryPath</a> : string, <a href="#fld-issaferelativesymlinktarget.linktarget">linkTarget</a> : string} -&gt; bool
end
</pre>

### <a name="type-path_issue"></a>`path_issue`

```sml
datatype path_issue = datatype ArchivePath.path_issue
```

Path-safety violation reasons shared with [`ArchivePath`](../../archive/str/ArchivePath.md).

### <a name="type-path_check"></a>`path_check`

```sml
datatype path_check = datatype ArchivePath.path_check
```

Result of validating and normalizing an archive member path.

### <a name="val-headerid"></a>`headerId`

```sml
val headerId : int
```

ARJ header signature `0xEA60` (`0x60 0xEA` little-endian).

### <a name="val-minfirstheadersize"></a>`minFirstHeaderSize`

```sml
val minFirstHeaderSize : int
```

Minimum valid `first_hdr_size` (`30` bytes).

### <a name="val-extendedmainfirstheadersize"></a>`extendedMainFirstHeaderSize`

```sml
val extendedMainFirstHeaderSize : int
```

Extended main header `first_hdr_size` (`34` bytes, ARJ 2.62+/3.x).

### <a name="val-r9localfirstheadersize"></a>`r9LocalFirstHeaderSize`

```sml
val r9LocalFirstHeaderSize : int
```

Extended local header `first_hdr_size` (`46` bytes, `R9_HDR_SIZE` with atime/ctime).

### <a name="val-maxbasicheadersize"></a>`maxBasicHeaderSize`

```sml
val maxBasicHeaderSize : int
```

Maximum valid `basic_hdr_size` (`2600` bytes per ARJTECH.DOC).

### <a name="type-method"></a>`method`

```sml
datatype method =
    Store
  | CompressedMost
  | Compressed
  | CompressedFaster
  | CompressedFastest
  | NoDataNoCrc
  | NoData
  | UnknownMethod of int
```

ARJ compression method identifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-store"></a>`Store` |  | Method 0: stored uncompressed |
| <a name="con-compressedmost"></a>`CompressedMost` |  | Method 1: LZSS + 3-tree Huffman, best |
| <a name="con-compressed"></a>`Compressed` |  | Method 2: LZSS + 3-tree Huffman, normal |
| <a name="con-compressedfaster"></a>`CompressedFaster` |  | Method 3: LZSS + 3-tree Huffman, faster |
| <a name="con-compressedfastest"></a>`CompressedFastest` |  | Method 4: fast LZSS without Huffman |
| <a name="con-nodatanocrc"></a>`NoDataNoCrc` |  | Method 8: hollow metadata-only entry |
| <a name="con-nodata"></a>`NoData` |  | Method 9: hollow CRC-only entry |
| <a name="con-unknownmethod"></a>`UnknownMethod` | `int` |  |

### <a name="type-file_type"></a>`file_type`

```sml
datatype file_type =
    Binary
  | Text
  | CommentHeader
  | Directory
  | VolumeLabel
  | ChapterLabel
  | UnixSpecial
  | OtherFileType of int
```

ARJ file type identifiers (`header[10]`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-binary"></a>`Binary` |  | 0: binary regular file |
| <a name="con-text"></a>`Text` |  | 1: 7-bit text file with line-ending conversion |
| <a name="con-commentheader"></a>`CommentHeader` |  | 2: archive main header |
| <a name="con-directory"></a>`Directory` |  | 3: directory entry |
| <a name="con-volumelabel"></a>`VolumeLabel` |  | 4: disk volume label |
| <a name="con-chapterlabel"></a>`ChapterLabel` |  | 5: ARJ 2.50+ chapter marker (`<<<NNN>>>`) |
| <a name="con-unixspecial"></a>`UnixSpecial` |  | 6: ARJ 2.77+ UNIX special file (`'U'` ext header) |
| <a name="con-otherfiletype"></a>`OtherFileType` | `int` |  |

### <a name="type-host_os"></a>`host_os`

```sml
datatype host_os =
    Dos
  | Primos
  | Unix
  | Amiga
  | MacOs
  | Os2
  | AppleGs
  | AtariSt
  | NeXt
  | Vms
  | Win95
  | Win32
  | OtherOs of int
```

ARJ host operating system identifiers (`header[7]`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dos"></a>`Dos` |  | 0: MS-DOS |
| <a name="con-primos"></a>`Primos` |  | 1: PRIMOS |
| <a name="con-unix"></a>`Unix` |  | 2: UNIX |
| <a name="con-amiga"></a>`Amiga` |  | 3: Amiga |
| <a name="con-macos"></a>`MacOs` |  | 4: Classic Mac OS |
| <a name="con-os2"></a>`Os2` |  | 5: OS/2 |
| <a name="con-applegs"></a>`AppleGs` |  | 6: Apple IIGS |
| <a name="con-atarist"></a>`AtariSt` |  | 7: Atari ST |
| <a name="con-next"></a>`NeXt` |  | 8: NeXTSTEP |
| <a name="con-vms"></a>`Vms` |  | 9: VAX/VMS |
| <a name="con-win95"></a>`Win95` |  | 10: Windows 95/98 |
| <a name="con-win32"></a>`Win32` |  | 11: Windows NT/Win32 |
| <a name="con-otheros"></a>`OtherOs` | `int` |  |

### <a name="type-encryption"></a>`encryption`

```sml
datatype encryption =
    NoEncryption
  | StandardGarble
  | Gost256
  | Gost256Long
  | Gost40
  | UnknownEncryption of int
```

ARJ encryption version recorded in the Main Header when `GARBLED_FLAG` is set.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noencryption"></a>`NoEncryption` |  |  |
| <a name="con-standardgarble"></a>`StandardGarble` |  | ENCRYPT\_OLD = 0 or ENCRYPT\_STD = 1 |
| <a name="con-gost256"></a>`Gost256` |  | ENCRYPT\_GOST256 = 2 (ARJ 2.55+ ARJCRYPT) |
| <a name="con-gost256long"></a>`Gost256Long` |  | ENCRYPT\_GOST256L = 3 (ARJ 2.62d+ 64-byte pw) |
| <a name="con-gost40"></a>`Gost40` |  | ENCRYPT\_GOST40 = 4 (ARJ 2.61+ -hg!) |
| <a name="con-unknownencryption"></a>`UnknownEncryption` | `int` |  |

### <a name="type-main_flags"></a>`main_flags`

```sml
type main_flags = {
  raw : Word8.word,
  garbled : bool,
  oldSecured : bool,
  ansiCodepage : bool,
  volume : bool,
  arjProtect : bool,
  pathSym : bool,
  backup : bool,
  secured : bool,
  dualName : bool
}
```

Decoded Main Archive Header flags (`header[8]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-main_flags.raw"></a>`raw` | `Word8.word` |  |
| <a name="fld-main_flags.garbled"></a>`garbled` | `bool` |  |
| <a name="fld-main_flags.oldsecured"></a>`oldSecured` | `bool` |  |
| <a name="fld-main_flags.ansicodepage"></a>`ansiCodepage` | `bool` |  |
| <a name="fld-main_flags.volume"></a>`volume` | `bool` |  |
| <a name="fld-main_flags.arjprotect"></a>`arjProtect` | `bool` |  |
| <a name="fld-main_flags.pathsym"></a>`pathSym` | `bool` |  |
| <a name="fld-main_flags.backup"></a>`backup` | `bool` |  |
| <a name="fld-main_flags.secured"></a>`secured` | `bool` |  |
| <a name="fld-main_flags.dualname"></a>`dualName` | `bool` |  |

### <a name="type-local_flags"></a>`local_flags`

```sml
type local_flags = {
  raw : Word8.word,
  garbled : bool,
  volume : bool,
  extFile : bool,
  pathSym : bool,
  backup : bool,
  dualName : bool
}
```

Decoded Local File Header flags (`header[8]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_flags.raw"></a>`raw` | `Word8.word` |  |
| <a name="fld-local_flags.garbled"></a>`garbled` | `bool` |  |
| <a name="fld-local_flags.volume"></a>`volume` | `bool` |  |
| <a name="fld-local_flags.extfile"></a>`extFile` | `bool` |  |
| <a name="fld-local_flags.pathsym"></a>`pathSym` | `bool` |  |
| <a name="fld-local_flags.backup"></a>`backup` | `bool` |  |
| <a name="fld-local_flags.dualname"></a>`dualName` | `bool` |  |

### <a name="type-ux_special"></a>`ux_special`

```sml
datatype ux_special =
    UxFifo
  | UxHardlink of string
  | UxSymlink of string
  | UxBlockDev of Word8Vector.vector
  | UxCharDev of Word8Vector.vector
  | UxUnknown of {id : int, data : Word8Vector.vector}
```

Decoded ARJ `'U'` UNIX special file extended header (matching ARJ uxspec).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uxfifo"></a>`UxFifo` |  |  |
| <a name="con-uxhardlink"></a>`UxHardlink` | `string` |  |
| <a name="con-uxsymlink"></a>`UxSymlink` | `string` |  |
| <a name="con-uxblockdev"></a>`UxBlockDev` | `Word8Vector.vector` |  |
| <a name="con-uxchardev"></a>`UxCharDev` | `Word8Vector.vector` |  |
| <a name="con-uxunknown"></a>`UxUnknown` | `{id : int, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uxunknown.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uxunknown.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-ext_header"></a>`ext_header`

```sml
datatype ext_header =
    ExtUnixSpecial of ux_special
  | ExtOwnerName of {user : string, group : string option}
  | ExtOwnerNumeric of {uid : Word32.word, gid : Word32.word}
  | ExtOs2Ea of {method : int, uncompressedSize : int, data : Word8Vector.vector}
  | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}
```

Decoded ARJ extended header sub-block.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extunixspecial"></a>`ExtUnixSpecial` | `ux_special` |  |
| <a name="con-extownername"></a>`ExtOwnerName` | `{user : string, group : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extownername.user"></a>`user` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extownername.group"></a>`group` | `string option` |  |
| <a name="con-extownernumeric"></a>`ExtOwnerNumeric` | `{uid : Word32.word, gid : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extownernumeric.uid"></a>`uid` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extownernumeric.gid"></a>`gid` | `Word32.word` |  |
| <a name="con-extos2ea"></a>`ExtOs2Ea` | `{method : int, uncompressedSize : int, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extos2ea.method"></a>`method` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extos2ea.uncompressedsize"></a>`uncompressedSize` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extos2ea.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-extunknown"></a>`ExtUnknown` | `{id : Word8.word, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunknown.id"></a>`id` | `Word8.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunknown.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-main_header"></a>`main_header`

```sml
type main_header = {
  firstHeaderSize : int,
  archiverVer : int,
  minVerToExtract : int,
  hostOs : host_os,
  flags : main_flags,
  securityVer : int,
  reserved : Word8.word,
  rawCreatedTime : Word32.word,
  rawModifiedTime : Word32.word,
  createdDos : DateTime.plain option,
  createdUtc : DateTime.instant option,
  modifiedDos : DateTime.plain option,
  modifiedUtc : DateTime.instant option,
  archiveSize : IntInf.int,
  securityEnvelopePos : IntInf.int,
  filespecPos : int,
  securityEnvelopeLen : int,
  encryption : encryption,
  lastChapter : int,
  protectionFactor : int,
  flags2 : Word8.word,
  rawExtraData : Word8Vector.vector,
  archiveName : string,
  rawArchiveName : Word8Vector.vector,
  comment : string,
  rawComment : Word8Vector.vector,
  headerCrc32 : Word32.word,
  extendedHeaders : ext_header list
}
```

Decoded ARJ Archive Main Header (`fileType = CommentHeader = 2`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-main_header.firstheadersize"></a>`firstHeaderSize` | `int` |  |
| <a name="fld-main_header.archiverver"></a>`archiverVer` | `int` |  |
| <a name="fld-main_header.minvertoextract"></a>`minVerToExtract` | `int` |  |
| <a name="fld-main_header.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-main_header.flags"></a>`flags` | `main_flags` |  |
| <a name="fld-main_header.securityver"></a>`securityVer` | `int` |  |
| <a name="fld-main_header.reserved"></a>`reserved` | `Word8.word` |  |
| <a name="fld-main_header.rawcreatedtime"></a>`rawCreatedTime` | `Word32.word` |  |
| <a name="fld-main_header.rawmodifiedtime"></a>`rawModifiedTime` | `Word32.word` |  |
| <a name="fld-main_header.createddos"></a>`createdDos` | `DateTime.plain option` |  |
| <a name="fld-main_header.createdutc"></a>`createdUtc` | `DateTime.instant option` |  |
| <a name="fld-main_header.modifieddos"></a>`modifiedDos` | `DateTime.plain option` |  |
| <a name="fld-main_header.modifiedutc"></a>`modifiedUtc` | `DateTime.instant option` |  |
| <a name="fld-main_header.archivesize"></a>`archiveSize` | `IntInf.int` |  |
| <a name="fld-main_header.securityenvelopepos"></a>`securityEnvelopePos` | `IntInf.int` |  |
| <a name="fld-main_header.filespecpos"></a>`filespecPos` | `int` |  |
| <a name="fld-main_header.securityenvelopelen"></a>`securityEnvelopeLen` | `int` |  |
| <a name="fld-main_header.encryption"></a>`encryption` | `encryption` |  |
| <a name="fld-main_header.lastchapter"></a>`lastChapter` | `int` |  |
| <a name="fld-main_header.protectionfactor"></a>`protectionFactor` | `int` |  |
| <a name="fld-main_header.flags2"></a>`flags2` | `Word8.word` |  |
| <a name="fld-main_header.rawextradata"></a>`rawExtraData` | `Word8Vector.vector` |  |
| <a name="fld-main_header.archivename"></a>`archiveName` | `string` |  |
| <a name="fld-main_header.rawarchivename"></a>`rawArchiveName` | `Word8Vector.vector` |  |
| <a name="fld-main_header.comment"></a>`comment` | `string` |  |
| <a name="fld-main_header.rawcomment"></a>`rawComment` | `Word8Vector.vector` |  |
| <a name="fld-main_header.headercrc32"></a>`headerCrc32` | `Word32.word` |  |
| <a name="fld-main_header.extendedheaders"></a>`extendedHeaders` | `ext_header list` |  |

### <a name="type-local_header"></a>`local_header`

```sml
type local_header = {
  firstHeaderSize : int,
  archiverVer : int,
  minVerToExtract : int,
  hostOs : host_os,
  flags : local_flags,
  method : method,
  fileType : file_type,
  passwordModifier : Word8.word,
  rawMtime : Word32.word,
  mtimeDos : DateTime.plain option,
  mtimeUtc : DateTime.instant option,
  atimeDos : DateTime.plain option,
  atimeUtc : DateTime.instant option,
  ctimeDos : DateTime.plain option,
  ctimeUtc : DateTime.instant option,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  crc32 : Word32.word,
  filespecPos : int,
  fileMode : Word32.word,
  firstChapter : int,
  lastChapter : int,
  extFilePos : IntInf.int,
  origSizeFull : IntInf.int option,
  rawExtraData : Word8Vector.vector,
  name : string,
  rawName : Word8Vector.vector,
  altName : string option,
  comment : string,
  rawComment : Word8Vector.vector,
  headerCrc32 : Word32.word,
  extendedHeaders : ext_header list
}
```

Decoded ARJ Local File / Entry Header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_header.firstheadersize"></a>`firstHeaderSize` | `int` |  |
| <a name="fld-local_header.archiverver"></a>`archiverVer` | `int` |  |
| <a name="fld-local_header.minvertoextract"></a>`minVerToExtract` | `int` |  |
| <a name="fld-local_header.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-local_header.flags"></a>`flags` | `local_flags` |  |
| <a name="fld-local_header.method"></a>`method` | `method` |  |
| <a name="fld-local_header.filetype"></a>`fileType` | `file_type` |  |
| <a name="fld-local_header.passwordmodifier"></a>`passwordModifier` | `Word8.word` |  |
| <a name="fld-local_header.rawmtime"></a>`rawMtime` | `Word32.word` |  |
| <a name="fld-local_header.mtimedos"></a>`mtimeDos` | `DateTime.plain option` |  |
| <a name="fld-local_header.mtimeutc"></a>`mtimeUtc` | `DateTime.instant option` |  |
| <a name="fld-local_header.atimedos"></a>`atimeDos` | `DateTime.plain option` |  |
| <a name="fld-local_header.atimeutc"></a>`atimeUtc` | `DateTime.instant option` |  |
| <a name="fld-local_header.ctimedos"></a>`ctimeDos` | `DateTime.plain option` |  |
| <a name="fld-local_header.ctimeutc"></a>`ctimeUtc` | `DateTime.instant option` |  |
| <a name="fld-local_header.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-local_header.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-local_header.crc32"></a>`crc32` | `Word32.word` |  |
| <a name="fld-local_header.filespecpos"></a>`filespecPos` | `int` |  |
| <a name="fld-local_header.filemode"></a>`fileMode` | `Word32.word` |  |
| <a name="fld-local_header.firstchapter"></a>`firstChapter` | `int` |  |
| <a name="fld-local_header.lastchapter"></a>`lastChapter` | `int` |  |
| <a name="fld-local_header.extfilepos"></a>`extFilePos` | `IntInf.int` |  |
| <a name="fld-local_header.origsizefull"></a>`origSizeFull` | `IntInf.int option` |  |
| <a name="fld-local_header.rawextradata"></a>`rawExtraData` | `Word8Vector.vector` |  |
| <a name="fld-local_header.name"></a>`name` | `string` |  |
| <a name="fld-local_header.rawname"></a>`rawName` | `Word8Vector.vector` |  |
| <a name="fld-local_header.altname"></a>`altName` | `string option` |  |
| <a name="fld-local_header.comment"></a>`comment` | `string` |  |
| <a name="fld-local_header.rawcomment"></a>`rawComment` | `Word8Vector.vector` |  |
| <a name="fld-local_header.headercrc32"></a>`headerCrc32` | `Word32.word` |  |
| <a name="fld-local_header.extendedheaders"></a>`extendedHeaders` | `ext_header list` |  |

## Method, OS, File Type &amp; Timestamp Codecs

### <a name="val-methodtocode"></a>`methodToCode`

```sml
val methodToCode : method -> int
```

`methodToCode m` returns the 8-bit ARJ method code (`0..9`).

**Example** `methodToCode CompressedMost = 1 andalso methodToCode CompressedFastest = 4`

### <a name="val-methodfromcode"></a>`methodFromCode`

```sml
val methodFromCode : int -> method
```

`methodFromCode c` maps an 8-bit ARJ method code to [`method`](#type-method).

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : method -> string
```

`methodName m` returns a human-readable ARJ method label.

### <a name="val-filetypetocode"></a>`fileTypeToCode`

```sml
val fileTypeToCode : file_type -> int
```

`fileTypeToCode ft` returns the 8-bit ARJ file type identifier.

### <a name="val-filetypefromcode"></a>`fileTypeFromCode`

```sml
val fileTypeFromCode : int -> file_type
```

`fileTypeFromCode c` maps an 8-bit ARJ file type byte to [`file_type`](#type-file_type).

### <a name="val-hostostocode"></a>`hostOsToCode`

```sml
val hostOsToCode : host_os -> int
```

`hostOsToCode os` maps [`host_os`](#type-host_os) to its 8-bit ARJ OS code (`0..11`).

### <a name="val-hostosfromcode"></a>`hostOsFromCode`

```sml
val hostOsFromCode : int -> host_os
```

`hostOsFromCode c` maps an 8-bit ARJ OS code to [`host_os`](#type-host_os).

### <a name="val-hostosname"></a>`hostOsName`

```sml
val hostOsName : host_os -> string
```

`hostOsName os` returns a human-readable OS name matching `arj v`.

### <a name="val-usesunixtimestamps"></a>`usesUnixTimestamps`

```sml
val usesUnixTimestamps : {hostOs : host_os, archiverVer : int} -> bool
```

`usesUnixTimestamps {hostOs, archiverVer}` is `true` iff timestamps use unsigned 32-bit Unix epoch seconds (open-source ARJ `11..49` on [`Unix`](#con-unix)/[`NeXt`](#con-next)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-usesunixtimestamps.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-usesunixtimestamps.archiverver"></a>`archiverVer` | `int` |  |

### <a name="val-encryptiontocode"></a>`encryptionToCode`

```sml
val encryptionToCode : encryption -> int
```

`encryptionToCode enc` returns the ARJ main-header `encryptionVer` nibble (`0..4`).

### <a name="val-encryptionfromcode"></a>`encryptionFromCode`

```sml
val encryptionFromCode : int -> encryption
```

`encryptionFromCode c` maps an `encryptionVer` nibble to [`encryption`](#type-encryption).

### <a name="val-parsemainflags"></a>`parseMainFlags`

```sml
val parseMainFlags : {raw : Word8.word, archiverVer : int} -> main_flags
```

`parseMainFlags {raw, archiverVer}` decodes a Main Header flag byte with version-aware `OLD_SECURED` vs `ANSICP` handling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsemainflags.raw"></a>`raw` | `Word8.word` |  |
| <a name="fld-parsemainflags.archiverver"></a>`archiverVer` | `int` |  |

### <a name="val-parselocalflags"></a>`parseLocalFlags`

```sml
val parseLocalFlags : Word8.word -> local_flags
```

`parseLocalFlags raw` decodes a Local File Header flag byte.

### <a name="val-encodeextheader"></a>`encodeExtHeader`

```sml
val encodeExtHeader : ext_header -> Word8.word * Word8Vector.vector
```

`encodeExtHeader eh` serializes a structured extended header into its wire `(id, payload)` bytes.

### <a name="val-decodeextheader"></a>`decodeExtHeader`

```sml
val decodeExtHeader : Word8.word * Word8Vector.vector -> ext_header
```

`decodeExtHeader (id, payload)` parses a reassembled extended header payload into a structured [`ext_header`](#type-ext_header).

### <a name="val-encodemainheader"></a>`encodeMainHeader`

```sml
val encodeMainHeader : {header : main_header, encoding : Encoding.scheme} -> Word8Vector.vector
```

`encodeMainHeader {header, encoding}` serializes a complete Main Archive Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodemainheader.header"></a>`header` | `main_header` |  |
| <a name="fld-encodemainheader.encoding"></a>`encoding` | `Encoding.scheme` |  |

### <a name="val-encodelocalheader"></a>`encodeLocalHeader`

```sml
val encodeLocalHeader : {header : local_header, encoding : Encoding.scheme} -> Word8Vector.vector
```

`encodeLocalHeader {header, encoding}` serializes a complete Local File Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodelocalheader.header"></a>`header` | `local_header` |  |
| <a name="fld-encodelocalheader.encoding"></a>`encoding` | `Encoding.scheme` |  |

### <a name="val-parsemainheaderbasic"></a>`parseMainHeaderBasic`

```sml
val parseMainHeaderBasic : {
  basicBytes : Word8Vector.vector,
  headerCrc32 : Word32.word,
  extendedHeaders : ext_header list,
  encodingOverride : Encoding.scheme option,
  textErrorMode : Encoding.error_mode
} -> main_header
```

`parseMainHeaderBasic {basicBytes, headerCrc32, extendedHeaders, encodingOverride, textErrorMode}` parses a CRC-verified Main Header body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsemainheaderbasic.basicbytes"></a>`basicBytes` | `Word8Vector.vector` |  |
| <a name="fld-parsemainheaderbasic.headercrc32"></a>`headerCrc32` | `Word32.word` |  |
| <a name="fld-parsemainheaderbasic.extendedheaders"></a>`extendedHeaders` | `ext_header list` |  |
| <a name="fld-parsemainheaderbasic.encodingoverride"></a>`encodingOverride` | `Encoding.scheme option` |  |
| <a name="fld-parsemainheaderbasic.texterrormode"></a>`textErrorMode` | `Encoding.error_mode` |  |

### <a name="val-parselocalheaderbasic"></a>`parseLocalHeaderBasic`

```sml
val parseLocalHeaderBasic : {
  basicBytes : Word8Vector.vector,
  headerCrc32 : Word32.word,
  extendedHeaders : ext_header list,
  mainAnsiCodepage : bool,
  mainDualName : bool,
  encodingOverride : Encoding.scheme option,
  textErrorMode : Encoding.error_mode
} -> local_header
```

`parseLocalHeaderBasic {basicBytes, headerCrc32, extendedHeaders, mainAnsiCodepage, mainDualName, encodingOverride, textErrorMode}` parses a Local Header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parselocalheaderbasic.basicbytes"></a>`basicBytes` | `Word8Vector.vector` |  |
| <a name="fld-parselocalheaderbasic.headercrc32"></a>`headerCrc32` | `Word32.word` |  |
| <a name="fld-parselocalheaderbasic.extendedheaders"></a>`extendedHeaders` | `ext_header list` |  |
| <a name="fld-parselocalheaderbasic.mainansicodepage"></a>`mainAnsiCodepage` | `bool` |  |
| <a name="fld-parselocalheaderbasic.maindualname"></a>`mainDualName` | `bool` |  |
| <a name="fld-parselocalheaderbasic.encodingoverride"></a>`encodingOverride` | `Encoding.scheme option` |  |
| <a name="fld-parselocalheaderbasic.texterrormode"></a>`textErrorMode` | `Encoding.error_mode` |  |

### <a name="val-endofarchivemarker"></a>`endOfArchiveMarker`

```sml
val endOfArchiveMarker : Word8Vector.vector
```

[`endOfArchiveMarker`](#val-endofarchivemarker) is the 4-byte ARJ End-Of-Archive marker `0x60 0xEA 0x00 0x00`.

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` validates and normalizes an ARJ member path via [`ArchivePath.validateSafePath`](../../archive/sig/ARCHIVE_PATH.md#val-validatesafepath).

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

<sub>Generated by runedoc from lib/arj/arj\_format\_sig.sml; do not edit.</sub>
