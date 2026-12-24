# signature SPARSE_ORDER

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_ORDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_order\_sig.sml](../../../../lib/sparse/sparse_order_sig.sml) |

## Synopsis

```sml
signature SPARSE_ORDER
structure SparseOrder :> SPARSE_ORDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseOrder`](../str/SparseOrder.md) | Fill-reducing matrix orderings (AMD, COLAMD, RCM, multilevel Nested Dissection), Dulmage-Mendelsohn BTF decomposition, MC64/Ruiz equilibration, and Davis symbolic elimination-tree analysis ([`etree`](#val-etree), [`postorder`](#val-postorder), [`colCounts`](#val-colcounts), [`rowCounts`](#val-rowcounts), [`reach`](#val-reach), [`symbolicCholesky`](#val-symboliccholesky), [`symbolicQr`](#val-symbolicqr)). | [lib/sparse/sparse\_order.sml](../../../../lib/sparse/sparse_order.sml) |

Fill-reducing matrix orderings (AMD, COLAMD, RCM, multilevel Nested
Dissection), Dulmage-Mendelsohn BTF decomposition, MC64/Ruiz equilibration,
and Davis symbolic elimination-tree analysis ([`etree`](#val-etree), [`postorder`](#val-postorder),
[`colCounts`](#val-colcounts), [`rowCounts`](#val-rowcounts), [`reach`](#val-reach), [`symbolicCholesky`](#val-symboliccholesky), [`symbolicQr`](#val-symbolicqr)).

External equivalents: SuiteSparse `AMD`, `COLAMD`, `CSparse` (`cs_amd`,
`cs_dmperm`, `cs_etree`, `cs_post`, `cs_counts`, `cs_reach`), `METIS`,
HSL `MC64`, SciPy scipy.sparse.csgraph (`reverse_cuthill_mckee`,
`maximum_bipartite_matching`), R `Matrix::amd`, `Matrix::colamd`, `Matrix::dmperm`.

## Contents

[Fill-Reducing Orderings](#fill-reducing-orderings) &middot;
[Dulmage-Mendelsohn &amp; Equilibration](#dulmage-mendelsohn--equilibration) &middot;
[Elimination Trees, Counts, Reach &amp; Symbolic Analysis](#elimination-trees-counts-reach--symbolic-analysis) &middot;
[Structural Metrics &amp; Permutation Utilities](#structural-metrics--permutation-utilities)

## Interface

<pre>
signature SPARSE_ORDER =
sig
  datatype <a href="#type-ordering">ordering</a> =
      <a href="#con-natural">Natural</a>
    | <a href="#con-rcm">Rcm</a>
    | <a href="#con-amd">Amd</a>
    | <a href="#con-colamd">Colamd</a>
    | <a href="#con-nesteddissection">NestedDissection</a>
    | <a href="#con-userperm">UserPerm</a> of int vector
  val <a href="#val-amdorder">amdOrder</a> : 'a SparseMat.t -&gt; int vector
  val <a href="#val-colamdorder">colamdOrder</a> : 'a SparseMat.t -&gt; int vector
  val <a href="#val-rcmorder">rcmOrder</a> : 'a SparseMat.t -&gt; int vector
  val <a href="#val-ndorder">ndOrder</a> : 'a SparseMat.t -&gt; int vector
  val <a href="#val-computeorder">computeOrder</a> : ordering -&gt; 'a SparseMat.t -&gt; int vector
  val <a href="#val-dmperm">dmperm</a> : 'a SparseMat.t -&gt; {
    <a href="#fld-dmperm.rowperm">rowPerm</a> : int vector,
    <a href="#fld-dmperm.colperm">colPerm</a> : int vector,
    <a href="#fld-dmperm.rowblocks">rowBlocks</a> : int vector,
    <a href="#fld-dmperm.colblocks">colBlocks</a> : int vector,
    <a href="#fld-dmperm.coarserow">coarseRow</a> : int vector,
    <a href="#fld-dmperm.coarsecol">coarseCol</a> : int vector,
    <a href="#fld-dmperm.structuralrank">structuralRank</a> : int
  }
  val <a href="#val-equilibrateruiz">equilibrateRuiz</a> : {<a href="#fld-equilibrateruiz.maxsweeps">maxSweeps</a> : int, <a href="#fld-equilibrateruiz.tol">tol</a> : real, <a href="#fld-equilibrateruiz.symmetric">symmetric</a> : bool} -&gt; 'a SparseMat.t -&gt; {
    rowScale : Tensor.f64,
    colScale : Tensor.f64,
    scaled : 'a SparseMat.t
  }
  val <a href="#val-equilibratemc64">equilibrateMc64</a> : 'a SparseMat.t -&gt; {
    <a href="#fld-equilibratemc64.rowscale">rowScale</a> : Tensor.f64,
    <a href="#fld-equilibratemc64.colscale">colScale</a> : Tensor.f64,
    <a href="#fld-equilibratemc64.colperm">colPerm</a> : int vector,
    <a href="#fld-equilibratemc64.matched">matched</a> : int,
    <a href="#fld-equilibratemc64.scaled">scaled</a> : 'a SparseMat.t
  }
  val <a href="#val-etree">etree</a> : {<a href="#fld-etree.ata">ata</a> : bool} -&gt; 'a SparseMat.t -&gt; int vector
  val <a href="#val-ataetree">ataEtree</a> : 'a SparseMat.t -&gt; int vector
  val <a href="#val-postorder">postorder</a> : int vector -&gt; int vector
  val <a href="#val-colcounts">colCounts</a> : {<a href="#fld-colcounts.ata">ata</a> : bool} -&gt; 'a SparseMat.t * int vector * int vector -&gt; int vector
  val <a href="#val-rowcounts">rowCounts</a> : 'a SparseMat.t * int vector * int vector -&gt; int vector
  val <a href="#val-reach">reach</a> : {<a href="#fld-reach.lower">lower</a> : 'a SparseMat.t, <a href="#fld-reach.rhscols">rhsCols</a> : int vector, <a href="#fld-reach.pinv">pinv</a> : int vector option} -&gt; int vector
  val <a href="#val-symboliccholesky">symbolicCholesky</a> : ordering -&gt; 'a SparseMat.t -&gt; {
    <a href="#fld-symboliccholesky.perm">perm</a> : int vector,
    <a href="#fld-symboliccholesky.invperm">invPerm</a> : int vector,
    <a href="#fld-symboliccholesky.parent">parent</a> : int vector,
    <a href="#fld-symboliccholesky.post">post</a> : int vector,
    <a href="#fld-symboliccholesky.colcounts">colCounts</a> : int vector,
    <a href="#fld-symboliccholesky.nnzl">nnzL</a> : int
  }
  val <a href="#val-symbolicqr">symbolicQr</a> : ordering -&gt; 'a SparseMat.t -&gt; {
    <a href="#fld-symbolicqr.colperm">colPerm</a> : int vector,
    <a href="#fld-symbolicqr.parent">parent</a> : int vector,
    <a href="#fld-symbolicqr.post">post</a> : int vector,
    <a href="#fld-symbolicqr.colcounts">colCounts</a> : int vector,
    <a href="#fld-symbolicqr.leftmost">leftmost</a> : int vector,
    <a href="#fld-symbolicqr.nnzr">nnzR</a> : int,
    <a href="#fld-symbolicqr.nnzv">nnzV</a> : int
  }
  val <a href="#val-bandwidth">bandwidth</a> : 'a SparseMat.t -&gt; {<a href="#fld-bandwidth.lower">lower</a> : int, <a href="#fld-bandwidth.upper">upper</a> : int, <a href="#fld-bandwidth.maxbw">maxBw</a> : int}
  val <a href="#val-profile">profile</a> : 'a SparseMat.t -&gt; IntInf.int
  val <a href="#val-invertperm">invertPerm</a> : int vector -&gt; int vector
  val <a href="#val-isvalidperm">isValidPerm</a> : int * int vector -&gt; bool
end
</pre>

### <a name="type-ordering"></a>`ordering`

```sml
datatype ordering =
    Natural
  | Rcm
  | Amd
  | Colamd
  | NestedDissection
  | UserPerm of int vector
```

Fill-reducing permutation ordering strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-natural"></a>`Natural` |  | Identity permutation `0 .. n - 1`. |
| <a name="con-rcm"></a>`Rcm` |  | Reverse Cuthill-McKee bandwidth and profile reduction. |
| <a name="con-amd"></a>`Amd` |  | Amestoy-Davis-Duff Approximate Minimum Degree on `A + A^T`. |
| <a name="con-colamd"></a>`Colamd` |  | Davis-Gilbert-Larimore-Ng column ordering on `A`. |
| <a name="con-nesteddissection"></a>`NestedDissection` |  | Multilevel HEM and Fiduccia-Mattheyses Nested Dissection. |
| <a name="con-userperm"></a>`UserPerm` | `int vector` | Caller-supplied permutation vector. |

## Fill-Reducing Orderings

### <a name="val-amdorder"></a>`amdOrder`

```sml
val amdOrder : 'a SparseMat.t -> int vector
```

`amdOrder a` computes an Approximate Minimum Degree fill-reducing permutation of `A + A^T`.

Uses the Amestoy-Davis-Duff quotient graph with dense variable isolation,
supervariable detection, mass elimination, aggressive element absorption,
and assembly-tree postordering.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`) if `a` is not square.

### <a name="val-colamdorder"></a>`colamdOrder`

```sml
val colamdOrder : 'a SparseMat.t -> int vector
```

`colamdOrder a` computes a column minimum degree ordering for `A^T A` without forming `A^T A`.

Operates on the bipartite row-column incidence hypergraph of `a`, isolating
dense rows and columns and merging indistinguishable supercolumns.

### <a name="val-rcmorder"></a>`rcmOrder`

```sml
val rcmOrder : 'a SparseMat.t -> int vector
```

`rcmOrder a` computes a Reverse Cuthill-McKee permutation of `A + A^T`.

Uses a George-Liu pseudo-peripheral starting vertex and ascending-degree
BFS per connected component, reversing each component's traversal order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`) if `a` is not square.

### <a name="val-ndorder"></a>`ndOrder`

```sml
val ndOrder : 'a SparseMat.t -> int vector
```

`ndOrder a` computes a multilevel Nested Dissection vertex-separator ordering of `A + A^T`.

Coarsens via Heavy-Edge Matching, computes a bipartite Koenig vertex
separator, refines via Fiduccia-Mattheyses passes, and orders leaves with AMD.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`) if `a` is not square.

### <a name="val-computeorder"></a>`computeOrder`

```sml
val computeOrder : ordering -> 'a SparseMat.t -> int vector
```

`computeOrder ord a` computes or validates the column permutation specified by `ord`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`).

## Dulmage-Mendelsohn &amp; Equilibration

### <a name="val-dmperm"></a>`dmperm`

```sml
val dmperm : 'a SparseMat.t -> {
  rowPerm : int vector,
  colPerm : int vector,
  rowBlocks : int vector,
  colBlocks : int vector,
  coarseRow : int vector,
  coarseCol : int vector,
  structuralRank : int
}
```

`dmperm a` computes the Dulmage-Mendelsohn block-triangular form of `a`.

Uses Hopcroft-Karp maximum bipartite matching, alternating-path BFS into
coarse blocks `C_1`, `C_2`, `C_3`, and Tarjan SCC on `C_2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dmperm.rowperm"></a>`rowPerm` | `int vector` |  |
| <a name="fld-dmperm.colperm"></a>`colPerm` | `int vector` |  |
| <a name="fld-dmperm.rowblocks"></a>`rowBlocks` | `int vector` |  |
| <a name="fld-dmperm.colblocks"></a>`colBlocks` | `int vector` |  |
| <a name="fld-dmperm.coarserow"></a>`coarseRow` | `int vector` |  |
| <a name="fld-dmperm.coarsecol"></a>`coarseCol` | `int vector` |  |
| <a name="fld-dmperm.structuralrank"></a>`structuralRank` | `int` |  |

### <a name="val-equilibrateruiz"></a>`equilibrateRuiz`

```sml
val equilibrateRuiz : {maxSweeps : int, tol : real, symmetric : bool} -> 'a SparseMat.t -> {
  rowScale : Tensor.f64,
  colScale : Tensor.f64,
  scaled : 'a SparseMat.t
}
```

`equilibrateRuiz opts a` computes iterative l-inf row and column scaling `D_r * A * D_c`.

Preserves symmetry (`rowScale = colScale`) when `symmetric = true`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `NotSquare`, `InvalidDtype`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equilibrateruiz.maxsweeps"></a>`maxSweeps` | `int` |  |
| <a name="fld-equilibrateruiz.tol"></a>`tol` | `real` |  |
| <a name="fld-equilibrateruiz.symmetric"></a>`symmetric` | `bool` |  |

### <a name="val-equilibratemc64"></a>`equilibrateMc64`

```sml
val equilibrateMc64 : 'a SparseMat.t -> {
  rowScale : Tensor.f64,
  colScale : Tensor.f64,
  colPerm : int vector,
  matched : int,
  scaled : 'a SparseMat.t
}
```

`equilibrateMc64 a` computes MC64-style max-product bipartite matching and dual scaling.

Finds a maximum-cardinality matching maximizing the product of matched
magnitudes and dual potentials scaling matched entries to unit modulus.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equilibratemc64.rowscale"></a>`rowScale` | `Tensor.f64` |  |
| <a name="fld-equilibratemc64.colscale"></a>`colScale` | `Tensor.f64` |  |
| <a name="fld-equilibratemc64.colperm"></a>`colPerm` | `int vector` |  |
| <a name="fld-equilibratemc64.matched"></a>`matched` | `int` |  |
| <a name="fld-equilibratemc64.scaled"></a>`scaled` | `'a SparseMat.t` |  |

## Elimination Trees, Counts, Reach &amp; Symbolic Analysis

### <a name="val-etree"></a>`etree`

```sml
val etree : {ata : bool} -> 'a SparseMat.t -> int vector
```

`etree {ata} a` computes the elimination tree parent vector (`~1` for roots).

When `ata = false`, analyzes the upper triangle of square `a`; when
`ata = true`, computes the column elimination tree of `A^T A`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`) if `ata = false` and `a` is not square.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etree.ata"></a>`ata` | `bool` |  |

### <a name="val-ataetree"></a>`ataEtree`

```sml
val ataEtree : 'a SparseMat.t -> int vector
```

`ataEtree a` computes the column elimination tree of `A^T A` without forming `A^T A`.

### <a name="val-postorder"></a>`postorder`

```sml
val postorder : int vector -> int vector
```

`postorder parent` computes a postorder permutation of elimination forest `parent`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `InvalidOption`) if `parent` is out of range or cyclic.

### <a name="val-colcounts"></a>`colCounts`

```sml
val colCounts : {ata : bool} -> 'a SparseMat.t * int vector * int vector -> int vector
```

`colCounts {ata} (a, parent, post)` computes Gilbert-Ng-Peyton factor column nonzero counts.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-colcounts.ata"></a>`ata` | `bool` |  |

### <a name="val-rowcounts"></a>`rowCounts`

```sml
val rowCounts : 'a SparseMat.t * int vector * int vector -> int vector
```

`rowCounts (a, parent, post)` computes Cholesky factor row nonzero counts for square `a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `IndexOutOfBounds`, or `InvalidOption`).

