# signature LIE_BUDGET

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **LIE_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/lie\_budget\_sig.sml](../../../../../lib/math/lie/lie_budget_sig.sml) |

## Synopsis

```sml
signature LIE_BUDGET
structure LieBudget :> LIE_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LieBudget`](../str/LieBudget.md) | Resource budgets for Lie theory, Coxeter systems, root data, quantum groups, Kac-Moody algebras, and representation algorithms paired with `MathBudget.t`. | [lib/math/lie/lie\_budget.sml](../../../../../lib/math/lie/lie_budget.sml) |

Resource budgets for Lie theory, Coxeter systems, root data, quantum groups,
Kac-Moody algebras, and representation algorithms paired with [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

Caps Lie algebra dimensions, root enumerations, Weyl/Coxeter orbit sizes,
PBW/Hall-Shirshov degrees, weight-diagram dimensions, Kazhdan-Lusztig
recursion lengths, and Kac-Moody root heights to guarantee bounded memory
inside a 16 MiB fixed-heap VM.

**Equivalents** Magma V2.30 `H104`\-`H114`, `H76`.

## Contents

[Budget record](#budget-record) &middot;
[Builders and guards](#builders-and-guards)

## Interface

<pre>
signature LIE_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxliedim">maxLieDim</a> : int,
    <a href="#fld-t.maxroots">maxRoots</a> : int,
    <a href="#fld-t.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-t.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-t.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-t.maxkllength">maxKlLength</a> : int,
    <a href="#fld-t.maxkmheight">maxKmHeight</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-withmath">withMath</a> : t * MathBudget.t -&gt; t
  val <a href="#val-checkliedim">checkLieDim</a> : t * string * int -&gt; unit
  val <a href="#val-checkroots">checkRoots</a> : t * string * int -&gt; unit
  val <a href="#val-checkweylorder">checkWeylOrder</a> : t * string * int -&gt; unit
  val <a href="#val-checkpbwdegree">checkPbwDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkweightdim">checkWeightDim</a> : t * string * int -&gt; unit
  val <a href="#val-checkkllength">checkKlLength</a> : t * string * int -&gt; unit
  val <a href="#val-checkkmheight">checkKmHeight</a> : t * string * int -&gt; unit
end
</pre>

## Budget record

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit resource ceilings enforced across Lie-theoretic and reductive-group algorithms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying arithmetic, polynomial, and dense matrix budget. |
| <a name="fld-t.maxliedim"></a>`maxLieDim` | `int` | Maximum finite Lie algebra dimension for structure-constant and Chevalley algebras. |
| <a name="fld-t.maxroots"></a>`maxRoots` | `int` | Maximum total roots generated in root systems or truncated Kac-Moody root sets. |
| <a name="fld-t.maxweylorder"></a>`maxWeylOrder` | `int` | Maximum Coxeter, Weyl, or reflection group elements enumerated in one query. |
| <a name="fld-t.maxpbwdegree"></a>`maxPbwDegree` | `int` | Maximum filtration or Hall/Shirshov degree in UEA, FP Lie, and quantum algebras. |
| <a name="fld-t.maxweightdim"></a>`maxWeightDim` | `int` | Maximum module dimension, weight count, or crystal vertex count in one query. |
| <a name="fld-t.maxkllength"></a>`maxKlLength` | `int` | Maximum Coxeter length or Bruhat interval size for Kazhdan-Lusztig recursion. |
| <a name="fld-t.maxkmheight"></a>`maxKmHeight` | `int` | Maximum root height for Kac-Moody Peterson/Berman-Moody and Weyl-Kac truncation. |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget balanced for interactive and library Lie theory.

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

### <a name="val-checkliedim"></a>`checkLieDim`

```sml
val checkLieDim : t * string * int -> unit
```

`checkLieDim (b, oper, d)` checks `0 <= d <= #maxLieDim b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `d < 0` or `d > #maxLieDim b`.

### <a name="val-checkroots"></a>`checkRoots`

```sml
val checkRoots : t * string * int -> unit
```

`checkRoots (b, oper, n)` checks `0 <= n <= #maxRoots b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxRoots b`.

### <a name="val-checkweylorder"></a>`checkWeylOrder`

```sml
val checkWeylOrder : t * string * int -> unit
```

`checkWeylOrder (b, oper, n)` checks `0 <= n <= #maxWeylOrder b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxWeylOrder b`.

### <a name="val-checkpbwdegree"></a>`checkPbwDegree`

```sml
val checkPbwDegree : t * string * int -> unit
```

`checkPbwDegree (b, oper, deg)` checks `0 <= deg <= #maxPbwDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 0` or `deg > #maxPbwDegree b`.

### <a name="val-checkweightdim"></a>`checkWeightDim`

```sml
val checkWeightDim : t * string * int -> unit
```

`checkWeightDim (b, oper, n)` checks `0 <= n <= #maxWeightDim b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxWeightDim b`.

### <a name="val-checkkllength"></a>`checkKlLength`

```sml
val checkKlLength : t * string * int -> unit
```

`checkKlLength (b, oper, n)` checks `0 <= n <= #maxKlLength b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxKlLength b`.

### <a name="val-checkkmheight"></a>`checkKmHeight`

```sml
val checkKmHeight : t * string * int -> unit
```

`checkKmHeight (b, oper, h)` checks `0 <= h <= #maxKmHeight b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `h < 0` or `h > #maxKmHeight b`.

---

<sub>Generated by runedoc from lib/math/lie/lie\_budget\_sig.sml; do not edit.</sub>
