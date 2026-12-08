(* Continuous, logarithmic, symlog, categorical, and perceptual colormap scales
   with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement.

   Area: Graphics *)
signature PLOT_SCALE =
sig
  (* ---- Types ---- *)

  (* Continuous 1D coordinate transformation mapping data values to linear axis coordinates. *)
  datatype continuous =
      Linear                     (* Identity linear scale `x |-> x`. *)
    | Log10                      (* Base-10 logarithmic scale `x |-> log10(x)` for `x > 0`. *)
    | LogBase of real            (* Positive base-`b` logarithmic scale `x |-> ln(x) / ln(b)` (`b > 0`, `b <> 1`). *)
    | Symlog of {linThresh : real} (* Symmetric log scale linear on `[-linThresh, linThresh]` and logarithmic outside. *)
    | Sqrt                       (* Non-negative square-root scale `x |-> sqrt(x)` for `x >= 0`. *)
    | Reverse of continuous      (* Reflected axis scale negating the transformed coordinate of the inner scale. *)

  (* Mapping from scalar data values or category indices to colors. *)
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
