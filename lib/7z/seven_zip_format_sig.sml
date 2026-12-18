(* 7z wire-format types, SignatureHeader (32 B), REAL_UINT64 codec, all 20+
   official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2),
   StreamsInfo / FilesInfo property trees, UTF-16LE names, POSIX mode /
   symlink attributes, and `ArchivePath` / `ArchiveTime` bridges.

   Area: Compression and archives *)
signature SEVEN_ZIP_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* 6-byte 7z archive signature (`37 7A BC AF 27 1C`). *)
  val signatureMagic : Word8Vector.vector

  (* 32-byte 7z SignatureHeader. *)
  type signature_header = {
    majorVersion : int,
    minorVersion : int,
    startHeaderCrc : Word32.word,
    nextHeaderOffset : IntInf.int,
    nextHeaderSize : IntInf.int,
    nextHeaderCrc : Word32.word
  }

  (* Official 7z coder and filter method identifiers. *)
  datatype method_id =
      Copy         (* 00 *)
    | Delta        (* 03 *)
    | Lzma         (* 03 01 01 *)
    | Lzma2        (* 21 *)
    | Ppmd         (* 03 04 01 *)
    | BcjX86       (* 03 03 01 03 *)
    | Bcj2         (* 03 03 01 1B *)
    | BcjPpc       (* 03 03 02 05 *)
    | BcjIa64      (* 03 03 04 01 *)
    | BcjArm       (* 03 03 05 01 *)
    | BcjArmThumb  (* 03 03 07 01 *)
    | BcjSparc     (* 03 03 08 05 *)
    | BcjArm64     (* 0A *)
    | BcjRiscV     (* 0B *)
    | Swap2        (* 02 03 02 *)
    | Swap4        (* 02 03 04 *)
    | Deflate      (* 04 01 08 *)
    | Deflate64    (* 04 01 09 *)
    | Bzip2        (* 04 02 02 *)
    | Zstd         (* 04 F7 11 01 *)
    | Aes256Sha256 (* 06 F1 07 01 *)
    | CustomMethod of Word8Vector.vector

  (* One coder node inside a 7z Folder DAG. *)
  type coder = {
    method : method_id,
    numInStreams : int,
    numOutStreams : int,
    properties : Word8Vector.vector
  }

  (* One directed edge connecting `outIndex` of a coder to `inIndex` of another. *)
  type bind_pair = {
    inIndex : int,
    outIndex : int
  }

  (* One 7z Folder (solid block) specifying its Coder DAG and unpacked sizes. *)
  type folder = {
    coders : coder list,
    bindPairs : bind_pair list,
    packedStreamIndices : int list,
    unpackSizes : IntInf.int list,
    unpackCrc : Word32.word option
  }

  (* Logical entry kind decoded from `kEmptyStream`, `kEmptyFile`, `kAnti`, and POSIX `S_IFLNK`. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink
    | AntiItem

  (* Parsed raw 7z `FilesInfo` record for one archive member. *)
  type raw_file_info = {
    name : string,
    kind : entry_kind,
    hasStream : bool,
    size : IntInf.int,
    crc32 : Word32.word option,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option,
    startPos : IntInf.int option
  }

  (* Opaque archive or file property preserved across edits. *)
  type raw_property = {
    id : Word8.word,
    data : Word8Vector.vector
  }

  (* Parsed `StreamsInfo` section (`PackInfo`, `UnpackInfo`, `SubStreamsInfo`). *)
  type streams_info = {
    packPos : IntInf.int,
    packSizes : IntInf.int list,
    packCrcs : Word32.word option list,
    folders : folder list,
    numUnpackStreamsPerFolder : int list,
    subStreamSizes : IntInf.int list,
    subStreamCrcs : Word32.word option list
  }

  (* Top-level decoded NextHeader: either plaintext `Header` (`0x01`) or `EncodedHeader` (`0x17`). *)
  datatype next_header =
      PlainHeader of {
        archiveProperties : raw_property list,
        additionalStreams : streams_info option,
        mainStreams : streams_info option,
        files : raw_file_info list,
        unknownFileProperties : raw_property list
      }
    | EncodedHeader of streams_info

  (* ---- Method ID, SignatureHeader & REAL_UINT64 Codecs ---- *)

  (* `methodToBytes m` returns the canonical raw 7z method ID bytes (1..15 bytes).

     Example: `methodToBytes Lzma2 = Word8Vector.fromList [0wx21]` *)
  val methodToBytes : method_id -> Word8Vector.vector

  (* `methodFromBytes v` decodes raw 7z method ID bytes into `method_id`.

     Example: `methodFromBytes (Word8Vector.fromList [0wx03, 0wx01, 0wx01]) = Lzma` *)
  val methodFromBytes : Word8Vector.vector -> method_id

  (* `methodName m` returns a human-readable method label matching `7z l -slt`. *)
  val methodName : method_id -> string

  (* `encodeRealU64 n` encodes unsigned 64-bit integer `n` in 7z variable-length `REAL_UINT64` format.

     Example: `decodeRealU64 (encodeRealU64 (IntInf.fromInt 1000000), 0) = (IntInf.fromInt 1000000, 3)` *)
  val encodeRealU64 : IntInf.int -> Word8Vector.vector

  (* `decodeRealU64 (v, off)` decodes one `REAL_UINT64` starting at `off`, returning `(value, nextOffset)`. *)
  val decodeRealU64 : Word8Vector.vector * int -> IntInf.int * int

  (* `encodeSignatureHeader hdr` serializes a 32-byte 7z SignatureHeader, computing `startHeaderCrc`. *)
  val encodeSignatureHeader : {
    nextHeaderOffset : IntInf.int,
    nextHeaderSize : IntInf.int,
    nextHeaderCrc : Word32.word
  } -> Word8Vector.vector

  (* `decodeSignatureHeader v` parses and CRC-verifies a 32-byte 7z SignatureHeader. *)
  val decodeSignatureHeader : Word8Vector.vector -> signature_header

  (* `validateFolderDag {folder, maxCoders}` validates a Folder's Coder DAG (acyclic, valid indices, single final output).

     Returns the final output stream index and topological coder execution order. *)
  val validateFolderDag : {folder : folder, maxCoders : int} -> {finalOutIndex : int, order : int list}

  (* `folderFinalUnpackSize f` returns the final unpacked byte size of `f` (the unbound output stream's size). *)
  val folderFinalUnpackSize : folder -> IntInf.int

  (* `extractPosixMode winAttrs` extracts POSIX `st_mode` when the 7-Zip `0x8000` Unix flag bit is set. *)
  val extractPosixMode : Word32.word -> Word32.word option

  (* `packWinAndPosixAttrs {winAttrs, posixMode}` combines Windows attributes with optional POSIX `st_mode` (`0x8000` bit). *)
  val packWinAndPosixAttrs : {winAttrs : Word32.word, posixMode : Word32.word option} -> Word32.word

  (* `decodeNextHeader {rawBytes, maxEntries, maxCodersPerFolder}` parses a `kHeader` (`0x01`) or `kEncodedHeader` (`0x17`) byte buffer. *)
  val decodeNextHeader : {
    rawBytes : Word8Vector.vector,
    maxEntries : int option,
    maxCodersPerFolder : int
  } -> next_header

  (* `encodeNextHeader nh` serializes a `PlainHeader` or `EncodedHeader` into wire bytes. *)
  val encodeNextHeader : next_header -> Word8Vector.vector

  (* `validateSafePath name` validates and normalizes a 7z member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
