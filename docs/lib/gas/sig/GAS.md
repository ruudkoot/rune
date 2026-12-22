# signature GAS

[Gas](../README.md) &rsaquo; Compiler and languages &rsaquo; **GAS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 4 of 4 entries documented |
| Tests | not listed |
| Source | [lib/gas/gas\_sig.sml](../../../../lib/gas/gas_sig.sml) |

## Synopsis

```sml
signature GAS
structure Gas :> GAS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gas`](../str/Gas.md) | The assembler (gas\_sig.sml), from E14's prototype. A line is tokenised, its labels defined, and its directive or instruction applied to the current section, an `X64Buffer`. A symbol named in a section is a label of that section's buffer, bound where the symbol is defined there; a jump to one the buffer relaxes, and its references it resolves when GNU as would (a PC-relative reference to a local symbol of the same section). What is left, and the data that name symbols, become relocations by GNU as's rules, and `BinfmtElf.encodeRelocatable` writes the object. | [lib/gas/gas.sml](../../../../lib/gas/gas.sml) |

An assembler for the subset of GNU as's x86-64 AT&amp;T syntax that runeopt
wrote, Rune's translator of the stack bytecode before `rune --native`, to
ELF64 relocatable objects: the test oracle of the native back
end (docs/plans/performance/ir-and-optimization.md, M12, from E14's
prototype). It reads labels, the instructions of [`X64`](../../x64/sig/X64.md), expressions of
numbers and symbols with `+` and `-`, and the directives `.include` `.set`
`.text` `.data` `.bss` `.section` `.globl` `.weak` `.type` `.size`
`.p2align` `.balign` `.incbin` `.long` `.quad` `.short` `.byte` `.ascii`
`.asciz` `.string` `.zero`. It relaxes jumps and pads code as GNU as does,
so the sections it writes are GNU as's byte for byte; `.file`, `.loc` and
`.cfi_*` are read and dropped, so the object has no debug information.

## Interface

<pre>
signature GAS =
sig
  exception <a href="#exn-error">Error</a> of string
  type <a href="#type-stats">stats</a> = {<a href="#fld-stats.lines">lines</a> : int, <a href="#fld-stats.instructions">instructions</a> : int, <a href="#fld-stats.shortbranches">shortBranches</a> : int, <a href="#fld-stats.longbranches">longBranches</a> : int, <a href="#fld-stats.relaxpasses">relaxPasses</a> : int,
                <a href="#fld-stats.relocations">relocations</a> : int, <a href="#fld-stats.textbytes">textBytes</a> : int}
  val <a href="#val-assemble">assemble</a> : {<a href="#fld-assemble.path">path</a> : string, <a href="#fld-assemble.includes">includes</a> : string list} -&gt; Word8Vector.vector * stats
  val <a href="#val-instructions">instructions</a> : {<a href="#fld-instructions.path">path</a> : string, <a href="#fld-instructions.includes">includes</a> : string list} -&gt; X64.instr list
end
</pre>

### <a name="exn-error"></a>`Error`

```sml
exception Error of string
```

A line that is not in the subset, with the file and line.

### <a name="type-stats"></a>`stats`

```sml
type stats = {lines : int, instructions : int, shortBranches : int, longBranches : int, relaxPasses : int,
              relocations : int, textBytes : int}
```

What one assembly did, counted.

Lines read, instructions, jumps made short and long and the relaxation
passes of all sections, relocations written, and the size of `.text`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.lines"></a>`lines` | `int` |  |
| <a name="fld-stats.instructions"></a>`instructions` | `int` |  |
| <a name="fld-stats.shortbranches"></a>`shortBranches` | `int` |  |
| <a name="fld-stats.longbranches"></a>`longBranches` | `int` |  |
| <a name="fld-stats.relaxpasses"></a>`relaxPasses` | `int` |  |
| <a name="fld-stats.relocations"></a>`relocations` | `int` |  |
| <a name="fld-stats.textbytes"></a>`textBytes` | `int` |  |

### <a name="val-assemble"></a>`assemble`

```sml
val assemble : {path : string, includes : string list} -> Word8Vector.vector * stats
```

`assemble {path, includes}` reads the file and returns the bytes of an ELF64 relocatable object for x86-64.

The files it `.include`s or `.incbin`s are looked for beside the file
that names them and then in `includes`. Raises [`Error`](#exn-error) on a line it
cannot assemble.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assemble.path"></a>`path` | `string` |  |
| <a name="fld-assemble.includes"></a>`includes` | `string list` |  |

### <a name="val-instructions"></a>`instructions`

```sml
val instructions : {path : string, includes : string list} -> X64.instr list
```

`instructions {path, includes}` is every instruction of the file in order, for measuring the encoder on real code.

They are as [`assemble`](#val-assemble) encodes them, but with each jump to a label in
its near form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instructions.path"></a>`path` | `string` |  |
| <a name="fld-instructions.includes"></a>`includes` | `string list` |  |

## See also

`X64_BUFFER`, `BINFMT_ELF`

---

<sub>Generated by runedoc from lib/gas/gas\_sig.sml; do not edit.</sub>
