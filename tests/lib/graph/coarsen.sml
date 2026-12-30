(* libraries: test/unit graph collections random *)
(* Tests for GraphCommunity.coarsen (HeavyEdgeMatching, WalshawHu, AlgebraicDistance). *)
structure GraphCoarsenTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun totalEdgeWeight (g : GraphCsr.t) : real =
    let
      val m = GraphCsr.edgeCount g
      fun lp (e, acc) =
        if e >= m then acc
        else lp (e + 1, acc + GraphCsr.edgeWeight (g, e))
    in lp (0, 0.0) end

  fun makeGrid (rows : int, cols : int) : GraphCsr.t =
    let
      val es = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun lp (r, c) =
        if r >= rows then ()
        else if c >= cols then lp (r + 1, 0)
        else
          let val u = r * cols + c
          in
            if r + 1 < rows then
              es := {src = u, dst = (r + 1) * cols + c, weight = 1.0, directed = false} :: !es
            else ();
            if c + 1 < cols then
              es := {src = u, dst = r * cols + (c + 1), weight = 2.0, directed = false} :: !es
            else ();
            lp (r, c + 1)
          end
      val () = lp (0, 0)
    in
      GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = rows * cols, edges = !es}
    end

  fun verifyHierarchyAndGraphs (h : GraphHierarchy.t, gs : GraphCsr.t list, n0 : int) : bool =
    case gs of
      [] => false
    | g0 :: rest =>
        let
          val lvls = GraphHierarchy.coarseningLevels h
          val okNode = GraphCsr.nodeCount g0 = n0 andalso GraphHierarchy.nodeCount h = n0
          val okLen = length gs = length lvls + 1
          fun checkChain ([], [_]) = true
            | checkChain ({fineToCoarse, coarseCount} :: ls, gFine :: (gCoarse :: gsRest)) =
                Vector.length fineToCoarse = GraphCsr.nodeCount gFine andalso
                coarseCount = GraphCsr.nodeCount gCoarse andalso
                coarseCount < GraphCsr.nodeCount gFine andalso
                not (GraphCsr.hasSelfLoops gCoarse) andalso
                not (GraphCsr.isMulti gCoarse) andalso
                checkChain (ls, gCoarse :: gsRest)
            | checkChain _ = false
          val okChain =
            case lvls of
              [] => length gs = 1
            | _ => checkChain (lvls, gs)
          val rootLeaves = GraphHierarchy.leaves (h, GraphHierarchy.root h)
        in
          okNode andalso okLen andalso okChain andalso length rootLeaves = n0
        end

  fun testAllStrategiesOnGrid () =
    let
      val grid = makeGrid (10, 10) (* 100 nodes *)
      val vw = GraphCsr.fullView grid
      val (hHem, gHem) = GraphCommunity.coarsen {
        strategy = GraphCommunity.HeavyEdgeMatching,
        targetNodes = 10, maxLevels = 10, minRatio = 0.9, weighted = true
      } vw
      val (hWh, gWh) = GraphCommunity.coarsen {
        strategy = GraphCommunity.WalshawHu,
        targetNodes = 10, maxLevels = 10, minRatio = 0.9, weighted = true
      } vw
      val (hAd, gAd) = GraphCommunity.coarsen {
        strategy = GraphCommunity.AlgebraicDistance {rounds = 6, omega = 0.5, seed = 0w42},
        targetNodes = 10, maxLevels = 10, minRatio = 0.9, weighted = true
      } vw
      val lastHem = List.last gHem
      val lastWh = List.last gWh
      val lastAd = List.last gAd
    in
      check ("HeavyEdgeMatching builds valid hierarchy and reduces 100 nodes <= 10",
        verifyHierarchyAndGraphs (hHem, gHem, 100) andalso GraphCsr.nodeCount lastHem <= 10);
      check ("WalshawHu builds valid hierarchy and reduces 100 nodes <= 10",
        verifyHierarchyAndGraphs (hWh, gWh, 100) andalso GraphCsr.nodeCount lastWh <= 10);
      check ("AlgebraicDistance builds valid hierarchy and reduces 100 nodes <= 10",
        verifyHierarchyAndGraphs (hAd, gAd, 100) andalso GraphCsr.nodeCount lastAd <= 10)
    end

  fun testWeightedAndLargeScaleCoarsen () =
    let
      (* Two strong triangles (weight 10.0) joined by weak bridge (weight 1.0):
         HeavyEdgeMatching must match inside triangles first *)
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 10.0, directed = false},
          {src = 1, dst = 2, weight = 10.0, directed = false},
          {src = 0, dst = 2, weight = 10.0, directed = false},
          {src = 3, dst = 4, weight = 10.0, directed = false},
          {src = 4, dst = 5, weight = 10.0, directed = false},
          {src = 3, dst = 5, weight = 10.0, directed = false},
          {src = 2, dst = 3, weight = 1.0, directed = false}
        ]
      }
      val (h, gs) = GraphCommunity.coarsen {
        strategy = GraphCommunity.HeavyEdgeMatching,
        targetNodes = 3, maxLevels = 1, minRatio = 0.9, weighted = true
      } (GraphCsr.fullView g)
      val lvls = GraphHierarchy.coarseningLevels h
      val f2c = #fineToCoarse (hd lvls)
      (* In 1 level, 2 and 3 must NOT be matched together because weight 1 < 10 *)
      val bridgePreserved = Vector.sub (f2c, 2) <> Vector.sub (f2c, 3)

      (* 1000-node sparse graph multilevel coarsening *)
      val nBig = 1000
      val bigEs =
        let
          fun mk (i, rng, acc) =
            if i >= nBig then acc
            else
              let
                val (r, rng') = Random.int (0, nBig - 1) rng
                val e1 = (i, (i + 1) mod nBig)
                val acc' = if r <> i then (i, r) :: e1 :: acc else e1 :: acc
              in mk (i + 1, rng', acc') end
        in mk (0, Random.fromSeed 0w321, []) end
      val bigG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = nBig, edges = bigEs
      }
      val (hBig, gBig) = GraphCommunity.coarsen {
        strategy = GraphCommunity.WalshawHu,
        targetNodes = 50, maxLevels = 16, minRatio = 0.9, weighted = false
      } (GraphCsr.fullView bigG)
    in
      check ("HeavyEdgeMatching prefers heavy intra-cluster edges over weak bridge",
        verifyHierarchyAndGraphs (h, gs, 6) andalso bridgePreserved);
      check ("WalshawHu coarsens 1000-node graph down to <= 50 nodes cleanly",
        verifyHierarchyAndGraphs (hBig, gBig, nBig) andalso
        GraphCsr.nodeCount (List.last gBig) <= 50)
    end

  fun testEdgeCasesAndSeed () =
    let
      val (hEmpty, gEmpty) = GraphCommunity.coarsen GraphCommunity.defaultCoarsen
        (GraphCsr.fullView (GraphCsr.empty GraphCsr.Undirected))
      val grid = makeGrid (8, 8)
      val vw = GraphCsr.fullView grid
      val (hA1, gA1) = GraphCommunity.coarsen {
        strategy = GraphCommunity.AlgebraicDistance {rounds = 5, omega = 0.5, seed = 0w1},
        targetNodes = 16, maxLevels = 4, minRatio = 0.95, weighted = false
      } vw
      val (hA2, gA2) = GraphCommunity.coarsen {
        strategy = GraphCommunity.AlgebraicDistance {rounds = 5, omega = 0.5, seed = 0w99999},
        targetNodes = 16, maxLevels = 4, minRatio = 0.95, weighted = false
      } vw
      val l1 = hd (GraphHierarchy.coarseningLevels hA1)
      val l2 = hd (GraphHierarchy.coarseningLevels hA2)
    in
      check ("coarsen on empty graph returns empty hierarchy and 1 empty CSR",
        GraphHierarchy.nodeCount hEmpty = 0 andalso length gEmpty = 1
        andalso GraphCsr.nodeCount (hd gEmpty) = 0);
      check ("AlgebraicDistance produces valid coarsenings and respects seed",
        verifyHierarchyAndGraphs (hA1, gA1, 64)
        andalso verifyHierarchyAndGraphs (hA2, gA2, 64)
        andalso #fineToCoarse l1 <> #fineToCoarse l2)
    end

  val tests =
    Test.describe "graph/coarsen"
      [Test.it "strategies-on-grid" testAllStrategiesOnGrid,
       Test.it "weighted-and-large-scale" testWeightedAndLargeScaleCoarsen,
       Test.it "edge-cases-and-seed" testEdgeCasesAndSeed]
end

structure GraphCoarsenTestsMain =
  Main (struct val name = "graph/coarsen" val tests = GraphCoarsenTests.tests end)
val () = GraphCoarsenTestsMain.main ()
