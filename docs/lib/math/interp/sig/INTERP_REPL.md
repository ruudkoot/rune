# signature INTERP_REPL

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INTERP_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/interp\_repl\_sig.sml](../../../../../lib/math/interp/interp_repl_sig.sml) |

## Synopsis

```sml
signature INTERP_REPL
structure InterpRepl :> INTERP_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InterpRepl`](../str/InterpRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `lib/math/interp` values. | [lib/math/interp/interp\_repl.sml](../../../../../lib/math/interp/interp_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`Interp1d.t`](../sig/INTERP_1D.md#type-t), [`InterpGrid.t`](../sig/INTERP_GRID.md#type-t), [`InterpScattered.t`](../sig/INTERP_SCATTERED.md#type-t), [`BSplineFit.curve`](../sig/BSPLINE_FIT.md#type-curve),
[`BSplineFit.surface`](../sig/BSPLINE_FIT.md#type-surface), [`ChebFit.poly1d`](../sig/CHEB_FIT.md#type-poly1d), [`ChebFit.poly2d`](../sig/CHEB_FIT.md#type-poly2d),
[`RationalApprox.t`](../sig/RATIONAL_APPROX.md#type-t), and [`RationalApprox.complex_t`](../sig/RATIONAL_APPROX.md#type-complex_t).

When `lib/math/interp` is loaded in `rune-repl`, [`InterpRepl`](../str/InterpRepl.md) automatically
installs custom pretty-printers. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** [`TensorRepl`](../../../tensor/str/TensorRepl.md); `SparseRepl`.

## Interface

<pre>
signature INTERP_REPL =
sig
  val <a href="#val-setprintoptions">setPrintOptions</a> : InterpPretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; InterpPretty.print_options
  val <a href="#val-pretty1d">pretty1d</a> : int -&gt; unit -&gt; Interp1d.t -&gt; Compiler.pretty
  val <a href="#val-prettygrid">prettyGrid</a> : int -&gt; unit -&gt; InterpGrid.t -&gt; Compiler.pretty
  val <a href="#val-prettyscattered">prettyScattered</a> : int -&gt; unit -&gt; InterpScattered.t -&gt; Compiler.pretty
  val <a href="#val-prettycurve">prettyCurve</a> : int -&gt; unit -&gt; BSplineFit.curve -&gt; Compiler.pretty
  val <a href="#val-prettysurface">prettySurface</a> : int -&gt; unit -&gt; BSplineFit.surface -&gt; Compiler.pretty
  val <a href="#val-prettycheb1d">prettyCheb1d</a> : int -&gt; unit -&gt; ChebFit.poly1d -&gt; Compiler.pretty
  val <a href="#val-prettycheb2d">prettyCheb2d</a> : int -&gt; unit -&gt; ChebFit.poly2d -&gt; Compiler.pretty
  val <a href="#val-prettyrational">prettyRational</a> : int -&gt; unit -&gt; RationalApprox.t -&gt; Compiler.pretty
  val <a href="#val-prettyrationalcomplex">prettyRationalComplex</a> : int -&gt; unit -&gt; RationalApprox.complex_t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : InterpPretty.print_options -> unit
```

`setPrintOptions opts` updates the active REPL formatting options for `lib/math/interp`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> InterpPretty.print_options
```

`getPrintOptions ()` returns the active REPL formatting options for `lib/math/interp`.

### <a name="val-pretty1d"></a>`pretty1d`

```sml
val pretty1d : int -> unit -> Interp1d.t -> Compiler.pretty
```

`pretty1d depth args p` formats [`Interp1d.t`](../sig/INTERP_1D.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygrid"></a>`prettyGrid`

```sml
val prettyGrid : int -> unit -> InterpGrid.t -> Compiler.pretty
```

`prettyGrid depth args g` formats [`InterpGrid.t`](../sig/INTERP_GRID.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyscattered"></a>`prettyScattered`

```sml
val prettyScattered : int -> unit -> InterpScattered.t -> Compiler.pretty
```

`prettyScattered depth args s` formats [`InterpScattered.t`](../sig/INTERP_SCATTERED.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycurve"></a>`prettyCurve`

```sml
val prettyCurve : int -> unit -> BSplineFit.curve -> Compiler.pretty
```

`prettyCurve depth args c` formats [`BSplineFit.curve`](../sig/BSPLINE_FIT.md#type-curve) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysurface"></a>`prettySurface`

```sml
val prettySurface : int -> unit -> BSplineFit.surface -> Compiler.pretty
```

`prettySurface depth args s` formats [`BSplineFit.surface`](../sig/BSPLINE_FIT.md#type-surface) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycheb1d"></a>`prettyCheb1d`

```sml
val prettyCheb1d : int -> unit -> ChebFit.poly1d -> Compiler.pretty
```

`prettyCheb1d depth args p` formats [`ChebFit.poly1d`](../sig/CHEB_FIT.md#type-poly1d) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycheb2d"></a>`prettyCheb2d`

```sml
val prettyCheb2d : int -> unit -> ChebFit.poly2d -> Compiler.pretty
```

`prettyCheb2d depth args p` formats [`ChebFit.poly2d`](../sig/CHEB_FIT.md#type-poly2d) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrational"></a>`prettyRational`

```sml
val prettyRational : int -> unit -> RationalApprox.t -> Compiler.pretty
```

`prettyRational depth args r` formats [`RationalApprox.t`](../sig/RATIONAL_APPROX.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrationalcomplex"></a>`prettyRationalComplex`

```sml
val prettyRationalComplex : int -> unit -> RationalApprox.complex_t -> Compiler.pretty
```

`prettyRationalComplex depth args r` formats [`RationalApprox.complex_t`](../sig/RATIONAL_APPROX.md#type-complex_t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all nine `lib/math/interp` [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/math/interp/interp\_repl\_sig.sml; do not edit.</sub>
