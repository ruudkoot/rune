# signature MAGMA_ALG_SRF

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_SRF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_alg\_srf\_sig.sml](../../../../../lib/compat/magma/geom/magma_alg_srf_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_SRF
structure MagmaAlgSrf :> MAGMA_ALG_SRF where type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system and type 'a srf = 'a AlgSurface.surface and type 'a formal_desing = 'a AlgSurface.formal_desing
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgSrf`](../str/MagmaAlgSrf.md) | Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), dispatching directly to `AlgSurface`. | [lib/compat/magma/geom/magma\_alg\_srf.sml](../../../../../lib/compat/magma/geom/magma_alg_srf.sml) |

Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), wrapping
[`ALG_SURFACE`](../../../math/scheme/sig/ALG_SURFACE.md) desingularization, Kodaira-Enriques, Del Pezzo 1-9, and K3.

**Equivalents** Magma V2.30 Handbook Chapter H126 (`Srfc`).

## Contents

[Types](#types) &middot;
[Construction, formal desingularization, and classification](#construction-formal-desingularization-and-classification) &middot;
[Del Pezzo (degrees 1-9), rational parametrization, and K3 models](#del-pezzo-degrees-1-9-rational-parametrization-and-k3-models)

## Interface

<pre>
signature MAGMA_ALG_SRF =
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
  type 'a <a href="#type-sch">sch</a>
  type 'a <a href="#type-map_sch">map_sch</a>
  type 'a <a href="#type-lin_sys">lin_sys</a>
  type 'a <a href="#type-srf">srf</a>
  type 'a <a href="#type-formal_desing">formal_desing</a>
  datatype <a href="#type-kodaira_class">kodaira_class</a> =
      <a href="#con-rational">Rational</a>
    | <a href="#con-ruled">Ruled</a> of {<a href="#fld-ruled.basegenus">baseGenus</a> : int}
    | <a href="#con-k3">K3</a>
    | <a href="#con-enriques">Enriques</a>
    | <a href="#con-abelian">Abelian</a>
    | <a href="#con-bielliptic">Bielliptic</a>
    | <a href="#con-properlyelliptic">ProperlyElliptic</a>
    | <a href="#con-generaltype">GeneralType</a>
  type <a href="#type-srf_invariants">srf_invariants</a> = {
    <a href="#fld-srf_invariants.geometricgenus">geometricGenus</a> : int,
    <a href="#fld-srf_invariants.irregularity">irregularity</a> : int,
    <a href="#fld-srf_invariants.eulerchar">eulerChar</a> : int,
    <a href="#fld-srf_invariants.canonicalselfint">canonicalSelfInt</a> : int,
    <a href="#fld-srf_invariants.kodairadimension">kodairaDimension</a> : int,
    <a href="#fld-srf_invariants.isminimal">isMinimal</a> : bool,
    <a href="#fld-srf_invariants.classification">classification</a> : kodaira_class
  }
  val <a href="#val-surface">Surface</a> : budget * 'a sch -&gt; ('a srf, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-hypersurfacep3">HypersurfaceP3</a> : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -&gt; 'a srf
  val <a href="#val-resolvesingformal">ResolveSingFormal</a> :
      budget * 'a srf -&gt; ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-geometricgenus">GeometricGenus</a> : budget * 'a srf -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-irregularity">Irregularity</a> : budget * 'a srf -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalselfintersection">CanonicalSelfIntersection</a> : budget * 'a srf -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-plurigenus">Plurigenus</a> : budget * 'a srf * int -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-kodairaenriquestype">KodairaEnriquesType</a> :
      budget * 'a srf -&gt; (srf_invariants, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-homadjoints">HomAdjoints</a> :
      budget * 'a srf * int * int -&gt; ('a lin_sys, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalmap">CanonicalMap</a> : budget * 'a srf -&gt; ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-minimalmodel">MinimalModel</a> :
      budget * 'a srf -&gt; ('a srf * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-delpezzosurface">DelPezzoSurface</a> :
      budget * 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
      -&gt; ('a srf, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isdelpezzo">IsDelPezzo</a> :
      budget * 'a srf -&gt; (bool * int option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-delpezzolines">DelPezzoLines</a> :
      budget * 'a AlgClosure.closure * 'a srf
      -&gt; ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-parametrizedelpezzo">ParametrizeDelPezzo</a> :
      budget * 'a srf -&gt; ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isrational">IsRational</a> : budget * 'a srf -&gt; (bool, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-k3surface">K3Surface</a> :
      budget * 'a RingCtx.field_ctx * 'a MPoly.mpoly list
      -&gt; ('a srf, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isk3surface">IsK3Surface</a> : budget * 'a srf -&gt; (bool, 'a GroebnerCtx.poly list) MathError.decision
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

### <a name="type-sch"></a>`sch`

```sml
type 'a sch
```

Algebraic scheme handle ([`SCHEME.scheme`](../../../math/scheme/sig/SCHEME.md#type-scheme), refined via `where type`).

### <a name="type-map_sch"></a>`map_sch`

```sml
type 'a map_sch
```

Scheme map handle ([`SCHEME_MAP.scheme_map`](../../../math/scheme/sig/SCHEME_MAP.md#type-scheme_map), refined via `where type`).

### <a name="type-lin_sys"></a>`lin_sys`

```sml
type 'a lin_sys
```

Linear system handle ([`LINEAR_SYSTEM.linear_system`](../../../math/scheme/sig/LINEAR_SYSTEM.md#type-linear_system), refined via `where type`).

### <a name="type-srf"></a>`srf`

```sml
type 'a srf
```

Algebraic surface handle ([`ALG_SURFACE.surface`](../../../math/scheme/sig/ALG_SURFACE.md#type-surface), refined via `where type`).

### <a name="type-formal_desing"></a>`formal_desing`

```sml
type 'a formal_desing
```

Formal desingularization handle ([`ALG_SURFACE.formal_desing`](../../../math/scheme/sig/ALG_SURFACE.md#type-formal_desing), refined via `where type`).

### <a name="type-kodaira_class"></a>`kodaira_class`

```sml
datatype kodaira_class =
    Rational
  | Ruled of {baseGenus : int}
  | K3
  | Enriques
  | Abelian
  | Bielliptic
  | ProperlyElliptic
  | GeneralType
```

Kodaira-Enriques surface class matching [`ALG_SURFACE.kodaira_class`](../../../math/scheme/sig/ALG_SURFACE.md#type-kodaira_class).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rational"></a>`Rational` |  | Kodaira dimension `~1`, `p_g = q = 0`. |
| <a name="con-ruled"></a>`Ruled` | `{baseGenus : int}` | Kodaira dimension `~1`, `q = baseGenus >= 1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ruled.basegenus"></a>`baseGenus` | `int` |  |
| <a name="con-k3"></a>`K3` |  | Kodaira dimension `0`, `p_g = 1, q = 0`. |
| <a name="con-enriques"></a>`Enriques` |  | Kodaira dimension `0`, `p_g = 0, q = 0, P_2 = 1`. |
| <a name="con-abelian"></a>`Abelian` |  | Kodaira dimension `0`, `p_g = 1, q = 2`. |
| <a name="con-bielliptic"></a>`Bielliptic` |  | Kodaira dimension `0`, `p_g = 0, q = 1`. |
| <a name="con-properlyelliptic"></a>`ProperlyElliptic` |  | Kodaira dimension `1`. |
| <a name="con-generaltype"></a>`GeneralType` |  | Kodaira dimension `2`. |

### <a name="type-srf_invariants"></a>`srf_invariants`

```sml
type srf_invariants = {
  geometricGenus : int,
  irregularity : int,
  eulerChar : int,
  canonicalSelfInt : int,
  kodairaDimension : int,
  isMinimal : bool,
  classification : kodaira_class
}
```

Surface invariant summary `(p_g, q, chi, K^2, kappa, class)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srf_invariants.geometricgenus"></a>`geometricGenus` | `int` |  |
| <a name="fld-srf_invariants.irregularity"></a>`irregularity` | `int` |  |
| <a name="fld-srf_invariants.eulerchar"></a>`eulerChar` | `int` |  |
| <a name="fld-srf_invariants.canonicalselfint"></a>`canonicalSelfInt` | `int` |  |
| <a name="fld-srf_invariants.kodairadimension"></a>`kodairaDimension` | `int` |  |
| <a name="fld-srf_invariants.isminimal"></a>`isMinimal` | `bool` |  |
| <a name="fld-srf_invariants.classification"></a>`classification` | `kodaira_class` |  |

## Construction, formal desingularization, and classification

### <a name="val-surface"></a>`Surface`

```sml
val Surface : budget * 'a sch -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision
```

`Surface (bdg, x)` validates 2-dimensional projective scheme `x` as an algebraic surface.

**Equivalents** Magma V2.30 H126 [`Surface`](#val-surface).

### <a name="val-hypersurfacep3"></a>`HypersurfaceP3`

```sml
val HypersurfaceP3 : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a srf
```

`HypersurfaceP3 (fctx, vars, f)` builds surface `{f = 0}` in `P^3`.

**Equivalents** Magma V2.30 H126 `Surface(P3, f)`.

### <a name="val-resolvesingformal"></a>`ResolveSingFormal`

```sml
val ResolveSingFormal :
    budget * 'a srf -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision
```

`ResolveSingFormal (bdg, s)` computes a Beck-Schicho formal desingularization of `s`.

**Equivalents** Magma V2.30 H126 [`ResolveSingFormal`](#val-resolvesingformal).

### <a name="val-geometricgenus"></a>`GeometricGenus`

```sml
val GeometricGenus : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`GeometricGenus (bdg, s)` computes `p_g(s)`.

**Equivalents** Magma V2.30 H126 `GeometricGenusOfDesingularization`.

### <a name="val-irregularity"></a>`Irregularity`

```sml
val Irregularity : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`Irregularity (bdg, s)` computes `q(s)`.

**Equivalents** Magma V2.30 H126 [`Irregularity`](#val-irregularity).

### <a name="val-canonicalselfintersection"></a>`CanonicalSelfIntersection`

```sml
val CanonicalSelfIntersection : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`CanonicalSelfIntersection (bdg, s)` computes `K_s^2`.

**Equivalents** Magma V2.30 H126 `ChernNumber(S, 1)`.

### <a name="val-plurigenus"></a>`Plurigenus`

```sml
val Plurigenus : budget * 'a srf * int -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`Plurigenus (bdg, s, m)` computes `P_m(s)`.

**Equivalents** Magma V2.30 H126 `PlurigenusOfDesingularization`.

### <a name="val-kodairaenriquestype"></a>`KodairaEnriquesType`

```sml
val KodairaEnriquesType :
    budget * 'a srf -> (srf_invariants, 'a GroebnerCtx.poly list) MathError.decision
