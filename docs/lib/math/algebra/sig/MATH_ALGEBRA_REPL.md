# signature MATH_ALGEBRA_REPL

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_ALGEBRA_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_algebra\_repl\_sig.sml](../../../../../lib/math/algebra/math_algebra_repl_sig.sml) |

## Synopsis

```sml
signature MATH_ALGEBRA_REPL
structure MathAlgebraRepl :> MATH_ALGEBRA_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathAlgebraRepl`](../str/MathAlgebraRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Zn.ring`](../sig/ZN.md#type-ring), [`Zn.elem`](../sig/ZN.md#type-elem), [`FiniteField.field`](../sig/FINITE_FIELD_MOD.md#type-field), and [`FiniteField.elt`](../sig/FINITE_FIELD_MOD.md#type-elt). | [lib/math/algebra/math\_algebra\_repl.sml](../../../../../lib/math/algebra/math_algebra_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`Zn.ring`](../sig/ZN.md#type-ring), [`Zn.elem`](../sig/ZN.md#type-elem), [`FiniteField.field`](../sig/FINITE_FIELD_MOD.md#type-field), and [`FiniteField.elt`](../sig/FINITE_FIELD_MOD.md#type-elt).

When `lib/math/algebra` is loaded in `rune-repl` via `--library math/algebra`
or `:load math/algebra`, [`MathAlgebraRepl`](../str/MathAlgebraRepl.md) automatically installs custom
pretty-printers for modular integer rings and finite fields. In batch programs
compiled by `rune`, printer registration is a zero-cost no-op.

**Equivalents** PARI/GP `t_INTMOD` / `t_FFELT` output; SageMath `IntegerMod`
and [`FiniteField`](../str/FiniteField.md) display.

## Interface

<pre>
signature MATH_ALGEBRA_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.varname">varName</a> : string,
    <a href="#fld-print_options.showmodwrapper">showModWrapper</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettyznring">prettyZnRing</a> : int -&gt; unit -&gt; Zn.ring -&gt; Compiler.pretty
  val <a href="#val-prettyznelem">prettyZnElem</a> : int -&gt; unit -&gt; Zn.elem -&gt; Compiler.pretty
  val <a href="#val-prettyfinitefield">prettyFiniteField</a> : int -&gt; unit -&gt; FiniteField.field -&gt; Compiler.pretty
  val <a href="#val-prettyfinitefieldelt">prettyFiniteFieldElt</a> : int -&gt; unit -&gt; FiniteField.elt -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  varName : string,
  showModWrapper : bool
}
```

Formatting options controlling REPL display of [`Zn`](../str/Zn.md) and [`FiniteField`](../str/FiniteField.md) values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.varname"></a>`varName` | `string` | Generator variable name for [`FiniteField.elt`](../sig/FINITE_FIELD_MOD.md#type-elt) polynomials (default `"a"`). |
| <a name="fld-print_options.showmodwrapper"></a>`showModWrapper` | `bool` | When `true`, format [`Zn.elem`](../sig/ZN.md#type-elem) as `Mod(k)` instead of bare `k`. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default algebra REPL print options (`varName = "a"`, `showModWrapper = false`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL algebra print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettyznring"></a>`prettyZnRing`

```sml
val prettyZnRing : int -> unit -> Zn.ring -> Compiler.pretty
```

`prettyZnRing depth args r` formats [`Zn.ring`](../sig/ZN.md#type-ring) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyznelem"></a>`prettyZnElem`

```sml
val prettyZnElem : int -> unit -> Zn.elem -> Compiler.pretty
```

`prettyZnElem depth args x` formats [`Zn.elem`](../sig/ZN.md#type-elem) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfinitefield"></a>`prettyFiniteField`

```sml
val prettyFiniteField : int -> unit -> FiniteField.field -> Compiler.pretty
```

`prettyFiniteField depth args f` formats [`FiniteField.field`](../sig/FINITE_FIELD_MOD.md#type-field) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfinitefieldelt"></a>`prettyFiniteFieldElt`

```sml
val prettyFiniteFieldElt : int -> unit -> FiniteField.elt -> Compiler.pretty
```

`prettyFiniteFieldElt depth args x` formats [`FiniteField.elt`](../sig/FINITE_FIELD_MOD.md#type-elt) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for `lib/math/algebra`.

---

<sub>Generated by runedoc from lib/math/algebra/math\_algebra\_repl\_sig.sml; do not edit.</sub>
