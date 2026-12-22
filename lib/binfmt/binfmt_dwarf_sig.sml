(* DWARF v2-v5 Debug Information (`.debug_line`, `.debug_info`/`.debug_abbrev`)
   and `.eh_frame` / `.debug_frame` Call Frame Information (CFI) unwind codec
   and evaluator (docs/plans/lib/binfmt.md, M7).

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_OBJ`, `BINARY` *)
signature BINFMT_DWARF =
sig
  (* ---- `.debug_line` Line Number Program ---- *)

  (* One decoded source-location row emitted by a DWARF `.debug_line` state machine. *)
  type line_row = {
    address : IntInf.int,
    file : string,
    line : int,
    column : int,
    isStmt : bool,
    endSequence : bool
  }

  (* Decoded DWARF line program unit (directories, files, and sorted PC rows). *)
  type line_program = {
    version : int,
    directories : string list,
    files : string list,
    rows : line_row list
  }

  (* `decodeLineProgram {order, addressSize} bytes` decodes all DWARF v2-v5 `.debug_line` compilation units in `bytes`. *)
  val decodeLineProgram : {order : Binary.order, addressSize : int} -> Word8Vector.vector -> line_program list

  (* `lookupAddress (programs, pc)` resolves machine PC `pc` to its closest preceding `line_row`. *)
  val lookupAddress : line_program list * IntInf.int -> line_row option

  (* `encodeLineProgramV4 spec` encodes a compliant DWARF v4 `.debug_line` section from directory, files, and rows. *)
  val encodeLineProgramV4 : {
    order : Binary.order,
    addressSize : int,
    directories : string list,
    files : (string * int) list, (* `(filename, dirIndex)` where `dirIndex` is 0 or 1-based *)
    rows : {address : IntInf.int, fileIndex : int, line : int, column : int, isStmt : bool} list,
    endAddress : IntInf.int
  } -> Word8Vector.vector

  (* ---- `.debug_info` & `.debug_abbrev` Compilation Unit & Subprogram DIEs ---- *)

  (* Decoded `DW_TAG_subprogram` DIE describing a function's PC range. *)
  type subprogram_die = {
    name : string,
    lowPc : IntInf.int,
    highPc : IntInf.int
  }

  (* Decoded `DW_TAG_compile_unit` DIE with metadata and child subprograms. *)
  type compile_unit = {
    version : int,
    producer : string,
    name : string,
    compDir : string,
    lowPc : IntInf.int,
    highPc : IntInf.int,
    stmtListOffset : IntInf.int option,
    subprograms : subprogram_die list
  }

  (* `decodeCompileUnits {order, debugInfo, debugAbbrev, debugStr}` parses DWARF v4/v5 compilation units and subprograms. *)
  val decodeCompileUnits : {
    order : Binary.order,
    debugInfo : Word8Vector.vector,
    debugAbbrev : Word8Vector.vector,
    debugStr : Word8Vector.vector
  } -> compile_unit list

  (* `encodeCompileUnitV4 {order, addressSize, cu}` emits `(debugInfoBytes, debugAbbrevBytes)` verified by `llvm-dwarfdump --verify`. *)
  val encodeCompileUnitV4 : {
    order : Binary.order,
    addressSize : int,
    cu : compile_unit
  } -> {debugInfo : Word8Vector.vector, debugAbbrev : Word8Vector.vector}

  (* ---- `.eh_frame` / CFI Call Frame Unwind ---- *)

  (* Call Frame Information (`DW_CFA_*`) unwind bytecode operation. *)
  datatype cfi_op =
      CfaAdvanceLoc of int
    | CfaDefCfa of int * int
    | CfaDefCfaRegister of int
    | CfaDefCfaOffset of int
    | CfaOffset of int * int (* `(reg, signedOffset)` *)
    | CfaSameValue of int
    | CfaRestore of int
    | CfaNop

  (* Decoded `.eh_frame` Common Information Entry (CIE). *)
  type cie = {
    offset : int,
    version : int,
    augmentation : string,
    codeAlign : int,
    dataAlign : int,
    retAddrReg : int,
    fdeEncoding : int,
    initialOps : cfi_op list
  }

  (* Decoded `.eh_frame` Frame Description Entry (FDE) covering one function's PC range. *)
  type fde = {
    offset : int,
    cieOffset : int,
    pcBegin : IntInf.int,
    pcRange : IntInf.int,
    ops : cfi_op list
  }

  (* Evaluated unwind rule at a specific PC address. *)
  type unwind_row = {
    pc : IntInf.int,
    cfaReg : int,
    cfaOffset : int,
    savedRegs : (int * int) list (* `(dwarfReg, offsetFromCfa)` *)
  }

  (* `decodeEhFrame {order, addressSize, sectionVaddr} bytes` parses all CIEs and FDEs in an `.eh_frame` section. *)
  val decodeEhFrame : {order : Binary.order, addressSize : int, sectionVaddr : IntInf.int} -> Word8Vector.vector -> {cies : cie list, fdes : fde list}

  (* `evaluateUnwind (cie, fde, targetPc)` evaluates CFI instructions up to `targetPc` to recover the CFA and saved register offsets. *)
  val evaluateUnwind : cie * fde * IntInf.int -> unwind_row

  (* `encodeEhFrameX64 {sectionVaddr, fdes}` encodes a standard x86-64 `.eh_frame` section (`CIE` + `FDE`s + zero terminator). *)
  val encodeEhFrameX64 : {
    sectionVaddr : IntInf.int,
    fdes : {pcBegin : IntInf.int, pcRange : IntInf.int, ops : cfi_op list} list
  } -> Word8Vector.vector

  (* ---- Sections of a Relocatable Object ---- *)

  (* What a field of an object's debug section names, which a linker puts there.

     A place in the code's section, by its offset in it; the start of the
     object's `.debug_line`; or of its `.debug_abbrev`. *)
  datatype place = InCode of int | InLines | InAbbrevs

  (* A section of a relocatable object: its bytes, and the fields that name a place, by their offsets, which hold zeros. *)
  type object_section = {bytes : Word8Vector.vector, places : (int * place) list}

  (* `objectLines {order, addressSize, directories, files, rows, size}` is the DWARF v4 `.debug_line` of an object's code of `size` bytes, one sequence.

     Each row holds from the offset `at` in the code to the next row's, so
     the rows go by `at`; `file` counts from 1 in `files`, whose elements
     are as `encodeLineProgramV4`'s, and a line of 0 says that the code is
     of no line. Its one place is an address, of `addressSize` bytes.

     Raises `BinfmtError.Error` where the rows are not by `at` or pass `size`. *)
  val objectLines : {
    order : Binary.order,
    addressSize : int,
    directories : string list,
    files : (string * int) list,
    rows : {at : int, file : int, line : int, column : int} list,
    size : int
  } -> object_section

  (* `objectUnit {order, addressSize, producer, name, compDir, size, functions}` is the DWARF v4 compilation unit of an object's code, and its abbreviations.

     The code has `size` bytes; the unit has a `DW_TAG_subprogram` for each
     function, whose `start` is its offset in the code. The places are the
     addresses, of `addressSize` bytes, and the offsets of the
     abbreviations and of the line program, of 4. *)
  val objectUnit : {
    order : Binary.order,
    addressSize : int,
    producer : string,
    name : string,
    compDir : string,
    size : int,
    functions : {name : string, start : int, size : int} list
  } -> {debugInfo : object_section, debugAbbrev : Word8Vector.vector}

  (* `objectFrames {returnAddress, rules, functions}` is the `.eh_frame` of an object's code, but for the zeros that end the section.

     A linker puts those after every object's. The return address is in
     the register the ABI numbers `returnAddress`: 16 (`rip`) on x86-64, 30
     (`x30`) on AArch64. It has a CIE for each
     element of `rules`, its instructions that element, and an FDE for each
     function, of the CIE that `rule` counts to from 0, its own instructions
     `ops`. The places are the functions' starts, each
     in 32 bits the distance from its own field. Every record is a multiple
     of 8 bytes.

     Raises `BinfmtError.Error` where a `rule` is of no CIE. *)
  val objectFrames : {
    returnAddress : int,
    rules : cfi_op list list,
    functions : {rule : int, start : int, size : int, ops : cfi_op list} list
  } -> object_section
end
