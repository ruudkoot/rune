(* Explicit resource ceilings for Monte Carlo simulation, PDE grids, and XVA
   exposure engines in `lib/finance`.

   Implements: FINANCE_LIMITS *)
structure FinanceLimits :> FINANCE_LIMITS =
struct
  type t = {
    maxScenarioCells : IntInf.int,
    maxPaths : int,
    maxGridDates : int,
    maxPdeSpaceNodes : int,
    maxPdeTimeSteps : int,
    maxLsmDegree : int,
    maxBootstrapIters : int,
    maxCurvePillars : int
  }

  val default : t = {
    maxScenarioCells = IntInf.fromInt 25000000,
    maxPaths = 1000000,
    maxGridDates = 200000,
    maxPdeSpaceNodes = 50000,
    maxPdeTimeSteps = 50000,
    maxLsmDegree = 6,
    maxBootstrapIters = 120,
    maxCurvePillars = 512
  }

  val strict : t = {
    maxScenarioCells = IntInf.fromInt 2000000,
    maxPaths = 65536,
    maxGridDates = 16384,
    maxPdeSpaceNodes = 4096,
    maxPdeTimeSteps = 4096,
    maxLsmDegree = 4,
    maxBootstrapIters = 80,
    maxCurvePillars = 128
  }

  val unlimited : t = {
    maxScenarioCells = IntInf.* (IntInf.fromInt 1000000, IntInf.fromInt 1000),
    maxPaths = 100000000,
    maxGridDates = 10000000,
    maxPdeSpaceNodes = 500000,
    maxPdeTimeSteps = 500000,
    maxLsmDegree = 12,
    maxBootstrapIters = 500,
    maxCurvePillars = 8192
  }

  val zeroInf : IntInf.int = IntInf.fromInt 0

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      FinanceError.fail (FinanceError.LimitExceeded,
        "FinanceLimits." ^ name ^ " must be strictly positive, got " ^ Int.toString v)
    else ()

  fun checkPosIntInf (name : string, v : IntInf.int) : unit =
    if IntInf.<= (v, zeroInf) then
      FinanceError.fail (FinanceError.LimitExceeded,
        "FinanceLimits." ^ name ^ " must be strictly positive, got " ^ IntInf.toString v)
    else ()

  fun validate (lim : t) : unit =
    (checkPosIntInf ("maxScenarioCells", #maxScenarioCells lim);
     checkPosInt ("maxPaths", #maxPaths lim);
     checkPosInt ("maxGridDates", #maxGridDates lim);
     checkPosInt ("maxPdeSpaceNodes", #maxPdeSpaceNodes lim);
     checkPosInt ("maxPdeTimeSteps", #maxPdeTimeSteps lim);
     checkPosInt ("maxLsmDegree", #maxLsmDegree lim);
     checkPosInt ("maxBootstrapIters", #maxBootstrapIters lim);
     checkPosInt ("maxCurvePillars", #maxCurvePillars lim))
end
