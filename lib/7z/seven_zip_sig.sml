(* Safe-by-default random-access 7z archive reader, multi-volume opener,
   validator, single-pass solid extractor, and creator.

   Supports LZMA2, LZMA1, PPMd, BZip2, Deflate, Deflate64, Zstd, Copy,
   11 BCJ/Delta/Swap filters plus 4-stream BCJ2, 7zAES encrypted payloads and
   headers, POSIX symlinks, SFX stubs, and reproducible builds.

   Area: Compression and archives *)
signature SEVEN_ZIP =
sig
  (* An open random-access 7z archive backed by `ByteSource.source`. *)
  type archive

  (* Structured failure categories raised by `SevenZip`, `SevenZipStream`, `SevenZipEditor`, and `SevenZipFs`. *)
  datatype error_kind =
      NotA7z
    | Truncated
    | CorruptHeader
    | CorruptFolder
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | KdfLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | PasswordRequired
    | WrongPassword
    | UnsupportedMethod of string
    | IoError

  (* Raised on malformed archives, security-limit violations, bad passwords, or I/O errors. *)
  exception SevenZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, decode, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxFolderUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxHeaderChainDepth : int,
    maxCodersPerFolder : int,
    maxDictSize : int,
    maxPpmdMemBytes : int,
    maxKdfCyclesPower : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 4 MiB, caps dict/PPMd/KDF/header/folder/ratio). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and duplicate names). *)
  val strictLimits : limits

  (* Lenient recovery limits (larger SFX scan and caps while preserving OOM & KDF guards). *)
  val lenientLimits : limits

  (* Options for opening and reading a 7z archive. *)
  type read_options = {
    limits : limits,
    password : string option
  }

  (* Default read options: `defaultLimits`, `password = NONE`. *)
  val defaultReadOptions : read_options

  (* Metadata for one solid or non-solid Folder inside an open 7z archive. *)
  type folder_info = {
    index : int,
    packOffset : IntInf.int,
    packSizes : IntInf.int list,
    totalPackSize : IntInf.int,
    unpackSize : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    numEntries : int,
    folder : SevenZipFormat.folder
  }

  (* Metadata for one member entry indexed in a 7z archive. *)
  type entry = {
    index : int,
    name : string,
    kind : SevenZipFormat.entry_kind,
    size : IntInf.int,
    crc32 : Word32.word option,
    folderIndex : int option,
    offsetInFolder : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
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

  (* Solid block grouping strategy when creating or updating a 7z archive. *)
  datatype solid_mode =
      NonSolid
    | Solid
    | SolidByExtension
    | SolidLimit of {maxFiles : int, maxBytes : IntInf.int}

  (* High-level compression method configuration for archive creation. *)
  datatype write_method =
      WriteCopy
    | WriteLzma2 of Lzma.props * Deflate.level
    | WriteLzma of Lzma.props * Deflate.level
    | WritePpmd of Ppmd.params
    | WriteBzip2 of int
    | WriteDeflate of Deflate.level
    | WriteZstd of Zstd.encode_options

  (* Optional pre-compression filter pipeline prepended before the compressor. *)
  datatype write_filter =
      NoFilter
    | FilterSingle of Bcj.filter
    | FilterBcj2

  (* Options for creating or writing a 7z archive. *)
  type write_options = {
    method : write_method,
    filter : write_filter,
    solid : solid_mode,
    compressHeaders : bool,
    password : string option,
    encryptHeaders : bool,
    kdfCyclesPower : int,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    deterministicCryptoSeed : Word64.word option
  }

  (* Default write options: `WriteLzma2` (1 MiB dict), `NoFilter`, `SolidLimit {256, 16 MiB}`, `compressHeaders = true`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `LZMA2`, `Solid`, pinned 1980-01-01 epoch, canonical POSIX perms. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : SevenZipFormat.entry_kind,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "src/main.sml") = "src/main.sml"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile` / `createVolumes`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory 7z archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory 7z archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk 7z archive (or auto-discovers .7z.001 .. .7z.NNN volumes) under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk 7z archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openVolumes opts paths` opens an explicit ordered list of multi-volume .7z.001 .. .7z.NNN paths. *)
  val openVolumes : read_options -> string list -> archive

  (* `openSource opts src` opens a 7z archive backed by `src` under `opts`. *)
  val openSource : read_options -> ByteSource.source -> archive

  (* `close arch` closes the underlying `ByteSource.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `headerEncrypted arch` is `true` iff the archive's `NextHeader` was encrypted via `7zAES`. *)
  val headerEncrypted : archive -> bool

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before `37 7A BC AF 27 1C`. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `folderCount arch` returns the number of solid/non-solid folders in `arch`. *)
  val folderCount : archive -> int

  (* `folders arch` returns metadata for all folders in `arch`. *)
  val folders : archive -> folder_info list

  (* `folderAt (arch, i)` returns metadata for the `i`-th folder (0-based) in O(1).

     Raises: `Subscript` if `i < 0` or `i >= folderCount arch`. *)
  val folderAt : archive * int -> folder_info

  (* `entryCount arch` returns the number of entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entryAt (arch, i)` returns the `i`-th entry (0-based). *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `validate arch` performs a non-throwing structural and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` decodes each folder once in a single pass and verifies all folder and per-file CRC-32 checksums. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders a `7z l`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Single-Pass Solid Streaming ---- *)

  (* `readEntry (arch, e)` decompresses, verifies CRC-32 and size, and returns the payload bytes of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi 7z"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi 7z"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `readSymlinkTarget (arch, e)` reads the UTF-8 link target of a POSIX `Symlink` entry. *)
  val readSymlinkTarget : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamAll (arch, pred, onEntry)` decodes each needed solid folder ONCE and streams every entry matching `pred`. *)
  val streamAll : archive * (entry -> bool) * (entry -> Word8VectorSlice.slice -> unit) -> unit

  (* `streamRawFolder (arch, folderIdx, emit)` streams the raw concatenated packed stream bytes of folder `folderIdx` without decompressing. *)
  val streamRawFolder : archive * int * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete 7z archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete 7z archive to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit

  (* `createVolumes opts {basePath, volumeSize} specs` splits a 7z archive across numbered volumes (001, 002, ...), returning created volume paths. *)
  val createVolumes : write_options -> {basePath : string, volumeSize : IntInf.int} -> entry_spec list -> string list
end
