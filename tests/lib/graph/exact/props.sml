(* libraries: test/unit test/property graph graph/exact collections random *)
(* QuickCheck property tests for lib/graph/exact:
   exact-solver optimality & bounds (maxClique, exactColoring, exactMinFas). *)
structure GraphExactProps =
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

  (* 1. Exact clique matches Bron-Kerbosch, exact coloring <= DSATUR and >= maxClique *)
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

  (* 2. Exact min-FAS removes cycles and beats heuristic FAS *)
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

  val tests =
    Test.describe "graph/exact/props"
      [Test.property "exact-clique-and-coloring" propExactCliqueAndColoring,
       Test.property "exact-min-fas" propExactMinFas]
end

structure GraphExactPropsMain =
  Main (struct val name = "graph/exact/props" val tests = GraphExactProps.tests end)
val () = GraphExactPropsMain.main ()
