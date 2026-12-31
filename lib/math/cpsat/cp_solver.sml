(* Lazy-Clause-Generation (LCG) hybrid CP-SAT solver over `CpModel.t`.

   Implements: CP_SOLVER *)
structure CpSolver :> CP_SOLVER =
struct
  structure M = CpModel
  structure E = CpSatError
  structure L = CpSatLimits

  datatype status =
      Unknown
    | ModelInvalid
    | Feasible
    | Infeasible
    | Optimal

  datatype search_branching =
      AutomaticSearch
    | FixedSearch
    | PortfolioSearch

  datatype callback_action =
      Continue
    | Stop

  type options = {
    presolve : bool,
    symmetry : bool,
    probing : bool,
    useLp : bool,
    useCuts : bool,
    maxCutRounds : int,
    searchBranching : search_branching,
    enumerateAllSolutions : bool,
    maxSolutions : int option,
    fillTightenedDomains : bool,
    randomSeed : Word64.word,
    limits : CpSatLimits.t
  }

  val defaultOptions : options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w1,
    limits = L.default
  }

  type portfolio_options = CpPortfolio.portfolio_options

  val defaultPortfolioOptions : portfolio_options = CpPortfolio.defaultPortfolioOptions

  type stats = {
    numIntegers : IntInf.int,
    numBooleans : IntInf.int,
    numFixedBooleans : IntInf.int,
    numConflicts : IntInf.int,
    numBranches : IntInf.int,
    numBinaryPropagations : IntInf.int,
    numIntegerPropagations : IntInf.int,
    numRestarts : IntInf.int,
    numLpIterations : IntInf.int,
    numCutsAdded : int
  }

  type response = {
    status : status,
    solution : IntInf.int vector,
    objectiveValue : real,
    bestObjectiveBound : real,
    innerObjectiveValue : IntInf.int option,
    innerObjectiveLowerBound : IntInf.int option,
    additionalSolutions : IntInf.int vector vector,
    tightenedVariables : CpModel.int_var vector,
    sufficientAssumptions : CpModel.lit vector,
    solutionInfo : string,
    stats : stats
  }

  val zero : IntInf.int = IntInf.fromInt 0

  val emptyStats : stats = {
    numIntegers = zero,
    numBooleans = zero,
    numFixedBooleans = zero,
    numConflicts = zero,
    numBranches = zero,
    numBinaryPropagations = zero,
    numIntegerPropagations = zero,
    numRestarts = zero,
    numLpIterations = zero,
    numCutsAdded = 0
  }

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun statusToString (st : status) : string =
    case st of
      Unknown => "UNKNOWN"
    | ModelInvalid => "MODEL_INVALID"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | Optimal => "OPTIMAL"

  fun mapBranching (b : search_branching) : CpEngine.search_branching =
    case b of
      AutomaticSearch => CpEngine.AutomaticSearch
    | FixedSearch => CpEngine.FixedSearch
    | PortfolioSearch => CpEngine.PortfolioSearch

  fun mapStatus (s : CpEngine.solve_status) : status =
    case s of
      CpEngine.StatusUnknown => Unknown
    | CpEngine.StatusFeasible => Feasible
    | CpEngine.StatusInfeasible => Infeasible
    | CpEngine.StatusOptimal => Optimal

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
      val () =
        if #maxCutRounds opts < 0 then
          E.fail (E.InvalidConfig, "maxCutRounds must be non-negative")
        else ()
      val () =
        case #maxSolutions opts of
          SOME k =>
            if k <= 0 then E.fail (E.InvalidConfig, "maxSolutions must be positive")
            else ()
        | NONE => ()
    in
      ()
    end

  fun invalidResponse (msg : string) : response = {
    status = ModelInvalid,
    solution = Vector.fromList [],
    objectiveValue = 0.0,
    bestObjectiveBound = 0.0,
    innerObjectiveValue = NONE,
    innerObjectiveLowerBound = NONE,
    additionalSolutions = Vector.fromList [],
    tightenedVariables = Vector.fromList [],
    sufficientAssumptions = Vector.fromList [],
    solutionInfo = msg,
    stats = emptyStats
  }

  fun solveCore (opts : options)
                (pOptsOpt : portfolio_options option)
                (cbOpt : (IntInf.int vector * real -> callback_action) option)
                (model : M.t) : response =
    let
      val () = validateOptions opts
      val () =
        case pOptsOpt of
          NONE => ()
        | SOME po => CpPortfolio.validatePortfolioOptions po
      val view = M.inspect model
      val lim = #limits opts
      val () =
        if Vector.length (#variables view) > #maxVars lim then
          E.fail (E.LimitExceeded, "model variable count exceeds maxVars")
        else if Vector.length (#constraints view) > #maxConstraints lim then
          E.fail (E.LimitExceeded, "model constraint count exceeds maxConstraints")
        else ()
    in
      case CpModelChecker.validateModel model of
        SOME err => invalidResponse err
      | NONE =>
          let
            val hasAssumps = Vector.length (#assumptions view) > 0
            val enumMode = #enumerateAllSolutions opts
            val doPresolve = #presolve opts andalso not hasAssumps
            val presolveResOpt =
              if doPresolve then
                let
                  val pOpts : CpPresolve.options = {
                    enableAffine = true,
                    enableTwoSat = true,
                    enableDomination = not enumMode,
                    enableProbing = #probing opts,
                    enableSymmetry = #symmetry opts andalso not enumMode,
                    keepAllSolutions = enumMode,
                    maxPasses = Int.min (16, #maxPresolvePasses lim),
                    limits = lim
                  }
                in
                  SOME (CpPresolve.presolve pOpts model)
                end
              else NONE
          in
            case presolveResOpt of
              SOME {status = CpPresolve.TrivialInfeasible reason, ...} =>
                {status = Infeasible,
                 solution = Vector.fromList [],
                 objectiveValue = 0.0,
                 bestObjectiveBound = 0.0,
                 innerObjectiveValue = NONE,
                 innerObjectiveLowerBound = NONE,
                 additionalSolutions = Vector.fromList [],
                 tightenedVariables = Vector.fromList [],
                 sufficientAssumptions = Vector.fromList [],
                 solutionInfo = reason,
                 stats = {
                   numIntegers = IntInf.fromInt (Vector.length (#variables view)),
                   numBooleans = zero,
                   numFixedBooleans = zero,
                   numConflicts = zero,
                   numBranches = zero,
                   numBinaryPropagations = zero,
                   numIntegerPropagations = zero,
                   numRestarts = zero,
                   numLpIterations = zero,
                   numCutsAdded = 0
                 }}
            | _ =>
                let
                  val (workModel, liftSol) =
                    case presolveResOpt of
                      SOME {model = pm, postsolve = stk, ...} =>
                        (pm, fn s => CpPresolve.postsolve (stk, s))
                    | NONE => (model, fn s => s)
                  val engOpts : CpEngine.engine_options = {
                    useLp = #useLp opts andalso not enumMode,
                    useCuts = #useCuts opts andalso not enumMode,
                    maxCutRounds = #maxCutRounds opts,
                    searchBranching = mapBranching (#searchBranching opts),
                    enumerateAllSolutions = enumMode,
                    maxSolutions = #maxSolutions opts,
                    fillTightenedDomains = #fillTightenedDomains opts andalso not doPresolve,
                    randomSeed = #randomSeed opts,
                    limits = lim
                  }
                  val engCbOpt =
                    Option.map (fn cb =>
                      fn rawSol =>
                        let
                          val origSol = liftSol rawSol
                          val objV = CpModelChecker.objectiveValue (model, origSol)
                        in
                          case cb (origSol, objV) of
                            Continue => CpEngine.Continue
                          | Stop => CpEngine.Stop
                        end) cbOpt
                  val usePort =
                    not enumMode andalso not hasAssumps
                    andalso (isSome pOptsOpt orelse #searchBranching opts = PortfolioSearch)
                  val engRes =
                    if usePort then
                      let val po = Option.getOpt (pOptsOpt, defaultPortfolioOptions)
                      in CpPortfolio.solvePortfolio engOpts po engCbOpt workModel end
                    else
                      CpEngine.solveEngine engOpts engCbOpt workModel
                  val st = mapStatus (#status engRes)
                  val hasSol = Vector.length (#solution engRes) > 0 orelse (M.numVars workModel = 0 andalso (st = Optimal orelse st = Feasible))
                  val origSol =
                    if hasSol then liftSol (#solution engRes)
                    else Vector.fromList []
                  (* Independent soundness check on original unpresolved model *)
                  val () =
                    if hasSol then
                      case CpModelChecker.checkSolution (model, origSol) of
                        NONE => ()
                      | SOME err =>
                          E.fail (E.InvalidModel, "internal checker violation: " ^ err)
                    else ()
                  val addSols =
                    Vector.map liftSol (#additionalSolutions engRes)
                  val () =
                    Vector.app (fn s =>
                      case CpModelChecker.checkSolution (model, s) of
                        NONE => ()
                      | SOME err =>
                          E.fail (E.InvalidModel, "internal checker violation in solution pool: " ^ err)) addSols
                  val objVal =
                    if hasSol then CpModelChecker.objectiveValue (model, origSol)
                    else 0.0
                  val innerValOpt =
                    if hasSol then CpModelChecker.innerObjectiveValue (model, origSol)
                    else NONE
                  val workView = M.inspect workModel
                  val (bestBound, innerLbOpt) =
                    case (#objective view, #objective workView) of
                      (M.NoObjective, _) => (0.0, NONE)
                    | (M.IntObjective {offset = origOff, scalingFactor, integerBeforeOffset = origBefore, ...},
                       M.IntObjective {integerBeforeOffset = workBefore, ...}) =>
                        let
                          val shift = IntInf.- (workBefore, origBefore)
                          val sf = if Real.== (scalingFactor, 0.0) then 1.0 else scalingFactor
                        in
                          if st = Optimal andalso isSome innerValOpt then
                            (objVal, innerValOpt)
                          else
                            case #bestInnerBound engRes of
                              NONE => (0.0, NONE)
                            | SOME workLb =>
                                let val origLb = IntInf.+ (workLb, shift)
                                in (sf * (intInfToReal origLb + origOff), SOME origLb) end
                        end
                    | (M.FloatObjective _, _) =>
                        if st = Optimal andalso hasSol then (objVal, NONE)
                        else (objVal, NONE)
                    | _ => (0.0, NONE)
                  val tightVars =
                    if #fillTightenedDomains opts then
                      let
                        val engDoms = #tightenedDomains engRes
                        val origVars = #variables view
                      in
                        if Vector.length engDoms = Vector.length origVars then
                          Vector.tabulate (Vector.length origVars, fn i =>
                            {name = #name (Vector.sub (origVars, i)),
                             domain = Vector.sub (engDoms, i)})
                        else origVars
                      end
                    else Vector.fromList []
                in
                  {status = st,
                   solution = origSol,
                   objectiveValue = objVal,
                   bestObjectiveBound = bestBound,
                   innerObjectiveValue = innerValOpt,
                   innerObjectiveLowerBound = innerLbOpt,
                   additionalSolutions = addSols,
                   tightenedVariables = tightVars,
                   sufficientAssumptions = #sufficientAssumptions engRes,
                   solutionInfo = #solutionInfo engRes,
                   stats = #stats engRes}
                end
          end
    end

  fun solve (opts : options) (model : M.t) : response =
    solveCore opts NONE NONE model

  fun solveWithCallback (opts : options)
                        (cb : IntInf.int vector * real -> callback_action)
                        (model : M.t) : response =
    solveCore opts NONE (SOME cb) model

  fun solvePortfolio (opts : options) (pOpts : portfolio_options) (model : M.t) : response =
    solveCore opts (SOME pOpts) NONE model

  fun solvePortfolioWithCallback (opts : options)
                                 (pOpts : portfolio_options)
                                 (cb : IntInf.int vector * real -> callback_action)
                                 (model : M.t) : response =
    solveCore opts (SOME pOpts) (SOME cb) model

  fun enumerateAllSolutions (opts : options)
                            (cb : IntInf.int vector -> callback_action)
                            (model : M.t) : response =
    let
      val optsEnum : options = {
        presolve = #presolve opts,
        symmetry = false,
        probing = #probing opts,
        useLp = false,
        useCuts = false,
        maxCutRounds = 0,
        searchBranching = #searchBranching opts,
        enumerateAllSolutions = true,
        maxSolutions = #maxSolutions opts,
        fillTightenedDomains = #fillTightenedDomains opts,
        randomSeed = #randomSeed opts,
        limits = #limits opts
      }
    in
      solveCore optsEnum NONE (SOME (fn (sol, _) => cb sol)) model
    end
end
