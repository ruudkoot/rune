(* Raster reprojection, resampling, cropping, mosaicking, and overview
   pyramid generation (docs/plans/lib/gis.md, M14).

   Implements: RASTER_WARP *)
structure RasterWarp :> RASTER_WARP =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure C = Crs
  structure P = Proj
  structure GR = GeoRaster
  structure B = Binary

  datatype resample =
      Nearest
    | Bilinear
    | Bicubic
    | Lanczos3
    | Average
    | Mode
    | Min
    | Max

  type target_grid = {
    width : int,
    height : int,
    geotransform : GR.geotransform,
    crs : C.t option
  }

  fun isFiniteReal x = Real.isFinite x

  fun defaultNoDataForType (bt : GR.band_type) : real =
    case bt of
      GR.U8 => 0.0
    | GR.S8 => ~128.0
    | GR.U16 => 0.0
    | GR.S16 => ~32768.0
    | GR.U32 => 0.0
    | GR.S32 => ~2147483648.0
    | GR.F32 => ~9999.0
    | GR.F64 => ~9999.0

  fun readBandVal (bd : GR.band_data, idx : int) : real =
    case bd of
      Tiff.BandU8 v => Real.fromInt (Word8.toInt (Word8Vector.sub (v, idx)))
    | Tiff.BandS8 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandS16 v => Real.fromInt (Vector.sub (v, idx))
    | Tiff.BandU32 v => B.word32ToReal (Vector.sub (v, idx))
    | Tiff.BandS32 v => Real.fromLargeInt (Int32.toLarge (Vector.sub (v, idx)))
    | Tiff.BandF32 v => Vector.sub (v, idx)
    | Tiff.BandF64 v => Vector.sub (v, idx)

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun clampRoundInt (lo : int, hi : int, x : real) : int =
    if Real.isNan x then lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else
      let val r = Real.round x in
        if r < lo then lo else if r > hi then hi else r
      end

  fun realToWord32 (x : real) : Word32.word =
    if Real.isNan x orelse x <= 0.0 then 0w0
    else if x >= 4294967295.0 then 0wxFFFFFFFF
    else
      let
        val iv = Real.toLargeInt IEEEReal.TO_NEAREST x
        val lo = IntInf.toInt (IntInf.mod (iv, IntInf.fromInt 65536))
        val hi = IntInf.toInt (IntInf.div (iv, IntInf.fromInt 65536))
      in
        Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
      end

  fun realToInt32 (x : real) : Int32.int =
    if Real.isNan x then Int32.fromInt 0
    else if x <= ~2147483648.0 then valOf Int32.minInt
    else if x >= 2147483647.0 then valOf Int32.maxInt
    else Int32.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)

  fun packBand (bt : GR.band_type, arr : real array) : GR.band_data =
    let
      val n = Array.length arr
    in
      case bt of
        GR.U8 => Tiff.BandU8 (Word8Vector.tabulate (n, fn i =>
          Word8.fromInt (clampRoundInt (0, 255, Array.sub (arr, i)))))
      | GR.S8 => Tiff.BandS8 (Vector.tabulate (n, fn i =>
          clampRoundInt (~128, 127, Array.sub (arr, i))))
      | GR.U16 => Tiff.BandU16 (Vector.tabulate (n, fn i =>
          clampRoundInt (0, 65535, Array.sub (arr, i))))
      | GR.S16 => Tiff.BandS16 (Vector.tabulate (n, fn i =>
          clampRoundInt (~32768, 32767, Array.sub (arr, i))))
      | GR.U32 => Tiff.BandU32 (Vector.tabulate (n, fn i =>
          realToWord32 (Array.sub (arr, i))))
      | GR.S32 => Tiff.BandS32 (Vector.tabulate (n, fn i =>
          realToInt32 (Array.sub (arr, i))))
      | GR.F32 => Tiff.BandF32 (Vector.tabulate (n, fn i =>
          Array.sub (arr, i)))
      | GR.F64 => Tiff.BandF64 (Vector.tabulate (n, fn i =>
          Array.sub (arr, i)))
    end

  fun cubicWeight (t : real) : real =
    let
      val x = Real.abs t
    in
      if x < 1.0 then 1.5 * x * x * x - 2.5 * x * x + 1.0
      else if x < 2.0 then ~0.5 * x * x * x + 2.5 * x * x - 4.0 * x + 2.0
      else 0.0
    end

  fun sinc (x : real) : real =
    if Real.abs x < 1.0e~12 then 1.0
    else
      let val px = Math.pi * x in
        Math.sin px / px
      end

  fun lanczos3Weight (t : real) : real =
    let val x = Real.abs t in
      if x < 3.0 then sinc x * sinc (x / 3.0) else 0.0
    end

  fun hypot2 (a : real, b : real) : real = Math.sqrt (a * a + b * b)

  datatype mode_key =
      QuantKey of IntInf.int
    | HugeKey of real

  fun modeKeyOf (v : real) : mode_key =
    if Real.abs v < 1.0e15 then
      QuantKey (Real.toLargeInt IEEEReal.TO_NEAREST (v * 1000.0))
    else
      HugeKey v

  fun compareModeKey (a : mode_key, b : mode_key) : order =
    case (a, b) of
      (QuantKey x, QuantKey y) => IntInf.compare (x, y)
    | (HugeKey x, HugeKey y) => Real.compare (x, y)
    | (QuantKey _, HugeKey y) => if y < 0.0 then GREATER else LESS
    | (HugeKey x, QuantKey _) => if x < 0.0 then LESS else GREATER

  fun footprintBounds (w : int, h : int, sx : real, sy : real, footW : real, footH : real)
      : int * int * int * int =
    let
      val hw = Real.max (0.5, 0.5 * footW)
      val hh = Real.max (0.5, 0.5 * footH)
      val eps = 1.0e~9
      val wR = Real.fromInt w
      val hR = Real.fromInt h
      val loX = sx - hw + eps
      val hiX = sx + hw - eps
      val loY = sy - hh + eps
      val hiY = sy + hh - eps
      val c0 = if loX <= 0.0 then 0
               else if loX >= wR then w - 1
               else clampInt (0, w - 1, Real.floor loX)
      val c1 = if hiX <= 1.0 then 0
               else if hiX >= wR then w - 1
               else clampInt (0, w - 1, Real.ceil hiX - 1)
      val r0 = if loY <= 0.0 then 0
               else if loY >= hR then h - 1
               else clampInt (0, h - 1, Real.floor loY)
      val r1 = if hiY <= 1.0 then 0
               else if hiY >= hR then h - 1
               else clampInt (0, h - 1, Real.ceil hiY - 1)
    in
      (c0, Int.max (c0, c1), r0, Int.max (r0, r1))
    end

  (* Evaluate a resampling kernel at continuous source pixel coordinate (sx, sy)
     where pixel (c, r) has center (c + 0.5, r + 0.5). *)
  fun sampleKernel (kernel : resample, bd : GR.band_data, w : int, h : int,
                    ndOpt : real option, sx : real, sy : real,
                    footW : real, footH : real) : real option =
    if not (isFiniteReal sx andalso isFiniteReal sy) then NONE
    else if sx < 0.0 orelse sx >= Real.fromInt w orelse sy < 0.0 orelse sy >= Real.fromInt h then
      NONE
    else
      let
        fun at (c, r) : real option =
          if c < 0 orelse c >= w orelse r < 0 orelse r >= h then NONE
          else
            let val v = readBandVal (bd, r * w + c) in
              if GR.isNoDataValue (ndOpt, v) orelse not (isFiniteReal v) then NONE
              else SOME v
            end
        fun sampleBilinearAt (x0, y0, fx, fy) : real option =
          let
            fun accum (c, r, wt, (sumV, sumW)) =
              if wt <= 0.0 then (sumV, sumW)
              else case at (c, r) of
                NONE => (sumV, sumW)
              | SOME v => (sumV + v * wt, sumW + wt)
            val acc1 = accum (x0, y0, (1.0 - fx) * (1.0 - fy), (0.0, 0.0))
            val acc2 = accum (x0 + 1, y0, fx * (1.0 - fy), acc1)
            val acc3 = accum (x0, y0 + 1, (1.0 - fx) * fy, acc2)
            val (sv, sw) = accum (x0 + 1, y0 + 1, fx * fy, acc3)
          in
            if sw > 1.0e~12 then SOME (sv / sw) else NONE
          end
      in
        case kernel of
          Nearest =>
            let
              val c = clampInt (0, w - 1, Real.floor sx)
              val r = clampInt (0, h - 1, Real.floor sy)
            in
              at (c, r)
            end
        | Bilinear =>
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
            in
              sampleBilinearAt (x0, y0, fx, fy)
            end
        | Bicubic =>
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
              fun rowLoop (dy, sv, sw, coreCnt) =
                if dy > 2 then (sv, sw, coreCnt)
                else
                  let
                    val wy = cubicWeight (fy - Real.fromInt dy)
                    val inCoreY = dy = 0 orelse dy = 1
                    fun colLoop (dx, sv', sw', cc) =
                      if dx > 2 then (sv', sw', cc)
                      else
                        let
                          val wx = cubicWeight (fx - Real.fromInt dx)
                          val wt = wx * wy
                        in
                          case at (x0 + dx, y0 + dy) of
                            NONE => colLoop (dx + 1, sv', sw', cc)
                          | SOME v =>
                              let
                                val cc' = if inCoreY andalso (dx = 0 orelse dx = 1) then cc + 1 else cc
                              in
                                colLoop (dx + 1, sv' + v * wt, sw' + wt, cc')
                              end
                        end
                    val (sv', sw', cc') = colLoop (~1, sv, sw, coreCnt)
                  in
                    rowLoop (dy + 1, sv', sw', cc')
                  end
              val (sv, sw, coreCnt) = rowLoop (~1, 0.0, 0.0, 0)
            in
              if coreCnt = 0 then NONE
              else if coreCnt = 4 orelse sw >= 0.5 then
                if sw > 1.0e~12 then SOME (sv / sw) else sampleBilinearAt (x0, y0, fx, fy)
              else
                sampleBilinearAt (x0, y0, fx, fy)
            end
        | Lanczos3 =>
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
              fun rowLoop (dy, sv, sw, coreCnt) =
                if dy > 3 then (sv, sw, coreCnt)
                else
                  let
                    val wy = lanczos3Weight (fy - Real.fromInt dy)
                    val inCoreY = dy = 0 orelse dy = 1
                    fun colLoop (dx, sv', sw', cc) =
                      if dx > 3 then (sv', sw', cc)
                      else
                        let
                          val wx = lanczos3Weight (fx - Real.fromInt dx)
                          val wt = wx * wy
                        in
                          case at (x0 + dx, y0 + dy) of
                            NONE => colLoop (dx + 1, sv', sw', cc)
                          | SOME v =>
                              let
                                val cc' = if inCoreY andalso (dx = 0 orelse dx = 1) then cc + 1 else cc
                              in
                                colLoop (dx + 1, sv' + v * wt, sw' + wt, cc')
                              end
                        end
                    val (sv', sw', cc') = colLoop (~2, sv, sw, coreCnt)
                  in
                    rowLoop (dy + 1, sv', sw', cc')
                  end
              val (sv, sw, coreCnt) = rowLoop (~2, 0.0, 0.0, 0)
            in
              if coreCnt = 0 then NONE
              else if coreCnt = 4 orelse sw >= 0.5 then
                if sw > 1.0e~12 then SOME (sv / sw) else sampleBilinearAt (x0, y0, fx, fy)
              else
                sampleBilinearAt (x0, y0, fx, fy)
            end
        | Average =>
            let
              val (c0, c1, r0, r1) = footprintBounds (w, h, sx, sy, footW, footH)
              fun rLoop (r, sumV, cnt) =
                if r > r1 then (sumV, cnt)
                else
                  let
                    fun cLoop (c, sv, k) =
                      if c > c1 then (sv, k)
                      else case at (c, r) of
                        NONE => cLoop (c + 1, sv, k)
                      | SOME v => cLoop (c + 1, sv + v, k + 1)
                    val (sv, k) = cLoop (c0, sumV, cnt)
                  in
                    rLoop (r + 1, sv, k)
                  end
              val (sv, cnt) = rLoop (r0, 0.0, 0)
            in
              if cnt > 0 then SOME (sv / Real.fromInt cnt) else NONE
            end
        | Min =>
            let
              val (c0, c1, r0, r1) = footprintBounds (w, h, sx, sy, footW, footH)
              fun rLoop (r, best) =
                if r > r1 then best
                else
                  let
                    fun cLoop (c, b) =
                      if c > c1 then b
                      else case at (c, r) of
                        NONE => cLoop (c + 1, b)
                      | SOME v =>
                          case b of
                            NONE => cLoop (c + 1, SOME v)
                          | SOME cur => cLoop (c + 1, SOME (Real.min (cur, v)))
                  in
                    rLoop (r + 1, cLoop (c0, best))
                  end
            in
              rLoop (r0, NONE)
            end
        | Max =>
            let
              val (c0, c1, r0, r1) = footprintBounds (w, h, sx, sy, footW, footH)
              fun rLoop (r, best) =
                if r > r1 then best
                else
                  let
                    fun cLoop (c, b) =
                      if c > c1 then b
                      else case at (c, r) of
                        NONE => cLoop (c + 1, b)
                      | SOME v =>
                          case b of
                            NONE => cLoop (c + 1, SOME v)
                          | SOME cur => cLoop (c + 1, SOME (Real.max (cur, v)))
                  in
                    rLoop (r + 1, cLoop (c0, best))
                  end
            in
              rLoop (r0, NONE)
            end
        | Mode =>
            let
              val (c0, c1, r0, r1) = footprintBounds (w, h, sx, sy, footW, footH)
              fun rLoop (r, acc) =
                if r > r1 then acc
                else
                  let
                    fun cLoop (c, a) =
                      if c > c1 then a
                      else case at (c, r) of
                        NONE => cLoop (c + 1, a)
                      | SOME v => cLoop (c + 1, (modeKeyOf v, v) :: a)
                  in
                    rLoop (r + 1, cLoop (c0, acc))
                  end
              val items = rLoop (r0, [])
            in
              case items of
                [] => NONE
              | _ =>
                  let
                    val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => compareModeKey (k1, k2)) items
                    fun scanRuns ([], bestRep, _, _, _, _) = bestRep
                      | scanRuns ((k, v) :: rest, bestRep, bestCnt, curKey, curRep, curCnt) =
                          if compareModeKey (k, curKey) = EQUAL then
                            let
                              val c' = curCnt + 1
                            in
                              if c' > bestCnt then scanRuns (rest, curRep, c', curKey, curRep, c')
                              else scanRuns (rest, bestRep, bestCnt, curKey, curRep, c')
                            end
                          else
                            let
                              val (bRep', bCnt') =
                                if 1 > bestCnt then (v, 1) else (bestRep, bestCnt)
                            in
                              scanRuns (rest, bRep', bCnt', k, v, 1)
                            end
                    val (k0, v0) = hd sorted
                  in
                    SOME (scanRuns (tl sorted, v0, 1, k0, v0, 1))
                  end
            end
      end

  fun buildInvTransform (srcCrsOpt : C.t option, dstCrsOpt : C.t option,
                         gpOpt : P.grid_provider option) : (real * real -> real * real) option =
    case (srcCrsOpt, dstCrsOpt) of
      (SOME sc, SOME dc) =>
        if C.isSame (sc, dc) then NONE
        else
          let
            val gp = case gpOpt of SOME p => p | NONE => P.emptyGridProvider
            val pipe = P.createWith {gridProvider = gp, epochYear = NONE} (dc, sc)
          in
            SOME (fn (x, y) =>
              let val c = P.transformCoord pipe (G.xy (x, y)) in
                (#x c, #y c)
              end)
          end
    | _ => NONE

  fun warpToGridWithLimits (lim : GR.limits)
        {src, dstGrid : target_grid, resample, dstBandType, dstNoData, gridProvider} : GR.t =
    let
      val dw = #width dstGrid
      val dh = #height dstGrid
      val dgt = #geotransform dstGrid
      val nb = GR.bandCount src
      val _ = GR.checkDimensions (lim, dw, dh, nb)
      val _ = ignore (GR.worldToPixel dgt (0.0, 0.0))
      val sw = GR.width src
      val sh = GR.height src
      val sgt = GR.geotransform src
      val _ = ignore (GR.worldToPixel sgt (0.0, 0.0))
      val invTrOpt = buildInvTransform (GR.crs src, #crs dstGrid, gridProvider)
      val dstCrsFinal =
        case #crs dstGrid of
          SOME c => SOME c
        | NONE => GR.crs src

      fun dstCenterToSrcPixel (dc : int, dr : int) : (real * real) option =
        let
          val (wx, wy) = GR.pixelCenterToWorld dgt (dc, dr)
          val (sxW, syW) =
            case invTrOpt of
              NONE => (wx, wy)
            | SOME f => f (wx, wy)
        in
          if not (isFiniteReal sxW andalso isFiniteReal syW) then NONE
          else
            let val (sx, sy) = GR.worldToPixel sgt (sxW, syW) in
              if isFiniteReal sx andalso isFiniteReal sy then SOME (sx, sy) else NONE
            end
        end
        handle E.GisError {code = E.ProjectionDomain, ...} => NONE

      (* Estimate local footprint scale in source pixels *)
      val npix = dw * dh
      val srcXArr = Array.array (npix, Real.posInf)
      val srcYArr = Array.array (npix, Real.posInf)
      val _ =
        let
          fun rLoop r =
            if r >= dh then ()
            else
              let
                fun cLoop c =
                  if c >= dw then ()
                  else
                    let
                      val idx = r * dw + c
                    in
                      (case dstCenterToSrcPixel (c, r) of
                        NONE => ()
                      | SOME (sx, sy) => (
                          Array.update (srcXArr, idx, sx);
                          Array.update (srcYArr, idx, sy)
                        ));
                      cLoop (c + 1)
                    end
              in
                cLoop 0;
                rLoop (r + 1)
              end
        in
          rLoop 0
        end

      fun footScale (c : int, r : int) : real * real =
        let
          val idx = r * dw + c
          val sx = Array.sub (srcXArr, idx)
          val sy = Array.sub (srcYArr, idx)
          fun minDiff (aOpt : real option, bOpt : real option) : real =
            case (aOpt, bOpt) of
              (SOME a, SOME b) => Real.min (a, b)
            | (SOME a, NONE) => a
            | (NONE, SOME b) => b
            | (NONE, NONE) => 0.0
          val dxR =
            if c + 1 < dw andalso isFiniteReal (Array.sub (srcXArr, idx + 1)) then
              SOME (Real.abs (Array.sub (srcXArr, idx + 1) - sx))
            else NONE
          val dxL =
            if c > 0 andalso isFiniteReal (Array.sub (srcXArr, idx - 1)) then
              SOME (Real.abs (sx - Array.sub (srcXArr, idx - 1)))
            else NONE
          val dyR =
            if c + 1 < dw andalso isFiniteReal (Array.sub (srcYArr, idx + 1)) then
              SOME (Real.abs (Array.sub (srcYArr, idx + 1) - sy))
            else NONE
          val dyL =
            if c > 0 andalso isFiniteReal (Array.sub (srcYArr, idx - 1)) then
              SOME (Real.abs (sy - Array.sub (srcYArr, idx - 1)))
            else NONE
          val dxD =
            if r + 1 < dh andalso isFiniteReal (Array.sub (srcXArr, idx + dw)) then
              SOME (Real.abs (Array.sub (srcXArr, idx + dw) - sx))
            else NONE
          val dxU =
            if r > 0 andalso isFiniteReal (Array.sub (srcXArr, idx - dw)) then
              SOME (Real.abs (sx - Array.sub (srcXArr, idx - dw)))
            else NONE
          val dyD =
            if r + 1 < dh andalso isFiniteReal (Array.sub (srcYArr, idx + dw)) then
              SOME (Real.abs (Array.sub (srcYArr, idx + dw) - sy))
            else NONE
          val dyU =
            if r > 0 andalso isFiniteReal (Array.sub (srcYArr, idx - dw)) then
              SOME (Real.abs (sy - Array.sub (srcYArr, idx - dw)))
            else NONE
          val fx = minDiff (dxR, dxL) + minDiff (dxD, dxU)
          val fy = minDiff (dyR, dyL) + minDiff (dyD, dyU)
        in
          (Real.min (Real.fromInt sw, Real.max (1.0, fx)),
           Real.min (Real.fromInt sh, Real.max (1.0, fy)))
        end

      val outBands = Vector.tabulate (nb, fn b =>
        let
          val srcBand = GR.band (src, b)
          val srcMeta = GR.bandMeta (src, b)
          val srcNd = #noData srcMeta
          val bt = case dstBandType of SOME t => t | NONE => GR.bandType srcBand
          val outNd =
            case dstNoData of
              SOME v => v
            | NONE =>
                case srcNd of
                  SOME v => v
                | NONE => defaultNoDataForType bt
          val arr = Array.array (npix, outNd)
          fun rLoop r =
            if r >= dh then ()
            else
              let
                fun cLoop c =
                  if c >= dw then ()
                  else
                    let
                      val idx = r * dw + c
                      val sx = Array.sub (srcXArr, idx)
                      val sy = Array.sub (srcYArr, idx)
                    in
                      if isFiniteReal sx andalso isFiniteReal sy then
                        let
                          val (fw, fh) =
                            case resample of
                              Average => footScale (c, r)
                            | Mode => footScale (c, r)
                            | Min => footScale (c, r)
                            | Max => footScale (c, r)
                            | _ => (1.0, 1.0)
                        in
                          case sampleKernel (resample, srcBand, sw, sh, srcNd, sx, sy, fw, fh) of
                            NONE => ()
                          | SOME v => Array.update (arr, idx, v)
                        end
                      else ();
                      cLoop (c + 1)
                    end
              in
                cLoop 0;
                rLoop (r + 1)
              end
          val _ = rLoop 0
        in
          packBand (bt, arr)
        end)

      val outMeta = Vector.tabulate (nb, fn b =>
        let
          val srcMeta = GR.bandMeta (src, b)
          val bt = case dstBandType of SOME t => t | NONE => GR.bandType (GR.band (src, b))
          val nd =
            case dstNoData of
              SOME v => SOME v
            | NONE =>
                case #noData srcMeta of
                  SOME v => SOME v
                | NONE => SOME (defaultNoDataForType bt)
        in
          {
            name = #name srcMeta,
            noData = nd,
            scale = #scale srcMeta,
            offset = #offset srcMeta,
            unit = #unit srcMeta
          }
        end)
    in
      GR.makeWithLimits lim {
        width = dw,
        height = dh,
        geotransform = dgt,
        crs = dstCrsFinal,
        bands = outBands,
        meta = SOME outMeta,
        overviews = []
      }
    end

  fun warpToGrid spec = warpToGridWithLimits GR.defaultLimits spec

  fun warpToCrs {src, dstCrs, targetRes, resample, dstBandType, gridProvider} : GR.t =
    let
      val srcCrs =
        case GR.crs src of
          SOME c => c
        | NONE => E.fail (E.InvalidCrs, "warpToCrs requires source raster to have a CRS")
      val gp = case gridProvider of SOME p => p | NONE => P.emptyGridProvider
      val fwd = P.createWith {gridProvider = gp, epochYear = NONE} (srcCrs, dstCrs)
      val sw = GR.width src
      val sh = GR.height src
      val sgt = GR.geotransform src
      val nSteps = 16
      val pts = ref []
      val _ =
        let
          fun addSample (cFrac : real, rFrac : real) =
            let
              val (wx, wy) = GR.pixelToWorld sgt (cFrac * Real.fromInt sw, rFrac * Real.fromInt sh)
              val p = P.transformCoord fwd (G.xy (wx, wy))
            in
              if isFiniteReal (#x p) andalso isFiniteReal (#y p) then
                pts := (#x p, #y p) :: !pts
              else ()
            end
            handle E.GisError {code = E.ProjectionDomain, ...} => ()
          fun loopI i =
            if i > nSteps then ()
            else
              let
                val fi = Real.fromInt i / Real.fromInt nSteps
              in
                addSample (fi, 0.0);
                addSample (fi, 1.0);
                addSample (0.0, fi);
                addSample (1.0, fi);
                addSample (fi, 0.5);
                addSample (0.5, fi);
                loopI (i + 1)
              end
          fun loopInterior (iy, ix) =
            if iy > 4 then ()
            else if ix > 4 then loopInterior (iy + 1, 1)
            else (
              addSample (Real.fromInt ix / 5.0, Real.fromInt iy / 5.0);
              loopInterior (iy, ix + 1)
            )
        in
          loopI 0;
          loopInterior (1, 1)
        end
      val (minX, minY, maxX, maxY) =
        case !pts of
          [] => E.fail (E.ProjectionDomain, "warpToCrs: no source points project into target CRS")
        | (x0, y0) :: rest =>
            List.foldl (fn ((x, y), (lx, ly, hx, hy)) =>
              (Real.min (lx, x), Real.min (ly, y), Real.max (hx, x), Real.max (hy, y)))
              (x0, y0, x0, y0) rest
      val spanX = maxX - minX
      val spanY = maxY - minY
      val _ =
        if spanX <= 0.0 orelse spanY <= 0.0 orelse not (isFiniteReal spanX andalso isFiniteReal spanY) then
          E.fail (E.ProjectionDomain, "warpToCrs: degenerate projected bounding box")
        else ()
      val (pw, phAbs) =
        case targetRes of
          SOME (rx, ry) =>
            if rx <= 0.0 orelse ry <= 0.0 orelse not (isFiniteReal rx andalso isFiniteReal ry) then
              E.fail (E.InvalidGeometry, "warpToCrs: targetRes must be positive and finite")
            else (rx, ry)
        | NONE =>
            let
              (* Estimate pixel size preserving approximate sample count and square-ish aspect *)
              val diagSrc = Math.sqrt (Real.fromInt sw * Real.fromInt sw + Real.fromInt sh * Real.fromInt sh)
              val diagDst = Math.sqrt (spanX * spanX + spanY * spanY)
              val res = diagDst / Real.max (1.0, diagSrc)
            in
              (res, res)
            end
      val dwReal = spanX / pw
      val dhReal = spanY / phAbs
      val () =
        if not (isFiniteReal dwReal andalso isFiniteReal dhReal)
           orelse dwReal > Real.fromInt (#maxWidth GR.defaultLimits)
           orelse dhReal > Real.fromInt (#maxHeight GR.defaultLimits)
        then E.fail (E.LimitExceeded, "warpToCrs: output grid dimensions exceed limits")
        else ()
      val dw = Int.max (1, Real.ceil dwReal)
      val dh = Int.max (1, Real.ceil dhReal)
      val dgt = GR.northUpGeotransform {
        originX = minX,
        originY = maxY,
        pixelWidth = pw,
        pixelHeightAbs = phAbs
      }
    in
      warpToGrid {
        src = src,
        dstGrid = {width = dw, height = dh, geotransform = dgt, crs = SOME dstCrs},
        resample = resample,
        dstBandType = dstBandType,
        dstNoData = NONE,
        gridProvider = gridProvider
      }
    end

  fun crop {src, bbox : G.bbox} : GR.t =
    if not (isFiniteReal (#minX bbox) andalso isFiniteReal (#minY bbox)
            andalso isFiniteReal (#maxX bbox) andalso isFiniteReal (#maxY bbox))
       orelse #minX bbox >= #maxX bbox orelse #minY bbox >= #maxY bbox
    then E.fail (E.InvalidGeometry, "crop: bbox must be finite and non-empty")
    else
      let
        val sw = GR.width src
        val sh = GR.height src
        val sgt = GR.geotransform src
        val corners = [
          (#minX bbox, #minY bbox),
          (#maxX bbox, #minY bbox),
          (#maxX bbox, #maxY bbox),
          (#minX bbox, #maxY bbox)
        ]
        val pixCorners = List.map (GR.worldToPixel sgt) corners
        val (minC, maxC, minR, maxR) =
          case pixCorners of
            (c0, r0) :: rest =>
              List.foldl (fn ((c, r), (lc, hc, lr, hr)) =>
                (Real.min (lc, c), Real.max (hc, c), Real.min (lr, r), Real.max (hr, r)))
                (c0, c0, r0, r0) rest
          | [] => (0.0, 0.0, 0.0, 0.0)
        val eps = 1.0e~9
        val swR = Real.fromInt sw
        val shR = Real.fromInt sh
        val () =
          if not (isFiniteReal minC andalso isFiniteReal maxC
                  andalso isFiniteReal minR andalso isFiniteReal maxR)
             orelse maxC <= 0.0 orelse minC >= swR orelse maxR <= 0.0 orelse minR >= shR
          then E.fail (E.InvalidGeometry, "crop: bbox does not overlap raster extent")
          else ()
        val c0 = if minC <= 0.0 then 0 else Real.floor (Real.min (swR, minC + eps))
        val c1 = if maxC >= swR then sw else Real.ceil (Real.max (0.0, maxC - eps))
        val r0 = if minR <= 0.0 then 0 else Real.floor (Real.min (shR, minR + eps))
        val r1 = if maxR >= shR then sh else Real.ceil (Real.max (0.0, maxR - eps))
        val cw = c1 - c0
        val ch = r1 - r0
      in
        if cw <= 0 orelse ch <= 0 then
          E.fail (E.InvalidGeometry, "crop: bbox does not overlap raster extent")
        else
          let
            val (newOx, newOy) = GR.pixelToWorld sgt (Real.fromInt c0, Real.fromInt r0)
            val newGt : GR.geotransform = {
              originX = newOx,
              pixelWidth = #pixelWidth sgt,
              rotX = #rotX sgt,
              originY = newOy,
              rotY = #rotY sgt,
              pixelHeight = #pixelHeight sgt
            }
            val nb = GR.bandCount src
            val npix = cw * ch
            val outBands = Vector.tabulate (nb, fn b =>
              let
                val sBand = GR.band (src, b)
                val bt = GR.bandType sBand
                val arr = Array.array (npix, 0.0)
                fun rLoop dr =
                  if dr >= ch then ()
                  else
                    let
                      val sr = r0 + dr
                      fun cLoop dc =
                        if dc >= cw then ()
                        else
                          let
                            val sc = c0 + dc
                            val v = readBandVal (sBand, sr * sw + sc)
                          in
                            Array.update (arr, dr * cw + dc, v);
                            cLoop (dc + 1)
                          end
                    in
                      cLoop 0;
                      rLoop (dr + 1)
                    end
                val _ = rLoop 0
              in
                packBand (bt, arr)
              end)
            val outMeta = Vector.tabulate (nb, fn b => GR.bandMeta (src, b))
          in
            GR.make {
              width = cw,
              height = ch,
              geotransform = newGt,
              crs = GR.crs src,
              bands = outBands,
              meta = SOME outMeta,
              overviews = []
            }
          end
      end

  fun pointInGeom (geom : G.t, wx : real, wy : real) : bool =
    GT.covers (geom, G.point (G.xy (wx, wy)))

  fun maskByGeom {src, geom, invert, noData} : GR.t =
    if G.isEmpty geom then
      E.fail (E.InvalidGeometry, "maskByGeom: geometry is empty")
    else
      let
        val w = GR.width src
        val h = GR.height src
        val gt = GR.geotransform src
        val nb = GR.bandCount src
        val npix = w * h
        val keepMask = Array.array (npix, false)
        val geomBox =
          case G.envelope geom of
            SOME b => b
          | NONE => E.fail (E.InvalidGeometry, "maskByGeom: geometry has no envelope")
        val _ =
          let
            fun rLoop r =
              if r >= h then ()
              else
                let
                  fun cLoop c =
                    if c >= w then ()
                    else
                      let
                        val (wx, wy) = GR.pixelCenterToWorld gt (c, r)
                        val inside =
                          wx >= #minX geomBox andalso wx <= #maxX geomBox
                          andalso wy >= #minY geomBox andalso wy <= #maxY geomBox
                          andalso pointInGeom (geom, wx, wy)
                        val keep = if invert then not inside else inside
                      in
                        Array.update (keepMask, r * w + c, keep);
                        cLoop (c + 1)
                      end
                in
                  cLoop 0;
                  rLoop (r + 1)
                end
          in
            rLoop 0
          end
        val outBands = Vector.tabulate (nb, fn b =>
          let
            val sBand = GR.band (src, b)
            val sMeta = GR.bandMeta (src, b)
            val bt = GR.bandType sBand
            val ndVal =
              case noData of
                SOME v => v
              | NONE =>
                  case #noData sMeta of
                    SOME v => v
                  | NONE => defaultNoDataForType bt
            val arr = Array.array (npix, ndVal)
            fun loop i =
              if i >= npix then ()
              else
                (if Array.sub (keepMask, i) then
                   Array.update (arr, i, readBandVal (sBand, i))
                 else ();
                 loop (i + 1))
            val _ = loop 0
          in
            packBand (bt, arr)
          end)
        val outMeta = Vector.tabulate (nb, fn b =>
          let
            val sMeta = GR.bandMeta (src, b)
            val bt = GR.bandType (GR.band (src, b))
            val ndOpt =
              case noData of
                SOME v => SOME v
              | NONE =>
                  case #noData sMeta of
                    SOME v => SOME v
                  | NONE => SOME (defaultNoDataForType bt)
          in
            {
              name = #name sMeta,
              noData = ndOpt,
              scale = #scale sMeta,
              offset = #offset sMeta,
              unit = #unit sMeta
            }
          end)
      in
        GR.make {
          width = w,
          height = h,
          geotransform = gt,
          crs = GR.crs src,
          bands = outBands,
          meta = SOME outMeta,
          overviews = []
        }
      end

  fun cropToGeom {src, geom, maskOutside} : GR.t =
    case G.envelope geom of
      NONE => E.fail (E.InvalidGeometry, "cropToGeom: geometry is empty")
    | SOME env =>
        let
          val cropped = crop {src = src, bbox = env}
        in
          if maskOutside then
            maskByGeom {src = cropped, geom = geom, invert = false, noData = NONE}
          else cropped
        end

  fun mosaic {rasters, resample, crs} : GR.t =
    case rasters of
      [] => E.fail (E.InvalidGeometry, "mosaic: raster list must not be empty")
    | first :: rest =>
        let
          val nb = GR.bandCount first
          val _ = List.app (fn r =>
            if GR.bandCount r <> nb then
              E.fail (E.InvalidGeometry, "mosaic: all rasters must have the same band count")
            else ()) rest
          val targetCrs =
            case crs of
              SOME c => SOME c
            | NONE => GR.crs first
          (* Reproject any input whose CRS differs from targetCrs *)
          val aligned = List.map (fn r =>
            case (GR.crs r, targetCrs) of
              (SOME rc, SOME tc) =>
                if C.isSame (rc, tc) then r
                else warpToCrs {
                  src = r, dstCrs = tc, targetRes = NONE,
                  resample = resample, dstBandType = NONE, gridProvider = NONE
                }
            | _ => r) rasters
          val bbs = List.map GR.bounds aligned
          val unionBox = List.foldl G.bboxUnion (hd bbs) (tl bbs)
          fun rasterRes (r : GR.t) : real * real =
            let val gt = GR.geotransform r in
              (hypot2 (#pixelWidth gt, #rotY gt), hypot2 (#rotX gt, #pixelHeight gt))
            end
          val (pw0, ph0) = rasterRes (hd aligned)
          val (minPw, minPh) = List.foldl (fn (r, (mpw, mph)) =>
            let val (rw, rh) = rasterRes r in
              (Real.min (mpw, rw), Real.min (mph, rh))
            end) (pw0, ph0) (tl aligned)
          val () =
            if not (isFiniteReal minPw andalso isFiniteReal minPh) orelse minPw <= 0.0 orelse minPh <= 0.0 then
              E.fail (E.InvalidGeometry, "mosaic: input rasters must have positive finite resolution")
            else ()
          val dwReal = (#maxX unionBox - #minX unionBox) / minPw
          val dhReal = (#maxY unionBox - #minY unionBox) / minPh
          val () =
            if not (isFiniteReal dwReal andalso isFiniteReal dhReal)
               orelse dwReal > Real.fromInt (#maxWidth GR.defaultLimits)
               orelse dhReal > Real.fromInt (#maxHeight GR.defaultLimits)
            then E.fail (E.LimitExceeded, "mosaic: output grid dimensions exceed limits")
            else ()
          val dw = Int.max (1, Real.ceil dwReal)
          val dh = Int.max (1, Real.ceil dhReal)
          val _ = GR.checkDimensions (GR.defaultLimits, dw, dh, nb)
          val outGt = GR.northUpGeotransform {
            originX = #minX unionBox,
            originY = #maxY unionBox,
            pixelWidth = minPw,
            pixelHeightAbs = minPh
          }
          val npix = dw * dh
          val outBandsArr = Vector.tabulate (nb, fn b =>
            let
              val sBand = GR.band (first, b)
              val bt = GR.bandType sBand
              val nd =
                case GR.noData (first, b) of
                  SOME v => v
                | NONE => defaultNoDataForType bt
            in
              (bt, nd, Array.array (npix, nd))
            end)
          val dwR = Real.fromInt dw
          val dhR = Real.fromInt dh
          val _ = List.app (fn srcR =>
            let
              val sb = GR.bounds srcR
              val (cA, rA) = GR.worldToPixel outGt (#minX sb, #maxY sb)
              val (cB, rB) = GR.worldToPixel outGt (#maxX sb, #minY sb)
              val x0 = if cA <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (dwR, cA)) - 1)
              val y0 = if rA <= 1.0 then 0 else Int.max (0, Real.floor (Real.min (dhR, rA)) - 1)
              val x1 = if cB >= dwR - 1.0 then dw else Int.min (dw, Real.ceil (Real.max (0.0, cB)) + 1)
              val y1 = if rB >= dhR - 1.0 then dh else Int.min (dh, Real.ceil (Real.max (0.0, rB)) + 1)
              val subW = x1 - x0
              val subH = y1 - y0
            in
              if subW <= 0 orelse subH <= 0 then ()
              else
                let
                  val (subOx, subOy) = GR.pixelToWorld outGt (Real.fromInt x0, Real.fromInt y0)
                  val subGt = GR.northUpGeotransform {
                    originX = subOx,
                    originY = subOy,
                    pixelWidth = minPw,
                    pixelHeightAbs = minPh
                  }
                  val warped = warpToGrid {
                    src = srcR,
                    dstGrid = {width = subW, height = subH, geotransform = subGt, crs = targetCrs},
                    resample = resample,
                    dstBandType = NONE,
                    dstNoData = NONE,
                    gridProvider = NONE
                  }
                in
                  Vector.appi (fn (b, (_, _, outArr)) =>
                    let
                      val wBand = GR.band (warped, b)
                      val wNd = GR.noData (warped, b)
                      fun rLoop ry =
                        if ry >= subH then ()
                        else
                          let
                            val dstRow = (y0 + ry) * dw + x0
                            val srcRow = ry * subW
                            fun cLoop cx =
                              if cx >= subW then ()
                              else
                                let val v = readBandVal (wBand, srcRow + cx) in
                                  if not (GR.isNoDataValue (wNd, v)) andalso isFiniteReal v then
                                    Array.update (outArr, dstRow + cx, v)
                                  else ();
                                  cLoop (cx + 1)
                                end
                          in
                            cLoop 0;
                            rLoop (ry + 1)
                          end
                    in
                      rLoop 0
                    end) outBandsArr
                end
            end) aligned
          val outBands = Vector.map (fn (bt, _, arr) => packBand (bt, arr)) outBandsArr
          val outMeta = Vector.tabulate (nb, fn b =>
            let
              val sm = GR.bandMeta (first, b)
              val (_, nd, _) = Vector.sub (outBandsArr, b)
            in
              {
                name = #name sm,
                noData = SOME nd,
                scale = #scale sm,
                offset = #offset sm,
                unit = #unit sm
              }
            end)
        in
          GR.make {
            width = dw,
            height = dh,
            geotransform = outGt,
            crs = targetCrs,
            bands = outBands,
            meta = SOME outMeta,
            overviews = []
          }
        end

  fun buildOverviews {src, factors, resample} : GR.t =
    let
      val _ = List.app (fn f =>
        if f < 2 then E.fail (E.InvalidGeometry, "buildOverviews: factor must be >= 2")
        else ()) factors
      val sw = GR.width src
      val sh = GR.height src
      val sgt = GR.geotransform src
      val crs = GR.crs src
      val ovs = List.map (fn f =>
        let
          val ow = Int.max (1, sw div f)
          val oh = Int.max (1, sh div f)
          val sx = Real.fromInt sw / Real.fromInt ow
          val sy = Real.fromInt sh / Real.fromInt oh
          val ogt : GR.geotransform = {
            originX = #originX sgt,
            pixelWidth = #pixelWidth sgt * sx,
            rotX = #rotX sgt * sy,
            originY = #originY sgt,
            rotY = #rotY sgt * sx,
            pixelHeight = #pixelHeight sgt * sy
          }
        in
          warpToGrid {
            src = src,
            dstGrid = {width = ow, height = oh, geotransform = ogt, crs = crs},
            resample = resample,
            dstBandType = NONE,
            dstNoData = NONE,
            gridProvider = NONE
          }
        end) factors
    in
      GR.withOverviews ovs src
    end
end