```

`KodairaEnriquesType (bdg, s)` returns the full invariant and Kodaira-Enriques summary of `s`.

**Equivalents** Magma V2.30 H126 [`KodairaEnriquesType`](#val-kodairaenriquestype).

### <a name="val-homadjoints"></a>`HomAdjoints`

```sml
val HomAdjoints :
    budget * 'a srf * int * int -> ('a lin_sys, 'a GroebnerCtx.poly list) MathError.decision
```

`HomAdjoints (bdg, s, m, n)` computes the adjoint linear system `|m * K_s + n * H|`.

**Equivalents** Magma V2.30 H126 [`HomAdjoints`](#val-homadjoints).

### <a name="val-canonicalmap"></a>`CanonicalMap`

```sml
val CanonicalMap : budget * 'a srf -> ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision
```

`CanonicalMap (bdg, s)` computes the canonical rational map of `s`.

**Equivalents** Magma V2.30 H126 [`CanonicalMap`](#val-canonicalmap).

### <a name="val-minimalmodel"></a>`MinimalModel`

```sml
val MinimalModel :
    budget * 'a srf -> ('a srf * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision
```

`MinimalModel (bdg, s)` contracts `(-1)`\-curves on `s` returning `(minimal, map)`.

**Equivalents** Magma V2.30 H126 `MinimalModelRationalSurface`, `MinimalModelGeneralType`.

## Del Pezzo (degrees 1-9), rational parametrization, and K3 models

### <a name="val-delpezzosurface"></a>`DelPezzoSurface`

```sml
val DelPezzoSurface :
    budget * 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
    -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision
