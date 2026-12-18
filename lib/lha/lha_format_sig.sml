(* LHA / LHarc / LArc / PMarc wire-format types, Header Levels 0-3 codecs,
   extended header sub-blocks (0x00..0xCC + ExtUnknown), Shift_JIS-safe path
   decoding, Unix symlinks, and `ArchiveTime` / `ArchivePath` bridges.

   Area: Compression and archives *)
signature LHA_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* LHA header format level (`header[20]`). *)
  datatype header_level =
      Level0
    | Level1
    | Level2
    | Level3

  (* LHA / LHarc / LArc / PMarc 5-byte compression method identifier. *)
  datatype method =
      Lh0
    | Lh1
    | Lh2
    | Lh3
    | Lh4
    | Lh5
    | Lh6
    | Lh7
    | Lhx
    | Lk7
    | Lhd
    | Lzs
    | Lz4
    | Lz5
    | Pm0
    | Pm2
    | UnknownMethod of string

  (* LHA operating system identifier byte. *)
  datatype host_os =
      Generic
    | MsDos
    | Os2
    | Os9
    | Os68k
    | Os386
    | Human68k
    | Unix
    | Cpm
    | Flex
    | MacOs
    | Runser
    | Java
    | Windows95
    | WindowsNt
    | Amiga
    | Atari
    | Lhark
    | OtherOs of Word8.word

  (* Logical entry kind decoded from method ID and POSIX mode bits. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink of string

  (* Decoded LHA extended header sub-block (Levels 1, 2, and 3). *)
  datatype ext_header =
      ExtCommonCrc of {crc16 : Word32.word, extra : Word8Vector.vector}
    | ExtFilename of Word8Vector.vector
    | ExtDirectory of Word8Vector.vector
    | ExtMultiDisc of Word8Vector.vector
    | ExtComment of Word8Vector.vector
    | ExtDosAttrs of Word32.word
    | ExtWindowsTimestamps of {
        ctime : DateTime.instant,
        mtime : DateTime.instant,
        atime : DateTime.instant
      }
    | ExtFileSizes64 of {
        compressedSize : IntInf.int,
        uncompressedSize : IntInf.int
      }
    | ExtCodepage of int
    | ExtUnixPerms of Word32.word
    | ExtUnixUidGid of {uid : int, gid : int}
    | ExtUnixGroup of string
    | ExtUnixUser of string
    | ExtUnixMtime of DateTime.instant
    | ExtOs9Perms of Word32.word
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  (* Parsed raw LHA member header across Levels 0-3. *)
  type header = {
    level : header_level,
    method : method,
    hostOs : host_os,
    kind : entry_kind,
    name : string,
    rawFilename : Word8Vector.vector,
    rawDirectory : Word8Vector.vector,
    comment : string,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    commonCrc16 : Word32.word option,
    dosAttrs : Word8.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    codepage : int option,
    extendedHeaders : ext_header list
  }

  (* ---- Method, OS & Level Codecs ---- *)

  (* `methodToTag m` returns the 5-byte LHA method string (e.g. `"-lh5-"`).

     Example: `methodToTag Lh5 = "-lh5-" andalso methodToTag Lhd = "-lhd-"` *)
  val methodToTag : method -> string

  (* `methodFromTag s` parses a 5-byte LHA method string into `method`.

     Example: `methodFromTag "-lh7-" = Lh7 andalso methodFromTag "-lz5-" = Lz5` *)
  val methodFromTag : string -> method

  (* `isKnownMethodTag s` is `true` iff `s` is a valid 5-byte `-???-` LHA method tag. *)
  val isKnownMethodTag : string -> bool

  (* `levelToInt lvl` maps `header_level` to `0..3`.

     Example: `levelToInt Level2 = 2` *)
  val levelToInt : header_level -> int

  (* `levelFromInt n` maps `0..3` to `SOME header_level` or `NONE`. *)
  val levelFromInt : int -> header_level option

  (* `hostOsToByte os` returns the 1-byte LHA OS identifier. *)
  val hostOsToByte : host_os -> Word8.word

  (* `hostOsFromByte b` decodes a 1-byte LHA OS identifier. *)
  val hostOsFromByte : Word8.word -> host_os

  (* `hostOsName os` returns a human-readable OS label matching `lha lv`. *)
  val hostOsName : host_os -> string

  (* `codepageToEncoding cp` maps a Windows/UNLHA32 `0x46` codepage integer to `Encoding.scheme option`.

     Example: `codepageToEncoding 932 = SOME Encoding.ShiftJis andalso codepageToEncoding 65001 = SOME Encoding.Utf8` *)
  val codepageToEncoding : int -> Encoding.scheme option

  (* `encodeHeader {header, encoding}` serializes a complete Level 0/1/2/3 LHA header.

     Computes the 8-bit header sum (Levels 0/1) or `0x00` common CRC-16 (Levels 1-3)
     and writes all extended headers. *)
  val encodeHeader : {header : header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `parseRawHeader {rawBytes, defaultEncoding, encodingOverride, textErrorMode, normalizeDosCase}` decodes a complete raw Level 0/1/2/3 header block.

     Raises: `Fail` on invalid header checksum, `0x00` common CRC-16 mismatch, or malformed extended headers. *)
  val parseRawHeader : {
    rawBytes : Word8Vector.vector,
    defaultEncoding : Encoding.scheme,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeDosCase : bool
  } -> header

  (* `endOfArchiveByte` is the 1-byte LHA End-Of-Archive terminator (`0wx00`). *)
  val endOfArchiveByte : Word8Vector.vector

  (* `validateSafePath name` validates and normalizes an LHA member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
