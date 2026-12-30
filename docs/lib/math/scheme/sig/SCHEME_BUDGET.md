# signature SCHEME_BUDGET

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **SCHEME_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/scheme\_budget\_sig.sml](../../../../../lib/math/scheme/scheme_budget_sig.sml) |

## Synopsis

```sml
signature SCHEME_BUDGET
structure SchemeBudget :> SCHEME_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SchemeBudget`](../str/SchemeBudget.md) |  | [lib/math/scheme/scheme\_budget.sml](../../../../../lib/math/scheme/scheme_budget.sml) |

Explicit resource ceilings for algebraic geometry engines across schemes,
sheaves, curves, surfaces, Riemann surfaces, and toric varieties.

Pairs [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t) with bounds on ambient dimension, polynomial degree,
Groebner basis size, blowup depth, sheaf twist range, point searches,
certified ball precision, quadrature nodes, and toric fan cones so
exponential workloads halt cleanly inside 16 MiB fixed-heap VMs.

**Equivalents** Magma V2.30 `SetVerbose`, `SetMemoryLimit`.

## Contents

[Types](#types) &middot;
[Standard presets](#standard-presets) &middot;
[Conversions and guards](#conversions-and-guards)

## Interface

<pre>
signature SCHEME_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-t.maxdegree">maxDegree</a> : int,
    <a href="#fld-t.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-t.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-t.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-t.maxpoints">maxPoints</a> : int,
    <a href="#fld-t.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-t.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-t.maxfancones">maxFanCones</a> : int
  }
  type <a href="#type-comm_alg_budget">comm_alg_budget</a> = {
    <a href="#fld-comm_alg_budget.math">math</a> : MathBudget.t,
    <a href="#fld-comm_alg_budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-comm_alg_budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-comm_alg_budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-comm_alg_budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-comm_alg_budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-comm_alg_budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-comm_alg_budget.maxterms">maxTerms</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-frommathbudget">fromMathBudget</a> : MathBudget.t -&gt; t
  val <a href="#val-tocommalgbudget">toCommAlgBudget</a> : t -&gt; comm_alg_budget
  val <a href="#val-topolytopebudget">toPolytopeBudget</a> : t -&gt; PolytopeBudget.t
  val <a href="#val-tofunfieldbudget">toFunFieldBudget</a> : t -&gt; FunFieldBudget.t
  val <a href="#val-togroebnerbudget">toGroebnerBudget</a> : t -&gt; GroebnerCtx.budget
  val <a href="#val-validate">validate</a> : t * string -&gt; unit
  val <a href="#val-checkambientdim">checkAmbientDim</a> : t * string * int -&gt; unit
  val <a href="#val-checkdegree">checkDegree</a> : t * string * int -&gt; unit
  val <a href="#val-checkblowupsteps">checkBlowupSteps</a> : t * string * int -&gt; unit
  val <a href="#val-checktwistrange">checkTwistRange</a> : t * string * int -&gt; unit
  val <a href="#val-checkpoints">checkPoints</a> : t * string * int -&gt; unit
  val <a href="#val-checkprecisionbits">checkPrecisionBits</a> : t * string * int -&gt; unit
  val <a href="#val-checkfancones">checkFanCones</a> : t * string * int -&gt; unit
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxAmbientDim : int,
  maxDegree : int,
  maxBasisSize : int,
  maxBlowupSteps : int,
  maxTwistRange : int,
  maxPoints : int,
  maxPrecisionBits : int,
  maxQuadratureNodes : int,
  maxFanCones : int
}
```

Explicit resource ceilings enforced across all `lib/math/scheme` engines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying generic mathematical budget. |
| <a name="fld-t.maxambientdim"></a>`maxAmbientDim` | `int` | Maximum ambient affine, projective, or lattice dimension. |
| <a name="fld-t.maxdegree"></a>`maxDegree` | `int` | Maximum total polynomial or linear-system degree. |
| <a name="fld-t.maxbasissize"></a>`maxBasisSize` | `int` | Maximum Groebner basis or generating set size. |
| <a name="fld-t.maxblowupsteps"></a>`maxBlowupSteps` | `int` | Maximum iterated point or center blowup steps. |
| <a name="fld-t.maxtwistrange"></a>`maxTwistRange` | `int` | Maximum Serre twist range span for sheaf cohomology tables. |
| <a name="fld-t.maxpoints"></a>`maxPoints` | `int` | Maximum rational or geometric points enumerated. |
| <a name="fld-t.maxprecisionbits"></a>`maxPrecisionBits` | `int` | Maximum certified `ComplexBall` working precision in bits. |
| <a name="fld-t.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` | Maximum numerical integration nodes per period path. |
| <a name="fld-t.maxfancones"></a>`maxFanCones` | `int` | Maximum cones produced during toric fan subdivision. |

### <a name="type-comm_alg_budget"></a>`comm_alg_budget`

```sml
type comm_alg_budget = {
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

Commutative-algebra budget record matching [`COMM_ALG_BUDGET.t`](../../commalg/sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comm_alg_budget.math"></a>`math` | `MathBudget.t` | Underlying generic mathematical budget. |
| <a name="fld-comm_alg_budget.maxspolys"></a>`maxSPolys` | `int` | Maximum S-polynomials reduced. |
| <a name="fld-comm_alg_budget.maxmatrixrows"></a>`maxMatrixRows` | `int` | Maximum Macaulay matrix rows. |
| <a name="fld-comm_alg_budget.maxmatrixcols"></a>`maxMatrixCols` | `int` | Maximum Macaulay matrix columns. |
| <a name="fld-comm_alg_budget.maxnnz"></a>`maxNnz` | `int` | Maximum sparse nonzeros. |
| <a name="fld-comm_alg_budget.maxbasissize"></a>`maxBasisSize` | `int` | Maximum Groebner basis elements. |
| <a name="fld-comm_alg_budget.maxdegree"></a>`maxDegree` | `int` | Maximum polynomial degree. |
| <a name="fld-comm_alg_budget.maxterms"></a>`maxTerms` | `int` | Maximum polynomial term count. |

## Standard presets

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget for interactive algebraic geometry.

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

`fromMathBudget mb` derives a scheme budget bounded by `mb`.

### <a name="val-tocommalgbudget"></a>`toCommAlgBudget`

```sml
val toCommAlgBudget : t -> comm_alg_budget
```

`toCommAlgBudget b` projects `b` to a [`COMM_ALG_BUDGET.t`](../../commalg/sig/COMM_ALG_BUDGET.md#type-t) record.

### <a name="val-topolytopebudget"></a>`toPolytopeBudget`

```sml
val toPolytopeBudget : t -> PolytopeBudget.t
```

`toPolytopeBudget b` projects `b` to a [`PolytopeBudget.t`](../../polytope/sig/POLYTOPE_BUDGET.md#type-t).

### <a name="val-tofunfieldbudget"></a>`toFunFieldBudget`

```sml
val toFunFieldBudget : t -> FunFieldBudget.t
```

`toFunFieldBudget b` projects `b` to a [`FunFieldBudget.t`](../../funfield/sig/FUNFIELD_BUDGET.md#type-t).

### <a name="val-togroebnerbudget"></a>`toGroebnerBudget`

```sml
val toGroebnerBudget : t -> GroebnerCtx.budget
```

`toGroebnerBudget b` projects `b` to a [`GroebnerCtx.budget`](../../poly/sig/GROEBNER_CTX.md#type-budget).

### <a name="val-validate"></a>`validate`

```sml
val validate : t * string -> unit
```

`validate (b, oper)` checks that every ceiling field of `b` is non-negative.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any field is negative.

### <a name="val-checkambientdim"></a>`checkAmbientDim`

```sml
val checkAmbientDim : t * string * int -> unit
```

`checkAmbientDim (b, oper, d)` checks that ambient dimension `d` lies in `0 .. #maxAmbientDim b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0` or `Budget` if `d > #maxAmbientDim b`.

### <a name="val-checkdegree"></a>`checkDegree`

```sml
val checkDegree : t * string * int -> unit
```

`checkDegree (b, oper, deg)` checks that degree `deg` lies in `0 .. #maxDegree b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0` or `Budget` if `deg > #maxDegree b`.

### <a name="val-checkblowupsteps"></a>`checkBlowupSteps`

```sml
val checkBlowupSteps : t * string * int -> unit
```

`checkBlowupSteps (b, oper, steps)` checks that blowup step count `steps` is within `#maxBlowupSteps b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `steps < 0` or `Budget` if exceeded.

### <a name="val-checktwistrange"></a>`checkTwistRange`

```sml
val checkTwistRange : t * string * int -> unit
```

`checkTwistRange (b, oper, span)` checks that cohomology twist span `span` is within `#maxTwistRange b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `span < 0` or `Budget` if exceeded.

### <a name="val-checkpoints"></a>`checkPoints`

```sml
val checkPoints : t * string * int -> unit
```

`checkPoints (b, oper, count)` checks that enumerated point count `count` is within `#maxPoints b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `count < 0` or `Budget` if exceeded.

### <a name="val-checkprecisionbits"></a>`checkPrecisionBits`

```sml
val checkPrecisionBits : t * string * int -> unit
```

`checkPrecisionBits (b, oper, bits)` checks that working precision `bits` lies in `1 .. #maxPrecisionBits b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `bits < 1` or `Budget` if exceeded.

### <a name="val-checkfancones"></a>`checkFanCones`

```sml
val checkFanCones : t * string * int -> unit
```

`checkFanCones (b, oper, count)` checks that toric fan cone count `count` is within `#maxFanCones b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `count < 0` or `Budget` if exceeded.

---

<sub>Generated by runedoc from lib/math/scheme/scheme\_budget\_sig.sml; do not edit.</sub>
