(* Typed Magma V2.30 resolution graph and splice diagram facade (`H125`:
   `GrphRes`, `GrphSpl`), dispatching directly to `ResGraph`.

   Implements: MAGMA_GRPH_RES where type grph_res = ResGraph.res_graph and type grph_spl = ResGraph.splice_diagram *)
structure MagmaGrphRes :>
  MAGMA_GRPH_RES
    where type grph_res = ResGraph.res_graph
    and type grph_spl = ResGraph.splice_diagram =
struct
  type budget = SchemeBudget.t
  type grph_res = ResGraph.res_graph
  type grph_spl = ResGraph.splice_diagram

  fun ResolutionGraph (bdg : budget, ac : 'a AlgClosure.closure,
                       args : {poly : 'a MPoly.mpoly, xVar : int, yVar : int}) =
    ResGraph.fromBivariateAtOrigin bdg (ac, args)

  fun ResolutionGraphFromNewtonPolygon (bdg : budget, np : NewtonPoly.polygon) =
    ResGraph.fromNewtonPolygon bdg np

  val Selfintersections = ResGraph.selfIntersections
  val Multiplicities = ResGraph.multiplicities
  val CanonicalClass = ResGraph.canonicalMultiplicities
  val CartanMatrix = ResGraph.intersectionMatrix
  val DeltaInvariant = ResGraph.deltaInvariant
  val MilnorNumber = ResGraph.milnorNumber
  val IsMinimal = ResGraph.isMinimal
  val MakeMinimal = ResGraph.makeMinimal
  val BlowupVertex = ResGraph.blowupVertex
  val BlowupEdge = ResGraph.blowupEdge
  val SpliceDiagram = ResGraph.spliceDiagram
  val EdgeDeterminant = ResGraph.edgeDeterminant
  val Linking = ResGraph.linkingNumber
  val IsRegular = ResGraph.isRegularSplice
end
