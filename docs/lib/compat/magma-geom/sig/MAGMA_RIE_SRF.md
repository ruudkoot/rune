# signature MAGMA_RIE_SRF

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RIE_SRF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_rie\_srf\_sig.sml](../../../../../lib/compat/magma/geom/magma_rie_srf_sig.sml) |

## Synopsis

```sml
signature MAGMA_RIE_SRF
structure MagmaRieSrf :> MAGMA_RIE_SRF where type rie_srf = RiemannSurf.riemann_surf and type rie_srf_pt = RiemannSurf.rs_point
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRieSrf`](../str/MagmaRieSrf.md) | Typed Magma V2.30 certified numerical Riemann surface facade (`H127`: `RieSrf`), dispatching directly to `RiemannSurf`. | [lib/compat/magma/geom/magma\_rie\_srf.sml](../../../../../lib/compat/magma/geom/magma_rie_srf.sml) |

Typed Magma V2.30 certified numerical Riemann surface facade (`H127`:
`RieSrf`), wrapping [`RIEMANN_SURF`](../../../math/scheme/sig/RIEMANN_SURF.md) periods, Abel-Jacobi, and endomorphisms.

**Equivalents** Magma V2.30 Handbook Chapter H127 (`RieSrf`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Period matrices, Abel-Jacobi, and endomorphism rings](#period-matrices-abel-jacobi-and-endomorphism-rings)

## Interface

<pre>
signature MAGMA_RIE_SRF =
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
  type <a href="#type-rie_srf">rie_srf</a>
  type <a href="#type-rie_srf_pt">rie_srf_pt</a>
  type <a href="#type-branch_pt">branch_pt</a> = {
    <a href="#fld-branch_pt.xcoord">xCoord</a> : ComplexBall.t,
    <a href="#fld-branch_pt.isinfinite">isInfinite</a> : bool,
    <a href="#fld-branch_pt.monodromy">monodromy</a> : Perm.t,
    <a href="#fld-branch_pt.ramificationindices">ramificationIndices</a> : int list
  }
  type <a href="#type-hom_basis">hom_basis</a> = {
    <a href="#fld-hom_basis.genus">genus</a> : int,
    <a href="#fld-hom_basis.symplecticmatrix">symplecticMatrix</a> : IntMat.t,
    <a href="#fld-hom_basis.cycleworda">cycleWordA</a> : int list vector,
    <a href="#fld-hom_basis.cyclewordb">cycleWordB</a> : int list vector,
    <a href="#fld-hom_basis.basepoint">basePoint</a> : ComplexBall.t
  }
  type <a href="#type-endo_rep">endo_rep</a> = {
    <a href="#fld-endo_rep.rank">rank</a> : int,
    <a href="#fld-endo_rep.tangentreps">tangentReps</a> : BallLinAlg.complex_mat list,
    <a href="#fld-endo_rep.homologyreps">homologyReps</a> : IntMat.t list,
    <a href="#fld-endo_rep.rosatimatrix">rosatiMatrix</a> : IntMat.t,
    <a href="#fld-endo_rep.iscommutative">isCommutative</a> : bool
  }
  val <a href="#val-riemannsurface">RiemannSurface</a> :
      budget * {<a href="#fld-riemannsurface.poly">poly</a> : Rational.t MPoly.mpoly, <a href="#fld-riemannsurface.xvar">xVar</a> : int, <a href="#fld-riemannsurface.yvar">yVar</a> : int, <a href="#fld-riemannsurface.prec">prec</a> : int} -&gt; rie_srf
  val <a href="#val-riemannsurfacehyperelliptic">RiemannSurfaceHyperelliptic</a> : budget * RatPoly.t * int -&gt; rie_srf
  val <a href="#val-precision">Precision</a> : rie_srf -&gt; int
  val <a href="#val-genus">Genus</a> : rie_srf -&gt; int
  val <a href="#val-degree">Degree</a> : rie_srf -&gt; int
  val <a href="#val-basepoint">BasePoint</a> : rie_srf -&gt; ComplexBall.t
  val <a href="#val-branchpoints">BranchPoints</a> : rie_srf -&gt; branch_pt list
  val <a href="#val-monodromyrepresentation">MonodromyRepresentation</a> : rie_srf -&gt; Perm.t list
  val <a href="#val-homologybasis">HomologyBasis</a> : rie_srf -&gt; hom_basis
  val <a href="#val-bigperiodmatrix">BigPeriodMatrix</a> : rie_srf -&gt; BallLinAlg.complex_mat
  val <a href="#val-smallperiodmatrix">SmallPeriodMatrix</a> : rie_srf -&gt; BallLinAlg.complex_mat
  val <a href="#val-verifyriemannrelations">VerifyRiemannRelations</a> :
      rie_srf -&gt; {<a href="#fld-verifyriemannrelations.issymmetric">isSymmetric</a> : RealBall.tri, <a href="#fld-verifyriemannrelations.isimpositivedefinite">isImPositiveDefinite</a> : RealBall.tri}
  val <a href="#val-pointsover">PointsOver</a> : rie_srf * ComplexBall.t -&gt; rie_srf_pt list
  val <a href="#val-abeljacobi">AbelJacobi</a> : rie_srf * rie_srf_pt * rie_srf_pt -&gt; ComplexBall.t vector
  val <a href="#val-abeljacobidivisor">AbelJacobiDivisor</a> : rie_srf * (rie_srf_pt * int) list -&gt; ComplexBall.t vector
  val <a href="#val-endomorphismrepresentation">EndomorphismRepresentation</a> : budget * rie_srf -&gt; endo_rep
  val <a href="#val-rosatiinvolution">RosatiInvolution</a> : endo_rep * IntMat.t -&gt; IntMat.t
  val <a href="#val-isisogenous">IsIsogenous</a> : budget * rie_srf * rie_srf -&gt; IntMat.t option
  val <a href="#val-isisomorphic">IsIsomorphic</a> : budget * rie_srf * rie_srf -&gt; IntMat.t option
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

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../../../math/scheme/sig/SCHEME_BUDGET.md#type-t).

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

### <a name="type-rie_srf"></a>`rie_srf`

```sml
type rie_srf
```

Certified Riemann surface handle ([`RIEMANN_SURF.riemann_surf`](../../../math/scheme/sig/RIEMANN_SURF.md#type-riemann_surf), refined via `where type`).

### <a name="type-rie_srf_pt"></a>`rie_srf_pt`

```sml
type rie_srf_pt
```

Certified Riemann surface point handle ([`RIEMANN_SURF.rs_point`](../../../math/scheme/sig/RIEMANN_SURF.md#type-rs_point), refined via `where type`).

### <a name="type-branch_pt"></a>`branch_pt`

```sml
type branch_pt = {
  xCoord : ComplexBall.t,
  isInfinite : bool,
  monodromy : Perm.t,
  ramificationIndices : int list
}
```

Branch point and monodromy record matching [`RIEMANN_SURF.branch_point`](../../../math/scheme/sig/RIEMANN_SURF.md#type-branch_point).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-branch_pt.xcoord"></a>`xCoord` | `ComplexBall.t` |  |
| <a name="fld-branch_pt.isinfinite"></a>`isInfinite` | `bool` |  |
| <a name="fld-branch_pt.monodromy"></a>`monodromy` | `Perm.t` |  |
| <a name="fld-branch_pt.ramificationindices"></a>`ramificationIndices` | `int list` |  |

### <a name="type-hom_basis"></a>`hom_basis`

```sml
type hom_basis = {
  genus : int,
  symplecticMatrix : IntMat.t,
  cycleWordA : int list vector,
  cycleWordB : int list vector,
  basePoint : ComplexBall.t
}
```

Symplectic homology basis matching [`RIEMANN_SURF.homology_basis`](../../../math/scheme/sig/RIEMANN_SURF.md#type-homology_basis).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom_basis.genus"></a>`genus` | `int` |  |
| <a name="fld-hom_basis.symplecticmatrix"></a>`symplecticMatrix` | `IntMat.t` |  |
| <a name="fld-hom_basis.cycleworda"></a>`cycleWordA` | `int list vector` |  |
| <a name="fld-hom_basis.cyclewordb"></a>`cycleWordB` | `int list vector` |  |
| <a name="fld-hom_basis.basepoint"></a>`basePoint` | `ComplexBall.t` |  |

### <a name="type-endo_rep"></a>`endo_rep`

```sml
type endo_rep = {
  rank : int,
  tangentReps : BallLinAlg.complex_mat list,
  homologyReps : IntMat.t list,
  rosatiMatrix : IntMat.t,
  isCommutative : bool
}
```

Endomorphism representation matching [`RIEMANN_SURF.endomorphism_ring`](../../../math/scheme/sig/RIEMANN_SURF.md#type-endomorphism_ring).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-endo_rep.rank"></a>`rank` | `int` |  |
| <a name="fld-endo_rep.tangentreps"></a>`tangentReps` | `BallLinAlg.complex_mat list` |  |
| <a name="fld-endo_rep.homologyreps"></a>`homologyReps` | `IntMat.t list` |  |
| <a name="fld-endo_rep.rosatimatrix"></a>`rosatiMatrix` | `IntMat.t` |  |
| <a name="fld-endo_rep.iscommutative"></a>`isCommutative` | `bool` |  |

## Construction and inspection

### <a name="val-riemannsurface"></a>`RiemannSurface`

```sml
val RiemannSurface :
    budget * {poly : Rational.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> rie_srf
```

`RiemannSurface (bdg, args)` constructs the certified Riemann surface of rational `poly(x, y) = 0`.

**Equivalents** Magma V2.30 H127 [`RiemannSurface`](#val-riemannsurface).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-riemannsurface.poly"></a>`poly` | `Rational.t MPoly.mpoly` |  |
| <a name="fld-riemannsurface.xvar"></a>`xVar` | `int` |  |
| <a name="fld-riemannsurface.yvar"></a>`yVar` | `int` |  |
| <a name="fld-riemannsurface.prec"></a>`prec` | `int` |  |

### <a name="val-riemannsurfacehyperelliptic"></a>`RiemannSurfaceHyperelliptic`

```sml
val RiemannSurfaceHyperelliptic : budget * RatPoly.t * int -> rie_srf
```

`RiemannSurfaceHyperelliptic (bdg, poly, prec)` builds the certified Riemann surface of `y^2 = poly(x)`.

**Equivalents** Magma V2.30 H127 [`RiemannSurface`](#val-riemannsurface) (hyperelliptic).

### <a name="val-precision"></a>`Precision`

```sml
val Precision : rie_srf -> int
```

`Precision rs` returns the certified working bit precision of `rs`.

**Equivalents** Magma V2.30 H127 [`Precision`](#val-precision).

### <a name="val-genus"></a>`Genus`

```sml
val Genus : rie_srf -> int
```

`Genus rs` returns the exact genus `g` of `rs`.

**Equivalents** Magma V2.30 H127 [`Genus`](#val-genus).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : rie_srf -> int
```

`Degree rs` returns the covering degree `deg_y(f)` of `rs`.

**Equivalents** Magma V2.30 H127 [`Degree`](#val-degree).

### <a name="val-basepoint"></a>`BasePoint`

```sml
val BasePoint : rie_srf -> ComplexBall.t
```

`BasePoint rs` returns the nonsingular base point `x_0` of `rs`.

**Equivalents** Magma V2.30 H127 [`BasePoint`](#val-basepoint).

### <a name="val-branchpoints"></a>`BranchPoints`

```sml
val BranchPoints : rie_srf -> branch_pt list
```

`BranchPoints rs` returns all finite and infinite branch points with monodromy cycles.

**Equivalents** Magma V2.30 H127 [`BranchPoints`](#val-branchpoints).

### <a name="val-monodromyrepresentation"></a>`MonodromyRepresentation`

```sml
val MonodromyRepresentation : rie_srf -> Perm.t list
```

`MonodromyRepresentation rs` returns the finite branch-point monodromy permutations.

**Equivalents** Magma V2.30 H127 [`MonodromyRepresentation`](#val-monodromyrepresentation).

### <a name="val-homologybasis"></a>`HomologyBasis`

```sml
val HomologyBasis : rie_srf -> hom_basis
```

`HomologyBasis rs` returns the Tretkoff-Tretkoff canonical symplectic homology basis.

**Equivalents** Magma V2.30 H127 [`HomologyBasis`](#val-homologybasis).

## Period matrices, Abel-Jacobi, and endomorphism rings

### <a name="val-bigperiodmatrix"></a>`BigPeriodMatrix`

```sml
val BigPeriodMatrix : rie_srf -> BallLinAlg.complex_mat
```

`BigPeriodMatrix rs` computes the certified `g x 2g` big period matrix `Omega`.

**Equivalents** Magma V2.30 H127 [`BigPeriodMatrix`](#val-bigperiodmatrix).

### <a name="val-smallperiodmatrix"></a>`SmallPeriodMatrix`

```sml
val SmallPeriodMatrix : rie_srf -> BallLinAlg.complex_mat
```

`SmallPeriodMatrix rs` computes the certified `g x g` Siegel matrix `tau`.

**Equivalents** Magma V2.30 H127 [`SmallPeriodMatrix`](#val-smallperiodmatrix).

### <a name="val-verifyriemannrelations"></a>`VerifyRiemannRelations`

```sml
val VerifyRiemannRelations :
    rie_srf -> {isSymmetric : RealBall.tri, isImPositiveDefinite : RealBall.tri}
```

`VerifyRiemannRelations rs` checks symmetry and `Im(tau) > 0` in [`RealBall.tri`](../../../math/realinf/sig/REAL_BALL.md#type-tri).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyriemannrelations.issymmetric"></a>`isSymmetric` | `RealBall.tri` |  |
| <a name="fld-verifyriemannrelations.isimpositivedefinite"></a>`isImPositiveDefinite` | `RealBall.tri` |  |

### <a name="val-pointsover"></a>`PointsOver`

```sml
val PointsOver : rie_srf * ComplexBall.t -> rie_srf_pt list
```

`PointsOver (rs, x)` returns all certified points on `rs` above `x`.

### <a name="val-abeljacobi"></a>`AbelJacobi`

```sml
val AbelJacobi : rie_srf * rie_srf_pt * rie_srf_pt -> ComplexBall.t vector
```

`AbelJacobi (rs, p0, p1)` computes the certified Abel-Jacobi image from `p0` to `p1`.

**Equivalents** Magma V2.30 H127 [`AbelJacobi`](#val-abeljacobi).

### <a name="val-abeljacobidivisor"></a>`AbelJacobiDivisor`

```sml
val AbelJacobiDivisor : rie_srf * (rie_srf_pt * int) list -> ComplexBall.t vector
```

`AbelJacobiDivisor (rs, d)` computes the certified Abel-Jacobi image of degree-0 divisor `d`.

**Equivalents** Magma V2.30 H127 [`AbelJacobi`](#val-abeljacobi).

### <a name="val-endomorphismrepresentation"></a>`EndomorphismRepresentation`

```sml
val EndomorphismRepresentation : budget * rie_srf -> endo_rep
```

`EndomorphismRepresentation (bdg, rs)` computes `End(J(rs))` via [`Lattice.linDep`](../../../math/linalg/sig/LATTICE.md#val-lindep).

**Equivalents** Magma V2.30 H127 [`EndomorphismRepresentation`](#val-endomorphismrepresentation).

### <a name="val-rosatiinvolution"></a>`RosatiInvolution`

```sml
val RosatiInvolution : endo_rep * IntMat.t -> IntMat.t
```

`RosatiInvolution (endo, m)` computes the Rosati involution of homology endomorphism `m`.

**Equivalents** Magma V2.30 H127 [`RosatiInvolution`](#val-rosatiinvolution).

### <a name="val-isisogenous"></a>`IsIsogenous`

```sml
val IsIsogenous : budget * rie_srf * rie_srf -> IntMat.t option
```

`IsIsogenous (bdg, rs1, rs2)` tests for a numerical homology isogeny between `rs1` and `rs2`.

**Equivalents** Magma V2.30 H127 [`IsIsogenous`](#val-isisogenous).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : budget * rie_srf * rie_srf -> IntMat.t option
```

`IsIsomorphic (bdg, rs1, rs2)` tests for a symplectic Jacobian isomorphism between `rs1` and `rs2`.

**Equivalents** Magma V2.30 H127 [`IsIsomorphic`](#val-isisomorphic).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_rie\_srf\_sig.sml; do not edit.</sub>
