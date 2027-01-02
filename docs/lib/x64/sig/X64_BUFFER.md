# signature X64_BUFFER

[X64](../README.md) &rsaquo; Compiler and languages &rsaquo; **X64_BUFFER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/x64/x64\_buffer\_sig.sml](../../../../lib/x64/x64_buffer_sig.sml) |

## Synopsis

```sml
signature X64_BUFFER
structure X64Buffer :> X64_BUFFER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`X64Buffer`](../str/X64Buffer.md) | The code buffer (x64\_buffer\_sig.sml): bytes in an array that doubles when it fills (X64.encodeInto writes into it), and beside them the places whose size waits for the layout, the jumps to labels and the alignments. [`finish`](#val-finish) sizes them in GNU as's relax\_segment order (each jump short at first, unless its label is elsewhere, and only growing), then copies the bytes out with the jumps and fills put in, and patches the fixups it can. Offsets within one buffer are ints. What a buffer holds is in arrays of numbers that it keeps when it is cleared, so that the code of many functions is made in the arrays of the largest. | [lib/x64/x64\_buffer.sml](../../../../lib/x64/x64_buffer.sml) |

A buffer of x86-64 code with labels: instructions, data and alignment go
in; out comes the code with its jumps relaxed to the shortest form that
reaches, its label references resolved, and the fixups left for a linker
(docs/plans/performance/ir-and-optimization.md, M12, D32 B). The fixups
are kept to the end, the code buffer variant M12 chose.

## Contents

[The commonest instructions, from numbers](#the-commonest-instructions-from-numbers) &middot;
[Data and alignment](#data-and-alignment)

## Interface

<pre>
signature X64_BUFFER =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-fill">fill</a> = <a href="#con-nops">Nops</a> | <a href="#con-zeros">Zeros</a>
  type <a href="#type-fixup">fixup</a> = {<a href="#fld-fixup.offset">offset</a> : int, <a href="#fld-fixup.kind">kind</a> : X64.fixkind, <a href="#fld-fixup.referent">referent</a> : X64.referent, <a href="#fld-fixup.addend">addend</a> : IntInf.int, <a href="#fld-fixup.branch">branch</a> : bool}
  type <a href="#type-result">result</a> = {<a href="#fld-result.code">code</a> : Word8Vector.vector, <a href="#fld-result.fixups">fixups</a> : fixup list, <a href="#fld-result.labeloffset">labelOffset</a> : X64.label -&gt; int option,
                 <a href="#fld-result.align">align</a> : int, <a href="#fld-result.short">short</a> : int, <a href="#fld-result.long">long</a> : int, <a href="#fld-result.passes">passes</a> : int}
  val <a href="#val-new">new</a> : unit -&gt; t
  val <a href="#val-clear">clear</a> : t -&gt; unit
  val <a href="#val-newlabel">newLabel</a> : t -&gt; X64.label
  val <a href="#val-bind">bind</a> : t * X64.label -&gt; unit
  val <a href="#val-here">here</a> : t -&gt; X64.label
  val <a href="#val-external">external</a> : t * X64.label -&gt; unit
  val <a href="#val-emit">emit</a> : t * X64.instr -&gt; unit
  val <a href="#val-jump">jump</a> : t * X64.cond option * X64.value -&gt; unit
  val <a href="#val-rr">rr</a> : t * int * int * int -&gt; unit
  val <a href="#val-rm">rm</a> : t * int * int * int * int * int -&gt; unit
  val <a href="#val-mi8">mi8</a> : t * int * int * int * int * int * int -&gt; unit
  val <a href="#val-mi32">mi32</a> : t * int * int * int * int * int * int -&gt; unit
  val <a href="#val-ri">ri</a> : t * int * int * int -&gt; unit
  val <a href="#val-shift">shift</a> : t * int * int * int -&gt; unit
  val <a href="#val-movi">movi</a> : t * int * int -&gt; unit
  val <a href="#val-rip">rip</a> : t * int * int * int * X64.referent -&gt; unit
  val <a href="#val-near">near</a> : t * int * string -&gt; unit
  val <a href="#val-branch">branch</a> : t * int * X64.label -&gt; unit
  val <a href="#val-bytes">bytes</a> : t * Word8Vector.vector -&gt; unit
  val <a href="#val-zeros">zeros</a> : t * int -&gt; unit
  val <a href="#val-data">data</a> : t * int * X64.value -&gt; unit
  val <a href="#val-align">align</a> : t * int * fill -&gt; unit
  val <a href="#val-finish">finish</a> : t * (fixup -&gt; bool) -&gt; result
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A buffer of code being built.

### <a name="type-fill"></a>`fill`

```sml
datatype fill = Nops | Zeros
```

How an alignment fills its gap: with NOP instructions (GNU as's
patterns, longest first), or with zero bytes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nops"></a>`Nops` |  |  |
| <a name="con-zeros"></a>`Zeros` |  |  |

### <a name="type-fixup"></a>`fixup`

```sml
type fixup = {offset : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int, branch : bool}
```

A fixup that [`finish`](#val-finish) leaves, at its final offset in the code. [`branch`](#val-branch)
tells that it is the target of a `call`, `jmp` or `jcc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fixup.offset"></a>`offset` | `int` |  |
| <a name="fld-fixup.kind"></a>`kind` | `X64.fixkind` |  |
| <a name="fld-fixup.referent"></a>`referent` | `X64.referent` |  |
| <a name="fld-fixup.addend"></a>`addend` | `IntInf.int` |  |
| <a name="fld-fixup.branch"></a>`branch` | `bool` |  |

