(* Standalone Rune-only example: Taillard-style Job-Shop & PSPLIB Multi-Mode
   RCPSP over CP-SAT (`NoOverlap`/`Cumulative` + deterministic `PortfolioSearch`)
   and `lib/math/combopt` (`Schedule`):
     - 4x4 Taillard-style Job-Shop Scheduling problem (exact makespan = 13)
       modeled directly with `CpModel.addInterval` + `CpModel.NoOverlap`,
       solved under both `CpSolver.AutomaticSearch` and deterministic
       `CpSolver.PortfolioSearch` (`solvePortfolio`), verified with
       `CpModelChecker.validateModel` and `CpModelChecker.checkSolution`, and
       cross-checked against `CombOptCodec.parseJssp` + `Schedule.solveJobShop`
       + `Schedule.checkJobShopSolution`
     - 6-task PSPLIB multi-mode RCPSP (renewable + non-renewable resources,
       exact makespan = 8) parsed via `CombOptCodec.parseRcpspPsplib`, solved
       via `Schedule.solveRcpsp`, verified with `Schedule.checkRcpspSolution`,
       and cross-checked by projecting optimal modes into a direct CP-SAT
       `Cumulative` model solved with `CpSolver.solvePortfolio`
     - Binary Protobuf round-trips (`CpSatIo.writeModelProto`/`readModelProto`,
       `CpSatIo.writeResponseProto`/`readResponseProto`,
       `CombOptIo.writeJsspProto`/`readJsspProto`,
       `CombOptIo.writeRcpspProto`/`readRcpspProto`)
     - Optional `--out DIR` (or `--out=DIR`) writes `jssp_cpsat.pb`,
       `jssp_response.pb`, `rcpsp_cpsat.pb`, `jssp_problem.pb`,
       `rcpsp_problem.pb`, `results.json`, and `report.md`. *)
