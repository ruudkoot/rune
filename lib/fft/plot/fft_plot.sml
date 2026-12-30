(* Publication-grade spectral, time-frequency, harmonic, and wavelet
   visualizations over `lib/fft`, `lib/plot`, and `lib/viz`.

   Implements: FFT_PLOT *)
structure FftPlot :> FFT_PLOT =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : FftPlotTheme.t
  }

  val defaultOpts : plot_opts = {
    title = NONE,
    xLabel = NONE,
    yLabel = NONE,
    widthPt = 460.0,
    heightPt = 300.0,
    theme = FftPlotTheme.publication
  }

  val pi : real = Math.pi
  val radToDeg : real = 180.0 / pi

  (* ---- Validation & Formatting Helpers ---- *)

  fun failArg (ctx, msg) = FftError.fail (FftError.InvalidArgument, ctx, msg)
  fun failShape (ctx, msg) = FftError.fail (FftError.InvalidShape, ctx, msg)
  fun failLen (ctx, msg) = FftError.fail (FftError.InvalidLength, ctx, msg)
  fun failMatch (ctx, msg) = FftError.fail (FftError.ShapeMismatch, ctx, msg)
  fun failNonFin (ctx, msg) = FftError.fail (FftError.NonFiniteInput, ctx, msg)

  fun validateOpts (ctx : string, opts : plot_opts) : real * real =
    let
      val w = #widthPt opts
      val h = #heightPt opts
    in
      if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
        failArg (ctx, "plot_opts widthPt and heightPt must be finite and positive")
      else
        (w, h)
    end

  fun checkFiniteRv (ctx : string, what : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else failNonFin (ctx, what ^ " contains non-finite value at index " ^ Int.toString i)
    in
      lp 0
    end

  fun check1dF64 (ctx : string, what : string, t : Tensor.f64) : RealVector.vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then failLen (ctx, what ^ " must be non-empty")
        else
          let val rv = Tensor.toRealVector (Tensor.contiguous t)
          in checkFiniteRv (ctx, what, rv); rv end
    | s => failShape (ctx, what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun check2dF64 (ctx : string, what : string, t : Tensor.f64) : int * int * RealVector.vector =
    case Tensor.shape t of
      [r, c] =>
        if r <= 0 orelse c <= 0 then failLen (ctx, what ^ " must be non-empty")
        else
          let val rv = Tensor.toRealVector (Tensor.contiguous t)
          in checkFiniteRv (ctx, what, rv); (r, c, rv) end
    | s => failShape (ctx, what ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun check1dC128 (ctx : string, what : string, t : Tensor.c128) : RealVector.vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then failLen (ctx, what ^ " must be non-empty")
        else
          let val rv = Tensor.toComplex128RealVector (Tensor.contiguous t)
          in checkFiniteRv (ctx, what, rv); rv end
    | s => failShape (ctx, what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun check2dC128 (ctx : string, what : string, t : Tensor.c128) : int * int * RealVector.vector =
    case Tensor.shape t of
      [r, c] =>
        if r <= 0 orelse c <= 0 then failLen (ctx, what ^ " must be non-empty")
        else
          let val rv = Tensor.toComplex128RealVector (Tensor.contiguous t)
          in checkFiniteRv (ctx, what, rv); (r, c, rv) end
    | s => failShape (ctx, what ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun checkStrictMonotonic (ctx : string, what : string, rv : RealVector.vector) : bool =
    let
      val n = RealVector.length rv
    in
      if n <= 1 then true
      else
        let
          val d0 = RealVector.sub (rv, 1) - RealVector.sub (rv, 0)
          val asc = d0 > 0.0
          val desc = d0 < 0.0
          fun lp i =
            if i >= n then ()
            else
              let val d = RealVector.sub (rv, i) - RealVector.sub (rv, i - 1)
              in
                if (asc andalso d > 0.0) orelse (desc andalso d < 0.0) then lp (i + 1)
                else failArg (ctx, what ^ " must be strictly monotonic")
              end
        in
          if not asc andalso not desc then
            failArg (ctx, what ^ " must be strictly monotonic")
          else
            (lp 2; asc)
        end
    end

  fun checkStrictAscending (ctx : string, what : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else if RealVector.sub (rv, i) > RealVector.sub (rv, i - 1) then lp (i + 1)
        else failArg (ctx, what ^ " must be strictly ascending")
    in
      lp 1
    end

  fun palColor (th : FftPlotTheme.t, idx : int) : Color.t =
    let
      val pal = #palette th
      val n = Vector.length pal
    in
      if n = 0 then Color.black
      else Vector.sub (pal, idx mod n)
    end

  fun fmtFixed (prec : int, x : real) : string =
    let
      val v = if Real.abs x < 1.0e~12 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.map (fn #"~" => #"-" | c => c) s
    end

  fun toDbPower (x : real) : real =
    10.0 * Math.log10 (Real.max (1.0e~300, x))

  fun toDbAmp (x : real) : real =
    20.0 * Math.log10 (Real.max (1.0e~300, x))

  fun hypot2 (re : real, im : real) : real =
    let
      val ar = Real.abs re
      val ai = Real.abs im
      val mx = Real.max (ar, ai)
      val mn = Real.min (ar, ai)
    in
      if mx <= 0.0 then 0.0
      else if not (Real.isFinite mx) then mx
      else
        let val r = mn / mx
        in mx * Math.sqrt (1.0 + r * r) end
    end

  fun applyBaseOpts (opts : plot_opts, defTitle : string, defX : string, defY : string,
                     p : Plot.plot2d) : Plot.plot2d =
    let
      val (w, h) = validateOpts ("FftPlot", opts)
      val ttl = Option.getOpt (#title opts, defTitle)
      val xl = Option.getOpt (#xLabel opts, defX)
      val yl = Option.getOpt (#yLabel opts, defY)
      val p1 = Plot.withTheme (#plotTheme (#theme opts)) (Plot.withSizePt (w, h) p)
      val p2 = if String.size ttl > 0 then Plot.withTitle ttl p1 else p1
      val p3 = if String.size xl > 0 then Plot.withXLabel xl p2 else p2
      val p4 = if String.size yl > 0 then Plot.withYLabel yl p3 else p3
    in
      p4
    end

  fun applySizedOpts (w : real, h : real, theme : FftPlotTheme.t,
                      ttl : string, xl : string, yl : string, p : Plot.plot2d) : Plot.plot2d =
    let
      val p1 = Plot.withTheme (#plotTheme theme) (Plot.withSizePt (w, h) p)
      val p2 = if String.size ttl > 0 then Plot.withTitle ttl p1 else p1
      val p3 = if String.size xl > 0 then Plot.withXLabel xl p2 else p2
      val p4 = if String.size yl > 0 then Plot.withYLabel yl p3 else p3
    in
      p4
    end

  fun filterPositiveX (ctx : string, fRv : RealVector.vector, ys : RealVector.vector list)
      : int vector =
    let
      val n = RealVector.length fRv
      fun loop (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else if RealVector.sub (fRv, i) > 0.0 then loop (i + 1, i :: acc)
        else loop (i + 1, acc)
      val idxs = loop (0, [])
    in
      if Vector.length idxs = 0 then
        failArg (ctx, "no strictly positive frequencies available for logX = true")
      else
        (ignore ys; idxs)
    end

  (* ---- Shared Custom Raster Heatmap Panel (Spectrogram, Scalogram, 2-D Spectrum) ---- *)

  fun layoutText (book : FontBook.t, pt : PlotTheme.t, sizePt : real,
                  maxWidthPt : real option, align : FontLayout.align, text : string)
      : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = #base pt,
      sizePt = sizePt,
      maxWidthPt = maxWidthPt,
      align = align,
      tabularNums = true
    } text

  fun textNode (origin : G2.point, para : FontLayout.paragraph, col : Color.t) : Draw.node =
    Draw.Paragraph {origin = origin, paragraph = para, paint = Draw.Solid col}

  fun rotatedText (book : FontBook.t, pt : PlotTheme.t, sizePt : real,
                   cx : real, cy : real, angleDeg : real, col : Color.t,
                   align : FontLayout.align, text : string) : Draw.node =
    if String.size text = 0 then Draw.Empty
    else
      let
        val para = layoutText (book, pt, sizePt, NONE, align, text)
        val ox =
          case align of
            FontLayout.AlignLeft => 0.0
          | FontLayout.AlignCenter => ~0.5 * #widthPt para
          | FontLayout.AlignRight => ~(#widthPt para)
          | FontLayout.AlignJustify => 0.0
        val n = textNode (G2.pt (ox, ~0.5 * #heightPt para), para, col)
      in
        if Real.abs angleDeg < 1.0e~6 then
          Draw.Transform (G2.translate (cx, cy), n)
        else
          Draw.Transform (G2.mul (G2.translate (cx, cy), G2.rotateDeg angleDeg), n)
      end

  fun lineSeg (p0 : G2.point, p1 : G2.point, col : Color.t, widthPt : real, dash : real list)
      : Draw.node =
    Draw.Stroke {
      contours = [[G2.SegLine (p0, p1)]],
      style = {widthPt = Real.max (0.1, widthPt), cap = P.CapRound, join = P.JoinRound, dash = dash, dashOffset = 0.0},
      paint = Draw.Solid col
    }

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun buildColormapLut (cmap : (real * Color.t) list) : Word8Vector.vector =
    let
      val arr = Word8Array.array (256 * 4, 0w255)
      fun fill i =
        if i >= 256 then ()
        else
          let
            val t = Real.fromInt i / 255.0
            val c = ColorPalette.ramp ColorPalette.InterpOklab cmap t
            val {r, g, b, a} = Color.toSrgb8 c
            val base = i * 4
          in
            Word8Array.update (arr, base, r);
            Word8Array.update (arr, base + 1, g);
            Word8Array.update (arr, base + 2, b);
            Word8Array.update (arr, base + 3, a);
            fill (i + 1)
          end
      val () = fill 0
    in
      Word8Array.vector arr
    end

  (* Binary search interpolation weight (idx0, idx1, frac) in monotonic array rv *)
  fun findBracket (rv : RealVector.vector, asc : bool, target : real) : int * int * real =
    let
      val n = RealVector.length rv
    in
      if n <= 1 then (0, 0, 0.0)
      else
        let
          val first = RealVector.sub (rv, 0)
          val last = RealVector.sub (rv, n - 1)
        in
          if asc then
            if target <= first then (0, 0, 0.0)
            else if target >= last then (n - 1, n - 1, 0.0)
            else
              let
                fun bs (lo, hi) =
                  if hi - lo <= 1 then (lo, hi)
                  else
                    let val mid = (lo + hi) div 2
                    in
                      if RealVector.sub (rv, mid) <= target then bs (mid, hi)
                      else bs (lo, mid)
                    end
                val (i0, i1) = bs (0, n - 1)
                val v0 = RealVector.sub (rv, i0)
                val v1 = RealVector.sub (rv, i1)
                val denom = v1 - v0
                val t = if denom <= 0.0 then 0.0 else clamp01 ((target - v0) / denom)
              in
                (i0, i1, t)
              end
          else
            if target >= first then (0, 0, 0.0)
            else if target <= last then (n - 1, n - 1, 0.0)
            else
              let
                fun bs (lo, hi) =
                  if hi - lo <= 1 then (lo, hi)
                  else
                    let val mid = (lo + hi) div 2
                    in
                      if RealVector.sub (rv, mid) >= target then bs (mid, hi)
                      else bs (lo, mid)
                    end
                val (i0, i1) = bs (0, n - 1)
                val v0 = RealVector.sub (rv, i0)
                val v1 = RealVector.sub (rv, i1)
                val denom = v0 - v1
                val t = if denom <= 0.0 then 0.0 else clamp01 ((v0 - target) / denom)
              in
                (i0, i1, t)
              end
        end
    end

  fun renderRasterMatrixPanel
      {
        opts : plot_opts,
        defTitle : string,
        defXLabel : string,
        defYLabel : string,
        unitLabel : string,
        cmap : (real * Color.t) list,
        xCoords : RealVector.vector,
        yCoords : RealVector.vector,
        yAsc : bool,
        mat : RealVector.vector, (* nRows * nCols row-major: row r is yCoords[r], col c is xCoords[c] *)
        nRows : int,
        nCols : int,
        zLo : real,
        zHi : real,
        logY : bool,
        coiOpt : RealVector.vector option
      } : Plot.figure =
    let
      val (w, h) = validateOpts ("FftPlot", opts)
      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val titleStr = Option.getOpt (#title opts, defTitle)
      val xLabStr = Option.getOpt (#xLabel opts, defXLabel)
      val yLabStr = Option.getOpt (#yLabel opts, defYLabel)

      val xLo0 = RealVector.sub (xCoords, 0)
      val xHi0 = RealVector.sub (xCoords, nCols - 1)
      val (xLo, xHi) =
        if nCols = 1 orelse xHi0 <= xLo0 then (xLo0 - 0.5, xLo0 + 0.5)
        else (xLo0, xHi0)

      val yEndA = RealVector.sub (yCoords, 0)
      val yEndB = RealVector.sub (yCoords, nRows - 1)
      val (yLo0, yHi0) = if yEndA <= yEndB then (yEndA, yEndB) else (yEndB, yEndA)
      val (yLo, yHi) =
        if nRows = 1 orelse yHi0 <= yLo0 then
          if logY then (yLo0 * 0.5, yLo0 * 2.0) else (yLo0 - 0.5, yLo0 + 0.5)
        else (yLo0, yHi0)

      val yScale = if logY then VizScale.Log10 else VizScale.Linear
      val uLo = VizScale.forward yScale yLo
      val uHi = VizScale.forward yScale yHi
      val uSpan = if uHi <= uLo then 1.0 else uHi - uLo

      val zSpan = if zHi <= zLo then 1.0 else zHi - zLo
      val lut = buildColormapLut cmap

      val pixW = Int.min (512, Int.max (1, nCols))
      val pixH = Int.min (512, Int.max (64, Int.max (nRows, if logY then 256 else nRows)))

      val colMap = Vector.tabulate (pixW, fn px =>
        if nCols = 1 then (0, 0, 0.0)
        else
          let
            val tx =
              if pixW = 1 then 0.0
              else Real.fromInt px / Real.fromInt (pixW - 1)
            val xVal = xLo + tx * (xHi - xLo)
          in
            findBracket (xCoords, true, xVal)
          end)

      val rowMap = Vector.tabulate (pixH, fn py =>
        if nRows = 1 then (0, 0, 0.0)
        else
          let
            val fracTop = (Real.fromInt py + 0.5) / Real.fromInt pixH
            val uVal = uHi - fracTop * uSpan
            val yVal = VizScale.inverse yScale uVal
          in
            findBracket (yCoords, yAsc, yVal)
          end)

      val pxBytes = Word8Array.array (pixW * pixH * 4, 0w255)
      val () =
        let
          fun loopY py =
            if py >= pixH then ()
            else
              let
                val (r0, r1, fy) = Vector.sub (rowMap, py)
                val off0 = r0 * nCols
                val off1 = r1 * nCols
                val rowBase = py * pixW * 4
                fun loopX px =
                  if px >= pixW then ()
                  else
                    let
                      val (c0, c1, fx) = Vector.sub (colMap, px)
                      val v00 = RealVector.sub (mat, off0 + c0)
                      val v10 = RealVector.sub (mat, off0 + c1)
                      val v01 = RealVector.sub (mat, off1 + c0)
                      val v11 = RealVector.sub (mat, off1 + c1)
                      val topV = v00 + fx * (v10 - v00)
                      val botV = v01 + fx * (v11 - v01)
                      val v = topV + fy * (botV - topV)
                      val normT = clamp01 ((v - zLo) / zSpan)
                      val idx = Int.min (255, Int.max (0, Real.round (normT * 255.0))) * 4
                      val pBase = rowBase + px * 4
                    in
                      Word8Array.update (pxBytes, pBase, Word8Vector.sub (lut, idx));
                      Word8Array.update (pxBytes, pBase + 1, Word8Vector.sub (lut, idx + 1));
                      Word8Array.update (pxBytes, pBase + 2, Word8Vector.sub (lut, idx + 2));
                      Word8Array.update (pxBytes, pBase + 3, Word8Vector.sub (lut, idx + 3));
                      loopX (px + 1)
                    end
              in
                loopX 0;
                loopY (py + 1)
              end
        in
          loopY 0
        end

      val rasterImg = Image.fromBytes {
        width = pixW,
        height = pixH,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated,
        bytes = Word8Array.vector pxBytes
      }

      val (zCbLo, zCbHi) =
        if zHi <= zLo then (zLo - 0.5, zLo + 0.5)
        else (zLo, zHi)
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (cw, ch) = Option.getOpt (overrideSizePt, (w, h))
            val safeW = Real.max (140.0, cw)
            val safeH = Real.max (110.0, ch)
            val fg = #foreground baseTheme

            val titleP =
              if String.size titleStr > 0 then
                SOME (layoutText (book, pt, #titleSizePt baseTheme, SOME (safeW - 30.0), FontLayout.AlignCenter, titleStr))
              else NONE
            val xLabP =
              if String.size xLabStr > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLabStr))
              else NONE
            val yLabP =
              if String.size yLabStr > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, yLabStr))
              else NONE

            val topM = 12.0 + (case titleP of SOME tp => #heightPt tp + 8.0 | NONE => 0.0)
            val botM = 16.0 + #tickLabelSizePt pt * 1.4 + (case xLabP of SOME xp => #heightPt xp + 6.0 | NONE => 0.0)
            val estH = Real.max (40.0, safeH - topM - botM)

            val yTicks = VizScale.ticks {
              scale = yScale,
              minVal = yLo,
              maxVal = yHi,
              targetCount = Int.max (3, Int.min (7, Real.round (estH / 34.0))),
              availablePt = estH,
              labelSizePt = #tickLabelSizePt pt
            }
            val maxYT =
              List.foldl (fn (tk, mw) =>
                if not (#major tk) then mw
                else
                  let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label tk)
                  in Real.max (mw, #widthPt p) end) 22.0 yTicks

            val leftM = 12.0 + (case yLabP of SOME yp => #heightPt yp + 8.0 | NONE => 0.0) + maxYT + 8.0
            val rightM = if String.size unitLabel > 0 then 78.0 else 58.0

            val pMinX = Real.min (safeW - 80.0, leftM)
            val pMaxX = Real.max (pMinX + 40.0, safeW - rightM)
            val pMinY = Real.min (safeH - 50.0, topM)
            val pMaxY = Real.max (pMinY + 40.0, safeH - botM)
            val pW = pMaxX - pMinX
            val pH = pMaxY - pMinY
            val plotBox : G2.box = {minX = pMinX, minY = pMinY, maxX = pMaxX, maxY = pMaxY}

            val xTicks = VizScale.ticks {
              scale = VizScale.Linear,
              minVal = xLo,
              maxVal = xHi,
              targetCount = Int.max (3, Int.min (8, Real.round (pW / 60.0))),
              availablePt = pW,
              labelSizePt = #tickLabelSizePt pt
            }

            val xSpan = if xHi <= xLo then 1.0 else xHi - xLo
            fun toScrX x =
              pMinX + ((x - xLo) / xSpan) * pW

            fun toScrY y =
              let val u = VizScale.forward yScale y
              in
                if Real.isFinite u then
                  pMaxY - ((u - uLo) / uSpan) * pH
                else pMaxY
              end

            val rasterNode = Draw.Raster {
              image = rasterImg,
              dest = plotBox,
              bilinear = false
            }

            val coiOverlay =
              case coiOpt of
                NONE => Draw.Empty
              | SOME coiRv =>
                  let
                    val coiPts = List.tabulate (nCols, fn i =>
                      let
                        val tx = RealVector.sub (xCoords, i)
                        val cy = Real.max (yLo, Real.min (yHi, RealVector.sub (coiRv, i)))
                      in
                        G2.pt (toScrX tx, toScrY cy)
                      end)
                    val firstX = #x (List.hd coiPts)
                    val lastX = #x (List.last coiPts)
                    val polyPts =
                      [G2.pt (firstX, pMaxY)]
                      @ coiPts
                      @ [G2.pt (lastX, pMaxY)]
                    val shadeNode = Draw.Fill {
                      contours = P.polygon (Vector.fromList polyPts),
                      rule = Draw.NonZero,
                      paint = Draw.Solid (Color.withAlpha 0.28 (#coiColor th))
                    }
                    val curveNode = Draw.Stroke {
                      contours = P.polyline (Vector.fromList coiPts),
                      style = {widthPt = 1.6, cap = P.CapRound, join = P.JoinRound, dash = [5.0, 3.0], dashOffset = 0.0},
                      paint = Draw.Solid (#coiColor th)
                    }
                  in
                    Draw.Group [shadeNode, curveNode]
                  end

            val clippedContent = Draw.Clip {
              contours = P.rect plotBox,
              rule = Draw.NonZero,
              child = Draw.Group [rasterNode, coiOverlay]
            }

            val panelBg = Draw.Fill {
              contours = P.rect plotBox,
              rule = Draw.NonZero,
              paint = Draw.Solid (#panelBackground pt)
            }

            val xTickNodes = List.concat (List.map (fn tk =>
              let val px = toScrX (#value tk)
              in
                if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                else if not (#major tk) then
                  [lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 2.0), fg, 0.55, [])]
                else
                  [
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.8, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 10.0, 0.0, fg, FontLayout.AlignCenter, #label tk)
                  ]
              end) xTicks)

            val yTickNodes = List.concat (List.map (fn tk =>
              let val py = toScrY (#value tk)
              in
                if py < pMinY - 0.5 orelse py > pMaxY + 0.5 then []
                else if not (#major tk) then
                  [lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 2.0, py), fg, 0.55, [])]
                else
                  [
                    lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 4.0, py), fg, 0.8, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, py, 0.0, fg, FontLayout.AlignRight, #label tk)
                  ]
              end) yTicks)

            val spineNodes =
              [
                lineSeg (G2.pt (pMinX, pMaxY), G2.pt (pMaxX, pMaxY), fg, 0.9, []),
                lineSeg (G2.pt (pMinX, pMinY), G2.pt (pMinX, pMaxY), fg, 0.9, [])
              ]
              @ (if #showTopRightSpines pt then
                   [
                     lineSeg (G2.pt (pMinX, pMinY), G2.pt (pMaxX, pMinY), fg, 0.8, []),
                     lineSeg (G2.pt (pMaxX, pMinY), G2.pt (pMaxX, pMaxY), fg, 0.8, [])
                   ]
                 else [])

            val titleNode =
              case titleP of
                NONE => Draw.Empty
              | SOME tp =>
                  textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt tp, 10.0), tp, fg)

            val xLabNode =
              case xLabP of
                NONE => Draw.Empty
              | SOME xp =>
                  textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 6.0), xp, fg)

            val yLabNode =
              case yLabP of
                NONE => Draw.Empty
              | SOME yp =>
                  rotatedText (book, pt, #axisLabelSizePt pt, 8.0 + 0.5 * #heightPt yp, pMinY + 0.5 * pH, ~90.0, fg, FontLayout.AlignCenter, yLabStr)

            val cbarNode = VizLegend.buildColorbar {
              book = book,
              theme = baseTheme,
              rect = {minX = pMaxX + 10.0, minY = pMinY, maxX = pMaxX + 22.0, maxY = pMaxY},
              fontSizePt = #tickLabelSizePt pt,
              spec = {
                colorScale = VizScale.Sequential cmap,
                minVal = zCbLo,
                maxVal = zCbHi,
                label = if String.size unitLabel > 0 then SOME unitLabel else NONE,
                orientation = VizLegend.Vertical
              }
            }

            val root = Draw.Group (
              [panelBg, clippedContent]
              @ spineNodes
              @ xTickNodes @ yTickNodes
              @ [titleNode, xLabNode, yLabNode, cbarNode]
            )
          in
            {
              scene = {
                widthPt = safeW,
                heightPt = safeH,
                background = SOME (#background baseTheme),
                root = root
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 1. psdPlot ---- *)

  fun psdPlot (opts : plot_opts)
              {freqs, psd, ciLow, ciHigh, db, logX, peaks, label} : Plot.figure =
    let
      val ctx = "FftPlot.psdPlot"
      val _ = validateOpts (ctx, opts)
      val fRv = check1dF64 (ctx, "freqs", freqs)
      val pRv = check1dF64 (ctx, "psd", psd)
      val n = RealVector.length fRv
      val () =
        if RealVector.length pRv <> n then
          failMatch (ctx, "freqs and psd lengths do not match")
        else ()
      val ciPairOpt =
        case (ciLow, ciHigh) of
          (NONE, NONE) => NONE
        | (SOME lo, SOME hi) =>
            let
              val loRv = check1dF64 (ctx, "ciLow", lo)
              val hiRv = check1dF64 (ctx, "ciHigh", hi)
              val () =
                if RealVector.length loRv <> n orelse RealVector.length hiRv <> n then
                  failMatch (ctx, "ciLow/ciHigh lengths must match freqs")
                else ()
            in
              SOME (loRv, hiRv)
            end
        | _ => failArg (ctx, "ciLow and ciHigh must either both be SOME or both be NONE")

      val () =
        case peaks of
          NONE => ()
        | SOME idxs =>
            List.app (fn idx =>
              if idx < 0 orelse idx >= n then
                failArg (ctx, "peak index " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString n ^ ")")
              else ()) idxs

      val activeIdxs =
        if logX then filterPositiveX (ctx, fRv, [pRv])
        else Vector.tabulate (n, fn i => i)

      fun mapY v = if db then toDbPower v else v
      val th = #theme opts
      val col = palColor (th, 0)

      val ribbonLayers =
        case ciPairOpt of
          NONE => []
        | SOME (loRv, hiRv) =>
            let
              val rows = Vector.map (fn i =>
                {x = RealVector.sub (fRv, i),
                 yLo = mapY (RealVector.sub (loRv, i)),
                 yHi = mapY (RealVector.sub (hiRv, i))}
              ) activeIdxs
            in
              [Plot.withLabel "Confidence band"
                (Plot.withColor col
                  (Plot.withFillColor col
                    (Plot.withOpacity (#bandAlpha th)
                      (Plot.ribbon rows))))]
            end

      val linePts = Vector.map (fn i =>
        (RealVector.sub (fRv, i), mapY (RealVector.sub (pRv, i)))
      ) activeIdxs
      val psdLbl = Option.getOpt (label, "PSD")
      val lineLayer =
        Plot.withLabel psdLbl
          (Plot.withColor col
            (Plot.withLineWidth 1.7
              (Plot.line linePts)))

      val peakLayers =
        case peaks of
          NONE => []
        | SOME [] => []
        | SOME idxs =>
            let
              val filtered =
                List.mapPartial (fn idx =>
                  let val fx = RealVector.sub (fRv, idx)
                  in
                    if logX andalso fx <= 0.0 then NONE
                    else SOME (fx, mapY (RealVector.sub (pRv, idx)))
                  end) idxs
            in
              if List.null filtered then []
              else
                [Plot.withLabel "Peaks"
                  (Plot.withColor (#peakColor th)
                    (Plot.withFillColor (#peakColor th)
                      (Plot.withMarker (Plot.MarkerTriangle, 4.0)
                        (Plot.scatter (Vector.fromList filtered)))))]
            end

      val defY = if db then "Power (dB)" else "Power"
      val p0 =
        Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Power Spectral Density", "Frequency (Hz)", defY,
                          Plot.plot2d (ribbonLayers @ [lineLayer] @ peakLayers)))
      val p1 = if logX then Plot.withXScale VizScale.Log10 p0 else p0
    in
      Plot.single p1
    end

  (* ---- 2. bodePlot ---- *)

  fun bodePlot (opts : plot_opts)
               {freqs, response, groupDelay, unwrapPhase, logX, label} : Plot.figure =
    let
      val ctx = "FftPlot.bodePlot"
      val (w, h) = validateOpts (ctx, opts)
      val fRv = check1dF64 (ctx, "freqs", freqs)
      val respRv = check1dC128 (ctx, "response", response)
      val n = RealVector.length fRv
      val () =
        if RealVector.length respRv <> 2 * n then
          failMatch (ctx, "freqs and response lengths do not match")
        else ()
      val gdOpt =
        case groupDelay of
          NONE => NONE
        | SOME gd =>
            let
              val gdRv = check1dF64 (ctx, "groupDelay", gd)
              val () =
                if RealVector.length gdRv <> n then
                  failMatch (ctx, "freqs and groupDelay lengths do not match")
                else ()
            in
              SOME gdRv
            end

      val rawPhaseVec = RealVector.tabulate (n, fn i =>
        let
          val re = RealVector.sub (respRv, 2 * i)
          val im = RealVector.sub (respRv, 2 * i + 1)
        in
          Math.atan2 (im, re)
        end)
      val phaseRadRv =
        if unwrapPhase andalso n >= 2 then
          let
            val pTens = Tensor.fromRealVector ([n], rawPhaseVec)
            val unwr = Spectral.unwrap {discont = NONE, period = 2.0 * pi, axis = ~1} pTens
          in
            Tensor.toRealVector unwr
          end
        else rawPhaseVec

      val activeIdxs =
        if logX then filterPositiveX (ctx, fRv, [])
        else Vector.tabulate (n, fn i => i)

      val magPts = Vector.map (fn i =>
        let
          val re = RealVector.sub (respRv, 2 * i)
          val im = RealVector.sub (respRv, 2 * i + 1)
          val mag = hypot2 (re, im)
        in
          (RealVector.sub (fRv, i), toDbAmp mag)
        end) activeIdxs

      val phasePts = Vector.map (fn i =>
        (RealVector.sub (fRv, i), RealVector.sub (phaseRadRv, i) * radToDeg)
      ) activeIdxs

      val th = #theme opts
      val lblStr = Option.getOpt (label, "")
      val ttlStr = Option.getOpt (#title opts, "Bode Diagram")
      val xLabStr = Option.getOpt (#xLabel opts, "Frequency (Hz)")
      val hasGd = Option.isSome gdOpt
      val nPanels = if hasGd then 3 else 2
      val gap = 6.0
      val panelH = Real.max (56.0, (h - gap * Real.fromInt (nPanels - 1)) / Real.fromInt nPanels)

      fun mkLine (cIdx, pts, extraLbl) =
        let
          val l0 = Plot.withColor (palColor (th, cIdx)) (Plot.withLineWidth 1.7 (Plot.line pts))
        in
          if String.size extraLbl > 0 then Plot.withLabel extraLbl l0 else l0
        end

      val magPlot0 =
        Plot.withLegend (if String.size lblStr > 0 then Plot.LegendAuto else Plot.LegendNone)
          (applySizedOpts (w, panelH, th, ttlStr, "",
                           Option.getOpt (#yLabel opts, "Magnitude (dB)"),
                           Plot.plot2d [mkLine (0, magPts, lblStr)]))
      val magPlot = if logX then Plot.withXScale VizScale.Log10 magPlot0 else magPlot0

      val phasePlot0 =
        Plot.withLegend Plot.LegendNone
          (applySizedOpts (w, panelH, th, "",
                           if hasGd then "" else xLabStr,
                           "Phase (deg)",
                           Plot.plot2d [mkLine (1, phasePts, "")]))
      val phasePlot = if logX then Plot.withXScale VizScale.Log10 phasePlot0 else phasePlot0

      val panels =
        case gdOpt of
          NONE => [Plot.single magPlot, Plot.single phasePlot]
        | SOME gdRv =>
            let
              val gdPts = Vector.map (fn i =>
                (RealVector.sub (fRv, i), RealVector.sub (gdRv, i))
              ) activeIdxs
              val gdPlot0 =
                Plot.withLegend Plot.LegendNone
                  (applySizedOpts (w, panelH, th, "", xLabStr, "Group Delay",
                                   Plot.plot2d [mkLine (2, gdPts, "")]))
              val gdPlot = if logX then Plot.withXScale VizScale.Log10 gdPlot0 else gdPlot0
            in
              [Plot.single magPlot, Plot.single phasePlot, Plot.single gdPlot]
            end
    in
      Plot.col gap panels
    end

  (* ---- 3. coherencePlot ---- *)

  fun coherencePlot (opts : plot_opts)
                    {freqs, coherence, threshold, logX, label} : Plot.figure =
    let
      val ctx = "FftPlot.coherencePlot"
      val _ = validateOpts (ctx, opts)
      val fRv = check1dF64 (ctx, "freqs", freqs)
      val cRv = check1dF64 (ctx, "coherence", coherence)
      val n = RealVector.length fRv
      val () =
        if RealVector.length cRv <> n then
          failMatch (ctx, "freqs and coherence lengths do not match")
        else ()
      val () =
        case threshold of
          NONE => ()
        | SOME tr =>
            if not (Real.isFinite tr) orelse tr < 0.0 orelse tr > 1.0 then
              failArg (ctx, "threshold must be finite and in [0.0, 1.0]")
            else ()
      val activeIdxs =
        if logX then filterPositiveX (ctx, fRv, [])
        else Vector.tabulate (n, fn i => i)

      val th = #theme opts
      val pts = Vector.map (fn i =>
        (RealVector.sub (fRv, i), Real.max (0.0, Real.min (1.0, RealVector.sub (cRv, i))))
      ) activeIdxs

      val cohLbl = Option.getOpt (label, "Coherence")
      val cohLayer =
        Plot.withLabel cohLbl
          (Plot.withColor (palColor (th, 0))
            (Plot.withLineWidth 1.7
              (Plot.line pts)))

      val threshLayers =
        case threshold of
          NONE => []
        | SOME tr =>
            [Plot.withLabel ("Threshold (" ^ fmtFixed (2, tr) ^ ")")
              (Plot.withColor (#thresholdColor th)
                (Plot.withDash [4.0, 3.0]
                  (Plot.withLineWidth 1.2
                    (Plot.hline tr))))]

      val p0 =
        Plot.withLegend Plot.LegendAuto
          (Plot.withYLim (0.0, 1.05)
            (applyBaseOpts (opts, "Magnitude-Squared Coherence",
                            "Frequency (Hz)", "$\\gamma_{xy}^2(f)$",
                            Plot.plot2d (threshLayers @ [cohLayer]))))
      val p1 = if logX then Plot.withXScale VizScale.Log10 p0 else p0
    in
      Plot.single p1
    end

  (* ---- 4. spectrogramPlot ---- *)

  fun spectrogramPlot (opts : plot_opts)
                      {freqs, times, values, db, dynamicRangeDb, logY, unitLabel} : Plot.figure =
    let
      val ctx = "FftPlot.spectrogramPlot"
      val _ = validateOpts (ctx, opts)
      val fRv = check1dF64 (ctx, "freqs", freqs)
      val tRv = check1dF64 (ctx, "times", times)
      val (nF, nT, vRv) = check2dF64 (ctx, "values", values)
      val () =
        if RealVector.length fRv <> nF then
          failMatch (ctx, "freqs length must equal values rows (" ^ Int.toString nF ^ ")")
        else if RealVector.length tRv <> nT then
          failMatch (ctx, "times length must equal values cols (" ^ Int.toString nT ^ ")")
        else ()
      val fAsc = checkStrictMonotonic (ctx, "freqs", fRv)
      val () = checkStrictAscending (ctx, "times", tRv)
      val () =
        if logY then
          let
            fun chk i =
              if i >= nF then ()
              else if RealVector.sub (fRv, i) > 0.0 then chk (i + 1)
              else failArg (ctx, "freqs must be strictly positive when logY = true")
          in chk 0 end
        else ()
      val () =
        case dynamicRangeDb of
          NONE => ()
        | SOME dr =>
            if not (Real.isFinite dr) orelse dr <= 0.0 then
              failArg (ctx, "dynamicRangeDb must be finite and positive")
            else ()

      val total = nF * nT
      val matArr = RealArray.array (total, 0.0)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val () =
        let
          fun lp i =
            if i >= total then ()
            else
              let
                val raw = RealVector.sub (vRv, i)
                val v = if db then toDbPower raw else raw
              in
                RealArray.update (matArr, i, v);
                if v < !zMinR then zMinR := v else ();
                if v > !zMaxR then zMaxR := v else ();
                lp (i + 1)
              end
        in
          lp 0
        end
      val zHi = !zMaxR
      val zLo =
        case dynamicRangeDb of
          NONE => !zMinR
        | SOME dr => Real.max (!zMinR, zHi - dr)
      val th = #theme opts
      val uLbl = Option.getOpt (unitLabel, if db then "Power (dB)" else "Magnitude")
    in
      renderRasterMatrixPanel {
        opts = opts,
        defTitle = "Spectrogram",
        defXLabel = "Time (s)",
        defYLabel = "Frequency (Hz)",
        unitLabel = uLbl,
        cmap = #spectrogramCmap th,
        xCoords = tRv,
        yCoords = fRv,
        yAsc = fAsc,
        mat = RealArray.vector matArr,
        nRows = nF,
        nCols = nT,
        zLo = zLo,
        zHi = zHi,
        logY = logY,
        coiOpt = NONE
      }
    end

  (* ---- 5. scalogramPlot ---- *)

  fun scalogramPlot (opts : plot_opts)
                    {times, frequencies, coeffs, coi, logY, power, unitLabel} : Plot.figure =
    let
      val ctx = "FftPlot.scalogramPlot"
      val _ = validateOpts (ctx, opts)
      val tRv = check1dF64 (ctx, "times", times)
      val fRv = check1dF64 (ctx, "frequencies", frequencies)
      val (nS, nT, cRv) = check2dC128 (ctx, "coeffs", coeffs)
      val () =
        if RealVector.length fRv <> nS then
          failMatch (ctx, "frequencies length must equal coeffs rows (" ^ Int.toString nS ^ ")")
        else if RealVector.length tRv <> nT then
          failMatch (ctx, "times length must equal coeffs cols (" ^ Int.toString nT ^ ")")
        else ()
      val fAsc = checkStrictMonotonic (ctx, "frequencies", fRv)
      val () = checkStrictAscending (ctx, "times", tRv)
      val () =
        if logY then
          let
            fun chk i =
              if i >= nS then ()
              else if RealVector.sub (fRv, i) > 0.0 then chk (i + 1)
              else failArg (ctx, "frequencies must be strictly positive when logY = true")
          in chk 0 end
        else ()
      val coiRvOpt =
        case coi of
          NONE => NONE
        | SOME cT =>
            let
              val rv = check1dF64 (ctx, "coi", cT)
              val () =
                if RealVector.length rv <> nT then
                  failMatch (ctx, "coi length must equal times length (" ^ Int.toString nT ^ ")")
                else ()
            in
              SOME rv
            end

      val total = nS * nT
      val matArr = RealArray.array (total, 0.0)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val () =
        let
          fun lp i =
            if i >= total then ()
            else
              let
                val re = RealVector.sub (cRv, 2 * i)
                val im = RealVector.sub (cRv, 2 * i + 1)
                val mag = hypot2 (re, im)
                val v = if power then mag * mag else mag
                val () =
                  if not (Real.isFinite v) then
                    failArg (ctx, "scalogram power overflows finite floating-point range")
                  else ()
              in
                RealArray.update (matArr, i, v);
                if v < !zMinR then zMinR := v else ();
                if v > !zMaxR then zMaxR := v else ();
                lp (i + 1)
              end
        in
          lp 0
        end
      val th = #theme opts
      val uLbl = Option.getOpt (unitLabel, if power then "Power" else "Magnitude")
    in
      renderRasterMatrixPanel {
        opts = opts,
        defTitle = "CWT Scalogram",
        defXLabel = "Time (s)",
        defYLabel = "Frequency (Hz)",
        unitLabel = uLbl,
        cmap = #scalogramCmap th,
        xCoords = tRv,
        yCoords = fRv,
        yAsc = fAsc,
        mat = RealArray.vector matArr,
        nRows = nS,
        nCols = nT,
        zLo = !zMinR,
        zHi = !zMaxR,
        logY = logY,
        coiOpt = coiRvOpt
      }
    end

  (* ---- 6. waveletSubbandsPlot ---- *)

  fun waveletSubbandsPlot (opts : plot_opts) {coeffs, labels} : Plot.figure =
    let
      val ctx = "FftPlot.waveletSubbandsPlot"
      val (w, h) = validateOpts (ctx, opts)
      val m = List.length coeffs
      val () =
        if m = 0 then failLen (ctx, "coeffs list must be non-empty")
        else ()
      val rvs = List.map (fn t => check1dF64 (ctx, "coeff", t)) coeffs
      val subLabels =
        case labels of
          NONE =>
            if m = 1 then ["cA0"]
            else
              let val nLevels = m - 1
              in
                List.tabulate (m, fn i =>
                  if i = 0 then "cA" ^ Int.toString nLevels
                  else "cD" ^ Int.toString (nLevels - i + 1))
              end
        | SOME ls =>
            if List.length ls <> m then
              failMatch (ctx, "labels length must match coeffs list length")
            else ls

      val th = #theme opts
      val gap = 4.0
      val panelH = Real.max (52.0, (h - gap * Real.fromInt (m - 1)) / Real.fromInt m)
      val ttlStr = Option.getOpt (#title opts, "Wavelet Subband Decomposition")
      val xLabStr = Option.getOpt (#xLabel opts, "Coefficient index")

      val panels = List.tabulate (m, fn idx =>
        let
          val rv = List.nth (rvs, idx)
          val lbl = List.nth (subLabels, idx)
          val len = RealVector.length rv
          val pts = Vector.tabulate (len, fn k => (Real.fromInt k, RealVector.sub (rv, k)))
          val col = palColor (th, idx)
          val layer =
            Plot.withColor col
              (Plot.withLineWidth 1.2
                (Plot.line pts))
          val thisTitle = if idx = 0 then ttlStr else ""
          val thisX = if idx = m - 1 then xLabStr else ""
          val p =
            Plot.withLegend Plot.LegendNone
              (applySizedOpts (w, panelH, th, thisTitle, thisX, lbl, Plot.plot2d [layer]))
        in
          Plot.single p
        end)
    in
      Plot.col gap panels
    end

  (* ---- 7. windowResponsePlot ---- *)

  fun windowResponsePlot (opts : plot_opts) {windows, nfft, floorDb} : Plot.figure =
    let
      val ctx = "FftPlot.windowResponsePlot"
      val (w, h) = validateOpts (ctx, opts)
      val () =
        if List.null windows then failArg (ctx, "windows list must be non-empty")
        else if not (Real.isFinite floorDb) orelse floorDb >= 0.0 then
          failArg (ctx, "floorDb must be finite and strictly negative")
        else ()
      val parsed = List.map (fn (name, wt) => (name, check1dF64 (ctx, "window " ^ name, wt))) windows
      val (minLen, maxLen) =
        List.foldl (fn ((_, rv), (mn, mx)) =>
          let val len = RealVector.length rv
          in (Int.min (mn, len), Int.max (mx, len)) end)
          (RealVector.length (#2 (List.hd parsed)), RealVector.length (#2 (List.hd parsed)))
          parsed
      val sameLen = (minLen = maxLen)
      val nf =
        case nfft of
          NONE =>
            let
              val eightMax = IntInf.* (IntInf.fromInt 8, IntInf.fromInt maxLen)
              val targetInf = IntInf.max (IntInf.fromInt 512, eightMax)
            in
              if IntInf.> (targetInf, #maxElements FftError.defaultLimits) then
                FftError.fail (FftError.LimitExceeded, ctx,
                  "automatic nfft exceeds default element limits")
              else Fft.nextFastLen (IntInf.toInt targetInf)
            end
        | SOME v =>
            if v < maxLen orelse v <= 0 then
              failArg (ctx, "nfft must be >= max window length (" ^ Int.toString maxLen ^ ")")
            else v

      val freqTensor = Fft.fftshift NONE (Fft.fftfreq {n = nf, d = 1.0})
      val freqRv = Tensor.toRealVector freqTensor
      val th = #theme opts

      val (timeLayers, freqLayers) =
        ListPair.unzip (List.tabulate (List.length parsed, fn idx =>
          let
            val (name, rv) = List.nth (parsed, idx)
            val len = RealVector.length rv
            val col = palColor (th, idx)
            val timePts = Vector.tabulate (len, fn k =>
              let
                val x =
                  if sameLen then Real.fromInt k
                  else if len <= 1 then 0.0
                  else Real.fromInt k / Real.fromInt (len - 1)
              in
                (x, RealVector.sub (rv, k))
              end)
            val tLayer =
              Plot.withLabel name
                (Plot.withColor col
                  (Plot.withLineWidth 1.5
                    (Plot.line timePts)))

            val padArr = RealArray.array (2 * nf, 0.0)
            val () =
              let
                fun copy i =
                  if i >= len then ()
                  else (RealArray.update (padArr, 2 * i, RealVector.sub (rv, i)); copy (i + 1))
              in copy 0 end
            val padTensor = Tensor.fromComplex128RealVector ([nf], RealArray.vector padArr)
            val spec = Fft.fftshift NONE (Fft.fft padTensor)
            val specRv = Tensor.toComplex128RealVector spec
            val mags = RealVector.tabulate (nf, fn k =>
              let
                val re = RealVector.sub (specRv, 2 * k)
                val im = RealVector.sub (specRv, 2 * k + 1)
              in
                hypot2 (re, im)
              end)
            val dcIdx = nf div 2
            val dcMag = RealVector.sub (mags, dcIdx)
            val refMag =
              if dcMag > 1.0e~15 then dcMag
              else RealVector.foldl Real.max 1.0e~300 mags
            val freqPts = Vector.tabulate (nf, fn k =>
              let
                val ratio = RealVector.sub (mags, k) / Real.max (1.0e~300, refMag)
                val db = Real.max (floorDb, toDbAmp ratio)
              in
                (RealVector.sub (freqRv, k), db)
              end)
            val fLayer =
              Plot.withLabel name
                (Plot.withColor col
                  (Plot.withLineWidth 1.4
                    (Plot.line freqPts)))
          in
            (tLayer, fLayer)
          end))

      val gap = 10.0
      val subW = Real.max (140.0, 0.5 * (w - gap))
      val leftX = if sameLen then "Sample $n$" else "Normalized sample"
      val leftTitle = Option.getOpt (#title opts, "Window Envelope")
      val rightTitle = "Frequency Response (dB)"

      val leftPlot =
        Plot.withLegend Plot.LegendBottomRight
          (applySizedOpts (subW, h, th, leftTitle, leftX, "Amplitude",
                           Plot.plot2d timeLayers))
      val rightPlot =
        Plot.withLegend Plot.LegendTopRight
          (Plot.withYLim (floorDb, 3.0)
            (Plot.withXLim (~0.5, 0.5)
              (applySizedOpts (subW, h, th, rightTitle,
                               Option.getOpt (#xLabel opts, "Normalized frequency (cycles/sample)"),
                               Option.getOpt (#yLabel opts, "Magnitude (dB)"),
                               Plot.plot2d freqLayers))))
    in
      Plot.row gap [Plot.single leftPlot, Plot.single rightPlot]
    end

  (* ---- 8. spectrum2dPlot ---- *)

  fun spectrum2dPlot (opts : plot_opts)
                     {spectrum, shifted, logMagnitude, unitLabel} : Plot.figure =
    let
      val ctx = "FftPlot.spectrum2dPlot"
      val _ = validateOpts (ctx, opts)
      val (ny, nx, _) = check2dC128 (ctx, "spectrum", spectrum)
      val sCentered = if shifted then spectrum else Fft.fftshift NONE spectrum
      val cRv = Tensor.toComplex128RealVector (Tensor.contiguous sCentered)
      val total = ny * nx
      val matArr = RealArray.array (total, 0.0)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val () =
        let
          fun lp i =
            if i >= total then ()
            else
              let
                val re = RealVector.sub (cRv, 2 * i)
                val im = RealVector.sub (cRv, 2 * i + 1)
                val mag = hypot2 (re, im)
                val v = if logMagnitude then Math.log10 (1.0 + mag) else mag
              in
                RealArray.update (matArr, i, v);
                if v < !zMinR then zMinR := v else ();
                if v > !zMaxR then zMaxR := v else ();
                lp (i + 1)
              end
        in
          lp 0
        end
      val xStart = ~(nx div 2)
      val yStart = ~(ny div 2)
      val xCoords = RealVector.tabulate (nx, fn i => Real.fromInt (xStart + i))
      val yCoords = RealVector.tabulate (ny, fn i => Real.fromInt (yStart + i))
      val th = #theme opts
      val uLbl = Option.getOpt (unitLabel, if logMagnitude then "log10(1 + |F|)" else "|F|")
    in
      renderRasterMatrixPanel {
        opts = opts,
        defTitle = "2-D Magnitude Spectrum",
        defXLabel = "$k_x$ (bins)",
        defYLabel = "$k_y$ (bins)",
        unitLabel = uLbl,
        cmap = #spectrum2dCmap th,
        xCoords = xCoords,
        yCoords = yCoords,
        yAsc = true,
        mat = RealArray.vector matArr,
        nRows = ny,
        nCols = nx,
        zLo = !zMinR,
        zHi = !zMaxR,
        logY = false,
        coiOpt = NONE
      }
    end
end
