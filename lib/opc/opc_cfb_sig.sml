(* Microsoft [MS-CFB] OLE2 Compound File Binary Format (v3 512-byte and
   v4 4096-byte sectors) reader, validator, and creator.

   Used by [MS-OFFCRYPTO] encrypted OOXML containers (`EncryptionInfo` +
   `EncryptedPackage`), macro-enabled VBA project streams, and
   embedded OLE objects.

   Area: Data formats *)
signature OPC_CFB =
sig
  (* An open random-access Compound File Binary container. *)
  type cfb

  (* Major CFB format version (`V3` = 512-byte sectors, `V4` = 4096-byte sectors). *)
  datatype version = V3 | V4

  (* Directory entry kind (`[MS-CFB]` section 2.6.1). *)
  datatype entry_kind = RootStorage | Storage | Stream

  (* 16-byte raw CLSID / GUID. *)
  type clsid = Word8Vector.vector

  (* Metadata for one storage or stream in the CFB directory hierarchy. *)
  type dir_entry = {
    path : string,
    name : string,
    kind : entry_kind,
    size : IntInf.int,
    clsid : clsid,
    stateBits : Word32.word,
    ctime : DateTime.instant option,
    mtime : DateTime.instant option
  }

  (* Resource and bomb-defense bounds (preventing FAT/DIFAT cycles and OOM). *)
  type limits = {
    maxEntries : int,
    maxStreamBytes : IntInf.int,
    maxTotalBytes : IntInf.int,
    maxFatChainSteps : int
  }

  (* Safe default CFB limits. *)
  val defaultLimits : limits

  (* Failure categories for `[MS-CFB]` parsing and I/O. *)
  datatype error_kind =
      NotACfb
    | Truncated
    | CorruptHeader
    | CorruptFat
    | CorruptDirectory
    | CycleDetected
    | LimitExceeded
    | StreamNotFound
    | IoError

  (* Raised on malformed CFB containers, FAT cycles, limit breaches, or missing streams. *)
  exception CfbError of {kind : error_kind, message : string}

  (* `isCfb bytes` checks for the 8-byte OLE2 magic `D0 CF 11 E0 A1 B1 1A E1`.

     Example: `not (isCfb (Byte.stringToBytes "PK\003\004"))` *)
  val isCfb : Word8Vector.vector -> bool

  (* `openBytes data` opens an in-memory CFB container under `defaultLimits`. *)
  val openBytes : Word8Vector.vector -> cfb

  (* `openBytesWith lim data` opens an in-memory CFB container under `lim`. *)
  val openBytesWith : limits -> Word8Vector.vector -> cfb

  (* `openFile path` opens an on-disk CFB container under `defaultLimits`. *)
  val openFile : string -> cfb

  (* `openFileWith lim path` opens an on-disk CFB container under `lim`. *)
  val openFileWith : limits -> string -> cfb

  (* `openSource lim src` opens a CFB container backed by `src` under `lim`. *)
  val openSource : limits -> ByteSource.source -> cfb

  (* `close c` closes the underlying source (idempotent). *)
  val close : cfb -> unit

  (* `versionOf c` returns the CFB major version (`V3` or `V4`). *)
  val versionOf : cfb -> version

  (* `entries c` returns all storages and streams in directory order. *)
  val entries : cfb -> dir_entry list

  (* `find (c, path)` looks up a storage or stream by case-insensitive slash-separated path (e.g. `"EncryptionInfo"` or `"/VBA/dir"`). *)
  val find : cfb * string -> dir_entry option

  (* `readStream (c, path)` reads the complete bytes of stream `path`. *)
  val readStream : cfb * string -> Word8Vector.vector

  (* `streamStream (c, path, emit)` streams chunks of stream `path` to `emit` without allocating one huge vector. *)
  val streamStream : cfb * string * (Word8VectorSlice.slice -> unit) -> unit

  (* `validate c` audits CFB structural integrity and returns any findings. *)
  val validate : cfb -> string list

  (* One stream entry specification for `createBytes` / `createFile`. *)
  type stream_spec = {
    path : string,
    data : Word8Vector.vector,
    clsid : clsid option,
    mtime : DateTime.instant option
  }

  (* `createBytes opts specs` builds a compliant v3 or v4 OLE2 Compound File Binary container.

     Example: `let val bv = createBytes {version = V4, rootClsid = NONE} [{path = "Hello", data = Byte.stringToBytes "world", clsid = NONE, mtime = NONE}] val c = openBytes bv in Byte.bytesToString (readStream (c, "Hello")) end = "world"` *)
  val createBytes : {version : version, rootClsid : clsid option} -> stream_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a CFB container atomically to `path`. *)
  val createFile : {version : version, rootClsid : clsid option} -> string -> stream_spec list -> unit
end
