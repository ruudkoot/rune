# signature SPARSE_EXACT_CORE

[Exact Sparse Linear Algebra Core](../README.md) &rsaquo; Mathematics &rsaquo; **SPARSE_EXACT_CORE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/sparse/exact/sparse\_exact\_core\_sig.sml](../../../../lib/sparse/exact/sparse_exact_core_sig.sml) |

## Synopsis

```sml
signature SPARSE_EXACT_CORE
structure SparseExactCore :> SPARSE_EXACT_CORE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseExactCore`](../str/SparseExactCore.md) | Pure, lightweight exact sparse linear algebra over `RingCtx`: immutable 0-based CSR storage, Gustavson SpGEMM, Markowitz-pivoted exact sparse LU and RREF, structured Gaussian elimination, scalar and block Wiedemann (including 64-bit bit-packed GF(2) Block Wiedemann), exact Dixon p-adic lifting, and sparse exact integer row HNF, ascending SNF elementary divisors, and modular linear solvers. | [lib/sparse/exact/sparse\_exact\_core.sml](../../../../lib/sparse/exact/sparse_exact_core.sml) |

Pure, lightweight exact sparse linear algebra over [`RingCtx`](../../math/algebra/str/RingCtx.md) extracted from
`lib/sparse` with zero `lib/io`, `lib/pretty`, or `lib/tensor` dependencies.