### <a name="val-reach"></a>`reach`

```sml
val reach : {lower : 'a SparseMat.t, rhsCols : int vector, pinv : int vector option} -> int vector
```

`reach {lower, rhsCols, pinv}` computes the topological reach of `rhsCols` in `lower`.

Returns reachable row indices ordered so dependencies precede dependents
for sparse forward substitution.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch` or `IndexOutOfBounds`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reach.lower"></a>`lower` | `'a SparseMat.t` |  |
| <a name="fld-reach.rhscols"></a>`rhsCols` | `int vector` |  |
| <a name="fld-reach.pinv"></a>`pinv` | `int vector option` |  |

### <a name="val-symboliccholesky"></a>`symbolicCholesky`

```sml
val symbolicCholesky : ordering -> 'a SparseMat.t -> {
  perm : int vector,
  invPerm : int vector,
  parent : int vector,
  post : int vector,
  colCounts : int vector,
  nnzL : int
}
```

`symbolicCholesky ord a` performs symbolic Cholesky analysis of `A + A^T` under `ord`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `FillLimitExceeded`, or invalid ordering errors).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symboliccholesky.perm"></a>`perm` | `int vector` |  |
| <a name="fld-symboliccholesky.invperm"></a>`invPerm` | `int vector` |  |
| <a name="fld-symboliccholesky.parent"></a>`parent` | `int vector` |  |
| <a name="fld-symboliccholesky.post"></a>`post` | `int vector` |  |
| <a name="fld-symboliccholesky.colcounts"></a>`colCounts` | `int vector` |  |
| <a name="fld-symboliccholesky.nnzl"></a>`nnzL` | `int` |  |

