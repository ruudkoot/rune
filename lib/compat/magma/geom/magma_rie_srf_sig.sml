(* Typed Magma V2.30 certified numerical Riemann surface facade (`H127`:
   `RieSrf`), wrapping `RIEMANN_SURF` periods, Abel-Jacobi, and endomorphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H127 (`RieSrf`). *)
signature MAGMA_RIE_SRF =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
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

  (* Certified Riemann surface handle (`RIEMANN_SURF.riemann_surf`, refined via `where type`). *)
  type rie_srf

  (* Certified Riemann surface point handle (`RIEMANN_SURF.rs_point`, refined via `where type`). *)
  type rie_srf_pt

  (* Branch point and monodromy record matching `RIEMANN_SURF.branch_point`. *)
  type branch_pt = {
    xCoord : ComplexBall.t,
    isInfinite : bool,
    monodromy : Perm.t,
    ramificationIndices : int list
  }

  (* Symplectic homology basis matching `RIEMANN_SURF.homology_basis`. *)
  type hom_basis = {
    genus : int,
    symplecticMatrix : IntMat.t,
    cycleWordA : int list vector,
    cycleWordB : int list vector,
    basePoint : ComplexBall.t
  }

  (* Endomorphism representation matching `RIEMANN_SURF.endomorphism_ring`. *)
  type endo_rep = {
    rank : int,
    tangentReps : BallLinAlg.complex_mat list,
    homologyReps : IntMat.t list,
    rosatiMatrix : IntMat.t,
    isCommutative : bool
  }

  (* ---- Construction and inspection ---- *)

  (* `RiemannSurface (bdg, args)` constructs the certified Riemann surface of rational `poly(x, y) = 0`.

     Equivalents: Magma V2.30 H127 `RiemannSurface`. *)
  val RiemannSurface :
      budget * {poly : Rational.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> rie_srf

  (* `RiemannSurfaceHyperelliptic (bdg, poly, prec)` builds the certified Riemann surface of `y^2 = poly(x)`.

     Equivalents: Magma V2.30 H127 `RiemannSurface` (hyperelliptic). *)
  val RiemannSurfaceHyperelliptic : budget * RatPoly.t * int -> rie_srf

  (* `Precision rs` returns the certified working bit precision of `rs`.

     Equivalents: Magma V2.30 H127 `Precision`. *)
  val Precision : rie_srf -> int

  (* `Genus rs` returns the exact genus `g` of `rs`.

     Equivalents: Magma V2.30 H127 `Genus`. *)
  val Genus : rie_srf -> int

  (* `Degree rs` returns the covering degree `deg_y(f)` of `rs`.

     Equivalents: Magma V2.30 H127 `Degree`. *)
  val Degree : rie_srf -> int

  (* `BasePoint rs` returns the nonsingular base point `x_0` of `rs`.

     Equivalents: Magma V2.30 H127 `BasePoint`. *)
  val BasePoint : rie_srf -> ComplexBall.t

  (* `BranchPoints rs` returns all finite and infinite branch points with monodromy cycles.

     Equivalents: Magma V2.30 H127 `BranchPoints`. *)
  val BranchPoints : rie_srf -> branch_pt list

  (* `MonodromyRepresentation rs` returns the finite branch-point monodromy permutations.

     Equivalents: Magma V2.30 H127 `MonodromyRepresentation`. *)
  val MonodromyRepresentation : rie_srf -> Perm.t list

  (* `HomologyBasis rs` returns the Tretkoff-Tretkoff canonical symplectic homology basis.

     Equivalents: Magma V2.30 H127 `HomologyBasis`. *)
  val HomologyBasis : rie_srf -> hom_basis

  (* ---- Period matrices, Abel-Jacobi, and endomorphism rings ---- *)

  (* `BigPeriodMatrix rs` computes the certified `g x 2g` big period matrix `Omega`.

     Equivalents: Magma V2.30 H127 `BigPeriodMatrix`. *)
  val BigPeriodMatrix : rie_srf -> BallLinAlg.complex_mat

  (* `SmallPeriodMatrix rs` computes the certified `g x g` Siegel matrix `tau`.

     Equivalents: Magma V2.30 H127 `SmallPeriodMatrix`. *)
  val SmallPeriodMatrix : rie_srf -> BallLinAlg.complex_mat

  (* `VerifyRiemannRelations rs` checks symmetry and `Im(tau) > 0` in `RealBall.tri`. *)
  val VerifyRiemannRelations :
      rie_srf -> {isSymmetric : RealBall.tri, isImPositiveDefinite : RealBall.tri}

  (* `PointsOver (rs, x)` returns all certified points on `rs` above `x`. *)
  val PointsOver : rie_srf * ComplexBall.t -> rie_srf_pt list

  (* `AbelJacobi (rs, p0, p1)` computes the certified Abel-Jacobi image from `p0` to `p1`.

     Equivalents: Magma V2.30 H127 `AbelJacobi`. *)
  val AbelJacobi : rie_srf * rie_srf_pt * rie_srf_pt -> ComplexBall.t vector

  (* `AbelJacobiDivisor (rs, d)` computes the certified Abel-Jacobi image of degree-0 divisor `d`.

     Equivalents: Magma V2.30 H127 `AbelJacobi`. *)
  val AbelJacobiDivisor : rie_srf * (rie_srf_pt * int) list -> ComplexBall.t vector

  (* `EndomorphismRepresentation (bdg, rs)` computes `End(J(rs))` via `Lattice.linDep`.

     Equivalents: Magma V2.30 H127 `EndomorphismRepresentation`. *)
  val EndomorphismRepresentation : budget * rie_srf -> endo_rep

  (* `RosatiInvolution (endo, m)` computes the Rosati involution of homology endomorphism `m`.

     Equivalents: Magma V2.30 H127 `RosatiInvolution`. *)
  val RosatiInvolution : endo_rep * IntMat.t -> IntMat.t

  (* `IsIsogenous (bdg, rs1, rs2)` tests for a numerical homology isogeny between `rs1` and `rs2`.

     Equivalents: Magma V2.30 H127 `IsIsogenous`. *)
  val IsIsogenous : budget * rie_srf * rie_srf -> IntMat.t option

  (* `IsIsomorphic (bdg, rs1, rs2)` tests for a symplectic Jacobian isomorphism between `rs1` and `rs2`.

     Equivalents: Magma V2.30 H127 `IsIsomorphic`. *)
  val IsIsomorphic : budget * rie_srf * rie_srf -> IntMat.t option
end
