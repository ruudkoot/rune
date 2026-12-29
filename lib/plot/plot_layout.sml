(* Two-pass constraint-solved 2D plot layout, LaTeX mixed-math text helpers,
   markers, arrows, spines, gridlines, ticks, legends, and Oklab colorbars
   delegating onto VizLegend, VizScale, and VizTheme
   (docs/plans/lib/plot.md, M12-M14, D3, D8; graphviz.md M10). *)

structure PlotLayout =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  val maxTextBytes : int = 4096

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun hypot2 (dx : real, dy : real) : real =
    if not (Real.isFinite dx) orelse not (Real.isFinite dy) then 0.0 / 0.0
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val hi = Real.max (ax, ay)
        val lo = Real.min (ax, ay)
      in
        if Real.== (hi, 0.0) then 0.0
        else
          let val r = lo / hi
          in hi * Math.sqrt (1.0 + r * r) end
      end

  (* Truncate overly long user strings on a UTF-8 codepoint boundary to cap text layout work. *)
  fun capText (s : string) : string =
    let val n = String.size s
    in
      if n <= maxTextBytes then s
      else
        let
          fun back i =
            if i <= 0 then 0
            else
              let val b = Char.ord (String.sub (s, i))
              in
                if b >= 128 andalso b < 192 then back (i - 1) else i
              end
          val cut = back maxTextBytes
        in
          String.substring (s, 0, cut)
        end
    end

  (* Layout prose or inline `$...$` LaTeX math via shared `VizText.layoutText`. *)
  fun layoutText (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                  maxWidthPt : real option, align : FontLayout.align,
                  rawText : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = #base theme,
      sizePt = sizePt,
      maxWidthPt = maxWidthPt,
      align = align,
      tabularNums = true
    } (capText rawText)

  fun textNode (origin : G2.point, para : FontLayout.paragraph, col : Color.t) : Draw.node =
    if not (G2.isFinitePoint origin) then Draw.Empty
    else
      Draw.Paragraph {
        origin = origin,
        paragraph = para,
        paint = Draw.Solid col
      }

  (* Centered horizontal text at (cx, topY). *)
  fun centeredTextAtTop (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                         cx : real, topY : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 orelse not (Real.isFinite cx) orelse not (Real.isFinite topY) then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignCenter, text)
      in textNode (G2.pt (cx - 0.5 * #widthPt p, topY), p, col) end

  (* Right-aligned text with vertical midpoint at cy and right edge at rx. *)
  fun rightAlignedTextMid (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                           rx : real, cy : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 orelse not (Real.isFinite rx) orelse not (Real.isFinite cy) then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignRight, text)
      in textNode (G2.pt (rx - #widthPt p, cy - 0.5 * #heightPt p), p, col) end

  (* Left-aligned text with vertical midpoint at cy and left edge at lx. *)
  fun leftAlignedTextMid (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                          lx : real, cy : real, col : Color.t, text : string) : Draw.node =
    if String.size text = 0 orelse not (Real.isFinite lx) orelse not (Real.isFinite cy) then Draw.Empty
    else
      let val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignLeft, text)
      in textNode (G2.pt (lx, cy - 0.5 * #heightPt p), p, col) end

  (* Centered text rotated by angleDeg around (cx, cy). *)
  fun rotatedCenteredText (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                           cx : real, cy : real, angleDeg : real,
                           col : Color.t, text : string) : Draw.node =
    if String.size text = 0
       orelse not (Real.isFinite cx) orelse not (Real.isFinite cy)
       orelse not (Real.isFinite angleDeg) then Draw.Empty
    else
      let
        val p = layoutText (book, theme, sizePt, NONE, FontLayout.AlignCenter, text)
        val n = textNode (G2.pt (~0.5 * #widthPt p, ~0.5 * #heightPt p), p, col)
        val m = G2.mul (G2.translate (cx, cy), G2.rotateDeg angleDeg)
      in
        Draw.Transform (m, n)
      end

  fun sanitizeDash (dash : real list) : real list =
    let
      fun collect (_, [], acc, sum) =
            if sum > 0.0 then List.rev acc else []
        | collect (0, _, acc, sum) =
            if sum > 0.0 then List.rev acc else []
        | collect (k, x :: xs, acc, sum) =
            if Real.isFinite x andalso x >= 0.0 then
              let val v = Real.min (1000.0, x)
              in collect (k - 1, xs, v :: acc, sum + v) end
            else collect (k, xs, acc, sum)
    in
      collect (64, dash, [], 0.0)
    end

  fun strokeStyle (w : real, dash : real list) : DrawPath.stroke_style =
    let
      val safeW =
        if Real.isFinite w then Real.max (0.1, Real.min (200.0, w))
        else 1.0
    in
      {
        widthPt = safeW,
        cap = DrawPath.CapRound,
        join = DrawPath.JoinRound,
        dash = sanitizeDash dash,
        dashOffset = 0.0
      }
    end

  fun lineSegNode (p0 : G2.point, p1 : G2.point, col : Color.t, widthPt : real,
                   dash : real list) : Draw.node =
    if not (G2.isFinitePoint p0) orelse not (G2.isFinitePoint p1) then Draw.Empty
    else
      Draw.Stroke {
        contours = [[G2.SegLine (p0, p1)]],
        style = strokeStyle (widthPt, dash),
        paint = Draw.Solid col
      }

  (* 2D arrow from p0 to p1 with triangular head of size headPt. *)
  fun arrowNode (p0 : G2.point, p1 : G2.point, col : Color.t,
                 widthPt : real, headPt : real) : Draw.node =
    if not (G2.isFinitePoint p0) orelse not (G2.isFinitePoint p1)
       orelse not (Real.isFinite headPt) orelse headPt <= 0.0 then Draw.Empty
    else
      let
        val dx = #x p1 - #x p0
        val dy = #y p1 - #y p0
        val len = hypot2 (dx, dy)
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
    if not (G2.isFinitePoint pt) orelse not (Real.isFinite dx) orelse not (Real.isFinite dy)
       orelse not (Real.isFinite headPt) orelse headPt <= 0.0 then Draw.Empty
    else
      let
        val maxAbs = Real.max (Real.abs dx, Real.abs dy)
      in
        if not (Real.isFinite maxAbs) orelse Real.== (maxAbs, 0.0) then Draw.Empty
        else
          let
            val sx = dx / maxAbs
            val sy = dy / maxAbs
            val sLen = Math.sqrt (sx * sx + sy * sy)
            val ux = sx / sLen
            val uy = sy / sLen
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

  fun shapeOfCode (kindCode : int) : VizLegend.marker_shape =
    case kindCode of
      0 => VizLegend.MarkerCircle
    | 1 => VizLegend.MarkerSquare
    | 2 => VizLegend.MarkerTriangle
    | 3 => VizLegend.MarkerDiamond
    | 4 => VizLegend.MarkerPlus
    | 5 => VizLegend.MarkerCross
    | _ => VizLegend.MarkerNone

  (* Marker drawing indexed by integer tag:
     0=Circle, 1=Square, 2=Triangle, 3=Diamond, 4=Plus, 5=Cross, 6=None *)
  fun markerNode (kindCode : int, pt : G2.point, r0 : real,
                  fillCol : Color.t, strokeCol : Color.t, strokeW : real) : Draw.node =
    if not (G2.isFinitePoint pt) then Draw.Empty
    else
      let
        val safeR = if Real.isFinite r0 then Real.max (0.0, Real.min (200.0, r0)) else 3.0
        val safeW = if Real.isFinite strokeW then Real.max (0.0, Real.min (50.0, strokeW)) else 0.5
      in
        VizLegend.markerNode (shapeOfCode kindCode, pt, safeR, fillCol, strokeCol, safeW)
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
      val cs =
        case #divergingPivot spec of
          SOME piv => VizScale.Diverging {cmap = #cmap spec, pivot = piv}
        | NONE => VizScale.Sequential (#cmap spec)
    in
      VizLegend.buildColorbar {
        book = book,
        theme = #base theme,
        rect = barBox,
        fontSizePt = #tickLabelSizePt theme,
        spec = {
          colorScale = cs,
          minVal = #zMin spec,
          maxVal = #zMax spec,
          label = NONE,
          orientation = VizLegend.Vertical
        }
      }
    end

  (* ---- Legend Measurement and Rendering (delegating onto VizLegend) ---- *)

  type legend_entry = {
    label : string,
    color : Color.t,
    dash : real list,
    isPatch : bool,
    markerCode : int,
    tagId : int
  }

  fun toVizEntry (e : legend_entry) : VizLegend.entry = {
    label = #label e,
    color = #color e,
    dash = #dash e,
    isPatch = #isPatch e,
    marker = shapeOfCode (#markerCode e),
    tagId = #tagId e
  }

  fun vizThemeForLegend (theme : PlotTheme.t) : VizTheme.t =
    let val b = #base theme
    in
      {
        name = #name b,
        background = #background b,
        surface = #panelBackground theme,
        foreground = #foreground b,
        mutedForeground = #mutedForeground b,
        borderColor = #borderColor b,
        typeface = #typeface b,
        titleSizePt = #titleSizePt b,
        subtitleSizePt = #subtitleSizePt b,
        labelSizePt = #labelSizePt b,
        smallSizePt = #smallSizePt b,
        palette = #palette b,
        colormap = #colormap b,
        divergingColormap = #divergingColormap b
      }
    end

  fun measureLegend (book : FontBook.t, theme : PlotTheme.t,
                     entries : legend_entry list) : real * real * VizLegend.measured =
    let
      val m = VizLegend.measure {
        book = book,
        theme = vizThemeForLegend theme,
        fontSizePt = #legendSizePt theme,
        entries = List.map toVizEntry entries
      }
    in
      (#widthPt m, #heightPt m, m)
    end

  fun buildLegend (theme : PlotTheme.t, origin : G2.point, _ : real, _ : real,
                   measured : VizLegend.measured) : Draw.node =
    VizLegend.build {
      theme = vizThemeForLegend theme,
      origin = origin,
      fontSizePt = #legendSizePt theme,
      measured = measured
    }
end
