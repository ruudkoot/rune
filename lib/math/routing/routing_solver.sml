(* Unified vehicle routing solver with 16 first-solution strategies, 26 local
   search neighborhood operators, and 5 deterministic metaheuristics.

   Implements: ROUTING_SOLVER *)
structure RoutingSolver :> ROUTING_SOLVER =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure I = RoutingIndex
  structure M = RoutingModel
  structure S = RoutingSched
  structure C = RoutingChecker
  structure F = RoutingFirstSol
  structure Ls = RoutingLs
  structure Ils = RoutingIls

  val z0 : IntInf.int = IntInf.fromInt 0

  datatype status =
      NotSolved
    | Optimal
    | Success
    | PartialLocalOptNotReached
    | Fail
    | FailLimit
    | Invalid
    | Infeasible

  datatype first_solution_strategy =
      Automatic
    | PathCheapestArc
    | PathMostConstrainedArc
    | EvaluatorStrategy
    | Savings
    | ParallelSavings
    | Sweep
    | Christofides
    | AllUnperformed
    | BestInsertion
    | ParallelCheapestInsertion
    | SequentialCheapestInsertion
    | LocalCheapestInsertion
    | LocalCheapestCostInsertion
    | GlobalCheapestArc
    | LocalCheapestArc
    | FirstUnboundMinValue

  datatype metaheuristic =
      MetaAutomatic
    | GreedyDescent
    | GuidedLocalSearch
    | SimulatedAnnealing
    | TabuSearch
    | GenericTabuSearch
    | IteratedLocalSearch

  type ls_operators = Ls.operators

  datatype cooling_schedule =
      ExponentialCooling
    | LinearCooling

  datatype ils_ruin =
      SisrRuin of {maxSequenceSize : int, avgRemovedVisits : int, bypassFactor : real}
    | RandomWalkRuin of {numRemovedVisits : int}
    | SpatiallyCloseRoutesRuin of {numRuinedRoutes : int}
    | WorstRemovalRuin of {numRemovedVisits : int}

  datatype ils_recreate =
      BlinkInsertion of {blinkRate : real}
    | RegretInsertion of {k : int}
    | LocalCheapestRecreate
    | GlobalCheapestRecreate

  datatype ils_acceptance =
      GreedyAcceptance of {lateAcceptanceWindow : int}
    | SimulatedAnnealingAcceptance of {
        cooling : cooling_schedule,
        initialTemp : real,
        finalTemp : real,
        automaticTemp : bool
      }
    | ThresholdAcceptance of {
        cooling : cooling_schedule,
        initialThreshold : real,
        finalThreshold : real
      }
    | RecordToRecordAcceptance of {deviation : IntInf.int}

  type ils_options = {
    ruinStrategies : ils_ruin list,
    recreate : ils_recreate,
    improvePerturbed : bool,
    acceptance : ils_acceptance,
    maxIterations : int
  }

  type search_parameters = {
    firstSolution : first_solution_strategy,
    metaheuristic : metaheuristic,
    operators : ls_operators,
    ils : ils_options option,
    glsLambda : real,
    glsResetOnNewBest : bool,
    saInitialTemp : real,
    saFinalTemp : real,
    tabuTenure : int,
    christofidesUseMinMatching : bool,
    useCpSat : bool,
    maxLsSteps : int,
    maxSolutions : int,
    seed : Word64.word,
    limits : L.t
  }

  type solution = {
    status : status,
    routes : int list vector,
    unperformed : int list,
    totalCost : IntInf.int,
    costs : C.cost_breakdown,
    schedules : C.dim_schedule list,
    lsSteps : int,
    solutionsFound : int
  }

  val defaultOperators : ls_operators = Ls.defaultOperators
  val allOperatorsOff : ls_operators = Ls.allOperatorsOff

  val defaultIlsOptions : ils_options = {
    ruinStrategies = [
      SisrRuin {maxSequenceSize = 8, avgRemovedVisits = 6, bypassFactor = 0.01},
      WorstRemovalRuin {numRemovedVisits = 5}
    ],
    recreate = BlinkInsertion {blinkRate = 0.01},
    improvePerturbed = true,
    acceptance = SimulatedAnnealingAcceptance {
      cooling = ExponentialCooling,
      initialTemp = 50.0,
      finalTemp = 0.1,
      automaticTemp = true
    },
    maxIterations = 25
  }

  val defaultParameters : search_parameters = {
    firstSolution = Automatic,
    metaheuristic = GuidedLocalSearch,
    operators = defaultOperators,
    ils = NONE,
    glsLambda = 0.1,
    glsResetOnNewBest = false,
    saInitialTemp = 0.0,
    saFinalTemp = 0.0,
    tabuTenure = 7,
    christofidesUseMinMatching = true,
    useCpSat = false,
    maxLsSteps = 4000,
    maxSolutions = 500,
    seed = 0w42,
    limits = L.default
  }

  fun statusToString st =
    case st of
      NotSolved => "NotSolved"
    | Optimal => "Optimal"
    | Success => "Success"
    | PartialLocalOptNotReached => "PartialLocalOptNotReached"
    | Fail => "Fail"
    | FailLimit => "FailLimit"
    | Invalid => "Invalid"
    | Infeasible => "Infeasible"

  fun strategyToString st =
    case st of
      Automatic => "Automatic"
    | PathCheapestArc => "PathCheapestArc"
    | PathMostConstrainedArc => "PathMostConstrainedArc"
    | EvaluatorStrategy => "EvaluatorStrategy"
    | Savings => "Savings"
    | ParallelSavings => "ParallelSavings"
    | Sweep => "Sweep"
    | Christofides => "Christofides"
    | AllUnperformed => "AllUnperformed"
    | BestInsertion => "BestInsertion"
    | ParallelCheapestInsertion => "ParallelCheapestInsertion"
    | SequentialCheapestInsertion => "SequentialCheapestInsertion"
    | LocalCheapestInsertion => "LocalCheapestInsertion"
    | LocalCheapestCostInsertion => "LocalCheapestCostInsertion"
    | GlobalCheapestArc => "GlobalCheapestArc"
    | LocalCheapestArc => "LocalCheapestArc"
    | FirstUnboundMinValue => "FirstUnboundMinValue"

  fun metaheuristicToString mh =
    case mh of
      MetaAutomatic => "Automatic"
    | GreedyDescent => "GreedyDescent"
    | GuidedLocalSearch => "GuidedLocalSearch"
    | SimulatedAnnealing => "SimulatedAnnealing"
    | TabuSearch => "TabuSearch"
    | GenericTabuSearch => "GenericTabuSearch"
    | IteratedLocalSearch => "IteratedLocalSearch"

  val zeroBreakdown : C.cost_breakdown = {
    arcCost = z0,
    fixedCost = z0,
    disjunctionPenalty = z0,
    spanCost = z0,
    globalSpanCost = z0,
    softBoundCost = z0,
    piecewiseCost = z0,
    totalCost = z0
  }

  fun emptySolution (nv : int, st : status, steps : int, sols : int) : solution = {
    status = st,
    routes = Vector.tabulate (nv, fn _ => []),
    unperformed = [],
    totalCost = z0,
    costs = zeroBreakdown,
    schedules = [],
    lsSteps = steps,
    solutionsFound = sols
  }

  fun toFirstStrategy (st : first_solution_strategy) : F.strategy =
    case st of
      Automatic => F.Automatic
    | PathCheapestArc => F.PathCheapestArc
    | PathMostConstrainedArc => F.PathMostConstrainedArc
    | EvaluatorStrategy => F.EvaluatorStrategy
    | Savings => F.Savings
    | ParallelSavings => F.ParallelSavings
    | Sweep => F.Sweep
    | Christofides => F.Christofides
    | AllUnperformed => F.AllUnperformed
    | BestInsertion => F.BestInsertion
    | ParallelCheapestInsertion => F.ParallelCheapestInsertion
    | SequentialCheapestInsertion => F.SequentialCheapestInsertion
    | LocalCheapestInsertion => F.LocalCheapestInsertion
    | LocalCheapestCostInsertion => F.LocalCheapestCostInsertion
    | GlobalCheapestArc => F.GlobalCheapestArc
    | LocalCheapestArc => F.LocalCheapestArc
    | FirstUnboundMinValue => F.FirstUnboundMinValue

  fun toCooling ExponentialCooling = Ils.ExponentialCooling
    | toCooling LinearCooling = Ils.LinearCooling

  fun toIlsRuin r =
    case r of
      SisrRuin x => Ils.SisrRuin x
    | RandomWalkRuin x => Ils.RandomWalkRuin x
    | SpatiallyCloseRoutesRuin x => Ils.SpatiallyCloseRoutesRuin x
    | WorstRemovalRuin x => Ils.WorstRemovalRuin x

  fun toIlsRecreate r =
    case r of
      BlinkInsertion x => Ils.BlinkInsertion x
    | RegretInsertion x => Ils.RegretInsertion x
    | LocalCheapestRecreate => Ils.LocalCheapestRecreate
    | GlobalCheapestRecreate => Ils.GlobalCheapestRecreate

  fun toIlsAccept a =
    case a of
      GreedyAcceptance x => Ils.GreedyAcceptance x
    | SimulatedAnnealingAcceptance {cooling, initialTemp, finalTemp, automaticTemp} =>
        Ils.SimulatedAnnealingAcceptance {
          cooling = toCooling cooling,
          initialTemp = initialTemp,
          finalTemp = finalTemp,
          automaticTemp = automaticTemp
        }
    | ThresholdAcceptance {cooling, initialThreshold, finalThreshold} =>
        Ils.ThresholdAcceptance {
          cooling = toCooling cooling,
          initialThreshold = initialThreshold,
          finalThreshold = finalThreshold
        }
    | RecordToRecordAcceptance x => Ils.RecordToRecordAcceptance x

  fun buildSolutionFromEval (st : status, routes : int list vector, ev : S.eval_solution,
                             steps : int, sols : int) : solution =
    let
      val scheds =
        List.map (fn (dr : S.dim_result) => {
          dimension = #name dr,
          cumuls = #cumuls dr,
          breakStarts = #breakStarts dr
        }) (#dimResults ev)
      val costs : C.cost_breakdown = {
        arcCost = #arcCost ev,
        fixedCost = #fixedCost ev,
        disjunctionPenalty = #disjunctionPenalty ev,
        spanCost = #spanCost ev,
        globalSpanCost = #globalSpanCost ev,
        softBoundCost = #softBoundCost ev,
        piecewiseCost = #piecewiseCost ev,
        totalCost = #totalCost ev
      }
    in
      {
        status = st,
        routes = routes,
        unperformed = #unperformed ev,
        totalCost = #totalCost ev,
        costs = costs,
        schedules = scheds,
        lsSteps = steps,
        solutionsFound = sols
      }
    end

  fun validateParams (params : search_parameters) : bool =
    let
      val () = L.validate (#limits params)
    in
      #maxLsSteps params >= 0
      andalso #maxSolutions params > 0
      andalso #tabuTenure params >= 1
      andalso Real.isFinite (#glsLambda params)
      andalso #glsLambda params > 0.0
      andalso Real.isFinite (#saInitialTemp params)
      andalso Real.isFinite (#saFinalTemp params)
    end

  fun checkStructuralInfeasibility (mv : M.model_view) : bool =
    (* Quick sound infeasibility detection for impossible single-node windows or P&D disjoint vehicle masks *)
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val pds = #pickupDeliveries mv
      val disjs = #disjunctions mv
      val inOptDisj = Array.array (I.numIndices idx, false)
      val () =
        Vector.app (fn (dj : M.disjunction) =>
          if Option.isSome (#penalty dj) orelse List.length (#indices dj) > 1 then
            List.app (fn u => Array.update (inOptDisj, u, true)) (#indices dj)
          else ()) disjs
      (* Check if any mandatory P&D pair has zero common allowed vehicles *)
      val badPd =
        Vector.exists (fn (pd : M.pickup_delivery) =>
          let
            val p = #pickup pd
            val d = #delivery pd
            val mand = not (Array.sub (inOptDisj, p)) orelse not (Array.sub (inOptDisj, d))
            fun hasCommon v =
              if v >= nv then false
              else (S.vehicleAllowed (mv, p, v) andalso S.vehicleAllowed (mv, d, v)) orelse hasCommon (v + 1)
          in
            mand andalso not (hasCommon 0)
          end) pds
    in
      badPd
    end

  fun runMetaheuristic (mv : M.model_view, params : search_parameters,
                        initRoutes : int list vector, initEval : S.eval_solution) : solution =
    let
      val lim = #limits params
      val effMaxSteps = Int.min (#maxLsSteps params, #maxLsSteps lim)
      val effMaxSols = Int.min (#maxSolutions params, #maxSolutions lim)
      val rng0 = Random.fromSeed (#seed params)
    in
      if effMaxSteps <= 0 orelse effMaxSols <= 1 then
        buildSolutionFromEval (Success, initRoutes, initEval, 0, 1)
      else
        let
          val useIls =
            #metaheuristic params = IteratedLocalSearch orelse Option.isSome (#ils params)
          val res =
            if useIls then
              let
                val io = case #ils params of SOME x => x | NONE => defaultIlsOptions
                val effIters = Int.min (Int.max (1, #maxIterations io), #maxIlsIters lim)
              in
                Ils.run (mv, {
                  ruinStrategies = List.map toIlsRuin (#ruinStrategies io),
                  recreate = toIlsRecreate (#recreate io),
                  improvePerturbed = #improvePerturbed io,
                  acceptance = toIlsAccept (#acceptance io),
                  operators = #operators params,
                  maxIterations = effIters,
                  maxLsSteps = effMaxSteps,
                  maxSolutions = effMaxSols,
                  rng = rng0
                }, initRoutes, initEval)
              end
            else
              let
                val lsMeta =
                  case #metaheuristic params of
                    MetaAutomatic =>
                      if Vector.length (I.visitIndices (#index mv)) <= 12 then Ls.GreedyDescent
                      else Ls.GuidedLocalSearch
                  | GreedyDescent => Ls.GreedyDescent
                  | GuidedLocalSearch => Ls.GuidedLocalSearch
                  | SimulatedAnnealing => Ls.SimulatedAnnealing
                  | TabuSearch => Ls.TabuSearch
                  | GenericTabuSearch => Ls.TabuSearch
                  | IteratedLocalSearch => Ls.GuidedLocalSearch
              in
                Ls.improve (mv, {
                  meta = lsMeta,
                  operators = #operators params,
                  glsLambda = #glsLambda params,
                  glsResetOnNewBest = #glsResetOnNewBest params,
                  saInitialTemp = #saInitialTemp params,
                  saFinalTemp = #saFinalTemp params,
                  tabuTenure = #tabuTenure params,
                  maxSteps = effMaxSteps,
                  maxSolutions = effMaxSols,
                  rng = rng0
                }, initRoutes, initEval)
              end
          val st =
            if #reachedLocalOpt res then Success
            else PartialLocalOptNotReached
        in
          buildSolutionFromEval (st, #routes res, #eval res, #steps res, #solutionsFound res)
        end
    end

  fun solveFromRoutes (params : search_parameters) (model : M.t, initRoutes : int list vector) : solution =
    let
      val mv = M.inspect model
      val nv = I.numVehicles (#index mv)
    in
      if not (validateParams params) then emptySolution (nv, Invalid, 0, 0)
      else
        case S.evaluateSolution (mv, initRoutes) of
          NONE => emptySolution (nv, Invalid, 0, 0)
        | SOME ev => runMetaheuristic (mv, params, initRoutes, ev)
    end

  fun solveWithSat (satHook : (M.t -> solution option) option)
                   (params : search_parameters)
                   (model : M.t) : solution =
    let
      val mv = M.inspect model
      val nv = I.numVehicles (#index mv)
      val lim = #limits params
    in
      if not (validateParams params) then emptySolution (nv, Invalid, 0, 0)
      else if I.numNodes (#index mv) > #maxNodes lim
              orelse nv > #maxVehicles lim
              orelse Vector.length (#dimensions mv) > #maxDimensions lim
              orelse Vector.length (#disjunctions mv) > #maxDisjunctions lim then
        E.fail (E.LimitExceeded, "model exceeds search_parameters.limits")
      else if checkStructuralInfeasibility mv then
        emptySolution (nv, Infeasible, 0, 0)
      else
        let
          val satResult =
            if #useCpSat params then
              (case satHook of
                 SOME f => f model
               | NONE => NONE)
            else NONE
        in
          case satResult of
            SOME sol =>
              (case #status sol of
                 Optimal => sol
               | Infeasible => sol
               | Success => sol
               | Invalid => sol
               | PartialLocalOptNotReached =>
                   (* Polish feasible CP-SAT incumbent with local search when budget permits *)
                   (case S.evaluateSolution (mv, #routes sol) of
                      NONE => sol
                    | SOME ev =>
                        let
                          val polished = runMetaheuristic (mv, params, #routes sol, ev)
                        in
                          if IntInf.< (#totalCost polished, #totalCost sol) then
                            {
                              status = #status polished,
                              routes = #routes polished,
                              unperformed = #unperformed polished,
                              totalCost = #totalCost polished,
                              costs = #costs polished,
                              schedules = #schedules polished,
                              lsSteps = #lsSteps sol + #lsSteps polished,
                              solutionsFound = #solutionsFound sol + #solutionsFound polished
                            }
                          else sol
                        end)
               | Fail =>
                   (case F.solve (mv, #christofidesUseMinMatching params, toFirstStrategy (#firstSolution params)) of
                      NONE => sol
                    | SOME (initRoutes, initEval) => runMetaheuristic (mv, params, initRoutes, initEval))
               | FailLimit =>
                   (case F.solve (mv, #christofidesUseMinMatching params, toFirstStrategy (#firstSolution params)) of
                      NONE => sol
                    | SOME (initRoutes, initEval) => runMetaheuristic (mv, params, initRoutes, initEval))
               | NotSolved =>
                   (case F.solve (mv, #christofidesUseMinMatching params, toFirstStrategy (#firstSolution params)) of
                      NONE => emptySolution (nv, Fail, 0, 0)
                    | SOME (initRoutes, initEval) => runMetaheuristic (mv, params, initRoutes, initEval)))
          | NONE =>
              (case F.solve (mv, #christofidesUseMinMatching params, toFirstStrategy (#firstSolution params)) of
                 NONE => emptySolution (nv, Fail, 0, 0)
               | SOME (initRoutes, initEval) => runMetaheuristic (mv, params, initRoutes, initEval))
        end
    end

  fun solve (params : search_parameters) (model : M.t) : solution =
    solveWithSat NONE params model
end
