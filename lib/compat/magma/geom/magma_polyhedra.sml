(* Typed Magma V2.30 convex polytopes, cones, fans, and polyhedra facade
   (`H156`: `TorCon`, `TorFan`, `TorPol`), dispatching directly to `Cone`,
   `Polytope`, `Polyhedron`, and `MathTables.polytopeHook`.

   Implements: MAGMA_POLYHEDRA *)
structure MagmaPolyhedra :> MAGMA_POLYHEDRA =
struct
  val Cone = Cone.fromRays
  val ConeWithInequalities = Cone.fromInequalities
  val DualCone = Cone.dual
  val ConeRays = Cone.minimalRays
  val ConeInequalities = Cone.minimalInequalities
  val IsPointed = Cone.isPointed
  val IsSimplicialCone = Cone.isSimplicial
  val IsSmoothCone = Cone.isSmooth
  val IsGorensteinCone = Cone.isGorenstein
  val HilbertBasis = Cone.hilbertBasis
  val Fan = Cone.fan
  val IsCompleteFan = Cone.isCompleteFan
  val StarSubdivision = Cone.starSubdivision

  val Polytope = Polytope.fromVertices
  val PolytopeWithInequalities = Polytope.fromHalfspaces
  val Vertices = Polytope.vertices
  val Facets = Polytope.facets
  val Inequalities = Polytope.inequalities
  val Equations = Polytope.equations
  val Dimension = Polytope.dimension
  val fVector = Polytope.fVector
  val IsSimplicial = Polytope.isSimplicial
  val IsSimple = Polytope.isSimple
  val IsSmooth = Polytope.isSmooth
  val IsReflexive = Polytope.isReflexive
  val IsCanonical = Polytope.isCanonical
  val IsTerminal = Polytope.isTerminal
  val Polar = Polytope.polar
  val MinkowskiSum = Polytope.minkowskiSum
  val Meet = Polytope.intersection
  val NormalFan = Polytope.normalFan
  val Triangulation = Polytope.triangulation
  val Volume = Polytope.volume
  val Points = Polytope.points
  val InteriorPoints = Polytope.interiorPoints
  val BoundaryPoints = Polytope.boundaryPoints
  val EhrhartPolynomial = Polytope.ehrhartPolynomial
  val EhrhartDeltaVector = Polytope.hStarVector
  val EhrhartSeries = Polytope.ehrhartSeries
  val StandardSimplex = Polytope.simplex
  val CrossPolytope = Polytope.crossPolytope
  val Hypercube = Polytope.hypercube
  val ReflexivePolygon = Polytope.reflexivePolygon

  fun ReflexivePolytopeFromDatabase (cfg : MathData.config, dim : int, id : int)
        : Polytope.t option =
    Polytope.fromHook (MathTables.polytopeHook cfg) (dim, id)

  val Polyhedron = Polyhedron.fromVRep
  val PolyhedronWithInequalities = Polyhedron.fromHRep
  val Projection = Polyhedron.projection
end
