(* libraries: test/unit graph graph/exact collections random *)
(* Unit, optimality-oracle, and budget-enforcement tests for GraphExact:
   maxClique (Tomita MCQ), exactColoring (DSATUR B&B + FdSolver),
   exactTsp (Held-Karp DP + Simplex subtour-cut ILP), and exactMinFas. *)
structure GraphExactTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun mycielski4 () : GraphCsr.t =
    (* 11-vertex Grotzsch graph: triangle-free (clique = 2), chromatic number = 4 *)
    let
      val baseEdges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]
      val cross = [
        (5, 1), (5, 4), (6, 0), (6, 2), (7, 1), (7, 3), (8, 2), (8, 4), (9, 3), (9, 0),
        (10, 5), (10, 6), (10, 7), (10, 8), (10, 9)
      ]
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 11,
        edges = baseEdges @ cross
      }
    end

  fun isProperColoring (vw : GraphCsr.view, colors : int vector, numColors : int) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      fun nodesOk u =
        if u >= n then true
        else if GraphCsr.viewHasNode (vw, u) then
          let val c = Vector.sub (colors, u)
          in c >= 0 andalso c < numColors andalso nodesOk (u + 1) end
        else
          Vector.sub (colors, u) = ~1 andalso nodesOk (u + 1)
      fun edgesOk e =
        if e >= m then true
        else if GraphCsr.viewHasEdge (vw, e) then
          let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
          in
            (u = v orelse Vector.sub (colors, u) <> Vector.sub (colors, v))
            andalso edgesOk (e + 1)
          end
        else edgesOk (e + 1)
    in
      Vector.length colors = n andalso nodesOk 0 andalso edgesOk 0
    end

  fun isClique (vw : GraphCsr.view, nodes : int list) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val adj = Array.array (n, IntSet.empty)
      fun load e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
               Array.update (adj, v, IntSet.add (Array.sub (adj, v), u))
             end
           else ();
           load (e + 1))
      val () = load 0
      fun pairs [] = true
        | pairs (u :: us) =
            List.all (fn v => IntSet.member (Array.sub (adj, u), v)) us andalso pairs us
    in
      pairs nodes
    end

  fun testMaxClique () =
    let
      val empty = GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected)
      val k6 = GraphCsr.fullView (GraphGen.complete (GraphCsr.Undirected, 6))
      val pet = GraphCsr.fullView (GraphGen.petersen GraphCsr.Undirected)
      val m4 = GraphCsr.fullView (mycielski4 ())
      val (er, _) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Undirected, n = 18, p = 0.55, selfLoops = false}
        (Random.fromSeed 0w101)
      val erVw = GraphCsr.fullView er
      val erCliques = GraphStruct.maximalCliques erVw
      val expectedMax = List.foldl (fn (c, best) => Int.max (length c, best)) 0 erCliques

      val rEmpty = GraphExact.maxClique GraphLimits.defaultLimits empty
      val rK6 = GraphExact.maxClique GraphLimits.defaultLimits k6
      val rPet = GraphExact.maxClique GraphLimits.defaultLimits pet
      val rM4 = GraphExact.maxClique GraphLimits.defaultLimits m4
      val rEr = GraphExact.maxClique GraphLimits.defaultLimits erVw

      val tinyLim = {
        maxNodes = 1000, maxEdges = 10000, maxCrossings = 1000, maxIsoStates = 1000,
        exactBudget = {maxNodes = 1, maxSteps = 1, maxPivots = 1}
      }
      (* Non-trivial 20-node graph where greedy clique leaves gap so B&B branches *)
      val (hardClique, _) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Undirected, n = 20, p = 0.65, selfLoops = false}
        (Random.fromSeed 0w777)
    in
      check ("empty maxClique = 0", #size rEmpty = 0 andalso null (#nodes rEmpty));
      check ("K6 maxClique = 6", #size rK6 = 6 andalso isClique (k6, #nodes rK6));
      check ("Petersen maxClique = 2", #size rPet = 2 andalso isClique (pet, #nodes rPet));
      check ("Grotzsch M4 maxClique = 2", #size rM4 = 2 andalso isClique (m4, #nodes rM4));
      check ("random ER18 maxClique matches Bron-Kerbosch",
        #size rEr = expectedMax andalso isClique (erVw, #nodes rEr));
      check ("maxClique enforces exactBudget",
        raisesCode GraphError.BudgetExceeded (fn () =>
          GraphExact.maxClique tinyLim (GraphCsr.fullView hardClique)))
    end

  fun testExactColoring () =
    let
      val empty = GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected)
      val edgeless = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5, edges = []
      })
      val k33 = GraphCsr.fullView (GraphGen.completeBipartite (GraphCsr.Undirected, 3, 3))
      val c5 = GraphCsr.fullView (GraphGen.cycle (GraphCsr.Undirected, 5))
      val pet = GraphCsr.fullView (GraphGen.petersen GraphCsr.Undirected)
      val m4 = GraphCsr.fullView (mycielski4 ())
      val w6 = GraphCsr.fullView (GraphGen.wheel (GraphCsr.Undirected, 6))
      val w7 = GraphCsr.fullView (GraphGen.wheel (GraphCsr.Undirected, 7))
      val k6 = GraphCsr.fullView (GraphGen.complete (GraphCsr.Undirected, 6))

      val rEmpty = GraphExact.exactColoring GraphLimits.defaultLimits empty
      val rEdgeless = GraphExact.exactColoring GraphLimits.defaultLimits edgeless
      val rK33 = GraphExact.exactColoring GraphLimits.defaultLimits k33
      val rC5 = GraphExact.exactColoring GraphLimits.defaultLimits c5
      val rPet = GraphExact.exactColoring GraphLimits.defaultLimits pet
      val rM4 = GraphExact.exactColoring GraphLimits.defaultLimits m4
      val rW6 = GraphExact.exactColoring GraphLimits.defaultLimits w6
      val rW7 = GraphExact.exactColoring GraphLimits.defaultLimits w7
      val rK6 = GraphExact.exactColoring GraphLimits.defaultLimits k6

      val tinyLim = {
        maxNodes = 1000, maxEdges = 10000, maxCrossings = 1000, maxIsoStates = 1000,
        exactBudget = {maxNodes = 1, maxSteps = 1, maxPivots = 1}
      }
      (* Disconnected graph: two copies of M4 (chi=4) + isolated vertices *)
      val m4Edges = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
        (5, 1), (5, 4), (6, 0), (6, 2), (7, 1), (7, 3), (8, 2), (8, 4), (9, 3), (9, 0),
        (10, 5), (10, 6), (10, 7), (10, 8), (10, 9)
      ]
      val disconnM4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 24,
        edges = m4Edges @ List.map (fn (u, v) => (u + 11, v + 11)) m4Edges
      })
      val rDisconnM4 = GraphExact.exactColoring GraphLimits.defaultLimits disconnM4
      (* Filtered view dropping hub vertex 0 of W6 leaves C5 (chi=3) *)
      val w6NoHub = GraphCsr.filterNodes (fn u => u <> 0) w6
      val rW6NoHub = GraphExact.exactColoring GraphLimits.defaultLimits w6NoHub
    in
      check ("empty coloring = 0", #numColors rEmpty = 0);
      check ("edgeless coloring = 1",
        #numColors rEdgeless = 1 andalso isProperColoring (edgeless, #colors rEdgeless, 1));
      check ("K3,3 coloring = 2",
        #numColors rK33 = 2 andalso isProperColoring (k33, #colors rK33, 2));
      check ("C5 coloring = 3",
        #numColors rC5 = 3 andalso isProperColoring (c5, #colors rC5, 3));
      check ("Petersen coloring = 3",
        #numColors rPet = 3 andalso isProperColoring (pet, #colors rPet, 3));
      check ("Grotzsch M4 coloring = 4",
        #numColors rM4 = 4 andalso isProperColoring (m4, #colors rM4, 4));
      check ("Disconnected M4 + M4 + isolated coloring = 4",
        #numColors rDisconnM4 = 4 andalso isProperColoring (disconnM4, #colors rDisconnM4, 4));
      check ("Filtered W6 without hub = C5 coloring = 3",
        #numColors rW6NoHub = 3 andalso isProperColoring (w6NoHub, #colors rW6NoHub, 3));
      check ("Wheel W6 (odd rim) coloring = 4",
        #numColors rW6 = 4 andalso isProperColoring (w6, #colors rW6, 4));
      check ("Wheel W7 (even rim) coloring = 3",
        #numColors rW7 = 3 andalso isProperColoring (w7, #colors rW7, 3));
      check ("K6 coloring = 6",
        #numColors rK6 = 6 andalso isProperColoring (k6, #colors rK6, 6));
      check ("exactColoring enforces exactBudget on M4",
        raisesCode GraphError.BudgetExceeded (fn () => GraphExact.exactColoring tinyLim m4))
    end

  fun verifyTspTour (vw : GraphCsr.view, res : GraphExact.tsp_result) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val tour = #tour res
      val es = #edges res
      val activeCount =
        let fun cnt (u, a) = if u >= n then a else cnt (u + 1, if GraphCsr.viewHasNode (vw, u) then a + 1 else a)
        in cnt (0, 0) end
      val k = length tour
      val seen = Array.array (n, false)
      val uniqOk =
        List.all (fn u =>
          u >= 0 andalso u < n andalso GraphCsr.viewHasNode (vw, u)
          andalso not (Array.sub (seen, u))
          andalso (Array.update (seen, u, true); true)) tour
      val tourVec = Vector.fromList tour
      val edgeArr = Vector.fromList es
      val sumW = ref 0.0
      fun edgesOk i =
        if i >= k then true
        else
          let
            val u = Vector.sub (tourVec, i)
            val v = Vector.sub (tourVec, (i + 1) mod k)
            val e = Vector.sub (edgeArr, i)
            val (eu, ev) = GraphCsr.viewEdgeEndpoints (vw, e)
            val isD = GraphCsr.viewEdgeDirected (vw, e)
            val w = GraphCsr.viewEdgeWeight (vw, e)
            val () = sumW := !sumW + w
          in
            GraphCsr.viewHasEdge (vw, e)
            andalso ((eu = u andalso ev = v) orelse (not isD andalso eu = v andalso ev = u))
            andalso edgesOk (i + 1)
          end
    in
      k = activeCount andalso length es = activeCount andalso uniqOk
      andalso (k = 0 orelse edgesOk 0)
      andalso approx (1.0e~7, !sumW, #cost res)
    end

  fun testExactTsp () =
    let
      val empty = GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected)
      val pet = GraphCsr.fullView (GraphGen.petersen GraphCsr.Undirected)
      val k2Undir = GraphCsr.fullView (GraphGen.complete (GraphCsr.Undirected, 2))
      val k2Dir = GraphCsr.fullView (GraphGen.complete (GraphCsr.Directed, 2))

      (* Weighted 5-node Held-Karp test *)
      val w5 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = false},
          {src = 1, dst = 2, weight = 3.0, directed = false},
          {src = 2, dst = 3, weight = 4.0, directed = false},
          {src = 3, dst = 4, weight = 1.0, directed = false},
          {src = 4, dst = 0, weight = 5.0, directed = false},
          {src = 0, dst = 2, weight = 10.0, directed = false},
          {src = 1, dst = 3, weight = 10.0, directed = false},
          {src = 2, dst = 4, weight = 10.0, directed = false}
        ]
      })

      (* 20-vertex Dodecahedron: exercises Simplex subtour-elimination ILP for k >= 15! *)
      val dodec = GraphCsr.fullView (GraphGen.platonic (GraphCsr.Undirected, GraphGen.Dodecahedron))

      (* 15-vertex asymmetric weighted cycle + heavy chords *)
      val cyc15 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 15,
        edges =
          List.tabulate (15, fn i => {src = i, dst = (i + 1) mod 15, weight = 2.0, directed = true})
          @ List.tabulate (15, fn i => {src = i, dst = (i + 2) mod 15, weight = 9.0, directed = true})
      })

      val rEmpty = GraphExact.exactTsp GraphLimits.defaultLimits empty
      val rPet = GraphExact.exactTsp GraphLimits.defaultLimits pet
      val rK2U = GraphExact.exactTsp GraphLimits.defaultLimits k2Undir
      val rK2D = GraphExact.exactTsp GraphLimits.defaultLimits k2Dir
      val rW5 = GraphExact.exactTsp GraphLimits.defaultLimits w5
      val rDodec = GraphExact.exactTsp GraphLimits.defaultLimits dodec
      val rCyc15 = GraphExact.exactTsp GraphLimits.defaultLimits cyc15

      val tinyLim = {
        maxNodes = 1000, maxEdges = 10000, maxCrossings = 1000, maxIsoStates = 1000,
        exactBudget = {maxNodes = 1, maxSteps = 2, maxPivots = 1}
      }

      (* k = 1 with and without self-loop *)
      val k1NoLoop = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 1, edges = []
      })
      val k1Loop = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 1,
        edges = [{src = 0, dst = 0, weight = 3.5, directed = true}]
      })
      (* k = 2 with 4 parallel undirected edges: optimal uses 2 cheapest distinct edges *)
      val k2Multi = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = 2,
        edges = [
          {src = 0, dst = 1, weight = 10.0, directed = false},
          {src = 0, dst = 1, weight = 2.0, directed = false},
          {src = 0, dst = 1, weight = 3.0, directed = false},
          {src = 0, dst = 1, weight = 7.0, directed = false}
        ]
      })
      (* Held-Karp with negative weights and huge weights *)
      val negW4 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = ~5.0, directed = true},
          {src = 1, dst = 2, weight = ~5.0, directed = true},
          {src = 2, dst = 3, weight = ~5.0, directed = true},
          {src = 3, dst = 0, weight = ~5.0, directed = true},
          {src = 0, dst = 2, weight = ~1.0, directed = true},
          {src = 2, dst = 1, weight = ~1.0, directed = true},
          {src = 1, dst = 3, weight = ~1.0, directed = true}
        ]
      })
      val hugeW3 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 8.0e307, directed = true},
          {src = 1, dst = 2, weight = 8.0e307, directed = true},
          {src = 2, dst = 0, weight = 8.0e307, directed = true},
          {src = 0, dst = 2, weight = 1.5e308, directed = true},
          {src = 2, dst = 1, weight = 1.5e308, directed = true},
          {src = 1, dst = 0, weight = 1.5e308, directed = true}
        ]
      })
      (* 15-node Simplex ILP with tiny weights (< 1e-9!) and large offset *)
      val tinyCyc15 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 15,
        edges =
          List.tabulate (15, fn i => {src = i, dst = (i + 1) mod 15, weight = 1.0e~11, directed = true})
          @ List.tabulate (15, fn i => {src = i, dst = (i + 2) mod 15, weight = 5.0e~11, directed = true})
      })
      val offsetCyc15 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 15,
        edges =
          List.tabulate (15, fn i => {src = i, dst = (i + 1) mod 15, weight = 1.0e9 + 1.0e~3, directed = true})
          @ List.tabulate (15, fn i => {src = i, dst = (i + 2) mod 15, weight = 1.0e9 + 9.0e~3, directed = true})
      })
      (* 15-node disconnected union C8 + C7 -> fast NONE *)
      val disconn15 = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 15,
        edges =
          List.tabulate (8, fn i => {src = i, dst = (i + 1) mod 8, weight = 1.0, directed = true})
          @ List.tabulate (7, fn i => {src = 8 + i, dst = 8 + ((i + 1) mod 7), weight = 1.0, directed = true})
      })

      val rK1No = GraphExact.exactTsp GraphLimits.defaultLimits k1NoLoop
      val rK1Yes = GraphExact.exactTsp GraphLimits.defaultLimits k1Loop
      val rK2Multi = GraphExact.exactTsp GraphLimits.defaultLimits k2Multi
      val rNegW4 = GraphExact.exactTsp GraphLimits.defaultLimits negW4
      val rHugeW3 = GraphExact.exactTsp GraphLimits.defaultLimits hugeW3
      val rTiny15 = GraphExact.exactTsp GraphLimits.defaultLimits tinyCyc15
      val rOffset15 = GraphExact.exactTsp GraphLimits.defaultLimits offsetCyc15
      val rDisconn15 = GraphExact.exactTsp GraphLimits.defaultLimits disconn15
    in
      check ("empty TSP", case rEmpty of SOME r => #tour r = [] andalso approx (1.0e~9, #cost r, 0.0) | NONE => false);
      check ("k=1 without loop is NONE", not (Option.isSome rK1No));
      check ("k=1 with loop finds self-loop",
        case rK1Yes of SOME r => verifyTspTour (k1Loop, r) andalso approx (1.0e~9, #cost r, 3.5) | NONE => false);
      check ("k=2 multi-edge selects 2 cheapest distinct edges (cost 5.0)",
        case rK2Multi of
          SOME r =>
            verifyTspTour (k2Multi, r)
            andalso approx (1.0e~9, #cost r, 5.0)
            andalso (case #edges r of [e1, e2] => e1 <> e2 | _ => false)
        | NONE => false);
      check ("Held-Karp negative weights optimal cost = ~20.0",
        case rNegW4 of SOME r => verifyTspTour (negW4, r) andalso approx (1.0e~7, #cost r, ~20.0) | NONE => false);
      check ("Held-Karp huge 8e307 weights avoids posInf NONE",
        case rHugeW3 of SOME r => #edges r = [0, 1, 2] | NONE => false);
      check ("15-node Simplex ILP tiny 1e-11 weights exact optimal",
        case rTiny15 of
          SOME r => verifyTspTour (tinyCyc15, r) andalso approx (1.0e~18, #cost r, 15.0e~11)
        | NONE => false);
      check ("15-node Simplex ILP 1e9+1e-3 offset exact optimal",
        case rOffset15 of
          SOME r => verifyTspTour (offsetCyc15, r) andalso approx (1.0e~4, #cost r, 15.0 * (1.0e9 + 1.0e~3))
        | NONE => false);
      check ("15-node disconnected C8+C7 is NONE", not (Option.isSome rDisconn15));
      check ("Petersen is non-Hamiltonian (NONE)", not (Option.isSome rPet));
      check ("Undirected K2 has no simple 2-cycle (NONE)", not (Option.isSome rK2U));
      check ("Directed K2 has 2-cycle",
        case rK2D of SOME r => verifyTspTour (k2Dir, r) andalso approx (1.0e~7, #cost r, 2.0) | NONE => false);
      check ("Held-Karp 5-node optimal cost = 15.0",
        case rW5 of SOME r => verifyTspTour (w5, r) andalso approx (1.0e~7, #cost r, 15.0) | NONE => false);
      check ("Dodecahedron (20 nodes, Simplex ILP) Hamiltonian tour cost = 20.0",
        case rDodec of SOME r => verifyTspTour (dodec, r) andalso approx (1.0e~7, #cost r, 20.0) | NONE => false);
      check ("15-node directed cycle + chords optimal cost = 30.0",
        case rCyc15 of SOME r => verifyTspTour (cyc15, r) andalso approx (1.0e~7, #cost r, 30.0) | NONE => false);
      check ("exactTsp enforces exactBudget",
        raisesCode GraphError.BudgetExceeded (fn () => GraphExact.exactTsp tinyLim w5))
    end

  fun testExactMinFas () =
    let
      val dag = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (0, 3)]
      })
      val wCycle = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 10.0, directed = true},
          {src = 1, dst = 2, weight = 2.0, directed = true},
          {src = 2, dst = 3, weight = 10.0, directed = true},
          {src = 3, dst = 0, weight = 10.0, directed = true}
        ]
      })
      val withLoop = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 0, weight = 4.0, directed = true},
          {src = 0, dst = 1, weight = 3.0, directed = true},
          {src = 1, dst = 2, weight = 3.0, directed = true},
          {src = 2, dst = 0, weight = 1.0, directed = true}
        ]
      })
      (* Sugiyama-style 6-node graph with 2 back-edges of weight 1.0 and forward edges of weight 5.0 *)
      val sugi = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 5.0, directed = true},
          {src = 1, dst = 2, weight = 5.0, directed = true},
          {src = 2, dst = 0, weight = 1.0, directed = true},
          {src = 2, dst = 3, weight = 5.0, directed = true},
          {src = 3, dst = 4, weight = 5.0, directed = true},
          {src = 4, dst = 5, weight = 5.0, directed = true},
          {src = 5, dst = 3, weight = 1.0, directed = true}
        ]
      })

      val rDag = GraphExact.exactMinFas GraphLimits.defaultLimits dag
      val rWCyc = GraphExact.exactMinFas GraphLimits.defaultLimits wCycle
      val rLoop = GraphExact.exactMinFas GraphLimits.defaultLimits withLoop
      val rSugi = GraphExact.exactMinFas GraphLimits.defaultLimits sugi

      fun remainingIsDag (vw, remEs) =
        let
          val m = GraphCsr.viewEdgeCount vw
          val remArr = Array.array (m, false)
          val () = List.app (fn e => Array.update (remArr, e, true)) remEs
          val subVw = GraphCsr.filterEdges (fn e => not (Array.sub (remArr, e))) vw
        in
          case GraphTraverse.topoSort subVw of
            GraphTraverse.TopoOrder _ => true
          | GraphTraverse.TopoCycle _ => false
        end

      val undirG = GraphCsr.fullView (GraphGen.cycle (GraphCsr.Undirected, 4))
      val emptyUndirG = GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected)
      val tinyLim = {
        maxNodes = 1000, maxEdges = 10000, maxCrossings = 1000, maxIsoStates = 1000,
        exactBudget = {maxNodes = 1, maxSteps = 1, maxPivots = 1}
      }
      val (randDir, _) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Directed, n = 10, p = 0.6, selfLoops = false}
        (Random.fromSeed 0w314)
      val randDirVw = GraphCsr.fullView randDir

      (* Tiny weights (< 1e-9) that unscaled FloatSimplex treated as zero *)
      val tinyFas = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 5.0e~11, directed = true},
          {src = 1, dst = 2, weight = 1.0e~11, directed = true},
          {src = 2, dst = 0, weight = 5.0e~11, directed = true}
        ]
      })
      (* Sub-1e-7 weight distinction previously pruned by hardcoded eps = 1e-7 *)
      val closeFas = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.0 + 2.0e~8, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 2, dst = 0, weight = 2.0, directed = true}
        ]
      })
      (* Zero-weight edge + parallel multi-edges *)
      val zeroMultiFas = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 2,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 1, dst = 0, weight = 2.5, directed = true}
        ]
      })
      val zeroEdgeFas = GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 4.0, directed = true},
          {src = 1, dst = 2, weight = 0.0, directed = true},
          {src = 2, dst = 0, weight = 4.0, directed = true}
        ]
      })
      val revWCyc = GraphCsr.reverseView wCycle
      val rTinyFas = GraphExact.exactMinFas GraphLimits.defaultLimits tinyFas
      val rCloseFas = GraphExact.exactMinFas GraphLimits.defaultLimits closeFas
      val rZeroMulti = GraphExact.exactMinFas GraphLimits.defaultLimits zeroMultiFas
      val rZeroEdge = GraphExact.exactMinFas GraphLimits.defaultLimits zeroEdgeFas
      val rRevWCyc = GraphExact.exactMinFas GraphLimits.defaultLimits revWCyc
    in
      check ("DAG minFAS removes 0 edges",
        null (#removedEdges rDag) andalso approx (1.0e~9, #removedWeight rDag, 0.0));
      check ("weighted cycle removes min-weight edge 1 (weight 2.0)",
        #removedEdges rWCyc = [1] andalso approx (1.0e~7, #removedWeight rWCyc, 2.0)
        andalso remainingIsDag (wCycle, #removedEdges rWCyc));
      check ("reversed weighted cycle removes min-weight edge 1",
        #removedEdges rRevWCyc = [1] andalso approx (1.0e~7, #removedWeight rRevWCyc, 2.0)
        andalso remainingIsDag (revWCyc, #removedEdges rRevWCyc));
      check ("tiny 1e-11 weighted cycle removes min edge 1",
        #removedEdges rTinyFas = [1] andalso approx (1.0e~18, #removedWeight rTinyFas, 1.0e~11)
        andalso remainingIsDag (tinyFas, #removedEdges rTinyFas));
      check ("sub-1e-7 close weights removes exact min edge 1",
        #removedEdges rCloseFas = [1] andalso approx (1.0e~12, #removedWeight rCloseFas, 1.0)
        andalso remainingIsDag (closeFas, #removedEdges rCloseFas));
      check ("parallel multi-edge FAS removes single 2.5 edge over 1.0+2.0",
        #removedEdges rZeroMulti = [2] andalso approx (1.0e~9, #removedWeight rZeroMulti, 2.5)
        andalso remainingIsDag (zeroMultiFas, #removedEdges rZeroMulti));
      check ("zero-weight edge cycle removes weight 0.0 edge",
        #removedEdges rZeroEdge = [1] andalso approx (1.0e~9, #removedWeight rZeroEdge, 0.0)
        andalso remainingIsDag (zeroEdgeFas, #removedEdges rZeroEdge));
      check ("self-loop + cycle removes loop + cheapest edge (weight 5.0)",
        #removedEdges rLoop = [0, 3] andalso approx (1.0e~7, #removedWeight rLoop, 5.0)
        andalso remainingIsDag (withLoop, #removedEdges rLoop));
      check ("Sugiyama 2-SCC graph removes back-edges [2, 6] (weight 2.0)",
        #removedEdges rSugi = [2, 6] andalso approx (1.0e~7, #removedWeight rSugi, 2.0)
        andalso remainingIsDag (sugi, #removedEdges rSugi));
      check ("exactMinFas rejects undirected graph",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphExact.exactMinFas GraphLimits.defaultLimits undirG));
      check ("exactMinFas rejects empty undirected graph",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphExact.exactMinFas GraphLimits.defaultLimits emptyUndirG));
      check ("exactMinFas enforces exactBudget",
        raisesCode GraphError.BudgetExceeded (fn () =>
          GraphExact.exactMinFas tinyLim randDirVw))
    end

  val tests =
    Test.describe "graph/exact"
      [Test.it "max-clique" testMaxClique,
       Test.it "exact-coloring" testExactColoring,
       Test.it "exact-tsp" testExactTsp,
       Test.it "exact-min-fas" testExactMinFas]
end

structure GraphExactTestsMain =
  Main (struct val name = "graph/exact" val tests = GraphExactTests.tests end)
val () = GraphExactTestsMain.main ()
