# signature SPARSE_EXACT

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_EXACT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_exact\_sig.sml](../../../../lib/sparse/sparse_exact_sig.sml) |

## Synopsis

```sml
signature SPARSE_EXACT
structure SparseExact :> SPARSE_EXACT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseExact`](../str/SparseExact.md) | Exact and algebraic sparse linear algebra over `Rational.t`, prime fields GF(p), GF(2), and open `TensorDtype.field` witnesses, including Markowitz-pivoted sparse LU/RREF, structured Gaussian elimination, scalar and block Wiedemann solvers, and Dixon p-adic lifting. | [lib/sparse/sparse\_exact.sml](../../../../lib/sparse/sparse_exact.sml) |

Exact and algebraic sparse linear algebra over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t), prime fields
GF(p), GF(2), and open [`TensorDtype.field`](../../tensor/sig/TENSOR_DTYPE.md#val-field) witnesses, including
Markowitz-pivoted sparse LU/RREF, structured Gaussian elimination, scalar and
block Wiedemann solvers, and Dixon p-adic lifting.

External equivalents: SymPy SparseMatrix, LinBox, IML, FLINT, PARI/GP.

## Contents

[Exact Field Witnesses](#exact-field-witnesses) &middot;
[Markowitz Sparse LU &amp; Direct Exact Solvers](#markowitz-sparse-lu--direct-exact-solvers) &middot;
[Structured Gaussian Elimination &amp; Wiedemann Solvers](#structured-gaussian-elimination--wiedemann-solvers) &middot;
[Dixon p-adic Lifting](#dixon-p-adic-lifting)

## Interface

<pre>
signature SPARSE_EXACT =
sig
  val <a href="#val-primefield">primeField</a> : IntInf.int -&gt; IntInf.int TensorDtype.dtype
  val <a href="#val-gf2">gf2</a> : bool TensorDtype.dtype
  type 'a <a href="#type-lu_result">lu_result</a> = {
    <a href="#fld-lu_result.rowperm">rowPerm</a> : int vector,
    <a href="#fld-lu_result.colperm">colPerm</a> : int vector,
    <a href="#fld-lu_result.l">l</a> : 'a SparseMat.t,
    <a href="#fld-lu_result.u">u</a> : 'a SparseMat.t,
    <a href="#fld-lu_result.pivsign">pivSign</a> : int,
    <a href="#fld-lu_result.rank">rank</a> : int
  }
  val <a href="#val-markowitzlu">markowitzLu</a> : 'a SparseMat.t -&gt; 'a lu_result
  val <a href="#val-solve">solve</a> : 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solveall">solveAll</a> : 'a SparseMat.t * 'a Tensor.t -&gt; {<a href="#fld-solveall.particular">particular</a> : 'a Tensor.t, <a href="#fld-solveall.nullbasis">nullBasis</a> : 'a Tensor.t list} option
  val <a href="#val-rank">rank</a> : 'a SparseMat.t -&gt; int
  val <a href="#val-nullspace">nullspace</a> : 'a SparseMat.t -&gt; 'a Tensor.t list
  val <a href="#val-det">det</a> : 'a SparseMat.t -&gt; 'a
  val <a href="#val-structuredge">structuredGe</a> : 'a SparseMat.t -&gt; {<a href="#fld-structuredge.reduced">reduced</a> : 'a SparseMat.t, <a href="#fld-structuredge.elimorder">elimOrder</a> : int vector}
  val <a href="#val-wiedemannsolve">wiedemannSolve</a> : {<a href="#fld-wiedemannsolve.seed">seed</a> : Word64.word} -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-wiedemannnullspace">wiedemannNullspace</a> : {<a href="#fld-wiedemannnullspace.maxbasis">maxBasis</a> : int, <a href="#fld-wiedemannnullspace.seed">seed</a> : Word64.word} -&gt; 'a SparseMat.t -&gt; 'a Tensor.t list
  val <a href="#val-blockwiedemannnullspace">blockWiedemannNullspace</a> : {<a href="#fld-blockwiedemannnullspace.blocksize">blockSize</a> : int, <a href="#fld-blockwiedemannnullspace.maxbasis">maxBasis</a> : int, <a href="#fld-blockwiedemannnullspace.seed">seed</a> : Word64.word} -&gt; 'a SparseMat.t -&gt; 'a Tensor.t list
  val <a href="#val-blockwiedemanngf2nullspace">blockWiedemannGf2Nullspace</a> : {<a href="#fld-blockwiedemanngf2nullspace.maxbasis">maxBasis</a> : int, <a href="#fld-blockwiedemanngf2nullspace.seed">seed</a> : Word64.word} -&gt; SparseMat.bool_t -&gt; Tensor.mask list
  val <a href="#val-dixonsolve">dixonSolve</a> : SparseMat.q_t * Tensor.q_t -&gt; Tensor.q_t
  val <a href="#val-dixonsolveint">dixonSolveInt</a> : SparseMat.z_t * Tensor.z_t -&gt; Tensor.q_t
end
</pre>

## Exact Field Witnesses

### <a name="val-primefield"></a>`primeField`

```sml
val primeField : IntInf.int -> IntInf.int TensorDtype.dtype
```

`primeField p` returns a cached field-equipped dtype witness for GF(p).

Validates that `p >= 2` is prime using deterministic Miller-Rabin and
interns witnesses by `p` so repeated calls share the same `dtype_id`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`) if `p < 2` or `p` is composite.

### <a name="val-gf2"></a>`gf2`

```sml
val gf2 : bool TensorDtype.dtype
```

Field-equipped dtype witness for the binary Galois field GF(2).

## Markowitz Sparse LU &amp; Direct Exact Solvers

### <a name="type-lu_result"></a>`lu_result`

```sml
type 'a lu_result = {
  rowPerm : int vector,
  colPerm : int vector,
  l : 'a SparseMat.t,
  u : 'a SparseMat.t,
  pivSign : int,
  rank : int
}
```

Result of a Markowitz-pivoted exact sparse LU factorization `P * A * Q = L * U`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lu_result.rowperm"></a>`rowPerm` | `int vector` | Row permutation `P` of length `rows A`. |
| <a name="fld-lu_result.colperm"></a>`colPerm` | `int vector` | Column permutation `Q` of length `cols A`. |
| <a name="fld-lu_result.l"></a>`l` | `'a SparseMat.t` | Unit lower-triangular CSR factor of shape `(rows A, rows A)`. |
| <a name="fld-lu_result.u"></a>`u` | `'a SparseMat.t` | Upper-trapezoidal CSR factor of shape `(rows A, cols A)`. |
| <a name="fld-lu_result.pivsign"></a>`pivSign` | `int` | Permutation parity `det(P) * det(Q)` in `{1, ~1}`. |
| <a name="fld-lu_result.rank"></a>`rank` | `int` | Exact rank of `A`. |

### <a name="val-markowitzlu"></a>`markowitzLu`

```sml
val markowitzLu : 'a SparseMat.t -> 'a lu_result
```

`markowitzLu a` computes an exact Markowitz-pivoted sparse LU factorization of `a`.

Uses row and column degree tie-breaking and rational bit-length
tie-breaking for [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) entries. Accepts [`TensorDtype.bool`](../../tensor/sig/TENSOR_DTYPE.md#val-bool) as GF(2).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `FillLimitExceeded`).

### <a name="val-solve"></a>`solve`

```sml
val solve : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`solve (a, b)` solves the square invertible exact sparse system `A * x = b`.

Accepts 1-D `[n]` or 2-D `[n, k]` right-hand sides `b` over exact fields
or [`TensorDtype.bool`](../../tensor/sig/TENSOR_DTYPE.md#val-bool) as GF(2).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`).

### <a name="val-solveall"></a>`solveAll`

```sml
val solveAll : 'a SparseMat.t * 'a Tensor.t -> {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option
```

`solveAll (a, b)` returns `SOME {particular, nullBasis}` if `A * x = b` is consistent, else `NONE`.

Supports general rectangular and rank-deficient matrices `a` with 1-D
right-hand side `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`DimensionMismatch`, `InvalidDtype`, or `FillLimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveall.particular"></a>`particular` | `'a Tensor.t` |  |
| <a name="fld-solveall.nullbasis"></a>`nullBasis` | `'a Tensor.t list` |  |

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a SparseMat.t -> int
```

`rank a` returns the exact rank of sparse matrix `a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `FillLimitExceeded`).

### <a name="val-nullspace"></a>`nullspace`

```sml
val nullspace : 'a SparseMat.t -> 'a Tensor.t list
```

`nullspace a` returns an exact basis of `{x : A * x = 0}` as 1-D `[cols a]` tensors.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `FillLimitExceeded`).

