(* Standalone Rune-only example: Multi-format graph serialization and visual
   geometry interoperability across lib/graphio and lib/graphio/viz:
     - GraphML (yFiles shape/geometry round-trip via GraphMl & GraphIoViz)
     - GEXF 1.3 (static viz:* extensions + dynamic <spells> frames)
     - GML (graphics round-trip via Gml & GraphIoViz)
     - ELK JSON & ELKT (hierarchical ports/sections/junctions via ElkIo & GraphIoViz)
     - McKay Graph6 / Sparse6 / Digraph6 (Graph6 codecs)
     - Matrix Market .mtx (streaming GraphStreamIo via ByteSink/ByteSource)
     - TikZ / PGF .tex export (GraphVizTikz.toTikz) *)
structure GraphIoFormatsTikzExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("formats_and_tikz_interop failed: " ^ msg)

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

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()

      (* Build a clustered directed DAG and compile its layout *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = ["Ingest", "Validate", "Enrich", "Index", "Serve"],
        edges = [
          (0, 1, 1.0),
          (1, 2, 2.0),
          (1, 3, 1.5),
          (2, 3, 1.0),
          (2, 4, 2.5),
          (3, 4, 3.0)
        ]
      }
      val hier = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u <= 2 then 1 else 2,
        clusterCount = 3,
        nodeCount = 5
      }
      val diag =
        GraphViz.withTitle "Data Pipeline" (
          GraphViz.withClusters hier (
            GraphViz.withClusterLabel (fn 1 => SOME "IngestTier" | 2 => SOME "ServingTier" | _ => NONE) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withEdgeLabel (fn (_, w) => SOME (Real.fmt (StringCvt.FIX (SOME 1)) w)) (
                  GraphViz.withSizePt (360.0, 220.0) (
                    GraphViz.diagram g))))))
      val cg = GraphViz.compile book diag

      (* 1. yFiles GraphML round-trip *)
      val graphmlDoc = GraphIoViz.toYfilesGraphMl {
        id = SOME "pipeline",
        graph = g,
        hierarchy = SOME hier,
        nodeLabel = fn (_, s) => SOME s,
        edgeLabel = fn (_, w) => SOME (Real.fmt (StringCvt.FIX (SOME 1)) w)
      } cg
      val graphmlXml = GraphMl.encodePretty 100 graphmlDoc
      val graphmlBack = GraphMl.decode graphmlXml
      val yfilesRes = GraphIoViz.extractYfiles graphmlBack
      val () = need (Graph.nodeCount (#graph yfilesRes) = 7
                     andalso Graph.edgeCount (#graph yfilesRes) = 6
                     andalso Vector.length (#nodes (#layout yfilesRes)) = 7,
                     "yFiles GraphML round-trip mismatch")
      val yfilesCg = GraphViz.compile book (GraphIoViz.yfilesToDiagram graphmlBack)
      val () = need (Vector.length (#nodes (#layout yfilesCg)) = 7,
                     "yfilesToDiagram compile failed")

      (* 2. GEXF 1.3 static viz:* and dynamic spells *)
      val gexfDoc = GraphIoViz.toGexfWithViz {
        meta = SOME {
          creator = SOME "Rune GraphIoViz Example",
          description = SOME "Pipeline topology with viz:* geometry",
          keywords = SOME "pipeline,graph",
          lastModifiedDate = SOME "2026-12-20"
        },
        graph = g,
        hierarchy = SOME hier,
        nodeLabel = fn (_, s) => SOME s,
        edgeLabel = fn (_, w) => SOME (Real.fmt (StringCvt.FIX (SOME 1)) w),
        nodeColor = fn (u, _) =>
          if u <= 2 then SOME (Color.fromRgb8 (37, 99, 235))
          else SOME (Color.fromRgb8 (22, 163, 74))
      } cg
      val gexfXml = Gexf.encodePretty 100 gexfDoc
      val gexfBack = Gexf.decode gexfXml
      val gexfVizRes = GraphIoViz.extractGexfViz gexfBack
      val () = need (Graph.nodeCount (#graph gexfVizRes) >= 5
                     andalso Graph.edgeCount (#graph gexfVizRes) = 6
                     andalso Vector.length (#nodes (#layout gexfVizRes)) >= 5,
                     "GEXF 1.3 viz:* round-trip mismatch")

      val dynGexfXml =
        "<gexf xmlns=\"http://gexf.net/1.3\" version=\"1.3\">" ^
        "  <graph mode=\"dynamic\" timeformat=\"double\">" ^
        "    <nodes>" ^
        "      <node id=\"0\" label=\"Ingest\" start=\"0.0\" end=\"10.0\"/>" ^
        "      <node id=\"1\" label=\"Validate\" start=\"1.0\" end=\"10.0\"/>" ^
        "      <node id=\"2\" label=\"Serve\" start=\"3.0\" end=\"10.0\"/>" ^
        "    </nodes>" ^
        "    <edges>" ^
        "      <edge source=\"0\" target=\"1\" start=\"1.0\" end=\"9.0\"/>" ^
        "      <edge source=\"1\" target=\"2\" start=\"3.0\" end=\"10.0\"/>" ^
        "    </edges>" ^
        "  </graph>" ^
        "</gexf>"
      val dynFrames = GraphIoViz.gexfDynamicFrames {
        book = book,
        theme = GraphTheme.publication,
        frames = 4,
        morph = GraphAnim.defaultMorph,
        sizePt = SOME (220.0, 140.0),
        engine = GraphViz.LayoutAuto
      } (Gexf.decode dynGexfXml)
      val () = need (Vector.length dynFrames = 4, "expected 4 GEXF dynamic frames")

      (* 3. GML graphics round-trip *)
      val gmlDoc = GraphIoViz.toGmlWithGraphics {
        graph = g,
        nodeLabel = fn (_, s) => SOME s,
        edgeLabel = fn _ => NONE,
        nodeFill = fn _ => SOME (Color.fromRgb8 (239, 246, 255)),
        edgeColor = fn _ => SOME (Color.fromRgb8 (51, 65, 85))
      } cg
      val gmlText = Gml.encodePretty 90 gmlDoc
      val gmlBack = Gml.decode gmlText
      val gmlRes = GraphIoViz.extractGmlGraphics gmlBack
      val () = need (Graph.nodeCount (#graph gmlRes) = 5
                     andalso Graph.edgeCount (#graph gmlRes) = 6
                     andalso Vector.length (#edges (#layout gmlRes)) = 6,
                     "GML graphics round-trip mismatch")

      (* 4. ELK JSON & ELKT round-trip *)
      val elkNode = GraphIoViz.toElkWithLayout {
        rootId = "pipeline",
        graph = g,
        hierarchy = SOME hier,
        nodeLabel = fn (_, s) => SOME s,
        edgeLabel = fn _ => NONE
      } cg
      val elkJson = ElkIo.encodeJsonPretty 100 elkNode
      val elkElkt = ElkIo.encodeElkt elkNode
      val elkBack = ElkIo.decodeJson elkJson
      val elkRes = GraphIoViz.extractElkLayout elkBack
      val elktParsed = ElkIo.decodeElkt elkElkt
      val elktGraph = ElkIo.toGraph elktParsed
      val () = need (Graph.nodeCount (#graph elkRes) >= 5
                     andalso Graph.edgeCount (#graph elkRes) = 6
                     andalso Graph.nodeCount (#graph elktGraph) >= 5,
                     "ELK JSON / ELKT round-trip mismatch")

      (* 5. McKay Graph6 / Sparse6 / Digraph6 codecs *)
      val undirG = Graph.fromCsr (GraphGen.platonic (GraphCsr.Undirected, GraphGen.Icosahedron))
      val g6Str = Graph6.encodeGraph6 undirG
      val g6Back = Graph6.decodeGraph6 g6Str
      val s6Str = Graph6.encodeSparse6 undirG
      val s6Back = Graph6.decodeSparse6 s6Str
      val d6Str = Graph6.encodeDigraph6 g
      val d6Back = Graph6.decodeDigraph6 d6Str
      val () = need (Graph.nodeCount g6Back = 12 andalso Graph.edgeCount g6Back = 30
                     andalso Graph.nodeCount s6Back = 12 andalso Graph.edgeCount s6Back = 30
                     andalso Graph.nodeCount d6Back = 5 andalso Graph.edgeCount d6Back = 6,
                     "Graph6/Sparse6/Digraph6 round-trip mismatch")

      (* 6. Streaming Matrix Market (.mtx) round-trip *)
      val (mtxSink, mtxFinish) = ByteSink.toBytes ()
      val mtxHdr : GraphStreamIo.mtx_header = {
        format = GraphStreamIo.MtxCoordinate,
        field = GraphStreamIo.MtxReal,
        symmetry = GraphStreamIo.MtxGeneral,
        rows = 5,
        cols = 5,
        nnz = 6
      }
      val () = GraphStreamIo.writeMatrixMarket (mtxSink, mtxHdr, g)
      val () = ByteSink.close mtxSink
      val mtxBytes = mtxFinish ()
      val mtxText = Byte.bytesToString mtxBytes
      val mtxSrc = ByteSource.fromBytes mtxBytes
      val mtxRes = GraphStreamIo.readMatrixMarket mtxSrc
      val () = ByteSource.close mtxSrc
      val () = need (Graph.nodeCount (#graph mtxRes) = 5
                     andalso Graph.edgeCount (#graph mtxRes) = 6,
                     "Matrix Market .mtx round-trip mismatch")

      (* 7. TikZ / PGF .tex export *)
      val tikzTex = GraphVizTikz.toTikz GraphVizTikz.standaloneTikzOptions cg
      val () = need (String.isSubstring "\\documentclass" tikzTex
                     andalso String.isSubstring "\\begin{tikzpicture}" tikzTex
                     andalso String.isSubstring "\\end{tikzpicture}" tikzTex,
                     "TikZ standalone .tex missing expected LaTeX environments")

      (* Write sample outputs to --out DIR or temporary directory cleaned up on exit *)
      val (xmlSz, gexfSz, gmlSz, elkSz, mtxSz, texSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pMl = OS.Path.concat (dir, "pipeline.graphml")
            val pGexf = OS.Path.concat (dir, "pipeline.gexf")
            val pGml = OS.Path.concat (dir, "pipeline.gml")
            val pElk = OS.Path.concat (dir, "pipeline.elk.json")
            val pMtx = OS.Path.concat (dir, "pipeline.mtx")
            val pTex = OS.Path.concat (dir, "pipeline.tex")
            val () = writeText (pMl, graphmlXml)
            val () = writeText (pGexf, gexfXml)
            val () = writeText (pGml, gmlText)
            val () = writeText (pElk, elkJson)
            val () = writeText (pMtx, mtxText)
            val () = writeText (pTex, tikzTex)
          in
            (Position.toInt (OS.FileSys.fileSize pMl),
             Position.toInt (OS.FileSys.fileSize pGexf),
             Position.toInt (OS.FileSys.fileSize pGml),
             Position.toInt (OS.FileSys.fileSize pElk),
             Position.toInt (OS.FileSys.fileSize pMtx),
             Position.toInt (OS.FileSys.fileSize pTex))
          end)
    in
      print "Graph Formats & TikZ Interop Example (lib/graphio + lib/graphio/viz)\n";
      print ("  GraphML(yFiles)=" ^ Int.toString xmlSz ^ "B" ^
             " GEXF1.3=" ^ Int.toString gexfSz ^ "B(dynFrames=4)" ^
             " GML=" ^ Int.toString gmlSz ^ "B\n");
      print ("  ELK-JSON=" ^ Int.toString elkSz ^ "B" ^
             " ELKT=" ^ Int.toString (String.size elkElkt) ^ "B" ^
             " MatrixMarket=" ^ Int.toString mtxSz ^ "B" ^
             " TikZ=" ^ Int.toString texSz ^ "B\n");
      print ("  McKay codecs: Icosahedron graph6=\"" ^ g6Str ^ "\"" ^
             " sparse6=\"" ^ s6Str ^ "\"" ^
             " digraph6=\"" ^ d6Str ^ "\"\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (pipeline.{graphml,gexf,gml,elk.json,mtx,tex})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: formats_and_tikz_interop [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GraphIoFormatsTikzExample.main ()
