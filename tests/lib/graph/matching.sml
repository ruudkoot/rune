(* libraries: test/unit graph collections random *)
(* Unit, differential, brute-force, primal-dual odd-set certificate, and
   stack-safety tests for GraphMatch. *)
structure GraphMatchTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun verifyMatchingValid (vw : GraphCsr.view, res : GraphMatch.matching_result) : bool =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val mate = #mate res
      val edges = #edges res
      val deg = Array.array (n, 0)
      val sumW = ref 0.0
      val okEdges =
        List.all (fn e =>
          if not (GraphCsr.viewHasEdge (uvw, e)) then false
          else
            let
              val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
            in
              if u = v then false
              else if Vector.sub (mate, u) <> SOME v orelse Vector.sub (mate, v) <> SOME u then false
              else
                (Array.update (deg, u, Array.sub (deg, u) + 1);
                 Array.update (deg, v, Array.sub (deg, v) + 1);
                 sumW := !sumW + GraphCsr.viewEdgeWeight (uvw, e);
                 true)
            end) edges
      val symOk =
        let
          fun chk u =
            if u >= n then true
            else
              case Vector.sub (mate, u) of
                NONE => Array.sub (deg, u) = 0 andalso chk (u + 1)
              | SOME v =>
                  v <> u andalso GraphCsr.viewHasNode (uvw, u) andalso GraphCsr.viewHasNode (uvw, v)
                  andalso Vector.sub (mate, v) = SOME u
                  andalso Array.sub (deg, u) = 1 andalso chk (u + 1)
        in chk 0 end
    in
      okEdges andalso symOk andalso
      length edges = #size res andalso
      approx (1.0e~9, !sumW, #totalWeight res)
    end

  fun bruteMaxMatching (vw : GraphCsr.view, maxCard : bool) : int * real =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      (* Deduplicate simple edges *)
      val simple = ref []
      val () =
        let
          fun addE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (uvw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                   val w = GraphCsr.viewEdgeWeight (uvw, e)
                 in
                   if u <> v then simple := (u, v, w) :: !simple else ()
                 end
               else ();
               addE (e + 1))
        in addE 0 end
      val used = Array.array (n, false)
      val bestCnt = ref 0
      val bestW = ref 0.0
      fun dfs ([], cnt, wAcc) =
            if maxCard then
              (if cnt > !bestCnt then (bestCnt := cnt; bestW := wAcc) else ())
            else
              (if wAcc > !bestW then (bestCnt := cnt; bestW := wAcc) else ())
        | dfs ((u, v, w) :: rest, cnt, wAcc) =
            (dfs (rest, cnt, wAcc);
             if not (Array.sub (used, u)) andalso not (Array.sub (used, v)) then
               if maxCard orelse w > 0.0 then
                 (Array.update (used, u, true);
                  Array.update (used, v, true);
                  dfs (rest, cnt + 1, wAcc + w);
                  Array.update (used, u, false);
                  Array.update (used, v, false))
               else ()
             else ())
    in
      dfs (!simple, 0, 0.0);
      (!bestCnt, !bestW)
    end

  fun testHopcroftKarp () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (nL, g1) = Random.int (1, 10) g0
              val (nR, g2) = Random.int (1, 10) g1
              val (m, g3) = Random.int (0, 28) g2
              val n = nL + nR
              fun mk (g, 0, acc) = (List.rev acc, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, nL - 1) g
                      val (v, gb) = Random.int (nL, n - 1) ga
                    in mk (gb, r - 1, (u, v) :: acc) end
              val (es, g4) = mk (g3, m, [])
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Undirected, nodeCount = n, edges = es
              }
              val vw = GraphCsr.fullView csr
              val hk = GraphMatch.hopcroftKarp vw
              (* Dinic check via S -> L -> R -> T *)
              val s = n
              val t = n + 1
              val fEs =
                List.tabulate (nL, fn u => {src = s, dst = u, weight = 1.0, directed = true}) @
                List.tabulate (nR, fn j => {src = nL + j, dst = t, weight = 1.0, directed = true}) @
                List.map (fn (u, v) => {src = u, dst = v, weight = 1.0, directed = true}) es
              val fCsr = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n + 2, edges = fEs}
              val maxF = Real.round (#maxFlow (GraphFlow.dinic (GraphCsr.fullView fCsr, s, t)))
            in
              verifyMatchingValid (vw, hk) andalso #size hk = maxF andalso runBatch (k - 1, g4)
            end

      val tri = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]
      }
      val pathN = 20000
      val pathG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = pathN,
        edges = List.tabulate (pathN - 1, fn i => (i, i + 1))
      }
      val rPath = GraphMatch.hopcroftKarp (GraphCsr.fullView pathG)
    in
      check ("hopcroftKarp matches Dinic max-flow on 40 random bipartite graphs",
        runBatch (40, Random.fromSeed 0w404));
      check ("hopcroftKarp rejects odd cycle",
        raisesCode GraphError.InvalidArgument (fn () => GraphMatch.hopcroftKarp (GraphCsr.fullView tri)));
      check ("20k path hopcroftKarp iterative stack-safety (size = 10000)",
        #size rPath = 10000 andalso verifyMatchingValid (GraphCsr.fullView pathG, rPath))
    end

  fun verifyAssignOptimal (goal : GraphMatch.assign_goal, mat : real vector vector,
                           res : GraphMatch.assignment_result) : bool =
    let
      val nR = Vector.length mat
      val nC = if nR = 0 then 0 else Vector.length (Vector.sub (mat, 0))
      val expK = Int.min (nR, nC)
      val pairs = #matchedPairs res
      val u = #uDual res
      val v = #vDual res
      val sumC = ref 0.0
      val rowSeen = Array.array (nR, false)
      val colSeen = Array.array (nC, false)
      val pairsOk =
        length pairs = expK andalso
        List.all (fn (i, j) =>
          if i < 0 orelse i >= nR orelse j < 0 orelse j >= nC then false
          else if Array.sub (rowSeen, i) orelse Array.sub (colSeen, j) then false
          else
            let
              val mij = Vector.sub (Vector.sub (mat, i), j)
              val uv = Vector.sub (u, i) + Vector.sub (v, j)
            in
              Array.update (rowSeen, i, true);
              Array.update (colSeen, j, true);
              sumC := !sumC + mij;
              Vector.sub (#rightOfLeft res, i) = SOME j andalso
              Vector.sub (#leftOfRight res, j) = SOME i andalso
              approx (1.0e~7, uv, mij)
            end) pairs
      val dualOk =
        let
          fun chkR i =
            if i >= nR then true
            else
              let
                fun chkC j =
                  if j >= nC then true
                  else
                    let
                      val mij = Vector.sub (Vector.sub (mat, i), j)
                      val uv = Vector.sub (u, i) + Vector.sub (v, j)
                      val ok =
                        case goal of
                          GraphMatch.MinimizeCost => uv <= mij + 1.0e~7
                        | GraphMatch.MaximizeWeight => uv >= mij - 1.0e~7
                    in
                      ok andalso chkC (j + 1)
                    end
              in chkC 0 andalso chkR (i + 1) end
        in chkR 0 end
    in
      pairsOk andalso dualOk andalso approx (1.0e~7, !sumC, #totalCost res)
    end

  fun bruteAssign (goal : GraphMatch.assign_goal, mat : real vector vector) : real =
    let
      val r = Vector.length mat
      val c = if r = 0 then 0 else Vector.length (Vector.sub (mat, 0))
      val transposed = r > c
      val n = Int.min (r, c)
      val m = Int.max (r, c)
      fun at (i, j) =
        if transposed then Vector.sub (Vector.sub (mat, j), i)
        else Vector.sub (Vector.sub (mat, i), j)
      val used = Array.array (m, false)
      val best = ref (case goal of GraphMatch.MinimizeCost => Real.posInf | GraphMatch.MaximizeWeight => Real.negInf)
      fun dfs (i, acc) =
        if i >= n then
          (case goal of
             GraphMatch.MinimizeCost => if acc < !best then best := acc else ()
           | GraphMatch.MaximizeWeight => if acc > !best then best := acc else ())
        else
          let
            fun tryJ j =
              if j >= m then ()
              else
                (if not (Array.sub (used, j)) then
                   (Array.update (used, j, true);
                    dfs (i + 1, acc + at (i, j));
                    Array.update (used, j, false))
                 else ();
                 tryJ (j + 1))
          in tryJ 0 end
    in
      dfs (0, 0.0);
      !best
    end

  fun testHungarianAndJv () =
    let
      fun runSmall (0, _) = true
        | runSmall (k, g0) =
            let
              val (nR, g1) = Random.int (1, 5) g0
              val (nC, g2) = Random.int (1, 5) g1
              val (goalB, g3) = Random.bool g2
              val goal = if goalB then GraphMatch.MinimizeCost else GraphMatch.MaximizeWeight
              val gRef = ref g3
              val mat = Vector.tabulate (nR, fn _ =>
                Vector.tabulate (nC, fn _ =>
                  let val (x, g') = Random.int (~10, 20) (!gRef)
                  in gRef := g'; Real.fromInt x end))
              val rH = GraphMatch.hungarian goal mat
              val rJ = GraphMatch.jonkerVolgenant goal mat
              val opt = bruteAssign (goal, mat)
            in
              verifyAssignOptimal (goal, mat, rH) andalso
              verifyAssignOptimal (goal, mat, rJ) andalso
              approx (1.0e~7, #totalCost rH, opt) andalso
              approx (1.0e~7, #totalCost rJ, opt) andalso
              runSmall (k - 1, !gRef)
            end

      fun runMedium (0, _) = true
        | runMedium (k, g0) =
            let
              val (nR, g1) = Random.int (5, 20) g0
              val (nC, g2) = Random.int (5, 20) g1
              val (goalB, g3) = Random.bool g2
              val goal = if goalB then GraphMatch.MinimizeCost else GraphMatch.MaximizeWeight
              val gRef = ref g3
              val mat = Vector.tabulate (nR, fn _ =>
                Vector.tabulate (nC, fn _ =>
                  let val (x, g') = Random.int (~50, 100) (!gRef)
                  in gRef := g'; Real.fromInt x end))
              val rH = GraphMatch.hungarian goal mat
              val rJ = GraphMatch.jonkerVolgenant goal mat
            in
              verifyAssignOptimal (goal, mat, rH) andalso
              verifyAssignOptimal (goal, mat, rJ) andalso
              approx (1.0e~6, #totalCost rH, #totalCost rJ) andalso
              runMedium (k - 1, !gRef)
            end

      (* Bipartite graph max-weight and min-cost max-cardinality *)
      val bg = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 2, weight = 10.0, directed = false},
          {src = 0, dst = 3, weight = 1.0, directed = false},
          {src = 1, dst = 2, weight = 8.0, directed = false},
          {src = 1, dst = 3, weight = ~2.0, directed = false}
        ]
      }
      val bvw = GraphCsr.fullView bg
      val rMaxW = GraphMatch.bipartiteMaxWeightMatching bvw
      val rMinC = GraphMatch.bipartiteMinCostMatching bvw
    in
      check ("hungarian & jonkerVolgenant match brute-force + dual optimality on 40 small matrices",
        runSmall (40, Random.fromSeed 0w505));
      check ("hungarian & jonkerVolgenant agree + dual optimality on 25 medium rectangular matrices",
        runMedium (25, Random.fromSeed 0w606));
      check ("bipartiteMaxWeightMatching skips negative/suboptimal edges (weight 10.0, size 1)",
        verifyMatchingValid (bvw, rMaxW) andalso #size rMaxW = 1 andalso approx (1.0e~9, #totalWeight rMaxW, 10.0));
      check ("bipartiteMinCostMatching achieves max cardinality 2 with min cost 8.0 (10-2)",
        verifyMatchingValid (bvw, rMinC) andalso #size rMinC = 2 andalso approx (1.0e~9, #totalWeight rMinC, 8.0))
    end

  fun verifyBlossomDualCertificate (vw : GraphCsr.view, res : GraphMatch.blossom_weight_result) : bool =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val mRes = #matching res
      val y = #nodeDuals res
      val bls = #blossoms res
      val eps = 1.0e~7
      val nonNegY = Vector.all (fn yi => yi >= ~eps) y
      val nonNegZ = List.all (fn {nodes, dual} =>
        length nodes >= 3 andalso length nodes mod 2 = 1 andalso dual >= ~eps) bls

      (* Precompute node membership bitmask/bool array per blossom *)
      val blsArrs = List.map (fn {nodes, dual} =>
        let val arr = Array.array (n, false)
        in List.app (fn u => Array.update (arr, u, true)) nodes; (arr, dual, length nodes) end) bls

      (* Check dual feasibility: for every visible edge (u, v) with u <> v,
         y[u] + y[v] + sum_{B: u,v in B} z_B >= w(u,v) - eps *)
      val feasOk =
        let
          fun scan e =
            if e >= m then true
            else if GraphCsr.viewHasEdge (uvw, e) then
              let
                val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                val w = GraphCsr.viewEdgeWeight (uvw, e)
              in
                if u = v then scan (e + 1)
                else
                  let
                    val sumZ = List.foldl (fn ((arr, z, _), acc) =>
                      if Array.sub (arr, u) andalso Array.sub (arr, v) then acc + z else acc)
                      0.0 blsArrs
                    val lhs = Vector.sub (y, u) + Vector.sub (y, v) + sumZ
                  in
                    lhs >= w - eps andalso scan (e + 1)
                  end
              end
            else scan (e + 1)
        in scan 0 end

      (* Strong duality: primal weight = sum_v y[v] + sum_B ((|B|-1)/2) * z_B *)
      val dualSum =
        let
          val sY = Vector.foldl op+ 0.0 y
          val sZ = List.foldl (fn ((_, z, sz), acc) =>
            acc + Real.fromInt ((sz - 1) div 2) * z) 0.0 blsArrs
        in sY + sZ end
    in
      verifyMatchingValid (vw, mRes) andalso nonNegY andalso nonNegZ andalso feasOk
      andalso approx (1.0e~6, #totalWeight mRes, dualSum)
    end

  fun testBlossomCardinalityAndMaxWeight () =
    let
      (* Petersen graph: 10 vertices, 15 edges, perfect matching of size 5 *)
      val petersen = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 10,
        edges = [
          (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
          (5, 7), (7, 9), (9, 6), (6, 8), (8, 5),
          (0, 5), (1, 6), (2, 7), (3, 8), (4, 9)
        ]
      }
      val rPet = GraphMatch.blossomCardinality (GraphCsr.fullView petersen)

      (* Nested blossom torture test (blossom inside blossom with non-base bridge entry) *)
      val nestedBlossom = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 10,
        edges = [
          (0, 1), (1, 2), (2, 3), (3, 1),
          (2, 4), (4, 5), (5, 3),
          (4, 6), (6, 7), (7, 5),
          (7, 8), (8, 9), (9, 0)
        ]
      }
      val rNest = GraphMatch.blossomCardinality (GraphCsr.fullView nestedBlossom)
      val (bruteNestSz, _) = bruteMaxMatching (GraphCsr.fullView nestedBlossom, true)

      fun runRandomGeneral (0, _) = true
        | runRandomGeneral (k, g0) =
            let
              val (n, g1) = Random.int (2, 9) g0
              val (m, g2) = Random.int (0, 22) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (~2, 20) gb
                    in mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc) end
              val (csr, g3) = mk (g2, m, [])
              val vw = GraphCsr.fullView csr
              val rCard = GraphMatch.blossomCardinality vw
              val (brCard, _) = bruteMaxMatching (vw, true)
              val rWeight = GraphMatch.blossomMaxWeight vw
              val (_, brWeight) = bruteMaxMatching (vw, false)
            in
              verifyMatchingValid (vw, rCard) andalso #size rCard = brCard andalso
              verifyBlossomDualCertificate (vw, rWeight) andalso
              approx (1.0e~7, #totalWeight (#matching rWeight), brWeight) andalso
              runRandomGeneral (k - 1, g3)
            end

      (* Larger general graphs (25..35 nodes) verified via LP strong-duality certificate *)
      fun runLargerDualCert (0, _) = true
        | runLargerDualCert (k, g0) =
            let
              val (n, g1) = Random.int (20, 35) g0
              val (m, g2) = Random.int (30, 120) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (1, 100) gb
                    in mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc) end
              val (csr, g3) = mk (g2, m, [])
              val vw = GraphCsr.fullView csr
              val rW = GraphMatch.blossomMaxWeight vw
            in
              verifyBlossomDualCertificate (vw, rW) andalso runLargerDualCert (k - 1, g3)
            end
    in
      check ("Petersen graph blossomCardinality finds perfect matching of size 5",
        #size rPet = 5 andalso verifyMatchingValid (GraphCsr.fullView petersen, rPet));
      check ("nested blossom matches brute-force cardinality",
        #size rNest = bruteNestSz andalso verifyMatchingValid (GraphCsr.fullView nestedBlossom, rNest));
      check ("blossomCardinality & blossomMaxWeight match brute-force + dual certificates on 40 general graphs",
        runRandomGeneral (40, Random.fromSeed 0w707));
      check ("blossomMaxWeight passes LP strong-duality + odd-set certificate on 15 larger graphs",
        runLargerDualCert (15, Random.fromSeed 0w808))
    end

  fun testGaleShapley () =
    let
      fun verifyStable (pPrefs : int list vector, rPrefs : int list vector,
                        res : GraphMatch.stable_result) : bool =
        let
          val nP = Vector.length pPrefs
          val nR = Vector.length rPrefs
          val rOfP = #receiverOfProposer res
          val pOfR = #proposerOfReceiver res
          fun indexOf (x, []) = ~1
            | indexOf (x, y :: ys) = if x = y then 0 else
                let val k = indexOf (x, ys) in if k < 0 then ~1 else k + 1 end
          val symOk =
            List.all (fn p =>
              case Vector.sub (rOfP, p) of
                NONE => true
              | SOME r => Vector.sub (pOfR, r) = SOME p andalso
                          indexOf (r, Vector.sub (pPrefs, p)) >= 0 andalso
                          indexOf (p, Vector.sub (rPrefs, r)) >= 0)
              (List.tabulate (nP, fn i => i))
          (* Check no blocking pair (p, r) *)
          val noBlocking =
            List.all (fn p =>
              let
                val pp = Vector.sub (pPrefs, p)
                val pCurRnk =
                  case Vector.sub (rOfP, p) of
                    NONE => length pp + 1
                  | SOME r => indexOf (r, pp)
              in
                List.all (fn r =>
                  let
                    val rIdx = indexOf (r, pp)
                  in
                    if rIdx < 0 orelse rIdx >= pCurRnk then true
                    else
                      let
                        val rp = Vector.sub (rPrefs, r)
                        val pInR = indexOf (p, rp)
                        val rCurRnk =
                          case Vector.sub (pOfR, r) of
                            NONE => length rp + 1
                          | SOME p' => indexOf (p', rp)
                      in
                        pInR < 0 orelse pInR >= rCurRnk
                      end
                  end) (List.tabulate (nR, fn j => j))
              end) (List.tabulate (nP, fn i => i))
        in
          symOk andalso noBlocking
        end

      fun shuffleList (g, xs) =
        let
          val arr = Array.fromList xs
          val n = Array.length arr
          fun loop (g, i) =
            if i <= 0 then (Array.foldr op:: [] arr, g)
            else
              let
                val (j, g') = Random.int (0, i) g
                val tmp = Array.sub (arr, i)
              in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                loop (g', i - 1)
              end
        in loop (g, n - 1) end

      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (nP, g1) = Random.int (2, 10) g0
              val (nR, g2) = Random.int (2, 10) g1
              val gRef = ref g2
              val pPrefs = Vector.tabulate (nP, fn _ =>
                let
                  val allR = List.tabulate (nR, fn j => j)
                  val (shuf, gA) = shuffleList (!gRef, allR)
                  val (dropLast, gB) = Random.bool gA
                  val lst = if dropLast andalso length shuf > 1 then tl shuf else shuf
                in gRef := gB; lst end)
              val rPrefs = Vector.tabulate (nR, fn _ =>
                let
                  val allP = List.tabulate (nP, fn i => i)
                  val (shuf, gA) = shuffleList (!gRef, allP)
                  val (dropLast, gB) = Random.bool gA
                  val lst = if dropLast andalso length shuf > 1 then tl shuf else shuf
                in gRef := gB; lst end)
              val res = GraphMatch.galeShapley {proposerPrefs = pPrefs, receiverPrefs = rPrefs}
            in
              verifyStable (pPrefs, rPrefs, res) andalso runBatch (k - 1, !gRef)
            end
    in
      check ("galeShapley produces valid stable matchings with zero blocking pairs on 40 random instances",
        runBatch (40, Random.fromSeed 0w909));
      check ("galeShapley rejects duplicate preferences",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphMatch.galeShapley {
            proposerPrefs = Vector.fromList [[0, 0]],
            receiverPrefs = Vector.fromList [[0]]
          }))
    end

  fun testMatchAuditRegressions () =
    let
      (* 1. 7-blossom contraction & larger sparse general graphs: blossomCardinality = unit blossomMaxWeight *)
      val sevenBlossom = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 10,
        edges = [
          (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (7, 1),
          (4, 8), (8, 9)
        ]
      }
      val r7c = GraphMatch.blossomCardinality (GraphCsr.fullView sevenBlossom)
      val r7w = GraphMatch.blossomMaxWeight (GraphCsr.fullView sevenBlossom)

      fun checkLargerCardVsUnitWeight (0, _) = true
        | checkLargerCardVsUnitWeight (k, g0) =
            let
              val (n, g1) = Random.int (16, 26) g0
              val (m, g2) = Random.int (n, 2 * n) g1
              fun mk (0, g, acc) = (acc, g)
                | mk (r, g, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                    in
                      if u = v then mk (r - 1, gb, acc)
                      else mk (r - 1, gb, (u, v) :: acc)
                    end
              val (es, g3) = mk (m, g2, [])
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Undirected, nodeCount = n, edges = es
              }
              val vw = GraphCsr.fullView csr
              val rc = GraphMatch.blossomCardinality vw
              val rw = GraphMatch.blossomMaxWeight vw
            in
              verifyMatchingValid (vw, rc)
              andalso verifyBlossomDualCertificate (vw, rw)
              andalso #size rc = #size (#matching rw)
              andalso checkLargerCardVsUnitWeight (k - 1, g3)
            end

      (* 2. Jonker-Volgenant 1x1 finite duals and tiny 1e-14 matrix *)
      val m1x1 = Vector.fromList [Vector.fromList [42.5]]
      val jv1 = GraphMatch.jonkerVolgenant GraphMatch.MinimizeCost m1x1
      val u0 = Vector.sub (#uDual jv1, 0)
      val v0 = Vector.sub (#vDual jv1, 0)

      val mTiny = Vector.fromList [
        Vector.fromList [9.0e~14, 2.0e~14, 7.0e~14],
        Vector.fromList [6.0e~14, 4.0e~14, 3.0e~14],
        Vector.fromList [5.0e~14, 8.0e~14, 1.0e~14]
      ]
      val jvTiny = GraphMatch.jonkerVolgenant GraphMatch.MinimizeCost mTiny
      val huTiny = GraphMatch.hungarian GraphMatch.MinimizeCost mTiny

      (* 3. blossomMaxWeight filtered-view strong duality *)
      val filtBase = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 100.0, directed = false},
          {src = 0, dst = 2, weight = 7.0, directed = false},
          {src = 2, dst = 3, weight = 8.0, directed = false},
          {src = 3, dst = 5, weight = 9.0, directed = false},
          {src = 0, dst = 5, weight = 6.0, directed = false},
          {src = 4, dst = 5, weight = 50.0, directed = false}
        ]
      }
      val filtVw = GraphCsr.filterNodes (fn u => u <> 1 andalso u <> 4) (GraphCsr.fullView filtBase)
      val rFilt = GraphMatch.blossomMaxWeight filtVw
    in
      check ("blossomCardinality handles 7-blossom contraction optimally",
        #size r7c = 5 andalso #size r7c = #size (#matching r7w)
        andalso verifyMatchingValid (GraphCsr.fullView sevenBlossom, r7c));
      check ("blossomCardinality matches unit-weight blossomMaxWeight on 40 larger sparse graphs",
        checkLargerCardVsUnitWeight (40, Random.fromSeed 0w4242));
      check ("jonkerVolgenant 1x1 produces finite duals summing to entry",
        Real.isFinite u0 andalso Real.isFinite v0
        andalso approx (1.0e~12, u0 + v0, 42.5)
        andalso approx (1.0e~12, #totalCost jv1, 42.5));
      check ("jonkerVolgenant matches hungarian on tiny 1e-14 matrix",
        approx (1.0e~24, #totalCost jvTiny, #totalCost huTiny)
        andalso approx (1.0e~24, #totalCost jvTiny, 9.0e~14));
      check ("blossomMaxWeight satisfies LP strong duality on filtered node view",
        verifyBlossomDualCertificate (filtVw, rFilt)
        andalso approx (1.0e~12, Vector.sub (#nodeDuals rFilt, 1), 0.0)
        andalso approx (1.0e~12, Vector.sub (#nodeDuals rFilt, 4), 0.0))
    end

  val tests =
    Test.describe "graph/matching"
      [Test.it "hopcroft-karp" testHopcroftKarp,
       Test.it "hungarian-and-jonker-volgenant" testHungarianAndJv,
       Test.it "blossom-cardinality-and-max-weight" testBlossomCardinalityAndMaxWeight,
       Test.it "gale-shapley" testGaleShapley,
       Test.it "audit-regressions" testMatchAuditRegressions]
end

structure GraphMatchTestsMain =
  Main (struct val name = "graph/matching" val tests = GraphMatchTests.tests end)
val () = GraphMatchTestsMain.main ()
