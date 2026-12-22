# signature LIN_ALG

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **LIN_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/math/float/linalg\_sig.sml](../../../../../lib/math/float/linalg_sig.sml) |

## Synopsis

```sml
signature LIN_ALG
structure LinAlg :> LIN_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LinAlg`](../str/LinAlg.md) |  | [lib/math/float/linalg.sml](../../../../../lib/math/float/linalg.sml) |

Dense small-to-medium real linear algebra: LU, Cholesky, Householder QR,
2x2/3x3 SVD and 3x3 determinant, general symmetric Jacobi eigensolver,
PSD factor, and Thomas tridiagonal solver.

## Interface

<pre>
signature LIN_ALG =
sig
  type <a href="#type-mat">mat</a>
  exception <a href="#exn-singularmatrix">SingularMatrix</a> of string
  exception <a href="#exn-dimensionmismatch">DimensionMismatch</a> of string
  val <a href="#val-fromrows">fromRows</a> : real vector vector -&gt; mat
  val <a href="#val-tabulate">tabulate</a> : int * int * (int * int -&gt; real) -&gt; mat
  val <a href="#val-identity">identity</a> : int -&gt; mat
  val <a href="#val-rows">rows</a> : mat -&gt; int
  val <a href="#val-cols">cols</a> : mat -&gt; int
  val <a href="#val-sub">sub</a> : mat * int * int -&gt; real
  val <a href="#val-transpose">transpose</a> : mat -&gt; mat
  val <a href="#val-matvec">matVec</a> : mat * real vector -&gt; real vector
  val <a href="#val-matmul">matMul</a> : mat * mat -&gt; mat
  val <a href="#val-solvelu">solveLu</a> : mat * real vector -&gt; real vector
  val <a href="#val-solvecholesky">solveCholesky</a> : mat * real vector -&gt; real vector
  val <a href="#val-leastsquaresqr">leastSquaresQr</a> : mat * real vector -&gt; {
    <a href="#fld-leastsquaresqr.coeffs">coeffs</a> : real vector,
    <a href="#fld-leastsquaresqr.residuals">residuals</a> : real vector,
    <a href="#fld-leastsquaresqr.rss">rss</a> : real,
    <a href="#fld-leastsquaresqr.rmatrix">rMatrix</a> : mat
  }
  val <a href="#val-svd2x2">svd2x2</a> : (real * real * real * real) -&gt; {
    <a href="#fld-svd2x2.u">u</a> : real * real * real * real,
    <a href="#fld-svd2x2.s1">s1</a> : real,
    <a href="#fld-svd2x2.s2">s2</a> : real,
    <a href="#fld-svd2x2.vt">vt</a> : real * real * real * real
  }
  val <a href="#val-det3x3">det3x3</a> : (real * real * real) * (real * real * real) * (real * real * real) -&gt; real
  val <a href="#val-svd3x3">svd3x3</a> : mat -&gt; {<a href="#fld-svd3x3.u">u</a> : mat, <a href="#fld-svd3x3.s">s</a> : real * real * real, <a href="#fld-svd3x3.vt">vt</a> : mat}
  val <a href="#val-choleskyfactor">choleskyFactor</a> : mat -&gt; mat
  val <a href="#val-qrfactor">qrFactor</a> : mat -&gt; {<a href="#fld-qrfactor.q">q</a> : mat, <a href="#fld-qrfactor.r">r</a> : mat}
  val <a href="#val-psdlowerfactor">psdLowerFactor</a> : mat -&gt; mat
  val <a href="#val-solvetridiagonal">solveTridiagonal</a> : {<a href="#fld-solvetridiagonal.lower">lower</a> : real vector, <a href="#fld-solvetridiagonal.diag">diag</a> : real vector, <a href="#fld-solvetridiagonal.upper">upper</a> : real vector, <a href="#fld-solvetridiagonal.rhs">rhs</a> : real vector} -&gt; real vector
  val <a href="#val-symeigen">symEigen</a> : mat -&gt; {<a href="#fld-symeigen.values">values</a> : real vector, <a href="#fld-symeigen.vectors">vectors</a> : mat}
  val <a href="#val-totensor">toTensor</a> : mat -&gt; Tensor.f64
  val <a href="#val-fromtensor">fromTensor</a> : Tensor.f64 -&gt; mat
end
</pre>

### <a name="type-mat"></a>`mat`

```sml
type mat
```

An immutable dense row-major real matrix.

### <a name="exn-singularmatrix"></a>`SingularMatrix`

```sml
exception SingularMatrix of string
```

Raised when a matrix is singular, rank-deficient, or not symmetric positive definite.

### <a name="exn-dimensionmismatch"></a>`DimensionMismatch`

```sml
exception DimensionMismatch of string
```

Raised when matrix or vector dimensions are incompatible or invalid.

### <a name="val-fromrows"></a>`fromRows`

```sml
val fromRows : real vector vector -> mat
```

`fromRows rows` builds a matrix from a vector of equal-length row vectors.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if the rows do not all have the same length.

