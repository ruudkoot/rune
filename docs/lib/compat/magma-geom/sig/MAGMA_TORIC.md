# signature MAGMA_TORIC

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_TORIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_toric\_sig.sml](../../../../../lib/compat/magma/geom/magma_toric_sig.sml) |

## Synopsis

```sml
signature MAGMA_TORIC
structure MagmaToric :> MAGMA_TORIC where type tor_var = ToricVar.toric_var and type tor_div = ToricVar.toric_divisor and type tor_map = ToricVar.toric_map
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaToric`](../str/MagmaToric.md) | Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), dispatching directly to `ToricVar` and `MathTables.polytopeHook`. | [lib/compat/magma/geom/magma\_toric.sml](../../../../../lib/compat/magma/geom/magma_toric.sml) |

Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), wrapping
[`TORIC_VAR`](../../../math/scheme/sig/TORIC_VAR.md) fans, Cox rings, divisors, Mori/Nef cones, and resolutions.

**Equivalents** Magma V2.30 Handbook Chapter H129 (`TorVar`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Divisors, class and Picard groups, cones, resolutions, and maps](#divisors-class-and-picard-groups-cones-resolutions-and-maps)

## Interface

<pre>
signature MAGMA_TORIC =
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
  type <a href="#type-tor_var">tor_var</a>
  type <a href="#type-tor_div">tor_div</a>
  type <a href="#type-tor_map">tor_map</a>
  type <a href="#type-cox_ring">cox_ring</a> = {
    <a href="#fld-cox_ring.ringspec">ringSpec</a> : MPoly.ring_spec,
    <a href="#fld-cox_ring.gradingmatrix">gradingMatrix</a> : IntMat.t,
    <a href="#fld-cox_ring.irrelevantidealgens">irrelevantIdealGens</a> : int list list,
    <a href="#fld-cox_ring.divisorclassgroup">divisorClassGroup</a> : AbelianGroup.t
  }
  val <a href="#val-toricvariety">ToricVariety</a> : Cone.fan * string vector -&gt; tor_var
  val <a href="#val-toricvarietyfrompolytope">ToricVarietyFromPolytope</a> : Polytope.t * string vector -&gt; tor_var
  val <a href="#val-toricvarietyfromfanopolytope">ToricVarietyFromFanoPolytope</a> : Polytope.t * string vector -&gt; tor_var
  val <a href="#val-toricvarietyfromdatabase">ToricVarietyFromDatabase</a> : MathData.config * int * int -&gt; tor_var option
  val <a href="#val-projectivespace">ProjectiveSpace</a> : int -&gt; tor_var
  val <a href="#val-weightedprojectivespace">WeightedProjectiveSpace</a> : int vector -&gt; tor_var
  val <a href="#val-hirzebruchsurface">HirzebruchSurface</a> : int -&gt; tor_var
  val <a href="#val-dimension">Dimension</a> : tor_var -&gt; int
  val <a href="#val-fan">Fan</a> : tor_var -&gt; Cone.fan
  val <a href="#val-rays">Rays</a> : tor_var -&gt; IntInf.int vector list
  val <a href="#val-coxring">CoxRing</a> : tor_var -&gt; cox_ring
  val <a href="#val-isnonsingular">IsNonsingular</a> : tor_var -&gt; bool
  val <a href="#val-issimplicial">IsSimplicial</a> : tor_var -&gt; bool
  val <a href="#val-iscomplete">IsComplete</a> : tor_var -&gt; bool
  val <a href="#val-isprojective">IsProjective</a> : budget * tor_var -&gt; bool
  val <a href="#val-isfano">IsFano</a> : budget * tor_var -&gt; bool
  val <a href="#val-divisor">Divisor</a> : tor_var * IntInf.int vector -&gt; tor_div
  val <a href="#val-canonicaldivisor">CanonicalDivisor</a> : tor_var -&gt; tor_div
  val <a href="#val-iscartier">IsCartier</a> : tor_div -&gt; bool
  val <a href="#val-isqcartier">IsQCartier</a> : tor_div -&gt; bool
  val <a href="#val-isnef">IsNef</a> : budget * tor_div -&gt; bool
  val <a href="#val-isample">IsAmple</a> : budget * tor_div -&gt; bool
  val <a href="#val-polyhedron">Polyhedron</a> : budget * tor_div -&gt; Polytope.t
  val <a href="#val-riemannrochbasis">RiemannRochBasis</a> : budget * tor_div -&gt; IntInf.int vector list
  val <a href="#val-divisorclassgroup">DivisorClassGroup</a> : tor_var -&gt; AbelianGroup.t
  val <a href="#val-picardgroup">PicardGroup</a> : tor_var -&gt; AbelianGroup.t
  val <a href="#val-nefcone">NefCone</a> : budget * tor_var -&gt; Cone.t
  val <a href="#val-moricone">MoriCone</a> : budget * tor_var -&gt; Cone.t
  val <a href="#val-resolution">Resolution</a> : budget * tor_var -&gt; tor_var * tor_map
  val <a href="#val-toricmap">ToricMap</a> : tor_var * tor_var * IntMat.t -&gt; tor_map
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

### <a name="type-tor_var"></a>`tor_var`

```sml
type tor_var
```

Toric variety handle ([`TORIC_VAR.toric_var`](../../../math/scheme/sig/TORIC_VAR.md#type-toric_var), refined via `where type`).

### <a name="type-tor_div"></a>`tor_div`

```sml
type tor_div
```

Toric divisor handle ([`TORIC_VAR.toric_divisor`](../../../math/scheme/sig/TORIC_VAR.md#type-toric_divisor), refined via `where type`).

### <a name="type-tor_map"></a>`tor_map`

```sml
type tor_map
```

Toric morphism handle ([`TORIC_VAR.toric_map`](../../../math/scheme/sig/TORIC_VAR.md#type-toric_map), refined via `where type`).

### <a name="type-cox_ring"></a>`cox_ring`

```sml
type cox_ring = {
  ringSpec : MPoly.ring_spec,
  gradingMatrix : IntMat.t,
  irrelevantIdealGens : int list list,
  divisorClassGroup : AbelianGroup.t
}
```

Cox ring presentation matching [`TORIC_VAR.cox_ring_data`](../../../math/scheme/sig/TORIC_VAR.md#type-cox_ring_data).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cox_ring.ringspec"></a>`ringSpec` | `MPoly.ring_spec` |  |
| <a name="fld-cox_ring.gradingmatrix"></a>`gradingMatrix` | `IntMat.t` |  |
| <a name="fld-cox_ring.irrelevantidealgens"></a>`irrelevantIdealGens` | `int list list` |  |
| <a name="fld-cox_ring.divisorclassgroup"></a>`divisorClassGroup` | `AbelianGroup.t` |  |

## Construction and inspection

### <a name="val-toricvariety"></a>`ToricVariety`

```sml
val ToricVariety : Cone.fan * string vector -> tor_var
```

`ToricVariety (f, vars)` constructs the toric variety of fan `f` with Cox names `vars`.

**Equivalents** Magma V2.30 H129 [`ToricVariety`](#val-toricvariety).

### <a name="val-toricvarietyfrompolytope"></a>`ToricVarietyFromPolytope`

```sml
val ToricVarietyFromPolytope : Polytope.t * string vector -> tor_var
```

`ToricVarietyFromPolytope (p, vars)` constructs the projective toric variety of normal fan of `p`.

**Equivalents** Magma V2.30 H129 `ToricVariety(P)`.

### <a name="val-toricvarietyfromfanopolytope"></a>`ToricVarietyFromFanoPolytope`

```sml
val ToricVarietyFromFanoPolytope : Polytope.t * string vector -> tor_var
```

`ToricVarietyFromFanoPolytope (p, vars)` constructs the Fano toric variety of spanning fan of `p`.

**Equivalents** Magma V2.30 H129 `ToricVariety(Dual(P))`.

### <a name="val-toricvarietyfromdatabase"></a>`ToricVarietyFromDatabase`

```sml
val ToricVarietyFromDatabase : MathData.config * int * int -> tor_var option
```

`ToricVarietyFromDatabase (cfg, dim, id)` loads a reflexive/Fano toric variety via [`MathTables.polytopeHook`](../../../math/data/sig/MATH_TABLES.md#val-polytopehook).

### <a name="val-projectivespace"></a>`ProjectiveSpace`

```sml
val ProjectiveSpace : int -> tor_var
```

`ProjectiveSpace n` constructs `P^n` as a toric variety.

**Equivalents** Magma V2.30 H129 [`ProjectiveSpace`](#val-projectivespace).

### <a name="val-weightedprojectivespace"></a>`WeightedProjectiveSpace`

```sml
val WeightedProjectiveSpace : int vector -> tor_var
```

`WeightedProjectiveSpace weights` constructs `P(w_0, ..., w_n)` as a toric variety.

**Equivalents** Magma V2.30 H129 [`WeightedProjectiveSpace`](#val-weightedprojectivespace).

### <a name="val-hirzebruchsurface"></a>`HirzebruchSurface`

```sml
val HirzebruchSurface : int -> tor_var
```

`HirzebruchSurface r` constructs Hirzebruch surface `F_r`.

**Equivalents** Magma V2.30 H129 [`HirzebruchSurface`](#val-hirzebruchsurface).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : tor_var -> int
```

`Dimension x` returns the algebraic dimension of `x`.

**Equivalents** Magma V2.30 H129 [`Dimension`](#val-dimension).

### <a name="val-fan"></a>`Fan`

```sml
val Fan : tor_var -> Cone.fan
```

`Fan x` returns the defining [`Cone.fan`](../../../math/polytope/sig/CONE.md#val-fan) of `x`.

**Equivalents** Magma V2.30 H129 [`Fan`](#val-fan).

### <a name="val-rays"></a>`Rays`

```sml
val Rays : tor_var -> IntInf.int vector list
```

`Rays x` returns the ordered primitive ray generators of `x`.

**Equivalents** Magma V2.30 H129 [`Rays`](#val-rays).

### <a name="val-coxring"></a>`CoxRing`

```sml
val CoxRing : tor_var -> cox_ring
```

`CoxRing x` returns the Cox homogeneous coordinate ring presentation of `x`.

**Equivalents** Magma V2.30 H129 [`CoxRing`](#val-coxring).

### <a name="val-isnonsingular"></a>`IsNonsingular`

```sml
val IsNonsingular : tor_var -> bool
```

`IsNonsingular x` tests smoothness of toric variety `x`.

**Equivalents** Magma V2.30 H129 [`IsNonsingular`](#val-isnonsingular).

### <a name="val-issimplicial"></a>`IsSimplicial`

```sml
val IsSimplicial : tor_var -> bool
```

`IsSimplicial x` tests whether `x` is simplicial (Q-factorial).

**Equivalents** Magma V2.30 H129 [`IsSimplicial`](#val-issimplicial).

### <a name="val-iscomplete"></a>`IsComplete`

```sml
val IsComplete : tor_var -> bool
```

`IsComplete x` tests completeness of toric variety `x`.

**Equivalents** Magma V2.30 H129 [`IsComplete`](#val-iscomplete).

### <a name="val-isprojective"></a>`IsProjective`

```sml
val IsProjective : budget * tor_var -> bool
```

`IsProjective (bdg, x)` tests projectivity of toric variety `x`.

**Equivalents** Magma V2.30 H129 [`IsProjective`](#val-isprojective).

### <a name="val-isfano"></a>`IsFano`

```sml
val IsFano : budget * tor_var -> bool
```

`IsFano (bdg, x)` tests whether `-K_x` is ample on `x`.

**Equivalents** Magma V2.30 H129 [`IsFano`](#val-isfano).

## Divisors, class and Picard groups, cones, resolutions, and maps

### <a name="val-divisor"></a>`Divisor`

```sml
val Divisor : tor_var * IntInf.int vector -> tor_div
```

`Divisor (x, cs)` constructs torus-invariant Weil divisor `sum cs[i] * D_i`.

**Equivalents** Magma V2.30 H129 [`Divisor`](#val-divisor).

### <a name="val-canonicaldivisor"></a>`CanonicalDivisor`

```sml
val CanonicalDivisor : tor_var -> tor_div
```

`CanonicalDivisor x` returns `K_x = -sum D_rho`.

**Equivalents** Magma V2.30 H129 [`CanonicalDivisor`](#val-canonicaldivisor).

### <a name="val-iscartier"></a>`IsCartier`

```sml
val IsCartier : tor_div -> bool
```

`IsCartier d` tests whether divisor `d` is Cartier.

**Equivalents** Magma V2.30 H129 [`IsCartier`](#val-iscartier).

### <a name="val-isqcartier"></a>`IsQCartier`

```sml
val IsQCartier : tor_div -> bool
```

`IsQCartier d` tests whether divisor `d` is Q-Cartier.

**Equivalents** Magma V2.30 H129 [`IsQCartier`](#val-isqcartier).

### <a name="val-isnef"></a>`IsNef`

```sml
val IsNef : budget * tor_div -> bool
```

`IsNef (bdg, d)` tests whether Q-Cartier divisor `d` is nef.

**Equivalents** Magma V2.30 H129 [`IsNef`](#val-isnef).

### <a name="val-isample"></a>`IsAmple`

```sml
val IsAmple : budget * tor_div -> bool
```

`IsAmple (bdg, d)` tests whether Q-Cartier divisor `d` is ample.

**Equivalents** Magma V2.30 H129 [`IsAmple`](#val-isample).

### <a name="val-polyhedron"></a>`Polyhedron`

```sml
val Polyhedron : budget * tor_div -> Polytope.t
```

`Polyhedron (bdg, d)` returns the section polytope `P_d` of `d`.

**Equivalents** Magma V2.30 H129 [`Polyhedron`](#val-polyhedron).

### <a name="val-riemannrochbasis"></a>`RiemannRochBasis`

```sml
val RiemannRochBasis : budget * tor_div -> IntInf.int vector list
```

`RiemannRochBasis (bdg, d)` returns lattice points `P_d cap M` of `d`.

**Equivalents** Magma V2.30 H129 [`RiemannRochBasis`](#val-riemannrochbasis).

### <a name="val-divisorclassgroup"></a>`DivisorClassGroup`

```sml
val DivisorClassGroup : tor_var -> AbelianGroup.t
```

`DivisorClassGroup x` computes `Cl(x)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H129 [`DivisorClassGroup`](#val-divisorclassgroup).

### <a name="val-picardgroup"></a>`PicardGroup`

```sml
val PicardGroup : tor_var -> AbelianGroup.t
```

`PicardGroup x` computes `Pic(x)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 H129 [`PicardGroup`](#val-picardgroup).

### <a name="val-nefcone"></a>`NefCone`

```sml
val NefCone : budget * tor_var -> Cone.t
```

`NefCone (bdg, x)` computes `Nef(x)`.

**Equivalents** Magma V2.30 H129 [`NefCone`](#val-nefcone).

### <a name="val-moricone"></a>`MoriCone`

```sml
val MoriCone : budget * tor_var -> Cone.t
```

`MoriCone (bdg, x)` computes the Mori cone `NE(x)`.

**Equivalents** Magma V2.30 H129 [`MoriCone`](#val-moricone).

### <a name="val-resolution"></a>`Resolution`

```sml
val Resolution : budget * tor_var -> tor_var * tor_map
```

`Resolution (bdg, x)` computes a smooth toric resolution `(x', pi)` via star subdivisions.

**Equivalents** Magma V2.30 H129 [`Resolution`](#val-resolution).

### <a name="val-toricmap"></a>`ToricMap`

```sml
val ToricMap : tor_var * tor_var * IntMat.t -> tor_map
```

`ToricMap (src, dst, mat)` builds a validated toric morphism from lattice map `mat`.

**Equivalents** Magma V2.30 H129 [`ToricMap`](#val-toricmap).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_toric\_sig.sml; do not edit.</sub>
