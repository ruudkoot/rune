# signature UNITS_REPL

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNITS_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/units/units\_repl\_sig.sml](../../../../lib/units/units_repl_sig.sml) |

## Synopsis

```sml
signature UNITS_REPL
structure UnitsRepl :> UNITS_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitsRepl`](../str/UnitsRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`Dimension.t`](../sig/DIMENSION.md#type-t), [`Unit.t`](../sig/UNIT.md#type-t), [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t), [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point), [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t), [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t), and [`QuantityVec.t`](../sig/QUANTITY_VEC.md#type-t), activated upon `rune-repl --library units` or `:load units`. | [lib/units/units\_repl.sml](../../../../lib/units/units_repl.sml) |

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`Dimension.t`](../sig/DIMENSION.md#type-t), [`Unit.t`](../sig/UNIT.md#type-t), [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t), [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point),
[`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t), [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t), and [`QuantityVec.t`](../sig/QUANTITY_VEC.md#type-t), activated
upon `rune-repl --library units` or `:load units`.

**Equivalents** `Pint` / `Astropy Units` / Julia `Unitful.jl` REPL display.

## Interface

<pre>
signature UNITS_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.maxvecpreview">maxVecPreview</a> : int,
    <a href="#fld-print_options.sigdigits">sigDigits</a> : int option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-maxvecpreview">maxVecPreview</a> : int ref
  val <a href="#val-sigdigits">sigDigits</a> : int option ref
  val <a href="#val-prettydim">prettyDim</a> : Dimension.t -&gt; unit Pretty.doc
  val <a href="#val-prettyunit">prettyUnit</a> : Unit.t -&gt; unit Pretty.doc
  val <a href="#val-prettyqty">prettyQty</a> : Quantity.t -&gt; unit Pretty.doc
  val <a href="#val-prettypoint">prettyPoint</a> : Quantity.point -&gt; unit Pretty.doc
  val <a href="#val-prettyexact">prettyExact</a> : ExactQuantity.t -&gt; unit Pretty.doc
  val <a href="#val-prettyuncertain">prettyUncertain</a> : UncertainQuantity.t -&gt; unit Pretty.doc
  val <a href="#val-prettyvec">prettyVec</a> : QuantityVec.t -&gt; unit Pretty.doc
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  ascii : bool,
  maxVecPreview : int,
  sigDigits : int option
}
```

Display options controlling ASCII vs UTF-8 output, vector preview count, and significant digits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-print_options.maxvecpreview"></a>`maxVecPreview` | `int` |  |
| <a name="fld-print_options.sigdigits"></a>`sigDigits` | `int option` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`ascii = false`, `maxVecPreview = 8`, `sigDigits = NONE`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL units print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and legacy refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the synchronized active print options.

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII unit formatting instead of UTF-8 symbols (default `false`).

### <a name="val-maxvecpreview"></a>`maxVecPreview`

```sml
val maxVecPreview : int ref
```

Maximum vector elements previewed in REPL output for [`QuantityVec.t`](../sig/QUANTITY_VEC.md#type-t) (default `8`).

### <a name="val-sigdigits"></a>`sigDigits`

```sml
val sigDigits : int option ref
```

Optional significant digits for REPL quantity display (`NONE` uses round-trip formatting).

### <a name="val-prettydim"></a>`prettyDim`

```sml
val prettyDim : Dimension.t -> unit Pretty.doc
```

`prettyDim d` formats `d` as a `unit Pretty.doc` using `!ascii`.

### <a name="val-prettyunit"></a>`prettyUnit`

```sml
val prettyUnit : Unit.t -> unit Pretty.doc
```

`prettyUnit u` formats `u` as a `unit Pretty.doc` using `!ascii`.

### <a name="val-prettyqty"></a>`prettyQty`

```sml
val prettyQty : Quantity.t -> unit Pretty.doc
```

`prettyQty q` formats `q` as a `unit Pretty.doc` using `!ascii` and `!sigDigits`.

### <a name="val-prettypoint"></a>`prettyPoint`

```sml
val prettyPoint : Quantity.point -> unit Pretty.doc
```

`prettyPoint p` formats affine point `p` as a `unit Pretty.doc`.

### <a name="val-prettyexact"></a>`prettyExact`

```sml
val prettyExact : ExactQuantity.t -> unit Pretty.doc
```

`prettyExact q` formats exact rational quantity `q` as a `unit Pretty.doc`.

### <a name="val-prettyuncertain"></a>`prettyUncertain`

```sml
val prettyUncertain : UncertainQuantity.t -> unit Pretty.doc
```

`prettyUncertain q` formats uncertain quantity `q` as a `unit Pretty.doc`.

### <a name="val-prettyvec"></a>`prettyVec`

```sml
val prettyVec : QuantityVec.t -> unit Pretty.doc
```

`prettyVec v` formats [`QuantityVec.t`](../sig/QUANTITY_VEC.md#type-t) summary and preview as a `unit Pretty.doc`.

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for core `lib/units` types; zero-cost no-op outside the REPL.

---

<sub>Generated by runedoc from lib/units/units\_repl\_sig.sml; do not edit.</sub>
