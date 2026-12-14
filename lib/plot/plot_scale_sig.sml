(* Continuous, logarithmic, symlog, categorical, and perceptual colormap scales
   with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement.

   Area: Graphics *)
signature PLOT_SCALE =
sig
  (* ---- Types ---- *)

  (* Continuous 1D coordinate transformation mapping data values to linear axis coordinates.

     Figure: 2 x 2 comparison of `Linear`, `Log10`, `Symlog`, and `Sqrt` Y-axis coordinate scales.

         let
           fun panel title ySc (a, b) f =
             Plot.single
               (Plot.withSizePt (240.0, 175.0)
                 (Plot.withTitle title
                   (Plot.withYScale ySc
                     (Plot.withXLabel "$x$"
                       (Plot.withYLabel "$y$"
                         (Plot.plot2d [Plot.fun2dRange ((a, b), f)]))))))
         in
           Plot.toDraw (FontBook.default ())
             (Plot.grid {rows = 2, cols = 2, gapPt = 10.0} [
               panel "Linear" Linear (0.0, 10.0) (fn x => x * x),
               panel "Log10" Log10 (0.0, 8.0) Math.exp,
               panel "Symlog (linThresh = 1)" (Symlog {linThresh = 1.0}) (~10.0, 10.0) (fn x => x * x * x),
               panel "Sqrt" Sqrt (0.0, 100.0) (fn x => x * x)
             ])
         end *)
  datatype continuous =
      Linear                     (* Identity linear scale `x |-> x`. *)
    | Log10                      (* Base-10 logarithmic scale `x |-> log10(x)` for `x > 0`. *)
    | LogBase of real            (* Positive base-`b` logarithmic scale `x |-> ln(x) / ln(b)` (`b > 0`, `b <> 1`). *)
    | Symlog of {linThresh : real} (* Symmetric log scale linear on `[-linThresh, linThresh]` and logarithmic outside. *)
    | Sqrt                       (* Non-negative square-root scale `x |-> sqrt(x)` for `x >= 0`. *)
    | Reverse of continuous      (* Reflected axis scale negating the transformed coordinate of the inner scale. *)

  (* Mapping from scalar data values or category indices to colors.

     Figure: Color ramps evaluated via `sampleColor` across `Sequential`, `Diverging`, and `Categorical` scales.

         let
           val seq = Sequential ColorPalette.viridis
           val divg = Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
           val cat = Categorical ColorPalette.okabeIto
           val nSeq = 24
           fun strip (y, cs, dom, i, n) =
             let
               val x0 = Real.fromInt i / Real.fromInt n
               val x1 = Real.fromInt (i + 1) / Real.fromInt n
               val (lo, hi) = dom
               val v = lo + (Real.fromInt i + 0.5) / Real.fromInt n * (hi - lo)
               val c = sampleColor (cs, dom) v
             in
               Plot.withColor c (Plot.withLineWidth 18.0
                 (Plot.line (Vector.fromList [(x0, y), (x1, y)])))
             end
           val seqLayers = List.tabulate (nSeq, fn i => strip (2.0, seq, (0.0, 1.0), i, nSeq))
           val divLayers = List.tabulate (nSeq, fn i => strip (1.0, divg, (~1.0, 1.0), i, nSeq))
           val catLayers = List.tabulate (8, fn i =>
             let val c = sampleColor (cat, (0.0, 7.0)) (Real.fromInt i)
             in
               Plot.withMarker (Plot.MarkerSquare, 9.0)
                 (Plot.withFillColor c
                   (Plot.withColor (Color.fromRgb8 (40, 40, 40))
                     (Plot.scatter (Vector.fromList [((Real.fromInt i + 0.5) / 8.0, 0.0)]))))
             end)
           val yTicks = [
             {value = 0.0, label = "Categorical", major = true},
             {value = 1.0, label = "Diverging", major = true},
             {value = 2.0, label = "Sequential", major = true}
           ]
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (Plot.withSizePt (380.0, 210.0)
                 (Plot.withTitle "Color Scales via sampleColor"
                   (Plot.withXLabel "Normalized domain"
                     (Plot.withXLim (~0.04, 1.04)
                       (Plot.withYLim (~0.6, 2.6)
                         (Plot.withYTicks (SOME yTicks)
                           (Plot.plot2d (seqLayers @ divLayers @ catLayers)))))))))
         end *)
  datatype color_scale =
      Sequential of (real * Color.t) list (* Monotone perceptual ramp over normalized `[0, 1]` color stops. *)
    | Diverging of {cmap : (real * Color.t) list, pivot : real} (* Diverging ramp centered symmetrically at `pivot`. *)
    | Categorical of Color.t vector (* Discrete cyclic palette indexed by rounded category index. *)

  (* Single axis tick mark with data value, formatted label, and major/minor flag. *)
  type tick = {
    value : real,
    label : string,
    major : bool
  }

  (* ---- Scale transforms, tick placement, and color sampling ---- *)

  (* `forward scale x` maps data coordinate `x` into transformed axis space under `scale`.

     Returns `NaN` when `x` lies outside the domain of `scale` (such as `x <= 0` for `Log10`).

     Figure: Forward vs. `Reverse` scale transformations with major ticks from `ticks`.

         let
           val revLin = Reverse Linear
           val revSym = Reverse (Symlog {linThresh = 1.0})
           val tks = ticks {
             scale = revLin, minVal = ~8.0, maxVal = 8.0,
             targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
           }
           val tickPts = Vector.fromList (List.mapPartial (fn tk =>
             if #major tk then SOME (#value tk, forward revLin (#value tk)) else NONE) tks)
         in
           Plot.toDraw (FontBook.default ())
             (Plot.single
               (Plot.withSizePt (360.0, 230.0)
                 (Plot.withTitle "Forward vs. Reverse Scales"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$\\mathrm{forward}(x)$"
                       (Plot.withXTicks (SOME tks)
                         (Plot.plot2d [
                           Plot.withLabel "Linear" (Plot.fun2dRange ((~8.0, 8.0), forward Linear)),
                           Plot.withLabel "Reverse Linear" (Plot.fun2dRange ((~8.0, 8.0), forward revLin)),
                           Plot.withLabel "Reverse Symlog" (Plot.withDash [4.0, 3.0] (Plot.fun2dRange ((~8.0, 8.0), forward revSym))),
                           Plot.withLabel "Major ticks" (Plot.withMarker (Plot.MarkerCircle, 3.2) (Plot.scatter tickPts))
                         ])))))))
         end

     Example: `Real.abs (forward Log10 1000.0 - 3.0) < 1.0e~12` *)
  val forward : continuous -> real -> real

  (* `inverse scale u` maps transformed coordinate `u` back into data space under `scale`.

     Exact inverse of `forward scale` across valid domain values.

     Example: `Real.abs (inverse (Symlog {linThresh = 1.0}) (forward (Symlog {linThresh = 1.0}) ~25.0) + 25.0) < 1.0e~11` *)
  val inverse : continuous -> real -> real

  (* `ticks cfg` computes nice major and optional minor ticks spanning `[#minVal cfg, #maxVal cfg]`.

     Uses Talbot-Lin-Hanrahan (2010) Extended Wilkinson scoring for linear scales, decade
     formatting (`$10^{k}$`) for `Log10`, and ASCII `-` signs on all negative labels.

     Example: `not (List.null (ticks {scale = Linear, minVal = 0.0, maxVal = 10.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.5}))` *)
  val ticks : {
    scale : continuous,
    minVal : real,
    maxVal : real,
    targetCount : int,
    availablePt : real,
    labelSizePt : real
  } -> tick list

  (* `sampleColor (cs, (lo, hi)) v` evaluates color scale `cs` at `v` over domain `[lo, hi]`.

     Sequential and diverging scales interpolate in perceptual Oklab space; categorical scales
     wrap cyclically over the palette vector.

     Example: `Color.approxEqual 1e~6 (sampleColor (Sequential ColorPalette.viridis, (0.0, 1.0)) 0.0, ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis 0.0)` *)
  val sampleColor : color_scale * (real * real) -> real -> Color.t
end
