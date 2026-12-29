(* Safe-by-default random-access ZIP reader, validator, and one-shot creator.

   Supports PKWARE APPNOTE 6.3.10, ZIP64, ISO/IEC 21320-1, and Store / Deflate /
   Deflate64 / BZip2 / LZMA / Zstd compression methods.

   Area: Compression and archives *)
signature ZIP =
sig
  (* An open random-access ZIP archive backed by `ByteSource.source`. *)
  type archive

  (* Structured failure categories raised by `Zip`, `ZipStream`, `ZipEditor`, and `ZipFs`. *)
  datatype error_kind =
      NotAZip
    | Truncated
    | CorruptHeader
    | CorruptCentralDirectory
    | CorruptExtraField
    | LocalCentralMismatch
    | OverlappingEntries
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | CodecLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption
    | MultiDiskUnsupported
    | PasswordRequired
    | WrongPassword
    | AuthenticationFailed
    | Iso21320Violation
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception ZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Pluggable streaming decompression codec for custom/override ZIP methods. *)
  type stream_decoder = {
    feed : Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool},
    finish : unit -> unit
  }

  (* Pluggable streaming compression codec for custom/override ZIP methods. *)
  type stream_encoder = {
    feed : Word8VectorSlice.slice -> Word8Vector.vector,
    finish : unit -> Word8Vector.vector
  }

  (* Custom compression method registration entry. *)
  type codec = {
    name : string,
    newDecoder : IntInf.int option -> stream_decoder,
    newEncoder : (Deflate.level -> stream_encoder) option
  }

  (* Resource and security limits enforced during archive open, read, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxLzmaDictBytes : int option,
    maxZstdWindowBytes : IntInf.int option,
    maxExtraBytes : int,
    maxCommentBytes : int,
    allowOverlappingEntries : bool,
    allowDuplicateNames : bool,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    checkLocalCentralConsistency : bool,
    iso21320Only : bool
  }

  (* Safe general-purpose default limits (forbids overlaps and local/central mismatches, allows SFX prefix). *)
  val defaultLimits : limits

  (* Strict PKWARE limits (also forbids duplicates, prefix bytes, and trailing bytes). *)
  val strictLimits : limits

  (* ISO/IEC 21320-1:2015 Document Container File limits (Store/Deflate only, no encryption, no prefix/trailing bytes). *)
  val iso21320Limits : limits

  (* Lenient forensic recovery limits (permits duplicates and trailing bytes while retaining memory caps). *)
  val lenientLimits : limits

  (* Options for opening and reading a ZIP archive. *)
  type read_options = {
    limits : limits,
    legacyEncoding : Encoding.scheme,
    utf8Mode : Encoding.error_mode,
    codecs : (int * codec) list
  }

  (* Default read options: `defaultLimits`, `Encoding.Cp437`, `Encoding.Strict`, no custom codecs. *)
  val defaultReadOptions : read_options

  (* Metadata for one entry from the Central Directory. *)
  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    versionMadeBy : int,
    versionNeeded : int,
    hostOs : ZipFormat.host_os,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    localHeaderOffset : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    internalAttrs : int,
    externalAttrs : Word32.word,
    unixMode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    extra : ZipFormat.extra_field list,
    rawExtra : Word8Vector.vector,
    isZip64 : bool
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
    iso21320Valid : bool,
    issues : validation_issue list
  }

  (* Options for creating or writing a ZIP archive. *)
  type write_options = {
    defaultMethod : ZipFormat.method,
    deflateLevel : Deflate.level,
    bzip2BlockSize : int,
    lzmaProps : Lzma.props,
    zstdOptions : Zstd.encode_options,
    comment : string,
    prefix : Word8Vector.vector,
    forceZip64 : bool,
    useDataDescriptor : bool,
    emitExtendedTimestamp : bool,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    rngSeed : Word64.word option,
    codecs : (int * codec) list
  }

  (* Default write options: `ZipFormat.Deflate`, `Deflate.Default`, extended timestamps enabled. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible build write options: sorted entries, fixed 1980-01-01 DOS epoch, canonical permissions. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    mtime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    externalAttrs : Word32.word option,
    comment : string,
    extra : ZipFormat.extra_field list,
    encryption : (ZipFormat.encryption * string) option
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

  (* `openBytes data` opens an in-memory ZIP archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory ZIP archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens a random-access disk ZIP archive under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens a random-access disk ZIP archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens a ZIP archive backed by `src` under `opts`. *)
  val openSource : read_options -> ByteSource.source -> archive

  (* `close arch` closes the underlying `ByteSource.source` of `arch` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes it cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `comment arch` returns the decoded archive comment string. *)
  val comment : archive -> string

  (* `rawComment arch` returns the raw archive comment bytes. *)
  val rawComment : archive -> Word8Vector.vector

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before the first ZIP record. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` reads and returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `isZip64 arch` is `true` iff `arch` uses a ZIP64 End of Central Directory record or any ZIP64 entry. *)
  val isZip64 : archive -> bool

  (* `entryCount arch` returns the number of entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all entries of `arch` in Central Directory order. *)
  val entries : archive -> entry list

  (* `entryAt (arch, i)` returns the `i`-th entry (0-based) of `arch`.

     Raises: `Subscript` if `i < 0` or `i >= entryCount arch`. *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last Central Directory entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all Central Directory entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `effectiveUtcTime e` returns `#utcTime e` if present, otherwise interprets `#dosTime e` as UTC. *)
  val effectiveUtcTime : entry -> DateTime.instant

  (* `validate arch` performs a non-throwing structural, security, and ISO/IEC 21320-1 audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` streams and verifies CRC-32 and sizes for every unencrypted entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders a human-readable `zipinfo`-style inspection table as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` decompresses, verifies CRC-32 and size, and returns the payload of `e`.

     Example: `let val z = createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}] val a = openBytes z in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryWithPassword (arch, e, pw)` decrypts, decompresses, and verifies `e` with password `pw`. *)
  val readEntryWithPassword : archive * entry * string -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and validates it as UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32 at completion. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamEntryWithPassword (arch, e, pw, emit)` decrypts and streams `e` to `emit` in constant memory. *)
  val streamEntryWithPassword : archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit

  (* `readRawCompressed (arch, e)` returns the exact raw compressed payload bytes of `e` without decompressing. *)
  val readRawCompressed : archive * entry -> Word8Vector.vector

  (* `streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory. *)
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete ZIP archive in memory from `specs`. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete ZIP archive directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit
end
