(* Shallow vendor-isolated Google OR-Tools v10.0 `SetCover` facade.

   Implements: ORTOOLS_SET_COVER *)
structure OrToolsSetCover :> ORTOOLS_SET_COVER =
struct
  type model = SetCover.model
  type capacity_constraint = SetCover.capacity_constraint
  type solution = SetCover.solution
  datatype status = datatype SetCover.status

  fun createModel name = SetCover.withName (name, SetCover.empty ())
  fun addSubset spec m = SetCover.addSubset spec m
  fun addCapacityConstraint cap m = SetCover.addCapacityConstraint cap m

  fun parseOrlibScp text = CombOptCodec.parseSetCoverOrlib CombOptLimits.default text
  fun parseOrlibRail text = CombOptCodec.parseSetCoverRail CombOptLimits.default text

  fun optsFor (k, iters) : SetCover.options = {
    solver = k,
    maxIterations = Int.max (1, iters),
    glsLambda = #glsLambda SetCover.defaultOptions,
    tabuTenure = #tabuTenure SetCover.defaultOptions,
    pruneAfter = true,
    cft = SetCover.defaultCftOptions,
    limits = CombOptLimits.default
  }

  fun solveGreedy m = SetCover.solve (optsFor (SetCover.Greedy, 1000)) m
  fun solveLazyElementDegree m = SetCover.solve (optsFor (SetCover.LazyElementDegree, 1000)) m
  fun solveElementDegreeScaledGreedy m = SetCover.solve (optsFor (SetCover.ElementDegreeScaledGreedy, 1000)) m
  fun solveSteepestSearch m = SetCover.solve (optsFor (SetCover.SteepestSearch, 200)) m
  fun solveGuidedLocalSearch iters m = SetCover.solve (optsFor (SetCover.GuidedLocalSearch, iters)) m
  fun solveGuidedTabuSearch iters m = SetCover.solve (optsFor (SetCover.GuidedTabuSearch, iters)) m
  fun solveCft m = SetCover.solve (optsFor (SetCover.Cft, 500)) m
  fun solveMip m = SetCover.solve (optsFor (SetCover.ExactMilp, 20000)) m
  fun solveCpSat m = SetCover.solve (optsFor (SetCover.ExactCpSat, 20000)) m

  fun encodeModelProto m = CombOptProto.encodeSetCoverProto m
  fun decodeModelProto b = CombOptProto.decodeSetCoverProto CombOptLimits.default b
  fun encodeSolutionProto ns = CombOptProto.encodeSetCoverSolution ns
  fun decodeSolutionProto b = CombOptProto.decodeSetCoverSolution CombOptLimits.default b

  fun checkSolution (m, sol) = SetCover.checkSolution (m, #selected sol)
end
