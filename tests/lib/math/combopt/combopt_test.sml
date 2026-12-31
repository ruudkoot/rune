(* libraries: test/unit collections random io math/combopt math/combopt/io *)
(* Comprehensive unit and integration tests for Pillar 6 (`lib/math/combopt`
   and `lib/math/combopt/io`): Knapsack (all 6 algorithms), SetCover (heuristics,
   CFT Lagrangian dual, capacitated, exact MILP/CP-SAT, submodel), BinPack
   (Brandao-Pedroso Arc-Flow VBP & 2D orthogonal packing), Schedule (JSSP,
   FJSSP, RCPSP, Course Scheduling), QAP (exact & Robust Tabu), pure codecs,
   Protobuf wire round-trips, Gzip file I/O, pretty-printing, and strict 16 MiB
   bomb bounds. *)
structure CombOptTest =
struct
  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun eqInf (lbl : string, exp : IntInf.int, act : IntInf.int) : unit =
    check (lbl ^ " (expected " ^ IntInf.toString exp ^ ", got " ^ IntInf.toString act ^ ")", exp = act)

  fun eqInt (lbl : string, exp : int, act : int) : unit =
    check (lbl ^ " (expected " ^ Int.toString exp ^ ", got " ^ Int.toString act ^ ")", exp = act)

  fun approxReal (lbl : string, exp : real, act : real, tol : real) : unit =
    check (lbl ^ " (expected " ^ Real.toString exp ^ ", got " ^ Real.toString act ^ ")",
           Real.abs (exp - act) <= tol)

  fun expectCombOptErr (lbl : string, wantCode : CombOptError.error_code, f : unit -> 'a) : unit =
    Expect.raises (lbl, fn CombOptError.Error {code, ...} => code = wantCode | _ => false, f)

  (* ---- 1. Knapsack: All 6 OR-Tools algorithms + Multi-D + Reduction + Bombs ---- *)

  fun testKnapsackAllSixAgree1D () : unit =
    let
      val prob : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [360, 83, 59, 130, 431, 67, 230, 52, 93, 125, 670, 892]),
        weights = Vector.fromList [Vector.fromList (List.map ii [7, 0, 30, 22, 80, 94, 11, 81, 70, 64, 59, 18])],
        capacities = Vector.fromList [ii 250]
      }
      val algs = [
        Knapsack.BruteForce,
        Knapsack.BranchAndBound64,
        Knapsack.DynamicProgramming,
        Knapsack.DivideAndConquer,
        Knapsack.MultiDimBranchAndBound,
        Knapsack.CpSat,
        Knapsack.Milp,
        Knapsack.Auto
      ]
      fun runAlg a =
        Knapsack.solve {
          algorithm = a,
          useReduction = true,
          maxNodes = 200000,
          limits = CombOptLimits.default
        } prob
      val baseSol = runAlg Knapsack.DynamicProgramming
      val baseRep = Knapsack.checkSolution (prob, #selected baseSol)
    in
      check ("DP feasible", #feasible baseRep);
      eqInf ("DP recomputed profit matches", #profit baseSol, #profit baseRep);
      List.app (fn a =>
        let
          val sol = runAlg a
          val rep = Knapsack.checkSolution (prob, #selected sol)
          val nm = Knapsack.algorithmToString a
        in
          check (nm ^ " optimal", #status sol = Knapsack.Optimal);
          check (nm ^ " feasible", #feasible rep);
          eqInf (nm ^ " matches DP exact profit", #profit baseSol, #profit sol);
          eqInf (nm ^ " checker profit matches", #profit sol, #profit rep)
        end) algs;
      check ("pretty knapsack non-empty", String.size (CombOptPretty.knapsackSolutionToString baseSol) > 10)
    end

  fun testKnapsackMultiDimAndReduction () : unit =
    let
      (* Canonical OR-Tools knapsack_solver.h 2D example: profits 1..9, weights [1..9] and [1..1], caps [34, 4] -> opt 30 *)
      val prob : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
        weights = Vector.fromList [
          Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
          Vector.fromList (List.map ii [1, 1, 1, 1, 1, 1, 1, 1, 1])
        ],
        capacities = Vector.fromList [ii 34, ii 4]
      }
      fun runAlg a = Knapsack.solve {algorithm = a, useReduction = true, maxNodes = 50000, limits = CombOptLimits.default} prob
      val sBB = runAlg Knapsack.MultiDimBranchAndBound
      val sCp = runAlg Knapsack.CpSat
      val sMip = runAlg Knapsack.Milp
      val sAuto = runAlg Knapsack.Auto
    in
      eqInf ("2D B&B exact optimum = 30", ii 30, #profit sBB);
      eqInf ("2D CpSat exact optimum = 30", ii 30, #profit sCp);
      eqInf ("2D Milp exact optimum = 30", ii 30, #profit sMip);
      eqInf ("2D Auto exact optimum = 30", ii 30, #profit sAuto);
      check ("2D B&B verified", #feasible (Knapsack.checkSolution (prob, #selected sBB)));
      expectCombOptErr ("1D DP rejects 2D problem", CombOptError.UnsupportedAlgo,
        fn () => Knapsack.solve {algorithm = Knapsack.DynamicProgramming, useReduction = false,
                                 maxNodes = 1000, limits = CombOptLimits.default} prob);
      (* Arbitrary-precision IntInf profits beyond 64-bit signed range *)
      let
        val big = IntInf.<< (ii 1, 0w70)
        val bigProb : Knapsack.problem = {
          profits = Vector.fromList [big, IntInf.+ (big, ii 5), IntInf.+ (big, ii 9)],
          weights = Vector.fromList [Vector.fromList [ii 4, ii 5, ii 6]],
          capacities = Vector.fromList [ii 10]
        }
        val sBig = Knapsack.solve Knapsack.defaultOptions bigProb
      in
        eqInf ("IntInf >64-bit exact profit", IntInf.+ (IntInf.* (ii 2, big), ii 9), #profit sBig)
      end
    end

  (* ---- 2. SetCover: Heuristics, CFT Lagrangian Dual, Capacitated, Exact, Codecs ---- *)

  fun testSetCoverSuiteAndCft () : unit =
    let
      (* 6 elements, 7 weighted subsets; exact optimum is {0 (3.0), 4 (2.0), 5 (3.0)} = 8.0 or better *)
      val m = SetCover.fromSubsets CombOptLimits.default {
        name = "weighted_sc",
        numElements = SOME 6,
        subsets = [
          (4.0, [0, 1, 2]),
          (5.0, [2, 3, 4]),
          (3.0, [0, 3]),
          (3.0, [1, 4]),
          (2.0, [2, 5]),
          (4.0, [3, 4, 5]),
          (6.0, [0, 1, 5])
        ],
        capacities = []
      }
      fun runKind k =
        SetCover.solve {
          solver = k,
          maxIterations = 250,
          glsLambda = 0.25,
          tabuTenure = 5,
          pruneAfter = true,
          cft = SetCover.defaultCftOptions,
          limits = CombOptLimits.default
        } m
      val sMilp = runKind SetCover.ExactMilp
      val sCp = runKind SetCover.ExactCpSat
      val sCft = runKind SetCover.Cft
      val optCost = #cost sMilp
      val heurs = [
        SetCover.Trivial,
        SetCover.Random,
        SetCover.Greedy,
        SetCover.LazyElementDegree,
        SetCover.ElementDegreeScaledGreedy,
        SetCover.SteepestSearch,
        SetCover.GuidedLocalSearch,
        SetCover.GuidedTabuSearch,
        SetCover.Cft
      ]
    in
      check ("ExactMilp optimal", #status sMilp = SetCover.Optimal);
      check ("ExactCpSat optimal", #status sCp = SetCover.Optimal);
      approxReal ("ExactMilp == ExactCpSat", optCost, #cost sCp, 1.0e~6);
      check ("CFT valid lower bound <= opt", #lowerBound sCft <= optCost + 1.0e~6);
      check ("CFT primal cost >= lowerBound", #cost sCft + 1.0e~6 >= #lowerBound sCft);
      check ("CFT positive proven lower bound", #lowerBound sCft > 1.0);
      List.app (fn k =>
        let
          val sol = runKind k
          val rep = SetCover.checkSolution (m, #selected sol)
          val nm = SetCover.solverToString k
        in
          check (nm ^ " feasible", #feasible rep);
          approxReal (nm ^ " checker cost matches", #cost sol, #cost rep, 1.0e~6);
          check (nm ^ " cost >= exact opt", #cost sol + 1.0e~6 >= optCost)
        end) heurs;

      (* Submodel solving keeping subset 0 fixed *)
      let
        val fixed = Vector.tabulate (7, fn s => s = 0)
        val (subSol, _) =
          SetCover.solveSubmodel {
            solver = SetCover.ExactCpSat, maxIterations = 1000, glsLambda = 0.25,
            tabuTenure = 5, pruneAfter = true, cft = SetCover.defaultCftOptions,
            limits = CombOptLimits.default
          } (Random.fromSeed 0w7) (m, Vector.fromList [1, 2, 3, 4, 5, 6], fixed)
        val subRep = SetCover.checkSolution (m, #selected subSol)
      in
        check ("submodel solution feasible", #feasible subRep);
        check ("submodel keeps fixed subset 0", Vector.sub (#selected subSol, 0))
      end;

      (* Beasley OR-Library and Rail codec round-trips *)
      let
        val orlibText = CombOptCodec.formatSetCoverOrlib m
        val mOrlib = CombOptCodec.parseSetCoverOrlib CombOptLimits.default orlibText
        val railText = CombOptCodec.formatSetCoverRail m
        val mRail = CombOptCodec.parseSetCoverRail CombOptLimits.default railText
      in
        eqInt ("OR-Library round-trip elements", SetCover.numElements m, SetCover.numElements mOrlib);
        eqInt ("OR-Library round-trip subsets", SetCover.numSubsets m, SetCover.numSubsets mOrlib);
        eqInt ("Rail round-trip elements", SetCover.numElements m, SetCover.numElements mRail);
        eqInt ("Rail round-trip subsets", SetCover.numSubsets m, SetCover.numSubsets mRail);
        check ("pretty setCover model non-empty", String.size (CombOptPretty.setCoverModelToString m) > 10);
        check ("pretty setCover solution non-empty", String.size (CombOptPretty.setCoverSolutionToString sCft) > 10)
      end
    end

  fun testSetCoverCapacitatedAndInfeasible () : unit =
    let
      (* Without capacity, subset 0 (cost 1.0, covers {0,1,2}) is optimal;
         with maxCapacity = 5 where subset 0 weighs 10, solver must pick {1, 2} (cost 4.0, weight 4 <= 5). *)
      val cap : SetCover.capacity_constraint = {
        terms = Vector.fromList [
          {subset = 0, element = 0, weight = ii 5},
          {subset = 0, element = 1, weight = ii 5},
          {subset = 1, element = 0, weight = ii 2},
          {subset = 2, element = 2, weight = ii 2}
        ],
        minCapacity = SOME (ii 1),
        maxCapacity = SOME (ii 5)
      }
      val m = SetCover.fromSubsets CombOptLimits.default {
        name = "cap_sc",
        numElements = SOME 3,
        subsets = [(1.0, [0, 1, 2]), (2.0, [0, 1]), (2.0, [1, 2])],
        capacities = [cap]
      }
      fun runK k =
        SetCover.solve {
          solver = k, maxIterations = 2000, glsLambda = 0.25, tabuTenure = 5,
          pruneAfter = true, cft = SetCover.defaultCftOptions, limits = CombOptLimits.default
        } m
      val sMip = runK SetCover.ExactMilp
      val sCp = runK SetCover.ExactCpSat
      val sGr = runK SetCover.Greedy
      val mInfeas = SetCover.fromSubsets CombOptLimits.default {
        name = "uncov",
        numElements = SOME 3,
        subsets = [(1.0, [0, 1])],
        capacities = []
      }
      val sInf = SetCover.solve SetCover.defaultOptions mInfeas
    in
      check ("capacitated MILP optimal", #status sMip = SetCover.Optimal);
      approxReal ("capacitated MILP cost = 4.0", 4.0, #cost sMip, 1.0e~6);
      check ("capacitated MILP verified", #feasible (SetCover.checkSolution (m, #selected sMip)));
      check ("capacitated CP-SAT optimal", #status sCp = SetCover.Optimal);
      approxReal ("capacitated CP-SAT cost = 4.0", 4.0, #cost sCp, 1.0e~6);
      check ("capacitated Greedy feasible", #feasible (SetCover.checkSolution (m, #selected sGr)));
      check ("uncoverable element returns Infeasible", #status sInf = SetCover.Infeasible)
    end

  (* ---- 3. BinPack: Brandao-Pedroso Arc-Flow VBP & 2D Orthogonal Packing ---- *)

  fun testBinPackArcFlowVbp () : unit =
    let
      (* 1D classic bin packing: cap = 10, items [6x2, 4x2, 5x2] -> exact optimum 3 bins *)
      val vbp1d : BinPack.vbp_problem = {
        name = "vbp1d",
        resourceCapacity = Vector.fromList [ii 10],
        resourceNames = Vector.fromList ["weight"],
        items = Vector.fromList [
          {name = "A", resourceUsage = Vector.fromList [ii 6], numCopies = 2, numOptionalCopies = 0,
           maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0},
          {name = "B", resourceUsage = Vector.fromList [ii 4], numCopies = 2, numOptionalCopies = 0,
           maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0},
          {name = "C", resourceUsage = Vector.fromList [ii 5], numCopies = 2, numOptionalCopies = 0,
           maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0}
        ],
        maxBins = 0,
        costPerBin = SOME 1.0
      }
      val solCp = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = CombOptLimits.default} vbp1d
      val solMip = BinPack.solveVbp {backend = BinPack.VbpMilp, limits = CombOptLimits.default} vbp1d
      val repCp = BinPack.checkVbpSolution (vbp1d, #bins solCp)
      val repMip = BinPack.checkVbpSolution (vbp1d, #bins solMip)

      (* 2D vector bin packing with maxCopiesPerBin and optional copies with missing penalty *)
      val vbp2d : BinPack.vbp_problem = {
        name = "vbp2d_opt",
        resourceCapacity = Vector.fromList [ii 10, ii 10],
        resourceNames = Vector.fromList ["cpu", "ram"],
        items = Vector.fromList [
          {name = "cpu_heavy", resourceUsage = Vector.fromList [ii 7, ii 2], numCopies = 2,
           numOptionalCopies = 0, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.0},
          {name = "ram_heavy", resourceUsage = Vector.fromList [ii 2, ii 7], numCopies = 2,
           numOptionalCopies = 1, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.5}
        ],
        maxBins = 0,
        costPerBin = SOME 1.0
      }
      (* Packing 2 cpu_heavy + 2 ram_heavy takes 2 bins (cost 2.0);
         skipping the 1 optional ram_heavy costs 0.5 < 1.0 (a 3rd bin), so opt = 2.5! *)
      val sol2d = BinPack.solveVbp BinPack.defaultVbpOptions vbp2d
      val rep2d = BinPack.checkVbpSolution (vbp2d, #bins sol2d)

      (* VBP text codec round-trip *)
      val txt = CombOptCodec.formatVbp vbp1d
      val parsed = CombOptCodec.parseVbp CombOptLimits.default txt
    in
      check ("1D ArcFlow CpSat optimal", #status solCp = BinPack.Optimal);
      eqInt ("1D ArcFlow CpSat bins = 3", 3, #numBinsUsed solCp);
      check ("1D ArcFlow CpSat verified", #feasible repCp);
      check ("1D ArcFlow Milp optimal", #status solMip = BinPack.Optimal);
      eqInt ("1D ArcFlow Milp bins = 3", 3, #numBinsUsed solMip);
      check ("1D ArcFlow Milp verified", #feasible repMip);
      check ("2D VBP optional optimal", #status sol2d = BinPack.Optimal);
      eqInt ("2D VBP uses 2 bins", 2, #numBinsUsed sol2d);
      approxReal ("2D VBP objective = 2.5", 2.5, #objectiveValue sol2d, 1.0e~6);
      check ("2D VBP verified", #feasible rep2d);
      eqInt ("VBP codec round-trip items", 3, Vector.length (#items parsed));
      check ("pretty VBP non-empty", String.size (CombOptPretty.vbpSolutionToString sol2d) > 10)
    end

  fun testBinPack2dOrthogonal () : unit =
    let
      (* Bin 6x6; items: 4x4 (demand 1), 2x6 (rotatable 6x2, demand 1), 4x2 (demand 1) -> exact 1 bin!
         (4x4 at (0,0), 4x2 at (0,4), 2x6 at (4,0) tiles 6x6 completely!) *)
      val p2d : BinPack.pack2d_problem = {
        name = "tile6x6",
        binWidth = ii 6,
        binHeight = ii 6,
        items = Vector.fromList [
          {shapes = Vector.fromList [{width = ii 4, height = ii 4}], value = ii 1, demand = 1},
          {shapes = Vector.fromList [{width = ii 6, height = ii 2}, {width = ii 2, height = ii 6}], value = ii 1, demand = 1},
          {shapes = Vector.fromList [{width = ii 4, height = ii 2}], value = ii 1, demand = 1}
        ],
        maxBins = SOME 2
      }
      val sol = BinPack.solve2d BinPack.defaultPack2dOptions p2d
      val rep = BinPack.check2dSolution (p2d, #placements sol)
      val txt = CombOptCodec.formatPack2d p2d
      val parsed = CombOptCodec.parsePack2d CombOptLimits.default 1 txt
    in
      check ("2D packing optimal", #status sol = BinPack.Optimal);
      eqInt ("2D packing fits into 1 bin via rotation", 1, #numBinsUsed sol);
      check ("2D packing verified", #feasible rep);
      eqInf ("2D codec round-trip binWidth", ii 6, #binWidth parsed);
      eqInt ("2D codec round-trip items", 3, Vector.length (#items parsed))
    end

  (* ---- 4. Scheduling: JSSP, FJSSP, RCPSP (PSPLIB/Patterson/ProGenMax), Course ---- *)

  fun testScheduleJsspAndFjssp () : unit =
    let
      (* Classic 3x3 JSSP from OR-Tools CP-SAT docs: optimal makespan = 11 *)
      val jsspTxt =
        "instance mini3x3\n"
        ^ "3 3\n"
        ^ "0 3 1 2 2 2\n"
        ^ "0 2 2 1 1 4\n"
        ^ "1 4 2 3 0 0\n"
      val prob = CombOptCodec.parseJssp CombOptLimits.default jsspTxt
      val sol = Schedule.solveJobShop Schedule.defaultOptions prob
      val rep = Schedule.checkJobShopSolution (prob, sol)

      (* Brandimarte FJSSP format (1-based machine ids): flexibility reduces makespan *)
      val fjsspTxt =
        "2 2\n"
        ^ "2 2 1 3 2 2 1 2 3\n"
        ^ "2 1 1 2 2 1 2 2 4\n"
      val fProb = CombOptCodec.parseFjssp CombOptLimits.default fjsspTxt
      val fSol = Schedule.solveJobShop Schedule.defaultOptions fProb
      val fRep = Schedule.checkJobShopSolution (fProb, fSol)

      (* JSSP with setup/transition time matrix and tardiness penalty *)
      val transProb : Schedule.jssp_problem = {
        name = "sdst_tardy",
        jobs = Vector.fromList [
          {name = "J0", tasks = Vector.fromList [{alternatives = Vector.fromList [{machine = 0, duration = ii 3, cost = z0}]}],
           earliestStart = NONE, latestEnd = NONE, earlyDueDate = z0, lateDueDate = ii 3,
           earlinessCostPerUnit = z0, latenessCostPerUnit = ii 2},
          {name = "J1", tasks = Vector.fromList [{alternatives = Vector.fromList [{machine = 0, duration = ii 2, cost = z0}]}],
           earliestStart = NONE, latestEnd = NONE, earlyDueDate = z0, lateDueDate = ii 6,
           earlinessCostPerUnit = z0, latenessCostPerUnit = ii 1}
        ],
        machines = Vector.fromList [{name = "M0", transitionTimes = SOME (Vector.fromList [z0, ii 2, ii 5, z0])}],
        precedences = Vector.fromList [],
        makespanCostPerUnit = ii 1,
        scalingFactor = NONE,
        seed = 0
      }
      val tSol = Schedule.solveJobShop Schedule.defaultOptions transProb
      val tRep = Schedule.checkJobShopSolution (transProb, tSol)
    in
      check ("JSSP 3x3 optimal", #status sol = Schedule.Optimal);
      eqInf ("JSSP 3x3 exact makespan = 11", ii 11, #makespan sol);
      check ("JSSP 3x3 verified", #feasible rep);
      eqInf ("JSSP 3x3 checker objective = 11", ii 11, #objective rep);
      check ("FJSSP optimal", #status fSol = Schedule.Optimal);
      check ("FJSSP verified", #feasible fRep);
      check ("FJSSP makespan <= 5", IntInf.<= (#makespan fSol, ii 5));
      (* J0 [0..3], delay 2, J1 [5..7]: makespan 7, J0 late 0, J1 late 1 -> totalCost = 8 *)
      check ("SDST+tardiness optimal", #status tSol = Schedule.Optimal);
      eqInf ("SDST+tardiness makespan = 7", ii 7, #makespan tSol);
      eqInf ("SDST+tardiness totalCost = 8", ii 8, #totalCost tSol);
      check ("SDST+tardiness verified", #feasible tRep);
      check ("pretty JSSP non-empty", String.size (CombOptPretty.jsspSolutionToString sol) > 10)
    end

  fun testScheduleRcpspAndCyclic () : unit =
    let
      (* Multi-mode PSPLIB (.mm) with 1 renewable (cap 4) and 1 non-renewable (cap 5) resource *)
      val psplibTxt =
        "************************************************************************\n"
        ^ "jobs (incl. supersource/sink ): 4\n"
        ^ "horizon                       : 20\n"
        ^ "RESOURCES\n"
        ^ "  - renewable                 : 1 R\n"
        ^ "  - nonrenewable              : 1 N\n"
        ^ "  - doubly constrained        : 0 D\n"
        ^ "************************************************************************\n"
        ^ "PRECEDENCE RELATIONS:\n"
        ^ "jobnr. #modes #successors successors\n"
        ^ "  1      1          2        2 3\n"
        ^ "  2      2          1        4\n"
        ^ "  3      2          1        4\n"
        ^ "  4      1          0\n"
        ^ "************************************************************************\n"
        ^ "REQUESTS/DURATIONS:\n"
        ^ "jobnr. mode duration R 1 N 1\n"
        ^ "  1      1     0      0   0\n"
        ^ "  2      1     2      3   4\n"
        ^ "         2     4      2   1\n"
        ^ "  3      1     2      3   4\n"
        ^ "         2     4      2   1\n"
        ^ "  4      1     0      0   0\n"
        ^ "************************************************************************\n"
        ^ "RESOURCEAVAILABILITIES:\n"
        ^ "R 1 N 1\n"
        ^ "4 5\n"
      (* Modes: (2+2 with R=3+3>4 & N=4+4>5 infeasible concurrently; fast+slow has R=3+2=5>4 so sequential 2+4=6,
         whereas slow+slow has R=2+2<=4 and N=1+1<=5 concurrently -> makespan = 4!) *)
      val probMm = CombOptCodec.parseRcpspPsplib CombOptLimits.default psplibTxt
      val solMm = Schedule.solveRcpsp Schedule.defaultOptions probMm
      val repMm = Schedule.checkRcpspSolution (probMm, solMm)

      (* Patterson format single-mode RCPSP *)
      val patTxt =
        "4 1\n"
        ^ "4\n"
        ^ "0 0 2 2 3\n"
        ^ "3 3 1 4\n"
        ^ "2 2 1 4\n"
        ^ "0 0 0\n"
      val probPat = CombOptCodec.parseRcpspPatterson CombOptLimits.default patTxt
      val solPat = Schedule.solveRcpsp Schedule.defaultOptions probPat
      val repPat = Schedule.checkRcpspSolution (probPat, solPat)

      (* ProGen/max format with start-to-start lag *)
      val progenTxt =
        "2 1 0 0\n"
        ^ "0 1 1 1 [0]\n"
        ^ "1 1 2 2 3 [2] [3]\n"
        ^ "2 1 1 3 [4]\n"
        ^ "3 1 0\n"
        ^ "0 1 0 0\n"
        ^ "1 1 3 2\n"
        ^ "2 1 4 2\n"
        ^ "3 1 0 0\n"
        ^ "4\n"
      val probMax = CombOptCodec.parseRcpspProgenMax CombOptLimits.default progenTxt
      val solMax = Schedule.solveRcpsp Schedule.defaultOptions probMax
      val repMax = Schedule.checkRcpspSolution (probMax, solMax)

      (* Cyclic RCPSP precedence graph must raise CyclicGraph immediately *)
      val cyclicProb : Schedule.rcpsp_problem = {
        name = "cyclic_rcpsp",
        resources = Vector.fromList [{maxCapacity = 4, minCapacity = 0, renewable = true, unitCost = 0}],
        tasks = Vector.fromList [
          {successors = Vector.fromList [1], recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}], successorDelays = Vector.fromList []},
          {successors = Vector.fromList [2], recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}], successorDelays = Vector.fromList []},
          {successors = Vector.fromList [0], recipes = Vector.fromList [{duration = 1, demands = Vector.fromList [], resources = Vector.fromList []}], successorDelays = Vector.fromList []}
        ],
        isConsumerProducer = false, isResourceInvestment = false, isRcpspMax = false,
        deadline = ~1, horizon = ~1, releaseDate = 0, dueDate = 0, tardinessCost = 0,
        mpmTime = 0, seed = z0, basedata = ""
      }
    in
      check ("multi-mode PSPLIB optimal", #status solMm = Schedule.Optimal);
      eqInf ("multi-mode PSPLIB optimal makespan = 4", ii 4, #makespan solMm);
      check ("multi-mode PSPLIB verified", #feasible repMm);
      check ("Patterson RCPSP optimal", #status solPat = Schedule.Optimal);
      eqInf ("Patterson RCPSP makespan = 5", ii 5, #makespan solPat);
      check ("Patterson RCPSP verified", #feasible repPat);
      check ("ProGenMax RCPSP optimal", #status solMax = Schedule.Optimal);
      (* T1 starts at 0 (dur 3), T2 can start at 2 (lag 2, dur 4, R=2+2<=4) -> finishes at 6! *)
      eqInf ("ProGenMax RCPSP makespan = 6", ii 6, #makespan solMax);
      check ("ProGenMax RCPSP verified", #feasible repMax);
      expectCombOptErr ("cyclic RCPSP rejected with CyclicGraph", CombOptError.CyclicGraph,
        fn () => Schedule.solveRcpsp Schedule.defaultOptions cyclicProb);
      check ("pretty RCPSP non-empty", String.size (CombOptPretty.rcpspSolutionToString solMm) > 10)
    end

  fun testScheduleCourse () : unit =
    let
      fun mkProb days = {
        displayName = "mini_school",
        daysCount = days,
        dailyTimeSlotCount = 2,
        courses = Vector.fromList [
          {displayName = "Math", meetingsCount = 2, maxCapacity = 2, minCapacity = 1,
           consecutiveSlotsCount = 1, teacherIndices = Vector.fromList [0],
           teacherSectionCounts = Vector.fromList [1], roomIndices = Vector.fromList [0, 1]},
          {displayName = "Physics", meetingsCount = 1, maxCapacity = 2, minCapacity = 1,
           consecutiveSlotsCount = 2, teacherIndices = Vector.fromList [1],
           teacherSectionCounts = Vector.fromList [1], roomIndices = Vector.fromList [0]}
        ],
        teachers = Vector.fromList [
          {displayName = "T_Math", restrictedTimeSlots = Vector.fromList [1]},
          {displayName = "T_Phys", restrictedTimeSlots = Vector.fromList [0]}
        ],
        students = Vector.fromList [
          {displayName = "Alice", courseIndices = Vector.fromList [0, 1]},
          {displayName = "Bob", courseIndices = Vector.fromList [0]}
        ],
        rooms = Vector.fromList [
          {displayName = "Lab", capacity = 2},
          {displayName = "Small", capacity = 1}
        ]
      }
      val probFeas = mkProb 3
      val solFeas = Schedule.solveCourse Schedule.defaultOptions probFeas
      val repFeas = Schedule.checkCourseSolution (probFeas, solFeas)
      (* With only 2 days of 2 slots and T_Phys restricted at slot 0, Physics fills all of day 1
         while Math needs 2 separate days -> unavoidable conflict for Alice. *)
      val solInfeas = Schedule.solveCourse Schedule.defaultOptions (mkProb 2)
    in
      check ("Course scheduling (3-day) feasible/optimal",
             #status solFeas = Schedule.Optimal orelse #status solFeas = Schedule.Feasible);
      check ("Course scheduling (3-day) verified", #feasible repFeas);
      check ("Course scheduling (2-day pigeonhole) proven Infeasible",
             #status solInfeas = Schedule.Infeasible)
    end

  (* ---- 5. QAP: Exact CP-SAT / MILP vs Robust Tabu + QAPLIB Codec ---- *)

  fun testQapExactTabuAndCodec () : unit =
    let
      val qapTxt =
        "4 24\n\n"
        ^ "0 5 2 0\n"
        ^ "5 0 3 1\n"
        ^ "2 3 0 4\n"
        ^ "0 1 4 0\n\n"
        ^ "0 1 2 3\n"
        ^ "1 0 1 2\n"
        ^ "2 1 0 1\n"
        ^ "3 2 1 0\n"
      val prob = CombOptCodec.parseQap CombOptLimits.default qapTxt
      val sCp = Qap.solve {
        algorithm = Qap.ExactCpSat, maxIterations = 20000, tabuMinTenure = 0,
        tabuMaxTenure = 0, numRestarts = 1, limits = CombOptLimits.default
      } prob
      val sMip = Qap.solve {
        algorithm = Qap.ExactMilp, maxIterations = 20000, tabuMinTenure = 0,
        tabuMaxTenure = 0, numRestarts = 1, limits = CombOptLimits.default
      } prob
      val (sTabu1, _) = Qap.solveWithRng {
        algorithm = Qap.RobustTabu, maxIterations = 300, tabuMinTenure = 0,
        tabuMaxTenure = 0, numRestarts = 3, limits = CombOptLimits.default
      } (Random.fromSeed 0w42) prob
      val (sTabu2, _) = Qap.solveWithRng {
        algorithm = Qap.RobustTabu, maxIterations = 300, tabuMinTenure = 0,
        tabuMaxTenure = 0, numRestarts = 3, limits = CombOptLimits.default
      } (Random.fromSeed 0w42) prob
      val sTwo = Qap.solve {
        algorithm = Qap.TwoOpt, maxIterations = 100, tabuMinTenure = 0,
        tabuMaxTenure = 0, numRestarts = 3, limits = CombOptLimits.default
      } prob
      val formatted = CombOptCodec.formatQap prob
      val reparsed = CombOptCodec.parseQap CombOptLimits.default formatted
    in
      check ("QAP ExactCpSat optimal", #status sCp = Qap.Optimal);
      check ("QAP ExactMilp optimal", #status sMip = Qap.Optimal);
      eqInf ("QAP ExactCpSat == ExactMilp", #cost sCp, #cost sMip);
      check ("QAP ExactCpSat verified", #feasible (Qap.checkSolution (prob, #permutation sCp)));
      eqInf ("QAP RobustTabu matches exact optimum on n=4", #cost sCp, #cost sTabu1);
      check ("QAP RobustTabu deterministic", #permutation sTabu1 = #permutation sTabu2 andalso #cost sTabu1 = #cost sTabu2);
      check ("QAP TwoOpt verified", #feasible (Qap.checkSolution (prob, #permutation sTwo)));
      eqInt ("QAPLIB round-trip n", 4, #n reparsed);
      check ("pretty QAP non-empty", String.size (CombOptPretty.qapSolutionToString sCp) > 10)
    end

  (* ---- 6. CombOptProto & CombOptIo (Plain & .gz Round-Trips) ---- *)

  fun testProtoAndIoRoundTrips () : unit =
    let
      val lim = CombOptLimits.default
      val sc = SetCover.fromSubsets lim {
        name = "proto_sc", numElements = SOME 3,
        subsets = [(2.5, [0, 1]), (3.0, [1, 2])], capacities = []
      }
      val scDec = CombOptProto.decodeSetCoverProto lim (CombOptProto.encodeSetCoverProto sc)
      val scSol = SetCover.solve SetCover.defaultOptions sc
      val scSolDec = CombOptProto.decodeSetCoverSolution lim (CombOptProto.encodeSetCoverSolution ("proto_sc", scSol))

      val cap : SetCover.capacity_constraint = {
        terms = Vector.fromList [{subset = 0, element = 1, weight = ii 7}],
        minCapacity = SOME (ii ~2), maxCapacity = SOME (ii 10)
      }
      val capDec = CombOptProto.decodeCapacityConstraint lim (CombOptProto.encodeCapacityConstraint cap)

      val vbp : BinPack.vbp_problem = {
        name = "proto_vbp",
        resourceCapacity = Vector.fromList [ii 10, ii 20],
        resourceNames = Vector.fromList ["r0", "r1"],
        items = Vector.fromList [
          {name = "it0", resourceUsage = Vector.fromList [ii 4, ii 5], numCopies = 2,
           numOptionalCopies = 1, maxCopiesPerBin = 2, penaltyPerMissingCopy = 0.75}
        ],
        maxBins = 5, costPerBin = SOME 1.25
      }
      val vbpDec = CombOptProto.decodeVbpProblem lim (CombOptProto.encodeVbpProblem vbp)
      val vbpSol = BinPack.solveVbp BinPack.defaultVbpOptions vbp
      val vbpSolDec = CombOptProto.decodeVbpSolution lim (CombOptProto.encodeVbpSolution vbpSol)

      val p2d : BinPack.pack2d_problem = {
        name = "proto_2d", binWidth = ii 10, binHeight = ii 8,
        items = Vector.fromList [{shapes = Vector.fromList [{width = ii 3, height = ii 4}, {width = ii 4, height = ii 3}], value = ii 5, demand = 1}],
        maxBins = NONE
      }
      val p2dDec = CombOptProto.decodePack2dProblem lim (CombOptProto.encodePack2dProblem p2d)

      val jssp : Schedule.jssp_problem = {
        name = "proto_jssp",
        jobs = Vector.fromList [{
          name = "J0", tasks = Vector.fromList [{alternatives = Vector.fromList [{machine = 0, duration = ii 4, cost = ii 2}]}],
          earliestStart = SOME (ii 1), latestEnd = SOME (ii 10), earlyDueDate = ii 3, lateDueDate = ii 6,
          earlinessCostPerUnit = ii 1, latenessCostPerUnit = ii 2
        }],
        machines = Vector.fromList [{name = "M0", transitionTimes = SOME (Vector.fromList [ii 0])}],
        precedences = Vector.fromList [],
        makespanCostPerUnit = ii 1, scalingFactor = SOME 0.5, seed = 99
      }
      val jsspDec = CombOptProto.decodeJsspProblem lim (CombOptProto.encodeJsspProblem jssp)

      val rcpsp = CombOptCodec.parseRcpspPatterson lim "3 1\n5\n0 0 1 2\n3 2 1 3\n0 0 0\n"
      val rcpspDec = CombOptProto.decodeRcpspProblem lim (CombOptProto.encodeRcpspProblem rcpsp)

      val course : Schedule.course_problem = {
        displayName = "proto_course", daysCount = 2, dailyTimeSlotCount = 3,
        courses = Vector.fromList [{
          displayName = "CS101", meetingsCount = 1, maxCapacity = 20, minCapacity = 1,
          consecutiveSlotsCount = 1, teacherIndices = Vector.fromList [0],
          teacherSectionCounts = Vector.fromList [1], roomIndices = Vector.fromList [0]
        }],
        teachers = Vector.fromList [{displayName = "Prof", restrictedTimeSlots = Vector.fromList [0, 5]}],
        students = Vector.fromList [{displayName = "Stu", courseIndices = Vector.fromList [0]}],
        rooms = Vector.fromList [{displayName = "R1", capacity = 25}]
      }
      val courseDec = CombOptProto.decodeCourseModel lim (CombOptProto.encodeCourseModel course)

      (* CombOptIo plain & .gz round-trip in /tmp *)
      val tmpDir = "/tmp/rune_combopt_io_test_p6"
      val () = FileIo.mkdirs tmpDir
      val scPath = tmpDir ^ "/model.scp.gz"
      val pbPath = tmpDir ^ "/vbp.pb.gz"
      val () = CombOptIo.writeSetCoverOrlib {compress = true} (scPath, sc)
      val scFile = CombOptIo.readSetCoverOrlib lim scPath
      val () = CombOptIo.writeVbpProto {compress = true} (pbPath, vbp)
      val vbpFile = CombOptIo.readVbpProto lim pbPath
      val () = FileIo.removeTree tmpDir
    in
      eqInt ("SetCoverProto subsets", SetCover.numSubsets sc, SetCover.numSubsets scDec);
      eqInt ("SetCoverSolution cardinality", #cardinality scSol, #cardinality scSolDec);
      check ("CapacityProto minCapacity = -2", #minCapacity capDec = SOME (ii ~2));
      eqInt ("VbpProto maxBins", 5, #maxBins vbpDec);
      approxReal ("VbpProto costPerBin", 1.25, valOf (#costPerBin vbpDec), 1.0e~9);
      eqInt ("VbpSolution bins", #numBinsUsed vbpSol, #numBinsUsed vbpSolDec);
      eqInf ("Pack2dProto binWidth", ii 10, #binWidth p2dDec);
      eqInt ("JsspProto seed", 99, #seed jsspDec);
      check ("JsspProto earliestStart", #earliestStart (Vector.sub (#jobs jsspDec, 0)) = SOME (ii 1));
      eqInt ("RcpspProto tasks", 3, Vector.length (#tasks rcpspDec));
      eqInt ("RcpspProto deadline = -1", ~1, #deadline rcpspDec);
      eqInt ("CourseProto daysCount", 2, #daysCount courseDec);
      eqInt ("CombOptIo .gz SCP round-trip", SetCover.numSubsets sc, SetCover.numSubsets scFile);
      eqInt ("CombOptIo .gz VBP proto round-trip", 5, #maxBins vbpFile)
    end

  (* ---- 7. 16 MiB Fixed-Heap Bomb Guards (`CombOptLimits.strict`) ---- *)

  fun testStrictLimitsBombs () : unit =
    let
      val strict = CombOptLimits.strict
      (* Huge-capacity 1D knapsack DP must be rejected pre-allocation *)
      val hugeCapProb : Knapsack.problem = {
        profits = Vector.fromList [ii 10, ii 20, ii 30],
        weights = Vector.fromList [Vector.fromList [ii 100000, ii 200000, ii 300000]],
        capacities = Vector.fromList [ii 500000]
      }
      (* Auto routes huge-capacity 1D problem safely to B&B without OOM! *)
      val autoSol = Knapsack.solve {algorithm = Knapsack.Auto, useReduction = true, maxNodes = 10000, limits = strict} hugeCapProb

      (* Explosive Arc-Flow state space guarded by tight maxArcFlowStates *)
      val tinyAfLim : CombOptLimits.t = {
        maxItems = #maxItems strict, maxCapacityDp = #maxCapacityDp strict,
        maxArcFlowStates = 12,
        maxSubsets = #maxSubsets strict, maxElements = #maxElements strict,
        maxJobs = #maxJobs strict, maxTasks = #maxTasks strict,
        maxHorizon = #maxHorizon strict, maxQapN = #maxQapN strict,
        maxIterations = #maxIterations strict, maxBytes = #maxBytes strict
      }
      val afBomb : BinPack.vbp_problem = {
        name = "af_bomb",
        resourceCapacity = Vector.fromList [ii 50, ii 50],
        resourceNames = Vector.fromList [],
        items = Vector.tabulate (10, fn i => {
          name = "", resourceUsage = Vector.fromList [ii (i + 3), ii (13 - i)],
          numCopies = 3, numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
        }),
        maxBins = 0, costPerBin = NONE
      }

      val tinyByteLim : CombOptLimits.t = {
        maxItems = 10, maxCapacityDp = 10, maxArcFlowStates = 10,
        maxSubsets = 10, maxElements = 10, maxJobs = 10, maxTasks = 10,
        maxHorizon = 10, maxQapN = 10, maxIterations = 10, maxBytes = ii 8
      }
    in
      expectCombOptErr ("huge-cap DP rejected by strict limits", CombOptError.LimitExceeded,
        fn () => Knapsack.solve {algorithm = Knapsack.DynamicProgramming, useReduction = true, maxNodes = 1000, limits = strict} hugeCapProb);
      eqInf ("huge-cap Auto solves safely via B&B", ii 50, #profit autoSol);
      expectCombOptErr ("Arc-Flow state explosion capped by maxArcFlowStates", CombOptError.LimitExceeded,
        fn () => BinPack.buildArcFlowGraph tinyAfLim afBomb);
      expectCombOptErr ("oversized codec text rejected by maxBytes", CombOptError.LimitExceeded,
        fn () => CombOptCodec.parseQap tinyByteLim "4\n0 1 2 3\n1 0 1 2\n")
    end

  val tests =
    Test.describe "math/combopt"
      [Test.it "knapsack-all-six-agree-1d" testKnapsackAllSixAgree1D,
       Test.it "knapsack-multidim-and-reduction" testKnapsackMultiDimAndReduction,
       Test.it "set-cover-suite-and-cft" testSetCoverSuiteAndCft,
       Test.it "set-cover-capacitated-and-infeasible" testSetCoverCapacitatedAndInfeasible,
       Test.it "bin-pack-arc-flow-vbp" testBinPackArcFlowVbp,
       Test.it "bin-pack-2d-orthogonal" testBinPack2dOrthogonal,
       Test.it "schedule-jssp-and-fjssp" testScheduleJsspAndFjssp,
       Test.it "schedule-rcpsp-and-cyclic" testScheduleRcpspAndCyclic,
       Test.it "schedule-course" testScheduleCourse,
       Test.it "qap-exact-tabu-and-codec" testQapExactTabuAndCodec,
       Test.it "proto-and-io-round-trips" testProtoAndIoRoundTrips,
       Test.it "strict-limits-bombs" testStrictLimitsBombs]
end

structure CombOptTestMain =
  Main (struct val name = "math/combopt" val tests = CombOptTest.tests end)
val () = CombOptTestMain.main ()
