# signature SPARSE_PRETTY

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_pretty\_sig.sml](../../../../lib/sparse/sparse_pretty_sig.sml) |

## Synopsis

```sml
signature SPARSE_PRETTY
structure SparsePretty :> SPARSE_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparsePretty`](../str/SparsePretty.md) | Pretty-printing and ASCII/Unicode visualization for sparse matrices, dynamically-typed sparse matrices, N-D sparse tensors, direct solver factorizations, and Krylov convergence traces via `lib/pretty`. | [lib/sparse/sparse\_pretty.sml](../../../../lib/sparse/sparse_pretty.sml) |

Pretty-printing and ASCII/Unicode visualization for sparse matrices,
dynamically-typed sparse matrices, N-D sparse tensors, direct solver
factorizations, and Krylov convergence traces via `lib/pretty`.

**Equivalents** SciPy `scipy.sparse` `spmatrix.__str__` / MATLAB `spy`;
[`TensorPretty`](../../tensor/str/TensorPretty.md).

## Interface

<pre>
signature SPARSE_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.threshold">threshold</a> : int,
    <a href="#fld-print_options.edgeitems">edgeItems</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int,
    <a href="#fld-print_options.spywidth">spyWidth</a> : int,
    <a href="#fld-print_options.spyheight">spyHeight</a> : int,
    <a href="#fld-print_options.showshape">showShape</a> : bool,
    <a href="#fld-print_options.showformat">showFormat</a> : bool,
    <a href="#fld-print_options.showdtype">showDtype</a> : bool,
    <a href="#fld-print_options.unicode">unicode</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-spydoc">spyDoc</a> : {<a href="#fld-spydoc.width">width</a> : int, <a href="#fld-spydoc.height">height</a> : int, <a href="#fld-spydoc.unicode">unicode</a> : bool} -&gt; 'a SparseMat.t -&gt; unit Pretty.doc
  val <a href="#val-spystring">spyString</a> : {<a href="#fld-spystring.width">width</a> : int, <a href="#fld-spystring.height">height</a> : int} -&gt; 'a SparseMat.t -&gt; string
  val <a href="#val-summarydoc">summaryDoc</a> : print_options -&gt; 'a SparseMat.t -&gt; unit Pretty.doc
  val <a href="#val-doc">doc</a> : print_options -&gt; 'a SparseMat.t -&gt; unit Pretty.doc
  val <a href="#val-docdyn">docDyn</a> : print_options -&gt; DynSparse.t -&gt; unit Pretty.doc
  val <a href="#val-doctensor">docTensor</a> : print_options -&gt; 'a SparseTensor.t -&gt; unit Pretty.doc
  val <a href="#val-factordoc">factorDoc</a> : {
    <a href="#fld-factordoc.name">name</a> : string,
    <a href="#fld-factordoc.rows">rows</a> : int,
    <a href="#fld-factordoc.cols">cols</a> : int,
    <a href="#fld-factordoc.nnza">nnzA</a> : int,
    <a href="#fld-factordoc.nnzl">nnzL</a> : int,
    <a href="#fld-factordoc.nnzu">nnzU</a> : int,
    <a href="#fld-factordoc.ordering">ordering</a> : string
  } -&gt; unit Pretty.doc
  val <a href="#val-convergencedoc">convergenceDoc</a> : {
    <a href="#fld-convergencedoc.solver">solver</a> : string,
    <a href="#fld-convergencedoc.converged">converged</a> : bool,
    <a href="#fld-convergencedoc.iterations">iterations</a> : int,
    <a href="#fld-convergencedoc.residualnorm">residualNorm</a> : real,
    <a href="#fld-convergencedoc.relativeresidual">relativeResidual</a> : real,
    <a href="#fld-convergencedoc.history">history</a> : real vector
  } -&gt; unit Pretty.doc
  val <a href="#val-tostring">toString</a> : 'a SparseMat.t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : print_options -&gt; 'a SparseMat.t -&gt; string
  val <a href="#val-dyntostring">dynToString</a> : DynSparse.t -&gt; string
  val <a href="#val-tensortostring">tensorToString</a> : 'a SparseTensor.t -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  threshold : int,
  edgeItems : int,
  lineWidth : int,
  spyWidth : int,
  spyHeight : int,
  showShape : bool,
  showFormat : bool,
  showDtype : bool,
  unicode : bool
}
```

Formatting options controlling numeric precision, summarization, spy grid, and metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` | Significant or fractional digits for floating-point values (`>= 0`). |
| <a name="fld-print_options.threshold"></a>`threshold` | `int` | Maximum stored entries displayed in full before summarizing with `...`. |
| <a name="fld-print_options.edgeitems"></a>`edgeItems` | `int` | Leading and trailing entry count displayed when `nnz > threshold`. |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` | Target layout width in columns. |
| <a name="fld-print_options.spywidth"></a>`spyWidth` | `int` | Default character width of spy grid displays. |
| <a name="fld-print_options.spyheight"></a>`spyHeight` | `int` | Default character height of spy grid displays. |
| <a name="fld-print_options.showshape"></a>`showShape` | `bool` | Whether to include `shape=(rows, cols)` metadata. |
| <a name="fld-print_options.showformat"></a>`showFormat` | `bool` | Whether to include storage format metadata (`CSR`, `CSC`, `COO`, ...). |
| <a name="fld-print_options.showdtype"></a>`showDtype` | `bool` | Whether to include scalar dtype name metadata. |
| <a name="fld-print_options.unicode"></a>`unicode` | `bool` | Whether to use Unicode box-drawing and block glyphs instead of ASCII. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default sparse display options (`precision = 4`, `threshold = 1000`, `edgeItems = 3`, `lineWidth = 80`).

### <a name="val-spydoc"></a>`spyDoc`

```sml
val spyDoc : {width : int, height : int, unicode : bool} -> 'a SparseMat.t -> unit Pretty.doc
```

`spyDoc {width, height, unicode} a` renders a binned sparsity pattern grid of `a` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spydoc.width"></a>`width` | `int` |  |
| <a name="fld-spydoc.height"></a>`height` | `int` |  |
| <a name="fld-spydoc.unicode"></a>`unicode` | `bool` |  |

### <a name="val-spystring"></a>`spyString`

```sml
val spyString : {width : int, height : int} -> 'a SparseMat.t -> string
```

`spyString {width, height} a` renders an ASCII sparsity pattern string for `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spystring.width"></a>`width` | `int` |  |
| <a name="fld-spystring.height"></a>`height` | `int` |  |

