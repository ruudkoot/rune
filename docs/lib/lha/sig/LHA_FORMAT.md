# signature LHA_FORMAT

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; **LHA_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/lha/lha\_format\_sig.sml](../../../../lib/lha/lha_format_sig.sml) |

## Synopsis

```sml
signature LHA_FORMAT
structure LhaFormat :> LHA_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LhaFormat`](../str/LhaFormat.md) | LHA / LHarc / LArc / PMarc wire-format types, Header Levels 0-3 codecs, 15 structured extended headers, Shift\_JIS-safe path decoding, and Unix symlinks (docs/plans/lib/lha.md, M4). | [lib/lha/lha\_format.sml](../../../../lib/lha/lha_format.sml) |

LHA / LHarc / LArc / PMarc wire-format types, Header Levels 0-3 codecs,
extended header sub-blocks (0x00..0xCC + ExtUnknown), Shift\_JIS-safe path
decoding, Unix symlinks, and [`ArchiveTime`](../../archive/str/ArchiveTime.md) / [`ArchivePath`](../../archive/str/ArchivePath.md) bridges.

## Contents

[Method, OS &amp; Level Codecs](#method-os--level-codecs)

## Interface

<pre>
signature LHA_FORMAT =
sig
  datatype <a href="#type-path_issue">path_issue</a> = datatype ArchivePath.path_issue
  datatype <a href="#type-path_check">path_check</a> = datatype ArchivePath.path_check
  datatype <a href="#type-header_level">header_level</a> =
      <a href="#con-level0">Level0</a>
    | <a href="#con-level1">Level1</a>
    | <a href="#con-level2">Level2</a>
    | <a href="#con-level3">Level3</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-lh0">Lh0</a>
    | <a href="#con-lh1">Lh1</a>
    | <a href="#con-lh2">Lh2</a>
    | <a href="#con-lh3">Lh3</a>
    | <a href="#con-lh4">Lh4</a>
    | <a href="#con-lh5">Lh5</a>
    | <a href="#con-lh6">Lh6</a>
    | <a href="#con-lh7">Lh7</a>
    | <a href="#con-lhx">Lhx</a>
    | <a href="#con-lk7">Lk7</a>
    | <a href="#con-lhd">Lhd</a>
    | <a href="#con-lzs">Lzs</a>
    | <a href="#con-lz4">Lz4</a>
    | <a href="#con-lz5">Lz5</a>
    | <a href="#con-pm0">Pm0</a>
    | <a href="#con-pm2">Pm2</a>
    | <a href="#con-unknownmethod">UnknownMethod</a> of string
  datatype <a href="#type-host_os">host_os</a> =
      <a href="#con-generic">Generic</a>
    | <a href="#con-msdos">MsDos</a>
    | <a href="#con-os2">Os2</a>
    | <a href="#con-os9">Os9</a>
    | <a href="#con-os68k">Os68k</a>
    | <a href="#con-os386">Os386</a>
    | <a href="#con-human68k">Human68k</a>
    | <a href="#con-unix">Unix</a>
    | <a href="#con-cpm">Cpm</a>
    | <a href="#con-flex">Flex</a>
    | <a href="#con-macos">MacOs</a>
    | <a href="#con-runser">Runser</a>
    | <a href="#con-java">Java</a>
    | <a href="#con-windows95">Windows95</a>
    | <a href="#con-windowsnt">WindowsNt</a>
    | <a href="#con-amiga">Amiga</a>
    | <a href="#con-atari">Atari</a>
    | <a href="#con-lhark">Lhark</a>
    | <a href="#con-otheros">OtherOs</a> of Word8.word
  datatype <a href="#type-entry_kind">entry_kind</a> =
      <a href="#con-file">File</a>
    | <a href="#con-directory">Directory</a>
    | <a href="#con-symlink">Symlink</a> of string
  datatype <a href="#type-ext_header">ext_header</a> =
      <a href="#con-extcommoncrc">ExtCommonCrc</a> of {<a href="#fld-extcommoncrc.crc16">crc16</a> : Word32.word, <a href="#fld-extcommoncrc.extra">extra</a> : Word8Vector.vector}
    | <a href="#con-extfilename">ExtFilename</a> of Word8Vector.vector
    | <a href="#con-extdirectory">ExtDirectory</a> of Word8Vector.vector
    | <a href="#con-extmultidisc">ExtMultiDisc</a> of Word8Vector.vector
    | <a href="#con-extcomment">ExtComment</a> of Word8Vector.vector
    | <a href="#con-extdosattrs">ExtDosAttrs</a> of Word32.word
    | <a href="#con-extwindowstimestamps">ExtWindowsTimestamps</a> of {
        <a href="#fld-extwindowstimestamps.ctime">ctime</a> : DateTime.instant,
        <a href="#fld-extwindowstimestamps.mtime">mtime</a> : DateTime.instant,
        <a href="#fld-extwindowstimestamps.atime">atime</a> : DateTime.instant
      }
    | <a href="#con-extfilesizes64">ExtFileSizes64</a> of {
        <a href="#fld-extfilesizes64.compressedsize">compressedSize</a> : IntInf.int,
        <a href="#fld-extfilesizes64.uncompressedsize">uncompressedSize</a> : IntInf.int
      }
    | <a href="#con-extcodepage">ExtCodepage</a> of int
    | <a href="#con-extunixperms">ExtUnixPerms</a> of Word32.word
    | <a href="#con-extunixuidgid">ExtUnixUidGid</a> of {<a href="#fld-extunixuidgid.uid">uid</a> : int, <a href="#fld-extunixuidgid.gid">gid</a> : int}
    | <a href="#con-extunixgroup">ExtUnixGroup</a> of string
    | <a href="#con-extunixuser">ExtUnixUser</a> of string
    | <a href="#con-extunixmtime">ExtUnixMtime</a> of DateTime.instant
    | <a href="#con-extos9perms">ExtOs9Perms</a> of Word32.word
    | <a href="#con-extunknown">ExtUnknown</a> of {<a href="#fld-extunknown.id">id</a> : Word8.word, <a href="#fld-extunknown.data">data</a> : Word8Vector.vector}
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.level">level</a> : header_level,
    <a href="#fld-header.method">method</a> : method,
    <a href="#fld-header.hostos">hostOs</a> : host_os,
    <a href="#fld-header.kind">kind</a> : entry_kind,
    <a href="#fld-header.name">name</a> : string,
    <a href="#fld-header.rawfilename">rawFilename</a> : Word8Vector.vector,
    <a href="#fld-header.rawdirectory">rawDirectory</a> : Word8Vector.vector,
    <a href="#fld-header.comment">comment</a> : string,
    <a href="#fld-header.compressedsize">compressedSize</a> : IntInf.int,
    <a href="#fld-header.uncompressedsize">uncompressedSize</a> : IntInf.int,
    <a href="#fld-header.crc16">crc16</a> : Word32.word,
    <a href="#fld-header.commoncrc16">commonCrc16</a> : Word32.word option,
    <a href="#fld-header.dosattrs">dosAttrs</a> : Word8.word,
    <a href="#fld-header.mtimedos">mtimeDos</a> : DateTime.plain option,
    <a href="#fld-header.mtimeutc">mtimeUtc</a> : DateTime.instant option,
    <a href="#fld-header.atimeutc">atimeUtc</a> : DateTime.instant option,
    <a href="#fld-header.ctimeutc">ctimeUtc</a> : DateTime.instant option,
    <a href="#fld-header.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-header.uid">uid</a> : int option,
    <a href="#fld-header.gid">gid</a> : int option,
    <a href="#fld-header.username">userName</a> : string option,
    <a href="#fld-header.groupname">groupName</a> : string option,
    <a href="#fld-header.codepage">codepage</a> : int option,
    <a href="#fld-header.extendedheaders">extendedHeaders</a> : ext_header list
  }
  val <a href="#val-methodtotag">methodToTag</a> : method -&gt; string
  val <a href="#val-methodfromtag">methodFromTag</a> : string -&gt; method
  val <a href="#val-isknownmethodtag">isKnownMethodTag</a> : string -&gt; bool
  val <a href="#val-leveltoint">levelToInt</a> : header_level -&gt; int
  val <a href="#val-levelfromint">levelFromInt</a> : int -&gt; header_level option
  val <a href="#val-hostostobyte">hostOsToByte</a> : host_os -&gt; Word8.word
  val <a href="#val-hostosfrombyte">hostOsFromByte</a> : Word8.word -&gt; host_os
  val <a href="#val-hostosname">hostOsName</a> : host_os -&gt; string
  val <a href="#val-codepagetoencoding">codepageToEncoding</a> : int -&gt; Encoding.scheme option
  val <a href="#val-encodeheader">encodeHeader</a> : {<a href="#fld-encodeheader.header">header</a> : header, <a href="#fld-encodeheader.encoding">encoding</a> : Encoding.scheme} -&gt; Word8Vector.vector
  val <a href="#val-parserawheader">parseRawHeader</a> : {
    <a href="#fld-parserawheader.rawbytes">rawBytes</a> : Word8Vector.vector,
    <a href="#fld-parserawheader.defaultencoding">defaultEncoding</a> : Encoding.scheme,
    <a href="#fld-parserawheader.encodingoverride">encodingOverride</a> : Encoding.scheme option,
    <a href="#fld-parserawheader.texterrormode">textErrorMode</a> : Encoding.error_mode,
    <a href="#fld-parserawheader.normalizedoscase">normalizeDosCase</a> : bool
  } -&gt; header
  val <a href="#val-endofarchivebyte">endOfArchiveByte</a> : Word8Vector.vector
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

