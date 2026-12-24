# signature PE_LINK

[Link](../README.md) &rsaquo; Compiler and languages &rsaquo; **PE_LINK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/link/pe\_link\_sig.sml](../../../../lib/link/pe_link_sig.sml) |

## Synopsis

```sml
signature PE_LINK
structure PeLink :> PE_LINK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PeLink`](../str/PeLink.md) | The linker of Windows executables (pe\_link\_sig.sml), on BinfmtPe and BinfmtAr: objects read, symbols resolved (objects first, archives until nothing more is pulled, then the linker's own names and the imports), the sections joined in groups and laid out, the relocations applied and the file made, its records by BinfmtPe's encoders. An address here is the distance from the image's base (an RVA), an int. | [lib/link/pe\_link.sml](../../../../lib/link/pe_link.sml) |

A linker of x86-64 COFF objects into a PE32+ console executable for
Windows, the native back end's (docs/plans/performance/ir-and-optimization.md,
M20, D32), on [`BinfmtPe`](../../binfmt/str/BinfmtPe.md) and [`BinfmtAr`](../../binfmt/str/BinfmtAr.md): [`ELF_LINK`](../sig/ELF_LINK.md)'s twin. It reads the objects
and `ar` archives of mingw-w64's compiler (a member is pulled for each
strong symbol still undefined, until none is) and a table of what they
import from Windows' DLLs: no import library, linker script or start file.

Of what such objects ask for it does: sections joined by their names
before a `$` and in the order of what follows it (`.CRT$XCA`,
`.tls$ZZZ`), one COMDAT section kept of each name (`.rdata$.refptr.X`),
weak externals with their default, the lists of constructors and
destructors (`.ctors`, `.dtors`) between the words the C start code
looks for, the thread-local storage directory where the C runtime
defines `_tls_used`, and the names a linker defines (`__image_base__`,
`__CTOR_LIST__` and the others). A function of a DLL is reached through
its slot, `__imp_NAME`, or by a stub that jumps through it, `NAME`; a
DLL's data by its slot alone (mingw's pseudo-relocations are not made).

What it makes may be moved: a base relocation for each 64-bit address
(`DYNAMIC_BASE`, `HIGH_ENTROPY_VA`), no section writable and executable
(`NX_COMPAT`), its import table read-only once loaded, the unwind
entries of its functions (`.pdata`) sorted as Windows searches them; and
its symbols, and where asked its debug sections, as mingw's linker
writes them. It has no resources, exports, checksum or time.

