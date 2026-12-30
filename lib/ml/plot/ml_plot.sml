(* Publication-ready machine learning diagnostic visualizations over `lib/ml`,
   `lib/plot`, and `lib/viz`.

   Implements: ML_PLOT *)
structure MlPlot :> ML_PLOT =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : MlPlotTheme.t
  }

  datatype color_by =
      ColorNone
    | ColorDiscrete of {labels : Tensor.i64, classNames : string vector option}
    | ColorContinuous of {values : Tensor.f64, label : string option, cmap : (real * Color.t) list option}

  datatype shap_summary_kind =
      ShapBar
    | ShapBeeswarm

  val defaultOpts : plot_opts = {
    title = NONE,
    xLabel = NONE,
    yLabel = NONE,
    widthPt = 432.0,
    heightPt = 288.0,
    theme = MlPlotTheme.publication
  }

  (* ---- Validation & Formatting Helpers ---- *)

  fun failCfg (msg : string) : 'a = MlError.fail (MlError.InvalidConfig, msg)
  fun failInput (msg : string) : 'a = MlError.fail (MlError.InvalidInput, msg)
  fun failShape (msg : string) : 'a = MlError.fail (MlError.ShapeMismatch, msg)
  fun failEmpty (msg : string) : 'a = MlError.fail (MlError.EmptyData, msg)
  fun failNonFin (msg : string) : 'a = MlError.fail (MlError.NonFiniteInput, msg)

  fun validateOpts (opts : plot_opts) : real * real =
    let
      val w = #widthPt opts
      val h = #heightPt opts
    in
      if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
        failCfg "plot_opts widthPt and heightPt must be finite and positive"
      else
        (w, h)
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

  fun check1dF64 (what : string, t : Tensor.f64) : RealVector.vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = Tensor.toRealVector (Tensor.contiguous t)
          in checkFiniteRv (what, rv); rv end
    | s => failShape (what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun check2dF64 (what : string, t : Tensor.f64) : int * int * RealVector.vector =
    case Tensor.shape t of
      [n, p] =>
        if n <= 0 orelse p <= 0 then failEmpty (what ^ " is empty")
        else
          let val rv = Tensor.toRealVector (Tensor.contiguous t)
          in checkFiniteRv (what, rv); (n, p, rv) end
    | s => failShape (what ^ " must be 2-D, got rank " ^ Int.toString (List.length s))

  fun check1dI64 (what : string, t : Tensor.i64) : Int64.int vector =
    case Tensor.shape t of
      [n] =>
        if n <= 0 then failEmpty (what ^ " is empty")
        else Tensor.toVector t
    | s => failShape (what ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun checkNamesOpt (what : string, expected : int, namesOpt : string vector option) : string vector =
    case namesOpt of
      NONE => Vector.tabulate (expected, fn i => "f" ^ Int.toString i)
    | SOME v =>
        if Vector.length v <> expected then
          failShape (what ^ " length " ^ Int.toString (Vector.length v) ^
                     " does not match expected " ^ Int.toString expected)
        else v

  fun fmtFixed (prec : int, x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x < 0.0 then "-Inf" else "Inf")
    else
      let
        val v = if Real.abs x < 1.0e~12 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME prec)) v
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun fmtSigned (prec : int, x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x < 0.0 then "-Inf" else "+Inf")
    else
      let
        val v = if Real.abs x < 1.0e~12 then 0.0 else x
        val s = fmtFixed (prec, v)
      in
        if v > 0.0 then "+" ^ s else s
      end

  fun fmtCompact (x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x < 0.0 then "-Inf" else "Inf")
    else
      let
        val v = if Real.abs x < 1.0e~12 then 0.0 else x
        val ax = Real.abs v
      in
        if Real.== (ax, 0.0) then "0"
        else if ax >= 100.0 orelse ax < 0.01 then
          String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME 2)) v)
        else if ax >= 10.0 then fmtFixed (1, v)
        else fmtFixed (2, v)
      end

  fun palColor (th : MlPlotTheme.t, idx : int) : Color.t =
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

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  (* O(n log n) stable bottom-up merge sort returning indices sorted by descending score. *)
  fun sortIndicesDescBy (scoreAt : int -> real, n : int) : int vector =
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
                  if si < sj then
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

  (* O(n log n) sorted unique Int64 extraction + O(log k) binary search. *)
  fun sortedUniqueI64 (v : Int64.int vector) : Int64.int vector =
    let
      val n = Vector.length v
    in
      if n <= 1 then v
      else
        let
          val src = Array.tabulate (n, fn i => Vector.sub (v, i))
          val tmp = Array.array (n, Int64.fromInt 0)
          fun merge (a : Int64.int array, b : Int64.int array, lo : int, mid : int, hi : int) : unit =
            let
              fun lp (i, j, k) =
                if k >= hi then ()
                else if i >= mid then
                  (Array.update (b, k, Array.sub (a, j)); lp (i, j + 1, k + 1))
                else if j >= hi then
                  (Array.update (b, k, Array.sub (a, i)); lp (i + 1, j, k + 1))
                else
                  let
                    val vi = Array.sub (a, i)
                    val vj = Array.sub (a, j)
                  in
                    case Int64.compare (vi, vj) of
                      GREATER => (Array.update (b, k, vj); lp (i, j + 1, k + 1))
                    | _ => (Array.update (b, k, vi); lp (i + 1, j, k + 1))
                  end
            in
              lp (lo, mid, lo)
            end
          fun pass (a : Int64.int array, b : Int64.int array, width : int) : Int64.int array =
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
          val sorted = pass (src, tmp, 1)
          fun dedup (i, prev, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let val cur = Array.sub (sorted, i)
              in
                if cur = prev then dedup (i + 1, prev, acc)
                else dedup (i + 1, cur, cur :: acc)
              end
          val first = Array.sub (sorted, 0)
        in
          dedup (1, first, [first])
        end
    end

  fun bsearchI64 (u : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        if lo > hi then 0
        else
          let
            val mid = lo + (hi - lo) div 2
            val mv = Vector.sub (u, mid)
          in
            case Int64.compare (x, mv) of
              EQUAL => mid
            | LESS => go (lo, mid - 1)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length u - 1)
    end

  fun hypot2 (dx : real, dy : real) : real =
    let
      val ax = Real.abs dx
      val ay = Real.abs dy
      val hi = Real.max (ax, ay)
      val lo = Real.min (ax, ay)
    in
      if not (Real.isFinite hi) then hi
      else if Real.== (hi, 0.0) then 0.0
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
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

  fun hasNonZeroSpan (lo : real, hi : real) : bool =
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse hi <= lo then false
    else
      let
        val span = hi - lo
        val mag = Real.max (Real.abs lo, Real.abs hi)
      in
        not (Real.isFinite span) orelse span > Real.max (1.0e~300, mag * 1.0e~12)
      end

  (* ---- Shared Cartesian Custom Panel Helpers ---- *)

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

  fun arrowNode (p0 : G2.point, p1 : G2.point, col : Color.t, widthPt : real, headPt : real)
      : Draw.node =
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
          val hw = hl * 0.46
          val bx = #x p1 - ux * hl
          val by = #y p1 - uy * hl
          val left = G2.pt (bx - uy * hw, by + ux * hw)
          val right = G2.pt (bx + uy * hw, by - ux * hw)
        in
          Draw.Group [
            lineSeg (p0, G2.pt (bx, by), col, widthPt, []),
            Draw.Fill {
              contours = P.polygon (Vector.fromList [p1, left, right]),
              rule = Draw.NonZero,
              paint = Draw.Solid col
            }
          ]
        end
    end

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
      let
        val span = hi - lo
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

  (* ---- 1. rocCurvePlot ---- *)

  fun rocCurvePlot (opts : plot_opts) {yTrue, yScore, label} : Plot.figure =
    let
      val _ = validateOpts opts
      val ytV = check1dI64 ("yTrue", yTrue)
      val classes = sortedUniqueI64 ytV
      val () =
        if Vector.length classes <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "rocCurvePlot requires exactly 2 distinct classes in yTrue")
        else ()
      val {fpr, tpr, ...} = MlMetrics.rocCurve {yTrue = yTrue, yScore = yScore}
      val fprV = Tensor.toRealVector (Tensor.contiguous fpr)
      val tprV = Tensor.toRealVector (Tensor.contiguous tpr)
      val n = RealVector.length fprV
      val auc =
        let
          fun trapz (i, acc) =
            if i >= n - 1 then acc
            else
              let
                val dx = RealVector.sub (fprV, i + 1) - RealVector.sub (fprV, i)
                val avgY = 0.5 * (RealVector.sub (tprV, i + 1) + RealVector.sub (tprV, i))
              in
                trapz (i + 1, acc + dx * avgY)
              end
        in
          if n < 2 then 0.0 else trapz (0, 0.0)
        end
      val pts = Vector.tabulate (n, fn i => (RealVector.sub (fprV, i), RealVector.sub (tprV, i)))
      val th = #theme opts
      val curveLbl = Option.getOpt (label, "ROC") ^ " (AUC = " ^ fmtFixed (3, auc) ^ ")"
      val chancePts = Vector.fromList [(0.0, 0.0), (1.0, 1.0)]
      val chanceLayer =
        Plot.withLabel "Chance (AUC = 0.500)"
          (Plot.withColor (#baselineColor th)
            (Plot.withDash [4.0, 3.0]
              (Plot.withLineWidth 1.1
                (Plot.line chancePts))))
      val rocLayer =
        Plot.withLabel curveLbl
          (Plot.withColor (palColor (th, 0))
            (Plot.withLineWidth 2.0
              (Plot.line pts)))
      val p =
        Plot.withLegend Plot.LegendBottomRight
          (Plot.withYLim (0.0, 1.02)
            (Plot.withXLim (0.0, 1.0)
              (applyBaseOpts (opts, "Receiver Operating Characteristic",
                              "False Positive Rate", "True Positive Rate",
                              Plot.plot2d [chanceLayer, rocLayer]))))
    in
      Plot.single p
    end

  (* ---- 2. prCurvePlot ---- *)

  fun prCurvePlot (opts : plot_opts) {yTrue, yScore, label} : Plot.figure =
    let
      val _ = validateOpts opts
      val ytV = check1dI64 ("yTrue", yTrue)
      val classes = sortedUniqueI64 ytV
      val () =
        if Vector.length classes <> 2 then
          MlError.fail (MlError.InvalidLabel,
            "prCurvePlot requires exactly 2 distinct classes in yTrue")
        else ()
      val posLbl = Vector.sub (classes, 1)
      val {precision, recall, ...} = MlMetrics.prCurve {yTrue = yTrue, yScore = yScore}
      val precV = Tensor.toRealVector (Tensor.contiguous precision)
      val recV = Tensor.toRealVector (Tensor.contiguous recall)
      val n = RealVector.length recV
      val ap =
        let
          fun lp (i, acc) =
            if i >= n - 1 then acc
            else
              let val dr = RealVector.sub (recV, i) - RealVector.sub (recV, i + 1)
              in lp (i + 1, acc + dr * RealVector.sub (precV, i)) end
        in
          if n < 2 then 0.0 else lp (0, 0.0)
        end
      val pts = Vector.tabulate (n, fn i => (RealVector.sub (recV, i), RealVector.sub (precV, i)))
      val nTot = Vector.length ytV
      val nPos = Vector.foldl (fn (v, acc) => if v = posLbl then acc + 1 else acc) 0 ytV
      val posRate = if nTot > 0 then Real.fromInt nPos / Real.fromInt nTot else 0.5
      val th = #theme opts
      val curveLbl = Option.getOpt (label, "PR") ^ " (AP = " ^ fmtFixed (3, ap) ^ ")"
      val baseLayer =
        Plot.withLabel ("Baseline (" ^ fmtFixed (2, posRate) ^ ")")
          (Plot.withColor (#baselineColor th)
            (Plot.withDash [4.0, 3.0]
              (Plot.withLineWidth 1.1
                (Plot.line (Vector.fromList [(0.0, posRate), (1.0, posRate)])))))
      val prLayer =
        Plot.withLabel curveLbl
          (Plot.withColor (palColor (th, 1))
            (Plot.withLineWidth 2.0
              (Plot.line pts)))
      val p =
        Plot.withLegend Plot.LegendBottomLeft
          (Plot.withYLim (0.0, 1.05)
            (Plot.withXLim (0.0, 1.0)
              (applyBaseOpts (opts, "Precision-Recall Curve",
                              "Recall", "Precision",
                              Plot.plot2d [baseLayer, prLayer]))))
    in
      Plot.single p
    end

  (* ---- 3. confusionMatrixPlot ---- *)

  fun confusionMatrixPlot (opts : plot_opts)
                          {yTrue, yPred, labels, classNames, normalize} : Plot.figure =
    let
      val _ = validateOpts opts
      val {labels = lblT, matrix} =
        MlMetrics.confusionMatrix {yTrue = yTrue, yPred = yPred, labels = labels}
      val lblV = Tensor.toVector lblT
      val k = Vector.length lblV
      val names =
        case classNames of
          NONE => Vector.map Int64.toString lblV
        | SOME v =>
            if Vector.length v <> k then
              failShape ("classNames length " ^ Int.toString (Vector.length v) ^
                         " does not match class count " ^ Int.toString k)
            else v
      val matV = Tensor.toVector (Tensor.contiguous matrix)
      (* Reverse row order so true class 0 appears at the top of the heatmap. *)
      val matReal =
        Vector.tabulate (k, fn r =>
          let
            val srcR = k - 1 - r
            val rowSum =
              if not normalize then 1.0
              else
                let
                  fun sumC (c, acc) =
                    if c >= k then acc
                    else sumC (c + 1, acc + Real.fromLargeInt (Int64.toLarge (Vector.sub (matV, srcR * k + c))))
                in
                  sumC (0, 0.0)
                end
          in
            Vector.tabulate (k, fn c =>
              let val raw = Real.fromLargeInt (Int64.toLarge (Vector.sub (matV, srcR * k + c)))
              in
                if not normalize then raw
                else if rowSum <= 0.0 then 0.0
                else raw / rowSum
              end)
          end)
      val yNames = Vector.tabulate (k, fn r => Vector.sub (names, k - 1 - r))
      val hm =
        Plot.withColormap (#confusionCmap (#theme opts))
          (Plot.heatmap {xLabels = names, yLabels = yNames, annotate = true} matReal)
      val defTitle = if normalize then "Normalized Confusion Matrix" else "Confusion Matrix"
      val p =
        Plot.withLegend Plot.LegendNone
          (applyBaseOpts (opts, defTitle, "Predicted label", "True label", Plot.plot2d [hm]))
    in
      Plot.single p
    end

  (* ---- 4. calibrationPlot ---- *)

  fun calibrationPlot (opts : plot_opts)
                      {yTrue, yProb, nBins, strategy, label} : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val {probTrue, probPred, ...} =
        MlMetrics.calibrationCurve {nBins = nBins, strategy = strategy, yTrue = yTrue, yProb = yProb}
      val ece = MlMetrics.expectedCalibrationError {nBins = nBins, yTrue = yTrue, yProb = yProb}
      val ptV = Tensor.toRealVector (Tensor.contiguous probTrue)
      val ppV = Tensor.toRealVector (Tensor.contiguous probPred)
      val nPts = RealVector.length ptV
      val relPts = Vector.tabulate (nPts, fn i => (RealVector.sub (ppV, i), RealVector.sub (ptV, i)))
      val probV = Tensor.toRealVector (Tensor.contiguous yProb)
      val probVec = Vector.tabulate (RealVector.length probV, fn i => RealVector.sub (probV, i))
      val th = #theme opts
      val topH = Real.max (70.0, h * 0.66)
      val botH = Real.max (52.0, h - topH - 6.0)
      val diagLayer =
        Plot.withLabel "Perfectly calibrated"
          (Plot.withColor (#baselineColor th)
            (Plot.withDash [4.0, 3.0]
              (Plot.withLineWidth 1.1
                (Plot.line (Vector.fromList [(0.0, 0.0), (1.0, 1.0)])))))
      val relLbl = Option.getOpt (label, "Model") ^ " (ECE = " ^ fmtFixed (3, ece) ^ ")"
      val relLayer =
        Plot.withLabel relLbl
          (Plot.withColor (palColor (th, 0))
            (Plot.withMarker (Plot.MarkerSquare, 3.2)
              (Plot.withLineWidth 1.8
                (Plot.line relPts))))
      val topPlot =
        Plot.withTheme (#plotTheme th)
          (Plot.withSizePt (w, topH)
            (Plot.withTitle (Option.getOpt (#title opts, "Calibration Curve"))
              (Plot.withYLabel (Option.getOpt (#yLabel opts, "Fraction of positives"))
                (Plot.withXLim (0.0, 1.0)
                  (Plot.withYLim (0.0, 1.02)
                    (Plot.withLegend Plot.LegendTopLeft
                      (Plot.plot2d [diagLayer, relLayer])))))))
      val histLayer =
        Plot.withColor (palColor (th, 0))
          (Plot.withFillColor (palColor (th, 0))
            (Plot.histogram {bins = Stats.FixedBins (Int.max (2, nBins)), density = false} probVec))
      val botPlot =
        Plot.withTheme (#plotTheme th)
          (Plot.withSizePt (w, botH)
            (Plot.withXLabel (Option.getOpt (#xLabel opts, "Mean predicted probability"))
              (Plot.withYLabel "Count"
                (Plot.withXLim (0.0, 1.0)
                  (Plot.withLegend Plot.LegendNone
                    (Plot.plot2d [histLayer]))))))
    in
      Plot.col 6.0 [Plot.single topPlot, Plot.single botPlot]
    end

  (* ---- 5. learningCurvePlot & 6. validationCurvePlot ---- *)

  fun summarizeScoreRows (what : string, expectedM : int, scores : Tensor.f64)
      : {mean : real, std : real} vector =
    let
      val (m, nFolds, rv) = check2dF64 (what, scores)
      val () =
        if m <> expectedM then
          failShape (what ^ " row count " ^ Int.toString m ^
                     " does not match expected " ^ Int.toString expectedM)
        else ()
    in
      Vector.tabulate (m, fn i =>
        let
          val base = i * nFolds
          (* Welford running mean avoids overflow on large magnitudes. *)
          fun meanR (j, mu) =
            if j >= nFolds then mu
            else
              let val x = RealVector.sub (rv, base + j)
              in meanR (j + 1, mu + (x - mu) / Real.fromInt (j + 1)) end
          val mu = meanR (0, 0.0)
          fun maxDiff (j, md) =
            if j >= nFolds then md
            else maxDiff (j + 1, Real.max (md, Real.abs (RealVector.sub (rv, base + j) - mu)))
          val md = maxDiff (0, 0.0)
          val sd =
            if Real.== (md, 0.0) orelse not (Real.isFinite md) then 0.0
            else
              let
                fun varScaled (j, acc) =
                  if j >= nFolds then acc
                  else
                    let val r = (RealVector.sub (rv, base + j) - mu) / md
                    in varScaled (j + 1, acc + r * r) end
                val s = md * Math.sqrt (Real.max (0.0, varScaled (0, 0.0) / Real.fromInt nFolds))
              in
                if Real.isFinite s then s else 0.0
              end
        in
          {mean = mu, std = sd}
        end)
    end

  fun curveWithBandLayers (th : MlPlotTheme.t, colorIdx : int, lbl : string,
                           mk : Plot.marker, xs : RealVector.vector,
                           stats : {mean : real, std : real} vector)
      : Plot.layer2d list =
    let
      val m = RealVector.length xs
      val col = palColor (th, colorIdx)
      val bandRows = Vector.tabulate (m, fn i =>
        let val s = Vector.sub (stats, i)
        in {x = RealVector.sub (xs, i), yLo = #mean s - #std s, yHi = #mean s + #std s} end)
      val linePts = Vector.tabulate (m, fn i =>
        (RealVector.sub (xs, i), #mean (Vector.sub (stats, i))))
      val bandLayer =
        Plot.withColor col
          (Plot.withFillColor col
            (Plot.withOpacity (#bandAlpha th)
              (Plot.ribbon bandRows)))
      val lineLayer =
        Plot.withLabel lbl
          (Plot.withColor col
            (Plot.withFillColor col
              (Plot.withMarker (mk, 3.0)
                (Plot.withLineWidth 1.8
                  (Plot.line linePts)))))
    in
      [bandLayer, lineLayer]
    end

  fun learningCurvePlot (opts : plot_opts) {trainSizes, trainScores, testScores} : Plot.figure =
    let
      val _ = validateOpts opts
      val szV = check1dI64 ("trainSizes", trainSizes)
      val m = Vector.length szV
      val xs = RealVector.tabulate (m, fn i => Real.fromLargeInt (Int64.toLarge (Vector.sub (szV, i))))
      val trStats = summarizeScoreRows ("trainScores", m, trainScores)
      val teStats = summarizeScoreRows ("testScores", m, testScores)
      val th = #theme opts
      val layers =
        curveWithBandLayers (th, 0, "Training score", Plot.MarkerCircle, xs, trStats)
        @ curveWithBandLayers (th, 1, "Cross-validation score", Plot.MarkerSquare, xs, teStats)
      val p =
        Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Learning Curve", "Training examples", "Score",
                          Plot.plot2d layers))
    in
      Plot.single p
    end

  fun validationCurvePlot (opts : plot_opts)
                          {paramValues, trainScores, testScores, logX} : Plot.figure =
    let
      val _ = validateOpts opts
      val pv = check1dF64 ("paramValues", paramValues)
      val m = RealVector.length pv
      val () =
        if logX then
          let
            fun chk i =
              if i >= m then ()
              else if RealVector.sub (pv, i) <= 0.0 then
                failInput "paramValues must be strictly positive when logX = true"
              else chk (i + 1)
          in chk 0 end
        else ()
      val trStats = summarizeScoreRows ("trainScores", m, trainScores)
      val teStats = summarizeScoreRows ("testScores", m, testScores)
      val th = #theme opts
      val layers =
        curveWithBandLayers (th, 0, "Training score", Plot.MarkerCircle, pv, trStats)
        @ curveWithBandLayers (th, 1, "Cross-validation score", Plot.MarkerSquare, pv, teStats)
      val p0 =
        Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Validation Curve", "Parameter value", "Score",
                          Plot.plot2d layers))
      val p1 = if logX then Plot.withXScale VizScale.Log10 p0 else p0
    in
      Plot.single p1
    end

  (* ---- 7. decisionBoundaryPlot ---- *)

  fun decisionBoundaryPlot (opts : plot_opts)
                           {x, y, predictFn, resolution, padding} : Plot.figure =
    let
      val _ = validateOpts opts
      val () =
        if resolution < 5 orelse resolution > 512 then
          failCfg "decisionBoundaryPlot resolution must be in [5, 512]"
        else if not (Real.isFinite padding) orelse padding < 0.0 then
          failCfg "decisionBoundaryPlot padding must be finite and >= 0.0"
        else
          let
            val resInf = IntInf.fromInt resolution
            val gridBytes = IntInf.* (IntInf.* (resInf, resInf), IntInf.fromInt 16)
          in
            if IntInf.> (gridBytes, #maxBytes MlError.defaultLimits) then
              MlError.fail (MlError.LimitExceeded, "decisionBoundaryPlot grid exceeds maxBytes")
            else ()
          end
      val (n, p, xv) = check2dF64 ("x", x)
      val () =
        if p <> 2 then
          failShape ("decisionBoundaryPlot requires 2-D features [n, 2], got p = " ^ Int.toString p)
        else ()
      val yv = check1dI64 ("y", y)
      val () =
        if Vector.length yv <> n then
          failShape "x and y must have matching sample counts"
        else ()

      val (xMin0, xMax0, yMin0, yMax0) =
        let
          fun lp (i, x0, x1, y0, y1) =
            if i >= n then (x0, x1, y0, y1)
            else
              let
                val xi = RealVector.sub (xv, 2 * i)
                val yi = RealVector.sub (xv, 2 * i + 1)
              in
                lp (i + 1, Real.min (x0, xi), Real.max (x1, xi),
                    Real.min (y0, yi), Real.max (y1, yi))
              end
          val x0 = RealVector.sub (xv, 0)
          val y0 = RealVector.sub (xv, 1)
        in
          lp (1, x0, x0, y0, y0)
        end
      fun axisBounds (lo0 : real, hi0 : real) : real * real =
        if not (hasNonZeroSpan (lo0, hi0)) then
          paddedRange (lo0, hi0, Real.max (padding, 0.1))
        else
          let
            val span = hi0 - lo0
            val eff = if Real.isFinite span then Real.max (1.0, span) else span
            val pad = if Real.isFinite eff then padding * eff else 0.0
            val lo = lo0 - pad
            val hi = hi0 + pad
          in
            if Real.isFinite lo andalso Real.isFinite hi andalso hi > lo then (lo, hi)
            else (lo0, hi0)
          end
      val (xLo, xHi) = axisBounds (xMin0, xMax0)
      val (yLo, yHi) = axisBounds (yMin0, yMax0)

      val totalPts = resolution * resolution
      val gridArr = RealArray.array (totalPts * 2, 0.0)
      val resM1 = Real.fromInt (resolution - 1)
      fun lerpAxis (lo : real, hi : real, idx : int) : real =
        if idx <= 0 then lo
        else if idx >= resolution - 1 then hi
        else
          let
            val t = Real.fromInt idx / resM1
            val d = hi - lo
          in
            if Real.isFinite d then lo + t * d
            else (1.0 - t) * lo + t * hi
          end
      fun fillG iy =
        if iy >= resolution then ()
        else
          let
            val yy = lerpAxis (yLo, yHi, iy)
            fun fillX ix =
              if ix >= resolution then ()
              else
                let
                  val xx = lerpAxis (xLo, xHi, ix)
                  val idx = (iy * resolution + ix) * 2
                in
                  RealArray.update (gridArr, idx, xx);
                  RealArray.update (gridArr, idx + 1, yy);
                  fillX (ix + 1)
                end
          in
            fillX 0;
            fillG (iy + 1)
          end
      val () = fillG 0
      val gridTensor = Tensor.fromRealVector ([totalPts, 2], RealArray.vector gridArr)
      val rawPred = Tensor.contiguous (predictFn gridTensor)
      val predRv = Tensor.toRealVector rawPred
      val () = checkFiniteRv ("predictFn output", predRv)
      val (kOut, isDiscrete) =
        case Tensor.shape rawPred of
          [m] =>
            if m <> totalPts then failShape "predictFn output length mismatch"
            else (1, false)
        | [m, k] =>
            if m <> totalPts orelse k < 1 then failShape "predictFn output shape mismatch"
            else (k, k > 2)
        | s => failShape ("predictFn must return 1-D or 2-D tensor, got rank " ^
                          Int.toString (List.length s))
      val fieldArr = RealArray.array (totalPts, 0.0)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val () =
        let
          fun lp idx =
            if idx >= totalPts then ()
            else
              let
                val v =
                  if kOut = 1 then RealVector.sub (predRv, idx)
                  else if kOut = 2 then RealVector.sub (predRv, idx * 2 + 1)
                  else
                    let
                      val base = idx * kOut
                      fun argm (c, bestC, bestV) =
                        if c >= kOut then Real.fromInt bestC
                        else
                          let val vc = RealVector.sub (predRv, base + c)
                          in if vc > bestV then argm (c + 1, c, vc) else argm (c + 1, bestC, bestV) end
                    in
                      argm (1, 0, RealVector.sub (predRv, base))
                    end
              in
                RealArray.update (fieldArr, idx, v);
                if v < !zMinR then zMinR := v else ();
                if v > !zMaxR then zMaxR := v else ();
                lp (idx + 1)
              end
        in
          lp 0
        end
      val fieldV = RealArray.vector fieldArr

      fun evalInterp (px : real, py : real) : real =
        let
          val cx = clamp01 (fracInRange (px, xLo, xHi)) * resM1
          val cy = clamp01 (fracInRange (py, yLo, yHi)) * resM1
        in
          if isDiscrete then
            let
              val ix = Int.max (0, Int.min (resolution - 1, Real.round cx))
              val iy = Int.max (0, Int.min (resolution - 1, Real.round cy))
            in
              RealVector.sub (fieldV, iy * resolution + ix)
            end
          else
            let
              val ix0 = Int.max (0, Int.min (resolution - 2, Real.floor cx))
              val iy0 = Int.max (0, Int.min (resolution - 2, Real.floor cy))
              val tx = clamp01 (cx - Real.fromInt ix0)
              val ty = clamp01 (cy - Real.fromInt iy0)
              val f00 = RealVector.sub (fieldV, iy0 * resolution + ix0)
              val f10 = RealVector.sub (fieldV, iy0 * resolution + ix0 + 1)
              val f01 = RealVector.sub (fieldV, (iy0 + 1) * resolution + ix0)
              val f11 = RealVector.sub (fieldV, (iy0 + 1) * resolution + ix0 + 1)
              val a = f00 + tx * (f10 - f00)
              val b = f01 + tx * (f11 - f01)
            in
              a + ty * (b - a)
            end
        end

      (* Collect sorted unique class labels and bucket samples in O(n log k). *)
      val uniqueClasses = sortedUniqueI64 yv
      val kClasses = Vector.length uniqueClasses
      val buckets = Array.array (kClasses, ([] : (real * real) list))
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val ci = bsearchI64 (uniqueClasses, Vector.sub (yv, i))
                val pt = (RealVector.sub (xv, 2 * i), RealVector.sub (xv, 2 * i + 1))
              in
                Array.update (buckets, ci, pt :: Array.sub (buckets, ci));
                lp (i + 1)
              end
        in
          lp 0
        end
      val th = #theme opts
      val scatterLayers =
        List.tabulate (kClasses, fn ci =>
          let
            val cls = Vector.sub (uniqueClasses, ci)
            val pts = Vector.fromList (List.rev (Array.sub (buckets, ci)))
            val col = palColor (th, ci)
          in
            Plot.withLabel ("Class " ^ Int64.toString cls)
              (Plot.withColor col
                (Plot.withFillColor col
                  (Plot.withMarker (Plot.MarkerCircle, 3.2)
                    (Plot.scatter pts))))
          end)

      val bgLayer =
        if hasNonZeroSpan (!zMinR, !zMaxR) then
          let
            val nLevels = if isDiscrete then Int.max (2, Int.max (kOut, kClasses) + 1) else 9
          in
            [Plot.withOpacity 0.45
              (Plot.withColormap (#shapDivergingCmap th)
                (Plot.contour2d ({
                  xRange = (xLo, xHi),
                  yRange = (yLo, yHi),
                  grid = (resolution - 1, resolution - 1),
                  levels = nLevels,
                  filled = true,
                  showLabels = false
                }, evalInterp)))]
          end
        else []

      val p0 =
        Plot.withXLim (xLo, xHi)
          (Plot.withYLim (yLo, yHi)
            (Plot.withLegend Plot.LegendAuto
              (applyBaseOpts (opts, "Decision Boundary", "Feature 0", "Feature 1",
                              Plot.plot2d (bgLayer @ scatterLayers)))))
    in
      Plot.single p0
    end

  (* ---- 8. dendrogramPlot ---- *)

  datatype dend_frame =
      DendEnter of int
    | DendExit of int * int * int

  fun dendrogramPlot (opts : plot_opts)
                     {linkage, labels, colorThreshold, leafRotationDeg} : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val (rows, cols, zv) = check2dF64 ("linkage", linkage)
      val () =
        if cols <> 4 then
          failShape "dendrogramPlot linkage must have 4 columns [c1, c2, dist, count]"
        else if not (Real.isFinite leafRotationDeg) then
          failCfg "leafRotationDeg must be finite"
        else ()
      val n = rows + 1
      val leafNames = checkNamesOpt ("labels", n, labels)
      val () =
        case colorThreshold of
          NONE => ()
        | SOME ct =>
            if not (Real.isFinite ct) orelse ct < 0.0 then
              failCfg "colorThreshold must be finite and >= 0.0"
            else ()

      val leftChild = Array.array (rows, 0)
      val rightChild = Array.array (rows, 0)
      val mergeDist = RealArray.array (rows, 0.0)
      val used = Array.array (2 * n - 1, false)
      val maxDistR = ref 0.0
      fun parseNodeIdx (vf : real, limit : int) : int =
        if not (Real.isFinite vf) orelse vf < 0.0 orelse vf >= Real.fromInt limit
           orelse not (Real.== (vf, Real.realRound vf)) then
          failInput "dendrogramPlot linkage contains invalid or non-integer node indices"
        else
          Real.round vf
      val () =
        let
          fun lp r =
            if r >= rows then ()
            else
              let
                val base = r * 4
                val newId = n + r
                val c1 = parseNodeIdx (RealVector.sub (zv, base), newId)
                val c2 = parseNodeIdx (RealVector.sub (zv, base + 1), newId)
                val d = RealVector.sub (zv, base + 2)
                val cnt = RealVector.sub (zv, base + 3)
              in
                if c1 = c2 then
                  failInput "dendrogramPlot linkage contains invalid or cyclic node indices"
                else if Array.sub (used, c1) orelse Array.sub (used, c2) then
                  failInput "dendrogramPlot linkage node merged multiple times"
                else if d < 0.0 orelse cnt < 2.0 then
                  failInput "dendrogramPlot linkage distance or count is invalid"
                else
                  (Array.update (used, c1, true);
                   Array.update (used, c2, true);
                   Array.update (leftChild, r, c1);
                   Array.update (rightChild, r, c2);
                   RealArray.update (mergeDist, r, d);
                   if d > !maxDistR then maxDistR := d else ();
                   lp (r + 1))
              end
        in
          lp 0
        end

      val thresh = Option.getOpt (colorThreshold, 0.7 * (!maxDistR))
      val leafOrderRev = ref ([] : int list)
      val nodeX = RealArray.array (2 * n - 1, 0.0)
      val nodeH = RealArray.array (2 * n - 1, 0.0)
      val nextLeafX = ref 0

      (* Iterative post-order traversal: O(1) call stack even on deep caterpillar trees. *)
      fun runTraverse [] = ()
        | runTraverse (DendEnter id :: rest) =
            if id < n then
              let val xi = !nextLeafX
              in
                nextLeafX := xi + 1;
                leafOrderRev := id :: !leafOrderRev;
                RealArray.update (nodeX, id, Real.fromInt xi);
                RealArray.update (nodeH, id, 0.0);
                runTraverse rest
              end
            else
              let
                val r = id - n
                val l = Array.sub (leftChild, r)
                val rt = Array.sub (rightChild, r)
              in
                runTraverse (DendEnter l :: DendEnter rt :: DendExit (id, l, rt) :: rest)
              end
        | runTraverse (DendExit (id, l, rt) :: rest) =
            let
              val r = id - n
              val xl = RealArray.sub (nodeX, l)
              val xr = RealArray.sub (nodeX, rt)
            in
              RealArray.update (nodeX, id, 0.5 * (xl + xr));
              RealArray.update (nodeH, id, RealArray.sub (mergeDist, r));
              runTraverse rest
            end

      val rootId = 2 * n - 2
      val () = runTraverse [DendEnter rootId]
      val leafOrder = Vector.fromList (List.rev (!leafOrderRev))

      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val mutedCol = #mutedForeground baseTheme
      val nextClusterCol = ref 0
      val branchColor = Array.array (rows, mutedCol)

      (* Iterative pre-order color propagation: stack-safe on deep trees. *)
      fun runColors [] = ()
        | runColors ((id, inheritedCol) :: rest) =
            if id < n then runColors rest
            else
              let
                val r = id - n
                val hv = RealArray.sub (mergeDist, r)
                val colOpt =
                  case inheritedCol of
                    SOME c => SOME c
                  | NONE =>
                      if hv < thresh orelse (Real.<= (thresh, 0.0) andalso Real.<= (hv, 0.0)) then
                        let
                          val ci = !nextClusterCol
                          val () = nextClusterCol := ci + 1
                        in
                          SOME (palColor (th, ci))
                        end
                      else NONE
                val col = Option.getOpt (colOpt, mutedCol)
                val l = Array.sub (leftChild, r)
                val rt = Array.sub (rightChild, r)
              in
                Array.update (branchColor, r, col);
                runColors ((l, colOpt) :: (rt, colOpt) :: rest)
              end
      val () = runColors [(rootId, NONE)]

      val yMax =
        if !maxDistR <= 0.0 then 1.0
        else if Real.isFinite (!maxDistR * 1.08) then !maxDistR * 1.08
        else !maxDistR
      val xLo = ~0.6
      val xHi = Real.fromInt (n - 1) + 0.6
      val titleStr = Option.getOpt (#title opts, "Hierarchical Dendrogram")
      val xLblStr = Option.getOpt (#xLabel opts, "Sample")
      val yLblStr = Option.getOpt (#yLabel opts, "Distance")
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 100.0, 90.0)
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

            val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
            val estH = Real.max (40.0, safeH - topM - 54.0)
            val yTicks = VizScale.ticks {
              scale = VizScale.Linear,
              minVal = 0.0,
              maxVal = yMax,
              targetCount = Int.max (3, Int.min (7, Real.round (estH / 34.0))),
              availablePt = estH,
              labelSizePt = #tickLabelSizePt pt
            }
            val maxYT =
              List.foldl (fn (tk, mw) =>
                if not (#major tk) then mw
                else
                  let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label tk)
                  in Real.max (mw, #widthPt p) end) 18.0 yTicks
            val rotRad = Real.abs leafRotationDeg * 3.141592653589793 / 180.0
            val stepStride = Int.max (1, n div 24)
            val maxLeafW =
              let
                fun scanPos (pos, mw) =
                  if pos >= n then mw
                  else if pos mod stepStride <> 0 andalso n > 28 then scanPos (pos + 1, mw)
                  else
                    let
                      val leafId = Vector.sub (leafOrder, pos)
                      val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignCenter,
                                          Vector.sub (leafNames, leafId))
                    in scanPos (pos + 1, Real.max (mw, #widthPt p)) end
              in scanPos (0, 10.0) end
            val leafH =
              Real.max (#tickLabelSizePt pt * 1.2,
                Real.min (64.0, #tickLabelSizePt pt * 1.4 * Real.abs (Math.cos rotRad)
                                + maxLeafW * Real.abs (Math.sin rotRad)))
            val leftM = 10.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0) + maxYT + 8.0
            val botM = 12.0 + leafH + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0)
            val rightM = 14.0
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 30.0, 30.0)

            fun toScr (dx : real, dy : real) : G2.point =
              G2.pt (pMinX + fracInRange (dx, xLo, xHi) * pW,
                     pMaxY - fracInRange (dy, 0.0, yMax) * pH)

            val yNodes = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val py = #y (toScr (xLo, #value tk))
                in
                  if py < pMinY - 0.5 orelse py > pMaxY + 0.5 then []
                  else
                    [
                      if #showMajorGrid pt then
                        lineSeg (G2.pt (pMinX, py), G2.pt (pMaxX, py), #gridColor pt, 0.6, [])
                      else Draw.Empty,
                      lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 4.0, py), fg, 0.75, []),
                      rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, py, 0.0, fg, FontLayout.AlignRight, #label tk)
                    ]
                end) yTicks)

            val leafNodes = List.tabulate (n, fn pos =>
              if pos mod stepStride <> 0 andalso n > 28 then Draw.Empty
              else
                let
                  val leafId = Vector.sub (leafOrder, pos)
                  val lbl = Vector.sub (leafNames, leafId)
                  val px = #x (toScr (Real.fromInt pos, 0.0))
                  val tick = lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 3.5), fg, 0.7, [])
                  val align = if Real.abs leafRotationDeg > 15.0 then FontLayout.AlignRight else FontLayout.AlignCenter
                  val txt = rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 7.0 + 0.35 * leafH,
                                         ~leafRotationDeg, fg, align, lbl)
                in
                  Draw.Group [tick, txt]
                end)

            val branchNodes = List.tabulate (rows, fn r =>
              let
                val l = Array.sub (leftChild, r)
                val rt = Array.sub (rightChild, r)
                val hCur = RealArray.sub (mergeDist, r)
                val pL0 = toScr (RealArray.sub (nodeX, l), RealArray.sub (nodeH, l))
                val pL1 = toScr (RealArray.sub (nodeX, l), hCur)
                val pR1 = toScr (RealArray.sub (nodeX, rt), hCur)
                val pR0 = toScr (RealArray.sub (nodeX, rt), RealArray.sub (nodeH, rt))
                val col = Array.sub (branchColor, r)
              in
                Draw.Stroke {
                  contours = P.polyline (Vector.fromList [pL0, pL1, pR1, pR0]),
                  style = {widthPt = 1.4, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
                  paint = Draw.Solid col
                }
              end)

            val threshNode =
              if thresh > 0.0 andalso thresh < yMax then
                let val py = #y (toScr (xLo, thresh))
                in lineSeg (G2.pt (pMinX, py), G2.pt (pMaxX, py), #baselineColor th, 0.9, [4.0, 3.0]) end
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
            val tNode =
              case titleP of
                NONE => Draw.Empty
              | SOME tp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt tp, 6.0), tp, fg)
            val xLNode =
              case xLabP of
                NONE => Draw.Empty
              | SOME xp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 5.0), xp, fg)
            val yLNode =
              case yLabP of
                NONE => Draw.Empty
              | SOME yp => rotatedText (book, pt, #axisLabelSizePt pt, 6.0 + 0.5 * #heightPt yp,
                                      pMinY + 0.5 * pH, ~90.0, fg, FontLayout.AlignCenter, yLblStr)
          in
            {
              scene = {
                widthPt = safeW,
                heightPt = safeH,
                background = SOME (#background baseTheme),
                root = Draw.Group ([bg] @ yNodes @ branchNodes @ [threshNode, spines] @ leafNodes @ [tNode, xLNode, yLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 9. screePlot ---- *)

  fun screePlot (opts : plot_opts) {explainedVarianceRatio, showCumulative} : Plot.figure =
    let
      val _ = validateOpts opts
      val evr = check1dF64 ("explainedVarianceRatio", explainedVarianceRatio)
      val k = RealVector.length evr
      val () =
        let
          fun chk i =
            if i >= k then ()
            else if RealVector.sub (evr, i) < 0.0 then
              failInput "explainedVarianceRatio entries must be >= 0.0"
            else chk (i + 1)
        in chk 0 end
      val th = #theme opts
      val barItems = List.tabulate (k, fn i => ("PC" ^ Int.toString (i + 1), RealVector.sub (evr, i)))
      val barLayer =
        Plot.withLabel "Individual"
          (Plot.withFillColor (palColor (th, 0))
            (Plot.bar barItems))
      val (layers, maxY) =
        if not showCumulative then
          let
            val maxSingle = RealVector.foldl Real.max 0.0 evr
          in
            ([barLayer], maxSingle)
          end
        else
          let
            val cumR = ref 0.0
            val cumPts = Vector.tabulate (k, fn i =>
              let val c = !cumR + RealVector.sub (evr, i)
              in cumR := c; (Real.fromInt i, c) end)
            val cumLayer =
              Plot.withLabel "Cumulative"
                (Plot.withColor (palColor (th, 1))
                  (Plot.withFillColor (palColor (th, 1))
                    (Plot.withMarker (Plot.MarkerCircle, 3.0)
                      (Plot.withLineWidth 1.8
                        (Plot.line cumPts)))))
          in
            ([barLayer, cumLayer], !cumR)
          end
      val yTop =
        if Real.isFinite maxY andalso maxY * 1.05 > 1.05 andalso Real.isFinite (maxY * 1.05) then
          maxY * 1.05
        else 1.05
      val p =
        Plot.withYLim (0.0, yTop)
          (Plot.withLegend Plot.LegendAuto
            (applyBaseOpts (opts, "PCA Scree Plot", "Principal Component",
                            "Explained Variance Ratio", Plot.plot2d layers)))
    in
      Plot.single p
    end

  (* ---- 10. biplot ---- *)

  fun biplot (opts : plot_opts)
             {scores, loadings, featureNames, labels, pcIndices = (pc1, pc2), scaleArrows}
      : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val (n, k, scoresV) = check2dF64 ("scores", scores)
      val (kl, p, loadV) = check2dF64 ("loadings", loadings)
      val () =
        if kl <> k then
          failShape ("loadings row count " ^ Int.toString kl ^
                     " must match scores component count " ^ Int.toString k)
        else if pc1 < 0 orelse pc1 >= k orelse pc2 < 0 orelse pc2 >= k orelse pc1 = pc2 then
          failInput "biplot pcIndices must be distinct valid component indices"
        else if not (Real.isFinite scaleArrows) orelse scaleArrows <= 0.0 then
          failCfg "scaleArrows must be finite and > 0.0"
        else ()
      val fNames = checkNamesOpt ("featureNames", p, featureNames)
      val lblOpt =
        case labels of
          NONE => NONE
        | SOME lt =>
            let val lv = check1dI64 ("labels", lt)
            in
              if Vector.length lv <> n then
                failShape "labels length must match scores sample count"
              else SOME lv
            end

      val maxScoreAbs =
        let
          fun lp (i, acc) =
            if i >= n then acc
            else
              let
                val s1 = Real.abs (RealVector.sub (scoresV, i * k + pc1))
                val s2 = Real.abs (RealVector.sub (scoresV, i * k + pc2))
              in
                lp (i + 1, Real.max (acc, Real.max (s1, s2)))
              end
        in
          lp (0, 0.0)
        end
      val maxLoadAbs =
        let
          fun lp (j, acc) =
            if j >= p then acc
            else
              let
                val l1 = Real.abs (RealVector.sub (loadV, pc1 * p + j))
                val l2 = Real.abs (RealVector.sub (loadV, pc2 * p + j))
              in
                lp (j + 1, Real.max (acc, Real.max (l1, l2)))
              end
        in
          lp (0, 0.0)
        end
      val arrowScale =
        if maxLoadAbs <= 0.0 orelse maxScoreAbs <= 0.0 then 0.0
        else
          let val sc = scaleArrows * 0.85 * (maxScoreAbs / maxLoadAbs)
          in if Real.isFinite sc then sc else scaleArrows end

      val (xMin0, xMax0, yMin0, yMax0) =
        let
          fun scanS (i, x0, x1, y0, y1) =
            if i >= n then (x0, x1, y0, y1)
            else
              let
                val vx = RealVector.sub (scoresV, i * k + pc1)
                val vy = RealVector.sub (scoresV, i * k + pc2)
              in
                scanS (i + 1, Real.min (x0, vx), Real.max (x1, vx),
                       Real.min (y0, vy), Real.max (y1, vy))
              end
          val (sx0, sx1, sy0, sy1) = scanS (0, 0.0, 0.0, 0.0, 0.0)
          fun scanL (j, x0, x1, y0, y1) =
            if j >= p then (x0, x1, y0, y1)
            else
              let
                val ax = arrowScale * RealVector.sub (loadV, pc1 * p + j)
                val ay = arrowScale * RealVector.sub (loadV, pc2 * p + j)
              in
                scanL (j + 1, Real.min (x0, ax), Real.max (x1, ax),
                       Real.min (y0, ay), Real.max (y1, ay))
              end
        in
          scanL (0, sx0, sx1, sy0, sy1)
        end
      val (xLo, xHi) = paddedRange (xMin0, xMax0, 0.12)
      val (yLo, yHi) = paddedRange (yMin0, yMax0, 0.12)

      val uniqueClasses =
        case lblOpt of
          NONE => Vector.fromList []
        | SOME lv => sortedUniqueI64 lv

      fun classIndexOf c = bsearchI64 (uniqueClasses, c)

      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val titleStr = Option.getOpt (#title opts, "PCA Biplot")
      val xLblStr = Option.getOpt (#xLabel opts, "PC" ^ Int.toString (pc1 + 1))
      val yLblStr = Option.getOpt (#yLabel opts, "PC" ^ Int.toString (pc2 + 1))
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 100.0, 90.0)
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
            val legEntries =
              List.tabulate (Vector.length uniqueClasses, fn ci =>
                {
                  label = "Class " ^ Int64.toString (Vector.sub (uniqueClasses, ci)),
                  color = palColor (th, ci),
                  dash = [],
                  isPatch = false,
                  marker = VizLegend.MarkerCircle,
                  tagId = ~1
                })
            val legMeas =
              if List.null legEntries then NONE
              else SOME (VizLegend.measure {book = book, theme = baseTheme, fontSizePt = #legendSizePt pt, entries = legEntries})
            val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
            val estH = Real.max (40.0, safeH - topM - 44.0)
            val yTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = yLo, maxVal = yHi,
              targetCount = Int.max (3, Int.min (7, Real.round (estH / 34.0))),
              availablePt = estH, labelSizePt = #tickLabelSizePt pt
            }
            val maxYT =
              List.foldl (fn (tk, mw) =>
                if not (#major tk) then mw
                else
                  let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label tk)
                  in Real.max (mw, #widthPt p) end) 18.0 yTicks
            val leftM = 10.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0) + maxYT + 8.0
            val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 8.0
            val rightM = 12.0 + (case legMeas of SOME lm => #widthPt lm + 10.0 | NONE => 0.0)
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 30.0, 30.0)
            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
              targetCount = Int.max (3, Int.min (8, Real.round (pW / 55.0))),
              availablePt = pW, labelSizePt = #tickLabelSizePt pt
            }
            fun toScr (vx : real, vy : real) : G2.point =
              G2.pt (pMinX + fracInRange (vx, xLo, xHi) * pW,
                     pMaxY - fracInRange (vy, yLo, yHi) * pH)

            val xGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val px = #x (toScr (#value tk, yLo))
                in
                  if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                  else [
                    if #showMajorGrid pt then lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, []) else Draw.Empty,
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt, 0.0, fg, FontLayout.AlignCenter, #label tk)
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
                    lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 4.0, py), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, py, 0.0, fg, FontLayout.AlignRight, #label tk)
                  ]
                end) yTicks)

            val originPt = toScr (0.0, 0.0)
            val axesCross = Draw.Group [
              lineSeg (G2.pt (pMinX, #y originPt), G2.pt (pMaxX, #y originPt), #baselineColor th, 0.7, [3.0, 3.0]),
              lineSeg (G2.pt (#x originPt, pMinY), G2.pt (#x originPt, pMaxY), #baselineColor th, 0.7, [3.0, 3.0])
            ]
            val ptsNode = Draw.Group (List.tabulate (n, fn i =>
              let
                val sp = toScr (RealVector.sub (scoresV, i * k + pc1), RealVector.sub (scoresV, i * k + pc2))
                val cIdx = case lblOpt of NONE => 0 | SOME lv => classIndexOf (Vector.sub (lv, i))
                val col = Color.withAlpha 0.80 (palColor (th, cIdx))
              in
                VizLegend.markerNode (VizLegend.MarkerCircle, sp, 2.8, col, #panelBackground pt, 0.4)
              end))

            val arrCol = #highlightColor th
            val arrowsNode = Draw.Group (List.tabulate (p, fn j =>
              let
                val ax = arrowScale * RealVector.sub (loadV, pc1 * p + j)
                val ay = arrowScale * RealVector.sub (loadV, pc2 * p + j)
                val tip = toScr (ax, ay)
                val lblPt = toScr (ax * 1.07, ay * 1.07)
                val fnm = Vector.sub (fNames, j)
                val align =
                  if ax > 0.1 * maxScoreAbs then FontLayout.AlignLeft
                  else if ax < ~0.1 * maxScoreAbs then FontLayout.AlignRight
                  else FontLayout.AlignCenter
                val txt = Draw.labelHalo {
                  haloColor = Color.withAlpha 0.82 (#panelBackground pt),
                  haloWidthPt = 1.2,
                  node = rotatedText (book, pt, #tickLabelSizePt pt, #x lblPt, #y lblPt, 0.0, fg, align, fnm)
                }
              in
                Draw.Group [arrowNode (originPt, tip, arrCol, 1.4, 5.5), txt]
              end))

            val legNode =
              case legMeas of
                NONE => Draw.Empty
              | SOME lm =>
                  VizLegend.build {
                    theme = baseTheme,
                    origin = G2.pt (pMaxX + 8.0, pMinY),
                    fontSizePt = #legendSizePt pt,
                    measured = lm
                  }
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
                root = Draw.Group ([bg] @ xGridTicks @ yGridTicks @ [axesCross, ptsNode, arrowsNode, spines, legNode, tNode, xLNode, yLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 11. embeddingPlot ---- *)

  fun embeddingPlot (opts : plot_opts) {embedding, colorBy, dims = (d0, d1)} : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val (n, d, embV) = check2dF64 ("embedding", embedding)
      val () =
        if d < 2 then failShape "embedding must have at least 2 columns"
        else if d0 < 0 orelse d0 >= d orelse d1 < 0 orelse d1 >= d orelse d0 = d1 then
          failInput "embeddingPlot dims must be distinct indices in [0, nDims)"
        else ()
      val th = #theme opts
      val defX = "Component " ^ Int.toString (d0 + 1)
      val defY = "Component " ^ Int.toString (d1 + 1)
    in
      case colorBy of
        ColorNone =>
          let
            val pts = Vector.tabulate (n, fn i =>
              (RealVector.sub (embV, i * d + d0), RealVector.sub (embV, i * d + d1)))
            val layer =
              Plot.withColor (palColor (th, 0))
                (Plot.withFillColor (palColor (th, 0))
                  (Plot.withMarker (Plot.MarkerCircle, 2.8)
                    (Plot.scatter pts)))
            val p =
              Plot.withLegend Plot.LegendNone
                (applyBaseOpts (opts, "2-D Embedding", defX, defY, Plot.plot2d [layer]))
          in
            Plot.single p
          end
      | ColorDiscrete {labels, classNames} =>
          let
            val lv = check1dI64 ("labels", labels)
            val () =
              if Vector.length lv <> n then
                failShape "labels length must match embedding sample count"
              else ()
            val uniqueClasses = sortedUniqueI64 lv
            val k = Vector.length uniqueClasses
            val cNamesOpt =
              case classNames of
                NONE => NONE
              | SOME cn =>
                  if Vector.length cn <> k then
                    failShape "classNames length does not match number of unique labels"
                  else SOME cn
            val buckets = Array.array (k, ([] : (real * real) list))
            val () =
              let
                fun lp i =
                  if i >= n then ()
                  else
                    let
                      val ci = bsearchI64 (uniqueClasses, Vector.sub (lv, i))
                      val pt = (RealVector.sub (embV, i * d + d0), RealVector.sub (embV, i * d + d1))
                    in
                      Array.update (buckets, ci, pt :: Array.sub (buckets, ci));
                      lp (i + 1)
                    end
              in
                lp 0
              end
            val layers = List.tabulate (k, fn ci =>
              let
                val cls = Vector.sub (uniqueClasses, ci)
                val pts = Vector.fromList (List.rev (Array.sub (buckets, ci)))
                val col = palColor (th, ci)
                val lbl =
                  case cNamesOpt of
                    SOME cn => Vector.sub (cn, ci)
                  | NONE => "Class " ^ Int64.toString cls
              in
                Plot.withLabel lbl
                  (Plot.withColor col
                    (Plot.withFillColor col
                      (Plot.withMarker (Plot.MarkerCircle, 2.8)
                        (Plot.scatter pts))))
              end)
            val p =
              Plot.withLegend Plot.LegendAuto
                (applyBaseOpts (opts, "2-D Embedding", defX, defY, Plot.plot2d layers))
          in
            Plot.single p
          end
      | ColorContinuous {values, label, cmap} =>
          let
            val vv = check1dF64 ("values", values)
            val () =
              if RealVector.length vv <> n then
                failShape "values length must match embedding sample count"
              else ()
            val (xMin0, xMax0, yMin0, yMax0, vMin0, vMax0) =
              let
                fun lp (i, x0, x1, y0, y1, v0, v1) =
                  if i >= n then (x0, x1, y0, y1, v0, v1)
                  else
                    let
                      val xx = RealVector.sub (embV, i * d + d0)
                      val yy = RealVector.sub (embV, i * d + d1)
                      val vvI = RealVector.sub (vv, i)
                    in
                      lp (i + 1, Real.min (x0, xx), Real.max (x1, xx),
                          Real.min (y0, yy), Real.max (y1, yy),
                          Real.min (v0, vvI), Real.max (v1, vvI))
                    end
                val x0 = RealVector.sub (embV, d0)
                val y0 = RealVector.sub (embV, d1)
                val v0 = RealVector.sub (vv, 0)
              in lp (1, x0, x0, y0, y0, v0, v0) end
            val (xLo, xHi) = paddedRange (xMin0, xMax0, 0.06)
            val (yLo, yHi) = paddedRange (yMin0, yMax0, 0.06)
            val (vLo, vHi) =
              if hasNonZeroSpan (vMin0, vMax0) then (vMin0, vMax0)
              else paddedRange (vMin0, vMax0, 0.0)
            val pt = #plotTheme th
            val baseTheme = #base pt
            val fg = #foreground baseTheme
            val useCmap = Option.getOpt (cmap, #colormap baseTheme)
            val cs = VizScale.Sequential useCmap
            val titleStr = Option.getOpt (#title opts, "2-D Embedding")
            val xLblStr = Option.getOpt (#xLabel opts, defX)
            val yLblStr = Option.getOpt (#yLabel opts, defY)
          in
            VizFigure.single (VizFigure.makePanel {
              sizePt = (w, h),
              render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
                let
                  val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 100.0, 90.0)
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
                  val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
                  val estH = Real.max (40.0, safeH - topM - 44.0)
                  val yTicks = VizScale.ticks {
                    scale = VizScale.Linear, minVal = yLo, maxVal = yHi,
                    targetCount = Int.max (3, Int.min (7, Real.round (estH / 34.0))),
                    availablePt = estH, labelSizePt = #tickLabelSizePt pt
                  }
                  val maxYT =
                    List.foldl (fn (tk, mw) =>
                      if not (#major tk) then mw
                      else
                        let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label tk)
                        in Real.max (mw, #widthPt p) end) 18.0 yTicks
                  val leftM = 10.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0) + maxYT + 8.0
                  val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 8.0
                  val rightM = 66.0
                  val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
                    safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 30.0, 30.0)
                  val xTicks = VizScale.ticks {
                    scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
                    targetCount = Int.max (3, Int.min (8, Real.round (pW / 55.0))),
                    availablePt = pW, labelSizePt = #tickLabelSizePt pt
                  }
                  fun toScr (vx : real, vy : real) : G2.point =
                    G2.pt (pMinX + fracInRange (vx, xLo, xHi) * pW,
                           pMaxY - fracInRange (vy, yLo, yHi) * pH)

                  val xGridTicks = List.concat (List.map (fn tk =>
                    if not (#major tk) then []
                    else
                      let val px = #x (toScr (#value tk, yLo))
                      in
                        if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                        else [
                          if #showMajorGrid pt then lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, []) else Draw.Empty,
                          lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                          rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt, 0.0, fg, FontLayout.AlignCenter, #label tk)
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
                          lineSeg (G2.pt (pMinX, py), G2.pt (pMinX - 4.0, py), fg, 0.75, []),
                          rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, py, 0.0, fg, FontLayout.AlignRight, #label tk)
                        ]
                      end) yTicks)
                  val ptsNode = Draw.Group (List.tabulate (n, fn i =>
                    let
                      val sp = toScr (RealVector.sub (embV, i * d + d0), RealVector.sub (embV, i * d + d1))
                      val col = VizScale.sampleColor (cs, (vLo, vHi)) (RealVector.sub (vv, i))
                    in
                      VizLegend.markerNode (VizLegend.MarkerCircle, sp, 2.8, Color.withAlpha 0.85 col, #panelBackground pt, 0.4)
                    end))
                  val cbNode = VizLegend.buildColorbar {
                    book = book,
                    theme = baseTheme,
                    rect = {minX = pMaxX + 10.0, minY = pMinY, maxX = pMaxX + 22.0, maxY = pMaxY},
                    fontSizePt = #tickLabelSizePt pt,
                    spec = {
                      colorScale = cs,
                      minVal = vLo,
                      maxVal = vHi,
                      label = label,
                      orientation = VizLegend.Vertical
                    }
                  }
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
                      root = Draw.Group ([bg] @ xGridTicks @ yGridTicks @ [ptsNode, spines, cbNode, tNode, xLNode, yLNode])
                    },
                    nextTag = nextTag,
                    payload = NONE
                  }
                end
            })
          end
    end

  (* ---- 12. featureImportancePlot ---- *)

  fun featureImportancePlot (opts : plot_opts)
                            {importances, std, featureNames, maxDisplay} : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val impV = check1dF64 ("importances", importances)
      val p = RealVector.length impV
      val stdOpt =
        case std of
          NONE => NONE
        | SOME st =>
            let val sv = check1dF64 ("std", st)
            in
              if RealVector.length sv <> p then
                failShape "std length must match importances length"
              else
                let
                  fun chk i =
                    if i >= p then ()
                    else if RealVector.sub (sv, i) < 0.0 then
                      failInput "std entries must be >= 0.0"
                    else chk (i + 1)
                  val () = chk 0
                in SOME sv end
            end
      val fNames = checkNamesOpt ("featureNames", p, featureNames)
      val mDisp =
        case maxDisplay of
          NONE => Int.min (p, 20)
        | SOME md =>
            if md < 1 then failCfg "maxDisplay must be >= 1"
            else Int.min (p, md)
      val order = sortIndicesDescBy (fn j => Real.abs (RealVector.sub (impV, j)), p)
      val shown = Vector.tabulate (mDisp, fn i => Vector.sub (order, i))
      val (xMin0, xMax0) =
        let
          fun lp (i, lo, hi) =
            if i >= mDisp then (lo, hi)
            else
              let
                val j = Vector.sub (shown, i)
                val v = RealVector.sub (impV, j)
                val e = case stdOpt of NONE => 0.0 | SOME sv => RealVector.sub (sv, j)
                val vLo = if Real.isFinite (v - e) then v - e else v
                val vHi = if Real.isFinite (v + e) then v + e else v
              in
                lp (i + 1, Real.min (lo, vLo), Real.max (hi, vHi))
              end
        in lp (0, 0.0, 0.0) end
      val (xLo, xHi) =
        if not (hasNonZeroSpan (xMin0, xMax0)) then (0.0, 1.0)
        else
          let
            val span = xMax0 - xMin0
            val pad = if Real.isFinite span then 0.14 * span else 0.0
            val lo0 = if xMin0 < 0.0 then xMin0 - pad else 0.0
            val hi0 = if xMax0 > 0.0 then xMax0 + pad else 0.0
            val lo = if Real.isFinite lo0 then lo0 else xMin0
            val hi = if Real.isFinite hi0 then hi0 else xMax0
          in
            if hi > lo then (lo, hi) else (0.0, 1.0)
          end
      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val barCol = palColor (th, 0)
      val titleStr = Option.getOpt (#title opts, "Feature Importances")
      val xLblStr = Option.getOpt (#xLabel opts, "Importance")
      val yLblStr = Option.getOpt (#yLabel opts, "")
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 120.0, 90.0)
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
            val maxYNameW =
              Vector.foldl (fn (j, mw) =>
                let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, Vector.sub (fNames, j))
                in Real.max (mw, #widthPt p) end) 24.0 shown
            val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
            val leftM = 12.0 + (case yLabP of SOME yp => #heightPt yp + 6.0 | NONE => 0.0) + Real.min (safeW * 0.36, maxYNameW) + 8.0
            val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 8.0
            val rightM = 18.0
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 40.0, 30.0)

            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
              targetCount = Int.max (3, Int.min (8, Real.round (pW / 55.0))),
              availablePt = pW, labelSizePt = #tickLabelSizePt pt
            }
            fun xScr vx = pMinX + fracInRange (vx, xLo, xHi) * pW
            val xZero = xScr 0.0
            val rowH = pH / Real.fromInt mDisp
            val barHalfH = Real.min (12.0, 0.33 * rowH)

            val xGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val px = xScr (#value tk)
                in
                  if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                  else [
                    if #showMajorGrid pt then lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, []) else Draw.Empty,
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt, 0.0, fg, FontLayout.AlignCenter, #label tk)
                  ]
                end) xTicks)

            val rowNodes = List.tabulate (mDisp, fn i =>
              let
                val j = Vector.sub (shown, i)
                val v = RealVector.sub (impV, j)
                val cy = pMinY + (Real.fromInt i + 0.5) * rowH
                val xv = xScr v
                val bx : G2.box = {
                  minX = Real.min (xZero, xv),
                  maxX = Real.max (xZero, xv),
                  minY = cy - barHalfH,
                  maxY = cy + barHalfH
                }
                val barN = Draw.FillAndStroke {
                  contours = P.rect bx,
                  rule = Draw.NonZero,
                  fill = Draw.Solid (Color.withAlpha 0.85 barCol),
                  style = {widthPt = 0.6, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                  stroke = Draw.Solid fg
                }
                val errN =
                  case stdOpt of
                    NONE => Draw.Empty
                  | SOME sv =>
                      let
                        val e = RealVector.sub (sv, j)
                        val xL = xScr (v - e)
                        val xR = xScr (v + e)
                        val capH = 0.45 * barHalfH
                      in
                        if e <= 0.0 then Draw.Empty
                        else Draw.Group [
                          lineSeg (G2.pt (xL, cy), G2.pt (xR, cy), fg, 1.1, []),
                          lineSeg (G2.pt (xL, cy - capH), G2.pt (xL, cy + capH), fg, 1.1, []),
                          lineSeg (G2.pt (xR, cy - capH), G2.pt (xR, cy + capH), fg, 1.1, [])
                        ]
                      end
                val lblN = rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, cy, 0.0, fg,
                                        FontLayout.AlignRight, Vector.sub (fNames, j))
                val tickY = lineSeg (G2.pt (pMinX, cy), G2.pt (pMinX - 3.5, cy), fg, 0.75, [])
              in
                Draw.Group [barN, errN, tickY, lblN]
              end)

            val zeroLine =
              if xLo <= 0.0 andalso xHi >= 0.0 then
                lineSeg (G2.pt (xZero, pMinY), G2.pt (xZero, pMaxY), fg, 0.8, [])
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
                root = Draw.Group ([bg] @ xGridTicks @ [zeroLine] @ rowNodes @ [spines, tNode, xLNode, yLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 13. pdpPlot1d ---- *)

  fun pdpPlot1d (opts : plot_opts)
                {grid, average, individual, targetIndex, maxIceLines} : Plot.figure =
    let
      val _ = validateOpts opts
      val () = if maxIceLines < 0 then failCfg "maxIceLines must be >= 0" else ()
      val gridV = check1dF64 ("grid", grid)
      val g = RealVector.length gridV
      val tIdx = Option.getOpt (targetIndex, 0)
      val () = if tIdx < 0 then failCfg "targetIndex must be >= 0" else ()

      val avgCont = Tensor.contiguous average
      val avgRv = Tensor.toRealVector avgCont
      val () = checkFiniteRv ("average", avgRv)
      val (nOut, avgVec) =
        case Tensor.shape avgCont of
          [ga] =>
            if ga <> g then failShape "average length must match grid length"
            else if tIdx <> 0 then failInput "targetIndex out of bounds for 1-D average"
            else (1, Vector.tabulate (g, fn j => (RealVector.sub (gridV, j), RealVector.sub (avgRv, j))))
        | [ga, nc] =>
            if ga <> g orelse nc < 1 then failShape "average 2-D shape mismatch with grid"
            else if tIdx >= nc then failInput "targetIndex out of bounds for 2-D average"
            else (nc, Vector.tabulate (g, fn j =>
              (RealVector.sub (gridV, j), RealVector.sub (avgRv, j * nc + tIdx))))
        | s => failShape ("average must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))

      val th = #theme opts
      val iceCol = #baselineColor th
      val iceLayers =
        case individual of
          NONE => []
        | SOME indT =>
            let
              val indCont = Tensor.contiguous indT
              val indRv = Tensor.toRealVector indCont
              val () = checkFiniteRv ("individual", indRv)
              val (nIce, ncInd) =
                case Tensor.shape indCont of
                  [nRows, gi] =>
                    if gi <> g then failShape "individual grid axis does not match grid"
                    else if nOut <> 1 then failShape "individual is 2-D while average has multiple outputs"
                    else (nRows, 1)
                | [nRows, gi, nc] =>
                    if gi <> g orelse nc <> nOut then
                      failShape "individual 3-D shape mismatch with grid/average"
                    else (nRows, nc)
                | s => failShape ("individual must be 2-D or 3-D, got rank " ^ Int.toString (List.length s))
              val count = Int.min (nIce, maxIceLines)
            in
              List.tabulate (count, fn i =>
                let
                  val pts = Vector.tabulate (g, fn j =>
                    let
                      val yv =
                        if ncInd = 1 then RealVector.sub (indRv, i * g + j)
                        else RealVector.sub (indRv, (i * g + j) * ncInd + tIdx)
                    in
                      (RealVector.sub (gridV, j), yv)
                    end)
                in
                  Plot.withColor iceCol
                    (Plot.withOpacity 0.25
                      (Plot.withLineWidth 0.8
                        (Plot.line pts)))
                end)
            end
      val pdpLayer =
        Plot.withLabel "Average PDP"
          (Plot.withColor (palColor (th, 0))
            (Plot.withLineWidth 2.4
              (Plot.line avgVec)))
      val p =
        Plot.withLegend Plot.LegendAuto
          (applyBaseOpts (opts, "Partial Dependence (1-D)", "Feature value",
                          "Partial dependence", Plot.plot2d (iceLayers @ [pdpLayer])))
    in
      Plot.single p
    end

  (* ---- 14. pdpPlot2d ---- *)

  fun pdpPlot2d (opts : plot_opts)
                {gridX, gridY, average, targetIndex, levels} : Plot.figure =
    let
      val _ = validateOpts opts
      val () = if levels < 2 then failCfg "pdpPlot2d levels must be >= 2" else ()
      val gxV = check1dF64 ("gridX", gridX)
      val gyV = check1dF64 ("gridY", gridY)
      val gx = RealVector.length gxV
      val gy = RealVector.length gyV
      val () = if gx < 2 orelse gy < 2 then failCfg "gridX and gridY must have length >= 2" else ()
      val tIdx = Option.getOpt (targetIndex, 0)
      val () = if tIdx < 0 then failCfg "targetIndex must be >= 0" else ()

      val avgCont = Tensor.contiguous average
      val avgRv = Tensor.toRealVector avgCont
      val () = checkFiniteRv ("average", avgRv)
      val nc =
        case Tensor.shape avgCont of
          [ax, ay] =>
            if ax <> gx orelse ay <> gy then failShape "average shape must be [gx, gy]"
            else if tIdx <> 0 then failInput "targetIndex out of bounds for 2-D average"
            else 1
        | [ax, ay, k] =>
            if ax <> gx orelse ay <> gy orelse k < 1 then failShape "average shape must be [gx, gy, nOut]"
            else if tIdx >= k then failInput "targetIndex out of bounds for 3-D average"
            else k
        | s => failShape ("average must be 2-D or 3-D, got rank " ^ Int.toString (List.length s))

      fun valAt (ix : int, iy : int) : real =
        if nc = 1 then RealVector.sub (avgRv, ix * gy + iy)
        else RealVector.sub (avgRv, (ix * gy + iy) * nc + tIdx)

      val zMinR = ref (valAt (0, 0))
      val zMaxR = ref (valAt (0, 0))
      val () =
        let
          fun lpX ix =
            if ix >= gx then ()
            else
              let
                fun lpY iy =
                  if iy >= gy then ()
                  else
                    let val v = valAt (ix, iy)
                    in
                      if v < !zMinR then zMinR := v else ();
                      if v > !zMaxR then zMaxR := v else ();
                      lpY (iy + 1)
                    end
              in lpY 0; lpX (ix + 1) end
        in lpX 0 end

      fun checkStrictlyIncreasing (what : string, v : RealVector.vector, len : int) : unit =
        let
          fun lp i =
            if i >= len - 1 then ()
            else if RealVector.sub (v, i + 1) <= RealVector.sub (v, i) then
              failInput (what ^ " must be strictly increasing")
            else lp (i + 1)
        in
          lp 0
        end
      val () = (checkStrictlyIncreasing ("gridX", gxV, gx);
                checkStrictlyIncreasing ("gridY", gyV, gy))
      val xLo = RealVector.sub (gxV, 0)
      val xHi = RealVector.sub (gxV, gx - 1)
      val yLo = RealVector.sub (gyV, 0)
      val yHi = RealVector.sub (gyV, gy - 1)

      fun locate (v : RealVector.vector, len : int, q : real) : int * real =
        if not (Real.isFinite q) orelse q <= RealVector.sub (v, 0) then (0, 0.0)
        else if q >= RealVector.sub (v, len - 1) then (len - 2, 1.0)
        else
          let
            fun bsearch (lo, hi) =
              if lo + 1 >= hi then lo
              else
                let val mid = lo + (hi - lo) div 2
                in
                  if RealVector.sub (v, mid) <= q then bsearch (mid, hi)
                  else bsearch (lo, mid)
                end
            val i = bsearch (0, len - 1)
            val a = RealVector.sub (v, i)
            val b = RealVector.sub (v, i + 1)
          in
            (i, clamp01 (fracInRange (q, a, b)))
          end

      fun evalInterp (px : real, py : real) : real =
        let
          val (ix, tx) = locate (gxV, gx, px)
          val (iy, ty) = locate (gyV, gy, py)
          val f00 = valAt (ix, iy)
          val f10 = valAt (ix + 1, iy)
          val f01 = valAt (ix, iy + 1)
          val f11 = valAt (ix + 1, iy + 1)
          val a = f00 + tx * (f10 - f00)
          val b = f01 + tx * (f11 - f01)
        in
          a + ty * (b - a)
        end

      val layers =
        if hasNonZeroSpan (!zMinR, !zMaxR) then
          [Plot.contour2d ({
            xRange = (xLo, xHi),
            yRange = (yLo, yHi),
            grid = (Int.min (128, Int.max (gx, 24)), Int.min (128, Int.max (gy, 24))),
            levels = Int.min (64, levels),
            filled = true,
            showLabels = false
          }, evalInterp)]
        else
          [Plot.withOpacity 0.4
            (Plot.inequality2d ({xRange = (xLo, xHi), yRange = (yLo, yHi), grid = (8, 8)},
                                fn _ => true))]

      val p =
        Plot.withXLim (xLo, xHi)
          (Plot.withYLim (yLo, yHi)
            (Plot.withLegend Plot.LegendNone
              (applyBaseOpts (opts, "Partial Dependence (2-D)",
                              "Feature X", "Feature Y", Plot.plot2d layers))))
    in
      Plot.single p
    end

  (* ---- 15. shapWaterfallPlot ---- *)

  fun shapWaterfallPlot (opts : plot_opts)
                        {baseValue, shapValues, featureValues, featureNames, maxDisplay}
      : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val () =
        if not (Real.isFinite baseValue) then failNonFin "baseValue must be finite"
        else if maxDisplay < 1 then failCfg "maxDisplay must be >= 1"
        else ()
      val phiV = check1dF64 ("shapValues", shapValues)
      val p = RealVector.length phiV
      val featOpt =
        case featureValues of
          NONE => NONE
        | SOME ft =>
            let val fv = check1dF64 ("featureValues", ft)
            in
              if RealVector.length fv <> p then
                failShape "featureValues length must match shapValues length"
              else SOME fv
            end
      val fNames = checkNamesOpt ("featureNames", p, featureNames)
      val order = sortIndicesDescBy (fn j => Real.abs (RealVector.sub (phiV, j)), p)

      (* Build entries ordered bottom-to-top from smallest/aggregated up to largest |SHAP|. *)
      val entriesList : (string * real) list =
        if p <= maxDisplay then
          List.tabulate (p, fn idx =>
            let
              val j = Vector.sub (order, p - 1 - idx)
              val nm = Vector.sub (fNames, j)
              val lbl =
                case featOpt of
                  NONE => nm
                | SOME fv => fmtCompact (RealVector.sub (fv, j)) ^ " = " ^ nm
            in
              (lbl, RealVector.sub (phiV, j))
            end)
        else
          let
            val nShown = maxDisplay - 1
            val restSum =
              let
                fun lp (k, acc) =
                  if k >= p then acc
                  else
                    let val acc' = acc + RealVector.sub (phiV, Vector.sub (order, k))
                    in
                      if Real.isFinite acc' then lp (k + 1, acc')
                      else failNonFin "shapWaterfallPlot cumulative SHAP value overflowed"
                    end
              in lp (nShown, 0.0) end
            val restLbl = Int.toString (p - nShown) ^ " other features"
            val topEntries = List.tabulate (nShown, fn idx =>
              let
                val j = Vector.sub (order, nShown - 1 - idx)
                val nm = Vector.sub (fNames, j)
                val lbl =
                  case featOpt of
                    NONE => nm
                  | SOME fv => fmtCompact (RealVector.sub (fv, j)) ^ " = " ^ nm
              in
                (lbl, RealVector.sub (phiV, j))
              end)
          in
            (restLbl, restSum) :: topEntries
          end
      val entries = Vector.fromList entriesList
      val nRows = Vector.length entries

      (* Compute cumulative progression from bottom (row 0) to top (row nRows - 1). *)
      val steps =
        let
          val cur = ref baseValue
        in
          Vector.tabulate (nRows, fn r =>
            let
              val (lbl, dv) = Vector.sub (entries, r)
              val s0 = !cur
              val s1 = s0 + dv
              val () =
                if not (Real.isFinite s1) then
                  failNonFin "shapWaterfallPlot cumulative output overflowed"
                else cur := s1
            in
              {label = lbl, dv = dv, x0 = s0, x1 = s1}
            end)
        end
      val fx =
        if nRows = 0 then baseValue
        else #x1 (Vector.sub (steps, nRows - 1))

      val (xMin0, xMax0) =
        Vector.foldl (fn (st, (lo, hi)) =>
          (Real.min (lo, Real.min (#x0 st, #x1 st)),
           Real.max (hi, Real.max (#x0 st, #x1 st))))
          (Real.min (baseValue, fx), Real.max (baseValue, fx)) steps
      val (xLo, xHi) = paddedRange (xMin0, xMax0, 0.16)

      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
      val posCol = #shapPosColor th
      val negCol = #shapNegColor th
      val titleStr = Option.getOpt (#title opts, "SHAP Waterfall Plot")
      val xLblStr = Option.getOpt (#xLabel opts, "Model output")
    in
      VizFigure.single (VizFigure.makePanel {
        sizePt = (w, h),
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 140.0, 110.0)
            val titleP =
              if String.size titleStr > 0 then
                SOME (layoutText (book, pt, #titleSizePt baseTheme, SOME (safeW - 24.0), FontLayout.AlignCenter, titleStr))
              else NONE
            val xLabP =
              if String.size xLblStr > 0 then
                SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLblStr))
              else NONE
            val maxYNameW =
              Vector.foldl (fn (st, mw) =>
                let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, #label st)
                in Real.max (mw, #widthPt p) end) 32.0 steps
            val topM = 16.0 + (case titleP of SOME tp => #heightPt tp + 14.0 | NONE => 12.0)
            val leftM = 12.0 + Real.min (safeW * 0.42, maxYNameW) + 8.0
            val botM = 16.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 12.0
            val rightM = 20.0
            val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
              safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 50.0, 40.0)
            fun xScr vx = pMinX + fracInRange (vx, xLo, xHi) * pW
            val rowH = pH / Real.fromInt nRows
            val barHalfH = Real.min (11.0, 0.32 * rowH)

            val xTicks = VizScale.ticks {
              scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
              targetCount = Int.max (3, Int.min (7, Real.round (pW / 60.0))),
              availablePt = pW, labelSizePt = #tickLabelSizePt pt
            }
            val xGridTicks = List.concat (List.map (fn tk =>
              if not (#major tk) then []
              else
                let val px = xScr (#value tk)
                in
                  if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                  else [
                    if #showMajorGrid pt then lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, []) else Draw.Empty,
                    lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                    rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt, 0.0, fg, FontLayout.AlignCenter, #label tk)
                  ]
                end) xTicks)

            (* Render rows from bottom (r=0) to top (r=nRows-1). *)
            val stepNodes = List.tabulate (nRows, fn r =>
              let
                val st = Vector.sub (steps, r)
                val cy = pMaxY - (Real.fromInt r + 0.5) * rowH
                val sx0 = xScr (#x0 st)
                val sx1 = xScr (#x1 st)
                val col = if #dv st >= 0.0 then posCol else negCol
                val bx : G2.box = {
                  minX = Real.min (sx0, sx1),
                  maxX = Real.max (sx0, sx1),
                  minY = cy - barHalfH,
                  maxY = cy + barHalfH
                }
                val barN = Draw.Fill {
                  contours = P.rect bx,
                  rule = Draw.NonZero,
                  paint = Draw.Solid (Color.withAlpha 0.88 col)
                }
                val connN =
                  if r + 1 < nRows then
                    let val nextCy = pMaxY - (Real.fromInt (r + 1) + 0.5) * rowH
                    in lineSeg (G2.pt (sx1, cy - barHalfH), G2.pt (sx1, nextCy + barHalfH), #baselineColor th, 0.75, [2.0, 2.0]) end
                  else Draw.Empty
                val valStr = fmtSigned (2, #dv st)
                val valPara = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignLeft, valStr)
                val fitsInside = (#maxX bx - #minX bx) > #widthPt valPara + 8.0
                val valTxt =
                  if fitsInside then
                    rotatedText (book, pt, #tickLabelSizePt pt, 0.5 * (#minX bx + #maxX bx), cy,
                                 0.0, Color.bestTextColor col, FontLayout.AlignCenter, valStr)
                  else if #dv st >= 0.0 then
                    rotatedText (book, pt, #tickLabelSizePt pt, #maxX bx + 4.0, cy,
                                 0.0, col, FontLayout.AlignLeft, valStr)
                  else
                    rotatedText (book, pt, #tickLabelSizePt pt, #minX bx - 4.0, cy,
                                 0.0, col, FontLayout.AlignRight, valStr)
                val yLbl = rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, cy,
                                        0.0, fg, FontLayout.AlignRight, #label st)
              in
                Draw.Group [connN, barN, valTxt, yLbl]
              end)

            val xBase = xScr baseValue
            val xFx = xScr fx
            val refLines = Draw.Group [
              lineSeg (G2.pt (xBase, pMinY), G2.pt (xBase, pMaxY), #baselineColor th, 0.9, [3.5, 2.5]),
              lineSeg (G2.pt (xFx, pMinY), G2.pt (xFx, pMaxY), fg, 0.9, [3.5, 2.5]),
              rotatedText (book, pt, #tickLabelSizePt pt, xBase, pMaxY + #tickLabelSizePt pt + 10.0,
                           0.0, #baselineColor th, FontLayout.AlignCenter, "E[f(X)] = " ^ fmtFixed (2, baseValue)),
              rotatedText (book, pt, #tickLabelSizePt pt, xFx, pMinY - 7.0,
                           0.0, fg, FontLayout.AlignCenter, "f(x) = " ^ fmtFixed (2, fx))
            ]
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
            val xLNode = case xLabP of NONE => Draw.Empty | SOME xp => textNode (G2.pt (pMinX + 0.5 * pW - 0.5 * #widthPt xp, safeH - #heightPt xp - 4.0), xp, fg)
          in
            {
              scene = {
                widthPt = safeW,
                heightPt = safeH,
                background = SOME (#background baseTheme),
                root = Draw.Group ([bg] @ xGridTicks @ [refLines] @ stepNodes @ [spines, tNode, xLNode])
              },
              nextTag = nextTag,
              payload = NONE
            }
          end
      })
    end

  (* ---- 16. shapSummaryPlot ---- *)

  fun shapSummaryPlot (opts : plot_opts)
                      {shapValues, features, featureNames, maxDisplay, kind} : Plot.figure =
    let
      val (w, h) = validateOpts opts
      val () = if maxDisplay < 1 then failCfg "maxDisplay must be >= 1" else ()
      val (n, p, shapV) = check2dF64 ("shapValues", shapValues)
      val featOpt =
        case features of
          NONE => NONE
        | SOME ft =>
            let val (nf, pf, fv) = check2dF64 ("features", ft)
            in
              if nf <> n orelse pf <> p then
                failShape "features shape must match shapValues shape"
              else SOME fv
            end
      val fNames = checkNamesOpt ("featureNames", p, featureNames)
      val meanAbs = RealVector.tabulate (p, fn j =>
        let
          fun lp (i, acc) =
            if i >= n then acc
            else
              let val av = Real.abs (RealVector.sub (shapV, i * p + j))
              in lp (i + 1, acc + (av - acc) / Real.fromInt (i + 1)) end
        in lp (0, 0.0) end)
      val order = sortIndicesDescBy (fn j => RealVector.sub (meanAbs, j), p)
      val mDisp = Int.min (p, maxDisplay)
      val shown = Vector.tabulate (mDisp, fn i => Vector.sub (order, i))
      val th = #theme opts
      val pt = #plotTheme th
      val baseTheme = #base pt
      val fg = #foreground baseTheme
    in
      case kind of
        ShapBar =>
          let
            val impT = Tensor.fromRealVector ([p], meanAbs)
            val opts' : plot_opts = {
              title = SOME (Option.getOpt (#title opts, "SHAP Global Feature Importance")),
              xLabel = SOME (Option.getOpt (#xLabel opts, "mean(|SHAP value|)")),
              yLabel = #yLabel opts,
              widthPt = w,
              heightPt = h,
              theme = th
            }
          in
            featureImportancePlot opts' {
              importances = impT,
              std = NONE,
              featureNames = SOME fNames,
              maxDisplay = SOME mDisp
            }
          end
      | ShapBeeswarm =>
          let
            val (xMin0, xMax0) =
              let
                fun scanJ (r, lo, hi) =
                  if r >= mDisp then (lo, hi)
                  else
                    let
                      val j = Vector.sub (shown, r)
                      fun scanI (i, a, b) =
                        if i >= n then (a, b)
                        else
                          let val v = RealVector.sub (shapV, i * p + j)
                          in scanI (i + 1, Real.min (a, v), Real.max (b, v)) end
                      val (a', b') = scanI (0, lo, hi)
                    in scanJ (r + 1, a', b') end
              in scanJ (0, 0.0, 0.0) end
            val (xLo, xHi) = paddedRange (xMin0, xMax0, 0.08)
            val titleStr = Option.getOpt (#title opts, "SHAP Summary (Beeswarm)")
            val xLblStr = Option.getOpt (#xLabel opts, "SHAP value")
            val cs = VizScale.Diverging {cmap = #shapDivergingCmap th, pivot = 0.5}
          in
            VizFigure.single (VizFigure.makePanel {
              sizePt = (w, h),
              render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
                let
                  val (safeW, safeH) = safeCanvasSize (overrideSizePt, w, h, 140.0, 110.0)
                  val titleP =
                    if String.size titleStr > 0 then
                      SOME (layoutText (book, pt, #titleSizePt baseTheme, SOME (safeW - 24.0), FontLayout.AlignCenter, titleStr))
                    else NONE
                  val xLabP =
                    if String.size xLblStr > 0 then
                      SOME (layoutText (book, pt, #axisLabelSizePt pt, NONE, FontLayout.AlignCenter, xLblStr))
                    else NONE
                  val maxYNameW =
                    Vector.foldl (fn (j, mw) =>
                      let val p = layoutText (book, pt, #tickLabelSizePt pt, NONE, FontLayout.AlignRight, Vector.sub (fNames, j))
                      in Real.max (mw, #widthPt p) end) 28.0 shown
                  val topM = 10.0 + (case titleP of SOME tp => #heightPt tp + 6.0 | NONE => 0.0)
                  val leftM = 12.0 + Real.min (safeW * 0.36, maxYNameW) + 8.0
                  val botM = 10.0 + (case xLabP of SOME xp => #heightPt xp + 5.0 | NONE => 0.0) + #tickLabelSizePt pt * 1.45 + 8.0
                  val rightM = case featOpt of SOME _ => 66.0 | NONE => 16.0
                  val {pMinX, pMaxX, pMinY, pMaxY, pW, pH} =
                    safePlotBox (safeW, safeH, leftM, rightM, topM, botM, 40.0, 30.0)
                  fun xScr vx = pMinX + fracInRange (vx, xLo, xHi) * pW
                  val xZero = xScr 0.0
                  val rowH = pH / Real.fromInt mDisp
                  val maxJitter = 0.34 * rowH

                  val xTicks = VizScale.ticks {
                    scale = VizScale.Linear, minVal = xLo, maxVal = xHi,
                    targetCount = Int.max (3, Int.min (7, Real.round (pW / 60.0))),
                    availablePt = pW, labelSizePt = #tickLabelSizePt pt
                  }
                  val xGridTicks = List.concat (List.map (fn tk =>
                    if not (#major tk) then []
                    else
                      let val px = xScr (#value tk)
                      in
                        if px < pMinX - 0.5 orelse px > pMaxX + 0.5 then []
                        else [
                          if #showMajorGrid pt then lineSeg (G2.pt (px, pMinY), G2.pt (px, pMaxY), #gridColor pt, 0.6, []) else Draw.Empty,
                          lineSeg (G2.pt (px, pMaxY), G2.pt (px, pMaxY + 4.0), fg, 0.75, []),
                          rotatedText (book, pt, #tickLabelSizePt pt, px, pMaxY + 6.0 + 0.5 * #tickLabelSizePt pt, 0.0, fg, FontLayout.AlignCenter, #label tk)
                        ]
                      end) xTicks)

                  val nBins = 40
                  val binCounts = Array.array (nBins, 0)
                  val rowNodes = List.tabulate (mDisp, fn r =>
                    let
                      val j = Vector.sub (shown, r)
                      val cy = pMinY + (Real.fromInt r + 0.5) * rowH
                      val () = Array.modify (fn _ => 0) binCounts
                      val (fLo, fHi) =
                        case featOpt of
                          NONE => (0.0, 1.0)
                        | SOME fv =>
                            let
                              fun fmm (i, a, b) =
                                if i >= n then (a, b)
                                else
                                  let val v = RealVector.sub (fv, i * p + j)
                                  in fmm (i + 1, Real.min (a, v), Real.max (b, v)) end
                              val f0 = RealVector.sub (fv, j)
                            in fmm (1, f0, f0) end
                      val fHasSpan = hasNonZeroSpan (fLo, fHi)
                      val dots = List.tabulate (n, fn i =>
                        let
                          val sv = RealVector.sub (shapV, i * p + j)
                          val rawBin = clamp01 (fracInRange (sv, xLo, xHi)) * Real.fromInt nBins
                          val bIdx = Int.max (0, Int.min (nBins - 1, Real.floor rawBin))
                          val c = Array.sub (binCounts, bIdx)
                          val () = Array.update (binCounts, bIdx, c + 1)
                          val level = (c + 1) div 2
                          val sign = if c mod 2 = 0 then 1.0 else ~1.0
                          val dy =
                            if c = 0 then 0.0
                            else sign * Real.min (maxJitter, Real.fromInt level * 2.2)
                          val px = xScr sv
                          val py = cy + dy
                          val col =
                            case featOpt of
                              NONE => if sv >= 0.0 then #shapPosColor th else #shapNegColor th
                            | SOME fv =>
                                let
                                  val t =
                                    if not fHasSpan then 0.5
                                    else clamp01 (fracInRange (RealVector.sub (fv, i * p + j), fLo, fHi))
                                in
                                  VizScale.sampleColor (cs, (0.0, 1.0)) t
                                end
                        in
                          VizLegend.markerNode (VizLegend.MarkerCircle, G2.pt (px, py), 2.3,
                                                Color.withAlpha 0.85 col, #panelBackground pt, 0.25)
                        end)
                      val yGuide = lineSeg (G2.pt (pMinX, cy), G2.pt (pMaxX, cy), Color.withAlpha 0.35 (#gridColor pt), 0.4, [])
                      val yLbl = rotatedText (book, pt, #tickLabelSizePt pt, pMinX - 6.0, cy,
                                              0.0, fg, FontLayout.AlignRight, Vector.sub (fNames, j))
                    in
                      Draw.Group (yGuide :: yLbl :: dots)
                    end)

                  val cbNode =
                    case featOpt of
                      NONE => Draw.Empty
                    | SOME _ =>
                        VizLegend.buildColorbar {
                          book = book,
                          theme = baseTheme,
                          rect = {minX = pMaxX + 10.0, minY = pMinY, maxX = pMaxX + 22.0, maxY = pMaxY},
                          fontSizePt = #tickLabelSizePt pt,
                          spec = {
                            colorScale = cs,
                            minVal = 0.0,
                            maxVal = 1.0,
                            label = SOME "Feature value",
                            orientation = VizLegend.Vertical
                          }
                        }

                  val zeroLine =
                    if xLo <= 0.0 andalso xHi >= 0.0 then
                      lineSeg (G2.pt (xZero, pMinY), G2.pt (xZero, pMaxY), fg, 0.85, [])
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
                in
                  {
                    scene = {
                      widthPt = safeW,
                      heightPt = safeH,
                      background = SOME (#background baseTheme),
                      root = Draw.Group ([bg] @ xGridTicks @ [zeroLine] @ rowNodes @ [spines, cbNode, tNode, xLNode])
                    },
                    nextTag = nextTag,
                    payload = NONE
                  }
                end
            })
          end
    end
end
