# signature SQLITE_FORMAT

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_format\_sig.sml](../../../../lib/sqlite/sqlite_format_sig.sml) |

## Synopsis

```sml
signature SQLITE_FORMAT
structure SqliteFormat :> SQLITE_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteFormat`](../str/SqliteFormat.md) | Binary codecs for the SQLite 3 database file format, Huffman-free big-endian varints, record payloads, B-tree page headers, rollback journals, WAL frames, and `-shm` WAL-index headers. | [lib/sqlite/sqlite\_format.sml](../../../../lib/sqlite/sqlite_format.sml) |

Binary codecs for the SQLite 3 database file format, Huffman-free big-endian
varints, record payloads, B-tree page headers, rollback journals, WAL frames,
and `-shm` WAL-index headers.

## Interface

<pre>
signature SQLITE_FORMAT =
sig
  exception <a href="#exn-formaterror">FormatError</a> of string
  val <a href="#val-headermagic">headerMagic</a> : string
  val <a href="#val-headersize">headerSize</a> : int
  val <a href="#val-minpagesize">minPageSize</a> : int
  val <a href="#val-maxpagesize">maxPageSize</a> : int
  val <a href="#val-lockbyteoffset">lockByteOffset</a> : Position.int
  val <a href="#val-journalmagic">journalMagic</a> : Word8Vector.vector
  val <a href="#val-walmagicle">walMagicLe</a> : Word32.word
  val <a href="#val-walmagicbe">walMagicBe</a> : Word32.word
  val <a href="#val-walheadersize">walHeaderSize</a> : int
  val <a href="#val-walframeheadersize">walFrameHeaderSize</a> : int
  val <a href="#val-walindexhdrsize">walIndexHdrSize</a> : int
  type <a href="#type-db_header">db_header</a> =
    {<a href="#fld-db_header.pagesize">pageSize</a> : int,
     <a href="#fld-db_header.writeversion">writeVersion</a> : int,
     <a href="#fld-db_header.readversion">readVersion</a> : int,
     <a href="#fld-db_header.reservedspace">reservedSpace</a> : int,
     <a href="#fld-db_header.maxembeddedpayloadfrac">maxEmbeddedPayloadFrac</a> : int,
     <a href="#fld-db_header.minembeddedpayloadfrac">minEmbeddedPayloadFrac</a> : int,
     <a href="#fld-db_header.leafpayloadfrac">leafPayloadFrac</a> : int,
     <a href="#fld-db_header.filechangecounter">fileChangeCounter</a> : Word32.word,
     <a href="#fld-db_header.databasesizepages">databaseSizePages</a> : Word32.word,
     <a href="#fld-db_header.firstfreelisttrunk">firstFreelistTrunk</a> : Word32.word,
     <a href="#fld-db_header.totalfreelistpages">totalFreelistPages</a> : Word32.word,
     <a href="#fld-db_header.schemacookie">schemaCookie</a> : Word32.word,
     <a href="#fld-db_header.schemaformat">schemaFormat</a> : Word32.word,
     <a href="#fld-db_header.defaultcachesize">defaultCacheSize</a> : Int32.int,
     <a href="#fld-db_header.largestrootpage">largestRootPage</a> : Word32.word,
     <a href="#fld-db_header.textencoding">textEncoding</a> : SqliteValue.text_encoding,
     <a href="#fld-db_header.userversion">userVersion</a> : Int32.int,
     <a href="#fld-db_header.incrementalvacuum">incrementalVacuum</a> : Word32.word,
     <a href="#fld-db_header.applicationid">applicationId</a> : Int32.int,
     <a href="#fld-db_header.versionvalidfor">versionValidFor</a> : Word32.word,
     <a href="#fld-db_header.sqliteversionnumber">sqliteVersionNumber</a> : Word32.word}
  datatype <a href="#type-page_kind">page_kind</a> =
      <a href="#con-interiorindex">InteriorIndex</a>
    | <a href="#con-interiortable">InteriorTable</a>
    | <a href="#con-leafindex">LeafIndex</a>
    | <a href="#con-leaftable">LeafTable</a>
  type <a href="#type-btree_page_header">btree_page_header</a> =
    {<a href="#fld-btree_page_header.kind">kind</a> : page_kind,
     <a href="#fld-btree_page_header.firstfreeblock">firstFreeblock</a> : int,
     <a href="#fld-btree_page_header.cellcount">cellCount</a> : int,
     <a href="#fld-btree_page_header.cellcontentstart">cellContentStart</a> : int,
     <a href="#fld-btree_page_header.fragmentedfreebytes">fragmentedFreeBytes</a> : int,
     <a href="#fld-btree_page_header.rightmostchild">rightMostChild</a> : Word32.word option}
  type <a href="#type-journal_header">journal_header</a> =
    {<a href="#fld-journal_header.pagecount">pageCount</a> : Int32.int,
     <a href="#fld-journal_header.nonce">nonce</a> : Word32.word,
     <a href="#fld-journal_header.initialdbpages">initialDbPages</a> : Word32.word,
     <a href="#fld-journal_header.sectorsize">sectorSize</a> : Word32.word,
     <a href="#fld-journal_header.pagesize">pageSize</a> : Word32.word}
  type <a href="#type-wal_header">wal_header</a> =
    {<a href="#fld-wal_header.magic">magic</a> : Word32.word,
     <a href="#fld-wal_header.formatversion">formatVersion</a> : Word32.word,
     <a href="#fld-wal_header.pagesize">pageSize</a> : Word32.word,
     <a href="#fld-wal_header.checkpointseq">checkpointSeq</a> : Word32.word,
     <a href="#fld-wal_header.salt1">salt1</a> : Word32.word,
     <a href="#fld-wal_header.salt2">salt2</a> : Word32.word,
     <a href="#fld-wal_header.checksum1">checksum1</a> : Word32.word,
     <a href="#fld-wal_header.checksum2">checksum2</a> : Word32.word}
  type <a href="#type-wal_frame_header">wal_frame_header</a> =
    {<a href="#fld-wal_frame_header.pageno">pageNo</a> : Word32.word,
     <a href="#fld-wal_frame_header.dbsizeaftercommit">dbSizeAfterCommit</a> : Word32.word,
     <a href="#fld-wal_frame_header.salt1">salt1</a> : Word32.word,
     <a href="#fld-wal_frame_header.salt2">salt2</a> : Word32.word,
     <a href="#fld-wal_frame_header.checksum1">checksum1</a> : Word32.word,
     <a href="#fld-wal_frame_header.checksum2">checksum2</a> : Word32.word}
  type <a href="#type-wal_index_header">wal_index_header</a> =
    {<a href="#fld-wal_index_header.version">version</a> : Word32.word,
     <a href="#fld-wal_index_header.isinit">isInit</a> : bool,
     <a href="#fld-wal_index_header.bigendcksum">bigEndCksum</a> : bool,
     <a href="#fld-wal_index_header.pagesize">pageSize</a> : int,
     <a href="#fld-wal_index_header.mxframe">mxFrame</a> : Word32.word,
     <a href="#fld-wal_index_header.npage">nPage</a> : Word32.word,
     <a href="#fld-wal_index_header.framecksum1">frameCksum1</a> : Word32.word,
     <a href="#fld-wal_index_header.framecksum2">frameCksum2</a> : Word32.word,
     <a href="#fld-wal_index_header.salt1">salt1</a> : Word32.word,
     <a href="#fld-wal_index_header.salt2">salt2</a> : Word32.word,
     <a href="#fld-wal_index_header.cksum1">cksum1</a> : Word32.word,
     <a href="#fld-wal_index_header.cksum2">cksum2</a> : Word32.word}
  val <a href="#val-defaultheader">defaultHeader</a> : {<a href="#fld-defaultheader.pagesize">pageSize</a> : int, <a href="#fld-defaultheader.encoding">encoding</a> : SqliteValue.text_encoding} -&gt; db_header
  val <a href="#val-decodedbheader">decodeDbHeader</a> : Word8Vector.vector -&gt; db_header
  val <a href="#val-encodedbheader">encodeDbHeader</a> : db_header -&gt; Word8Vector.vector
  val <a href="#val-encodevarint">encodeVarint</a> : Word64.word -&gt; Word8Vector.vector
  val <a href="#val-decodevarint">decodeVarint</a> : Word8Vector.vector * int -&gt; Word64.word * int
  val <a href="#val-encoderecord">encodeRecord</a> : SqliteValue.text_encoding * SqliteValue.value list -&gt; Word8Vector.vector
  val <a href="#val-decoderecord">decodeRecord</a> : SqliteValue.text_encoding * Word8Vector.vector -&gt; SqliteValue.value list
  val <a href="#val-decodepageheader">decodePageHeader</a> : Word8Vector.vector * int -&gt; btree_page_header
  val <a href="#val-encodepageheader">encodePageHeader</a> : btree_page_header -&gt; Word8Vector.vector
  val <a href="#val-pagechecksum">pageChecksum</a> : Word8Vector.vector * Word32.word -&gt; Word32.word
  val <a href="#val-walchecksum">walChecksum</a> : bool * Word8Vector.vector * int * int * (Word32.word * Word32.word)
                    -&gt; Word32.word * Word32.word
  val <a href="#val-encodejournalheader">encodeJournalHeader</a> : journal_header -&gt; Word8Vector.vector
  val <a href="#val-decodejournalheader">decodeJournalHeader</a> : Word8Vector.vector -&gt; journal_header option
  val <a href="#val-encodewalheader">encodeWalHeader</a> : wal_header -&gt; Word8Vector.vector
  val <a href="#val-decodewalheader">decodeWalHeader</a> : Word8Vector.vector -&gt; wal_header option
  val <a href="#val-encodewalframeheader">encodeWalFrameHeader</a> : wal_frame_header -&gt; Word8Vector.vector
  val <a href="#val-decodewalframeheader">decodeWalFrameHeader</a> : Word8Vector.vector * int -&gt; wal_frame_header
  val <a href="#val-encodewalindexheader">encodeWalIndexHeader</a> : wal_index_header -&gt; Word8Vector.vector
  val <a href="#val-decodewalindexheader">decodeWalIndexHeader</a> : Word8Vector.vector * int -&gt; wal_index_header option
