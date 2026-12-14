# signature IMAGE_CONVERT

[Raster Images](../README.md) &rsaquo; Graphics &rsaquo; **IMAGE_CONVERT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/image/image\_convert\_sig.sml](../../../../lib/image/image_convert_sig.sml) |

## Synopsis

```sml
signature IMAGE_CONVERT
structure ImageConvert :> IMAGE_CONVERT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ImageConvert`](../str/ImageConvert.md) |  | [lib/image/image\_convert.sml](../../../../lib/image/image_convert.sml) |

Color-space, alpha-mode, bit-depth, and palette conversions over [`Image.t`](../sig/IMAGE.md#type-t),
plus [`Color.t`](../../color/sig/COLOR.md#type-t) extraction and PSNR / max-channel-difference image metrics.

Provides precomputed LUT fast paths for common 8-bit, 16-bit, and
`SRgb`/`LinearSRgb` conversions, a full CIE XYZ D50 and [`Icc`](../../icc/str/Icc.md) color hub
covering wide-gamut RGB, HDR `Rec2100Pq`/`Rec2100Hlg`, `YCbCr`,
`DeviceCmyk`, `CieLabD50`, `Oklab`, and ICC v2.4/v4.4 profiles, ordered
Bayer 4x4 and Floyd-Steinberg dithering, and Heckbert median-cut `Indexed8`
quantization.

## Contents

[Types](#types) &middot;
[Image format, color-space, alpha, and palette conversion](#image-format-color-space-alpha-and-palette-conversion) &middot;
[Interoperability with lib/color and quality metrics](#interoperability-with-libcolor-and-quality-metrics)

## Interface

<pre>
signature IMAGE_CONVERT =
sig
  datatype <a href="#type-dither">dither</a> =
      <a href="#con-roundnearest">RoundNearest</a>
    | <a href="#con-orderedbayer4x4">OrderedBayer4x4</a>
    | <a href="#con-floydsteinberg">FloydSteinberg</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.layout">layout</a> : Image.pixel_layout,
    <a href="#fld-options.colorspace">colorSpace</a> : Image.color_space,
    <a href="#fld-options.alpha">alpha</a> : Image.alpha_mode,
    <a href="#fld-options.intent">intent</a> : Icc.rendering_intent,
    <a href="#fld-options.dither">dither</a> : dither
  }
  val <a href="#val-convert">convert</a> : {<a href="#fld-convert.layout">layout</a> : Image.pixel_layout, <a href="#fld-convert.colorspace">colorSpace</a> : Image.color_space} -&gt; Image.t -&gt; Image.t
  val <a href="#val-convertwith">convertWith</a> : options -&gt; Image.t -&gt; Image.t
  val <a href="#val-convertalpha">convertAlpha</a> : Image.alpha_mode -&gt; Image.t -&gt; Image.t
  val <a href="#val-quantizetoindexed8">quantizeToIndexed8</a> : {<a href="#fld-quantizetoindexed8.maxcolors">maxColors</a> : int, <a href="#fld-quantizetoindexed8.dither">dither</a> : dither} -&gt; Image.t -&gt; Image.t
  val <a href="#val-tocolor">toColor</a> : Image.t * int * int -&gt; Color.t
  val <a href="#val-psnr">psnr</a> : Image.t * Image.t -&gt; real
  val <a href="#val-maxchanneldiff">maxChannelDiff</a> : Image.t * Image.t -&gt; int
end
</pre>

## Types

### <a name="type-dither"></a>`dither`

```sml
datatype dither =
    RoundNearest
  | OrderedBayer4x4
  | FloydSteinberg
```

Quantization and dithering strategy used when narrowing channel precision or mapping palettes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-roundnearest"></a>`RoundNearest` |  | Deterministic nearest-level rounding with zero spatial error diffusion. |
| <a name="con-orderedbayer4x4"></a>`OrderedBayer4x4` |  | Normalized 4x4 Bayer ordered threshold matrix dithering. |
| <a name="con-floydsteinberg"></a>`FloydSteinberg` |  | Floyd-Steinberg `[7/16, 3/16, 5/16, 1/16]` error diffusion dithering. |

### <a name="type-options"></a>`options`

```sml
type options = {
  layout : Image.pixel_layout,
  colorSpace : Image.color_space,
  alpha : Image.alpha_mode,
  intent : Icc.rendering_intent,
  dither : dither
}
```

Complete target specification for [`convertWith`](#val-convertwith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.layout"></a>`layout` | `Image.pixel_layout` | Destination packed pixel layout. |
| <a name="fld-options.colorspace"></a>`colorSpace` | `Image.color_space` | Destination colorimetric space (must be compatible with `layout`). |
| <a name="fld-options.alpha"></a>`alpha` | `Image.alpha_mode` | Destination alpha association mode. |
| <a name="fld-options.intent"></a>`intent` | `Icc.rendering_intent` | Rendering intent used for `IccProfile` transforms. |
| <a name="fld-options.dither"></a>`dither` | `dither` | Quantization / dithering strategy. |

## Image format, color-space, alpha, and palette conversion

### <a name="val-convert"></a>`convert`

```sml
val convert : {layout : Image.pixel_layout, colorSpace : Image.color_space} -> Image.t -> Image.t
```

`convert {layout, colorSpace} img` converts `img` to `layout` and `colorSpace` using default options.

Preserves `alphaMode img` when `layout` supports alpha (otherwise flattens to [`Image.Opaque`](../sig/IMAGE.md#con-opaque)), uses [`RoundNearest`](#con-roundnearest), and selects the rendering intent from any involved `IccProfile` (defaulting to [`Icc.RelativeColorimetric`](../../icc/sig/ICC.md#con-relativecolorimetric)).

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) if `layout` and `colorSpace` are incompatible or `Indexed8` has an invalid palette.

**Raises** [`Icc.IccError`](../../icc/sig/ICC.md#exn-iccerror) if an ICC profile transform cannot be constructed.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w0]} val out = convert {layout = Image.Bgra8, colorSpace = Image.SRgb} img in Image.getRgba8 (out, 0, 0) = (0w255, 0w0, 0w0, 0w255) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convert.layout"></a>`layout` | `Image.pixel_layout` |  |
| <a name="fld-convert.colorspace"></a>`colorSpace` | `Image.color_space` |  |

### <a name="val-convertwith"></a>`convertWith`

```sml
val convertWith : options -> Image.t -> Image.t
```

`convertWith {layout, colorSpace, alpha, intent, dither} img` converts `img` with full control over layout, color space, alpha mode, ICC intent, and dithering.

Pre-compiles any [`Icc.transform`](../../icc/sig/ICC.md#type-transform) or chromaticity matrix once per image rather than per pixel, unpremultiplies before cross-space transforms, and uses fast integer/LUT loops for common 8/16-bit and `SRgb`/`LinearSRgb` paths.

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) if the target descriptor is invalid.

**Raises** [`Icc.IccError`](../../icc/sig/ICC.md#exn-iccerror) if an ICC profile transform cannot be constructed.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w128, 0w128, 0w128]} val lin = convertWith {layout = Image.Rgb16, colorSpace = Image.LinearSRgb, alpha = Image.Opaque, intent = Icc.RelativeColorimetric, dither = RoundNearest} img val back = convertWith {layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, intent = Icc.RelativeColorimetric, dither = RoundNearest} lin in maxChannelDiff (img, back) <= 1 end`

### <a name="val-convertalpha"></a>`convertAlpha`

```sml
val convertAlpha : Image.alpha_mode -> Image.t -> Image.t
```

`convertAlpha mode img` converts the alpha association mode of `img` while keeping its layout and color space.

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) (`IncompatibleAlphaMode`) if `mode` is not supported by `Image.layout img`.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w200, 0w100, 0w50, 0w128]} val pm = convertAlpha Image.Premultiplied img in Image.alphaMode pm = Image.Premultiplied andalso #1 (Image.getRgba8 (pm, 0, 0)) = 0w100 end`

### <a name="val-quantizetoindexed8"></a>`quantizeToIndexed8`

```sml
val quantizeToIndexed8 : {maxColors : int, dither : dither} -> Image.t -> Image.t
```

`quantizeToIndexed8 {maxColors, dither} img` quantizes `img` into an [`Image.Indexed8`](../sig/IMAGE.md#con-indexed8) image with at most `maxColors` (`1..256`) palette entries.

Uses exact palettes when the image already has at most `maxColors` distinct colors, otherwise runs Heckbert median-cut box splitting (preserving a transparent entry if any pixel has alpha `< 128`) and maps pixels with `dither`.

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) (`InvalidPalette`) if `maxColors < 1` or `maxColors > 256`.

**Example** `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w0, 0w0, 0w0, 0w255]} val q = quantizeToIndexed8 {maxColors = 4, dither = RoundNearest} img in maxChannelDiff (img, q) = 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantizetoindexed8.maxcolors"></a>`maxColors` | `int` |  |
| <a name="fld-quantizetoindexed8.dither"></a>`dither` | `dither` |  |

## Interoperability with lib/color and quality metrics

### <a name="val-tocolor"></a>`toColor`

```sml
val toColor : Image.t * int * int -> Color.t
```

`toColor (img, x, y)` converts pixel `(x, y)` of `img` from any color space and alpha mode into an unassociated [`Color.t`](../../color/sig/COLOR.md#type-t) (extended sRGB with alpha).

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) (`OutOfBounds`) if `(x, y)` lies outside `img`.

**Raises** [`Icc.IccError`](../../icc/sig/ICC.md#exn-iccerror) if `img` uses an ICC profile that cannot convert to PCS XYZ.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w128]} in Color.toHex (toColor (img, 0, 0)) = "#ff0080" end`

### <a name="val-psnr"></a>`psnr`

```sml
val psnr : Image.t * Image.t -> real
```

`psnr (img1, img2)` computes the Peak Signal-to-Noise Ratio in decibels between two same-sized images, returning [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) when identical.

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) (`InvalidDimensions`) if `img1` and `img2` have different dimensions.

**Example** `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in not (Real.isFinite (psnr (img, img))) andalso psnr (img, img) > 0.0 end`

### <a name="val-maxchanneldiff"></a>`maxChannelDiff`

```sml
val maxChannelDiff : Image.t * Image.t -> int
```

`maxChannelDiff (img1, img2)` computes the maximum absolute 8-bit channel difference (`0..255`) across all pixels of two same-sized images.

**Raises** [`Image.ImageError`](../sig/IMAGE.md#exn-imageerror) (`InvalidDimensions`) if `img1` and `img2` have different dimensions.

**Example** `let val a = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} val b = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w25, 0w28]} in maxChannelDiff (a, b) = 5 end`

---

<sub>Generated by runedoc from lib/image/image\_convert\_sig.sml; do not edit.</sub>
