(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphOrtho octilinear metro-map schematic layout
   with 45-degree multiple alignment, bend minimization, station
   overlap avoidance, parallel tracks, and initialPos preservation. *)
structure GraphMetroTests =
struct
  val check = Expect.that
  structure GO = GraphOrtho
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun okMetro (g : ('n, 'e) Graph.t, res : GO.result) : bool =
    let
      val lay = #layout res
      val m = LM.evaluate (g, lay)
    in
      Vector.length (#nodes lay) = Graph.nodeCount g
      andalso Vector.length (#edges lay) = Graph.edgeCount g
      andalso GO.isStrictlyOctilinear lay
      andalso Real.isFinite (#widthPt lay)
      andalso Real.isFinite (#heightPt lay)
      andalso Real.<= (#nodeOverlapArea m, 1.0e~6)
      andalso #edgeNodeOverlaps m = 0
    end

  fun testTransitLinesAndHubs () =
    let
      val opts = GO.withAlgorithm GO.OctilinearMetro GO.defaultOptions

      val grid = Graph.fromCsr (GraphGen.grid (GraphCsr.Undirected, {rows = 3, cols = 3}))
      val rGrid = GO.layoutWithResult opts grid

      (* Two intersecting transit lines sharing central transfer stations *)
      val transit = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7],
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()),
          (5, 2, ()), (2, 6, ()), (6, 7, ()), (1, 6, ())
        ]
      }
      val rTransit = GO.layoutWithResult opts transit

      val star = Graph.fromCsr (GraphGen.star (GraphCsr.Undirected, 9))
      val rStar = GO.layoutWithResult opts star
    in
      check ("3x3 grid metro layout is strictly octilinear with 0 overlaps",
        okMetro (grid, rGrid));
      check ("transit network metro layout is strictly octilinear with 0 overlaps",
        okMetro (transit, rTransit));
      check ("high-degree metro hub K1,8 is strictly octilinear with 0 overlaps",
        okMetro (star, rStar))
    end

  fun testInitialGeoPositionsParallelAndLoops () =
    let
      val geoPos = Vector.fromList [
        Geom2d.pt (0.0, 0.0),
        Geom2d.pt (42.0, 8.0),
        Geom2d.pt (85.0, 44.0),
        Geom2d.pt (90.0, 92.0),
        Geom2d.pt (40.0, 88.0),
        Geom2d.pt (5.0, 45.0)
      ]
      val geoG = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (5, 0, ()),
          (0, 1, ()), (* parallel express track *)
          (2, 2, ())  (* depot turnaround self-loop *)
        ]
      }
      val opts : GO.options = {
        algorithm = GO.OctilinearMetro,
        compactor = GO.CompactFlow,
        gridStepPt = 28.0,
        nodesepPt = 20.0,
        ranksepPt = 24.0,
        defaultNodeSize = {width = 18.0, height = 18.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        nodeShape = fn _ => GraphShape.Circle,
        initialPos = SOME (fn u => Vector.sub (geoPos, u)),
        limits = GraphVizLimits.defaultLimits
      }
      val rGeo = GO.layoutWithResult opts geoG
      val lay = #layout rGeo
      val c0 = #center (valOf (GG.findNode (lay, 0)))
      val c3 = #center (valOf (GG.findNode (lay, 3)))
    in
      check ("geographic initialPos snaps cleanly to octilinear tracks with 0 station overlaps",
        okMetro (geoG, rGeo) andalso #x c3 > #x c0)
    end

  fun testDisconnectedAndSingleNode () =
    let
      val opts = GO.withAlgorithm GO.OctilinearMetro GO.defaultOptions
      val disc = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (3, 4, ())]
      }
      val rDisc = GO.layoutWithResult opts disc
      val single = Graph.fromEdges Graph.Undirected {nodes = [0], edges = []}
      val rSingle = GO.layoutWithResult opts single
    in
      check ("disconnected transit lines pack cleanly with strictly octilinear segments",
        okMetro (disc, rDisc) andalso #componentCount rDisc = 2);
      check ("single station layout succeeds cleanly",
        okMetro (single, rSingle) andalso #componentCount rSingle = 1)
    end

  val tests =
    Test.describe "graphviz/metro"
      [Test.it "transit-lines-and-hubs" testTransitLinesAndHubs,
       Test.it "initial-geo-positions-parallel-and-loops" testInitialGeoPositionsParallelAndLoops,
       Test.it "disconnected-and-single-node" testDisconnectedAndSingleNode]
end

structure GraphMetroTestsMain =
  Main (struct val name = "graphviz/metro" val tests = GraphMetroTests.tests end)
val () = GraphMetroTestsMain.main ()
