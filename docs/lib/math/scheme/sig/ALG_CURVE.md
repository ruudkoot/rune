# signature ALG_CURVE

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_CURVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/alg\_curve\_sig.sml](../../../../../lib/math/scheme/alg_curve_sig.sml) |

## Synopsis

```sml
signature ALG_CURVE
structure AlgCurve :> ALG_CURVE where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map where type 'a linear_system = 'a LinearSystem.linear_system
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgCurve`](../str/AlgCurve.md) |  | [lib/math/scheme/alg\_curve.sml](../../../../../lib/math/scheme/alg_curve.sml) |

Algebraic curves bridging [`SCHEME`](../sig/SCHEME.md) and [`AlgFunField`](../../funfield/str/AlgFunField.md): genera, singularities,
places, divisors, Riemann-Roch spaces, canonical maps, and parametrization.

Supports geometric and arithmetic genus, singular point analysis, curve
places and divisors, Hess Riemann-Roch spaces, canonical embeddings,
hyperelliptic detection, Weierstrass points, automorphisms, isomorphism
testing, and rational parametrization.

**Equivalents** Magma V2.30 H124 `Curve`, `FunctionField`, `Genus`,
`ArithmeticGenus`, `SingularPoints`, [`Places`](../../funfield/str/Places.md), `DivisorGroup`,
`RiemannRochSpace`, `CanonicalMap`, `CanonicalImage`, `IsHyperelliptic`,
`WeierstrassPoints`, `AutomorphismGroup`, `IsIsomorphic`,
`Parametrization`.

## Contents

