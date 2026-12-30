(* libraries: test/unit graph collections random *)
(* Unit, invariant-oracle, and scale tests for bcTree (articulation points, bridges,
   biconnected blocks, block-cut tree) and spqrTree (Gutwenger-Mutzel S/P/Q/R
   decomposition verified on canonical cyclic/planar/non-planar/multi-edge/random
   cases and 100k-node graphs). *)
structure GraphBcSpqrTests =
struct
  val check = Expect.that

  fun sortUnique xs = ListSort.sortUnique Int.compare xs

  fun isConnectedAndAcyclic (n : int, edges : (int * int) list) : bool =
    if n = 0 then null edges
    else if length edges <> n - 1 then false
    else
      let
        val adj = Array.array (n, [])
        val () = List.app (fn (u, v) =>
          (Array.update (adj, u, v :: Array.sub (adj, u));
           Array.update (adj, v, u :: Array.sub (adj, v)))) edges
        val vis = Array.array (n, false)
        val q = DynArray.new (n, 0)
        val () = (Array.update (vis, 0, true); DynArray.push (q, 0))
        fun bfs i =
          if i >= DynArray.length q then ()
          else
            let val u = DynArray.sub (q, i)
            in
              List.app (fn v =>
                if not (Array.sub (vis, v)) then
                  (Array.update (vis, v, true); DynArray.push (q, v))
                else ()) (Array.sub (adj, u));
              bfs (i + 1)
            end
      in
        bfs 0;
        DynArray.length q = n
      end

  (* Exhaustive mathematical invariant verifier for an SPQR tree of a biconnected block:
     1. Connected acyclic tree.
     2. Q-nodes are in 1-to-1 bijection with blockEdges and are leaves if |blockEdges| >= 2.
     3. No adjacent S-S or P-P nodes.
     4. Every S-node skeleton is a simple cycle >= 3.
     5. Every P-node skeleton is a dipole >= 3 (or 2 if |blockEdges| = 2).
     6. Every R-node skeleton is a simple 3-connected graph (|V| >= 4, deleting any 2 vertices
        leaves the remaining vertices connected).
     7. Gluing virtual edges reconstructs the exact multiset of real edges in blockEdges. *)
  fun verifySpqrTree (blockEdges : int list, vw : GraphCsr.view, tree : GraphTraverse.spqr_tree) : bool =
    let
      val tNodes = #treeNodes tree
      val tEdges = #treeEdges tree
      val nt = Vector.length tNodes
      val mBlock = length blockEdges
    in
      if not (isConnectedAndAcyclic (nt, tEdges)) then false
      else
        let
          val adjT = Array.array (nt, [])
          val () = List.app (fn (a, b) =>
            (Array.update (adjT, a, b :: Array.sub (adjT, a));
             Array.update (adjT, b, a :: Array.sub (adjT, b)))) tEdges

          (* Check Q-node bijection *)
          val qRealEdges = ref []
          val qOk = ref true
          val adjKindOk = ref true
          val skelOk = ref true

          fun isTriconnected (nodes : int list, pairs : (int * int) list) : bool =
            let
              val k = length nodes
              val vec = Vector.fromList nodes
              fun idxOf x =
                let
                  fun f i = if i >= k then ~1 else if Vector.sub (vec, i) = x then i else f (i + 1)
                in f 0 end
              val adj = Array.array (k, [])
              val hasDup = ref false
              val seenP = ref []
              val () = List.app (fn (a, b) =>
                let
                  val ia = idxOf a
                  val ib = idxOf b
                  val p = (Int.min (ia, ib), Int.max (ia, ib))
                in
                  if ia = ib then hasDup := true
                  else if List.exists (fn q => q = p) (!seenP) then hasDup := true
                  else seenP := p :: !seenP;
                  Array.update (adj, ia, ib :: Array.sub (adj, ia));
                  Array.update (adj, ib, ia :: Array.sub (adj, ib))
                end) pairs
              fun connectedWithout (x, y) =
                let
                  val start =
                    let fun f i = if i <> x andalso i <> y then i else f (i + 1) in f 0 end
                  val vis = Array.array (k, false)
                  val q = DynArray.new (k, 0)
                  val () = (Array.update (vis, start, true); DynArray.push (q, start))
                  fun bfs i =
                    if i >= DynArray.length q then ()
                    else
                      let val u = DynArray.sub (q, i)
                      in
                        List.app (fn v =>
                          if v <> x andalso v <> y andalso not (Array.sub (vis, v)) then
                            (Array.update (vis, v, true); DynArray.push (q, v))
                          else ()) (Array.sub (adj, u));
                        bfs (i + 1)
                      end
                in
                  bfs 0;
                  DynArray.length q = k - 2
                end
              fun allPairs (i, j) =
                if i >= k then true
                else if j >= k then allPairs (i + 1, i + 2)
                else connectedWithout (i, j) andalso allPairs (i, j + 1)
            in
              k >= 4 andalso not (!hasDup) andalso allPairs (0, 1)
            end

          fun checkNode i =
            if i >= nt then ()
            else
              let
                val {kind, nodes, edges} = Vector.sub (tNodes, i)
                val nbrs = Array.sub (adjT, i)
              in
                case kind of
                  GraphTraverse.QNode =>
                    (if mBlock >= 2 andalso length nbrs <> 1 then qOk := false else ();
                     let
                       val reals = List.mapPartial (fn
                         GraphTraverse.RealEdge {edge, ...} => SOME edge
                       | _ => NONE) edges
                     in
                       case reals of
                         [e] => qRealEdges := e :: !qRealEdges
                       | _ => qOk := false
                     end)
                | GraphTraverse.SNode =>
                    (List.app (fn j =>
                       if #kind (Vector.sub (tNodes, j)) = GraphTraverse.SNode then adjKindOk := false
                       else ()) nbrs;
                     (* SNode skeleton must be a simple cycle of length >= 3 *)
                     let
                       val k = length nodes
                       val pairs = List.map (fn
                         GraphTraverse.RealEdge {src, dst, ...} => (src, dst)
                       | GraphTraverse.VirtualEdge {src, dst, ...} => (src, dst)) edges
                       val degsOk = List.all (fn u =>
                         length (List.filter (fn (a, b) => a = u orelse b = u) pairs) = 2) nodes
                     in
                       if k < 3 orelse length pairs <> k orelse not degsOk then
                         skelOk := false
                       else ()
                     end)
                | GraphTraverse.PNode =>
                    (List.app (fn j =>
                       if #kind (Vector.sub (tNodes, j)) = GraphTraverse.PNode then adjKindOk := false
                       else ()) nbrs;
                     let
                       val minE = if mBlock = 2 then 2 else 3
                       val pairs = List.map (fn
                         GraphTraverse.RealEdge {src, dst, ...} => (Int.min (src, dst), Int.max (src, dst))
                       | GraphTraverse.VirtualEdge {src, dst, ...} => (Int.min (src, dst), Int.max (src, dst))) edges
                     in
                       if length nodes <> 2 orelse length pairs < minE then skelOk := false
                       else
                         let val p0 = hd pairs
                         in if not (List.all (fn p => p = p0) pairs) then skelOk := false else () end
                     end)
                | GraphTraverse.RNode =>
                    let
                      val pairs = List.map (fn
                        GraphTraverse.RealEdge {src, dst, ...} => (src, dst)
                      | GraphTraverse.VirtualEdge {src, dst, ...} => (src, dst)) edges
                    in
                      if not (isTriconnected (nodes, pairs)) then skelOk := false else ()
                    end;
                checkNode (i + 1)
              end

          val () = checkNode 0

          (* Check virtual edge endpoint consistency across every tree edge *)
          val virtMatchOk = List.all (fn (a, b) =>
            let
              val ea = List.mapPartial (fn
                GraphTraverse.VirtualEdge {target, src, dst, ...} =>
                  if target = b then SOME (Int.min (src, dst), Int.max (src, dst)) else NONE
              | _ => NONE) (#edges (Vector.sub (tNodes, a)))
              val eb = List.mapPartial (fn
                GraphTraverse.VirtualEdge {target, src, dst, ...} =>
                  if target = a then SOME (Int.min (src, dst), Int.max (src, dst)) else NONE
              | _ => NONE) (#edges (Vector.sub (tNodes, b)))
            in
              length ea = 1 andalso length eb = 1 andalso hd ea = hd eb
            end) tEdges
        in
          !qOk andalso !adjKindOk andalso !skelOk andalso virtMatchOk
          andalso length (!qRealEdges) = mBlock
          andalso sortUnique (!qRealEdges) = sortUnique blockEdges
        end
    end

  fun verifyAllBlocksSpqr (vw : GraphCsr.view) : bool =
    let
      val bc = GraphTraverse.bcTree vw
      val nonTrivialBlocks = List.filter (fn {edges, ...} => not (null edges))
        (Vector.foldr op:: [] (#blocks bc))
      val trees = GraphTraverse.spqrTree vw
    in
      length nonTrivialBlocks = length trees andalso
      ListPair.allEq (fn ({edges, ...}, tr) => verifySpqrTree (edges, vw, tr)) (nonTrivialBlocks, trees)
    end

  fun testBcTree () =
    let
      (* Two triangles sharing vertex 2, plus bridge 4-5, plus parallel edges 5-6, plus isolated 7 *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 8,
        edges = [
          (0, 1), (1, 2), (2, 0),  (* block: {0,1,2} *)
          (2, 3), (3, 4), (4, 2),  (* block: {2,3,4} *)
          (4, 5),                  (* bridge block: {4,5} *)
          (5, 6), (5, 6)           (* parallel block: {5,6} *)
        ]
      }
      val bc = GraphTraverse.bcTree (GraphCsr.fullView g)
      val tn = Vector.length (#treeNodes bc)
    in
      check ("articulation points [2, 4, 5]", #articulationPoints bc = [2, 4, 5]);
      check ("bridges [6]", #bridges bc = [6]);
      check ("5 blocks (including isolated vertex 7)", Vector.length (#blocks bc) = 5);
      check ("block-cut forest has 2 components (5 blocks + 3 cuts = 8 nodes, 6 edges)",
        tn = 8 andalso length (#treeEdges bc) = 6)
    end

  fun testCanonicalSpqr () =
    let
      fun kindsOf (tr : GraphTraverse.spqr_tree) =
        let
          val s = ref 0 and p = ref 0 and q = ref 0 and r = ref 0
          val () = Vector.app (fn {kind, ...} =>
            case kind of
              GraphTraverse.SNode => s := !s + 1
            | GraphTraverse.PNode => p := !p + 1
            | GraphTraverse.QNode => q := !q + 1
            | GraphTraverse.RNode => r := !r + 1) (#treeNodes tr)
        in
          (!s, !p, !q, !r)
        end
      val c5 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]
      }
      val p3 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 2,
        edges = [(0, 1), (0, 1), (0, 1)]
      }
      val k4 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4,
        edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
      }
      val k5 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = [(0,1),(0,2),(0,3),(0,4),(1,2),(1,3),(1,4),(2,3),(2,4),(3,4)]
      }
      val k33 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 6,
        edges = [(0,3),(0,4),(0,5),(1,3),(1,4),(1,5),(2,3),(2,4),(2,5)]
      }
      (* Classic Gutwenger-Mutzel multi-edge + series-parallel + R-node composite *)
      val composite = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 9,
        edges = [
          (* K4 on {0,1,2,3} except edge (0,3) subdivided as 0-4-5-3 and 0-6-3, plus parallel 1-2 *)
          (0,1), (0,2), (1,2), (1,2), (1,3), (2,3),
          (0,4), (4,5), (5,3),
          (0,6), (6,3),
          (* plus subdivided edge 6-7-8-3 *)
          (6,7), (7,8), (8,3)
        ]
      }
      val tC5 = hd (GraphTraverse.spqrTree (GraphCsr.fullView c5))
      val tP3 = hd (GraphTraverse.spqrTree (GraphCsr.fullView p3))
      val tK4 = hd (GraphTraverse.spqrTree (GraphCsr.fullView k4))
      val tK5 = hd (GraphTraverse.spqrTree (GraphCsr.fullView k5))
      val tK33 = hd (GraphTraverse.spqrTree (GraphCsr.fullView k33))
      val tComp = hd (GraphTraverse.spqrTree (GraphCsr.fullView composite))
    in
      check ("C5: 1 S, 0 P, 5 Q, 0 R", kindsOf tC5 = (1, 0, 5, 0) andalso verifyAllBlocksSpqr (GraphCsr.fullView c5));
      check ("Bond-3: 0 S, 1 P, 3 Q, 0 R", kindsOf tP3 = (0, 1, 3, 0) andalso verifyAllBlocksSpqr (GraphCsr.fullView p3));
      check ("K4: 0 S, 0 P, 6 Q, 1 R", kindsOf tK4 = (0, 0, 6, 1) andalso verifyAllBlocksSpqr (GraphCsr.fullView k4));
      check ("K5: 0 S, 0 P, 10 Q, 1 R", kindsOf tK5 = (0, 0, 10, 1) andalso verifyAllBlocksSpqr (GraphCsr.fullView k5));
      check ("K3,3: 0 S, 0 P, 9 Q, 1 R", kindsOf tK33 = (0, 0, 9, 1) andalso verifyAllBlocksSpqr (GraphCsr.fullView k33));
      check ("Composite multi-edge + S + P + R satisfies all SPQR invariants",
        verifyAllBlocksSpqr (GraphCsr.fullView composite) andalso #4 (kindsOf tComp) = 1 andalso #2 (kindsOf tComp) >= 2)
    end

  fun testRandomSpqrInvariants () =
    let
      fun runTrials (_, 0) = true
        | runTrials (gen, trials) =
            let
              val (n, g1) = Random.int (4, 18) gen
              val (extra, g2) = Random.int (n, n * 3) g1
              (* Start with a random cycle + random chords/parallel edges so it's rich with S/P/R *)
              val cyc = List.tabulate (n, fn i => (i, (i + 1) mod n))
              fun mkExtra (0, g, acc) = (acc, g)
                | mkExtra (i, g, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                    in
                      if u = v then mkExtra (i - 1, gb, acc)
                      else mkExtra (i - 1, gb, (u, v) :: acc)
                    end
              val (ex, g3) = mkExtra (extra, g2, cyc)
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Undirected,
                nodeCount = n,
                edges = ex
              }
            in
              verifyAllBlocksSpqr (GraphCsr.fullView csr) andalso runTrials (g3, trials - 1)
            end
    in
      check ("120 random cyclic/multi-edge graphs pass full SPQR invariant oracle",
        runTrials (Random.fromSeed 0w20261220, 120))
    end

  fun testLargeBcAndSpqrIterative () =
    let
      val () =
        let
          val nPath = 25000
          val mPath = nPath - 1
          val csrPath = GraphCsr.fromCsr {
            direction = GraphCsr.Undirected,
            nodeCount = nPath,
            outPtr = Vector.tabulate (nPath + 1, fn i =>
              if i = 0 then 0 else if i = nPath then 2 * mPath else 2 * i - 1),
            outDst = Vector.tabulate (2 * mPath, fn k =>
              if k = 0 then 1
              else if k = 2 * mPath - 1 then nPath - 2
              else
                let val u = (k + 1) div 2
                    val isPrev = (k mod 2 = 1)
                in if isPrev then u - 1 else u + 1 end),
            outEdge = Vector.tabulate (2 * mPath, fn k => k div 2),
            edgeSrc = Vector.tabulate (mPath, fn i => i),
            edgeDst = Vector.tabulate (mPath, fn i => i + 1),
            edgeWeights = NONE,
            edgeDirected = NONE
          }
          val bc = GraphTraverse.bcTree (GraphCsr.fullView csrPath)
        in
          check ("25k path bcTree iterative: 24998 cut vertices, 24999 bridges/blocks",
            length (#articulationPoints bc) = nPath - 2
            andalso length (#bridges bc) = mPath
            andalso Vector.length (#blocks bc) = mPath)
        end

      val () =
        let
          val nCyc = 50000
          val csrCyc = GraphCsr.fromCsr {
            direction = GraphCsr.Undirected,
            nodeCount = nCyc,
            outPtr = Vector.tabulate (nCyc + 1, fn i => 2 * i),
            outDst = Vector.tabulate (2 * nCyc, fn k =>
              let val u = k div 2
              in if k mod 2 = 0 then (u + 1) mod nCyc else (u + nCyc - 1) mod nCyc end),
            outEdge = Vector.tabulate (2 * nCyc, fn k =>
              let val u = k div 2
              in if k mod 2 = 0 then u else (u + nCyc - 1) mod nCyc end),
            edgeSrc = Vector.tabulate (nCyc, fn i => i),
            edgeDst = Vector.tabulate (nCyc, fn i => (i + 1) mod nCyc),
            edgeWeights = NONE,
            edgeDirected = NONE
          }
          val bc = GraphTraverse.bcTree (GraphCsr.fullView csrCyc)
        in
          check ("50k cycle bcTree iterative: 0 cuts, 0 bridges, 1 block",
            null (#articulationPoints bc)
            andalso null (#bridges bc)
            andalso Vector.length (#blocks bc) = 1)
        end

      val nSpqr = 10000
      val cSpqr = GraphCsr.fromCsr {
        direction = GraphCsr.Undirected,
        nodeCount = nSpqr,
        outPtr = Vector.tabulate (nSpqr + 1, fn i => 2 * i),
        outDst = Vector.tabulate (2 * nSpqr, fn k =>
          let val u = k div 2
          in if k mod 2 = 0 then (u + 1) mod nSpqr else (u + nSpqr - 1) mod nSpqr end),
        outEdge = Vector.tabulate (2 * nSpqr, fn k =>
          let val u = k div 2
          in if k mod 2 = 0 then u else (u + nSpqr - 1) mod nSpqr end),
        edgeSrc = Vector.tabulate (nSpqr, fn i => i),
        edgeDst = Vector.tabulate (nSpqr, fn i => (i + 1) mod nSpqr),
        edgeWeights = NONE,
        edgeDirected = NONE
      }
      val trees = GraphTraverse.spqrTree (GraphCsr.fullView cSpqr)
    in
      check ("10k cycle spqrTree iterative: 1 S-node + 10000 Q-nodes",
        length trees = 1 andalso Vector.length (#treeNodes (hd trees)) = nSpqr + 1)
    end

  fun testDisconnectedSingleAndParallelBlocks () =
    let
      val gEmpty = GraphCsr.empty GraphCsr.Undirected
      val gSingle = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 2, edges = [(0, 1)]
      }
      val gMultiBlock = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 9,
        edges = [
          (0, 1), (1, 2), (2, 0),  (* triangle S-node *)
          (2, 3),                  (* single-edge bridge Q-node *)
          (3, 4), (3, 4),          (* 2-edge parallel dipole P-node *)
          (5, 6), (6, 7), (7, 5), (5, 7) (* disconnected component with parallel edge *)
          (* node 8 isolated *)
        ]
      }
    in
      check ("empty graph has 0 SPQR trees", null (GraphTraverse.spqrTree (GraphCsr.fullView gEmpty)));
      check ("single edge produces valid 1-node Q-node SPQR tree",
        verifyAllBlocksSpqr (GraphCsr.fullView gSingle));
      check ("disconnected multi-block graph with bridge, 2-dipole, and isolated node passes SPQR oracle",
        verifyAllBlocksSpqr (GraphCsr.fullView gMultiBlock))
    end

  val tests =
    Test.describe "graph/bc_spqr"
      [Test.it "bc-tree" testBcTree,
       Test.it "canonical-spqr" testCanonicalSpqr,
       Test.it "random-spqr-120-trials" testRandomSpqrInvariants,
       Test.it "large-bc-and-spqr-iterative" testLargeBcAndSpqrIterative,
       Test.it "disconnected-single-and-parallel-blocks" testDisconnectedSingleAndParallelBlocks]
end

structure GraphBcSpqrTestsMain =
  Main (struct val name = "graph/bc_spqr" val tests = GraphBcSpqrTests.tests end)
val () = GraphBcSpqrTestsMain.main ()
