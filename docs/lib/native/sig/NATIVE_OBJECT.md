# signature NATIVE_OBJECT

[Native](../README.md) &rsaquo; **NATIVE_OBJECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/native/native\_object\_sig.sml](../../../../lib/native/native_object_sig.sml) |

## Synopsis

```sml
signature NATIVE_OBJECT
structure NativeObject :> NATIVE_OBJECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NativeObject`](../str/NativeObject.md) | A native executable's object (NATIVE\_OBJECT), written by BinfmtElf.encodeRelocatable or BinfmtPe.encodeObject, its debug sections by BinfmtDwarf; its description of the program is runtime/vm.h's LinkedProgram, word for word. | [lib/native/native\_object.sml](../../../../lib/native/native_object.sml) |

A native executable's object (docs/plans/performance/
ir-and-optimization.md, M15, M20, R42): the code of an image (NATIVE\_IMAGE),
its table and the program's bytecode, as a relocatable object, ELF for
Linux on x86-64 or AArch64 (M21) and COFF for Windows on x86-64, that
lib/link links against the register VM built for executables
(`build/librunevm.a`, `build/aarch64-linux`, `build/x86_64-windows`;
`rune --native -o PROG`, runtime/register/README.md, Native
executables).

The object holds `.text`, the image's code but its slots; `.bss`, the
slots of the helpers and the real constants, which the loader fills at
start-up (runtime/register/jit/aot.c), and for debuggers addresses for
the bytecode; `.bss.rune.jit`, the JIT's
region, which is so within a jump's reach of the code; and `.rodata`,
the program's bytecode, the image's table without its code, and the
symbol [`symbol`](#val-symbol), which the runtime's main reads (`LinkedProgram`,
runtime/vm.h). Its `.note.gnu.property` says that x86-64's code keeps
to the shadow stack. In COFF the JIT's region is the section `.jit` and the
read-only bytes `.rdata`, and there is no such note.

For debuggers and profilers (M17, D33) it has a local symbol for each
function of the code; `.eh_frame`, which says how what unwinds a running
program, or a profiler, gets from any place in the code, or in the JIT's,
to the C that entered it; and, where asked, DWARF 4: `.debug_line`, the
source line and column of the code, and `.debug_info` with
`.debug_abbrev`, a compilation unit that names the functions and another
of the bytecode of those that have no native code; and `.debug_frame`,
which is for debuggers and tells them every frame of the SML functions,
whether its code is native, the JIT's or interpreted, where `.eh_frame`
tells the innermost. (`.eh_frame` has those entries too, for lldb, before
its own of the same places, which are what lib/link's search table leads
to.)

For Windows `.pdata` and `.xdata` stand in `.eh_frame`'s place: one
`RUNTIME_FUNCTION` for all of the functions' code and one for the JIT's
region, each running in the frame that the stub it is entered by made,
since no code of either moves the stack's pointer. A stub the functions
call has none, which says that its caller is where the stack's pointer
points.

## Interface

