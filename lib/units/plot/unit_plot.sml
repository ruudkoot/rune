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

  fun checkFinite (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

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

  fun convertVecToUnit (policy : UnitConvert.policy, qv : QuantityVec.t, dst : Unit.t) : RealVector.vector =
    let
      val src = QuantityVec.unit qv
      val vec = QuantityVec.toVector qv
    in
      if Unit.sameUnit (src, dst) then vec
      else
        let
          val pl = UnitConvert.plan {src = src, dst = dst, policy = policy}
        in
          case pl of
            UnitConvert.ConvLinear {scale} =>
              let
                val s = Unit.factorToReal scale
              in
                RealVector.map (fn x => checkFinite ("UnitPlot", s * x)) vec
              end
          | UnitConvert.ConvAffine {scale, offset} =>
              let
                val s = Unit.factorToReal scale
                val oVal = Unit.factorToReal offset
              in
                RealVector.map (fn x => checkFinite ("UnitPlot", s * x + oVal)) vec
              end
          | UnitConvert.ConvNonLinear {forward, ...} =>
              RealVector.map (fn x => checkFinite ("UnitPlot", forward x)) vec
        end
    end

  fun applyStyle (style : series_style) (layer : Plot.layer2d) : Plot.layer2d =
    let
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
      val uStr = UnitFormat.formatUnit (#fmtConfig ax) (#unit ax)
      val buf = CharBuf.new (String.size (#label ax) + String.size uStr + 4)
      val () = CharBuf.pushString (buf, #label ax)
      val () =
        if uStr = "" orelse Unit.symbol (#unit ax) = "" then ()
        else (
          CharBuf.pushString (buf, " (");
          CharBuf.pushString (buf, uStr);
          CharBuf.pushChar (buf, #")")
        )
    in
      CharBuf.toString buf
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
    if QuantityVec.length x <> QuantityVec.length y then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.line2d: x and y vectors must have equal length")
    else
      ULine2d (style, x, y)

  fun scatter2d style {x, y} : unit_layer =
    if QuantityVec.length x <> QuantityVec.length y then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.scatter2d: x and y vectors must have equal length")
    else
      UScatter2d (style, x, y)

  fun errorBars2d style {x, y, k} : unit_layer =
    if Vector.length x <> Vector.length y then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.errorBars2d: x and y vectors must have equal length")
    else if not (Real.isFinite k) orelse k <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.errorBars2d: coverage factor k must be finite and > 0")
    else
      UErrorBars2d (style, x, y, k)

  fun band2d style {x, yLo, yHi} : unit_layer =
    let
      val nx = QuantityVec.length x
    in
      if nx <> QuantityVec.length yLo orelse nx <> QuantityVec.length yHi then
        UnitError.fail (UnitError.InvalidArgument,
          "UnitPlot.band2d: x, yLo, and yHi vectors must have equal length")
      else
        UBand2d (style, x, yLo, yHi)
    end

  fun fun2d style {xDomain, f} : unit_layer =
    UFun2d (style, xDomain, f)

  fun histogram style {values, bins} : unit_layer =
    if bins <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.histogram: bins must be strictly positive")
    else if bins > #maxVecLen UnitLimits.default then
      UnitError.fail (UnitError.LimitExceeded,
        "UnitPlot.histogram: bins exceeds maxVecLen")
    else if QuantityVec.length values = 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "UnitPlot.histogram: values must be non-empty")
    else
      UHistogram (style, values, bins)

  (* ---- Layer Lowering ---- *)

  fun lowerErrorBars (xUnit, yUnit, policy, style, baseIdx, xVec, yVec, k) : Plot.layer2d list =
    let
      val n = Vector.length xVec
      val nan = 0.0 / 0.0
      val hasXUnc = ref false
      val convRows = Vector.tabulate (n, fn i =>
        let
          val xc = UncertainQuantity.toWith policy (Vector.sub (xVec, i), xUnit)
          val yc = UncertainQuantity.toWith policy (Vector.sub (yVec, i), yUnit)
          val xv = UncertainQuantity.value xc
          val xu = UncertainQuantity.stdUnc xc
          val yv = UncertainQuantity.value yc
          val yu = UncertainQuantity.stdUnc yc
          val () = if xu > 0.0 then hasXUnc := true else ()
        in
          (xv, xu, yv, yu)
        end)
      val vRows = Vector.map (fn (xv, _, yv, yu) =>
        {x = xv, y = yv, yLo = yv - k * yu, yHi = yv + k * yu}) convRows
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
                val (xv, xu, yv, _) = Vector.sub (convRows, i)
              in
                if xu > 0.0 then
                  let
                    val dx = k * xu
                    val acc1 = if List.null acc then acc else (nan, nan) :: acc
                  in
                    collectH (i + 1, (xv + dx, yv) :: (xv - dx, yv) :: acc1)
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
      (* Probe sample points so return-dimension mismatches surface at unitPlot2d time
         without failing on isolated poles such as 1/x at 0. *)
      val mid = 0.5 * (a + b)
      val off = a + 0.37 * (b - a)
      fun probe [] = ()
        | probe (xTry :: rest) =
            let
              val checkRes =
                let
                  val qx = Quantity.make (xTry, xUnit)
                  val qy = f qx
                in
                  ignore (UnitConvert.plan {
                    src = Quantity.unit qy,
                    dst = yUnit,
                    policy = policy
                  });
                  SOME ()
                end
                handle UnitError.Error {code = UnitError.Overflow, ...} => NONE
                     | UnitError.Error d => raise UnitError.Error d
                     | Div => NONE
                     | Domain => NONE
            in
              case checkRes of
                SOME () => ()
              | NONE => probe rest
            end
      val () = probe [mid, a, b, off]
      fun wrappedF (xDisp : real) : real =
        let
          val qx = Quantity.make (xDisp, xUnit)
          val qy = f qx
        in
          UnitConvert.convertRealWith policy {
            src = Quantity.unit qy,
            dst = yUnit,
            value = Quantity.value qy
          }
        end
    in
      applyStyle style (Plot.fun2dRange ((a, b), wrappedF))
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
        if Real.== (minVal, maxVal) then (minVal - 0.5, maxVal + 0.5)
        else (minVal, maxVal)
      val width = (hi - lo) / Real.fromInt bins
      val counts = Array.array (bins, 0)
      fun countLoop i =
        if i >= n then ()
        else
          let
            val v = RealVector.sub (xs, i)
            val raw = Real.floor ((v - lo) / width)
            val bIdx =
              if raw < 0 then 0
              else if raw >= bins then bins - 1
              else raw
          in
            Array.update (counts, bIdx, Array.sub (counts, bIdx) + 1);
            countLoop (i + 1)
          end
      val () = countLoop 0
      val rows = Vector.tabulate (2 * bins, fn idx =>
        let
          val b = idx div 2
          val isRight = (idx mod 2 = 1)
          val xEdge =
            if not isRight then lo + Real.fromInt b * width
            else if b = bins - 1 then hi
            else lo + Real.fromInt (b + 1) * width
          val h = yScale * Real.fromInt (Array.sub (counts, b))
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
          val rows = Vector.tabulate (n, fn i => {
            x = RealVector.sub (xv, i),
            yLo = RealVector.sub (yLoV, i),
            yHi = RealVector.sub (yHiV, i)
          })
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
