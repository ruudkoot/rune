(* Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`),
   dispatching directly to `SimplicialCpx`.

   Implements: MAGMA_SMP_CPX *)
structure MagmaSmpCpx :> MAGMA_SMP_CPX =
struct
  val SimplicialComplex = SimplicialCpx.fromFacets
  val Facets = SimplicialCpx.facets
  val Vertices = SimplicialCpx.vertices
  val Dimension = SimplicialCpx.dimension
  val Faces = SimplicialCpx.facesOfDim
  val fVector = SimplicialCpx.fVector
  val hVector = SimplicialCpx.hVector
  val EulerCharacteristic = SimplicialCpx.eulerCharacteristic
  val IsPure = SimplicialCpx.isPure
  val IsFlagComplex = SimplicialCpx.isFlagComplex
  val IsCohenMacaulay = SimplicialCpx.isCohenMacaulay

  val Link = SimplicialCpx.link
  val Star = SimplicialCpx.star
  val Prune = SimplicialCpx.deletion
  val Cone = SimplicialCpx.cone
  val Suspension = SimplicialCpx.suspension
  val Join = SimplicialCpx.join
  val Product = SimplicialCpx.product
  val BarycentricSubdivision = SimplicialCpx.barycentricSubdivision
  val AlexanderDual = SimplicialCpx.alexanderDual
  val Simplex = SimplicialCpx.simplex
  val Sphere = SimplicialCpx.sphere
  val Torus = SimplicialCpx.torus
  val RealProjectivePlane = SimplicialCpx.realProjectivePlane
  val KleinBottle = SimplicialCpx.kleinBottle
  val LensSpace = SimplicialCpx.lensSpace
  val OrderComplex = SimplicialCpx.orderComplex
  val FlagComplex = SimplicialCpx.flagComplex

  val BoundaryMatrix = SimplicialCpx.boundaryDenseZ
  val SparseBoundaryMatrix = SimplicialCpx.boundarySparseZ
  val Homology = SimplicialCpx.homologyZ
  val ReducedHomology = SimplicialCpx.reducedHomologyZ
  val Cohomology = SimplicialCpx.cohomologyZ
  fun HomologyField (fctx : 'a RingCtx.field_ctx, c : SimplicialCpx.t, k : int) =
    SimplicialCpx.homologyField fctx (c, k)
  val BettiNumbers = SimplicialCpx.bettiNumbersZ
  val SimplicialMap = SimplicialCpx.simplicialMap
  val InducedHomology = SimplicialCpx.inducedHomologyZ
end
