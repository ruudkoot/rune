# structure Image

[Raster Images](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Image**

|  |  |
| --- | --- |
| Signature | [`IMAGE`](../sig/IMAGE.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/image/image.sml](../../../../lib/image/image.sml) |

## Synopsis

```sml
structure Image :> IMAGE
```

## Members

What each means is on [`IMAGE`](../sig/IMAGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alpha_mode`](../sig/IMAGE.md#type-alpha_mode) | `Opaque` &#124; `Unassociated` &#124; `Premultiplied` |
| type | [`chromaticities`](../sig/IMAGE.md#type-chromaticities) | `{bx : real, by : real, gx : real, gy : real, rx : real, ry : real, wx : real, wy : real}` |
| datatype | [`color_space`](../sig/IMAGE.md#type-color_space) | `SGray` &#124; `LinearGray` &#124; `GrayGamma` &#124; `SRgb` &#124; `LinearSRgb` &#124; `DisplayP3` &#124; `LinearDisplayP3` &#124; `AdobeRgb1998` &#124; `ProPhotoRgb` &#124; `Rec709` &#124; `Rec2020` &#124; `Rec2100Pq` &#124; `Rec2100Hlg` &#124; `CustomRgbChromaticities` &#124; `YCbCrBt601Full` &#124; `YCbCrBt601Limited` &#124; `YCbCrBt709Full` &#124; `YCbCrBt2020Full` &#124; `DeviceCmyk` &#124; `CieXyzD65` &#124; `CieXyzD50` &#124; `CieLabD50` &#124; `Oklab` &#124; `IccProfile` |
| datatype | [`error_code`](../sig/IMAGE.md#type-error_code) | `InvalidDimensions` &#124; `InvalidStride` &#124; `InvalidBufferSize` &#124; `InvalidPalette` &#124; `IncompatibleColorSpace` &#124; `IncompatibleAlphaMode` &#124; `OutOfBounds` |
| datatype | [`orientation`](../sig/IMAGE.md#type-orientation) | `TopLeft` &#124; `TopRight` &#124; `BottomRight` &#124; `BottomLeft` &#124; `LeftTop` &#124; `RightTop` &#124; `RightBottom` &#124; `LeftBottom` |
| datatype | [`pixel_layout`](../sig/IMAGE.md#type-pixel_layout) | `Gray8` &#124; `GrayAlpha8` &#124; `Rgb8` &#124; `Rgba8` &#124; `Bgra8` &#124; `Cmyk8` &#124; `Indexed8` &#124; `Gray16` &#124; `GrayAlpha16` &#124; `Rgb16` &#124; `Rgba16` &#124; `Cmyk16` &#124; `Float32x4` &#124; `Float64x4` |
| type | [`rect`](../sig/IMAGE.md#type-rect) | `{height : int, width : int, x : int, y : int}` |
| type | [`t`](../sig/IMAGE.md#type-t) | *a type of its own* |
| exception | [`ImageError`](../sig/IMAGE.md#exn-imageerror) | `of {code : error_code, message : string}` |
| val | [`alphaMode`](../sig/IMAGE.md#val-alphamode) | `t -> alpha_mode` |
| val | [`applyOrientation`](../sig/IMAGE.md#val-applyorientation) | `orientation * t -> t` |
| val | [`bytesPerPixel`](../sig/IMAGE.md#val-bytesperpixel) | `pixel_layout -> int` |
| val | [`channelCount`](../sig/IMAGE.md#val-channelcount) | `pixel_layout -> int` |
| val | [`colorSpace`](../sig/IMAGE.md#val-colorspace) | `t -> color_space` |
| val | [`copyToStrided`](../sig/IMAGE.md#val-copytostrided) | `t -> {bytes : Word8Array.array, offset : int, pitch : int} -> unit` |
| val | [`crop`](../sig/IMAGE.md#val-crop) | `t * rect -> t` |
| val | [`extractChannel`](../sig/IMAGE.md#val-extractchannel) | `t * int -> t` |
| val | [`flipHorizontal`](../sig/IMAGE.md#val-fliphorizontal) | `t -> t` |
| val | [`flipVertical`](../sig/IMAGE.md#val-flipvertical) | `t -> t` |
| val | [`foldPixels`](../sig/IMAGE.md#val-foldpixels) | `(int * int * (real * real * real * real) * 'a -> 'a) -> 'a -> t -> 'a` |
| val | [`fromBytes`](../sig/IMAGE.md#val-frombytes) | `{alpha : alpha_mode, bytes : Word8Vector.vector, colorSpace : color_space, height : int, layout : pixel_layout, width : int} -> t` |
| val | [`fromStridedBytes`](../sig/IMAGE.md#val-fromstridedbytes) | `{alpha : alpha_mode, bytes : Word8Vector.vector, colorSpace : color_space, height : int, layout : pixel_layout, offset : int, pitch : int, width : int} -> t` |
| val | [`getChannelsF64`](../sig/IMAGE.md#val-getchannelsf64) | `t * int * int -> real * real * real * real` |
| val | [`getRgba8`](../sig/IMAGE.md#val-getrgba8) | `t * int * int -> Word8.word * Word8.word * Word8.word * Word8.word` |
| val | [`hasAlpha`](../sig/IMAGE.md#val-hasalpha) | `pixel_layout -> bool` |
| val | [`height`](../sig/IMAGE.md#val-height) | `t -> int` |
| val | [`isCompact`](../sig/IMAGE.md#val-iscompact) | `t -> bool` |
| val | [`isCompatibleColorSpace`](../sig/IMAGE.md#val-iscompatiblecolorspace) | `pixel_layout * color_space -> bool` |
| val | [`layout`](../sig/IMAGE.md#val-layout) | `t -> pixel_layout` |
| val | [`mapPixels`](../sig/IMAGE.md#val-mappixels) | `(real * real * real * real -> real * real * real * real) -> t -> t` |
| val | [`orientationFromExif`](../sig/IMAGE.md#val-orientationfromexif) | `int -> orientation option` |
| val | [`orientationToExif`](../sig/IMAGE.md#val-orientationtoexif) | `orientation -> int` |
| val | [`pitch`](../sig/IMAGE.md#val-pitch) | `t -> int` |
| val | [`rawBytes`](../sig/IMAGE.md#val-rawbytes) | `t -> {bytes : Word8Vector.vector, offset : int, pitch : int}` |
| val | [`retagColorSpace`](../sig/IMAGE.md#val-retagcolorspace) | `color_space -> t -> t` |
| val | [`rotate180`](../sig/IMAGE.md#val-rotate180) | `t -> t` |
| val | [`rotate270`](../sig/IMAGE.md#val-rotate270) | `t -> t` |
| val | [`rotate90`](../sig/IMAGE.md#val-rotate90) | `t -> t` |
| val | [`rowSlice`](../sig/IMAGE.md#val-rowslice) | `t * int -> Word8VectorSlice.slice` |
| val | [`stripAlpha`](../sig/IMAGE.md#val-stripalpha) | `t -> t` |
| val | [`subimage`](../sig/IMAGE.md#val-subimage) | `t * rect -> t` |
| val | [`tabulate`](../sig/IMAGE.md#val-tabulate) | `{alpha : alpha_mode, colorSpace : color_space, height : int, layout : pixel_layout, width : int} -> (int * int -> real * real * real * real) -> t` |
| val | [`toCompactBytes`](../sig/IMAGE.md#val-tocompactbytes) | `t -> Word8Vector.vector` |
| val | [`transpose`](../sig/IMAGE.md#val-transpose) | `t -> t` |
| val | [`width`](../sig/IMAGE.md#val-width) | `t -> int` |
| val | [`withAlpha`](../sig/IMAGE.md#val-withalpha) | `t * t -> t` |
| structure | [`Buffer`](../str/Image.Buffer.md) |  |

---

<sub>Generated by runedoc from lib/image/image.sml; do not edit.</sub>