It is pure: the caller reads the inputs and writes the result, and the
same inputs give the same bytes. It builds with MLton and Poly/ML and
assumes no more than a 31-bit int (R40, R41): an address in the image is
an int from its base on, and the base, which is past 2^32, an [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

## Interface

<pre>
signature PE_LINK =
sig
  exception <a href="#exn-error">Error</a> of string
  type <a href="#type-input">input</a> = {<a href="#fld-input.name">name</a> : string, <a href="#fld-input.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-input.made">made</a> : bool}
  type <a href="#type-import">import</a> = {<a href="#fld-import.name">name</a> : string, <a href="#fld-import.function">function</a> : bool, <a href="#fld-import.dll">dll</a> : string, <a href="#fld-import.export">export</a> : string}
  type <a href="#type-table">table</a> = {<a href="#fld-table.entry">entry</a> : string, <a href="#fld-table.imports">imports</a> : import list}
  val <a href="#val-table">table</a> : string -&gt; table
  type <a href="#type-stats">stats</a> = {<a href="#fld-stats.objects">objects</a> : int, <a href="#fld-stats.members">members</a> : int, <a href="#fld-stats.relocations">relocations</a> : int, <a href="#fld-stats.imports">imports</a> : int, <a href="#fld-stats.dlls">dlls</a> : int, <a href="#fld-stats.stubs">stubs</a> : int, <a href="#fld-stats.dropped">dropped</a> : int,
                <a href="#fld-stats.baserelocations">baseRelocations</a> : int, <a href="#fld-stats.unwindentries">unwindEntries</a> : int, <a href="#fld-stats.outputbytes">outputBytes</a> : int, <a href="#fld-stats.textbytes">textBytes</a> : int, <a href="#fld-stats.symbols">symbols</a> : int, <a href="#fld-stats.debugbytes">debugBytes</a> : int,
                <a href="#fld-stats.relocationtypes">relocationTypes</a> : (string * int) list}
  val <a href="#val-link">link</a> : {<a href="#fld-link.inputs">inputs</a> : input list, <a href="#fld-link.table">table</a> : table, <a href="#fld-link.debug">debug</a> : bool} -&gt; Word8Vector.vector * stats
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
type input = {name : string, bytes : Word8Vector.vector, made : bool}
```

An object or an archive: its name, for messages, and its bytes.

`made` says that the bytes are an object the caller has itself just
made: a file is read under the limits of [`BinfmtLimits.defaults`](../../binfmt/sig/BINFMT_LIMITS.md#val-defaults),
256 MiB, such an object up to 1 GiB.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-input.name"></a>`name` | `string` |  |
| <a name="fld-input.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-input.made"></a>`made` | `bool` |  |

### <a name="type-import"></a>`import`

```sml
type import = {name : string, function : bool, dll : string, export : string}
```

What the executable takes from a DLL: the name the objects have for it, whether it is a function, the DLL and the DLL's own name for it.

The two names differ where the C library's import library renames one
(strdup is msvcrt.dll's \_strdup). Data has its slot alone,
`__imp_NAME`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import.name"></a>`name` | `string` |  |
| <a name="fld-import.function"></a>`function` | `bool` |  |
| <a name="fld-import.dll"></a>`dll` | `string` |  |
| <a name="fld-import.export"></a>`export` | `string` |  |

### <a name="type-table"></a>`table`

```sml
type table = {entry : string, imports : import list}
```

What a runtime built for this linker needs beside its archive: the symbol the executable begins at and what is taken from the DLLs.

It is `native-link.txt`, whose lines scripts/native-link-windows.sh describes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.entry"></a>`entry` | `string` |  |
| <a name="fld-table.imports"></a>`imports` | `import list` |  |

### <a name="val-table"></a>`table`

```sml
val table : string -> table
```

`table text` reads a table from its text.

**Raises** [`Error`](#exn-error) if a line is not one of a table, or no entry is named.

**Example** `#imports (PeLink.table "entry main\nimport strdup msvcrt.dll _strdup\nimport exit msvcrt.dll\n") = [{name = "strdup", function = true, dll = "msvcrt.dll", export = "_strdup"}, {name = "exit", function = true, dll = "msvcrt.dll", export = "exit"}]`

### <a name="type-stats"></a>`stats`

```sml
type stats = {objects : int, members : int, relocations : int, imports : int, dlls : int, stubs : int, dropped : int,
              baseRelocations : int, unwindEntries : int, outputBytes : int, textBytes : int, symbols : int, debugBytes : int,
              relocationTypes : (string * int) list}
```

What one link made, counted.

The objects linked and of them the archive members; the relocations
applied; the imports used, of how many DLLs, and the stubs made; the
COMDAT sections left out; the words the loader moves; the unwind
entries; the size of the file and of `.text`; the symbols and the size
of the debug sections; and the count of each relocation type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.objects"></a>`objects` | `int` |  |
| <a name="fld-stats.members"></a>`members` | `int` |  |
| <a name="fld-stats.relocations"></a>`relocations` | `int` |  |
| <a name="fld-stats.imports"></a>`imports` | `int` |  |
| <a name="fld-stats.dlls"></a>`dlls` | `int` |  |
| <a name="fld-stats.stubs"></a>`stubs` | `int` |  |
| <a name="fld-stats.dropped"></a>`dropped` | `int` |  |
| <a name="fld-stats.baserelocations"></a>`baseRelocations` | `int` |  |
| <a name="fld-stats.unwindentries"></a>`unwindEntries` | `int` |  |
| <a name="fld-stats.outputbytes"></a>`outputBytes` | `int` |  |
| <a name="fld-stats.textbytes"></a>`textBytes` | `int` |  |
| <a name="fld-stats.symbols"></a>`symbols` | `int` |  |
| <a name="fld-stats.debugbytes"></a>`debugBytes` | `int` |  |
| <a name="fld-stats.relocationtypes"></a>`relocationTypes` | `(string * int) list` |  |

### <a name="val-link"></a>`link`

```sml
val link : {inputs : input list, table : table, debug : bool} -> Word8Vector.vector * stats
```

`link {inputs, table, debug}` links the inputs in order, with what the table says they import, and returns the executable's bytes.

Inputs that are archives are searched after every object is read, in
order, until no member is pulled. `debug` keeps the inputs' debug
sections (`.debug_*`, DWARF), each joined in order.

**Raises** [`Error`](#exn-error) if they do not link.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.inputs"></a>`inputs` | `input list` |  |
| <a name="fld-link.table"></a>`table` | `table` |  |
| <a name="fld-link.debug"></a>`debug` | `bool` |  |

## See also

`BINFMT_PE`, `BINFMT_AR`, [`ELF_LINK`](../sig/ELF_LINK.md)

---

<sub>Generated by runedoc from lib/link/pe\_link\_sig.sml; do not edit.</sub>
