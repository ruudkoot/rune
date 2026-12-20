(* Cross-platform target architectures, triples, binary format kinds, unified
   relocation kinds, and in-buffer relocation patcher for `lib/binfmt`.

   Area: Compiler and languages

   See also: `BINFMT_OBJ`, `BINFMT_ELF`, `BINFMT_PE`, `BINFMT_MACHO` *)
signature BINFMT_ARCH =
sig
  (* CPU instruction set architecture. *)
  datatype arch =
      X86_64
    | X86
    | AArch64
    | Arm
    | RiscV64
    | RiscV32
    | PowerPC64
    | PowerPC32
    | Wasm32
    | Wasm64
    | UnknownArch of int

  (* Address pointer bit width. *)
  datatype bit_width = Bits32 | Bits64

  (* Target operating system / ABI family. *)
  datatype os_abi =
      Linux
    | FreeBSD
    | NetBSD
    | OpenBSD
    | Windows
    | MacOS
    | BareMetal
    | Wasi
    | UnknownOs of string

  (* High-level binary container format. *)
  datatype format_kind =
      Elf
    | PeCoff
    | MachO
    | MachOFat
    | ArArchive
    | Wasm

  (* Complete target description combining format, architecture, width, byte order, and OS ABI. *)
  type target = {
    format : format_kind,
    arch : arch,
    width : bit_width,
    endian : Binary.order,
    os : os_abi
  }

  (* Platform-neutral relocation kind mapped to/from ELF, COFF, and Mach-O relocation codes. *)
  datatype reloc_kind =
      RelNone
    | Abs64
    | Abs32
    | Abs32S
    | PcRel32
    | Plt32
    | GotPcRel
    | ImageRel32
    | SecRel32
    | AArch64Call26
    | AArch64AdrpPage21
    | AArch64AddLo12
    | RiscVCall
    | Ppc64Rel24
    | RawReloc of int

  (* ---- Canonical Target Presets ---- *)

  (* Linux x86-64 (ELF64 LE) target preset. *)
  val linuxX86_64 : target
  (* Linux i386 (ELF32 LE) target preset. *)
  val linuxI386 : target
  (* Linux AArch64 (ELF64 LE) target preset. *)
  val linuxAArch64 : target
  (* Linux RISC-V 64 (ELF64 LE) target preset. *)
  val linuxRiscV64 : target
  (* Linux PowerPC64 big-endian (ELF64 BE) target preset. *)
  val linuxPpc64BE : target
  (* Windows x86-64 (PE32+/COFF LE) target preset. *)
  val windowsX86_64 : target
  (* Windows i386 (PE32/COFF LE) target preset. *)
  val windowsI386 : target
  (* Windows AArch64 (PE32+/COFF LE) target preset. *)
  val windowsAArch64 : target
  (* macOS x86-64 (Mach-O 64 LE) target preset. *)
  val macosX86_64 : target
  (* macOS Apple Silicon ARM64 (Mach-O 64 LE) target preset. *)
  val macosArm64 : target
  (* WebAssembly 32-bit target preset. *)
  val wasm32 : target

  (* ---- Formatting, Triple Parsing & Format Detection ---- *)

  (* `archName a` returns the canonical lowercase architecture name (e.g. `"x86_64"`, `"aarch64"`).

     Example: `BinfmtArch.archName BinfmtArch.X86_64 = "x86_64"` *)
  val archName : arch -> string

  (* `formatName f` returns the canonical name of binary format `f`. *)
  val formatName : format_kind -> string

  (* `toTriple t` formats `t` as a standard target triple (e.g. `"x86_64-unknown-linux-gnu"`). *)
  val toTriple : target -> string

  (* `parseTriple s` parses a target triple string (such as `"aarch64-apple-darwin"` or `"x86_64-pc-windows-msvc"`).

     Example: `Option.map #arch (BinfmtArch.parseTriple "aarch64-apple-darwin") = SOME BinfmtArch.AArch64` *)
  val parseTriple : string -> target option

  (* `detectFormat bytes` identifies the container format from leading magic bytes, returning `NONE` if unrecognized. *)
  val detectFormat : Word8Vector.vector -> format_kind option

  (* ---- Cross-Platform Relocation Patcher ---- *)

  (* `applyRelocation {buf, offset, kind, placeAddr, symAddr, addend, order}` patches a relocation directly in `buf`.

     Raises: `BinfmtError.Error` (`RelocationOverflow` or `InvalidRelocation`) if the value overflows or is unsupported. *)
  val applyRelocation : {
    buf : Word8Array.array,
    offset : int,
    kind : reloc_kind,
    placeAddr : IntInf.int,
    symAddr : IntInf.int,
    addend : IntInf.int,
    order : Binary.order
  } -> unit
end
