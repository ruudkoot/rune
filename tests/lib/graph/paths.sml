(* libraries: test/unit graph collections random *)
(* Unit, differential, witness-verification, and 100k-node stack-safety tests
   for GraphPath shortest-path, APSP, Yen k-shortest, and iFub diameter algorithms. *)
structure GraphPathTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun verifyPathValid (vw : GraphCsr.view, src : int, dst : int,
                       {nodes, edges, cost} : GraphPath.path) : bool =
    case nodes of
      [] => false
    | h :: _ =>
        h = src andalso List.last nodes = dst andalso
        length nodes = length edges + 1 andalso
        let
          fun walk ([_], [], acc) = approx (1.0e~9, acc, cost)
            | walk (u :: (ns as v :: _), e :: es, acc) =
                if not (GraphCsr.viewHasEdge (vw, e)) then false
                else
                  let
                    val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val isDir = GraphCsr.viewEdgeDirected (vw, e)
                    val ok = if isDir then a = u andalso b = v
                             else (a = u andalso b = v) orelse (a = v andalso b = u)
                    val w = GraphCsr.viewEdgeWeight (vw, e)
                  in
                    ok andalso walk (ns, es, acc + w)
                  end
            | walk _ = false
        in
          walk (nodes, edges, 0.0)
        end

  fun verifyNegCycle (vw : GraphCsr.view, {nodes, edges, cost}) : bool =
    case nodes of
      [] => false
    | [_] => false
    | h :: _ =>
        h = List.last nodes andalso length nodes = length edges + 1 andalso
        cost < 0.0 andalso
        let
          fun walk ([_], [], acc) = approx (1.0e~9, acc, cost)
            | walk (u :: (ns as v :: _), e :: es, acc) =
                if not (GraphCsr.viewHasEdge (vw, e)) then false
                else
                  let
                    val (a, b) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val isDir = GraphCsr.viewEdgeDirected (vw, e)
                    val ok = if isDir then a = u andalso b = v
                             else (a = u andalso b = v) orelse (a = v andalso b = u)
                    val w = GraphCsr.viewEdgeWeight (vw, e)
                  in
                    ok andalso walk (ns, es, acc + w)
                  end
            | walk _ = false
        in
          walk (nodes, edges, 0.0)
        end

  fun randGraph (seed : Word64.word, dir : GraphCsr.direction, n : int, m : int,
                 minW : int, maxW : int) : GraphCsr.t * Random.gen =
    let
      fun loop (g, 0, acc) =
            (GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = List.rev acc}, g)
        | loop (g, k, acc) =
            let
              val (u, g1) = Random.int (0, n - 1) g
              val (v, g2) = Random.int (0, n - 1) g1
              val (wi, g3) = Random.int (minW, maxW) g2
              val (isD, g4) =
                case dir of
                  GraphCsr.Directed => (true, g3)
                | GraphCsr.Undirected => (false, g3)
                | GraphCsr.Mixed => Random.bool g3
            in
              loop (g4, k - 1, {src = u, dst = v, weight = Real.fromInt wi, directed = isD} :: acc)
            end
    in
      loop (Random.fromSeed seed, m, [])
    end

  fun testSsspDifferential () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (n, g1) = Random.int (2, 18) g0
              val (m, g2) = Random.int (0, 50) g1
              val (dKind, g3) = Random.int (0, 2) g2
              val dir = if dKind = 0 then GraphCsr.Directed
                        else if dKind = 1 then GraphCsr.Undirected
                        else GraphCsr.Mixed
              val (csr01, g4) = randGraph (Word64.fromInt (1000 + k), dir, n, m, 0, 1)
              val vw01 = GraphCsr.fullView csr01
              val (src, g5) = Random.int (0, n - 1) g4
              val rDijk = GraphPath.dijkstra (vw01, src)
              val r01 = GraphPath.bfs01 (vw01, src)
              val rDial = GraphPath.dial 1 (vw01, src)
              val rBf = GraphPath.bellmanFord (vw01, src)
              val rSpfa = GraphPath.spfa (vw01, src)

              fun sameDists dVec =
                let
                  fun f i =
                    if i >= n then true
                    else
                      let
                        val a = Vector.sub (#dist rDijk, i)
                        val b = Vector.sub (dVec, i)
                        val eq = (not (Real.isFinite a) andalso not (Real.isFinite b))
                                 orelse approx (1.0e~9, a, b)
                      in
                        eq andalso f (i + 1)
                      end
                in f 0 end

              val ok01 = sameDists (#dist r01)
              val okDial = sameDists (#dist rDial)
              val okBf =
                case rBf of
                  GraphPath.ShortestPaths r => sameDists (#dist r)
                | GraphPath.NegativeCycle _ => false
              val okSpfa =
                case rSpfa of
                  GraphPath.ShortestPaths r => sameDists (#dist r)
                | GraphPath.NegativeCycle _ => false

              val okPaths =
                let
                  fun chkT t =
                    if t >= n then true
                    else
                      let
                        val p1 = GraphPath.extractPath (rDijk, t)
                        val p2 = GraphPath.dijkstraPath (vw01, src, t)
                        val p3 = GraphPath.astar (vw01, src, t, fn _ => 0.0)
                        val dt = Vector.sub (#dist rDijk, t)
                        val okOne =
                          case (p1, p2, p3) of
                            (NONE, NONE, NONE) => not (Real.isFinite dt)
                          | (SOME a, SOME b, SOME c) =>
                              verifyPathValid (vw01, src, t, a) andalso
                              verifyPathValid (vw01, src, t, b) andalso
                              verifyPathValid (vw01, src, t, c) andalso
                              approx (1.0e~9, #cost a, dt) andalso
                              approx (1.0e~9, #cost b, dt) andalso
                              approx (1.0e~9, #cost c, dt)
                          | _ => false
                      in
                        okOne andalso chkT (t + 1)
                      end
                in chkT 0 end
            in
              ok01 andalso okDial andalso okBf andalso okSpfa andalso okPaths
              andalso runBatch (k - 1, g5)
            end

      (* Unit unweighted bfsSssp vs dijkstra on unit graph *)
      val ug = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [(0, 1), (1, 2), (2, 3), (0, 4), (4, 3), (3, 5)]
      }
      val uvw = GraphCsr.fullView ug
      val rBfs = GraphPath.bfsSssp (uvw, 0)
      val rD = GraphPath.dijkstra (uvw, 0)
      fun checkDial15 (0, _) = true
        | checkDial15 (k, g0) =
            let
              val (n, g1) = Random.int (2, 16) g0
              val (m, g2) = Random.int (0, 45) g1
              val (csr, g3) = randGraph (Word64.fromInt (2000 + k), GraphCsr.Mixed, n, m, 0, 15)
              val vw = GraphCsr.fullView csr
              val (src, g4) = Random.int (0, n - 1) g3
              val d1 = GraphPath.dijkstra (vw, src)
              val d2 = GraphPath.dial 15 (vw, src)
              val ok = List.all (fn i =>
                let
                  val a = Vector.sub (#dist d1, i)
                  val b = Vector.sub (#dist d2, i)
                in (not (Real.isFinite a) andalso not (Real.isFinite b)) orelse approx (1.0e~9, a, b) end)
                (List.tabulate (n, fn i => i))
            in ok andalso checkDial15 (k - 1, g4) end
    in
      check ("bfsSssp matches unit dijkstra",
        List.all (fn i => Real.== (Vector.sub (#dist rBfs, i), Vector.sub (#dist rD, i)))
          (List.tabulate (6, fn i => i)));
      check ("differential 0-1/dial/dijkstra/astar/BF/SPFA on 35 random graphs",
        runBatch (35, Random.fromSeed 0w42));
      check ("dial 15 matches dijkstra on 25 random 0..15 mixed graphs",
        checkDial15 (25, Random.fromSeed 0w1515));
      check ("bfs01 rejects weight 2.0",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphPath.bfs01 (GraphCsr.fullView (GraphCsr.fromEdges {
            direction = GraphCsr.Directed, nodeCount = 2,
            edges = [{src = 0, dst = 1, weight = 2.0, directed = true}]
          }), 0)));
      check ("dial rejects weight > maxW",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphPath.dial 3 (GraphCsr.fullView (GraphCsr.fromEdges {
            direction = GraphCsr.Directed, nodeCount = 2,
            edges = [{src = 0, dst = 1, weight = 4.0, directed = true}]
          }), 0)));
      check ("dijkstra rejects negative weight",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphPath.dijkstra (GraphCsr.fullView (GraphCsr.fromEdges {
            direction = GraphCsr.Directed, nodeCount = 2,
            edges = [{src = 0, dst = 1, weight = ~1.0, directed = true}]
          }), 0)))
    end

  fun testAstarHeuristicAndNegCycles () =
    let
      (* 4x4 grid with Manhattan admissible heuristic *)
      val edgesRef = ref []
      val () =
        let
          fun addR r =
            if r >= 4 then ()
            else
              let
                fun addC c =
                  if c >= 4 then ()
                  else
                    let val u = r * 4 + c
                    in
                      if r + 1 < 4 then
                        edgesRef := {src = u, dst = (r + 1) * 4 + c, weight = 1.0, directed = false} :: !edgesRef
                      else ();
                      if c + 1 < 4 then
                        edgesRef := {src = u, dst = r * 4 + (c + 1), weight = 1.0, directed = false} :: !edgesRef
                      else ();
                      addC (c + 1)
                    end
              in addC 0; addR (r + 1) end
        in addR 0 end
      val grid = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = 16, edges = !edgesRef
      }
      val gvw = GraphCsr.fullView grid
      fun hMan u = Real.fromInt ((3 - u div 4) + (3 - u mod 4))
      val resA = GraphPath.astar (gvw, 0, 15, hMan)

      (* Inconsistent admissible heuristic test *)
      val incG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 0, dst = 2, weight = 4.0, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 2, dst = 3, weight = 1.0, directed = true}
        ]
      }
      fun hInc 0 = 0.0 | hInc 1 = 3.0 | hInc 2 = 0.5 | hInc _ = 0.0
      val resInc = GraphPath.astar (GraphCsr.fullView incG, 0, 3, hInc)

      (* Graph with reachable negative cycle and unreachable negative cycle *)
      val cycG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 3.0, directed = true},
          {src = 1, dst = 2, weight = 2.0, directed = true},
          {src = 2, dst = 3, weight = ~4.0, directed = true},
          {src = 3, dst = 1, weight = ~1.0, directed = true}, (* cycle 1->2->3->1 cost = -3 *)
          {src = 4, dst = 5, weight = ~2.0, directed = true},
          {src = 5, dst = 4, weight = ~2.0, directed = true}
        ]
      }
      val cvw = GraphCsr.fullView cycG
      val bf0 = GraphPath.bellmanFord (cvw, 0)
      val spfa0 = GraphPath.spfa (cvw, 0)

      (* Unreachable negative cycle from node 0 when 0->1 is removed *)
      val unreachVw = GraphCsr.filterEdges (fn e => e <> 0) cvw
      val bfUnreach = GraphPath.bellmanFord (unreachVw, 0)
      val spfaUnreach = GraphPath.spfa (unreachVw, 0)
    in
      check ("astar finds exact Manhattan shortest path cost 6.0",
        case resA of
          SOME p => verifyPathValid (gvw, 0, 15, p) andalso approx (1.0e~9, #cost p, 6.0)
        | NONE => false);
      check ("astar handles inconsistent admissible heuristic (cost 3.0)",
        case resInc of
          SOME p => verifyPathValid (GraphCsr.fullView incG, 0, 3, p) andalso approx (1.0e~9, #cost p, 3.0)
        | NONE => false);
      check ("bellmanFord returns verified NegativeCycle witness",
        case bf0 of
          GraphPath.NegativeCycle w => verifyNegCycle (cvw, w)
        | GraphPath.ShortestPaths _ => false);
      check ("spfa returns verified NegativeCycle witness",
        case spfa0 of
          GraphPath.NegativeCycle w => verifyNegCycle (cvw, w)
        | GraphPath.ShortestPaths _ => false);
      check ("bellmanFord/spfa ignore unreachable negative cycles from src",
        (case bfUnreach of GraphPath.ShortestPaths _ => true | _ => false) andalso
        (case spfaUnreach of GraphPath.ShortestPaths _ => true | _ => false))
    end

  fun testDagAndApsp () =
    let
      (* Random DAGs: dagShortestPaths = bellmanFord, dagLongestPaths = -bellmanFord(-w) *)
      fun checkDags (0, _) = true
        | checkDags (k, g0) =
            let
              val (n, g1) = Random.int (3, 14) g0
              val (m, g2) = Random.int (1, 30) g1
              fun mkEdges (g, 0, es, negEs) = (es, negEs, g)
                | mkEdges (g, r, es, negEs) =
                    let
                      val (a, ga) = Random.int (0, n - 2) g
                      val (b, gb) = Random.int (a + 1, n - 1) ga
                      val (w, gc) = Random.int (~5, 10) gb
                    in
                      mkEdges (gc, r - 1,
                        {src = a, dst = b, weight = Real.fromInt w, directed = true} :: es,
                        {src = a, dst = b, weight = Real.fromInt (~w), directed = true} :: negEs)
                    end
              val (es, negEs, g3) = mkEdges (g2, m, [], [])
              val dag = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n, edges = es}
              val negDag = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n, edges = negEs}
              val vw = GraphCsr.fullView dag
              val nvw = GraphCsr.fullView negDag
              val rSh = GraphPath.dagShortestPaths (vw, 0)
              val rLg = GraphPath.dagLongestPaths (vw, 0)
              val bfSh = GraphPath.bellmanFord (vw, 0)
              val bfLg = GraphPath.bellmanFord (nvw, 0)
              val okSh =
                case bfSh of
                  GraphPath.ShortestPaths s =>
                    Vector.tabulate (n, fn i => Real.isFinite (Vector.sub (#dist rSh, i))) =
                    Vector.tabulate (n, fn i => Real.isFinite (Vector.sub (#dist s, i))) andalso
                    List.all (fn i =>
                      let
                        val a = Vector.sub (#dist rSh, i)
                        val b = Vector.sub (#dist s, i)
                      in not (Real.isFinite a) orelse approx (1.0e~9, a, b) end)
                      (List.tabulate (n, fn i => i))
                | _ => false
              val okLg =
                case bfLg of
                  GraphPath.ShortestPaths s =>
                    List.all (fn i =>
                      let
                        val a = Vector.sub (#dist rLg, i)
                        val b = Vector.sub (#dist s, i)
                      in
                        (Real.== (a, Real.negInf) andalso not (Real.isFinite b))
                        orelse (Real.isFinite a andalso approx (1.0e~9, a, ~b))
                      end) (List.tabulate (n, fn i => i))
                | _ => false
            in
              okSh andalso okLg andalso checkDags (k - 1, g3)
            end

      (* Johnson vs Floyd-Warshall differential on DAGs and positive-cycle graphs *)
      fun checkApsp (0, _) = true
        | checkApsp (k, g0) =
            let
              val (n, g1) = Random.int (2, 10) g0
              val (m, g2) = Random.int (0, 24) g1
              val (hasNegEdges, g3) = Random.bool g2
              val (csr, g4) =
                if hasNegEdges then
                  (* acyclic with negative edges so guaranteed no negative cycle *)
                  let
                    fun mk (g, 0, acc) =
                          (GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n, edges = acc}, g)
                      | mk (g, r, acc) =
                          let
                            val (a, ga) = Random.int (0, n - 2) g
                            val (b, gb) = Random.int (a + 1, n - 1) ga
                            val (w, gc) = Random.int (~4, 8) gb
                          in mk (gc, r - 1, {src = a, dst = b, weight = Real.fromInt w, directed = true} :: acc) end
                  in mk (g3, m, []) end
                else
                  randGraph (Word64.fromInt (3000 + k), GraphCsr.Directed, n, m, 0, 10)
              val vw = GraphCsr.fullView csr
              val jRes = GraphPath.johnsonApsp vw
              val fwRes = GraphPath.floydWarshall vw
              fun chkAll i =
                if i >= n then true
                else
                  let
                    fun chkJ j =
                      if j >= n then true
                      else
                        let
                          val dj = GraphPath.apspDist (jRes, i, j)
                          val dfw = GraphPath.apspDist (fwRes, i, j)
                          val eq = (not (Real.isFinite dj) andalso not (Real.isFinite dfw))
                                   orelse approx (1.0e~9, dj, dfw)
                          val pJ = GraphPath.extractApspPath (jRes, i, j)
                          val pFw = GraphPath.extractApspPath (fwRes, i, j)
                          val pOk =
                            case (pJ, pFw) of
                              (NONE, NONE) => not (Real.isFinite dj)
                            | (SOME a, SOME b) =>
                                verifyPathValid (vw, i, j, a) andalso
                                verifyPathValid (vw, i, j, b) andalso
                                approx (1.0e~9, #cost a, dj)
                            | _ => false
                        in
                          eq andalso pOk andalso chkJ (j + 1)
                        end
                  in
                    chkJ 0 andalso chkAll (i + 1)
                  end
            in
              chkAll 0 andalso checkApsp (k - 1, g4)
            end

      val negCycApsp = GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 4,
        edges = [
          {src = 2, dst = 3, weight = ~1.0, directed = true},
          {src = 3, dst = 2, weight = ~1.0, directed = true}
        ]
      }
    in
      check ("dagShortestPaths and dagLongestPaths match BF on 25 DAGs",
        checkDags (25, Random.fromSeed 0w77));
      check ("dagShortestPaths raises NotDag on cycle",
        raisesCode GraphError.NotDag (fn () =>
          GraphPath.dagShortestPaths (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1), (1, 0)]
          }), 0)));
      check ("johnsonApsp matches floydWarshall & path extraction on 25 graphs",
        checkApsp (25, Random.fromSeed 0w99));
      check ("johnsonApsp & floydWarshall raise NegativeCycle",
        raisesCode GraphError.NegativeCycle (fn () =>
          GraphPath.johnsonApsp (GraphCsr.fullView negCycApsp)) andalso
        raisesCode GraphError.NegativeCycle (fn () =>
          GraphPath.floydWarshall (GraphCsr.fullView negCycApsp)))
    end

  fun bruteSimplePaths (vw : GraphCsr.view, src : int, dst : int) : real list =
    let
      val n = GraphCsr.viewNodeCount vw
      val vis = Array.array (n, false)
      val costs = ref []
      fun dfs (u, c) =
        if u = dst then costs := c :: !costs
        else
          (Array.update (vis, u, true);
           GraphCsr.viewFoldOut (fn (v, e, ()) =>
             if not (Array.sub (vis, v)) then
               dfs (v, c + GraphCsr.viewEdgeWeight (vw, e))
             else ()) () (vw, u);
           Array.update (vis, u, false))
      val () = dfs (src, 0.0)
    in
      ListSort.sort Real.compare (!costs)
    end

  fun testYenAndIfub () =
    let
      fun checkYen (0, _) = true
        | checkYen (k, g0) =
            let
              val (n, g1) = Random.int (3, 7) g0
              val (m, g2) = Random.int (2, 13) g1
              val (dirB, g3) = Random.bool g2
              val dir = if dirB then GraphCsr.Directed else GraphCsr.Undirected
              val (csr, g4) = randGraph (Word64.fromInt (5000 + k), dir, n, m, 1, 8)
              val vw = GraphCsr.fullView csr
              val (src, g5) = Random.int (0, n - 1) g4
              val (dst, g6) = Random.int (0, n - 1) g5
              val top5 = GraphPath.yenKShortest (vw, src, dst, 5)
              val bruteAll = bruteSimplePaths (vw, src, dst)
              val take5Brute =
                let
                  fun tk (_, 0) = []
                    | tk ([], _) = []
                    | tk (x :: xs, r) = x :: tk (xs, r - 1)
                in tk (bruteAll, 5) end
              val okLen = length top5 = length take5Brute
              val okCosts =
                ListPair.all (fn (p, bc) =>
                  verifyPathValid (vw, src, dst, p) andalso approx (1.0e~9, #cost p, bc))
                  (top5, take5Brute)
              (* Also verify all paths are simple (distinct nodes) and distinct *)
              val okSimple =
                List.all (fn p =>
                  length (ListSort.sortUnique Int.compare (#nodes p)) = length (#nodes p)) top5
            in
              okLen andalso okCosts andalso okSimple andalso checkYen (k - 1, g6)
            end

      fun checkIfub (0, _) = true
        | checkIfub (k, g0) =
            let
              val (n, g1) = Random.int (2, 16) g0
              val (m, g2) = Random.int (0, 35) g1
              val (wMax, g3) = Random.int (1, 6) g2
              val (csr, g4) = randGraph (Word64.fromInt (7000 + k), GraphCsr.Undirected, n, m, 1, wMax)
              val vw = GraphCsr.fullView csr
              val {diameter = iDiam, pair = iPair} = GraphPath.ifubDiameter vw
              val dr = GraphPath.diameterAndRadius vw
              val ap = GraphPath.johnsonApsp vw
              val apDiam =
                let
                  val mx = ref 0.0
                  val () =
                    let
                      fun r i = if i >= n then () else
                        (let fun c j = if j >= n then () else
                           let val d = GraphPath.apspDist (ap, i, j)
                           in if d > !mx then mx := d else (); c (j + 1) end
                         in c 0 end; r (i + 1))
                    in r 0 end
                in !mx end
              val okD =
                (not (Real.isFinite iDiam) andalso not (Real.isFinite apDiam))
                orelse approx (1.0e~9, iDiam, apDiam)
              val okPair =
                case iPair of
                  NONE => not (Real.isFinite iDiam) orelse n <= 1
                | SOME (a, b) => approx (1.0e~9, GraphPath.apspDist (ap, a, b), iDiam)
              val okDr =
                (not (Real.isFinite (#diameter dr)) andalso not (Real.isFinite apDiam))
                orelse approx (1.0e~9, #diameter dr, apDiam)
            in
              okD andalso okPair andalso okDr andalso checkIfub (k - 1, g4)
            end
    in
      check ("yenKShortest matches brute-force simple paths on 30 random graphs",
        checkYen (30, Random.fromSeed 0w123));
      check ("ifubDiameter & diameterAndRadius match APSP on 30 random graphs",
        checkIfub (30, Random.fromSeed 0w456))
    end

  fun test100kStackSafety () =
    let
      val n = 100000
      val es = List.tabulate (n - 1, fn i => (i, i + 1))
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = n, edges = es
      }
      val vw = GraphCsr.fullView g
      val rBfs = GraphPath.bfsSssp (vw, 0)
      val rDijk = GraphPath.dijkstra (vw, 0)
      val r01 = GraphPath.bfs01 (vw, 0)
      val rDial = GraphPath.dial 1 (vw, 0)
      val rDagS = GraphPath.dagShortestPaths (vw, 0)
      val rDagL = GraphPath.dagLongestPaths (vw, 0)
      val p = GraphPath.extractPath (rDijk, n - 1)
      val uPath = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5000,
        edges = List.tabulate (4999, fn i => (i, i + 1))
      }
      val {diameter = uDiam, ...} = GraphPath.ifubDiameter (GraphCsr.fullView uPath)
    in
      check ("100k path BFS/Dijkstra/01/Dial/DAG reach n-1 at dist 99999",
        approx (1.0e~9, Vector.sub (#dist rBfs, n - 1), 99999.0) andalso
        approx (1.0e~9, Vector.sub (#dist rDijk, n - 1), 99999.0) andalso
        approx (1.0e~9, Vector.sub (#dist r01, n - 1), 99999.0) andalso
        approx (1.0e~9, Vector.sub (#dist rDial, n - 1), 99999.0) andalso
        approx (1.0e~9, Vector.sub (#dist rDagS, n - 1), 99999.0) andalso
        approx (1.0e~9, Vector.sub (#dist rDagL, n - 1), 99999.0));
      check ("100k path extractPath iterative reconstruction",
        case p of SOME pp => length (#nodes pp) = n | NONE => false);
      check ("5000-node path iFub exact diameter 4999.0",
        approx (1.0e~9, uDiam, 4999.0))
    end

  fun testPathAuditRegressions () =
    let
      (* 1. Catastrophic cancellation negative cycle: 1e16 + (-1e16) + (-0.5) = -0.5 *)
      val cancelNeg = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.0e16, directed = true},
          {src = 1, dst = 2, weight = ~1.0e16, directed = true},
          {src = 2, dst = 0, weight = ~0.5, directed = true}
        ]
      }
      val bfNeg = GraphPath.bellmanFord (GraphCsr.fullView cancelNeg, 0)
      val spfaNeg = GraphPath.spfa (GraphCsr.fullView cancelNeg, 0)

      (* 1b. Prefixed cancellation negative cycle where (-1.0) + 1e16 absorbs in single-double *)
      val prefixCancelNeg = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = ~1.0, directed = true},
          {src = 1, dst = 2, weight = 1.0e16, directed = true},
          {src = 2, dst = 3, weight = ~1.0e16, directed = true},
          {src = 3, dst = 1, weight = ~0.5, directed = true}
        ]
      }
      val bfPrefNeg = GraphPath.bellmanFord (GraphCsr.fullView prefixCancelNeg, 0)
      val spfaPrefNeg = GraphPath.spfa (GraphCsr.fullView prefixCancelNeg, 0)

      (* 2. Zero-weight cancellation cycle must terminate cleanly without infinite loop *)
      val cancelZero = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 1.0e16, directed = true},
          {src = 2, dst = 1, weight = ~1.0e16, directed = true}
        ]
      }
      val spfaZero = GraphPath.spfa (GraphCsr.fullView cancelZero, 0)

      (* 3. diameterAndRadius on connected 0-weight graph sets diameterPair = SOME _ *)
      val zeroG = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 0.0, directed = false},
          {src = 1, dst = 2, weight = 0.0, directed = false},
          {src = 2, dst = 3, weight = 0.0, directed = false}
        ]
      }
      val drZero = GraphPath.diameterAndRadius (GraphCsr.fullView zeroG)

      (* 4. Yen's k-shortest on 4-stage diamond chain (2^4 = 16 distinct simple paths) *)
      val diamEdges =
        let
          fun stage i =
            let
              val a = 3 * i
              val b = 3 * i + 1
              val c = 3 * i + 2
              val d = 3 * i + 3
            in
              [{src = a, dst = b, weight = 1.0, directed = true},
               {src = b, dst = d, weight = 1.0, directed = true},
               {src = a, dst = c, weight = 1.0 + Real.fromInt i * 0.1, directed = true},
               {src = c, dst = d, weight = 1.0, directed = true}]
            end
        in
          stage 0 @ stage 1 @ stage 2 @ stage 3
        end
      val diamG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 13,
        edges = diamEdges
      }
      val yenPaths = GraphPath.yenKShortest (GraphCsr.fullView diamG, 0, 12, 20)
      fun nonDecreasing [] = true
        | nonDecreasing [_] = true
        | nonDecreasing (p1 :: (rest as p2 :: _)) =
            #cost p1 <= #cost p2 + 1.0e~12 andalso nonDecreasing rest
    in
      check ("bellmanFord detects catastrophic-cancellation negative cycle",
        case bfNeg of
          GraphPath.NegativeCycle {cost, ...} => approx (1.0e~9, cost, ~0.5)
        | _ => false);
      check ("spfa detects catastrophic-cancellation negative cycle",
        case spfaNeg of
          GraphPath.NegativeCycle {cost, ...} => approx (1.0e~9, cost, ~0.5)
        | _ => false);
      check ("bellmanFord & spfa detect prefixed catastrophic-cancellation negative cycle",
        (case bfPrefNeg of
           GraphPath.NegativeCycle {cost, ...} => approx (1.0e~9, cost, ~0.5)
         | _ => false)
        andalso
        (case spfaPrefNeg of
           GraphPath.NegativeCycle {cost, ...} => approx (1.0e~9, cost, ~0.5)
         | _ => false));
      check ("spfa terminates cleanly on zero-weight float-snapping cycle",
        case spfaZero of
          GraphPath.ShortestPaths _ => true
        | _ => false);
      check ("diameterAndRadius on 0-weight connected graph has SOME diameterPair",
        approx (1.0e~12, #diameter drZero, 0.0)
        andalso approx (1.0e~12, #radius drZero, 0.0)
        andalso Option.isSome (#diameterPair drZero));
      check ("yenKShortest finds all 16 distinct paths in sorted order",
        length yenPaths = 16
        andalso nonDecreasing yenPaths
        andalso List.all (fn p => verifyPathValid (GraphCsr.fullView diamG, 0, 12, p)) yenPaths)
    end

  val tests =
    Test.describe "graph/paths"
      [Test.it "sssp-differential" testSsspDifferential,
       Test.it "astar-and-neg-cycles" testAstarHeuristicAndNegCycles,
       Test.it "dag-and-apsp" testDagAndApsp,
       Test.it "yen-and-ifub" testYenAndIfub,
       Test.it "audit-regressions" testPathAuditRegressions,
       Test.it "100k-stack-safety" test100kStackSafety]
end

structure GraphPathTestsMain =
  Main (struct val name = "graph/paths" val tests = GraphPathTests.tests end)
val () = GraphPathTestsMain.main ()