end
</pre>

### <a name="exn-formaterror"></a>`FormatError`

```sml
exception FormatError of string
```

Raised when a database, record, journal, or WAL structure is malformed.

### <a name="val-headermagic"></a>`headerMagic`

```sml
val headerMagic : string
```

The 16-byte SQLite 3 magic header string `"SQLite format 3\000"`.

**Example** `size SqliteFormat.headerMagic = 16`

### <a name="val-headersize"></a>`headerSize`

```sml
val headerSize : int
```

Size of the database file header in bytes (`100`).

**Example** `SqliteFormat.headerSize = 100`

### <a name="val-minpagesize"></a>`minPageSize`

```sml
val minPageSize : int
```

Minimum SQLite 3 page size (`512`).

**Example** `SqliteFormat.minPageSize = 512`

### <a name="val-maxpagesize"></a>`maxPageSize`

```sml
val maxPageSize : int
```

Maximum SQLite 3 page size (`65536`, encoded as `1` in the header).

**Example** `SqliteFormat.maxPageSize = 65536`

### <a name="val-lockbyteoffset"></a>`lockByteOffset`

```sml
val lockByteOffset : Position.int
```

Byte offset of the SQLite lock-byte page (`0x40000000 = 1073741824`).

**Example** `SqliteFormat.lockByteOffset = Position.fromInt 1073741824`