Provides compressed sparse row/column storage ([`csr`](#type-csr)), Gustavson SpGEMM,
Markowitz-pivoted exact sparse LU/RREF, structured Gaussian elimination,
scalar and block Wiedemann (including 64-bit bit-packed GF(2) nullspace),
Dixon p-adic lifting, and sparse exact row HNF / ascending SNF / modular
solvers following Rune's global Magma/GAP row-vector convention.

**Equivalents** Magma `SparseMatrix`, `EchelonForm`, `HermiteForm`,
`SmithForm`, `ElementaryDivisors`, `ModularSolution`, `NullspaceMatrix`;
LinBox `SparseMatrix`; SymPy `SparseMatrix`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Sparse arithmetic](#sparse-arithmetic) &middot;
[Markowitz LU, RREF, rank, nullspace, and exact solves over fields](#markowitz-lu-rref-rank-nullspace-and-exact-solves-over-fields) &middot;
[Structured Gaussian elimination, Wiedemann, and Dixon lifting](#structured-gaussian-elimination-wiedemann-and-dixon-lifting) &middot;
[Sparse integer HNF, SNF, and modular solvers](#sparse-integer-hnf-snf-and-modular-solvers)

## Interface

<pre>
signature SPARSE_EXACT_CORE =
sig
  type 'a <a href="#type-csr">csr</a>
  type 'a <a href="#type-lu_result">lu_result</a> = {
    <a href="#fld-lu_result.rowperm">rowPerm</a> : int vector,
    <a href="#fld-lu_result.colperm">colPerm</a> : int vector,
    <a href="#fld-lu_result.l">l</a> : 'a csr,
    <a href="#fld-lu_result.u">u</a> : 'a csr,
    <a href="#fld-lu_result.pivsign">pivSign</a> : int,
    <a href="#fld-lu_result.rank">rank</a> : int
  }
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxfillfactor">maxFillFactor</a> : int,
    <a href="#fld-budget.maxiters">maxIters</a> : int
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-fromtriplets">fromTriplets</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-fromtriplets.rows">rows</a> : int, <a href="#fld-fromtriplets.cols">cols</a> : int, <a href="#fld-fromtriplets.entries">entries</a> : (int * int * 'a) list} -&gt; 'a csr
  val <a href="#val-totriplets">toTriplets</a> : 'a csr -&gt; (int * int * 'a) list
  val <a href="#val-rows">rows</a> : 'a csr -&gt; int
  val <a href="#val-cols">cols</a> : 'a csr -&gt; int
  val <a href="#val-nnz">nnz</a> : 'a csr -&gt; int
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a csr * int * int -&gt; 'a
  val <a href="#val-transpose">transpose</a> : 'a csr -&gt; 'a csr
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a csr * 'a csr -&gt; 'a csr
  val <a href="#val-submat">subMat</a> : 'a RingCtx.ring_ctx -&gt; 'a csr * 'a csr -&gt; 'a csr
  val <a href="#val-scale">scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a csr -&gt; 'a csr
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a csr * 'a csr -&gt; 'a csr
  val <a href="#val-spmvleft">spmvLeft</a> : 'a RingCtx.ring_ctx -&gt; 'a vector * 'a csr -&gt; 'a vector
  val <a href="#val-spmvright">spmvRight</a> : 'a RingCtx.ring_ctx -&gt; 'a csr * 'a vector -&gt; 'a vector
  val <a href="#val-markowitzlu">markowitzLu</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; 'a lu_result
  val <a href="#val-echelonform">echelonForm</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : 'a csr, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-rank">rank</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; int
  val <a href="#val-det">det</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; 'a
  val <a href="#val-leftnullspace">leftNullspace</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; 'a vector list
  val <a href="#val-rightnullspace">rightNullspace</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; 'a vector list
  val <a href="#val-solveleft">solveLeft</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr * 'a vector -&gt; 'a vector option
  val <a href="#val-solveallleft">solveAllLeft</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr * 'a vector -&gt; {<a href="#fld-solveallleft.particular">particular</a> : 'a vector, <a href="#fld-solveallleft.nullbasis">nullBasis</a> : 'a vector list} option
  val <a href="#val-structuredge">structuredGe</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a csr -&gt; {<a href="#fld-structuredge.reduced">reduced</a> : 'a csr, <a href="#fld-structuredge.elimorder">elimOrder</a> : int vector}
  val <a href="#val-wiedemannsolveleft">wiedemannSolveLeft</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; Random.gen * 'a csr * 'a vector -&gt; 'a vector option * Random.gen
  val <a href="#val-blockwiedemannnullspaceleft">blockWiedemannNullspaceLeft</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; {<a href="#fld-blockwiedemannnullspaceleft.blocksize">blockSize</a> : int, <a href="#fld-blockwiedemannnullspaceleft.maxbasis">maxBasis</a> : int}
      -&gt; Random.gen * 'a csr -&gt; 'a vector list * Random.gen
  val <a href="#val-blockwiedemanngf2nullspace">blockWiedemannGf2Nullspace</a> :
      budget -&gt; {<a href="#fld-blockwiedemanngf2nullspace.maxbasis">maxBasis</a> : int} -&gt; Random.gen * bool csr -&gt; bool vector list * Random.gen
  val <a href="#val-dixonsolveint">dixonSolveInt</a> : budget -&gt; IntInf.int csr * IntInf.int vector -&gt; Rational.t vector option
  val <a href="#val-dixonsolverat">dixonSolveRat</a> : budget -&gt; Rational.t csr * Rational.t vector -&gt; Rational.t vector option
  val <a href="#val-sparsehnfint">sparseHnfInt</a> : budget -&gt; IntInf.int csr -&gt; IntInf.int csr
  val <a href="#val-sparsesnfint">sparseSnfInt</a> : budget -&gt; IntInf.int csr -&gt; IntInf.int list
  val <a href="#val-modularsolution">modularSolution</a> : budget -&gt; IntInf.int csr * IntInf.int vector * IntInf.int -&gt; IntInf.int vector option
end
</pre>

## Types

### <a name="type-csr"></a>`csr`

```sml
type 'a csr
```

Immutable 0-based Compressed Sparse Row matrix over `'a`.

### <a name="type-lu_result"></a>`lu_result`

```sml
type 'a lu_result = {
  rowPerm : int vector,
  colPerm : int vector,
  l : 'a csr,
  u : 'a csr,
  pivSign : int,
  rank : int
}
```

Markowitz-pivoted sparse LU result `P * A * Q = L * U`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lu_result.rowperm"></a>`rowPerm` | `int vector` |  |
| <a name="fld-lu_result.colperm"></a>`colPerm` | `int vector` |  |
| <a name="fld-lu_result.l"></a>`l` | `'a csr` |  |
| <a name="fld-lu_result.u"></a>`u` | `'a csr` |  |
| <a name="fld-lu_result.pivsign"></a>`pivSign` | `int` |  |
| <a name="fld-lu_result.rank"></a>`rank` | `int` |  |

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  maxNnz : int,
  maxFillFactor : int,
  maxIters : int
}
```

Explicit sparse fill and iteration limits paired with [`MathBudget.t`](../../math/algebra/sig/MATH_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxfillfactor"></a>`maxFillFactor` | `int` |  |
| <a name="fld-budget.maxiters"></a>`maxIters` | `int` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default sparse exact budget.

## Construction and inspection

### <a name="val-fromtriplets"></a>`fromTriplets`

```sml
val fromTriplets : 'a RingCtx.ring_ctx -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a csr
```

`fromTriplets ctx {rows, cols, entries}` builds a canonical sorted CSR matrix summing duplicate `(i, j)` entries and dropping zeros.

**Raises** [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid indices or oversized dimensions.

**Equivalents** Magma `SparseMatrix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtriplets.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtriplets.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtriplets.entries"></a>`entries` | `(int * int * 'a) list` |  |

### <a name="val-totriplets"></a>`toTriplets`

```sml
val toTriplets : 'a csr -> (int * int * 'a) list
```

`toTriplets m` returns all nonzero `(row, col, value)` triplets in row-major sorted order.

### <a name="val-rows"></a>`rows`

```sml
val rows : 'a csr -> int
```

`rows m` returns the row count.

### <a name="val-cols"></a>`cols`

```sml
val cols : 'a csr -> int
```

`cols m` returns the column count.

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : 'a csr -> int
```

`nnz m` returns the number of stored nonzero entries.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a csr * int * int -> 'a
```

`sub ctx (m, i, j)` returns entry `(i, j)` (0-based).

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a csr -> 'a csr
```

`transpose m` returns the transpose `m^T` in CSR format.

## Sparse arithmetic

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr
```

`add ctx (a, b)` computes `a + b`.

### <a name="val-submat"></a>`subMat`

```sml
val subMat : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr
```

`subMat ctx (a, b)` computes `a - b`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a RingCtx.ring_ctx -> 'a * 'a csr -> 'a csr
```

`scale ctx (c, a)` computes `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr
```

`mul ctx (a, b)` computes `a * b` via Gustavson SpGEMM.

### <a name="val-spmvleft"></a>`spmvLeft`

```sml
val spmvLeft : 'a RingCtx.ring_ctx -> 'a vector * 'a csr -> 'a vector
```

`spmvLeft ctx (v, a)` computes row-vector product `v * a`.

### <a name="val-spmvright"></a>`spmvRight`

```sml
val spmvRight : 'a RingCtx.ring_ctx -> 'a csr * 'a vector -> 'a vector
```

`spmvRight ctx (a, x)` computes column-vector product `a * x`.

## Markowitz LU, RREF, rank, nullspace, and exact solves over fields

### <a name="val-markowitzlu"></a>`markowitzLu`

```sml
val markowitzLu : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a lu_result
```

`markowitzLu bdg ctx a` computes exact Markowitz-pivoted sparse LU over field `ctx`.

**Raises** [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if fill exceeds `bdg`.

### <a name="val-echelonform"></a>`echelonForm`

```sml
val echelonForm : budget -> 'a RingCtx.field_ctx -> 'a csr -> {echelon : 'a csr, pivots : int vector, rank : int}
```

`echelonForm bdg ctx a` returns reduced row echelon form `{echelon, pivots, rank}` over field `ctx`.

**Equivalents** Magma `EchelonForm` on `SMat`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `'a csr` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-rank"></a>`rank`

```sml
val rank : budget -> 'a RingCtx.field_ctx -> 'a csr -> int
```

`rank bdg ctx a` computes exact rank of `a` over field `ctx`.

### <a name="val-det"></a>`det`

```sml
val det : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a
```

`det bdg ctx a` computes exact determinant of square `a` over field `ctx`.

**Raises** [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `a` is non-square.

### <a name="val-leftnullspace"></a>`leftNullspace`

```sml
val leftNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list
```

`leftNullspace bdg ctx a` computes a basis of `{v : v * a = 0}` as row vectors over field `ctx`.

**Equivalents** Magma `NullspaceMatrix` on `SMat`.

### <a name="val-rightnullspace"></a>`rightNullspace`

```sml
val rightNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list
```

`rightNullspace bdg ctx a` computes a basis of `{x : a * x = 0}` as column vectors over field `ctx`.

### <a name="val-solveleft"></a>`solveLeft`

```sml
val solveLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> 'a vector option
```

`solveLeft bdg ctx (a, b)` solves square invertible `x * a = b`, returning `SOME x` or `NONE` if singular.

### <a name="val-solveallleft"></a>`solveAllLeft`

```sml
val solveAllLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> {particular : 'a vector, nullBasis : 'a vector list} option
```

`solveAllLeft bdg ctx (a, b)` returns `SOME {particular, nullBasis}` for general `x * a = b`, or `NONE` if inconsistent.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveallleft.particular"></a>`particular` | `'a vector` |  |
| <a name="fld-solveallleft.nullbasis"></a>`nullBasis` | `'a vector list` |  |

## Structured Gaussian elimination, Wiedemann, and Dixon lifting

### <a name="val-structuredge"></a>`structuredGe`

```sml
val structuredGe : budget -> 'a RingCtx.field_ctx -> 'a csr -> {reduced : 'a csr, elimOrder : int vector}
```

`structuredGe bdg ctx a` performs fill-bounded structured Gaussian elimination returning reduced active core and eliminated row order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-structuredge.reduced"></a>`reduced` | `'a csr` |  |
| <a name="fld-structuredge.elimorder"></a>`elimOrder` | `int vector` |  |

### <a name="val-wiedemannsolveleft"></a>`wiedemannSolveLeft`

```sml
val wiedemannSolveLeft : budget -> 'a RingCtx.field_ctx -> Random.gen * 'a csr * 'a vector -> 'a vector option * Random.gen
```

`wiedemannSolveLeft bdg ctx (rng, a, b)` solves square invertible `x * a = b` via Las Vegas scalar Wiedemann with exact check.

### <a name="val-blockwiedemannnullspaceleft"></a>`blockWiedemannNullspaceLeft`

```sml
val blockWiedemannNullspaceLeft :
    budget -> 'a RingCtx.field_ctx -> {blockSize : int, maxBasis : int}
    -> Random.gen * 'a csr -> 'a vector list * Random.gen
```

`blockWiedemannNullspaceLeft bdg ctx {blockSize, maxBasis} (rng, a)` computes verified left nullspace vectors via Block Wiedemann.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blockwiedemannnullspaceleft.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-blockwiedemannnullspaceleft.maxbasis"></a>`maxBasis` | `int` |  |

### <a name="val-blockwiedemanngf2nullspace"></a>`blockWiedemannGf2Nullspace`

```sml
val blockWiedemannGf2Nullspace :
    budget -> {maxBasis : int} -> Random.gen * bool csr -> bool vector list * Random.gen
```

`blockWiedemannGf2Nullspace bdg {maxBasis} (rng, a)` computes GF(2) left nullspace vectors via 64-bit bit-packed Block Wiedemann.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blockwiedemanngf2nullspace.maxbasis"></a>`maxBasis` | `int` |  |

### <a name="val-dixonsolveint"></a>`dixonSolveInt`

```sml
val dixonSolveInt : budget -> IntInf.int csr * IntInf.int vector -> Rational.t vector option
```

`dixonSolveInt bdg (a, b)` solves square invertible integer system `x * a = b` over `Q` via Dixon p-adic lifting.

### <a name="val-dixonsolverat"></a>`dixonSolveRat`

```sml
val dixonSolveRat : budget -> Rational.t csr * Rational.t vector -> Rational.t vector option
```

`dixonSolveRat bdg (a, b)` solves square invertible rational system `x * a = b` over `Q` via Dixon p-adic lifting.

## Sparse integer HNF, SNF, and modular solvers

### <a name="val-sparsehnfint"></a>`sparseHnfInt`

```sml
val sparseHnfInt : budget -> IntInf.int csr -> IntInf.int csr
```

`sparseHnfInt bdg a` computes exact row Hermite Normal Form of sparse integer matrix `a`.

**Equivalents** Magma `HermiteForm` on `SMat`.

### <a name="val-sparsesnfint"></a>`sparseSnfInt`

```sml
val sparseSnfInt : budget -> IntInf.int csr -> IntInf.int list
```

`sparseSnfInt bdg a` computes exact ascending elementary divisors `[d_1, ..., d_k]` (`d_1 | ... | d_k`) of sparse integer matrix `a`.

**Equivalents** Magma `ElementaryDivisors`, `SmithForm` on `SMat`.

### <a name="val-modularsolution"></a>`modularSolution`

```sml
val modularSolution : budget -> IntInf.int csr * IntInf.int vector * IntInf.int -> IntInf.int vector option
```

`modularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

**Equivalents** Magma `ModularSolution`.

---

<sub>Generated by runedoc from lib/sparse/exact/sparse\_exact\_core\_sig.sml; do not edit.</sub>
