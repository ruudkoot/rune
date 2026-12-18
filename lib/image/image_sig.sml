(* Immutable strided unboxed raster images, scoped mutable pixel buffers,
   orthogonal color-space and alpha-mode descriptors, and lossless discrete
   pixel-grid operations.

   Each `Image.t` stores pixels in a contiguous unboxed `Word8Vector.vector`
   with explicit byte `offset` and row `pitch`, enabling O(1) zero-copy
   `subimage` views and pitched row blitting. Multi-byte integer layouts
   (`Gray16`, `GrayAlpha16`, `Rgb16`, `Rgba16`, `Cmyk16`) and floating-point
   layouts (`Float32x4`, `Float64x4`) are stored in little-endian byte order.

   Area: Graphics *)
signature IMAGE =
sig
  (* ---- Types ---- *)

  (* An immutable, validated raster image backed by a strided byte vector. *)
  type t

  (* Packed per-pixel byte storage layouts over contiguous byte buffers. *)
  datatype pixel_layout =
      Gray8                         (* 1-byte unsigned 8-bit grayscale. *)
    | GrayAlpha8                    (* 2-byte 8-bit grayscale and alpha `(G, A)`. *)
    | Rgb8                          (* 3-byte 8-bit RGB `(R, G, B)`. *)
    | Rgba8                         (* 4-byte 8-bit RGBA `(R, G, B, A)`. *)
    | Bgra8                         (* 4-byte 8-bit BGRA `(B, G, R, A)` in memory; logical access returns `(R, G, B, A)`. *)
    | Cmyk8                         (* 4-byte 8-bit subtractive CMYK `(C, M, Y, K)`. *)
    | Indexed8 of Word8Vector.vector (* 1-byte palette index referencing an RGBA8 palette of 1..256 entries (`4..1024` bytes). *)
    | Gray16                        (* 2-byte little-endian unsigned 16-bit grayscale. *)
    | GrayAlpha16                   (* 4-byte little-endian 16-bit grayscale and alpha `(G, A)`. *)
    | Rgb16                         (* 6-byte little-endian 16-bit RGB `(R, G, B)`. *)
    | Rgba16                        (* 8-byte little-endian 16-bit RGBA `(R, G, B, A)`. *)
    | Cmyk16                        (* 8-byte little-endian 16-bit CMYK `(C, M, Y, K)`. *)
    | Float32x4                     (* 16-byte little-endian IEEE-754 binary32 4-channel tuple. *)
    | Float64x4                     (* 32-byte little-endian IEEE-754 binary64 4-channel tuple. *)

  (* Interpretation of the alpha channel relative to color channels. *)
  datatype alpha_mode =
      Opaque         (* All pixels are fully opaque; alpha channel, if present, is ignored. *)
    | Unassociated   (* Straight alpha stored independently of the color channels. *)
    | Premultiplied  (* Color channels are pre-multiplied by the alpha channel. *)

  (* The eight discrete dihedral D4 orientations corresponding to Exif tags 1..8. *)
  datatype orientation =
      TopLeft      (* Exif 1: identity orientation. *)
    | TopRight     (* Exif 2: horizontally mirrored (`flipHorizontal`). *)
    | BottomRight  (* Exif 3: rotated 180 degrees (`rotate180`). *)
    | BottomLeft   (* Exif 4: vertically mirrored (`flipVertical`). *)
    | LeftTop      (* Exif 5: transposed across the main diagonal (`transpose`). *)
    | RightTop     (* Exif 6: rotated 90 degrees clockwise (`rotate90`). *)
    | RightBottom  (* Exif 7: anti-transposed across the anti-diagonal. *)
    | LeftBottom   (* Exif 8: rotated 90 degrees counter-clockwise (`rotate270`). *)

  (* CIE 1931 xy chromaticity coordinates of an RGB color space white point and primaries. *)
  type chromaticities = {
    wx : real,  (* White point x chromaticity. *)
    wy : real,  (* White point y chromaticity (`> 0`). *)
    rx : real,  (* Red primary x chromaticity. *)
    ry : real,  (* Red primary y chromaticity (`> 0`). *)
    gx : real,  (* Green primary x chromaticity. *)
    gy : real,  (* Green primary y chromaticity (`> 0`). *)
    bx : real,  (* Blue primary x chromaticity. *)
    by : real   (* Blue primary y chromaticity (`> 0`). *)
  }

  (* Colorimetric interpretation of channel samples, orthogonal to `pixel_layout`. *)
  datatype color_space =
      SGray          (* Grayscale with IEC 61966-2-1 sRGB transfer curve. *)
    | LinearGray     (* Linear-light grayscale. *)
    | GrayGamma of real  (* Power-law grayscale with positive finite exponent `gamma`. *)
    | SRgb           (* IEC 61966-2-1 sRGB (D65). *)
    | LinearSRgb     (* Linear-light sRGB primaries (D65). *)
    | DisplayP3      (* Display P3 wide-gamut primaries (D65) with sRGB transfer curve. *)
    | LinearDisplayP3 (* Linear-light Display P3 primaries (D65). *)
    | AdobeRgb1998   (* Adobe RGB (1998) primaries (D65) with gamma `563/256`. *)
    | ProPhotoRgb    (* ROMM / ProPhoto RGB primaries (D50) with gamma `1.8` and slope `16`. *)
    | Rec709         (* ITU-R BT.709 primaries (D65) and transfer function. *)
    | Rec2020        (* ITU-R BT.2020 wide-gamut primaries (D65) and transfer function. *)
    | Rec2100Pq      (* ITU-R BT.2100 HDR with SMPTE ST 2084 PQ transfer (`203 cd/m^2 = 1.0`). *)
    | Rec2100Hlg     (* ITU-R BT.2100 HDR with ARIB STD-B67 HLG transfer. *)
    | CustomRgbChromaticities of {chromaticities : chromaticities, gamma : real} (* Custom RGB primaries with positive power-law `gamma`. *)
    | YCbCrBt601Full     (* Full-range ITU-R BT.601 / JFIF luma-chroma over sRGB. *)
    | YCbCrBt601Limited  (* Studio-range ITU-R BT.601 luma-chroma (`Y in [16,235]`, `C in [16,240]`). *)
    | YCbCrBt709Full     (* Full-range ITU-R BT.709 luma-chroma. *)
    | YCbCrBt2020Full    (* Full-range ITU-R BT.2020 luma-chroma. *)
    | DeviceCmyk         (* Device-dependent subtractive CMYK. *)
    | CieXyzD65          (* CIE 1931 XYZ tristimulus coordinates relative to D65. *)
    | CieXyzD50          (* CIE 1931 XYZ tristimulus coordinates relative to ICC D50. *)
    | CieLabD50          (* CIE L*a*b* coordinates relative to ICC D50. *)
    | Oklab              (* Perceptual Oklab coordinates (`L`, `a`, `b`). *)
    | IccProfile of {profile : Icc.profile, intent : Icc.rendering_intent} (* ICC v2.4/v4.4 profile-tagged color space. *)

  (* An axis-aligned integer pixel rectangle within an image grid. *)
  type rect = {
    x : int,       (* Left column index (`>= 0`). *)
    y : int,       (* Top row index (`>= 0`). *)
    width : int,   (* Rectangle width in pixels (`> 0`). *)
    height : int   (* Rectangle height in pixels (`> 0`). *)
  }

  (* Structured diagnostic categories carried by `ImageError`. *)
  datatype error_code =
      InvalidDimensions      (* Non-positive or overflowing image or rectangle dimensions. *)
    | InvalidStride          (* Row pitch is smaller than `width * bytesPerPixel layout`. *)
    | InvalidBufferSize      (* Backing buffer cannot cover the requested strided or compact region. *)
    | InvalidPalette         (* `Indexed8` palette length is not in `4..1024` or not a multiple of 4. *)
    | IncompatibleColorSpace (* Color space is invalid or incompatible with the pixel layout. *)
    | IncompatibleAlphaMode  (* Alpha mode requires an alpha-bearing layout or valid alpha mask. *)
    | OutOfBounds            (* Pixel coordinate, row, channel index, or subrectangle is out of range. *)

  (* Raised on invalid image dimensions, strides, buffers, palettes, metadata, or coordinates. *)
  exception ImageError of {code : error_code, message : string}

  (* ---- Geometry, layout, and metadata queries ---- *)

  (* `width img` returns the width of `img` in pixels.

     Example: `width (tabulate {width = 3, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 3` *)
  val width : t -> int

  (* `height img` returns the height of `img` in pixels.

     Example: `height (tabulate {width = 3, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 2` *)
  val height : t -> int

  (* `layout img` returns the packed `pixel_layout` of `img`.

     Example: `layout (tabulate {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated} (fn _ => (0.0, 0.0, 0.0, 1.0))) = Bgra8` *)
  val layout : t -> pixel_layout

  (* `colorSpace img` returns the `color_space` descriptor of `img`.

     Example: `case colorSpace (tabulate {width = 1, height = 1, layout = Rgb8, colorSpace = DisplayP3, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) of DisplayP3 => true | _ => false` *)
  val colorSpace : t -> color_space

  (* `alphaMode img` returns the `alpha_mode` of `img`.

     Example: `alphaMode (tabulate {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Premultiplied} (fn _ => (0.0, 0.0, 0.0, 1.0))) = Premultiplied` *)
  val alphaMode : t -> alpha_mode

  (* `pitch img` returns the byte stride between consecutive rows of `img`.

     Example: `pitch (tabulate {width = 4, height = 2, layout = Rgba8, colorSpace = SRgb, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0))) = 16` *)
  val pitch : t -> int

  (* `bytesPerPixel lay` returns the storage size in bytes of one pixel in `lay`.

     Example: `bytesPerPixel Rgba8 = 4 andalso bytesPerPixel Float32x4 = 16 andalso bytesPerPixel Float64x4 = 32` *)
  val bytesPerPixel : pixel_layout -> int

  (* `channelCount lay` returns the number of logical channels exposed by `lay`.

     Example: `channelCount Gray8 = 1 andalso channelCount Rgb16 = 3 andalso channelCount Bgra8 = 4` *)
  val channelCount : pixel_layout -> int

  (* `hasAlpha lay` is whether `lay` can represent a per-pixel alpha channel.

     Example: `hasAlpha Rgba8 andalso hasAlpha Bgra8 andalso not (hasAlpha Rgb8)` *)
  val hasAlpha : pixel_layout -> bool

  (* `isCompact img` is whether `img` has zero offset, minimal pitch, and exact byte length.

     Example: `let val img = tabulate {width = 4, height = 4, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.5, 0.5, 0.5, 1.0)) in isCompact img andalso not (isCompact (subimage (img, {x = 1, y = 1, width = 2, height = 2}))) end` *)
  val isCompact : t -> bool

  (* `isCompatibleColorSpace (lay, cs)` is whether `cs` is valid for layout `lay`.

     Example: `isCompatibleColorSpace (Gray8, SGray) andalso not (isCompatibleColorSpace (Gray8, SRgb)) andalso isCompatibleColorSpace (Float32x4, Oklab)` *)
  val isCompatibleColorSpace : pixel_layout * color_space -> bool

  (* ---- Raw strided and compact byte access ---- *)

  (* `fromBytes {width, height, layout, colorSpace, alpha, bytes}` constructs a compact image from raw pixel bytes.

     Validates dimensions, palette, color-space compatibility, alpha mode, and exact byte length.

     Raises: `ImageError` if any invariant is violated.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} in getRgba8 (img, 0, 0) = (0w10, 0w20, 0w30, 0w255) end` *)
  val fromBytes : {
    width : int, height : int, layout : pixel_layout,
    colorSpace : color_space, alpha : alpha_mode,
    bytes : Word8Vector.vector
  } -> t

  (* `fromStridedBytes {width, height, offset, pitch, layout, colorSpace, alpha, bytes}` builds an image view over a strided buffer.

     Validates `offset >= 0`, `pitch >= width * bytesPerPixel layout`, and overflow-safe buffer coverage without copying `bytes`.

     Raises: `ImageError` if any invariant is violated.

     Example: `let val v = Word8Vector.fromList [0w0, 0w10, 0w20, 0w99, 0w30, 0w40] val img = fromStridedBytes {width = 2, height = 2, offset = 1, pitch = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = v} in #1 (getRgba8 (img, 1, 1)) = 0w40 end` *)
  val fromStridedBytes : {
    width : int, height : int, offset : int, pitch : int,
    layout : pixel_layout, colorSpace : color_space, alpha : alpha_mode,
    bytes : Word8Vector.vector
  } -> t

  (* `rawBytes img` returns the underlying backing vector, starting byte `offset`, and row `pitch` in O(1) without copying.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} val r = rawBytes img in #offset r = 0 andalso #pitch r = 2 end` *)
  val rawBytes : t -> {bytes : Word8Vector.vector, offset : int, pitch : int}

  (* `toCompactBytes img` returns a tightly packed byte vector containing only the active pixels of `img`.

     Returns the backing vector directly in O(1) when `isCompact img` holds.

     Example: `let val img = fromStridedBytes {width = 2, height = 2, offset = 0, pitch = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w9, 0w3, 0w4, 0w9]} in Word8Vector.length (toCompactBytes img) = 4 end` *)
  val toCompactBytes : t -> Word8Vector.vector

  (* `rowSlice (img, y)` returns a zero-copy byte slice covering row `y` of `img`.

     Raises: `ImageError` (`OutOfBounds`) if `y < 0` or `y >= height img`.

     Example: `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} in Word8VectorSlice.sub (rowSlice (img, 1), 0) = 0w3 end` *)
  val rowSlice : t * int -> Word8VectorSlice.slice

  (* `copyToStrided img {bytes, offset, pitch}` copies every active row of `img` into a strided mutable byte array.

     Raises: `ImageError` if `pitch` or `bytes` cannot accommodate `img` at `offset`.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w7, 0w8]} val a = Word8Array.array (4, 0w0) val () = copyToStrided img {bytes = a, offset = 1, pitch = 2} in Word8Array.sub (a, 2) = 0w8 end` *)
  val copyToStrided : t -> {bytes : Word8Array.array, offset : int, pitch : int} -> unit

  (* `retagColorSpace cs img` returns a zero-copy view of `img` reinterpreted under color space `cs`.

     Raises: `ImageError` (`IncompatibleColorSpace`) if `cs` is incompatible with `layout img`.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} in case colorSpace (retagColorSpace LinearSRgb img) of LinearSRgb => true | _ => false end` *)
  val retagColorSpace : color_space -> t -> t

  (* ---- Pixel access and pure functional pixel traversal ---- *)

  (* `getRgba8 (img, x, y)` reads pixel `(x, y)` as 8-bit logical `(r, g, b, a)`.

     Decodes `Bgra8` from memory `(B, G, R, A)` into `(R, G, B, A)`, resolves `Indexed8` palette entries, scales 16-bit samples unbiasedly, and converts `Cmyk8`/`Cmyk16` via device CMYK.

     Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `img`.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated, bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]} in getRgba8 (img, 0, 0) = (0w10, 0w20, 0w30, 0w200) end` *)
  val getRgba8 : t * int * int -> Word8.word * Word8.word * Word8.word * Word8.word

  (* `getChannelsF64 (img, x, y)` reads pixel `(x, y)` as 4 double-precision channels `(c0, c1, c2, c3)`.

     Returns `(g, g, g, a)` for grayscale layouts, `(r, g, b, a)` for RGB/BGRA/Indexed8, `(c, m, y, k)` for CMYK, and exact stored floats for `Float32x4`/`Float64x4`.

     Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `img`.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w255]} val (g, _, _, a) = getChannelsF64 (img, 0, 0) in Real.== (g, 1.0) andalso Real.== (a, 1.0) end` *)
  val getChannelsF64 : t * int * int -> real * real * real * real

  (* `tabulate {width, height, layout, colorSpace, alpha} f` builds a compact image by evaluating `f (x, y)` across every pixel.

     For grayscale layouts, writes `c0` as luminance and `c3` as alpha; for `Bgra8`, encodes `(c2, c1, c0, c3)`.

     Raises: `ImageError` if the image descriptor is invalid.

     Example: `let val img = tabulate {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn (x, _) => if x = 0 then (0.0, 0.0, 0.0, 1.0) else (1.0, 1.0, 1.0, 1.0)) in #1 (getRgba8 (img, 1, 0)) = 0w255 end` *)
  val tabulate : {
    width : int, height : int, layout : pixel_layout,
    colorSpace : color_space, alpha : alpha_mode
  } -> (int * int -> real * real * real * real) -> t

  (* `mapPixels f img` applies `f` to every pixel's `(c0, c1, c2, c3)` tuple and returns a compact image with the same metadata.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w0]} val inv = mapPixels (fn (g, _, _, a) => (1.0 - g, 1.0 - g, 1.0 - g, a)) img in #1 (getRgba8 (inv, 0, 0)) = 0w255 end` *)
  val mapPixels : (real * real * real * real -> real * real * real * real) -> t -> t

  (* `foldPixels f init img` folds `f (x, y, channels, acc)` in row-major order over all pixels of `img`.

     Example: `let val img = tabulate {width = 2, height = 3, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn _ => (0.0, 0.0, 0.0, 1.0)) in foldPixels (fn (_, _, _, n) => n + 1) 0 img = 6 end` *)
  val foldPixels : (int * int * (real * real * real * real) * 'a -> 'a) -> 'a -> t -> 'a

  (* ---- Pure discrete lattice operations ---- *)

  (* `subimage (img, r)` returns an O(1) zero-copy strided view of rectangle `r` inside `img`.

     Raises: `ImageError` (`InvalidDimensions` or `OutOfBounds`) if `r` is non-positive or extends outside `img`.

     Example: `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val sub = subimage (img, {x = 1, y = 1, width = 1, height = 1}) in #1 (getRgba8 (sub, 0, 0)) = 0w4 end` *)
  val subimage : t * rect -> t

  (* `crop (img, r)` copies rectangle `r` of `img` into a fresh compact image.

     Raises: `ImageError` (`InvalidDimensions` or `OutOfBounds`) if `r` is non-positive or extends outside `img`.

     Example: `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val c = crop (img, {x = 1, y = 0, width = 1, height = 2}) in isCompact c andalso #1 (getRgba8 (c, 0, 1)) = 0w4 end` *)
  val crop : t * rect -> t

  (* `flipHorizontal img` mirrors `img` left-to-right losslessly on raw pixel bytes.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in #1 (getRgba8 (flipHorizontal img, 0, 0)) = 0w20 end` *)
  val flipHorizontal : t -> t

  (* `flipVertical img` mirrors `img` top-to-bottom losslessly on raw pixel bytes.

     Example: `let val img = fromBytes {width = 1, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} in #1 (getRgba8 (flipVertical img, 0, 0)) = 0w20 end` *)
  val flipVertical : t -> t

  (* `transpose img` swaps pixel rows and columns (`dst(x, y) = src(y, x)`), exchanging width and height.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val t = transpose img in width t = 1 andalso height t = 2 andalso #1 (getRgba8 (t, 0, 1)) = 0w20 end` *)
  val transpose : t -> t

  (* `rotate90 img` rotates `img` 90 degrees clockwise losslessly.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val r = rotate90 img in width r = 1 andalso height r = 2 andalso #1 (getRgba8 (r, 0, 0)) = 0w10 end` *)
  val rotate90 : t -> t

  (* `rotate180 img` rotates `img` 180 degrees losslessly.

     Example: `let val img = fromBytes {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} in #1 (getRgba8 (rotate180 img, 0, 0)) = 0w4 end` *)
  val rotate180 : t -> t

  (* `rotate270 img` rotates `img` 90 degrees counter-clockwise losslessly.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val r = rotate270 img in width r = 1 andalso height r = 2 andalso #1 (getRgba8 (r, 0, 0)) = 0w20 end` *)
  val rotate270 : t -> t

  (* `orientationFromExif tag` decodes an Exif Orientation tag integer `1..8`, returning `NONE` outside `1..8`.

     Example: `orientationFromExif 6 = SOME RightTop andalso orientationFromExif 0 = NONE` *)
  val orientationFromExif : int -> orientation option

  (* `orientationToExif ori` encodes an `orientation` as its Exif Orientation integer `1..8`.

     Example: `orientationToExif LeftBottom = 8` *)
  val orientationToExif : orientation -> int

  (* `applyOrientation (ori, img)` normalizes `img` from Exif orientation `ori` into canonical `TopLeft` orientation.

     Example: `let val img = fromBytes {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} in toCompactBytes (applyOrientation (TopRight, img)) = toCompactBytes (flipHorizontal img) end` *)
  val applyOrientation : orientation * t -> t

  (* `extractChannel (img, ch)` extracts logical channel `ch` (`0 .. channelCount - 1`) into a single-channel image.

     Produces `Gray8` for 8-bit layouts, `Gray16` for 16-bit layouts, and `Float32x4`/`Float64x4` with `LinearGray` for floating-point layouts.

     Raises: `ImageError` (`OutOfBounds`) if `ch` is negative or `>= channelCount (layout img)`.

     Example: `let val img = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} in #1 (getRgba8 (extractChannel (img, 1), 0, 0)) = 0w20 end` *)
  val extractChannel : t * int -> t

  (* `withAlpha (img, alphaImg)` attaches or replaces the alpha channel of `img` from a matching single-channel `alphaImg`.

     Upgrades `Gray8 -> GrayAlpha8`, `Gray16 -> GrayAlpha16`, `Rgb8/Indexed8 -> Rgba8`, `Rgb16 -> Rgba16`, and replaces alpha on `GrayAlpha*`/`Rgba*`/`Bgra8`/`Float*`, setting `Unassociated`.

     Raises: `ImageError` (`InvalidDimensions` or `IncompatibleAlphaMode`) if dimensions differ, `alphaImg` is not grayscale/float, or `img` is CMYK.

     Example: `let val rgb = fromBytes {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30]} val a = fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = LinearGray, alpha = Opaque, bytes = Word8Vector.fromList [0w128]} in getRgba8 (withAlpha (rgb, a), 0, 0) = (0w10, 0w20, 0w30, 0w128) end` *)
  val withAlpha : t * t -> t

  (* `stripAlpha img` removes the alpha channel and returns an `Opaque` image.

     Maps `GrayAlpha8 -> Gray8`, `GrayAlpha16 -> Gray16`, `Rgba8/Bgra8/Indexed8 -> Rgb8`, `Rgba16 -> Rgb16`, and sets alpha to `1.0` on `Float32x4`/`Float64x4`.

     Example: `let val rgba = fromBytes {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w128]} val s = stripAlpha rgba in layout s = Rgb8 andalso alphaMode s = Opaque end` *)
  val stripAlpha : t -> t

  (* ---- Scoped mutable pixel buffer ---- *)

  (* Scoped mutable pixel buffer backed by `Word8Array.array` for in-place generation and codec decoding. *)
  structure Buffer :
  sig
    (* A mutable, compactly packed pixel buffer. *)
    type buffer

    (* `create {width, height, layout, colorSpace, alpha}` allocates a zero-initialized mutable pixel buffer.

       Raises: `ImageError` if any image descriptor invariant is violated.

       Example: `width (create {width = 3, height = 2, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated}) = 3` *)
    val create : {
      width : int, height : int, layout : pixel_layout,
      colorSpace : color_space, alpha : alpha_mode
    } -> buffer

    (* `fromImage img` copies the active pixels of `img` into a new compact mutable buffer.

       Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque, bytes = Word8Vector.fromList [0w42]} in #1 (getRgba8 (fromImage img, 0, 0)) = 0w42 end` *)
    val fromImage : t -> buffer

    (* `withBuffer spec f` allocates a zero-initialized mutable pixel buffer for `spec`, passes it to `f`, and returns the resulting immutable compact `Image.t`.

       Raises: `ImageError` if any image descriptor invariant is violated.

       Example: `let val img = withBuffer {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} (fn b => setRgba8 (b, 0, 0, (0w99, 0w99, 0w99, 0w255))) in #1 (Image.getRgba8 (img, 0, 0)) = 0w99 end` *)
    val withBuffer : {
      width : int, height : int, layout : pixel_layout,
      colorSpace : color_space, alpha : alpha_mode
    } -> (buffer -> unit) -> t

    (* `snapshot buf` copies `buf` into an immutable `Image.t` while keeping `buf` usable for further writes.

       Example: `let val b = create {width = 1, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} val () = setRgba8 (b, 0, 0, (0w10, 0w10, 0w10, 0w255)) val s = snapshot b val () = setRgba8 (b, 0, 0, (0w20, 0w20, 0w20, 0w255)) in #1 (Image.getRgba8 (s, 0, 0)) = 0w10 end` *)
    val snapshot : buffer -> t

    (* `width buf` returns the width of `buf` in pixels.

       Example: `width (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 5` *)
    val width : buffer -> int

    (* `height buf` returns the height of `buf` in pixels.

       Example: `height (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 2` *)
    val height : buffer -> int

    (* `pitch buf` returns the byte stride of one row of `buf`.

       Example: `pitch (create {width = 5, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) = 15` *)
    val pitch : buffer -> int

    (* `layout buf` returns the `pixel_layout` of `buf`.

       Example: `layout (create {width = 1, height = 1, layout = Rgb16, colorSpace = SRgb, alpha = Opaque}) = Rgb16` *)
    val layout : buffer -> pixel_layout

    (* `colorSpace buf` returns the `color_space` of `buf`.

       Example: `case colorSpace (create {width = 1, height = 1, layout = Rgb8, colorSpace = SRgb, alpha = Opaque}) of SRgb => true | _ => false` *)
    val colorSpace : buffer -> color_space

    (* `alphaMode buf` returns the `alpha_mode` of `buf`.

       Example: `alphaMode (create {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Premultiplied}) = Premultiplied` *)
    val alphaMode : buffer -> alpha_mode

    (* `rawArray buf` returns the mutable backing `Word8Array.array`, byte `offset`, and row `pitch` in O(1).

       Example: `let val b = create {width = 2, height = 1, layout = Gray8, colorSpace = SGray, alpha = Opaque} val r = rawArray b in #offset r = 0 andalso #pitch r = 2 end` *)
    val rawArray : buffer -> {bytes : Word8Array.array, offset : int, pitch : int}

    (* `getRgba8 (buf, x, y)` reads pixel `(x, y)` of `buf` as logical 8-bit `(r, g, b, a)`.

       Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `buf`.

       Example: `let val b = create {width = 1, height = 1, layout = Rgba8, colorSpace = SRgb, alpha = Unassociated} in getRgba8 (b, 0, 0) = (0w0, 0w0, 0w0, 0w0) end` *)
    val getRgba8 : buffer * int * int -> Word8.word * Word8.word * Word8.word * Word8.word

    (* `setRgba8 (buf, x, y, rgba)` writes logical 8-bit `(r, g, b, a)` to pixel `(x, y)` of `buf`.

       Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `buf`.

       Example: `let val b = create {width = 1, height = 1, layout = Bgra8, colorSpace = SRgb, alpha = Unassociated} val () = setRgba8 (b, 0, 0, (0w10, 0w20, 0w30, 0w40)) in getRgba8 (b, 0, 0) = (0w10, 0w20, 0w30, 0w40) end` *)
    val setRgba8 : buffer * int * int * (Word8.word * Word8.word * Word8.word * Word8.word) -> unit

    (* `getChannelsF64 (buf, x, y)` reads pixel `(x, y)` of `buf` as 4 double-precision channels.

       Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `buf`.

       Example: `let val b = create {width = 1, height = 1, layout = Float64x4, colorSpace = CieXyzD50, alpha = Unassociated} val () = setChannelsF64 (b, 0, 0, (0.25, 0.5, 0.75, 1.0)) val (x, _, _, _) = getChannelsF64 (b, 0, 0) in Real.== (x, 0.25) end` *)
    val getChannelsF64 : buffer * int * int -> real * real * real * real

    (* `setChannelsF64 (buf, x, y, chs)` writes 4 double-precision channels `(c0, c1, c2, c3)` to pixel `(x, y)`.

       Raises: `ImageError` (`OutOfBounds`) if `(x, y)` lies outside `buf`.

       Example: `let val b = create {width = 1, height = 1, layout = GrayAlpha8, colorSpace = SGray, alpha = Unassociated} val () = setChannelsF64 (b, 0, 0, (1.0, 0.0, 0.0, 0.0)) in getRgba8 (b, 0, 0) = (0w255, 0w255, 0w255, 0w0) end` *)
    val setChannelsF64 : buffer * int * int * (real * real * real * real) -> unit

    (* `fill (buf, chs)` fills every pixel of `buf` with the 4-channel tuple `chs`.

       Example: `let val b = create {width = 2, height = 2, layout = Rgb8, colorSpace = SRgb, alpha = Opaque} val () = fill (b, (1.0, 0.0, 0.0, 1.0)) in getRgba8 (b, 1, 1) = (0w255, 0w0, 0w0, 0w255) end` *)
    val fill : buffer * (real * real * real * real) -> unit

    (* `copyRowFrom (buf, y, slice)` overwrites row `y` of `buf` from a byte slice of length `pitch buf`.

       Raises: `ImageError` (`OutOfBounds` or `InvalidBufferSize`) if `y` is out of range or `slice` length differs from `pitch buf`.

       Example: `let val b = create {width = 2, height = 2, layout = Gray8, colorSpace = SGray, alpha = Opaque} val row = Word8VectorSlice.full (Word8Vector.fromList [0w5, 0w6]) val () = copyRowFrom (b, 1, row) in #1 (getRgba8 (b, 1, 1)) = 0w6 end` *)
    val copyRowFrom : buffer * int * Word8VectorSlice.slice -> unit
  end
end
