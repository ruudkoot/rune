(* Complete Windows COFF (`.obj`) and PE32/PE32+ (`.exe`/`.dll`) reader,
   writer, RFC 1071 image checksum, and RVA/offset mapper
   (docs/plans/lib/binfmt.md, M4).

   Area: Compiler and languages

   See also: `BINFMT_ARCH`, `BINFMT_OBJ`, `BINFMT_AR` *)
signature BINFMT_PE =
sig
  (* ---- Types ---- *)

  (* Windows PE/COFF container variant (`CoffObject`, `Pe32`, or `Pe32Plus`). *)
  datatype pe_kind = CoffObject | Pe32 | Pe32Plus

  (* Parsed COFF file header (`IMAGE_FILE_HEADER`). *)
  type coff_header = {
    kind : pe_kind,
    machine : int,
    arch : BinfmtArch.arch,
    numberOfSections : int,
    timestamp : Word32.word,
    pointerToSymbolTable : int,
    numberOfSymbols : int,
    sizeOfOptionalHeader : int,
    characteristics : int
  }

  (* Parsed PE Optional Header (`IMAGE_OPTIONAL_HEADER32` / `IMAGE_OPTIONAL_HEADER64`). *)
  type optional_header = {
    isPe32Plus : bool,
    entryPointRva : Word32.word,
    imageBase : IntInf.int,
    sectionAlignment : int,
    fileAlignment : int,
    sizeOfImage : int,
    sizeOfHeaders : int,
    checksum : Word32.word,
    subsystem : int,
    dllCharacteristics : int,
    dataDirectories : (Word32.word * Word32.word) vector (* 16 `(rva, size)` pairs *)
  }

  (* Parsed COFF / PE section header and payload bytes. *)
  type section = {
    index : int,         (* 1-based COFF section index. *)
    name : string,
    virtualSize : int,
    virtualAddress : Word32.word,
    sizeOfRawData : int,
    pointerToRawData : int,
    pointerToRelocations : int,
    numberOfRelocations : int,
    characteristics : Word32.word,
    data : Word8Vector.vector
  }

  (* Parsed COFF symbol (`IMAGE_SYMBOL`). *)
  type symbol = {
    index : int,
    name : string,
    value : Word32.word,
    sectionNumber : int, (* `0` = undefined, `~1` = absolute, `~2` = debug, `>= 1` = 1-based section. *)
    symType : int,
    storageClass : int   (* `2` = `IMAGE_SYM_CLASS_EXTERNAL`, `3` = `IMAGE_SYM_CLASS_STATIC`. *)
  }

  (* Parsed COFF relocation (`IMAGE_RELOCATION`). *)
  type relocation = {
    sectionIndex : int,
    virtualAddress : Word32.word,
    symbolIndex : int,
    symbolName : string,
    rawType : int,
    kind : BinfmtArch.reloc_kind
  }

  (* Parsed PE Import Directory entry (one DLL and its imported symbols/ordinals). *)
  type import_entry = {
    dllName : string,
    functions : string list
  }

  (* Parsed PE Export Directory symbol entry. *)
  type export_entry = {
    ordinal : int,
    name : string option,
    rva : Word32.word
  }

  (* Parsed PE Base Relocation (`.reloc`) entry. *)
  type base_reloc = {
    rva : Word32.word,
    relocType : int
  }

  (* Parsed x64 `.pdata` `RUNTIME_FUNCTION` unwind entry. *)
  type runtime_function = {
    beginRva : Word32.word,
    endRva : Word32.word,
    unwindInfoRva : Word32.word
  }

  (* Parsed PE CodeView PDB70 debug directory entry. *)
  type pdb_info = {
    guid : Word8Vector.vector,
    age : Word32.word,
    path : string
  }

  (* Complete decoded COFF object or PE32/PE32+ image. *)
  type pe = {
    coff : coff_header,
    optional : optional_header option,
    sections : section list,
    symbols : symbol list,
    relocations : relocation list,
    imports : import_entry list,
    exports : export_entry list,
    baseRelocs : base_reloc list,
    runtimeFunctions : runtime_function list,
    pdb : pdb_info option
  }

  (* ---- Well-Known Section Characteristics ---- *)

  (* `IMAGE_SCN_CNT_CODE` executable code section flag (`0x20`). *)
  val scnCntCode : Word32.word
  (* `IMAGE_SCN_CNT_INITIALIZED_DATA` initialized data section flag (`0x40`). *)
  val scnCntInitializedData : Word32.word
  (* `IMAGE_SCN_CNT_UNINITIALIZED_DATA` BSS section flag (`0x80`). *)
  val scnCntUninitializedData : Word32.word
  (* `IMAGE_SCN_MEM_EXECUTE` executable memory section flag (`0x20000000`). *)
  val scnMemExecute : Word32.word
  (* `IMAGE_SCN_MEM_READ` readable memory section flag (`0x40000000`). *)
  val scnMemRead : Word32.word
  (* `IMAGE_SCN_MEM_WRITE` writable memory section flag (`0x80000000`). *)
  val scnMemWrite : Word32.word

  (* ---- Detection, Parsing & Utilities ---- *)

  (* `isPe bytes` returns `true` iff `bytes` is a DOS MZ + `PE\0\0` image. *)
  val isPe : Word8Vector.vector -> bool
  (* `isCoff bytes` returns `true` iff `bytes` looks like a raw COFF `.obj` file. *)
  val isCoff : Word8Vector.vector -> bool

  (* `parse limits bytes` parses either a PE32/PE32+ image or a COFF `.obj` file. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> pe

  (* `rvaToOffset (pe, rva)` converts a PE Relative Virtual Address to a file offset. *)
  val rvaToOffset : pe * Word32.word -> int option

  (* `computePeChecksum bytes` computes the standard Windows RFC 1071 folded PE image checksum. *)
  val computePeChecksum : Word8Vector.vector -> Word32.word

  (* `relocKindFromCoff (arch, raw)` maps a COFF relocation type code to `BinfmtArch.reloc_kind`. *)
  val relocKindFromCoff : BinfmtArch.arch * int -> BinfmtArch.reloc_kind
  (* `relocKindToCoff (arch, kind)` maps a neutral `BinfmtArch.reloc_kind` to its COFF relocation code. *)
  val relocKindToCoff : BinfmtArch.arch * BinfmtArch.reloc_kind -> int

  (* ---- Writing Linkable COFF `.obj` and PE32+ `.exe` ---- *)

  (* Section specification for `encodeCoff`. *)
  type coff_section_spec = {
    name : string,
    characteristics : Word32.word,
    data : Word8Vector.vector
  }

  (* Symbol specification for `encodeCoff`. *)
  type coff_symbol_spec = {
    name : string,
    value : Word32.word,
    sectionName : string option, (* `NONE` = undefined external *)
    isFunction : bool,
    isExternal : bool
  }

  (* Relocation specification for `encodeCoff`. *)
  type coff_reloc_spec = {
    sectionName : string,
    offset : Word32.word,
    symName : string,
    kind : BinfmtArch.reloc_kind
  }

  (* `encodeCoff spec` emits a linkable Windows COFF `.obj` file (accepted directly by `x86_64-w64-mingw32-gcc` and `llvm-readobj`). *)
  val encodeCoff : {
    arch : BinfmtArch.arch,
    sections : coff_section_spec list,
    symbols : coff_symbol_spec list,
    relocations : coff_reloc_spec list
  } -> Word8Vector.vector

  (* `encodePe64 spec` emits a valid Windows PE32+ (`.exe`) image with DOS MZ stub, Optional Header, section alignment, and computed PE checksum. *)
  val encodePe64 : {
    arch : BinfmtArch.arch,
    imageBase : IntInf.int,
    entryOffset : Word32.word,
    subsystem : int,
    code : Word8Vector.vector,
    rdata : Word8Vector.vector,
    data : Word8Vector.vector
  } -> Word8Vector.vector
end
