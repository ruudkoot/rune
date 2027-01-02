# signature A64_BUFFER

[AArch64](../README.md) &rsaquo; Compiler and languages &rsaquo; **A64_BUFFER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/aarch64/a64\_buffer\_sig.sml](../../../../lib/aarch64/a64_buffer_sig.sml) |

## Synopsis

```sml
signature A64_BUFFER
structure A64Buffer :> A64_BUFFER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`A64Buffer`](../str/A64Buffer.md) | The code buffer (a64\_buffer\_sig.sml): words in an array of bytes that doubles when it fills, and beside them the references to labels, each at its word. An instruction has one size, so where the code is short enough for every reference to reach -- nearly every function's -- [`finish`](#val-finish) writes them where they are. Else the references grow, in order and only ever, until each reaches, and the code is copied out with their longer forms in place. Offsets within one buffer are ints. | [lib/aarch64/a64\_buffer.sml](../../../../lib/aarch64/a64_buffer.sml) |

A buffer of AArch64 code with labels: instructions and data go in; out
comes the code with its label references resolved, each branch that does
not reach its label made one that does, and the fixups left for a linker
(docs/plans/performance/ir-and-optimization.md, M21).

## Interface

<pre>
signature A64_BUFFER =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-result">result</a> = {<a href="#fld-result.code">code</a> : Word8Vector.vector, <a href="#fld-result.fixups">fixups</a> : A64.fixup list, <a href="#fld-result.labeloffset">labelOffset</a> : A64.label -&gt; int option,
                 <a href="#fld-result.grown">grown</a> : int, <a href="#fld-result.passes">passes</a> : int}
  val <a href="#val-new">new</a> : unit -&gt; t
  val <a href="#val-clear">clear</a> : t -&gt; unit
  val <a href="#val-newlabel">newLabel</a> : t -&gt; A64.label
  val <a href="#val-bind">bind</a> : t * A64.label -&gt; unit
  val <a href="#val-here">here</a> : t -&gt; A64.label
  val <a href="#val-emit">emit</a> : t * A64.instr -&gt; unit
  val <a href="#val-last">last</a> : t -&gt; Word32.word option
  val <a href="#val-drop">drop</a> : t -&gt; unit
  val <a href="#val-bytes">bytes</a> : t * Word8Vector.vector -&gt; unit
  val <a href="#val-data">data</a> : t * A64.fixkind * A64.referent * int -&gt; unit
  val <a href="#val-finish">finish</a> : t -&gt; result
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A buffer of code being built.

### <a name="type-result"></a>`result`

```sml
type result = {code : Word8Vector.vector, fixups : A64.fixup list, labelOffset : A64.label -> int option,
               grown : int, passes : int}
```

What [`finish`](#val-finish) makes: the code, the fixups it left by offset, the labels' offsets and its counts.

A label never bound has the offset `NONE`. `grown` counts the
instructions made longer to reach their labels, and `passes` the
passes it took to find them, 0 where every one reaches as it is.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.code"></a>`code` | `Word8Vector.vector` |  |
| <a name="fld-result.fixups"></a>`fixups` | `A64.fixup list` |  |
| <a name="fld-result.labeloffset"></a>`labelOffset` | `A64.label -> int option` |  |
| <a name="fld-result.grown"></a>`grown` | `int` |  |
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
val newLabel : t -> A64.label
```

`newLabel b` is a label of `b`, not yet bound to a place.

### <a name="val-bind"></a>`bind`

```sml
val bind : t * A64.label -> unit
```

`bind (b, l)` puts `l` at the end of `b`, where the next instruction or
datum goes. Raises [`A64.Encode`](../sig/A64.md#exn-encode) if `l` is bound already.

### <a name="val-here"></a>`here`

```sml
val here : t -> A64.label
```

`here b` is a new label bound at the end of `b`.

### <a name="val-emit"></a>`emit`

```sml
val emit : t * A64.instr -> unit
```

`emit (b, i)` appends the instruction `i`.

A label it names is resolved by [`finish`](#val-finish) when the relocation is purely
relative to the buffer (`b`, `bl`, conditional branches, literal loads,
and `adr`); page-relative `adrp` references to labels are left as fixups
for a linker. Where a label is out of its reach, [`finish`](#val-finish) puts another
form in its place: for a conditional branch (1 MB either way; 32 KB for
one on a bit) the opposite one over a `b` (or `b` directly for
[`A64.Bcond`](../sig/A64.md#con-bcond) with [`A64.AL`](../sig/A64.md#con-al)), and for an `adr` (1 MB) the distance made in
`x16` and added (or shifted additions for `x16`, and `nop` for `xzr`),
so a function's code that names a label by an `adr` keeps nothing in
`x16` there. A `b` or a `bl` reaches 128 MB.

**Example** `let val b = A64Buffer.new () val l = A64Buffer.here b in A64Buffer.emit (b, A64.B (A64.Lab {label = l, add = 0})); #code (A64Buffer.finish b) = Word8Vector.fromList [0wx00, 0wx00, 0wx00, 0wx14] end`

### <a name="val-last"></a>`last`

```sml
val last : t -> Word32.word option
```

`last b` is the word of the instruction that ends `b`, where what is put after it may take its place.

`NONE` where a label is bound at the end or the instruction names a
symbol or a label, and after data.

### <a name="val-drop"></a>`drop`

```sml
val drop : t -> unit
```

`drop b` takes away the instruction that `last b` gave; raises [`A64.Encode`](../sig/A64.md#exn-encode) where that is `NONE`.

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : t * Word8Vector.vector -> unit
```

`bytes (b, v)` appends the bytes of `v` as data, and zeros to a multiple of four bytes.

### <a name="val-data"></a>`data`

```sml
val data : t * A64.fixkind * A64.referent * int -> unit
```

`data (b, k, r, add)` appends a datum of the kind `k`, `ABS64`, `ABS32`, `PREL64` or `PREL32`, that holds `r + add` or its distance from there.

One of 32 bits relative to a label is resolved by [`finish`](#val-finish).

### <a name="val-finish"></a>`finish`

```sml
val finish : t -> result
```

`finish b` lays the code out and returns it with the fixups it did not resolve: those to symbols and to labels never bound.

## See also

[`A64`](../sig/A64.md), `X64_BUFFER`

---

<sub>Generated by runedoc from lib/aarch64/a64\_buffer\_sig.sml; do not edit.</sub>