**Example** `rows (fromRows (Vector.fromList [Vector.fromList [1.0, 2.0], Vector.fromList [3.0, 4.0]])) = 2`

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : int * int * (int * int -> real) -> mat
```

`tabulate (r, c, f)` builds an `r`\-by-`c` matrix with entry `f (i, j)` at row `i` and column `j`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `r < 0` or `c < 0`.

### <a name="val-identity"></a>`identity`

```sml
val identity : int -> mat
```

`identity n` builds the `n`\-by-`n` identity matrix.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `n < 0`.

**Example** `Real.== (sub (identity 3, 1, 1), 1.0) andalso Real.== (sub (identity 3, 0, 2), 0.0)`

### <a name="val-rows"></a>`rows`

```sml
val rows : mat -> int
```

`rows m` returns the number of rows of `m`.

### <a name="val-cols"></a>`cols`

```sml
val cols : mat -> int
```

`cols m` returns the number of columns of `m`.

### <a name="val-sub"></a>`sub`

```sml
val sub : mat * int * int -> real
```

`sub (m, i, j)` returns the entry at row `i` and column `j` of `m`.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `i` or `j` is out of bounds.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : mat -> mat
```

`transpose m` returns the transpose of `m`.

### <a name="val-matvec"></a>`matVec`

```sml
val matVec : mat * real vector -> real vector
```

`matVec (m, v)` computes the matrix-vector product `m * v`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `cols m <> Vector.length v`.

### <a name="val-matmul"></a>`matMul`

```sml
val matMul : mat * mat -> mat
```

`matMul (a, b)` computes the matrix product `a * b`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `cols a <> rows b`.

### <a name="val-solvelu"></a>`solveLu`

```sml
val solveLu : mat * real vector -> real vector
```

`solveLu (a, b)` solves the square linear system `a * x = b` via Gaussian elimination with partial pivoting.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `a` is not square or `Vector.length b <> rows a`.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` is singular or numerically non-invertible.

**Example** `Real.abs (Vector.sub (solveLu (fromRows (Vector.fromList [Vector.fromList [2.0, 1.0], Vector.fromList [1.0, 3.0]]), Vector.fromList [5.0, 5.0]), 0) - 2.0) < 1.0e~12`

### <a name="val-solvecholesky"></a>`solveCholesky`

```sml
val solveCholesky : mat * real vector -> real vector
```

`solveCholesky (a, b)` solves `a * x = b` for a symmetric positive-definite matrix `a` via Cholesky factorization `a = L * L^T`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `a` is not square or `Vector.length b <> rows a`.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` is not symmetric positive definite.

### <a name="val-leastsquaresqr"></a>`leastSquaresQr`

```sml
val leastSquaresQr : mat * real vector -> {
  coeffs : real vector,
  residuals : real vector,
  rss : real,
  rMatrix : mat
}
```

`leastSquaresQr (a, b)` solves the least-squares problem `min ||a * x - b||_2` via Householder QR factorization.