structure CpSatJobShopRcpspExample =
struct
  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cpsat_jobshop_rcpsp failed: " ^ msg)

  fun fmtIntInf (n : IntInf.int) : string =
    String.translate (fn #"~" => "-" | c => str c) (IntInf.toString n)

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  fun leDom (bound : int) : FdDomain.t =
    FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii bound))

  (* ---- Taillard-style 4x4 Job-Shop instance (proven exact makespan = 13) ---- *)

  val numJobs = 4
  val numMachines = 4
  val jsspHorizon = 30

  val jsspJobs : (int * int) list list = [
    [(0, 3), (1, 2), (2, 4), (3, 2)],
    [(1, 4), (2, 2), (3, 3), (0, 2)],
    [(2, 3), (3, 3), (0, 2), (1, 3)],
    [(3, 2), (0, 4), (1, 2), (2, 3)]
  ]

  val jsspOrlibText : string = String.concatWith "\n" [
    "instance taillard_4x4_demo",
    "4 4",
    "0 3 1 2 2 4 3 2",
    "1 4 2 2 3 3 0 2",
    "2 3 3 3 0 2 1 3",
    "3 2 0 4 1 2 2 3",
    ""
  ]

  type task_var = {
    job : int,
    step : int,
    machine : int,
    duration : int,
    startVar : int,
    endVar : int
  }

  fun buildDirectJsspCpModel () : CpModel.t * int * task_var list =
    let
      val m0 = CpModel.withName ("taillard_4x4_cpsat", CpModel.empty ())
      val (makespanVar, m1) =
        CpModel.addIntVar {name = "makespan", min = z0, max = ii jsspHorizon} m0

      fun addJob (jIdx, ops, mCur, machIvs, varsAcc) =
        let
          fun loop (_, [], _, mC, mIvs, vAcc) = (mC, mIvs, vAcc)
            | loop (sIdx, (mach, dur) :: rest, prevEndOpt, mC, mIvs, vAcc) =
                let
                  val tag = "j" ^ Int.toString jIdx ^ "_s" ^ Int.toString sIdx
                  val (sv, mA) =
                    CpModel.addIntVar {
                      name = "start_" ^ tag,
                      min = z0,
                      max = ii (jsspHorizon - dur)
                    } mC
                  val (ev, mB) =
                    CpModel.addIntVar {
                      name = "end_" ^ tag,
                      min = ii dur,
                      max = ii jsspHorizon
                    } mA
                  val (ivId, mD) =
                    CpModel.addInterval {
                      name = "iv_" ^ tag,
                      enforcementLiterals = [],
                      start = CpModel.varExpr sv,
                      size = CpModel.constExpr (ii dur),
                      endExpr = CpModel.varExpr ev
                    } mB
                  val mE =
                    case prevEndOpt of
                      NONE => mD
                    | SOME pe =>
                        #2 (CpModel.addLinear {
                          vars = [pe, sv],
                          coeffs = [z1, ii ~1],
                          domain = leDom 0
                        } mD)
                  val (_, mF) =
                    CpModel.addLinear {
                      vars = [ev, makespanVar],
                      coeffs = [z1, ii ~1],
                      domain = leDom 0
                    } mE
                  val mIvs' =
                    List.tabulate (numMachines, fn k =>
                      let val cur = List.nth (mIvs, k)
                      in if k = mach then ivId :: cur else cur end)
                  val tv : task_var = {
                    job = jIdx,
                    step = sIdx,
                    machine = mach,
                    duration = dur,
                    startVar = sv,
                    endVar = ev
                  }
                in
                  loop (sIdx + 1, rest, SOME ev, mF, mIvs', tv :: vAcc)
                end
        in
          loop (0, ops, NONE, mCur, machIvs, varsAcc)
        end

      fun addAllJobs (_, [], mC, mIvs, vAcc) = (mC, mIvs, List.rev vAcc)
        | addAllJobs (j, ops :: rest, mC, mIvs, vAcc) =
            let val (m', mIvs', vAcc') = addJob (j, ops, mC, mIvs, vAcc)
            in addAllJobs (j + 1, rest, m', mIvs', vAcc') end

      val initMachIvs = List.tabulate (numMachines, fn _ => [])
      val (m2, machIvs, taskVars) = addAllJobs (0, jsspJobs, m1, initMachIvs, [])

      fun addNoOverlaps (_, [], mC) = mC
        | addNoOverlaps (k, ivs :: rest, mC) =
            let
              val (_, m') =
                CpModel.addConstraintWith {
                  name = "machine_" ^ Int.toString k ^ "_no_overlap",
                  enforcementLiterals = [],
                  kind = CpModel.NoOverlap (Vector.fromList (List.rev ivs))
                } mC
            in
              addNoOverlaps (k + 1, rest, m')
            end

      val m3 = addNoOverlaps (0, machIvs, m2)
      val m4 = CpModel.minimize ([(z1, makespanVar)], 0.0) m3
    in
      (m4, makespanVar, taskVars)
    end

  (* ---- PSPLIB Multi-Mode RCPSP (.mm): 1 renewable (cap 5), 1 non-renewable (cap 10) ---- *)
  (* Proven optimal makespan = 8 (at most 1 fast mode fits inside N1 cap 10). *)

  val psplibMmText : string = String.concatWith "\n" [
    "************************************************************************",
    "jobs (incl. supersource/sink ): 6",
    "horizon                       : 30",
    "RESOURCES",
    "  - renewable                 : 1 R",
    "  - nonrenewable              : 1 N",
    "  - doubly constrained        : 0 D",
    "************************************************************************",
    "PRECEDENCE RELATIONS:",
    "jobnr. #modes #successors successors",
    "  1      1          2        2 3",
    "  2      2          2        4 5",
    "  3      2          1        5",
    "  4      2          1        6",
    "  5      2          1        6",
    "  6      1          0",
    "************************************************************************",
    "REQUESTS/DURATIONS:",
    "jobnr. mode duration R 1 N 1",
    "  1      1     0      0   0",
    "  2      1     2      3   4",
    "         2     4      2   2",
    "  3      1     3      3   4",
    "         2     5      2   2",
    "  4      1     2      3   4",
    "         2     4      2   2",
    "  5      1     2      3   4",
    "         2     4      2   2",
    "  6      1     0      0   0",
    "************************************************************************",
    "RESOURCEAVAILABILITIES:",
    "R 1 N 1",
    "5 10",
    ""
  ]

  (* Project selected optimal modes from multi-mode RCPSP into a direct CP-SAT
     Cumulative + precedence model to verify cross-model agreement. *)
  fun buildDirectCumulativeCpModel (prob : Schedule.rcpsp_problem,
                                    selectedModes : int vector) : CpModel.t * int * int vector =
    let
      val nTasks = Vector.length (#tasks prob)
      val horizon = 30
      val rCap = #maxCapacity (Vector.sub (#resources prob, 0))
      val m0 = CpModel.withName ("rcpsp_cumulative_cpsat", CpModel.empty ())
      val (mkVar, m1) = CpModel.addIntVar {name = "makespan", min = z0, max = ii horizon} m0

      fun addTasks (t, mC, sRev, eRev, ivRev, demRev) =
        if t >= nTasks then
          (mC, Vector.fromList (List.rev sRev), Vector.fromList (List.rev eRev),
           List.rev ivRev, List.rev demRev)
        else
          let
            val task = Vector.sub (#tasks prob, t)
            val modeIdx = Vector.sub (selectedModes, t)
            val recipe = Vector.sub (#recipes task, modeIdx)
            val dur = #duration recipe
            val rDem =
              let
                val k = Vector.length (#resources recipe)
                fun findR i =
                  if i >= k then 0
                  else if Vector.sub (#resources recipe, i) = 0 then
                    Vector.sub (#demands recipe, i)
                  else findR (i + 1)
              in findR 0 end
            val (sv, mA) =
              CpModel.addIntVar {
                name = "t" ^ Int.toString t ^ "_start",
                min = z0,
                max = ii (horizon - dur)
              } mC
            val (ev, mB) =
              CpModel.addIntVar {
                name = "t" ^ Int.toString t ^ "_end",
                min = ii dur,
                max = ii horizon
              } mA
            val (ivId, mD) =
              CpModel.addInterval {
                name = "t" ^ Int.toString t ^ "_iv",
                enforcementLiterals = [],
                start = CpModel.varExpr sv,
                size = CpModel.constExpr (ii dur),
                endExpr = CpModel.varExpr ev
              } mB
            val (_, mE) =
              CpModel.addLinear {
                vars = [ev, mkVar],
                coeffs = [z1, ii ~1],
                domain = leDom 0
              } mD
            val (ivRev', demRev') =
              if dur > 0 andalso rDem > 0 then
                (ivId :: ivRev, CpModel.constExpr (ii rDem) :: demRev)
              else (ivRev, demRev)
          in
            addTasks (t + 1, mE, sv :: sRev, ev :: eRev, ivRev', demRev')
          end

      val (m2, startVars, endVars, cumIvs, cumDems) = addTasks (0, m1, [], [], [], [])

      fun addPrecs (t, mC) =
        if t >= nTasks then mC
        else
          let
            val succs = #successors (Vector.sub (#tasks prob, t))
            val ev = Vector.sub (endVars, t)
            val m' =
              Vector.foldl (fn (u, mAcc) =>
                #2 (CpModel.addLinear {
                  vars = [ev, Vector.sub (startVars, u)],
                  coeffs = [z1, ii ~1],
                  domain = leDom 0
                } mAcc)) mC succs
          in
            addPrecs (t + 1, m')
          end

      val m3 = addPrecs (0, m2)
      val (_, m4) =
        CpModel.addConstraintWith {
          name = "renewable_r1_cumulative",
          enforcementLiterals = [],
          kind = CpModel.Cumulative {
            capacity = CpModel.constExpr (ii rCap),
            intervals = Vector.fromList cumIvs,
            demands = Vector.fromList cumDems
          }
        } m3
      val m5 = CpModel.minimize ([(z1, mkVar)], 0.0) m4
    in
      (m5, mkVar, startVars)
    end

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Taillard-style 4x4 Job-Shop: CP-SAT NoOverlap + PortfolioSearch *)
      (* ================================================================== *)
      val (jsspCpModel, mkVar, taskVars) = buildDirectJsspCpModel ()
      val () = need (CpModelChecker.validateModel jsspCpModel = NONE,
                     "direct JSSP CpModel failed validation")

      val autoOpts : CpSolver.options = {
        presolve = true,
        symmetry = true,
        probing = true,
        useLp = true,
        useCuts = true,
        maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false,
        maxSolutions = NONE,
        fillTightenedDomains = false,
        randomSeed = 0w20261231,
        limits = CpSatLimits.strict
      }
      val portOpts : CpSolver.options = {
        presolve = true,
        symmetry = true,
        probing = true,
        useLp = true,
        useCuts = true,
        maxCutRounds = 4,
        searchBranching = CpSolver.PortfolioSearch,
        enumerateAllSolutions = false,
        maxSolutions = NONE,
        fillTightenedDomains = false,
        randomSeed = 0w20261231,
        limits = CpSatLimits.strict
      }
      val pCfg : CpSolver.portfolio_options = {
        enableCoreGuided = true,
        enableLbTree = true,
        enableLns = true,
        enableFeasibilityPump = true,
        enableViolationLs = true,
        quantumConflicts = 16,
        maxRounds = 12,
        maxSolutionPool = 6
      }

      val jsspAuto = CpSolver.solve autoOpts jsspCpModel
      val jsspPort1 = CpSolver.solvePortfolio portOpts pCfg jsspCpModel
      val jsspPort2 = CpSolver.solvePortfolio portOpts pCfg jsspCpModel

      val () = need (#status jsspAuto = CpSolver.Optimal,
                     "JSSP AutomaticSearch did not prove Optimal")
      val () = need (#status jsspPort1 = CpSolver.Optimal,
                     "JSSP PortfolioSearch did not prove Optimal")
      val () = need (CpModelChecker.checkSolution (jsspCpModel, #solution jsspAuto) = NONE,
                     "JSSP AutomaticSearch solution failed CpModelChecker")
      val () = need (CpModelChecker.checkSolution (jsspCpModel, #solution jsspPort1) = NONE,
                     "JSSP PortfolioSearch solution failed CpModelChecker")
      val () = need (#solution jsspPort1 = #solution jsspPort2
                     andalso #numConflicts (#stats jsspPort1) = #numConflicts (#stats jsspPort2),
                     "PortfolioSearch is not bit-for-bit deterministic for identical seed")

      val jsspCpMakespan = Vector.sub (#solution jsspPort1, mkVar)
      val () = need (jsspCpMakespan = ii 13,
                     "expected exact 4x4 JSSP makespan = 13, got " ^ fmtIntInf jsspCpMakespan)
      val () = need (Vector.sub (#solution jsspAuto, mkVar) = jsspCpMakespan,
                     "AutomaticSearch and PortfolioSearch makespan disagreement")

      (* Cross-check against high-level Schedule.solveJobShop & CombOptCodec *)
      val jsspProb = CombOptCodec.parseJssp CombOptLimits.strict jsspOrlibText
      val jsspSchedOpts : Schedule.options = {
        horizonOverride = NONE,
        limits = CombOptLimits.strict
      }
      val jsspSchedSol = Schedule.solveJobShop jsspSchedOpts jsspProb
      val jsspSchedRep = Schedule.checkJobShopSolution (jsspProb, jsspSchedSol)
      val () = need (#status jsspSchedSol = Schedule.Optimal,
                     "Schedule.solveJobShop did not prove Optimal")
      val () = need (#feasible jsspSchedRep,
                     "Schedule.checkJobShopSolution reported violations: "
                     ^ String.concatWith "; " (#violations jsspSchedRep))
      val () = need (#makespan jsspSchedSol = jsspCpMakespan
                     andalso #objective jsspSchedRep = jsspCpMakespan,
                     "Schedule.solveJobShop disagrees with direct CP-SAT makespan")

      (* ================================================================== *)
      (* 2. PSPLIB Multi-Mode RCPSP + Direct CP-SAT Cumulative Cross-Check  *)
      (* ================================================================== *)
      val rcpspProb = CombOptCodec.parseRcpspPsplib CombOptLimits.strict psplibMmText
      val rcpspSol = Schedule.solveRcpsp jsspSchedOpts rcpspProb
      val rcpspRep = Schedule.checkRcpspSolution (rcpspProb, rcpspSol)
      val () = need (#status rcpspSol = Schedule.Optimal,
                     "Schedule.solveRcpsp did not prove Optimal")
      val () = need (#feasible rcpspRep,
                     "Schedule.checkRcpspSolution reported violations: "
                     ^ String.concatWith "; " (#violations rcpspRep))
      val () = need (#makespan rcpspSol = ii 8 andalso #objective rcpspRep = ii 8,
                     "expected exact multi-mode RCPSP makespan = 8, got "
                     ^ fmtIntInf (#makespan rcpspSol))

      (* Verify projected optimal modes directly with CpModel.Cumulative *)
      val (rcpspCpModel, rcpspMkVar, rcpspStartVars) =
        buildDirectCumulativeCpModel (rcpspProb, #selectedRecipeOfTask rcpspSol)
      val () = need (CpModelChecker.validateModel rcpspCpModel = NONE,
                     "direct RCPSP Cumulative CpModel failed validation")
      val rcpspCpResp = CpSolver.solvePortfolio portOpts pCfg rcpspCpModel
      val () = need (#status rcpspCpResp = CpSolver.Optimal,
                     "direct CP-SAT Cumulative solve did not prove Optimal")
      val () = need (CpModelChecker.checkSolution (rcpspCpModel, #solution rcpspCpResp) = NONE,
                     "direct CP-SAT Cumulative solution failed CpModelChecker")
      val rcpspCpMakespan = Vector.sub (#solution rcpspCpResp, rcpspMkVar)
      val () = need (rcpspCpMakespan = #makespan rcpspSol,
                     "direct CP-SAT Cumulative makespan disagrees with Schedule.solveRcpsp")

      (* ================================================================== *)
      (* 3. Export .pb, results.json & report.md + Verify Disk Round-Trips  *)
      (* ================================================================== *)
      val (pbJsspSz, pbRespSz, pbRcpspSz, pbSchedJsspSz, pbSchedRcpspSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pJsspCp = OS.Path.concat (dir, "jssp_cpsat.pb")
            val pJsspResp = OS.Path.concat (dir, "jssp_response.pb")
            val pRcpspCp = OS.Path.concat (dir, "rcpsp_cpsat.pb")
            val pJsspProb = OS.Path.concat (dir, "jssp_problem.pb")
            val pRcpspProb = OS.Path.concat (dir, "rcpsp_problem.pb")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")

            (* Binary CpModelProto + CpSolverResponse round-trips *)
            val () = CpSatIo.writeModelProto {compress = false} (pJsspCp, jsspCpModel)
            val jsspReload = CpSatIo.readModelProto CpSatLimits.strict pJsspCp
            val () = need (CpModelChecker.validateModel jsspReload = NONE,
                           "reloaded JSSP CpModelProto failed validation")
            val jsspReloadSol = CpSolver.solve autoOpts jsspReload
            val () = need (#status jsspReloadSol = CpSolver.Optimal
                           andalso Real.abs (#objectiveValue jsspReloadSol - 13.0) < 1.0e~6,
                           "reloaded JSSP CpModelProto did not solve to 13")

            val () = CpSatIo.writeResponseProto {compress = false} (pJsspResp, jsspPort1)
            val respReload = CpSatIo.readResponseProto CpSatLimits.strict pJsspResp
            val () = need (#status respReload = CpSolver.Optimal
                           andalso #solution respReload = #solution jsspPort1,
                           "reloaded CpSolverResponse mismatch")

            val () = CpSatIo.writeModelProto {compress = false} (pRcpspCp, rcpspCpModel)
            val rcpspCpReload = CpSatIo.readModelProto CpSatLimits.strict pRcpspCp
            val () = need (CpModel.numVars rcpspCpReload = CpModel.numVars rcpspCpModel
                           andalso CpModel.numConstraints rcpspCpReload = CpModel.numConstraints rcpspCpModel,
                           "reloaded RCPSP CpModelProto dimension mismatch")

            (* CombOptProto JsspInputProblem + RcpspProblem round-trips *)
            val () = CombOptIo.writeJsspProto {compress = false} (pJsspProb, jsspProb)
            val jsspProbReload = CombOptIo.readJsspProto CombOptLimits.strict pJsspProb
            val () = need (Vector.length (#jobs jsspProbReload) = numJobs
                           andalso Vector.length (#machines jsspProbReload) = numMachines,
                           "reloaded JsspInputProblem dimension mismatch")

            val () = CombOptIo.writeRcpspProto {compress = false} (pRcpspProb, rcpspProb)
            val rcpspProbReload = CombOptIo.readRcpspProto CombOptLimits.strict pRcpspProb
            val () = need (Vector.length (#tasks rcpspProbReload) = Vector.length (#tasks rcpspProb)
                           andalso Vector.length (#resources rcpspProbReload) = 2,
                           "reloaded RcpspProblem dimension mismatch")

            val jsspTasksJson = Json.Array (List.map (fn tv =>
              Json.Object [
                ("job", Json.int (#job tv)),
                ("step", Json.int (#step tv)),
                ("machine", Json.int (#machine tv)),
                ("start", Json.intInf (Vector.sub (#solution jsspPort1, #startVar tv))),
                ("end", Json.intInf (Vector.sub (#solution jsspPort1, #endVar tv)))
              ]) taskVars)

            val rcpspTasksJson = Json.Array (List.tabulate (Vector.length (#tasks rcpspProb), fn t =>
              Json.Object [
                ("task", Json.int t),
                ("mode", Json.int (Vector.sub (#selectedRecipeOfTask rcpspSol, t) + 1)),
                ("startSchedule", Json.intInf (Vector.sub (#startOfTask rcpspSol, t))),
                ("startCpSat", Json.intInf (Vector.sub (#solution rcpspCpResp, Vector.sub (rcpspStartVars, t))))
              ]))

            val reportJson = Json.Object [
              ("example", Json.String "cpsat_jobshop_rcpsp"),
              ("jssp", Json.Object [
                ("numJobs", Json.int numJobs),
                ("numMachines", Json.int numMachines),
                ("cpSatStatus", Json.String (CpSolver.statusToString (#status jsspPort1))),
                ("scheduleStatus", Json.String (Schedule.statusToString (#status jsspSchedSol))),
                ("makespan", Json.intInf jsspCpMakespan),
                ("bestBound", jsonReal (#bestObjectiveBound jsspPort1)),
                ("autoConflicts", Json.intInf (#numConflicts (#stats jsspAuto))),
                ("portfolioConflicts", Json.intInf (#numConflicts (#stats jsspPort1))),
                ("portfolioDeterministic", Json.Bool true),
                ("tasks", jsspTasksJson)
              ]),
              ("rcpsp", Json.Object [
                ("numTasks", Json.int (Vector.length (#tasks rcpspProb))),
                ("numResources", Json.int (Vector.length (#resources rcpspProb))),
                ("scheduleStatus", Json.String (Schedule.statusToString (#status rcpspSol))),
                ("cpSatStatus", Json.String (CpSolver.statusToString (#status rcpspCpResp))),
                ("makespan", Json.intInf (#makespan rcpspSol)),
                ("cpSatCumulativeMakespan", Json.intInf rcpspCpMakespan),
                ("tasks", rcpspTasksJson)
              ])
            ]
            val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
            val _ = Json.decode jsonText

            val mdText = String.concat [
              "# CP-SAT Job-Shop & Multi-Mode RCPSP Scheduling Report\n\n",
              "## 1. Taillard-Style 4x4 Job-Shop (`NoOverlap` + `PortfolioSearch` + `Schedule.solveJobShop`)\n",
              "- Direct CP-SAT (`AutomaticSearch`): status=", CpSolver.statusToString (#status jsspAuto),
              ", makespan=", fmtIntInf (Vector.sub (#solution jsspAuto, mkVar)),
              ", conflicts=", fmtIntInf (#numConflicts (#stats jsspAuto)), "\n",
              "- Direct CP-SAT (`PortfolioSearch`, deterministic seed): status=",
              CpSolver.statusToString (#status jsspPort1),
              ", makespan=", fmtIntInf jsspCpMakespan,
              ", bound=", fmtReal 2 (#bestObjectiveBound jsspPort1),
              ", conflicts=", fmtIntInf (#numConflicts (#stats jsspPort1)), "\n",
              "- `Schedule.solveJobShop`: status=", Schedule.statusToString (#status jsspSchedSol),
              ", makespan=", fmtIntInf (#makespan jsspSchedSol),
              ", checkerFeasible=true\n\n",
              "```\n",
              CombOptPretty.jsspSolutionToString jsspSchedSol,
              "\n```\n\n",
              "## 2. PSPLIB Multi-Mode RCPSP (`Schedule.solveRcpsp` + Direct CP-SAT `Cumulative`)\n",
              "- Multi-mode RCPSP (1 renewable cap=5, 1 non-renewable cap=10): status=",
              Schedule.statusToString (#status rcpspSol),
              ", makespan=", fmtIntInf (#makespan rcpspSol),
              ", checkerFeasible=true\n",
              "- Direct CP-SAT `Cumulative` cross-check: status=",
              CpSolver.statusToString (#status rcpspCpResp),
              ", makespan=", fmtIntInf rcpspCpMakespan, "\n\n",
              "```\n",
              CombOptPretty.rcpspSolutionToString rcpspSol,
              "\n```\n"
            ]

            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)

            val s1 = Position.toInt (OS.FileSys.fileSize pJsspCp)
            val s2 = Position.toInt (OS.FileSys.fileSize pJsspResp)
            val s3 = Position.toInt (OS.FileSys.fileSize pRcpspCp)
            val s4 = Position.toInt (OS.FileSys.fileSize pJsspProb)
            val s5 = Position.toInt (OS.FileSys.fileSize pRcpspProb)
            val s6 = Position.toInt (OS.FileSys.fileSize pJson)
            val s7 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 > 0 andalso s2 > 0 andalso s3 > 0
                           andalso s4 > 0 andalso s5 > 0
                           andalso s6 = String.size jsonText
                           andalso s7 = String.size mdText,
                           "output artifact size check failed")
          in
            (s1, s2, s3, s4, s5, s6, s7)
          end)
    in
      print "=== CP-SAT Job-Shop (NoOverlap) & Multi-Mode RCPSP (Cumulative) ===\n";
      print ("  JSSP 4x4:      makespan=" ^ fmtIntInf jsspCpMakespan
             ^ " (CP-SAT Auto == Portfolio == Schedule.solveJobShop, verified)\n");
      print ("  RCPSP MM-6:    makespan=" ^ fmtIntInf (#makespan rcpspSol)
             ^ " (Schedule.solveRcpsp == CP-SAT Cumulative, verified)\n");
      print ("  Proto Export:  jssp_cpsat.pb=" ^ Int.toString pbJsspSz
             ^ "B jssp_response.pb=" ^ Int.toString pbRespSz
             ^ "B rcpsp_cpsat.pb=" ^ Int.toString pbRcpspSz
             ^ "B jssp_problem.pb=" ^ Int.toString pbSchedJsspSz
             ^ "B rcpsp_problem.pb=" ^ Int.toString pbSchedRcpspSz ^ "B\n");
      print ("  Reports:       results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  Saved:         " ^ dir
                 ^ " (jssp_cpsat.pb, jssp_response.pb, rcpsp_cpsat.pb, jssp_problem.pb, rcpsp_problem.pb, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help =>
        print (String.concat [
          "Usage: cpsat_jobshop_rcpsp [--out DIR] [--help]\n",
          "  Solves a 4x4 Taillard-style Job-Shop problem (NoOverlap + PortfolioSearch)\n",
          "  and a 6-task PSPLIB multi-mode RCPSP (Cumulative + renewable/non-renewable\n",
          "  resources), verifies all solutions with CpModelChecker & Schedule checkers,\n",
          "  and optionally exports .pb, results.json, and report.md into DIR.\n"
        ])
    | Run outOpt => runExample outOpt
end

val () = CpSatJobShopRcpspExample.main ()
