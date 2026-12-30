# signature MAGMA_SMAT

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_SMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_SMAT
structure MagmaSMat :> MAGMA_SMAT where type 'a smat = 'a SparseExactCore.csr
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaSMat`](../str/MagmaSMat.md) | Magma V2.30 typed Sparse Matrices compatibility facade (`H28`). | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |

Magma V2.30 Sparse Matrices compatibility facade (`H28`).

**Equivalents** Magma V2.30 `H28` ([`SparseMatrix`](#val-sparsematrix), [`NumberOfNonZeroEntries`](#val-numberofnonzeroentries),
[`Density`](#val-density), [`Rank`](#val-rank), [`EchelonForm`](#val-echelonform), [`HermiteForm`](#val-hermiteform), [`SmithForm`](#val-smithform), [`Solution`](#val-solution),
[`Nullspace`](#val-nullspace), [`RowSpace`](#val-rowspace), [`ModularSolution`](#val-modularsolution)).

## Interface

<pre>
signature MAGMA_SMAT =
sig
  type 'a <a href="#type-smat">smat</a>
  type <a href="#type-budget">budget</a> = SparseExactCore.budget
  type 'a <a href="#type-lu_result">lu_result</a> = 'a SparseExactCore.lu_result
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-sparsematrix">SparseMatrix</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-sparsematrix.rows">rows</a> : int, <a href="#fld-sparsematrix.cols">cols</a> : int, <a href="#fld-sparsematrix.entries">entries</a> : (int * int * 'a) list} -&gt; 'a smat
  val <a href="#val-fromdense">FromDense</a> : 'a RingCtx.ring_ctx -&gt; 'a MatCtx.mat -&gt; 'a smat
  val <a href="#val-fromintmat">FromIntMat</a> : IntMat.t -&gt; IntInf.int smat
  val <a href="#val-fromratmat">FromRatMat</a> : RatMat.t -&gt; Rational.t smat
  val <a href="#val-matrix">Matrix</a> : 'a RingCtx.ring_ctx -&gt; 'a smat -&gt; 'a MatCtx.mat
  val <a href="#val-tointmat">ToIntMat</a> : IntInf.int smat -&gt; IntMat.t
  val <a href="#val-toratmat">ToRatMat</a> : Rational.t smat -&gt; RatMat.t
  val <a href="#val-numberofrows">NumberOfRows</a> : 'a smat -&gt; int
  val <a href="#val-numberofcolumns">NumberOfColumns</a> : 'a smat -&gt; int
  val <a href="#val-numberofnonzeroentries">NumberOfNonZeroEntries</a> : 'a smat -&gt; int
  val <a href="#val-density">Density</a> : 'a smat -&gt; Rational.t
  val <a href="#val-entry">Entry</a> : 'a RingCtx.ring_ctx -&gt; 'a smat * int * int -&gt; 'a
  val <a href="#val-triplets">Triplets</a> : 'a smat -&gt; (int * int * 'a) list
  val <a href="#val-zeromatrix">ZeroMatrix</a> : 'a RingCtx.ring_ctx -&gt; int * int -&gt; 'a smat
  val <a href="#val-scalarmatrix">ScalarMatrix</a> : 'a RingCtx.ring_ctx -&gt; int -&gt; 'a smat
  val <a href="#val-diagonalmatrix">DiagonalMatrix</a> : 'a RingCtx.ring_ctx -&gt; 'a vector -&gt; 'a smat
  val <a href="#val-transpose">Transpose</a> : 'a smat -&gt; 'a smat
  val <a href="#val-add">Add</a> : 'a RingCtx.ring_ctx -&gt; 'a smat * 'a smat -&gt; 'a smat
  val <a href="#val-sub">Sub</a> : 'a RingCtx.ring_ctx -&gt; 'a smat * 'a smat -&gt; 'a smat
  val <a href="#val-scale">Scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a smat -&gt; 'a smat
  val <a href="#val-mul">Mul</a> : 'a RingCtx.ring_ctx -&gt; 'a smat * 'a smat -&gt; 'a smat
  val <a href="#val-diagonaljoin">DiagonalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a smat list -&gt; 'a smat
  val <a href="#val-kroneckerproduct">KroneckerProduct</a> : 'a RingCtx.ring_ctx -&gt; 'a smat * 'a smat -&gt; 'a smat
  val <a href="#val-verticaljoin">VerticalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a smat list -&gt; 'a smat
  val <a href="#val-horizontaljoin">HorizontalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a smat list -&gt; 'a smat
  val <a href="#val-submatrix">Submatrix</a> :
      'a RingCtx.ring_ctx
      -&gt; 'a smat * {<a href="#fld-submatrix.rowstart">rowStart</a> : int, <a href="#fld-submatrix.numrows">numRows</a> : int, <a href="#fld-submatrix.colstart">colStart</a> : int, <a href="#fld-submatrix.numcols">numCols</a> : int}
      -&gt; 'a smat
  val <a href="#val-determinant">Determinant</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; 'a
  val <a href="#val-rank">Rank</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; int
  val <a href="#val-echelonform">EchelonForm</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : 'a smat, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-rowspace">RowSpace</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; 'a smat
  val <a href="#val-nullspace">Nullspace</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; 'a smat
  val <a href="#val-nullspacevectors">NullspaceVectors</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat -&gt; 'a vector list
  val <a href="#val-solution">Solution</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat * 'a vector -&gt; 'a vector option
  val <a href="#val-solutionall">SolutionAll</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat * 'a vector
      -&gt; {<a href="#fld-solutionall.particular">particular</a> : 'a vector, <a href="#fld-solutionall.nullbasis">nullBasis</a> : 'a vector list} option
  val <a href="#val-solutionmatrix">SolutionMatrix</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a smat * 'a smat -&gt; 'a smat option
  val <a href="#val-hermiteform">HermiteForm</a> : budget -&gt; IntInf.int smat -&gt; IntInf.int smat
  val <a href="#val-smithform">SmithForm</a> : budget -&gt; IntInf.int smat -&gt; IntInf.int list
  val <a href="#val-elementarydivisors">ElementaryDivisors</a> : budget -&gt; IntInf.int smat -&gt; IntInf.int list
  val <a href="#val-nullspaceint">NullspaceInt</a> : budget -&gt; IntInf.int smat -&gt; IntInf.int smat
  val <a href="#val-modularsolution">ModularSolution</a> : budget -&gt; IntInf.int smat * IntInf.int vector * IntInf.int -&gt; IntInf.int vector option
end
</pre>

### <a name="type-smat"></a>`smat`

```sml
type 'a smat
```

Exact sparse CSR matrix (`'a SparseExactCore.csr`, refined via `where type`).

