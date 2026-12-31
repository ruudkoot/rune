(* Shallow vendor-isolated Google OR-Tools v10.0 `packing` facade.

   Implements: ORTOOLS_PACKING *)
structure OrToolsPacking :> ORTOOLS_PACKING =
struct
  datatype status = datatype BinPack.status
  type vbp_problem = BinPack.vbp_problem
  type vbp_item = BinPack.vbp_item
  type arc_flow_graph = BinPack.arc_flow_graph
  type vbp_solution = BinPack.vbp_solution
  type pack2d_problem = BinPack.pack2d_problem
  type pack2d_solution = BinPack.pack2d_solution

  fun createVbpProblem {name, resourceCapacity, maxBins, costPerBin} : vbp_problem =
    let
      val prob : vbp_problem = {
        name = name,
        resourceCapacity = resourceCapacity,
        resourceNames = Vector.fromList [],
        items = Vector.fromList [],
        maxBins = maxBins,
        costPerBin = costPerBin
      }
      val () = BinPack.validateVbpProblem CombOptLimits.default prob
    in prob end

  fun addVbpItem (it : vbp_item) (prob : vbp_problem) : vbp_problem =
    let
      val prob' : vbp_problem = {
        name = #name prob,
        resourceCapacity = #resourceCapacity prob,
        resourceNames = #resourceNames prob,
        items = Vector.concat [#items prob, Vector.fromList [it]],
        maxBins = #maxBins prob,
        costPerBin = #costPerBin prob
      }
      val () = BinPack.validateVbpProblem CombOptLimits.default prob'
    in prob' end

  fun buildArcFlowGraph prob = BinPack.buildArcFlowGraph CombOptLimits.default prob

  fun solveVectorBinPackingWithArcFlow prob = BinPack.solveVbp BinPack.defaultVbpOptions prob

  fun solveVectorBinPackingWithBackend backend prob =
    BinPack.solveVbp {backend = backend, limits = CombOptLimits.default} prob

  fun checkVbpSolution (prob, sol) = BinPack.checkVbpSolution (prob, #bins sol)

  fun parseVbp text = CombOptCodec.parseVbp CombOptLimits.default text
  fun encodeVbpProblemProto prob = CombOptProto.encodeVbpProblem prob
  fun decodeVbpProblemProto bytes = CombOptProto.decodeVbpProblem CombOptLimits.default bytes
  fun encodeVbpSolutionProto sol = CombOptProto.encodeVbpSolution sol
  fun decodeVbpSolutionProto bytes = CombOptProto.decodeVbpSolution CombOptLimits.default bytes

  fun solvePack2d prob = BinPack.solve2d BinPack.defaultPack2dOptions prob
  fun checkPack2dSolution (prob, sol) = BinPack.check2dSolution (prob, #placements sol)
  fun parsePack2d (inst, text) = CombOptCodec.parsePack2d CombOptLimits.default inst text
  fun encodePack2dProblemProto prob = CombOptProto.encodePack2dProblem prob
  fun decodePack2dProblemProto bytes = CombOptProto.decodePack2dProblem CombOptLimits.default bytes
end
