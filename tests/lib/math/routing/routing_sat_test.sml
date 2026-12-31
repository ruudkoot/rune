(* libraries: test/unit collections random graph graph/exact math/opt math/cpsat math/routing *)
(* Unit and exact-optimality test suite for `RoutingSat` (Pillar 5 Milestone P5.M5):
   exact CP-SAT translation (`toCpModel`, validated by `CpModelChecker`),
   metric and asymmetric TSP matching `GraphExact.exactTsp`, multi-vehicle CVRP
   with fixed vehicle activation costs, tight and infeasible VRPTW with soft
   bounds, convex piecewise-linear costs, span costs, and driver breaks,
   PDPTW (same-vehicle, precedence, LIFO, FIFO), disjunctions with drop
   penalties and maxCardinality, and `RoutingSolver.solveWithSat` +
   `RoutingSat.optimizeSubproblem` + `RoutingSat.improveWithSat` integration. *)
structure RoutingSatTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun eqInt (lbl : string, exp : int, act : int) : unit =
    check (lbl ^ " (expected " ^ Int.toString exp ^ ", got " ^ Int.toString act ^ ")", exp = act)

  fun eqInf (lbl : string, exp : IntInf.int, act : IntInf.int) : unit =
    check (lbl ^ " (expected " ^ IntInf.toString exp ^ ", got " ^ IntInf.toString act ^ ")", exp = act)

  fun assertVerifiedOptimal (lbl : string, m : RoutingModel.t, sol : RoutingSolver.solution) : unit =
    let
      val rep1 = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
      val rep2 = RoutingChecker.verify (m, #routes sol)
    in
      check (lbl ^ " status is Optimal (got " ^ RoutingSolver.statusToString (#status sol) ^ ")",
             #status sol = RoutingSolver.Optimal);
      check (lbl ^ " verifyWithSchedules feasible (" ^ String.concatWith "; " (#violations rep1) ^ ")",
             #feasible rep1);
      check (lbl ^ " verify feasible (" ^ String.concatWith "; " (#violations rep2) ^ ")",
             #feasible rep2);
      case #costs rep1 of
        SOME cb => eqInf (lbl ^ " checked totalCost matches solver", #totalCost sol, #totalCost cb)
      | NONE => Expect.fail (lbl ^ ": missing checked cost breakdown")
    end

  fun assertVerifiedFeasible (lbl : string, m : RoutingModel.t, sol : RoutingSolver.solution) : unit =
    let
      val okSt =
        #status sol = RoutingSolver.Optimal
        orelse #status sol = RoutingSolver.Success
        orelse #status sol = RoutingSolver.PartialLocalOptNotReached
      val rep1 = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
      val rep2 = RoutingChecker.verify (m, #routes sol)
    in
      check (lbl ^ " status ok (" ^ RoutingSolver.statusToString (#status sol) ^ ")", okSt);
      check (lbl ^ " verifyWithSchedules feasible (" ^ String.concatWith "; " (#violations rep1) ^ ")",
             #feasible rep1);
      check (lbl ^ " verify feasible (" ^ String.concatWith "; " (#violations rep2) ^ ")",
             #feasible rep2);
      case #costs rep1 of
        SOME cb => eqInf (lbl ^ " checked totalCost matches solver", #totalCost sol, #totalCost cb)
      | NONE => Expect.fail (lbl ^ ": missing checked cost breakdown")
    end

  fun distMatModel (nv : int, depot : int, mat : int list list) : RoutingIndex.t * RoutingModel.t =
    let
      val n = List.length mat
      val vmat = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) mat)
      val idx = RoutingIndex.create {numNodes = n, numVehicles = nv, depot = depot}
      fun arc (a, b) =
        let
          val u = RoutingIndex.indexToNode (idx, a)
          val w = RoutingIndex.indexToNode (idx, b)
        in Vector.sub (Vector.sub (vmat, u), w) end
      val m = RoutingModel.empty idx |> RoutingModel.setArcCostEvaluatorOfAllVehicles arc
    in
      (idx, m)
    end

  fun exactTspOracleCost (mat : int list list) : IntInf.int =
    let
      val n = List.length mat
      val vmat = Vector.fromList (List.map Vector.fromList mat)
      val edgesRev = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun loopI i =
        if i >= n then ()
        else
          let
            fun loopJ j =
              if j >= n then ()
              else
                (if i <> j then
                   edgesRev := {
                     src = i,
                     dst = j,
                     weight = Real.fromInt (Vector.sub (Vector.sub (vmat, i), j)),
                     directed = true
                   } :: !edgesRev
                 else ();
                 loopJ (j + 1))
          in loopJ 0; loopI (i + 1) end
      val () = loopI 0
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = n,
        edges = List.rev (!edgesRev)
      }
    in
      case GraphExact.exactTsp GraphLimits.defaultLimits (GraphCsr.fullView g) of
        NONE => Expect.fail "GraphExact.exactTsp returned NONE on complete graph"
      | SOME res => Real.toLargeInt IEEEReal.TO_NEAREST (#cost res)
    end

  (* ---- 1. Small Metric & Asymmetric TSP Matching GraphExact.exactTsp ---- *)

  fun testMetricAndAsymmetricTsp () : unit =
    let
      val metricMat = [
        [0, 5, 7, 5, 4],
        [5, 0, 5, 7, 4],
        [7, 5, 0, 5, 4],
        [5, 7, 5, 0, 4],
        [4, 4, 4, 4, 0]
      ]
      val (_, mMetric) = distMatModel (1, 0, metricMat)
      val transMetric = RoutingSat.toCpModel mMetric
      val () =
        check ("metric TSP CpModelChecker validates model",
               CpModelChecker.validateModel (#model transMetric) = NONE)
      val oracleMetric = exactTspOracleCost metricMat
      val solMetric = RoutingSat.solveExact RoutingSat.defaultOptions mMetric
      val () = assertVerifiedOptimal ("Metric TSP", mMetric, solMetric)
      val () = eqInf ("Metric TSP matches GraphExact.exactTsp", oracleMetric, #totalCost solMetric)
      val () = eqInf ("Metric TSP exact optimum = 23", ii 23, #totalCost solMetric)

      val asymMat = [
        [ 0,  2, 15, 20, 18],
        [19,  0,  3, 14, 16],
        [17, 15,  0,  4, 12],
        [16, 18, 13,  0,  5],
        [ 6, 14, 19, 11,  0]
      ]
      val (idxA, mAsym) = distMatModel (1, 0, asymMat)
      val transAsym = RoutingSat.toCpModel mAsym
      val () =
        check ("ATSP CpModelChecker validates model",
               CpModelChecker.validateModel (#model transAsym) = NONE)
      val oracleAsym = exactTspOracleCost asymMat
      val solAsym = RoutingSat.solveExact RoutingSat.defaultOptions mAsym
      val () = assertVerifiedOptimal ("Asymmetric TSP", mAsym, solAsym)
      val () = eqInf ("ATSP matches GraphExact.exactTsp", oracleAsym, #totalCost solAsym)
      val () = eqInf ("ATSP exact optimum = 20", ii 20, #totalCost solAsym)
      val expectedRoute = [
        valOf (RoutingIndex.nodeToIndex (idxA, 1)),
        valOf (RoutingIndex.nodeToIndex (idxA, 2)),
        valOf (RoutingIndex.nodeToIndex (idxA, 3)),
        valOf (RoutingIndex.nodeToIndex (idxA, 4))
      ]
    in
      check ("ATSP follows unique optimal directed cycle 1->2->3->4",
             Vector.sub (#routes solAsym, 0) = expectedRoute)
    end

  (* ---- 2. Multi-Vehicle CVRP with Vehicle Fixed Activation Costs ---- *)

  fun testCvrpWithFixedCosts () : unit =
    let
      val mat = [
        [ 0,  2,  4,  3,  5],
        [ 2,  0,  2, 10, 10],
        [ 4,  2,  0, 10, 10],
        [ 3, 10, 10,  0,  2],
        [ 5, 10, 10,  2,  0]
      ]
      val (idx, mBase) = distMatModel (2, 0, mat)
      val demands = Vector.fromList [z0, ii 4, ii 5, ii 4, ii 5]
      fun capTransit (a, _) = Vector.sub (demands, RoutingIndex.indexToNode (idx, a))

      (* Case A: capacity = 10 forces both vehicles (arc 18 + fixed 10 + 15 = 43) *)
      val mTwoVeh =
        mBase
        |> RoutingModel.setVehicleFixedCost (0, ii 10)
        |> RoutingModel.setVehicleFixedCost (1, ii 15)
        |> RoutingModel.addDimension {
             name = "Capacity",
             transit = capTransit,
             slackMax = z0,
             capacity = ii 10,
             fixStartCumulToZero = true
           }
      val solTwo = RoutingSat.solveExact RoutingSat.defaultOptions mTwoVeh
      val () = assertVerifiedOptimal ("CVRP 2-vehicle fixed costs", mTwoVeh, solTwo)
      val () = eqInf ("CVRP exact totalCost = 43", ii 43, #totalCost solTwo)
      val () = eqInf ("CVRP exact arcCost = 18", ii 18, #arcCost (#costs solTwo))
      val () = eqInf ("CVRP exact fixedCost = 25", ii 25, #fixedCost (#costs solTwo))

      (* Case B: capacity = 20 with fixed cost 100 favors single vehicle (arc 19 + fixed 100 = 119) *)
      val mOnePref =
        mBase
        |> RoutingModel.setFixedCostOfAllVehicles (ii 100)
        |> RoutingModel.addDimension {
             name = "Capacity",
             transit = capTransit,
             slackMax = z0,
             capacity = ii 20,
             fixStartCumulToZero = true
           }
      val solOne = RoutingSat.solveExact RoutingSat.defaultOptions mOnePref
      val () = assertVerifiedOptimal ("CVRP high fixed cost -> 1 vehicle", mOnePref, solOne)
      val () = eqInf ("CVRP 1-vehicle exact totalCost = 119", ii 119, #totalCost solOne)
      val () = eqInf ("CVRP 1-vehicle fixedCost = 100", ii 100, #fixedCost (#costs solOne))

      (* Case C: capacity = 20 with fixed cost 0 favors splitting into 2 vehicles (arc 18) *)
      val mSplit =
        mBase
        |> RoutingModel.addDimension {
             name = "Capacity",
             transit = capTransit,
             slackMax = z0,
             capacity = ii 20,
             fixStartCumulToZero = true
           }
      val solSplit = RoutingSat.solveExact RoutingSat.defaultOptions mSplit
    in
      assertVerifiedOptimal ("CVRP zero fixed cost -> 2 vehicles", mSplit, solSplit);
      eqInf ("CVRP 2-vehicle split exact totalCost = 18", ii 18, #totalCost solSplit)
    end

  (* ---- 3. VRPTW: Tight Windows, Soft Bounds, PWL, Span, Breaks & Infeasible Detection ---- *)

  fun testVrptwBreaksAndInfeasible () : unit =
    let
      val tmat = [
        [ 0,  5, 12,  8],
        [ 5,  0,  4,  9],
        [12,  4,  0,  5],
        [ 8,  9,  5,  0]
      ]
      val (idx, mBase) = distMatModel (1, 0, tmat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      fun timeT (a, b) = RoutingModel.arcCost (mBase, 0, a, b)

      (* Tight feasible VRPTW + soft upper bound penalty at node 3 *)
      val mFeas =
        mBase
        |> RoutingModel.addDimension {
             name = "Time",
             transit = timeT,
             slackMax = ii 50,
             capacity = ii 100,
             fixStartCumulToZero = true
           }
        |> RoutingModel.setCumulRange ("Time", i1, ii 4, ii 8)
        |> RoutingModel.setCumulRange ("Time", i2, ii 9, ii 13)
        |> RoutingModel.setCumulRange ("Time", i3, ii 14, ii 20)
        |> RoutingModel.setCumulSoftUpperBound ("Time", i3, ii 12, ii 2)
      val solFeas = RoutingSat.solveExact RoutingSat.defaultOptions mFeas
      val () = assertVerifiedOptimal ("VRPTW tight + soft upper", mFeas, solFeas)
      val () = eqInf ("VRPTW totalCost = 26 (22 arc + 4 soft)", ii 26, #totalCost solFeas)
      val () = eqInf ("VRPTW softBoundCost = 4", ii 4, #softBoundCost (#costs solFeas))
      val () = check ("VRPTW unique feasible route [i1, i2, i3]",
                      Vector.sub (#routes solFeas, 0) = [i1, i2, i3])

      (* Infeasible time windows *)
      val mInfeas =
        mFeas
        |> RoutingModel.setCumulRange ("Time", i3, ii 10, ii 12)
      val solInfeas = RoutingSat.solveExact RoutingSat.defaultOptions mInfeas
      val () = check ("VRPTW infeasible detected", #status solInfeas = RoutingSolver.Infeasible)

      (* Driver break + span cost + convex PiecewiseLinear cumul cost *)
      val bmat = [
        [0, 5, 6],
        [6, 0, 5],
        [5, 5, 0]
      ]
      val (idxB, mB0) = distMatModel (1, 0, bmat)
      val bi1 = valOf (RoutingIndex.nodeToIndex (idxB, 1))
      val pwl = PiecewiseLinear.fromPoints [(ii 0, ii 10), (ii 5, ii 0), (ii 40, ii 35)]
      val mBrk =
        mB0
        |> RoutingModel.addDimension {
             name = "Time",
             transit = fn (a, b) => RoutingModel.arcCost (mB0, 0, a, b),
             slackMax = ii 20,
             capacity = ii 40,
             fixStartCumulToZero = true
           }
        |> RoutingModel.setSpanCostCoefficientForAllVehicles ("Time", ii 1)
        |> RoutingModel.setBreaksOfVehicle ("Time", 0, [
             {name = "Lunch", startMin = ii 5, startMax = ii 12, duration = ii 4, isOptional = false}
           ])
        |> RoutingModel.setCumulPiecewiseCost ("Time", bi1, pwl)
      val transBrk = RoutingSat.toCpModel mBrk
      val () =
        check ("VRPTW break+PWL CpModelChecker validates",
               CpModelChecker.validateModel (#model transBrk) = NONE)
      val solBrk = RoutingSat.solveExact RoutingSat.defaultOptions mBrk
    in
      assertVerifiedOptimal ("VRPTW break + span + PWL", mBrk, solBrk);
      (* Route 0->1(5)->2(5)->0(5): arc=15, c(1)=5 (pwl=0), break [10,14) after 1->2 transit [5,10),
         c(2)=14, 2->0 transit [14,19), span=19 => total = 15 + 19 + 0 = 34! *)
      eqInf ("VRPTW break+span+PWL exact optimum = 34", ii 34, #totalCost solBrk);
      eqInf ("VRPTW PWL cost = 0 at knot 5", z0, #piecewiseCost (#costs solBrk))
    end

  (* ---- 4. PDPTW: Same-Vehicle, Precedence, LIFO & FIFO ---- *)

  fun testPdptw () : unit =
    let
      (* 2 vehicles, 2 pairs (1->2) and (3->4); reverse 0->2->1->0 is cheaper (3 vs 9) to test precedence! *)
      val mat = [
        [ 0,  2,  1,  5, 10],
        [ 1,  0,  3, 10, 10],
        [ 4,  1,  0, 10, 10],
        [10, 10, 10,  0,  2],
        [ 3, 10, 10,  1,  0]
      ]
      val (idx, m0) = distMatModel (2, 0, mat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val i4 = valOf (RoutingIndex.nodeToIndex (idx, 4))
      val demands = Vector.fromList [z0, ii 6, ii ~6, ii 6, ii ~6]
      fun capT (a, _) = Vector.sub (demands, RoutingIndex.indexToNode (idx, a))

      val mPd =
        m0
        |> RoutingModel.addDimension {
             name = "Load",
             transit = capT,
             slackMax = z0,
             capacity = ii 10,
             fixStartCumulToZero = true
           }
        |> RoutingModel.addPickupAndDelivery {pickup = i1, delivery = i2, policy = RoutingModel.PdNoOrder}
        |> RoutingModel.addPickupAndDelivery {pickup = i3, delivery = i4, policy = RoutingModel.PdNoOrder}
        |> RoutingModel.setAllowedVehiclesForIndex (i1, [0])
        |> RoutingModel.setAllowedVehiclesForIndex (i3, [1])
      val solPd = RoutingSat.solveExact RoutingSat.defaultOptions mPd
      val () = assertVerifiedOptimal ("PDPTW 2-vehicle same-veh+precedence", mPd, solPd)
      val () = eqInf ("PDPTW exact optimum = 19 (9 + 10)", ii 19, #totalCost solPd)
      val () = check ("PDPTW veh 0 serves [i1, i2]", Vector.sub (#routes solPd, 0) = [i1, i2])
      val () = check ("PDPTW veh 1 serves [i3, i4]", Vector.sub (#routes solPd, 1) = [i3, i4])

      (* Single-vehicle FIFO (cost 5: 1->3->2->4) vs LIFO (cost 8: 1->3->4->2) *)
      val polMat = [
        [ 0,  1, 10, 10, 10],
        [10,  0, 10,  1, 10],
        [ 2, 10,  0, 10,  1],
        [10, 10,  1,  0,  2],
        [ 1, 10,  2, 10,  0]
      ]
      val (idxP, mP0) = distMatModel (1, 0, polMat)
      val p1 = valOf (RoutingIndex.nodeToIndex (idxP, 1))
      val d1 = valOf (RoutingIndex.nodeToIndex (idxP, 2))
      val p2 = valOf (RoutingIndex.nodeToIndex (idxP, 3))
      val d2 = valOf (RoutingIndex.nodeToIndex (idxP, 4))

      val mFifo =
        mP0
        |> RoutingModel.addPickupAndDelivery {pickup = p1, delivery = d1, policy = RoutingModel.PdFifo}
        |> RoutingModel.addPickupAndDelivery {pickup = p2, delivery = d2, policy = RoutingModel.PdFifo}
      val solFifo = RoutingSat.solveExact RoutingSat.defaultOptions mFifo
      val () = assertVerifiedOptimal ("PDPTW FIFO", mFifo, solFifo)
      val () = eqInf ("PDPTW FIFO exact optimum = 5", ii 5, #totalCost solFifo)
      val () = check ("PDPTW FIFO route [p1, p2, d1, d2]",
                      Vector.sub (#routes solFifo, 0) = [p1, p2, d1, d2])

      val mLifo =
        mP0
        |> RoutingModel.addPickupAndDelivery {pickup = p1, delivery = d1, policy = RoutingModel.PdLifo}
        |> RoutingModel.addPickupAndDelivery {pickup = p2, delivery = d2, policy = RoutingModel.PdLifo}
      val solLifo = RoutingSat.solveExact RoutingSat.defaultOptions mLifo
    in
      assertVerifiedOptimal ("PDPTW LIFO", mLifo, solLifo);
      eqInf ("PDPTW LIFO exact optimum = 8", ii 8, #totalCost solLifo);
      check ("PDPTW LIFO route [p1, p2, d2, d1]",
             Vector.sub (#routes solLifo, 0) = [p1, p2, d2, d1])
    end

  (* ---- 5. Disjunctions with Drop Penalties & Cardinality (Skip vs Serve) ---- *)

  fun testDisjunctions () : unit =
    let
      val mat = [
        [ 0,  5,  5, 50],
        [ 5,  0,  2, 50],
        [ 5,  2,  0, 50],
        [50, 50, 50,  0]
      ]
      val (idx, m0) = distMatModel (1, 0, mat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))

      (* Cheap drop penalty (20) -> optimal to skip node 3 and serve 1 of {1, 2} (cost 10 + 20 = 30) *)
      val mSkip =
        m0
        |> RoutingModel.addDisjunction {indices = [i1, i2], penalty = NONE, maxCardinality = 1}
        |> RoutingModel.addDisjunction {indices = [i3], penalty = SOME (ii 20), maxCardinality = 1}
      val solSkip = RoutingSat.solveExact RoutingSat.defaultOptions mSkip
      val () = assertVerifiedOptimal ("Disjunction skip outlier", mSkip, solSkip)
      val () = eqInf ("Disjunction skip totalCost = 30", ii 30, #totalCost solSkip)
      val () = eqInf ("Disjunction skip penalty = 20", ii 20, #disjunctionPenalty (#costs solSkip))
      val () = check ("Disjunction outlier i3 unperformed",
                      List.exists (fn u => u = i3) (#unperformed solSkip))
      val () = eqInt ("Disjunction maxCardinality=1 -> 1 served visit",
                      1, List.length (Vector.sub (#routes solSkip, 0)))

      (* High drop penalty (200) -> optimal to serve outlier i3 + 1 of {1, 2} (cost 5 + 50 + 50 = 105) *)
      val mServe =
        m0
        |> RoutingModel.addDisjunction {indices = [i1, i2], penalty = NONE, maxCardinality = 1}
        |> RoutingModel.addDisjunction {indices = [i3], penalty = SOME (ii 200), maxCardinality = 1}
      val solServe = RoutingSat.solveExact RoutingSat.defaultOptions mServe
    in
      assertVerifiedOptimal ("Disjunction serve outlier", mServe, solServe);
      eqInf ("Disjunction serve totalCost = 105", ii 105, #totalCost solServe);
      eqInf ("Disjunction serve penalty = 0", z0, #disjunctionPenalty (#costs solServe));
      check ("Disjunction outlier i3 performed",
             List.exists (fn u => u = i3) (Vector.sub (#routes solServe, 0)))
    end

  (* ---- 6. Integration: RoutingSolver.solveWithSat, optimizeSubproblem & improveWithSat ---- *)

  fun testIntegrationAndLnsPolish () : unit =
    let
      (* 6-node cycle TSP: optimal cycle 0->1->2->3->4->5->0 has cost 12; crossing edges cost 10 *)
      val mat = [
        [ 0,  2, 10, 10, 10,  2],
        [ 2,  0,  2, 10, 10, 10],
        [10,  2,  0,  2, 10, 10],
        [10, 10,  2,  0,  2, 10],
        [10, 10, 10,  2,  0,  2],
        [ 2, 10, 10, 10,  2,  0]
      ]
      val (idx, mTsp) = distMatModel (1, 0, mat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val i4 = valOf (RoutingIndex.nodeToIndex (idx, 4))
      val i5 = valOf (RoutingIndex.nodeToIndex (idx, 5))

      (* 6a. RoutingSolver.solveWithSat with RoutingSat.satCallback *)
      val pSat : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.Automatic,
        metaheuristic = RoutingSolver.GreedyDescent,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.1,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 5,
        christofidesUseMinMatching = true,
        useCpSat = true,
        maxLsSteps = 100,
        maxSolutions = 20,
        seed = 0w1,
        limits = RoutingLimits.default
      }
      val solHook =
        RoutingSolver.solveWithSat (SOME (RoutingSat.satCallback RoutingSat.defaultOptions)) pSat mTsp
      val () = assertVerifiedOptimal ("solveWithSat + satCallback", mTsp, solHook)
      val () = eqInf ("solveWithSat exact optimum = 12", ii 12, #totalCost solHook)

      (* 6b. Evaluate a deliberately suboptimal scrambled tour [i1, i4, i2, i5, i3] (cost 2+10+10+10+10+10 = 52) *)
      val pZero : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.Automatic,
        metaheuristic = RoutingSolver.GreedyDescent,
        operators = RoutingSolver.allOperatorsOff,
        ils = NONE,
        glsLambda = 0.1,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 5,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 0,
        maxSolutions = 1,
        seed = 0w1,
        limits = RoutingLimits.default
      }
      val badSol = RoutingSolver.solveFromRoutes pZero (mTsp, Vector.fromList [[i1, i4, i2, i5, i3]])
      val () = assertVerifiedFeasible ("Initial suboptimal tour", mTsp, badSol)
      val () = eqInf ("Suboptimal tour cost = 52", ii 52, #totalCost badSol)

      val improved = RoutingSat.improveWithSat RoutingSat.defaultOptions (mTsp, badSol)
      val () = assertVerifiedOptimal ("improveWithSat polishes tour to optimal", mTsp, improved)
      val () = eqInf ("improveWithSat exact optimum = 12", ii 12, #totalCost improved)

      (* 6c. optimizeSubproblem freezes vehicle 0 and optimizes vehicle 1 only *)
      val cvrpMat = [
        [ 0,  2,  2,  2,  2,  2],
        [ 2,  0, 10,  2, 10, 10],
        [ 2, 10,  0, 10,  2, 10],
        [ 2,  2, 10,  0, 10, 10],
        [ 2, 10,  2, 10,  0,  2],
        [ 2, 10, 10, 10,  2,  0]
      ]
      val (idxC, mCvrp) = distMatModel (2, 0, cvrpMat)
      val c1 = valOf (RoutingIndex.nodeToIndex (idxC, 1))
      val c2 = valOf (RoutingIndex.nodeToIndex (idxC, 2))
      val c3 = valOf (RoutingIndex.nodeToIndex (idxC, 3))
      val c4 = valOf (RoutingIndex.nodeToIndex (idxC, 4))
      val c5 = valOf (RoutingIndex.nodeToIndex (idxC, 5))
      (* Vehicle 0 fixed at [c1, c3] (cost 2+2+2=6); vehicle 1 scrambled at [c2, c5, c4] (2+10+2+2=16 -> opt [c2, c4, c5] = 8) *)
      val initMulti = RoutingSolver.solveFromRoutes pZero (mCvrp, Vector.fromList [[c1, c3], [c2, c5, c4]])
      val () = assertVerifiedFeasible ("Initial 2-vehicle suboptimal", mCvrp, initMulti)
      val () = eqInf ("Initial 2-vehicle cost = 22", ii 22, #totalCost initMulti)
      val subOpt = RoutingSat.optimizeSubproblem RoutingSat.defaultOptions (mCvrp, initMulti, [1])
      val () = assertVerifiedFeasible ("optimizeSubproblem free=[1]", mCvrp, subOpt)
      val () = check ("Frozen vehicle 0 unchanged", Vector.sub (#routes subOpt, 0) = [c1, c3])
      val () = eqInf ("optimizeSubproblem improved cost to 14 (6 + 8)", ii 14, #totalCost subOpt)

      (* 6d. Edge cases: zero-visit model, bad config, out-of-range vehicle, strict limits *)
      val idx0 = RoutingIndex.create {numNodes = 1, numVehicles = 2, depot = 0}
      val m0 = RoutingModel.empty idx0
      val sol0 = RoutingSat.solveExact RoutingSat.defaultOptions m0
      val () = assertVerifiedOptimal ("Zero-visit model", m0, sol0)
      val () = eqInf ("Zero-visit totalCost = 0", z0, #totalCost sol0)

      val badCfgCaught =
        (ignore (RoutingSat.solveExact {limits = RoutingLimits.default, maxConflicts = 0, maxTimeSteps = 100} m0); false)
        handle RoutingError.Error {code = RoutingError.InvalidConfig, ...} => true
      val badVehCaught =
        (ignore (RoutingSat.optimizeSubproblem RoutingSat.defaultOptions (mCvrp, initMulti, [5])); false)
        handle RoutingError.Error {code = RoutingError.InvalidVehicle, ...} => true
      val tightLim : RoutingLimits.t = {
        maxNodes = 2,
        maxVehicles = 2,
        maxDimensions = 2,
        maxDisjunctions = 2,
        maxLsSteps = 100,
        maxSolutions = 10,
        maxIlsIters = 10,
        maxBytes = ii 65536
      }
      val limCaught =
        (ignore (RoutingSat.toCpModelWithLimits tightLim mTsp); false)
        handle RoutingError.Error {code = RoutingError.LimitExceeded, ...} => true
    in
      check ("maxConflicts <= 0 raises InvalidConfig", badCfgCaught);
      check ("out-of-range free vehicle raises InvalidVehicle", badVehCaught);
      check ("exceeded RoutingLimits raises LimitExceeded", limCaught)
    end

  val tests =
    Test.describe "math/routing/sat"
      [Test.it "metric-and-asymmetric-tsp-exact-vs-graph-exact" testMetricAndAsymmetricTsp,
       Test.it "cvrp-multi-vehicle-fixed-activation-costs" testCvrpWithFixedCosts,
       Test.it "vrptw-tight-soft-pwl-span-breaks-and-infeasible" testVrptwBreaksAndInfeasible,
       Test.it "pdptw-same-vehicle-precedence-lifo-fifo" testPdptw,
       Test.it "disjunctions-drop-penalties-and-cardinality" testDisjunctions,
       Test.it "solveWithSat-optimizeSubproblem-improveWithSat-and-guards" testIntegrationAndLnsPolish]
end

structure RoutingSatTestMain =
  Main (struct val name = "math/routing/sat" val tests = RoutingSatTest.tests end)
val () = RoutingSatTestMain.main ()
