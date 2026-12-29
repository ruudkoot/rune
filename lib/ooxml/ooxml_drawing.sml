(* DrawingML (ISO/IEC 29500-1 sections 20.1, 20.4, 20.5, 21.4) and Part 4 VML
   (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_DRAWING *)
structure OoxmlDrawing :> OOXML_DRAWING =
struct
  type xfrm = {
    offX : OoxmlUnit.emu,
    offY : OoxmlUnit.emu,
    extCx : OoxmlUnit.emu,
    extCy : OoxmlUnit.emu,
    rotDeg : real,
    flipH : bool,
    flipV : bool
  }

  datatype fill =
      NoFill
    | SolidFill of OoxmlColor.color_spec
    | GradFill of {
        stops : (real * OoxmlColor.color_spec) list,
        angleDeg : real option,
        pathKind : string option
      }
    | BlipFill of {
        embedRelId : string option,
        linkRelId : string option,
        svgRelId : string option,
        stretch : bool
      }
    | PattFill of {preset : string, fg : OoxmlColor.color_spec option, bg : OoxmlColor.color_spec option}
    | GrpFill

  type line_props = {
    width : OoxmlUnit.emu option,
    fill : fill option,
    dash : string option,
    cap : string option,
    join : string option,
    headEnd : string option,
    tailEnd : string option
  }

  datatype geometry =
      PresetGeom of {name : string, guides : (string * IntInf.int) list}
    | CustomGeom of {paths : Geom2d.segment list list, raw : Xml.element}

  type shape_props = {
    xfrm : xfrm option,
    geometry : geometry option,
    fill : fill option,
    line : line_props option,
    has3d : bool,
    raw : Xml.element option
  }

  type text_run = {
    text : string,
    bold : bool option,
    italic : bool option,
    underline : string option,
    fontSizePt : real option,
    fontLatin : string option,
    color : OoxmlColor.color_spec option,
    hyperlinkRelId : string option,
    raw : Xml.element option
  }

  type text_para = {
    align : string option,
    level : int,
    runs : text_run list,
    raw : Xml.element option
  }

  type text_body = {
    paragraphs : text_para list,
    raw : Xml.element option
  }

  datatype shape_node =
      Shape of {id : int, name : string, descr : string, spPr : shape_props, txBody : text_body option, raw : Xml.element option}
    | Picture of {id : int, name : string, descr : string, blip : fill, spPr : shape_props, raw : Xml.element option}
    | Connector of {id : int, name : string, spPr : shape_props, raw : Xml.element option}
    | Group of {id : int, name : string, xfrm : xfrm option, children : shape_node list, raw : Xml.element option}
    | TableGraphic of {id : int, name : string, xfrm : xfrm option, rows : text_body list list, raw : Xml.element option}
    | ChartGraphic of {id : int, name : string, xfrm : xfrm option, chartRelId : string, raw : Xml.element option}
    | SmartArtGraphic of {id : int, name : string, xfrm : xfrm option, dataRelId : string option, layoutRelId : string option, raw : Xml.element option}
    | OtherGraphic of {id : int, name : string, xfrm : xfrm option, raw : Xml.element}

  datatype word_drawing =
      WpInline of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}
    | WpAnchor of {cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, behindDoc : bool, wrapKind : string, id : int, name : string, descr : string, content : shape_node, raw : Xml.element option}

  type cell_marker = {col : int, colOff : OoxmlUnit.emu, row : int, rowOff : OoxmlUnit.emu}

  datatype sheet_anchor =
      TwoCellAnchor of {from : cell_marker, to : cell_marker, content : shape_node, raw : Xml.element option}
    | OneCellAnchor of {from : cell_marker, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}
    | AbsoluteAnchor of {x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu, content : shape_node, raw : Xml.element option}

  type vml_shape = {
    id : string option,
    shapeType : string option,
    style : string option,
    text : string option,
    raw : Xml.element
  }

  val i0 = IntInf.fromInt 0
  fun isAsciiDigit c = c >= #"0" andalso c <= #"9"

  fun parseInf (raw : string) : IntInf.int option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 orelse n > 32 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            if i >= n then true
            else if isAsciiDigit (String.sub (s, i)) then allDigits (i + 1)
            else false
        in
          if start >= n orelse not (allDigits start) then NONE
          else
            let val body = String.extract (s, start, NONE)
            in IntInf.fromString (if neg then "~" ^ body else body) end
        end
    end

  fun parseIntA (raw : string) : int option =
    case parseInf raw of
      NONE => NONE
    | SOME v => (SOME (IntInf.toInt v) handle Overflow => NONE)

  fun parseStrictReal (raw : string) : real option =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 orelse n > 64 then NONE
      else
        let
          val (neg, i0) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, fracStart, i2) =
            if i1 < n andalso String.sub (s, i1) = #"." then (true, i1 + 1, scanDigits (i1 + 1))
            else (false, i1, i1)
          val hasFrac = hasDot andalso i2 > fracStart
        in
          if not hasInt andalso not hasFrac then NONE
          else
            let
              val intPart = if hasInt then String.substring (s, i0, i1 - i0) else "0"
              val fracPart =
                if hasFrac then "." ^ String.substring (s, fracStart, i2 - fracStart)
                else if hasDot then ".0"
                else ""
              val (expOk, expPart) =
                if i2 = n then (true, "")
                else if String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E" then
                  let
                    val (eNeg, e0) =
                      if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"-" then (true, i2 + 2)
                      else if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val e1 = scanDigits e0
                  in
                    if e1 > e0 andalso e1 = n then
                      (true, "e" ^ (if eNeg then "~" else "") ^ String.substring (s, e0, e1 - e0))
                    else (false, "")
                  end
                else (false, "")
            in
              if not expOk then NONE
              else
                case Real.fromString ((if neg then "~" else "") ^ intPart ^ fracPart ^ expPart) of
                  SOME r => if Real.isFinite r then SOME r else NONE
                | NONE => NONE
            end
        end
    end

  fun parsePctFrac (raw : string) : real option =
    let
      val t = Ascii.trim raw
      val n = String.size t
    in
      if n > 0 andalso String.sub (t, n - 1) = #"%" then
        Option.map (fn r => r / 100.0) (parseStrictReal (String.substring (t, 0, n - 1)))
      else
        Option.map OoxmlUnit.pct1000ToFrac (parseInf t)
    end

  fun fmtInf n = if IntInf.< (n, i0) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n
  fun fmtInt n = if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun findLoc (el : Xml.element, loc : string) : Xml.element option =
    List.find (fn ch => #localName (#name ch) = loc) (Xml.childElements el)

  fun findLocs (el : Xml.element, loc : string) : Xml.element list =
    List.filter (fn ch => #localName (#name ch) = loc) (Xml.childElements el)

  fun relAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc andalso OoxmlNs.isFamily OoxmlNs.NsRel (#name a)) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => Xml.attrVal (el, loc)

  fun parseXfrm (el : Xml.element) : xfrm =
    let
      val (ox, oy) =
        case findLoc (el, "off") of
          NONE => (i0, i0)
        | SOME oEl => (Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (oEl, "x")), i0),
                       Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (oEl, "y")), i0))
      val (cx, cy) =
        case findLoc (el, "ext") of
          NONE => (i0, i0)
        | SOME eEl => (Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (eEl, "cx")), i0),
                       Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (eEl, "cy")), i0))
      val rot =
        case Option.mapPartial parseInf (Xml.attrVal (el, "rot")) of
          SOME r => OoxmlUnit.angle60000ToDeg r
        | NONE => 0.0
      val flipH = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (Xml.attrVal (el, "flipH")), false)
      val flipV = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (Xml.attrVal (el, "flipV")), false)
    in
      {offX = ox, offY = oy, extCx = cx, extCy = cy, rotDeg = rot, flipH = flipH, flipV = flipV}
    end

  fun parseFillFromChildren (el : Xml.element) : fill option =
    let
      fun findFill [] = NONE
        | findFill (ch :: rest) =
            case #localName (#name ch) of
              "noFill" => SOME NoFill
            | "grpFill" => SOME GrpFill
            | "solidFill" =>
                (case Xml.childElements ch of
                   ce :: _ => Option.map SolidFill (OoxmlColor.parseColorElement ce)
                 | [] => findFill rest)
            | "gradFill" =>
                let
                  val stops =
                    case findLoc (ch, "gsLst") of
                      NONE => []
                    | SOME gl =>
                        List.mapPartial (fn gs =>
                          let
                            val pos = Option.getOpt (Option.mapPartial parsePctFrac (Xml.attrVal (gs, "pos")), 0.0)
                          in
                            case Xml.childElements gs of
                              ce :: _ => Option.map (fn c => (pos, c)) (OoxmlColor.parseColorElement ce)
                            | [] => NONE
                          end) (findLocs (gl, "gs"))
                  val angOpt =
                    case findLoc (ch, "lin") of
                      SOME lin => Option.map OoxmlUnit.angle60000ToDeg (Option.mapPartial parseInf (Xml.attrVal (lin, "ang")))
                    | NONE => NONE
                  val pathOpt =
                    case findLoc (ch, "path") of
                      SOME p => Xml.attrVal (p, "path")
                    | NONE => NONE
                in SOME (GradFill {stops = stops, angleDeg = angOpt, pathKind = pathOpt}) end
            | "blipFill" =>
                let
                  val blipOpt = findLoc (ch, "blip")
                  val (emb, lnk, svg) =
                    case blipOpt of
                      NONE => (NONE, NONE, NONE)
                    | SOME bl =>
                        let
                          val svgId =
                            case findLoc (bl, "extLst") of
                              NONE => NONE
                            | SOME xl =>
                                let
                                  fun findSvg [] = NONE
                                    | findSvg (ext :: rs) =
                                        (case findLoc (ext, "svgBlip") of
                                           SOME sb => relAttr (sb, "embed")
                                         | NONE => findSvg rs)
                                in findSvg (findLocs (xl, "ext")) end
                        in (relAttr (bl, "embed"), relAttr (bl, "link"), svgId) end
                  val stretch = isSome (findLoc (ch, "stretch"))
                in SOME (BlipFill {embedRelId = emb, linkRelId = lnk, svgRelId = svg, stretch = stretch}) end
            | "pattFill" =>
                let
                  val prst = Option.getOpt (Xml.attrVal (ch, "prst"), "pct5")
                  val fg = Option.mapPartial (fn e => case Xml.childElements e of c :: _ => OoxmlColor.parseColorElement c | [] => NONE) (findLoc (ch, "fgClr"))
                  val bg = Option.mapPartial (fn e => case Xml.childElements e of c :: _ => OoxmlColor.parseColorElement c | [] => NONE) (findLoc (ch, "bgClr"))
                in SOME (PattFill {preset = prst, fg = fg, bg = bg}) end
            | _ => findFill rest
    in findFill (Xml.childElements el) end

  fun parseLine (el : Xml.element) : line_props = {
    width = Option.mapPartial parseInf (Xml.attrVal (el, "w")),
    fill = parseFillFromChildren el,
    dash = Option.mapPartial (fn d => Xml.attrVal (d, "val")) (findLoc (el, "prstDash")),
    cap = Xml.attrVal (el, "cap"),
    join = if isSome (findLoc (el, "round")) then SOME "round"
           else if isSome (findLoc (el, "bevel")) then SOME "bevel"
           else if isSome (findLoc (el, "miter")) then SOME "miter"
           else NONE,
    headEnd = Option.mapPartial (fn h => Xml.attrVal (h, "type")) (findLoc (el, "headEnd")),
    tailEnd = Option.mapPartial (fn t => Xml.attrVal (t, "type")) (findLoc (el, "tailEnd"))
  }

  fun parseCustomGeomPaths (cgEl : Xml.element) : Geom2d.segment list list =
    case findLoc (cgEl, "pathLst") of
      NONE => []
    | SOME pl =>
        List.map
          (fn pathEl =>
            let
              val curX = ref 0.0
              val curY = ref 0.0
              val startX = ref 0.0
              val startY = ref 0.0
              val segsRev = ref ([] : Geom2d.segment list)
              fun finiteInf (v : IntInf.int) : real =
                let val r = Real.fromLargeInt v
                in if Real.isFinite r then r else 0.0 end
              fun ptOf e =
                let
                  val x = finiteInf (Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (e, "x")), i0))
                  val y = finiteInf (Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (e, "y")), i0))
                in {x = x, y = y} end
              val degToRad = Math.pi / 180.0
              val () =
                List.app
                  (fn cmd =>
                    case #localName (#name cmd) of
                      "moveTo" =>
                        (case findLoc (cmd, "pt") of
                           SOME p => let val {x, y} = ptOf p in curX := x; curY := y; startX := x; startY := y end
                         | NONE => ())
                    | "lnTo" =>
                        (case findLoc (cmd, "pt") of
                           SOME p =>
                             let val dst as {x, y} = ptOf p
                             in segsRev := Geom2d.SegLine ({x = !curX, y = !curY}, dst) :: !segsRev; curX := x; curY := y end
                         | NONE => ())
                    | "arcTo" =>
                        (case (Option.mapPartial parseInf (Xml.attrVal (cmd, "wR")),
                               Option.mapPartial parseInf (Xml.attrVal (cmd, "hR")),
                               Option.mapPartial parseInf (Xml.attrVal (cmd, "stAng")),
                               Option.mapPartial parseInf (Xml.attrVal (cmd, "swAng"))) of
                           (SOME wrI, SOME hrI, SOME stI, SOME swI) =>
                             let
                               val wr = finiteInf wrI
                               val hr = finiteInf hrI
                               val stDeg = OoxmlUnit.angle60000ToDeg stI
                               val swDeg = OoxmlUnit.angle60000ToDeg swI
                             in
                               if wr > 0.0 andalso hr > 0.0 andalso Real.isFinite stDeg andalso Real.isFinite swDeg then
                                 let
                                   val stRad = stDeg * degToRad
                                   val enRad = (stDeg + swDeg) * degToRad
                                   val cx = !curX - wr * Math.cos stRad
                                   val cy = !curY - hr * Math.sin stRad
                                   val nx = cx + wr * Math.cos enRad
                                   val ny = cy + hr * Math.sin enRad
                                 in
                                   if Real.isFinite nx andalso Real.isFinite ny then
                                     (segsRev := Geom2d.SegArc {
                                        from = {x = !curX, y = !curY}, rx = wr, ry = hr,
                                        xAxisRotationDeg = 0.0,
                                        largeArc = Real.abs swDeg > 180.0,
                                        sweep = swDeg >= 0.0,
                                        to = {x = nx, y = ny}
                                      } :: !segsRev;
                                      curX := nx; curY := ny)
                                   else ()
                                 end
                               else ()
                             end
                         | _ => ())
                    | "quadBezTo" =>
                        (case findLocs (cmd, "pt") of
                           [p1, p2] =>
                             let val c1 = ptOf p1 val dst as {x, y} = ptOf p2
                             in segsRev := Geom2d.SegQuad ({x = !curX, y = !curY}, c1, dst) :: !segsRev; curX := x; curY := y end
                         | _ => ())
                    | "cubicBezTo" =>
                        (case findLocs (cmd, "pt") of
                           [p1, p2, p3] =>
                             let val c1 = ptOf p1 val c2 = ptOf p2 val dst as {x, y} = ptOf p3
                             in segsRev := Geom2d.SegCubic ({x = !curX, y = !curY}, c1, c2, dst) :: !segsRev; curX := x; curY := y end
                         | _ => ())
                    | "close" =>
                        (if not (Real.== (!curX, !startX) andalso Real.== (!curY, !startY)) then
                           (segsRev := Geom2d.SegLine ({x = !curX, y = !curY}, {x = !startX, y = !startY}) :: !segsRev;
                            curX := !startX; curY := !startY)
                         else ())
                    | _ => ())
                  (Xml.childElements pathEl)
            in List.rev (!segsRev) end)
          (findLocs (pl, "path"))

  fun parseShapeProps (el : Xml.element) : shape_props =
    let
      val geom =
        case findLoc (el, "prstGeom") of
          SOME pg =>
            let
              val nm = Option.getOpt (Xml.attrVal (pg, "prst"), "rect")
              val gds =
                case findLoc (pg, "avLst") of
                  NONE => []
                | SOME av =>
                    List.mapPartial (fn gd =>
                      case (Xml.attrVal (gd, "name"), Xml.attrVal (gd, "fmla")) of
                        (SOME gnm, SOME fm) =>
                          let val toks = String.tokens Char.isSpace fm
                          in
                            case toks of
                              ["val", numStr] => Option.map (fn v => (gnm, v)) (parseInf numStr)
                            | _ => NONE
                          end
                      | _ => NONE) (findLocs (av, "gd"))
            in SOME (PresetGeom {name = nm, guides = gds}) end
        | NONE =>
            (case findLoc (el, "custGeom") of
               SOME cg => SOME (CustomGeom {paths = parseCustomGeomPaths cg, raw = cg})
             | NONE => NONE)
    in
      {
        xfrm = Option.map parseXfrm (findLoc (el, "xfrm")),
        geometry = geom,
        fill = parseFillFromChildren el,
        line = Option.map parseLine (findLoc (el, "ln")),
        has3d = isSome (findLoc (el, "scene3d")) orelse isSome (findLoc (el, "sp3d")),
        raw = SOME el
      }
    end

  fun parseTextRun (el : Xml.element) : text_run =
    let
      val rPrOpt = findLoc (el, "rPr")
      val (b, it, u, sz, lat, col, hl) =
        case rPrOpt of
          NONE => (NONE, NONE, NONE, NONE, NONE, NONE, NONE)
        | SOME rp =>
            let
              val bOpt = Option.mapPartial OoxmlUnit.parseOnOff (Xml.attrVal (rp, "b"))
              val iOpt = Option.mapPartial OoxmlUnit.parseOnOff (Xml.attrVal (rp, "i"))
              val uOpt = Xml.attrVal (rp, "u")
              val szOpt = Option.map (fn n => Real.fromInt n / 100.0) (Option.mapPartial parseIntA (Xml.attrVal (rp, "sz")))
              val latOpt = Option.mapPartial (fn l => Xml.attrVal (l, "typeface")) (findLoc (rp, "latin"))
              val colOpt =
                case parseFillFromChildren rp of
                  SOME (SolidFill c) => SOME c
                | _ => NONE
              val hlOpt = Option.mapPartial (fn h => relAttr (h, "id")) (findLoc (rp, "hlinkClick"))
            in (bOpt, iOpt, uOpt, szOpt, latOpt, colOpt, hlOpt) end
      val txt =
        case findLoc (el, "t") of
          SOME t => Xml.textContent t
        | NONE => if #localName (#name el) = "br" then "\n" else ""
    in
      {text = txt, bold = b, italic = it, underline = u, fontSizePt = sz,
       fontLatin = lat, color = col, hyperlinkRelId = hl, raw = SOME el}
    end

  fun parseTextBody (el : Xml.element) : text_body =
    let
      val paras =
        List.map
          (fn pEl =>
            let
              val pPrOpt = findLoc (pEl, "pPr")
              val align = Option.mapPartial (fn pp => Xml.attrVal (pp, "algn")) pPrOpt
              val lvl = Option.getOpt (Option.mapPartial (fn pp => Option.mapPartial parseIntA (Xml.attrVal (pp, "lvl"))) pPrOpt, 0)
              val runs =
                List.mapPartial
                  (fn ch =>
                    case #localName (#name ch) of
                      "r" => SOME (parseTextRun ch)
                    | "fld" => SOME (parseTextRun ch)
                    | "br" => SOME (parseTextRun ch)
                    | _ => NONE)
                  (Xml.childElements pEl)
            in {align = align, level = lvl, runs = runs, raw = SOME pEl} end)
          (findLocs (el, "p"))
    in {paragraphs = paras, raw = SOME el} end

  fun extractText (tb : text_body) : string =
    String.concatWith "\n" (List.map (fn p => String.concat (List.map #text (#runs p))) (#paragraphs tb))

  fun extractNvMeta (el : Xml.element, nvName : string) : int * string * string =
    case findLoc (el, nvName) of
      NONE => (0, "", "")
    | SOME nv =>
        (case findLoc (nv, "cNvPr") of
           NONE => (0, "", "")
         | SOME cn =>
             (Option.getOpt (Option.mapPartial parseIntA (Xml.attrVal (cn, "id")), 0),
              Option.getOpt (Xml.attrVal (cn, "name"), ""),
              Option.getOpt (Xml.attrVal (cn, "descr"), "")))

  val emptySpPr : shape_props = {xfrm = NONE, geometry = NONE, fill = NONE, line = NONE, has3d = false, raw = NONE}

  val maxShapeDepth = 128

  fun parseShapeNodeD (depth : int) (el : Xml.element) : shape_node option =
    if depth <= 0 then NONE
    else
    case #localName (#name el) of
      "sp" =>
        let
          val (id, nm, descr) = extractNvMeta (el, "nvSpPr")
          val spPr = case findLoc (el, "spPr") of SOME e => parseShapeProps e | NONE => emptySpPr
          val tx = Option.map parseTextBody (findLoc (el, "txBody"))
        in SOME (Shape {id = id, name = nm, descr = descr, spPr = spPr, txBody = tx, raw = SOME el}) end
    | "pic" =>
        let
          val (id, nm, descr) = extractNvMeta (el, "nvPicPr")
          val spPr = case findLoc (el, "spPr") of SOME e => parseShapeProps e | NONE => emptySpPr
          val bl = Option.getOpt (parseFillFromChildren el, NoFill)
        in SOME (Picture {id = id, name = nm, descr = descr, blip = bl, spPr = spPr, raw = SOME el}) end
    | "cxnSp" =>
        let
          val (id, nm, _) = extractNvMeta (el, "nvCxnSpPr")
          val spPr = case findLoc (el, "spPr") of SOME e => parseShapeProps e | NONE => emptySpPr
        in SOME (Connector {id = id, name = nm, spPr = spPr, raw = SOME el}) end
    | "grpSp" =>
        let
          val (id, nm, _) = extractNvMeta (el, "nvGrpSpPr")
          val xf = Option.mapPartial (fn gp => Option.map parseXfrm (findLoc (gp, "xfrm"))) (findLoc (el, "grpSpPr"))
          val chs = List.mapPartial (parseShapeNodeD (depth - 1)) (Xml.childElements el)
        in SOME (Group {id = id, name = nm, xfrm = xf, children = chs, raw = SOME el}) end
    | "graphicFrame" =>
        let
          val (id, nm, _) = extractNvMeta (el, "nvGraphicFramePr")
          val xf = Option.map parseXfrm (findLoc (el, "xfrm"))
          val gDataOpt = Option.mapPartial (fn g => findLoc (g, "graphicData")) (findLoc (el, "graphic"))
        in
          case gDataOpt of
            NONE => SOME (OtherGraphic {id = id, name = nm, xfrm = xf, raw = el})
          | SOME gd =>
              (case findLoc (gd, "tbl") of
                 SOME tblEl =>
                   let
                     val rows =
                       List.map (fn tr =>
                         List.map (fn tc =>
                           case findLoc (tc, "txBody") of SOME tb => parseTextBody tb | NONE => {paragraphs = [], raw = NONE})
                           (findLocs (tr, "tc")))
                         (findLocs (tblEl, "tr"))
                   in SOME (TableGraphic {id = id, name = nm, xfrm = xf, rows = rows, raw = SOME el}) end
               | NONE =>
                   (case findLoc (gd, "chart") of
                      SOME chEl =>
                        SOME (ChartGraphic {id = id, name = nm, xfrm = xf, chartRelId = Option.getOpt (relAttr (chEl, "id"), ""), raw = SOME el})
                    | NONE =>
                        (case findLoc (gd, "relIds") of
                           SOME dgmEl =>
                             SOME (SmartArtGraphic {
                               id = id, name = nm, xfrm = xf,
                               dataRelId = relAttr (dgmEl, "dm"),
                               layoutRelId = relAttr (dgmEl, "lo"),
                               raw = SOME el
                             })
                         | NONE => SOME (OtherGraphic {id = id, name = nm, xfrm = xf, raw = el}))))
        end
    | _ => NONE

  fun parseShapeNode (el : Xml.element) : shape_node option =
    parseShapeNodeD maxShapeDepth el

  (* ---- Preset geometry -> Geom2d.segment list list ---- *)

  fun evalPresetGeometry {name, guides, width, height} : Geom2d.segment list list option =
    if not (Real.isFinite width) orelse not (Real.isFinite height) orelse width < 0.0 orelse height < 0.0 then
      NONE
    else
    let
      val w = width
      val h = height
      fun rect () = [[
        Geom2d.SegLine ({x = 0.0, y = 0.0}, {x = w, y = 0.0}),
        Geom2d.SegLine ({x = w, y = 0.0}, {x = w, y = h}),
        Geom2d.SegLine ({x = w, y = h}, {x = 0.0, y = h}),
        Geom2d.SegLine ({x = 0.0, y = h}, {x = 0.0, y = 0.0})
      ]]
      fun roundRect () =
        let
          val adjRaw =
            case List.find (fn (g, _) => g = "adj") guides of
              SOME (_, v) => Real.fromLargeInt v / 100000.0
            | NONE => 0.16667
          val adj = if not (Real.isFinite adjRaw) then 0.16667
                    else if adjRaw < 0.0 then 0.0
                    else if adjRaw > 0.5 then 0.5
                    else adjRaw
          val r = Real.min (w, h) * adj
        in
          if r <= 0.0 then rect ()
          else [[
            Geom2d.SegLine ({x = r, y = 0.0}, {x = w - r, y = 0.0}),
            Geom2d.SegArc {from = {x = w - r, y = 0.0}, rx = r, ry = r, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = w, y = r}},
            Geom2d.SegLine ({x = w, y = r}, {x = w, y = h - r}),
            Geom2d.SegArc {from = {x = w, y = h - r}, rx = r, ry = r, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = w - r, y = h}},
            Geom2d.SegLine ({x = w - r, y = h}, {x = r, y = h}),
            Geom2d.SegArc {from = {x = r, y = h}, rx = r, ry = r, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = 0.0, y = h - r}},
            Geom2d.SegLine ({x = 0.0, y = h - r}, {x = 0.0, y = r}),
            Geom2d.SegArc {from = {x = 0.0, y = r}, rx = r, ry = r, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = r, y = 0.0}}
          ]]
        end
      fun triangle () = [[
        Geom2d.SegLine ({x = w * 0.5, y = 0.0}, {x = w, y = h}),
        Geom2d.SegLine ({x = w, y = h}, {x = 0.0, y = h}),
        Geom2d.SegLine ({x = 0.0, y = h}, {x = w * 0.5, y = 0.0})
      ]]
      fun diamond () = [[
        Geom2d.SegLine ({x = w * 0.5, y = 0.0}, {x = w, y = h * 0.5}),
        Geom2d.SegLine ({x = w, y = h * 0.5}, {x = w * 0.5, y = h}),
        Geom2d.SegLine ({x = w * 0.5, y = h}, {x = 0.0, y = h * 0.5}),
        Geom2d.SegLine ({x = 0.0, y = h * 0.5}, {x = w * 0.5, y = 0.0})
      ]]
      fun ellipse () =
        let val rx = w * 0.5 val ry = h * 0.5
        in [[
          Geom2d.SegArc {from = {x = 0.0, y = ry}, rx = rx, ry = ry, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = w, y = ry}},
          Geom2d.SegArc {from = {x = w, y = ry}, rx = rx, ry = ry, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = {x = 0.0, y = ry}}
        ]] end
      fun line () = [[Geom2d.SegLine ({x = 0.0, y = 0.0}, {x = w, y = h})]]
    in
      case name of
        "rect" => SOME (rect ())
      | "roundRect" => SOME (roundRect ())
      | "ellipse" => SOME (ellipse ())
      | "triangle" => SOME (triangle ())
      | "diamond" => SOME (diamond ())
      | "line" => SOME (line ())
      | "straightConnector1" => SOME (line ())
      | _ => SOME (rect ())
    end

  (* ---- Image dimension probing via lib/image ImageProbe ---- *)

  fun probeImageEmu (bytes : Word8Vector.vector) =
    let
      (* Default 96 DPI: 1 pixel = 9525 EMU; honor embedded DPI when valid *)
      fun pxToEmu (px : int, dpiOpt : real option) : OoxmlUnit.emu =
        case dpiOpt of
          SOME d =>
            if Real.isFinite d andalso d >= 1.0 andalso d <= 100000.0 then
              (OoxmlUnit.inchToEmu (Real.fromInt px / d) handle Overflow => IntInf.* (IntInf.fromInt px, IntInf.fromInt 9525) | Domain => IntInf.* (IntInf.fromInt px, IntInf.fromInt 9525))
            else IntInf.* (IntInf.fromInt px, IntInf.fromInt 9525)
        | NONE => IntInf.* (IntInf.fromInt px, IntInf.fromInt 9525)
    in
      case (ImageProbe.probe bytes handle _ => NONE) of
        NONE => NONE
      | SOME h =>
          if #width h <= 0 orelse #height h <= 0 then NONE
          else
            let
              val (ct, ext) =
                case #format h of
                  ImageProbe.FormatPng => ("image/png", "png")
                | ImageProbe.FormatJpeg => ("image/jpeg", "jpeg")
                | ImageProbe.FormatTiff => ("image/tiff", "tiff")
            in
              SOME {contentType = ct, extension = ext, cx = pxToEmu (#width h, #dpiX h), cy = pxToEmu (#height h, #dpiY h)}
            end
    end

  (* ---- WordprocessingDrawing (wp:inline / wp:anchor) ---- *)

  fun parseWordDrawing (el : Xml.element) : word_drawing option =
    let
      val innerOpt =
        case #localName (#name el) of
          "drawing" => (case findLoc (el, "inline") of SOME e => SOME (true, e)
                        | NONE => Option.map (fn e => (false, e)) (findLoc (el, "anchor")))
        | "inline" => SOME (true, el)
        | "anchor" => SOME (false, el)
        | _ => NONE
    in
      case innerOpt of
        NONE => NONE
      | SOME (isInline, wEl) =>
          let
            val (cx, cy) =
              case findLoc (wEl, "extent") of
                NONE => (i0, i0)
              | SOME ex => (Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cx")), i0),
                            Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cy")), i0))
            val (id, nm, descr) =
              case findLoc (wEl, "docPr") of
                NONE => (1, "Picture", "")
              | SOME dp => (Option.getOpt (Option.mapPartial parseIntA (Xml.attrVal (dp, "id")), 1),
                            Option.getOpt (Xml.attrVal (dp, "name"), "Picture"),
                            Option.getOpt (Xml.attrVal (dp, "descr"), ""))
            val gDataOpt = Option.mapPartial (fn g => findLoc (g, "graphicData")) (findLoc (wEl, "graphic"))
            val content =
              case gDataOpt of
                NONE => OtherGraphic {id = id, name = nm, xfrm = NONE, raw = wEl}
              | SOME gd =>
                  (case Xml.childElements gd of
                     ch :: _ =>
                       (case parseShapeNode ch of
                          SOME sn => sn
                        | NONE =>
                            if #localName (#name ch) = "chart" then
                              ChartGraphic {id = id, name = nm, xfrm = NONE, chartRelId = Option.getOpt (relAttr (ch, "id"), ""), raw = SOME ch}
                            else OtherGraphic {id = id, name = nm, xfrm = NONE, raw = ch})
                   | [] => OtherGraphic {id = id, name = nm, xfrm = NONE, raw = gd})
          in
            if isInline then
              SOME (WpInline {cx = cx, cy = cy, id = id, name = nm, descr = descr, content = content, raw = SOME el})
            else
              let
                val behind = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (Xml.attrVal (wEl, "behindDoc")), false)
                val wrap =
                  if isSome (findLoc (wEl, "wrapSquare")) then "wrapSquare"
                  else if isSome (findLoc (wEl, "wrapTight")) then "wrapTight"
                  else if isSome (findLoc (wEl, "wrapThrough")) then "wrapThrough"
                  else if isSome (findLoc (wEl, "wrapTopAndBottom")) then "wrapTopAndBottom"
                  else "wrapNone"
              in
                SOME (WpAnchor {cx = cx, cy = cy, behindDoc = behind, wrapKind = wrap, id = id, name = nm, descr = descr, content = content, raw = SOME el})
              end
          end
    end

  fun writeWordDrawing (conf : OoxmlNs.conformance) (wd : word_drawing) : Xml.element =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
      val wp = XmlBuild.ns {prefix = SOME "wp", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlWp)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val pic = XmlBuild.ns {prefix = SOME "pic", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlPic)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
      val (cx, cy, id, nm, descr, content) =
        case wd of
          WpInline {cx, cy, id, name, descr, content, ...} => (cx, cy, id, name, descr, content)
        | WpAnchor {cx, cy, id, name, descr, content, ...} => (cx, cy, id, name, descr, content)
      val graphicNode =
        case content of
          Picture {blip = BlipFill {embedRelId, linkRelId, ...}, ...} =>
            let
              val blipAttrs =
                (case embedRelId of SOME rId => [#attr r ("embed", rId)] | NONE => [])
                @ (case linkRelId of SOME rId => [#attr r ("link", rId)] | NONE => [])
            in
              #node a "graphic" [#decl a] [
                #node a "graphicData" [XmlBuild.attr ("uri", OoxmlNs.nsUri (conf, OoxmlNs.NsDmlPic))] [
                  #node pic "pic" [#decl pic] [
                    #node pic "nvPicPr" [] [
                      #node pic "cNvPr" [XmlBuild.attr ("id", fmtInt id), XmlBuild.attr ("name", nm)] [],
                      #node pic "cNvPicPr" [] []
                    ],
                    #node pic "blipFill" [] [
                      #node a "blip" blipAttrs [],
                      #node a "stretch" [] [#node a "fillRect" [] []]
                    ],
                    #node pic "spPr" [] [
                      #node a "xfrm" [] [
                        #node a "off" [XmlBuild.attr ("x", "0"), XmlBuild.attr ("y", "0")] [],
                        #node a "ext" [XmlBuild.attr ("cx", fmtInf cx), XmlBuild.attr ("cy", fmtInf cy)] []
                      ],
                      #node a "prstGeom" [XmlBuild.attr ("prst", "rect")] [#node a "avLst" [] []]
                    ]
                  ]
                ]
              ]
            end
        | ChartGraphic {chartRelId, ...} =>
            let val c = XmlBuild.ns {prefix = SOME "c", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart)}
            in
              #node a "graphic" [#decl a] [
                #node a "graphicData" [XmlBuild.attr ("uri", OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart))] [
                  #node c "chart" [#decl c, #attr r ("id", chartRelId)] []
                ]
              ]
            end
        | OtherGraphic {raw, ...} => Xml.Element raw
        | _ =>
            #node a "graphic" [#decl a] [
              #node a "graphicData" [XmlBuild.attr ("uri", OoxmlNs.nsUri (conf, OoxmlNs.NsDml))] []
            ]
      val docPrNode =
        #node wp "docPr" [XmlBuild.attr ("id", fmtInt id), XmlBuild.attr ("name", nm),
                          XmlBuild.attr ("descr", descr)] []
      val cNvNode =
        #node wp "cNvGraphicFramePr" [] [
          #node a "graphicFrameLocks" [#decl a, XmlBuild.attr ("noChangeAspect", OoxmlUnit.formatOnOff conf true)] []
        ]
      val extNode = #node wp "extent" [XmlBuild.attr ("cx", fmtInf cx), XmlBuild.attr ("cy", fmtInf cy)] []
      val effNode = #node wp "effectExtent" [XmlBuild.attr ("l", "0"), XmlBuild.attr ("t", "0"),
                                             XmlBuild.attr ("r", "0"), XmlBuild.attr ("b", "0")] []
      val bodyNode =
        case wd of
          WpInline _ =>
            #node wp "inline" [#decl wp, #decl r,
                               XmlBuild.attr ("distT", "0"), XmlBuild.attr ("distB", "0"),
                               XmlBuild.attr ("distL", "0"), XmlBuild.attr ("distR", "0")] [
              extNode, effNode, docPrNode, cNvNode, graphicNode
            ]
        | WpAnchor {behindDoc, wrapKind, ...} =>
            let
              val wrapNode =
                case wrapKind of
                  "wrapSquare" => #node wp "wrapSquare" [XmlBuild.attr ("wrapText", "bothSides")] []
                | "wrapTight" => #node wp "wrapTight" [XmlBuild.attr ("wrapText", "bothSides")] []
                | "wrapThrough" => #node wp "wrapThrough" [XmlBuild.attr ("wrapText", "bothSides")] []
                | "wrapTopAndBottom" => #node wp "wrapTopAndBottom" [] []
                | _ => #node wp "wrapNone" [] []
              val b0 = OoxmlUnit.formatOnOff conf false
              val b1 = OoxmlUnit.formatOnOff conf true
            in
              #node wp "anchor" [#decl wp, #decl r,
                                 XmlBuild.attr ("distT", "0"), XmlBuild.attr ("distB", "0"),
                                 XmlBuild.attr ("distL", "0"), XmlBuild.attr ("distR", "0"),
                                 XmlBuild.attr ("simplePos", b0),
                                 XmlBuild.attr ("relativeHeight", "0"),
                                 XmlBuild.attr ("behindDoc", OoxmlUnit.formatOnOff conf behindDoc),
                                 XmlBuild.attr ("locked", b0),
                                 XmlBuild.attr ("layoutInCell", b1),
                                 XmlBuild.attr ("allowOverlap", b1)] [
                #node wp "simplePos" [XmlBuild.attr ("x", "0"), XmlBuild.attr ("y", "0")] [],
                #node wp "positionH" [XmlBuild.attr ("relativeFrom", "column")] [#node wp "posOffset" [] [XmlBuild.txt "0"]],
                #node wp "positionV" [XmlBuild.attr ("relativeFrom", "paragraph")] [#node wp "posOffset" [] [XmlBuild.txt "0"]],
                extNode, effNode, wrapNode, docPrNode, cNvNode, graphicNode
              ]
            end
    in
      #el w "drawing" [] [bodyNode]
    end

  (* ---- SpreadsheetDrawing (xdr:wsDr) ---- *)

  fun parseMarker (el : Xml.element) : cell_marker = {
    col = Option.getOpt (Option.mapPartial (fn e => parseIntA (Xml.textContent e)) (findLoc (el, "col")), 0),
    colOff = Option.getOpt (Option.mapPartial (fn e => parseInf (Xml.textContent e)) (findLoc (el, "colOff")), i0),
    row = Option.getOpt (Option.mapPartial (fn e => parseIntA (Xml.textContent e)) (findLoc (el, "row")), 0),
    rowOff = Option.getOpt (Option.mapPartial (fn e => parseInf (Xml.textContent e)) (findLoc (el, "rowOff")), i0)
  }

  fun parseSheetDrawing (doc : Xml.document) : sheet_anchor list =
    List.mapPartial
      (fn ch =>
        let
          val contentOpt = List.find isSome (List.map parseShapeNode (Xml.childElements ch))
        in
          case contentOpt of
            SOME (SOME sn) =>
              (case #localName (#name ch) of
                 "twoCellAnchor" =>
                   (case (findLoc (ch, "from"), findLoc (ch, "to")) of
                      (SOME f, SOME t) => SOME (TwoCellAnchor {from = parseMarker f, to = parseMarker t, content = sn, raw = SOME ch})
                    | _ => NONE)
               | "oneCellAnchor" =>
                   (case (findLoc (ch, "from"), findLoc (ch, "ext")) of
                      (SOME f, SOME ex) =>
                        SOME (OneCellAnchor {
                          from = parseMarker f,
                          cx = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cx")), i0),
                          cy = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cy")), i0),
                          content = sn, raw = SOME ch
                        })
                    | _ => NONE)
               | "absoluteAnchor" =>
                   (case (findLoc (ch, "pos"), findLoc (ch, "ext")) of
                      (SOME p, SOME ex) =>
                        SOME (AbsoluteAnchor {
                          x = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (p, "x")), i0),
                          y = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (p, "y")), i0),
                          cx = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cx")), i0),
                          cy = Option.getOpt (Option.mapPartial parseInf (Xml.attrVal (ex, "cy")), i0),
                          content = sn, raw = SOME ch
                        })
                    | _ => NONE)
               | _ => NONE)
          | _ => NONE
        end)
      (Xml.childElements (#root doc))

  fun writeSheetDrawing (conf : OoxmlNs.conformance) (anchors : sheet_anchor list) : Xml.document =
    let
      val xdr = XmlBuild.ns {prefix = SOME "xdr", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlXdr)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
      val c = XmlBuild.ns {prefix = SOME "c", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart)}
      fun wrMarker (tag, m : cell_marker) =
        #node xdr tag [] [
          #node xdr "col" [] [XmlBuild.txt (fmtInt (#col m))],
          #node xdr "colOff" [] [XmlBuild.txt (fmtInf (#colOff m))],
          #node xdr "row" [] [XmlBuild.txt (fmtInt (#row m))],
          #node xdr "rowOff" [] [XmlBuild.txt (fmtInf (#rowOff m))]
        ]
      fun wrContent (sn : shape_node) : Xml.node list =
        case sn of
          ChartGraphic {id, name, chartRelId, ...} => [
            #node xdr "graphicFrame" [] [
              #node xdr "nvGraphicFramePr" [] [
                #node xdr "cNvPr" [XmlBuild.attr ("id", fmtInt id), XmlBuild.attr ("name", name)] [],
                #node xdr "cNvGraphicFramePr" [] []
              ],
              #node xdr "xfrm" [] [#node a "off" [XmlBuild.attr ("x", "0"), XmlBuild.attr ("y", "0")] [],
                                   #node a "ext" [XmlBuild.attr ("cx", "0"), XmlBuild.attr ("cy", "0")] []],
              #node a "graphic" [] [
                #node a "graphicData" [XmlBuild.attr ("uri", OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart))] [
                  #node c "chart" [#decl c, #attr r ("id", chartRelId)] []
                ]
              ]
            ]
          ]
        | Picture {id, name, descr, blip = BlipFill {embedRelId, linkRelId, ...}, ...} =>
            let
              val blipAttrs =
                (case embedRelId of SOME rId => [#attr r ("embed", rId)] | NONE => [])
                @ (case linkRelId of SOME rId => [#attr r ("link", rId)] | NONE => [])
            in
              [
                #node xdr "pic" [] [
                  #node xdr "nvPicPr" [] [
                    #node xdr "cNvPr" [XmlBuild.attr ("id", fmtInt id), XmlBuild.attr ("name", name), XmlBuild.attr ("descr", descr)] [],
                    #node xdr "cNvPicPr" [] []
                  ],
                  #node xdr "blipFill" [] [
                    #node a "blip" blipAttrs [],
                    #node a "stretch" [] [#node a "fillRect" [] []]
                  ],
                  #node xdr "spPr" [] [
                    #node a "prstGeom" [XmlBuild.attr ("prst", "rect")] [#node a "avLst" [] []]
                  ]
                ]
              ]
            end
        | Shape {raw = SOME e, ...} => [Xml.Element e]
        | Shape {id, name, descr, txBody, ...} =>
            let
              val txNodes =
                case txBody of
                  NONE => []
                | SOME tb =>
                    let
                      val ps = List.map (fn p =>
                        #node a "p" [] (List.map (fn run => #node a "r" [] [#node a "t" [] [XmlBuild.txt (#text run)]]) (#runs p))) (#paragraphs tb)
                    in [#node xdr "txBody" [] (#node a "bodyPr" [] [] :: #node a "lstStyle" [] [] :: ps)] end
            in
              [
                #node xdr "sp" [] (
                  [
                    #node xdr "nvSpPr" [] [
                      #node xdr "cNvPr" [XmlBuild.attr ("id", fmtInt id), XmlBuild.attr ("name", name), XmlBuild.attr ("descr", descr)] [],
                      #node xdr "cNvSpPr" [] []
                    ],
                    #node xdr "spPr" [] [#node a "prstGeom" [XmlBuild.attr ("prst", "rect")] [#node a "avLst" [] []]]
                  ] @ txNodes
                )
              ]
            end
        | OtherGraphic {raw, ...} => [Xml.Element raw]
        | _ => []
      fun wrAnchor anc =
        case anc of
          TwoCellAnchor {raw = SOME e, ...} => Xml.Element e
        | OneCellAnchor {raw = SOME e, ...} => Xml.Element e
        | AbsoluteAnchor {raw = SOME e, ...} => Xml.Element e
        | TwoCellAnchor {from, to, content, raw = NONE} =>
            #node xdr "twoCellAnchor" [] ([wrMarker ("from", from), wrMarker ("to", to)] @ wrContent content @ [#node xdr "clientData" [] []])
        | OneCellAnchor {from, cx, cy, content, raw = NONE} =>
            #node xdr "oneCellAnchor" [] (
              [wrMarker ("from", from),
               #node xdr "ext" [XmlBuild.attr ("cx", fmtInf cx), XmlBuild.attr ("cy", fmtInf cy)] []]
              @ wrContent content @ [#node xdr "clientData" [] []]
            )
        | AbsoluteAnchor {x, y, cx, cy, content, raw = NONE} =>
            #node xdr "absoluteAnchor" [] (
              [#node xdr "pos" [XmlBuild.attr ("x", fmtInf x), XmlBuild.attr ("y", fmtInf y)] [],
               #node xdr "ext" [XmlBuild.attr ("cx", fmtInf cx), XmlBuild.attr ("cy", fmtInf cy)] []]
              @ wrContent content @ [#node xdr "clientData" [] []]
            )
      val root = #el xdr "wsDr" [#decl xdr, #decl a, #decl r] (List.map wrAnchor anchors)
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  (* ---- Part 4 Legacy VML ---- *)

  fun parseVmlShapes (doc : Xml.document) : vml_shape list =
    let
      val outRev = ref ([] : vml_shape list)
      fun walk (depth : int, e : Xml.element) =
        if depth <= 0 then ()
        else
          let val loc = #localName (#name e)
          in
            if OoxmlNs.isFamily OoxmlNs.NsVml (#name e)
               andalso (loc = "shape" orelse loc = "rect" orelse loc = "oval" orelse loc = "line" orelse loc = "roundrect")
            then
              let
                val txt = Ascii.trim (Xml.textContent e)
              in
                outRev := {
                  id = Xml.attrVal (e, "id"),
                  shapeType = Xml.attrVal (e, "type"),
                  style = Xml.attrVal (e, "style"),
                  text = if size txt > 0 then SOME txt else NONE,
                  raw = e
                } :: !outRev
              end
            else List.app (fn ch => walk (depth - 1, ch)) (Xml.childElements e)
          end
      val () = walk (maxShapeDepth, #root doc)
    in List.rev (!outRev) end
end
