# signature SPARSE_PLOT

[Sparse Matrix &amp; Solver Visualizations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/sparse/plot/sparse\_plot\_sig.sml](../../../../lib/sparse/plot/sparse_plot_sig.sml) |

## Synopsis

```sml
signature SPARSE_PLOT
structure SparsePlot :> SPARSE_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparsePlot`](../str/SparsePlot.md) | Publication-grade sparse matrix and solver `Plot.figure` builders over `lib/plot` and `lib/viz`: sparsity spy plots, ordering fill-in comparisons, elimination trees, Krylov convergence traces, spectra, and AMG hierarchies. | [lib/sparse/plot/sparse\_plot.sml](../../../../lib/sparse/plot/sparse_plot.sml) |

Publication-grade sparse matrix and solver [`Plot.figure`](../../plot/sig/PLOT.md#type-figure) builders over
`lib/plot` and `lib/viz`: sparsity spy plots, ordering fill-in comparisons,
elimination trees, Krylov convergence traces, spectra, and AMG hierarchies.

**Equivalents** Matplotlib `pyplot.spy`; SciPy / PyAMG convergence and
elimination-tree diagnostic plots.

## Interface

<pre>
signature SPARSE_PLOT =
sig
  type <a href="#type-plot_opts">plot_opts</a> = {
    <a href="#fld-plot_opts.title">title</a> : string option,
    <a href="#fld-plot_opts.xlabel">xLabel</a> : string option,
    <a href="#fld-plot_opts.ylabel">yLabel</a> : string option,
    <a href="#fld-plot_opts.widthpt">widthPt</a> : real,
    <a href="#fld-plot_opts.heightpt">heightPt</a> : real,
    <a href="#fld-plot_opts.theme">theme</a> : SparsePlotTheme.t
  }
  val <a href="#val-defaultopts">defaultOpts</a> : plot_opts
  val <a href="#val-spyplot">spyPlot</a> : plot_opts -&gt; {<a href="#fld-spyplot.bins">bins</a> : int option} -&gt; 'a SparseMat.t -&gt; Plot.figure
  val <a href="#val-orderingcompareplot">orderingComparePlot</a> : plot_opts -&gt; {
    <a href="#fld-orderingcompareplot.orderings">orderings</a> : (string * SparseOrder.ordering) list,
    <a href="#fld-orderingcompareplot.showcholfill">showCholFill</a> : bool
  } -&gt; 'a SparseMat.t -&gt; Plot.figure
  val <a href="#val-eliminationtreeplot">eliminationTreePlot</a> : plot_opts -&gt; {
    <a href="#fld-eliminationtreeplot.parent">parent</a> : int vector,
    <a href="#fld-eliminationtreeplot.colcounts">colCounts</a> : int vector option
  } -&gt; Plot.figure
  val <a href="#val-krylovconvergenceplot">krylovConvergencePlot</a> : plot_opts -&gt; {
    <a href="#fld-krylovconvergenceplot.curves">curves</a> : {label : string, history : real vector} list
  } -&gt; Plot.figure
  val <a href="#val-spectrumplot">spectrumPlot</a> : plot_opts -&gt; {
    <a href="#fld-spectrumplot.eigenvalues">eigenvalues</a> : Tensor.c128 option,
    <a href="#fld-spectrumplot.singularvalues">singularValues</a> : Tensor.f64 option
  } -&gt; Plot.figure
  val <a href="#val-amghierarchyplot">amgHierarchyPlot</a> : plot_opts -&gt; 'a SparsePrecond.amg_hierarchy -&gt; Plot.figure
end
</pre>

### <a name="type-plot_opts"></a>`plot_opts`

```sml
type plot_opts = {
  title : string option,
  xLabel : string option,
  yLabel : string option,
  widthPt : real,
  heightPt : real,
  theme : SparsePlotTheme.t
}
```

Figure configuration options shared across all sparse diagnostic plot builders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plot_opts.title"></a>`title` | `string option` | Optional main figure or panel title. |
| <a name="fld-plot_opts.xlabel"></a>`xLabel` | `string option` | Optional horizontal axis label override. |
| <a name="fld-plot_opts.ylabel"></a>`yLabel` | `string option` | Optional vertical axis label override. |
| <a name="fld-plot_opts.widthpt"></a>`widthPt` | `real` | Nominal figure width in typographic points. |
| <a name="fld-plot_opts.heightpt"></a>`heightPt` | `real` | Nominal figure height in typographic points. |
| <a name="fld-plot_opts.theme"></a>`theme` | `SparsePlotTheme.t` | Visual theme controlling palette, colormap, and typography. |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : plot_opts
```

Default sparse plot options (`widthPt = 432.0`, `heightPt = 288.0`, [`SparsePlotTheme.publication`](../sig/SPARSE_PLOT_THEME.md#val-publication)).

### <a name="val-spyplot"></a>`spyPlot`

```sml
val spyPlot : plot_opts -> {bins : int option} -> 'a SparseMat.t -> Plot.figure
```

`spyPlot opts {bins} a` builds a sparsity pattern figure for `a`.

Uses direct scatter markers when `bins = NONE`, `max(rows a, cols a) <= 2000`,
and `nnz a <= 50000`, and a density-binned heatmap otherwise.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spyplot.bins"></a>`bins` | `int option` |  |

### <a name="val-orderingcompareplot"></a>`orderingComparePlot`

```sml
val orderingComparePlot : plot_opts -> {
  orderings : (string * SparseOrder.ordering) list,
  showCholFill : bool
} -> 'a SparseMat.t -> Plot.figure
```

`orderingComparePlot opts {orderings, showCholFill} a` compares reordered sparsity patterns side-by-side.

Annotates each panel with `nnz` and, when `showCholFill = true` on a square matrix,
symbolic Cholesky factor fill counts from [`SparseOrder.symbolicCholesky`](../../sparse/sig/SPARSE_ORDER.md#val-symboliccholesky).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orderingcompareplot.orderings"></a>`orderings` | `(string * SparseOrder.ordering) list` |  |
| <a name="fld-orderingcompareplot.showcholfill"></a>`showCholFill` | `bool` |  |

### <a name="val-eliminationtreeplot"></a>`eliminationTreePlot`

```sml
val eliminationTreePlot : plot_opts -> {
  parent : int vector,
  colCounts : int vector option
} -> Plot.figure
```

`eliminationTreePlot opts {parent, colCounts}` plots an elimination forest and optional column counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eliminationtreeplot.parent"></a>`parent` | `int vector` |  |
| <a name="fld-eliminationtreeplot.colcounts"></a>`colCounts` | `int vector option` |  |

### <a name="val-krylovconvergenceplot"></a>`krylovConvergencePlot`

```sml
val krylovConvergencePlot : plot_opts -> {
  curves : {label : string, history : real vector} list
} -> Plot.figure
```

`krylovConvergencePlot opts {curves}` plots semilogy residual convergence traces across solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-krylovconvergenceplot.curves"></a>`curves` | `{label : string, history : real vector} list` |  |

### <a name="val-spectrumplot"></a>`spectrumPlot`

```sml
val spectrumPlot : plot_opts -> {
  eigenvalues : Tensor.c128 option,
  singularValues : Tensor.f64 option
} -> Plot.figure
```

`spectrumPlot opts {eigenvalues, singularValues}` plots complex eigenvalues and/or a singular-value scree curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectrumplot.eigenvalues"></a>`eigenvalues` | `Tensor.c128 option` |  |
| <a name="fld-spectrumplot.singularvalues"></a>`singularValues` | `Tensor.f64 option` |  |

### <a name="val-amghierarchyplot"></a>`amgHierarchyPlot`

```sml
val amgHierarchyPlot : plot_opts -> 'a SparsePrecond.amg_hierarchy -> Plot.figure
```

`amgHierarchyPlot opts h` plots per-level unknowns and matrix nonzeros across AMG hierarchy `h`.

---

<sub>Generated by runedoc from lib/sparse/plot/sparse\_plot\_sig.sml; do not edit.</sub>
