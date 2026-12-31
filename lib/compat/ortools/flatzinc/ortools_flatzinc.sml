(* Shallow vendor-isolated Google OR-Tools v10.0 FlatZinc 2.0 facade.

   Implements: ORTOOLS_FLATZINC *)
structure OrToolsFlatZinc :> ORTOOLS_FLATZINC =
struct
  type model = FlatZinc.model
  type solution = FlatZinc.solution
  datatype sol_val = datatype FlatZinc.sol_val
  type options = CpSolver.options

  val defaultOptions : options = CpSolver.defaultOptions

  val parse = FlatZinc.parse
  val parseFile = CpSatIo.readFlatZinc
  val solve = FlatZinc.solve
  val solveString = FlatZinc.solveString

  fun solveFile (opts : options) (path : string) : solution =
    FlatZinc.solve opts (CpSatIo.readFlatZinc (#limits opts) path)

  val checkSolution = FlatZinc.checkSolution
  val formatSolution = FlatZinc.formatSolution
end
