(* Chromaticity-derived 3x3 RGB<->XYZ matrices, Bradford D65<->D50 adaptation,
   EOTF/OETF transfer functions (sRGB, Adobe RGB, ProPhoto, Rec.709/2020,
   SMPTE ST 2084 PQ, ARIB STD-B67 HLG), YCbCr, CIE Lab D50, Oklab, DeviceCMYK,
   and precomputed 8/12-bit sRGB lookup tables. *)
structure ImageSpaces =
struct
  val clamp01 = ImagePack.clamp01
  val finiteOr0 = ImagePack.finiteOr0
  val clampInt = ImagePack.clampInt

  (* ---- Signed power and cube root ---- *)

  fun signedPow (x : real, p : real) : real =
    let
      val v = finiteOr0 x
    in
      if v < 0.0 then ~(Math.pow (~v, p))
      else if v > 0.0 then Math.pow (v, p)
      else 0.0
    end

  (* ---- 3x3 matrix algebra, ICC D50 illuminant, and Bradford CAT (via ColorSpace) ---- *)

  val mat3MulVec = ColorSpace.mat3MulVec
  val mat3MulMat = ColorSpace.mat3MulMat
  val mat3Invert = ColorSpace.mat3Invert

  fun mat3InvertExn (m : ColorSpace.mat3) : ColorSpace.mat3 =
    case ColorSpace.mat3Invert m of
      SOME inv => inv
    | NONE => m

  val (d50X, d50Y, d50Z) = ColorSpace.d50Icc
  val d50W : ColorSpace.xyz = ColorSpace.d50Icc
  val xyToXyz = ColorSpace.xyToXyz
  val d65W : ColorSpace.xyz = ColorSpace.xyToXyz (0.3127, 0.3290)
  val bradfordMatrix = ColorSpace.bradfordMatrix

  val mXyzD65ToD50 : ColorSpace.mat3 = ColorSpace.bradfordMatrix (d65W, d50W)
  val mXyzD50ToD65 : ColorSpace.mat3 = mat3InvertExn mXyzD65ToD50

  fun rgbPrimariesToD50 {wx, wy, rx, ry, gx, gy, bx, by} : ColorSpace.mat3 =
    ColorSpace.rgbPrimariesToD50 {
      red = (rx, ry),
      green = (gx, gy),
      blue = (bx, by),
      white = (wx, wy),
      d50 = d50W
    }

  (* ---- Standard RGB primary matrices (in D50 PCS) ---- *)

  val srgbPrims = {
    wx = 0.3127, wy = 0.3290,
    rx = 0.64, ry = 0.33,
    gx = 0.30, gy = 0.60,
    bx = 0.15, by = 0.06
  }

  val displayP3Prims = {
    wx = 0.3127, wy = 0.3290,
    rx = 0.68, ry = 0.32,
    gx = 0.265, gy = 0.69,
    bx = 0.15, by = 0.06
  }

  val adobeRgbPrims = {
    wx = 0.3127, wy = 0.3290,
    rx = 0.64, ry = 0.33,
    gx = 0.21, gy = 0.71,
    bx = 0.15, by = 0.06
  }

  val proPhotoPrims = {
    wx = 0.3457, wy = 0.3585,
    rx = 0.7347, ry = 0.2653,
    gx = 0.1596, gy = 0.8404,
    bx = 0.0366, by = 0.0001
  }

  val rec2020Prims = {
    wx = 0.3127, wy = 0.3290,
    rx = 0.708, ry = 0.292,
    gx = 0.170, gy = 0.797,
    bx = 0.131, by = 0.046
  }

  val mSrgbToD50 : ColorSpace.mat3 = rgbPrimariesToD50 srgbPrims
  val mD50ToSrgb : ColorSpace.mat3 = mat3InvertExn mSrgbToD50

  val mP3ToD50 : ColorSpace.mat3 = rgbPrimariesToD50 displayP3Prims
  val mD50ToP3 : ColorSpace.mat3 = mat3InvertExn mP3ToD50

  val mAdobeToD50 : ColorSpace.mat3 = rgbPrimariesToD50 adobeRgbPrims
  val mD50ToAdobe : ColorSpace.mat3 = mat3InvertExn mAdobeToD50

  val mProPhotoToD50 : ColorSpace.mat3 = rgbPrimariesToD50 proPhotoPrims
  val mD50ToProPhoto : ColorSpace.mat3 = mat3InvertExn mProPhotoToD50

  val mRec2020ToD50 : ColorSpace.mat3 = rgbPrimariesToD50 rec2020Prims
  val mD50ToRec2020 : ColorSpace.mat3 = mat3InvertExn mRec2020ToD50

  (* ---- Transfer functions (EOTF and OETF) ---- *)

  (* IEC 61966-2-1 extended sRGB (via ColorSpace) *)
  val srgbToLinear = ColorSpace.srgbToLinear
  val linearToSrgb = ColorSpace.linearToSrgb

  (* Power-law gamma *)
  fun gammaToLinear (g : real) (c : real) : real = signedPow (c, g)
  fun linearToGamma (g : real) (c : real) : real = signedPow (c, 1.0 / g)

  (* Adobe RGB (1998): gamma = 563 / 256 *)
  val adobeGamma : real = 563.0 / 256.0
  val adobeInvGamma : real = 256.0 / 563.0

  fun adobeToLinear (c : real) : real = signedPow (c, adobeGamma)
  fun linearToAdobe (c : real) : real = signedPow (c, adobeInvGamma)

  (* ProPhoto / ROMM RGB: gamma 1.8, linear segment slope 16 below 1/512 *)
  val proPhotoEt : real = 1.0 / 512.0
  val proPhotoEtp : real = 1.0 / 32.0

  fun proPhotoToLinear (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av < proPhotoEtp then v / 16.0
      else signedPow (v, 1.8)
    end

  fun linearToProPhoto (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av < proPhotoEt then 16.0 * v
      else signedPow (v, 1.0 / 1.8)
    end

  (* ITU-R BT.709 / BT.2020 continuous OETF/EOTF *)
  val recAlpha : real = 1.09929682680944
  val recBeta : real = 0.018053968510807
  val recBetaEnc : real = 4.5 * recBeta

  fun rec709ToLinear (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av < recBetaEnc then v / 4.5
      else
        let val p = Math.pow ((av + recAlpha - 1.0) / recAlpha, 1.0 / 0.45)
        in if v < 0.0 then ~p else p end
    end

  fun linearToRec709 (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av < recBeta then 4.5 * v
      else
        let val p = recAlpha * Math.pow (av, 0.45) - (recAlpha - 1.0)
        in if v < 0.0 then ~p else p end
    end

  (* SMPTE ST 2084 PQ (Rec. 2100 PQ): ITU-R BT.2408 diffuse white 203 cd/m^2 = 1.0 *)
  val pqM1 : real = 2610.0 / 16384.0
  val pqM2 : real = 2523.0 / 32.0
  val pqInvM1 : real = 16384.0 / 2610.0
  val pqInvM2 : real = 32.0 / 2523.0
  val pqC1 : real = 3424.0 / 4096.0
  val pqC2 : real = 2413.0 / 128.0
  val pqC3 : real = 2392.0 / 128.0
  val pqPeakScale : real = 10000.0 / 203.0
  val pqInvPeakScale : real = 203.0 / 10000.0

  fun pqToLinear (c : real) : real =
    let
      val e = clamp01 c
    in
      if e <= 0.0 then 0.0
      else
        let
          val ep = Math.pow (e, pqInvM2)
          val num = Real.max (ep - pqC1, 0.0)
          val den = Real.max (pqC2 - pqC3 * ep, 1e~12)
        in
          Math.pow (num / den, pqInvM1) * pqPeakScale
        end
    end

  fun linearToPq (y : real) : real =
    let
      val yn =
        if Real.isNan y orelse y <= 0.0 then 0.0
        else clamp01 (y * pqInvPeakScale)
    in
      if yn <= 0.0 then 0.0
      else
        let
          val ym = Math.pow (yn, pqM1)
        in
          Math.pow ((pqC1 + pqC2 * ym) / (1.0 + pqC3 * ym), pqM2)
        end
    end

  (* ARIB STD-B67 HLG (Rec. 2100 HLG) *)
  val hlgA : real = 0.17883277
  val hlgB : real = 1.0 - 4.0 * hlgA
  val hlgC : real = 0.5 - hlgA * Math.ln (4.0 * hlgA)

  fun hlgToLinear (c : real) : real =
    let
      val e = finiteOr0 c
    in
      if e <= 0.0 then 0.0
      else if e <= 0.5 then (e * e) / 3.0
      else (Math.exp ((e - hlgC) / hlgA) + hlgB) / 12.0
    end

  fun linearToHlg (y : real) : real =
    let
      val v = finiteOr0 y
    in
      if v <= 0.0 then 0.0
      else if v <= (1.0 / 12.0) then Math.sqrt (3.0 * v)
      else hlgA * Math.ln (12.0 * v - hlgB) + hlgC
    end

  (* ---- Precomputed fast sRGB LUTs (via ColorSpace) ---- *)

  val srgb8ToLinear8 : Word8.word vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU8 (ColorSpace.srgb8ToLinear i))

  val srgb8ToLinear16 : int vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU16Int (ColorSpace.srgb8ToLinear i))

  val linear8ToSrgb8 : Word8.word vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU8 (ColorSpace.linearToSrgb (Real.fromInt i / 255.0)))

  fun linearToSrgb8Fast (x : real) : Word8.word =
    Word8.fromInt (ColorSpace.linearToSrgb8Fast x)

  (* ---- YCbCr <-> RGB (BT.601 Full/Limited, BT.709 Full, BT.2020 Full) ---- *)

  fun ycbcrFullToRgb (kr : real, kb : real) (y : real, cb : real, cr : real)
      : real * real * real =
    let
      val kg = 1.0 - kr - kb
      val cb0 = finiteOr0 cb - 0.5
      val cr0 = finiteOr0 cr - 0.5
      val yv = finiteOr0 y
      val r = yv + 2.0 * (1.0 - kr) * cr0
      val b = yv + 2.0 * (1.0 - kb) * cb0
      val g = yv - (2.0 * kb * (1.0 - kb) / kg) * cb0 - (2.0 * kr * (1.0 - kr) / kg) * cr0
    in
      (r, g, b)
    end

  fun rgbToYcbcrFull (kr : real, kb : real) (r : real, g : real, b : real)
      : real * real * real =
    let
      val kg = 1.0 - kr - kb
      val rv = finiteOr0 r
      val gv = finiteOr0 g
      val bv = finiteOr0 b
      val y = kr * rv + kg * gv + kb * bv
      val cb = 0.5 + (bv - y) / (2.0 * (1.0 - kb))
      val cr = 0.5 + (rv - y) / (2.0 * (1.0 - kr))
    in
      (y, cb, cr)
    end

  val ycbcr601FullToRgb = ycbcrFullToRgb (0.299, 0.114)
  val rgbToYcbcr601Full = rgbToYcbcrFull (0.299, 0.114)

  val ycbcr709FullToRgb = ycbcrFullToRgb (0.2126, 0.0722)
  val rgbToYcbcr709Full = rgbToYcbcrFull (0.2126, 0.0722)

  val ycbcr2020FullToRgb = ycbcrFullToRgb (0.2627, 0.0593)
  val rgbToYcbcr2020Full = rgbToYcbcrFull (0.2627, 0.0593)

  fun ycbcr601LimitedToRgb (y : real, cb : real, cr : real) : real * real * real =
    let
      val yFull = (finiteOr0 y - 16.0 / 255.0) * (255.0 / 219.0)
      val cbFull = 0.5 + (finiteOr0 cb - 128.0 / 255.0) * (255.0 / 224.0)
      val crFull = 0.5 + (finiteOr0 cr - 128.0 / 255.0) * (255.0 / 224.0)
    in
      ycbcr601FullToRgb (yFull, cbFull, crFull)
    end

  fun rgbToYcbcr601Limited (r : real, g : real, b : real) : real * real * real =
    let
      val (yFull, cbFull, crFull) = rgbToYcbcr601Full (r, g, b)
      val y = 16.0 / 255.0 + yFull * (219.0 / 255.0)
      val cb = 128.0 / 255.0 + (cbFull - 0.5) * (224.0 / 255.0)
      val cr = 128.0 / 255.0 + (crFull - 0.5) * (224.0 / 255.0)
    in
      (y, cb, cr)
    end

  (* ---- CIE Lab (D50), Oklab, and Device CMYK (via ColorSpace) ---- *)

  val xyzD50ToLab = ColorSpace.xyzToLab ColorSpace.d50Icc
  val labToXyzD50 = ColorSpace.labToXyz ColorSpace.d50Icc
  val linSrgbToOklab = ColorSpace.linSrgbToOklab
  val oklabToLinSrgb = ColorSpace.oklabToLinSrgb
  val deviceCmykToSrgb = ColorSpace.deviceCmykToSrgb
  val srgbToDeviceCmyk = ColorSpace.srgbToDeviceCmyk
end
