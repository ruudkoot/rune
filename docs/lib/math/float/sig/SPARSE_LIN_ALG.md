# signature SPARSE_LIN_ALG

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_LIN_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/float/sparse\_linalg\_sig.sml](../../../../../lib/math/float/sparse_linalg_sig.sml) |

## Synopsis

```sml
signature SPARSE_LIN_ALG
structure SparseLinAlg :> SPARSE_LIN_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseLinAlg`](../str/SparseLinAlg.md) | Sparse CSR matrices, preconditioned Conjugate Gradient, RCM-ordered sparse LDL^T direct solver, Thick-Restart Lanczos symmetric eigensolver, and power iteration. | [lib/math/float/sparse\_linalg.sml](../../../../../lib/math/float/sparse_linalg.sml) |

Sparse CSR matrices, iterative preconditioned Conjugate Gradient, direct sparse
LDL^T solver with RCM fill reduction, and Lanczos / power iteration eigensolvers.

## Interface

<pre>
signature SPARSE_LIN_ALG =
sig
  type <a href="#type-csr_mat">csr_mat</a>
  type <a href="#type-spd_factor">spd_factor</a>
  datatype <a href="#type-precond">precond</a> =
      <a href="#con-precondnone">PrecondNone</a>
    | <a href="#con-precondjacobi">PrecondJacobi</a>
    | <a href="#con-precondssor">PrecondSsor</a> of real
    | <a href="#con-precondic0">PrecondIc0</a>
  type <a href="#type-cg_options">cg_options</a> = {
    <a href="#fld-cg_options.tol">tol</a> : real,
    <a href="#fld-cg_options.maxiter">maxIter</a> : int,
    <a href="#fld-cg_options.precond">precond</a> : precond
  }
  type <a href="#type-cg_result">cg_result</a> = {
    <a href="#fld-cg_result.solution">solution</a> : real vector,
    <a href="#fld-cg_result.residualnorm">residualNorm</a> : real,
    <a href="#fld-cg_result.iterations">iterations</a> : int,
    <a href="#fld-cg_result.converged">converged</a> : bool
  }
  type <a href="#type-eigen_options">eigen_options</a> = {
    <a href="#fld-eigen_options.k">k</a> : int,
    <a href="#fld-eigen_options.tol">tol</a> : real,
    <a href="#fld-eigen_options.maxiter">maxIter</a> : int,
    <a href="#fld-eigen_options.seed">seed</a> : Word64.word
  }
  type <a href="#type-eigen_result">eigen_result</a> = {
    <a href="#fld-eigen_result.values">values</a> : real vector,
    <a href="#fld-eigen_result.vectors">vectors</a> : real vector vector,
    <a href="#fld-eigen_result.converged">converged</a> : bool
  }
  val <a href="#val-fromtriplets">fromTriplets</a> : {<a href="#fld-fromtriplets.rows">rows</a> : int, <a href="#fld-fromtriplets.cols">cols</a> : int, <a href="#fld-fromtriplets.entries">entries</a> : (int * int * real) list} -&gt; csr_mat
  val <a href="#val-fromcsr">fromCsr</a> : {<a href="#fld-fromcsr.rows">rows</a> : int, <a href="#fld-fromcsr.cols">cols</a> : int, <a href="#fld-fromcsr.rowptr">rowPtr</a> : int vector, <a href="#fld-fromcsr.colidx">colIdx</a> : int vector, <a href="#fld-fromcsr.values">values</a> : real vector} -&gt; csr_mat
  val <a href="#val-fromcsrreal">fromCsrReal</a> : {<a href="#fld-fromcsrreal.rows">rows</a> : int, <a href="#fld-fromcsrreal.cols">cols</a> : int, <a href="#fld-fromcsrreal.rowptr">rowPtr</a> : int vector, <a href="#fld-fromcsrreal.colidx">colIdx</a> : int vector, <a href="#fld-fromcsrreal.values">values</a> : RealVector.vector} -&gt; csr_mat
  val <a href="#val-rows">rows</a> : csr_mat -&gt; int
  val <a href="#val-cols">cols</a> : csr_mat -&gt; int
  val <a href="#val-nnz">nnz</a> : csr_mat -&gt; int
  val <a href="#val-rowptr">rowPtr</a> : csr_mat -&gt; int vector
  val <a href="#val-colidx">colIdx</a> : csr_mat -&gt; int vector
  val <a href="#val-valuesreal">valuesReal</a> : csr_mat -&gt; RealVector.vector
  val <a href="#val-rowentries">rowEntries</a> : csr_mat * int -&gt; (int * real) list
  val <a href="#val-slicerows">sliceRows</a> : csr_mat * int vector -&gt; csr_mat
  val <a href="#val-scalerows">scaleRows</a> : csr_mat * Tensor.f64 -&gt; csr_mat
  val <a href="#val-scalecols">scaleCols</a> : csr_mat * Tensor.f64 -&gt; csr_mat
  val <a href="#val-colnormssq">colNormsSq</a> : csr_mat -&gt; Tensor.f64
  val <a href="#val-transpose">transpose</a> : csr_mat -&gt; csr_mat
  val <a href="#val-matvec">matVec</a> : csr_mat * real vector -&gt; real vector
  val <a href="#val-matvect">matVecT</a> : csr_mat * real vector -&gt; real vector
  val <a href="#val-matmuldense">matMulDense</a> : csr_mat * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-matmuldenset">matMulDenseT</a> : csr_mat * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-totensor">toTensor</a> : csr_mat -&gt; Tensor.f64
  val <a href="#val-fromtensor">fromTensor</a> : {<a href="#fld-fromtensor.tol">tol</a> : real} -&gt; Tensor.f64 -&gt; csr_mat
  val <a href="#val-diag">diag</a> : csr_mat -&gt; real vector
  val <a href="#val-rcmorder">rcmOrder</a> : csr_mat -&gt; int vector
  val <a href="#val-solvecg">solveCg</a> : cg_options -&gt; csr_mat * real vector * real vector option -&gt; cg_result
  val <a href="#val-solvesparsesym">solveSparseSym</a> : csr_mat * real vector -&gt; real vector
  val <a href="#val-factorsparsespd">factorSparseSpd</a> : csr_mat -&gt; spd_factor
  val <a href="#val-solvefactor">solveFactor</a> : spd_factor * real vector -&gt; real vector
  val <a href="#val-solvefactormat">solveFactorMat</a> : spd_factor * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-logdetfactor">logDetFactor</a> : spd_factor -&gt; real
  val <a href="#val-symeigensmallest">symEigenSmallest</a> : eigen_options -&gt; csr_mat -&gt; eigen_result
  val <a href="#val-symeigenlargest">symEigenLargest</a> : eigen_options -&gt; csr_mat -&gt; eigen_result
  val <a href="#val-poweriteration">powerIteration</a> : {<a href="#fld-poweriteration.tol">tol</a> : real, <a href="#fld-poweriteration.maxiter">maxIter</a> : int, <a href="#fld-poweriteration.seed">seed</a> : Word64.word} -&gt; (real vector -&gt; real vector) * int -&gt; {
    value : real,
    vector : real vector,
    iterations : int,
    converged : bool
  }
