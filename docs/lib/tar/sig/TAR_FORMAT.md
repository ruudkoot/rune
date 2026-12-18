# signature TAR_FORMAT

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; **TAR_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_format\_sig.sml](../../../../lib/tar/tar_format_sig.sml) |

## Synopsis

```sml
signature TAR_FORMAT
structure TarFormat :> TAR_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TarFormat`](../str/TarFormat.md) | TAR wire-format codecs for V7, USTAR, OldGNU, GNU, PAX, and STAR. | [lib/tar/tar\_format.sml](../../../../lib/tar/tar_format.sml) |

TAR wire-format types and codecs for V7, USTAR, OldGNU, GNU, PAX, and STAR.

Handles octal and GNU base-256 numerics, unsigned and signed header
checksums, PAX `'x'`/`'g'` key-value records (nanosecond timestamps, xattrs,
custom records), GNU `'L'`/`'K'` long names and links, and all four GNU
sparse formats (OldGNU `'S'`, PAX 0.0, 0.1, 1.0).

## Contents

[Block, Checksum, PAX &amp; Sparse Codecs](#block-checksum-pax--sparse-codecs)

## Interface

<pre>
signature TAR_FORMAT =
sig
  datatype <a href="#type-path_issue">path_issue</a> = datatype ArchivePath.path_issue
  datatype <a href="#type-path_check">path_check</a> = datatype ArchivePath.path_check
  exception <a href="#exn-formaterror">FormatError</a> of {<a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string}
  val <a href="#val-blocksize">blockSize</a> : int
  datatype <a href="#type-format">format</a> =
      <a href="#con-formatv7">FormatV7</a>
    | <a href="#con-formatustar">FormatUstar</a>
    | <a href="#con-formatoldgnu">FormatOldGnu</a>
    | <a href="#con-formatgnu">FormatGnu</a>
    | <a href="#con-formatpax">FormatPax</a>
    | <a href="#con-formatstar">FormatStar</a>
  datatype <a href="#type-entry_type">entry_type</a> =
      <a href="#con-typeregular">TypeRegular</a>
    | <a href="#con-typehardlink">TypeHardlink</a>
    | <a href="#con-typesymlink">TypeSymlink</a>
    | <a href="#con-typechardev">TypeCharDev</a>
    | <a href="#con-typeblockdev">TypeBlockDev</a>
    | <a href="#con-typedirectory">TypeDirectory</a>
    | <a href="#con-typefifo">TypeFifo</a>
    | <a href="#con-typecontiguous">TypeContiguous</a>
    | <a href="#con-typegnusparse">TypeGnuSparse</a>
    | <a href="#con-typevolumeheader">TypeVolumeHeader</a>
    | <a href="#con-typeother">TypeOther</a> of char
  type <a href="#type-sparse_entry">sparse_entry</a> = {
    <a href="#fld-sparse_entry.offset">offset</a> : IntInf.int,
    <a href="#fld-sparse_entry.length">length</a> : IntInf.int
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.format">format</a> : format,
    <a href="#fld-header.entrytype">entryType</a> : entry_type,
    <a href="#fld-header.name">name</a> : string,
    <a href="#fld-header.linkname">linkName</a> : string,
    <a href="#fld-header.mode">mode</a> : Word32.word,
    <a href="#fld-header.uid">uid</a> : IntInf.int,
    <a href="#fld-header.gid">gid</a> : IntInf.int,
    <a href="#fld-header.uname">uname</a> : string,
    <a href="#fld-header.gname">gname</a> : string,
    <a href="#fld-header.size">size</a> : IntInf.int,
    <a href="#fld-header.physicalsize">physicalSize</a> : IntInf.int,
    <a href="#fld-header.mtime">mtime</a> : DateTime.instant,
    <a href="#fld-header.atime">atime</a> : DateTime.instant option,
    <a href="#fld-header.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-header.devmajor">devMajor</a> : IntInf.int,
    <a href="#fld-header.devminor">devMinor</a> : IntInf.int,
    <a href="#fld-header.sparsemap">sparseMap</a> : sparse_entry list option,
    <a href="#fld-header.xattrs">xattrs</a> : (string * Word8Vector.vector) list,
    <a href="#fld-header.paxrecords">paxRecords</a> : (string * string) list
  }
  datatype <a href="#type-raw_block">raw_block</a> =
      <a href="#con-zeroblock">ZeroBlock</a>
    | <a href="#con-paxlocalblock">PaxLocalBlock</a> of {<a href="#fld-paxlocalblock.size">size</a> : IntInf.int}
    | <a href="#con-paxglobalblock">PaxGlobalBlock</a> of {<a href="#fld-paxglobalblock.size">size</a> : IntInf.int}
    | <a href="#con-gnulongnameblock">GnuLongNameBlock</a> of {<a href="#fld-gnulongnameblock.size">size</a> : IntInf.int}
    | <a href="#con-gnulonglinkblock">GnuLongLinkBlock</a> of {<a href="#fld-gnulonglinkblock.size">size</a> : IntInf.int}
    | <a href="#con-entryblock">EntryBlock</a> of {
        <a href="#fld-entryblock.header">header</a> : header,
        <a href="#fld-entryblock.oldgnusparse">oldGnuSparse</a> : sparse_entry list,
        <a href="#fld-entryblock.oldgnusparseextended">oldGnuSparseExtended</a> : bool,
        <a href="#fld-entryblock.oldgnurealsize">oldGnuRealSize</a> : IntInf.int option
      }
  val <a href="#val-iszeroblock">isZeroBlock</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-padtoblock">padToBlock</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-formatname">formatName</a> : format -&gt; string
  val <a href="#val-entrytypechar">entryTypeChar</a> : entry_type -&gt; char
  val <a href="#val-haspayloaddata">hasPayloadData</a> : entry_type -&gt; bool
  val <a href="#val-parserawblock">parseRawBlock</a> : Word8Vector.vector -&gt; raw_block
  val <a href="#val-parseoldgnusparseext">parseOldGnuSparseExt</a> : Word8Vector.vector -&gt; {<a href="#fld-parseoldgnusparseext.entries">entries</a> : sparse_entry list, <a href="#fld-parseoldgnusparseext.extended">extended</a> : bool}
  val <a href="#val-parsepaxrecords">parsePaxRecords</a> : {<a href="#fld-parsepaxrecords.data">data</a> : Word8Vector.vector, <a href="#fld-parsepaxrecords.maxrecords">maxRecords</a> : int} -&gt; (string * string) list
  val <a href="#val-encodepaxrecords">encodePaxRecords</a> : (string * string) list -&gt; Word8Vector.vector
  val <a href="#val-parsepaxtimestamp">parsePaxTimestamp</a> : string -&gt; DateTime.instant option
  val <a href="#val-formatpaxtimestamp">formatPaxTimestamp</a> : DateTime.instant -&gt; string
  val <a href="#val-validatesparsemap">validateSparseMap</a> : {
    <a href="#fld-validatesparsemap.entries">entries</a> : sparse_entry list,
    <a href="#fld-validatesparsemap.realsize">realSize</a> : IntInf.int,
    <a href="#fld-validatesparsemap.physicalsize">physicalSize</a> : IntInf.int,
    <a href="#fld-validatesparsemap.maxentries">maxEntries</a> : int
  } -&gt; unit
  val <a href="#val-encodepaxsparse10prefix">encodePaxSparse10Prefix</a> : sparse_entry list -&gt; Word8Vector.vector
  val <a href="#val-parsepaxsparse10prefix">parsePaxSparse10Prefix</a> : {<a href="#fld-parsepaxsparse10prefix.data">data</a> : Word8Vector.vector, <a href="#fld-parsepaxsparse10prefix.maxentries">maxEntries</a> : int} -&gt; sparse_entry list * int
  val <a href="#val-applymetadata">applyMetadata</a> : {
    <a href="#fld-applymetadata.base">base</a> : header,
    <a href="#fld-applymetadata.globalpax">globalPax</a> : (string * string) list,
    <a href="#fld-applymetadata.localpax">localPax</a> : (string * string) list,
    <a href="#fld-applymetadata.longname">longName</a> : string option,
    <a href="#fld-applymetadata.longlink">longLink</a> : string option,
    <a href="#fld-applymetadata.oldgnusparse">oldGnuSparse</a> : sparse_entry list,
    <a href="#fld-applymetadata.oldgnurealsize">oldGnuRealSize</a> : IntInf.int option,
    <a href="#fld-applymetadata.maxsparseentries">maxSparseEntries</a> : int
  } -&gt; header * {isPaxSparse10 : bool}
  val <a href="#val-encodeheaderblocks">encodeHeaderBlocks</a> : {<a href="#fld-encodeheaderblocks.format">format</a> : format, <a href="#fld-encodeheaderblocks.header">header</a> : header} -&gt; Word8Vector.vector
  val <a href="#val-endofarchiveblocks">endOfArchiveBlocks</a> : Word8Vector.vector
  val <a href="#val-isrootdotpath">isRootDotPath</a> : string -&gt; bool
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

### <a name="exn-formaterror"></a>`FormatError`

```sml
exception FormatError of {kind : string, message : string}
```

Raised on malformed TAR header blocks, PAX records, or sparse maps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : int
```

Standard TAR 512-byte block size.

### <a name="type-format"></a>`format`

```sml
datatype format =
    FormatV7
  | FormatUstar
  | FormatOldGnu
  | FormatGnu
  | FormatPax
  | FormatStar
```

TAR archive dialect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-formatv7"></a>`FormatV7` |  |  |
| <a name="con-formatustar"></a>`FormatUstar` |  |  |
| <a name="con-formatoldgnu"></a>`FormatOldGnu` |  |  |
| <a name="con-formatgnu"></a>`FormatGnu` |  |  |
| <a name="con-formatpax"></a>`FormatPax` |  |  |
| <a name="con-formatstar"></a>`FormatStar` |  |  |

### <a name="type-entry_type"></a>`entry_type`

```sml
datatype entry_type =
    TypeRegular
  | TypeHardlink
  | TypeSymlink
  | TypeCharDev
  | TypeBlockDev
  | TypeDirectory
  | TypeFifo
  | TypeContiguous
  | TypeGnuSparse
  | TypeVolumeHeader
  | TypeOther of char
```

Logical TAR member type (`typeflag` byte).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typeregular"></a>`TypeRegular` |  |  |
| <a name="con-typehardlink"></a>`TypeHardlink` |  |  |
| <a name="con-typesymlink"></a>`TypeSymlink` |  |  |
| <a name="con-typechardev"></a>`TypeCharDev` |  |  |
| <a name="con-typeblockdev"></a>`TypeBlockDev` |  |  |
| <a name="con-typedirectory"></a>`TypeDirectory` |  |  |
| <a name="con-typefifo"></a>`TypeFifo` |  |  |
| <a name="con-typecontiguous"></a>`TypeContiguous` |  |  |
| <a name="con-typegnusparse"></a>`TypeGnuSparse` |  |  |
| <a name="con-typevolumeheader"></a>`TypeVolumeHeader` |  |  |
| <a name="con-typeother"></a>`TypeOther` | `char` |  |

### <a name="type-sparse_entry"></a>`sparse_entry`

```sml
type sparse_entry = {
  offset : IntInf.int,
  length : IntInf.int
}
```

One allocated data region inside a sparse TAR file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparse_entry.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-sparse_entry.length"></a>`length` | `IntInf.int` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  format : format,
  entryType : entry_type,
  name : string,
  linkName : string,
  mode : Word32.word,
  uid : IntInf.int,
  gid : IntInf.int,
  uname : string,
  gname : string,
  size : IntInf.int,
  physicalSize : IntInf.int,
  mtime : DateTime.instant,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  devMajor : IntInf.int,
  devMinor : IntInf.int,
  sparseMap : sparse_entry list option,
  xattrs : (string * Word8Vector.vector) list,
  paxRecords : (string * string) list
}
```

Decoded logical TAR entry metadata (after merging `'g'`/`'x'`/`'L'`/`'K'`/sparse headers).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.format"></a>`format` | `format` |  |
| <a name="fld-header.entrytype"></a>`entryType` | `entry_type` |  |
| <a name="fld-header.name"></a>`name` | `string` |  |
| <a name="fld-header.linkname"></a>`linkName` | `string` |  |
| <a name="fld-header.mode"></a>`mode` | `Word32.word` |  |
| <a name="fld-header.uid"></a>`uid` | `IntInf.int` |  |
| <a name="fld-header.gid"></a>`gid` | `IntInf.int` |  |
| <a name="fld-header.uname"></a>`uname` | `string` |  |
| <a name="fld-header.gname"></a>`gname` | `string` |  |
| <a name="fld-header.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-header.physicalsize"></a>`physicalSize` | `IntInf.int` |  |
| <a name="fld-header.mtime"></a>`mtime` | `DateTime.instant` |  |
| <a name="fld-header.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-header.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-header.devmajor"></a>`devMajor` | `IntInf.int` |  |
| <a name="fld-header.devminor"></a>`devMinor` | `IntInf.int` |  |
| <a name="fld-header.sparsemap"></a>`sparseMap` | `sparse_entry list option` |  |
| <a name="fld-header.xattrs"></a>`xattrs` | `(string * Word8Vector.vector) list` |  |
| <a name="fld-header.paxrecords"></a>`paxRecords` | `(string * string) list` |  |

### <a name="type-raw_block"></a>`raw_block`

```sml
datatype raw_block =
    ZeroBlock
  | PaxLocalBlock of {size : IntInf.int}
  | PaxGlobalBlock of {size : IntInf.int}
  | GnuLongNameBlock of {size : IntInf.int}
  | GnuLongLinkBlock of {size : IntInf.int}
  | EntryBlock of {
      header : header,
      oldGnuSparse : sparse_entry list,
      oldGnuSparseExtended : bool,
      oldGnuRealSize : IntInf.int option
    }
```

Raw parsed 512-byte block before merging metadata extensions (`'x'`, `'g'`, `'L'`, `'K'`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zeroblock"></a>`ZeroBlock` |  |  |
| <a name="con-paxlocalblock"></a>`PaxLocalBlock` | `{size : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paxlocalblock.size"></a>`size` | `IntInf.int` |  |
| <a name="con-paxglobalblock"></a>`PaxGlobalBlock` | `{size : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paxglobalblock.size"></a>`size` | `IntInf.int` |  |
| <a name="con-gnulongnameblock"></a>`GnuLongNameBlock` | `{size : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gnulongnameblock.size"></a>`size` | `IntInf.int` |  |
| <a name="con-gnulonglinkblock"></a>`GnuLongLinkBlock` | `{size : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gnulonglinkblock.size"></a>`size` | `IntInf.int` |  |
| <a name="con-entryblock"></a>`EntryBlock` | `{ header : header, oldGnuSparse : sparse_entry list, oldGnuSparseExtended : bool, oldGnuRealSize : IntInf.int option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entryblock.header"></a>`header` | `header` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entryblock.oldgnusparse"></a>`oldGnuSparse` | `sparse_entry list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entryblock.oldgnusparseextended"></a>`oldGnuSparseExtended` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-entryblock.oldgnurealsize"></a>`oldGnuRealSize` | `IntInf.int option` |  |

## Block, Checksum, PAX &amp; Sparse Codecs

### <a name="val-iszeroblock"></a>`isZeroBlock`

```sml
val isZeroBlock : Word8Vector.vector -> bool
```

`isZeroBlock v` is `true` iff all 512 bytes of `v` are `0w0`.

### <a name="val-padtoblock"></a>`padToBlock`

```sml
val padToBlock : IntInf.int -> IntInf.int
```

`padToBlock n` rounds byte count `n` up to the next multiple of `512`.

**Example** `padToBlock (IntInf.fromInt 513) = IntInf.fromInt 1024`

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : format -> string
```

`formatName f` returns a human-readable dialect label (`"PAX"`, `"USTAR"`, `"GNU"`, ...).

### <a name="val-entrytypechar"></a>`entryTypeChar`

```sml
val entryTypeChar : entry_type -> char
```

`entryTypeChar t` returns the single-character `typeflag` representation for `t`.

### <a name="val-haspayloaddata"></a>`hasPayloadData`

```sml
val hasPayloadData : entry_type -> bool
```

`hasPayloadData t` is `true` iff entries of type `t` carry payload blocks in the archive.

### <a name="val-parserawblock"></a>`parseRawBlock`

```sml
val parseRawBlock : Word8Vector.vector -> raw_block
```

`parseRawBlock block512` parses and checksum-verifies one 512-byte TAR header block.

### <a name="val-parseoldgnusparseext"></a>`parseOldGnuSparseExt`

```sml
val parseOldGnuSparseExt : Word8Vector.vector -> {entries : sparse_entry list, extended : bool}
```

`parseOldGnuSparseExt block512` parses one 512-byte OldGNU sparse extension block (up to 21 entries + `extended` flag).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseoldgnusparseext.entries"></a>`entries` | `sparse_entry list` |  |
| <a name="fld-parseoldgnusparseext.extended"></a>`extended` | `bool` |  |

### <a name="val-parsepaxrecords"></a>`parsePaxRecords`

```sml
val parsePaxRecords : {data : Word8Vector.vector, maxRecords : int} -> (string * string) list
```

`parsePaxRecords {data, maxRecords}` parses a PAX `'x'` or `'g'` payload into `(key, value)` pairs.

**Example** `parsePaxRecords {data = Byte.stringToBytes "10 path=a\n", maxRecords = 64} = [("path", "a")]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsepaxrecords.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-parsepaxrecords.maxrecords"></a>`maxRecords` | `int` |  |

### <a name="val-encodepaxrecords"></a>`encodePaxRecords`

```sml
val encodePaxRecords : (string * string) list -> Word8Vector.vector
```

`encodePaxRecords recs` serializes `(key, value)` pairs into exact length-prefixed PAX records.

### <a name="val-parsepaxtimestamp"></a>`parsePaxTimestamp`

```sml
val parsePaxTimestamp : string -> DateTime.instant option
```

`parsePaxTimestamp s` parses a PAX decimal Unix timestamp (with optional sign and nanoseconds) into [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-formatpaxtimestamp"></a>`formatPaxTimestamp`

```sml
val formatPaxTimestamp : DateTime.instant -> string
```

`formatPaxTimestamp inst` formats [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) as a minimal canonical PAX decimal timestamp.

### <a name="val-validatesparsemap"></a>`validateSparseMap`

```sml
val validateSparseMap : {
  entries : sparse_entry list,
  realSize : IntInf.int,
  physicalSize : IntInf.int,
  maxEntries : int
} -> unit
```

`validateSparseMap {entries, realSize, physicalSize, maxEntries}` verifies monotonicity, non-overlap, and bounds of a sparse map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatesparsemap.entries"></a>`entries` | `sparse_entry list` |  |
| <a name="fld-validatesparsemap.realsize"></a>`realSize` | `IntInf.int` |  |
| <a name="fld-validatesparsemap.physicalsize"></a>`physicalSize` | `IntInf.int` |  |
| <a name="fld-validatesparsemap.maxentries"></a>`maxEntries` | `int` |  |

### <a name="val-encodepaxsparse10prefix"></a>`encodePaxSparse10Prefix`

```sml
val encodePaxSparse10Prefix : sparse_entry list -> Word8Vector.vector
```

`encodePaxSparse10Prefix entries` encodes a GNU PAX 1.0 sparse map prefix padded to a 512-byte block boundary.

### <a name="val-parsepaxsparse10prefix"></a>`parsePaxSparse10Prefix`

```sml
val parsePaxSparse10Prefix : {data : Word8Vector.vector, maxEntries : int} -> sparse_entry list * int
```

`parsePaxSparse10Prefix {data, maxEntries}` parses a GNU PAX 1.0 sparse map prefix, returning `(entries, dataOffset)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsepaxsparse10prefix.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-parsepaxsparse10prefix.maxentries"></a>`maxEntries` | `int` |  |

### <a name="val-applymetadata"></a>`applyMetadata`

```sml
val applyMetadata : {
  base : header,
  globalPax : (string * string) list,
  localPax : (string * string) list,
  longName : string option,
  longLink : string option,
  oldGnuSparse : sparse_entry list,
  oldGnuRealSize : IntInf.int option,
  maxSparseEntries : int
} -> header * {isPaxSparse10 : bool}
```

`applyMetadata args` merges global/local PAX, GNU long name/link, and OldGNU sparse metadata onto `base`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applymetadata.base"></a>`base` | `header` |  |
| <a name="fld-applymetadata.globalpax"></a>`globalPax` | `(string * string) list` |  |
| <a name="fld-applymetadata.localpax"></a>`localPax` | `(string * string) list` |  |
| <a name="fld-applymetadata.longname"></a>`longName` | `string option` |  |
| <a name="fld-applymetadata.longlink"></a>`longLink` | `string option` |  |
| <a name="fld-applymetadata.oldgnusparse"></a>`oldGnuSparse` | `sparse_entry list` |  |
| <a name="fld-applymetadata.oldgnurealsize"></a>`oldGnuRealSize` | `IntInf.int option` |  |
| <a name="fld-applymetadata.maxsparseentries"></a>`maxSparseEntries` | `int` |  |

### <a name="val-encodeheaderblocks"></a>`encodeHeaderBlocks`

```sml
val encodeHeaderBlocks : {format : format, header : header} -> Word8Vector.vector
```

`encodeHeaderBlocks {format, header}` encodes one logical TAR entry (emitting `'x'`/`'L'`/`'K'` headers when needed) into 512-byte-aligned bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeheaderblocks.format"></a>`format` | `format` |  |
| <a name="fld-encodeheaderblocks.header"></a>`header` | `header` |  |

### <a name="val-endofarchiveblocks"></a>`endOfArchiveBlocks`

```sml
val endOfArchiveBlocks : Word8Vector.vector
```

[`endOfArchiveBlocks`](#val-endofarchiveblocks) is the standard 1024-byte (two zero blocks) TAR End-Of-Archive trailer.

### <a name="val-isrootdotpath"></a>`isRootDotPath`

```sml
val isRootDotPath : string -> bool
```

`isRootDotPath s` is `true` for canonical `"."` / `"./"` root directory entries produced by `tar -cf a.tar .`.

**Example** `isRootDotPath "./" andalso not (isRootDotPath "../")`

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` validates and normalizes a TAR member path via [`ArchivePath.validateSafePath`](../../archive/sig/ARCHIVE_PATH.md#val-validatesafepath).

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

<sub>Generated by runedoc from lib/tar/tar\_format\_sig.sml; do not edit.</sub>
