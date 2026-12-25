(* libraries: test/unit collections dot dot/graph graphviz graph draw font color geom2d viz dot/viz *)
(* Unit tests for DotViz: DOT -> GraphViz, HTML <TABLE>, record/Mrecord,
   ports/compasses, engines, arrowheads, renderDot, renderXdot, and
   toDotWithLayout round-trip. *)
structure DotVizTests =
struct
  val check = Expect.that
  structure G = Geom2d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun hasBox (Draw.Empty) = false
    | hasBox n =
        case Draw.bounds n of
          G.Box b => (#maxX b > #minX b) orelse (#maxY b > #minY b)
        | G.EmptyBox => false

  fun testHtmlToDrawTable () =
    let
      val htmlSrc =
        "<TABLE BORDER=\"1\" CELLBORDER=\"1\" CELLSPACING=\"2\" CELLPADDING=\"5\" STYLE=\"ROUNDED\" BGCOLOR=\"#f5f7fa\">"
        ^ "<TR><TD COLSPAN=\"2\" PORT=\"hdr\" BGCOLOR=\"#d0e2ff\" ALIGN=\"CENTER\"><B>Header</B></TD></TR>"
        ^ "<HR/>"
        ^ "<TR><TD ROWSPAN=\"2\" PORT=\"left\" VALIGN=\"TOP\"><FONT COLOR=\"#112233\" POINT-SIZE=\"12\">L</FONT></TD>"
        ^ "<VR/><TD PORT=\"r1\" SIDES=\"LTB\">R1</TD></TR>"
        ^ "<TR><TD PORT=\"r2\">R2</TD></TR>"
        ^ "</TABLE>"
      val tbl =
        case DotHtml.parse htmlSrc of
          DotHtml.Table t => t
        | _ => raise Fail "expected DotHtml.Table"
      val dt = DotViz.htmlToDrawTable {
        table = tbl,
        defaultFontSizePt = 10.0,
        defaultColor = Color.black,
        defaultFill = NONE,
        colorscheme = NONE
      }
      val book = FontBook.default ()
      val laid = DrawTable.layout {
        book = book,
        typeface = FontBook.latinModernPair,
        defaultSizePt = 10.0,
        table = dt
      }
    in
      check ("html table converts to 4 cells", List.length (#cells dt) = 4);
      check ("colspan and rowspan positions preserved",
             let
               val c0 = List.nth (#cells dt, 0)
               val c1 = List.nth (#cells dt, 1)
               val c2 = List.nth (#cells dt, 2)
               val c3 = List.nth (#cells dt, 3)
             in
               #colspan c0 = 2 andalso #rowspan c1 = 2
               andalso #row c2 = 1 andalso #col c2 = 1
               andalso #row c3 = 2 andalso #col c3 = 1
             end);
      check ("table rounded corners preserved", #cornerRadiusPt dt > 0.0);
      check ("DrawTable layout produces 4 named ports and positive bounds",
             List.length (#ports laid) = 4
             andalso #maxX (#bounds laid) > 0.0
             andalso #maxY (#bounds laid) > 0.0)
    end

  fun testFromDotClustersShapesPortsAndStyles () =
    let
      val book = FontBook.default ()
      val src =
        "digraph Pipeline {\n"
        ^ "  rankdir=LR;\n"
        ^ "  nodesep=0.35;\n"
        ^ "  ranksep=0.6;\n"
        ^ "  splines=polyline;\n"
        ^ "  overlap=prism;\n"
        ^ "  bgcolor=\"#ffffff\";\n"
        ^ "  label=\"Pipeline $\\\\lambda$\";\n"
        ^ "  subgraph cluster_0 {\n"
        ^ "    label=\"Frontend\";\n"
        ^ "    bgcolor=\"#eef4fc\";\n"
        ^ "    rec [shape=Mrecord, label=\"{in|<p>parse|out}\", style=filled, fillcolor=\"#ffffff\"];\n"
        ^ "    html [shape=plaintext, label=<<TABLE BORDER=\"1\"><TR><TD PORT=\"out\">AST</TD></TR></TABLE>>];\n"
        ^ "    rec:p -> html:out [arrowhead=odiamondnormal, arrowtail=dot, dir=both, arrowsize=1.2, style=dashed, penwidth=1.5, color=\"#2255aa\", label=\"ir\"];\n"
        ^ "  }\n"
        ^ "  subgraph cluster_1 {\n"
        ^ "    label=\"Backend\";\n"
        ^ "    emit [shape=hexagon, style=filled, colorscheme=blues5, fillcolor=2];\n"
        ^ "    { rank=same; emit; done; }\n"
        ^ "    done [shape=doublecircle];\n"
        ^ "  }\n"
        ^ "  html:e -> emit:w [weight=2.0, minlen=1, xlabel=\"lower\"];\n"
        ^ "  emit -> done [style=bold];\n"
        ^ "}\n"
      val ast = DotParse.parse src
      val diag = DotViz.fromDotWithBook book ast
      val cg = GraphViz.compile book diag
      val lay = #layout cg
      val sc = #scene cg
    in
      check ("compiled graph has 4 nodes and 3 edges",
             Vector.length (#nodes lay) = 4 andalso Vector.length (#edges lay) = 3);
      check ("clusters preserved", Vector.length (#clusters lay) >= 2);
      check ("LR rankdir places rec to the left of done",
             let
               val conv = DotGraph.toGraphWithMap ast
               val uRec = valOf (StringMap.find (#nameToNode conv, "rec"))
               val uDone = valOf (StringMap.find (#nameToNode conv, "done"))
               val ngRec = valOf (GraphGeom.findNode (lay, uRec))
               val ngDone = valOf (GraphGeom.findNode (lay, uDone))
             in
               #x (#center ngRec) < #x (#center ngDone)
             end);
      check ("ports resolved on layout", Vector.length (#ports lay) >= 2);
      check ("renderDot produces valid non-empty Draw.scene",
             #widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso hasBox (#root sc))
    end

  fun testLayoutEnginesAndRenderDot () =
    let
      val book = FontBook.default ()
      val engines = ["dot", "neato", "fdp", "sfdp", "twopi", "circo", "osage", "patchwork"]
      val allOk = List.all (fn eng =>
        let
          val src =
            "digraph G {\n"
            ^ "  layout=" ^ eng ^ ";\n"
            ^ "  a [shape=box, style=rounded, label=\"\\\\N\"];\n"
            ^ "  b [shape=diamond];\n"
            ^ "  c [shape=cylinder];\n"
            ^ "  a -> b -> c;\n"
            ^ "}\n"
          val sc = DotViz.renderDot book src
        in
          #widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso hasBox (#root sc)
        end) engines
      val undirSc = DotViz.renderDot book "graph U { layout=neato; splines=curved; a -- b -- c -- a; }"
    in
      check ("all 8 Graphviz layout engine names render cleanly", allOk);
      check ("undirected DOT graph renders cleanly",
             #widthPt undirSc > 0.0 andalso #heightPt undirSc > 0.0 andalso hasBox (#root undirSc))
    end

  fun testRenderXdot () =
    let
      val book = FontBook.default ()
      (* Real Graphviz 2.43.0 dot -Txdot output *)
      val xdotSrc =
        "digraph G {\n"
        ^ "  graph [_draw_=\"c 9 -#fffffe00 C 7 -#ffffff P 4 0 0 0 91 169 91 169 0 \", bb=\"0,0,169,91\", rankdir=LR, xdotversion=\"1.7\"];\n"
        ^ "  subgraph cluster_0 {\n"
        ^ "    graph [_draw_=\"c 7 -#000000 p 4 8 8 8 83 78 83 78 8 \", _ldraw_=\"F 14 11 -Times-Roman c 7 -#000000 T 43 67.8 0 11 1 -C \", bb=\"8,8,78,83\", label=C, lp=\"43,71.5\"];\n"
        ^ "    a [_draw_=\"c 7 -#000000 C 7 -#e0f0ff P 4 70 52 16 52 16 16 70 16 \", _ldraw_=\"F 14 11 -Times-Roman c 7 -#000000 T 43 30.3 0 10 1 -A \", fillcolor=\"#e0f0ff\", height=0.5, label=A, pos=\"43,34\", shape=box, style=filled, width=0.75];\n"
        ^ "  }\n"
        ^ "  b [_draw_=\"c 7 -#000000 e 142 34 27 18 \", _ldraw_=\"F 14 11 -Times-Roman c 7 -#000000 T 142 30.3 0 10 1 -b \", height=0.5, pos=\"142,34\", width=0.75];\n"
        ^ "  a -> b [_draw_=\"c 7 -#000000 B 4 70.25 34 80.82 34 93.18 34 104.6 34 \", _hdraw_=\"S 5 -solid c 7 -#000000 C 7 -#000000 P 3 104.73 37.5 114.73 34 104.73 30.5 \", _ldraw_=\"F 14 11 -Times-Roman c 7 -#000000 T 92.5 37.8 0 9 1 -e \", label=e, lp=\"92.5,41.5\", pos=\"e,114.73,34 70.25,34 80.817,34 93.184,34 104.6,34\"];\n"
        ^ "}\n"
      val sc = DotViz.renderXdotString book xdotSrc
      val scNoBb = DotViz.renderXdotString book
        "digraph S { a [xdot=\"c 7 -#000000 C 7 -#ffeedd E 50 50 20 12 L 2 10 10 90 90 S 6 -dashed b 4 0 0 10 20 30 20 40 0\"]; }"
    in
      check ("renderXdot preserves Graphviz bb dimensions (169 x 91)",
             approx (1.0e~6, #widthPt sc, 169.0) andalso approx (1.0e~6, #heightPt sc, 91.0));
      check ("renderXdot produces non-empty scene root", hasBox (#root sc));
      check ("renderXdot handles xdot attr without bb",
             #widthPt scNoBb > 0.0 andalso #heightPt scNoBb > 0.0 andalso hasBox (#root scNoBb))
    end

  fun testToDotWithLayoutRoundTrip () =
    let
      val book = FontBook.default ()
      val d =
        GraphViz.withClusterLabel (fn 0 => SOME "Group" | _ => NONE) (
          GraphViz.cluster "Group" (
            GraphViz.withNodeLabel (fn (_, s) => SOME s) (
              GraphViz.withEdgeLabel (fn (_, _) => SOME "step") (
                GraphViz.chain () ["Start", "Mid", "End"]))))
      val cg = GraphViz.compile book d
      val dotAst = DotViz.toDotWithLayout cg
      val dotText = DotPrint.toString dotAst
      val reparsed = DotParse.parse dotText
      val conv = DotGraph.toGraphWithMap reparsed
      val ga = #graphAttrs conv
      val nodesList = Graph.nodes (#graph conv)
      val edgesList = Graph.edges (#graph conv)
      val firstNa = #2 (hd nodesList)
      val firstEa = #data (#2 (hd edgesList))
      val xdotSc = DotViz.renderXdot book reparsed
      val undirCg = GraphViz.compile book (GraphViz.cycle () ["p", "q", "r"])
      val undirText = DotPrint.toString (DotViz.toDotWithLayout undirCg)
    in
      check ("emitted DOT has bb attribute", Option.isSome (#bb ga));
      check ("emitted nodes carry pos, width, height",
             Option.isSome (#pos firstNa)
             andalso Option.isSome (#width firstNa)
             andalso Option.isSome (#height firstNa));
      check ("emitted edges carry pos spline and lp",
             Option.isSome (#pos firstEa) andalso Option.isSome (#lp firstEa));
      check ("emitted DOT carries xdot attributes and re-renders via renderXdot",
             String.isSubstring "_draw_" dotText
             andalso String.isSubstring "xdotversion" dotText
             andalso #widthPt xdotSc > 0.0 andalso hasBox (#root xdotSc));
      check ("undirected compiled graph emits graph with -- edges",
             String.isSubstring " -- " undirText)
    end

  fun testEmptyGraph () =
    let
      val book = FontBook.default ()
      val sc = DotViz.renderDot book "digraph Empty {}"
      val xsc = DotViz.renderXdotString book "digraph Empty {}"
      val emptyCg = GraphViz.compile book (DotViz.fromDot (DotParse.parse "digraph Empty {}"))
      val dotBack = DotViz.toDotWithLayout emptyCg
    in
      check ("empty DOT renders cleanly", #widthPt sc > 0.0 andalso #heightPt sc > 0.0);
      check ("empty xdot renders cleanly", #widthPt xsc > 0.0 andalso #heightPt xsc > 0.0);
      check ("empty toDotWithLayout produces valid graph",
             length (#stmts dotBack) >= 1)
    end

  fun testToPanel () =
    let
      val book = FontBook.default ()
      val g1 = DotParse.parse "digraph A { rankdir=LR; a [shape=box]; a -> b; }"
      val g2 = DotParse.parse "graph B { x -- y -- z; }"
      val fig = VizFigure.row 10.0 [
        VizFigure.single (DotViz.toPanel g1),
        VizFigure.single (DotViz.toPanel g2)
      ]
      val comp = VizFigure.compile book fig
    in
      check ("DotViz.toPanel composes inside VizFigure.row with 2 panels and valid bounds",
             Vector.length (#panels comp) = 2
             andalso #widthPt (#scene comp) > 0.0
             andalso #heightPt (#scene comp) > 0.0
             andalso hasBox (#root (#scene comp))
             andalso #minX (#screenRectPt (Vector.sub (#panels comp, 1)))
                     > #maxX (#screenRectPt (Vector.sub (#panels comp, 0))))
    end

  val tests =
    Test.describe "dot/viz"
      [Test.it "html-to-draw-table" testHtmlToDrawTable,
       Test.it "from-dot-clusters-shapes-ports-styles" testFromDotClustersShapesPortsAndStyles,
       Test.it "layout-engines-and-render-dot" testLayoutEnginesAndRenderDot,
       Test.it "render-xdot" testRenderXdot,
       Test.it "to-dot-with-layout-roundtrip" testToDotWithLayoutRoundTrip,
       Test.it "empty-graph" testEmptyGraph,
       Test.it "to-panel" testToPanel]
end

structure DotVizTestsMain =
  Main (struct val name = "dot/viz" val tests = DotVizTests.tests end)
val () = DotVizTestsMain.main ()
