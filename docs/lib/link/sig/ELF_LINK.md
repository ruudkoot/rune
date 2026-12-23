# signature ELF_LINK

[Link](../README.md) &rsaquo; Compiler and languages &rsaquo; **ELF_LINK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/link/elf\_link\_sig.sml](../../../../lib/link/elf_link_sig.sml) |

## Synopsis

```sml
signature ELF_LINK
structure ElfLink :> ELF_LINK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ElfLink`](../str/ElfLink.md) | The linker (elf\_link\_sig.sml), from E14's prototype, on BinfmtElf and BinfmtAr, for the machine its inputs are for (machine, below): inputs read, symbols resolved (objects first, archives until nothing more is pulled, then the imports), relocations scanned for what they need (GOT slots, PLT stubs, dynamic relocations, TLS), the sections laid out in segments (R: headers, notes and dynamic tables; RX: .plt .text; R: .rodata .eh\_frame\_hdr .eh\_frame; RW, read-only once relocated: .tdata arrays .data.rel.ro .dynamic .got; RW: .data .bss .tbss), the relocations applied and the file made, its records by BinfmtElf's encoders. Offsets in the file are ints (it is one array); addresses, values and addends are IntInf.int. | [lib/link/elf\_link.sml](../../../../lib/link/elf_link.sml) |

A linker of ELF objects for x86-64 or AArch64, all for one, into a
dynamically linked executable, the
native back end's (docs/plans/performance/ir-and-optimization.md, M12,
M16, M21, D32 C, from E14's prototype), on [`BinfmtElf`](../../binfmt/str/BinfmtElf.md) and [`BinfmtAr`](../../binfmt/str/BinfmtAr.md). It reads
relocatable objects and `ar` archives (a member is pulled for each strong
symbol still undefined, until none is, from the first archive that has it) and a table of what they import:
no shared object, linker script or start file. The objects are
position-independent and reach what is imported through the global offset
table (`gcc -fPIC -fno-plt`), which the linker takes away again where the
thing turns out to be the objects' own (the x86-64 psABI's relaxation of
`GOTPCRELX`).

What it makes is a position-independent executable, bound when it is
loaded and read-only after that but for `.data` and `.bss` (full RELRO),
with symbol versions, local-exec TLS, the search table of its frame
descriptions (`.eh_frame_hdr`), the control-flow properties that all of
its objects keep to (`.note.gnu.property`) and a build-id, a hash of the
inputs and of the file's headers; and after its segments the inputs'
symbols (`.symtab`) and, where asked, their debug sections. It does not
make a static executable or merge `SHF_MERGE` sections.

