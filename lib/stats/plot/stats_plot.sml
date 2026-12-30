(* Publication-ready statistical, survival, time-series, and ArviZ/bayesplot
   Bayesian diagnostic visualizations over `lib/stats`, `lib/plot`, and
   `lib/viz`.

   Implements: STATS_PLOT *)
structure StatsPlot :> STATS_PLOT =
struct
  structure G2 = Geom2d
  structure P = DrawPath
  structure T = Tensor

  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : StatsPlotTheme.t
  }

  val defaultOpts : plot_opts = {
    title = NONE,
    xLabel = NONE,
    yLabel = NONE,
    widthPt = 432.0,
    heightPt = 288.0,
    theme = StatsPlotTheme.publication
  }

  (* ---- Boundary Translation & Validation Helpers ---- *)

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.NotPositiveDefinite => StatsError.SingularMatrix
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.ConvergenceFailure => StatsError.ConvergenceFailure
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | MathError.Error {kind, msg, ...} =>
             let
               val sc =
                 case kind of
                   MathError.Singular => StatsError.SingularMatrix
                 | MathError.DimensionMismatch => StatsError.ShapeMismatch
                 | MathError.Budget => StatsError.LimitExceeded
                 | MathError.Precision => StatsError.ConvergenceFailure
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, msg)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Overflow => StatsError.fail (StatsError.InvalidInput, "numerical overflow")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  fun failCfg (msg : string) : 'a = StatsError.fail (StatsError.InvalidConfig, msg)
  fun failInput (msg : string) : 'a = StatsError.fail (StatsError.InvalidInput, msg)
  fun failShape (msg : string) : 'a = StatsError.fail (StatsError.ShapeMismatch, msg)
  fun failEmpty (msg : string) : 'a = StatsError.fail (StatsError.EmptyData, msg)
  fun failNonFin (msg : string) : 'a = StatsError.fail (StatsError.NonFiniteInput, msg)

  fun validateOpts (opts : plot_opts) : real * real =
    let
      val w = #widthPt opts
      val h = #heightPt opts
    in
      if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
        failCfg "plot_opts widthPt and heightPt must be finite and positive"
      else (w, h)
    end

  fun checkFiniteRv (what : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else failNonFin (what ^ " contains non-finite value")
    in
      lp 0
    end

  fun check1dF64 (what : string, t : T.f64) : RealVector.vector =
    case T.shape t of
      [n] =>
        if n <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = T.toRealVector (T.contiguous t)
          in checkFiniteRv (what, rv); rv end
    | s => failShape (what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun checkNoInfRv (what : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if Real.isFinite v orelse Real.isNan v then lp (i + 1)
            else failNonFin (what ^ " contains infinite value")
          end
    in
      lp 0
    end

  fun check1dF64AllowNan (what : string, t : T.f64) : RealVector.vector =
    case T.shape t of
      [n] =>
        if n <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = T.toRealVector (T.contiguous t)
          in checkNoInfRv (what, rv); rv end
    | s => failShape (what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun check2dF64 (what : string, t : T.f64) : int * int * RealVector.vector =
    case T.shape t of
      [n, p] =>
        if n <= 0 orelse p <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = T.toRealVector (T.contiguous t)
          in checkFiniteRv (what, rv); (n, p, rv) end
    | s => failShape (what ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun check2dF64AllowNan (what : string, t : T.f64) : int * int * RealVector.vector =
    case T.shape t of
      [n, p] =>
        if n <= 0 orelse p <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = T.toRealVector (T.contiguous t)
          in checkNoInfRv (what, rv); (n, p, rv) end
    | s => failShape (what ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun check1dI64 (what : string, t : T.i64) : Int64.int vector =
    case T.shape t of
      [n] =>
        if n <= 0 then failEmpty (what ^ " is empty")
        else T.toVector (T.contiguous t)
    | s => failShape (what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun fmtFixed (prec : int, x : real) : string =
    if Real.isNan x then "NA"
    else if not (Real.isFinite x) then (if x < 0.0 then "-Inf" else "Inf")
    else
      let
        val v = if Real.abs x < 1.0e~12 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME prec)) v
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun fmtPVal (p : real) : string =
    if not (Real.isFinite p) then "NA"
    else if p < 0.0001 then "< 0.0001"
    else fmtFixed (4, p)

  fun palColor (th : StatsPlotTheme.t, idx : int) : Color.t =
    let
      val pal = #palette th
      val n = Vector.length pal
    in
      if n = 0 then Color.black
      else Vector.sub (pal, idx mod n)
    end

  fun applyBaseOpts (opts : plot_opts, defTitle : string, defX : string, defY : string,
                     p : Plot.plot2d) : Plot.plot2d =
    let
      val (w, h) = validateOpts opts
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

  fun applySubOpts (th : StatsPlotTheme.t, w : real, h : real,
                    ttl : string, xl : string, yl : string, p : Plot.plot2d) : Plot.plot2d =
    let
      val p1 = Plot.withTheme (#plotTheme th) (Plot.withSizePt (w, h) p)
      val p2 = if String.size ttl > 0 then Plot.withTitle ttl p1 else p1
      val p3 = if String.size xl > 0 then Plot.withXLabel xl p2 else p2
      val p4 = if String.size yl > 0 then Plot.withYLabel yl p3 else p3
    in
      p4
    end

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun hasNonZeroSpan (lo : real, hi : real) : bool =
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse hi <= lo then false
    else
      let
        val span = hi - lo
        val mag = Real.max (Real.abs lo, Real.abs hi)
      in
        not (Real.isFinite span) orelse span > Real.max (1.0e~300, mag * 1.0e~12)
      end

  fun fracInRange (v : real, lo : real, hi : real) : real =
    if not (Real.isFinite v) orelse not (Real.isFinite lo) orelse not (Real.isFinite hi) then 0.0
    else
      let val span = hi - lo
      in
        if Real.isFinite span andalso span > 0.0 then
          let val d = v - lo
          in
            if Real.isFinite d then d / span
            else
              let val sc = Real.max (Real.abs lo, Real.abs hi)
              in if sc > 0.0 then (v / sc - lo / sc) / (hi / sc - lo / sc) else 0.0 end
          end
        else if hi > lo then
          let val sc = Real.max (Real.abs lo, Real.abs hi)
          in if sc > 0.0 then (v / sc - lo / sc) / (hi / sc - lo / sc) else 0.0 end
        else 0.0
      end

  fun safeCanvasSize (overrideOpt : (real * real) option, defW : real, defH : real,
                      minW : real, minH : real) : real * real =
    let
      val (cw, ch) = Option.getOpt (overrideOpt, (defW, defH))
      val w = if Real.isFinite cw then Real.max (minW, cw) else Real.max (minW, defW)
      val h = if Real.isFinite ch then Real.max (minH, ch) else Real.max (minH, defH)
    in
      (w, h)
    end

  fun safePlotBox (safeW : real, safeH : real,
                   leftM : real, rightM : real, topM : real, botM : real,
                   minW : real, minH : real)
      : {pMinX : real, pMaxX : real, pMinY : real, pMaxY : real, pW : real, pH : real} =
    let
      val pMinX = Real.max (8.0, Real.min (safeW - rightM - minW, leftM))
      val pMaxX = Real.max (pMinX + minW, safeW - rightM)
      val pMinY = Real.max (8.0, Real.min (safeH - botM - minH, topM))
      val pMaxY = Real.max (pMinY + minH, safeH - botM)
    in
      {
        pMinX = pMinX,
        pMaxX = pMaxX,
        pMinY = pMinY,
        pMaxY = pMaxY,
        pW = pMaxX - pMinX,
        pH = pMaxY - pMinY
      }
    end

  fun paddedRange (lo : real, hi : real, frac : real) : real * real =
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) then (~1.0, 1.0)
    else if not (hasNonZeroSpan (lo, hi)) then
      let
        val d = Real.max (0.5, Real.abs lo * 0.1)
        val lo' = lo - d
        val hi' = hi + d
      in
        if Real.isFinite lo' andalso Real.isFinite hi' andalso hi' > lo' then (lo', hi')
        else
          let
            val d2 = Real.max (0.5, Real.abs lo * 1.0e~6)
            val lo2 = lo - d2
            val hi2 = hi + d2
          in
            if Real.isFinite lo2 andalso Real.isFinite hi2 andalso hi2 > lo2 then (lo2, hi2)
            else (~1.0, 1.0)
          end
      end
    else
      let val span = hi - lo
      in
        if not (Real.isFinite span) then (lo, hi)
        else
          let
            val p = span * frac
            val lo' = lo - p
            val hi' = hi + p
          in
            if Real.isFinite lo' andalso Real.isFinite hi' andalso hi' > lo' then (lo', hi')
            else (lo, hi)
          end
      end

  fun minMaxRv (rv : RealVector.vector) : real * real =
    let
      val n = RealVector.length rv
      fun lp (i, lo, hi, anyF) =
        if i >= n then (if anyF then (lo, hi) else (~1.0, 1.0))
        else
          let val v = RealVector.sub (rv, i)
          in
            if not (Real.isFinite v) then lp (i + 1, lo, hi, anyF)
            else if not anyF then lp (i + 1, v, v, true)
            else lp (i + 1, Real.min (lo, v), Real.max (hi, v), true)
          end
    in
      lp (0, 0.0, 0.0, false)
    end

  fun hasSpread (rv : RealVector.vector) : bool =
    let
      val n = RealVector.length rv
      fun scan (i, lo, hi, cnt) =
        if i >= n then cnt >= 2 andalso hasNonZeroSpan (lo, hi)
        else
          let val v = RealVector.sub (rv, i)
          in
            if not (Real.isFinite v) then scan (i + 1, lo, hi, cnt)
            else if cnt = 0 then scan (i + 1, v, v, 1)
            else scan (i + 1, Real.min (lo, v), Real.max (hi, v), cnt + 1)
          end
    in
      scan (0, 0.0, 0.0, 0)
    end

  (* ---- Shared Custom Panel Drawing Primitives ---- *)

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

  fun lineSeg (p0 : G2.point, p1 : G2.point, col : Color.t, widthPt : real, dash : real list)
      : Draw.node =
    Draw.Stroke {
      contours = [[G2.SegLine (p0, p1)]],
      style = {widthPt = Real.max (0.1, widthPt), cap = P.CapRound, join = P.JoinRound, dash = dash, dashOffset = 0.0},
      paint = Draw.Solid col
    }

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

  (* O(n log n) stable bottom-up merge sort returning indices sorted by ascending score. *)
  fun sortIndicesAscBy (scoreAt : int -> real, n : int) : int vector =
    if n <= 1 then Vector.tabulate (n, fn i => i)
    else
      let
        val scores = RealVector.tabulate (n, scoreAt)
        val src = Array.tabulate (n, fn i => i)
        val tmp = Array.array (n, 0)
        fun merge (a : int array, b : int array, lo : int, mid : int, hi : int) : unit =
          let
            fun lp (i, j, k) =
              if k >= hi then ()
              else if i >= mid then
                (Array.update (b, k, Array.sub (a, j)); lp (i, j + 1, k + 1))
              else if j >= hi then
                (Array.update (b, k, Array.sub (a, i)); lp (i + 1, j, k + 1))
              else
                let
                  val idxI = Array.sub (a, i)
                  val idxJ = Array.sub (a, j)
                  val si = RealVector.sub (scores, idxI)
                  val sj = RealVector.sub (scores, idxJ)
                in
                  if si > sj then
                    (Array.update (b, k, idxJ); lp (i, j + 1, k + 1))
                  else
                    (Array.update (b, k, idxI); lp (i + 1, j, k + 1))
                end
          in
            lp (lo, mid, lo)
          end
        fun pass (a : int array, b : int array, width : int) : int array =
          if width >= n then a
          else
            let
              fun step lo =
                if lo >= n then ()
                else
                  let
                    val mid = Int.min (lo + width, n)
                    val hi = Int.min (lo + 2 * width, n)
                  in
                    merge (a, b, lo, mid, hi);
                    step (lo + 2 * width)
                  end
            in
              step 0;
              pass (b, a, width * 2)
            end
        val resArr = pass (src, tmp, 1)
      in
        Array.vector resArr
      end

  (* Shared horizontal interval/forest panel renderer for coefForestPlot, caterpillarPlot, posteriorForestPlot *)
  type interval_row = {
    label : string,
    center : real,
    innerLo : real,
    innerHi : real,
    outerLo : real option,
    outerHi : real option,
    highlight : bool
  }

  fun renderForestPanel (opts : plot_opts, defTitle : string, defX : string, defY : string,
                         refValOpt : real option, rows : interval_row vector) : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val m = Vector.length rows
      val () = if m <= 0 then failEmpty "no rows to display in forest plot" else ()
      val (xMin0, xMax0) =
        let
          fun scan (i, lo, hi) =
            if i >= m then (lo, hi)
            else
              let
                val r = Vector.sub (rows, i)
                val rLo = case #outerLo r of SOME v => Real.min (v, #innerLo r) | NONE => #innerLo r
                val rHi = case #outerHi r of SOME v => Real.max (v, #innerHi r) | NONE => #innerHi r
                val lo' = Real.min (lo, Real.min (#center r, rLo))
                val hi' = Real.max (hi, Real.max (#center r, rHi))
              in
                scan (i + 1, lo', hi')
              end
          val r0 = Vector.sub (rows, 0)
          val initLo = case refValOpt of SOME rv => Real.min (rv, #innerLo r0) | NONE => #innerLo r0
          val initHi = case refValOpt of SOME rv => Real.max (rv, #innerHi r0) | NONE => #innerHi r0
        in
          scan (0, initLo, initHi)
        end
      val (xLo, xHi) = paddedRange (xMin0, xMax0, 0.10)
      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val primCol = palColor (th, 0)
      val hiCol = #highlightColor th
      val titleStr = Option.getOpt (#title opts, defTitle)
      val xLblStr = Option.getOpt (#xLabel opts, defX)
      val yLblStr = Option.getOpt (#yLabel opts, defY)
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 140.0, 100.0)
            val titleP =
              if String.size titleStr > 0 then
                SOME (layoutText (book, pt, #titleSizePt baseTheme, SOME (safeW - 24.0), FontLayout.AlignCenter, titleStr))
              else NONE
            val xLabP =
              if String.size xLblStr > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLblStr))
              else NONE
            val yLabP =
              if String.size yLblStr > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, yLblStr))
              else NONE
            val stride = Int.max (1, m div 28)
            val maxYNameW =
              let
                fun scanLbl (i, mw) =
                  if i >= m then mw
                  else if m > 32 andalso (i mod stride <> 0) then scanLbl (i + 1, mw)
                  else
                    let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label (Vector.sub (rows, i)))
                    in scanLbl (i + 1, Real.max (mw, #widthPt p)) end
              in scanLbl (0, 24.0) end
            val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
            val leftM = 12.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0)
                        + Real.min (safeW * 0.36, maxYNameW) + 8.0
            val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0)
                       + #tickLabelSizePt pt * 1.45 + 8.0
            val rightM = 18.0
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 40.0, 30.0)
            fun xScr vx = pMinX + fracInRange (vx, xLo, xHi) * pW
            val rowH = pH / Real.fromInt m
            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
              targetCount = Int.max (3, Int.min (8, Real.round (pW / 55.0))),
              availablePt = pW, labelSizePt = #tickLabelSizePt pt
            }
            val xGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val px = xScr (#value tk)
                in
                  if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                  else [
                    if #showMajorGrid pt then
                      lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, [])
                    else Draw.Empty,
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt,
                                 0.0, fg, FontLayout.AlignCenter, #label tk)
                  ]
                end) xTicks)

            val rowNodes = List.tabulate (m, fn i =>
              let
                val r = Vector.sub (rows, i)
                val cy = pMinY + (Real.fromInt i + 0.5) * rowH
                val col = if #highlight r then hiCol else primCol
                val outerN =
                  case (#outerLo r, #outerHi r) of
                    (SOME olo, SOME ohi) =>
                      lineSeg (G2.pt (xScr olo, cy), G2.pt (xScr ohi, cy),
                               Color.withAlpha 0.65 col, 1.1, [])
                  | _ => Draw.Empty
                val innerW = if Option.isSome (#outerLo r) then 2.6 else 1.5
                val innerN =
                  lineSeg (G2.pt (xScr (#innerLo r), cy), G2.pt (xScr (#innerHi r), cy),
                           col, innerW, [])
                val capH = Real.min (3.0, 0.25 * rowH)
                val capsN =
                  if Option.isSome (#outerLo r) then Draw.Empty
                  else Draw.Group [
                    lineSeg (G2.pt (xScr (#innerLo r), cy - capH), G2.pt (xScr (#innerLo r), cy + capH), col, 1.0, []),
                    lineSeg (G2.pt (xScr (#innerHi r), cy - capH), G2.pt (xScr (#innerHi r), cy + capH), col, 1.0, [])
                  ]
                val dotN = VizLegend.markerNode (VizLegend.MarkerCircle, G2.pt (xScr (#center r), cy),
                                                 Real.min (3.5, Real.max (1.8, 0.26 * rowH)),
                                                 col, #panelBackground pt, 0.5)
                val lblN =
                  if m > 32 andalso (i mod stride <> 0) then Draw.Empty
                  else rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, cy, 0.0, fg,
                                    FontLayout.AlignRight, #label r)
                val tickY =
                  if m > 32 andalso (i mod stride <> 0) then Draw.Empty
                  else lineSeg (G2.pt (pMinX, cy), G2.pt (pMinX - 3.5, cy), fg, 0.7, [])
              in
                Draw.Group [outerN, innerN, capsN, dotN, tickY, lblN]
              end)

            val refN =
              case refValOpt of
                NONE => Draw.Empty
              | SOME rv =>
                  if rv >= xLo andalso rv <= xHi then
                    lineSeg (G2.pt (xScr rv, pMinY), G2.pt (xScr rv, pMaxY),
                             #baselineColor th, 1.0, [4.0, 3.0])
                  else Draw.Empty
            val spines = Draw.Group [
              lineSeg (G2.pt (pMinX, pMaxY), G2.pt (pMaxX, pMaxY), fg, 0.9, []),
              lineSeg (G2.pt (pMinX, pMinY), G2.pt (pMinX, pMaxY), fg, 0.9, [])
            ]
            val bg = Draw.Fill {
              contours = P.rect {minX = pMinX, minY = pMinY, maxX = pMaxX, maxY = pMaxY},
              rule = Draw.NonZero,
              paint = Draw.Solid (#panelBackground pt)
            }
            val tNode = case titleP of NONE => Draw.Empty | SOME tp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt tp, 6.0), tp, fg)
            val xLNode = case xLabP of NONE => Draw.Empty | SOME xp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 5.0), xp, fg)
            val yLNode = case yLabP of NONE => Draw.Empty | SOME yp => rotatedText (book, pt, #axisLabelSizePt pt, 6.0 + 0.5 * #heightPt yp, pMinY + 0.5 * pH, ~90.0, fg, FontLayout.AlignCenter, yLblStr)
          in
            {
              scene = {
                widthPt = safeW,
                heightPt = safeH,
                background = SOME (#background baseTheme),
                root = Draw.Group ([bg] @ xGridTicks @ [refN] @ rowNodes @ [spines, tNode, xLNode, yLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 1. regressionDiagnostics4Panel ---- *)

  fun regressionDiagnostics4Panel (opts : plot_opts) (fit : Regression.ols_fit) : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val th = #theme opts
        val fittedV = check1dF64 ("fittedValues", Regression.fittedValues fit)
        val residV = check1dF64 ("residuals", Regression.residuals fit)
        val diag = Regression.diagnostics fit
        val levV = check1dF64 ("leverage", #leverage diag)
        val studV = check1dF64 ("studentizedResid", #studentizedResid diag)
        val summ = Regression.summary fit
        val n = RealVector.length fittedV
        val pEff = Int.max (1, #rank summ)
        val subW = Real.max (140.0, 0.5 * (w - 10.0))
        val subH = Real.max (110.0, 0.5 * (h - 10.0))
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val baseCol = #baselineColor th

        val rvFPts = Vector.tabulate (n, fn i => (RealVector.sub (fittedV, i), RealVector.sub (residV, i)))
        val rvfLayers =
          [Plot.withColor baseCol (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.0))),
           Plot.withColor col0 (Plot.withFillColor col0 (Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.scatter rvFPts)))]
          @ (if n >= 8 andalso hasSpread fittedV then
               [Plot.withColor col1 (Plot.withLineWidth 1.5 (Plot.smoothLoess {span = 0.75, degree = 1, showCi95 = false} rvFPts))]
             else [])
        val p1 = applySubOpts (th, subW, subH, "Residuals vs Fitted", "Fitted values", "Residuals",
                               Plot.withLegend Plot.LegendNone (Plot.plot2d rvfLayers))

        val studVec = Vector.tabulate (n, fn i => RealVector.sub (studV, i))
        val qqLayers =
          if n >= 3 andalso hasSpread studV then
            [Plot.withColor col0 (Plot.withFillColor col0 (Plot.qqNorm {showEnvelope95 = true} studVec))]
          else
            let val pts = Vector.tabulate (n, fn i => (Real.fromInt i, RealVector.sub (studV, i)))
            in [Plot.withColor col0 (Plot.scatter pts)] end
        val p2 = applySubOpts (th, subW, subH, "Normal Q-Q", "Theoretical Quantiles", "Studentized Residuals",
                               Plot.withLegend Plot.LegendNone (Plot.plot2d qqLayers))

        val slPts = Vector.tabulate (n, fn i =>
          (RealVector.sub (fittedV, i), Math.sqrt (Real.abs (RealVector.sub (studV, i)))))
        val slLayers =
          [Plot.withColor col0 (Plot.withFillColor col0 (Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.scatter slPts)))]
          @ (if n >= 8 andalso hasSpread fittedV then
               [Plot.withColor col1 (Plot.withLineWidth 1.5 (Plot.smoothLoess {span = 0.75, degree = 1, showCi95 = false} slPts))]
             else [])
        val p3 = applySubOpts (th, subW, subH, "Scale-Location", "Fitted values", "sqrt(|Studentized Resid|)",
                               Plot.withLegend Plot.LegendNone (Plot.plot2d slLayers))

        val rlPts = Vector.tabulate (n, fn i => (RealVector.sub (levV, i), RealVector.sub (studV, i)))
        val (hMin, hMax) = minMaxRv levV
        val (_, rMax) = minMaxRv (RealVector.map Real.abs studV)
        val cooksLayers =
          let
            val hCapMax = Real.min (0.98, Real.max (0.0, hMax))
            val hStart = Real.max (Real.max (1.0e~4, hMin), 0.005 * hCapMax)
            val hEnd = Real.min (0.98, Real.max (hStart + 0.05, hCapMax * 1.05))
            val nCookPts = 64
            fun mkCook (dVal : real, sign : real) =
              let
                val pts = Vector.tabulate (nCookPts, fn k =>
                  let
                    val t = Real.fromInt k / Real.fromInt (nCookPts - 1)
                    val hh = Real.max (1.0e~6, Real.min (0.999999, hStart + t * (hEnd - hStart)))
                    val ratio = (1.0 - hh) / hh
                    val r = sign * Math.sqrt (Real.max (0.0, dVal * Real.fromInt pEff * ratio))
                  in (hh, r) end)
              in
                Plot.withColor (#divergenceColor th)
                  (Plot.withDash [3.0, 2.5]
                    (Plot.withLineWidth 0.9
                      (Plot.line pts)))
              end
          in
            if hEnd > hStart andalso hStart < 0.98 andalso rMax > 0.0 then
              [mkCook (0.5, 1.0), mkCook (0.5, ~1.0), mkCook (1.0, 1.0), mkCook (1.0, ~1.0)]
            else []
          end
        val rlLayers =
          [Plot.withColor baseCol (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.0))),
           Plot.withColor baseCol (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.vline 0.0)))]
          @ cooksLayers
          @ [Plot.withColor col0 (Plot.withFillColor col0 (Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.scatter rlPts)))]
        val yBound =
          let val scaled = rMax * 1.15
          in if Real.isFinite scaled then Real.max (2.5, scaled) else Real.max (2.5, rMax) end
        val p4 =
          Plot.withYLim (~yBound, yBound)
            (applySubOpts (th, subW, subH, "Residuals vs Leverage", "Leverage", "Studentized Residuals",
                           Plot.withLegend Plot.LegendNone (Plot.plot2d rlLayers)))

        val g = Plot.grid {rows = 2, cols = 2, gapPt = 10.0}
          [Plot.single p1, Plot.single p2, Plot.single p3, Plot.single p4]
      in
        case #title opts of
          NONE => VizFigure.withTitle "Regression Diagnostics" g
        | SOME t => if String.size t > 0 then VizFigure.withTitle t g else g
      end)

  (* ---- 2. coefForestPlot ---- *)

  fun coefForestPlot (opts : plot_opts) {rows, dropIntercept, nullValue} : Plot.figure =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite nullValue) then failNonFin "nullValue must be finite" else ()
        fun isIntercept (s : string) =
          s = "(Intercept)" orelse s = "Intercept" orelse s = "intercept"
        val filtered =
          let
            fun lp (i, acc) =
              if i >= Vector.length rows then List.rev acc
              else
                let val r = Vector.sub (rows, i)
                in
                  if #aliased r then lp (i + 1, acc)
                  else if dropIntercept andalso isIntercept (#name r) then lp (i + 1, acc)
                  else
                    let
                      val () =
                        if not (Real.isFinite (#estimate r) andalso Real.isFinite (#ciLo r)
                                andalso Real.isFinite (#ciHi r)) then
                          failNonFin ("non-finite coefficient row for " ^ #name r)
                        else ()
                      val row : interval_row = {
                        label = #name r,
                        center = #estimate r,
                        innerLo = #ciLo r,
                        innerHi = #ciHi r,
                        outerLo = NONE,
                        outerHi = NONE,
                        highlight = #pValue r < 0.05
                      }
                    in
                      lp (i + 1, row :: acc)
                    end
                end
          in
            Vector.fromList (lp (0, []))
          end
      in
        renderForestPanel (opts, "Coefficient Forest Plot", "Estimate (95% CI)", "", SOME nullValue, filtered)
      end)

  (* ---- 3. caterpillarPlot ---- *)

  fun caterpillarPlot (opts : plot_opts) {block : MixedEffects.random_effect_block, colIdx, zCrit, maxDisplay}
      : Plot.figure =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite zCrit) orelse zCrit <= 0.0 then
            failCfg "caterpillarPlot zCrit must be finite and > 0"
          else ()
        val () =
          case maxDisplay of
            NONE => ()
          | SOME md => if md < 1 then failCfg "maxDisplay must be >= 1" else ()
        val (nG, qk, estV) = check2dF64 ("block.estimates", #estimates block)
        val (nGc, qkc, cvV) = check2dF64 ("block.condVar", #condVar block)
        val grpLbls = check1dI64 ("block.groupLabels", #groupLabels block)
        val () =
          if nG <> nGc orelse qk <> qkc orelse Vector.length grpLbls <> nG then
            failShape "random_effect_block estimates, condVar, and groupLabels shapes mismatch"
          else if colIdx < 0 orelse colIdx >= qk then
            failInput "caterpillarPlot colIdx out of range"
          else ()
        val order = sortIndicesAscBy (fn i => RealVector.sub (estV, i * qk + colIdx), nG)
        val showN = case maxDisplay of NONE => nG | SOME md => Int.min (nG, md)
        val colNm =
          if colIdx < Vector.length (#colNames block) then Vector.sub (#colNames block, colIdx)
          else "col" ^ Int.toString colIdx
        val rows = Vector.tabulate (showN, fn pos =>
          let
            val srcPos =
              if showN = nG then pos
              else IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt pos, IntInf.fromInt (nG - 1)),
                                             IntInf.fromInt (Int.max (1, showN - 1))))
            val i = Vector.sub (order, srcPos)
            val est = RealVector.sub (estV, i * qk + colIdx)
            val v = Real.max (0.0, RealVector.sub (cvV, i * qk + colIdx))
            val hw = zCrit * Math.sqrt v
            val lo = est - hw
            val hi = est + hw
          in
            {
              label = Int64.toString (Vector.sub (grpLbls, i)),
              center = est,
              innerLo = lo,
              innerHi = hi,
              outerLo = NONE,
              outerHi = NONE,
              highlight = lo > 0.0 orelse hi < 0.0
            }
          end)
      in
        renderForestPanel (opts,
          "Random Effects: " ^ #termName block ^ " (" ^ colNm ^ ")",
          "Conditional mode (BLUP)", "Group", SOME 0.0, rows)
      end)

  (* ---- 4. gamSmoothPlot ---- *)

  fun gamSmoothPlot (opts : plot_opts)
                    {fit, smoothIdx, xGrid, xParametricNew, otherSmooths, rugX, zCrit} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val () =
          if not (Real.isFinite zCrit) orelse zCrit <= 0.0 then
            failCfg "gamSmoothPlot zCrit must be finite and > 0"
          else ()
        val gxV = check1dF64 ("xGrid", xGrid)
        val m = RealVector.length gxV
        val () = if m < 2 then failInput "xGrid must contain at least 2 points" else ()
        val sTab = Gam.smoothTable fit
        val nSmooths = Vector.length sTab
        val () =
          if smoothIdx < 0 orelse smoothIdx >= nSmooths then
            failInput "gamSmoothPlot smoothIdx out of range"
          else ()
        val smoothNew =
          case otherSmooths of
            NONE =>
              if nSmooths <> 1 then
                failShape "otherSmooths must be provided when GAM has more than 1 smooth term"
              else [Gam.PredVec xGrid]
          | SOME lst =>
              let val lstV = Vector.fromList lst
              in
                if Vector.length lstV = nSmooths then
                  List.tabulate (nSmooths, fn i => if i = smoothIdx then Gam.PredVec xGrid else Vector.sub (lstV, i))
                else if Vector.length lstV = nSmooths - 1 then
                  let
                    fun ins (i, rest) =
                      if i = nSmooths then []
                      else if i = smoothIdx then Gam.PredVec xGrid :: ins (i + 1, rest)
                      else (case rest of h0 :: t => h0 :: ins (i + 1, t) | [] => [])
                  in ins (0, lst) end
                else
                  failShape "otherSmooths length must be nSmooths or nSmooths - 1"
              end

        val {value = valT, se = seT} = Gam.predictGam fit {
          xParametricNew = xParametricNew,
          smoothNew = smoothNew,
          offsetNew = NONE,
          kind = "link"
        }
        val valV = check1dF64 ("predicted", valT)
        val seV = check1dF64 ("se", seT)
        val () =
          if RealVector.length valV <> m orelse RealVector.length seV <> m then
            failShape "GAM prediction length does not match xGrid"
          else ()
        val order = sortIndicesAscBy (fn i => RealVector.sub (gxV, i), m)
        val bandRows = Vector.tabulate (m, fn pos =>
          let
            val i = Vector.sub (order, pos)
            val yv = RealVector.sub (valV, i)
            val hw = zCrit * Real.max (0.0, RealVector.sub (seV, i))
          in
            {x = RealVector.sub (gxV, i), yLo = yv - hw, yHi = yv + hw}
          end)
        val linePts = Vector.tabulate (m, fn pos =>
          let val i = Vector.sub (order, pos)
          in (RealVector.sub (gxV, i), RealVector.sub (valV, i)) end)
        val sRow = Vector.sub (sTab, smoothIdx)
        val th = #theme opts
        val col = palColor (th, 0)
        val rugLayers =
          case rugX of
            NONE => []
          | SOME rt =>
              let
                val rv = check1dF64 ("rugX", rt)
                val yMinBand = Vector.foldl (fn (r, mn) => Real.min (mn, #yLo r)) (#yLo (Vector.sub (bandRows, 0))) bandRows
                val pts = Vector.tabulate (RealVector.length rv, fn i => (RealVector.sub (rv, i), yMinBand))
              in
                [Plot.withColor (#baselineColor th)
                  (Plot.withMarker (Plot.MarkerPlus, 2.2)
                    (Plot.scatter pts))]
              end
        val layers =
          [Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.0))),
           Plot.withLabel "CI band" (Plot.withColor col (Plot.withFillColor col (Plot.withOpacity (#ciFillAlpha th) (Plot.ribbon bandRows)))),
           Plot.withLabel (#name sRow ^ " (edf=" ^ fmtFixed (2, #edf sRow) ^ ")")
             (Plot.withColor col (Plot.withLineWidth 2.0 (Plot.line linePts)))]
          @ rugLayers
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "GAM Smooth: " ^ #name sRow, "x", "Partial Effect (link)", Plot.plot2d layers))
      in
        Plot.single p
      end)

  (* ---- 5. eventStudyPlot ---- *)

  fun eventStudyPlot (opts : plot_opts) (res : Causal.event_study_result) : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val perV = #periods res
        val estV = #estimates res
        val loV = #ciLo res
        val hiV = #ciHi res
        val m = Vector.length perV
        val () =
          if m <= 0 then failEmpty "eventStudyPlot periods is empty"
          else if RealVector.length estV <> m orelse RealVector.length loV <> m orelse RealVector.length hiV <> m then
            failShape "eventStudyPlot vector lengths mismatch"
          else ()
        val () = (checkFiniteRv ("estimates", estV); checkFiniteRv ("ciLo", loV); checkFiniteRv ("ciHi", hiV))
        val order = sortIndicesAscBy (fn i => Real.fromInt (Vector.sub (perV, i)), m)
        val ebRows = Vector.tabulate (m, fn pos =>
          let
            val i = Vector.sub (order, pos)
            val lo = RealVector.sub (loV, i)
            val hi = RealVector.sub (hiV, i)
          in
            {
              x = Real.fromInt (Vector.sub (perV, i)),
              y = RealVector.sub (estV, i),
              yLo = Real.min (lo, hi),
              yHi = Real.max (lo, hi)
            }
          end)
        val th = #theme opts
        val col = palColor (th, 0)
        val refX = Real.fromInt (#refPeriod res) + 0.5
        val preP = #pValue (#preTrendTest res)
        val defTitle = "Event Study (pre-trend p = " ^ fmtPVal preP ^ ")"
        val layers = [
          Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.0))),
          Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.vline refX))),
          Plot.withLabel "ATT estimate"
            (Plot.withColor col
              (Plot.withFillColor col
                (Plot.withMarker (Plot.MarkerCircle, 3.2)
                  (Plot.withLineWidth 1.5
                    (Plot.errorBars ebRows))))),
          Plot.withColor col
            (Plot.withOpacity 0.55
              (Plot.withLineWidth 1.2
                (Plot.line (Vector.tabulate (m, fn pos =>
                  let val i = Vector.sub (order, pos)
                  in (Real.fromInt (Vector.sub (perV, i)), RealVector.sub (estV, i)) end)))))
        ]
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, defTitle, "Event time (relative to treatment)", "Estimate", Plot.plot2d layers))
      in
        Plot.single p
      end)

  (* ---- 6. rddPlot ---- *)

  fun rddPlot (opts : plot_opts) {y, running, cutoff, result : Causal.rdd_result, nBins} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val () =
          if not (Real.isFinite cutoff) then failNonFin "cutoff must be finite"
          else if nBins < 2 orelse nBins > 200 then failCfg "rddPlot nBins must be in [2, 200]"
          else ()
        val yv = check1dF64 ("y", y)
        val rv = check1dF64 ("running", running)
        val n = RealVector.length yv
        val () = if RealVector.length rv <> n then failShape "y and running lengths mismatch" else ()

        val (rMin, rMax) = minMaxRv rv
        fun binSide (isRight : bool) : (real * real) list =
          let
            val lo = if isRight then cutoff else rMin
            val hi = if isRight then rMax else cutoff
          in
            if not (hasNonZeroSpan (lo, hi)) then []
            else
              let
                val sums = RealArray.array (nBins, 0.0)
                val xSums = RealArray.array (nBins, 0.0)
                val cnts = Array.array (nBins, 0)
                val nBinsR = Real.fromInt nBins
                fun acc i =
                  if i >= n then ()
                  else
                    let
                      val rx = RealVector.sub (rv, i)
                      val inSide = if isRight then rx >= cutoff else rx < cutoff
                    in
                      if inSide then
                        let
                          val scaled = clamp01 (fracInRange (rx, lo, hi)) * nBinsR
                          val b = Int.max (0, Int.min (nBins - 1, Real.floor scaled))
                        in
                          RealArray.update (sums, b, RealArray.sub (sums, b) + RealVector.sub (yv, i));
                          RealArray.update (xSums, b, RealArray.sub (xSums, b) + rx);
                          Array.update (cnts, b, Array.sub (cnts, b) + 1)
                        end
                      else ();
                      acc (i + 1)
                    end
                val () = acc 0
                fun collect (b, out) =
                  if b >= nBins then List.rev out
                  else
                    let val c = Array.sub (cnts, b)
                    in
                      if c > 0 then
                        collect (b + 1, (RealArray.sub (xSums, b) / Real.fromInt c,
                                         RealArray.sub (sums, b) / Real.fromInt c) :: out)
                      else collect (b + 1, out)
                    end
              in
                collect (0, [])
              end
          end

        fun fitSide (isRight : bool) : (real * real) vector =
          let
            val spanAll = rMax - rMin
            val bw =
              if Real.isFinite (#bandwidth result) andalso #bandwidth result > 0.0 then #bandwidth result
              else if Real.isFinite spanAll andalso spanAll > 0.0 then 0.5 * spanAll
              else 1.0
            val pts =
              let
                fun lp (i, acc) =
                  if i >= n then acc
                  else
                    let
                      val rx = RealVector.sub (rv, i)
                      val inSide = if isRight then rx >= cutoff else rx < cutoff
                      val u = Real.abs (rx - cutoff) / bw
                    in
                      if inSide andalso Real.isFinite u andalso u <= 1.0 then
                        lp (i + 1, (rx - cutoff, RealVector.sub (yv, i), 1.0 - u) :: acc)
                      else lp (i + 1, acc)
                    end
              in lp (0, []) end
            val sw = List.foldl (fn ((_, _, w), s) => s + w) 0.0 pts
          in
            if List.length pts < 2 orelse not (Real.isFinite sw) orelse sw <= 0.0 then Vector.fromList []
            else
              let
                val mx = List.foldl (fn ((dx, _, w), s) => s + w * dx) 0.0 pts / sw
                val my = List.foldl (fn ((_, yy, w), s) => s + w * yy) 0.0 pts / sw
                val sxx = List.foldl (fn ((dx, _, w), s) => s + w * (dx - mx) * (dx - mx)) 0.0 pts
                val sxy = List.foldl (fn ((dx, yy, w), s) => s + w * (dx - mx) * (yy - my)) 0.0 pts
                val slope = if Real.isFinite sxx andalso sxx > 0.0 andalso Real.isFinite (sxy / sxx) then sxy / sxx else 0.0
                val icept = my - slope * mx
                val x0 = if isRight then cutoff else Real.max (rMin, cutoff - bw)
                val x1 = if isRight then Real.min (rMax, cutoff + bw) else cutoff
                val y0 = icept + slope * (x0 - cutoff)
                val y1 = icept + slope * (x1 - cutoff)
              in
                if Real.isFinite y0 andalso Real.isFinite y1 then
                  Vector.fromList [(x0, y0), (x1, y1)]
                else Vector.fromList []
              end
          end

        val binLeft = Vector.fromList (binSide false)
        val binRight = Vector.fromList (binSide true)
        val fitLeft = fitSide false
        val fitRight = fitSide true
        val th = #theme opts
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val defTitle = "RDD Plot (tau = " ^ fmtFixed (3, #estimate result) ^
                       ", robust p = " ^ fmtPVal (#robustPValue result) ^ ")"
        val layers =
          [Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 1.0 (Plot.vline cutoff)))]
          @ (if Vector.length binLeft > 0 then
               [Plot.withLabel "Left bin means"
                 (Plot.withColor col0 (Plot.withFillColor col0 (Plot.withMarker (Plot.MarkerCircle, 3.0) (Plot.scatter binLeft))))]
             else [])
          @ (if Vector.length binRight > 0 then
               [Plot.withLabel "Right bin means"
                 (Plot.withColor col1 (Plot.withFillColor col1 (Plot.withMarker (Plot.MarkerSquare, 3.0) (Plot.scatter binRight))))]
             else [])
          @ (if Vector.length fitLeft >= 2 then
               [Plot.withColor col0 (Plot.withLineWidth 2.0 (Plot.line fitLeft))]
             else [])
          @ (if Vector.length fitRight >= 2 then
               [Plot.withColor col1 (Plot.withLineWidth 2.0 (Plot.line fitRight))]
             else [])
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, defTitle, "Running variable", "Outcome", Plot.plot2d layers))
      in
        Plot.single p
      end)

  (* ---- 7. kaplanMeierPlot ---- *)

  fun stepRibbonRows (times : RealVector.vector, lo : RealVector.vector, hi : RealVector.vector,
                      initY : real) : {x : real, yLo : real, yHi : real} vector =
    let
      val m = RealVector.length times
      val nan = 0.0 / 0.0
      val acc = ref ([] : {x : real, yLo : real, yHi : real} list)
      val prevLo = ref initY
      val prevHi = ref initY
      val () =
        if m > 0 andalso RealVector.sub (times, 0) > 0.0 then
          acc := [{x = 0.0, yLo = initY, yHi = initY}]
        else ()
      fun lp i =
        if i >= m then ()
        else
          let
            val ti = RealVector.sub (times, i)
            val l0 = RealVector.sub (lo, i)
            val h0 = RealVector.sub (hi, i)
            val (l, h) =
              if Real.isFinite l0 andalso Real.isFinite h0 then
                let
                  val cl = clamp01 l0
                  val ch = clamp01 h0
                in
                  (Real.min (cl, ch), Real.max (cl, ch))
                end
              else (nan, nan)
          in
            if i > 0 orelse ti > 0.0 then
              acc := {x = ti, yLo = !prevLo, yHi = !prevHi} :: !acc
            else ();
            acc := {x = ti, yLo = l, yHi = h} :: !acc;
            prevLo := l;
            prevHi := h;
            lp (i + 1)
          end
      val () = lp 0
    in
      Vector.fromList (List.rev (!acc))
    end

  fun kaplanMeierPlot (opts : plot_opts)
                      {curves, showCi, showCensorTicks, pValue, showRiskTable} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val () = if List.null curves then failEmpty "kaplanMeierPlot curves list is empty" else ()
        val () =
          case pValue of
            NONE => ()
          | SOME pv =>
              if not (Real.isFinite pv) orelse pv < 0.0 orelse pv > 1.0 then
                failInput "pValue must lie in [0, 1]"
              else ()
        val th = #theme opts
        val curvesV = Vector.fromList curves
        val nCurves = Vector.length curvesV

        val parsedV = Vector.tabulate (nCurves, fn ci =>
          let
            val (lbl, km : Survival.km_fit) = Vector.sub (curvesV, ci)
            val tv = check1dF64 ("km.times", #times km)
            val sv = check1dF64 ("km.survival", #survival km)
            val loV = check1dF64AllowNan ("km.ciLo", #ciLo km)
            val hiV = check1dF64AllowNan ("km.ciHi", #ciHi km)
            val nrV = check1dF64 ("km.nRisk", #nRisk km)
            val ncV = check1dF64 ("km.nCensor", #nCensor km)
            val m = RealVector.length tv
            val () =
              if RealVector.length sv <> m orelse RealVector.length loV <> m orelse
                 RealVector.length hiV <> m orelse RealVector.length nrV <> m orelse
                 RealVector.length ncV <> m then
                failShape "km_fit vector lengths mismatch"
              else ()
          in
            (lbl, km, tv, sv, loV, hiV, nrV, ncV)
          end)

        val maxT = Vector.foldl (fn ((_, _, tv, _, _, _, _, _), mx) =>
          let val (_, hi) = minMaxRv tv
          in Real.max (mx, hi) end) 1.0 parsedV
        val tHi =
          if maxT <= 0.0 then 1.0
          else if Real.isFinite (maxT * 1.04) then maxT * 1.04
          else maxT

        val layers = List.concat (List.tabulate (nCurves, fn ci =>
          let
            val (lbl, _, tv, sv, loV, hiV, _, ncV) = Vector.sub (parsedV, ci)
            val m = RealVector.length tv
            val col = palColor (th, ci)
            val stepPts =
              let
                val basePts = List.tabulate (m, fn i => (RealVector.sub (tv, i), RealVector.sub (sv, i)))
              in
                if m > 0 andalso RealVector.sub (tv, 0) > 0.0 then
                  Vector.fromList ((0.0, 1.0) :: basePts)
                else Vector.fromList basePts
              end
            val ciLayer =
              if not showCi then []
              else
                [Plot.withColor col
                  (Plot.withFillColor col
                    (Plot.withOpacity (#ciFillAlpha th)
                      (Plot.ribbon (stepRibbonRows (tv, loV, hiV, 1.0)))))]
            val stepLayer =
              [Plot.withLabel lbl
                (Plot.withColor col
                  (Plot.withLineWidth 1.8
                    (Plot.step stepPts)))]
            val censorLayer =
              if not showCensorTicks then []
              else
                let
                  fun collect (i, acc) =
                    if i >= m then Vector.fromList (List.rev acc)
                    else if RealVector.sub (ncV, i) > 0.0 then
                      collect (i + 1, (RealVector.sub (tv, i), RealVector.sub (sv, i)) :: acc)
                    else collect (i + 1, acc)
                  val cPts = collect (0, [])
                in
                  if Vector.length cPts = 0 then []
                  else
                    [Plot.withColor col
                      (Plot.withMarker (Plot.MarkerPlus, 3.0)
                        (Plot.scatter cPts))]
                end
          in
            ciLayer @ stepLayer @ censorLayer
          end))

        val pValLayer =
          case pValue of
            NONE => []
          | SOME pv =>
              [Plot.withColor (#foreground (#base (#plotTheme th)))
                (Plot.textAnnot {x = 0.05 * tHi, y = 0.12, text = "Log-rank p = " ^ fmtPVal pv})]

        val mainH = if showRiskTable then Real.max (100.0, h * 0.72) else h
        val tableH = Real.max (52.0, h - mainH - 6.0)
        val mainPlot =
          Plot.withXLim (0.0, tHi)
            (Plot.withYLim (0.0, 1.04)
              (Plot.withLegend (if nCurves > 1 then Plot.LegendTopRight else Plot.LegendNone)
                (applySubOpts (th, w, mainH,
                  Option.getOpt (#title opts, "Kaplan-Meier Survival Curve"),
                  if showRiskTable then "" else Option.getOpt (#xLabel opts, "Time"),
                  Option.getOpt (#yLabel opts, "Survival probability"),
                  Plot.plot2d (layers @ pValLayer)))))
      in
        if not showRiskTable then Plot.single mainPlot
        else
          let
            val pt = #plotTheme th
            val baseTheme = #base pt
            val fg = #foreground baseTheme
            val xLblStr = Option.getOpt (#xLabel opts, "Time")
            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = 0.0, maxVal = tHi,
              targetCount = 6, availablePt = Real.max (80.0, w - 90.0),
              labelSizePt = #tickLabelSizePt pt
            }
            val majorTicks = List.filter (fn tk => #major tk andalso #value tk >= 0.0 andalso #value tk <= tHi) xTicks
            fun fmtRiskVal (v : real) : string =
              let val nonNeg = Real.max (0.0, v)
              in
                if not (Real.isFinite nonNeg) then "0"
                else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME 0)) nonNeg)
              end
            fun atRiskStrAt (km : Survival.km_fit, tv : RealVector.vector, nrV : RealVector.vector, tq : real) : string =
              let
                val m = RealVector.length tv
                fun lp i =
                  if i >= m then "0"
                  else if RealVector.sub (tv, i) >= tq then fmtRiskVal (RealVector.sub (nrV, i))
                  else lp (i + 1)
              in
                if tq <= 0.0 then
                  if m > 0 andalso RealVector.sub (tv, 0) <= 0.0 then
                    fmtRiskVal (RealVector.sub (nrV, 0))
                  else Int.toString (#nTotal km)
                else lp 0
              end
            val riskPanel = VizFigure.makePanel {
              sizePt = (w, tableH),
              render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
                let
                  val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, tableH, 140.0, 46.0)
                  val maxArmW = Vector.foldl (fn ((lbl, _, _, _, _, _, _, _), mw) =>
                    let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, lbl)
                    in Real.max (mw, #widthPt p) end) 30.0 parsedV
                  val leftM = 12.0 + Real.min (safeW * 0.28, maxArmW) + 8.0
                  val rightM = 14.0
                  val pMinX = Real.max (8.0, Real.min (safeW - rightM - 40.0, leftM))
                  val pMaxX = Real.max (pMinX + 40.0, safeW - rightM)
                  val pW = pMaxX - pMinX
                  val topY = 14.0
                  val botM = if String.size xLblStr > 0 then #axisLabelSizePt pt + 8.0 else 6.0
                  val availH = Real.max (18.0, safeH - topY - botM)
                  val rowH = availH / Real.fromInt nCurves
                  val hdrNode = rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, 7.0,
                                             0.0, #mutedForeground baseTheme, FontLayout.AlignRight, "At risk")
                  val rowNodes = List.concat (List.tabulate (nCurves, fn ci =>
                    let
                      val (lbl, km, tv, _, _, _, nrV, _) = Vector.sub (parsedV, ci)
                      val cy = topY + (Real.fromInt ci + 0.5) * rowH
                      val col = palColor (th, ci)
                      val armTxt = rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, cy,
                                                0.0, col, FontLayout.AlignRight, lbl)
                      val counts = List.map (fn tk =>
                        let
                          val px = pMinX + fracInRange (#value tk, 0.0, tHi) * pW
                          val cntStr = atRiskStrAt (km, tv, nrV, #value tk)
                        in
                          rotatedText (book, pt, #tickLabelSizePt pt, px, cy,
                                       0.0, fg, FontLayout.AlignCenter, cntStr)
                        end) majorTicks
                    in
                      armTxt :: counts
                    end))
                  val xLNode =
                    if String.size xLblStr > 0 then
                      let val xp = layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLblStr)
                      in textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 3.0), xp, fg) end
                    else Draw.Empty
                in
                  {
                    scene = {
                      widthPt = safeW,
                      heightPt = safeH,
                      background = SOME (#background baseTheme),
                      root = Draw.Group (hdrNode :: xLNode :: rowNodes)
                    },
                    nextTag = nextTag,
                    payload = NONE
                  }
                end
            }
          in
            Plot.col 6.0 [Plot.single mainPlot, VizFigure.single riskPanel]
          end
      end)

  (* ---- 8. competingRisksPlot ---- *)

  fun competingRisksPlot (opts : plot_opts) {fit : Survival.aalen_johansen_fit, causeNames, showCi}
      : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val tv = check1dF64 ("aj.times", #times fit)
        val causesV = check1dI64 ("aj.causes", #causes fit)
        val (m, kCauses, cifV) = check2dF64 ("aj.cif", #cif fit)
        val (mLo, kLo, loV) = check2dF64AllowNan ("aj.ciLo", #ciLo fit)
        val (mHi, kHi, hiV) = check2dF64AllowNan ("aj.ciHi", #ciHi fit)
        val () =
          if RealVector.length tv <> m orelse Vector.length causesV <> kCauses orelse
             mLo <> m orelse kLo <> kCauses orelse mHi <> m orelse kHi <> kCauses then
            failShape "aalen_johansen_fit tensor shapes mismatch"
          else ()
        val names =
          case causeNames of
            NONE => Vector.tabulate (kCauses, fn c => "Cause " ^ Int64.toString (Vector.sub (causesV, c)))
          | SOME v =>
              if Vector.length v <> kCauses then
                failShape "causeNames length does not match number of causes"
              else v
        val th = #theme opts
        val (_, maxT) = minMaxRv tv
        val tHi = if maxT <= 0.0 then 1.0 else maxT * 1.04

        val layers = List.concat (List.tabulate (kCauses, fn c =>
          let
            val col = palColor (th, c)
            val cifC = RealVector.tabulate (m, fn i => RealVector.sub (cifV, i * kCauses + c))
            val loC = RealVector.tabulate (m, fn i => RealVector.sub (loV, i * kCauses + c))
            val hiC = RealVector.tabulate (m, fn i => RealVector.sub (hiV, i * kCauses + c))
            val stepPts =
              let
                val basePts = List.tabulate (m, fn i => (RealVector.sub (tv, i), RealVector.sub (cifC, i)))
              in
                if m > 0 andalso RealVector.sub (tv, 0) > 0.0 then
                  Vector.fromList ((0.0, 0.0) :: basePts)
                else Vector.fromList basePts
              end
            val ciLayer =
              if not showCi then []
              else
                [Plot.withColor col
                  (Plot.withFillColor col
                    (Plot.withOpacity (#ciFillAlpha th)
                      (Plot.ribbon (stepRibbonRows (tv, loC, hiC, 0.0)))))]
            val stepLayer =
              [Plot.withLabel (Vector.sub (names, c))
                (Plot.withColor col
                  (Plot.withLineWidth 1.8
                    (Plot.step stepPts)))]
          in
            ciLayer @ stepLayer
          end))
        val p =
          Plot.withXLim (0.0, tHi)
            (Plot.withYLim (0.0, 1.04)
              (Plot.withLegend Plot.LegendTopLeft
                (applyBaseOpts (opts, "Competing Risks Cumulative Incidence",
                                "Time", "Cumulative incidence", Plot.plot2d layers))))
      in
        Plot.single p
      end)

  (* ---- 9. schoenfeldPlot ---- *)

  fun schoenfeldPlot (opts : plot_opts) {zph : Survival.cox_zph_result, varIdx, showSmooth} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val rows = #rows zph
        val pCount = Vector.length rows
        val () =
          if pCount <= 0 then failEmpty "cox_zph_result rows is empty"
          else if varIdx < 0 orelse varIdx >= pCount then
            failInput "schoenfeldPlot varIdx out of range"
          else ()
        val ttV = check1dF64 ("zph.transformedTimes", #transformedTimes zph)
        val (nEv, pMat, schV) = check2dF64 ("zph.scaledSchoenfeld", #scaledSchoenfeld zph)
        val () =
          if RealVector.length ttV <> nEv orelse pMat <> pCount then
            failShape "cox_zph_result shapes mismatch"
          else ()
        val row = Vector.sub (rows, varIdx)
        val pts = Vector.tabulate (nEv, fn i =>
          (RealVector.sub (ttV, i), RealVector.sub (schV, i * pCount + varIdx)))
        val th = #theme opts
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val smoothLayers =
          if not showSmooth then []
          else if nEv >= 8 andalso hasSpread ttV then
            [Plot.withLabel "LOESS smooth"
              (Plot.withColor col1 (Plot.withLineWidth 1.8 (Plot.smoothLoess {span = 0.75, degree = 1, showCi95 = true} pts)))]
          else if nEv >= 3 andalso hasSpread ttV then
            [Plot.withLabel "Linear fit"
              (Plot.withColor col1 (Plot.withLineWidth 1.8 (Plot.smoothOls {showCi95 = true} pts)))]
          else []
        val defTitle = "Schoenfeld Residuals: " ^ #name row ^
                       " (rho = " ^ fmtFixed (3, #rho row) ^ ", p = " ^ fmtPVal (#pValue row) ^ ")"
        val layers =
          [Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.0))),
           Plot.withLabel "Scaled Schoenfeld"
             (Plot.withColor col0 (Plot.withFillColor col0 (Plot.withMarker (Plot.MarkerCircle, 2.8) (Plot.scatter pts))))]
          @ smoothLayers
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, defTitle, "Transformed time", "Beta(t)", Plot.plot2d layers))
      in
        Plot.single p
      end)

  (* ---- 10. correlogramPlot ---- *)

  fun renderCorrelogramPanel (th : StatsPlotTheme.t, w : real, h : real,
                              title : string, xLabel : string, yLabel : string,
                              startLag : int, vals : RealVector.vector,
                              loV : RealVector.vector, hiV : RealVector.vector) : VizFigure.panel =
    let
      val m = RealVector.length vals
      val (vMin0, vMax0) =
        let
          fun lp (i, a, b) =
            if i >= m then (a, b)
            else
              let
                val v = RealVector.sub (vals, i)
                val l = RealVector.sub (loV, i)
                val u = RealVector.sub (hiV, i)
              in
                lp (i + 1, Real.min (a, Real.min (v, l)), Real.max (b, Real.max (v, u)))
              end
        in lp (0, ~0.25, 1.0) end
      val (yLo, yHi) = paddedRange (Real.max (~1.05, vMin0), Real.min (1.05, vMax0), 0.06)
      val xLo = Real.fromInt startLag - 0.6
      val xHi = Real.fromInt (startLag + m - 1) + 0.6
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val stemCol = palColor (th, 0)
      val bandCol = palColor (th, 1)
    in
      VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 140.0, 80.0)
            val titleP =
              if String.size title > 0 then
                SOME (layoutText (book, pt, #titleSizePt baseTheme, SOME (safeW - 24.0), FontLayout.AlignCenter, title))
              else NONE
            val xLabP =
              if String.size xLabel > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLabel))
              else NONE
            val yLabP =
              if String.size yLabel > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, yLabel))
              else NONE
            val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
            val estH = Real.max (35.0, safeH - topM - 42.0)
            val yTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = yLo, maxVal = yHi,
              targetCount = Int.max (3, Int.min (6, Real.round (estH / 30.0))),
              availablePt = estH, labelSizePt = #tickLabelSizePt pt
            }
            val maxYT = List.foldl (fn (tk, mw) =>
              if not (#major tk) then mw
              else Real.max (mw, #widthPt (layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label tk)))) 22.0 yTicks
            val leftM = 10.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0) + maxYT + 8.0
            val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 6.0
            val rightM = 14.0
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 40.0, 28.0)
            fun toScr (vx, vy) =
              G2.pt (pMinX + fracInRange (vx, xLo, xHi) * pW,
                     pMaxY - fracInRange (vy, yLo, yHi) * pH)
            fun clampCorr y = Real.max (~1.0, Real.min (1.0, y))

            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = Real.fromInt startLag, maxVal = Real.fromInt (startLag + Int.max (0, m - 1)),
              targetCount = Int.max (3, Int.min (10, Real.round (pW / 45.0))),
              availablePt = pW, labelSizePt = #tickLabelSizePt pt
            }
            val xGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val px = #x (toScr (#value tk, yLo))
                in
                  if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                  else [
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 3.5), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt,
                                 0.0, fg, FontLayout.AlignCenter, #label tk)
                  ]
                end) xTicks)
            val yGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val py = #y (toScr (xLo, #value tk))
                in
                  if py < pMinY - 0.5 orelse py > pMaxY + 0.5 then []
                  else [
                    if #showMajorGrid pt then lineSeg (G2.pt (pMinX, py), G2.pt (pMaxX, py), #gridColor pt, 0.6, []) else Draw.Empty,
                    lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 3.5, py), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, py, 0.0, fg, FontLayout.AlignRight, #label tk)
                  ]
                end) yTicks)

            (* Shaded CI band clamped to [-1, 1] and rendered even when m = 1 *)
            val (upLine, loLine) =
              if m = 0 then ([], [])
              else if m = 1 then
                let
                  val hi0 = clampCorr (RealVector.sub (hiV, 0))
                  val lo0 = clampCorr (RealVector.sub (loV, 0))
                in
                  ([toScr (xLo, hi0), toScr (xHi, hi0)],
                   [toScr (xLo, lo0), toScr (xHi, lo0)])
                end
              else
                (List.tabulate (m, fn i => toScr (Real.fromInt (startLag + i), clampCorr (RealVector.sub (hiV, i)))),
                 List.tabulate (m, fn i => toScr (Real.fromInt (startLag + i), clampCorr (RealVector.sub (loV, i)))))
            val bandPoly =
              let val pts = upLine @ List.rev loLine
              in
                if List.length pts >= 3 then
                  Draw.Fill {
                    contours = P.polygon (Vector.fromList pts),
                    rule = Draw.NonZero,
                    paint = Draw.Solid (Color.withAlpha (#ciFillAlpha th) bandCol)
                  }
                else Draw.Empty
              end
            val bandLines =
              let
                val st = {widthPt = 0.85, cap = P.CapRound, join = P.JoinRound, dash = [3.5, 2.5], dashOffset = 0.0}
              in
                if List.length upLine < 2 then Draw.Empty
                else Draw.Group [
                  Draw.Stroke {contours = P.polyline (Vector.fromList upLine), style = st, paint = Draw.Solid bandCol},
                  Draw.Stroke {contours = P.polyline (Vector.fromList loLine), style = st, paint = Draw.Solid bandCol}
                ]
              end

            val yZero = #y (toScr (xLo, 0.0))
            val zeroLine = lineSeg (G2.pt (pMinX, yZero), G2.pt (pMaxX, yZero), fg, 0.8, [])
            val stemNodes = Draw.Group (List.tabulate (m, fn i =>
              let
                val lx = Real.fromInt (startLag + i)
                val v = RealVector.sub (vals, i)
                val p0 = toScr (lx, 0.0)
                val p1 = toScr (lx, v)
              in
                Draw.Group [
                  lineSeg (p0, p1, stemCol, 1.5, []),
                  VizLegend.markerNode (VizLegend.MarkerCircle, p1, 2.4, stemCol, #panelBackground pt, 0.4)
                ]
              end))
            val plotBoxContours = P.rect {minX = pMinX, minY = pMinY, maxX = pMaxX, maxY = pMaxY}
            val clippedData = Draw.Clip {
              contours = plotBoxContours,
              rule = Draw.NonZero,
              child = Draw.Group [bandPoly, bandLines, zeroLine, stemNodes]
            }
            val spines = Draw.Group [
              lineSeg (G2.pt (pMinX, pMaxY), G2.pt (pMaxX, pMaxY), fg, 0.9, []),
              lineSeg (G2.pt (pMinX, pMinY), G2.pt (pMinX, pMaxY), fg, 0.9, [])
            ]
            val bg = Draw.Fill {
              contours = plotBoxContours,
              rule = Draw.NonZero,
              paint = Draw.Solid (#panelBackground pt)
            }
            val tNode = case titleP of NONE => Draw.Empty | SOME tp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt tp, 6.0), tp, fg)
            val xLNode = case xLabP of NONE => Draw.Empty | SOME xp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 4.0), xp, fg)
            val yLNode = case yLabP of NONE => Draw.Empty | SOME yp => rotatedText (book, pt, #axisLabelSizePt pt, 6.0 + 0.5 * #heightPt yp, pMinY + 0.5 * pH, ~90.0, fg, FontLayout.AlignCenter, yLabel)
          in
            {
              scene = {
                widthPt = safeW,
                heightPt = safeH,
                background = SOME (#background baseTheme),
                root = Draw.Group ([bg] @ xGridTicks @ yGridTicks @ [clippedData, spines, tNode, xLNode, yLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  fun correlogramPlot (opts : plot_opts) {y, maxLag, alpha, pacfMethod} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val acfRes = TimeSeries.acf {maxLag = maxLag, alpha = alpha} y
        val pacfRes = TimeSeries.pacf {maxLag = maxLag, alpha = alpha, method = pacfMethod} y
        val acfV = T.toRealVector (#acf acfRes)
        val acfLo = T.toRealVector (#ciLo acfRes)
        val acfHi = T.toRealVector (#ciHi acfRes)
        val pacfV = T.toRealVector (#pacf pacfRes)
        val pacfLo = T.toRealVector (#ciLo pacfRes)
        val pacfHi = T.toRealVector (#ciHi pacfRes)
        val th = #theme opts
        val subH = Real.max (80.0, 0.5 * (h - 8.0))
        val p1 = renderCorrelogramPanel (th, w, subH, "Autocorrelation (ACF)", "", "ACF",
                                         0, acfV, acfLo, acfHi)
        val p2 = renderCorrelogramPanel (th, w, subH, "Partial Autocorrelation (PACF)",
                                         Option.getOpt (#xLabel opts, "Lag"), "PACF",
                                         1, pacfV, pacfLo, pacfHi)
        val fig = Plot.col 8.0 [VizFigure.single p1, VizFigure.single p2]
      in
        case #title opts of
          NONE => fig
        | SOME t => if String.size t > 0 then VizFigure.withTitle t fig else fig
      end)

  (* ---- 11. stlPlot ---- *)

  fun stlPlot (opts : plot_opts) {observed, trend, seasonal, resid} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val obsV = check1dF64 ("observed", observed)
        val trV = check1dF64AllowNan ("trend", trend)
        val seaV = check1dF64AllowNan ("seasonal", seasonal)
        val resV = check1dF64AllowNan ("resid", resid)
        val n = RealVector.length obsV
        val () =
          if RealVector.length trV <> n orelse RealVector.length seaV <> n orelse
             RealVector.length resV <> n then
            failShape "stlPlot component lengths mismatch"
          else ()
        val th = #theme opts
        val subH = Real.max (64.0, 0.25 * (h - 18.0))
        fun mkPanel (idx : int, yLbl : string, xLbl : string, vec : RealVector.vector, zeroRef : bool, isBars : bool) =
          let
            val col = palColor (th, idx)
            val pts = Vector.tabulate (n, fn i => (Real.fromInt i, RealVector.sub (vec, i)))
            val baseLayer =
              if isBars then
                let
                  val nan = 0.0 / 0.0
                  fun collectStems (i, acc) =
                    if i >= n then Vector.fromList (List.rev acc)
                    else
                      let val v = RealVector.sub (vec, i)
                      in
                        if Real.isFinite v then
                          let
                            val x = Real.fromInt i
                            val acc1 = if List.null acc then acc else (nan, nan) :: acc
                          in
                            collectStems (i + 1, (x, v) :: (x, 0.0) :: acc1)
                          end
                        else collectStems (i + 1, acc)
                      end
                in
                  Plot.withColor col (Plot.withLineWidth 1.0 (Plot.line (collectStems (0, []))))
                end
              else
                Plot.withColor col (Plot.withLineWidth 1.3 (Plot.line pts))
            val layers =
              (if zeroRef then
                 [Plot.withColor (#baselineColor th) (Plot.withDash [3.0, 2.5] (Plot.withLineWidth 0.8 (Plot.hline 0.0)))]
               else []) @ [baseLayer]
            val p = applySubOpts (th, w, subH, "", xLbl, yLbl, Plot.withLegend Plot.LegendNone (Plot.plot2d layers))
          in
            Plot.single p
          end
        val g = Plot.col 6.0 [
          mkPanel (0, "Data", "", obsV, false, false),
          mkPanel (1, "Trend", "", trV, false, false),
          mkPanel (2, "Seasonal", "", seaV, true, false),
          mkPanel (3, "Remainder", Option.getOpt (#xLabel opts, "Time"), resV, true, true)
        ]
      in
        case #title opts of
          NONE => VizFigure.withTitle "Seasonal-Trend Decomposition" g
        | SOME t => if String.size t > 0 then VizFigure.withTitle t g else g
      end)

  (* ---- 12. forecastFanPlot ---- *)

  fun forecastFanPlot (opts : plot_opts) {history, mean, se} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val histV = check1dF64 ("history", history)
        val meanV = check1dF64 ("mean", mean)
        val seV = check1dF64 ("se", se)
        val nHist = RealVector.length histV
        val hLen = RealVector.length meanV
        val () =
          if RealVector.length seV <> hLen then
            failShape "forecastFanPlot mean and se lengths mismatch"
          else
            let
              fun chk i =
                if i >= hLen then ()
                else if RealVector.sub (seV, i) < 0.0 then failInput "se entries must be >= 0"
                else chk (i + 1)
            in chk 0 end
        val z80 = 1.2815515655446004
        val z95 = 1.959963984540054
        val lastH = RealVector.sub (histV, nHist - 1)
        val lastT = Real.fromInt (nHist - 1)
        val histPts = Vector.tabulate (nHist, fn i => (Real.fromInt i, RealVector.sub (histV, i)))
        val fcPts = Vector.fromList (
          (lastT, lastH) :: List.tabulate (hLen, fn i => (Real.fromInt (nHist + i), RealVector.sub (meanV, i))))
        fun mkBand (z : real) =
          Vector.fromList (
            {x = lastT, yLo = lastH, yHi = lastH} ::
            List.tabulate (hLen, fn i =>
              let
                val mu = RealVector.sub (meanV, i)
                val hw = z * RealVector.sub (seV, i)
              in {x = Real.fromInt (nHist + i), yLo = mu - hw, yHi = mu + hw} end))
        val th = #theme opts
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val layers = [
          Plot.withLabel "95% interval" (Plot.withColor col1 (Plot.withFillColor col1 (Plot.withOpacity 0.18 (Plot.ribbon (mkBand z95))))),
          Plot.withLabel "80% interval" (Plot.withColor col1 (Plot.withFillColor col1 (Plot.withOpacity 0.34 (Plot.ribbon (mkBand z80))))),
          Plot.withLabel "Observed" (Plot.withColor col0 (Plot.withLineWidth 1.5 (Plot.line histPts))),
          Plot.withLabel "Forecast" (Plot.withColor col1 (Plot.withLineWidth 2.0 (Plot.line fcPts))),
          Plot.withColor (#baselineColor th) (Plot.withDash [3.5, 2.5] (Plot.withLineWidth 0.8 (Plot.vline lastT)))
        ]
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Forecast Fan Chart", "Time", "Value", Plot.plot2d layers))
      in
        Plot.single p
      end)

  (* ---- 13. irfGridPlot ---- *)

  fun irfGridPlot (opts : plot_opts) {irf, ciLo, ciHi, varNames} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val irfCont = T.contiguous irf
        val irfV = T.toRealVector irfCont
        val () = checkFiniteRv ("irf", irfV)
        val (nH, k) =
          case T.shape irfCont of
            [nh, k1, k2] =>
              if nh <= 0 orelse k1 <= 0 orelse k1 <> k2 then
                failShape "irf must have shape [horizon + 1, k, k]"
              else (nh, k1)
          | s => failShape ("irf must be 3-D [horizon + 1, k, k], got rank " ^ Int.toString (List.length s))
        fun checkBandOpt (what, opt) =
          case opt of
            NONE => NONE
          | SOME t =>
              let val c = T.contiguous t val rv = T.toRealVector c
              in
                if T.shape c <> [nH, k, k] then failShape (what ^ " shape must match irf")
                else (checkFiniteRv (what, rv); SOME rv)
              end
        val loOpt = checkBandOpt ("ciLo", ciLo)
        val hiOpt = checkBandOpt ("ciHi", ciHi)
        val names =
          case varNames of
            NONE => Vector.tabulate (k, fn i => "Var " ^ Int.toString (i + 1))
          | SOME v =>
              if Vector.length v <> k then failShape "varNames length must match k"
              else v
        val th = #theme opts
        val col = palColor (th, 0)
        val subW = Real.max (110.0, (w - Real.fromInt (k - 1) * 8.0) / Real.fromInt k)
        val subH = Real.max (85.0, (h - Real.fromInt (k - 1) * 8.0) / Real.fromInt k)
        val panels = List.concat (List.tabulate (k, fn i =>
          List.tabulate (k, fn j =>
            let
              val linePts = Vector.tabulate (nH, fn hIdx =>
                (Real.fromInt hIdx, RealVector.sub (irfV, (hIdx * k + i) * k + j)))
              val bandLayers =
                case (loOpt, hiOpt) of
                  (SOME loV, SOME hiV) =>
                    let
                      val bRows = Vector.tabulate (nH, fn hIdx => {
                        x = Real.fromInt hIdx,
                        yLo = RealVector.sub (loV, (hIdx * k + i) * k + j),
                        yHi = RealVector.sub (hiV, (hIdx * k + i) * k + j)
                      })
                    in
                      [Plot.withColor col (Plot.withFillColor col (Plot.withOpacity (#ciFillAlpha th) (Plot.ribbon bRows)))]
                    end
                | _ => []
              val layers =
                [Plot.withColor (#baselineColor th) (Plot.withDash [3.5, 2.5] (Plot.withLineWidth 0.8 (Plot.hline 0.0)))]
                @ bandLayers
                @ [Plot.withColor col (Plot.withLineWidth 1.6 (Plot.line linePts))]
              val ttl = Vector.sub (names, j) ^ " -> " ^ Vector.sub (names, i)
              val xL = if i = k - 1 then "Horizon" else ""
              val yL = if j = 0 then Vector.sub (names, i) else ""
              val p = applySubOpts (th, subW, subH, ttl, xL, yL, Plot.withLegend Plot.LegendNone (Plot.plot2d layers))
            in
              Plot.single p
            end)))
        val g = Plot.grid {rows = k, cols = k, gapPt = 8.0} panels
      in
        case #title opts of
          NONE => VizFigure.withTitle "Impulse Response Functions" g
        | SOME t => if String.size t > 0 then VizFigure.withTitle t g else g
      end)

  (* ---- 14. volatilityPlot ---- *)

  fun volatilityPlot (opts : plot_opts) {returns, volatility, forecastVol} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val retV = check1dF64 ("returns", returns)
        val volV = check1dF64 ("volatility", volatility)
        val n = RealVector.length retV
        val () =
          if RealVector.length volV <> n then
            failShape "returns and volatility lengths mismatch"
          else
            let
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (volV, i) < 0.0 then failInput "volatility entries must be >= 0"
                else chk (i + 1)
            in chk 0 end
        val fcOpt =
          case forecastVol of
            NONE => NONE
          | SOME fv =>
              let val v = check1dF64 ("forecastVol", fv)
              in
                let
                  fun chk i =
                    if i >= RealVector.length v then ()
                    else if RealVector.sub (v, i) < 0.0 then failInput "forecastVol entries must be >= 0"
                    else chk (i + 1)
                in chk 0; SOME v end
              end
        val th = #theme opts
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val colHi = #highlightColor th
        val retPts = Vector.tabulate (n, fn i => (Real.fromInt i, RealVector.sub (retV, i)))
        val envBand = Vector.tabulate (n, fn i =>
          let val s2 = 2.0 * RealVector.sub (volV, i)
          in {x = Real.fromInt i, yLo = ~s2, yHi = s2} end)
        val topLayers = [
          Plot.withLabel "+/- 2 sigma" (Plot.withColor col1 (Plot.withFillColor col1 (Plot.withOpacity 0.22 (Plot.ribbon envBand)))),
          Plot.withLabel "Returns" (Plot.withColor col0 (Plot.withLineWidth 1.0 (Plot.line retPts)))
        ]
        val topH = Real.max (80.0, h * 0.52)
        val botH = Real.max (70.0, h - topH - 8.0)
        val pTop = Plot.withLegend Plot.LegendAuto
          (applySubOpts (th, w, topH, "Returns and Conditional Envelope", "", "Return", Plot.plot2d topLayers))

        val volPts = Vector.tabulate (n, fn i => (Real.fromInt i, RealVector.sub (volV, i)))
        val fcLayers =
          case fcOpt of
            NONE => []
          | SOME fv =>
              let
                val nh = RealVector.length fv
                val pts = Vector.fromList (
                  (Real.fromInt (n - 1), RealVector.sub (volV, n - 1)) ::
                  List.tabulate (nh, fn i => (Real.fromInt (n + i), RealVector.sub (fv, i))))
              in
                [Plot.withLabel "Forecast sigma" (Plot.withColor colHi (Plot.withDash [4.0, 2.5] (Plot.withLineWidth 1.8 (Plot.line pts)))),
                 Plot.withColor (#baselineColor th) (Plot.withDash [3.0, 2.5] (Plot.withLineWidth 0.8 (Plot.vline (Real.fromInt (n - 1)))))]
              end
        val botLayers =
          [Plot.withLabel "Conditional sigma" (Plot.withColor col1 (Plot.withLineWidth 1.6 (Plot.line volPts)))]
          @ fcLayers
        val pBot = Plot.withLegend Plot.LegendAuto
          (applySubOpts (th, w, botH, "Conditional Volatility", Option.getOpt (#xLabel opts, "Time"),
                         Option.getOpt (#yLabel opts, "Volatility (sigma)"), Plot.plot2d botLayers))
        val fig = Plot.col 8.0 [Plot.single pTop, Plot.single pBot]
      in
        case #title opts of
          NONE => fig
        | SOME t => if String.size t > 0 then VizFigure.withTitle t fig else fig
      end)

  (* ---- Bayesian Extraction Helpers ---- *)

  type flat_param = {
    name : string,
    nChains : int,
    nDraws : int,
    draws : RealVector.vector (* [nChains * nDraws], chain-major c * nDraws + d *)
  }

  fun coordsToSuffix (elemShape : int list, elemIdx : int) : string =
    case elemShape of
      [] => ""
    | [1] => ""
    | _ =>
        let
          fun dec ([], _, acc) = acc
            | dec (dimSz :: rest, rem, acc) =
                dec (rest, rem div dimSz, (rem mod dimSz) :: acc)
          val coords = dec (List.rev elemShape, elemIdx, [])
        in
          "[" ^ String.concatWith "," (List.map Int.toString coords) ^ "]"
        end

  fun flattenPosterior (idata : Mcmc.inference_data) : flat_param list =
    let
      val nChains = #nChains idata
      val nDraws = #nDraws idata
      val () =
        if nChains < 1 then failEmpty "inference_data nChains must be >= 1"
        else if nDraws < 1 then failEmpty "inference_data nDraws must be >= 1"
        else if List.null (#posterior idata) then failEmpty "inference_data posterior is empty"
        else ()
      val s = nChains * nDraws
      fun expandOne (pName : string, ten : T.f64) : flat_param list =
        let
          val cont = T.contiguous ten
          val shp = T.shape cont
          val rv = T.toRealVector cont
          val () = checkFiniteRv ("posterior[" ^ pName ^ "]", rv)
        in
          case shp of
            c :: d :: elemShape =>
              if c <> nChains orelse d <> nDraws then
                failShape ("posterior[" ^ pName ^ "] leading dims mismatch nChains/nDraws")
              else
                let
                  val elemCnt = List.foldl (op *) 1 elemShape
                in
                  if elemCnt <= 0 then failEmpty ("posterior[" ^ pName ^ "] has zero-size element shape")
                  else
                    List.tabulate (elemCnt, fn elemIdx =>
                      let
                        val fullName = pName ^ coordsToSuffix (elemShape, elemIdx)
                        val v = RealVector.tabulate (s, fn k => RealVector.sub (rv, k * elemCnt + elemIdx))
                      in
                        {name = fullName, nChains = nChains, nDraws = nDraws, draws = v}
                      end)
                end
          | _ => failShape ("posterior[" ^ pName ^ "] must have rank >= 2 [nChains, nDraws, ...]")
        end
    in
      List.concat (List.map expandOne (#posterior idata))
    end

  fun selectParams (allParams : flat_param list, paramsOpt : string list option, maxParams : int)
      : flat_param list =
    let
      val () = if maxParams < 1 then failCfg "maxParams must be >= 1" else ()
      val chosen =
        case paramsOpt of
          NONE => allParams
        | SOME req =>
            let
              val () = if List.null req then failEmpty "params list is empty" else ()
              fun findReq nm =
                case List.filter (fn fp => #name fp = nm) allParams of
                  h :: _ => [h]
                | [] =>
                    let
                      val prefixMatches = List.filter (fn fp => String.isPrefix (nm ^ "[") (#name fp)) allParams
                    in
                      if List.null prefixMatches then failInput ("unknown posterior parameter: " ^ nm)
                      else prefixMatches
                    end
            in
              List.concat (List.map findReq req)
            end
      fun take (k, []) = []
        | take (0, _) = []
        | take (k, x :: xs) = x :: take (k - 1, xs)
    in
      if List.null chosen then failEmpty "no posterior parameters selected"
      else take (maxParams, chosen)
    end

  fun extractDivergences (idata : Mcmc.inference_data) : bool vector option =
    case #sampleStats idata of
      NONE => NONE
    | SOME ss =>
        let
          val cont = T.contiguous (#divergent ss)
          val bv = T.toVector cont
        in
          case T.shape cont of
            [c, d] =>
              if c = #nChains idata andalso d = #nDraws idata then SOME bv
              else failShape "sampleStats.divergent shape mismatch"
          | _ => failShape "sampleStats.divergent must be 2-D [nChains, nDraws]"
        end

  (* ---- 15. tracePlot ---- *)

  fun tracePlot (opts : plot_opts) {idata, params, maxParams} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val selectedV = Vector.fromList (selectParams (flattenPosterior idata, params, maxParams))
        val divOpt = extractDivergences idata
        val m = Vector.length selectedV
        val th = #theme opts
        val subH = Real.max (72.0, (h - Real.fromInt (m - 1) * 6.0) / Real.fromInt m)

        val panels = List.tabulate (m, fn idx =>
          let
            val fp = Vector.sub (selectedV, idx)
            val nc = #nChains fp
            val nd = #nDraws fp
            val dv = #draws fp
            val (yMin, _) = minMaxRv dv
            val chainLayers = List.tabulate (nc, fn c =>
              let
                val pts = Vector.tabulate (nd, fn d =>
                  (Real.fromInt d, RealVector.sub (dv, c * nd + d)))
                val col = palColor (th, c)
                val baseL =
                  if nd <= 1 then
                    Plot.withMarker (Plot.MarkerCircle, 2.8) (Plot.scatter pts)
                  else
                    Plot.withLineWidth 1.0 (Plot.line pts)
              in
                Plot.withLabel ("Chain " ^ Int.toString (c + 1))
                  (Plot.withColor col
                    (Plot.withOpacity 0.85 baseL))
              end)
            val divLayer =
              case divOpt of
                NONE => []
              | SOME bv =>
                  let
                    fun collect (k, acc) =
                      if k >= nc * nd then Vector.fromList (List.rev acc)
                      else if Vector.sub (bv, k) then
                        let val d = k mod nd
                        in collect (k + 1, (Real.fromInt d, yMin) :: acc) end
                      else collect (k + 1, acc)
                    val pts = collect (0, [])
                  in
                    if Vector.length pts = 0 then []
                    else
                      [Plot.withLabel "Divergence"
                        (Plot.withColor (#divergenceColor th)
                          (Plot.withMarker (Plot.MarkerPlus, 3.4)
                            (Plot.scatter pts)))]
                  end
            val leg = if idx = 0 andalso nc <= 8 then Plot.LegendAuto else Plot.LegendNone
            val xL = if idx = m - 1 then Option.getOpt (#xLabel opts, "Draw") else ""
            val p = Plot.withLegend leg
              (applySubOpts (th, w, subH, #name fp, xL, "Value",
                             Plot.plot2d (chainLayers @ divLayer)))
          in
            Plot.single p
          end)
        val fig = Plot.col 6.0 panels
      in
        case #title opts of
          NONE => VizFigure.withTitle "MCMC Trace Plot" fig
        | SOME t => if String.size t > 0 then VizFigure.withTitle t fig else fig
      end)

  (* ---- 16. rankHistPlot ---- *)

  fun rankHistPlot (opts : plot_opts) {idata, param, nBins} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val () = if nBins < 2 orelse nBins > 200 then failCfg "rankHistPlot nBins must be in [2, 200]" else ()
        val sel = selectParams (flattenPosterior idata, SOME [param], 1)
        val fp = List.hd sel
        val nc = #nChains fp
        val nd = #nDraws fp
        val s = nc * nd
        val dv = #draws fp

        (* Compute average ranks in [0, s - 1] across all chains *)
        val order = sortIndicesAscBy (fn k => RealVector.sub (dv, k), s)
        val ranks = RealArray.array (s, 0.0)
        fun assignRanks i =
          if i >= s then ()
          else
            let
              val v = RealVector.sub (dv, Vector.sub (order, i))
              fun findEnd j =
                if j >= s then j
                else if Real.== (RealVector.sub (dv, Vector.sub (order, j)), v) then findEnd (j + 1)
                else j
              val j = findEnd (i + 1)
              val avgR = 0.5 * Real.fromInt (i + j - 1)
              fun fill k =
                if k >= j then ()
                else (RealArray.update (ranks, Vector.sub (order, k), avgR); fill (k + 1))
            in
              fill i;
              assignRanks j
            end
        val () = assignRanks 0

        val expCount = Real.fromInt nd / Real.fromInt nBins
        val pBin = 1.0 / Real.fromInt nBins
        val sdBin = Math.sqrt (Real.fromInt nd * pBin * (1.0 - pBin))
        val bandLo = Real.max (0.0, expCount - 1.96 * sdBin)
        val bandHi = expCount + 1.96 * sdBin
        val nCols = if nc <= 1 then 1 else Int.min (nc, 2)
        val nRows = (nc + nCols - 1) div nCols
        val subW = Real.max (120.0, (w - Real.fromInt (nCols - 1) * 8.0) / Real.fromInt nCols)
        val subH = Real.max (90.0, (h - Real.fromInt (nRows - 1) * 8.0) / Real.fromInt nRows)
        val th = #theme opts
        val col = palColor (th, 0)

        val panels = List.tabulate (nc, fn c =>
          let
            val rChain = Vector.tabulate (nd, fn d => RealArray.sub (ranks, c * nd + d))
            val edges = Vector.tabulate (nBins + 1, fn b =>
              Real.fromInt b * (Real.fromInt s / Real.fromInt nBins))
            val bandRows = Vector.fromList [
              {x = 0.0, yLo = bandLo, yHi = bandHi},
              {x = Real.fromInt s, yLo = bandLo, yHi = bandHi}
            ]
            val layers = [
              Plot.withColor (#baselineColor th) (Plot.withFillColor (#baselineColor th) (Plot.withOpacity 0.20 (Plot.ribbon bandRows))),
              Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 1.0 (Plot.hline expCount))),
              Plot.withColor col (Plot.withFillColor col (Plot.histogram {bins = Stats.ExplicitEdges edges, density = false} rChain))
            ]
            val p = applySubOpts (th, subW, subH, "Chain " ^ Int.toString (c + 1),
                                  "Rank", "Count", Plot.withLegend Plot.LegendNone (Plot.plot2d layers))
          in
            Plot.single p
          end)
        val g = Plot.grid {rows = nRows, cols = nCols, gapPt = 8.0} panels
      in
        case #title opts of
          NONE => VizFigure.withTitle ("Rank Histogram: " ^ #name fp) g
        | SOME t => if String.size t > 0 then VizFigure.withTitle t g else g
      end)

  (* ---- 17. posteriorRidgePlot ---- *)

  fun posteriorRidgePlot (opts : plot_opts) {idata, params, overlap, maxParams} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val () =
          if not (Real.isFinite overlap) orelse overlap < 0.0 orelse overlap >= 1.0 then
            failCfg "posteriorRidgePlot overlap must lie in [0.0, 1.0)"
          else ()
        val selected = selectParams (flattenPosterior idata, params, maxParams)
        val groups = List.map (fn fp =>
          let
            val dv = #draws fp
            val n = RealVector.length dv
            val vec =
              if hasSpread dv then Vector.tabulate (n, fn i => RealVector.sub (dv, i))
              else
                (* Degenerate constant or single-draw chain: scale-aware jitter so KDE succeeds *)
                let
                  val base = RealVector.sub (dv, 0)
                  val eps = Real.max (1.0e~6, Real.abs base * 1.0e~6)
                  val mPts = Int.max (3, n)
                in
                  Vector.tabulate (mPts, fn i => base + (Real.fromInt (i mod 3) - 1.0) * eps)
                end
          in
            (#name fp, vec)
          end) selected
        val th = #theme opts
        val p = Plot.withLegend Plot.LegendNone
          (applyBaseOpts (opts, "Posterior Density Ridges", "Value", "",
                          Plot.plot2d [Plot.withColor (palColor (th, 0))
                                         (Plot.withFillColor (palColor (th, 0))
                                           (Plot.ridgeline {overlap = overlap} groups))]))
      in
        Plot.single p
      end)

  (* ---- 18. posteriorForestPlot ---- *)

  fun posteriorForestPlot (opts : plot_opts) {summaries, maxDisplay, refValue} : Plot.figure =
    translateBoundary (fn () =>
      let
        val mTot = Vector.length summaries
        val () = if mTot <= 0 then failEmpty "summaries vector is empty" else ()
        val () =
          case maxDisplay of
            NONE => ()
          | SOME md => if md < 1 then failCfg "maxDisplay must be >= 1" else ()
        val () =
          case refValue of
            NONE => ()
          | SOME rv => if not (Real.isFinite rv) then failNonFin "refValue must be finite" else ()
        val mDisp = case maxDisplay of NONE => mTot | SOME md => Int.min (mTot, md)
        val rows = Vector.tabulate (mDisp, fn i =>
          let
            val s : McmcDiag.param_summary = Vector.sub (summaries, i)
            val () =
              if not (Real.isFinite (#median s) andalso Real.isFinite (#hdiLo s) andalso
                      Real.isFinite (#hdiHi s) andalso Real.isFinite (#q05 s) andalso
                      Real.isFinite (#q95 s)) then
                failNonFin ("non-finite summary for " ^ #name s)
              else ()
          in
            {
              label = #name s,
              center = #median s,
              innerLo = #hdiLo s,
              innerHi = #hdiHi s,
              outerLo = SOME (#q05 s),
              outerHi = SOME (#q95 s),
              highlight = #rHat s > 1.05
            }
          end)
      in
        renderForestPanel (opts, "Posterior Intervals (HDI & 90% ETI)", "Parameter value", "", refValue, rows)
      end)

  (* ---- 19. pairDivergencePlot ---- *)

  fun pairDivergencePlot (opts : plot_opts) {idata, params, maxParams} : Plot.figure =
    translateBoundary (fn () =>
      let
        val (w, h) = validateOpts opts
        val selectedV = Vector.fromList (selectParams (flattenPosterior idata, params, maxParams))
        val k = Vector.length selectedV
        val () = if k < 2 then
                   StatsError.fail (StatsError.InsufficientData, "pairDivergencePlot requires at least 2 parameters")
                 else ()
        val divOpt = extractDivergences idata
        val th = #theme opts
        val normCol = palColor (th, 0)
        val divCol = #divergenceColor th
        val subW = Real.max (96.0, (w - Real.fromInt (k - 1) * 6.0) / Real.fromInt k)
        val subH = Real.max (80.0, (h - Real.fromInt (k - 1) * 6.0) / Real.fromInt k)

        val panels = List.concat (List.tabulate (k, fn r =>
          List.tabulate (k, fn c =>
            let
              val fpR = Vector.sub (selectedV, r)
              val fpC = Vector.sub (selectedV, c)
              val xL = if r = k - 1 then #name fpC else ""
              val yL = if c = 0 then #name fpR else ""
            in
              if r = c then
                let
                  val dv = #draws fpR
                  val n = RealVector.length dv
                  val vec = Vector.tabulate (n, fn i => RealVector.sub (dv, i))
                  val layers =
                    if hasSpread dv then
                      [Plot.withColor normCol (Plot.withFillColor normCol (Plot.kde {bandwidth = Stats.Silverman, filled = true} vec))]
                    else
                      [Plot.withColor normCol (Plot.vline (RealVector.sub (dv, 0)))]
                in
                  Plot.single (applySubOpts (th, subW, subH, "", xL, yL, Plot.withLegend Plot.LegendNone (Plot.plot2d layers)))
                end
              else if r > c then
                let
                  val xv = #draws fpC
                  val yv = #draws fpR
                  val s = RealVector.length xv
                  val (normPts, divPts) =
                    case divOpt of
                      NONE =>
                        (Vector.tabulate (s, fn i => (RealVector.sub (xv, i), RealVector.sub (yv, i))),
                         Vector.fromList [])
                    | SOME bv =>
                        let
                          fun split (i, na, da) =
                            if i >= s then (Vector.fromList (List.rev na), Vector.fromList (List.rev da))
                            else
                              let val pt = (RealVector.sub (xv, i), RealVector.sub (yv, i))
                              in
                                if Vector.sub (bv, i) then split (i + 1, na, pt :: da)
                                else split (i + 1, pt :: na, da)
                              end
                        in split (0, [], []) end
                  val layers =
                    (if Vector.length normPts > 0 then
                       [Plot.withColor normCol
                         (Plot.withFillColor normCol
                           (Plot.withOpacity 0.45
                             (Plot.withMarker (Plot.MarkerCircle, 2.0)
                               (Plot.scatter normPts))))]
                     else [])
                    @ (if Vector.length divPts > 0 then
                         [Plot.withColor divCol
                           (Plot.withFillColor divCol
                             (Plot.withMarker (Plot.MarkerCross, 3.4)
                               (Plot.scatter divPts)))]
                       else [])
                in
                  Plot.single (applySubOpts (th, subW, subH, "", xL, yL, Plot.withLegend Plot.LegendNone (Plot.plot2d layers)))
                end
              else
                (* Upper triangle: blank/correlation panel *)
                let
                  val xv = #draws fpC
                  val yv = #draws fpR
                  val corrStr =
                    if hasSpread xv andalso hasSpread yv then
                      let
                        val s = RealVector.length xv
                        val xVec = Vector.tabulate (s, fn i => RealVector.sub (xv, i))
                        val yVec = Vector.tabulate (s, fn i => RealVector.sub (yv, i))
                        val rVal = Stats.corPearson (xVec, yVec) handle _ => 0.0 / 0.0
                      in
                        if Real.isFinite rVal then "r = " ^ fmtFixed (2, rVal) else "r = NA"
                      end
                    else "r = NA"
                  val blankPanel = VizFigure.makePanel {
                    sizePt = (subW, subH),
                    render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
                      let
                        val (cw, ch) = safeCanvasSize (overrideSizePt, subW, subH, 40.0, 40.0)
                        val pt = #plotTheme th
                        val baseTheme = #base pt
                        val txt = rotatedText (book, pt, #tickLabelSizePt pt, 0.5 * cw, 0.5 * ch,
                                               0.0, #mutedForeground baseTheme, FontLayout.AlignCenter, corrStr)
                      in
                        {
                          scene = {widthPt = cw, heightPt = ch, background = SOME (#background baseTheme), root = txt},
                          nextTag = nextTag,
                          payload = NONE
                        }
                      end
                  }
                in
                  VizFigure.single blankPanel
                end
            end)))
        val g = Plot.grid {rows = k, cols = k, gapPt = 6.0} panels
      in
        case #title opts of
          NONE => VizFigure.withTitle "Posterior Pair Plot (Divergences Highlighted)" g
        | SOME t => if String.size t > 0 then VizFigure.withTitle t g else g
      end)

  (* ---- 20. energyBfmiPlot ---- *)

  fun energyBfmiPlot (opts : plot_opts) {idata : Mcmc.inference_data} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val ss =
          case #sampleStats idata of
            NONE => failInput "energyBfmiPlot requires sampleStats in inference_data"
          | SOME s => s
        val eCont = T.contiguous (#energy ss)
        val eV = T.toRealVector eCont
        val () = checkFiniteRv ("sampleStats.energy", eV)
        val (nc, nd) =
          case T.shape eCont of
            [c, d] =>
              if c < 1 orelse d < 2 then failInput "energyBfmiPlot requires at least 2 draws per chain"
              else (c, d)
          | _ => failShape "sampleStats.energy must be 2-D [nChains, nDraws]"

        val bfmis = McmcDiag.ebfmi idata
        val minBfmi = Vector.foldl Real.min (Vector.sub (bfmis, 0)) bfmis

        val margList = ref ([] : real list)
        val transList = ref ([] : real list)
        fun collectChain c =
          if c >= nc then ()
          else
            let
              val off = c * nd
              (* Welford running mean avoids overflow on large energy values. *)
              fun meanE (d, mu) =
                if d >= nd then mu
                else
                  let val e = RealVector.sub (eV, off + d)
                  in meanE (d + 1, mu + (e - mu) / Real.fromInt (d + 1)) end
              val muE = meanE (0, 0.0)
              fun lp d =
                if d >= nd then ()
                else
                  let val ec = RealVector.sub (eV, off + d) - muE
                  in
                    margList := ec :: !margList;
                    if d > 0 then
                      transList := (RealVector.sub (eV, off + d) - RealVector.sub (eV, off + d - 1)) :: !transList
                    else ();
                    lp (d + 1)
                  end
            in
              lp 0;
              collectChain (c + 1)
            end
        val () = collectChain 0

        val margOrd = List.rev (!margList)
        val transOrd = List.rev (!transList)
        val margVec = Vector.fromList margOrd
        val transVec = Vector.fromList transOrd
        val margRv = RealVector.fromList margOrd
        val transRv = RealVector.fromList transOrd
        val th = #theme opts
        val col0 = palColor (th, 0)
        val col1 = palColor (th, 1)
        val layers =
          (if hasSpread margRv then
             [Plot.withLabel "Marginal energy (E - E_bar)"
               (Plot.withColor col0 (Plot.withFillColor col0 (Plot.withOpacity 0.35 (Plot.kde {bandwidth = Stats.Silverman, filled = true} margVec))))]
           else [])
          @ (if hasSpread transRv then
               [Plot.withLabel "Energy transition (delta E)"
                 (Plot.withColor col1 (Plot.withFillColor col1 (Plot.withOpacity 0.35 (Plot.kde {bandwidth = Stats.Silverman, filled = true} transVec))))]
             else [])
        val layersFinal =
          if List.null layers then [Plot.withColor col0 (Plot.vline 0.0)] else layers
        val defTitle = "Energy & E-BFMI (min E-BFMI = " ^ fmtFixed (3, minBfmi) ^ ")"
        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, defTitle, "Centered energy", "Density", Plot.plot2d layersFinal))
      in
        Plot.single p
      end)

  (* ---- 21. ppcOverlayPlot ---- *)

  fun ppcOverlayPlot (opts : plot_opts) {yObs, yRep, maxDraws} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val () = if maxDraws < 1 then failCfg "ppcOverlayPlot maxDraws must be >= 1" else ()
        val obsRv = check1dF64 ("yObs", yObs)
        val nObs = RealVector.length obsRv
        val repCont = T.contiguous yRep
        val repRv = T.toRealVector repCont
        val () = checkFiniteRv ("yRep", repRv)
        val nTotalDraws =
          case T.shape repCont of
            [d, m] =>
              if m <> nObs orelse d <= 0 then failShape "yRep shape [nDraws, nObs] mismatch with yObs"
              else d
          | [c, d, m] =>
              if m <> nObs orelse c <= 0 orelse d <= 0 then failShape "yRep shape [nChains, nDraws, nObs] mismatch with yObs"
              else c * d
          | s => failShape ("yRep must be 2-D or 3-D, got rank " ^ Int.toString (List.length s))
        val nShow = Int.min (maxDraws, nTotalDraws)
        val th = #theme opts
        val repCol = palColor (th, 2)
        val obsCol = palColor (th, 0)

        val labeledRep = ref false
        val repLayers = List.concat (List.tabulate (nShow, fn k =>
          let
            val drawIdx =
              if nShow = nTotalDraws then k
              else IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt k, IntInf.fromInt (nTotalDraws - 1)),
                                             IntInf.fromInt (Int.max (1, nShow - 1))))
            val off = drawIdx * nObs
            val drawRv = RealVector.tabulate (nObs, fn i => RealVector.sub (repRv, off + i))
            val drawVec = Vector.tabulate (nObs, fn i => RealVector.sub (drawRv, i))
          in
            if not (hasSpread drawRv) then []
            else
              let
                val l = Plot.withColor repCol (Plot.withOpacity 0.22 (Plot.withLineWidth 0.9
                          (Plot.kde {bandwidth = Stats.Silverman, filled = false} drawVec)))
              in
                if not (!labeledRep) then (labeledRep := true; [Plot.withLabel "y_rep" l])
                else [l]
              end
          end))

        val obsVec = Vector.tabulate (nObs, fn i => RealVector.sub (obsRv, i))
        val obsLayer =
          if hasSpread obsRv then
            Plot.withLabel "y_obs"
              (Plot.withColor obsCol
                (Plot.withLineWidth 2.4
                  (Plot.kde {bandwidth = Stats.Silverman, filled = false} obsVec)))
          else
            Plot.withLabel "y_obs"
              (Plot.withColor obsCol
                (Plot.withLineWidth 2.4
                  (Plot.vline (RealVector.sub (obsRv, 0)))))

        val p = Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Posterior Predictive Check", "Outcome value", "Density",
                          Plot.plot2d (repLayers @ [obsLayer])))
      in
        Plot.single p
      end)

  (* ---- 22. paretoKPlot ---- *)

  fun paretoKPlot (opts : plot_opts) {loo : McmcDiag.loo_result} : Plot.figure =
    translateBoundary (fn () =>
      let
        val _ = validateOpts opts
        val kRv = check1dF64 ("loo.paretoK", #paretoK loo)
        val n = RealVector.length kRv
        val th = #theme opts
        val okCol = palColor (th, 0)
        val warnCol = #highlightColor th
        val badCol = #divergenceColor th

        fun split (i, okA, warnA, badA) =
          if i >= n then (Vector.fromList (List.rev okA),
                          Vector.fromList (List.rev warnA),
                          Vector.fromList (List.rev badA))
          else
            let
              val kv = RealVector.sub (kRv, i)
              val pt = (Real.fromInt i, kv)
            in
              if kv > 0.7 then split (i + 1, okA, warnA, pt :: badA)
              else if kv > 0.5 then split (i + 1, okA, pt :: warnA, badA)
              else split (i + 1, pt :: okA, warnA, badA)
            end
        val (okPts, warnPts, badPts) = split (0, [], [], [])
        val (kMin0, kMax0) = minMaxRv kRv
        val yLo = if Real.isFinite (kMin0 - 0.1) then Real.min (~0.1, kMin0 - 0.1) else Real.min (~0.1, kMin0)
        val yHi = if Real.isFinite (kMax0 + 0.12) then Real.max (0.85, kMax0 + 0.12) else Real.max (0.85, kMax0)

        val layers =
          [Plot.withColor (#baselineColor th) (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 0.9 (Plot.hline 0.5))),
           Plot.withColor badCol (Plot.withDash [4.0, 3.0] (Plot.withLineWidth 1.0 (Plot.hline 0.7))),
           Plot.withColor (#baselineColor th) (Plot.textAnnot {x = 0.02 * Real.fromInt n, y = 0.52, text = "k = 0.5"}),
           Plot.withColor badCol (Plot.textAnnot {x = 0.02 * Real.fromInt n, y = 0.72, text = "k = 0.7"})]
          @ (if Vector.length okPts > 0 then
               [Plot.withLabel "k <= 0.5 (good)"
                 (Plot.withColor okCol (Plot.withFillColor okCol (Plot.withMarker (Plot.MarkerCircle, 2.8) (Plot.scatter okPts))))]
             else [])
          @ (if Vector.length warnPts > 0 then
               [Plot.withLabel "0.5 < k <= 0.7 (ok)"
                 (Plot.withColor warnCol (Plot.withFillColor warnCol (Plot.withMarker (Plot.MarkerTriangle, 3.2) (Plot.scatter warnPts))))]
             else [])
          @ (if Vector.length badPts > 0 then
               [Plot.withLabel "k > 0.7 (bad)"
                 (Plot.withColor badCol (Plot.withFillColor badCol (Plot.withMarker (Plot.MarkerDiamond, 3.6) (Plot.scatter badPts))))]
             else [])
        val defTitle = "PSIS-LOO Pareto-k Diagnostic (bad k = " ^ Int.toString (#badKCount loo) ^ ")"
        val p = Plot.withYLim (yLo, yHi)
          (Plot.withLegend Plot.LegendAuto
            (applyBaseOpts (opts, defTitle, "Observation index", "Pareto shape k", Plot.plot2d layers)))
      in
        Plot.single p
      end)
end