[Types](#types) &middot;
[Construction and \`AlgFunField\` bridge](#construction-and-algfunfield-bridge) &middot;
[Genera, singularities, places, divisors, and Riemann-Roch](#genera-singularities-places-divisors-and-riemann-roch) &middot;
[Canonical maps, hyperelliptic, Weierstrass, automorphisms, and parametrization](#canonical-maps-hyperelliptic-weierstrass-automorphisms-and-parametrization)

## Interface

<pre>
signature ALG_CURVE =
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
  type 'a <a href="#type-ambient">ambient</a>
  type 'a <a href="#type-scheme">scheme</a>
  type 'a <a href="#type-scheme_map">scheme_map</a>
  type 'a <a href="#type-linear_system">linear_system</a>
  type 'a <a href="#type-curve">curve</a>
  type 'a <a href="#type-point">point</a> = 'a vector
  type 'a <a href="#type-singular_point">singular_point</a> = {
    <a href="#fld-singular_point.point">point</a> : 'a point,
    <a href="#fld-singular_point.multiplicity">multiplicity</a> : int,
    <a href="#fld-singular_point.isnode">isNode</a> : bool,
    <a href="#fld-singular_point.iscusp">isCusp</a> : bool,
    <a href="#fld-singular_point.deltainvariant">deltaInvariant</a> : int
  }
  type 'a <a href="#type-divisor_group">divisor_group</a> = {
    <a href="#fld-divisor_group.curve">curve</a> : 'a curve,
    <a href="#fld-divisor_group.funfield">funField</a> : 'a AlgFunField.field,
    <a href="#fld-divisor_group.canonicaldivisor">canonicalDivisor</a> : 'a Divisor.divisor
  }
  type 'a <a href="#type-rr_space">rr_space</a> = {
    <a href="#fld-rr_space.divisor">divisor</a> : 'a Divisor.divisor,
    <a href="#fld-rr_space.dim">dim</a> : int,
    <a href="#fld-rr_space.basis">basis</a> : 'a AlgFunField.elt vector,
    <a href="#fld-rr_space.map">map</a> : ('a vector, 'a AlgFunField.elt) MathMap.hom
  }
  type 'a <a href="#type-weierstrass_point">weierstrass_point</a> = {
    <a href="#fld-weierstrass_point.place">place</a> : 'a Places.place,
    <a href="#fld-weierstrass_point.weight">weight</a> : int,
    <a href="#fld-weierstrass_point.gaps">gaps</a> : int list
  }
  type 'a <a href="#type-curve_aut">curve_aut</a> = {
    <a href="#fld-curve_aut.schememap">schemeMap</a> : 'a scheme_map,
    <a href="#fld-curve_aut.orderopt">orderOpt</a> : int option
  }
  type 'a <a href="#type-aut_group_info">aut_group_info</a> = {
    <a href="#fld-aut_group_info.generators">generators</a> : 'a curve_aut list,
    <a href="#fld-aut_group_info.order">order</a> : IntInf.int,
    <a href="#fld-aut_group_info.permaction">permAction</a> : Perm.t list
  }
  type 'a <a href="#type-hyperelliptic_info">hyperelliptic_info</a> = {
    <a href="#fld-hyperelliptic_info.ishyperelliptic">isHyperelliptic</a> : bool,
    <a href="#fld-hyperelliptic_info.weierstrassmodel">weierstrassModel</a> : 'a curve option,
    <a href="#fld-hyperelliptic_info.isomorphism">isomorphism</a> : 'a scheme_map option
  }
  val <a href="#val-fromscheme">fromScheme</a> : budget -&gt; 'a scheme -&gt; ('a curve, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-planecurve">planeCurve</a> : 'a ambient * 'a MPoly.mpoly -&gt; 'a curve
  val <a href="#val-projectiveplanecurve">projectivePlaneCurve</a> : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -&gt; 'a curve
  val <a href="#val-affineplanecurve">affinePlaneCurve</a> : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -&gt; 'a curve
  val <a href="#val-toscheme">toScheme</a> : 'a curve -&gt; 'a scheme
  val <a href="#val-ambientof">ambientOf</a> : 'a curve -&gt; 'a ambient
  val <a href="#val-definingpolyopt">definingPolyOpt</a> : 'a curve -&gt; 'a MPoly.mpoly option
  val <a href="#val-functionfield">functionField</a> : budget -&gt; 'a curve -&gt; ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-fromfunctionfield">fromFunctionField</a> :
      budget -&gt; 'a AlgFunField.field -&gt; ('a curve, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-degree">degree</a> : budget -&gt; 'a curve -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-arithmeticgenus">arithmeticGenus</a> : budget -&gt; 'a curve -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-geometricgenus">geometricGenus</a> : budget -&gt; 'a curve -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isplanecurve">isPlaneCurve</a> : 'a curve -&gt; bool
  val <a href="#val-isnonsingular">isNonsingular</a> : budget -&gt; 'a curve -&gt; bool
  val <a href="#val-isgeometricallyirreducible">isGeometricallyIrreducible</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a curve -&gt; bool
  val <a href="#val-singularpoints">singularPoints</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a curve
      -&gt; ('a singular_point list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-multiplicityat">multiplicityAt</a> : 'a curve * 'a point -&gt; int
  val <a href="#val-tangentcone">tangentCone</a> : 'a curve * 'a point -&gt; 'a MPoly.mpoly
  val <a href="#val-intersectionnumber">intersectionNumber</a> :
      budget -&gt; 'a curve * 'a curve * 'a point -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-places">places</a> :
      budget -&gt; 'a curve * int -&gt; ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-placesatpoint">placesAtPoint</a> :
      budget -&gt; 'a curve * 'a point -&gt; ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-divisorgroup">divisorGroup</a> :
      budget -&gt; 'a curve -&gt; ('a divisor_group, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-divisorfromplaces">divisorFromPlaces</a> : 'a divisor_group * ('a Places.place * int) list -&gt; 'a Divisor.divisor
  val <a href="#val-principaldivisor">principalDivisor</a> : 'a divisor_group * 'a AlgFunField.elt -&gt; 'a Divisor.divisor
  val <a href="#val-riemannrochspace">riemannRochSpace</a> :
      budget -&gt; 'a curve * 'a Divisor.divisor -&gt; ('a rr_space, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-adjointlinearsystem">adjointLinearSystem</a> :
      budget -&gt; 'a curve * int -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalmap">canonicalMap</a> : budget -&gt; 'a curve -&gt; ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalimage">canonicalImage</a> :
      budget -&gt; 'a curve -&gt; ('a curve * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ishyperelliptic">isHyperelliptic</a> :
      budget -&gt; 'a curve -&gt; ('a hyperelliptic_info, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-weierstrasspoints">weierstrassPoints</a> :
      budget -&gt; 'a curve -&gt; ('a weierstrass_point list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-automorphismgroup">automorphismGroup</a> :
      budget -&gt; 'a curve -&gt; ('a aut_group_info, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isisomorphic">isIsomorphic</a> :
      budget -&gt; 'a curve * 'a curve
      -&gt; (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-parametrizerational">parametrizeRational</a> :
      budget -&gt; 'a curve * 'a point option
      -&gt; ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-rationalpoints">rationalPoints</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a curve -&gt; ('a point list, 'a point list) MathError.decision
  val <a href="#val-zetanumerator">zetaNumerator</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a curve -&gt; (IntPoly.t, 'a point list) MathError.decision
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

### <a name="type-ambient"></a>`ambient`

```sml
type 'a ambient
```

Ambient space handle matching [`SCHEME.ambient`](../sig/SCHEME.md#type-ambient) (refined via `where type`).

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Algebraic scheme handle matching [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) (refined via `where type`).

### <a name="type-scheme_map"></a>`scheme_map`

```sml
type 'a scheme_map
```

Scheme map handle matching [`SCHEME_MAP.scheme_map`](../sig/SCHEME_MAP.md#type-scheme_map) (refined via `where type`).

### <a name="type-linear_system"></a>`linear_system`

```sml
type 'a linear_system
```

Linear system handle matching [`LINEAR_SYSTEM.linear_system`](../sig/LINEAR_SYSTEM.md#type-linear_system) (refined via `where type`).

### <a name="type-curve"></a>`curve`

```sml
type 'a curve
```

Immutable algebraic curve handle bridging 1-dimensional [`scheme`](#type-scheme) and [`AlgFunField.field`](../../funfield/sig/ALG_FUN_FIELD.md#type-field).

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a vector
```

Coordinate vector representing a `K`\-rational point on a curve.

### <a name="type-singular_point"></a>`singular_point`

```sml
type 'a singular_point = {
  point : 'a point,
  multiplicity : int,
  isNode : bool,
  isCusp : bool,
  deltaInvariant : int
}
```

Local singularity classification of a curve at a rational point.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-singular_point.point"></a>`point` | `'a point` | Coordinates of the singular point. |
| <a name="fld-singular_point.multiplicity"></a>`multiplicity` | `int` | Point multiplicity `m_P(C) >= 2`. |
| <a name="fld-singular_point.isnode"></a>`isNode` | `bool` | `true` iff ordinary double point with distinct tangents. |
| <a name="fld-singular_point.iscusp"></a>`isCusp` | `bool` | `true` iff unibranch multiplicity-2 ordinary cusp. |
| <a name="fld-singular_point.deltainvariant"></a>`deltaInvariant` | `int` | Local delta-invariant contribution to `p_a - g`. |

### <a name="type-divisor_group"></a>`divisor_group`

```sml
type 'a divisor_group = {
  curve : 'a curve,
  funField : 'a AlgFunField.field,
  canonicalDivisor : 'a Divisor.divisor
}
```

Divisor group handle attaching a curve to its function field and canonical divisor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-divisor_group.curve"></a>`curve` | `'a curve` | Underlying algebraic curve. |
| <a name="fld-divisor_group.funfield"></a>`funField` | `'a AlgFunField.field` | Function field `K(C)` of [`curve`](#type-curve). |
| <a name="fld-divisor_group.canonicaldivisor"></a>`canonicalDivisor` | `'a Divisor.divisor` | Canonical divisor `K_C` of degree `2*g - 2`. |

### <a name="type-rr_space"></a>`rr_space`

```sml
type 'a rr_space = {
  divisor : 'a Divisor.divisor,
  dim : int,
  basis : 'a AlgFunField.elt vector,
  map : ('a vector, 'a AlgFunField.elt) MathMap.hom
}
```

Computed Riemann-Roch space `L(D)` matching [`RIEMANN_ROCH.rr_space`](../../funfield/sig/RIEMANN_ROCH.md#type-rr_space).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rr_space.divisor"></a>`divisor` | `'a Divisor.divisor` | Input divisor `D`. |
| <a name="fld-rr_space.dim"></a>`dim` | `int` | Exact dimension `l(D) = dim_K L(D)`. |
| <a name="fld-rr_space.basis"></a>`basis` | `'a AlgFunField.elt vector` | `K`\-basis of `L(D)` inside `K(C)`. |
| <a name="fld-rr_space.map"></a>`map` | `('a vector, 'a AlgFunField.elt) MathMap.hom` | Linear isomorphism `K^l(D) -> L(D)`. |

### <a name="type-weierstrass_point"></a>`weierstrass_point`

```sml
type 'a weierstrass_point = {
  place : 'a Places.place,
  weight : int,
  gaps : int list
}
```

Weierstrass place of a curve of genus `>= 2` with weight and gap sequence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrass_point.place"></a>`place` | `'a Places.place` | Curve place supporting the Weierstrass point. |
| <a name="fld-weierstrass_point.weight"></a>`weight` | `int` | Positive Weierstrass weight `sum (n_i - i)`. |
| <a name="fld-weierstrass_point.gaps"></a>`gaps` | `int list` | Weierstrass gap sequence `1 <= n_1 < ... < n_g <= 2*g - 1`. |

### <a name="type-curve_aut"></a>`curve_aut`

```sml
type 'a curve_aut = {
  schemeMap : 'a scheme_map,
  orderOpt : int option
}
```

Automorphism of an algebraic curve paired with its optional finite order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curve_aut.schememap"></a>`schemeMap` | `'a scheme_map` | Birational / regular self-map of the curve. |
| <a name="fld-curve_aut.orderopt"></a>`orderOpt` | `int option` | Exact multiplicative order if finite and known. |

### <a name="type-aut_group_info"></a>`aut_group_info`

```sml
type 'a aut_group_info = {
  generators : 'a curve_aut list,
  order : IntInf.int,
  permAction : Perm.t list
}
```

Finite curve automorphism group summary with permutation representation on places.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group_info.generators"></a>`generators` | `'a curve_aut list` | Generating curve automorphisms. |
| <a name="fld-aut_group_info.order"></a>`order` | `IntInf.int` | Exact group order `\|Aut_K(C)\|`. |
| <a name="fld-aut_group_info.permaction"></a>`permAction` | `Perm.t list` | Faithful right-action `Perm.t` generators on distinguished places. |

### <a name="type-hyperelliptic_info"></a>`hyperelliptic_info`

```sml
type 'a hyperelliptic_info = {
  isHyperelliptic : bool,
  weierstrassModel : 'a curve option,
  isomorphism : 'a scheme_map option
}
```

Hyperelliptic classification witness for a curve of genus `>= 2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperelliptic_info.ishyperelliptic"></a>`isHyperelliptic` | `bool` | `true` iff the canonical map is 2-to-1 onto a rational normal curve. |
| <a name="fld-hyperelliptic_info.weierstrassmodel"></a>`weierstrassModel` | `'a curve option` | Hyperelliptic Weierstrass model `y^2 + h(x)*y = f(x)` when hyperelliptic. |
| <a name="fld-hyperelliptic_info.isomorphism"></a>`isomorphism` | `'a scheme_map option` | Birational map to `weierstrassModel` when hyperelliptic. |

## Construction and \`AlgFunField\` bridge

### <a name="val-fromscheme"></a>`fromScheme`

```sml
val fromScheme : budget -> 'a scheme -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision
```

`fromScheme bdg x` validates that `x` is a 1-dimensional scheme and wraps it as an algebraic curve.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` does not have pure dimension 1.

**Equivalents** Magma V2.30 H124 `Curve`.

### <a name="val-planecurve"></a>`planeCurve`

```sml
val planeCurve : 'a ambient * 'a MPoly.mpoly -> 'a curve
```

`planeCurve (amb, f)` builds the plane curve `{f = 0}` inside 2-dimensional ambient `amb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `amb` is not 2-dimensional or `f` is invalid.

**Equivalents** Magma V2.30 H124 `Curve(A, f)`.

### <a name="val-projectiveplanecurve"></a>`projectivePlaneCurve`

```sml
val projectivePlaneCurve : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a curve
```

`projectivePlaneCurve (fctx, vars, f)` builds a projective plane curve `{f = 0}` in `P^2` over `fctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `Vector.length vars <> 3` or `f` is non-homogeneous.

**Equivalents** Magma V2.30 H124 `Curve(P2, f)`.

### <a name="val-affineplanecurve"></a>`affinePlaneCurve`

```sml
val affinePlaneCurve : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a curve
```

`affinePlaneCurve (fctx, vars, f)` builds an affine plane curve `{f = 0}` in `A^2` over `fctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `Vector.length vars <> 2`.

**Equivalents** Magma V2.30 H124 `Curve(A2, f)`.

### <a name="val-toscheme"></a>`toScheme`

```sml
val toScheme : 'a curve -> 'a scheme
```

`toScheme c` returns the underlying [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) handle of curve `c`.

### <a name="val-ambientof"></a>`ambientOf`

```sml
val ambientOf : 'a curve -> 'a ambient
```

`ambientOf c` returns the ambient space containing curve `c`.

### <a name="val-definingpolyopt"></a>`definingPolyOpt`

```sml
val definingPolyOpt : 'a curve -> 'a MPoly.mpoly option
```

`definingPolyOpt c` returns `SOME f` when `c` is a plane curve `{f = 0}`, else `NONE`.

**Equivalents** Magma V2.30 H124 `DefiningPolynomial`.

### <a name="val-functionfield"></a>`functionField`

```sml
val functionField : budget -> 'a curve -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision
```

`functionField bdg c` constructs the algebraic function field `K(c)` of irreducible curve `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is reducible or inseparable over its projection variable.

**Equivalents** Magma V2.30 H124 `FunctionField`.

### <a name="val-fromfunctionfield"></a>`fromFunctionField`

```sml
val fromFunctionField :
    budget -> 'a AlgFunField.field -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision
```

`fromFunctionField bdg f` builds a plane projective curve model whose function field is `f`.

**Equivalents** Magma V2.30 H124 `Curve(F)`.

## Genera, singularities, places, divisors, and Riemann-Roch

### <a name="val-degree"></a>`degree`

```sml
val degree : budget -> 'a curve -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`degree bdg c` computes the projective degree of curve `c`.

**Equivalents** Magma V2.30 H124 `Degree`.

### <a name="val-arithmeticgenus"></a>`arithmeticGenus`

```sml
val arithmeticGenus : budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`arithmeticGenus bdg c` computes the arithmetic genus `p_a(c)` from the Hilbert polynomial.

**Equivalents** Magma V2.30 H124 `ArithmeticGenus`.

### <a name="val-geometricgenus"></a>`geometricGenus`

```sml
val geometricGenus : budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`geometricGenus bdg c` computes the exact geometric genus `g(c) = AlgFunField.genus K(c)`.

**Equivalents** Magma V2.30 H124 `Genus`, `GeometricGenus`.

### <a name="val-isplanecurve"></a>`isPlaneCurve`

```sml
val isPlaneCurve : 'a curve -> bool
```

`isPlaneCurve c` returns `true` iff `c` is embedded in a 2-dimensional ambient space.

**Equivalents** Magma V2.30 H124 `IsPlaneCurve`.

### <a name="val-isnonsingular"></a>`isNonsingular`

```sml
val isNonsingular : budget -> 'a curve -> bool
```

`isNonsingular bdg c` tests whether curve `c` has no singular points over the algebraic closure.

**Equivalents** Magma V2.30 H124 `IsNonsingular`.

### <a name="val-isgeometricallyirreducible"></a>`isGeometricallyIrreducible`

```sml
val isGeometricallyIrreducible :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a curve -> bool
```

`isGeometricallyIrreducible bdg factorUni c` tests absolute irreducibility of `c`.

**Equivalents** Magma V2.30 H124 `IsGeometricallyIrreducible`.

### <a name="val-singularpoints"></a>`singularPoints`

```sml
val singularPoints :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a curve
    -> ('a singular_point list, 'a GroebnerCtx.poly list) MathError.decision
```

`singularPoints bdg factorUni c` computes all `K`\-rational singular points of `c` with local invariants.

**Equivalents** Magma V2.30 H124 `SingularPoints`.

### <a name="val-multiplicityat"></a>`multiplicityAt`

```sml
val multiplicityAt : 'a curve * 'a point -> int
```

`multiplicityAt (c, pt)` returns the multiplicity `m_pt(c)` of plane curve `c` at `pt` (`0` if `pt` not on `c`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not a plane curve or `pt` has wrong length.

**Equivalents** Magma V2.30 H124 `Multiplicity`.

### <a name="val-tangentcone"></a>`tangentCone`

```sml
val tangentCone : 'a curve * 'a point -> 'a MPoly.mpoly
```

`tangentCone (c, pt)` returns the leading homogeneous tangent-cone polynomial of plane curve `c` at `pt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not a plane curve or `pt` does not lie on `c`.

**Equivalents** Magma V2.30 H124 `TangentCone`.

### <a name="val-intersectionnumber"></a>`intersectionNumber`

```sml
val intersectionNumber :
    budget -> 'a curve * 'a curve * 'a point -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`intersectionNumber bdg (c1, c2, pt)` computes the local intersection multiplicity `I(pt; c1 cap c2)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c1` and `c2` share a component through `pt`.

**Equivalents** Magma V2.30 H124 `IntersectionNumber`.

### <a name="val-places"></a>`places`

```sml
val places :
    budget -> 'a curve * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
```

`places bdg (c, deg)` enumerates all curve places of degree `deg >= 1` on curve `c` over a finite field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 1` or `Unsupported` if base field is infinite.

**Equivalents** Magma V2.30 H124 `Places(C, d)`.

### <a name="val-placesatpoint"></a>`placesAtPoint`

```sml
val placesAtPoint :
    budget -> 'a curve * 'a point -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
```

`placesAtPoint bdg (c, pt)` returns all places of `K(c)` centered at rational point `pt` of `c`.

**Equivalents** Magma V2.30 H124 `Places(P)`.

### <a name="val-divisorgroup"></a>`divisorGroup`

```sml
val divisorGroup :
    budget -> 'a curve -> ('a divisor_group, 'a GroebnerCtx.poly list) MathError.decision
```

`divisorGroup bdg c` constructs the curve divisor group context bridging `c` and [`Divisor`](../../funfield/str/Divisor.md).

**Equivalents** Magma V2.30 H124 `DivisorGroup`.

### <a name="val-divisorfromplaces"></a>`divisorFromPlaces`

```sml
val divisorFromPlaces : 'a divisor_group * ('a Places.place * int) list -> 'a Divisor.divisor
```

`divisorFromPlaces (dg, terms)` builds a curve divisor `sum n_P * P` inside `dg`.

**Equivalents** Magma V2.30 H124 [`Divisor`](../../funfield/str/Divisor.md).

### <a name="val-principaldivisor"></a>`principalDivisor`

```sml
val principalDivisor : 'a divisor_group * 'a AlgFunField.elt -> 'a Divisor.divisor
```

`principalDivisor (dg, f)` computes `div(f)` for nonzero `f` in `#funField dg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `f = 0`.

### <a name="val-riemannrochspace"></a>`riemannRochSpace`

```sml
val riemannRochSpace :
    budget -> 'a curve * 'a Divisor.divisor -> ('a rr_space, 'a GroebnerCtx.poly list) MathError.decision
```

`riemannRochSpace bdg (c, d)` computes `L(d)` on curve `c` via Hess's Riemann-Roch algorithm.

**Equivalents** Magma V2.30 H124 `RiemannRochSpace`.

### <a name="val-adjointlinearsystem"></a>`adjointLinearSystem`

```sml
val adjointLinearSystem :
    budget -> 'a curve * int -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`adjointLinearSystem bdg (c, deg)` computes the linear system of degree-`deg` adjoint curves to plane curve `c`.

**Equivalents** Magma V2.30 H124 `AdjointLinearSystem`.

## Canonical maps, hyperelliptic, Weierstrass, automorphisms, and parametrization

### <a name="val-canonicalmap"></a>`canonicalMap`

```sml
val canonicalMap : budget -> 'a curve -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`canonicalMap bdg c` constructs the canonical map `c -> P^{g-1}` given by a basis of holomorphic differentials.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `geometricGenus bdg c < 1`.

**Equivalents** Magma V2.30 H124 `CanonicalMap`.

### <a name="val-canonicalimage"></a>`canonicalImage`

```sml
val canonicalImage :
    budget -> 'a curve -> ('a curve * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`canonicalImage bdg c` computes the canonical image curve and map of `c` in `P^{g-1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `geometricGenus bdg c < 2`.

**Equivalents** Magma V2.30 H124 `CanonicalImage`.

### <a name="val-ishyperelliptic"></a>`isHyperelliptic`

```sml
val isHyperelliptic :
    budget -> 'a curve -> ('a hyperelliptic_info, 'a GroebnerCtx.poly list) MathError.decision
```

`isHyperelliptic bdg c` tests whether curve `c` of genus `>= 2` is hyperelliptic and builds a Weierstrass model if so.

**Equivalents** Magma V2.30 H124 `IsHyperelliptic`.

### <a name="val-weierstrasspoints"></a>`weierstrassPoints`

```sml
val weierstrassPoints :
    budget -> 'a curve -> ('a weierstrass_point list, 'a GroebnerCtx.poly list) MathError.decision
```

`weierstrassPoints bdg c` computes all Weierstrass places of curve `c` (`g >= 2`) with weights and gap sequences.

**Equivalents** Magma V2.30 H124 `WeierstrassPoints`, `WeierstrassPlaces`.

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup :
    budget -> 'a curve -> ('a aut_group_info, 'a GroebnerCtx.poly list) MathError.decision
```

`automorphismGroup bdg c` computes the finite `K`\-automorphism group of curve `c` (`g >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g < 2` (infinite automorphism group).

**Equivalents** Magma V2.30 H124 `AutomorphismGroup`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic :
    budget -> 'a curve * 'a curve
    -> (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
```

`isIsomorphic bdg (c1, c2)` tests whether curves `c1` and `c2` are `K`\-isomorphic, returning an explicit isomorphism if so.

**Equivalents** Magma V2.30 H124 `IsIsomorphic`.

### <a name="val-parametrizerational"></a>`parametrizeRational`

```sml
val parametrizeRational :
    budget -> 'a curve * 'a point option
    -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
```

`parametrizeRational bdg (c, basePtOpt)` parametrizes genus-0 curve `c` by `P^1` using adjoint systems and conic solving.

Returns `NONE` if `c` has genus `> 0` or has no `K`\-rational point.

**Equivalents** Magma V2.30 H124 `Parametrization`.

### <a name="val-rationalpoints"></a>`rationalPoints`

```sml
val rationalPoints :
    budget -> 'a RingCtx.finite_field_ctx -> 'a curve -> ('a point list, 'a point list) MathError.decision
```

`rationalPoints bdg ffCtx c` enumerates `F_q`\-rational points of curve `c`.

**Equivalents** Magma V2.30 H124 `RationalPoints`.

### <a name="val-zetanumerator"></a>`zetaNumerator`

```sml
val zetaNumerator :
    budget -> 'a RingCtx.finite_field_ctx -> 'a curve -> (IntPoly.t, 'a point list) MathError.decision
```

`zetaNumerator bdg ffCtx c` computes the exact L-polynomial `L_c(T) = Z_c(T) * (1 - T) * (1 - q*T)` of `c / F_q`.

**Equivalents** Magma V2.30 H124 `LPolynomial`, `ZetaFunction`.

---

<sub>Generated by runedoc from lib/math/scheme/alg\_curve\_sig.sml; do not edit.</sub>
