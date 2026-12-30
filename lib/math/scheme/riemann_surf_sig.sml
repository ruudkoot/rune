(* Certified numerical Riemann surfaces over `ComplexBall` and `RealBall`:
   monodromy, Tretkoff-Tretkoff homology, period matrices, and Abel-Jacobi.

   Follows Christian Neurohr's certified algorithm: branch points and monodromy
   permutations of `f(x, y) = 0`, Tretkoff-Tretkoff canonical symplectic
   homology basis, certified integration of holomorphic differentials to big
   and small period matrices, Abel-Jacobi maps, and numerical endomorphism
   rings with Rosati involution via `Lattice.linDep`.

   Area: Mathematics

   Equivalents: Magma V2.30 H127 `RiemannSurface`, `BranchPoints`,
   `MonodromyRepresentation`, `HomologyBasis`, `BigPeriodMatrix`,
   `SmallPeriodMatrix`, `AbelJacobi`, `EndomorphismRepresentation`,
   `RosatiInvolution`, `IsIsogenous`. *)
signature RIEMANN_SURF =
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

  (* Immutable certified numerical Riemann surface for `f(x, y) = 0` at fixed bit precision. *)
  type riemann_surf

  (* Certified point `(x, y)` on a Riemann surface together with sheet/branch data. *)
  type rs_point

  (* Formal divisor `sum n_i * P_i` of points on a Riemann surface. *)
  type rs_divisor = (rs_point * int) list

  (* Certified finite or infinite branch point paired with its local monodromy permutation. *)
  type branch_point = {
    xCoord : ComplexBall.t,      (* Certified `x`-coordinate enclosure (indeterminate when `isInfinite`). *)
    isInfinite : bool,           (* `true` iff this branch point lies above `x = oo`. *)
    monodromy : Perm.t,          (* Right-action monodromy permutation of the `deg_y(f)` sheets. *)
    ramificationIndices : int list (* Cycle lengths `>= 1` of `monodromy`. *)
  }

  (* Tretkoff-Tretkoff canonical symplectic homology basis `A_1..A_g, B_1..B_g`. *)
  type homology_basis = {
    genus : int,                      (* Topological genus `g` of the Riemann surface. *)
    symplecticMatrix : IntMat.t,      (* `2g x 2g` intersection matrix `J = [[0, I], [-I, 0]]`. *)
    cycleWordA : int list vector,     (* Path edge words defining the `g` canonical `A`-cycles. *)
    cycleWordB : int list vector,     (* Path edge words defining the `g` canonical `B`-cycles. *)
    basePoint : ComplexBall.t         (* Nonsingular base point `x_0` of the spanning tree. *)
  }

  (* Certified big period matrix `Omega = (Omega_1 | Omega_2)` and Siegel matrix `tau = Omega_1^-1 * Omega_2`. *)
  type period_matrices = {
    bigPeriod : BallLinAlg.complex_mat,    (* `g x 2g` big period matrix `(Omega_1 | Omega_2)`. *)
    smallPeriod : BallLinAlg.complex_mat,  (* `g x g` symmetric Siegel period matrix `tau` (`Im(tau) > 0`). *)
    omega1 : BallLinAlg.complex_mat,       (* Left `g x g` block integrated over `A`-cycles. *)
    omega2 : BallLinAlg.complex_mat,       (* Right `g x g` block integrated over `B`-cycles. *)
    rigor : MathError.rigor                (* Rigor tag (`Certified` when all quadrature error bounds hold). *)
  }

  (* Numerical endomorphism ring `End(J(X))` recovered from periods via `Lattice.linDep`. *)
  type endomorphism_ring = {
    rank : int,                                 (* `Z`-rank of `End(J(X))`. *)
    tangentReps : BallLinAlg.complex_mat list,  (* Analytic `g x g` tangent-space matrices `A` (`A * Omega = Omega * M`). *)
    homologyReps : IntMat.t list,               (* Symplectic `2g x 2g` integer homology matrices `M`. *)
    rosatiMatrix : IntMat.t,                    (* Gram matrix of the positive-definite Rosati trace form. *)
    isCommutative : bool                        (* `true` iff all generators pairwise commute. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromRatPoly bdg {poly, xVar, yVar, prec}` builds the certified Riemann surface of `poly(x, y) = 0` over `Q` at `prec` bits.

     Raises: `MathError.Error` with `Domain`, `Singular`, `Precision`, or `Budget`.

     Equivalents: Magma V2.30 H127 `RiemannSurface`. *)
  val fromRatPoly :
      budget -> {poly : Rational.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf

  (* `fromIntPoly bdg {poly, xVar, yVar, prec}` builds the certified Riemann surface of integer plane curve `poly(x, y) = 0`.

     Raises: `MathError.Error` with `Domain`, `Singular`, `Precision`, or `Budget`.

     Equivalents: Magma V2.30 H127 `RiemannSurface`. *)
  val fromIntPoly :
      budget -> {poly : IntInf.int MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf

  (* `fromComplexBallPoly bdg {poly, xVar, yVar, prec}` builds a Riemann surface directly from complex ball coefficients.

     Raises: `MathError.Error` with `Domain`, `Singular`, `Precision`, or `Budget`. *)
  val fromComplexBallPoly :
      budget -> {poly : ComplexBall.t MPoly.mpoly, xVar : int, yVar : int, prec : int} -> riemann_surf

  (* `fromHyperelliptic bdg {poly, prec}` builds the certified Riemann surface of `y^2 = poly(x)` at `prec` bits.

     Raises: `MathError.Error` with `Domain` if `poly` has repeated roots or degree `< 3`, or `Budget`.

     Equivalents: Magma V2.30 H127 `RiemannSurface` (hyperelliptic). *)
  val fromHyperelliptic : budget -> {poly : RatPoly.t, prec : int} -> riemann_surf

  (* `precision rs` returns the certified working bit precision of `rs`.

     Equivalents: Magma V2.30 H127 `Precision`. *)
  val precision : riemann_surf -> int

  (* `genus rs` returns the exact genus `g` of `rs` computed via Riemann-Hurwitz from monodromy.

     Equivalents: Magma V2.30 H127 `Genus`. *)
  val genus : riemann_surf -> int

  (* `degree rs` returns the sheet degree `deg_y(f)` of the branched covering `rs -> P^1`.

     Equivalents: Magma V2.30 H127 `Degree`. *)
  val degree : riemann_surf -> int

  (* `basePoint rs` returns the certified nonsingular base point `x_0` in `C`.

     Equivalents: Magma V2.30 H127 `BasePoint`. *)
  val basePoint : riemann_surf -> ComplexBall.t

  (* `sheetValuesAtBase rs` returns the certified `y`-fiber roots above `basePoint rs`. *)
  val sheetValuesAtBase : riemann_surf -> ComplexBall.t vector

  (* ---- Branch points, monodromy, and Tretkoff-Tretkoff homology ---- *)

  (* `branchPoints rs` returns all finite and infinite branch points with their certified monodromy cycles.

     Equivalents: Magma V2.30 H127 `BranchPoints`. *)
  val branchPoints : riemann_surf -> branch_point list

  (* `monodromyRepresentation rs` returns the generating finite branch-point monodromy permutations.

     Equivalents: Magma V2.30 H127 `MonodromyRepresentation`. *)
  val monodromyRepresentation : riemann_surf -> Perm.t list

  (* `infiniteMonodromy rs` returns the monodromy permutation around `x = oo`. *)
  val infiniteMonodromy : riemann_surf -> Perm.t

  (* `homologyBasis rs` returns the Tretkoff-Tretkoff canonical symplectic homology basis of `rs`.

     Equivalents: Magma V2.30 H127 `HomologyBasis`. *)
  val homologyBasis : riemann_surf -> homology_basis

  (* `verifySymplecticBasis hb` checks that `#symplecticMatrix hb` equals the canonical `2g x 2g` symplectic form `J`. *)
  val verifySymplecticBasis : homology_basis -> bool

  (* ---- Period matrices, Abel-Jacobi map, and endomorphism ring ---- *)

  (* `periodMatrices rs` computes certified big and small period matrices `(Omega, tau)` of `rs`.

     Equivalents: Magma V2.30 H127 `BigPeriodMatrix`, `SmallPeriodMatrix`. *)
  val periodMatrices : riemann_surf -> period_matrices

  (* `bigPeriodMatrix rs` returns the certified `g x 2g` big period matrix `Omega = (Omega_1 | Omega_2)`.

     Equivalents: Magma V2.30 H127 `BigPeriodMatrix`. *)
  val bigPeriodMatrix : riemann_surf -> BallLinAlg.complex_mat

  (* `smallPeriodMatrix rs` returns the certified `g x g` Siegel matrix `tau = Omega_1^-1 * Omega_2`.

     Equivalents: Magma V2.30 H127 `SmallPeriodMatrix`. *)
  val smallPeriodMatrix : riemann_surf -> BallLinAlg.complex_mat

  (* `verifyRiemannRelations rs` certifies symmetry `tau = tau^T` and positive definiteness `Im(tau) > 0` in `RealBall.tri`. *)
  val verifyRiemannRelations :
      riemann_surf -> {isSymmetric : RealBall.tri, isImPositiveDefinite : RealBall.tri}

  (* `pointsOver (rs, x)` returns all certified points on `rs` lying above `x`-coordinate `x`.

     Raises: `MathError.Error` with `Precision` if fiber roots cannot be isolated at `precision rs`. *)
  val pointsOver : riemann_surf * ComplexBall.t -> rs_point list

  (* `pointCoords pt` returns the certified coordinate enclosure `(x, y)` of `pt`. *)
  val pointCoords : rs_point -> ComplexBall.t * ComplexBall.t

  (* `abelJacobi (rs, p0, p1)` computes the certified Abel-Jacobi integral from `p0` to `p1` in `C^g / Lambda`.

     Raises: `MathError.Error` with `Domain` or `Precision` if points belong to another surface or path cannot be certified.

     Equivalents: Magma V2.30 H127 `AbelJacobi`. *)
  val abelJacobi : riemann_surf * rs_point * rs_point -> ComplexBall.t vector

  (* `abelJacobiDivisor (rs, d)` computes the certified Abel-Jacobi image of degree-0 divisor `d`.

     Raises: `MathError.Error` with `Domain` if `d` does not have degree 0.

     Equivalents: Magma V2.30 H127 `AbelJacobi`. *)
  val abelJacobiDivisor : riemann_surf * rs_divisor -> ComplexBall.t vector

  (* `reduceModuloPeriodLattice (rs, z)` reduces vector `z in C^g` into a fundamental domain of the big period lattice. *)
  val reduceModuloPeriodLattice : riemann_surf * ComplexBall.t vector -> ComplexBall.t vector

  (* `endomorphismRing bdg rs` computes the numerical endomorphism ring `End(J(rs))` via `Lattice.linDep`.

     Equivalents: Magma V2.30 H127 `EndomorphismRepresentation`, `GeometricEndomorphismRepresentation`. *)
  val endomorphismRing : budget -> riemann_surf -> endomorphism_ring

  (* `rosatiInvolution (endo, m)` computes the Rosati involution `M' = J^-1 * M^T * J` of homology endomorphism `m`.

     Raises: `MathError.Error` with `DimensionMismatch` if `m` is not `2g x 2g`.

     Equivalents: Magma V2.30 H127 `RosatiInvolution`. *)
  val rosatiInvolution : endomorphism_ring * IntMat.t -> IntMat.t

  (* `isIsogenous bdg (rs1, rs2)` searches for a nonzero integer homology isogeny `M : H_1(rs1) -> H_1(rs2)` via `Lattice.linDep`.

     Equivalents: Magma V2.30 H127 `IsIsogenous`. *)
  val isIsogenous : budget -> riemann_surf * riemann_surf -> IntMat.t option

  (* `isIsomorphic bdg (rs1, rs2)` searches for a symplectic `Sp(2g, Z)` isomorphism between the Jacobians of `rs1` and `rs2`.

     Equivalents: Magma V2.30 H127 `IsIsomorphic`. *)
  val isIsomorphic : budget -> riemann_surf * riemann_surf -> IntMat.t option
end
