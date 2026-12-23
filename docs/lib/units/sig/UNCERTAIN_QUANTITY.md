# signature UNCERTAIN_QUANTITY

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNCERTAIN_QUANTITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/units/uncertain\_quantity\_sig.sml](../../../../lib/units/uncertain_quantity_sig.sml) |

## Synopsis

```sml
signature UNCERTAIN_QUANTITY
structure UncertainQuantity :> UNCERTAIN_QUANTITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UncertainQuantity`](../str/UncertainQuantity.md) | GUM (Guide to the Expression of Uncertainty in Measurement) linear Gaussian uncertainty propagation for physical quantities with full correlation and covariance tracking via unique independent variable sensitivities. | [lib/units/uncertain\_quantity.sml](../../../../lib/units/uncertain_quantity.sml) |

GUM (Guide to the Expression of Uncertainty in Measurement) linear Gaussian
uncertainty propagation for physical quantities with full correlation and
covariance tracking via unique independent variable sensitivities.

Tracks first-order partial derivatives with respect to independent source
variable IDs so self-cancellations (`x - x = 0 +/- 0`, `x / x = 1 +/- 0`)
and correlated derived expressions propagate exact linear covariance.

## Contents

[Construction &amp; Correlated Inputs](#construction--correlated-inputs) &middot;
[Inspection &amp; Statistics](#inspection--statistics) &middot;
[Conversions (Propagating Empirical Factor Uncertainties)](#conversions-propagating-empirical-factor-uncertainties) &middot;
[Correlated Arithmetic &amp; Elementary Functions](#correlated-arithmetic--elementary-functions) &middot;
[Affine Uncertain Points](#affine-uncertain-points) &middot;
[Metrological Formatting](#metrological-formatting)

## Interface

<pre>
signature UNCERTAIN_QUANTITY =
sig
  eqtype <a href="#type-var_id">var_id</a>
  type <a href="#type-t">t</a>
  type <a href="#type-point">point</a>
  val <a href="#val-exact">exact</a> : real * Unit.t -&gt; t
  val <a href="#val-fromvalunc">fromValUnc</a> : {
    <a href="#fld-fromvalunc.value">value</a> : real,
    <a href="#fld-fromvalunc.stdunc">stdUnc</a> : real,
    <a href="#fld-fromvalunc.unit">unit</a> : Unit.t,
    <a href="#fld-fromvalunc.tag">tag</a> : string option
  } -&gt; t
  val <a href="#val-fromrelunc">fromRelUnc</a> : {
    <a href="#fld-fromrelunc.value">value</a> : real,
    <a href="#fld-fromrelunc.relunc">relUnc</a> : real,
    <a href="#fld-fromrelunc.unit">unit</a> : Unit.t,
    <a href="#fld-fromrelunc.tag">tag</a> : string option
  } -&gt; t
  val <a href="#val-fromcorrelated">fromCorrelated</a> : {
    <a href="#fld-fromcorrelated.means">means</a> : real vector,
    <a href="#fld-fromcorrelated.covmatrix">covMatrix</a> : real vector vector,
    <a href="#fld-fromcorrelated.units">units</a> : Unit.t vector,
    <a href="#fld-fromcorrelated.tags">tags</a> : string option vector
  } -&gt; t vector
  val <a href="#val-fromquantity">fromQuantity</a> : Quantity.t -&gt; t
  val <a href="#val-fromexact">fromExact</a> : ExactQuantity.t -&gt; t
  val <a href="#val-value">value</a> : t -&gt; real
  val <a href="#val-stdunc">stdUnc</a> : t -&gt; real
  val <a href="#val-variance">variance</a> : t -&gt; real
  val <a href="#val-relunc">relUnc</a> : t -&gt; real option
  val <a href="#val-unit">unit</a> : t -&gt; Unit.t
  val <a href="#val-dimension">dimension</a> : t -&gt; Dimension.t
  val <a href="#val-isexact">isExact</a> : t -&gt; bool
  val <a href="#val-toquantity">toQuantity</a> : t -&gt; Quantity.t
  val <a href="#val-contributions">contributions</a> : t -&gt; (var_id * string option * real) list
  val <a href="#val-covariance">covariance</a> : t * t -&gt; real
  val <a href="#val-correlation">correlation</a> : t * t -&gt; real option
  val <a href="#val-coverageinterval">coverageInterval</a> : {<a href="#fld-coverageinterval.k">k</a> : real} -&gt; t -&gt; real * real
  val <a href="#val-to">to</a> : t * Unit.t -&gt; t
  val <a href="#val-towith">toWith</a> : UnitConvert.policy -&gt; t * Unit.t -&gt; t
  val <a href="#val-tobase">toBase</a> : UnitRegistry.t * t -&gt; t
  val <a href="#val-tocompact">toCompact</a> : {<a href="#fld-tocompact.binary">binary</a> : bool} -&gt; t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-scale">scale</a> : real * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-powrat">powRat</a> : t * Rational.t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-cbrt">cbrt</a> : t -&gt; t
  val <a href="#val-sin">sin</a> : t -&gt; t
  val <a href="#val-cos">cos</a> : t -&gt; t
  val <a href="#val-tan">tan</a> : t -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-log10">log10</a> : t -&gt; t
  val <a href="#val-point">point</a> : {
    <a href="#fld-point.value">value</a> : real,
    <a href="#fld-point.stdunc">stdUnc</a> : real,
    <a href="#fld-point.unit">unit</a> : Unit.t,
    <a href="#fld-point.tag">tag</a> : string option
  } -&gt; point
  val <a href="#val-pointvalue">pointValue</a> : point -&gt; real
  val <a href="#val-pointstdunc">pointStdUnc</a> : point -&gt; real
  val <a href="#val-pointunit">pointUnit</a> : point -&gt; Unit.t
  val <a href="#val-pointto">pointTo</a> : point * Unit.t -&gt; point
  val <a href="#val-pointadd">pointAdd</a> : point * t -&gt; point
  val <a href="#val-pointsub">pointSub</a> : point * point -&gt; t
  val <a href="#val-formatparen">formatParen</a> : {<a href="#fld-formatparen.uncdigits">uncDigits</a> : int} -&gt; t -&gt; string
  val <a href="#val-formatplusminus">formatPlusMinus</a> : {<a href="#fld-formatplusminus.ascii">ascii</a> : bool, <a href="#fld-formatplusminus.sigdigits">sigDigits</a> : int} -&gt; t -&gt; string
end
</pre>

### <a name="type-var_id"></a>`var_id`

```sml
eqtype var_id
```

Unique identifier of an underlying independent random error source.

### <a name="type-t"></a>`t`

```sml
type t
```

Linear/relative uncertain quantity carrying nominal value, sensitivity map, and [`Unit.t`](../sig/UNIT.md#type-t).

### <a name="type-point"></a>`point`

```sml
type point
```

Affine absolute-scale uncertain point (e.g., `20.0 +/- 0.1 degC`).

## Construction &amp; Correlated Inputs

### <a name="val-exact"></a>`exact`

```sml
val exact : real * Unit.t -> t
```

`exact (v, u)` creates a zero-uncertainty linear quantity `v +/- 0` in unit `u`.

### <a name="val-fromvalunc"></a>`fromValUnc`

```sml
val fromValUnc : {
  value : real,
  stdUnc : real,
  unit : Unit.t,
  tag : string option
} -> t
```

`fromValUnc {value, stdUnc, unit, tag}` constructs a fresh independent uncertain quantity with 1-sigma `stdUnc >= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromvalunc.value"></a>`value` | `real` |  |
| <a name="fld-fromvalunc.stdunc"></a>`stdUnc` | `real` |  |
| <a name="fld-fromvalunc.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-fromvalunc.tag"></a>`tag` | `string option` |  |

### <a name="val-fromrelunc"></a>`fromRelUnc`

```sml
val fromRelUnc : {
  value : real,
  relUnc : real,
  unit : Unit.t,
  tag : string option
} -> t
```

`fromRelUnc {value, relUnc, unit, tag}` constructs a fresh independent uncertain quantity with relative 1-sigma uncertainty `relUnc >= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrelunc.value"></a>`value` | `real` |  |
| <a name="fld-fromrelunc.relunc"></a>`relUnc` | `real` |  |
| <a name="fld-fromrelunc.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-fromrelunc.tag"></a>`tag` | `string option` |  |

### <a name="val-fromcorrelated"></a>`fromCorrelated`

```sml
val fromCorrelated : {
  means : real vector,
  covMatrix : real vector vector,
  units : Unit.t vector,
  tags : string option vector
} -> t vector
```

`fromCorrelated {means, covMatrix, units, tags}` constructs jointly correlated quantities from a symmetric PSD covariance matrix via Cholesky decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcorrelated.means"></a>`means` | `real vector` |  |
| <a name="fld-fromcorrelated.covmatrix"></a>`covMatrix` | `real vector vector` |  |
| <a name="fld-fromcorrelated.units"></a>`units` | `Unit.t vector` |  |
| <a name="fld-fromcorrelated.tags"></a>`tags` | `string option vector` |  |

### <a name="val-fromquantity"></a>`fromQuantity`

```sml
val fromQuantity : Quantity.t -> t
```

`fromQuantity q` lifts a deterministic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) with zero uncertainty.

### <a name="val-fromexact"></a>`fromExact`

```sml
val fromExact : ExactQuantity.t -> t
```

`fromExact q` lifts an [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t) with zero uncertainty.

## Inspection &amp; Statistics

### <a name="val-value"></a>`value`

```sml
val value : t -> real
```

`value q` returns the nominal central value of `q` in `unit q`.

### <a name="val-stdunc"></a>`stdUnc`

```sml
val stdUnc : t -> real
```

`stdUnc q` returns the combined 1-sigma standard uncertainty `u(q) >= 0` in `unit q`.

### <a name="val-variance"></a>`variance`

```sml
val variance : t -> real
```

`variance q` returns `stdUnc q ^ 2` in `(unit q)^2`.

### <a name="val-relunc"></a>`relUnc`

```sml
val relUnc : t -> real option
```

`relUnc q` returns `stdUnc q / |value q|`, or `NONE` when `value q = 0.0`.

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

### <a name="val-isexact"></a>`isExact`

```sml
val isExact : t -> bool
```

`isExact q` returns `true` iff `stdUnc q = 0.0`.

### <a name="val-toquantity"></a>`toQuantity`

```sml
val toQuantity : t -> Quantity.t
```

`toQuantity q` drops the uncertainty component and returns nominal [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-contributions"></a>`contributions`

```sml
val contributions : t -> (var_id * string option * real) list
```

`contributions q` returns each source variable's `(var_id, tag, signedSensitivity)` contribution to `q`.

### <a name="val-covariance"></a>`covariance`

```sml
val covariance : t * t -> real
```

`covariance (a, b)` returns the linear covariance `Cov(a, b)` in units `unit a * unit b`.

### <a name="val-correlation"></a>`correlation`

```sml
val correlation : t * t -> real option
```

`correlation (a, b)` returns the Pearson correlation coefficient in `[-1, 1]`, or `NONE` if either quantity is exact.

### <a name="val-coverageinterval"></a>`coverageInterval`

```sml
val coverageInterval : {k : real} -> t -> real * real
```

`coverageInterval {k} q` returns `(value q - k * stdUnc q, value q + k * stdUnc q)` for coverage factor `k > 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coverageinterval.k"></a>`k` | `real` |  |

## Conversions (Propagating Empirical Factor Uncertainties)

### <a name="val-to"></a>`to`

```sml
val to : t * Unit.t -> t
```

`to (q, dst)` converts `q` to `dst`, automatically propagating empirical conversion-factor standard uncertainty when present.

### <a name="val-towith"></a>`toWith`

```sml
val toWith : UnitConvert.policy -> t * Unit.t -> t
```

`toWith policy (q, dst)` converts `q` to `dst` under `policy`.

### <a name="val-tobase"></a>`toBase`

```sml
val toBase : UnitRegistry.t * t -> t
```

`toBase (reg, q)` converts `q` to coherent base units of `reg`.

### <a name="val-tocompact"></a>`toCompact`

```sml
val toCompact : {binary : bool} -> t -> t
```

`toCompact {binary} q` selects an SI or IEC prefix keeping `|value|` compact.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocompact.binary"></a>`binary` | `bool` |  |

## Correlated Arithmetic &amp; Elementary Functions

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` computes `a + b` preserving cross-correlations.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` computes `a - b` preserving exact self-cancellation (`x - x = 0 +/- 0`).

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` computes `a * b` with linear sensitivity propagation.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` computes `a / b` preserving exact self-cancellation (`x / x = 1 +/- 0`).

### <a name="val-scale"></a>`scale`

```sml
val scale : real * t -> t
```

`scale (k, q)` multiplies `q` by exact dimensionless scalar `k`.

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

`pow (q, n)` raises `q` to exact integer power `n`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : t * Rational.t -> t
```

`powRat (q, r)` raises `q` to exact rational power `r`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt q` computes `q^(1/2)` with linear error propagation.

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : t -> t
```

`cbrt q` computes `q^(1/3)` with linear error propagation.

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin q` computes `sin(q)` for an angular or plain dimensionless uncertain quantity.

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos q` computes `cos(q)` for an angular or plain dimensionless uncertain quantity.

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan q` computes `tan(q)` for an angular or plain dimensionless uncertain quantity.

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp q` computes `exp(q)` for a plain dimensionless uncertain quantity.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln q` computes `ln(q)` for a positive plain dimensionless uncertain quantity.

### <a name="val-log10"></a>`log10`

```sml
val log10 : t -> t
```

`log10 q` computes `log10(q)` for a positive plain dimensionless uncertain quantity.

## Affine Uncertain Points

### <a name="val-point"></a>`point`

```sml
val point : {
  value : real,
  stdUnc : real,
  unit : Unit.t,
  tag : string option
} -> point
```

`point {value, stdUnc, unit, tag}` constructs an absolute-scale uncertain point (e.g., `25.0 +/- 0.2 degC`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point.value"></a>`value` | `real` |  |
| <a name="fld-point.stdunc"></a>`stdUnc` | `real` |  |
| <a name="fld-point.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-point.tag"></a>`tag` | `string option` |  |

### <a name="val-pointvalue"></a>`pointValue`

```sml
val pointValue : point -> real
```

`pointValue p` returns the nominal coordinate of `p`.

### <a name="val-pointstdunc"></a>`pointStdUnc`

```sml
val pointStdUnc : point -> real
```

`pointStdUnc p` returns the 1-sigma standard uncertainty of `p`.

### <a name="val-pointunit"></a>`pointUnit`

```sml
val pointUnit : point -> Unit.t
```

`pointUnit p` returns the [`Unit.t`](../sig/UNIT.md#type-t) of `p`.

### <a name="val-pointto"></a>`pointTo`

```sml
val pointTo : point * Unit.t -> point
```

`pointTo (p, dst)` converts uncertain absolute point `p` to `dst`.

### <a name="val-pointadd"></a>`pointAdd`

```sml
val pointAdd : point * t -> point
```

`pointAdd (p, d)` shifts uncertain absolute point `p` by uncertain delta `d`.

### <a name="val-pointsub"></a>`pointSub`

```sml
val pointSub : point * point -> t
```

`pointSub (p1, p2)` computes the correlated uncertain displacement `p1 - p2`.

## Metrological Formatting

### <a name="val-formatparen"></a>`formatParen`

```sml
val formatParen : {uncDigits : int} -> t -> string
```

`formatParen {uncDigits} q` formats `q` in concise PDG/CODATA parenthesis notation (e.g., `"1.234(56) m/s"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatparen.uncdigits"></a>`uncDigits` | `int` |  |

### <a name="val-formatplusminus"></a>`formatPlusMinus`

```sml
val formatPlusMinus : {ascii : bool, sigDigits : int} -> t -> string
```

`formatPlusMinus {ascii, sigDigits} q` formats `q` as `value +/- unc unit` (or UTF-8 plus-minus when `ascii = false`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatplusminus.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-formatplusminus.sigdigits"></a>`sigDigits` | `int` |  |

---

<sub>Generated by runedoc from lib/units/uncertain\_quantity\_sig.sml; do not edit.</sub>