### <a name="val-det"></a>`det`

```sml
val det : 'a SparseMat.t -> 'a
```

`det a` computes the exact determinant of square sparse matrix `a`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `InvalidDtype`, or `FillLimitExceeded`).

## Structured Gaussian Elimination &amp; Wiedemann Solvers

### <a name="val-structuredge"></a>`structuredGe`

```sml
val structuredGe : 'a SparseMat.t -> {reduced : 'a SparseMat.t, elimOrder : int vector}
```

`structuredGe a` performs fill-bounded structured Gaussian elimination on `a`.

Eliminates weight-1 and low-degree pivots to produce a smaller active core
matrix `reduced` together with the eliminated row order `elimOrder`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `FillLimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-structuredge.reduced"></a>`reduced` | `'a SparseMat.t` |  |
| <a name="fld-structuredge.elimorder"></a>`elimOrder` | `int vector` |  |

### <a name="val-wiedemannsolve"></a>`wiedemannSolve`

```sml
val wiedemannSolve : {seed : Word64.word} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`wiedemannSolve {seed} (a, b)` solves square invertible `A * x = b` via scalar Wiedemann.

Uses Berlekamp-Massey minimal polynomial recovery and exact verification.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wiedemannsolve.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-wiedemannnullspace"></a>`wiedemannNullspace`

```sml
val wiedemannNullspace : {maxBasis : int, seed : Word64.word} -> 'a SparseMat.t -> 'a Tensor.t list
```

`wiedemannNullspace {maxBasis, seed} a` finds up to `maxBasis` nullspace vectors via scalar Wiedemann.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption`, `InvalidDtype`, or `FillLimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wiedemannnullspace.maxbasis"></a>`maxBasis` | `int` |  |
| <a name="fld-wiedemannnullspace.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-blockwiedemannnullspace"></a>`blockWiedemannNullspace`

```sml
val blockWiedemannNullspace : {blockSize : int, maxBasis : int, seed : Word64.word} -> 'a SparseMat.t -> 'a Tensor.t list
```

`blockWiedemannNullspace {blockSize, maxBasis, seed} a` computes nullspace vectors via Block Wiedemann.

Uses matrix Berlekamp-Massey (sigma-basis) recovery with block width `blockSize`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption` or `InvalidDtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blockwiedemannnullspace.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-blockwiedemannnullspace.maxbasis"></a>`maxBasis` | `int` |  |
| <a name="fld-blockwiedemannnullspace.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-blockwiedemanngf2nullspace"></a>`blockWiedemannGf2Nullspace`

```sml
val blockWiedemannGf2Nullspace : {maxBasis : int, seed : Word64.word} -> SparseMat.bool_t -> Tensor.mask list
```

`blockWiedemannGf2Nullspace {maxBasis, seed} a` finds GF(2) nullspace vectors using 64-wide bit-packing.

Accepts both [`gf2`](#val-gf2) and [`TensorDtype.bool`](../../tensor/sig/TENSOR_DTYPE.md#val-bool) matrices and returns standard
[`TensorDtype.bool`](../../tensor/sig/TENSOR_DTYPE.md#val-bool) [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) vectors.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption` or `InvalidDtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blockwiedemanngf2nullspace.maxbasis"></a>`maxBasis` | `int` |  |
| <a name="fld-blockwiedemanngf2nullspace.seed"></a>`seed` | `Word64.word` |  |

## Dixon p-adic Lifting

### <a name="val-dixonsolve"></a>`dixonSolve`

```sml
val dixonSolve : SparseMat.q_t * Tensor.q_t -> Tensor.q_t
```

`dixonSolve (a, b)` solves square invertible `A * x = b` over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) via Dixon p-adic lifting.

Clears row denominators, factors mod a word-sized prime `p`, lifts to the
Hadamard bound, reconstructs rationals, and certifies `A * x = b` exactly.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`).

### <a name="val-dixonsolveint"></a>`dixonSolveInt`

```sml
val dixonSolveInt : SparseMat.z_t * Tensor.z_t -> Tensor.q_t
```

`dixonSolveInt (a, b)` solves square invertible `A * x = b` for [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) inputs via Dixon lifting.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_exact\_sig.sml; do not edit.</sub>
