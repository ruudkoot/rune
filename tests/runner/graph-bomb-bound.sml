(* M22 capped-heap bomb-resistance proof for lib/graph:
   verifies pre-allocation limits, degenerate flow/negative-cycle/crossing caps,
   maxIsoStates VF2/nauty limits on adversarial regular graphs, GraphExact
   BudgetExceeded under tight exactBudget, and 10^5-node iterative traversal and
   planarity under a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216)
   without OOM or stack overflow. *)
structure GraphBombBound =
struct
  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0

  fun raisesCode (label : string, expected : GraphError.error_code, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphError.GraphError {code, ...} => code = expected | _ => false
    }

  (* ---- 1. Pre-allocation & topology limits ---- *)

  fun testBomb1PreAllocLimits () : bool =
    let
      val tinyLim : GraphLimits.limits = {
        maxNodes = 4,
        maxEdges = 4,
        maxCrossings = 4,
        maxIsoStates = 10,
        exactBudget = {maxNodes = 4, maxSteps = 4, maxPivots = 4}
      }
      val negLim : GraphLimits.limits = {
        maxNodes = ~1,
        maxEdges = 4,
        maxCrossings = 4,
        maxIsoStates = 10,
        exactBudget = {maxNodes = 4, maxSteps = 4, maxPivots = 4}
      }
      val hugeEdges = [{src = 0, dst = 1, weight = 1.0, directed = true},
                       {src = 1, dst = 2, weight = 1.0, directed = true},
                       {src = 2, dst = 3, weight = 1.0, directed = true},
                       {src = 3, dst = 0, weight = 1.0, directed = true},
                       {src = 0, dst = 2, weight = 1.0, directed = true}]
      val b = GraphBuilder.newWithLimits tinyLim GraphCsr.Directed
      val _ = GraphBuilder.addNodes (b, [0, 1, 2, 3])
      val _ = GraphBuilder.addEdges (b, [
        {src = 0, dst = 1, data = 1.0},
        {src = 1, dst = 2, data = 1.0},
        {src = 2, dst = 3, data = 1.0},
        {src = 3, dst = 0, data = 1.0}
      ])
    in
      raisesCode ("limits-validate-neg", GraphError.InvalidArgument, fn () => GraphLimits.validate negLim)
      andalso raisesCode ("limits-nodes-huge", GraphError.LimitExceeded, fn () =>
        GraphLimits.checkNodes (GraphLimits.defaultLimits, 100000000))
      andalso raisesCode ("limits-edges-huge", GraphError.LimitExceeded, fn () =>
        GraphLimits.checkEdges (GraphLimits.defaultLimits, 100000000))
      andalso raisesCode ("csr-nodes-cap", GraphError.LimitExceeded, fn () =>
        GraphCsr.fromEdgesWithLimits tinyLim {
          direction = GraphCsr.Directed, nodeCount = 5, edges = []
        })
      andalso raisesCode ("csr-edges-cap", GraphError.LimitExceeded, fn () =>
        GraphCsr.fromEdgesWithLimits tinyLim {
          direction = GraphCsr.Directed, nodeCount = 4, edges = hugeEdges
        })
      andalso raisesCode ("graph-nodes-cap", GraphError.LimitExceeded, fn () =>
        Graph.fromEdgesWithLimits tinyLim Graph.Directed {
          nodes = [0, 1, 2, 3, 4], edges = []
        })
      andalso raisesCode ("builder-node-cap", GraphError.LimitExceeded, fn () =>
        GraphBuilder.addNode (b, 4))
      andalso raisesCode ("builder-edge-cap", GraphError.LimitExceeded, fn () =>
        GraphBuilder.addEdge (b, {src = 0, dst = 2, data = 1.0}))
      andalso raisesCode ("csr-fromCsr-bad-ptr", GraphError.InvalidArgument, fn () =>
        GraphCsr.fromCsr {
          direction = GraphCsr.Directed,
          nodeCount = 1000000,
          outPtr = Vector.fromList [0, 0],
          outDst = Vector.fromList [],
          outEdge = Vector.fromList [],
          edgeSrc = Vector.fromList [],
          edgeDst = Vector.fromList [],
          edgeWeights = NONE,
          edgeDirected = NONE
        })
      andalso raisesCode ("gen-neg-nodes", GraphError.InvalidArgument, fn () =>
        GraphGen.path (GraphCsr.Directed, ~5))
      andalso raisesCode ("gen-bad-rmat", GraphError.InvalidArgument, fn () =>
        GraphGen.kroneckerRmat {
          direction = GraphCsr.Directed, log2Nodes = 30, edgeCount = 10,
          a = 0.25, b = 0.25, c = 0.25, d = 0.25, scramble = false
        } (Random.fromSeed 0w1))
    end

  (* ---- 2. Degenerate flow, negative cycles & crossing explosion ---- *)

  fun testBomb2FlowNegCycleCrossing () : bool =
    let
      (* 2a. Degenerate/invalid capacities and infeasible/unbounded MCF *)
      val gBadCap = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 2,
        edges = [{src = 0, dst = 1, weight = ~2.0, directed = true}]
      }
      val gTinyCap = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.0e~12, directed = true},
          {src = 1, dst = 2, weight = 1.0e~12, directed = true},
          {src = 0, dst = 0, weight = 5.0, directed = true}
        ]
      }
      val dinicTiny = GraphFlow.dinic (GraphCsr.fullView gTinyCap, 0, 2)
      val prTiny = GraphFlow.pushRelabel (GraphCsr.fullView gTinyCap, 0, 2)

      val gMcf = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 2,
        edges = [(0, 1), (1, 0)]
      }
      val rInfeas = GraphFlow.networkSimplex {
        graph = GraphCsr.fullView gMcf,
        supply = Vector.fromList [10.0, ~10.0],
        lower = NONE,
        capacity = Vector.fromList [2.0, 2.0],
        cost = Vector.fromList [1.0, 1.0]
      }
      val rUnbound = GraphFlow.networkSimplex {
        graph = GraphCsr.fullView gMcf,
        supply = Vector.fromList [0.0, 0.0],
        lower = NONE,
        capacity = Vector.fromList [posInf, posInf],
        cost = Vector.fromList [~1.0, ~1.0]
      }

      (* 2b. Negative-weight cycle in Bellman-Ford, SPFA, Johnson, Floyd-Warshall *)
      val gNegCyc = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = ~2.0, directed = true},
          {src = 2, dst = 3, weight = ~2.0, directed = true},
          {src = 3, dst = 1, weight = 1.0, directed = true}
        ]
      }
      val bfOk =
        case GraphPath.bellmanFord (GraphCsr.fullView gNegCyc, 0) of
          GraphPath.NegativeCycle w => #cost w < 0.0 andalso not (List.null (#edges w))
        | GraphPath.ShortestPaths _ => false
      val spfaOk =
        case GraphPath.spfa (GraphCsr.fullView gNegCyc, 0) of
          GraphPath.NegativeCycle w => #cost w < 0.0
        | GraphPath.ShortestPaths _ => false

      (* 2c. Crossing explosion on K_12 capped by maxCrossings = 3 *)
      val k12 = GraphGen.complete (GraphCsr.Undirected, 12)
      val crossLim : GraphLimits.limits = {
        maxNodes = 1000,
        maxEdges = 1000,
        maxCrossings = 3,
        maxIsoStates = 1000,
        exactBudget = {maxNodes = 100, maxSteps = 100, maxPivots = 100}
      }
    in
      raisesCode ("flow-neg-cap", GraphError.InvalidArgument, fn () =>
        GraphFlow.dinic (GraphCsr.fullView gBadCap, 0, 1))
      andalso raisesCode ("csr-inf-weight", GraphError.InvalidArgument, fn () =>
        GraphCsr.fromEdges {
          direction = GraphCsr.Directed,
          nodeCount = 2,
          edges = [{src = 0, dst = 1, weight = posInf, directed = true}]
        })
      andalso Real.isFinite (#maxFlow dinicTiny)
      andalso Real.isFinite (#maxFlow prTiny)
      andalso #status rInfeas = GraphFlow.McfInfeasible
      andalso #status rUnbound = GraphFlow.McfUnbounded
      andalso bfOk andalso spfaOk
      andalso raisesCode ("johnson-neg-cyc", GraphError.NegativeCycle, fn () =>
        GraphPath.johnsonApsp (GraphCsr.fullView gNegCyc))
      andalso raisesCode ("floyd-neg-cyc", GraphError.NegativeCycle, fn () =>
        GraphPath.floydWarshall (GraphCsr.fullView gNegCyc))
      andalso raisesCode ("planar-crossing-cap", GraphError.LimitExceeded, fn () =>
        GraphPlanar.planarizeWithLimits crossLim (GraphCsr.fullView k12))
    end

  (* ---- 3. maxIsoStates VF2 / nauty on adversarial regular graphs ---- *)

  fun testBomb3IsoMaxStates () : bool =
    let
      val k8 = GraphCsr.fullView (GraphGen.complete (GraphCsr.Undirected, 8))
      val q4 = GraphCsr.fullView (GraphGen.hypercube (GraphCsr.Undirected, 4))
      val pet = GraphCsr.fullView (GraphGen.petersen GraphCsr.Undirected)
      val tightLim : GraphLimits.limits = {
        maxNodes = 1000,
        maxEdges = 10000,
        maxCrossings = 1000,
        maxIsoStates = 5,
        exactBudget = {maxNodes = 100, maxSteps = 100, maxPivots = 100}
      }
      val vf2Opts : GraphIso.vf2_options = {
        limits = tightLim,
        predicates = GraphIso.defaultMatchPredicates,
        maxMatches = NONE
      }
      val nautyPet = GraphIso.canonicalNauty {
        limits = GraphLimits.defaultLimits,
        nodeColors = NONE
      } pet
      val nautyQ4 = GraphIso.canonicalNauty {
        limits = GraphLimits.defaultLimits,
        nodeColors = NONE
      } q4
    in
      raisesCode ("vf2-k8-maxIsoStates", GraphError.LimitExceeded, fn () =>
        GraphIso.vf2AllIso vf2Opts (k8, k8))
      andalso raisesCode ("vf2-q4-maxIsoStates", GraphError.LimitExceeded, fn () =>
        GraphIso.vf2AllIso vf2Opts (q4, q4))
      andalso raisesCode ("nauty-k8-maxIsoStates", GraphError.LimitExceeded, fn () =>
        GraphIso.canonicalNauty {limits = tightLim, nodeColors = NONE} k8)
      andalso #groupSize nautyPet = IntInf.fromInt 120
      andalso #groupSize nautyQ4 = IntInf.fromInt 384
    end

  (* ---- 4. GraphExact BudgetExceeded under tight exactBudget ---- *)

  fun testBomb4ExactBudget () : bool =
    let
      val tinyLim : GraphLimits.limits = {
        maxNodes = 1000,
        maxEdges = 10000,
        maxCrossings = 1000,
        maxIsoStates = 1000,
        exactBudget = {maxNodes = 1, maxSteps = 1, maxPivots = 1}
      }
      val (er20, _) = GraphGen.erdosRenyiGnp {
        direction = GraphCsr.Undirected, n = 20, p = 0.65, selfLoops = false
      } (Random.fromSeed 0w777)
      val erVw = GraphCsr.fullView er20

      (* 11-vertex Grotzsch / Mycielski-4 graph: triangle-free with chi = 4 *)
      val m4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 11,
        edges = [
          (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
          (5, 1), (5, 4), (6, 0), (6, 2), (7, 1), (7, 3), (8, 2), (8, 4), (9, 3), (9, 0),
          (10, 5), (10, 6), (10, 7), (10, 8), (10, 9)
        ]
      })

      (* Complete weighted 12-node graph for TSP *)
      val tspEdges = List.concat (List.tabulate (12, fn i =>
        List.tabulate (12 - i - 1, fn jOff =>
          let val j = i + jOff + 1
          in {src = i, dst = j, weight = Real.fromInt ((i * 7 + j * 13) mod 19 + 1), directed = false} end)))
      val k12W = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = 12, edges = tspEdges
      })

      (* Random directed 10-node graph for Min-FAS *)
      val (randDir, _) = GraphGen.erdosRenyiGnp {
        direction = GraphCsr.Directed, n = 10, p = 0.6, selfLoops = false
      } (Random.fromSeed 0w314)
      val fasG = GraphCsr.fullView randDir
    in
      raisesCode ("exact-maxClique-budget", GraphError.BudgetExceeded, fn () =>
        GraphExact.maxClique tinyLim erVw)
      andalso raisesCode ("exact-coloring-budget", GraphError.BudgetExceeded, fn () =>
        GraphExact.exactColoring tinyLim m4)
      andalso raisesCode ("exact-tsp-budget", GraphError.BudgetExceeded, fn () =>
        GraphExact.exactTsp tinyLim k12W)
      andalso raisesCode ("exact-minFas-budget", GraphError.BudgetExceeded, fn () =>
        GraphExact.exactMinFas tinyLim fasG)
    end

  (* ---- 5. 10^5-node iterative traversal and planarity under 16 MiB heap ---- *)

  fun testBomb5Deep100kIterative () : bool =
    let
      val n = 100000
      val dirOk =
        let
          val dirPath = GraphGen.path (GraphCsr.Directed, n)
          val dv = GraphCsr.fullView dirPath
          val visited = ref 0
          val () = GraphTraverse.bfsVisit (dv, [0], {
            discoverVertex = fn _ => visited := !visited + 1,
            examineEdge = fn _ => (),
            treeEdge = fn _ => (),
            nonTreeEdge = fn _ => (),
            finishVertex = fn _ => ()
          })
          val dfsVisited = ref 0
          val () = GraphTraverse.dfsVisit (dv, [0], {
            discoverVertex = fn _ => dfsVisited := !dfsVisited + 1,
            examineEdge = fn _ => (),
            treeEdge = fn _ => (),
            backEdge = fn _ => (),
            forwardOrCrossEdge = fn _ => (),
            finishVertex = fn _ => ()
          })
          val sssp = GraphPath.bfsSssp (dv, 0)
          val distLast = Vector.sub (#dist sssp, n - 1)
          val scc = GraphTraverse.sccTarjan dv
          val topoOk =
            case GraphTraverse.topoSort dv of
              GraphTraverse.TopoOrder ord => List.length ord = n
            | GraphTraverse.TopoCycle _ => false
        in
          !visited = n
          andalso !dfsVisited = n
          andalso Real.== (distLast, Real.fromInt (n - 1))
          andalso #count scc = n
          andalso topoOk
        end

      (* Test iterative Boyer-Myrvold planarity under 16 MiB heap *)
      val planarOk =
        let
          val undirPath = GraphGen.path (GraphCsr.Undirected, 25000)
          val grid = GraphGen.grid (GraphCsr.Undirected, {rows = 50, cols = 50})
        in
          GraphPlanar.isPlanar (GraphCsr.fullView undirPath)
          andalso GraphPlanar.isPlanar (GraphCsr.fullView grid)
        end
    in
      dirOk andalso planarOk
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "graph-bomb-bound",
      checks = [
        ("prealloc-limits", testBomb1PreAllocLimits),
        ("flow-negcycle-crossing", testBomb2FlowNegCycleCrossing),
        ("iso-max-states", testBomb3IsoMaxStates),
        ("exact-budget", testBomb4ExactBudget),
        ("deep-100k-iterative", testBomb5Deep100kIterative)
      ]
    }
end

val () = GraphBombBound.main ()