end
</pre>

### <a name="type-csr_mat"></a>`csr_mat`

```sml
type csr_mat
```

An immutable compressed sparse row (CSR) real matrix.

### <a name="type-spd_factor"></a>`spd_factor`

```sml
type spd_factor
```

A reusable RCM-ordered sparse `L D L^T` Cholesky-like factorization of a symmetric positive-definite [`csr_mat`](#type-csr_mat).

### <a name="type-precond"></a>`precond`

```sml
datatype precond =
    PrecondNone
  | PrecondJacobi
  | PrecondSsor of real
  | PrecondIc0
```

Preconditioning strategy for Conjugate Gradient ([`solveCg`](#val-solvecg)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-precondnone"></a>`PrecondNone` |  | Identity preconditioner (unpreconditioned CG). |
| <a name="con-precondjacobi"></a>`PrecondJacobi` |  | Diagonal Jacobi preconditioner with safe zero-diagonal fallback. |
| <a name="con-precondssor"></a>`PrecondSsor` | `real` | Symmetric SOR preconditioner with relaxation factor `omega` in `(0, 2)`. |
| <a name="con-precondic0"></a>`PrecondIc0` |  | Zero-fill incomplete Cholesky `IC(0)` preconditioner with safe fallback. |

### <a name="type-cg_options"></a>`cg_options`

```sml
type cg_options = {
  tol : real,
  maxIter : int,
  precond : precond
}
```

Configuration for preconditioned Conjugate Gradient ([`solveCg`](#val-solvecg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cg_options.tol"></a>`tol` | `real` |  |
| <a name="fld-cg_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-cg_options.precond"></a>`precond` | `precond` |  |

### <a name="type-cg_result"></a>`cg_result`

```sml
type cg_result = {
  solution : real vector,
  residualNorm : real,
  iterations : int,
  converged : bool
}
```

Solution record returned by [`solveCg`](#val-solvecg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cg_result.solution"></a>`solution` | `real vector` |  |
| <a name="fld-cg_result.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-cg_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-cg_result.converged"></a>`converged` | `bool` |  |

### <a name="type-eigen_options"></a>`eigen_options`

```sml
type eigen_options = {
  k : int,
  tol : real,
  maxIter : int,
  seed : Word64.word
}
```

Configuration for Lanczos symmetric eigensolvers ([`symEigenSmallest`](#val-symeigensmallest), [`symEigenLargest`](#val-symeigenlargest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigen_options.k"></a>`k` | `int` |  |
| <a name="fld-eigen_options.tol"></a>`tol` | `real` |  |
| <a name="fld-eigen_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-eigen_options.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-eigen_result"></a>`eigen_result`

```sml
type eigen_result = {
  values : real vector,
  vectors : real vector vector,
  converged : bool
}
```

Eigenpairs returned by [`symEigenSmallest`](#val-symeigensmallest) and [`symEigenLargest`](#val-symeigenlargest).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigen_result.values"></a>`values` | `real vector` |  |
| <a name="fld-eigen_result.vectors"></a>`vectors` | `real vector vector` |  |
| <a name="fld-eigen_result.converged"></a>`converged` | `bool` |  |

### <a name="val-fromtriplets"></a>`fromTriplets`

```sml
val fromTriplets : {rows : int, cols : int, entries : (int * int * real) list} -> csr_mat
```

`fromTriplets {rows, cols, entries}` builds a CSR matrix by sorting `(row, col)` triplets and summing duplicates.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `rows < 0`, `cols < 0`, or any `(r, c, _)` index is out of bounds.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry value is non-finite.

**Example** `nnz (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 1.0), (0, 0, 2.0), (1, 1, 4.0)]}) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtriplets.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtriplets.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtriplets.entries"></a>`entries` | `(int * int * real) list` |  |

### <a name="val-fromcsr"></a>`fromCsr`

```sml
val fromCsr : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : real vector} -> csr_mat
```

`fromCsr {rows, cols, rowPtr, colIdx, values}` builds a CSR matrix from validated raw CSR arrays.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if dimensions or CSR pointer bounds are inconsistent.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry in `values` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsr.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsr.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsr.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-fromcsr.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcsr.values"></a>`values` | `real vector` |  |

### <a name="val-fromcsrreal"></a>`fromCsrReal`

```sml
val fromCsrReal : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} -> csr_mat
```

`fromCsrReal {rows, cols, rowPtr, colIdx, values}` builds a CSR matrix directly from unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) values.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if dimensions or CSR pointer bounds are inconsistent.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry in `values` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsrreal.rows"></a>`rows` | `int` |  |
| <a name="fld-fromcsrreal.cols"></a>`cols` | `int` |  |
| <a name="fld-fromcsrreal.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-fromcsrreal.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-fromcsrreal.values"></a>`values` | `RealVector.vector` |  |

### <a name="val-rows"></a>`rows`

```sml
val rows : csr_mat -> int
```

`rows a` returns the number of rows of `a`.

### <a name="val-cols"></a>`cols`

```sml
val cols : csr_mat -> int
```

`cols a` returns the number of columns of `a`.

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : csr_mat -> int
```

`nnz a` returns the number of stored non-zero slots in `a`.

### <a name="val-rowptr"></a>`rowPtr`

```sml
val rowPtr : csr_mat -> int vector
```

`rowPtr a` returns the CSR row-pointer vector of length `rows a + 1`.

### <a name="val-colidx"></a>`colIdx`

```sml
val colIdx : csr_mat -> int vector
```

`colIdx a` returns the sorted per-row column-index vector of length `nnz a`.

### <a name="val-valuesreal"></a>`valuesReal`

```sml
val valuesReal : csr_mat -> RealVector.vector
```

`valuesReal a` returns the unboxed non-zero values as [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) in O(1).

### <a name="val-rowentries"></a>`rowEntries`

```sml
val rowEntries : csr_mat * int -> (int * real) list
```

`rowEntries (a, r)` returns the `(col, value)` pairs of row `r` in ascending column order.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `r < 0` or `r >= rows a`.

### <a name="val-slicerows"></a>`sliceRows`

```sml
val sliceRows : csr_mat * int vector -> csr_mat
```

`sliceRows (a, idxs)` extracts rows at `idxs` in order into a new [`csr_mat`](#type-csr_mat).

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if any index in `idxs` is outside `[0, rows a)`.

### <a name="val-scalerows"></a>`scaleRows`

```sml
val scaleRows : csr_mat * Tensor.f64 -> csr_mat
```

`scaleRows (a, w)` scales row `r` of `a` by `w[r]` for 1-D [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) `w` of length `rows a`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `w` is not rank-1 of length `rows a`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` or any scaled entry is non-finite.

### <a name="val-scalecols"></a>`scaleCols`

```sml
val scaleCols : csr_mat * Tensor.f64 -> csr_mat
```

`scaleCols (a, w)` scales column `c` of `a` by `w[c]` for 1-D [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) `w` of length `cols a`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `w` is not rank-1 of length `cols a`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` or any scaled entry is non-finite.

### <a name="val-colnormssq"></a>`colNormsSq`

```sml
val colNormsSq : csr_mat -> Tensor.f64
```

`colNormsSq a` returns a 1-D `[cols a]` [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) of squared L2 column norms.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : csr_mat -> csr_mat
```

`transpose a` returns the sparse transpose `a^T`.

### <a name="val-matvec"></a>`matVec`

```sml
val matVec : csr_mat * real vector -> real vector
```

`matVec (a, x)` computes the sparse matrix-vector product `a * x`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `Vector.length x <> cols a`.

**Example** `Real.abs (Vector.sub (matVec (fromTriplets {rows = 2, cols = 2, entries = [(0, 1, 3.0), (1, 0, 2.0)]}, Vector.fromList [5.0, 7.0]), 0) - 21.0) < 1.0e~14`

### <a name="val-matvect"></a>`matVecT`

```sml
val matVecT : csr_mat * real vector -> real vector
```

`matVecT (a, y)` computes the transposed matrix-vector product `a^T * y`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `Vector.length y <> rows a`.

### <a name="val-matmuldense"></a>`matMulDense`

```sml
val matMulDense : csr_mat * Tensor.f64 -> Tensor.f64
```

`matMulDense (a, x)` computes `a * x` for rank-2 `[cols a, k]` [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64), returning `[rows a, k]`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `x` is not rank-2 with `cols a` rows.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` contains non-finite entries.

### <a name="val-matmuldenset"></a>`matMulDenseT`

```sml
val matMulDenseT : csr_mat * Tensor.f64 -> Tensor.f64
```

`matMulDenseT (a, x)` computes `a^T * x` for rank-2 `[rows a, k]` [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64), returning `[cols a, k]`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `x` is not rank-2 with `rows a` rows.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` contains non-finite entries.

### <a name="val-totensor"></a>`toTensor`

```sml
val toTensor : csr_mat -> Tensor.f64
```

`toTensor a` converts sparse `a` to a dense `[rows a, cols a]` [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64).

### <a name="val-fromtensor"></a>`fromTensor`

```sml
val fromTensor : {tol : real} -> Tensor.f64 -> csr_mat
```

`fromTensor {tol} t` builds a CSR matrix from entries of rank-2 [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) `t` with `|v| > tol`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `t` does not have rank 2.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tol < 0.0`, `tol` is non-finite, or `t` contains non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtensor.tol"></a>`tol` | `real` |  |

### <a name="val-diag"></a>`diag`

```sml
val diag : csr_mat -> real vector
```

`diag a` returns the main diagonal of `a` with length `min (rows a, cols a)`.

### <a name="val-rcmorder"></a>`rcmOrder`

```sml
val rcmOrder : csr_mat -> int vector
```

`rcmOrder a` computes a Reverse Cuthill-McKee fill-reducing vertex permutation of `0 .. rows a - 1`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square.

### <a name="val-solvecg"></a>`solveCg`

```sml
val solveCg : cg_options -> csr_mat * real vector * real vector option -> cg_result
```

`solveCg opts (a, b, x0)` solves symmetric positive-definite `a * x = b` via preconditioned Conjugate Gradient.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square or `b`/`x0` lengths do not match `rows a`.

**Raises** [`LinAlg.SingularMatrix`](../sig/LIN_ALG.md#exn-singularmatrix) if `a` is not symmetric.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tol <= 0.0`, `maxIter < 0`, `omega` in [`PrecondSsor`](#con-precondssor) is outside `(0, 2)`, or inputs are non-finite.

**Example** `Real.abs (Vector.sub (#solution (solveCg {tol = 1.0e~12, maxIter = 50, precond = PrecondJacobi} (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 4.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 3.0)]}, Vector.fromList [1.0, 2.0], NONE)), 0) - (1.0 / 11.0)) < 1.0e~10`

### <a name="val-solvesparsesym"></a>`solveSparseSym`

```sml
val solveSparseSym : csr_mat * real vector -> real vector
```

`solveSparseSym (a, b)` solves symmetric positive-definite `a * x = b` via RCM ordering and sparse LDL^T factorization.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square or `Vector.length b <> rows a`.

**Raises** [`LinAlg.SingularMatrix`](../sig/LIN_ALG.md#exn-singularmatrix) if `a` is not symmetric or encounters a zero or non-positive pivot.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `b` contains non-finite values.

### <a name="val-factorsparsespd"></a>`factorSparseSpd`

```sml
val factorSparseSpd : csr_mat -> spd_factor
```

`factorSparseSpd a` computes a reusable RCM-ordered sparse `L D L^T` factorization of symmetric positive-definite `a`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square.

**Raises** [`LinAlg.SingularMatrix`](../sig/LIN_ALG.md#exn-singularmatrix) if `a` is not symmetric or encounters a zero or non-positive pivot.

**Example** `Real.abs (logDetFactor (factorSparseSpd (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 3.0)]})) - Math.ln 6.0) < 1.0e~14`

### <a name="val-solvefactor"></a>`solveFactor`

```sml
val solveFactor : spd_factor * real vector -> real vector
```

`solveFactor (f, b)` solves `a * x = b` using a precomputed [`spd_factor`](#type-spd_factor) `f` without re-factoring.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `Vector.length b` does not match the matrix dimension of `f`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `b` contains non-finite values.

### <a name="val-solvefactormat"></a>`solveFactorMat`

```sml
val solveFactorMat : spd_factor * Tensor.f64 -> Tensor.f64
```

`solveFactorMat (f, bMat)` solves `a * X = bMat` for rank-2 `[n, k]` [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) `bMat`, returning `[n, k]`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `bMat` is not rank-2 with `n` rows matching `f`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `bMat` contains non-finite values.

### <a name="val-logdetfactor"></a>`logDetFactor`

```sml
val logDetFactor : spd_factor -> real
```

`logDetFactor f` returns `ln det(a)` from a precomputed [`spd_factor`](#type-spd_factor) `f` (`0.0` for `0 x 0`).

### <a name="val-symeigensmallest"></a>`symEigenSmallest`

```sml
val symEigenSmallest : eigen_options -> csr_mat -> eigen_result
```

`symEigenSmallest opts a` computes the `min (k, rows a)` smallest eigenpairs of symmetric `a` via reorthogonalized Lanczos.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square.

**Raises** [`LinAlg.SingularMatrix`](../sig/LIN_ALG.md#exn-singularmatrix) if `a` is not symmetric.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`, `maxIter < 0`, or `tol <= 0.0` or non-finite.

### <a name="val-symeigenlargest"></a>`symEigenLargest`

```sml
val symEigenLargest : eigen_options -> csr_mat -> eigen_result
```

`symEigenLargest opts a` computes the `min (k, rows a)` largest eigenpairs of symmetric `a` via reorthogonalized Lanczos.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `a` is not square.

**Raises** [`LinAlg.SingularMatrix`](../sig/LIN_ALG.md#exn-singularmatrix) if `a` is not symmetric.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`, `maxIter < 0`, or `tol <= 0.0` or non-finite.

### <a name="val-poweriteration"></a>`powerIteration`

```sml
val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> (real vector -> real vector) * int -> {
  value : real,
  vector : real vector,
  iterations : int,
  converged : bool
}
```

`powerIteration opts (matvec, n)` estimates the dominant eigenpair of linear operator `matvec` on `R^n`.

**Raises** [`LinAlg.DimensionMismatch`](../sig/LIN_ALG.md#exn-dimensionmismatch) if `n < 0` or `matvec` returns a vector of wrong length.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tol <= 0.0` or non-finite, `maxIter < 0`, or `matvec` produces non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poweriteration.tol"></a>`tol` | `real` |  |
| <a name="fld-poweriteration.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-poweriteration.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/math/float/sparse\_linalg\_sig.sml; do not edit.</sub>
