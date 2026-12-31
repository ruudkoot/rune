(* Shallow vendor-isolated Google OR-Tools v10.0 `CpSolver` facade.

   Implements: ORTOOLS_CP_SOLVER *)
structure OrToolsCpSolver :> ORTOOLS_CP_SOLVER =
struct
  structure E = CpSatError

  datatype status = datatype CpSolver.status
  datatype callback_action = datatype CpSolver.callback_action

  type parameters = CpSolver.options
  type response = CpSolver.response

  val defaultParameters : parameters = CpSolver.defaultOptions

  fun solve (params : parameters) (m : OrToolsCpModel.t) : response =
    CpSolver.solve params (OrToolsCpModel.toCpModel m)

  fun solveDefault (m : OrToolsCpModel.t) : response =
    CpSolver.solve defaultParameters (OrToolsCpModel.toCpModel m)

  fun solveWithCallback (params : parameters)
                        (cb : IntInf.int vector * real -> callback_action)
                        (m : OrToolsCpModel.t) : response =
    CpSolver.solveWithCallback params cb (OrToolsCpModel.toCpModel m)

  fun enumerateAllSolutions (params : parameters)
                            (cb : IntInf.int vector -> callback_action)
                            (m : OrToolsCpModel.t) : response =
    CpSolver.enumerateAllSolutions params cb (OrToolsCpModel.toCpModel m)

  fun value (resp : response, v : OrToolsCpModel.int_var) : IntInf.int =
    let
      val sol = #solution resp
      val idx = CpModel.litVar v
    in
      if idx < 0 orelse idx >= Vector.length sol then
        E.fail (E.InvalidVar, "OrToolsCpSolver.value: variable index " ^ Int.toString idx ^ " out of solution range")
      else
        CpModelChecker.evalVarRef (v, sol)
    end

  fun booleanValue (resp : response, b : OrToolsCpModel.bool_var) : bool =
    let
      val sol = #solution resp
      val idx = CpModel.litVar b
    in
      if idx < 0 orelse idx >= Vector.length sol then
        E.fail (E.InvalidVar, "OrToolsCpSolver.booleanValue: literal index " ^ Int.toString idx ^ " out of solution range")
      else
        CpModelChecker.evalLiteral (b, sol)
    end

  fun objectiveValue (resp : response) : real = #objectiveValue resp
  fun bestObjectiveBound (resp : response) : real = #bestObjectiveBound resp
  val statusName = CpSolver.statusToString

  fun sufficientAssumptionsForInfeasibility (resp : response) : OrToolsCpModel.bool_var list =
    Vector.foldr (op ::) [] (#sufficientAssumptions resp)
end