### <a name="val-journalmagic"></a>`journalMagic`

```sml
val journalMagic : Word8Vector.vector
```

The 8-byte rollback journal header magic `0xd9d505f920a163d7`.

### <a name="val-walmagicle"></a>`walMagicLe`

```sml
val walMagicLe : Word32.word
```

Little-endian WAL checksum magic (`0x377f0682`).

### <a name="val-walmagicbe"></a>`walMagicBe`

```sml
val walMagicBe : Word32.word
```

Big-endian WAL checksum magic (`0x377f0683`).

### <a name="val-walheadersize"></a>`walHeaderSize`

```sml
val walHeaderSize : int
```

WAL file header size (`32` bytes).

### <a name="val-walframeheadersize"></a>`walFrameHeaderSize`

```sml
val walFrameHeaderSize : int
```

WAL frame header size (`24` bytes).

### <a name="val-walindexhdrsize"></a>`walIndexHdrSize`

```sml
val walIndexHdrSize : int
```

WAL-index (`-shm`) header size (`136` bytes, including `aReadMark` and locks).

### <a name="type-db_header"></a>`db_header`

```sml
type db_header =
  {pageSize : int,
   writeVersion : int,
   readVersion : int,
   reservedSpace : int,
   maxEmbeddedPayloadFrac : int,
   minEmbeddedPayloadFrac : int,
   leafPayloadFrac : int,
   fileChangeCounter : Word32.word,
   databaseSizePages : Word32.word,
   firstFreelistTrunk : Word32.word,
   totalFreelistPages : Word32.word,
   schemaCookie : Word32.word,
   schemaFormat : Word32.word,
   defaultCacheSize : Int32.int,
   largestRootPage : Word32.word,
   textEncoding : SqliteValue.text_encoding,
   userVersion : Int32.int,
   incrementalVacuum : Word32.word,
   applicationId : Int32.int,
   versionValidFor : Word32.word,
   sqliteVersionNumber : Word32.word}
```

