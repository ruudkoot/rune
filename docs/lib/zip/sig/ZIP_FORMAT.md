# signature ZIP_FORMAT

[ZIP archives](../README.md) &rsaquo; Compression &rsaquo; **ZIP_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_format\_sig.sml](../../../../lib/zip/zip_format_sig.sml) |

## Synopsis

```sml
signature ZIP_FORMAT
structure ZipFormat :> ZIP_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipFormat`](../str/ZipFormat.md) | PKWARE APPNOTE.TXT 6.3.10 wire-format types, structured extra fields, MS-DOS / Info-ZIP / NTFS `lib/calendar` timestamp codecs, POSIX/DOS file attributes, and Zip-Slip path hygiene. | [lib/zip/zip\_format.sml](../../../../lib/zip/zip_format.sml) |

PKWARE APPNOTE.TXT 6.3.10 wire-format types, structured extra fields,
MS-DOS / Info-ZIP / NTFS `lib/calendar` timestamp codecs, POSIX/DOS file
attributes, and Zip-Slip path hygiene.

## Contents

[Method &amp; OS Codecs](#method--os-codecs) &middot;
[MS-DOS, Info-ZIP &amp; NTFS Timestamp Codecs](#ms-dos-info-zip--ntfs-timestamp-codecs) &middot;
[Extra Field Codecs](#extra-field-codecs) &middot;
[Permissions &amp; Path Safety](#permissions--path-safety)

## Interface

<pre>
signature ZIP_FORMAT =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-store">Store</a>
    | <a href="#con-deflate">Deflate</a>
    | <a href="#con-deflate64">Deflate64</a>
    | <a href="#con-bzip2">Bzip2</a>
    | <a href="#con-lzma">Lzma</a>
    | <a href="#con-zstd">Zstd</a>
    | <a href="#con-winzipaes">WinZipAes</a>
    | <a href="#con-unknownmethod">UnknownMethod</a> of int
  datatype <a href="#type-host_os">host_os</a> =
      <a href="#con-dos">Dos</a>
    | <a href="#con-unix">Unix</a>
    | <a href="#con-ntfs">Ntfs</a>
    | <a href="#con-fat32">Fat32</a>
    | <a href="#con-macosx">MacOsX</a>
    | <a href="#con-otheros">OtherOs</a> of int
  datatype <a href="#type-entry_kind">entry_kind</a> =
      <a href="#con-file">File</a>
    | <a href="#con-directory">Directory</a>
    | <a href="#con-symlink">Symlink</a>
    | <a href="#con-otherkind">OtherKind</a> of Word32.word
  datatype <a href="#type-aes_strength">aes_strength</a> = <a href="#con-aes128">Aes128</a> | <a href="#con-aes192">Aes192</a> | <a href="#con-aes256">Aes256</a>
  datatype <a href="#type-encryption">encryption</a> =
      <a href="#con-noencryption">NoEncryption</a>
    | <a href="#con-traditionalzipcrypto">TraditionalZipCrypto</a>
    | <a href="#con-winzipae1">WinZipAe1</a> of aes_strength
    | <a href="#con-winzipae2">WinZipAe2</a> of aes_strength
    | <a href="#con-strongencryption">StrongEncryption</a>
  type <a href="#type-flags">flags</a> = {
    <a href="#fld-flags.raw">raw</a> : Word32.word,
    <a href="#fld-flags.encrypted">encrypted</a> : bool,
    <a href="#fld-flags.lzmaeosmarker">lzmaEosMarker</a> : bool,
    <a href="#fld-flags.datadescriptor">dataDescriptor</a> : bool,
    <a href="#fld-flags.strongencryption">strongEncryption</a> : bool,
    <a href="#fld-flags.utf8">utf8</a> : bool,
    <a href="#fld-flags.centraldirencrypted">centralDirEncrypted</a> : bool
  }
  datatype <a href="#type-extra_field">extra_field</a> =
      <a href="#con-extrazip64">ExtraZip64</a> of {
        <a href="#fld-extrazip64.uncompressedsize">uncompressedSize</a> : IntInf.int option,
        <a href="#fld-extrazip64.compressedsize">compressedSize</a> : IntInf.int option,
        <a href="#fld-extrazip64.localheaderoffset">localHeaderOffset</a> : IntInf.int option,
        <a href="#fld-extrazip64.diskstart">diskStart</a> : Word32.word option
      }
    | <a href="#con-extrantfs">ExtraNtfs</a> of {
        <a href="#fld-extrantfs.mtime">mtime</a> : DateTime.instant,
        <a href="#fld-extrantfs.atime">atime</a> : DateTime.instant,
        <a href="#fld-extrantfs.ctime">ctime</a> : DateTime.instant
      }
    | <a href="#con-extraextendedtimestamp">ExtraExtendedTimestamp</a> of {
        <a href="#fld-extraextendedtimestamp.mtime">mtime</a> : DateTime.instant option,
        <a href="#fld-extraextendedtimestamp.atime">atime</a> : DateTime.instant option,
        <a href="#fld-extraextendedtimestamp.ctime">ctime</a> : DateTime.instant option
      }
    | <a href="#con-extraunixnew">ExtraUnixNew</a> of {
        <a href="#fld-extraunixnew.uid">uid</a> : IntInf.int,
        <a href="#fld-extraunixnew.gid">gid</a> : IntInf.int
      }
    | <a href="#con-extraunicodepath">ExtraUnicodePath</a> of {
        <a href="#fld-extraunicodepath.namecrc32">nameCrc32</a> : Word32.word,
        <a href="#fld-extraunicodepath.unicodename">unicodeName</a> : string
      }
    | <a href="#con-extraunicodecomment">ExtraUnicodeComment</a> of {
        <a href="#fld-extraunicodecomment.commentcrc32">commentCrc32</a> : Word32.word,
        <a href="#fld-extraunicodecomment.unicodecomment">unicodeComment</a> : string
      }
    | <a href="#con-extrawinzipaes">ExtraWinZipAes</a> of {
        <a href="#fld-extrawinzipaes.aeversion">aeVersion</a> : int,
        <a href="#fld-extrawinzipaes.strength">strength</a> : aes_strength,
        <a href="#fld-extrawinzipaes.actualmethod">actualMethod</a> : method
      }
    | <a href="#con-extrajarmarker">ExtraJarMarker</a>
    | <a href="#con-extraunknown">ExtraUnknown</a> of {
        <a href="#fld-extraunknown.id">id</a> : int,
        <a href="#fld-extraunknown.data">data</a> : Word8Vector.vector
      }
  datatype <a href="#type-path_issue">path_issue</a> =
      <a href="#con-emptypath">EmptyPath</a>
    | <a href="#con-nulbyte">NulByte</a>
    | <a href="#con-absolutepath">AbsolutePath</a>
    | <a href="#con-driveprefix">DrivePrefix</a>
    | <a href="#con-parenttraversal">ParentTraversal</a>
    | <a href="#con-controlcharacter">ControlCharacter</a>
  datatype <a href="#type-path_check">path_check</a> =
      <a href="#con-safepath">SafePath</a> of string
    | <a href="#con-unsafepath">UnsafePath</a> of path_issue
  val <a href="#val-methodtocode">methodToCode</a> : method -&gt; int
  val <a href="#val-methodfromcode">methodFromCode</a> : int -&gt; method
  val <a href="#val-methodname">methodName</a> : method -&gt; string
  val <a href="#val-hostostocode">hostOsToCode</a> : host_os -&gt; int
  val <a href="#val-hostosfromcode">hostOsFromCode</a> : int -&gt; host_os
  val <a href="#val-parseflags">parseFlags</a> : int -&gt; flags
  val <a href="#val-dosepoch">dosEpoch</a> : DateTime.plain
  val <a href="#val-decodedosdatetime">decodeDosDateTime</a> : {<a href="#fld-decodedosdatetime.dosdate">dosDate</a> : int, <a href="#fld-decodedosdatetime.dostime">dosTime</a> : int} -&gt; DateTime.plain
  val <a href="#val-encodedosdatetime">encodeDosDateTime</a> : DateTime.plain -&gt; {<a href="#fld-encodedosdatetime.dosdate">dosDate</a> : int, <a href="#fld-encodedosdatetime.dostime">dosTime</a> : int}
  val <a href="#val-ntfstickstoinstant">ntfsTicksToInstant</a> : IntInf.int -&gt; DateTime.instant
  val <a href="#val-instanttontfsticks">instantToNtfsTicks</a> : DateTime.instant -&gt; IntInf.int
  val <a href="#val-parseextrafields">parseExtraFields</a> : {
    <a href="#fld-parseextrafields.raw">raw</a> : Word8Vector.vector,
    <a href="#fld-parseextrafields.iscentral">isCentral</a> : bool,
    <a href="#fld-parseextrafields.needuncomp64">needUncomp64</a> : bool,
    <a href="#fld-parseextrafields.needcomp64">needComp64</a> : bool,
    <a href="#fld-parseextrafields.needoffset64">needOffset64</a> : bool,
    <a href="#fld-parseextrafields.needdisk64">needDisk64</a> : bool
  } -&gt; extra_field list
  val <a href="#val-encodeextrafields">encodeExtraFields</a> : {<a href="#fld-encodeextrafields.iscentral">isCentral</a> : bool, <a href="#fld-encodeextrafields.fields">fields</a> : extra_field list} -&gt; Word8Vector.vector
  val <a href="#val-decodeentrykind">decodeEntryKind</a> : {<a href="#fld-decodeentrykind.name">name</a> : string, <a href="#fld-decodeentrykind.hostos">hostOs</a> : host_os, <a href="#fld-decodeentrykind.externalattrs">externalAttrs</a> : Word32.word} -&gt; entry_kind
  val <a href="#val-unixmode">unixMode</a> : {<a href="#fld-unixmode.hostos">hostOs</a> : host_os, <a href="#fld-unixmode.externalattrs">externalAttrs</a> : Word32.word} -&gt; Word32.word option
  val <a href="#val-encodeunixexternalattrs">encodeUnixExternalAttrs</a> : {<a href="#fld-encodeunixexternalattrs.kind">kind</a> : entry_kind, <a href="#fld-encodeunixexternalattrs.perms">perms</a> : Word32.word} -&gt; Word32.word
  val <a href="#val-validatesafepath">validateSafePath</a> : string -&gt; path_check
  val <a href="#val-issaferelativesymlinktarget">isSafeRelativeSymlinkTarget</a> : {<a href="#fld-issaferelativesymlinktarget.entrypath">entryPath</a> : string, <a href="#fld-issaferelativesymlinktarget.linktarget">linkTarget</a> : string} -&gt; bool
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method =
    Store
  | Deflate
  | Deflate64
  | Bzip2
  | Lzma
  | Zstd
  | WinZipAes
  | UnknownMethod of int
```

ZIP compression method identifiers (APPNOTE section 4.4.5).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-store"></a>`Store` |  | Method 0: stored uncompressed |
| <a name="con-deflate"></a>`Deflate` |  | Method 8: RFC 1951 DEFLATE |
| <a name="con-deflate64"></a>`Deflate64` |  | Method 9: PKWARE Enhanced Deflate (decode) |
| <a name="con-bzip2"></a>`Bzip2` |  | Method 12: BZip2 |
| <a name="con-lzma"></a>`Lzma` |  | Method 14: LZMA (PKWARE section 5.8) |
| <a name="con-zstd"></a>`Zstd` |  | Method 93: Zstandard (RFC 8878) |
| <a name="con-winzipaes"></a>`WinZipAes` |  | Method 99: WinZip AE-1/AE-2 wrapper |
| <a name="con-unknownmethod"></a>`UnknownMethod` | `int` |  |

### <a name="type-host_os"></a>`host_os`

```sml
datatype host_os =
    Dos
  | Unix
  | Ntfs
  | Fat32
  | MacOsX
  | OtherOs of int
```

Host operating system identifier (`versionMadeBy` upper byte).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dos"></a>`Dos` |  |  |
| <a name="con-unix"></a>`Unix` |  |  |
| <a name="con-ntfs"></a>`Ntfs` |  |  |
| <a name="con-fat32"></a>`Fat32` |  |  |
| <a name="con-macosx"></a>`MacOsX` |  |  |
| <a name="con-otheros"></a>`OtherOs` | `int` |  |

### <a name="type-entry_kind"></a>`entry_kind`

```sml
datatype entry_kind =
    File
  | Directory
  | Symlink
  | OtherKind of Word32.word
```

Logical entry kind decoded from POSIX mode bits, DOS attributes, and trailing slash.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-file"></a>`File` |  |  |
| <a name="con-directory"></a>`Directory` |  |  |
| <a name="con-symlink"></a>`Symlink` |  |  |
| <a name="con-otherkind"></a>`OtherKind` | `Word32.word` |  |

### <a name="type-aes_strength"></a>`aes_strength`

```sml
datatype aes_strength = Aes128 | Aes192 | Aes256
```

WinZip AE encryption strength (`0x9901`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aes128"></a>`Aes128` |  |  |
| <a name="con-aes192"></a>`Aes192` |  |  |
| <a name="con-aes256"></a>`Aes256` |  |  |

### <a name="type-encryption"></a>`encryption`

```sml
datatype encryption =
    NoEncryption
  | TraditionalZipCrypto
  | WinZipAe1 of aes_strength
  | WinZipAe2 of aes_strength
  | StrongEncryption
```

Encryption mode detected on or requested for an entry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noencryption"></a>`NoEncryption` |  |  |
| <a name="con-traditionalzipcrypto"></a>`TraditionalZipCrypto` |  |  |
| <a name="con-winzipae1"></a>`WinZipAe1` | `aes_strength` |  |
| <a name="con-winzipae2"></a>`WinZipAe2` | `aes_strength` |  |
| <a name="con-strongencryption"></a>`StrongEncryption` |  |  |

### <a name="type-flags"></a>`flags`

```sml
type flags = {
  raw : Word32.word,
  encrypted : bool,
  lzmaEosMarker : bool,
  dataDescriptor : bool,
  strongEncryption : bool,
  utf8 : bool,
  centralDirEncrypted : bool
}
```

Parsed General Purpose Bit Flag (16-bit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flags.raw"></a>`raw` | `Word32.word` |  |
| <a name="fld-flags.encrypted"></a>`encrypted` | `bool` |  |
| <a name="fld-flags.lzmaeosmarker"></a>`lzmaEosMarker` | `bool` |  |
| <a name="fld-flags.datadescriptor"></a>`dataDescriptor` | `bool` |  |
| <a name="fld-flags.strongencryption"></a>`strongEncryption` | `bool` |  |
| <a name="fld-flags.utf8"></a>`utf8` | `bool` |  |
| <a name="fld-flags.centraldirencrypted"></a>`centralDirEncrypted` | `bool` |  |

### <a name="type-extra_field"></a>`extra_field`

```sml
datatype extra_field =
    ExtraZip64 of {
      uncompressedSize : IntInf.int option,
      compressedSize : IntInf.int option,
      localHeaderOffset : IntInf.int option,
      diskStart : Word32.word option
    }
  | ExtraNtfs of {
      mtime : DateTime.instant,
      atime : DateTime.instant,
      ctime : DateTime.instant
    }
  | ExtraExtendedTimestamp of {
      mtime : DateTime.instant option,
      atime : DateTime.instant option,
      ctime : DateTime.instant option
    }
  | ExtraUnixNew of {
      uid : IntInf.int,
      gid : IntInf.int
    }
  | ExtraUnicodePath of {
      nameCrc32 : Word32.word,
      unicodeName : string
    }
  | ExtraUnicodeComment of {
      commentCrc32 : Word32.word,
      unicodeComment : string
    }
  | ExtraWinZipAes of {
      aeVersion : int,
      strength : aes_strength,
      actualMethod : method
    }
  | ExtraJarMarker
  | ExtraUnknown of {
      id : int,
      data : Word8Vector.vector
    }
```

Parsed structured ZIP extra field sub-block (APPNOTE section 4.5).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extrazip64"></a>`ExtraZip64` | `{ uncompressedSize : IntInf.int option, compressedSize : IntInf.int option, localHeaderOffset : IntInf.int option, diskStart : Word32.word option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrazip64.uncompressedsize"></a>`uncompressedSize` | `IntInf.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrazip64.compressedsize"></a>`compressedSize` | `IntInf.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrazip64.localheaderoffset"></a>`localHeaderOffset` | `IntInf.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrazip64.diskstart"></a>`diskStart` | `Word32.word option` |  |
| <a name="con-extrantfs"></a>`ExtraNtfs` | `{ mtime : DateTime.instant, atime : DateTime.instant, ctime : DateTime.instant }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrantfs.mtime"></a>`mtime` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrantfs.atime"></a>`atime` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrantfs.ctime"></a>`ctime` | `DateTime.instant` |  |
| <a name="con-extraextendedtimestamp"></a>`ExtraExtendedTimestamp` | `{ mtime : DateTime.instant option, atime : DateTime.instant option, ctime : DateTime.instant option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraextendedtimestamp.mtime"></a>`mtime` | `DateTime.instant option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraextendedtimestamp.atime"></a>`atime` | `DateTime.instant option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraextendedtimestamp.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="con-extraunixnew"></a>`ExtraUnixNew` | `{ uid : IntInf.int, gid : IntInf.int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunixnew.uid"></a>`uid` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunixnew.gid"></a>`gid` | `IntInf.int` |  |
| <a name="con-extraunicodepath"></a>`ExtraUnicodePath` | `{ nameCrc32 : Word32.word, unicodeName : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunicodepath.namecrc32"></a>`nameCrc32` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunicodepath.unicodename"></a>`unicodeName` | `string` |  |
| <a name="con-extraunicodecomment"></a>`ExtraUnicodeComment` | `{ commentCrc32 : Word32.word, unicodeComment : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunicodecomment.commentcrc32"></a>`commentCrc32` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunicodecomment.unicodecomment"></a>`unicodeComment` | `string` |  |
| <a name="con-extrawinzipaes"></a>`ExtraWinZipAes` | `{ aeVersion : int, strength : aes_strength, actualMethod : method }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrawinzipaes.aeversion"></a>`aeVersion` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrawinzipaes.strength"></a>`strength` | `aes_strength` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extrawinzipaes.actualmethod"></a>`actualMethod` | `method` |  |
| <a name="con-extrajarmarker"></a>`ExtraJarMarker` |  |  |
| <a name="con-extraunknown"></a>`ExtraUnknown` | `{ id : int, data : Word8Vector.vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunknown.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraunknown.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-path_issue"></a>`path_issue`

```sml
datatype path_issue =
    EmptyPath
  | NulByte
  | AbsolutePath
  | DrivePrefix
  | ParentTraversal
  | ControlCharacter
```

Path-safety violation reasons detected by [`validateSafePath`](#val-validatesafepath).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptypath"></a>`EmptyPath` |  |  |
| <a name="con-nulbyte"></a>`NulByte` |  |  |
| <a name="con-absolutepath"></a>`AbsolutePath` |  |  |
| <a name="con-driveprefix"></a>`DrivePrefix` |  |  |
| <a name="con-parenttraversal"></a>`ParentTraversal` |  |  |
| <a name="con-controlcharacter"></a>`ControlCharacter` |  |  |

### <a name="type-path_check"></a>`path_check`

```sml
datatype path_check =
    SafePath of string
  | UnsafePath of path_issue
```

Result of validating and normalizing an archive member path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-safepath"></a>`SafePath` | `string` |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `path_issue` |  |

## Method &amp; OS Codecs

### <a name="val-methodtocode"></a>`methodToCode`

```sml
val methodToCode : method -> int
```

`methodToCode m` returns the 16-bit PKWARE compression method identifier for `m`.

**Example** `methodToCode Deflate = 8 andalso methodToCode Zstd = 93`

### <a name="val-methodfromcode"></a>`methodFromCode`

```sml
val methodFromCode : int -> method
```

`methodFromCode c` maps a 16-bit compression method code to [`method`](#type-method).

**Example** `methodFromCode 14 = Lzma andalso methodFromCode 12 = Bzip2`

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : method -> string
```

`methodName m` returns a human-readable compression method name.

### <a name="val-hostostocode"></a>`hostOsToCode`

```sml
val hostOsToCode : host_os -> int
```

`hostOsToCode os` maps [`host_os`](#type-host_os) to the upper byte of `versionMadeBy`.

### <a name="val-hostosfromcode"></a>`hostOsFromCode`

```sml
val hostOsFromCode : int -> host_os
```

`hostOsFromCode c` maps the upper byte of `versionMadeBy` to [`host_os`](#type-host_os).

### <a name="val-parseflags"></a>`parseFlags`

```sml
val parseFlags : int -> flags
```

`parseFlags raw` decodes a 16-bit General Purpose Bit Flag integer into structured booleans.

## MS-DOS, Info-ZIP &amp; NTFS Timestamp Codecs

### <a name="val-dosepoch"></a>`dosEpoch`

```sml
val dosEpoch : DateTime.plain
```

MS-DOS epoch `1980-01-01 00:00:00`.

### <a name="val-decodedosdatetime"></a>`decodeDosDateTime`

```sml
val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain
```

`decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to a [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain) (clamping invalid calendar fields safely).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodedosdatetime.dosdate"></a>`dosDate` | `int` |  |
| <a name="fld-decodedosdatetime.dostime"></a>`dosTime` | `int` |  |

### <a name="val-encodedosdatetime"></a>`encodeDosDateTime`

```sml
val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}
```

`encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`.

**Example** `decodeDosDateTime (encodeDosDateTime dosEpoch) = dosEpoch`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodedosdatetime.dosdate"></a>`dosDate` | `int` |  |
| <a name="fld-encodedosdatetime.dostime"></a>`dosTime` | `int` |  |

### <a name="val-ntfstickstoinstant"></a>`ntfsTicksToInstant`

```sml
val ntfsTicksToInstant : IntInf.int -> DateTime.instant
```

`ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-instanttontfsticks"></a>`instantToNtfsTicks`

```sml
val instantToNtfsTicks : DateTime.instant -> IntInf.int
```

`instantToNtfsTicks inst` converts [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) to Windows FILETIME 100-ns ticks.

**Example** `ntfsTicksToInstant (instantToNtfsTicks DateTime.unixEpochInstant) = DateTime.unixEpochInstant`

## Extra Field Codecs

### <a name="val-parseextrafields"></a>`parseExtraFields`

```sml
val parseExtraFields : {
  raw : Word8Vector.vector,
  isCentral : bool,
  needUncomp64 : bool,
  needComp64 : bool,
  needOffset64 : bool,
  needDisk64 : bool
} -> extra_field list
```

`parseExtraFields {raw, isCentral, needUncomp64, needComp64, needOffset64, needDisk64}` decodes an extra-field byte block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseextrafields.raw"></a>`raw` | `Word8Vector.vector` |  |
| <a name="fld-parseextrafields.iscentral"></a>`isCentral` | `bool` |  |
| <a name="fld-parseextrafields.needuncomp64"></a>`needUncomp64` | `bool` |  |
| <a name="fld-parseextrafields.needcomp64"></a>`needComp64` | `bool` |  |
| <a name="fld-parseextrafields.needoffset64"></a>`needOffset64` | `bool` |  |
| <a name="fld-parseextrafields.needdisk64"></a>`needDisk64` | `bool` |  |

### <a name="val-encodeextrafields"></a>`encodeExtraFields`

```sml
val encodeExtraFields : {isCentral : bool, fields : extra_field list} -> Word8Vector.vector
```

`encodeExtraFields {isCentral, fields}` serializes structured extra fields into wire bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeextrafields.iscentral"></a>`isCentral` | `bool` |  |
| <a name="fld-encodeextrafields.fields"></a>`fields` | `extra_field list` |  |

## Permissions &amp; Path Safety

### <a name="val-decodeentrykind"></a>`decodeEntryKind`

```sml
val decodeEntryKind : {name : string, hostOs : host_os, externalAttrs : Word32.word} -> entry_kind
```

`decodeEntryKind {name, hostOs, externalAttrs}` classifies an entry as file, directory, or symlink.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodeentrykind.name"></a>`name` | `string` |  |
| <a name="fld-decodeentrykind.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-decodeentrykind.externalattrs"></a>`externalAttrs` | `Word32.word` |  |

### <a name="val-unixmode"></a>`unixMode`

```sml
val unixMode : {hostOs : host_os, externalAttrs : Word32.word} -> Word32.word option
```

`unixMode {hostOs, externalAttrs}` extracts POSIX mode bits (`0o0000..0o177777`) when present.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unixmode.hostos"></a>`hostOs` | `host_os` |  |
| <a name="fld-unixmode.externalattrs"></a>`externalAttrs` | `Word32.word` |  |

### <a name="val-encodeunixexternalattrs"></a>`encodeUnixExternalAttrs`

```sml
val encodeUnixExternalAttrs : {kind : entry_kind, perms : Word32.word} -> Word32.word
```

`encodeUnixExternalAttrs {kind, perms}` packs POSIX file type + permissions and MS-DOS directory bit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeunixexternalattrs.kind"></a>`kind` | `entry_kind` |  |
| <a name="fld-encodeunixexternalattrs.perms"></a>`perms` | `Word32.word` |  |

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` normalizes `\` to `/`, strips redundant `.` segments, and rejects Zip-Slip / absolute / drive / NUL paths.

**Example** `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal`

### <a name="val-issaferelativesymlinktarget"></a>`isSafeRelativeSymlinkTarget`

```sml
val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
```

`isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` never escapes the archive root.

**Example** `isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"} andalso not (isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issaferelativesymlinktarget.entrypath"></a>`entryPath` | `string` |  |
| <a name="fld-issaferelativesymlinktarget.linktarget"></a>`linkTarget` | `string` |  |

---

<sub>Generated by runedoc from lib/zip/zip\_format\_sig.sml; do not edit.</sub>