<pre>
signature NATIVE_OBJECT =
sig
  val <a href="#val-symbol">symbol</a> : string
  datatype <a href="#type-stack">stack</a> = <a href="#con-entered">Entered</a> of (int * int) list | <a href="#con-called">Called</a> of {<a href="#fld-called.makesbase">makesBase</a> : bool}
  type <a href="#type-piece">piece</a> = {<a href="#fld-piece.name">name</a> : string, <a href="#fld-piece.start">start</a> : int, <a href="#fld-piece.entry">entry</a> : int, <a href="#fld-piece.size">size</a> : int, <a href="#fld-piece.tables">tables</a> : int, <a href="#fld-piece.stack">stack</a> : stack}
  type <a href="#type-line">line</a> = {<a href="#fld-line.at">at</a> : int, <a href="#fld-line.file">file</a> : int, <a href="#fld-line.line">line</a> : int, <a href="#fld-line.column">column</a> : int}
  type <a href="#type-bytecode">bytecode</a> = {<a href="#fld-bytecode.size">size</a> : int, <a href="#fld-bytecode.functions">functions</a> : {name : string, start : int, size : int} list, <a href="#fld-bytecode.files">files</a> : string list, <a href="#fld-bytecode.lines">lines</a> : line list}
  type <a href="#type-source">source</a> = {<a href="#fld-source.unit">unit</a> : string, <a href="#fld-source.directory">directory</a> : string, <a href="#fld-source.files">files</a> : string list, <a href="#fld-source.lines">lines</a> : line list, <a href="#fld-source.bytecode">bytecode</a> : bytecode}
  type <a href="#type-slot_reference">slot_reference</a> = {<a href="#fld-slot_reference.site">site</a> : int, <a href="#fld-slot_reference.slot">slot</a> : int, <a href="#fld-slot_reference.relocation">relocation</a> : int}
  type <a href="#type-target">target</a>
  val <a href="#val-linuxx86_64">linuxX86_64</a> : target
  val <a href="#val-linuxaarch64">linuxAArch64</a> : target
  val <a href="#val-windowsx86_64">windowsX86_64</a> : target
  val <a href="#val-object">object</a> : {<a href="#fld-object.target">target</a> : target, <a href="#fld-object.image">image</a> : NativeImage.image, <a href="#fld-object.slotbase">slotBase</a> : int, <a href="#fld-object.slotrefs">slotRefs</a> : slot_reference list, <a href="#fld-object.program">program</a> : Word8Vector.vector,
                <a href="#fld-object.pieces">pieces</a> : piece list, <a href="#fld-object.source">source</a> : source option}
               -&gt; Word8Vector.vector
end
</pre>

### <a name="val-symbol"></a>`symbol`

```sml
val symbol : string
```

