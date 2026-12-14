(* Color-space, alpha-mode, bit-depth, and palette conversions over `Image.t`,
   plus `Color.t` extraction and PSNR / max-channel-difference image metrics.

   Provides precomputed LUT fast paths for common 8-bit, 16-bit, and
   `SRgb`/`LinearSRgb` conversions, a full CIE XYZ D50 and `Icc` color hub
   covering wide-gamut RGB, HDR `Rec2100Pq`/`Rec2100Hlg`, `YCbCr`,
   `DeviceCmyk`, `CieLabD50`, `Oklab`, and ICC v2.4/v4.4 profiles, ordered
   Bayer 4x4 and Floyd-Steinberg dithering, and Heckbert median-cut `Indexed8`
   quantization.

   Area: Graphics *)
signature IMAGE_CONVERT =
sig
  (* ---- Types ---- *)

  (* Quantization and dithering strategy used when narrowing channel precision or mapping palettes. *)
  datatype dither =
      RoundNearest     (* Deterministic nearest-level rounding with zero spatial error diffusion. *)
    | OrderedBayer4x4  (* Normalized 4x4 Bayer ordered threshold matrix dithering. *)
    | FloydSteinberg   (* Floyd-Steinberg `[7/16, 3/16, 5/16, 1/16]` error diffusion dithering. *)

  (* Complete target specification for `convertWith`. *)
  type options = {
    layout : Image.pixel_layout,     (* Destination packed pixel layout. *)
    colorSpace : Image.color_space,  (* Destination colorimetric space (must be compatible with `layout`). *)
    alpha : Image.alpha_mode,        (* Destination alpha association mode. *)
    intent : Icc.rendering_intent,   (* Rendering intent used for `IccProfile` transforms. *)
    dither : dither                  (* Quantization / dithering strategy. *)
  }

  (* ---- Image format, color-space, alpha, and palette conversion ---- *)

  (* `convert {layout, colorSpace} img` converts `img` to `layout` and `colorSpace` using default options.

     Preserves `alphaMode img` when `layout` supports alpha (otherwise flattens to `Image.Opaque`), uses `RoundNearest`, and selects the rendering intent from any involved `IccProfile` (defaulting to `Icc.RelativeColorimetric`).

     Raises: `Image.ImageError` if `layout` and `colorSpace` are incompatible or `Indexed8` has an invalid palette.

     Raises: `Icc.IccError` if an ICC profile transform cannot be constructed.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w0]} val out = convert {layout = Image.Bgra8, colorSpace = Image.SRgb} img in Image.getRgba8 (out, 0, 0) = (0w255, 0w0, 0w0, 0w255) end` *)
  val convert : {layout : Image.pixel_layout, colorSpace : Image.color_space} -> Image.t -> Image.t

  (* `convertWith {layout, colorSpace, alpha, intent, dither} img` converts `img` with full control over layout, color space, alpha mode, ICC intent, and dithering.

     Pre-compiles any `Icc.transform` or chromaticity matrix once per image rather than per pixel, unpremultiplies before cross-space transforms, and uses fast integer/LUT loops for common 8/16-bit and `SRgb`/`LinearSRgb` paths.

     Raises: `Image.ImageError` if the target descriptor is invalid.

     Raises: `Icc.IccError` if an ICC profile transform cannot be constructed.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w128, 0w128, 0w128]} val lin = convertWith {layout = Image.Rgb16, colorSpace = Image.LinearSRgb, alpha = Image.Opaque, intent = Icc.RelativeColorimetric, dither = RoundNearest} img val back = convertWith {layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, intent = Icc.RelativeColorimetric, dither = RoundNearest} lin in maxChannelDiff (img, back) <= 1 end` *)
  val convertWith : options -> Image.t -> Image.t

  (* `convertAlpha mode img` converts the alpha association mode of `img` while keeping its layout and color space.

     Raises: `Image.ImageError` (`IncompatibleAlphaMode`) if `mode` is not supported by `Image.layout img`.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w200, 0w100, 0w50, 0w128]} val pm = convertAlpha Image.Premultiplied img in Image.alphaMode pm = Image.Premultiplied andalso #1 (Image.getRgba8 (pm, 0, 0)) = 0w100 end` *)
  val convertAlpha : Image.alpha_mode -> Image.t -> Image.t

  (* `quantizeToIndexed8 {maxColors, dither} img` quantizes `img` into an `Image.Indexed8` image with at most `maxColors` (`1..256`) palette entries.

     Uses exact palettes when the image already has at most `maxColors` distinct colors, otherwise runs Heckbert median-cut box splitting (preserving a transparent entry if any pixel has alpha `< 128`) and maps pixels with `dither`.

     Raises: `Image.ImageError` (`InvalidPalette`) if `maxColors < 1` or `maxColors > 256`.

     Example: `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w0, 0w0, 0w0, 0w255]} val q = quantizeToIndexed8 {maxColors = 4, dither = RoundNearest} img in maxChannelDiff (img, q) = 0 end` *)
  val quantizeToIndexed8 : {maxColors : int, dither : dither} -> Image.t -> Image.t

  (* ---- Interoperability with lib/color and quality metrics ---- *)

  (* `toColor (img, x, y)` converts pixel `(x, y)` of `img` from any color space and alpha mode into an unassociated `Color.t` (extended sRGB with alpha).

     Raises: `Image.ImageError` (`OutOfBounds`) if `(x, y)` lies outside `img`.

     Raises: `Icc.IccError` if `img` uses an ICC profile that cannot convert to PCS XYZ.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255, 0w0, 0w128]} in Color.toHex (toColor (img, 0, 0)) = "#ff0080" end` *)
  val toColor : Image.t * int * int -> Color.t

  (* `psnr (img1, img2)` computes the Peak Signal-to-Noise Ratio in decibels between two same-sized images, returning `Real.posInf` when identical.

     Raises: `Image.ImageError` (`InvalidDimensions`) if `img1` and `img2` have different dimensions.

     Example: `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in not (Real.isFinite (psnr (img, img))) andalso psnr (img, img) > 0.0 end` *)
  val psnr : Image.t * Image.t -> real

  (* `maxChannelDiff (img1, img2)` computes the maximum absolute 8-bit channel difference (`0..255`) across all pixels of two same-sized images.

     Raises: `Image.ImageError` (`InvalidDimensions`) if `img1` and `img2` have different dimensions.

     Example: `let val a = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} val b = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w25, 0w28]} in maxChannelDiff (a, b) = 5 end` *)
  val maxChannelDiff : Image.t * Image.t -> int
end