Returns the coefficients, residuals `b - a * x`, residual sum of squares, and upper-triangular `R` factor.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `rows a < cols a`, `cols a = 0`, or `Vector.length b <> rows a`.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` is rank-deficient.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leastsquaresqr.coeffs"></a>`coeffs` | `real vector` |  |
| <a name="fld-leastsquaresqr.residuals"></a>`residuals` | `real vector` |  |
| <a name="fld-leastsquaresqr.rss"></a>`rss` | `real` |  |
| <a name="fld-leastsquaresqr.rmatrix"></a>`rMatrix` | `mat` |  |

### <a name="val-svd2x2"></a>`svd2x2`

```sml
val svd2x2 : (real * real * real * real) -> {
  u : real * real * real * real,
  s1 : real,
  s2 : real,
  vt : real * real * real * real
}
```

`svd2x2 (a, b, c, d)` computes the exact singular value decomposition `U * diag(s1, s2) * V^T` of the 2x2 row-major matrix `((a, b), (c, d))` with `s1 >= s2 >= 0`.

**Example** `Real.abs (#s1 (svd2x2 (3.0, 0.0, 0.0, ~2.0)) - 3.0) < 1.0e~14 andalso Real.abs (#s2 (svd2x2 (3.0, 0.0, 0.0, ~2.0)) - 2.0) < 1.0e~14`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd2x2.u"></a>`u` | `real * real * real * real` |  |
| <a name="fld-svd2x2.s1"></a>`s1` | `real` |  |
| <a name="fld-svd2x2.s2"></a>`s2` | `real` |  |
| <a name="fld-svd2x2.vt"></a>`vt` | `real * real * real * real` |  |

### <a name="val-det3x3"></a>`det3x3`

```sml
val det3x3 : (real * real * real) * (real * real * real) * (real * real * real) -> real
```

`det3x3 (r0, r1, r2)` returns the determinant of the 3x3 row-major matrix with rows `r0`, `r1`, and `r2`.

**Example** `Real.abs (det3x3 ((1.0, 0.0, 0.0), (0.0, 2.0, 0.0), (0.0, 0.0, ~3.0)) + 6.0) < 1.0e~14`

### <a name="val-svd3x3"></a>`svd3x3`

```sml
val svd3x3 : mat -> {u : mat, s : real * real * real, vt : mat}
```

`svd3x3 m` computes the singular value decomposition `U * diag(s1, s2, s3) * V^T` of a 3x3 matrix `m` with `s1 >= s2 >= s3 >= 0`.

Returns orthogonal 3x3 matrices `u` and `vt` and descending singular values `s = (s1, s2, s3)`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `rows m <> 3` or `cols m <> 3`.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `m` contains non-finite entries.

**Example** `let val {s = (s1, s2, s3), ...} = svd3x3 (fromRows (Vector.fromList [Vector.fromList [3.0, 0.0, 0.0], Vector.fromList [0.0, ~2.0, 0.0], Vector.fromList [0.0, 0.0, 1.0]])) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 andalso Real.abs (s3 - 1.0) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd3x3.u"></a>`u` | `mat` |  |
| <a name="fld-svd3x3.s"></a>`s` | `real * real * real` |  |
| <a name="fld-svd3x3.vt"></a>`vt` | `mat` |  |

### <a name="val-choleskyfactor"></a>`choleskyFactor`

```sml
val choleskyFactor : mat -> mat
```

`choleskyFactor a` computes lower-triangular `L` with `a = L * L^T` for symmetric positive-definite `a`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `a` is not square.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` is not symmetric, contains non-finite entries, or is not positive definite.

### <a name="val-qrfactor"></a>`qrFactor`

```sml
val qrFactor : mat -> {q : mat, r : mat}
```

`qrFactor a` computes thin Householder QR factorization `a = q * r` (`rows a >= cols a`).

Returns `q` (`rows a`\-by-`cols a` with orthonormal columns) and upper-triangular `r` (`cols a`\-by-`cols a`).

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `rows a < cols a`.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` contains non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qrfactor.q"></a>`q` | `mat` |  |
| <a name="fld-qrfactor.r"></a>`r` | `mat` |  |

### <a name="val-psdlowerfactor"></a>`psdLowerFactor`

```sml
val psdLowerFactor : mat -> mat
```

`psdLowerFactor a` computes lower-triangular `L` with `L * L^T = a` for symmetric positive-semidefinite `a` (Cholesky with spectral-QR fallback).

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `a` is not square.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `a` is not symmetric or contains non-finite entries.

### <a name="val-solvetridiagonal"></a>`solveTridiagonal`

```sml
val solveTridiagonal : {lower : real vector, diag : real vector, upper : real vector, rhs : real vector} -> real vector
```

`solveTridiagonal {lower, diag, upper, rhs}` solves a tridiagonal linear system in O(n) via the Thomas algorithm.

Solves `lower[i - 1] * x[i - 1] + diag[i] * x[i] + upper[i] * x[i + 1] = rhs[i]` where `lower` and `upper` have length `max (0, n - 1)`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if vector lengths are inconsistent.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if a pivot is zero or an entry is non-finite.

**Example** `Real.abs (Vector.sub (solveTridiagonal {lower = Vector.fromList [~1.0], diag = Vector.fromList [2.0, 2.0], upper = Vector.fromList [~1.0], rhs = Vector.fromList [1.0, 1.0]}, 0) - 1.0) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetridiagonal.lower"></a>`lower` | `real vector` |  |
| <a name="fld-solvetridiagonal.diag"></a>`diag` | `real vector` |  |
| <a name="fld-solvetridiagonal.upper"></a>`upper` | `real vector` |  |
| <a name="fld-solvetridiagonal.rhs"></a>`rhs` | `real vector` |  |

### <a name="val-symeigen"></a>`symEigen`

```sml
val symEigen : mat -> {values : real vector, vectors : mat}
```

`symEigen m` computes ascending eigenvalues and orthonormal column eigenvectors of any real symmetric `n`\-by-`n` matrix `m`.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `m` is not square.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `m` is not symmetric or contains non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symeigen.values"></a>`values` | `real vector` |  |
| <a name="fld-symeigen.vectors"></a>`vectors` | `mat` |  |

### <a name="val-totensor"></a>`toTensor`

```sml
val toTensor : mat -> Tensor.f64
```

`toTensor m` returns the underlying rank-2 unboxed [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) view of `m` in O(1).

External equivalents: NumPy numpy.asarray, Julia `Matrix`.

### <a name="val-fromtensor"></a>`fromTensor`

```sml
val fromTensor : Tensor.f64 -> mat
```

`fromTensor t` validates that `t` has rank 2 and wraps it as a [`mat`](#type-mat) in O(1).

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `Tensor.rank t <> 2`.

External equivalents: NumPy numpy.atleast\_2d / rank-2 assertion.

---

<sub>Generated by runedoc from lib/math/float/linalg\_sig.sml; do not edit.</sub>
