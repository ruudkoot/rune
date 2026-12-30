# signature INTERP_PRETTY

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INTERP_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/interp\_pretty\_sig.sml](../../../../../lib/math/interp/interp_pretty_sig.sml) |

## Synopsis

```sml
signature INTERP_PRETTY
structure InterpPretty :> INTERP_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InterpPretty`](../str/InterpPretty.md) | Pretty-printing layout documents and summaries for `lib/math/interp`. | [lib/math/interp/interp\_pretty.sml](../../../../../lib/math/interp/interp_pretty.sml) |

Pretty-printing layout documents and summaries for `lib/math/interp`
interpolants, B-spline curves and surfaces, Chebyshev polynomials, Remez
certificates, and rational approximants using `lib/pretty`.

**Equivalents** [`TensorPretty`](../../../tensor/str/TensorPretty.md); `SparsePretty`.

## Interface

<pre>
signature INTERP_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-doc1d">doc1d</a> : print_options -&gt; Interp1d.t -&gt; unit Pretty.doc
  val <a href="#val-docgrid">docGrid</a> : print_options -&gt; InterpGrid.t -&gt; unit Pretty.doc
  val <a href="#val-docscattered">docScattered</a> : print_options -&gt; InterpScattered.t -&gt; unit Pretty.doc
  val <a href="#val-doccurve">docCurve</a> : print_options -&gt; BSplineFit.curve -&gt; unit Pretty.doc
  val <a href="#val-docsurface">docSurface</a> : print_options -&gt; BSplineFit.surface -&gt; unit Pretty.doc
  val <a href="#val-doccheb1d">docCheb1d</a> : print_options -&gt; ChebFit.poly1d -&gt; unit Pretty.doc
  val <a href="#val-doccheb2d">docCheb2d</a> : print_options -&gt; ChebFit.poly2d -&gt; unit Pretty.doc
  val <a href="#val-docremez">docRemez</a> : print_options -&gt; MinimaxFit.remez_result -&gt; unit Pretty.doc
  val <a href="#val-docrational">docRational</a> : print_options -&gt; RationalApprox.t -&gt; unit Pretty.doc
  val <a href="#val-docrationalcomplex">docRationalComplex</a> : print_options -&gt; RationalApprox.complex_t -&gt; unit Pretty.doc
  val <a href="#val-tostring1d">toString1d</a> : Interp1d.t -&gt; string
  val <a href="#val-tostringgrid">toStringGrid</a> : InterpGrid.t -&gt; string
  val <a href="#val-tostringscattered">toStringScattered</a> : InterpScattered.t -&gt; string
  val <a href="#val-tostringcurve">toStringCurve</a> : BSplineFit.curve -&gt; string
  val <a href="#val-tostringsurface">toStringSurface</a> : BSplineFit.surface -&gt; string
  val <a href="#val-tostringcheb1d">toStringCheb1d</a> : ChebFit.poly1d -&gt; string
  val <a href="#val-tostringcheb2d">toStringCheb2d</a> : ChebFit.poly2d -&gt; string
  val <a href="#val-tostringremez">toStringRemez</a> : MinimaxFit.remez_result -&gt; string
  val <a href="#val-tostringrational">toStringRational</a> : RationalApprox.t -&gt; string
  val <a href="#val-tostringrationalcomplex">toStringRationalComplex</a> : RationalApprox.complex_t -&gt; string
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

Default print options (`precision = 6`, `maxItems = 8`, `lineWidth = 80`).

### <a name="val-doc1d"></a>`doc1d`

```sml
val doc1d : print_options -> Interp1d.t -> unit Pretty.doc
```

`doc1d opts p` builds a `unit Pretty.doc` summarizing 1D interpolant `p`.

### <a name="val-docgrid"></a>`docGrid`

```sml
val docGrid : print_options -> InterpGrid.t -> unit Pretty.doc
```

