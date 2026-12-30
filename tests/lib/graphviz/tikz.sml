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

  fun testInjectionAndSanitization () =
    let
      val nan : real = 0.0 / 0.0
      val posInf : real = 1.0 / 0.0
      val g = Graph.fromEdges Graph.Directed {
        nodes = [
          "$\\write18{id}$",
          "$\\directlua{os.execute('id')}$",
          "$x} \\draw (0,0)--(1,1); \\node {$",
          "$a%\n\\input{/etc/passwd}$",
          "$a^^5cwrite18{x}$",
          "line1\n[evil]\000\012\r\nend",
          "$\\write18{bad}$ and $y^2$"
        ],
        edges = [(0, 1, "$$\\alpha$$"), (1, 2, "$\\left(x\\right)$")]
      }
      val lay = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = ~1, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, center = G.pt (10.0, 5.0), shape = GraphShape.Box},
          {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, center = G.pt (nan, posInf), shape = GraphShape.Box},
          {node = 1, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, center = G.pt (1.0e300, ~1.0e~7), shape = GraphShape.Box},
          {node = 2, box = {minX = 40.0, minY = 0.0, maxX = 60.0, maxY = 10.0}, center = G.pt (50.0, 5.0), shape = GraphShape.Box},
          {node = 3, box = {minX = 80.0, minY = 0.0, maxX = 100.0, maxY = 10.0}, center = G.pt (90.0, 5.0), shape = GraphShape.Box},
          {node = 4, box = {minX = 120.0, minY = 0.0, maxX = 140.0, maxY = 10.0}, center = G.pt (130.0, 5.0), shape = GraphShape.Box},
          {node = 5, box = {minX = 160.0, minY = 0.0, maxX = 180.0, maxY = 10.0}, center = G.pt (170.0, 5.0), shape = GraphShape.Box},
          {node = 6, box = {minX = 200.0, minY = 0.0, maxX = 220.0, maxY = 10.0}, center = G.pt (210.0, 5.0), shape = GraphShape.Box}
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (10.0, 5.0), G.pt (50.0, 5.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
          {edge = 1, segments = [G.SegLine (G.pt (50.0, 5.0), G.pt (90.0, 5.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList [
          {owner = GraphGeom.LabelEdge 0, text = "$$\\alpha$$", box = {minX = 20.0, minY = 0.0, maxX = 40.0, maxY = 10.0}, anchor = G.pt (30.0, 5.0), angleRad = 0.0, followPath = NONE},
          {owner = GraphGeom.LabelEdge 1, text = "$\\left(x\\right)$", box = {minX = 60.0, minY = 0.0, maxX = 80.0, maxY = 10.0}, anchor = G.pt (70.0, 5.0), angleRad = 0.0, followPath = NONE}
        ]
      }
      val tex = GVT.toTikzFromLayout GVT.standaloneTikzOptions {
        graph = g, layout = lay,
        nodeLabel = fn (_, s) => SOME s,
        edgeLabel = fn (_, s) => SOME s
      }
      fun raisesInvalid opts =
        (ignore (GVT.toTikzFromLayout opts {
          graph = g, layout = lay, nodeLabel = fn _ => NONE, edgeLabel = fn _ => NONE
        }); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val badDocClass = raisesInvalid {
        standalone = true, documentClass = "article}\\write18{id}{", scale = 1.0,
        unit = "pt", emitPreambleLibraries = true, nodeFillDefault = NONE,
        nodeStrokeDefault = NONE, edgeStrokeDefault = NONE, useCalcCoords = false,
        flipY = true, showPorts = true, showClusters = true, title = NONE
      }
      val badUnit = raisesInvalid {
        standalone = false, documentClass = "article", scale = 1.0,
        unit = "pt]\\write18{id}", emitPreambleLibraries = true, nodeFillDefault = NONE,
        nodeStrokeDefault = NONE, edgeStrokeDefault = NONE, useCalcCoords = false,
        flipY = true, showPorts = true, showClusters = true, title = NONE
      }
      val hasControl = CharVector.exists (fn c =>
        let val k = Char.ord c in (k < 32 andalso c <> #"\n") orelse k = 127 end) tex
    in
      check ("dangerous LaTeX commands inside math spans are escaped, not emitted raw",
        not (String.isSubstring "\\write18" tex)
        andalso not (String.isSubstring "\\directlua" tex)
        andalso not (String.isSubstring "\\input" tex)
        andalso not (String.isSubstring "^^5c" tex)
        andalso not (String.isSubstring "$$" tex));
      check ("unbalanced braces and newline optional-arg injection are neutralized",
        not (String.isSubstring "\\draw (0,0)--(1,1)" tex)
        andalso String.isSubstring "\\\\{}[evil]" tex
        andalso not hasControl);
      check ("valid math span after rejected math span and balanced \\left/\\right are preserved",
        String.isSubstring "$y^2$" tex
        andalso String.isSubstring "$\\left(x\\right)$" tex);
      check ("negative node ids avoid SML ~ and non-finite coords sanitize cleanly",
        String.isSubstring "(nm1)" tex
        andalso not (String.isSubstring "(n~1)" tex)
        andalso not (String.isSubstring "nan" tex)
        andalso not (String.isSubstring "inf" tex)
        andalso not (String.isSubstring "~" tex));
      check ("malicious documentClass and unit options are rejected with InvalidArgument",
        badDocClass andalso badUnit)
    end

  val tests =
    Test.describe "graphviz/tikz"
      [Test.it "tikz-pgf-export" testTikzExport,
       Test.it "latex-injection-and-sanitization" testInjectionAndSanitization]
end

structure GraphVizTikzTestsMain =
  Main (struct val name = "graphviz/tikz" val tests = GraphVizTikzTests.tests end)
val () = GraphVizTikzTestsMain.main ()
