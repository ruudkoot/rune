# signature SCHEME

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **SCHEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 68 of 68 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/scheme\_sig.sml](../../../../../lib/math/scheme/scheme_sig.sml) |

## Synopsis

```sml
signature SCHEME
structure Scheme :> SCHEME where type 'a ideal = 'a PolyIdeal.ideal
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Scheme`](../str/Scheme.md) |  | [lib/math/scheme/scheme.sml](../../../../../lib/math/scheme/scheme.sml) |

Algebraic schemes over arbitrary exact fields: affine, projective,
weighted projective, and product-projective ambients and subschemes.

Supports saturated defining ideals, dimension, degree, arithmetic genus,
primary and irreducible decomposition, Jacobian smoothness, scheme-theoretic
set operations, blowups, finite-field rational points, height-bounded
rational point search, and geometric points over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 H122 `AffineSpace`, `ProjectiveSpace`, [`Scheme`](../str/Scheme.md),
`Dimension`, `Degree`, `ArithmeticGenus`, `IsReduced`, `IsIrreducible`,
`IrreducibleComponents`, `SingularSubscheme`, `IsNonsingular`, `meet`,
`join`, `Difference`, `Blowup`, `RationalPoints`, `PointSearch`,
`PointsOverSplittingField`.

## Contents

