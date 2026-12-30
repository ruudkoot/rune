# structure RiemannSurf

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RiemannSurf**

|  |  |
| --- | --- |
| Signature | [`RIEMANN_SURF`](../sig/RIEMANN_SURF.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/math/scheme/riemann\_surf.sml](../../../../../lib/math/scheme/riemann_surf.sml) |

## Synopsis

```sml
structure RiemannSurf :> RIEMANN_SURF
```

## Members

What each means is on [`RIEMANN_SURF`](../sig/RIEMANN_SURF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`branch_point`](../sig/RIEMANN_SURF.md#type-branch_point) | `{isInfinite : bool, monodromy : Perm.t, ramificationIndices : int list, xCoord : ComplexBall.t}` |
| type | [`budget`](../sig/RIEMANN_SURF.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`endomorphism_ring`](../sig/RIEMANN_SURF.md#type-endomorphism_ring) | `{homologyReps : IntMat.t list, isCommutative : bool, rank : int, rosatiMatrix : IntMat.t, tangentReps : BallLinAlg.complex_mat list}` |
| type | [`homology_basis`](../sig/RIEMANN_SURF.md#type-homology_basis) | `{basePoint : ComplexBall.t, cycleWordA : int list vector, cycleWordB : int list vector, genus : int, symplecticMatrix : IntMat.t}` |
| type | [`period_matrices`](../sig/RIEMANN_SURF.md#type-period_matrices) | `{bigPeriod : BallLinAlg.complex_mat, omega1 : BallLinAlg.complex_mat, omega2 : BallLinAlg.complex_mat, rigor : MathError.rigor, smallPeriod : BallLinAlg.complex_mat}` |
| type | [`riemann_surf`](../sig/RIEMANN_SURF.md#type-riemann_surf) | *a type of its own* |
| type | [`rs_divisor`](../sig/RIEMANN_SURF.md#type-rs_divisor) | `(rs_point * int) list` |
| type | [`rs_point`](../sig/RIEMANN_SURF.md#type-rs_point) | *a type of its own* |
| val | [`abelJacobi`](../sig/RIEMANN_SURF.md#val-abeljacobi) | `riemann_surf * rs_point * rs_point -> ComplexBall.t vector` |
| val | [`abelJacobiDivisor`](../sig/RIEMANN_SURF.md#val-abeljacobidivisor) | `riemann_surf * rs_divisor -> ComplexBall.t vector` |
| val | [`basePoint`](../sig/RIEMANN_SURF.md#val-basepoint) | `riemann_surf -> ComplexBall.t` |
| val | [`bigPeriodMatrix`](../sig/RIEMANN_SURF.md#val-bigperiodmatrix) | `riemann_surf -> BallLinAlg.complex_mat` |
| val | [`branchPoints`](../sig/RIEMANN_SURF.md#val-branchpoints) | `riemann_surf -> branch_point list` |
| val | [`degree`](../sig/RIEMANN_SURF.md#val-degree) | `riemann_surf -> int` |
| val | [`endomorphismRing`](../sig/RIEMANN_SURF.md#val-endomorphismring) | `budget -> riemann_surf -> endomorphism_ring` |
| val | [`fromComplexBallPoly`](../sig/RIEMANN_SURF.md#val-fromcomplexballpoly) | `budget -> {poly : ComplexBall.t MPoly.mpoly, prec : int, xVar : int, yVar : int} -> riemann_surf` |
| val | [`fromHyperelliptic`](../sig/RIEMANN_SURF.md#val-fromhyperelliptic) | `budget -> {poly : RatPoly.t, prec : int} -> riemann_surf` |
| val | [`fromIntPoly`](../sig/RIEMANN_SURF.md#val-fromintpoly) | `budget -> {poly : IntInf.int MPoly.mpoly, prec : int, xVar : int, yVar : int} -> riemann_surf` |
| val | [`fromRatPoly`](../sig/RIEMANN_SURF.md#val-fromratpoly) | `budget -> {poly : Rational.t MPoly.mpoly, prec : int, xVar : int, yVar : int} -> riemann_surf` |
| val | [`genus`](../sig/RIEMANN_SURF.md#val-genus) | `riemann_surf -> int` |
| val | [`homologyBasis`](../sig/RIEMANN_SURF.md#val-homologybasis) | `riemann_surf -> homology_basis` |
| val | [`infiniteMonodromy`](../sig/RIEMANN_SURF.md#val-infinitemonodromy) | `riemann_surf -> Perm.t` |
| val | [`isIsogenous`](../sig/RIEMANN_SURF.md#val-isisogenous) | `budget -> riemann_surf * riemann_surf -> IntMat.t option` |
| val | [`isIsomorphic`](../sig/RIEMANN_SURF.md#val-isisomorphic) | `budget -> riemann_surf * riemann_surf -> IntMat.t option` |
| val | [`monodromyRepresentation`](../sig/RIEMANN_SURF.md#val-monodromyrepresentation) | `riemann_surf -> Perm.t list` |
| val | [`periodMatrices`](../sig/RIEMANN_SURF.md#val-periodmatrices) | `riemann_surf -> period_matrices` |
| val | [`pointCoords`](../sig/RIEMANN_SURF.md#val-pointcoords) | `rs_point -> ComplexBall.t * ComplexBall.t` |
| val | [`pointsOver`](../sig/RIEMANN_SURF.md#val-pointsover) | `riemann_surf * ComplexBall.t -> rs_point list` |
| val | [`precision`](../sig/RIEMANN_SURF.md#val-precision) | `riemann_surf -> int` |
| val | [`reduceModuloPeriodLattice`](../sig/RIEMANN_SURF.md#val-reducemoduloperiodlattice) | `riemann_surf * ComplexBall.t vector -> ComplexBall.t vector` |
| val | [`rosatiInvolution`](../sig/RIEMANN_SURF.md#val-rosatiinvolution) | `endomorphism_ring * IntMat.t -> IntMat.t` |
| val | [`sheetValuesAtBase`](../sig/RIEMANN_SURF.md#val-sheetvaluesatbase) | `riemann_surf -> ComplexBall.t vector` |
| val | [`smallPeriodMatrix`](../sig/RIEMANN_SURF.md#val-smallperiodmatrix) | `riemann_surf -> BallLinAlg.complex_mat` |
| val | [`verifyRiemannRelations`](../sig/RIEMANN_SURF.md#val-verifyriemannrelations) | `riemann_surf -> {isImPositiveDefinite : RealBall.tri, isSymmetric : RealBall.tri}` |
| val | [`verifySymplecticBasis`](../sig/RIEMANN_SURF.md#val-verifysymplecticbasis) | `homology_basis -> bool` |

---

<sub>Generated by runedoc from lib/math/scheme/riemann\_surf.sml; do not edit.</sub>
