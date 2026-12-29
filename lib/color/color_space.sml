(* Low-level scalar and 3x3 color-science transforms shared by `color`, `icc`,
   `image`, `font`, and `draw` (docs/plans/lib/lib-refactor1.md, M5). *)

(* Implements: COLOR_SPACE *)
structure ColorSpace :> COLOR_SPACE =
struct
  type xyz = real * real * real
  type mat3 = (real * real * real) * (real * real * real) * (real * real * real)

  (* ---- Numeric helpers ---- *)

  fun finiteOr0 (x : real) : real =
    if not (Real.isFinite x) orelse Real.== (x, 0.0) then 0.0 else x

  fun clamp01 (x : real) : real =
    if Real.isNan x orelse x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun clampInt (lo : int, hi : int, n : int) : int =
    if n < lo then lo else if n > hi then hi else n

  fun cbrt (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x < 0.0 then ~(Math.pow (~x, 1.0 / 3.0))
    else if x > 0.0 then Math.pow (x, 1.0 / 3.0)
    else 0.0

  (* ---- Distinct standard white points ---- *)

  (* CSS Color 4 D50 white point. *)
  val d50Css : xyz =
    (0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585)

  (* Exact ICC.1:2022-05 D50 PCS illuminant:
     X = 0x0000F6D6 / 65536, Y = 0x00010000 / 65536, Z = 0x0000D32D / 65536. *)
  val d50Icc : xyz =
    (63190.0 / 65536.0, 1.0, 54061.0 / 65536.0)

  (* CIE standard illuminant D65 (2-degree observer). *)
  val d65 : xyz = (0.95047, 1.0, 1.08883)

  (* ---- 3x3 matrix algebra ---- *)

  fun mat3MulVec ((((m00, m01, m02), (m10, m11, m12), (m20, m21, m22)) : mat3),
                  ((x, y, z) : xyz)) : xyz =
    (m00 * x + m01 * y + m02 * z,
     m10 * x + m11 * y + m12 * z,
     m20 * x + m21 * y + m22 * z)

  fun mat3MulMat ((((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : mat3),
                  (((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) : mat3)) : mat3 =
    ((a00 * b00 + a01 * b10 + a02 * b20,
      a00 * b01 + a01 * b11 + a02 * b21,
      a00 * b02 + a01 * b12 + a02 * b22),
     (a10 * b00 + a11 * b10 + a12 * b20,
      a10 * b01 + a11 * b11 + a12 * b21,
      a10 * b02 + a11 * b12 + a12 * b22),
     (a20 * b00 + a21 * b10 + a22 * b20,
      a20 * b01 + a21 * b11 + a22 * b21,
      a20 * b02 + a21 * b12 + a22 * b22))

  fun mat3Invert (((a0, b0, c0), (d0, e0, f0), (g0, h0, k0)) : mat3) : mat3 option =
    let
      val allFinite =
        Real.isFinite a0 andalso Real.isFinite b0 andalso Real.isFinite c0
        andalso Real.isFinite d0 andalso Real.isFinite e0 andalso Real.isFinite f0
        andalso Real.isFinite g0 andalso Real.isFinite h0 andalso Real.isFinite k0
    in
      if not allFinite then NONE
      else
        let
          fun maxAbs (x, acc) = Real.max (Real.abs x, acc)
          val scale =
            maxAbs (a0, maxAbs (b0, maxAbs (c0,
            maxAbs (d0, maxAbs (e0, maxAbs (f0,
            maxAbs (g0, maxAbs (h0, Real.abs k0))))))))
        in
          if scale <= 0.0 then NONE
          else
            let
              val invS = 1.0 / scale
              val a = a0 * invS
              val b = b0 * invS
              val c = c0 * invS
              val d = d0 * invS
              val e = e0 * invS
              val f = f0 * invS
              val g = g0 * invS
              val h = h0 * invS
              val k = k0 * invS
              val c00 = e * k - f * h
              val c01 = ~(d * k - f * g)
              val c02 = d * h - e * g
              val det = a * c00 + b * c01 + c * c02
            in
              if not (Real.isFinite det) orelse Real.abs det < 1e~14 then NONE
              else
                let
                  val inv = invS / det
                  val c10 = ~(b * k - c * h)
                  val c11 = a * k - c * g
                  val c12 = ~(a * h - b * g)
                  val c20 = b * f - c * e
                  val c21 = ~(a * f - c * d)
                  val c22 = a * e - b * d
                in
                  if not (Real.isFinite inv) then NONE
                  else
                    SOME ((c00 * inv, c10 * inv, c20 * inv),
                          (c01 * inv, c11 * inv, c21 * inv),
                          (c02 * inv, c12 * inv, c22 * inv))
                end
            end
        end
    end

  (* ---- Chromaticity, Bradford CAT, and RGB primary matrices ---- *)

  (* ICC.1:2022-05 Annex E.3 Bradford cone response matrix. *)
  val mBradford : mat3 =
    (( 0.8951,  0.2664, ~0.1614),
     (~0.7502,  1.7135,  0.0367),
     ( 0.0389, ~0.0685,  1.0296))

  val mBradfordInv : mat3 =
    case mat3Invert mBradford of
      SOME m => m
    | NONE => mBradford

  fun safeRatio (num : real, den : real, fallback : real) : real =
    if Real.isFinite num andalso Real.isFinite den andalso Real.abs den >= 1e~15 then
      num / den
    else fallback

  fun xyToXyz (x : real, y : real) : xyz =
    if not (Real.isFinite x) orelse not (Real.isFinite y) orelse Real.abs y < 1e~15 then
      (0.0, 0.0, 0.0)
    else
      (x / y, 1.0, (1.0 - x - y) / y)

  fun bradfordMatrix (srcWhite : xyz, dstWhite : xyz) : mat3 =
    let
      val (sr, sg, sb) = mat3MulVec (mBradford, srcWhite)
      val (dr, dg, db) = mat3MulVec (mBradford, dstWhite)
      val diag =
        ((safeRatio (dr, sr, 1.0), 0.0, 0.0),
         (0.0, safeRatio (dg, sg, 1.0), 0.0),
         (0.0, 0.0, safeRatio (db, sb, 1.0)))
    in
      mat3MulMat (mBradfordInv, mat3MulMat (diag, mBradford))
    end

  fun rgbPrimariesToD50 {red = (rx, ry), green = (gx, gy), blue = (bx, by),
                         white = (wx, wy), d50} : mat3 =
    let
      val (xr, yr, zr) = xyToXyz (rx, ry)
      val (xg, yg, zg) = xyToXyz (gx, gy)
      val (xb, yb, zb) = xyToXyz (bx, by)
      val wXyz = xyToXyz (wx, wy)
      val pMat = ((xr, xg, xb), (yr, yg, yb), (zr, zg, zb))
      val pInv =
        case mat3Invert pMat of
          SOME m => m
        | NONE => pMat
      val (sr, sg, sb) = mat3MulVec (pInv, wXyz)
      val mSrc =
        ((xr * sr, xg * sg, xb * sb),
         (yr * sr, yg * sg, yb * sb),
         (zr * sr, zg * sg, zb * sb))
      val adapt = bradfordMatrix (wXyz, d50)
    in
      mat3MulMat (adapt, mSrc)
    end

  (* ---- CIE L*a*b* <-> CIE XYZ (explicit white point) ---- *)

  val labEps : real = 216.0 / 24389.0    (* (6/29)^3 *)
  val labKappa : real = 24389.0 / 27.0   (* (29/3)^3 *)
  val labDelta : real = 6.0 / 29.0

  fun labFwdF (t : real) : real =
    if t > labEps then cbrt t
    else (labKappa * t + 16.0) / 116.0

  fun labInvF (t : real) : real =
    if t > labDelta then t * t * t
    else (116.0 * t - 16.0) / labKappa

  fun xyzToLab ((wx, wy, wz) : xyz) ((x, y, z) : xyz) : real * real * real =
    let
      val fx = labFwdF (safeRatio (finiteOr0 x, wx, 0.0))
      val fy = labFwdF (safeRatio (finiteOr0 y, wy, 0.0))
      val fz = labFwdF (safeRatio (finiteOr0 z, wz, 0.0))
    in
      (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
    end

  fun labToXyz ((wx, wy, wz) : xyz) (l : real, a : real, b : real) : xyz =
    let
      val l' = finiteOr0 l
      val fy = (l' + 16.0) / 116.0
      val fx = fy + finiteOr0 a / 500.0
      val fz = fy - finiteOr0 b / 200.0
      val xr = labInvF fx
      val yr = if l' > 8.0 then fy * fy * fy else l' / labKappa
      val zr = labInvF fz
    in
      (xr * finiteOr0 wx, yr * finiteOr0 wy, zr * finiteOr0 wz)
    end

  (* ---- IEC 61966-2-1 extended sRGB transfer functions & fast LUTs ---- *)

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

  val srgb8ToLinearLut : real vector =
    Vector.tabulate (256, fn i => srgbToLinear (Real.fromInt i / 255.0))

  fun srgb8ToLinear (b : int) : real =
    Vector.sub (srgb8ToLinearLut, clampInt (0, 255, b))

  fun roundByte01 (x : real) : int =
    if not (Real.isFinite x) orelse x <= 0.0 then 0
    else if x >= 1.0 then 255
    else clampInt (0, 255, Real.floor (x * 255.0 + 0.5))

  val linear12ToSrgb8Lut : int vector =
    Vector.tabulate (4097, fn i => roundByte01 (linearToSrgb (Real.fromInt i / 4096.0)))

  (* High-resolution dark-region sub-LUT for [0.0, 0.04] so linearToSrgb8Fast
     round-trips all 256 sRGB8 values bit-for-bit with zero Math.pow calls. *)
  val linearLow10ToSrgb8Lut : int vector =
    Vector.tabulate (1025, fn i => roundByte01 (linearToSrgb (Real.fromInt i / 25600.0)))

  fun linearToSrgb8Fast (x : real) : int =
    if not (Real.isFinite x) orelse x <= 0.0 then 0
    else if x >= 1.0 then 255
    else if x <= 0.0031308 then
      Real.trunc (12.92 * x * 255.0 + 0.5)
    else if x < 0.04 then
      Vector.sub (linearLow10ToSrgb8Lut, Real.trunc (x * 25600.0 + 0.5))
    else
      Vector.sub (linear12ToSrgb8Lut, Real.trunc (x * 4096.0 + 0.5))

  (* ---- Oklab <-> Linear sRGB (Bjorn Ottosson 2020) ---- *)

  fun linSrgbToOklab (r : real, g : real, b : real) : real * real * real =
    let
      val r' = finiteOr0 r
      val g' = finiteOr0 g
      val b' = finiteOr0 b
      val l = 0.4122214708 * r' + 0.5363325363 * g' + 0.0514459929 * b'
      val m = 0.2119034982 * r' + 0.6806995451 * g' + 0.1073969566 * b'
      val s = 0.0883024619 * r' + 0.2817188376 * g' + 0.6299787005 * b'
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
      (* Exact inverses of Ottosson's M2 and M1 for full double round-trip accuracy. *)
      val l' = 0.9999999984505197 * l0 + 0.3963377921737678  * a0 + 0.21580375806075883 * b0
      val m' = 1.0000000088817607 * l0 - 0.10556134232365633 * a0 - 0.0638541747717059  * b0
      val s' = 1.0000000546724106 * l0 - 0.08948418209496574 * a0 - 1.2914855378640917  * b0
      val lc = l' * l' * l'
      val mc = m' * m' * m'
      val sc = s' * s' * s'
      val r  =  4.076741661347994    * lc - 3.3077115904081933 * mc + 0.23096992872942795 * sc
      val g  = ~1.2684380040921763   * lc + 2.6097574006633715 * mc - 0.3413193963102196  * sc
      val bl = ~0.004196086541837074 * lc - 0.7034186144594495 * mc + 1.7076147009309446  * sc
    in
      (r, g, bl)
    end

  (* ---- Naive Device CMYK <-> sRGB ---- *)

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
        in
          (clamp01 ((mx - r') * inv),
           clamp01 ((mx - g') * inv),
           clamp01 ((mx - b') * inv),
           clamp01 k)
        end
    end
end
