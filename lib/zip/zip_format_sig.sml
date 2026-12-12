(* PKWARE APPNOTE.TXT 6.3.10 wire-format types, structured extra fields,
   MS-DOS / Info-ZIP / NTFS `lib/calendar` timestamp codecs, POSIX/DOS file
   attributes, and Zip-Slip path hygiene.

   Area: Compression *)
signature ZIP_FORMAT =
sig
  (* ZIP compression method identifiers (APPNOTE section 4.4.5). *)
  datatype method =
      Store              (* Method 0: stored uncompressed *)
    | Deflate            (* Method 8: RFC 1951 DEFLATE *)
    | Deflate64          (* Method 9: PKWARE Enhanced Deflate (decode) *)
    | Bzip2              (* Method 12: BZip2 *)
    | Lzma               (* Method 14: LZMA (PKWARE section 5.8) *)
    | Zstd               (* Method 93: Zstandard (RFC 8878) *)
    | WinZipAes          (* Method 99: WinZip AE-1/AE-2 wrapper *)
    | UnknownMethod of int

  (* Host operating system identifier (`versionMadeBy` upper byte). *)
  datatype host_os =
      Dos
    | Unix
    | Ntfs
    | Fat32
    | MacOsX
    | OtherOs of int

  (* Logical entry kind decoded from POSIX mode bits, DOS attributes, and trailing slash. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink
    | OtherKind of Word32.word

  (* WinZip AE encryption strength (`0x9901`). *)
  datatype aes_strength = Aes128 | Aes192 | Aes256

  (* Encryption mode detected on or requested for an entry. *)
  datatype encryption =
      NoEncryption
    | TraditionalZipCrypto
    | WinZipAe1 of aes_strength
    | WinZipAe2 of aes_strength
    | StrongEncryption

  (* Parsed General Purpose Bit Flag (16-bit). *)
  type flags = {
    raw : Word32.word,
    encrypted : bool,
    lzmaEosMarker : bool,
    dataDescriptor : bool,
    strongEncryption : bool,
    utf8 : bool,
    centralDirEncrypted : bool
  }

  (* Parsed structured ZIP extra field sub-block (APPNOTE section 4.5). *)
  datatype extra_field =
      ExtraZip64 of {
        uncompressedSize : IntInf.int option,
        compressedSize : IntInf.int option,
        localHeaderOffset : IntInf.int option,
        diskStart : Word32.word option
      }
    | ExtraNtfs of {
        mtime : DateTime.instant,
        atime : DateTime.instant,
        ctime : DateTime.instant
      }
    | ExtraExtendedTimestamp of {
        mtime : DateTime.instant option,
        atime : DateTime.instant option,
        ctime : DateTime.instant option
      }
    | ExtraUnixNew of {
        uid : IntInf.int,
        gid : IntInf.int
      }
    | ExtraUnicodePath of {
        nameCrc32 : Word32.word,
        unicodeName : string
      }
    | ExtraUnicodeComment of {
        commentCrc32 : Word32.word,
        unicodeComment : string
      }
    | ExtraWinZipAes of {
        aeVersion : int,
        strength : aes_strength,
        actualMethod : method
      }
    | ExtraJarMarker
    | ExtraUnknown of {
        id : int,
        data : Word8Vector.vector
      }

  (* Path-safety violation reasons detected by `validateSafePath`. *)
  datatype path_issue =
      EmptyPath
    | NulByte
    | AbsolutePath
    | DrivePrefix
    | ParentTraversal
    | ControlCharacter

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check =
      SafePath of string
    | UnsafePath of path_issue

  (* ---- Method & OS Codecs ---- *)

  (* `methodToCode m` returns the 16-bit PKWARE compression method identifier for `m`.

     Example: `methodToCode Deflate = 8 andalso methodToCode Zstd = 93` *)
  val methodToCode : method -> int

  (* `methodFromCode c` maps a 16-bit compression method code to `method`.

     Example: `methodFromCode 14 = Lzma andalso methodFromCode 12 = Bzip2` *)
  val methodFromCode : int -> method

  (* `methodName m` returns a human-readable compression method name. *)
  val methodName : method -> string

  (* `hostOsToCode os` maps `host_os` to the upper byte of `versionMadeBy`. *)
  val hostOsToCode : host_os -> int

  (* `hostOsFromCode c` maps the upper byte of `versionMadeBy` to `host_os`. *)
  val hostOsFromCode : int -> host_os

  (* `parseFlags raw` decodes a 16-bit General Purpose Bit Flag integer into structured booleans. *)
  val parseFlags : int -> flags

  (* ---- MS-DOS, Info-ZIP & NTFS Timestamp Codecs ---- *)

  (* MS-DOS epoch `1980-01-01 00:00:00`. *)
  val dosEpoch : DateTime.plain

  (* `decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to a `DateTime.plain` (clamping invalid calendar fields safely). *)
  val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain

  (* `encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`.

     Example: `decodeDosDateTime (encodeDosDateTime dosEpoch) = dosEpoch` *)
  val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}

  (* `ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to `DateTime.instant`. *)
  val ntfsTicksToInstant : IntInf.int -> DateTime.instant

  (* `instantToNtfsTicks inst` converts `DateTime.instant` to Windows FILETIME 100-ns ticks.

     Example: `ntfsTicksToInstant (instantToNtfsTicks DateTime.unixEpochInstant) = DateTime.unixEpochInstant` *)
  val instantToNtfsTicks : DateTime.instant -> IntInf.int

  (* ---- Extra Field Codecs ---- *)

  (* `parseExtraFields {raw, isCentral, needUncomp64, needComp64, needOffset64, needDisk64}` decodes an extra-field byte block. *)
  val parseExtraFields : {
    raw : Word8Vector.vector,
    isCentral : bool,
    needUncomp64 : bool,
    needComp64 : bool,
    needOffset64 : bool,
    needDisk64 : bool
  } -> extra_field list

  (* `encodeExtraFields {isCentral, fields}` serializes structured extra fields into wire bytes. *)
  val encodeExtraFields : {isCentral : bool, fields : extra_field list} -> Word8Vector.vector

  (* ---- Permissions & Path Safety ---- *)

  (* `decodeEntryKind {name, hostOs, externalAttrs}` classifies an entry as file, directory, or symlink. *)
  val decodeEntryKind : {name : string, hostOs : host_os, externalAttrs : Word32.word} -> entry_kind

  (* `unixMode {hostOs, externalAttrs}` extracts POSIX mode bits (`0o0000..0o177777`) when present. *)
  val unixMode : {hostOs : host_os, externalAttrs : Word32.word} -> Word32.word option

  (* `encodeUnixExternalAttrs {kind, perms}` packs POSIX file type + permissions and MS-DOS directory bit. *)
  val encodeUnixExternalAttrs : {kind : entry_kind, perms : Word32.word} -> Word32.word

  (* `validateSafePath name` normalizes `\` to `/`, strips redundant `.` segments, and rejects Zip-Slip / absolute / drive / NUL paths.

     Example: `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal` *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` never escapes the archive root.

     Example: `isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"} andalso not (isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"})` *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
