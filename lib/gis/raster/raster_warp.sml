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
            let val v = readBandAt (bd, r * w + c) in
              if GR.isNoDataValue (ndOpt, v) orelse not (isFiniteReal v) then NONE
              else SOME v
            end
        and readBandAt (bd', idx) = readBandVal (bd', idx)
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
              fun accum (c, r, wt, (sumV, sumW)) =
                if wt <= 0.0 then (sumV, sumW)
                else case at (c, r) of
                  NONE => (sumV, sumW)
                | SOME v => (sumV + v * wt, sumW + wt)
              val acc0 = (0.0, 0.0)
              val acc1 = accum (x0, y0, (1.0 - fx) * (1.0 - fy), acc0)
              val acc2 = accum (x0 + 1, y0, fx * (1.0 - fy), acc1)
              val acc3 = accum (x0, y0 + 1, (1.0 - fx) * fy, acc2)
              val (sv, sw) = accum (x0 + 1, y0 + 1, fx * fy, acc3)
            in
              if sw > 1.0e~12 then SOME (sv / sw) else NONE
            end
        | Bicubic =>
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
              fun rowLoop (dy, sv, sw) =
                if dy > 2 then (sv, sw)
                else
                  let
                    val wy = cubicWeight (fy - Real.fromInt dy)
                    fun colLoop (dx, sv', sw') =
                      if dx > 2 then (sv', sw')
                      else
                        let
                          val wx = cubicWeight (fx - Real.fromInt dx)
                          val wt = wx * wy
                        in
                          case at (x0 + dx, y0 + dy) of
                            NONE => colLoop (dx + 1, sv', sw')
                          | SOME v => colLoop (dx + 1, sv' + v * wt, sw' + wt)
                        end
                    val (sv', sw') = colLoop (~1, sv, sw)
                  in
                    rowLoop (dy + 1, sv', sw')
                  end
              val (sv, sw) = rowLoop (~1, 0.0, 0.0)
            in
              if Real.abs sw > 1.0e~12 then SOME (sv / sw) else NONE
            end
        | Lanczos3 =>
            let
              val cx = sx - 0.5
              val cy = sy - 0.5
              val x0 = Real.floor cx
              val y0 = Real.floor cy
              val fx = cx - Real.fromInt x0
              val fy = cy - Real.fromInt y0
              fun rowLoop (dy, sv, sw) =
                if dy > 3 then (sv, sw)
                else
                  let
                    val wy = lanczos3Weight (fy - Real.fromInt dy)
                    fun colLoop (dx, sv', sw') =
                      if dx > 3 then (sv', sw')
                      else
                        let
                          val wx = lanczos3Weight (fx - Real.fromInt dx)
                          val wt = wx * wy
                        in
                          case at (x0 + dx, y0 + dy) of
                            NONE => colLoop (dx + 1, sv', sw')
                          | SOME v => colLoop (dx + 1, sv' + v * wt, sw' + wt)
                        end
                    val (sv', sw') = colLoop (~2, sv, sw)
                  in
                    rowLoop (dy + 1, sv', sw')
                  end
              val (sv, sw) = rowLoop (~2, 0.0, 0.0)
            in
              if Real.abs sw > 1.0e~12 then SOME (sv / sw) else NONE
            end
        | Average =>
            let
              val hw = Real.max (0.5, 0.5 * footW)
              val hh = Real.max (0.5, 0.5 * footH)
              val eps = 1.0e~9
              val c0 = clampInt (0, w - 1, Real.floor (sx - hw + eps))
              val c1 = clampInt (0, w - 1, Real.ceil (sx + hw - eps) - 1)
              val r0 = clampInt (0, h - 1, Real.floor (sy - hh + eps))
              val r1 = clampInt (0, h - 1, Real.ceil (sy + hh - eps) - 1)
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
              val hw = Real.max (0.5, 0.5 * footW)
              val hh = Real.max (0.5, 0.5 * footH)
              val eps = 1.0e~9
              val c0 = clampInt (0, w - 1, Real.floor (sx - hw + eps))
              val c1 = clampInt (0, w - 1, Real.ceil (sx + hw - eps) - 1)
              val r0 = clampInt (0, h - 1, Real.floor (sy - hh + eps))
              val r1 = clampInt (0, h - 1, Real.ceil (sy + hh - eps) - 1)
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
              val hw = Real.max (0.5, 0.5 * footW)
              val hh = Real.max (0.5, 0.5 * footH)
              val eps = 1.0e~9
              val c0 = clampInt (0, w - 1, Real.floor (sx - hw + eps))
              val c1 = clampInt (0, w - 1, Real.ceil (sx + hw - eps) - 1)
              val r0 = clampInt (0, h - 1, Real.floor (sy - hh + eps))
              val r1 = clampInt (0, h - 1, Real.ceil (sy + hh - eps) - 1)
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
              val hw = Real.max (0.5, 0.5 * footW)
              val hh = Real.max (0.5, 0.5 * footH)
              val eps = 1.0e~9
              val c0 = clampInt (0, w - 1, Real.floor (sx - hw + eps))
              val c1 = clampInt (0, w - 1, Real.ceil (sx + hw - eps) - 1)
              val r0 = clampInt (0, h - 1, Real.floor (sy - hh + eps))
              val r1 = clampInt (0, h - 1, Real.ceil (sy + hh - eps) - 1)
              fun addBucket (v, acc) =
                let
                  val key = Real.round (v * 1000.0)
                  fun upd [] = [(key, v, 1)]
                    | upd ((k, rep, cnt) :: rest) =
                        if k = key then (k, rep, cnt + 1) :: rest
                        else (k, rep, cnt) :: upd rest
                in
                  upd acc
                end
              fun rLoop (r, acc) =
                if r > r1 then acc
                else
                  let
                    fun cLoop (c, a) =
                      if c > c1 then a
                      else case at (c, r) of
                        NONE => cLoop (c + 1, a)
                      | SOME v => cLoop (c + 1, addBucket (v, a))
                  in
                    rLoop (r + 1, cLoop (c0, acc))
                  end
              val buckets = rLoop (r0, [])
              fun bestOf (_, bestRep, _) [] = bestRep
                | bestOf (bestKey, bestRep, bestCnt) ((k, rep, cnt) :: rest) =
                    if cnt > bestCnt orelse (cnt = bestCnt andalso k < bestKey) then
                      bestOf (k, rep, cnt) rest
                    else
                      bestOf (bestKey, bestRep, bestCnt) rest
            in
              case buckets of
                [] => NONE
              | (k, rep, cnt) :: rest => SOME (bestOf (k, rep, cnt) rest)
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
          val (sx, sy) = GR.worldToPixel sgt (sxW, syW)
        in
          SOME (sx, sy)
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
          val fx =
            if c + 1 < dw andalso isFiniteReal (Array.sub (srcXArr, idx + 1)) then
              Real.abs (Array.sub (srcXArr, idx + 1) - sx)
            else if c > 0 andalso isFiniteReal (Array.sub (srcXArr, idx - 1)) then
              Real.abs (sx - Array.sub (srcXArr, idx - 1))
            else 1.0
          val fy =
            if r + 1 < dh andalso isFiniteReal (Array.sub (srcYArr, idx + dw)) then
              Real.abs (Array.sub (srcYArr, idx + dw) - sy)
            else if r > 0 andalso isFiniteReal (Array.sub (srcYArr, idx - dw)) then
              Real.abs (sy - Array.sub (srcYArr, idx - dw))
            else 1.0
        in
          (Real.max (1.0, fx), Real.max (1.0, fy))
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
        in
          loopI 0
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
      val dw = Int.max (1, Real.ceil (spanX / pw))
      val dh = Int.max (1, Real.ceil (spanY / phAbs))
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
        val c0 = Int.max (0, Real.floor (minC + eps))
        val c1 = Int.min (sw, Real.ceil (maxC - eps))
        val r0 = Int.max (0, Real.floor (minR + eps))
        val r1 = Int.min (sh, Real.ceil (maxR - eps))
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
          val minPw = List.foldl (fn (r, m) =>
            Real.min (m, Real.abs (#pixelWidth (GR.geotransform r))))
            (Real.abs (#pixelWidth (GR.geotransform (hd aligned)))) (tl aligned)
          val minPh = List.foldl (fn (r, m) =>
            Real.min (m, Real.abs (#pixelHeight (GR.geotransform r))))
            (Real.abs (#pixelHeight (GR.geotransform (hd aligned)))) (tl aligned)
          val dw = Int.max (1, Real.ceil ((#maxX unionBox - #minX unionBox) / minPw))
          val dh = Int.max (1, Real.ceil ((#maxY unionBox - #minY unionBox) / minPh))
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
          val _ = List.app (fn srcR =>
            let
              val warped = warpToGrid {
                src = srcR,
                dstGrid = {width = dw, height = dh, geotransform = outGt, crs = targetCrs},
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
                  fun loop i =
                    if i >= npix then ()
                    else
                      let val v = readBandVal (wBand, i) in
                        if not (GR.isNoDataValue (wNd, v)) andalso isFiniteReal v then
                          Array.update (outArr, i, v)
                        else ();
                        loop (i + 1)
                      end
                in
                  loop 0
                end) outBandsArr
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
          val rf = Real.fromInt f
          val ogt : GR.geotransform = {
            originX = #originX sgt,
            pixelWidth = #pixelWidth sgt * rf,
            rotX = #rotX sgt * rf,
            originY = #originY sgt,
            rotY = #rotY sgt * rf,
            pixelHeight = #pixelHeight sgt * rf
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
