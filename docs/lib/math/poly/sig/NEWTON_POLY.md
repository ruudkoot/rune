# signature NEWTON_POLY

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **NEWTON_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/newton\_poly\_sig.sml](../../../../../lib/math/poly/newton_poly_sig.sml) |

## Synopsis

```sml
signature NEWTON_POLY
structure NewtonPoly :> NEWTON_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NewtonPoly`](../str/NewtonPoly.md) |  | [lib/math/poly/newton\_poly.sml](../../../../../lib/math/poly/newton_poly.sml) |

Lower convex hull Newton polygons of valuation and degree points, vertices,
faces, edge slopes, primitive inner normals, face polynomials, `p`\-adic
Newton polygons, and full Newton-Puiseux branch and place expansions for
plane algebraic curves `f(x, y) = 0`.

**Equivalents** Magma `NewtonPolygon`, `Vertices`, `Faces`, `Slopes`,
`FaceFunction`, `PuiseuxExpansion`; PARI/GP `newtonpoly`; Singular
`hnexpansion`, `puiseux`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Geometry inspection and face polynomials](#geometry-inspection-and-face-polynomials) &middot;
[Plane-curve Newton-Puiseux branch and place expansions](#plane-curve-newton-puiseux-branch-and-place-expansions)

## Interface

<pre>
signature NEWTON_POLY =
sig
  type <a href="#type-point">point</a> = Rational.t * Rational.t
  type <a href="#type-face">face</a> = {
    <a href="#fld-face.left">left</a> : point,
    <a href="#fld-face.right">right</a> : point,
    <a href="#fld-face.slope">slope</a> : Rational.t,
    <a href="#fld-face.normal">normal</a> : IntInf.int * IntInf.int,
    <a href="#fld-face.offset">offset</a> : Rational.t,
    <a href="#fld-face.points">points</a> : point list
  }
  type <a href="#type-polygon">polygon</a>
  type 'k <a href="#type-puiseux_branch">puiseux_branch</a> = {
    <a href="#fld-puiseux_branch.series">series</a> : 'k AlgClosure.elt PuiseuxSeries.pser,
    <a href="#fld-puiseux_branch.ramification">ramification</a> : int,
    <a href="#fld-puiseux_branch.multiplicity">multiplicity</a> : int,
    <a href="#fld-puiseux_branch.characteristicexps">characteristicExps</a> : Rational.t list
  }
  val <a href="#val-frompoints">fromPoints</a> : point list -&gt; polygon
  val <a href="#val-fromintpoints">fromIntPoints</a> : (int * int) list -&gt; polygon
  val <a href="#val-fromunivarvaluations">fromUnivarValuations</a> : (int * Rational.t) list -&gt; polygon
  val <a href="#val-fromintpolyatprime">fromIntPolyAtPrime</a> : IntPoly.t * IntInf.int -&gt; polygon
  val <a href="#val-frombivariate">fromBivariate</a> :
      'a RingCtx.ring_ctx -&gt; {<a href="#fld-frombivariate.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-frombivariate.xvar">xVar</a> : int, <a href="#fld-frombivariate.yvar">yVar</a> : int} -&gt; polygon
  val <a href="#val-frompuiseuxpoly">fromPuiseuxPoly</a> :
      'a RingCtx.ring_ctx -&gt; 'a PuiseuxSeries.pser PolyCtx.poly -&gt; polygon
  val <a href="#val-allpoints">allPoints</a> : polygon -&gt; point list
  val <a href="#val-vertices">vertices</a> : polygon -&gt; point list
  val <a href="#val-faces">faces</a> : polygon -&gt; face list
  val <a href="#val-lowerfaces">lowerFaces</a> : polygon -&gt; face list
  val <a href="#val-slopes">slopes</a> : polygon -&gt; Rational.t list
  val <a href="#val-facepoly">facePoly</a> :
      'a RingCtx.ring_ctx
      -&gt; {<a href="#fld-facepoly.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-facepoly.xvar">xVar</a> : int, <a href="#fld-facepoly.yvar">yVar</a> : int, <a href="#fld-facepoly.face">face</a> : face}
      -&gt; 'a PolyCtx.poly
  val <a href="#val-facepolypuiseux">facePolyPuiseux</a> :
      'a RingCtx.ring_ctx
      -&gt; 'a PuiseuxSeries.pser PolyCtx.poly * face
      -&gt; 'a PolyCtx.poly
  val <a href="#val-characteristicexponents">characteristicExponents</a> : 'a RingCtx.ring_ctx -&gt; 'a PuiseuxSeries.pser -&gt; Rational.t list
  val <a href="#val-puiseuxexpansions">puiseuxExpansions</a> :
      'k AlgClosure.closure
      * {<a href="#fld-puiseuxexpansions.poly">poly</a> : 'k MPoly.mpoly, <a href="#fld-puiseuxexpansions.xvar">xVar</a> : int, <a href="#fld-puiseuxexpansions.yvar">yVar</a> : int, <a href="#fld-puiseuxexpansions.precterms">precTerms</a> : int, <a href="#fld-puiseuxexpansions.onlyorigin">onlyOrigin</a> : bool}
      -&gt; 'k AlgClosure.closure * 'k puiseux_branch list
  val <a href="#val-puiseuxplaces">puiseuxPlaces</a> :
      'k AlgClosure.closure
      * {<a href="#fld-puiseuxplaces.poly">poly</a> : 'k MPoly.mpoly, <a href="#fld-puiseuxplaces.xvar">xVar</a> : int, <a href="#fld-puiseuxplaces.yvar">yVar</a> : int, <a href="#fld-puiseuxplaces.precterms">precTerms</a> : int, <a href="#fld-puiseuxplaces.onlyorigin">onlyOrigin</a> : bool}
      -&gt; 'k AlgClosure.closure * 'k puiseux_branch list
end
</pre>

## Types

### <a name="type-point"></a>`point`

```sml
type point = Rational.t * Rational.t
```

Exact 2D rational point `(x, y)` in the Newton diagram.

### <a name="type-face"></a>`face`

```sml
type face = {
  left : point,
  right : point,
  slope : Rational.t,
  normal : IntInf.int * IntInf.int,
  offset : Rational.t,
  points : point list
}
```

Lower-hull edge from `left` to `right` with exact slope, primitive inner normal `(a, b)`, offset `a*x + b*y`, and collinear edge points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-face.left"></a>`left` | `point` |  |
| <a name="fld-face.right"></a>`right` | `point` |  |
| <a name="fld-face.slope"></a>`slope` | `Rational.t` |  |
| <a name="fld-face.normal"></a>`normal` | `IntInf.int * IntInf.int` |  |
| <a name="fld-face.offset"></a>`offset` | `Rational.t` |  |
| <a name="fld-face.points"></a>`points` | `point list` |  |

### <a name="type-polygon"></a>`polygon`

```sml
type polygon
```

Immutable Newton polygon storing all input points, lower-hull vertices, and faces.

### <a name="type-puiseux_branch"></a>`puiseux_branch`

```sml
type 'k puiseux_branch = {
  series : 'k AlgClosure.elt PuiseuxSeries.pser,
  ramification : int,
  multiplicity : int,
  characteristicExps : Rational.t list
}
```

Plane-curve Puiseux branch `y(x) = sum c_k x^(k/e)` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseux_branch.series"></a>`series` | `'k AlgClosure.elt PuiseuxSeries.pser` |  |
| <a name="fld-puiseux_branch.ramification"></a>`ramification` | `int` |  |
| <a name="fld-puiseux_branch.multiplicity"></a>`multiplicity` | `int` |  |
| <a name="fld-puiseux_branch.characteristicexps"></a>`characteristicExps` | `Rational.t list` |  |

## Construction

### <a name="val-frompoints"></a>`fromPoints`

```sml
val fromPoints : point list -> polygon
```

`fromPoints pts` constructs the lower convex hull Newton polygon of `pts`.

### <a name="val-fromintpoints"></a>`fromIntPoints`

```sml
val fromIntPoints : (int * int) list -> polygon
```

`fromIntPoints pts` constructs the Newton polygon of integer lattice points `(i, j)`.

### <a name="val-fromunivarvaluations"></a>`fromUnivarValuations`

```sml
val fromUnivarValuations : (int * Rational.t) list -> polygon
```

`fromUnivarValuations pairs` constructs the Newton polygon of `(degree, valuation)` pairs.

### <a name="val-fromintpolyatprime"></a>`fromIntPolyAtPrime`

```sml
val fromIntPolyAtPrime : IntPoly.t * IntInf.int -> polygon
```

`fromIntPolyAtPrime (poly, p)` constructs the `p`\-adic Newton polygon `{(i, v_p(a_i))}` of `poly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma `NewtonPolygon(f, p)`; PARI/GP `newtonpoly`.

### <a name="val-frombivariate"></a>`fromBivariate`

```sml
val fromBivariate :
    'a RingCtx.ring_ctx -> {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> polygon
```

`fromBivariate ctx {poly, xVar, yVar}` constructs the Newton polygon plotting `(deg_y, deg_x)` of nonzero terms of `poly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `xVar` or `yVar` is out of bounds or equal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombivariate.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-frombivariate.xvar"></a>`xVar` | `int` |  |
| <a name="fld-frombivariate.yvar"></a>`yVar` | `int` |  |

### <a name="val-frompuiseuxpoly"></a>`fromPuiseuxPoly`

```sml
val fromPuiseuxPoly :
    'a RingCtx.ring_ctx -> 'a PuiseuxSeries.pser PolyCtx.poly -> polygon
```

`fromPuiseuxPoly ctx poly` constructs the Newton polygon plotting `(i, valuation(a_i))` of Puiseux-coefficient polynomial `poly`.

## Geometry inspection and face polynomials

### <a name="val-allpoints"></a>`allPoints`

```sml
val allPoints : polygon -> point list
```

`allPoints poly` returns all distinct input points sorted lexicographically.

### <a name="val-vertices"></a>`vertices`

```sml
val vertices : polygon -> point list
```

`vertices poly` returns the strict lower-hull vertices ordered left-to-right.

**Equivalents** Magma `Vertices`.

### <a name="val-faces"></a>`faces`

```sml
val faces : polygon -> face list
```

`faces poly` returns the lower-hull edges ordered left-to-right by strictly increasing slope.

**Equivalents** Magma `Faces`.

### <a name="val-lowerfaces"></a>`lowerFaces`

```sml
val lowerFaces : polygon -> face list
```

`lowerFaces poly` returns all faces of `poly` having strictly negative slope.

### <a name="val-slopes"></a>`slopes`

```sml
val slopes : polygon -> Rational.t list
```

`slopes poly` returns the ascending list of face slopes of `poly`.

**Equivalents** Magma `Slopes`.

### <a name="val-facepoly"></a>`facePoly`

```sml
val facePoly :
    'a RingCtx.ring_ctx
    -> {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : face}
    -> 'a PolyCtx.poly
```

`facePoly ctx {poly, xVar, yVar, face}` extracts the univariate face polynomial `Phi_E(t)` along `face`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid variable indices or non-integral lattice spacing.

**Equivalents** Magma `FaceFunction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facepoly.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-facepoly.xvar"></a>`xVar` | `int` |  |
| <a name="fld-facepoly.yvar"></a>`yVar` | `int` |  |
| <a name="fld-facepoly.face"></a>`face` | `face` |  |

### <a name="val-facepolypuiseux"></a>`facePolyPuiseux`

```sml
val facePolyPuiseux :
    'a RingCtx.ring_ctx
    -> 'a PuiseuxSeries.pser PolyCtx.poly * face
    -> 'a PolyCtx.poly
```

`facePolyPuiseux ctx (poly, face)` extracts the leading-coefficient face polynomial `Phi_E(t)` of a Puiseux-series polynomial along `face`.

## Plane-curve Newton-Puiseux branch and place expansions

### <a name="val-characteristicexponents"></a>`characteristicExponents`

```sml
val characteristicExponents : 'a RingCtx.ring_ctx -> 'a PuiseuxSeries.pser -> Rational.t list
```

`characteristicExponents ctx s` computes the Puiseux characteristic exponents `[b_1/e, ..., b_g/e]` of `s`.

### <a name="val-puiseuxexpansions"></a>`puiseuxExpansions`

```sml
val puiseuxExpansions :
    'k AlgClosure.closure
    * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
    -> 'k AlgClosure.closure * 'k puiseux_branch list
```

`puiseuxExpansions (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` computes all Puiseux series expansions `y(x)` of `poly(x, y) = 0` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` on invalid inputs or positive characteristic.

**Equivalents** Magma `PuiseuxExpansion`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseuxexpansions.poly"></a>`poly` | `'k MPoly.mpoly` |  |
| <a name="fld-puiseuxexpansions.xvar"></a>`xVar` | `int` |  |
| <a name="fld-puiseuxexpansions.yvar"></a>`yVar` | `int` |  |
| <a name="fld-puiseuxexpansions.precterms"></a>`precTerms` | `int` |  |
| <a name="fld-puiseuxexpansions.onlyorigin"></a>`onlyOrigin` | `bool` |  |

### <a name="val-puiseuxplaces"></a>`puiseuxPlaces`

```sml
val puiseuxPlaces :
    'k AlgClosure.closure
    * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
    -> 'k AlgClosure.closure * 'k puiseux_branch list
```

`puiseuxPlaces (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` returns one representative Puiseux branch per geometric place of `poly(x, y) = 0`.

Groups Galois-conjugate Puiseux branches into distinct curve places.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` on invalid inputs or positive characteristic.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseuxplaces.poly"></a>`poly` | `'k MPoly.mpoly` |  |
| <a name="fld-puiseuxplaces.xvar"></a>`xVar` | `int` |  |
| <a name="fld-puiseuxplaces.yvar"></a>`yVar` | `int` |  |
| <a name="fld-puiseuxplaces.precterms"></a>`precTerms` | `int` |  |
| <a name="fld-puiseuxplaces.onlyorigin"></a>`onlyOrigin` | `bool` |  |

---

<sub>Generated by runedoc from lib/math/poly/newton\_poly\_sig.sml; do not edit.</sub>
