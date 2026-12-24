# signature SPARSE_QR

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_QR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_qr\_sig.sml](../../../../lib/sparse/sparse_qr_sig.sml) |

## Synopsis

```sml
signature SPARSE_QR
structure SparseQr :> SPARSE_QR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseQr`](../str/SparseQr.md) | Left-looking sparse Householder QR factorization (A P = Q R) with compressed CSC Householder vectors V, CSC upper factor R, rankTol detection, least-squares (m \>= n), and minimum-norm (m \< n) solves. | [lib/sparse/sparse\_qr.sml](../../../../lib/sparse/sparse_qr.sml) |

Left-looking sparse Householder QR factorization (`A P = Q R`) with
implicit `V` Householder storage in compressed CSC, `R` in CSC,
column-ordering and `rankTol` rank detection, overdetermined least-squares,
and underdetermined minimum-norm solves for real (`F64`, `F32`) and complex
(`C128`, `C64`) sparse matrices.

External equivalents: SuiteSparse SPQR, CSparse cs\_qr, SciPy
scipy.sparse.linalg, R Matrix::qr, Julia SuiteSparse.SPQR.qr.

## Contents

[Symbolic &amp; Numeric Factorization](#symbolic--numeric-factorization) &middot;
[Orthogonal Applications, Factor Queries &amp; Solves](#orthogonal-applications-factor-queries--solves)

## Interface

<pre>
signature SPARSE_QR =
sig
  type 'a <a href="#type-symbolic">symbolic</a>
  type 'a <a href="#type-factor">factor</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.ordering">ordering</a> : SparseOrder.ordering,
    <a href="#fld-options.ranktol">rankTol</a> : real option,
    <a href="#fld-options.limits">limits</a> : SparseError.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-analyze">analyze</a> : options -&gt; 'a SparseMat.t -&gt; 'a symbolic
  val <a href="#val-factorize">factorize</a> : 'a symbolic * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-refactor">refactor</a> : 'a factor * 'a SparseMat.t -&gt; 'a factor
  val <a href="#val-applyq">applyQ</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-applyqh">applyQH</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-rfactor">rFactor</a> : 'a factor -&gt; 'a SparseMat.t
  val <a href="#val-colperm">colPerm</a> : 'a factor -&gt; int vector
  val <a href="#val-rank">rank</a> : 'a factor -&gt; int
  val <a href="#val-nnzfactor">nnzFactor</a> : 'a factor -&gt; {<a href="#fld-nnzfactor.v">v</a> : int, <a href="#fld-nnzfactor.r">r</a> : int}
  val <a href="#val-solveleastsquares">solveLeastSquares</a> : options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solveminnorm">solveMinNorm</a> : options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solve">solve</a> : 'a factor * 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

### <a name="type-symbolic"></a>`symbolic`

```sml
type 'a symbolic
```

Reusable symbolic QR analysis holding column ordering, elimination tree, and pattern.

### <a name="type-factor"></a>`factor`

```sml
type 'a factor
```

Numeric sparse Householder QR factorization `A P = Q R` supporting [`applyQ`](#val-applyq) and solves.

### <a name="type-options"></a>`options`

```sml
type options = {
  ordering : SparseOrder.ordering,
  rankTol : real option,
  limits : SparseError.limits
}
```

Configuration record controlling column ordering, rank threshold, and resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.ordering"></a>`ordering` | `SparseOrder.ordering` | Fill-reducing column permutation strategy (default [`SparseOrder.Colamd`](../sig/SPARSE_ORDER.md#con-colamd)). |
| <a name="fld-options.ranktol"></a>`rankTol` | `real option` | Optional absolute pivot threshold below which columns are rank-deficient. |
| <a name="fld-options.limits"></a>`limits` | `SparseError.limits` | Resource and factor fill-in limits (`maxFactorNnz`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default QR options (`Colamd`, `rankTol = NONE`, `limits = SparseError.defaultLimits`).

## Symbolic &amp; Numeric Factorization

### <a name="val-analyze"></a>`analyze`

```sml
val analyze : options -> 'a SparseMat.t -> 'a symbolic
```

`analyze opts a` computes the fill-reducing column permutation and symbolic QR metadata for `a`.

Validates supported dtype (`F64`, `F32`, `C128`, `C64`), finiteness, option
bounds, and factor fill-in against `maxFactorNnz` in `limits`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`,
`LimitExceeded`, or `FillLimitExceeded`).

### <a name="val-factorize"></a>`factorize`

```sml
val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor
```

`factorize (sym, a)` computes numeric sparse Householder QR factors `V` and `R` using `sym`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
`PatternMismatch`, or `FillLimitExceeded`).

### <a name="val-refactor"></a>`refactor`

```sml
val refactor : 'a factor * 'a SparseMat.t -> 'a factor
```

`refactor (fac, a)` recomputes numeric QR factors for `a` reusing the symbolic pattern of `fac`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
`PatternMismatch`, or `FillLimitExceeded`).

## Orthogonal Applications, Factor Queries &amp; Solves

### <a name="val-applyq"></a>`applyQ`

```sml
val applyQ : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`applyQ (fac, x)` applies the orthogonal or unitary factor `Q` to 1-D or 2-D tensor `x`.

Accepts `[m]` or `[m, nrhs]` dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) matching the dtype of `fac`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-applyqh"></a>`applyQH`

```sml
val applyQH : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`applyQH (fac, y)` applies the conjugate transpose `Q^H` (`Q^T` if real) to `y`.

Accepts `[m]` or `[m, nrhs]` dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) matching the dtype of `fac`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

### <a name="val-rfactor"></a>`rFactor`

```sml
val rFactor : 'a factor -> 'a SparseMat.t
```

`rFactor fac` returns the `m x n` upper triangular or trapezoidal factor `R` in CSC format.

### <a name="val-colperm"></a>`colPerm`

```sml
val colPerm : 'a factor -> int vector
```

`colPerm fac` returns the column permutation `P` such that `A P = Q R`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a factor -> int
```

`rank fac` returns the estimated numerical rank of `A` under `rankTol`.

### <a name="val-nnzfactor"></a>`nnzFactor`

```sml
val nnzFactor : 'a factor -> {v : int, r : int}
```

`nnzFactor fac` returns `{v, r}` stored non-zeros in Householder `V` and factor `R`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nnzfactor.v"></a>`v` | `int` |  |
| <a name="fld-nnzfactor.r"></a>`r` | `int` |  |

### <a name="val-solveleastsquares"></a>`solveLeastSquares`

```sml
val solveLeastSquares : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solveLeastSquares opts (a, b)` solves `min ||A x - b||_2` for `m >= n` via `A P = Q R`.

Accepts `[m]` or `[m, nrhs]` dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) right-hand side `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `DimensionMismatch`,
`NonFiniteInput`, `SingularMatrix`, `LimitExceeded`, or `FillLimitExceeded`).

### <a name="val-solveminnorm"></a>`solveMinNorm`

```sml
val solveMinNorm : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solveMinNorm opts (a, b)` solves `min ||x||_2` subject to `A x = b` for `m < n` via `A^H P = Q R`.

Also handles square full-rank `m = n` systems; accepts `[m]` or `[m, nrhs]` dense `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `DimensionMismatch`,
`NonFiniteInput`, `SingularMatrix`, `LimitExceeded`, or `FillLimitExceeded`).

### <a name="val-solve"></a>`solve`

```sml
val solve : 'a factor * 'a Tensor.t -> 'a Tensor.t
```

`solve (fac, b)` solves the linear or least-squares system using existing QR factor `fac`.

Accepts `[m]` or `[m, nrhs]` dense [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) right-hand side `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
or `SingularMatrix`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_qr\_sig.sml; do not edit.</sub>
