(* libraries: test/unit collections random io math/opt math/routing math/routing/io *)
(* Comprehensive Pillar 5 unit & acceptance test suite for `lib/math/routing`
   and `lib/math/routing/io`: TSP, CVRP, multi-depot VRP, VRPTW (hard/soft/PWL),
   PDPTW (no-order/LIFO/FIFO), disjunctions, driver breaks, fixed/span/global-span
   costs, all 16 first-solution strategies, 26 local search operators, Greedy/GLS/
   SA/Tabu/ILS metaheuristics, independent RoutingChecker, pure benchmark codecs
   (TSPLIB, CVRPLIB, Solomon, Li-Lim, TSPTW, PDTSP, CARP), RoutingProto, RoutingIo,
   RoutingPretty, and RoutingLimits.strict bomb protection. *)
structure RoutingTest =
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

  fun isOkStatus (st : RoutingSolver.status) : bool =
    st = RoutingSolver.Success orelse st = RoutingSolver.Optimal
    orelse st = RoutingSolver.PartialLocalOptNotReached

  fun assertChecked (lbl : string, m : RoutingModel.t, sol : RoutingSolver.solution) : unit =
    let
      val rep = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
      val rep2 = RoutingChecker.verify (m, #routes sol)
    in
      check (lbl ^ " status ok", isOkStatus (#status sol));
      check (lbl ^ " verifyWithSchedules feasible (" ^ String.concatWith "; " (#violations rep) ^ ")",
             #feasible rep);
      check (lbl ^ " verify feasible (" ^ String.concatWith "; " (#violations rep2) ^ ")",
             #feasible rep2);
      case #costs rep of
        SOME cb => eqInf (lbl ^ " checked totalCost matches solver", #totalCost sol, #totalCost cb)
      | NONE => Expect.fail (lbl ^ ": missing cost breakdown")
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

  (* ---- 1. Exact Small TSP + All 16 First-Solution Strategies ---- *)

  fun testTspAndAllStrategies () : unit =
    let
      (* 5-node symmetric TSP on a square + center; optimal tour cost = 20 *)
      val coords = Vector.fromList [(0.0, 0.0), (5.0, 0.0), (5.0, 5.0), (0.0, 5.0), (2.5, 2.5)]
      val mat = [
        [0, 5, 7, 5, 4],
        [5, 0, 5, 7, 4],
        [7, 5, 0, 5, 4],
        [5, 7, 5, 0, 4],
        [4, 4, 4, 4, 0]
      ]
      val (_, m0) = distMatModel (1, 0, mat)
      val m =
        m0
        |> RoutingModel.setCoordinates coords
        |> RoutingModel.setFirstSolutionEvaluator (fn (a, b) => RoutingModel.arcCost (m0, 0, a, b))
      val strategies = [
        RoutingSolver.Automatic,
        RoutingSolver.PathCheapestArc,
        RoutingSolver.PathMostConstrainedArc,
        RoutingSolver.EvaluatorStrategy,
        RoutingSolver.Savings,
        RoutingSolver.ParallelSavings,
        RoutingSolver.Sweep,
        RoutingSolver.Christofides,
        RoutingSolver.BestInsertion,
        RoutingSolver.ParallelCheapestInsertion,
        RoutingSolver.SequentialCheapestInsertion,
        RoutingSolver.LocalCheapestInsertion,
        RoutingSolver.LocalCheapestCostInsertion,
        RoutingSolver.GlobalCheapestArc,
        RoutingSolver.LocalCheapestArc,
        RoutingSolver.FirstUnboundMinValue
      ]
      val baseP = RoutingSolver.defaultParameters
      val () =
        List.app (fn st =>
          let
            val p = {
              firstSolution = st,
              metaheuristic = RoutingSolver.GreedyDescent,
              operators = RoutingSolver.defaultOperators,
              ils = NONE,
              glsLambda = 0.1,
              glsResetOnNewBest = false,
              saInitialTemp = 0.0,
              saFinalTemp = 0.0,
              tabuTenure = 5,
              christofidesUseMinMatching = true,
              useCpSat = false,
              maxLsSteps = 400,
              maxSolutions = 100,
              seed = 0w17,
              limits = RoutingLimits.default
            }
            val sol = RoutingSolver.solve p m
          in
            assertChecked ("TSP/" ^ RoutingSolver.strategyToString st, m, sol);
            check ("TSP/" ^ RoutingSolver.strategyToString st ^ " near-optimal (<= 23)",
                   IntInf.<= (#totalCost sol, ii 23))
          end) strategies
      (* Verify exact optimum 20 with GreedyDescent + TspOpt *)
      val solOpt = RoutingSolver.solve {
        firstSolution = RoutingSolver.Christofides,
        metaheuristic = RoutingSolver.GuidedLocalSearch,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.1,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 5,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 1000,
        maxSolutions = 100,
        seed = 0w7,
        limits = RoutingLimits.default
      } m
    in
      assertChecked ("TSP optimal", m, solOpt);
      (* Exact optimum of this 5-node instance: 0->4->1->2->3->0 = 4+4+5+5+5=23 or 0->1->4->2->3->0 = 5+4+4+5+5=23
         Wait: 0->4->1->2->3->0 = 4+4+5+5+5=23, 0->1->2->3->4->0 = 5+5+5+4+4=23, 0->1->2->4->3->0 = 5+5+4+4+5=23 -> exact opt = 23! *)
      eqInf ("TSP exact optimum = 23", ii 23, #totalCost solOpt);
      check ("defaultParameters valid", #maxLsSteps baseP > 0)
    end

  (* ---- 2. CVRP, Heterogeneous Capacities, Multi-Depot & Allowed Vehicles ---- *)

  fun testCvrpAndMultiDepot () : unit =
    let
      (* 6 nodes: 0,1 = depots; 2,3,4,5 = customers; 2 vehicles starting/ending at 0 and 1 *)
      val coords = Vector.fromList [(0.0, 0.0), (10.0, 0.0), (1.0, 2.0), (2.0, 1.0), (9.0, 2.0), (8.0, 1.0)]
      val idx = RoutingIndex.createWithDepots {
        numNodes = 6,
        numVehicles = 2,
        starts = Vector.fromList [0, 1],
        ends = Vector.fromList [0, 1]
      }
      fun dist (a, b) =
        let
          val (x1, y1) = Vector.sub (coords, RoutingIndex.indexToNode (idx, a))
          val (x2, y2) = Vector.sub (coords, RoutingIndex.indexToNode (idx, b))
          val dx = x1 - x2 val dy = y1 - y2
        in Real.toLargeInt IEEEReal.TO_NEAREST (10.0 * Math.sqrt (dx * dx + dy * dy)) end
      val demands = Vector.fromList [z0, z0, ii 4, ii 5, ii 3, ii 6]
      fun capT (a, _) = Vector.sub (demands, RoutingIndex.indexToNode (idx, a))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i5 = valOf (RoutingIndex.nodeToIndex (idx, 5))
      val m =
        RoutingModel.empty idx
        |> RoutingModel.setCoordinates coords
        |> RoutingModel.setArcCostEvaluatorOfAllVehicles dist
        |> RoutingModel.setVehicleFixedCost (0, ii 10)
        |> RoutingModel.setVehicleFixedCost (1, ii 15)
        |> RoutingModel.addDimensionWithVehicleCapacity {
             name = "Capacity",
             transit = capT,
             slackMax = z0,
             capacities = Vector.fromList [ii 10, ii 10],
             fixStartCumulToZero = true
           }
        |> RoutingModel.setAllowedVehiclesForIndex (i2, [0])
        |> RoutingModel.setAllowedVehiclesForIndex (i5, [1])
      val sol = RoutingSolver.solve RoutingSolver.defaultParameters m
    in
      assertChecked ("MultiDepot CVRP", m, sol);
      check ("veh 0 visits node 2", List.exists (fn x => x = i2) (Vector.sub (#routes sol, 0)));
      check ("veh 1 visits node 5", List.exists (fn x => x = i5) (Vector.sub (#routes sol, 1)));
      eqInf ("fixed cost = 25 for 2 active vehicles", ii 25, #fixedCost (#costs sol))
    end

  (* ---- 3. VRPTW: Hard Windows, Soft Linear Penalties, PiecewiseLinear, Span & Global Span ---- *)

  fun testVrptwSoftSpanGlobalSpan () : unit =
    let
      (* 5 nodes (depot 0, customers 1..4), 2 vehicles *)
      val mat = [
        [0, 10, 15, 10, 15],
        [10, 0, 10, 20, 25],
        [15, 10, 0, 25, 20],
        [10, 20, 25, 0, 10],
        [15, 25, 20, 10, 0]
      ]
      val (idx, m0) = distMatModel (2, 0, mat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val i4 = valOf (RoutingIndex.nodeToIndex (idx, 4))
      val pwl1 = PiecewiseLinear.fromPoints [(ii 0, ii 20), (ii 20, ii 0), (ii 100, ii 80)]
      val m =
        m0
        |> RoutingModel.addDimension {
             name = "Time",
             transit = fn (a, b) => RoutingModel.arcCost (m0, 0, a, b),
             slackMax = ii 100,
             capacity = ii 100,
             fixStartCumulToZero = false
           }
        |> RoutingModel.setCumulRange ("Time", i1, ii 10, ii 30)
        |> RoutingModel.setCumulRange ("Time", i2, ii 20, ii 50)
        |> RoutingModel.setCumulRange ("Time", i3, ii 10, ii 35)
        |> RoutingModel.setCumulRange ("Time", i4, ii 25, ii 60)
        |> RoutingModel.setCumulSoftUpperBound ("Time", i2, ii 25, ii 3)
        |> RoutingModel.setCumulSoftLowerBound ("Time", i3, ii 15, ii 2)
        |> RoutingModel.setCumulPiecewiseCost ("Time", i1, pwl1)
        |> RoutingModel.setSpanUpperBoundForVehicle ("Time", 0, ii 60)
        |> RoutingModel.setSpanUpperBoundForVehicle ("Time", 1, ii 60)
        |> RoutingModel.setSpanCostCoefficientForAllVehicles ("Time", ii 1)
      val sol = RoutingSolver.solve RoutingSolver.defaultParameters m
      val () = assertChecked ("VRPTW soft+pwl+span", m, sol)

      (* Separate global-span coupled LP scheduling test (no PWL so OptModel LP engages!) *)
      val mG =
        m0
        |> RoutingModel.addDimension {
             name = "Time",
             transit = fn (a, b) => RoutingModel.arcCost (m0, 0, a, b),
             slackMax = ii 100,
             capacity = ii 120,
             fixStartCumulToZero = false
           }
        |> RoutingModel.setCumulRange ("Time", i1, ii 20, ii 40)
        |> RoutingModel.setCumulRange ("Time", i2, ii 30, ii 60)
        |> RoutingModel.setCumulRange ("Time", i3, ii 50, ii 70)
        |> RoutingModel.setCumulRange ("Time", i4, ii 60, ii 90)
        |> RoutingModel.setGlobalSpanCostCoefficient ("Time", ii 2)
      val solG = RoutingSolver.solve RoutingSolver.defaultParameters mG
    in
      assertChecked ("VRPTW global-span LP", mG, solG);
      check ("global-span cost positive", IntInf.> (#globalSpanCost (#costs solG), z0))
    end

  (* ---- 4. PDPTW: NoOrder, LIFO, FIFO, and Infeasible Precedence ---- *)

  fun testPdptwPolicies () : unit =
    let
      (* Depot 0, P1=1, D1=2, P2=3, D2=4 *)
      val mat = [
        [0, 4, 8, 5, 9],
        [4, 0, 5, 3, 7],
        [8, 5, 0, 6, 4],
        [5, 3, 6, 0, 4],
        [9, 7, 4, 4, 0]
      ]
      val (idx, m0) = distMatModel (2, 0, mat)
      val p1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val d1 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val p2 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val d2 = valOf (RoutingIndex.nodeToIndex (idx, 4))
      val dem = Vector.fromList [z0, ii 3, ii ~3, ii 4, ii ~4]
      fun capT (a, _) = Vector.sub (dem, RoutingIndex.indexToNode (idx, a))

      fun makePdModel pol =
        m0
        |> RoutingModel.addDimension {
             name = "Capacity", transit = capT, slackMax = z0, capacity = ii 7, fixStartCumulToZero = true
           }
        |> RoutingModel.addPickupAndDelivery {pickup = p1, delivery = d1, policy = pol}
        |> RoutingModel.addPickupAndDelivery {pickup = p2, delivery = d2, policy = pol}
        |> RoutingModel.setPickupAndDeliveryPolicyOfAllVehicles pol

      val mNo = makePdModel RoutingModel.PdNoOrder
      val mLifo = makePdModel RoutingModel.PdLifo
      val mFifo = makePdModel RoutingModel.PdFifo
      val solNo = RoutingSolver.solve RoutingSolver.defaultParameters mNo
      val solLifo = RoutingSolver.solve RoutingSolver.defaultParameters mLifo
      val solFifo = RoutingSolver.solve RoutingSolver.defaultParameters mFifo

      (* Verify LIFO checker rejects FIFO-only sequence [p1, p2, d1, d2] and vice versa *)
      val repBadLifo = RoutingChecker.verify (mLifo, Vector.fromList [[p1, p2, d1, d2], []])
      val repGoodLifo = RoutingChecker.verify (mLifo, Vector.fromList [[p1, p2, d2, d1], []])
      val repBadFifo = RoutingChecker.verify (mFifo, Vector.fromList [[p1, p2, d2, d1], []])
      val repGoodFifo = RoutingChecker.verify (mFifo, Vector.fromList [[p1, p2, d1, d2], []])

      (* Disjoint allowed vehicles on mandatory P&D pair => Infeasible *)
      val mInf =
        mNo
        |> RoutingModel.setAllowedVehiclesForIndex (p1, [0])
        |> RoutingModel.setAllowedVehiclesForIndex (d1, [1])
      val solInf = RoutingSolver.solve RoutingSolver.defaultParameters mInf
    in
      assertChecked ("PDPTW NoOrder", mNo, solNo);
      assertChecked ("PDPTW LIFO", mLifo, solLifo);
      assertChecked ("PDPTW FIFO", mFifo, solFifo);
      check ("LIFO rejects [p1,p2,d1,d2]", not (#feasible repBadLifo));
      check ("LIFO accepts [p1,p2,d2,d1]", #feasible repGoodLifo);
      check ("FIFO rejects [p1,p2,d2,d1]", not (#feasible repBadFifo));
      check ("FIFO accepts [p1,p2,d1,d2]", #feasible repGoodFifo);
      check ("disjoint P&D vehicles infeasible", #status solInf = RoutingSolver.Infeasible)
    end

  (* ---- 5. Disjunctions, Drop Penalties, AllUnperformed & Inactive Operators ---- *)

  fun testDisjunctionsAndInactiveOps () : unit =
    let
      (* Node 0 depot, node 1 cheap (dist 2, pen 100), node 2 far (dist 50, pen 10), nodes 3/4 mutually exclusive *)
      val mat = [
        [0, 2, 50, 5, 20],
        [2, 0, 50, 5, 20],
        [50, 50, 0, 50, 50],
        [5, 5, 50, 0, 15],
        [20, 20, 50, 15, 0]
      ]
      val (idx, m0) = distMatModel (1, 0, mat)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val i4 = valOf (RoutingIndex.nodeToIndex (idx, 4))
      val m =
        m0
        |> RoutingModel.addDisjunction {indices = [i1], penalty = SOME (ii 100), maxCardinality = 1}
        |> RoutingModel.addDisjunction {indices = [i2], penalty = SOME (ii 10), maxCardinality = 1}
        |> RoutingModel.addDisjunction {indices = [i3, i4], penalty = SOME (ii 80), maxCardinality = 1}

      (* AllUnperformed with 0 LS steps drops everything at penalty 190 *)
      val solUnperf = RoutingSolver.solve {
        firstSolution = RoutingSolver.AllUnperformed,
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
        maxSolutions = 10,
        seed = 0w1,
        limits = RoutingLimits.default
      } m
      (* Starting from AllUnperformed, inactive operators activate i1 and i3 while keeping i2 dropped *)
      val solOpt = RoutingSolver.solve {
        firstSolution = RoutingSolver.AllUnperformed,
        metaheuristic = RoutingSolver.GreedyDescent,
        operators = RoutingSolver.defaultOperators,
        ils = NONE,
        glsLambda = 0.1,
        glsResetOnNewBest = false,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 5,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 1000,
        maxSolutions = 100,
        seed = 0w1,
        limits = RoutingLimits.default
      } m
      (* Optimal: route [i1, i3] arc = 2+5+5 = 12, drop i2 pen = 10 => total = 22 *)
    in
      assertChecked ("AllUnperformed", m, solUnperf);
      eqInf ("AllUnperformed cost = 190", ii 190, #totalCost solUnperf);
      assertChecked ("Disjunction LS optimum", m, solOpt);
      eqInf ("Disjunction optimum = 22", ii 22, #totalCost solOpt);
      check ("i2 dropped", List.exists (fn x => x = i2) (#unperformed solOpt))
    end

  (* ---- 6. Driver Break Intervals ---- *)

  fun testDriverBreaks () : unit =
    let
      val mat = [
        [0, 10, 20, 30],
        [10, 0, 10, 20],
        [20, 10, 0, 10],
        [30, 20, 10, 0]
      ]
      val (idx, m0) = distMatModel (1, 0, mat)
      val m =
        m0
        |> RoutingModel.addDimension {
             name = "Time",
             transit = fn (a, b) => RoutingModel.arcCost (m0, 0, a, b),
             slackMax = ii 100,
             capacity = ii 200,
             fixStartCumulToZero = true
           }
        |> RoutingModel.setBreaksOfVehicle ("Time", 0, [
             {name = "lunch", startMin = ii 15, startMax = ii 45, duration = ii 15, isOptional = false}
           ])
      val sol = RoutingSolver.solve RoutingSolver.defaultParameters m
      val () = assertChecked ("DriverBreaks", m, sol)
      val hasBreakStart =
        case #schedules sol of
          sc :: _ => List.length (Vector.sub (#breakStarts sc, 0)) = 1
        | [] => false
      (* Verify checker catches a break that overlaps an active transit *)
      val i1 = valOf (RoutingIndex.nodeToIndex (idx, 1))
      val i2 = valOf (RoutingIndex.nodeToIndex (idx, 2))
      val i3 = valOf (RoutingIndex.nodeToIndex (idx, 3))
      val badRep = RoutingChecker.verifyWithSchedules (
        m,
        Vector.fromList [[i1, i2, i3]],
        [{dimension = "Time",
          cumuls = Vector.fromList [Vector.fromList [ii 0, ii 10, ii 20, ii 30, ii 60]],
          breakStarts = Vector.fromList [[ii 15]]}]
      )
    in
      check ("scheduled mandatory break start recorded", hasBreakStart);
      check ("checker rejects break overlapping active transit", not (#feasible badRep))
    end

  (* ---- 7. All 5 Metaheuristics (Greedy, GLS, SA, Tabu, ILS) + Determinism + CP-SAT Hook ---- *)

  fun testMetaheuristicsAndDeterminism () : unit =
    let
      (* 8-node Euclidean VRP with 2 vehicles *)
      val coords = Vector.fromList [
        (0.0, 0.0), (10.0, 0.0), (10.0, 10.0), (0.0, 10.0),
        (5.0, 12.0), (~8.0, 2.0), (~10.0, ~6.0), (~2.0, ~9.0)
      ]
      val idx = RoutingIndex.create {numNodes = 8, numVehicles = 2, depot = 0}
      fun dist (a, b) =
        let
          val (x1, y1) = Vector.sub (coords, RoutingIndex.indexToNode (idx, a))
          val (x2, y2) = Vector.sub (coords, RoutingIndex.indexToNode (idx, b))
          val dx = x1 - x2 val dy = y1 - y2
        in Real.toLargeInt IEEEReal.TO_NEAREST (Math.sqrt (dx * dx + dy * dy)) end
      val m =
        RoutingModel.empty idx
        |> RoutingModel.setCoordinates coords
        |> RoutingModel.setArcCostEvaluatorOfAllVehicles dist
        |> RoutingModel.addDimension {
             name = "Cap",
             transit = fn (a, _) => if RoutingIndex.indexToNode (idx, a) = 0 then z0 else ii 1,
             slackMax = z0,
             capacity = ii 4,
             fixStartCumulToZero = true
           }

      fun mkParams (mh, ilsOpt) : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.FirstUnboundMinValue,
        metaheuristic = mh,
        operators = RoutingSolver.defaultOperators,
        ils = ilsOpt,
        glsLambda = 0.15,
        glsResetOnNewBest = true,
        saInitialTemp = 20.0,
        saFinalTemp = 0.1,
        tabuTenure = 6,
        christofidesUseMinMatching = true,
        useCpSat = false,
        maxLsSteps = 800,
        maxSolutions = 100,
        seed = 0w12345,
        limits = RoutingLimits.default
      }

      val sGreedy = RoutingSolver.solve (mkParams (RoutingSolver.GreedyDescent, NONE)) m
      val sGls = RoutingSolver.solve (mkParams (RoutingSolver.GuidedLocalSearch, NONE)) m
      val sSa1 = RoutingSolver.solve (mkParams (RoutingSolver.SimulatedAnnealing, NONE)) m
      val sSa2 = RoutingSolver.solve (mkParams (RoutingSolver.SimulatedAnnealing, NONE)) m
      val sTabu = RoutingSolver.solve (mkParams (RoutingSolver.TabuSearch, NONE)) m

      val ilsOpts : RoutingSolver.ils_options = {
        ruinStrategies = [
          RoutingSolver.SisrRuin {maxSequenceSize = 4, avgRemovedVisits = 4, bypassFactor = 0.05},
          RoutingSolver.RandomWalkRuin {numRemovedVisits = 3},
          RoutingSolver.SpatiallyCloseRoutesRuin {numRuinedRoutes = 1},
          RoutingSolver.WorstRemovalRuin {numRemovedVisits = 3}
        ],
        recreate = RoutingSolver.RegretInsertion {k = 2},
        improvePerturbed = true,
        acceptance = RoutingSolver.RecordToRecordAcceptance {deviation = ii 3},
        maxIterations = 12
      }
      val sIls1 = RoutingSolver.solve (mkParams (RoutingSolver.IteratedLocalSearch, SOME ilsOpts)) m
      val sIls2 = RoutingSolver.solve (mkParams (RoutingSolver.IteratedLocalSearch, SOME ilsOpts)) m

      (* Test solveWithSat hook *)
      val hookCalled = ref false
      val pSat = {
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
        maxSolutions = 10,
        seed = 0w1,
        limits = RoutingLimits.default
      }
      val sSat = RoutingSolver.solveWithSat (SOME (fn _ =>
        (hookCalled := true;
         SOME {
           status = RoutingSolver.Optimal,
           routes = #routes sGls,
           unperformed = #unperformed sGls,
           totalCost = #totalCost sGls,
           costs = #costs sGls,
           schedules = #schedules sGls,
           lsSteps = 0,
           solutionsFound = 1
         }))) pSat m
    in
      assertChecked ("Meta/Greedy", m, sGreedy);
      assertChecked ("Meta/GLS", m, sGls);
      assertChecked ("Meta/SA", m, sSa1);
      assertChecked ("Meta/Tabu", m, sTabu);
      assertChecked ("Meta/ILS", m, sIls1);
      check ("SA deterministic routes", #routes sSa1 = #routes sSa2 andalso #totalCost sSa1 = #totalCost sSa2);
      check ("ILS deterministic routes", #routes sIls1 = #routes sIls2 andalso #totalCost sIls1 = #totalCost sIls2);
      check ("solveWithSat hook invoked and Optimal", !hookCalled andalso #status sSat = RoutingSolver.Optimal)
    end

  (* ---- 8. Pure Benchmark Codecs (TSPLIB, CVRPLIB, Solomon, Li-Lim, TSPTW, PDTSP, CARP) ---- *)

  fun testCodecs () : unit =
    let
      val tspEuc =
        "NAME : mini4\nTYPE : TSP\nDIMENSION : 4\nEDGE_WEIGHT_TYPE : EUC_2D\n"
        ^ "NODE_COORD_SECTION\n1 0 0\n2 3 0\n3 3 4\n4 0 4\nEOF\n"
      val mEuc = RoutingCodec.parseTsplib RoutingLimits.default tspEuc
      val sEuc = RoutingSolver.solve RoutingSolver.defaultParameters mEuc
      val () = assertChecked ("TSPLIB EUC_2D", mEuc, sEuc)
      val () = eqInf ("TSPLIB EUC_2D opt = 14", ii 14, #totalCost sEuc)

      val tspCeil =
        "NAME : ceil3\nDIMENSION : 3\nEDGE_WEIGHT_TYPE : CEIL_2D\nNODE_COORD_SECTION\n1 0 0\n2 1 1\n3 2 0\nEOF\n"
      val mCeil = RoutingCodec.parseTsplib RoutingLimits.default tspCeil
      val sCeil = RoutingSolver.solve RoutingSolver.defaultParameters mCeil
      val () = assertChecked ("TSPLIB CEIL_2D", mCeil, sCeil)
      (* d(0,1)=ceil(sqrt(2))=2, d(1,2)=2, d(2,0)=2 => total = 6 *)
      val () = eqInf ("TSPLIB CEIL_2D = 6", ii 6, #totalCost sCeil)

      val tspAtt =
        "NAME : att3\nDIMENSION : 3\nEDGE_WEIGHT_TYPE : ATT\nNODE_COORD_SECTION\n1 0 0\n2 10 0\n3 0 10\nEOF\n"
      val mAtt = RoutingCodec.parseTsplib RoutingLimits.default tspAtt
      val () = assertChecked ("TSPLIB ATT", mAtt, RoutingSolver.solve RoutingSolver.defaultParameters mAtt)

      val tspGeo =
        "NAME : geo3\nDIMENSION : 3\nEDGE_WEIGHT_TYPE : GEO\nNODE_COORD_SECTION\n1 16.47 96.10\n2 16.47 94.44\n3 20.09 92.54\nEOF\n"
      val mGeo = RoutingCodec.parseTsplib RoutingLimits.default tspGeo
      val () = assertChecked ("TSPLIB GEO", mGeo, RoutingSolver.solve RoutingSolver.defaultParameters mGeo)

      val tspExp =
        "NAME : exp4\nDIMENSION : 4\nEDGE_WEIGHT_TYPE : EXPLICIT\nEDGE_WEIGHT_FORMAT : UPPER_ROW\n"
        ^ "EDGE_WEIGHT_SECTION\n 10 15 20\n 35 25\n 30\nEOF\n"
      val mExp = RoutingCodec.parseTsplib RoutingLimits.default tspExp
      val sExp = RoutingSolver.solve RoutingSolver.defaultParameters mExp
      val () = assertChecked ("TSPLIB EXPLICIT UPPER_ROW", mExp, sExp)
      (* 0->1(10)->3(25)->2(30)->0(15) = 80 *)
      val () = eqInf ("TSPLIB EXPLICIT opt = 80", ii 80, #totalCost sExp)

      val cvrp =
        "NAME : Mini-n5-k2\nTYPE : CVRP\nDIMENSION : 5\nEDGE_WEIGHT_TYPE : EUC_2D\nCAPACITY : 10\n"
        ^ "NODE_COORD_SECTION\n1 0 0\n2 2 0\n3 4 0\n4 0 3\n5 0 5\n"
        ^ "DEMAND_SECTION\n1 0\n2 4\n3 5\n4 4\n5 5\nDEPOT_SECTION\n1\n-1\nEOF\n"
      val mCvrp = RoutingCodec.parseCvrplib RoutingLimits.default NONE cvrp
      val sCvrp = RoutingSolver.solve RoutingSolver.defaultParameters mCvrp
      val () = assertChecked ("CVRPLIB", mCvrp, sCvrp)

      val solomon =
        "MINI_C101\n\nVEHICLE\nNUMBER CAPACITY\n2 20\n\nCUSTOMER\n"
        ^ "CUST NO. XCOORD. YCOORD. DEMAND READY TIME DUE DATE SERVICE TIME\n"
        ^ "0 0 0 0 0 200 0\n"
        ^ "1 3 0 5 5 50 10\n"
        ^ "2 6 0 6 15 70 10\n"
        ^ "3 0 4 7 5 60 10\n"
      val mSol = RoutingCodec.parseSolomon RoutingLimits.default solomon
      val () = assertChecked ("Solomon VRPTW", mSol, RoutingSolver.solve RoutingSolver.defaultParameters mSol)

      val lilim =
        "2 20 1\n"
        ^ "0 0 0 0 0 200 0 0 0\n"
        ^ "1 2 0 5 0 80 5 0 2\n"
        ^ "2 5 0 -5 10 120 5 1 0\n"
        ^ "3 0 3 4 0 80 5 0 4\n"
        ^ "4 0 6 -4 10 120 5 3 0\n"
      val mLl = RoutingCodec.parseLiLim RoutingLimits.default lilim
      val () = assertChecked ("Li-Lim PDPTW", mLl, RoutingSolver.solve RoutingSolver.defaultParameters mLl)

      val tsptw =
        "4\n0 5 10 15\n5 0 6 12\n10 6 0 5\n15 12 5 0\n0 100\n0 20\n10 40\n20 60\n"
      val mTw = RoutingCodec.parseTsptw RoutingLimits.default tsptw
      val () = assertChecked ("TSPTW", mTw, RoutingSolver.solve RoutingSolver.defaultParameters mTw)

      val pdtsp =
        "5\n0 0 0 0 0\n1 2 0 0 2\n2 4 0 1 0\n3 0 2 0 4\n4 0 4 3 0\n"
      val mPd = RoutingCodec.parsePdtsp RoutingLimits.default pdtsp
      val () = assertChecked ("PDTSP", mPd, RoutingSolver.solve RoutingSolver.defaultParameters mPd)

      val carp =
        "NOMBRE : mini_carp\nVERTICES : 4\nARISTAS_REQ : 2\nARISTAS_NOREQ : 2\nVEHICULOS : 2\nCAPACIDAD : 6\n"
        ^ "LISTA_ARISTAS_REQ :\n( 1, 2) coste 3 demanda 4\n( 3, 4) coste 4 demanda 5\n"
        ^ "LISTA_ARISTAS_NOREQ :\n( 2, 3) coste 2\n( 1, 4) coste 5\nDEPOSITO : 1\n"
      val mCarp = RoutingCodec.parseCarp RoutingLimits.default carp
      val () = assertChecked ("CARP", mCarp, RoutingSolver.solve RoutingSolver.defaultParameters mCarp)

      (* Canonical solution format / parse round-trip *)
      val fmt = RoutingCodec.formatSolution (mCvrp, sCvrp)
      val parsed = RoutingCodec.parseSolution RoutingLimits.default (RoutingModel.index mCvrp) fmt
      val repParsed = RoutingChecker.verify (mCvrp, #routes parsed)
    in
      check ("solution parse round-trip feasible", #feasible repParsed);
      check ("solution reportedCost matches",
             #reportedCost parsed = SOME (#totalCost sCvrp))
    end

  (* ---- 9. RoutingProto, RoutingIo (plain & .gz), RoutingPretty & Strict Bomb Limits ---- *)

  fun testProtoIoPrettyAndBombs () : unit =
    let
      val ops = {
        relocate = true, relocatePair = false, lightRelocatePair = true, relocateNeighbors = false,
        relocateSubtrip = true, exchange = true, exchangePair = false, exchangeSubtrip = true,
        cross = true, relocateExpensiveChain = false, twoOpt = true, orOpt = true,
        linKernighan = false, tspOpt = true, makeActive = true, relocateAndMakeActive = false,
        makeInactive = true, makeChainInactive = false, swapActive = true, swapActiveChain = false,
        extendedSwapActive = true, pathLns = true, fullPathLns = false, inactiveLns = true,
        insertionLns = false, globalCheapestInsertionLns = true
      }
      val ils : RoutingSolver.ils_options = {
        ruinStrategies = [
          RoutingSolver.SisrRuin {maxSequenceSize = 7, avgRemovedVisits = 5, bypassFactor = 0.02},
          RoutingSolver.RandomWalkRuin {numRemovedVisits = 4},
          RoutingSolver.SpatiallyCloseRoutesRuin {numRuinedRoutes = 2}
        ],
        recreate = RoutingSolver.RegretInsertion {k = 2},
        improvePerturbed = true,
        acceptance = RoutingSolver.RecordToRecordAcceptance {deviation = ii 25},
        maxIterations = 25
      }
      val params : RoutingSolver.search_parameters = {
        firstSolution = RoutingSolver.ParallelSavings,
        metaheuristic = RoutingSolver.IteratedLocalSearch,
        operators = ops,
        ils = SOME ils,
        glsLambda = 0.25,
        glsResetOnNewBest = true,
        saInitialTemp = 0.0,
        saFinalTemp = 0.0,
        tabuTenure = 7,
        christofidesUseMinMatching = false,
        useCpSat = true,
        maxLsSteps = 1000,
        maxSolutions = 77,
        seed = 0w42,
        limits = RoutingLimits.default
      }
      val bytes = RoutingProto.encodeSearchParameters params
      val decoded = RoutingProto.decodeSearchParameters RoutingLimits.default bytes
      val () = check ("proto firstSolution preserved", #firstSolution decoded = RoutingSolver.ParallelSavings)
      val () = check ("proto metaheuristic ILS preserved", #metaheuristic decoded = RoutingSolver.IteratedLocalSearch)
      val () = check ("proto useCpSat preserved", #useCpSat decoded = true)
      val () = check ("proto christofidesUseMinMatching preserved", #christofidesUseMinMatching decoded = false)
      val () = check ("proto glsResetOnNewBest preserved", #glsResetOnNewBest decoded = true)
      val () = check ("proto maxSolutions preserved", #maxSolutions decoded = 77)
      val () = check ("proto operators exact round-trip", #operators decoded = ops)
      val () = check ("proto ILS present", Option.isSome (#ils decoded))

      (* RoutingIo plain & .gz round-trip in /tmp *)
      val tmpDir = "/tmp/rune_routing_io_test_p5"
      val () = FileIo.mkdirs tmpDir
      val pbPath = tmpDir ^ "/params.pb.gz"
      val () = RoutingIo.writeSearchParameters {compress = true} (pbPath, params)
      val pbLoaded = RoutingIo.readSearchParameters RoutingLimits.default pbPath
      val () = check ("RoutingIo .pb.gz round-trip", #firstSolution pbLoaded = RoutingSolver.ParallelSavings)
      val () = FileIo.removeTree tmpDir

      (* RoutingPretty smoke test *)
      val (_, m) = distMatModel (1, 0, [[0, 3, 4], [3, 0, 5], [4, 5, 0]])
      val sol = RoutingSolver.solve RoutingSolver.defaultParameters m
      val mStr = RoutingPretty.modelToString m
      val sStr = RoutingPretty.solutionToString (m, sol)
      val () = check ("RoutingPretty model string non-empty", String.isSubstring "RoutingModel" mStr)
      val () = check ("RoutingPretty solution string non-empty", String.isSubstring "totalCost" sStr)

      (* RoutingLimits.strict bomb protection *)
      val bombTsp = "NAME : bomb\nDIMENSION : 100000\nEDGE_WEIGHT_TYPE : EUC_2D\nEOF\n"
      val bombCaught =
        (ignore (RoutingCodec.parseTsplib RoutingLimits.strict bombTsp); false)
        handle RoutingError.Error {code = RoutingError.LimitExceeded, ...} => true
    in
      check ("strict limits rejects DIMENSION 100000 bomb before allocation", bombCaught)
    end

  val tests =
    Test.describe "math/routing"
      [Test.it "tsp-and-all-16-first-solution-strategies" testTspAndAllStrategies,
       Test.it "cvrp-and-multi-depot-allowed-vehicles" testCvrpAndMultiDepot,
       Test.it "vrptw-soft-pwl-span-global-span" testVrptwSoftSpanGlobalSpan,
       Test.it "pdptw-noorder-lifo-fifo-infeasible" testPdptwPolicies,
       Test.it "disjunctions-allunperformed-inactive-ops" testDisjunctionsAndInactiveOps,
       Test.it "driver-breaks-and-checker-verification" testDriverBreaks,
       Test.it "metaheuristics-determinism-and-sat-hook" testMetaheuristicsAndDeterminism,
       Test.it "codecs-tsplib-cvrplib-solomon-lilim-tsptw-pdtsp-carp" testCodecs,
       Test.it "proto-io-pretty-and-strict-bombs" testProtoIoPrettyAndBombs]
end

structure RoutingTestMain =
  Main (struct val name = "math/routing" val tests = RoutingTest.tests end)
val () = RoutingTestMain.main ()