### <a name="type-result"></a>`result`

```sml
type result = {code : Word8Vector.vector, fixups : fixup list, labelOffset : X64.label -> int option,
               align : int, short : int, long : int, passes : int}
```

What [`finish`](#val-finish) makes: the code, the fixups it left, the labels' offsets and its counts.

The fixups it did not resolve are by offset; a label never bound has
the offset `NONE`; [`align`](#val-align) is the largest alignment asked for; `short`
and `long` count the branches it made short and long, and `passes` the
passes it took to decide.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.code"></a>`code` | `Word8Vector.vector` |  |
| <a name="fld-result.fixups"></a>`fixups` | `fixup list` |  |
| <a name="fld-result.labeloffset"></a>`labelOffset` | `X64.label -> int option` |  |
| <a name="fld-result.align"></a>`align` | `int` |  |
| <a name="fld-result.short"></a>`short` | `int` |  |
| <a name="fld-result.long"></a>`long` | `int` |  |
| <a name="fld-result.passes"></a>`passes` | `int` |  |

### <a name="val-new"></a>`new`

```sml
val new : unit -> t
```

`new ()` is an empty buffer.

### <a name="val-clear"></a>`clear`

```sml
val clear : t -> unit
```

`clear b` empties `b` for other code, which is made in the arrays it
has. What [`finish`](#val-finish) gave before keeps its value.

### <a name="val-newlabel"></a>`newLabel`

```sml
val newLabel : t -> X64.label
```

`newLabel b` is a label of `b`, not yet bound to a place.

### <a name="val-bind"></a>`bind`

```sml
val bind : t * X64.label -> unit
```

`bind (b, l)` puts `l` at the end of `b`, where the next instruction or
datum goes. Raises [`X64.Encode`](../sig/X64.md#exn-encode) if `l` is bound already.

### <a name="val-here"></a>`here`

```sml
val here : t -> X64.label
```

`here b` is a new label bound at the end of `b`.

### <a name="val-external"></a>`external`

```sml
val external : t * X64.label -> unit
```

`external (b, l)` makes the references to `l` stay fixups and the jumps to it long.

A linker may move what `l` names: a weak symbol. `l` may still be
bound, and its offset is still known.

### <a name="val-emit"></a>`emit`

```sml
val emit : t * X64.instr -> unit
```

`emit (b, i)` appends the instruction `i`.

A `Lab` operand is resolved by [`finish`](#val-finish); a `jmp` or `jcc` to one stays
the long form here, which [`jump`](#val-jump) would shorten. Raises [`X64.Encode`](../sig/X64.md#exn-encode) if `i`
cannot be encoded or names a label not of `b`.

**Example** `let val b = X64Buffer.new () in X64Buffer.emit (b, X64.Ret); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wxC3] end`

### <a name="val-jump"></a>`jump`

```sml
val jump : t * X64.cond option * X64.value -> unit
```

`jump (b, c, v)` appends a `jmp` (`c = NONE`) or `jcc` to `v`, as short as reaches when `v` is a label.

To a label (`Lab`) it is the shortest form that reaches, as GNU as
decides: each starts short and only grows. To anything else it is the
near form.

**Example** `let val b = X64Buffer.new () val l = X64Buffer.newLabel b in X64Buffer.bind (b, l); X64Buffer.jump (b, NONE, X64.Lab {label = l, add = IntInf.fromInt 0}); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wxEB, 0wxFE] end`

## The commonest instructions, from numbers

What [`emit`](#val-emit) appends of these, made of no [`X64.instr`](../sig/X64.md#type-instr): an opcode is its
byte, or its two (`0x0FB6`); a width `w` is 8 for 64 bits and 0 for 32,
or for fewer where the opcode says so, its register then none of those
whose low byte needs a prefix (4 to 7). Each raises [`X64.Encode`](../sig/X64.md#exn-encode) for a
register that is not 0 to 15, a number that its field does not hold or
a label not of `b`.

### <a name="val-rr"></a>`rr`

```sml
val rr : t * int * int * int -> unit
```

`rr (b, opc, r, m)` appends the 64-bit instruction `opc` between the registers `r` and `m`, the ModRM's.

**Example** `let val b = X64Buffer.new () in X64Buffer.rr (b, 0x89, X64.rax, X64.r9); #code (X64Buffer.finish (b, fn _ => true)) = Word8Vector.fromList [0wx49, 0wx89, 0wxC1] end`

### <a name="val-rm"></a>`rm`

```sml
val rm : t * int * int * int * int * int -> unit
```

`rm (b, w, opc, r, base, k)` appends `opc` between `r`, a register or the opcode's extension, and the memory at `base + k`.

### <a name="val-mi8"></a>`mi8`

```sml
val mi8 : t * int * int * int * int * int * int -> unit
```

`mi8 (b, w, opc, ext, base, k, n)` appends `opc` of the memory at `base + k` and the number `n` in a byte.

### <a name="val-mi32"></a>`mi32`

```sml
val mi32 : t * int * int * int * int * int * int -> unit
```

`mi32 (b, w, opc, ext, base, k, n)` appends `opc` of the memory at `base + k` and the number `n` in 32 bits.

### <a name="val-ri"></a>`ri`

```sml
val ri : t * int * int * int -> unit
```

`ri (b, n, r, k)` appends the `n`th of the arithmetic operations (`add` 0, `or` 1, `and` 4, `sub` 5, `xor` 6, `cmp` 7\) of 64 bits, of the register `r` and the number `k`.

### <a name="val-shift"></a>`shift`

```sml
val shift : t * int * int * int -> unit
```

`shift (b, n, r, k)` appends the `n`th of the shifts (`ror` 1, `shl` 4, `shr` 5, `sar` 7\) of 64 bits, of the register `r` by `k`.

### <a name="val-movi"></a>`movi`

```sml
val movi : t * int * int -> unit
```

`movi (b, r, n)` appends the move of the 32 bits `n` into `r`, whose upper half becomes 0.

### <a name="val-rip"></a>`rip`

```sml
val rip : t * int * int * int * X64.referent -> unit
```

`rip (b, w, opc, r, to)` appends `opc` between `r`, a register or the opcode's extension, and the memory at `to`, by its distance.

### <a name="val-near"></a>`near`

```sml
val near : t * int * string -> unit
```

`near (b, opc, s)` appends the call (`0xE8`) or the jump (`0xE9`) to the symbol `s`.

### <a name="val-branch"></a>`branch`

```sml
val branch : t * int * X64.label -> unit
```

`branch (b, c, l)` is [`jump`](#val-jump) to the label `l`, on the condition of the code `c` ([`X64.condCode`](../sig/X64.md#val-condcode)) or, where that is \~1, always.

## Data and alignment

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : t * Word8Vector.vector -> unit
```

`bytes (b, v)` appends the bytes of `v` as data.

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : t * int -> unit
```

`zeros (b, n)` appends `n` zero bytes as data.

### <a name="val-data"></a>`data`

```sml
val data : t * int * X64.value -> unit
```

`data (b, n, v)` appends `v` in `n` bytes (1, 2, 4 or 8), little-endian.

A symbol or label leaves an absolute fixup (`ABS8` to `ABS64`). Raises
[`X64.Encode`](../sig/X64.md#exn-encode) if `n` is invalid, an integer datum is out of range, a symbol
carries a relocation modifier, or a label is not of `b`.

### <a name="val-align"></a>`align`

```sml
val align : t * int * fill -> unit
```

`align (b, n, f)` pads `b` to a multiple of `n` bytes, a power of two, filling the gap by `f`.

Like GNU as, a NOP fill right after data starts with a one-byte NOP.
Raises [`X64.Encode`](../sig/X64.md#exn-encode) unless `n` is a power of two.

### <a name="val-finish"></a>`finish`

```sml
val finish : t * (fixup -> bool) -> result
```

`finish (b, resolve)` lays the code out and returns it with the fixups it did not resolve.

It resolves the PC-relative fixups (`PC32`, `PLT32`, `PC8`) to labels
bound in `b`, not external, for which `resolve` holds. A jump to a label
that is unbound or external is long, its fixup `PLT32` with [`branch`](#val-branch)
set. Raises [`X64.Encode`](../sig/X64.md#exn-encode) if a resolved jump or PC-relative label reference
does not reach.

## See also

[`X64`](../sig/X64.md), `BYTE_BUF`

---

<sub>Generated by runedoc from lib/x64/x64\_buffer\_sig.sml; do not edit.</sub>
