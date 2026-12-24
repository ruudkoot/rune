# signature QUANTITY_POLY

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **QUANTITY_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/units/quantity\_poly\_sig.sml](../../../../lib/units/quantity_poly_sig.sml) |

## Synopsis

```sml
signature QUANTITY_POLY
structure ExactQuantity :> QUANTITY_POLY
structure Quantity :> QUANTITY_POLY
functor QuantityFn (...) :> QUANTITY_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ExactQuantity`](../str/ExactQuantity.md) | Arbitrary-precision exact rational physical quantities ([`QuantityFn`](../fun/QuantityFn.md) instantiated over `Rational.t` with exact conversion enforcement). | [lib/units/exact\_quantity.sml](../../../../lib/units/exact_quantity.sml) |
| [`Quantity`](../str/Quantity.md) | IEEE-754 binary64 dynamically checked physical quantities ([`QuantityFn`](../fun/QuantityFn.md) instantiated over `real`). | [lib/units/quantity.sml](../../../../lib/units/quantity.sml) |
| `QuantityFn` | Dynamically checked physical quantities parameterized over a [`UNIT_SCALAR`](../sig/UNIT_SCALAR.md) numeric domain, enforcing unit compatibility, ISO 80000 quantity-kind policies, and strict separation of linear/relative quantities ([`t`](#type-t)) from affine absolute-scale points ([`point`](#val-point)). | [lib/units/quantity\_fn.sml](../../../../lib/units/quantity_fn.sml) |

Dynamically checked physical quantities parameterized over a scalar type
[`scalar`](#val-scalar), separating linear/relative quantities ([`t`](#type-t)) from affine
absolute-scale points ([`point`](#val-point), such as `20 degC` vs `10 delta_degC`).

Pre-instantiated as [`Quantity`](../str/Quantity.md) (`scalar = real`) and [`ExactQuantity`](../str/ExactQuantity.md)
(`scalar = Rational.t`), and available generically via [`QuantityFn`](../fun/QuantityFn.md).

## Contents

[Linear Quantity Construction &amp; Inspection](#linear-quantity-construction--inspection) &middot;
[Conversions &amp; Simplification](#conversions--simplification) &middot;
[Arithmetic &amp; Comparison](#arithmetic--comparison) &middot;
[Dimension-Checked Elementary Functions](#dimension-checked-elementary-functions) &middot;
[Affine Absolute Points vs Relative Deltas](#affine-absolute-points-vs-relative-deltas) &middot;
[Mixed-Unit Decomposition &amp; Composition](#mixed-unit-decomposition--composition)

## Interface

<pre>
signature QUANTITY_POLY =
sig
  type <a href="#type-scalar">scalar</a>
  type <a href="#type-t">t</a>
  type <a href="#type-point">point</a>
  val <a href="#val-make">make</a> : scalar * Unit.t -&gt; t
  val <a href="#val-scalar">scalar</a> : scalar -&gt; t
  val <a href="#val-value">value</a> : t -&gt; scalar
  val <a href="#val-unit">unit</a> : t -&gt; Unit.t
  val <a href="#val-dimension">dimension</a> : t -&gt; Dimension.t
  val <a href="#val-stripkind">stripKind</a> : t -&gt; t
  val <a href="#val-castkind">castKind</a> : Dimension.quantity_kind * t -&gt; t
  val <a href="#val-to">to</a> : t * Unit.t -&gt; t
  val <a href="#val-towith">toWith</a> : UnitConvert.policy -&gt; t * Unit.t -&gt; t
  val <a href="#val-valuein">valueIn</a> : t * Unit.t -&gt; scalar
  val <a href="#val-tobase">toBase</a> : UnitRegistry.t * t -&gt; t
  val <a href="#val-toreduced">toReduced</a> : t -&gt; t
  val <a href="#val-topreferred">toPreferred</a> : UnitRegistry.t * t -&gt; t
  val <a href="#val-tocompact">toCompact</a> : {<a href="#fld-tocompact.binary">binary</a> : bool} -&gt; t -&gt; t
  val <a href="#val-insystem">inSystem</a> : UnitRegistry.t * UnitRegistry.system * t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : scalar * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-powrat">powRat</a> : t * Rational.t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-cbrt">cbrt</a> : t -&gt; t
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-close">close</a> : {<a href="#fld-close.reltol">relTol</a> : real, <a href="#fld-close.abstol">absTol</a> : real} -&gt; t * t -&gt; bool
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-sin">sin</a> : t -&gt; t
  val <a href="#val-cos">cos</a> : t -&gt; t
  val <a href="#val-tan">tan</a> : t -&gt; t
  val <a href="#val-asin">asin</a> : t -&gt; t
  val <a href="#val-acos">acos</a> : t -&gt; t
  val <a href="#val-atan">atan</a> : t -&gt; t
  val <a href="#val-atan2">atan2</a> : t * t -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-log10">log10</a> : t -&gt; t
  val <a href="#val-point">point</a> : scalar * Unit.t -&gt; point
  val <a href="#val-pointvalue">pointValue</a> : point -&gt; scalar
  val <a href="#val-pointunit">pointUnit</a> : point -&gt; Unit.t
  val <a href="#val-pointto">pointTo</a> : point * Unit.t -&gt; point
  val <a href="#val-pointadd">pointAdd</a> : point * t -&gt; point
  val <a href="#val-pointsub">pointSub</a> : point * point -&gt; t
  val <a href="#val-pointcompare">pointCompare</a> : point * point -&gt; order
  val <a href="#val-pointtolinear">pointToLinear</a> : point -&gt; t
  val <a href="#val-decompose">decompose</a> : t * Unit.t list -&gt; t list
  val <a href="#val-compose">compose</a> : t list * Unit.t -&gt; t
end
</pre>

### <a name="type-scalar"></a>`scalar`

```sml
type scalar
```

Underlying scalar numeric type.

### <a name="type-t"></a>`t`

```sml
type t
```

Linear or relative physical quantity pairing a [`scalar`](#val-scalar) magnitude with a [`Unit.t`](../sig/UNIT.md#type-t).

### <a name="type-point"></a>`point`

```sml
type point
```

Affine absolute-scale point (e.g., `20 degC`, `68 degF`, `14.7 psig`) preventing meaningless point addition.

## Linear Quantity Construction &amp; Inspection

### <a name="val-make"></a>`make`

```sml
val make : scalar * Unit.t -> t
```

`make (v, u)` creates a linear quantity `v u`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`AffineScaleError`) if `u` is affine (use [`point`](#val-point) or `Unit.deltaOf u`).

### <a name="val-scalar"></a>`scalar`

```sml
val scalar : scalar -> t
```

`scalar v` creates a plain dimensionless quantity `v * 1`.

### <a name="val-value"></a>`value`

```sml
val value : t -> scalar
```

`value q` returns the numeric magnitude of `q` in `unit q`.

### <a name="val-unit"></a>`unit`

```sml
val unit : t -> Unit.t
```

`unit q` returns the [`Unit.t`](../sig/UNIT.md#type-t) of `q`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> Dimension.t
```

`dimension q` returns `Unit.dimension (unit q)`.

### <a name="val-stripkind"></a>`stripKind`

```sml
val stripKind : t -> t
```

`stripKind q` returns `q` with its ISO 80000 quantity kind reset to [`Dimension.KindPlain`](../sig/DIMENSION.md#con-kindplain).

### <a name="val-castkind"></a>`castKind`

```sml
val castKind : Dimension.quantity_kind * t -> t
```

`castKind (k, q)` retags `q` with quantity kind `k`.

## Conversions &amp; Simplification

### <a name="val-to"></a>`to`

```sml
val to : t * Unit.t -> t
```

`to (q, dst)` converts `q` into unit `dst` under [`UnitConvert.defaultPolicy`](../sig/UNIT_CONVERT.md#val-defaultpolicy).

### <a name="val-towith"></a>`toWith`

```sml
val toWith : UnitConvert.policy -> t * Unit.t -> t
```

`toWith policy (q, dst)` converts `q` into `dst` under `policy` (e.g., with a domain equivalency context or `IgnoreKinds`).

### <a name="val-valuein"></a>`valueIn`

```sml
val valueIn : t * Unit.t -> scalar
```

`valueIn (q, dst)` returns the scalar magnitude of `q` converted to `dst`.

### <a name="val-tobase"></a>`toBase`

```sml
val toBase : UnitRegistry.t * t -> t
```

`toBase (reg, q)` converts `q` into coherent base units of `reg`.

### <a name="val-toreduced"></a>`toReduced`

```sml
val toReduced : t -> t
```

`toReduced q` simplifies commensurate duplicate unit terms in `q`.

### <a name="val-topreferred"></a>`toPreferred`

```sml
val toPreferred : UnitRegistry.t * t -> t
```

`toPreferred (reg, q)` converts `q` to the preferred display unit registered for its dimension, if any.

### <a name="val-tocompact"></a>`toCompact`

```sml
val toCompact : {binary : bool} -> t -> t
```

`toCompact {binary} q` selects an SI (or IEC binary) prefix keeping `|value|` in `[1, 1000)` (or `[1, 1024)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocompact.binary"></a>`binary` | `bool` |  |

### <a name="val-insystem"></a>`inSystem`

```sml
val inSystem : UnitRegistry.t * UnitRegistry.system * t -> t
```

`inSystem (reg, sys, q)` converts `q` to coherent units of `sys`.

## Arithmetic &amp; Comparison

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` converts `b` to `unit a` and returns `a + b`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) on dimension or kind mismatch.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` converts `b` to `unit a` and returns `a - b`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns the physical product `a * b` with combined unit `Unit.mul (unit a, unit b)`.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` returns the physical quotient `a / b` with unit `Unit.divOp (unit a, unit b)`.

### <a name="val-scale"></a>`scale`

```sml
val scale : scalar * t -> t
```

`scale (k, q)` multiplies the magnitude of `q` by dimensionless scalar `k`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg q` returns `-q`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs q` returns `|q|`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv q` returns `1 / q`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (q, n)` raises `q` to integer power `n`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : t * Rational.t -> t
```

`powRat (q, r)` raises `q` to exact rational power `r`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt q` computes `q^(1/2)`, halving every dimension exponent.

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : t -> t
```

`cbrt q` computes `q^(1/3)`, dividing every dimension exponent by `3`.

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` converts `b` to `unit a` and compares magnitudes.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` returns `true` iff `a` and `b` are compatible and have equal converted magnitudes.

### <a name="val-close"></a>`close`

```sml
val close : {relTol : real, absTol : real} -> t * t -> bool
```

`close {relTol, absTol} (a, b)` checks whether compatible quantities `a` and `b` agree within relative and absolute tolerances in `unit a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-close.reltol"></a>`relTol` | `real` |  |
| <a name="fld-close.abstol"></a>`absTol` | `real` |  |

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (a, b)` returns the smaller of compatible quantities `a` and `b`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (a, b)` returns the larger of compatible quantities `a` and `b`.

## Dimension-Checked Elementary Functions

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin q` computes `sin(q)` after verifying `q` has `KindAngle` or `KindPlain` dimensionless unit and converting to radians.

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos q` computes `cos(q)` for an angular or plain dimensionless quantity `q`.

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan q` computes `tan(q)` for an angular or plain dimensionless quantity `q`.

### <a name="val-asin"></a>`asin`

```sml
val asin : t -> t
```

`asin q` computes `asin(q)` as a `KindAngle` quantity in radians after verifying `q` is plain dimensionless.

### <a name="val-acos"></a>`acos`

```sml
val acos : t -> t
```

`acos q` computes `acos(q)` as a `KindAngle` quantity in radians.

### <a name="val-atan"></a>`atan`

```sml
val atan : t -> t
```

`atan q` computes `atan(q)` as a `KindAngle` quantity in radians.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : t * t -> t
```

`atan2 (y, x)` computes `atan2(y, x)` in radians after verifying `y` and `x` have compatible dimensions.

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp q` computes `exp(q)` after verifying `q` is plain dimensionless.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln q` computes `ln(q)` after verifying `q` is plain dimensionless.

### <a name="val-log10"></a>`log10`

```sml
val log10 : t -> t
```

`log10 q` computes `log10(q)` after verifying `q` is plain dimensionless.

## Affine Absolute Points vs Relative Deltas

### <a name="val-point"></a>`point`

```sml
val point : scalar * Unit.t -> point
```

`point (v, u)` constructs an absolute-scale [`point`](#val-point) in linear or affine unit `u` (e.g., `20.0 degC` or `293.15 K`).

### <a name="val-pointvalue"></a>`pointValue`

```sml
val pointValue : point -> scalar
```

`pointValue p` returns the numeric coordinate of `p` in `pointUnit p`.

### <a name="val-pointunit"></a>`pointUnit`

```sml
val pointUnit : point -> Unit.t
```

`pointUnit p` returns the [`Unit.t`](../sig/UNIT.md#type-t) of `p`.

### <a name="val-pointto"></a>`pointTo`

```sml
val pointTo : point * Unit.t -> point
```

`pointTo (p, dst)` converts absolute point `p` to unit `dst`, applying scale and zero offset (e.g., `0 degC -> 32 degF -> 273.15 K`).

### <a name="val-pointadd"></a>`pointAdd`

```sml
val pointAdd : point * t -> point
```

`pointAdd (p, d)` shifts absolute point `p` by compatible linear/delta displacement `d` (e.g., `20 degC + 10 delta_degC = 30 degC`).

### <a name="val-pointsub"></a>`pointSub`

```sml
val pointSub : point * point -> t
```

`pointSub (p1, p2)` computes the linear displacement `p1 - p2` in `Unit.deltaOf (pointUnit p1)` (e.g., `30 degC - 20 degC = 10 delta_degC`).

### <a name="val-pointcompare"></a>`pointCompare`

```sml
val pointCompare : point * point -> order
```

`pointCompare (p1, p2)` compares compatible absolute points on a common scale.

### <a name="val-pointtolinear"></a>`pointToLinear`

```sml
val pointToLinear : point -> t
```

`pointToLinear p` converts a point on a ratio scale (such as Kelvin) to a linear quantity; raises `AffineScaleError` on offset units such as `degC`.

## Mixed-Unit Decomposition &amp; Composition

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : t * Unit.t list -> t list
```

`decompose (q, targets)` splits `q` across descending compatible `targets` (e.g., `m -> [ft, in]`).

### <a name="val-compose"></a>`compose`

```sml
val compose : t list * Unit.t -> t
```

`compose (parts, dst)` sums compatible mixed-unit `parts` into unit `dst`.

---

<sub>Generated by runedoc from lib/units/quantity\_poly\_sig.sml; do not edit.</sub>
