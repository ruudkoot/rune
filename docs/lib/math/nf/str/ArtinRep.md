# structure ArtinRep

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ArtinRep**

|  |  |
| --- | --- |
| Signature | [`ARTIN_REP`](../sig/ARTIN_REP.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/math/nf/artin\_rep.sml](../../../../../lib/math/nf/artin_rep.sml) |

## Synopsis

```sml
structure ArtinRep :> ARTIN_REP
```

Tim Dokchitser's Artin representations (`H48`) over `Q` with exact
Dixon-Schneider character tables, [`GaloisFk`](../str/GaloisFk.md) Galois groups, [`LocalField`](../../padic/str/LocalField.md)
higher ramification filtrations, exact Artin and Swan conductors,
Dokchitser Frobenius identification, local Euler factors at unramified and
ramified primes, complex conjugation eigenvalues, global Artin root numbers,
and [`LSeries`](../../realinf/str/LSeries.md) bridges.

## Members

What each means is on [`ARTIN_REP`](../sig/ARTIN_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/ARTIN_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`field_ctx`](../sig/ARTIN_REP.md#type-field_ctx) | *a type of its own* |
| type | [`lseries_data`](../sig/ARTIN_REP.md#type-lseries_data) | `{conductor : IntInf.int, degree : int, eulerFactorAtPrime : int -> IntInf.int -> ComplexBall.t vector, gammaShifts : int list, isSelfDual : bool}` |
| type | [`ram_data`](../sig/ARTIN_REP.md#type-ram_data) | `{decompOrder : int, frobLift : Perm.t, inertiaOrder : int, prime : IntInf.int, ramSteps : (int * Perm.t list) list, wildInertiaOrder : int}` |
| type | [`t`](../sig/ARTIN_REP.md#type-t) | *a type of its own* |
| val | [`character`](../sig/ARTIN_REP.md#val-character) | `t -> ComplexBall.t vector` |
| val | [`classIndex`](../sig/ARTIN_REP.md#val-classindex) | `field_ctx * Perm.t -> int` |
| val | [`complexConjEigenvalues`](../sig/ARTIN_REP.md#val-complexconjeigenvalues) | `t -> {dimMinus : int, dimPlus : int}` |
| val | [`conductor`](../sig/ARTIN_REP.md#val-conductor) | `t -> IntInf.int` |
| val | [`conductorExponent`](../sig/ARTIN_REP.md#val-conductorexponent) | `t * IntInf.int -> int` |
| val | [`conjClasses`](../sig/ARTIN_REP.md#val-conjclasses) | `field_ctx -> {centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t} list` |
| val | [`context`](../sig/ARTIN_REP.md#val-context) | `t -> field_ctx` |
| val | [`cosetPermRep`](../sig/ARTIN_REP.md#val-cosetpermrep) | `field_ctx * PermGroup.t -> t` |
| val | [`decompose`](../sig/ARTIN_REP.md#val-decompose) | `t -> (t * int) list` |
| val | [`degree`](../sig/ARTIN_REP.md#val-degree) | `t -> int` |
| val | [`determinant`](../sig/ARTIN_REP.md#val-determinant) | `int -> t -> t` |
| val | [`directSum`](../sig/ARTIN_REP.md#val-directsum) | `t * t -> t` |
| val | [`dirichletCoeffs`](../sig/ARTIN_REP.md#val-dirichletcoeffs) | `int -> t * int -> ComplexBall.t vector` |
| val | [`dual`](../sig/ARTIN_REP.md#val-dual) | `t -> t` |
| val | [`eulerFactor`](../sig/ARTIN_REP.md#val-eulerfactor) | `int -> t * IntInf.int -> ComplexBall.t vector` |
| val | [`eulerFactorRatOpt`](../sig/ARTIN_REP.md#val-eulerfactorratopt) | `t * IntInf.int -> RatPoly.t option` |
| val | [`evalAt`](../sig/ARTIN_REP.md#val-evalat) | `t * Perm.t -> ComplexBall.t` |
| val | [`fieldPoly`](../sig/ARTIN_REP.md#val-fieldpoly) | `field_ctx -> IntPoly.t` |
| val | [`frobeniusClass`](../sig/ARTIN_REP.md#val-frobeniusclass) | `field_ctx * IntInf.int -> int` |
| val | [`frobeniusSchurIndicator`](../sig/ARTIN_REP.md#val-frobeniusschurindicator) | `t -> int` |
| val | [`fromDirichletChar`](../sig/ARTIN_REP.md#val-fromdirichletchar) | `budget -> int -> ZnStar.group * ZnStar.dchar -> t` |
| val | [`fromGaloisChar`](../sig/ARTIN_REP.md#val-fromgaloischar) | `field_ctx * ComplexBall.t vector -> t` |
| val | [`fromQuadraticField`](../sig/ARTIN_REP.md#val-fromquadraticfield) | `budget -> int -> IntInf.int -> t` |
| val | [`galoisFk`](../sig/ARTIN_REP.md#val-galoisfk) | `field_ctx -> GaloisFk.t` |
| val | [`galoisGroup`](../sig/ARTIN_REP.md#val-galoisgroup) | `field_ctx -> PermGroup.t` |
| val | [`induction`](../sig/ARTIN_REP.md#val-induction) | `budget -> field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> t` |
| val | [`initField`](../sig/ARTIN_REP.md#val-initfield) | `budget -> int -> IntPoly.t -> field_ctx` |
| val | [`innerProduct`](../sig/ARTIN_REP.md#val-innerproduct) | `int -> t * t -> ComplexBall.t` |
| val | [`irredReps`](../sig/ARTIN_REP.md#val-irredreps) | `field_ctx -> t list` |
| val | [`isIrreducible`](../sig/ARTIN_REP.md#val-isirreducible) | `t -> bool` |
| val | [`isSelfDual`](../sig/ARTIN_REP.md#val-isselfdual) | `t -> bool` |
| val | [`lSeriesData`](../sig/ARTIN_REP.md#val-lseriesdata) | `t -> lseries_data` |
| val | [`permRep`](../sig/ARTIN_REP.md#val-permrep) | `field_ctx -> t` |
| val | [`ramificationData`](../sig/ARTIN_REP.md#val-ramificationdata) | `field_ctx * IntInf.int -> ram_data` |
| val | [`ramifiedPrimes`](../sig/ARTIN_REP.md#val-ramifiedprimes) | `field_ctx -> IntInf.int list` |
| val | [`regularRep`](../sig/ARTIN_REP.md#val-regularrep) | `field_ctx -> t` |
| val | [`restriction`](../sig/ARTIN_REP.md#val-restriction) | `budget -> t * PermGroup.t -> {classes : {centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t} list, subgroup : PermGroup.t, values : ComplexBall.t vector}` |
| val | [`rootNumber`](../sig/ARTIN_REP.md#val-rootnumber) | `int -> t -> ComplexBall.t` |
| val | [`swanConductor`](../sig/ARTIN_REP.md#val-swanconductor) | `t * IntInf.int -> int` |
| val | [`tensorProduct`](../sig/ARTIN_REP.md#val-tensorproduct) | `t * t -> t` |
| val | [`toLSeriesSpec`](../sig/ARTIN_REP.md#val-tolseriesspec) | `int -> t -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`trivial`](../sig/ARTIN_REP.md#val-trivial) | `field_ctx -> t` |
| val | [`twist`](../sig/ARTIN_REP.md#val-twist) | `t * t -> t` |

---

<sub>Generated by runedoc from lib/math/nf/artin\_rep.sml; do not edit.</sub>
