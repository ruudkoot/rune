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

  fun cbrt (x : real) : real =
    signedPow (x, 1.0 / 3.0)

  (* ---- 3x3 matrix algebra ---- *)

  fun mat3MulVec (m : real vector, (x, y, z) : real * real * real)
      : real * real * real =
    (Vector.sub (m, 0) * x + Vector.sub (m, 1) * y + Vector.sub (m, 2) * z,
     Vector.sub (m, 3) * x + Vector.sub (m, 4) * y + Vector.sub (m, 5) * z,
     Vector.sub (m, 6) * x + Vector.sub (m, 7) * y + Vector.sub (m, 8) * z)

  fun mat3MulMat (a : real vector, b : real vector) : real vector =
    Vector.tabulate (9, fn idx =>
      let
        val r3 = (idx div 3) * 3
        val c = idx mod 3
      in
        Vector.sub (a, r3) * Vector.sub (b, c)
        + Vector.sub (a, r3 + 1) * Vector.sub (b, 3 + c)
        + Vector.sub (a, r3 + 2) * Vector.sub (b, 6 + c)
      end)

  fun mat3Invert (m : real vector) : real vector option =
    let
      val a = Vector.sub (m, 0)
      val b = Vector.sub (m, 1)
      val c = Vector.sub (m, 2)
      val d = Vector.sub (m, 3)
      val e = Vector.sub (m, 4)
      val f = Vector.sub (m, 5)
      val g = Vector.sub (m, 6)
      val h = Vector.sub (m, 7)
      val k = Vector.sub (m, 8)
      val c00 = e * k - f * h
      val c01 = ~(d * k - f * g)
      val c02 = d * h - e * g
      val det = a * c00 + b * c01 + c * c02
    in
      if not (Real.isFinite det) orelse Real.abs det < 1e~15 then NONE
      else
        let
          val inv = 1.0 / det
          val c10 = ~(b * k - c * h)
          val c11 = a * k - c * g
          val c12 = ~(a * h - b * g)
          val c20 = b * f - c * e
          val c21 = ~(a * f - c * d)
          val c22 = a * e - b * d
        in
          SOME (Vector.fromList [
            c00 * inv, c10 * inv, c20 * inv,
            c01 * inv, c11 * inv, c21 * inv,
            c02 * inv, c12 * inv, c22 * inv
          ])
        end
    end

  fun mat3InvertExn (m : real vector) : real vector =
    case mat3Invert m of
      SOME inv => inv
    | NONE => m

  (* ---- ICC D50 illuminant and Bradford chromatic adaptation ---- *)

  (* Exact ICC.1:2022-05 D50 PCS illuminant (matching lib/icc and Little CMS). *)
  val d50X : real = 63190.0 / 65536.0
  val d50Y : real = 1.0
  val d50Z : real = 54061.0 / 65536.0
  val d50W : real * real * real = (d50X, d50Y, d50Z)

  fun xyToXyz (x : real, y : real) : real * real * real =
    (x / y, 1.0, (1.0 - x - y) / y)

  val d65W : real * real * real = xyToXyz (0.3127, 0.3290)

  val mBradford : real vector = Vector.fromList [
     0.8951,  0.2664, ~0.1614,
    ~0.7502,  1.7135,  0.0367,
     0.0389, ~0.0685,  1.0296
  ]

  val mBradfordInv : real vector = mat3InvertExn mBradford

  fun bradfordMatrix (srcW : real * real * real, dstW : real * real * real)
      : real vector =
    let
      val (sr, sg, sb) = mat3MulVec (mBradford, srcW)
      val (dr, dg, db) = mat3MulVec (mBradford, dstW)
      val diag = Vector.fromList [
        dr / sr, 0.0, 0.0,
        0.0, dg / sg, 0.0,
        0.0, 0.0, db / sb
      ]
    in
      mat3MulMat (mBradfordInv, mat3MulMat (diag, mBradford))
    end

  val mXyzD65ToD50 : real vector = bradfordMatrix (d65W, d50W)
  val mXyzD50ToD65 : real vector = mat3InvertExn mXyzD65ToD50

  fun rgbPrimariesToNativeXyz {wx, wy, rx, ry, gx, gy, bx, by} : real vector =
    let
      val (xr, yr, zr) = xyToXyz (rx, ry)
      val (xg, yg, zg) = xyToXyz (gx, gy)
      val (xb, yb, zb) = xyToXyz (bx, by)
      val (xw, yw, zw) = xyToXyz (wx, wy)
      val pMat = Vector.fromList [
        xr, xg, xb,
        yr, yg, yb,
        zr, zg, zb
      ]
      val pInv = mat3InvertExn pMat
      val (sr, sg, sb) = mat3MulVec (pInv, (xw, yw, zw))
    in
      Vector.fromList [
        xr * sr, xg * sg, xb * sb,
        yr * sr, yg * sg, yb * sb,
        zr * sr, zg * sg, zb * sb
      ]
    end

  fun rgbPrimariesToD50 (prims as {wx, wy, ...}) : real vector =
    let
      val mNative = rgbPrimariesToNativeXyz prims
      val adapt = bradfordMatrix (xyToXyz (wx, wy), d50W)
    in
      mat3MulMat (adapt, mNative)
    end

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

  val mSrgbToXyzD65 : real vector = rgbPrimariesToNativeXyz srgbPrims
  val mXyzD65ToSrgb : real vector = mat3InvertExn mSrgbToXyzD65

  val mSrgbToD50 : real vector = mat3MulMat (mXyzD65ToD50, mSrgbToXyzD65)
  val mD50ToSrgb : real vector = mat3InvertExn mSrgbToD50

  val mP3ToD50 : real vector = rgbPrimariesToD50 displayP3Prims
  val mD50ToP3 : real vector = mat3InvertExn mP3ToD50

  val mAdobeToD50 : real vector = rgbPrimariesToD50 adobeRgbPrims
  val mD50ToAdobe : real vector = mat3InvertExn mAdobeToD50

  val mProPhotoToD50 : real vector = rgbPrimariesToD50 proPhotoPrims
  val mD50ToProPhoto : real vector = mat3InvertExn mProPhotoToD50

  val mRec2020ToD50 : real vector = rgbPrimariesToD50 rec2020Prims
  val mD50ToRec2020 : real vector = mat3InvertExn mRec2020ToD50

  (* ---- Transfer functions (EOTF and OETF) ---- *)

  (* IEC 61966-2-1 extended sRGB *)
  fun srgbToLinear (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av <= 0.04045 then v / 12.92
      else
        let val p = Math.pow ((av + 0.055) / 1.055, 2.4)
        in if v < 0.0 then ~p else p end
    end

  fun linearToSrgb (c : real) : real =
    let
      val v = finiteOr0 c
      val av = Real.abs v
    in
      if av <= 0.0031308 then 12.92 * v
      else
        let val p = 1.055 * Math.pow (av, 1.0 / 2.4) - 0.055
        in if v < 0.0 then ~p else p end
    end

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
      val yn = clamp01 (finiteOr0 y * pqInvPeakScale)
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

  (* ---- Precomputed fast sRGB LUTs ---- *)

  val srgb8ToLinear : real vector =
    Vector.tabulate (256, fn i => srgbToLinear (Real.fromInt i / 255.0))

  val srgb8ToLinear8 : Word8.word vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU8 (Vector.sub (srgb8ToLinear, i)))

  val srgb8ToLinear16 : int vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU16Int (Vector.sub (srgb8ToLinear, i)))

  val linear8ToSrgb8 : Word8.word vector =
    Vector.tabulate (256, fn i => ImagePack.f64ToU8 (linearToSrgb (Real.fromInt i / 255.0)))

  val linear12ToSrgb8 : Word8.word vector =
    Vector.tabulate (4097, fn i => ImagePack.f64ToU8 (linearToSrgb (Real.fromInt i / 4096.0)))

  (* High-resolution dark-region sub-LUT for [0.0, 0.04] so linearToSrgb8Fast
     round-trips all 256 sRGB8 values bit-for-bit with zero Math.pow calls. *)
  val linearLow10ToSrgb8 : Word8.word vector =
    Vector.tabulate (1025, fn i => ImagePack.f64ToU8 (linearToSrgb (Real.fromInt i / 25600.0)))

  fun linearToSrgb8Fast (x : real) : Word8.word =
    if not (Real.isFinite x) orelse x <= 0.0 then 0w0
    else if x >= 1.0 then 0w255
    else if x <= 0.0031308 then
      Word8.fromInt (clampInt (0, 255, Real.floor (12.92 * x * 255.0 + 0.5)))
    else if x < 0.04 then
      Vector.sub (linearLow10ToSrgb8, clampInt (0, 1024, Real.floor (x * 25600.0 + 0.5)))
    else
      Vector.sub (linear12ToSrgb8, clampInt (0, 4096, Real.floor (x * 4096.0 + 0.5)))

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

  (* ---- CIE Lab (D50) <-> CIE XYZ (D50) ---- *)

  val labEps : real = 216.0 / 24389.0
  val labKappa : real = 24389.0 / 27.0
  val labDelta : real = 6.0 / 29.0

  fun labFwdF (t : real) : real =
    if t > labEps then cbrt t
    else (labKappa * t + 16.0) / 116.0

  fun labInvF (t : real) : real =
    if t > labDelta then t * t * t
    else (116.0 * t - 16.0) / labKappa

  fun xyzD50ToLab (x : real, y : real, z : real) : real * real * real =
    let
      val fx = labFwdF (finiteOr0 x / d50X)
      val fy = labFwdF (finiteOr0 y / d50Y)
      val fz = labFwdF (finiteOr0 z / d50Z)
    in
      (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
    end

  fun labToXyzD50 (l : real, a : real, b : real) : real * real * real =
    let
      val fy = (finiteOr0 l + 16.0) / 116.0
      val fx = fy + finiteOr0 a / 500.0
      val fz = fy - finiteOr0 b / 200.0
    in
      (labInvF fx * d50X, labInvF fy * d50Y, labInvF fz * d50Z)
    end

  (* ---- Oklab <-> Linear sRGB (exact Ottosson matrices matching lib/color) ---- *)

  fun linSrgbToOklab (r : real, g : real, b : real) : real * real * real =
    let
      val l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
      val m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
      val s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
      val l' = cbrt l
      val m' = cbrt m
      val s' = cbrt s
    in
      (0.2104542553 * l' + 0.7936177850 * m' - 0.0040720468 * s',
       1.9779984951 * l' - 2.4285922050 * m' + 0.4505937099 * s',
       0.0259040371 * l' + 0.7827717662 * m' - 0.8086757660 * s')
    end

  fun oklabToLinSrgb (ll : real, aa : real, bb : real) : real * real * real =
    let
      val l0 = finiteOr0 ll
      val a0 = finiteOr0 aa
      val b0 = finiteOr0 bb
      val l' = 0.9999999984505197 * l0 + 0.3963377921737678  * a0 + 0.21580375806075883 * b0
      val m' = 1.0000000088817607 * l0 - 0.10556134232365633 * a0 - 0.0638541747717059  * b0
      val s' = 1.0000000546724106 * l0 - 0.08948418209496574 * a0 - 1.2914855378640917  * b0
      val lc = l' * l' * l'
      val mc = m' * m' * m'
      val sc = s' * s' * s'
      val r =  4.076741661347994    * lc - 3.3077115904081933 * mc + 0.23096992872942795 * sc
      val g = ~1.2684380040921763   * lc + 2.6097574006633715 * mc - 0.3413193963102196  * sc
      val bl = ~0.004196086541837074 * lc - 0.7034186144594495 * mc + 1.7076147009309446  * sc
    in
      (r, g, bl)
    end

  (* ---- Device CMYK <-> sRGB (matching lib/color) ---- *)

  fun deviceCmykToSrgb (c : real, m : real, y : real, k : real) : real * real * real =
    let
      val c' = clamp01 c
      val m' = clamp01 m
      val y' = clamp01 y
      val k' = clamp01 k
      val nk = 1.0 - k'
    in
      ((1.0 - c') * nk, (1.0 - m') * nk, (1.0 - y') * nk)
    end

  fun srgbToDeviceCmyk (r : real, g : real, b : real) : real * real * real * real =
    let
      val r' = clamp01 r
      val g' = clamp01 g
      val b' = clamp01 b
      val mx = Real.max (r', Real.max (g', b'))
      val k = 1.0 - mx
    in
      if mx <= 1e~12 then (0.0, 0.0, 0.0, 1.0)
      else
        let val inv = 1.0 / mx
        in (clamp01 ((mx - r') * inv), clamp01 ((mx - g') * inv), clamp01 ((mx - b') * inv), clamp01 k) end
    end
end
