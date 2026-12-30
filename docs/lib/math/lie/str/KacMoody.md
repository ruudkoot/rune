# structure KacMoody

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **KacMoody**

|  |  |
| --- | --- |
| Signature | [`KAC_MOODY`](../sig/KAC_MOODY.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/math/lie/kac\_moody.sml](../../../../../lib/math/lie/kac_moody.sml) |

## Synopsis

```sml
structure KacMoody :> KAC_MOODY where type cartan_t = Cartan.t and type 'k lie_alg = 'k LieAlg.t
```

Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite,
affine, and indefinite classification via exact symmetrizer and Sylvester
signature, Kac marks and dual Kac marks, real vs imaginary roots via Weyl
orbit descent to the fundamental chamber `K`, Peterson and Serre/Berman-Moody
exact root multiplicities with pure functional memoization (zero `ref`),
untwisted affine loop-central-derivation Lie algebras with invariant form,
and Weyl-Kac character truncation.

Uses Kac's generalized Cartan matrix convention `A_{ij} = <alpha_j, alpha_i^v>`
where `D * A` is symmetric, `A * a = 0` gives Kac marks `[a_0, ..., a_l]`,
and `a^v * A = 0` gives dual Kac marks `[a_0^v, ..., a_l^v]`.

## Members

What each means is on [`KAC_MOODY`](../sig/KAC_MOODY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`affine_elt`](../sig/KAC_MOODY.md#type-affine_elt) | `{centralCoeff : Rational.t, derivationCoeff : Rational.t, finitePart : (int * Rational.t vector) list}` |
| type | [`budget`](../sig/KAC_MOODY.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_t`](../sig/KAC_MOODY.md#type-cartan_t) | `Cartan.t` |
| datatype | [`km_kind`](../sig/KAC_MOODY.md#type-km_kind) | `FiniteType` &#124; `AffineType` &#124; `IndefiniteType` |
| type | [`km_root`](../sig/KAC_MOODY.md#type-km_root) | `{coords : IntInf.int vector, height : IntInf.int, isReal : bool, multiplicity : IntInf.int, normSquared : Rational.t}` |
| type | [`lie_alg`](../sig/KAC_MOODY.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`t`](../sig/KAC_MOODY.md#type-t) | *a type of its own* |
| type | [`weight_mult`](../sig/KAC_MOODY.md#type-weight_mult) | `{mult : IntInf.int, weight : IntInf.int vector}` |
| val | [`affineBracket`](../sig/KAC_MOODY.md#val-affinebracket) | `budget -> t * affine_elt * affine_elt -> affine_elt` |
| val | [`affineCentral`](../sig/KAC_MOODY.md#val-affinecentral) | `t -> affine_elt` |
| val | [`affineDerivation`](../sig/KAC_MOODY.md#val-affinederivation) | `t -> affine_elt` |
| val | [`affineFromFiniteName`](../sig/KAC_MOODY.md#val-affinefromfinitename) | `budget -> string -> t` |
| val | [`affineZero`](../sig/KAC_MOODY.md#val-affinezero) | `t -> affine_elt` |
| val | [`canonicalCentralOpt`](../sig/KAC_MOODY.md#val-canonicalcentralopt) | `t -> IntInf.int vector option` |
| val | [`dualKacLabelsOpt`](../sig/KAC_MOODY.md#val-dualkaclabelsopt) | `t -> IntInf.int vector option` |
| val | [`finiteSubalgebraOpt`](../sig/KAC_MOODY.md#val-finitesubalgebraopt) | `budget -> t -> Rational.t LieAlg.t option` |
| val | [`fromCartan`](../sig/KAC_MOODY.md#val-fromcartan) | `budget -> Cartan.t -> t` |
| val | [`fromGCM`](../sig/KAC_MOODY.md#val-fromgcm) | `budget -> IntMat.t -> t` |
| val | [`gcm`](../sig/KAC_MOODY.md#val-gcm) | `t -> IntMat.t` |
| val | [`imaginaryRootsUpToHeight`](../sig/KAC_MOODY.md#val-imaginaryrootsuptoheight) | `budget -> t * int -> (km_root list, km_root list) MathError.decision` |
| val | [`innerProduct`](../sig/KAC_MOODY.md#val-innerproduct) | `t * IntInf.int vector * IntInf.int vector -> Rational.t` |
| val | [`isImaginaryRoot`](../sig/KAC_MOODY.md#val-isimaginaryroot) | `budget -> t * IntInf.int vector -> bool` |
| val | [`isRealRoot`](../sig/KAC_MOODY.md#val-isrealroot) | `budget -> t * IntInf.int vector -> bool` |
| val | [`isSymmetrizable`](../sig/KAC_MOODY.md#val-issymmetrizable) | `t -> bool` |
| val | [`kacLabelsOpt`](../sig/KAC_MOODY.md#val-kaclabelsopt) | `t -> IntInf.int vector option` |
| val | [`kind`](../sig/KAC_MOODY.md#val-kind) | `t -> km_kind` |
| val | [`nullRootOpt`](../sig/KAC_MOODY.md#val-nullrootopt) | `t -> IntInf.int vector option` |
| val | [`positiveRootsUpToHeight`](../sig/KAC_MOODY.md#val-positiverootsuptoheight) | `budget -> t * int -> (km_root list, km_root list) MathError.decision` |
| val | [`rank`](../sig/KAC_MOODY.md#val-rank) | `t -> int` |
| val | [`realRootsUpToHeight`](../sig/KAC_MOODY.md#val-realrootsuptoheight) | `budget -> t * int -> (IntInf.int vector list, IntInf.int vector list) MathError.decision` |
| val | [`rootMultiplicity`](../sig/KAC_MOODY.md#val-rootmultiplicity) | `budget -> t * IntInf.int vector -> (IntInf.int, int) MathError.decision` |
| val | [`simpleReflection`](../sig/KAC_MOODY.md#val-simplereflection) | `t * int * IntInf.int vector -> IntInf.int vector` |
| val | [`symmetrizerOpt`](../sig/KAC_MOODY.md#val-symmetrizeropt) | `t -> IntInf.int vector option` |
| val | [`twistedAffine`](../sig/KAC_MOODY.md#val-twistedaffine) | `budget -> string * int -> t` |
| val | [`weylKacCharacter`](../sig/KAC_MOODY.md#val-weylkaccharacter) | `budget -> t * IntInf.int vector * int -> (weight_mult list, weight_mult list) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/lie/kac\_moody.sml; do not edit.</sub>
