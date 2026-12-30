(* libraries: test/unit graph collections random *)
(* Unit, invariant-oracle, and 16 MiB scale tests for GraphPlanar:
   Boyer-Myrvold O(V) planarity, verified DCEL embeddings, Kuratowski K5/K33
   witnesses, maximal planar subgraphs, and dual-shortest-path planarization. *)
structure GraphPlanarTests =
struct
  val check = Expect.that

  fun mkUndir (n : int, es : (int * int) list) : GraphCsr.view =
    GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
      direction = GraphCsr.Undirected,
      nodeCount = n,
      edges = es
    })

  fun mkDir (n : int, es : (int * int) list) : GraphCsr.view =
    GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {
      direction = GraphCsr.Directed,
      nodeCount = n,
      edges = es
    })

  fun kNEdges n =
    let
      fun loop (i, j, acc) =
        if i >= n then List.rev acc
        else if j >= n then loop (i + 1, i + 2, acc)
        else loop (i, j + 1, (i, j) :: acc)
    in
      loop (0, 1, [])
    end

  fun gridEdges (rows : int, cols : int) : (int * int) list =
    let
      fun idx (r, c) = r * cols + c
      fun loop (r, c, acc) =
        if r >= rows then List.rev acc
        else if c >= cols then loop (r + 1, 0, acc)
        else
          let
            val acc1 = if c + 1 < cols then (idx (r, c), idx (r, c + 1)) :: acc else acc
            val acc2 = if r + 1 < rows then (idx (r, c), idx (r + 1, c)) :: acc1 else acc1
          in
            loop (r, c + 1, acc2)
          end
    in
      loop (0, 0, [])
    end

  fun petersenView () =
    mkUndir (10, [
      (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
      (0, 5), (1, 6), (2, 7), (3, 8), (4, 9),
      (5, 7), (7, 9), (9, 6), (6, 8), (8, 5)
    ])

  fun k33View () =
    mkUndir (6, [
      (0, 3), (0, 4), (0, 5),
      (1, 3), (1, 4), (1, 5),
      (2, 3), (2, 4), (2, 5)
    ])

  fun embedContainsAllEdges (vw : GraphCsr.view, emb : GraphEmbed.t) : bool =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val eCount = GraphEmbed.edgeCount emb
      val embPairs = Array.array (n, IntSet.empty)
      fun loadEmb e =
        if e >= eCount then ()
        else
          let
            val u = GraphEmbed.origin (emb, 2 * e)
            val v = GraphEmbed.target (emb, 2 * e)
          in
            Array.update (embPairs, u, IntSet.add (Array.sub (embPairs, u), v));
            Array.update (embPairs, v, IntSet.add (Array.sub (embPairs, v), u));
            loadEmb (e + 1)
          end
      val () = loadEmb 0
      fun checkVis e =
        if e >= m then true
        else if GraphCsr.viewHasEdge (vw, e) then
          let val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
          in
            IntSet.member (Array.sub (embPairs, u), v) andalso checkVis (e + 1)
          end
        else checkVis (e + 1)
    in
      checkVis 0
    end

  fun testDegenerateAndSmallPlanar () =
    let
      val vEmpty = mkUndir (0, [])
      val vIso = mkUndir (5, [])
      val vLoopPar = mkUndir (4, [
        (0, 1), (0, 1), (0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3), (2, 2), (0, 0)
      ])
      val vIcosa = mkUndir (12, [
        (0, 1), (0, 2), (0, 3), (0, 4), (0, 5),
        (1, 2), (2, 3), (3, 4), (4, 5), (5, 1),
        (1, 6), (2, 6), (2, 7), (3, 7), (3, 8), (4, 8), (4, 9), (5, 9), (5, 10), (1, 10),
        (6, 7), (7, 8), (8, 9), (9, 10), (10, 6),
        (6, 11), (7, 11), (8, 11), (9, 11), (10, 11)
      ])
      (* Goldner-Harary maximal planar non-Hamiltonian graph: 11 vertices, 27 edges *)
      val vGoldnerHarary = mkUndir (11, [
        (0, 1), (0, 2), (0, 3), (0, 4), (0, 5), (0, 6), (0, 7), (0, 8),
        (1, 2), (1, 3), (1, 8), (1, 9), (1, 10),
        (2, 3),
        (3, 4), (3, 5), (3, 8), (3, 10),
        (4, 5),
        (5, 6), (5, 7), (5, 8),
        (6, 7),
        (7, 8),
        (8, 9), (8, 10),
        (9, 10)
      ])
      val vBowtie = mkUndir (5, [(0, 1), (1, 2), (2, 0), (0, 3), (3, 4), (4, 0)])
    in
      (case GraphPlanar.testPlanarity vEmpty of
         GraphPlanar.Planar emb => check ("empty planar", GraphEmbed.verifyEuler emb)
       | _ => check ("empty planar", false));
      (case GraphPlanar.testPlanarity vIso of
         GraphPlanar.Planar emb => check ("isolated planar", GraphEmbed.verifyEuler emb)
       | _ => check ("isolated planar", false));
      (case GraphPlanar.testPlanarity vLoopPar of
         GraphPlanar.Planar emb =>
           check ("K4+parallel+loops planar",
             GraphEmbed.verifyEuler emb
             andalso GraphEmbed.edgeCount emb = 10
             andalso embedContainsAllEdges (vLoopPar, emb))
       | _ => check ("K4+parallel+loops planar", false));
      (case GraphPlanar.testPlanarity vIcosa of
         GraphPlanar.Planar emb =>
           check ("icosahedron maximal planar F=20",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 20)
       | _ => check ("icosahedron maximal planar", false));
      (case GraphPlanar.testPlanarity vGoldnerHarary of
         GraphPlanar.Planar emb =>
           check ("Goldner-Harary planar F=18",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 18)
       | _ => check ("Goldner-Harary planar", false));
      (case GraphPlanar.testPlanarity vBowtie of
         GraphPlanar.Planar emb =>
           check ("bowtie cut-vertex planar F=3",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 3)
       | _ => check ("bowtie planar", false))
    end

  fun testKuratowskiWitnesses () =
    let
      val k5 = mkUndir (5, kNEdges 5)
      val k6 = mkUndir (6, kNEdges 6)
      val k33 = k33View ()
      val k34 = mkUndir (7, [
        (0, 3), (0, 4), (0, 5), (0, 6),
        (1, 3), (1, 4), (1, 5), (1, 6),
        (2, 3), (2, 4), (2, 5), (2, 6)
      ])
      val pet = petersenView ()
      (* Subdivided K5: replace (0,1) with 0-5-6-1 and (2,4) with 2-7-4 *)
      val k5Sub = mkUndir (8, [
        (0, 5), (5, 6), (6, 1), (0, 2), (0, 3), (0, 4),
        (1, 2), (1, 3), (1, 4),
        (2, 3), (2, 7), (7, 4), (3, 4)
      ])
      (* Subdivided K3,3 inside a larger graph with extra tree limbs and a K4 component *)
      val mixedSub = mkUndir (16, [
        (0, 6), (6, 3), (0, 4), (0, 5),
        (1, 3), (1, 7), (7, 4), (1, 5),
        (2, 3), (2, 4), (2, 8), (8, 5),
        (8, 9), (9, 10),
        (11, 12), (12, 13), (13, 14), (14, 11), (11, 13), (12, 14)
      ])
      (* 4-cube Q4 (16 vertices, 32 edges): famously non-planar *)
      val q4Edges =
        let
          fun loop (u, b, acc) =
            if u >= 16 then acc
            else if b >= 4 then loop (u + 1, 0, acc)
            else
              let
                val mask = Word.toInt (Word.<< (0w1, Word.fromInt b))
                val v = Word.toInt (Word.xorb (Word.fromInt u, Word.fromInt mask))
              in
                if u < v then loop (u, b + 1, (u, v) :: acc)
                else loop (u, b + 1, acc)
              end
        in
          loop (0, 0, [])
        end
      val q4 = mkUndir (16, q4Edges)
      (* Toroidal 4x4 grid *)
      val torus4x4 =
        let
          fun idx (r, c) = r * 4 + c
          val es = ref []
          fun go r =
            if r >= 4 then ()
            else
              let
                fun gc c =
                  if c >= 4 then ()
                  else
                    (es := (idx (r, c), idx (r, (c + 1) mod 4)) ::
                           (idx (r, c), idx ((r + 1) mod 4, c)) :: !es;
                     gc (c + 1))
              in gc 0; go (r + 1) end
        in
          go 0;
          mkUndir (16, !es)
        end

      fun checkNonPlanar (name, vw, expectKindOpt) =
        case GraphPlanar.testPlanarity vw of
          GraphPlanar.NonPlanar w =>
            (check (name ^ " non-planar witness verified", GraphPlanar.verifyKuratowski (vw, w));
             case expectKindOpt of
               SOME k => check (name ^ " kind matches", #kuratowskiKind w = k)
             | NONE => ())
        | GraphPlanar.Planar _ => check (name ^ " should be non-planar", false)
    in
      checkNonPlanar ("K5", k5, SOME GraphPlanar.K5);
      checkNonPlanar ("K6", k6, NONE);
      checkNonPlanar ("K33", k33, SOME GraphPlanar.K33);
      checkNonPlanar ("K34", k34, SOME GraphPlanar.K33);
      checkNonPlanar ("Petersen", pet, SOME GraphPlanar.K33);
      checkNonPlanar ("K5-subdivided", k5Sub, SOME GraphPlanar.K5);
      checkNonPlanar ("K33-subdivided+comp", mixedSub, SOME GraphPlanar.K33);
      checkNonPlanar ("Q4", q4, NONE);
      checkNonPlanar ("torus4x4", torus4x4, NONE)
    end

  fun testDirectedAndFilteredViews () =
    let
      val gDir = mkDir (6, [
        (0, 3), (4, 0), (0, 5),
        (1, 3), (1, 4), (5, 1),
        (2, 3), (2, 4), (2, 5)
      ])
      (* Filter out vertex 2 -> K_{2,3} which is planar! *)
      val vwPlanar = GraphCsr.filterNodes (fn u => u <> 2) gDir
    in
      check ("directed K3,3 is non-planar", not (GraphPlanar.isPlanar gDir));
      case GraphPlanar.testPlanarity gDir of
        GraphPlanar.NonPlanar w => check ("directed K3,3 witness", GraphPlanar.verifyKuratowski (gDir, w))
      | GraphPlanar.Planar _ => check ("directed K3,3 witness", false);
      case GraphPlanar.testPlanarity vwPlanar of
        GraphPlanar.Planar emb =>
          check ("filtered K2,3 is planar and Euler holds",
            GraphEmbed.verifyEuler emb andalso GraphEmbed.edgeCount emb = 6)
      | GraphPlanar.NonPlanar _ => check ("filtered K2,3 should be planar", false)
    end

  fun testRandomPlanarityAndMaximalSubgraph () =
    let
      val rngRef = ref (Random.fromSeed (Word64.fromInt 20261220))
      fun nextR () =
        let val (x, g') = Random.real (!rngRef)
        in rngRef := g'; x
        end
      val allOk = ref true
      val maxOk = ref true

      fun trial t =
        if t >= 60 then ()
        else
          let
            val n = 6 + (t mod 8)
            val prob = 0.25 + Real.fromInt (t mod 5) * 0.14
            val es = ref []
            fun gen (i, j) =
              if i >= n then ()
              else if j >= n then gen (i + 1, i + 2)
              else
                (if nextR () < prob then es := (i, j) :: !es else ();
                 gen (i, j + 1))
            val () = gen (0, 1)
            val vw = mkUndir (n, !es)
          in
            (case GraphPlanar.testPlanarity vw of
               GraphPlanar.Planar emb =>
                 if not (GraphEmbed.verifyEuler emb)
                    orelse not (embedContainsAllEdges (vw, emb)) then
                   allOk := false
                 else ()
             | GraphPlanar.NonPlanar w =>
                 if not (GraphPlanar.verifyKuratowski (vw, w)) then
                   allOk := false
                 else ());
            (* Test maximalPlanarSubgraph maximality on first 20 trials *)
            if t < 20 then
              let
                val mpr = GraphPlanar.maximalPlanarSubgraph vw
                val kept = #keptEdges mpr
                val omitted = #omittedEdges mpr
                val emb = #embedding mpr
              in
                if not (GraphEmbed.verifyEuler emb) then maxOk := false else ();
                if length kept + length omitted <> length (!es) then maxOk := false else ();
                (* Adding any single omitted edge must yield NonPlanar *)
                List.app (fn oe =>
                  let
                    val keptPairs = List.map (fn ke => GraphCsr.viewEdgeEndpoints (vw, ke)) kept
                    val extraPair = GraphCsr.viewEdgeEndpoints (vw, oe)
                    val vwTest = mkUndir (n, extraPair :: keptPairs)
                  in
                    if GraphPlanar.isPlanar vwTest then maxOk := false else ()
                  end) omitted
              end
            else ();
            trial (t + 1)
          end
    in
      trial 0;
      check ("60 random graphs self-certified (Euler / Kuratowski)", !allOk);
      check ("20 random graphs maximalPlanarSubgraph strictly maximal", !maxOk)
    end

  fun testPlanarize () =
    let
      val k5 = mkUndir (5, kNEdges 5)
      val r5 = GraphPlanar.planarize k5
      val k33 = k33View ()
      val r33 = GraphPlanar.planarize k33
      val k6 = mkUndir (6, kNEdges 6)
      val r6 = GraphPlanar.planarize k6
      val pet = petersenView ()
      val rPet = GraphPlanar.planarize pet

      fun checkPlanarized (name, vw, res : GraphPlanar.planarize_result) =
        let
          val gP = #planarGraph res
          val emb = #embedding res
          val cs = #crossings res
          val segs = #edgeSegments res
          val mOrig = GraphCsr.viewEdgeCount vw
          val segsOk =
            Vector.length segs = mOrig
            andalso List.all (fn e =>
              not (GraphCsr.viewHasEdge (vw, e))
              orelse not (null (Vector.sub (segs, e)))) (List.tabulate (mOrig, fn i => i))
          val crossingsDeg4 =
            List.all (fn {node, ...} => GraphCsr.outDegree (gP, node) = 4) cs
        in
          check (name ^ " verifyEuler", GraphEmbed.verifyEuler emb);
          check (name ^ " node/edge counts match",
            GraphEmbed.nodeCount emb = GraphCsr.nodeCount gP
            andalso GraphEmbed.edgeCount emb = GraphCsr.edgeCount gP);
          check (name ^ " edgeSegments non-empty", segsOk);
          check (name ^ " crossing dummy nodes have degree 4", crossingsDeg4)
        end

      val limZero = {
        maxNodes = 1000,
        maxEdges = 1000,
        maxCrossings = 0,
        maxIsoStates = 1000,
        exactBudget = {maxNodes = 100, maxSteps = 100, maxPivots = 100}
      }
      val raisedLimit =
        (ignore (GraphPlanar.planarizeWithLimits limZero k5); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("K5 planarized has 1 crossing", length (#crossings r5) = 1);
      checkPlanarized ("K5", k5, r5);
      check ("K3,3 planarized has 1 crossing", length (#crossings r33) = 1);
      checkPlanarized ("K3,3", k33, r33);
      check ("K6 planarized crossings <= 4",
        length (#crossings r6) >= 3 andalso length (#crossings r6) <= 4);
      checkPlanarized ("K6", k6, r6);
      check ("Petersen planarized crossings >= 2", length (#crossings rPet) >= 2);
      checkPlanarized ("Petersen", pet, rPet);
      check ("planarizeWithLimits enforces maxCrossings", raisedLimit)
    end

  fun testLargeScaleIterative () =
    let
      (* 20,000-node path: tests iterative DFS & Boyer-Myrvold stack safety *)
      val nPath = 20000
      val pathEs = List.tabulate (nPath - 1, fn i => (i, i + 1))
      val vPath = mkUndir (nPath, pathEs)

      (* 60x60 planar grid: V = 3600, E = 7080 *)
      val vGrid = mkUndir (3600, gridEdges (60, 60))

      (* 60x60 grid + embedded K5 on 5 nodes: large planar component + non-planar obstruction *)
      val k5Gadget = List.map (fn (a, b) => (3600 + a, 3600 + b)) (kNEdges 5)
      val vGridPlusK5 = mkUndir (3605, gridEdges (60, 60) @ k5Gadget)
    in
      (case GraphPlanar.testPlanarity vPath of
         GraphPlanar.Planar emb =>
           check ("20k path planar + Euler",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 1)
       | _ => check ("20k path planar", false));
      (case GraphPlanar.testPlanarity vGrid of
         GraphPlanar.Planar emb =>
           check ("60x60 grid planar + Euler",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 59 * 59 + 1)
       | _ => check ("60x60 grid planar", false));
      (case GraphPlanar.testPlanarity vGridPlusK5 of
         GraphPlanar.NonPlanar w =>
           check ("60x60 grid + K5 verified Kuratowski",
             GraphPlanar.verifyKuratowski (vGridPlusK5, w))
       | _ => check ("60x60 grid + K5 non-planar", false))
    end

  fun testAuditRegressions () =
    let
      fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle GraphError.GraphError {code, ...} => code = expected
             | _ => false

      (* 1. 1000-spoke wheel exercises bidirectional walkup in O(V) *)
      val nRim = 1000
      val wheelEs =
        List.tabulate (nRim, fn i => (0, i + 1))
        @ List.tabulate (nRim, fn i => (i + 1, ((i + 1) mod nRim) + 1))
      val vWheel = mkUndir (nRim + 1, wheelEs)

      (* 2. Bouquet of 500 triangles sharing cut-vertex 0 exercises O(1) removePertRoot *)
      val nTri = 500
      val bouquetEs =
        List.concat (List.tabulate (nTri, fn i =>
          let val a = 1 + 2 * i val b = 2 + 2 * i
          in [(0, a), (0, b), (a, b)] end))
      val vBouquet = mkUndir (1 + 2 * nTri, bouquetEs)

      (* 3. Negative limits rejected on both testPlanarityWithLimits and planarizeWithLimits *)
      val badLim = {
        maxNodes = 1000, maxEdges = 1000, maxCrossings = ~1, maxIsoStates = 1000,
        exactBudget = {maxNodes = 10, maxSteps = 10, maxPivots = 10}
      }
      val vTri = mkUndir (3, [(0, 1), (1, 2), (2, 0)])

      (* 4. Planarize K5 + parallel edge + self-loop *)
      val k5MultiLoop = mkUndir (5, (0, 4) :: (0, 0) :: kNEdges 5)
      val rK5ML = GraphPlanar.planarize k5MultiLoop

      (* 5. Fake Kuratowski witnesses must all be rejected by verifyKuratowski *)
      val k5PlusC3Es = kNEdges 5 @ [(5, 6), (6, 7), (7, 5)]
      val k5PlusC3Vw = mkUndir (8, k5PlusC3Es)
      val k5PlusPendEs = kNEdges 5 @ [(0, 5)]
      val k5PlusPendVw = mkUndir (6, k5PlusPendEs)
      val prismEs = [(0, 1), (1, 2), (2, 0), (3, 4), (4, 5), (5, 3), (0, 3), (1, 4), (2, 5)]
      val prismVw = mkUndir (6, prismEs)
    in
      (case GraphPlanar.testPlanarity vWheel of
         GraphPlanar.Planar emb =>
           check ("1000-spoke wheel planar with F=1001 and Euler valid",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = nRim + 1)
       | GraphPlanar.NonPlanar _ => check ("1000-spoke wheel planar", false));
      (case GraphPlanar.testPlanarity vBouquet of
         GraphPlanar.Planar emb =>
           check ("500-triangle bouquet planar with F=501 and Euler valid",
             GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = nTri + 1)
       | GraphPlanar.NonPlanar _ => check ("500-triangle bouquet planar", false));
      check ("negative maxCrossings raises InvalidArgument on testPlanarityWithLimits and planarizeWithLimits",
        raisesCode GraphError.InvalidArgument (fn () => GraphPlanar.testPlanarityWithLimits badLim vTri)
        andalso raisesCode GraphError.InvalidArgument (fn () => GraphPlanar.planarizeWithLimits badLim vTri));
      check ("planarize K5 + parallel edge + self-loop verifies Euler and degree-4 crossings",
        GraphEmbed.verifyEuler (#embedding rK5ML)
        andalso length (#crossings rK5ML) >= 1
        andalso List.all (fn {node, ...} => GraphCsr.outDegree (#planarGraph rK5ML, node) = 4) (#crossings rK5ML));
      check ("verifyKuratowski rejects K5+C3, K5+pendant, duplicate edges, self-loop, and non-bipartite prism as K33",
        not (GraphPlanar.verifyKuratowski (k5PlusC3Vw, {kuratowskiKind = GraphPlanar.K5, edges = k5PlusC3Es}))
        andalso not (GraphPlanar.verifyKuratowski (k5PlusPendVw, {kuratowskiKind = GraphPlanar.K5, edges = k5PlusPendEs}))
        andalso not (GraphPlanar.verifyKuratowski (k5PlusPendVw, {kuratowskiKind = GraphPlanar.K5, edges = (0, 1) :: kNEdges 5}))
        andalso not (GraphPlanar.verifyKuratowski (k5PlusPendVw, {kuratowskiKind = GraphPlanar.K5, edges = (0, 0) :: kNEdges 5}))
        andalso not (GraphPlanar.verifyKuratowski (prismVw, {kuratowskiKind = GraphPlanar.K33, edges = prismEs})))
    end

  val tests =
    Test.describe "graph/planarity"
      [Test.it "degenerate-and-small-planar" testDegenerateAndSmallPlanar,
       Test.it "kuratowski-witnesses" testKuratowskiWitnesses,
       Test.it "directed-and-filtered-views" testDirectedAndFilteredViews,
       Test.it "random-planarity-and-maximal-subgraph" testRandomPlanarityAndMaximalSubgraph,
       Test.it "planarize-dual-reinsertion" testPlanarize,
       Test.it "large-scale-iterative" testLargeScaleIterative,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphPlanarTestsMain =
  Main (struct val name = "graph/planarity" val tests = GraphPlanarTests.tests end)
val () = GraphPlanarTestsMain.main ()
