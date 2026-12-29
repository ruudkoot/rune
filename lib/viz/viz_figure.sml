(* Heterogeneous multi-panel figure layout composing any renderable panels
   into grids, rows, columns, insets, and titled compositions
   (docs/plans/lib/graphviz.md, M10). *)

(* Implements: VIZ_FIGURE *)
structure VizFigure :> VIZ_FIGURE =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  type panel_payload = exn

  type panel = {
    sizePt : real * real,
    render : FontBook.t -> {
      panelId : int,
      nextTag : int,
      overrideSizePt : (real * real) option
    } -> {
      scene : Draw.scene,
      nextTag : int,
      payload : panel_payload option
    }
  }

  datatype t =
      Single of panel
    | Grid of {rows : int, cols : int, gapPt : real, cells : t list}
    | Inset of {parent : t, overlay : panel, rectFrac : G2.box}
    | WithTitle of string * t
    | WithTheme of VizTheme.t * t

  type compiled_panel = {
    panelId : int,
    screenRectPt : G2.box,
    payload : panel_payload option
  }

  type compiled = {
    scene : Draw.scene,
    panels : compiled_panel vector
  }

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun makePanel cfg : panel = cfg

  fun sanitizeDim (v : real, fallback : real) : real =
    if Real.isFinite v andalso v > 0.0 then v else fallback

  fun remapForeignTags (n : Draw.node) : Draw.node =
    case n of
      Draw.Tagged {id, role, child} =>
        let
          val safeId =
            if id >= 0 then
              (case Int.maxInt of
                 SOME mx => if id >= mx then Option.getOpt (Int.minInt, ~2) else ~2 - id
               | NONE => ~2 - id)
            else if id = ~1 then ~2
            else id
        in
          Draw.Tagged {id = safeId, role = role, child = remapForeignTags child}
        end
    | Draw.Group ns => Draw.Group (List.map remapForeignTags ns)
    | Draw.Transform (m, c) => Draw.Transform (m, remapForeignTags c)
    | Draw.Clip {contours, rule, child} =>
        Draw.Clip {contours = contours, rule = rule, child = remapForeignTags child}
    | Draw.Mask {mode, mask, child} =>
        Draw.Mask {mode = mode, mask = remapForeignTags mask, child = remapForeignTags child}
    | Draw.Opacity (a, c) => Draw.Opacity (a, remapForeignTags c)
    | Draw.Blend (b, c) => Draw.Blend (b, remapForeignTags c)
    | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
        Draw.DropShadow {
          dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
          color = color, child = remapForeignTags child
        }
    | leaf => leaf

  fun fromScene (sc : Draw.scene) : panel =
    let
      val safeW = sanitizeDim (#widthPt sc, 1.0)
      val safeH = sanitizeDim (#heightPt sc, 1.0)
      val safeRoot = remapForeignTags (#root sc)
      val safeScene : Draw.scene = {
        widthPt = safeW,
        heightPt = safeH,
        background = #background sc,
        root = safeRoot
      }
    in
      {
        sizePt = (safeW, safeH),
        render = fn _ => fn {panelId = _, nextTag, overrideSizePt} =>
          case overrideSizePt of
            NONE => {scene = safeScene, nextTag = nextTag, payload = NONE}
          | SOME (w0, h0) =>
              let
                val w = sanitizeDim (w0, safeW)
                val h = sanitizeDim (h0, safeH)
                val sx = w / safeW
                val sy = h / safeH
                val scaledRoot =
                  if Real.abs (sx - 1.0) < 1.0e~6 andalso Real.abs (sy - 1.0) < 1.0e~6 then safeRoot
                  else Draw.Transform (G2.scale (sx, sy), safeRoot)
              in
                {
                  scene = {widthPt = w, heightPt = h, background = #background sc, root = scaledRoot},
                  nextTag = nextTag,
                  payload = NONE
                }
              end
      }
    end

  fun single (p : panel) : t = Single p

  fun grid {rows, cols, gapPt} (figs : t list) : t =
    let
      val r = Int.max (1, Int.min (16, rows))
      val c = Int.max (1, Int.min (16, cols))
      val g = if Real.isFinite gapPt andalso gapPt >= 0.0 then Real.min (200.0, gapPt) else 10.0
      fun take (0, _) = []
        | take (_, []) = []
        | take (k, x :: xs) = x :: take (k - 1, xs)
    in
      Grid {rows = r, cols = c, gapPt = g, cells = take (r * c, figs)}
    end

  fun row gapPt figs =
    grid {rows = 1, cols = Int.max (1, Int.min (16, List.length figs)), gapPt = gapPt} figs

  fun col gapPt figs =
    grid {rows = Int.max (1, Int.min (16, List.length figs)), cols = 1, gapPt = gapPt} figs

  fun inset {parent, overlay, rectFrac} : t =
    Inset {parent = parent, overlay = overlay, rectFrac = rectFrac}

  fun withTitle title fig : t = WithTitle (title, fig)

  fun withTheme th fig : t = WithTheme (th, fig)

  fun shiftBox (dx : real, dy : real, b : G2.box) : G2.box = {
    minX = #minX b + dx,
    minY = #minY b + dy,
    maxX = #maxX b + dx,
    maxY = #maxY b + dy
  }

  fun shiftPanel (dx : real, dy : real, cp : compiled_panel) : compiled_panel = {
    panelId = #panelId cp,
    screenRectPt = shiftBox (dx, dy, #screenRectPt cp),
    payload = #payload cp
  }

  fun layoutTitle (book : FontBook.t, theme : VizTheme.t, maxW : real, title : string) : FontLayout.paragraph =
    let
      val rawSz = sanitizeDim (#titleSizePt theme, 12.0)
      val sz = Real.max (6.0, Real.min (48.0, rawSz))
      val canWrap = Real.isFinite maxW andalso maxW > 24.0
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = #typeface theme,
        sizePt = sz,
        maxWidthPt = if canWrap then SOME maxW else NONE,
        lineHeightFactor = 1.18,
        baseDir = FontBidi.DirLtr,
        wrap = if canWrap then FontLayout.KnuthPlassOptimal else FontLayout.NoWrap,
        align = FontLayout.AlignCenter,
        tabularNums = true
      }
    in
      FontLayout.layoutMixedMath opts title
      handle _ =>
        (FontLayout.layoutParagraph opts title
         handle _ => {lines = [], widthPt = 0.0, heightPt = sz, firstBaselineYPt = sz * 0.8})
    end

  fun compileRec (book : FontBook.t, fig : t, themeOpt : VizTheme.t option,
                  nextPanelR : int ref, nextTagR : int ref,
                  overrideSizePt : (real * real) option)
                 : Draw.scene * compiled_panel list =
    case fig of
      Single panel =>
        let
          val pid = !nextPanelR
          val () = nextPanelR := pid + 1
          val res = (#render panel) book {
            panelId = pid,
            nextTag = !nextTagR,
            overrideSizePt = overrideSizePt
          }
          val () = nextTagR := #nextTag res
          val sc = #scene res
          val w = sanitizeDim (#widthPt sc, sanitizeDim (#1 (#sizePt panel), 120.0))
          val h = sanitizeDim (#heightPt sc, sanitizeDim (#2 (#sizePt panel), 90.0))
          val safeSc : Draw.scene = {
            widthPt = w,
            heightPt = h,
            background = #background sc,
            root = #root sc
          }
          val cp : compiled_panel = {
            panelId = pid,
            screenRectPt = {minX = 0.0, minY = 0.0, maxX = w, maxY = h},
            payload = #payload res
          }
        in
          (safeSc, [cp])
        end
    | Grid {rows, cols, gapPt, cells} =>
        let
          val rN = Int.max (1, Int.min (16, rows))
          val cN = Int.max (1, Int.min (16, cols))
          val cellOverride =
            case overrideSizePt of
              SOME (w, h) =>
                let
                  val minCellW = Real.min (60.0, Real.max (1.0, w / Real.fromInt cN))
                  val minCellH = Real.min (50.0, Real.max (1.0, h / Real.fromInt rN))
                in
                  SOME (Real.max (minCellW, (w - gapPt * Real.fromInt (cN - 1)) / Real.fromInt cN),
                        Real.max (minCellH, (h - gapPt * Real.fromInt (rN - 1)) / Real.fromInt rN))
                end
            | NONE => NONE
          val compiledCells = List.map (fn f =>
            compileRec (book, f, themeOpt, nextPanelR, nextTagR, cellOverride)) cells
          val cellArr = Array.fromList compiledCells
          val nCells = Array.length cellArr
          val colW = Array.array (cN, 0.0)
          val rowH = Array.array (rN, 0.0)
          fun measureIdx k =
            if k >= nCells then ()
            else
              let
                val r = k div cN
                val c = k mod cN
                val (sc, _) = Array.sub (cellArr, k)
                val cw = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 120.0
                val ch = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 90.0
              in
                if r < rN andalso c < cN then (
                  if cw > Array.sub (colW, c) then Array.update (colW, c, cw) else ();
                  if ch > Array.sub (rowH, r) then Array.update (rowH, r, ch) else ()
                ) else ();
                measureIdx (k + 1)
              end
          val () = measureIdx 0
          val () = Array.modify (fn w => if w <= 0.0 then 120.0 else w) colW
          val () = Array.modify (fn h => if h <= 0.0 then 90.0 else h) rowH

          val colX = Array.array (cN, 0.0)
          val rowY = Array.array (rN, 0.0)
          fun fillX (c, acc) =
            if c >= cN then acc
            else (Array.update (colX, c, acc); fillX (c + 1, acc + Array.sub (colW, c) + (if c + 1 < cN then gapPt else 0.0)))
          fun fillY (r, acc) =
            if r >= rN then acc
            else (Array.update (rowY, r, acc); fillY (r + 1, acc + Array.sub (rowH, r) + (if r + 1 < rN then gapPt else 0.0)))

          val totalW = fillX (0, 0.0)
          val totalH = fillY (0, 0.0)
          val bg =
            case themeOpt of
              SOME th => SOME (#background th)
            | NONE =>
                if nCells > 0 then #background (#1 (Array.sub (cellArr, 0)))
                else SOME Color.white

          val panelsAccR = ref ([] : compiled_panel list)
          fun placeCell (k, acc) =
            if k >= nCells then List.rev acc
            else
              let
                val r = k div cN
                val c = k mod cN
              in
                if r >= rN orelse c >= cN then List.rev acc
                else
                  let
                    val (sc, subPanels) = Array.sub (cellArr, k)
                    val ox = Array.sub (colX, c)
                    val oy = Array.sub (rowY, r)
                    val () = List.app (fn cp => panelsAccR := shiftPanel (ox, oy, cp) :: !panelsAccR) subPanels
                    val cw = sanitizeDim (#widthPt sc, Array.sub (colW, c))
                    val ch = sanitizeDim (#heightPt sc, Array.sub (rowH, r))
                    val cellBg =
                      case #background sc of
                        SOME col =>
                          Draw.Fill {
                            contours = P.rect {minX = 0.0, minY = 0.0, maxX = cw, maxY = ch},
                            rule = Draw.NonZero,
                            paint = Draw.Solid col
                          }
                      | NONE => Draw.Empty
                    val placed = Draw.translate (ox, oy) (Draw.Group [cellBg, #root sc])
                  in
                    placeCell (k + 1, placed :: acc)
                  end
              end
          val nodes = placeCell (0, [])
        in
          ({
             widthPt = totalW,
             heightPt = totalH,
             background = bg,
             root = Draw.Group nodes
           }, List.rev (!panelsAccR))
        end
    | Inset {parent, overlay, rectFrac} =>
        let
          val (scParent, pPanels) = compileRec (book, parent, themeOpt, nextPanelR, nextTagR, overrideSizePt)
          val pw = if Real.isFinite (#widthPt scParent) andalso #widthPt scParent > 0.0 then #widthPt scParent else 120.0
          val ph = if Real.isFinite (#heightPt scParent) andalso #heightPt scParent > 0.0 then #heightPt scParent else 90.0
          val fx0 = clamp01 (Real.min (#minX rectFrac, #maxX rectFrac))
          val fx1 = clamp01 (Real.max (#minX rectFrac, #maxX rectFrac))
          val fy0 = clamp01 (Real.min (#minY rectFrac, #maxY rectFrac))
          val fy1 = clamp01 (Real.max (#minY rectFrac, #maxY rectFrac))
          val minW = Real.min (32.0, pw)
          val minH = Real.min (24.0, ph)
          val iw = Real.min (pw, Real.max (minW, (fx1 - fx0) * pw))
          val ih = Real.min (ph, Real.max (minH, (fy1 - fy0) * ph))
          val ix = Real.max (0.0, Real.min (fx0 * pw, pw - iw))
          val iy = Real.max (0.0, Real.min (fy0 * ph, ph - ih))
          val pid = !nextPanelR
          val () = nextPanelR := pid + 1
          val resOv = (#render overlay) book {
            panelId = pid,
            nextTag = !nextTagR,
            overrideSizePt = SOME (iw, ih)
          }
          val () = nextTagR := #nextTag resOv
          val ovSc = #scene resOv
          val ovBg =
            case #background ovSc of
              SOME col =>
                Draw.Fill {
                  contours = P.rect {minX = 0.0, minY = 0.0, maxX = iw, maxY = ih},
                  rule = Draw.NonZero,
                  paint = Draw.Solid col
                }
            | NONE => Draw.Empty
          val ovPlaced = Draw.translate (ix, iy) (Draw.Group [ovBg, #root ovSc])
          val ovPanel : compiled_panel = {
            panelId = pid,
            screenRectPt = {minX = ix, minY = iy, maxX = ix + iw, maxY = iy + ih},
            payload = #payload resOv
          }
        in
          ({
             widthPt = pw,
             heightPt = ph,
             background = #background scParent,
             root = Draw.Group [#root scParent, ovPlaced]
           }, pPanels @ [ovPanel])
        end
    | WithTitle (title, child) =>
        if String.size title = 0 then
          compileRec (book, child, themeOpt, nextPanelR, nextTagR, overrideSizePt)
        else
          let
            val th = Option.getOpt (themeOpt, VizTheme.publication)
            val childOverride =
              case overrideSizePt of
                SOME (w, h) =>
                  let val tp0 = layoutTitle (book, th, w - 16.0, title)
                  in SOME (w, Real.max (40.0, h - #heightPt tp0 - 10.0)) end
              | NONE => NONE
            val (sc, panels) = compileRec (book, child, themeOpt, nextPanelR, nextTagR, childOverride)
            val w = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 120.0
            val h = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 90.0
            val bg =
              case #background sc of
                SOME c => SOME c
              | NONE => SOME (#background th)
            val fg =
              case (themeOpt, bg) of
                (SOME t, _) => #foreground t
              | (NONE, SOME bgCol) =>
                  if Color.luminance bgCol < 0.2 then #foreground VizTheme.dark
                  else #foreground th
              | (NONE, NONE) => #foreground th
            val tp = layoutTitle (book, th, w - 16.0, title)
            val topPad = #heightPt tp + 10.0
            val titleN = Draw.Tagged {
              id = ~1,
              role = "title",
              child = Draw.Paragraph {
                origin = G2.pt (0.5 * (w - #widthPt tp), 4.0),
                paragraph = tp,
                paint = Draw.Solid fg
              }
            }
            val childMoved = Draw.translate (0.0, topPad) (#root sc)
          in
            ({
               widthPt = w,
               heightPt = h + topPad,
               background = bg,
               root = Draw.Group [titleN, childMoved]
             }, List.map (fn cp => shiftPanel (0.0, topPad, cp)) panels)
          end
    | WithTheme (th, child) =>
        compileRec (book, child, SOME th, nextPanelR, nextTagR, overrideSizePt)

  fun compile (book : FontBook.t) (fig : t) : compiled =
    let
      val nextPanelR = ref 0
      val nextTagR = ref 1
      val (scene, panels) = compileRec (book, fig, NONE, nextPanelR, nextTagR, NONE)
    in
      {
        scene = scene,
        panels = Vector.fromList panels
      }
    end

  fun toDraw (book : FontBook.t) (fig : t) : Draw.scene =
    #scene (compile book fig)

  fun downsampleBox (ss : int, outW : int, outH : int, src : Image.t) : Image.t =
    let
      val ssW = Image.width src
      val ssH = Image.height src
      val outBytes = Word8Array.array (4 * outW * outH, 0w0)
      fun clamp01 (x : real) : real =
        if x <= 0.0 then 0.0 else if x >= 1.0 then 1.0 else x
      fun toAlphaByte (a : real) : Word8.word =
        Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 a * 255.0))))
      fun row y =
        if y >= outH then ()
        else
          let
            val sy0 = y * ss
            val sy1 = Int.min (ssH, sy0 + ss)
            fun col x =
              if x >= outW then ()
              else
                let
                  val sx0 = x * ss
                  val sx1 = Int.min (ssW, sx0 + ss)
                  fun sumY (py, ra, ga, ba, aa, cnt) =
                    if py >= sy1 then (ra, ga, ba, aa, cnt)
                    else
                      let
                        fun sumX (px, r0, g0, b0, a0, c0) =
                          if px >= sx1 then (r0, g0, b0, a0, c0)
                          else
                            let
                              val (r8, g8, b8, a8) = Image.getRgba8 (src, px, py)
                              val a = Real.fromInt (Word8.toInt a8) / 255.0
                              val r = ColorSpace.srgb8ToLinear (Word8.toInt r8) * a
                              val g = ColorSpace.srgb8ToLinear (Word8.toInt g8) * a
                              val b = ColorSpace.srgb8ToLinear (Word8.toInt b8) * a
                            in
                              sumX (px + 1, r0 + r, g0 + g, b0 + b, a0 + a, c0 + 1)
                            end
                        val (r1, g1, b1, a1, c1) = sumX (sx0, ra, ga, ba, aa, cnt)
                      in
                        sumY (py + 1, r1, g1, b1, a1, c1)
                      end
                  val (rSum, gSum, bSum, aSum, cnt) = sumY (sy0, 0.0, 0.0, 0.0, 0.0, 0)
                  val invCnt = if cnt > 0 then 1.0 / Real.fromInt cnt else 0.0
                  val aAvg = clamp01 (aSum * invCnt)
                  val k = (y * outW + x) * 4
                in
                  if aAvg <= 1.0e~9 then
                    (Word8Array.update (outBytes, k, 0w0);
                     Word8Array.update (outBytes, k + 1, 0w0);
                     Word8Array.update (outBytes, k + 2, 0w0);
                     Word8Array.update (outBytes, k + 3, 0w0))
                  else
                    let
                      val invA = invCnt / aAvg
                    in
                      Word8Array.update (outBytes, k, Word8.fromInt (ColorSpace.linearToSrgb8Fast (clamp01 (rSum * invA))));
                      Word8Array.update (outBytes, k + 1, Word8.fromInt (ColorSpace.linearToSrgb8Fast (clamp01 (gSum * invA))));
                      Word8Array.update (outBytes, k + 2, Word8.fromInt (ColorSpace.linearToSrgb8Fast (clamp01 (bSum * invA))));
                      Word8Array.update (outBytes, k + 3, toAlphaByte aAvg)
                    end;
                  col (x + 1)
                end
          in
            col 0;
            row (y + 1)
          end
      val () = row 0
    in
      Image.fromBytes {
        width = outW,
        height = outH,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated,
        bytes = Word8Array.vector outBytes
      }
    end

  fun toImage (book : FontBook.t, {dpi : real, supersample : int} : VizText.image_options) (fig : t) : Image.t =
    if supersample < 1 then
      raise DrawRaster.RasterLimitError "Invalid supersample factor (must be >= 1)"
    else if not (Real.isFinite dpi) orelse dpi <= 0.0 then
      raise DrawRaster.RasterLimitError "Invalid DPI (must be positive and finite)"
    else
      let
        val sc = toDraw book fig
      in
        if supersample = 1 then
          let
            val opts : DrawRaster.options = {
              dpi = dpi,
              tolerancePx = 0.05,
              hintText = FontRaster.HintNone,
              lcdText = false,
              clipRectPx = NONE,
              limits = DrawRaster.defaultLimits
            }
          in
            DrawRaster.rasterize opts sc
          end
        else
          let
            val lim = DrawRaster.defaultLimits
            val ss0 = Int.min (8, supersample)
            val wf = #widthPt sc * (dpi / 72.0)
            val hf = #heightPt sc * (dpi / 72.0)
            val () =
              if not (Real.isFinite wf) orelse not (Real.isFinite hf)
                 orelse wf > Real.fromInt (#maxWidthPx lim)
                 orelse hf > Real.fromInt (#maxHeightPx lim) then
                raise DrawRaster.RasterLimitError "Figure raster dimensions exceed limits"
              else ()
            val outW = if wf <= 0.0 then 1 else Int.max (1, Real.ceil (wf - 1.0e~9))
            val outH = if hf <= 0.0 then 1 else Int.max (1, Real.ceil (hf - 1.0e~9))
            val outPix = IntInf.* (IntInf.fromInt outW, IntInf.fromInt outH)
            val maxPixInf = IntInf.fromInt (#maxPixels lim)
            val () =
              if outW > #maxWidthPx lim orelse outH > #maxHeightPx lim
                 orelse IntInf.> (outPix, maxPixInf) then
                raise DrawRaster.RasterLimitError "Figure raster pixel count exceeds limits"
              else ()
            val maxWInf = IntInf.fromInt (#maxWidthPx lim)
            val maxHInf = IntInf.fromInt (#maxHeightPx lim)
            fun fitSs s =
              if s <= 1 then 1
              else
                let
                  val sInf = IntInf.fromInt s
                  val sw = IntInf.* (IntInf.fromInt outW, sInf)
                  val sh = IntInf.* (IntInf.fromInt outH, sInf)
                in
                  if IntInf.<= (sw, maxWInf)
                     andalso IntInf.<= (sh, maxHInf)
                     andalso IntInf.<= (IntInf.* (sw, sh), maxPixInf)
                  then s
                  else fitSs (s - 1)
                end
            val ss = fitSs ss0
            val opts : DrawRaster.options = {
              dpi = dpi * Real.fromInt ss,
              tolerancePx = 0.05,
              hintText = FontRaster.HintNone,
              lcdText = false,
              clipRectPx = NONE,
              limits = lim
            }
            val hiRes = DrawRaster.rasterize opts sc
          in
            if ss = 1 then hiRes
            else downsampleBox (ss, outW, outH, hiRes)
          end
      end
end
