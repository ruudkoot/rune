(* libraries: test/unit collections random tensor sparse fd math/opt math/opt/io math/cpsat math/cpsat/io math/routing math/routing/io math/combopt math/combopt/io compat/ortools *)
(* End-to-end unified acceptance suite for `lib/compat/ortools` (`OrTools` : `ORTOOLS`)
   verifying:
   1. The mechanical 31-directory Google OR-Tools v10.0 completeness ledger
      (`16 InScopeMath`, `1 MappedExisting`, `14 ExcludedPlatform`, exact
      alphabetical ordering, zero duplicates, metadata invariants, and
      case-insensitive `directoryInfo` lookups); and
   2. Live mathematical execution across all seven domain-scoped slices and all
      18 unified sub-structures under `OrTools.*` (including cross-module type
      sharing between `OrTools.CpModel`, `OrTools.CpSolver`, and
      `OrTools.CpProto`).

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure OrToolsCompatTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0
  val z1 = ii 1
  val inf = Real.posInf
  val ninf = Real.negInf

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxOpt (tol : real, opt : real option, want : real) : bool =
    case opt of
      SOME a => approx (tol, a, want)
    | NONE => false

  fun allDistinct (xs : string list) : bool =
    case xs of
      [] => true
    | x :: rest => (not (List.exists (fn y => y = x) rest)) andalso allDistinct rest

  fun strictlySorted (xs : string list) : bool =
    case xs of
      [] => true
    | [_] => true
    | a :: (rest as b :: _) => String.< (a, b) andalso strictlySorted rest

  (* ---- 1. Mechanical 31-directory OR-Tools v10.0 completeness ledger ---- *)

  fun testDirectoryLedger () : unit =
    let
      val all = OrTools.directories
      val inScope = OrTools.inScopeDirectories
      val mapped = OrTools.mappedExistingDirectories
      val excluded = OrTools.excludedPlatformDirectories
      val names = List.map #dir all

      val expectedInScope = [
        "algorithms", "bop", "flatzinc", "glop", "graph", "linear_solver",
        "lp_data", "math_opt", "model_builder", "packing", "pdlp", "routing",
        "sat", "scheduling", "set_cover", "util"
      ]
      val expectedMapped = ["constraint_solver"]
      val expectedExcluded = [
        "base", "copts", "cpp", "dotnet", "doxygen", "gurobi", "init",
        "java", "javatests", "julia", "port", "python", "service",
        "third_party_solvers"
      ]

      val () = check ("version is v10.0", OrTools.version = "v10.0")
      val () = check ("exact 31 directories in ledger", List.length all = 31)
      val () = check ("exact 16 InScopeMath directories", List.length inScope = 16)
      val () = check ("exact 1 MappedExisting directory", List.length mapped = 1)
      val () = check ("exact 14 ExcludedPlatform directories", List.length excluded = 14)
      val () = check ("partition sums to 31",
        List.length inScope + List.length mapped + List.length excluded = 31)
      val () = check ("zero duplicate directory names", allDistinct names)
      val () = check ("directories are in strict alphabetical order", strictlySorted names)
      val () = check ("inScope directory list matches OR-Tools v10.0 ledger",
        List.map #dir inScope = expectedInScope)
      val () = check ("mapped directory is constraint_solver",
        List.map #dir mapped = expectedMapped)
      val () = check ("excluded directory list matches OR-Tools v10.0 ledger",
        List.map #dir excluded = expectedExcluded)

      val () = check ("every InScopeMath and MappedExisting entry has non-empty metadata",
        List.all (fn d =>
          #dir d <> "" andalso #title d <> "" andalso #pillar d <> ""
          andalso #slice d <> "" andalso #moduleName d <> ""
          andalso not (List.null (#nativeLibs d)) andalso #note d <> "")
          (inScope @ mapped))

      val () = check ("every ExcludedPlatform entry has empty slice/pillar/module/nativeLibs and rationale",
        List.all (fn d =>
          #dir d <> "" andalso #title d <> "" andalso #pillar d = ""
          andalso #slice d = "" andalso #moduleName d = ""
          andalso List.null (#nativeLibs d) andalso #note d <> "")
          excluded)

      val () = check ("directoryInfo exact, case-insensitive, and NONE lookups",
        (case OrTools.directoryInfo "sat" of
           SOME d => #dir d = "sat" andalso #status d = OrTools.InScopeMath
                     andalso #slice d = "compat/ortools/sat"
         | NONE => false)
        andalso
        (case OrTools.directoryInfo "MATH_OPT" of
           SOME d => #dir d = "math_opt" andalso #status d = OrTools.InScopeMath
                     andalso #moduleName d = "OrToolsMathOpt"
         | NONE => false)
        andalso
        (case OrTools.directoryInfo "Constraint_Solver" of
           SOME d => #dir d = "constraint_solver" andalso #status d = OrTools.MappedExisting
         | NONE => false)
        andalso
        (case OrTools.directoryInfo "GUROBI" of
           SOME d => #dir d = "gurobi" andalso #status d = OrTools.ExcludedPlatform
         | NONE => false)
        andalso not (Option.isSome (OrTools.directoryInfo ""))
        andalso not (Option.isSome (OrTools.directoryInfo "nonexistent_dir")))
    in
      ()
    end

  (* ---- 2. Slice 1: base (Graph, Util, Cp) ---- *)

  fun testBaseSlice () : unit =
    let
      (* OrTools.Graph: MaxFlow, MinCostFlow, LinearSumAssignment *)
      val (_, mf1) = OrTools.Graph.addArcWithCapacity (0, 1, ii 10) (OrTools.Graph.emptyMaxFlow ())
      val (_, mf2) = OrTools.Graph.addArcWithCapacity (0, 2, ii 10) mf1
      val (_, mf3) = OrTools.Graph.addArcWithCapacity (1, 3, ii 6) mf2
      val (_, mf4) = OrTools.Graph.addArcWithCapacity (2, 3, ii 9) mf3
      val mfRes = OrTools.Graph.solveMaxFlow (0, 3) mf4
      val () = check ("OrTools.Graph MaxFlow optimal = 15",
        #status mfRes = OrTools.Graph.MaxFlowOptimal andalso #optimalFlow mfRes = ii 15)

      val (_, mc1) = OrTools.Graph.addArcWithCapacityAndUnitCost (0, 1, ii 10, ii 2) (OrTools.Graph.emptyMinCostFlow ())
      val (_, mc2) = OrTools.Graph.addArcWithCapacityAndUnitCost (0, 2, ii 10, ii 5) mc1
      val (_, mc3) = OrTools.Graph.addArcWithCapacityAndUnitCost (1, 2, ii 5, ii 1) mc2
      val mc4 =
        mc3
        |> OrTools.Graph.setNodeSupply (0, ii 7)
        |> OrTools.Graph.setNodeSupply (2, ii ~7)
      val mcRes = OrTools.Graph.solveMinCostFlow mc4
      (* 5 units via 0->1->2 (cost 3*5=15) + 2 units via 0->2 (cost 5*2=10) = 25 *)
      val () = check ("OrTools.Graph MinCostFlow optimal = 25",
        #status mcRes = OrTools.Graph.McfOptimal andalso #optimalCost mcRes = ii 25)

      val (_, a1) = OrTools.Graph.addAssignmentArc (0, 0, ii 9) (OrTools.Graph.emptyLinearSumAssignment ())
      val (_, a2) = OrTools.Graph.addAssignmentArc (0, 1, ii 2) a1
      val (_, a3) = OrTools.Graph.addAssignmentArc (1, 0, ii 3) a2
      val (_, a4) = OrTools.Graph.addAssignmentArc (1, 1, ii 7) a3
      val aRes = OrTools.Graph.solveLinearSumAssignment a4
      val () = check ("OrTools.Graph LinearSumAssignment optimal = 5",
        #status aRes = OrTools.Graph.AssignOptimal andalso #optimalCost aRes = ii 5)

      (* OrTools.Util: Domain, PiecewiseLinear, AffineRelation *)
      val d1 = OrTools.Util.domainFromValues [ii 4, ii 1, ii 2, ii 3]
      val d2 = OrTools.Util.domainFromFlatIntervals [ii 3, ii 6]
      val dI = OrTools.Util.domainIntersection (d1, d2)
      val pwl = OrTools.Util.pwlFromPoints [(ii 0, ii 0), (ii 4, ii 8)]
      val affRes = OrTools.Util.affineTryAdd (1, 0, ii 2, ii 3) OrTools.Util.affineEmpty
      val affOk =
        case affRes of
          AffineRelation.Added r =>
            let val rel = OrTools.Util.affineGet (1, r)
            in #representative rel = 0 andalso #coeff rel = ii 2 andalso #offset rel = ii 3 end
        | _ => false
      val () = check ("OrTools.Util domain, PWL, and AffineRelation",
        OrTools.Util.domainFlattenedIntervals dI = SOME [ii 3, ii 4]
        andalso FdDomain.equal (d1, OrTools.Util.domainFromFlatIntervals [ii 1, ii 4])
        andalso OrTools.Util.pwlValue (pwl, ii 3) = SOME (ii 6)
        andalso affOk)

      (* OrTools.Cp: AllDifferent + Linear + Minimize *)
      val cp0 = OrTools.Cp.empty ()
      val (v0, cp1) = OrTools.Cp.intVar (ii 1, ii 4) cp0
      val (v1, cp2) = OrTools.Cp.intVar (ii 1, ii 4) cp1
      val (sVar, cp3) = OrTools.Cp.intVar (ii 2, ii 8) cp2
      val cp4 =
        cp3
        |> OrTools.Cp.addAllDifferent [v0, v1]
        |> OrTools.Cp.addLinear ([(z1, v0), (z1, v1), (ii ~1, sVar)], OrTools.Cp.Eq, z0)
        |> OrTools.Cp.minimize sVar
      val cpRes = OrTools.Cp.solve cp4
      val () = check ("OrTools.Cp minimizes distinct sum to 3",
        #status cpRes = OrTools.Cp.Optimal andalso #objectiveValue cpRes = SOME (ii 3))
    in
      ()
    end

  (* ---- 3. Slice 2: lp (Glop, Pdlp) ---- *)

  fun testLpSlice () : unit =
    let
      (* max 3 x0 + 2 x1 + 5 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0 => 185.0 *)
      val g0 = OrTools.Glop.withName ("unified_lp", OrTools.Glop.empty ())
      val (x0, g1) = OrTools.Glop.addVariable {name = "x0", lower = 0.0, upper = inf} g0
      val (x1, g2) = OrTools.Glop.addVariable {name = "x1", lower = 0.0, upper = inf} g1
      val (r0, g3) = OrTools.Glop.addConstraint {name = "r0", lower = ninf, upper = 100.0} g2
      val (r1, g4) = OrTools.Glop.addConstraint {name = "r1", lower = ninf, upper = 80.0} g3
      val (r2, g5) = OrTools.Glop.addConstraint {name = "r2", lower = ninf, upper = 40.0} g4
      val glp =
        g5
        |> OrTools.Glop.setCoefficient {row = r0, col = x0, coeff = 2.0}
        |> OrTools.Glop.setCoefficient {row = r0, col = x1, coeff = 1.0}
        |> OrTools.Glop.setCoefficient {row = r1, col = x0, coeff = 1.0}
        |> OrTools.Glop.setCoefficient {row = r1, col = x1, coeff = 1.0}
        |> OrTools.Glop.setCoefficient {row = r2, col = x0, coeff = 1.0}
        |> OrTools.Glop.setObjectiveCoefficient {col = x0, coeff = 3.0}
        |> OrTools.Glop.setObjectiveCoefficient {col = x1, coeff = 2.0}
        |> OrTools.Glop.setObjectiveOffset 5.0
        |> OrTools.Glop.setMaximization true
      val gSol = OrTools.Glop.solve glp
      val gRt = OrTools.Glop.solve (OrTools.Glop.fromMpModelProto OptLimits.default (OrTools.Glop.toMpModelProto glp))
      val () = check ("OrTools.Glop solve and MPModelProto round-trip = 185.0",
        #status gSol = OrTools.Glop.Optimal andalso approx (1.0e~6, #objVal gSol, 185.0)
        andalso #status gRt = OrTools.Glop.Optimal andalso approx (1.0e~6, #objVal gRt, 185.0))

      (* PDLP diagonal convex QP: min 0.5*(2 x^2 + 4 y^2) - 4 x - 4 y s.t. x + y <= 2, x,y >= 0 => -16/3 *)
      val p0 = OrTools.Pdlp.withName ("unified_qp", OrTools.Pdlp.empty ())
      val (px, p1) = OrTools.Pdlp.addVariable {name = "x", lower = 0.0, upper = inf} p0
      val (py, p2) = OrTools.Pdlp.addVariable {name = "y", lower = 0.0, upper = inf} p1
      val (pr, p3) = OrTools.Pdlp.addConstraint {name = "cap", lower = ninf, upper = 2.0} p2
      val pqp =
        p3
        |> OrTools.Pdlp.setCoefficient {row = pr, col = px, coeff = 1.0}
        |> OrTools.Pdlp.setCoefficient {row = pr, col = py, coeff = 1.0}
        |> OrTools.Pdlp.setObjectiveCoefficient {col = px, coeff = ~4.0}
        |> OrTools.Pdlp.setObjectiveCoefficient {col = py, coeff = ~4.0}
        |> OrTools.Pdlp.setObjectiveDiagonalQuad {col = px, coeff = 2.0}
        |> OrTools.Pdlp.setObjectiveDiagonalQuad {col = py, coeff = 4.0}
      val pSol = OrTools.Pdlp.solve pqp
      val () = check ("OrTools.Pdlp diagonal convex QP optimal = ~16/3",
        #status pSol = OrTools.Pdlp.Optimal andalso approx (1.0e~2, #objVal pSol, ~16.0 / 3.0))
    in
      ()
    end

  (* ---- 4. Slice 3: sat (CpModel, CpSolver, CpProto, Bop) ---- *)

  fun testSatSlice () : unit =
    let
      val strictCp : OrTools.CpSolver.parameters = {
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
        randomSeed = 0w7,
        limits = CpSatLimits.strict
      }

      (* Cross-module interoperability: OrTools.CpModel -> OrTools.CpSolver & OrTools.CpProto *)
      val m0 = OrTools.CpModel.withName ("unified_cpsat", OrTools.CpModel.newModel ())
      val (x, m1) = OrTools.CpModel.newIntVar {name = "x", lb = ii 1, ub = ii 4} m0
      val (y, m2) = OrTools.CpModel.newIntVar {name = "y", lb = ii 1, ub = ii 4} m1
      val (_, m3) = OrTools.CpModel.addAllDifferent [OrTools.CpModel.varExpr x, OrTools.CpModel.varExpr y] m2
      val m4 = OrTools.CpModel.maximize (OrTools.CpModel.linearExpr ([(ii 2, x), (ii 1, y)], ii 0)) m3
      val resp = OrTools.CpSolver.solve strictCp m4
      val mBytes = OrTools.CpProto.encodeModel m4
      val mDec = OrTools.CpProto.decodeModel CpSatLimits.strict mBytes
      val resp2 = OrTools.CpSolver.solve strictCp mDec
      val rDec = OrTools.CpProto.decodeResponse CpSatLimits.strict (OrTools.CpProto.encodeResponse resp)
      (* max 2x + y for distinct x, y in 1..4 => x=4, y=3 => 11.0 *)
      val () = check ("OrTools.CpModel/CpSolver/CpProto interoperate cleanly at 11.0",
        #status resp = OrTools.CpSolver.Optimal
        andalso approx (1.0e~9, OrTools.CpSolver.objectiveValue resp, 11.0)
        andalso OrTools.CpSolver.value (resp, x) = ii 4
        andalso OrTools.CpSolver.value (resp, y) = ii 3
        andalso OrTools.CpSolver.statusName (#status resp) = "OPTIMAL"
        andalso #status resp2 = OrTools.CpSolver.Optimal
        andalso approx (1.0e~9, OrTools.CpSolver.objectiveValue resp2, 11.0)
        andalso #status rDec = OrTools.CpSolver.Optimal
        andalso approx (1.0e~9, OrTools.CpSolver.objectiveValue rDec, 11.0))

      (* OrTools.Bop *)
      val b0 = OrTools.Bop.newBuilder "unified_bop"
      val (v0, b1) = OrTools.Bop.addVariable "a" b0
      val (v1, b2) = OrTools.Bop.addVariable "b" b1
      val (v2, b3) = OrTools.Bop.addVariable "c" b2
      val bProb =
        b3
        |> OrTools.Bop.addConstraint {
             name = "cover",
             literals = [OrTools.Bop.posLit v0, OrTools.Bop.posLit v1, OrTools.Bop.posLit v2],
             coefficients = [ii 2, ii 3, ii 4],
             lowerBound = SOME (ii 5),
             upperBound = NONE
           }
        |> OrTools.Bop.setObjective {
             literals = [OrTools.Bop.posLit v0, OrTools.Bop.posLit v1, OrTools.Bop.posLit v2],
             coefficients = [ii 5, ii 6, ii 7],
             offset = 0.0,
             scalingFactor = 1.0
           }
        |> OrTools.Bop.build
      val bOpts : OrTools.Bop.options = {
        maxConflicts = 2000, maxIterations = 400,
        useSat = true, useLp = true, useLocalSearch = true, useLns = true, useComplete = true,
        randomSeed = 0w9, limits = CpSatLimits.strict
      }
      val bSol = OrTools.Bop.solve bOpts bProb
      val () = check ("OrTools.Bop optimal = 11.0 and verified",
        #status bSol = OrTools.Bop.Optimal
        andalso approx (1.0e~9, #objectiveValue bSol, 11.0)
        andalso OrTools.Bop.checkSolution (bProb, #assignment bSol) = NONE)
    in
      ()
    end

  (* ---- 5. Slice 4: flatzinc (FlatZinc) ---- *)

  fun testFlatZincSlice () : unit =
    let
      val src = String.concatWith "\n" [
        "var 1..4: x :: output_var;",
        "var 1..4: y :: output_var;",
        "var 1..4: z :: output_var;",
        "var 3..12: obj :: output_var;",
        "constraint fzn_all_different_int([x, y, z]);",
        "constraint int_lin_eq([1, 1, 1, -1], [x, y, z, obj], 0);",
        "solve maximize obj;"
      ]
      val opts : OrTools.FlatZinc.options = {
        presolve = true, symmetry = true, probing = true, useLp = true, useCuts = true,
        maxCutRounds = 4, searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false, maxSolutions = NONE, fillTightenedDomains = false,
        randomSeed = 0w11, limits = CpSatLimits.strict
      }
      val mdl = OrTools.FlatZinc.parse CpSatLimits.strict src
      val sol = OrTools.FlatZinc.solve opts mdl
      val txt = OrTools.FlatZinc.formatSolution (mdl, sol)
      val () = check ("OrTools.FlatZinc optimal = 9.0, AST-checked, formatted",
        #status sol = CpSolver.Optimal
        andalso approxOpt (1.0e~9, #objectiveValue sol, 9.0)
        andalso OrTools.FlatZinc.checkSolution (mdl, #values sol) = NONE
        andalso String.isSubstring "obj = 9;\n" txt)
    in
      ()
    end

  (* ---- 6. Slice 5: mathopt (MathOpt, LinearSolver) ---- *)

  fun testMathOptSlice () : unit =
    let
      val p = OrTools.MathOpt.defaultSolveParams
      val (x0, m1) = OrTools.MathOpt.addContinuousVariable {name = "x0", lower = 0.0, upper = inf}
                       (OrTools.MathOpt.withName ("mo_lp", OrTools.MathOpt.empty ()))
      val (x1, m2) = OrTools.MathOpt.addContinuousVariable {name = "x1", lower = 0.0, upper = inf} m1
      val (_, m3) = OrTools.MathOpt.addLinearConstraint {
        name = "c0", coeffs = [(x0, 2.0), (x1, 1.0)], lower = ninf, upper = 100.0
      } m2
      val (_, m4) = OrTools.MathOpt.addLinearConstraint {
        name = "c1", coeffs = [(x0, 1.0), (x1, 1.0)], lower = ninf, upper = 80.0
      } m3
      val mo = OrTools.MathOpt.maximize {coeffs = [(x0, 3.0), (x1, 2.0)], offset = 0.0} m4
      val rGlop = OrTools.MathOpt.solve OrTools.MathOpt.Glop p mo
      val moDec = OrTools.MathOpt.importModelProto OptLimits.default (OrTools.MathOpt.exportModelProto mo)
      val rDec = OrTools.MathOpt.solve OrTools.MathOpt.Glop p moDec
      val sess0 = OrTools.MathOpt.newIncrementalSolver OrTools.MathOpt.Glop p mo
      val (rInc, _) = OrTools.MathOpt.solveIncremental sess0
      val () = check ("OrTools.MathOpt solve, proto round-trip, and incremental = 180.0",
        #status rGlop = OrTools.MathOpt.Optimal andalso approx (1.0e~6, #objVal rGlop, 180.0)
        andalso #status rDec = OrTools.MathOpt.Optimal andalso approx (1.0e~6, #objVal rDec, 180.0)
        andalso #status rInc = OrTools.MathOpt.Optimal andalso approx (1.0e~6, #objVal rInc, 180.0))

      (* IIS check via OrTools.MathOpt *)
      val (b0, i1) = OrTools.MathOpt.addBinaryVariable "b0" (OrTools.MathOpt.empty ())
      val (b1, i2) = OrTools.MathOpt.addBinaryVariable "b1" i1
      val (_, i3) = OrTools.MathOpt.addLinearConstraint {name = "ge2", coeffs = [(b0, 1.0), (b1, 1.0)], lower = 2.0, upper = inf} i2
      val (_, i4) = OrTools.MathOpt.addLinearConstraint {name = "le1", coeffs = [(b0, 1.0), (b1, 1.0)], lower = ninf, upper = 1.0} i3
      val iis = OrTools.MathOpt.computeInfeasibleSubsystem OrTools.MathOpt.CpSat p i4
      val () = check ("OrTools.MathOpt IIS verified minimal",
        #isInfeasible iis andalso #isMinimal iis
        andalso OptIis.verifyIis (OrTools.MathOpt.toOptModel i4, iis))

      (* OrTools.LinearSolver (legacy MPSolver) *)
      val s0 = OrTools.LinearSolver.createSolver OrTools.LinearSolver.Glop
      val (lx, s1) = OrTools.LinearSolver.makeNumVar {name = "lx", lower = 0.0, upper = 4.0} s0
      val (ly, s2) = OrTools.LinearSolver.makeNumVar {name = "ly", lower = 0.0, upper = inf} s1
      val (lc, s3) = OrTools.LinearSolver.addConstraint {name = "sum", lower = ninf, upper = 6.0} s2
      val sLp =
        s3
        |> OrTools.LinearSolver.setCoefficient {con = lc, var = lx, coeff = 1.0}
        |> OrTools.LinearSolver.setCoefficient {con = lc, var = ly, coeff = 1.0}
        |> OrTools.LinearSolver.setObjectiveCoefficient {var = lx, coeff = 3.0}
        |> OrTools.LinearSolver.setObjectiveCoefficient {var = ly, coeff = 2.0}
        |> OrTools.LinearSolver.setMaximization
      val lSol = OrTools.LinearSolver.solve sLp
      val () = check ("OrTools.LinearSolver LP optimal = 16.0 at (4, 2)",
        #status lSol = OrTools.LinearSolver.Optimal
        andalso approx (1.0e~6, OrTools.LinearSolver.objectiveValue lSol, 16.0)
        andalso approx (1.0e~6, OrTools.LinearSolver.variableValue (lSol, lx), 4.0)
        andalso approx (1.0e~6, OrTools.LinearSolver.variableValue (lSol, ly), 2.0))
    in
      ()
    end

  (* ---- 7. Slice 6: routing (Routing) ---- *)

  fun testRoutingSlice () : unit =
    let
      val mat = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) [
        [0, 10, 15, 20],
        [10, 0, 35, 25],
        [15, 35, 0, 30],
        [20, 25, 30, 0]
      ])
      val mgr = OrTools.Routing.createIndexManager {numNodes = 4, numVehicles = 1, depot = 0}
      val m0 = OrTools.Routing.createModel mgr
      val (cb, m1) = OrTools.Routing.registerTransitCallback (fn (a, b) =>
        let
          val u = OrTools.Routing.indexToNode (mgr, a)
          val v = OrTools.Routing.indexToNode (mgr, b)
        in Vector.sub (Vector.sub (mat, u), v) end) m0
      val m2 = OrTools.Routing.setArcCostEvaluatorOfAllVehicles cb m1
      val p0 = OrTools.Routing.defaultRoutingSearchParameters ()
      val p1 = OrTools.Routing.decodeSearchParameters (OrTools.Routing.encodeSearchParameters p0)
      val asgn = OrTools.Routing.solveWithParameters p1 m2
      val rep = RoutingChecker.verify (OrTools.Routing.underlyingModel m2, OrTools.Routing.routes asgn)
      val () = check ("OrTools.Routing 4-node TSP exact optimum = 80 and verified",
        OrTools.Routing.status asgn = OrTools.Routing.Success
        andalso OrTools.Routing.objectiveValue asgn = ii 80
        andalso List.length (OrTools.Routing.routeNodes (asgn, 0)) = 5
        andalso #feasible rep)
    in
      ()
    end

  (* ---- 8. Slice 7: combopt (Knapsack, SetCover, Packing, Scheduling, Qap) ---- *)

  fun testCombOptSlice () : unit =
    let
      (* OrTools.Knapsack *)
      val kSolver =
        OrTools.Knapsack.create (OrTools.Knapsack.KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER, "k2d")
        |> OrTools.Knapsack.init {
             profits = Vector.fromList (List.map ii [10, 40, 30, 50]),
             weights = Vector.fromList [Vector.fromList (List.map ii [5, 4, 6, 3])],
             capacities = Vector.fromList [ii 10]
           }
      val kRes = OrTools.Knapsack.solve kSolver
      val () = check ("OrTools.Knapsack optimal profit = 90",
        OrTools.Knapsack.isSolutionOptimal kRes
        andalso OrTools.Knapsack.objectiveValue kRes = ii 90
        andalso OrTools.Knapsack.bestSolutionContains (kRes, 1)
        andalso OrTools.Knapsack.bestSolutionContains (kRes, 3))

      (* OrTools.SetCover *)
      val sc0 = OrTools.SetCover.createModel "unified_sc"
      val (_, sc1) = OrTools.SetCover.addSubset {cost = 3.0, elements = [0, 1]} sc0
      val (_, sc2) = OrTools.SetCover.addSubset {cost = 2.0, elements = [1, 2]} sc1
      val (_, sc3) = OrTools.SetCover.addSubset {cost = 4.0, elements = [0, 2]} sc2
      val scSol = OrTools.SetCover.solveCpSat sc3
      val scDec = OrTools.SetCover.decodeModelProto (OrTools.SetCover.encodeModelProto sc3)
      val () = check ("OrTools.SetCover CP-SAT optimal = 5.0 and proto round-trip",
        #status scSol = OrTools.SetCover.Optimal
        andalso approx (1.0e~6, #cost scSol, 5.0)
        andalso #feasible (OrTools.SetCover.checkSolution (sc3, scSol))
        andalso SetCover.numSubsets scDec = 3)

      (* OrTools.Packing: VBP Arc-Flow & 2D orthogonal bin packing *)
      val vbp =
        OrTools.Packing.createVbpProblem {
          name = "unified_vbp",
          resourceCapacity = Vector.fromList [ii 10, ii 10],
          maxBins = 0,
          costPerBin = SOME 1.0
        }
        |> OrTools.Packing.addVbpItem {
             name = "i0", resourceUsage = Vector.fromList [ii 6, ii 4], numCopies = 2,
             numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
           }
        |> OrTools.Packing.addVbpItem {
             name = "i1", resourceUsage = Vector.fromList [ii 4, ii 6], numCopies = 2,
             numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
           }
      val vbpSol = OrTools.Packing.solveVectorBinPackingWithArcFlow vbp
      val p2d : OrTools.Packing.pack2d_problem = {
        name = "unified_2d", binWidth = ii 4, binHeight = ii 4,
        items = Vector.fromList [
          {shapes = Vector.fromList [{width = ii 2, height = ii 4}], value = ii 1, demand = 2}
        ],
        maxBins = SOME 2
      }
      val sol2d = OrTools.Packing.solvePack2d p2d
      val () = check ("OrTools.Packing Arc-Flow VBP = 2 bins and 2D Pack = 1 bin",
        #status vbpSol = OrTools.Packing.Optimal andalso #numBinsUsed vbpSol = 2
        andalso #feasible (OrTools.Packing.checkVbpSolution (vbp, vbpSol))
        andalso #status sol2d = OrTools.Packing.Optimal andalso #numBinsUsed sol2d = 1
        andalso #feasible (OrTools.Packing.checkPack2dSolution (p2d, sol2d)))

      (* OrTools.Scheduling: JSSP & RCPSP *)
      val jssp = OrTools.Scheduling.parseJssp "instance u2x2\n2 2\n0 2 1 3\n1 2 0 3\n"
      val jSol = OrTools.Scheduling.solveJobShop jssp
      val rcpsp = OrTools.Scheduling.parsePatterson "4 1\n4\n0 0 2 2 3\n2 2 1 4\n3 2 1 4\n0 0 0\n"
      val rSol = OrTools.Scheduling.solveRcpsp rcpsp
      val () = check ("OrTools.Scheduling JSSP makespan = 5 and RCPSP makespan = 3",
        #status jSol = OrTools.Scheduling.Optimal andalso #makespan jSol = ii 5
        andalso #feasible (OrTools.Scheduling.checkJobShopSolution (jssp, jSol))
        andalso #status rSol = OrTools.Scheduling.Optimal andalso #makespan rSol = ii 3
        andalso #feasible (OrTools.Scheduling.checkRcpspSolution (rcpsp, rSol)))

      (* OrTools.Qap *)
      val qap = OrTools.Qap.parseQap "3\n0 2 1\n2 0 3\n1 3 0\n0 1 2\n1 0 1\n2 1 0\n"
      val qEx = OrTools.Qap.solveExact qap
      val qTb = OrTools.Qap.solveTabu 100 qap
      val () = check ("OrTools.Qap exact and Tabu agree and pass checker",
        #status qEx = OrTools.Qap.Optimal
        andalso #cost qEx = #cost qTb
        andalso #feasible (OrTools.Qap.checkSolution (qap, qEx)))
    in
      ()
    end

  val tests =
    Test.describe "compat/ortools"
      [Test.it "31-directory-ledger" testDirectoryLedger,
       Test.it "slice-base" testBaseSlice,
       Test.it "slice-lp" testLpSlice,
       Test.it "slice-sat" testSatSlice,
       Test.it "slice-flatzinc" testFlatZincSlice,
       Test.it "slice-mathopt" testMathOptSlice,
       Test.it "slice-routing" testRoutingSlice,
       Test.it "slice-combopt" testCombOptSlice]
end

structure OrToolsCompatTestMain =
  Main (struct val name = "compat/ortools" val tests = OrToolsCompatTest.tests end)
val () = OrToolsCompatTestMain.main ()
