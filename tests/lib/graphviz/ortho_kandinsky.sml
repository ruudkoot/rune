(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphOrtho Kandinsky high-degree cage orthogonalization
   and yFiles-style SeriesParallel SP-tree decomposition layout. *)
structure GraphOrthoKandinskyTests =
struct
  val check = Expect.that
  structure GO = GraphOrtho
  structure LM = LayoutMetrics

  fun okOrtho (g : ('n, 'e) Graph.t, res : GO.result, expectPlanar : bool) : bool =
    let
      val lay = #layout res
      val m = LM.evaluate (g, lay)
    in
      Vector.length (#nodes lay) = Graph.nodeCount g
      andalso Vector.length (#edges lay) = Graph.edgeCount g
      andalso GO.isStrictlyOrthogonal lay
      andalso Real.<= (#nodeOverlapArea m, 1.0e~6)
      andalso #edgeNodeOverlaps m = 0
      andalso (if expectPlanar then #crossings m = 0 andalso #crossingCount res = 0 else true)
    end

  fun testHighDegreeStarsAndWheels () =
    let
      val kOpts = GO.withAlgorithm GO.OrthoKandinsky GO.defaultOptions
      val star8 = Graph.fromCsr (GraphGen.star (GraphCsr.Undirected, 9)) (* center node 0 has degree 8 *)
      val rStar8 = GO.layoutWithResult kOpts star8
      val rStar8Tam = GO.layoutWithResult GO.defaultOptions star8

      val wheel7 = Graph.fromCsr (GraphGen.wheel (GraphCsr.Undirected, 8)) (* hub degree 7 *)
      val rWheel7 = GO.layoutWithResult kOpts wheel7

      val k26 = Graph.fromCsr (GraphGen.completeBipartite (GraphCsr.Undirected, 2, 6)) (* planar with degree-6 hubs *)
      val rK26 = GO.layoutWithResult kOpts k26

      val k6 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 6)) (* non-planar degree 5 *)
      val rK6 = GO.layoutWithResult kOpts k6

      val vpscKOpts = GO.withCompactor GO.CompactVpsc kOpts
      val rStar8Vpsc = GO.layoutWithResult vpscKOpts star8
    in
      check ("Kandinsky star K1,8 lays out strictly orthogonal with 0 crossings and 0 overlaps",
        okOrtho (star8, rStar8, true)
        andalso Vector.length (#ports (#layout rStar8)) >= 16);
      check ("OrthoTamassia automatically handles high-degree star K1,8 via cage model",
        okOrtho (star8, rStar8Tam, true));
      check ("Kandinsky wheel W7 lays out strictly orthogonal with 0 crossings and 0 overlaps",
        okOrtho (wheel7, rWheel7, true));
      check ("Kandinsky K2,6 bipartite planar graph has 0 crossings and 0 edge-node overlaps",
        okOrtho (k26, rK26, true));
      check ("Kandinsky non-planar K6 planarizes cleanly with 0 node-segment collisions",
        okOrtho (k6, rK6, false) andalso #crossingCount rK6 >= 3);
      check ("Kandinsky star K1,8 with CompactVpsc produces valid zero-overlap orthogonal drawing",
        okOrtho (star8, rStar8Vpsc, true))
    end

  fun testKandinskyHubNetwork () =
    let
      (* Two degree-6 hubs connected through shared and outer vertices *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (0, 5, ()), (0, 6, ()),
          (1, 7, ()), (2, 7, ()), (3, 7, ()), (7, 8, ()), (7, 9, ()), (6, 7, ())
        ]
      }
      val kOpts = GO.withAlgorithm GO.OrthoKandinsky GO.defaultOptions
      val r = GO.layoutWithResult kOpts g
      val m = LM.evaluate (g, #layout r)
    in
      check ("multi-hub high-degree planar graph achieves 0 crossings and 0 overlaps",
        okOrtho (g, r, true) andalso #crossings m = 0)
    end

  fun testSeriesParallelLayout () =
    let
      val spOpts = GO.withAlgorithm GO.SeriesParallel GO.defaultOptions

      (* Diamond with parallel branches and series tail *)
      val spG = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (3, 4, ())]
      }
      val rSp = GO.layoutWithResult spOpts spG
      val mSp = LM.evaluate (spG, #layout rSp)

      (* Generator-produced series-parallel graph *)
      val rng = Random.fromSeed (Word64.fromInt 15015)
      val (genSpCsr, _) = GraphGen.seriesParallel (GraphCsr.Undirected, 12) rng
      val genSp = Graph.fromCsr genSpCsr
      val rGen = GO.layoutWithResult spOpts genSp
      val mGen = LM.evaluate (genSp, #layout rGen)

      (* Non-SP graph (K4) falls back cleanly to orthogonal layout *)
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4 = GO.layoutWithResult spOpts k4
      val mK4 = LM.evaluate (k4, #layout rK4)
    in
      check ("series-parallel diamond+tail lays out with 0 crossings and 0 node overlap",
        Vector.length (#nodes (#layout rSp)) = 5
        andalso Vector.length (#edges (#layout rSp)) = 5
        andalso #crossings mSp = 0
        andalso Real.<= (#nodeOverlapArea mSp, 1.0e~6));
      check ("generated 12-node series-parallel graph has 0 crossings and 0 node overlap",
        Vector.length (#nodes (#layout rGen)) = 12
        andalso #crossings mGen = 0
        andalso Real.<= (#nodeOverlapArea mGen, 1.0e~6));
      check ("non-SP graph K4 falls back cleanly to crossing-free orthogonal layout",
        Vector.length (#nodes (#layout rK4)) = 4
        andalso #crossings mK4 = 0
        andalso GO.isStrictlyOrthogonal (#layout rK4)
        andalso Real.<= (#nodeOverlapArea mK4, 1.0e~6))
    end

  fun testAdjacentHighDegreeHubsAndMetroHardening () =
    let
      (* Two adjacent degree-7 hubs (0 and 1) connected to each other and to 6 leaves each:
         exercises simultaneous Kandinsky 0-angle bends on both endpoints of shared edge (0, 1). *)
      val dualHub = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (14, fn i => i),
        edges =
          (0, 1, ()) ::
          List.tabulate (6, fn i => (0, 2 + i, ())) @
          List.tabulate (6, fn i => (1, 8 + i, ()))
      }
      val rDual = GO.layoutWithResult (GO.withAlgorithm GO.OrthoKandinsky GO.defaultOptions) dualHub

      (* OctilinearMetro with NaN and huge initialPos must sanitize cleanly without Overflow/Domain *)
      val nan = Real.posInf - Real.posInf
      val metroG = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ())]
      }
      val rMetro = GO.layoutWithResult {
        algorithm = GO.OctilinearMetro,
        compactor = GO.CompactFlow,
        gridStepPt = 20.0, nodesepPt = 24.0, ranksepPt = 32.0,
        defaultNodeSize = {width = 28.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 28.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        initialPos = SOME (fn u =>
          if u = 0 then Geom2d.pt (nan, nan)
          else if u = 1 then Geom2d.pt (1.0e20, ~1.0e20)
          else Geom2d.pt (0.0, 0.0)),
        limits = GraphVizLimits.defaultLimits
      } metroG
      val layM = #layout rMetro
    in
      check ("adjacent degree-7 Kandinsky hubs lay out strictly orthogonal with 0 crossings and 0 overlaps",
        okOrtho (dualHub, rDual, true));
      check ("OctilinearMetro sanitizes non-finite and huge initialPos safely",
        Vector.length (#nodes layM) = 4
        andalso Real.isFinite (#widthPt layM)
        andalso Real.isFinite (#heightPt layM)
        andalso Real.<= (LM.nodeOverlapArea layM, 1.0e~6))
    end

  val tests =
    Test.describe "graphviz/ortho-kandinsky"
      [Test.it "high-degree-stars-and-wheels" testHighDegreeStarsAndWheels,
       Test.it "kandinsky-hub-network" testKandinskyHubNetwork,
       Test.it "series-parallel-layout" testSeriesParallelLayout,
       Test.it "adjacent-high-degree-hubs-and-metro-hardening" testAdjacentHighDegreeHubsAndMetroHardening]
end

structure GraphOrthoKandinskyTestsMain =
  Main (struct val name = "graphviz/ortho-kandinsky" val tests = GraphOrthoKandinskyTests.tests end)
val () = GraphOrthoKandinskyTestsMain.main ()
