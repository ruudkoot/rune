# signature BINFMT_ARCH

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_ARCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_arch\_sig.sml](../../../../lib/binfmt/binfmt_arch_sig.sml) |

## Synopsis

```sml
signature BINFMT_ARCH
structure BinfmtArch :> BINFMT_ARCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtArch`](../str/BinfmtArch.md) | Cross-platform target architectures, triples, format detection, and relocation patcher for lib/binfmt (docs/plans/lib/binfmt.md, M2). | [lib/binfmt/binfmt\_arch.sml](../../../../lib/binfmt/binfmt_arch.sml) |

Cross-platform target architectures, triples, binary format kinds, unified
relocation kinds, and in-buffer relocation patcher for `lib/binfmt`.

## Contents

[Canonical Target Presets](#canonical-target-presets) &middot;
[Formatting, Triple Parsing &amp; Format Detection](#formatting-triple-parsing--format-detection) &middot;
[Cross-Platform Relocation Patcher](#cross-platform-relocation-patcher)

## Interface

<pre>
signature BINFMT_ARCH =
sig
  datatype <a href="#type-arch">arch</a> =
      <a href="#con-x86_64">X86_64</a>
    | <a href="#con-x86">X86</a>
    | <a href="#con-aarch64">AArch64</a>
    | <a href="#con-arm">Arm</a>
    | <a href="#con-riscv64">RiscV64</a>
    | <a href="#con-riscv32">RiscV32</a>
    | <a href="#con-powerpc64">PowerPC64</a>
    | <a href="#con-powerpc32">PowerPC32</a>
    | <a href="#con-wasm32">Wasm32</a>
    | <a href="#con-wasm64">Wasm64</a>
    | <a href="#con-unknownarch">UnknownArch</a> of int
  datatype <a href="#type-bit_width">bit_width</a> = <a href="#con-bits32">Bits32</a> | <a href="#con-bits64">Bits64</a>
  datatype <a href="#type-os_abi">os_abi</a> =
      <a href="#con-linux">Linux</a>
    | <a href="#con-freebsd">FreeBSD</a>
    | <a href="#con-netbsd">NetBSD</a>
    | <a href="#con-openbsd">OpenBSD</a>
    | <a href="#con-windows">Windows</a>
    | <a href="#con-macos">MacOS</a>
    | <a href="#con-baremetal">BareMetal</a>
    | <a href="#con-wasi">Wasi</a>
    | <a href="#con-unknownos">UnknownOs</a> of string
  datatype <a href="#type-format_kind">format_kind</a> =
      <a href="#con-elf">Elf</a>
    | <a href="#con-pecoff">PeCoff</a>
    | <a href="#con-macho">MachO</a>
    | <a href="#con-machofat">MachOFat</a>
    | <a href="#con-ararchive">ArArchive</a>
    | <a href="#con-wasm">Wasm</a>
  type <a href="#type-target">target</a> = {
    <a href="#fld-target.format">format</a> : format_kind,
    <a href="#fld-target.arch">arch</a> : arch,
    <a href="#fld-target.width">width</a> : bit_width,
    <a href="#fld-target.endian">endian</a> : Binary.order,
    <a href="#fld-target.os">os</a> : os_abi
  }
  datatype <a href="#type-reloc_kind">reloc_kind</a> =
      <a href="#con-relnone">RelNone</a>
    | <a href="#con-abs64">Abs64</a>
    | <a href="#con-abs32">Abs32</a>
    | <a href="#con-abs32s">Abs32S</a>
    | <a href="#con-pcrel32">PcRel32</a>
    | <a href="#con-plt32">Plt32</a>
    | <a href="#con-gotpcrel">GotPcRel</a>
    | <a href="#con-imagerel32">ImageRel32</a>
    | <a href="#con-secrel32">SecRel32</a>
    | <a href="#con-aarch64call26">AArch64Call26</a>
    | <a href="#con-aarch64adrppage21">AArch64AdrpPage21</a>
    | <a href="#con-aarch64addlo12">AArch64AddLo12</a>
    | <a href="#con-riscvcall">RiscVCall</a>
    | <a href="#con-ppc64rel24">Ppc64Rel24</a>
    | <a href="#con-rawreloc">RawReloc</a> of int
  val <a href="#val-linuxx86_64">linuxX86_64</a> : target
  val <a href="#val-linuxi386">linuxI386</a> : target
  val <a href="#val-linuxaarch64">linuxAArch64</a> : target
  val <a href="#val-linuxriscv64">linuxRiscV64</a> : target
  val <a href="#val-linuxppc64be">linuxPpc64BE</a> : target
  val <a href="#val-windowsx86_64">windowsX86_64</a> : target
  val <a href="#val-windowsi386">windowsI386</a> : target
  val <a href="#val-windowsaarch64">windowsAArch64</a> : target
  val <a href="#val-macosx86_64">macosX86_64</a> : target
  val <a href="#val-macosarm64">macosArm64</a> : target
  val <a href="#val-wasm32">wasm32</a> : target
  val <a href="#val-archname">archName</a> : arch -&gt; string
  val <a href="#val-formatname">formatName</a> : format_kind -&gt; string
  val <a href="#val-totriple">toTriple</a> : target -&gt; string
  val <a href="#val-parsetriple">parseTriple</a> : string -&gt; target option
  val <a href="#val-detectformat">detectFormat</a> : Word8Vector.vector -&gt; format_kind option
  val <a href="#val-applyrelocation">applyRelocation</a> : {
    <a href="#fld-applyrelocation.buf">buf</a> : Word8Array.array,
    <a href="#fld-applyrelocation.offset">offset</a> : int,
    <a href="#fld-applyrelocation.kind">kind</a> : reloc_kind,
    <a href="#fld-applyrelocation.placeaddr">placeAddr</a> : IntInf.int,
    <a href="#fld-applyrelocation.symaddr">symAddr</a> : IntInf.int,
    <a href="#fld-applyrelocation.addend">addend</a> : IntInf.int,
    <a href="#fld-applyrelocation.order">order</a> : Binary.order
  } -&gt; unit
end
</pre>

### <a name="type-arch"></a>`arch`

```sml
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
```

CPU instruction set architecture.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-x86_64"></a>`X86_64` |  |  |
| <a name="con-x86"></a>`X86` |  |  |
| <a name="con-aarch64"></a>`AArch64` |  |  |
| <a name="con-arm"></a>`Arm` |  |  |
| <a name="con-riscv64"></a>`RiscV64` |  |  |
| <a name="con-riscv32"></a>`RiscV32` |  |  |
| <a name="con-powerpc64"></a>`PowerPC64` |  |  |
| <a name="con-powerpc32"></a>`PowerPC32` |  |  |
| <a name="con-wasm32"></a>`Wasm32` |  |  |
| <a name="con-wasm64"></a>`Wasm64` |  |  |
| <a name="con-unknownarch"></a>`UnknownArch` | `int` |  |

### <a name="type-bit_width"></a>`bit_width`

```sml
datatype bit_width = Bits32 | Bits64
```

Address pointer bit width.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bits32"></a>`Bits32` |  |  |
| <a name="con-bits64"></a>`Bits64` |  |  |

### <a name="type-os_abi"></a>`os_abi`

```sml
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
```

Target operating system / ABI family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linux"></a>`Linux` |  |  |
| <a name="con-freebsd"></a>`FreeBSD` |  |  |
| <a name="con-netbsd"></a>`NetBSD` |  |  |
| <a name="con-openbsd"></a>`OpenBSD` |  |  |
| <a name="con-windows"></a>`Windows` |  |  |
| <a name="con-macos"></a>`MacOS` |  |  |
| <a name="con-baremetal"></a>`BareMetal` |  |  |
| <a name="con-wasi"></a>`Wasi` |  |  |
| <a name="con-unknownos"></a>`UnknownOs` | `string` |  |

### <a name="type-format_kind"></a>`format_kind`

```sml
datatype format_kind =
    Elf
  | PeCoff
  | MachO
  | MachOFat
  | ArArchive
  | Wasm
```

High-level binary container format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-elf"></a>`Elf` |  |  |
| <a name="con-pecoff"></a>`PeCoff` |  |  |
| <a name="con-macho"></a>`MachO` |  |  |
| <a name="con-machofat"></a>`MachOFat` |  |  |
| <a name="con-ararchive"></a>`ArArchive` |  |  |
| <a name="con-wasm"></a>`Wasm` |  |  |

### <a name="type-target"></a>`target`

```sml
type target = {
  format : format_kind,
  arch : arch,
  width : bit_width,
  endian : Binary.order,
  os : os_abi
}
```

Complete target description combining format, architecture, width, byte order, and OS ABI.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-target.format"></a>`format` | `format_kind` |  |
| <a name="fld-target.arch"></a>`arch` | `arch` |  |
| <a name="fld-target.width"></a>`width` | `bit_width` |  |
| <a name="fld-target.endian"></a>`endian` | `Binary.order` |  |
| <a name="fld-target.os"></a>`os` | `os_abi` |  |

### <a name="type-reloc_kind"></a>`reloc_kind`

```sml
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
```

Platform-neutral relocation kind mapped to/from ELF, COFF, and Mach-O relocation codes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-relnone"></a>`RelNone` |  |  |
| <a name="con-abs64"></a>`Abs64` |  |  |
| <a name="con-abs32"></a>`Abs32` |  |  |
| <a name="con-abs32s"></a>`Abs32S` |  |  |
| <a name="con-pcrel32"></a>`PcRel32` |  |  |
| <a name="con-plt32"></a>`Plt32` |  |  |
| <a name="con-gotpcrel"></a>`GotPcRel` |  |  |
| <a name="con-imagerel32"></a>`ImageRel32` |  |  |
| <a name="con-secrel32"></a>`SecRel32` |  |  |
| <a name="con-aarch64call26"></a>`AArch64Call26` |  |  |
| <a name="con-aarch64adrppage21"></a>`AArch64AdrpPage21` |  |  |
| <a name="con-aarch64addlo12"></a>`AArch64AddLo12` |  |  |
| <a name="con-riscvcall"></a>`RiscVCall` |  |  |
| <a name="con-ppc64rel24"></a>`Ppc64Rel24` |  |  |
| <a name="con-rawreloc"></a>`RawReloc` | `int` |  |

## Canonical Target Presets

### <a name="val-linuxx86_64"></a>`linuxX86_64`

```sml
val linuxX86_64 : target
```

Linux x86-64 (ELF64 LE) target preset.

### <a name="val-linuxi386"></a>`linuxI386`

```sml
val linuxI386 : target
```

Linux i386 (ELF32 LE) target preset.

### <a name="val-linuxaarch64"></a>`linuxAArch64`

```sml
val linuxAArch64 : target
```

Linux AArch64 (ELF64 LE) target preset.

### <a name="val-linuxriscv64"></a>`linuxRiscV64`

```sml
val linuxRiscV64 : target
```

Linux RISC-V 64 (ELF64 LE) target preset.

### <a name="val-linuxppc64be"></a>`linuxPpc64BE`

```sml
val linuxPpc64BE : target
```

Linux PowerPC64 big-endian (ELF64 BE) target preset.

### <a name="val-windowsx86_64"></a>`windowsX86_64`

```sml
val windowsX86_64 : target
```

Windows x86-64 (PE32+/COFF LE) target preset.

### <a name="val-windowsi386"></a>`windowsI386`

```sml
val windowsI386 : target
```

Windows i386 (PE32/COFF LE) target preset.

### <a name="val-windowsaarch64"></a>`windowsAArch64`

```sml
val windowsAArch64 : target
```

Windows AArch64 (PE32+/COFF LE) target preset.

### <a name="val-macosx86_64"></a>`macosX86_64`

```sml
val macosX86_64 : target
```

macOS x86-64 (Mach-O 64 LE) target preset.

### <a name="val-macosarm64"></a>`macosArm64`

```sml
val macosArm64 : target
```

macOS Apple Silicon ARM64 (Mach-O 64 LE) target preset.

### <a name="val-wasm32"></a>`wasm32`

```sml
val wasm32 : target
```

WebAssembly 32-bit target preset.

## Formatting, Triple Parsing &amp; Format Detection

### <a name="val-archname"></a>`archName`

```sml
val archName : arch -> string
```

`archName a` returns the canonical lowercase architecture name (e.g. `"x86_64"`, `"aarch64"`).

**Example** `BinfmtArch.archName BinfmtArch.X86_64 = "x86_64"`

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : format_kind -> string
```

`formatName f` returns the canonical name of binary format `f`.

### <a name="val-totriple"></a>`toTriple`

```sml
val toTriple : target -> string
```

`toTriple t` formats `t` as a standard target triple (e.g. `"x86_64-unknown-linux-gnu"`).

### <a name="val-parsetriple"></a>`parseTriple`

```sml
val parseTriple : string -> target option
```

`parseTriple s` parses a target triple string (such as `"aarch64-apple-darwin"` or `"x86_64-pc-windows-msvc"`).

**Example** `Option.map #arch (BinfmtArch.parseTriple "aarch64-apple-darwin") = SOME BinfmtArch.AArch64`

### <a name="val-detectformat"></a>`detectFormat`

```sml
val detectFormat : Word8Vector.vector -> format_kind option
```

`detectFormat bytes` identifies the container format from leading magic bytes, returning `NONE` if unrecognized.

## Cross-Platform Relocation Patcher

### <a name="val-applyrelocation"></a>`applyRelocation`

```sml
val applyRelocation : {
  buf : Word8Array.array,
  offset : int,
  kind : reloc_kind,
  placeAddr : IntInf.int,
  symAddr : IntInf.int,
  addend : IntInf.int,
  order : Binary.order
} -> unit
```

`applyRelocation {buf, offset, kind, placeAddr, symAddr, addend, order}` patches a relocation directly in `buf`.

**Raises** [`BinfmtError.Error`](../sig/BINFMT_ERROR.md#exn-error) (`RelocationOverflow` or `InvalidRelocation`) if the value overflows or is unsupported.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applyrelocation.buf"></a>`buf` | `Word8Array.array` |  |
| <a name="fld-applyrelocation.offset"></a>`offset` | `int` |  |
| <a name="fld-applyrelocation.kind"></a>`kind` | `reloc_kind` |  |
| <a name="fld-applyrelocation.placeaddr"></a>`placeAddr` | `IntInf.int` |  |
| <a name="fld-applyrelocation.symaddr"></a>`symAddr` | `IntInf.int` |  |
| <a name="fld-applyrelocation.addend"></a>`addend` | `IntInf.int` |  |
| <a name="fld-applyrelocation.order"></a>`order` | `Binary.order` |  |

## See also

[`BINFMT_OBJ`](../sig/BINFMT_OBJ.md), [`BINFMT_ELF`](../sig/BINFMT_ELF.md), [`BINFMT_PE`](../sig/BINFMT_PE.md), [`BINFMT_MACHO`](../sig/BINFMT_MACHO.md)

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_arch\_sig.sml; do not edit.</sub>
