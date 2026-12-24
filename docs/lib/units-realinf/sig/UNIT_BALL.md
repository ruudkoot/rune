# signature UNIT_BALL

[Certified ball and exact-real physical quantities](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_BALL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/units/realinf/unit\_ball\_sig.sml](../../../../lib/units/realinf/unit_ball_sig.sml) |

## Synopsis

```sml
signature UNIT_BALL
structure UnitBall :> UNIT_BALL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitBall`](../str/UnitBall.md) | Certified arbitrary-precision midpoint-radius ball (`RealBall.t`) and demand-driven exact real (`RealInf.t`) physical quantities over `lib/units`, `lib/rational`, and `lib/math/realinf`. | [lib/units/realinf/unit\_ball.sml](../../../../lib/units/realinf/unit_ball.sml) |

Certified arbitrary-precision midpoint-radius ball ([`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t)) and
demand-driven exact real ([`RealInf.t`](../../math/realinf/sig/REAL_INF.md#type-t)) physical quantities over
`lib/units`, `lib/rational`, and `lib/math/realinf`.

Evaluates symbolic `(Rational.t * pi^p)` conversion factors at arbitrary
bit precision using certified [`RealConst.pi`](../../math/realinf/sig/REAL_CONST.md#val-pi) enclosures and wraps CODATA
2022 constants as rigorous `[value +/- stdUnc]` balls.

## Contents

[Construction &amp; CODATA Enclosures](#construction--codata-enclosures) &middot;
[Precision-Controlled Certified Conversions &amp; Arithmetic](#precision-controlled-certified-conversions--arithmetic) &middot;
[Certified Affine Points](#certified-affine-points) &middot;
[Demand-Driven Exact Real Quantities (\`RealInf.t\`)](#demand-driven-exact-real-quantities-realinft)

## Interface

<pre>
signature UNIT_BALL =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-point">point</a>
  type <a href="#type-real_inf_qty">real_inf_qty</a>
  val <a href="#val-make">make</a> : RealBall.t * Unit.t -&gt; t
  val <a href="#val-frommidrad">fromMidRad</a> : {<a href="#fld-frommidrad.mid">mid</a> : BigFloat.t, <a href="#fld-frommidrad.rad">rad</a> : Mag.t, <a href="#fld-frommidrad.unit">unit</a> : Unit.t} -&gt; t
  val <a href="#val-fromquantity">fromQuantity</a> : Quantity.t -&gt; t
  val <a href="#val-fromexact">fromExact</a> : {<a href="#fld-fromexact.prec">prec</a> : int} -&gt; ExactQuantity.t -&gt; t
  val <a href="#val-fromuncertain">fromUncertain</a> : {<a href="#fld-fromuncertain.prec">prec</a> : int, <a href="#fld-fromuncertain.k">k</a> : real} -&gt; UncertainQuantity.t -&gt; t
  val <a href="#val-fromcodata">fromCodata</a> : {<a href="#fld-fromcodata.prec">prec</a> : int, <a href="#fld-fromcodata.k">k</a> : real} -&gt; PhysConst.const_entry -&gt; t
  val <a href="#val-ball">ball</a> : t -&gt; RealBall.t
  val <a href="#val-mid">mid</a> : t -&gt; BigFloat.t
  val <a href="#val-rad">rad</a> : t -&gt; Mag.t
  val <a href="#val-unit">unit</a> : t -&gt; Unit.t
  val <a href="#val-dimension">dimension</a> : t -&gt; Dimension.t
  val <a href="#val-evalfactor">evalFactor</a> : {<a href="#fld-evalfactor.prec">prec</a> : int} -&gt; Unit.factor -&gt; RealBall.t
  val <a href="#val-to">to</a> : {<a href="#fld-to.prec">prec</a> : int} -&gt; t * Unit.t -&gt; t
  val <a href="#val-tobase">toBase</a> : {<a href="#fld-tobase.prec">prec</a> : int} -&gt; UnitRegistry.t * t -&gt; t
  val <a href="#val-add">add</a> : {<a href="#fld-add.prec">prec</a> : int} -&gt; t * t -&gt; t
  val <a href="#val-sub">sub</a> : {<a href="#fld-sub.prec">prec</a> : int} -&gt; t * t -&gt; t
  val <a href="#val-mul">mul</a> : {<a href="#fld-mul.prec">prec</a> : int} -&gt; t * t -&gt; t
  val <a href="#val-divop">divOp</a> : {<a href="#fld-divop.prec">prec</a> : int} -&gt; t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : {<a href="#fld-pow.prec">prec</a> : int} -&gt; t * int -&gt; t
  val <a href="#val-sqrt">sqrt</a> : {<a href="#fld-sqrt.prec">prec</a> : int} -&gt; t -&gt; t
  val <a href="#val-sin">sin</a> : {<a href="#fld-sin.prec">prec</a> : int} -&gt; t -&gt; t
  val <a href="#val-cos">cos</a> : {<a href="#fld-cos.prec">prec</a> : int} -&gt; t -&gt; t
  val <a href="#val-exp">exp</a> : {<a href="#fld-exp.prec">prec</a> : int} -&gt; t -&gt; t
  val <a href="#val-ln">ln</a> : {<a href="#fld-ln.prec">prec</a> : int} -&gt; t -&gt; t
  val <a href="#val-lt">lt</a> : {<a href="#fld-lt.prec">prec</a> : int} -&gt; t * t -&gt; RealBall.tri
  val <a href="#val-point">point</a> : RealBall.t * Unit.t -&gt; point
  val <a href="#val-pointball">pointBall</a> : point -&gt; RealBall.t
  val <a href="#val-pointunit">pointUnit</a> : point -&gt; Unit.t
  val <a href="#val-pointto">pointTo</a> : {<a href="#fld-pointto.prec">prec</a> : int} -&gt; point * Unit.t -&gt; point
  val <a href="#val-pointadd">pointAdd</a> : {<a href="#fld-pointadd.prec">prec</a> : int} -&gt; point * t -&gt; point
  val <a href="#val-pointsub">pointSub</a> : {<a href="#fld-pointsub.prec">prec</a> : int} -&gt; point * point -&gt; t
  val <a href="#val-makerealinf">makeRealInf</a> : RealInf.t * Unit.t -&gt; real_inf_qty
  val <a href="#val-realinfvalue">realInfValue</a> : real_inf_qty -&gt; RealInf.t
  val <a href="#val-realinfunit">realInfUnit</a> : real_inf_qty -&gt; Unit.t
  val <a href="#val-realinfto">realInfTo</a> : real_inf_qty * Unit.t -&gt; real_inf_qty
  val <a href="#val-realinftoball">realInfToBall</a> : {<a href="#fld-realinftoball.prec">prec</a> : int} -&gt; real_inf_qty -&gt; t
  val <a href="#val-formatball">formatBall</a> : {<a href="#fld-formatball.mode">mode</a> : RealBall.fmt_mode, <a href="#fld-formatball.digits">digits</a> : int} -&gt; t -&gt; string
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Certified linear physical quantity enclosing true value in [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) with [`Unit.t`](../../units/sig/UNIT.md#type-t).

### <a name="type-point"></a>`point`

```sml
type point
```

Certified affine absolute-scale point enclosing true coordinate in [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t).

### <a name="type-real_inf_qty"></a>`real_inf_qty`

```sml
type real_inf_qty
```

Demand-driven exact real physical quantity backed by [`RealInf.t`](../../math/realinf/sig/REAL_INF.md#type-t).

## Construction &amp; CODATA Enclosures

### <a name="val-make"></a>`make`

```sml
val make : RealBall.t * Unit.t -> t
```

`make (b, u)` wraps [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) `b` with linear unit `u`.

### <a name="val-frommidrad"></a>`fromMidRad`

```sml
val fromMidRad : {mid : BigFloat.t, rad : Mag.t, unit : Unit.t} -> t
```

`fromMidRad {mid, rad, unit}` constructs `[mid +/- rad] unit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommidrad.mid"></a>`mid` | `BigFloat.t` |  |
| <a name="fld-frommidrad.rad"></a>`rad` | `Mag.t` |  |
| <a name="fld-frommidrad.unit"></a>`unit` | `Unit.t` |  |

### <a name="val-fromquantity"></a>`fromQuantity`

```sml
val fromQuantity : Quantity.t -> t
```

`fromQuantity q` wraps IEEE-754 [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) as an exact binary64 ball.

### <a name="val-fromexact"></a>`fromExact`

```sml
val fromExact : {prec : int} -> ExactQuantity.t -> t
```

`fromExact {prec} q` encloses exact rational [`ExactQuantity.t`](../../units/sig/QUANTITY_POLY.md#type-t) at `prec` bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromexact.prec"></a>`prec` | `int` |  |

### <a name="val-fromuncertain"></a>`fromUncertain`

```sml
val fromUncertain : {prec : int, k : real} -> UncertainQuantity.t -> t
```

`fromUncertain {prec, k} q` constructs a certified ball `[value +/- k * stdUnc]` enclosing `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromuncertain.prec"></a>`prec` | `int` |  |
| <a name="fld-fromuncertain.k"></a>`k` | `real` |  |

### <a name="val-fromcodata"></a>`fromCodata`

```sml
val fromCodata : {prec : int, k : real} -> PhysConst.const_entry -> t
```

`fromCodata {prec, k} entry` encloses a CODATA 2022 / IAU 2015 constant at `prec` bits.

Uses `k`\-sigma radius for measured constants and a tight certified enclosure for exact `pi`\-dependent constants.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcodata.prec"></a>`prec` | `int` |  |
| <a name="fld-fromcodata.k"></a>`k` | `real` |  |

### <a name="val-ball"></a>`ball`

```sml
val ball : t -> RealBall.t
```

`ball q` extracts the underlying [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t).

### <a name="val-mid"></a>`mid`

```sml
val mid : t -> BigFloat.t
```

`mid q` returns the [`BigFloat.t`](../../math/realinf/sig/BIG_FLOAT.md#type-t) midpoint of `q`.

### <a name="val-rad"></a>`rad`

```sml
val rad : t -> Mag.t
```

`rad q` returns the [`Mag.t`](../../math/realinf/sig/MAG.md#type-t) error radius of `q`.

### <a name="val-unit"></a>`unit`

```sml
val unit : t -> Unit.t
```

`unit q` returns the [`Unit.t`](../../units/sig/UNIT.md#type-t) of `q`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> Dimension.t
```

`dimension q` returns `Unit.dimension (unit q)`.

## Precision-Controlled Certified Conversions &amp; Arithmetic

### <a name="val-evalfactor"></a>`evalFactor`

```sml
val evalFactor : {prec : int} -> Unit.factor -> RealBall.t
```

`evalFactor {prec} f` evaluates exact symbolic `(rat * pi^p)` or empirical [`Unit.factor`](../../units/sig/UNIT.md#val-factor) to a certified [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) at `prec` bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evalfactor.prec"></a>`prec` | `int` |  |

### <a name="val-to"></a>`to`

```sml
val to : {prec : int} -> t * Unit.t -> t
```

`to {prec} (q, dst)` converts `q` to `dst` at `prec` bits with guaranteed rigorous error propagation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-to.prec"></a>`prec` | `int` |  |

### <a name="val-tobase"></a>`toBase`

```sml
val toBase : {prec : int} -> UnitRegistry.t * t -> t
```

`toBase {prec} (reg, q)` converts `q` to coherent base units of `reg` at `prec` bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tobase.prec"></a>`prec` | `int` |  |

### <a name="val-add"></a>`add`

```sml
val add : {prec : int} -> t * t -> t
```

`add {prec} (a, b)` converts `b` to `unit a` and computes certified `a + b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-add.prec"></a>`prec` | `int` |  |

### <a name="val-sub"></a>`sub`

```sml
val sub : {prec : int} -> t * t -> t
```

`sub {prec} (a, b)` converts `b` to `unit a` and computes certified `a - b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sub.prec"></a>`prec` | `int` |  |

### <a name="val-mul"></a>`mul`

```sml
val mul : {prec : int} -> t * t -> t
```

`mul {prec} (a, b)` computes certified `a * b` in `Unit.mul (unit a, unit b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mul.prec"></a>`prec` | `int` |  |

### <a name="val-divop"></a>`divOp`

```sml
val divOp : {prec : int} -> t * t -> t
```

`divOp {prec} (a, b)` computes certified `a / b` in `Unit.divOp (unit a, unit b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-divop.prec"></a>`prec` | `int` |  |

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg q` negates `q` exactly.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs q` computes certified `|q|`.

### <a name="val-pow"></a>`pow`

```sml
val pow : {prec : int} -> t * int -> t
```

`pow {prec} (q, n)` computes certified `q^n`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pow.prec"></a>`prec` | `int` |  |

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : {prec : int} -> t -> t
```

`sqrt {prec} q` computes certified `sqrt(q)` halving unit exponents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sqrt.prec"></a>`prec` | `int` |  |

### <a name="val-sin"></a>`sin`

```sml
val sin : {prec : int} -> t -> t
```

`sin {prec} q` computes certified `sin(q)` verifying angular or plain dimensionless unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sin.prec"></a>`prec` | `int` |  |

### <a name="val-cos"></a>`cos`

```sml
val cos : {prec : int} -> t -> t
```

`cos {prec} q` computes certified `cos(q)` verifying angular or plain dimensionless unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cos.prec"></a>`prec` | `int` |  |

### <a name="val-exp"></a>`exp`

```sml
val exp : {prec : int} -> t -> t
```

`exp {prec} q` computes certified `exp(q)` verifying plain dimensionless unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exp.prec"></a>`prec` | `int` |  |

### <a name="val-ln"></a>`ln`

```sml
val ln : {prec : int} -> t -> t
```

`ln {prec} q` computes certified `ln(q)` verifying plain dimensionless unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ln.prec"></a>`prec` | `int` |  |

### <a name="val-lt"></a>`lt`

```sml
val lt : {prec : int} -> t * t -> RealBall.tri
```

`lt {prec} (a, b)` returns a three-valued certified comparison `a < b` after converting `b` to `unit a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lt.prec"></a>`prec` | `int` |  |

## Certified Affine Points

### <a name="val-point"></a>`point`

```sml
val point : RealBall.t * Unit.t -> point
```

`point (b, u)` constructs a certified affine point in unit `u`.

### <a name="val-pointball"></a>`pointBall`

```sml
val pointBall : point -> RealBall.t
```

`pointBall p` returns the underlying [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t).

### <a name="val-pointunit"></a>`pointUnit`

```sml
val pointUnit : point -> Unit.t
```

`pointUnit p` returns the [`Unit.t`](../../units/sig/UNIT.md#type-t) of `p`.

### <a name="val-pointto"></a>`pointTo`

```sml
val pointTo : {prec : int} -> point * Unit.t -> point
```

`pointTo {prec} (p, dst)` converts certified affine point `p` to `dst` at `prec` bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pointto.prec"></a>`prec` | `int` |  |

### <a name="val-pointadd"></a>`pointAdd`

```sml
val pointAdd : {prec : int} -> point * t -> point
```

`pointAdd {prec} (p, d)` shifts certified point `p` by certified delta `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pointadd.prec"></a>`prec` | `int` |  |

### <a name="val-pointsub"></a>`pointSub`

```sml
val pointSub : {prec : int} -> point * point -> t
```

`pointSub {prec} (p1, p2)` computes certified displacement `p1 - p2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pointsub.prec"></a>`prec` | `int` |  |

## Demand-Driven Exact Real Quantities (\`RealInf.t\`)

### <a name="val-makerealinf"></a>`makeRealInf`

```sml
val makeRealInf : RealInf.t * Unit.t -> real_inf_qty
```

`makeRealInf (x, u)` wraps exact real `x` with linear unit `u`.

### <a name="val-realinfvalue"></a>`realInfValue`

```sml
val realInfValue : real_inf_qty -> RealInf.t
```

`realInfValue q` extracts [`RealInf.t`](../../math/realinf/sig/REAL_INF.md#type-t) from `q`.

### <a name="val-realinfunit"></a>`realInfUnit`

```sml
val realInfUnit : real_inf_qty -> Unit.t
```

`realInfUnit q` extracts [`Unit.t`](../../units/sig/UNIT.md#type-t) from `q`.

### <a name="val-realinfto"></a>`realInfTo`

```sml
val realInfTo : real_inf_qty * Unit.t -> real_inf_qty
```

`realInfTo (q, dst)` converts exact real quantity `q` to `dst` symbolically using exact [`RealInf.pi`](../../math/realinf/sig/REAL_INF.md#val-pi).

### <a name="val-realinftoball"></a>`realInfToBall`

```sml
val realInfToBall : {prec : int} -> real_inf_qty -> t
```

`realInfToBall {prec} q` evaluates `q` to a certified [`UnitBall.t`](#type-t) at `prec` bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-realinftoball.prec"></a>`prec` | `int` |  |

### <a name="val-formatball"></a>`formatBall`

```sml
val formatBall : {mode : RealBall.fmt_mode, digits : int} -> t -> string
```

`formatBall {mode, digits} q` formats `q` as a certified ball string followed by its unit symbol.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatball.mode"></a>`mode` | `RealBall.fmt_mode` |  |
| <a name="fld-formatball.digits"></a>`digits` | `int` |  |

---

<sub>Generated by runedoc from lib/units/realinf/unit\_ball\_sig.sml; do not edit.</sub>
