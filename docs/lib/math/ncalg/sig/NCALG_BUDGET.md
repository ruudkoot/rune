# signature NCALG_BUDGET

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **NCALG_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/ncalg\_budget\_sig.sml](../../../../../lib/math/ncalg/ncalg_budget_sig.sml) |

## Synopsis

```sml
signature NCALG_BUDGET
structure NcalgBudget :> NCALG_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NcalgBudget`](../str/NcalgBudget.md) |  | [lib/math/ncalg/ncalg\_budget.sml](../../../../../lib/math/ncalg/ncalg_budget.sml) |

Resource budgets for non-commutative algebra and representation algorithms
paired with [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

Caps algebra dimensions, Bergman non-commutative Groebner basis degrees,
basis sizes, and overlap counts, projective resolution depths, Clifford
vector-space dimensions, and finite group orders to guarantee bounded memory
inside a 16 MiB fixed-heap VM.

**Equivalents** Magma V2.30 `DegreeLimit`, `HomologicalDimension`,
`CliffordAlgebra`.

## Contents

[Budget record](#budget-record) &middot;
[Builders and guards](#builders-and-guards)

## Interface

<pre>
signature NCALG_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-t.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-t.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-t.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-t.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-t.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-t.maxgrouporder">maxGroupOrder</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-withmath">withMath</a> : t * MathBudget.t -&gt; t
  val <a href="#val-checkalgdim">checkAlgDim</a> : t * string * int -&gt; unit
  val <a href="#val-checkgbdegree">checkGbDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkgbpolys">checkGbPolys</a> : t * string * int -&gt; unit
  val <a href="#val-checkgboverlaps">checkGbOverlaps</a> : t * string * int -&gt; unit
  val <a href="#val-checkresolutiondeg">checkResolutionDeg</a> : t * string * int -&gt; unit
  val <a href="#val-checkclifforddim">checkCliffordDim</a> : t * string * int -&gt; unit
  val <a href="#val-checkgrouporder">checkGroupOrder</a> : t * string * int -&gt; unit
end
</pre>

## Budget record

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit resource ceilings enforced across algebra and representation algorithms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying arithmetic, polynomial, and dense matrix budget. |
| <a name="fld-t.maxalgdim"></a>`maxAlgDim` | `int` | Maximum finite algebra dimension for structure-constant and enveloping algebras. |
| <a name="fld-t.maxgbdegree"></a>`maxGbDegree` | `int` | Maximum total word degree in Bergman non-commutative Groebner basis completion. |
| <a name="fld-t.maxgbpolys"></a>`maxGbPolys` | `int` | Maximum polynomials retained in a non-commutative Groebner basis. |
| <a name="fld-t.maxgboverlaps"></a>`maxGbOverlaps` | `int` | Maximum overlap ambiguities processed during non-commutative Buchberger completion. |
| <a name="fld-t.maxresolutiondeg"></a>`maxResolutionDeg` | `int` | Maximum homological degree in projective resolutions, Ext, Tor, and A-infinity maps. |
| <a name="fld-t.maxclifforddim"></a>`maxCliffordDim` | `int` | Maximum quadratic-space dimension `n` for Clifford algebra `Cl(V, Q)` of dim `2^n`. |
| <a name="fld-t.maxgrouporder"></a>`maxGroupOrder` | `int` | Maximum finite group order for dense group algebras, class sums, and character tables. |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget balanced for interactive and library algebra computations.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM.

## Builders and guards

### <a name="val-withmath"></a>`withMath`

```sml
val withMath : t * MathBudget.t -> t
```

`withMath (b, m)` replaces the underlying [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t) field of `b` with `m`.

### <a name="val-checkalgdim"></a>`checkAlgDim`

```sml
val checkAlgDim : t * string * int -> unit
```

`checkAlgDim (b, oper, d)` checks `0 <= d <= #maxAlgDim b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `d < 0` or `d > #maxAlgDim b`.

### <a name="val-checkgbdegree"></a>`checkGbDegree`

```sml
val checkGbDegree : t * string * int -> unit
```

`checkGbDegree (b, oper, deg)` checks `0 <= deg <= #maxGbDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 0` or `deg > #maxGbDegree b`.

### <a name="val-checkgbpolys"></a>`checkGbPolys`

```sml
val checkGbPolys : t * string * int -> unit
```

`checkGbPolys (b, oper, n)` checks `0 <= n <= #maxGbPolys b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxGbPolys b`.

### <a name="val-checkgboverlaps"></a>`checkGbOverlaps`

```sml
val checkGbOverlaps : t * string * int -> unit
```

`checkGbOverlaps (b, oper, n)` checks `0 <= n <= #maxGbOverlaps b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxGbOverlaps b`.

### <a name="val-checkresolutiondeg"></a>`checkResolutionDeg`

```sml
val checkResolutionDeg : t * string * int -> unit
```

`checkResolutionDeg (b, oper, deg)` checks `0 <= deg <= #maxResolutionDeg b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 0` or `deg > #maxResolutionDeg b`.

### <a name="val-checkclifforddim"></a>`checkCliffordDim`

```sml
val checkCliffordDim : t * string * int -> unit
```

`checkCliffordDim (b, oper, n)` checks `0 <= n <= #maxCliffordDim b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxCliffordDim b`.

### <a name="val-checkgrouporder"></a>`checkGroupOrder`

```sml
val checkGroupOrder : t * string * int -> unit
```

`checkGroupOrder (b, oper, n)` checks `0 <= n <= #maxGroupOrder b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxGroupOrder b`.

---

<sub>Generated by runedoc from lib/math/ncalg/ncalg\_budget\_sig.sml; do not edit.</sub>
