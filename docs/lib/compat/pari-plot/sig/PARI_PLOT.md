# signature PARI_PLOT

[PARI/GP Plotting Compatibility Bridge](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PARI_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/pari/plot/pari\_plot\_sig.sml](../../../../../lib/compat/pari/plot/pari_plot_sig.sml) |

## Synopsis

```sml
signature PARI_PLOT
structure PariPlot :> PARI_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PariPlot`](../str/PariPlot.md) |  | [lib/compat/pari/plot/pari\_plot.sml](../../../../../lib/compat/pari/plot/pari_plot.sml) |

Thin plotting compatibility bridge in `lib/compat/pari/plot` implementing
all 33 PARI/GP 2.19.1 `graphic` functions over Rune's `lib/plot` and
`lib/draw` (SVG, PNG, PDF, and PostScript/ASCII export).

No Rune library under `lib/` may ever depend on `lib/compat/*`.

**Equivalents** PARI/GP [`plot`](#val-plot), [`ploth`](#val-ploth), [`plothraw`](#val-plothraw), [`plotexport`](#val-plotexport),
[`plothexport`](#val-plothexport), [`plothrawexport`](#val-plothrawexport), [`plotinit`](#val-plotinit), [`plotkill`](#val-plotkill), [`plotmove`](#val-plotmove),
[`plotrmove`](#val-plotrmove), [`plotlines`](#val-plotlines), [`plotrline`](#val-plotrline), [`plotpoints`](#val-plotpoints), [`plotrpoint`](#val-plotrpoint),
[`plotbox`](#val-plotbox), [`plotrbox`](#val-plotrbox), [`plotarc`](#val-plotarc), [`plotstring`](#val-plotstring), [`plotcolor`](#val-plotcolor), [`plotlinetype`](#val-plotlinetype),
[`plotpointsize`](#val-plotpointsize), [`plotpointtype`](#val-plotpointtype), [`plotclip`](#val-plotclip), [`plotcopy`](#val-plotcopy), [`plotcursor`](#val-plotcursor),
[`plotdraw`](#val-plotdraw), [`plotscale`](#val-plotscale), [`plotrecth`](#val-plotrecth), [`plotrecthraw`](#val-plotrecthraw), [`plothsizes`](#val-plothsizes),
[`psdraw`](#val-psdraw), [`psploth`](#val-psploth), [`psplothraw`](#val-psplothraw).

## Contents

[Rectwindow canvas state](#rectwindow-canvas-state) &middot;
[High-level function and data plotting](#high-level-function-and-data-plotting) &middot;
[Rectwindow low-level drawing primitives](#rectwindow-low-level-drawing-primitives)

## Interface

<pre>
signature PARI_PLOT =
sig
  type <a href="#type-canvas">canvas</a>
  datatype <a href="#type-format">format</a> = <a href="#con-fmtsvg">FmtSvg</a> | <a href="#con-fmtps">FmtPs</a> | <a href="#con-fmtpng">FmtPng</a> | <a href="#con-fmtpdf">FmtPdf</a>
  val <a href="#val-emptycanvas">emptyCanvas</a> : canvas
  val <a href="#val-plot">plot</a> : PariGen.ctx -&gt; (PariGen.gen -&gt; PariGen.gen) * PariGen.gen * PariGen.gen * {<a href="#fld-plot.ymin">ymin</a> : RealBall.t option, <a href="#fld-plot.ymax">ymax</a> : RealBall.t option, <a href="#fld-plot.width">width</a> : int, <a href="#fld-plot.height">height</a> : int} -&gt; string
  val <a href="#val-ploth">ploth</a> : PariGen.ctx -&gt; (PariGen.gen -&gt; PariGen.gen) * PariGen.gen * PariGen.gen * int * int -&gt; Draw.scene * {<a href="#fld-ploth.xmin">xmin</a> : real, <a href="#fld-ploth.xmax">xmax</a> : real, <a href="#fld-ploth.ymin">ymin</a> : real, <a href="#fld-ploth.ymax">ymax</a> : real}
  val <a href="#val-plothexport">plothexport</a> : PariGen.ctx -&gt; format * (PariGen.gen -&gt; PariGen.gen) * PariGen.gen * PariGen.gen * int * int -&gt; Word8Vector.vector
  val <a href="#val-plothraw">plothraw</a> : PariGen.ctx -&gt; PariGen.gen * PariGen.gen * int -&gt; Draw.scene
  val <a href="#val-plothrawexport">plothrawexport</a> : PariGen.ctx -&gt; format * PariGen.gen * PariGen.gen * int -&gt; Word8Vector.vector
  val <a href="#val-plothsizes">plothsizes</a> : unit -&gt; {<a href="#fld-plothsizes.width">width</a> : int, <a href="#fld-plothsizes.height">height</a> : int, <a href="#fld-plothsizes.hunit">hunit</a> : int, <a href="#fld-plothsizes.vunit">vunit</a> : int, <a href="#fld-plothsizes.fwidth">fwidth</a> : int, <a href="#fld-plothsizes.fheight">fheight</a> : int, <a href="#fld-plothsizes.dpi">dpi</a> : int}
  val <a href="#val-psploth">psploth</a> : PariGen.ctx -&gt; (PariGen.gen -&gt; PariGen.gen) * PariGen.gen * PariGen.gen * int * int -&gt; string
  val <a href="#val-psplothraw">psplothraw</a> : PariGen.ctx -&gt; PariGen.gen * PariGen.gen * int -&gt; string
  val <a href="#val-plotinit">plotinit</a> : canvas * int * int option * int option * int -&gt; canvas
  val <a href="#val-plotkill">plotkill</a> : canvas * int -&gt; canvas
  val <a href="#val-plotscale">plotscale</a> : canvas * int * real * real * real * real -&gt; canvas
  val <a href="#val-plotmove">plotmove</a> : canvas * int * real * real -&gt; canvas
  val <a href="#val-plotrmove">plotrmove</a> : canvas * int * real * real -&gt; canvas
  val <a href="#val-plotcursor">plotcursor</a> : canvas * int -&gt; real * real
  val <a href="#val-plotlines">plotlines</a> : canvas * int * real vector * real vector * bool -&gt; canvas
  val <a href="#val-plotrline">plotrline</a> : canvas * int * real * real -&gt; canvas
  val <a href="#val-plotpoints">plotpoints</a> : canvas * int * real vector * real vector -&gt; canvas
  val <a href="#val-plotrpoint">plotrpoint</a> : canvas * int * real * real -&gt; canvas
  val <a href="#val-plotbox">plotbox</a> : canvas * int * real * real * bool -&gt; canvas
  val <a href="#val-plotrbox">plotrbox</a> : canvas * int * real * real * bool -&gt; canvas
  val <a href="#val-plotarc">plotarc</a> : canvas * int * real * real * real * real * bool -&gt; canvas
  val <a href="#val-plotstring">plotstring</a> : canvas * int * string * int -&gt; canvas
  val <a href="#val-plotcolor">plotcolor</a> : canvas * int * int -&gt; canvas
  val <a href="#val-plotlinetype">plotlinetype</a> : canvas * int * int -&gt; canvas
  val <a href="#val-plotpointsize">plotpointsize</a> : canvas * int * real -&gt; canvas
  val <a href="#val-plotpointtype">plotpointtype</a> : canvas * int * int -&gt; canvas
  val <a href="#val-plotclip">plotclip</a> : canvas * int -&gt; canvas
  val <a href="#val-plotcopy">plotcopy</a> : canvas * int * int * real * real * int -&gt; canvas
  val <a href="#val-plotrecth">plotrecth</a> : PariGen.ctx -&gt; canvas * int * (PariGen.gen -&gt; PariGen.gen) * PariGen.gen * PariGen.gen * int * int -&gt; canvas * {<a href="#fld-plotrecth.xmin">xmin</a> : real, <a href="#fld-plotrecth.xmax">xmax</a> : real, <a href="#fld-plotrecth.ymin">ymin</a> : real, <a href="#fld-plotrecth.ymax">ymax</a> : real}
  val <a href="#val-plotrecthraw">plotrecthraw</a> : PariGen.ctx -&gt; canvas * int * PariGen.gen * int -&gt; canvas
  val <a href="#val-plotdraw">plotdraw</a> : canvas * (int * real * real) list * int -&gt; Draw.scene
  val <a href="#val-plotexport">plotexport</a> : format * canvas * (int * real * real) list * int -&gt; Word8Vector.vector
  val <a href="#val-psdraw">psdraw</a> : canvas * (int * real * real) list * int -&gt; string
end
</pre>

## Rectwindow canvas state

### <a name="type-canvas"></a>`canvas`

```sml
type canvas
```

Immutable collection of PARI rectwindow buffers backed by [`Draw.scene`](../../../draw/sig/DRAW.md#type-scene) primitives.

### <a name="type-format"></a>`format`

```sml
datatype format = FmtSvg | FmtPs | FmtPng | FmtPdf
```

Supported export formats (`"svg"`, `"ps"`, `"png"`, `"pdf"`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fmtsvg"></a>`FmtSvg` |  |  |
| <a name="con-fmtps"></a>`FmtPs` |  |  |
| <a name="con-fmtpng"></a>`FmtPng` |  |  |
| <a name="con-fmtpdf"></a>`FmtPdf` |  |  |

### <a name="val-emptycanvas"></a>`emptyCanvas`

```sml
val emptyCanvas : canvas
```

Empty rectwindow collection.

## High-level function and data plotting

### <a name="val-plot"></a>`plot`

```sml
val plot : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * {ymin : RealBall.t option, ymax : RealBall.t option, width : int, height : int} -> string
```

`plot ctx (f, a, b, opts)` renders an ASCII-art terminal plot of `f` on `[a, b]`.

**Equivalents** PARI/GP [`plot`](#val-plot).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plot.ymin"></a>`ymin` | `RealBall.t option` |  |
| <a name="fld-plot.ymax"></a>`ymax` | `RealBall.t option` |  |
| <a name="fld-plot.width"></a>`width` | `int` |  |
| <a name="fld-plot.height"></a>`height` | `int` |  |

### <a name="val-ploth"></a>`ploth`

```sml
val ploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Draw.scene * {xmin : real, xmax : real, ymin : real, ymax : real}
```

`ploth ctx (f, a, b, flags, nPts)` builds a [`Draw.scene`](../../../draw/sig/DRAW.md#type-scene) plotting real/parametric/recursive curve `f` on `[a, b]` over `lib/plot`.

**Equivalents** PARI/GP [`ploth`](#val-ploth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ploth.xmin"></a>`xmin` | `real` |  |
| <a name="fld-ploth.xmax"></a>`xmax` | `real` |  |
| <a name="fld-ploth.ymin"></a>`ymin` | `real` |  |
| <a name="fld-ploth.ymax"></a>`ymax` | `real` |  |

### <a name="val-plothexport"></a>`plothexport`

```sml
val plothexport : PariGen.ctx -> format * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Word8Vector.vector
```

`plothexport ctx (fmt, f, a, b, flags, nPts)` exports [`ploth`](#val-ploth) directly to SVG/PS/PNG/PDF bytes.

**Equivalents** PARI/GP [`plothexport`](#val-plothexport).

### <a name="val-plothraw"></a>`plothraw`

```sml
val plothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> Draw.scene
```

`plothraw ctx (xs, ys, flags)` builds a [`Draw.scene`](../../../draw/sig/DRAW.md#type-scene) from coordinate vectors `(xs, ys)`.

**Equivalents** PARI/GP [`plothraw`](#val-plothraw).

### <a name="val-plothrawexport"></a>`plothrawexport`

```sml
val plothrawexport : PariGen.ctx -> format * PariGen.gen * PariGen.gen * int -> Word8Vector.vector
```

`plothrawexport ctx (fmt, xs, ys, flags)` exports [`plothraw`](#val-plothraw) directly to SVG/PS/PNG/PDF bytes.

**Equivalents** PARI/GP [`plothrawexport`](#val-plothrawexport).

### <a name="val-plothsizes"></a>`plothsizes`

```sml
val plothsizes : unit -> {width : int, height : int, hunit : int, vunit : int, fwidth : int, fheight : int, dpi : int}
```

`plothsizes ()` returns the default plot dimensions `(width, height, hunit, vunit, fwidth, fheight, dpi)`.

**Equivalents** PARI/GP [`plothsizes`](#val-plothsizes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plothsizes.width"></a>`width` | `int` |  |
| <a name="fld-plothsizes.height"></a>`height` | `int` |  |
| <a name="fld-plothsizes.hunit"></a>`hunit` | `int` |  |
| <a name="fld-plothsizes.vunit"></a>`vunit` | `int` |  |
| <a name="fld-plothsizes.fwidth"></a>`fwidth` | `int` |  |
| <a name="fld-plothsizes.fheight"></a>`fheight` | `int` |  |
| <a name="fld-plothsizes.dpi"></a>`dpi` | `int` |  |

### <a name="val-psploth"></a>`psploth`

```sml
val psploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> string
```

`psploth ctx (f, a, b, flags, nPts)` renders [`ploth`](#val-ploth) in PostScript/EPS format.

**Equivalents** PARI/GP [`psploth`](#val-psploth).

### <a name="val-psplothraw"></a>`psplothraw`

```sml
val psplothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> string
```

`psplothraw ctx (xs, ys, flags)` renders [`plothraw`](#val-plothraw) in PostScript/EPS format.

**Equivalents** PARI/GP [`psplothraw`](#val-psplothraw).

## Rectwindow low-level drawing primitives

### <a name="val-plotinit"></a>`plotinit`

```sml
val plotinit : canvas * int * int option * int option * int -> canvas
```

`plotinit (cv, w, xOpt, yOpt, flags)` allocates rectwindow `w` of size `(x, y)` in `cv`.

**Equivalents** PARI/GP [`plotinit`](#val-plotinit).

### <a name="val-plotkill"></a>`plotkill`

```sml
val plotkill : canvas * int -> canvas
```

`plotkill (cv, w)` frees rectwindow `w`.

**Equivalents** PARI/GP [`plotkill`](#val-plotkill).

### <a name="val-plotscale"></a>`plotscale`

```sml
val plotscale : canvas * int * real * real * real * real -> canvas
```

`plotscale (cv, w, x1, x2, y1, y2)` sets the world coordinate bounding box of rectwindow `w`.

**Equivalents** PARI/GP [`plotscale`](#val-plotscale).

### <a name="val-plotmove"></a>`plotmove`

```sml
val plotmove : canvas * int * real * real -> canvas
```

`plotmove (cv, w, x, y)` moves the cursor of rectwindow `w` to `(x, y)`.

**Equivalents** PARI/GP [`plotmove`](#val-plotmove).

### <a name="val-plotrmove"></a>`plotrmove`

```sml
val plotrmove : canvas * int * real * real -> canvas
```

`plotrmove (cv, w, dx, dy)` moves the cursor of rectwindow `w` by `(dx, dy)`.

**Equivalents** PARI/GP [`plotrmove`](#val-plotrmove).

### <a name="val-plotcursor"></a>`plotcursor`

```sml
val plotcursor : canvas * int -> real * real
```

`plotcursor (cv, w)` returns the current cursor coordinates `(x, y)` of rectwindow `w`.

**Equivalents** PARI/GP [`plotcursor`](#val-plotcursor).

### <a name="val-plotlines"></a>`plotlines`

```sml
val plotlines : canvas * int * real vector * real vector * bool -> canvas
```

`plotlines (cv, w, xs, ys, closeFlag)` draws a polyline or polygon through `(xs, ys)`.

**Equivalents** PARI/GP [`plotlines`](#val-plotlines).

### <a name="val-plotrline"></a>`plotrline`

```sml
val plotrline : canvas * int * real * real -> canvas
```

`plotrline (cv, w, dx, dy)` draws a line segment from cursor by `(dx, dy)`.

**Equivalents** PARI/GP [`plotrline`](#val-plotrline).

### <a name="val-plotpoints"></a>`plotpoints`

```sml
val plotpoints : canvas * int * real vector * real vector -> canvas
```

`plotpoints (cv, w, xs, ys)` plots point markers at `(xs, ys)`.

**Equivalents** PARI/GP [`plotpoints`](#val-plotpoints).

### <a name="val-plotrpoint"></a>`plotrpoint`

```sml
val plotrpoint : canvas * int * real * real -> canvas
```

`plotrpoint (cv, w, dx, dy)` plots a single point relative to cursor by `(dx, dy)`.

**Equivalents** PARI/GP [`plotrpoint`](#val-plotrpoint).

### <a name="val-plotbox"></a>`plotbox`

```sml
val plotbox : canvas * int * real * real * bool -> canvas
```

`plotbox (cv, w, x2, y2, fillFlag)` draws a rectangle from cursor to `(x2, y2)`.

**Equivalents** PARI/GP [`plotbox`](#val-plotbox).

### <a name="val-plotrbox"></a>`plotrbox`

```sml
val plotrbox : canvas * int * real * real * bool -> canvas
```

`plotrbox (cv, w, dx, dy, fillFlag)` draws a rectangle relative to cursor by `(dx, dy)`.

**Equivalents** PARI/GP [`plotrbox`](#val-plotrbox).

### <a name="val-plotarc"></a>`plotarc`

```sml
val plotarc : canvas * int * real * real * real * real * bool -> canvas
```

`plotarc (cv, w, rx, ry, startAngle, endAngle, fillFlag)` draws an elliptic arc around cursor.

**Equivalents** PARI/GP [`plotarc`](#val-plotarc).

### <a name="val-plotstring"></a>`plotstring`

```sml
val plotstring : canvas * int * string * int -> canvas
```

`plotstring (cv, w, text, flags)` draws string `text` at the cursor of rectwindow `w`.

**Equivalents** PARI/GP [`plotstring`](#val-plotstring).

### <a name="val-plotcolor"></a>`plotcolor`

```sml
val plotcolor : canvas * int * int -> canvas
```

`plotcolor (cv, w, colorIdx)` sets the active palette color of rectwindow `w`.

**Equivalents** PARI/GP [`plotcolor`](#val-plotcolor).

### <a name="val-plotlinetype"></a>`plotlinetype`

```sml
val plotlinetype : canvas * int * int -> canvas
```

`plotlinetype (cv, w, lineType)` sets the stroke style of rectwindow `w`.

**Equivalents** PARI/GP [`plotlinetype`](#val-plotlinetype).

### <a name="val-plotpointsize"></a>`plotpointsize`

```sml
val plotpointsize : canvas * int * real -> canvas
```

`plotpointsize (cv, w, size)` sets the marker radius scale of rectwindow `w`.

**Equivalents** PARI/GP [`plotpointsize`](#val-plotpointsize).

### <a name="val-plotpointtype"></a>`plotpointtype`

```sml
val plotpointtype : canvas * int * int -> canvas
```

`plotpointtype (cv, w, ptType)` sets the marker glyph shape of rectwindow `w`.

**Equivalents** PARI/GP [`plotpointtype`](#val-plotpointtype).

### <a name="val-plotclip"></a>`plotclip`

```sml
val plotclip : canvas * int -> canvas
```

`plotclip (cv, w)` clips all primitives of rectwindow `w` to its viewport.

**Equivalents** PARI/GP [`plotclip`](#val-plotclip).

### <a name="val-plotcopy"></a>`plotcopy`

```sml
val plotcopy : canvas * int * int * real * real * int -> canvas
```

`plotcopy (cv, srcW, dstW, dx, dy, flags)` copies primitives from `srcW` into `dstW` shifted by `(dx, dy)`.

**Equivalents** PARI/GP [`plotcopy`](#val-plotcopy).

### <a name="val-plotrecth"></a>`plotrecth`

```sml
val plotrecth : PariGen.ctx -> canvas * int * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> canvas * {xmin : real, xmax : real, ymin : real, ymax : real}
```

`plotrecth ctx (cv, w, f, a, b, flags, nPts)` draws function curve `f` into rectwindow `w`.

**Equivalents** PARI/GP [`plotrecth`](#val-plotrecth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plotrecth.xmin"></a>`xmin` | `real` |  |
| <a name="fld-plotrecth.xmax"></a>`xmax` | `real` |  |
| <a name="fld-plotrecth.ymin"></a>`ymin` | `real` |  |
| <a name="fld-plotrecth.ymax"></a>`ymax` | `real` |  |

### <a name="val-plotrecthraw"></a>`plotrecthraw`

```sml
val plotrecthraw : PariGen.ctx -> canvas * int * PariGen.gen * int -> canvas
```

`plotrecthraw ctx (cv, w, data, flags)` draws raw coordinate vectors into rectwindow `w`.

**Equivalents** PARI/GP [`plotrecthraw`](#val-plotrecthraw).

### <a name="val-plotdraw"></a>`plotdraw`

```sml
val plotdraw : canvas * (int * real * real) list * int -> Draw.scene
```

`plotdraw (cv, placements, flags)` composites rectwindows `[(w, xOff, yOff)]` into a single [`Draw.scene`](../../../draw/sig/DRAW.md#type-scene).

**Equivalents** PARI/GP [`plotdraw`](#val-plotdraw).

### <a name="val-plotexport"></a>`plotexport`

```sml
val plotexport : format * canvas * (int * real * real) list * int -> Word8Vector.vector
```

`plotexport (fmt, cv, placements, flags)` composites rectwindows and exports to SVG/PS/PNG/PDF bytes.

**Equivalents** PARI/GP [`plotexport`](#val-plotexport).

### <a name="val-psdraw"></a>`psdraw`

```sml
val psdraw : canvas * (int * real * real) list * int -> string
```

`psdraw (cv, placements, flags)` composites rectwindows into PostScript/EPS text.

**Equivalents** PARI/GP [`psdraw`](#val-psdraw).

---

<sub>Generated by runedoc from lib/compat/pari/plot/pari\_plot\_sig.sml; do not edit.</sub>
