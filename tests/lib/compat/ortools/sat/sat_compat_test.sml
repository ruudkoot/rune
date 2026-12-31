(* libraries: test/unit collections random fd math/cpsat math/cpsat/io compat/ortools/sat *)
(* Compatibility facade test suite for `lib/compat/ortools/sat`:
   `OrToolsCpModel`, `OrToolsCpSolver`, `OrToolsCpProto`, and `OrToolsBop`. *)
structure OrToolsSatCompatTest =
struct
  structure OM = OrToolsCpModel
  structure CS = OrToolsCpSolver
  structure OP = OrToolsCpProto
  structure OB = OrToolsBop

  val check = Expect.that
  val ii = IntInf.fromInt

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  val strictParams : CS.parameters = {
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

  fun testCpModelBuilderAndSolver () : unit =
    let
      (* Immutability + linear + onlyEnforceIf + globals + optimization *)
      val m0 = OM.withName ("compat_sat", OM.newModel ())
      val (x, m1) = OM.newIntVar {name = "x", lb = ii 1, ub = ii 4} m0
      val (y, m2) = OM.newIntVar {name = "y", lb = ii 1, ub = ii 4} m1
      val (z, m3) = OM.newIntVar {name = "z", lb = ii 1, ub = ii 4} m2
      val (b, m4) = OM.newBoolVar "b" m3
      val (_, m5) = OM.addAllDifferent [OM.varExpr x, OM.varExpr y, OM.varExpr z] m4
      val (cid, m6) = OM.addLinearConstraint {expr = OM.varExpr x, lb = ii 4, ub = ii 4} m5
      val m7 = OM.onlyEnforceIf (cid, [b]) m6
      val (_, m8) = OM.addBoolAnd [b] m7
      val (mx, m9) = OM.newIntVar {name = "mx", lb = ii 1, ub = ii 4} m8
      val (_, m10) = OM.addMaxEquality {target = OM.varExpr mx, exprs = [OM.varExpr y, OM.varExpr z]} m9
      val mMax = OM.maximize (OM.linearExpr ([(ii 1, x), (ii 2, y), (ii 1, z)], ii 0)) m10
      val mMin = OM.minimize (OM.linearExpr ([(ii 1, x), (ii 1, y), (ii 1, z)], ii 0)) m10

      (* Check immutability: mMax and mMin are independent *)
      val rMax = CS.solve strictParams mMax
      val rMin = CS.solve strictParams mMin
      (* x = 4, y/z distinct in {1,2,3}: max 4 + 2*3 + 2 = 12, min 4 + 1 + 2 = 7 *)
      val () = check ("OrToolsCpModel maximize optimal = 12.0",
        #status rMax = CS.Optimal
        andalso approx (1.0e~9, CS.objectiveValue rMax, 12.0)
        andalso CS.value (rMax, x) = ii 4
        andalso CS.booleanValue (rMax, b) = true
        andalso CS.statusName (#status rMax) = "OPTIMAL")
      val () = check ("OrToolsCpModel minimize optimal = 7.0",
        #status rMin = CS.Optimal
        andalso approx (1.0e~9, CS.objectiveValue rMin, 7.0)
        andalso CS.value (rMin, x) = ii 4)

      (* Allowed & forbidden table + element + automaton + inverse *)
      val t0 = OM.newModel ()
      val (u, t1) = OM.newIntVar {name = "u", lb = ii 0, ub = ii 2} t0
      val (v, t2) = OM.newIntVar {name = "v", lb = ii 0, ub = ii 2} t1
      val (w, t3) = OM.newIntVar {name = "w", lb = ii 0, ub = ii 2} t2
      val (_, t4) = OM.addAllowedAssignments {
        exprs = [OM.varExpr u, OM.varExpr v],
        tuples = [[ii 0, ii 1], [ii 1, ii 2], [ii 2, ii 0]]
      } t3
      val (_, t5) = OM.addForbiddenAssignments {
        exprs = [OM.varExpr u, OM.varExpr v],
        tuples = [[ii 0, ii 1]]
      } t4
      val (_, t6) = OM.addElement {
        index = OM.varExpr u,
        exprs = [OM.constExpr (ii 2), OM.constExpr (ii 0), OM.constExpr (ii 1)],
        target = OM.varExpr w
      } t5
      val (_, t7) = OM.addAutomaton {
        exprs = [OM.varExpr u, OM.varExpr v],
        startingState = ii 0,
        finalStates = [ii 2],
        transitions = [(ii 0, ii 1, ii 1), (ii 1, ii 2, ii 2)]
      } t6
      val rTab = CS.solve strictParams t7
      val () = check ("OrToolsCpModel table+forbidden+element+automaton solved uniquely",
        #status rTab = CS.Optimal
        andalso CS.value (rTab, u) = ii 1
        andalso CS.value (rTab, v) = ii 2
        andalso CS.value (rTab, w) = ii 0)

      (* Scheduling intervals + NoOverlap + Cumulative *)
      val s0 = OM.newModel ()
      val (s1, s1m) = OM.newIntVar {name = "s1", lb = ii 0, ub = ii 10} s0
      val (s2, s2m) = OM.newIntVar {name = "s2", lb = ii 0, ub = ii 10} s1m
      val (iv1, s3m) = OM.newIntervalVar {
        name = "i1", start = OM.varExpr s1, size = OM.constExpr (ii 3),
        endExpr = OM.affineExpr (ii 1, s1, ii 3)
      } s2m
      val (iv2, s4m) = OM.newIntervalVar {
        name = "i2", start = OM.varExpr s2, size = OM.constExpr (ii 4),
        endExpr = OM.affineExpr (ii 1, s2, ii 4)
      } s3m
      val (_, s5m) = OM.addNoOverlap [iv1, iv2] s4m
      val (ms, s6m) = OM.newIntVar {name = "ms", lb = ii 0, ub = ii 20} s5m
      val (_, s7m) = OM.addMaxEquality {
        target = OM.varExpr ms,
        exprs = [OM.affineExpr (ii 1, s1, ii 3), OM.affineExpr (ii 1, s2, ii 4)]
      } s6m
      val rSched = CS.solve strictParams (OM.minimize (OM.varExpr ms) s7m)
      val () = check ("OrToolsCpModel NoOverlap makespan = 7",
        #status rSched = CS.Optimal andalso CS.value (rSched, ms) = ii 7)

      (* Solution enumeration & assumptions UNSAT core *)
      val e0 = OM.newModel ()
      val (p, e1) = OM.newBoolVar "p" e0
      val (q, e2) = OM.newBoolVar "q" e1
      val (_, e3) = OM.addBoolXor [p, q] e2
      val countR = ref 0
      val rEnum = CS.enumerateAllSolutions strictParams (fn _ => (countR := !countR + 1; CS.Continue)) e3
      val () = check ("OrToolsCpSolver enumerates 2 XOR solutions",
        #status rEnum = CS.Optimal andalso !countR = 2)

      val aMdl = OM.addAssumptions [p, q] e3
      val rCore = CS.solve strictParams aMdl
      val () = check ("OrToolsCpSolver extracts non-empty UNSAT assumption core",
        #status rCore = CS.Infeasible
        andalso not (List.null (CS.sufficientAssumptionsForInfeasibility rCore)))
    in
      ()
    end

  fun testCpProtoAndBopCompat () : unit =
    let
      (* OrToolsCpProto encode/decode + file export/import *)
      val m0 = OM.withName ("proto_compat", OM.newModel ())
      val (x, m1) = OM.newIntVar {name = "x", lb = ii 0, ub = ii 5} m0
      val (y, m2) = OM.newIntVar {name = "y", lb = ii 0, ub = ii 5} m1
      val (_, m3) = OM.addLinearConstraint {
        expr = OM.linearExpr ([(ii 1, x), (ii 1, y)], ii 0), lb = ii 4, ub = ii 4
      } m2
      val m4 = OM.maximize (OM.linearExpr ([(ii 3, x), (ii 1, y)], ii 0)) m3
      val bytes = OP.encodeModel m4
      val mDec = OP.decodeModel CpSatLimits.strict bytes
      val r1 = CS.solve strictParams m4
      val r2 = CS.solve strictParams mDec
      val () = check ("OrToolsCpProto wire round-trip solves identically at 12.0",
        #status r1 = CS.Optimal andalso #status r2 = CS.Optimal
        andalso approx (1.0e~9, CS.objectiveValue r1, 12.0)
        andalso approx (1.0e~9, CS.objectiveValue r2, 12.0))
      val rBytes = OP.encodeResponse r1
      val rDec = OP.decodeResponse CpSatLimits.strict rBytes
      val () = check ("OrToolsCpProto response round-trip matches",
        #status rDec = CS.Optimal andalso approx (1.0e~9, CS.objectiveValue rDec, 12.0))

      val pFile = "/tmp/rune-ortools-sat-compat-model.pb.gz"
      val () = OP.exportToFile {compress = true} (pFile, m4)
      val mImp = OP.importFromFile CpSatLimits.strict pFile
      val rImp = CS.solve strictParams mImp
      val () = check ("OrToolsCpProto export/import gz matches",
        #status rImp = CS.Optimal andalso approx (1.0e~9, CS.objectiveValue rImp, 12.0))
      val () = (OS.FileSys.remove pFile handle OS.SysErr _ => ())

      (* OrToolsBop immutable builder + solve + proto round-trip *)
      val b0 = OB.newBuilder "compat_bop"
      val (v0, b1) = OB.addVariable "a" b0
      val (v1, b2) = OB.addVariable "b" b1
      val (v2, b3) = OB.addVariable "c" b2
      val b4 = OB.addConstraint {
        name = "cover",
        literals = [OB.posLit v0, OB.posLit v1, OB.posLit v2],
        coefficients = [ii 2, ii 3, ii 4],
        lowerBound = SOME (ii 5),
        upperBound = NONE
      } b3
      val b5 = OB.setObjective {
        literals = [OB.posLit v0, OB.posLit v1, OB.posLit v2],
        coefficients = [ii 5, ii 6, ii 7],
        offset = 0.0,
        scalingFactor = 1.0
      } b4
      val prob = OB.build b5
      (* Best cover >= 5: a+b (w=5, cost=11) vs a+c (w=6, cost=12) vs b+c (w=7, cost=13) -> opt = 11.0 *)
      val bOpts : OB.options = {
        maxConflicts = 2000, maxIterations = 400,
        useSat = true, useLp = true, useLocalSearch = true, useLns = true, useComplete = true,
        randomSeed = 0w9, limits = CpSatLimits.strict
      }
      val bSol = OB.solve bOpts prob
      val () = check ("OrToolsBop optimal = 11.0",
        #status bSol = OB.Optimal
        andalso approx (1.0e~9, #objectiveValue bSol, 11.0)
        andalso OB.checkSolution (prob, #assignment bSol) = NONE
        andalso OB.statusToString (#status bSol) = "OPTIMAL")

      val bpBytes = OB.encodeProblem prob
      val bpDec = OB.decodeProblem CpSatLimits.strict bpBytes
      val bpSol = OB.solve bOpts bpDec
      val () = check ("OrToolsBop proto wire round-trip solves identically",
        #status bpSol = OB.Optimal andalso approx (1.0e~9, #objectiveValue bpSol, 11.0))

      val pBopFile = "/tmp/rune-ortools-bop-compat.pb.gz"
      val () = OB.exportToFile {compress = true} (pBopFile, prob)
      val bpImp = OB.importFromFile CpSatLimits.strict pBopFile
      val () = check ("OrToolsBop file export/import preserves numVars", #numVars bpImp = 3)
      val () = (OS.FileSys.remove pBopFile handle OS.SysErr _ => ())
    in
      ()
    end

  val tests =
    Test.describe "compat/ortools/sat"
      [Test.it "cp-model-builder-and-solver" testCpModelBuilderAndSolver,
       Test.it "cp-proto-and-bop-compat" testCpProtoAndBopCompat]
end

structure OrToolsSatCompatTestMain =
  Main (struct val name = "compat/ortools/sat" val tests = OrToolsSatCompatTest.tests end)
val () = OrToolsSatCompatTestMain.main ()
