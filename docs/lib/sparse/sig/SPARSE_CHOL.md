# signature SPARSE_CHOL

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_CHOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_chol\_sig.sml](../../../../lib/sparse/sparse_chol_sig.sml) |

## Synopsis

```sml
signature SPARSE_CHOL
structure SparseChol :> SPARSE_CHOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseChol`](../str/SparseChol.md) | Supernodal BLAS-3 and simplicial sparse Cholesky factorization (`P A P^H = L L^H`) for symmetric/Hermitian positive-definite matrices, supporting real (`F64`, `F32`) and complex (`C128`, `C64`) dtypes, symbolic/numeric split, iterative refinement, and Davis-Hager rank-1 updates and downdates. | [lib/sparse/sparse\_chol.sml](../../../../lib/sparse/sparse_chol.sml) |

Supernodal BLAS-3 and simplicial sparse Cholesky factorization
(`P A P^H = L L^H`) for symmetric/Hermitian positive-definite matrices,
supporting real (`F64`, `F32`) and complex (`C128`, `C64`) dtypes,
symbolic/numeric split, iterative refinement, and Davis-Hager rank-1
updates and downdates.

External equivalents: SuiteSparse CHOLMOD, scikit-sparse cholmod,
R Matrix::Cholesky and updown, Julia SuiteSparse.CHOLMOD.cholesky and
lowrankupdate, Eigen SimplicialLLT.

## Contents

[Symbolic &amp; Numeric Factorization](#symbolic--numeric-factorization) &middot;
[Triangular Solves &amp; Queries](#triangular-solves--queries) &middot;
[Rank-1 Modifications](#rank-1-modifications)

## Interface

<pre>
signature SPARSE_CHOL =
sig
  type 'a <a href="#type-symbolic">symbolic</a>
  type 'a <a href="#type-factor">factor</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.ordering">ordering</a> : SparseOrder.ordering,
    <a href="#fld-options.supernodal">supernodal</a> : bool,
    <a href="#fld-options.relaxmerge">relaxMerge</a> : int,
    <a href="#fld-options.refinesteps">refineSteps</a> : int,
    <a href="#fld-options.limits">limits</a> : SparseError.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-analyze">analyze</a> : options -&gt; 'a SparseMat.t -&gt; 'a symbolic
  val <a href="#val-factorize">factorize</a> : 'a symbolic * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-refactor">refactor</a> : 'a factor * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-solvevec">solveVec</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solvedense">solveDense</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solve">solve</a> : options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nnzfactor">nnzFactor</a> : 'a factor -&gt; int
  val <a href="#val-perm">perm</a> : 'a factor -&gt; int vector
  val <a href="#val-logdet">logdet</a> : 'a factor -&gt; real
  val <a href="#val-cholupdate">cholUpdate</a> : 'a factor * 'a Tensor.t -&gt; 'a factor
  val <a href="#val-choldowndate">cholDowndate</a> : 'a factor * 'a Tensor.t -&gt; 'a factor
end
</pre>

### <a name="type-symbolic"></a>`symbolic`

```sml
type 'a symbolic
```

Reusable symbolic Cholesky analysis holding ordering, elimination tree, and factor structure.

### <a name="type-factor"></a>`factor`

```sml
type 'a factor
```

Numeric Cholesky factorization `P A P^H = L L^H` supporting triangular solves and rank-1 updates.

### <a name="type-options"></a>`options`

```sml
type options = {
  ordering : SparseOrder.ordering,
  supernodal : bool,
  relaxMerge : int,
  refineSteps : int,
  limits : SparseError.limits
}
```

Configuration record controlling ordering, supernodal BLAS-3 execution, refinement, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.ordering"></a>`ordering` | `SparseOrder.ordering` | Fill-reducing permutation strategy (default [`SparseOrder.Amd`](../sig/SPARSE_ORDER.md#con-amd)). |
| <a name="fld-options.supernodal"></a>`supernodal` | `bool` | Enable BLAS-3 left-looking supernodal kernel when beneficial. |
| <a name="fld-options.relaxmerge"></a>`relaxMerge` | `int` | Zero-fill tolerance for amalgamating adjacent supernodes. |
| <a name="fld-options.refinesteps"></a>`refineSteps` | `int` | Number of iterative refinement steps during solves. |
| <a name="fld-options.limits"></a>`limits` | `SparseError.limits` | Resource and factor fill-in limits (`maxFactorNnz`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default Cholesky options (`Amd`, `supernodal = true`, `relaxMerge = 4`, `refineSteps = 1`).

## Symbolic &amp; Numeric Factorization

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : options -> 'a SparseMat.t -> 'a symbolic
```

`analyze opts a` computes fill-reducing permutation, elimination tree, and factor structure for `a`.

Validates supported dtype (`F64`, `F32`, `C128`, `C64`), finiteness, square shape,
symmetry or Hermitian structure, and `#maxFactorNnz (#limits opts)` pre-allocation.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
`NotSymmetric`, `NotHermitian`, `InvalidOption`, `LimitExceeded`, or `FillLimitExceeded`).

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor
```

`factorize (sym, a)` computes numeric Cholesky factor `L` using symbolic analysis `sym`.

Selects left-looking BLAS-3 supernodal Cholesky via [`Blas`](../../tensor/str/Blas.md) and [`Lapack.cholesky`](../../tensor/sig/LAPACK.md#val-cholesky)
when `supernodal` is enabled, average supernode width is at least `1.5`, and `n > 64`,
and simplicial up-looking Cholesky otherwise.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NotSquare`,
`NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, or `NotPositiveDefinite`).

### <a name="val-refactor"></a>`refactor`

```sml
val refactor : 'a factor * 'a SparseMat.t -> 'a factor
```

`refactor (fac, a)` recomputes numeric values of `L` reusing the symbolic structure of `fac`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NotSquare`,
`NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, or `NotPositiveDefinite`).

## Triangular Solves &amp; Queries

### <a name="val-solvevec"></a>`solveVec`

```sml
val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveVec (fac, b)` solves `A x = b` for 1-D [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `b` of length `n`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solvedense"></a>`solveDense`

```sml
val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solveDense (fac, b)` solves `A X = B` for 2-D `[n, k]` [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solve opts (a, b)` factorizes `a` and solves `A x = b` for 1-D or 2-D [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) on invalid inputs, non-SPD `a`, or fill limits.

### <a name="val-nnzfactor"></a>`nnzFactor`

```sml
val nnzFactor : 'a factor -> int
```

`nnzFactor fac` returns the number of stored entries in factor `L`.

### <a name="val-perm"></a>`perm`

```sml
val perm : 'a factor -> int vector
```

`perm fac` returns the permutation vector `P` such that `P A P^H = L L^H`.

### <a name="val-logdet"></a>`logdet`

```sml
val logdet : 'a factor -> real
```

`logdet fac` returns `ln (det A) = 2 * sum_i ln L[i, i]`.

## Rank-1 Modifications

### <a name="val-cholupdate"></a>`cholUpdate`

```sml
val cholUpdate : 'a factor * 'a Tensor.t -> 'a factor
```

`cholUpdate (fac, w)` computes the Cholesky factor of `A + w w^H` via Davis-Hager updates.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
or `FillLimitExceeded`).

### <a name="val-choldowndate"></a>`cholDowndate`

```sml
val cholDowndate : 'a factor * 'a Tensor.t -> 'a factor
```

`cholDowndate (fac, w)` computes the Cholesky factor of `A - w w^H` via Davis-Hager downdates.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
`NotPositiveDefinite`, or `FillLimitExceeded`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_chol\_sig.sml; do not edit.</sub>
