# signature PDE_REPL

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_repl\_sig.sml](../../../../../lib/math/pde/pde_repl_sig.sml) |

## Synopsis

```sml
signature PDE_REPL
structure PdeRepl :> PDE_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdeRepl`](../str/PdeRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `lib/math/pde` values. | [lib/math/pde/pde\_repl.sml](../../../../../lib/math/pde/pde_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`Pde1dMol.solution`](../sig/PDE_1D_MOL.md#type-solution), [`PdeHyperbolic.solution`](../sig/PDE_HYPERBOLIC.md#type-solution), [`Pde2dMol.solution`](../sig/PDE_2D_MOL.md#type-solution),
[`PdeElliptic.result_2d`](../sig/PDE_ELLIPTIC.md#type-result_2d), [`PdeElliptic.result_3d`](../sig/PDE_ELLIPTIC.md#type-result_3d), [`PdeFem2d.solution`](../sig/PDE_FEM_2D.md#type-solution),
and [`PdeBlackScholes.pde_result`](../sig/PDE_BLACK_SCHOLES.md#type-pde_result).

When `lib/math/pde` is loaded in `rune-repl`, [`PdeRepl`](../str/PdeRepl.md) automatically
installs custom pretty-printers. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** [`DiffEqRepl`](../../diffeq/str/DiffEqRepl.md); [`SparseRepl`](../../../sparse/str/SparseRepl.md); [`TensorRepl`](../../../tensor/str/TensorRepl.md).

## Interface

<pre>
signature PDE_REPL =
sig
  val <a href="#val-setprintoptions">setPrintOptions</a> : PdePretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; PdePretty.print_options
  val <a href="#val-pretty1dmol">pretty1dMol</a> : int -&gt; unit -&gt; Pde1dMol.solution -&gt; Compiler.pretty
  val <a href="#val-prettyhyperbolic">prettyHyperbolic</a> : int -&gt; unit -&gt; PdeHyperbolic.solution -&gt; Compiler.pretty
  val <a href="#val-pretty2dmol">pretty2dMol</a> : int -&gt; unit -&gt; Pde2dMol.solution -&gt; Compiler.pretty
  val <a href="#val-prettyelliptic2d">prettyElliptic2d</a> : int -&gt; unit -&gt; PdeElliptic.result_2d -&gt; Compiler.pretty
  val <a href="#val-prettyelliptic3d">prettyElliptic3d</a> : int -&gt; unit -&gt; PdeElliptic.result_3d -&gt; Compiler.pretty
  val <a href="#val-prettyfem2d">prettyFem2d</a> : int -&gt; unit -&gt; PdeFem2d.solution -&gt; Compiler.pretty
  val <a href="#val-prettyblackscholes">prettyBlackScholes</a> : int -&gt; unit -&gt; PdeBlackScholes.pde_result -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : PdePretty.print_options -> unit
```

`setPrintOptions opts` updates the active REPL formatting options for `lib/math/pde`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> PdePretty.print_options
```

`getPrintOptions ()` returns the active REPL formatting options for `lib/math/pde`.

### <a name="val-pretty1dmol"></a>`pretty1dMol`

```sml
val pretty1dMol : int -> unit -> Pde1dMol.solution -> Compiler.pretty
```

`pretty1dMol depth args sol` formats [`Pde1dMol.solution`](../sig/PDE_1D_MOL.md#type-solution) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyhyperbolic"></a>`prettyHyperbolic`

```sml
val prettyHyperbolic : int -> unit -> PdeHyperbolic.solution -> Compiler.pretty
```

`prettyHyperbolic depth args sol` formats [`PdeHyperbolic.solution`](../sig/PDE_HYPERBOLIC.md#type-solution) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-pretty2dmol"></a>`pretty2dMol`

```sml
val pretty2dMol : int -> unit -> Pde2dMol.solution -> Compiler.pretty
```

`pretty2dMol depth args sol` formats [`Pde2dMol.solution`](../sig/PDE_2D_MOL.md#type-solution) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyelliptic2d"></a>`prettyElliptic2d`

```sml
val prettyElliptic2d : int -> unit -> PdeElliptic.result_2d -> Compiler.pretty
```

`prettyElliptic2d depth args res` formats [`PdeElliptic.result_2d`](../sig/PDE_ELLIPTIC.md#type-result_2d) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyelliptic3d"></a>`prettyElliptic3d`

```sml
val prettyElliptic3d : int -> unit -> PdeElliptic.result_3d -> Compiler.pretty
```

`prettyElliptic3d depth args res` formats [`PdeElliptic.result_3d`](../sig/PDE_ELLIPTIC.md#type-result_3d) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfem2d"></a>`prettyFem2d`

```sml
val prettyFem2d : int -> unit -> PdeFem2d.solution -> Compiler.pretty
```

`prettyFem2d depth args sol` formats [`PdeFem2d.solution`](../sig/PDE_FEM_2D.md#type-solution) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyblackscholes"></a>`prettyBlackScholes`

```sml
val prettyBlackScholes : int -> unit -> PdeBlackScholes.pde_result -> Compiler.pretty
```

`prettyBlackScholes depth args res` formats [`PdeBlackScholes.pde_result`](../sig/PDE_BLACK_SCHOLES.md#type-pde_result) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all seven `lib/math/pde` [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/math/pde/pde\_repl\_sig.sml; do not edit.</sub>
