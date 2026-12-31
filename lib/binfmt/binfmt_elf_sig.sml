(* Complete ELF32 and ELF64 (little- and big-endian) reader, `SHF_COMPRESSED`
   header reader, linkable `ET_REL` and standalone `ET_EXEC` writer, and surgical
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
  (* `SHT_HASH` System V symbol hash table section type (`5`). *)
  val shtHash : Word32.word
  (* `SHT_INIT_ARRAY` array of initialisers section type (`14`). *)
  val shtInitArray : Word32.word
  (* `SHT_FINI_ARRAY` array of finalisers section type (`15`). *)
  val shtFiniArray : Word32.word
  (* `SHT_PREINIT_ARRAY` array of pre-initialisers section type (`16`). *)
  val shtPreinitArray : Word32.word
  (* `SHT_GROUP` section group (COMDAT) section type (`17`). *)
  val shtGroup : Word32.word
  (* `SHT_GNU_HASH` GNU symbol hash table section type (`0x6FFFFFF6`). *)
  val shtGnuHash : Word32.word
  (* `SHT_GNU_verdef` version definitions section type (`0x6FFFFFFD`). *)
  val shtGnuVerdef : Word32.word
  (* `SHT_GNU_verneed` versions needed section type (`0x6FFFFFFE`). *)
  val shtGnuVerneed : Word32.word
  (* `SHT_GNU_versym` symbol version indices section type (`0x6FFFFFFF`). *)
  val shtGnuVersym : Word32.word
  (* `SHT_X86_64_UNWIND` x86-64 unwind tables (`.eh_frame`) section type (`0x70000001`). *)
  val shtX86_64Unwind : Word32.word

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
  (* `SHF_GROUP` member of a section group flag (`0x200`). *)
  val shfGroup : IntInf.int
  (* `SHF_TLS` thread-local storage section flag (`0x400`). *)
  val shfTls : IntInf.int

  (* `SHN_UNDEF` undefined symbol section index (`0`). *)
  val shnUndef : int
  (* `SHN_ABS` absolute symbol section index (`0xFFF1`). *)
  val shnAbs : int
  (* `SHN_COMMON` common symbol section index (`0xFFF2`). *)
  val shnCommon : int

  (* `PT_LOAD` loadable program segment type (`1`). *)
  val ptLoad : Word32.word
  (* `PT_DYNAMIC` dynamic linking segment type (`2`). *)
  val ptDynamic : Word32.word
  (* `PT_INTERP` dynamic linker path segment type (`3`). *)
  val ptInterp : Word32.word
  (* `PT_NOTE` auxiliary note segment type (`4`). *)
  val ptNote : Word32.word
  (* `PT_PHDR` program header table segment type (`6`). *)
  val ptPhdr : Word32.word
  (* `PT_TLS` thread-local storage template segment type (`7`). *)
  val ptTls : Word32.word
  (* `PT_GNU_EH_FRAME` unwind header segment type (`0x6474E550`). *)
  val ptGnuEhFrame : Word32.word
  (* `PT_GNU_STACK` stack executability segment type (`0x6474E551`). *)
  val ptGnuStack : Word32.word
  (* `PT_GNU_RELRO` read-only after relocation segment type (`0x6474E552`). *)
  val ptGnuRelro : Word32.word
  (* `PT_GNU_PROPERTY` program properties segment type (`0x6474E553`). *)
  val ptGnuProperty : Word32.word

  (* `PF_X` executable segment permission flag (`1`). *)
  val pfX : Word32.word
  (* `PF_W` writable segment permission flag (`2`). *)
  val pfW : Word32.word
  (* `PF_R` readable segment permission flag (`4`). *)
  val pfR : Word32.word

  (* `DT_NULL` end of the dynamic section tag (`0`). *)
  val dtNull : IntInf.int
  (* `DT_NEEDED` a needed shared object's name tag (`1`). *)
  val dtNeeded : IntInf.int
  (* `DT_HASH` System V hash table address tag (`4`). *)
  val dtHash : IntInf.int
  (* `DT_STRTAB` dynamic string table address tag (`5`). *)
  val dtStrtab : IntInf.int
  (* `DT_SYMTAB` dynamic symbol table address tag (`6`). *)
  val dtSymtab : IntInf.int
  (* `DT_RELA` relocation table address tag (`7`). *)
  val dtRela : IntInf.int
  (* `DT_RELASZ` relocation table size tag (`8`). *)
  val dtRelasz : IntInf.int
  (* `DT_RELAENT` relocation entry size tag (`9`). *)
  val dtRelaent : IntInf.int
  (* `DT_STRSZ` dynamic string table size tag (`10`). *)
  val dtStrsz : IntInf.int
  (* `DT_SYMENT` dynamic symbol entry size tag (`11`). *)
  val dtSyment : IntInf.int
  (* `DT_INIT` initialisation function address tag (`12`). *)
  val dtInit : IntInf.int
  (* `DT_FINI` termination function address tag (`13`). *)
  val dtFini : IntInf.int
  (* `DT_SONAME` a shared object's own name tag (`14`). *)
  val dtSoname : IntInf.int
  (* `DT_DEBUG` debugger hook tag (`21`). *)
  val dtDebug : IntInf.int
  (* `DT_INIT_ARRAY` initialiser array address tag (`25`). *)
  val dtInitArray : IntInf.int
  (* `DT_FINI_ARRAY` finaliser array address tag (`26`). *)
  val dtFiniArray : IntInf.int
  (* `DT_INIT_ARRAYSZ` initialiser array size tag (`27`). *)
  val dtInitArraysz : IntInf.int
  (* `DT_FINI_ARRAYSZ` finaliser array size tag (`28`). *)
  val dtFiniArraysz : IntInf.int
  (* `DT_FLAGS` flags tag (`30`); `DF_BIND_NOW` is `8`. *)
  val dtFlags : IntInf.int
  (* `DT_PREINIT_ARRAY` pre-initialiser array address tag (`32`). *)
  val dtPreinitArray : IntInf.int
  (* `DT_PREINIT_ARRAYSZ` pre-initialiser array size tag (`33`). *)
  val dtPreinitArraysz : IntInf.int
  (* `DT_GNU_HASH` GNU hash table address tag (`0x6FFFFEF5`). *)
  val dtGnuHash : IntInf.int
  (* `DT_VERSYM` `.gnu.version` address tag (`0x6FFFFFF0`). *)
  val dtVersym : IntInf.int
  (* `DT_RELACOUNT` number of relative relocations tag (`0x6FFFFFF9`), which come first in the table. *)
  val dtRelacount : IntInf.int
  (* `DT_FLAGS_1` more flags tag (`0x6FFFFFFB`); `DF_1_NOW` is `1`, `DF_1_PIE` `0x08000000`. *)
  val dtFlags1 : IntInf.int
  (* `DT_VERNEED` `.gnu.version_r` address tag (`0x6FFFFFFE`). *)
  val dtVerneed : IntInf.int
  (* `DT_VERNEEDNUM` number of `.gnu.version_r` entries tag (`0x6FFFFFFF`). *)
  val dtVerneednum : IntInf.int

  (* ---- Reading, Inspection & Decompression ---- *)

  (* `isElf bytes` returns `true` iff `bytes` begins with `\x7FELF`.

     Example: `BinfmtElf.isElf (Word8Vector.fromList [0wx7F, 0wx45, 0wx4C, 0wx46])` *)
  val isElf : Word8Vector.vector -> bool

  (* `parse limits bytes` parses an ELF32 or ELF64 (LE or BE) binary into `elf`. *)
  val parse : BinfmtLimits.limits -> Word8Vector.vector -> elf

  (* `findSection (name, elf)` returns the first section with matching `name`. *)
  val findSection : string * elf -> section option

  (* `compressionHeader (elf, sec)` reads the `Elf32_Chdr`/`Elf64_Chdr` of an `SHF_COMPRESSED` section: `NONE` for a section without the flag.

     The algorithm `chType` is `0w1` for zlib and `0w2` for zstd; `size` and
     `addrAlign` are the uncompressed section's, and `payload` is the
     compressed stream after the header. Decompressing it is
     BinfmtElfCompressed.sectionDataDecompressed's, in lib/binfmt/obj. *)
  val compressionHeader : elf * section -> {chType : Word32.word, size : IntInf.int, addrAlign : IntInf.int, payload : Word8Vector.vector} option

  (* `buildId elf` extracts the `NT_GNU_BUILD_ID` bytes if present in `notes`. *)
  val buildId : elf -> Word8Vector.vector option

  (* `vaddrToOffset (elf, vaddr)` maps virtual address `vaddr` to its file byte offset via `PT_LOAD` segments. *)
  val vaddrToOffset : elf * IntInf.int -> IntInf.int option

  (* `neededLibs elf` returns all `DT_NEEDED` shared library names in order. *)
  val neededLibs : elf -> string list

  (* `soname elf` returns a shared object's `DT_SONAME`, if it has one. *)
  val soname : elf -> string option

  (* `symbolVersions elf` returns the `.gnu.version` index of each of `#dynSymbols elf`, in order.

     `0` is local, `1` global (unversioned), and `2` up a version of
     `versionDefinitions` or `versionNeeds`; `0x8000` is set on a hidden
     (non-default) one. Without the section every index is `1`. *)
  val symbolVersions : elf -> int vector

  (* A version a shared object defines (`Elf64_Verdef` and its first `Elf64_Verdaux`). *)
  type version_def = {index : int, flags : int, name : string}

  (* `versionDefinitions elf` lists the versions `.gnu.version_d` defines, in order. *)
  val versionDefinitions : elf -> version_def list

  (* A version a file needs of a shared object (`Elf64_Vernaux`). *)
  type version_need = {index : int, flags : int, name : string, hash : Word32.word}

  (* `versionNeeds elf` lists, for each shared object `.gnu.version_r` names, the versions needed of it. *)
  val versionNeeds : elf -> (string * version_need list) list

  (* `elfHash name` returns the System V ABI hash of `name`, as `.hash`, `vd_hash` and `vna_hash` use it.

     Example: `BinfmtElf.elfHash "GLIBC_2.2.5" = 0wx09691A75` *)
  val elfHash : string -> Word32.word

  (* `relocTypeName (arch, raw)` names an ELF relocation type, `"R_X86_64_PLT32"` for `(BinfmtArch.X86_64, 4)`.

     A type it does not know, or of an architecture other than x86-64, is
     written with its number: `"R_X86_64_99"`, `"R_aarch64_257"`. *)
  val relocTypeName : BinfmtArch.arch * int -> string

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

  (* ---- Relocatable Objects by Index (assemblers and compilers) ---- *)

  (* A section's bytes for `encodeRelocatable`: given, or `SHT_NOBITS` zeros of a size. *)
  datatype contents = Bytes of Word8Vector.vector | NoBits of IntInf.int

  (* Section specification for `encodeRelocatable`. *)
  type rel_section = {
    name : string,
    shType : Word32.word,
    flags : IntInf.int,
    addrAlign : IntInf.int,
    entSize : IntInf.int,
    contents : contents
  }

  (* Where a symbol of `encodeRelocatable` is defined: in a section by its index in the list given, or `SHN_UNDEF`, `SHN_ABS`, `SHN_COMMON`. *)
  datatype sym_place = Undefined | Absolute | Common | InSection of int

  (* Symbol specification for `encodeRelocatable`. *)
  type rel_symbol = {
    name : string,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    place : sym_place,
    value : IntInf.int,
    size : IntInf.int
  }

  (* What a relocation of `encodeRelocatable` names: a symbol by its index in the list given, or a section's own `STT_SECTION` symbol by the section's index. *)
  datatype reloc_target = ToSymbol of int | ToSection of int

  (* Relocation specification for `encodeRelocatable`: `rawType` is the machine's `R_*` number. *)
  type rel_reloc = {
    offset : IntInf.int,
    rawType : int,
    target : reloc_target,
    addend : IntInf.int
  }

  (* `encodeRelocatable {target, sections, symbols, relocations}` builds an `ET_REL` object whose symbols and relocations name each other by index.

     It takes time linear in the object's size. The object holds the null section, `sections` in order, a relocation
     section for each `(i, relocs)` of `relocations` that is not empty
     (`.rela` + the name of section `i`; `.rel` for i386), `.symtab`,
     `.strtab` and `.shstrtab`. Its symbol table is the null symbol, an
     `STT_SECTION` symbol for each section, the `STB_LOCAL` symbols of
     `symbols`, then the others, each group in the order given. A string is
     written once each time it is named: no table is searched. *)
  val encodeRelocatable : {
    target : BinfmtArch.target,
    sections : rel_section list,
    symbols : rel_symbol list,
    relocations : (int * rel_reloc list) list
  } -> Word8Vector.vector

  (* ---- Encoding ELF Records (linkers) ---- *)

  (* A section header as written: `nameOff` is an offset into `.shstrtab`. *)
  type shdr = {
    nameOff : int,
    shType : Word32.word,
    flags : IntInf.int,
    addr : IntInf.int,
    offset : IntInf.int,
    size : IntInf.int,
    link : int,
    info : int,
    addrAlign : IntInf.int,
    entSize : IntInf.int
  }

  (* A symbol as written: `nameOff` is an offset into its string table, `shndx` a section index or an `SHN_*`. *)
  type sym_entry = {
    nameOff : int,
    bind : sym_bind,
    symType : sym_type,
    visibility : sym_vis,
    shndx : int,
    value : IntInf.int,
    size : IntInf.int
  }

  (* A relocation with an addend as written (`Elf64_Rela`, `Elf32_Rela`). *)
  type rela_entry = {
    offset : IntInf.int,
    symIndex : int,
    rawType : int,
    addend : IntInf.int
  }

  (* `encodeHeader hdr` returns the 64- or 52-byte ELF header of `hdr`; its `phentsize` and `shentsize` follow `#width hdr`. *)
  val encodeHeader : header -> Word8Vector.vector

  (* `encodeProgramHeader (width, order) ph` returns the 56- or 32-byte program header of `ph`. *)
  val encodeProgramHeader : BinfmtArch.bit_width * Binary.order -> phdr -> Word8Vector.vector

  (* `encodeSectionHeader (width, order) sh` returns the 64- or 40-byte section header of `sh`. *)
  val encodeSectionHeader : BinfmtArch.bit_width * Binary.order -> shdr -> Word8Vector.vector

  (* `encodeSymbol (width, order) sym` returns the 24- or 16-byte symbol table entry of `sym`. *)
  val encodeSymbol : BinfmtArch.bit_width * Binary.order -> sym_entry -> Word8Vector.vector

  (* `encodeRela (width, order) r` returns the 24- or 12-byte relocation entry of `r`. *)
  val encodeRela : BinfmtArch.bit_width * Binary.order -> rela_entry -> Word8Vector.vector

  (* `encodeDynamicEntry (width, order) {tag, value}` returns the 16- or 8-byte `.dynamic` entry. *)
  val encodeDynamicEntry : BinfmtArch.bit_width * Binary.order -> {tag : IntInf.int, value : IntInf.int} -> Word8Vector.vector

  (* `encodeHashTable order {nbucket, names}` returns the System V `.hash` section of the dynamic symbols named `names` (index 0, the null symbol, first). *)
  val encodeHashTable : Binary.order -> {nbucket : int, names : string vector} -> Word8Vector.vector

  (* `encodeVersionSymbols order indices` returns the `.gnu.version` section: one 16-bit index per dynamic symbol. *)
  val encodeVersionSymbols : Binary.order -> int vector -> Word8Vector.vector

  (* `encodeVersionNeeds order files` returns the `.gnu.version_r` section: per needed file (its name's offset in `.dynstr`), the versions needed of it.

     Each version is `{index, flags, nameOff, hash}`: the `.gnu.version`
     index that names it, its `vna_flags`, its name's offset in `.dynstr`
     and `elfHash` of its name. *)
  val encodeVersionNeeds : Binary.order -> {fileOff : int, versions : {index : int, flags : int, nameOff : int, hash : Word32.word} list} list -> Word8Vector.vector

  (* ---- Surgical Updates ---- *)

  (* `encodeNote {name, noteType, desc}` encodes one 4-byte-aligned ELF note record, in little-endian order. *)
  val encodeNote : note -> Word8Vector.vector

  (* `setBuildId (buildIdBytes, elfBytes)` appends or replaces `.note.gnu.build-id` in an `ET_REL` object. *)
  val setBuildId : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
end
