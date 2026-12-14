(* In-memory SVG/SVGZ reader, inspector, and normalizer pipeline demonstrating:
     - Parsing rich SVG with <style> rules (--* vars + @media), nested
       transforms, used + unused <defs>, and mixed relative + packed-flag
       elliptical arc / shorthand paths
     - Transparent .svgz compression and Svg.parseBytes round-trip
     - Static validation via SvgValidate.validate Svg.Svg2
     - Algebraic normalization via SvgEdit.inlineStylesheets,
       SvgEdit.pruneUnusedDefs, SvgEdit.flattenTransforms, and
       SvgEdit.normalizePaths
     - Exact analytical SvgEdit.bounds verification across original,
       normalized, and compact re-parsed SVG. *)
structure SvgOptimizeExample =
struct
  val inputSvg : string =
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"260\" height=\"180\" viewBox=\"0 0 260 180\">\n" ^
    "  <defs>\n" ^
    "    <linearGradient id=\"live-grad\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"0\">\n" ^
    "      <stop offset=\"0\" stop-color=\"#0284c7\"/>\n" ^
    "      <stop offset=\"1\" stop-color=\"#38bdf8\"/>\n" ^
    "    </linearGradient>\n" ^
    "    <linearGradient id=\"unused-grad\">\n" ^
    "      <stop offset=\"0\" stop-color=\"#ef4444\"/>\n" ^
    "      <stop offset=\"1\" stop-color=\"#f59e0b\"/>\n" ^
    "    </linearGradient>\n" ^
    "    <clipPath id=\"unused-clip\">\n" ^
    "      <rect x=\"0\" y=\"0\" width=\"40\" height=\"40\"/>\n" ^
    "    </clipPath>\n" ^
    "  </defs>\n" ^
    "  <style>\n" ^
    "    :root { --ink: #0f172a; --accent: #d97706; }\n" ^
    "    .badge { fill: url(#live-grad); stroke: var(--ink); stroke-width: 1.5px; }\n" ^
    "    .ribbon { fill: none; stroke: var(--accent); stroke-width: 2px; }\n" ^
    "    @media screen { .badge { stroke-linejoin: round; } }\n" ^
    "  </style>\n" ^
    "  <g id=\"badge-layer\" transform=\"translate(14 12)\">\n" ^
    "    <path id=\"arc-badge\" class=\"badge\" d=\"M10 10 h25 v12 l-5 6 a12,8 0 0120,0 a12,8 0 10-15,12 z\"/>\n" ^
    "  </g>\n" ^
    "  <g id=\"wave-outer\" transform=\"translate(18 68)\">\n" ^
    "    <g id=\"wave-inner\" transform=\"translate(6 8)\">\n" ^
    "      <path id=\"wave\" class=\"ribbon\" d=\"m4 18 q12-14 24 0 t24 0 c6 8 14 8 20 0 s14-8 20 0\"/>\n" ^
    "    </g>\n" ^
    "  </g>\n" ^
    "  <g id=\"pill-outer\" transform=\"translate(24 72)\">\n" ^
    "    <g id=\"pill-inner\" transform=\"scale(1.5)\">\n" ^
    "      <path id=\"pill\" fill=\"#0f766e\" d=\"M8 34 h28 a6,6 0 010,12 h-28 a6,6 0 010-12 z\"/>\n" ^
    "    </g>\n" ^
    "  </g>\n" ^
    "</svg>"

  type stats = {
    defsChildren : int,
    styleCount : int,
    nonEmptyTransforms : int,
    pathCmds : int,
    arcCmds : int,
    relCmds : int,
    shorthandCmds : int
  }

  val zeroStats : stats = {
    defsChildren = 0,
    styleCount = 0,
    nonEmptyTransforms = 0,
    pathCmds = 0,
    arcCmds = 0,
    relCmds = 0,
    shorthandCmds = 0
  }

  fun addStats (a : stats, b : stats) : stats = {
    defsChildren = #defsChildren a + #defsChildren b,
    styleCount = #styleCount a + #styleCount b,
    nonEmptyTransforms = #nonEmptyTransforms a + #nonEmptyTransforms b,
    pathCmds = #pathCmds a + #pathCmds b,
    arcCmds = #arcCmds a + #arcCmds b,
    relCmds = #relCmds a + #relCmds b,
    shorthandCmds = #shorthandCmds a + #shorthandCmds b
  }

  fun cmdStats (c : SvgPath.cmd) : stats =
    let
      val isArc = case c of SvgPath.ArcTo _ => 1 | _ => 0
      val isRel =
        case c of
          SvgPath.MoveTo r => if #rel r then 1 else 0
        | SvgPath.LineTo r => if #rel r then 1 else 0
        | SvgPath.HorizTo r => if #rel r then 1 else 0
        | SvgPath.VertTo r => if #rel r then 1 else 0
        | SvgPath.CubicTo r => if #rel r then 1 else 0
        | SvgPath.SmoothCubicTo r => if #rel r then 1 else 0
        | SvgPath.QuadTo r => if #rel r then 1 else 0
        | SvgPath.SmoothQuadTo r => if #rel r then 1 else 0
        | SvgPath.ArcTo r => if #rel r then 1 else 0
        | SvgPath.ClosePath => 0
      val isShort =
        case c of
          SvgPath.HorizTo _ => 1
        | SvgPath.VertTo _ => 1
        | SvgPath.SmoothCubicTo _ => 1
        | SvgPath.SmoothQuadTo _ => 1
        | _ => 0
    in
      {defsChildren = 0, styleCount = 0, nonEmptyTransforms = 0,
       pathCmds = 1, arcCmds = isArc, relCmds = isRel, shorthandCmds = isShort}
    end

  fun inspectNode (n : Svg.node) : stats =
    let
      fun xformOf (c : Svg.common) = if List.null (#transform c) then 0 else 1
      fun sumNodes ns = List.foldl (fn (ch, acc) => addStats (acc, inspectNode ch)) zeroStats ns
    in
      case n of
        Svg.Defs {common, children} =>
          addStats
            ({defsChildren = List.length children, styleCount = 0,
              nonEmptyTransforms = xformOf common,
              pathCmds = 0, arcCmds = 0, relCmds = 0, shorthandCmds = 0},
             sumNodes children)
      | Svg.StyleSheet {common, ...} =>
          {defsChildren = 0, styleCount = 1, nonEmptyTransforms = xformOf common,
           pathCmds = 0, arcCmds = 0, relCmds = 0, shorthandCmds = 0}
      | Svg.Group {common, children} =>
          addStats
            ({defsChildren = 0, styleCount = 0, nonEmptyTransforms = xformOf common,
              pathCmds = 0, arcCmds = 0, relCmds = 0, shorthandCmds = 0},
             sumNodes children)
      | Svg.SvgEl {common, children, ...} =>
          addStats
            ({defsChildren = 0, styleCount = 0, nonEmptyTransforms = xformOf common,
              pathCmds = 0, arcCmds = 0, relCmds = 0, shorthandCmds = 0},
             sumNodes children)
      | Svg.Shape {shape, common, children} =>
          let
            val pStats =
              case shape of
                Svg.Path {d, ...} =>
                  List.foldl (fn (c, acc) => addStats (acc, cmdStats c)) zeroStats d
              | _ => zeroStats
            val own = {
              defsChildren = 0, styleCount = 0, nonEmptyTransforms = xformOf common,
              pathCmds = 0, arcCmds = 0, relCmds = 0, shorthandCmds = 0
            }
          in
            addStats (addStats (own, pStats), sumNodes children)
          end
      | _ => zeroStats
    end

  fun inspectDoc (doc : Svg.document) : stats =
    List.foldl (fn (ch, acc) => addStats (acc, inspectNode ch)) zeroStats (#children (#root doc))

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("optimize example failed: " ^ msg)

  fun fmt2 (r : real) : string = SvgNum.formatWith 2 r

  fun formatBBox (bb : Geom2d.bbox) : string =
    case bb of
      Geom2d.EmptyBox => "empty"
    | Geom2d.Box b =>
        "[" ^ fmt2 (#minX b) ^ ", " ^ fmt2 (#minY b) ^ "]..[" ^
        fmt2 (#maxX b) ^ ", " ^ fmt2 (#maxY b) ^ "]"

  fun boxesAgree (eps : real) (a : Geom2d.bbox, b : Geom2d.bbox) : bool =
    case (a, b) of
      (Geom2d.EmptyBox, Geom2d.EmptyBox) => true
    | (Geom2d.Box x, Geom2d.Box y) =>
        Real.abs (#minX x - #minX y) <= eps
        andalso Real.abs (#minY x - #minY y) <= eps
        andalso Real.abs (#maxX x - #maxX y) <= eps
        andalso Real.abs (#maxY x - #maxY y) <= eps
    | _ => false

  fun main () =
    let
      (* Parse raw SVG and round-trip through compressed .svgz bytes. *)
      val parsed0 = Svg.parse inputSvg
      val svgzBytes = Svg.toSvgz Svg.defaultWriteConfig parsed0
      val doc0 = Svg.parseBytes Svg.defaultParseConfig svgzBytes

      val diagsBefore = SvgValidate.validate Svg.Svg2 doc0
      val () = need (SvgValidate.isValid Svg.Svg2 doc0 andalso List.null diagsBefore,
                     "input SVG failed SVG 2 validation")

      val beforeStats = inspectDoc doc0
      val boundsBefore = SvgEdit.bounds doc0

      (* Normalization pipeline: inline CSS -> prune dead defs -> flatten safe transforms -> normalize paths. *)
      val doc1 =
        SvgEdit.inlineStylesheets
          {media = CssMedia.defaultEnv, dropStyleElements = true}
          doc0
      val doc2 = SvgEdit.pruneUnusedDefs doc1
      val doc3 = SvgEdit.flattenTransforms doc2
      val doc4 =
        SvgEdit.normalizePaths
          {relative = false, expandShorthands = true, arcsToCubics = true}
          doc3

      val diagsAfter = SvgValidate.validate Svg.Svg2 doc4
      val () = need (SvgValidate.isValid Svg.Svg2 doc4 andalso List.null diagsAfter,
                     "normalized SVG failed SVG 2 validation")

      val afterStats = inspectDoc doc4
      val boundsAfter = SvgEdit.bounds doc4

      val () = need (#defsChildren beforeStats = 3 andalso #defsChildren afterStats = 1,
                     "pruneUnusedDefs did not reduce defs from 3 to 1")
      val () = need (#styleCount beforeStats = 1 andalso #styleCount afterStats = 0,
                     "inlineStylesheets did not drop <style>")
      val () = need (#arcCmds beforeStats > 0 andalso #arcCmds afterStats = 0,
                     "normalizePaths did not convert arcs to cubics")
      val () = need (#relCmds beforeStats > 0 andalso #relCmds afterStats = 0,
                     "normalizePaths did not convert relative commands to absolute")
      val () = need (#shorthandCmds beforeStats > 0 andalso #shorthandCmds afterStats = 0,
                     "normalizePaths did not expand shorthands")
      val () = need (#nonEmptyTransforms afterStats < #nonEmptyTransforms beforeStats,
                     "flattenTransforms did not absorb nested geometric transforms")
      val () = need (boxesAgree 0.01 (boundsBefore, boundsAfter),
                     "bounds drifted across normalization pipeline")

      (* Emit compact normalized SVG and verify re-parse + bounds agreement. *)
      val compactCfg : Svg.write_config = {
        profile = Svg.Svg2,
        precision = 3,
        writeXmlDecl = false,
        pretty = false,
        prettyWidth = 80,
        compactPaths = true,
        gzipLevel = #gzipLevel Svg.defaultWriteConfig
      }
      val compactOut = Svg.write compactCfg doc4
      val reparsed = Svg.parse compactOut
      val boundsReparsed = SvgEdit.bounds reparsed
      val () = need (SvgValidate.isValid Svg.Svg2 reparsed, "reparsed compact SVG invalid")
      val () = need (boxesAgree 0.02 (boundsBefore, boundsReparsed),
                     "bounds drifted after compact re-parse")
    in
      print "SVG Inspector & Normalizer Example\n";
      print ("  input-bytes: " ^ Int.toString (String.size inputSvg) ^
             ", svgz-bytes: " ^ Int.toString (Word8Vector.length svgzBytes) ^
             ", compact-bytes: " ^ Int.toString (String.size compactOut) ^ "\n");
      print ("  defs: " ^ Int.toString (#defsChildren beforeStats) ^
             " -> " ^ Int.toString (#defsChildren afterStats) ^
             ", styles: " ^ Int.toString (#styleCount beforeStats) ^
             " -> " ^ Int.toString (#styleCount afterStats) ^
             ", transforms: " ^ Int.toString (#nonEmptyTransforms beforeStats) ^
             " -> " ^ Int.toString (#nonEmptyTransforms afterStats) ^ "\n");
      print ("  path-cmds: total=" ^ Int.toString (#pathCmds beforeStats) ^
             "->" ^ Int.toString (#pathCmds afterStats) ^
             " arcs=" ^ Int.toString (#arcCmds beforeStats) ^
             "->" ^ Int.toString (#arcCmds afterStats) ^
             " rel=" ^ Int.toString (#relCmds beforeStats) ^
             "->" ^ Int.toString (#relCmds afterStats) ^
             " short=" ^ Int.toString (#shorthandCmds beforeStats) ^
             "->" ^ Int.toString (#shorthandCmds afterStats) ^ "\n");
      print ("  bounds-before:   " ^ formatBBox boundsBefore ^ "\n");
      print ("  bounds-after:    " ^ formatBBox boundsAfter ^ "\n");
      print ("  bounds-reparsed: " ^ formatBBox boundsReparsed ^ "\n");
      print ("  svg2-valid: before=" ^ Bool.toString (List.null diagsBefore) ^
             " after=" ^ Bool.toString (List.null diagsAfter) ^ "\n");
      print (compactOut ^ "\n")
    end
end

val () = SvgOptimizeExample.main ()
