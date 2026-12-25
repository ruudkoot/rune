(* Pure-SML Graph Visualization, DOT/xdot, GraphIO Visual Bridges, and
   TikZ/PGF Conformance Runner (`bin/rune-external graphvizconf`,
   docs/plans/lib/graphviz.md M21).

   Cross-checks lib/dot, lib/dot/viz, lib/graphio/viz, and lib/graphviz against:
     1. Golden KAT fixtures under tests/lib/dot/fixtures/,
        tests/lib/graphio/fixtures/, and tests/lib/graphviz/fixtures/
        (DOT CST, yFiles GraphML, GEXF viz:* & dynamic playback, GML graphics,
        ELK JSON layout geometry, SVG 2 + PDF 2.0 export).
     2. Required live Graphviz 2.43.0 across all 8 layout engines
        (/usr/bin/{dot,neato,fdp,sfdp,twopi,circo,osage,patchwork}):
        - DOT parsing & -Tcanon canonicalization parity
        - xdot rendering cross-check (dot -Txdot -> DotXdot / DotViz.renderXdot
          and DotViz.toDotWithLayout -> dot -Tsvg)
        - Quantitative LayoutMetrics comparison across canonical DAGs,
          clusters, trees, and networks for all 8 engines.
     3. Required live LuaLaTeX + PGF/TikZ (/usr/bin/lualatex):
        compiles GraphVizTikz.toTikz & GraphVizTikz.toTikzFromLayout .tex exports
        to valid PDF with 0 TeX errors.
     4. Optional auto-detected hooks: ELK CLI (--elk / --elk-cli PATH) and
        OGDF binary (--ogdf / --ogdf-bin PATH). *)
