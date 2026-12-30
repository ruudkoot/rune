# structure Scheme

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Scheme**

|  |  |
| --- | --- |
| Signature | [`SCHEME`](../sig/SCHEME.md) |
| Status | required |
| Members | 68 |
| Tests | not listed |
| Source | [lib/math/scheme/scheme.sml](../../../../../lib/math/scheme/scheme.sml) |

## Synopsis

```sml
structure Scheme :> SCHEME where type 'a ideal = 'a PolyIdeal.ideal
```

## Members

What each means is on [`SCHEME`](../sig/SCHEME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`affine_patch_info`](../sig/SCHEME.md#type-affine_patch_info) | `{affineAmbient : 'a ambient, patchIndex : int, patchScheme : 'a scheme}` |
| type | [`alg_point`](../sig/SCHEME.md#type-alg_point) | `'a AlgClosure.elt vector` |
| type | [`ambient`](../sig/SCHEME.md#type-ambient) | *a type of its own* |
| datatype | [`ambient_kind`](../sig/SCHEME.md#type-ambient_kind) | `Affine` &#124; `Projective` &#124; `WeightedProjective` &#124; `ProductProjective` |
| type | [`blowup_result`](../sig/SCHEME.md#type-blowup_result) | `{ambient : 'a ambient, blownUp : 'a scheme, center : 'a scheme, exceptionalDivisor : 'a scheme}` |
| type | [`budget`](../sig/SCHEME.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`ideal`](../sig/SCHEME.md#type-ideal) | `'a PolyIdeal.ideal` |
| type | [`point`](../sig/SCHEME.md#type-point) | `'a vector` |
| type | [`scheme`](../sig/SCHEME.md#type-scheme) | *a type of its own* |
| val | [`affinePatch`](../sig/SCHEME.md#val-affinepatch) | `'a scheme * int -> 'a affine_patch_info` |
| val | [`affineSpace`](../sig/SCHEME.md#val-affinespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a ambient` |
| val | [`ambientAsScheme`](../sig/SCHEME.md#val-ambientasscheme) | `'a ambient -> 'a scheme` |
| val | [`ambientDim`](../sig/SCHEME.md#val-ambientdim) | `'a ambient -> int` |
| val | [`ambientField`](../sig/SCHEME.md#val-ambientfield) | `'a ambient -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`ambientGradings`](../sig/SCHEME.md#val-ambientgradings) | `'a ambient -> int vector list` |
| val | [`ambientKind`](../sig/SCHEME.md#val-ambientkind) | `'a ambient -> ambient_kind` |
| val | [`ambientOf`](../sig/SCHEME.md#val-ambientof) | `'a scheme -> 'a ambient` |
| val | [`ambientRingSpec`](../sig/SCHEME.md#val-ambientringspec) | `'a ambient -> {vars : string vector}` |
| val | [`arithmeticGenus`](../sig/SCHEME.md#val-arithmeticgenus) | `budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`blowup`](../sig/SCHEME.md#val-blowup) | `budget -> 'a scheme * 'a scheme -> ('a blowup_result, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`cluster`](../sig/SCHEME.md#val-cluster) | `'a ambient * 'a vector list -> 'a scheme` |
| val | [`codimension`](../sig/SCHEME.md#val-codimension) | `budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`definingIdeal`](../sig/SCHEME.md#val-definingideal) | `'a scheme -> 'a PolyIdeal.ideal` |
| val | [`definingPolys`](../sig/SCHEME.md#val-definingpolys) | `'a scheme -> 'a MPoly.mpoly list` |
| val | [`degree`](../sig/SCHEME.md#val-degree) | `budget -> 'a scheme -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`difference`](../sig/SCHEME.md#val-difference) | `budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`dimension`](../sig/SCHEME.md#val-dimension) | `budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`emptyScheme`](../sig/SCHEME.md#val-emptyscheme) | `'a ambient -> 'a scheme` |
| val | [`equal`](../sig/SCHEME.md#val-equal) | `budget -> 'a scheme * 'a scheme -> bool` |
| val | [`fromIdeal`](../sig/SCHEME.md#val-fromideal) | `'a ambient * 'a PolyIdeal.ideal -> 'a scheme` |
| val | [`fromPolys`](../sig/SCHEME.md#val-frompolys) | `'a ambient * 'a MPoly.mpoly list -> 'a scheme` |
| val | [`hilbertPolynomial`](../sig/SCHEME.md#val-hilbertpolynomial) | `budget -> 'a scheme -> (RatPoly.t, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`hilbertSeries`](../sig/SCHEME.md#val-hilbertseries) | `budget -> 'a scheme -> ({denominatorExp : int, numerator : IntPoly.t}, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`hypersurface`](../sig/SCHEME.md#val-hypersurface) | `'a ambient * 'a MPoly.mpoly -> 'a scheme` |
| val | [`intersection`](../sig/SCHEME.md#val-intersection) | `budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`irreducibleComponents`](../sig/SCHEME.md#val-irreduciblecomponents) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isAffine`](../sig/SCHEME.md#val-isaffine) | `'a scheme -> bool` |
| val | [`isAffineAmbient`](../sig/SCHEME.md#val-isaffineambient) | `'a ambient -> bool` |
| val | [`isCurve`](../sig/SCHEME.md#val-iscurve) | `budget -> 'a scheme -> bool` |
| val | [`isEmpty`](../sig/SCHEME.md#val-isempty) | `budget -> 'a scheme -> bool` |
| val | [`isHypersurface`](../sig/SCHEME.md#val-ishypersurface) | `budget -> 'a scheme -> bool` |
| val | [`isIntegral`](../sig/SCHEME.md#val-isintegral) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> bool` |
| val | [`isIrreducible`](../sig/SCHEME.md#val-isirreducible) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> bool` |
| val | [`isNonsingular`](../sig/SCHEME.md#val-isnonsingular) | `budget -> 'a scheme -> bool` |
| val | [`isPointOn`](../sig/SCHEME.md#val-ispointon) | `'a scheme * 'a vector -> bool` |
| val | [`isProductProjective`](../sig/SCHEME.md#val-isproductprojective) | `'a ambient -> bool` |
| val | [`isProjective`](../sig/SCHEME.md#val-isprojective) | `'a scheme -> bool` |
| val | [`isProjectiveAmbient`](../sig/SCHEME.md#val-isprojectiveambient) | `'a ambient -> bool` |
| val | [`isReduced`](../sig/SCHEME.md#val-isreduced) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> bool` |
| val | [`isSingularAt`](../sig/SCHEME.md#val-issingularat) | `budget -> 'a scheme * 'a vector -> bool` |
| val | [`isSubscheme`](../sig/SCHEME.md#val-issubscheme) | `budget -> 'a scheme * 'a scheme -> bool` |
| val | [`isSurface`](../sig/SCHEME.md#val-issurface) | `budget -> 'a scheme -> bool` |
| val | [`isWeightedProjective`](../sig/SCHEME.md#val-isweightedprojective) | `'a ambient -> bool` |
| val | [`jacobianMatrix`](../sig/SCHEME.md#val-jacobianmatrix) | `'a scheme -> 'a MPoly.mpoly vector vector` |
| val | [`pointSearch`](../sig/SCHEME.md#val-pointsearch) | `budget -> {heightBound : IntInf.int} -> Rational.t scheme -> (Rational.t vector list, Rational.t vector list) MathError.decision` |
| val | [`pointsOverAlgebraicClosure`](../sig/SCHEME.md#val-pointsoveralgebraicclosure) | `budget -> 'a AlgClosure.closure * 'a scheme -> ('a AlgClosure.closure * 'a alg_point list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`primaryComponents`](../sig/SCHEME.md#val-primarycomponents) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`productProjectiveSpace`](../sig/SCHEME.md#val-productprojectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * int vector -> 'a ambient` |
| val | [`projectiveClosure`](../sig/SCHEME.md#val-projectiveclosure) | `budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`projectiveSpace`](../sig/SCHEME.md#val-projectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a ambient` |
| val | [`rationalPoints`](../sig/SCHEME.md#val-rationalpoints) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a scheme -> ('a vector list, 'a vector list) MathError.decision` |
| val | [`rationalPointsZeroDim`](../sig/SCHEME.md#val-rationalpointszerodim) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> ('a vector list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`reducedSubscheme`](../sig/SCHEME.md#val-reducedsubscheme) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`saturatedIdeal`](../sig/SCHEME.md#val-saturatedideal) | `budget -> 'a scheme -> ('a PolyIdeal.ideal, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`singularSubscheme`](../sig/SCHEME.md#val-singularsubscheme) | `budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`tangentSpace`](../sig/SCHEME.md#val-tangentspace) | `budget -> 'a scheme * 'a vector -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`union`](../sig/SCHEME.md#val-union) | `budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`weightedProjectiveSpace`](../sig/SCHEME.md#val-weightedprojectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * int vector -> 'a ambient` |

---

<sub>Generated by runedoc from lib/math/scheme/scheme.sml; do not edit.</sub>
