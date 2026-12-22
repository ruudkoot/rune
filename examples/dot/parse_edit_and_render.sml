(* Standalone Rune-only example: Lossless DOT CST editing, HTML <TABLE> label
   rendering, DotViz layout, and SVG 2 / PDF 2.0 / PNG / xdot export:
     - DotDoc (exact zero-edit preservation of comments & formatting, surgical edits)
     - DotHtml (HTML <TABLE> labels with PORT, COLSPAN, BGCOLOR, STYLE="ROUNDED")
     - DotViz (fromDotWithBook, GraphViz.compile, toDotWithLayout, renderXdot)
     - Vector & raster export (SvgDraw + SvgValidate, PdfDraw + PdfValidate, DrawRaster + Png) *)
structure DotParseEditRenderExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("parse_edit_and_render failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  val sampleDot : string =
    "/* Service Architecture DOT */\n" ^
    "digraph Architecture {\n" ^
    "  // Keep this top-level comment verbatim\n" ^
    "  rankdir=TB;\n" ^
    "  node [fontname=\"sans\", fontsize=10];\n" ^
    "\n" ^
    "  gateway [\n" ^
    "    shape=plain,\n" ^
    "    label=<<TABLE BORDER=\"0\" CELLBORDER=\"1\" CELLSPACING=\"0\" STYLE=\"ROUNDED\">\n" ^
    "      <TR><TD COLSPAN=\"2\" BGCOLOR=\"#1e3a8a\"><FONT COLOR=\"#ffffff\"><B>Edge Gateway</B></FONT></TD></TR>\n" ^
    "      <TR><TD PORT=\"http\" BGCOLOR=\"#eff6ff\">HTTP/3</TD><TD PORT=\"grpc\" BGCOLOR=\"#eff6ff\">gRPC</TD></TR>\n" ^
    "    </TABLE>>\n" ^
    "  ];\n" ^
    "\n" ^
    "  subgraph cluster_core {\n" ^
    "    label=\"Core Services\";\n" ^
    "    style=\"rounded,filled\";\n" ^
    "    color=\"#64748b\";\n" ^
    "    fillcolor=\"#f8fafc\";\n" ^
    "    auth [shape=box, style=\"rounded,filled\", fillcolor=\"#dbeafe\", label=\"Auth Service\"];\n" ^
    "    ledger [shape=box, style=\"rounded,filled\", fillcolor=\"#dcfce7\", label=\"Ledger Worker\"];\n" ^
    "  }\n" ^
    "\n" ^
    "  storage [shape=cylinder, style=filled, fillcolor=\"#fef3c7\", label=\"WAL Store\"];\n" ^
    "\n" ^
    "  gateway:http:s -> auth:n [label=\"verify\", color=\"#1d4ed8\"];\n" ^
    "  gateway:grpc:s -> ledger:n [label=\"post\", color=\"#15803d\"];\n" ^
    "  auth -> ledger [style=dashed, label=\"token\"];\n" ^
    "  ledger -> storage [label=\"commit\"];\n" ^
    "}\n"

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()

      (* 1. Lossless CST parse & surgical minimal-diff edits *)
      val doc0 = DotDoc.parse sampleDot
      val () = need (DotDoc.toString doc0 = sampleDot,
                     "zero-edit DotDoc round-trip was not byte-identical")

      val doc1 = DotDoc.setGraphAttr (doc0, DotAst.Ident "rankdir", DotAst.Ident "LR")
      val doc2 = DotDoc.setNodeAttr (doc1, "storage", DotAst.Ident "fillcolor", DotAst.Quoted "#fde68a")
      val doc3 = DotDoc.addNode (doc2, "audit", [
        DotAst.attr ("shape", DotAst.Ident "note"),
        DotAst.attr ("style", DotAst.Ident "filled"),
        DotAst.attr ("fillcolor", DotAst.Quoted "#f3e8ff"),
        DotAst.attr ("label", DotAst.Quoted "Audit Log")
      ])
      val doc4 = DotDoc.addEdge (doc3, "ledger", "audit", [
        DotAst.attr ("label", DotAst.Quoted "tap"),
        DotAst.attr ("color", DotAst.Quoted "#7e22ce")
      ])
      val editedDot = DotDoc.toString doc4
      val stats = DotDoc.diffStats doc4
      val () = need (#preservedBytes stats > 0
                     andalso String.isSubstring "// Keep this top-level comment verbatim" editedDot
                     andalso String.isSubstring "rankdir=LR" editedDot
                     andalso String.isSubstring "audit" editedDot,
                     "DotDoc surgical edits failed to preserve comments or apply changes")

      (* 2. HTML <TABLE> label verification via DotHtml & DotViz *)
      val htmlAst = DotHtml.parse
        "<TABLE BORDER=\"0\" CELLBORDER=\"1\" CELLSPACING=\"0\"><TR><TD PORT=\"p0\">A</TD><TD>B</TD></TR></TABLE>"
      val () =
        case htmlAst of
          DotHtml.Table tbl =>
            let
              val dt = DotViz.htmlToDrawTable {
                table = tbl,
                defaultFontSizePt = 10.0,
                defaultColor = Color.black,
                defaultFill = NONE,
                colorscheme = NONE
              }
            in
              need (List.length (#cells dt) = 2, "expected 2 table cells")
            end
        | _ => raise Fail "expected DotHtml.Table"

      (* 3. Convert edited DOT AST to GraphViz diagram, compile, and render *)
      val ast = DotDoc.toAst doc4
      val diag = DotViz.fromDotWithBook book ast
      val () = need (Graph.nodeCount (GraphViz.graphOf diag) = 5
                     andalso Graph.edgeCount (GraphViz.graphOf diag) = 5,
                     "expected 5 nodes and 5 edges in edited DOT graph")
      val cg = GraphViz.compile book diag
      val scene = #scene cg
      val () = need (#widthPt scene > 50.0 andalso #heightPt scene > 50.0,
                     "compiled DOT scene dimensions too small")

      (* 4. Export to positioned xdot DOT and re-render via DotViz.renderXdot *)
      val xdotAst = DotViz.toDotWithLayout cg
      val xdotText = DotPrint.toString xdotAst
      val () = need (String.isSubstring "bb=" xdotText
                     andalso String.isSubstring "pos=" xdotText
                     andalso String.isSubstring "_draw_=" xdotText,
                     "xdot output missing bb/pos/_draw_ attributes")
      val xdotScene = DotViz.renderXdot book (DotParse.parse xdotText)
      val () = need (#widthPt xdotScene > 0.0 andalso #heightPt xdotScene > 0.0,
                     "renderXdot produced empty scene")

      (* 5. Export to SVG 2, PDF 2.0, and PNG *)
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds scene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "DOT Architecture Diagram",
        author = SOME "Rune DotViz Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) scene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val rasterOpts : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val img = DrawRaster.rasterize rasterOpts scene
      val pngBytes = Png.encode img
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = Image.width img andalso #height pngHdr = Image.height img,
                     "PNG header mismatch")

      (* Write artifacts to --out DIR or temporary directory cleaned up on exit *)
      val (svgSz, pdfSz, pngSz, xdotSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "architecture.svg")
            val pPdf = OS.Path.concat (dir, "architecture.pdf")
            val pPng = OS.Path.concat (dir, "architecture.png")
            val pXdot = OS.Path.concat (dir, "architecture.xdot")
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pXdot, xdotText)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pPdf)
            val s3 = Position.toInt (OS.FileSys.fileSize pPng)
            val s4 = Position.toInt (OS.FileSys.fileSize pXdot)
          in
            (s1, s2, s3, s4)
          end)
    in
      print "DOT Parse, Lossless CST Edit & Render Example\n";
      print ("  DotDoc diff: preservedBytes=" ^ Int.toString (#preservedBytes stats) ^
             "/" ^ Int.toString (#totalBytes stats) ^
             " rewrittenNodes=" ^ Int.toString (#rewrittenNodes stats) ^
             " insertedNodes=" ^ Int.toString (#insertedNodes stats) ^ "\n");
      print ("  DotViz layout: nodes=" ^ Int.toString (Vector.length (#nodes (#layout cg))) ^
             " edges=" ^ Int.toString (Vector.length (#edges (#layout cg))) ^
             " scene=" ^ fmt2 (#widthPt scene) ^ "x" ^ fmt2 (#heightPt scene) ^ "pt" ^
             " xdotScene=" ^ fmt2 (#widthPt xdotScene) ^ "x" ^ fmt2 (#heightPt xdotScene) ^ "pt\n");
      print ("  exports: svg2Bytes=" ^ Int.toString svgSz ^ "(diags=0)" ^
             " pdf2Bytes=" ^ Int.toString pdfSz ^ "(diags=0)" ^
             " pngBytes=" ^ Int.toString pngSz ^
             " xdotBytes=" ^ Int.toString xdotSz ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (architecture.svg, architecture.pdf, architecture.png, architecture.xdot)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: parse_edit_and_render [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = DotParseEditRenderExample.main ()
