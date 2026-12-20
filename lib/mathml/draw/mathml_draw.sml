(* MathmlDraw: Multi-backend Draw.scene, Svg.document, Image.t exporter and
   FontMath.math_ast AST bridge for MathmlLayout (docs/plans/lib/mathml.md, M9).

   Implements: MATHML_DRAW *)
structure MathmlDraw :> MATHML_DRAW =
struct
  structure ML = MathmlLayout
  structure G = Geom2d
  structure T = MathmlTypes
  structure B = MathmlBuild
  structure FM = FontMath

  fun boxToDraw {paddingPt : real, background : Color.t option} (box : ML.layout_box) : Draw.scene =
    let
      val pad = Real.max (0.0, paddingPt)
      val w = Real.max (1.0, #widthPt box + 2.0 * pad)
      val asc = Real.max (1.0, #ascentPt box)
      val desc = Real.max (0.0, #descentPt box)
      val h = Real.max (1.0, asc + desc + 2.0 * pad)
      val baseY = pad + asc (* top-down Y coordinate of MathML baseline y = 0 *)

      fun flipY (yUp : real) : real = baseY - yUp

      fun flipSeg (seg : G.segment) : G.segment =
        let
          fun fp (p : G.point) = G.pt (#x p + pad, flipY (#y p))
        in
          case seg of
            G.SegLine (p0, p1) => G.SegLine (fp p0, fp p1)
          | G.SegQuad (p0, p1, p2) => G.SegQuad (fp p0, fp p1, fp p2)
          | G.SegCubic (p0, p1, p2, p3) => G.SegCubic (fp p0, fp p1, fp p2, fp p3)
          | G.SegArc r =>
              G.SegArc {from = fp (#from r), rx = #rx r, ry = #ry r, xAxisRotationDeg = ~(#xAxisRotationDeg r),
                        largeArc = #largeArc r, sweep = not (#sweep r), to = fp (#to r)}
        end

      fun emitPrim (p : ML.prim) : Draw.node =
        case p of
          ML.LGlyph {font, glyphId, codepoint, sizePt, xPt, yPt, color} =>
            Draw.Math {
              origin = G.pt (pad, baseY),
              mathBox = {
                widthPt = #widthPt box, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0,
                prims = [FontMath.MathGlyph {font = font, glyphId = glyphId, codepoint = codepoint, sizePt = sizePt, xPt = xPt, yPt = yPt}]
              },
              paint = Draw.Solid color
            }
        | ML.LRule {xPt, yPt, widthPt, heightPt, color} =>
            Draw.Fill {
              contours = DrawPath.rect {minX = pad + xPt, minY = flipY (yPt + heightPt), maxX = pad + xPt + widthPt, maxY = flipY yPt},
              rule = Draw.NonZero,
              paint = Draw.Solid color
            }
        | ML.LBackground {xPt, yPt, widthPt, heightPt, color} =>
            Draw.Fill {
              contours = DrawPath.rect {minX = pad + xPt, minY = flipY (yPt + heightPt), maxX = pad + xPt + widthPt, maxY = flipY yPt},
              rule = Draw.NonZero,
              paint = Draw.Solid color
            }
        | ML.LPath {contours, stroke, strokeColor, fillColor} =>
            let val cs = List.map (List.map flipSeg) contours
            in
              case (fillColor, stroke, strokeColor) of
                (SOME fc, SOME st, SOME sc) => Draw.FillAndStroke {contours = cs, rule = Draw.NonZero, fill = Draw.Solid fc, style = st, stroke = Draw.Solid sc}
              | (SOME fc, _, _) => Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fc}
              | (NONE, SOME st, SOME sc) => Draw.Stroke {contours = cs, style = st, paint = Draw.Solid sc}
              | _ => Draw.Empty
            end
        | ML.LTag {nodeId, role, children, ...} =>
            Draw.Tagged {id = nodeId, role = role, child = Draw.Group (List.map emitPrim children)}
    in
      {widthPt = w, heightPt = h, background = background, root = Draw.Group (List.map emitPrim (#prims box))}
    end

  fun toDraw (book, cfg) doc =
    boxToDraw {paddingPt = 4.0, background = NONE} (ML.layout (book, cfg) doc)

  fun toSvg (book, cfg) doc =
    SvgDraw.fromDraw (toDraw (book, cfg) doc)

  fun toImage (book, cfg, {dpi, background}) doc =
    let
      val sc = boxToDraw {paddingPt = 4.0, background = background} (ML.layout (book, cfg) doc)
      val opts : DrawRaster.options = {
        dpi = dpi, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
    in DrawRaster.rasterize opts sc end

  fun styleToVariant st =
    case st of
      FM.MathDefault => NONE
    | FM.MathRoman => SOME MathmlOpDict.Normal
    | FM.MathBold => SOME MathmlOpDict.Bold
    | FM.MathItalic => SOME MathmlOpDict.Italic
    | FM.MathSans => SOME MathmlOpDict.SansSerif
    | FM.MathMono => SOME MathmlOpDict.Monospace
    | FM.MathCal => SOME MathmlOpDict.Script
    | FM.MathBlackboard => SOME MathmlOpDict.DoubleStruck

  fun variantToStyle v =
    case v of
      MathmlOpDict.Normal => FM.MathRoman
    | MathmlOpDict.Bold => FM.MathBold
    | MathmlOpDict.Italic => FM.MathItalic
    | MathmlOpDict.SansSerif => FM.MathSans
    | MathmlOpDict.Monospace => FM.MathMono
    | MathmlOpDict.Script => FM.MathCal
    | MathmlOpDict.DoubleStruck => FM.MathBlackboard
    | _ => FM.MathDefault

  fun isDigitStr s =
    String.size s > 0 andalso CharVector.all (fn c => Char.isDigit c orelse c = #".") s

  fun fromFontMath (ast : FM.math_ast) : T.node =
    case ast of
      FM.MOrd s => if isDigitStr s then B.mn s else B.mi s
    | FM.MOp {text, limits} =>
        T.Mo {
          attrs = T.emptyAttrs,
          moAttrs = {
            form = SOME MathmlOpDict.Prefix, fence = NONE, separator = NONE, lspace = NONE, rspace = NONE,
            stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
            largeop = SOME true, movablelimits = Option.map not limits, accent = NONE, linebreak = NONE
          },
          parts = [T.TokText text]
        }
    | FM.MBin s => B.mo s
    | FM.MRel s => B.mo s
    | FM.MOpen s => B.mo s
    | FM.MClose s => B.mo s
    | FM.MPunct s => B.mo s
    | FM.MFrac {num, den, barThickness} =>
        T.Mfrac {
          attrs = T.emptyAttrs, num = fromFontMath num, den = fromFontMath den,
          linethickness = Option.map T.Pt barThickness,
          numalign = NONE, denomalign = NONE, bevelled = false
        }
    | FM.MSqrt {index = NONE, radicand} => B.msqrt [fromFontMath radicand]
    | FM.MSqrt {index = SOME idx, radicand} => B.mroot (fromFontMath radicand, fromFontMath idx)
    | FM.MScript {base, sub = SOME s, sup = NONE} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.munder (fromFontMath base, fromFontMath s)
         | _ => B.msub (fromFontMath base, fromFontMath s))
    | FM.MScript {base, sub = NONE, sup = SOME p} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.mover (fromFontMath base, fromFontMath p)
         | _ => B.msup (fromFontMath base, fromFontMath p))
    | FM.MScript {base, sub = SOME s, sup = SOME p} =>
        (case base of
           FM.MOp {limits = SOME true, ...} => B.munderover (fromFontMath base, fromFontMath s, fromFontMath p)
         | _ => B.msubsup (fromFontMath base, fromFontMath s, fromFontMath p))
    | FM.MScript {base, sub = NONE, sup = NONE} => fromFontMath base
    | FM.MAccent {accent, body, ...} =>
        T.Mover {attrs = T.emptyAttrs, base = fromFontMath body, over = B.mo accent, accent = SOME true}
    | FM.MDelim {left, right, body} =>
        let
          val lPart = if left = "" orelse left = "." then [] else [B.mo left]
          val rPart = if right = "" orelse right = "." then [] else [B.mo right]
        in B.mrow (lPart @ [fromFontMath body] @ rPart) end
    | FM.MMatrix {left, right, rows} =>
        let
          val tbl = B.mtable (List.map (List.map fromFontMath) rows)
          val lPart = if left = "" orelse left = "." then [] else [B.mo left]
          val rPart = if right = "" orelse right = "." then [] else [B.mo right]
        in if null lPart andalso null rPart then tbl else B.mrow (lPart @ [tbl] @ rPart) end
    | FM.MText s => B.mtext s
    | FM.MStyled (st, body) =>
        (case styleToVariant st of
           SOME v => B.withVariant v (fromFontMath body)
         | NONE => fromFontMath body)
    | FM.MSpace mu => B.mspace (T.Em (mu / 18.0))
    | FM.MRow xs => B.mrow (List.map fromFontMath xs)

  fun toFontMath (node : T.node) : FM.math_ast =
    let
      fun conv n =
        case n of
          T.Mi {attrs, parts} =>
            let val base = FM.MOrd (T.tokenText parts)
            in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, base) | NONE => base end
        | T.Mn {parts, ...} => FM.MOrd (T.tokenText parts)
        | T.Mo {parts, moAttrs, ...} =>
            let
              val s = T.tokenText parts
              val e = MathmlOpDict.resolve (s, Option.getOpt (#form moAttrs, MathmlOpDict.Infix))
            in
              if Option.getOpt (#largeop moAttrs, #largeop e) then FM.MOp {text = s, limits = Option.map not (#movablelimits moAttrs)}
              else if Option.getOpt (#fence moAttrs, #fence e) then
                if #form e = MathmlOpDict.Prefix then FM.MOpen s else FM.MClose s
              else if Option.getOpt (#separator moAttrs, #separator e) then FM.MPunct s
              else if #lspace e >= 5 then FM.MRel s
              else FM.MBin s
            end
        | T.Mtext {parts, ...} => FM.MText (T.tokenText parts)
        | T.Ms {lquote, rquote, parts, ...} => FM.MText (Option.getOpt (lquote, "\"") ^ T.tokenText parts ^ Option.getOpt (rquote, "\""))
        | T.Mspace {width, ...} =>
            let val ems = case width of SOME l => T.lengthToPt {emPt = 1.0, exPt = 0.5, refPt = 1.0} l | NONE => 0.0
            in FM.MSpace (ems * 18.0) end
        | T.Mrow {children, ...} => FM.MRow (List.map conv children)
        | T.Mfrac {num, den, linethickness, ...} =>
            FM.MFrac {
              num = conv num, den = conv den,
              barThickness = Option.map (T.lengthToPt {emPt = 12.0, exPt = 6.0, refPt = 0.48}) linethickness
            }
        | T.Msqrt {children, ...} => FM.MSqrt {index = NONE, radicand = FM.MRow (List.map conv children)}
        | T.Mroot {base, index, ...} => FM.MSqrt {index = SOME (conv index), radicand = conv base}
        | T.Msub {base, sub, ...} => FM.MScript {base = conv base, sub = SOME (conv sub), sup = NONE}
        | T.Msup {base, sup, ...} => FM.MScript {base = conv base, sub = NONE, sup = SOME (conv sup)}
        | T.Msubsup {base, sub, sup, ...} => FM.MScript {base = conv base, sub = SOME (conv sub), sup = SOME (conv sup)}
        | T.Munder {base, under, ...} => FM.MScript {base = conv base, sub = SOME (conv under), sup = NONE}
        | T.Mover {base, over, accent, ...} =>
            if accent = SOME true then FM.MAccent {accent = (case over of T.Mo {parts, ...} => T.tokenText parts | _ => "^"), wide = false, body = conv base}
            else FM.MScript {base = conv base, sub = NONE, sup = SOME (conv over)}
        | T.Munderover {base, under, over, ...} => FM.MScript {base = conv base, sub = SOME (conv under), sup = SOME (conv over)}
        | T.Mfenced _ => conv (MathmlXml.expandMfenced n)
        | T.Mtable {rows, ...} =>
            let
              fun rowCells (T.Mtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map conv children)) cells
                | rowCells (T.Mlabeledtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map conv children)) cells
            in FM.MMatrix {left = "", right = "", rows = List.map rowCells rows} end
        | T.Mstyle {attrs, children} =>
            let val inner = FM.MRow (List.map conv children)
            in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, inner) | NONE => inner end
        | T.Mpadded {children, ...} => FM.MRow (List.map conv children)
        | T.Menclose {children, ...} => FM.MRow (List.map conv children)
        | T.Merror {children, ...} => FM.MRow (List.map conv children)
        | T.Mphantom _ => FM.MSpace 0.0
        | T.Semantics {body, ...} => conv body
        | T.Cn _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Ci _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Capply _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Cbind _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Cbuiltin _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | T.Ccontainer _ => conv (MathmlContent.toPresentation MathmlLimits.defaults n)
        | _ => FM.MOrd ""
    in conv node end
end
