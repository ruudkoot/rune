(* Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`),
   dispatching directly to `Scheme`, `SchemeMap`, and `LinearSystem`.

   Implements: MAGMA_SCHEME where type 'a amb = 'a Scheme.ambient and type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system *)
structure MagmaScheme :>
  MAGMA_SCHEME
    where type 'a amb = 'a Scheme.ambient
    and type 'a sch = 'a Scheme.scheme
    and type 'a map_sch = 'a SchemeMap.scheme_map
    and type 'a lin_sys = 'a LinearSystem.linear_system =
struct
  type budget = SchemeBudget.t
  type 'a amb = 'a Scheme.ambient
  type 'a sch = 'a Scheme.scheme
  type 'a map_sch = 'a SchemeMap.scheme_map
  type 'a lin_sys = 'a LinearSystem.linear_system
  type 'a blowup_data = 'a Scheme.blowup_result

  val AffineSpace = Scheme.affineSpace
  val ProjectiveSpace = Scheme.projectiveSpace
  val WeightedProjectiveSpace = Scheme.weightedProjectiveSpace
  val ProductProjectiveSpace = Scheme.productProjectiveSpace
  val Scheme = Scheme.fromPolys
  val AmbientSpace = Scheme.ambientOf
  val DefiningEquations = Scheme.definingPolys

  fun Dimension (bdg : budget, x : 'a sch) = Scheme.dimension bdg x
  fun Degree (bdg : budget, x : 'a sch) = Scheme.degree bdg x
  fun ArithmeticGenus (bdg : budget, x : 'a sch) = Scheme.arithmeticGenus bdg x

  fun IsReduced (bdg : budget, factorUni, x : 'a sch) =
    Scheme.isReduced bdg factorUni x

  fun IsIrreducible (bdg : budget, factorUni, x : 'a sch) =
    Scheme.isIrreducible bdg factorUni x

  fun IrreducibleComponents (bdg : budget, factorUni, x : 'a sch) =
    Scheme.irreducibleComponents bdg factorUni x

  fun SingularSubscheme (bdg : budget, x : 'a sch) = Scheme.singularSubscheme bdg x
  fun IsNonsingular (bdg : budget, x : 'a sch) = Scheme.isNonsingular bdg x
  fun Meet (bdg : budget, x : 'a sch, y : 'a sch) = Scheme.intersection bdg (x, y)
  fun Join (bdg : budget, x : 'a sch, y : 'a sch) = Scheme.union bdg (x, y)
  fun Difference (bdg : budget, x : 'a sch, y : 'a sch) = Scheme.difference bdg (x, y)
  fun Blowup (bdg : budget, x : 'a sch, center : 'a sch) = Scheme.blowup bdg (x, center)

  fun RationalPoints (bdg : budget, ffCtx : 'a RingCtx.finite_field_ctx, x : 'a sch) =
    Scheme.rationalPoints bdg ffCtx x

  fun PointSearch (bdg : budget, heightBound : IntInf.int, x : Rational.t sch) =
    Scheme.pointSearch bdg {heightBound = heightBound} x

  fun PointsOverAlgebraicClosure (bdg : budget, ac : 'a AlgClosure.closure, x : 'a sch) =
    Scheme.pointsOverAlgebraicClosure bdg (ac, x)

  val Map = SchemeMap.create
  val Evaluate = SchemeMap.evaluate
  val Compose = SchemeMap.compose

  fun Image (bdg : budget, phi : 'a map_sch) = SchemeMap.image bdg phi
  fun Pullback (bdg : budget, phi : 'a map_sch, sub : 'a sch) = SchemeMap.pullback bdg (phi, sub)
  fun IsInvertible (bdg : budget, phi : 'a map_sch) = SchemeMap.isInvertible bdg phi
  fun Graph (bdg : budget, phi : 'a map_sch) = SchemeMap.graph bdg phi
  fun BaseScheme (bdg : budget, phi : 'a map_sch) = SchemeMap.baseLocus bdg phi

  val LinearSystem = LinearSystem.complete
  val Sections = LinearSystem.sections
  val LinearSystemThroughPoints = LinearSystem.throughPointsWithMult
  val LinearSystemMap = LinearSystem.definingMap
end
