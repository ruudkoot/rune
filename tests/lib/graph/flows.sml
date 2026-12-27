(* libraries: test/unit graph collections random *)
(* Unit, differential, flow-conservation, max-flow min-cut, Gomory-Hu all-pairs,
   MCF complementary-slackness, and stack-safety tests for GraphFlow. *)
structure GraphFlowTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun verifyFlowValid (vw : GraphCsr.view, res : GraphFlow.max_flow_result) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val src = #source res
      val dst = #sink res
      val flows = #edgeFlows res
      val net = Array.array (n, 0.0)
      val capOk = ref true
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              let val f = Vector.sub (flows, e)
              in
                if GraphCsr.viewHasEdge (vw, e) then
                  let
                    val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val c = GraphCsr.viewEdgeWeight (vw, e)
                    val isDir = GraphCsr.viewEdgeDirected (vw, e)
                  in
                    if u = v then
                      (if Real.abs f > 1.0e~9 then capOk := false else ())
                    else if isDir then
                      (if f < ~1.0e~9 orelse f > c + 1.0e~9 then capOk := false else ())
                    else
                      (if Real.abs f > c + 1.0e~9 then capOk := false else ());
                    Array.update (net, u, Array.sub (net, u) + f);
                    Array.update (net, v, Array.sub (net, v) - f)
                  end
                else (if Real.abs f > 1.0e~9 then capOk := false else ());
                scan (e + 1)
              end
        in scan 0 end
      val consOk =
        let
          fun chk u =
            if u >= n then true
            else if not (GraphCsr.viewHasNode (vw, u)) then chk (u + 1)
            else
              let val nu = Array.sub (net, u)
              in
                if u = src then approx (1.0e~8, nu, #maxFlow res) andalso chk (u + 1)
                else if u = dst then approx (1.0e~8, nu, ~(#maxFlow res)) andalso chk (u + 1)
                else approx (1.0e~8, nu, 0.0) andalso chk (u + 1)
              end
        in chk 0 end
    in
      !capOk andalso consOk
    end

  fun verifyCutValid (vw : GraphCsr.view, res : GraphFlow.st_cut_result) : bool =
    let
      val m = GraphCsr.viewEdgeCount vw
      val inS = #inSourceSide res
      val sumCap = ref 0.0
      val expectedCut = ref []
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val isDir = GraphCsr.viewEdgeDirected (vw, e)
                   val su = Vector.sub (inS, u)
                   val sv = Vector.sub (inS, v)
                 in
                   if (isDir andalso su andalso not sv)
                      orelse (not isDir andalso su <> sv) then
                     (sumCap := !sumCap + GraphCsr.viewEdgeWeight (vw, e);
                      expectedCut := e :: !expectedCut)
                   else ()
                 end
               else ();
               scan (e + 1))
        in scan 0 end
    in
      Vector.sub (inS, #source res) andalso
      not (Vector.sub (inS, #sink res)) andalso
      #cutEdges res = List.rev (!expectedCut) andalso
      approx (1.0e~8, !sumCap, #cutValue res)
    end

  fun testMaxFlowAndStCut () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (n, g1) = Random.int (2, 14) g0
              val (m, g2) = Random.int (0, 40) g1
              val (dKind, g3) = Random.int (0, 2) g2
              val dir = if dKind = 0 then GraphCsr.Directed
                        else if dKind = 1 then GraphCsr.Undirected
                        else GraphCsr.Mixed
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = List.rev acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (wInt, gc) = Random.int (0, 30) gb
                      val (frac, gd) = Random.bool gc
                      val w = Real.fromInt wInt + (if frac then 0.25 else 0.0)
                      val (isD, ge) =
                        case dir of
                          GraphCsr.Directed => (true, gd)
                        | GraphCsr.Undirected => (false, gd)
                        | GraphCsr.Mixed => Random.bool gd
                    in
                      mk (ge, r - 1, {src = u, dst = v, weight = w, directed = isD} :: acc)
                    end
              val (csr, g4) = mk (g3, m, [])
              val vw = GraphCsr.fullView csr
              val (s, g5) = Random.int (0, n - 1) g4
              val (tRaw, g6) = Random.int (0, n - 1) g5
              val t = if tRaw = s then (s + 1) mod n else tRaw
              val rDin = GraphFlow.dinic (vw, s, t)
              val rPr = GraphFlow.pushRelabel (vw, s, t)
              val rEk = GraphFlow.edmondsKarp (vw, s, t)
              val rCut = GraphFlow.minStCut (vw, s, t)
              val okEq =
                approx (1.0e~7, #maxFlow rDin, #maxFlow rPr) andalso
                approx (1.0e~7, #maxFlow rPr, #maxFlow rEk) andalso
                approx (1.0e~7, #maxFlow rDin, #cutValue rCut)
              val okValid =
                verifyFlowValid (vw, rDin) andalso
                verifyFlowValid (vw, rPr) andalso
                verifyFlowValid (vw, rEk) andalso
                verifyCutValid (vw, rCut)
            in
              okEq andalso okValid andalso runBatch (k - 1, g6)
            end

      (* Capacity-scaling diamond with 10^9 + 1 capacities *)
      val scaleG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0e9, directed = true},
          {src = 0, dst = 2, weight = 1.0e9, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 1, dst = 3, weight = 1.0e9, directed = true},
          {src = 2, dst = 3, weight = 1.0e9, directed = true}
        ]
      }
      val svw = GraphCsr.fullView scaleG
      val fDin = GraphFlow.dinic (svw, 0, 3)
      val fPr = GraphFlow.pushRelabel (svw, 0, 3)
      val fEk = GraphFlow.edmondsKarp (svw, 0, 3)
    in
      check ("Dinic/PushRelabel/EdmondsKarp/minStCut agree and conserve flow on 40 random graphs",
        runBatch (40, Random.fromSeed 0w101));
      check ("1e9 capacity-scaling diamond gives exact 2e9 across all 3 solvers",
        approx (1.0e~3, #maxFlow fDin, 2.0e9) andalso
        approx (1.0e~3, #maxFlow fPr, 2.0e9) andalso
        approx (1.0e~3, #maxFlow fEk, 2.0e9));
      check ("max-flow rejects equal source and sink",
        raisesCode GraphError.InvalidArgument (fn () => GraphFlow.dinic (svw, 0, 0)))
    end

  fun testStoerWagnerAndGomoryHu () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (n, g1) = Random.int (2, 10) g0
              val (m, g2) = Random.int (0, 28) g1
              fun mk (g, 0, acc) =
                    (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = acc}, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (1, 20) gb
                    in
                      mk (gc, r - 1, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc)
                    end
              val (csr, g3) = mk (g2, m, [])
              val vw = GraphCsr.fullView csr
              val sw = GraphFlow.stoerWagner vw
              val gh = GraphFlow.gomoryHuTree vw

              val minPairCut = ref Real.posInf
              val allPairsOk = ref true
              val () =
                let
                  fun outer u =
                    if u >= n then ()
                    else
                      (let
                         fun inner v =
                           if v >= n then ()
                           else
                             let
                               val c = #cutValue (GraphFlow.minStCut (vw, u, v))
                               val ghC = GraphFlow.gomoryHuMaxFlow (gh, u, v)
                             in
                               if c < !minPairCut then minPairCut := c else ();
                               if not (approx (1.0e~8, c, ghC)) then allPairsOk := false else ();
                               inner (v + 1)
                             end
                       in inner (u + 1) end;
                       outer (u + 1))
                in outer 0 end

              val sumSwCut =
                List.foldl (fn (e, acc) => acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 (#cutEdges sw)
              val swOk =
                not (null (#sideA sw)) andalso not (null (#sideB sw)) andalso
                approx (1.0e~8, #cutValue sw, !minPairCut) andalso
                approx (1.0e~8, #cutValue sw, sumSwCut)
            in
              !allPairsOk andalso swOk andalso runBatch (k - 1, g3)
            end
    in
      check ("Stoer-Wagner and Gomory-Hu match all-pairs minStCut on 25 random graphs",
        runBatch (25, Random.fromSeed 0w202))
    end

  fun verifyMcfOptimal (spec : GraphFlow.mcf_spec, res : GraphFlow.mcf_result) : bool =
    let
      val vw = #graph spec
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val sup = #supply spec
      val loVec = #lower spec
      val capVec = #capacity spec
      val costVec = #cost spec
      val flows = #edgeFlows res
      val pi = #potentials res
      val net = Array.array (n, 0.0)
      val sumCost = ref 0.0
      val boundsAndSlackOk = ref true
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              let val f = Vector.sub (flows, e)
              in
                if GraphCsr.viewHasEdge (vw, e) then
                  let
                    val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
                    val lo = case loVec of NONE => 0.0 | SOME lv => Vector.sub (lv, e)
                    val hi = Vector.sub (capVec, e)
                    val c = Vector.sub (costVec, e)
                    val rc = c + Vector.sub (pi, u) - Vector.sub (pi, v)
                    val scaleTol = 1.0e~7 * Real.max (1.0, Real.abs c + Real.abs (Vector.sub (pi, u)) + Real.abs (Vector.sub (pi, v)))
                  in
                    if f < lo - 1.0e~7 orelse f > hi + 1.0e~7 then
                      boundsAndSlackOk := false
                    else ();
                    (* Complementary slackness:
                       If f < hi - eps (forward residual open), rc >= -tol
                       If f > lo + eps (backward residual open), rc <= tol *)
                    if (not (Real.isFinite hi) orelse f < hi - 1.0e~7) andalso rc < ~scaleTol then
                      boundsAndSlackOk := false
                    else ();
                    if f > lo + 1.0e~7 andalso rc > scaleTol then
                      boundsAndSlackOk := false
                    else ();
                    Array.update (net, u, Array.sub (net, u) + f);
                    Array.update (net, v, Array.sub (net, v) - f);
                    sumCost := !sumCost + f * c
                  end
                else ();
                scan (e + 1)
              end
        in scan 0 end
      val consOk =
        let
          fun chk u =
            if u >= n then true
            else if not (GraphCsr.viewHasNode (vw, u)) then chk (u + 1)
            else approx (1.0e~7, Array.sub (net, u), Vector.sub (sup, u)) andalso chk (u + 1)
        in chk 0 end
    in
      !boundsAndSlackOk andalso consOk andalso approx (1.0e~6, !sumCost, #totalCost res)
    end

  fun testMinCostFlowAndSimplex () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, g0) =
            let
              val (n, g1) = Random.int (3, 12) g0
              val (m, g2) = Random.int (4, 30) g1
              fun mk (g, 0, acc) = (List.rev acc, g)
                | mk (g, r, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (lo, gc) = Random.int (0, 2) gb
                      val (span, gd) = Random.int (0, 10) gc
                      val (c, ge) = Random.int (~6, 12) gd
                    in
                      mk (ge, r - 1, (u, v, Real.fromInt lo, Real.fromInt (lo + span), Real.fromInt c) :: acc)
                    end
              val (rawEs, g3) = mk (g2, m, [])
              val csr = GraphCsr.fromEdges {
                direction = GraphCsr.Directed,
                nodeCount = n,
                edges = List.map (fn (u, v, _, hi, _) => {src = u, dst = v, weight = hi, directed = true}) rawEs
              }
              val vw = GraphCsr.fullView csr
              (* Generate feasible supplies by choosing random primal flows in [lo, hi] first (80% of cases)
                 or random supplies (20% of cases, possibly infeasible) *)
              val (makeFeas, g4) = Random.bool g3
              val supArr = Array.array (n, 0.0)
              val g5 =
                if makeFeas then
                  let
                    fun addF (g, []) = g
                      | addF (g, (u, v, lo, hi, _) :: rest) =
                          let
                            val (t, g') = Random.real g
                            val f = lo + t * (hi - lo)
                          in
                            Array.update (supArr, u, Array.sub (supArr, u) + f);
                            Array.update (supArr, v, Array.sub (supArr, v) - f);
                            addF (g', rest)
                          end
                  in addF (g4, rawEs) end
                else
                  let
                    fun addS (g, i, acc) =
                      if i = n - 1 then (Array.update (supArr, i, ~acc); g)
                      else
                        let val (s, g') = Random.int (~5, 5) g
                            val sr = Real.fromInt s
                        in Array.update (supArr, i, sr); addS (g', i + 1, acc + sr) end
                  in addS (g4, 0, 0.0) end
              val spec : GraphFlow.mcf_spec = {
                graph = vw,
                supply = Array.vector supArr,
                lower = SOME (Vector.fromList (List.map #3 rawEs)),
                capacity = Vector.fromList (List.map #4 rawEs),
                cost = Vector.fromList (List.map #5 rawEs)
              }
              val rSsp = GraphFlow.minCostFlowSsp spec
              val rSpx = GraphFlow.networkSimplex spec
              val ok =
                #status rSsp = #status rSpx andalso
                (case #status rSpx of
                   GraphFlow.McfOptimal =>
                     approx (1.0e~6, #totalCost rSsp, #totalCost rSpx) andalso
                     verifyMcfOptimal (spec, rSsp) andalso
                     verifyMcfOptimal (spec, rSpx)
                 | GraphFlow.McfInfeasible => true
                 | GraphFlow.McfUnbounded => true)
            in
              ok andalso runBatch (k - 1, g5)
            end

      (* Tamassia-style orthogonalization MCF with lower=1, cap=4, degenerate zero costs *)
      val tamG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (2, 0)]
      }
      val tamSpec : GraphFlow.mcf_spec = {
        graph = GraphCsr.fullView tamG,
        supply = Vector.fromList [0.0, 0.0, 0.0, 0.0],
        lower = SOME (Vector.fromList [1.0, 1.0, 1.0, 1.0, 0.0, 0.0]),
        capacity = Vector.fromList [4.0, 4.0, 4.0, 4.0, 4.0, 4.0],
        cost = Vector.fromList [0.0, 0.0, 0.0, 0.0, 1.0, 1.0]
      }
      val rTamSsp = GraphFlow.minCostFlowSsp tamSpec
      val rTamSpx = GraphFlow.networkSimplex tamSpec

      (* Bounded negative cycle involving Real.posInf negative-cost arc + finite positive arc *)
      val bndInfG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 2,
        edges = [(0, 1), (1, 0)]
      }
      val bndInfSpec : GraphFlow.mcf_spec = {
        graph = GraphCsr.fullView bndInfG,
        supply = Vector.fromList [0.0, 0.0],
        lower = NONE,
        capacity = Vector.fromList [Real.posInf, 10.0],
        cost = Vector.fromList [~5.0, 2.0]
      }
      val rBndSsp = GraphFlow.minCostFlowSsp bndInfSpec
      val rBndSpx = GraphFlow.networkSimplex bndInfSpec

      (* Multi-node Real.posInf negative-cost arcs + finite arcs + non-zero supplies *)
      val multiInfG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [(0, 1), (1, 2), (2, 0), (1, 3), (3, 0), (2, 3)]
      }
      val multiInfSpec : GraphFlow.mcf_spec = {
        graph = GraphCsr.fullView multiInfG,
        supply = Vector.fromList [4.0, 0.0, ~1.0, ~3.0],
        lower = NONE,
        capacity = Vector.fromList [Real.posInf, Real.posInf, 5.0, 6.0, 7.0, Real.posInf],
        cost = Vector.fromList [~4.0, ~3.0, 1.0, 2.0, 1.0, ~2.0]
      }
      val rMultiSsp = GraphFlow.minCostFlowSsp multiInfSpec
      val rMultiSpx = GraphFlow.networkSimplex multiInfSpec

      (* Unbounded negative-cost cycle with Real.posInf capacity *)
      val unbG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 2,
        edges = [(0, 1), (1, 0)]
      }
      val unbSpec : GraphFlow.mcf_spec = {
        graph = GraphCsr.fullView unbG,
        supply = Vector.fromList [0.0, 0.0],
        lower = NONE,
        capacity = Vector.fromList [Real.posInf, Real.posInf],
        cost = Vector.fromList [~1.0, ~2.0]
      }
    in
      check ("minCostFlowSsp and networkSimplex agree & satisfy complementary slackness on 40 random MCFs",
        runBatch (40, Random.fromSeed 0w303));
      check ("Tamassia-style circulation optimal across SSP and Network Simplex",
        #status rTamSsp = GraphFlow.McfOptimal andalso
        #status rTamSpx = GraphFlow.McfOptimal andalso
        approx (1.0e~8, #totalCost rTamSsp, #totalCost rTamSpx) andalso
        verifyMcfOptimal (tamSpec, rTamSsp) andalso
        verifyMcfOptimal (tamSpec, rTamSpx));
      check ("bounded Real.posInf negative cycle returns McfOptimal ~30.0 across SSP & Simplex",
        #status rBndSsp = GraphFlow.McfOptimal andalso
        #status rBndSpx = GraphFlow.McfOptimal andalso
        approx (1.0e~8, #totalCost rBndSsp, ~30.0) andalso
        approx (1.0e~8, #totalCost rBndSpx, ~30.0) andalso
        verifyMcfOptimal (bndInfSpec, rBndSsp) andalso
        verifyMcfOptimal (bndInfSpec, rBndSpx));
      check ("multi-node Real.posInf + finite negative cycles match SSP & Simplex",
        #status rMultiSsp = GraphFlow.McfOptimal andalso
        #status rMultiSpx = GraphFlow.McfOptimal andalso
        approx (1.0e~7, #totalCost rMultiSsp, #totalCost rMultiSpx) andalso
        verifyMcfOptimal (multiInfSpec, rMultiSsp) andalso
        verifyMcfOptimal (multiInfSpec, rMultiSpx));
      check ("unbounded infinite-cap negative cycle reports McfUnbounded",
        #status (GraphFlow.minCostFlowSsp unbSpec) = GraphFlow.McfUnbounded andalso
        #status (GraphFlow.networkSimplex unbSpec) = GraphFlow.McfUnbounded);
      let
        (* Infeasible supplies + disconnected infinite-capacity negative self-loop must report McfInfeasible. *)
        val gInfeasLoop = GraphCsr.fromEdgesUnweighted {
          direction = GraphCsr.Directed,
          nodeCount = 3,
          edges = [(0, 0)]
        }
        val infeasLoopSpec = {
          graph = GraphCsr.fullView gInfeasLoop,
          supply = Vector.fromList [0.0, 1.0, ~1.0],
          lower = NONE,
          capacity = Vector.fromList [Real.posInf],
          cost = Vector.fromList [~5.0]
        }
      in
        check ("infeasible supplies with infinite negative cycle reports McfInfeasible on both solvers",
          #status (GraphFlow.minCostFlowSsp infeasLoopSpec) = GraphFlow.McfInfeasible andalso
          #status (GraphFlow.networkSimplex infeasLoopSpec) = GraphFlow.McfInfeasible)
      end
    end

  fun testStackSafety () =
    let
      val n = 20000
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = n,
        edges = List.tabulate (n - 1, fn i => {src = i, dst = i + 1, weight = 7.0, directed = true})
      }
      val vw = GraphCsr.fullView g
      val rD = GraphFlow.dinic (vw, 0, n - 1)
      val rP = GraphFlow.pushRelabel (vw, 0, n - 1)
      val sup = Vector.tabulate (n, fn i => if i = 0 then 3.0 else if i = n - 1 then ~3.0 else 0.0)
      val caps = Vector.tabulate (n - 1, fn _ => 5.0)
      val costs = Vector.tabulate (n - 1, fn _ => 2.0)
      val rSpx = GraphFlow.networkSimplex {
        graph = vw, supply = sup, lower = NONE, capacity = caps, cost = costs
      }
    in
      check ("20k path Dinic & PushRelabel maxFlow = 7.0",
        approx (1.0e~8, #maxFlow rD, 7.0) andalso
        approx (1.0e~8, #maxFlow rP, 7.0));
      check ("20k path Network Simplex cost = 3 * 2 * 19999",
        #status rSpx = GraphFlow.McfOptimal andalso
        approx (1.0e~6, #totalCost rSpx, 6.0 * Real.fromInt (n - 1)))
    end

  fun testFlowAuditRegressions () =
    let
      (* 1. Gomory-Hu cut-equivalence across 25 random weighted undirected graphs *)
      fun cutWeightInGraph (vw : GraphCsr.view, inSide : bool array) : real =
        let
          val m = GraphCsr.viewEdgeCount vw
          fun scan (e, acc) =
            if e >= m then acc
            else if GraphCsr.viewHasEdge (vw, e) then
              let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
              in
                if Array.sub (inSide, u) <> Array.sub (inSide, v) then
                  scan (e + 1, acc + GraphCsr.viewEdgeWeight (vw, e))
                else scan (e + 1, acc)
              end
            else scan (e + 1, acc)
        in
          scan (0, 0.0)
        end

      fun checkGhCutEquiv (0, _) = true
        | checkGhCutEquiv (trials, g0) =
            let
              val (n, g1) = Random.int (4, 10) g0
              val (m, g2) = Random.int (n, n * 3) g1
              fun mk (0, g, acc) = (acc, g)
                | mk (r, g, acc) =
                    let
                      val (u, ga) = Random.int (0, n - 1) g
                      val (v, gb) = Random.int (0, n - 1) ga
                      val (w, gc) = Random.int (1, 12) gb
                    in
                      if u = v then mk (r - 1, gc, acc)
                      else mk (r - 1, gc, {src = u, dst = v, weight = Real.fromInt w, directed = false} :: acc)
                    end
              val (es, g3) = mk (m, g2, [])
              val csr = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = es}
              val vw = GraphCsr.fullView csr
              val tree = GraphFlow.gomoryHuTree vw
              val tEdges = #treeEdges tree
              val tAdj = Array.array (n, ([] : (int * int) list))
              val _ = List.foldl (fn ({u, v, ...}, idx) =>
                (Array.update (tAdj, u, (v, idx) :: Array.sub (tAdj, u));
                 Array.update (tAdj, v, (u, idx) :: Array.sub (tAdj, v));
                 idx + 1)) 0 tEdges
              fun checkTreeEdges ([], _) = true
                | checkTreeEdges ({u, v, cutValue} :: rest, idx) =
                    let
                      val vis = Array.array (n, false)
                      fun dfs x =
                        (Array.update (vis, x, true);
                         List.app (fn (y, ei) =>
                           if ei <> idx andalso not (Array.sub (vis, y)) then dfs y else ())
                           (Array.sub (tAdj, x)))
                      val () = dfs u
                      val actualCut = cutWeightInGraph (vw, vis)
                      val exactMinCut = #cutValue (GraphFlow.minStCut (vw, u, v))
                    in
                      not (Array.sub (vis, v))
                      andalso approx (1.0e~7, actualCut, cutValue)
                      andalso approx (1.0e~7, cutValue, exactMinCut)
                      andalso checkTreeEdges (rest, idx + 1)
                    end
            in
              length tEdges = n - 1
              andalso checkTreeEdges (tEdges, 0)
              andalso checkGhCutEquiv (trials - 1, g3)
            end

      (* 2. Tiny-capacity 1e-15 max-flow, min-cut, and MCF *)
      val tinyFlowG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0e~15, directed = true},
          {src = 1, dst = 3, weight = 1.0e~15, directed = true},
          {src = 0, dst = 2, weight = 1.0e~15, directed = true},
          {src = 2, dst = 3, weight = 1.0e~15, directed = true}
        ]
      }
      val tinyVw = GraphCsr.fullView tinyFlowG
      val td = GraphFlow.dinic (tinyVw, 0, 3)
      val tp = GraphFlow.pushRelabel (tinyVw, 0, 3)
      val te = GraphFlow.edmondsKarp (tinyVw, 0, 3)
      val tc = GraphFlow.minStCut (tinyVw, 0, 3)

      val tinyMcfG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 2,
        edges = [{src = 0, dst = 1, weight = 1.0, directed = true}]
      }
      val tinyMcfSpec = {
        graph = GraphCsr.fullView tinyMcfG,
        supply = Vector.fromList [1.0e~15, ~1.0e~15],
        lower = NONE,
        capacity = Vector.fromList [2.0e~15],
        cost = Vector.fromList [1.0e~15]
      }
      val tSsp = GraphFlow.minCostFlowSsp tinyMcfSpec
      val tSpx = GraphFlow.networkSimplex tinyMcfSpec

      (* 3. Tiny imbalanced supply [1e-8, 0.0] must be infeasible *)
      val imbalSpec = {
        graph = GraphCsr.fullView tinyMcfG,
        supply = Vector.fromList [1.0e~8, 0.0],
        lower = NONE,
        capacity = Vector.fromList [1.0],
        cost = Vector.fromList [1.0]
      }
      val imSsp = GraphFlow.minCostFlowSsp imbalSpec
      val imSpx = GraphFlow.networkSimplex imbalSpec

      (* 4. Maximally degenerate zero-supply disconnected negative-cycle MCF *)
      val degenG = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 1.0, directed = true},
          {src = 2, dst = 0, weight = 1.0, directed = true},
          {src = 3, dst = 4, weight = 1.0, directed = true},
          {src = 4, dst = 5, weight = 1.0, directed = true},
          {src = 5, dst = 3, weight = 1.0, directed = true}
        ]
      }
      val degenSpec = {
        graph = GraphCsr.fullView degenG,
        supply = Vector.fromList [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        lower = NONE,
        capacity = Vector.fromList [3.0, 2.0, 4.0, 5.0, 5.0, 5.0],
        cost = Vector.fromList [~4.0, 1.0, 1.0, 2.0, 2.0, ~1.0]
      }
      val dgSsp = GraphFlow.minCostFlowSsp degenSpec
      val dgSpx = GraphFlow.networkSimplex degenSpec
    in
      check ("Gomory-Hu trees are cut-equivalent on 25 random weighted graphs",
        checkGhCutEquiv (25, Random.fromSeed 0w54321));
      check ("tiny 1e-15 capacities work across Dinic/PushRelabel/EdmondsKarp/minStCut",
        approx (1.0e~26, #maxFlow td, 2.0e~15)
        andalso approx (1.0e~26, #maxFlow tp, 2.0e~15)
        andalso approx (1.0e~26, #maxFlow te, 2.0e~15)
        andalso approx (1.0e~26, #cutValue tc, 2.0e~15));
      check ("tiny 1e-15 MCF optimal on SSP and Network Simplex",
        #status tSsp = GraphFlow.McfOptimal
        andalso #status tSpx = GraphFlow.McfOptimal
        andalso approx (1.0e~40, #totalCost tSsp, 1.0e~30)
        andalso approx (1.0e~40, #totalCost tSpx, 1.0e~30));
      check ("tiny imbalanced supply [1e-8, 0.0] rejected as McfInfeasible",
        #status imSsp = GraphFlow.McfInfeasible
        andalso #status imSpx = GraphFlow.McfInfeasible);
      check ("degenerate zero-supply disconnected negative-cycle MCF matches SSP & Simplex",
        #status dgSsp = GraphFlow.McfOptimal
        andalso #status dgSpx = GraphFlow.McfOptimal
        andalso approx (1.0e~9, #totalCost dgSsp, ~4.0)
        andalso approx (1.0e~9, #totalCost dgSpx, ~4.0))
    end

  val tests =
    Test.describe "graph/flows"
      [Test.it "max-flow-and-st-cut" testMaxFlowAndStCut,
       Test.it "stoer-wagner-and-gomory-hu" testStoerWagnerAndGomoryHu,
       Test.it "min-cost-flow-and-network-simplex" testMinCostFlowAndSimplex,
       Test.it "audit-regressions" testFlowAuditRegressions,
       Test.it "20k-stack-safety" testStackSafety]
end

structure GraphFlowTestsMain =
  Main (struct val name = "graph/flows" val tests = GraphFlowTests.tests end)
val () = GraphFlowTestsMain.main ()
