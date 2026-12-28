(* Safe-by-default random-access ARJ archive reader, validator, inspector,
   multi-volume and chapter query engine, and one-shot creator.

   Area: Compression and archives *)
signature ARJ =
sig
  (* An open random-access single- or multi-volume ARJ archive backed by `ByteSource.source`. *)
  type archive

  (* Structured failure categories raised by `Arj`, `ArjStream`, `ArjEditor`, and `ArjFs`. *)
  datatype error_kind =
      NotAnArj
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | CorruptMultiVolume
    | CorruptChapter
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption of int
    | PasswordRequired
    | WrongPassword
    | SecurityEnvelopeError
    | ProtectErrorKind
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception ArjError of {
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
    maxExtendedHeaderBytes : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    allowEncrypted : bool,
    strictLzssDistances : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 1 MiB, caps sizes/ratio/headers). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and non-chapter duplicate names). *)
  val strictLimits : limits

  (* Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk and legacy quirks while keeping memory caps). *)
  val lenientLimits : limits

  (* Options for opening and reading an ARJ archive. *)
  type read_options = {
    limits : limits,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeTextMode : bool
  }

  (* Default read options: `defaultLimits`, auto CP437/Windows-1252 per `ANSICP_FLAG`, `Encoding.Strict`, raw bytes by default. *)
  val defaultReadOptions : read_options

  (* One physical volume fragment of a (possibly split) archive entry. *)
  type fragment = {
    volumeIndex : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    extFilePos : IntInf.int,
    crc32 : Word32.word,
    continuedFromPrev : bool,
    continuedToNext : bool
  }

  (* One logical entry in an ARJ archive (reassembled across volumes when split). *)
  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method,
    encryption : ArjFormat.encryption,
    flags : ArjFormat.local_flags,
    hostOs : ArjFormat.host_os,
    archiverVer : int,
    minVerToExtract : int,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    fileMode : Word32.word,
    unixMode : Word32.word option,
    firstChapter : int,
    lastChapter : int,
    extendedHeaders : ArjFormat.ext_header list,
    unixSpecial : ArjFormat.ux_special option,
    ownerName : {user : string, group : string option} option,
    ownerNumeric : {uid : Word32.word, gid : Word32.word} option,
    fragments : fragment list
  }

  (* Chapter metadata recorded in an ARJ 2.50+ chapter archive. *)
  type chapter_info = {
    chapter : int,
    label : string,
    timestamp : DateTime.instant option,
    entryCount : int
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
    hasProtection : bool,
    hasSecurityEnvelope : bool,
    volumeCount : int,
    chapterCount : int,
    issues : validation_issue list
  }

  (* Options for creating or writing an ARJ archive. *)
  type write_options = {
    archiveName : string,
    comment : string,
    defaultMethod : ArjFormat.method,
    fallbackToStore : bool,
    hostOs : ArjFormat.host_os,
    encoding : Encoding.scheme,
    ansiCodepage : bool,
    emitR9Timestamps : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option,
    protectionFactor : int option,
    maxStreamBufferBytes : int
  }

  (* Default write options: `CompressedMost` (Method 1), `fallbackToStore = true`, `Unix` host OS, `R9_HDR_SIZE` timestamps. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, pinned 1980-01-01 DOS epoch, canonical permissions, deterministic modifier. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    fileMode : Word32.word option,
    comment : string,
    extendedHeaders : ArjFormat.ext_header list,
    firstChapter : int,
    lastChapter : int,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option
  }

  (* `makeEntryHeader name` builds a default binary-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile` / `createVolumes`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory ARJ archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory ARJ archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens a single-volume on-disk ARJ archive under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens a single-volume on-disk ARJ archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens an ARJ archive backed by `src` under `opts`. *)
  val openSource : read_options -> ByteSource.source -> archive

  (* `openVolumes opts srcs` opens an ordered multi-volume ARJ archive sequence (primary volume followed by continuations). *)
  val openVolumes : read_options -> ByteSource.source list -> archive

  (* `openVolumeFiles opts paths` opens an ordered list of on-disk ARJ volume files. *)
  val openVolumeFiles : read_options -> string list -> archive

  (* `discoverVolumePaths firstPath` locates `firstPath` and any consecutive sibling volumes (`.a01`, `.a02`, ..., `.a99`, `.b00`, ...). *)
  val discoverVolumePaths : string -> string list

  (* `close arch` closes all underlying `ByteSource.source` handles (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `mainHeader arch` returns the parsed Archive Main Header of volume 0. *)
  val mainHeader : archive -> ArjFormat.main_header

  (* `volumeMainHeaders arch` returns the parsed Main Headers of all opened volumes in order. *)
  val volumeMainHeaders : archive -> ArjFormat.main_header list

  (* `archiveName arch` returns the archive filename recorded in the Main Header. *)
  val archiveName : archive -> string

  (* `comment arch` returns the decoded archive comment from the Main Header. *)
  val comment : archive -> string

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before the Main Header. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `protectionInfo arch` inspects any embedded ARJ-PROTECT recovery record on volume 0. *)
  val protectionInfo : archive -> ArjProtect.info option

  (* `chapterCount arch` returns the number of chapters recorded in `arch` (`0` for non-chapter archives). *)
  val chapterCount : archive -> int

  (* `chapters arch` returns metadata for each chapter present in `arch`. *)
  val chapters : archive -> chapter_info list

  (* `entryCount arch` returns the number of logical entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all logical entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entriesInChapter (arch, chap)` returns all logical entries active in chapter `chap`. *)
  val entriesInChapter : archive * int -> entry list

  (* `entryAt (arch, i)` returns the `i`-th logical entry (0-based).

     Raises: `Subscript` if `i < 0` or `i >= entryCount arch`. *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last logical entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all logical entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch). *)
  val effectiveUtcTime : entry -> DateTime.instant

  (* `validate arch` performs a non-throwing structural, multi-volume, chapter, and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` streams and verifies CRC-32 and sizes for every unencrypted entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders an `arj v`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` decompresses, reassembles fragments if multi-volume, verifies CRC-32 and size, and returns the payload of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryWithPassword (arch, e, pw)` decrypts, decompresses, and verifies `e` with password `pw`. *)
  val readEntryWithPassword : archive * entry * string -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e`, applies CRLF->LF normalization when `#fileType e = ArjFormat.Text`, and returns UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32 at completion. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamEntryWithPassword (arch, e, pw, emit)` decrypts and streams `e` to `emit` in constant memory. *)
  val streamEntryWithPassword : archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit

  (* `readRawCompressed (arch, e)` returns the raw compressed (and possibly encrypted) payload bytes of a single-fragment entry `e`. *)
  val readRawCompressed : archive * entry -> Word8Vector.vector

  (* `streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory. *)
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete single-volume ARJ archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete single-volume ARJ archive directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit

  (* `createVolumes opts {maxVolumeBytes, specs}` builds a multi-volume ARJ archive split at `maxVolumeBytes` (`>= 10000`).

     Returns the ordered volume byte vectors `[vol0, vol1, ...]`. *)
  val createVolumes : write_options -> {maxVolumeBytes : IntInf.int, specs : entry_spec list} -> Word8Vector.vector list
end