### <a name="type-header_level"></a>`header_level`

```sml
datatype header_level =
    Level0
  | Level1
  | Level2
  | Level3
```

LHA header format level (`header[20]`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-level0"></a>`Level0` |  |  |
| <a name="con-level1"></a>`Level1` |  |  |
| <a name="con-level2"></a>`Level2` |  |  |
| <a name="con-level3"></a>`Level3` |  |  |

### <a name="type-method"></a>`method`

```sml
datatype method =
    Lh0
  | Lh1
  | Lh2
  | Lh3
  | Lh4
  | Lh5
  | Lh6
  | Lh7
  | Lhx
  | Lk7
  | Lhd
  | Lzs
  | Lz4
  | Lz5
  | Pm0
  | Pm2
  | UnknownMethod of string
```

LHA / LHarc / LArc / PMarc 5-byte compression method identifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lh0"></a>`Lh0` |  |  |
| <a name="con-lh1"></a>`Lh1` |  |  |
| <a name="con-lh2"></a>`Lh2` |  |  |
| <a name="con-lh3"></a>`Lh3` |  |  |
| <a name="con-lh4"></a>`Lh4` |  |  |
| <a name="con-lh5"></a>`Lh5` |  |  |
| <a name="con-lh6"></a>`Lh6` |  |  |
| <a name="con-lh7"></a>`Lh7` |  |  |
| <a name="con-lhx"></a>`Lhx` |  |  |
| <a name="con-lk7"></a>`Lk7` |  |  |
| <a name="con-lhd"></a>`Lhd` |  |  |
| <a name="con-lzs"></a>`Lzs` |  |  |
| <a name="con-lz4"></a>`Lz4` |  |  |
| <a name="con-lz5"></a>`Lz5` |  |  |
| <a name="con-pm0"></a>`Pm0` |  |  |
| <a name="con-pm2"></a>`Pm2` |  |  |
| <a name="con-unknownmethod"></a>`UnknownMethod` | `string` |  |

### <a name="type-host_os"></a>`host_os`

```sml
datatype host_os =
    Generic
  | MsDos
  | Os2
  | Os9
  | Os68k
  | Os386
  | Human68k
  | Unix
  | Cpm
  | Flex
  | MacOs
  | Runser
  | Java
  | Windows95
  | WindowsNt
  | Amiga
  | Atari
  | Lhark
  | OtherOs of Word8.word
```

LHA operating system identifier byte.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-generic"></a>`Generic` |  |  |
| <a name="con-msdos"></a>`MsDos` |  |  |
| <a name="con-os2"></a>`Os2` |  |  |
| <a name="con-os9"></a>`Os9` |  |  |
| <a name="con-os68k"></a>`Os68k` |  |  |
| <a name="con-os386"></a>`Os386` |  |  |
| <a name="con-human68k"></a>`Human68k` |  |  |
| <a name="con-unix"></a>`Unix` |  |  |
| <a name="con-cpm"></a>`Cpm` |  |  |
| <a name="con-flex"></a>`Flex` |  |  |
| <a name="con-macos"></a>`MacOs` |  |  |
| <a name="con-runser"></a>`Runser` |  |  |
| <a name="con-java"></a>`Java` |  |  |
| <a name="con-windows95"></a>`Windows95` |  |  |
| <a name="con-windowsnt"></a>`WindowsNt` |  |  |
| <a name="con-amiga"></a>`Amiga` |  |  |
| <a name="con-atari"></a>`Atari` |  |  |
| <a name="con-lhark"></a>`Lhark` |  |  |
| <a name="con-otheros"></a>`OtherOs` | `Word8.word` |  |

### <a name="type-entry_kind"></a>`entry_kind`

```sml
datatype entry_kind =
    File
  | Directory
  | Symlink of string
```

Logical entry kind decoded from method ID and POSIX mode bits.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-file"></a>`File` |  |  |
| <a name="con-directory"></a>`Directory` |  |  |
| <a name="con-symlink"></a>`Symlink` | `string` |  |

### <a name="type-ext_header"></a>`ext_header`

```sml
datatype ext_header =
    ExtCommonCrc of {crc16 : Word32.word, extra : Word8Vector.vector}
  | ExtFilename of Word8Vector.vector
  | ExtDirectory of Word8Vector.vector
  | ExtMultiDisc of Word8Vector.vector
  | ExtComment of Word8Vector.vector
  | ExtDosAttrs of Word32.word
  | ExtWindowsTimestamps of {
      ctime : DateTime.instant,
      mtime : DateTime.instant,
      atime : DateTime.instant
    }
  | ExtFileSizes64 of {
      compressedSize : IntInf.int,
      uncompressedSize : IntInf.int
    }
  | ExtCodepage of int
  | ExtUnixPerms of Word32.word
  | ExtUnixUidGid of {uid : int, gid : int}
  | ExtUnixGroup of string
  | ExtUnixUser of string
  | ExtUnixMtime of DateTime.instant
  | ExtOs9Perms of Word32.word
  | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}
```

Decoded LHA extended header sub-block (Levels 1, 2, and 3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extcommoncrc"></a>`ExtCommonCrc` | `{crc16 : Word32.word, extra : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extcommoncrc.crc16"></a>`crc16` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extcommoncrc.extra"></a>`extra` | `Word8Vector.vector` |  |
| <a name="con-extfilename"></a>`ExtFilename` | `Word8Vector.vector` |  |
| <a name="con-extdirectory"></a>`ExtDirectory` | `Word8Vector.vector` |  |
| <a name="con-extmultidisc"></a>`ExtMultiDisc` | `Word8Vector.vector` |  |
| <a name="con-extcomment"></a>`ExtComment` | `Word8Vector.vector` |  |
| <a name="con-extdosattrs"></a>`ExtDosAttrs` | `Word32.word` |  |
| <a name="con-extwindowstimestamps"></a>`ExtWindowsTimestamps` | `{ ctime : DateTime.instant, mtime : DateTime.instant, atime : DateTime.instant }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extwindowstimestamps.ctime"></a>`ctime` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extwindowstimestamps.mtime"></a>`mtime` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extwindowstimestamps.atime"></a>`atime` | `DateTime.instant` |  |
| <a name="con-extfilesizes64"></a>`ExtFileSizes64` | `{ compressedSize : IntInf.int, uncompressedSize : IntInf.int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extfilesizes64.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extfilesizes64.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="con-extcodepage"></a>`ExtCodepage` | `int` |  |
| <a name="con-extunixperms"></a>`ExtUnixPerms` | `Word32.word` |  |
| <a name="con-extunixuidgid"></a>`ExtUnixUidGid` | `{uid : int, gid : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunixuidgid.uid"></a>`uid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunixuidgid.gid"></a>`gid` | `int` |  |
| <a name="con-extunixgroup"></a>`ExtUnixGroup` | `string` |  |
| <a name="con-extunixuser"></a>`ExtUnixUser` | `string` |  |
| <a name="con-extunixmtime"></a>`ExtUnixMtime` | `DateTime.instant` |  |
| <a name="con-extos9perms"></a>`ExtOs9Perms` | `Word32.word` |  |
| <a name="con-extunknown"></a>`ExtUnknown` | `{id : Word8.word, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunknown.id"></a>`id` | `Word8.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extunknown.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  level : header_level,
  method : method,
  hostOs : host_os,
  kind : entry_kind,
  name : string,
  rawFilename : Word8Vector.vector,
  rawDirectory : Word8Vector.vector,
  comment : string,
  compressedSize : IntInf.int,
  uncompressedSize : IntInf.int,
  crc16 : Word32.word,
  commonCrc16 : Word32.word option,
  dosAttrs : Word8.word,
  mtimeDos : DateTime.plain option,
  mtimeUtc : DateTime.instant option,
  atimeUtc : DateTime.instant option,
  ctimeUtc : DateTime.instant option,
  unixMode : Word32.word option,
  uid : int option,
  gid : int option,
  userName : string option,
  groupName : string option,
  codepage : int option,
  extendedHeaders : ext_header list
}
```

Parsed raw LHA member header across Levels 0-3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.level"></a>`level` | `header_level` |  |
| <a name="fld-header.method"></a>`method` | `method` |  |
| <a name="fld-header.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-header.kind"></a>`kind` | `entry_kind` |  |
| <a name="fld-header.name"></a>`name` | `string` |  |
| <a name="fld-header.rawfilename"></a>`rawFilename` | `Word8Vector.vector` |  |
| <a name="fld-header.rawdirectory"></a>`rawDirectory` | `Word8Vector.vector` |  |
| <a name="fld-header.comment"></a>`comment` | `string` |  |
| <a name="fld-header.compressedsize"></a>`compressedSize` | `IntInf.int` |  |
| <a name="fld-header.uncompressedsize"></a>`uncompressedSize` | `IntInf.int` |  |
| <a name="fld-header.crc16"></a>`crc16` | `Word32.word` |  |
| <a name="fld-header.commoncrc16"></a>`commonCrc16` | `Word32.word option` |  |
| <a name="fld-header.dosattrs"></a>`dosAttrs` | `Word8.word` |  |
| <a name="fld-header.mtimedos"></a>`mtimeDos` | `DateTime.plain option` |  |
| <a name="fld-header.mtimeutc"></a>`mtimeUtc` | `DateTime.instant option` |  |
| <a name="fld-header.atimeutc"></a>`atimeUtc` | `DateTime.instant option` |  |
| <a name="fld-header.ctimeutc"></a>`ctimeUtc` | `DateTime.instant option` |  |
| <a name="fld-header.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-header.uid"></a>`uid` | `int option` |  |
| <a name="fld-header.gid"></a>`gid` | `int option` |  |
| <a name="fld-header.username"></a>`userName` | `string option` |  |
| <a name="fld-header.groupname"></a>`groupName` | `string option` |  |
| <a name="fld-header.codepage"></a>`codepage` | `int option` |  |
| <a name="fld-header.extendedheaders"></a>`extendedHeaders` | `ext_header list` |  |

## Method, OS &amp; Level Codecs

### <a name="val-methodtotag"></a>`methodToTag`

```sml
val methodToTag : method -> string
```

`methodToTag m` returns the 5-byte LHA method string (e.g. `"-lh5-"`).

**Example** `methodToTag Lh5 = "-lh5-" andalso methodToTag Lhd = "-lhd-"`

### <a name="val-methodfromtag"></a>`methodFromTag`

```sml
val methodFromTag : string -> method
```

`methodFromTag s` parses a 5-byte LHA method string into [`method`](#type-method).

**Example** `methodFromTag "-lh7-" = Lh7 andalso methodFromTag "-lz5-" = Lz5`

### <a name="val-isknownmethodtag"></a>`isKnownMethodTag`

```sml
val isKnownMethodTag : string -> bool
```

`isKnownMethodTag s` is `true` iff `s` is a valid 5-byte `-???-` LHA method tag.

### <a name="val-leveltoint"></a>`levelToInt`

```sml
val levelToInt : header_level -> int
```

`levelToInt lvl` maps [`header_level`](#type-header_level) to `0..3`.

**Example** `levelToInt Level2 = 2`

### <a name="val-levelfromint"></a>`levelFromInt`

```sml
val levelFromInt : int -> header_level option
```

`levelFromInt n` maps `0..3` to `SOME header_level` or `NONE`.

### <a name="val-hostostobyte"></a>`hostOsToByte`

```sml
val hostOsToByte : host_os -> Word8.word
```

`hostOsToByte os` returns the 1-byte LHA OS identifier.

### <a name="val-hostosfrombyte"></a>`hostOsFromByte`

```sml
val hostOsFromByte : Word8.word -> host_os
```

`hostOsFromByte b` decodes a 1-byte LHA OS identifier.

### <a name="val-hostosname"></a>`hostOsName`

```sml
val hostOsName : host_os -> string
```

`hostOsName os` returns a human-readable OS label matching `lha lv`.

### <a name="val-codepagetoencoding"></a>`codepageToEncoding`

```sml
val codepageToEncoding : int -> Encoding.scheme option
```

`codepageToEncoding cp` maps a Windows/UNLHA32 `0x46` codepage integer to `Encoding.scheme option`.

**Example** `codepageToEncoding 932 = SOME Encoding.ShiftJis andalso codepageToEncoding 65001 = SOME Encoding.Utf8`

### <a name="val-encodeheader"></a>`encodeHeader`

```sml
val encodeHeader : {header : header, encoding : Encoding.scheme} -> Word8Vector.vector
```

`encodeHeader {header, encoding}` serializes a complete Level 0/1/2/3 LHA header.

Computes the 8-bit header sum (Levels 0/1) or `0x00` common CRC-16 (Levels 1-3)
and writes all extended headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeheader.header"></a>`header` | `header` |  |
| <a name="fld-encodeheader.encoding"></a>`encoding` | `Encoding.scheme` |  |

### <a name="val-parserawheader"></a>`parseRawHeader`

```sml
val parseRawHeader : {
  rawBytes : Word8Vector.vector,
  defaultEncoding : Encoding.scheme,
  encodingOverride : Encoding.scheme option,
  textErrorMode : Encoding.error_mode,
  normalizeDosCase : bool
} -> header
```

`parseRawHeader {rawBytes, defaultEncoding, encodingOverride, textErrorMode, normalizeDosCase}` decodes a complete raw Level 0/1/2/3 header block.

**Raises** [`Fail`](../../basis/sig/GENERAL.md#exn-fail) on invalid header checksum, `0x00` common CRC-16 mismatch, or malformed extended headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parserawheader.rawbytes"></a>`rawBytes` | `Word8Vector.vector` |  |
| <a name="fld-parserawheader.defaultencoding"></a>`defaultEncoding` | `Encoding.scheme` |  |
| <a name="fld-parserawheader.encodingoverride"></a>`encodingOverride` | `Encoding.scheme option` |  |
| <a name="fld-parserawheader.texterrormode"></a>`textErrorMode` | `Encoding.error_mode` |  |
| <a name="fld-parserawheader.normalizedoscase"></a>`normalizeDosCase` | `bool` |  |

### <a name="val-endofarchivebyte"></a>`endOfArchiveByte`

```sml
val endOfArchiveByte : Word8Vector.vector
```

[`endOfArchiveByte`](#val-endofarchivebyte) is the 1-byte LHA End-Of-Archive terminator (`0wx00`).

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` validates and normalizes an LHA member path via [`ArchivePath.validateSafePath`](../../archive/sig/ARCHIVE_PATH.md#val-validatesafepath).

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

<sub>Generated by runedoc from lib/lha/lha\_format\_sig.sml; do not edit.</sub>
