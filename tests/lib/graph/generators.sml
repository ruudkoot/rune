(* libraries: test/unit graph collections random *)
(* Unit, structural-invariant, reproducibility, and huge-network scale tests
   for GraphGen: classic topologies, trees/DAGs/SP/planar, and random network models. *)
structure GraphGenTests =
struct
  val check = Expect.that

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun csrEqual (a : GraphCsr.t, b : GraphCsr.t) : bool =
    GraphCsr.nodeCount a = GraphCsr.nodeCount b
    andalso GraphCsr.edgeCount a = GraphCsr.edgeCount b
    andalso GraphCsr.outPtr a = GraphCsr.outPtr b
    andalso GraphCsr.outDst a = GraphCsr.outDst b

  fun allDegreesEqual (g : GraphCsr.t, deg : int) : bool =
    let
      val n = GraphCsr.nodeCount g
      fun lp u = if u >= n then true else GraphCsr.outDegree (g, u) = deg andalso lp (u + 1)
    in lp 0 end

  fun testClassicGenerators () =
    let
      val k5 = GraphGen.complete (GraphCsr.Undirected, 5)
      val k5d = GraphGen.complete (GraphCsr.Directed, 5)
      val c6 = GraphGen.cycle (GraphCsr.Undirected, 6)
      val p5 = GraphGen.path (GraphCsr.Undirected, 5)
      val w6 = GraphGen.wheel (GraphCsr.Undirected, 6)
      val s5 = GraphGen.star (GraphCsr.Undirected, 5)
      val k34 = GraphGen.completeBipartite (GraphCsr.Undirected, 3, 4)
      val g34 = GraphGen.grid (GraphCsr.Undirected, {rows = 3, cols = 4})
      val t44 = GraphGen.torus (GraphCsr.Undirected, {rows = 4, cols = 4})
      val q4 = GraphGen.hypercube (GraphCsr.Undirected, 4)
      val pet = GraphGen.petersen GraphCsr.Undirected
      val tet = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Tetrahedron)
      val cube = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Cube)
      val oct = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Octahedron)
      val dod = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Dodecahedron)
      val ico = GraphGen.platonic (GraphCsr.Undirected, GraphGen.Icosahedron)
    in
      check ("K5 undir 5V/10E 4-regular",
        GraphCsr.nodeCount k5 = 5 andalso GraphCsr.edgeCount k5 = 10 andalso allDegreesEqual (k5, 4));
      check ("K5 dir 5V/20E", GraphCsr.nodeCount k5d = 5 andalso GraphCsr.edgeCount k5d = 20);
      check ("C6 6V/6E 2-regular", GraphCsr.edgeCount c6 = 6 andalso allDegreesEqual (c6, 2));
      check ("P5 5V/4E", GraphCsr.edgeCount p5 = 4 andalso GraphCsr.outDegree (p5, 0) = 1);
      check ("W6 6V/10E", GraphCsr.nodeCount w6 = 6 andalso GraphCsr.edgeCount w6 = 10 andalso GraphCsr.outDegree (w6, 0) = 5);
      check ("Star5 5V/4E", GraphCsr.edgeCount s5 = 4 andalso GraphCsr.outDegree (s5, 0) = 4);
      check ("K3,4 7V/12E", GraphCsr.nodeCount k34 = 7 andalso GraphCsr.edgeCount k34 = 12);
      check ("Grid 3x4 12V/17E", GraphCsr.nodeCount g34 = 12 andalso GraphCsr.edgeCount g34 = 17);
      check ("Torus 4x4 16V/32E 4-regular",
        GraphCsr.nodeCount t44 = 16 andalso GraphCsr.edgeCount t44 = 32 andalso allDegreesEqual (t44, 4));
      check ("Hypercube Q4 16V/32E 4-regular",
        GraphCsr.nodeCount q4 = 16 andalso GraphCsr.edgeCount q4 = 32 andalso allDegreesEqual (q4, 4));
      check ("Petersen 10V/15E 3-regular",
        GraphCsr.nodeCount pet = 10 andalso GraphCsr.edgeCount pet = 15 andalso allDegreesEqual (pet, 3));
      check ("Tetrahedron 4V/6E 3-regular",
        GraphCsr.nodeCount tet = 4 andalso GraphCsr.edgeCount tet = 6 andalso allDegreesEqual (tet, 3));
      check ("Cube 8V/12E 3-regular",
        GraphCsr.nodeCount cube = 8 andalso GraphCsr.edgeCount cube = 12 andalso allDegreesEqual (cube, 3));
      check ("Octahedron 6V/12E 4-regular",
        GraphCsr.nodeCount oct = 6 andalso GraphCsr.edgeCount oct = 12 andalso allDegreesEqual (oct, 4));
      check ("Dodecahedron 20V/30E 3-regular",
        GraphCsr.nodeCount dod = 20 andalso GraphCsr.edgeCount dod = 30 andalso allDegreesEqual (dod, 3));
      check ("Icosahedron 12V/30E 5-regular",
        GraphCsr.nodeCount ico = 12 andalso GraphCsr.edgeCount ico = 30 andalso allDegreesEqual (ico, 5));
      check ("Negative complete n rejected",
        raisesCode GraphError.InvalidArgument (fn () => GraphGen.complete (GraphCsr.Undirected, ~1)))
    end

  fun testTreeDagSpPlanar () =
    let
      val (tree, _) = GraphGen.randomTree (GraphCsr.Undirected, 40) (Random.fromSeed 0w11)
      val treeWcc = GraphTraverse.wcc (GraphCsr.fullView tree)

      val (dag, _) = GraphGen.randomDag {n = 35, edgeProb = 0.25, permute = true} (Random.fromSeed 0w12)
      val dagTopo = GraphTraverse.topoSort (GraphCsr.fullView dag)

      val (sp, _) = GraphGen.seriesParallel (GraphCsr.Undirected, 30) (Random.fromSeed 0w13)
      val spRes = GraphStruct.seriesParallel (GraphCsr.fullView sp)

      val (mp, _) = GraphGen.maximalPlanar (GraphCsr.Undirected, 25) (Random.fromSeed 0w14)
      val mpPlanar = GraphPlanar.testPlanarity (GraphCsr.fullView mp)
    in
      check ("randomTree 40V/39E connected",
        GraphCsr.nodeCount tree = 40 andalso GraphCsr.edgeCount tree = 39 andalso #count treeWcc = 1);
      check ("randomDag is acyclic",
        case dagTopo of GraphTraverse.TopoOrder ord => length ord = 35 | _ => false);
      check ("seriesParallel recognized as SeriesParallel",
        case spRes of GraphStruct.SeriesParallel _ => true | _ => false);
      check ("maximalPlanar 25V has 3*25 - 6 = 69 edges and is Planar",
        GraphCsr.edgeCount mp = 69 andalso
        (case mpPlanar of GraphPlanar.Planar _ => true | _ => false))
    end

  fun testRandomAndCommunityModels () =
    let
      val r0 = Random.fromSeed 0w100
      val (erP, r1) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Undirected, n = 100, p = 0.1, selfLoops = false} r0
      val (erPRepeat, _) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Undirected, n = 100, p = 0.1, selfLoops = false} r0
      val (erM, r2) = GraphGen.erdosRenyiGnm
        {direction = GraphCsr.Undirected, n = 40, m = 120, selfLoops = false} r1
      val (erMDense, r3) = GraphGen.erdosRenyiGnm
        {direction = GraphCsr.Undirected, n = 10, m = 40, selfLoops = false} r2
      val (ws, r4) = GraphGen.wattsStrogatz
        {direction = GraphCsr.Undirected, n = 50, k = 6, beta = 0.25} r3
      val (ba, r5) = GraphGen.barabasiAlbert
        {direction = GraphCsr.Undirected, n = 80, m = 3} r4

      val probs = Vector.fromList [
        Vector.fromList [0.75, 0.02, 0.02],
        Vector.fromList [0.02, 0.75, 0.02],
        Vector.fromList [0.02, 0.02, 0.75]
      ]
      val ({graph = sbmG, communities = sbmTruth}, r6) = GraphGen.sbmWithTruth
        {direction = GraphCsr.Undirected, sizes = [20, 20, 20], probs = probs} r5
      val louvSbm = GraphCommunity.louvain GraphCommunity.defaultCommunity (GraphCsr.fullView sbmG)
      val nmiSbm = GraphCommunity.nmi (sbmTruth, #communityOf louvSbm)

      val ({graph = lfrG, communities = lfrTruth}, r7) = GraphGen.lfrWithTruth
        {n = 60, tau1 = 2.4, tau2 = 1.5, mu = 0.1, avgDegree = 8.0,
         maxDegree = 16, minComm = 12, maxComm = 24} r6
      val louvLfr = GraphCommunity.louvain GraphCommunity.defaultCommunity (GraphCsr.fullView lfrG)
      val nmiLfr = GraphCommunity.nmi (lfrTruth, #communityOf louvLfr)

      val (cl, r8) = GraphGen.chungLu
        {direction = GraphCsr.Undirected, expectedDegrees = Vector.tabulate (100, fn i => if i < 10 then 20.0 else 4.0)} r7
      val (rg, r9) = GraphGen.rgg {n = 150, radius = 0.15, torus = true} r8
      val (hyp, r10) = GraphGen.hyperbolic {n = 100, avgDegree = 6.0, gamma = 2.5, temp = 0.1} r9
      val (rmat, _) = GraphGen.kroneckerRmat
        {direction = GraphCsr.Directed, log2Nodes = 8, edgeCount = 1000,
         a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true} r10
    in
      check ("G(n,p) deterministic from seed", csrEqual (erP, erPRepeat));
      check ("G(n,p) no self-loops and reasonable edge count",
        not (GraphCsr.hasSelfLoops erP) andalso GraphCsr.edgeCount erP > 200 andalso GraphCsr.edgeCount erP < 800);
      check ("G(n,m) sparse exact edge count 120 & simple",
        GraphCsr.edgeCount erM = 120 andalso not (GraphCsr.isMulti erM) andalso not (GraphCsr.hasSelfLoops erM));
      check ("G(n,m) dense exact edge count 40 & simple",
        GraphCsr.edgeCount erMDense = 40 andalso not (GraphCsr.isMulti erMDense));
      check ("Watts-Strogatz preserves edge count n*k/2 = 150",
        GraphCsr.edgeCount ws = 150 andalso not (GraphCsr.hasSelfLoops ws));
      check ("Barabasi-Albert has (n-m)*m = 231 edges",
        GraphCsr.edgeCount ba = 231 andalso not (GraphCsr.hasSelfLoops ba));
      check ("SBM recovers planted communities (NMI > 0.85)", nmiSbm > 0.85);
      check ("LFR recovers planted communities (NMI > 0.7)",
        GraphCsr.nodeCount lfrG = 60 andalso GraphCsr.edgeCount lfrG > 100 andalso nmiLfr > 0.7);
      check ("Chung-Lu produces expected graph",
        GraphCsr.nodeCount cl = 100 andalso GraphCsr.edgeCount cl > 100 andalso not (GraphCsr.hasSelfLoops cl));
      check ("RGG torus has expected edges", GraphCsr.nodeCount rg = 150 andalso GraphCsr.edgeCount rg > 300);
      check ("Hyperbolic graph generated", GraphCsr.nodeCount hyp = 100 andalso GraphCsr.edgeCount hyp > 100);
      check ("Kronecker R-MAT exact edge count 1000",
        GraphCsr.nodeCount rmat = 256 andalso GraphCsr.edgeCount rmat = 1000)
    end

  fun testHugeScale100kEdges () =
    let
      val r0 = Random.fromSeed 0w2026
      val (rmatHuge, r1) = GraphGen.kroneckerRmat
        {direction = GraphCsr.Directed, log2Nodes = 15, edgeCount = 120000,
         a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true} r0
      val (baHuge, r2) = GraphGen.barabasiAlbert
        {direction = GraphCsr.Undirected, n = 20000, m = 5} r1
      val (erHuge, _) = GraphGen.erdosRenyiGnp
        {direction = GraphCsr.Undirected, n = 20000, p = 0.0005, selfLoops = false} r2
    in
      check ("Kronecker R-MAT 32k nodes / 120k edges",
        GraphCsr.nodeCount rmatHuge = 32768 andalso GraphCsr.edgeCount rmatHuge = 120000);
      check ("Barabasi-Albert 20k nodes / ~100k edges",
        GraphCsr.nodeCount baHuge = 20000 andalso GraphCsr.edgeCount baHuge = 19995 * 5);
      check ("G(n,p) 20k nodes / ~100k edges",
        GraphCsr.nodeCount erHuge = 20000 andalso GraphCsr.edgeCount erHuge > 80000 andalso GraphCsr.edgeCount erHuge < 120000)
    end

  fun testGeneratorAuditRegressions () =
    let
      val r0 = Random.fromSeed 0w31415
      (* 1. rgg torus with radius = 0.4 must be simple (no wrapped duplicate cells) *)
      val (rgTorus4, r1) = GraphGen.rgg {n = 60, radius = 0.4, torus = true} r0

      (* 2. erdosRenyiGnp tiny p = 1e-20 on n = 10000 emits 0 edges without Overflow *)
      val (erTinyP, r2) = GraphGen.erdosRenyiGnp {
        direction = GraphCsr.Undirected, n = 10000, p = 1.0e~20, selfLoops = false
      } r1

      (* 3. hyperbolic with large gamma = 200.0 avoids exp overflow / NaN *)
      val (hypLargeGamma, r3) = GraphGen.hyperbolic {
        n = 50, avgDegree = 4.0, gamma = 200.0, temp = 0.1
      } r2

      (* 4. lfrWithTruth with avgDegree = 0.0 emits 0 edges *)
      val ({graph = lfrZero, communities = lfrZeroC}, r4) = GraphGen.lfrWithTruth {
        n = 20, tau1 = 2.5, tau2 = 1.5, mu = 0.2, avgDegree = 0.0,
        maxDegree = 10, minComm = 5, maxComm = 10
      } r3

      (* 5. lfrWithTruth with mu = 1.0 emits only inter-community edges *)
      val ({graph = lfrInter, communities = lfrInterC}, _) = GraphGen.lfrWithTruth {
        n = 40, tau1 = 2.5, tau2 = 1.5, mu = 1.0, avgDegree = 4.0,
        maxDegree = 10, minComm = 8, maxComm = 15
      } r4
      val allInterOk =
        let
          val m = GraphCsr.edgeCount lfrInter
          fun chk e =
            if e >= m then true
            else
              let val (u, v) = GraphCsr.edgeEndpoints (lfrInter, e)
              in
                Vector.sub (lfrInterC, u) <> Vector.sub (lfrInterC, v)
                andalso chk (e + 1)
              end
        in chk 0 end
    in
      check ("rgg torus radius=0.4 produces simple graph with no duplicate edges",
        GraphCsr.nodeCount rgTorus4 = 60
        andalso GraphCsr.edgeCount rgTorus4 > 0
        andalso not (GraphCsr.isMulti rgTorus4)
        andalso not (GraphCsr.hasSelfLoops rgTorus4));
      check ("erdosRenyiGnp p=1e-20 n=10000 emits 0 edges cleanly",
        GraphCsr.nodeCount erTinyP = 10000 andalso GraphCsr.edgeCount erTinyP = 0);
      check ("hyperbolic large gamma=200.0 succeeds cleanly",
        GraphCsr.nodeCount hypLargeGamma = 50
        andalso not (GraphCsr.isMulti hypLargeGamma)
        andalso not (GraphCsr.hasSelfLoops hypLargeGamma));
      check ("wattsStrogatz rejects n=0 with k=2",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphGen.wattsStrogatz {direction = GraphCsr.Undirected, n = 0, k = 2, beta = 0.2} r0));
      check ("lfrWithTruth avgDegree=0.0 emits 0 edges with valid communities",
        GraphCsr.nodeCount lfrZero = 20 andalso GraphCsr.edgeCount lfrZero = 0
        andalso Vector.length lfrZeroC = 20);
      check ("lfrWithTruth mu=1.0 emits strictly inter-community edges",
        GraphCsr.edgeCount lfrInter > 0 andalso allInterOk);
      check ("complete(10000) fails upfront with LimitExceeded",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphGen.complete (GraphCsr.Undirected, 10000)));
      check ("completeBipartite(5000,5000) fails upfront with LimitExceeded",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphGen.completeBipartite (GraphCsr.Undirected, 5000, 5000)));
      check ("grid(5000,5000) fails upfront with LimitExceeded",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphGen.grid (GraphCsr.Undirected, {rows = 5000, cols = 5000})));
      check ("hypercube(Directed,20) fails upfront with LimitExceeded",
        raisesCode GraphError.LimitExceeded (fn () =>
          GraphGen.hypercube (GraphCsr.Directed, 20)))
    end

  val tests =
    Test.describe "graph/generators"
      [Test.it "classic-generators" testClassicGenerators,
       Test.it "tree-dag-sp-planar" testTreeDagSpPlanar,
       Test.it "random-and-community-models" testRandomAndCommunityModels,
       Test.it "audit-regressions" testGeneratorAuditRegressions,
       Test.it "huge-scale-100k-edges" testHugeScale100kEdges]
end

structure GraphGenTestsMain =
  Main (struct val name = "graph/generators" val tests = GraphGenTests.tests end)
val () = GraphGenTestsMain.main ()
