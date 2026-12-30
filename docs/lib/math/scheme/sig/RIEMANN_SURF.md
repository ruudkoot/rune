# signature RIEMANN_SURF

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **RIEMANN_SURF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/riemann\_surf\_sig.sml](../../../../../lib/math/scheme/riemann_surf_sig.sml) |

## Synopsis

```sml
signature RIEMANN_SURF
structure RiemannSurf :> RIEMANN_SURF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RiemannSurf`](../str/RiemannSurf.md) |  | [lib/math/scheme/riemann\_surf.sml](../../../../../lib/math/scheme/riemann_surf.sml) |

Certified numerical Riemann surfaces over [`ComplexBall`](../../realinf/str/ComplexBall.md) and [`RealBall`](../../realinf/str/RealBall.md):
monodromy, Tretkoff-Tretkoff homology, period matrices, and Abel-Jacobi.

Follows Christian Neurohr's certified algorithm: branch points and monodromy
permutations of `f(x, y) = 0`, Tretkoff-Tretkoff canonical symplectic
homology basis, certified integration of holomorphic differentials to big
and small period matrices, Abel-Jacobi maps, and numerical endomorphism
rings with Rosati involution via [`Lattice.linDep`](../../linalg/sig/LATTICE.md#val-lindep).

**Equivalents** Magma V2.30 H127 `RiemannSurface`, `BranchPoints`,
`MonodromyRepresentation`, `HomologyBasis`, `BigPeriodMatrix`,
`SmallPeriodMatrix`, `AbelJacobi`, `EndomorphismRepresentation`,
`RosatiInvolution`, `IsIsogenous`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Branch points, monodromy, and Tretkoff-Tretkoff homology](#branch-points-monodromy-and-tretkoff-tretkoff-homology) &middot;
[Period matrices, Abel-Jacobi map, and endomorphism ring](#period-matrices-abel-jacobi-map-and-endomorphism-ring)

## Interface

<pre>
signature RIEMANN_SURF =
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
  type <a href="#type-riemann_surf">riemann_surf</a>
  type <a href="#type-rs_point">rs_point</a>
  type <a href="#type-rs_divisor">rs_divisor</a> = (rs_point * int) list
  type <a href="#type-branch_point">branch_point</a> = {
    <a href="#fld-branch_point.xcoord">xCoord</a> : ComplexBall.t,
    <a href="#fld-branch_point.isinfinite">isInfinite</a> : bool,
    <a href="#fld-branch_point.monodromy">monodromy</a> : Perm.t,
    <a href="#fld-branch_point.ramificationindices">ramificationIndices</a> : int list
  }
  type <a href="#type-homology_basis">homology_basis</a> = {
    <a href="#fld-homology_basis.genus">genus</a> : int,
    <a href="#fld-homology_basis.symplecticmatrix">symplecticMatrix</a> : IntMat.t,
    <a href="#fld-homology_basis.cycleworda">cycleWordA</a> : int list vector,
    <a href="#fld-homology_basis.cyclewordb">cycleWordB</a> : int list vector,
    <a href="#fld-homology_basis.basepoint">basePoint</a> : ComplexBall.t
  }
  type <a href="#type-period_matrices">period_matrices</a> = {
    <a href="#fld-period_matrices.bigperiod">bigPeriod</a> : BallLinAlg.complex_mat,
    <a href="#fld-period_matrices.smallperiod">smallPeriod</a> : BallLinAlg.complex_mat,
    <a href="#fld-period_matrices.omega1">omega1</a> : BallLinAlg.complex_mat,
    <a href="#fld-period_matrices.omega2">omega2</a> : BallLinAlg.complex_mat,
    <a href="#fld-period_matrices.rigor">rigor</a> : MathError.rigor
  }
  type <a href="#type-endomorphism_ring">endomorphism_ring</a> = {
    <a href="#fld-endomorphism_ring.rank">rank</a> : int,
    <a href="#fld-endomorphism_ring.tangentreps">tangentReps</a> : BallLinAlg.complex_mat list,
    <a href="#fld-endomorphism_ring.homologyreps">homologyReps</a> : IntMat.t list,
    <a href="#fld-endomorphism_ring.rosatimatrix">rosatiMatrix</a> : IntMat.t,
    <a href="#fld-endomorphism_ring.iscommutative">isCommutative</a> : bool
  }
  val <a href="#val-fromratpoly">fromRatPoly</a> :
      budget -&gt; {<a href="#fld-fromratpoly.poly">poly</a> : Rational.t MPoly.mpoly, <a href="#fld-fromratpoly.xvar">xVar</a> : int, <a href="#fld-fromratpoly.yvar">yVar</a> : int, <a href="#fld-fromratpoly.prec">prec</a> : int} -&gt; riemann_surf
  val <a href="#val-fromintpoly">fromIntPoly</a> :
      budget -&gt; {<a href="#fld-fromintpoly.poly">poly</a> : IntInf.int MPoly.mpoly, <a href="#fld-fromintpoly.xvar">xVar</a> : int, <a href="#fld-fromintpoly.yvar">yVar</a> : int, <a href="#fld-fromintpoly.prec">prec</a> : int} -&gt; riemann_surf
  val <a href="#val-fromcomplexballpoly">fromComplexBallPoly</a> :
      budget -&gt; {<a href="#fld-fromcomplexballpoly.poly">poly</a> : ComplexBall.t MPoly.mpoly, <a href="#fld-fromcomplexballpoly.xvar">xVar</a> : int, <a href="#fld-fromcomplexballpoly.yvar">yVar</a> : int, <a href="#fld-fromcomplexballpoly.prec">prec</a> : int} -&gt; riemann_surf
  val <a href="#val-fromhyperelliptic">fromHyperelliptic</a> : budget -&gt; {<a href="#fld-fromhyperelliptic.poly">poly</a> : RatPoly.t, <a href="#fld-fromhyperelliptic.prec">prec</a> : int} -&gt; riemann_surf
  val <a href="#val-precision">precision</a> : riemann_surf -&gt; int
  val <a href="#val-genus">genus</a> : riemann_surf -&gt; int
  val <a href="#val-degree">degree</a> : riemann_surf -&gt; int
  val <a href="#val-basepoint">basePoint</a> : riemann_surf -&gt; ComplexBall.t
  val <a href="#val-sheetvaluesatbase">sheetValuesAtBase</a> : riemann_surf -&gt; ComplexBall.t vector
  val <a href="#val-branchpoints">branchPoints</a> : riemann_surf -&gt; branch_point list
  val <a href="#val-monodromyrepresentation">monodromyRepresentation</a> : riemann_surf -&gt; Perm.t list
  val <a href="#val-infinitemonodromy">infiniteMonodromy</a> : riemann_surf -&gt; Perm.t
  val <a href="#val-homologybasis">homologyBasis</a> : riemann_surf -&gt; homology_basis
  val <a href="#val-verifysymplecticbasis">verifySymplecticBasis</a> : homology_basis -&gt; bool
  val <a href="#val-periodmatrices">periodMatrices</a> : riemann_surf -&gt; period_matrices
  val <a href="#val-bigperiodmatrix">bigPeriodMatrix</a> : riemann_surf -&gt; BallLinAlg.complex_mat
  val <a href="#val-smallperiodmatrix">smallPeriodMatrix</a> : riemann_surf -&gt; BallLinAlg.complex_mat
  val <a href="#val-verifyriemannrelations">verifyRiemannRelations</a> :
      riemann_surf -&gt; {<a href="#fld-verifyriemannrelations.issymmetric">isSymmetric</a> : RealBall.tri, <a href="#fld-verifyriemannrelations.isimpositivedefinite">isImPositiveDefinite</a> : RealBall.tri}
  val <a href="#val-pointsover">pointsOver</a> : riemann_surf * ComplexBall.t -&gt; rs_point list
  val <a href="#val-pointcoords">pointCoords</a> : rs_point -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-abeljacobi">abelJacobi</a> : riemann_surf * rs_point * rs_point -&gt; ComplexBall.t vector
  val <a href="#val-abeljacobidivisor">abelJacobiDivisor</a> : riemann_surf * rs_divisor -&gt; ComplexBall.t vector
  val <a href="#val-reducemoduloperiodlattice">reduceModuloPeriodLattice</a> : riemann_surf * ComplexBall.t vector -&gt; ComplexBall.t vector
  val <a href="#val-endomorphismring">endomorphismRing</a> : budget -&gt; riemann_surf -&gt; endomorphism_ring
  val <a href="#val-rosatiinvolution">rosatiInvolution</a> : endomorphism_ring * IntMat.t -&gt; IntMat.t
  val <a href="#val-isisogenous">isIsogenous</a> : budget -&gt; riemann_surf * riemann_surf -&gt; IntMat.t option
  val <a href="#val-isisomorphic">isIsomorphic</a> : budget -&gt; riemann_surf * riemann_surf -&gt; IntMat.t option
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

### <a name="type-riemann_surf"></a>`riemann_surf`

```sml
type riemann_surf
```

Immutable certified numerical Riemann surface for `f(x, y) = 0` at fixed bit precision.

### <a name="type-rs_point"></a>`rs_point`

```sml
type rs_point
```

Certified point `(x, y)` on a Riemann surface together with sheet/branch data.

### <a name="type-rs_divisor"></a>`rs_divisor`

```sml
type rs_divisor = (rs_point * int) list
```

Formal divisor `sum n_i * P_i` of points on a Riemann surface.

### <a name="type-branch_point"></a>`branch_point`

```sml
type branch_point = {
  xCoord : ComplexBall.t,
  isInfinite : bool,
  monodromy : Perm.t,
  ramificationIndices : int list
}
```

Certified finite or infinite branch point paired with its local monodromy permutation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-branch_point.xcoord"></a>`xCoord` | `ComplexBall.t` | Certified `x`\-coordinate enclosure (indeterminate when `isInfinite`). |
| <a name="fld-branch_point.isinfinite"></a>`isInfinite` | `bool` | `true` iff this branch point lies above `x = oo`. |
| <a name="fld-branch_point.monodromy"></a>`monodromy` | `Perm.t` | Right-action monodromy permutation of the `deg_y(f)` sheets. |
| <a name="fld-branch_point.ramificationindices"></a>`ramificationIndices` | `int list` | Cycle lengths `>= 1` of `monodromy`. |

### <a name="type-homology_basis"></a>`homology_basis`

```sml
type homology_basis = {
  genus : int,
  symplecticMatrix : IntMat.t,
  cycleWordA : int list vector,
  cycleWordB : int list vector,
  basePoint : ComplexBall.t
}
```

Tretkoff-Tretkoff canonical symplectic homology basis `A_1..A_g, B_1..B_g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-homology_basis.genus"></a>`genus` | `int` | Topological genus `g` of the Riemann surface. |
| <a name="fld-homology_basis.symplecticmatrix"></a>`symplecticMatrix` | `IntMat.t` | `2g x 2g` intersection matrix `J = [[0, I], [-I, 0]]`. |
| <a name="fld-homology_basis.cycleworda"></a>`cycleWordA` | `int list vector` | Path edge words defining the `g` canonical `A`\-cycles. |
| <a name="fld-homology_basis.cyclewordb"></a>`cycleWordB` | `int list vector` | Path edge words defining the `g` canonical `B`\-cycles. |
| <a name="fld-homology_basis.basepoint"></a>`basePoint` | `ComplexBall.t` | Nonsingular base point `x_0` of the spanning tree. |

### <a name="type-period_matrices"></a>`period_matrices`

```sml
type period_matrices = {
  bigPeriod : BallLinAlg.complex_mat,
  smallPeriod : BallLinAlg.complex_mat,
  omega1 : BallLinAlg.complex_mat,
  omega2 : BallLinAlg.complex_mat,
  rigor : MathError.rigor
}
```

Certified big period matrix `Omega = (Omega_1 | Omega_2)` and Siegel matrix `tau = Omega_1^-1 * Omega_2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-period_matrices.bigperiod"></a>`bigPeriod` | `BallLinAlg.complex_mat` | `g x 2g` big period matrix `(Omega_1 \| Omega_2)`. |
| <a name="fld-period_matrices.smallperiod"></a>`smallPeriod` | `BallLinAlg.complex_mat` | `g x g` symmetric Siegel period matrix `tau` (`Im(tau) > 0`). |
| <a name="fld-period_matrices.omega1"></a>`omega1` | `BallLinAlg.complex_mat` | Left `g x g` block integrated over `A`\-cycles. |
| <a name="fld-period_matrices.omega2"></a>`omega2` | `BallLinAlg.complex_mat` | Right `g x g` block integrated over `B`\-cycles. |
| <a name="fld-period_matrices.rigor"></a>`rigor` | `MathError.rigor` | Rigor tag (`Certified` when all quadrature error bounds hold). |

### <a name="type-endomorphism_ring"></a>`endomorphism_ring`

```sml
type endomorphism_ring = {
  rank : int,
  tangentReps : BallLinAlg.complex_mat list,
  homologyReps : IntMat.t list,
  rosatiMatrix : IntMat.t,
  isCommutative : bool
}
```

Numerical endomorphism ring `End(J(X))` recovered from periods via [`Lattice.linDep`](../../linalg/sig/LATTICE.md#val-lindep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-endomorphism_ring.rank"></a>`rank` | `int` | `Z`\-rank of `End(J(X))`. |
| <a name="fld-endomorphism_ring.tangentreps"></a>`tangentReps` | `BallLinAlg.complex_mat list` | Analytic `g x g` tangent-space matrices `A` (`A * Omega = Omega * M`). |
| <a name="fld-endomorphism_ring.homologyreps"></a>`homologyReps` | `IntMat.t list` | Symplectic `2g x 2g` integer homology matrices `M`. |
| <a name="fld-endomorphism_ring.rosatimatrix"></a>`rosatiMatrix` | `IntMat.t` | Gram matrix of the positive-definite Rosati trace form. |
| <a name="fld-endomorphism_ring.iscommutative"></a>`isCommutative` | `bool` | `true` iff all generators pairwise commute. |

## Construction and inspection

### <a name="val-fromratpoly"></a>`fromRatPoly`

```sml
val fromRatPoly :
    budget -> {poly : Rational.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf
```

`fromRatPoly bdg {poly, xVar, yVar, prec}` builds the certified Riemann surface of `poly(x, y) = 0` over `Q` at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Singular`, `Precision`, or `Budget`.

**Equivalents** Magma V2.30 H127 `RiemannSurface`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromratpoly.poly"></a>`poly` | `Rational.t MPoly.mpoly` |  |
| <a name="fld-fromratpoly.xvar"></a>`xVar` | `int` |  |
| <a name="fld-fromratpoly.yvar"></a>`yVar` | `int` |  |
| <a name="fld-fromratpoly.prec"></a>`prec` | `int` |  |

### <a name="val-fromintpoly"></a>`fromIntPoly`

```sml
val fromIntPoly :
    budget -> {poly : IntInf.int MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf
```

`fromIntPoly bdg {poly, xVar, yVar, prec}` builds the certified Riemann surface of integer plane curve `poly(x, y) = 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Singular`, `Precision`, or `Budget`.

**Equivalents** Magma V2.30 H127 `RiemannSurface`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromintpoly.poly"></a>`poly` | `IntInf.int MPoly.mpoly` |  |
| <a name="fld-fromintpoly.xvar"></a>`xVar` | `int` |  |
| <a name="fld-fromintpoly.yvar"></a>`yVar` | `int` |  |
| <a name="fld-fromintpoly.prec"></a>`prec` | `int` |  |

### <a name="val-fromcomplexballpoly"></a>`fromComplexBallPoly`

```sml
val fromComplexBallPoly :
    budget -> {poly : ComplexBall.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf
```

`fromComplexBallPoly bdg {poly, xVar, yVar, prec}` builds a Riemann surface directly from complex ball coefficients.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Singular`, `Precision`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcomplexballpoly.poly"></a>`poly` | `ComplexBall.t MPoly.mpoly` |  |
| <a name="fld-fromcomplexballpoly.xvar"></a>`xVar` | `int` |  |
| <a name="fld-fromcomplexballpoly.yvar"></a>`yVar` | `int` |  |
| <a name="fld-fromcomplexballpoly.prec"></a>`prec` | `int` |  |

### <a name="val-fromhyperelliptic"></a>`fromHyperelliptic`

```sml
val fromHyperelliptic : budget -> {poly : RatPoly.t, prec : int} -> riemann_surf
```

`fromHyperelliptic bdg {poly, prec}` builds the certified Riemann surface of `y^2 = poly(x)` at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` has repeated roots or degree `< 3`, or `Budget`.

**Equivalents** Magma V2.30 H127 `RiemannSurface` (hyperelliptic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhyperelliptic.poly"></a>`poly` | `RatPoly.t` |  |
| <a name="fld-fromhyperelliptic.prec"></a>`prec` | `int` |  |

### <a name="val-precision"></a>`precision`

```sml
val precision : riemann_surf -> int
```

`precision rs` returns the certified working bit precision of `rs`.

**Equivalents** Magma V2.30 H127 `Precision`.

### <a name="val-genus"></a>`genus`

```sml
val genus : riemann_surf -> int
```

`genus rs` returns the exact genus `g` of `rs` computed via Riemann-Hurwitz from monodromy.

**Equivalents** Magma V2.30 H127 `Genus`.

### <a name="val-degree"></a>`degree`

```sml
val degree : riemann_surf -> int
```

`degree rs` returns the sheet degree `deg_y(f)` of the branched covering `rs -> P^1`.

**Equivalents** Magma V2.30 H127 `Degree`.

### <a name="val-basepoint"></a>`basePoint`

```sml
val basePoint : riemann_surf -> ComplexBall.t
```

`basePoint rs` returns the certified nonsingular base point `x_0` in `C`.

**Equivalents** Magma V2.30 H127 `BasePoint`.

### <a name="val-sheetvaluesatbase"></a>`sheetValuesAtBase`

```sml
val sheetValuesAtBase : riemann_surf -> ComplexBall.t vector
```

`sheetValuesAtBase rs` returns the certified `y`\-fiber roots above `basePoint rs`.

## Branch points, monodromy, and Tretkoff-Tretkoff homology

### <a name="val-branchpoints"></a>`branchPoints`

```sml
val branchPoints : riemann_surf -> branch_point list
```

`branchPoints rs` returns all finite and infinite branch points with their certified monodromy cycles.

**Equivalents** Magma V2.30 H127 `BranchPoints`.

### <a name="val-monodromyrepresentation"></a>`monodromyRepresentation`

```sml
val monodromyRepresentation : riemann_surf -> Perm.t list
```

`monodromyRepresentation rs` returns the generating finite branch-point monodromy permutations.

**Equivalents** Magma V2.30 H127 `MonodromyRepresentation`.

### <a name="val-infinitemonodromy"></a>`infiniteMonodromy`

```sml
val infiniteMonodromy : riemann_surf -> Perm.t
```

`infiniteMonodromy rs` returns the monodromy permutation around `x = oo`.

### <a name="val-homologybasis"></a>`homologyBasis`

```sml
val homologyBasis : riemann_surf -> homology_basis
```

`homologyBasis rs` returns the Tretkoff-Tretkoff canonical symplectic homology basis of `rs`.

**Equivalents** Magma V2.30 H127 `HomologyBasis`.

### <a name="val-verifysymplecticbasis"></a>`verifySymplecticBasis`

```sml
val verifySymplecticBasis : homology_basis -> bool
```

`verifySymplecticBasis hb` checks that `#symplecticMatrix hb` equals the canonical `2g x 2g` symplectic form `J`.

## Period matrices, Abel-Jacobi map, and endomorphism ring

### <a name="val-periodmatrices"></a>`periodMatrices`

```sml
val periodMatrices : riemann_surf -> period_matrices
```

`periodMatrices rs` computes certified big and small period matrices `(Omega, tau)` of `rs`.

**Equivalents** Magma V2.30 H127 `BigPeriodMatrix`, `SmallPeriodMatrix`.

### <a name="val-bigperiodmatrix"></a>`bigPeriodMatrix`

```sml
val bigPeriodMatrix : riemann_surf -> BallLinAlg.complex_mat
```

`bigPeriodMatrix rs` returns the certified `g x 2g` big period matrix `Omega = (Omega_1 | Omega_2)`.

**Equivalents** Magma V2.30 H127 `BigPeriodMatrix`.

### <a name="val-smallperiodmatrix"></a>`smallPeriodMatrix`

```sml
val smallPeriodMatrix : riemann_surf -> BallLinAlg.complex_mat
```

`smallPeriodMatrix rs` returns the certified `g x g` Siegel matrix `tau = Omega_1^-1 * Omega_2`.

**Equivalents** Magma V2.30 H127 `SmallPeriodMatrix`.

### <a name="val-verifyriemannrelations"></a>`verifyRiemannRelations`

```sml
val verifyRiemannRelations :
    riemann_surf -> {isSymmetric : RealBall.tri, isImPositiveDefinite : RealBall.tri}
```

`verifyRiemannRelations rs` certifies symmetry `tau = tau^T` and positive definiteness `Im(tau) > 0` in [`RealBall.tri`](../../realinf/sig/REAL_BALL.md#type-tri).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyriemannrelations.issymmetric"></a>`isSymmetric` | `RealBall.tri` |  |
| <a name="fld-verifyriemannrelations.isimpositivedefinite"></a>`isImPositiveDefinite` | `RealBall.tri` |  |

### <a name="val-pointsover"></a>`pointsOver`

```sml
val pointsOver : riemann_surf * ComplexBall.t -> rs_point list
```

`pointsOver (rs, x)` returns all certified points on `rs` lying above `x`\-coordinate `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if fiber roots cannot be isolated at `precision rs`.

### <a name="val-pointcoords"></a>`pointCoords`

```sml
val pointCoords : rs_point -> ComplexBall.t * ComplexBall.t
```

`pointCoords pt` returns the certified coordinate enclosure `(x, y)` of `pt`.

### <a name="val-abeljacobi"></a>`abelJacobi`

```sml
val abelJacobi : riemann_surf * rs_point * rs_point -> ComplexBall.t vector
```

`abelJacobi (rs, p0, p1)` computes the certified Abel-Jacobi integral from `p0` to `p1` in `C^g / Lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Precision` if points belong to another surface or path cannot be certified.

**Equivalents** Magma V2.30 H127 `AbelJacobi`.

### <a name="val-abeljacobidivisor"></a>`abelJacobiDivisor`

```sml
val abelJacobiDivisor : riemann_surf * rs_divisor -> ComplexBall.t vector
```

`abelJacobiDivisor (rs, d)` computes the certified Abel-Jacobi image of degree-0 divisor `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` does not have degree 0.

**Equivalents** Magma V2.30 H127 `AbelJacobi`.

### <a name="val-reducemoduloperiodlattice"></a>`reduceModuloPeriodLattice`

```sml
val reduceModuloPeriodLattice : riemann_surf * ComplexBall.t vector -> ComplexBall.t vector
```

`reduceModuloPeriodLattice (rs, z)` reduces vector `z in C^g` into a fundamental domain of the big period lattice.

### <a name="val-endomorphismring"></a>`endomorphismRing`

```sml
val endomorphismRing : budget -> riemann_surf -> endomorphism_ring
```

`endomorphismRing bdg rs` computes the numerical endomorphism ring `End(J(rs))` via [`Lattice.linDep`](../../linalg/sig/LATTICE.md#val-lindep).

**Equivalents** Magma V2.30 H127 `EndomorphismRepresentation`, `GeometricEndomorphismRepresentation`.

### <a name="val-rosatiinvolution"></a>`rosatiInvolution`

```sml
val rosatiInvolution : endomorphism_ring * IntMat.t -> IntMat.t
```

`rosatiInvolution (endo, m)` computes the Rosati involution `M' = J^-1 * M^T * J` of homology endomorphism `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `m` is not `2g x 2g`.

**Equivalents** Magma V2.30 H127 `RosatiInvolution`.

### <a name="val-isisogenous"></a>`isIsogenous`

```sml
val isIsogenous : budget -> riemann_surf * riemann_surf -> IntMat.t option
```

`isIsogenous bdg (rs1, rs2)` searches for a nonzero integer homology isogeny `M : H_1(rs1) -> H_1(rs2)` via [`Lattice.linDep`](../../linalg/sig/LATTICE.md#val-lindep).

**Equivalents** Magma V2.30 H127 `IsIsogenous`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : budget -> riemann_surf * riemann_surf -> IntMat.t option
```

`isIsomorphic bdg (rs1, rs2)` searches for a symplectic `Sp(2g, Z)` isomorphism between the Jacobians of `rs1` and `rs2`.

**Equivalents** Magma V2.30 H127 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/scheme/riemann\_surf\_sig.sml; do not edit.</sub>
