(* libraries: test/unit graph *)
(* Unit tests for GraphDynamic: intervals, event streams, SetWeight transitions,
   snapshotAt, window, and earliest-arrival temporalShortestPath. *)
structure GraphDynamicTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testEventsAndSnapshots () =
    let
      val evs = [
        GraphDynamic.AddNode {time = 0.0, id = 0, data = "A"},
        GraphDynamic.AddNode {time = 0.0, id = 1, data = "B"},
        GraphDynamic.AddNode {time = 2.0, id = 2, data = "C"},
        GraphDynamic.AddEdge {time = 0.0, id = 0, src = 0, dst = 1, data = 1.0, directed = true},
        GraphDynamic.SetWeight {time = 5.0, id = 0, data = 3.5},
        GraphDynamic.AddEdge {time = 2.0, id = 1, src = 1, dst = 2, data = 2.0, directed = true},
        GraphDynamic.DelNode {time = 8.0, id = 1},
        GraphDynamic.DelEdge {time = 10.0, id = 0}
      ]
      val dg = GraphDynamic.fromEvents (GraphCsr.Directed, evs)
      val g0 = GraphDynamic.snapshotAt 0.0 dg
      val g5 = GraphDynamic.snapshotAt 5.0 dg
      val g8 = GraphDynamic.snapshotAt 8.0 dg
      val gw = GraphDynamic.window (1.0, 3.0) dg
    in
      check ("snapshotAt 0.0 has 2 nodes, 1 edge weight 1.0",
        Graph.nodeCount g0 = 2 andalso Graph.edgeCount g0 = 1
        andalso approx (1.0e~12, #data (hd (map #2 (Graph.edges g0))), 1.0));
      check ("snapshotAt 5.0 has updated weight 3.5 without duplicate edge",
        Graph.nodeCount g5 = 3 andalso Graph.edgeCount g5 = 2
        andalso approx (1.0e~12, Graph.edgeData (g5, 0), 3.5));
      check ("snapshotAt 8.0 removes node 1 and incident edges",
        Graph.nodeCount g8 = 2 andalso not (Graph.hasNode (g8, 1)) andalso Graph.edgeCount g8 = 0);
      check ("window [1, 3] captures all 3 nodes and 2 edges",
        Graph.nodeCount gw = 3 andalso Graph.edgeCount gw = 2);
      check ("timeBounds finite",
        case GraphDynamic.timeBounds dg of
          SOME (a, b) => approx (1.0e~12, a, 0.0) andalso approx (1.0e~12, b, 10.0)
        | NONE => false)
    end

  fun testTemporalShortestPath () =
    let
      val dg = GraphDynamic.fromIntervals GraphCsr.Directed {
        nodes = [
          {id = 0, data = "s", intervals = [{tStart = 0.0, tEnd = 20.0}]},
          {id = 1, data = "m", intervals = [{tStart = 0.0, tEnd = 20.0}]},
          {id = 2, data = "t", intervals = [{tStart = 5.0, tEnd = 20.0}]}
        ],
        edges = [
          (* Fast path 0->2 directly at t=15..16, slow path 0->1 at t=2 (dur 2 -> t=4),
             waiting at 1 until 1->2 opens at t=6 (dur 1 -> arrives t=7). *)
          {id = 0, src = 0, dst = 1, data = 2.0, directed = true, intervals = [{tStart = 1.0, tEnd = 3.0}]},
          {id = 1, src = 1, dst = 2, data = 1.0, directed = true, intervals = [{tStart = 6.0, tEnd = 8.0}]},
          {id = 2, src = 0, dst = 2, data = 1.0, directed = true, intervals = [{tStart = 15.0, tEnd = 16.0}]}
        ]
      }
      val res = GraphDynamic.temporalShortestPath {
        graph = dg,
        src = 0,
        dst = 2,
        tStart = 0.0,
        tEnd = 20.0,
        travelTime = fn w => w
      }
      val resImpossible = GraphDynamic.temporalShortestPath {
        graph = dg,
        src = 0,
        dst = 2,
        tStart = 4.0,
        tEnd = 14.0,
        travelTime = fn w => w
      }
    in
      check ("earliest arrival takes 0->1->2 arriving at 7.0",
        case res of
          SOME {arrivalTime, hops = [(1, 0, d1, a1), (2, 1, d2, a2)]} =>
            approx (1.0e~12, arrivalTime, 7.0)
            andalso approx (1.0e~12, d1, 1.0)
            andalso approx (1.0e~12, a1, 3.0)
            andalso approx (1.0e~12, d2, 6.0)
            andalso approx (1.0e~12, a2, 7.0)
        | _ => false);
      check ("missing early edge + cutoff before 15 makes path unreachable",
        not (Option.isSome resImpossible));
      check ("negative travelTime raises",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphDynamic.temporalShortestPath {
            graph = dg,
            src = 0,
            dst = 2,
            tStart = 0.0,
            tEnd = 20.0,
            travelTime = fn _ => ~1.0
          }))
    end

  fun testSimultaneityAndNodeGaps () =
    let
      (* 1. window must require src, dst, and edge to overlap at a common instant *)
      val dgWin = GraphDynamic.fromIntervals GraphCsr.Directed {
        nodes = [
          {id = 0, data = "a", intervals = [{tStart = 0.0, tEnd = 2.0}]},
          {id = 1, data = "b", intervals = [{tStart = 8.0, tEnd = 10.0}]}
        ],
        edges = [
          {id = 0, src = 0, dst = 1, data = 1.0, directed = true,
           intervals = [{tStart = 0.0, tEnd = 10.0}]}
        ]
      }
      val wGraph = GraphDynamic.window (0.0, 10.0) dgWin

      (* 2. temporalShortestPath must wait at u until arrival hits v's active spell *)
      val dgWait = GraphDynamic.fromIntervals GraphCsr.Directed {
        nodes = [
          {id = 0, data = "a", intervals = [{tStart = 0.0, tEnd = 10.0}]},
          {id = 1, data = "b", intervals = [{tStart = 5.0, tEnd = 10.0}]}
        ],
        edges = [
          {id = 0, src = 0, dst = 1, data = 1.0, directed = true,
           intervals = [{tStart = 0.0, tEnd = 10.0}]}
        ]
      }
      val waitRes = GraphDynamic.temporalShortestPath {
        graph = dgWait,
        src = 0,
        dst = 1,
        tStart = 0.0,
        tEnd = 10.0,
        travelTime = fn w => w
      }

      (* 3. temporalShortestPath must NOT wait at intermediate node across a deleted gap *)
      val dgGap = GraphDynamic.fromIntervals GraphCsr.Directed {
        nodes = [
          {id = 0, data = "s", intervals = [{tStart = 0.0, tEnd = 20.0}]},
          {id = 1, data = "m", intervals = [{tStart = 0.0, tEnd = 3.0}, {tStart = 10.0, tEnd = 20.0}]},
          {id = 2, data = "t", intervals = [{tStart = 0.0, tEnd = 20.0}]}
        ],
        edges = [
          {id = 0, src = 0, dst = 1, data = 1.0, directed = true,
           intervals = [{tStart = 0.0, tEnd = 2.0}]},
          {id = 1, src = 1, dst = 2, data = 1.0, directed = true,
           intervals = [{tStart = 12.0, tEnd = 15.0}]}
        ]
      }
      val gapRes = GraphDynamic.temporalShortestPath {
        graph = dgGap,
        src = 0,
        dst = 2,
        tStart = 0.0,
        tEnd = 20.0,
        travelTime = fn w => w
      }

      (* 4. Touching spells via AddNode update are continuous: waiting across t=5 succeeds *)
      val dgTouch = GraphDynamic.fromEvents (GraphCsr.Directed, [
        GraphDynamic.AddNode {time = 0.0, id = 0, data = "s"},
        GraphDynamic.AddNode {time = 0.0, id = 1, data = "m1"},
        GraphDynamic.AddNode {time = 5.0, id = 1, data = "m2"},
        GraphDynamic.AddNode {time = 0.0, id = 2, data = "t"},
        GraphDynamic.AddEdge {time = 0.0, id = 0, src = 0, dst = 1, data = 1.0, directed = true},
        GraphDynamic.DelEdge {time = 3.0, id = 0},
        GraphDynamic.AddEdge {time = 6.0, id = 1, src = 1, dst = 2, data = 1.0, directed = true}
      ])
      val touchRes = GraphDynamic.temporalShortestPath {
        graph = dgTouch,
        src = 0,
        dst = 2,
        tStart = 0.0,
        tEnd = 10.0,
        travelTime = fn w => w
      }
    in
      check ("window excludes edge whose endpoints never overlap simultaneously",
        Graph.nodeCount wGraph = 2 andalso Graph.edgeCount wGraph = 0);
      check ("temporalShortestPath waits at u for v to become active",
        case waitRes of
          SOME {arrivalTime, hops = [(1, 0, dep, arr)]} =>
            approx (1.0e~12, dep, 4.0)
            andalso approx (1.0e~12, arr, 5.0)
            andalso approx (1.0e~12, arrivalTime, 5.0)
        | _ => false);
      check ("temporalShortestPath does not teleport across deleted node gap",
        not (Option.isSome gapRes));
      check ("temporalShortestPath waits across touching node spells",
        case touchRes of
          SOME {arrivalTime, hops = [(1, 0, _, _), (2, 1, _, _)]} =>
            approx (1.0e~12, arrivalTime, 7.0)
        | _ => false)
    end

  val tests =
    Test.describe "graph/dynamic"
      [Test.it "events-and-snapshots" testEventsAndSnapshots,
       Test.it "temporal-shortest-path" testTemporalShortestPath,
       Test.it "simultaneity-and-node-gaps" testSimultaneityAndNodeGaps]
end

structure GraphDynamicTestsMain =
  Main (struct val name = "graph/dynamic" val tests = GraphDynamicTests.tests end)
val () = GraphDynamicTestsMain.main ()
