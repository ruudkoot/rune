# signature COMM_ALG_BUDGET

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **COMM_ALG_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/commalg\_budget\_sig.sml](../../../../../lib/math/commalg/commalg_budget_sig.sml) |

## Synopsis

```sml
signature COMM_ALG_BUDGET
structure CommAlgBudget :> COMM_ALG_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CommAlgBudget`](../str/CommAlgBudget.md) |  | [lib/math/commalg/commalg\_budget.sml](../../../../../lib/math/commalg/commalg_budget.sml) |

Resource budgets for commutative algebra algorithms (F4, FGLM, Groebner
walk, primary decomposition, Mora standard bases, minimal free resolutions,
invariant theory, and differential operator factorization), pairing
[`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t) with sparse Macaulay matrix and Groebner ceilings.

**Equivalents** Magma `SetVerbose`, memory limits; Singular `option(prot)`.

## Interface

<pre>
signature COMM_ALG_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxspolys">maxSPolys</a> : int,
    <a href="#fld-t.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-t.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-t.maxnnz">maxNnz</a> : int,
    <a href="#fld-t.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-t.maxdegree">maxDegree</a> : int,
    <a href="#fld-t.maxterms">maxTerms</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-frommathbudget">fromMathBudget</a> : MathBudget.t -&gt; t
  val <a href="#val-togroebnerbudget">toGroebnerBudget</a> : t -&gt; GroebnerCtx.budget
  val <a href="#val-tosparsebudget">toSparseBudget</a> : t -&gt; SparseExactCore.budget
  val <a href="#val-checkmatrixdim">checkMatrixDim</a> : t * string * int * int -&gt; unit
  val <a href="#val-checkbasissize">checkBasisSize</a> : t * string * int -&gt; unit
  val <a href="#val-checkdegree">checkDegree</a> : t * string * int -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Explicit resource ceilings enforced across all `lib/math/commalg` engines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-t.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-t.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-t.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-t.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-t.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-t.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-t.maxterms"></a>`maxTerms` | `int` |  |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation commutative algebra budget.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`).

### <a name="val-frommathbudget"></a>`fromMathBudget`

```sml
val fromMathBudget : MathBudget.t -> t
```

`fromMathBudget mb` derives a commutative algebra budget bounded by `mb`.

### <a name="val-togroebnerbudget"></a>`toGroebnerBudget`

```sml
val toGroebnerBudget : t -> GroebnerCtx.budget
```

`toGroebnerBudget b` projects `b` to a [`GroebnerCtx.budget`](../../poly/sig/GROEBNER_CTX.md#type-budget).

### <a name="val-tosparsebudget"></a>`toSparseBudget`

```sml
val toSparseBudget : t -> SparseExactCore.budget
```

`toSparseBudget b` projects `b` to a [`SparseExactCore.budget`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-budget).

### <a name="val-checkmatrixdim"></a>`checkMatrixDim`

```sml
val checkMatrixDim : t * string * int * int -> unit
```

`checkMatrixDim (b, oper, rows, cols)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if matrix dimensions exceed `b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized dimensions.

### <a name="val-checkbasissize"></a>`checkBasisSize`

```sml
val checkBasisSize : t * string * int -> unit
```

`checkBasisSize (b, oper, sz)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `sz` exceeds `#maxBasisSize b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on oversized basis size.

### <a name="val-checkdegree"></a>`checkDegree`

```sml
val checkDegree : t * string * int -> unit
```

`checkDegree (b, oper, deg)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg` exceeds `#maxDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized degree.

---

<sub>Generated by runedoc from lib/math/commalg/commalg\_budget\_sig.sml; do not edit.</sub>