### <a name="val-summarydoc"></a>`summaryDoc`

```sml
val summaryDoc : print_options -> 'a SparseMat.t -> unit Pretty.doc
```

`summaryDoc opts a` renders a compact single-line metadata summary of `a` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-doc"></a>`doc`

```sml
val doc : print_options -> 'a SparseMat.t -> unit Pretty.doc
```

`doc opts a` formats sparse matrix `a` and its entries according to `opts`.

### <a name="val-docdyn"></a>`docDyn`

```sml
val docDyn : print_options -> DynSparse.t -> unit Pretty.doc
```

`docDyn opts dyn` formats dynamically-typed sparse matrix `dyn` according to `opts`.

### <a name="val-doctensor"></a>`docTensor`

```sml
val docTensor : print_options -> 'a SparseTensor.t -> unit Pretty.doc
```

`docTensor opts t` formats N-D sparse tensor `t` and its entries according to `opts`.

### <a name="val-factordoc"></a>`factorDoc`

```sml
val factorDoc : {
  name : string,
  rows : int,
  cols : int,
  nnzA : int,
  nnzL : int,
  nnzU : int,
  ordering : string
} -> unit Pretty.doc
```

`factorDoc info` formats a direct factorization fill-in and ordering summary table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factordoc.name"></a>`name` | `string` |  |
| <a name="fld-factordoc.rows"></a>`rows` | `int` |  |
| <a name="fld-factordoc.cols"></a>`cols` | `int` |  |
| <a name="fld-factordoc.nnza"></a>`nnzA` | `int` |  |
| <a name="fld-factordoc.nnzl"></a>`nnzL` | `int` |  |
| <a name="fld-factordoc.nnzu"></a>`nnzU` | `int` |  |
| <a name="fld-factordoc.ordering"></a>`ordering` | `string` |  |

### <a name="val-convergencedoc"></a>`convergenceDoc`

```sml
val convergenceDoc : {
  solver : string,
  converged : bool,
  iterations : int,
  residualNorm : real,
  relativeResidual : real,
  history : real vector
} -> unit Pretty.doc
```

`convergenceDoc info` formats a Krylov solver convergence summary and residual history trace.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convergencedoc.solver"></a>`solver` | `string` |  |
| <a name="fld-convergencedoc.converged"></a>`converged` | `bool` |  |
| <a name="fld-convergencedoc.iterations"></a>`iterations` | `int` |  |
| <a name="fld-convergencedoc.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-convergencedoc.relativeresidual"></a>`relativeResidual` | `real` |  |
| <a name="fld-convergencedoc.history"></a>`history` | `real vector` |  |

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a SparseMat.t -> string
```

`toString a` renders `a` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : print_options -> 'a SparseMat.t -> string
```

`toStringWith opts a` renders `a` to a string using `opts`.

### <a name="val-dyntostring"></a>`dynToString`

```sml
val dynToString : DynSparse.t -> string
```

`dynToString dyn` renders `dyn` to a string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tensortostring"></a>`tensorToString`

```sml
val tensorToString : 'a SparseTensor.t -> string
```

`tensorToString t` renders N-D sparse tensor `t` to a string using [`defaultOptions`](#val-defaultoptions).

---

<sub>Generated by runedoc from lib/sparse/sparse\_pretty\_sig.sml; do not edit.</sub>
