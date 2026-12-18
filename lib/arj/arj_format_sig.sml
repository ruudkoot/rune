(* ARJ wire-format types, main/local header codecs, extended header sub-blocks
   (`'U'` UNIX special, `'O'`/`'o'` owner, `'E'` OS/2 EA, lossless `ExtUnknown`),
   DOS/Unix timestamp dispatch via `ArchiveTime`, and path safety via `ArchivePath`.

   Area: Compression and archives *)
signature ARJ_FORMAT =
sig
  (* Path-safety violation reasons shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* ARJ header signature `0xEA60` (`0x60 0xEA` little-endian). *)
  val headerId : int

  (* Minimum valid `first_hdr_size` (`30` bytes). *)
  val minFirstHeaderSize : int

  (* Extended main header `first_hdr_size` (`34` bytes, ARJ 2.62+/3.x). *)
  val extendedMainFirstHeaderSize : int

  (* Extended local header `first_hdr_size` (`46` bytes, `R9_HDR_SIZE` with atime/ctime). *)
  val r9LocalFirstHeaderSize : int

  (* Maximum valid `basic_hdr_size` (`2600` bytes per ARJTECH.DOC). *)
  val maxBasicHeaderSize : int

  (* ARJ compression method identifiers. *)
  datatype method =
      Store              (* Method 0: stored uncompressed *)
    | CompressedMost     (* Method 1: LZSS + 3-tree Huffman, best *)
    | Compressed         (* Method 2: LZSS + 3-tree Huffman, normal *)
    | CompressedFaster   (* Method 3: LZSS + 3-tree Huffman, faster *)
    | CompressedFastest  (* Method 4: fast LZSS without Huffman *)
    | NoDataNoCrc        (* Method 8: hollow metadata-only entry *)
    | NoData             (* Method 9: hollow CRC-only entry *)
    | UnknownMethod of int

  (* ARJ file type identifiers (`header[10]`). *)
  datatype file_type =
      Binary             (* 0: binary regular file *)
    | Text               (* 1: 7-bit text file with line-ending conversion *)
    | CommentHeader      (* 2: archive main header *)
    | Directory          (* 3: directory entry *)
    | VolumeLabel        (* 4: disk volume label *)
    | ChapterLabel       (* 5: ARJ 2.50+ chapter marker (`<<<NNN>>>`) *)
    | UnixSpecial        (* 6: ARJ 2.77+ UNIX special file (`'U'` ext header) *)
    | OtherFileType of int

  (* ARJ host operating system identifiers (`header[7]`). *)
  datatype host_os =
      Dos                (* 0: MS-DOS *)
    | Primos             (* 1: PRIMOS *)
    | Unix               (* 2: UNIX *)
    | Amiga              (* 3: Amiga *)
    | MacOs              (* 4: Classic Mac OS *)
    | Os2                (* 5: OS/2 *)
    | AppleGs            (* 6: Apple IIGS *)
    | AtariSt            (* 7: Atari ST *)
    | NeXt               (* 8: NeXTSTEP *)
    | Vms                (* 9: VAX/VMS *)
    | Win95              (* 10: Windows 95/98 *)
    | Win32              (* 11: Windows NT/Win32 *)
    | OtherOs of int

  (* ARJ encryption version recorded in the Main Header when `GARBLED_FLAG` is set. *)
  datatype encryption =
      NoEncryption
    | StandardGarble     (* ENCRYPT_OLD = 0 or ENCRYPT_STD = 1 *)
    | Gost256            (* ENCRYPT_GOST256 = 2 (ARJ 2.55+ ARJCRYPT) *)
    | Gost256Long        (* ENCRYPT_GOST256L = 3 (ARJ 2.62d+ 64-byte pw) *)
    | Gost40             (* ENCRYPT_GOST40 = 4 (ARJ 2.61+ -hg!) *)
    | UnknownEncryption of int

  (* Decoded Main Archive Header flags (`header[8]`). *)
  type main_flags = {
    raw : Word8.word,
    garbled : bool,
    oldSecured : bool,
    ansiCodepage : bool,
    volume : bool,
    arjProtect : bool,
    pathSym : bool,
    backup : bool,
    secured : bool,
    dualName : bool
  }

  (* Decoded Local File Header flags (`header[8]`). *)
  type local_flags = {
    raw : Word8.word,
    garbled : bool,
    volume : bool,
    extFile : bool,
    pathSym : bool,
    backup : bool,
    dualName : bool
  }

  (* Decoded ARJ `'U'` UNIX special file extended header (matching ARJ uxspec). *)
  datatype ux_special =
      UxFifo
    | UxHardlink of string
    | UxSymlink of string
    | UxBlockDev of Word8Vector.vector
    | UxCharDev of Word8Vector.vector
    | UxUnknown of {id : int, data : Word8Vector.vector}

  (* Decoded ARJ extended header sub-block. *)
  datatype ext_header =
      ExtUnixSpecial of ux_special
    | ExtOwnerName of {user : string, group : string option}
    | ExtOwnerNumeric of {uid : Word32.word, gid : Word32.word}
    | ExtOs2Ea of {method : int, uncompressedSize : int, data : Word8Vector.vector}
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  (* Decoded ARJ Archive Main Header (`fileType = CommentHeader = 2`). *)
  type main_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : main_flags,
    securityVer : int,
    reserved : Word8.word,
    rawCreatedTime : Word32.word,
    rawModifiedTime : Word32.word,
    createdDos : DateTime.plain option,
    createdUtc : DateTime.instant option,
    modifiedDos : DateTime.plain option,
    modifiedUtc : DateTime.instant option,
    archiveSize : IntInf.int,
    securityEnvelopePos : IntInf.int,
    filespecPos : int,
    securityEnvelopeLen : int,
    encryption : encryption,
    lastChapter : int,
    protectionFactor : int,
    flags2 : Word8.word,
    rawExtraData : Word8Vector.vector,
    archiveName : string,
    rawArchiveName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  (* Decoded ARJ Local File / Entry Header. *)
  type local_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : local_flags,
    method : method,
    fileType : file_type,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeDos : DateTime.plain option,
    atimeUtc : DateTime.instant option,
    ctimeDos : DateTime.plain option,
    ctimeUtc : DateTime.instant option,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc32 : Word32.word,
    filespecPos : int,
    fileMode : Word32.word,
    firstChapter : int,
    lastChapter : int,
    extFilePos : IntInf.int,
    origSizeFull : IntInf.int option,
    rawExtraData : Word8Vector.vector,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  (* ---- Method, OS, File Type & Timestamp Codecs ---- *)

  (* `methodToCode m` returns the 8-bit ARJ method code (`0..9`).

     Example: `methodToCode CompressedMost = 1 andalso methodToCode CompressedFastest = 4` *)
  val methodToCode : method -> int

  (* `methodFromCode c` maps an 8-bit ARJ method code to `method`. *)
  val methodFromCode : int -> method

  (* `methodName m` returns a human-readable ARJ method label. *)
  val methodName : method -> string

  (* `fileTypeToCode ft` returns the 8-bit ARJ file type identifier. *)
  val fileTypeToCode : file_type -> int

  (* `fileTypeFromCode c` maps an 8-bit ARJ file type byte to `file_type`. *)
  val fileTypeFromCode : int -> file_type

  (* `hostOsToCode os` maps `host_os` to its 8-bit ARJ OS code (`0..11`). *)
  val hostOsToCode : host_os -> int

  (* `hostOsFromCode c` maps an 8-bit ARJ OS code to `host_os`. *)
  val hostOsFromCode : int -> host_os

  (* `hostOsName os` returns a human-readable OS name matching `arj v`. *)
  val hostOsName : host_os -> string

  (* `usesUnixTimestamps {hostOs, archiverVer}` is `true` iff timestamps use unsigned 32-bit Unix epoch seconds (open-source ARJ `11..49` on `Unix`/`NeXt`). *)
  val usesUnixTimestamps : {hostOs : host_os, archiverVer : int} -> bool

  (* `encryptionToCode enc` returns the ARJ main-header `encryptionVer` nibble (`0..4`). *)
  val encryptionToCode : encryption -> int

  (* `encryptionFromCode c` maps an `encryptionVer` nibble to `encryption`. *)
  val encryptionFromCode : int -> encryption

  (* `parseMainFlags {raw, archiverVer}` decodes a Main Header flag byte with version-aware `OLD_SECURED` vs `ANSICP` handling. *)
  val parseMainFlags : {raw : Word8.word, archiverVer : int} -> main_flags

  (* `parseLocalFlags raw` decodes a Local File Header flag byte. *)
  val parseLocalFlags : Word8.word -> local_flags

  (* `encodeExtHeader eh` serializes a structured extended header into its wire `(id, payload)` bytes. *)
  val encodeExtHeader : ext_header -> Word8.word * Word8Vector.vector

  (* `decodeExtHeader (id, payload)` parses a reassembled extended header payload into a structured `ext_header`. *)
  val decodeExtHeader : Word8.word * Word8Vector.vector -> ext_header

  (* `encodeMainHeader {header, encoding}` serializes a complete Main Archive Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator). *)
  val encodeMainHeader : {header : main_header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `encodeLocalHeader {header, encoding}` serializes a complete Local File Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator). *)
  val encodeLocalHeader : {header : local_header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `parseMainHeaderBasic {basicBytes, headerCrc32, extendedHeaders, encodingOverride, textErrorMode}` parses a CRC-verified Main Header body. *)
  val parseMainHeaderBasic : {
    basicBytes : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode
  } -> main_header

  (* `parseLocalHeaderBasic {basicBytes, headerCrc32, extendedHeaders, mainAnsiCodepage, mainDualName, encodingOverride, textErrorMode}` parses a Local Header. *)
  val parseLocalHeaderBasic : {
    basicBytes : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list,
    mainAnsiCodepage : bool,
    mainDualName : bool,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode
  } -> local_header

  (* `endOfArchiveMarker` is the 4-byte ARJ End-Of-Archive marker `0x60 0xEA 0x00 0x00`. *)
  val endOfArchiveMarker : Word8Vector.vector

  (* `validateSafePath name` validates and normalizes an ARJ member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
