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
    storageClass : int,  (* `2` = `IMAGE_SYM_CLASS_EXTERNAL`, `3` = `IMAGE_SYM_CLASS_STATIC`, `105` = `IMAGE_SYM_CLASS_WEAK_EXTERNAL`. *)
    aux : Word8Vector.vector (* Its auxiliary records, 18 bytes each; `#index` counts them as the file does. *)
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
  (* `IMAGE_SCN_LNK_COMDAT`, a section of which a link keeps one (`0x1000`). *)
  val scnLnkComdat : Word32.word
  (* `IMAGE_SCN_LNK_INFO`, a section for the linker, such as `.drectve` (`0x200`). *)
  val scnLnkInfo : Word32.word
  (* `IMAGE_SCN_LNK_REMOVE`, a section no image has (`0x800`). *)
  val scnLnkRemove : Word32.word
  (* `IMAGE_SCN_MEM_DISCARDABLE`, a section needed at load alone (`0x2000000`). *)
  val scnMemDiscardable : Word32.word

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

  (* ---- What a Linker Reads of an Object ---- *)

  (* `sectionAlign flags` returns the alignment the characteristics `flags` of an object's section ask for, 16 where they ask for none.

     Example: `BinfmtPe.sectionAlign 0wx00700000 = 64` *)
  val sectionAlign : Word32.word -> int

  (* How a linker picks among the COMDAT sections of one name (`IMAGE_COMDAT_SELECT_*`): the first, or `Associative` with the section of that index. *)
  datatype selection = NoDuplicates | Any | SameSize | ExactMatch | Associative of int | Largest

  (* `comdat sym` returns the selection of the COMDAT section whose own symbol (static, value 0, with an auxiliary record) is `sym`. *)
  val comdat : symbol -> selection option

  (* `weakDefault sym` returns the index of the symbol that stands in for the weak external `sym` where nothing else defines it. *)
  val weakDefault : symbol -> int option

  (* ---- Relocatable Objects by Index (compilers) ---- *)

  (* A section's bytes for `encodeObject`: given, or uninitialized data of a size. *)
  datatype contents = Bytes of Word8Vector.vector | NoBits of int

  (* Section specification for `encodeObject`: `align` is a power of two up to 8192, which its characteristics are given. *)
  type object_section = {name : string, characteristics : Word32.word, align : int, contents : contents}

  (* Where a symbol of `encodeObject` is defined: in a section by its index in the list given, or nowhere (`IMAGE_SYM_UNDEFINED`), or a number. *)
  datatype sym_place = Undefined | Absolute | InSection of int

  (* Symbol specification for `encodeObject`. *)
  type object_symbol = {name : string, place : sym_place, value : int, function : bool, external : bool}

  (* What a relocation of `encodeObject` names: a symbol by its index in the list given, or a section's own symbol by the section's index. *)
  datatype reloc_target = ToSymbol of int | ToSection of int

  (* Relocation specification for `encodeObject`: `rawType` is the machine's `IMAGE_REL_*` number.

     The addend is written over the field, of eight bytes for
     `IMAGE_REL_AMD64_ADDR64`, two for `IMAGE_REL_AMD64_SECTION` and four for
     the others; one that the field does not hold, signed or not, is refused
     (`RelocationOverflow`), and one from 2^31 on where the field is a
     distance, `IMAGE_REL_AMD64_REL32` to `REL32_5`. *)
  type object_reloc = {offset : int, rawType : int, target : reloc_target, addend : IntInf.int}

  (* `encodeObject {arch, file, sections, symbols, relocations}` builds a COFF object whose symbols and relocations name each other by index.

     It takes time linear in the object's size. Its symbol table is the
     source `file`'s name (none where it is empty), a symbol for each section
     with its auxiliary record, then `symbols` in the order given; a section of more than
     65,534 relocations has their count as COFF has it
     (`IMAGE_SCN_LNK_NRELOC_OVFL`). *)
  val encodeObject : {
    arch : BinfmtArch.arch,
    file : string,
    sections : object_section list,
    symbols : object_symbol list,
    relocations : (int * object_reloc list) list
  } -> Word8Vector.vector

  (* ---- Encoding PE32+ Records (linkers) ---- *)

  (* A section header as written: `name` has at most eight characters (`/N`, an offset in the string table, for a longer one). *)
  type image_section = {
    name : string,
    virtualSize : int,
    rva : int,
    rawSize : int,
    rawOffset : int,
    characteristics : Word32.word
  }

  (* What `encodeImageHeaders` writes of an image.

     `characteristics` and `dllCharacteristics` are the file header's and
     the optional header's flags; a stack or heap of
     `(reserve, commit)` bytes; `directories` the data directories there
     are, each its number, its address and its size; `symbols` where the file's
     symbol table is and how many records it has, `(0, 0)` for none. *)
  type image = {
    arch : BinfmtArch.arch,
    characteristics : int,
    dllCharacteristics : int,
    imageBase : IntInf.int,
    entryRva : int,
    subsystem : int,
    stack : int * int,
    heap : int * int,
    directories : (int * int * int) list,
    symbols : int * int,
    sections : image_section list
  }

  (* `imageHeadersSize n` returns the bytes of the headers of an image of `n` sections, in whole units of `fileAlignment`. *)
  val imageHeadersSize : int -> int
  (* `fileAlignment` is the unit of an image's file `encodeImageHeaders` writes, 512, *)
  val fileAlignment : int
  (* and `sectionAlignment` that of its memory, 4096. *)
  val sectionAlignment : int

  (* `encodeImageHeaders image` returns the DOS header and stub, the PE signature, the file header, the PE32+ optional header and the section headers of `image`.

     The sections are in the order of their addresses, the first at the
     first unit of memory after the headers. No time and no checksum is
     written, so that the same image has the same bytes. *)
  val encodeImageHeaders : image -> Word8Vector.vector

  (* A symbol's name as a record has it: itself, or its offset in the string table. *)
  datatype symbol_name = Short of string | Long of int

  (* `encodeSymbol {name, value, section, function, storageClass}` returns the 18-byte symbol record.

     A name of more than eight characters is given by its offset in the
     string table. *)
  val encodeSymbol : {name : symbol_name, value : Word32.word, section : int, function : bool, storageClass : int} -> Word8Vector.vector

  (* `encodeBaseRelocations rvas` returns the `.reloc` section of the 64-bit words at `rvas`, which rise. *)
  val encodeBaseRelocations : int list -> Word8Vector.vector

  (* One step of a prologue that an unwinder takes back (`UNWIND_CODE`), registers by their numbers.

     `Push r` a register pushed; `Allocate n` room of `n` bytes made on the
     stack; `SaveXmm (r, k)` the 128 bits of an xmm register kept `k` bytes
     above the stack's pointer as it is after the prologue. *)
  datatype unwind_op = Push of int | Allocate of int | SaveXmm of int * int

  (* `encodeUnwindInfo ops` returns the `UNWIND_INFO` of code that runs, from its first byte, after the prologue `ops`, given in the order it was run.

     So has code that is entered with its frame made: the size of its
     own prologue is 0.

     Example: `BinfmtPe.encodeUnwindInfo [BinfmtPe.Push 3, BinfmtPe.Allocate 32] = Word8Vector.fromList [0w1, 0w0, 0w2, 0w0, 0w0, 0wx32, 0w0, 0wx30]` *)
  val encodeUnwindInfo : unwind_op list -> Word8Vector.vector
end
