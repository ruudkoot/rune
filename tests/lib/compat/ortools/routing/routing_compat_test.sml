(* libraries: test/unit collections random math/routing math/routing/io compat/ortools/routing *)
(* End-to-end acceptance tests for the vendor-isolated Google OR-Tools v10.0
   routing compatibility facade (`lib/compat/ortools/routing`). *)
structure OrToolsRoutingCompatTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun eqInf (lbl : string, exp : IntInf.int, act : IntInf.int) : unit =
    check (lbl ^ " (expected " ^ IntInf.toString exp ^ ", got " ^ IntInf.toString act ^ ")", exp = act)

  fun testOrToolsTspAndNextVar () : unit =
    let
      val mat = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) [
        [0, 10, 15, 20],
        [10, 0, 35, 25],
        [15, 35, 0, 30],
        [20, 25, 30, 0]
      ])
      val mgr = OrToolsRouting.createIndexManager {numNodes = 4, numVehicles = 1, depot = 0}
      val m0 = OrToolsRouting.createModel mgr
      val (cb, m1) = OrToolsRouting.registerTransitCallback (fn (a, b) =>
        let
          val u = OrToolsRouting.indexToNode (mgr, a)
          val v = OrToolsRouting.indexToNode (mgr, b)
        in Vector.sub (Vector.sub (mat, u), v) end) m0
      val m2 = OrToolsRouting.setArcCostEvaluatorOfAllVehicles cb m1
      val params = OrToolsRouting.defaultRoutingSearchParameters ()
      val asgn = OrToolsRouting.solveWithParameters params m2

      (* Walk NextVar chain just like OR-Tools C++/Python examples *)
      fun walkChain (idx, acc) =
        if OrToolsRouting.isEnd (asgn, idx) then
          List.rev (OrToolsRouting.indexToNode (mgr, idx) :: acc)
        else
          walkChain (OrToolsRouting.nextVarValue (asgn, idx),
                     OrToolsRouting.indexToNode (mgr, idx) :: acc)
      val walked = walkChain (OrToolsRouting.startOfVehicle (mgr, 0), [])
      val nodes = OrToolsRouting.routeNodes (asgn, 0)
      val rep = RoutingChecker.verify (OrToolsRouting.underlyingModel m2, OrToolsRouting.routes asgn)
    in
      check ("OR-Tools TSP status Success", OrToolsRouting.status asgn = OrToolsRouting.Success);
      eqInf ("OR-Tools TSP exact optimum = 80", ii 80, OrToolsRouting.objectiveValue asgn);
      check ("NextVar walk matches routeNodes", walked = nodes andalso List.length walked = 5);
      check ("RoutingChecker confirms assignment", #feasible rep)
    end

  fun testOrToolsCvrpPdptwDisjBreaksAndImmutability () : unit =
    let
      val mgr = OrToolsRouting.createIndexManagerWithDepots {
        numNodes = 6,
        numVehicles = 2,
        starts = Vector.fromList [0, 0],
        ends = Vector.fromList [0, 0]
      }
      val coords = Vector.fromList [(0.0, 0.0), (2.0, 0.0), (5.0, 0.0), (0.0, 2.0), (0.0, 5.0), (100.0, 100.0)]
      fun dist (a, b) =
        let
          val (x1, y1) = Vector.sub (coords, OrToolsRouting.indexToNode (mgr, a))
          val (x2, y2) = Vector.sub (coords, OrToolsRouting.indexToNode (mgr, b))
          val dx = x1 - x2 val dy = y1 - y2
        in Real.toLargeInt IEEEReal.TO_NEAREST (Math.sqrt (dx * dx + dy * dy)) end
      val demands = Vector.fromList [z0, ii 3, ii ~3, ii 4, ii ~4, ii 1]
      val m0 = OrToolsRouting.createModel mgr
      val (distCb, m1) = OrToolsRouting.registerTransitCallback dist m0
      val (demCb, m2) = OrToolsRouting.registerUnaryTransitCallback (fn a =>
        Vector.sub (demands, OrToolsRouting.indexToNode (mgr, a))) m1
      fun vi n = valOf (OrToolsRouting.nodeToIndex (mgr, n))
      val mBase =
        m2
        |> OrToolsRouting.setArcCostEvaluatorOfAllVehicles distCb
        |> OrToolsRouting.addDimension {
             callback = demCb, slackMax = z0, capacity = ii 10, fixStartCumulToZero = true, name = "Cap"
           }
        |> OrToolsRouting.addDimension {
             callback = distCb, slackMax = ii 50, capacity = ii 200, fixStartCumulToZero = true, name = "Time"
           }
        |> OrToolsRouting.addPickupAndDelivery (vi 1, vi 2)
        |> OrToolsRouting.addPickupAndDelivery (vi 3, vi 4)
        |> OrToolsRouting.setPickupAndDeliveryPolicyOfAllVehicles OrToolsRouting.PdLifo
        |> OrToolsRouting.addDisjunction {indices = [vi 5], penalty = SOME (ii 15), maxCardinality = 1}
      (* Branch off an immutable variant with a driver break; mBase stays untouched *)
      val mWithBreak =
        OrToolsRouting.setBreakIntervalsOfVehicle (
          "Time",
          [{name = "rest", startMin = ii 2, startMax = ii 20, duration = ii 5, isOptional = false}],
          0) mBase
      val p0 = OrToolsRouting.defaultRoutingSearchParameters ()
      val encoded = OrToolsRouting.encodeSearchParameters p0
      val p1 = OrToolsRouting.decodeSearchParameters encoded
      val aBase = OrToolsRouting.solveWithParameters p1 mBase
      val aBrk = OrToolsRouting.solveWithParameters p1 mWithBreak
      val repBase = RoutingChecker.verifyWithSchedules (
        OrToolsRouting.underlyingModel mBase,
        OrToolsRouting.routes aBase,
        #schedules (OrToolsRouting.underlyingSolution aBase))
      val repBrk = RoutingChecker.verifyWithSchedules (
        OrToolsRouting.underlyingModel mWithBreak,
        OrToolsRouting.routes aBrk,
        #schedules (OrToolsRouting.underlyingSolution aBrk))
    in
      check ("base model verified", #feasible repBase);
      check ("break model verified", #feasible repBrk);
      check ("immutable branching preserved base model without breaks",
             not (#hasBreaks (RoutingModel.summary (OrToolsRouting.underlyingModel mBase)))
             andalso #hasBreaks (RoutingModel.summary (OrToolsRouting.underlyingModel mWithBreak)));
      check ("far optional node 5 dropped",
             List.exists (fn x => x = vi 5) (OrToolsRouting.unperformed aBase))
    end

  val tests =
    Test.describe "compat/ortools/routing"
      [Test.it "ortools-tsp-and-nextvar-walk" testOrToolsTspAndNextVar,
       Test.it "ortools-cvrp-pdptw-disjunction-breaks-immutability" testOrToolsCvrpPdptwDisjBreaksAndImmutability]
end

structure OrToolsRoutingCompatTestMain =
  Main (struct val name = "compat/ortools/routing" val tests = OrToolsRoutingCompatTest.tests end)
val () = OrToolsRoutingCompatTestMain.main ()
