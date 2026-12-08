# signature LIN_ALG

[Numerical mathematics and statistics](../README.md) &rsaquo; Mathematics &rsaquo; **LIN_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg\_sig.sml](../../../../lib/math/linalg_sig.sml) |

## Synopsis

```sml
signature LIN_ALG
structure LinAlg :> LIN_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LinAlg`](../str/LinAlg.md) |  | [lib/math/linalg.sml](../../../../lib/math/linalg.sml) |

Dense small-to-medium real linear algebra: LU, Cholesky, Householder QR
least squares, 2x2 SVD, and symmetric 3x3 eigensolver.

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
  val <a href="#val-symeigen3x3">symEigen3x3</a> : mat -&gt; {<a href="#fld-symeigen3x3.values">values</a> : real vector, <a href="#fld-symeigen3x3.vectors">vectors</a> : mat}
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

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i` or `j` is out of bounds.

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

### <a name="val-symeigen3x3"></a>`symEigen3x3`

```sml
val symEigen3x3 : mat -> {values : real vector, vectors : mat}
```

`symEigen3x3 m` computes the eigenvalues and orthonormal column eigenvectors of a real symmetric 3x3 matrix `m`.

Eigenvalues are sorted in ascending order using cyclic Jacobi rotations.

**Raises** [`DimensionMismatch`](#exn-dimensionmismatch) if `m` is not 3x3.

**Raises** [`SingularMatrix`](#exn-singularmatrix) if `m` is not symmetric or contains non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symeigen3x3.values"></a>`values` | `real vector` |  |
| <a name="fld-symeigen3x3.vectors"></a>`vectors` | `mat` |  |

---

<sub>Generated by runedoc from lib/math/linalg\_sig.sml; do not edit.</sub>
