(* High-quality separable two-pass raster image resampling (`lib/image`)
   in linear light with premultiplied alpha.

   Implements: IMAGE_RESAMPLE *)
structure ImageResample :> IMAGE_RESAMPLE =
struct
  datatype filter =
      Nearest
    | Box
    | Bilinear
    | BicubicCatmullRom
    | MitchellNetravali
    | Lanczos3

  type options = {
    filter : filter,
    linearLight : bool,
    premultiplyAlpha : bool
  }

  val defaultOptions : options = {
    filter = Lanczos3,
    linearLight = true,
    premultiplyAlpha = true
  }

  val clamp01 = ImagePack.clamp01

  fun isFloatLayout (lay : Image.pixel_layout) : bool =
    case lay of
      Image.Float32x4 => true
    | Image.Float64x4 => true
    | _ => false

  fun isCmykSpace (cs : Image.color_space) : bool =
    case cs of
      Image.DeviceCmyk => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
    | _ => false

  (* Per-color-space (EOTF, OETF) pair for linear-light resampling.
     Returns NONE for already-linear, perceptual (Lab/Oklab), YCbCr, CMYK,
     and arbitrary ICC spaces so non-sRGB spaces are never warped by sRGB gamma. *)
  fun transferForSpace (cs : Image.color_space) : ((real -> real) * (real -> real)) option =
    case cs of
      Image.SRgb => SOME (ImageSpaces.srgbToLinear, ImageSpaces.linearToSrgb)
    | Image.DisplayP3 => SOME (ImageSpaces.srgbToLinear, ImageSpaces.linearToSrgb)
    | Image.SGray => SOME (ImageSpaces.srgbToLinear, ImageSpaces.linearToSrgb)
    | Image.AdobeRgb1998 => SOME (ImageSpaces.adobeToLinear, ImageSpaces.linearToAdobe)
    | Image.ProPhotoRgb => SOME (ImageSpaces.proPhotoToLinear, ImageSpaces.linearToProPhoto)
    | Image.Rec709 => SOME (ImageSpaces.rec709ToLinear, ImageSpaces.linearToRec709)
    | Image.Rec2020 => SOME (ImageSpaces.rec709ToLinear, ImageSpaces.linearToRec709)
    | Image.Rec2100Pq => SOME (ImageSpaces.pqToLinear, ImageSpaces.linearToPq)
    | Image.Rec2100Hlg => SOME (ImageSpaces.hlgToLinear, ImageSpaces.linearToHlg)
    | Image.GrayGamma g => SOME (ImageSpaces.gammaToLinear g, ImageSpaces.linearToGamma g)
    | Image.CustomRgbChromaticities {gamma, ...} =>
        SOME (ImageSpaces.gammaToLinear gamma, ImageSpaces.linearToGamma gamma)
    | _ => NONE

  fun checkPixelArrayCapacity (w : int, h : int, ctx : string) : int =
    case ImagePack.safeRowBytes (w, h, 4) of
      NONE =>
        raise Image.ImageError {
          code = Image.InvalidDimensions,
          message = ctx ^ ": intermediate buffer width overflows integer range"
        }
    | SOME rowFloats =>
        (case ImagePack.safeCompactBytes (h, rowFloats) of
           NONE =>
             raise Image.ImageError {
               code = Image.InvalidDimensions,
               message = ctx ^ ": intermediate buffer size overflows integer range"
             }
         | SOME total => total)

  fun sincPi (x : real) : real =
    let val ax = Real.abs x
    in
      if ax < 1.0e~6 then 1.0
      else let val px = Math.pi * x in Math.sin px / px end
    end

  fun cubicBC (b : real, c : real, x : real) : real =
    let val ax = Real.abs x
    in
      if ax < 1.0 then
        ((12.0 - 9.0 * b - 6.0 * c) * ax * ax * ax
         + (~18.0 + 12.0 * b + 6.0 * c) * ax * ax
         + (6.0 - 2.0 * b)) / 6.0
      else if ax < 2.0 then
        ((~b - 6.0 * c) * ax * ax * ax
         + (6.0 * b + 30.0 * c) * ax * ax
         + (~12.0 * b - 48.0 * c) * ax
         + (8.0 * b + 24.0 * c)) / 6.0
      else 0.0
    end

  fun filterSupport (f : filter) : real =
    case f of
      Nearest => 0.5
    | Box => 0.5
    | Bilinear => 1.0
    | BicubicCatmullRom => 2.0
    | MitchellNetravali => 2.0
    | Lanczos3 => 3.0

  fun evalKernel (f : filter, x : real) : real =
    case f of
      Nearest => if Real.abs x < 0.5 then 1.0 else 0.0
    | Box => if Real.abs x <= 0.5 then 1.0 else 0.0
    | Bilinear => Real.max (0.0, 1.0 - Real.abs x)
    | BicubicCatmullRom => cubicBC (0.0, 0.5, x)
    | MitchellNetravali => cubicBC (1.0 / 3.0, 1.0 / 3.0, x)
    | Lanczos3 =>
        let val ax = Real.abs x
        in if ax >= 3.0 then 0.0 else sincPi x * sincPi (x / 3.0) end

  type tap_row = {
    startIdx : int,
    weights : real vector
  }

  fun buildTaps (f : filter, srcLen : int, dstLen : int) : tap_row vector =
    let
      val scale = Real.fromInt srcLen / Real.fromInt dstLen
      val fScale = Real.max (1.0, scale)
      val support = filterSupport f * fScale
      val invFScale = 1.0 / fScale
      val srcLenR = Real.fromInt srcLen
    in
      Vector.tabulate (dstLen, fn i =>
        let
          val center = (Real.fromInt i + 0.5) * scale - 0.5
          val loR = center - support
          val hiR = center + support
          val firstIdx =
            if loR <= 0.0 then 0
            else if loR >= srcLenR then srcLen
            else Real.ceil loR
          val lastIdx =
            if hiR < 0.0 then ~1
            else if hiR >= srcLenR then srcLen - 1
            else Real.floor hiR
        in
          if firstIdx > lastIdx then
            let val clamped = Int.max (0, Int.min (srcLen - 1, Real.round center))
            in {startIdx = clamped, weights = Vector.fromList [1.0]} end
          else
            let
              val nTaps = lastIdx - firstIdx + 1
              val rawWs = Vector.tabulate (nTaps, fn k =>
                let val sx = firstIdx + k
                in evalKernel (f, (Real.fromInt sx - center) * invFScale) end)
              val sumW = Vector.foldl (op +) 0.0 rawWs
              val normWs =
                if Real.abs sumW > 1.0e~12 then
                  Vector.map (fn w => w / sumW) rawWs
                else
                  let val fallback = 1.0 / Real.fromInt nTaps
                  in Vector.tabulate (nTaps, fn _ => fallback) end
            in
              {startIdx = firstIdx, weights = normWs}
            end
        end)
    end

  fun mapNearestIdx (i : int, srcLen : int, dstLen : int) : int =
    let
      val num = IntInf.* (IntInf.fromInt i, IntInf.fromInt srcLen)
      val q = IntInf.toInt (IntInf.div (num, IntInf.fromInt dstLen))
    in
      Int.max (0, Int.min (srcLen - 1, q))
    end

  fun resizeWith ({filter, linearLight, premultiplyAlpha} : options)
                 ({width = dstW, height = dstH} : {width : int, height : int})
                 (img : Image.t) : Image.t =
    let
      val () =
        if dstW <= 0 orelse dstH <= 0 then
          raise Image.ImageError {
            code = Image.InvalidDimensions,
            message = "ImageResample.resize: target dimensions must be positive"
          }
        else ()
      val srcW = Image.width img
      val srcH = Image.height img
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val alphaMode = Image.alphaMode img
      val bpp = Image.bytesPerPixel lay
      val () =
        case ImagePack.safeRowBytes (dstW, dstH, bpp) of
          NONE =>
            raise Image.ImageError {
              code = Image.InvalidDimensions,
              message = "ImageResample.resize: target row byte width overflows integer range"
            }
        | SOME rb =>
            (case ImagePack.safeCompactBytes (dstH, rb) of
               NONE =>
                 raise Image.ImageError {
                   code = Image.InvalidDimensions,
                   message = "ImageResample.resize: target image byte size overflows integer range"
                 }
             | SOME _ => ())
    in
      if dstW = srcW andalso dstH = srcH then img
      else if filter = Nearest then
        (* Exact raw-byte nearest-neighbor copy: preserves Indexed8 indices, CMYK, and HDR/NaN floats losslessly. *)
        let
          val {bytes = srcVec, offset = srcOff, pitch = srcPitch} = Image.rawBytes img
          val dstRowBytes = dstW * bpp
          val dstArr = Word8Array.array (dstH * dstRowBytes, 0w0)
          val xMap = Vector.tabulate (dstW, fn x => mapNearestIdx (x, srcW, dstW) * bpp)
          fun loopY y =
            if y >= dstH then ()
            else
              let
                val sy = mapNearestIdx (y, srcH, dstH)
                val sRow = srcOff + sy * srcPitch
                val dRow = y * dstRowBytes
                fun loopX x =
                  if x >= dstW then ()
                  else (ImagePack.copyPixelBytes (srcVec, sRow + Vector.sub (xMap, x),
                                                  dstArr, dRow + x * bpp, bpp);
                        loopX (x + 1))
              in loopX 0; loopY (y + 1) end
          val () = loopY 0
        in
          Image.fromBytes {
            width = dstW, height = dstH, layout = lay,
            colorSpace = cs, alpha = alphaMode,
            bytes = Word8Array.vector dstArr
          }
        end
      else
        let
          val isFlt = isFloatLayout lay
          val xferOpt = if linearLight then transferForSpace cs else NONE
          val useLinear = Option.isSome xferOpt
          val (toLin, fromLin) =
            case xferOpt of
              SOME pair => pair
            | NONE => (fn x => x, fn x => x)
          val hasAlpha = Image.hasAlpha lay andalso not (isCmykSpace cs) andalso alphaMode <> Image.Opaque
          val srcPremul = hasAlpha andalso alphaMode = Image.Premultiplied
          (* When source is Premultiplied AND we transform into linear light, we must unpremultiply
             before EOTF, premultiply in linear light, filter, then unpremultiply -> OETF -> premultiply! *)
          val needPremulWork =
            hasAlpha andalso ((premultiplyAlpha andalso alphaMode = Image.Unassociated)
                              orelse (srcPremul andalso useLinear))

          val srcTotal = checkPixelArrayCapacity (srcW, srcH, "ImageResample.resize")
          val horizCost = IntInf.* (IntInf.fromInt dstW, IntInf.fromInt srcH)
          val vertCost = IntInf.* (IntInf.fromInt srcW, IntInf.fromInt dstH)
          val horizFirst = IntInf.<= (horizCost, vertCost)
          val midTotal =
            if horizFirst then checkPixelArrayCapacity (dstW, srcH, "ImageResample.resize")
            else checkPixelArrayCapacity (srcW, dstH, "ImageResample.resize")

          val hTaps = buildTaps (filter, srcW, dstW)
          val vTaps = buildTaps (filter, srcH, dstH)

          fun encodeOut (r0 : real, g0 : real, b0 : real, a0 : real) : real * real * real * real =
            let
              val a1 = if hasAlpha then clamp01 a0 else a0
            in
              if needPremulWork then
                if a1 <= 1.0e~12 then (0.0, 0.0, 0.0, 0.0)
                else
                  let
                    val invA = 1.0 / a1
                    val ur = r0 * invA
                    val ug = g0 * invA
                    val ub = b0 * invA
                    val (cr, cg, cb) =
                      if useLinear then
                        if isFlt then (fromLin ur, fromLin ug, fromLin ub)
                        else (clamp01 (fromLin (clamp01 ur)),
                              clamp01 (fromLin (clamp01 ug)),
                              clamp01 (fromLin (clamp01 ub)))
                      else (ur, ug, ub)
                  in
                    if srcPremul then (cr * a1, cg * a1, cb * a1, a1)
                    else (cr, cg, cb, a1)
                  end
              else if useLinear then
                if isFlt then (fromLin r0, fromLin g0, fromLin b0, a1)
                else (clamp01 (fromLin (clamp01 r0)),
                      clamp01 (fromLin (clamp01 g0)),
                      clamp01 (fromLin (clamp01 b0)),
                      a1)
              else (r0, g0, b0, a1)
            end

          (* Extract source image into working (linear-light, premultiplied) F64 array: srcW * srcH * 4 *)
          val srcF = Array.array (srcTotal, 0.0)
          fun loadY y =
            if y >= srcH then ()
            else
              let
                fun loadX x =
                  if x >= srcW then ()
                  else
                    let
                      val (c0, c1, c2, c3) = Image.getChannelsF64 (img, x, y)
                      val a0 = if hasAlpha then clamp01 c3 else c3
                      val (r1, g1, b1) =
                        if srcPremul andalso useLinear then
                          if a0 <= 1.0e~12 then (0.0, 0.0, 0.0)
                          else
                            let
                              val invA = 1.0 / a0
                              val u0 = if isFlt then c0 * invA else clamp01 (c0 * invA)
                              val u1 = if isFlt then c1 * invA else clamp01 (c1 * invA)
                              val u2 = if isFlt then c2 * invA else clamp01 (c2 * invA)
                            in (toLin u0 * a0, toLin u1 * a0, toLin u2 * a0) end
                        else
                          let
                            val l0 = if useLinear then toLin (if isFlt then c0 else clamp01 c0) else c0
                            val l1 = if useLinear then toLin (if isFlt then c1 else clamp01 c1) else c1
                            val l2 = if useLinear then toLin (if isFlt then c2 else clamp01 c2) else c2
                          in
                            if needPremulWork then
                              if a0 <= 1.0e~12 then (0.0, 0.0, 0.0)
                              else (l0 * a0, l1 * a0, l2 * a0)
                            else (l0, l1, l2)
                          end
                      val base = (y * srcW + x) * 4
                    in
                      Array.update (srcF, base, r1);
                      Array.update (srcF, base + 1, g1);
                      Array.update (srcF, base + 2, b1);
                      Array.update (srcF, base + 3, a0);
                      loadX (x + 1)
                    end
              in loadX 0; loadY (y + 1) end
          val () = loadY 0
          val midF = Array.array (midTotal, 0.0)
        in
          if horizFirst then
            let
              (* Pass 1: horizontal resample srcW x srcH -> dstW x srcH *)
              fun hLoopY y =
                if y >= srcH then ()
                else
                  let
                    val sRow = y * srcW * 4
                    val dRow = y * dstW * 4
                    fun hLoopX x =
                      if x >= dstW then ()
                      else
                        let
                          val {startIdx, weights} = Vector.sub (hTaps, x)
                          val nT = Vector.length weights
                          fun sumT (k, rA, gA, bA, aA) =
                            if k >= nT then (rA, gA, bA, aA)
                            else
                              let
                                val w = Vector.sub (weights, k)
                                val sb = sRow + (startIdx + k) * 4
                              in
                                sumT (k + 1,
                                      rA + w * Array.sub (srcF, sb),
                                      gA + w * Array.sub (srcF, sb + 1),
                                      bA + w * Array.sub (srcF, sb + 2),
                                      aA + w * Array.sub (srcF, sb + 3))
                              end
                          val (r, g, b, a) = sumT (0, 0.0, 0.0, 0.0, 0.0)
                          val db = dRow + x * 4
                        in
                          Array.update (midF, db, r);
                          Array.update (midF, db + 1, g);
                          Array.update (midF, db + 2, b);
                          Array.update (midF, db + 3, a);
                          hLoopX (x + 1)
                        end
                  in hLoopX 0; hLoopY (y + 1) end
              val () = hLoopY 0
            in
              (* Pass 2: vertical resample dstW x srcH -> dstW x dstH *)
              Image.Buffer.withBuffer {
                width = dstW, height = dstH, layout = lay, colorSpace = cs, alpha = alphaMode
              } (fn buf =>
                let
                  fun vLoopY y =
                    if y >= dstH then ()
                    else
                      let
                        val {startIdx, weights} = Vector.sub (vTaps, y)
                        val nT = Vector.length weights
                        fun vLoopX x =
                          if x >= dstW then ()
                          else
                            let
                              fun sumT (k, rA, gA, bA, aA) =
                                if k >= nT then (rA, gA, bA, aA)
                                else
                                  let
                                    val w = Vector.sub (weights, k)
                                    val mb = ((startIdx + k) * dstW + x) * 4
                                  in
                                    sumT (k + 1,
                                          rA + w * Array.sub (midF, mb),
                                          gA + w * Array.sub (midF, mb + 1),
                                          bA + w * Array.sub (midF, mb + 2),
                                          aA + w * Array.sub (midF, mb + 3))
                                  end
                              val (r0, g0, b0, a0) = sumT (0, 0.0, 0.0, 0.0, 0.0)
                            in
                              Image.Buffer.setChannelsF64 (buf, x, y, encodeOut (r0, g0, b0, a0));
                              vLoopX (x + 1)
                            end
                      in vLoopX 0; vLoopY (y + 1) end
                in vLoopY 0 end)
            end
          else
            let
              (* Pass 1: vertical resample srcW x srcH -> srcW x dstH *)
              fun vLoopY y =
                if y >= dstH then ()
                else
                  let
                    val {startIdx, weights} = Vector.sub (vTaps, y)
                    val nT = Vector.length weights
                    val dRow = y * srcW * 4
                    fun vLoopX x =
                      if x >= srcW then ()
                      else
                        let
                          fun sumT (k, rA, gA, bA, aA) =
                            if k >= nT then (rA, gA, bA, aA)
                            else
                              let
                                val w = Vector.sub (weights, k)
                                val sb = ((startIdx + k) * srcW + x) * 4
                              in
                                sumT (k + 1,
                                      rA + w * Array.sub (srcF, sb),
                                      gA + w * Array.sub (srcF, sb + 1),
                                      bA + w * Array.sub (srcF, sb + 2),
                                      aA + w * Array.sub (srcF, sb + 3))
                              end
                          val (r, g, b, a) = sumT (0, 0.0, 0.0, 0.0, 0.0)
                          val db = dRow + x * 4
                        in
                          Array.update (midF, db, r);
                          Array.update (midF, db + 1, g);
                          Array.update (midF, db + 2, b);
                          Array.update (midF, db + 3, a);
                          vLoopX (x + 1)
                        end
                  in vLoopX 0; vLoopY (y + 1) end
              val () = vLoopY 0
            in
              (* Pass 2: horizontal resample srcW x dstH -> dstW x dstH *)
              Image.Buffer.withBuffer {
                width = dstW, height = dstH, layout = lay, colorSpace = cs, alpha = alphaMode
              } (fn buf =>
                let
                  fun hLoopY y =
                    if y >= dstH then ()
                    else
                      let
                        val mRow = y * srcW * 4
                        fun hLoopX x =
                          if x >= dstW then ()
                          else
                            let
                              val {startIdx, weights} = Vector.sub (hTaps, x)
                              val nT = Vector.length weights
                              fun sumT (k, rA, gA, bA, aA) =
                                if k >= nT then (rA, gA, bA, aA)
                                else
                                  let
                                    val w = Vector.sub (weights, k)
                                    val mb = mRow + (startIdx + k) * 4
                                  in
                                    sumT (k + 1,
                                          rA + w * Array.sub (midF, mb),
                                          gA + w * Array.sub (midF, mb + 1),
                                          bA + w * Array.sub (midF, mb + 2),
                                          aA + w * Array.sub (midF, mb + 3))
                                  end
                              val (r0, g0, b0, a0) = sumT (0, 0.0, 0.0, 0.0, 0.0)
                            in
                              Image.Buffer.setChannelsF64 (buf, x, y, encodeOut (r0, g0, b0, a0));
                              hLoopX (x + 1)
                            end
                      in hLoopX 0; hLoopY (y + 1) end
                in hLoopY 0 end)
            end
        end
    end

  fun resize dims img = resizeWith defaultOptions dims img
end
