(* Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), dispatching
   directly to `ToricVar` and `MathTables.polytopeHook`.

   Implements: MAGMA_TORIC where type tor_var = ToricVar.toric_var and type tor_div = ToricVar.toric_divisor and type tor_map = ToricVar.toric_map *)
structure MagmaToric :>
  MAGMA_TORIC
    where type tor_var = ToricVar.toric_var
    and type tor_div = ToricVar.toric_divisor
    and type tor_map = ToricVar.toric_map =
struct
  type budget = SchemeBudget.t
  type tor_var = ToricVar.toric_var
  type tor_div = ToricVar.toric_divisor
  type tor_map = ToricVar.toric_map
  type cox_ring = ToricVar.cox_ring_data

  val ToricVariety = ToricVar.fromFan
  val ToricVarietyFromPolytope = ToricVar.fromPolytope
  val ToricVarietyFromFanoPolytope = ToricVar.fromFanoPolytope

  fun ToricVarietyFromDatabase (cfg : MathData.config, dim : int, id : int) : tor_var option =
    ToricVar.fromPolytopeHook (MathTables.polytopeHook cfg) (dim, id)

  val ProjectiveSpace = ToricVar.projectiveSpace
  val WeightedProjectiveSpace = ToricVar.weightedProjectiveSpace
  val HirzebruchSurface = ToricVar.hirzebruchSurface
  val Dimension = ToricVar.dimension
  val Fan = ToricVar.fan
  val Rays = ToricVar.rays
  val CoxRing = ToricVar.coxRing
  val IsNonsingular = ToricVar.isSmooth
  val IsSimplicial = ToricVar.isSimplicial
  val IsComplete = ToricVar.isComplete
  fun IsProjective (bdg : budget, x : tor_var) = ToricVar.isProjective bdg x
  fun IsFano (bdg : budget, x : tor_var) = ToricVar.isFano bdg x

  val Divisor = ToricVar.divisorFromCoeffs
  val CanonicalDivisor = ToricVar.canonicalDivisor
  val IsCartier = ToricVar.isCartier
  val IsQCartier = ToricVar.isQCartier
  fun IsNef (bdg : budget, d : tor_div) = ToricVar.isNef bdg d
  fun IsAmple (bdg : budget, d : tor_div) = ToricVar.isAmple bdg d
  fun Polyhedron (bdg : budget, d : tor_div) = ToricVar.sectionPolytope bdg d
  fun RiemannRochBasis (bdg : budget, d : tor_div) = ToricVar.riemannRochBasis bdg d
  val DivisorClassGroup = ToricVar.divisorClassGroup
  val PicardGroup = ToricVar.picardGroup
  fun NefCone (bdg : budget, x : tor_var) = ToricVar.nefCone bdg x
  fun MoriCone (bdg : budget, x : tor_var) = ToricVar.moriCone bdg x
  fun Resolution (bdg : budget, x : tor_var) = ToricVar.resolution bdg x
  val ToricMap = ToricVar.toricMap
end
