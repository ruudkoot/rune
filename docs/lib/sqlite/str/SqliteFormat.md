# structure SqliteFormat

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **SqliteFormat**

|  |  |
| --- | --- |
| Signature | [`SQLITE_FORMAT`](../sig/SQLITE_FORMAT.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_format.sml](../../../../lib/sqlite/sqlite_format.sml) |

## Synopsis

```sml
structure SqliteFormat :> SQLITE_FORMAT
```

Binary codecs for the SQLite 3 database file format, Huffman-free big-endian
varints, record payloads, B-tree page headers, rollback journals, WAL frames,
and `-shm` WAL-index headers.

## Members

What each means is on [`SQLITE_FORMAT`](../sig/SQLITE_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`btree_page_header`](../sig/SQLITE_FORMAT.md#type-btree_page_header) | `{cellContentStart : int, cellCount : int, firstFreeblock : int, fragmentedFreeBytes : int, kind : page_kind, rightMostChild : Word32.word option}` |
| type | [`db_header`](../sig/SQLITE_FORMAT.md#type-db_header) | `{applicationId : Int32.int, databaseSizePages : Word32.word, defaultCacheSize : Int32.int, fileChangeCounter : Word32.word, firstFreelistTrunk : Word32.word, incrementalVacuum : Word32.word, largestRootPage : Word32.word, leafPayloadFrac : int, maxEmbeddedPayloadFrac : int, minEmbeddedPayloadFrac : int, pageSize : int, readVersion : int, reservedSpace : int, schemaCookie : Word32.word, schemaFormat : Word32.word, sqliteVersionNumber : Word32.word, textEncoding : SqliteValue.text_encoding, totalFreelistPages : Word32.word, userVersion : Int32.int, versionValidFor : Word32.word, writeVersion : int}` |
| type | [`journal_header`](../sig/SQLITE_FORMAT.md#type-journal_header) | `{initialDbPages : Word32.word, nonce : Word32.word, pageCount : Int32.int, pageSize : Word32.word, sectorSize : Word32.word}` |
| datatype | [`page_kind`](../sig/SQLITE_FORMAT.md#type-page_kind) | `InteriorIndex` &#124; `InteriorTable` &#124; `LeafIndex` &#124; `LeafTable` |
| type | [`wal_frame_header`](../sig/SQLITE_FORMAT.md#type-wal_frame_header) | `{checksum1 : Word32.word, checksum2 : Word32.word, dbSizeAfterCommit : Word32.word, pageNo : Word32.word, salt1 : Word32.word, salt2 : Word32.word}` |
| type | [`wal_header`](../sig/SQLITE_FORMAT.md#type-wal_header) | `{checkpointSeq : Word32.word, checksum1 : Word32.word, checksum2 : Word32.word, formatVersion : Word32.word, magic : Word32.word, pageSize : Word32.word, salt1 : Word32.word, salt2 : Word32.word}` |
| type | [`wal_index_header`](../sig/SQLITE_FORMAT.md#type-wal_index_header) | `{bigEndCksum : bool, cksum1 : Word32.word, cksum2 : Word32.word, frameCksum1 : Word32.word, frameCksum2 : Word32.word, isInit : bool, mxFrame : Word32.word, nPage : Word32.word, pageSize : int, salt1 : Word32.word, salt2 : Word32.word, version : Word32.word}` |
| exception | [`FormatError`](../sig/SQLITE_FORMAT.md#exn-formaterror) | `of string` |
| val | [`decodeDbHeader`](../sig/SQLITE_FORMAT.md#val-decodedbheader) | `Word8Vector.vector -> db_header` |
| val | [`decodeJournalHeader`](../sig/SQLITE_FORMAT.md#val-decodejournalheader) | `Word8Vector.vector -> journal_header option` |
| val | [`decodePageHeader`](../sig/SQLITE_FORMAT.md#val-decodepageheader) | `Word8Vector.vector * int -> btree_page_header` |
| val | [`decodeRecord`](../sig/SQLITE_FORMAT.md#val-decoderecord) | `SqliteValue.text_encoding * Word8Vector.vector -> SqliteValue.value list` |
| val | [`decodeVarint`](../sig/SQLITE_FORMAT.md#val-decodevarint) | `Word8Vector.vector * int -> Word64.word * int` |
| val | [`decodeWalFrameHeader`](../sig/SQLITE_FORMAT.md#val-decodewalframeheader) | `Word8Vector.vector * int -> wal_frame_header` |
| val | [`decodeWalHeader`](../sig/SQLITE_FORMAT.md#val-decodewalheader) | `Word8Vector.vector -> wal_header option` |
| val | [`decodeWalIndexHeader`](../sig/SQLITE_FORMAT.md#val-decodewalindexheader) | `Word8Vector.vector * int -> wal_index_header option` |
| val | [`defaultHeader`](../sig/SQLITE_FORMAT.md#val-defaultheader) | `{encoding : SqliteValue.text_encoding, pageSize : int} -> db_header` |
| val | [`encodeDbHeader`](../sig/SQLITE_FORMAT.md#val-encodedbheader) | `db_header -> Word8Vector.vector` |
| val | [`encodeJournalHeader`](../sig/SQLITE_FORMAT.md#val-encodejournalheader) | `journal_header -> Word8Vector.vector` |
| val | [`encodePageHeader`](../sig/SQLITE_FORMAT.md#val-encodepageheader) | `btree_page_header -> Word8Vector.vector` |
| val | [`encodeRecord`](../sig/SQLITE_FORMAT.md#val-encoderecord) | `SqliteValue.text_encoding * SqliteValue.value list -> Word8Vector.vector` |
| val | [`encodeVarint`](../sig/SQLITE_FORMAT.md#val-encodevarint) | `Word64.word -> Word8Vector.vector` |
| val | [`encodeWalFrameHeader`](../sig/SQLITE_FORMAT.md#val-encodewalframeheader) | `wal_frame_header -> Word8Vector.vector` |
| val | [`encodeWalHeader`](../sig/SQLITE_FORMAT.md#val-encodewalheader) | `wal_header -> Word8Vector.vector` |
| val | [`encodeWalIndexHeader`](../sig/SQLITE_FORMAT.md#val-encodewalindexheader) | `wal_index_header -> Word8Vector.vector` |
| val | [`headerMagic`](../sig/SQLITE_FORMAT.md#val-headermagic) | `string` |
| val | [`headerSize`](../sig/SQLITE_FORMAT.md#val-headersize) | `int` |
| val | [`journalMagic`](../sig/SQLITE_FORMAT.md#val-journalmagic) | `Word8Vector.vector` |
| val | [`lockByteOffset`](../sig/SQLITE_FORMAT.md#val-lockbyteoffset) | `Position.int` |
| val | [`maxPageSize`](../sig/SQLITE_FORMAT.md#val-maxpagesize) | `int` |
| val | [`minPageSize`](../sig/SQLITE_FORMAT.md#val-minpagesize) | `int` |
| val | [`pageChecksum`](../sig/SQLITE_FORMAT.md#val-pagechecksum) | `Word8Vector.vector * Word32.word -> Word32.word` |
| val | [`walChecksum`](../sig/SQLITE_FORMAT.md#val-walchecksum) | `bool * Word8Vector.vector * int * int * (Word32.word * Word32.word) -> Word32.word * Word32.word` |
| val | [`walFrameHeaderSize`](../sig/SQLITE_FORMAT.md#val-walframeheadersize) | `int` |
| val | [`walHeaderSize`](../sig/SQLITE_FORMAT.md#val-walheadersize) | `int` |
| val | [`walIndexHdrSize`](../sig/SQLITE_FORMAT.md#val-walindexhdrsize) | `int` |
| val | [`walMagicBe`](../sig/SQLITE_FORMAT.md#val-walmagicbe) | `Word32.word` |
| val | [`walMagicLe`](../sig/SQLITE_FORMAT.md#val-walmagicle) | `Word32.word` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_format.sml; do not edit.</sub>
