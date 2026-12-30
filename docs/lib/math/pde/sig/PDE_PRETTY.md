# signature PDE_PRETTY

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_pretty\_sig.sml](../../../../../lib/math/pde/pde_pretty_sig.sml) |

## Synopsis

```sml
signature PDE_PRETTY
structure PdePretty :> PDE_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdePretty`](../str/PdePretty.md) | Pretty-printing layout documents and summaries for `lib/math/pde`. | [lib/math/pde/pde\_pretty.sml](../../../../../lib/math/pde/pde_pretty.sml) |

Pretty-printing layout documents and summaries for `lib/math/pde`
1D MOL, hyperbolic, 2D ALUGR MOL, 2D/3D elliptic, 2D FEM, and Black-Scholes
PDE solutions using `lib/pretty`.

**Equivalents** [`DiffEqPretty`](../../diffeq/str/DiffEqPretty.md); [`SparsePretty`](../../../sparse/str/SparsePretty.md); [`TensorPretty`](../../../tensor/str/TensorPretty.md).

## Interface

<pre>
signature PDE_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-doc1dmol">doc1dMol</a> : print_options -&gt; Pde1dMol.solution -&gt; unit Pretty.doc
  val <a href="#val-dochyperbolic">docHyperbolic</a> : print_options -&gt; PdeHyperbolic.solution -&gt; unit Pretty.doc
  val <a href="#val-doc2dmol">doc2dMol</a> : print_options -&gt; Pde2dMol.solution -&gt; unit Pretty.doc
  val <a href="#val-docelliptic2d">docElliptic2d</a> : print_options -&gt; PdeElliptic.result_2d -&gt; unit Pretty.doc
  val <a href="#val-docelliptic3d">docElliptic3d</a> : print_options -&gt; PdeElliptic.result_3d -&gt; unit Pretty.doc
  val <a href="#val-docfem2d">docFem2d</a> : print_options -&gt; PdeFem2d.solution -&gt; unit Pretty.doc
  val <a href="#val-docblackscholes">docBlackScholes</a> : print_options -&gt; PdeBlackScholes.pde_result -&gt; unit Pretty.doc
  val <a href="#val-tostring1dmol">toString1dMol</a> : Pde1dMol.solution -&gt; string
  val <a href="#val-tostringhyperbolic">toStringHyperbolic</a> : PdeHyperbolic.solution -&gt; string
  val <a href="#val-tostring2dmol">toString2dMol</a> : Pde2dMol.solution -&gt; string
  val <a href="#val-tostringelliptic2d">toStringElliptic2d</a> : PdeElliptic.result_2d -&gt; string
  val <a href="#val-tostringelliptic3d">toStringElliptic3d</a> : PdeElliptic.result_3d -&gt; string
  val <a href="#val-tostringfem2d">toStringFem2d</a> : PdeFem2d.solution -&gt; string
  val <a href="#val-tostringblackscholes">toStringBlackScholes</a> : PdeBlackScholes.pde_result -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxItems : int,
  lineWidth : int
}
```

Formatting options controlling numeric precision, item truncation, and line width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` |  |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 6`, `maxItems = 6`, `lineWidth = 80`).

### <a name="val-doc1dmol"></a>`doc1dMol`

```sml
val doc1dMol : print_options -> Pde1dMol.solution -> unit Pretty.doc
```

`doc1dMol opts sol` builds a `unit Pretty.doc` summarizing 1D MOL solution `sol`.

### <a name="val-dochyperbolic"></a>`docHyperbolic`

```sml
val docHyperbolic : print_options -> PdeHyperbolic.solution -> unit Pretty.doc
```

`docHyperbolic opts sol` builds a `unit Pretty.doc` summarizing hyperbolic solution `sol`.

### <a name="val-doc2dmol"></a>`doc2dMol`

```sml
val doc2dMol : print_options -> Pde2dMol.solution -> unit Pretty.doc
```

`doc2dMol opts sol` builds a `unit Pretty.doc` summarizing 2D ALUGR MOL solution `sol`.

### <a name="val-docelliptic2d"></a>`docElliptic2d`

```sml
val docElliptic2d : print_options -> PdeElliptic.result_2d -> unit Pretty.doc
```

`docElliptic2d opts res` builds a `unit Pretty.doc` summarizing 2D elliptic result `res`.

### <a name="val-docelliptic3d"></a>`docElliptic3d`

```sml
val docElliptic3d : print_options -> PdeElliptic.result_3d -> unit Pretty.doc
```

`docElliptic3d opts res` builds a `unit Pretty.doc` summarizing 3D elliptic result `res`.

### <a name="val-docfem2d"></a>`docFem2d`

```sml
val docFem2d : print_options -> PdeFem2d.solution -> unit Pretty.doc
```

`docFem2d opts sol` builds a `unit Pretty.doc` summarizing 2D FEM solution `sol`.

### <a name="val-docblackscholes"></a>`docBlackScholes`

```sml
val docBlackScholes : print_options -> PdeBlackScholes.pde_result -> unit Pretty.doc
```

`docBlackScholes opts res` builds a `unit Pretty.doc` summarizing Black-Scholes PDE result `res`.

### <a name="val-tostring1dmol"></a>`toString1dMol`

```sml
val toString1dMol : Pde1dMol.solution -> string
```

`toString1dMol sol` renders 1D MOL solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringhyperbolic"></a>`toStringHyperbolic`

```sml
val toStringHyperbolic : PdeHyperbolic.solution -> string
```

`toStringHyperbolic sol` renders hyperbolic solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostring2dmol"></a>`toString2dMol`

```sml
val toString2dMol : Pde2dMol.solution -> string
```

`toString2dMol sol` renders 2D ALUGR MOL solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringelliptic2d"></a>`toStringElliptic2d`

```sml
val toStringElliptic2d : PdeElliptic.result_2d -> string
```

`toStringElliptic2d res` renders 2D elliptic result `res` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringelliptic3d"></a>`toStringElliptic3d`

```sml
val toStringElliptic3d : PdeElliptic.result_3d -> string
```

`toStringElliptic3d res` renders 3D elliptic result `res` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringfem2d"></a>`toStringFem2d`

```sml
val toStringFem2d : PdeFem2d.solution -> string
```

`toStringFem2d sol` renders 2D FEM solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringblackscholes"></a>`toStringBlackScholes`

```sml
val toStringBlackScholes : PdeBlackScholes.pde_result -> string
```

`toStringBlackScholes res` renders Black-Scholes PDE result `res` using [`defaultOptions`](#val-defaultoptions).

---

<sub>Generated by runedoc from lib/math/pde/pde\_pretty\_sig.sml; do not edit.</sub>
