# signature SPARSE_MAT_BRIDGE

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **SPARSE_MAT_BRIDGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/sparse\_mat\_bridge\_sig.sml](../../../../../lib/math/linalg/sparse_mat_bridge_sig.sml) |

## Synopsis

```sml
signature SPARSE_MAT_BRIDGE
structure SparseMatBridge :> SPARSE_MAT_BRIDGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseMatBridge`](../str/SparseMatBridge.md) | Interoperability bridge between dense [`IntMat`](../str/IntMat.md), [`RatMat`](../str/RatMat.md), and [`MatCtx`](../str/MatCtx.md) matrices and exact sparse `SparseExactCore.csr` matrices, plus Magma-style row-vector sparse matrix helpers (Magma V2.30 Chapter `H28`). | [lib/math/linalg/sparse\_mat\_bridge.sml](../../../../../lib/math/linalg/sparse_mat_bridge.sml) |

Interoperability bridge between dense [`IntMat`](../str/IntMat.md), [`RatMat`](../str/RatMat.md), and [`MatCtx`](../str/MatCtx.md)
matrices and exact sparse [`SparseExactCore.csr`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-csr) matrices, plus Magma-style
row-vector sparse matrix helpers.

Follows Rune's global Magma/GAP row-vector convention: row spaces, left
kernels (`v * A = 0`), left linear solves (`x * A = b`), row Hermite Normal
Form, ascending Smith elementary divisors, block diagonal joins, and
Kronecker products.

**Equivalents** Magma V2.30 `H28` (`SparseMatrix`, `Matrix`, `Density`,
`DiagonalJoin`, `KroneckerProduct`, `VerticalJoin`, `HorizontalJoin`,
`Submatrix`, `EchelonForm`, `Rank`, `NullspaceMatrix`, `RowSpace`,
`Solution`, `HermiteForm`, `SmithForm`, `ElementaryDivisors`,
`ModularSolution`).

## Contents

