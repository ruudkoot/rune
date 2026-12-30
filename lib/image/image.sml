(* In-memory raster image containers, scoped mutable pixel buffers, and
   lossless discrete lattice operations (docs/plans/lib/image.md, M3). *)

(* Implements: IMAGE *)
structure Image :> IMAGE =
struct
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

  datatype alpha_mode = Opaque | Unassociated | Premultiplied

  datatype orientation =
      TopLeft
    | TopRight
    | BottomRight
    | BottomLeft
    | LeftTop
    | RightTop
    | RightBottom
    | LeftBottom

  type chromaticities = {
    wx : real, wy : real,
    rx : real, ry : real,
    gx : real, gy : real,
    bx : real, by : real
  }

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

  type rect = {x : int, y : int, width : int, height : int}

  datatype error_code =
      InvalidDimensions
    | InvalidStride
    | InvalidBufferSize
    | InvalidPalette
    | IncompatibleColorSpace
    | IncompatibleAlphaMode
    | OutOfBounds

  exception ImageError of {code : error_code, message : string}

  type t = {
    width : int,
    height : int,
    offset : int,
    pitch : int,
    layout : pixel_layout,
    colorSpace : color_space,
    alpha : alpha_mode,
    bytes : Word8Vector.vector
  }

  fun fail (code : error_code, msg : string) =
    raise ImageError {code = code, message = msg}

  (* ---- Layout metadata ---- *)

  fun bytesPerPixel lay =
    case lay of
      Gray8 => 1
    | GrayAlpha8 => 2
    | Rgb8 => 3
    | Rgba8 => 4
    | Bgra8 => 4
    | Cmyk8 => 4
    | Indexed8 _ => 1
    | Gray16 => 2
    | GrayAlpha16 => 4
    | Rgb16 => 6
    | Rgba16 => 8
    | Cmyk16 => 8
    | Float32x4 => 16
    | Float64x4 => 32

  fun channelCount lay =
    case lay of
      Gray8 => 1
    | GrayAlpha8 => 2
    | Rgb8 => 3
    | Rgba8 => 4
    | Bgra8 => 4
    | Cmyk8 => 4
    | Indexed8 _ => 4
    | Gray16 => 1
    | GrayAlpha16 => 2
    | Rgb16 => 3
    | Rgba16 => 4
    | Cmyk16 => 4
    | Float32x4 => 4
    | Float64x4 => 4

  fun hasAlpha lay =
    case lay of
      GrayAlpha8 => true
    | Rgba8 => true
    | Bgra8 => true
    | Indexed8 _ => true
    | GrayAlpha16 => true
    | Rgba16 => true
    | Float32x4 => true
    | Float64x4 => true
    | _ => false

  fun width (img : t) = #width img
  fun height (img : t) = #height img
  fun layout (img : t) = #layout img
  fun colorSpace (img : t) = #colorSpace img
  fun alphaMode (img : t) = #alpha img
  fun pitch (img : t) = #pitch img

  fun isCompact (img : t) : bool =
    let
      val rowBytes = #width img * bytesPerPixel (#layout img)
    in
      #offset img = 0
      andalso #pitch img = rowBytes
      andalso Word8Vector.length (#bytes img) = #height img * rowBytes
    end

  (* ---- Validation helpers ---- *)

  fun validGamma (g : real) : bool =
    Real.isFinite g andalso g > 0.0

  fun validChromaticities ({wx, wy, rx, ry, gx, gy, bx, by} : chromaticities) : bool =
    Real.isFinite wx andalso Real.isFinite wy andalso wy > 0.0
    andalso Real.isFinite rx andalso Real.isFinite ry andalso ry > 0.0
    andalso Real.isFinite gx andalso Real.isFinite gy andalso gy > 0.0
    andalso Real.isFinite bx andalso Real.isFinite by andalso by > 0.0
    andalso
    let
      val xr = rx / ry
      val zr = (1.0 - rx - ry) / ry
      val xg = gx / gy
      val zg = (1.0 - gx - gy) / gy
      val xb = bx / by
      val zb = (1.0 - bx - by) / by
      val det = xr * (zb - zg) - xg * (zb - zr) + xb * (zg - zr)
    in
      Real.isFinite det andalso Real.abs det > 1e~12
    end

  fun isRgbSpace (cs : color_space) : bool =
    case cs of
      SRgb => true
    | LinearSRgb => true
    | DisplayP3 => true
    | LinearDisplayP3 => true
    | AdobeRgb1998 => true
    | ProPhotoRgb => true
    | Rec709 => true
    | Rec2020 => true
    | Rec2100Pq => true
    | Rec2100Hlg => true
    | CustomRgbChromaticities {chromaticities, gamma} =>
        validGamma gamma andalso validChromaticities chromaticities
    | _ => false

  fun isYCbCrSpace (cs : color_space) : bool =
    case cs of
      YCbCrBt601Full => true
    | YCbCrBt601Limited => true
    | YCbCrBt709Full => true
    | YCbCrBt2020Full => true
    | _ => false

  fun isCompatibleColorSpace (lay : pixel_layout, cs : color_space) : bool =
    case lay of
      Gray8 =>
        (case cs of
           SGray => true
         | LinearGray => true
         | GrayGamma g => validGamma g
         | IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
         | _ => false)
    | GrayAlpha8 => isCompatibleColorSpace (Gray8, cs)
    | Gray16 => isCompatibleColorSpace (Gray8, cs)
    | GrayAlpha16 => isCompatibleColorSpace (Gray8, cs)
    | Rgb8 =>
        isRgbSpace cs
        orelse isYCbCrSpace cs
        orelse (case cs of
                  IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Rgb
                | _ => false)
    | Rgba8 => isCompatibleColorSpace (Rgb8, cs)
    | Rgb16 => isCompatibleColorSpace (Rgb8, cs)
    | Rgba16 => isCompatibleColorSpace (Rgb8, cs)
    | Bgra8 =>
        isRgbSpace cs
        orelse (case cs of
                  IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Rgb
                | _ => false)
    | Indexed8 _ => isCompatibleColorSpace (Bgra8, cs)
    | Cmyk8 =>
        (case cs of
           DeviceCmyk => true
         | IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
         | _ => false)
    | Cmyk16 => isCompatibleColorSpace (Cmyk8, cs)
    | Float32x4 =>
        (case cs of
           GrayGamma g => validGamma g
         | CustomRgbChromaticities {chromaticities, gamma} =>
             validGamma gamma andalso validChromaticities chromaticities
         | _ => true)
    | Float64x4 => isCompatibleColorSpace (Float32x4, cs)

  fun validatePalette (lay : pixel_layout) : unit =
    case lay of
      Indexed8 pal =>
        let
          val n = Word8Vector.length pal
        in
          if n < 4 orelse n > 1024 orelse n mod 4 <> 0 then
            fail (InvalidPalette,
                  "Indexed8 palette must contain 4..1024 bytes divisible by 4")
          else ()
        end
    | _ => ()

  fun validateAlpha (lay : pixel_layout, a : alpha_mode) : unit =
    case a of
      Opaque => ()
    | Unassociated =>
        if hasAlpha lay then ()
        else fail (IncompatibleAlphaMode,
                   "Unassociated alpha requires an alpha-capable pixel layout")
    | Premultiplied =>
        if hasAlpha lay then ()
        else fail (IncompatibleAlphaMode,
                   "Premultiplied alpha requires an alpha-capable pixel layout")

  fun validateDescriptor {width = w, height = h, layout = lay,
                          colorSpace = cs, alpha = a} : int =
    let
      val bpp = bytesPerPixel lay
      val rowBytes =
        case ImagePack.safeRowBytes (w, h, bpp) of
          SOME rb => rb
        | NONE => fail (InvalidDimensions, "image dimensions must be positive and non-overflowing")
      val () = validatePalette lay
      val () =
        if isCompatibleColorSpace (lay, cs) then ()
        else fail (IncompatibleColorSpace, "color space is incompatible with pixel layout")
      val () = validateAlpha (lay, a)
    in
      rowBytes
    end

  fun checkCoord (w : int, h : int, x : int, y : int) : unit =
    if x < 0 orelse x >= w orelse y < 0 orelse y >= h then
      fail (OutOfBounds, "pixel coordinate out of bounds")
    else ()

  (* ---- Constructors and raw access ---- *)

  fun fromStridedBytes {width = w, height = h, offset = off, pitch = p,
                        layout = lay, colorSpace = cs, alpha = a,
                        bytes = v} : t =
    let
      val rowBytes = validateDescriptor {
        width = w, height = h, layout = lay, colorSpace = cs, alpha = a
      }
      val () =
        if p < rowBytes then
          fail (InvalidStride, "row pitch is smaller than width * bytesPerPixel")
        else ()
      val () =
        if ImagePack.validStridedBounds {
             height = h, rowBytes = rowBytes, offset = off, pitch = p,
             byteLen = Word8Vector.length v
           }
        then ()
        else fail (InvalidBufferSize, "backing buffer is too small for strided image")
    in
      {width = w, height = h, offset = off, pitch = p,
       layout = lay, colorSpace = cs, alpha = a, bytes = v}
    end

  fun fromBytes {width = w, height = h, layout = lay,
                 colorSpace = cs, alpha = a, bytes = v} : t =
    let
      val rowBytes = validateDescriptor {
        width = w, height = h, layout = lay, colorSpace = cs, alpha = a
      }
      val expected =
        case ImagePack.safeCompactBytes (h, rowBytes) of
          SOME n => n
        | NONE => fail (InvalidDimensions, "image byte size overflows integer range")
      val () =
        if Word8Vector.length v = expected then ()
        else fail (InvalidBufferSize, "compact byte buffer length does not match image size")
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = lay, colorSpace = cs, alpha = a, bytes = v}
    end

  fun rawBytes (img : t) =
    {bytes = #bytes img, offset = #offset img, pitch = #pitch img}

  fun rowSlice (img : t, y : int) : Word8VectorSlice.slice =
    if y < 0 orelse y >= #height img then
      fail (OutOfBounds, "row index out of bounds")
    else
      let
        val rowBytes = #width img * bytesPerPixel (#layout img)
      in
        Word8VectorSlice.slice (#bytes img, #offset img + y * #pitch img, SOME rowBytes)
      end

  fun copyToStrided (img : t) {bytes = dst, offset = dstOff, pitch = dstPitch} : unit =
    let
      val rowBytes = #width img * bytesPerPixel (#layout img)
      val () =
        if dstPitch < rowBytes then
          fail (InvalidStride, "destination pitch is smaller than row byte width")
        else ()
      val () =
        if ImagePack.validStridedBounds {
             height = #height img, rowBytes = rowBytes,
             offset = dstOff, pitch = dstPitch,
             byteLen = Word8Array.length dst
           }
        then ()
        else fail (InvalidBufferSize, "destination array cannot fit strided image")
    in
      ImagePack.copyStridedRows {
        src = #bytes img,
        srcOff = #offset img,
        srcPitch = #pitch img,
        dst = dst,
        dstOff = dstOff,
        dstPitch = dstPitch,
        rowBytes = rowBytes,
        height = #height img
      }
    end

  fun toCompactBytes (img : t) : Word8Vector.vector =
    if isCompact img then #bytes img
    else
      let
        val rowBytes = #width img * bytesPerPixel (#layout img)
        val total = #height img * rowBytes
        val arr = Word8Array.array (total, 0w0)
        val () = ImagePack.copyStridedRows {
          src = #bytes img,
          srcOff = #offset img,
          srcPitch = #pitch img,
          dst = arr,
          dstOff = 0,
          dstPitch = rowBytes,
          rowBytes = rowBytes,
          height = #height img
        }
      in
        Word8Array.vector arr
      end

  fun retagColorSpace (cs : color_space) (img : t) : t =
    if not (isCompatibleColorSpace (#layout img, cs)) then
      fail (IncompatibleColorSpace, "retagColorSpace: color space is incompatible with layout")
    else
      {width = #width img, height = #height img,
       offset = #offset img, pitch = #pitch img,
       layout = #layout img, colorSpace = cs,
       alpha = #alpha img, bytes = #bytes img}

  (* ---- Packed pixel readers/writers (vector & array) ---- *)

  fun readRgba8Vec (lay : pixel_layout, v : Word8Vector.vector, off : int)
      : Word8.word * Word8.word * Word8.word * Word8.word =
    case lay of
      Gray8 =>
        let val g = Word8Vector.sub (v, off)
        in (g, g, g, 0w255) end
    | GrayAlpha8 =>
        let
          val g = Word8Vector.sub (v, off)
          val a = Word8Vector.sub (v, off + 1)
        in
          (g, g, g, a)
        end
    | Rgb8 =>
        (Word8Vector.sub (v, off),
         Word8Vector.sub (v, off + 1),
         Word8Vector.sub (v, off + 2),
         0w255)
    | Rgba8 =>
        (Word8Vector.sub (v, off),
         Word8Vector.sub (v, off + 1),
         Word8Vector.sub (v, off + 2),
         Word8Vector.sub (v, off + 3))
    | Bgra8 =>
        (Word8Vector.sub (v, off + 2),
         Word8Vector.sub (v, off + 1),
         Word8Vector.sub (v, off),
         Word8Vector.sub (v, off + 3))
    | Cmyk8 =>
        ImagePack.cmyk8ToRgba8 (
          ImagePack.u8Vec (v, off),
          ImagePack.u8Vec (v, off + 1),
          ImagePack.u8Vec (v, off + 2),
          ImagePack.u8Vec (v, off + 3))
    | Indexed8 pal =>
        ImagePack.paletteEntry (pal, ImagePack.u8Vec (v, off))
    | Gray16 =>
        let val g = ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off))
        in (g, g, g, 0w255) end
    | GrayAlpha16 =>
        let
          val g = ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off))
          val a = ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 2))
        in
          (g, g, g, a)
        end
    | Rgb16 =>
        (ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off)),
         ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 2)),
         ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 4)),
         0w255)
    | Rgba16 =>
        (ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off)),
         ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 2)),
         ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 4)),
         ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off + 6)))
    | Cmyk16 =>
        ImagePack.cmyk8ToRgba8 (
          ImagePack.u16ToU8Int (ImagePack.readU16LeVec (v, off)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeVec (v, off + 2)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeVec (v, off + 4)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeVec (v, off + 6)))
    | Float32x4 =>
        (ImagePack.f64ToU8 (ImagePack.readF32LeVec (v, off)),
         ImagePack.f64ToU8 (ImagePack.readF32LeVec (v, off + 4)),
         ImagePack.f64ToU8 (ImagePack.readF32LeVec (v, off + 8)),
         ImagePack.f64ToU8 (ImagePack.readF32LeVec (v, off + 12)))
    | Float64x4 =>
        (ImagePack.f64ToU8 (ImagePack.readF64LeVec (v, off)),
         ImagePack.f64ToU8 (ImagePack.readF64LeVec (v, off + 8)),
         ImagePack.f64ToU8 (ImagePack.readF64LeVec (v, off + 16)),
         ImagePack.f64ToU8 (ImagePack.readF64LeVec (v, off + 24)))

  fun readRgba8Arr (lay : pixel_layout, a : Word8Array.array, off : int)
      : Word8.word * Word8.word * Word8.word * Word8.word =
    case lay of
      Gray8 =>
        let val g = Word8Array.sub (a, off)
        in (g, g, g, 0w255) end
    | GrayAlpha8 =>
        let
          val g = Word8Array.sub (a, off)
          val al = Word8Array.sub (a, off + 1)
        in
          (g, g, g, al)
        end
    | Rgb8 =>
        (Word8Array.sub (a, off),
         Word8Array.sub (a, off + 1),
         Word8Array.sub (a, off + 2),
         0w255)
    | Rgba8 =>
        (Word8Array.sub (a, off),
         Word8Array.sub (a, off + 1),
         Word8Array.sub (a, off + 2),
         Word8Array.sub (a, off + 3))
    | Bgra8 =>
        (Word8Array.sub (a, off + 2),
         Word8Array.sub (a, off + 1),
         Word8Array.sub (a, off),
         Word8Array.sub (a, off + 3))
    | Cmyk8 =>
        ImagePack.cmyk8ToRgba8 (
          ImagePack.u8Arr (a, off),
          ImagePack.u8Arr (a, off + 1),
          ImagePack.u8Arr (a, off + 2),
          ImagePack.u8Arr (a, off + 3))
    | Indexed8 pal =>
        ImagePack.paletteEntry (pal, ImagePack.u8Arr (a, off))
    | Gray16 =>
        let val g = ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off))
        in (g, g, g, 0w255) end
    | GrayAlpha16 =>
        let
          val g = ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off))
          val al = ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 2))
        in
          (g, g, g, al)
        end
    | Rgb16 =>
        (ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off)),
         ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 2)),
         ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 4)),
         0w255)
    | Rgba16 =>
        (ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off)),
         ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 2)),
         ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 4)),
         ImagePack.u16ToU8 (ImagePack.readU16LeArr (a, off + 6)))
    | Cmyk16 =>
        ImagePack.cmyk8ToRgba8 (
          ImagePack.u16ToU8Int (ImagePack.readU16LeArr (a, off)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeArr (a, off + 2)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeArr (a, off + 4)),
          ImagePack.u16ToU8Int (ImagePack.readU16LeArr (a, off + 6)))
    | Float32x4 =>
        (ImagePack.f64ToU8 (ImagePack.readF32LeArr (a, off)),
         ImagePack.f64ToU8 (ImagePack.readF32LeArr (a, off + 4)),
         ImagePack.f64ToU8 (ImagePack.readF32LeArr (a, off + 8)),
         ImagePack.f64ToU8 (ImagePack.readF32LeArr (a, off + 12)))
    | Float64x4 =>
        (ImagePack.f64ToU8 (ImagePack.readF64LeArr (a, off)),
         ImagePack.f64ToU8 (ImagePack.readF64LeArr (a, off + 8)),
         ImagePack.f64ToU8 (ImagePack.readF64LeArr (a, off + 16)),
         ImagePack.f64ToU8 (ImagePack.readF64LeArr (a, off + 24)))

  fun writeRgba8Arr (lay : pixel_layout, arr : Word8Array.array, off : int,
                     (r, g, b, a) : Word8.word * Word8.word * Word8.word * Word8.word) : unit =
    case lay of
      Gray8 => Word8Array.update (arr, off, r)
    | GrayAlpha8 =>
        (Word8Array.update (arr, off, r);
         Word8Array.update (arr, off + 1, a))
    | Rgb8 =>
        (Word8Array.update (arr, off, r);
         Word8Array.update (arr, off + 1, g);
         Word8Array.update (arr, off + 2, b))
    | Rgba8 =>
        (Word8Array.update (arr, off, r);
         Word8Array.update (arr, off + 1, g);
         Word8Array.update (arr, off + 2, b);
         Word8Array.update (arr, off + 3, a))
    | Bgra8 =>
        (Word8Array.update (arr, off, b);
         Word8Array.update (arr, off + 1, g);
         Word8Array.update (arr, off + 2, r);
         Word8Array.update (arr, off + 3, a))
    | Cmyk8 =>
        let
          val (c, m, y, k) =
            ImagePack.rgb8ToCmyk8 (Word8.toInt r, Word8.toInt g, Word8.toInt b)
        in
          Word8Array.update (arr, off, Word8.fromInt c);
          Word8Array.update (arr, off + 1, Word8.fromInt m);
          Word8Array.update (arr, off + 2, Word8.fromInt y);
          Word8Array.update (arr, off + 3, Word8.fromInt k)
        end
    | Indexed8 pal =>
        Word8Array.update (arr, off,
          ImagePack.nearestPaletteIndex (pal,
            Word8.toInt r, Word8.toInt g, Word8.toInt b, Word8.toInt a))
    | Gray16 =>
        ImagePack.writeU16LeArr (arr, off, ImagePack.u8ToU16Int (Word8.toInt r))
    | GrayAlpha16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.u8ToU16Int (Word8.toInt r));
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.u8ToU16Int (Word8.toInt a)))
    | Rgb16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.u8ToU16Int (Word8.toInt r));
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.u8ToU16Int (Word8.toInt g));
         ImagePack.writeU16LeArr (arr, off + 4, ImagePack.u8ToU16Int (Word8.toInt b)))
    | Rgba16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.u8ToU16Int (Word8.toInt r));
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.u8ToU16Int (Word8.toInt g));
         ImagePack.writeU16LeArr (arr, off + 4, ImagePack.u8ToU16Int (Word8.toInt b));
         ImagePack.writeU16LeArr (arr, off + 6, ImagePack.u8ToU16Int (Word8.toInt a)))
    | Cmyk16 =>
        let
          val (c, m, y, k) =
            ImagePack.rgb8ToCmyk8 (Word8.toInt r, Word8.toInt g, Word8.toInt b)
        in
          ImagePack.writeU16LeArr (arr, off, ImagePack.u8ToU16Int c);
          ImagePack.writeU16LeArr (arr, off + 2, ImagePack.u8ToU16Int m);
          ImagePack.writeU16LeArr (arr, off + 4, ImagePack.u8ToU16Int y);
          ImagePack.writeU16LeArr (arr, off + 6, ImagePack.u8ToU16Int k)
        end
    | Float32x4 =>
        (ImagePack.writeF32LeArr (arr, off, Real.fromInt (Word8.toInt r) / 255.0);
         ImagePack.writeF32LeArr (arr, off + 4, Real.fromInt (Word8.toInt g) / 255.0);
         ImagePack.writeF32LeArr (arr, off + 8, Real.fromInt (Word8.toInt b) / 255.0);
         ImagePack.writeF32LeArr (arr, off + 12, Real.fromInt (Word8.toInt a) / 255.0))
    | Float64x4 =>
        (ImagePack.writeF64LeArr (arr, off, Real.fromInt (Word8.toInt r) / 255.0);
         ImagePack.writeF64LeArr (arr, off + 8, Real.fromInt (Word8.toInt g) / 255.0);
         ImagePack.writeF64LeArr (arr, off + 16, Real.fromInt (Word8.toInt b) / 255.0);
         ImagePack.writeF64LeArr (arr, off + 24, Real.fromInt (Word8.toInt a) / 255.0))

  val inv255 : real = 1.0 / 255.0
  val inv65535 : real = 1.0 / 65535.0

  fun readChannelsF64Vec (lay : pixel_layout, v : Word8Vector.vector, off : int)
      : real * real * real * real =
    case lay of
      Gray8 =>
        let val g = Real.fromInt (ImagePack.u8Vec (v, off)) * inv255
        in (g, g, g, 1.0) end
    | GrayAlpha8 =>
        let
          val g = Real.fromInt (ImagePack.u8Vec (v, off)) * inv255
          val a = Real.fromInt (ImagePack.u8Vec (v, off + 1)) * inv255
        in
          (g, g, g, a)
        end
    | Rgb8 =>
        (Real.fromInt (ImagePack.u8Vec (v, off)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 2)) * inv255,
         1.0)
    | Rgba8 =>
        (Real.fromInt (ImagePack.u8Vec (v, off)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 3)) * inv255)
    | Bgra8 =>
        (Real.fromInt (ImagePack.u8Vec (v, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 3)) * inv255)
    | Cmyk8 =>
        (Real.fromInt (ImagePack.u8Vec (v, off)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Vec (v, off + 3)) * inv255)
    | Indexed8 pal =>
        let
          val (r, g, b, a) = ImagePack.paletteEntry (pal, ImagePack.u8Vec (v, off))
        in
          (Real.fromInt (Word8.toInt r) * inv255,
           Real.fromInt (Word8.toInt g) * inv255,
           Real.fromInt (Word8.toInt b) * inv255,
           Real.fromInt (Word8.toInt a) * inv255)
        end
    | Gray16 =>
        let val g = Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535
        in (g, g, g, 1.0) end
    | GrayAlpha16 =>
        let
          val g = Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535
          val a = Real.fromInt (ImagePack.readU16LeVec (v, off + 2)) * inv65535
        in
          (g, g, g, a)
        end
    | Rgb16 =>
        (Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 4)) * inv65535,
         1.0)
    | Rgba16 =>
        (Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 4)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 6)) * inv65535)
    | Cmyk16 =>
        (Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 4)) * inv65535,
         Real.fromInt (ImagePack.readU16LeVec (v, off + 6)) * inv65535)
    | Float32x4 =>
        (ImagePack.readF32LeVec (v, off),
         ImagePack.readF32LeVec (v, off + 4),
         ImagePack.readF32LeVec (v, off + 8),
         ImagePack.readF32LeVec (v, off + 12))
    | Float64x4 =>
        (ImagePack.readF64LeVec (v, off),
         ImagePack.readF64LeVec (v, off + 8),
         ImagePack.readF64LeVec (v, off + 16),
         ImagePack.readF64LeVec (v, off + 24))

  fun readChannelsF64Arr (lay : pixel_layout, a : Word8Array.array, off : int)
      : real * real * real * real =
    case lay of
      Gray8 =>
        let val g = Real.fromInt (ImagePack.u8Arr (a, off)) * inv255
        in (g, g, g, 1.0) end
    | GrayAlpha8 =>
        let
          val g = Real.fromInt (ImagePack.u8Arr (a, off)) * inv255
          val al = Real.fromInt (ImagePack.u8Arr (a, off + 1)) * inv255
        in
          (g, g, g, al)
        end
    | Rgb8 =>
        (Real.fromInt (ImagePack.u8Arr (a, off)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 2)) * inv255,
         1.0)
    | Rgba8 =>
        (Real.fromInt (ImagePack.u8Arr (a, off)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 3)) * inv255)
    | Bgra8 =>
        (Real.fromInt (ImagePack.u8Arr (a, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 3)) * inv255)
    | Cmyk8 =>
        (Real.fromInt (ImagePack.u8Arr (a, off)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 1)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 2)) * inv255,
         Real.fromInt (ImagePack.u8Arr (a, off + 3)) * inv255)
    | Indexed8 pal =>
        let
          val (r, g, b, al) = ImagePack.paletteEntry (pal, ImagePack.u8Arr (a, off))
        in
          (Real.fromInt (Word8.toInt r) * inv255,
           Real.fromInt (Word8.toInt g) * inv255,
           Real.fromInt (Word8.toInt b) * inv255,
           Real.fromInt (Word8.toInt al) * inv255)
        end
    | Gray16 =>
        let val g = Real.fromInt (ImagePack.readU16LeArr (a, off)) * inv65535
        in (g, g, g, 1.0) end
    | GrayAlpha16 =>
        let
          val g = Real.fromInt (ImagePack.readU16LeArr (a, off)) * inv65535
          val al = Real.fromInt (ImagePack.readU16LeArr (a, off + 2)) * inv65535
        in
          (g, g, g, al)
        end
    | Rgb16 =>
        (Real.fromInt (ImagePack.readU16LeArr (a, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 4)) * inv65535,
         1.0)
    | Rgba16 =>
        (Real.fromInt (ImagePack.readU16LeArr (a, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 4)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 6)) * inv65535)
    | Cmyk16 =>
        (Real.fromInt (ImagePack.readU16LeArr (a, off)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 2)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 4)) * inv65535,
         Real.fromInt (ImagePack.readU16LeArr (a, off + 6)) * inv65535)
    | Float32x4 =>
        (ImagePack.readF32LeArr (a, off),
         ImagePack.readF32LeArr (a, off + 4),
         ImagePack.readF32LeArr (a, off + 8),
         ImagePack.readF32LeArr (a, off + 12))
    | Float64x4 =>
        (ImagePack.readF64LeArr (a, off),
         ImagePack.readF64LeArr (a, off + 8),
         ImagePack.readF64LeArr (a, off + 16),
         ImagePack.readF64LeArr (a, off + 24))

  fun writeChannelsF64Arr (lay : pixel_layout, arr : Word8Array.array, off : int,
                           (c0, c1, c2, c3) : real * real * real * real) : unit =
    case lay of
      Gray8 => Word8Array.update (arr, off, ImagePack.f64ToU8 c0)
    | GrayAlpha8 =>
        (Word8Array.update (arr, off, ImagePack.f64ToU8 c0);
         Word8Array.update (arr, off + 1, ImagePack.f64ToU8 c3))
    | Rgb8 =>
        (Word8Array.update (arr, off, ImagePack.f64ToU8 c0);
         Word8Array.update (arr, off + 1, ImagePack.f64ToU8 c1);
         Word8Array.update (arr, off + 2, ImagePack.f64ToU8 c2))
    | Rgba8 =>
        (Word8Array.update (arr, off, ImagePack.f64ToU8 c0);
         Word8Array.update (arr, off + 1, ImagePack.f64ToU8 c1);
         Word8Array.update (arr, off + 2, ImagePack.f64ToU8 c2);
         Word8Array.update (arr, off + 3, ImagePack.f64ToU8 c3))
    | Bgra8 =>
        (Word8Array.update (arr, off, ImagePack.f64ToU8 c2);
         Word8Array.update (arr, off + 1, ImagePack.f64ToU8 c1);
         Word8Array.update (arr, off + 2, ImagePack.f64ToU8 c0);
         Word8Array.update (arr, off + 3, ImagePack.f64ToU8 c3))
    | Cmyk8 =>
        (Word8Array.update (arr, off, ImagePack.f64ToU8 c0);
         Word8Array.update (arr, off + 1, ImagePack.f64ToU8 c1);
         Word8Array.update (arr, off + 2, ImagePack.f64ToU8 c2);
         Word8Array.update (arr, off + 3, ImagePack.f64ToU8 c3))
    | Indexed8 pal =>
        Word8Array.update (arr, off,
          ImagePack.nearestPaletteIndex (pal,
            ImagePack.f64ToU8Int c0, ImagePack.f64ToU8Int c1,
            ImagePack.f64ToU8Int c2, ImagePack.f64ToU8Int c3))
    | Gray16 =>
        ImagePack.writeU16LeArr (arr, off, ImagePack.f64ToU16Int c0)
    | GrayAlpha16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.f64ToU16Int c0);
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.f64ToU16Int c3))
    | Rgb16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.f64ToU16Int c0);
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.f64ToU16Int c1);
         ImagePack.writeU16LeArr (arr, off + 4, ImagePack.f64ToU16Int c2))
    | Rgba16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.f64ToU16Int c0);
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.f64ToU16Int c1);
         ImagePack.writeU16LeArr (arr, off + 4, ImagePack.f64ToU16Int c2);
         ImagePack.writeU16LeArr (arr, off + 6, ImagePack.f64ToU16Int c3))
    | Cmyk16 =>
        (ImagePack.writeU16LeArr (arr, off, ImagePack.f64ToU16Int c0);
         ImagePack.writeU16LeArr (arr, off + 2, ImagePack.f64ToU16Int c1);
         ImagePack.writeU16LeArr (arr, off + 4, ImagePack.f64ToU16Int c2);
         ImagePack.writeU16LeArr (arr, off + 6, ImagePack.f64ToU16Int c3))
    | Float32x4 =>
        (ImagePack.writeF32LeArr (arr, off, c0);
         ImagePack.writeF32LeArr (arr, off + 4, c1);
         ImagePack.writeF32LeArr (arr, off + 8, c2);
         ImagePack.writeF32LeArr (arr, off + 12, c3))
    | Float64x4 =>
        (ImagePack.writeF64LeArr (arr, off, c0);
         ImagePack.writeF64LeArr (arr, off + 8, c1);
         ImagePack.writeF64LeArr (arr, off + 16, c2);
         ImagePack.writeF64LeArr (arr, off + 24, c3))

  (* ---- Pixel access and functional traversals ---- *)

  fun getRgba8 (img : t, x : int, y : int) =
    let
      val () = checkCoord (#width img, #height img, x, y)
      val bpp = bytesPerPixel (#layout img)
      val off = #offset img + y * #pitch img + x * bpp
    in
      readRgba8Vec (#layout img, #bytes img, off)
    end

  fun getChannelsF64 (img : t, x : int, y : int) =
    let
      val () = checkCoord (#width img, #height img, x, y)
      val bpp = bytesPerPixel (#layout img)
      val off = #offset img + y * #pitch img + x * bpp
    in
      readChannelsF64Vec (#layout img, #bytes img, off)
    end

  fun tabulate (desc as {width = w, height = h, layout = lay,
                         colorSpace = cs, alpha = a}) f : t =
    let
      val rowBytes = validateDescriptor desc
      val total =
        case ImagePack.safeCompactBytes (h, rowBytes) of
          SOME n => n
        | NONE => fail (InvalidDimensions, "tabulate: image byte size overflows")
      val bpp = bytesPerPixel lay
      val arr = Word8Array.array (total, 0w0)
      fun loopY y =
        if y >= h then ()
        else
          let
            val rowBase = y * rowBytes
            fun loopX x =
              if x >= w then ()
              else (writeChannelsF64Arr (lay, arr, rowBase + x * bpp, f (x, y));
                    loopX (x + 1))
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = lay, colorSpace = cs, alpha = a,
       bytes = Word8Array.vector arr}
    end

  fun mapPixels f (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val lay = #layout img
      val bpp = bytesPerPixel lay
      val rowBytes = w * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (h * rowBytes, 0w0)
      fun loopY y =
        if y >= h then ()
        else
          let
            val sRow = srcOff + y * srcPitch
            val dRow = y * rowBytes
            fun loopX x =
              if x >= w then ()
              else
                let
                  val p = readChannelsF64Vec (lay, src, sRow + x * bpp)
                in
                  writeChannelsF64Arr (lay, arr, dRow + x * bpp, f p);
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = lay, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  fun foldPixels f init (img : t) =
    let
      val w = #width img
      val h = #height img
      val lay = #layout img
      val bpp = bytesPerPixel lay
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      fun loopY (y, acc) =
        if y >= h then acc
        else
          let
            val sRow = srcOff + y * srcPitch
            fun loopX (x, accX) =
              if x >= w then accX
              else
                let
                  val p = readChannelsF64Vec (lay, src, sRow + x * bpp)
                in
                  loopX (x + 1, f (x, y, p, accX))
                end
          in
            loopY (y + 1, loopX (0, acc))
          end
    in
      loopY (0, init)
    end

  (* ---- Subimage, crop, and dihedral D4 lattice symmetries ---- *)

  fun subimage (img : t, {x, y, width = rw, height = rh} : rect) : t =
    let
      val () =
        if rw <= 0 orelse rh <= 0 then
          fail (InvalidDimensions, "subimage rectangle dimensions must be positive")
        else ()
      val () =
        if x < 0 orelse y < 0 orelse x > #width img - rw orelse y > #height img - rh then
          fail (OutOfBounds, "subimage rectangle lies outside source image")
        else ()
      val bpp = bytesPerPixel (#layout img)
      val off' = #offset img + y * #pitch img + x * bpp
    in
      {width = rw, height = rh, offset = off', pitch = #pitch img,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = #bytes img}
    end

  fun crop (img : t, r : rect) : t =
    let
      val sub = subimage (img, r)
      val compact = toCompactBytes sub
      val rowBytes = #width sub * bytesPerPixel (#layout sub)
    in
      {width = #width sub, height = #height sub, offset = 0, pitch = rowBytes,
       layout = #layout sub, colorSpace = #colorSpace sub,
       alpha = #alpha sub, bytes = compact}
    end

  fun flipHorizontal (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val rowBytes = w * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (h * rowBytes, 0w0)
      fun loopY y =
        if y >= h then ()
        else
          let
            val sRow = srcOff + y * srcPitch
            val dRow = y * rowBytes
            fun loopX x =
              if x >= w then ()
              else (ImagePack.copyPixelBytes (src, sRow + (w - 1 - x) * bpp,
                                              arr, dRow + x * bpp, bpp);
                    loopX (x + 1))
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  fun flipVertical (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val rowBytes = w * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (h * rowBytes, 0w0)
      fun loopY y =
        if y >= h then ()
        else
          let
            val sl = Word8VectorSlice.slice (src, srcOff + (h - 1 - y) * srcPitch, SOME rowBytes)
          in
            Word8ArraySlice.copyVec {src = sl, dst = arr, di = y * rowBytes};
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  fun rotate180 (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val rowBytes = w * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (h * rowBytes, 0w0)
      fun loopY y =
        if y >= h then ()
        else
          let
            val sRow = srcOff + (h - 1 - y) * srcPitch
            val dRow = y * rowBytes
            fun loopX x =
              if x >= w then ()
              else (ImagePack.copyPixelBytes (src, sRow + (w - 1 - x) * bpp,
                                              arr, dRow + x * bpp, bpp);
                    loopX (x + 1))
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {width = w, height = h, offset = 0, pitch = rowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  fun transpose (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val dW = h
      val dH = w
      val dRowBytes = dW * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (dH * dRowBytes, 0w0)
      fun loopY dy =
        if dy >= dH then ()
        else
          let
            val dRow = dy * dRowBytes
            fun loopX dx =
              if dx >= dW then ()
              else (ImagePack.copyPixelBytes (src, srcOff + dx * srcPitch + dy * bpp,
                                              arr, dRow + dx * bpp, bpp);
                    loopX (dx + 1))
          in
            loopX 0;
            loopY (dy + 1)
          end
      val () = loopY 0
    in
      {width = dW, height = dH, offset = 0, pitch = dRowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  (* 90 deg CW: dst(dx, dy) = src(dy, h - 1 - dx), size (h, w). *)
  fun rotate90 (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val dW = h
      val dH = w
      val dRowBytes = dW * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (dH * dRowBytes, 0w0)
      fun loopY dy =
        if dy >= dH then ()
        else
          let
            val dRow = dy * dRowBytes
            fun loopX dx =
              if dx >= dW then ()
              else (ImagePack.copyPixelBytes (src, srcOff + (h - 1 - dx) * srcPitch + dy * bpp,
                                              arr, dRow + dx * bpp, bpp);
                    loopX (dx + 1))
          in
            loopX 0;
            loopY (dy + 1)
          end
      val () = loopY 0
    in
      {width = dW, height = dH, offset = 0, pitch = dRowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  (* 90 deg CCW: dst(dx, dy) = src(w - 1 - dy, dx), size (h, w). *)
  fun rotate270 (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val dW = h
      val dH = w
      val dRowBytes = dW * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (dH * dRowBytes, 0w0)
      fun loopY dy =
        if dy >= dH then ()
        else
          let
            val dRow = dy * dRowBytes
            val sx = w - 1 - dy
            fun loopX dx =
              if dx >= dW then ()
              else (ImagePack.copyPixelBytes (src, srcOff + dx * srcPitch + sx * bpp,
                                              arr, dRow + dx * bpp, bpp);
                    loopX (dx + 1))
          in
            loopX 0;
            loopY (dy + 1)
          end
      val () = loopY 0
    in
      {width = dW, height = dH, offset = 0, pitch = dRowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  (* Exif 7 RightBottom (anti-transpose): dst(dx, dy) = src(w - 1 - dy, h - 1 - dx). *)
  fun antiTranspose (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel (#layout img)
      val dW = h
      val dH = w
      val dRowBytes = dW * bpp
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val arr = Word8Array.array (dH * dRowBytes, 0w0)
      fun loopY dy =
        if dy >= dH then ()
        else
          let
            val dRow = dy * dRowBytes
            val sx = w - 1 - dy
            fun loopX dx =
              if dx >= dW then ()
              else (ImagePack.copyPixelBytes (src, srcOff + (h - 1 - dx) * srcPitch + sx * bpp,
                                              arr, dRow + dx * bpp, bpp);
                    loopX (dx + 1))
          in
            loopX 0;
            loopY (dy + 1)
          end
      val () = loopY 0
    in
      {width = dW, height = dH, offset = 0, pitch = dRowBytes,
       layout = #layout img, colorSpace = #colorSpace img,
       alpha = #alpha img, bytes = Word8Array.vector arr}
    end

  fun orientationFromExif n =
    case n of
      1 => SOME TopLeft
    | 2 => SOME TopRight
    | 3 => SOME BottomRight
    | 4 => SOME BottomLeft
    | 5 => SOME LeftTop
    | 6 => SOME RightTop
    | 7 => SOME RightBottom
    | 8 => SOME LeftBottom
    | _ => NONE

  fun orientationToExif ori =
    case ori of
      TopLeft => 1
    | TopRight => 2
    | BottomRight => 3
    | BottomLeft => 4
    | LeftTop => 5
    | RightTop => 6
    | RightBottom => 7
    | LeftBottom => 8

  fun applyOrientation (ori : orientation, img : t) : t =
    case ori of
      TopLeft => img
    | TopRight => flipHorizontal img
    | BottomRight => rotate180 img
    | BottomLeft => flipVertical img
    | LeftTop => transpose img
    | RightTop => rotate90 img
    | RightBottom => antiTranspose img
    | LeftBottom => rotate270 img

  (* ---- Channel extraction, alpha attachment, and stripping ---- *)

  fun graySpaceFor (cs : color_space, isAlphaCh : bool) : color_space =
    if isAlphaCh then LinearGray
    else
      case cs of
        SGray => SGray
      | LinearGray => LinearGray
      | GrayGamma g => GrayGamma g
      | LinearSRgb => LinearGray
      | LinearDisplayP3 => LinearGray
      | CieXyzD65 => LinearGray
      | CieXyzD50 => LinearGray
      | _ => SGray

  fun extractChannel (img : t, ch : int) : t =
    let
      val lay = #layout img
      val nCh = channelCount lay
      val () =
        if ch < 0 orelse ch >= nCh then
          fail (OutOfBounds, "extractChannel: channel index out of bounds")
        else ()
      val w = #width img
      val h = #height img
      val bpp = bytesPerPixel lay
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val isAlphaCh =
        case lay of
          GrayAlpha8 => ch = 1
        | GrayAlpha16 => ch = 1
        | Rgba8 => ch = 3
        | Bgra8 => ch = 3
        | Rgba16 => ch = 3
        | Indexed8 _ => ch = 3
        | Float32x4 => ch = 3
        | Float64x4 => ch = 3
        | _ => false
      val outCs = graySpaceFor (#colorSpace img, isAlphaCh)
    in
      case lay of
        Gray8 =>
          {width = w, height = h, offset = 0, pitch = w,
           layout = Gray8, colorSpace = #colorSpace img,
           alpha = Opaque, bytes = toCompactBytes img}
      | GrayAlpha8 =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + ch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 2));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgb8 =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + ch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 3));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgba8 =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + ch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 4));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Bgra8 =>
          let
            val byteIdx = case ch of 0 => 2 | 1 => 1 | 2 => 0 | _ => 3
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + byteIdx
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 4));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Cmyk8 =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + ch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 4));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = LinearGray, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Indexed8 pal =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else
                      let
                        val idx = ImagePack.u8Vec (src, sRow + x)
                        val (r, g, b, a) = ImagePack.paletteEntry (pal, idx)
                        val byteVal =
                          case ch of 0 => r | 1 => g | 2 => b | _ => a
                      in
                        Word8Array.update (arr, dRow + x, byteVal);
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Gray16 =>
          {width = w, height = h, offset = 0, pitch = w * 2,
           layout = Gray16, colorSpace = #colorSpace img,
           alpha = Opaque, bytes = toCompactBytes img}
      | GrayAlpha16 =>
          let
            val dRowBytes = w * 2
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            val byteOff = ch * 2
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + byteOff
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 4));
                          Word8Array.update (arr, dRow + x * 2 + 1, Word8Vector.sub (src, sRow + x * 4 + 1));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Gray16, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgb16 =>
          let
            val dRowBytes = w * 2
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            val byteOff = ch * 2
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + byteOff
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 6));
                          Word8Array.update (arr, dRow + x * 2 + 1, Word8Vector.sub (src, sRow + x * 6 + 1));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Gray16, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgba16 =>
          let
            val dRowBytes = w * 2
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            val byteOff = ch * 2
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + byteOff
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 8));
                          Word8Array.update (arr, dRow + x * 2 + 1, Word8Vector.sub (src, sRow + x * 8 + 1));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Gray16, colorSpace = outCs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Cmyk16 =>
          let
            val dRowBytes = w * 2
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            val byteOff = ch * 2
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch + byteOff
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 8));
                          Word8Array.update (arr, dRow + x * 2 + 1, Word8Vector.sub (src, sRow + x * 8 + 1));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Gray16, colorSpace = LinearGray, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Float32x4 =>
          tabulate {width = w, height = h, layout = Float32x4,
                    colorSpace = LinearGray, alpha = Opaque}
            (fn (x, y) =>
              let
                val off = srcOff + y * srcPitch + x * bpp
                val v = ImagePack.readF32LeVec (src, off + ch * 4)
              in
                (v, v, v, 1.0)
              end)
      | Float64x4 =>
          tabulate {width = w, height = h, layout = Float64x4,
                    colorSpace = LinearGray, alpha = Opaque}
            (fn (x, y) =>
              let
                val off = srcOff + y * srcPitch + x * bpp
                val v = ImagePack.readF64LeVec (src, off + ch * 8)
              in
                (v, v, v, 1.0)
              end)
    end

  fun readAlphaSampleU8 (alphaImg : t, x : int, y : int) : Word8.word =
    let
      val lay = #layout alphaImg
      val off = #offset alphaImg + y * #pitch alphaImg + x * bytesPerPixel lay
      val v = #bytes alphaImg
    in
      case lay of
        Gray8 => Word8Vector.sub (v, off)
      | Gray16 => ImagePack.u16ToU8 (ImagePack.readU16LeVec (v, off))
      | Float32x4 => ImagePack.f64ToU8 (ImagePack.readF32LeVec (v, off))
      | Float64x4 => ImagePack.f64ToU8 (ImagePack.readF64LeVec (v, off))
      | _ => fail (IncompatibleAlphaMode, "withAlpha: alpha image must be grayscale or float")
    end

  fun readAlphaSampleU16 (alphaImg : t, x : int, y : int) : int =
    let
      val lay = #layout alphaImg
      val off = #offset alphaImg + y * #pitch alphaImg + x * bytesPerPixel lay
      val v = #bytes alphaImg
    in
      case lay of
        Gray8 => ImagePack.u8ToU16Int (ImagePack.u8Vec (v, off))
      | Gray16 => ImagePack.readU16LeVec (v, off)
      | Float32x4 => ImagePack.f64ToU16Int (ImagePack.readF32LeVec (v, off))
      | Float64x4 => ImagePack.f64ToU16Int (ImagePack.readF64LeVec (v, off))
      | _ => fail (IncompatibleAlphaMode, "withAlpha: alpha image must be grayscale or float")
    end

  fun readAlphaSampleF64 (alphaImg : t, x : int, y : int) : real =
    let
      val lay = #layout alphaImg
      val off = #offset alphaImg + y * #pitch alphaImg + x * bytesPerPixel lay
      val v = #bytes alphaImg
    in
      case lay of
        Gray8 => Real.fromInt (ImagePack.u8Vec (v, off)) * inv255
      | Gray16 => Real.fromInt (ImagePack.readU16LeVec (v, off)) * inv65535
      | Float32x4 => ImagePack.readF32LeVec (v, off)
      | Float64x4 => ImagePack.readF64LeVec (v, off)
      | _ => fail (IncompatibleAlphaMode, "withAlpha: alpha image must be grayscale or float")
    end

  fun isCmykColorSpace (cs : color_space) : bool =
    case cs of
      DeviceCmyk => true
    | IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
    | _ => false

  fun allocCompactChecked (w : int, h : int, bpp : int, ctx : string) : int * Word8Array.array =
    let
      val rowBytes =
        case ImagePack.safeRowBytes (w, h, bpp) of
          SOME rb => rb
        | NONE => fail (InvalidDimensions, ctx ^ ": row byte width overflows integer range")
      val total =
        case ImagePack.safeCompactBytes (h, rowBytes) of
          SOME n => n
        | NONE => fail (InvalidDimensions, ctx ^ ": image byte size overflows integer range")
    in
      (rowBytes, Word8Array.array (total, 0w0))
    end

  fun isValidAlphaMask (alphaImg : t) : bool =
    case #layout alphaImg of
      Gray8 => true
    | Gray16 => true
    | Float32x4 => true
    | Float64x4 => true
    | _ => false

  fun withAlpha (img : t, alphaImg : t) : t =
    let
      val w = #width img
      val h = #height img
      val () =
        if w <> #width alphaImg orelse h <> #height alphaImg then
          fail (InvalidDimensions, "withAlpha: image and alpha dimensions must match")
        else ()
      val () =
        if isValidAlphaMask alphaImg then ()
        else fail (IncompatibleAlphaMode, "withAlpha: alpha image must have Gray8, Gray16, Float32x4, or Float64x4 layout")
      val lay = #layout img
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val cs = #colorSpace img
      val () =
        if isCmykColorSpace cs then
          fail (IncompatibleAlphaMode, "withAlpha: CMYK color spaces do not support an alpha channel")
        else ()
    in
      case lay of
        Gray8 =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 2, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x));
                          Word8Array.update (arr, dRow + x * 2 + 1, readAlphaSampleU8 (alphaImg, x, y));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = GrayAlpha8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | GrayAlpha8 =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 2, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 2));
                          Word8Array.update (arr, dRow + x * 2 + 1, readAlphaSampleU8 (alphaImg, x, y));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = GrayAlpha8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Rgb8 =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 4, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 3; val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        Word8Array.update (arr, dp + 2, Word8Vector.sub (src, sp + 2));
                        Word8Array.update (arr, dp + 3, readAlphaSampleU8 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgba8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Rgba8 =>
          let
            val dRowBytes = w * 4
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 4; val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        Word8Array.update (arr, dp + 2, Word8Vector.sub (src, sp + 2));
                        Word8Array.update (arr, dp + 3, readAlphaSampleU8 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgba8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Bgra8 =>
          let
            val dRowBytes = w * 4
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 4; val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        Word8Array.update (arr, dp + 2, Word8Vector.sub (src, sp + 2));
                        Word8Array.update (arr, dp + 3, readAlphaSampleU8 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Bgra8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Indexed8 pal =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 4, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let
                        val (r, g, b, _) = ImagePack.paletteEntry (pal, ImagePack.u8Vec (src, sRow + x))
                        val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, r);
                        Word8Array.update (arr, dp + 1, g);
                        Word8Array.update (arr, dp + 2, b);
                        Word8Array.update (arr, dp + 3, readAlphaSampleU8 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgba8, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Gray16 =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 4, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 2; val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        ImagePack.writeU16LeArr (arr, dp + 2, readAlphaSampleU16 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = GrayAlpha16, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | GrayAlpha16 =>
          let
            val dRowBytes = w * 4
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 4; val dp = dRow + x * 4
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        ImagePack.writeU16LeArr (arr, dp + 2, readAlphaSampleU16 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = GrayAlpha16, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Rgb16 =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 8, "withAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 6; val dp = dRow + x * 8
                      in
                        ImagePack.copyPixelBytes (src, sp, arr, dp, 6);
                        ImagePack.writeU16LeArr (arr, dp + 6, readAlphaSampleU16 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgba16, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Rgba16 =>
          let
            val dRowBytes = w * 8
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 8; val dp = dRow + x * 8
                      in
                        ImagePack.copyPixelBytes (src, sp, arr, dp, 6);
                        ImagePack.writeU16LeArr (arr, dp + 6, readAlphaSampleU16 (alphaImg, x, y));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgba16, colorSpace = cs, alpha = Unassociated,
             bytes = Word8Array.vector arr}
          end
      | Float32x4 =>
          tabulate {width = w, height = h, layout = Float32x4,
                    colorSpace = cs, alpha = Unassociated}
            (fn (x, y) =>
              let
                val (c0, c1, c2, _) = getChannelsF64 (img, x, y)
              in
                (c0, c1, c2, readAlphaSampleF64 (alphaImg, x, y))
              end)
      | Float64x4 =>
          tabulate {width = w, height = h, layout = Float64x4,
                    colorSpace = cs, alpha = Unassociated}
            (fn (x, y) =>
              let
                val (c0, c1, c2, _) = getChannelsF64 (img, x, y)
              in
                (c0, c1, c2, readAlphaSampleF64 (alphaImg, x, y))
              end)
      | Cmyk8 => fail (IncompatibleAlphaMode, "withAlpha: CMYK8 does not support an alpha channel")
      | Cmyk16 => fail (IncompatibleAlphaMode, "withAlpha: CMYK16 does not support an alpha channel")
    end

  fun stripAlpha (img : t) : t =
    let
      val w = #width img
      val h = #height img
      val lay = #layout img
      val src = #bytes img
      val srcOff = #offset img
      val srcPitch = #pitch img
      val cs = #colorSpace img
    in
      case lay of
        Gray8 => img
      | Gray16 => img
      | Rgb8 => img
      | Rgb16 => img
      | Cmyk8 => img
      | Cmyk16 => img
      | GrayAlpha8 =>
          let
            val arr = Word8Array.array (w * h, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * w
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x, Word8Vector.sub (src, sRow + x * 2));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = w,
             layout = Gray8, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | GrayAlpha16 =>
          let
            val dRowBytes = w * 2
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (Word8Array.update (arr, dRow + x * 2, Word8Vector.sub (src, sRow + x * 4));
                          Word8Array.update (arr, dRow + x * 2 + 1, Word8Vector.sub (src, sRow + x * 4 + 1));
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Gray16, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgba8 =>
          let
            val dRowBytes = w * 3
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 4; val dp = dRow + x * 3
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        Word8Array.update (arr, dp + 2, Word8Vector.sub (src, sp + 2));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgb8, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Bgra8 =>
          let
            val dRowBytes = w * 3
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let val sp = sRow + x * 4; val dp = dRow + x * 3
                      in
                        Word8Array.update (arr, dp, Word8Vector.sub (src, sp + 2));
                        Word8Array.update (arr, dp + 1, Word8Vector.sub (src, sp + 1));
                        Word8Array.update (arr, dp + 2, Word8Vector.sub (src, sp));
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgb8, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Indexed8 pal =>
          let
            val (dRowBytes, arr) = allocCompactChecked (w, h, 3, "stripAlpha")
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else
                      let
                        val (r, g, b, _) = ImagePack.paletteEntry (pal, ImagePack.u8Vec (src, sRow + x))
                        val dp = dRow + x * 3
                      in
                        Word8Array.update (arr, dp, r);
                        Word8Array.update (arr, dp + 1, g);
                        Word8Array.update (arr, dp + 2, b);
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgb8, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Rgba16 =>
          let
            val dRowBytes = w * 6
            val arr = Word8Array.array (h * dRowBytes, 0w0)
            fun loopY y =
              if y >= h then ()
              else
                let
                  val sRow = srcOff + y * srcPitch
                  val dRow = y * dRowBytes
                  fun loopX x =
                    if x >= w then ()
                    else (ImagePack.copyPixelBytes (src, sRow + x * 8, arr, dRow + x * 6, 6);
                          loopX (x + 1))
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            {width = w, height = h, offset = 0, pitch = dRowBytes,
             layout = Rgb16, colorSpace = cs, alpha = Opaque,
             bytes = Word8Array.vector arr}
          end
      | Float32x4 =>
          if isCmykColorSpace cs then img
          else
            tabulate {width = w, height = h, layout = Float32x4,
                      colorSpace = cs, alpha = Opaque}
              (fn (x, y) =>
                let val (c0, c1, c2, _) = getChannelsF64 (img, x, y)
                in (c0, c1, c2, 1.0) end)
      | Float64x4 =>
          if isCmykColorSpace cs then img
          else
            tabulate {width = w, height = h, layout = Float64x4,
                      colorSpace = cs, alpha = Opaque}
              (fn (x, y) =>
                let val (c0, c1, c2, _) = getChannelsF64 (img, x, y)
                in (c0, c1, c2, 1.0) end)
    end

  structure Buffer =
  struct
    type buffer = {
      width : int,
      height : int,
      pitch : int,
      layout : pixel_layout,
      colorSpace : color_space,
      alpha : alpha_mode,
      bytes : Word8Array.array
    }

    fun create (desc as {width = w, height = h, layout = lay,
                         colorSpace = cs, alpha = a}) : buffer =
      let
        val rowBytes = validateDescriptor desc
        val total =
          case ImagePack.safeCompactBytes (h, rowBytes) of
            SOME n => n
          | NONE => fail (InvalidDimensions, "Buffer.create: buffer byte size overflows")
      in
        {width = w, height = h, pitch = rowBytes,
         layout = lay, colorSpace = cs, alpha = a,
         bytes = Word8Array.array (total, 0w0)}
      end

    fun fromImage (img : t) : buffer =
      let
        val w = #width img
        val h = #height img
        val rowBytes = w * bytesPerPixel (#layout img)
        val arr = Word8Array.array (h * rowBytes, 0w0)
        val () = ImagePack.copyStridedRows {
          src = #bytes img,
          srcOff = #offset img,
          srcPitch = #pitch img,
          dst = arr,
          dstOff = 0,
          dstPitch = rowBytes,
          rowBytes = rowBytes,
          height = h
        }
      in
        {width = w, height = h, pitch = rowBytes,
         layout = #layout img, colorSpace = #colorSpace img,
         alpha = #alpha img, bytes = arr}
      end

    fun snapshot (buf : buffer) : t =
      {width = #width buf, height = #height buf, offset = 0, pitch = #pitch buf,
       layout = #layout buf, colorSpace = #colorSpace buf,
       alpha = #alpha buf, bytes = Word8Array.vector (#bytes buf)}

    fun withBuffer desc (f : buffer -> unit) : t =
      let
        val buf = create desc
        val () = f buf
      in
        {width = #width buf, height = #height buf, offset = 0, pitch = #pitch buf,
         layout = #layout buf, colorSpace = #colorSpace buf,
         alpha = #alpha buf, bytes = Word8Array.vector (#bytes buf)}
      end

    fun width (buf : buffer) = #width buf
    fun height (buf : buffer) = #height buf
    fun pitch (buf : buffer) = #pitch buf
    fun layout (buf : buffer) = #layout buf
    fun colorSpace (buf : buffer) = #colorSpace buf
    fun alphaMode (buf : buffer) = #alpha buf

    fun rawArray (buf : buffer) =
      {bytes = #bytes buf, offset = 0, pitch = #pitch buf}

    fun getRgba8 (buf : buffer, x : int, y : int) =
      let
        val () = checkCoord (#width buf, #height buf, x, y)
        val bpp = bytesPerPixel (#layout buf)
      in
        readRgba8Arr (#layout buf, #bytes buf, y * #pitch buf + x * bpp)
      end

    fun setRgba8 (buf : buffer, x : int, y : int, rgba) : unit =
      let
        val () = checkCoord (#width buf, #height buf, x, y)
        val bpp = bytesPerPixel (#layout buf)
      in
        writeRgba8Arr (#layout buf, #bytes buf, y * #pitch buf + x * bpp, rgba)
      end

    fun getChannelsF64 (buf : buffer, x : int, y : int) =
      let
        val () = checkCoord (#width buf, #height buf, x, y)
        val bpp = bytesPerPixel (#layout buf)
      in
        readChannelsF64Arr (#layout buf, #bytes buf, y * #pitch buf + x * bpp)
      end

    fun setChannelsF64 (buf : buffer, x : int, y : int, chs) : unit =
      let
        val () = checkCoord (#width buf, #height buf, x, y)
        val bpp = bytesPerPixel (#layout buf)
      in
        writeChannelsF64Arr (#layout buf, #bytes buf, y * #pitch buf + x * bpp, chs)
      end

    fun fill (buf : buffer, chs : real * real * real * real) : unit =
      let
        val w = #width buf
        val h = #height buf
        val lay = #layout buf
        val bpp = bytesPerPixel lay
        val rowBytes = #pitch buf
        val arr = #bytes buf
        (* Encode one pixel at offset 0, tile across row 0, then copy row 0 down. *)
        val () = writeChannelsF64Arr (lay, arr, 0, chs)
        fun tileRow x =
          if x >= w then ()
          else
            let
              val dst = x * bpp
              fun copyB k =
                if k >= bpp then ()
                else (Word8Array.update (arr, dst + k, Word8Array.sub (arr, k));
                      copyB (k + 1))
            in
              copyB 0;
              tileRow (x + 1)
            end
        val () = tileRow 1
        val row0 = Word8ArraySlice.slice (arr, 0, SOME rowBytes)
        fun copyRows y =
          if y >= h then ()
          else (Word8ArraySlice.copy {src = row0, dst = arr, di = y * rowBytes};
                copyRows (y + 1))
      in
        copyRows 1
      end

    fun copyRowFrom (buf : buffer, y : int, sl : Word8VectorSlice.slice) : unit =
      let
        val () =
          if y < 0 orelse y >= #height buf then
            fail (OutOfBounds, "Buffer.copyRowFrom: row index out of bounds")
          else ()
        val () =
          if Word8VectorSlice.length sl <> #pitch buf then
            fail (InvalidBufferSize, "Buffer.copyRowFrom: slice length does not match row pitch")
          else ()
      in
        Word8ArraySlice.copyVec {src = sl, dst = #bytes buf, di = y * #pitch buf}
      end
  end
end
