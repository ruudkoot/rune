(* Shared discrete swatch/shape/line legends, continuous Oklab colorbars,
   and nested bubble/node-size legends (docs/plans/lib/graphviz.md, M10). *)

(* Implements: VIZ_LEGEND *)
structure VizLegend :> VIZ_LEGEND =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  datatype marker_shape =
      MarkerCircle
    | MarkerSquare
    | MarkerTriangle
    | MarkerDiamond
    | MarkerPlus
    | MarkerCross
    | MarkerNone

  type entry = {
    label : string,
    color : Color.t,
    dash : real list,
    isPatch : bool,
    marker : marker_shape,
    tagId : int
  }

  type measured = {
    widthPt : real,
    heightPt : real,
    items : (entry * FontLayout.paragraph) list
  }

  datatype orientation =
      Vertical
    | Horizontal

  type colorbar_spec = {
    colorScale : VizScale.color_scale,
    minVal : real,
    maxVal : real,
    label : string option,
    orientation : orientation
  }

  type size_legend_spec = {
    sizeScale : VizScale.size_scale,
    domain : real * real,
    radiusRangePt : real * real,
    values : real list,
    title : string option,
    fillColor : Color.t,
    strokeColor : Color.t
  }

  type binned_legend_spec = {
    breaks : real vector,
    colors : Color.t vector,
    title : string option,
    noDataColor : Color.t option,
    noDataLabel : string option,
    precision : int option
  }

  val maxLabelBytes : int = 512

  fun clampStr (s : string) : string =
    if String.size s <= maxLabelBytes then s
    else String.substring (s, 0, maxLabelBytes)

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

  fun layoutText (book : FontBook.t, theme : VizTheme.t, sizePt : real,
                  align : FontLayout.align, rawText : string) : FontLayout.paragraph =
    let
      val text = clampStr rawText
      val sz = Real.max (4.0, Real.min (96.0, if Real.isFinite sizePt then sizePt else 9.0))
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface theme,
        sizePt = sz,
        maxWidthPt = NONE,
        lineHeightFactor = 1.18,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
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

  fun markerNode (shape : marker_shape, pt : G2.point, r0 : real,
                  fillCol : Color.t, strokeCol : Color.t, strokeW : real) : Draw.node =
    let
      val r = Real.max (0.5, Real.min (40.0, r0))
      val cx = #x pt
      val cy = #y pt
    in
      if not (Real.isFinite cx) orelse not (Real.isFinite cy) then Draw.Empty
      else
        case shape of
          MarkerNone => Draw.Empty
        | MarkerCircle =>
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
        | MarkerSquare =>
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
        | MarkerTriangle =>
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
        | MarkerDiamond =>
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
        | MarkerPlus =>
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
        | MarkerCross =>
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
    end

  fun measure {book, theme, fontSizePt, entries} : measured =
    let
      val fsz = Real.max (4.0, Real.min (96.0, if Real.isFinite fontSizePt then fontSizePt else #smallSizePt theme))
      val items = List.map (fn e =>
        (e, layoutText (book, theme, fsz, FontLayout.AlignLeft, #label e))) entries
      val swatchW = 18.0
      val gapW = 6.0
      val padX = 7.0
      val padY = 6.0
      val rowGap = 3.5
      val (maxTextW, totalH) =
        List.foldl (fn ((_, p), (mw, th)) =>
          (Real.max (mw, #widthPt p), th + Real.max (fsz * 1.15, #heightPt p) + rowGap))
          (0.0, padY * 2.0 - rowGap) items
      val boxW = if List.null entries then 0.0 else padX * 2.0 + swatchW + gapW + maxTextW
      val boxH = if List.null entries then 0.0 else Real.max (16.0, totalH)
    in
      {widthPt = boxW, heightPt = boxH, items = items}
    end

  fun build {theme : VizTheme.t, origin : G2.point, fontSizePt : real, measured : measured} : Draw.node =
    if List.null (#items measured) then Draw.Empty
    else
      let
        val fsz = Real.max (4.0, Real.min (96.0, if Real.isFinite fontSizePt then fontSizePt else #smallSizePt theme))
        val boxW = #widthPt measured
        val boxH = #heightPt measured
        val bg = Color.withAlpha 0.90 (#surface theme)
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
                val rowH = Real.max (fsz * 1.15, #heightPt para)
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
                      if #marker e <> MarkerNone then
                        markerNode (#marker e, G2.pt (0.5 * (sx0 + sx1), cy), 2.8, #color e, bg, 0.5)
                      else Draw.Empty
                    ]
                val lbl = textNode (G2.pt (sx1 + gapW, curY + 0.5 * (rowH - #heightPt para)), para, fg)
                val hitBox = Draw.Fill {
                  contours = P.rect {minX = sx0, minY = curY, maxX = #x origin + boxW - padX, maxY = curY + rowH},
                  rule = Draw.NonZero,
                  paint = Draw.Solid Color.transparent
                }
                val content = Draw.Group [hitBox, swatch, lbl]
                val itemNode =
                  if #tagId e >= 0 then
                    Draw.Tagged {id = #tagId e, role = "legend", child = content}
                  else content
              in
                buildRows (rest, curY + rowH + rowGap, itemNode :: acc)
              end
      in
        Draw.Group (card :: buildRows (#items measured, #y origin + padY, []))
      end

  fun buildColorbar {book : FontBook.t, theme : VizTheme.t, rect : G2.box,
                     fontSizePt : real, spec : colorbar_spec} : Draw.node =
    let
      val zMin = if Real.isFinite (#minVal spec) then #minVal spec else 0.0
      val zMax0 = if Real.isFinite (#maxVal spec) then #maxVal spec else 1.0
      val zMax = if zMax0 > zMin then zMax0 else zMin + 1.0
      val fg = #foreground theme
      val fsz = Real.max (4.0, Real.min (96.0, if Real.isFinite fontSizePt then fontSizePt else #smallSizePt theme))
      val cs = #colorScale spec
      val nStops = 11
      val span = Real.max (1.0e~15, zMax - zMin)
    in
      case #orientation spec of
        Vertical =>
          let
            val stops = List.tabulate (nStops, fn i =>
              let
                val t = Real.fromInt i / Real.fromInt (nStops - 1)
                val z = zMax - t * (zMax - zMin)
              in
                {offset = t, color = VizScale.sampleColor (cs, (zMin, zMax)) z}
              end)
            val grad = Draw.LinearGradient {
              p0 = G2.pt (#minX rect, #minY rect),
              p1 = G2.pt (#minX rect, #maxY rect),
              space = ColorPalette.InterpOklab,
              stops = stops
            }
            val barNode = Draw.FillAndStroke {
              contours = P.rect rect,
              rule = Draw.NonZero,
              fill = grad,
              style = strokeStyle (0.65, []),
              stroke = Draw.Solid fg
            }
            val barH = Real.max (8.0, #maxY rect - #minY rect)
            val tks = List.filter #major (VizScale.ticks {
              scale = VizScale.Linear,
              minVal = zMin,
              maxVal = zMax,
              targetCount = 5,
              availablePt = barH,
              labelSizePt = fsz
            })
            val tickNodes = List.concat (List.map (fn tk =>
              let val frac = (#value tk - zMin) / span
              in
                if frac < ~0.001 orelse frac > 1.001 then []
                else
                  let
                    val py = #maxY rect - frac * barH
                    val para = layoutText (book, theme, fsz, FontLayout.AlignLeft, #label tk)
                  in
                    [
                      lineSegNode (G2.pt (#maxX rect, py), G2.pt (#maxX rect + 3.0, py), fg, 0.65, []),
                      textNode (G2.pt (#maxX rect + 5.0, py - 0.5 * #heightPt para), para, fg)
                    ]
                  end
              end) tks)
            val lblNode =
              case #label spec of
                NONE => Draw.Empty
              | SOME txt =>
                  if String.size txt = 0 then Draw.Empty
                  else
                    let val p = layoutText (book, theme, fsz * 1.05, FontLayout.AlignCenter, txt)
                    in textNode (G2.pt (0.5 * (#minX rect + #maxX rect - #widthPt p), #minY rect - #heightPt p - 4.0), p, fg) end
          in
            Draw.Group (barNode :: lblNode :: tickNodes)
          end
      | Horizontal =>
          let
            val stops = List.tabulate (nStops, fn i =>
              let
                val t = Real.fromInt i / Real.fromInt (nStops - 1)
                val z = zMin + t * (zMax - zMin)
              in
                {offset = t, color = VizScale.sampleColor (cs, (zMin, zMax)) z}
              end)
            val grad = Draw.LinearGradient {
              p0 = G2.pt (#minX rect, #minY rect),
              p1 = G2.pt (#maxX rect, #minY rect),
              space = ColorPalette.InterpOklab,
              stops = stops
            }
            val barNode = Draw.FillAndStroke {
              contours = P.rect rect,
              rule = Draw.NonZero,
              fill = grad,
              style = strokeStyle (0.65, []),
              stroke = Draw.Solid fg
            }
            val barW = Real.max (8.0, #maxX rect - #minX rect)
            val tks = List.filter #major (VizScale.ticks {
              scale = VizScale.Linear,
              minVal = zMin,
              maxVal = zMax,
              targetCount = 5,
              availablePt = barW,
              labelSizePt = fsz
            })
            val tickNodes = List.concat (List.map (fn tk =>
              let val frac = (#value tk - zMin) / span
              in
                if frac < ~0.001 orelse frac > 1.001 then []
                else
                  let
                    val px = #minX rect + frac * barW
                    val para = layoutText (book, theme, fsz, FontLayout.AlignCenter, #label tk)
                  in
                    [
                      lineSegNode (G2.pt (px, #maxY rect), G2.pt (px, #maxY rect + 3.0), fg, 0.65, []),
                      textNode (G2.pt (px - 0.5 * #widthPt para, #maxY rect + 4.5), para, fg)
                    ]
                  end
              end) tks)
            val lblNode =
              case #label spec of
                NONE => Draw.Empty
              | SOME txt =>
                  if String.size txt = 0 then Draw.Empty
                  else
                    let val p = layoutText (book, theme, fsz * 1.05, FontLayout.AlignCenter, txt)
                    in textNode (G2.pt (0.5 * (#minX rect + #maxX rect - #widthPt p), #minY rect - #heightPt p - 4.0), p, fg) end
          in
            Draw.Group (barNode :: lblNode :: tickNodes)
          end
    end

  fun fmtValue (v : real) : string =
    if not (Real.isFinite v) then "0"
    else
      let
        val av = Real.abs v
        val s0 =
          if Real.abs (v - Real.fromInt (Real.round v)) < 1.0e~9 andalso av < 1.0e7 then
            Int.toString (Real.round v)
          else if av >= 100.0 then Real.fmt (StringCvt.FIX (SOME 0)) v
          else if av >= 1.0 then Real.fmt (StringCvt.FIX (SOME 1)) v
          else Real.fmt (StringCvt.FIX (SOME 2)) v
      in
        String.translate (fn #"~" => "-" | c => String.str c) s0
      end

  fun buildSizeLegend {book : FontBook.t, theme : VizTheme.t, origin : G2.point,
                       fontSizePt : real, spec : size_legend_spec}
                      : {node : Draw.node, widthPt : real, heightPt : real} =
    let
      val fsz = Real.max (4.0, Real.min (96.0, if Real.isFinite fontSizePt then fontSizePt else #smallSizePt theme))
      val fg = #foreground theme
      val bg = Color.withAlpha 0.90 (#surface theme)
      val border = Color.withAlpha 0.30 fg
      val vals0 = List.filter Real.isFinite (#values spec)
      val valsSorted = ListSort.sort Real.compare vals0
    in
      if List.null valsSorted then
        {node = Draw.Empty, widthPt = 0.0, heightPt = 0.0}
      else
        let
          val items = List.map (fn v =>
            let
              val r = Real.max (1.5, Real.min (48.0, VizScale.sampleSize (#sizeScale spec, #domain spec, #radiusRangePt spec) v))
              val p = layoutText (book, theme, fsz, FontLayout.AlignLeft, fmtValue v)
            in (v, r, p) end) valsSorted
          val maxR = List.foldl (fn ((_, r, _), m) => Real.max (m, r)) 2.0 items
          val maxLblW = List.foldl (fn ((_, _, p), m) => Real.max (m, #widthPt p)) 8.0 items
          val titleParaOpt =
            case #title spec of
              NONE => NONE
            | SOME t => if String.size t = 0 then NONE else SOME (layoutText (book, theme, fsz * 1.05, FontLayout.AlignLeft, t))
          val titleH = case titleParaOpt of NONE => 0.0 | SOME tp => #heightPt tp + 5.0
          val titleW = case titleParaOpt of NONE => 0.0 | SOME tp => #widthPt tp
          val padX = 8.0
          val padY = 7.0
          val leaderGap = 8.0
          val minW = padX * 2.0 + maxR * 2.0 + leaderGap + maxLblW
          val boxW = Real.max (minW, padX * 2.0 + titleW)
          val nestH = Real.max (maxR * 2.0, Real.fromInt (List.length items) * (fsz * 1.25))
          val boxH = padY * 2.0 + titleH + nestH
          val ox = #x origin
          val oy = #y origin
          val cx = ox + padX + maxR
          val botY = oy + padY + titleH + nestH

          val card = Draw.FillAndStroke {
            contours = P.roundedRect ({minX = ox, minY = oy, maxX = ox + boxW, maxY = oy + boxH}, 3.0, 3.0),
            rule = Draw.NonZero,
            fill = Draw.Solid bg,
            style = strokeStyle (0.65, []),
            stroke = Draw.Solid border
          }
          val titleN =
            case titleParaOpt of
              NONE => Draw.Empty
            | SOME tp => textNode (G2.pt (ox + padX, oy + padY), tp, fg)

          (* Draw largest circle first so smaller nested circles remain unobstructed *)
          val itemsDesc = List.rev items
          val leaderEndX = ox + padX + maxR * 2.0 + leaderGap
          val circleAndLeaderNodes = List.concat (List.map (fn (_, r, p) =>
            let
              val cy = botY - r
              val topY = botY - 2.0 * r
              val circ = Draw.FillAndStroke {
                contours = P.circle (G2.pt (cx, cy), r),
                rule = Draw.NonZero,
                fill = Draw.Solid (#fillColor spec),
                style = strokeStyle (0.85, []),
                stroke = Draw.Solid (#strokeColor spec)
              }
              val tick = lineSegNode (G2.pt (cx, topY), G2.pt (leaderEndX - 2.0, topY),
                Color.withAlpha 0.65 fg, 0.6, [2.0, 2.0])
              val lbl = textNode (G2.pt (leaderEndX, topY - 0.5 * #heightPt p), p, fg)
            in
              [circ, tick, lbl]
            end) itemsDesc)
        in
          {
            node = Draw.Group (card :: titleN :: circleAndLeaderNodes),
            widthPt = boxW,
            heightPt = boxH
          }
        end
    end

  fun fmtBound (precOpt : int option, v : real) : string =
    if not (Real.isFinite v) then "NaN"
    else
      let
        val v0 = if Real.abs v < 1.0e~12 then 0.0 else v
      in
        case precOpt of
          SOME p =>
            let
              val pc = Int.max (0, Int.min (10, p))
              val s = String.translate (fn #"~" => "-" | c => String.str c)
                        (Real.fmt (StringCvt.FIX (SOME pc)) v0)
            in
              if s = "-0" then "0" else s
            end
        | NONE => fmtValue v0
      end

  fun buildBinnedLegend {book : FontBook.t, theme : VizTheme.t, origin : G2.point,
                         fontSizePt : real, spec : binned_legend_spec}
                        : {node : Draw.node, widthPt : real, heightPt : real} =
    let
      val fsz = Real.max (4.0, Real.min (96.0, if Real.isFinite fontSizePt then fontSizePt else #smallSizePt theme))
      val fg = #foreground theme
      val bg = Color.withAlpha 0.90 (#surface theme)
      val border = Color.withAlpha 0.30 fg
      val breaks = #breaks spec
      val colors = #colors spec
      val nColors = Vector.length colors
      val nBreaks = Vector.length breaks
      val nBins =
        if nColors > 0 andalso nBreaks >= 2 then Int.min (nColors, nBreaks - 1)
        else 0
      val binItems =
        List.tabulate (nBins, fn i =>
          let
            val lo = Vector.sub (breaks, i)
            val hi = Vector.sub (breaks, i + 1)
            val col = Vector.sub (colors, i)
            val closeChar = if i = nBins - 1 then "]" else ")"
            val lbl = "[" ^ fmtBound (#precision spec, lo) ^ ", "
                      ^ fmtBound (#precision spec, hi) ^ closeChar
            val para = layoutText (book, theme, fsz, FontLayout.AlignLeft, lbl)
          in
            (col, para)
          end)
      val ndItems =
        case #noDataColor spec of
          NONE => []
        | SOME ndCol =>
            let
              val ndLbl =
                case #noDataLabel spec of
                  SOME s => if String.size s = 0 then "No Data" else s
                | NONE => "No Data"
            in
              [(ndCol, layoutText (book, theme, fsz, FontLayout.AlignLeft, ndLbl))]
            end
      val rows = binItems @ ndItems
    in
      if List.null rows then
        {node = Draw.Empty, widthPt = 0.0, heightPt = 0.0}
      else
        let
          val titleParaOpt =
            case #title spec of
              NONE => NONE
            | SOME t => if String.size t = 0 then NONE
                      else SOME (layoutText (book, theme, fsz * 1.05, FontLayout.AlignLeft, t))
          val titleH = case titleParaOpt of NONE => 0.0 | SOME tp => #heightPt tp + 5.0
          val titleW = case titleParaOpt of NONE => 0.0 | SOME tp => #widthPt tp
          val swatchW = 16.0
          val swatchH = Real.max (8.0, Real.min (12.0, fsz * 1.05))
          val gapW = 6.0
          val padX = 8.0
          val padY = 7.0
          val rowGap = 3.5
          val (maxLblW, rowsH) =
            List.foldl (fn ((_, p), (mw, th)) =>
              (Real.max (mw, #widthPt p), th + Real.max (swatchH, #heightPt p) + rowGap))
              (0.0, ~rowGap) rows
          val contentW = Real.max (swatchW + gapW + maxLblW, titleW)
          val boxW = padX * 2.0 + contentW
          val boxH = padY * 2.0 + titleH + Real.max (swatchH, rowsH)
          val ox = #x origin
          val oy = #y origin

          val card = Draw.FillAndStroke {
            contours = P.roundedRect ({minX = ox, minY = oy, maxX = ox + boxW, maxY = oy + boxH}, 3.0, 3.0),
            rule = Draw.NonZero,
            fill = Draw.Solid bg,
            style = strokeStyle (0.65, []),
            stroke = Draw.Solid border
          }
          val titleN =
            case titleParaOpt of
              NONE => Draw.Empty
            | SOME tp => textNode (G2.pt (ox + padX, oy + padY), tp, fg)

          fun buildRows ([], _, acc) = List.rev acc
            | buildRows ((col, para) :: rest, curY, acc) =
                let
                  val rowH = Real.max (swatchH, #heightPt para)
                  val sy = curY + 0.5 * (rowH - swatchH)
                  val sx = ox + padX
                  val swatch = Draw.FillAndStroke {
                    contours = P.rect {minX = sx, minY = sy, maxX = sx + swatchW, maxY = sy + swatchH},
                    rule = Draw.NonZero,
                    fill = Draw.Solid col,
                    style = strokeStyle (0.6, []),
                    stroke = Draw.Solid (Color.withAlpha 0.55 fg)
                  }
                  val lbl = textNode (G2.pt (sx + swatchW + gapW, curY + 0.5 * (rowH - #heightPt para)), para, fg)
                in
                  buildRows (rest, curY + rowH + rowGap, swatch :: lbl :: acc)
                end
        in
          {
            node = Draw.Group (card :: titleN :: buildRows (rows, oy + padY + titleH, [])),
            widthPt = boxW,
            heightPt = boxH
          }
        end
    end
end
