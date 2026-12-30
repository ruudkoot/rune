# structure AffineAlg

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AffineAlg**

|  |  |
| --- | --- |
| Signature | [`AFFINE_ALG`](../sig/AFFINE_ALG.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/math/commalg/affine\_alg.sml](../../../../../lib/math/commalg/affine_alg.sml) |

## Synopsis

```sml
structure AffineAlg :> AFFINE_ALG
```

## Members

What each means is on [`AFFINE_ALG`](../sig/AFFINE_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/AFFINE_ALG.md#type-alg) | *a type of its own* |
| type | [`budget`](../sig/AFFINE_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBasisSize : int, maxDegree : int, maxMatrixCols : int, maxMatrixRows : int, maxNnz : int, maxSPolys : int, maxTerms : int}` |
| type | [`elt`](../sig/AFFINE_ALG.md#type-elt) | *a type of its own* |
| type | [`noether_norm`](../sig/AFFINE_ALG.md#type-noether_norm) | `{freeVars : int list, integralGenerators : 'a MPoly.mpoly list, inverseTransform : 'a MPoly.mpoly vector, transform : 'a MPoly.mpoly vector}` |
| val | [`add`](../sig/AFFINE_ALG.md#val-add) | `'a alg * 'a elt * 'a elt -> 'a elt` |
| val | [`algebraCtx`](../sig/AFFINE_ALG.md#val-algebractx) | `'a alg -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a elt * 'a elt -> 'a elt, compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, isFree : bool, isZero : 'a elt -> bool, name : string, neg : 'a elt -> 'a elt, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a elt -> 'a elt, sub : 'a elt * 'a elt -> 'a elt, toString : 'a elt -> string, zero : 'a elt}, mul : 'a elt * 'a elt -> 'a elt, oneOpt : 'a elt option}` |
| val | [`coordinates`](../sig/AFFINE_ALG.md#val-coordinates) | `'a alg * 'a elt -> 'a vector option` |
| val | [`definingBasis`](../sig/AFFINE_ALG.md#val-definingbasis) | `'a alg -> 'a GroebnerCtx.poly list` |
| val | [`dimension`](../sig/AFFINE_ALG.md#val-dimension) | `'a alg -> int` |
| val | [`equal`](../sig/AFFINE_ALG.md#val-equal) | `'a alg * 'a elt * 'a elt -> bool` |
| val | [`fromGroebnerBasis`](../sig/AFFINE_ALG.md#val-fromgroebnerbasis) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {order : GroebnerCtx.mono_order, spec : {vars : string vector}} * 'a GroebnerCtx.poly list -> 'a alg` |
| val | [`fromMPoly`](../sig/AFFINE_ALG.md#val-frommpoly) | `'a alg * 'a MPoly.mpoly -> 'a elt` |
| val | [`hom`](../sig/AFFINE_ALG.md#val-hom) | `'a alg * 'a alg * 'a elt vector -> {imageGensOpt : 'a elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a elt -> 'a elt option, codomainName : string, domainName : string, preimageOpt : ('a elt -> 'a elt option) option}}` |
| val | [`init`](../sig/AFFINE_ALG.md#val-init) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {order : GroebnerCtx.mono_order, spec : {vars : string vector}} * 'a MPoly.mpoly list -> ('a alg, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`invOpt`](../sig/AFFINE_ALG.md#val-invopt) | `budget -> 'a alg * 'a elt -> 'a elt option` |
| val | [`isFiniteDimensional`](../sig/AFFINE_ALG.md#val-isfinitedimensional) | `'a alg -> bool` |
| val | [`isZero`](../sig/AFFINE_ALG.md#val-iszero) | `'a alg * 'a elt -> bool` |
| val | [`kernel`](../sig/AFFINE_ALG.md#val-kernel) | `budget -> 'a alg * 'a alg * 'a elt vector -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`lift`](../sig/AFFINE_ALG.md#val-lift) | `'a elt -> 'a MPoly.mpoly` |
| val | [`minimalPolynomial`](../sig/AFFINE_ALG.md#val-minimalpolynomial) | `'a alg * 'a elt -> 'a vector option` |
| val | [`mul`](../sig/AFFINE_ALG.md#val-mul) | `'a alg * 'a elt * 'a elt -> 'a elt` |
| val | [`neg`](../sig/AFFINE_ALG.md#val-neg) | `'a alg * 'a elt -> 'a elt` |
| val | [`noetherNormalization`](../sig/AFFINE_ALG.md#val-noethernormalization) | `budget -> Random.gen * 'a alg -> ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`one`](../sig/AFFINE_ALG.md#val-one) | `'a alg -> 'a elt` |
| val | [`representationMatrix`](../sig/AFFINE_ALG.md#val-representationmatrix) | `'a alg * 'a elt -> 'a vector vector option` |
| val | [`ringCtx`](../sig/AFFINE_ALG.md#val-ringctx) | `'a alg -> {add : 'a elt * 'a elt -> 'a elt, characteristic : IntInf.int, compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, fromInt : IntInf.int -> 'a elt, invOpt : 'a elt -> 'a elt option, isCommutative : bool, isZero : 'a elt -> bool, mul : 'a elt * 'a elt -> 'a elt, name : string, neg : 'a elt -> 'a elt, one : 'a elt, sub : 'a elt * 'a elt -> 'a elt, toString : 'a elt -> string, zero : 'a elt}` |
| val | [`scale`](../sig/AFFINE_ALG.md#val-scale) | `'a alg * 'a * 'a elt -> 'a elt` |
| val | [`spec`](../sig/AFFINE_ALG.md#val-spec) | `'a alg -> {vars : string vector}` |
| val | [`sub`](../sig/AFFINE_ALG.md#val-sub) | `'a alg * 'a elt * 'a elt -> 'a elt` |
| val | [`toString`](../sig/AFFINE_ALG.md#val-tostring) | `'a alg * 'a elt -> string` |
| val | [`vectorSpaceBasis`](../sig/AFFINE_ALG.md#val-vectorspacebasis) | `'a alg -> 'a elt vector option` |
| val | [`zero`](../sig/AFFINE_ALG.md#val-zero) | `'a alg -> 'a elt` |

---

<sub>Generated by runedoc from lib/math/commalg/affine\_alg.sml; do not edit.</sub>
