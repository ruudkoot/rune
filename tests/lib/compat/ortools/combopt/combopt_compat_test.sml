(* libraries: test/unit collections random math/combopt math/combopt/io compat/ortools/combopt *)
(* End-to-end acceptance tests for the vendor-isolated Google OR-Tools v10.0
   combinatorial OR compatibility facades (`lib/compat/ortools/combopt`). *)
structure OrToolsCombOptCompatTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun eqInf (lbl : string, exp : IntInf.int, act : IntInf.int) : unit =
    check (lbl ^ " (expected " ^ IntInf.toString exp ^ ", got " ^ IntInf.toString act ^ ")", exp = act)

  fun eqInt (lbl : string, exp : int, act : int) : unit =
    check (lbl ^ " (expected " ^ Int.toString exp ^ ", got " ^ Int.toString act ^ ")", exp = act)

  fun testOrToolsKnapsack () : unit =
    let
      val solver =
        OrToolsKnapsack.create (OrToolsKnapsack.KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER, "md_knap")
        |> OrToolsKnapsack.init {
             profits = Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
             weights = Vector.fromList [
               Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
               Vector.fromList (List.map ii [1, 1, 1, 1, 1, 1, 1, 1, 1])
             ],
             capacities = Vector.fromList [ii 34, ii 4]
           }
      val res = OrToolsKnapsack.solve solver
      val dcSolver =
        OrToolsKnapsack.create (OrToolsKnapsack.KNAPSACK_DIVIDE_AND_CONQUER_SOLVER, "dc_1d")
        |> OrToolsKnapsack.init {
             profits = Vector.fromList (List.map ii [10, 40, 30, 50]),
             weights = Vector.fromList [Vector.fromList (List.map ii [5, 4, 6, 3])],
             capacities = Vector.fromList [ii 10]
           }
      val dcRes = OrToolsKnapsack.solve dcSolver
    in
      check ("OrToolsKnapsack optimal", OrToolsKnapsack.isSolutionOptimal res);
      eqInf ("OrToolsKnapsack 2D profit = 30", ii 30, OrToolsKnapsack.objectiveValue res);
      check ("item 8 (profit 9) packed", OrToolsKnapsack.bestSolutionContains (res, 8));
      check ("item 0 (profit 1) not packed", not (OrToolsKnapsack.bestSolutionContains (res, 0)));
      eqInf ("OrToolsKnapsack D&C 1D profit = 90", ii 90, OrToolsKnapsack.objectiveValue dcRes)
    end

  fun testOrToolsSetCover () : unit =
    let
      val m0 = OrToolsSetCover.createModel "compat_sc"
      val (_, m1) = OrToolsSetCover.addSubset {cost = 3.0, elements = [0, 1]} m0
      val (_, m2) = OrToolsSetCover.addSubset {cost = 2.0, elements = [1, 2]} m1
      val (_, m3) = OrToolsSetCover.addSubset {cost = 4.0, elements = [0, 2]} m2
      val solCft = OrToolsSetCover.solveCft m3
      val solMip = OrToolsSetCover.solveMip m3
      val solCp = OrToolsSetCover.solveCpSat m3
      val bytes = OrToolsSetCover.encodeModelProto m3
      val dec = OrToolsSetCover.decodeModelProto bytes
      val solBytes = OrToolsSetCover.encodeSolutionProto ("compat_sc", solMip)
      val solDec = OrToolsSetCover.decodeSolutionProto solBytes
    in
      check ("OrToolsSetCover CFT feasible", #feasible (OrToolsSetCover.checkSolution (m3, solCft)));
      check ("OrToolsSetCover MIP optimal", #status solMip = OrToolsSetCover.Optimal);
      check ("OrToolsSetCover CP-SAT optimal", #status solCp = OrToolsSetCover.Optimal);
      check ("OrToolsSetCover cost = 5.0", Real.abs (#cost solMip - 5.0) <= 1.0e~6);
      check ("OrToolsSetCover CFT lowerBound <= cost", #lowerBound solCft <= #cost solMip + 1.0e~6);
      eqInt ("OrToolsSetCover proto round-trip subsets", 3, SetCover.numSubsets dec);
      eqInt ("OrToolsSetCover sol proto cardinality", #cardinality solMip, #cardinality solDec)
    end

  fun testOrToolsPacking () : unit =
    let
      val prob =
        OrToolsPacking.createVbpProblem {
          name = "compat_vbp",
          resourceCapacity = Vector.fromList [ii 10, ii 10],
          maxBins = 0,
          costPerBin = SOME 1.0
        }
        |> OrToolsPacking.addVbpItem {
             name = "i0", resourceUsage = Vector.fromList [ii 6, ii 4], numCopies = 2,
             numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
           }
        |> OrToolsPacking.addVbpItem {
             name = "i1", resourceUsage = Vector.fromList [ii 4, ii 6], numCopies = 2,
             numOptionalCopies = 0, maxCopiesPerBin = 0, penaltyPerMissingCopy = 0.0
           }
      val sol = OrToolsPacking.solveVectorBinPackingWithArcFlow prob
      val rep = OrToolsPacking.checkVbpSolution (prob, sol)
      val dec = OrToolsPacking.decodeVbpProblemProto (OrToolsPacking.encodeVbpProblemProto prob)

      val p2d : OrToolsPacking.pack2d_problem = {
        name = "compat_2d", binWidth = ii 4, binHeight = ii 4,
        items = Vector.fromList [
          {shapes = Vector.fromList [{width = ii 2, height = ii 4}], value = ii 1, demand = 2}
        ],
        maxBins = SOME 2
      }
      val sol2d = OrToolsPacking.solvePack2d p2d
      val rep2d = OrToolsPacking.checkPack2dSolution (p2d, sol2d)
    in
      check ("OrToolsPacking VBP optimal", #status sol = OrToolsPacking.Optimal);
      eqInt ("OrToolsPacking VBP bins = 2", 2, #numBinsUsed sol);
      check ("OrToolsPacking VBP verified", #feasible rep);
      eqInt ("OrToolsPacking VBP proto round-trip items", 2, Vector.length (#items dec));
      check ("OrToolsPacking 2D optimal", #status sol2d = OrToolsPacking.Optimal);
      eqInt ("OrToolsPacking 2D bins = 1", 1, #numBinsUsed sol2d);
      check ("OrToolsPacking 2D verified", #feasible rep2d)
    end

  fun testOrToolsSchedulingAndQap () : unit =
    let
      val jssp = OrToolsScheduling.parseJssp "instance c2x2\n2 2\n0 2 1 3\n1 2 0 3\n"
      val jSol = OrToolsScheduling.solveJobShop jssp
      val jRep = OrToolsScheduling.checkJobShopSolution (jssp, jSol)
      val jDec = OrToolsScheduling.decodeJsspProto (OrToolsScheduling.encodeJsspProto jssp)

      val rcpsp = OrToolsScheduling.parsePatterson "4 1\n4\n0 0 2 2 3\n2 2 1 4\n3 2 1 4\n0 0 0\n"
      val rSol = OrToolsScheduling.solveRcpsp rcpsp
      val rRep = OrToolsScheduling.checkRcpspSolution (rcpsp, rSol)

      val qap = OrToolsQap.parseQap "3\n0 2 1\n2 0 3\n1 3 0\n0 1 2\n1 0 1\n2 1 0\n"
      val qEx = OrToolsQap.solveExact qap
      val qTb = OrToolsQap.solveTabu 100 qap
    in
      check ("OrToolsScheduling JSSP optimal", #status jSol = OrToolsScheduling.Optimal);
      eqInf ("OrToolsScheduling JSSP makespan = 5", ii 5, #makespan jSol);
      check ("OrToolsScheduling JSSP verified", #feasible jRep);
      eqInt ("OrToolsScheduling JSSP proto round-trip jobs", 2, Vector.length (#jobs jDec));
      check ("OrToolsScheduling RCPSP optimal", #status rSol = OrToolsScheduling.Optimal);
      eqInf ("OrToolsScheduling RCPSP makespan = 3", ii 3, #makespan rSol);
      check ("OrToolsScheduling RCPSP verified", #feasible rRep);
      check ("OrToolsQap exact optimal", #status qEx = OrToolsQap.Optimal);
      eqInf ("OrToolsQap Tabu matches exact on n=3", #cost qEx, #cost qTb);
      check ("OrToolsQap verified", #feasible (OrToolsQap.checkSolution (qap, qEx)))
    end

  val tests =
    Test.describe "compat/ortools/combopt"
      [Test.it "ortools-knapsack" testOrToolsKnapsack,
       Test.it "ortools-set-cover" testOrToolsSetCover,
       Test.it "ortools-packing" testOrToolsPacking,
       Test.it "ortools-scheduling-and-qap" testOrToolsSchedulingAndQap]
end

structure OrToolsCombOptCompatTestMain =
  Main (struct val name = "compat/ortools/combopt" val tests = OrToolsCombOptCompatTest.tests end)
val () = OrToolsCombOptCompatTestMain.main ()
