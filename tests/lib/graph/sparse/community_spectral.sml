(* libraries: test/unit graph graph/sparse sparse tensor collections random *)
(* Unit tests for `GraphSparse` matrix bridges and `GraphCommunitySpectral`
   Lanczos spectral clustering (`spectralBipartition`, `spectralKWay`). *)
structure GraphSparseCommunityTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    if Real.== (a, b) then true
    else Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun testGraphSparseBridges () =
    let
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = false},
          {src = 1, dst = 2, weight = 1.0, directed = false},
          {src = 2, dst = 3, weight = 3.0, directed = false},
          {src = 3, dst = 0, weight = 1.0, directed = false}
        ]
      }
      val vw = GraphCsr.fullView g
      val adj = GraphSparse.adjacencyMatrix {weighted = true, transpose = false} vw
      val lap = GraphSparse.laplacian {normalized = false, weighted = true} vw
      val lNorm = GraphSparse.normalizedLaplacian {weighted = true} vw
      val lRw = GraphSparse.randomWalkLaplacian {weighted = true} vw
      val inc = GraphSparse.incidenceMatrix {weighted = true} vw
      val trans = GraphSparse.transitionMatrix {weighted = true} vw
      val bbt = SparseMat.matMul (inc, SparseMat.transpose inc)
      val lapDiff = SparseMat.normFro (SparseMat.subMat (bbt, lap))
      val rt = GraphSparse.fromSparseAdjacency {direction = GraphCsr.Undirected, tol = 1.0e~12} adj
      val rowSums =
        let
          val x = Tensor.ones TensorDtype.f64 [4]
          val y = SparseMat.matVec (trans, x)
          val v = Tensor.toVector y
        in
          Vector.foldl (fn (s, ok) => ok andalso approx (1.0e~12, s, 1.0)) true v
        end
    in
      check ("GraphSparse.laplacian equals B * B^T from incidenceMatrix",
        lapDiff < 1.0e~12);
      check ("GraphSparse.normalizedLaplacian is symmetric",
        SparseMat.isSymmetric {tol = 1.0e~12} lNorm);
      check ("GraphSparse.randomWalkLaplacian has zero row sums",
        let
          val y = Tensor.toVector (SparseMat.matVec (lRw, Tensor.ones TensorDtype.f64 [4]))
        in
          Vector.foldl (fn (s, ok) => ok andalso approx (1.0e~12, s, 0.0)) true y
        end);
      check ("GraphSparse.transitionMatrix is row-stochastic", rowSums);
      check ("GraphSparse.fromSparseAdjacency round-trips edge count",
        GraphCsr.nodeCount rt = 4 andalso GraphCsr.edgeCount rt = 4)
    end

  fun testSpectralClustering () =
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
      val sp2 = GraphCommunitySpectral.spectralBipartition {
        normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false
      } tvw

      (* Filtered-node view exercises materialize path inside GraphCommunitySpectral *)
      val filtVw = GraphCsr.filterNodes (fn u => u <> 7) tvw
      val spFilt = GraphCommunitySpectral.spectralBipartition {
        normalized = false, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false
      } filtVw

      (* Larger > 64 node graph testing Thick-Restart Lanczos path in SparseEigen.eigsh *)
      val (sbm80, truth80) = makeSbm (0w999, 2, 40, 0.55, 0.02)
      val sp80 = GraphCommunitySpectral.spectralBipartition {
        normalized = true, tol = 1.0e~9, maxIter = 800, seed = 0w7, weighted = false
      } (GraphCsr.fullView sbm80)

      val (sbm90, truth90) = makeSbm (0w555, 3, 30, 0.65, 0.015)
      val sp90 = GraphCommunitySpectral.spectralKWay {
        k = 3, normalized = true, tol = 1.0e~9, maxIter = 800, seed = 0w3, weighted = false
      } (GraphCsr.fullView sbm90)
    in
      check ("spectralBipartition cuts single bridge between two K4 cliques",
        Real.== (GraphCommunity.ari (#communityOf sp2, truth2), 1.0));
      check ("spectralBipartition handles filtered views cleanly",
        #count spFilt = 2 andalso Vector.sub (#communityOf spFilt, 7) = ~1);
      check ("spectralBipartition separates 80-node 2-block SBM via Lanczos",
        GraphCommunity.ari (#communityOf sp80, truth80) > 0.90);
      check ("spectralKWay separates 90-node 3-block SBM via Lanczos + k-means++",
        GraphCommunity.ari (#communityOf sp90, truth90) > 0.90)
    end

  fun expectGraphError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError _ => true

  fun allFiniteSparse (m : SparseMat.f64) : bool =
    RealVector.foldl (fn (x, ok) => ok andalso Real.isFinite x) true (SparseMat.valuesReal m)

  fun testGraphSparseEdgeCases () =
    let
      (* Empty graph n = 0 *)
      val gEmpty = GraphCsr.empty GraphCsr.Undirected
      val vwEmpty = GraphCsr.fullView gEmpty
      val adjEmpty = GraphSparse.adjacencyMatrix {weighted = true, transpose = false} vwEmpty
      val lapEmpty = GraphSparse.laplacian {normalized = true, weighted = true} vwEmpty
      val trEmpty = GraphSparse.transitionMatrix {weighted = true} vwEmpty

      (* Isolated vertices + self-loop + parallel edges *)
      val gMix = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.5, directed = false},
          {src = 0, dst = 1, weight = 2.5, directed = false}, (* parallel: sum = 4.0 *)
          {src = 0, dst = 0, weight = 3.0, directed = false}, (* self-loop on 0 *)
          {src = 2, dst = 2, weight = 5.0, directed = false}  (* isolated self-loop on 2; vertex 3 isolated *)
        ]
      }
      val vwMix = GraphCsr.fullView gMix
      val adjMix = GraphSparse.adjacencyMatrix {weighted = true, transpose = false} vwMix
      val lapMix = GraphSparse.laplacian {normalized = false, weighted = true} vwMix
      val nlapMix = GraphSparse.normalizedLaplacian {weighted = true} vwMix
      val rwMix = GraphSparse.randomWalkLaplacian {weighted = true} vwMix
      val trMix = GraphSparse.transitionMatrix {weighted = true} vwMix

      (* Directed path with sink vertex 2: 0 -> 1 (w=2), 1 -> 2 (w=3) *)
      val gDir = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 1, dst = 2, weight = 3.0, directed = true}
        ]
      }
      val vwDir = GraphCsr.fullView gDir
      val nlapDir = GraphSparse.normalizedLaplacian {weighted = true} vwDir
      val rwDir = GraphSparse.randomWalkLaplacian {weighted = true} vwDir
      val adjDir = GraphSparse.adjacencyMatrix {weighted = true, transpose = false} vwDir
      val adjDirT = GraphSparse.adjacencyMatrix {weighted = true, transpose = true} vwDir
      val transDiff = SparseMat.normFro (SparseMat.subMat (SparseMat.transpose adjDir, adjDirT))

      (* Extreme weight scales (huge 1e250 and subnormal 1e-315) *)
      val gHuge = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        edges = [
          {src = 0, dst = 1, weight = 1.0e250, directed = false},
          {src = 0, dst = 1, weight = 3.0e250, directed = false}
        ]
      }
      val gSub = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        edges = [{src = 0, dst = 1, weight = 1.0e~315, directed = false}]
      }
      val nlapHuge = GraphSparse.normalizedLaplacian {weighted = true} (GraphCsr.fullView gHuge)
      val trHuge = GraphSparse.transitionMatrix {weighted = true} (GraphCsr.fullView gHuge)
      val nlapSub = GraphSparse.normalizedLaplacian {weighted = true} (GraphCsr.fullView gSub)
      val rwSub = GraphSparse.randomWalkLaplacian {weighted = true} (GraphCsr.fullView gSub)

      (* Negative weights rejected by Laplacians/incidence/transition, accepted by adjacency *)
      val gNeg = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        edges = [{src = 0, dst = 1, weight = ~1.0, directed = false}]
      }
      val vwNeg = GraphCsr.fullView gNeg
      val adjNeg = GraphSparse.adjacencyMatrix {weighted = true, transpose = false} vwNeg
      val nonSq = SparseMat.empty TensorDtype.f64 (2, 3)
    in
      check ("GraphSparse handles empty graph (n = 0)",
        SparseMat.rows adjEmpty = 0 andalso SparseMat.cols adjEmpty = 0
        andalso SparseMat.rows lapEmpty = 0 andalso SparseMat.rows trEmpty = 0);
      check ("GraphSparse handles isolated vertices, self-loops, and parallel edge summation",
        allFiniteSparse adjMix andalso allFiniteSparse lapMix andalso allFiniteSparse nlapMix
        andalso allFiniteSparse rwMix andalso allFiniteSparse trMix
        andalso approx (1.0e~12, SparseMat.sub (adjMix, 0, 1), 4.0)
        andalso approx (1.0e~12, SparseMat.sub (adjMix, 0, 0), 3.0)
        andalso approx (1.0e~12, SparseMat.sub (lapMix, 0, 0), 4.0)
        andalso approx (1.0e~12, SparseMat.sub (lapMix, 0, 1), ~4.0)
        andalso approx (1.0e~12, SparseMat.sub (lapMix, 2, 2), 0.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapMix, 0, 0), 1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapMix, 0, 1), ~1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapMix, 2, 2), 0.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapMix, 3, 3), 0.0)
        andalso approx (1.0e~12, SparseMat.sub (trMix, 0, 0), 3.0 / 7.0)
        andalso approx (1.0e~12, SparseMat.sub (trMix, 0, 1), 4.0 / 7.0)
        andalso approx (1.0e~12, SparseMat.sub (trMix, 2, 2), 1.0)
        andalso approx (1.0e~12, SparseMat.sub (trMix, 3, 3), 0.0));
      check ("GraphSparse directed normalizedLaplacian preserves sink edge & transpose matches",
        allFiniteSparse nlapDir andalso allFiniteSparse rwDir
        andalso approx (1.0e~12, SparseMat.sub (nlapDir, 0, 0), 1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapDir, 0, 1), ~1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapDir, 1, 2), ~1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapDir, 2, 2), 0.0)
        andalso approx (1.0e~12, SparseMat.sub (rwDir, 1, 2), ~1.0)
        andalso transDiff < 1.0e~12);
      check ("GraphSparse scale-invariant operators handle 1e250 and subnormal 1e-315 weights",
        allFiniteSparse nlapHuge andalso allFiniteSparse trHuge
        andalso allFiniteSparse nlapSub andalso allFiniteSparse rwSub
        andalso approx (1.0e~12, SparseMat.sub (nlapHuge, 0, 1), ~1.0)
        andalso approx (1.0e~12, SparseMat.sub (trHuge, 0, 1), 1.0)
        andalso approx (1.0e~12, SparseMat.sub (nlapSub, 0, 1), ~1.0)
        andalso approx (1.0e~12, SparseMat.sub (rwSub, 0, 1), ~1.0));
      check ("GraphSparse validates negative weights, non-square matrices, and negative tol",
        approx (1.0e~12, SparseMat.sub (adjNeg, 0, 1), ~1.0)
        andalso expectGraphError (fn () => GraphSparse.laplacian {normalized = false, weighted = true} vwNeg)
        andalso expectGraphError (fn () => GraphSparse.normalizedLaplacian {weighted = true} vwNeg)
        andalso expectGraphError (fn () => GraphSparse.randomWalkLaplacian {weighted = true} vwNeg)
        andalso expectGraphError (fn () => GraphSparse.incidenceMatrix {weighted = true} vwNeg)
        andalso expectGraphError (fn () => GraphSparse.transitionMatrix {weighted = true} vwNeg)
        andalso expectGraphError (fn () => GraphSparse.fromSparseAdjacency {direction = GraphCsr.Undirected, tol = 0.0} nonSq)
        andalso expectGraphError (fn () => GraphSparse.fromSparseAdjacency {direction = GraphCsr.Undirected, tol = ~1.0} adjNeg))
    end

  fun testSpectralEdgeCases () =
    let
      val baseOpts = {normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false}
      val g0 = GraphCsr.empty GraphCsr.Undirected
      val g1 = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 1, edges = []}
      val g2 = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 2, edges = [(0, 1)]}
      val gIso = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = []}

      val r0 = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView g0)
      val r1 = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView g1)
      val r2 = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView g2)
      val rIso = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView gIso)

      (* Disconnected 2-component graph (two K4 cliques, NO bridge): must separate cleanly *)
      val disc2 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 8,
        edges = [
          (0,1),(0,2),(0,3),(1,2),(1,3),(2,3),
          (4,5),(4,6),(4,7),(5,6),(5,7),(6,7)
        ]
      }
      val truthDisc2 = Vector.fromList [0, 0, 0, 0, 1, 1, 1, 1]
      val spDiscNorm = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView disc2)
      val spDiscUnnorm = GraphCommunitySpectral.spectralBipartition {
        normalized = false, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false
      } (GraphCsr.fullView disc2)

      (* Two K4 cliques + 1 isolated vertex 8 *)
      val withIso = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 9,
        edges = [
          (0,1),(0,2),(0,3),(1,2),(1,3),(2,3),
          (4,5),(4,6),(4,7),(5,6),(5,7),(6,7),
          (3,4)
        ]
      }
      val spWithIso = GraphCommunitySpectral.spectralBipartition baseOpts (GraphCsr.fullView withIso)

      (* 3 disconnected triangles for spectralKWay *)
      val disc3 = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 9,
        edges = [(0,1),(1,2),(0,2), (3,4),(4,5),(3,5), (6,7),(7,8),(6,8)]
      }
      val truthDisc3 = Vector.fromList [0, 0, 0, 1, 1, 1, 2, 2, 2]
      val k3Res = GraphCommunitySpectral.spectralKWay {
        k = 3, normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false
      } (GraphCsr.fullView disc3)
      val kBig = GraphCommunitySpectral.spectralKWay {
        k = 20, normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false
      } (GraphCsr.fullView g2)
    in
      check ("spectralBipartition handles n = 0, 1, 2, and all-isolated graphs",
        #count r0 = 0
        andalso #count r1 = 1
        andalso #count r2 = 2
        andalso #count rIso = 2
        andalso Real.isFinite (#modularity rIso));
      check ("spectralBipartition separates disconnected 2-component graph cleanly (norm & unnorm)",
        Real.== (GraphCommunity.ari (#communityOf spDiscNorm, truthDisc2), 1.0)
        andalso Real.== (GraphCommunity.ari (#communityOf spDiscUnnorm, truthDisc2), 1.0));
      check ("spectralBipartition handles graph with isolated vertex without NaN",
        #count spWithIso = 2 andalso Real.isFinite (#modularity spWithIso));
      check ("spectralKWay separates 3 disconnected cliques & handles k >= n and invalid args",
        Real.== (GraphCommunity.ari (#communityOf k3Res, truthDisc3), 1.0)
        andalso #count kBig = 2
        andalso expectGraphError (fn () => GraphCommunitySpectral.spectralKWay {
          k = 0, normalized = true, tol = 1.0e~10, maxIter = 100, seed = 0w1, weighted = false
        } (GraphCsr.fullView g2))
        andalso expectGraphError (fn () => GraphCommunitySpectral.spectralBipartition {
          normalized = true, tol = 0.0, maxIter = 100, seed = 0w1, weighted = false
        } (GraphCsr.fullView g2)))
    end

  val tests =
    Test.describe "graph/sparse/community_spectral"
      [Test.it "graph-sparse-bridges" testGraphSparseBridges,
       Test.it "graph-sparse-edge-cases" testGraphSparseEdgeCases,
       Test.it "spectral-clustering" testSpectralClustering,
       Test.it "spectral-edge-cases" testSpectralEdgeCases]
end

structure GraphSparseCommunityTestsMain =
  Main (struct val name = "graph/sparse/community_spectral" val tests = GraphSparseCommunityTests.tests end)
val () = GraphSparseCommunityTestsMain.main ()
