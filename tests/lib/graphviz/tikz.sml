(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphVizTikz: embeddable and standalone TikZ/PGF .tex export,
   LaTeX escaping, math spans, Bezier curves, ports, and scale validation. *)
structure GraphVizTikzTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GV = GraphViz
  structure GVT = GraphVizTikz

  fun testTikzExport () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = ["Input_0 & Co", "$f(x) = x^2$", "50% Gate"],
        edges = [(0, 1, "$\\alpha$"), (1, 2, "w_1")]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1] | _ => [],
        nodeCluster = fn u => if u <= 1 then 1 else 0,
        clusterCount = 2,
        nodeCount = 3
      }
      val d =
        GV.withTheme GraphTheme.tikz (
          GV.withClusters h (
            GV.withClusterLabel (fn 1 => SOME "Stage_1 & Front" | _ => NONE) (
              GV.withNodeShape (fn (0, _) => GraphShape.RoundedBox
                                 | (1, _) => GraphShape.Diamond
                                 | _ => GraphShape.Hexagon) (
                GV.withNodeLabel (fn (_, s) => SOME s) (
                  GV.withEdgeLabel (fn (_, s) => SOME s) (
                    GV.withSizePt (320.0, 200.0) (GV.diagram g)))))))
      val cg = GV.compile book d
      val texEmbed = GVT.toTikz GVT.defaultTikzOptions cg
      val optsStand : GVT.tikz_options = {
        standalone = true,
        documentClass = #documentClass GVT.standaloneTikzOptions,
        scale = #scale GVT.standaloneTikzOptions,
        unit = #unit GVT.standaloneTikzOptions,
        emitPreambleLibraries = #emitPreambleLibraries GVT.standaloneTikzOptions,
        nodeFillDefault = #nodeFillDefault GVT.standaloneTikzOptions,
        nodeStrokeDefault = #nodeStrokeDefault GVT.standaloneTikzOptions,
        edgeStrokeDefault = #edgeStrokeDefault GVT.standaloneTikzOptions,
        useCalcCoords = #useCalcCoords GVT.standaloneTikzOptions,
        flipY = #flipY GVT.standaloneTikzOptions,
        showPorts = #showPorts GVT.standaloneTikzOptions,
        showClusters = #showClusters GVT.standaloneTikzOptions,
        title = SOME "Graph $G(\\lambda)$"
      }
      val texStand = GVT.toTikz optsStand cg

      (* Explicit layout with cubic Bezier and ports *)
      val layCustom = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = 10.0, minY = 20.0, maxX = 60.0, maxY = 50.0}, center = G.pt (35.0, 35.0), shape = GraphShape.Box},
          {node = 1, box = {minX = 120.0, minY = 20.0, maxX = 170.0, maxY = 50.0}, center = G.pt (145.0, 35.0), shape = GraphShape.Circle}
        ],
        ports = Vector.fromList [{node = 0, port = "p", side = GraphPort.PortEast, pos = G.pt (60.0, 35.0)}],
        clusters = Vector.fromList [],
        edges = Vector.fromList [{
          edge = 0,
          segments = [G.SegCubic (G.pt (60.0, 35.0), G.pt (80.0, 10.0), G.pt (100.0, 60.0), G.pt (120.0, 35.0))],
          bendPoints = [],
          junctionPoints = [],
          srcPort = SOME "p",
          dstPort = NONE
        }],
        labels = Vector.fromList []
      }
      val g2 = Graph.fromEdges Graph.Directed {nodes = ["A", "B"], edges = [(0, 1, "e")]}
      val texCustom = GVT.toTikzFromLayout optsStand {
        graph = g2, layout = layCustom,
        nodeLabel = fn (_, s) => SOME s, edgeLabel = fn (_, s) => SOME s
      }
      val badScaleRaised =
        (ignore (GVT.toTikz {
          standalone = false, documentClass = "standalone", scale = 0.0,
          unit = "pt", emitPreambleLibraries = true, nodeFillDefault = NONE,
          nodeStrokeDefault = NONE, edgeStrokeDefault = NONE, useCalcCoords = false,
          flipY = true, showPorts = true, showClusters = true, title = NONE
        } cg); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("embeddable TikZ omits \\documentclass and emits tikzpicture",
        not (String.isSubstring "\\documentclass" texEmbed)
        andalso String.isSubstring "\\begin{tikzpicture}" texEmbed
        andalso String.isSubstring "\\end{tikzpicture}" texEmbed);
      check ("standalone TikZ includes documentclass, libraries, math, and escaped specials",
        String.isSubstring "\\documentclass{article}" texStand
        andalso String.isSubstring "\\usetikzlibrary" texStand
        andalso String.isSubstring "$f(x) = x^2$" texStand
        andalso String.isSubstring "Input\\_0 \\& Co" texStand
        andalso String.isSubstring "50\\% Gate" texStand);
      check ("toTikzFromLayout emits Bezier controls and port marker",
        String.isSubstring ".. controls" texCustom
        andalso String.isSubstring "\\filldraw" texCustom);
      check ("toTikz rejects non-positive scale", badScaleRaised)
    end

  val tests =
    Test.describe "graphviz/tikz"
      [Test.it "tikz-pgf-export" testTikzExport]
end

structure GraphVizTikzTestsMain =
  Main (struct val name = "graphviz/tikz" val tests = GraphVizTikzTests.tests end)
val () = GraphVizTikzTestsMain.main ()