Decoded 100-byte SQLite 3 database file header (Page 1, bytes `0..99`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-db_header.pagesize"></a>`pageSize` | `int` |  |
| <a name="fld-db_header.writeversion"></a>`writeVersion` | `int` |  |
| <a name="fld-db_header.readversion"></a>`readVersion` | `int` |  |
| <a name="fld-db_header.reservedspace"></a>`reservedSpace` | `int` |  |
| <a name="fld-db_header.maxembeddedpayloadfrac"></a>`maxEmbeddedPayloadFrac` | `int` |  |
| <a name="fld-db_header.minembeddedpayloadfrac"></a>`minEmbeddedPayloadFrac` | `int` |  |
| <a name="fld-db_header.leafpayloadfrac"></a>`leafPayloadFrac` | `int` |  |
| <a name="fld-db_header.filechangecounter"></a>`fileChangeCounter` | `Word32.word` |  |
| <a name="fld-db_header.databasesizepages"></a>`databaseSizePages` | `Word32.word` |  |
| <a name="fld-db_header.firstfreelisttrunk"></a>`firstFreelistTrunk` | `Word32.word` |  |
| <a name="fld-db_header.totalfreelistpages"></a>`totalFreelistPages` | `Word32.word` |  |
| <a name="fld-db_header.schemacookie"></a>`schemaCookie` | `Word32.word` |  |
| <a name="fld-db_header.schemaformat"></a>`schemaFormat` | `Word32.word` |  |
| <a name="fld-db_header.defaultcachesize"></a>`defaultCacheSize` | `Int32.int` |  |
| <a name="fld-db_header.largestrootpage"></a>`largestRootPage` | `Word32.word` |  |
| <a name="fld-db_header.textencoding"></a>`textEncoding` | `SqliteValue.text_encoding` |  |
| <a name="fld-db_header.userversion"></a>`userVersion` | `Int32.int` |  |
| <a name="fld-db_header.incrementalvacuum"></a>`incrementalVacuum` | `Word32.word` |  |
| <a name="fld-db_header.applicationid"></a>`applicationId` | `Int32.int` |  |
| <a name="fld-db_header.versionvalidfor"></a>`versionValidFor` | `Word32.word` |  |
| <a name="fld-db_header.sqliteversionnumber"></a>`sqliteVersionNumber` | `Word32.word` |  |

### <a name="type-page_kind"></a>`page_kind`

```sml
datatype page_kind =
    InteriorIndex
  | InteriorTable
  | LeafIndex
  | LeafTable
```

The four SQLite 3 B-tree page types (`0x02`, `0x05`, `0x0A`, `0x0D`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interiorindex"></a>`InteriorIndex` |  |  |
| <a name="con-interiortable"></a>`InteriorTable` |  |  |
| <a name="con-leafindex"></a>`LeafIndex` |  |  |
| <a name="con-leaftable"></a>`LeafTable` |  |  |

### <a name="type-btree_page_header"></a>`btree_page_header`

```sml
type btree_page_header =
  {kind : page_kind,
   firstFreeblock : int,
   cellCount : int,
   cellContentStart : int,
   fragmentedFreeBytes : int,
   rightMostChild : Word32.word option}
```

Decoded 8-byte (leaf) or 12-byte (interior) B-tree page header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-btree_page_header.kind"></a>`kind` | `page_kind` |  |
| <a name="fld-btree_page_header.firstfreeblock"></a>`firstFreeblock` | `int` |  |
| <a name="fld-btree_page_header.cellcount"></a>`cellCount` | `int` |  |
| <a name="fld-btree_page_header.cellcontentstart"></a>`cellContentStart` | `int` |  |
| <a name="fld-btree_page_header.fragmentedfreebytes"></a>`fragmentedFreeBytes` | `int` |  |
| <a name="fld-btree_page_header.rightmostchild"></a>`rightMostChild` | `Word32.word option` |  |

### <a name="type-journal_header"></a>`journal_header`

```sml
type journal_header =
  {pageCount : Int32.int,
   nonce : Word32.word,
   initialDbPages : Word32.word,
   sectorSize : Word32.word,
   pageSize : Word32.word}
```

Decoded 28-byte rollback journal segment header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-journal_header.pagecount"></a>`pageCount` | `Int32.int` |  |
| <a name="fld-journal_header.nonce"></a>`nonce` | `Word32.word` |  |
| <a name="fld-journal_header.initialdbpages"></a>`initialDbPages` | `Word32.word` |  |
| <a name="fld-journal_header.sectorsize"></a>`sectorSize` | `Word32.word` |  |
| <a name="fld-journal_header.pagesize"></a>`pageSize` | `Word32.word` |  |

### <a name="type-wal_header"></a>`wal_header`

```sml
type wal_header =
  {magic : Word32.word,
   formatVersion : Word32.word,
   pageSize : Word32.word,
   checkpointSeq : Word32.word,
   salt1 : Word32.word,
   salt2 : Word32.word,
   checksum1 : Word32.word,
   checksum2 : Word32.word}
```

Decoded 32-byte Write-Ahead Log file header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wal_header.magic"></a>`magic` | `Word32.word` |  |
| <a name="fld-wal_header.formatversion"></a>`formatVersion` | `Word32.word` |  |
| <a name="fld-wal_header.pagesize"></a>`pageSize` | `Word32.word` |  |
| <a name="fld-wal_header.checkpointseq"></a>`checkpointSeq` | `Word32.word` |  |
| <a name="fld-wal_header.salt1"></a>`salt1` | `Word32.word` |  |
| <a name="fld-wal_header.salt2"></a>`salt2` | `Word32.word` |  |
| <a name="fld-wal_header.checksum1"></a>`checksum1` | `Word32.word` |  |
| <a name="fld-wal_header.checksum2"></a>`checksum2` | `Word32.word` |  |

### <a name="type-wal_frame_header"></a>`wal_frame_header`

```sml
type wal_frame_header =
  {pageNo : Word32.word,
   dbSizeAfterCommit : Word32.word,
   salt1 : Word32.word,
   salt2 : Word32.word,
   checksum1 : Word32.word,
   checksum2 : Word32.word}
```

Decoded 24-byte WAL frame header preceding each WAL page image.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wal_frame_header.pageno"></a>`pageNo` | `Word32.word` |  |
| <a name="fld-wal_frame_header.dbsizeaftercommit"></a>`dbSizeAfterCommit` | `Word32.word` |  |
| <a name="fld-wal_frame_header.salt1"></a>`salt1` | `Word32.word` |  |
| <a name="fld-wal_frame_header.salt2"></a>`salt2` | `Word32.word` |  |
| <a name="fld-wal_frame_header.checksum1"></a>`checksum1` | `Word32.word` |  |
| <a name="fld-wal_frame_header.checksum2"></a>`checksum2` | `Word32.word` |  |

### <a name="type-wal_index_header"></a>`wal_index_header`

```sml
type wal_index_header =
  {version : Word32.word,
   isInit : bool,
   bigEndCksum : bool,
   pageSize : int,
   mxFrame : Word32.word,
   nPage : Word32.word,
   frameCksum1 : Word32.word,
   frameCksum2 : Word32.word,
   salt1 : Word32.word,
   salt2 : Word32.word,
   cksum1 : Word32.word,
   cksum2 : Word32.word}
```

Decoded 48-byte WAL-index (`-shm`) header (stored twice as `hdr1`/`hdr2`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wal_index_header.version"></a>`version` | `Word32.word` |  |
| <a name="fld-wal_index_header.isinit"></a>`isInit` | `bool` |  |
| <a name="fld-wal_index_header.bigendcksum"></a>`bigEndCksum` | `bool` |  |
| <a name="fld-wal_index_header.pagesize"></a>`pageSize` | `int` |  |
| <a name="fld-wal_index_header.mxframe"></a>`mxFrame` | `Word32.word` |  |
| <a name="fld-wal_index_header.npage"></a>`nPage` | `Word32.word` |  |
| <a name="fld-wal_index_header.framecksum1"></a>`frameCksum1` | `Word32.word` |  |
| <a name="fld-wal_index_header.framecksum2"></a>`frameCksum2` | `Word32.word` |  |
| <a name="fld-wal_index_header.salt1"></a>`salt1` | `Word32.word` |  |
| <a name="fld-wal_index_header.salt2"></a>`salt2` | `Word32.word` |  |
| <a name="fld-wal_index_header.cksum1"></a>`cksum1` | `Word32.word` |  |
| <a name="fld-wal_index_header.cksum2"></a>`cksum2` | `Word32.word` |  |

### <a name="val-defaultheader"></a>`defaultHeader`

```sml
val defaultHeader : {pageSize : int, encoding : SqliteValue.text_encoding} -> db_header
```

`defaultHeader {pageSize, encoding}` builds a valid fresh SQLite 3.45
database header with schema format 4.

Raises [`FormatError`](#exn-formaterror) if `pageSize` is not a power of two in `512..65536`.

**Example** `#pageSize (SqliteFormat.defaultHeader {pageSize = 4096, encoding = SqliteValue.Utf8}) = 4096`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultheader.pagesize"></a>`pageSize` | `int` |  |
| <a name="fld-defaultheader.encoding"></a>`encoding` | `SqliteValue.text_encoding` |  |

### <a name="val-decodedbheader"></a>`decodeDbHeader`

```sml
val decodeDbHeader : Word8Vector.vector -> db_header
```

`decodeDbHeader bytes` parses the 100-byte database header.

Raises [`FormatError`](#exn-formaterror) if magic, page size, or payload fractions are invalid.

### <a name="val-encodedbheader"></a>`encodeDbHeader`

```sml
val encodeDbHeader : db_header -> Word8Vector.vector
```

`encodeDbHeader hdr` serializes `hdr` into exactly 100 bytes.

### <a name="val-encodevarint"></a>`encodeVarint`

```sml
val encodeVarint : Word64.word -> Word8Vector.vector
```

`encodeVarint w` encodes unsigned 64-bit `w` as a 1..9 byte SQLite varint.

**Example** `Word8Vector.length (SqliteFormat.encodeVarint 0w127) = 1`

### <a name="val-decodevarint"></a>`decodeVarint`

```sml
val decodeVarint : Word8Vector.vector * int -> Word64.word * int
```

`decodeVarint (v, off)` decodes a SQLite varint at `off`, returning
`(value, nextOffset)`.

Raises [`FormatError`](#exn-formaterror) on truncated input.

### <a name="val-encoderecord"></a>`encodeRecord`

```sml
val encodeRecord : SqliteValue.text_encoding * SqliteValue.value list -> Word8Vector.vector
```

`encodeRecord (enc, vals)` encodes a SQLite record payload (header +
serial types + big-endian values) in text encoding `enc`.

### <a name="val-decoderecord"></a>`decodeRecord`

```sml
val decodeRecord : SqliteValue.text_encoding * Word8Vector.vector -> SqliteValue.value list
```

`decodeRecord (enc, bytes)` decodes a SQLite record payload into its
column values. Raises [`FormatError`](#exn-formaterror) on corrupt serial types or truncation.

### <a name="val-decodepageheader"></a>`decodePageHeader`

```sml
val decodePageHeader : Word8Vector.vector * int -> btree_page_header
```

`decodePageHeader (page, hdrOff)` parses a B-tree page header (`hdrOff`
is `100` for Page 1 and `0` for all other pages).

### <a name="val-encodepageheader"></a>`encodePageHeader`

```sml
val encodePageHeader : btree_page_header -> Word8Vector.vector
```

`encodePageHeader hdr` encodes an 8-byte (leaf) or 12-byte (interior)
B-tree page header.

### <a name="val-pagechecksum"></a>`pageChecksum`

```sml
val pageChecksum : Word8Vector.vector * Word32.word -> Word32.word
```

`pageChecksum (page, nonce)` computes the SQLite rollback-journal checksum
over every 200th byte of `page` seeded with `nonce`.

### <a name="val-walchecksum"></a>`walChecksum`

```sml
val walChecksum : bool * Word8Vector.vector * int * int * (Word32.word * Word32.word)
                  -> Word32.word * Word32.word
```

`walChecksum (bigEnd, buf, off, len, prev)` updates the cumulative 64-bit
(`s0, s1`) WAL checksum over an 8-byte-multiple slice of `buf`.

### <a name="val-encodejournalheader"></a>`encodeJournalHeader`

```sml
val encodeJournalHeader : journal_header -> Word8Vector.vector
```

`encodeJournalHeader hdr` encodes a 28-byte rollback journal header.

### <a name="val-decodejournalheader"></a>`decodeJournalHeader`

```sml
val decodeJournalHeader : Word8Vector.vector -> journal_header option
```

`decodeJournalHeader buf` parses a rollback journal header, returning
`NONE` if the magic bytes do not match.

### <a name="val-encodewalheader"></a>`encodeWalHeader`

```sml
val encodeWalHeader : wal_header -> Word8Vector.vector
```

`encodeWalHeader hdr` encodes a 32-byte WAL file header with checksums.

### <a name="val-decodewalheader"></a>`decodeWalHeader`

```sml
val decodeWalHeader : Word8Vector.vector -> wal_header option
```

`decodeWalHeader buf` parses and checksum-verifies a 32-byte WAL header.

### <a name="val-encodewalframeheader"></a>`encodeWalFrameHeader`

```sml
val encodeWalFrameHeader : wal_frame_header -> Word8Vector.vector
```

`encodeWalFrameHeader hdr` encodes a 24-byte WAL frame header.

### <a name="val-decodewalframeheader"></a>`decodeWalFrameHeader`

```sml
val decodeWalFrameHeader : Word8Vector.vector * int -> wal_frame_header
```

`decodeWalFrameHeader (buf, off)` decodes a 24-byte WAL frame header.

### <a name="val-encodewalindexheader"></a>`encodeWalIndexHeader`

```sml
val encodeWalIndexHeader : wal_index_header -> Word8Vector.vector
```

`encodeWalIndexHeader hdr` encodes a 48-byte WAL-index header.

### <a name="val-decodewalindexheader"></a>`decodeWalIndexHeader`

```sml
val decodeWalIndexHeader : Word8Vector.vector * int -> wal_index_header option
```

`decodeWalIndexHeader (buf, off)` decodes and checksum-verifies a 48-byte
WAL-index header.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_format\_sig.sml; do not edit.</sub>