### <a name="val-symbolicqr"></a>`symbolicQr`

```sml
val symbolicQr : ordering -> 'a SparseMat.t -> {
  colPerm : int vector,
  parent : int vector,
  post : int vector,
  colCounts : int vector,
  leftmost : int vector,
  nnzR : int,
  nnzV : int
}
```

`symbolicQr ord a` performs symbolic Householder QR analysis of `A` under column ordering `ord`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`FillLimitExceeded` or invalid ordering errors).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbolicqr.colperm"></a>`colPerm` | `int vector` |  |
| <a name="fld-symbolicqr.parent"></a>`parent` | `int vector` |  |
| <a name="fld-symbolicqr.post"></a>`post` | `int vector` |  |
| <a name="fld-symbolicqr.colcounts"></a>`colCounts` | `int vector` |  |
| <a name="fld-symbolicqr.leftmost"></a>`leftmost` | `int vector` |  |
| <a name="fld-symbolicqr.nnzr"></a>`nnzR` | `int` |  |
| <a name="fld-symbolicqr.nnzv"></a>`nnzV` | `int` |  |

## Structural Metrics &amp; Permutation Utilities

### <a name="val-bandwidth"></a>`bandwidth`

```sml
val bandwidth : 'a SparseMat.t -> {lower : int, upper : int, maxBw : int}
```

`bandwidth a` returns `{lower, upper, maxBw}` diagonal bandwidths of `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bandwidth.lower"></a>`lower` | `int` |  |
| <a name="fld-bandwidth.upper"></a>`upper` | `int` |  |
| <a name="fld-bandwidth.maxbw"></a>`maxBw` | `int` |  |

### <a name="val-profile"></a>`profile`

```sml
val profile : 'a SparseMat.t -> IntInf.int
```

`profile a` returns the symmetric envelope profile sum of `A + A^T` as [`IntInf.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-invertperm"></a>`invertPerm`

```sml
val invertPerm : int vector -> int vector
```

`invertPerm perm` returns the inverse permutation of `perm`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `InvalidOption`) if `perm` is not a valid permutation.

### <a name="val-isvalidperm"></a>`isValidPerm`

```sml
val isValidPerm : int * int vector -> bool
```

`isValidPerm (n, perm)` returns `true` iff `perm` is a bijection on `0 .. n - 1`.

---

<sub>Generated by runedoc from lib/sparse/sparse\_order\_sig.sml; do not edit.</sub>
