(* libraries: test/unit graph collections random *)
(* Unit, differential, analytical, and 10k-node scale tests for GraphCentrality. *)
structure GraphCentralityTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testDegreeAndStrength () =
    let
      val gm = GraphCsr.fromEdges {
        direction = GraphCsr.Mixed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 1, dst = 2, weight = 3.0, directed = false},
          {src = 2, dst = 2, weight = 5.0, directed = false},
          {src = 0, dst = 3, weight = 4.0, directed = true}
        ]
      }
      val vw = GraphCsr.fullView gm
      val dOut = GraphCentrality.degree GraphCentrality.OutDegree vw
      val dIn = GraphCentrality.degree GraphCentrality.InDegree vw
      val dTot = GraphCentrality.degree GraphCentrality.TotalDegree vw
      val sOut = GraphCentrality.weightedStrength GraphCentrality.OutDegree vw
      val sIn = GraphCentrality.weightedStrength GraphCentrality.InDegree vw
      val sTot = GraphCentrality.weightedStrength GraphCentrality.TotalDegree vw

      val fvw = GraphCsr.filterNodes (fn u => u <> 3) vw
      val dfOut = GraphCentrality.degree GraphCentrality.OutDegree fvw
    in
      check ("mixed out-degrees",
        Vector.sub (dOut, 0) = 2 andalso Vector.sub (dOut, 1) = 1 andalso
        Vector.sub (dOut, 2) = 2 andalso Vector.sub (dOut, 3) = 0);
      check ("mixed in-degrees",
        Vector.sub (dIn, 0) = 0 andalso Vector.sub (dIn, 1) = 2 andalso
        Vector.sub (dIn, 2) = 2 andalso Vector.sub (dIn, 3) = 1);
      check ("mixed total degrees avoid double counting undirected edges",
        Vector.sub (dTot, 0) = 2 andalso Vector.sub (dTot, 1) = 2 andalso
        Vector.sub (dTot, 2) = 2 andalso Vector.sub (dTot, 3) = 1);
      check ("mixed weighted strengths",
        approx (1.0e~12, Vector.sub (sOut, 0), 6.0) andalso
        approx (1.0e~12, Vector.sub (sIn, 1), 5.0) andalso
        approx (1.0e~12, Vector.sub (sTot, 2), 8.0));
      check ("filtered node has degree 0",
        Vector.sub (dfOut, 0) = 1 andalso Vector.sub (dfOut, 3) = 0)
    end

  fun testPageRankAndHits () =
    let
      (* Directed 4-cycle with a dangling node 4 receiving edge from 0 *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 4)]
      }
      val vw = GraphCsr.fullView g
      val pr = GraphCentrality.pageRank GraphCentrality.defaultPagerank vw
      val sumPr = Vector.foldl op+ 0.0 (#scores pr)

      (* Personalized teleport on node 2 *)
      val pers = Vector.fromList [0.0, 0.0, 1.0, 0.0, 0.0]
      val prPers = GraphCentrality.pageRank {
        damping = 0.85, tol = 1.0e~11, maxIter = 500,
        teleport = SOME pers, weighted = false
      } vw

      (* HITS on clear hub (0 -> 1, 2, 3) and authority (1, 2, 3 <- 0, 4) *)
      val gh = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [(0, 1), (0, 2), (0, 3), (4, 1), (4, 2)]
      }
      val hr = GraphCentrality.hits GraphCentrality.defaultEigen (GraphCsr.fullView gh)
      val hubs = #hubs hr
      val auth = #authorities hr
    in
      check ("pageRank converges to < 1e-10 and sums to 1.0",
        #converged pr andalso #residual pr < 1.0e~10 andalso approx (1.0e~9, sumPr, 1.0));
      check ("personalized pageRank peaks at teleport target",
        #converged prPers andalso
        Vector.sub (#scores prPers, 2) > Vector.sub (#scores prPers, 0) andalso
        Vector.sub (#scores prPers, 2) > Vector.sub (#scores prPers, 4));
      check ("hits identifies hubs and authorities",
        #converged hr andalso
        Vector.sub (hubs, 0) > Vector.sub (hubs, 4) andalso
        Vector.sub (hubs, 4) > Vector.sub (hubs, 1) andalso
        Vector.sub (auth, 1) > Vector.sub (auth, 0) andalso
        approx (1.0e~9, Vector.sub (auth, 1), Vector.sub (auth, 2)) andalso
        Vector.sub (auth, 1) > Vector.sub (auth, 3));
      check ("pageRank rejects invalid damping",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCentrality.pageRank {
            damping = 1.0, tol = 1.0e~8, maxIter = 10, teleport = NONE, weighted = false
          } vw))
    end

  fun testEigenvectorAndKatz () =
    let
      (* Bipartite star K_{1,4}: center 0, leaves 1..4 *)
      val star = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [(0, 1), (0, 2), (0, 3), (0, 4)]
      }
      val svw = GraphCsr.fullView star
      val ev = GraphCentrality.eigenvectorCentrality GraphCentrality.defaultEigen svw
      val ratio = Vector.sub (#scores ev, 0) / Vector.sub (#scores ev, 1)

      (* Disconnected equal-radius components: 0-1 and 2-3 *)
      val disc = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (2, 3)]
      }
      val evDisc = GraphCentrality.eigenvectorCentrality GraphCentrality.defaultEigen (GraphCsr.fullView disc)
      val allNonNeg = Vector.foldl (fn (x, ok) => ok andalso x >= 0.0) true (#scores evDisc)

      (* Katz: verify (I - alpha * A^T) x = beta on directed and undirected graphs *)
      val dg = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 2.0, directed = true},
          {src = 2, dst = 3, weight = 0.5, directed = true},
          {src = 3, dst = 0, weight = 1.0, directed = true}
        ]
      }
      val alpha = 0.2
      val beta = Vector.fromList [1.0, 2.0, 1.5, 0.5]
      val kzDir = GraphCentrality.katzCentrality {
        alpha = alpha, beta = SOME beta, tol = 1.0e~11, maxIter = 500, normalized = false
      } (GraphCsr.fullView dg)
      val xDir = #scores kzDir
      (* x_1 = alpha * 1.0 * x_0 + beta_1, etc. *)
      val eqDir =
        approx (1.0e~9, Vector.sub (xDir, 1), alpha * 1.0 * Vector.sub (xDir, 0) + 2.0) andalso
        approx (1.0e~9, Vector.sub (xDir, 2), alpha * 2.0 * Vector.sub (xDir, 1) + 1.5) andalso
        approx (1.0e~9, Vector.sub (xDir, 3), alpha * 0.5 * Vector.sub (xDir, 2) + 0.5) andalso
        approx (1.0e~9, Vector.sub (xDir, 0), alpha * 1.0 * Vector.sub (xDir, 3) + 1.0)

      val kzUndir = GraphCentrality.katzCentrality {
        alpha = 0.1, beta = NONE, tol = 1.0e~11, maxIter = 500, normalized = false
      } svw
      val xU = #scores kzUndir
      val eqUndir =
        approx (1.0e~9, Vector.sub (xU, 0) - 0.1 * 4.0 * Vector.sub (xU, 1), 1.0) andalso
        approx (1.0e~9, Vector.sub (xU, 1) - 0.1 * Vector.sub (xU, 0), 1.0)
    in
      check ("eigenvectorCentrality converges on bipartite star with ratio sqrt(4)=2",
        #converged ev andalso approx (1.0e~8, ratio, 2.0));
      check ("eigenvectorCentrality stays non-negative on disconnected components",
        #converged evDisc andalso allNonNeg);
      check ("katzCentrality solves (I - alpha A^T)x = beta on directed graph",
        #converged kzDir andalso eqDir);
      check ("katzCentrality solves (I - alpha A)x = beta via CSR CG on undirected graph",
        #converged kzUndir andalso eqUndir)
    end

  (* Naive all-pairs shortest-path Brandes reference via explicit path enumeration *)
  fun naiveBetweenness (vw : GraphCsr.view, weighted : bool) : real vector * real vector =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val nodeScores = Array.array (n, 0.0)
      val edgeScores = Array.array (m, 0.0)
      val dir = GraphCsr.viewDirection vw
      fun pair (s, t) =
        if s = t orelse not (GraphCsr.viewHasNode (vw, s)) orelse not (GraphCsr.viewHasNode (vw, t)) then ()
        else
          let
            (* Compute all shortest paths from s using Dijkstra / BFS and collect preds *)
            val dist = Array.array (n, Real.posInf)
            val preds = Array.array (n, [] : (int * int) list)
            val visited = Array.array (n, false)
            val () = Array.update (dist, s, 0.0)
            fun extractMin () =
              let
                fun lp (u, bestU, bestD) =
                  if u >= n then bestU
                  else if not (Array.sub (visited, u)) andalso Array.sub (dist, u) < bestD then
                    lp (u + 1, u, Array.sub (dist, u))
                  else lp (u + 1, bestU, bestD)
              in lp (0, ~1, Real.posInf) end
            fun dijk () =
              case extractMin () of
                ~1 => ()
              | u =>
                  (Array.update (visited, u, true);
                   GraphCsr.viewFoldOut (fn (v, e, ()) =>
                     if v = u then ()
                     else
                       let
                         val w = if weighted then GraphCsr.viewEdgeWeight (vw, e) else 1.0
                         val nd = Array.sub (dist, u) + w
                         val dv = Array.sub (dist, v)
                         val tolEq = 1.0e~12 * Real.max (1.0, nd)
                       in
                         if not (Real.isFinite dv) orelse nd < dv - tolEq then
                           (Array.update (dist, v, nd); Array.update (preds, v, [(u, e)]))
                         else if Real.abs (nd - dv) <= tolEq then
                           Array.update (preds, v, (u, e) :: Array.sub (preds, v))
                         else ()
                       end) () (vw, u);
                   dijk ())
            val () = dijk ()
          in
            if not (Real.isFinite (Array.sub (dist, t))) then ()
            else
              let
                val paths = ref ([] : (int list * int list) list)
                fun enum (u, ns, es) =
                  if u = s then paths := (s :: ns, es) :: !paths
                  else
                    List.app (fn (p, e) => enum (p, u :: ns, e :: es)) (Array.sub (preds, u))
                val () = enum (t, [], [])
                val ps = !paths
                val cnt = Real.fromInt (length ps)
              in
                List.app (fn (ns, es) =>
                  (List.app (fn w =>
                     if w <> s andalso w <> t then
                       Array.update (nodeScores, w, Array.sub (nodeScores, w) + 1.0 / cnt)
                     else ()) ns;
                   List.app (fn e =>
                     Array.update (edgeScores, e, Array.sub (edgeScores, e) + 1.0 / cnt)) es)) ps
              end
          end
      fun loopS s =
        if s >= n then ()
        else
          let fun loopT t = if t >= n then () else (pair (s, t); loopT (t + 1))
          in loopT 0; loopS (s + 1) end
      val () = loopS 0
      val scale = if dir = GraphCsr.Undirected then 0.5 else 1.0
    in
      (Vector.tabulate (n, fn i => Array.sub (nodeScores, i) * scale),
       Vector.tabulate (m, fn i => Array.sub (edgeScores, i) * scale))
    end

  fun testBetweennessExactDifferential () =
    let
      fun runBatch (0, _) = true
        | runBatch (k, rng0) =
            let
              val (n, rng1) = Random.int (3, 9) rng0
              val (m, rng2) = Random.int (2, 18) rng1
              val (dk, rng3) = Random.int (0, 2) rng2
              val dir = if dk = 0 then GraphCsr.Directed
                        else if dk = 1 then GraphCsr.Undirected
                        else GraphCsr.Mixed
              val (wFlag, rng4) = Random.bool rng3
              fun mkEdges (0, g, acc) = (List.rev acc, g)
                | mkEdges (r, g, acc) =
                    let
                      val (u, g1) = Random.int (0, n - 1) g
                      val (v, g2) = Random.int (0, n - 1) g1
                      val (wi, g3) = Random.int (1, 5) g2
                      val (isD, g4) =
                        case dir of
                          GraphCsr.Directed => (true, g3)
                        | GraphCsr.Undirected => (false, g3)
                        | GraphCsr.Mixed => Random.bool g3
                    in
                      mkEdges (r - 1, g4, {src = u, dst = v, weight = Real.fromInt wi, directed = isD} :: acc)
                    end
              val (es, rng5) = mkEdges (m, rng4, [])
              val csr = GraphCsr.fromEdges {direction = dir, nodeCount = n, edges = es}
              val vw = GraphCsr.fullView csr
              val r = GraphCentrality.betweennessExact {normalized = false, weighted = wFlag} vw
              val (refN, refE) = naiveBetweenness (vw, wFlag)
              val okN = List.all (fn i =>
                approx (1.0e~9, Vector.sub (#nodes r, i), Vector.sub (refN, i)))
                (List.tabulate (n, fn i => i))
              val okE = List.all (fn i =>
                approx (1.0e~9, Vector.sub (#edges r, i), Vector.sub (refE, i)))
                (List.tabulate (m, fn i => i))
            in
              okN andalso okE andalso runBatch (k - 1, rng5)
            end
    in
      check ("betweennessExact matches naive reference (nodes + edges) on 25 random graphs",
        runBatch (25, Random.fromSeed 0w2026));
      check ("betweennessExact weighted rejects non-positive weights",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCentrality.betweennessExact {normalized = false, weighted = true}
            (GraphCsr.fullView (GraphCsr.fromEdges {
              direction = GraphCsr.Directed, nodeCount = 2,
              edges = [{src = 0, dst = 1, weight = 0.0, directed = true}]
            }))))
    end

  fun testKadabraAccuracyAndScale () =
    let
      (* 1. Grid + hub bridge graph: checkKadabra within epsilon of exact Brandes *)
      val edgesRef = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      val () =
        let
          fun addGrid (r, c) =
            if r >= 5 then ()
            else if c >= 5 then addGrid (r + 1, 0)
            else
              let val u = r * 5 + c
              in
                if r + 1 < 5 then
                  edgesRef := {src = u, dst = (r + 1) * 5 + c, weight = 1.0, directed = false} :: !edgesRef
                else ();
                if c + 1 < 5 then
                  edgesRef := {src = u, dst = r * 5 + (c + 1), weight = 2.0, directed = false} :: !edgesRef
                else ();
                addGrid (r, c + 1)
              end
        in addGrid (0, 0) end
      val grid = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = 25, edges = !edgesRef
      }
      val gvw = GraphCsr.fullView grid
      val exactU = GraphCentrality.betweennessExact {normalized = true, weighted = false} gvw
      val kadU = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w11, normalized = true, weighted = false, maxSamples = NONE
      } gvw
      val maxErrU =
        let
          fun lp (i, mx) =
            if i >= 25 then mx
            else lp (i + 1, Real.max (mx, Real.abs (Vector.sub (#nodes exactU, i) - Vector.sub (#scores kadU, i))))
        in lp (0, 0.0) end

      val exactW = GraphCentrality.betweennessExact {normalized = true, weighted = true} gvw
      val kadW = GraphCentrality.betweennessKadabra {
        epsilon = 0.06, delta = 0.05, seed = 0w29, normalized = true, weighted = true, maxSamples = NONE
      } gvw
      val maxErrW =
        let
          fun lp (i, mx) =
            if i >= 25 then mx
            else lp (i + 1, Real.max (mx, Real.abs (Vector.sub (#nodes exactW, i) - Vector.sub (#scores kadW, i))))
        in lp (0, 0.0) end

      (* 2. 10,000-node sparse small-world graph with central hub 0 *)
      val nBig = 10000
      val bigEdges =
        let
          fun mk (i, g, acc) =
            if i >= nBig then acc
            else
              let
                val next = (i + 1) mod nBig
                val (r1, g1) = Random.int (0, nBig - 1) g
                val acc1 = (i, next) :: acc
                val acc2 = if i mod 3 = 0 then (i, r1) :: acc1 else acc1
                val acc3 = if i > 0 andalso i mod 100 = 0 then (0, i) :: acc2 else acc2
              in
                mk (i + 1, g1, acc3)
              end
        in mk (0, Random.fromSeed 0w777, []) end
      val bigCsr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = nBig, edges = bigEdges
      }
      val kadBig = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w99, normalized = true, weighted = false, maxSamples = SOME 600
      } (GraphCsr.fullView bigCsr)
      val hubScore = Vector.sub (#scores kadBig, 0)
      val leafScore = Vector.sub (#scores kadBig, 17)
    in
      check ("Kadabra unweighted stays within epsilon=0.05 of exact Brandes on 5x5 grid",
        maxErrU <= 0.05);
      check ("Kadabra weighted stays within epsilon=0.06 of exact Brandes on weighted 5x5 grid",
        maxErrW <= 0.06);
      check ("Kadabra handles 10,000-node graph fast and ranks hub 0 above ordinary node",
        #samples kadBig > 0 andalso #samples kadBig <= 600 andalso hubScore > leafScore)
    end

  fun testClosenessHarmonicEccentricityCore () =
    let
      (* Disconnected: path 0-1-2 and isolated 3 *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (1, 2)]
      }
      val vw = GraphCsr.fullView g
      val cl = GraphCentrality.closenessExact {harmonic = false, normalized = true, weighted = false} vw
      val hm = GraphCentrality.harmonicCentrality {normalized = true, weighted = false} vw
      val pv = GraphCentrality.closenessPivot {pivots = 4, seed = 0w1, normalized = true, weighted = false} vw
      val ec = GraphCentrality.eccentricity {weighted = false} vw

      val path5 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 5,
        edges = [(0, 1), (1, 2), (2, 3), (3, 4)]
      }
      val ec5 = GraphCentrality.eccentricity {weighted = false} (GraphCsr.fullView path5)

      (* Coreness: K4 (0,1,2,3) + triangle (3,4,5) + tail (5,6) *)
      val gc = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 7,
        edges = [(0,1),(0,2),(0,3),(1,2),(1,3),(2,3),(3,4),(4,5),(3,5),(5,6)]
      }
      val cr = GraphCentrality.coreness (GraphCsr.fullView gc)

      (* Pivot closeness approximation vs exact on 40-node connected cycle+chords *)
      val c40 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 40,
        edges = List.tabulate (40, fn i => (i, (i + 1) mod 40)) @ [(0, 20), (10, 30)]
      }
      val cl40 = GraphCentrality.closenessExact {harmonic = false, normalized = true, weighted = false} (GraphCsr.fullView c40)
      val pv40 = GraphCentrality.closenessPivot {pivots = 16, seed = 0w5, normalized = true, weighted = false} (GraphCsr.fullView c40)
      val maxRelErr =
        let
          fun lp (i, mx) =
            if i >= 40 then mx
            else
              let val e = Vector.sub (cl40, i)
                  val p = Vector.sub (pv40, i)
              in lp (i + 1, Real.max (mx, Real.abs (p - e) / e)) end
        in lp (0, 0.0) end
    in
      (* For node 1: reaches 2 nodes at total dist 2, nAct=4 => (2/3)*(2/2) = 2/3 *)
      check ("closenessExact Wasserman-Faust on disconnected component",
        approx (1.0e~12, Vector.sub (cl, 1), 2.0 / 3.0) andalso
        Real.== (Vector.sub (cl, 3), 0.0));
      (* Harmonic for node 1: (1/1 + 1/1) / 3 = 2/3; node 0: (1/1 + 1/2) / 3 = 0.5 *)
      check ("harmonicCentrality on disconnected graph",
        approx (1.0e~12, Vector.sub (hm, 1), 2.0 / 3.0) andalso
        approx (1.0e~12, Vector.sub (hm, 0), 0.5));
      check ("closenessPivot falls back to exact when pivots >= nAct and approximates when < nAct",
        approx (1.0e~12, Vector.sub (pv, 1), Vector.sub (cl, 1)) andalso maxRelErr < 0.25);
      check ("eccentricity returns +inf on disconnected and exact on connected path",
        not (Real.isFinite (Vector.sub (ec, 0))) andalso
        approx (1.0e~12, Vector.sub (ec5, 2), 2.0) andalso
        approx (1.0e~12, Vector.sub (ec5, 0), 4.0));
      check ("coreness exact on K4 + triangle + tail",
        Vector.sub (cr, 0) = 3 andalso Vector.sub (cr, 3) = 3 andalso
        Vector.sub (cr, 4) = 2 andalso Vector.sub (cr, 6) = 1)
    end

  fun testAuditRegressions () =
    let
      (* 1. Kadabra unbiased normalization on small star K_{1,3} (n=4: center=1.0 norm, 3.0 raw) *)
      val star3 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (0, 2), (0, 3)]
      }
      val s3vw = GraphCsr.fullView star3
      val kadNorm = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w42, normalized = true, weighted = false, maxSamples = SOME 2000
      } s3vw
      val kadRaw = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w42, normalized = false, weighted = false, maxSamples = SOME 2000
      } s3vw
      (* 2. Tiny epsilon with maxSamples must not overflow Real.ceil *)
      val kadTinyEps = GraphCentrality.betweennessKadabra {
        epsilon = 1.0e~10, delta = 0.05, seed = 0w7, normalized = true, weighted = false, maxSamples = SOME 32
      } s3vw

      (* 3. Tiny positive edge weights (1e-14) in weighted Brandes and Kadabra *)
      val tinyG = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0e~14, directed = false},
          {src = 1, dst = 2, weight = 1.0e~14, directed = false},
          {src = 0, dst = 2, weight = 1.0e~14, directed = false},
          {src = 2, dst = 3, weight = 1.0e~14, directed = false}
        ]
      }
      val tinyVw = GraphCsr.fullView tinyG
      val tinyBtw = GraphCentrality.betweennessExact {normalized = false, weighted = true} tinyVw
      val tinyKad = GraphCentrality.betweennessKadabra {
        epsilon = 0.05, delta = 0.05, seed = 0w19, normalized = true, weighted = true, maxSamples = SOME 2000
      } tinyVw

      (* 4. All-zero-weight graph in eigenvectorCentrality returns zeros *)
      val zeroG = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [{src = 0, dst = 1, weight = 0.0, directed = false},
                 {src = 1, dst = 2, weight = 0.0, directed = false}]
      }
      val evZero = GraphCentrality.eigenvectorCentrality GraphCentrality.defaultEigen (GraphCsr.fullView zeroG)

      (* 5. PageRank on empty graph, all-dangling graph, and undirected self-loop (NetworkX oracle) *)
      val prEmpty = GraphCentrality.pageRank GraphCentrality.defaultPagerank
        (GraphCsr.fullView (GraphCsr.empty GraphCsr.Directed))
      val prLoop = GraphCentrality.pageRank {
        damping = 0.85, tol = 1.0e~12, maxIter = 500, teleport = NONE, weighted = true
      } (GraphCsr.fullView (GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        edges = [{src = 0, dst = 1, weight = 1.0, directed = false},
                 {src = 1, dst = 1, weight = 2.0, directed = false}]
      }))

      (* 6. closenessPivot with pivots = 1 still computes positive exact closeness for the sole pivot *)
      val p3 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]
      }
      val pv1 = GraphCentrality.closenessPivot {
        pivots = 1, seed = 0w1, normalized = true, weighted = false
      } (GraphCsr.fullView p3)
    in
      check ("Kadabra unbiased normalized betweenness on K_{1,3} center ~ 1.0",
        approx (0.12, Vector.sub (#scores kadNorm, 0), 1.0)
        andalso Real.== (Vector.sub (#scores kadNorm, 1), 0.0));
      check ("Kadabra unbiased unnormalized betweenness on K_{1,3} center ~ 3.0",
        approx (0.36, Vector.sub (#scores kadRaw, 0), 3.0));
      check ("Kadabra tiny epsilon with maxSamples does not overflow",
        #samples kadTinyEps = 32);
      check ("Weighted Brandes exact on tiny 1e-14 weights (no false ties)",
        approx (1.0e~12, Vector.sub (#nodes tinyBtw, 0), 0.0)
        andalso approx (1.0e~12, Vector.sub (#nodes tinyBtw, 1), 0.0)
        andalso approx (1.0e~12, Vector.sub (#nodes tinyBtw, 2), 2.0)
        andalso approx (1.0e~12, Vector.sub (#nodes tinyBtw, 3), 0.0));
      check ("Weighted Kadabra accurate on tiny 1e-14 weights",
        approx (0.12, Vector.sub (#scores tinyKad, 2), 2.0 / 3.0)
        andalso Real.== (Vector.sub (#scores tinyKad, 1), 0.0));
      check ("eigenvectorCentrality returns zeros on all-zero-weight graph",
        #converged evZero
        andalso Vector.foldl (fn (x, ok) => ok andalso Real.== (x, 0.0)) true (#scores evZero));
      check ("pageRank handles empty graph and matches NetworkX on undirected self-loop",
        #converged prEmpty andalso Vector.length (#scores prEmpty) = 0
        andalso #converged prLoop
        andalso approx (1.0e~9, Vector.sub (#scores prLoop, 0), 0.2792207792207792)
        andalso approx (1.0e~9, Vector.sub (#scores prLoop, 1), 0.7207792207792208));
      check ("closenessPivot with pivots=1 returns strictly positive score for every vertex",
        Vector.sub (pv1, 0) > 0.0 andalso Vector.sub (pv1, 1) > 0.0 andalso Vector.sub (pv1, 2) > 0.0)
    end

  val tests =
    Test.describe "graph/centrality"
      [Test.it "degree-and-strength" testDegreeAndStrength,
       Test.it "pagerank-and-hits" testPageRankAndHits,
       Test.it "eigenvector-and-katz" testEigenvectorAndKatz,
       Test.it "betweenness-exact-differential" testBetweennessExactDifferential,
       Test.it "betweenness-kadabra-and-scale" testKadabraAccuracyAndScale,
       Test.it "closeness-harmonic-eccentricity-coreness" testClosenessHarmonicEccentricityCore,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphCentralityTestsMain =
  Main (struct val name = "graph/centrality" val tests = GraphCentralityTests.tests end)
val () = GraphCentralityTestsMain.main ()
