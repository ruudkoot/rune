(* Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over `CpSolver`.

   Implements: SCHEDULE *)
structure Schedule :> SCHEDULE =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  datatype status =
      Optimal
    | Feasible
    | Infeasible
    | Invalid
    | Unknown

  type options = {
    horizonOverride : int option,
    limits : CombOptLimits.t
  }

  type check_report = {
    feasible : bool,
    objective : IntInf.int,
    violations : string list
  }

  type jssp_alternative = {
    machine : int,
    duration : IntInf.int,
    cost : IntInf.int
  }

  type jssp_task = {
    alternatives : jssp_alternative vector
  }

  type jssp_job = {
    name : string,
    tasks : jssp_task vector,
    earliestStart : IntInf.int option,
    latestEnd : IntInf.int option,
    earlyDueDate : IntInf.int,
    lateDueDate : IntInf.int,
    earlinessCostPerUnit : IntInf.int,
    latenessCostPerUnit : IntInf.int
  }

  type jssp_machine = {
    name : string,
    transitionTimes : IntInf.int vector option
  }

  type jssp_precedence = {
    firstJob : int,
    secondJob : int,
    minDelay : IntInf.int
  }

  type jssp_problem = {
    name : string,
    jobs : jssp_job vector,
    machines : jssp_machine vector,
    precedences : jssp_precedence vector,
    makespanCostPerUnit : IntInf.int,
    scalingFactor : real option,
    seed : int
  }

  type jssp_assigned_task = {
    alternativeIndex : int,
    machine : int,
    startTime : IntInf.int,
    endTime : IntInf.int
  }

  type jssp_assigned_job = {
    tasks : jssp_assigned_task vector,
    dueDateCost : IntInf.int,
    sumOfTaskCosts : IntInf.int
  }

  type jssp_solution = {
    status : status,
    jobs : jssp_assigned_job vector,
    makespan : IntInf.int,
    makespanCost : IntInf.int,
    totalCost : IntInf.int,
    scaledTotalCost : real,
    solverInfo : string
  }

  type rcpsp_resource = {
    maxCapacity : int,
    minCapacity : int,
    renewable : bool,
    unitCost : int
  }

  type rcpsp_recipe = {
    duration : int,
    demands : int vector,
    resources : int vector
  }

  type rcpsp_task = {
    successors : int vector,
    recipes : rcpsp_recipe vector,
    successorDelays : int vector vector vector
  }

  type rcpsp_problem = {
    name : string,
    resources : rcpsp_resource vector,
    tasks : rcpsp_task vector,
    isConsumerProducer : bool,
    isResourceInvestment : bool,
    isRcpspMax : bool,
    deadline : int,
    horizon : int,
    releaseDate : int,
    dueDate : int,
    tardinessCost : int,
    mpmTime : int,
    seed : IntInf.int,
    basedata : string
  }

  type rcpsp_solution = {
    status : status,
    startOfTask : IntInf.int vector,
    selectedRecipeOfTask : int vector,
    makespan : IntInf.int,
    objectiveValue : IntInf.int,
    solverInfo : string
  }

  type course_spec = {
    displayName : string,
    meetingsCount : int,
    maxCapacity : int,
    minCapacity : int,
    consecutiveSlotsCount : int,
    teacherIndices : int vector,
    teacherSectionCounts : int vector,
    roomIndices : int vector
  }

  type teacher_spec = {
    displayName : string,
    restrictedTimeSlots : int vector
  }

  type student_spec = {
    displayName : string,
    courseIndices : int vector
  }

  type room_spec = {
    displayName : string,
    capacity : int
  }

  type course_problem = {
    displayName : string,
    daysCount : int,
    dailyTimeSlotCount : int,
    courses : course_spec vector,
    teachers : teacher_spec vector,
    students : student_spec vector,
    rooms : room_spec vector
  }

  type class_assignment = {
    courseIndex : int,
    sectionNumber : int,
    timeSlots : int vector,
    roomIndices : int vector
  }

  type student_assignment = {
    studentIndex : int,
    courseIndices : int vector,
    sectionIndices : int vector
  }

  type course_solution = {
    status : status,
    message : string,
    classAssignments : class_assignment vector,
    studentAssignments : student_assignment vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun ii (n : int) : IntInf.int = IntInf.fromInt n
  fun infToReal (x : IntInf.int) : real = Rational.toReal (Rational.fromIntInf x)

  val defaultOptions : options = {
    horizonOverride = NONE,
    limits = L.default
  }

  fun statusToString st =
    case st of
      Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | Invalid => "INVALID"
    | Unknown => "UNKNOWN"

  fun mapCpStatus (st : CpSolver.status) : status =
    case st of
      CpSolver.Optimal => Optimal
    | CpSolver.Feasible => Feasible
    | CpSolver.Infeasible => Infeasible
    | CpSolver.ModelInvalid => Invalid
    | CpSolver.Unknown => Unknown

  fun makeCpOpts (lim : L.t, cp : CpModel.t, useLp : bool) : CpSolver.options =
    let
      val cpLim0 = CpSatLimits.default
      val cpLim : CpSatLimits.t = {
        maxVars = Int.max (CpModel.numVars cp + 64, #maxVars cpLim0),
        maxConstraints = Int.max (CpModel.numConstraints cp + 64, #maxConstraints cpLim0),
        maxBoolLiterals = #maxBoolLiterals cpLim0,
        maxDomainIntervals = #maxDomainIntervals cpLim0,
        maxConflicts = Int.max (2000, Int.min (100000, #maxIterations lim)),
        maxBranches = Int.max (2000, Int.min (100000, #maxIterations lim)),
        maxLpSolves = #maxLpSolves cpLim0,
        maxPresolvePasses = #maxPresolvePasses cpLim0,
        maxBytes = #maxBytes lim
      }
    in
      {presolve = true,
       symmetry = false,
       probing = true,
       useLp = useLp,
       useCuts = false,
       maxCutRounds = 0,
       searchBranching = CpSolver.AutomaticSearch,
       enumerateAllSolutions = false,
       maxSolutions = NONE,
       fillTightenedDomains = false,
       randomSeed = 0w1,
       limits = cpLim}
    end

  (* ================================================================ *)
  (* 1. Job-Shop & Flexible Job-Shop Scheduling (JSSP / FJSSP)        *)
  (* ================================================================ *)

  fun validateJobShop (lim : L.t) (prob : jssp_problem) : unit =
    let
      val () = L.validate lim
      val nj = Vector.length (#jobs prob)
      val nm = Vector.length (#machines prob)
      val () =
        if nj > #maxJobs lim then
          E.fail (E.LimitExceeded, "JSSP job count " ^ Int.toString nj
                  ^ " exceeds maxJobs " ^ Int.toString (#maxJobs lim))
        else if IntInf.< (#makespanCostPerUnit prob, z0) then
          E.fail (E.InvalidModel, "JSSP makespanCostPerUnit must be non-negative")
        else ()
      val () =
        case #scalingFactor prob of
          SOME sf =>
            if not (Real.isFinite sf) orelse sf <= 0.0 then
              E.fail (E.InvalidModel, "JSSP scalingFactor must be finite and positive")
            else ()
        | NONE => ()
      val totTasks = ref 0
      val () =
        Vector.appi (fn (ji, job) =>
          let
            val () =
              case (#earliestStart job, #latestEnd job) of
                (SOME es, SOME le) =>
                  if IntInf.< (es, z0) orelse IntInf.> (es, le) then
                    E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " invalid earliestStart/latestEnd")
                  else ()
              | (SOME es, NONE) =>
                  if IntInf.< (es, z0) then
                    E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " negative earliestStart")
                  else ()
              | (NONE, SOME le) =>
                  if IntInf.< (le, z0) then
                    E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " negative latestEnd")
                  else ()
              | (NONE, NONE) => ()
            val () =
              if IntInf.< (#earlinessCostPerUnit job, z0) orelse IntInf.< (#latenessCostPerUnit job, z0) then
                E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " negative due-date cost")
              else if IntInf.> (#earlinessCostPerUnit job, z0)
                      andalso IntInf.> (#latenessCostPerUnit job, z0)
                      andalso IntInf.> (#earlyDueDate job, #lateDueDate job) then
                E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " earlyDueDate > lateDueDate")
              else ()
          in
            Vector.appi (fn (ti, tk) =>
              (totTasks := !totTasks + 1;
               if !totTasks > #maxTasks lim then
                 E.fail (E.LimitExceeded, "JSSP total task count exceeds maxTasks")
               else ();
               if Vector.length (#alternatives tk) = 0 then
                 E.fail (E.InvalidModel, "JSSP job " ^ Int.toString ji ^ " task "
                         ^ Int.toString ti ^ " has zero alternatives")
               else
                 Vector.app (fn alt =>
                   if #machine alt < 0 orelse #machine alt >= nm then
                     E.fail (E.InvalidIndex, "JSSP machine index " ^ Int.toString (#machine alt) ^ " out of range")
                   else if IntInf.< (#duration alt, z0) then
                     E.fail (E.InvalidModel, "JSSP negative task duration")
                   else ()) (#alternatives tk))) (#tasks job)
          end) (#jobs prob)
      val () =
        Vector.appi (fn (mi, m) =>
          case #transitionTimes m of
            NONE => ()
          | SOME tt =>
              if Vector.length tt <> nj * nj then
                E.fail (E.InvalidModel, "JSSP machine " ^ Int.toString mi
                        ^ " transition matrix length must equal numJobs^2")
              else
                Vector.app (fn d =>
                  if IntInf.< (d, z0) then
                    E.fail (E.InvalidModel, "JSSP negative transition time on machine " ^ Int.toString mi)
                  else ()) tt) (#machines prob)
      (* Check inter-job precedence graph for cycles *)
      val adj = Array.array (nj, [] : int list)
      val () =
        Vector.app (fn p =>
          if #firstJob p < 0 orelse #firstJob p >= nj orelse #secondJob p < 0 orelse #secondJob p >= nj then
            E.fail (E.InvalidIndex, "JSSP precedence job index out of range")
          else if #firstJob p = #secondJob p then
            E.fail (E.CyclicGraph, "JSSP self-loop job precedence on job " ^ Int.toString (#firstJob p))
          else
            Array.update (adj, #firstJob p, #secondJob p :: Array.sub (adj, #firstJob p)))
          (#precedences prob)
      val () =
        case DigraphOrder.topoSortInt (nj, fn u => Array.sub (adj, u)) of
          DigraphOrder.TopoOrder _ => ()
        | DigraphOrder.TopoCycle _ =>
            E.fail (E.CyclicGraph, "cyclic inter-job precedence graph in JSSP")
    in () end

  fun jobDueDateCost (job : jssp_job, endTime : IntInf.int) : IntInf.int =
    let
      val eCost =
        if IntInf.> (#earlinessCostPerUnit job, z0) andalso IntInf.< (endTime, #earlyDueDate job) then
          IntInf.* (#earlinessCostPerUnit job, IntInf.- (#earlyDueDate job, endTime))
        else z0
      val lCost =
        if IntInf.> (#latenessCostPerUnit job, z0) andalso IntInf.> (endTime, #lateDueDate job) then
          IntInf.* (#latenessCostPerUnit job, IntInf.- (endTime, #lateDueDate job))
        else z0
    in IntInf.+ (eCost, lCost) end

  fun checkJobShopSolution (prob : jssp_problem, sol : jssp_solution) : check_report =
    let
      val nj = Vector.length (#jobs prob)
      val nm = Vector.length (#machines prob)
      val violsRev = ref ([] : string list)
      val () =
        if Vector.length (#jobs sol) <> nj then
          violsRev := ("solution job count does not match problem") :: !violsRev
        else ()
    in
      if not (List.null (!violsRev)) then
        {feasible = false, objective = z0, violations = List.rev (!violsRev)}
      else
        let
          (* Collect intervals per machine: (jobIdx, start, end) *)
          val machIntervals = Array.array (nm, [] : (int * IntInf.int * IntInf.int) list)
          val jobStartArr = Array.array (nj, z0)
          val jobEndArr = Array.array (nj, z0)
          val totTaskCost = ref z0
          val totDueCost = ref z0
          val makespan = ref z0

          val () =
            Vector.appi (fn (ji, job) =>
              let
                val aJob = Vector.sub (#jobs sol, ji)
                val nt = Vector.length (#tasks job)
              in
                if Vector.length (#tasks aJob) <> nt then
                  violsRev := ("job " ^ Int.toString ji ^ " task count mismatch") :: !violsRev
                else
                  let
                    val prevEnd = ref (Option.getOpt (#earliestStart job, z0))
                    val () =
                      Vector.appi (fn (ti, tk) =>
                        let
                          val at = Vector.sub (#tasks aJob, ti)
                          val ai = #alternativeIndex at
                          val alts = #alternatives tk
                        in
                          if ai < 0 orelse ai >= Vector.length alts then
                            violsRev := ("job " ^ Int.toString ji ^ " task " ^ Int.toString ti
                                         ^ " invalid alternativeIndex") :: !violsRev
                          else
                            let
                              val alt = Vector.sub (alts, ai)
                              val s = #startTime at
                              val e = #endTime at
                            in
                              if #machine at <> #machine alt then
                                violsRev := ("job " ^ Int.toString ji ^ " task " ^ Int.toString ti
                                             ^ " machine mismatch") :: !violsRev
                              else ();
                              if IntInf.< (s, z0) then
                                violsRev := ("job " ^ Int.toString ji ^ " task " ^ Int.toString ti
                                             ^ " negative startTime") :: !violsRev
                              else ();
                              if IntInf.+ (s, #duration alt) <> e then
                                violsRev := ("job " ^ Int.toString ji ^ " task " ^ Int.toString ti
                                             ^ " endTime <> startTime + duration") :: !violsRev
                              else ();
                              if ti = 0 then
                                (Array.update (jobStartArr, ji, s);
                                 case #earliestStart job of
                                   SOME es =>
                                     if IntInf.< (s, es) then
                                       violsRev := ("job " ^ Int.toString ji ^ " starts before earliestStart") :: !violsRev
                                     else ()
                                 | NONE => ())
                              else if IntInf.< (s, !prevEnd) then
                                violsRev := ("job " ^ Int.toString ji ^ " task " ^ Int.toString ti
                                             ^ " overlaps predecessor task") :: !violsRev
                              else ();
                              prevEnd := e;
                              totTaskCost := IntInf.+ (!totTaskCost, #cost alt);
                              Array.update (machIntervals, #machine alt,
                                (ji, s, e) :: Array.sub (machIntervals, #machine alt))
                            end
                        end) (#tasks job)
                    val jEnd = !prevEnd
                    val () = Array.update (jobEndArr, ji, jEnd)
                    val () =
                      case #latestEnd job of
                        SOME le =>
                          if IntInf.> (jEnd, le) then
                            violsRev := ("job " ^ Int.toString ji ^ " ends after latestEnd") :: !violsRev
                          else ()
                      | NONE => ()
                    val () = makespan := IntInf.max (!makespan, jEnd)
                    val () = totDueCost := IntInf.+ (!totDueCost, jobDueDateCost (job, jEnd))
                  in () end
              end) (#jobs prob)

          (* Verify inter-job precedences *)
          val () =
            Vector.app (fn p =>
              let
                val e1 = Array.sub (jobEndArr, #firstJob p)
                val s2 = Array.sub (jobStartArr, #secondJob p)
              in
                if IntInf.< (s2, IntInf.+ (e1, #minDelay p)) then
                  violsRev := ("job precedence " ^ Int.toString (#firstJob p) ^ " -> "
                               ^ Int.toString (#secondJob p) ^ " violated") :: !violsRev
                else ()
              end) (#precedences prob)

          (* Verify machine no-overlap and transition times *)
          val () =
            Vector.appi (fn (mi, mach) =>
              let
                val ivs = Array.sub (machIntervals, mi)
                val sorted =
                  ListSort.sort (fn ((_, s1, e1), (_, s2, e2)) =>
                    case IntInf.compare (s1, s2) of
                      EQUAL => IntInf.compare (e1, e2)
                    | ord => ord) ivs
                fun scan [] = ()
                  | scan [_] = ()
                  | scan ((j1, _, e1) :: (rest as (j2, s2, _) :: _)) =
                      let
                        val delay =
                          case #transitionTimes mach of
                            NONE => z0
                          | SOME tt => Vector.sub (tt, j1 * nj + j2)
                      in
                        if IntInf.< (s2, IntInf.+ (e1, delay)) then
                          violsRev := ("machine " ^ Int.toString mi ^ " overlap/transition violation between job "
                                       ^ Int.toString j1 ^ " and job " ^ Int.toString j2) :: !violsRev
                        else ();
                        scan rest
                      end
              in scan sorted end) (#machines prob)

          val mkCost = IntInf.* (!makespan, #makespanCostPerUnit prob)
          val totObj = IntInf.+ (IntInf.+ (mkCost, !totDueCost), !totTaskCost)
          val viols = List.rev (!violsRev)
        in
          {feasible = List.null viols, objective = totObj, violations = viols}
        end
    end

  fun solveJobShop (opts : options) (prob : jssp_problem) : jssp_solution =
    let
      val lim = #limits opts
      val () = validateJobShop lim prob
      val nj = Vector.length (#jobs prob)
      val nm = Vector.length (#machines prob)
      val scaleF = Option.getOpt (#scalingFactor prob, 1.0)

      fun emptySol (st : status, info : string) : jssp_solution = {
        status = st,
        jobs = Vector.fromList [],
        makespan = z0,
        makespanCost = z0,
        totalCost = z0,
        scaledTotalCost = 0.0,
        solverInfo = info
      }
    in
      if nj = 0 then emptySol (Optimal, "no jobs")
      else
        let
          (* Compute safe upper horizon *)
          val sumDurs =
            Vector.foldl (fn (job, a) =>
              Vector.foldl (fn (tk, b) =>
                let val mx = Vector.foldl (fn (alt, m) => IntInf.max (m, #duration alt)) z0 (#alternatives tk)
                in IntInf.+ (b, mx) end) a (#tasks job)) z0 (#jobs prob)
          val maxBase =
            Vector.foldl (fn (job, a) =>
              let
                val a1 = case #earliestStart job of SOME es => IntInf.max (a, es) | NONE => a
                val a2 = if IntInf.> (#earlinessCostPerUnit job, z0) then IntInf.max (a1, #earlyDueDate job) else a1
              in a2 end) z0 (#jobs prob)
          val maxTrans =
            Vector.foldl (fn (mach, a) =>
              case #transitionTimes mach of
                NONE => a
              | SOME tt => IntInf.+ (a, Vector.foldl IntInf.max z0 tt)) z0 (#machines prob)
          val sumPrecs =
            Vector.foldl (fn (p, a) =>
              if IntInf.> (#minDelay p, z0) then IntInf.+ (a, #minDelay p) else a) z0 (#precedences prob)
          val autoHorizon =
            IntInf.+ (IntInf.+ (maxBase, sumDurs), IntInf.+ (IntInf.* (maxTrans, ii (Int.max (1, nj))), sumPrecs))
          val horizon =
            case #horizonOverride opts of
              SOME h =>
                if h <= 0 then E.fail (E.InvalidConfig, "horizonOverride must be positive")
                else ii h
            | NONE => IntInf.max (z1, autoHorizon)
          val () =
            if IntInf.> (horizon, ii (#maxHorizon lim)) then
              E.fail (E.LimitExceeded, "JSSP horizon " ^ IntInf.toString horizon
                      ^ " exceeds maxHorizon " ^ Int.toString (#maxHorizon lim))
            else ()
          val windowInfeas =
            Vector.exists (fn job =>
              let
                val jMin = Option.getOpt (#earliestStart job, z0)
                val jMax = case #latestEnd job of SOME le => IntInf.min (le, horizon) | NONE => horizon
              in IntInf.> (jMin, jMax) end) (#jobs prob)
        in
          if windowInfeas then emptySol (Infeasible, "job earliestStart exceeds effective horizon/latestEnd")
          else
        let
          val cp0 = CpModel.withName (#name prob, CpModel.empty ())
          val nonNegDom = FdDomain.interval (FdDomain.Finite z0, FdDomain.PosInf)
          val objTermsRev = ref ([] : (IntInf.int * int) list)
          val machItems = Array.array (nm, [] : (int * int * int * int * int option) list)
            (* (jobIdx, startVar, endVar, intervalId, presenceLitOpt) *)
          val jobEndsRev = ref ([] : int list)
          val jobFirstStart = Array.array (nj, ~1)
          val jobLastEnd = Array.array (nj, ~1)

          type task_cp = {
            startVar : int,
            endVar : int,
            altLits : (int * int) vector (* (litOrNeg1, altIndex) *)
          }

          fun buildJobs (ji, cp, jAcc) =
            if ji >= nj then (Vector.fromList (List.rev jAcc), cp)
            else
              let
                val job = Vector.sub (#jobs prob, ji)
                val nt = Vector.length (#tasks job)
                val jMin = Option.getOpt (#earliestStart job, z0)
                val jMax = case #latestEnd job of SOME le => IntInf.min (le, horizon) | NONE => horizon
                val () =
                  if IntInf.> (jMin, jMax) then () else ()
                fun buildTasks (ti, cCur, prevEndOpt, tAcc) =
                  if ti >= nt then (Vector.fromList (List.rev tAcc), cCur, prevEndOpt)
                  else
                    let
                      val tk = Vector.sub (#tasks job, ti)
                      val alts = #alternatives tk
                      val nAlts = Vector.length alts
                      val (sv, c1) = CpModel.addIntVar {name = "s_" ^ Int.toString ji ^ "_" ^ Int.toString ti,
                                                        min = jMin, max = jMax} cCur
                      val (ev, c2) = CpModel.addIntVar {name = "e_" ^ Int.toString ji ^ "_" ^ Int.toString ti,
                                                        min = jMin, max = jMax} c1
                      val c3 =
                        case prevEndOpt of
                          NONE => (Array.update (jobFirstStart, ji, sv); c2)
                        | SOME pe =>
                            let
                              val (_, c') = CpModel.addLinear {
                                vars = [sv, pe], coeffs = [z1, zm1], domain = nonNegDom
                              } c2
                            in c' end
                      val (altVec, c4) =
                        if nAlts = 1 then
                          let
                            val alt = Vector.sub (alts, 0)
                            val (iv, cA) = CpModel.addInterval {
                              name = "", enforcementLiterals = [],
                              start = CpModel.varExpr sv,
                              size = CpModel.constExpr (#duration alt),
                              endExpr = CpModel.varExpr ev
                            } c3
                            val () = Array.update (machItems, #machine alt,
                              (ji, sv, ev, iv, NONE) :: Array.sub (machItems, #machine alt))
                            val () =
                              if #cost alt <> z0 then
                                (* Constant cost handled in objective computation; keep zero-var offset clean *)
                                ()
                              else ()
                          in (Vector.fromList [(~1, 0)], cA) end
                        else
                          let
                            fun mkAlts (ai, cA, aAcc) =
                              if ai >= nAlts then (List.rev aAcc, cA)
                              else
                                let
                                  val alt = Vector.sub (alts, ai)
                                  val (lit, cB) = CpModel.addBoolVar
                                    ("alt_" ^ Int.toString ji ^ "_" ^ Int.toString ti ^ "_" ^ Int.toString ai) cA
                                  val (iv, cC) = CpModel.addInterval {
                                    name = "", enforcementLiterals = [lit],
                                    start = CpModel.varExpr sv,
                                    size = CpModel.constExpr (#duration alt),
                                    endExpr = CpModel.varExpr ev
                                  } cB
                                  val () = Array.update (machItems, #machine alt,
                                    (ji, sv, ev, iv, SOME lit) :: Array.sub (machItems, #machine alt))
                                  val () =
                                    if #cost alt <> z0 then
                                      objTermsRev := (#cost alt, lit) :: !objTermsRev
                                    else ()
                                in mkAlts (ai + 1, cC, (lit, ai) :: aAcc) end
                            val (aList, cDone) = mkAlts (0, c3, [])
                            val (_, cEo) = CpModel.addExactlyOne (List.map #1 aList) cDone
                          in (Vector.fromList aList, cEo) end
                      val tRec : task_cp = {startVar = sv, endVar = ev, altLits = altVec}
                    in buildTasks (ti + 1, c4, SOME ev, tRec :: tAcc) end
                val (tVec, cpA, lastEndOpt) = buildTasks (0, cp, NONE, [])
                val cpB =
                  case lastEndOpt of
                    NONE => cpA
                  | SOME leV =>
                      let
                        val () = Array.update (jobLastEnd, ji, leV)
                        val () = jobEndsRev := leV :: !jobEndsRev
                        (* Earliness / lateness soft due-date variables *)
                        val cp1 =
                          if IntInf.> (#earlinessCostPerUnit job, z0) then
                            let
                              val (earV, c1) = CpModel.addIntVar {name = "early_" ^ Int.toString ji, min = z0, max = horizon} cpA
                              val (_, c2) = CpModel.addLinear {
                                vars = [earV, leV], coeffs = [z1, z1],
                                domain = FdDomain.interval (FdDomain.Finite (#earlyDueDate job), FdDomain.PosInf)
                              } c1
                              val () = objTermsRev := (#earlinessCostPerUnit job, earV) :: !objTermsRev
                            in c2 end
                          else cpA
                        val cp2 =
                          if IntInf.> (#latenessCostPerUnit job, z0) then
                            let
                              val (latV, c1) = CpModel.addIntVar {name = "late_" ^ Int.toString ji, min = z0, max = horizon} cp1
                              val (_, c2) = CpModel.addLinear {
                                vars = [latV, leV], coeffs = [z1, zm1],
                                domain = FdDomain.interval (FdDomain.Finite (IntInf.~ (#lateDueDate job)), FdDomain.PosInf)
                              } c1
                              val () = objTermsRev := (#latenessCostPerUnit job, latV) :: !objTermsRev
                            in c2 end
                          else cp1
                      in cp2 end
              in buildJobs (ji + 1, cpB, tVec :: jAcc) end
          val (jobCps, cp1) = buildJobs (0, cp0, [])

          (* Inter-job precedences *)
          val cp2 =
            Vector.foldl (fn (p, cp) =>
              let
                val e1 = Array.sub (jobLastEnd, #firstJob p)
                val s2 = Array.sub (jobFirstStart, #secondJob p)
              in
                if e1 < 0 orelse s2 < 0 then cp
                else
                  let
                    val (_, cp') = CpModel.addLinear {
                      vars = [s2, e1], coeffs = [z1, zm1],
                      domain = FdDomain.interval (FdDomain.Finite (#minDelay p), FdDomain.PosInf)
                    } cp
                  in cp' end
              end) cp1 (#precedences prob)

          (* Machine NoOverlap + optional sequence-dependent transition times *)
          fun addMachines (mi, cp) =
            if mi >= nm then cp
            else
              let
                val items = Array.sub (machItems, mi)
                val ivs = Vector.fromList (List.map #4 items)
                val cpA =
                  if Vector.length ivs <= 1 then cp
                  else
                    let
                      val (_, c') = CpModel.addConstraintWith {
                        name = "no_overlap_m" ^ Int.toString mi,
                        enforcementLiterals = [],
                        kind = CpModel.NoOverlap ivs
                      } cp
                    in c' end
                val mach = Vector.sub (#machines prob, mi)
                val cpB =
                  case #transitionTimes mach of
                    NONE => cpA
                  | SOME tt =>
                      let
                        val hasPos = Vector.exists (fn d => IntInf.> (d, z0)) tt
                      in
                        if not hasPos then cpA
                        else
                          let
                            val arr = Vector.fromList items
                            val k = Vector.length arr
                            fun outer (a, cCur) =
                              if a >= k then cCur
                              else
                                let
                                  val (j1, s1, e1, _, l1Opt) = Vector.sub (arr, a)
                                  fun inner (b, cIn) =
                                    if b >= k then outer (a + 1, cIn)
                                    else
                                      let
                                        val (j2, s2, e2, _, l2Opt) = Vector.sub (arr, b)
                                        val d12 = Vector.sub (tt, j1 * nj + j2)
                                        val d21 = Vector.sub (tt, j2 * nj + j1)
                                      in
                                        if d12 = z0 andalso d21 = z0 then inner (b + 1, cIn)
                                        else
                                          let
                                            val (prec, c1) = CpModel.addBoolVar "" cIn
                                            val baseEnf =
                                              (case l1Opt of SOME l => [l] | NONE => [])
                                              @ (case l2Opt of SOME l => [l] | NONE => [])
                                            val (_, c2) = CpModel.addConstraintWith {
                                              name = "",
                                              enforcementLiterals = prec :: baseEnf,
                                              kind = CpModel.Linear {
                                                vars = Vector.fromList [s2, e1],
                                                coeffs = Vector.fromList [z1, zm1],
                                                domain = FdDomain.interval (FdDomain.Finite d12, FdDomain.PosInf)
                                              }
                                            } c1
                                            val (_, c3) = CpModel.addConstraintWith {
                                              name = "",
                                              enforcementLiterals = CpModel.notLit prec :: baseEnf,
                                              kind = CpModel.Linear {
                                                vars = Vector.fromList [s1, e2],
                                                coeffs = Vector.fromList [z1, zm1],
                                                domain = FdDomain.interval (FdDomain.Finite d21, FdDomain.PosInf)
                                              }
                                            } c2
                                          in inner (b + 1, c3) end
                                      end
                                in inner (a + 1, cCur) end
                          in outer (0, cpA) end
                      end
              in addMachines (mi + 1, cpB) end
          val cp3 = addMachines (0, cp2)

          (* Makespan objective *)
          val cp4 =
            if IntInf.> (#makespanCostPerUnit prob, z0) andalso not (List.null (!jobEndsRev)) then
              let
                val (mkVar, c1) = CpModel.addIntVar {name = "makespan", min = z0, max = horizon} cp3
                val (_, c2) = CpModel.addLinMax {
                  target = CpModel.varExpr mkVar,
                  exprs = Vector.fromList (List.map CpModel.varExpr (!jobEndsRev))
                } c1
                val () = objTermsRev := (#makespanCostPerUnit prob, mkVar) :: !objTermsRev
              in c2 end
            else cp3

          val cp5 =
            if List.null (!objTermsRev) then cp4
            else CpModel.minimize (!objTermsRev, 0.0) cp4

          val resp = CpSolver.solve (makeCpOpts (lim, cp5, false)) cp5
          val st = mapCpStatus (#status resp)
        in
          if (st <> Optimal andalso st <> Feasible) orelse Vector.length (#solution resp) = 0 then
            emptySol (st, "JSSP/CpSat " ^ CpSolver.statusToString (#status resp) ^ ": " ^ #solutionInfo resp)
          else
            let
              val sv = #solution resp
              val makespanRef = ref z0
              val totalDueRef = ref z0
              val totalTaskRef = ref z0
              val assignedJobs =
                Vector.tabulate (nj, fn ji =>
                  let
                    val job = Vector.sub (#jobs prob, ji)
                    val tCps = Vector.sub (jobCps, ji)
                    val jTaskCost = ref z0
                    val jEnd = ref (Option.getOpt (#earliestStart job, z0))
                    val assignedTasks =
                      Vector.tabulate (Vector.length tCps, fn ti =>
                        let
                          val tc = Vector.sub (tCps, ti)
                          val tk = Vector.sub (#tasks job, ti)
                          val s = Vector.sub (sv, #startVar tc)
                          val e = Vector.sub (sv, #endVar tc)
                          val ai =
                            let
                              val alts = #altLits tc
                              fun findA p =
                                let val (lit, idx) = Vector.sub (alts, p)
                                in
                                  if lit < 0 orelse Vector.sub (sv, lit) = z1 orelse p + 1 >= Vector.length alts then idx
                                  else findA (p + 1)
                                end
                            in findA 0 end
                          val alt = Vector.sub (#alternatives tk, ai)
                        in
                          jTaskCost := IntInf.+ (!jTaskCost, #cost alt);
                          jEnd := e;
                          {alternativeIndex = ai, machine = #machine alt, startTime = s, endTime = e}
                        end)
                    val dCost = jobDueDateCost (job, !jEnd)
                  in
                    makespanRef := IntInf.max (!makespanRef, !jEnd);
                    totalDueRef := IntInf.+ (!totalDueRef, dCost);
                    totalTaskRef := IntInf.+ (!totalTaskRef, !jTaskCost);
                    {tasks = assignedTasks, dueDateCost = dCost, sumOfTaskCosts = !jTaskCost}
                  end)
              val mkCost = IntInf.* (!makespanRef, #makespanCostPerUnit prob)
              val totCost = IntInf.+ (IntInf.+ (mkCost, !totalDueRef), !totalTaskRef)
            in
              {status = st,
               jobs = assignedJobs,
               makespan = !makespanRef,
               makespanCost = mkCost,
               totalCost = totCost,
               scaledTotalCost = infToReal totCost * scaleF,
               solverInfo = "JSSP/CpSat"}
            end
        end
        end
    end

  (* ================================================================ *)
  (* 2. Resource-Constrained Project Scheduling Problem (RCPSP)       *)
  (* ================================================================ *)

  fun validateRcpsp (lim : L.t) (prob : rcpsp_problem) : unit =
    let
      val () = L.validate lim
      val nt = Vector.length (#tasks prob)
      val nr = Vector.length (#resources prob)
      val () =
        if nt > #maxTasks lim then
          E.fail (E.LimitExceeded, "RCPSP task count " ^ Int.toString nt
                  ^ " exceeds maxTasks " ^ Int.toString (#maxTasks lim))
        else ()
      val hasDelays = ref false
      val () =
        Vector.appi (fn (ti, tk) =>
          let
            val nRec = Vector.length (#recipes tk)
            val nSucc = Vector.length (#successors tk)
          in
            if nRec = 0 then
              E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " has zero recipes")
            else ();
            Vector.app (fn s =>
              if s < 0 orelse s >= nt then
                E.fail (E.InvalidIndex, "RCPSP task " ^ Int.toString ti
                        ^ " successor " ^ Int.toString s ^ " out of range")
              else ()) (#successors tk);
            Vector.appi (fn (ri, recp) =>
              if #duration recp < 0 then
                E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " negative duration")
              else if Vector.length (#demands recp) <> Vector.length (#resources recp) then
                E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " recipe " ^ Int.toString ri
                        ^ " demands/resources length mismatch")
              else
                Vector.appi (fn (k, rIdx) =>
                  if rIdx < 0 orelse rIdx >= nr then
                    E.fail (E.InvalidIndex, "RCPSP resource index " ^ Int.toString rIdx ^ " out of range")
                  else if not (#isConsumerProducer prob) andalso Vector.sub (#demands recp, k) < 0 then
                    E.fail (E.InvalidModel, "RCPSP negative demand on non-consumer-producer resource")
                  else ()) (#resources recp)) (#recipes tk);
            if Vector.length (#successorDelays tk) > 0 then
              (hasDelays := true;
               if Vector.length (#successorDelays tk) <> nSucc then
                 E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " successorDelays count mismatch")
               else
                 Vector.appi (fn (si, perSucc) =>
                   let
                     val succId = Vector.sub (#successors tk, si)
                     val succRecs = Vector.length (#recipes (Vector.sub (#tasks prob, succId)))
                   in
                     if Vector.length perSucc <> nRec then
                       E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " successorDelays mode1 count mismatch")
                     else
                       Vector.app (fn perM1 =>
                         if Vector.length perM1 <> succRecs then
                           E.fail (E.InvalidModel, "RCPSP task " ^ Int.toString ti ^ " successorDelays mode2 count mismatch")
                         else ()) perSucc
                   end) (#successorDelays tk))
            else ()
          end) (#tasks prob)

      (* Cyclic precedence detection *)
      val () =
        if not (#isRcpspMax prob) orelse not (!hasDelays) then
          case DigraphOrder.topoSortInt (nt, fn u => Vector.foldr op:: [] (#successors (Vector.sub (#tasks prob, u)))) of
            DigraphOrder.TopoOrder _ => ()
          | DigraphOrder.TopoCycle _ =>
              E.fail (E.CyclicGraph, "cyclic precedence graph in RCPSP")
        else
          (* For RCPSP/max with generalized lags: Bellman-Ford check for positive-weight cycle
             under minimum possible delay across modes (start(v) >= start(u) + minDelay) *)
          let
            val edgesRev = ref ([] : (int * int * int) list)
            val () =
              Vector.appi (fn (u, tk) =>
                let val sd = #successorDelays tk
                in
                  Vector.appi (fn (si, v) =>
                    let
                      val minD =
                        if Vector.length sd > 0 then
                          let
                            val mat = Vector.sub (sd, si)
                            val firstD = Vector.sub (Vector.sub (mat, 0), 0)
                          in
                            Vector.foldl (fn (row, acc) =>
                              Vector.foldl Int.min acc row) firstD mat
                          end
                        else
                          Vector.foldl (fn (r, acc) => Int.min (acc, #duration r))
                            (#duration (Vector.sub (#recipes tk, 0))) (#recipes tk)
                    in edgesRev := (u, v, minD) :: !edgesRev end) (#successors tk)
                end) (#tasks prob)
            val edges = !edgesRev
            val dist = Array.array (nt, 0)
            fun relaxRound (0, _) = false
              | relaxRound (k, edgesList) =
                  let
                    val changed = ref false
                    val () = List.app (fn (u, v, w) =>
                      let val cand = Array.sub (dist, u) + w
                      in
                        if cand > Array.sub (dist, v) then
                          (Array.update (dist, v, cand); changed := true)
                        else ()
                      end) edgesList
                  in
                    if not (!changed) then false
                    else if k = 1 then true
                    else relaxRound (k - 1, edgesList)
                  end
          in
            if nt > 0 andalso relaxRound (nt, edges) then
              E.fail (E.CyclicGraph, "positive-delay cycle detected in RCPSP/max precedence network")
            else ()
          end
    in () end

  fun checkRcpspSolution (prob : rcpsp_problem, sol : rcpsp_solution) : check_report =
    let
      val nt = Vector.length (#tasks prob)
      val nr = Vector.length (#resources prob)
      val violsRev = ref ([] : string list)
    in
      if Vector.length (#startOfTask sol) <> nt orelse Vector.length (#selectedRecipeOfTask sol) <> nt then
        {feasible = false, objective = z0, violations = ["RCPSP solution vector length mismatch"]}
      else
        let
          val ends = Array.array (nt, z0)
          val makespan = ref z0
          val () =
            Vector.appi (fn (t, tk) =>
              let
                val st = Vector.sub (#startOfTask sol, t)
                val ri = Vector.sub (#selectedRecipeOfTask sol, t)
              in
                if IntInf.< (st, z0) then
                  violsRev := ("task " ^ Int.toString t ^ " negative start time") :: !violsRev
                else ();
                if ri < 0 orelse ri >= Vector.length (#recipes tk) then
                  violsRev := ("task " ^ Int.toString t ^ " invalid recipe index") :: !violsRev
                else
                  let
                    val dur = ii (#duration (Vector.sub (#recipes tk, ri)))
                    val en = IntInf.+ (st, dur)
                  in
                    Array.update (ends, t, en);
                    makespan := IntInf.max (!makespan, en);
                    if #deadline prob > 0 andalso IntInf.> (en, ii (#deadline prob)) then
                      violsRev := ("task " ^ Int.toString t ^ " finishes past deadline") :: !violsRev
                    else ()
                  end
              end) (#tasks prob)

          (* Check precedences and generalized lags *)
          val () =
            if List.null (!violsRev) then
              Vector.appi (fn (t, tk) =>
                let
                  val st = Vector.sub (#startOfTask sol, t)
                  val en = Array.sub (ends, t)
                  val m1 = Vector.sub (#selectedRecipeOfTask sol, t)
                  val sd = #successorDelays tk
                in
                  Vector.appi (fn (si, succ) =>
                    let
                      val stS = Vector.sub (#startOfTask sol, succ)
                      val m2 = Vector.sub (#selectedRecipeOfTask sol, succ)
                    in
                      if Vector.length sd > 0 then
                        let val lag = ii (Vector.sub (Vector.sub (Vector.sub (sd, si), m1), m2))
                        in
                          if IntInf.< (stS, IntInf.+ (st, lag)) then
                            violsRev := ("RCPSP/max lag violated on " ^ Int.toString t
                                         ^ " -> " ^ Int.toString succ) :: !violsRev
                          else ()
                        end
                      else if IntInf.< (stS, en) then
                        violsRev := ("precedence violated on " ^ Int.toString t
                                     ^ " -> " ^ Int.toString succ) :: !violsRev
                      else ()
                    end) (#successors tk)
                end) (#tasks prob)
            else ()

          (* Check resources *)
          val ripCost = ref z0
          val () =
            if List.null (!violsRev) then
              Vector.appi (fn (r, res) =>
                if #isConsumerProducer prob then
                  let
                    val evsRev = ref ([] : (IntInf.int * IntInf.int) list)
                    val () =
                      Vector.appi (fn (t, tk) =>
                        let
                          val recp = Vector.sub (#recipes tk, Vector.sub (#selectedRecipeOfTask sol, t))
                          val st = Vector.sub (#startOfTask sol, t)
                        in
                          Vector.appi (fn (k, rIdx) =>
                            if rIdx = r then
                              evsRev := (st, ii (Vector.sub (#demands recp, k))) :: !evsRev
                            else ()) (#resources recp)
                        end) (#tasks prob)
                    val sorted = ListSort.sort (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (!evsRev)
                    fun sweep ([], _) = ()
                      | sweep ((t0, d0) :: rest, lvl) =
                          let
                            fun eatSame ([], accD) = ([], accD)
                              | eatSame ((t1, d1) :: xs, accD) =
                                  if t1 = t0 then eatSame (xs, IntInf.+ (accD, d1))
                                  else ((t1, d1) :: xs, accD)
                            val (rem, grpD) = eatSame (rest, d0)
                            val nextLvl = IntInf.+ (lvl, grpD)
                          in
                            if IntInf.< (nextLvl, ii (#minCapacity res))
                               orelse IntInf.> (nextLvl, ii (#maxCapacity res)) then
                              violsRev := ("consumer/producer resource " ^ Int.toString r
                                           ^ " level out of bounds at t=" ^ IntInf.toString t0) :: !violsRev
                            else ();
                            sweep (rem, nextLvl)
                          end
                  in sweep (sorted, z0) end
                else if #renewable res then
                  (* Event-point sweep across all task start/end times *)
                  let
                    val evsRev = ref ([] : (IntInf.int * IntInf.int) list)
                    val () =
                      Vector.appi (fn (t, tk) =>
                        let
                          val recp = Vector.sub (#recipes tk, Vector.sub (#selectedRecipeOfTask sol, t))
                          val st = Vector.sub (#startOfTask sol, t)
                          val en = Array.sub (ends, t)
                        in
                          if IntInf.> (en, st) then
                            Vector.appi (fn (k, rIdx) =>
                              if rIdx = r then
                                let val dem = ii (Vector.sub (#demands recp, k))
                                in
                                  if IntInf.> (dem, z0) then
                                    evsRev := (st, dem) :: (en, IntInf.~ dem) :: !evsRev
                                  else ()
                                end
                              else ()) (#resources recp)
                          else ()
                        end) (#tasks prob)
                    (* Sort by time ascending, decreases (-dem) before increases (+dem) *)
                    val sorted =
                      ListSort.sort (fn ((t1, d1), (t2, d2)) =>
                        case IntInf.compare (t1, t2) of
                          EQUAL => IntInf.compare (d1, d2)
                        | ord => ord) (!evsRev)
                    val peak = ref z0
                    fun sweep ([], _) = ()
                      | sweep ((_, delta) :: rest, cur) =
                          let val nxt = IntInf.+ (cur, delta)
                          in
                            if IntInf.> (nxt, !peak) then peak := nxt else ();
                            sweep (rest, nxt)
                          end
                    val () = sweep (sorted, z0)
                  in
                    if #isResourceInvestment prob then
                      ripCost := IntInf.+ (!ripCost, IntInf.* (!peak, ii (#unitCost res)))
                    else if IntInf.> (!peak, ii (#maxCapacity res)) then
                      violsRev := ("renewable resource " ^ Int.toString r ^ " peak "
                                   ^ IntInf.toString (!peak) ^ " exceeds capacity "
                                   ^ Int.toString (#maxCapacity res)) :: !violsRev
                    else ()
                  end
                else
                  let
                    val totalDem = ref z0
                    val () =
                      Vector.appi (fn (t, tk) =>
                        let val recp = Vector.sub (#recipes tk, Vector.sub (#selectedRecipeOfTask sol, t))
                        in
                          Vector.appi (fn (k, rIdx) =>
                            if rIdx = r then
                              totalDem := IntInf.+ (!totalDem, ii (Vector.sub (#demands recp, k)))
                            else ()) (#resources recp)
                        end) (#tasks prob)
                  in
                    if #isResourceInvestment prob then
                      ripCost := IntInf.+ (!ripCost, IntInf.* (!totalDem, ii (#unitCost res)))
                    else if IntInf.> (!totalDem, ii (#maxCapacity res)) then
                      violsRev := ("non-renewable resource " ^ Int.toString r ^ " total demand "
                                   ^ IntInf.toString (!totalDem) ^ " exceeds capacity "
                                   ^ Int.toString (#maxCapacity res)) :: !violsRev
                    else ()
                  end) (#resources prob)
            else ()

          val obj = if #isResourceInvestment prob then !ripCost else !makespan
          val viols = List.rev (!violsRev)
        in
          {feasible = List.null viols, objective = obj, violations = viols}
        end
    end

  fun solveRcpsp (opts : options) (prob : rcpsp_problem) : rcpsp_solution =
    let
      val lim = #limits opts
      val () = validateRcpsp lim prob
      val nt = Vector.length (#tasks prob)
      val nr = Vector.length (#resources prob)

      fun emptySol (st : status, info : string) : rcpsp_solution = {
        status = st,
        startOfTask = Vector.fromList [],
        selectedRecipeOfTask = Vector.fromList [],
        makespan = z0,
        objectiveValue = z0,
        solverInfo = info
      }
    in
      if nt = 0 then emptySol (Optimal, "no tasks")
      else
        let
          val sumMaxDur =
            Vector.foldl (fn (tk, a) =>
              let val mx = Vector.foldl (fn (r, m) => IntInf.max (m, ii (#duration r))) z0 (#recipes tk)
              in IntInf.+ (a, mx) end) z0 (#tasks prob)
          val sumPosDelays =
            Vector.foldl (fn (tk, a) =>
              Vector.foldl (fn (ps, b) =>
                Vector.foldl (fn (pm, c) =>
                  Vector.foldl (fn (d, acc) => if d > 0 then IntInf.+ (acc, ii d) else acc) c pm) b ps)
                a (#successorDelays tk)) z0 (#tasks prob)
          val autoH = IntInf.max (z1, IntInf.+ (sumMaxDur, sumPosDelays))
          val h0 =
            case #horizonOverride opts of
              SOME h => if h <= 0 then E.fail (E.InvalidConfig, "horizonOverride must be positive") else ii h
            | NONE =>
                if #horizon prob > 0 then ii (#horizon prob) else autoH
          val horizon =
            if #deadline prob > 0 then IntInf.min (h0, ii (#deadline prob)) else h0
          val () =
            if IntInf.> (horizon, ii (#maxHorizon lim)) then
              E.fail (E.LimitExceeded, "RCPSP horizon " ^ IntInf.toString horizon
                      ^ " exceeds maxHorizon " ^ Int.toString (#maxHorizon lim))
            else ()

          val cp0 = CpModel.withName (#name prob, CpModel.empty ())
          val nonNegDom = FdDomain.interval (FdDomain.Finite z0, FdDomain.PosInf)

          (* Resource accumulation buckets for renewable Cumulative & non-renewable Linear *)
          val renewIvs = Array.array (nr, [] : int list)
          val renewDems = Array.array (nr, [] : CpModel.linear_expr list)
          val nonRenewTerms = Array.array (nr, [] : (IntInf.int * int) list)
          val nonRenewConst = Array.array (nr, z0)
          val cpResEvents = Array.array (nr, [] : (CpModel.linear_expr * CpModel.linear_expr) list)

          type task_cp = {
            startVar : int,
            endVar : int,
            modeLits : int option vector (* NONE for single-mode, SOME lit for multi-mode *)
          }

          fun buildTasks (t, cp, acc) =
            if t >= nt then (Vector.fromList (List.rev acc), cp)
            else
              let
                val tk = Vector.sub (#tasks prob, t)
                val recs = #recipes tk
                val nRec = Vector.length recs
                val isSource =
                  t = 0 andalso nt >= 2 andalso nRec = 1 andalso #duration (Vector.sub (recs, 0)) = 0
                  andalso not (#isConsumerProducer prob)
                val (sv, c1) =
                  if isSource then CpModel.addConstant z0 cp
                  else CpModel.addIntVar {name = "st_" ^ Int.toString t, min = z0, max = horizon} cp
                val (ev, c2) =
                  if isSource then (sv, c1)
                  else CpModel.addIntVar {name = "en_" ^ Int.toString t, min = z0, max = horizon} c1

                fun recordRes (recp : rcpsp_recipe, ivOpt : int option, litOpt : int option) =
                  Vector.appi (fn (k, rIdx) =>
                    let
                      val dem = Vector.sub (#demands recp, k)
                      val res = Vector.sub (#resources prob, rIdx)
                    in
                      if #isConsumerProducer prob then
                        if dem <> 0 then
                          Array.update (cpResEvents, rIdx,
                            (CpModel.varExpr sv, CpModel.constExpr (ii dem)) :: Array.sub (cpResEvents, rIdx))
                        else ()
                      else if dem > 0 then
                        if #renewable res then
                          (case ivOpt of
                             SOME iv =>
                               (Array.update (renewIvs, rIdx, iv :: Array.sub (renewIvs, rIdx));
                                Array.update (renewDems, rIdx, CpModel.constExpr (ii dem) :: Array.sub (renewDems, rIdx)))
                           | NONE => ())
                        else
                          (case litOpt of
                             SOME lit =>
                               Array.update (nonRenewTerms, rIdx, (ii dem, lit) :: Array.sub (nonRenewTerms, rIdx))
                           | NONE =>
                               Array.update (nonRenewConst, rIdx, IntInf.+ (Array.sub (nonRenewConst, rIdx), ii dem)))
                      else ()
                    end) (#resources recp)

                val (modeLits, c3) =
                  if nRec = 1 then
                    let
                      val recp = Vector.sub (recs, 0)
                      val dur = ii (#duration recp)
                      val (iv, cA) =
                        if isSource then (~1, c2)
                        else
                          CpModel.addInterval {
                            name = "", enforcementLiterals = [],
                            start = CpModel.varExpr sv,
                            size = CpModel.constExpr dur,
                            endExpr = CpModel.varExpr ev
                          } c2
                      val () = recordRes (recp, if iv >= 0 then SOME iv else NONE, NONE)
                    in (Vector.fromList [NONE], cA) end
                  else
                    let
                      fun mkModes (mi, cCur, mAcc) =
                        if mi >= nRec then (List.rev mAcc, cCur)
                        else
                          let
                            val recp = Vector.sub (recs, mi)
                            val dur = ii (#duration recp)
                            val (lit, cA) = CpModel.addBoolVar ("m_" ^ Int.toString t ^ "_" ^ Int.toString mi) cCur
                            val (iv, cB) = CpModel.addInterval {
                              name = "", enforcementLiterals = [lit],
                              start = CpModel.varExpr sv,
                              size = CpModel.constExpr dur,
                              endExpr = CpModel.varExpr ev
                            } cA
                            val () = recordRes (recp, SOME iv, SOME lit)
                          in mkModes (mi + 1, cB, lit :: mAcc) end
                      val (lits, cDone) = mkModes (0, c2, [])
                      val (_, cEo) = CpModel.addExactlyOne lits cDone
                    in (Vector.fromList (List.map SOME lits), cEo) end
              in
                buildTasks (t + 1, c3, {startVar = sv, endVar = ev, modeLits = modeLits} :: acc)
              end
          val (taskCps, cp1) = buildTasks (0, cp0, [])

          (* Precedence and RCPSP/max lag constraints *)
          fun addPrecs (t, cp) =
            if t >= nt then cp
            else
              let
                val tk = Vector.sub (#tasks prob, t)
                val tc1 = Vector.sub (taskCps, t)
                val sd = #successorDelays tk
                fun succLoop (si, cCur) =
                  if si >= Vector.length (#successors tk) then cCur
                  else
                    let
                      val succ = Vector.sub (#successors tk, si)
                      val tc2 = Vector.sub (taskCps, succ)
                    in
                      if Vector.length sd = 0 then
                        let
                          val (_, c') = CpModel.addLinear {
                            vars = [#startVar tc2, #endVar tc1],
                            coeffs = [z1, zm1],
                            domain = nonNegDom
                          } cCur
                        in succLoop (si + 1, c') end
                      else
                        let
                          val mat = Vector.sub (sd, si)
                          val nM1 = Vector.length (#modeLits tc1)
                          val nM2 = Vector.length (#modeLits tc2)
                          fun lp1 (m1, c1) =
                            if m1 >= nM1 then c1
                            else
                              let
                                val l1 = Vector.sub (#modeLits tc1, m1)
                                fun lp2 (m2, c2) =
                                  if m2 >= nM2 then lp1 (m1 + 1, c2)
                                  else
                                    let
                                      val l2 = Vector.sub (#modeLits tc2, m2)
                                      val lag = ii (Vector.sub (Vector.sub (mat, m1), m2))
                                      val enfs =
                                        (case l1 of SOME l => [l] | NONE => [])
                                        @ (case l2 of SOME l => [l] | NONE => [])
                                      val (_, c3) = CpModel.addConstraintWith {
                                        name = "",
                                        enforcementLiterals = enfs,
                                        kind = CpModel.Linear {
                                          vars = Vector.fromList [#startVar tc2, #startVar tc1],
                                          coeffs = Vector.fromList [z1, zm1],
                                          domain = FdDomain.interval (FdDomain.Finite lag, FdDomain.PosInf)
                                        }
                                      } c2
                                    in lp2 (m2 + 1, c3) end
                              in lp2 (0, c1) end
                        in succLoop (si + 1, lp1 (0, cCur)) end
                    end
              in addPrecs (t + 1, succLoop (0, cp)) end
          val cp2 = addPrecs (0, cp1)

          (* Resource constraints & RIP objective variables *)
          val ripObjTermsRev = ref ([] : (IntInf.int * int) list)
          fun addResources (r, cp) =
            if r >= nr then cp
            else
              let val res = Vector.sub (#resources prob, r)
              in
                if #isConsumerProducer prob then
                  let
                    val evs = Array.sub (cpResEvents, r)
                  in
                    if List.null evs then addResources (r + 1, cp)
                    else
                      let
                        val (_, cp') = CpModel.addConstraintWith {
                          name = "reservoir_" ^ Int.toString r,
                          enforcementLiterals = [],
                          kind = CpModel.Reservoir {
                            minLevel = ii (#minCapacity res),
                            maxLevel = ii (#maxCapacity res),
                            timeExprs = Vector.fromList (List.map #1 evs),
                            levelChanges = Vector.fromList (List.map #2 evs),
                            activeLiterals = Vector.fromList []
                          }
                        } cp
                      in addResources (r + 1, cp') end
                  end
                else if #renewable res then
                  let
                    val ivs = Array.sub (renewIvs, r)
                    val dems = Array.sub (renewDems, r)
                  in
                    if List.null ivs then addResources (r + 1, cp)
                    else if #isResourceInvestment prob then
                      let
                        val maxSum = List.foldl (fn (e, a) => IntInf.+ (a, #offset e)) z0 dems
                        val (capV, c1) = CpModel.addIntVar {name = "cap_" ^ Int.toString r, min = z0, max = maxSum} cp
                        val () =
                          if #unitCost res <> 0 then
                            ripObjTermsRev := (ii (#unitCost res), capV) :: !ripObjTermsRev
                          else ()
                        val (_, c2) = CpModel.addConstraintWith {
                          name = "cumul_" ^ Int.toString r,
                          enforcementLiterals = [],
                          kind = CpModel.Cumulative {
                            capacity = CpModel.varExpr capV,
                            intervals = Vector.fromList ivs,
                            demands = Vector.fromList dems
                          }
                        } c1
                      in addResources (r + 1, c2) end
                    else
                      let
                        val (_, c1) = CpModel.addConstraintWith {
                          name = "cumul_" ^ Int.toString r,
                          enforcementLiterals = [],
                          kind = CpModel.Cumulative {
                            capacity = CpModel.constExpr (ii (#maxCapacity res)),
                            intervals = Vector.fromList ivs,
                            demands = Vector.fromList dems
                          }
                        } cp
                      in addResources (r + 1, c1) end
                  end
                else
                  (* Non-renewable resource *)
                  let
                    val terms = Array.sub (nonRenewTerms, r)
                    val cBase = Array.sub (nonRenewConst, r)
                  in
                    if #isResourceInvestment prob then
                      let
                        val maxSum = List.foldl (fn ((d, _), a) => IntInf.+ (a, d)) cBase terms
                        val (capV, c1) = CpModel.addIntVar {name = "nrcap_" ^ Int.toString r, min = cBase, max = maxSum} cp
                        val () =
                          if #unitCost res <> 0 then
                            ripObjTermsRev := (ii (#unitCost res), capV) :: !ripObjTermsRev
                          else ()
                        val (_, c2) = CpModel.addLinear {
                          vars = capV :: List.map #2 terms,
                          coeffs = z1 :: List.map (fn (d, _) => IntInf.~ d) terms,
                          domain = FdDomain.interval (FdDomain.Finite cBase, FdDomain.PosInf)
                        } c1
                      in addResources (r + 1, c2) end
                    else
                      let
                        val remCap = IntInf.- (ii (#maxCapacity res), cBase)
                        val (_, c1) = CpModel.addLinear {
                          vars = List.map #2 terms,
                          coeffs = List.map #1 terms,
                          domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite remCap)
                        } cp
                      in addResources (r + 1, c1) end
                  end
              end
          val cp3 = addResources (0, cp2)

          (* Objective: RIP resource cost or Makespan *)
          val cp4 =
            if #isResourceInvestment prob then
              if List.null (!ripObjTermsRev) then cp3
              else CpModel.minimize (!ripObjTermsRev, 0.0) cp3
            else
              let
                val (mkVar, c1) = CpModel.addIntVar {name = "makespan", min = z0, max = horizon} cp3
                val (_, c2) = CpModel.addLinMax {
                  target = CpModel.varExpr mkVar,
                  exprs = Vector.map (fn tc => CpModel.varExpr (#endVar tc)) taskCps
                } c1
              in CpModel.minimize ([(z1, mkVar)], 0.0) c2 end

          val resp = CpSolver.solve (makeCpOpts (lim, cp4, false)) cp4
          val st = mapCpStatus (#status resp)
        in
          if (st <> Optimal andalso st <> Feasible) orelse Vector.length (#solution resp) = 0 then
            emptySol (st, "RCPSP/CpSat " ^ CpSolver.statusToString (#status resp) ^ ": " ^ #solutionInfo resp)
          else
            let
              val sv = #solution resp
              val starts = Vector.tabulate (nt, fn t => Vector.sub (sv, #startVar (Vector.sub (taskCps, t))))
              val recipes =
                Vector.tabulate (nt, fn t =>
                  let
                    val mls = #modeLits (Vector.sub (taskCps, t))
                    fun findM mi =
                      if mi + 1 >= Vector.length mls then mi
                      else
                        case Vector.sub (mls, mi) of
                          NONE => mi
                        | SOME lit => if Vector.sub (sv, lit) = z1 then mi else findM (mi + 1)
                  in findM 0 end)
              val mk =
                Vector.foldli (fn (t, stT, mx) =>
                  let
                    val tk = Vector.sub (#tasks prob, t)
                    val dur = ii (#duration (Vector.sub (#recipes tk, Vector.sub (recipes, t))))
                  in IntInf.max (mx, IntInf.+ (stT, dur)) end) z0 starts
              val sol0 : rcpsp_solution = {
                status = st, startOfTask = starts, selectedRecipeOfTask = recipes,
                makespan = mk, objectiveValue = mk, solverInfo = "RCPSP/CpSat"
              }
              val rep = checkRcpspSolution (prob, sol0)
            in
              {status = st,
               startOfTask = starts,
               selectedRecipeOfTask = recipes,
               makespan = mk,
               objectiveValue = #objective rep,
               solverInfo = "RCPSP/CpSat"}
            end
        end
    end

  (* ================================================================ *)
  (* 3. Course Scheduling                                             *)
  (* ================================================================ *)

  fun validateCourse (lim : L.t) (prob : course_problem) : unit =
    let
      val () = L.validate lim
      val nc = Vector.length (#courses prob)
      val nt = Vector.length (#teachers prob)
      val nr = Vector.length (#rooms prob)
      val totalSlots = #daysCount prob * #dailyTimeSlotCount prob
      val () =
        if #daysCount prob <= 0 orelse #dailyTimeSlotCount prob <= 0 then
          E.fail (E.InvalidModel, "course scheduling daysCount and dailyTimeSlotCount must be positive")
        else if nc > #maxJobs lim then
          E.fail (E.LimitExceeded, "course count exceeds maxJobs")
        else if totalSlots > #maxHorizon lim then
          E.fail (E.LimitExceeded, "total time slots exceed maxHorizon")
        else ()
      val totSecs = ref 0
      val () =
        Vector.appi (fn (ci, c) =>
          let
            val kT = Vector.length (#teacherIndices c)
          in
            if #meetingsCount c <= 0 orelse #meetingsCount c > #daysCount prob then
              E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " invalid meetingsCount")
            else if #consecutiveSlotsCount c <> 1 andalso #consecutiveSlotsCount c <> 2 then
              E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " consecutiveSlotsCount must be 1 or 2")
            else if #minCapacity c < 0 then
              E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " negative minCapacity")
            else if #maxCapacity c > 0 andalso #minCapacity c > #maxCapacity c then
              E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " minCapacity > maxCapacity")
            else if kT <> Vector.length (#teacherSectionCounts c) orelse kT = 0 then
              E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " invalid teacherIndices/teacherSectionCounts")
            else ();
            Vector.appi (fn (p, tr) =>
              let val sc = Vector.sub (#teacherSectionCounts c, p)
              in
                if tr < 0 orelse tr >= nt then
                  E.fail (E.InvalidIndex, "course " ^ Int.toString ci ^ " teacher index out of range")
                else if sc <= 0 then
                  E.fail (E.InvalidModel, "course " ^ Int.toString ci ^ " non-positive teacherSectionCounts")
                else totSecs := !totSecs + sc
              end) (#teacherIndices c);
            if !totSecs > #maxTasks lim then
              E.fail (E.LimitExceeded, "total course sections exceed maxTasks")
            else ();
            Vector.app (fn r =>
              if r < 0 orelse r >= nr then
                E.fail (E.InvalidIndex, "course " ^ Int.toString ci ^ " room index out of range")
              else ()) (#roomIndices c)
          end) (#courses prob)
      val () =
        Vector.appi (fn (si, st) =>
          Vector.app (fn c =>
            if c < 0 orelse c >= nc then
              E.fail (E.InvalidIndex, "student " ^ Int.toString si ^ " course index out of range")
            else ()) (#courseIndices st)) (#students prob)
      val () =
        Vector.appi (fn (ri, rm) =>
          if #capacity rm < 0 then
            E.fail (E.InvalidModel, "room " ^ Int.toString ri ^ " negative capacity")
          else ()) (#rooms prob)
    in () end

  fun expandSections (prob : course_problem) : (int * int * int) vector =
    (* Returns vector of (courseIndex, sectionNumber, teacherIndex) *)
    let
      val revAcc = ref ([] : (int * int * int) list)
      val () =
        Vector.appi (fn (ci, c) =>
          let
            val secNum = ref 0
            val () =
              Vector.appi (fn (p, tr) =>
                let
                  val cnt = Vector.sub (#teacherSectionCounts c, p)
                  fun lp k =
                    if k >= cnt then ()
                    else
                      (revAcc := (ci, !secNum, tr) :: !revAcc;
                       secNum := !secNum + 1;
                       lp (k + 1))
                in lp 0 end) (#teacherIndices c)
          in () end) (#courses prob)
    in Vector.fromList (List.rev (!revAcc)) end

  fun checkCourseSolution (prob : course_problem, sol : course_solution) : check_report =
    let
      val days = #daysCount prob
      val perDay = #dailyTimeSlotCount prob
      val totalSlots = days * perDay
      val secs = expandSections prob
      val nSecs = Vector.length secs
      val nc = Vector.length (#courses prob)
      val nt = Vector.length (#teachers prob)
      val nr = Vector.length (#rooms prob)
      val ns = Vector.length (#students prob)
      val violsRev = ref ([] : string list)

      val teacherRestricted =
        Vector.map (fn tr => IntSet.fromList (Vector.foldr op:: [] (#restrictedTimeSlots tr))) (#teachers prob)

      (* Map (course, sec) -> section global id *)
      val secIdMap =
        let
          fun lp (sid, mp) =
            if sid >= nSecs then mp
            else
              let val (ci, sn, _) = Vector.sub (secs, sid)
              in lp (sid + 1, IntMap.insert (mp, ci * (nSecs + 1) + sn, sid)) end
        in lp (0, IntMap.empty) end

      val secSlots = Array.array (nSecs, IntSet.empty)
      val secRooms = Array.array (nSecs, [] : int list)
      val teacherBusy = Array.tabulate (nt, fn _ => Array.array (totalSlots, false))
      val roomBusy = Array.tabulate (nr, fn _ => Array.array (totalSlots, false))
      val seenSec = Array.array (nSecs, false)

      val () =
        Vector.app (fn ca =>
          let
            val ci = #courseIndex ca
            val sn = #sectionNumber ca
            val key = ci * (nSecs + 1) + sn
          in
            case IntMap.find (secIdMap, key) of
              NONE => violsRev := ("unknown class assignment course=" ^ Int.toString ci
                                   ^ " sec=" ^ Int.toString sn) :: !violsRev
            | SOME sid =>
                let
                  val (_, _, tr) = Vector.sub (secs, sid)
                  val course = Vector.sub (#courses prob, ci)
                  val slots = #timeSlots ca
                  val rms = #roomIndices ca
                  val kConsec = #consecutiveSlotsCount course
                  val expSlots = #meetingsCount course * kConsec
                in
                  Array.update (seenSec, sid, true);
                  if Vector.length slots <> expSlots then
                    violsRev := ("course " ^ Int.toString ci ^ " sec " ^ Int.toString sn
                                 ^ " expected " ^ Int.toString expSlots ^ " slots") :: !violsRev
                  else ();
                  if Vector.length (#roomIndices course) > 0 andalso Vector.length rms <> Vector.length slots then
                    violsRev := ("course " ^ Int.toString ci ^ " sec " ^ Int.toString sn
                                 ^ " roomIndices length mismatch") :: !violsRev
                  else ();
                  let
                    val dayCounts = Array.array (days, 0)
                    val allowedRooms = IntSet.fromList (Vector.foldr op:: [] (#roomIndices course))
                    val restr = Vector.sub (teacherRestricted, tr)
                  in
                    Vector.appi (fn (p, sl) =>
                      if sl < 0 orelse sl >= totalSlots then
                        violsRev := ("slot " ^ Int.toString sl ^ " out of range") :: !violsRev
                      else
                        let val d = sl div perDay
                        in
                          Array.update (dayCounts, d, Array.sub (dayCounts, d) + 1);
                          Array.update (secSlots, sid, IntSet.add (Array.sub (secSlots, sid), sl));
                          if IntSet.member (restr, sl) then
                            violsRev := ("teacher " ^ Int.toString tr ^ " restricted at slot " ^ Int.toString sl) :: !violsRev
                          else ();
                          if Array.sub (Array.sub (teacherBusy, tr), sl) then
                            violsRev := ("teacher " ^ Int.toString tr ^ " double-booked at slot " ^ Int.toString sl) :: !violsRev
                          else Array.update (Array.sub (teacherBusy, tr), sl, true);
                          if Vector.length rms > p then
                            let val r = Vector.sub (rms, p)
                            in
                              if not (IntSet.member (allowedRooms, r)) then
                                violsRev := ("room " ^ Int.toString r ^ " not allowed for course " ^ Int.toString ci) :: !violsRev
                              else ();
                              if Array.sub (Array.sub (roomBusy, r), sl) then
                                violsRev := ("room " ^ Int.toString r ^ " double-booked at slot " ^ Int.toString sl) :: !violsRev
                              else Array.update (Array.sub (roomBusy, r), sl, true);
                              Array.update (secRooms, sid, r :: Array.sub (secRooms, sid))
                            end
                          else ()
                        end) slots;
                    let
                      fun chkDay d =
                        if d >= days then ()
                        else
                          let val cnt = Array.sub (dayCounts, d)
                          in
                            if cnt <> 0 andalso cnt <> kConsec then
                              violsRev := ("course " ^ Int.toString ci ^ " sec " ^ Int.toString sn
                                           ^ " invalid daily slot count on day " ^ Int.toString d) :: !violsRev
                            else ();
                            chkDay (d + 1)
                          end
                    in chkDay 0 end
                  end
                end
          end) (#classAssignments sol)

      val () =
        let
          fun chkS sid =
            if sid >= nSecs then ()
            else
              (if not (Array.sub (seenSec, sid)) then
                 violsRev := ("missing class assignment for section #" ^ Int.toString sid) :: !violsRev
               else ();
               chkS (sid + 1))
        in chkS 0 end

      (* Check student assignments, conflicts, and capacities *)
      val secEnroll = Array.array (nSecs, 0)
      val seenStud = Array.array (ns, false)
      val () =
        Vector.app (fn sa =>
          let val stIdx = #studentIndex sa
          in
            if stIdx < 0 orelse stIdx >= ns then
              violsRev := ("invalid studentIndex " ^ Int.toString stIdx) :: !violsRev
            else if Vector.length (#courseIndices sa) <> Vector.length (#sectionIndices sa) then
              violsRev := ("student " ^ Int.toString stIdx ^ " course/section length mismatch") :: !violsRev
            else
              let
                val () = Array.update (seenStud, stIdx, true)
                val reqCourses = IntSet.fromList (Vector.foldr op:: [] (#courseIndices (Vector.sub (#students prob, stIdx))))
                val gotCourses = ref IntSet.empty
                val busy = Array.array (totalSlots, false)
              in
                Vector.appi (fn (p, ci) =>
                  let
                    val sn = Vector.sub (#sectionIndices sa, p)
                    val key = ci * (nSecs + 1) + sn
                  in
                    gotCourses := IntSet.add (!gotCourses, ci);
                    case IntMap.find (secIdMap, key) of
                      NONE => violsRev := ("student " ^ Int.toString stIdx ^ " assigned invalid section") :: !violsRev
                    | SOME sid =>
                        (Array.update (secEnroll, sid, Array.sub (secEnroll, sid) + 1);
                         IntSet.app (fn sl =>
                           if Array.sub (busy, sl) then
                             violsRev := ("student " ^ Int.toString stIdx ^ " conflict at slot " ^ Int.toString sl) :: !violsRev
                           else Array.update (busy, sl, true)) (Array.sub (secSlots, sid)))
                  end) (#courseIndices sa);
                if not (IntSet.equal (reqCourses, !gotCourses)) then
                  violsRev := ("student " ^ Int.toString stIdx ^ " enrolled courses mismatch") :: !violsRev
                else ()
              end
          end) (#studentAssignments sol)

      val () =
        let
          fun chkSt i =
            if i >= ns then ()
            else
              (if not (Array.sub (seenStud, i)) andalso Vector.length (#courseIndices (Vector.sub (#students prob, i))) > 0 then
                 violsRev := ("missing student assignment for student " ^ Int.toString i) :: !violsRev
               else ();
               chkSt (i + 1))
        in chkSt 0 end

      val () =
        let
          fun chkCap sid =
            if sid >= nSecs then ()
            else
              let
                val (ci, sn, _) = Vector.sub (secs, sid)
                val course = Vector.sub (#courses prob, ci)
                val enr = Array.sub (secEnroll, sid)
              in
                if enr < #minCapacity course then
                  violsRev := ("course " ^ Int.toString ci ^ " sec " ^ Int.toString sn ^ " below minCapacity") :: !violsRev
                else if #maxCapacity course > 0 andalso enr > #maxCapacity course then
                  violsRev := ("course " ^ Int.toString ci ^ " sec " ^ Int.toString sn ^ " exceeds maxCapacity") :: !violsRev
                else ();
                List.app (fn r =>
                  if enr > #capacity (Vector.sub (#rooms prob, r)) then
                    violsRev := ("room " ^ Int.toString r ^ " capacity exceeded by course "
                                 ^ Int.toString ci ^ " sec " ^ Int.toString sn) :: !violsRev
                  else ()) (Array.sub (secRooms, sid));
                chkCap (sid + 1)
              end
        in chkCap 0 end
      val () = ignore nc
      val viols = List.rev (!violsRev)
    in
      {feasible = List.null viols, objective = z0, violations = viols}
    end

  fun solveCourse (opts : options) (prob : course_problem) : course_solution =
    let
      val lim = #limits opts
      val () = validateCourse lim prob
      val days = #daysCount prob
      val perDay = #dailyTimeSlotCount prob
      val totalSlots = days * perDay
      val nc = Vector.length (#courses prob)
      val nt = Vector.length (#teachers prob)
      val nr = Vector.length (#rooms prob)
      val ns = Vector.length (#students prob)
      val secs = expandSections prob
      val nSecs = Vector.length secs

      fun emptySol (st : status, msg : string) : course_solution = {
        status = st, message = msg,
        classAssignments = Vector.fromList [],
        studentAssignments = Vector.fromList []
      }
    in
      if nSecs = 0 then emptySol (Optimal, "no sections to schedule")
      else
        let
          val teacherRestricted =
            Vector.map (fn tr => IntSet.fromList (Vector.foldr op:: [] (#restrictedTimeSlots tr))) (#teachers prob)
          val cp0 = CpModel.withName (#displayName prob, CpModel.empty ())

          (* For each section sid, valid start slots -> meetLit; per slot -> occLits covering that slot *)
          val secMeet = Array.array (nSecs, [] : (int * int) list) (* (startSlot, lit) *)
          val secOcc = Array.tabulate (nSecs, fn _ => Array.array (totalSlots, [] : int list))
          val secRoomVars = Array.array (nSecs, [] : (int * int * int) list) (* (startSlot, roomIdx, lit) *)
          val teacherSlotLits = Array.tabulate (nt, fn _ => Array.array (totalSlots, [] : int list))
          val roomSlotLits = Array.tabulate (nr, fn _ => Array.array (totalSlots, [] : int list))
          val courseSecIds = Array.array (nc, [] : int list)
          val () =
            Vector.appi (fn (sid, (ci, _, _)) =>
              Array.update (courseSecIds, ci, sid :: Array.sub (courseSecIds, ci))) secs

          fun buildSections (sid, cp) =
            if sid >= nSecs then cp
            else
              let
                val (ci, _, tr) = Vector.sub (secs, sid)
                val course = Vector.sub (#courses prob, ci)
                val kConsec = #consecutiveSlotsCount course
                val restr = Vector.sub (teacherRestricted, tr)
                val roomsC = #roomIndices course

                fun buildDay (d, cCur, allLitsAcc) =
                  if d >= days then (cCur, List.rev allLitsAcc)
                  else
                    let
                      fun buildSlot (p, cS, dayLitsAcc) =
                        if p + kConsec > perDay then (cS, List.rev dayLitsAcc)
                        else
                          let
                            val sl = d * perDay + p
                            val blocked =
                              IntSet.member (restr, sl)
                              orelse (kConsec = 2 andalso IntSet.member (restr, sl + 1))
                          in
                            if blocked then buildSlot (p + 1, cS, dayLitsAcc)
                            else
                              let
                                val (ml, c1) = CpModel.addBoolVar
                                  ("meet_" ^ Int.toString sid ^ "_" ^ Int.toString sl) cS
                                val () = Array.update (secMeet, sid, (sl, ml) :: Array.sub (secMeet, sid))
                                val () =
                                  let
                                    fun markOff off =
                                      if off >= kConsec then ()
                                      else
                                        (Array.update (Array.sub (secOcc, sid), sl + off,
                                           ml :: Array.sub (Array.sub (secOcc, sid), sl + off));
                                         Array.update (Array.sub (teacherSlotLits, tr), sl + off,
                                           ml :: Array.sub (Array.sub (teacherSlotLits, tr), sl + off));
                                         markOff (off + 1))
                                  in markOff 0 end
                                val c2 =
                                  if Vector.length roomsC = 0 then c1
                                  else
                                    let
                                      fun mkRm (riPos, cR, rLitsAcc) =
                                        if riPos >= Vector.length roomsC then
                                          let
                                            (* sum rLits = ml *)
                                            val (_, cEq) = CpModel.addLinear {
                                              vars = ml :: rLitsAcc,
                                              coeffs = zm1 :: List.map (fn _ => z1) rLitsAcc,
                                              domain = FdDomain.singleton z0
                                            } cR
                                          in cEq end
                                        else
                                          let
                                            val r = Vector.sub (roomsC, riPos)
                                            val (rl, cR1) = CpModel.addBoolVar "" cR
                                            val () = Array.update (secRoomVars, sid,
                                              (sl, r, rl) :: Array.sub (secRoomVars, sid))
                                            val () =
                                              let
                                                fun markOff off =
                                                  if off >= kConsec then ()
                                                  else
                                                    (Array.update (Array.sub (roomSlotLits, r), sl + off,
                                                       rl :: Array.sub (Array.sub (roomSlotLits, r), sl + off));
                                                     markOff (off + 1))
                                              in markOff 0 end
                                          in mkRm (riPos + 1, cR1, rl :: rLitsAcc) end
                                    in mkRm (0, c1, []) end
                              in buildSlot (p + 1, c2, ml :: dayLitsAcc) end
                          end
                      val (cD, dLits) = buildSlot (0, cCur, [])
                      val cD2 =
                        if List.length dLits <= 1 then cD
                        else #2 (CpModel.addAtMostOne dLits cD)
                    in buildDay (d + 1, cD2, dLits @ allLitsAcc) end

                val (cpA, allMLits) = buildDay (0, cp, [])
                val (_, cpB) = CpModel.addLinear {
                  vars = allMLits,
                  coeffs = List.map (fn _ => z1) allMLits,
                  domain = FdDomain.singleton (ii (#meetingsCount course))
                } cpA
              in buildSections (sid + 1, cpB) end
          val cp1 = buildSections (0, cp0)

          (* Teacher & Room no-conflict constraints *)
          fun addSlotAtMostOne (arr, count, cp) =
            let
              fun outer (i, c1) =
                if i >= count then c1
                else
                  let
                    val row = Array.sub (arr, i)
                    fun inner (sl, c2) =
                      if sl >= totalSlots then outer (i + 1, c2)
                      else
                        let val ls = Array.sub (row, sl)
                        in
                          if List.length ls <= 1 then inner (sl + 1, c2)
                          else inner (sl + 1, #2 (CpModel.addAtMostOne ls c2))
                        end
                  in inner (0, c1) end
            in outer (0, cp) end
          val cp2 = addSlotAtMostOne (teacherSlotLits, nt, cp1)
          val cp3 = addSlotAtMostOne (roomSlotLits, nr, cp2)

          (* Student enrollment, section capacities, room capacities, and student time conflicts *)
          val secEnrollVars = Array.array (nSecs, [] : int list)
          val studChoice = Array.array (ns, [] : (int * (int * int) list) list) (* (courseIdx, [(sid, lit)]) *)

          fun buildStudents (stIdx, cp) =
            if stIdx >= ns then cp
            else
              let
                val st = Vector.sub (#students prob, stIdx)
                val reqCourses = ListSort.sortUnique Int.compare (Vector.foldr op:: [] (#courseIndices st))
                val studSlotAttends = Array.array (totalSlots, [] : int list)

                fun loopC ([], cCur, chAcc) = (cCur, List.rev chAcc)
                  | loopC (ci :: rest, cCur, chAcc) =
                      let
                        val sids = List.rev (Array.sub (courseSecIds, ci))
                        fun mkE ([], cE, eAcc) = (cE, List.rev eAcc)
                          | mkE (sid :: sRest, cE, eAcc) =
                              let
                                val (el, c1) =
                                  if List.length sids = 1 then CpModel.addConstant z1 cE
                                  else CpModel.addBoolVar ("enr_" ^ Int.toString stIdx ^ "_" ^ Int.toString sid) cE
                                val () = Array.update (secEnrollVars, sid, el :: Array.sub (secEnrollVars, sid))
                                (* Link student slot attendance *)
                                fun linkSlots (sl, cS) =
                                  if sl >= totalSlots then cS
                                  else
                                    let val occLits = Array.sub (Array.sub (secOcc, sid), sl)
                                    in
                                      if List.null occLits then linkSlots (sl + 1, cS)
                                      else
                                        let
                                          val (att, cS1) = CpModel.addBoolVar "" cS
                                          (* For each occLit m: el AND m => att  i.e. BoolOr [not el, not m, att] *)
                                          val cS2 = List.foldl (fn (m, cx) =>
                                            #2 (CpModel.addBoolOr [CpModel.notLit el, CpModel.notLit m, att] cx))
                                            cS1 occLits
                                          val () = Array.update (studSlotAttends, sl, att :: Array.sub (studSlotAttends, sl))
                                        in linkSlots (sl + 1, cS2) end
                                    end
                                val c2 = linkSlots (0, c1)
                              in mkE (sRest, c2, (sid, el) :: eAcc) end
                        val (cDone, pairs) = mkE (sids, cCur, [])
                        val cEo =
                          if List.length pairs <= 1 then cDone
                          else #2 (CpModel.addExactlyOne (List.map #2 pairs) cDone)
                      in loopC (rest, cEo, (ci, pairs) :: chAcc) end

                val (cpA, choices) = loopC (reqCourses, cp, [])
                val () = Array.update (studChoice, stIdx, choices)
                (* Student attends at most 1 section per slot *)
                fun addStSlots (sl, cS) =
                  if sl >= totalSlots then cS
                  else
                    let val ls = Array.sub (studSlotAttends, sl)
                    in
                      if List.length ls <= 1 then addStSlots (sl + 1, cS)
                      else addStSlots (sl + 1, #2 (CpModel.addAtMostOne ls cS))
                    end
              in buildStudents (stIdx + 1, addStSlots (0, cpA)) end
          val cp4 = buildStudents (0, cp3)

          (* Section min/max capacity & room capacity constraints *)
          fun addSecCaps (sid, cp) =
            if sid >= nSecs then cp
            else
              let
                val (ci, _, _) = Vector.sub (secs, sid)
                val course = Vector.sub (#courses prob, ci)
                val eVars = Array.sub (secEnrollVars, sid)
                val lo = ii (#minCapacity course)
                val hi = if #maxCapacity course > 0 then FdDomain.Finite (ii (#maxCapacity course)) else FdDomain.PosInf
                val cpA =
                  if #minCapacity course > 0 orelse #maxCapacity course > 0 then
                    #2 (CpModel.addLinear {
                      vars = eVars,
                      coeffs = List.map (fn _ => z1) eVars,
                      domain = FdDomain.interval (FdDomain.Finite lo, hi)
                    } cp)
                  else cp
                (* Room capacity: if rl = 1 (room r used), enrollment <= room[r].capacity *)
                val cpB =
                  List.foldl (fn ((_, r, rl), cR) =>
                    let val rCap = ii (#capacity (Vector.sub (#rooms prob, r)))
                    in
                      #2 (CpModel.addConstraintWith {
                        name = "",
                        enforcementLiterals = [rl],
                        kind = CpModel.Linear {
                          vars = Vector.fromList eVars,
                          coeffs = Vector.fromList (List.map (fn _ => z1) eVars),
                          domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite rCap)
                        }
                      } cR)
                    end) cpA (Array.sub (secRoomVars, sid))
              in addSecCaps (sid + 1, cpB) end
          val cp5 = addSecCaps (0, cp4)

          val resp = CpSolver.solve (makeCpOpts (lim, cp5, false)) cp5
          val st = mapCpStatus (#status resp)
        in
          if (st <> Optimal andalso st <> Feasible) orelse Vector.length (#solution resp) = 0 then
            emptySol (st, "Course/CpSat " ^ CpSolver.statusToString (#status resp))
          else
            let
              val sv = #solution resp
              val classAssigns =
                Vector.tabulate (nSecs, fn sid =>
                  let
                    val (ci, sn, _) = Vector.sub (secs, sid)
                    val course = Vector.sub (#courses prob, ci)
                    val kConsec = #consecutiveSlotsCount course
                    val hasRooms = Vector.length (#roomIndices course) > 0
                    val chosenStarts =
                      ListSort.sort Int.compare
                        (List.mapPartial (fn (sl, ml) => if Vector.sub (sv, ml) = z1 then SOME sl else NONE)
                           (Array.sub (secMeet, sid)))
                    fun findRoom sl =
                      case List.find (fn (s0, _, rl) => s0 = sl andalso Vector.sub (sv, rl) = z1)
                             (Array.sub (secRoomVars, sid)) of
                        SOME (_, r, _) => r
                      | NONE => 0
                    val slotsList =
                      List.concat (List.map (fn sl =>
                        if kConsec = 2 then [sl, sl + 1] else [sl]) chosenStarts)
                    val roomsList =
                      if not hasRooms then []
                      else List.concat (List.map (fn sl =>
                        let val r = findRoom sl
                        in if kConsec = 2 then [r, r] else [r] end) chosenStarts)
                  in
                    {courseIndex = ci, sectionNumber = sn,
                     timeSlots = Vector.fromList slotsList,
                     roomIndices = Vector.fromList roomsList}
                  end)
              val studAssigns =
                Vector.tabulate (ns, fn stIdx =>
                  let
                    val ch = Array.sub (studChoice, stIdx)
                    val pairs =
                      List.map (fn (ci, ePairs) =>
                        let
                          val sid =
                            case List.find (fn (_, el) => Vector.sub (sv, el) = z1) ePairs of
                              SOME (s, _) => s
                            | NONE => #1 (hd ePairs)
                          val (_, sn, _) = Vector.sub (secs, sid)
                        in (ci, sn) end) ch
                  in
                    {studentIndex = stIdx,
                     courseIndices = Vector.fromList (List.map #1 pairs),
                     sectionIndices = Vector.fromList (List.map #2 pairs)}
                  end)
            in
              {status = st,
               message = "Course/CpSat",
               classAssignments = classAssigns,
               studentAssignments = studAssigns}
            end
        end
    end
end
