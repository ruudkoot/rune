(* Safe-by-default random-access TAR archive reader, validator, and creator.

   Supports transparent outer compression auto-detection, sparse-file
   inspection and bounded hole expansion, `Pretty.doc` `tar -tv` listing, and
   reproducible creation across V7, USTAR, OldGNU, GNU, POSIX PAX, and STAR.

   Area: Compression and archives *)
signature TAR =
sig
  (* An open random-access TAR archive (backed by `ByteSource.source` for `.tar` or bounded decoded bytes for compressed tarballs). *)
  type archive

  (* Structured failure categories raised by `Tar`, `TarStream`, `TarEditor`, and `TarFs`. *)
  datatype error_kind =
      NotATar
    | Truncated
    | CorruptHeader
    | CorruptPax
    | CorruptSparse
    | DuplicateEntry
    | UnsafePath of ArchivePath.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedFeature of string
    | IoError

  (* Raised on malformed tarballs, security-limit violations, or I/O errors. *)
  exception TarError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, decode, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxStreamBytes : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxMetaBytes : int,
    maxPaxRecords : int,
    maxSparseEntries : int,
    maxDictSize : int,
    maxLz4BlockSize : int,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    requireTwoZeroBlocks : bool
  }

  (* Safe general-purpose default limits (caps entries, entry/total sizes, sparse holes, PAX meta, XZ/LZ4 memory). *)
  val defaultLimits : limits

  (* Strict POSIX limits (forbids trailing non-zero bytes, duplicate names, requires two zero EOA blocks). *)
  val strictLimits : limits

  (* Lenient recovery limits (larger quotas while preserving OOM & sparse bomb guards). *)
  val lenientLimits : limits

  (* Options for opening and reading a TAR archive. *)
  type read_options = {
    limits : limits,
    compressionOverride : TarCodec.compression option
  }

  (* Default read options: `defaultLimits`, auto-detected outer compression. *)
  val defaultReadOptions : read_options

  (* Metadata for one entry indexed in a TAR archive. *)
  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : TarFormat.header,
    name : string,
    entryType : TarFormat.entry_type,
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
    sparseMap : TarFormat.sparse_entry list option,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  (* Severity of an archive validation finding (shared with `ArchiveFs`). *)
  datatype issue_severity = datatype ArchiveFs.issue_severity

  (* One structured finding returned by `validate`. *)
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

  (* Options for creating or writing a TAR archive. *)
  type write_options = {
    format : TarFormat.format,
    compression : TarCodec.compression,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool
  }

  (* Default write options: `FormatPax`, `Uncompressed`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `FormatPax`, pinned 1970-01-01 epoch, uid/gid 0, canonical perms. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    entryType : TarFormat.entry_type,
    linkName : string,
    mode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    uname : string,
    gname : string,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "src/main.sml") = "src/main.sml"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory `.tar` or compressed tarball under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory tarball under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk `.tar` or compressed tarball under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk tarball under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens a tarball backed by `src` under `opts`. *)
  val openSource : read_options -> ByteSource.source -> archive

  (* `close arch` closes the underlying `ByteSource.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `compression arch` returns the detected or configured outer compression of `arch`. *)
  val compression : archive -> TarCodec.compression

  (* `hasGlobalPax arch` is `true` iff `arch` contained at least one global PAX `'g'` header. *)
  val hasGlobalPax : archive -> bool

  (* `eoaOffset arch` returns the byte offset in the uncompressed TAR stream where End-Of-Archive begins. *)
  val eoaOffset : archive -> IntInf.int

  (* `uncompressedSize arch` returns the total byte size of the uncompressed TAR stream. *)
  val uncompressedSize : archive -> IntInf.int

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

  (* `verifyAll arch` streams and verifies payload bounds/readability for every entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders a `tar -tv`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` reads the logical bytes of `e` (expanding sparse holes with zeros within `maxEntryUncompressed`).

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi tar"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi tar"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams logical chunks of `e` (expanding sparse holes in O(1) memory) to `emit`. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamRawPayload (arch, e, emit)` streams the raw stored payload bytes of `e` without expanding sparse holes. *)
  val streamRawPayload : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete `.tar` (or compressed tarball) in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete tarball directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit
end
