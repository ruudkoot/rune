(* Complete Mach-O 32/64-bit (little- and big-endian) and Universal Fat Binary
   (`FAT_MAGIC` / `FAT_MAGIC_64`) reader, writer, and ad-hoc SHA-256 code
   signature builder (docs/plans/lib/binfmt.md, M5).

   Area: Compiler and languages

   See also: `BINFMT_ARCH`, `BINFMT_OBJ`, `SHA256` *)
signature BINFMT_MACHO =
sig
  (* ---- Types ---- *)

  (* Mach-O file type (`MH_OBJECT`, `MH_EXECUTE`, `MH_DYLIB`, etc.). *)
  datatype file_type = MhObject | MhExecute | MhDylib | MhBundle | MhDsym | MhOther of int

  (* Parsed Mach-O header (`mach_header` / `mach_header_64`). *)
  type header = {
    width : BinfmtArch.bit_width,
    endian : Binary.order,
    cpuType : Word32.word,
    cpuSubType : Word32.word,
    arch : BinfmtArch.arch,
    fileType : file_type,
    ncmds : int,
    sizeofcmds : int,
    flags : Word32.word
  }

  (* Parsed Mach-O relocation (`relocation_info`). *)
  type relocation = {
    address : int,
    symbolNum : int,
    symbolName : string,
    pcRel : bool,
    lengthLog2 : int,    (* `0`=1B, `1`=2B, `2`=4B, `3`=8B. *)
    isExtern : bool,
    rawType : int,
    kind : BinfmtArch.reloc_kind
  }

  (* Parsed Mach-O section inside a segment. *)
  type section = {
    index : int,         (* 1-based section ordinal. *)
    sectName : string,
    segName : string,
    addr : IntInf.int,
    size : IntInf.int,
    offset : int,
    alignLog2 : int,
    flags : Word32.word,
    data : Word8Vector.vector,
    relocations : relocation list
  }

  (* Parsed Mach-O segment (`LC_SEGMENT` / `LC_SEGMENT_64`). *)
  type segment = {
    segName : string,
    vmAddr : IntInf.int,
    vmSize : IntInf.int,
    fileOff : IntInf.int,
    fileSize : IntInf.int,
    maxProt : Word32.word,
    initProt : Word32.word,
    flags : Word32.word,
    sections : section list
  }

  (* Parsed Mach-O symbol (`nlist` / `nlist_64`). *)
  type symbol = {
    index : int,
    name : string,
    nType : int,
    isExternal : bool,
    isDefined : bool,
    nSect : int,         (* `0` = `NO_SECT`, `>= 1` = 1-based section ordinal. *)
    nDesc : int,
    value : IntInf.int
  }

  (* One slice inside a Mach-O Universal Fat binary. *)
  type fat_slice = {
    cpuType : Word32.word,
    cpuSubType : Word32.word,
    arch : BinfmtArch.arch,
    offset : IntInf.int,
    size : IntInf.int,
    alignLog2 : int,
    data : Word8Vector.vector
  }

  (* Complete decoded thin Mach-O binary. *)
  type macho = {
    header : header,
    segments : segment list,
    sections : section list,
    symbols : symbol list,
    dylibs : string list,
    rpaths : string list,
    uuid : Word8Vector.vector option,
    entryOff : IntInf.int option,
    functionStarts : IntInf.int list,
    hasCodeSignature : bool
  }

  (* ---- Detection & Parsing ---- *)

  (* `isMachO bytes` returns `true` iff `bytes` begins with a thin Mach-O 32/64-bit magic. *)
  val isMachO : Word8Vector.vector -> bool
  (* `isFat bytes` returns `true` iff `bytes` begins with `FAT_MAGIC` or `FAT_MAGIC_64`. *)
  val isFat : Word8Vector.vector -> bool

  (* `parse limits bytes` parses a thin Mach-O 32- or 64-bit file. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> macho

  (* `parseFat limits bytes` extracts all architecture slices from a Universal Fat binary (`FAT_MAGIC` or `FAT_MAGIC_64`). *)
  val parseFat : BinfmtLimits.limits -> Word8Vector.vector -> fat_slice list

  (* `extractArch limits (arch, fatBytes)` locates and parses the slice matching `arch` inside a Fat binary. *)
  val extractArch : BinfmtLimits.limits -> BinfmtArch.arch * Word8Vector.vector -> macho option

  (* ---- Writing Mach-O 64-bit Objects, Fat Binaries & Ad-Hoc Code Signatures ---- *)

  (* Section specification for `encodeObject64`. *)
  type obj_section_spec = {
    sectName : string,
    segName : string,
    alignLog2 : int,
    flags : Word32.word,
    data : Word8Vector.vector
  }

  (* Symbol specification for `encodeObject64`. *)
  type obj_symbol_spec = {
    name : string,
    sectionIndex : int, (* `0` = external undefined, `>= 1` = 1-based section index. *)
    isExternal : bool,
    value : IntInf.int
  }

  (* Relocation specification for `encodeObject64`. *)
  type obj_reloc_spec = {
    sectionIndex : int, (* 1-based section index *)
    address : int,
    symName : string,
    kind : BinfmtArch.reloc_kind
  }

  (* `encodeObject64 spec` emits a valid Mach-O 64-bit `MH_OBJECT` (`.o`) file for `x86_64` or `arm64`. *)
  val encodeObject64 : {
    arch : BinfmtArch.arch,
    sections : obj_section_spec list,
    symbols : obj_symbol_spec list,
    relocations : obj_reloc_spec list
  } -> Word8Vector.vector

  (* `encodeFat slices` packs multiple thin Mach-O binaries into an Apple Universal Fat binary (`FAT_MAGIC`). *)
  val encodeFat : Word8Vector.vector list -> Word8Vector.vector

  (* `encodeAdhocCodeSignature {identifier, imageBytes}` builds a SHA-256 Apple SuperBlob (`0xFADE0CC0`) + `CodeDirectory` (`0xFADE0C02`) for `LC_CODE_SIGNATURE`. *)
  val encodeAdhocCodeSignature : {identifier : string, imageBytes : Word8Vector.vector} -> Word8Vector.vector
end
