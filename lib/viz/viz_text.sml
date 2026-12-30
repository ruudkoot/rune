(* Shared visualization text layout, anchored drawing, legend positions,
   halos, and raster export options (docs/plans/lib/lib-refactor4.md, D11, M7).

   Implements: VIZ_TEXT *)
structure VizText :> VIZ_TEXT =
struct
  structure G2 = Geom2d

  datatype legend_pos =
      LegendAuto
    | LegendNone
    | LegendTopRight
    | LegendTopLeft
    | LegendBottomRight
    | LegendBottomLeft
    | LegendOutsideRight
    | LegendOutsideBottom

  type image_options = {
    dpi : real,
    supersample : int
  }

  val defaultImageOptions : image_options = {
    dpi = 144.0,
    supersample = 1
  }

  fun sanitizeSize (theme : VizTheme.t, sizePt : real) : real =
    let
      val fallback =
        if Real.isFinite (#labelSizePt theme) andalso #labelSizePt theme > 0.0 then
          #labelSizePt theme
        else 10.0
      val raw = if Real.isFinite sizePt andalso sizePt > 0.0 then sizePt else fallback
    in
      Real.max (4.0, Real.min (96.0, raw))
    end

  fun layoutText {book : FontBook.t,
                  theme : VizTheme.t,
                  sizePt : real,
                  maxWidthPt : real option,
                  align : FontLayout.align,
                  tabularNums : bool} (text : string) : FontLayout.paragraph =
    let
      val sz = sanitizeSize (theme, sizePt)
      val (maxW, wrapMode) =
        case maxWidthPt of
          SOME mw =>
            if Real.isFinite mw andalso mw > 0.0 then (SOME mw, FontLayout.KnuthPlassOptimal)
            else (NONE, FontLayout.NoWrap)
        | NONE => (NONE, FontLayout.NoWrap)
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface theme,
        sizePt = sz,
        maxWidthPt = maxW,
        lineHeightFactor = 1.2,
        baseDir = FontBidi.DirLtr,
        wrap = wrapMode,
        align = align,
        tabularNums = tabularNums
      }
    in
      FontLayout.layoutMixedMath opts text
      handle _ =>
        (FontLayout.layoutParagraph opts text
         handle _ => {lines = [], widthPt = 0.0, heightPt = sz, firstBaselineYPt = sz * 0.8})
    end

  fun drawText {book : FontBook.t,
                theme : VizTheme.t,
                sizePt : real,
                color : Color.t,
                origin : G2.point,
                anchorX : real,
                anchorY : real,
                maxWidthPt : real option,
                align : FontLayout.align,
                tabularNums : bool} (text : string) : Draw.node =
    if String.size text = 0 orelse not (G2.isFinitePoint origin) then Draw.Empty
    else
      let
        val para = layoutText {
          book = book,
          theme = theme,
          sizePt = sizePt,
          maxWidthPt = maxWidthPt,
          align = align,
          tabularNums = tabularNums
        } text
        val w = if Real.isFinite (#widthPt para) then #widthPt para else 0.0
        val h = if Real.isFinite (#heightPt para) then #heightPt para else 0.0
        val ax = if Real.isFinite anchorX then anchorX else 0.0
        val ay = if Real.isFinite anchorY then anchorY else 0.0
        val pos = G2.pt (#x origin - ax * w, #y origin - ay * h)
      in
        if not (G2.isFinitePoint pos) then Draw.Empty
        else
          Draw.Paragraph {
            origin = pos,
            paragraph = para,
            paint = Draw.Solid color
          }
      end

  fun haloNode {haloColor : Color.t, haloWidthPt : real, node : Draw.node} : Draw.node =
    let
      val safeW =
        if Real.isFinite haloWidthPt then Real.min (1000.0, haloWidthPt)
        else haloWidthPt
    in
      Draw.labelHalo {haloColor = haloColor, haloWidthPt = safeW, node = node}
    end
end
