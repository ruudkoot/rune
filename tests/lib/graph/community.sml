(* libraries: test/unit graph collections random *)
(* Unit, Zachary Karate Club, SBM, Leiden connectivity, differential triangle,
   k-core/k-truss, Girvan-Newman, and link prediction tests for GraphCommunity. *)
structure GraphCommunityTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  (* Zachary's Karate Club (34 vertices 0..33, 78 undirected edges) *)
  val karateClub : GraphCsr.t =
    GraphCsr.fromEdgesUnweighted {
      direction = GraphCsr.Undirected,
      nodeCount = 34,
      edges = [
        (0,1),(0,2),(0,3),(0,4),(0,5),(0,6),(0,7),(0,8),(0,10),(0,11),(0,12),(0,13),(0,17),(0,19),(0,21),(0,31),
        (1,2),(1,3),(1,7),(1,13),(1,17),(1,19),(1,21),(1,30),
        (2,3),(2,7),(2,8),(2,9),(2,13),(2,27),(2,28),(2,32),
        (3,7),(3,12),(3,13),
        (4,6),(4,10),
        (5,6),(5,10),(5,16),
        (6,16),
        (8,30),(8,32),(8,33),
        (9,33),
        (13,33),
        (14,32),(14,33),
        (15,32),(15,33),
        (18,32),(18,33),
        (19,33),
        (20,32),(20,33),
        (22,32),(22,33),
        (23,25),(23,27),(23,29),(23,32),(23,33),
        (24,25),(24,27),(24,31),
        (25,31),
        (26,29),(26,33),
        (27,33),
        (28,31),(28,33),
        (29,32),(29,33),
        (30,32),(30,33),
        (31,32),(31,33),
        (32,33)
      ]
    }

  (* Verify every community in a partition induces a connected subgraph *)
  fun verifyAllCommunitiesConnected (vw : GraphCsr.view, res : GraphCommunity.partition_result) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val comm = #communityOf res
      val uvw = GraphCsr.undirectedView vw
      val vis = Array.array (n, false)
      val q = Array.array (n, 0)
      fun chkC c =
        if c >= #count res then true
        else
          case Vector.sub (#communities res, c) of
            [] => false
          | root :: rest =>
              let
                val head = ref 0
                val tail = ref 1
                val () = (Array.update (vis, root, true); Array.update (q, 0, root))
                fun bfs () =
                  if !head >= !tail then ()
                  else
                    let
                      val u = Array.sub (q, !head)
                      val () = head := !head + 1
                    in
                      GraphCsr.viewFoldOut (fn (v, _, ()) =>
                        if not (Array.sub (vis, v)) andalso Vector.sub (comm, v) = c then
                          (Array.update (vis, v, true);
                           Array.update (q, !tail, v);
                           tail := !tail + 1)
                        else ()) () (uvw, u);
                      bfs ()
                    end
                val () = bfs ()
                val ok = (!tail = length (root :: rest))
                fun clr i = if i >= !tail then () else (Array.update (vis, Array.sub (q, i), false); clr (i + 1))
                val () = clr 0
              in
                ok andalso chkC (c + 1)
              end
    in
      chkC 0
    end

  fun makeSbm (seed : Word64.word, k : int, blkSz : int, pIn : real, pOut : real) : GraphCsr.t * int vector =
    let
      val n = k * blkSz
      val es = ref ([] : (int * int) list)
      val rng = ref (Random.fromSeed seed)
      fun lpU u =
        if u >= n then ()
        else
          let
            val cu = u div blkSz
            fun lpV v =
              if v >= n then ()
              else
                let
                  val cv = v div blkSz
                  val p = if cu = cv then pIn else pOut
                  val (r, g') = Random.real (!rng)
                  val () = rng := g'
                in
                  if r < p then es := (u, v) :: !es else ();
                  lpV (v + 1)
                end
          in lpV (u + 1); lpU (u + 1) end
      val () = lpU 0
      val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = n, edges = !es}
      val truth = Vector.tabulate (n, fn u => u div blkSz)
    in
      (g, truth)
    end

  fun testLouvainLeidenLpaKarateAndSbm () =
    let
      val kvw = GraphCsr.fullView karateClub
      val lv = GraphCommunity.louvain GraphCommunity.defaultCommunity kvw
      val ld = GraphCommunity.leiden GraphCommunity.defaultLeiden kvw
      val lpa = GraphCommunity.labelPropagation {maxIter = 30, seed = 0w5, weighted = false} kvw

      val (sbm, truth) = makeSbm (0w123, 3, 20, 0.7, 0.02)
      val svw = GraphCsr.fullView sbm
      val lvSbm = GraphCommunity.louvain GraphCommunity.defaultCommunity svw
      val ldSbm = GraphCommunity.leiden GraphCommunity.defaultLeiden svw
      val lpaSbm = GraphCommunity.labelPropagation {maxIter = 40, seed = 0w9, weighted = false} svw

      (* Check Leiden connectivity across 15 random sparse graphs *)
      fun checkLeidenRandom (0, _) = true
        | checkLeidenRandom (t, g0) =
            let
              val (n, g1) = Random.int (8, 30) g0
              val (m, g2) = Random.int (n, 3 * n) g1
              fun mkE (0, g, acc) = (acc, g)
                | mkE (r, g, acc) =
                    let val (u, ga) = Random.int (0, n - 1) g
                        val (v, gb) = Random.int (0, n - 1) ga
                    in mkE (r - 1, gb, (u, v) :: acc) end
              val (es, g3) = mkE (m, g2, [])
              val csr = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = n, edges = es}
              val r = GraphCommunity.leiden GraphCommunity.defaultLeiden (GraphCsr.fullView csr)
            in
              verifyAllCommunitiesConnected (GraphCsr.fullView csr, r)
              andalso checkLeidenRandom (t - 1, g3)
            end
    in
      check ("Louvain achieves strong modularity (> 0.40) on Karate Club",
        #modularity lv > 0.40 andalso GraphHierarchy.nodeCount (#hierarchy lv) = 34);
      check ("Leiden achieves strong modularity (> 0.40) and strictly connected communities on Karate Club",
        #modularity ld > 0.40 andalso verifyAllCommunitiesConnected (kvw, ld));
      check ("LPA produces valid partition on Karate Club",
        #count lpa >= 2 andalso #modularity lpa > 0.25);
      check ("Louvain, Leiden, LPA recover 3-block SBM with high NMI/ARI",
        GraphCommunity.nmi (#communityOf lvSbm, truth) > 0.90 andalso
        GraphCommunity.ari (#communityOf lvSbm, truth) > 0.90 andalso
        GraphCommunity.nmi (#communityOf ldSbm, truth) > 0.90 andalso
        GraphCommunity.ari (#communityOf ldSbm, truth) > 0.90 andalso
        GraphCommunity.nmi (#communityOf lpaSbm, truth) > 0.80);
      check ("Leiden guarantees strictly connected communities on 15 random graphs",
        checkLeidenRandom (15, Random.fromSeed 0w314))
    end

  fun testGirvanNewman () =
    let
      (* Two K4 cliques joined by 1 bridge edge (3, 4) *)
      val twoCliques = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 8,
        edges = [
          (0,1),(0,2),(0,3),(1,2),(1,3),(2,3),
          (4,5),(4,6),(4,7),(5,6),(5,7),(6,7),
          (3,4)
        ]
      }
      val tvw = GraphCsr.fullView twoCliques
      val truth2 = Vector.fromList [0, 0, 0, 0, 1, 1, 1, 1]
      val gn = GraphCommunity.girvanNewman {k = SOME 2, weighted = false} tvw
    in
      check ("girvanNewman k=2 cuts bridge and builds valid dendrogram",
        Real.== (GraphCommunity.ari (#communityOf (#best gn), truth2), 1.0) andalso
        GraphHierarchy.nodeCount (#dendrogram gn) = 8 andalso
        length (#levels gn) >= 2)
    end

  fun testCohesionTrianglesKCoreKTruss () =
    let
      (* K4 (0..3) + K3 (3,4,5) + leaf (5,6) *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 7,
        edges = [(0,1),(0,2),(0,3),(1,2),(1,3),(2,3),(3,4),(4,5),(3,5),(5,6)]
      }
      val vw = GraphCsr.fullView g
      val kc = GraphCommunity.kCore vw
      val kt = GraphCommunity.kTruss vw
      val tri = GraphCommunity.triangles vw
      val cc = GraphCommunity.clusteringCoeff vw

      (* Naive O(n^3) triangle counter for differential check on 15 random multigraphs *)
      fun naiveTri (gvw : GraphCsr.view) : int * int vector =
        let
          val n = GraphCsr.viewNodeCount gvw
          val adj = Array.array (n * n, false)
          val m = GraphCsr.viewEdgeCount gvw
          val () =
            let fun scan e = if e >= m then () else
                  (if GraphCsr.viewHasEdge (gvw, e) then
                     let val (u, v) = GraphCsr.viewEdgeEndpoints (gvw, e)
                     in
                       if u <> v then
                         (Array.update (adj, u * n + v, true);
                          Array.update (adj, v * n + u, true))
                       else ()
                     end
                   else (); scan (e + 1))
            in scan 0 end
          val per = Array.array (n, 0)
          val tot = ref 0
          fun lpI i = if i >= n then () else
            (let fun lpJ j = if j >= n then () else
               (if Array.sub (adj, i * n + j) then
                  let fun lpK k = if k >= n then () else
                        (if Array.sub (adj, i * n + k) andalso Array.sub (adj, j * n + k) then
                           (tot := !tot + 1;
                            Array.update (per, i, Array.sub (per, i) + 1);
                            Array.update (per, j, Array.sub (per, j) + 1);
                            Array.update (per, k, Array.sub (per, k) + 1))
                         else (); lpK (k + 1))
                  in lpK (j + 1) end
                else (); lpJ (j + 1))
             in lpJ (i + 1) end; lpI (i + 1))
          val () = lpI 0
        in
          (!tot, Array.vector per)
        end

      fun diffTri (0, _) = true
        | diffTri (k, g0) =
            let
              val (n, g1) = Random.int (4, 14) g0
              val (m, g2) = Random.int (4, 40) g1
              fun mkE (0, g, acc) = (acc, g)
                | mkE (r, g, acc) =
                    let val (u, ga) = Random.int (0, n - 1) g
                        val (v, gb) = Random.int (0, n - 1) ga
                    in mkE (r - 1, gb, (u, v) :: acc) end
              val (es, g3) = mkE (m, g2, [])
              val csr = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Mixed, nodeCount = n, edges = es}
              val v = GraphCsr.fullView csr
              val r = GraphCommunity.triangles v
              val (nt, np) = naiveTri v
            in
              #total r = nt andalso #perNode r = np andalso diffTri (k - 1, g3)
            end

      val star = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0,1),(0,2),(0,3),(0,4)]
      }
      val dgRec = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 0), (1, 2)]
      }
      val rcG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = [(0,1),(1,2),(2,0),(0,3),(1,3),(2,3),(3,4)]
      }
    in
      check ("kCore exact on K4 + K3 + tail",
        #maxCore kc = 3 andalso Vector.sub (#coreness kc, 0) = 3 andalso
        Vector.sub (#coreness kc, 4) = 2 andalso Vector.sub (#coreness kc, 6) = 1);
      check ("kTruss exact on K4 + K3 + tail",
        #maxTruss kt = 4 andalso Vector.sub (#edgeTruss kt, 0) = 4 andalso
        Vector.sub (#edgeTruss kt, 6) = 3 andalso Vector.sub (#edgeTruss kt, 9) = 2 andalso
        Vector.sub (#nodeTruss kt, 6) = 2);
      check ("Chiba-Nishizeki triangles & clusteringCoeff exact",
        #total tri = 5 andalso Vector.sub (#perNode tri, 3) = 4 andalso
        approx (1.0e~12, Vector.sub (#localCoeff cc, 0), 1.0) andalso
        approx (1.0e~12, Vector.sub (#localCoeff cc, 4), 1.0));
      check ("triangles match naive O(n^3) on 15 random multigraphs with loops",
        diffTri (15, Random.fromSeed 0w888));
      check ("assortativity disassortative on star",
        GraphCommunity.assortativity {weighted = false} (GraphCsr.fullView star) < ~0.5);
      check ("reciprocity exact 2/3 on 3-edge directed fixture",
        approx (1.0e~12, GraphCommunity.reciprocity (GraphCsr.fullView dgRec), 2.0 / 3.0));
      check ("richClub computes phi(k) cleanly",
        case GraphCommunity.richClub (GraphCsr.fullView rcG) of
          (1, phi1) :: _ => approx (1.0e~12, phi1, 1.0)
        | _ => false)
    end

  fun testQualityMetricsAndLinkPrediction () =
    let
      val a = Vector.fromList [0, 0, 1, 1, 2, 2, ~1]
      val b = Vector.fromList [5, 5, 3, 3, 9, 9, ~1]
      val c = Vector.fromList [0, 1, 0, 1, 0, 1, ~1]

      (* Triangle + pendant graph for link prediction: 0-1, 0-2, 1-2, 2-3 *)
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (1, 2), (2, 3)]
      }
      val vw = GraphCsr.fullView g
      val cn = GraphCommunity.linkPrediction GraphCommunity.CommonNeighbors (vw, [(1, 3), (0, 3)])
      val jc = GraphCommunity.linkPrediction GraphCommunity.Jaccard (vw, [(1, 3)])
      val aa = GraphCommunity.linkPrediction GraphCommunity.AdamicAdar (vw, [(1, 3)])
      val ra = GraphCommunity.linkPrediction GraphCommunity.ResourceAllocation (vw, [(1, 3)])
      val pa = GraphCommunity.linkPrediction GraphCommunity.PreferentialAttachment (vw, [(1, 3)])
      val sr = GraphCommunity.linkPrediction
        (GraphCommunity.SimRank {decay = 0.8, maxIter = 30, tol = 1.0e~10})
        (vw, [(0, 0), (0, 1), (1, 0), (1, 3), (0, 3)])

      (* Large graph n=600 (> 512) exercises Monte Carlo SimRank path *)
      val bigSimG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 600,
        edges = List.tabulate (600, fn i => (i, (i + 1) mod 600)) @ [(0, 2), (1, 3)]
      }
      val srBig = GraphCommunity.linkPrediction
        (GraphCommunity.SimRank {decay = 0.8, maxIter = 10, tol = 1.0e~6})
        (GraphCsr.fullView bigSimG, [(0, 0), (0, 2), (0, 300)])
    in
      check ("NMI and ARI are 1.0 on relabeled partitions and ignore ~1",
        approx (1.0e~12, GraphCommunity.nmi (a, b), 1.0) andalso
        approx (1.0e~12, GraphCommunity.ari (a, b), 1.0) andalso
        GraphCommunity.nmi (a, c) < 0.1 andalso
        GraphCommunity.ari (a, c) < 0.1);
      check ("CommonNeighbors, Jaccard, AdamicAdar, ResourceAllocation, PreferentialAttachment exact",
        approx (1.0e~12, hd cn, 1.0) andalso
        approx (1.0e~12, hd jc, 0.5) andalso
        approx (1.0e~12, hd aa, 1.0 / Math.ln 3.0) andalso
        approx (1.0e~12, hd ra, 1.0 / 3.0) andalso
        approx (1.0e~12, hd pa, 2.0));
      check ("SimRank symmetry, self=1.0, and positive structural score (small & large n>512)",
        approx (1.0e~12, List.nth (sr, 0), 1.0) andalso
        approx (1.0e~12, List.nth (sr, 1), List.nth (sr, 2)) andalso
        approx (1.0e~12, List.nth (sr, 3), List.nth (sr, 4)) andalso
        List.nth (sr, 1) > 0.0 andalso
        List.nth (sr, 3) > 0.0 andalso
        approx (1.0e~12, List.nth (srBig, 0), 1.0) andalso
        List.nth (srBig, 1) > List.nth (srBig, 2))
    end

  fun testAuditRegressions () =
    let
      (* 1. Modularity with self-loop (NetworkX oracle: 4/9) and huge arbitrary community IDs *)
      val gLoop = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (0, 0), (2, 3)]
      }
      val qLoop = GraphCommunity.modularity {resolution = 1.0, weighted = false}
        (GraphCsr.fullView gLoop, Vector.fromList [0, 0, 1, 1])
      val qHugeIds = GraphCommunity.modularity {resolution = 1.0, weighted = false}
        (GraphCsr.fullView gLoop, Vector.fromList [1000000000, 1000000000, 2000000000, 2000000000])

      (* Directed modularity (NetworkX oracle: 0.32) *)
      val gDir = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 4,
        edges = [(0, 1), (1, 0), (2, 3), (3, 2), (1, 2)]
      }
      val qDir = GraphCommunity.modularity {resolution = 1.0, weighted = false}
        (GraphCsr.fullView gDir, Vector.fromList [0, 0, 1, 1])

      (* 2. Tiny positive edge weights (1e-14) in Louvain, Leiden, and LPA *)
      val tinyTwoCliques = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 6,
        edges = [
          {src = 0, dst = 1, weight = 1.0e~14, directed = false},
          {src = 1, dst = 2, weight = 1.0e~14, directed = false},
          {src = 0, dst = 2, weight = 1.0e~14, directed = false},
          {src = 3, dst = 4, weight = 1.0e~14, directed = false},
          {src = 4, dst = 5, weight = 1.0e~14, directed = false},
          {src = 3, dst = 5, weight = 1.0e~14, directed = false},
          {src = 2, dst = 3, weight = 1.0e~15, directed = false}
        ]
      }
      val tvw = GraphCsr.fullView tinyTwoCliques
      val lvTiny = GraphCommunity.louvain GraphCommunity.defaultCommunity tvw
      val ldTiny = GraphCommunity.leiden GraphCommunity.defaultLeiden tvw
      val lpaTiny = GraphCommunity.labelPropagation {maxIter = 30, seed = 0w3, weighted = true} tvw
      val truthTiny = Vector.fromList [0, 0, 0, 1, 1, 1]

      (* 3. Leiden maxIter = 0 does not move vertices *)
      val ldZero = GraphCommunity.leiden {
        resolution = 1.0, theta = 0.01, maxLevels = 4, maxIter = 0, seed = 0w1, weighted = false
      } tvw

      (* 4. Assortativity on regular graph with large weights (1e8) returns exact 0.0 *)
      val bigReg = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0e8, directed = false},
          {src = 1, dst = 2, weight = 1.0e8, directed = false},
          {src = 2, dst = 3, weight = 1.0e8, directed = false},
          {src = 3, dst = 0, weight = 1.0e8, directed = false}
        ]
      }
      val rBigReg = GraphCommunity.assortativity {weighted = true} (GraphCsr.fullView bigReg)

      (* 5. Exact IntInf ARI on large constant / singleton partitions *)
      val const2kA = Vector.tabulate (2000, fn _ => 7)
      val const2kB = Vector.tabulate (2000, fn _ => 42)
      val sing2k = Vector.tabulate (2000, fn i => i)

      (* 6. Large-n (> 512) Monte Carlo SimRank strict symmetry S(u, v) = S(v, u) *)
      val bigSimG = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 520,
        edges = List.tabulate (520, fn i => (i, (i + 1) mod 520)) @ [(0, 2), (1, 3)]
      }
      val srSym = GraphCommunity.linkPrediction
        (GraphCommunity.SimRank {decay = 0.8, maxIter = 10, tol = 1.0e~6})
        (GraphCsr.fullView bigSimG, [(0, 2), (2, 0), (1, 5), (5, 1)])
    in
      check ("modularity with self-loop matches NetworkX 4/9 and handles huge community IDs",
        approx (1.0e~12, qLoop, 4.0 / 9.0) andalso approx (1.0e~12, qHugeIds, 4.0 / 9.0));
      check ("directed modularity matches NetworkX 0.32",
        approx (1.0e~12, qDir, 0.32));
      check ("Louvain, Leiden, and LPA are scale-invariant on 1e-14 weights",
        Real.== (GraphCommunity.ari (#communityOf lvTiny, truthTiny), 1.0)
        andalso Real.== (GraphCommunity.ari (#communityOf ldTiny, truthTiny), 1.0)
        andalso Real.== (GraphCommunity.ari (#communityOf lpaTiny, truthTiny), 1.0));
      check ("Leiden maxIter = 0 keeps singleton communities",
        #count ldZero = 6);
      check ("assortativity on large-weight regular graph returns exact 0.0",
        Real.== (rBigReg, 0.0));
      check ("exact ARI handles 2000-node constant and singleton partitions",
        Real.== (GraphCommunity.ari (const2kA, const2kB), 1.0)
        andalso Real.== (GraphCommunity.ari (sing2k, sing2k), 1.0)
        andalso Real.== (GraphCommunity.ari (const2kA, sing2k), 0.0));
      check ("large-n (>512) SimRank is strictly symmetric S(u,v) = S(v,u)",
        Real.== (List.nth (srSym, 0), List.nth (srSym, 1))
        andalso Real.== (List.nth (srSym, 2), List.nth (srSym, 3)))
    end

  val tests =
    Test.describe "graph/community"
      [Test.it "louvain-leiden-lpa-karate-sbm" testLouvainLeidenLpaKarateAndSbm,
       Test.it "girvan-newman" testGirvanNewman,
       Test.it "cohesion-triangles-kcore-ktruss" testCohesionTrianglesKCoreKTruss,
       Test.it "metrics-and-link-prediction" testQualityMetricsAndLinkPrediction,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphCommunityTestsMain =
  Main (struct val name = "graph/community" val tests = GraphCommunityTests.tests end)
val () = GraphCommunityTestsMain.main ()
