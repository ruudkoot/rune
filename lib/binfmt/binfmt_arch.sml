(* Cross-platform target architectures, triples, format detection, and
   relocation patcher for lib/binfmt (docs/plans/lib/binfmt.md, M2).

   Implements: BINFMT_ARCH *)
structure BinfmtArch :> BINFMT_ARCH =
struct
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

  datatype bit_width = Bits32 | Bits64

  datatype os_abi =
      Linux | FreeBSD | NetBSD | OpenBSD | Windows | MacOS | BareMetal | Wasi | UnknownOs of string

  datatype format_kind = Elf | PeCoff | MachO | MachOFat | ArArchive | Wasm

  type target = {
    format : format_kind,
    arch : arch,
    width : bit_width,
    endian : Binary.order,
    os : os_abi
  }

  datatype reloc_kind =
      RelNone | Abs64 | Abs32 | Abs32S | PcRel32 | Plt32 | GotPcRel
    | ImageRel32 | SecRel32 | AArch64Call26 | AArch64AdrpPage21 | AArch64AddLo12
    | RiscVCall | Ppc64Rel24 | RawReloc of int

  val linuxX86_64 : target    = {format = Elf,    arch = X86_64,    width = Bits64, endian = Binary.LittleEndian, os = Linux}
  val linuxI386 : target      = {format = Elf,    arch = X86,       width = Bits32, endian = Binary.LittleEndian, os = Linux}
  val linuxAArch64 : target   = {format = Elf,    arch = AArch64,   width = Bits64, endian = Binary.LittleEndian, os = Linux}
  val linuxRiscV64 : target   = {format = Elf,    arch = RiscV64,   width = Bits64, endian = Binary.LittleEndian, os = Linux}
  val linuxPpc64BE : target   = {format = Elf,    arch = PowerPC64, width = Bits64, endian = Binary.BigEndian,    os = Linux}
  val windowsX86_64 : target  = {format = PeCoff, arch = X86_64,    width = Bits64, endian = Binary.LittleEndian, os = Windows}
  val windowsI386 : target    = {format = PeCoff, arch = X86,       width = Bits32, endian = Binary.LittleEndian, os = Windows}
  val windowsAArch64 : target = {format = PeCoff, arch = AArch64,   width = Bits64, endian = Binary.LittleEndian, os = Windows}
  val macosX86_64 : target    = {format = MachO,  arch = X86_64,    width = Bits64, endian = Binary.LittleEndian, os = MacOS}
  val macosArm64 : target     = {format = MachO,  arch = AArch64,   width = Bits64, endian = Binary.LittleEndian, os = MacOS}
  val wasm32 : target         = {format = Wasm,   arch = Wasm32,    width = Bits32, endian = Binary.LittleEndian, os = Wasi}

  fun archName X86_64 = "x86_64"
    | archName X86 = "i386"
    | archName AArch64 = "aarch64"
    | archName Arm = "arm"
    | archName RiscV64 = "riscv64"
    | archName RiscV32 = "riscv32"
    | archName PowerPC64 = "powerpc64"
    | archName PowerPC32 = "powerpc"
    | archName Wasm32 = "wasm32"
    | archName Wasm64 = "wasm64"
    | archName (UnknownArch n) = "unknown(" ^ Int.toString n ^ ")"

  fun formatName Elf = "ELF"
    | formatName PeCoff = "PE/COFF"
    | formatName MachO = "Mach-O"
    | formatName MachOFat = "Mach-O Fat"
    | formatName ArArchive = "ar"
    | formatName Wasm = "WebAssembly"

  fun toTriple ({arch, os, endian, ...} : target) : string =
    let
      val aStr =
        case (arch, endian) of
          (PowerPC64, Binary.LittleEndian) => "powerpc64le"
        | _ => archName arch
      val osStr =
        case os of
          Linux => "unknown-linux-gnu"
        | FreeBSD => "unknown-freebsd"
        | NetBSD => "unknown-netbsd"
        | OpenBSD => "unknown-openbsd"
        | Windows => "pc-windows-msvc"
        | MacOS => "apple-darwin"
        | BareMetal => "unknown-none-elf"
        | Wasi => "unknown-wasi"
        | UnknownOs s => "unknown-" ^ s
    in aStr ^ "-" ^ osStr end

  fun parseTriple (s0 : string) : target option =
    let
      val s = Ascii.toLower (Ascii.trim s0)
      val parts = String.fields (fn c => c = #"-") s
      fun has sub = String.isSubstring sub s
      val (archOpt, width, defEndian) =
        case parts of
          a :: _ =>
            if a = "x86_64" orelse a = "amd64" then (SOME X86_64, Bits64, Binary.LittleEndian)
            else if a = "i386" orelse a = "i686" orelse a = "x86" then (SOME X86, Bits32, Binary.LittleEndian)
            else if a = "aarch64" orelse a = "arm64" then (SOME AArch64, Bits64, Binary.LittleEndian)
            else if String.isPrefix "arm" a then (SOME Arm, Bits32, Binary.LittleEndian)
            else if a = "riscv64" then (SOME RiscV64, Bits64, Binary.LittleEndian)
            else if a = "riscv32" then (SOME RiscV32, Bits32, Binary.LittleEndian)
            else if a = "powerpc64le" orelse a = "ppc64le" then (SOME PowerPC64, Bits64, Binary.LittleEndian)
            else if a = "powerpc64" orelse a = "ppc64" then (SOME PowerPC64, Bits64, Binary.BigEndian)
            else if a = "powerpc" orelse a = "ppc" then (SOME PowerPC32, Bits32, Binary.BigEndian)
            else if a = "wasm32" then (SOME Wasm32, Bits32, Binary.LittleEndian)
            else if a = "wasm64" then (SOME Wasm64, Bits64, Binary.LittleEndian)
            else (NONE, Bits64, Binary.LittleEndian)
        | [] => (NONE, Bits64, Binary.LittleEndian)
    in
      case archOpt of
        NONE => NONE
      | SOME a =>
          let
            val (fmt, os) =
              if a = Wasm32 orelse a = Wasm64 then (Wasm, Wasi)
              else if has "darwin" orelse has "macos" orelse has "apple" then (MachO, MacOS)
              else if has "windows" orelse has "mingw" orelse has "win32" orelse has "msvc" then (PeCoff, Windows)
              else if has "freebsd" then (Elf, FreeBSD)
              else if has "netbsd" then (Elf, NetBSD)
              else if has "openbsd" then (Elf, OpenBSD)
              else if has "none" then (Elf, BareMetal)
              else (Elf, Linux)
          in SOME {format = fmt, arch = a, width = width, endian = defEndian, os = os} end
    end

  fun detectFormat (v : Word8Vector.vector) : format_kind option =
    let
      val n = Word8Vector.length v
      fun b i = Word8.toInt (Word8Vector.sub (v, i))
    in
      if n >= 8 andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 8))) = "!<arch>\n" then
        SOME ArArchive
      else if n >= 4 andalso b 0 = 0x7F andalso b 1 = 0x45 andalso b 2 = 0x4C andalso b 3 = 0x46 then
        SOME Elf
      else if n >= 4 andalso b 0 = 0x00 andalso b 1 = 0x61 andalso b 2 = 0x73 andalso b 3 = 0x6D then
        SOME Wasm
      else if n >= 4 then
        let val wBE = Binary.getU32BE (v, 0)
        in
          if wBE = 0wxCAFEBABE orelse wBE = 0wxCAFEBABF then SOME MachOFat
          else if wBE = 0wxFEEDFACE orelse wBE = 0wxCEFAEDFE
                  orelse wBE = 0wxFEEDFACF orelse wBE = 0wxCFFAEDFE then SOME MachO
          else if b 0 = 0x4D andalso b 1 = 0x5A then SOME PeCoff (* DOS MZ PE *)
          else
            (* Raw COFF .obj machine check: AMD64 0x8664, I386 0x014C, ARM64 0xAA64 *)
            let val mLE = Binary.getU16LE (v, 0)
            in
              if n >= 20 andalso (mLE = 0x8664 orelse mLE = 0x014C orelse mLE = 0xAA64 orelse mLE = 0x01C4) then
                SOME PeCoff
              else NONE
            end
        end
      else NONE
    end

  (* ---- In-Buffer Relocation Patcher ---- *)

  val zeroInf = IntInf.fromInt 0
  val minI32 = Option.valOf (IntInf.fromString "~2147483648")
  val maxI32 = Option.valOf (IntInf.fromString "2147483647")
  val maxU32 = Option.valOf (IntInf.fromString "4294967295")
  val pow20  = IntInf.pow (IntInf.fromInt 2, 20)
  val pow21  = IntInf.pow (IntInf.fromInt 2, 21)
  val pow25  = IntInf.pow (IntInf.fromInt 2, 25)
  val pow26  = IntInf.pow (IntInf.fromInt 2, 26)
  val pow32  = IntInf.pow (IntInf.fromInt 2, 32)
  val pow64  = IntInf.pow (IntInf.fromInt 2, 64)

  fun checkBounds (buf : Word8Array.array, offset : int, width : int) : unit =
    let val len = Word8Array.length buf
    in
      if offset < 0 orelse width < 0 orelse offset > len orelse width > len - offset then
        BinfmtError.failAt (BinfmtError.InvalidRelocation, "RELOC-OOB", SOME offset,
                            "relocation patch offset out of buffer bounds")
      else ()
    end

  fun checkSigned32 (v : IntInf.int) : Word32.word =
    if IntInf.< (v, minI32) orelse IntInf.> (v, maxI32) then
      BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-I32", "signed 32-bit relocation overflow")
    else Word32.fromLargeInt (IntInf.mod (v, pow32))

  fun checkUnsigned32 (v : IntInf.int) : Word32.word =
    if IntInf.< (v, zeroInf) orelse IntInf.> (v, maxU32) then
      BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-U32", "unsigned 32-bit relocation overflow")
    else Word32.fromLargeInt v

  fun applyRelocation {buf, offset, kind, placeAddr, symAddr, addend, order} : unit =
    let
      val target = IntInf.+ (symAddr, addend)
      val rel = IntInf.- (target, placeAddr)
    in
      case kind of
        RelNone => ()
      | Abs64 =>
          (checkBounds (buf, offset, 8);
           Binary.setU64 order (buf, offset, IntInf.mod (target, pow64)))
      | Abs32 =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkUnsigned32 target))
      | Abs32S =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkSigned32 target))
      | PcRel32 =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkSigned32 rel))
      | Plt32 =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkSigned32 rel))
      | GotPcRel =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkSigned32 rel))
      | ImageRel32 =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkUnsigned32 target))
      | SecRel32 =>
          (checkBounds (buf, offset, 4);
           Binary.setU32 order (buf, offset, checkUnsigned32 target))
      | AArch64Call26 =>
          let
            val () = checkBounds (buf, offset, 4)
            val () =
              if IntInf.mod (rel, IntInf.fromInt 4) <> zeroInf then
                BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-A64-ALIGN", "AArch64 CALL26 target is not 4-byte aligned")
              else ()
            val imm26 = IntInf.div (rel, IntInf.fromInt 4)
            val () =
              if IntInf.< (imm26, IntInf.~ pow25) orelse IntInf.>= (imm26, pow25) then
                BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-A64-CALL26", "AArch64 CALL26 overflow")
              else ()
            val orig = Binary.getU32Arr order (buf, offset)
            val mask26 = 0wx03FFFFFF : Word32.word
            val encoded = Word32.orb (Word32.andb (orig, 0wxFC000000), Word32.andb (Word32.fromLargeInt (IntInf.mod (imm26, pow26)), mask26))
          in Binary.setU32 order (buf, offset, encoded) end
      | AArch64AdrpPage21 =>
          let
            val () = checkBounds (buf, offset, 4)
            val p4096 = IntInf.fromInt 4096
            val pageDiff = IntInf.- (IntInf.div (target, p4096), IntInf.div (placeAddr, p4096))
            val () =
              if IntInf.< (pageDiff, IntInf.~ pow20) orelse IntInf.>= (pageDiff, pow20) then
                BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-A64-ADRP", "AArch64 ADRP page offset overflow")
              else ()
            val u21 = Word32.fromLargeInt (IntInf.mod (pageDiff, pow21))
            val immlo = Word32.andb (u21, 0w3)
            val immhi = Word32.andb (Word32.>> (u21, 0w2), 0wx7FFFF)
            val orig = Binary.getU32Arr order (buf, offset)
            val cleared = Word32.andb (orig, 0wx9F00001F)
            val encoded = Word32.orb (cleared, Word32.orb (Word32.<< (immlo, 0w29), Word32.<< (immhi, 0w5)))
          in Binary.setU32 order (buf, offset, encoded) end
      | AArch64AddLo12 =>
          let
            val () = checkBounds (buf, offset, 4)
            val lo12 = Word32.fromLargeInt (IntInf.mod (target, IntInf.fromInt 4096))
            val orig = Binary.getU32Arr order (buf, offset)
            val encoded = Word32.orb (Word32.andb (orig, 0wxFFC003FF), Word32.<< (lo12, 0w10))
          in Binary.setU32 order (buf, offset, encoded) end
      | Ppc64Rel24 =>
          let
            val () = checkBounds (buf, offset, 4)
            val () =
              if IntInf.mod (rel, IntInf.fromInt 4) <> zeroInf then
                BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-PPC64-ALIGN", "PowerPC64 REL24 target is not 4-byte aligned")
              else ()
            val () =
              if IntInf.< (rel, IntInf.~ pow25) orelse IntInf.>= (rel, pow25) then
                BinfmtError.fail (BinfmtError.RelocationOverflow, "RELOC-PPC64-REL24", "PowerPC64 REL24 overflow")
              else ()
            val orig = Binary.getU32Arr order (buf, offset)
            val li = Word32.andb (Word32.fromLargeInt (IntInf.mod (rel, pow26)), 0wx03FFFFFC)
            val encoded = Word32.orb (Word32.andb (orig, 0wxFC000003), li)
          in Binary.setU32 order (buf, offset, encoded) end
      | _ => BinfmtError.fail (BinfmtError.InvalidRelocation, "RELOC-UNSUP", "unsupported relocation kind for direct patch")
    end
end
