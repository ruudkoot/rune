# signature MAGMA_SCHEME

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_SCHEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_scheme\_sig.sml](../../../../../lib/compat/magma/geom/magma_scheme_sig.sml) |

## Synopsis

```sml
signature MAGMA_SCHEME
structure MagmaScheme :> MAGMA_SCHEME where type 'a amb = 'a Scheme.ambient and type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaScheme`](../str/MagmaScheme.md) | Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`), dispatching directly to [`Scheme`](#val-scheme), `SchemeMap`, and [`LinearSystem`](#val-linearsystem). | [lib/compat/magma/geom/magma\_scheme.sml](../../../../../lib/compat/magma/geom/magma_scheme.sml) |

Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`),
wrapping [`SCHEME`](../../../math/scheme/sig/SCHEME.md), [`SCHEME_MAP`](../../../math/scheme/sig/SCHEME_MAP.md), and [`LINEAR_SYSTEM`](../../../math/scheme/sig/LINEAR_SYSTEM.md).

**Equivalents** Magma V2.30 Handbook Chapter H122 (`Schemes`).

## Contents

[Types](#types) &middot;
[Ambient spaces and schemes](#ambient-spaces-and-schemes) &middot;
[Scheme maps and linear systems](#scheme-maps-and-linear-systems)

## Interface

<pre>
signature MAGMA_SCHEME =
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
  type 'a <a href="#type-amb">amb</a>
  type 'a <a href="#type-sch">sch</a>
  type 'a <a href="#type-map_sch">map_sch</a>
  type 'a <a href="#type-lin_sys">lin_sys</a>
  type 'a <a href="#type-blowup_data">blowup_data</a> = {
    <a href="#fld-blowup_data.blownup">blownUp</a> : 'a sch,
    <a href="#fld-blowup_data.exceptionaldivisor">exceptionalDivisor</a> : 'a sch,
    <a href="#fld-blowup_data.center">center</a> : 'a sch,
    <a href="#fld-blowup_data.ambient">ambient</a> : 'a amb
  }
  val <a href="#val-affinespace">AffineSpace</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a amb
  val <a href="#val-projectivespace">ProjectiveSpace</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a amb
  val <a href="#val-weightedprojectivespace">WeightedProjectiveSpace</a> : 'a RingCtx.field_ctx * string vector * int vector -&gt; 'a amb
  val <a href="#val-productprojectivespace">ProductProjectiveSpace</a> : 'a RingCtx.field_ctx * string vector * int vector -&gt; 'a amb
  val <a href="#val-scheme">Scheme</a> : 'a amb * 'a MPoly.mpoly list -&gt; 'a sch
  val <a href="#val-ambientspace">AmbientSpace</a> : 'a sch -&gt; 'a amb
  val <a href="#val-definingequations">DefiningEquations</a> : 'a sch -&gt; 'a MPoly.mpoly list
  val <a href="#val-dimension">Dimension</a> : budget * 'a sch -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-degree">Degree</a> : budget * 'a sch -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-arithmeticgenus">ArithmeticGenus</a> : budget * 'a sch -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isreduced">IsReduced</a> :
      budget * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) * 'a sch -&gt; bool
  val <a href="#val-isirreducible">IsIrreducible</a> :
      budget * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) * 'a sch -&gt; bool
  val <a href="#val-irreduciblecomponents">IrreducibleComponents</a> :
      budget * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) * 'a sch
      -&gt; ('a sch list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-singularsubscheme">SingularSubscheme</a> : budget * 'a sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isnonsingular">IsNonsingular</a> : budget * 'a sch -&gt; bool
  val <a href="#val-meet">Meet</a> : budget * 'a sch * 'a sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-join">Join</a> : budget * 'a sch * 'a sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-difference">Difference</a> : budget * 'a sch * 'a sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-blowup">Blowup</a> :
      budget * 'a sch * 'a sch -&gt; ('a blowup_data, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-rationalpoints">RationalPoints</a> :
      budget * 'a RingCtx.finite_field_ctx * 'a sch
      -&gt; ('a vector list, 'a vector list) MathError.decision
  val <a href="#val-pointsearch">PointSearch</a> :
      budget * IntInf.int * Rational.t sch
      -&gt; (Rational.t vector list, Rational.t vector list) MathError.decision
  val <a href="#val-pointsoveralgebraicclosure">PointsOverAlgebraicClosure</a> :
      budget * 'a AlgClosure.closure * 'a sch
      -&gt; ('a AlgClosure.closure * 'a AlgClosure.elt vector list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-map">Map</a> : 'a sch * 'a sch * 'a MPoly.mpoly vector -&gt; 'a map_sch
  val <a href="#val-evaluate">Evaluate</a> : 'a map_sch * 'a vector -&gt; 'a vector option
  val <a href="#val-compose">Compose</a> : 'a map_sch * 'a map_sch -&gt; 'a map_sch
  val <a href="#val-image">Image</a> : budget * 'a map_sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-pullback">Pullback</a> : budget * 'a map_sch * 'a sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isinvertible">IsInvertible</a> :
      budget * 'a map_sch -&gt; (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-graph">Graph</a> : budget * 'a map_sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-basescheme">BaseScheme</a> : budget * 'a map_sch -&gt; ('a sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-linearsystem">LinearSystem</a> : 'a amb * int -&gt; 'a lin_sys
  val <a href="#val-sections">Sections</a> : 'a lin_sys -&gt; 'a MPoly.mpoly vector
  val <a href="#val-linearsystemthroughpoints">LinearSystemThroughPoints</a> : 'a lin_sys * ('a vector * int) list -&gt; 'a lin_sys
  val <a href="#val-linearsystemmap">LinearSystemMap</a> : 'a lin_sys * 'a sch -&gt; 'a map_sch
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

### <a name="type-amb"></a>`amb`

```sml
type 'a amb
```

Ambient space handle ([`SCHEME.ambient`](../../../math/scheme/sig/SCHEME.md#type-ambient), refined via `where type`).

### <a name="type-sch"></a>`sch`

```sml
type 'a sch
```

Algebraic scheme handle ([`SCHEME.scheme`](../../../math/scheme/sig/SCHEME.md#type-scheme), refined via `where type`).

### <a name="type-map_sch"></a>`map_sch`

```sml
type 'a map_sch
```

Scheme morphism or rational map ([`SCHEME_MAP.scheme_map`](../../../math/scheme/sig/SCHEME_MAP.md#type-scheme_map), refined via `where type`).

### <a name="type-lin_sys"></a>`lin_sys`

```sml
type 'a lin_sys
```

Linear system handle ([`LINEAR_SYSTEM.linear_system`](../../../math/scheme/sig/LINEAR_SYSTEM.md#type-linear_system), refined via `where type`).

### <a name="type-blowup_data"></a>`blowup_data`

```sml
type 'a blowup_data = {
  blownUp : 'a sch,
  exceptionalDivisor : 'a sch,
  center : 'a sch,
  ambient : 'a amb
}
```

Blowup result pairing blown-up scheme and exceptional divisor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowup_data.blownup"></a>`blownUp` | `'a sch` |  |
| <a name="fld-blowup_data.exceptionaldivisor"></a>`exceptionalDivisor` | `'a sch` |  |
| <a name="fld-blowup_data.center"></a>`center` | `'a sch` |  |
| <a name="fld-blowup_data.ambient"></a>`ambient` | `'a amb` |  |

## Ambient spaces and schemes

### <a name="val-affinespace"></a>`AffineSpace`

```sml
val AffineSpace : 'a RingCtx.field_ctx * string vector -> 'a amb
```

`AffineSpace (fctx, vars)` constructs affine space `A^n` over `fctx`.

**Equivalents** Magma V2.30 H122 [`AffineSpace`](#val-affinespace).

### <a name="val-projectivespace"></a>`ProjectiveSpace`

```sml
val ProjectiveSpace : 'a RingCtx.field_ctx * string vector -> 'a amb
```

`ProjectiveSpace (fctx, vars)` constructs ordinary projective space `P^n`.

**Equivalents** Magma V2.30 H122 [`ProjectiveSpace`](#val-projectivespace).

### <a name="val-weightedprojectivespace"></a>`WeightedProjectiveSpace`

```sml
val WeightedProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a amb
```

`WeightedProjectiveSpace (fctx, vars, weights)` constructs `P(w_0, ..., w_n)`.

**Equivalents** Magma V2.30 H122 `ProjectiveSpace(K, weights)`.

### <a name="val-productprojectivespace"></a>`ProductProjectiveSpace`

```sml
val ProductProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a amb
```

`ProductProjectiveSpace (fctx, vars, dims)` constructs `P^{d_1} x ... x P^{d_r}`.

**Equivalents** Magma V2.30 H122 [`ProductProjectiveSpace`](#val-productprojectivespace).

### <a name="val-scheme"></a>`Scheme`

```sml
val Scheme : 'a amb * 'a MPoly.mpoly list -> 'a sch
```

`Scheme (amb, eqs)` builds the closed subscheme of `amb` defined by `eqs`.

**Equivalents** Magma V2.30 H122 [`Scheme`](#val-scheme).

### <a name="val-ambientspace"></a>`AmbientSpace`

```sml
val AmbientSpace : 'a sch -> 'a amb
```

`AmbientSpace x` returns the ambient space of scheme `x`.

**Equivalents** Magma V2.30 H122 [`AmbientSpace`](#val-ambientspace).

### <a name="val-definingequations"></a>`DefiningEquations`

```sml
val DefiningEquations : 'a sch -> 'a MPoly.mpoly list
```

`DefiningEquations x` returns the defining polynomials of `x`.

**Equivalents** Magma V2.30 H122 [`DefiningEquations`](#val-definingequations).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : budget * 'a sch -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`Dimension (bdg, x)` computes the exact dimension of scheme `x`.

**Equivalents** Magma V2.30 H122 [`Dimension`](#val-dimension).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : budget * 'a sch -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`Degree (bdg, x)` computes the degree of scheme `x`.

**Equivalents** Magma V2.30 H122 [`Degree`](#val-degree).

### <a name="val-arithmeticgenus"></a>`ArithmeticGenus`

```sml
val ArithmeticGenus : budget * 'a sch -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`ArithmeticGenus (bdg, x)` computes the arithmetic genus of projective scheme `x`.

**Equivalents** Magma V2.30 H122 [`ArithmeticGenus`](#val-arithmeticgenus).

### <a name="val-isreduced"></a>`IsReduced`

```sml
val IsReduced :
    budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch -> bool
```

`IsReduced (bdg, factorUni, x)` tests whether `x` is reduced.

**Equivalents** Magma V2.30 H122 [`IsReduced`](#val-isreduced).

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible :
    budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch -> bool
```

`IsIrreducible (bdg, factorUni, x)` tests whether `x` is irreducible.

**Equivalents** Magma V2.30 H122 [`IsIrreducible`](#val-isirreducible).

### <a name="val-irreduciblecomponents"></a>`IrreducibleComponents`

```sml
val IrreducibleComponents :
    budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch
    -> ('a sch list, 'a GroebnerCtx.poly list) MathError.decision
```

`IrreducibleComponents (bdg, factorUni, x)` returns the irreducible components of `x`.

**Equivalents** Magma V2.30 H122 [`IrreducibleComponents`](#val-irreduciblecomponents).

### <a name="val-singularsubscheme"></a>`SingularSubscheme`

```sml
val SingularSubscheme : budget * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`SingularSubscheme (bdg, x)` computes the singular subscheme of `x`.

**Equivalents** Magma V2.30 H122 [`SingularSubscheme`](#val-singularsubscheme).

### <a name="val-isnonsingular"></a>`IsNonsingular`

```sml
val IsNonsingular : budget * 'a sch -> bool
```

`IsNonsingular (bdg, x)` tests whether `x` is nonsingular everywhere.

**Equivalents** Magma V2.30 H122 [`IsNonsingular`](#val-isnonsingular).

### <a name="val-meet"></a>`Meet`

```sml
val Meet : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Meet (bdg, x, y)` computes the scheme-theoretic intersection `x cap y`.

**Equivalents** Magma V2.30 H122 `meet`.

### <a name="val-join"></a>`Join`

```sml
val Join : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Join (bdg, x, y)` computes the scheme-theoretic union `x cup y`.

**Equivalents** Magma V2.30 H122 `join`.

### <a name="val-difference"></a>`Difference`

```sml
val Difference : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Difference (bdg, x, y)` computes the Zariski closure of `x \ y`.

**Equivalents** Magma V2.30 H122 [`Difference`](#val-difference).

### <a name="val-blowup"></a>`Blowup`

```sml
val Blowup :
    budget * 'a sch * 'a sch -> ('a blowup_data, 'a GroebnerCtx.poly list) MathError.decision
```

`Blowup (bdg, x, center)` blows up `x` along closed subscheme `center`.

**Equivalents** Magma V2.30 H122 [`Blowup`](#val-blowup).

### <a name="val-rationalpoints"></a>`RationalPoints`

```sml
val RationalPoints :
    budget * 'a RingCtx.finite_field_ctx * 'a sch
    -> ('a vector list, 'a vector list) MathError.decision
```

`RationalPoints (bdg, ffCtx, x)` enumerates `F_q`\-rational points of `x`.

**Equivalents** Magma V2.30 H122 [`RationalPoints`](#val-rationalpoints).

### <a name="val-pointsearch"></a>`PointSearch`

```sml
val PointSearch :
    budget * IntInf.int * Rational.t sch
    -> (Rational.t vector list, Rational.t vector list) MathError.decision
```

`PointSearch (bdg, heightBound, x)` searches for `Q`\-rational points on `x` up to `heightBound`.

**Equivalents** Magma V2.30 H122 [`PointSearch`](#val-pointsearch).

### <a name="val-pointsoveralgebraicclosure"></a>`PointsOverAlgebraicClosure`

```sml
val PointsOverAlgebraicClosure :
    budget * 'a AlgClosure.closure * 'a sch
    -> ('a AlgClosure.closure * 'a AlgClosure.elt vector list, 'a GroebnerCtx.poly list) MathError.decision
```

`PointsOverAlgebraicClosure (bdg, ac, x)` returns geometric points of 0-dimensional `x` over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 H122 `PointsOverSplittingField`.

## Scheme maps and linear systems

### <a name="val-map"></a>`Map`

```sml
val Map : 'a sch * 'a sch * 'a MPoly.mpoly vector -> 'a map_sch
```

`Map (src, dst, eqs)` builds a scheme map `src -> dst` defined by `eqs`.

**Equivalents** Magma V2.30 H122 [`map`](../../../basis/sig/LIST.md#val-map).

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a map_sch * 'a vector -> 'a vector option
```

`Evaluate (phi, pt)` evaluates `phi` at rational point `pt`.

**Equivalents** Magma V2.30 H122 `phi(pt)`.

### <a name="val-compose"></a>`Compose`

```sml
val Compose : 'a map_sch * 'a map_sch -> 'a map_sch
```

`Compose (phi, psi)` computes diagrammatic composition `phi * psi`.

**Equivalents** Magma V2.30 H122 `*`.

### <a name="val-image"></a>`Image`

```sml
val Image : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Image (bdg, phi)` computes the Zariski closure of the image of `phi`.

**Equivalents** Magma V2.30 H122 [`Image`](#val-image).

### <a name="val-pullback"></a>`Pullback`

```sml
val Pullback : budget * 'a map_sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Pullback (bdg, phi, sub)` computes the inverse image `phi^{-1}(sub)`.

**Equivalents** Magma V2.30 H122 [`Pullback`](#val-pullback).

### <a name="val-isinvertible"></a>`IsInvertible`

```sml
val IsInvertible :
    budget * 'a map_sch -> (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
```

`IsInvertible (bdg, phi)` tests invertibility and returns `(flag, invOpt)`.

**Equivalents** Magma V2.30 H122 [`IsInvertible`](#val-isinvertible), `Inverse`.

### <a name="val-graph"></a>`Graph`

```sml
val Graph : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`Graph (bdg, phi)` computes the graph closure of `phi`.

**Equivalents** Magma V2.30 H122 [`Graph`](#val-graph).

### <a name="val-basescheme"></a>`BaseScheme`

```sml
val BaseScheme : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision
```

`BaseScheme (bdg, phi)` computes the base locus of rational map `phi`.

**Equivalents** Magma V2.30 H122 [`BaseScheme`](#val-basescheme).

### <a name="val-linearsystem"></a>`LinearSystem`

```sml
val LinearSystem : 'a amb * int -> 'a lin_sys
```

`LinearSystem (amb, deg)` builds the complete linear system `|O(deg)|` on `amb`.

**Equivalents** Magma V2.30 H122 [`LinearSystem`](#val-linearsystem).

### <a name="val-sections"></a>`Sections`

```sml
val Sections : 'a lin_sys -> 'a MPoly.mpoly vector
```

`Sections ls` returns a basis of defining forms of linear system `ls`.

**Equivalents** Magma V2.30 H122 [`Sections`](#val-sections).

### <a name="val-linearsystemthroughpoints"></a>`LinearSystemThroughPoints`

```sml
val LinearSystemThroughPoints : 'a lin_sys * ('a vector * int) list -> 'a lin_sys
```

`LinearSystemThroughPoints (ls, ptMults)` restricts `ls` to hypersurfaces with point multiplicities `ptMults`.

**Equivalents** Magma V2.30 H122 `LinearSystem(L, pts, mults)`.

### <a name="val-linearsystemmap"></a>`LinearSystemMap`

```sml
val LinearSystemMap : 'a lin_sys * 'a sch -> 'a map_sch
```

`LinearSystemMap (ls, x)` constructs the rational map on `x` defined by `Sections ls`.

**Equivalents** Magma V2.30 H122 [`map`](../../../basis/sig/LIST.md#val-map) from linear system.

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_scheme\_sig.sml; do not edit.</sub>