### <a name="type-budget"></a>`budget`

```sml
type budget = SparseExactCore.budget
```

Resource budget for sparse exact algorithms ([`SparseExactCore.budget`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-budget)).

### <a name="type-lu_result"></a>`lu_result`

```sml
type 'a lu_result = 'a SparseExactCore.lu_result
```

Sparse Markowitz LU result (`'a SparseExactCore.lu_result`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default sparse exact resource budget ([`SparseExactCore.defaultBudget`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#val-defaultbudget)).

### <a name="val-sparsematrix"></a>`SparseMatrix`

```sml
val SparseMatrix : 'a RingCtx.ring_ctx -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a smat
```

`SparseMatrix ctx spec` builds a canonical CSR matrix from `{rows, cols, entries}` over `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsematrix.rows"></a>`rows` | `int` |  |
| <a name="fld-sparsematrix.cols"></a>`cols` | `int` |  |
| <a name="fld-sparsematrix.entries"></a>`entries` | `(int * int * 'a) list` |  |

### <a name="val-fromdense"></a>`FromDense`

```sml
val FromDense : 'a RingCtx.ring_ctx -> 'a MatCtx.mat -> 'a smat
```

`FromDense ctx m` converts dense `'a MatCtx.mat` `m` into CSR format.

### <a name="val-fromintmat"></a>`FromIntMat`

```sml
val FromIntMat : IntMat.t -> IntInf.int smat
```

`FromIntMat m` converts dense [`IntMat.t`](../../../math/linalg/sig/INT_MAT.md#type-t) into sparse integer CSR format.

### <a name="val-fromratmat"></a>`FromRatMat`

```sml
val FromRatMat : RatMat.t -> Rational.t smat
```

`FromRatMat m` converts dense [`RatMat.t`](../../../math/linalg/sig/RAT_MAT.md#type-t) into sparse rational CSR format.

### <a name="val-matrix"></a>`Matrix`

```sml
val Matrix : 'a RingCtx.ring_ctx -> 'a smat -> 'a MatCtx.mat
```

`Matrix ctx a` converts sparse CSR matrix `a` back to dense `'a MatCtx.mat`.

### <a name="val-tointmat"></a>`ToIntMat`

```sml
val ToIntMat : IntInf.int smat -> IntMat.t
```

`ToIntMat a` converts sparse integer CSR matrix `a` to dense [`IntMat.t`](../../../math/linalg/sig/INT_MAT.md#type-t).

### <a name="val-toratmat"></a>`ToRatMat`

```sml
val ToRatMat : Rational.t smat -> RatMat.t
```

`ToRatMat a` converts sparse rational CSR matrix `a` to dense [`RatMat.t`](../../../math/linalg/sig/RAT_MAT.md#type-t).

### <a name="val-numberofrows"></a>`NumberOfRows`

```sml
val NumberOfRows : 'a smat -> int
```

`NumberOfRows a` returns the row count of `a`.

### <a name="val-numberofcolumns"></a>`NumberOfColumns`

```sml
val NumberOfColumns : 'a smat -> int
```

`NumberOfColumns a` returns the column count of `a`.

### <a name="val-numberofnonzeroentries"></a>`NumberOfNonZeroEntries`

```sml
val NumberOfNonZeroEntries : 'a smat -> int
```

`NumberOfNonZeroEntries a` returns the number of stored nonzero entries in `a`.

### <a name="val-density"></a>`Density`

```sml
val Density : 'a smat -> Rational.t
```

`Density a` returns the exact rational fill density `nnz / (rows * cols)`.

### <a name="val-entry"></a>`Entry`

```sml
val Entry : 'a RingCtx.ring_ctx -> 'a smat * int * int -> 'a
```

`Entry ctx (a, i, j)` returns entry `(i, j)` (0-based) of `a`.

### <a name="val-triplets"></a>`Triplets`

```sml
val Triplets : 'a smat -> (int * int * 'a) list
```

`Triplets a` extracts all stored `(row, col, value)` triplets in row-major order.

### <a name="val-zeromatrix"></a>`ZeroMatrix`

```sml
val ZeroMatrix : 'a RingCtx.ring_ctx -> int * int -> 'a smat
```

`ZeroMatrix ctx (r, c)` constructs an `r`\-by-`c` zero CSR matrix.

### <a name="val-scalarmatrix"></a>`ScalarMatrix`

```sml
val ScalarMatrix : 'a RingCtx.ring_ctx -> int -> 'a smat
```

`ScalarMatrix ctx n` constructs the `n`\-by-`n` sparse identity matrix.

### <a name="val-diagonalmatrix"></a>`DiagonalMatrix`

```sml
val DiagonalMatrix : 'a RingCtx.ring_ctx -> 'a vector -> 'a smat
```

`DiagonalMatrix ctx ds` constructs a sparse diagonal matrix from `ds`.

### <a name="val-transpose"></a>`Transpose`

```sml
val Transpose : 'a smat -> 'a smat
```

`Transpose a` returns `a^T` in CSR format.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat
```

`Add ctx (a, b)` returns `a + b`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat
```

`Sub ctx (a, b)` returns `a - b`.

### <a name="val-scale"></a>`Scale`

```sml
val Scale : 'a RingCtx.ring_ctx -> 'a * 'a smat -> 'a smat
```

`Scale ctx (c, a)` returns `c * a`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat
```

`Mul ctx (a, b)` computes exact sparse product `a * b`.

### <a name="val-diagonaljoin"></a>`DiagonalJoin`

```sml
val DiagonalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat
```

`DiagonalJoin ctx mats` forms the sparse block-diagonal direct sum of `mats`.

### <a name="val-kroneckerproduct"></a>`KroneckerProduct`

```sml
val KroneckerProduct : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat
```

`KroneckerProduct ctx (a, b)` computes exact sparse `a (x) b`.

### <a name="val-verticaljoin"></a>`VerticalJoin`

```sml
val VerticalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat
```

`VerticalJoin ctx mats` stacks sparse matrices with equal column count vertically.

### <a name="val-horizontaljoin"></a>`HorizontalJoin`

```sml
val HorizontalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat
```

`HorizontalJoin ctx mats` concatenates sparse matrices with equal row count horizontally.

### <a name="val-submatrix"></a>`Submatrix`

```sml
val Submatrix :
    'a RingCtx.ring_ctx
    -> 'a smat * {rowStart : int, numRows : int, colStart : int, numCols : int}
    -> 'a smat
```

`Submatrix ctx (a, spec)` extracts the submatrix defined by `spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-submatrix.rowstart"></a>`rowStart` | `int` |  |
| <a name="fld-submatrix.numrows"></a>`numRows` | `int` |  |
| <a name="fld-submatrix.colstart"></a>`colStart` | `int` |  |
| <a name="fld-submatrix.numcols"></a>`numCols` | `int` |  |

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a
```

`Determinant bdg ctx a` computes exact `det(a)` of square sparse `a` over field `ctx`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : budget -> 'a RingCtx.field_ctx -> 'a smat -> int
```

`Rank bdg ctx a` computes the exact rank of `a` over field `ctx`.

### <a name="val-echelonform"></a>`EchelonForm`

```sml
val EchelonForm : budget -> 'a RingCtx.field_ctx -> 'a smat -> {echelon : 'a smat, pivots : int vector, rank : int}
```

`EchelonForm bdg ctx a` computes sparse RREF `{echelon, pivots, rank}` over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `'a smat` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-rowspace"></a>`RowSpace`

```sml
val RowSpace : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a smat
```

`RowSpace bdg ctx a` returns a canonical RREF CSR basis of the row space of `a`.

### <a name="val-nullspace"></a>`Nullspace`

```sml
val Nullspace : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a smat
```

`Nullspace bdg ctx a` returns a CSR row basis of the left kernel `{v : v * a = 0}` over field `ctx`.

### <a name="val-nullspacevectors"></a>`NullspaceVectors`

```sml
val NullspaceVectors : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a vector list
```

`NullspaceVectors bdg ctx a` returns basis vectors of the left kernel `{v : v * a = 0}` over field `ctx`.

### <a name="val-solution"></a>`Solution`

```sml
val Solution : budget -> 'a RingCtx.field_ctx -> 'a smat * 'a vector -> 'a vector option
```

`Solution bdg ctx (a, b)` solves `x * a = b` over field `ctx`, returning `SOME x` or `NONE`.

### <a name="val-solutionall"></a>`SolutionAll`

```sml
val SolutionAll :
    budget -> 'a RingCtx.field_ctx -> 'a smat * 'a vector
    -> {particular : 'a vector, nullBasis : 'a vector list} option
```

`SolutionAll bdg ctx (a, b)` returns `{particular, nullBasis}` for `x * a = b`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solutionall.particular"></a>`particular` | `'a vector` |  |
| <a name="fld-solutionall.nullbasis"></a>`nullBasis` | `'a vector list` |  |

### <a name="val-solutionmatrix"></a>`SolutionMatrix`

```sml
val SolutionMatrix : budget -> 'a RingCtx.field_ctx -> 'a smat * 'a smat -> 'a smat option
```

`SolutionMatrix bdg ctx (a, b)` solves `X * a = b` for sparse right-hand side `b`.

### <a name="val-hermiteform"></a>`HermiteForm`

```sml
val HermiteForm : budget -> IntInf.int smat -> IntInf.int smat
```

`HermiteForm bdg a` computes exact row HNF of sparse integer matrix `a`.

### <a name="val-smithform"></a>`SmithForm`

```sml
val SmithForm : budget -> IntInf.int smat -> IntInf.int list
```

`SmithForm bdg a` computes ascending positive Smith elementary divisors of sparse integer `a`.

### <a name="val-elementarydivisors"></a>`ElementaryDivisors`

```sml
val ElementaryDivisors : budget -> IntInf.int smat -> IntInf.int list
```

`ElementaryDivisors bdg a` returns ascending positive Smith elementary divisors of sparse integer `a`.

### <a name="val-nullspaceint"></a>`NullspaceInt`

```sml
val NullspaceInt : budget -> IntInf.int smat -> IntInf.int smat
```

`NullspaceInt bdg a` returns a saturated Z-basis (as CSR rows) of `{v in Z^m : v * a = 0}`.

### <a name="val-modularsolution"></a>`ModularSolution`

```sml
val ModularSolution : budget -> IntInf.int smat * IntInf.int vector * IntInf.int -> IntInf.int vector option
```

`ModularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml; do not edit.</sub>
