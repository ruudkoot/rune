(* Standalone and embeddable TikZ/PGF `.tex` export for compiled GraphViz
   diagrams and explicit GraphGeom.layout scenes.

   Implements: GRAPH_VIZ_TIKZ *)
structure GraphVizTikz :> GRAPH_VIZ_TIKZ =
struct
  structure G = Geom2d

  type tikz_options = {
    standalone : bool,
    documentClass : string,
    scale : real,
    unit : string,
    emitPreambleLibraries : bool,
    nodeFillDefault : Color.t option,
    nodeStrokeDefault : Color.t option,
    edgeStrokeDefault : Color.t option,
    useCalcCoords : bool,
    flipY : bool,
    showPorts : bool,
    showClusters : bool,
    title : string option
  }

  val defaultTikzOptions : tikz_options = {
    standalone = false,
    documentClass = "article",
    scale = 1.0,
    unit = "pt",
    emitPreambleLibraries = true,
    nodeFillDefault = NONE,
    nodeStrokeDefault = NONE,
    edgeStrokeDefault = NONE,
    useCalcCoords = false,
    flipY = true,
    showPorts = true,
    showClusters = true,
    title = NONE
  }

  val standaloneTikzOptions : tikz_options = {
    standalone = true,
    documentClass = "article",
    scale = 1.0,
    unit = "pt",
    emitPreambleLibraries = true,
    nodeFillDefault = NONE,
    nodeStrokeDefault = NONE,
    edgeStrokeDefault = NONE,
    useCalcCoords = false,
    flipY = true,
    showPorts = true,
    showClusters = true,
    title = NONE
  }

  fun isValidUnit (u : string) : bool =
    case u of
      "pt" => true | "bp" => true | "mm" => true | "cm" => true
    | "in" => true | "pc" => true | "dd" => true | "cc" => true
    | "sp" => true | "em" => true | "ex" => true
    | _ => false

  fun isValidDocumentClass (cls : string) : bool =
    let
      val n = size cls
      fun isIdentChar c =
        Char.isAlphaNum c orelse c = #"-" orelse c = #"_"
    in
      n >= 1 andalso n <= 64
      andalso Char.isAlpha (String.sub (cls, 0))
      andalso CharVector.all isIdentChar cls
    end

  fun formatNodeId (u : Graph.node_id) : string =
    "n" ^ String.translate (fn #"~" => "m" | c => String.str c) (Int.toString u)

  fun formatRealFixed (dp : int, x : real) : string =
    let
      val x0 =
        if not (Real.isFinite x) then 0.0
        else if x > 1.0e7 then 1.0e7
        else if x < ~1.0e7 then ~1.0e7
        else x
      val xClean = if Real.abs x0 < 1.0e~6 then 0.0 else x0
      val s = String.translate (fn #"~" => "-" | c => String.str c)
                (Real.fmt (StringCvt.FIX (SOME dp)) xClean)
      val isNegZero =
        String.isPrefix "-" s
        andalso CharVector.all (fn c => c = #"-" orelse c = #"0" orelse c = #".") s
    in
      if isNegZero then String.extract (s, 1, NONE)
      else s
    end

  val safeMathCommands : StringSet.set = StringSet.fromList [
    (* Greek letters *)
    "alpha", "beta", "gamma", "delta", "epsilon", "varepsilon", "zeta", "eta",
    "theta", "vartheta", "iota", "kappa", "lambda", "mu", "nu", "xi", "pi",
    "varpi", "rho", "varrho", "sigma", "varsigma", "tau", "upsilon", "phi",
    "varphi", "chi", "psi", "omega",
    "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma", "Upsilon",
    "Phi", "Psi", "Omega",
    (* Binary operators, relations, arrows, logic, sets *)
    "cdot", "cdots", "ldots", "dots", "vdots", "ddots", "times", "div",
    "pm", "mp", "circ", "bullet", "star", "ast", "oplus", "otimes", "odot",
    "cup", "cap", "setminus", "subset", "subseteq", "supset", "supseteq",
    "in", "notin", "ni", "emptyset", "varnothing", "forall", "exists",
    "neg", "lnot", "land", "lor", "wedge", "vee", "top", "bot",
    "to", "gets", "mapsto", "rightarrow", "leftarrow", "leftrightarrow",
    "Rightarrow", "Leftarrow", "Leftrightarrow", "implies", "iff",
    "le", "leq", "ge", "geq", "ne", "neq", "approx", "equiv", "sim", "simeq",
    "cong", "propto", "ll", "gg", "perp", "parallel", "mid", "vdash", "models",
    "infty", "partial", "nabla", "aleph", "hbar", "ell", "Re", "Im", "wp",
    "angle", "triangle", "prime", "dagger", "ddagger", "degree",
    (* Standard functions *)
    "sin", "cos", "tan", "cot", "sec", "csc", "arcsin", "arccos", "arctan",
    "sinh", "cosh", "tanh", "exp", "log", "ln", "lg", "det", "dim", "gcd",
    "hom", "ker", "lim", "limsup", "liminf", "max", "min", "sup", "inf",
    "arg", "deg", "Pr", "mod", "bmod", "pmod",
    (* Big operators, fractions, roots, accents *)
    "sum", "prod", "coprod", "int", "iint", "iiint", "oint",
    "bigcup", "bigcap", "bigoplus", "bigotimes", "bigwedge", "bigvee",
    "frac", "dfrac", "tfrac", "sqrt", "binom",
    "overline", "underline", "hat", "widehat", "bar", "tilde", "widetilde",
    "vec", "dot", "ddot", "check", "acute", "grave", "breve",
    (* Delimiters, spacing, math fonts *)
    "left", "right", "bigl", "bigr", "Bigl", "Bigr",
    "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
    "lvert", "rvert", "lVert", "rVert", "vert", "Vert",
    "quad", "qquad",
    "mathrm", "mathbf", "mathit", "mathsf", "mathtt", "mathcal", "mathbb",
    "mathfrak", "operatorname"
  ]

  val safeDelimCommands : StringSet.set = StringSet.fromList [
    "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
    "lvert", "rvert", "lVert", "rVert", "vert", "Vert"
  ]

  fun isSafeMathSpan (inner : string) : bool =
    let
      val m = size inner
      fun skipSpaces i =
        if i < m andalso String.sub (inner, i) = #" " then skipSpaces (i + 1)
        else i
      fun scanAlpha i =
        if i < m andalso Char.isAlpha (String.sub (inner, i)) then scanAlpha (i + 1)
        else i
      fun consumeDelim i0 =
        let val i = skipSpaces i0
        in
          if i >= m then NONE
          else
            let val c = String.sub (inner, i)
            in
              if c = #"(" orelse c = #")" orelse c = #"[" orelse c = #"]"
                 orelse c = #"." orelse c = #"|" orelse c = #"/" then
                SOME (i + 1)
              else if c = #"\\" andalso i + 1 < m then
                let val c1 = String.sub (inner, i + 1)
                in
                  if c1 = #"{" orelse c1 = #"}" orelse c1 = #"|" then
                    SOME (i + 2)
                  else if Char.isAlpha c1 then
                    let
                      val j = scanAlpha (i + 1)
                      val nm = String.substring (inner, i + 1, j - (i + 1))
                    in
                      if StringSet.member (safeDelimCommands, nm) then SOME j
                      else NONE
                    end
                  else NONE
                end
              else NONE
            end
        end
      fun walk (k, braceDepth, leftDepth) =
        if k >= m then braceDepth = 0 andalso leftDepth = 0
        else
          let
            val c = String.sub (inner, k)
            val code = Char.ord c
          in
            if code < 32 orelse code = 127
               orelse c = #"%" orelse c = #"#" orelse c = #"&"
               orelse c = #"~" orelse c = #"$" then
              false
            else if c = #"^" andalso k + 1 < m andalso String.sub (inner, k + 1) = #"^" then
              false
            else if c = #"{" then
              if braceDepth >= 16 then false
              else walk (k + 1, braceDepth + 1, leftDepth)
            else if c = #"}" then
              if braceDepth <= 0 then false
              else walk (k + 1, braceDepth - 1, leftDepth)
            else if c = #"\\" then
              if k + 1 >= m then false
              else
                let val c1 = String.sub (inner, k + 1)
                in
                  if Char.isAlpha c1 then
                    let
                      val j = scanAlpha (k + 1)
                      val cmd = String.substring (inner, k + 1, j - (k + 1))
                    in
                      if not (StringSet.member (safeMathCommands, cmd)) then false
                      else if cmd = "left" then
                        if leftDepth >= 16 then false
                        else
                          case consumeDelim j of
                            SOME j' => walk (j', braceDepth, leftDepth + 1)
                          | NONE => false
                      else if cmd = "right" then
                        if leftDepth <= 0 then false
                        else
                          case consumeDelim j of
                            SOME j' => walk (j', braceDepth, leftDepth - 1)
                          | NONE => false
                      else walk (j, braceDepth, leftDepth)
                    end
                  else if c1 = #"{" orelse c1 = #"}" orelse c1 = #"|"
                          orelse c1 = #"," orelse c1 = #";" orelse c1 = #":"
                          orelse c1 = #"!" orelse c1 = #" " then
                    walk (k + 2, braceDepth, leftDepth)
                  else false
                end
            else walk (k + 1, braceDepth, leftDepth)
          end
    in
      m > 0 andalso walk (0, 0, 0)
    end

  fun hasLineBreak (s : string) : bool =
    CharVector.exists (fn c => c = #"\n" orelse c = #"\r") s

  fun escapeLatexText (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 16)
      fun pushPlainChar c =
        case c of
          #"\\" => CharBuf.pushString (buf, "\\textbackslash{}")
        | #"{" => CharBuf.pushString (buf, "\\{")
        | #"}" => CharBuf.pushString (buf, "\\}")
        | #"$" => CharBuf.pushString (buf, "\\$")
        | #"&" => CharBuf.pushString (buf, "\\&")
        | #"%" => CharBuf.pushString (buf, "\\%")
        | #"#" => CharBuf.pushString (buf, "\\#")
        | #"_" => CharBuf.pushString (buf, "\\_")
        | #"^" => CharBuf.pushString (buf, "\\textasciicircum{}")
        | #"~" => CharBuf.pushString (buf, "\\textasciitilde{}")
        | #"\n" => CharBuf.pushString (buf, "\\\\{}")
        | #"\t" => CharBuf.pushChar (buf, #" ")
        | _ =>
            let val code = Char.ord c
            in
              if code < 32 orelse code = 127 then ()
              else CharBuf.pushChar (buf, c)
            end

      fun pushPlainRange (i, stop) =
        if i >= stop then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              (CharBuf.pushString (buf, "\\\\{}");
               if i + 1 < stop andalso String.sub (s, i + 1) = #"\n" then
                 pushPlainRange (i + 2, stop)
               else pushPlainRange (i + 1, stop))
            else
              (pushPlainChar c; pushPlainRange (i + 1, stop))
          end

      (* Find matching unescaped $ ... $ math span *)
      fun findClosingDollar i =
        if i >= n then NONE
        else if String.sub (s, i) = #"\\" then findClosingDollar (i + 2)
        else if String.sub (s, i) = #"$" then SOME i
        else findClosingDollar (i + 1)

      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              (CharBuf.pushString (buf, "\\\\{}");
               if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                 loop (i + 2)
               else loop (i + 1))
            else if c = #"\\" andalso i + 1 < n andalso String.sub (s, i + 1) = #"$" then
              (CharBuf.pushString (buf, "\\$"); loop (i + 2))
            else if c = #"$" then
              (case findClosingDollar (i + 1) of
                 SOME j =>
                   let val inner = String.substring (s, i + 1, j - i - 1)
                   in
                     if isSafeMathSpan inner then
                       (CharBuf.pushString (buf, String.substring (s, i, j - i + 1));
                        loop (j + 1))
                     else
                       (pushPlainRange (i, j + 1);
                        loop (j + 1))
                   end
               | NONE =>
                   (CharBuf.pushString (buf, "\\$"); loop (i + 1)))
            else
              (pushPlainChar c; loop (i + 1))
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun tikzShapeStyle (shp : GraphShape.t) : string * bool =
    case shp of
      GraphShape.Box => ("rectangle", false)
    | GraphShape.RoundedBox => ("rectangle, rounded corners=4pt", false)
    | GraphShape.Stadium => ("rectangle, rounded corners=10pt", false)
    | GraphShape.Pill => ("rectangle, rounded corners=10pt", false)
    | GraphShape.Circle => ("circle", false)
    | GraphShape.DoubleCircle => ("circle, double", false)
    | GraphShape.Ellipse => ("ellipse", false)
    | GraphShape.Diamond => ("diamond, aspect=1.6", false)
    | GraphShape.MDiamond => ("diamond, double, aspect=1.6", false)
    | GraphShape.MSquare => ("rectangle, double", false)
    | GraphShape.MCircle => ("circle, double", false)
    | GraphShape.Triangle => ("isosceles triangle, shape border rotate=90", false)
    | GraphShape.InvTriangle => ("isosceles triangle, shape border rotate=270", false)
    | GraphShape.Pentagon => ("regular polygon, regular polygon sides=5", false)
    | GraphShape.Hexagon => ("regular polygon, regular polygon sides=6", false)
    | GraphShape.Septagon => ("regular polygon, regular polygon sides=7", false)
    | GraphShape.Octagon => ("regular polygon, regular polygon sides=8", false)
    | GraphShape.DoubleOctagon => ("regular polygon, regular polygon sides=8, double", false)
    | GraphShape.TripleOctagon => ("regular polygon, regular polygon sides=8, double", false)
    | GraphShape.Trapezium => ("trapezium", false)
    | GraphShape.Star => ("star, star points=5", false)
    | GraphShape.Cylinder => ("cylinder, shape border rotate=90, aspect=0.35", false)
    | GraphShape.FlowchartDecision => ("diamond, aspect=1.6", false)
    | GraphShape.FlowchartProcess => ("rectangle", false)
    | GraphShape.FlowchartIo => ("trapezium, trapezium left angle=70, trapezium right angle=110", false)
    | GraphShape.FlowchartDb => ("cylinder, shape border rotate=90, aspect=0.35", false)
    | GraphShape.Plain => ("rectangle, draw=none, fill=none", false)
    | GraphShape.Plaintext => ("rectangle, draw=none, fill=none", false)
    | GraphShape.Point => ("circle, inner sep=1.5pt", false)
    | GraphShape.CustomContours _ => ("rectangle", true)
    | GraphShape.CustomDraw _ => ("rectangle", true)
    | _ => ("rectangle, rounded corners=3pt", false)

  datatype doc_line =
      Line of string
    | Nest of int * doc_line list

  fun renderDocLines (docs : doc_line list) : string =
    let
      val buf = CharBuf.new 1024
      fun pushSpaces 0 = ()
        | pushSpaces k = (CharBuf.pushChar (buf, #" "); pushSpaces (k - 1))
      fun walk (indent, []) = ()
        | walk (indent, Line s :: rest) =
            (pushSpaces indent;
             CharBuf.pushString (buf, s);
             CharBuf.pushChar (buf, #"\n");
             walk (indent, rest))
        | walk (indent, Nest (delta, inner) :: rest) =
            (walk (indent + delta, inner);
             walk (indent, rest))
    in
      walk (0, docs);
      CharBuf.toString buf
    end

  fun toTikzInternal (opts : tikz_options, isDirectedFn : Graph.edge_id -> bool,
                      lay : GraphGeom.layout, nodeLabelFn : Graph.node_id -> string option,
                      edgeLabelFn : Graph.edge_id -> string option,
                      nodeFillFn : Graph.node_id -> Color.t,
                      nodeStrokeFn : Graph.node_id -> Color.t,
                      edgeStrokeFn : Graph.edge_id -> Color.t,
                      edgeWidthFn : Graph.edge_id -> real) : string =
    let
      val () =
        if Real.isFinite (#scale opts) andalso #scale opts > 0.0 then ()
        else raise GraphError.GraphError {
          code = GraphError.InvalidArgument,
          message = "GraphVizTikz.toTikz: scale must be positive and finite"
        }
      val () =
        if isValidUnit (#unit opts) then ()
        else raise GraphError.GraphError {
          code = GraphError.InvalidArgument,
          message = "GraphVizTikz.toTikz: invalid TeX length unit"
        }
      val () =
        if not (#standalone opts) orelse isValidDocumentClass (#documentClass opts) then ()
        else raise GraphError.GraphError {
          code = GraphError.InvalidArgument,
          message = "GraphVizTikz.toTikz: invalid LaTeX documentClass"
        }
      val unitStr = #unit opts
      val maxYRaw =
        case #bounds lay of
          G.Box b => #maxY b
        | G.EmptyBox => #heightPt lay
      val maxY = if Real.isFinite maxYRaw then maxYRaw else 0.0

      fun tx (x : real) = formatRealFixed (2, x)
      fun ty (y : real) =
        let val y' = if #flipY opts then maxY - y else y
        in formatRealFixed (2, y') end
      fun ptStr (p : G.point) = "(" ^ tx (#x p) ^ ", " ^ ty (#y p) ^ ")"
      fun dimStr (v : real) =
        let val vSafe = if Real.isFinite v then Real.max (1.0, v) else 1.0
        in formatRealFixed (2, vSafe) ^ unitStr end

      (* Deduplicated RGB color definitions *)
      val colorTable : string StringTable.table = StringTable.new 16
      val colorDefsRev = ref ([] : (string * int * int * int) list)
      val colorCount = ref 0
      fun internColor (c : Color.t) : string =
        let
          val s8 = Color.toSrgb8 c
          val r = Word8.toInt (#r s8)
          val g = Word8.toInt (#g s8)
          val b = Word8.toInt (#b s8)
          val key = Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b
        in
          case StringTable.find (colorTable, key) of
            SOME nm => nm
          | NONE =>
              let
                val idx = !colorCount
                val () = colorCount := idx + 1
                val nm = "gvcol" ^ Int.toString idx
              in
                StringTable.insert (colorTable, key, nm);
                colorDefsRev := (nm, r, g, b) :: !colorDefsRev;
                nm
              end
        end

      (* Pre-register default colors *)
      val clusFillC = Color.fromRgb8 (247, 249, 252)
      val clusStrokeC = Color.fromRgb8 (165, 178, 198)
      val clusFillNm = internColor clusFillC
      val clusStrokeNm = internColor clusStrokeC
      val portFillNm = internColor (Color.fromRgb8 (48, 76, 120))

      val clusterLblMap = Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
        case #owner lg of
          GraphGeom.LabelCluster cid => IntMap.insert (m, cid, lg)
        | _ => m) IntMap.empty (#labels lay)

      (* Clusters *)
      val clusterDocs =
        if not (#showClusters opts) orelse Vector.length (#clusters lay) = 0 then []
        else
          let
            val items = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
              let
                val bx = #box cg
                val pLL = G.pt (#minX bx, #maxY bx)
                val pUR = G.pt (#maxX bx, #minY bx)
                val lblOpt = IntMap.find (clusterLblMap, #cluster cg)
                val drawDoc = Line (
                  "\\draw[fill=" ^ clusFillNm ^ ", draw=" ^ clusStrokeNm
                  ^ ", rounded corners=5pt, dashed, line width=0.8pt] "
                  ^ ptStr pLL ^ " rectangle " ^ ptStr pUR ^ ";")
                val lblDocs =
                  case lblOpt of
                    NONE => []
                  | SOME lg =>
                      let
                        val alignOpt = if hasLineBreak (#text lg) then ", align=left" else ""
                      in
                        [Line ("\\node[anchor=north west, font=\\footnotesize\\bfseries, text=black"
                               ^ alignOpt ^ "] at ("
                               ^ tx (#minX bx + 4.0) ^ ", " ^ ty (#minY bx + 2.0) ^ ") {"
                               ^ escapeLatexText (#text lg) ^ "};")]
                      end
              in
                drawDoc :: (lblDocs @ acc)
              end) [] (#clusters lay)
          in
            [Line "\\begin{scope}[on background layer]",
             Nest (2, items),
             Line "\\end{scope}"]
          end

      (* Edges *)
      fun segToTikzPath (s : G.segment) : string =
        case s of
          G.SegLine (_, b) => " -- " ^ ptStr b
        | G.SegQuad (a, c, b) =>
            let val (_, c1, c2, d) = G.quadToCubic (a, c, b)
            in " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d end
        | G.SegCubic (_, c1, c2, d) =>
            " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d
        | G.SegArc a =>
            let val cs = G.arcToCubics a
            in
              String.concat (List.map (fn (_, c1, c2, d) =>
                " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d) cs)
            end

      val edgeDocs = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        case #segments eg of
          [] => acc
        | s0 :: _ =>
            let
              val eid = #edge eg
              val ecNm = internColor (edgeStrokeFn eid)
              val ewRaw = edgeWidthFn eid
              val ew = formatRealFixed (2, if Real.isFinite ewRaw then Real.max (0.3, ewRaw) else 0.9)
              val arrowOpt = if isDirectedFn eid then "-{Stealth[length=5pt,width=3.8pt]}, " else ""
              val startStr = ptStr (G.segmentStart s0)
              val segStr = String.concat (List.map segToTikzPath (#segments eg))
              val drawLine = Line (
                "\\draw[" ^ arrowOpt ^ "draw=" ^ ecNm ^ ", line width=" ^ ew ^ "pt] "
                ^ startStr ^ segStr ^ ";")
              val juncs = List.map (fn jp =>
                Line ("\\fill[" ^ ecNm ^ "] " ^ ptStr jp ^ " circle (2pt);")) (#junctionPoints eg)
            in
              drawLine :: (juncs @ acc)
            end) [] (#edges lay)

      (* Nodes *)
      fun contourToTikzDraw (contours : G.segment list list, fillNm : string, strokeNm : string) : string list =
        List.mapPartial (fn segs =>
          case segs of
            [] => NONE
          | s0 :: _ =>
              SOME ("\\draw[fill=" ^ fillNm ^ ", draw=" ^ strokeNm ^ ", line width=0.9pt] "
                    ^ ptStr (G.segmentStart s0) ^ String.concat (List.map segToTikzPath segs) ^ " -- cycle;")) contours

      val nodeDocs = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        let
          val u = #node ng
          val sz = G.boxSize (#box ng)
          val fillC = nodeFillFn u
          val strokeC = nodeStrokeFn u
          val fillNm = internColor fillC
          val strokeNm = internColor strokeC
          val (shpOptStr, isCustom) = tikzShapeStyle (#shape ng)
          val lblStr = Option.getOpt (nodeLabelFn u, "")
          val alignOpt = if hasLineBreak lblStr then ", align=center" else ""
          val escapedLbl = escapeLatexText lblStr
          val customDraws =
            if isCustom then
              List.map Line (contourToTikzDraw (GraphShape.outerContours (#shape ng, #box ng), fillNm, strokeNm))
            else []
          val drawAndFill =
            if isCustom then "draw=none, fill=none"
            else
              case #shape ng of
                GraphShape.Plain => "draw=none, fill=none"
              | GraphShape.Plaintext => "draw=none, fill=none"
              | GraphShape.Point => "draw=" ^ strokeNm ^ ", fill=" ^ strokeNm
              | _ => "draw=" ^ strokeNm ^ ", fill=" ^ fillNm
          val nodeLine = Line (
            "\\node[" ^ shpOptStr ^ ", " ^ drawAndFill ^ ", line width=0.9pt, "
            ^ "minimum width=" ^ dimStr (#width sz) ^ ", minimum height=" ^ dimStr (#height sz)
            ^ ", inner sep=2pt" ^ alignOpt ^ "] (" ^ formatNodeId u ^ ") at "
            ^ ptStr (#center ng) ^ " {" ^ escapedLbl ^ "};")
        in
          customDraws @ (nodeLine :: acc)
        end) [] (#nodes lay)

      (* Ports *)
      val portDocs =
        if not (#showPorts opts) then []
        else
          Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
            Line ("\\filldraw[fill=" ^ portFillNm ^ ", draw=white, line width=0.5pt] "
                  ^ ptStr (#pos pg) ^ " circle (2pt);") :: acc) [] (#ports lay)

      (* Edge and port labels *)
      val labelDocs = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
        if #text lg = "" then acc
        else
          case #owner lg of
            GraphGeom.LabelNode _ => acc (* Already rendered inside \node *)
          | GraphGeom.LabelCluster _ => acc (* Rendered in cluster scope *)
          | GraphGeom.LabelEdge eid =>
              let
                val txt = case edgeLabelFn eid of SOME s => s | NONE => #text lg
                val alignOpt = if hasLineBreak txt then ", align=center" else ""
              in
                Line ("\\node[fill=white, fill opacity=0.88, text opacity=1, inner sep=1.5pt, font=\\scriptsize"
                      ^ alignOpt ^ "] at " ^ ptStr (#anchor lg) ^ " {" ^ escapeLatexText txt ^ "};") :: acc
              end
          | GraphGeom.LabelPort _ =>
              let val alignOpt = if hasLineBreak (#text lg) then ", align=center" else ""
              in
                Line ("\\node[fill=white, fill opacity=0.85, text opacity=1, inner sep=1pt, font=\\tiny"
                      ^ alignOpt ^ "] at "
                      ^ ptStr (#anchor lg) ^ " {" ^ escapeLatexText (#text lg) ^ "};") :: acc
              end) [] (#labels lay)

      (* Title *)
      val titleDocs =
        case #title opts of
          NONE => []
        | SOME t =>
            let
              val cx =
                case #bounds lay of
                  G.Box b => 0.5 * (#minX b + #maxX b)
                | G.EmptyBox => 0.5 * #widthPt lay
              val topY =
                case #bounds lay of
                  G.Box b => #minY b - 14.0
                | G.EmptyBox => ~14.0
              val alignOpt = if hasLineBreak t then ", align=center" else ""
            in
              [Line ("\\node[font=\\bfseries" ^ alignOpt ^ "] at (" ^ tx cx ^ ", " ^ ty topY ^ ") {" ^ escapeLatexText t ^ "};")]
            end

      val colorDefDocs = List.foldl (fn ((nm, r, g, b), acc) =>
        Line ("\\definecolor{" ^ nm ^ "}{RGB}{" ^ Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b ^ "}") :: acc)
        [] (!colorDefsRev)

      val picOpts =
        let
          val xPart = "x=1" ^ unitStr ^ ", y=1" ^ unitStr
          val scPart =
            if Real.abs (#scale opts - 1.0) <= 1.0e~9 then ""
            else ", scale=" ^ formatRealFixed (3, #scale opts)
        in
          "[" ^ xPart ^ scPart ^ "]"
        end

      val _ = #useCalcCoords opts

      val picBody =
        colorDefDocs @ clusterDocs @ edgeDocs @ nodeDocs @ portDocs @ labelDocs @ titleDocs
      val tikzPic =
        [Line ("\\begin{tikzpicture}" ^ picOpts),
         Nest (2, picBody),
         Line "\\end{tikzpicture}"]

      val fullDoc =
        if not (#standalone opts) then tikzPic
        else
          let
            val docCls =
              if #documentClass opts = "standalone" then
                "\\documentclass[tikz,border=8pt]{standalone}"
              else "\\documentclass{" ^ #documentClass opts ^ "}"
            val preamble =
              [Line docCls,
               Line "\\usepackage{xcolor}",
               Line "\\usepackage{tikz}",
               Line "\\usepackage{amsmath,amssymb}"]
              @ (if #emitPreambleLibraries opts then
                   [Line "\\usetikzlibrary{arrows.meta,shapes.geometric,shapes.symbols,backgrounds,fit,positioning,calc}"]
                 else [])
              @ (if #documentClass opts = "standalone" then []
                 else [Line "\\pagestyle{empty}"])
          in
            preamble @ [Line "\\begin{document}"] @ tikzPic @ [Line "\\end{document}"]
          end
    in
      renderDocLines fullDoc
    end

  fun toTikz (opts : tikz_options) (cg : GraphViz.compiled_graph) : string =
    let
      val lay = #layout cg
      val nodeLblMap = Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
        case #owner lg of
          GraphGeom.LabelNode u => IntMap.insert (m, u, #text lg)
        | _ => m) IntMap.empty (#labels lay)
      val edgeLblMap = Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
        case #owner lg of
          GraphGeom.LabelEdge e => IntMap.insert (m, e, #text lg)
        | _ => m) IntMap.empty (#labels lay)
      val defFill = Option.getOpt (#nodeFillDefault opts, #nodeFill GraphTheme.tikz)
      val defStroke = Option.getOpt (#nodeStrokeDefault opts, #nodeStroke GraphTheme.tikz)
      val defEdge = Option.getOpt (#edgeStrokeDefault opts, #edgeStroke GraphTheme.tikz)
    in
      toTikzInternal (
        opts,
        fn _ => true,
        lay,
        fn u => IntMap.find (nodeLblMap, u),
        fn e => IntMap.find (edgeLblMap, e),
        fn _ => defFill,
        fn _ => defStroke,
        fn _ => defEdge,
        fn _ => 0.9
      )
    end

  fun toTikzFromLayout (opts : tikz_options) {graph, layout, nodeLabel, edgeLabel} : string =
    let
      val defFill = Option.getOpt (#nodeFillDefault opts, #nodeFill GraphTheme.tikz)
      val defStroke = Option.getOpt (#nodeStrokeDefault opts, #nodeStroke GraphTheme.tikz)
      val defEdge = Option.getOpt (#edgeStrokeDefault opts, #edgeStroke GraphTheme.tikz)
      fun isDir eid =
        case Graph.findEdge (graph, eid) of
          SOME info => #directed info
        | NONE => Graph.direction graph <> Graph.Undirected
      fun nLbl u =
        case Graph.findNode (graph, u) of
          SOME nd => nodeLabel (u, nd)
        | NONE => NONE
      fun eLbl eid =
        case Graph.findEdge (graph, eid) of
          SOME info => edgeLabel (eid, #data info)
        | NONE => NONE
    in
      toTikzInternal (
        opts,
        isDir,
        layout,
        nLbl,
        eLbl,
        fn _ => defFill,
        fn _ => defStroke,
        fn _ => defEdge,
        fn _ => 0.9
      )
    end
end