[Types](#types) &middot;
[Ambient spaces](#ambient-spaces) &middot;
[Subscheme construction and inspection](#subscheme-construction-and-inspection) &middot;
[Dimension, degree, genus, and decomposition](#dimension-degree-genus-and-decomposition) &middot;
[Singularities, tangent spaces, and affine/projective transitions](#singularities-tangent-spaces-and-affineprojective-transitions) &middot;
[Set operations and blowups](#set-operations-and-blowups) &middot;
[Rational and geometric points](#rational-and-geometric-points)

## Interface

<pre>
signature SCHEME =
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
  type 'a <a href="#type-ideal">ideal</a>
  datatype <a href="#type-ambient_kind">ambient_kind</a> =
      <a href="#con-affine">Affine</a> of int
    | <a href="#con-projective">Projective</a> of int
    | <a href="#con-weightedprojective">WeightedProjective</a> of int vector
    | <a href="#con-productprojective">ProductProjective</a> of int vector
  type 'a <a href="#type-ambient">ambient</a>
  type 'a <a href="#type-scheme">scheme</a>
  type 'a <a href="#type-point">point</a> = 'a vector
  type 'a <a href="#type-alg_point">alg_point</a> = 'a AlgClosure.elt vector
  type 'a <a href="#type-affine_patch_info">affine_patch_info</a> = {
    <a href="#fld-affine_patch_info.patchindex">patchIndex</a> : int,
    <a href="#fld-affine_patch_info.affineambient">affineAmbient</a> : 'a ambient,
    <a href="#fld-affine_patch_info.patchscheme">patchScheme</a> : 'a scheme
  }
  type 'a <a href="#type-blowup_result">blowup_result</a> = {
    <a href="#fld-blowup_result.blownup">blownUp</a> : 'a scheme,
    <a href="#fld-blowup_result.exceptionaldivisor">exceptionalDivisor</a> : 'a scheme,
    <a href="#fld-blowup_result.center">center</a> : 'a scheme,
    <a href="#fld-blowup_result.ambient">ambient</a> : 'a ambient
  }
  val <a href="#val-affinespace">affineSpace</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a ambient
  val <a href="#val-projectivespace">projectiveSpace</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a ambient
  val <a href="#val-weightedprojectivespace">weightedProjectiveSpace</a> : 'a RingCtx.field_ctx * string vector * int vector -&gt; 'a ambient
  val <a href="#val-productprojectivespace">productProjectiveSpace</a> : 'a RingCtx.field_ctx * string vector * int vector -&gt; 'a ambient
  val <a href="#val-ambientkind">ambientKind</a> : 'a ambient -&gt; ambient_kind
  val <a href="#val-ambientdim">ambientDim</a> : 'a ambient -&gt; int
  val <a href="#val-ambientfield">ambientField</a> : 'a ambient -&gt; 'a RingCtx.field_ctx
  val <a href="#val-ambientringspec">ambientRingSpec</a> : 'a ambient -&gt; MPoly.ring_spec
  val <a href="#val-ambientgradings">ambientGradings</a> : 'a ambient -&gt; int vector list
  val <a href="#val-ambientasscheme">ambientAsScheme</a> : 'a ambient -&gt; 'a scheme
  val <a href="#val-isaffineambient">isAffineAmbient</a> : 'a ambient -&gt; bool
  val <a href="#val-isprojectiveambient">isProjectiveAmbient</a> : 'a ambient -&gt; bool
  val <a href="#val-isweightedprojective">isWeightedProjective</a> : 'a ambient -&gt; bool
  val <a href="#val-isproductprojective">isProductProjective</a> : 'a ambient -&gt; bool
  val <a href="#val-frompolys">fromPolys</a> : 'a ambient * 'a MPoly.mpoly list -&gt; 'a scheme
  val <a href="#val-fromideal">fromIdeal</a> : 'a ambient * 'a ideal -&gt; 'a scheme
  val <a href="#val-emptyscheme">emptyScheme</a> : 'a ambient -&gt; 'a scheme
  val <a href="#val-hypersurface">hypersurface</a> : 'a ambient * 'a MPoly.mpoly -&gt; 'a scheme
  val <a href="#val-cluster">cluster</a> : 'a ambient * 'a point list -&gt; 'a scheme
  val <a href="#val-ambientof">ambientOf</a> : 'a scheme -&gt; 'a ambient
  val <a href="#val-definingpolys">definingPolys</a> : 'a scheme -&gt; 'a MPoly.mpoly list
  val <a href="#val-definingideal">definingIdeal</a> : 'a scheme -&gt; 'a ideal
  val <a href="#val-saturatedideal">saturatedIdeal</a> : budget -&gt; 'a scheme -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isaffine">isAffine</a> : 'a scheme -&gt; bool
  val <a href="#val-isprojective">isProjective</a> : 'a scheme -&gt; bool
  val <a href="#val-isempty">isEmpty</a> : budget -&gt; 'a scheme -&gt; bool
  val <a href="#val-issubscheme">isSubscheme</a> : budget -&gt; 'a scheme * 'a scheme -&gt; bool
  val <a href="#val-equal">equal</a> : budget -&gt; 'a scheme * 'a scheme -&gt; bool
  val <a href="#val-ishypersurface">isHypersurface</a> : budget -&gt; 'a scheme -&gt; bool
  val <a href="#val-iscurve">isCurve</a> : budget -&gt; 'a scheme -&gt; bool
  val <a href="#val-issurface">isSurface</a> : budget -&gt; 'a scheme -&gt; bool
  val <a href="#val-dimension">dimension</a> : budget -&gt; 'a scheme -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-codimension">codimension</a> : budget -&gt; 'a scheme -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-degree">degree</a> : budget -&gt; 'a scheme -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-arithmeticgenus">arithmeticGenus</a> : budget -&gt; 'a scheme -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-hilbertpolynomial">hilbertPolynomial</a> : budget -&gt; 'a scheme -&gt; (RatPoly.t, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-hilbertseries">hilbertSeries</a> :
      budget -&gt; 'a scheme
      -&gt; ({<a href="#fld-hilbertseries.numerator">numerator</a> : IntPoly.t, <a href="#fld-hilbertseries.denominatorexp">denominatorExp</a> : int}, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isreduced">isReduced</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme -&gt; bool
  val <a href="#val-reducedsubscheme">reducedSubscheme</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme
      -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isirreducible">isIrreducible</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme -&gt; bool
  val <a href="#val-isintegral">isIntegral</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme -&gt; bool
  val <a href="#val-irreduciblecomponents">irreducibleComponents</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme
      -&gt; ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-primarycomponents">primaryComponents</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme
      -&gt; ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-jacobianmatrix">jacobianMatrix</a> : 'a scheme -&gt; 'a MPoly.mpoly MatCtx.mat
  val <a href="#val-singularsubscheme">singularSubscheme</a> : budget -&gt; 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isnonsingular">isNonsingular</a> : budget -&gt; 'a scheme -&gt; bool
  val <a href="#val-issingularat">isSingularAt</a> : budget -&gt; 'a scheme * 'a point -&gt; bool
  val <a href="#val-tangentspace">tangentSpace</a> : budget -&gt; 'a scheme * 'a point -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-affinepatch">affinePatch</a> : 'a scheme * int -&gt; 'a affine_patch_info
  val <a href="#val-projectiveclosure">projectiveClosure</a> : budget -&gt; 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-intersection">intersection</a> : budget -&gt; 'a scheme * 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-union">union</a> : budget -&gt; 'a scheme * 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-difference">difference</a> : budget -&gt; 'a scheme * 'a scheme -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-blowup">blowup</a> : budget -&gt; 'a scheme * 'a scheme -&gt; ('a blowup_result, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ispointon">isPointOn</a> : 'a scheme * 'a point -&gt; bool
  val <a href="#val-rationalpoints">rationalPoints</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a scheme
      -&gt; ('a point list, 'a point list) MathError.decision
  val <a href="#val-pointsearch">pointSearch</a> :
      budget -&gt; {<a href="#fld-pointsearch.heightbound">heightBound</a> : IntInf.int} -&gt; Rational.t scheme
      -&gt; (Rational.t point list, Rational.t point list) MathError.decision
  val <a href="#val-pointsoveralgebraicclosure">pointsOverAlgebraicClosure</a> :
      budget -&gt; 'a AlgClosure.closure * 'a scheme
      -&gt; ('a AlgClosure.closure * 'a alg_point list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-rationalpointszerodim">rationalPointsZeroDim</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a scheme
      -&gt; ('a point list, 'a GroebnerCtx.poly list) MathError.decision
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

### <a name="type-ideal"></a>`ideal`

```sml
type 'a ideal
```

Polynomial ideal handle matching [`POLY_IDEAL.ideal`](../../commalg/sig/POLY_IDEAL.md#type-ideal) (refined via `where type`).

### <a name="type-ambient_kind"></a>`ambient_kind`

```sml
datatype ambient_kind =
    Affine of int
  | Projective of int
  | WeightedProjective of int vector
  | ProductProjective of int vector
```

Kind of ambient space carrying coordinate ring structure and gradings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-affine"></a>`Affine` | `int` | Affine space `A^n` (`n` coordinates). |
| <a name="con-projective"></a>`Projective` | `int` | Ordinary projective space `P^n` (`n + 1` coordinates). |
| <a name="con-weightedprojective"></a>`WeightedProjective` | `int vector` | Weighted projective space `P(w_0, ..., w_n)` with positive weights. |
| <a name="con-productprojective"></a>`ProductProjective` | `int vector` | Product `P^{n_1} x ... x P^{n_r}` of projective spaces. |

### <a name="type-ambient"></a>`ambient`

```sml
type 'a ambient
```

Immutable ambient space handle over an exact [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Immutable algebraic scheme or closed subscheme inside an `'a ambient`.

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a vector
```

Coordinate vector representing a `K`\-rational point in an ambient space.

### <a name="type-alg_point"></a>`alg_point`

```sml
type 'a alg_point = 'a AlgClosure.elt vector
```

Geometric point with coordinates in an [`AlgClosure.closure`](../../algebra/sig/ALG_CLOSURE.md#type-closure).

### <a name="type-affine_patch_info"></a>`affine_patch_info`

```sml
type 'a affine_patch_info = {
  patchIndex : int,
  affineAmbient : 'a ambient,
  patchScheme : 'a scheme
}
```

Affine chart patch extracted from a projective or product-projective scheme.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine_patch_info.patchindex"></a>`patchIndex` | `int` | 0-based affine patch index. |
| <a name="fld-affine_patch_info.affineambient"></a>`affineAmbient` | `'a ambient` | Resulting affine ambient space. |
| <a name="fld-affine_patch_info.patchscheme"></a>`patchScheme` | `'a scheme` | Dehomogenized subscheme on this affine patch. |

### <a name="type-blowup_result"></a>`blowup_result`

```sml
type 'a blowup_result = {
  blownUp : 'a scheme,
  exceptionalDivisor : 'a scheme,
  center : 'a scheme,
  ambient : 'a ambient
}
```

Output of blowing up a scheme along a closed center subscheme.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blowup_result.blownup"></a>`blownUp` | `'a scheme` | Strict transform / blown-up scheme `Bl_Z(X)`. |
| <a name="fld-blowup_result.exceptionaldivisor"></a>`exceptionalDivisor` | `'a scheme` | Exceptional divisor `E` over center `Z`. |
| <a name="fld-blowup_result.center"></a>`center` | `'a scheme` | Center subscheme `Z` blown up. |
| <a name="fld-blowup_result.ambient"></a>`ambient` | `'a ambient` | Product-projective ambient containing `Bl_Z(X)`. |

## Ambient spaces

### <a name="val-affinespace"></a>`affineSpace`

```sml
val affineSpace : 'a RingCtx.field_ctx * string vector -> 'a ambient
```

`affineSpace (fctx, vars)` constructs affine space `A^n` over `fctx` with coordinate names `vars`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` has duplicate or invalid names.

**Equivalents** Magma V2.30 H122 `AffineSpace`.

### <a name="val-projectivespace"></a>`projectiveSpace`

```sml
val projectiveSpace : 'a RingCtx.field_ctx * string vector -> 'a ambient
```

`projectiveSpace (fctx, vars)` constructs ordinary projective space `P^{n-1}` with `n >= 1` homogeneous coordinates `vars`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Vector.length vars < 1`.

**Equivalents** Magma V2.30 H122 `ProjectiveSpace`.

### <a name="val-weightedprojectivespace"></a>`weightedProjectiveSpace`

```sml
val weightedProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a ambient
```

`weightedProjectiveSpace (fctx, vars, weights)` constructs `P(w_0, ..., w_n)` with strictly positive integer weights.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if weights are non-positive or length disagrees with `vars`.

**Equivalents** Magma V2.30 H122 `ProjectiveSpace(K, weights)`.

### <a name="val-productprojectivespace"></a>`productProjectiveSpace`

```sml
val productProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a ambient
```

`productProjectiveSpace (fctx, vars, dims)` constructs `P^{d_1} x ... x P^{d_r}` with `sum (d_i + 1) = length vars`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if any `d_i < 0` or coordinate count disagrees.

**Equivalents** Magma V2.30 H122 `ProductProjectiveSpace`.

### <a name="val-ambientkind"></a>`ambientKind`

```sml
val ambientKind : 'a ambient -> ambient_kind
```

`ambientKind amb` returns the structural [`ambient_kind`](#type-ambient_kind) of `amb`.

### <a name="val-ambientdim"></a>`ambientDim`

```sml
val ambientDim : 'a ambient -> int
```

`ambientDim amb` returns the geometric dimension of ambient space `amb`.

**Equivalents** Magma V2.30 H122 `Dimension`.

### <a name="val-ambientfield"></a>`ambientField`

```sml
val ambientField : 'a ambient -> 'a RingCtx.field_ctx
```

`ambientField amb` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `amb`.

### <a name="val-ambientringspec"></a>`ambientRingSpec`

```sml
val ambientRingSpec : 'a ambient -> MPoly.ring_spec
```

`ambientRingSpec amb` returns the coordinate polynomial [`MPoly.ring_spec`](../../poly/sig/MPOLY_CTX.md#type-ring_spec) of `amb`.

### <a name="val-ambientgradings"></a>`ambientGradings`

```sml
val ambientGradings : 'a ambient -> int vector list
```

`ambientGradings amb` returns the integer multi-grading weight vectors of `amb` (`[]` for affine spaces).

**Equivalents** Magma V2.30 H122 `Gradings`.

### <a name="val-ambientasscheme"></a>`ambientAsScheme`

```sml
val ambientAsScheme : 'a ambient -> 'a scheme
```

`ambientAsScheme amb` views the entire ambient space `amb` as a scheme defined by the zero ideal.

### <a name="val-isaffineambient"></a>`isAffineAmbient`

```sml
val isAffineAmbient : 'a ambient -> bool
```

`isAffineAmbient amb` returns `true` iff `amb` is an affine space `A^n`.

### <a name="val-isprojectiveambient"></a>`isProjectiveAmbient`

```sml
val isProjectiveAmbient : 'a ambient -> bool
```

`isProjectiveAmbient amb` returns `true` iff `amb` is projective, weighted projective, or product-projective.

### <a name="val-isweightedprojective"></a>`isWeightedProjective`

```sml
val isWeightedProjective : 'a ambient -> bool
```

`isWeightedProjective amb` returns `true` iff `amb` is a weighted projective space.

### <a name="val-isproductprojective"></a>`isProductProjective`

```sml
val isProductProjective : 'a ambient -> bool
```

`isProductProjective amb` returns `true` iff `amb` is a product-projective space.

## Subscheme construction and inspection

### <a name="val-frompolys"></a>`fromPolys`

```sml
val fromPolys : 'a ambient * 'a MPoly.mpoly list -> 'a scheme
```

`fromPolys (amb, polys)` constructs the closed subscheme of `amb` cut out by `polys`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any polynomial fails homogeneity or coordinate spec checks.

**Equivalents** Magma V2.30 H122 [`Scheme`](../str/Scheme.md).

### <a name="val-fromideal"></a>`fromIdeal`

```sml
val fromIdeal : 'a ambient * 'a ideal -> 'a scheme
```

`fromIdeal (amb, idl)` constructs the closed subscheme of `amb` defined by ideal `idl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idl` is incompatible with `amb`.

**Equivalents** Magma V2.30 H122 [`Scheme`](../str/Scheme.md).

### <a name="val-emptyscheme"></a>`emptyScheme`

```sml
val emptyScheme : 'a ambient -> 'a scheme
```

`emptyScheme amb` returns the empty closed subscheme of `amb`.

**Equivalents** Magma V2.30 H122 `EmptySubscheme`.

### <a name="val-hypersurface"></a>`hypersurface`

```sml
val hypersurface : 'a ambient * 'a MPoly.mpoly -> 'a scheme
```

`hypersurface (amb, f)` constructs the hypersurface `{f = 0}` inside `amb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `f` is zero or fails ambient grading checks.

**Equivalents** Magma V2.30 H122 `Scheme(amb, f)`.

### <a name="val-cluster"></a>`cluster`

```sml
val cluster : 'a ambient * 'a point list -> 'a scheme
```

`cluster (amb, pts)` constructs the reduced 0-dimensional cluster subscheme supported on `pts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid point coordinates.

**Equivalents** Magma V2.30 H122 `Cluster`.

### <a name="val-ambientof"></a>`ambientOf`

```sml
val ambientOf : 'a scheme -> 'a ambient
```

`ambientOf x` returns the ambient space containing scheme `x`.

**Equivalents** Magma V2.30 H122 `AmbientSpace`.

### <a name="val-definingpolys"></a>`definingPolys`

```sml
val definingPolys : 'a scheme -> 'a MPoly.mpoly list
```

`definingPolys x` returns the defining polynomials of scheme `x`.

**Equivalents** Magma V2.30 H122 `DefiningEquations`.

### <a name="val-definingideal"></a>`definingIdeal`

```sml
val definingIdeal : 'a scheme -> 'a ideal
```

`definingIdeal x` returns the defining polynomial ideal of scheme `x`.

**Equivalents** Magma V2.30 H122 `DefiningIdeal`.

### <a name="val-saturatedideal"></a>`saturatedIdeal`

```sml
val saturatedIdeal : budget -> 'a scheme -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`saturatedIdeal bdg x` returns the defining ideal of `x` saturated with respect to the irrelevant ideal of `ambientOf x`.

**Equivalents** Magma V2.30 H122 `SaturatedIdeal`.

### <a name="val-isaffine"></a>`isAffine`

```sml
val isAffine : 'a scheme -> bool
```

`isAffine x` returns `true` iff `ambientOf x` is affine.

### <a name="val-isprojective"></a>`isProjective`

```sml
val isProjective : 'a scheme -> bool
```

`isProjective x` returns `true` iff `ambientOf x` is projective, weighted projective, or product-projective.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : budget -> 'a scheme -> bool
```

`isEmpty bdg x` tests whether `x` is the empty scheme.

**Equivalents** Magma V2.30 H122 `IsEmpty`.

### <a name="val-issubscheme"></a>`isSubscheme`

```sml
val isSubscheme : budget -> 'a scheme * 'a scheme -> bool
```

`isSubscheme bdg (x, y)` tests whether `x` is a closed subscheme of `y` in the same ambient space.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ambient spaces differ.

**Equivalents** Magma V2.30 H122 `subset`.

### <a name="val-equal"></a>`equal`

```sml
val equal : budget -> 'a scheme * 'a scheme -> bool
```

`equal bdg (x, y)` tests scheme-theoretic equality `x = y` in the same ambient space.

**Equivalents** Magma V2.30 H122 `eq`.

### <a name="val-ishypersurface"></a>`isHypersurface`

```sml
val isHypersurface : budget -> 'a scheme -> bool
```

`isHypersurface bdg x` tests whether `x` has pure codimension 1 defined by a single equation.

**Equivalents** Magma V2.30 H122 `IsHypersurface`.

### <a name="val-iscurve"></a>`isCurve`

```sml
val isCurve : budget -> 'a scheme -> bool
```

`isCurve bdg x` tests whether `x` has dimension 1.

**Equivalents** Magma V2.30 H122 `IsCurve`.

### <a name="val-issurface"></a>`isSurface`

```sml
val isSurface : budget -> 'a scheme -> bool
```

`isSurface bdg x` tests whether `x` has dimension 2.

## Dimension, degree, genus, and decomposition

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`dimension bdg x` computes the exact dimension of `x` (`~1` for the empty scheme).

**Equivalents** Magma V2.30 H122 `Dimension`.

### <a name="val-codimension"></a>`codimension`

```sml
val codimension : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`codimension bdg x` computes `ambientDim (ambientOf x) - dimension x`.

**Equivalents** Magma V2.30 H122 `Codimension`.

### <a name="val-degree"></a>`degree`

```sml
val degree : budget -> 'a scheme -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`degree bdg x` computes the projective or affine degree of `x` from its Hilbert polynomial.

**Equivalents** Magma V2.30 H122 `Degree`.

### <a name="val-arithmeticgenus"></a>`arithmeticGenus`

```sml
val arithmeticGenus : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`arithmeticGenus bdg x` computes `(-1)^(dim x) * (P_x(0) - 1)` from the Hilbert polynomial of projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not projective.

**Equivalents** Magma V2.30 H122 `ArithmeticGenus`.

### <a name="val-hilbertpolynomial"></a>`hilbertPolynomial`

```sml
val hilbertPolynomial : budget -> 'a scheme -> (RatPoly.t, 'a GroebnerCtx.poly list) MathError.decision
```

`hilbertPolynomial bdg x` computes the Hilbert polynomial of projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is affine.

**Equivalents** Magma V2.30 H122 `HilbertPolynomial`.

### <a name="val-hilbertseries"></a>`hilbertSeries`

```sml
val hilbertSeries :
    budget -> 'a scheme
    -> ({numerator : IntPoly.t, denominatorExp : int}, 'a GroebnerCtx.poly list) MathError.decision
```

`hilbertSeries bdg x` computes the graded Hilbert series `(numerator, denominatorExp)` of projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is affine.

**Equivalents** Magma V2.30 H122 `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertseries.numerator"></a>`numerator` | `IntPoly.t` |  |
| <a name="fld-hilbertseries.denominatorexp"></a>`denominatorExp` | `int` |  |

### <a name="val-isreduced"></a>`isReduced`

```sml
val isReduced :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool
```

`isReduced bdg factorUni x` tests whether the saturated defining ideal of `x` is radical.

**Equivalents** Magma V2.30 H122 `IsReduced`.

### <a name="val-reducedsubscheme"></a>`reducedSubscheme`

```sml
val reducedSubscheme :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
    -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`reducedSubscheme bdg factorUni x` computes the reduced subscheme `x_red` defined by `sqrt(I_x)`.

**Equivalents** Magma V2.30 H122 `ReducedSubscheme`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool
```

`isIrreducible bdg factorUni x` tests whether `x` has a single irreducible component.

**Equivalents** Magma V2.30 H122 `IsIrreducible`.

### <a name="val-isintegral"></a>`isIntegral`

```sml
val isIntegral :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool
```

`isIntegral bdg factorUni x` tests whether `x` is both reduced and irreducible.

**Equivalents** Magma V2.30 H122 `IsIntegral`.

### <a name="val-irreduciblecomponents"></a>`irreducibleComponents`

```sml
val irreducibleComponents :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
    -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
```

`irreducibleComponents bdg factorUni x` returns the reduced irreducible components of `x`.

**Equivalents** Magma V2.30 H122 `IrreducibleComponents`.

### <a name="val-primarycomponents"></a>`primaryComponents`

```sml
val primaryComponents :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
    -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
```

`primaryComponents bdg factorUni x` returns the primary (possibly non-reduced) components of `x`.

**Equivalents** Magma V2.30 H122 `PrimaryComponents`.

## Singularities, tangent spaces, and affine/projective transitions

### <a name="val-jacobianmatrix"></a>`jacobianMatrix`

```sml
val jacobianMatrix : 'a scheme -> 'a MPoly.mpoly MatCtx.mat
```

`jacobianMatrix x` computes the formal Jacobian matrix `(df_i / dx_j)` of `definingPolys x`.

**Equivalents** Magma V2.30 H122 `JacobianMatrix`.

### <a name="val-singularsubscheme"></a>`singularSubscheme`

```sml
val singularSubscheme : budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`singularSubscheme bdg x` computes the singular locus of `x` via Jacobian minors.

**Equivalents** Magma V2.30 H122 `SingularSubscheme`.

### <a name="val-isnonsingular"></a>`isNonsingular`

```sml
val isNonsingular : budget -> 'a scheme -> bool
```

`isNonsingular bdg x` tests whether `x` is smooth everywhere via the Jacobian criterion.

**Equivalents** Magma V2.30 H122 `IsNonsingular`.

### <a name="val-issingularat"></a>`isSingularAt`

```sml
val isSingularAt : budget -> 'a scheme * 'a point -> bool
```

`isSingularAt bdg (x, pt)` tests whether rational point `pt` is a singular point of `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` does not lie on `x`.

**Equivalents** Magma V2.30 H122 `IsSingular`.

### <a name="val-tangentspace"></a>`tangentSpace`

```sml
val tangentSpace : budget -> 'a scheme * 'a point -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`tangentSpace bdg (x, pt)` computes the Zariski tangent space of `x` at rational point `pt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` does not lie on `x`.

**Equivalents** Magma V2.30 H122 `TangentSpace`.

### <a name="val-affinepatch"></a>`affinePatch`

```sml
val affinePatch : 'a scheme * int -> 'a affine_patch_info
```

`affinePatch (x, idx)` dehomogenizes projective scheme `x` on the `idx`\-th standard affine coordinate patch.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is affine or `idx` is out of range.

**Equivalents** Magma V2.30 H122 `AffinePatch`.

### <a name="val-projectiveclosure"></a>`projectiveClosure`

```sml
val projectiveClosure : budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`projectiveClosure bdg x` computes the projective closure of affine scheme `x` inside `P^n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is already projective.

**Equivalents** Magma V2.30 H122 `ProjectiveClosure`.

## Set operations and blowups

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`intersection bdg (x, y)` computes the scheme-theoretic intersection `x cap y` via ideal sum.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ambient spaces differ.

**Equivalents** Magma V2.30 H122 `meet`, `Intersection`.

### <a name="val-union"></a>`union`

```sml
val union : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`union bdg (x, y)` computes the scheme-theoretic union `x cup y` via ideal intersection.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ambient spaces differ.

**Equivalents** Magma V2.30 H122 `join`, `Union`.

### <a name="val-difference"></a>`difference`

```sml
val difference : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`difference bdg (x, y)` computes the Zariski closure of `x \ y` via ideal saturation `(I_x : I_y^oo)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ambient spaces differ.

**Equivalents** Magma V2.30 H122 `Difference`.

### <a name="val-blowup"></a>`blowup`

```sml
val blowup : budget -> 'a scheme * 'a scheme -> ('a blowup_result, 'a GroebnerCtx.poly list) MathError.decision
```

`blowup bdg (x, center)` blows up scheme `x` along closed subscheme `center` via Rees-algebra elimination.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `center` is incompatible with `x`.

**Equivalents** Magma V2.30 H122 `Blowup`.

## Rational and geometric points

### <a name="val-ispointon"></a>`isPointOn`

```sml
val isPointOn : 'a scheme * 'a point -> bool
```

`isPointOn (x, pt)` tests whether coordinate vector `pt` satisfies all defining equations of `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `pt` has wrong length.

### <a name="val-rationalpoints"></a>`rationalPoints`

```sml
val rationalPoints :
    budget -> 'a RingCtx.finite_field_ctx -> 'a scheme
    -> ('a point list, 'a point list) MathError.decision
```

`rationalPoints bdg ffCtx x` enumerates `F_q`\-rational points of `x` up to `#maxPoints bdg`.

**Equivalents** Magma V2.30 H122 `RationalPoints`.

### <a name="val-pointsearch"></a>`pointSearch`

```sml
val pointSearch :
    budget -> {heightBound : IntInf.int} -> Rational.t scheme
    -> (Rational.t point list, Rational.t point list) MathError.decision
```

`pointSearch bdg {heightBound} x` searches for `Q`\-rational points on `x` of naive height `<= heightBound`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `heightBound < 1`.

**Equivalents** Magma V2.30 H122 `PointSearch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pointsearch.heightbound"></a>`heightBound` | `IntInf.int` |  |

### <a name="val-pointsoveralgebraicclosure"></a>`pointsOverAlgebraicClosure`

```sml
val pointsOverAlgebraicClosure :
    budget -> 'a AlgClosure.closure * 'a scheme
    -> ('a AlgClosure.closure * 'a alg_point list, 'a GroebnerCtx.poly list) MathError.decision
```

`pointsOverAlgebraicClosure bdg (ac, x)` finds all geometric points of 0-dimensional `x` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 H122 `PointsOverSplittingField`, `RationalPoints` over `FldAC`.

### <a name="val-rationalpointszerodim"></a>`rationalPointsZeroDim`

```sml
val rationalPointsZeroDim :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
    -> ('a point list, 'a GroebnerCtx.poly list) MathError.decision
```

`rationalPointsZeroDim bdg factorUni x` computes all `K`\-rational points of 0-dimensional scheme `x`.

**Equivalents** Magma V2.30 H122 `RationalPoints` (zero-dimensional).

---

<sub>Generated by runedoc from lib/math/scheme/scheme\_sig.sml; do not edit.</sub>
