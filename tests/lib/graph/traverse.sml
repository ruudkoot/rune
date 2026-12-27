(* libraries: test/unit graph collections random *)
(* Unit, differential, and 100k-node iterative stack-safety tests for GraphTraverse:
   BFS/DFS visitors, bidirBfs, topoSort, SCC (Tarjan & Kosaraju), WCC, 2-ECC,
   O(1) LCA, Eulerian trails/circuits, and Feedback Arc Set. *)
structure GraphTraverseTests =
struct
  val check = Expect.that

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun sortLists (xs : int list list) : int list list =
    ListSort.sort (fn (a, b) => List.collate Int.compare (a, b))
      (List.map (ListSort.sortUnique Int.compare) xs)

  fun testBfsAndDfsVisitors () =
    let
      (* CLRS-style digraph with tree, back, forward, cross edges *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [
          (0, 1), (0, 2),
          (1, 3),
          (2, 1), (2, 4),
          (3, 2),
          (4, 3), (4, 5)
        ]
      }
      val vw = GraphCsr.fullView g
      val bfsDisc = ref []
      val bfsTree = ref []
      val bfsNonTree = ref []
      val bfsFin = ref []
      val () = GraphTraverse.bfsVisit (vw, [0], {
        discoverVertex = fn u => bfsDisc := u :: !bfsDisc,
        examineEdge = fn _ => (),
        treeEdge = fn (u, v, _) => bfsTree := (u, v) :: !bfsTree,
        nonTreeEdge = fn (u, v, _) => bfsNonTree := (u, v) :: !bfsNonTree,
        finishVertex = fn u => bfsFin := u :: !bfsFin
      })
      val dfsDisc = ref []
      val dfsFin = ref []
      val dfsTree = ref []
      val dfsBack = ref []
      val dfsFwdCross = ref []
      val () = GraphTraverse.dfsVisitAll (vw, {
        discoverVertex = fn u => dfsDisc := u :: !dfsDisc,
        examineEdge = fn _ => (),
        treeEdge = fn (u, v, _) => dfsTree := (u, v) :: !dfsTree,
        backEdge = fn (u, v, _) => dfsBack := (u, v) :: !dfsBack,
        forwardOrCrossEdge = fn (u, v, _) => dfsFwdCross := (u, v) :: !dfsFwdCross,
        finishVertex = fn u => dfsFin := u :: !dfsFin
      })
      (* Undirected tree must emit 0 backEdges *)
      val utree = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (1, 3)]
      }
      val uBack = ref 0
      val uTree = ref 0
      val () = GraphTraverse.dfsVisit (GraphCsr.fullView utree, [0], {
        discoverVertex = fn _ => (),
        examineEdge = fn _ => (),
        treeEdge = fn _ => uTree := !uTree + 1,
        backEdge = fn _ => uBack := !uBack + 1,
        forwardOrCrossEdge = fn _ => (),
        finishVertex = fn _ => ()
      })
    in
      check ("bfs discovers all 6 nodes in level order",
        List.rev (!bfsDisc) = [0, 1, 2, 3, 4, 5] andalso length (!bfsTree) = 5);
      check ("bfs finishes all 6 nodes", length (!bfsFin) = 6);
      check ("bfs nonTree edges count", length (!bfsNonTree) = 3);
      check ("dfs discovers and finishes all 6 nodes",
        length (!dfsDisc) = 6 andalso length (!dfsFin) = 6);
      check ("dfs tree + back + fwdCross = 8 edges",
        length (!dfsTree) + length (!dfsBack) + length (!dfsFwdCross) = 8);
      check ("dfs detects back edges (2, 1) and (4, 3)",
        List.exists (fn p => p = (2, 1)) (!dfsBack) andalso
        List.exists (fn p => p = (4, 3)) (!dfsBack));
      check ("undirected tree has 3 tree edges and 0 back edges",
        !uTree = 3 andalso !uBack = 0);
      check ("bfsVisit rejects out-of-range root",
        raisesCode GraphError.InvalidNode (fn () =>
          GraphTraverse.bfsVisit (vw, [99], GraphTraverse.defaultBfsVisitor)))
    end

  fun bfsDistOracle (vw : GraphCsr.view, src : int, dst : int) : int option =
    let
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, ~1)
      val q = DynArray.new (n, 0)
      val head = ref 0
      val () =
        if GraphCsr.viewHasNode (vw, src) then
          (Array.update (dist, src, 0); DynArray.push (q, src))
        else ()
      fun loop () =
        if !head >= DynArray.length q then ()
        else
          let
            val u = DynArray.sub (q, !head)
            val () = head := !head + 1
            val du = Array.sub (dist, u)
          in
            GraphCsr.viewFoldOut (fn (v, _, ()) =>
              if Array.sub (dist, v) = ~1 then
                (Array.update (dist, v, du + 1); DynArray.push (q, v))
              else ()) () (vw, u);
            loop ()
          end
      val () = loop ()
      val d = Array.sub (dist, dst)
    in
      if d < 0 orelse not (GraphCsr.viewHasNode (vw, dst)) then NONE else SOME d
    end

  fun verifyPath (vw : GraphCsr.view, src : int, dst : int,
                  {nodes : int list, edges : int list}) : bool =
    case nodes of
      [] => false
    | first :: rest =>
        first = src andalso List.last nodes = dst andalso
        length nodes = length edges + 1 andalso
        let
          fun walk ([_], []) = true
            | walk (u :: (ns as v :: _), e :: es) =
                if not (GraphCsr.viewHasEdge (vw, e)) then false
                else
                  let
                    val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val ok =
                      if GraphCsr.viewEdgeDirected (vw, e) then a = u andalso b = v
                      else (a = u andalso b = v) orelse (a = v andalso b = u)
                  in
                    ok andalso walk (ns, es)
                  end
            | walk _ = false
        in
          walk (nodes, edges)
        end

  fun testBidirBfs () =
    let
      fun checkGraphs (seed, 0) = true
        | checkGraphs (gen, k) =
            let
              val (n, g1) = Random.int (4, 18) gen
              val (m, g2) = Random.int (0, n * 3) g1
              val (isDir, g3) = Random.bool g2
              fun mkEdges (0, g, acc) = (acc, g)
                | mkEdges (i, g, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                    in
                      mkEdges (i - 1, gb, (u, v) :: acc)
                    end
              val (es, g4) = mkEdges (m, g3, [])
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = if isDir then GraphCsr.Directed else GraphCsr.Undirected,
                nodeCount = n,
                edges = es
              }
              val (dropNode, g5) = Random.int (0, n - 1) g4
              val (useFilter, g6) = Random.bool g5
              val (useRev, g7) = Random.bool g6
              val vw0 = GraphCsr.fullView csr
              val vw1 = if useFilter then GraphCsr.filterNodes (fn u => u <> dropNode) vw0 else vw0
              val vw = if useRev then GraphCsr.reverseView vw1 else vw1
              val (s, g8) = Random.int (0, n - 1) g7
              val (t, g9) = Random.int (0, n - 1) g8
              val got = GraphTraverse.bidirBfs (vw, s, t)
              val exp = bfsDistOracle (vw, s, t)
              val ok =
                case (got, exp) of
                  (NONE, NONE) => true
                | (SOME p, SOME d) =>
                    length (#edges p) = d andalso verifyPath (vw, s, t, p)
                | _ => false
            in
              ok andalso checkGraphs (g9, k - 1)
            end
    in
      check ("bidirBfs matches BFS distance & valid path on 80 random/filtered/reversed views",
        checkGraphs (Random.fromSeed 0w12345, 80))
    end

  fun testTopoSortAndCycles () =
    let
      val dag = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [(5, 2), (5, 0), (4, 0), (4, 1), (2, 3), (3, 1)]
      }
      val cycG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 1), (3, 4)]
      }
      val loopG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [(0, 1), (1, 1), (1, 2)]
      }
      fun isTopoOrder (vw, ord) =
        let
          val n = GraphCsr.viewNodeCount vw
          val pos = Array.array (n, ~1)
          fun assign (i, []) = ()
            | assign (i, u :: us) = (Array.update (pos, u, i); assign (i + 1, us))
          val () = assign (0, ord)
          val ok = ref true
          fun scan u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (vw, u) then
                 GraphCsr.viewFoldOut (fn (v, _, ()) =>
                   if Array.sub (pos, u) >= Array.sub (pos, v) then ok := false else ()) () (vw, u)
               else ();
               scan (u + 1))
        in
          scan 0;
          !ok
        end
      fun isValidCycle (vw, {nodes, edges}) =
        not (null nodes) andalso length nodes = length edges andalso
        let
          val first = hd nodes
          fun checkStep ([u], [e]) =
                GraphCsr.viewHasEdge (vw, e) andalso GraphCsr.viewEdgeEndpoints (vw, e) = (u, first)
            | checkStep (u :: (ns as v :: _), e :: es) =
                GraphCsr.viewHasEdge (vw, e) andalso GraphCsr.viewEdgeEndpoints (vw, e) = (u, v)
                andalso checkStep (ns, es)
            | checkStep _ = false
        in
          checkStep (nodes, edges)
        end
      val resKahn = GraphTraverse.topoSort (GraphCsr.fullView dag)
      val resDfs = GraphTraverse.topoSortDfs (GraphCsr.fullView dag)
      val resCyc1 = GraphTraverse.topoSort (GraphCsr.fullView cycG)
      val resCyc2 = GraphTraverse.topoSortDfs (GraphCsr.fullView cycG)
      val resLoop = GraphTraverse.topoSort (GraphCsr.fullView loopG)
      val und = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 2, edges = [(0, 1)]}
    in
      check ("Kahn topoSort valid",
        case resKahn of GraphTraverse.TopoOrder ord => length ord = 6 andalso isTopoOrder (GraphCsr.fullView dag, ord) | _ => false);
      check ("DFS topoSort valid",
        case resDfs of GraphTraverse.TopoOrder ord => length ord = 6 andalso isTopoOrder (GraphCsr.fullView dag, ord) | _ => false);
      check ("Kahn cycle witness valid",
        case resCyc1 of GraphTraverse.TopoCycle c => isValidCycle (GraphCsr.fullView cycG, c) | _ => false);
      check ("DFS cycle witness valid",
        case resCyc2 of GraphTraverse.TopoCycle c => isValidCycle (GraphCsr.fullView cycG, c) | _ => false);
      check ("Self-loop cycle witness valid",
        case resLoop of GraphTraverse.TopoCycle c => isValidCycle (GraphCsr.fullView loopG, c) | _ => false);
      check ("Undirected topoSort rejected",
        raisesCode GraphError.InvalidArgument (fn () => GraphTraverse.topoSort (GraphCsr.fullView und)))
    end

  fun testSccWccTwoEcc () =
    let
      fun checkRandomScc (seed, 0) = true
        | checkRandomScc (gen, k) =
            let
              val (n, g1) = Random.int (1, 20) gen
              val (m, g2) = Random.int (0, n * 3) g1
              fun mk (0, g, acc) = (acc, g)
                | mk (i, g, acc) =
                    let val (u, ga) = Random.int (0, n - 1) g
                        val (v, gb) = Random.int (0, n - 1) ga
                    in mk (i - 1, gb, (u, v) :: acc) end
              val (es, g3) = mk (m, g2, [])
              val csr = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = n, edges = es}
              val vw = GraphCsr.fullView csr
              val t = GraphTraverse.sccTarjan vw
              val ko = GraphTraverse.sccKosaraju vw
              val samePartition =
                #count t = #count ko andalso
                sortLists (Vector.foldr op:: [] (#components t)) =
                sortLists (Vector.foldr op:: [] (#components ko))
              fun checkRevTopo (compOf : int vector) =
                let
                  val ok = ref true
                  fun scan u =
                    if u >= n then ()
                    else
                      (GraphCsr.viewFoldOut (fn (v, _, ()) =>
                         let val cu = Vector.sub (compOf, u)
                             val cv = Vector.sub (compOf, v)
                         in if cu <> cv andalso cu <= cv then ok := false else () end) () (vw, u);
                       scan (u + 1))
                in scan 0; !ok end
            in
              samePartition andalso checkRevTopo (#componentOf t) andalso checkRevTopo (#componentOf ko)
              andalso checkRandomScc (g3, k - 1)
            end

      (* Two triangles connected by a bridge, plus a 2-edge parallel pair (not a bridge!) *)
      val bridgeG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 8,
        edges = [
          (0, 1), (1, 2), (2, 0),   (* triangle 0-1-2 *)
          (2, 3),                   (* edge 3: bridge! *)
          (3, 4), (4, 5), (5, 3),   (* triangle 3-4-5 *)
          (5, 6), (5, 6),           (* parallel edges 7,8: NOT bridges! *)
          (6, 7)                    (* edge 9: bridge! *)
        ]
      }
      val te = GraphTraverse.twoEdgeConnected (GraphCsr.fullView bridgeG)
      val wccR = GraphTraverse.wcc (GraphCsr.filterNodes (fn u => u <> 2) (GraphCsr.fullView bridgeG))
    in
      check ("Tarjan and Kosaraju agree on 60 random digraphs & satisfy reverse topo order",
        checkRandomScc (Random.fromSeed 0w777, 60));
      check ("twoEdgeConnected finds exact bridges (3 and 9, not parallel edges)",
        #bridges te = [3, 9]);
      check ("twoEdgeConnected finds 3 components",
        sortLists (Vector.foldr op:: [] (#components (#components te))) = [[0, 1, 2], [3, 4, 5, 6], [7]]);
      check ("wcc on filtered view removes vertex 2 cleanly",
        #count wccR = 2 andalso
        sortLists (Vector.foldr op:: [] (#components wccR)) = [[0, 1], [3, 4, 5, 6, 7]])
    end

  fun testLca () =
    let
      (* 40-node tree spanning > 2 blocks of size 16 *)
      val n = 40
      val edges = List.tabulate (n - 1, fn i => ((i * 7 + 3) mod (i + 1), i + 1))
      val parent = Array.array (n, ~1)
      val depth = Array.array (n, 0)
      val () = List.app (fn (p, c) =>
        (Array.update (parent, c, p);
         Array.update (depth, c, Array.sub (depth, p) + 1))) edges
      fun naiveLca (u, v) =
        let
          fun lift (x, d) = if d = 0 then x else lift (Array.sub (parent, x), d - 1)
          val du = Array.sub (depth, u)
          val dv = Array.sub (depth, v)
          val (u', v') = if du >= dv then (lift (u, du - dv), v) else (u, lift (v, dv - du))
          fun climb (x, y) = if x = y then x else climb (Array.sub (parent, x), Array.sub (parent, y))
        in
          climb (u', v')
        end
      val csrU = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = n, edges = edges}
      val tbl = GraphTraverse.lcaInit (GraphCsr.fullView csrU, 0)
      val allOk = ref true
      fun checkPairs (u, v) =
        if u >= n then ()
        else if v >= n then checkPairs (u + 1, 0)
        else
          (if GraphTraverse.lcaQuery (tbl, u, v) <> SOME (naiveLca (u, v)) then allOk := false else ();
           checkPairs (u, v + 1))
      val () = checkPairs (0, 0)
      val cyc = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}
    in
      check ("O(1) sparse-table LCA matches naive LCA on all 1600 pairs", !allOk);
      check ("lcaDepth matches", GraphTraverse.lcaDepth (tbl, 39) = SOME (Array.sub (depth, 39)));
      check ("lcaInit rejects cycle",
        raisesCode GraphError.InvalidArgument (fn () => GraphTraverse.lcaInit (GraphCsr.fullView cyc, 0)))
    end

  fun verifyEuler (vw : GraphCsr.view, isCircuit : bool, {nodes : int list, edges : int list}) : bool =
    let
      val m = GraphCsr.viewEdgeCount vw
      val visEdges = ref []
      val n = GraphCsr.viewNodeCount vw
      fun collect u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             GraphCsr.viewFoldOut (fn (v, e, ()) =>
               if GraphCsr.viewEdgeDirected (vw, e) orelse u <= v then
                 visEdges := e :: !visEdges
               else ()) () (vw, u)
           else ();
           collect (u + 1))
      val () = collect 0
      val expectedEdges = ListSort.sortUnique Int.compare (!visEdges)
      val gotEdges = ListSort.sortUnique Int.compare edges
    in
      length edges = length expectedEdges andalso gotEdges = expectedEdges andalso
      length nodes = length edges + 1 andalso
      (not isCircuit orelse null edges orelse hd nodes = List.last nodes) andalso
      let
        fun walk ([_], []) = true
          | walk (u :: (ns as v :: _), e :: es) =
              let
                val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                val ok =
                  if GraphCsr.viewEdgeDirected (vw, e) then a = u andalso b = v
                  else (a = u andalso b = v) orelse (a = v andalso b = u)
              in
                ok andalso walk (ns, es)
              end
          | walk _ = false
      in
        walk (nodes, edges)
      end
    end

  fun testEulerianAndFas () =
    let
      (* Directed Eulerian circuit with multi-edges and self-loop *)
      val dirCyc = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [(0, 1), (1, 1), (1, 2), (2, 0), (0, 2), (2, 0)]
      }
      (* Directed trail (not circuit) *)
      val dirTrail = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 0), (0, 3)]
      }
      (* Undirected Eulerian circuit & Konigsberg failure *)
      val undCyc = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3)] (* K4: all deg 3 -> trail NONE! *)
      }
      val undOk = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 0), (2, 3), (3, 4), (4, 2)]
      }
      val undTrail = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)]
      }
      val undSingleLoop = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 1,
        edges = [(0, 0)]
      }
      val undEdgePlusLoop = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        edges = [(0, 1), (0, 0)]
      }
      val undTriPlusLoop = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [(0, 1), (1, 2), (2, 0), (0, 0)]
      }
      (* FAS test on cyclic digraph with self-loop *)
      val fasG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 0), (2, 3), (3, 4), (4, 2), (1, 1), (0, 3)]
      }
      fun checkFas alg =
        let
          val {order, removedEdges} = GraphTraverse.feedbackArcSet alg (GraphCsr.fullView fasG)
          val remVw = GraphCsr.filterEdges (fn e =>
            not (List.exists (fn r => r = e) removedEdges)) (GraphCsr.fullView fasG)
        in
          length order = 5 andalso
          case GraphTraverse.topoSort remVw of
            GraphTraverse.TopoOrder _ => true
          | GraphTraverse.TopoCycle _ => false
        end
    in
      check ("directed Eulerian circuit valid",
        case GraphTraverse.eulerianCircuit (GraphCsr.fullView dirCyc) of
          SOME r => verifyEuler (GraphCsr.fullView dirCyc, true, r)
        | NONE => false);
      check ("directed trail is not circuit, but is valid trail",
        not (Option.isSome (GraphTraverse.eulerianCircuit (GraphCsr.fullView dirTrail))) andalso
        case GraphTraverse.eulerianTrail (GraphCsr.fullView dirTrail) of
          SOME r => verifyEuler (GraphCsr.fullView dirTrail, false, r)
        | NONE => false);
      check ("K4 undirected has no Eulerian trail",
        not (Option.isSome (GraphTraverse.eulerianTrail (GraphCsr.fullView undCyc))));
      check ("undirected bowtie has Eulerian circuit",
        case GraphTraverse.eulerianCircuit (GraphCsr.fullView undOk) of
          SOME r => verifyEuler (GraphCsr.fullView undOk, true, r)
        | NONE => false);
      check ("undirected square+diagonal has Eulerian trail",
        case GraphTraverse.eulerianTrail (GraphCsr.fullView undTrail) of
          SOME r => verifyEuler (GraphCsr.fullView undTrail, false, r)
        | NONE => false);
      check ("undirected 1-node 1-loop has Eulerian circuit and trail",
        (case GraphTraverse.eulerianCircuit (GraphCsr.fullView undSingleLoop) of
           SOME r => verifyEuler (GraphCsr.fullView undSingleLoop, true, r)
         | NONE => false)
        andalso
        (case GraphTraverse.eulerianTrail (GraphCsr.fullView undSingleLoop) of
           SOME r => verifyEuler (GraphCsr.fullView undSingleLoop, false, r)
         | NONE => false));
      check ("undirected edge (0,1) + loop (0,0) has trail (not circuit)",
        not (Option.isSome (GraphTraverse.eulerianCircuit (GraphCsr.fullView undEdgePlusLoop)))
        andalso
        (case GraphTraverse.eulerianTrail (GraphCsr.fullView undEdgePlusLoop) of
           SOME r => verifyEuler (GraphCsr.fullView undEdgePlusLoop, false, r)
         | NONE => false));
      check ("undirected triangle + loop has Eulerian circuit",
        case GraphTraverse.eulerianCircuit (GraphCsr.fullView undTriPlusLoop) of
          SOME r => verifyEuler (GraphCsr.fullView undTriPlusLoop, true, r)
        | NONE => false);
      check ("FAS EadesLinSmyth leaves strictly acyclic remainder", checkFas GraphTraverse.FasEadesLinSmyth);
      check ("FAS BergerShor leaves strictly acyclic remainder", checkFas GraphTraverse.FasBergerShor)
    end

  fun test100kPathStackSafety () =
    let
      val n = 100000
      val m = n - 1
      val csr = GraphCsr.fromCsr {
        direction = GraphCsr.Directed,
        nodeCount = n,
        outPtr = Vector.tabulate (n + 1, fn i => if i = n then m else i),
        outDst = Vector.tabulate (m, fn i => i + 1),
        outEdge = Vector.tabulate (m, fn i => i),
        edgeSrc = Vector.tabulate (m, fn i => i),
        edgeDst = Vector.tabulate (m, fn i => i + 1),
        edgeWeights = NONE,
        edgeDirected = NONE
      }
      val vw = GraphCsr.fullView csr
      val bfsCnt = ref 0
      val dfsCnt = ref 0
    in
      GraphTraverse.bfsVisit (vw, [0], {
        discoverVertex = fn _ => bfsCnt := !bfsCnt + 1,
        examineEdge = fn _ => (),
        treeEdge = fn _ => (),
        nonTreeEdge = fn _ => (),
        finishVertex = fn _ => ()
      });
      GraphTraverse.dfsVisit (vw, [0], {
        discoverVertex = fn _ => dfsCnt := !dfsCnt + 1,
        examineEdge = fn _ => (),
        treeEdge = fn _ => (),
        backEdge = fn _ => (),
        forwardOrCrossEdge = fn _ => (),
        finishVertex = fn _ => ()
      });
      check ("100k path BFS & DFS visit all 100000 nodes iteratively",
        !bfsCnt = n andalso !dfsCnt = n);
      check ("100k path bidirBfs reaches n-1 in 99999 edges",
        case GraphTraverse.bidirBfs (vw, 0, n - 1) of
          SOME {edges, ...} => length edges = m
        | NONE => false);
      check ("100k path topoSort",
        case GraphTraverse.topoSort vw of
          GraphTraverse.TopoOrder ord => hd ord = 0 andalso List.last ord = n - 1
        | _ => false);
      check ("100k path Tarjan SCC",
        #count (GraphTraverse.sccTarjan vw) = n);
      check ("100k path Kosaraju SCC",
        #count (GraphTraverse.sccKosaraju vw) = n);
      check ("100k path WCC",
        #count (GraphTraverse.wcc vw) = 1);
      check ("100k path 2ECC",
        length (#bridges (GraphTraverse.twoEdgeConnected vw)) = m);
      check ("100k path LCA query",
        GraphTraverse.lcaQuery (GraphTraverse.lcaInit (vw, 0), 12345, 98765) = SOME 12345);
      check ("100k path Eulerian trail",
        case GraphTraverse.eulerianTrail vw of
          SOME {edges, ...} => length edges = m
        | NONE => false);
      check ("100k path FAS",
        null (#removedEdges (GraphTraverse.feedbackArcSet GraphTraverse.FasEadesLinSmyth vw)))
    end

  fun testSpqrMultiRNodeRegression () =
    let
      fun skeletonEndpoints (GraphTraverse.RealEdge {src, dst, ...}) = (src, dst)
        | skeletonEndpoints (GraphTraverse.VirtualEdge {src, dst, ...}) = (src, dst)

      fun isSimple3Connected (nOrig : int, verts : int list, es : GraphTraverse.skeleton_edge list) : bool =
        let
          val k = length verts
          val pairs = List.map skeletonEndpoints es
          val csr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = nOrig,
            edges = pairs
          }
          val inVert = Array.array (nOrig, false)
          val () = List.app (fn v => Array.update (inVert, v, true)) verts
          val vw = GraphCsr.filterNodes (fn u => Array.sub (inVert, u)) (GraphCsr.fullView csr)
          fun checkPairs [] = true
            | checkPairs (u :: rest) =
                let
                  fun inner [] = true
                    | inner (v :: rs) =
                        let
                          val subVw = GraphCsr.filterNodes (fn x => x <> u andalso x <> v) vw
                        in
                          #count (GraphTraverse.wcc subVw) = 1 andalso inner rs
                        end
                in
                  inner rest andalso checkPairs rest
                end
        in
          k >= 4 andalso not (GraphCsr.isMulti csr) andalso not (GraphCsr.hasSelfLoops csr)
          andalso checkPairs verts
        end

      fun verifySpqr (nOrig : int, es : (int * int) list, expectedR : int) : bool =
        let
          val g = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = nOrig,
            edges = es
          }
          val trees = GraphTraverse.spqrTree (GraphCsr.fullView g)
        in
          case trees of
            [tr] =>
              let
                val tNodes = #treeNodes tr
                val tEdges = #treeEdges tr
                val nt = Vector.length tNodes
                val rCnt = ref 0
                val ok = ref (length tEdges = nt - 1)
                val () = Vector.appi (fn (_, nd) =>
                  case #kind nd of
                    GraphTraverse.RNode =>
                      (rCnt := !rCnt + 1;
                       if not (isSimple3Connected (nOrig, #nodes nd, #edges nd)) then
                         ok := false
                       else ())
                  | _ => ()) tNodes
                val () = List.app (fn (a, b) =>
                  case (#kind (Vector.sub (tNodes, a)), #kind (Vector.sub (tNodes, b))) of
                    (GraphTraverse.SNode, GraphTraverse.SNode) => ok := false
                  | (GraphTraverse.PNode, GraphTraverse.PNode) => ok := false
                  | _ => ()) tEdges
              in
                !ok andalso !rCnt = expectedR
              end
          | _ => false
        end

      fun relabelEdges (n : int, es : (int * int) list, gen0 : Random.gen) : (int * int) list * Random.gen =
        let
          val perm = Array.tabulate (n, fn i => i)
          fun shuf (i, g) =
            if i <= 0 then g
            else
              let
                val (j, g') = Random.int (0, i) g
                val t = Array.sub (perm, i)
              in
                Array.update (perm, i, Array.sub (perm, j));
                Array.update (perm, j, t);
                shuf (i - 1, g')
              end
          val gen1 = shuf (n - 1, gen0)
          val es' = List.map (fn (u, v) => (Array.sub (perm, u), Array.sub (perm, v))) es
        in
          (es', gen1)
        end

      (* Two K4-e glued at vertices {0, 1}: 2 R-nodes + 1 P-node *)
      val twoK4e = [
        (0, 2), (0, 3), (1, 2), (1, 3), (2, 3),
        (0, 4), (0, 5), (1, 4), (1, 5), (4, 5)
      ]

      (* K4 with every edge replaced by a K4-e: 16 nodes, 30 edges, 7 R-nodes *)
      val k4WithK4e =
        let
          val basePairs = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
          fun build ([], _, acc) = acc
            | build ((u, v) :: rest, nxt, acc) =
                let val a = nxt val b = nxt + 1
                in build (rest, nxt + 2, (u, a) :: (u, b) :: (v, a) :: (v, b) :: (a, b) :: acc) end
        in
          build (basePairs, 4, [])
        end

      fun testRelabels (n, es, expR, 0, _) = true
        | testRelabels (n, es, expR, k, g) =
            let val (es', g') = relabelEdges (n, es, g)
            in verifySpqr (n, es', expR) andalso testRelabels (n, es, expR, k - 1, g') end
    in
      check ("SPQR 2x(K4-e) across 15 relabelings yields 2 genuine 3-connected R-nodes",
        testRelabels (6, twoK4e, 2, 15, Random.fromSeed 0w101));
      check ("SPQR K4-with-K4-e across 15 relabelings yields 7 genuine 3-connected R-nodes",
        testRelabels (16, k4WithK4e, 7, 15, Random.fromSeed 0w202))
    end

  val tests =
    Test.describe "graph/traverse"
      [Test.it "bfs-and-dfs-visitors" testBfsAndDfsVisitors,
       Test.it "bidir-bfs" testBidirBfs,
       Test.it "toposort-and-cycles" testTopoSortAndCycles,
       Test.it "scc-wcc-2ecc" testSccWccTwoEcc,
       Test.it "lca-sparse-table" testLca,
       Test.it "eulerian-and-fas" testEulerianAndFas,
       Test.it "spqr-multi-r-node-regression" testSpqrMultiRNodeRegression,
       Test.it "100k-path-stack-safety" test100kPathStackSafety]
end

structure GraphTraverseTestsMain =
  Main (struct val name = "graph/traverse" val tests = GraphTraverseTests.tests end)
val () = GraphTraverseTestsMain.main ()