[`symbol`](#val-symbol) is the name of the object's description of its program.

Nine 64-bit words, of the first five the lower half what counts (COFF relocates no more): where the bytecode, the table, the code, the slots
and the JIT's region are, each as its distance from the word that
holds it, so that nothing of it is relocated where the executable is
loaded; then the bytecode's size, the table's, the offset in the
image's code of its first slot and the region's size.

**Example** `NativeObject.symbol = "rune_program"`

### <a name="type-stack"></a>`stack`

```sml
datatype stack = Entered of (int * int) list | Called of {makesBase : bool}
```

What the machine stack holds where a piece of the code runs.

The code of a program's function runs in the frame of the C that
entered it ([`Entered`](#con-entered)), below which it puts and takes off bytes of its
own: from each offset in the function, by offset, how many are there
(none at its start). A stub that the functions call ([`Called`](#con-called)) has its
return address there alone; `makesBase` where it makes the register of
the frame's base again from what the VM keeps of it.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-entered"></a>`Entered` | `(int * int) list` |  |
| <a name="con-called"></a>`Called` | `{makesBase : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-called.makesbase"></a>`makesBase` | `bool` |  |

### <a name="type-piece"></a>`piece`

```sml
type piece = {name : string, start : int, entry : int, size : int, tables : int, stack : stack}
```

A piece of the code: its name, where it starts in the code, its size and its stack.

The name is its symbol and a debugger's name for it, one: perf takes a
function whose two names differ for one inlined in the other. `entry` is how far from its start every call of it passes: a function
that the VM's protocol enters at its start takes its arguments there
and goes on where native code enters it. A debugger is told of the
function from there on, so that a breakpoint on its name or its line
is reached however it is called, and so is the symbol, since one at
another place is a second function to a debugger; what comes before has
a symbol of its own, the name and `.entry`. After its code come
`tables` bytes of the tables that it jumps by, no instructions: data,
with a symbol of their own that says so.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-piece.name"></a>`name` | `string` |  |
| <a name="fld-piece.start"></a>`start` | `int` |  |
| <a name="fld-piece.entry"></a>`entry` | `int` |  |
| <a name="fld-piece.size"></a>`size` | `int` |  |
| <a name="fld-piece.tables"></a>`tables` | `int` |  |
| <a name="fld-piece.stack"></a>`stack` | `stack` |  |

### <a name="type-line"></a>`line`

```sml
type line = {at : int, file : int, line : int, column : int}
```

A row of a line table: from the offset `at` on, what `file` (counted from 1), [`line`](#type-line) and `column` it is of, line 0 where it is of none.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line.at"></a>`at` | `int` |  |
| <a name="fld-line.file"></a>`file` | `int` |  |
| <a name="fld-line.line"></a>`line` | `int` |  |
| <a name="fld-line.column"></a>`column` | `int` |  |

### <a name="type-bytecode"></a>`bytecode`

```sml
type bytecode = {size : int, functions : {name : string, start : int, size : int} list, files : string list, lines : line list}
```

What the debug sections say of the bytecode of the functions that have no native code, which are interpreted, or compiled by the JIT.

Its [`size`](../../basis/sig/STRING.md#val-size), the functions by their starts, the files and the lines by
offset. A frame that the interpreter runs is at its pc to a debugger, in
a run of `.bss` as long as the bytecode; one of the bytecode the
runtime adds at its end is in `rune_apply`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bytecode.size"></a>`size` | `int` |  |
| <a name="fld-bytecode.functions"></a>`functions` | `{name : string, start : int, size : int} list` |  |
| <a name="fld-bytecode.files"></a>`files` | `string list` |  |
| <a name="fld-bytecode.lines"></a>`lines` | `line list` |  |

### <a name="type-source"></a>`source`

```sml
type source = {unit : string, directory : string, files : string list, lines : line list, bytecode : bytecode}
```

What the debug sections say of the source.

The compilation unit's name and the directory its files' names are
relative to; the files and the lines of the code, by offset; and the
bytecode's.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-source.unit"></a>`unit` | `string` |  |
| <a name="fld-source.directory"></a>`directory` | `string` |  |
| <a name="fld-source.files"></a>`files` | `string list` |  |
| <a name="fld-source.lines"></a>`lines` | `line list` |  |
| <a name="fld-source.bytecode"></a>`bytecode` | `bytecode` |  |

### <a name="type-slot_reference"></a>`slot_reference`

```sml
type slot_reference = {site : int, slot : int, relocation : int}
```

A reference of the code to a slot: the offset of the field that holds it, the slot's with what is added to it, and the ELF relocation that fills the field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slot_reference.site"></a>`site` | `int` |  |
| <a name="fld-slot_reference.slot"></a>`slot` | `int` |  |
| <a name="fld-slot_reference.relocation"></a>`relocation` | `int` |  |

### <a name="type-target"></a>`target`

```sml
type target
```

What an object is for: its format, of an ELF one the machine's relocations and its note, and how a debugger finds the caller of its code.

### <a name="val-linuxx86_64"></a>`linuxX86_64`

```sml
val linuxX86_64 : target
```

Linux on x86-64 (ELF).

### <a name="val-linuxaarch64"></a>`linuxAArch64`

```sml
val linuxAArch64 : target
```

Linux on AArch64 (ELF).

### <a name="val-windowsx86_64"></a>`windowsX86_64`

```sml
val windowsX86_64 : target
```

Windows on x86-64 (COFF).

### <a name="val-object"></a>`object`

```sml
val object : {target : target, image : NativeImage.image, slotBase : int, slotRefs : slot_reference list, program : Word8Vector.vector,
              pieces : piece list, source : source option}
             -> Word8Vector.vector
```

`object {target, image, slotBase, slotRefs, program, pieces, source}` is the object for `target` of the image `image`, made of the bytecode `program`.

Its code's slots begin at `slotBase`, the offset in the image's
code of the first, and `slotRefs` are the references of the code to
them (the back end's layout). The image's hash and
size of its program are not checked where it is linked with it.
`pieces` is the code's functions and stubs, by their starts, and the
debug sections are there where there is a `source`.

Raises [`Fail`](../../basis/sig/GENERAL.md#exn-fail) where a slot's reference, `slotBase` or a piece is
outside the code, and for Windows where a function's code moves the
stack's pointer ([`Entered`](#con-entered) of a list that is not empty).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object.target"></a>`target` | `target` |  |
| <a name="fld-object.image"></a>`image` | `NativeImage.image` |  |
| <a name="fld-object.slotbase"></a>`slotBase` | `int` |  |
| <a name="fld-object.slotrefs"></a>`slotRefs` | `slot_reference list` |  |
| <a name="fld-object.program"></a>`program` | `Word8Vector.vector` |  |
| <a name="fld-object.pieces"></a>`pieces` | `piece list` |  |
| <a name="fld-object.source"></a>`source` | `source option` |  |

---

<sub>Generated by runedoc from lib/native/native\_object\_sig.sml; do not edit.</sub>
