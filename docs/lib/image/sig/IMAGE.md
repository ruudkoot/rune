# signature IMAGE

[Raster Images](../README.md) &rsaquo; Graphics &rsaquo; **IMAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 65 of 65 entries documented |
| Tests | not listed |
| Source | [lib/image/image\_sig.sml](../../../../lib/image/image_sig.sml) |

## Synopsis

```sml
signature IMAGE
structure Image :> IMAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Image`](../str/Image.md) |  | [lib/image/image.sml](../../../../lib/image/image.sml) |

Immutable strided unboxed raster images, scoped mutable pixel buffers,
orthogonal color-space and alpha-mode descriptors, and lossless discrete
pixel-grid operations.

Each [`Image.t`](#type-t) stores pixels in a contiguous unboxed [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector)
with explicit byte `offset` and row [`pitch`](#val-pitch), enabling O(1) zero-copy
[`subimage`](#val-subimage) views and pitched row blitting. Multi-byte integer layouts
([`Gray16`](#con-gray16), [`GrayAlpha16`](#con-grayalpha16), [`Rgb16`](#con-rgb16), [`Rgba16`](#con-rgba16), [`Cmyk16`](#con-cmyk16)) and floating-point
layouts ([`Float32x4`](#con-float32x4), [`Float64x4`](#con-float64x4)) are stored in little-endian byte order.

## Contents

[Types](#types) &middot;
[Geometry, layout, and metadata queries](#geometry-layout-and-metadata-queries) &middot;
[Raw strided and compact byte access](#raw-strided-and-compact-byte-access) &middot;
[Pixel access and pure functional pixel traversal](#pixel-access-and-pure-functional-pixel-traversal) &middot;
[Pure discrete lattice operations](#pure-discrete-lattice-operations) &middot;
[Scoped mutable pixel buffer](#scoped-mutable-pixel-buffer)

## Interface

<pre>
signature IMAGE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-pixel_layout">pixel_layout</a> =
      <a href="#con-gray8">Gray8</a>
    | <a href="#con-grayalpha8">GrayAlpha8</a>
    | <a href="#con-rgb8">Rgb8</a>
    | <a href="#con-rgba8">Rgba8</a>
    | <a href="#con-bgra8">Bgra8</a>
    | <a href="#con-cmyk8">Cmyk8</a>
    | <a href="#con-indexed8">Indexed8</a> of Word8Vector.vector
    | <a href="#con-gray16">Gray16</a>
    | <a href="#con-grayalpha16">GrayAlpha16</a>
    | <a href="#con-rgb16">Rgb16</a>
    | <a href="#con-rgba16">Rgba16</a>
    | <a href="#con-cmyk16">Cmyk16</a>
    | <a href="#con-float32x4">Float32x4</a>
    | <a href="#con-float64x4">Float64x4</a>
  datatype <a href="#type-alpha_mode">alpha_mode</a> =
      <a href="#con-opaque">Opaque</a>
    | <a href="#con-unassociated">Unassociated</a>
    | <a href="#con-premultiplied">Premultiplied</a>
  datatype <a href="#type-orientation">orientation</a> =
      <a href="#con-topleft">TopLeft</a>
    | <a href="#con-topright">TopRight</a>
    | <a href="#con-bottomright">BottomRight</a>
    | <a href="#con-bottomleft">BottomLeft</a>
    | <a href="#con-lefttop">LeftTop</a>
    | <a href="#con-righttop">RightTop</a>
    | <a href="#con-rightbottom">RightBottom</a>
    | <a href="#con-leftbottom">LeftBottom</a>
  type <a href="#type-chromaticities">chromaticities</a> = {
    <a href="#fld-chromaticities.wx">wx</a> : real,
    <a href="#fld-chromaticities.wy">wy</a> : real,
    <a href="#fld-chromaticities.rx">rx</a> : real,
    <a href="#fld-chromaticities.ry">ry</a> : real,
    <a href="#fld-chromaticities.gx">gx</a> : real,
    <a href="#fld-chromaticities.gy">gy</a> : real,
    <a href="#fld-chromaticities.bx">bx</a> : real,
    <a href="#fld-chromaticities.by">by</a> : real
  }
  datatype <a href="#type-color_space">color_space</a> =
      <a href="#con-sgray">SGray</a>
    | <a href="#con-lineargray">LinearGray</a>
    | <a href="#con-graygamma">GrayGamma</a> of real
    | <a href="#con-srgb">SRgb</a>
    | <a href="#con-linearsrgb">LinearSRgb</a>
    | <a href="#con-displayp3">DisplayP3</a>
    | <a href="#con-lineardisplayp3">LinearDisplayP3</a>
    | <a href="#con-adobergb1998">AdobeRgb1998</a>
    | <a href="#con-prophotorgb">ProPhotoRgb</a>
    | <a href="#con-rec709">Rec709</a>
    | <a href="#con-rec2020">Rec2020</a>
    | <a href="#con-rec2100pq">Rec2100Pq</a>
    | <a href="#con-rec2100hlg">Rec2100Hlg</a>
    | <a href="#con-customrgbchromaticities">CustomRgbChromaticities</a> of {<a href="#fld-customrgbchromaticities.chromaticities">chromaticities</a> : chromaticities, <a href="#fld-customrgbchromaticities.gamma">gamma</a> : real}
    | <a href="#con-ycbcrbt601full">YCbCrBt601Full</a>
    | <a href="#con-ycbcrbt601limited">YCbCrBt601Limited</a>
    | <a href="#con-ycbcrbt709full">YCbCrBt709Full</a>
    | <a href="#con-ycbcrbt2020full">YCbCrBt2020Full</a>
    | <a href="#con-devicecmyk">DeviceCmyk</a>
    | <a href="#con-ciexyzd65">CieXyzD65</a>
    | <a href="#con-ciexyzd50">CieXyzD50</a>
    | <a href="#con-cielabd50">CieLabD50</a>
    | <a href="#con-oklab">Oklab</a>
    | <a href="#con-iccprofile">IccProfile</a> of {<a href="#fld-iccprofile.profile">profile</a> : Icc.profile, <a href="#fld-iccprofile.intent">intent</a> : Icc.rendering_intent}
  type <a href="#type-rect">rect</a> = {
    <a href="#fld-rect.x">x</a> : int,
    <a href="#fld-rect.y">y</a> : int,
    <a href="#fld-rect.width">width</a> : int,
    <a href="#fld-rect.height">height</a> : int
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invaliddimensions">InvalidDimensions</a>
    | <a href="#con-invalidstride">InvalidStride</a>
    | <a href="#con-invalidbuffersize">InvalidBufferSize</a>
    | <a href="#con-invalidpalette">InvalidPalette</a>
    | <a href="#con-incompatiblecolorspace">IncompatibleColorSpace</a>
    | <a href="#con-incompatiblealphamode">IncompatibleAlphaMode</a>
    | <a href="#con-outofbounds">OutOfBounds</a>
  exception <a href="#exn-imageerror">ImageError</a> of {<a href="#fld-imageerror.code">code</a> : error_code, <a href="#fld-imageerror.message">message</a> : string}
  val <a href="#val-width">width</a> : t -&gt; int
  val <a href="#val-height">height</a> : t -&gt; int
  val <a href="#val-layout">layout</a> : t -&gt; pixel_layout
  val <a href="#val-colorspace">colorSpace</a> : t -&gt; color_space
  val <a href="#val-alphamode">alphaMode</a> : t -&gt; alpha_mode
  val <a href="#val-pitch">pitch</a> : t -&gt; int
  val <a href="#val-bytesperpixel">bytesPerPixel</a> : pixel_layout -&gt; int
  val <a href="#val-channelcount">channelCount</a> : pixel_layout -&gt; int
  val <a href="#val-hasalpha">hasAlpha</a> : pixel_layout -&gt; bool
  val <a href="#val-iscompact">isCompact</a> : t -&gt; bool
  val <a href="#val-iscompatiblecolorspace">isCompatibleColorSpace</a> : pixel_layout * color_space -&gt; bool
  val <a href="#val-frombytes">fromBytes</a> : {
    <a href="#fld-frombytes.width">width</a> : int, <a href="#fld-frombytes.height">height</a> : int, <a href="#fld-frombytes.layout">layout</a> : pixel_layout,
    <a href="#fld-frombytes.colorspace">colorSpace</a> : color_space, <a href="#fld-frombytes.alpha">alpha</a> : alpha_mode,
    <a href="#fld-frombytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-fromstridedbytes">fromStridedBytes</a> : {
    <a href="#fld-fromstridedbytes.width">width</a> : int, <a href="#fld-fromstridedbytes.height">height</a> : int, <a href="#fld-fromstridedbytes.offset">offset</a> : int, <a href="#fld-fromstridedbytes.pitch">pitch</a> : int,
    <a href="#fld-fromstridedbytes.layout">layout</a> : pixel_layout, <a href="#fld-fromstridedbytes.colorspace">colorSpace</a> : color_space, <a href="#fld-fromstridedbytes.alpha">alpha</a> : alpha_mode,
    <a href="#fld-fromstridedbytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-rawbytes">rawBytes</a> : t -&gt; {<a href="#fld-rawbytes.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-rawbytes.offset">offset</a> : int, <a href="#fld-rawbytes.pitch">pitch</a> : int}
  val <a href="#val-tocompactbytes">toCompactBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-rowslice">rowSlice</a> : t * int -&gt; Word8VectorSlice.slice
  val <a href="#val-copytostrided">copyToStrided</a> : t -&gt; {<a href="#fld-copytostrided.bytes">bytes</a> : Word8Array.array, <a href="#fld-copytostrided.offset">offset</a> : int, <a href="#fld-copytostrided.pitch">pitch</a> : int} -&gt; unit
  val <a href="#val-retagcolorspace">retagColorSpace</a> : color_space -&gt; t -&gt; t
  val <a href="#val-getrgba8">getRgba8</a> : t * int * int -&gt; Word8.word * Word8.word * Word8.word * Word8.word
  val <a href="#val-getchannelsf64">getChannelsF64</a> : t * int * int -&gt; real * real * real * real
  val <a href="#val-tabulate">tabulate</a> : {
    <a href="#fld-tabulate.width">width</a> : int, <a href="#fld-tabulate.height">height</a> : int, <a href="#fld-tabulate.layout">layout</a> : pixel_layout,
    <a href="#fld-tabulate.colorspace">colorSpace</a> : color_space, <a href="#fld-tabulate.alpha">alpha</a> : alpha_mode
  } -&gt; (int * int -&gt; real * real * real * real) -&gt; t
  val <a href="#val-mappixels">mapPixels</a> : (real * real * real * real -&gt; real * real * real * real) -&gt; t -&gt; t
  val <a href="#val-foldpixels">foldPixels</a> : (int * int * (real * real * real * real) * 'a -&gt; 'a) -&gt; 'a -&gt; t -&gt; 'a
  val <a href="#val-subimage">subimage</a> : t * rect -&gt; t
  val <a href="#val-crop">crop</a> : t * rect -&gt; t
  val <a href="#val-fliphorizontal">flipHorizontal</a> : t -&gt; t
  val <a href="#val-flipvertical">flipVertical</a> : t -&gt; t
  val <a href="#val-transpose">transpose</a> : t -&gt; t
  val <a href="#val-rotate90">rotate90</a> : t -&gt; t
  val <a href="#val-rotate180">rotate180</a> : t -&gt; t
  val <a href="#val-rotate270">rotate270</a> : t -&gt; t
  val <a href="#val-orientationfromexif">orientationFromExif</a> : int -&gt; orientation option
  val <a href="#val-orientationtoexif">orientationToExif</a> : orientation -&gt; int
  val <a href="#val-applyorientation">applyOrientation</a> : orientation * t -&gt; t
  val <a href="#val-extractchannel">extractChannel</a> : t * int -&gt; t
  val <a href="#val-withalpha">withAlpha</a> : t * t -&gt; t
  val <a href="#val-stripalpha">stripAlpha</a> : t -&gt; t
  structure <a href="#str-buffer">Buffer</a> :
  sig
    type <a href="#type-buffer.buffer">buffer</a>
    val <a href="#val-buffer.create">create</a> : {
      <a href="#fld-buffer.create.width">width</a> : int, <a href="#fld-buffer.create.height">height</a> : int, <a href="#fld-buffer.create.layout">layout</a> : pixel_layout,
      <a href="#fld-buffer.create.colorspace">colorSpace</a> : color_space, <a href="#fld-buffer.create.alpha">alpha</a> : alpha_mode
    } -&gt; buffer
    val <a href="#val-buffer.fromimage">fromImage</a> : t -&gt; buffer
    val <a href="#val-buffer.withbuffer">withBuffer</a> : {
      <a href="#fld-buffer.withbuffer.width">width</a> : int, <a href="#fld-buffer.withbuffer.height">height</a> : int, <a href="#fld-buffer.withbuffer.layout">layout</a> : pixel_layout,
      <a href="#fld-buffer.withbuffer.colorspace">colorSpace</a> : color_space, <a href="#fld-buffer.withbuffer.alpha">alpha</a> : alpha_mode
    } -&gt; (buffer -&gt; unit) -&gt; t
    val <a href="#val-buffer.snapshot">snapshot</a> : buffer -&gt; t
    val <a href="#val-buffer.width">width</a> : buffer -&gt; int
    val <a href="#val-buffer.height">height</a> : buffer -&gt; int
    val <a href="#val-buffer.pitch">pitch</a> : buffer -&gt; int
    val <a href="#val-buffer.layout">layout</a> : buffer -&gt; pixel_layout
    val <a href="#val-buffer.colorspace">colorSpace</a> : buffer -&gt; color_space
    val <a href="#val-buffer.alphamode">alphaMode</a> : buffer -&gt; alpha_mode
    val <a href="#val-buffer.rawarray">rawArray</a> : buffer -&gt; {<a href="#fld-buffer.rawarray.bytes">bytes</a> : Word8Array.array, <a href="#fld-buffer.rawarray.offset">offset</a> : int, <a href="#fld-buffer.rawarray.pitch">pitch</a> : int}
    val <a href="#val-buffer.getrgba8">getRgba8</a> : buffer * int * int -&gt; Word8.word * Word8.word * Word8.word * Word8.word
    val <a href="#val-buffer.setrgba8">setRgba8</a> : buffer * int * int * (Word8.word * Word8.word * Word8.word * Word8.word) -&gt; unit
    val <a href="#val-buffer.getchannelsf64">getChannelsF64</a> : buffer * int * int -&gt; real * real * real * real
    val <a href="#val-buffer.setchannelsf64">setChannelsF64</a> : buffer * int * int * (real * real * real * real) -&gt; unit
    val <a href="#val-buffer.fill">fill</a> : buffer * (real * real * real * real) -&gt; unit
    val <a href="#val-buffer.copyrowfrom">copyRowFrom</a> : buffer * int * Word8VectorSlice.slice -&gt; unit
  end
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable, validated raster image backed by a strided byte vector.

### <a name="type-pixel_layout"></a>`pixel_layout`

```sml
datatype pixel_layout =
    Gray8
  | GrayAlpha8
  | Rgb8
  | Rgba8
  | Bgra8
  | Cmyk8
  | Indexed8 of Word8Vector.vector
  | Gray16
  | GrayAlpha16
  | Rgb16
  | Rgba16
  | Cmyk16
  | Float32x4
  | Float64x4
```

Packed per-pixel byte storage layouts over contiguous byte buffers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gray8"></a>`Gray8` |  | 1-byte unsigned 8-bit grayscale. |
| <a name="con-grayalpha8"></a>`GrayAlpha8` |  | 2-byte 8-bit grayscale and alpha `(G, A)`. |
| <a name="con-rgb8"></a>`Rgb8` |  | 3-byte 8-bit RGB `(R, G, B)`. |
| <a name="con-rgba8"></a>`Rgba8` |  | 4-byte 8-bit RGBA `(R, G, B, A)`. |
| <a name="con-bgra8"></a>`Bgra8` |  | 4-byte 8-bit BGRA `(B, G, R, A)` in memory; logical access returns `(R, G, B, A)`. |
| <a name="con-cmyk8"></a>`Cmyk8` |  | 4-byte 8-bit subtractive CMYK `(C, M, Y, K)`. |
| <a name="con-indexed8"></a>`Indexed8` | `Word8Vector.vector` | 1-byte palette index referencing an RGBA8 palette of 1..256 entries (`4..1024` bytes). |
| <a name="con-gray16"></a>`Gray16` |  | 2-byte little-endian unsigned 16-bit grayscale. |
| <a name="con-grayalpha16"></a>`GrayAlpha16` |  | 4-byte little-endian 16-bit grayscale and alpha `(G, A)`. |
| <a name="con-rgb16"></a>`Rgb16` |  | 6-byte little-endian 16-bit RGB `(R, G, B)`. |
| <a name="con-rgba16"></a>`Rgba16` |  | 8-byte little-endian 16-bit RGBA `(R, G, B, A)`. |
| <a name="con-cmyk16"></a>`Cmyk16` |  | 8-byte little-endian 16-bit CMYK `(C, M, Y, K)`. |
| <a name="con-float32x4"></a>`Float32x4` |  | 16-byte little-endian IEEE-754 binary32 4-channel tuple. |
| <a name="con-float64x4"></a>`Float64x4` |  | 32-byte little-endian IEEE-754 binary64 4-channel tuple. |

### <a name="type-alpha_mode"></a>`alpha_mode`

```sml
datatype alpha_mode =
    Opaque
  | Unassociated
  | Premultiplied
```

Interpretation of the alpha channel relative to color channels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-opaque"></a>`Opaque` |  | All pixels are fully opaque; alpha channel, if present, is ignored. |
| <a name="con-unassociated"></a>`Unassociated` |  | Straight alpha stored independently of the color channels. |
| <a name="con-premultiplied"></a>`Premultiplied` |  | Color channels are pre-multiplied by the alpha channel. |

### <a name="type-orientation"></a>`orientation`

```sml
datatype orientation =
    TopLeft
  | TopRight
  | BottomRight
  | BottomLeft
  | LeftTop
  | RightTop
  | RightBottom
  | LeftBottom
```

The eight discrete dihedral D4 orientations corresponding to Exif tags 1..8.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-topleft"></a>`TopLeft` |  | Exif 1: identity orientation. |
| <a name="con-topright"></a>`TopRight` |  | Exif 2: horizontally mirrored ([`flipHorizontal`](#val-fliphorizontal)). |
| <a name="con-bottomright"></a>`BottomRight` |  | Exif 3: rotated 180 degrees ([`rotate180`](#val-rotate180)). |
| <a name="con-bottomleft"></a>`BottomLeft` |  | Exif 4: vertically mirrored ([`flipVertical`](#val-flipvertical)). |
| <a name="con-lefttop"></a>`LeftTop` |  | Exif 5: transposed across the main diagonal ([`transpose`](#val-transpose)). |
| <a name="con-righttop"></a>`RightTop` |  | Exif 6: rotated 90 degrees clockwise ([`rotate90`](#val-rotate90)). |
| <a name="con-rightbottom"></a>`RightBottom` |  | Exif 7: anti-transposed across the anti-diagonal. |
| <a name="con-leftbottom"></a>`LeftBottom` |  | Exif 8: rotated 90 degrees counter-clockwise ([`rotate270`](#val-rotate270)). |

### <a name="type-chromaticities"></a>`chromaticities`

```sml
type chromaticities = {
  wx : real,
  wy : real,
  rx : real,
  ry : real,
  gx : real,
  gy : real,
  bx : real,
  by : real
}
```

CIE 1931 xy chromaticity coordinates of an RGB color space white point and primaries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chromaticities.wx"></a>`wx` | `real` | White point x chromaticity. |
| <a name="fld-chromaticities.wy"></a>`wy` | `real` | White point y chromaticity (`> 0`). |
| <a name="fld-chromaticities.rx"></a>`rx` | `real` | Red primary x chromaticity. |
| <a name="fld-chromaticities.ry"></a>`ry` | `real` | Red primary y chromaticity (`> 0`). |
| <a name="fld-chromaticities.gx"></a>`gx` | `real` | Green primary x chromaticity. |
| <a name="fld-chromaticities.gy"></a>`gy` | `real` | Green primary y chromaticity (`> 0`). |
| <a name="fld-chromaticities.bx"></a>`bx` | `real` | Blue primary x chromaticity. |
| <a name="fld-chromaticities.by"></a>`by` | `real` | Blue primary y chromaticity (`> 0`). |

### <a name="type-color_space"></a>`color_space`

```sml
datatype color_space =
    SGray
  | LinearGray
  | GrayGamma of real
  | SRgb
  | LinearSRgb
  | DisplayP3
  | LinearDisplayP3
  | AdobeRgb1998
  | ProPhotoRgb
  | Rec709
  | Rec2020
  | Rec2100Pq
  | Rec2100Hlg
  | CustomRgbChromaticities of {chromaticities : chromaticities, gamma : real}
  | YCbCrBt601Full
  | YCbCrBt601Limited
  | YCbCrBt709Full
  | YCbCrBt2020Full
  | DeviceCmyk
  | CieXyzD65
  | CieXyzD50
  | CieLabD50
  | Oklab
  | IccProfile of {profile : Icc.profile, intent : Icc.rendering_intent}
```

Colorimetric interpretation of channel samples, orthogonal to [`pixel_layout`](#type-pixel_layout).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sgray"></a>`SGray` |  | Grayscale with IEC 61966-2-1 sRGB transfer curve. |
| <a name="con-lineargray"></a>`LinearGray` |  | Linear-light grayscale. |
| <a name="con-graygamma"></a>`GrayGamma` | `real` | Power-law grayscale with positive finite exponent `gamma`. |
| <a name="con-srgb"></a>`SRgb` |  | IEC 61966-2-1 sRGB (D65). |
| <a name="con-linearsrgb"></a>`LinearSRgb` |  | Linear-light sRGB primaries (D65). |
| <a name="con-displayp3"></a>`DisplayP3` |  | Display P3 wide-gamut primaries (D65) with sRGB transfer curve. |
| <a name="con-lineardisplayp3"></a>`LinearDisplayP3` |  | Linear-light Display P3 primaries (D65). |
| <a name="con-adobergb1998"></a>`AdobeRgb1998` |  | Adobe RGB (1998) primaries (D65) with gamma `563/256`. |
| <a name="con-prophotorgb"></a>`ProPhotoRgb` |  | ROMM / ProPhoto RGB primaries (D50) with gamma `1.8` and slope `16`. |
| <a name="con-rec709"></a>`Rec709` |  | ITU-R BT.709 primaries (D65) and transfer function. |
| <a name="con-rec2020"></a>`Rec2020` |  | ITU-R BT.2020 wide-gamut primaries (D65) and transfer function. |
| <a name="con-rec2100pq"></a>`Rec2100Pq` |  | ITU-R BT.2100 HDR with SMPTE ST 2084 PQ transfer (`203 cd/m^2 = 1.0`). |
| <a name="con-rec2100hlg"></a>`Rec2100Hlg` |  | ITU-R BT.2100 HDR with ARIB STD-B67 HLG transfer. |
| <a name="con-customrgbchromaticities"></a>`CustomRgbChromaticities` | `{chromaticities : chromaticities, gamma : real}` | Custom RGB primaries with positive power-law `gamma`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customrgbchromaticities.chromaticities"></a>`chromaticities` | `chromaticities` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customrgbchromaticities.gamma"></a>`gamma` | `real` |  |
| <a name="con-ycbcrbt601full"></a>`YCbCrBt601Full` |  | Full-range ITU-R BT.601 / JFIF luma-chroma over sRGB. |
| <a name="con-ycbcrbt601limited"></a>`YCbCrBt601Limited` |  | Studio-range ITU-R BT.601 luma-chroma (`Y in [16,235]`, `C in [16,240]`). |
| <a name="con-ycbcrbt709full"></a>`YCbCrBt709Full` |  | Full-range ITU-R BT.709 luma-chroma. |
| <a name="con-ycbcrbt2020full"></a>`YCbCrBt2020Full` |  | Full-range ITU-R BT.2020 luma-chroma. |
| <a name="con-devicecmyk"></a>`DeviceCmyk` |  | Device-dependent subtractive CMYK. |
| <a name="con-ciexyzd65"></a>`CieXyzD65` |  | CIE 1931 XYZ tristimulus coordinates relative to D65. |
| <a name="con-ciexyzd50"></a>`CieXyzD50` |  | CIE 1931 XYZ tristimulus coordinates relative to ICC D50. |
| <a name="con-cielabd50"></a>`CieLabD50` |  | CIE L\*a\*b\* coordinates relative to ICC D50. |
| <a name="con-oklab"></a>`Oklab` |  | Perceptual Oklab coordinates (`L`, `a`, `b`). |
| <a name="con-iccprofile"></a>`IccProfile` | `{profile : Icc.profile, intent : Icc.rendering_intent}` | ICC v2.4/v4.4 profile-tagged color space. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iccprofile.profile"></a>`profile` | `Icc.profile` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iccprofile.intent"></a>`intent` | `Icc.rendering_intent` |  |

### <a name="type-rect"></a>`rect`

```sml
type rect = {
  x : int,
  y : int,
  width : int,
  height : int
}
```

An axis-aligned integer pixel rectangle within an image grid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect.x"></a>`x` | `int` | Left column index (`>= 0`). |
| <a name="fld-rect.y"></a>`y` | `int` | Top row index (`>= 0`). |
| <a name="fld-rect.width"></a>`width` | `int` | Rectangle width in pixels (`> 0`). |
| <a name="fld-rect.height"></a>`height` | `int` | Rectangle height in pixels (`> 0`). |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidDimensions
  | InvalidStride
  | InvalidBufferSize
  | InvalidPalette
  | IncompatibleColorSpace
  | IncompatibleAlphaMode
  | OutOfBounds
```

Structured diagnostic categories carried by [`ImageError`](#exn-imageerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invaliddimensions"></a>`InvalidDimensions` |  | Non-positive or overflowing image or rectangle dimensions. |
| <a name="con-invalidstride"></a>`InvalidStride` |  | Row pitch is smaller than `width * bytesPerPixel layout`. |
| <a name="con-invalidbuffersize"></a>`InvalidBufferSize` |  | Backing buffer cannot cover the requested strided or compact region. |
| <a name="con-invalidpalette"></a>`InvalidPalette` |  | [`Indexed8`](#con-indexed8) palette length is not in `4..1024` or not a multiple of 4. |
| <a name="con-incompatiblecolorspace"></a>`IncompatibleColorSpace` |  | Color space is invalid or incompatible with the pixel layout. |
| <a name="con-incompatiblealphamode"></a>`IncompatibleAlphaMode` |  | Alpha mode requires an alpha-bearing layout or valid alpha mask. |
| <a name="con-outofbounds"></a>`OutOfBounds` |  | Pixel coordinate, row, channel index, or subrectangle is out of range. |

### <a name="exn-imageerror"></a>`ImageError`

```sml
exception ImageError of {code : error_code, message : string}
```

Raised on invalid image dimensions, strides, buffers, palettes, metadata, or coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-imageerror.code"></a>`code` | `error_code` |  |
| <a name="fld-imageerror.message"></a>`message` | `string` |  |

## Geometry, layout, and metadata queries

### <a name="val-width"></a>`width`

```sml
val width : t -> int
```

`width img` returns the width of `img` in pixels.

**Example** `width (tabulate {width = 3, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 3`

### <a name="val-height"></a>`height`

```sml
val height : t -> int
```

`height img` returns the height of `img` in pixels.

**Example** `height (tabulate {width = 3, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 2`

### <a name="val-layout"></a>`layout`

```sml
val layout : t -> pixel_layout
```

`layout img` returns the packed [`pixel_layout`](#type-pixel_layout) of `img`.

**Example** `layout (tabulate {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated} (fn _ => (0.0, 0.0, 0.0, 1.0))) = Bgra8`

### <a name="val-colorspace"></a>`colorSpace`

```sml
val colorSpace : t -> color_space
```

`colorSpace img` returns the [`color_space`](#type-color_space) descriptor of `img`.

**Example** `case colorSpace (tabulate {width = 1, height = 1, layout = Rgb8, colorSpace = DisplayP3, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) of DisplayP3 => true | _ => false`

### <a name="val-alphamode"></a>`alphaMode`

```sml
val alphaMode : t -> alpha_mode
```

`alphaMode img` returns the [`alpha_mode`](#type-alpha_mode) of `img`.

**Example** `alphaMode (tabulate {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Premultiplied} (fn _ => (0.0, 0.0, 0.0, 1.0))) = Premultiplied`

### <a name="val-pitch"></a>`pitch`

```sml
val pitch : t -> int
```

`pitch img` returns the byte stride between consecutive rows of `img`.

**Example** `pitch (tabulate {width = 4, height = 2, layout = Rgba8, colorSpace = SRgb, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 16`

### <a name="val-bytesperpixel"></a>`bytesPerPixel`

```sml
val bytesPerPixel : pixel_layout -> int
```

`bytesPerPixel lay` returns the storage size in bytes of one pixel in `lay`.

**Example** `bytesPerPixel Rgba8 = 4 andalso bytesPerPixel Float32x4 = 16 andalso bytesPerPixel Float64x4 = 32`

### <a name="val-channelcount"></a>`channelCount`

```sml
val channelCount : pixel_layout -> int
```

`channelCount lay` returns the number of logical channels exposed by `lay`.

**Example** `channelCount Gray8 = 1 andalso channelCount Rgb16 = 3 andalso channelCount Bgra8 = 4`

### <a name="val-hasalpha"></a>`hasAlpha`

```sml
val hasAlpha : pixel_layout -> bool
```

`hasAlpha lay` is whether `lay` can represent a per-pixel alpha channel.

**Example** `hasAlpha Rgba8 andalso hasAlpha Bgra8 andalso not (hasAlpha Rgb8)`

### <a name="val-iscompact"></a>`isCompact`

```sml
val isCompact : t -> bool
```

`isCompact img` is whether `img` has zero offset, minimal pitch, and exact byte length.

**Example** `let val img = tabulate {width = 4, height = 4, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.5, 0.5, 0.5, 1.0)) in isCompact img andalso not (isCompact (subimage (img, {x = 1, y = 1, width = 2, height = 2}))) end`

### <a name="val-iscompatiblecolorspace"></a>`isCompatibleColorSpace`

```sml
val isCompatibleColorSpace : pixel_layout * color_space -> bool
```

`isCompatibleColorSpace (lay, cs)` is whether `cs` is valid for layout `lay`.

**Example** `isCompatibleColorSpace (Gray8, SGray) andalso not (isCompatibleColorSpace (Gray8, SRgb)) andalso isCompatibleColorSpace (Float32x4, Oklab)`

## Raw strided and compact byte access

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : {
  width : int, height : int, layout : pixel_layout,
  colorSpace : color_space, alpha : alpha_mode,
  bytes : Word8Vector.vector
} -> t
```

`fromBytes {width, height, layout, colorSpace, alpha, bytes}` constructs a compact image from raw pixel bytes.

Validates dimensions, palette, color-space compatibility, alpha mode, and exact byte length.

**Raises** [`ImageError`](#exn-imageerror) if any invariant is violated.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} in getRgba8 (img, 0, 0) = (0w10, 0w20, 0w30, 0w255) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombytes.width"></a>`width` | `int` |  |
| <a name="fld-frombytes.height"></a>`height` | `int` |  |
| <a name="fld-frombytes.layout"></a>`layout` | `pixel_layout` |  |
| <a name="fld-frombytes.colorspace"></a>`colorSpace` | `color_space` |  |
| <a name="fld-frombytes.alpha"></a>`alpha` | `alpha_mode` |  |
| <a name="fld-frombytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-fromstridedbytes"></a>`fromStridedBytes`

```sml
val fromStridedBytes : {
  width : int, height : int, offset : int, pitch : int,
  layout : pixel_layout, colorSpace : color_space, alpha : alpha_mode,
  bytes : Word8Vector.vector
} -> t
```

`fromStridedBytes {width, height, offset, pitch, layout, colorSpace, alpha, bytes}` builds an image view over a strided buffer.

Validates `offset >= 0`, `pitch >= width * bytesPerPixel layout`, and overflow-safe buffer coverage without copying `bytes`.

**Raises** [`ImageError`](#exn-imageerror) if any invariant is violated.

**Example** `let val v = Word8Vector.fromList [0w0, 0w10, 0w20, 0w99, 0w30, 0w40] val img = fromStridedBytes {width = 2, height = 2, offset = 1, pitch = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = v} in #1 (getRgba8 (img, 1, 1)) = 0w40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstridedbytes.width"></a>`width` | `int` |  |
| <a name="fld-fromstridedbytes.height"></a>`height` | `int` |  |
| <a name="fld-fromstridedbytes.offset"></a>`offset` | `int` |  |
| <a name="fld-fromstridedbytes.pitch"></a>`pitch` | `int` |  |
| <a name="fld-fromstridedbytes.layout"></a>`layout` | `pixel_layout` |  |
| <a name="fld-fromstridedbytes.colorspace"></a>`colorSpace` | `color_space` |  |
| <a name="fld-fromstridedbytes.alpha"></a>`alpha` | `alpha_mode` |  |
| <a name="fld-fromstridedbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-rawbytes"></a>`rawBytes`

```sml
val rawBytes : t -> {bytes : Word8Vector.vector, offset : int, pitch : int}
```

`rawBytes img` returns the underlying backing vector, starting byte `offset`, and row [`pitch`](#val-pitch) in O(1) without copying.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} val r = rawBytes img in #offset r = 0 andalso #pitch r = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rawbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-rawbytes.offset"></a>`offset` | `int` |  |
| <a name="fld-rawbytes.pitch"></a>`pitch` | `int` |  |

### <a name="val-tocompactbytes"></a>`toCompactBytes`

```sml
val toCompactBytes : t -> Word8Vector.vector
```

`toCompactBytes img` returns a tightly packed byte vector containing only the active pixels of `img`.

Returns the backing vector directly in O(1) when `isCompact img` holds.

**Example** `let val img = fromStridedBytes {width = 2, height = 2, offset = 0, pitch = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w9, 0w3, 0w4, 0w9]} in Word8Vector.length (toCompactBytes img) = 4 end`

### <a name="val-rowslice"></a>`rowSlice`

```sml
val rowSlice : t * int -> Word8VectorSlice.slice
```

`rowSlice (img, y)` returns a zero-copy byte slice covering row `y` of `img`.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `y < 0` or `y >= height img`.

**Example** `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} in Word8VectorSlice.sub (rowSlice (img, 1), 0) = 0w3 end`

### <a name="val-copytostrided"></a>`copyToStrided`

```sml
val copyToStrided : t -> {bytes : Word8Array.array, offset : int, pitch : int} -> unit
```

`copyToStrided img {bytes, offset, pitch}` copies every active row of `img` into a strided mutable byte array.

**Raises** [`ImageError`](#exn-imageerror) if `pitch` or `bytes` cannot accommodate `img` at `offset`.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w7, 0w8]} val a = Word8Array.array (4, 0w0) val () = copyToStrided img {bytes = a, offset = 1, pitch = 2} in Word8Array.sub (a, 2) = 0w8 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copytostrided.bytes"></a>`bytes` | `Word8Array.array` |  |
| <a name="fld-copytostrided.offset"></a>`offset` | `int` |  |
| <a name="fld-copytostrided.pitch"></a>`pitch` | `int` |  |

### <a name="val-retagcolorspace"></a>`retagColorSpace`

```sml
val retagColorSpace : color_space -> t -> t
```

`retagColorSpace cs img` returns a zero-copy view of `img` reinterpreted under color space `cs`.

**Raises** [`ImageError`](#exn-imageerror) ([`IncompatibleColorSpace`](#con-incompatiblecolorspace)) if `cs` is incompatible with `layout img`.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} in case colorSpace (retagColorSpace LinearSRgb img) of LinearSRgb => true | _ => false end`

## Pixel access and pure functional pixel traversal

### <a name="val-getrgba8"></a>`getRgba8`

```sml
val getRgba8 : t * int * int -> Word8.word * Word8.word * Word8.word * Word8.word
```

`getRgba8 (img, x, y)` reads pixel `(x, y)` as 8-bit logical `(r, g, b, a)`.

Decodes [`Bgra8`](#con-bgra8) from memory `(B, G, R, A)` into `(R, G, B, A)`, resolves [`Indexed8`](#con-indexed8) palette entries, scales 16-bit samples unbiasedly, and converts [`Cmyk8`](#con-cmyk8)/[`Cmyk16`](#con-cmyk16) via device CMYK.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `img`.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated, bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]} in getRgba8 (img, 0, 0) = (0w10, 0w20, 0w30, 0w200) end`

### <a name="val-getchannelsf64"></a>`getChannelsF64`

```sml
val getChannelsF64 : t * int * int -> real * real * real * real
```

`getChannelsF64 (img, x, y)` reads pixel `(x, y)` as 4 double-precision channels `(c0, c1, c2, c3)`.

Returns `(g, g, g, a)` for grayscale layouts, `(r, g, b, a)` for RGB/BGRA/Indexed8, `(c, m, y, k)` for CMYK, and exact stored floats for [`Float32x4`](#con-float32x4)/[`Float64x4`](#con-float64x4).

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `img`.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w255]} val (g, _, _, a) = getChannelsF64 (img, 0, 0) in Real.== (g, 1.0) andalso Real.== (a, 1.0) end`

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : {
  width : int, height : int, layout : pixel_layout,
  colorSpace : color_space, alpha : alpha_mode
} -> (int * int -> real * real * real * real) -> t
```

`tabulate {width, height, layout, colorSpace, alpha} f` builds a compact image by evaluating `f (x, y)` across every pixel.

For grayscale layouts, writes `c0` as luminance and `c3` as alpha; for [`Bgra8`](#con-bgra8), encodes `(c2, c1, c0, c3)`.

**Raises** [`ImageError`](#exn-imageerror) if the image descriptor is invalid.

**Example** `let val img = tabulate {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn (x, _) => if x = 0 then (0.0, 0.0, 0.0, 1.0) else (1.0, 1.0, 1.0, 1.0)) in #1 (getRgba8 (img, 1, 0)) = 0w255 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tabulate.width"></a>`width` | `int` |  |
| <a name="fld-tabulate.height"></a>`height` | `int` |  |
| <a name="fld-tabulate.layout"></a>`layout` | `pixel_layout` |  |
| <a name="fld-tabulate.colorspace"></a>`colorSpace` | `color_space` |  |
| <a name="fld-tabulate.alpha"></a>`alpha` | `alpha_mode` |  |

### <a name="val-mappixels"></a>`mapPixels`

```sml
val mapPixels : (real * real * real * real -> real * real * real * real) -> t -> t
```

`mapPixels f img` applies `f` to every pixel's `(c0, c1, c2, c3)` tuple and returns a compact image with the same metadata.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w0]} val inv = mapPixels (fn (g, _, _, a) => (1.0 - g, 1.0 - g, 1.0 - g, a)) img in #1 (getRgba8 (inv, 0, 0)) = 0w255 end`

### <a name="val-foldpixels"></a>`foldPixels`

```sml
val foldPixels : (int * int * (real * real * real * real) * 'a -> 'a) -> 'a -> t -> 'a
```

`foldPixels f init img` folds `f (x, y, channels, acc)` in row-major order over all pixels of `img`.

**Example** `let val img = tabulate {width = 2, height = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0)) in foldPixels (fn (_, _, _, n) => n + 1) 0 img = 6 end`

## Pure discrete lattice operations

### <a name="val-subimage"></a>`subimage`

```sml
val subimage : t * rect -> t
```

`subimage (img, r)` returns an O(1) zero-copy strided view of rectangle `r` inside `img`.

**Raises** [`ImageError`](#exn-imageerror) ([`InvalidDimensions`](#con-invaliddimensions) or [`OutOfBounds`](#con-outofbounds)) if `r` is non-positive or extends outside `img`.

**Example** `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val sub = subimage (img, {x = 1, y = 1, width = 1, height = 1}) in #1 (getRgba8 (sub, 0, 0)) = 0w4 end`

### <a name="val-crop"></a>`crop`

```sml
val crop : t * rect -> t
```

`crop (img, r)` copies rectangle `r` of `img` into a fresh compact image.

**Raises** [`ImageError`](#exn-imageerror) ([`InvalidDimensions`](#con-invaliddimensions) or [`OutOfBounds`](#con-outofbounds)) if `r` is non-positive or extends outside `img`.

**Example** `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val c = crop (img, {x = 1, y = 0, width = 1, height = 2}) in isCompact c andalso #1 (getRgba8 (c, 0, 1)) = 0w4 end`

### <a name="val-fliphorizontal"></a>`flipHorizontal`

```sml
val flipHorizontal : t -> t
```

`flipHorizontal img` mirrors `img` left-to-right losslessly on raw pixel bytes.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in #1 (getRgba8 (flipHorizontal img, 0, 0)) = 0w20 end`

### <a name="val-flipvertical"></a>`flipVertical`

```sml
val flipVertical : t -> t
```

`flipVertical img` mirrors `img` top-to-bottom losslessly on raw pixel bytes.

**Example** `let val img = fromBytes {width = 1, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in #1 (getRgba8 (flipVertical img, 0, 0)) = 0w20 end`

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : t -> t
```

`transpose img` swaps pixel rows and columns (`dst(x, y) = src(y, x)`), exchanging width and height.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val t = transpose img in width t = 1 andalso height t = 2 andalso #1 (getRgba8 (t, 0, 1)) = 0w20 end`

### <a name="val-rotate90"></a>`rotate90`

```sml
val rotate90 : t -> t
```

`rotate90 img` rotates `img` 90 degrees clockwise losslessly.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val r = rotate90 img in width r = 1 andalso height r = 2 andalso #1 (getRgba8 (r, 0, 0)) = 0w10 end`

### <a name="val-rotate180"></a>`rotate180`

```sml
val rotate180 : t -> t
```

`rotate180 img` rotates `img` 180 degrees losslessly.

**Example** `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} in #1 (getRgba8 (rotate180 img, 0, 0)) = 0w4 end`

### <a name="val-rotate270"></a>`rotate270`

```sml
val rotate270 : t -> t
```

`rotate270 img` rotates `img` 90 degrees counter-clockwise losslessly.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val r = rotate270 img in width r = 1 andalso height r = 2 andalso #1 (getRgba8 (r, 0, 0)) = 0w20 end`

### <a name="val-orientationfromexif"></a>`orientationFromExif`

```sml
val orientationFromExif : int -> orientation option
```

`orientationFromExif tag` decodes an Exif Orientation tag integer `1..8`, returning `NONE` outside `1..8`.

**Example** `orientationFromExif 6 = SOME RightTop andalso orientationFromExif 0 = NONE`

### <a name="val-orientationtoexif"></a>`orientationToExif`

```sml
val orientationToExif : orientation -> int
```

`orientationToExif ori` encodes an [`orientation`](#type-orientation) as its Exif Orientation integer `1..8`.

**Example** `orientationToExif LeftBottom = 8`

### <a name="val-applyorientation"></a>`applyOrientation`

```sml
val applyOrientation : orientation * t -> t
```

`applyOrientation (ori, img)` normalizes `img` from Exif orientation `ori` into canonical [`TopLeft`](#con-topleft) orientation.

**Example** `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} in toCompactBytes (applyOrientation (TopRight, img)) = toCompactBytes (flipHorizontal img) end`

### <a name="val-extractchannel"></a>`extractChannel`

```sml
val extractChannel : t * int -> t
```

`extractChannel (img, ch)` extracts logical channel `ch` (`0 .. channelCount - 1`) into a single-channel image.

Produces [`Gray8`](#con-gray8) for 8-bit layouts, [`Gray16`](#con-gray16) for 16-bit layouts, and [`Float32x4`](#con-float32x4)/[`Float64x4`](#con-float64x4) with [`LinearGray`](#con-lineargray) for floating-point layouts.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `ch` is negative or `>= channelCount (layout img)`.

**Example** `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} in #1 (getRgba8 (extractChannel (img, 1), 0, 0)) = 0w20 end`

### <a name="val-withalpha"></a>`withAlpha`

```sml
val withAlpha : t * t -> t
```

`withAlpha (img, alphaImg)` attaches or replaces the alpha channel of `img` from a matching single-channel `alphaImg`.

Upgrades `Gray8 -> GrayAlpha8`, `Gray16 -> GrayAlpha16`, `Rgb8/Indexed8 -> Rgba8`, `Rgb16 -> Rgba16`, and replaces alpha on `GrayAlpha*`/`Rgba*`/[`Bgra8`](#con-bgra8)/`Float*`, setting [`Unassociated`](#con-unassociated).

**Raises** [`ImageError`](#exn-imageerror) ([`InvalidDimensions`](#con-invaliddimensions) or [`IncompatibleAlphaMode`](#con-incompatiblealphamode)) if dimensions differ, `alphaImg` is not grayscale/float, or `img` is CMYK.

**Example** `let val rgb = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} val a = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = LinearGray, alpha = Opaque, bytes = Word8Vector.fromList [0w128]} in getRgba8 (withAlpha (rgb, a), 0, 0) = (0w10, 0w20, 0w30, 0w128) end`

### <a name="val-stripalpha"></a>`stripAlpha`

```sml
val stripAlpha : t -> t
```

`stripAlpha img` removes the alpha channel and returns an [`Opaque`](#con-opaque) image.

Maps `GrayAlpha8 -> Gray8`, `GrayAlpha16 -> Gray16`, `Rgba8/Bgra8/Indexed8 -> Rgb8`, `Rgba16 -> Rgb16`, and sets alpha to `1.0` on [`Float32x4`](#con-float32x4)/[`Float64x4`](#con-float64x4).

**Example** `let val rgba = fromBytes {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w128]} val s = stripAlpha rgba in layout s = Rgb8 andalso alphaMode s = Opaque end`

## Scoped mutable pixel buffer

### <a name="str-buffer"></a>`Buffer`

Scoped mutable pixel buffer backed by [`Word8Array.array`](../../basis/sig/MONO_ARRAY.md#val-array) for in-place generation and codec decoding.

#### <a name="type-buffer.buffer"></a>`buffer`

```sml
type buffer
```

A mutable, compactly packed pixel buffer.

#### <a name="val-buffer.create"></a>`create`

```sml
val create : {
  width : int, height : int, layout : pixel_layout,
  colorSpace : color_space, alpha : alpha_mode
} -> buffer
```

`create {width, height, layout, colorSpace, alpha}` allocates a zero-initialized mutable pixel buffer.

**Raises** [`ImageError`](#exn-imageerror) if any image descriptor invariant is violated.

**Example** `width (create {width = 3, height = 2, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated}) = 3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.create.width"></a>`width` | `int` |  |
| <a name="fld-buffer.create.height"></a>`height` | `int` |  |
| <a name="fld-buffer.create.layout"></a>`layout` | `pixel_layout` |  |
| <a name="fld-buffer.create.colorspace"></a>`colorSpace` | `color_space` |  |
| <a name="fld-buffer.create.alpha"></a>`alpha` | `alpha_mode` |  |

#### <a name="val-buffer.fromimage"></a>`fromImage`

```sml
val fromImage : t -> buffer
```

`fromImage img` copies the active pixels of `img` into a new compact mutable buffer.

**Example** `let val img = Image.fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w42]} in #1 (getRgba8 (fromImage img, 0, 0)) = 0w42 end`

#### <a name="val-buffer.withbuffer"></a>`withBuffer`

```sml
val withBuffer : {
  width : int, height : int, layout : pixel_layout,
  colorSpace : color_space, alpha : alpha_mode
} -> (buffer -> unit) -> t
```

`withBuffer spec f` allocates a zero-initialized mutable pixel buffer for `spec`, passes it to `f`, and returns the resulting immutable compact [`Image.t`](#type-t).

**Raises** [`ImageError`](#exn-imageerror) if any image descriptor invariant is violated.

**Example** `let val img = withBuffer {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn b => setRgba8 (b, 0, 0, (0w99, 0w99, 0w99, 0w255))) in #1 (Image.getRgba8 (img, 0, 0)) = 0w99 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.withbuffer.width"></a>`width` | `int` |  |
| <a name="fld-buffer.withbuffer.height"></a>`height` | `int` |  |
| <a name="fld-buffer.withbuffer.layout"></a>`layout` | `pixel_layout` |  |
| <a name="fld-buffer.withbuffer.colorspace"></a>`colorSpace` | `color_space` |  |
| <a name="fld-buffer.withbuffer.alpha"></a>`alpha` | `alpha_mode` |  |

#### <a name="val-buffer.snapshot"></a>`snapshot`

```sml
val snapshot : buffer -> t
```

`snapshot buf` copies `buf` into an immutable [`Image.t`](#type-t) while keeping `buf` usable for further writes.

**Example** `let val b = create {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} val () = setRgba8 (b, 0, 0, (0w10, 0w10, 0w10, 0w255)) val s = snapshot b val () = setRgba8 (b, 0, 0, (0w20, 0w20, 0w20, 0w255)) in #1 (Image.getRgba8 (s, 0, 0)) = 0w10 end`

#### <a name="val-buffer.width"></a>`width`

```sml
val width : buffer -> int
```

`width buf` returns the width of `buf` in pixels.

**Example** `width (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 5`

#### <a name="val-buffer.height"></a>`height`

```sml
val height : buffer -> int
```

`height buf` returns the height of `buf` in pixels.

**Example** `height (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 2`

#### <a name="val-buffer.pitch"></a>`pitch`

```sml
val pitch : buffer -> int
```

`pitch buf` returns the byte stride of one row of `buf`.

**Example** `pitch (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 15`

#### <a name="val-buffer.layout"></a>`layout`

```sml
val layout : buffer -> pixel_layout
```

`layout buf` returns the [`pixel_layout`](#type-pixel_layout) of `buf`.

**Example** `layout (create {width = 1, height = 1, layout = Rgb16, colorSpace = SRgb, alpha = Opaque}) = Rgb16`

#### <a name="val-buffer.colorspace"></a>`colorSpace`

```sml
val colorSpace : buffer -> color_space
```

`colorSpace buf` returns the [`color_space`](#type-color_space) of `buf`.

**Example** `case colorSpace (create {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) of SRgb => true | _ => false`

#### <a name="val-buffer.alphamode"></a>`alphaMode`

```sml
val alphaMode : buffer -> alpha_mode
```

`alphaMode buf` returns the [`alpha_mode`](#type-alpha_mode) of `buf`.

**Example** `alphaMode (create {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Premultiplied}) = Premultiplied`

#### <a name="val-buffer.rawarray"></a>`rawArray`

```sml
val rawArray : buffer -> {bytes : Word8Array.array, offset : int, pitch : int}
```

`rawArray buf` returns the mutable backing [`Word8Array.array`](../../basis/sig/MONO_ARRAY.md#val-array), byte `offset`, and row [`pitch`](#val-buffer.pitch) in O(1).

**Example** `let val b = create {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} val r = rawArray b in #offset r = 0 andalso #pitch r = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.rawarray.bytes"></a>`bytes` | `Word8Array.array` |  |
| <a name="fld-buffer.rawarray.offset"></a>`offset` | `int` |  |
| <a name="fld-buffer.rawarray.pitch"></a>`pitch` | `int` |  |

#### <a name="val-buffer.getrgba8"></a>`getRgba8`

```sml
val getRgba8 : buffer * int * int -> Word8.word * Word8.word * Word8.word * Word8.word
```

`getRgba8 (buf, x, y)` reads pixel `(x, y)` of `buf` as logical 8-bit `(r, g, b, a)`.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `buf`.

**Example** `let val b = create {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated} in getRgba8 (b, 0, 0) = (0w0, 0w0, 0w0, 0w0) end`

#### <a name="val-buffer.setrgba8"></a>`setRgba8`

```sml
val setRgba8 : buffer * int * int * (Word8.word * Word8.word * Word8.word * Word8.word) -> unit
```

`setRgba8 (buf, x, y, rgba)` writes logical 8-bit `(r, g, b, a)` to pixel `(x, y)` of `buf`.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `buf`.

**Example** `let val b = create {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated} val () = setRgba8 (b, 0, 0, (0w10, 0w20, 0w30, 0w40)) in getRgba8 (b, 0, 0) = (0w10, 0w20, 0w30, 0w40) end`

#### <a name="val-buffer.getchannelsf64"></a>`getChannelsF64`

```sml
val getChannelsF64 : buffer * int * int -> real * real * real * real
```

`getChannelsF64 (buf, x, y)` reads pixel `(x, y)` of `buf` as 4 double-precision channels.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `buf`.

**Example** `let val b = create {width = 1, height = 1, layout = Float64x4, colorSpace = CieXyzD50, alpha = Unassociated} val () = setChannelsF64 (b, 0, 0, (0.25, 0.5, 0.75, 1.0)) val (x, _, _, _) = getChannelsF64 (b, 0, 0) in Real.== (x, 0.25) end`

#### <a name="val-buffer.setchannelsf64"></a>`setChannelsF64`

```sml
val setChannelsF64 : buffer * int * int * (real * real * real * real) -> unit
```

`setChannelsF64 (buf, x, y, chs)` writes 4 double-precision channels `(c0, c1, c2, c3)` to pixel `(x, y)`.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds)) if `(x, y)` lies outside `buf`.

**Example** `let val b = create {width = 1, height = 1, layout = GrayAlpha8, colorSpace = SGray, alpha = Unassociated} val () = setChannelsF64 (b, 0, 0, (1.0, 0.0, 0.0, 0.0)) in getRgba8 (b, 0, 0) = (0w255, 0w255, 0w255, 0w0) end`

#### <a name="val-buffer.fill"></a>`fill`

```sml
val fill : buffer * (real * real * real * real) -> unit
```

`fill (buf, chs)` fills every pixel of `buf` with the 4-channel tuple `chs`.

**Example** `let val b = create {width = 2, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque} val () = fill (b, (1.0, 0.0, 0.0, 1.0)) in getRgba8 (b, 1, 1) = (0w255, 0w0, 0w0, 0w255) end`

#### <a name="val-buffer.copyrowfrom"></a>`copyRowFrom`

```sml
val copyRowFrom : buffer * int * Word8VectorSlice.slice -> unit
```

`copyRowFrom (buf, y, slice)` overwrites row `y` of `buf` from a byte slice of length `pitch buf`.

**Raises** [`ImageError`](#exn-imageerror) ([`OutOfBounds`](#con-outofbounds) or [`InvalidBufferSize`](#con-invalidbuffersize)) if `y` is out of range or `slice` length differs from `pitch buf`.

**Example** `let val b = create {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} val row = Word8VectorSlice.full (Word8Vector.fromList [0w5, 0w6]) val () = copyRowFrom (b, 1, row) in #1 (getRgba8 (b, 1, 1)) = 0w6 end`

---

<sub>Generated by runedoc from lib/image/image\_sig.sml; do not edit.</sub>
