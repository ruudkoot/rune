(* Typed Magma V2.30 certified numerical Riemann surface facade (`H127`:
   `RieSrf`), dispatching directly to `RiemannSurf`.

   Implements: MAGMA_RIE_SRF where type rie_srf = RiemannSurf.riemann_surf and type rie_srf_pt = RiemannSurf.rs_point *)
structure MagmaRieSrf :>
  MAGMA_RIE_SRF
    where type rie_srf = RiemannSurf.riemann_surf
    and type rie_srf_pt = RiemannSurf.rs_point =
struct
  type budget = SchemeBudget.t
  type rie_srf = RiemannSurf.riemann_surf
  type rie_srf_pt = RiemannSurf.rs_point
  type branch_pt = RiemannSurf.branch_point
  type hom_basis = RiemannSurf.homology_basis
  type endo_rep = RiemannSurf.endomorphism_ring

  fun RiemannSurface (bdg : budget,
                      args : {poly : Rational.t MPoly.mpoly, xVar : int, yVar : int, prec : int}) =
    RiemannSurf.fromRatPoly bdg args

  fun RiemannSurfaceHyperelliptic (bdg : budget, poly : RatPoly.t, prec : int) =
    RiemannSurf.fromHyperelliptic bdg {poly = poly, prec = prec}

  val Precision = RiemannSurf.precision
  val Genus = RiemannSurf.genus
  val Degree = RiemannSurf.degree
  val BasePoint = RiemannSurf.basePoint
  val BranchPoints = RiemannSurf.branchPoints
  val MonodromyRepresentation = RiemannSurf.monodromyRepresentation
  val HomologyBasis = RiemannSurf.homologyBasis
  val BigPeriodMatrix = RiemannSurf.bigPeriodMatrix
  val SmallPeriodMatrix = RiemannSurf.smallPeriodMatrix
  val VerifyRiemannRelations = RiemannSurf.verifyRiemannRelations
  val PointsOver = RiemannSurf.pointsOver
  val AbelJacobi = RiemannSurf.abelJacobi
  val AbelJacobiDivisor = RiemannSurf.abelJacobiDivisor

  fun EndomorphismRepresentation (bdg : budget, rs : rie_srf) =
    RiemannSurf.endomorphismRing bdg rs

  val RosatiInvolution = RiemannSurf.rosatiInvolution

  fun IsIsogenous (bdg : budget, rs1 : rie_srf, rs2 : rie_srf) =
    RiemannSurf.isIsogenous bdg (rs1, rs2)

  fun IsIsomorphic (bdg : budget, rs1 : rie_srf, rs2 : rie_srf) =
    RiemannSurf.isIsomorphic bdg (rs1, rs2)
end