It is pure: the caller reads the inputs and writes the result, and the
same inputs give the same bytes. It builds with MLton and Poly/ML and
assumes no more than a 31-bit int (R40, R41): addresses, values and
addends are [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

## Interface

<pre>
signature ELF_LINK =
sig
  exception <a href="#exn-error">Error</a> of string
  type <a href="#type-input">input</a> = {<a href="#fld-input.name">name</a> : string, <a href="#fld-input.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-input.digest">digest</a> : string option, <a href="#fld-input.made">made</a> : bool}
  type <a href="#type-import">import</a> = {<a href="#fld-import.name">name</a> : string, <a href="#fld-import.function">function</a> : bool, <a href="#fld-import.version">version</a> : (string * string) option}
  type <a href="#type-table">table</a> = {<a href="#fld-table.interp">interp</a> : string, <a href="#fld-table.needed">needed</a> : string list, <a href="#fld-table.imports">imports</a> : import list, <a href="#fld-table.digest">digest</a> : string option}
  val <a href="#val-table">table</a> : string -&gt; table
  type <a href="#type-stats">stats</a> = {<a href="#fld-stats.objects">objects</a> : int, <a href="#fld-stats.members">members</a> : int, <a href="#fld-stats.relocations">relocations</a> : int, <a href="#fld-stats.relaxed">relaxed</a> : int, <a href="#fld-stats.imports">imports</a> : int, <a href="#fld-stats.pltentries">pltEntries</a> : int,
                <a href="#fld-stats.gotslots">gotSlots</a> : int, <a href="#fld-stats.dynamicrelocations">dynamicRelocations</a> : int, <a href="#fld-stats.relativerelocations">relativeRelocations</a> : int, <a href="#fld-stats.frames">frames</a> : int, <a href="#fld-stats.outputbytes">outputBytes</a> : int,
                <a href="#fld-stats.textbytes">textBytes</a> : int, <a href="#fld-stats.symbols">symbols</a> : int, <a href="#fld-stats.debugbytes">debugBytes</a> : int, <a href="#fld-stats.relocationtypes">relocationTypes</a> : (string * int) list}
  val <a href="#val-link">link</a> : {<a href="#fld-link.inputs">inputs</a> : input list, <a href="#fld-link.table">table</a> : table, <a href="#fld-link.entry">entry</a> : string, <a href="#fld-link.debug">debug</a> : bool} -&gt; Word8Vector.vector * stats
end
</pre>

### <a name="exn-error"></a>`Error`

```sml
exception Error of string
```

An input the linker cannot use, a symbol left undefined or defined
twice, a relocation it does not apply or that does not reach.

An executable of 2 GiB in memory or more is one whose distances do not.

### <a name="type-input"></a>`input`

```sml
type input = {name : string, bytes : Word8Vector.vector, digest : string option, made : bool}
```

An object or an archive: its name, for messages, and its bytes.

`digest` is one of the bytes where the caller has it, by which the
build-id then knows the input. `made` says that the bytes are an object
the caller has itself just made: a file is read under the limits of
[`BinfmtLimits.defaults`](../../binfmt/sig/BINFMT_LIMITS.md#val-defaults), 256 MiB, such an object up to 1 GiB.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-input.name"></a>`name` | `string` |  |
| <a name="fld-input.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-input.digest"></a>`digest` | `string option` |  |
| <a name="fld-input.made"></a>`made` | `bool` |  |

### <a name="type-import"></a>`import`

```sml
type import = {name : string, function : bool, version : (string * string) option}
```

A symbol the executable takes from a shared library, and whether it is a function.

`version` is the library (its soname) and the version it is bound to,
where the library has versions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import.name"></a>`name` | `string` |  |
| <a name="fld-import.function"></a>`function` | `bool` |  |
| <a name="fld-import.version"></a>`version` | `(string * string) option` |  |

### <a name="type-table"></a>`table`

```sml
type table = {interp : string, needed : string list, imports : import list, digest : string option}
```

What a runtime built for this linker needs beside its archive.

The dynamic loader's path, the sonames of the shared libraries in the
order the loader is to look in, what is taken from them, and the
archive's digest: `build/native-link.txt`, whose lines
scripts/native-link.sh describes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.interp"></a>`interp` | `string` |  |
| <a name="fld-table.needed"></a>`needed` | `string list` |  |
| <a name="fld-table.imports"></a>`imports` | `import list` |  |
| <a name="fld-table.digest"></a>`digest` | `string option` |  |

### <a name="val-table"></a>`table`

```sml
val table : string -> table
```

`table text` reads a table from its text.

**Raises** [`Error`](#exn-error) if a line is not one of a table, or no loader is named.

**Example** `#needed (ElfLink.table "interp /ld.so\nneeded libc.so.6\nfunc exit libc.so.6 GLIBC_2.2.5\n") = ["libc.so.6"]`

### <a name="type-stats"></a>`stats`

```sml
type stats = {objects : int, members : int, relocations : int, relaxed : int, imports : int, pltEntries : int,
              gotSlots : int, dynamicRelocations : int, relativeRelocations : int, frames : int, outputBytes : int,
              textBytes : int, symbols : int, debugBytes : int, relocationTypes : (string * int) list}
```

What one link made, counted.

The objects linked and of them the archive members; the relocations
applied and of them those relaxed; the imports used, the PLT stubs and
GOT slots made; the relocations left to the loader and of them the
relative ones; the frame descriptions; the size of the file and of
`.text`; the symbols of `.symtab` and the size of the debug sections;
and the count of each relocation type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.objects"></a>`objects` | `int` |  |
| <a name="fld-stats.members"></a>`members` | `int` |  |
| <a name="fld-stats.relocations"></a>`relocations` | `int` |  |
| <a name="fld-stats.relaxed"></a>`relaxed` | `int` |  |
| <a name="fld-stats.imports"></a>`imports` | `int` |  |
| <a name="fld-stats.pltentries"></a>`pltEntries` | `int` |  |
| <a name="fld-stats.gotslots"></a>`gotSlots` | `int` |  |
| <a name="fld-stats.dynamicrelocations"></a>`dynamicRelocations` | `int` |  |
| <a name="fld-stats.relativerelocations"></a>`relativeRelocations` | `int` |  |
| <a name="fld-stats.frames"></a>`frames` | `int` |  |
| <a name="fld-stats.outputbytes"></a>`outputBytes` | `int` |  |
| <a name="fld-stats.textbytes"></a>`textBytes` | `int` |  |
| <a name="fld-stats.symbols"></a>`symbols` | `int` |  |
| <a name="fld-stats.debugbytes"></a>`debugBytes` | `int` |  |
| <a name="fld-stats.relocationtypes"></a>`relocationTypes` | `(string * int) list` |  |

### <a name="val-link"></a>`link`

```sml
val link : {inputs : input list, table : table, entry : string, debug : bool} -> Word8Vector.vector * stats
```

`link {inputs, table, entry, debug}` links the inputs in order, with what the table says they import, and returns the executable's bytes.

It starts at the symbol `entry`. With `debug`, it has the inputs' debug
sections (`.debug_*`), each those of its name in the inputs' order,
relocated; an object that has them compressed goes without.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.inputs"></a>`inputs` | `input list` |  |
| <a name="fld-link.table"></a>`table` | `table` |  |
| <a name="fld-link.entry"></a>`entry` | `string` |  |
| <a name="fld-link.debug"></a>`debug` | `bool` |  |

## See also

`BINFMT_ELF`, `BINFMT_AR`

---

<sub>Generated by runedoc from lib/link/elf\_link\_sig.sml; do not edit.</sub>
