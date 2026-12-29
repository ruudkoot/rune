(* Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader,
   validator, inspector, and creator.

   Supports Header Levels 0-3, standard and classic compression codecs,
   Shift_JIS-safe filenames, SFX stubs, and 64-bit sizes.

   Area: Compression and archives *)
signature LHA =
sig
  (* An open random-access LHA archive backed by `ByteSource.source`. *)
  type archive

  (* Structured failure categories raised by `Lha`, `LhaStream`, `LhaEditor`, and `LhaFs`. *)
  datatype error_kind =
      NotAnLha
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of string
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception LhaError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, read, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxExtendedHeaders : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 1 MiB, caps sizes/ratio/headers). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and duplicate names). *)
  val strictLimits : limits

  (* Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk while keeping memory caps). *)
  val lenientLimits : limits

  (* Options for opening and reading an LHA archive. *)
  type read_options = {
    limits : limits,
    defaultEncoding : Encoding.scheme,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeDosCase : bool
  }

  (* Default read options: `defaultLimits`, `Encoding.ShiftJis` fallback (UTF-8 sniffed first), `Encoding.Strict`, case preserved. *)
  val defaultReadOptions : read_options

  (* Metadata for one entry indexed in an LHA archive. *)
  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : LhaFormat.header,
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method,
    level : LhaFormat.header_level,
    hostOs : LhaFormat.host_os,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string
  }

  (* Severity of an archive validation finding (shared with `ArchiveFs`). *)
  datatype issue_severity = datatype ArchiveFs.issue_severity

  (* One structured finding returned by `validate` or `verifyAll`. *)
  type validation_issue = {
    severity : issue_severity,
    kind : error_kind,
    entry : string option,
    message : string
  }

  (* Summary returned by `validate`. *)
  type validation_report = {
    valid : bool,
    issues : validation_issue list
  }

  (* Options for creating or writing an LHA archive. *)
  type write_options = {
    headerLevel : LhaFormat.header_level,
    defaultMethod : LhaFormat.method,
    fallbackToStore : bool,
    hostOs : LhaFormat.host_os,
    encoding : Encoding.scheme,
    emitCodepage : bool,
    emitWindowsTimestamps : bool,
    emit64BitSizes : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    maxStreamBufferBytes : int
  }

  (* Default write options: `Level2`, `Lh5`, `fallbackToStore = true`, `Unix`, `Utf8`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `Level2`, `Lh5`, pinned 1980-01-01 epoch, canonical Unix permissions. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method option,
    level : LhaFormat.header_level option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    dosAttrs : Word8.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string,
    extraHeaders : LhaFormat.ext_header list
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory LHA archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory LHA archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk LHA archive under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk LHA archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens an LHA archive backed by `src` under `opts`. *)
  val openSource : read_options -> ByteSource.source -> archive

  (* `close arch` closes the underlying `ByteSource.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before the first LHA header. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `entryCount arch` returns the number of entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entryAt (arch, i)` returns the `i`-th entry (0-based).

     Raises: `Subscript` if `i < 0` or `i >= entryCount arch`. *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch). *)
  val effectiveUtcTime : entry -> DateTime.instant

  (* `validate arch` performs a non-throwing structural and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` streams and verifies CRC-16-IBM and sizes for every entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders an `lha lv`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` decompresses, verifies CRC-16-IBM and size, and returns the payload of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-16-IBM at completion. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `readRawCompressed (arch, e)` returns the raw compressed payload bytes of `e` without decompressing. *)
  val readRawCompressed : archive * entry -> Word8Vector.vector

  (* `streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory. *)
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete LHA archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete LHA archive directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit
end