`docGrid opts g` builds a `unit Pretty.doc` summarizing regular-grid interpolant `g`.

### <a name="val-docscattered"></a>`docScattered`

```sml
val docScattered : print_options -> InterpScattered.t -> unit Pretty.doc
```

`docScattered opts s` builds a `unit Pretty.doc` summarizing scattered interpolant `s`.

### <a name="val-doccurve"></a>`docCurve`

```sml
val docCurve : print_options -> BSplineFit.curve -> unit Pretty.doc
```

`docCurve opts c` builds a `unit Pretty.doc` summarizing 1D B-spline curve `c`.

### <a name="val-docsurface"></a>`docSurface`

```sml
val docSurface : print_options -> BSplineFit.surface -> unit Pretty.doc
```

`docSurface opts s` builds a `unit Pretty.doc` summarizing 2D B-spline surface `s`.

### <a name="val-doccheb1d"></a>`docCheb1d`

```sml
val docCheb1d : print_options -> ChebFit.poly1d -> unit Pretty.doc
```

`docCheb1d opts p` builds a `unit Pretty.doc` summarizing 1D Chebyshev series `p`.

### <a name="val-doccheb2d"></a>`docCheb2d`

```sml
val docCheb2d : print_options -> ChebFit.poly2d -> unit Pretty.doc
```

`docCheb2d opts p` builds a `unit Pretty.doc` summarizing 2D Chebyshev series `p`.

### <a name="val-docremez"></a>`docRemez`

```sml
val docRemez : print_options -> MinimaxFit.remez_result -> unit Pretty.doc
```

`docRemez opts r` builds a `unit Pretty.doc` summarizing Remez minimax certificate `r`.

### <a name="val-docrational"></a>`docRational`

```sml
val docRational : print_options -> RationalApprox.t -> unit Pretty.doc
```

`docRational opts r` builds a `unit Pretty.doc` summarizing real rational approximant `r`.

### <a name="val-docrationalcomplex"></a>`docRationalComplex`

```sml
val docRationalComplex : print_options -> RationalApprox.complex_t -> unit Pretty.doc
```

`docRationalComplex opts r` builds a `unit Pretty.doc` summarizing complex rational approximant `r`.

### <a name="val-tostring1d"></a>`toString1d`

```sml
val toString1d : Interp1d.t -> string
```

`toString1d p` renders `p` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringgrid"></a>`toStringGrid`

```sml
val toStringGrid : InterpGrid.t -> string
```

`toStringGrid g` renders `g` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringscattered"></a>`toStringScattered`

```sml
val toStringScattered : InterpScattered.t -> string
```

`toStringScattered s` renders `s` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringcurve"></a>`toStringCurve`

```sml
val toStringCurve : BSplineFit.curve -> string
```

`toStringCurve c` renders `c` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringsurface"></a>`toStringSurface`

```sml
val toStringSurface : BSplineFit.surface -> string
```

`toStringSurface s` renders `s` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringcheb1d"></a>`toStringCheb1d`

```sml
val toStringCheb1d : ChebFit.poly1d -> string
```

`toStringCheb1d p` renders `p` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringcheb2d"></a>`toStringCheb2d`

```sml
val toStringCheb2d : ChebFit.poly2d -> string
```

`toStringCheb2d p` renders `p` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringremez"></a>`toStringRemez`

```sml
val toStringRemez : MinimaxFit.remez_result -> string
```

`toStringRemez r` renders `r` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringrational"></a>`toStringRational`

```sml
val toStringRational : RationalApprox.t -> string
```

`toStringRational r` renders `r` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringrationalcomplex"></a>`toStringRationalComplex`

```sml
val toStringRationalComplex : RationalApprox.complex_t -> string
```

`toStringRationalComplex r` renders `r` using [`defaultOptions`](#val-defaultoptions).

---

<sub>Generated by runedoc from lib/math/interp/interp\_pretty\_sig.sml; do not edit.</sub>
