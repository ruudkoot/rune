(* 2D astronomical image analysis: SEP/SExtractor bicubic mesh background & RMS
   estimation, DAOStarFinder matched-filter & deblended segmentation source
   detection, exact analytical circular/elliptical aperture photometry, and
   Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`.

   Implements: ASTRO_PHOT *)
structure AstroPhot :> ASTRO_PHOT =
struct
  (* ---- Types ---- *)

  type image2d = {
    width : int,
    height : int,
    data : real vector
  }

  type seg_map = {
    width : int,
    height : int,
    data : int vector
  }

  type bg_config = {
    boxWidth : int,
    boxHeight : int,
    filterWidth : int,
    filterHeight : int,
    sigmaClip : real,
    maxIters : int
  }

  type background = {
    backMap : image2d,
    rmsMap : image2d,
    globalBack : real,
    globalRms : real
  }

  type source = {
    id : int,
    x : real,
    y : real,
    flux : real,
    peak : real,
    fwhm : real,
    semiMajor : real,
    semiMinor : real,
    thetaRad : real,
    kronRadius : real,
    sharpness : real,
    roundness : real,
    npix : int,
    flags : Word32.word
  }

  type dao_config = {
    fwhm : real,
    threshold : real,
    sharpLo : real,
    sharpHi : real,
    roundLo : real,
    roundHi : real,
    excludeBorder : bool,
    limits : AstroLimits.t
  }

  type seg_config = {
    threshold : real,
    minArea : int,
    connectivity : int,
    deblendLevels : int,
    deblendContrast : real,
    limits : AstroLimits.t
  }

  datatype overlap_mode =
      Exact
    | Subpixel of int
    | Center

  datatype aperture =
      CircleAp of {x : real, y : real, r : real}
    | EllipseAp of {x : real, y : real, a : real, b : real, thetaRad : real}
    | CircularAnnulus of {x : real, y : real, rIn : real, rOut : real}
    | EllipticalAnnulus of {x : real, y : real, aIn : real, aOut : real, bOut : real, thetaRad : real}

  type aperture_result = {
    flux : real,
    fluxErr : real option,
    area : real,
    localSkyPerPix : real option,
    hasMasked : bool
  }

  datatype psf_model =
      Gaussian2d of {sigmaX : real, sigmaY : real, thetaRad : real}
    | Moffat2d of {alpha : real, beta : real, ellip : real, thetaRad : real}

  type epsf = {
    cutoutSize : int,
    oversample : int,
    gridN : int,
    halfPix : real,
    data : real vector
  }

  type psf_fit = {
    x : real,
    y : real,
    flux : real,
    fluxErr : real,
    background : real,
    chi2Reduced : real,
    converged : bool
  }

  (* ---- Constants & Diagnostics ---- *)

  val pi = 3.14159265358979323846
  val twoPi = 2.0 * pi
  val fwhmToSigma = 1.0 / (2.0 * Math.sqrt (2.0 * Math.ln 2.0))
  val sigmaToFwhm = 2.0 * Math.sqrt (2.0 * Math.ln 2.0)
  val nanReal = Real.posInf - Real.posInf

  (* Source quality bitmask flags (all < 0x80000000 for 31-bit safety). *)
  val flagNone : Word32.word = 0wx0
  val flagNeighbors : Word32.word = 0wx1
  val flagBlended : Word32.word = 0wx2
  val flagMasked : Word32.word = 0wx4
  val flagEdge : Word32.word = 0wx8

  val defaultBgConfig : bg_config = {
    boxWidth = 64,
    boxHeight = 64,
    filterWidth = 3,
    filterHeight = 3,
    sigmaClip = 3.0,
    maxIters = 5
  }

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun checkFinite (ctx, name, x : real) =
    if Real.isFinite x then ()
    else fail (AstroError.InvalidArgument, ctx, name ^ " must be finite")

  fun extract2d (ctx : string, img : image2d) : int * int * real vector =
    let
      val w = #width img
      val h = #height img
      val data = #data img
    in
      if w < 1 orelse h < 1 then
        fail (AstroError.InvalidArgument, ctx, "2D image dimensions must be >= 1")
      else if Vector.length data <> w * h then
        fail (AstroError.InvalidArgument, ctx, "2D image data length does not match width * height")
      else
        (w, h, data)
    end

  fun extract2dMatch (ctx : string, name : string, w : int, h : int, opt : image2d option) : real vector option =
    case opt of
      NONE => NONE
    | SOME arr =>
        if #width arr <> w orelse #height arr <> h then
          fail (AstroError.InvalidArgument, ctx, name ^ " shape does not match image shape")
        else if Vector.length (#data arr) <> w * h then
          fail (AstroError.InvalidArgument, ctx, name ^ " data length does not match width * height")
        else
          SOME (#data arr)

  fun isMaskPixel (maskOpt : real vector option, idx : int) : bool =
    case maskOpt of
      NONE => false
    | SOME mv =>
        let
          val m = Vector.sub (mv, idx)
        in
          not (Real.isFinite m) orelse Real.!= (m, 0.0)
        end

  fun makeF64Image (w : int, h : int, data : real vector) : image2d =
    {width = w, height = h, data = data}

  fun makeI32Image (w : int, h : int, segs : int array) : seg_map =
    {width = w, height = h, data = Array.vector segs}

  (* ---- Sorting, Median, and Sigma-Clipped Statistics Helpers ---- *)

  fun sortedMedianSlice (arr : real array, lo : int, hi : int) : real =
    let
      val k = hi - lo
    in
      if k <= 0 then 0.0
      else if k mod 2 = 1 then Array.sub (arr, lo + k div 2)
      else
        let val mid = lo + k div 2
        in 0.5 * (Array.sub (arr, mid - 1) + Array.sub (arr, mid)) end
    end

  fun sliceMoments (arr : real array, lo : int, hi : int) : real * real =
    let
      val k = hi - lo
    in
      if k <= 0 then (0.0, 0.0)
      else if k = 1 then (Array.sub (arr, lo), 0.0)
      else
        let
          fun loop (i, n, mean, m2) =
            if i >= hi then
              let val popVar = m2 / Real.fromInt n
              in (mean, Math.sqrt (Real.max (0.0, popVar))) end
            else
              let
                val x = Array.sub (arr, i)
                val n' = n + 1
                val delta = x - mean
                val mean' = mean + delta / Real.fromInt n'
                val delta2 = x - mean'
              in
                loop (i + 1, n', mean', m2 + delta * delta2)
              end
        in
          loop (lo, 0, 0.0, 0.0)
        end
    end

  fun sigmaClipSlice (arr : real array, count : int, sigma : real, maxIters : int) : {
    mean : real,
    median : real,
    stdDev : real,
    count : int
  } =
    if count <= 0 then
      {mean = 0.0, median = 0.0, stdDev = 0.0, count = 0}
    else
      let
        val () = ArraySort.sortSlice Real.compare (arr, 0, count)
        fun advLo (i, hi, thr) =
          if i >= hi then hi
          else if Array.sub (arr, i) < thr then advLo (i + 1, hi, thr)
          else i
        fun retHi (lo, j, thr) =
          if j <= lo then lo
          else if Array.sub (arr, j - 1) > thr then retHi (lo, j - 1, thr)
          else j
        fun iter (k, lo, hi) =
          if lo >= hi then
            {mean = 0.0, median = 0.0, stdDev = 0.0, count = 0}
          else
            let
              val med = sortedMedianSlice (arr, lo, hi)
              val (mn, sd) = sliceMoments (arr, lo, hi)
            in
              if k >= maxIters orelse sd <= 0.0 orelse hi - lo <= 2 then
                {mean = mn, median = med, stdDev = sd, count = hi - lo}
              else
                let
                  val loThr = med - sigma * sd
                  val hiThr = med + sigma * sd
                  val lo' = advLo (lo, hi, loThr)
                  val hi' = retHi (lo', hi, hiThr)
                in
                  if lo' = lo andalso hi' = hi then
                    {mean = mn, median = med, stdDev = sd, count = hi - lo}
                  else
                    iter (k + 1, lo', hi')
                end
            end
      in
        iter (0, 0, count)
      end

  fun medianOfArray (arr : real array, n : int) : real =
    if n <= 0 then 0.0
    else
      let
        val () = ArraySort.sortSlice Real.compare (arr, 0, n)
      in
        sortedMedianSlice (arr, 0, n)
      end

  (* ---- Catmull-Rom 1D & 2D Bicubic Interpolation ---- *)

  fun catmullRomWeights (t : real) : real * real * real * real =
    let
      val t2 = t * t
      val t3 = t2 * t
      val w0 = ~0.5 * t + t2 - 0.5 * t3
      val w1 = 1.0 - 2.5 * t2 + 1.5 * t3
      val w2 = 0.5 * t + 2.0 * t2 - 1.5 * t3
      val w3 = ~0.5 * t2 + 0.5 * t3
    in
      (w0, w1, w2, w3)
    end

  fun sampleLinearGhost (get : int -> real, n : int, idx : int) : real =
    if n <= 1 then get 0
    else if idx < 0 then
      2.0 * get 0 - get 1
    else if idx >= n then
      2.0 * get (n - 1) - get (n - 2)
    else
      get idx

  fun evalBicubic2d (nx : int, ny : int, getCell : int * int -> real, u : real, v : real) : real =
    if nx = 1 andalso ny = 1 then
      getCell (0, 0)
    else if nx = 1 then
      let
        val iy0 = Real.floor v
        val iy = Int.max (0, Int.min (ny - 2, iy0))
        val ty = v - Real.fromInt iy
        val (wy0, wy1, wy2, wy3) = catmullRomWeights ty
        fun getY j = sampleLinearGhost (fn k => getCell (0, k), ny, j)
      in
        wy0 * getY (iy - 1) + wy1 * getY iy + wy2 * getY (iy + 1) + wy3 * getY (iy + 2)
      end
    else if ny = 1 then
      let
        val ix0 = Real.floor u
        val ix = Int.max (0, Int.min (nx - 2, ix0))
        val tx = u - Real.fromInt ix
        val (wx0, wx1, wx2, wx3) = catmullRomWeights tx
        fun getX i = sampleLinearGhost (fn k => getCell (k, 0), nx, i)
      in
        wx0 * getX (ix - 1) + wx1 * getX ix + wx2 * getX (ix + 1) + wx3 * getX (ix + 2)
      end
    else
      let
        val ix0 = Real.floor u
        val iy0 = Real.floor v
        val ix = Int.max (0, Int.min (nx - 2, ix0))
        val iy = Int.max (0, Int.min (ny - 2, iy0))
        val tx = u - Real.fromInt ix
        val ty = v - Real.fromInt iy
        val (wx0, wx1, wx2, wx3) = catmullRomWeights tx
        val (wy0, wy1, wy2, wy3) = catmullRomWeights ty
        fun sampleXY (i, j) =
          let
            fun col i' =
              if j >= 0 andalso j < ny then getCell (i', j)
              else if j < 0 then 2.0 * getCell (i', 0) - getCell (i', 1)
              else 2.0 * getCell (i', ny - 1) - getCell (i', ny - 2)
          in
            sampleLinearGhost (col, nx, i)
          end
        fun rowSum j =
          wx0 * sampleXY (ix - 1, j)
          + wx1 * sampleXY (ix, j)
          + wx2 * sampleXY (ix + 1, j)
          + wx3 * sampleXY (ix + 2, j)
      in
        wy0 * rowSum (iy - 1)
        + wy1 * rowSum iy
        + wy2 * rowSum (iy + 1)
        + wy3 * rowSum (iy + 2)
      end

  (* ---- Background & Noise Estimation ---- *)

  fun estimateBackground (cfg : bg_config) {image, maskOpt} : background =
    let
      val ctx = "AstroPhot.estimateBackground"
      val (w, h, pix) = extract2d (ctx, image)
      val mOpt = extract2dMatch (ctx, "maskOpt", w, h, maskOpt)
      val bwRaw = #boxWidth cfg
      val bhRaw = #boxHeight cfg
      val fwRaw = #filterWidth cfg
      val fhRaw = #filterHeight cfg
      val sigClip = #sigmaClip cfg
      val maxIters = #maxIters cfg
      val () =
        if bwRaw < 1 orelse bhRaw < 1 then
          fail (AstroError.InvalidArgument, ctx, "boxWidth and boxHeight must be >= 1")
        else if fwRaw < 1 orelse fhRaw < 1 then
          fail (AstroError.InvalidArgument, ctx, "filterWidth and filterHeight must be >= 1")
        else if not (Real.isFinite sigClip) orelse sigClip <= 0.0 then
          fail (AstroError.InvalidArgument, ctx, "sigmaClip must be finite and positive")
        else if maxIters < 0 then
          fail (AstroError.InvalidArgument, ctx, "maxIters must be >= 0")
        else ()

      val bw = Int.min (bwRaw, w)
      val bh = Int.min (bhRaw, h)
      val nx = (w + bw - 1) div bw
      val ny = (h + bh - 1) div bh
      val nCells = nx * ny
      val fw = Int.min (fwRaw, 2 * nx + 1)
      val fh = Int.min (fhRaw, 2 * ny + 1)
      val cellBack = Array.array (nCells, 0.0)
      val cellRms = Array.array (nCells, 0.0)
      val cellValid = Array.array (nCells, false)
      val buf = Array.array (bw * bh, 0.0)
      val validBackList = Array.array (nCells, 0.0)
      val validRmsList = Array.array (nCells, 0.0)
      val nValidCells = ref 0

      fun processCell (bx, by) =
        let
          val xStart = bx * bw
          val xEnd = Int.min (w, xStart + bw)
          val yStart = by * bh
          val yEnd = Int.min (h, yStart + bh)
          val cnt = ref 0
          fun loopY y =
            if y >= yEnd then ()
            else
              let
                val rowOff = y * w
                fun loopX x =
                  if x >= xEnd then ()
                  else
                    let
                      val idx = rowOff + x
                      val v = Vector.sub (pix, idx)
                    in
                      if Real.isFinite v andalso not (isMaskPixel (mOpt, idx)) then
                        let val c = !cnt in Array.update (buf, c, v); cnt := c + 1 end
                      else ();
                      loopX (x + 1)
                    end
              in
                loopX xStart;
                loopY (y + 1)
              end
          val () = loopY yStart
          val c = !cnt
          val cellIdx = by * nx + bx
        in
          if c = 0 then ()
          else
            let
              val st = sigmaClipSlice (buf, c, sigClip, maxIters)
              val med = #median st
              val mn = #mean st
              val sd = #stdDev st
              (* SExtractor background mode estimator: 2.5*median - 1.5*mean when not overly skewed. *)
              val bgVal =
                if sd <= 0.0 then med
                else if Real.abs (mn - med) / sd <= 0.3 then
                  2.5 * med - 1.5 * mn
                else med
              val k = !nValidCells
            in
              Array.update (cellBack, cellIdx, bgVal);
              Array.update (cellRms, cellIdx, sd);
              Array.update (cellValid, cellIdx, true);
              Array.update (validBackList, k, bgVal);
              Array.update (validRmsList, k, sd);
              nValidCells := k + 1
            end
        end

      fun fillCells by =
        if by >= ny then ()
        else
          let
            fun loopX bx =
              if bx >= nx then ()
              else (processCell (bx, by); loopX (bx + 1))
          in
            loopX 0;
            fillCells (by + 1)
          end
      val () = fillCells 0
      val vc = !nValidCells
      val () =
        if vc = 0 then
          fail (AstroError.InvalidArgument, ctx, "image contains no finite unmasked pixels")
        else ()
      val globalBack = Stats.quantile Stats.R7 (Vector.tabulate (vc, fn i => Array.sub (validBackList, i)), 0.5)
      val globalRms = Stats.quantile Stats.R7 (Vector.tabulate (vc, fn i => Array.sub (validRmsList, i)), 0.5)

      (* Fill completely masked mesh cells from nearest valid cell (else globalBack/Rms). *)
      val () =
        if vc < nCells then
          let
            fun fillInvalid by =
              if by >= ny then ()
              else
                let
                  fun loopX bx =
                    if bx >= nx then ()
                    else
                      let
                        val cIdx = by * nx + bx
                      in
                        if Array.sub (cellValid, cIdx) then ()
                        else
                          let
                            val bestDist = ref 1000000000
                            val bestB = ref globalBack
                            val bestR = ref globalRms
                            fun scanY jy =
                              if jy >= ny then ()
                              else
                                let
                                  fun scanX jx =
                                    if jx >= nx then ()
                                    else
                                      let val jIdx = jy * nx + jx
                                      in
                                        if Array.sub (cellValid, jIdx) then
                                          let
                                            val d2 = (jx - bx) * (jx - bx) + (jy - by) * (jy - by)
                                          in
                                            if d2 < !bestDist then (
                                              bestDist := d2;
                                              bestB := Array.sub (cellBack, jIdx);
                                              bestR := Array.sub (cellRms, jIdx)
                                            ) else ()
                                          end
                                        else ();
                                        scanX (jx + 1)
                                      end
                                in
                                  scanX 0;
                                  scanY (jy + 1)
                                end
                          in
                            scanY 0;
                            Array.update (cellBack, cIdx, !bestB);
                            Array.update (cellRms, cIdx, !bestR)
                          end;
                        loopX (bx + 1)
                      end
                in
                  loopX 0;
                  fillInvalid (by + 1)
                end
          in
            fillInvalid 0
          end
        else ()

      (* 2D median filter over mesh grid. *)
      val hfw = fw div 2
      val hfh = fh div 2
      val filtBack = Array.array (nCells, 0.0)
      val filtRms = Array.array (nCells, 0.0)
      val medTmpCap = IntInf.toInt (IntInf.min (IntInf.fromInt nCells,
        IntInf.* (IntInf.fromInt fw, IntInf.fromInt fh)))
      val medTmpB = Array.array (medTmpCap, 0.0)
      val medTmpR = Array.array (medTmpCap, 0.0)

      fun filterMesh () =
        if fw = 1 andalso fh = 1 then (
          Array.copy {src = cellBack, dst = filtBack, di = 0};
          Array.copy {src = cellRms, dst = filtRms, di = 0}
        ) else
          let
            fun loopY by =
              if by >= ny then ()
              else
                let
                  fun loopX bx =
                    if bx >= nx then ()
                    else
                      let
                        val rx = Int.min (hfw, Int.min (bx, nx - 1 - bx))
                        val ry = Int.min (hfh, Int.min (by, ny - 1 - by))
                        val k = ref 0
                        fun ky dy =
                          if dy > ry then ()
                          else
                            let
                              val yy = by + dy
                              fun kx dx =
                                if dx > rx then ()
                                else
                                  let
                                    val xx = bx + dx
                                    val cIdx = yy * nx + xx
                                    val p = !k
                                  in
                                    Array.update (medTmpB, p, Array.sub (cellBack, cIdx));
                                    Array.update (medTmpR, p, Array.sub (cellRms, cIdx));
                                    k := p + 1;
                                    kx (dx + 1)
                                  end
                            in
                              kx (~rx);
                              ky (dy + 1)
                            end
                        val () = ky (~ry)
                        val cnt = !k
                        val outIdx = by * nx + bx
                      in
                        Array.update (filtBack, outIdx, medianOfArray (medTmpB, cnt));
                        Array.update (filtRms, outIdx, Real.max (0.0, medianOfArray (medTmpR, cnt)));
                        loopX (bx + 1)
                      end
                in
                  loopX 0;
                  loopY (by + 1)
                end
          in
            loopY 0
          end
      val () = filterMesh ()

      (* Bicubic Catmull-Rom interpolation across all image pixels. *)
      val bwR = Real.fromInt bw
      val bhR = Real.fromInt bh
      fun getB (i, j) = Array.sub (filtBack, j * nx + i)
      fun getR (i, j) = Array.sub (filtRms, j * nx + i)
      val outBack = Array.array (w * h, 0.0)
      val outRms = Array.array (w * h, 0.0)
      val us = Vector.tabulate (w, fn x => (Real.fromInt x + 0.5) / bwR - 0.5)
      fun interpY y =
        if y >= h then ()
        else
          let
            val v = (Real.fromInt y + 0.5) / bhR - 0.5
            val rowOff = y * w
            fun interpX x =
              if x >= w then ()
              else
                let
                  val u = Vector.sub (us, x)
                  val idx = rowOff + x
                in
                  Array.update (outBack, idx, evalBicubic2d (nx, ny, getB, u, v));
                  Array.update (outRms, idx, Real.max (0.0, evalBicubic2d (nx, ny, getR, u, v)));
                  interpX (x + 1)
                end
          in
            interpX 0;
            interpY (y + 1)
          end
      val () = interpY 0
    in
      {
        backMap = makeF64Image (w, h, Array.vector outBack),
        rmsMap = makeF64Image (w, h, Array.vector outRms),
        globalBack = globalBack,
        globalRms = globalRms
      }
    end

  fun subtractBackground (image : image2d, bg : background) : image2d =
    let
      val ctx = "AstroPhot.subtractBackground"
      val (w, h, pix) = extract2d (ctx, image)
      val (bw, bh, bpix) = extract2d (ctx, #backMap bg)
      val () =
        if w <> bw orelse h <> bh then
          fail (AstroError.InvalidArgument, ctx, "background backMap shape does not match image shape")
        else ()
      val diff = Vector.tabulate (w * h, fn i => Vector.sub (pix, i) - Vector.sub (bpix, i))
    in
      makeF64Image (w, h, diff)
    end

  (* ---- Second-Moment Shape Helper ---- *)

  fun computeMomentsFromPoints (pts : (int * int * real) list, peakX : real, peakY : real) =
    let
      fun sumFlux ([], acc) = acc
        | sumFlux ((_, _, v) :: rest, acc) = sumFlux (rest, acc + v)
      fun posSum ([], accW, accX, accY) = (accW, accX, accY)
        | posSum ((px, py, v) :: rest, accW, accX, accY) =
            let val wv = if v > 0.0 then v else 0.0
            in posSum (rest, accW + wv, accX + wv * Real.fromInt px, accY + wv * Real.fromInt py) end
      val totalFlux = sumFlux (pts, 0.0)
      val (wSum, xSum, ySum) = posSum (pts, 0.0, 0.0, 0.0)
      val (cx, cy, useGeom) =
        if wSum > 0.0 then
          (xSum / wSum, ySum / wSum, false)
        else
          let
            val n = List.length pts
            val (gx, gy) = List.foldl (fn ((px, py, _), (ax, ay)) =>
              (ax + Real.fromInt px, ay + Real.fromInt py)) (0.0, 0.0) pts
          in
            if n > 0 then (gx / Real.fromInt n, gy / Real.fromInt n, true)
            else (peakX, peakY, true)
          end
      fun accumCov ([], ax2, ay2, axy, aw) = (ax2, ay2, axy, aw)
        | accumCov ((px, py, v) :: rest, ax2, ay2, axy, aw) =
            let
              val wv = if useGeom then 1.0 else if v > 0.0 then v else 0.0
              val dx = Real.fromInt px - cx
              val dy = Real.fromInt py - cy
            in
              accumCov (rest, ax2 + wv * dx * dx, ay2 + wv * dy * dy, axy + wv * dx * dy, aw + wv)
            end
      val (sx2, sy2, sxy, normW) = accumCov (pts, 0.0, 0.0, 0.0, 0.0)
      val invW = if normW > 0.0 then 1.0 / normW else 1.0
      val x2Raw = sx2 * invW
      val y2Raw = sy2 * invW
      val xyRaw = sxy * invW
      val minVar = 1.0 / 12.0
      val (x2, y2, xy) =
        if x2Raw * y2Raw - xyRaw * xyRaw <= 0.0 orelse x2Raw < minVar orelse y2Raw < minVar then
          (Real.max (x2Raw, minVar), Real.max (y2Raw, minVar), xyRaw)
        else
          (x2Raw, y2Raw, xyRaw)
      val avg = 0.5 * (x2 + y2)
      val diff = 0.5 * (x2 - y2)
      val rad = Math.sqrt (diff * diff + xy * xy)
      val a2 = Real.max (minVar, avg + rad)
      val b2 = Real.max (minVar, avg - rad)
      val semiMajor = Math.sqrt a2
      val semiMinor = Math.sqrt b2
      val thetaRad =
        if Real.abs xy <= 1.0e~15 andalso Real.abs diff <= 1.0e~15 then 0.0
        else 0.5 * Math.atan2 (2.0 * xy, x2 - y2)
      val fwhm = sigmaToFwhm * Math.sqrt (0.5 * (a2 + b2))
      val ct = Math.cos thetaRad
      val st = Math.sin thetaRad
      fun accumKron ([], ak) = ak
        | accumKron ((px, py, v) :: rest, ak) =
            let
              val wv = if useGeom then 1.0 else if v > 0.0 then v else 0.0
              val dx = Real.fromInt px - cx
              val dy = Real.fromInt py - cy
              val u = (dx * ct + dy * st) / semiMajor
              val vv = (~dx * st + dy * ct) / semiMinor
              val rEll = Math.sqrt (u * u + vv * vv)
            in
              accumKron (rest, ak + wv * rEll)
            end
      val kronRadius = accumKron (pts, 0.0) * invW
    in
      {
        x = cx,
        y = cy,
        flux = totalFlux,
        fwhm = fwhm,
        semiMajor = semiMajor,
        semiMinor = semiMinor,
        thetaRad = thetaRad,
        kronRadius = kronRadius
      }
    end

  (* ---- DAOStarFinder ---- *)

  fun daoStarFind (cfg : dao_config) {image, maskOpt} : source vector =
    let
      val ctx = "AstroPhot.daoStarFind"
      val () = AstroLimits.validate (#limits cfg)
      val (w, h, pix) = extract2d (ctx, image)
      val mOpt = extract2dMatch (ctx, "maskOpt", w, h, maskOpt)
      val fwhm = #fwhm cfg
      val thr = #threshold cfg
      val sharpLo = #sharpLo cfg
      val sharpHi = #sharpHi cfg
      val roundLo = #roundLo cfg
      val roundHi = #roundHi cfg
      val () = (
        checkFinite (ctx, "fwhm", fwhm);
        checkFinite (ctx, "threshold", thr);
        checkFinite (ctx, "sharpLo", sharpLo);
        checkFinite (ctx, "sharpHi", sharpHi);
        checkFinite (ctx, "roundLo", roundLo);
        checkFinite (ctx, "roundHi", roundHi);
        if fwhm <= 0.0 then
          fail (AstroError.InvalidArgument, ctx, "fwhm must be > 0")
        else if sharpLo > sharpHi then
          fail (AstroError.InvalidArgument, ctx, "sharpLo must be <= sharpHi")
        else if roundLo > roundHi then
          fail (AstroError.InvalidArgument, ctx, "roundLo must be <= roundHi")
        else ()
      )

      val sigma = fwhm * fwhmToSigma
      val radius = Real.max (2.0, 1.5 * sigma)
      val maxDimR = Real.fromInt (Int.max (w, h))
      val () =
        if radius > Real.max (1024.0, maxDimR) then
          fail (AstroError.LimitExceeded, ctx, "fwhm kernel radius exceeds image/limit bounds")
        else ()
      val nhalf = Real.floor (radius + 0.5)
      val ksize = 2 * nhalf + 1
      val () =
        if IntInf.* (IntInf.fromInt ksize, IntInf.fromInt ksize) > #maxElements (#limits cfg) then
          fail (AstroError.LimitExceeded, ctx, "fwhm kernel size exceeds limits.maxElements")
        else ()

      (* Build circularly masked 2D Gaussian values g(dx, dy). *)
      val r2Max = radius * radius
      val kMask = Array.array (ksize * ksize, false)
      val kGauss = Array.array (ksize * ksize, 0.0)
      val kFullN = ref 0
      val kFullSumG = ref 0.0
      val kFullSumG2 = ref 0.0
      fun initKernel dy =
        if dy > nhalf then ()
        else
          let
            fun initX dx =
              if dx > nhalf then ()
              else
                let
                  val d2 = Real.fromInt (dx * dx + dy * dy)
                  val idx = (dy + nhalf) * ksize + (dx + nhalf)
                in
                  if d2 <= r2Max then
                    let
                      val g = Math.exp (~0.5 * d2 / (sigma * sigma))
                    in
                      Array.update (kMask, idx, true);
                      Array.update (kGauss, idx, g);
                      kFullN := !kFullN + 1;
                      kFullSumG := !kFullSumG + g;
                      kFullSumG2 := !kFullSumG2 + g * g
                    end
                  else ();
                  initX (dx + 1)
                end
          in
            initX (~nhalf);
            initKernel (dy + 1)
          end
      val () = initKernel (~nhalf)

      val fullN = !kFullN
      val fullMeanG = !kFullSumG / Real.fromInt fullN
      val fullDenom = !kFullSumG2 - (!kFullSumG * !kFullSumG) / Real.fromInt fullN
      val fullKernel = Array.tabulate (ksize * ksize, fn i =>
        if Array.sub (kMask, i) andalso fullDenom > 0.0 then
          (Array.sub (kGauss, i) - fullMeanG) / fullDenom
        else 0.0)

      (* Build 1D Gaussian kernel for Stetson roundness2. *)
      val g1 = Vector.tabulate (ksize, fn i =>
        let val d = Real.fromInt (i - nhalf)
        in Math.exp (~0.5 * d * d / (sigma * sigma)) end)
      val sumG1 = Vector.foldl (op +) 0.0 g1
      val sumG1Sq = Vector.foldl (fn (v, a) => a + v * v) 0.0 g1
      val meanG1 = sumG1 / Real.fromInt ksize
      val denom1 = sumG1Sq - (sumG1 * sumG1) / Real.fromInt ksize
      val k1 = Vector.tabulate (ksize, fn i =>
        if denom1 > 0.0 then (Vector.sub (g1, i) - meanG1) / denom1 else 0.0)

      (* Convolve image with matched zero-sum Gaussian filter. *)
      val conv = Array.array (w * h, nanReal)
      val convEdge = Array.array (w * h, false)
      val convMasked = Array.array (w * h, false)
      val hasAnyMask = isSome mOpt

      fun convolvePixel (x, y) =
        let
          val centerIdx = y * w + x
          val centerV = Vector.sub (pix, centerIdx)
        in
          if not (Real.isFinite centerV) orelse isMaskPixel (mOpt, centerIdx) then ()
          else
            let
              val interior = x >= nhalf andalso x < w - nhalf andalso y >= nhalf andalso y < h - nhalf
            in
              if #excludeBorder cfg andalso not interior then ()
              else if interior andalso not hasAnyMask then
                (* Fast interior path: assume finite check or verify fast. *)
                let
                  val acc = ref 0.0
                  val bad = ref false
                  fun ky dy =
                    if dy > nhalf then ()
                    else
                      let
                        val rowOff = (y + dy) * w + x
                        val kRow = (dy + nhalf) * ksize + nhalf
                        fun kx dx =
                          if dx > nhalf then ()
                          else
                            let
                              val ki = kRow + dx
                            in
                              if Array.sub (kMask, ki) then
                                let val v = Vector.sub (pix, rowOff + dx)
                                in
                                  if Real.isFinite v then
                                    acc := !acc + Array.sub (fullKernel, ki) * v
                                  else bad := true
                                end
                              else ();
                              kx (dx + 1)
                            end
                      in
                        kx (~nhalf);
                        if not (!bad) then ky (dy + 1) else ()
                      end
                in
                  ky (~nhalf);
                  if not (!bad) then
                    Array.update (conv, centerIdx, !acc)
                  else
                    convolveMaskedOrEdge (x, y, centerIdx)
                end
              else
                convolveMaskedOrEdge (x, y, centerIdx)
            end
        end

      and convolveMaskedOrEdge (x, y, centerIdx) =
        let
          val nValid = ref 0
          val sumG = ref 0.0
          val sumG2 = ref 0.0
          val sumGI = ref 0.0
          val sumI = ref 0.0
          val sawEdge = ref false
          val sawMask = ref false
          fun ky dy =
            if dy > nhalf then ()
            else
              let
                val yy = y + dy
                fun kx dx =
                  if dx > nhalf then ()
                  else
                    let
                      val xx = x + dx
                      val ki = (dy + nhalf) * ksize + (dx + nhalf)
                    in
                      if Array.sub (kMask, ki) then
                        if xx < 0 orelse xx >= w orelse yy < 0 orelse yy >= h then
                          sawEdge := true
                        else
                          let
                            val pidx = yy * w + xx
                            val v = Vector.sub (pix, pidx)
                          in
                            if not (Real.isFinite v) orelse isMaskPixel (mOpt, pidx) then
                              sawMask := true
                            else
                              let val g = Array.sub (kGauss, ki)
                              in
                                nValid := !nValid + 1;
                                sumG := !sumG + g;
                                sumG2 := !sumG2 + g * g;
                                sumGI := !sumGI + g * v;
                                sumI := !sumI + v
                              end
                          end
                      else ();
                      kx (dx + 1)
                    end
              in
                kx (~nhalf);
                ky (dy + 1)
              end
          val () = ky (~nhalf)
          val nv = !nValid
        in
          if nv >= 3 then
            let
              val sg = !sumG
              val denom = !sumG2 - (sg * sg) / Real.fromInt nv
            in
              if denom > 1.0e~12 then (
                Array.update (conv, centerIdx, (!sumGI - (sg / Real.fromInt nv) * !sumI) / denom);
                Array.update (convEdge, centerIdx, !sawEdge);
                Array.update (convMasked, centerIdx, !sawMask)
              ) else ()
            end
          else ()
        end

      fun runConv y =
        if y >= h then ()
        else
          let
            fun runX x =
              if x >= w then ()
              else (convolvePixel (x, y); runX (x + 1))
          in
            runX 0;
            runConv (y + 1)
          end
      val () = runConv 0

      (* Detect local maxima in 3x3 neighborhood on conv > threshold. *)
      fun isLocalPeak (x, y, cVal) =
        let
          fun checkY dy =
            if dy > 1 then true
            else
              let
                val yy = y + dy
                fun checkX dx =
                  if dx > 1 then true
                  else if dx = 0 andalso dy = 0 then checkX (dx + 1)
                  else
                    let val xx = x + dx
                    in
                      if xx < 0 orelse xx >= w orelse yy < 0 orelse yy >= h then
                        checkX (dx + 1)
                      else
                        let val nb = Array.sub (conv, yy * w + xx)
                        in
                          if Real.isFinite nb then
                            if dy < 0 orelse (dy = 0 andalso dx < 0) then
                              if nb >= cVal then false else checkX (dx + 1)
                            else
                              if nb > cVal then false else checkX (dx + 1)
                          else checkX (dx + 1)
                        end
                    end
              in
                checkX (~1) andalso checkY (dy + 1)
              end
        in
          checkY (~1)
        end

      fun subpixelOffset (cm1 : real, c0 : real, cp1 : real) : real =
        if Real.isFinite cm1 andalso Real.isFinite c0 andalso Real.isFinite cp1 then
          let
            val off =
              if cm1 > 0.0 andalso c0 > 0.0 andalso cp1 > 0.0 then
                let
                  val ym1 = Math.ln cm1
                  val y0 = Math.ln c0
                  val yp1 = Math.ln cp1
                  val d = ym1 - 2.0 * y0 + yp1
                in
                  if d < ~1.0e~12 then 0.5 * (ym1 - yp1) / d else 0.0
                end
              else
                let val d = cm1 - 2.0 * c0 + cp1
                in if d < ~1.0e~12 then 0.5 * (cm1 - cp1) / d else 0.0 end
          in
            Real.max (~0.5, Real.min (0.5, off))
          end
        else 0.0

      val maxSrc = #maxSources (#limits cfg)
      val cands : source list ref = ref []
      val nCands = ref 0

      fun evaluateCandidate (x, y, cVal) =
        let
          val cIdx = y * w + x
          val i0 = Vector.sub (pix, cIdx)
          (* Sharpness = (I(0,0) - mean_surrounding) / C(0,0) *)
          val sumSurr = ref 0.0
          val cntSurr = ref 0
          val pts : (int * int * real) list ref = ref []
          val peakVal = ref i0
          fun scanY dy =
            if dy > nhalf then ()
            else
              let
                val yy = y + dy
                fun scanX dx =
                  if dx > nhalf then ()
                  else
                    let
                      val xx = x + dx
                      val ki = (dy + nhalf) * ksize + (dx + nhalf)
                    in
                      if Array.sub (kMask, ki)
                         andalso xx >= 0 andalso xx < w
                         andalso yy >= 0 andalso yy < h
                      then
                        let
                          val pidx = yy * w + xx
                          val v = Vector.sub (pix, pidx)
                        in
                          if Real.isFinite v andalso not (isMaskPixel (mOpt, pidx)) then (
                            pts := (xx, yy, v) :: !pts;
                            if v > !peakVal then peakVal := v else ();
                            if dx <> 0 orelse dy <> 0 then (
                              sumSurr := !sumSurr + v;
                              cntSurr := !cntSurr + 1
                            ) else ()
                          ) else ()
                        end
                      else ();
                      scanX (dx + 1)
                    end
              in
                scanX (~nhalf);
                scanY (dy + 1)
              end
          val () = scanY (~nhalf)
        in
          if !cntSurr < 2 orelse Real.abs cVal <= 1.0e~15 then ()
          else
            let
              val meanSurr = !sumSurr / Real.fromInt (!cntSurr)
              val sharp = (i0 - meanSurr) / cVal
            in
              if sharp < sharpLo orelse sharp > sharpHi then ()
              else
                (* 1D marginal sums for roundness. *)
                let
                  val mx = Array.array (ksize, 0.0)
                  val my = Array.array (ksize, 0.0)
                  val mxC = Array.array (ksize, 0)
                  val myC = Array.array (ksize, 0)
                  fun margY dy =
                    if dy > nhalf then ()
                    else
                      let
                        val yy = y + dy
                        fun margX dx =
                          if dx > nhalf then ()
                          else
                            let val xx = x + dx
                            in
                              if xx >= 0 andalso xx < w andalso yy >= 0 andalso yy < h then
                                let
                                  val pidx = yy * w + xx
                                  val v = Vector.sub (pix, pidx)
                                in
                                  if Real.isFinite v andalso not (isMaskPixel (mOpt, pidx)) then
                                    let
                                      val ix = dx + nhalf
                                      val iy = dy + nhalf
                                    in
                                      Array.update (mx, ix, Array.sub (mx, ix) + v);
                                      Array.update (my, iy, Array.sub (my, iy) + v);
                                      Array.update (mxC, ix, Array.sub (mxC, ix) + 1);
                                      Array.update (myC, iy, Array.sub (myC, iy) + 1)
                                    end
                                  else ()
                                end
                              else ();
                              margX (dx + 1)
                            end
                      in
                        margX (~nhalf);
                        margY (dy + 1)
                      end
                  val () = margY (~nhalf)
                  fun dot1D (mArr, cArr) =
                    let
                      fun loop (i, acc, ok) =
                        if i >= ksize then if ok then acc else 0.0
                        else
                          let
                            val cnt = Array.sub (cArr, i)
                            val mv = if cnt > 0 then Array.sub (mArr, i) / Real.fromInt cnt else 0.0
                          in
                            loop (i + 1, acc + Vector.sub (k1, i) * mv, ok orelse cnt > 0)
                          end
                    in
                      loop (0, 0.0, false)
                    end
                  val hx = dot1D (mx, mxC)
                  val hy = dot1D (my, myC)
                in
                  if hx <= 0.0 orelse hy <= 0.0 orelse hx + hy <= 1.0e~15 then ()
                  else
                    let
                      val rnd = 2.0 * (hx - hy) / (hx + hy)
                    in
                      if rnd < roundLo orelse rnd > roundHi then ()
                      else
                        let
                          val cm1x = if x > 0 then Array.sub (conv, y * w + x - 1) else nanReal
                          val cp1x = if x + 1 < w then Array.sub (conv, y * w + x + 1) else nanReal
                          val cm1y = if y > 0 then Array.sub (conv, (y - 1) * w + x) else nanReal
                          val cp1y = if y + 1 < h then Array.sub (conv, (y + 1) * w + x) else nanReal
                          val dxSub = subpixelOffset (cm1x, cVal, cp1x)
                          val dySub = subpixelOffset (cm1y, cVal, cp1y)
                          val cx = Real.fromInt x + dxSub
                          val cy = Real.fromInt y + dySub
                          val mom = computeMomentsFromPoints (!pts, cx, cy)
                          val flg =
                            Word32.orb (
                              if Array.sub (convEdge, cIdx) then flagEdge else flagNone,
                              if Array.sub (convMasked, cIdx) then flagMasked else flagNone)
                          val cnt = !nCands + 1
                        in
                          if cnt > maxSrc then
                            fail (AstroError.LimitExceeded, ctx, "detected sources exceed limits.maxSources")
                          else ();
                          nCands := cnt;
                          cands := {
                            id = 0,
                            x = cx,
                            y = cy,
                            flux = #flux mom,
                            peak = !peakVal,
                            fwhm = #fwhm mom,
                            semiMajor = #semiMajor mom,
                            semiMinor = #semiMinor mom,
                            thetaRad = #thetaRad mom,
                            kronRadius = #kronRadius mom,
                            sharpness = sharp,
                            roundness = rnd,
                            npix = List.length (!pts),
                            flags = flg
                          } :: !cands
                        end
                    end
                end
            end
        end

      fun scanPeaks y =
        if y >= h then ()
        else
          let
            fun scanX x =
              if x >= w then ()
              else
                let val cVal = Array.sub (conv, y * w + x)
                in
                  if Real.isFinite cVal andalso cVal > thr andalso isLocalPeak (x, y, cVal) then
                    evaluateCandidate (x, y, cVal)
                  else ();
                  scanX (x + 1)
                end
          in
            scanX 0;
            scanPeaks (y + 1)
          end
      val () = scanPeaks 0

      val arr = Array.fromList (List.rev (!cands))
      val () = ArraySort.sort (fn (a : source, b : source) => Real.compare (#flux b, #flux a)) arr
    in
      Vector.tabulate (Array.length arr, fn i =>
        let val s = Array.sub (arr, i)
        in {
          id = i + 1,
          x = #x s,
          y = #y s,
          flux = #flux s,
          peak = #peak s,
          fwhm = #fwhm s,
          semiMajor = #semiMajor s,
          semiMinor = #semiMinor s,
          thetaRad = #thetaRad s,
          kronRadius = #kronRadius s,
          sharpness = #sharpness s,
          roundness = #roundness s,
          npix = #npix s,
          flags = #flags s
        } end)
    end

  (* ---- SExtractor Connected-Components & Saddle Deblending ---- *)

  fun detectSources (cfg : seg_config) {image, rmsOpt, maskOpt} : {sources : source vector, segMap : seg_map} =
    let
      val ctx = "AstroPhot.detectSources"
      val () = AstroLimits.validate (#limits cfg)
      val (w, h, pix) = extract2d (ctx, image)
      val rOpt = extract2dMatch (ctx, "rmsOpt", w, h, rmsOpt)
      val mOpt = extract2dMatch (ctx, "maskOpt", w, h, maskOpt)
      val thr = #threshold cfg
      val minArea = #minArea cfg
      val conn = #connectivity cfg
      val debLevels = #deblendLevels cfg
      val debContrast = #deblendContrast cfg
      val maxSrc = #maxSources (#limits cfg)
      val () = (
        checkFinite (ctx, "threshold", thr);
        checkFinite (ctx, "deblendContrast", debContrast);
        if minArea < 1 then
          fail (AstroError.InvalidArgument, ctx, "minArea must be >= 1")
        else if conn <> 4 andalso conn <> 8 then
          fail (AstroError.InvalidArgument, ctx, "connectivity must be 4 or 8")
        else if debLevels < 0 then
          fail (AstroError.InvalidArgument, ctx, "deblendLevels must be >= 0")
        else if debContrast < 0.0 orelse debContrast > 1.0 then
          fail (AstroError.InvalidArgument, ctx, "deblendContrast must be in [0.0, 1.0]")
        else ()
      )

      val nPix = w * h
      val active = Array.array (nPix, false)
      fun markActive idx =
        if idx >= nPix then ()
        else
          let
            val v = Vector.sub (pix, idx)
          in
            if Real.isFinite v andalso not (isMaskPixel (mOpt, idx)) then
              let
                val ok =
                  case rOpt of
                    NONE => v > thr
                  | SOME rv =>
                      let val r = Vector.sub (rv, idx)
                      in Real.isFinite r andalso v > thr * Real.max (0.0, r) end
              in
                if ok then Array.update (active, idx, true) else ()
              end
            else ();
            markActive (idx + 1)
          end
      val () = markActive 0

      (* Connected components via BFS on active pixels. *)
      val visited = Array.array (nPix, false)
      val queue = Array.array (nPix, 0)
      val offsets =
        if conn = 4 then [(~1, 0), (1, 0), (0, ~1), (0, 1)]
        else [(~1, ~1), (0, ~1), (1, ~1), (~1, 0), (1, 0), (~1, 1), (0, 1), (1, 1)]

      fun extractComponents () =
        let
          val comps : int list list ref = ref []
          fun bfs seed =
            let
              val head = ref 0
              val tail = ref 1
              val () = Array.update (queue, 0, seed)
              val () = Array.update (visited, seed, true)
              val members : int list ref = ref []
              fun popLoop () =
                if !head >= !tail then ()
                else
                  let
                    val p = Array.sub (queue, !head)
                    val () = head := !head + 1
                    val () = members := p :: !members
                    val px = p mod w
                    val py = p div w
                    fun pushNb [] = ()
                      | pushNb ((dx, dy) :: rest) =
                          let
                            val nx = px + dx
                            val ny = py + dy
                          in
                            if nx >= 0 andalso nx < w andalso ny >= 0 andalso ny < h then
                              let val np = ny * w + nx
                              in
                                if Array.sub (active, np) andalso not (Array.sub (visited, np)) then (
                                  Array.update (visited, np, true);
                                  Array.update (queue, !tail, np);
                                  tail := !tail + 1
                                ) else ()
                              end
                            else ();
                            pushNb rest
                          end
                  in
                    pushNb offsets;
                    popLoop ()
                  end
            in
              popLoop ();
              !members
            end
          fun scan p =
            if p >= nPix then ()
            else (
              if Array.sub (active, p) andalso not (Array.sub (visited, p)) then
                let val c = bfs p
                in
                  if List.length c >= minArea then comps := c :: !comps else ()
                end
              else ();
              scan (p + 1)
            )
        in
          scan 0;
          List.rev (!comps)
        end

      val rawComps = extractComponents ()

      (* Multi-threshold saddle deblending on a single component pixel list. *)
      val compMark = Array.array (nPix, 0)
      val compQueue = Array.array (nPix, 0)
      val nextStamp = ref 1

      fun deblendComponent (comp : int list) : (int list * bool) list =
        if debLevels <= 0 orelse List.length comp < 2 * minArea then
          [(comp, false)]
        else
          let
            fun stats ([], mn, mx, flx) = (mn, mx, flx)
              | stats (p :: rest, mn, mx, flx) =
                  let val v = Vector.sub (pix, p)
                  in stats (rest, Real.min (mn, v), Real.max (mx, v), flx + Real.max (0.0, v)) end
            val v0 = Vector.sub (pix, hd comp)
            val (minV, maxV, totalFlux) = stats (comp, v0, v0, 0.0)
          in
            if maxV <= minV orelse totalFlux <= 0.0 then
              [(comp, false)]
            else
              let
                val levels = Vector.tabulate (debLevels, fn k =>
                  let val frac = Real.fromInt (k + 1) / Real.fromInt (debLevels + 1)
                  in
                    if minV > 0.0 andalso maxV > minV then
                      minV * Math.pow (maxV / minV, frac)
                    else
                      minV + frac * (maxV - minV)
                  end)

                fun ccAbove (subPix : int list, lvl : real) : int list list =
                  let
                    val stamp = !nextStamp
                    val () = nextStamp := stamp + 1
                    fun mark [] = ()
                      | mark (p :: rest) = (
                          if Vector.sub (pix, p) >= lvl then Array.update (compMark, p, stamp) else ();
                          mark rest
                        )
                    val () = mark subPix
                    val subComps : int list list ref = ref []
                    fun bfs p =
                      let
                        val head = ref 0
                        val tail = ref 1
                        val () = Array.update (compQueue, 0, p)
                        val () = Array.update (compMark, p, 0)
                        val pts : int list ref = ref []
                        fun loop () =
                          if !head >= !tail then ()
                          else
                            let
                              val cur = Array.sub (compQueue, !head)
                              val () = head := !head + 1
                              val () = pts := cur :: !pts
                              val cx = cur mod w
                              val cy = cur div w
                              fun push [] = ()
                                | push ((dx, dy) :: rest) =
                                    let
                                      val nx = cx + dx
                                      val ny = cy + dy
                                    in
                                      if nx >= 0 andalso nx < w andalso ny >= 0 andalso ny < h then
                                        let val np = ny * w + nx
                                        in
                                          if Array.sub (compMark, np) = stamp then (
                                            Array.update (compMark, np, 0);
                                            Array.update (compQueue, !tail, np);
                                            tail := !tail + 1
                                          ) else ()
                                        end
                                      else ();
                                      push rest
                                    end
                            in
                              push offsets;
                              loop ()
                            end
                      in
                        loop ();
                        !pts
                      end
                    fun scan [] = ()
                      | scan (p :: rest) = (
                          if Array.sub (compMark, p) = stamp then
                            subComps := bfs p :: !subComps
                          else ();
                          scan rest
                        )
                  in
                    scan subPix;
                    !subComps
                  end

                fun splitTree (nodePix : int list, lvlIdx : int) : int list list =
                  if lvlIdx >= debLevels orelse List.length nodePix < 2 * minArea then
                    [nodePix]
                  else
                    let
                      val lvl = Vector.sub (levels, lvlIdx)
                      val children = ccAbove (nodePix, lvl)
                      fun fluxOf pts =
                        List.foldl (fn (p, a) => a + Real.max (0.0, Vector.sub (pix, p))) 0.0 pts
                      val qualifying = List.filter (fn c =>
                        List.length c >= minArea andalso fluxOf c >= debContrast * totalFlux) children
                    in
                      case qualifying of
                        [] => [nodePix]
                      | [only] => splitTree (only, lvlIdx + 1)
                      | _ => List.concat (List.map (fn c => splitTree (c, lvlIdx + 1)) qualifying)
                    end

                val leaves = splitTree (comp, 0)
              in
                case leaves of
                  [] => [(comp, false)]
                | [_] => [(comp, false)]
                | _ =>
                    let
                      (* Compute leaf peak position and flux to assign saddle/skirt pixels cleanly. *)
                      val leafStats = Vector.fromList (List.map (fn pts =>
                        let
                          fun best ([], bx, by, bf, flx) = (bx, by, bf, flx)
                            | best (p :: rest, bx, by, bf, flx) =
                                let
                                  val v = Vector.sub (pix, p)
                                  val px = Real.fromInt (p mod w)
                                  val py = Real.fromInt (p div w)
                                in
                                  if v > bf then best (rest, px, py, v, flx + Real.max (0.0, v))
                                  else best (rest, bx, by, bf, flx + Real.max (0.0, v))
                                end
                          val p0 = hd pts
                        in
                          best (pts, Real.fromInt (p0 mod w), Real.fromInt (p0 div w), Vector.sub (pix, p0), 0.0)
                        end) leaves)
                      val nLeaves = Vector.length leafStats
                      val leafBuckets = Array.tabulate (nLeaves, fn _ => [])
                      val stamp = !nextStamp
                      val () = nextStamp := stamp + nLeaves
                      fun markLeaf (li, []) = ()
                        | markLeaf (li, p :: rest) = (
                            Array.update (compMark, p, stamp + li);
                            Array.update (leafBuckets, li, p :: Array.sub (leafBuckets, li));
                            markLeaf (li, rest)
                          )
                      fun markAllLeaves (li, []) = ()
                        | markAllLeaves (li, l :: rest) = (
                            markLeaf (li, l);
                            markAllLeaves (li + 1, rest)
                          )
                      val () = markAllLeaves (0, leaves)
                      fun assignRest [] = ()
                        | assignRest (p :: rest) =
                            let
                              val m = Array.sub (compMark, p)
                            in
                              if m >= stamp andalso m < stamp + nLeaves then ()
                              else
                                let
                                  val px = Real.fromInt (p mod w)
                                  val py = Real.fromInt (p div w)
                                  fun findBest (li, bestIdx, bestScore) =
                                    if li >= nLeaves then bestIdx
                                    else
                                      let
                                        val (lx, ly, _, lflx) = Vector.sub (leafStats, li)
                                        val d2 = (px - lx) * (px - lx) + (py - ly) * (py - ly)
                                        val score = lflx / (d2 + 0.5)
                                      in
                                        if score > bestScore then findBest (li + 1, li, score)
                                        else findBest (li + 1, bestIdx, bestScore)
                                      end
                                  val target = findBest (0, 0, ~1.0)
                                in
                                  Array.update (leafBuckets, target, p :: Array.sub (leafBuckets, target))
                                end;
                              assignRest rest
                            end
                      val () = assignRest comp
                    in
                      List.tabulate (nLeaves, fn li => (Array.sub (leafBuckets, li), true))
                    end
              end
          end

      val finalComps : (int list * bool) list =
        List.concat (List.map deblendComponent rawComps)
      val nFinal = List.length finalComps
      val () =
        if nFinal > maxSrc then
          fail (AstroError.LimitExceeded, ctx, "detected sources exceed limits.maxSources")
        else ()

      val segs = Array.array (nPix, 0)
      fun writeSegs (_, []) = ()
        | writeSegs (id, (pts, _) :: rest) = (
            List.app (fn p => Array.update (segs, p, id)) pts;
            writeSegs (id + 1, rest)
          )
      val () = writeSegs (1, finalComps)

      fun buildSource (id : int, (pts : int list, isBlended : bool)) : source =
        let
          val ptsList = List.map (fn p =>
            (p mod w, p div w, Vector.sub (pix, p))) pts
          val (peakVal, touchEdge, touchMask, hasOtherSeg) =
            List.foldl (fn ((px, py, v), (pk, ed, mk, nb)) =>
              let
                val pk' = Real.max (pk, v)
                val ed' = ed orelse px = 0 orelse px = w - 1 orelse py = 0 orelse py = h - 1
                fun checkNb ([], mkAcc, nbAcc) = (mkAcc, nbAcc)
                  | checkNb ((dx, dy) :: rest, mkAcc, nbAcc) =
                      let
                        val nx = px + dx
                        val ny = py + dy
                      in
                        if nx >= 0 andalso nx < w andalso ny >= 0 andalso ny < h then
                          let
                            val np = ny * w + nx
                            val isM = mkAcc orelse not (Real.isFinite (Vector.sub (pix, np)))
                                      orelse isMaskPixel (mOpt, np)
                            val sid = Array.sub (segs, np)
                            val isNb = nbAcc orelse (sid > 0 andalso sid <> id)
                          in
                            checkNb (rest, isM, isNb)
                          end
                        else checkNb (rest, mkAcc, nbAcc)
                      end
                val (mk', nb') = checkNb (offsets, mk, nb)
              in
                (pk', ed', mk', nb')
              end) (Real.negInf, false, false, false) ptsList
          val mom = computeMomentsFromPoints (ptsList, Real.fromInt (#1 (hd ptsList)), Real.fromInt (#2 (hd ptsList)))
          val roundness =
            if #semiMajor mom > 0.0 then 1.0 - #semiMinor mom / #semiMajor mom else 0.0
          val flg =
            Word32.orb (if hasOtherSeg then flagNeighbors else flagNone,
            Word32.orb (if isBlended then flagBlended else flagNone,
            Word32.orb (if touchMask then flagMasked else flagNone,
                        if touchEdge then flagEdge else flagNone)))
        in
          {
            id = id,
            x = #x mom,
            y = #y mom,
            flux = #flux mom,
            peak = peakVal,
            fwhm = #fwhm mom,
            semiMajor = #semiMajor mom,
            semiMinor = #semiMinor mom,
            thetaRad = #thetaRad mom,
            kronRadius = #kronRadius mom,
            sharpness = 0.0,
            roundness = roundness,
            npix = List.length pts,
            flags = flg
          }
        end

      fun mapWithId (_, []) = []
        | mapWithId (id, c :: rest) = buildSource (id, c) :: mapWithId (id + 1, rest)
      val srcVec = Vector.fromList (mapWithId (1, finalComps))
    in
      {
        sources = srcVec,
        segMap = makeI32Image (w, h, segs)
      }
    end

  (* ---- Exact Analytical & Subpixel Aperture Photometry ---- *)

  (* Exact Green's-theorem signed intersection area of triangle O-A-B with unit disk u^2 + v^2 <= 1. *)
  fun signedTriangleUnitCircleArea ((ax, ay) : real * real, (bx, by) : real * real) : real =
    let
      val cross = ax * by - ay * bx
    in
      if Real.== (cross, 0.0) then 0.0
      else
        let
          val dx = bx - ax
          val dy = by - ay
          val d2 = dx * dx + dy * dy
          val ad = ax * dx + ay * dy
          val a2 = ax * ax + ay * ay
          val disc = ad * ad - d2 * (a2 - 1.0)
          fun segContrib ((px, py), (qx, qy)) =
            let
              val mx = 0.5 * (px + qx)
              val my = 0.5 * (py + qy)
              val c = px * qy - py * qx
            in
              if mx * mx + my * my <= 1.0 then
                0.5 * c
              else
                0.5 * Math.atan2 (c, px * qx + py * qy)
            end
        in
          if disc <= 0.0 orelse d2 <= 1.0e~300 then
            0.5 * Math.atan2 (cross, ax * bx + ay * by)
          else
            let
              val sq = Math.sqrt disc
              val t1 = (~ad - sq) / d2
              val t2 = (~ad + sq) / d2
              fun pt t = (ax + t * dx, ay + t * dy)
              val hasT1 = t1 > 1.0e~14 andalso t1 < 1.0 - 1.0e~14
              val hasT2 = t2 > 1.0e~14 andalso t2 < 1.0 - 1.0e~14 andalso t2 > t1 + 1.0e~14
            in
              if hasT1 andalso hasT2 then
                let
                  val p1 = pt t1
                  val p2 = pt t2
                in
                  segContrib ((ax, ay), p1)
                  + segContrib (p1, p2)
                  + segContrib (p2, (bx, by))
                end
              else if hasT1 then
                let val p1 = pt t1
                in segContrib ((ax, ay), p1) + segContrib (p1, (bx, by)) end
              else if hasT2 then
                let val p2 = pt t2
                in segContrib ((ax, ay), p2) + segContrib (p2, (bx, by)) end
              else
                segContrib ((ax, ay), (bx, by))
            end
        end
    end

  fun pixelEllipseOverlap (px : int, py : int, cx : real, cy : real, a : real, b : real, ct : real, st : real) : real =
    if a <= 0.0 orelse b <= 0.0 then 0.0
    else
      let
        val x0 = Real.fromInt px - 0.5 - cx
        val x1 = Real.fromInt px + 0.5 - cx
        val y0 = Real.fromInt py - 0.5 - cy
        val y1 = Real.fromInt py + 0.5 - cy
        val invA = 1.0 / a
        val invB = 1.0 / b
        fun xform (dx, dy) =
          ((dx * ct + dy * st) * invA, (~dx * st + dy * ct) * invB)
        val p0 = xform (x0, y0)
        val p1 = xform (x1, y0)
        val p2 = xform (x1, y1)
        val p3 = xform (x0, y1)
        fun r2 (u, v) = u * u + v * v
      in
        if r2 p0 <= 1.0 andalso r2 p1 <= 1.0 andalso r2 p2 <= 1.0 andalso r2 p3 <= 1.0 then
          1.0
        else
          let
            val areaUnit =
              signedTriangleUnitCircleArea (p0, p1)
              + signedTriangleUnitCircleArea (p1, p2)
              + signedTriangleUnitCircleArea (p2, p3)
              + signedTriangleUnitCircleArea (p3, p0)
            val areaPix = a * b * areaUnit
          in
            Real.max (0.0, Real.min (1.0, areaPix))
          end
      end

  fun pixelCircleOverlap (px : int, py : int, cx : real, cy : real, r : real) : real =
    pixelEllipseOverlap (px, py, cx, cy, r, r, 1.0, 0.0)

  fun validateAperture (ctx : string, ap : aperture) =
    case ap of
      CircleAp {x, y, r} => (
        checkFinite (ctx, "x", x);
        checkFinite (ctx, "y", y);
        checkFinite (ctx, "r", r);
        if r < 0.0 then fail (AstroError.InvalidArgument, ctx, "circle radius r must be >= 0") else ()
      )
    | EllipseAp {x, y, a, b, thetaRad} => (
        checkFinite (ctx, "x", x);
        checkFinite (ctx, "y", y);
        checkFinite (ctx, "a", a);
        checkFinite (ctx, "b", b);
        checkFinite (ctx, "thetaRad", thetaRad);
        if a < 0.0 orelse b < 0.0 then
          fail (AstroError.InvalidArgument, ctx, "ellipse semi-axes must be >= 0")
        else ()
      )
    | CircularAnnulus {x, y, rIn, rOut} => (
        checkFinite (ctx, "x", x);
        checkFinite (ctx, "y", y);
        checkFinite (ctx, "rIn", rIn);
        checkFinite (ctx, "rOut", rOut);
        if rIn < 0.0 orelse rOut < rIn then
          fail (AstroError.InvalidArgument, ctx, "circular annulus requires 0 <= rIn <= rOut")
        else ()
      )
    | EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad} => (
        checkFinite (ctx, "x", x);
        checkFinite (ctx, "y", y);
        checkFinite (ctx, "aIn", aIn);
        checkFinite (ctx, "aOut", aOut);
        checkFinite (ctx, "bOut", bOut);
        checkFinite (ctx, "thetaRad", thetaRad);
        if aIn < 0.0 orelse aOut < aIn orelse bOut < 0.0 then
          fail (AstroError.InvalidArgument, ctx, "elliptical annulus requires 0 <= aIn <= aOut and bOut >= 0")
        else ()
      )

  fun clampFloor (loI : int, hiI : int, v : real) : int =
    if v <= Real.fromInt loI then loI
    else if v >= Real.fromInt hiI then hiI
    else Real.floor v

  fun clampCeil (loI : int, hiI : int, v : real) : int =
    if v <= Real.fromInt loI then loI
    else if v >= Real.fromInt hiI then hiI
    else Real.ceil v

  fun clampRound (loI : int, hiI : int, v : real) : int =
    if v <= Real.fromInt loI then loI
    else if v >= Real.fromInt hiI then hiI
    else Real.round v

  fun apertureBounds (w : int, h : int, ap : aperture) : int * int * int * int =
    let
      val (cx, cy, maxR) =
        case ap of
          CircleAp {x, y, r} => (x, y, r)
        | EllipseAp {x, y, a, b, ...} => (x, y, Real.max (a, b))
        | CircularAnnulus {x, y, rOut, ...} => (x, y, rOut)
        | EllipticalAnnulus {x, y, aOut, bOut, ...} => (x, y, Real.max (aOut, bOut))
      val xLo = clampFloor (0, w, cx - maxR - 0.5)
      val xHi = clampCeil (~1, w - 1, cx + maxR + 0.5)
      val yLo = clampFloor (0, h, cy - maxR - 0.5)
      val yHi = clampCeil (~1, h - 1, cy + maxR + 0.5)
    in
      (xLo, xHi, yLo, yHi)
    end

  fun aperturePixelWeight (mode : overlap_mode, ap : aperture) : int * int -> real =
    case (mode, ap) of
      (Exact, CircleAp {x, y, r}) =>
        (fn (px, py) => pixelCircleOverlap (px, py, x, y, r))
    | (Exact, EllipseAp {x, y, a, b, thetaRad}) =>
        let val ct = Math.cos thetaRad val st = Math.sin thetaRad
        in fn (px, py) => pixelEllipseOverlap (px, py, x, y, a, b, ct, st) end
    | (Exact, CircularAnnulus {x, y, rIn, rOut}) =>
        (fn (px, py) =>
          Real.max (0.0, pixelCircleOverlap (px, py, x, y, rOut) - pixelCircleOverlap (px, py, x, y, rIn)))
    | (Exact, EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad}) =>
        let
          val ct = Math.cos thetaRad
          val st = Math.sin thetaRad
          val bIn = if aOut > 0.0 then aIn * (bOut / aOut) else 0.0
        in
          fn (px, py) =>
            Real.max (0.0,
              pixelEllipseOverlap (px, py, x, y, aOut, bOut, ct, st)
              - pixelEllipseOverlap (px, py, x, y, aIn, bIn, ct, st))
        end
    | (Center, CircleAp {x, y, r}) =>
        let val r2 = r * r
        in fn (px, py) =>
          let val dx = Real.fromInt px - x val dy = Real.fromInt py - y
          in if dx * dx + dy * dy <= r2 then 1.0 else 0.0 end
        end
    | (Center, EllipseAp {x, y, a, b, thetaRad}) =>
        let val ct = Math.cos thetaRad val st = Math.sin thetaRad
        in fn (px, py) =>
          if a <= 0.0 orelse b <= 0.0 then 0.0
          else
            let
              val dx = Real.fromInt px - x
              val dy = Real.fromInt py - y
              val u = (dx * ct + dy * st) / a
              val v = (~dx * st + dy * ct) / b
            in if u * u + v * v <= 1.0 then 1.0 else 0.0 end
        end
    | (Center, CircularAnnulus {x, y, rIn, rOut}) =>
        let val rIn2 = rIn * rIn val rOut2 = rOut * rOut
        in fn (px, py) =>
          let val dx = Real.fromInt px - x val dy = Real.fromInt py - y val d2 = dx * dx + dy * dy
          in if d2 >= rIn2 andalso d2 <= rOut2 then 1.0 else 0.0 end
        end
    | (Center, EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad}) =>
        let
          val ct = Math.cos thetaRad
          val st = Math.sin thetaRad
          val bIn = if aOut > 0.0 then aIn * (bOut / aOut) else 0.0
        in
          fn (px, py) =>
            if aOut <= 0.0 orelse bOut <= 0.0 then 0.0
            else
              let
                val dx = Real.fromInt px - x
                val dy = Real.fromInt py - y
                val u = dx * ct + dy * st
                val v = ~dx * st + dy * ct
                val outE = (u / aOut) * (u / aOut) + (v / bOut) * (v / bOut)
                val inOk =
                  if aIn <= 0.0 orelse bIn <= 0.0 then true
                  else (u / aIn) * (u / aIn) + (v / bIn) * (v / bIn) >= 1.0
              in
                if outE <= 1.0 andalso inOk then 1.0 else 0.0
              end
        end
    | (Subpixel n, ap') =>
        let
          val step = 1.0 / Real.fromInt n
          val invN2 = 1.0 / Real.fromInt (n * n)
          val insideFn : real * real -> bool =
            case ap' of
              CircleAp {x, y, r} =>
                let val r2 = r * r
                in fn (sx, sy) => (sx - x) * (sx - x) + (sy - y) * (sy - y) <= r2 end
            | EllipseAp {x, y, a, b, thetaRad} =>
                let val ct = Math.cos thetaRad val st = Math.sin thetaRad
                in fn (sx, sy) =>
                  if a <= 0.0 orelse b <= 0.0 then false
                  else
                    let
                      val dx = sx - x val dy = sy - y
                      val u = (dx * ct + dy * st) / a
                      val v = (~dx * st + dy * ct) / b
                    in u * u + v * v <= 1.0 end
                end
            | CircularAnnulus {x, y, rIn, rOut} =>
                let val rIn2 = rIn * rIn val rOut2 = rOut * rOut
                in fn (sx, sy) =>
                  let val d2 = (sx - x) * (sx - x) + (sy - y) * (sy - y)
                  in d2 >= rIn2 andalso d2 <= rOut2 end
                end
            | EllipticalAnnulus {x, y, aIn, aOut, bOut, thetaRad} =>
                let
                  val ct = Math.cos thetaRad
                  val st = Math.sin thetaRad
                  val bIn = if aOut > 0.0 then aIn * (bOut / aOut) else 0.0
                in
                  fn (sx, sy) =>
                    if aOut <= 0.0 orelse bOut <= 0.0 then false
                    else
                      let
                        val dx = sx - x val dy = sy - y
                        val u = dx * ct + dy * st
                        val v = ~dx * st + dy * ct
                        val outE = (u / aOut) * (u / aOut) + (v / bOut) * (v / bOut)
                        val inOk =
                          if aIn <= 0.0 orelse bIn <= 0.0 then true
                          else (u / aIn) * (u / aIn) + (v / bIn) * (v / bIn) >= 1.0
                      in
                        outE <= 1.0 andalso inOk
                      end
                end
        in
          fn (px, py) =>
            let
              val xBase = Real.fromInt px - 0.5
              val yBase = Real.fromInt py - 0.5
              fun syLoop (syIdx, hits) =
                if syIdx >= n then hits
                else
                  let
                    val sy = yBase + (Real.fromInt syIdx + 0.5) * step
                    fun sxLoop (sxIdx, hAcc) =
                      if sxIdx >= n then hAcc
                      else
                        let val sx = xBase + (Real.fromInt sxIdx + 0.5) * step
                        in sxLoop (sxIdx + 1, if insideFn (sx, sy) then hAcc + 1 else hAcc) end
                  in
                    syLoop (syIdx + 1, sxLoop (0, hits))
                  end
            in
              Real.fromInt (syLoop (0, 0)) * invN2
            end
        end

  fun aperturePhotometry {mode, annulusOpt} {image, errorOpt, maskOpt, apertures} : aperture_result vector =
    let
      val ctx = "AstroPhot.aperturePhotometry"
      val (w, h, pix) = extract2d (ctx, image)
      val eOpt = extract2dMatch (ctx, "errorOpt", w, h, errorOpt)
      val mOpt = extract2dMatch (ctx, "maskOpt", w, h, maskOpt)
      val () =
        case mode of
          Subpixel n =>
            if n < 1 orelse n > 256 then
              fail (AstroError.InvalidArgument, ctx, "Subpixel n must be in [1, 256]")
            else ()
        | _ => ()
      val nAp = Vector.length apertures
      val () =
        case annulusOpt of
          NONE => ()
        | SOME annVec =>
            if Vector.length annVec <> nAp then
              fail (AstroError.InvalidArgument, ctx, "annulusOpt length must match apertures length")
            else ()

      fun measureOne idx =
        let
          val ap = Vector.sub (apertures, idx)
          val () = validateAperture (ctx, ap)
          val (xLo, xHi, yLo, yHi) = apertureBounds (w, h, ap)
          val wtFn = aperturePixelWeight (mode, ap)
          val fluxAcc = ref 0.0
          val areaAcc = ref 0.0
          val varAcc = ref 0.0
          val sawMask = ref false

          fun loopY py =
            if py > yHi then ()
            else
              let
                val rowOff = py * w
                fun loopX px =
                  if px > xHi then ()
                  else
                    let val wt = wtFn (px, py)
                    in
                      if wt > 0.0 then
                        let
                          val pidx = rowOff + px
                          val v = Vector.sub (pix, pidx)
                        in
                          if not (Real.isFinite v) orelse isMaskPixel (mOpt, pidx) then
                            sawMask := true
                          else (
                            fluxAcc := !fluxAcc + wt * v;
                            areaAcc := !areaAcc + wt;
                            case eOpt of
                              NONE => ()
                            | SOME ev =>
                                let val err = Vector.sub (ev, pidx)
                                in
                                  if Real.isFinite err andalso err >= 0.0 then
                                    varAcc := !varAcc + wt * wt * err * err
                                  else ()
                                end
                          )
                        end
                      else ();
                      loopX (px + 1)
                    end
              in
                loopX xLo;
                loopY (py + 1)
              end
          val () = if xLo <= xHi andalso yLo <= yHi then loopY yLo else ()

          val localSkyOpt =
            case annulusOpt of
              NONE => NONE
            | SOME annVec =>
                (case Vector.sub (annVec, idx) of
                   NONE => NONE
                 | SOME skyAp =>
                     let
                       val () = validateAperture (ctx, skyAp)
                       val (sxLo, sxHi, syLo, syHi) = apertureBounds (w, h, skyAp)
                       val skyWt = aperturePixelWeight (mode, skyAp)
                       val samples : real list ref = ref []
                       fun sLoopY py =
                         if py > syHi then ()
                         else
                           let
                             val rowOff = py * w
                             fun sLoopX px =
                               if px > sxHi then ()
                               else
                                 let val wt = skyWt (px, py)
                                 in
                                   if wt > 0.0 then
                                     let
                                       val pidx = rowOff + px
                                       val v = Vector.sub (pix, pidx)
                                     in
                                       if Real.isFinite v andalso not (isMaskPixel (mOpt, pidx)) then
                                         samples := v :: !samples
                                       else ()
                                     end
                                   else ();
                                   sLoopX (px + 1)
                                 end
                           in
                             sLoopX sxLo;
                             sLoopY (py + 1)
                           end
                       val () = if sxLo <= sxHi andalso syLo <= syHi then sLoopY syLo else ()
                     in
                       case !samples of
                         [] => NONE
                       | xs =>
                           let
                             val arr = Array.fromList xs
                             val st = sigmaClipSlice (arr, Array.length arr, 3.0, 5)
                           in
                             SOME (#median st)
                           end
                     end)
          val rawFlux = !fluxAcc
          val apArea = !areaAcc
          val netFlux =
            case localSkyOpt of
              NONE => rawFlux
            | SOME sky => rawFlux - sky * apArea
          val fluxErrOpt =
            case eOpt of
              NONE => NONE
            | SOME _ => SOME (Math.sqrt (!varAcc))
        in
          {
            flux = netFlux,
            fluxErr = fluxErrOpt,
            area = apArea,
            localSkyPerPix = localSkyOpt,
            hasMasked = !sawMask
          }
        end
    in
      Vector.tabulate (nAp, measureOne)
    end

  (* ---- Analytical PSF Photometry (Gaussian2d & Moffat2d) ---- *)

  fun evalPsfUnit (model : psf_model, dx : real, dy : real) : real =
    case model of
      Gaussian2d {sigmaX, sigmaY, thetaRad} =>
        let
          val ct = Math.cos thetaRad
          val st = Math.sin thetaRad
          val u = (dx * ct + dy * st) / sigmaX
          val v = (~dx * st + dy * ct) / sigmaY
          val norm = 1.0 / (twoPi * sigmaX * sigmaY)
        in
          norm * Math.exp (~0.5 * (u * u + v * v))
        end
    | Moffat2d {alpha, beta, ellip, thetaRad} =>
        let
          val ax = alpha
          val ay = alpha * (1.0 - ellip)
          val ct = Math.cos thetaRad
          val st = Math.sin thetaRad
          val u = (dx * ct + dy * st) / ax
          val v = (~dx * st + dy * ct) / ay
          val r2 = u * u + v * v
          val norm = (beta - 1.0) / (pi * ax * ay)
        in
          norm * Math.pow (1.0 + r2, ~beta)
        end

  fun validatePsfModel (ctx : string, model : psf_model) =
    case model of
      Gaussian2d {sigmaX, sigmaY, thetaRad} => (
        checkFinite (ctx, "sigmaX", sigmaX);
        checkFinite (ctx, "sigmaY", sigmaY);
        checkFinite (ctx, "thetaRad", thetaRad);
        if sigmaX <= 0.0 orelse sigmaY <= 0.0 then
          fail (AstroError.InvalidArgument, ctx, "Gaussian2d sigmaX and sigmaY must be > 0")
        else ()
      )
    | Moffat2d {alpha, beta, ellip, thetaRad} => (
        checkFinite (ctx, "alpha", alpha);
        checkFinite (ctx, "beta", beta);
        checkFinite (ctx, "ellip", ellip);
        checkFinite (ctx, "thetaRad", thetaRad);
        if alpha <= 0.0 orelse beta <= 1.0 orelse ellip < 0.0 orelse ellip >= 1.0 then
          fail (AstroError.InvalidArgument, ctx, "Moffat2d requires alpha > 0, beta > 1, and ellip in [0, 1)")
        else ()
      )

  fun estimateCovarianceDiag (residuals : RealVector.vector -> RealVector.vector, p : RealVector.vector, colIdx : int, scaleFactor : real) : real =
    let
      val dim = RealVector.length p
      val r0 = residuals p
      val nRes = RealVector.length r0
      val jacCols = Vector.tabulate (dim, fn j =>
        let
          val pj = RealVector.sub (p, j)
          val h = 1.0e~6 * Real.max (1.0, Real.abs pj)
          val pPlus = RealVector.tabulate (dim, fn i => if i = j then pj + h else RealVector.sub (p, i))
          val pMinus = RealVector.tabulate (dim, fn i => if i = j then pj - h else RealVector.sub (p, i))
          val rP = residuals pPlus
          val rM = residuals pMinus
          val inv2h = 0.5 / h
        in
          RealVector.tabulate (nRes, fn i => (RealVector.sub (rP, i) - RealVector.sub (rM, i)) * inv2h)
        end)
      val jtJ = Tensor.tabulate TensorDtype.f64 ([dim, dim], fn [r, c] =>
        let
          val cr = Vector.sub (jacCols, r)
          val cc = Vector.sub (jacCols, c)
          fun dot (i, acc) =
            if i >= nRes then acc
            else dot (i + 1, acc + RealVector.sub (cr, i) * RealVector.sub (cc, i))
        in
          dot (0, 0.0)
        end | _ => 0.0)
      val ej = Tensor.tabulate TensorDtype.f64 ([dim], fn [i] => if i = colIdx then 1.0 else 0.0 | _ => 0.0)
      val solOpt =
        (SOME (Lapack.solve (jtJ, ej)))
        handle TensorError.TensorError _ => NONE
    in
      case solOpt of
        NONE => 0.0
      | SOME sol =>
          let val v = Tensor.get (sol, [colIdx]) * scaleFactor
          in if Real.isFinite v andalso v > 0.0 then Math.sqrt v else 0.0 end
    end

  fun estimateCovarianceDiagAll (residuals : RealVector.vector -> RealVector.vector, p : RealVector.vector, scaleFactor : real) : RealVector.vector =
    let
      val dim = RealVector.length p
      val r0 = residuals p
      val nRes = RealVector.length r0
      val jacCols = Vector.tabulate (dim, fn j =>
        let
          val pj = RealVector.sub (p, j)
          val h = 1.0e~6 * Real.max (1.0, Real.abs pj)
          val pPlus = RealVector.tabulate (dim, fn i => if i = j then pj + h else RealVector.sub (p, i))
          val pMinus = RealVector.tabulate (dim, fn i => if i = j then pj - h else RealVector.sub (p, i))
          val rP = residuals pPlus
          val rM = residuals pMinus
          val inv2h = 0.5 / h
        in
          RealVector.tabulate (nRes, fn i => (RealVector.sub (rP, i) - RealVector.sub (rM, i)) * inv2h)
        end)
      val jtJ = Tensor.tabulate TensorDtype.f64 ([dim, dim], fn [r, c] =>
        let
          val cr = Vector.sub (jacCols, r)
          val cc = Vector.sub (jacCols, c)
          fun dot (i, acc) =
            if i >= nRes then acc
            else dot (i + 1, acc + RealVector.sub (cr, i) * RealVector.sub (cc, i))
        in
          dot (0, 0.0)
        end | _ => 0.0)
      val invOpt =
        (SOME (Lapack.inv jtJ))
        handle TensorError.TensorError _ => NONE
    in
      case invOpt of
        NONE => RealVector.tabulate (dim, fn _ => 0.0)
      | SOME cov =>
          RealVector.tabulate (dim, fn j =>
            let val v = Tensor.get (cov, [j, j]) * scaleFactor
            in if Real.isFinite v andalso v > 0.0 then Math.sqrt v else 0.0 end)
    end

  fun fitPsfStar {model, fitBoxSize, gainOpt} {image, errorOpt, initX, initY} : psf_fit =
    let
      val ctx = "AstroPhot.fitPsfStar"
      val (w, h, pix) = extract2d (ctx, image)
      val eOpt = extract2dMatch (ctx, "errorOpt", w, h, errorOpt)
      val () = validatePsfModel (ctx, model)
      val () = (
        checkFinite (ctx, "initX", initX);
        checkFinite (ctx, "initY", initY);
        if fitBoxSize < 3 then
          fail (AstroError.InvalidArgument, ctx, "fitBoxSize must be >= 3")
        else if initX < ~0.5 orelse initX > Real.fromInt w - 0.5
                orelse initY < ~0.5 orelse initY > Real.fromInt h - 0.5 then
          fail (AstroError.OutOfRange, ctx, "initial star position outside image bounds")
        else ();
        case gainOpt of
          NONE => ()
        | SOME g =>
            if not (Real.isFinite g) orelse g <= 0.0 then
              fail (AstroError.InvalidArgument, ctx, "gainOpt must be finite and > 0")
            else ()
      )

      val half = fitBoxSize div 2
      val xCenter = Real.round initX
      val yCenter = Real.round initY
      val xLo = Int.max (0, xCenter - half)
      val xHi = Int.min (w - 1, xCenter + half)
      val yLo = Int.max (0, yCenter - half)
      val yHi = Int.min (h - 1, yCenter + half)

      val samples : (real * real * real * real) list ref = ref []
      val vals : real list ref = ref []
      fun collectY py =
        if py > yHi then ()
        else
          let
            val rowOff = py * w
            fun collectX px =
              if px > xHi then ()
              else
                let
                  val pidx = rowOff + px
                  val v = Vector.sub (pix, pidx)
                in
                  if Real.isFinite v then
                    let
                      val pixSig =
                        case eOpt of
                          SOME ev =>
                            let val e = Vector.sub (ev, pidx)
                            in if Real.isFinite e andalso e > 0.0 then e else 1.0 end
                        | NONE =>
                            (case gainOpt of
                               SOME g => Math.sqrt (Real.max (1.0, Real.max (0.0, v) / g))
                             | NONE => 1.0)
                    in
                      samples := (Real.fromInt px, Real.fromInt py, v, pixSig) :: !samples;
                      vals := v :: !vals
                    end
                  else ();
                  collectX (px + 1)
                end
          in
            collectX xLo;
            collectY (py + 1)
          end
      val () = collectY yLo
      val sampVec = Vector.fromList (List.rev (!samples))
      val nSamp = Vector.length sampVec
      val () =
        if nSamp < 5 then
          fail (AstroError.InvalidArgument, ctx, "too few finite pixels in fitBoxSize cutout")
        else ()

      val valArr = Array.fromList (!vals)
      val () = ArraySort.sort Real.compare valArr
      val bgInit = Array.sub (valArr, Int.max (0, nSamp div 5))
      val sumNet = Vector.foldl (fn ((_, _, v, _), acc) => acc + (v - bgInit)) 0.0 sampVec
      val peakNet = Array.sub (valArr, nSamp - 1) - bgInit
      val p0 = evalPsfUnit (model, 0.0, 0.0)
      val fluxInit =
        if sumNet > 0.0 then sumNet
        else if p0 > 0.0 then peakNet / p0
        else 1.0

      fun residuals (p : RealVector.vector) : RealVector.vector =
        let
          val sx = RealVector.sub (p, 0)
          val sy = RealVector.sub (p, 1)
          val flx = RealVector.sub (p, 2)
          val bg = RealVector.sub (p, 3)
        in
          RealVector.tabulate (nSamp, fn i =>
            let
              val (px, py, v, pixSig) = Vector.sub (sampVec, i)
              val pred = flx * evalPsfUnit (model, px - sx, py - sy) + bg
            in
              (pred - v) / pixSig
            end)
        end

      val initial = RealVector.fromList [initX, initY, fluxInit, bgInit]
      val res =
        Optimize.levenbergMarquardt {
          residuals = residuals,
          initial = initial,
          tol = 1.0e~9,
          maxIter = 200
        }
        handle MathError.Error {msg, ...} =>
          fail (AstroError.ConvergenceFailure, ctx, msg)
      val best = #params res
      val rFinal = residuals best
      val chi2 = RealVector.foldl (fn (r, a) => a + r * r) 0.0 rFinal
      val dof = Int.max (1, nSamp - 4)
      val chi2Red = chi2 / Real.fromInt dof
      val covScale = if isSome eOpt orelse isSome gainOpt then 1.0 else chi2Red
      val fluxErr = estimateCovarianceDiag (residuals, best, 2, covScale)
    in
      {
        x = RealVector.sub (best, 0),
        y = RealVector.sub (best, 1),
        flux = RealVector.sub (best, 2),
        fluxErr = fluxErr,
        background = RealVector.sub (best, 3),
        chi2Reduced = chi2Red,
        converged = #converged res
      }
    end

  (* ---- Empirical ePSF Builder, Evaluator & Crowded-Field Group Fitter ---- *)

  fun evalEpsf (e : epsf, dx : real, dy : real) : real =
    let
      val half = #halfPix e
    in
      if not (Real.isFinite dx) orelse not (Real.isFinite dy)
         orelse dx < ~half orelse dx > half orelse dy < ~half orelse dy > half then
        0.0
      else
        let
          val gN = #gridN e
          val osR = Real.fromInt (#oversample e)
          val u = (dx + half) * osR
          val v = (dy + half) * osR
          val data = #data e
          fun get (i, j) = Vector.sub (data, j * gN + i)
        in
          evalBicubic2d (gN, gN, get, u, v)
        end
    end

  fun buildEpsf {cutoutSize, oversample, maxIters} {image, stars} : epsf =
    let
      val ctx = "AstroPhot.buildEpsf"
      val (w, h, pix) = extract2d (ctx, image)
      val () = (
        if cutoutSize < 3 then
          fail (AstroError.InvalidArgument, ctx, "cutoutSize must be >= 3")
        else if oversample < 1 then
          fail (AstroError.InvalidArgument, ctx, "oversample must be >= 1")
        else if maxIters < 1 then
          fail (AstroError.InvalidArgument, ctx, "maxIters must be >= 1")
        else if Vector.length stars = 0 then
          fail (AstroError.InvalidArgument, ctx, "stars vector must be non-empty")
        else ()
      )
      val halfI = cutoutSize div 2
      val oddSize = 2 * halfI + 1
      val halfPix = Real.fromInt halfI
      val gridN = (oddSize - 1) * oversample + 1
      val nGrid = gridN * gridN

      (* Validate and collect star cutouts with finite pixels. *)
      val starList : (real * real * real * real) list ref = ref []
      val () = Vector.app (fn (sx, sy) =>
        let
          val () = (checkFinite (ctx, "star x", sx); checkFinite (ctx, "star y", sy))
          val ix0 = clampRound (~1 - halfI, w + halfI, sx)
          val iy0 = clampRound (~1 - halfI, h + halfI, sy)
        in
          if ix0 - halfI < 0 orelse ix0 + halfI >= w orelse iy0 - halfI < 0 orelse iy0 + halfI >= h then
            ()
          else
            let
              val perim : real list ref = ref []
              val allOk = ref true
              fun chkY dy =
                if dy > halfI then ()
                else
                  let
                    val py = iy0 + dy
                    val rowOff = py * w
                    fun chkX dx =
                      if dx > halfI then ()
                      else
                        let
                          val px = ix0 + dx
                          val v = Vector.sub (pix, rowOff + px)
                        in
                          if not (Real.isFinite v) then allOk := false
                          else if Int.abs dx = halfI orelse Int.abs dy = halfI then
                            perim := v :: !perim
                          else ();
                          chkX (dx + 1)
                        end
                  in
                    chkX (~halfI);
                    if !allOk then chkY (dy + 1) else ()
                  end
              val () = chkY (~halfI)
            in
              if not (!allOk) then ()
              else
                let
                  val perimArr = Array.fromList (!perim)
                  val bg = medianOfArray (perimArr, Array.length perimArr)
                  val sumNet = ref 0.0
                  fun sumY dy =
                    if dy > halfI then ()
                    else
                      let
                        val rowOff = (iy0 + dy) * w
                        fun sumX dx =
                          if dx > halfI then ()
                          else (
                            sumNet := !sumNet + (Vector.sub (pix, rowOff + ix0 + dx) - bg);
                            sumX (dx + 1)
                          )
                      in
                        sumX (~halfI);
                        sumY (dy + 1)
                      end
                  val () = sumY (~halfI)
                in
                  if !sumNet > 0.0 then
                    starList := (sx, sy, !sumNet, bg) :: !starList
                  else ()
                end
            end
        end) stars

      val nValidStars = List.length (!starList)
      val () =
        if nValidStars = 0 then
          fail (AstroError.InvalidArgument, ctx, "no valid interior stars with positive flux found")
        else ()

      val starArr = Array.fromList (List.rev (!starList))
      val gridArr = Array.array (nGrid, 0.0)
      val osR = Real.fromInt oversample

      (* Initialize grid with a broad positive Gaussian guess for iter 0 flux/pos stability. *)
      val () =
        let
          val sigma0 = Real.max (1.0, 0.25 * Real.fromInt oddSize)
          fun initJ j =
            if j >= gridN then ()
            else
              let
                val dy = Real.fromInt j / osR - halfPix
                fun initI i =
                  if i >= gridN then ()
                  else
                    let
                      val dx = Real.fromInt i / osR - halfPix
                      val g = (1.0 / (twoPi * sigma0 * sigma0)) * Math.exp (~0.5 * (dx * dx + dy * dy) / (sigma0 * sigma0))
                    in
                      Array.update (gridArr, j * gridN + i, g);
                      initI (i + 1)
                    end
              in
                initI 0;
                initJ (j + 1)
              end
        in
          initJ 0
        end

      fun normalizeGrid () =
        let
          val sumInt = ref 0.0
          fun sumJ dy =
            if dy > halfI then ()
            else
              let
                val j = (dy + halfI) * oversample
                fun sumI dx =
                  if dx > halfI then ()
                  else
                    let
                      val i = (dx + halfI) * oversample
                      val v = Array.sub (gridArr, j * gridN + i)
                    in
                      sumInt := !sumInt + Real.max (0.0, v);
                      sumI (dx + 1)
                    end
              in
                sumI (~halfI);
                sumJ (dy + 1)
              end
          val () = sumJ (~halfI)
          val s = !sumInt
        in
          if s > 0.0 then
            let
              val invS = 1.0 / s
              fun norm k =
                if k >= nGrid then ()
                else (Array.update (gridArr, k, Real.max (0.0, Array.sub (gridArr, k) * invS)); norm (k + 1))
            in
              norm 0
            end
          else ()
        end

      val () = normalizeGrid ()

      val accSum = Array.array (nGrid, 0.0)
      val accWt = Array.array (nGrid, 0.0)
      val smoothTmp = Array.array (nGrid, 0.0)

      fun runIter iter =
        if iter >= maxIters then ()
        else
          let
            val curEpsf : epsf = {
              cutoutSize = oddSize,
              oversample = oversample,
              gridN = gridN,
              halfPix = halfPix,
              data = Array.vector gridArr
            }
            fun clear k =
              if k >= nGrid then ()
              else (
                Array.update (accSum, k, 0.0);
                Array.update (accWt, k, 0.0);
                clear (k + 1)
              )
            val () = clear 0

            (* On iter > 0, update each star's flux via linear least-squares against current ePSF. *)
            fun updateStarFlux si =
              if si >= nValidStars then ()
              else
                let
                  val (sx, sy, _, bg) = Array.sub (starArr, si)
                  val ix0 = Real.round sx
                  val iy0 = Real.round sy
                  val num = ref 0.0
                  val den = ref 0.0
                  fun lY dy =
                    if dy > halfI then ()
                    else
                      let
                        val py = iy0 + dy
                        val rowOff = py * w
                        fun lX dx =
                          if dx > halfI then ()
                          else
                            let
                              val px = ix0 + dx
                              val v = Vector.sub (pix, rowOff + px) - bg
                              val pv = evalEpsf (curEpsf, Real.fromInt px - sx, Real.fromInt py - sy)
                            in
                              num := !num + pv * v;
                              den := !den + pv * pv;
                              lX (dx + 1)
                            end
                      in
                        lX (~halfI);
                        lY (dy + 1)
                      end
                  val () = lY (~halfI)
                in
                  if !den > 0.0 andalso !num > 0.0 then
                    Array.update (starArr, si, (sx, sy, !num / !den, bg))
                  else ();
                  updateStarFlux (si + 1)
                end
            val () = if iter > 0 then updateStarFlux 0 else ()

            (* Accumulate bilinearly splatted normalized values / residuals onto oversampled grid. *)
            fun splatStar si =
              if si >= nValidStars then ()
              else
                let
                  val (sx, sy, flx, bg) = Array.sub (starArr, si)
                  val ix0 = Real.round sx
                  val iy0 = Real.round sy
                  val invFlx = 1.0 / flx
                  fun sY dy =
                    if dy > halfI then ()
                    else
                      let
                        val py = iy0 + dy
                        val rowOff = py * w
                        val ody = Real.fromInt py - sy
                        val gy = (ody + halfPix) * osR
                        val j0 = Real.floor gy
                        val fy = gy - Real.fromInt j0
                        fun sX dx =
                          if dx > halfI then ()
                          else
                            let
                              val px = ix0 + dx
                              val odx = Real.fromInt px - sx
                              val gx = (odx + halfPix) * osR
                              val i0 = Real.floor gx
                              val fx = gx - Real.fromInt i0
                              val rawVal = (Vector.sub (pix, rowOff + px) - bg) * invFlx
                              val sampleVal =
                                if iter = 0 then rawVal
                                else rawVal - evalEpsf (curEpsf, odx, ody)
                              fun addWt (ii, jj, wgt) =
                                if ii >= 0 andalso ii < gridN andalso jj >= 0 andalso jj < gridN andalso wgt > 0.0 then
                                  let val idx = jj * gridN + ii
                                  in
                                    Array.update (accSum, idx, Array.sub (accSum, idx) + wgt * sampleVal);
                                    Array.update (accWt, idx, Array.sub (accWt, idx) + wgt)
                                  end
                                else ()
                            in
                              addWt (i0,     j0,     (1.0 - fx) * (1.0 - fy));
                              addWt (i0 + 1, j0,     fx         * (1.0 - fy));
                              addWt (i0,     j0 + 1, (1.0 - fx) * fy);
                              addWt (i0 + 1, j0 + 1, fx         * fy);
                              sX (dx + 1)
                            end
                      in
                        sX (~halfI);
                        sY (dy + 1)
                      end
                in
                  sY (~halfI);
                  splatStar (si + 1)
                end
            val () = splatStar 0

            val damp = if iter = 0 then 1.0 else 0.75
            fun applyUpdate k =
              if k >= nGrid then ()
              else
                let val wt = Array.sub (accWt, k)
                in
                  if wt > 0.0 then
                    let val delta = Array.sub (accSum, k) / wt
                    in
                      if iter = 0 then
                        Array.update (gridArr, k, delta)
                      else
                        Array.update (gridArr, k, Array.sub (gridArr, k) + damp * delta)
                    end
                  else ();
                  applyUpdate (k + 1)
                end
            val () = applyUpdate 0

            (* Fill unpopulated cells (and smooth on iter = 0 only for initial continuity). *)
            val () =
              if oversample >= 2 then
                let
                  fun smJ j =
                    if j >= gridN then ()
                    else
                      let
                        fun smI i =
                          if i >= gridN then ()
                          else
                            let
                              val idx = j * gridN + i
                              val needSmooth = iter = 0 orelse Array.sub (accWt, idx) <= 0.0
                            in
                              if not needSmooth then
                                Array.update (smoothTmp, idx, Array.sub (gridArr, idx))
                              else
                                let
                                  val acc = ref 0.0
                                  val wSum = ref 0.0
                                  fun kY dj =
                                    if dj > 1 then ()
                                    else
                                      let
                                        val jj = j + dj
                                        val wy = if dj = 0 then 2.0 else 1.0
                                        fun kX di =
                                          if di > 1 then ()
                                          else
                                            let
                                              val ii = i + di
                                              val wx = if di = 0 then 2.0 else 1.0
                                            in
                                              if ii >= 0 andalso ii < gridN andalso jj >= 0 andalso jj < gridN then (
                                                acc := !acc + wx * wy * Array.sub (gridArr, jj * gridN + ii);
                                                wSum := !wSum + wx * wy
                                              ) else ();
                                              kX (di + 1)
                                            end
                                      in
                                        if jj >= 0 andalso jj < gridN then kX (~1) else ();
                                        kY (dj + 1)
                                      end
                                in
                                  kY (~1);
                                  Array.update (smoothTmp, idx, !acc / !wSum)
                                end;
                              smI (i + 1)
                            end
                      in
                        smI 0;
                        smJ (j + 1)
                      end
                in
                  smJ 0;
                  Array.copy {src = smoothTmp, dst = gridArr, di = 0}
                end
              else ()

            val () = normalizeGrid ()
          in
            runIter (iter + 1)
          end
      val () = runIter 0
    in
      {
        cutoutSize = oddSize,
        oversample = oversample,
        gridN = gridN,
        halfPix = halfPix,
        data = Array.vector gridArr
      }
    end

  fun fitEpsfGroup {epsf = e, fitRadius, groupRadius} {image, errorOpt, stars} : psf_fit vector =
    let
      val ctx = "AstroPhot.fitEpsfGroup"
      val (w, h, pix) = extract2d (ctx, image)
      val eOpt = extract2dMatch (ctx, "errorOpt", w, h, errorOpt)
      val () = (
        checkFinite (ctx, "fitRadius", fitRadius);
        checkFinite (ctx, "groupRadius", groupRadius);
        if fitRadius <= 0.0 then
          fail (AstroError.InvalidArgument, ctx, "fitRadius must be > 0")
        else if groupRadius < 0.0 then
          fail (AstroError.InvalidArgument, ctx, "groupRadius must be >= 0")
        else ()
      )
      val nStars = Vector.length stars
    in
      if nStars = 0 then Vector.fromList []
      else
        let
          val () = Vector.app (fn (sx, sy) => (
            checkFinite (ctx, "star x", sx);
            checkFinite (ctx, "star y", sy)
          )) stars
          (* Connected-component grouping by groupRadius. *)
          val visited = Array.array (nStars, false)
          val grpRadius2 = groupRadius * groupRadius
          val groups : int list list ref = ref []
          fun bfs seed =
            let
              val q = ref [seed]
              val () = Array.update (visited, seed, true)
              val members : int list ref = ref []
              fun loop () =
                case !q of
                  [] => ()
                | u :: rest =>
                    let
                      val () = q := rest
                      val () = members := u :: !members
                      val (ux, uy) = Vector.sub (stars, u)
                      fun scan v =
                        if v >= nStars then ()
                        else (
                          if not (Array.sub (visited, v)) then
                            let
                              val (vx, vy) = Vector.sub (stars, v)
                              val d2 = (ux - vx) * (ux - vx) + (uy - vy) * (uy - vy)
                            in
                              if d2 <= grpRadius2 then (
                                Array.update (visited, v, true);
                                q := v :: !q
                              ) else ()
                            end
                          else ();
                          scan (v + 1)
                        )
                    in
                      scan 0;
                      loop ()
                    end
            in
              loop ();
              List.rev (!members)
            end
          fun findGroups i =
            if i >= nStars then ()
            else (
              if not (Array.sub (visited, i)) then groups := bfs i :: !groups else ();
              findGroups (i + 1)
            )
          val () = findGroups 0

          val dummyFit : psf_fit = {
            x = 0.0, y = 0.0, flux = 0.0, fluxErr = 0.0,
            background = 0.0, chi2Reduced = 0.0, converged = false
          }
          val results = Array.array (nStars, dummyFit)
          val fitR2 = fitRadius * fitRadius

          fun fitOneGroup (grp : int list) =
            let
              val k = List.length grp
              val grpVec = Vector.fromList grp
              (* Bounding box of union of fitRadius circles around stars in grp. *)
              val (xLo, xHi, yLo, yHi) =
                List.foldl (fn (si, (x0, x1, y0, y1)) =>
                  let val (sx, sy) = Vector.sub (stars, si)
                  in
                    (Int.min (x0, clampFloor (0, w, sx - fitRadius)),
                     Int.max (x1, clampCeil (~1, w - 1, sx + fitRadius)),
                     Int.min (y0, clampFloor (0, h, sy - fitRadius)),
                     Int.max (y1, clampCeil (~1, h - 1, sy + fitRadius)))
                  end) (w - 1, 0, h - 1, 0) grp

              val samples : (real * real * real * real) list ref = ref []
              val vals : real list ref = ref []
              fun nearAnyGroupStar (pxR, pyR) =
                let
                  fun chk i =
                    if i >= k then false
                    else
                      let
                        val (sx, sy) = Vector.sub (stars, Vector.sub (grpVec, i))
                        val dx = pxR - sx
                        val dy = pyR - sy
                      in
                        if dx * dx + dy * dy <= fitR2 then true else chk (i + 1)
                      end
                in
                  chk 0
                end
              fun collectY py =
                if py > yHi then ()
                else
                  let
                    val pyR = Real.fromInt py
                    val rowOff = py * w
                    fun collectX px =
                      if px > xHi then ()
                      else
                        let val pxR = Real.fromInt px
                        in
                          if nearAnyGroupStar (pxR, pyR) then
                            let
                              val pidx = rowOff + px
                              val v = Vector.sub (pix, pidx)
                            in
                              if Real.isFinite v then
                                let
                                  val pixSig =
                                    case eOpt of
                                      SOME ev =>
                                        let val err = Vector.sub (ev, pidx)
                                        in if Real.isFinite err andalso err > 0.0 then err else 1.0 end
                                    | NONE => 1.0
                                in
                                  samples := (pxR, pyR, v, pixSig) :: !samples;
                                  vals := v :: !vals
                                end
                              else ()
                            end
                          else ();
                          collectX (px + 1)
                        end
                  in
                    collectX xLo;
                    collectY (py + 1)
                  end
              val () = if xLo <= xHi andalso yLo <= yHi then collectY yLo else ()
              val sampVec = Vector.fromList (List.rev (!samples))
              val nSamp = Vector.length sampVec
              val nParams = 3 * k + 1
            in
              if nSamp < nParams then
                fail (AstroError.InvalidArgument, ctx, "too few finite pixels in fitRadius group")
              else
                let
                  (* Initial guess via linear least squares for fluxes + bg at fixed initial positions. *)
                  val valArr = Array.fromList (!vals)
                  val () = ArraySort.sort Real.compare valArr
                  val bgFallback = Array.sub (valArr, Int.max (0, nSamp div 5))
                  val designMat = Tensor.tabulate TensorDtype.f64 ([nSamp, k + 1], fn [row, col] =>
                    if col = k then 1.0
                    else
                      let
                        val (px, py, _, _) = Vector.sub (sampVec, row)
                        val (sx, sy) = Vector.sub (stars, Vector.sub (grpVec, col))
                      in
                        evalEpsf (e, px - sx, py - sy)
                      end | _ => 0.0)
                  val rhs = Tensor.tabulate TensorDtype.f64 ([nSamp], fn [row] => #3 (Vector.sub (sampVec, row)) | _ => 0.0)
                  val linInitOpt =
                    (let
                      val {solution, rank, ...} = Lapack.lstsq {rcond = NONE} (designMat, rhs)
                     in
                      if Int64.toInt (Tensor.item rank) < k + 1 then NONE
                      else SOME (Tensor.toVector solution)
                     end)
                    handle TensorError.TensorError _ => NONE
                  val initFluxBg =
                    case linInitOpt of
                      SOME v => v
                    | NONE =>
                        Vector.tabulate (k + 1, fn col =>
                          if col = k then bgFallback
                          else
                            let
                              val (sx, sy) = Vector.sub (stars, Vector.sub (grpVec, col))
                              val p0 = Real.max (1.0e~6, evalEpsf (e, 0.0, 0.0))
                              val ix = clampRound (0, w - 1, sx)
                              val iy = clampRound (0, h - 1, sy)
                              val v0 = Vector.sub (pix, iy * w + ix)
                            in
                              if Real.isFinite v0 then (v0 - bgFallback) / p0 else 1.0
                            end)

                  val initial = RealVector.tabulate (nParams, fn idx =>
                    if idx = 3 * k then Vector.sub (initFluxBg, k)
                    else
                      let
                        val si = idx div 3
                        val rem = idx mod 3
                        val (sx, sy) = Vector.sub (stars, Vector.sub (grpVec, si))
                      in
                        if rem = 0 then sx
                        else if rem = 1 then sy
                        else Vector.sub (initFluxBg, si)
                      end)

                  fun residuals (p : RealVector.vector) : RealVector.vector =
                    let
                      val bg = RealVector.sub (p, 3 * k)
                    in
                      RealVector.tabulate (nSamp, fn row =>
                        let
                          val (px, py, v, pixSig) = Vector.sub (sampVec, row)
                          fun sumStars (si, acc) =
                            if si >= k then acc
                            else
                              let
                                val sx = RealVector.sub (p, 3 * si)
                                val sy = RealVector.sub (p, 3 * si + 1)
                                val flx = RealVector.sub (p, 3 * si + 2)
                              in
                                sumStars (si + 1, acc + flx * evalEpsf (e, px - sx, py - sy))
                              end
                        in
                          (sumStars (0, bg) - v) / pixSig
                        end)
                    end

                  val res =
                    Optimize.levenbergMarquardt {
                      residuals = residuals,
                      initial = initial,
                      tol = 1.0e~8,
                      maxIter = 200
                    }
                    handle MathError.Error {msg, ...} =>
                      fail (AstroError.ConvergenceFailure, ctx, msg)
                  val best = #params res
                  val rFinal = residuals best
                  val chi2 = RealVector.foldl (fn (r, a) => a + r * r) 0.0 rFinal
                  val dof = Int.max (1, nSamp - nParams)
                  val chi2Red = chi2 / Real.fromInt dof
                  val covScale = if isSome eOpt then 1.0 else chi2Red
                  val bgFit = RealVector.sub (best, 3 * k)
                  val paramErrs = estimateCovarianceDiagAll (residuals, best, covScale)

                  fun storeStar si =
                    if si >= k then ()
                    else
                      let
                        val origIdx = Vector.sub (grpVec, si)
                        val fluxErr = RealVector.sub (paramErrs, 3 * si + 2)
                      in
                        Array.update (results, origIdx, {
                          x = RealVector.sub (best, 3 * si),
                          y = RealVector.sub (best, 3 * si + 1),
                          flux = RealVector.sub (best, 3 * si + 2),
                          fluxErr = fluxErr,
                          background = bgFit,
                          chi2Reduced = chi2Red,
                          converged = #converged res
                        });
                        storeStar (si + 1)
                      end
                in
                  storeStar 0
                end
            end

          val () = List.app fitOneGroup (!groups)
        in
          Array.vector results
        end
    end
end
