# signature VIZ_SCALE

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_SCALE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_scale\_sig.sml](../../../../lib/viz/viz_scale_sig.sml) |

## Synopsis

```sml
signature VIZ_SCALE
structure VizScale :> VIZ_SCALE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizScale`](../str/VizScale.md) |  | [lib/viz/viz\_scale.sml](../../../../lib/viz/viz_scale.sml) |

Continuous, logarithmic, symlog, square-root, perceptual colormap, and
size scales with Talbot-Lin-Hanrahan (2010) Extended Wilkinson ticks.

## Contents

[Types](#types) &middot;
[Scale transforms, tick placement, color and size sampling](#scale-transforms-tick-placement-color-and-size-sampling) &middot;
[Classification break-point helpers](#classification-break-point-helpers)

## Interface

<pre>
signature VIZ_SCALE =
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
    | <a href="#con-binned">Binned</a> of {<a href="#fld-binned.breaks">breaks</a> : real vector, <a href="#fld-binned.colors">colors</a> : Color.t vector}
  datatype <a href="#type-size_scale">size_scale</a> =
      <a href="#con-arealinear">AreaLinear</a>
    | <a href="#con-radiuslinear">RadiusLinear</a>
    | <a href="#con-logsize">LogSize</a>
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
  val <a href="#val-samplesize">sampleSize</a> : size_scale * (real * real) * (real * real) -&gt; real -&gt; real
  val <a href="#val-classifyequal">classifyEqual</a> : real vector * int -&gt; real vector
  val <a href="#val-classifyquantile">classifyQuantile</a> : real vector * int -&gt; real vector
  val <a href="#val-classifyjenks">classifyJenks</a> : real vector * int -&gt; real vector
  val <a href="#val-classifystddev">classifyStdDev</a> : real vector * int -&gt; real vector
  val <a href="#val-classifyheadtail">classifyHeadTail</a> : real vector * int -&gt; real vector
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

![Comparison of Linear, Log10, Symlog, and Sqrt scale curves rendered on a normalized \[0, 1\] frame.](../fig/VIZ_SCALE-type-continuous.svg)

<details><summary>Code</summary>

```sml
let
  val _ = FontBook.default ()
  val w = 360.0
  val h = 150.0
  val padX = 24.0
  val padY = 20.0
  val cw = w - 2.0 * padX
  val ch = h - 2.0 * padY
  fun evalCurve (sc, lo, hi, col) =
    let
      val uLo = forward sc lo
      val uHi = forward sc hi
      val span = Real.max (1.0e~12, uHi - uLo)
      val pts = Vector.tabulate (33, fn i =>
        let
          val t = Real.fromInt i / 32.0
          val x = lo + t * (hi - lo)
          val u = (forward sc x - uLo) / span
        in
          Geom2d.pt (padX + t * cw, padY + (1.0 - u) * ch)
        end)
    in
      Draw.Stroke {
        contours = DrawPath.polyline pts,
        style = {widthPt = 1.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        paint = Draw.Solid col
      }
    end
  val frame = Draw.Stroke {
    contours = DrawPath.rect {minX = padX, minY = padY, maxX = padX + cw, maxY = padY + ch},
    style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
    paint = Draw.Solid (Color.fromRgb8 (160, 165, 175))
  }
in
  {
    widthPt = w,
    heightPt = h,
    background = SOME Color.white,
    root = Draw.Group [
      frame,
      evalCurve (Linear, 0.0, 10.0, Vector.sub (ColorPalette.okabeIto, 4)),
      evalCurve (Log10, 1.0, 100.0, Vector.sub (ColorPalette.okabeIto, 0)),
      evalCurve (Symlog {linThresh = 1.0}, ~10.0, 10.0, Vector.sub (ColorPalette.okabeIto, 2)),
      evalCurve (Sqrt, 0.0, 100.0, Vector.sub (ColorPalette.okabeIto, 5))
    ]
  }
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
  | Binned of {breaks : real vector, colors : Color.t vector}
```

Mapping from scalar data values or category indices to colors.

![Color swatches sampled via sampleColor across Sequential, Diverging, and Categorical scales.](../fig/VIZ_SCALE-type-color_scale.svg)

<details><summary>Code</summary>

```sml
let
  val _ = FontBook.default ()
  val seq = Sequential ColorPalette.viridis
  val divg = Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
  val cat = Categorical ColorPalette.okabeIto
  val n = 16
  fun row (y, cs, dom, k) =
    List.tabulate (k, fn i =>
      let
        val (lo, hi) = dom
        val v = lo + (Real.fromInt i + 0.5) / Real.fromInt k * (hi - lo)
        val x0 = 16.0 + Real.fromInt i * (328.0 / Real.fromInt k)
        val x1 = x0 + (328.0 / Real.fromInt k) - 1.5
      in
        Draw.Fill {
          contours = DrawPath.rect {minX = x0, minY = y, maxX = x1, maxY = y + 22.0},
          rule = Draw.NonZero,
          paint = Draw.Solid (sampleColor (cs, dom) v)
        }
      end)
in
  {
    widthPt = 360.0,
    heightPt = 112.0,
    background = SOME Color.white,
    root = Draw.Group (
      row (14.0, seq, (0.0, 1.0), n)
      @ row (45.0, divg, (~1.0, 1.0), n)
      @ row (76.0, cat, (0.0, 7.0), 8))
  }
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
| <a name="con-binned"></a>`Binned` | `{breaks : real vector, colors : Color.t vector}` | Discrete interval bins `[b_i, b_{i+1})` with closed top `[b_{k-1}, b_k]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binned.breaks"></a>`breaks` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binned.colors"></a>`colors` | `Color.t vector` |  |

### <a name="type-size_scale"></a>`size_scale`

```sml
datatype size_scale =
    AreaLinear
  | RadiusLinear
  | LogSize
```

Mapping from scalar magnitudes to marker or node radii in typographic points.

![Bubble radii sampled across AreaLinear, RadiusLinear, and LogSize over values \[1, 16, 49, 100\].](../fig/VIZ_SCALE-type-size_scale.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val vals = [1.0, 16.0, 49.0, 100.0]
  val scales = [
    ("AreaLinear", AreaLinear, Vector.sub (ColorPalette.okabeIto, 4)),
    ("RadiusLinear", RadiusLinear, Vector.sub (ColorPalette.okabeIto, 0)),
    ("LogSize", LogSize, Vector.sub (ColorPalette.okabeIto, 2))
  ]
  fun row (rIdx, (lbl, ss, col)) =
    let
      val cy = 28.0 + Real.fromInt rIdx * 42.0
      val para = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.5,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } lbl
      val txt = Draw.Paragraph {origin = Geom2d.pt (14.0, cy - 6.0), paragraph = para, paint = Draw.Solid Color.black}
      val circs = List.tabulate (List.length vals, fn i =>
        let
          val v = List.nth (vals, i)
          val rad = sampleSize (ss, (1.0, 100.0), (3.0, 16.0)) v
          val cx = 128.0 + Real.fromInt i * 58.0
        in
          Draw.FillAndStroke {
            contours = DrawPath.circle (Geom2d.pt (cx, cy), rad),
            rule = Draw.NonZero,
            fill = Draw.Solid (Color.withAlpha 0.35 col),
            style = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid col
          }
        end)
    in
      Draw.Group (txt :: circs)
    end
in
  {
    widthPt = 350.0,
    heightPt = 142.0,
    background = SOME Color.white,
    root = Draw.Group (List.tabulate (List.length scales, fn i => row (i, List.nth (scales, i))))
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arealinear"></a>`AreaLinear` |  | Scales circle area linearly with data value (`r ~ sqrt(v)`). |
| <a name="con-radiuslinear"></a>`RadiusLinear` |  | Scales circle radius linearly with data value (`r ~ v`). |
| <a name="con-logsize"></a>`LogSize` |  | Scales circle radius logarithmically over positive values (`r ~ ln(v)`). |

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

## Scale transforms, tick placement, color and size sampling

### <a name="val-forward"></a>`forward`

```sml
val forward : continuous -> real -> real
```

`forward scale x` maps data coordinate `x` into transformed axis space under `scale`.

Returns `NaN` when `x` lies outside the domain of `scale` (such as `x <= 0` for [`Log10`](#con-log10)).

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

### <a name="val-samplesize"></a>`sampleSize`

```sml
val sampleSize : size_scale * (real * real) * (real * real) -> real -> real
```

`sampleSize (ss, (dLo, dHi), (rLo, rHi)) v` maps scalar `v` in `[dLo, dHi]` to radius in `[rLo, rHi]` under `ss`.

Clamps `v` to `[dLo, dHi]` and returns finite positive radii without `NaN` on degenerate inputs.

**Example** `Real.abs (sampleSize (AreaLinear, (0.0, 100.0), (0.0, 10.0)) 25.0 - 5.0) < 1.0e~9`

## Classification break-point helpers

### <a name="val-classifyequal"></a>`classifyEqual`

```sml
val classifyEqual : real vector * int -> real vector
```

`classifyEqual (values, k)` computes `k + 1` equal-width bin edges spanning finite `values`.

Clamps `k < 1` to `1` and returns `#[0.0, 0.0]` when no finite values are present.

**Example** `Vector.length (classifyEqual (Vector.fromList [0.0, 10.0], 4)) = 5`

### <a name="val-classifyquantile"></a>`classifyQuantile`

```sml
val classifyQuantile : real vector * int -> real vector
```

`classifyQuantile (values, k)` computes `k + 1` equal-count quantile edges over finite `values`.

Clamps `k < 1` to `1` and returns `#[0.0, 0.0]` when no finite values are present.

**Example** `Real.abs (Vector.sub (classifyQuantile (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0], 2), 1) - 3.0) < 1.0e~9`

### <a name="val-classifyjenks"></a>`classifyJenks`

```sml
val classifyJenks : real vector * int -> real vector
```

`classifyJenks (values, k)` computes `k + 1` exact Fisher-Jenks natural-break edges minimizing within-class SSD.

Clamps `k < 1` to `1` and returns `#[0.0, 0.0]` when no finite values are present.

![Comparison of classifyEqual, classifyQuantile, classifyJenks, and classifyStdDev binned scales on a skewed dataset.](../fig/VIZ_SCALE-val-classifyjenks.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val xs = Vector.fromList [1.0, 2.0, 2.5, 3.0, 4.0, 14.0, 16.0, 20.0, 78.0, 100.0]
  val cols = Vector.tabulate (4, fn i =>
    ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis (Real.fromInt i / 3.0))
  val rows = [
    ("Equal", classifyEqual (xs, 4)),
    ("Quantile", classifyQuantile (xs, 4)),
    ("Fisher-Jenks", classifyJenks (xs, 4)),
    ("StdDev", classifyStdDev (xs, 4))
  ]
  fun drawRow (rIdx, (lbl, bs)) =
    let
      val y = 16.0 + Real.fromInt rIdx * 30.0
      val cs = Binned {breaks = bs, colors = cols}
      val para = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.0,
        maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } lbl
      val txt = Draw.Paragraph {origin = Geom2d.pt (12.0, y + 3.0), paragraph = para, paint = Draw.Solid Color.black}
      val swatches = List.tabulate (Vector.length xs, fn i =>
        let
          val v = Vector.sub (xs, i)
          val x0 = 96.0 + Real.fromInt i * 24.0
        in
          Draw.FillAndStroke {
            contours = DrawPath.rect {minX = x0, minY = y, maxX = x0 + 22.0, maxY = y + 18.0},
            rule = Draw.NonZero,
            fill = Draw.Solid (sampleColor (cs, (1.0, 100.0)) v),
            style = {widthPt = 0.5, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid Color.white
          }
        end)
    in
      Draw.Group (txt :: swatches)
    end
in
  {
    widthPt = 352.0,
    heightPt = 142.0,
    background = SOME Color.white,
    root = Draw.Group (List.tabulate (List.length rows, fn i => drawRow (i, List.nth (rows, i))))
  }
end
```

</details>

**Example** `let val bs = classifyJenks (Vector.fromList [1.0, 2.0, 10.0, 11.0], 2) in Vector.length bs = 3 andalso Vector.sub (bs, 1) > 2.0 andalso Vector.sub (bs, 1) <= 10.0 end`

### <a name="val-classifystddev"></a>`classifyStdDev`

```sml
val classifyStdDev : real vector * int -> real vector
```

`classifyStdDev (values, k)` computes `k + 1` standard-deviation edges centered at the sample mean.

Clamps `k < 1` to `1`, clamps interior breaks to `[min, max]`, and returns `#[0.0, 0.0]` if empty.

**Example** `Vector.length (classifyStdDev (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0], 3)) = 4`

### <a name="val-classifyheadtail"></a>`classifyHeadTail`

```sml
val classifyHeadTail : real vector * int -> real vector
```

`classifyHeadTail (values, maxK)` computes Jiang (2013) recursive mean splits up to `maxK` bins.

Stops early when the upper tail exceeds 40% of elements, returning `2 .. maxK + 1` monotone edges.

![Heavy-tailed Zipf values binned by classifyHeadTail showing recursive head/tail breakpoints.](../fig/VIZ_SCALE-val-classifyheadtail.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val xs = Vector.tabulate (16, fn i =>
    let val r = Real.fromInt (16 - i) in 200.0 / (r * r) end)
  val bs = classifyHeadTail (xs, 4)
  val k = Int.max (1, Vector.length bs - 1)
  val cols = Vector.tabulate (k, fn i =>
    ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.plasma
      (if k = 1 then 0.5 else Real.fromInt i / Real.fromInt (k - 1)))
  val cs = Binned {breaks = bs, colors = cols}
  val bars = List.tabulate (Vector.length xs, fn i =>
    let
      val v = Vector.sub (xs, i)
      val x0 = 20.0 + Real.fromInt i * 19.5
      val bh = 4.0 + 96.0 * (v / 200.0)
    in
      Draw.Fill {
        contours = DrawPath.rect {minX = x0, minY = 114.0 - bh, maxX = x0 + 16.5, maxY = 114.0},
        rule = Draw.NonZero,
        paint = Draw.Solid (sampleColor (cs, (0.0, 200.0)) v)
      }
    end)
  val para = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 8.0,
    maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
  } ("Head/Tail bins: " ^ Int.toString k)
  val lbl = Draw.Paragraph {origin = Geom2d.pt (20.0, 120.0), paragraph = para, paint = Draw.Solid Color.black}
in
  {
    widthPt = 352.0,
    heightPt = 140.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: bars)
  }
end
```

</details>

**Example** `let val bs = classifyHeadTail (Vector.fromList [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 10.0, 100.0], 4) in Vector.length bs >= 3 end`

---

<sub>Generated by runedoc from lib/viz/viz\_scale\_sig.sml; do not edit.</sub>
