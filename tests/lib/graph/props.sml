(* libraries: test/unit test/property graph collections random *)
(* QuickCheck property tests for lib/graph:
   Isomorphism & nauty canonical-form permutation invariance, exact-solver
   optimality & bounds (maxClique, exactColoring, exactMinFas), generator
   structural invariants (trees, DAGs, series-parallel, maximal planar, G(n,m)),
   and cross-pillar MST/flow/Euler invariants. *)
structure GraphProps =
struct
  val seedGen = Gen.map Word64.fromInt (Gen.intRange (1, 100000))

  fun randomUndirGraph (nMax : int) : GraphCsr.t Gen.gen =
    Gen.bind (Gen.intRange (0, nMax)) (fn n =>
      Gen.bind (Gen.intRange (0, Int.max (0, n * (n - 1) div 2))) (fn m =>
        Gen.map (fn seed =>
          let val (g, _) = GraphGen.erdosRenyiGnm
                {direction = GraphCsr.Undirected, n = n, m = m, selfLoops = false}
                (Random.fromSeed seed)
          in g end) seedGen))

  fun randomDirGraph (nMax : int) : GraphCsr.t Gen.gen =
    Gen.bind (Gen.intRange (0, nMax)) (fn n =>
      Gen.bind (Gen.intRange (0, Int.max (0, n * (n - 1)))) (fn m =>
        Gen.map (fn seed =>
          let val (g, _) = GraphGen.erdosRenyiGnm
                {direction = GraphCsr.Directed, n = n, m = m, selfLoops = false}
                (Random.fromSeed seed)
          in g end) seedGen))

  fun makePerm (n : int, seed : Word64.word) : int vector =
    let
      val arr = Array.tabulate (n, fn i => i)
      fun shuf (i, r) =
        if i <= 0 then ()
        else
          let
            val (j, r') = Random.int (0, i) r
            val t = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, t);
            shuf (i - 1, r')
          end
      val () = shuf (n - 1, Random.fromSeed seed)
    in
      Array.vector arr
    end

  fun permuteCsr (g : GraphCsr.t, perm : int vector) : GraphCsr.t =
    let
      val n = GraphCsr.nodeCount g
      val m = GraphCsr.edgeCount g
      val dir = GraphCsr.direction g
      val es = List.tabulate (m, fn e =>
        let
          val (u, v) = GraphCsr.edgeEndpoints (g, e)
          val w = GraphCsr.edgeWeight (g, e)
          val d = GraphCsr.edgeDirected (g, e)
        in
          {src = Vector.sub (perm, u), dst = Vector.sub (perm, v), weight = w, directed = d}
        end)
    in
      GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = es}
    end

  fun csrByteEqual (a : GraphCsr.t, b : GraphCsr.t) : bool =
    GraphCsr.direction a = GraphCsr.direction b
    andalso GraphCsr.nodeCount a = GraphCsr.nodeCount b
    andalso GraphCsr.edgeCount a = GraphCsr.edgeCount b
    andalso GraphCsr.outPtr a = GraphCsr.outPtr b
    andalso GraphCsr.outDst a = GraphCsr.outDst b
    andalso GraphCsr.outEdge a = GraphCsr.outEdge b

  fun showG (g : GraphCsr.t, s : Word64.word) =
    "n=" ^ Int.toString (GraphCsr.nodeCount g) ^ ",m=" ^ Int.toString (GraphCsr.edgeCount g)
    ^ ",seed=" ^ Word64.toString s

  (* 1. Permutation invariance of WL-1, VF2, and nauty canonical form & group size *)
  fun propIsoAndNautyPermInvariance () =
    Prop.forAllGen (Gen.pair (randomUndirGraph 10, seedGen), showG)
      (fn (g, s) =>
        let
          val n = GraphCsr.nodeCount g
          val perm = makePerm (n, s)
          val gp = permuteCsr (g, perm)
          val vw = GraphCsr.fullView g
          val vwp = GraphCsr.fullView gp

          val wl1 = GraphIso.wl1Hash {rounds = 4, nodeColors = NONE} vw
          val wl2 = GraphIso.wl1Hash {rounds = 4, nodeColors = NONE} vwp
          val vf2Ok = Option.isSome (GraphIso.vf2Iso GraphIso.defaultVf2Options (vw, vwp))

          val opts = {limits = GraphLimits.defaultLimits, nodeColors = NONE}
          val n1 = GraphIso.canonicalNauty opts vw
          val n2 = GraphIso.canonicalNauty opts vwp
          val c1 = GraphIso.canonicalForm (vw, #canonicalOrder n1)
          val c2 = GraphIso.canonicalForm (vwp, #canonicalOrder n2)
        in
          Prop.holds
            (#hash wl1 = #hash wl2
             andalso vf2Ok
             andalso #groupSize n1 = #groupSize n2
             andalso csrByteEqual (c1, c2))
        end)

  (* 2. Exact clique matches Bron-Kerbosch, exact coloring <= DSATUR and >= maxClique *)
  fun propExactCliqueAndColoring () =
    Prop.forAllGen (randomUndirGraph 12, fn g => "n=" ^ Int.toString (GraphCsr.nodeCount g))
      (fn g =>
        let
          val vw = GraphCsr.fullView g
          val n = GraphCsr.nodeCount g
          val m = GraphCsr.edgeCount g
          val mc = GraphExact.maxClique GraphLimits.defaultLimits vw
          val allMax = GraphStruct.maximalCliques vw
          val maxBk = List.foldl (fn (c, b) => Int.max (length c, b)) 0 allMax

          val col = GraphExact.exactColoring GraphLimits.defaultLimits vw
          val ds = GraphStruct.dsaturColor vw
          val proper =
            let
              fun lp e =
                if e >= m then true
                else
                  let val (u, v) = GraphCsr.edgeEndpoints (g, e)
                  in
                    (u = v orelse Vector.sub (#colors col, u) <> Vector.sub (#colors col, v))
                    andalso lp (e + 1)
                  end
            in lp 0 end
        in
          Prop.holds
            (#size mc = maxBk
             andalso proper
             andalso #numColors col >= #size mc
             andalso #numColors col <= #numColors ds
             andalso (n = 0 orelse #numColors col >= 1))
        end)

  (* 3. Exact min-FAS removes cycles and beats heuristic FAS *)
  fun propExactMinFas () =
    Prop.forAllGen (randomDirGraph 9, fn g => "n=" ^ Int.toString (GraphCsr.nodeCount g))
      (fn g =>
        let
          val vw = GraphCsr.fullView g
          val exact = GraphExact.exactMinFas GraphLimits.defaultLimits vw
          val heur = GraphTraverse.feedbackArcSet GraphTraverse.FasEadesLinSmyth vw
          val m = GraphCsr.edgeCount g
          val remArr = Array.array (m, false)
          val () = List.app (fn e => Array.update (remArr, e, true)) (#removedEdges exact)
          val dagVw = GraphCsr.filterEdges (fn e => not (Array.sub (remArr, e))) vw
          val isDag =
            case GraphTraverse.topoSort dagVw of
              GraphTraverse.TopoOrder _ => true
            | GraphTraverse.TopoCycle _ => false
        in
          Prop.holds
            (isDag andalso length (#removedEdges exact) <= length (#removedEdges heur))
        end)

  (* 4. Generator structural invariants *)
  fun propGeneratorInvariants () =
    Prop.forAllGen (Gen.pair (Gen.intRange (1, 25), seedGen), fn (n, s) =>
        "n=" ^ Int.toString n ^ ",seed=" ^ Word64.toString s)
      (fn (n, s) =>
        let
          val r0 = Random.fromSeed s
          val (tr, r1) = GraphGen.randomTree (GraphCsr.Undirected, n) r0
          val trWcc = GraphTraverse.wcc (GraphCsr.fullView tr)

          val (dg, r2) = GraphGen.randomDag {n = n, edgeProb = 0.3, permute = true} r1
          val dgTopo =
            case GraphTraverse.topoSort (GraphCsr.fullView dg) of
              GraphTraverse.TopoOrder ord => length ord = n
            | _ => false

          val (sp, r3) = GraphGen.seriesParallel (GraphCsr.Undirected, n) r2
          val spOk =
            case GraphStruct.seriesParallel (GraphCsr.fullView sp) of
              GraphStruct.SeriesParallel _ => true
            | _ => false

          val (mp, _) = GraphGen.maximalPlanar (GraphCsr.Undirected, n) r3
          val mpEdgesOk =
            if n <= 2 then GraphCsr.edgeCount mp = n * (n - 1) div 2
            else GraphCsr.edgeCount mp = 3 * n - 6
          val mpPlanar = GraphPlanar.isPlanar (GraphCsr.fullView mp)
        in
          Prop.holds
            (GraphCsr.edgeCount tr = n - 1 andalso #count trWcc = 1
             andalso dgTopo
             andalso spOk
             andalso mpEdgesOk andalso mpPlanar)
        end)

  (* 5. Cross-pillar MST and Flow/Cut consistency *)
  fun propMstAndFlow () =
    Prop.forAllGen (randomUndirGraph 15, fn g => "n=" ^ Int.toString (GraphCsr.nodeCount g))
      (fn g =>
        let
          val vw = GraphCsr.fullView g
          val n = GraphCsr.nodeCount g
          val kr = GraphPath.mstKruskal vw
          val pr = GraphPath.mstPrim vw
          val bo = GraphPath.mstBoruvka vw
          val flowOk =
            if n < 2 then true
            else
              let
                val stCut = GraphFlow.minStCut (vw, 0, n - 1)
                val din = GraphFlow.dinic (vw, 0, n - 1)
              in
                Real.abs (#cutValue stCut - #maxFlow din) <= 1.0e~7
              end
        in
          Prop.holds
            (Real.abs (#totalWeight kr - #totalWeight pr) <= 1.0e~7
             andalso Real.abs (#totalWeight kr - #totalWeight bo) <= 1.0e~7
             andalso #components kr = #components pr
             andalso flowOk)
        end)

  (* 6. Minimum Cycle Basis & Relevant Cycles invariants + permutation invariance *)
  fun canonicalizeNodes (ns : int list) : int list =
    let
      val v = Vector.fromList ns
      val k = Vector.length v
      fun findMin (i, bestI, bestV) =
        if i >= k then bestI
        else
          let val x = Vector.sub (v, i)
          in if x < bestV then findMin (i + 1, i, x) else findMin (i + 1, bestI, bestV)
          end
      val minIdx = findMin (1, 0, Vector.sub (v, 0))
      val prevIdx = (minIdx + k - 1) mod k
      val nextIdx = (minIdx + 1) mod k
    in
      if Vector.sub (v, nextIdx) <= Vector.sub (v, prevIdx) then
        List.tabulate (k, fn t => Vector.sub (v, (minIdx + t) mod k))
      else
        List.tabulate (k, fn t => Vector.sub (v, (minIdx + k - t) mod k))
    end

  fun cmpNodeCycles (a : int list, b : int list) : order =
    case Int.compare (length a, length b) of
      EQUAL => List.collate Int.compare (a, b)
    | ol => ol

  fun verifySimpleCycle (vw : GraphCsr.view, cyc : GraphStruct.cycle) : bool =
    let
      val ns = #nodes cyc
      val es = #edges cyc
      val k = length ns
    in
      k >= 3 andalso length es = k
      andalso length (ListSort.sortUnique Int.compare ns) = k
      andalso length (ListSort.sortUnique Int.compare es) = k
      andalso (let val minN = List.foldl Int.min (hd ns) (tl ns)
               in hd ns = minN andalso List.nth (ns, 1) < List.last ns end)
      andalso List.all (fn idx =>
        let
          val u = List.nth (ns, idx)
          val v = List.nth (ns, (idx + 1) mod k)
          val e = List.nth (es, idx)
          val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
        in
          (a = u andalso b = v) orelse (a = v andalso b = u)
        end) (List.tabulate (k, fn i => i))
    end

  fun gf2Indep (m : int, cycles : GraphStruct.cycle list) : bool =
    let
      val pivots = Array.array (m, NONE)
      fun ins (cyc : GraphStruct.cycle) =
        let
          val row = Array.array (m, false)
          val () = List.app (fn e => Array.update (row, e, not (Array.sub (row, e)))) (#edges cyc)
          fun red col =
            if col >= m then false
            else if not (Array.sub (row, col)) then red (col + 1)
            else
              case Array.sub (pivots, col) of
                SOME p =>
                  (let fun lp j = if j >= m then () else (Array.update (row, j, Array.sub (row, j) <> Array.sub (p, j)); lp (j + 1))
                   in lp col end;
                   red (col + 1))
              | NONE => (Array.update (pivots, col, SOME row); true)
        in
          red 0
        end
    in
      List.all ins cycles
    end

  fun propMcbAndRelevantCycles () =
    Prop.forAllGen (Gen.pair (randomUndirGraph 10, seedGen), showG)
      (fn (g, s) =>
        let
          val n = GraphCsr.nodeCount g
          val m = GraphCsr.edgeCount g
          val vw = GraphCsr.fullView g
          val wcc = GraphTraverse.wcc vw
          val expRank = m - n + #count wcc

          val mcb = GraphStruct.minimumCycleBasis vw
          val rel = GraphStruct.relevantCycles vw

          val mcbTotalLen = List.foldl (fn (c, acc) => length (#nodes c) + acc) 0 (#cycles mcb)
          (* Compare against a spanning-forest fundamental cycle basis *)
          val treeArr = Array.array (m, false)
          val mst = GraphPath.mstKruskal vw
          val () = List.app (fn e => Array.update (treeArr, e, true)) (#edges mst)
          val fundBound =
            let
              val adj = Array.array (n, [])
              val () = List.app (fn e =>
                if Array.sub (treeArr, e) then
                  let val (u, v) = GraphCsr.edgeEndpoints (g, e)
                  in Array.update (adj, u, v :: Array.sub (adj, u));
                     Array.update (adj, v, u :: Array.sub (adj, v))
                  end
                else ()) (List.tabulate (m, fn i => i))
              fun treeDist (u0, v0) =
                let
                  val d = Array.array (n, ~1)
                  val q = DynArray.new (n, 0)
                  val () = Array.update (d, u0, 0)
                  val () = DynArray.push (q, u0)
                  fun bfs i =
                    if i >= DynArray.length q then ()
                    else
                      let val u = DynArray.sub (q, i)
                      in
                        List.app (fn w =>
                          if Array.sub (d, w) < 0 then
                            (Array.update (d, w, Array.sub (d, u) + 1); DynArray.push (q, w))
                          else ()) (Array.sub (adj, u));
                        bfs (i + 1)
                      end
                in
                  bfs 0;
                  Array.sub (d, v0)
                end
              fun sumFund (e, acc) =
                if Array.sub (treeArr, e) then acc
                else let val (u, v) = GraphCsr.edgeEndpoints (g, e)
                     in acc + treeDist (u, v) + 1 end
            in
              List.foldl sumFund 0 (List.tabulate (m, fn i => i))
            end

          val mcbNodes = List.map #nodes (#cycles mcb)
          val relNodes = List.map #nodes (#cycles rel)
          val mcbSubsetRel = List.all (fn ns => List.exists (fn rns => ns = rns) relNodes) mcbNodes

          val perm = makePerm (n, s)
          val gp = permuteCsr (g, perm)
          val relP = GraphStruct.relevantCycles (GraphCsr.fullView gp)
          val mappedRelNodes =
            ListSort.sort cmpNodeCycles
              (List.map (fn c => canonicalizeNodes (List.map (fn u => Vector.sub (perm, u)) (#nodes c))) (#cycles rel))
          val relPNodes = ListSort.sort cmpNodeCycles (List.map #nodes (#cycles relP))
        in
          Prop.holds
            (#rank mcb = expRank
             andalso #mcbRank rel = expRank
             andalso length (#cycles mcb) = expRank
             andalso List.all (fn c => verifySimpleCycle (vw, c)) (#cycles mcb)
             andalso List.all (fn c => verifySimpleCycle (vw, c)) (#cycles rel)
             andalso gf2Indep (m, #cycles mcb)
             andalso mcbTotalLen <= fundBound
             andalso mcbSubsetRel
             andalso #mcbRank relP = expRank
             andalso mappedRelNodes = relPNodes)
        end)

  val tests =
    Test.describe "graph/props"
      [Test.property "iso-and-nauty-perm-invariance" propIsoAndNautyPermInvariance,
       Test.property "exact-clique-and-coloring" propExactCliqueAndColoring,
       Test.property "exact-min-fas" propExactMinFas,
       Test.property "generator-invariants" propGeneratorInvariants,
       Test.property "mst-and-flow-consistency" propMstAndFlow,
       Test.property "mcb-and-relevant-cycles" propMcbAndRelevantCycles]
end

structure GraphPropsMain =
  Main (struct val name = "graph/props" val tests = GraphProps.tests end)
val () = GraphPropsMain.main ()
