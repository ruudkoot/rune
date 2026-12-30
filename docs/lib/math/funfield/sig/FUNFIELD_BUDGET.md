# signature FUNFIELD_BUDGET

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **FUNFIELD_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/funfield\_budget\_sig.sml](../../../../../lib/math/funfield/funfield_budget_sig.sml) |

## Synopsis

```sml
signature FUNFIELD_BUDGET
structure FunFieldBudget :> FUNFIELD_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FunFieldBudget`](../str/FunFieldBudget.md) |  | [lib/math/funfield/funfield\_budget.sml](../../../../../lib/math/funfield/funfield_budget.sml) |

Explicit resource budgets for rational and algebraic function fields,
maximal orders, place enumeration, local expansions, Riemann-Roch spaces,
class groups, class field theory, Witt vectors, and Drinfeld modules.

**Equivalents** Magma V2.30 H45/H46/H47 `SetVerbose`, `SetMemoryLimit`.

## Contents

[Budget record](#budget-record) &middot;
[Conversions and guards](#conversions-and-guards)

## Interface

<pre>
signature FUNFIELD_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxextensiondegree">maxExtensionDegree</a> : int,
    <a href="#fld-t.maxpolydegree">maxPolyDegree</a> : int,
    <a href="#fld-t.maxorderiters">maxOrderIters</a> : int,
    <a href="#fld-t.maxplaces">maxPlaces</a> : int,
    <a href="#fld-t.maxseriesprec">maxSeriesPrec</a> : int,
    <a href="#fld-t.maxriemannrochdim">maxRiemannRochDim</a> : int,
    <a href="#fld-t.maxclassgroupiters">maxClassGroupIters</a> : int,
    <a href="#fld-t.maxwittlength">maxWittLength</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-frommathbudget">fromMathBudget</a> : MathBudget.t -&gt; t
  val <a href="#val-checkextensiondegree">checkExtensionDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkpolydegree">checkPolyDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkorderiters">checkOrderIters</a> : t * string * int -&gt; unit
  val <a href="#val-checkplaces">checkPlaces</a> : t * string * int -&gt; unit
  val <a href="#val-checkseriesprec">checkSeriesPrec</a> : t * string * int -&gt; unit
  val <a href="#val-checkwittlength">checkWittLength</a> : t * string * int -&gt; unit
end
</pre>

## Budget record

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxExtensionDegree : int,
  maxPolyDegree : int,
  maxOrderIters : int,
  maxPlaces : int,
  maxSeriesPrec : int,
  maxRiemannRochDim : int,
  maxClassGroupIters : int,
  maxWittLength : int
}
```

Explicit ceilings enforced across all `lib/math/funfield` engines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying generic mathematical budget. |
| <a name="fld-t.maxextensiondegree"></a>`maxExtensionDegree` | `int` | Maximum algebraic extension degree `[F : K(x)]`. |
| <a name="fld-t.maxpolydegree"></a>`maxPolyDegree` | `int` | Maximum univariate or total polynomial degree. |
| <a name="fld-t.maxorderiters"></a>`maxOrderIters` | `int` | Maximum Round-2 / Montes enlargement iterations. |
| <a name="fld-t.maxplaces"></a>`maxPlaces` | `int` | Maximum places or base polynomials enumerated. |
| <a name="fld-t.maxseriesprec"></a>`maxSeriesPrec` | `int` | Maximum local power/Puiseux expansion precision. |
| <a name="fld-t.maxriemannrochdim"></a>`maxRiemannRochDim` | `int` | Maximum Riemann-Roch or lattice dimension. |
| <a name="fld-t.maxclassgroupiters"></a>`maxClassGroupIters` | `int` | Maximum class-group relation search iterations. |
| <a name="fld-t.maxwittlength"></a>`maxWittLength` | `int` | Maximum finite Witt vector length `n`. |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget for function field computations.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`).

## Conversions and guards

### <a name="val-frommathbudget"></a>`fromMathBudget`

```sml
val fromMathBudget : MathBudget.t -> t
```

`fromMathBudget mb` derives a function-field budget bounded by `mb`.

### <a name="val-checkextensiondegree"></a>`checkExtensionDegree`

```sml
val checkExtensionDegree : t * string * int -> unit
```

`checkExtensionDegree (b, oper, deg)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 1` or `deg > #maxExtensionDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on non-positive or oversized extension degree.

### <a name="val-checkpolydegree"></a>`checkPolyDegree`

```sml
val checkPolyDegree : t * string * int -> unit
```

`checkPolyDegree (b, oper, deg)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg < 0` or `deg > #maxPolyDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized polynomial degree.

### <a name="val-checkorderiters"></a>`checkOrderIters`

```sml
val checkOrderIters : t * string * int -> unit
```

`checkOrderIters (b, oper, iters)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `iters < 0` or `iters > #maxOrderIters b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized iteration count.

### <a name="val-checkplaces"></a>`checkPlaces`

```sml
val checkPlaces : t * string * int -> unit
```

`checkPlaces (b, oper, count)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `count < 0` or `count > #maxPlaces b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized place count.

### <a name="val-checkseriesprec"></a>`checkSeriesPrec`

```sml
val checkSeriesPrec : t * string * int -> unit
```

`checkSeriesPrec (b, oper, prec)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `prec < 0` or `prec > #maxSeriesPrec b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or oversized expansion precision.

### <a name="val-checkwittlength"></a>`checkWittLength`

```sml
val checkWittLength : t * string * int -> unit
```

`checkWittLength (b, oper, len)` raises [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `len < 1` or `len > #maxWittLength b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on non-positive or oversized Witt length.

---

<sub>Generated by runedoc from lib/math/funfield/funfield\_budget\_sig.sml; do not edit.</sub>
