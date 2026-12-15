(* MathmlDraw: Multi-backend Draw.scene, Svg.document, Image.t, and
   FontMath.math_box exporter for MathmlLayout (docs/plans/lib/mathml.md, M9).

   Implements: MATHML_DRAW *)
structure MathmlDraw :> MATHML_DRAW =
struct
  structure ML = MathmlLayout
  structure G = Geom2d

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
    in DrawRaster.rasterize (book, opts) sc end

  fun toFontMathBox (box : ML.layout_box) : FontMath.math_box =
    let
      fun collect (p, acc) =
        case p of
          ML.LGlyph {font, glyphId, codepoint, sizePt, xPt, yPt, ...} =>
            FontMath.MathGlyph {font = font, glyphId = glyphId, codepoint = codepoint, sizePt = sizePt, xPt = xPt, yPt = yPt} :: acc
        | ML.LRule {xPt, yPt, widthPt, heightPt, ...} =>
            FontMath.MathRule {xPt = xPt, yPt = yPt, widthPt = widthPt, heightPt = heightPt} :: acc
        | ML.LTag {children, ...} => List.foldl collect acc children
        | _ => acc
    in
      {
        widthPt = #widthPt box, ascentPt = #ascentPt box,
        descentPt = #descentPt box, italicCorrPt = #italicCorrPt box,
        prims = List.rev (List.foldl collect [] (#prims box))
      }
    end
end