[Dense / sparse lossless conversions](#dense--sparse-lossless-conversions) &middot;
[Structural sparse constructors and combinators](#structural-sparse-constructors-and-combinators) &middot;
[Exact sparse linear algebra helpers (Magma row convention)](#exact-sparse-linear-algebra-helpers-magma-row-convention)

## Interface

<pre>
signature SPARSE_MAT_BRIDGE =
sig
  val <a href="#val-intmattocsr">intMatToCsr</a> : IntMat.t -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-csrtointmat">csrToIntMat</a> : IntInf.int SparseExactCore.csr -&gt; IntMat.t
  val <a href="#val-ratmattocsr">ratMatToCsr</a> : RatMat.t -&gt; Rational.t SparseExactCore.csr
  val <a href="#val-csrtoratmat">csrToRatMat</a> : Rational.t SparseExactCore.csr -&gt; RatMat.t
  val <a href="#val-matctxtocsr">matCtxToCsr</a> : 'a RingCtx.ring_ctx -&gt; 'a MatCtx.mat -&gt; 'a SparseExactCore.csr
  val <a href="#val-matctxtocsrdims">matCtxToCsrDims</a> : 'a RingCtx.ring_ctx -&gt; int * int * 'a MatCtx.mat -&gt; 'a SparseExactCore.csr
  val <a href="#val-csrtomatctx">csrToMatCtx</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr -&gt; 'a MatCtx.mat
  val <a href="#val-intcsrtoratcsr">intCsrToRatCsr</a> : IntInf.int SparseExactCore.csr -&gt; Rational.t SparseExactCore.csr
  val <a href="#val-cleardenomcsr">clearDenomCsr</a> : Rational.t SparseExactCore.csr -&gt; IntInf.int SparseExactCore.csr * IntInf.int
  val <a href="#val-zero">zero</a> : 'a RingCtx.ring_ctx -&gt; int * int -&gt; 'a SparseExactCore.csr
  val <a href="#val-identity">identity</a> : 'a RingCtx.ring_ctx -&gt; int -&gt; 'a SparseExactCore.csr
  val <a href="#val-diagonal">diagonal</a> : 'a RingCtx.ring_ctx -&gt; 'a vector -&gt; 'a SparseExactCore.csr
  val <a href="#val-density">density</a> : 'a SparseExactCore.csr -&gt; Rational.t
  val <a href="#val-equal">equal</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr * 'a SparseExactCore.csr -&gt; bool
  val <a href="#val-directsum">directSum</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr list -&gt; 'a SparseExactCore.csr
  val <a href="#val-kronecker">kronecker</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr * 'a SparseExactCore.csr -&gt; 'a SparseExactCore.csr
  val <a href="#val-verticaljoin">verticalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr list -&gt; 'a SparseExactCore.csr
  val <a href="#val-horizontaljoin">horizontalJoin</a> : 'a RingCtx.ring_ctx -&gt; 'a SparseExactCore.csr list -&gt; 'a SparseExactCore.csr
  val <a href="#val-submatrix">submatrix</a> :
      'a RingCtx.ring_ctx
      -&gt; 'a SparseExactCore.csr * {<a href="#fld-submatrix.rowstart">rowStart</a> : int, <a href="#fld-submatrix.numrows">numRows</a> : int, <a href="#fld-submatrix.colstart">colStart</a> : int, <a href="#fld-submatrix.numcols">numCols</a> : int}
      -&gt; 'a SparseExactCore.csr
  val <a href="#val-rank">rank</a> : SparseExactCore.budget -&gt; 'a RingCtx.field_ctx -&gt; 'a SparseExactCore.csr -&gt; int
  val <a href="#val-echelonform">echelonForm</a> :
      SparseExactCore.budget -&gt; 'a RingCtx.field_ctx -&gt; 'a SparseExactCore.csr
      -&gt; {<a href="#fld-echelonform.echelon">echelon</a> : 'a SparseExactCore.csr, <a href="#fld-echelonform.pivots">pivots</a> : int vector, <a href="#fld-echelonform.rank">rank</a> : int}
  val <a href="#val-rowspace">rowSpace</a> : SparseExactCore.budget -&gt; 'a RingCtx.field_ctx -&gt; 'a SparseExactCore.csr -&gt; 'a SparseExactCore.csr
  val <a href="#val-leftkernel">leftKernel</a> : SparseExactCore.budget -&gt; 'a RingCtx.field_ctx -&gt; 'a SparseExactCore.csr -&gt; 'a SparseExactCore.csr
  val <a href="#val-solveleft">solveLeft</a> :
      SparseExactCore.budget -&gt; 'a RingCtx.field_ctx
      -&gt; 'a SparseExactCore.csr * 'a vector -&gt; 'a vector option
  val <a href="#val-solveallleft">solveAllLeft</a> :
      SparseExactCore.budget -&gt; 'a RingCtx.field_ctx
      -&gt; 'a SparseExactCore.csr * 'a vector
      -&gt; {<a href="#fld-solveallleft.particular">particular</a> : 'a vector, <a href="#fld-solveallleft.nullbasis">nullBasis</a> : 'a vector list} option
  val <a href="#val-solvematleft">solveMatLeft</a> :
      SparseExactCore.budget -&gt; 'a RingCtx.field_ctx
      -&gt; 'a SparseExactCore.csr * 'a SparseExactCore.csr -&gt; 'a SparseExactCore.csr option
  val <a href="#val-hnfint">hnfInt</a> : SparseExactCore.budget -&gt; IntInf.int SparseExactCore.csr -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-snfint">snfInt</a> : SparseExactCore.budget -&gt; IntInf.int SparseExactCore.csr -&gt; IntInf.int list
  val <a href="#val-leftkernelint">leftKernelInt</a> : SparseExactCore.budget -&gt; IntInf.int SparseExactCore.csr -&gt; IntInf.int SparseExactCore.csr
  val <a href="#val-modularsolution">modularSolution</a> :
      SparseExactCore.budget
      -&gt; IntInf.int SparseExactCore.csr * IntInf.int vector * IntInf.int
      -&gt; IntInf.int vector option
end
</pre>

## Dense / sparse lossless conversions

### <a name="val-intmattocsr"></a>`intMatToCsr`

```sml
val intMatToCsr : IntMat.t -> IntInf.int SparseExactCore.csr
```

`intMatToCsr m` converts dense integer matrix `m` losslessly into a canonical CSR matrix.

**Equivalents** Magma V2.30 `SparseMatrix`.

### <a name="val-csrtointmat"></a>`csrToIntMat`

```sml
val csrToIntMat : IntInf.int SparseExactCore.csr -> IntMat.t
```

`csrToIntMat m` converts sparse integer matrix `m` into a dense [`IntMat.t`](../sig/INT_MAT.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Matrix`.

### <a name="val-ratmattocsr"></a>`ratMatToCsr`

```sml
val ratMatToCsr : RatMat.t -> Rational.t SparseExactCore.csr
```

`ratMatToCsr m` converts dense rational matrix `m` losslessly into a canonical CSR matrix.

**Equivalents** Magma V2.30 `SparseMatrix`.

### <a name="val-csrtoratmat"></a>`csrToRatMat`

```sml
val csrToRatMat : Rational.t SparseExactCore.csr -> RatMat.t
```

`csrToRatMat m` converts sparse rational matrix `m` into a dense [`RatMat.t`](../sig/RAT_MAT.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Matrix`.

### <a name="val-matctxtocsr"></a>`matCtxToCsr`

```sml
val matCtxToCsr : 'a RingCtx.ring_ctx -> 'a MatCtx.mat -> 'a SparseExactCore.csr
```

`matCtxToCsr ctx m` converts dense `'a MatCtx.mat` `m` over `ctx` into a CSR matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows.

**Equivalents** Magma V2.30 `SparseMatrix`.

### <a name="val-matctxtocsrdims"></a>`matCtxToCsrDims`

```sml
val matCtxToCsrDims : 'a RingCtx.ring_ctx -> int * int * 'a MatCtx.mat -> 'a SparseExactCore.csr
```

`matCtxToCsrDims ctx (r, c, m)` converts an `r`\-by-`c` dense `'a MatCtx.mat` (preserving `0`\-row dimensions) into CSR.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `m` does not match `(r, c)`.

### <a name="val-csrtomatctx"></a>`csrToMatCtx`

```sml
val csrToMatCtx : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr -> 'a MatCtx.mat
```

`csrToMatCtx ctx m` converts CSR matrix `m` over `ctx` into a dense `'a MatCtx.mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Matrix`.

### <a name="val-intcsrtoratcsr"></a>`intCsrToRatCsr`

```sml
val intCsrToRatCsr : IntInf.int SparseExactCore.csr -> Rational.t SparseExactCore.csr
```

`intCsrToRatCsr m` embeds an integer CSR matrix into a rational CSR matrix.

### <a name="val-cleardenomcsr"></a>`clearDenomCsr`

```sml
val clearDenomCsr : Rational.t SparseExactCore.csr -> IntInf.int SparseExactCore.csr * IntInf.int
```

`clearDenomCsr m` returns `(intCsr, denom)` with `m = (1/denom) * intCsr` and `denom > 0`.

## Structural sparse constructors and combinators

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a RingCtx.ring_ctx -> int * int -> 'a SparseExactCore.csr
```

`zero ctx (r, c)` constructs the `r`\-by-`c` zero CSR matrix over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0` or `c < 0`.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a RingCtx.ring_ctx -> int -> 'a SparseExactCore.csr
```

`identity ctx n` constructs the `n`\-by-`n` sparse identity matrix over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `ScalarMatrix`.

### <a name="val-diagonal"></a>`diagonal`

```sml
val diagonal : 'a RingCtx.ring_ctx -> 'a vector -> 'a SparseExactCore.csr
```

`diagonal ctx ds` builds a sparse square diagonal matrix from vector `ds` over `ctx`.

**Equivalents** Magma V2.30 `DiagonalMatrix`.

### <a name="val-density"></a>`density`

```sml
val density : 'a SparseExactCore.csr -> Rational.t
```

`density m` returns the exact rational fill density `nnz / (rows * cols)` (`0` when empty).

**Equivalents** Magma V2.30 `Density`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> bool
```

`equal ctx (a, b)` tests exact equality of two CSR matrices over `ctx`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr
```

`directSum ctx mats` forms the block-diagonal direct sum of sparse matrices `mats`.

**Equivalents** Magma V2.30 `DiagonalJoin`.

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr
```

`kronecker ctx (a, b)` computes the exact sparse Kronecker tensor product `a (x) b`.

**Equivalents** Magma V2.30 `KroneckerProduct`.

### <a name="val-verticaljoin"></a>`verticalJoin`

```sml
val verticalJoin : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr
```

`verticalJoin ctx mats` stacks sparse matrices with equal column count vertically.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if column counts differ.

**Equivalents** Magma V2.30 `VerticalJoin`.

### <a name="val-horizontaljoin"></a>`horizontalJoin`

```sml
val horizontalJoin : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr
```

`horizontalJoin ctx mats` concatenates sparse matrices with equal row count horizontally.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if row counts differ.

**Equivalents** Magma V2.30 `HorizontalJoin`.

### <a name="val-submatrix"></a>`submatrix`

```sml
val submatrix :
    'a RingCtx.ring_ctx
    -> 'a SparseExactCore.csr * {rowStart : int, numRows : int, colStart : int, numCols : int}
    -> 'a SparseExactCore.csr
```

`submatrix ctx (m, spec)` extracts the submatrix starting at `(rowStart, colStart)` of size `(numRows, numCols)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the slice lies outside `m`.

**Equivalents** Magma V2.30 `Submatrix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-submatrix.rowstart"></a>`rowStart` | `int` |  |
| <a name="fld-submatrix.numrows"></a>`numRows` | `int` |  |
| <a name="fld-submatrix.colstart"></a>`colStart` | `int` |  |
| <a name="fld-submatrix.numcols"></a>`numCols` | `int` |  |

## Exact sparse linear algebra helpers (Magma row convention)

### <a name="val-rank"></a>`rank`

```sml
val rank : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> int
```

`rank bdg ctx a` returns the exact rank of sparse matrix `a` over field `ctx`.

**Equivalents** Magma V2.30 `Rank`.

### <a name="val-echelonform"></a>`echelonForm`

```sml
val echelonForm :
    SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr
    -> {echelon : 'a SparseExactCore.csr, pivots : int vector, rank : int}
```

`echelonForm bdg ctx a` computes reduced row echelon form `{echelon, pivots, rank}` over field `ctx`.

**Equivalents** Magma V2.30 `EchelonForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echelonform.echelon"></a>`echelon` | `'a SparseExactCore.csr` |  |
| <a name="fld-echelonform.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-echelonform.rank"></a>`rank` | `int` |  |

### <a name="val-rowspace"></a>`rowSpace`

```sml
val rowSpace : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr
```

`rowSpace bdg ctx a` returns a canonical RREF row-basis CSR matrix of `im(v |-> v * a)`.

**Equivalents** Magma V2.30 `RowSpace`, `Image`.

### <a name="val-leftkernel"></a>`leftKernel`

```sml
val leftKernel : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr
```

`leftKernel bdg ctx a` returns a row-basis CSR matrix of the left kernel `{v : v * a = 0}` over field `ctx`.

**Equivalents** Magma V2.30 `NullspaceMatrix`, `KernelMatrix`.

### <a name="val-solveleft"></a>`solveLeft`

```sml
val solveLeft :
    SparseExactCore.budget -> 'a RingCtx.field_ctx
    -> 'a SparseExactCore.csr * 'a vector -> 'a vector option
```

`solveLeft bdg ctx (a, b)` finds one vector `x` satisfying `x * a = b` for rectangular `a`, or `NONE` if inconsistent.

**Equivalents** Magma V2.30 `Solution`.

### <a name="val-solveallleft"></a>`solveAllLeft`

```sml
val solveAllLeft :
    SparseExactCore.budget -> 'a RingCtx.field_ctx
    -> 'a SparseExactCore.csr * 'a vector
    -> {particular : 'a vector, nullBasis : 'a vector list} option
```

`solveAllLeft bdg ctx (a, b)` returns `{particular, nullBasis}` for `x * a = b`, or `NONE` if inconsistent.

**Equivalents** Magma V2.30 `Solution`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveallleft.particular"></a>`particular` | `'a vector` |  |
| <a name="fld-solveallleft.nullbasis"></a>`nullBasis` | `'a vector list` |  |

### <a name="val-solvematleft"></a>`solveMatLeft`

```sml
val solveMatLeft :
    SparseExactCore.budget -> 'a RingCtx.field_ctx
    -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr option
```

`solveMatLeft bdg ctx (a, b)` solves `X * a = b` for sparse right-hand side `b`, returning `SOME X` or `NONE`.

**Equivalents** Magma V2.30 `Solution`.

### <a name="val-hnfint"></a>`hnfInt`

```sml
val hnfInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr
```

`hnfInt bdg a` computes the exact row Hermite Normal Form of sparse integer matrix `a`.

**Equivalents** Magma V2.30 `HermiteForm`.

### <a name="val-snfint"></a>`snfInt`

```sml
val snfInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int list
```

`snfInt bdg a` returns the exact ascending positive Smith elementary divisors `d_1 | ... | d_k` of sparse integer `a`.

**Equivalents** Magma V2.30 `SmithForm`, `ElementaryDivisors`.

### <a name="val-leftkernelint"></a>`leftKernelInt`

```sml
val leftKernelInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr
```

`leftKernelInt bdg a` computes a saturated Z-basis (as rows) of `{v in Z^m : v * a = 0}` for sparse integer `a`.

**Equivalents** Magma V2.30 `NullspaceMatrix`, `KernelMatrix`.

### <a name="val-modularsolution"></a>`modularSolution`

```sml
val modularSolution :
    SparseExactCore.budget
    -> IntInf.int SparseExactCore.csr * IntInf.int vector * IntInf.int
    -> IntInf.int vector option
```

`modularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

**Equivalents** Magma V2.30 `ModularSolution`.

---

<sub>Generated by runedoc from lib/math/linalg/sparse\_mat\_bridge\_sig.sml; do not edit.</sub>
