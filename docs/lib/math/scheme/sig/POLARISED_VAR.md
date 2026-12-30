# signature POLARISED_VAR

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **POLARISED_VAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/polarised\_var\_sig.sml](../../../../../lib/math/scheme/polarised_var_sig.sml) |

## Synopsis

```sml
signature POLARISED_VAR
structure PolarisedVar :> POLARISED_VAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolarisedVar`](../str/PolarisedVar.md) |  | [lib/math/scheme/polarised\_var.sml](../../../../../lib/math/scheme/polarised_var.sml) |

Brown-Kasprzyk polarised varieties, orbifold Riemann-Roch, baskets of
cyclic quotient singularities, and K3, Fano, and Calabi-Yau Hilbert series.

Implements Reid's orbifold Riemann-Roch basket corrections `(1/r)(a_1, ..., a_d)`, Hilbert series and numerator extraction for candidate generator
weights, Gorenstein symmetry verification, and canonical graded ring families.

**Equivalents** Magma V2.30 H128 `Point`, `Curve`, `Basket`, `HilbertSeries`,
`HilbertNumerator`, [`K3Surface`](#con-k3surface), `Fano`, `CalabiYau`, `FindFirstGenerators`,
`GRDB`.

## Contents

[Types](#types) &middot;
[Baskets of cyclic quotient singularities](#baskets-of-cyclic-quotient-singularities) &middot;
[Orbifold Riemann-Roch and Hilbert series](#orbifold-riemann-roch-and-hilbert-series) &middot;
[Polarised variety handles and canonical graded ring families](#polarised-variety-handles-and-canonical-graded-ring-families)

## Interface

<pre>
signature POLARISED_VAR =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-budget.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-budget.maxpoints">maxPoints</a> : int,
    <a href="#fld-budget.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-budget.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-budget.maxfancones">maxFanCones</a> : int
  }
  type <a href="#type-quotient_sing">quotient_sing</a> = {
    <a href="#fld-quotient_sing.index">index</a> : int,
    <a href="#fld-quotient_sing.weights">weights</a> : int list,
    <a href="#fld-quotient_sing.multiplicity">multiplicity</a> : int
  }
  type <a href="#type-curve_sing">curve_sing</a> = {
    <a href="#fld-curve_sing.index">index</a> : int,
    <a href="#fld-curve_sing.weights">weights</a> : int list,
    <a href="#fld-curve_sing.degree">degree</a> : Rational.t,
    <a href="#fld-curve_sing.normalnum">normalNum</a> : int
  }
  type <a href="#type-basket">basket</a> = {
    <a href="#fld-basket.points">points</a> : quotient_sing list,
    <a href="#fld-basket.curves">curves</a> : curve_sing list
  }
  type <a href="#type-hilbert_series">hilbert_series</a> = {
    <a href="#fld-hilbert_series.numerator">numerator</a> : IntPoly.t,
    <a href="#fld-hilbert_series.weights">weights</a> : int list
  }
  datatype <a href="#type-variety_family">variety_family</a> =
      <a href="#con-k3surface">K3Surface</a>
    | <a href="#con-fanothreefold">FanoThreefold</a>
    | <a href="#con-calabiyauthreefold">CalabiYauThreefold</a>
    | <a href="#con-canonicalcurve">CanonicalCurve</a>
    | <a href="#con-generalpolarised">GeneralPolarised</a>
  type <a href="#type-polarised_var">polarised_var</a>
  type <a href="#type-graded_ring_family">graded_ring_family</a> = {
    <a href="#fld-graded_ring_family.family">family</a> : variety_family,
    <a href="#fld-graded_ring_family.name">name</a> : string,
    <a href="#fld-graded_ring_family.codimension">codimension</a> : int,
    <a href="#fld-graded_ring_family.weights">weights</a> : int list,
    <a href="#fld-graded_ring_family.equationdegrees">equationDegrees</a> : int list,
    <a href="#fld-graded_ring_family.basket">basket</a> : basket,
    <a href="#fld-graded_ring_family.hilbert">hilbert</a> : hilbert_series
  }
  val <a href="#val-emptybasket">emptyBasket</a> : basket
  val <a href="#val-pointsingularity">pointSingularity</a> : int * int list -&gt; quotient_sing
  val <a href="#val-basketfrompoints">basketFromPoints</a> : (int * int list) list -&gt; basket
  val <a href="#val-basketaddpoint">basketAddPoint</a> : basket * quotient_sing -&gt; basket
  val <a href="#val-basketaddcurve">basketAddCurve</a> : basket * curve_sing -&gt; basket
  val <a href="#val-isterminalpoint">isTerminalPoint</a> : quotient_sing -&gt; bool
  val <a href="#val-iscanonicalpoint">isCanonicalPoint</a> : quotient_sing -&gt; bool
  val <a href="#val-isgorensteinbasket">isGorensteinBasket</a> : basket -&gt; bool
  val <a href="#val-basketindex">basketIndex</a> : basket -&gt; int
  val <a href="#val-orbifoldcorrection">orbifoldCorrection</a> : quotient_sing * int * int -&gt; Rational.t
  val <a href="#val-hilbertseriesfromdata">hilbertSeriesFromData</a> :
      budget -&gt; {<a href="#fld-hilbertseriesfromdata.dim">dim</a> : int, <a href="#fld-hilbertseriesfromdata.canonicalweight">canonicalWeight</a> : int, <a href="#fld-hilbertseriesfromdata.initialgenera">initialGenera</a> : IntInf.int list, <a href="#fld-hilbertseriesfromdata.basket">basket</a> : basket}
      -&gt; hilbert_series
  val <a href="#val-k3hilbertseries">k3HilbertSeries</a> : budget -&gt; {<a href="#fld-k3hilbertseries.genus">genus</a> : int, <a href="#fld-k3hilbertseries.basket">basket</a> : basket} -&gt; hilbert_series
  val <a href="#val-fanothreefoldhilbertseries">fanoThreefoldHilbertSeries</a> :
      budget -&gt; {<a href="#fld-fanothreefoldhilbertseries.fanoindex">fanoIndex</a> : int, <a href="#fld-fanothreefoldhilbertseries.initialgenera">initialGenera</a> : IntInf.int list, <a href="#fld-fanothreefoldhilbertseries.basket">basket</a> : basket} -&gt; hilbert_series
  val <a href="#val-calabiyauthreefoldhilbertseries">calabiYauThreefoldHilbertSeries</a> :
      budget -&gt; {<a href="#fld-calabiyauthreefoldhilbertseries.h0">h0</a> : int, <a href="#fld-calabiyauthreefoldhilbertseries.degree">degree</a> : Rational.t, <a href="#fld-calabiyauthreefoldhilbertseries.c2dotd">c2DotD</a> : Rational.t, <a href="#fld-calabiyauthreefoldhilbertseries.basket">basket</a> : basket} -&gt; hilbert_series
  val <a href="#val-hilbertnumerator">hilbertNumerator</a> : hilbert_series * int list -&gt; IntPoly.t
  val <a href="#val-hilbertcoeffs">hilbertCoeffs</a> : budget -&gt; hilbert_series * int -&gt; IntInf.int vector
  val <a href="#val-isgorensteinseries">isGorensteinSeries</a> : hilbert_series -&gt; bool
  val <a href="#val-findfirstgenerators">findFirstGenerators</a> : budget -&gt; hilbert_series * int -&gt; int list
  val <a href="#val-create">create</a> :
      budget
      -&gt; {<a href="#fld-create.family">family</a> : variety_family, <a href="#fld-create.dim">dim</a> : int, <a href="#fld-create.canonicalweight">canonicalWeight</a> : int,
          <a href="#fld-create.weights">weights</a> : int list, <a href="#fld-create.hilbert">hilbert</a> : hilbert_series, <a href="#fld-create.basket">basket</a> : basket}
      -&gt; polarised_var
  val <a href="#val-familyof">familyOf</a> : polarised_var -&gt; variety_family
  val <a href="#val-dimension">dimension</a> : polarised_var -&gt; int
  val <a href="#val-codimension">codimension</a> : polarised_var -&gt; int
  val <a href="#val-canonicalweight">canonicalWeight</a> : polarised_var -&gt; int
  val <a href="#val-weights">weights</a> : polarised_var -&gt; int list
  val <a href="#val-basketof">basketOf</a> : polarised_var -&gt; basket
  val <a href="#val-hilbertof">hilbertOf</a> : polarised_var -&gt; hilbert_series
  val <a href="#val-degree">degree</a> : polarised_var -&gt; Rational.t
  val <a href="#val-expectedequationdegrees">expectedEquationDegrees</a> : polarised_var -&gt; int list
  val <a href="#val-checkhilbertconsistency">checkHilbertConsistency</a> : budget -&gt; polarised_var * int -&gt; bool
  val <a href="#val-k3families">k3Families</a> : budget -&gt; {<a href="#fld-k3families.maxcodimension">maxCodimension</a> : int, <a href="#fld-k3families.maxgenus">maxGenus</a> : int} -&gt; graded_ring_family list
  val <a href="#val-fanothreefoldfamilies">fanoThreefoldFamilies</a> :
      budget -&gt; {<a href="#fld-fanothreefoldfamilies.fanoindex">fanoIndex</a> : int, <a href="#fld-fanothreefoldfamilies.maxcodimension">maxCodimension</a> : int} -&gt; graded_ring_family list
  val <a href="#val-calabiyaufamilies">calabiYauFamilies</a> : budget -&gt; {<a href="#fld-calabiyaufamilies.maxcodimension">maxCodimension</a> : int} -&gt; graded_ring_family list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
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

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../sig/SCHEME_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxambientdim"></a>`maxAmbientDim` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxblowupsteps"></a>`maxBlowupSteps` | `int` |  |
| <a name="fld-budget.maxtwistrange"></a>`maxTwistRange` | `int` |  |
| <a name="fld-budget.maxpoints"></a>`maxPoints` | `int` |  |
| <a name="fld-budget.maxprecisionbits"></a>`maxPrecisionBits` | `int` |  |
| <a name="fld-budget.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` |  |
| <a name="fld-budget.maxfancones"></a>`maxFanCones` | `int` |  |

### <a name="type-quotient_sing"></a>`quotient_sing`

```sml
type quotient_sing = {
  index : int,
  weights : int list,
  multiplicity : int
}
```

Cyclic quotient point singularity `(1/index)(weights)` occurring with `multiplicity >= 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient_sing.index"></a>`index` | `int` | Cyclic group order `r >= 2`. |
| <a name="fld-quotient_sing.weights"></a>`weights` | `int list` | Positive integer weights `[a_1, ..., a_d]` modulo `r`. |
| <a name="fld-quotient_sing.multiplicity"></a>`multiplicity` | `int` | Number of points of this singularity type in the basket (`>= 1`). |

### <a name="type-curve_sing"></a>`curve_sing`

```sml
type curve_sing = {
  index : int,
  weights : int list,
  degree : Rational.t,
  normalNum : int
}
```

One-dimensional curve of transverse cyclic quotient singularities (for 3-folds).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curve_sing.index"></a>`index` | `int` | Transverse cyclic index `r >= 2`. |
| <a name="fld-curve_sing.weights"></a>`weights` | `int list` | Transverse weights `[a_1, a_2]` modulo `r`. |
| <a name="fld-curve_sing.degree"></a>`degree` | `Rational.t` | Orbifold degree `deg(C)` of the singular curve. |
| <a name="fld-curve_sing.normalnum"></a>`normalNum` | `int` | Normal-bundle integer parameter `N` in Reid's orbifold formula. |

### <a name="type-basket"></a>`basket`

```sml
type basket = {
  points : quotient_sing list,
  curves : curve_sing list
}
```

Basket of cyclic quotient point and curve singularities on a polarised orbifold.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basket.points"></a>`points` | `quotient_sing list` | Point quotient singularities in canonical order. |
| <a name="fld-basket.curves"></a>`curves` | `curve_sing list` | Curve quotient singularities (empty for surfaces). |

### <a name="type-hilbert_series"></a>`hilbert_series`

```sml
type hilbert_series = {
  numerator : IntPoly.t,
  weights : int list
}
```

Rational Hilbert series `numerator(t) / prod_{w in weights} (1 - t^w)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_series.numerator"></a>`numerator` | `IntPoly.t` | Numerator polynomial `P(t)` in `Z[t]`. |
| <a name="fld-hilbert_series.weights"></a>`weights` | `int list` | Positive generator weights `[w_0, ..., w_n]`. |

### <a name="type-variety_family"></a>`variety_family`

```sml
datatype variety_family =
    K3Surface
  | FanoThreefold
  | CalabiYauThreefold
  | CanonicalCurve
  | GeneralPolarised
```

Classification of canonical polarised variety families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-k3surface"></a>`K3Surface` |  | Polarised K3 surface (`dim = 2, k = 0`). |
| <a name="con-fanothreefold"></a>`FanoThreefold` |  | Polarised Q-Fano 3-fold (`dim = 3, k < 0`). |
| <a name="con-calabiyauthreefold"></a>`CalabiYauThreefold` |  | Polarised Calabi-Yau 3-fold (`dim = 3, k = 0`). |
| <a name="con-canonicalcurve"></a>`CanonicalCurve` |  | Polarised canonical curve (`dim = 1, k = 1`). |
| <a name="con-generalpolarised"></a>`GeneralPolarised` |  | General polarised graded ring `Proj R(X, D)`. |

### <a name="type-polarised_var"></a>`polarised_var`

```sml
type polarised_var
```

Immutable polarised variety handle carrying invariants, basket, weights, and Hilbert series.

### <a name="type-graded_ring_family"></a>`graded_ring_family`

```sml
type graded_ring_family = {
  family : variety_family,
  name : string,
  codimension : int,
  weights : int list,
  equationDegrees : int list,
  basket : basket,
  hilbert : hilbert_series
}
```

Built-in canonical graded ring family entry (K3, Fano 3-fold, or Calabi-Yau 3-fold).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graded_ring_family.family"></a>`family` | `variety_family` | Variety family classification. |
| <a name="fld-graded_ring_family.name"></a>`name` | `string` | Human-readable identifier (e.g. `"K3(1,1,1,1)_4"`). |
| <a name="fld-graded_ring_family.codimension"></a>`codimension` | `int` | Embedding codimension in weighted projective space. |
| <a name="fld-graded_ring_family.weights"></a>`weights` | `int list` | Ambient weighted projective space weights. |
| <a name="fld-graded_ring_family.equationdegrees"></a>`equationDegrees` | `int list` | Degrees of minimal defining equations (or syzygies in codim `>= 3`). |
| <a name="fld-graded_ring_family.basket"></a>`basket` | `basket` | Basket of cyclic quotient singularities. |
| <a name="fld-graded_ring_family.hilbert"></a>`hilbert` | `hilbert_series` | Exact rational Hilbert series of the graded ring. |

## Baskets of cyclic quotient singularities

### <a name="val-emptybasket"></a>`emptyBasket`

```sml
val emptyBasket : basket
```

Empty singularity basket representing a smooth polarised variety.

### <a name="val-pointsingularity"></a>`pointSingularity`

```sml
val pointSingularity : int * int list -> quotient_sing
```

`pointSingularity (r, weights)` constructs a validated cyclic quotient point singularity `(1/r)(weights)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 2` or `weights` is empty or non-positive.

**Equivalents** Magma V2.30 H128 `Point(r, weights)`.

### <a name="val-basketfrompoints"></a>`basketFromPoints`

```sml
val basketFromPoints : (int * int list) list -> basket
```

`basketFromPoints pts` constructs a canonical basket from `(r, weights)` pairs, merging duplicates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on any invalid point singularity.

**Equivalents** Magma V2.30 H128 `Basket`.

### <a name="val-basketaddpoint"></a>`basketAddPoint`

```sml
val basketAddPoint : basket * quotient_sing -> basket
```

`basketAddPoint (b, pt)` inserts point singularity `pt` into basket `b`.

### <a name="val-basketaddcurve"></a>`basketAddCurve`

```sml
val basketAddCurve : basket * curve_sing -> basket
```

`basketAddCurve (b, crv)` inserts curve singularity `crv` into basket `b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#index crv < 2` or `#weights crv` is empty.

### <a name="val-isterminalpoint"></a>`isTerminalPoint`

```sml
val isTerminalPoint : quotient_sing -> bool
```

`isTerminalPoint pt` tests Reid-Tai / Mori terminality of cyclic quotient singularity `pt`.

**Equivalents** Magma V2.30 H128 `IsTerminal`.

### <a name="val-iscanonicalpoint"></a>`isCanonicalPoint`

```sml
val isCanonicalPoint : quotient_sing -> bool
```

`isCanonicalPoint pt` tests Reid-Tai canonicity (`age >= 1`) of cyclic quotient singularity `pt`.

**Equivalents** Magma V2.30 H128 `IsCanonical`.

### <a name="val-isgorensteinbasket"></a>`isGorensteinBasket`

```sml
val isGorensteinBasket : basket -> bool
```

`isGorensteinBasket b` tests whether every singularity in `b` is Gorenstein (`sum weights = 0 mod r`).

**Equivalents** Magma V2.30 H128 `IsGorenstein`.

### <a name="val-basketindex"></a>`basketIndex`

```sml
val basketIndex : basket -> int
```

`basketIndex b` returns the LCM of all singularity indices in `b` (`1` for [`emptyBasket`](#val-emptybasket)).

## Orbifold Riemann-Roch and Hilbert series

### <a name="val-orbifoldcorrection"></a>`orbifoldCorrection`

```sml
val orbifoldCorrection : quotient_sing * int * int -> Rational.t
```

`orbifoldCorrection (pt, canonicalWeight, n)` computes Reid's rational orbifold Riemann-Roch contribution of `pt` at twist `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` is invalid.

### <a name="val-hilbertseriesfromdata"></a>`hilbertSeriesFromData`

```sml
val hilbertSeriesFromData :
    budget -> {dim : int, canonicalWeight : int, initialGenera : IntInf.int list, basket : basket}
    -> hilbert_series
```

`hilbertSeriesFromData bdg args` computes the rational Hilbert series from dimension, canonical weight, initial genera, and basket.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid dimension or inconsistent orbifold data.

**Equivalents** Magma V2.30 H128 `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertseriesfromdata.dim"></a>`dim` | `int` |  |
| <a name="fld-hilbertseriesfromdata.canonicalweight"></a>`canonicalWeight` | `int` |  |
| <a name="fld-hilbertseriesfromdata.initialgenera"></a>`initialGenera` | `IntInf.int list` |  |
| <a name="fld-hilbertseriesfromdata.basket"></a>`basket` | `basket` |  |

### <a name="val-k3hilbertseries"></a>`k3HilbertSeries`

```sml
val k3HilbertSeries : budget -> {genus : int, basket : basket} -> hilbert_series
```

`k3HilbertSeries bdg {genus, basket}` computes the orbifold Hilbert series of a polarised K3 surface of genus `genus`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `genus < ~1` or `basket` fails K3 local Gorenstein conditions.

**Equivalents** Magma V2.30 H128 [`K3Surface`](#con-k3surface), `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-k3hilbertseries.genus"></a>`genus` | `int` |  |
| <a name="fld-k3hilbertseries.basket"></a>`basket` | `basket` |  |

### <a name="val-fanothreefoldhilbertseries"></a>`fanoThreefoldHilbertSeries`

```sml
val fanoThreefoldHilbertSeries :
    budget -> {fanoIndex : int, initialGenera : IntInf.int list, basket : basket} -> hilbert_series
```

`fanoThreefoldHilbertSeries bdg {fanoIndex, initialGenera, basket}` computes the Hilbert series of a Q-Fano 3-fold.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `fanoIndex < 1` or `basket` is non-terminal.

**Equivalents** Magma V2.30 H128 `Fano`, `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fanothreefoldhilbertseries.fanoindex"></a>`fanoIndex` | `int` |  |
| <a name="fld-fanothreefoldhilbertseries.initialgenera"></a>`initialGenera` | `IntInf.int list` |  |
| <a name="fld-fanothreefoldhilbertseries.basket"></a>`basket` | `basket` |  |

### <a name="val-calabiyauthreefoldhilbertseries"></a>`calabiYauThreefoldHilbertSeries`

```sml
val calabiYauThreefoldHilbertSeries :
    budget -> {h0 : int, degree : Rational.t, c2DotD : Rational.t, basket : basket} -> hilbert_series
```

`calabiYauThreefoldHilbertSeries bdg args` computes the orbifold Hilbert series of a Calabi-Yau 3-fold.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid invariants.

**Equivalents** Magma V2.30 H128 `CalabiYau`, `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calabiyauthreefoldhilbertseries.h0"></a>`h0` | `int` |  |
| <a name="fld-calabiyauthreefoldhilbertseries.degree"></a>`degree` | `Rational.t` |  |
| <a name="fld-calabiyauthreefoldhilbertseries.c2dotd"></a>`c2DotD` | `Rational.t` |  |
| <a name="fld-calabiyauthreefoldhilbertseries.basket"></a>`basket` | `basket` |  |

### <a name="val-hilbertnumerator"></a>`hilbertNumerator`

```sml
val hilbertNumerator : hilbert_series * int list -> IntPoly.t
```

`hilbertNumerator (hs, candWeights)` computes `hs(t) * prod_{w in candWeights} (1 - t^w)` when polynomial.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `candWeights` does not clear the denominator of `hs`.

**Equivalents** Magma V2.30 H128 `HilbertNumerator`.

### <a name="val-hilbertcoeffs"></a>`hilbertCoeffs`

```sml
val hilbertCoeffs : budget -> hilbert_series * int -> IntInf.int vector
```

`hilbertCoeffs bdg (hs, maxDeg)` expands rational Hilbert series `hs` into `[P_0, ..., P_maxDeg]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxDeg < 0` or `Budget` if `maxDeg > #maxDegree bdg`.

### <a name="val-isgorensteinseries"></a>`isGorensteinSeries`

```sml
val isGorensteinSeries : hilbert_series -> bool
```

`isGorensteinSeries hs` tests palindromic Gorenstein symmetry of `#numerator hs`.

**Equivalents** Magma V2.30 H128 `IsGorenstein`.

### <a name="val-findfirstgenerators"></a>`findFirstGenerators`

```sml
val findFirstGenerators : budget -> hilbert_series * int -> int list
```

`findFirstGenerators bdg (hs, maxWeight)` greedily extracts minimal graded ring generator weights up to `maxWeight`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 H128 `FindFirstGenerators`.

## Polarised variety handles and canonical graded ring families

### <a name="val-create"></a>`create`

```sml
val create :
    budget
    -> {family : variety_family, dim : int, canonicalWeight : int,
        weights : int list, hilbert : hilbert_series, basket : basket}
    -> polarised_var
```

`create bdg args` validates and builds a [`polarised_var`](#type-polarised_var) handle.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on inconsistent dimension, weights, or Hilbert series.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.family"></a>`family` | `variety_family` |  |
| <a name="fld-create.dim"></a>`dim` | `int` |  |
| <a name="fld-create.canonicalweight"></a>`canonicalWeight` | `int` |  |
| <a name="fld-create.weights"></a>`weights` | `int list` |  |
| <a name="fld-create.hilbert"></a>`hilbert` | `hilbert_series` |  |
| <a name="fld-create.basket"></a>`basket` | `basket` |  |

### <a name="val-familyof"></a>`familyOf`

```sml
val familyOf : polarised_var -> variety_family
```

`familyOf v` returns the [`variety_family`](#type-variety_family) classification of `v`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : polarised_var -> int
```

`dimension v` returns the geometric dimension `d` of `v`.

### <a name="val-codimension"></a>`codimension`

```sml
val codimension : polarised_var -> int
```

`codimension v` returns the embedding codimension `length (weights v) - 1 - dimension v`.

### <a name="val-canonicalweight"></a>`canonicalWeight`

```sml
val canonicalWeight : polarised_var -> int
```

`canonicalWeight v` returns the canonical weight `k` with `K_X = O_X(k)`.

### <a name="val-weights"></a>`weights`

```sml
val weights : polarised_var -> int list
```

`weights v` returns the ambient weighted projective generator weights of `v`.

**Equivalents** Magma V2.30 H128 `Weights`.

### <a name="val-basketof"></a>`basketOf`

```sml
val basketOf : polarised_var -> basket
```

`basketOf v` returns the orbifold singularity basket of `v`.

**Equivalents** Magma V2.30 H128 `Basket`.

### <a name="val-hilbertof"></a>`hilbertOf`

```sml
val hilbertOf : polarised_var -> hilbert_series
```

`hilbertOf v` returns the rational Hilbert series of `v`.

**Equivalents** Magma V2.30 H128 `HilbertSeries`.

### <a name="val-degree"></a>`degree`

```sml
val degree : polarised_var -> Rational.t
```

`degree v` returns the polarised orbifold degree `D^d` extracted from the leading term of `hilbertOf v`.

**Equivalents** Magma V2.30 H128 `Degree`.

### <a name="val-expectedequationdegrees"></a>`expectedEquationDegrees`

```sml
val expectedEquationDegrees : polarised_var -> int list
```

`expectedEquationDegrees v` returns the predicted defining equation degrees read from [`hilbertNumerator`](#val-hilbertnumerator).

### <a name="val-checkhilbertconsistency"></a>`checkHilbertConsistency`

```sml
val checkHilbertConsistency : budget -> polarised_var * int -> bool
```

`checkHilbertConsistency bdg (v, maxDeg)` independently verifies orbifold Riemann-Roch counts against [`hilbertCoeffs`](#val-hilbertcoeffs).

### <a name="val-k3families"></a>`k3Families`

```sml
val k3Families : budget -> {maxCodimension : int, maxGenus : int} -> graded_ring_family list
```

`k3Families bdg {maxCodimension, maxGenus}` returns built-in canonical polarised K3 graded ring families.

**Equivalents** Magma V2.30 H128 `K3Database`, [`K3Surface`](#con-k3surface).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-k3families.maxcodimension"></a>`maxCodimension` | `int` |  |
| <a name="fld-k3families.maxgenus"></a>`maxGenus` | `int` |  |

### <a name="val-fanothreefoldfamilies"></a>`fanoThreefoldFamilies`

```sml
val fanoThreefoldFamilies :
    budget -> {fanoIndex : int, maxCodimension : int} -> graded_ring_family list
```

`fanoThreefoldFamilies bdg {fanoIndex, maxCodimension}` returns built-in canonical Q-Fano 3-fold graded ring families.

**Equivalents** Magma V2.30 H128 `FanoDatabase`, `Fano`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fanothreefoldfamilies.fanoindex"></a>`fanoIndex` | `int` |  |
| <a name="fld-fanothreefoldfamilies.maxcodimension"></a>`maxCodimension` | `int` |  |

### <a name="val-calabiyaufamilies"></a>`calabiYauFamilies`

```sml
val calabiYauFamilies : budget -> {maxCodimension : int} -> graded_ring_family list
```

`calabiYauFamilies bdg {maxCodimension}` returns built-in canonical Calabi-Yau 3-fold graded ring families.

**Equivalents** Magma V2.30 H128 `CalabiYau`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calabiyaufamilies.maxcodimension"></a>`maxCodimension` | `int` |  |

---

<sub>Generated by runedoc from lib/math/scheme/polarised\_var\_sig.sml; do not edit.</sub>
