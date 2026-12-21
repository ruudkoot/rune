# signature ELF_LINK

[Link](../README.md) &rsaquo; Compiler and languages &rsaquo; **ELF_LINK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 3 of 3 entries documented |
| Tests | not listed |
| Source | [lib/link/elf\_link\_sig.sml](../../../../lib/link/elf_link_sig.sml) |

## Synopsis

```sml
signature ELF_LINK
structure ElfLink :> ELF_LINK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ElfLink`](../str/ElfLink.md) | The linker (elf\_link\_sig.sml), from E14's prototype, on BinfmtElf and BinfmtAr: inputs read, symbols resolved (objects first, archives until nothing more is pulled, then shared objects in order), relocations scanned for what they need (GOT slots, PLT stubs, copies, dynamic relocations, TLS), the sections laid out in four segments (R: headers and dynamic tables; RX: .init .plt .text .fini; R: .rodata .eh\_frame; RW: .tdata .tbss arrays .data.rel.ro .dynamic .got .data .bss), the relocations applied and the file made, its records by BinfmtElf's encoders. Offsets in the file are ints (it is one array); addresses, values and addends are IntInf.int. | [lib/link/elf\_link.sml](../../../../lib/link/elf_link.sml) |

A linker of x86-64 ELF objects into a dynamically linked, non-PIE
executable (`ET_EXEC` at 0x400000): the native back end's linker
(docs/plans/performance/ir-and-optimization.md, M12, D32 B, from E14's
prototype), on [`BinfmtElf`](../../binfmt/str/BinfmtElf.md) and [`BinfmtAr`](../../binfmt/str/BinfmtAr.md). It reads relocatable objects,
`ar` archives (a member is pulled for each strong symbol still undefined,
until none is), shared objects and GNU ld scripts; makes GOT slots, PLT
stubs (`jmp *slot(%rip)`, bound at load: no lazy binding), `COPY`
relocations for the data a program reaches PC-relatively in a shared
object, symbol versions and local-exec TLS; and lays the sections out in
four segments (R, RX, R, RW). It does not make PIE, RELRO, `.eh_frame_hdr`
or a symbol table, merge `SHF_MERGE` sections, or relax GOT loads.

It is pure: the caller reads the inputs and writes the result. It builds
with MLton and Poly/ML and assumes no more than a 31-bit int (R40, R41):
addresses, values and addends are [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

## Interface

<pre>
signature ELF_LINK =
sig
  exception <a href="#exn-error">Error</a> of string
  type <a href="#type-stats">stats</a> = {<a href="#fld-stats.objects">objects</a> : int, <a href="#fld-stats.members">members</a> : int, <a href="#fld-stats.sharedobjects">sharedObjects</a> : int, <a href="#fld-stats.relocations">relocations</a> : int, <a href="#fld-stats.pltentries">pltEntries</a> : int,
                <a href="#fld-stats.gotslots">gotSlots</a> : int, <a href="#fld-stats.copies">copies</a> : int, <a href="#fld-stats.dynamicrelocations">dynamicRelocations</a> : int, <a href="#fld-stats.outputbytes">outputBytes</a> : int,
                <a href="#fld-stats.textbytes">textBytes</a> : int, <a href="#fld-stats.relocationtypes">relocationTypes</a> : (string * int) list}
  val <a href="#val-link">link</a> : {<a href="#fld-link.inputs">inputs</a> : string list, <a href="#fld-link.libdirs">libDirs</a> : string list, <a href="#fld-link.interp">interp</a> : string, <a href="#fld-link.entry">entry</a> : string,
              <a href="#fld-link.read">read</a> : string -&gt; Word8Vector.vector, <a href="#fld-link.exists">exists</a> : string -&gt; bool} -&gt; Word8Vector.vector * stats
end
</pre>

### <a name="exn-error"></a>`Error`

```sml
exception Error of string
```

An input the linker cannot use, a symbol left undefined or defined
twice, a relocation it does not apply or that does not reach.

### <a name="type-stats"></a>`stats`

```sml
type stats = {objects : int, members : int, sharedObjects : int, relocations : int, pltEntries : int,
              gotSlots : int, copies : int, dynamicRelocations : int, outputBytes : int,
              textBytes : int, relocationTypes : (string * int) list}
```

What one link made, counted.

The objects linked and of them the archive members, the shared objects
needed, the relocations applied, the PLT stubs, GOT slots, copies and
dynamic relocations made, the size of the file and of `.text`, and the
count of each relocation type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.objects"></a>`objects` | `int` |  |
| <a name="fld-stats.members"></a>`members` | `int` |  |
| <a name="fld-stats.sharedobjects"></a>`sharedObjects` | `int` |  |
| <a name="fld-stats.relocations"></a>`relocations` | `int` |  |
| <a name="fld-stats.pltentries"></a>`pltEntries` | `int` |  |
| <a name="fld-stats.gotslots"></a>`gotSlots` | `int` |  |
| <a name="fld-stats.copies"></a>`copies` | `int` |  |
| <a name="fld-stats.dynamicrelocations"></a>`dynamicRelocations` | `int` |  |
| <a name="fld-stats.outputbytes"></a>`outputBytes` | `int` |  |
| <a name="fld-stats.textbytes"></a>`textBytes` | `int` |  |
| <a name="fld-stats.relocationtypes"></a>`relocationTypes` | `(string * int) list` |  |

### <a name="val-link"></a>`link`

```sml
val link : {inputs : string list, libDirs : string list, interp : string, entry : string,
            read : string -> Word8Vector.vector, exists : string -> bool} -> Word8Vector.vector * stats
```

`link {inputs, libDirs, interp, entry, read, exists}` links the inputs in order and returns the executable's bytes.

An input is a path or
`-lNAME` (the file libNAME.so, else libNAME.a, in the first of `libDirs` that
has one); `read` gives a path's bytes and `exists` tells whether it can
be read. `interp` is the dynamic loader's path and `entry` the symbol
the program starts at.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.inputs"></a>`inputs` | `string list` |  |
| <a name="fld-link.libdirs"></a>`libDirs` | `string list` |  |
| <a name="fld-link.interp"></a>`interp` | `string` |  |
| <a name="fld-link.entry"></a>`entry` | `string` |  |
| <a name="fld-link.read"></a>`read` | `string -> Word8Vector.vector` |  |
| <a name="fld-link.exists"></a>`exists` | `string -> bool` |  |

## See also

`BINFMT_ELF`, `BINFMT_AR`

---

<sub>Generated by runedoc from lib/link/elf\_link\_sig.sml; do not edit.</sub>
