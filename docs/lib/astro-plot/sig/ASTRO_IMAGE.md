# signature ASTRO_IMAGE

[Astronomical image rendering and plotting](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_IMAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/astro/plot/astro\_image\_sig.sml](../../../../lib/astro/plot/astro_image_sig.sml) |

## Synopsis

```sml
signature ASTRO_IMAGE
structure AstroImage :> ASTRO_IMAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroImage`](../str/AstroImage.md) | Scientific FITS-to-`Image.t` intensity intervals, non-linear astronomical stretches, colormap rendering, and Lupton et al. (2004) RGB composites. | [lib/astro/plot/astro\_image.sml](../../../../lib/astro/plot/astro_image.sml) |

Scientific FITS-to-[`Image.t`](../../image/sig/IMAGE.md#type-t) intensity intervals, non-linear astronomical
stretches, colormap rendering, and Lupton et al. (2004) RGB composites.

Supports [`ZScale`](#con-zscale), percentile, and min-max intervals alongside [`Asinh`](#con-asinh),
[`Log`](#con-log), [`Sqrt`](#con-sqrt), [`Squared`](#con-squared), [`Sinh`](#con-sinh), [`Power`](#con-power), and histogram-equalized
stretches.

## Contents

[Types](#types) &middot;
[Functions](#functions)

## Interface

<pre>
signature ASTRO_IMAGE =
sig
  datatype <a href="#type-interval">interval</a> =
      <a href="#con-minmax">MinMax</a>
    | <a href="#con-percentile">Percentile</a> of real
    | <a href="#con-asymmetricpercentile">AsymmetricPercentile</a> of {<a href="#fld-asymmetricpercentile.lowpct">lowPct</a> : real, <a href="#fld-asymmetricpercentile.highpct">highPct</a> : real}
    | <a href="#con-zscale">ZScale</a> of {<a href="#fld-zscale.contrast">contrast</a> : real, <a href="#fld-zscale.nsamples">nSamples</a> : int}
    | <a href="#con-manual">Manual</a> of {<a href="#fld-manual.vmin">vmin</a> : real, <a href="#fld-manual.vmax">vmax</a> : real}
  datatype <a href="#type-stretch">stretch</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-sqrt">Sqrt</a>
    | <a href="#con-squared">Squared</a>
    | <a href="#con-log">Log</a> of {<a href="#fld-log.a">a</a> : real}
    | <a href="#con-asinh">Asinh</a> of {<a href="#fld-asinh.a">a</a> : real}
    | <a href="#con-sinh">Sinh</a> of {<a href="#fld-sinh.a">a</a> : real}
    | <a href="#con-power">Power</a> of {<a href="#fld-power.exponent">exponent</a> : real}
    | <a href="#con-histeq">HistEq</a> of {<a href="#fld-histeq.bins">bins</a> : int}
  type <a href="#type-render_config">render_config</a> = {
    <a href="#fld-render_config.interval">interval</a> : interval,
    <a href="#fld-render_config.stretch">stretch</a> : stretch,
    <a href="#fld-render_config.palette">palette</a> : (real * Color.t) list,
    <a href="#fld-render_config.invertpalette">invertPalette</a> : bool,
    <a href="#fld-render_config.nancolor">nanColor</a> : Color.t,
    <a href="#fld-render_config.flipy">flipY</a> : bool
  }
  type <a href="#type-lupton_config">lupton_config</a> = {
    <a href="#fld-lupton_config.minimum">minimum</a> : real * real * real,
    <a href="#fld-lupton_config.stretch">stretch</a> : real,
    <a href="#fld-lupton_config.q">q</a> : real,
    <a href="#fld-lupton_config.flipy">flipY</a> : bool
  }
  val <a href="#val-defaultrenderconfig">defaultRenderConfig</a> : render_config
  val <a href="#val-grayscalepalette">grayscalePalette</a> : (real * Color.t) list
  val <a href="#val-computeinterval">computeInterval</a> : interval * FitsArray.t -&gt; {<a href="#fld-computeinterval.vmin">vmin</a> : real, <a href="#fld-computeinterval.vmax">vmax</a> : real}
  val <a href="#val-toimage">toImage</a> : render_config -&gt; FitsArray.t -&gt; Image.t
  val <a href="#val-luptonrgb">luptonRgb</a> : lupton_config -&gt; {
    <a href="#fld-luptonrgb.red">red</a> : FitsArray.t,
    <a href="#fld-luptonrgb.green">green</a> : FitsArray.t,
    <a href="#fld-luptonrgb.blue">blue</a> : FitsArray.t
  } -&gt; Image.t
end
</pre>

## Types

### <a name="type-interval"></a>`interval`

```sml
datatype interval =
    MinMax
  | Percentile of real
  | AsymmetricPercentile of {lowPct : real, highPct : real}
  | ZScale of {contrast : real, nSamples : int}
  | Manual of {vmin : real, vmax : real}
```

Intensity display interval `[vmin, vmax]` estimator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-minmax"></a>`MinMax` |  |  |
| <a name="con-percentile"></a>`Percentile` | `real` | Symmetric percentage of central pixels (e.g. `99.5`). |
| <a name="con-asymmetricpercentile"></a>`AsymmetricPercentile` | `{lowPct : real, highPct : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-asymmetricpercentile.lowpct"></a>`lowPct` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-asymmetricpercentile.highpct"></a>`highPct` | `real` |  |
| <a name="con-zscale"></a>`ZScale` | `{contrast : real, nSamples : int}` | Classic IRAF ZScale robust linear-fit interval (`contrast = 0.25`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zscale.contrast"></a>`contrast` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zscale.nsamples"></a>`nSamples` | `int` |  |
| <a name="con-manual"></a>`Manual` | `{vmin : real, vmax : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-manual.vmin"></a>`vmin` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-manual.vmax"></a>`vmax` | `real` |  |

### <a name="type-stretch"></a>`stretch`

```sml
datatype stretch =
    Linear
  | Sqrt
  | Squared
  | Log of {a : real}
  | Asinh of {a : real}
  | Sinh of {a : real}
  | Power of {exponent : real}
  | HistEq of {bins : int}
```

Non-linear intensity transfer function mapping normalized `[0, 1]` \-\> `[0, 1]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  |  |
| <a name="con-sqrt"></a>`Sqrt` |  |  |
| <a name="con-squared"></a>`Squared` |  |  |
| <a name="con-log"></a>`Log` | `{a : real}` | `log(a * x + 1) / log(a + 1)`, default `a = 1000.0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-log.a"></a>`a` | `real` |  |
| <a name="con-asinh"></a>`Asinh` | `{a : real}` | `asinh(x / a) / asinh(1 / a)`, default `a = 0.1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-asinh.a"></a>`a` | `real` |  |
| <a name="con-sinh"></a>`Sinh` | `{a : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sinh.a"></a>`a` | `real` |  |
| <a name="con-power"></a>`Power` | `{exponent : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-power.exponent"></a>`exponent` | `real` |  |
| <a name="con-histeq"></a>`HistEq` | `{bins : int}` | Histogram equalization over `bins` quantile buckets. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-histeq.bins"></a>`bins` | `int` |  |

### <a name="type-render_config"></a>`render_config`

```sml
type render_config = {
  interval : interval,
  stretch : stretch,
  palette : (real * Color.t) list,
  invertPalette : bool,
  nanColor : Color.t,
  flipY : bool
}
```

Configuration for single-band FITS 2D array -\> [`Image.t`](../../image/sig/IMAGE.md#type-t) rendering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-render_config.interval"></a>`interval` | `interval` |  |
| <a name="fld-render_config.stretch"></a>`stretch` | `stretch` |  |
| <a name="fld-render_config.palette"></a>`palette` | `(real * Color.t) list` | Stop list (e.g. `ColorPalette.viridis`, `ColorPalette.magma`, or grayscale). |
| <a name="fld-render_config.invertpalette"></a>`invertPalette` | `bool` |  |
| <a name="fld-render_config.nancolor"></a>`nanColor` | `Color.t` |  |
| <a name="fld-render_config.flipy"></a>`flipY` | `bool` | Flip FITS bottom-up row 0 to standard top-down raster image (`default: true`). |

### <a name="type-lupton_config"></a>`lupton_config`

```sml
type lupton_config = {
  minimum : real * real * real,
  stretch : real,
  q : real,
  flipY : bool
}
```

Configuration for Lupton et al. (2004) RGB 3-band color compositing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lupton_config.minimum"></a>`minimum` | `real * real * real` | Per-channel sky pedestal `(minR, minG, minB)`. |
| <a name="fld-lupton_config.stretch"></a>`stretch` | `real` | Linear scale [`stretch`](#type-stretch) (default `5.0`). |
| <a name="fld-lupton_config.q"></a>`q` | `real` | Asinh softening parameter `Q` (default `8.0`). |
| <a name="fld-lupton_config.flipy"></a>`flipY` | `bool` |  |

## Functions

### <a name="val-defaultrenderconfig"></a>`defaultRenderConfig`

```sml
val defaultRenderConfig : render_config
```

Default grayscale/asinh/ZScale rendering config using [`ColorPalette.magma`](../../color/sig/COLOR_PALETTE.md#val-magma).

### <a name="val-grayscalepalette"></a>`grayscalePalette`

```sml
val grayscalePalette : (real * Color.t) list
```

Simple linear `[black -> white]` grayscale colormap stops.

### <a name="val-computeinterval"></a>`computeInterval`

```sml
val computeInterval : interval * FitsArray.t -> {vmin : real, vmax : real}
```

`computeInterval (iv, arr)` computes intensity bounds `{vmin, vmax}` for 2D [`FitsArray.t`](../../astro-io/sig/FITS_ARRAY.md#type-t) `arr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-computeinterval.vmin"></a>`vmin` | `real` |  |
| <a name="fld-computeinterval.vmax"></a>`vmax` | `real` |  |

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : render_config -> FitsArray.t -> Image.t
```

`toImage cfg arr` renders a 2D [`FitsArray.t`](../../astro-io/sig/FITS_ARRAY.md#type-t) into an `Rgb8` [`Image.t`](../../image/sig/IMAGE.md#type-t) applying `#interval cfg`, `#stretch cfg`, and `#palette cfg`.

### <a name="val-luptonrgb"></a>`luptonRgb`

```sml
val luptonRgb : lupton_config -> {
  red : FitsArray.t,
  green : FitsArray.t,
  blue : FitsArray.t
} -> Image.t
```

`luptonRgb cfg {red, green, blue}` combines three co-aligned 2D FITS arrays into a hue-preserving Lupton (2004) `Rgb8` [`Image.t`](../../image/sig/IMAGE.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-luptonrgb.red"></a>`red` | `FitsArray.t` |  |
| <a name="fld-luptonrgb.green"></a>`green` | `FitsArray.t` |  |
| <a name="fld-luptonrgb.blue"></a>`blue` | `FitsArray.t` |  |

---

<sub>Generated by runedoc from lib/astro/plot/astro\_image\_sig.sml; do not edit.</sub>
