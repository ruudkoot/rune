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

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x < 0.0 then 0.0
    else if x > 1.0 then 1.0
    else x

  fun srgbToLinear (u : real) : real =
    if u <= 0.04045 then u / 12.92
    else Math.pow ((u + 0.055) / 1.055, 2.4)

  fun linearToSrgb (v : real) : real =
    if v <= 0.0031308 then v * 12.92
    else 1.055 * Math.pow (v, 1.0 / 2.4) - 0.055

  fun isAlreadyLinear (cs : Image.color_space) : bool =
    case cs of
      Image.LinearSRgb => true
    | Image.LinearGray => true
    | Image.LinearDisplayP3 => true
    | Image.CieXyzD50 => true
    | Image.CieXyzD65 => true
    | Image.CieLabD50 => true
    | _ => false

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
    in
      Vector.tabulate (dstLen, fn i =>
        let
          val center = (Real.fromInt i + 0.5) * scale - 0.5
          val firstRaw = Real.ceil (center - support)
          val lastRaw = Real.floor (center + support)
          val firstIdx = Int.max (0, firstRaw)
          val lastIdx = Int.min (srcLen - 1, lastRaw)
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
    in
      if dstW = srcW andalso dstH = srcH then img
      else if filter = Nearest then
        Image.Buffer.withBuffer {
          width = dstW, height = dstH, layout = lay, colorSpace = cs, alpha = alphaMode
        } (fn buf =>
          let
            fun loopY y =
              if y >= dstH then ()
              else
                let
                  val sy = Int.max (0, Int.min (srcH - 1, (y * srcH) div dstH))
                  fun loopX x =
                    if x >= dstW then ()
                    else
                      let
                        val sx = Int.max (0, Int.min (srcW - 1, (x * srcW) div dstW))
                        val chs = Image.getChannelsF64 (img, sx, sy)
                      in
                        Image.Buffer.setChannelsF64 (buf, x, y, chs);
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
          in loopY 0 end)
      else
        let
          val useLinear = linearLight andalso not (isAlreadyLinear cs)
          val hasAlpha = Image.hasAlpha lay andalso alphaMode <> Image.Opaque
          val doPremult = premultiplyAlpha andalso hasAlpha andalso alphaMode = Image.Unassociated
          val doUnpremult = premultiplyAlpha andalso hasAlpha andalso alphaMode = Image.Unassociated

          val hTaps = buildTaps (filter, srcW, dstW)
          val vTaps = buildTaps (filter, srcH, dstH)

          (* Extract source image into linear-light (premultiplied) F64 RGBA array: srcW * srcH * 4 *)
          val srcF = Array.array (srcW * srcH * 4, 0.0)
          fun loadY y =
            if y >= srcH then ()
            else
              let
                fun loadX x =
                  if x >= srcW then ()
                  else
                    let
                      val (c0, c1, c2, c3) = Image.getChannelsF64 (img, x, y)
                      val r0 = if useLinear then srgbToLinear (clamp01 c0) else c0
                      val g0 = if useLinear then srgbToLinear (clamp01 c1) else c1
                      val b0 = if useLinear then srgbToLinear (clamp01 c2) else c2
                      val a0 = if hasAlpha then clamp01 c3 else c3
                      val (r1, g1, b1) =
                        if doPremult then (r0 * a0, g0 * a0, b0 * a0)
                        else (r0, g0, b0)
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

          (* Pass 1: horizontal resample srcW x srcH -> dstW x srcH *)
          val midF = Array.array (dstW * srcH * 4, 0.0)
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
          (* Pass 2: vertical resample dstW x srcH -> dstW x dstH into target Image.t *)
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
                          val a1 = if hasAlpha then clamp01 a0 else a0
                          val (r1, g1, b1) =
                            if doUnpremult then
                              if a1 > 1.0e~12 then (r0 / a1, g0 / a1, b0 / a1)
                              else (0.0, 0.0, 0.0)
                            else (r0, g0, b0)
                          val r2 = if useLinear then clamp01 (linearToSrgb (clamp01 r1)) else r1
                          val g2 = if useLinear then clamp01 (linearToSrgb (clamp01 g1)) else g1
                          val b2 = if useLinear then clamp01 (linearToSrgb (clamp01 b1)) else b1
                        in
                          Image.Buffer.setChannelsF64 (buf, x, y, (r2, g2, b2, a1));
                          vLoopX (x + 1)
                        end
                  in vLoopX 0; vLoopY (y + 1) end
            in vLoopY 0 end)
        end
    end

  fun resize dims img = resizeWith defaultOptions dims img
end
