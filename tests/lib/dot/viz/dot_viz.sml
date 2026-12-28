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

  fun raisesDotCode (expected : DotError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code, ...} => code = expected
         | _ => false

  fun testHardeningAndDos () =
    let
      val book = FontBook.default ()
      (* 1. Huge HTML ROWSPAN/COLSPAN DoS bomb must not OOM or Overflow *)
      val hugeSpanHtml =
        "<TABLE><TR><TD ROWSPAN=\"1000000\" COLSPAN=\"1000000\">boom</TD></TR>"
        ^ "<TR><TD>next</TD></TR></TABLE>"
      val hugeSpanTbl =
        case DotHtml.parse hugeSpanHtml of
          DotHtml.Table t => t
        | _ => raise Fail "expected table"
      val dtBomb = DotViz.htmlToDrawTable {
        table = hugeSpanTbl,
        defaultFontSizePt = 10.0,
        defaultColor = Color.black,
        defaultFill = NONE,
        colorscheme = NONE
      }
      val spanSc = DotViz.renderDot book
        ("digraph G { a [shape=plaintext, label=<" ^ hugeSpanHtml ^ ">]; }")

      (* 2. Huge / negative / non-strict DOT attributes rejected cleanly *)
      val badAttrCases = [
        "digraph G { fontsize=\"1e308\"; a; }",
        "digraph G { fontsize=-5; a; }",
        "digraph G { nodesep=\"1e308\"; a -> b; }",
        "digraph G { nodesep=-1; a -> b; }",
        "digraph G { ranksep=\"1e308\"; a -> b; }",
        "digraph G { ranksep=-0.5; a -> b; }",
        "digraph G { a [width=\"1e308\"]; }",
        "digraph G { a [width=-2]; }",
        "digraph G { a [height=\"1e308\"]; }",
        "digraph G { a [height=-1]; }",
        "digraph G { a [penwidth=\"1e308\"]; }",
        "digraph G { a [penwidth=-1]; }",
        "digraph G { a [pos=\"1e308,0!\"]; }",
        "digraph G { a [pos=\"not_a_pos!\"]; }",
        "digraph G { a -> b [weight=\"1e308\"]; }",
        "digraph G { a -> b [weight=-1]; }",
        "digraph G { a -> b [minlen=10000]; }",
        "digraph G { a -> b [minlen=-1]; }",
        "digraph G { a -> b [arrowsize=\"1e308\"]; }",
        "digraph G { a -> b [arrowsize=-2]; }",
        "digraph G { a [shape=polygon, sides=999999999999999999999999999]; }",
        "digraph G { a [shape=polygon, sides=1000000]; }",
        "digraph G { a [shape=polygon, sides=\"~5\"]; }",
        "digraph G { a [shape=polygon, sides=\"4px\"]; }",
        "digraph G { a [shape=polygon, skew=\"1.e2\"]; }",
        "digraph G { a [shape=polygon, skew=\"~1.0\"]; }",
        "digraph G { a [shape=polygon, skew=\"1.5abc\"]; }"
      ]
      val allBadAttrsRejected = List.all (fn src =>
        raisesDotCode (DotError.AttrError, fn () => DotViz.fromDot (DotParse.parse src))) badAttrCases

      (* Valid polygon trailing dot "2." succeeds *)
      val validPolyOk =
        let val sc = DotViz.renderDot book "digraph G { a [shape=polygon, sides=5, skew=\"2.\", orientation=\"45.\"]; }"
        in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end

      (* 3. Record unbalanced braces and complexity limits *)
      val unbalScTb = DotViz.renderDot book "digraph G { a [shape=record, label=\"{x|y\"]; b [shape=record, label=\"p|q}\"]; a -> b; }"
      val unbalScLr = DotViz.renderDot book "digraph G { rankdir=LR; a [shape=Mrecord, label=\"{x|y\"]; b [shape=Mrecord, label=\"p|q}\"]; a -> b; }"

      fun repeatStr (n : int, s : string) : string =
        String.concat (List.tabulate (n, fn _ => s))
      val deepRecordRejected =
        raisesDotCode (DotError.LimitExceeded, fn () =>
          DotViz.fromDot (DotParse.parse ("digraph G { a [shape=record, label=\"" ^ repeatStr (70, "{") ^ "x\"]; }")))
      val wideRecordRejected =
        raisesDotCode (DotError.LimitExceeded, fn () =>
          DotViz.fromDot (DotParse.parse ("digraph G { a [shape=record, label=\"" ^ repeatStr (1100, "a|") ^ "z\"]; }")))
      val hugePortRejected =
        raisesDotCode (DotError.LimitExceeded, fn () =>
          DotViz.fromDot (DotParse.parse ("digraph G { a -> b [tailport=\"" ^ repeatStr (300, "p") ^ "\"]; }")))
      val hugeArrowRejected =
        raisesDotCode (DotError.LimitExceeded, fn () =>
          DotViz.fromDot (DotParse.parse ("digraph G { a -> b [arrowhead=\"" ^ repeatStr (300, "o") ^ "normal\"]; }")))

      (* 4. Deep programmatic subgraph AST rejected in both fromDot and renderXdot *)
      fun makeDeepSub (0 : int) : DotAst.stmt = DotAst.NodeStmt {node = DotAst.simpleNode "leaf", attrs = []}
        | makeDeepSub d = DotAst.SubgraphStmt (DotAst.Subgraph {id = NONE, stmts = [makeDeepSub (d - 1)]})
      val deepAst : DotAst.graph = {
        strict = false, kind = DotAst.DigraphKind, id = SOME (DotAst.Ident "Deep"),
        stmts = [makeDeepSub 140]
      }
      val deepFromDotRejected = raisesDotCode (DotError.LimitExceeded, fn () => DotViz.fromDot deepAst)
      val deepXdotRejected = raisesDotCode (DotError.LimitExceeded, fn () => DotViz.renderXdot book deepAst)

      (* 5. renderXdot strict validation and exact bb preservation *)
      val badXdotCases = [
        "digraph G { graph [bb=\"100,100,0,0\", _draw_=\"c 7 -#000000 e 50 50 10 10\"]; }",
        "digraph G { graph [bb=\"bad_rect\", _draw_=\"c 7 -#000000 e 50 50 10 10\"]; }"
      ]
      val badXdotBbRejected = List.all (fn src =>
        raisesDotCode (DotError.AttrError, fn () => DotViz.renderXdotString book src)) badXdotCases

      val badXdotOps = [
        "digraph G { a [_draw_=\"S 16 -setlinewidth(~2) c 7 -#000000 e 20 20 10 10\"]; }",
        "digraph G { a [_draw_=\"S 17 -setlinewidth(2px) c 7 -#000000 e 20 20 10 10\"]; }",
        "digraph G { a [_draw_=\"S 18 -setlinewidth(1.e5) c 7 -#000000 e 20 20 10 10\"]; }",
        "digraph G { a [_draw_=\"c 7 -#000000 e 1e308 20 10 10\"]; }",
        "digraph G { a [_draw_=\"F 1e308 11 -Times-Roman c 7 -#000000 T 10 10 0 10 1 -a\"]; }"
      ]
      val badXdotOpRejected = List.all (fn src =>
        raisesDotCode (DotError.XdotError, fn () => DotViz.renderXdotString book src)) badXdotOps

      val xdotBbExact =
        let
          val sc = DotViz.renderXdotString book
            "digraph G { graph [bb=\"0,0,100,90\"]; a [_draw_=\"S 16 -setlinewidth(2.) c 7 -#000000 F 10 11 -Times-Roman T 50 85 0 20 2 -hi\"]; }"
        in
          approx (1.0e~6, #widthPt sc, 100.0) andalso approx (1.0e~6, #heightPt sc, 90.0)
        end
    in
      check ("huge HTML rowspan/colspan finishes cleanly with 2 cells",
             List.length (#cells dtBomb) = 2 andalso #widthPt spanSc > 0.0);
      check ("all huge/negative/non-strict/overflowing DOT attrs rejected with AttrError", allBadAttrsRejected);
      check ("valid polygon trailing-dot attrs parse cleanly", validPolyOk);
      check ("unbalanced record braces render cleanly in TB and LR",
             #widthPt unbalScTb > 0.0 andalso #widthPt unbalScLr > 0.0);
      check ("deep/wide record labels and huge port/arrow names rejected with LimitExceeded",
             deepRecordRejected andalso wideRecordRejected andalso hugePortRejected andalso hugeArrowRejected);
      check ("deeply nested subgraph AST rejected in fromDot and renderXdot",
             deepFromDotRejected andalso deepXdotRejected);
      check ("renderXdot rejects inverted/malformed bb and invalid ops/setlinewidth",
             badXdotBbRejected andalso badXdotOpRejected);
      check ("renderXdot honors explicit bb without expanding past it for edge text", xdotBbExact)
    end

  fun testCorrectnessDotFeatures () =
    let
      val book = FontBook.default ()

      (* 1. Single-pass label escaping: \N, \G, \E, \T, \H, \\n (no double unescape!), \\lambda *)
      val escSrc =
        "digraph MyG {\n"
        ^ "  foo [label=\"\\N|\\G|\\\\n\"];\n"
        ^ "  bar [label=\"line1\\lline2\\rline3\"];\n"
        ^ "  foo -> bar [label=\"\\E:\\T->\\H\"];\n"
        ^ "}\n"
      val escCg = GraphViz.compile book (DotViz.fromDotWithBook book (DotParse.parse escSrc))
      val escLabels = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) => #text lg :: acc) [] (#labels (#layout escCg))
      val hasFooLbl = List.exists (fn s => s = "foo|MyG|\\n") escLabels
      val hasBarLbl = List.exists (fn s => s = "line1\nline2\nline3") escLabels
      val hasEdgeLbl = List.exists (fn s => s = "foo->bar:foo->bar") escLabels

      val undirEscCg = GraphViz.compile book (DotViz.fromDotWithBook book
        (DotParse.parse "graph U { x -- y [label=\"\\E\"]; }"))
      val undirHasLbl = Vector.exists (fn lg : GraphGeom.label_geom => #text lg = "x--y") (#labels (#layout undirEscCg))

      (* 2. weight / minlen / constraint=false honored even WITHOUT ports *)
      val minlenAst = DotParse.parse "digraph G { a -> b [minlen=3, weight=5]; a -> c [minlen=1]; }"
      val minlenConv = DotGraph.toGraphWithMap minlenAst
      val minlenCg = GraphViz.compile book (DotViz.fromDotWithBook book minlenAst)
      val uB = valOf (StringMap.find (#nameToNode minlenConv, "b"))
      val uC = valOf (StringMap.find (#nameToNode minlenConv, "c"))
      val ngB = valOf (GraphGeom.findNode (#layout minlenCg, uB))
      val ngC = valOf (GraphGeom.findNode (#layout minlenCg, uC))

      val unconAst = DotParse.parse "digraph G { a -> b; a -> c [constraint=false]; }"
      val unconConv = DotGraph.toGraphWithMap unconAst
      val unconCg = GraphViz.compile book (DotViz.fromDotWithBook book unconAst)
      val uA2 = valOf (StringMap.find (#nameToNode unconConv, "a"))
      val uB2 = valOf (StringMap.find (#nameToNode unconConv, "b"))
      val uC2 = valOf (StringMap.find (#nameToNode unconConv, "c"))
      val ngA2 = valOf (GraphGeom.findNode (#layout unconCg, uA2))
      val ngB2 = valOf (GraphGeom.findNode (#layout unconCg, uB2))
      val ngC2 = valOf (GraphGeom.findNode (#layout unconCg, uC2))

      val unconConnAst = DotParse.parse "digraph G { a -> b; b -> c; a -> d; c -> d [constraint=false]; }"
      val unconConnConv = DotGraph.toGraphWithMap unconConnAst
      val unconConnCg = GraphViz.compile book (DotViz.fromDotWithBook book unconConnAst)
      val ngCB3 = valOf (GraphGeom.findNode (#layout unconConnCg, valOf (StringMap.find (#nameToNode unconConnConv, "b"))))
      val ngCC3 = valOf (GraphGeom.findNode (#layout unconConnCg, valOf (StringMap.find (#nameToNode unconConnConv, "c"))))
      val ngCD3 = valOf (GraphGeom.findNode (#layout unconConnCg, valOf (StringMap.find (#nameToNode unconConnConv, "d"))))

      val unconCycAst = DotParse.parse "digraph G { a -> b; b -> c; c -> a [constraint=false]; }"
      val unconCycConv = DotGraph.toGraphWithMap unconCycAst
      val unconCycCg = GraphViz.compile book (DotViz.fromDotWithBook book unconCycAst)
      val ngCA4 = valOf (GraphGeom.findNode (#layout unconCycCg, valOf (StringMap.find (#nameToNode unconCycConv, "a"))))
      val ngCB4 = valOf (GraphGeom.findNode (#layout unconCycCg, valOf (StringMap.find (#nameToNode unconCycConv, "b"))))
      val ngCC4 = valOf (GraphGeom.findNode (#layout unconCycCg, valOf (StringMap.find (#nameToNode unconCycConv, "c"))))

      (* 3. compound=true with ltail/lhead clips edge to cluster boundaries *)
      val compSrc =
        "digraph G {\n"
        ^ "  compound=true;\n"
        ^ "  subgraph cluster_0 { a; b; a -> b; }\n"
        ^ "  subgraph cluster_1 { c; d; c -> d; }\n"
        ^ "  a -> d [ltail=cluster_0, lhead=cluster_1];\n"
        ^ "}\n"
      val compCg = GraphViz.compile book (DotViz.fromDotWithBook book (DotParse.parse compSrc))
      val compLay = #layout compCg
      val crossEdge = valOf (GraphGeom.findEdge (compLay, 2))
      val crossStart = G.segmentStart (List.hd (#segments crossEdge))
      val crossEnd = G.segmentEnd (List.last (#segments crossEdge))
      val c0Box = #box (valOf (GraphGeom.findCluster (compLay, 1)))
      val c1Box = #box (valOf (GraphGeom.findCluster (compLay, 2)))
      fun onBoxBoundary (p : G.point, b : G.box) : bool =
        let
          val dx = Real.min (Real.abs (#x p - #minX b), Real.abs (#x p - #maxX b))
          val dy = Real.min (Real.abs (#y p - #minY b), Real.abs (#y p - #maxY b))
        in
          Real.min (dx, dy) <= 2.5
        end

      (* 4. concentrate=true merges parallel and antiparallel edges *)
      val concDiag = DotViz.fromDot (DotParse.parse "digraph G { concentrate=true; a -> b; b -> a; a -> b; }")
      val concEdges = Graph.edges (GraphViz.graphOf concDiag)
      val concMergedOk =
        List.length concEdges = 1
        andalso #dir (#data (#2 (hd concEdges))) = SOME DotAttr.DirBoth

      (* 5. pos="x,y!" pinned coordinates honored on directed graphs *)
      val pinAst = DotParse.parse "digraph G { a [pos=\"0,0!\"]; b [pos=\"200,0!\"]; c [pos=\"100,150!\"]; a -> b -> c; }"
      val pinConv = DotGraph.toGraphWithMap pinAst
      val pinCg = GraphViz.compile book (DotViz.fromDotWithBook book pinAst)
      val ngPA = valOf (GraphGeom.findNode (#layout pinCg, valOf (StringMap.find (#nameToNode pinConv, "a"))))
      val ngPB = valOf (GraphGeom.findNode (#layout pinCg, valOf (StringMap.find (#nameToNode pinConv, "b"))))
      val ngPC = valOf (GraphGeom.findNode (#layout pinCg, valOf (StringMap.find (#nameToNode pinConv, "c"))))

      (* 6. Non-cluster named subgraph is NOT treated as a visual cluster *)
      val nonClusCg = GraphViz.compile book (DotViz.fromDotWithBook book
        (DotParse.parse "digraph G { subgraph helper { rank=same; a; b; } a -> c; b -> c; }"))

      (* 7. style=invis hides node and edge labels *)
      val invisCg = GraphViz.compile book (DotViz.fromDotWithBook book
        (DotParse.parse "digraph G { a [style=invis, label=\"secret\"]; b; a -> b [style=invis, label=\"hidden\"]; }"))
      val invisNoSecret =
        not (Vector.exists (fn lg : GraphGeom.label_geom =>
          #text lg = "secret" orelse #text lg = "hidden") (#labels (#layout invisCg)))

      (* 8. HSV color, colorlist, graph colorscheme inherited into HTML table, dir=back export *)
      val colSc = DotViz.renderDot book
        ("digraph G { colorscheme=blues5; "
         ^ "a [color=\"0.6,0.8,0.9\", fillcolor=\"red;0.5:blue;0.5\", style=filled]; "
         ^ "b [shape=plaintext, label=<<TABLE><TR><TD BGCOLOR=\"3\">ok</TD></TR></TABLE>>]; "
         ^ "a -> b [dir=back]; }")
      val backCg = GraphViz.compile book (DotViz.fromDotWithBook book
        (DotParse.parse "digraph G { a -> b [dir=back]; }"))
      val backTxt = DotPrint.toString (DotViz.toDotWithLayout backCg)

      (* 9. toDotWithLayout handles huge/non-finite coords without Overflow/~ /nan/inf and preserves nested clusters *)
      val nanVal = 0.0 / 0.0
      val badLay = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 1.0e12, maxY = 20.0},
           center = G.pt (5.0e11, nanVal), shape = GraphShape.Box}
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [
          {cluster = 1, box = {minX = 0.0, minY = 0.0, maxX = 200.0, maxY = 200.0}, labelPos = NONE},
          {cluster = 2, box = {minX = 10.0, minY = 10.0, maxX = 100.0, maxY = 100.0}, labelPos = NONE}
        ],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val synthCg : GraphViz.compiled_graph = {
        scene = {widthPt = 200.0, heightPt = 200.0, background = SOME Color.white, root = Draw.Empty},
        layout = badLay,
        metrics = #metrics backCg,
        view = #view backCg,
        hits = Vector.fromList [],
        spatialIndex = #spatialIndex backCg
      }
      val synthDot = DotViz.toDotWithLayout synthCg
      val synthTxt = DotPrint.toString synthDot
      val synthHasNestedCluster =
        let
          fun hasNestedSub (DotAst.SubgraphStmt (DotAst.Subgraph {stmts, ...})) =
                List.exists (fn DotAst.SubgraphStmt _ => true | _ => false) stmts
            | hasNestedSub _ = false
        in
          List.exists hasNestedSub (#stmts synthDot)
        end
    in
      check ("single-pass escaping expands \\N, \\G, \\E, \\T, \\H, \\l, \\r without double-unescaping \\\\n",
             hasFooLbl andalso hasBarLbl andalso hasEdgeLbl andalso undirHasLbl);
      check ("minlen=3 places b strictly below c even without ports",
             #y (#center ngB) > #y (#center ngC) + 1.0);
      check ("constraint=false leaves c on same rank as a while still routing both edges",
             approx (1.0, #y (#center ngC2), #y (#center ngA2))
             andalso #y (#center ngB2) > #y (#center ngA2) + 1.0
             andalso Vector.length (#edges (#layout unconCg)) = 2);
      check ("constraint=false on connected cross-edge keeps d aligned with b above c",
             approx (1.0, #y (#center ngCD3), #y (#center ngCB3))
             andalso #y (#center ngCC3) > #y (#center ngCD3) + 1.0
             andalso Vector.length (#edges (#layout unconConnCg)) = 4);
      check ("constraint=false on back-edge preserves a -> b -> c rank order and routes all 3 edges",
             #y (#center ngCB4) > #y (#center ngCA4) + 1.0
             andalso #y (#center ngCC4) > #y (#center ngCB4) + 1.0
             andalso Vector.length (#edges (#layout unconCycCg)) = 3);
      check ("compound=true with ltail/lhead clips cross-cluster edge to cluster boxes",
             onBoxBoundary (crossStart, c0Box) andalso onBoxBoundary (crossEnd, c1Box));
      check ("concentrate=true merges parallel and antiparallel edges into single dir=both edge",
             concMergedOk);
      check ("pos=\"x,y!\" pinned coords honored on directed graphs (b right of a, c above a/b)",
             #x (#center ngPB) > #x (#center ngPA) + 10.0
             andalso #y (#center ngPC) < #y (#center ngPA) - 10.0);
      check ("non-cluster named subgraph does not draw a visual cluster",
             Vector.length (#clusters (#layout nonClusCg)) = 0);
      check ("style=invis suppresses node and edge labels", invisNoSecret);
      check ("HSV, colorlists, inherited HTML colorscheme render cleanly",
             #widthPt colSc > 0.0 andalso #heightPt colSc > 0.0);
      check ("toDotWithLayout preserves directedness for dir=back edges and emits no SML ~",
             String.isSubstring "digraph" backTxt
             andalso String.isSubstring " -> " backTxt
             andalso not (String.isSubstring "~" backTxt));
      check ("toDotWithLayout handles huge/NaN coords without Overflow/nan/inf/~ and nests enclosing clusters",
             synthHasNestedCluster
             andalso not (String.isSubstring "~" synthTxt)
             andalso not (String.isSubstring "nan" synthTxt)
             andalso not (String.isSubstring "inf" synthTxt))
    end

  val tests =
    Test.describe "dot/viz"
      [Test.it "html-to-draw-table" testHtmlToDrawTable,
       Test.it "from-dot-clusters-shapes-ports-styles" testFromDotClustersShapesPortsAndStyles,
       Test.it "layout-engines-and-render-dot" testLayoutEnginesAndRenderDot,
       Test.it "render-xdot" testRenderXdot,
       Test.it "to-dot-with-layout-roundtrip" testToDotWithLayoutRoundTrip,
       Test.it "empty-graph" testEmptyGraph,
       Test.it "to-panel" testToPanel,
       Test.it "hardening-and-dos" testHardeningAndDos,
       Test.it "correctness-dot-features" testCorrectnessDotFeatures]
end

structure DotVizTestsMain =
  Main (struct val name = "dot/viz" val tests = DotVizTests.tests end)
val () = DotVizTestsMain.main ()
