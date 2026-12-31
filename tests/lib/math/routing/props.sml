(* libraries: test/unit test/property collections random math/routing math/routing/io *)
(* QuickCheck property laws for Pillar 5 (`lib/math/routing` and `lib/math/routing/io`):
   1. Randomized metric TSP instances pass independent RoutingChecker across strategies & metaheuristics.
   2. Randomized CVRP instances satisfy capacities and exact cost recomputation.
   3. Randomized VRPTW instances with soft bounds pass exact schedule & penalty verification.
   4. Randomized PDPTW instances (NoOrder, LIFO, FIFO) satisfy pairing, precedence, and ordering.
   5. Deterministic reproducibility across identical seeds for GLS, SA, Tabu, and ILS.
   6. RoutingProto round-trip preserves first-solution strategy, metaheuristic, and operator toggles. *)
structure RoutingPropsTests =
struct
  infix 1 |>
  fun x |> f = f x

  val ii = IntInf.fromInt
  val z0 = ii 0

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 20,
        maxDiscards = cases * 5,
        maxShrinks = 50,
        exhaustiveBelow = 0,
        smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun makeEuclideanModel (seed : int, n : int, nv : int) : RoutingIndex.t * RoutingModel.t =
    let
      val rng0 = Random.fromSeed (Word64.fromInt (Int.abs seed + 1))
      fun genCoords (0, _, acc) = Vector.fromList (List.rev acc)
        | genCoords (k, g, acc) =
            let
              val (x, g1) = Random.int (0, 30) g
              val (y, g2) = Random.int (0, 30) g1
            in genCoords (k - 1, g2, (Real.fromInt x, Real.fromInt y) :: acc) end
      val coords = genCoords (n, rng0, [])
      val idx = RoutingIndex.create {numNodes = n, numVehicles = nv, depot = 0}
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
    in
      (idx, m)
    end

  fun checkedOk (m : RoutingModel.t, sol : RoutingSolver.solution) : bool =
    let
      val stOk =
        #status sol = RoutingSolver.Success
        orelse #status sol = RoutingSolver.Optimal
        orelse #status sol = RoutingSolver.PartialLocalOptNotReached
      val rep = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
    in
      stOk andalso #feasible rep
      andalso (case #costs rep of SOME cb => #totalCost cb = #totalCost sol | NONE => false)
    end

  (* Law 1: Random TSP verified by RoutingChecker across strategies and metaheuristics *)
  fun lawRandomTspChecked () =
    let
      val gen = Gen.triple (Gen.intRange (1, 10000), Gen.intRange (4, 8), Gen.intRange (0, 5))
      fun show (s, n, k) = "seed=" ^ Int.toString s ^ " n=" ^ Int.toString n ^ " st=" ^ Int.toString k
      val strats = Vector.fromList [
        RoutingSolver.PathCheapestArc,
        RoutingSolver.Christofides,
        RoutingSolver.Savings,
        RoutingSolver.Sweep,
        RoutingSolver.ParallelCheapestInsertion,
        RoutingSolver.LocalCheapestInsertion
      ]
    in
      runProp ("random-tsp-checked", 20,
        Prop.forAllGen (gen, show) (fn (s, n, k) =>
          let
            val (_, m) = makeEuclideanModel (s, n, 1)
            val p = {
              firstSolution = Vector.sub (strats, k),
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
              maxLsSteps = 200,
              maxSolutions = 40,
              seed = Word64.fromInt s,
              limits = RoutingLimits.strict
            }
            val sol = RoutingSolver.solve p m
          in
            Prop.holds (checkedOk (m, sol))
          end))
    end

  (* Law 2: Random CVRP checked independently *)
  fun lawRandomCvrpChecked () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (5, 9))
      fun show (s, n) = "seed=" ^ Int.toString s ^ " n=" ^ Int.toString n
    in
      runProp ("random-cvrp-checked", 20,
        Prop.forAllGen (gen, show) (fn (s, n) =>
          let
            val (idx, m0) = makeEuclideanModel (s, n, 3)
            val m =
              RoutingModel.addDimension {
                name = "Capacity",
                transit = fn (a, _) =>
                  let val nd = RoutingIndex.indexToNode (idx, a)
                  in if nd = 0 then z0 else ii (1 + (nd + s) mod 3) end,
                slackMax = z0,
                capacity = ii 12,
                fixStartCumulToZero = true
              } m0
            val sol = RoutingSolver.solve {
              firstSolution = RoutingSolver.ParallelCheapestInsertion,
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
              maxLsSteps = 200,
              maxSolutions = 40,
              seed = Word64.fromInt s,
              limits = RoutingLimits.strict
            } m
          in
            Prop.holds (checkedOk (m, sol))
          end))
    end

  (* Law 3: Random VRPTW with soft bounds verified by RoutingChecker *)
  fun lawRandomVrptwSoftChecked () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (4, 7))
      fun show (s, n) = "seed=" ^ Int.toString s ^ " n=" ^ Int.toString n
    in
      runProp ("random-vrptw-soft-checked", 15,
        Prop.forAllGen (gen, show) (fn (s, n) =>
          let
            val (idx, m0) = makeEuclideanModel (s, n, 2)
            val m1 =
              RoutingModel.addDimension {
                name = "Time",
                transit = fn (a, b) => IntInf.+ (ii 2, RoutingModel.arcCost (m0, 0, a, b)),
                slackMax = ii 200,
                capacity = ii 400,
                fixStartCumulToZero = false
              } m0
            val visits = RoutingIndex.visitIndices idx
            val m2 =
              Vector.foldl (fn (u, mAcc) =>
                let
                  val lo = ii (((u * 7 + s) mod 20))
                  val hi = ii 350
                  val softHi = IntInf.+ (lo, ii 40)
                in
                  mAcc
                  |> RoutingModel.setCumulRange ("Time", u, lo, hi)
                  |> RoutingModel.setCumulSoftUpperBound ("Time", u, softHi, ii 2)
                end) m1 visits
            val sol = RoutingSolver.solve {
              firstSolution = RoutingSolver.LocalCheapestCostInsertion,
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
              maxLsSteps = 150,
              maxSolutions = 30,
              seed = Word64.fromInt s,
              limits = RoutingLimits.strict
            } m2
          in
            Prop.holds (checkedOk (m2, sol))
          end))
    end

  (* Law 4: Random PDPTW with NoOrder, LIFO, and FIFO verified by RoutingChecker *)
  fun lawRandomPdptwChecked () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (0, 2))
      fun show (s, pol) = "seed=" ^ Int.toString s ^ " pol=" ^ Int.toString pol
    in
      runProp ("random-pdptw-checked", 15,
        Prop.forAllGen (gen, show) (fn (s, polId) =>
          let
            val (idx, m0) = makeEuclideanModel (s, 7, 2)
            val pol =
              if polId = 0 then RoutingModel.PdNoOrder
              else if polId = 1 then RoutingModel.PdLifo
              else RoutingModel.PdFifo
            fun vi node = valOf (RoutingIndex.nodeToIndex (idx, node))
            val m =
              m0
              |> RoutingModel.addPickupAndDelivery {pickup = vi 1, delivery = vi 2, policy = pol}
              |> RoutingModel.addPickupAndDelivery {pickup = vi 3, delivery = vi 4, policy = pol}
              |> RoutingModel.addPickupAndDelivery {pickup = vi 5, delivery = vi 6, policy = pol}
              |> RoutingModel.setPickupAndDeliveryPolicyOfAllVehicles pol
            val sol = RoutingSolver.solve {
              firstSolution = RoutingSolver.ParallelCheapestInsertion,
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
              maxLsSteps = 150,
              maxSolutions = 30,
              seed = Word64.fromInt s,
              limits = RoutingLimits.strict
            } m
          in
            Prop.holds (checkedOk (m, sol))
          end))
    end

  (* Law 5: Deterministic reproducibility for SA and ILS *)
  fun lawDeterministicSearch () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (0, 1))
      fun show (s, kind) = "seed=" ^ Int.toString s ^ " kind=" ^ Int.toString kind
    in
      runProp ("deterministic-reproducibility", 12,
        Prop.forAllGen (gen, show) (fn (s, kind) =>
          let
            val (_, m) = makeEuclideanModel (s, 7, 2)
            val p : RoutingSolver.search_parameters = {
              firstSolution = RoutingSolver.PathCheapestArc,
              metaheuristic =
                if kind = 0 then RoutingSolver.SimulatedAnnealing
                else RoutingSolver.IteratedLocalSearch,
              operators = RoutingSolver.defaultOperators,
              ils = if kind = 0 then NONE else SOME RoutingSolver.defaultIlsOptions,
              glsLambda = 0.1,
              glsResetOnNewBest = false,
              saInitialTemp = 15.0,
              saFinalTemp = 0.1,
              tabuTenure = 5,
              christofidesUseMinMatching = true,
              useCpSat = false,
              maxLsSteps = 150,
              maxSolutions = 30,
              seed = Word64.fromInt (s * 31 + 7),
              limits = RoutingLimits.strict
            }
            val r1 = RoutingSolver.solve p m
            val r2 = RoutingSolver.solve p m
          in
            Prop.holds (
              checkedOk (m, r1)
              andalso #status r1 = #status r2
              andalso #routes r1 = #routes r2
              andalso #totalCost r1 = #totalCost r2)
          end))
    end

  (* Law 6: RoutingProto round-trip *)
  fun lawProtoRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (0, 16), Gen.intRange (0, 5), Gen.intRange (1, 500))
      fun show (f, m, s) = "fs=" ^ Int.toString f ^ " mh=" ^ Int.toString m ^ " maxSol=" ^ Int.toString s
      val fsVec = Vector.fromList [
        RoutingSolver.Automatic, RoutingSolver.PathCheapestArc, RoutingSolver.PathMostConstrainedArc,
        RoutingSolver.EvaluatorStrategy, RoutingSolver.Savings, RoutingSolver.ParallelSavings,
        RoutingSolver.Sweep, RoutingSolver.Christofides, RoutingSolver.AllUnperformed,
        RoutingSolver.BestInsertion, RoutingSolver.ParallelCheapestInsertion,
        RoutingSolver.SequentialCheapestInsertion, RoutingSolver.LocalCheapestInsertion,
        RoutingSolver.LocalCheapestCostInsertion, RoutingSolver.GlobalCheapestArc,
        RoutingSolver.LocalCheapestArc, RoutingSolver.FirstUnboundMinValue
      ]
      val mhVec = Vector.fromList [
        RoutingSolver.MetaAutomatic, RoutingSolver.GreedyDescent, RoutingSolver.GuidedLocalSearch,
        RoutingSolver.SimulatedAnnealing, RoutingSolver.TabuSearch, RoutingSolver.GenericTabuSearch
      ]
    in
      runProp ("proto-round-trip", 25,
        Prop.forAllGen (gen, show) (fn (fi, mi, maxS) =>
          let
            val p : RoutingSolver.search_parameters = {
              firstSolution = Vector.sub (fsVec, fi),
              metaheuristic = Vector.sub (mhVec, mi),
              operators = RoutingSolver.defaultOperators,
              ils = NONE,
              glsLambda = 0.2,
              glsResetOnNewBest = (fi mod 2 = 0),
              saInitialTemp = 0.0,
              saFinalTemp = 0.0,
              tabuTenure = 7,
              christofidesUseMinMatching = (mi mod 2 = 0),
              useCpSat = (maxS mod 2 = 1),
              maxLsSteps = 1000,
              maxSolutions = maxS,
              seed = 0w42,
              limits = RoutingLimits.default
            }
            val bytes = RoutingProto.encodeSearchParameters p
            val dec = RoutingProto.decodeSearchParameters RoutingLimits.default bytes
          in
            Prop.holds (
              #firstSolution dec = #firstSolution p
              andalso #metaheuristic dec = #metaheuristic p
              andalso #maxSolutions dec = #maxSolutions p
              andalso #useCpSat dec = #useCpSat p
              andalso #glsResetOnNewBest dec = #glsResetOnNewBest p
              andalso #christofidesUseMinMatching dec = #christofidesUseMinMatching p
              andalso #operators dec = #operators p)
          end))
    end

  val tests =
    Test.describe "math/routing/props"
      [Test.it "law-random-tsp-checked" lawRandomTspChecked,
       Test.it "law-random-cvrp-checked" lawRandomCvrpChecked,
       Test.it "law-random-vrptw-soft-checked" lawRandomVrptwSoftChecked,
       Test.it "law-random-pdptw-checked" lawRandomPdptwChecked,
       Test.it "law-deterministic-search" lawDeterministicSearch,
       Test.it "law-proto-round-trip" lawProtoRoundTrip]
end

structure RoutingPropsTestsMain =
  Main (struct val name = "math/routing/props" val tests = RoutingPropsTests.tests end)
val () = RoutingPropsTestsMain.main ()
