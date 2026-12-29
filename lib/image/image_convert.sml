(* Color-space, pixel-layout, alpha-mode, and palette conversions over Image.t
   (docs/plans/lib/image.md, M4). *)

(* Implements: IMAGE_CONVERT *)
structure ImageConvert :> IMAGE_CONVERT =
struct
  datatype dither = RoundNearest | OrderedBayer4x4 | FloydSteinberg

  type options = {
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    intent : Icc.rendering_intent,
    dither : dither
  }

  val clamp01 = ImagePack.clamp01
  val clampInt = ImagePack.clampInt
  val finiteOr0 = ImagePack.finiteOr0

  fun fail (code : Image.error_code, msg : string) =
    raise Image.ImageError {code = code, message = msg}

  (* ---- Descriptor equality helpers ---- *)

  fun sameLayout (l1 : Image.pixel_layout, l2 : Image.pixel_layout) : bool =
    case (l1, l2) of
      (Image.Gray8, Image.Gray8) => true
    | (Image.GrayAlpha8, Image.GrayAlpha8) => true
    | (Image.Rgb8, Image.Rgb8) => true
    | (Image.Rgba8, Image.Rgba8) => true
    | (Image.Bgra8, Image.Bgra8) => true
    | (Image.Cmyk8, Image.Cmyk8) => true
    | (Image.Indexed8 p1, Image.Indexed8 p2) => ImagePack.vecEqual (p1, p2)
    | (Image.Gray16, Image.Gray16) => true
    | (Image.GrayAlpha16, Image.GrayAlpha16) => true
    | (Image.Rgb16, Image.Rgb16) => true
    | (Image.Rgba16, Image.Rgba16) => true
    | (Image.Cmyk16, Image.Cmyk16) => true
    | (Image.Float32x4, Image.Float32x4) => true
    | (Image.Float64x4, Image.Float64x4) => true
    | _ => false

  fun sameChrom (a : Image.chromaticities, b : Image.chromaticities) : bool =
    Real.== (#wx a, #wx b) andalso Real.== (#wy a, #wy b)
    andalso Real.== (#rx a, #rx b) andalso Real.== (#ry a, #ry b)
    andalso Real.== (#gx a, #gx b) andalso Real.== (#gy a, #gy b)
    andalso Real.== (#bx a, #bx b) andalso Real.== (#by a, #by b)

  fun sameColorSpace (c1 : Image.color_space, c2 : Image.color_space) : bool =
    case (c1, c2) of
      (Image.SGray, Image.SGray) => true
    | (Image.LinearGray, Image.LinearGray) => true
    | (Image.GrayGamma g1, Image.GrayGamma g2) => Real.== (g1, g2)
    | (Image.SRgb, Image.SRgb) => true
    | (Image.LinearSRgb, Image.LinearSRgb) => true
    | (Image.DisplayP3, Image.DisplayP3) => true
    | (Image.LinearDisplayP3, Image.LinearDisplayP3) => true
    | (Image.AdobeRgb1998, Image.AdobeRgb1998) => true
    | (Image.ProPhotoRgb, Image.ProPhotoRgb) => true
    | (Image.Rec709, Image.Rec709) => true
    | (Image.Rec2020, Image.Rec2020) => true
    | (Image.Rec2100Pq, Image.Rec2100Pq) => true
    | (Image.Rec2100Hlg, Image.Rec2100Hlg) => true
    | (Image.CustomRgbChromaticities a, Image.CustomRgbChromaticities b) =>
        Real.== (#gamma a, #gamma b)
        andalso sameChrom (#chromaticities a, #chromaticities b)
    | (Image.YCbCrBt601Full, Image.YCbCrBt601Full) => true
    | (Image.YCbCrBt601Limited, Image.YCbCrBt601Limited) => true
    | (Image.YCbCrBt709Full, Image.YCbCrBt709Full) => true
    | (Image.YCbCrBt2020Full, Image.YCbCrBt2020Full) => true
    | (Image.DeviceCmyk, Image.DeviceCmyk) => true
    | (Image.CieXyzD65, Image.CieXyzD65) => true
    | (Image.CieXyzD50, Image.CieXyzD50) => true
    | (Image.CieLabD50, Image.CieLabD50) => true
    | (Image.Oklab, Image.Oklab) => true
    | (Image.IccProfile a, Image.IccProfile b) =>
        #intent a = #intent b
        andalso ImagePack.vecEqual (Icc.toBytes (#profile a), Icc.toBytes (#profile b))
    | _ => false

  fun isCmykSpace (cs : Image.color_space) : bool =
    case cs of
      Image.DeviceCmyk => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
    | _ => false

  fun isCmykLayout (lay : Image.pixel_layout) : bool =
    case lay of
      Image.Cmyk8 => true
    | Image.Cmyk16 => true
    | _ => false

  fun isFloatLayout (lay : Image.pixel_layout) : bool =
    case lay of
      Image.Float32x4 => true
    | Image.Float64x4 => true
    | _ => false

  fun isGrayLayout (lay : Image.pixel_layout) : bool =
    case lay of
      Image.Gray8 => true
    | Image.GrayAlpha8 => true
    | Image.Gray16 => true
    | Image.GrayAlpha16 => true
    | _ => false

  fun iccChanCount (sp : Icc.color_space) : int =
    case sp of
      Icc.Gray => 1
    | Icc.Rgb => 3
    | Icc.Cmyk => 4
    | Icc.Xyz => 3
    | Icc.Lab => 3
    | Icc.OtherSpace _ => 3

  (* ---- Staged CIE XYZ D50 + ICC Color Pipeline Compiler ---- *)

  fun compileToD50 (cs : Image.color_space, intent : Icc.rendering_intent)
      : (real * real * real * real) -> (real * real * real) =
    case cs of
      Image.SGray =>
        (fn (g, _, _, _) =>
          let val y = ImageSpaces.srgbToLinear g
          in (y * ImageSpaces.d50X, y, y * ImageSpaces.d50Z) end)
    | Image.LinearGray =>
        (fn (g, _, _, _) =>
          let val y = finiteOr0 g
          in (y * ImageSpaces.d50X, y, y * ImageSpaces.d50Z) end)
    | Image.GrayGamma gm =>
        (fn (g, _, _, _) =>
          let val y = ImageSpaces.gammaToLinear gm g
          in (y * ImageSpaces.d50X, y, y * ImageSpaces.d50Z) end)
    | Image.SRgb =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
            (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b)))
    | Image.LinearSRgb =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
            (finiteOr0 r, finiteOr0 g, finiteOr0 b)))
    | Image.DisplayP3 =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mP3ToD50,
            (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b)))
    | Image.LinearDisplayP3 =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mP3ToD50,
            (finiteOr0 r, finiteOr0 g, finiteOr0 b)))
    | Image.AdobeRgb1998 =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mAdobeToD50,
            (ImageSpaces.adobeToLinear r, ImageSpaces.adobeToLinear g, ImageSpaces.adobeToLinear b)))
    | Image.ProPhotoRgb =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mProPhotoToD50,
            (ImageSpaces.proPhotoToLinear r, ImageSpaces.proPhotoToLinear g, ImageSpaces.proPhotoToLinear b)))
    | Image.Rec709 =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
            (ImageSpaces.rec709ToLinear r, ImageSpaces.rec709ToLinear g, ImageSpaces.rec709ToLinear b)))
    | Image.Rec2020 =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mRec2020ToD50,
            (ImageSpaces.rec709ToLinear r, ImageSpaces.rec709ToLinear g, ImageSpaces.rec709ToLinear b)))
    | Image.Rec2100Pq =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mRec2020ToD50,
            (ImageSpaces.pqToLinear r, ImageSpaces.pqToLinear g, ImageSpaces.pqToLinear b)))
    | Image.Rec2100Hlg =>
        (fn (r, g, b, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mRec2020ToD50,
            (ImageSpaces.hlgToLinear r, ImageSpaces.hlgToLinear g, ImageSpaces.hlgToLinear b)))
    | Image.CustomRgbChromaticities {chromaticities, gamma} =>
        let
          val m = ImageSpaces.rgbPrimariesToD50 chromaticities
        in
          fn (r, g, b, _) =>
            ImageSpaces.mat3MulVec (m,
              (ImageSpaces.gammaToLinear gamma r,
               ImageSpaces.gammaToLinear gamma g,
               ImageSpaces.gammaToLinear gamma b))
        end
    | Image.YCbCrBt601Full =>
        (fn (y, cb, cr, _) =>
          let val (r, g, b) = ImageSpaces.ycbcr601FullToRgb (y, cb, cr)
          in ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
               (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b))
          end)
    | Image.YCbCrBt601Limited =>
        (fn (y, cb, cr, _) =>
          let val (r, g, b) = ImageSpaces.ycbcr601LimitedToRgb (y, cb, cr)
          in ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
               (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b))
          end)
    | Image.YCbCrBt709Full =>
        (fn (y, cb, cr, _) =>
          let val (r, g, b) = ImageSpaces.ycbcr709FullToRgb (y, cb, cr)
          in ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
               (ImageSpaces.rec709ToLinear r, ImageSpaces.rec709ToLinear g, ImageSpaces.rec709ToLinear b))
          end)
    | Image.YCbCrBt2020Full =>
        (fn (y, cb, cr, _) =>
          let val (r, g, b) = ImageSpaces.ycbcr2020FullToRgb (y, cb, cr)
          in ImageSpaces.mat3MulVec (ImageSpaces.mRec2020ToD50,
               (ImageSpaces.rec709ToLinear r, ImageSpaces.rec709ToLinear g, ImageSpaces.rec709ToLinear b))
          end)
    | Image.DeviceCmyk =>
        (fn (c, m, y, k) =>
          let val (r, g, b) = ImageSpaces.deviceCmykToSrgb (c, m, y, k)
          in ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50,
               (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b))
          end)
    | Image.CieXyzD65 =>
        (fn (x, y, z, _) =>
          ImageSpaces.mat3MulVec (ImageSpaces.mXyzD65ToD50,
            (finiteOr0 x, finiteOr0 y, finiteOr0 z)))
    | Image.CieXyzD50 =>
        (fn (x, y, z, _) => (finiteOr0 x, finiteOr0 y, finiteOr0 z))
    | Image.CieLabD50 =>
        (fn (l, a, b, _) => ImageSpaces.labToXyzD50 (l, a, b))
    | Image.Oklab =>
        (fn (l, a, b, _) =>
          let val rgb = ImageSpaces.oklabToLinSrgb (l, a, b)
          in ImageSpaces.mat3MulVec (ImageSpaces.mSrgbToD50, rgb) end)
    | Image.IccProfile {profile, ...} =>
        let
          val fwd = Icc.toPcsXyz (profile, intent)
          val n = iccChanCount (Icc.dataSpace profile)
        in
          case n of
            1 =>
              (fn (g, _, _, _) =>
                let val {x, y, z} = fwd (Vector.fromList [finiteOr0 g])
                in (x, y, z) end)
          | 4 =>
              (fn (c0, c1, c2, c3) =>
                let val {x, y, z} = fwd (Vector.fromList [finiteOr0 c0, finiteOr0 c1, finiteOr0 c2, finiteOr0 c3])
                in (x, y, z) end)
          | _ =>
              (fn (c0, c1, c2, _) =>
                let val {x, y, z} = fwd (Vector.fromList [finiteOr0 c0, finiteOr0 c1, finiteOr0 c2])
                in (x, y, z) end)
        end

  fun compileFromD50 (cs : Image.color_space, intent : Icc.rendering_intent)
      : (real * real * real) -> (real * real * real * real) =
    case cs of
      Image.SGray =>
        (fn (_, y, _) =>
          let val g = ImageSpaces.linearToSrgb y
          in (g, g, g, 0.0) end)
    | Image.LinearGray =>
        (fn (_, y, _) => (y, y, y, 0.0))
    | Image.GrayGamma gm =>
        (fn (_, y, _) =>
          let val g = ImageSpaces.linearToGamma gm y
          in (g, g, g, 0.0) end)
    | Image.SRgb =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
          in (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b, 0.0) end)
    | Image.LinearSRgb =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
          in (r, g, b, 0.0) end)
    | Image.DisplayP3 =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToP3, xyz)
          in (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b, 0.0) end)
    | Image.LinearDisplayP3 =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToP3, xyz)
          in (r, g, b, 0.0) end)
    | Image.AdobeRgb1998 =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToAdobe, xyz)
          in (ImageSpaces.linearToAdobe r, ImageSpaces.linearToAdobe g, ImageSpaces.linearToAdobe b, 0.0) end)
    | Image.ProPhotoRgb =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToProPhoto, xyz)
          in (ImageSpaces.linearToProPhoto r, ImageSpaces.linearToProPhoto g, ImageSpaces.linearToProPhoto b, 0.0) end)
    | Image.Rec709 =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
          in (ImageSpaces.linearToRec709 r, ImageSpaces.linearToRec709 g, ImageSpaces.linearToRec709 b, 0.0) end)
    | Image.Rec2020 =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToRec2020, xyz)
          in (ImageSpaces.linearToRec709 r, ImageSpaces.linearToRec709 g, ImageSpaces.linearToRec709 b, 0.0) end)
    | Image.Rec2100Pq =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToRec2020, xyz)
          in (ImageSpaces.linearToPq r, ImageSpaces.linearToPq g, ImageSpaces.linearToPq b, 0.0) end)
    | Image.Rec2100Hlg =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToRec2020, xyz)
          in (ImageSpaces.linearToHlg r, ImageSpaces.linearToHlg g, ImageSpaces.linearToHlg b, 0.0) end)
    | Image.CustomRgbChromaticities {chromaticities, gamma} =>
        let
          val mInv = ImageSpaces.mat3InvertExn (ImageSpaces.rgbPrimariesToD50 chromaticities)
          val invG = 1.0 / gamma
        in
          fn xyz =>
            let val (r, g, b) = ImageSpaces.mat3MulVec (mInv, xyz)
            in (ImageSpaces.signedPow (r, invG),
                ImageSpaces.signedPow (g, invG),
                ImageSpaces.signedPow (b, invG),
                0.0)
            end
        end
    | Image.YCbCrBt601Full =>
        (fn xyz =>
          let
            val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
            val (y, cb, cr) = ImageSpaces.rgbToYcbcr601Full
              (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b)
          in (y, cb, cr, 0.0) end)
    | Image.YCbCrBt601Limited =>
        (fn xyz =>
          let
            val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
            val (y, cb, cr) = ImageSpaces.rgbToYcbcr601Limited
              (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b)
          in (y, cb, cr, 0.0) end)
    | Image.YCbCrBt709Full =>
        (fn xyz =>
          let
            val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
            val (y, cb, cr) = ImageSpaces.rgbToYcbcr709Full
              (ImageSpaces.linearToRec709 r, ImageSpaces.linearToRec709 g, ImageSpaces.linearToRec709 b)
          in (y, cb, cr, 0.0) end)
    | Image.YCbCrBt2020Full =>
        (fn xyz =>
          let
            val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToRec2020, xyz)
            val (y, cb, cr) = ImageSpaces.rgbToYcbcr2020Full
              (ImageSpaces.linearToRec709 r, ImageSpaces.linearToRec709 g, ImageSpaces.linearToRec709 b)
          in (y, cb, cr, 0.0) end)
    | Image.DeviceCmyk =>
        (fn xyz =>
          let val (r, g, b) = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
          in ImageSpaces.srgbToDeviceCmyk
               (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b)
          end)
    | Image.CieXyzD65 =>
        (fn xyz =>
          let val (x, y, z) = ImageSpaces.mat3MulVec (ImageSpaces.mXyzD50ToD65, xyz)
          in (x, y, z, 0.0) end)
    | Image.CieXyzD50 =>
        (fn (x, y, z) => (x, y, z, 0.0))
    | Image.CieLabD50 =>
        (fn xyz =>
          let val (l, a, b) = ImageSpaces.xyzD50ToLab xyz
          in (l, a, b, 0.0) end)
    | Image.Oklab =>
        (fn xyz =>
          let
            val rgb = ImageSpaces.mat3MulVec (ImageSpaces.mD50ToSrgb, xyz)
            val (l, a, b) = ImageSpaces.linSrgbToOklab rgb
          in (l, a, b, 0.0) end)
    | Image.IccProfile {profile, ...} =>
        let
          val inv = Icc.fromPcsXyz (profile, intent)
          val n = iccChanCount (Icc.dataSpace profile)
        in
          case n of
            1 =>
              (fn (x, y, z) =>
                let val v = inv {x = x, y = y, z = z}; val g = Vector.sub (v, 0)
                in (g, g, g, 0.0) end)
          | 4 =>
              (fn (x, y, z) =>
                let val v = inv {x = x, y = y, z = z}
                in (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3)) end)
          | _ =>
              (fn (x, y, z) =>
                let val v = inv {x = x, y = y, z = z}
                in (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), 0.0) end)
        end

  (* Compile color transform ONCE per image. *)
  fun compileColorTransform (srcCs : Image.color_space, dstCs : Image.color_space,
                             intent : Icc.rendering_intent)
      : (real * real * real * real) -> (real * real * real * real) =
    if sameColorSpace (srcCs, dstCs) then (fn c => c)
    else
      case (srcCs, dstCs) of
        (Image.IccProfile {profile = p1, ...}, Image.IccProfile {profile = p2, ...}) =>
          let
            val xform = Icc.createTransform {src = p1, dst = p2, intent = intent}
            val n1 = iccChanCount (Icc.dataSpace p1)
            val n2 = iccChanCount (Icc.dataSpace p2)
          in
            if n1 = 3 andalso n2 = 3 then
              (fn (c0, c1, c2, _) =>
                let val (r, g, b) = Icc.applyRgb xform (finiteOr0 c0, finiteOr0 c1, finiteOr0 c2)
                in (r, g, b, 0.0) end)
            else
              (fn (c0, c1, c2, c3) =>
                let
                  val inp =
                    case n1 of
                      1 => Vector.fromList [finiteOr0 c0]
                    | 4 => Vector.fromList [finiteOr0 c0, finiteOr0 c1, finiteOr0 c2, finiteOr0 c3]
                    | _ => Vector.fromList [finiteOr0 c0, finiteOr0 c1, finiteOr0 c2]
                  val out = Icc.applyTransform xform inp
                in
                  case n2 of
                    1 => let val g = Vector.sub (out, 0) in (g, g, g, 0.0) end
                  | 4 => (Vector.sub (out, 0), Vector.sub (out, 1), Vector.sub (out, 2), Vector.sub (out, 3))
                  | _ => (Vector.sub (out, 0), Vector.sub (out, 1), Vector.sub (out, 2), 0.0)
                end)
          end
      | (Image.SRgb, Image.LinearSRgb) =>
          (fn (r, g, b, _) =>
            (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b, 0.0))
      | (Image.LinearSRgb, Image.SRgb) =>
          (fn (r, g, b, _) =>
            (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b, 0.0))
      | (Image.SGray, Image.LinearGray) =>
          (fn (g, _, _, _) =>
            let val y = ImageSpaces.srgbToLinear g in (y, y, y, 0.0) end)
      | (Image.LinearGray, Image.SGray) =>
          (fn (y, _, _, _) =>
            let val g = ImageSpaces.linearToSrgb y in (g, g, g, 0.0) end)
      | (Image.SGray, Image.SRgb) =>
          (fn (g, _, _, _) => (g, g, g, 0.0))
      | (Image.LinearGray, Image.LinearSRgb) =>
          (fn (g, _, _, _) => (g, g, g, 0.0))
      | (Image.DisplayP3, Image.LinearDisplayP3) =>
          (fn (r, g, b, _) =>
            (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b, 0.0))
      | (Image.LinearDisplayP3, Image.DisplayP3) =>
          (fn (r, g, b, _) =>
            (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b, 0.0))
      | (Image.SRgb, Image.YCbCrBt601Full) =>
          (fn (r, g, b, _) =>
            let val (y, cb, cr) = ImageSpaces.rgbToYcbcr601Full (r, g, b) in (y, cb, cr, 0.0) end)
      | (Image.YCbCrBt601Full, Image.SRgb) =>
          (fn (y, cb, cr, _) =>
            let val (r, g, b) = ImageSpaces.ycbcr601FullToRgb (y, cb, cr) in (r, g, b, 0.0) end)
      | (Image.SRgb, Image.YCbCrBt601Limited) =>
          (fn (r, g, b, _) =>
            let val (y, cb, cr) = ImageSpaces.rgbToYcbcr601Limited (r, g, b) in (y, cb, cr, 0.0) end)
      | (Image.YCbCrBt601Limited, Image.SRgb) =>
          (fn (y, cb, cr, _) =>
            let val (r, g, b) = ImageSpaces.ycbcr601LimitedToRgb (y, cb, cr) in (r, g, b, 0.0) end)
      | (Image.Rec709, Image.YCbCrBt709Full) =>
          (fn (r, g, b, _) =>
            let val (y, cb, cr) = ImageSpaces.rgbToYcbcr709Full (r, g, b) in (y, cb, cr, 0.0) end)
      | (Image.YCbCrBt709Full, Image.Rec709) =>
          (fn (y, cb, cr, _) =>
            let val (r, g, b) = ImageSpaces.ycbcr709FullToRgb (y, cb, cr) in (r, g, b, 0.0) end)
      | (Image.Rec2020, Image.YCbCrBt2020Full) =>
          (fn (r, g, b, _) =>
            let val (y, cb, cr) = ImageSpaces.rgbToYcbcr2020Full (r, g, b) in (y, cb, cr, 0.0) end)
      | (Image.YCbCrBt2020Full, Image.Rec2020) =>
          (fn (y, cb, cr, _) =>
            let val (r, g, b) = ImageSpaces.ycbcr2020FullToRgb (y, cb, cr) in (r, g, b, 0.0) end)
      | (Image.SRgb, Image.DeviceCmyk) =>
          (fn (r, g, b, _) => ImageSpaces.srgbToDeviceCmyk (r, g, b))
      | (Image.DeviceCmyk, Image.SRgb) =>
          (fn (c, m, y, k) =>
            let val (r, g, b) = ImageSpaces.deviceCmykToSrgb (c, m, y, k) in (r, g, b, 0.0) end)
      | (Image.LinearSRgb, Image.Oklab) =>
          (fn (r, g, b, _) =>
            let val (l, a, bv) = ImageSpaces.linSrgbToOklab (r, g, b) in (l, a, bv, 0.0) end)
      | (Image.Oklab, Image.LinearSRgb) =>
          (fn (l, a, bv, _) =>
            let val (r, g, b) = ImageSpaces.oklabToLinSrgb (l, a, bv) in (r, g, b, 0.0) end)
      | (Image.SRgb, Image.Oklab) =>
          (fn (r, g, b, _) =>
            let val (l, a, bv) = ImageSpaces.linSrgbToOklab
                  (ImageSpaces.srgbToLinear r, ImageSpaces.srgbToLinear g, ImageSpaces.srgbToLinear b)
            in (l, a, bv, 0.0) end)
      | (Image.Oklab, Image.SRgb) =>
          (fn (l, a, bv, _) =>
            let val (r, g, b) = ImageSpaces.oklabToLinSrgb (l, a, bv)
            in (ImageSpaces.linearToSrgb r, ImageSpaces.linearToSrgb g, ImageSpaces.linearToSrgb b, 0.0) end)
      | (Image.CieXyzD50, Image.CieLabD50) =>
          (fn (x, y, z, _) =>
            let val (l, a, bv) = ImageSpaces.xyzD50ToLab (x, y, z) in (l, a, bv, 0.0) end)
      | (Image.CieLabD50, Image.CieXyzD50) =>
          (fn (l, a, bv, _) =>
            let val (x, y, z) = ImageSpaces.labToXyzD50 (l, a, bv) in (x, y, z, 0.0) end)
      | (Image.CieXyzD65, Image.CieXyzD50) =>
          (fn (x, y, z, _) =>
            let val (x50, y50, z50) = ImageSpaces.mat3MulVec (ImageSpaces.mXyzD65ToD50, (finiteOr0 x, finiteOr0 y, finiteOr0 z))
            in (x50, y50, z50, 0.0) end)
      | (Image.CieXyzD50, Image.CieXyzD65) =>
          (fn (x, y, z, _) =>
            let val (x65, y65, z65) = ImageSpaces.mat3MulVec (ImageSpaces.mXyzD50ToD65, (finiteOr0 x, finiteOr0 y, finiteOr0 z))
            in (x65, y65, z65, 0.0) end)
      | _ =>
          let
            val toD50 = compileToD50 (srcCs, intent)
            val fromD50 = compileFromD50 (dstCs, intent)
          in
            fn c => fromD50 (toD50 c)
          end

  (* ---- Fast integer and LUT loops for hot paths ---- *)

  (* Returns true if no per-pixel alpha multiplication/division is required. *)
  fun noAlphaMath (srcLay : Image.pixel_layout, srcAlpha : Image.alpha_mode,
                   dstAlpha : Image.alpha_mode) : bool =
    case (srcAlpha, dstAlpha) of
      (Image.Opaque, _) => true
    | (Image.Unassociated, Image.Unassociated) => true
    | (Image.Premultiplied, Image.Premultiplied) => true
    | (Image.Premultiplied, Image.Opaque) => true
    | _ => not (Image.hasAlpha srcLay)

  fun tryFastPath (img : Image.t, dstLay : Image.pixel_layout,
                   dstCs : Image.color_space, dstAlpha : Image.alpha_mode)
      : Image.t option =
    let
      val w = Image.width img
      val h = Image.height img
      val srcLay = Image.layout img
      val srcCs = Image.colorSpace img
      val srcAlpha = Image.alphaMode img
      val {bytes = src, offset = srcOff, pitch = srcPitch} = Image.rawBytes img
      val sameCs = sameColorSpace (srcCs, dstCs)
      val plainAlpha = noAlphaMath (srcLay, srcAlpha, dstAlpha)

      val forceOpaqueAlpha = (srcAlpha = Image.Opaque orelse dstAlpha = Image.Opaque)

      fun finish (dLay, dCs, dAlpha, dArr) =
        SOME (Image.fromBytes {
          width = w, height = h, layout = dLay,
          colorSpace = dCs, alpha = dAlpha,
          bytes = Word8Array.vector dArr
        })
    in
      if not plainAlpha then NONE
      else if sameCs then
        case (srcLay, dstLay) of
          (Image.Rgb8, Image.Rgba8) =>
            let
              val dRow = w * 4
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 3; val dp = dr + x * 4
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp + 2));
                          Word8Array.update (dst, dp + 3, 0w255);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Rgb8, Image.Bgra8) =>
            let
              val dRow = w * 4
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 3; val dp = dr + x * 4
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp + 2));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp));
                          Word8Array.update (dst, dp + 3, 0w255);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Rgba8, Image.Bgra8) =>
            let
              val dRow = w * 4
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 4; val dp = dr + x * 4
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp + 2));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp));
                          Word8Array.update (dst, dp + 3,
                            if forceOpaqueAlpha then 0w255 else Word8Vector.sub (src, sp + 3));
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Bgra8, Image.Rgba8) =>
            let
              val dRow = w * 4
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 4; val dp = dr + x * 4
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp + 2));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp));
                          Word8Array.update (dst, dp + 3,
                            if forceOpaqueAlpha then 0w255 else Word8Vector.sub (src, sp + 3));
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Rgba8, Image.Rgb8) =>
            let
              val dRow = w * 3
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 4; val dp = dr + x * 3
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp + 2));
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Bgra8, Image.Rgb8) =>
            let
              val dRow = w * 3
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 4; val dp = dr + x * 3
                        in
                          Word8Array.update (dst, dp, Word8Vector.sub (src, sp + 2));
                          Word8Array.update (dst, dp + 1, Word8Vector.sub (src, sp + 1));
                          Word8Array.update (dst, dp + 2, Word8Vector.sub (src, sp));
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Rgb16, Image.Rgba16) =>
            let
              val dRow = w * 8
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * 6; val dp = dr + x * 8
                        in
                          ImagePack.copyPixelBytes (src, sp, dst, dp, 6);
                          Word8Array.update (dst, dp + 6, 0w255);
                          Word8Array.update (dst, dp + 7, 0w255);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Rgba16, Image.Rgb16) =>
            let
              val dRow = w * 6
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else (ImagePack.copyPixelBytes (src, sr + x * 8, dst, dr + x * 6, 6);
                            loopX (x + 1))
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Indexed8 pal, Image.Rgba8) =>
            let
              val dRow = w * 4
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let
                          val (r, g, b, a) = ImagePack.paletteEntry (pal, ImagePack.u8Vec (src, sr + x))
                          val dp = dr + x * 4
                        in
                          Word8Array.update (dst, dp, r);
                          Word8Array.update (dst, dp + 1, g);
                          Word8Array.update (dst, dp + 2, b);
                          Word8Array.update (dst, dp + 3, if forceOpaqueAlpha then 0w255 else a);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | (Image.Indexed8 pal, Image.Rgb8) =>
            let
              val dRow = w * 3
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let
                          val (r, g, b, _) = ImagePack.paletteEntry (pal, ImagePack.u8Vec (src, sr + x))
                          val dp = dr + x * 3
                        in
                          Word8Array.update (dst, dp, r);
                          Word8Array.update (dst, dp + 1, g);
                          Word8Array.update (dst, dp + 2, b);
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        | _ =>
            (* Same-channel-count 8-bit <-> 16-bit exact integer scaling. *)
            let
              fun scale8To16 (chans : int) =
                let
                  val sRow = w * chans
                  val dRow = w * chans * 2
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopI i =
                          if i >= sRow then ()
                          else
                            let val b = Word8Vector.sub (src, sr + i)
                            in
                              (* v8 * 257 has low byte = b and high byte = b! *)
                              Word8Array.update (dst, dr + i * 2, b);
                              Word8Array.update (dst, dr + i * 2 + 1, b);
                              loopI (i + 1)
                            end
                      in loopI 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end

              fun scale16To8 (chans : int) =
                let
                  val dRow = w * chans
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopI i =
                          if i >= dRow then ()
                          else
                            let val v16 = ImagePack.readU16LeVec (src, sr + i * 2)
                            in
                              Word8Array.update (dst, dr + i, ImagePack.u16ToU8 v16);
                              loopI (i + 1)
                            end
                      in loopI 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            in
              case (srcLay, dstLay) of
                (Image.Gray8, Image.Gray16) => scale8To16 1
              | (Image.GrayAlpha8, Image.GrayAlpha16) =>
                  if forceOpaqueAlpha then NONE else scale8To16 2
              | (Image.Rgb8, Image.Rgb16) => scale8To16 3
              | (Image.Rgba8, Image.Rgba16) =>
                  if forceOpaqueAlpha then NONE else scale8To16 4
              | (Image.Cmyk8, Image.Cmyk16) => scale8To16 4
              | (Image.Gray16, Image.Gray8) => scale16To8 1
              | (Image.GrayAlpha16, Image.GrayAlpha8) =>
                  if forceOpaqueAlpha then NONE else scale16To8 2
              | (Image.Rgb16, Image.Rgb8) => scale16To8 3
              | (Image.Rgba16, Image.Rgba8) =>
                  if forceOpaqueAlpha then NONE else scale16To8 4
              | (Image.Cmyk16, Image.Cmyk8) => scale16To8 4
              | _ => NONE
            end
      else
        (* Fast LUT cross-space paths: SRgb <-> LinearSRgb and SGray <-> LinearGray on 8-bit *)
        let
          fun applyByteLutRgb (lut : Word8.word vector, chans : int, hasA : bool) =
            let
              val dRow = w * chans
              val dst = Word8Array.array (h * dRow, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * dRow
                    fun loopX x =
                      if x >= w then ()
                      else
                        let val sp = sr + x * chans; val dp = dr + x * chans
                        in
                          Word8Array.update (dst, dp, Vector.sub (lut, ImagePack.u8Vec (src, sp)));
                          Word8Array.update (dst, dp + 1, Vector.sub (lut, ImagePack.u8Vec (src, sp + 1)));
                          Word8Array.update (dst, dp + 2, Vector.sub (lut, ImagePack.u8Vec (src, sp + 2)));
                          (if hasA then
                             Word8Array.update (dst, dp + 3,
                               if forceOpaqueAlpha then 0w255 else Word8Vector.sub (src, sp + 3))
                           else ());
                          loopX (x + 1)
                        end
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end

          fun applyByteLutGray (lut : Word8.word vector) =
            let
              val dst = Word8Array.array (h * w, 0w0)
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val sr = srcOff + y * srcPitch
                    val dr = y * w
                    fun loopX x =
                      if x >= w then ()
                      else (Word8Array.update (dst, dr + x, Vector.sub (lut, ImagePack.u8Vec (src, sr + x)));
                            loopX (x + 1))
                  in loopX 0; loopY (y + 1) end
              val () = loopY 0
            in finish (dstLay, dstCs, dstAlpha, dst) end
        in
          (* Only use direct LUT when source is not Premultiplied (cross-space Premultiplied needs unpremul). *)
          if srcAlpha = Image.Premultiplied then NONE
          else
            case (srcCs, dstCs, srcLay, dstLay) of
              (Image.SRgb, Image.LinearSRgb, Image.Rgb8, Image.Rgb8) =>
                applyByteLutRgb (ImageSpaces.srgb8ToLinear8, 3, false)
            | (Image.SRgb, Image.LinearSRgb, Image.Rgba8, Image.Rgba8) =>
                applyByteLutRgb (ImageSpaces.srgb8ToLinear8, 4, true)
            | (Image.SRgb, Image.LinearSRgb, Image.Bgra8, Image.Bgra8) =>
                applyByteLutRgb (ImageSpaces.srgb8ToLinear8, 4, true)
            | (Image.LinearSRgb, Image.SRgb, Image.Rgb8, Image.Rgb8) =>
                applyByteLutRgb (ImageSpaces.linear8ToSrgb8, 3, false)
            | (Image.LinearSRgb, Image.SRgb, Image.Rgba8, Image.Rgba8) =>
                applyByteLutRgb (ImageSpaces.linear8ToSrgb8, 4, true)
            | (Image.LinearSRgb, Image.SRgb, Image.Bgra8, Image.Bgra8) =>
                applyByteLutRgb (ImageSpaces.linear8ToSrgb8, 4, true)
            | (Image.SGray, Image.LinearGray, Image.Gray8, Image.Gray8) =>
                applyByteLutGray ImageSpaces.srgb8ToLinear8
            | (Image.LinearGray, Image.SGray, Image.Gray8, Image.Gray8) =>
                applyByteLutGray ImageSpaces.linear8ToSrgb8
            | (Image.SGray, Image.SRgb, Image.Gray8, Image.Rgb8) =>
                let
                  val dRow = w * 3
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val g = Word8Vector.sub (src, sr + x); val dp = dr + x * 3
                            in
                              Word8Array.update (dst, dp, g);
                              Word8Array.update (dst, dp + 1, g);
                              Word8Array.update (dst, dp + 2, g);
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | (Image.SGray, Image.SRgb, Image.Gray8, Image.Rgba8) =>
                let
                  val dRow = w * 4
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val g = Word8Vector.sub (src, sr + x); val dp = dr + x * 4
                            in
                              Word8Array.update (dst, dp, g);
                              Word8Array.update (dst, dp + 1, g);
                              Word8Array.update (dst, dp + 2, g);
                              Word8Array.update (dst, dp + 3, 0w255);
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | (Image.LinearGray, Image.LinearSRgb, Image.Gray8, Image.Rgb8) =>
                let
                  val dRow = w * 3
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val g = Word8Vector.sub (src, sr + x); val dp = dr + x * 3
                            in
                              Word8Array.update (dst, dp, g);
                              Word8Array.update (dst, dp + 1, g);
                              Word8Array.update (dst, dp + 2, g);
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | (Image.SRgb, Image.LinearSRgb, Image.Rgb8, Image.Rgb16) =>
                let
                  val dRow = w * 6
                  val dst = Word8Array.array (h * dRow, 0w0)
                  val lut = ImageSpaces.srgb8ToLinear16
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val sp = sr + x * 3; val dp = dr + x * 6
                            in
                              ImagePack.writeU16LeArr (dst, dp, Vector.sub (lut, ImagePack.u8Vec (src, sp)));
                              ImagePack.writeU16LeArr (dst, dp + 2, Vector.sub (lut, ImagePack.u8Vec (src, sp + 1)));
                              ImagePack.writeU16LeArr (dst, dp + 4, Vector.sub (lut, ImagePack.u8Vec (src, sp + 2)));
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | (Image.LinearSRgb, Image.SRgb, Image.Float32x4, Image.Rgb8) =>
                let
                  val dRow = w * 3
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val sp = sr + x * 16; val dp = dr + x * 3
                            in
                              Word8Array.update (dst, dp, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp)));
                              Word8Array.update (dst, dp + 1, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp + 4)));
                              Word8Array.update (dst, dp + 2, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp + 8)));
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | (Image.LinearSRgb, Image.SRgb, Image.Float32x4, Image.Rgba8) =>
                let
                  val dRow = w * 4
                  val dst = Word8Array.array (h * dRow, 0w0)
                  fun loopY y =
                    if y >= h then ()
                    else
                      let
                        val sr = srcOff + y * srcPitch
                        val dr = y * dRow
                        fun loopX x =
                          if x >= w then ()
                          else
                            let val sp = sr + x * 16; val dp = dr + x * 4
                            in
                              Word8Array.update (dst, dp, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp)));
                              Word8Array.update (dst, dp + 1, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp + 4)));
                              Word8Array.update (dst, dp + 2, ImageSpaces.linearToSrgb8Fast (ImagePack.readF32LeVec (src, sp + 8)));
                              Word8Array.update (dst, dp + 3,
                                if forceOpaqueAlpha then 0w255
                                else ImagePack.f64ToU8 (ImagePack.readF32LeVec (src, sp + 12)));
                              loopX (x + 1)
                            end
                      in loopX 0; loopY (y + 1) end
                  val () = loopY 0
                in finish (dstLay, dstCs, dstAlpha, dst) end
            | _ => NONE
        end
    end

  (* ---- Core general conversion engine ---- *)

  fun ditherToTag RoundNearest = 0
    | ditherToTag OrderedBayer4x4 = 1
    | ditherToTag FloydSteinberg = 2

  fun validateTarget {layout = dstLay, colorSpace = dstCs, alpha = dstAlpha} : unit =
    let
      val () =
        case dstLay of
          Image.Indexed8 pal =>
            let val n = Word8Vector.length pal
            in
              if n < 4 orelse n > 1024 orelse n mod 4 <> 0 then
                fail (Image.InvalidPalette, "convertWith: invalid Indexed8 palette length")
              else ()
            end
        | _ => ()
      val () =
        if Image.isCompatibleColorSpace (dstLay, dstCs) then ()
        else fail (Image.IncompatibleColorSpace, "convertWith: incompatible target layout and color space")
      val () =
        case dstAlpha of
          Image.Opaque => ()
        | Image.Unassociated =>
            if Image.hasAlpha dstLay then ()
            else fail (Image.IncompatibleAlphaMode, "convertWith: target layout does not support Unassociated alpha")
        | Image.Premultiplied =>
            if Image.hasAlpha dstLay then ()
            else fail (Image.IncompatibleAlphaMode, "convertWith: target layout does not support Premultiplied alpha")
    in
      ()
    end

  fun writeQuantizedPixel (dstLay : Image.pixel_layout, dst : Word8Array.array,
                           off : int, q0 : int, q1 : int, q2 : int, q3 : int) : unit =
    case dstLay of
      Image.Gray8 => Word8Array.update (dst, off, Word8.fromInt q0)
    | Image.GrayAlpha8 =>
        (Word8Array.update (dst, off, Word8.fromInt q0);
         Word8Array.update (dst, off + 1, Word8.fromInt q3))
    | Image.Rgb8 =>
        (Word8Array.update (dst, off, Word8.fromInt q0);
         Word8Array.update (dst, off + 1, Word8.fromInt q1);
         Word8Array.update (dst, off + 2, Word8.fromInt q2))
    | Image.Rgba8 =>
        (Word8Array.update (dst, off, Word8.fromInt q0);
         Word8Array.update (dst, off + 1, Word8.fromInt q1);
         Word8Array.update (dst, off + 2, Word8.fromInt q2);
         Word8Array.update (dst, off + 3, Word8.fromInt q3))
    | Image.Bgra8 =>
        (Word8Array.update (dst, off, Word8.fromInt q2);
         Word8Array.update (dst, off + 1, Word8.fromInt q1);
         Word8Array.update (dst, off + 2, Word8.fromInt q0);
         Word8Array.update (dst, off + 3, Word8.fromInt q3))
    | Image.Cmyk8 =>
        (Word8Array.update (dst, off, Word8.fromInt q0);
         Word8Array.update (dst, off + 1, Word8.fromInt q1);
         Word8Array.update (dst, off + 2, Word8.fromInt q2);
         Word8Array.update (dst, off + 3, Word8.fromInt q3))
    | Image.Gray16 => ImagePack.writeU16LeArr (dst, off, q0)
    | Image.GrayAlpha16 =>
        (ImagePack.writeU16LeArr (dst, off, q0);
         ImagePack.writeU16LeArr (dst, off + 2, q3))
    | Image.Rgb16 =>
        (ImagePack.writeU16LeArr (dst, off, q0);
         ImagePack.writeU16LeArr (dst, off + 2, q1);
         ImagePack.writeU16LeArr (dst, off + 4, q2))
    | Image.Rgba16 =>
        (ImagePack.writeU16LeArr (dst, off, q0);
         ImagePack.writeU16LeArr (dst, off + 2, q1);
         ImagePack.writeU16LeArr (dst, off + 4, q2);
         ImagePack.writeU16LeArr (dst, off + 6, q3))
    | Image.Cmyk16 =>
        (ImagePack.writeU16LeArr (dst, off, q0);
         ImagePack.writeU16LeArr (dst, off + 2, q1);
         ImagePack.writeU16LeArr (dst, off + 4, q2);
         ImagePack.writeU16LeArr (dst, off + 6, q3))
    | _ => ()

  fun layoutMaxLevel (lay : Image.pixel_layout) : int =
    case lay of
      Image.Gray16 => 65535
    | Image.GrayAlpha16 => 65535
    | Image.Rgb16 => 65535
    | Image.Rgba16 => 65535
    | Image.Cmyk16 => 65535
    | _ => 255

  fun convertWith (opts as {layout = dstLay, colorSpace = dstCs, alpha = dstAlpha,
                            intent, dither}) (img : Image.t) : Image.t =
    let
      val () = validateTarget {layout = dstLay, colorSpace = dstCs, alpha = dstAlpha}
      val () =
        let
          val w = Image.width img
          val h = Image.height img
          val dstBpp = Image.bytesPerPixel dstLay
        in
          case ImagePack.safeRowBytes (w, h, dstBpp) of
            NONE => fail (Image.InvalidDimensions, "convertWith: target row byte width overflows")
          | SOME rb =>
              (case ImagePack.safeCompactBytes (h, rb) of
                 NONE => fail (Image.InvalidDimensions, "convertWith: target image byte size overflows")
               | SOME _ => ())
        end
      val srcLay = Image.layout img
      val srcCs = Image.colorSpace img
      val srcAlpha = Image.alphaMode img
      val sameCs = sameColorSpace (srcCs, dstCs)
    in
      (* Identity shortcut *)
      if sameLayout (srcLay, dstLay) andalso sameCs andalso srcAlpha = dstAlpha
         andalso dither = RoundNearest
      then img
      else
        (* Fast integer / LUT path for RoundNearest *)
        case (if dither = RoundNearest then tryFastPath (img, dstLay, dstCs, dstAlpha) else NONE) of
          SOME fastImg => fastImg
        | NONE =>
            (* Special handling for Indexed8 destination: convert to Rgba8 in dstCs, then map to palette *)
            (case dstLay of
               Image.Indexed8 pal =>
                 let
                   val rgbaImg = convertWith {
                     layout = Image.Rgba8,
                     colorSpace = dstCs,
                     alpha = dstAlpha,
                     intent = intent,
                     dither = RoundNearest
                   } img
                   val rgbaBytes = Image.toCompactBytes rgbaImg
                   val hasTrans =
                     let
                       val n = Word8Vector.length pal div 4
                       fun findT i =
                         if i >= n then false
                         else if Word8.toInt (Word8Vector.sub (pal, i * 4 + 3)) < 128 then true
                         else findT (i + 1)
                     in findT 0 end
                   val indices = ImageQuant.mapToIndexed8 {
                     width = Image.width img,
                     height = Image.height img,
                     rgbaBytes = rgbaBytes,
                     palette = pal,
                     hasTransparent = hasTrans,
                     ditherTag = ditherToTag dither
                   }
                 in
                   Image.fromBytes {
                     width = Image.width img,
                     height = Image.height img,
                     layout = Image.Indexed8 pal,
                     colorSpace = dstCs,
                     alpha = dstAlpha,
                     bytes = indices
                   }
                 end
             | _ =>
                 let
                   val w = Image.width img
                   val h = Image.height img
                   val srcIsCmyk = isCmykLayout srcLay orelse isCmykSpace srcCs
                   val dstIsCmyk = isCmykLayout dstLay orelse isCmykSpace dstCs
                   val srcHasA = Image.hasAlpha srcLay andalso not srcIsCmyk
                   val colorXform = compileColorTransform (srcCs, dstCs, intent)

                   (* Process a single pixel from source (x, y) to destination 4 floats. *)
                   fun evalPixel (x : int, y : int) : real * real * real * real =
                     let
                       val (s0, s1, s2, s3) = Image.getChannelsF64 (img, x, y)
                       val alphaVal =
                         if srcIsCmyk orelse not srcHasA orelse srcAlpha = Image.Opaque then 1.0
                         else clamp01 s3
                     in
                       if sameCs andalso srcAlpha = Image.Premultiplied
                          andalso (dstAlpha = Image.Premultiplied orelse dstAlpha = Image.Opaque)
                          andalso not srcIsCmyk andalso not dstIsCmyk
                       then
                         (s0, s1, s2, if dstAlpha = Image.Opaque then 1.0 else alphaVal)
                       else
                         let
                           (* Step 1: obtain unassociated source color channels *)
                           val (u0, u1, u2, u3) =
                             if srcIsCmyk then (s0, s1, s2, s3)
                             else if srcAlpha = Image.Premultiplied then
                               if alphaVal <= 1e~12 then (0.0, 0.0, 0.0, 0.0)
                               else
                                 let val invA = 1.0 / alphaVal
                                 in (s0 * invA, s1 * invA, s2 * invA, 0.0) end
                             else (s0, s1, s2, 0.0)
                           (* Step 2: color-space conversion in unassociated coordinates *)
                           val (d0, d1, d2, d3) = colorXform (u0, u1, u2, u3)
                         in
                           (* Step 3: apply destination alpha association *)
                           if dstIsCmyk then (d0, d1, d2, d3)
                           else
                             case dstAlpha of
                               Image.Unassociated => (d0, d1, d2, alphaVal)
                             | Image.Premultiplied =>
                                 if alphaVal <= 1e~12 then (0.0, 0.0, 0.0, 0.0)
                                 else (d0 * alphaVal, d1 * alphaVal, d2 * alphaVal, alphaVal)
                             | Image.Opaque =>
                                 if alphaVal <= 1e~12 then (0.0, 0.0, 0.0, 1.0)
                                 else if alphaVal >= 1.0 - 1e~12 then (d0, d1, d2, 1.0)
                                 else (d0 * alphaVal, d1 * alphaVal, d2 * alphaVal, 1.0)
                         end
                     end
                 in
                   if isFloatLayout dstLay then
                     Image.tabulate {
                       width = w, height = h, layout = dstLay,
                       colorSpace = dstCs, alpha = dstAlpha
                     } evalPixel
                   else
                     let
                       val bpp = Image.bytesPerPixel dstLay
                       val dRow = w * bpp
                       val dst = Word8Array.array (h * dRow, 0w0)
                       val maxLvl = layoutMaxLevel dstLay
                       val maxLvlR = Real.fromInt maxLvl
                       val invMaxLvlR = 1.0 / maxLvlR
                     in
                       case dither of
                         RoundNearest =>
                           let
                             fun loopY y =
                               if y >= h then ()
                               else
                                 let
                                   val dr = y * dRow
                                   fun loopX x =
                                     if x >= w then ()
                                     else
                                       let
                                         val (c0, c1, c2, c3) = evalPixel (x, y)
                                         val q0 = clampInt (0, maxLvl, Real.floor (clamp01 c0 * maxLvlR + 0.5))
                                         val q1 = clampInt (0, maxLvl, Real.floor (clamp01 c1 * maxLvlR + 0.5))
                                         val q2 = clampInt (0, maxLvl, Real.floor (clamp01 c2 * maxLvlR + 0.5))
                                         val q3 = clampInt (0, maxLvl, Real.floor (clamp01 c3 * maxLvlR + 0.5))
                                       in
                                         writeQuantizedPixel (dstLay, dst, dr + x * bpp, q0, q1, q2, q3);
                                         loopX (x + 1)
                                       end
                                 in loopX 0; loopY (y + 1) end
                             val () = loopY 0
                           in
                             Image.fromBytes {
                               width = w, height = h, layout = dstLay,
                               colorSpace = dstCs, alpha = dstAlpha,
                               bytes = Word8Array.vector dst
                             }
                           end
                       | OrderedBayer4x4 =>
                           let
                             fun loopY y =
                               if y >= h then ()
                               else
                                 let
                                   val dr = y * dRow
                                   fun loopX x =
                                     if x >= w then ()
                                     else
                                       let
                                         val (c0, c1, c2, c3) = evalPixel (x, y)
                                         val q0 = ImageQuant.quantizeBayer (c0, maxLvl, x, y)
                                         val q1 = ImageQuant.quantizeBayer (c1, maxLvl, x, y)
                                         val q2 = ImageQuant.quantizeBayer (c2, maxLvl, x, y)
                                         val q3 = ImageQuant.quantizeBayer (c3, maxLvl, x, y)
                                       in
                                         writeQuantizedPixel (dstLay, dst, dr + x * bpp, q0, q1, q2, q3);
                                         loopX (x + 1)
                                       end
                                 in loopX 0; loopY (y + 1) end
                             val () = loopY 0
                           in
                             Image.fromBytes {
                               width = w, height = h, layout = dstLay,
                               colorSpace = dstCs, alpha = dstAlpha,
                               bytes = Word8Array.vector dst
                             }
                           end
                       | FloydSteinberg =>
                           let
                             val curErr = Array.array (w * 4, 0.0)
                             val nextErr = Array.array (w * 4, 0.0)
                             val w7 = 7.0 / 16.0
                             val w3 = 3.0 / 16.0
                             val w5 = 5.0 / 16.0
                             val w1 = 1.0 / 16.0
                             fun clampErr e =
                               if e < ~0.5 then ~0.5 else if e > 0.5 then 0.5 else e
                             fun addErr (arr, x, e0, e1, e2, e3, wt) =
                               if x < 0 orelse x >= w then ()
                               else
                                 let val base = x * 4
                                 in
                                   Array.update (arr, base, Array.sub (arr, base) + e0 * wt);
                                   Array.update (arr, base + 1, Array.sub (arr, base + 1) + e1 * wt);
                                   Array.update (arr, base + 2, Array.sub (arr, base + 2) + e2 * wt);
                                   Array.update (arr, base + 3, Array.sub (arr, base + 3) + e3 * wt)
                                 end
                             fun advanceErr i =
                               if i >= w * 4 then ()
                               else (Array.update (curErr, i, Array.sub (nextErr, i));
                                     Array.update (nextErr, i, 0.0);
                                     advanceErr (i + 1))
                             fun loopY y =
                               if y >= h then ()
                               else
                                 let
                                   val dr = y * dRow
                                   fun loopX x =
                                     if x >= w then ()
                                     else
                                       let
                                         val (c0, c1, c2, c3) = evalPixel (x, y)
                                         val eb = x * 4
                                         val t0 = clamp01 (c0 + Array.sub (curErr, eb))
                                         val t1 = clamp01 (c1 + Array.sub (curErr, eb + 1))
                                         val t2 = clamp01 (c2 + Array.sub (curErr, eb + 2))
                                         val t3 = clamp01 (c3 + Array.sub (curErr, eb + 3))
                                         val q0 = clampInt (0, maxLvl, Real.floor (t0 * maxLvlR + 0.5))
                                         val q1 = clampInt (0, maxLvl, Real.floor (t1 * maxLvlR + 0.5))
                                         val q2 = clampInt (0, maxLvl, Real.floor (t2 * maxLvlR + 0.5))
                                         val q3 = clampInt (0, maxLvl, Real.floor (t3 * maxLvlR + 0.5))
                                         val e0 = clampErr (t0 - Real.fromInt q0 * invMaxLvlR)
                                         val e1 = clampErr (t1 - Real.fromInt q1 * invMaxLvlR)
                                         val e2 = clampErr (t2 - Real.fromInt q2 * invMaxLvlR)
                                         val e3 = clampErr (t3 - Real.fromInt q3 * invMaxLvlR)
                                       in
                                         writeQuantizedPixel (dstLay, dst, dr + x * bpp, q0, q1, q2, q3);
                                         addErr (curErr, x + 1, e0, e1, e2, e3, w7);
                                         addErr (nextErr, x - 1, e0, e1, e2, e3, w3);
                                         addErr (nextErr, x, e0, e1, e2, e3, w5);
                                         addErr (nextErr, x + 1, e0, e1, e2, e3, w1);
                                         loopX (x + 1)
                                       end
                                 in
                                   loopX 0;
                                   advanceErr 0;
                                   loopY (y + 1)
                                 end
                             val () = loopY 0
                           in
                             Image.fromBytes {
                               width = w, height = h, layout = dstLay,
                               colorSpace = dstCs, alpha = dstAlpha,
                               bytes = Word8Array.vector dst
                             }
                           end
                     end
                 end)
    end

  fun convert {layout = dstLay, colorSpace = dstCs} (img : Image.t) : Image.t =
    let
      val dstAlpha =
        if Image.hasAlpha dstLay then Image.alphaMode img
        else Image.Opaque
      val intent =
        case dstCs of
          Image.IccProfile {intent, ...} => intent
        | _ =>
            (case Image.colorSpace img of
               Image.IccProfile {intent, ...} => intent
             | _ => Icc.RelativeColorimetric)
    in
      convertWith {
        layout = dstLay,
        colorSpace = dstCs,
        alpha = dstAlpha,
        intent = intent,
        dither = RoundNearest
      } img
    end

  fun convertAlpha (targetAlpha : Image.alpha_mode) (img : Image.t) : Image.t =
    let
      val intent =
        case Image.colorSpace img of
          Image.IccProfile {intent, ...} => intent
        | _ => Icc.RelativeColorimetric
    in
      convertWith {
        layout = Image.layout img,
        colorSpace = Image.colorSpace img,
        alpha = targetAlpha,
        intent = intent,
        dither = RoundNearest
      } img
    end

  fun quantizeToIndexed8 {maxColors, dither} (img : Image.t) : Image.t =
    let
      val () =
        if maxColors < 1 orelse maxColors > 256 then
          fail (Image.InvalidPalette, "quantizeToIndexed8: maxColors must be between 1 and 256")
        else ()
      val dummyPal = Word8Vector.fromList [0w0, 0w0, 0w0, 0w255]
      val srcCs = Image.colorSpace img
      val targetCs =
        if Image.isCompatibleColorSpace (Image.Indexed8 dummyPal, srcCs) then srcCs
        else Image.SRgb
      val targetIntent =
        case targetCs of
          Image.IccProfile {intent, ...} => intent
        | _ =>
            (case srcCs of
               Image.IccProfile {intent, ...} => intent
             | _ => Icc.RelativeColorimetric)
      val rgbaImg = convertWith {
        layout = Image.Rgba8,
        colorSpace = targetCs,
        alpha = if Image.alphaMode img = Image.Opaque then Image.Opaque else Image.Unassociated,
        intent = targetIntent,
        dither = RoundNearest
      } img
      val w = Image.width rgbaImg
      val h = Image.height rgbaImg
      val rgbaBytes = Image.toCompactBytes rgbaImg
      val {palette, hasTransparent, hasSemiAlpha} = ImageQuant.buildPalette {
        width = w,
        height = h,
        rgbaBytes = rgbaBytes,
        maxColors = maxColors
      }
      val indices = ImageQuant.mapToIndexed8 {
        width = w,
        height = h,
        rgbaBytes = rgbaBytes,
        palette = palette,
        hasTransparent = hasTransparent,
        ditherTag = ditherToTag dither
      }
      val outAlpha =
        if Image.alphaMode img = Image.Opaque andalso not hasSemiAlpha then Image.Opaque
        else Image.Unassociated
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Indexed8 palette,
        colorSpace = targetCs,
        alpha = outAlpha,
        bytes = indices
      }
    end

  (* ---- lib/color interop ---- *)

  fun toColor (img : Image.t, x : int, y : int) : Color.t =
    let
      val (c0, c1, c2, c3) = Image.getChannelsF64 (img, x, y)
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val am = Image.alphaMode img
      val isCmyk = isCmykLayout lay orelse isCmykSpace cs
      val a =
        if isCmyk orelse not (Image.hasAlpha lay) orelse am = Image.Opaque then 1.0
        else clamp01 c3
      val (u0, u1, u2, u3) =
        if isCmyk then (c0, c1, c2, c3)
        else if am = Image.Premultiplied then
          if a <= 1e~12 then (0.0, 0.0, 0.0, 0.0)
          else let val inv = 1.0 / a in (c0 * inv, c1 * inv, c2 * inv, 0.0) end
        else (c0, c1, c2, 0.0)
    in
      case cs of
        Image.SRgb => Color.fromSrgb {r = u0, g = u1, b = u2, a = a}
      | Image.LinearSRgb => Color.fromLinearRgb {r = u0, g = u1, b = u2, a = a}
      | Image.SGray => Color.fromSrgb {r = u0, g = u0, b = u0, a = a}
      | Image.LinearGray => Color.fromLinearRgb {r = u0, g = u0, b = u0, a = a}
      | Image.CieXyzD65 => Color.fromXyzD65 {x = u0, y = u1, z = u2, a = a}
      | Image.CieLabD50 => Color.fromLab {l = u0, a = u1, b = u2, alpha = a}
      | Image.Oklab => Color.fromOklab {l = u0, a = u1, b = u2, alpha = a}
      | Image.DeviceCmyk => Color.fromCmyk {c = u0, m = u1, y = u2, k = u3, a = a}
      | _ =>
          let
            val intent =
              case cs of
                Image.IccProfile {intent, ...} => intent
              | _ => Icc.RelativeColorimetric
            val xform = compileColorTransform (cs, Image.SRgb, intent)
            val (r, g, b, _) = xform (u0, u1, u2, u3)
          in
            Color.fromSrgb {r = r, g = g, b = b, a = a}
          end
    end

  (* ---- Image quality metrics ---- *)

  fun psnr (img1 : Image.t, img2 : Image.t) : real =
    let
      val w = Image.width img1
      val h = Image.height img1
      val () =
        if w <> Image.width img2 orelse h <> Image.height img2 then
          fail (Image.InvalidDimensions, "psnr: image dimensions must match")
        else ()
      val l1 = Image.layout img1
      val l2 = Image.layout img2
      val cs1 = Image.colorSpace img1
      val cs2 = Image.colorSpace img2
      val a1 = Image.alphaMode img1
      val a2 = Image.alphaMode img2
      val directComparable =
        sameColorSpace (cs1, cs2) andalso a1 = a2
        andalso (isCmykLayout l1 = isCmykLayout l2)
      val (c1Img, c2Img, chans) =
        if directComparable then
          let
            val bothOpaque = (a1 = Image.Opaque andalso a2 = Image.Opaque)
            val n =
              if isGrayLayout l1 andalso isGrayLayout l2 then
                if not bothOpaque andalso (Image.hasAlpha l1 orelse Image.hasAlpha l2) then 2 else 1
              else if isCmykLayout l1 then 4
              else if not bothOpaque andalso (Image.hasAlpha l1 orelse Image.hasAlpha l2) then 4
              else 3
          in
            (img1, img2, n)
          end
        else
          let
            val useAlpha = a1 <> Image.Opaque orelse a2 <> Image.Opaque
            val dstLay = Image.Float64x4
            val dstAlpha = if useAlpha then Image.Unassociated else Image.Opaque
            val p1 = convertWith {
              layout = dstLay, colorSpace = Image.SRgb, alpha = dstAlpha,
              intent = Icc.RelativeColorimetric, dither = RoundNearest
            } img1
            val p2 = convertWith {
              layout = dstLay, colorSpace = Image.SRgb, alpha = dstAlpha,
              intent = Icc.RelativeColorimetric, dither = RoundNearest
            } img2
          in
            (p1, p2, if useAlpha then 4 else 3)
          end

      fun sumSq () =
        let
          fun loopY (y, acc) =
            if y >= h then acc
            else
              let
                fun loopX (x, accX) =
                  if x >= w then accX
                  else
                    let
                      val (r1, g1, b1, al1) = Image.getChannelsF64 (c1Img, x, y)
                      val (r2, g2, b2, al2) = Image.getChannelsF64 (c2Img, x, y)
                      val d =
                        case chans of
                          1 => let val d0 = r1 - r2 in d0 * d0 end
                        | 2 => let val d0 = r1 - r2; val d3 = al1 - al2 in d0 * d0 + d3 * d3 end
                        | 3 =>
                            let val d0 = r1 - r2; val d1 = g1 - g2; val d2 = b1 - b2
                            in d0 * d0 + d1 * d1 + d2 * d2 end
                        | _ =>
                            let
                              val d0 = r1 - r2; val d1 = g1 - g2
                              val d2 = b1 - b2; val d3 = al1 - al2
                            in d0 * d0 + d1 * d1 + d2 * d2 + d3 * d3 end
                    in
                      loopX (x + 1, accX + d)
                    end
              in
                loopY (y + 1, loopX (0, acc))
              end
        in
          loopY (0, 0.0)
        end

      val totalSamples = Real.fromInt w * Real.fromInt h * Real.fromInt chans
      val mse = sumSq () / totalSamples
    in
      if Real.isNan mse then mse
      else if mse <= 0.0 then Real.posInf
      else ~10.0 * (Math.ln mse / Math.ln 10.0)
    end

  fun maxChannelDiff (img1 : Image.t, img2 : Image.t) : int =
    let
      val w = Image.width img1
      val h = Image.height img1
      val () =
        if w <> Image.width img2 orelse h <> Image.height img2 then
          fail (Image.InvalidDimensions, "maxChannelDiff: image dimensions must match")
        else ()
      val l1 = Image.layout img1
      val l2 = Image.layout img2
      val cs1 = Image.colorSpace img1
      val cs2 = Image.colorSpace img2
      val a1 = Image.alphaMode img1
      val a2 = Image.alphaMode img2
      val sameSpace = sameColorSpace (cs1, cs2) andalso a1 = a2
      val bothCmyk = isCmykLayout l1 andalso isCmykLayout l2
    in
      if sameSpace andalso bothCmyk then
        let
          fun loopY (y, mx) =
            if y >= h then mx
            else
              let
                fun loopX (x, mxX) =
                  if x >= w then mxX
                  else
                    let
                      val (c1, m1, y1, k1) = Image.getChannelsF64 (img1, x, y)
                      val (c2, m2, y2, k2) = Image.getChannelsF64 (img2, x, y)
                      val d0 = Int.abs (ImagePack.f64ToU8Int c1 - ImagePack.f64ToU8Int c2)
                      val d1 = Int.abs (ImagePack.f64ToU8Int m1 - ImagePack.f64ToU8Int m2)
                      val d2 = Int.abs (ImagePack.f64ToU8Int y1 - ImagePack.f64ToU8Int y2)
                      val d3 = Int.abs (ImagePack.f64ToU8Int k1 - ImagePack.f64ToU8Int k2)
                      val d = Int.max (Int.max (d0, d1), Int.max (d2, d3))
                    in
                      loopX (x + 1, Int.max (mxX, d))
                    end
              in loopY (y + 1, loopX (0, mx)) end
        in loopY (0, 0) end
      else
        let
          val ignoreAlpha = (a1 = Image.Opaque andalso a2 = Image.Opaque)
          val (p1, p2) =
            if sameSpace andalso not (isCmykLayout l1) andalso not (isCmykLayout l2) then
              (img1, img2)
            else
              let
                val useAlpha = not ignoreAlpha
                val dstLay = if useAlpha then Image.Rgba8 else Image.Rgb8
                val dstAlpha = if useAlpha then Image.Unassociated else Image.Opaque
              in
                (convertWith {
                   layout = dstLay, colorSpace = Image.SRgb, alpha = dstAlpha,
                   intent = Icc.RelativeColorimetric, dither = RoundNearest
                 } img1,
                 convertWith {
                   layout = dstLay, colorSpace = Image.SRgb, alpha = dstAlpha,
                   intent = Icc.RelativeColorimetric, dither = RoundNearest
                 } img2)
              end
          fun loopY (y, mx) =
            if y >= h then mx
            else
              let
                fun loopX (x, mxX) =
                  if x >= w then mxX
                  else
                    let
                      val (r1, g1, b1, al1) = Image.getRgba8 (p1, x, y)
                      val (r2, g2, b2, al2) = Image.getRgba8 (p2, x, y)
                      val d0 = Int.abs (Word8.toInt r1 - Word8.toInt r2)
                      val d1 = Int.abs (Word8.toInt g1 - Word8.toInt g2)
                      val d2 = Int.abs (Word8.toInt b1 - Word8.toInt b2)
                      val d3 = if ignoreAlpha then 0 else Int.abs (Word8.toInt al1 - Word8.toInt al2)
                      val d = Int.max (Int.max (d0, d1), Int.max (d2, d3))
                    in
                      loopX (x + 1, Int.max (mxX, d))
                    end
              in loopY (y + 1, loopX (0, mx)) end
        in loopY (0, 0) end
    end
end
