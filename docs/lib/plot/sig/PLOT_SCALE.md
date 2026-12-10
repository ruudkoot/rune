# signature PLOT_SCALE

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; **PLOT_SCALE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/plot/plot\_scale\_sig.sml](../../../../lib/plot/plot_scale_sig.sml) |

## Synopsis

```sml
signature PLOT_SCALE
structure PlotScale :> PLOT_SCALE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlotScale`](../str/PlotScale.md) |  | [lib/plot/plot\_scale.sml](../../../../lib/plot/plot_scale.sml) |

Continuous, logarithmic, symlog, categorical, and perceptual colormap scales
with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick placement.

## Contents

[Types](#types) &middot;
[Scale transforms, tick placement, and color sampling](#scale-transforms-tick-placement-and-color-sampling)

## Interface

<pre>
signature PLOT_SCALE =
sig
  datatype <a href="#type-continuous">continuous</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-log10">Log10</a>
    | <a href="#con-logbase">LogBase</a> of real
    | <a href="#con-symlog">Symlog</a> of {<a href="#fld-symlog.linthresh">linThresh</a> : real}
    | <a href="#con-sqrt">Sqrt</a>
    | <a href="#con-reverse">Reverse</a> of continuous
  datatype <a href="#type-color_scale">color_scale</a> =
      <a href="#con-sequential">Sequential</a> of (real * Color.t) list
    | <a href="#con-diverging">Diverging</a> of {<a href="#fld-diverging.cmap">cmap</a> : (real * Color.t) list, <a href="#fld-diverging.pivot">pivot</a> : real}
    | <a href="#con-categorical">Categorical</a> of Color.t vector
  type <a href="#type-tick">tick</a> = {
    <a href="#fld-tick.value">value</a> : real,
    <a href="#fld-tick.label">label</a> : string,
    <a href="#fld-tick.major">major</a> : bool
  }
  val <a href="#val-forward">forward</a> : continuous -&gt; real -&gt; real
  val <a href="#val-inverse">inverse</a> : continuous -&gt; real -&gt; real
  val <a href="#val-ticks">ticks</a> : {
    <a href="#fld-ticks.scale">scale</a> : continuous,
    <a href="#fld-ticks.minval">minVal</a> : real,
    <a href="#fld-ticks.maxval">maxVal</a> : real,
    <a href="#fld-ticks.targetcount">targetCount</a> : int,
    <a href="#fld-ticks.availablept">availablePt</a> : real,
    <a href="#fld-ticks.labelsizept">labelSizePt</a> : real
  } -&gt; tick list
  val <a href="#val-samplecolor">sampleColor</a> : color_scale * (real * real) -&gt; real -&gt; Color.t
end
</pre>

## Types

### <a name="type-continuous"></a>`continuous`

```sml
datatype continuous =
    Linear
  | Log10
  | LogBase of real
  | Symlog of {linThresh : real}
  | Sqrt
  | Reverse of continuous
```

Continuous 1D coordinate transformation mapping data values to linear axis coordinates.

![2 x 2 comparison of Linear, Log10, Symlog, and Sqrt Y-axis coordinate scales.](../fig/PLOT_SCALE-type-continuous.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  | Identity linear scale `x \|-> x`. |
| <a name="con-log10"></a>`Log10` |  | Base-10 logarithmic scale `x \|-> log10(x)` for `x > 0`. |
| <a name="con-logbase"></a>`LogBase` | `real` | Positive base-`b` logarithmic scale `x \|-> ln(x) / ln(b)` (`b > 0`, `b <> 1`). |
| <a name="con-symlog"></a>`Symlog` | `{linThresh : real}` | Symmetric log scale linear on `[-linThresh, linThresh]` and logarithmic outside. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symlog.linthresh"></a>`linThresh` | `real` |  |
| <a name="con-sqrt"></a>`Sqrt` |  | Non-negative square-root scale `x \|-> sqrt(x)` for `x >= 0`. |
| <a name="con-reverse"></a>`Reverse` | `continuous` | Reflected axis scale negating the transformed coordinate of the inner scale. |

### <a name="type-color_scale"></a>`color_scale`

```sml
datatype color_scale =
    Sequential of (real * Color.t) list
  | Diverging of {cmap : (real * Color.t) list, pivot : real}
  | Categorical of Color.t vector
```

Mapping from scalar data values or category indices to colors.

![Color ramps evaluated via sampleColor across Sequential, Diverging, and Categorical scales.](../fig/PLOT_SCALE-type-color_scale.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sequential"></a>`Sequential` | `(real * Color.t) list` | Monotone perceptual ramp over normalized `[0, 1]` color stops. |
| <a name="con-diverging"></a>`Diverging` | `{cmap : (real * Color.t) list, pivot : real}` | Diverging ramp centered symmetrically at `pivot`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-diverging.cmap"></a>`cmap` | `(real * Color.t) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-diverging.pivot"></a>`pivot` | `real` |  |
| <a name="con-categorical"></a>`Categorical` | `Color.t vector` | Discrete cyclic palette indexed by rounded category index. |

### <a name="type-tick"></a>`tick`

```sml
type tick = {
  value : real,
  label : string,
  major : bool
}
```

Single axis tick mark with data value, formatted label, and major/minor flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tick.value"></a>`value` | `real` |  |
| <a name="fld-tick.label"></a>`label` | `string` |  |
| <a name="fld-tick.major"></a>`major` | `bool` |  |

## Scale transforms, tick placement, and color sampling

### <a name="val-forward"></a>`forward`

```sml
val forward : continuous -> real -> real
```

`forward scale x` maps data coordinate `x` into transformed axis space under `scale`.

Returns `NaN` when `x` lies outside the domain of `scale` (such as `x <= 0` for [`Log10`](#con-log10)).

![Forward vs. Reverse scale transformations with major ticks from ticks.](../fig/PLOT_SCALE-val-forward.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `Real.abs (forward Log10 1000.0 - 3.0) < 1.0e~12`

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : continuous -> real -> real
```

`inverse scale u` maps transformed coordinate `u` back into data space under `scale`.

Exact inverse of `forward scale` across valid domain values.

**Example** `Real.abs (inverse (Symlog {linThresh = 1.0}) (forward (Symlog {linThresh = 1.0}) ~25.0) + 25.0) < 1.0e~11`

### <a name="val-ticks"></a>`ticks`

```sml
val ticks : {
  scale : continuous,
  minVal : real,
  maxVal : real,
  targetCount : int,
  availablePt : real,
  labelSizePt : real
} -> tick list
```

`ticks cfg` computes nice major and optional minor ticks spanning `[#minVal cfg, #maxVal cfg]`.

Uses Talbot-Lin-Hanrahan (2010) Extended Wilkinson scoring for linear scales, decade
formatting (`$10^{k}$`) for [`Log10`](#con-log10), and ASCII `-` signs on all negative labels.

**Example** `not (List.null (ticks {scale = Linear, minVal = 0.0, maxVal = 10.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.5}))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ticks.scale"></a>`scale` | `continuous` |  |
| <a name="fld-ticks.minval"></a>`minVal` | `real` |  |
| <a name="fld-ticks.maxval"></a>`maxVal` | `real` |  |
| <a name="fld-ticks.targetcount"></a>`targetCount` | `int` |  |
| <a name="fld-ticks.availablept"></a>`availablePt` | `real` |  |
| <a name="fld-ticks.labelsizept"></a>`labelSizePt` | `real` |  |

### <a name="val-samplecolor"></a>`sampleColor`

```sml
val sampleColor : color_scale * (real * real) -> real -> Color.t
```

`sampleColor (cs, (lo, hi)) v` evaluates color scale `cs` at `v` over domain `[lo, hi]`.

Sequential and diverging scales interpolate in perceptual Oklab space; categorical scales
wrap cyclically over the palette vector.

**Example** `Color.approxEqual 1e~6 (sampleColor (Sequential ColorPalette.viridis, (0.0, 1.0)) 0.0, ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis 0.0)`

---

<sub>Generated by runedoc from lib/plot/plot\_scale\_sig.sml; do not edit.</sub>
