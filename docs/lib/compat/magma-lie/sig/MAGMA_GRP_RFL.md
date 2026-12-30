# signature MAGMA_GRP_RFL

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_RFL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_rfl\_sig.sml](../../../../../lib/compat/magma/lie/magma_grp_rfl_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_RFL
structure MagmaGrpRfl :> MAGMA_GRP_RFL where type grp = ReflectionGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpRfl`](../str/MagmaGrpRfl.md) | Typed Magma V2.30 reflection group compatibility facade (`H109`: [`MagmaGrpRfl`](../str/MagmaGrpRfl.md)), dispatching directly to [`ReflectionGroup`](#val-reflectiongroup) and `RootSys`. | [lib/compat/magma/lie/magma\_grp\_rfl.sml](../../../../../lib/compat/magma/lie/magma_grp_rfl.sml) |

Typed Magma V2.30 reflection group compatibility facade (`H109`:
[`MagmaGrpRfl`](../str/MagmaGrpRfl.md)), wrapping [`REFLECTION_GROUP`](../../../math/lie/sig/REFLECTION_GROUP.md) for real finite reflection groups
and Shephard-Todd complex reflection groups `G(m, p, n)` and `G_4..G_37`.

**Equivalents** Magma V2.30 `H109` (`Reflection Groups`), [`ShephardTodd`](#val-shephardtodd),
[`ComplexReflectionGroup`](#val-complexreflectiongroup), [`ReflectionGroup`](#val-reflectiongroup), [`Rank`](#val-rank), [`Dimension`](#val-dimension), [`Order`](#val-order),
[`IsRealReflectionGroup`](#val-isrealreflectiongroup), [`IsCrystallographic`](#val-iscrystallographic), [`IsIrreducible`](#val-isirreducible),
[`IsWellGenerated`](#val-iswellgenerated), [`BasicDegrees`](#val-basicdegrees), [`BasicCodegrees`](#val-basiccodegrees), [`Roots`](#val-roots), [`Coroots`](#val-coroots),
[`Reflections`](#val-reflections), [`ReflectionSubgroup`](#val-reflectionsubgroup).

## Contents

[Types](#types) &middot;
[Construction and invariants](#construction-and-invariants)

## Interface

<pre>
signature MAGMA_GRP_RFL =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-cyc_val">cyc_val</a> = {
    <a href="#fld-cyc_val.conductor">conductor</a> : int,
    <a href="#fld-cyc_val.coeffs">coeffs</a> : Rational.t vector
  }
  type <a href="#type-grp">grp</a>
  type <a href="#type-pseudo_reflection">pseudo_reflection</a> = {
    <a href="#fld-pseudo_reflection.root">root</a> : cyc_val vector,
    <a href="#fld-pseudo_reflection.coroot">coroot</a> : cyc_val vector,
    <a href="#fld-pseudo_reflection.order">order</a> : int,
    <a href="#fld-pseudo_reflection.eigenvalue">eigenvalue</a> : cyc_val,
    <a href="#fld-pseudo_reflection.matrix">matrix</a> : cyc_val MatCtx.mat
  }
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-shephardtodd">ShephardTodd</a> : budget -&gt; int -&gt; grp
  val <a href="#val-shephardtoddimprimitive">ShephardToddImprimitive</a> : budget -&gt; int * int * int -&gt; grp
  val <a href="#val-reflectiongroup">ReflectionGroup</a> : budget -&gt; string -&gt; grp
  val <a href="#val-complexreflectiongroup">ComplexReflectionGroup</a> : budget -&gt; cyc_val MatCtx.mat * cyc_val MatCtx.mat * int vector -&gt; grp
  val <a href="#val-rank">Rank</a> : grp -&gt; int
  val <a href="#val-dimension">Dimension</a> : grp -&gt; int
  val <a href="#val-order">Order</a> : grp -&gt; IntInf.int
  val <a href="#val-isrealreflectiongroup">IsRealReflectionGroup</a> : grp -&gt; bool
  val <a href="#val-iscrystallographic">IsCrystallographic</a> : grp -&gt; bool
  val <a href="#val-isirreducible">IsIrreducible</a> : grp -&gt; bool
  val <a href="#val-iswellgenerated">IsWellGenerated</a> : grp -&gt; bool
  val <a href="#val-basicdegrees">BasicDegrees</a> : grp -&gt; int list
  val <a href="#val-basiccodegrees">BasicCodegrees</a> : grp -&gt; int list
  val <a href="#val-roots">Roots</a> : grp -&gt; cyc_val MatCtx.mat
  val <a href="#val-coroots">Coroots</a> : grp -&gt; cyc_val MatCtx.mat
  val <a href="#val-generators">Generators</a> : grp -&gt; cyc_val MatCtx.mat list
  val <a href="#val-reflections">Reflections</a> : budget -&gt; grp -&gt; (pseudo_reflection list, pseudo_reflection list) MathError.decision
  val <a href="#val-reflectionsubgroup">ReflectionSubgroup</a> : budget -&gt; grp * int list -&gt; grp
  val <a href="#val-steinbergpoincarepolynomial">SteinbergPoincarePolynomial</a> : grp -&gt; IntPoly.t
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic value matching [`ROOT_SYS.cyc_val`](../../../math/lie/sig/ROOT_SYS.md#type-cyc_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Reflection group handle ([`REFLECTION_GROUP.t`](../../../math/lie/sig/REFLECTION_GROUP.md#type-t), refined via `where type`).

### <a name="type-pseudo_reflection"></a>`pseudo_reflection`

```sml
type pseudo_reflection = {
  root : cyc_val vector,
  coroot : cyc_val vector,
  order : int,
  eigenvalue : cyc_val,
  matrix : cyc_val MatCtx.mat
}
```

Pseudo-reflection descriptor matching [`REFLECTION_GROUP.pseudo_reflection`](../../../math/lie/sig/REFLECTION_GROUP.md#type-pseudo_reflection).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pseudo_reflection.root"></a>`root` | `cyc_val vector` |  |
| <a name="fld-pseudo_reflection.coroot"></a>`coroot` | `cyc_val vector` |  |
| <a name="fld-pseudo_reflection.order"></a>`order` | `int` |  |
| <a name="fld-pseudo_reflection.eigenvalue"></a>`eigenvalue` | `cyc_val` |  |
| <a name="fld-pseudo_reflection.matrix"></a>`matrix` | `cyc_val MatCtx.mat` |  |

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and invariants

### <a name="val-shephardtodd"></a>`ShephardTodd`

```sml
val ShephardTodd : budget -> int -> grp
```

`ShephardTodd bdg k` constructs exceptional Shephard-Todd complex reflection group `G_k` (`4 <= k <= 37`).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `ShephardTodd(k)`.

### <a name="val-shephardtoddimprimitive"></a>`ShephardToddImprimitive`

```sml
val ShephardToddImprimitive : budget -> int * int * int -> grp
```

`ShephardToddImprimitive bdg (m, p, n)` constructs imprimitive complex reflection group `G(m, p, n)`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `ShephardTodd(m, p, n)`.

### <a name="val-reflectiongroup"></a>`ReflectionGroup`

```sml
val ReflectionGroup : budget -> string -> grp
```

`ReflectionGroup bdg name` constructs the real finite reflection group for Cartan name `name`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-complexreflectiongroup"></a>`ComplexReflectionGroup`

```sml
val ComplexReflectionGroup : budget -> cyc_val MatCtx.mat * cyc_val MatCtx.mat * int vector -> grp
```

`ComplexReflectionGroup bdg (roots, coroots, orders)` builds a reflection group from root/coroot matrices and orders.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : grp -> int
```

`Rank g` returns the essential reflection rank of `g`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : grp -> int
```

`Dimension g` returns the ambient dimension of `g`.

### <a name="val-order"></a>`Order`

```sml
val Order : grp -> IntInf.int
```

`Order g` returns the exact order `|g|`.

### <a name="val-isrealreflectiongroup"></a>`IsRealReflectionGroup`

```sml
val IsRealReflectionGroup : grp -> bool
```

`IsRealReflectionGroup g` tests whether `g` is a real reflection group.

### <a name="val-iscrystallographic"></a>`IsCrystallographic`

```sml
val IsCrystallographic : grp -> bool
```

`IsCrystallographic g` tests whether `g` is crystallographic.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : grp -> bool
```

`IsIrreducible g` tests whether `g` acts irreducibly on its essential space.

### <a name="val-iswellgenerated"></a>`IsWellGenerated`

```sml
val IsWellGenerated : grp -> bool
```

`IsWellGenerated g` tests whether `g` is generated by `Rank g` reflections.

### <a name="val-basicdegrees"></a>`BasicDegrees`

```sml
val BasicDegrees : grp -> int list
```

`BasicDegrees g` returns the sorted fundamental invariant degrees of `g`.

### <a name="val-basiccodegrees"></a>`BasicCodegrees`

```sml
val BasicCodegrees : grp -> int list
```

`BasicCodegrees g` returns the sorted fundamental codegrees of `g`.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : grp -> cyc_val MatCtx.mat
```

`Roots g` returns the generating root matrix of `g`.

### <a name="val-coroots"></a>`Coroots`

```sml
val Coroots : grp -> cyc_val MatCtx.mat
```

`Coroots g` returns the generating coroot matrix of `g`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> cyc_val MatCtx.mat list
```

`Generators g` returns the generating pseudo-reflection matrices of `g`.

### <a name="val-reflections"></a>`Reflections`

```sml
val Reflections : budget -> grp -> (pseudo_reflection list, pseudo_reflection list) MathError.decision
```

`Reflections bdg g` enumerates all pseudo-reflections of `g` within budget.

### <a name="val-reflectionsubgroup"></a>`ReflectionSubgroup`

```sml
val ReflectionSubgroup : budget -> grp * int list -> grp
```

`ReflectionSubgroup bdg (g, genIndices)` constructs the reflection subgroup generated by 1-based `genIndices`.

### <a name="val-steinbergpoincarepolynomial"></a>`SteinbergPoincarePolynomial`

```sml
val SteinbergPoincarePolynomial : grp -> IntPoly.t
```

`SteinbergPoincarePolynomial g` returns the Steinberg invariant degree polynomial `prod (1 + (d_i - 1) * t)`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_rfl\_sig.sml; do not edit.</sub>
