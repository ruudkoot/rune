# structure MagmaArtRep

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaArtRep**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ART_REP`](../sig/MAGMA_ART_REP.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../../lib/compat/magma/fields/magma_art_rep.sml) |

## Synopsis

```sml
structure MagmaArtRep :> MAGMA_ART_REP where type field_ctx = ArtinRep.field_ctx and type rep = ArtinRep.t
```

Magma V2.30 typed compatibility facades for Artin Representations (`H48`)
and Modules over Dedekind Domains (`H61`).

## Members

What each means is on [`MAGMA_ART_REP`](../sig/MAGMA_ART_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_ART_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`field_ctx`](../sig/MAGMA_ART_REP.md#type-field_ctx) | `ArtinRep.field_ctx` |
| type | [`lseries_data`](../sig/MAGMA_ART_REP.md#type-lseries_data) | `{conductor : IntInf.int, degree : int, eulerFactorAtPrime : int -> IntInf.int -> ComplexBall.t vector, gammaShifts : int list, isSelfDual : bool}` |
| type | [`ram_data`](../sig/MAGMA_ART_REP.md#type-ram_data) | `{decompOrder : int, frobLift : Perm.t, inertiaOrder : int, prime : IntInf.int, ramSteps : (int * Perm.t list) list, wildInertiaOrder : int}` |
| type | [`rep`](../sig/MAGMA_ART_REP.md#type-rep) | `ArtinRep.t` |
| val | [`ArtinRepresentations`](../sig/MAGMA_ART_REP.md#val-artinrepresentations) | `budget -> int -> IntPoly.t -> ArtinRep.field_ctx * ArtinRep.t list` |
| val | [`Character`](../sig/MAGMA_ART_REP.md#val-character) | `ArtinRep.t -> ComplexBall.t vector` |
| val | [`Conductor`](../sig/MAGMA_ART_REP.md#val-conductor) | `ArtinRep.t -> IntInf.int` |
| val | [`ConductorExponent`](../sig/MAGMA_ART_REP.md#val-conductorexponent) | `ArtinRep.t * IntInf.int -> int` |
| val | [`Decompose`](../sig/MAGMA_ART_REP.md#val-decompose) | `ArtinRep.t -> (ArtinRep.t * int) list` |
| val | [`Degree`](../sig/MAGMA_ART_REP.md#val-degree) | `ArtinRep.t -> int` |
| val | [`Determinant`](../sig/MAGMA_ART_REP.md#val-determinant) | `int -> ArtinRep.t -> ArtinRep.t` |
| val | [`DirectSum`](../sig/MAGMA_ART_REP.md#val-directsum) | `ArtinRep.t * ArtinRep.t -> ArtinRep.t` |
| val | [`DirichletRepresentation`](../sig/MAGMA_ART_REP.md#val-dirichletrepresentation) | `budget -> int -> ZnStar.group * ZnStar.dchar -> ArtinRep.t` |
| val | [`Dual`](../sig/MAGMA_ART_REP.md#val-dual) | `ArtinRep.t -> ArtinRep.t` |
| val | [`EulerFactor`](../sig/MAGMA_ART_REP.md#val-eulerfactor) | `int -> ArtinRep.t * IntInf.int -> ComplexBall.t vector` |
| val | [`EulerFactorRational`](../sig/MAGMA_ART_REP.md#val-eulerfactorrational) | `ArtinRep.t * IntInf.int -> RatPoly.t option` |
| val | [`FrobeniusElement`](../sig/MAGMA_ART_REP.md#val-frobeniuselement) | `ArtinRep.field_ctx * IntInf.int -> int` |
| val | [`FromGaloisChar`](../sig/MAGMA_ART_REP.md#val-fromgaloischar) | `ArtinRep.field_ctx * ComplexBall.t vector -> ArtinRep.t` |
| val | [`GammaFactors`](../sig/MAGMA_ART_REP.md#val-gammafactors) | `ArtinRep.t -> {dimMinus : int, dimPlus : int}` |
| val | [`Indicator`](../sig/MAGMA_ART_REP.md#val-indicator) | `ArtinRep.t -> int` |
| val | [`Induction`](../sig/MAGMA_ART_REP.md#val-induction) | `budget -> ArtinRep.field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> ArtinRep.t` |
| val | [`IsSelfDual`](../sig/MAGMA_ART_REP.md#val-isselfdual) | `ArtinRep.t -> bool` |
| val | [`LSeries`](../sig/MAGMA_ART_REP.md#val-lseries) | `int -> ArtinRep.t -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`LSeriesData`](../sig/MAGMA_ART_REP.md#val-lseriesdata) | `ArtinRep.t -> lseries_data` |
| val | [`PermutationRepresentation`](../sig/MAGMA_ART_REP.md#val-permutationrepresentation) | `ArtinRep.field_ctx -> ArtinRep.t` |
| val | [`QuadraticRepresentation`](../sig/MAGMA_ART_REP.md#val-quadraticrepresentation) | `budget -> int -> IntInf.int -> ArtinRep.t` |
| val | [`RamificationData`](../sig/MAGMA_ART_REP.md#val-ramificationdata) | `ArtinRep.field_ctx * IntInf.int -> ram_data` |
| val | [`RegularRepresentation`](../sig/MAGMA_ART_REP.md#val-regularrepresentation) | `ArtinRep.field_ctx -> ArtinRep.t` |
| val | [`Restriction`](../sig/MAGMA_ART_REP.md#val-restriction) | `budget -> ArtinRep.t * PermGroup.t -> {classes : {centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t} list, subgroup : PermGroup.t, values : ComplexBall.t vector}` |
| val | [`RootNumber`](../sig/MAGMA_ART_REP.md#val-rootnumber) | `int -> ArtinRep.t -> ComplexBall.t` |
| val | [`SwanConductor`](../sig/MAGMA_ART_REP.md#val-swanconductor) | `ArtinRep.t * IntInf.int -> int` |
| val | [`TensorProduct`](../sig/MAGMA_ART_REP.md#val-tensorproduct) | `ArtinRep.t * ArtinRep.t -> ArtinRep.t` |
| val | [`TrivialRepresentation`](../sig/MAGMA_ART_REP.md#val-trivialrepresentation) | `ArtinRep.field_ctx -> ArtinRep.t` |
| val | [`Twist`](../sig/MAGMA_ART_REP.md#val-twist) | `ArtinRep.t * ArtinRep.t -> ArtinRep.t` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_art\_rep.sml; do not edit.</sub>
