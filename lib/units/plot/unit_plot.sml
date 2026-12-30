(* Unit-aware 2D scientific plotting over `lib/units`, `lib/plot`, and
   `lib/viz`: automatic series conversion to target display axis units,
   auto-formatted axis labels, unit-checked error bars from
   `UncertainQuantity.t`, and delayed adaptive function plotting.

   Implements: UNIT_PLOT *)
structure UnitPlot :> UNIT_PLOT =
struct
  type axis_spec = {
    label : string,
    unit : Unit.t,
    fmtConfig : UnitFormat.fmt_config
  }

  type series_style = {
    name : string option,
    color : Color.t option,
    marker : Plot.marker,
    lineWidthPt : real option
  }

  datatype unit_layer =
      ULine2d of series_style * QuantityVec.t * QuantityVec.t
    | UScatter2d of series_style * QuantityVec.t * QuantityVec.t
    | UErrorBars2d of series_style * UncertainQuantity.t vector * UncertainQuantity.t vector * real
    | UBand2d of series_style * QuantityVec.t * QuantityVec.t * QuantityVec.t
    | UFun2d of series_style * (Quantity.t * Quantity.t) * (Quantity.t -> Quantity.t)
    | UHistogram of series_style * QuantityVec.t * int

  type unit_plot2d = Plot.plot2d

  val defaultSeriesStyle : series_style = {
    name = NONE,
    color = NONE,
    marker = Plot.MarkerNone,
    lineWidthPt = NONE
  }

  fun axis {label, unit} : axis_spec = {
    label = label,
    unit = unit,
    fmtConfig = UnitFormat.unicodeConfig
  }

  (* ---- Internal Validation & Conversion Helpers ---- *)

  val maxHistBins : int = Int.min (65536, #maxVecLen UnitLimits.default)

  fun checkFinite (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  fun isAffineLike (u : Unit.t) : bool =
    case Unit.scale u of
      Unit.ScaleAffine _ => true
    | Unit.ScaleSpecial {id, ...} => String.isPrefix "affine_neg:" id
    | _ => false

  fun ensureLinearScale (opName : string, u : Unit.t) : unit =
    case Unit.scale u of
      Unit.ScaleLinear => ()
    | Unit.ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " requires a linear unit, got affine " ^ Unit.symbol u)
    | Unit.ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " requires a linear unit, got logarithmic " ^ Unit.symbol u)
    | Unit.ScaleSpecial {id, ...} =>
        if String.isPrefix "affine_neg:" id then
          UnitError.fail (UnitError.AffineScaleError,
            opName ^ " requires a linear unit, got affine " ^ Unit.symbol u)
        else
          UnitError.fail (UnitError.LogScaleError,
            opName ^ " requires a linear unit, got special " ^ Unit.symbol u)

  fun validateStyle (opName : string, style : series_style) : unit =
    case #lineWidthPt style of
      NONE => ()
    | SOME w =>
        if Real.isFinite w andalso w > 0.0 then ()
        else UnitError.fail (UnitError.InvalidArgument,
          opName ^ ": lineWidthPt must be finite and > 0")

  fun evalPlanChecked (opName : string, pl : UnitConvert.conversion_plan, x : real) : real =
    let
      val _ = checkFinite (opName, x)
      val y =
        case pl of
          UnitConvert.ConvLinear {scale} => Unit.factorToReal scale * x
        | UnitConvert.ConvAffine {scale, offset} =>
            Unit.factorToReal scale * x + Unit.factorToReal offset
        | UnitConvert.ConvNonLinear {forward, ...} => forward x
    in
      checkFinite (opName, y)
    end

  fun convertVecToUnit (policy : UnitConvert.policy, qv : QuantityVec.t, dst : Unit.t) : RealVector.vector =
    let
      val src = QuantityVec.unit qv
      val vec = QuantityVec.toVector qv
    in
      if Unit.sameUnit (src, dst) then
        RealVector.map (fn x => checkFinite ("UnitPlot", x)) vec
      else
        let
          val pl = UnitConvert.plan {src = src, dst = dst, policy = policy}
        in
          case pl of
            UnitConvert.ConvLinear {scale} =>
              let
                val s = Unit.factorToReal scale
              in
                RealVector.map (fn x => checkFinite ("UnitPlot", s * checkFinite ("UnitPlot", x))) vec
              end
          | UnitConvert.ConvAffine {scale, offset} =>
              let
                val s = Unit.factorToReal scale
                val oVal = Unit.factorToReal offset
              in
                RealVector.map (fn x => checkFinite ("UnitPlot", s * checkFinite ("UnitPlot", x) + oVal)) vec
              end
          | UnitConvert.ConvNonLinear {forward, ...} =>
              RealVector.map (fn x => checkFinite ("UnitPlot", forward (checkFinite ("UnitPlot", x)))) vec
        end
    end

  fun applyStyle (style : series_style) (layer : Plot.layer2d) : Plot.layer2d =
    let
      val () = validateStyle ("UnitPlot", style)
      val l1 =
        case #name style of
          SOME s => Plot.withLabel s layer
        | NONE => layer
      val l2 =
        case #color style of
          SOME c => Plot.withColor c l1
        | NONE => l1
      val l3 =
        case #marker style of
          Plot.MarkerNone => l2
        | mk => Plot.withMarker (mk, 3.0) l2
      val l4 =
        case #lineWidthPt style of
          SOME w => Plot.withLineWidth w l3
        | NONE => l3
    in
      l4
    end

  fun paletteColorForIdx (idx : int) : Color.t =
    let
      val base = #base PlotTheme.publication
      val pal = #palette base
      val n = Vector.length pal
    in
      if n = 0 then #foreground base
      else Vector.sub (pal, idx mod n)
    end

  fun formatAxisLabel (ax : axis_spec) : string =
    let
      val lbl = #label ax
      val uStr = UnitFormat.formatUnit (#fmtConfig ax) (#unit ax)
      val suppressUnit = (uStr = "" orelse Unit.symbol (#unit ax) = "")
    in
      if lbl = "" then
        if suppressUnit then "" else uStr
      else if suppressUnit then
        lbl
      else
        let
          val buf = CharBuf.new (String.size lbl + String.size uStr + 4)
          val () = CharBuf.pushString (buf, lbl)
          val () = CharBuf.pushString (buf, " (")
          val () = CharBuf.pushString (buf, uStr)
          val () = CharBuf.pushChar (buf, #")")
        in
          CharBuf.toString buf
        end
    end

  fun validateSizePt (w : real, h : real) : real * real =
    let
      val p = Geom2d.pt (w, h)
    in
      if Real.isFinite (#x p) andalso Real.isFinite (#y p)
         andalso #x p > 0.0 andalso #y p > 0.0 then
        (#x p, #y p)
      else
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.unitPlot2d: sizePt dimensions must be finite and positive")
    end

  (* ---- Unit-Checked 2D Layer Constructors ---- *)

  fun line2d style {x, y} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.line2d", style)
    in
      if QuantityVec.length x <> QuantityVec.length y then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.line2d: x and y vectors must have equal length")
      else
        ULine2d (style, x, y)
    end

  fun scatter2d style {x, y} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.scatter2d", style)
    in
      if QuantityVec.length x <> QuantityVec.length y then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.scatter2d: x and y vectors must have equal length")
      else
        UScatter2d (style, x, y)
    end

  fun errorBars2d style {x, y, k} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.errorBars2d", style)
    in
      if Vector.length x <> Vector.length y then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.errorBars2d: x and y vectors must have equal length")
      else if not (Real.isFinite k) orelse k <= 0.0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.errorBars2d: coverage factor k must be finite and > 0")
      else
        UErrorBars2d (style, x, y, k)
    end

  fun band2d style {x, yLo, yHi} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.band2d", style)
      val nx = QuantityVec.length x
    in
      if nx <> QuantityVec.length yLo orelse nx <> QuantityVec.length yHi then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.band2d: x, yLo, and yHi vectors must have equal length")
      else
        UBand2d (style, x, yLo, yHi)
    end

  fun fun2d style {xDomain, f} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.fun2d", style)
    in
      UFun2d (style, xDomain, f)
    end

  fun histogram style {values, bins} : unit_layer =
    let
      val () = validateStyle ("UnitPlot.histogram", style)
    in
      if bins <= 0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.histogram: bins must be strictly positive")
      else if bins > maxHistBins then
        UnitError.fail (UnitError.LimitExceeded,
          "UnitPlot.histogram: bins exceeds maximum (" ^ Int.toString maxHistBins ^ ")")
      else if QuantityVec.length values = 0 then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.histogram: values must be non-empty")
      else
        UHistogram (style, values, bins)
    end

  (* ---- Layer Lowering ---- *)

  fun makePlanLookup (policy : UnitConvert.policy, dst : Unit.t)
      : Unit.t -> UnitConvert.conversion_plan =
    let
      val cache : (Unit.t * UnitConvert.conversion_plan) option ref = ref NONE
    in
      fn src =>
        case !cache of
          SOME (cachedSrc, pl) =>
            if Unit.sameUnit (cachedSrc, src) then pl
            else
              let val pl' = UnitConvert.plan {src = src, dst = dst, policy = policy}
              in cache := SOME (src, pl'); pl' end
        | NONE =>
            let val pl' = UnitConvert.plan {src = src, dst = dst, policy = policy}
            in cache := SOME (src, pl'); pl' end
    end

  fun convertUncertainAxis (policy : UnitConvert.policy, dst : Unit.t,
                            getPlan : Unit.t -> UnitConvert.conversion_plan,
                            deltaDstOpt : Unit.t option,
                            k : real, q : UncertainQuantity.t)
      : {center : real, lo : real, hi : real, hasUnc : bool} =
    if Unit.isLinear dst then
      let
        val qc = UncertainQuantity.toWith policy (q, dst)
        val c = checkFinite ("UnitPlot.errorBars2d", UncertainQuantity.value qc)
        val u = checkFinite ("UnitPlot.errorBars2d", UncertainQuantity.stdUnc qc)
      in
        if Real.== (u, 0.0) then
          {center = c, lo = c, hi = c, hasUnc = false}
        else
          let
            val half = checkFinite ("UnitPlot.errorBars2d", k * u)
            val lo = checkFinite ("UnitPlot.errorBars2d", c - half)
            val hi = checkFinite ("UnitPlot.errorBars2d", c + half)
          in
            {center = c, lo = lo, hi = hi, hasUnc = true}
          end
      end
    else
      case deltaDstOpt of
        SOME deltaDst =>
          (* Affine offset display axis (e.g., degC, degF):
             center converts with full affine offset; uncertainty converts strictly
             as a relative delta (never adding the scale zero-point offset). *)
          let
            val src = UncertainQuantity.unit q
            val pl = getPlan src
            val c = evalPlanChecked ("UnitPlot.errorBars2d", pl, UncertainQuantity.value q)
            val qDelta = UncertainQuantity.toWith policy (q, deltaDst)
            val u = checkFinite ("UnitPlot.errorBars2d", UncertainQuantity.stdUnc qDelta)
          in
            if Real.== (u, 0.0) then
              {center = c, lo = c, hi = c, hasUnc = false}
            else
              let
                val half = checkFinite ("UnitPlot.errorBars2d", k * u)
                val lo = checkFinite ("UnitPlot.errorBars2d", c - half)
                val hi = checkFinite ("UnitPlot.errorBars2d", c + half)
              in
                {center = c, lo = lo, hi = hi, hasUnc = true}
              end
          end
      | NONE =>
          (* Logarithmic / special non-linear display axis (e.g., dB, dBm, pH):
             transform linear endpoints [v - k*u, v + k*u] through the scale map. *)
          let
            val src = UncertainQuantity.unit q
            val v = checkFinite ("UnitPlot.errorBars2d", UncertainQuantity.value q)
            val u = checkFinite ("UnitPlot.errorBars2d", UncertainQuantity.stdUnc q)
            val pl = getPlan src
            val c = evalPlanChecked ("UnitPlot.errorBars2d", pl, v)
          in
            if Real.== (u, 0.0) then
              {center = c, lo = c, hi = c, hasUnc = false}
            else
              let
                val halfLin = checkFinite ("UnitPlot.errorBars2d", k * u)
                val linLo = checkFinite ("UnitPlot.errorBars2d", v - halfLin)
                val linHi = checkFinite ("UnitPlot.errorBars2d", v + halfLin)
                val eLo = evalPlanChecked ("UnitPlot.errorBars2d", pl, linLo)
                val eHi = evalPlanChecked ("UnitPlot.errorBars2d", pl, linHi)
              in
                {
                  center = c,
                  lo = Real.min (eLo, eHi),
                  hi = Real.max (eLo, eHi),
                  hasUnc = true
                }
              end
          end

  fun lowerErrorBars (xUnit, yUnit, policy, style, baseIdx, xVec, yVec, k) : Plot.layer2d list =
    let
      val n = Vector.length xVec
      val nan = 0.0 / 0.0
      val hasXUnc = ref false
      val getXPlan = makePlanLookup (policy, xUnit)
      val getYPlan = makePlanLookup (policy, yUnit)
      val xDeltaOpt = if isAffineLike xUnit then SOME (Unit.deltaOf xUnit) else NONE
      val yDeltaOpt = if isAffineLike yUnit then SOME (Unit.deltaOf yUnit) else NONE
      val convRows = Vector.tabulate (n, fn i =>
        let
          val xr = convertUncertainAxis (policy, xUnit, getXPlan, xDeltaOpt, k, Vector.sub (xVec, i))
          val yr = convertUncertainAxis (policy, yUnit, getYPlan, yDeltaOpt, k, Vector.sub (yVec, i))
          val () = if #hasUnc xr then hasXUnc := true else ()
        in
          (xr, yr)
        end)
      val vRows = Vector.map (fn (xr, yr) =>
        {x = #center xr, y = #center yr, yLo = #lo yr, yHi = #hi yr}) convRows
      val resolvedColor =
        if !hasXUnc then
          case #color style of
            SOME c => SOME c
          | NONE => SOME (paletteColorForIdx baseIdx)
        else #color style
      val mainStyle : series_style = {
        name = #name style,
        color = resolvedColor,
        marker = #marker style,
        lineWidthPt = #lineWidthPt style
      }
      val mainLayer = applyStyle mainStyle (Plot.errorBars vRows)
    in
      if not (!hasXUnc) then [mainLayer]
      else
        let
          fun collectH (i, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let
                val (xr, yr) = Vector.sub (convRows, i)
              in
                if #hasUnc xr then
                  let
                    val yv = #center yr
                    val acc1 = if List.null acc then acc else (nan, nan) :: acc
                  in
                    collectH (i + 1, (#hi xr, yv) :: (#lo xr, yv) :: acc1)
                  end
                else collectH (i + 1, acc)
              end
          val hPts = collectH (0, [])
          val h0 = Plot.line hPts
          val h1 =
            case resolvedColor of
              SOME c => Plot.withColor c h0
            | NONE => h0
          val h2 =
            case #lineWidthPt style of
              SOME w => Plot.withLineWidth (w * 0.85) h1
            | NONE => h1
        in
          [h2, mainLayer]
        end
    end

  fun lowerFun2d (xUnit, yUnit, policy, style, (x0, x1), f) : Plot.layer2d =
    let
      val () = ensureLinearScale ("UnitPlot.fun2d", xUnit)
      val a = UnitConvert.convertRealWith policy {
        src = Quantity.unit x0,
        dst = xUnit,
        value = Quantity.value x0
      }
      val b = UnitConvert.convertRealWith policy {
        src = Quantity.unit x1,
        dst = xUnit,
        value = Quantity.value x1
      }
      val lo = Real.min (a, b)
      val hi = Real.max (a, b)
      val getYPlan = makePlanLookup (policy, yUnit)
      (* Overflow-safe probe sample points so return-dimension mismatches surface at
         unitPlot2d time without failing on isolated poles or log-domain zeros. *)
      val mid = 0.5 * lo + 0.5 * hi
      val off1 = 0.63 * lo + 0.37 * hi
      val off2 = 0.23 * lo + 0.77 * hi
      fun probe [] = ()
        | probe (xTry :: rest) =
            let
              val qyOpt =
                SOME (f (Quantity.make (xTry, xUnit)))
                handle UnitError.Error {code = UnitError.Overflow, ...} => NONE
                     | UnitError.Error {code = UnitError.LogScaleError, ...} => NONE
                     | UnitError.Error d => raise UnitError.Error d
                     | Div => NONE
                     | Domain => NONE
            in
              case qyOpt of
                SOME qy => ignore (getYPlan (Quantity.unit qy))
              | NONE => probe rest
            end
      val () = probe [mid, lo, hi, off1, off2]
      fun wrappedF (xDisp : real) : real =
        let
          val qx = Quantity.make (xDisp, xUnit)
          val qy = f qx
          val srcU = Quantity.unit qy
        in
          if Unit.sameUnit (srcU, yUnit) then
            checkFinite ("UnitPlot.fun2d", Quantity.value qy)
          else
            evalPlanChecked ("UnitPlot.fun2d", getYPlan srcU, Quantity.value qy)
        end
    in
      applyStyle style (Plot.fun2dRange ((lo, hi), wrappedF))
    end

  fun lowerHistogram (xUnit, yUnit, policy, style, values, bins) : Plot.layer2d =
    let
      val () =
        if not (Unit.isDimensionless yUnit) then
          UnitError.fail (UnitError.DimensionMismatch,
            "UnitPlot.histogram requires a dimensionless yAxis unit, got " ^ Unit.symbol yUnit)
        else ensureLinearScale ("UnitPlot.histogram", yUnit)
      val yScale =
        case UnitConvert.plan {src = Unit.dimensionless, dst = yUnit, policy = policy} of
          UnitConvert.ConvLinear {scale} => Unit.factorToReal scale
        | _ =>
            UnitError.fail (UnitError.InvalidArgument,
              "UnitPlot.histogram requires a linear dimensionless yAxis unit")
      val xs = convertVecToUnit (policy, values, xUnit)
      val n = RealVector.length xs
      val first = RealVector.sub (xs, 0)
      fun findMinMax (i, lo, hi) =
        if i >= n then (lo, hi)
        else
          let val v = RealVector.sub (xs, i)
          in findMinMax (i + 1, Real.min (lo, v), Real.max (hi, v)) end
      val (minVal, maxVal) = findMinMax (1, first, first)
      val (lo, hi) =
        if Real.== (minVal, maxVal) then
          let
            val pad0 = Real.max (0.5, Real.abs minVal * 1.0e~6)
            val lo0 = minVal - pad0
            val hi0 = maxVal + pad0
          in
            if Real.isFinite lo0 andalso Real.isFinite hi0 andalso hi0 > lo0 then
              (lo0, hi0)
            else
              UnitError.fail (UnitError.Overflow, "UnitPlot.histogram: range overflow")
          end
        else (minVal, maxVal)
      val counts = Array.array (bins, 0)
      val binsR = Real.fromInt bins
      val span = hi - lo
      val scale = Real.max (Real.abs lo, Real.abs hi)
      fun fracOf (v : real) : real =
        if Real.isFinite span andalso span > 0.0 then
          (v - lo) / span
        else if scale > 0.0 then
          let
            val sLo = lo / scale
            val sHi = hi / scale
            val sSpan = sHi - sLo
          in
            if sSpan > 0.0 then (v / scale - sLo) / sSpan else 0.0
          end
        else 0.0
      fun countLoop i =
        if i >= n then ()
        else
          let
            val bIdx =
              if bins = 1 then 0
              else
                let
                  val t = fracOf (RealVector.sub (xs, i))
                  val scaled = t * binsR
                in
                  if not (Real.isFinite scaled) orelse scaled <= 0.0 then 0
                  else if scaled >= binsR then bins - 1
                  else Int.max (0, Int.min (bins - 1, Real.floor scaled))
                end
          in
            Array.update (counts, bIdx, Array.sub (counts, bIdx) + 1);
            countLoop (i + 1)
          end
      val () = countLoop 0
      fun edgeAt (k : int) : real =
        if k <= 0 then lo
        else if k >= bins then hi
        else
          let val frac = Real.fromInt k / binsR
          in
            if Real.isFinite span then lo + frac * span
            else (1.0 - frac) * lo + frac * hi
          end
      val rows = Vector.tabulate (2 * bins, fn idx =>
        let
          val b = idx div 2
          val isRight = (idx mod 2 = 1)
          val xEdge = edgeAt (if isRight then b + 1 else b)
          val h = checkFinite ("UnitPlot.histogram", yScale * Real.fromInt (Array.sub (counts, b)))
        in
          {x = xEdge, yLo = 0.0, yHi = h}
        end)
    in
      applyStyle style (Plot.ribbon rows)
    end

  fun lowerLayer (xUnit : Unit.t, yUnit : Unit.t, policy : UnitConvert.policy)
                 (ul : unit_layer, (accRev : Plot.layer2d list, plotIdx : int))
      : Plot.layer2d list * int =
    case ul of
      ULine2d (style, x, y) =>
        let
          val xv = convertVecToUnit (policy, x, xUnit)
          val yv = convertVecToUnit (policy, y, yUnit)
          val n = RealVector.length xv
          val pts = Vector.tabulate (n, fn i => (RealVector.sub (xv, i), RealVector.sub (yv, i)))
          val layer = applyStyle style (Plot.line pts)
        in
          (layer :: accRev, plotIdx + 1)
        end
    | UScatter2d (style, x, y) =>
        let
          val xv = convertVecToUnit (policy, x, xUnit)
          val yv = convertVecToUnit (policy, y, yUnit)
          val n = RealVector.length xv
          val pts = Vector.tabulate (n, fn i => (RealVector.sub (xv, i), RealVector.sub (yv, i)))
          val layer = applyStyle style (Plot.scatter pts)
        in
          (layer :: accRev, plotIdx + 1)
        end
    | UErrorBars2d (style, xVec, yVec, k) =>
        let
          val layers = lowerErrorBars (xUnit, yUnit, policy, style, plotIdx, xVec, yVec, k)
          val count = List.length layers
        in
          (List.revAppend (layers, accRev), plotIdx + count)
        end
    | UBand2d (style, x, yLo, yHi) =>
        let
          val xv = convertVecToUnit (policy, x, xUnit)
          val yLoV = convertVecToUnit (policy, yLo, yUnit)
          val yHiV = convertVecToUnit (policy, yHi, yUnit)
          val n = RealVector.length xv
          val rows = Vector.tabulate (n, fn i =>
            let
              val a = RealVector.sub (yLoV, i)
              val b = RealVector.sub (yHiV, i)
            in
              {x = RealVector.sub (xv, i), yLo = Real.min (a, b), yHi = Real.max (a, b)}
            end)
          val layer = applyStyle style (Plot.ribbon rows)
        in
          (layer :: accRev, plotIdx + 1)
        end
    | UFun2d (style, xDomain, f) =>
        let
          val layer = lowerFun2d (xUnit, yUnit, policy, style, xDomain, f)
        in
          (layer :: accRev, plotIdx + 1)
        end
    | UHistogram (style, values, bins) =>
        let
          val layer = lowerHistogram (xUnit, yUnit, policy, style, values, bins)
        in
          (layer :: accRev, plotIdx + 1)
        end

  (* ---- Plot Assembly & Rendering Bridges ---- *)

  fun unitPlot2d {xAxis, yAxis, title, sizePt, policy, layers} : unit_plot2d =
    let
      val xUnit = #unit xAxis
      val yUnit = #unit yAxis
      val (revLayers, _) = List.foldl (lowerLayer (xUnit, yUnit, policy)) ([], 0) layers
      val p0 = Plot.plot2d (List.rev revLayers)
      val p1 = Plot.withXLabel (formatAxisLabel xAxis) p0
      val p2 = Plot.withYLabel (formatAxisLabel yAxis) p1
      val p3 =
        case title of
          SOME t => Plot.withTitle t p2
        | NONE => p2
      val p4 =
        case sizePt of
          SOME sz => Plot.withSizePt (validateSizePt sz) p3
        | NONE => p3
    in
      p4
    end

  fun toPlot2d (up : unit_plot2d) : Plot.plot2d = up

  fun toPanel (up : unit_plot2d) : VizFigure.panel =
    case Draw.bounds Draw.Empty of
      Geom2d.EmptyBox => Plot.toPanel up
    | Geom2d.Box _ => Plot.toPanel up
end
