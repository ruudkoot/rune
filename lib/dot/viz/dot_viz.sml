(* Visual bridge between Graphviz DOT, HTML-like labels, and xdot streams
   and pure-native GraphViz diagrams, DrawTable layouts, and Draw.scene.

   Implements: DOT_VIZ *)
structure DotViz :> DOT_VIZ =
struct
  structure G = Geom2d
  structure P = DrawPath

  (* ---- Small utilities ---- *)

  fun asciiLower (s : string) : string =
    String.map Char.toLower s

  fun asciiUpper (s : string) : string =
    String.map Char.toUpper s

  fun asciiTrim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun startsWith {prefix : string, text : string} : bool =
    let
      val pn = String.size prefix
      val tn = String.size text
    in
      tn >= pn andalso String.substring (text, 0, pn) = prefix
    end

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else
      let
        val rounded = Real.fromInt (Real.round (x * 1000.0)) / 1000.0
        val v = if Real.abs rounded < 1.0e~6 then 0.0 else rounded
        val s = Real.toString v
        val n = String.size s
        fun fix (i, acc) =
          if i >= n then String.concat (List.rev acc)
          else
            let val c = String.sub (s, i)
            in fix (i + 1, (if c = #"~" then "-" else String.str c) :: acc) end
      in
        fix (0, [])
      end

  fun fmtPt (x : real, y : real) : string =
    fmtReal x ^ "," ^ fmtReal y

  fun unescapeEscapes (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val nx = String.sub (s, i + 1)
              in
                case nx of
                  #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | #"l" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | #"r" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                | _ => (CharBuf.pushChar (buf, nx); loop (i + 2))
              end
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun findRawAttr (raw : DotAst.attr list, keyLower : string) : string option =
    List.foldl (fn ({name, value}, acc) =>
      if asciiLower (DotAst.idValue name) = keyLower then SOME (DotAst.idValue value)
      else acc) NONE raw

  fun findRawAttrs (raw : DotAst.attr list, keysLower : string list) : string list =
    List.mapPartial (fn {name, value} =>
      let val k = asciiLower (DotAst.idValue name)
      in if List.exists (fn target => target = k) keysLower then SOME (DotAst.idValue value) else NONE end) raw

  fun parseOptReal (sOpt : string option) : real option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case Real.fromString (asciiTrim s) of
           SOME v => if Real.isFinite v then SOME v else NONE
         | NONE => NONE)

  fun parseOptInt (sOpt : string option) : int option =
    case sOpt of
      NONE => NONE
    | SOME s => Int.fromString (asciiTrim s)

  fun parseOptBool (sOpt : string option) : bool =
    case sOpt of
      NONE => false
    | SOME s =>
        (case asciiLower (asciiTrim s) of
           "true" => true
         | "1" => true
         | "yes" => true
         | _ => false)

  fun containsIgnoreCase (haystack : string, needleLower : string) : bool =
    String.isSubstring needleLower (asciiLower haystack)

  (* ---- HTML <TABLE> -> DrawTable.table ---- *)

  fun parseSidesOpt (sOpt : string option) : DrawTable.sides option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        let
          val u = asciiUpper (asciiTrim s)
        in
          if u = "" then NONE
          else
            SOME {
              left = CharVector.exists (fn c => c = #"L") u,
              right = CharVector.exists (fn c => c = #"R") u,
              top = CharVector.exists (fn c => c = #"T") u,
              bottom = CharVector.exists (fn c => c = #"B") u
            }
        end

  fun mapHtmlHAlign (aOpt : DotHtml.align option) : DrawTable.h_align =
    case aOpt of
      SOME DotHtml.AlignLeft => DrawTable.Left
    | SOME DotHtml.AlignRight => DrawTable.Right
    | _ => DrawTable.Center

  fun mapHtmlVAlign (vOpt : DotHtml.valign option) : DrawTable.v_align =
    case vOpt of
      SOME DotHtml.VAlignTop => DrawTable.Top
    | SOME DotHtml.VAlignBottom => DrawTable.Bottom
    | _ => DrawTable.Middle

  fun subTableText (DotHtml.TableNode {rows, ...}) : string =
    let
      fun rowText (DotHtml.Hr) = NONE
        | rowText (DotHtml.Tr {cells, ...}) =
            let
              val parts = List.mapPartial (fn item =>
                case item of
                  DotHtml.Vr => NONE
                | DotHtml.TdCell (DotHtml.Td {content, ...}) =>
                    (case content of
                       DotHtml.CellEmpty => SOME ""
                     | DotHtml.CellInline inls => SOME (DotHtml.toPlainText (DotHtml.Inline inls))
                     | DotHtml.CellTable sub => SOME (subTableText sub))) cells
            in
              if List.null parts then NONE else SOME (String.concatWith " | " parts)
            end
    in
      String.concatWith "\n" (List.mapPartial rowText rows)
    end

  fun inlineExtract (schemeOpt : string option) (inls : DotHtml.inline list)
      : string * real option * Color.t option =
    let
      val szRef = ref (NONE : real option)
      val colRef = ref (NONE : Color.t option)
      fun walk [] = []
        | walk (it :: rest) =
            let
              val headStr =
                case it of
                  DotHtml.Text s => s
                | DotHtml.Br _ => "\n"
                | DotHtml.Bold xs => String.concat (walk xs)
                | DotHtml.Italic xs => String.concat (walk xs)
                | DotHtml.Underline xs => String.concat (walk xs)
                | DotHtml.Overline xs => String.concat (walk xs)
                | DotHtml.Strike xs => String.concat (walk xs)
                | DotHtml.Sub xs => String.concat (walk xs)
                | DotHtml.Sup xs => String.concat (walk xs)
                | DotHtml.Font (fs, xs) =>
                    (case (#pointSize fs, !szRef) of
                       (SOME sz, NONE) => if Real.isFinite sz andalso sz > 0.0 then szRef := SOME sz else ()
                     | _ => ();
                     case (#color fs, !colRef) of
                       (SOME cs, NONE) =>
                         (case DotAttr.resolveColor schemeOpt cs of
                            SOME c => colRef := SOME c
                          | NONE => ())
                     | _ => ();
                     String.concat (walk xs))
                | DotHtml.Img _ => ""
            in
              headStr :: walk rest
            end
      val txt = String.concat (walk inls)
    in
      (txt, !szRef, !colRef)
    end

  fun htmlToDrawTable {table = DotHtml.TableNode {attrs = tAttrs, rows},
                       defaultFontSizePt, defaultColor, defaultFill, colorscheme}
      : DrawTable.table =
    let
      val tblBorderInt = Int.max (0, Option.getOpt (#border tAttrs, 1))
      val cellBorderDefault = Int.max (0, Option.getOpt (#cellborder tAttrs, 1))
      val cellPadDefault = Real.fromInt (Int.max (0, Option.getOpt (#cellpadding tAttrs, 4)))
      val cellSpacing = Real.fromInt (Int.max (0, Option.getOpt (#cellspacing tAttrs, 0)))
      val tblFill =
        case Option.mapPartial (DotAttr.resolveColor colorscheme) (#bgcolor tAttrs) of
          SOME c => SOME c
        | NONE => defaultFill
      val tblBorderColor =
        getOpt (Option.mapPartial (DotAttr.resolveColor colorscheme) (#color tAttrs), defaultColor)
      val tblRounded =
        case #style tAttrs of
          SOME st => containsIgnoreCase (st, "rounded")
        | NONE => false
      val tblSides = getOpt (parseSidesOpt (#sides tAttrs), DrawTable.allSides)

      val occupied : (int * int) list ref = ref []
      fun isOcc (r, c) = List.exists (fn (rr, cc) => rr = r andalso cc = c) (!occupied)
      fun markOcc (r0, c0, rs, cs) =
        let
          fun loopR r =
            if r >= r0 + rs then ()
            else
              let
                fun loopC c =
                  if c >= c0 + cs then ()
                  else (occupied := (r, c) :: !occupied; loopC (c + 1))
              in
                loopC c0;
                loopR (r + 1)
              end
        in
          loopR r0
        end

      val cellsAcc : DrawTable.cell list ref = ref []
      val rowIdxRef = ref 0
      val pendingHrRef = ref false

      val () = List.app (fn rowItem =>
        case rowItem of
          DotHtml.Hr => pendingHrRef := true
        | DotHtml.Tr {attrs = _, cells = items} =>
            let
              val r = !rowIdxRef
              val hrTop = !pendingHrRef
              val colRef = ref 0
              val vrLeftRef = ref false

              val () = List.app (fn item =>
                case item of
                  DotHtml.Vr => vrLeftRef := true
                | DotHtml.TdCell (DotHtml.Td {attrs = tdA, content}) =>
                    let
                      fun nextFreeCol c = if isOcc (r, c) then nextFreeCol (c + 1) else c
                      val c = nextFreeCol (!colRef)
                      val rs = Int.max (1, #rowspan tdA)
                      val cs = Int.max (1, #colspan tdA)
                      val () = markOcc (r, c, rs, cs)
                      val vrLeft = !vrLeftRef
                      val () = vrLeftRef := false
                      val () = colRef := c + cs

                      val (txt, fontSzOpt, fontColOpt) =
                        case content of
                          DotHtml.CellEmpty => ("", NONE, NONE)
                        | DotHtml.CellInline inls => inlineExtract colorscheme inls
                        | DotHtml.CellTable subTbl => (subTableText subTbl, NONE, NONE)

                      val tdFill = Option.mapPartial (DotAttr.resolveColor colorscheme) (#bgcolor tdA)
                      val tdBorderCol = Option.mapPartial (DotAttr.resolveColor colorscheme) (#color tdA)
                      val baseBwInt = Option.getOpt (#border tdA, cellBorderDefault)
                      val baseSides = getOpt (parseSidesOpt (#sides tdA), DrawTable.allSides)
                      val (effBw, effSides) =
                        if baseBwInt > 0 then
                          (Real.fromInt baseBwInt, baseSides)
                        else if hrTop orelse vrLeft then
                          (1.0, {
                            left = vrLeft,
                            right = false,
                            top = hrTop,
                            bottom = false
                          })
                        else
                          (0.0, DrawTable.noSides)

                      val tdPad =
                        case #cellpadding tdA of
                          SOME p => SOME (Real.fromInt (Int.max (0, p)))
                        | NONE => NONE
                      val tdCorner =
                        case #style tdA of
                          SOME st => if containsIgnoreCase (st, "rounded") then 5.0 else 0.0
                        | NONE => 0.0
                      val minW =
                        case #width tdA of
                          SOME w => Real.fromInt (Int.max (0, w))
                        | NONE => 0.0
                      val minH =
                        case #height tdA of
                          SOME h => Real.fromInt (Int.max (0, h))
                        | NONE => 0.0
                      val cell : DrawTable.cell = {
                        row = r,
                        col = c,
                        rowspan = rs,
                        colspan = cs,
                        text = txt,
                        fontSizePt = fontSzOpt,
                        textColor = fontColOpt,
                        fill = tdFill,
                        borderWidthPt = SOME effBw,
                        borderColor = tdBorderCol,
                        sides = SOME effSides,
                        cornerRadiusPt = tdCorner,
                        paddingPt = tdPad,
                        hAlign = mapHtmlHAlign (#align tdA),
                        vAlign = mapHtmlVAlign (#valign tdA),
                        minWidthPt = minW,
                        minHeightPt = minH,
                        port = #port tdA
                      }
                    in
                      cellsAcc := cell :: !cellsAcc
                    end) items
            in
              pendingHrRef := false;
              rowIdxRef := r + 1
            end) rows

      val cells = List.rev (!cellsAcc)
      val defSz = if Real.isFinite defaultFontSizePt andalso defaultFontSizePt > 0.0 then defaultFontSizePt else 10.0
      val _ = defSz
    in
      {
        cells = cells,
        cellSpacingPt = cellSpacing,
        paddingPt = cellPadDefault,
        borderWidthPt = Real.fromInt tblBorderInt,
        borderColor = tblBorderColor,
        fill = tblFill,
        cornerRadiusPt = if tblRounded then 6.0 else 0.0,
        sides = tblSides,
        defaultTextColor = defaultColor,
        maxCellWidthPt = NONE
      }
    end

  (* ---- DOT -> GraphViz.diagram ---- *)

  fun mapDotShape (na : DotAttr.node_attrs) : GraphShape.t =
    let
      val isRounded = List.exists (fn s => s = DotAttr.StyleRounded) (#style na)
    in
      case #shape na of
        NONE => if isRounded then GraphShape.RoundedBox else GraphShape.Ellipse
      | SOME sk =>
          (case sk of
             DotAttr.ShapeBox => if isRounded then GraphShape.RoundedBox else GraphShape.Box
           | DotAttr.ShapeRect => if isRounded then GraphShape.RoundedBox else GraphShape.Box
           | DotAttr.ShapeRectangle => if isRounded then GraphShape.RoundedBox else GraphShape.Box
           | DotAttr.ShapeSquare => if isRounded then GraphShape.RoundedBox else GraphShape.Box
           | DotAttr.ShapeEllipse => GraphShape.Ellipse
           | DotAttr.ShapeOval => GraphShape.Ellipse
           | DotAttr.ShapeCircle => GraphShape.Circle
           | DotAttr.ShapePoint => GraphShape.Point
           | DotAttr.ShapeEgg => GraphShape.Egg
           | DotAttr.ShapeTriangle => GraphShape.Triangle
           | DotAttr.ShapePlaintext => GraphShape.Plaintext
           | DotAttr.ShapePlain => GraphShape.Plain
           | DotAttr.ShapeNone => GraphShape.Plain
           | DotAttr.ShapeUnderline => GraphShape.Plain
           | DotAttr.ShapeDiamond => GraphShape.Diamond
           | DotAttr.ShapeTrapezium => GraphShape.Trapezium
           | DotAttr.ShapeParallelogram => GraphShape.Parallelogram
           | DotAttr.ShapeHouse => GraphShape.House
           | DotAttr.ShapePentagon => GraphShape.Pentagon
           | DotAttr.ShapeHexagon => GraphShape.Hexagon
           | DotAttr.ShapeSeptagon => GraphShape.Septagon
           | DotAttr.ShapeOctagon => GraphShape.Octagon
           | DotAttr.ShapeDoublecircle => GraphShape.DoubleCircle
           | DotAttr.ShapeDoubleoctagon => GraphShape.DoubleOctagon
           | DotAttr.ShapeTripleoctagon => GraphShape.TripleOctagon
           | DotAttr.ShapeInvtriangle => GraphShape.InvTriangle
           | DotAttr.ShapeInvtrapezium => GraphShape.Trapezium
           | DotAttr.ShapeInvhouse => GraphShape.InvHouse
           | DotAttr.ShapeMdiamond => GraphShape.MDiamond
           | DotAttr.ShapeMsquare => GraphShape.MSquare
           | DotAttr.ShapeMcircle => GraphShape.MCircle
           | DotAttr.ShapeStar => GraphShape.Star
           | DotAttr.ShapeCylinder => GraphShape.Cylinder
           | DotAttr.ShapeNote => GraphShape.Note
           | DotAttr.ShapeTab => GraphShape.Tab
           | DotAttr.ShapeFolder => GraphShape.Folder
           | DotAttr.ShapeBox3d => GraphShape.Box3d
           | DotAttr.ShapeComponent => GraphShape.Component
           | DotAttr.ShapeRecord => GraphShape.Record
           | DotAttr.ShapeMrecord => GraphShape.MRecord
           | DotAttr.ShapePolygon =>
               let
                 val sides = Int.max (3, Option.getOpt (parseOptInt (findRawAttr (#raw na, "sides")), 4))
                 val skew = Option.getOpt (parseOptReal (findRawAttr (#raw na, "skew")), 0.0)
                 val dist = Option.getOpt (parseOptReal (findRawAttr (#raw na, "distortion")), 0.0)
                 val orient = Option.getOpt (parseOptReal (findRawAttr (#raw na, "orientation")), 0.0)
                 val periph = Int.max (1, Option.getOpt (parseOptInt (findRawAttr (#raw na, "peripheries")), 1))
               in
                 GraphShape.Polygon {
                   sides = sides,
                   skew = skew,
                   distortion = dist,
                   orientationDeg = orient,
                   peripheries = periph
                 }
               end
           | DotAttr.ShapeCustom s =>
               (case GraphShape.fromName s of
                  SOME shp => shp
                | NONE =>
                    let val lower = asciiLower s
                    in
                      case GraphShape.fromName lower of
                        SOME shp => shp
                      | NONE => if isRounded then GraphShape.RoundedBox else GraphShape.Box
                    end))
    end

  fun isTableDotShape (shp : GraphShape.t) : bool =
    case shp of
      GraphShape.Record => true
    | GraphShape.MRecord => true
    | GraphShape.UmlClass => true
    | _ => false

  fun extractRankConstraints (ast : DotAst.graph, nameToNode : Graph.node_id StringMap.map)
      : GraphLayered.rank_constraint list =
    let
      fun collectFromSubgraph (DotAst.Subgraph {stmts, ...}) : GraphLayered.rank_constraint list =
        let
          val rankOpt = ref (NONE : string option)
          val nodesAcc = ref ([] : Graph.node_id list)
          val nestedAcc = ref ([] : GraphLayered.rank_constraint list)
          fun addNodeId (nid : DotAst.node_id) =
            case StringMap.find (nameToNode, DotAst.idValue (#id nid)) of
              SOME u => nodesAcc := u :: !nodesAcc
            | NONE => ()
          fun addEndpoint (DotAst.NodeEndpoint nid) = addNodeId nid
            | addEndpoint (DotAst.SubgraphEndpoint sg) =
                nestedAcc := collectFromSubgraph sg @ !nestedAcc
          val () = List.app (fn st =>
            case st of
              DotAst.GraphAttr {name, value} =>
                if asciiLower (DotAst.idValue name) = "rank" then
                  rankOpt := SOME (asciiLower (DotAst.idValue value))
                else ()
            | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
                List.app (fn {name, value} =>
                  if asciiLower (DotAst.idValue name) = "rank" then
                    rankOpt := SOME (asciiLower (DotAst.idValue value))
                  else ()) (DotAst.flattenAttrs attrs)
            | DotAst.NodeStmt {node, ...} => addNodeId node
            | DotAst.EdgeStmt {head, rest, ...} =>
                (addEndpoint head; List.app (fn (_, ep) => addEndpoint ep) rest)
            | DotAst.SubgraphStmt sg =>
                nestedAcc := collectFromSubgraph sg @ !nestedAcc
            | DotAst.AttrStmt _ => ()) stmts
          val us = List.rev (!nodesAcc)
          val own =
            case (!rankOpt, us) of
              (SOME "same", _ :: _) => [GraphLayered.RankSame us]
            | (SOME "min", _ :: _) => [GraphLayered.RankMin us]
            | (SOME "max", _ :: _) => [GraphLayered.RankMax us]
            | (SOME "source", _ :: _) => [GraphLayered.RankSource us]
            | (SOME "sink", _ :: _) => [GraphLayered.RankSink us]
            | _ => []
        in
          own @ !nestedAcc
        end

      fun walkStmts [] = []
        | walkStmts (DotAst.SubgraphStmt sg :: rest) = collectFromSubgraph sg @ walkStmts rest
        | walkStmts (DotAst.EdgeStmt {head, rest = ch, ...} :: rest) =
            let
              fun epSub (DotAst.SubgraphEndpoint sg) = collectFromSubgraph sg
                | epSub _ = []
            in
              epSub head @ List.concat (List.map (fn (_, ep) => epSub ep) ch) @ walkStmts rest
            end
        | walkStmts (_ :: rest) = walkStmts rest
    in
      walkStmts (#stmts ast)
    end

  fun parsePortAndCompass (spec : string) : string option * GraphPort.compass option =
    let
      val parts = String.fields (fn c => c = #":") spec
    in
      case parts of
        [a] =>
          (case GraphPort.parseCompass a of
             SOME c => (NONE, SOME c)
           | NONE => (if a = "" then NONE else SOME a, NONE))
      | [a, b] =>
          (case GraphPort.parseCompass b of
             SOME c => (if a = "" then NONE else SOME a, SOME c)
           | NONE => (SOME spec, NONE))
      | _ => (SOME spec, NONE)
    end

  fun compassPortSpec (id : string, comp : GraphPort.compass) : GraphPort.port_spec =
    let
      val (side, ratio) =
        case comp of
          GraphPort.CompassN => (GraphPort.PortNorth, SOME 0.5)
        | GraphPort.CompassNE => (GraphPort.PortNorth, SOME 1.0)
        | GraphPort.CompassE => (GraphPort.PortEast, SOME 0.5)
        | GraphPort.CompassSE => (GraphPort.PortSouth, SOME 1.0)
        | GraphPort.CompassS => (GraphPort.PortSouth, SOME 0.5)
        | GraphPort.CompassSW => (GraphPort.PortSouth, SOME 0.0)
        | GraphPort.CompassW => (GraphPort.PortWest, SOME 0.5)
        | GraphPort.CompassNW => (GraphPort.PortNorth, SOME 0.0)
        | GraphPort.CompassC => (GraphPort.PortFree, NONE)
    in
      {
        id = id,
        side = side,
        order = 0,
        ratio = ratio,
        borderOffsetPt = 0.0,
        localOffset = NONE,
        size = {width = 0.0, height = 0.0}
      }
    end

  fun fromDotWithBook (book : FontBook.t) (ast : DotAst.graph)
      : (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram =
    let
      val conv = DotGraph.toGraphWithMap ast
      val g = #graph conv
      val hier = #hierarchy conv
      val ga = #graphAttrs conv
      val nodeNames = #nodeNames conv
      val nameToNode = #nameToNode conv
      val clusterAttrs = #clusterAttrs conv
      val graphName = Option.getOpt (Option.map DotAst.idValue (#id ast), "G")
      val isDirected = (#kind ast = DotAst.DigraphKind)

      (* Build theme from GraphTheme.graphviz with DOT graph overrides *)
      val baseGTheme = GraphTheme.graphviz
      val baseVTheme = #base baseGTheme
      val bg = getOpt (#bgcolor ga, #background baseVTheme)
      val fg = getOpt (#fontcolor ga, #foreground baseVTheme)
      val lblSize =
        case #fontsize ga of
          SOME fs => if Real.isFinite fs andalso fs > 0.0 then fs else #labelSizePt baseGTheme
        | NONE => #labelSizePt baseGTheme
      val typeface =
        case #fontname ga of
          NONE => #typeface baseVTheme
        | SOME fnm =>
            {
              prose = {
                families = [fnm, "Latin Modern Roman", "DejaVu Sans"],
                weight = #weight (#prose (#typeface baseVTheme)),
                slant = #slant (#prose (#typeface baseVTheme)),
                stretch = #stretch (#prose (#typeface baseVTheme)),
                monospace = #monospace (#prose (#typeface baseVTheme))
              },
              mathFamily = #mathFamily (#typeface baseVTheme),
              scaleMathToExHeight = #scaleMathToExHeight (#typeface baseVTheme)
            }

      (* Scale arrowSizePt if edges specify arrowsize *)
      val firstArrowSize =
        List.foldl (fn ((_, info), acc) =>
          case acc of
            SOME _ => acc
          | NONE => #arrowsize (#data info)) NONE (Graph.edges g)
      val arrowSizePt =
        case firstArrowSize of
          SOME mult =>
            if Real.isFinite mult andalso mult > 0.0 then #arrowSizePt baseGTheme * mult
            else #arrowSizePt baseGTheme
        | NONE => #arrowSizePt baseGTheme

      val baseVTheme' : VizTheme.t = {
        name = #name baseVTheme,
        background = bg,
        surface = bg,
        foreground = fg,
        mutedForeground = #mutedForeground baseVTheme,
        borderColor = #borderColor baseVTheme,
        typeface = typeface,
        titleSizePt = #titleSizePt baseVTheme,
        subtitleSizePt = #subtitleSizePt baseVTheme,
        labelSizePt = lblSize,
        smallSizePt = Real.max (6.5, lblSize * 0.85),
        palette = #palette baseVTheme,
        colormap = #colormap baseVTheme,
        divergingColormap = #divergingColormap baseVTheme
      }
      val theme : GraphTheme.t = {
        base = baseVTheme',
        nodeFill = #nodeFill baseGTheme,
        nodeStroke = #nodeStroke baseGTheme,
        nodeStrokeWidthPt = #nodeStrokeWidthPt baseGTheme,
        nodeShape = #nodeShape baseGTheme,
        nodePaddingPt = #nodePaddingPt baseGTheme,
        nodeCornerRadiusPt = #nodeCornerRadiusPt baseGTheme,
        nodeShadow = #nodeShadow baseGTheme,
        edgeStroke = #edgeStroke baseGTheme,
        edgeWidthPt = #edgeWidthPt baseGTheme,
        edgeDash = #edgeDash baseGTheme,
        arrowSizePt = arrowSizePt,
        clusterFill = #clusterFill baseGTheme,
        clusterStroke = #clusterStroke baseGTheme,
        clusterStrokeWidthPt = #clusterStrokeWidthPt baseGTheme,
        clusterDash = #clusterDash baseGTheme,
        clusterCornerRadiusPt = #clusterCornerRadiusPt baseGTheme,
        portFill = #portFill baseGTheme,
        portStroke = #portStroke baseGTheme,
        portSizePt = #portSizePt baseGTheme,
        labelColor = fg,
        labelSizePt = lblSize,
        edgeLabelColor = fg,
        edgeLabelSizePt = Real.max (6.5, lblSize * 0.85),
        labelHaloColor = #labelHaloColor baseGTheme
      }

      (* Precompute node shapes, HTML <TABLE> custom draws, record ports, and sizes *)
      type prepared_node = {
        shape : GraphShape.t,
        size : G.size option,
        fill : Color.t,
        stroke : Color.t,
        labelText : string option,
        ports : (string * G.vec) list
      }

      val nodePrep : prepared_node IntMap.map =
        List.foldl (fn ((u, na : DotAttr.node_attrs), m) =>
          let
            val nName =
              if u >= 0 andalso u < Vector.length nodeNames then Vector.sub (nodeNames, u)
              else "n" ^ Int.toString u
            val isInvis = List.exists (fn s => s = DotAttr.StyleInvis) (#style na)
            val isFilled = List.exists (fn s => s = DotAttr.StyleFilled) (#style na)
            val baseShp = mapDotShape na
            val strokeC =
              if isInvis then Color.transparent
              else getOpt (#color na, #nodeStroke theme)
            val fillC =
              if isInvis then Color.transparent
              else if isFilled then
                case #fillcolor na of
                  SOME fc => fc
                | NONE => getOpt (#color na, #nodeFill theme)
              else
                getOpt (#fillcolor na, #nodeFill theme)
            val textC =
              if isInvis then Color.transparent
              else getOpt (#fontcolor na, #labelColor theme)
            val nFontSz =
              case #fontsize na of
                SOME s => if Real.isFinite s andalso s > 0.0 then s else #labelSizePt theme
              | NONE => #labelSizePt theme

            fun expandNodeStr s =
              DotAttr.expandLabel {
                label = s, nodeName = nName, edgeName = "",
                graphName = graphName, tailName = "", headName = ""
              }

            val explicitW = Option.map (fn w => Real.max (6.0, w * 72.0)) (#width na)
            val explicitH = Option.map (fn h => Real.max (6.0, h * 72.0)) (#height na)

            fun applyExplicitSize ({width, height} : G.size) : G.size =
              {
                width = case explicitW of SOME ew => Real.max (ew, width) | NONE => width,
                height = case explicitH of SOME eh => Real.max (eh, height) | NONE => height
              }

            val (shp, szOpt, lblOpt, portsList) =
              case #label na of
                SOME (DotAttr.HtmlLabel (DotHtml.Table tbl)) =>
                  let
                    val dt = htmlToDrawTable {
                      table = tbl,
                      defaultFontSizePt = nFontSz,
                      defaultColor = textC,
                      defaultFill = if isFilled then SOME fillC else #fillcolor na,
                      colorscheme = #colorscheme na
                    }
                    val res = DrawTable.layout {
                      book = book,
                      typeface = #typeface (#base theme),
                      defaultSizePt = nFontSz,
                      table = dt
                    }
                    val b = #bounds res
                    val w = Real.max (12.0, #maxX b - #minX b)
                    val h = Real.max (12.0, #maxY b - #minY b)
                    val c = G.boxCenter b
                    val pts = List.map (fn (pid, pBox) =>
                      let val pc = G.boxCenter pBox
                      in (pid, G.vec (#x pc - #x c, #y pc - #y c)) end) (#ports res)
                    val contours =
                      if #cornerRadiusPt dt > 0.5 then
                        P.roundedRect (b, #cornerRadiusPt dt, #cornerRadiusPt dt)
                      else P.rect b
                    val customShp = GraphShape.CustomDraw {
                      bounds = b,
                      node = #node res,
                      contours = contours
                    }
                  in
                    (customShp, SOME (applyExplicitSize {width = w, height = h}), NONE, pts)
                  end
              | SOME (DotAttr.HtmlLabel (hLbl as DotHtml.Inline _)) =>
                  let
                    val txt = DotHtml.toPlainText hLbl
                    val szOpt0 =
                      case (explicitW, explicitH) of
                        (NONE, NONE) => NONE
                      | _ => SOME {width = getOpt (explicitW, 44.0), height = getOpt (explicitH, 28.0)}
                  in
                    (baseShp, szOpt0, if txt = "" then NONE else SOME txt, [])
                  end
              | SOME (DotAttr.TextLabel rawS) =>
                  let
                    val expanded = expandNodeStr rawS
                  in
                    if isTableDotShape baseShp then
                      let
                        val tbl = GraphShape.layoutTableShape {
                          shape = baseShp,
                          book = book,
                          typeface = #typeface (#base theme),
                          fontSizePt = nFontSz,
                          label = expanded,
                          fill = SOME fillC,
                          stroke = strokeC,
                          strokeWidthPt = #nodeStrokeWidthPt theme,
                          textColor = textC
                        }
                        val sz = #size tbl
                        val pts = List.map (fn (pid, pBox) =>
                          let val pc = G.boxCenter pBox
                          in (pid, G.vec (#x pc - 0.5 * #width sz, #y pc - 0.5 * #height sz)) end) (#ports tbl)
                      in
                        (baseShp, SOME (applyExplicitSize sz), SOME expanded, pts)
                      end
                    else
                      let
                        val cleanTxt = unescapeEscapes expanded
                        val szOpt0 =
                          case (explicitW, explicitH) of
                            (NONE, NONE) => NONE
                          | _ =>
                              let
                                val meas = GraphLabel.measureText {
                                  book = book, typeface = #typeface (#base theme),
                                  fontSizePt = nFontSz, maxWidthPt = NONE
                                } cleanTxt
                                val pad = #nodePaddingPt theme
                              in
                                SOME (applyExplicitSize {
                                  width = Real.max (34.0, #width meas + 2.0 * pad),
                                  height = Real.max (22.0, #height meas + 1.6 * pad)
                                })
                              end
                      in
                        (baseShp, szOpt0, if cleanTxt = "" then NONE else SOME cleanTxt, [])
                      end
                  end
              | NONE =>
                  let
                    val defaultTxt =
                      case baseShp of
                        GraphShape.Point => NONE
                      | _ => SOME nName
                    val szOpt0 =
                      case baseShp of
                        GraphShape.Point => SOME {width = 8.0, height = 8.0}
                      | _ =>
                          (case (explicitW, explicitH) of
                             (NONE, NONE) => NONE
                           | _ => SOME {width = getOpt (explicitW, 44.0), height = getOpt (explicitH, 28.0)})
                  in
                    (baseShp, szOpt0, defaultTxt, [])
                  end
          in
            IntMap.insert (m, u, {
              shape = shp,
              size = szOpt,
              fill = fillC,
              stroke = strokeC,
              labelText = lblOpt,
              ports = portsList
            })
          end) IntMap.empty (Graph.nodes g)

      (* Build per-node port specs and per-edge port configs *)
      val nodeReferencedPorts : string list IntMap.map =
        List.foldl (fn ((_, info), m) =>
          let
            val ea : DotAttr.edge_attrs = #data info
            fun add (u, SOME p, mp) =
                  let val prev = Option.getOpt (IntMap.find (mp, u), [])
                  in
                    if List.exists (fn x => x = p) prev then mp
                    else IntMap.insert (mp, u, p :: prev)
                  end
              | add (_, NONE, mp) = mp
          in
            add (#dst info, #headport ea, add (#src info, #tailport ea, m))
          end) IntMap.empty (Graph.edges g)

      fun resolveNodePortCfg (u : Graph.node_id) : GraphLayered.node_port_config option =
        let
          val tablePorts =
            case IntMap.find (nodePrep, u) of
              SOME pr => #ports pr
            | NONE => []
          val refPorts = Option.getOpt (IntMap.find (nodeReferencedPorts, u), [])
          val specsRev = ref ([] : GraphPort.port_spec list)
          val seenIds = ref ([] : string list)
          val hasFixedPos = ref false
          val hasFixedRatio = ref false

          fun addSpec (sp : GraphPort.port_spec) =
            if List.exists (fn s => s = #id sp) (!seenIds) then ()
            else (seenIds := #id sp :: !seenIds; specsRev := sp :: !specsRev)

          val () = List.app (fn (pid, offVec) =>
            (hasFixedPos := true;
             addSpec {
               id = pid,
               side = GraphPort.PortFree,
               order = 0,
               ratio = NONE,
               borderOffsetPt = 0.0,
               localOffset = SOME offVec,
               size = {width = 0.0, height = 0.0}
             })) tablePorts

          val () = List.app (fn rawP =>
            if List.exists (fn s => s = rawP) (!seenIds) then ()
            else
              let
                val (pidOpt, compOpt) = parsePortAndCompass rawP
                val matchedLocal =
                  case pidOpt of
                    SOME pid => List.find (fn (tp, _) => tp = pid) tablePorts
                  | NONE => NONE
              in
                case (matchedLocal, compOpt) of
                  (SOME (_, offVec), _) =>
                    (hasFixedPos := true;
                     addSpec {
                       id = rawP,
                       side = GraphPort.PortFree,
                       order = 0,
                       ratio = NONE,
                       borderOffsetPt = 0.0,
                       localOffset = SOME offVec,
                       size = {width = 0.0, height = 0.0}
                     })
                | (NONE, SOME comp) =>
                    (hasFixedRatio := true;
                     addSpec (compassPortSpec (rawP, comp)))
                | (NONE, NONE) =>
                    addSpec (GraphPort.defaultSpec rawP)
              end) refPorts
          val specs = List.rev (!specsRev)
        in
          if List.null specs then NONE
          else
            let
              val cMode =
                if !hasFixedPos then GraphPort.PortsFixedPos
                else if !hasFixedRatio then GraphPort.PortsFixedRatio
                else GraphPort.PortsFree
            in
              SOME {constraint = cMode, ports = specs}
            end
        end

      fun resolveEdgePortCfg (eid : Graph.edge_id) : GraphLayered.edge_port_config option =
        case Graph.findEdge (g, eid) of
          NONE => NONE
        | SOME info =>
            let
              val ea = #data info
              val w = getOpt (#weight ea, 1.0)
              val ml =
                case #constraint ea of
                  SOME false => 0
                | _ => Int.max (0, getOpt (#minlen ea, 1))
            in
              SOME {
                srcPort = #tailport ea,
                dstPort = #headport ea,
                weight = if Real.isFinite w andalso w > 0.0 then w else 1.0,
                minLen = ml
              }
            end

      val hasAnyPort =
        not (IntMap.isEmpty nodeReferencedPorts)
        orelse List.exists (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => not (List.null (#ports pr))
          | NONE => false) (Graph.nodes g)

      (* Layout engine selection *)
      val lRankdir =
        case #rankdir ga of
          NONE => GraphLayered.RankTB
        | SOME DotAttr.RankTB => GraphLayered.RankTB
        | SOME DotAttr.RankBT => GraphLayered.RankBT
        | SOME DotAttr.RankLR => GraphLayered.RankLR
        | SOME DotAttr.RankRL => GraphLayered.RankRL

      val lNodesep =
        case #nodesep ga of
          SOME ns => if Real.isFinite ns andalso ns > 0.0 then Real.max (4.0, ns * 72.0) else #nodesepPt GraphLayered.defaultOptions
        | NONE => #nodesepPt GraphLayered.defaultOptions

      val lRanksep =
        case #ranksep ga of
          SOME rs => if Real.isFinite rs andalso rs > 0.0 then Real.max (6.0, rs * 72.0) else #ranksepPt GraphLayered.defaultOptions
        | NONE => #ranksepPt GraphLayered.defaultOptions

      val lEdgeRouter =
        case #splines ga of
          SOME DotAttr.SplinesOrtho => GraphLayered.RouteOrthogonal
        | SOME DotAttr.SplinesLine => GraphLayered.RoutePolyline
        | SOME DotAttr.SplinesPolyline => GraphLayered.RoutePolyline
        | _ => GraphLayered.RouteSpline

      val baseL = GraphLayered.defaultOptions
      val layeredOpts : GraphLayered.options = {
        rankdir = lRankdir,
        cycleBreaker = #cycleBreaker baseL,
        rankAssigner = #rankAssigner baseL,
        crossingMinimizer = #crossingMinimizer baseL,
        coordAssigner = #coordAssigner baseL,
        edgeRouter = lEdgeRouter,
        nodesepPt = lNodesep,
        ranksepPt = lRanksep,
        clusterPaddingPt = #clusterPaddingPt baseL,
        defaultNodeSize = #defaultNodeSize baseL,
        defaultNodeShape = #defaultNodeShape baseL,
        nodeSize = #nodeSize baseL,
        nodeShape = #nodeShape baseL,
        nodePorts = #nodePorts baseL,
        edgePorts = #edgePorts baseL,
        rankConstraints = #rankConstraints baseL,
        hierarchy = #hierarchy baseL,
        hyperedges = #hyperedges baseL,
        swimlaneOrientation = #swimlaneOrientation baseL,
        swimlanes = #swimlanes baseL,
        limits = #limits baseL,
        crossingPasses = #crossingPasses baseL,
        phaseHooks = #phaseHooks baseL
      }

      (* Check for pinned / precomputed positions *)
      val pinnedNodes = List.foldr (fn ((u, na : DotAttr.node_attrs), acc) =>
        case #pos na of
          NONE => acc
        | SOME {x, y} =>
            let
              val isBang =
                case findRawAttr (#raw na, "pos") of
                  SOME rawPos =>
                    let val tr = asciiTrim rawPos
                    in String.size tr > 0 andalso String.sub (tr, String.size tr - 1) = #"!" end
                | NONE => false
            in
              if isBang then (u, G.pt (x, ~y)) :: acc else acc
            end) [] (Graph.nodes g)

      val rankCs = extractRankConstraints (ast, nameToNode)
      val hasClusters = GraphHierarchy.clusterCount hier > 1

      val layoutName = Option.map asciiLower (#layout ga)
      val baseForce = GraphForce.defaultOptions
      val engine =
        case layoutName of
          SOME "dot" => GraphViz.LayoutLayered layeredOpts
        | SOME "neato" =>
            let
              val modeStr = Option.map asciiLower (findRawAttr (#raw ga, "mode"))
              val alg =
                case modeStr of
                  SOME "major" => GraphForce.StressMajorization
                | SOME "ipsep" => GraphForce.IpsepCola
                | _ => GraphForce.KamadaKawai
            in
              GraphViz.LayoutForce (GraphForce.withAlgorithm alg baseForce)
            end
        | SOME "fdp" => GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.ClusterOrganic baseForce)
        | SOME "sfdp" => GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.YifanHuSfdp baseForce)
        | SOME "twopi" => GraphViz.LayoutTree GraphTree.defaultRadialOptions
        | SOME "circo" => GraphViz.LayoutCircular GraphCircular.defaultCircoOptions
        | SOME "osage" => GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOsageOptions
        | SOME "patchwork" => GraphViz.LayoutHierarchy GraphHierarchyLayout.defaultOptions
        | _ =>
            if Option.isSome (#rankdir ga) orelse Option.isSome (#nodesep ga)
               orelse Option.isSome (#ranksep ga) orelse not (List.null rankCs)
               orelse hasClusters orelse isDirected
            then GraphViz.LayoutLayered layeredOpts
            else GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.StressMajorization baseForce)

      (* Build diagram fluently *)
      val d0 = GraphViz.diagram g
      val d1 = GraphViz.withTheme theme d0
      val d2 = GraphViz.withLayout engine d1
      val d3 = if hasClusters then GraphViz.withClusters hier d2 else d2
      val d4 =
        if List.null rankCs then d3
        else GraphViz.withConstraints {rankConstraints = rankCs, forceConstraints = []} d3
      val d5 =
        if hasAnyPort then
          GraphViz.withPorts {nodePorts = resolveNodePortCfg, edgePorts = resolveEdgePortCfg} d4
        else d4
      val d6 = if List.null pinnedNodes then d5 else GraphViz.withPinned pinnedNodes d5

      val d7 =
        case #splines ga of
          NONE => d6
        | SOME sp =>
            let
              val rBase = GraphRoute.defaultOptions
              val rModeOpt =
                case sp of
                  DotAttr.SplinesNone => SOME GraphRoute.RouteStraight
                | DotAttr.SplinesLine => SOME GraphRoute.RouteStraight
                | DotAttr.SplinesPolyline => SOME GraphRoute.RouteVisibility
                | DotAttr.SplinesCurved => SOME GraphRoute.RouteCurved
                | DotAttr.SplinesOrtho => SOME GraphRoute.RouteOrthoChannel
                | DotAttr.SplinesSpline => NONE
                | DotAttr.SplinesCompound => SOME GraphRoute.RouteFunnelSpline
            in
              case rModeOpt of
                NONE => d6
              | SOME rm =>
                  let
                    val rOpts : GraphRoute.options = {
                      mode = rm,
                      curved = #curved rBase,
                      edgeCurve = #edgeCurve rBase,
                      selfLoop = #selfLoop rBase,
                      edgeSelfLoop = #edgeSelfLoop rBase,
                      fanSpacingPt = #fanSpacingPt rBase,
                      obstaclePaddingPt = #obstaclePaddingPt rBase,
                      portStubPt = #portStubPt rBase,
                      bendPenaltyPt = #bendPenaltyPt rBase,
                      crossingPenaltyPt = #crossingPenaltyPt rBase,
                      splineTension = #splineTension rBase,
                      clipEndpoints = #clipEndpoints rBase,
                      edgePorts = fn eid =>
                        (case resolveEdgePortCfg eid of
                           SOME ep => SOME (#srcPort ep, #dstPort ep)
                         | NONE => NONE),
                      limits = #limits rBase
                    }
                  in
                    GraphViz.withRouting rOpts d6
                  end
            end

      val d8 =
        case #overlap ga of
          NONE => d7
        | SOME ov =>
            let
              val ovOpt =
                case ov of
                  DotAttr.OverlapTrue => NONE
                | DotAttr.OverlapFalse => SOME GraphOverlap.OverlapVpsc
                | DotAttr.OverlapScale => SOME GraphOverlap.OverlapFta
                | DotAttr.OverlapPrism => SOME GraphOverlap.OverlapPrism
                | DotAttr.OverlapVoronoi => SOME GraphOverlap.OverlapPrism
                | DotAttr.OverlapCompress => SOME GraphOverlap.CompactionSpore
                | DotAttr.OverlapCustom s =>
                    (case asciiLower s of
                       "noverlap" => SOME GraphOverlap.OverlapNoverlap
                     | "vpsc" => SOME GraphOverlap.OverlapVpsc
                     | "fta" => SOME GraphOverlap.OverlapFta
                     | "prism" => SOME GraphOverlap.OverlapPrism
                     | "spore" => SOME GraphOverlap.CompactionSpore
                     | _ => NONE)
            in
              case ovOpt of
                NONE => d7
              | SOME alg => GraphViz.withOverlap (GraphOverlap.withAlgorithm alg GraphOverlap.defaultOptions) d7
            end

      val d9 =
        case #label ga of
          NONE => d8
        | SOME (DotAttr.TextLabel s) =>
            let
              val expanded = DotAttr.expandLabel {
                label = s, nodeName = "", edgeName = "",
                graphName = graphName, tailName = "", headName = ""
              }
              val clean = unescapeEscapes expanded
            in
              if clean = "" then d8 else GraphViz.withTitle clean d8
            end
        | SOME (DotAttr.HtmlLabel h) =>
            let val txt = DotHtml.toPlainText h
            in if txt = "" then d8 else GraphViz.withTitle txt d8 end

      (* Node callbacks *)
      val d10 =
        GraphViz.withNodeShape (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #shape pr
          | NONE => #nodeShape theme) d9
      val d11 =
        GraphViz.withNodeFill (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #fill pr
          | NONE => #nodeFill theme) d10
      val d12 =
        GraphViz.withNodeStroke (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #stroke pr
          | NONE => #nodeStroke theme) d11
      val d13 =
        GraphViz.withNodeLabel (fn (u, _) =>
          case IntMap.find (nodePrep, u) of
            SOME pr => #labelText pr
          | NONE => NONE) d12

      val hasCustomSize =
        IntMap.exists (fn pr : prepared_node => Option.isSome (#size pr)) nodePrep
      val d14 =
        if not hasCustomSize then d13
        else
          GraphViz.withNodeSize (fn (u, _) =>
            case IntMap.find (nodePrep, u) of
              SOME {size = SOME sz, ...} => sz
            | SOME {labelText = SOME txt, ...} =>
                let
                  val m = GraphLabel.measureText {
                    book = book, typeface = #typeface (#base theme),
                    fontSizePt = #labelSizePt theme, maxWidthPt = NONE
                  } txt
                  val pad = #nodePaddingPt theme
                in
                  {width = Real.max (34.0, #width m + 2.0 * pad),
                   height = Real.max (22.0, #height m + 1.6 * pad)}
                end
            | _ => {width = 36.0, height = 24.0}) d13

      (* Edge callbacks *)
      fun nameOf u =
        if u >= 0 andalso u < Vector.length nodeNames then Vector.sub (nodeNames, u)
        else Int.toString u

      fun edgeLabelText (eid : Graph.edge_id, ea : DotAttr.edge_attrs) : string option =
        let
          val lblOpt =
            case #label ea of
              SOME l => SOME l
            | NONE =>
                (case #xlabel ea of
                   SOME l => SOME l
                 | NONE =>
                     (case #headlabel ea of
                        SOME l => SOME l
                      | NONE => #taillabel ea))
        in
          case lblOpt of
            NONE => NONE
          | SOME (DotAttr.HtmlLabel h) =>
              let val txt = DotHtml.toPlainText h
              in if txt = "" then NONE else SOME txt end
          | SOME (DotAttr.TextLabel rawS) =>
              let
                val (tn, hn) =
                  case Graph.findEdge (g, eid) of
                    SOME info => (nameOf (#src info), nameOf (#dst info))
                  | NONE => ("", "")
                val exp = DotAttr.expandLabel {
                  label = rawS, nodeName = "", edgeName = "e" ^ Int.toString eid,
                  graphName = graphName, tailName = tn, headName = hn
                }
                val clean = unescapeEscapes exp
              in
                if clean = "" then NONE else SOME clean
              end
        end

      fun edgeLabelMode (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : GraphLabel.edge_label_pos =
        case (#label ea, #xlabel ea, #headlabel ea, #taillabel ea) of
          (SOME _, _, _, _) => GraphLabel.EdgeLabelMidpoint
        | (NONE, SOME _, _, _) => GraphLabel.EdgeLabelExternal
        | (NONE, NONE, SOME _, _) => GraphLabel.EdgeLabelHead
        | (NONE, NONE, NONE, SOME _) => GraphLabel.EdgeLabelTail
        | _ => GraphLabel.EdgeLabelMidpoint

      fun parseArrowOrDefault (specOpt : string option) : DrawArrow.spec =
        case specOpt of
          NONE => [{prim = DrawArrow.ArrowNormal, side = DrawArrow.SideBoth, fill = DrawArrow.Filled}]
        | SOME s => DrawArrow.parseGraphvizSpec s

      fun edgeArrowHead (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : DrawArrow.spec =
        let
          val d =
            case #dir ea of
              SOME dv => dv
            | NONE => if isDirected then DotAttr.DirForward else DotAttr.DirNone
        in
          case d of
            DotAttr.DirForward => parseArrowOrDefault (#arrowhead ea)
          | DotAttr.DirBoth => parseArrowOrDefault (#arrowhead ea)
          | _ => []
        end

      fun edgeArrowTail (_ : Graph.edge_id, ea : DotAttr.edge_attrs) : DrawArrow.spec =
        let
          val d =
            case #dir ea of
              SOME dv => dv
            | NONE => if isDirected then DotAttr.DirForward else DotAttr.DirNone
        in
          case d of
            DotAttr.DirBack => parseArrowOrDefault (#arrowtail ea)
          | DotAttr.DirBoth => parseArrowOrDefault (#arrowtail ea)
          | _ => []
        end

      val d15 =
        GraphViz.withEdgeColor (fn (_, ea : DotAttr.edge_attrs) =>
          if List.exists (fn s => s = DotAttr.StyleInvis) (#style ea) then Color.transparent
          else getOpt (#color ea, #edgeStroke theme)) d14
      val d16 =
        GraphViz.withEdgeWidth (fn (_, ea : DotAttr.edge_attrs) =>
          case #penwidth ea of
            SOME pw => if Real.isFinite pw andalso pw > 0.0 then pw else #edgeWidthPt theme
          | NONE =>
              if List.exists (fn s => s = DotAttr.StyleBold) (#style ea) then 2.2
              else #edgeWidthPt theme) d15
      val d17 =
        GraphViz.withEdgeDash (fn (_, ea : DotAttr.edge_attrs) =>
          if List.exists (fn s => s = DotAttr.StyleDashed) (#style ea) then [5.0, 3.0]
          else if List.exists (fn s => s = DotAttr.StyleDotted) (#style ea) then [1.5, 2.5]
          else []) d16
      val d18 = GraphViz.withEdgeLabel edgeLabelText d17
      val d19 = GraphViz.withEdgeLabelPos edgeLabelMode d18
      val d20 = GraphViz.withArrowHead edgeArrowHead d19
      val d21 = GraphViz.withArrowTail edgeArrowTail d20

      (* Cluster callbacks *)
      val d22 =
        if not hasClusters then d21
        else
          let
            val nClus = Vector.length clusterAttrs
            fun clusLabel cid =
              if cid <= 0 orelse cid >= nClus then NONE
              else
                let val ca = Vector.sub (clusterAttrs, cid)
                in
                  case #label ca of
                    NONE => NONE
                  | SOME (DotAttr.HtmlLabel h) =>
                      let val t = DotHtml.toPlainText h
                      in if t = "" then NONE else SOME t end
                  | SOME (DotAttr.TextLabel s) =>
                      let val t = unescapeEscapes s
                      in if t = "" then NONE else SOME t end
                end
            fun clusFill cid =
              if cid <= 0 orelse cid >= nClus then #clusterFill theme
              else
                let val ca = Vector.sub (clusterAttrs, cid)
                in
                  case #bgcolor ca of
                    SOME c => c
                  | NONE =>
                      (case #fillcolor ca of
                         SOME c => c
                       | NONE => #clusterFill theme)
                end
          in
            GraphViz.withClusterFill clusFill (GraphViz.withClusterLabel clusLabel d21)
          end
    in
      d22
    end

  fun fromDot (ast : DotAst.graph) : (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram =
    fromDotWithBook (FontBook.default ()) ast

  fun renderDotAst (book : FontBook.t) (ast : DotAst.graph) : Draw.scene =
    GraphViz.toDraw book (fromDotWithBook book ast)

  fun renderDot (book : FontBook.t) (src : string) : Draw.scene =
    renderDotAst book (DotParse.parse src)

  fun toPanel (g : DotAst.graph) : VizFigure.panel =
    VizFigure.makePanel {
      sizePt = (320.0, 220.0),
      render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
        let
          val d0 = fromDotWithBook book g
          val d1 =
            case overrideSizePt of
              SOME (w, h) => GraphViz.withSizePt (w, h) d0
            | NONE => d0
          val sc0 = GraphViz.toDraw book d1
          val tagOff = nextTag - 1
          val maxUsedR = ref (nextTag - 1)
          fun shiftNodeTags (n : Draw.node) : Draw.node =
            case n of
              Draw.Tagged {id, role, child} =>
                let
                  val nid = if id > 0 then id + tagOff else id
                  val () = if nid > !maxUsedR then maxUsedR := nid else ()
                in
                  Draw.Tagged {id = nid, role = role, child = shiftNodeTags child}
                end
            | Draw.Group ns => Draw.Group (List.map shiftNodeTags ns)
            | Draw.Transform (m, c) => Draw.Transform (m, shiftNodeTags c)
            | Draw.Clip {contours, rule, child} =>
                Draw.Clip {contours = contours, rule = rule, child = shiftNodeTags child}
            | Draw.Mask {mode, mask, child} =>
                Draw.Mask {mode = mode, mask = shiftNodeTags mask, child = shiftNodeTags child}
            | Draw.Opacity (a, c) => Draw.Opacity (a, shiftNodeTags c)
            | Draw.Blend (b, c) => Draw.Blend (b, shiftNodeTags c)
            | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
                Draw.DropShadow {
                  dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
                  color = color, child = shiftNodeTags child
                }
            | _ => n
          val sc1 =
            if tagOff = 0 then
              (ignore (shiftNodeTags (#root sc0)); sc0)
            else
              {
                widthPt = #widthPt sc0,
                heightPt = #heightPt sc0,
                background = #background sc0,
                root = shiftNodeTags (#root sc0)
              }
        in
          {
            scene = sc1,
            nextTag = !maxUsedR + 1,
            payload = NONE
          }
        end
    }

  (* ---- renderXdot: direct DotXdot -> Draw.scene ---- *)

  val xdotAttrKeys = ["_draw_", "_ldraw_", "_hdraw_", "_tdraw_", "_hldraw_", "_tldraw_", "xdot"]

  fun collectXdotOpsFromGraph (ast : DotAst.graph) : {
        bb : DotAttr.rect option,
        bgcolor : Color.t option,
        streams : DotXdot.op_item list list
      } =
    let
      val graphStreams = ref ([] : DotXdot.op_item list list)
      val clusterStreams = ref ([] : DotXdot.op_item list list)
      val edgeStreams = ref ([] : DotXdot.op_item list list)
      val nodeStreams = ref ([] : DotXdot.op_item list list)
      val rootRaw = ref ([] : DotAst.attr list)

      fun parseAttrStreams (attrs : DotAst.attr list) : DotXdot.op_item list list =
        List.mapPartial (fn s =>
          if asciiTrim s = "" then NONE else SOME (DotXdot.parse s))
          (findRawAttrs (attrs, xdotAttrKeys))

      fun walkSub (DotAst.Subgraph {stmts, ...}) : unit =
        List.app (fn st =>
          case st of
            DotAst.GraphAttr a =>
              clusterStreams := List.revAppend (parseAttrStreams [a], !clusterStreams)
          | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
              clusterStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !clusterStreams)
          | DotAst.AttrStmt _ => ()
          | DotAst.NodeStmt {attrs, ...} =>
              nodeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !nodeStreams)
          | DotAst.EdgeStmt {attrs, ...} =>
              edgeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !edgeStreams)
          | DotAst.SubgraphStmt sg => walkSub sg) stmts

      val () = List.app (fn st =>
        case st of
          DotAst.GraphAttr a =>
            (rootRaw := a :: !rootRaw;
             graphStreams := List.revAppend (parseAttrStreams [a], !graphStreams))
        | DotAst.AttrStmt {target = DotAst.GraphTarget, attrs} =>
            let val flat = DotAst.flattenAttrs attrs
            in
              rootRaw := List.revAppend (flat, !rootRaw);
              graphStreams := List.revAppend (parseAttrStreams flat, !graphStreams)
            end
        | DotAst.AttrStmt _ => ()
        | DotAst.NodeStmt {attrs, ...} =>
            nodeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !nodeStreams)
        | DotAst.EdgeStmt {attrs, ...} =>
            edgeStreams := List.revAppend (parseAttrStreams (DotAst.flattenAttrs attrs), !edgeStreams)
        | DotAst.SubgraphStmt sg => walkSub sg) (#stmts ast)

      val ga = DotAttr.parseGraphAttrs (List.rev (!rootRaw))
      val allStreams =
        List.rev (!graphStreams) @ List.rev (!clusterStreams)
        @ List.rev (!edgeStreams) @ List.rev (!nodeStreams)
    in
      {bb = #bb ga, bgcolor = #bgcolor ga, streams = allStreams}
    end

  fun bezierSegsFromPoints (mapPt : DotAttr.point2 -> G.point) (pts : DotAttr.point2 list)
      : G.segment list =
    let
      val mpts = List.map mapPt pts
      fun build [] = []
        | build [_] = []
        | build [a, b] = [G.SegLine (a, b)]
        | build [a, b, c] = [G.SegQuad (a, b, c)]
        | build (p0 :: p1 :: p2 :: p3 :: rest) =
            G.SegCubic (p0, p1, p2, p3) :: build (p3 :: rest)
    in
      build mpts
    end

  fun renderXdot (book : FontBook.t) (ast : DotAst.graph) : Draw.scene =
    let
      val {bb, bgcolor, streams} = collectXdotOpsFromGraph ast
      val minXRef = ref Real.posInf
      val minYRef = ref Real.posInf
      val maxXRef = ref Real.negInf
      val maxYRef = ref Real.negInf
      val anyGeom = ref false

      fun addXY (x : real, y : real) =
        if Real.isFinite x andalso Real.isFinite y then
          (anyGeom := true;
           if x < !minXRef then minXRef := x else ();
           if y < !minYRef then minYRef := y else ();
           if x > !maxXRef then maxXRef := x else ();
           if y > !maxYRef then maxYRef := y else ())
        else ()

      val () =
        case bb of
          SOME {llx, lly, urx, ury} =>
            (addXY (llx, lly); addXY (urx, ury))
        | NONE => ()

      val () = List.app (List.app (fn opItem =>
        case opItem of
          DotXdot.FilledEllipse {x, y, w, h} =>
            (addXY (x - Real.abs w, y - Real.abs h); addXY (x + Real.abs w, y + Real.abs h))
        | DotXdot.UnfilledEllipse {x, y, w, h} =>
            (addXY (x - Real.abs w, y - Real.abs h); addXY (x + Real.abs w, y + Real.abs h))
        | DotXdot.FilledPolygon pts => List.app (fn {x, y} => addXY (x, y)) pts
        | DotXdot.UnfilledPolygon pts => List.app (fn {x, y} => addXY (x, y)) pts
        | DotXdot.Polyline pts => List.app (fn {x, y} => addXY (x, y)) pts
        | DotXdot.UnfilledBezier pts => List.app (fn {x, y} => addXY (x, y)) pts
        | DotXdot.FilledBezier pts => List.app (fn {x, y} => addXY (x, y)) pts
        | DotXdot.Text {x, y, width, ...} =>
            (addXY (x - 0.5 * width, y - 8.0); addXY (x + 0.5 * width, y + 12.0))
        | DotXdot.Image {x, y, w, h, ...} =>
            (addXY (x, y); addXY (x + w, y + h))
        | _ => ())) streams

      val bgCol = getOpt (bgcolor, Color.white)
    in
      if not (!anyGeom) then
        {widthPt = 100.0, heightPt = 80.0, background = SOME bgCol, root = Draw.Empty}
      else
        let
          val margin = case bb of SOME _ => 0.0 | NONE => 8.0
          val minX = !minXRef
          val minY = !minYRef
          val maxX = !maxXRef
          val maxY = !maxYRef
          val widthPt = Real.max (1.0, (maxX - minX) + 2.0 * margin)
          val heightPt = Real.max (1.0, (maxY - minY) + 2.0 * margin)

          fun mapPt ({x, y} : DotAttr.point2) : G.point =
            G.pt (x - minX + margin, (maxY - y) + margin)

          fun parseSetLineWidth (st : string) : real option =
            let
              val low = asciiLower (asciiTrim st)
              val prefix = "setlinewidth("
            in
              if startsWith {prefix = prefix, text = low} then
                let
                  val rest = String.extract (low, String.size prefix, NONE)
                  val numPart =
                    case String.fields (fn c => c = #")") rest of
                      h :: _ => h
                    | [] => ""
                in
                  parseOptReal (SOME numPart)
                end
              else NONE
            end

          fun renderStream (ops : DotXdot.op_item list) : Draw.node list =
            let
              val penRef = ref Color.black
              val fillRef = ref Color.transparent
              val fontSzRef = ref 14.0
              val fontNameRef = ref ""
              val fontFlagsRef = ref 0
              val lwRef = ref 1.0
              val dashRef = ref ([] : real list)
              val visRef = ref true
              val accRev = ref ([] : Draw.node list)

              fun curStyle () : P.stroke_style = {
                widthPt = !lwRef,
                cap = P.CapRound,
                join = P.JoinRound,
                dash = !dashRef,
                dashOffset = 0.0
              }

              fun pushNode (nd : Draw.node) =
                if !visRef then accRev := nd :: !accRev else ()

              val () = List.app (fn opItem =>
                case opItem of
                  DotXdot.PenColor s =>
                    (case DotAttr.resolveColor NONE s of
                       SOME c => penRef := c
                     | NONE => ())
                | DotXdot.FillColor s =>
                    (case DotAttr.resolveColor NONE s of
                       SOME c => fillRef := c
                     | NONE => ())
                | DotXdot.Font {size, name} =>
                    (if Real.isFinite size andalso size > 0.0 then fontSzRef := size else ();
                     fontNameRef := name)
                | DotXdot.FontChar f => fontFlagsRef := f
                | DotXdot.Style st =>
                    List.app (fn tok =>
                      let val low = asciiLower (asciiTrim tok)
                      in
                        case low of
                          "solid" => (dashRef := []; visRef := true)
                        | "dashed" => (dashRef := [5.0, 3.0]; visRef := true)
                        | "dotted" => (dashRef := [1.5, 2.5]; visRef := true)
                        | "bold" => lwRef := Real.max (2.0, !lwRef)
                        | "invis" => visRef := false
                        | _ =>
                            (case parseSetLineWidth low of
                               SOME w => if w > 0.0 then lwRef := w else ()
                             | NONE => ())
                      end) (String.tokens (fn c => c = #"," orelse Char.isSpace c) st)
                | DotXdot.FilledEllipse {x, y, w, h} =>
                    let val cs = P.ellipse (mapPt {x = x, y = y}, Real.max (0.1, Real.abs w), Real.max (0.1, Real.abs h))
                    in
                      if Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.UnfilledEllipse {x, y, w, h} =>
                    let val cs = P.ellipse (mapPt {x = x, y = y}, Real.max (0.1, Real.abs w), Real.max (0.1, Real.abs h))
                    in
                      if Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.FilledPolygon pts =>
                    let val cs = P.polygon (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.UnfilledPolygon pts =>
                    let val cs = P.polygon (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.Polyline pts =>
                    let val cs = P.polyline (Vector.fromList (List.map mapPt pts))
                    in
                      if not (List.null cs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = cs, style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.UnfilledBezier pts =>
                    let val segs = bezierSegsFromPoints mapPt pts
                    in
                      if not (List.null segs) andalso Color.alpha (!penRef) > 1.0e~6 then
                        pushNode (Draw.Stroke {contours = [segs], style = curStyle (), paint = Draw.Solid (!penRef)})
                      else ()
                    end
                | DotXdot.FilledBezier pts =>
                    let val segs = bezierSegsFromPoints mapPt pts
                    in
                      if not (List.null segs) andalso Color.alpha (!fillRef) > 1.0e~6 then
                        pushNode (Draw.Fill {contours = [segs], rule = Draw.NonZero, paint = Draw.Solid (!fillRef)})
                      else ()
                    end
                | DotXdot.Text {x, y, align, width = _, text} =>
                    if text <> "" andalso Color.alpha (!penRef) > 1.0e~6 then
                      let
                        val isBold = (!fontFlagsRef mod 2) = 1
                        val isItalic = ((!fontFlagsRef div 2) mod 2) = 1
                        val baseTf = FontBook.latinModernPair
                        val famList =
                          if !fontNameRef = "" then #families (#prose baseTf)
                          else [!fontNameRef, "Latin Modern Roman", "DejaVu Sans"]
                        val tf : FontBook.typeface_pair = {
                          prose = {
                            families = famList,
                            weight = if isBold then 700 else 400,
                            slant = if isItalic then FontBook.Italic else FontBook.Upright,
                            stretch = FontBook.NormalStretch,
                            monospace = false
                          },
                          mathFamily = #mathFamily baseTf,
                          scaleMathToExHeight = #scaleMathToExHeight baseTf
                        }
                        val paraOpts : FontLayout.paragraph_options = {
                          book = book,
                          typeface = tf,
                          sizePt = !fontSzRef,
                          maxWidthPt = NONE,
                          lineHeightFactor = 1.15,
                          baseDir = FontBidi.DirAuto,
                          wrap = FontLayout.NoWrap,
                          align = FontLayout.AlignLeft,
                          tabularNums = true
                        }
                        val para =
                          FontLayout.layoutMixedMath paraOpts text
                          handle _ => FontLayout.layoutParagraph paraOpts text
                        val p = mapPt {x = x, y = y}
                        val ox =
                          case align of
                            DotXdot.TextLeft => #x p
                          | DotXdot.TextCenter => #x p - 0.5 * #widthPt para
                          | DotXdot.TextRight => #x p - #widthPt para
                        val oy = #y p - #firstBaselineYPt para
                      in
                        pushNode (Draw.Paragraph {
                          origin = G.pt (ox, oy),
                          paragraph = para,
                          paint = Draw.Solid (!penRef)
                        })
                      end
                    else ()
                | DotXdot.Image _ => ()
                | DotXdot.Hyperlink _ => ()) ops
            in
              List.rev (!accRev)
            end

          val allNodes = List.concat (List.map renderStream streams)
          val root =
            case allNodes of
              [] => Draw.Empty
            | [one] => one
            | many => Draw.Group many
        in
          {
            widthPt = widthPt,
            heightPt = heightPt,
            background = SOME bgCol,
            root = root
          }
        end
    end

  fun renderXdotString (book : FontBook.t) (src : string) : Draw.scene =
    renderXdot book (DotParse.parse src)

  (* ---- toDotWithLayout: GraphViz.compiled_graph -> DotAst.graph ---- *)

  fun toDotWithLayout (cg : GraphViz.compiled_graph) : DotAst.graph =
    let
      val sc = #scene cg
      val lay = #layout cg
      val W = Real.max (1.0, #widthPt sc)
      val H = Real.max (1.0, #heightPt sc)
      fun toDotY (y : real) : real = H - y
      fun ptToDot (p : G.point) : DotAttr.point2 = {x = #x p, y = toDotY (#y p)}

      val nodesVec = #nodes lay
      val edgesVec = #edges lay
      val clustersVec = #clusters lay
      val labelsVec = #labels lay

      (* Index labels by owner *)
      val nodeLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelNode u => IntMap.insert (m, u, lg)
          | _ => m) IntMap.empty labelsVec
      val edgeLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelEdge e => IntMap.insert (m, e, lg)
          | _ => m) IntMap.empty labelsVec
      val clusterLblMap : GraphGeom.label_geom IntMap.map =
        Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
          case #owner lg of
            GraphGeom.LabelCluster c => IntMap.insert (m, c, lg)
          | _ => m) IntMap.empty labelsVec

      (* Detect directedness from edge arrowhead nodes in scene *)
      val hasDirectedArrow =
        let
          fun scanNode (Draw.Tagged {role = "edge", child = Draw.Group (_ :: headN :: _), ...}) =
                (case headN of Draw.Empty => false | _ => true)
            | scanNode (Draw.Tagged {child, ...}) = scanNode child
            | scanNode (Draw.Group ns) = List.exists scanNode ns
            | scanNode (Draw.Transform (_, c)) = scanNode c
            | scanNode _ = false
        in
          if Vector.length edgesVec = 0 then true
          else scanNode (#root sc)
        end

      val graphKind = if hasDirectedArrow then DotAst.DigraphKind else DotAst.GraphKind
      val edgeOp = if hasDirectedArrow then DotAst.DirectedOp else DotAst.UndirectedOp

      (* Helper: sample contour polygons into DotXdot points *)
      fun sampleSegs (segs : G.segment list) : DotAttr.point2 list =
        let
          val pts = List.concat (List.map (fn s => G.flattenSegment (0.5, s)) segs)
          fun dedup ([], acc) = List.rev acc
            | dedup (p :: ps, []) = dedup (ps, [ptToDot p])
            | dedup (p :: ps, prev :: rest) =
                let val dp = ptToDot p
                in
                  if Real.abs (#x dp - #x prev) < 1.0e~4 andalso Real.abs (#y dp - #y prev) < 1.0e~4 then
                    dedup (ps, prev :: rest)
                  else dedup (ps, dp :: prev :: rest)
                end
        in
          dedup (pts, [])
        end

      fun dotShapeName (s : GraphShape.t) : string =
        case s of
          GraphShape.RoundedBox => "box"
        | GraphShape.CustomDraw _ => "box"
        | GraphShape.CustomContours _ => "polygon"
        | _ => GraphShape.toName s

      fun nodeToDotStmt (ng : GraphGeom.node_geom) : DotAst.stmt =
        let
          val u = #node ng
          val nm = "n" ^ Int.toString u
          val bx = #box ng
          val cx = #x (#center ng)
          val cy = toDotY (#y (#center ng))
          val wIn = Real.max (0.05, (#maxX bx - #minX bx) / 72.0)
          val hIn = Real.max (0.05, (#maxY bx - #minY bx) / 72.0)
          val shp = #shape ng
          val shpName = dotShapeName shp
          val styleAttrs =
            case shp of
              GraphShape.RoundedBox => [DotAst.attr ("style", DotAst.Quoted "rounded")]
            | _ => []

          val drawOps =
            case shp of
              GraphShape.Ellipse =>
                [DotXdot.PenColor "#000000",
                 DotXdot.UnfilledEllipse {x = cx, y = cy, w = 0.5 * (#maxX bx - #minX bx), h = 0.5 * (#maxY bx - #minY bx)}]
            | GraphShape.Circle =>
                let val r = 0.5 * Real.min (#maxX bx - #minX bx, #maxY bx - #minY bx)
                in [DotXdot.PenColor "#000000", DotXdot.UnfilledEllipse {x = cx, y = cy, w = r, h = r}] end
            | _ =>
                let
                  val cs = GraphShape.outerContours (shp, bx)
                  val pts = case cs of c :: _ => sampleSegs c | [] => []
                in
                  if List.length pts >= 3 then
                    [DotXdot.PenColor "#000000", DotXdot.UnfilledPolygon pts]
                  else
                    [DotXdot.PenColor "#000000",
                     DotXdot.UnfilledPolygon [
                       {x = #minX bx, y = toDotY (#minY bx)},
                       {x = #maxX bx, y = toDotY (#minY bx)},
                       {x = #maxX bx, y = toDotY (#maxY bx)},
                       {x = #minX bx, y = toDotY (#maxY bx)}
                     ]]
                end
          val drawStr = DotXdot.toString drawOps

          val (lblAttrs, ldrawAttrs) =
            case IntMap.find (nodeLblMap, u) of
              NONE => ([], [])
            | SOME lg =>
                let
                  val lStr = DotXdot.toString [
                    DotXdot.Font {size = 10.0, name = "Times-Roman"},
                    DotXdot.PenColor "#000000",
                    DotXdot.Text {
                      x = #x (#anchor lg),
                      y = toDotY (#y (#anchor lg)) - 3.0,
                      align = DotXdot.TextCenter,
                      width = Real.max (4.0, #maxX (#box lg) - #minX (#box lg)),
                      text = #text lg
                    }
                  ]
                in
                  ([DotAst.attr ("label", DotPrint.quotedText (#text lg))],
                   [DotAst.attr ("_ldraw_", DotPrint.quotedText lStr)])
                end

          val attrs =
            [
              DotAst.attr ("pos", DotAst.Quoted (fmtPt (cx, cy))),
              DotAst.attr ("width", DotAst.Numeral (fmtReal wIn)),
              DotAst.attr ("height", DotAst.Numeral (fmtReal hIn)),
              DotAst.attr ("shape", DotAst.Ident shpName),
              DotAst.attr ("_draw_", DotPrint.quotedText drawStr)
            ] @ styleAttrs @ lblAttrs @ ldrawAttrs
        in
          DotAst.NodeStmt {node = DotAst.simpleNode nm, attrs = [attrs]}
        end

      (* Match edge endpoints to closest node *)
      fun distSqToBox (p : G.point, b : G.box) : real =
        let
          val dx =
            if #x p < #minX b then #minX b - #x p
            else if #x p > #maxX b then #x p - #maxX b
            else 0.0
          val dy =
            if #y p < #minY b then #minY b - #y p
            else if #y p > #maxY b then #y p - #maxY b
            else 0.0
        in
          dx * dx + dy * dy
        end

      fun closestNode (p : G.point) : Graph.node_id =
        let
          val n = Vector.length nodesVec
          fun loop (i, bestId, bestBoxD, bestCenD) =
            if i >= n then bestId
            else
              let
                val ng = Vector.sub (nodesVec, i)
                val bd = distSqToBox (p, #box ng)
                val dx = #x p - #x (#center ng)
                val dy = #y p - #y (#center ng)
                val cd = dx * dx + dy * dy
                val better =
                  bd < bestBoxD - 1.0e~6
                  orelse (Real.abs (bd - bestBoxD) <= 1.0e~6 andalso cd < bestCenD)
              in
                if better then loop (i + 1, #node ng, bd, cd)
                else loop (i + 1, bestId, bestBoxD, bestCenD)
              end
        in
          if n = 0 then 0 else loop (0, #node (Vector.sub (nodesVec, 0)), Real.posInf, Real.posInf)
        end

      fun segsToCubicPoints (segs : G.segment list) : DotAttr.point2 list =
        let
          fun oneSeg (s : G.segment) : (DotAttr.point2 * DotAttr.point2 * DotAttr.point2 * DotAttr.point2) list =
            case s of
              G.SegLine (a, b) =>
                [(ptToDot a,
                  ptToDot (G.lerpPt (1.0 / 3.0) (a, b)),
                  ptToDot (G.lerpPt (2.0 / 3.0) (a, b)),
                  ptToDot b)]
            | G.SegQuad (a, b, c) =>
                let val (p0, p1, p2, p3) = G.quadToCubic (a, b, c)
                in [(ptToDot p0, ptToDot p1, ptToDot p2, ptToDot p3)] end
            | G.SegCubic (a, b, c, d) =>
                [(ptToDot a, ptToDot b, ptToDot c, ptToDot d)]
            | G.SegArc _ =>
                let
                  val a = G.segmentStart s
                  val b = G.evalSegment (s, 1.0 / 3.0)
                  val c = G.evalSegment (s, 2.0 / 3.0)
                  val d = G.segmentEnd s
                in
                  [(ptToDot a, ptToDot b, ptToDot c, ptToDot d)]
                end
          val cubics = List.concat (List.map oneSeg segs)
        in
          case cubics of
            [] => []
          | (p0, c1, c2, p3) :: rest =>
              p0 :: c1 :: c2 :: p3 :: List.concat (List.map (fn (_, a, b, c) => [a, b, c]) rest)
        end

      fun edgeToDotStmt (eg : GraphGeom.edge_geom) : DotAst.stmt option =
        if Vector.length nodesVec = 0 then NONE
        else
          let
            val segs = #segments eg
            val (srcId, dstId) =
              case segs of
                [] => (0, 0)
              | s0 :: _ =>
                  (closestNode (G.segmentStart s0),
                   closestNode (G.segmentEnd (List.last segs)))
            val srcName = "n" ^ Int.toString srcId
            val dstName = "n" ^ Int.toString dstId
            val splinePts = segsToCubicPoints segs
            val posStr =
              case splinePts of
                [] => ""
              | _ =>
                  let
                    val ptStrs = List.map (fn {x, y} => fmtPt (x, y)) splinePts
                    val prefix =
                      if hasDirectedArrow then
                        let val tip = List.last splinePts
                        in ["e," ^ fmtPt (#x tip, #y tip)] end
                      else []
                  in
                    String.concatWith " " (prefix @ ptStrs)
                  end

            val drawStr =
              if List.length splinePts >= 2 then
                DotXdot.toString [DotXdot.PenColor "#000000", DotXdot.UnfilledBezier splinePts]
              else ""

            val hdrawAttrs =
              if hasDirectedArrow andalso List.length splinePts >= 2 then
                let
                  val tip = List.last splinePts
                  val prev = List.nth (splinePts, List.length splinePts - 2)
                  val dx = #x tip - #x prev
                  val dy = #y tip - #y prev
                  val len = Math.sqrt (dx * dx + dy * dy)
                  val (ux, uy) = if len > 1.0e~6 then (dx / len, dy / len) else (1.0, 0.0)
                  val nx = ~uy
                  val ny = ux
                  val b = {x = #x tip - 7.0 * ux, y = #y tip - 7.0 * uy}
                  val p1 = {x = #x b + 2.5 * nx, y = #y b + 2.5 * ny}
                  val p2 = {x = #x b - 2.5 * nx, y = #y b - 2.5 * ny}
                  val hdStr = DotXdot.toString [
                    DotXdot.PenColor "#000000",
                    DotXdot.FillColor "#000000",
                    DotXdot.FilledPolygon [tip, p1, p2]
                  ]
                in
                  [DotAst.attr ("_hdraw_", DotPrint.quotedText hdStr)]
                end
              else []

            val (lblAttrs, ldrawAttrs) =
              case IntMap.find (edgeLblMap, #edge eg) of
                NONE => ([], [])
              | SOME lg =>
                  let
                    val lx = #x (#anchor lg)
                    val ly = toDotY (#y (#anchor lg))
                    val ldStr = DotXdot.toString [
                      DotXdot.Font {size = 9.0, name = "Times-Roman"},
                      DotXdot.PenColor "#000000",
                      DotXdot.Text {
                        x = lx, y = ly - 3.0, align = DotXdot.TextCenter,
                        width = Real.max (4.0, #maxX (#box lg) - #minX (#box lg)),
                        text = #text lg
                      }
                    ]
                  in
                    ([DotAst.attr ("label", DotPrint.quotedText (#text lg)),
                      DotAst.attr ("lp", DotAst.Quoted (fmtPt (lx, ly)))],
                     [DotAst.attr ("_ldraw_", DotPrint.quotedText ldStr)])
                  end

            val portAttrs =
              (case #srcPort eg of SOME p => [DotAst.attr ("tailport", DotPrint.quotedText p)] | NONE => [])
              @ (case #dstPort eg of SOME p => [DotAst.attr ("headport", DotPrint.quotedText p)] | NONE => [])

            val attrs =
              (if posStr = "" then [] else [DotAst.attr ("pos", DotAst.Quoted posStr)])
              @ (if drawStr = "" then [] else [DotAst.attr ("_draw_", DotPrint.quotedText drawStr)])
              @ hdrawAttrs @ lblAttrs @ ldrawAttrs @ portAttrs
          in
            SOME (DotAst.EdgeStmt {
              head = DotAst.NodeEndpoint (DotAst.simpleNode srcName),
              rest = [(edgeOp, DotAst.NodeEndpoint (DotAst.simpleNode dstName))],
              attrs = if List.null attrs then [] else [attrs]
            })
          end

      (* Assign nodes to innermost enclosing cluster if clusters exist *)
      val nodeClusterMap : GraphHierarchy.cluster_id IntMap.map =
        Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
          let
            val pt = #center ng
            val best = Vector.foldl (fn (clg : GraphGeom.cluster_geom, acc) =>
              let
                val b = #box clg
                val inside =
                  #x pt >= #minX b andalso #x pt <= #maxX b
                  andalso #y pt >= #minY b andalso #y pt <= #maxY b
                val area = (#maxX b - #minX b) * (#maxY b - #minY b)
              in
                if inside then
                  case acc of
                    NONE => SOME (#cluster clg, area)
                  | SOME (_, bestA) => if area < bestA then SOME (#cluster clg, area) else acc
                else acc
              end) NONE clustersVec
          in
            case best of
              SOME (cid, _) => IntMap.insert (m, #node ng, cid)
            | NONE => m
          end) IntMap.empty nodesVec

      val topNodeStmts = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        if IntMap.member (nodeClusterMap, #node ng) then acc
        else nodeToDotStmt ng :: acc) [] nodesVec

      val clusterStmts = Vector.foldr (fn (clg : GraphGeom.cluster_geom, acc) =>
        let
          val cid = #cluster clg
          val b = #box clg
          val lly = toDotY (#maxY b)
          val ury = toDotY (#minY b)
          val bbStr = fmtReal (#minX b) ^ "," ^ fmtReal lly ^ "," ^ fmtReal (#maxX b) ^ "," ^ fmtReal ury
          val drawStr = DotXdot.toString [
            DotXdot.PenColor "#a5b2c6",
            DotXdot.UnfilledPolygon [
              {x = #minX b, y = lly},
              {x = #minX b, y = ury},
              {x = #maxX b, y = ury},
              {x = #maxX b, y = lly}
            ]
          ]
          val (lblAttrs, ldrawAttrs) =
            case IntMap.find (clusterLblMap, cid) of
              NONE => ([], [])
            | SOME lg =>
                let
                  val lx = #x (#anchor lg)
                  val ly = toDotY (#y (#anchor lg))
                  val ldStr = DotXdot.toString [
                    DotXdot.Font {size = 10.0, name = "Times-Roman"},
                    DotXdot.PenColor "#000000",
                    DotXdot.Text {
                      x = lx, y = ly - 3.0, align = DotXdot.TextCenter,
                      width = Real.max (4.0, #maxX (#box lg) - #minX (#box lg)),
                      text = #text lg
                    }
                  ]
                in
                  ([DotAst.GraphAttr (DotAst.attr ("label", DotPrint.quotedText (#text lg))),
                    DotAst.GraphAttr (DotAst.attr ("lp", DotAst.Quoted (fmtPt (lx, ly))))],
                   [DotAst.GraphAttr (DotAst.attr ("_ldraw_", DotPrint.quotedText ldStr))])
                end
          val memberNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, nAcc) =>
            case IntMap.find (nodeClusterMap, #node ng) of
              SOME c => if c = cid then nodeToDotStmt ng :: nAcc else nAcc
            | NONE => nAcc) [] nodesVec
          val subStmts =
            [DotAst.GraphAttr (DotAst.attr ("bb", DotAst.Quoted bbStr)),
             DotAst.GraphAttr (DotAst.attr ("_draw_", DotPrint.quotedText drawStr))]
            @ lblAttrs @ ldrawAttrs @ memberNodes
        in
          DotAst.SubgraphStmt (DotAst.Subgraph {
            id = SOME (DotAst.Ident ("cluster_" ^ Int.toString cid)),
            stmts = subStmts
          }) :: acc
        end) [] clustersVec

      val edgeStmts = Vector.foldr (fn (eg, acc) =>
        case edgeToDotStmt eg of SOME st => st :: acc | NONE => acc) [] edgesVec

      val bgHex =
        case #background sc of
          SOME c => Color.toHex c
        | NONE => "#ffffff"
      val rootDrawStr = DotXdot.toString [
        DotXdot.PenColor "#ffffff00",
        DotXdot.FillColor bgHex,
        DotXdot.FilledPolygon [
          {x = 0.0, y = 0.0},
          {x = 0.0, y = H},
          {x = W, y = H},
          {x = W, y = 0.0}
        ]
      ]
      val rootBbStr = "0,0," ^ fmtReal W ^ "," ^ fmtReal H
      val graphAttrStmt = DotAst.AttrStmt {
        target = DotAst.GraphTarget,
        attrs = [[
          DotAst.attr ("bb", DotAst.Quoted rootBbStr),
          DotAst.attr ("xdotversion", DotAst.Quoted "1.7"),
          DotAst.attr ("_draw_", DotPrint.quotedText rootDrawStr)
        ]]
      }
    in
      {
        strict = false,
        kind = graphKind,
        id = SOME (DotAst.Ident "G"),
        stmts = [graphAttrStmt] @ clusterStmts @ topNodeStmts @ edgeStmts
      }
    end
end
