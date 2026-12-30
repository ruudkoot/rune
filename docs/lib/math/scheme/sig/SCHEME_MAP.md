# signature SCHEME_MAP

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **SCHEME_MAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/scheme\_map\_sig.sml](../../../../../lib/math/scheme/scheme_map_sig.sml) |

## Synopsis

```sml
signature SCHEME_MAP
structure SchemeMap :> SCHEME_MAP where type 'a scheme = 'a Scheme.scheme
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SchemeMap`](../str/SchemeMap.md) |  | [lib/math/scheme/scheme\_map.sml](../../../../../lib/math/scheme/scheme_map.sml) |

Polynomial morphisms and rational maps between algebraic schemes:
evaluation, composition, base loci, graphs, images, pullbacks, and inverses.

Supports multi-chart alternative defining equations for rational maps on
projective, weighted projective, and product-projective schemes.

**Equivalents** Magma V2.30 H122 [`map`](../../../basis/sig/LIST.md#val-map), `Extend`, `Evaluate`, `Image`,
`Pullback`, `Inverse`, `IsInvertible`, `Graph`, `BaseScheme`,
`Restriction`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Evaluation, composition, image, pullback, graph, and inverses](#evaluation-composition-image-pullback-graph-and-inverses)

## Interface

<pre>
signature SCHEME_MAP =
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
  type 'a <a href="#type-scheme">scheme</a>
  type 'a <a href="#type-point">point</a> = 'a vector
  datatype <a href="#type-map_kind">map_kind</a> =
      <a href="#con-morphism">Morphism</a>
    | <a href="#con-rationalmap">RationalMap</a>
    | <a href="#con-isomorphism">Isomorphism</a>
    | <a href="#con-automorphism">Automorphism</a>
  type 'a <a href="#type-scheme_map">scheme_map</a>
  val <a href="#val-create">create</a> : 'a scheme * 'a scheme * 'a MPoly.mpoly vector -&gt; 'a scheme_map
  val <a href="#val-createwithinverse">createWithInverse</a> :
      'a scheme * 'a scheme * 'a MPoly.mpoly vector * 'a MPoly.mpoly vector -&gt; 'a scheme_map
  val <a href="#val-createwithcharts">createWithCharts</a> : 'a scheme * 'a scheme * 'a MPoly.mpoly vector list -&gt; 'a scheme_map
  val <a href="#val-identity">identity</a> : 'a scheme -&gt; 'a scheme_map
  val <a href="#val-inclusion">inclusion</a> : 'a scheme * 'a scheme -&gt; 'a scheme_map
  val <a href="#val-projection">projection</a> : 'a scheme * 'a scheme * int vector -&gt; 'a scheme_map
  val <a href="#val-domain">domain</a> : 'a scheme_map -&gt; 'a scheme
  val <a href="#val-codomain">codomain</a> : 'a scheme_map -&gt; 'a scheme
  val <a href="#val-definingequations">definingEquations</a> : 'a scheme_map -&gt; 'a MPoly.mpoly vector
  val <a href="#val-allcharts">allCharts</a> : 'a scheme_map -&gt; 'a MPoly.mpoly vector list
  val <a href="#val-mapkind">mapKind</a> : 'a scheme_map -&gt; map_kind
  val <a href="#val-isregular">isRegular</a> : budget -&gt; 'a scheme_map -&gt; bool
  val <a href="#val-equal">equal</a> : budget -&gt; 'a scheme_map * 'a scheme_map -&gt; bool
  val <a href="#val-evaluate">evaluate</a> : 'a scheme_map * 'a point -&gt; 'a point option
  val <a href="#val-evaluateexn">evaluateExn</a> : 'a scheme_map * 'a point -&gt; 'a point
  val <a href="#val-compose">compose</a> : 'a scheme_map * 'a scheme_map -&gt; 'a scheme_map
  val <a href="#val-baselocus">baseLocus</a> : budget -&gt; 'a scheme_map -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-graph">graph</a> : budget -&gt; 'a scheme_map -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-image">image</a> : budget -&gt; 'a scheme_map -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-imageofsubscheme">imageOfSubscheme</a> :
      budget -&gt; 'a scheme_map * 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-pullback">pullback</a> :
      budget -&gt; 'a scheme_map * 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-pullbackpoly">pullbackPoly</a> : 'a scheme_map * 'a MPoly.mpoly -&gt; 'a MPoly.mpoly
  val <a href="#val-restriction">restriction</a> : 'a scheme_map * 'a scheme * 'a scheme -&gt; 'a scheme_map
  val <a href="#val-extendcharts">extendCharts</a> : budget -&gt; 'a scheme_map -&gt; ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-inverseopt">inverseOpt</a> : budget -&gt; 'a scheme_map -&gt; ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isinvertible">isInvertible</a> :
      budget -&gt; 'a scheme_map
      -&gt; (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-tomathmap">toMathMap</a> : 'a scheme_map -&gt; ('a point, 'a point) MathMap.hom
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

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Algebraic scheme handle matching [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) (refined via `where type`).

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a vector
```

Coordinate vector representing a `K`\-rational point.

### <a name="type-map_kind"></a>`map_kind`

```sml
datatype map_kind =
    Morphism
  | RationalMap
  | Isomorphism
  | Automorphism
```

Classification of a map between schemes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-morphism"></a>`Morphism` |  | Regular morphism defined everywhere on its domain. |
| <a name="con-rationalmap"></a>`RationalMap` |  | Rational map possibly possessing a nonempty base locus. |
| <a name="con-isomorphism"></a>`Isomorphism` |  | Invertible regular isomorphism with attached inverse. |
| <a name="con-automorphism"></a>`Automorphism` |  | Invertible regular self-map of a scheme. |

### <a name="type-scheme_map"></a>`scheme_map`

```sml
type 'a scheme_map
```

Immutable polynomial or rational map `phi : domain -> codomain`.

## Construction and inspection

### <a name="val-create"></a>`create`

```sml
val create : 'a scheme * 'a scheme * 'a MPoly.mpoly vector -> 'a scheme_map
```

`create (src, dst, eqs)` builds a scheme map `src -> dst` defined by coordinate polynomials `eqs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on incompatible defining polynomials.

**Equivalents** Magma V2.30 H122 `map<X -> Y | eqs>`.

### <a name="val-createwithinverse"></a>`createWithInverse`

```sml
val createWithInverse :
    'a scheme * 'a scheme * 'a MPoly.mpoly vector * 'a MPoly.mpoly vector -> 'a scheme_map
```

`createWithInverse (src, dst, fwd, bwd)` builds a scheme map paired with explicit inverse defining equations `bwd`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid equations.

**Equivalents** Magma V2.30 H122 `iso<X -> Y | fwd, bwd>`.

### <a name="val-createwithcharts"></a>`createWithCharts`

```sml
val createWithCharts : 'a scheme * 'a scheme * 'a MPoly.mpoly vector list -> 'a scheme_map
```

`createWithCharts (src, dst, charts)` builds a rational map with multiple equivalent defining equation charts.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `charts` is empty or any chart has invalid shape.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a scheme -> 'a scheme_map
```

`identity x` returns the identity isomorphism `id_x : x -> x`.

### <a name="val-inclusion"></a>`inclusion`

```sml
val inclusion : 'a scheme * 'a scheme -> 'a scheme_map
```

`inclusion (sub, sup)` builds the closed-immersion morphism from subscheme `sub` into `sup`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `sub` and `sup` live in different ambient spaces.

### <a name="val-projection"></a>`projection`

```sml
val projection : 'a scheme * 'a scheme * int vector -> 'a scheme_map
```

`projection (src, dst, coords)` builds the coordinate projection keeping 0-based coordinate indices `coords`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on out-of-range coordinates.

**Equivalents** Magma V2.30 H122 `Projection`.

### <a name="val-domain"></a>`domain`

```sml
val domain : 'a scheme_map -> 'a scheme
```

`domain phi` returns the domain scheme of `phi`.

**Equivalents** Magma V2.30 H122 [`Domain`](../../../basis/sig/GENERAL.md#exn-domain).

### <a name="val-codomain"></a>`codomain`

```sml
val codomain : 'a scheme_map -> 'a scheme
```

`codomain phi` returns the codomain scheme of `phi`.

**Equivalents** Magma V2.30 H122 `Codomain`.

### <a name="val-definingequations"></a>`definingEquations`

```sml
val definingEquations : 'a scheme_map -> 'a MPoly.mpoly vector
```

`definingEquations phi` returns the primary defining coordinate polynomials of `phi`.

**Equivalents** Magma V2.30 H122 `DefiningEquations`.

### <a name="val-allcharts"></a>`allCharts`

```sml
val allCharts : 'a scheme_map -> 'a MPoly.mpoly vector list
```

`allCharts phi` returns all equivalent defining equation charts attached to `phi`.

**Equivalents** Magma V2.30 H122 `AllDefiningPolynomials`.

### <a name="val-mapkind"></a>`mapKind`

```sml
val mapKind : 'a scheme_map -> map_kind
```

`mapKind phi` returns the structural [`map_kind`](#type-map_kind) recorded on `phi`.

### <a name="val-isregular"></a>`isRegular`

```sml
val isRegular : budget -> 'a scheme_map -> bool
```

`isRegular bdg phi` tests whether `phi` has empty base locus on `domain phi`.

**Equivalents** Magma V2.30 H122 `IsRegular`.

### <a name="val-equal"></a>`equal`

```sml
val equal : budget -> 'a scheme_map * 'a scheme_map -> bool
```

`equal bdg (phi, psi)` tests equality of rational maps `phi` and `psi` on `domain phi`.

**Equivalents** Magma V2.30 H122 `eq`.

## Evaluation, composition, image, pullback, graph, and inverses

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : 'a scheme_map * 'a point -> 'a point option
```

`evaluate (phi, pt)` evaluates `phi` at rational point `pt`, returning `NONE` if `pt` lies in the base locus.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `pt` has wrong length.

**Equivalents** Magma V2.30 H122 `phi(pt)`.

### <a name="val-evaluateexn"></a>`evaluateExn`

```sml
val evaluateExn : 'a scheme_map * 'a point -> 'a point
```

`evaluateExn (phi, pt)` evaluates `phi` at `pt`, raising if `pt` is in the base locus.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` lies in the base locus or `DimensionMismatch`.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'a scheme_map * 'a scheme_map -> 'a scheme_map
```

`compose (phi, psi)` forms the diagrammatic composition `x |-> psi(phi(x))` matching Magma `phi * psi`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `codomain phi` and `domain psi` have incompatible ambients.

**Equivalents** Magma V2.30 H122 `*` on scheme maps.

### <a name="val-baselocus"></a>`baseLocus`

```sml
val baseLocus : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`baseLocus bdg phi` computes the base subscheme of `phi` inside `domain phi`.

**Equivalents** Magma V2.30 H122 `BaseScheme`.

### <a name="val-graph"></a>`graph`

```sml
val graph : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`graph bdg phi` computes the Zariski closure of the graph `Gamma_phi` inside `domain phi x codomain phi`.

**Equivalents** Magma V2.30 H122 `Graph`.

### <a name="val-image"></a>`image`

```sml
val image : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`image bdg phi` computes the Zariski closure of `phi(domain phi)` inside `codomain phi`.

**Equivalents** Magma V2.30 H122 `Image`.

### <a name="val-imageofsubscheme"></a>`imageOfSubscheme`

```sml
val imageOfSubscheme :
    budget -> 'a scheme_map * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`imageOfSubscheme bdg (phi, sub)` computes the Zariski closure of `phi(sub)` inside `codomain phi`.

**Equivalents** Magma V2.30 H122 `phi(sub)`.

### <a name="val-pullback"></a>`pullback`

```sml
val pullback :
    budget -> 'a scheme_map * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`pullback bdg (phi, sub)` computes the scheme-theoretic inverse image `phi^{-1}(sub)` inside `domain phi`.

**Equivalents** Magma V2.30 H122 `Pullback`, `@@`.

### <a name="val-pullbackpoly"></a>`pullbackPoly`

```sml
val pullbackPoly : 'a scheme_map * 'a MPoly.mpoly -> 'a MPoly.mpoly
```

`pullbackPoly (phi, f)` substitutes the defining equations of `phi` into codomain polynomial `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `f` does not belong to `codomain phi`.

**Equivalents** Magma V2.30 H122 `Pullback`.

### <a name="val-restriction"></a>`restriction`

```sml
val restriction : 'a scheme_map * 'a scheme * 'a scheme -> 'a scheme_map
```

`restriction (phi, newSrc, newDst)` restricts `phi` to domain `newSrc` and codomain `newDst`.

**Equivalents** Magma V2.30 H122 `Restriction`.

### <a name="val-extendcharts"></a>`extendCharts`

```sml
val extendCharts : budget -> 'a scheme_map -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`extendCharts bdg phi` computes additional equivalent defining equation charts reducing the apparent base locus.

**Equivalents** Magma V2.30 H122 `Extend`.

### <a name="val-inverseopt"></a>`inverseOpt`

```sml
val inverseOpt : budget -> 'a scheme_map -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
```

`inverseOpt bdg phi` computes the rational inverse `phi^{-1}` if `phi` is birational/invertible, else `NONE`.

**Equivalents** Magma V2.30 H122 `Inverse`.

### <a name="val-isinvertible"></a>`isInvertible`

```sml
val isInvertible :
    budget -> 'a scheme_map
    -> (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
```

`isInvertible bdg phi` tests invertibility of `phi` and returns `(true, SOME inv)` or `(false, NONE)`.

**Equivalents** Magma V2.30 H122 `IsInvertible`.

### <a name="val-tomathmap"></a>`toMathMap`

```sml
val toMathMap : 'a scheme_map -> ('a point, 'a point) MathMap.hom
```

`toMathMap phi` exposes `phi` as a first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) of category [`MathMap.SchemeMap`](../../algebra/sig/MATH_MAP.md#con-schememap).

---

<sub>Generated by runedoc from lib/math/scheme/scheme\_map\_sig.sml; do not edit.</sub>
