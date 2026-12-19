(* Complete ELF32 and ELF64 (little- and big-endian) reader, `SHF_COMPRESSED`
   decompressor, linkable `ET_REL` and standalone `ET_EXEC` writer, and surgical
   section/note/symbol updater (docs/plans/lib/binfmt.md, M3).

   Area: Compiler and languages

   See also: `BINFMT_ARCH`, `BINFMT_OBJ`, `BINFMT_DWARF` *)
signature BINFMT_ELF =
sig
  (* ---- Types ---- *)

  (* ELF object file type (`e_type`). *)
  datatype elf_type = EtNone | EtRel | EtExec | EtDyn | EtCore | EtOther of int
  (* ELF symbol binding (`STB_*`). *)
  datatype sym_bind = StbLocal | StbGlobal | StbWeak | StbOther of int
  (* ELF symbol type (`STT_*`). *)
  datatype sym_type = SttNotype | SttObject | SttFunc | SttSection | SttFile | SttCommon | SttTls | SttOther of int
  (* ELF symbol visibility (`STV_*`). *)
  datatype sym_vis  = StvDefault | StvInternal | StvHidden | StvProtected

  (* Parsed ELF file header (`Elf32_Ehdr` / `Elf64_Ehdr`). *)
  type header = {
    width : BinfmtArch.bit_width,
    endian : Binary.order,
    osAbi : int,
    abiVersion : int,
    elfType : elf_type,
    arch : BinfmtArch.arch,
    machine : int,
    entry : IntInf.int,
    phoff : IntInf.int,
    shoff : IntInf.int,
    flags : Word32.word,
    phnum : int,
    shnum : int,
    shstrndx : int
  }

  (* Parsed ELF program header (`Elf32_Phdr` / `Elf64_Phdr`). *)
  type phdr = {
    pType : Word32.word,
    flags : Word32.word,
    offset : IntInf.int,
    vaddr : IntInf.int,
    paddr : IntInf.int,
    filesz : IntInf.int,
    memsz : IntInf.int,
    align : IntInf.int
  }

  (* Parsed ELF section header and payload bytes (`Elf32_Shdr` / `Elf64_Shdr`). *)
  type section = {
    index : int,
    name : string,
    shType : Word32.word,
    flags : IntInf.int,
    addr : IntInf.int,
    offset : IntInf.int,
    size : IntInf.int,
    link : int,
    info : int,
    addrAlign : IntInf.int,
    entSize : IntInf.int,
    data : Word8Vector.vector
  }

  (* Parsed ELF symbol (`Elf32_Sym` / `Elf64_Sym`). *)
  type symbol = {
    index : int,
    name : string,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    shndx : int,         (* `0` = `SHN_UNDEF`, `0xFFF1` = `SHN_ABS`, `0xFFF2` = `SHN_COMMON`. *)
    value : IntInf.int,
    size : IntInf.int
  }

  (* Parsed ELF relocation (`Elf*_Rel` / `Elf*_Rela`). *)
  type relocation = {
    sectionIndex : int,
    targetSectionIndex : int,
    offset : IntInf.int,
    symIndex : int,
    symName : string,
    rawType : int,
    kind : BinfmtArch.reloc_kind,
    addend : IntInf.int
  }

  (* Parsed `PT_DYNAMIC` / `.dynamic` entry. *)
  type dynamic_entry = {
    tag : IntInf.int,
    value : IntInf.int,
    strValue : string option
  }

  (* Parsed ELF note (`SHT_NOTE` / `PT_NOTE`, e.g. `NT_GNU_BUILD_ID`). *)
  type note = {
    name : string,
    noteType : Word32.word,
    desc : Word8Vector.vector
  }

  (* Complete decoded ELF file. *)
  type elf = {
    header : header,
    phdrs : phdr list,
    sections : section list,
    symbols : symbol list,
    dynSymbols : symbol list,
    relocations : relocation list,
    dynamic : dynamic_entry list,
    notes : note list,
    interp : string option
  }

  (* ---- Well-Known ELF Constants ---- *)

  (* `SHT_NULL` inactive section type (`0`). *)
  val shtNull : Word32.word
  (* `SHT_PROGBITS` program-defined section type (`1`). *)
  val shtProgbits : Word32.word
  (* `SHT_SYMTAB` symbol table section type (`2`). *)
  val shtSymtab : Word32.word
  (* `SHT_STRTAB` string table section type (`3`). *)
  val shtStrtab : Word32.word
  (* `SHT_RELA` relocation with explicit addends section type (`4`). *)
  val shtRela : Word32.word
  (* `SHT_DYNAMIC` dynamic linking section type (`6`). *)
  val shtDynamic : Word32.word
  (* `SHT_NOTE` note section type (`7`). *)
  val shtNote : Word32.word
  (* `SHT_NOBITS` zero-filled BSS section type (`8`). *)
  val shtNobits : Word32.word
  (* `SHT_REL` relocation without explicit addends section type (`9`). *)
  val shtRel : Word32.word
  (* `SHT_DYNSYM` dynamic symbol table section type (`11`). *)
  val shtDynsym : Word32.word

  (* `SHF_WRITE` writable section flag (`0x1`). *)
  val shfWrite : IntInf.int
  (* `SHF_ALLOC` memory-resident section flag (`0x2`). *)
  val shfAlloc : IntInf.int
  (* `SHF_EXECINSTR` executable code section flag (`0x4`). *)
  val shfExecInstr : IntInf.int
  (* `SHF_MERGE` mergeable constants section flag (`0x10`). *)
  val shfMerge : IntInf.int
  (* `SHF_STRINGS` null-terminated strings section flag (`0x20`). *)
  val shfStrings : IntInf.int
  (* `SHF_INFO_LINK` section `sh_info` holds section index flag (`0x40`). *)
  val shfInfoLink : IntInf.int
  (* `SHF_COMPRESSED` zlib/zstd compressed section flag (`0x800`). *)
  val shfCompressed : IntInf.int

  (* `PT_LOAD` loadable program segment type (`1`). *)
  val ptLoad : Word32.word
  (* `PT_DYNAMIC` dynamic linking segment type (`2`). *)
  val ptDynamic : Word32.word
  (* `PT_INTERP` dynamic linker path segment type (`3`). *)
  val ptInterp : Word32.word
  (* `PT_NOTE` auxiliary note segment type (`4`). *)
  val ptNote : Word32.word
  (* `PT_GNU_EH_FRAME` unwind header segment type (`0x6474E550`). *)
  val ptGnuEhFrame : Word32.word
  (* `PT_GNU_STACK` stack executability segment type (`0x6474E551`). *)
  val ptGnuStack : Word32.word
  (* `PT_GNU_RELRO` read-only after relocation segment type (`0x6474E552`). *)
  val ptGnuRelro : Word32.word

  (* `PF_X` executable segment permission flag (`1`). *)
  val pfX : Word32.word
  (* `PF_W` writable segment permission flag (`2`). *)
  val pfW : Word32.word
  (* `PF_R` readable segment permission flag (`4`). *)
  val pfR : Word32.word

  (* ---- Reading, Inspection & Decompression ---- *)

  (* `isElf bytes` returns `true` iff `bytes` begins with `\x7FELF`.

     Example: `BinfmtElf.isElf (Word8Vector.fromList [0wx7F, 0wx45, 0wx4C, 0wx46])` *)
  val isElf : Word8Vector.vector -> bool

  (* `parse limits bytes` parses an ELF32 or ELF64 (LE or BE) binary into `elf`. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> elf

  (* `findSection (name, elf)` returns the first section with matching `name`. *)
  val findSection : string * elf -> section option

  (* `sectionDataDecompressed limits (elf, sec)` returns `sec`'s payload, transparently decompressing `SHF_COMPRESSED` (`Zlib` or `Zstd`) sections. *)
  val sectionDataDecompressed : BinfmtLimits.limits -> elf * section -> Word8Vector.vector

  (* `buildId elf` extracts the `NT_GNU_BUILD_ID` bytes if present in `notes`. *)
  val buildId : elf -> Word8Vector.vector option

  (* `vaddrToOffset (elf, vaddr)` maps virtual address `vaddr` to its file byte offset via `PT_LOAD` segments. *)
  val vaddrToOffset : elf * IntInf.int -> IntInf.int option

  (* `neededLibs elf` returns all `DT_NEEDED` shared library names in order. *)
  val neededLibs : elf -> string list

  (* ---- Relocation Code Conversion ---- *)

  (* `relocKindFromElf (arch, raw)` maps an ELF machine relocation code to `BinfmtArch.reloc_kind`. *)
  val relocKindFromElf : BinfmtArch.arch * int -> BinfmtArch.reloc_kind
  (* `relocKindToElf (arch, kind)` maps a neutral `BinfmtArch.reloc_kind` to its ELF relocation code. *)
  val relocKindToElf : BinfmtArch.arch * BinfmtArch.reloc_kind -> int

  (* ---- Writing Linkable Objects (`ET_REL`) & Standalone Executables (`ET_EXEC`) ---- *)

  (* Section specification for `encodeObject`. *)
  type obj_section = {
    name : string,
    shType : Word32.word,
    flags : IntInf.int,
    addrAlign : IntInf.int,
    entSize : IntInf.int,
    data : Word8Vector.vector
  }

  (* Symbol specification for `encodeObject`. *)
  type obj_symbol = {
    name : string,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    sectionName : string option, (* `NONE` = `SHN_UNDEF` external symbol. *)
    value : IntInf.int,
    size : IntInf.int
  }

  (* Relocation specification for `encodeObject`. *)
  type obj_reloc = {
    sectionName : string,
    offset : IntInf.int,
    symName : string,
    kind : BinfmtArch.reloc_kind,
    addend : IntInf.int
  }

  (* `encodeObject spec` builds a compliant linkable ELF32/ELF64 `ET_REL` (`.o`) object file.

     Automatically orders `STB_LOCAL` before `STB_GLOBAL`/`STB_WEAK`, sets
     `.symtab` `sh_info`, emits `.rela.<sec>` sections, and includes a
     non-executable `.note.GNU-stack` section. *)
  val encodeObject : {
    target : BinfmtArch.target,
    sections : obj_section list,
    symbols : obj_symbol list,
    relocations : obj_reloc list
  } -> Word8Vector.vector

  (* `encodeExecutable spec` builds a standalone runnable static ELF64 `ET_EXEC` binary. *)
  val encodeExecutable : {
    target : BinfmtArch.target,
    baseAddr : IntInf.int,
    entryOffset : IntInf.int,
    code : Word8Vector.vector,
    rodata : Word8Vector.vector,
    data : Word8Vector.vector,
    symbols : obj_symbol list,
    extraSections : obj_section list
  } -> Word8Vector.vector

  (* ---- Surgical Updates ---- *)

  (* `encodeNote {name, noteType, desc}` encodes one 4-byte-aligned ELF note record. *)
  val encodeNote : note -> Word8Vector.vector

  (* `setBuildId (buildIdBytes, elfBytes)` appends or replaces `.note.gnu.build-id` in an `ET_REL` object. *)
  val setBuildId : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
end
