(* file: lib/sqlite/sqlite_format_sig.sml *)
(* Binary codecs for the SQLite 3 database file format, Huffman-free big-endian
   varints, record payloads, B-tree page headers, rollback journals, WAL frames,
   and `-shm` WAL-index headers.

   Area: Databases *)
signature SQLITE_FORMAT =
sig
  (* Raised when a database, record, journal, or WAL structure is malformed. *)
  exception FormatError of string

  (* The 16-byte SQLite 3 magic header string `"SQLite format 3\000"`.

     Example: `size SqliteFormat.headerMagic = 16` *)
  val headerMagic : string

  (* Size of the database file header in bytes (`100`).

     Example: `SqliteFormat.headerSize = 100` *)
  val headerSize : int

  (* Minimum SQLite 3 page size (`512`).

     Example: `SqliteFormat.minPageSize = 512` *)
  val minPageSize : int

  (* Maximum SQLite 3 page size (`65536`, encoded as `1` in the header).

     Example: `SqliteFormat.maxPageSize = 65536` *)
  val maxPageSize : int

  (* Byte offset of the SQLite lock-byte page (`0x40000000 = 1073741824`).

     Example: `SqliteFormat.lockByteOffset = Position.fromInt 1073741824` *)
  val lockByteOffset : Position.int

  (* The 8-byte rollback journal header magic `0xd9d505f920a163d7`. *)
  val journalMagic : Word8Vector.vector

  (* Little-endian WAL checksum magic (`0x377f0682`). *)
  val walMagicLe : Word32.word

  (* Big-endian WAL checksum magic (`0x377f0683`). *)
  val walMagicBe : Word32.word

  (* WAL file header size (`32` bytes). *)
  val walHeaderSize : int

  (* WAL frame header size (`24` bytes). *)
  val walFrameHeaderSize : int

  (* WAL-index (`-shm`) header size (`136` bytes, including `aReadMark` and locks). *)
  val walIndexHdrSize : int

  (* Decoded 100-byte SQLite 3 database file header (Page 1, bytes `0..99`). *)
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

  (* The four SQLite 3 B-tree page types (`0x02`, `0x05`, `0x0A`, `0x0D`). *)
  datatype page_kind =
      InteriorIndex
    | InteriorTable
    | LeafIndex
    | LeafTable

  (* Decoded 8-byte (leaf) or 12-byte (interior) B-tree page header. *)
  type btree_page_header =
    {kind : page_kind,
     firstFreeblock : int,
     cellCount : int,
     cellContentStart : int,
     fragmentedFreeBytes : int,
     rightMostChild : Word32.word option}

  (* Decoded 28-byte rollback journal segment header. *)
  type journal_header =
    {pageCount : Int32.int,
     nonce : Word32.word,
     initialDbPages : Word32.word,
     sectorSize : Word32.word,
     pageSize : Word32.word}

  (* Decoded 32-byte Write-Ahead Log file header. *)
  type wal_header =
    {magic : Word32.word,
     formatVersion : Word32.word,
     pageSize : Word32.word,
     checkpointSeq : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  (* Decoded 24-byte WAL frame header preceding each WAL page image. *)
  type wal_frame_header =
    {pageNo : Word32.word,
     dbSizeAfterCommit : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  (* Decoded 48-byte WAL-index (`-shm`) header (stored twice as `hdr1`/`hdr2`). *)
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

  (* `defaultHeader {pageSize, encoding}` builds a valid fresh SQLite 3.45
     database header with schema format 4.

     Raises `FormatError` if `pageSize` is not a power of two in `512..65536`.

     Example: `#pageSize (SqliteFormat.defaultHeader {pageSize = 4096, encoding = SqliteValue.Utf8}) = 4096` *)
  val defaultHeader : {pageSize : int, encoding : SqliteValue.text_encoding} -> db_header

  (* `decodeDbHeader bytes` parses the 100-byte database header.

     Raises `FormatError` if magic, page size, or payload fractions are invalid. *)
  val decodeDbHeader : Word8Vector.vector -> db_header

  (* `encodeDbHeader hdr` serializes `hdr` into exactly 100 bytes. *)
  val encodeDbHeader : db_header -> Word8Vector.vector

  (* `encodeVarint w` encodes unsigned 64-bit `w` as a 1..9 byte SQLite varint.

     Example: `Word8Vector.length (SqliteFormat.encodeVarint 0w127) = 1` *)
  val encodeVarint : Word64.word -> Word8Vector.vector

  (* `decodeVarint (v, off)` decodes a SQLite varint at `off`, returning
     `(value, nextOffset)`.

     Raises `FormatError` on truncated input. *)
  val decodeVarint : Word8Vector.vector * int -> Word64.word * int

  (* `encodeRecord (enc, vals)` encodes a SQLite record payload (header +
     serial types + big-endian values) in text encoding `enc`. *)
  val encodeRecord : SqliteValue.text_encoding * SqliteValue.value list -> Word8Vector.vector

  (* `decodeRecord (enc, bytes)` decodes a SQLite record payload into its
     column values. Raises `FormatError` on corrupt serial types or truncation. *)
  val decodeRecord : SqliteValue.text_encoding * Word8Vector.vector -> SqliteValue.value list

  (* `decodePageHeader (page, hdrOff)` parses a B-tree page header (`hdrOff`
     is `100` for Page 1 and `0` for all other pages). *)
  val decodePageHeader : Word8Vector.vector * int -> btree_page_header

  (* `encodePageHeader hdr` encodes an 8-byte (leaf) or 12-byte (interior)
     B-tree page header. *)
  val encodePageHeader : btree_page_header -> Word8Vector.vector

  (* `pageChecksum (page, nonce)` computes the SQLite rollback-journal checksum
     over every 200th byte of `page` seeded with `nonce`. *)
  val pageChecksum : Word8Vector.vector * Word32.word -> Word32.word

  (* `walChecksum (bigEnd, buf, off, len, prev)` updates the cumulative 64-bit
     (`s0, s1`) WAL checksum over an 8-byte-multiple slice of `buf`. *)
  val walChecksum : bool * Word8Vector.vector * int * int * (Word32.word * Word32.word)
                    -> Word32.word * Word32.word

  (* `encodeJournalHeader hdr` encodes a 28-byte rollback journal header. *)
  val encodeJournalHeader : journal_header -> Word8Vector.vector

  (* `decodeJournalHeader buf` parses a rollback journal header, returning
     `NONE` if the magic bytes do not match. *)
  val decodeJournalHeader : Word8Vector.vector -> journal_header option

  (* `encodeWalHeader hdr` encodes a 32-byte WAL file header with checksums. *)
  val encodeWalHeader : wal_header -> Word8Vector.vector

  (* `decodeWalHeader buf` parses and checksum-verifies a 32-byte WAL header. *)
  val decodeWalHeader : Word8Vector.vector -> wal_header option

  (* `encodeWalFrameHeader hdr` encodes a 24-byte WAL frame header. *)
  val encodeWalFrameHeader : wal_frame_header -> Word8Vector.vector

  (* `decodeWalFrameHeader (buf, off)` decodes a 24-byte WAL frame header. *)
  val decodeWalFrameHeader : Word8Vector.vector * int -> wal_frame_header

  (* `encodeWalIndexHeader hdr` encodes a 48-byte WAL-index header. *)
  val encodeWalIndexHeader : wal_index_header -> Word8Vector.vector

  (* `decodeWalIndexHeader (buf, off)` decodes and checksum-verifies a 48-byte
     WAL-index header. *)
  val decodeWalIndexHeader : Word8Vector.vector * int -> wal_index_header option
end
