(* TAR wire-format types and codecs for V7, USTAR, OldGNU, GNU, PAX, and STAR.

   Handles octal and GNU base-256 numerics, unsigned and signed header
   checksums, PAX `'x'`/`'g'` key-value records (nanosecond timestamps, xattrs,
   custom records), GNU `'L'`/`'K'` long names and links, and all four GNU
   sparse formats (OldGNU `'S'`, PAX 0.0, 0.1, 1.0).

   Area: Compression and archives *)
signature TAR_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* Raised on malformed TAR header blocks, PAX records, or sparse maps. *)
  exception FormatError of {kind : string, message : string}

  (* Standard TAR 512-byte block size. *)
  val blockSize : int

  (* TAR archive dialect. *)
  datatype format =
      FormatV7
    | FormatUstar
    | FormatOldGnu
    | FormatGnu
    | FormatPax
    | FormatStar

  (* Logical TAR member type (`typeflag` byte). *)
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

  (* One allocated data region inside a sparse TAR file. *)
  type sparse_entry = {
    offset : IntInf.int,
    length : IntInf.int
  }

  (* Decoded logical TAR entry metadata (after merging `'g'`/`'x'`/`'L'`/`'K'`/sparse headers). *)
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

  (* Raw parsed 512-byte block before merging metadata extensions (`'x'`, `'g'`, `'L'`, `'K'`). *)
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

  (* ---- Block, Checksum, PAX & Sparse Codecs ---- *)

  (* `isZeroBlock v` is `true` iff all 512 bytes of `v` are `0w0`. *)
  val isZeroBlock : Word8Vector.vector -> bool

  (* `padToBlock n` rounds byte count `n` up to the next multiple of `512`.

     Example: `padToBlock (IntInf.fromInt 513) = IntInf.fromInt 1024` *)
  val padToBlock : IntInf.int -> IntInf.int

  (* `formatName f` returns a human-readable dialect label (`"PAX"`, `"USTAR"`, `"GNU"`, ...). *)
  val formatName : format -> string

  (* `entryTypeChar t` returns the single-character `typeflag` representation for `t`. *)
  val entryTypeChar : entry_type -> char

  (* `hasPayloadData t` is `true` iff entries of type `t` carry payload blocks in the archive. *)
  val hasPayloadData : entry_type -> bool

  (* `parseRawBlock block512` parses and checksum-verifies one 512-byte TAR header block. *)
  val parseRawBlock : Word8Vector.vector -> raw_block

  (* `parseOldGnuSparseExt block512` parses one 512-byte OldGNU sparse extension block (up to 21 entries + `extended` flag). *)
  val parseOldGnuSparseExt : Word8Vector.vector -> {entries : sparse_entry list, extended : bool}

  (* `parsePaxRecords {data, maxRecords}` parses a PAX `'x'` or `'g'` payload into `(key, value)` pairs.

     Example: `parsePaxRecords {data = Byte.stringToBytes "10 path=a\n", maxRecords = 64} = [("path", "a")]` *)
  val parsePaxRecords : {data : Word8Vector.vector, maxRecords : int} -> (string * string) list

  (* `encodePaxRecords recs` serializes `(key, value)` pairs into exact length-prefixed PAX records. *)
  val encodePaxRecords : (string * string) list -> Word8Vector.vector

  (* `parsePaxTimestamp s` parses a PAX decimal Unix timestamp (with optional sign and nanoseconds) into `DateTime.instant`. *)
  val parsePaxTimestamp : string -> DateTime.instant option

  (* `formatPaxTimestamp inst` formats `DateTime.instant` as a minimal canonical PAX decimal timestamp. *)
  val formatPaxTimestamp : DateTime.instant -> string

  (* `validateSparseMap {entries, realSize, physicalSize, maxEntries}` verifies monotonicity, non-overlap, and bounds of a sparse map. *)
  val validateSparseMap : {
    entries : sparse_entry list,
    realSize : IntInf.int,
    physicalSize : IntInf.int,
    maxEntries : int
  } -> unit

  (* `encodePaxSparse10Prefix entries` encodes a GNU PAX 1.0 sparse map prefix padded to a 512-byte block boundary. *)
  val encodePaxSparse10Prefix : sparse_entry list -> Word8Vector.vector

  (* `parsePaxSparse10Prefix {data, maxEntries}` parses a GNU PAX 1.0 sparse map prefix, returning `(entries, dataOffset)`. *)
  val parsePaxSparse10Prefix : {data : Word8Vector.vector, maxEntries : int} -> sparse_entry list * int

  (* `applyMetadata args` merges global/local PAX, GNU long name/link, and OldGNU sparse metadata onto `base`. *)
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

  (* `encodeHeaderBlocks {format, header}` encodes one logical TAR entry (emitting `'x'`/`'L'`/`'K'` headers when needed) into 512-byte-aligned bytes. *)
  val encodeHeaderBlocks : {format : format, header : header} -> Word8Vector.vector

  (* `endOfArchiveBlocks` is the standard 1024-byte (two zero blocks) TAR End-Of-Archive trailer. *)
  val endOfArchiveBlocks : Word8Vector.vector

  (* `isRootDotPath s` is `true` for canonical `"."` / `"./"` root directory entries produced by `tar -cf a.tar .`.

     Example: `isRootDotPath "./" andalso not (isRootDotPath "../")` *)
  val isRootDotPath : string -> bool

  (* `validateSafePath name` validates and normalizes a TAR member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
