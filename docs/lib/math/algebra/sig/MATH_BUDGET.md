# signature MATH_BUDGET

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **MATH_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_budget\_sig.sml](../../../../../lib/math/algebra/math_budget_sig.sml) |

## Synopsis

```sml
signature MATH_BUDGET
structure MathBudget :> MATH_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathBudget`](../str/MathBudget.md) |  | [lib/math/algebra/math\_budget.sml](../../../../../lib/math/algebra/math_budget.sml) |

Explicit resource budgets preventing DoS allocation across polynomial,
matrix, factoring, number-field, modular-form, and data-loading algorithms.

**Equivalents** PARI/GP `parisizemax`, `factorlimit`, `primelimit`.

## Contents

[Budget record](#budget-record) &middot;
[Guards](#guards)

## Interface

<pre>
signature MATH_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.maxbits">maxBits</a> : int,
    <a href="#fld-t.maxdegree">maxDegree</a> : int,
    <a href="#fld-t.maxmatrixdim">maxMatrixDim</a> : int,
    <a href="#fld-t.maxseriesterms">maxSeriesTerms</a> : int,
    <a href="#fld-t.maxiters">maxIters</a> : int,
    <a href="#fld-t.maxfactorwork">maxFactorWork</a> : int,
    <a href="#fld-t.maxdatabytes">maxDataBytes</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-checkbits">checkBits</a> : t * string * int -&gt; unit
  val <a href="#val-checkdegree">checkDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkmatrixdim">checkMatrixDim</a> : t * string * int * int -&gt; unit
  val <a href="#val-checkseriesterms">checkSeriesTerms</a> : t * string * int -&gt; unit
  val <a href="#val-checkdatabytes">checkDataBytes</a> : t * string * int -&gt; unit
end
</pre>

## Budget record

### <a name="type-t"></a>`t`

```sml
type t = {
  maxBits : int,
  maxDegree : int,
  maxMatrixDim : int,
  maxSeriesTerms : int,
  maxIters : int,
  maxFactorWork : int,
  maxDataBytes : int
}
```

Explicit ceilings enforced before large allocations or exponential searches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.maxbits"></a>`maxBits` | `int` | Maximum integer or working precision bit length. |
| <a name="fld-t.maxdegree"></a>`maxDegree` | `int` | Maximum polynomial or field extension degree. |
| <a name="fld-t.maxmatrixdim"></a>`maxMatrixDim` | `int` | Maximum dense matrix dimension (`rows` or `cols`). |
| <a name="fld-t.maxseriesterms"></a>`maxSeriesTerms` | `int` | Maximum power-series or q-expansion truncation order. |
| <a name="fld-t.maxiters"></a>`maxIters` | `int` | Maximum solver, lattice, or sieve iterations. |
| <a name="fld-t.maxfactorwork"></a>`maxFactorWork` | `int` | Maximum ECM/MPQS curve or relation budget. |
| <a name="fld-t.maxdatabytes"></a>`maxDataBytes` | `int` | Maximum external PARI data file size read into memory. |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget balanced for interactive and library use.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`).

## Guards

### <a name="val-checkbits"></a>`checkBits`

```sml
val checkBits : t * string * int -> unit
```

`checkBits (b, oper, bits)` raises [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `Budget` if `bits <= 0` or `bits > #maxBits b`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) when `bits` exceeds `#maxBits b` or is non-positive.

### <a name="val-checkdegree"></a>`checkDegree`

```sml
val checkDegree : t * string * int -> unit
```

`checkDegree (b, oper, deg)` raises [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 0` or `deg > #maxDegree b`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) when `deg` is negative or exceeds `#maxDegree b`.

### <a name="val-checkmatrixdim"></a>`checkMatrixDim`

```sml
val checkMatrixDim : t * string * int * int -> unit
```

`checkMatrixDim (b, oper, r, c)` raises [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) if `r` or `c` is negative or exceeds `#maxMatrixDim b`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) on negative or oversized dimensions.

### <a name="val-checkseriesterms"></a>`checkSeriesTerms`

```sml
val checkSeriesTerms : t * string * int -> unit
```

`checkSeriesTerms (b, oper, n)` raises [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) if `n < 0` or `n > #maxSeriesTerms b`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) on negative or oversized series order.

### <a name="val-checkdatabytes"></a>`checkDataBytes`

```sml
val checkDataBytes : t * string * int -> unit
```

`checkDataBytes (b, oper, n)` raises [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxDataBytes b`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) when a data size is negative or exceeds `#maxDataBytes b`.

---

<sub>Generated by runedoc from lib/math/algebra/math\_budget\_sig.sml; do not edit.</sub>
