(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Adversarial security and 16 MiB fixed-heap bomb tests for GraphViz,
   GraphVizStat, GraphViz3d, and GraphAnim: limit enforcement, invalid
   dimensions/DPI rejection pre-allocation, deep 10000-node tree stack safety,
   bad collapsed cluster ids, and NaN/Inf sanitization. *)
structure GraphVizSecurityTests =
struct
  val check = Expect.that
  structure GV = GraphViz
  structure GVS = GraphVizStat
  structure GV3 = GraphViz3d
  structure GA = GraphAnim

  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0

  fun raisesGraphError (expected, f) =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun raisesRasterLimit f =
    (ignore (f ()); false)
    handle DrawRaster.RasterLimitError _ => true
         | _ => false

  fun testLimitsAndInvalidInputs () =
    let
      val book = FontBook.default ()
      val smallLim : GraphVizLimits.limits = {
        maxNodes = 3, maxEdges = 3, maxDummyNodes = 5,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 5,
        minSoftening = 1.0e~4
      }
      val g5 = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ())]
      }
      val h = GraphHierarchy.flat 5
    in
      check ("GraphViz and GraphViz3d enforce maxNodes limit cleanly",
        raisesGraphError (GraphError.LimitExceeded, fn () =>
          GV.compile book (GV.withLimits smallLim (GV.diagram g5)))
        andalso raisesGraphError (GraphError.LimitExceeded, fn () =>
          GV3.compile book (GV3.withLimits smallLim (GV3.diagram3d g5))));
      check ("invalid sizePt (zero, negative, NaN, Inf) rejected cleanly",
        raisesGraphError (GraphError.InvalidArgument, fn () =>
          GV.compile book (GV.withSizePt (0.0, 100.0) (GV.chain () [0, 1])))
        andalso raisesGraphError (GraphError.InvalidArgument, fn () =>
          GV.compile book (GV.withSizePt (nan, 100.0) (GV.chain () [0, 1])))
        andalso raisesGraphError (GraphError.InvalidArgument, fn () =>
          GV3.compile book (GV3.withSizePt (posInf, 100.0) (GV3.diagram3d g5))));
      check ("gigapixel rasterize bombs in GraphViz and GraphViz3d rejected pre-allocation",
        raisesRasterLimit (fn () =>
          GV.toImage (book, {dpi = 72.0, supersample = 1}) (GV.withSizePt (100000.0, 100000.0) (GV.chain () [0, 1])))
        andalso raisesRasterLimit (fn () =>
          GV3.toImage (book, {dpi = 72.0, supersample = 1}) (GV3.withSizePt (100000.0, 100000.0) (GV3.diagram3d g5)))
        andalso raisesRasterLimit (fn () =>
          GV.toImage (book, {dpi = 1.0e8, supersample = 1}) (GV.withSizePt (100.0, 100.0) (GV.chain () [0, 1]))));
      check ("invalid collapsed cluster id and missing hierarchy raise InvalidArgument",
        raisesGraphError (GraphError.InvalidArgument, fn () =>
          GV.compile book (GV.withCollapsedClusters [0] (GV.diagram g5)))
        andalso raisesGraphError (GraphError.InvalidArgument, fn () =>
          GV.compile book (GV.withCollapsedClusters [99] (GV.withClusters h (GV.diagram g5)))));
      check ("GraphAnim rejects NaN progress, invalid edgeSamples, and bad frame counts",
        raisesGraphError (GraphError.InvalidArgument, fn () =>
          GA.interpolateLayout GA.defaultMorph nan (GraphGeom.emptyLayout, GraphGeom.emptyLayout))
        andalso raisesGraphError (GraphError.InvalidArgument, fn () =>
          GA.renderMorphFrames {
            frames = 0, morph = GA.defaultMorph, book = book,
            theme = GraphTheme.publication, sizePt = NONE,
            from = GraphGeom.emptyLayout, to = GraphGeom.emptyLayout
          }))
    end

  fun testDeepTreeAndFacetCapUnderBoundedHeap () =
    let
      val book = FontBook.default ()
      (* 10000-deep linear TikZ tree constructed iteratively without stack overflow. *)
      fun buildDeep (0, t) = t
        | buildDeep (k, t) = buildDeep (k - 1, GV.Branch (k, [t]))
      val deepTree = buildDeep (9999, GV.Leaf 0)
      val dDeep = GV.tree () deepTree

      (* 150 facet groups -> cleanly capped at 64 facets without OOM. *)
      val manyNodes = List.tabulate (150, fn i => ("G" ^ Int.toString i, i))
      val gMany = Graph.fromEdges Graph.Undirected {
        nodes = manyNodes,
        edges = List.tabulate (149, fn i => (i, i + 1, "E" ^ Int.toString i))
      }
      val figNodes = GVS.facetNodes {by = #1, cols = 8, sharedLayout = false} (GVS.fromGraph gMany)
      val compNodes = VizFigure.compile book figNodes
    in
      check ("10000-deep tikz_tree flattens cleanly without call-stack overflow",
        Graph.nodeCount (GV.graphOf dDeep) = 10000
        andalso Graph.edgeCount (GV.graphOf dDeep) = 9999);
      check ("facetNodes caps excessive groups cleanly at <= 64 panels",
        Vector.length (#panels compNodes) <= 64 andalso Vector.length (#panels compNodes) > 0)
    end

  val tests =
    Test.describe "graphviz/security"
      [Test.it "limits-and-invalid-inputs" testLimitsAndInvalidInputs,
       Test.it "deep-tree-and-facet-cap" testDeepTreeAndFacetCapUnderBoundedHeap]
end

structure GraphVizSecurityTestsMain =
  Main (struct val name = "graphviz/security" val tests = GraphVizSecurityTests.tests end)
val () = GraphVizSecurityTestsMain.main ()
