(* Shallow vendor-isolated Google OR-Tools v10.0 BOP 0-1 optimizer facade.

   Implements: ORTOOLS_BOP *)
structure OrToolsBop :> ORTOOLS_BOP =
struct
  type problem = Bop.problem
  type options = Bop.options
  type solution = Bop.solution
  datatype status = datatype Bop.status

  type builder = {
    name : string,
    numVars : int,
    varNamesRev : string list,
    consRev : Bop.constraint list,
    objective : Bop.objective option,
    assignment : Bop.lit vector option,
    originalNumVars : int option
  }

  val defaultOptions : options = Bop.defaultOptions
  val posLit = Bop.posLit
  val negLit = Bop.negLit

  fun newBuilder (name : string) : builder = {
    name = name,
    numVars = 0,
    varNamesRev = [],
    consRev = [],
    objective = NONE,
    assignment = NONE,
    originalNumVars = NONE
  }

  fun addVariable (vname : string) (b : builder) : int * builder =
    let
      val idx = #numVars b
      val nm = if vname = "" then "x" ^ Int.toString idx else vname
    in
      (idx,
       {name = #name b,
        numVars = idx + 1,
        varNamesRev = nm :: #varNamesRev b,
        consRev = #consRev b,
        objective = #objective b,
        assignment = #assignment b,
        originalNumVars = #originalNumVars b})
    end

  fun addConstraint ({name, literals, coefficients, lowerBound, upperBound} : {
        name : string,
        literals : Bop.lit list,
        coefficients : IntInf.int list,
        lowerBound : IntInf.int option,
        upperBound : IntInf.int option
      }) (b : builder) : builder =
    let
      val con : Bop.constraint = {
        name = name,
        literals = Vector.fromList literals,
        coefficients = Vector.fromList coefficients,
        lowerBound = lowerBound,
        upperBound = upperBound
      }
    in
      {name = #name b,
       numVars = #numVars b,
       varNamesRev = #varNamesRev b,
       consRev = con :: #consRev b,
       objective = #objective b,
       assignment = #assignment b,
       originalNumVars = #originalNumVars b}
    end

  fun setObjective ({literals, coefficients, offset, scalingFactor} : {
        literals : Bop.lit list,
        coefficients : IntInf.int list,
        offset : real,
        scalingFactor : real
      }) (b : builder) : builder = {
    name = #name b,
    numVars = #numVars b,
    varNamesRev = #varNamesRev b,
    consRev = #consRev b,
    objective = SOME {
      literals = Vector.fromList literals,
      coefficients = Vector.fromList coefficients,
      offset = offset,
      scalingFactor = scalingFactor
    },
    assignment = #assignment b,
    originalNumVars = #originalNumVars b
  }

  fun setAssignment (lits : Bop.lit list) (b : builder) : builder = {
    name = #name b,
    numVars = #numVars b,
    varNamesRev = #varNamesRev b,
    consRev = #consRev b,
    objective = #objective b,
    assignment = SOME (Vector.fromList lits),
    originalNumVars = #originalNumVars b
  }

  fun setOriginalNumVars (n : int) (b : builder) : builder = {
    name = #name b,
    numVars = #numVars b,
    varNamesRev = #varNamesRev b,
    consRev = #consRev b,
    objective = #objective b,
    assignment = #assignment b,
    originalNumVars = SOME n
  }

  fun build (b : builder) : problem = {
    name = #name b,
    numVars = #numVars b,
    varNames = Vector.fromList (List.rev (#varNamesRev b)),
    constraints = List.rev (#consRev b),
    objective = #objective b,
    assignment = #assignment b,
    originalNumVars = #originalNumVars b
  }

  val solve = Bop.solve
  fun solveDefault (prob : problem) : solution = Bop.solve defaultOptions prob
  val checkSolution = Bop.checkSolution
  val objectiveValue = Bop.objectiveValue
  val statusToString = Bop.statusToString
  val encodeProblem = CpSatProto.encodeBooleanProblem
  val decodeProblem = CpSatProto.decodeBooleanProblem
  val exportToFile = CpSatIo.writeBooleanProblem
  val importFromFile = CpSatIo.readBooleanProblem
end
