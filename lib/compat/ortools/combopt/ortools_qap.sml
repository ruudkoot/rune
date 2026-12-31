(* Shallow vendor-isolated Google OR-Tools v10.0 QAPLIB and QAP facade.

   Implements: ORTOOLS_QAP *)
structure OrToolsQap :> ORTOOLS_QAP =
struct
  datatype status = datatype Qap.status
  type qap_problem = Qap.problem
  type qap_solution = Qap.solution

  fun parseQap text = CombOptCodec.parseQap CombOptLimits.default text
  fun readQapFile path = CombOptIo.readQap CombOptLimits.default path

  fun optsFor (alg, iters) : Qap.options = {
    algorithm = alg,
    maxIterations = Int.max (1, iters),
    tabuMinTenure = 0,
    tabuMaxTenure = 0,
    numRestarts = 3,
    limits = CombOptLimits.default
  }

  fun solveExact prob = Qap.solve (optsFor (Qap.ExactCpSat, 20000)) prob
  fun solveExactMilp prob = Qap.solve (optsFor (Qap.ExactMilp, 20000)) prob
  fun solveTabu iters prob = Qap.solve (optsFor (Qap.RobustTabu, iters)) prob
  fun solveTabuWithRng iters rng prob = Qap.solveWithRng (optsFor (Qap.RobustTabu, iters)) rng prob

  fun evaluate pp = Qap.evaluate pp
  fun checkSolution (prob, sol) = Qap.checkSolution (prob, #permutation sol)
end