```

`DelPezzoSurface (bdg, fctx, deg, eqs)` builds a Del Pezzo surface of degree `deg` in `1..9`.

**Equivalents** Magma V2.30 H126 [`DelPezzoSurface`](#val-delpezzosurface).

### <a name="val-isdelpezzo"></a>`IsDelPezzo`

```sml
val IsDelPezzo :
    budget * 'a srf -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision
```

`IsDelPezzo (bdg, s)` returns `(flag, degOpt)` classifying whether `s` is Del Pezzo.

**Equivalents** Magma V2.30 H126 [`IsDelPezzo`](#val-isdelpezzo).

### <a name="val-delpezzolines"></a>`DelPezzoLines`

```sml
val DelPezzoLines :
    budget * 'a AlgClosure.closure * 'a srf
    -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision
```

`DelPezzoLines (bdg, ac, s)` computes all geometric `(-1)`\-lines on Del Pezzo `s` over `ac`.

**Equivalents** Magma V2.30 H126 `Lines`.

### <a name="val-parametrizedelpezzo"></a>`ParametrizeDelPezzo`

```sml
val ParametrizeDelPezzo :
    budget * 'a srf -> ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
```

`ParametrizeDelPezzo (bdg, s)` parametrizes rational Del Pezzo surface `s` from `P^2`.

**Equivalents** Magma V2.30 H126 [`ParametrizeDelPezzo`](#val-parametrizedelpezzo).

### <a name="val-isrational"></a>`IsRational`

```sml
val IsRational : budget * 'a srf -> (bool, 'a GroebnerCtx.poly list) MathError.decision
```

`IsRational (bdg, s)` tests Castelnuovo's rationality criterion on `s`.

**Equivalents** Magma V2.30 H126 [`IsRational`](#val-isrational).

### <a name="val-k3surface"></a>`K3Surface`

```sml
val K3Surface :
    budget * 'a RingCtx.field_ctx * 'a MPoly.mpoly list
    -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision
```

`K3Surface (bdg, fctx, eqs)` validates and constructs a K3 surface model.

**Equivalents** Magma V2.30 H126 [`K3Surface`](#val-k3surface).

### <a name="val-isk3surface"></a>`IsK3Surface`

```sml
val IsK3Surface : budget * 'a srf -> (bool, 'a GroebnerCtx.poly list) MathError.decision
```

`IsK3Surface (bdg, s)` tests whether `s` is a K3 surface.

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_alg\_srf\_sig.sml; do not edit.</sub>
