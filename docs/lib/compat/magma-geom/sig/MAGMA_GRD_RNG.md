# signature MAGMA_GRD_RNG

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRD_RNG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_grd\_rng\_sig.sml](../../../../../lib/compat/magma/geom/magma_grd_rng_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRD_RNG
structure MagmaGrdRng :> MAGMA_GRD_RNG where type grd_rng = PolarisedVar.polarised_var
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrdRng`](../str/MagmaGrdRng.md) | Typed Magma V2.30 polarised varieties and graded rings facade (`H128`: `GRDB`), dispatching directly to `PolarisedVar`. | [lib/compat/magma/geom/magma\_grd\_rng.sml](../../../../../lib/compat/magma/geom/magma_grd_rng.sml) |

Typed Magma V2.30 polarised varieties and graded rings facade (`H128`:
`GRDB`), wrapping [`POLARISED_VAR`](../../../math/scheme/sig/POLARISED_VAR.md) baskets and orbifold Hilbert series.

**Equivalents** Magma V2.30 Handbook Chapter H128 (`Hilbert Series of Polarised Varieties`).

## Contents

[Types](#types) &middot;
[Baskets and orbifold Riemann-Roch](#baskets-and-orbifold-riemann-roch) &middot;
[Polarised variety handles and canonical families](#polarised-variety-handles-and-canonical-families)

## Interface

<pre>
signature MAGMA_GRD_RNG =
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
  type <a href="#type-point_sing">point_sing</a> = {
    <a href="#fld-point_sing.index">index</a> : int,
    <a href="#fld-point_sing.weights">weights</a> : int list,
    <a href="#fld-point_sing.multiplicity">multiplicity</a> : int
  }
  type <a href="#type-curve_sing">curve_sing</a> = {
    <a href="#fld-curve_sing.index">index</a> : int,
    <a href="#fld-curve_sing.weights">weights</a> : int list,
    <a href="#fld-curve_sing.degree">degree</a> : Rational.t,
    <a href="#fld-curve_sing.normalnum">normalNum</a> : int
  }
  type <a href="#type-basket">basket</a> = {
    <a href="#fld-basket.points">points</a> : point_sing list,
    <a href="#fld-basket.curves">curves</a> : curve_sing list
  }
  type <a href="#type-hilbert_series">hilbert_series</a> = {
    <a href="#fld-hilbert_series.numerator">numerator</a> : IntPoly.t,
    <a href="#fld-hilbert_series.weights">weights</a> : int list
  }
  type <a href="#type-grd_rng">grd_rng</a>
  type <a href="#type-family_entry">family_entry</a> = {
    <a href="#fld-family_entry.name">name</a> : string,
    <a href="#fld-family_entry.codimension">codimension</a> : int,
    <a href="#fld-family_entry.weights">weights</a> : int list,
    <a href="#fld-family_entry.equationdegrees">equationDegrees</a> : int list,
    <a href="#fld-family_entry.basket">basket</a> : basket,
    <a href="#fld-family_entry.hilbert">hilbert</a> : hilbert_series
  }
  val <a href="#val-point">Point</a> : int * int list -&gt; point_sing
  val <a href="#val-basket">Basket</a> : (int * int list) list -&gt; basket
  val <a href="#val-isterminal">IsTerminal</a> : point_sing -&gt; bool
  val <a href="#val-iscanonical">IsCanonical</a> : point_sing -&gt; bool
  val <a href="#val-isgorensteinbasket">IsGorensteinBasket</a> : basket -&gt; bool
  val <a href="#val-hilbertseries">HilbertSeries</a> :
      budget * {<a href="#fld-hilbertseries.dim">dim</a> : int, <a href="#fld-hilbertseries.canonicalweight">canonicalWeight</a> : int, <a href="#fld-hilbertseries.initialgenera">initialGenera</a> : IntInf.int list, <a href="#fld-hilbertseries.basket">basket</a> : basket}
      -&gt; hilbert_series
  val <a href="#val-hilbertnumerator">HilbertNumerator</a> : hilbert_series * int list -&gt; IntPoly.t
  val <a href="#val-hilbertcoefficients">HilbertCoefficients</a> : budget * hilbert_series * int -&gt; IntInf.int vector
  val <a href="#val-findfirstgenerators">FindFirstGenerators</a> : budget * hilbert_series * int -&gt; int list
  val <a href="#val-k3hilbertseries">K3HilbertSeries</a> : budget * int * basket -&gt; hilbert_series
  val <a href="#val-fanohilbertseries">FanoHilbertSeries</a> : budget * int * IntInf.int list * basket -&gt; hilbert_series
  val <a href="#val-calabiyauhilbertseries">CalabiYauHilbertSeries</a> :
      budget * {<a href="#fld-calabiyauhilbertseries.h0">h0</a> : int, <a href="#fld-calabiyauhilbertseries.degree">degree</a> : Rational.t, <a href="#fld-calabiyauhilbertseries.c2dotd">c2DotD</a> : Rational.t, <a href="#fld-calabiyauhilbertseries.basket">basket</a> : basket}
      -&gt; hilbert_series
  val <a href="#val-dimension">Dimension</a> : grd_rng -&gt; int
  val <a href="#val-codimension">Codimension</a> : grd_rng -&gt; int
  val <a href="#val-weights">Weights</a> : grd_rng -&gt; int list
  val <a href="#val-degree">Degree</a> : grd_rng -&gt; Rational.t
  val <a href="#val-k3database">K3Database</a> : budget * int * int -&gt; family_entry list
  val <a href="#val-fanodatabase">FanoDatabase</a> : budget * int * int -&gt; family_entry list
  val <a href="#val-calabiyaudatabase">CalabiYauDatabase</a> : budget * int -&gt; family_entry list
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

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../../../math/scheme/sig/SCHEME_BUDGET.md#type-t).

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

### <a name="type-point_sing"></a>`point_sing`

```sml
type point_sing = {
  index : int,
  weights : int list,
  multiplicity : int
}
```

Cyclic quotient point singularity `(1/index)(weights)` matching [`POLARISED_VAR.quotient_sing`](../../../math/scheme/sig/POLARISED_VAR.md#type-quotient_sing).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point_sing.index"></a>`index` | `int` |  |
| <a name="fld-point_sing.weights"></a>`weights` | `int list` |  |
| <a name="fld-point_sing.multiplicity"></a>`multiplicity` | `int` |  |

### <a name="type-curve_sing"></a>`curve_sing`

```sml
type curve_sing = {
  index : int,
  weights : int list,
  degree : Rational.t,
  normalNum : int
}
```

Orbifold curve singularity matching [`POLARISED_VAR.curve_sing`](../../../math/scheme/sig/POLARISED_VAR.md#type-curve_sing).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curve_sing.index"></a>`index` | `int` |  |
| <a name="fld-curve_sing.weights"></a>`weights` | `int list` |  |
| <a name="fld-curve_sing.degree"></a>`degree` | `Rational.t` |  |
| <a name="fld-curve_sing.normalnum"></a>`normalNum` | `int` |  |

### <a name="type-basket"></a>`basket`

```sml
type basket = {
  points : point_sing list,
  curves : curve_sing list
}
```

Singularity basket matching [`POLARISED_VAR.basket`](../../../math/scheme/sig/POLARISED_VAR.md#type-basket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basket.points"></a>`points` | `point_sing list` |  |
| <a name="fld-basket.curves"></a>`curves` | `curve_sing list` |  |

### <a name="type-hilbert_series"></a>`hilbert_series`

```sml
type hilbert_series = {
  numerator : IntPoly.t,
  weights : int list
}
```

Rational Hilbert series matching [`POLARISED_VAR.hilbert_series`](../../../math/scheme/sig/POLARISED_VAR.md#type-hilbert_series).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_series.numerator"></a>`numerator` | `IntPoly.t` |  |
| <a name="fld-hilbert_series.weights"></a>`weights` | `int list` |  |

### <a name="type-grd_rng"></a>`grd_rng`

```sml
type grd_rng
```

Polarised variety handle ([`POLARISED_VAR.polarised_var`](../../../math/scheme/sig/POLARISED_VAR.md#type-polarised_var), refined via `where type`).

### <a name="type-family_entry"></a>`family_entry`

```sml
type family_entry = {
  name : string,
  codimension : int,
  weights : int list,
  equationDegrees : int list,
  basket : basket,
  hilbert : hilbert_series
}
```

Built-in graded ring family record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-family_entry.name"></a>`name` | `string` |  |
| <a name="fld-family_entry.codimension"></a>`codimension` | `int` |  |
| <a name="fld-family_entry.weights"></a>`weights` | `int list` |  |
| <a name="fld-family_entry.equationdegrees"></a>`equationDegrees` | `int list` |  |
| <a name="fld-family_entry.basket"></a>`basket` | `basket` |  |
| <a name="fld-family_entry.hilbert"></a>`hilbert` | `hilbert_series` |  |

## Baskets and orbifold Riemann-Roch

### <a name="val-point"></a>`Point`

```sml
val Point : int * int list -> point_sing
```

`Point (r, weights)` builds cyclic quotient singularity `(1/r)(weights)`.

**Equivalents** Magma V2.30 H128 [`Point`](#val-point).

### <a name="val-basket"></a>`Basket`

```sml
val Basket : (int * int list) list -> basket
```

`Basket pts` builds a singularity basket from `(r, weights)` pairs.

**Equivalents** Magma V2.30 H128 [`Basket`](#val-basket).

### <a name="val-isterminal"></a>`IsTerminal`

```sml
val IsTerminal : point_sing -> bool
```

`IsTerminal pt` tests Reid-Tai / Mori terminality of point singularity `pt`.

**Equivalents** Magma V2.30 H128 [`IsTerminal`](#val-isterminal).

### <a name="val-iscanonical"></a>`IsCanonical`

```sml
val IsCanonical : point_sing -> bool
```

`IsCanonical pt` tests Reid-Tai canonicity of point singularity `pt`.

**Equivalents** Magma V2.30 H128 [`IsCanonical`](#val-iscanonical).

### <a name="val-isgorensteinbasket"></a>`IsGorensteinBasket`

```sml
val IsGorensteinBasket : basket -> bool
```

`IsGorensteinBasket b` tests whether every singularity in `b` is Gorenstein.

**Equivalents** Magma V2.30 H128 `IsGorenstein`.

### <a name="val-hilbertseries"></a>`HilbertSeries`

```sml
val HilbertSeries :
    budget * {dim : int, canonicalWeight : int, initialGenera : IntInf.int list, basket : basket}
    -> hilbert_series
```

`HilbertSeries (bdg, args)` computes the orbifold Riemann-Roch rational Hilbert series.

**Equivalents** Magma V2.30 H128 [`HilbertSeries`](#val-hilbertseries).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertseries.dim"></a>`dim` | `int` |  |
| <a name="fld-hilbertseries.canonicalweight"></a>`canonicalWeight` | `int` |  |
| <a name="fld-hilbertseries.initialgenera"></a>`initialGenera` | `IntInf.int list` |  |
| <a name="fld-hilbertseries.basket"></a>`basket` | `basket` |  |

### <a name="val-hilbertnumerator"></a>`HilbertNumerator`

```sml
val HilbertNumerator : hilbert_series * int list -> IntPoly.t
```

`HilbertNumerator (hs, candWeights)` clears denominator factors for candidate weights `candWeights`.

**Equivalents** Magma V2.30 H128 [`HilbertNumerator`](#val-hilbertnumerator).

### <a name="val-hilbertcoefficients"></a>`HilbertCoefficients`

```sml
val HilbertCoefficients : budget * hilbert_series * int -> IntInf.int vector
```

`HilbertCoefficients (bdg, hs, maxDeg)` expands Hilbert series `hs` up to degree `maxDeg`.

### <a name="val-findfirstgenerators"></a>`FindFirstGenerators`

```sml
val FindFirstGenerators : budget * hilbert_series * int -> int list
```

`FindFirstGenerators (bdg, hs, maxWeight)` extracts minimal generator weights up to `maxWeight`.

**Equivalents** Magma V2.30 H128 [`FindFirstGenerators`](#val-findfirstgenerators).

### <a name="val-k3hilbertseries"></a>`K3HilbertSeries`

```sml
val K3HilbertSeries : budget * int * basket -> hilbert_series
```

`K3HilbertSeries (bdg, genus, b)` computes the Hilbert series of a polarised K3 surface.

**Equivalents** Magma V2.30 H128 `K3Surface`, [`HilbertSeries`](#val-hilbertseries).

### <a name="val-fanohilbertseries"></a>`FanoHilbertSeries`

```sml
val FanoHilbertSeries : budget * int * IntInf.int list * basket -> hilbert_series
```

`FanoHilbertSeries (bdg, fanoIndex, initialGenera, b)` computes the Hilbert series of a Q-Fano 3-fold.

**Equivalents** Magma V2.30 H128 `Fano`, [`HilbertSeries`](#val-hilbertseries).

### <a name="val-calabiyauhilbertseries"></a>`CalabiYauHilbertSeries`

```sml
val CalabiYauHilbertSeries :
    budget * {h0 : int, degree : Rational.t, c2DotD : Rational.t, basket : basket}
    -> hilbert_series
```

`CalabiYauHilbertSeries (bdg, args)` computes the Hilbert series of a Calabi-Yau 3-fold.

**Equivalents** Magma V2.30 H128 `CalabiYau`, [`HilbertSeries`](#val-hilbertseries).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calabiyauhilbertseries.h0"></a>`h0` | `int` |  |
| <a name="fld-calabiyauhilbertseries.degree"></a>`degree` | `Rational.t` |  |
| <a name="fld-calabiyauhilbertseries.c2dotd"></a>`c2DotD` | `Rational.t` |  |
| <a name="fld-calabiyauhilbertseries.basket"></a>`basket` | `basket` |  |

## Polarised variety handles and canonical families

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : grd_rng -> int
```

`Dimension v` returns the geometric dimension of polarised variety `v`.

### <a name="val-codimension"></a>`Codimension`

```sml
val Codimension : grd_rng -> int
```

`Codimension v` returns the weighted-projective codimension of `v`.

### <a name="val-weights"></a>`Weights`

```sml
val Weights : grd_rng -> int list
```

`Weights v` returns the ambient generator weights of `v`.

**Equivalents** Magma V2.30 H128 [`Weights`](#val-weights).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : grd_rng -> Rational.t
```

`Degree v` returns the polarised orbifold degree of `v`.

**Equivalents** Magma V2.30 H128 [`Degree`](#val-degree).

### <a name="val-k3database"></a>`K3Database`

```sml
val K3Database : budget * int * int -> family_entry list
```

`K3Database (bdg, maxCodim, maxGenus)` lists built-in canonical K3 graded ring families.

**Equivalents** Magma V2.30 H128 [`K3Database`](#val-k3database).

### <a name="val-fanodatabase"></a>`FanoDatabase`

```sml
val FanoDatabase : budget * int * int -> family_entry list
```

`FanoDatabase (bdg, fanoIndex, maxCodim)` lists built-in canonical Q-Fano 3-fold families.

**Equivalents** Magma V2.30 H128 [`FanoDatabase`](#val-fanodatabase).

### <a name="val-calabiyaudatabase"></a>`CalabiYauDatabase`

```sml
val CalabiYauDatabase : budget * int -> family_entry list
```

`CalabiYauDatabase (bdg, maxCodim)` lists built-in canonical Calabi-Yau 3-fold families.

**Equivalents** Magma V2.30 H128 `CalabiYau`.

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_grd\_rng\_sig.sml; do not edit.</sub>