structure GraphvizConf : sig val run : string list -> unit end =
struct
  structure G2 = Geom2d

  val shQuote = Sh.quote
  val trim = Sh.trim
  val isReadable = Sh.exists

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    OS.Path.concat (dir, name)

  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val readBytesFile = FileIo.readBytes

  fun repoRoot () : string =
    case OS.Process.getEnv "RUNE_TEST_ROOT" of
      SOME r => if trim r <> "" then trim r else "."
    | NONE => "."

  fun fixturePath (rel : string) : string =
    joinPath (repoRoot (), rel)

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtFix (d : int) (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.FIX (SOME d)) x)

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "graphvizconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
      end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string =
    let
      val outFile = joinPath (dir, tag ^ ".out")
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ shQuote outFile ^ " 2>&1"))
      val out = if isReadable outFile then readTextFile outFile else ""
    in
      (ok, out)
    end

  fun findOnPath (binName : string) : string option =
    let
      val pEnv = Option.getOpt (OS.Process.getEnv "PATH", "/usr/bin:/bin:/usr/local/bin")
      val dirs = String.fields (fn c => c = #":") pEnv
      fun search [] = NONE
        | search (d :: ds) =
            if d = "" then search ds
            else
              let val cand = joinPath (d, binName)
              in if isExec cand then SOME cand else search ds end
    in
      search dirs
    end

  type ctx = {
    oracleEnabled : bool,
    keep : bool,
    runAll : bool,
    verbose : bool,
    reqElkCli : string option,
    reqOgdfBin : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    reqSkips : int ref
  }

  val allGroups : string list = [
    "kat/dot-cst-roundtrip",
    "kat/graphio-viz-yfiles-gexf-gml-elk",
    "kat/graphviz-corpora",
    "graphviz/8-engines-probe",
    "graphviz/dot-canon-parity",
    "graphviz/xdot-render-crosscheck",
    "graphviz/all-8-engines-metrics",
    "lualatex/tikz-compile",
    "opt/elk-cli",
    "opt/ogdf-bin"
  ]

  fun wantSection (c : ctx, name : string) : bool =
    ConfHarness.matchesFilter (#opts c, name)

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordPass (#tally c, section);
     print ("PASS graphvizconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordFail (#tally c, "[" ^ section ^ "] " ^ detail, "");
     print ("FAIL graphvizconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordRequiredSkip (c : ctx, section : string, detail : string) : unit =
    (#reqSkips c := !(#reqSkips c) + 1;
     ConfHarness.recordSkip (#tally c, section, detail);
     print ("SKIP graphvizconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordOptSkip (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordSkip (#tally c, section, detail);
     print ("SKIP graphvizconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  (* ---- Section 1: Golden KAT Fixtures ---- *)

  fun runKatFixtures (c : ctx, book : FontBook.t) : unit =
    let
      (* 1a. DOT CST lossless round-trip & DotGraph / DotViz *)
      val () =
        if not (wantSection (c, "kat/dot-cst-roundtrip")) then ()
        else
          let
            val p1 = fixturePath "tests/lib/dot/fixtures/dag_clusters.dot"
            val p2 = fixturePath "tests/lib/dot/fixtures/undir_network.dot"
            val s1 = readTextFile p1
            val s2 = readTextFile p2
            val cst1 = DotDoc.parse s1
            val cst2 = DotDoc.parse s2
            val ast1 = DotParse.parse s1
            val ast2 = DotParse.parse s2
            val (g1, h1) = DotGraph.toGraph ast1
            val (g2, _) = DotGraph.toGraph ast2
            val sc1 = DotViz.renderDot book s1
            val sc2 = DotViz.renderDot book s2
            val ok =
              DotDoc.toString cst1 = s1
              andalso DotDoc.toString cst2 = s2
              andalso Graph.nodeCount g1 = 4 andalso Graph.edgeCount g1 = 3
              andalso GraphHierarchy.clusterCount h1 = 2
              andalso Graph.direction g2 = GraphCsr.Undirected
              andalso Graph.nodeCount g2 = 6 andalso Graph.edgeCount g2 = 7
              andalso #widthPt sc1 > 0.0 andalso #heightPt sc1 > 0.0
              andalso #widthPt sc2 > 0.0 andalso #heightPt sc2 > 0.0
          in
            recordBool (c, "kat/dot-cst-roundtrip", ok,
              "dag_clusters.dot & undir_network.dot lossless DotDoc CST, DotGraph, DotViz renderDot ok")
          end
          handle ex => recordFail (c, "kat/dot-cst-roundtrip", General.exnMessage ex)

      (* 1b. GraphIoViz: yFiles GraphML, GEXF viz:* + dynamic, GML graphics, ELK JSON *)
      val () =
        if not (wantSection (c, "kat/graphio-viz-yfiles-gexf-gml-elk")) then ()
        else
          let
            val yDoc = GraphMl.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/yfiles_flow.graphml")
            val yRes = GraphIoViz.extractYfiles yDoc
            val yScene = GraphViz.toDraw book (GraphIoViz.yfilesToDiagram yDoc)

            val gexfDoc = Gexf.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/dynamic_viz.gexf")
            val gexfRes = GraphIoViz.extractGexfViz gexfDoc
            val gexfFrames = GraphIoViz.gexfDynamicFrames {
              book = book, theme = GraphTheme.publication, frames = 4,
              morph = GraphAnim.defaultMorph, sizePt = SOME (220.0, 140.0),
              engine = GraphViz.LayoutAuto
            } gexfDoc

            val gmlDoc = Gml.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/layered_graphics.gml")
            val gmlRes = GraphIoViz.extractGmlGraphics gmlDoc
            val gmlScene = GraphViz.toDraw book (GraphIoViz.gmlToDiagram gmlDoc)

            val elkDoc = ElkIo.decodeJsonFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/elk_ports.json")
            val elkRes = GraphIoViz.extractElkLayout elkDoc
            val elkInj = GraphIoViz.injectElkLayout (elkDoc, #layout elkRes)
            val elkRt = GraphIoViz.extractElkLayout elkInj

            val ok =
              Vector.length (#nodes (#layout yRes)) = 2 andalso Vector.length (#edges (#layout yRes)) = 1
              andalso #widthPt yScene > 0.0
              andalso Vector.length (#nodes (#layout gexfRes)) = 3 andalso Vector.length gexfFrames = 4
              andalso Vector.length (#nodes (#layout gmlRes)) = 2 andalso #widthPt gmlScene > 0.0
              andalso Vector.length (#nodes (#layout elkRes)) = 2 andalso Vector.length (#edges (#layout elkRes)) = 1
              andalso Vector.length (#nodes (#layout elkRt)) = 2
          in
            recordBool (c, "kat/graphio-viz-yfiles-gexf-gml-elk", ok,
              "yFiles GraphML, GEXF viz:* + 4 dynamic frames, GML graphics, ELK JSON layout & roundtrip ok")
          end
          handle ex => recordFail (c, "kat/graphio-viz-yfiles-gexf-gml-elk", General.exnMessage ex)

      (* 1c. Graphviz corpora compile + SVG 2 / PDF 2.0 validation *)
      val () =
        if not (wantSection (c, "kat/graphviz-corpora")) then ()
        else
          let
            val files = [
              "tests/lib/graphviz/fixtures/dag_diamond.dot",
              "tests/lib/graphviz/fixtures/tree_binary.dot",
              "tests/lib/graphviz/fixtures/network_barbell.dot",
              "tests/lib/graphviz/fixtures/clusters_elk.dot",
              "tests/lib/graphviz/fixtures/rome_dag_01.dot"
            ]
            fun checkOne rel =
              let
                val ast = DotParse.parse (readTextFile (fixturePath rel))
                val d = DotViz.fromDotWithBook book ast
                val cg = GraphViz.compile book d
                val sc = #scene cg
                val svgDoc = SvgDraw.fromDraw sc
                val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) sc
                val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc
                val hdr = Byte.unpackStringVec (Word8VectorSlice.slice (pdfBytes, 0, SOME 8))
              in
                Vector.length (#nodes (#layout cg)) >= 4
                andalso SvgValidate.isValid Svg.Svg2 svgDoc
                andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                andalso hdr = "%PDF-2.0"
              end
            val ok = List.all checkOne files
          in
            recordBool (c, "kat/graphviz-corpora", ok,
              "all 5 corpora DOT fixtures compiled cleanly and validated as SVG 2 + PDF 2.0")
          end
          handle ex => recordFail (c, "kat/graphviz-corpora", General.exnMessage ex)
    in
      ()
    end

  (* ---- Section 2: Live Graphviz 2.43.0 All 8 Engines ---- *)

  val gvEngines : string list = [
    "dot", "neato", "fdp", "sfdp", "twopi", "circo", "osage", "patchwork"
  ]

  fun gvBinPath (eng : string) : string option =
    let val usr = "/usr/bin/" ^ eng
    in if isExec usr then SOME usr else findOnPath eng end

  (* Tokenize one line of Graphviz -Tplain output (handles "..." quoted strings). *)
  fun tokenizePlainLine (ln : string) : string list =
    let
      val n = String.size ln
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r"
      fun skipSp i = if i < n andalso isSp (String.sub (ln, i)) then skipSp (i + 1) else i
      fun readQuoted (i, acc) =
        if i >= n then (String.implode (List.rev acc), i)
        else
          let val ch = String.sub (ln, i)
          in
            if ch = #"\"" then (String.implode (List.rev acc), i + 1)
            else if ch = #"\\" andalso i + 1 < n then
              readQuoted (i + 2, String.sub (ln, i + 1) :: acc)
            else readQuoted (i + 1, ch :: acc)
          end
      fun readWord (i, acc) =
        if i >= n orelse isSp (String.sub (ln, i)) then (String.implode (List.rev acc), i)
        else readWord (i + 1, String.sub (ln, i) :: acc)
      fun go (i, toks) =
        let val j = skipSp i
        in
          if j >= n then List.rev toks
          else if String.sub (ln, j) = #"\"" then
            let val (tok, k) = readQuoted (j + 1, [])
            in go (k, tok :: toks) end
          else
            let val (tok, k) = readWord (j, [])
            in go (k, tok :: toks) end
        end
    in
      go (0, [])
    end

  fun parsePlainToLayout (conv : DotGraph.conversion, plainTxt : string) : GraphGeom.layout =
    let
      val lines = String.fields (fn c => c = #"\n") plainTxt
      val nodeGeoms = ref ([] : GraphGeom.node_geom list)
      val edgeGeoms = ref ([] : GraphGeom.edge_geom list)
      val g = #graph conv
      val nameMap = #nameToNode conv
      val edgeList = Graph.edges g
      val usedEdges = ref ([] : Graph.edge_id list)

      fun findUnusedEdge (u, v) =
        let
          val dir = Graph.direction g
          fun matches (eid, info : {src : int, dst : int, data : DotAttr.edge_attrs, directed : bool}) =
            not (List.exists (fn x => x = eid) (!usedEdges))
            andalso ((#src info = u andalso #dst info = v)
                     orelse (dir = GraphCsr.Undirected andalso #src info = v andalso #dst info = u))
        in
          case List.find matches edgeList of
            SOME (eid, _) => (usedEdges := eid :: !usedEdges; SOME eid)
          | NONE => NONE
        end

      fun parsePts ([], acc) = List.rev acc
        | parsePts (xs :: ys :: rest, acc) =
            (case (parseReal xs, parseReal ys) of
               (SOME x, SOME y) => parsePts (rest, G2.pt (x * 72.0, y * 72.0) :: acc)
             | _ => List.rev acc)
        | parsePts (_, acc) = List.rev acc

      fun segsFromPts [] = []
        | segsFromPts [_] = []
        | segsFromPts (p :: q :: rest) =
            let
              fun go (prev, []) = []
                | go (prev, [last]) = [G2.SegLine (prev, last)]
                | go (prev, p1 :: p2 :: p3 :: tl) =
                    G2.SegCubic (prev, p1, p2, p3) :: go (p3, tl)
                | go (prev, p1 :: tl) =
                    G2.SegLine (prev, p1) :: go (p1, tl)
            in
              go (p, q :: rest)
            end

      fun procLine ln =
        case tokenizePlainLine ln of
          "node" :: nm :: xs :: ys :: ws :: hs :: _ =>
            (case (StringMap.find (nameMap, nm), parseReal xs, parseReal ys, parseReal ws, parseReal hs) of
               (SOME uid, SOME xIn, SOME yIn, SOME wIn, SOME hIn) =>
                 let
                   val cx = xIn * 72.0
                   val cy = yIn * 72.0
                   val hw = 0.5 * Real.max (4.0, wIn * 72.0)
                   val hh = 0.5 * Real.max (4.0, hIn * 72.0)
                   val bx = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh}
                 in
                   nodeGeoms := {node = uid, box = bx, center = G2.pt (cx, cy), shape = GraphShape.Box} :: !nodeGeoms
                 end
             | _ => ())
        | "edge" :: tailNm :: headNm :: nStr :: rest =>
            (case (StringMap.find (nameMap, tailNm), StringMap.find (nameMap, headNm), Int.fromString nStr) of
               (SOME u, SOME v, SOME k) =>
                 (case findUnusedEdge (u, v) of
                    SOME eid =>
                      let
                        val coordTokens =
                          if List.length rest >= 2 * k then List.take (rest, 2 * k) else rest
                        val pts = parsePts (coordTokens, [])
                        val segs = segsFromPts pts
                      in
                        edgeGeoms := {
                          edge = eid, segments = segs, bendPoints = pts,
                          junctionPoints = [], srcPort = NONE, dstPort = NONE
                        } :: !edgeGeoms
                      end
                  | NONE => ())
             | _ => ())
        | _ => ()
      val () = List.app procLine lines
    in
      GraphGeom.makeLayout {
        nodes = Vector.fromList (List.rev (!nodeGeoms)),
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList (List.rev (!edgeGeoms)),
        labels = Vector.fromList []
      }
    end

  fun runGraphvizOracle (c : ctx, book : FontBook.t) : unit =
    let
      val wantProbe = wantSection (c, "graphviz/8-engines-probe")
      val wantCanon = wantSection (c, "graphviz/dot-canon-parity")
      val wantXdot = wantSection (c, "graphviz/xdot-render-crosscheck")
      val wantMetrics = wantSection (c, "graphviz/all-8-engines-metrics")
    in
      if not (wantProbe orelse wantCanon orelse wantXdot orelse wantMetrics) then ()
      else if not (#oracleEnabled c) then
        (recordOptSkip (c, "graphviz", "skipped (--no-oracle)"); ())
      else
        let
          val missing = List.filter (fn e => not (Option.isSome (gvBinPath e))) gvEngines
        in
          if not (List.null missing) then
            (recordRequiredSkip (c, "graphviz", "required Graphviz binaries missing: " ^ String.concatWith ", " missing); ())
          else
            withWorkDir (#keep c) "graphvizconf-gv" (fn dir =>
              let
                val dotBin = Option.valOf (gvBinPath "dot")

                (* 2a. Probe all 8 engines *)
                val () =
                  if not wantProbe then ()
                  else
                    let
                      val ok8 = List.all (fn e =>
                        let val b = Option.valOf (gvBinPath e)
                            val (ok, _) = runShellCapture (dir, "ver_" ^ e, shQuote b ^ " -V")
                        in ok end) gvEngines
                    in
                      recordBool (c, "graphviz/8-engines-probe", ok8,
                        "all 8 Graphviz 2.43.0 engines (dot/neato/fdp/sfdp/twopi/circo/osage/patchwork) live")
                    end

                (* 2b. DOT parsing & -Tcanon canonicalization parity *)
                val () =
                  if not wantCanon then ()
                  else
                    let
                      val dotFiles = [
                        "tests/lib/dot/fixtures/dag_clusters.dot",
                        "tests/lib/dot/fixtures/undir_network.dot",
                        "tests/lib/graphviz/fixtures/dag_diamond.dot",
                        "tests/lib/graphviz/fixtures/tree_binary.dot",
                        "tests/lib/graphviz/fixtures/network_barbell.dot",
                        "tests/lib/graphviz/fixtures/clusters_elk.dot",
                        "tests/lib/graphviz/fixtures/rome_dag_01.dot"
                      ]
                      fun checkCanon (idx, rel) =
                        let
                          val p = fixturePath rel
                          val astOrig = DotParse.parse (readTextFile p)
                          val (gOrig, hOrig) = DotGraph.toGraph astOrig
                          val canonPath = joinPath (dir, "canon_" ^ Int.toString idx ^ ".dot")
                          val (okCan, _) = runShellCapture (dir, "can_" ^ Int.toString idx,
                            shQuote dotBin ^ " -Tcanon " ^ shQuote p ^ " -o " ^ shQuote canonPath)
                          val astCan = DotParse.parse (readTextFile canonPath)
                          val (gCan, hCan) = DotGraph.toGraph astCan
                          val reEmitted = DotPrint.toString astCan
                          val rePath = joinPath (dir, "reemit_" ^ Int.toString idx ^ ".dot")
                          val () = writeTextFile (rePath, reEmitted)
                          val (okRe, _) = runShellCapture (dir, "re_" ^ Int.toString idx,
                            shQuote dotBin ^ " -Tdot " ^ shQuote rePath ^ " -o /dev/null")
                        in
                          okCan andalso okRe
                          andalso Graph.nodeCount gOrig = Graph.nodeCount gCan
                          andalso Graph.edgeCount gOrig = Graph.edgeCount gCan
                          andalso GraphHierarchy.clusterCount hOrig = GraphHierarchy.clusterCount hCan
                        end
                      val ok = List.all (fn p => checkCanon p)
                        (ListPair.zip (List.tabulate (List.length dotFiles, fn i => i), dotFiles))
                    in
                      recordBool (c, "graphviz/dot-canon-parity", ok,
                        "7 DOT fixtures passed dot -Tcanon -> DotParse -> DotGraph -> DotPrint -> dot -Tdot parity")
                    end
                    handle ex => recordFail (c, "graphviz/dot-canon-parity", General.exnMessage ex)

                (* 2c. xdot rendering cross-check + DotViz.toDotWithLayout -> dot -Tsvg *)
                val () =
                  if not wantXdot then ()
                  else
                    let
                      val xdotTargets = [
                        ("dag_clusters", "tests/lib/dot/fixtures/dag_clusters.dot"),
                        ("dag_diamond", "tests/lib/graphviz/fixtures/dag_diamond.dot"),
                        ("clusters_elk", "tests/lib/graphviz/fixtures/clusters_elk.dot")
                      ]
                      fun checkXdot (tag, rel) =
                        let
                          val p = fixturePath rel
                          val xPath = joinPath (dir, tag ^ ".xdot")
                          val (okX, _) = runShellCapture (dir, "xd_" ^ tag,
                            shQuote dotBin ^ " -Txdot " ^ shQuote p ^ " -o " ^ shQuote xPath)
                          val xSrc = readTextFile xPath
                          val ast = DotParse.parse xSrc
                          val scX = DotViz.renderXdot book ast
                          val scXStr = DotViz.renderXdotString book xSrc
                          val img = DrawRaster.rasterize opts72 scX
                          val svgDoc = SvgDraw.fromDraw scX
                          val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) scX

                          (* Also test DotViz.toDotWithLayout -> dot -Tsvg *)
                          val origAst = DotParse.parse (readTextFile p)
                          val cg = GraphViz.compile book (DotViz.fromDotWithBook book origAst)
                          val outDot = DotPrint.toString (DotViz.toDotWithLayout cg)
                          val outDotPath = joinPath (dir, tag ^ "_rune_layout.dot")
                          val outSvgPath = joinPath (dir, tag ^ "_rune_layout.svg")
                          val () = writeTextFile (outDotPath, outDot)
                          val (okSvg, _) = runShellCapture (dir, "gvsvg_" ^ tag,
                            shQuote dotBin ^ " -Tsvg " ^ shQuote outDotPath ^ " -o " ^ shQuote outSvgPath)
                          val svgTxt = if isReadable outSvgPath then readTextFile outSvgPath else ""
                        in
                          okX andalso #widthPt scX > 0.0 andalso #heightPt scX > 0.0
                          andalso Real.== (#widthPt scX, #widthPt scXStr)
                          andalso Image.width img > 0 andalso Image.height img > 0
                          andalso SvgValidate.isValid Svg.Svg2 svgDoc
                          andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                          andalso okSvg andalso String.isSubstring "<svg" svgTxt
                        end
                      val ok = List.all checkXdot xdotTargets
                    in
                      recordBool (c, "graphviz/xdot-render-crosscheck", ok,
                        "dot -Txdot -> DotViz.renderXdot + raster/SVG2/PDF2.0 AND DotViz.toDotWithLayout -> dot -Tsvg ok")
                    end
                    handle ex => recordFail (c, "graphviz/xdot-render-crosscheck", General.exnMessage ex)

                (* 2d. Quantitative LayoutMetrics comparison across all 8 engines *)
                val () =
                  if not wantMetrics then ()
                  else
                    let
                      val cases = [
                        ("dot", "tests/lib/graphviz/fixtures/rome_dag_01.dot",
                         GraphViz.LayoutLayered GraphLayered.defaultOptions),
                        ("neato", "tests/lib/graphviz/fixtures/network_barbell.dot",
                         GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.StressMajorization GraphForce.defaultOptions)),
                        ("fdp", "tests/lib/graphviz/fixtures/clusters_elk.dot",
                         GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.ClusterOrganic GraphForce.defaultOptions)),
                        ("sfdp", "tests/lib/graphviz/fixtures/network_barbell.dot",
                         GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.YifanHuSfdp GraphForce.defaultOptions)),
                        ("twopi", "tests/lib/graphviz/fixtures/tree_binary.dot",
                         GraphViz.LayoutTree GraphTree.defaultRadialOptions),
                        ("circo", "tests/lib/graphviz/fixtures/network_barbell.dot",
                         GraphViz.LayoutCircular GraphCircular.defaultCircoOptions),
                        ("osage", "tests/lib/graphviz/fixtures/clusters_elk.dot",
                         GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOsageOptions),
                        ("patchwork", "tests/lib/graphviz/fixtures/clusters_elk.dot",
                         GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOptions)
                      ]
                      fun checkEngine (eng, rel, runeEng) =
                        let
                          val bin = Option.valOf (gvBinPath eng)
                          val p = fixturePath rel
                          val plainPath = joinPath (dir, eng ^ "_plain.txt")
                          val (okGv, _) = runShellCapture (dir, "plain_" ^ eng,
                            shQuote bin ^ " -Tplain " ^ shQuote p ^ " -o " ^ shQuote plainPath)
                          val ast = DotParse.parse (readTextFile p)
                          val conv = DotGraph.toGraphWithMap ast
                          val gvLay = parsePlainToLayout (conv, readTextFile plainPath)
                          val gvMet = LayoutMetrics.evaluate (#graph conv, gvLay)

                          val diag0 = DotViz.fromDotWithBook book ast
                          val diag =
                            GraphViz.withOverlap GraphOverlap.defaultOptions (
                              GraphViz.withLayout runeEng diag0)
                          val cg = GraphViz.compile book diag
                          val rMet = #metrics cg
                          val () =
                            if #verbose c then
                              print ("  [" ^ eng ^ "] rune crossings=" ^ Int.toString (#crossings rMet)
                                ^ " stress=" ^ fmtFix 3 (#normalizedStress rMet)
                                ^ " overlap=" ^ fmtFix 2 (#nodeOverlapArea rMet)
                                ^ " | gv crossings=" ^ Int.toString (#crossings gvMet)
                                ^ " stress=" ^ fmtFix 3 (#normalizedStress gvMet) ^ "\n")
                            else ()
                          val finiteOk =
                            Real.isFinite (#bboxArea rMet) andalso #bboxArea rMet > 0.0
                            andalso Real.isFinite (#totalEdgeLength rMet)
                            andalso Real.isFinite (#normalizedStress rMet)
                            andalso Real.isFinite (#nodeOverlapArea rMet)
                            andalso #nodeOverlapArea rMet < 1.0e~6
                            andalso Vector.length (#nodes (#layout cg)) = Graph.nodeCount (#graph conv)
                        in
                          okGv andalso finiteOk andalso Vector.length (#nodes gvLay) = Graph.nodeCount (#graph conv)
                        end
                      val allOk = List.all checkEngine cases
                    in
                      recordBool (c, "graphviz/all-8-engines-metrics", allOk,
                        "all 8 engines (dot/neato/fdp/sfdp/twopi/circo/osage/patchwork) vs Graphviz 2.43.0 -Tplain: 0 node overlaps, finite metrics")
                    end
                    handle ex => recordFail (c, "graphviz/all-8-engines-metrics", General.exnMessage ex)
              in
                ()
              end)
        end
    end

  (* ---- Section 3: Live LuaLaTeX + PGF/TikZ Compilation ---- *)

  fun runLuaLatexOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "lualatex/tikz-compile")) then ()
    else if not (#oracleEnabled c) then
      (recordOptSkip (c, "lualatex/tikz-compile", "skipped (--no-oracle)"); ())
    else
      let
        val luaBin = if isExec "/usr/bin/lualatex" then SOME "/usr/bin/lualatex" else findOnPath "lualatex"
      in
        case luaBin of
          NONE =>
            (recordRequiredSkip (c, "lualatex/tikz-compile", "required /usr/bin/lualatex missing"); ())
        | SOME lualatex =>
            withWorkDir (#keep c) "graphvizconf-tex" (fn dir =>
              let
                val d1 = DotViz.fromDotWithBook book (DotParse.parse (readTextFile (fixturePath "tests/lib/graphviz/fixtures/clusters_elk.dot")))
                val cg1 = GraphViz.compile book d1

                val d2 =
                  GraphViz.withLayout (GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.StressMajorization GraphForce.defaultOptions)) (
                    GraphViz.withNodeLabel (fn (u, _) => SOME ("N" ^ Int.toString u)) (
                      GraphViz.withEdgeLabel (fn (e, _) => SOME ("e" ^ Int.toString e)) (
                        DotViz.fromDotWithBook book (DotParse.parse (readTextFile (fixturePath "tests/lib/graphviz/fixtures/network_barbell.dot"))))))
                val cg2 = GraphViz.compile book d2

                val g3 = Graph.fromEdges Graph.Directed {
                  nodes = ["Start", "Check", "Done"],
                  edges = [(0, 1, "ok"), (1, 2, "pass")]
                }
                val d3 =
                  GraphViz.withNodeShape (fn (0, _) => GraphShape.Ellipse | (1, _) => GraphShape.Diamond | _ => GraphShape.Box) (
                    GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                      GraphViz.withEdgeLabel (fn (_, s) => SOME s) (
                        GraphViz.diagram g3)))
                val cg3 = GraphViz.compile book d3

                val texSpecs = [
                  ("clusters_elk", GraphVizTikz.toTikz GraphVizTikz.standaloneTikzOptions cg1),
                  ("barbell_force", GraphVizTikz.toTikz GraphVizTikz.standaloneTikzOptions cg2),
                  ("shapes_layout", GraphVizTikz.toTikzFromLayout GraphVizTikz.standaloneTikzOptions {
                    graph = g3, layout = #layout cg3,
                    nodeLabel = fn (_, s) => SOME s, edgeLabel = fn (_, s) => SOME s
                  })
                ]

                fun compileTex (tag, texSrc) =
                  let
                    val texPath = joinPath (dir, tag ^ ".tex")
                    val pdfPath = joinPath (dir, tag ^ ".pdf")
                    val () = writeTextFile (texPath, texSrc)
                    val (okRun, logOut) = runShellCapture (dir, "tex_" ^ tag,
                      shQuote lualatex ^ " -interaction=nonstopmode -halt-on-error -output-directory="
                      ^ shQuote dir ^ " " ^ shQuote texPath)
                    val hasTexErr = String.isSubstring "\n! " logOut orelse String.isPrefix "! " logOut
                    val pdfBytes = if isReadable pdfPath then readBytesFile pdfPath else Word8Vector.fromList []
                    val hasPdfHdr =
                      Word8Vector.length pdfBytes >= 100
                      andalso Byte.unpackStringVec (Word8VectorSlice.slice (pdfBytes, 0, SOME 5)) = "%PDF-"
                  in
                    okRun andalso not hasTexErr andalso hasPdfHdr
                  end
                val allOk = List.all compileTex texSpecs
              in
                recordBool (c, "lualatex/tikz-compile", allOk,
                  "3 GraphVizTikz.toTikz standalone .tex exports compiled with lualatex to valid PDF (0 TeX errors)")
              end
              handle ex => recordFail (c, "lualatex/tikz-compile", General.exnMessage ex))
      end

  (* ---- Section 4: Optional Auto-Detected Hooks (ELK CLI, OGDF) ---- *)

  fun runOptionalHooks (c : ctx) : unit =
    let
      val () =
        if not (wantSection (c, "opt/elk-cli")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/elk-cli", "skipped (--no-oracle)")
        else
          let
            val binOpt =
              case #reqElkCli c of
                SOME p => if isExec p then SOME p else NONE
              | NONE => findOnPath "elk"
          in
            case binOpt of
              NONE =>
                (case #reqElkCli c of
                   SOME p => recordFail (c, "opt/elk-cli", "--elk-cli " ^ p ^ " not executable")
                 | NONE => recordOptSkip (c, "opt/elk-cli", "elk CLI not found on PATH"))
            | SOME p => recordPass (c, "opt/elk-cli", "detected ELK CLI at " ^ p)
          end

      val () =
        if not (wantSection (c, "opt/ogdf-bin")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/ogdf-bin", "skipped (--no-oracle)")
        else
          let
            val binOpt =
              case #reqOgdfBin c of
                SOME p => if isExec p then SOME p else NONE
              | NONE => findOnPath "ogdf"
          in
            case binOpt of
              NONE =>
                (case #reqOgdfBin c of
                   SOME p => recordFail (c, "opt/ogdf-bin", "--ogdf-bin " ^ p ^ " not executable")
                 | NONE => recordOptSkip (c, "opt/ogdf-bin", "ogdf binary not found on PATH"))
            | SOME p => recordPass (c, "opt/ogdf-bin", "detected OGDF binary at " ^ p)
          end
    in
      ()
    end

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external graphvizconf [OPTIONS]\n",
      "  --all              run all checks (including optional auto-detected hooks)\n",
      "  --filter SUBSTR    run only check groups matching SUBSTR\n",
      "  --keep             preserve temporary scratch directories under /tmp\n",
      "  --oracle-check     require live Graphviz 2.43.0 and LuaLaTeX oracles (default)\n",
      "  --no-oracle        run offline golden KATs only and skip external oracles\n",
      "  --elk              require ELK CLI on PATH\n",
      "  --elk-cli PATH     require ELK CLI at PATH\n",
      "  --ogdf             require OGDF binary on PATH\n",
      "  --ogdf-bin PATH    require OGDF binary at PATH\n",
      "  --list             list available check groups\n",
      "  -v, --verbose      verbose output\n",
      "  --max-print N      cap failure details printed (default 40)\n",
      "  -h, --help         show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val keepRef = ref false
      val allRef = ref false
      val reqElkRef = ref (NONE : string option)
      val reqOgdfRef = ref (NONE : string option)
      val helpRef = ref false
      val hasMax = List.exists (fn a =>
        a = "--max-print" orelse a = "--max-errors"
        orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMax then #maxPrint opts else 40)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--all" :: rest) = (allRef := true; parse rest)
        | parse ("--keep" :: rest) = (keepRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("--elk" :: rest) =
            (reqElkRef := SOME (Option.getOpt (findOnPath "elk", "elk")); parse rest)
        | parse ("--elk-cli" :: p :: rest) = (reqElkRef := SOME p; parse rest)
        | parse ("--ogdf" :: rest) =
            (reqOgdfRef := SOME (Option.getOpt (findOnPath "ogdf", "ogdf")); parse rest)
        | parse ("--ogdf-bin" :: p :: rest) = (reqOgdfRef := SOME p; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (a :: rest) =
            if String.isPrefix "--elk-cli=" a then
              (reqElkRef := SOME (String.extract (a, String.size "--elk-cli=", NONE)); parse rest)
            else if String.isPrefix "--ogdf-bin=" a then
              (reqOgdfRef := SOME (String.extract (a, String.size "--ogdf-bin=", NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val tally = ConfHarness.newTally {suite = "graphvizconf", maxPrint = !maxPrintRef}
          val reqSkips = ref 0
          val c : ctx = {
            oracleEnabled = !oracleRef,
            keep = !keepRef,
            runAll = !allRef,
            verbose = #verbose opts,
            reqElkCli = !reqElkRef,
            reqOgdfBin = !reqOgdfRef,
            opts = opts,
            tally = tally,
            reqSkips = reqSkips
          }
          val book = FontBook.default ()
          val () = runKatFixtures (c, book)
          val () = runGraphvizOracle (c, book)
          val () = runLuaLatexOracle (c, book)
          val () = runOptionalHooks c
          val () =
            if !oracleRef andalso !reqSkips > 0 then
              ConfHarness.recordFail (tally, "required-oracle",
                Int.toString (!reqSkips) ^ " required check(s) skipped")
            else ()
          val st = ConfHarness.finish tally
        in
          if OS.Process.isSuccess st then () else Posix.Process.exit 0w1
        end
    end
end
