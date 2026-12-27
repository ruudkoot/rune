(* Unified binary reader, debugger lookups, cross-platform object builder, and
   mini static linker (docs/plans/lib/binfmt.md, M8).

   Supports ELF, PE/COFF, Mach-O/Fat, `ar`, and WebAssembly inspection plus
   ELF, COFF, and Mach-O relocatable object emission and ELF64 static linking.

   Area: Compiler and languages

   See also: `BINFMT_ARCH`, `BINFMT_ELF`, `BINFMT_PE`, `BINFMT_MACHO`, `BINFMT_AR`, `BINFMT_DWARF` *)
signature BINFMT_OBJ =
sig
  (* ---- Unified Read Model ---- *)

  (* High-level binary artifact role. *)
  datatype obj_kind = Object | Executable | SharedLibrary | CoreDump | Archive

  (* High-level semantic classification of a binary section. *)
  datatype section_kind = Code | ReadOnlyData | Data | Bss | Debug | Metadata | OtherSection

  (* Format-independent section record. *)
  type section = {
    name : string,
    kind : section_kind,
    addr : IntInf.int,
    size : IntInf.int,
    align : int,
    data : Word8Vector.vector
  }

  (* Format-independent symbol record. *)
  type symbol = {
    name : string,
    sectionName : string option,
    address : IntInf.int,
    size : IntInf.int,
    isGlobal : bool,
    isDefined : bool,
    isFunction : bool
  }

  (* Format-independent relocation record. *)
  type relocation = {
    sectionName : string,
    offset : IntInf.int,
    symbolName : string,
    kind : BinfmtArch.reloc_kind,
    addend : IntInf.int
  }

  (* Unified view of any ELF, PE/COFF, Mach-O/Fat, `ar`, or WASM file. *)
  type binary = {
    target : BinfmtArch.target,
    kind : obj_kind,
    entryPoint : IntInf.int option,
    sections : section list,
    symbols : symbol list,
    relocations : relocation list,
    imports : string list,
    exports : string list,
    buildId : Word8Vector.vector option,
    linePrograms : BinfmtDwarf.line_program list,
    ehFrame : {cies : BinfmtDwarf.cie list, fdes : BinfmtDwarf.fde list} option
  }

  (* ---- Auto-Detecting Reader & Debugger Lookups ---- *)

  (* `parse limits bytes` auto-detects ELF, PE/COFF, Mach-O/Fat, `ar`, or WASM and returns a unified `binary`.

     Raises: `BinfmtError.Error` on unrecognized format, malformed headers, or exceeded limits. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> binary

  (* `parseFile limits path` reads `path` from disk up to `#maxFileBytes limits` and parses it via `parse`.

     Raises: `BinfmtError.Error` if the file exceeds `#maxFileBytes limits` or fails parsing. *)
  val parseFile : BinfmtLimits.limits -> string -> binary

  (* `findSection (name, bin)` looks up section `name` in `bin`. *)
  val findSection : string * binary -> section option

  (* `findSymbol (name, bin)` looks up symbol `name` in `bin`. *)
  val findSymbol : string * binary -> symbol option

  (* `symbolAtAddress (bin, addr)` finds the defined symbol enclosing `addr` (for disassemblers and stack traces). *)
  val symbolAtAddress : binary * IntInf.int -> symbol option

  (* `sourceLocationAtAddress (bin, addr)` resolves machine PC `addr` via DWARF `.debug_line` to its source `line_row`. *)
  val sourceLocationAtAddress : binary * IntInf.int -> BinfmtDwarf.line_row option

  (* ---- Cross-Platform Relocatable Object Builder ---- *)

  (* Section specification for `buildObject`. *)
  type build_section = {
    name : string,
    kind : section_kind,
    align : int,
    data : Word8Vector.vector
  }

  (* Symbol specification for `buildObject`. *)
  type build_symbol = {
    name : string,
    sectionName : string option, (* `NONE` = undefined external symbol *)
    offset : IntInf.int,
    size : IntInf.int,
    isGlobal : bool,
    isFunction : bool
  }

  (* Relocation specification for `buildObject`. *)
  type build_reloc = {
    sectionName : string,
    offset : IntInf.int,
    symName : string,
    kind : BinfmtArch.reloc_kind,
    addend : IntInf.int
  }

  (* Complete platform-neutral object file specification for `buildObject`. *)
  type object_spec = {
    target : BinfmtArch.target,
    sections : build_section list,
    symbols : build_symbol list,
    relocations : build_reloc list
  }

  (* `buildObject spec` emits a native linkable object file (ELF `.o`, Windows COFF `.obj`, or macOS Mach-O `.o`) matching `#target spec`.

     Raises: `BinfmtError.Error` on unsupported target format/width, unknown section names, or out-of-range offsets. *)
  val buildObject : object_spec -> Word8Vector.vector

  (* ---- Pure-SML Mini Static Linker (ELF64) ---- *)

  (* `linkElf64 {target, baseAddr, entrySymbol, objects, archives}` links ELF64 `.o` objects and `.a` archives into a static executable.

     Merges `.text`, `.rodata`, and `.data` sections, pulls archive members
     satisfying undefined references, resolves local and global symbol addresses,
     and patches relocations using `BinfmtArch.applyRelocation`.

     Raises: `BinfmtError.Error` on unsupported targets, undefined symbols, out-of-bounds relocation offsets, or relocation overflow. *)
  val linkElf64 : {
    target : BinfmtArch.target,
    baseAddr : IntInf.int,
    entrySymbol : string,
    objects : Word8Vector.vector list,
    archives : Word8Vector.vector list
  } -> Word8Vector.vector
end
