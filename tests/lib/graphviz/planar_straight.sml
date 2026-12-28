(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphOrtho planar straight-line drawings (Schnyder, FPP, Tutte),
   upward planar st-DAGs, and Tamassia-Tollis visibility representations. *)
structure GraphPlanarStraightTests =
struct
  val check = Expect.that
  structure GO = GraphOrtho
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun okPlanarStraight (g : ('n, 'e) Graph.t, res : GO.result) : bool =
    let
      val lay = #layout res
      val m = LM.evaluate (g, lay)
    in
      Vector.length (#nodes lay) = Graph.nodeCount g
      andalso Vector.length (#edges lay) = Graph.edgeCount g
      andalso #crossingCount res = 0
      andalso #crossings m = 0
      andalso Real.<= (#nodeOverlapArea m, 1.0e~6)
      andalso #edgeNodeOverlaps m = 0
    end

  fun testSchnyderWood () =
    let
      val opts = GO.withAlgorithm GO.StraightSchnyder GO.defaultOptions
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4 = GO.layoutWithResult opts k4

      (* Octahedron (6 nodes, 12 edges, maximal planar) *)
      val oct = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 0, ()),
          (0, 3, ()), (1, 3, ()), (1, 4, ()), (2, 4, ()), (2, 5, ()), (0, 5, ()),
          (3, 4, ()), (4, 5, ()), (5, 3, ())
        ]
      }
      val rOct = GO.layoutWithResult opts oct

      val rng = Random.fromSeed (Word64.fromInt 2026)
      val (maxPlanarCsr, _) = GraphGen.maximalPlanar (GraphCsr.Undirected, 10) rng
      val maxPlanar = Graph.fromCsr maxPlanarCsr
      val rMax = GO.layoutWithResult opts maxPlanar

      (* Non-triangulated planar graph (grid 3x3) triangulates internally cleanly *)
      val grid = Graph.fromCsr (GraphGen.grid (GraphCsr.Undirected, {rows = 3, cols = 3}))
      val rGrid = GO.layoutWithResult opts grid
    in
      check ("Schnyder K4 produces 0 crossings and 0 overlaps", okPlanarStraight (k4, rK4));
      check ("Schnyder octahedron produces 0 crossings and 0 overlaps", okPlanarStraight (oct, rOct));
      check ("Schnyder random 10-node maximal planar graph has 0 crossings", okPlanarStraight (maxPlanar, rMax));
      check ("Schnyder triangulates 3x3 grid cleanly with 0 crossings", okPlanarStraight (grid, rGrid))
    end

  fun testFppCanonical () =
    let
      val opts = GO.withAlgorithm GO.StraightFpp GO.defaultOptions
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4 = GO.layoutWithResult opts k4

      val rng = Random.fromSeed (Word64.fromInt 4242)
      val (maxPlanarCsr, _) = GraphGen.maximalPlanar (GraphCsr.Undirected, 10) rng
      val maxPlanar = Graph.fromCsr maxPlanarCsr
      val rMax = GO.layoutWithResult opts maxPlanar

      val wheel6 = Graph.fromCsr (GraphGen.wheel (GraphCsr.Undirected, 6))
      val rWheel = GO.layoutWithResult opts wheel6
    in
      check ("FPP K4 produces 0 crossings and 0 overlaps", okPlanarStraight (k4, rK4));
      check ("FPP random 10-node maximal planar graph has 0 crossings", okPlanarStraight (maxPlanar, rMax));
      check ("FPP wheel W6 produces 0 crossings and 0 overlaps", okPlanarStraight (wheel6, rWheel))
    end

  fun testTutteConvex () =
    let
      val opts = GO.withAlgorithm GO.StraightTutte GO.defaultOptions
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4 = GO.layoutWithResult opts k4

      val cube = Graph.fromCsr (GraphGen.hypercube (GraphCsr.Undirected, 3))
      val rCube = GO.layoutWithResult opts cube

      val wheel7 = Graph.fromCsr (GraphGen.wheel (GraphCsr.Undirected, 7))
      val rWheel = GO.layoutWithResult opts wheel7
      (* In Tutte drawing of wheel 7, hub node 0 must lie strictly inside convex hull of rim 1..6 *)
      val rimPts = Vector.tabulate (6, fn i => #center (valOf (GG.findNode (#layout rWheel, i + 1))))
      val hull = Geom2dMesh.convexHull rimPts
      val hubCenter = #center (valOf (GG.findNode (#layout rWheel, 0)))
      val hubInHull =
        let
          val m = Vector.length hull
          fun allLeft i =
            if i >= m then true
            else
              let
                val a = Vector.sub (hull, i)
                val b = Vector.sub (hull, (i + 1) mod m)
              in
                Geom2dMesh.orient2d (a, b, hubCenter) > 0.0 andalso allLeft (i + 1)
              end
        in m = 6 andalso allLeft 0 end
    in
      check ("Tutte K4 produces 0 crossings and 0 overlaps", okPlanarStraight (k4, rK4));
      check ("Tutte 3-cube Q3 produces 0 crossings and 0 overlaps", okPlanarStraight (cube, rCube));
      check ("Tutte wheel W7 produces 0 crossings with hub centered inside convex rim",
        okPlanarStraight (wheel7, rWheel) andalso hubInHull)
    end

  fun testUpwardPlanar () =
    let
      val opts = GO.withAlgorithm GO.UpwardPlanar GO.defaultOptions
      val stDag = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [
          (0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()),
          (1, 4, ()), (3, 5, ()), (4, 5, ()), (0, 5, ())
        ]
      }
      val rDag = GO.layoutWithResult opts stDag
      val lay = #layout rDag
      val allUpward = List.all (fn (_, info) =>
        let
          val cSrc = #center (valOf (GG.findNode (lay, #src info)))
          val cDst = #center (valOf (GG.findNode (lay, #dst info)))
        in
          #y cDst < #y cSrc
        end) (Graph.edges stDag)

      val cycDag = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ())]
      }
      val cycleRejected =
        (ignore (GO.layout opts cycDag); false)
        handle GraphError.GraphError {code = GraphError.NotDag, ...} => true
             | _ => false

      val undirRejected =
        (ignore (GO.layout opts (Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 3)))); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("UpwardPlanar st-DAG places every edge strictly upward with 0 crossings and 0 overlaps",
        okPlanarStraight (stDag, rDag) andalso allUpward);
      check ("UpwardPlanar rejects directed cycle with NotDag", cycleRejected);
      check ("UpwardPlanar rejects Undirected graph with InvalidArgument", undirRejected)
    end

  fun testVisibilityRepresentation () =
    let
      val opts = GO.withAlgorithm GO.VisibilityRep GO.defaultOptions
      val gPlanar = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (0, 3, ()), (1, 4, ()), (3, 4, ())]
      }
      val rVis = GO.layoutWithResult opts gPlanar
      val lay = #layout rVis
      val m = LM.evaluate (gPlanar, lay)

      fun allVerticalEdges (l : GG.layout) : bool =
        Vector.all (fn (eg : GG.edge_geom) =>
          not (List.null (#segments eg))
          andalso List.all (fn Geom2d.SegLine (a, b) => Real.abs (#x a - #x b) <= 1.0e~6
                             | _ => false) (#segments eg)) (#edges l)

      val tree = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ())]
      }
      val rTreeVis = GO.layoutWithResult opts tree
    in
      check ("VisibilityRep planar graph uses strictly vertical segments, horizontal bars, 0 crossings, and 0 overlaps",
        allVerticalEdges lay
        andalso #crossingCount rVis = 0
        andalso #crossings m = 0
        andalso Real.<= (#nodeOverlapArea m, 1.0e~6)
        andalso #edgeNodeOverlaps m = 0);
      check ("VisibilityRep tree (with cut-vertices) augments to biconnected and lays out cleanly",
        allVerticalEdges (#layout rTreeVis)
        andalso #crossings (LM.evaluate (tree, #layout rTreeVis)) = 0
        andalso Real.<= (#nodeOverlapArea (LM.evaluate (tree, #layout rTreeVis)), 1.0e~6))
    end

  fun testNonPlanarUpwardDagAndCustomNodeSizes () =
    let
      (* Non-planar DAG (acyclic orientation of K5): inserts crossing dummies >= n during planarization.
         Previously crashed with Subscript in UpwardPlanar embedding traversal. *)
      val k5Dag = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()),
          (1, 2, ()), (1, 3, ()), (1, 4, ()),
          (2, 3, ()), (2, 4, ()),
          (3, 4, ())
        ]
      }
      val rUpK5 = GO.layoutWithResult (GO.withAlgorithm GO.UpwardPlanar GO.defaultOptions) k5Dag
      val layUpK5 = #layout rUpK5
      val allUpK5 = List.all (fn (_, info) =>
        let
          val cSrc = #center (valOf (GG.findNode (layUpK5, #src info)))
          val cDst = #center (valOf (GG.findNode (layUpK5, #dst info)))
        in
          #y cDst < #y cSrc
        end) (Graph.edges k5Dag)

      (* Oversized custom nodeSize on Schnyder, FPP, and Tutte must keep zero node overlap *)
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      fun mkBigSizeOpts alg : GO.options = {
        algorithm = alg,
        compactor = GO.CompactFlow,
        gridStepPt = 20.0, nodesepPt = 24.0, ranksepPt = 32.0,
        defaultNodeSize = {width = 28.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn u => if u = 0 then {width = 120.0, height = 80.0} else {width = 60.0, height = 40.0},
        nodeShape = fn _ => GraphShape.Box,
        initialPos = NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val rSchBig = GO.layoutWithResult (mkBigSizeOpts GO.StraightSchnyder) k4
      val rFppBig = GO.layoutWithResult (mkBigSizeOpts GO.StraightFpp) k4
      val rTutBig = GO.layoutWithResult (mkBigSizeOpts GO.StraightTutte) k4
    in
      check ("UpwardPlanar handles non-planar K5 DAG without Subscript crash and keeps all edges upward",
        Vector.length (#nodes layUpK5) = 5
        andalso #crossingCount rUpK5 >= 1
        andalso Real.isFinite (#widthPt layUpK5)
        andalso Real.isFinite (#heightPt layUpK5)
        andalso Real.<= (LM.nodeOverlapArea layUpK5, 1.0e~6)
        andalso allUpK5);
      check ("Schnyder, FPP, and Tutte scale grid step to oversized custom nodeSize with 0 overlaps",
        okPlanarStraight (k4, rSchBig)
        andalso okPlanarStraight (k4, rFppBig)
        andalso okPlanarStraight (k4, rTutBig))
    end

  val tests =
    Test.describe "graphviz/planar-straight"
      [Test.it "schnyder-wood" testSchnyderWood,
       Test.it "fpp-canonical" testFppCanonical,
       Test.it "tutte-convex" testTutteConvex,
       Test.it "upward-planar" testUpwardPlanar,
       Test.it "visibility-representation" testVisibilityRepresentation,
       Test.it "non-planar-upward-dag-and-custom-node-sizes" testNonPlanarUpwardDagAndCustomNodeSizes]
end

structure GraphPlanarStraightTestsMain =
  Main (struct val name = "graphviz/planar-straight" val tests = GraphPlanarStraightTests.tests end)
val () = GraphPlanarStraightTestsMain.main ()
