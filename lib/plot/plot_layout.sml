(* Two-pass constraint-solved 2D plot layout, LaTeX mixed-math text helpers,
   markers, arrows, spines, gridlines, ticks, legends, and Oklab colorbars
   (docs/plans/lib/plot.md, M12-M14, D3, D8). *)

structure PlotLayout =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  val maxLabelBytes : int = 512

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun clampStr (s : string) : string =
    if String.size s <= maxLabelBytes then s
    else String.substring (s, 0, maxLabelBytes)

  (* Layout prose or inline `$...$` LaTeX math on a single shared baseline via
     FontLayout.layoutMixedMath, gracefully falling back to plain prose on
     malformed LaTeX syntax or recursion-bomb inputs. *)
  fun layoutText (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                  maxWidthPt : real option, align : FontLayout.align,
                  rawText : string) : FontLayout.paragraph =
    let
      val text = clampStr rawText
      val sz = Real.max (4.0, Real.min (96.0, if Real.isFinite sizePt then sizePt else 10.0))
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface theme,
        sizePt = sz,
        maxWidthPt = maxWidthPt,
        lineHeightFactor = 1.18,
        baseDir = FontBidi.DirLtr,
        wrap =
          case maxWidthPt of
            SOME _ => FontLayout.KnuthPlassOptimal
          | NONE => FontLayout.NoWrap,
        align = align,
        tabularNums = true
      }
    in
      FontLayout.layoutMixedMath opts text
      handle _ =>
        (FontLayout.layoutParagraph opts text
         handle _ => {lines = [], widthPt = 0.0, heightPt = sz, firstBaselineYPt = sz * 0.8})
    end

  fun textNode (origin : G2.point, para : FontLayout.paragraph, col : Color.t) : Draw.node =
    Draw.Paragraph {
      origin = origin,
      paragraph = para,
      paint = Draw.Solid col
    }

  (* Centered horizontal text at (cx, topY). *)
  fun centeredTextAtTop (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                         cx : real, topY : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignCenter, text)
      in textNode (G2.pt (cx - 0.5 * #widthPt p, topY), p, col) end

  (* Right-aligned text with vertical midpoint at cy and right edge at rx. *)
  fun rightAlignedTextMid (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                           rx : real, cy : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignRight, text)
      in textNode (G2.pt (rx - #widthPt p, cy - 0.5 * #heightPt p), p, col) end

  (* Left-aligned text with vertical midpoint at cy and left edge at lx. *)
  fun leftAlignedTextMid (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                          lx : real, cy : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignLeft, text)
      in textNode (G2.pt (lx, cy - 0.5 * #heightPt p), p, col) end

  (* Centered text rotated by angleDeg around (cx, cy). *)
  fun rotatedCenteredText (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                           cx : real, cy : real, angleDeg : real,
                           col : Color.t, text : string) : Draw.node =
    if String.size text = 0 then Draw.Empty
    else
      let
        val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignCenter, text)
        val n = textNode (G2.pt (~0.5 * #widthPt p, ~0.5 * #heightPt p), p, col)
        val m = G2.mul (G2.translate (cx, cy), G2.rotateDeg angleDeg)
      in
        Draw.Transform (m, n)
      end

  fun strokeStyle (w : real, dash : real list) : DrawPath.stroke_style = {
    widthPt = Real.max (0.1, w),
    cap = DrawPath.CapRound,
    join = DrawPath.JoinRound,
    dash = dash,
    dashOffset = 0.0
  }

  fun lineSegNode (p0 : G2.point, p1 : G2.point, col : Color.t, widthPt : real,
                   dash : real list) : Draw.node =
    Draw.Stroke {
      contours = [[G2.SegLine (p0, p1)]],
      style = strokeStyle (widthPt, dash),
      paint = Draw.Solid col
    }

  (* 2D arrow from p0 to p1 with triangular head of size headPt. *)
  fun arrowNode (p0 : G2.point, p1 : G2.point, col : Color.t,
                 widthPt : real, headPt : real) : Draw.node =
    let
      val dx = #x p1 - #x p0
      val dy = #y p1 - #y p0
      val len = Math.sqrt (dx * dx + dy * dy)
    in
      if not (Real.isFinite len) orelse len < 0.5 then Draw.Empty
      else
        let
          val ux = dx / len
          val uy = dy / len
          val hl = Real.min (headPt, len * 0.45)
          val hw = hl * 0.48
          val bx = #x p1 - ux * hl
          val by = #y p1 - uy * hl
          val left = G2.pt (bx - uy * hw, by + ux * hw)
          val right = G2.pt (bx + uy * hw, by - ux * hw)
          val shaftEnd = G2.pt (bx, by)
          val headContours = P.polygon (Vector.fromList [p1, left, right])
        in
          Draw.Group [
            lineSegNode (p0, shaftEnd, col, widthPt, []),
            Draw.Fill {contours = headContours, rule = Draw.NonZero, paint = Draw.Solid col}
          ]
        end
    end

  (* Standalone directional arrowhead placed at pt pointing along (dx, dy). *)
  fun arrowheadAt (pt : G2.point, dx : real, dy : real, col : Color.t, headPt : real) : Draw.node =
    let
      val len = Math.sqrt (dx * dx + dy * dy)
    in
      if not (Real.isFinite len) orelse len < 1.0e~9 then Draw.Empty
      else
        let
          val ux = dx / len
          val uy = dy / len
          val hw = headPt * 0.48
          val bx = #x pt - ux * headPt
          val by = #y pt - uy * headPt
          val left = G2.pt (bx - uy * hw, by + ux * hw)
          val right = G2.pt (bx + uy * hw, by - ux * hw)
        in
          Draw.Fill {
            contours = P.polygon (Vector.fromList [pt, left, right]),
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }
        end
    end

  (* Marker drawing indexed by integer tag:
     0=Circle, 1=Square, 2=Triangle, 3=Diamond, 4=Plus, 5=Cross, 6=None *)
  fun markerNode (kindCode : int, pt : G2.point, r0 : real,
                  fillCol : Color.t, strokeCol : Color.t, strokeW : real) : Draw.node =
    let
      val r = Real.max (0.5, Real.min (40.0, r0))
      val cx = #x pt
      val cy = #y pt
    in
      if not (Real.isFinite cx) orelse not (Real.isFinite cy) then Draw.Empty
      else
        case kindCode of
          6 => Draw.Empty
        | 0 =>
            let val cs = P.circle (pt, r)
            in
              if strokeW > 0.0 then
                Draw.FillAndStroke {
                  contours = cs, rule = Draw.NonZero,
                  fill = Draw.Solid fillCol,
                  style = strokeStyle (strokeW, []),
                  stroke = Draw.Solid strokeCol
                }
              else Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fillCol}
            end
        | 1 =>
            let val cs = P.rect {minX = cx - r, minY = cy - r, maxX = cx + r, maxY = cy + r}
            in
              if strokeW > 0.0 then
                Draw.FillAndStroke {
                  contours = cs, rule = Draw.NonZero,
                  fill = Draw.Solid fillCol,
                  style = strokeStyle (strokeW, []),
                  stroke = Draw.Solid strokeCol
                }
              else Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fillCol}
            end
        | 2 =>
            let
              val h = r * 1.15
              val cs = P.polygon (Vector.fromList [
                G2.pt (cx, cy - h),
                G2.pt (cx + r * 1.05, cy + h * 0.72),
                G2.pt (cx - r * 1.05, cy + h * 0.72)
              ])
            in
              if strokeW > 0.0 then
                Draw.FillAndStroke {
                  contours = cs, rule = Draw.NonZero,
                  fill = Draw.Solid fillCol,
                  style = strokeStyle (strokeW, []),
                  stroke = Draw.Solid strokeCol
                }
              else Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fillCol}
            end
        | 3 =>
            let
              val d = r * 1.18
              val cs = P.polygon (Vector.fromList [
                G2.pt (cx, cy - d), G2.pt (cx + d, cy),
                G2.pt (cx, cy + d), G2.pt (cx - d, cy)
              ])
            in
              if strokeW > 0.0 then
                Draw.FillAndStroke {
                  contours = cs, rule = Draw.NonZero,
                  fill = Draw.Solid fillCol,
                  style = strokeStyle (strokeW, []),
                  stroke = Draw.Solid strokeCol
                }
              else Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fillCol}
            end
        | 4 =>
            let
              val cs = [
                [G2.SegLine (G2.pt (cx - r, cy), G2.pt (cx + r, cy))],
                [G2.SegLine (G2.pt (cx, cy - r), G2.pt (cx, cy + r))]
              ]
            in
              Draw.Stroke {
                contours = cs,
                style = strokeStyle (Real.max (1.0, strokeW + 0.6), []),
                paint = Draw.Solid fillCol
              }
            end
        | 5 =>
            let
              val d = r * 0.78
              val cs = [
                [G2.SegLine (G2.pt (cx - d, cy - d), G2.pt (cx + d, cy + d))],
                [G2.SegLine (G2.pt (cx - d, cy + d), G2.pt (cx + d, cy - d))]
              ]
            in
              Draw.Stroke {
                contours = cs,
                style = strokeStyle (Real.max (1.0, strokeW + 0.6), []),
                paint = Draw.Solid fillCol
              }
            end
        | _ => Draw.Empty
    end

  (* ---- Vertical Continuous Colorbar ---- *)

  type colorbar_spec = {
    cmap : (real * Color.t) list,
    zMin : real,
    zMax : real,
    divergingPivot : real option
  }

  fun buildColorbar (book : FontBook.t, theme : PlotTheme.t,
                     barBox : G2.box, spec : colorbar_spec) : Draw.node =
    let
      val zMin = #zMin spec
      val zMax = #zMax spec
      val fg = #foreground theme
      val stops =
        let
          val nStops = 11
          val cs =
            case #divergingPivot spec of
              SOME piv => PlotScale.Diverging {cmap = #cmap spec, pivot = piv}
            | NONE => PlotScale.Sequential (#cmap spec)
        in
          List.tabulate (nStops, fn i =>
            let
              val t = Real.fromInt i / Real.fromInt (nStops - 1)
              (* Top of bar (offset 0.0) is zMax, bottom (offset 1.0) is zMin *)
              val z = zMax - t * (zMax - zMin)
            in
              {offset = t, color = PlotScale.sampleColor (cs, (zMin, zMax)) z}
            end)
        end
      val grad = Draw.LinearGradient {
        p0 = G2.pt (#minX barBox, #minY barBox),
        p1 = G2.pt (#minX barBox, #maxY barBox),
        space = ColorPalette.InterpOklab,
        stops = stops
      }
      val barNode = Draw.FillAndStroke {
        contours = P.rect barBox,
        rule = Draw.NonZero,
        fill = grad,
        style = strokeStyle (0.65, []),
        stroke = Draw.Solid fg
      }
      val barH = #maxY barBox - #minY barBox
      val ticks = List.filter #major (PlotScale.ticks {
        scale = PlotScale.Linear,
        minVal = zMin,
        maxVal = zMax,
        targetCount = 5,
        availablePt = barH,
        labelSizePt = #tickLabelSizePt theme
      })
      val span = Real.max (1.0e~15, zMax - zMin)
      val tickNodes = List.concat (List.map (fn tk =>
        let
          val frac = (#value tk - zMin) / span
        in
          if frac < ~0.001 orelse frac > 1.001 then []
          else
            let
              val py = #maxY barBox - frac * barH
            in
              [
                lineSegNode (G2.pt (#maxX barBox, py), G2.pt (#maxX barBox + 3.0, py), fg, 0.65, []),
                leftAlignedTextMid (book, theme, #tickLabelSizePt theme, #maxX barBox + 5.0, py, fg, #label tk)
              ]
            end
        end) ticks)
    in
      Draw.Group (barNode :: tickNodes)
    end

  (* ---- Legend Measurement and Rendering ---- *)

  type legend_entry = {
    label : string,
    color : Color.t,
    dash : real list,
    isPatch : bool,
    markerCode : int,
    tagId : int
  }

  fun measureLegend (book : FontBook.t, theme : PlotTheme.t,
                     entries : legend_entry list) : real * real * (legend_entry * FontLayout.paragraph) list =
    let
      val measured = List.map (fn e =>
        (e, layoutText (book, theme, #legendSizePt theme, NONE, FontLayout.AlignLeft, #label e))) entries
      val swatchW = 18.0
      val gapW = 6.0
      val padX = 7.0
      val padY = 6.0
      val rowGap = 3.5
      val (maxTextW, totalH) =
        List.foldl (fn ((_, p), (mw, th)) =>
          (Real.max (mw, #widthPt p), th + Real.max (#legendSizePt theme * 1.15, #heightPt p) + rowGap))
          (0.0, padY * 2.0 - rowGap) measured
      val boxW = if List.null entries then 0.0 else padX * 2.0 + swatchW + gapW + maxTextW
      val boxH = if List.null entries then 0.0 else Real.max (16.0, totalH)
    in
      (boxW, boxH, measured)
    end

  fun buildLegend (theme : PlotTheme.t, origin : G2.point, boxW : real, boxH : real,
                   measured : (legend_entry * FontLayout.paragraph) list) : Draw.node =
    if List.null measured then Draw.Empty
    else
      let
        val bg = Color.withAlpha 0.90 (#panelBackground theme)
        val border = Color.withAlpha 0.30 (#foreground theme)
        val fg = #foreground theme
        val cardBox = {minX = #x origin, minY = #y origin, maxX = #x origin + boxW, maxY = #y origin + boxH}
        val card = Draw.FillAndStroke {
          contours = P.roundedRect (cardBox, 3.0, 3.0),
          rule = Draw.NonZero,
          fill = Draw.Solid bg,
          style = strokeStyle (0.65, []),
          stroke = Draw.Solid border
        }
        val swatchW = 18.0
        val gapW = 6.0
        val padX = 7.0
        val padY = 6.0
        val rowGap = 3.5

        fun buildRows ([], _, acc) = List.rev acc
          | buildRows ((e, para) :: rest, curY, acc) =
              let
                val rowH = Real.max (#legendSizePt theme * 1.15, #heightPt para)
                val cy = curY + 0.5 * rowH
                val sx0 = #x origin + padX
                val sx1 = sx0 + swatchW
                val swatch =
                  if #isPatch e then
                    Draw.FillAndStroke {
                      contours = P.rect {minX = sx0 + 2.0, minY = cy - 4.0, maxX = sx1 - 2.0, maxY = cy + 4.0},
                      rule = Draw.NonZero,
                      fill = Draw.Solid (Color.withAlpha 0.80 (#color e)),
                      style = strokeStyle (0.6, []),
                      stroke = Draw.Solid (#color e)
                    }
                  else
                    Draw.Group [
                      lineSegNode (G2.pt (sx0, cy), G2.pt (sx1, cy), #color e, 1.6, #dash e),
                      if #markerCode e <> 6 then
                        markerNode (#markerCode e, G2.pt (0.5 * (sx0 + sx1), cy), 2.8, #color e, bg, 0.5)
                      else Draw.Empty
                    ]
                val lbl = textNode (G2.pt (sx1 + gapW, curY + 0.5 * (rowH - #heightPt para)), para, fg)
                (* Invisible hit box spanning full legend row for easy picking *)
                val hitBox = Draw.Fill {
                  contours = P.rect {minX = sx0, minY = curY, maxX = #x origin + boxW - padX, maxY = curY + rowH},
                  rule = Draw.NonZero,
                  paint = Draw.Solid Color.transparent
                }
                val itemNode = Draw.Tagged {
                  id = #tagId e,
                  role = "legend",
                  child = Draw.Group [hitBox, swatch, lbl]
                }
              in
                buildRows (rest, curY + rowH + rowGap, itemNode :: acc)
              end
      in
        Draw.Group (card :: buildRows (measured, #y origin + padY, []))
      end
end
