(* 1-D, 2-D, and 3-D Non-Uniform Fast Fourier Transforms (Types 1, 2, and 3)
   using the FINUFFT Exponential-of-Semicircle (`ES`) spreading kernel and
   Gauss-Legendre Fourier deconvolution over unboxed `C128` and `F64` tensors.

   Implements: NUFFT *)
structure Nufft :> NUFFT =
struct
  datatype sign = NegI | PosI

  type config = {
    tol : real,
    sign : sign,
    upsampFac : real,
    limits : FftError.limits
  }

  val twoPi : real = 2.0 * Math.pi
  val minTol : real = 1.0e~15
  val maxTol : real = 1.0e~1

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrCplxInf : IntInf.int = IntInf.fromInt (RealArray.maxLen div 2)
  val maxRealVecCplxInf : IntInf.int = IntInf.fromInt (RealVector.maxLen div 2)

  (* ---- 32-Point Gauss-Legendre Nodes & Weights Mapped to [0, 1] ---- *)

  (* Computes 32-point Gauss-Legendre quadrature on [-1, 1], maps to [0, 1],
     and applies the smooth substitution z = sin(theta), theta in [0, pi/2]
     so int_{-1}^{1} psi(z) cos(xi z) dz
      = 2 * int_{0}^{pi/2} psi(sin theta) cos(xi sin theta) cos(theta) dtheta
      = sum_q (pi * wt_q * cos(theta_q)) * psi(sin theta_q) * cos(xi * sin theta_q). *)
  val (glSinNodes, glTrigWeights) : RealVector.vector * RealVector.vector =
    let
      val n = 32
      val m = n div 2
      val nodes = RealArray.array (n, 0.0)
      val weights = RealArray.array (n, 0.0)
      fun evalP (x : real) : real * real =
        let
          fun lp (k, p0, p1) =
            if k > n then (p1, p0)
            else
              let
                val kf = Real.fromInt k
                val pk = ((2.0 * kf - 1.0) * x * p1 - (kf - 1.0) * p0) / kf
              in
                lp (k + 1, p1, pk)
              end
          val (pn, pn1) = lp (2, 1.0, x)
          val dpn = Real.fromInt n * (x * pn - pn1) / (x * x - 1.0)
        in
          (pn, dpn)
        end
      fun solveRoot (i : int) : unit =
        if i >= m then ()
        else
          let
            val z0 = Math.cos (Math.pi * (Real.fromInt i + 0.75) / (Real.fromInt n + 0.5))
            fun newton (iter, z) =
              if iter >= 30 then z
              else
                let
                  val (p, dp) = evalP z
                  val dz = p / dp
                  val z' = z - dz
                in
                  if Real.abs dz <= 1.0e~16 then z' else newton (iter + 1, z')
                end
            val z = newton (0, z0)
            val (_, dp) = evalP z
            val w = 2.0 / ((1.0 - z * z) * dp * dp)
            val halfPi = 0.5 * Math.pi
            val tLow = 0.5 * (1.0 - z)
            val tHigh = 0.5 * (1.0 + z)
            val wt = 0.5 * w
            val thLow = halfPi * tLow
            val thHigh = halfPi * tHigh
          in
            RealArray.update (nodes, i, Math.sin thLow);
            RealArray.update (weights, i, Math.pi * wt * Math.cos thLow);
            RealArray.update (nodes, n - 1 - i, Math.sin thHigh);
            RealArray.update (weights, n - 1 - i, Math.pi * wt * Math.cos thHigh);
            solveRoot (i + 1)
          end
      val () = solveRoot 0
    in
      (RealArray.vector nodes, RealArray.vector weights)
    end

  (* ---- Configuration & Validation ---- *)

  fun validateTol (ctx : string, tol : real) : unit =
    if not (Real.isFinite tol) orelse tol <= 0.0 orelse tol > maxTol then
      FftError.fail (FftError.InvalidArgument, ctx,
        "NUFFT tolerance must be finite and in [1e-15, 1e-1], got " ^ Real.toString tol)
    else if tol < minTol then
      FftError.fail (FftError.LimitExceeded, ctx,
        "requested NUFFT tolerance " ^ Real.toString tol ^ " is tighter than minimum 1e-15")
    else ()

  fun validateConfig (ctx : string, cfg : config) : int * real =
    let
      val tol = #tol cfg
      val sigma = #upsampFac cfg
      val () = validateTol (ctx, tol)
      val () =
        if not (Real.isFinite sigma) orelse sigma <= 1.0 orelse sigma > 8.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "NUFFT upsampFac must be finite and in (1.0, 8.0], got " ^ Real.toString sigma)
        else ()
      val d = ~(Math.log10 tol)
      val (w, beta) =
        if sigma >= 1.99 then
          let
            val w0 = Int.min (16, Int.max (2, Real.ceil d + 2))
          in
            (w0, 2.30 * Real.fromInt w0)
          end
        else
          let
            val rate = Math.pi * Math.sqrt (1.0 - 1.0 / sigma) / Math.ln 10.0
            val w0 = Int.min (18, Int.max (2, Real.ceil (d / rate) + 2))
            val beta0 = 0.976 * Math.pi * (1.0 - 0.5 / sigma) * Real.fromInt w0
          in
            (w0, beta0)
          end
    in
      (w, beta)
    end

  val defaultConfig : config = {
    tol = 1.0e~9,
    sign = PosI,
    upsampFac = 2.0,
    limits = FftError.defaultLimits
  }

  fun configWithTol (tol : real) : config =
    let
      val () = validateTol ("Nufft.configWithTol", tol)
    in
      {
        tol = tol,
        sign = PosI,
        upsampFac = 2.0,
        limits = FftError.defaultLimits
      }
    end

  (* ---- ES Kernel & Deconvolution Helpers ---- *)

  fun esKernel (beta : real, z : real) : real =
    let
      val z2 = z * z
    in
      if z2 >= 1.0 then
        if Real.abs z <= 1.0 then Math.exp (~beta) else 0.0
      else
        Math.exp (beta * (Math.sqrt (1.0 - z2) - 1.0))
    end

  fun makeGlPsiWeights (beta : real) : RealVector.vector =
    RealVector.tabulate (32, fn q =>
      let
        val z = RealVector.sub (glSinNodes, q)
        val wt = RealVector.sub (glTrigWeights, q)
      in
        wt * esKernel (beta, z)
      end)

  fun hatPsiAt (glPsi : RealVector.vector, xi : real) : real =
    let
      fun lp (q, acc) =
        if q >= 32 then acc
        else
          let
            val z = RealVector.sub (glSinNodes, q)
            val wPsi = RealVector.sub (glPsi, q)
          in
            lp (q + 1, acc + wPsi * Math.cos (xi * z))
          end
    in
      lp (0, 0.0)
    end

  fun computeInvDeconv1d (w : int, glPsi : RealVector.vector, n : int, nf : int) : RealVector.vector =
    let
      val alpha = Math.pi * Real.fromInt w / Real.fromInt nf
      val halfW = 0.5 * Real.fromInt w
      val nHalf = n div 2
    in
      RealVector.tabulate (n, fn ix =>
        let
          val k = ix - nHalf
          val xi = Real.fromInt k * alpha
          val d = halfW * hatPsiAt (glPsi, xi)
        in
          1.0 / d
        end)
    end

  fun wrapTwoPi (x : real) : real =
    let
      val q = Real.realFloor (x / twoPi)
      val r = x - q * twoPi
    in
      if r < 0.0 then
        let val r' = r + twoPi
        in if r' >= twoPi then 0.0 else r' end
      else if r >= twoPi then
        let val r' = r - twoPi
        in if r' >= twoPi then 0.0 else r' end
      else r
    end

  (* ---- Resource Limit & Input Validation ---- *)

  fun checkGridProdInf (ctx : string, lim : FftError.limits, dims : int list) : int =
    let
      val prodInf =
        List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) dims
      val () =
        if IntInf.> (prodInf, #maxNufftGrid lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "NUFFT grid size " ^ IntInf.toString prodInf ^ " exceeds maxNufftGrid ("
            ^ IntInf.toString (#maxNufftGrid lim) ^ ")")
        else ()
      val () =
        if IntInf.> (prodInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "NUFFT grid size " ^ IntInf.toString prodInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else ()
      val () =
        if IntInf.> (prodInf, maxRealArrCplxInf) orelse IntInf.> (prodInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "NUFFT grid size " ^ IntInf.toString prodInf ^ " exceeds buffer capacity")
        else ()
    in
      IntInf.toInt prodInf
    end

  fun checkOutputElems (ctx : string, lim : FftError.limits, shp : int list) : int =
    let
      val prodInf =
        List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp
      val () =
        if IntInf.> (prodInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "output element count " ^ IntInf.toString prodInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else ()
      val () =
        if IntInf.> (prodInf, maxRealVecCplxInf) orelse IntInf.> (prodInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "output element count " ^ IntInf.toString prodInf ^ " exceeds buffer capacity")
        else ()
    in
      IntInf.toInt prodInf
    end

  fun validateFiniteRealVec (ctx : string, name : string, v : RealVector.vector) : unit =
    let
      val len = RealVector.length v
      fun lp i =
        if i >= len then ()
        else if Real.isFinite (RealVector.sub (v, i)) then lp (i + 1)
        else
          FftError.fail (FftError.NonFiniteInput, ctx,
            "non-finite value (NaN or Inf) in " ^ name ^ " at index " ^ Int.toString i)
    in
      lp 0
    end

  fun extractCoord1d (ctx : string, name : string, t : Tensor.f64) : RealVector.vector =
    if Tensor.rank t <> 1 then
      FftError.fail (FftError.InvalidShape, ctx,
        "coordinate tensor " ^ name ^ " must be 1-D, got rank " ^ Int.toString (Tensor.rank t))
    else
      let
        val v = Tensor.toRealVector t
        val () = validateFiniteRealVec (ctx, name, v)
      in
        v
      end

  fun extractBatchComplex (ctx : string, name : string, trailingDims : int list, t : Tensor.c128)
      : int list * int * int * RealVector.vector =
    let
      val shp = Tensor.shape t
      val rk = List.length shp
      val tLen = List.length trailingDims
    in
      if rk < tLen then
        FftError.fail (FftError.InvalidShape, ctx,
          name ^ " rank " ^ Int.toString rk ^ " is less than required " ^ Int.toString tLen)
      else
        let
          val bRank = rk - tLen
          val batchShape = List.take (shp, bRank)
          val actualTrailing = List.drop (shp, bRank)
          val () =
            if actualTrailing <> trailingDims then
              FftError.fail (FftError.ShapeMismatch, ctx,
                name ^ " trailing shape does not match expected dimensions")
            else ()
          val batchElems = List.foldl (op * ) 1 batchShape
          val trailingElems = List.foldl (op * ) 1 trailingDims
          val v = Tensor.toComplex128RealVector t
          val () = validateFiniteRealVec (ctx, name, v)
        in
          (batchShape, batchElems, trailingElems, v)
        end
    end

  fun inferModeDims (ctx : string, dimCount : int, f : Tensor.c128)
      : int list * int * int list * RealVector.vector =
    let
      val shp = Tensor.shape f
      val rk = List.length shp
    in
      if rk < dimCount then
        FftError.fail (FftError.InvalidShape, ctx,
          "uniform mode tensor f must have rank >= " ^ Int.toString dimCount
          ^ ", got rank " ^ Int.toString rk)
      else
        let
          val bRank = rk - dimCount
          val batchShape = List.take (shp, bRank)
          val modeDims = List.drop (shp, bRank)
          val () =
            List.app (fn n =>
              if n <= 0 then
                FftError.fail (FftError.InvalidLength, ctx,
                  "mode grid dimension must be positive, got " ^ Int.toString n)
              else ()) modeDims
          val batchElems = List.foldl (op * ) 1 batchShape
          val v = Tensor.toComplex128RealVector f
          val () = validateFiniteRealVec (ctx, "f", v)
        in
          (batchShape, batchElems, modeDims, v)
        end
    end

  fun chooseOversampledSize (ctx : string, lim : FftError.limits, sigma : real, w : int, n : int) : int =
    if n <= 0 then
      FftError.fail (FftError.InvalidLength, ctx,
        "mode count n must be positive, got " ^ Int.toString n)
    else
      let
        val maxAllowedInf =
          IntInf.min (#maxNufftGrid lim, IntInf.min (#maxElements lim, maxRealArrCplxInf))
        val maxAllowedReal = Real.fromLargeInt maxAllowedInf
        val minSize = 2 * w
        val rawReal = Real.realCeil (sigma * Real.fromInt n)
        val rawReal' = Real.max (Real.fromInt minSize, rawReal)
        val () =
          if rawReal' > maxAllowedReal orelse rawReal' > Real.fromLargeInt maxIntInf then
            FftError.fail (FftError.LimitExceeded, ctx,
              "oversampled grid dimension " ^ Real.toString rawReal' ^ " exceeds resource limits")
          else ()
        val raw = Real.ceil rawReal'
        val nf = FftPlan.nextFastLen raw
        val nfInf = IntInf.fromInt nf
        val () =
          if IntInf.> (nfInf, maxAllowedInf) then
            FftError.fail (FftError.LimitExceeded, ctx,
              "oversampled grid dimension " ^ Int.toString nf ^ " exceeds resource limits")
          else ()
      in
        nf
      end

  (* ---- Coordinate Precomputation for Spreading / Interpolation ---- *)

  datatype spread_coords =
      Cached of {g0 : int vector, weights : RealVector.vector}
    | OnTheFly of RealVector.vector

  fun buildSpreadCoords (lim : FftError.limits, dimCount : int,
                         coords : RealVector.vector, nf : int, w : int, beta : real)
      : spread_coords =
    let
      val m = RealVector.length coords
      val stride = w + 1
      val bytesInf =
        IntInf.* (IntInf.fromInt m, IntInf.fromInt (stride * 8 * dimCount))
      val fitsCache =
        IntInf.<= (bytesInf, #maxPlanBytes lim)
        andalso IntInf.<= (IntInf.* (IntInf.fromInt m, IntInf.fromInt stride), IntInf.fromInt RealVector.maxLen)
    in
      if not fitsCache then OnTheFly coords
      else
        let
          val halfW = 0.5 * Real.fromInt w
          val invHalfW = 1.0 / halfW
          val h = twoPi / Real.fromInt nf
          val nfReal = Real.fromInt nf
          val g0Arr = Array.array (m, 0)
          val wArr = RealArray.array (m * stride, 0.0)
          fun lp j =
            if j >= m then ()
            else
              let
                val xm = wrapTwoPi (RealVector.sub (coords, j))
                val xi0 = xm / h
                val xi = if xi0 >= nfReal then xi0 - nfReal else xi0
                val gStart = Real.ceil (xi - halfW)
                val g0 = gStart mod nf
                val () = Array.update (g0Arr, j, g0)
                val base = j * stride
                fun fillOff off =
                  if off > w then ()
                  else
                    let
                      val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                      val wt =
                        if Real.abs z <= 1.0 then esKernel (beta, z) else 0.0
                    in
                      RealArray.update (wArr, base + off, wt);
                      fillOff (off + 1)
                    end
              in
                fillOff 0;
                lp (j + 1)
              end
          val () = lp 0
        in
          Cached {g0 = Array.vector g0Arr, weights = RealArray.vector wArr}
        end
    end

  fun zeroRealArr (arr : RealArray.array, len : int) : unit =
    let
      fun lp i = if i >= len then () else (RealArray.update (arr, i, 0.0); lp (i + 1))
    in
      lp 0
    end

  (* ---- Plan Types ---- *)

  datatype plan1d = Plan1D of {
    limits : FftError.limits,
    forward : bool,
    w : int,
    beta : real,
    m : int,
    n : int,
    nf : int,
    fftPlan : FftPlan.c128_plan,
    invDeconv : RealVector.vector,
    scX : spread_coords
  }

  datatype plan2d = Plan2D of {
    limits : FftError.limits,
    forward : bool,
    w : int,
    beta : real,
    m : int,
    nx : int,
    ny : int,
    nfx : int,
    nfy : int,
    fftPlanX : FftPlan.c128_plan,
    fftPlanY : FftPlan.c128_plan,
    invDeconvX : RealVector.vector,
    invDeconvY : RealVector.vector,
    scX : spread_coords,
    scY : spread_coords
  }

  datatype plan3d = Plan3D of {
    limits : FftError.limits,
    forward : bool,
    w : int,
    beta : real,
    m : int,
    nx : int,
    ny : int,
    nz : int,
    nfx : int,
    nfy : int,
    nfz : int,
    fftPlanX : FftPlan.c128_plan,
    fftPlanY : FftPlan.c128_plan,
    fftPlanZ : FftPlan.c128_plan,
    invDeconvX : RealVector.vector,
    invDeconvY : RealVector.vector,
    invDeconvZ : RealVector.vector,
    scX : spread_coords,
    scY : spread_coords,
    scZ : spread_coords
  }

  (* ---- Plan Constructors ---- *)

  fun makePlan1d (cfg : config) {x : Tensor.f64, n : int} : plan1d =
    let
      val ctx = "Nufft.makePlan1d"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val nf = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, n)
      val _ = checkGridProdInf (ctx, lim, [nf])
      val fftPlan = FftPlan.planC128WithLimits lim nf
      val glPsi = makeGlPsiWeights beta
      val invDeconv = computeInvDeconv1d (w, glPsi, n, nf)
      val scX = buildSpreadCoords (lim, 1, xv, nf, w, beta)
    in
      Plan1D {
        limits = lim,
        forward = (#sign cfg = NegI),
        w = w,
        beta = beta,
        m = RealVector.length xv,
        n = n,
        nf = nf,
        fftPlan = fftPlan,
        invDeconv = invDeconv,
        scX = scX
      }
    end

  fun makePlan2d (cfg : config) {x : Tensor.f64, y : Tensor.f64, nx : int, ny : int} : plan2d =
    let
      val ctx = "Nufft.makePlan2d"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val yv = extractCoord1d (ctx, "y", y)
      val m = RealVector.length xv
      val () =
        if RealVector.length yv <> m then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "x (length " ^ Int.toString m ^ ") and y (length "
            ^ Int.toString (RealVector.length yv) ^ ") must have equal length")
        else ()
      val nfx = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, nx)
      val nfy = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, ny)
      val _ = checkGridProdInf (ctx, lim, [nfx, nfy])
      val fftPlanX = FftPlan.planC128WithLimits lim nfx
      val fftPlanY = FftPlan.planC128WithLimits lim nfy
      val glPsi = makeGlPsiWeights beta
      val invDeconvX = computeInvDeconv1d (w, glPsi, nx, nfx)
      val invDeconvY = computeInvDeconv1d (w, glPsi, ny, nfy)
      val scX = buildSpreadCoords (lim, 2, xv, nfx, w, beta)
      val scY = buildSpreadCoords (lim, 2, yv, nfy, w, beta)
    in
      Plan2D {
        limits = lim,
        forward = (#sign cfg = NegI),
        w = w,
        beta = beta,
        m = m,
        nx = nx,
        ny = ny,
        nfx = nfx,
        nfy = nfy,
        fftPlanX = fftPlanX,
        fftPlanY = fftPlanY,
        invDeconvX = invDeconvX,
        invDeconvY = invDeconvY,
        scX = scX,
        scY = scY
      }
    end

  fun makePlan3d (cfg : config)
                 {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, nx : int, ny : int, nz : int} : plan3d =
    let
      val ctx = "Nufft.makePlan3d"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val yv = extractCoord1d (ctx, "y", y)
      val zv = extractCoord1d (ctx, "z", z)
      val m = RealVector.length xv
      val () =
        if RealVector.length yv <> m orelse RealVector.length zv <> m then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "x, y, and z coordinate tensors must have equal length")
        else ()
      val nfx = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, nx)
      val nfy = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, ny)
      val nfz = chooseOversampledSize (ctx, lim, #upsampFac cfg, w, nz)
      val _ = checkGridProdInf (ctx, lim, [nfx, nfy, nfz])
      val fftPlanX = FftPlan.planC128WithLimits lim nfx
      val fftPlanY = FftPlan.planC128WithLimits lim nfy
      val fftPlanZ = FftPlan.planC128WithLimits lim nfz
      val glPsi = makeGlPsiWeights beta
      val invDeconvX = computeInvDeconv1d (w, glPsi, nx, nfx)
      val invDeconvY = computeInvDeconv1d (w, glPsi, ny, nfy)
      val invDeconvZ = computeInvDeconv1d (w, glPsi, nz, nfz)
      val scX = buildSpreadCoords (lim, 3, xv, nfx, w, beta)
      val scY = buildSpreadCoords (lim, 3, yv, nfy, w, beta)
      val scZ = buildSpreadCoords (lim, 3, zv, nfz, w, beta)
    in
      Plan3D {
        limits = lim,
        forward = (#sign cfg = NegI),
        w = w,
        beta = beta,
        m = m,
        nx = nx,
        ny = ny,
        nz = nz,
        nfx = nfx,
        nfy = nfy,
        nfz = nfz,
        fftPlanX = fftPlanX,
        fftPlanY = fftPlanY,
        fftPlanZ = fftPlanZ,
        invDeconvX = invDeconvX,
        invDeconvY = invDeconvY,
        invDeconvZ = invDeconvZ,
        scX = scX,
        scY = scY,
        scZ = scZ
      }
    end

  (* ---- 1-D Spread / Interp Helpers ---- *)

  fun spread1d (sc : spread_coords, nf : int, w : int, beta : real,
                srcVec : RealVector.vector, srcBase : int, m : int,
                grid : RealArray.array) : unit =
    let
      val stride = w + 1
    in
      case sc of
        Cached {g0, weights} =>
          let
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val gStart0 = Vector.sub (g0, j)
                  val wBase = j * stride
                  fun inner off =
                    if off > w then ()
                    else
                      let
                        val wt = RealVector.sub (weights, wBase + off)
                      in
                        if Real.== (wt, 0.0) then inner (off + 1)
                        else
                          let
                            val raw = gStart0 + off
                            val g = if raw >= nf then raw - nf else raw
                            val p = 2 * g
                          in
                            RealArray.update (grid, p, RealArray.sub (grid, p) + cjRe * wt);
                            RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cjIm * wt);
                            inner (off + 1)
                          end
                      end
                in
                  inner 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
      | OnTheFly coords =>
          let
            val halfW = 0.5 * Real.fromInt w
            val invHalfW = 1.0 / halfW
            val h = twoPi / Real.fromInt nf
            val nfReal = Real.fromInt nf
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val xm = wrapTwoPi (RealVector.sub (coords, j))
                  val xi0 = xm / h
                  val xi = if xi0 >= nfReal then xi0 - nfReal else xi0
                  val gStart = Real.ceil (xi - halfW)
                  val gStart0 = gStart mod nf
                  fun inner off =
                    if off > w then ()
                    else
                      let
                        val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                      in
                        if Real.abs z <= 1.0 then
                          let
                            val wt = esKernel (beta, z)
                            val raw = gStart0 + off
                            val g = if raw >= nf then raw - nf else raw
                            val p = 2 * g
                          in
                            RealArray.update (grid, p, RealArray.sub (grid, p) + cjRe * wt);
                            RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cjIm * wt);
                            inner (off + 1)
                          end
                        else inner (off + 1)
                      end
                in
                  inner 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  fun interp1d (sc : spread_coords, nf : int, w : int, beta : real,
                grid : RealArray.array,
                dstArr : RealArray.array, dstBase : int, m : int) : unit =
    let
      val stride = w + 1
    in
      case sc of
        Cached {g0, weights} =>
          let
            fun lp j =
              if j >= m then ()
              else
                let
                  val gStart0 = Vector.sub (g0, j)
                  val wBase = j * stride
                  fun inner (off, accRe, accIm) =
                    if off > w then (accRe, accIm)
                    else
                      let
                        val wt = RealVector.sub (weights, wBase + off)
                      in
                        if Real.== (wt, 0.0) then inner (off + 1, accRe, accIm)
                        else
                          let
                            val raw = gStart0 + off
                            val g = if raw >= nf then raw - nf else raw
                            val p = 2 * g
                          in
                            inner (off + 1,
                                   accRe + RealArray.sub (grid, p) * wt,
                                   accIm + RealArray.sub (grid, p + 1) * wt)
                          end
                      end
                  val (re, im) = inner (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
      | OnTheFly coords =>
          let
            val halfW = 0.5 * Real.fromInt w
            val invHalfW = 1.0 / halfW
            val h = twoPi / Real.fromInt nf
            val nfReal = Real.fromInt nf
            fun lp j =
              if j >= m then ()
              else
                let
                  val xm = wrapTwoPi (RealVector.sub (coords, j))
                  val xi0 = xm / h
                  val xi = if xi0 >= nfReal then xi0 - nfReal else xi0
                  val gStart = Real.ceil (xi - halfW)
                  val gStart0 = gStart mod nf
                  fun inner (off, accRe, accIm) =
                    if off > w then (accRe, accIm)
                    else
                      let
                        val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                      in
                        if Real.abs z <= 1.0 then
                          let
                            val wt = esKernel (beta, z)
                            val raw = gStart0 + off
                            val g = if raw >= nf then raw - nf else raw
                            val p = 2 * g
                          in
                            inner (off + 1,
                                   accRe + RealArray.sub (grid, p) * wt,
                                   accIm + RealArray.sub (grid, p + 1) * wt)
                          end
                        else inner (off + 1, accRe, accIm)
                      end
                  val (re, im) = inner (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  (* ---- Multi-D Grid FFT Helpers (Unnormalized) ---- *)

  fun fft2dGrid (planX : FftPlan.c128_plan, scX : FftPlan.c128_scratch, nfx : int,
                 planY : FftPlan.c128_plan, scY : FftPlan.c128_scratch, nfy : int,
                 forward : bool, grid : RealArray.array,
                 lineX : RealArray.array, lineY : RealArray.array) : unit =
    let
      val execOpts = {forward = forward, norm = FftPlan.Unnormalized}
      fun copySlice (src, sOff, dst, dOff, len) =
        let
          fun lp i =
            if i >= len then ()
            else (RealArray.update (dst, dOff + i, RealArray.sub (src, sOff + i)); lp (i + 1))
        in
          lp 0
        end
      fun runRows gx =
        if gx >= nfx then ()
        else
          let
            val rowOff = 2 * gx * nfy
          in
            copySlice (grid, rowOff, lineY, 0, 2 * nfy);
            FftPlan.execC128InPlace (planY, scY) execOpts lineY;
            copySlice (lineY, 0, grid, rowOff, 2 * nfy);
            runRows (gx + 1)
          end
      fun runCols gy =
        if gy >= nfy then ()
        else
          let
            fun gather gx =
              if gx >= nfx then ()
              else
                let
                  val p = 2 * (gx * nfy + gy)
                in
                  RealArray.update (lineX, 2 * gx, RealArray.sub (grid, p));
                  RealArray.update (lineX, 2 * gx + 1, RealArray.sub (grid, p + 1));
                  gather (gx + 1)
                end
            fun scatter gx =
              if gx >= nfx then ()
              else
                let
                  val p = 2 * (gx * nfy + gy)
                in
                  RealArray.update (grid, p, RealArray.sub (lineX, 2 * gx));
                  RealArray.update (grid, p + 1, RealArray.sub (lineX, 2 * gx + 1));
                  scatter (gx + 1)
                end
          in
            gather 0;
            FftPlan.execC128InPlace (planX, scX) execOpts lineX;
            scatter 0;
            runCols (gy + 1)
          end
    in
      runRows 0;
      runCols 0
    end

  fun fft3dGrid (planX : FftPlan.c128_plan, scX : FftPlan.c128_scratch, nfx : int,
                 planY : FftPlan.c128_plan, scY : FftPlan.c128_scratch, nfy : int,
                 planZ : FftPlan.c128_plan, scZ : FftPlan.c128_scratch, nfz : int,
                 forward : bool, grid : RealArray.array,
                 lineX : RealArray.array, lineY : RealArray.array, lineZ : RealArray.array) : unit =
    let
      val execOpts = {forward = forward, norm = FftPlan.Unnormalized}
      val nfyz = nfy * nfz
      val nxy = nfx * nfy
      fun copySlice (src, sOff, dst, dOff, len) =
        let
          fun lp i =
            if i >= len then ()
            else (RealArray.update (dst, dOff + i, RealArray.sub (src, sOff + i)); lp (i + 1))
        in
          lp 0
        end
      fun runZ idx =
        if idx >= nxy then ()
        else
          let
            val zOff = 2 * idx * nfz
          in
            copySlice (grid, zOff, lineZ, 0, 2 * nfz);
            FftPlan.execC128InPlace (planZ, scZ) execOpts lineZ;
            copySlice (lineZ, 0, grid, zOff, 2 * nfz);
            runZ (idx + 1)
          end
      fun runY gx =
        if gx >= nfx then ()
        else
          let
            val xOff = gx * nfyz
            fun loopZ gz =
              if gz >= nfz then ()
              else
                let
                  fun gather gy =
                    if gy >= nfy then ()
                    else
                      let
                        val p = 2 * (xOff + gy * nfz + gz)
                      in
                        RealArray.update (lineY, 2 * gy, RealArray.sub (grid, p));
                        RealArray.update (lineY, 2 * gy + 1, RealArray.sub (grid, p + 1));
                        gather (gy + 1)
                      end
                  fun scatter gy =
                    if gy >= nfy then ()
                    else
                      let
                        val p = 2 * (xOff + gy * nfz + gz)
                      in
                        RealArray.update (grid, p, RealArray.sub (lineY, 2 * gy));
                        RealArray.update (grid, p + 1, RealArray.sub (lineY, 2 * gy + 1));
                        scatter (gy + 1)
                      end
                in
                  gather 0;
                  FftPlan.execC128InPlace (planY, scY) execOpts lineY;
                  scatter 0;
                  loopZ (gz + 1)
                end
          in
            loopZ 0;
            runY (gx + 1)
          end
      fun runX yz =
        if yz >= nfyz then ()
        else
          let
            fun gather gx =
              if gx >= nfx then ()
              else
                let
                  val p = 2 * (gx * nfyz + yz)
                in
                  RealArray.update (lineX, 2 * gx, RealArray.sub (grid, p));
                  RealArray.update (lineX, 2 * gx + 1, RealArray.sub (grid, p + 1));
                  gather (gx + 1)
                end
            fun scatter gx =
              if gx >= nfx then ()
              else
                let
                  val p = 2 * (gx * nfyz + yz)
                in
                  RealArray.update (grid, p, RealArray.sub (lineX, 2 * gx));
                  RealArray.update (grid, p + 1, RealArray.sub (lineX, 2 * gx + 1));
                  scatter (gx + 1)
                end
          in
            gather 0;
            FftPlan.execC128InPlace (planX, scX) execOpts lineX;
            scatter 0;
            runX (yz + 1)
          end
    in
      runZ 0;
      runY 0;
      runX 0
    end

  (* ---- Plan Execution (Type 1 and Type 2) ---- *)

  fun execPlan1d1 (Plan1D p : plan1d) (c : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan1d1"
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [#m p], c)
      val outShape = batchShape @ [#n p]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if #m p = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val n = #n p
          val nf = #nf p
          val nHalf = n div 2
          val invD = #invDeconv p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nf, 0.0)
          val sc = FftPlan.allocScratch (#fftPlan p)
          val execOpts = {forward = #forward p, norm = FftPlan.Unnormalized}
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * (#m p)
                val outBase = 2 * b * n
                val () = zeroRealArr (grid, 2 * nf)
                val () = spread1d (#scX p, nf, #w p, #beta p, cVec, cBase, #m p, grid)
                val () = FftPlan.execC128InPlace (#fftPlan p, sc) execOpts grid
                fun copyMode ix =
                  if ix >= n then ()
                  else
                    let
                      val k = ix - nHalf
                      val g = k mod nf
                      val d = RealVector.sub (invD, ix)
                    in
                      RealArray.update (outArr, outBase + 2 * ix, RealArray.sub (grid, 2 * g) * d);
                      RealArray.update (outArr, outBase + 2 * ix + 1, RealArray.sub (grid, 2 * g + 1) * d);
                      copyMode (ix + 1)
                    end
              in
                copyMode 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  fun execPlan1d2 (Plan1D p : plan1d) (f : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan1d2"
      val (batchShape, batchElems, _, fVec) = extractBatchComplex (ctx, "f", [#n p], f)
      val outShape = batchShape @ [#m p]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else
        let
          val n = #n p
          val nf = #nf p
          val nHalf = n div 2
          val invD = #invDeconv p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nf, 0.0)
          val sc = FftPlan.allocScratch (#fftPlan p)
          val execOpts = {forward = #forward p, norm = FftPlan.Unnormalized}
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val fBase = 2 * b * n
                val outBase = 2 * b * (#m p)
                val () = zeroRealArr (grid, 2 * nf)
                fun loadMode ix =
                  if ix >= n then ()
                  else
                    let
                      val k = ix - nHalf
                      val g = k mod nf
                      val d = RealVector.sub (invD, ix)
                    in
                      RealArray.update (grid, 2 * g, RealVector.sub (fVec, fBase + 2 * ix) * d);
                      RealArray.update (grid, 2 * g + 1, RealVector.sub (fVec, fBase + 2 * ix + 1) * d);
                      loadMode (ix + 1)
                    end
                val () = loadMode 0
                val () = FftPlan.execC128InPlace (#fftPlan p, sc) execOpts grid
                val () = interp1d (#scX p, nf, #w p, #beta p, grid, outArr, outBase, #m p)
              in
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  (* ---- 2-D Spread / Interp & Plan Execution ---- *)

  fun spread2d (scX : spread_coords, nfx : int,
                scY : spread_coords, nfy : int,
                w : int, beta : real,
                srcVec : RealVector.vector, srcBase : int, m : int,
                grid : RealArray.array) : unit =
    let
      val stride = w + 1
      val halfW = 0.5 * Real.fromInt w
      val invHalfW = 1.0 / halfW
      val hx = twoPi / Real.fromInt nfx
      val hy = twoPi / Real.fromInt nfy
      val nfxR = Real.fromInt nfx
      val nfyR = Real.fromInt nfy
      val tmpWx = RealArray.array (stride, 0.0)
      val tmpWy = RealArray.array (stride, 0.0)
      fun fillTemp (coords, h, nf, nfR, j, tmp) =
        let
          val xm = wrapTwoPi (RealVector.sub (coords, j))
          val xi0 = xm / h
          val xi = if xi0 >= nfR then xi0 - nfR else xi0
          val gStart = Real.ceil (xi - halfW)
          fun lp off =
            if off > w then ()
            else
              let
                val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                val wt = if Real.abs z <= 1.0 then esKernel (beta, z) else 0.0
              in
                RealArray.update (tmp, off, wt);
                lp (off + 1)
              end
        in
          lp 0;
          gStart mod nf
        end
    in
      case (scX, scY) of
        (Cached cx, Cached cy) =>
          let
            val g0X = #g0 cx
            val wX = #weights cx
            val g0Y = #g0 cy
            val wY = #weights cy
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val gx0 = Vector.sub (g0X, j)
                  val gy0 = Vector.sub (g0Y, j)
                  val bX = j * stride
                  val bY = j * stride
                  fun loopX ox =
                    if ox > w then ()
                    else
                      let
                        val wx = RealVector.sub (wX, bX + ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val rowOff = gx * nfy
                            val cwxRe = cjRe * wx
                            val cwxIm = cjIm * wx
                            fun loopY oy =
                              if oy > w then ()
                              else
                                let
                                  val wy = RealVector.sub (wY, bY + oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val p = 2 * (rowOff + gy)
                                    in
                                      RealArray.update (grid, p, RealArray.sub (grid, p) + cwxRe * wy);
                                      RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cwxIm * wy);
                                      loopY (oy + 1)
                                    end
                                end
                          in
                            loopY 0;
                            loopX (ox + 1)
                          end
                      end
                in
                  loopX 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
      | _ =>
          let
            fun get1d (sc, coords, h, nf, nfR, j, tmp) =
              case sc of
                Cached {g0, weights} =>
                  let
                    val b = j * stride
                    fun cp off =
                      if off > w then ()
                      else (RealArray.update (tmp, off, RealVector.sub (weights, b + off)); cp (off + 1))
                  in
                    cp 0;
                    Vector.sub (g0, j)
                  end
              | OnTheFly cvec => fillTemp (cvec, h, nf, nfR, j, tmp)
            val dummy = RealVector.fromList []
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val gx0 = get1d (scX, dummy, hx, nfx, nfxR, j, tmpWx)
                  val gy0 = get1d (scY, dummy, hy, nfy, nfyR, j, tmpWy)
                  fun loopX ox =
                    if ox > w then ()
                    else
                      let
                        val wx = RealArray.sub (tmpWx, ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val rowOff = gx * nfy
                            val cwxRe = cjRe * wx
                            val cwxIm = cjIm * wx
                            fun loopY oy =
                              if oy > w then ()
                              else
                                let
                                  val wy = RealArray.sub (tmpWy, oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val p = 2 * (rowOff + gy)
                                    in
                                      RealArray.update (grid, p, RealArray.sub (grid, p) + cwxRe * wy);
                                      RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cwxIm * wy);
                                      loopY (oy + 1)
                                    end
                                end
                          in
                            loopY 0;
                            loopX (ox + 1)
                          end
                      end
                in
                  loopX 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  fun interp2d (scX : spread_coords, nfx : int,
                scY : spread_coords, nfy : int,
                w : int, beta : real,
                grid : RealArray.array,
                dstArr : RealArray.array, dstBase : int, m : int) : unit =
    let
      val stride = w + 1
      val halfW = 0.5 * Real.fromInt w
      val invHalfW = 1.0 / halfW
      val hx = twoPi / Real.fromInt nfx
      val hy = twoPi / Real.fromInt nfy
      val nfxR = Real.fromInt nfx
      val nfyR = Real.fromInt nfy
      val tmpWx = RealArray.array (stride, 0.0)
      val tmpWy = RealArray.array (stride, 0.0)
      fun fillTemp (coords, h, nf, nfR, j, tmp) =
        let
          val xm = wrapTwoPi (RealVector.sub (coords, j))
          val xi0 = xm / h
          val xi = if xi0 >= nfR then xi0 - nfR else xi0
          val gStart = Real.ceil (xi - halfW)
          fun lp off =
            if off > w then ()
            else
              let
                val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                val wt = if Real.abs z <= 1.0 then esKernel (beta, z) else 0.0
              in
                RealArray.update (tmp, off, wt);
                lp (off + 1)
              end
        in
          lp 0;
          gStart mod nf
        end
    in
      case (scX, scY) of
        (Cached cx, Cached cy) =>
          let
            val g0X = #g0 cx
            val wX = #weights cx
            val g0Y = #g0 cy
            val wY = #weights cy
            fun lp j =
              if j >= m then ()
              else
                let
                  val gx0 = Vector.sub (g0X, j)
                  val gy0 = Vector.sub (g0Y, j)
                  val bX = j * stride
                  val bY = j * stride
                  fun loopX (ox, sumRe, sumIm) =
                    if ox > w then (sumRe, sumIm)
                    else
                      let
                        val wx = RealVector.sub (wX, bX + ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1, sumRe, sumIm)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val rowOff = gx * nfy
                            fun loopY (oy, yRe, yIm) =
                              if oy > w then (yRe, yIm)
                              else
                                let
                                  val wy = RealVector.sub (wY, bY + oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1, yRe, yIm)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val p = 2 * (rowOff + gy)
                                    in
                                      loopY (oy + 1,
                                             yRe + RealArray.sub (grid, p) * wy,
                                             yIm + RealArray.sub (grid, p + 1) * wy)
                                    end
                                end
                            val (yRe, yIm) = loopY (0, 0.0, 0.0)
                          in
                            loopX (ox + 1, sumRe + wx * yRe, sumIm + wx * yIm)
                          end
                      end
                  val (re, im) = loopX (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
      | _ =>
          let
            fun get1d (sc, h, nf, nfR, j, tmp) =
              case sc of
                Cached {g0, weights} =>
                  let
                    val b = j * stride
                    fun cp off =
                      if off > w then ()
                      else (RealArray.update (tmp, off, RealVector.sub (weights, b + off)); cp (off + 1))
                  in
                    cp 0;
                    Vector.sub (g0, j)
                  end
              | OnTheFly cvec => fillTemp (cvec, h, nf, nfR, j, tmp)
            fun lp j =
              if j >= m then ()
              else
                let
                  val gx0 = get1d (scX, hx, nfx, nfxR, j, tmpWx)
                  val gy0 = get1d (scY, hy, nfy, nfyR, j, tmpWy)
                  fun loopX (ox, sumRe, sumIm) =
                    if ox > w then (sumRe, sumIm)
                    else
                      let
                        val wx = RealArray.sub (tmpWx, ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1, sumRe, sumIm)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val rowOff = gx * nfy
                            fun loopY (oy, yRe, yIm) =
                              if oy > w then (yRe, yIm)
                              else
                                let
                                  val wy = RealArray.sub (tmpWy, oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1, yRe, yIm)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val p = 2 * (rowOff + gy)
                                    in
                                      loopY (oy + 1,
                                             yRe + RealArray.sub (grid, p) * wy,
                                             yIm + RealArray.sub (grid, p + 1) * wy)
                                    end
                                end
                            val (yRe, yIm) = loopY (0, 0.0, 0.0)
                          in
                            loopX (ox + 1, sumRe + wx * yRe, sumIm + wx * yIm)
                          end
                      end
                  val (re, im) = loopX (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  fun execPlan2d1 (Plan2D p : plan2d) (c : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan2d1"
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [#m p], c)
      val nx = #nx p
      val ny = #ny p
      val outShape = batchShape @ [nx, ny]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if #m p = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val nfx = #nfx p
          val nfy = #nfy p
          val nfTotal = nfx * nfy
          val nxHalf = nx div 2
          val nyHalf = ny div 2
          val invDx = #invDeconvX p
          val invDy = #invDeconvY p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val scX = FftPlan.allocScratch (#fftPlanX p)
          val scY = FftPlan.allocScratch (#fftPlanY p)
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val nxy = nx * ny
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * (#m p)
                val outBase = 2 * b * nxy
                val () = zeroRealArr (grid, 2 * nfTotal)
                val () = spread2d (#scX p, nfx, #scY p, nfy, #w p, #beta p, cVec, cBase, #m p, grid)
                val () = fft2dGrid (#fftPlanX p, scX, nfx, #fftPlanY p, scY, nfy,
                                    #forward p, grid, lineX, lineY)
                fun loopX ix =
                  if ix >= nx then ()
                  else
                    let
                      val gx = (ix - nxHalf) mod nfx
                      val dx = RealVector.sub (invDx, ix)
                      val gRow = gx * nfy
                      val oRow = outBase + 2 * ix * ny
                      fun loopY iy =
                        if iy >= ny then ()
                        else
                          let
                            val gy = (iy - nyHalf) mod nfy
                            val d = dx * RealVector.sub (invDy, iy)
                            val gp = 2 * (gRow + gy)
                            val op_ = oRow + 2 * iy
                          in
                            RealArray.update (outArr, op_, RealArray.sub (grid, gp) * d);
                            RealArray.update (outArr, op_ + 1, RealArray.sub (grid, gp + 1) * d);
                            loopY (iy + 1)
                          end
                    in
                      loopY 0;
                      loopX (ix + 1)
                    end
              in
                loopX 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  fun execPlan2d2 (Plan2D p : plan2d) (f : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan2d2"
      val nx = #nx p
      val ny = #ny p
      val (batchShape, batchElems, _, fVec) = extractBatchComplex (ctx, "f", [nx, ny], f)
      val outShape = batchShape @ [#m p]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else
        let
          val nfx = #nfx p
          val nfy = #nfy p
          val nfTotal = nfx * nfy
          val nxHalf = nx div 2
          val nyHalf = ny div 2
          val invDx = #invDeconvX p
          val invDy = #invDeconvY p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val scX = FftPlan.allocScratch (#fftPlanX p)
          val scY = FftPlan.allocScratch (#fftPlanY p)
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val nxy = nx * ny
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val fBase = 2 * b * nxy
                val outBase = 2 * b * (#m p)
                val () = zeroRealArr (grid, 2 * nfTotal)
                fun loopX ix =
                  if ix >= nx then ()
                  else
                    let
                      val gx = (ix - nxHalf) mod nfx
                      val dx = RealVector.sub (invDx, ix)
                      val gRow = gx * nfy
                      val fRow = fBase + 2 * ix * ny
                      fun loopY iy =
                        if iy >= ny then ()
                        else
                          let
                            val gy = (iy - nyHalf) mod nfy
                            val d = dx * RealVector.sub (invDy, iy)
                            val gp = 2 * (gRow + gy)
                            val fp = fRow + 2 * iy
                          in
                            RealArray.update (grid, gp, RealVector.sub (fVec, fp) * d);
                            RealArray.update (grid, gp + 1, RealVector.sub (fVec, fp + 1) * d);
                            loopY (iy + 1)
                          end
                    in
                      loopY 0;
                      loopX (ix + 1)
                    end
                val () = loopX 0
                val () = fft2dGrid (#fftPlanX p, scX, nfx, #fftPlanY p, scY, nfy,
                                    #forward p, grid, lineX, lineY)
                val () = interp2d (#scX p, nfx, #scY p, nfy, #w p, #beta p, grid, outArr, outBase, #m p)
              in
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  (* ---- 3-D Spread / Interp & Plan Execution ---- *)

  fun fillTemp1d (sc : spread_coords, h : real, nf : int, w : int, beta : real,
                  j : int, tmp : RealArray.array) : int =
    case sc of
      Cached {g0, weights} =>
        let
          val stride = w + 1
          val b = j * stride
          fun cp off =
            if off > w then ()
            else (RealArray.update (tmp, off, RealVector.sub (weights, b + off)); cp (off + 1))
        in
          cp 0;
          Vector.sub (g0, j)
        end
    | OnTheFly coords =>
        let
          val halfW = 0.5 * Real.fromInt w
          val invHalfW = 1.0 / halfW
          val nfR = Real.fromInt nf
          val xm = wrapTwoPi (RealVector.sub (coords, j))
          val xi0 = xm / h
          val xi = if xi0 >= nfR then xi0 - nfR else xi0
          val gStart = Real.ceil (xi - halfW)
          fun lp off =
            if off > w then ()
            else
              let
                val z = (Real.fromInt (gStart + off) - xi) * invHalfW
                val wt = if Real.abs z <= 1.0 then esKernel (beta, z) else 0.0
              in
                RealArray.update (tmp, off, wt);
                lp (off + 1)
              end
        in
          lp 0;
          gStart mod nf
        end

  fun spread3d (scX : spread_coords, nfx : int,
                scY : spread_coords, nfy : int,
                scZ : spread_coords, nfz : int,
                w : int, beta : real,
                srcVec : RealVector.vector, srcBase : int, m : int,
                grid : RealArray.array) : unit =
    let
      val stride = w + 1
      val nfyz = nfy * nfz
      val hx = twoPi / Real.fromInt nfx
      val hy = twoPi / Real.fromInt nfy
      val hz = twoPi / Real.fromInt nfz
    in
      case (scX, scY, scZ) of
        (Cached cx, Cached cy, Cached cz) =>
          let
            val g0X = #g0 cx
            val wX = #weights cx
            val g0Y = #g0 cy
            val wY = #weights cy
            val g0Z = #g0 cz
            val wZ = #weights cz
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val gx0 = Vector.sub (g0X, j)
                  val gy0 = Vector.sub (g0Y, j)
                  val gz0 = Vector.sub (g0Z, j)
                  val b = j * stride
                  fun loopX ox =
                    if ox > w then ()
                    else
                      let
                        val wx = RealVector.sub (wX, b + ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val xOff = gx * nfyz
                            val cxRe = cjRe * wx
                            val cxIm = cjIm * wx
                            fun loopY oy =
                              if oy > w then ()
                              else
                                let
                                  val wy = RealVector.sub (wY, b + oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val xyOff = xOff + gy * nfz
                                      val cxyRe = cxRe * wy
                                      val cxyIm = cxIm * wy
                                      fun loopZ oz =
                                        if oz > w then ()
                                        else
                                          let
                                            val wz = RealVector.sub (wZ, b + oz)
                                          in
                                            if Real.== (wz, 0.0) then loopZ (oz + 1)
                                            else
                                              let
                                                val rawZ = gz0 + oz
                                                val gz = if rawZ >= nfz then rawZ - nfz else rawZ
                                                val p = 2 * (xyOff + gz)
                                              in
                                                RealArray.update (grid, p, RealArray.sub (grid, p) + cxyRe * wz);
                                                RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cxyIm * wz);
                                                loopZ (oz + 1)
                                              end
                                          end
                                    in
                                      loopZ 0;
                                      loopY (oy + 1)
                                    end
                                end
                          in
                            loopY 0;
                            loopX (ox + 1)
                          end
                      end
                in
                  loopX 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
      | _ =>
          let
            val tmpWx = RealArray.array (stride, 0.0)
            val tmpWy = RealArray.array (stride, 0.0)
            val tmpWz = RealArray.array (stride, 0.0)
            fun lp j =
              if j >= m then ()
              else
                let
                  val cjRe = RealVector.sub (srcVec, srcBase + 2 * j)
                  val cjIm = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                  val gx0 = fillTemp1d (scX, hx, nfx, w, beta, j, tmpWx)
                  val gy0 = fillTemp1d (scY, hy, nfy, w, beta, j, tmpWy)
                  val gz0 = fillTemp1d (scZ, hz, nfz, w, beta, j, tmpWz)
                  fun loopX ox =
                    if ox > w then ()
                    else
                      let
                        val wx = RealArray.sub (tmpWx, ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val xOff = gx * nfyz
                            val cxRe = cjRe * wx
                            val cxIm = cjIm * wx
                            fun loopY oy =
                              if oy > w then ()
                              else
                                let
                                  val wy = RealArray.sub (tmpWy, oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val xyOff = xOff + gy * nfz
                                      val cxyRe = cxRe * wy
                                      val cxyIm = cxIm * wy
                                      fun loopZ oz =
                                        if oz > w then ()
                                        else
                                          let
                                            val wz = RealArray.sub (tmpWz, oz)
                                          in
                                            if Real.== (wz, 0.0) then loopZ (oz + 1)
                                            else
                                              let
                                                val rawZ = gz0 + oz
                                                val gz = if rawZ >= nfz then rawZ - nfz else rawZ
                                                val p = 2 * (xyOff + gz)
                                              in
                                                RealArray.update (grid, p, RealArray.sub (grid, p) + cxyRe * wz);
                                                RealArray.update (grid, p + 1, RealArray.sub (grid, p + 1) + cxyIm * wz);
                                                loopZ (oz + 1)
                                              end
                                          end
                                    in
                                      loopZ 0;
                                      loopY (oy + 1)
                                    end
                                end
                          in
                            loopY 0;
                            loopX (ox + 1)
                          end
                      end
                in
                  loopX 0;
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  fun interp3d (scX : spread_coords, nfx : int,
                scY : spread_coords, nfy : int,
                scZ : spread_coords, nfz : int,
                w : int, beta : real,
                grid : RealArray.array,
                dstArr : RealArray.array, dstBase : int, m : int) : unit =
    let
      val stride = w + 1
      val nfyz = nfy * nfz
      val hx = twoPi / Real.fromInt nfx
      val hy = twoPi / Real.fromInt nfy
      val hz = twoPi / Real.fromInt nfz
    in
      case (scX, scY, scZ) of
        (Cached cx, Cached cy, Cached cz) =>
          let
            val g0X = #g0 cx
            val wX = #weights cx
            val g0Y = #g0 cy
            val wY = #weights cy
            val g0Z = #g0 cz
            val wZ = #weights cz
            fun lp j =
              if j >= m then ()
              else
                let
                  val gx0 = Vector.sub (g0X, j)
                  val gy0 = Vector.sub (g0Y, j)
                  val gz0 = Vector.sub (g0Z, j)
                  val b = j * stride
                  fun loopX (ox, sumXRe, sumXIm) =
                    if ox > w then (sumXRe, sumXIm)
                    else
                      let
                        val wx = RealVector.sub (wX, b + ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1, sumXRe, sumXIm)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val xOff = gx * nfyz
                            fun loopY (oy, sumYRe, sumYIm) =
                              if oy > w then (sumYRe, sumYIm)
                              else
                                let
                                  val wy = RealVector.sub (wY, b + oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1, sumYRe, sumYIm)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val xyOff = xOff + gy * nfz
                                      fun loopZ (oz, zRe, zIm) =
                                        if oz > w then (zRe, zIm)
                                        else
                                          let
                                            val wz = RealVector.sub (wZ, b + oz)
                                          in
                                            if Real.== (wz, 0.0) then loopZ (oz + 1, zRe, zIm)
                                            else
                                              let
                                                val rawZ = gz0 + oz
                                                val gz = if rawZ >= nfz then rawZ - nfz else rawZ
                                                val p = 2 * (xyOff + gz)
                                              in
                                                loopZ (oz + 1,
                                                       zRe + RealArray.sub (grid, p) * wz,
                                                       zIm + RealArray.sub (grid, p + 1) * wz)
                                              end
                                          end
                                      val (zRe, zIm) = loopZ (0, 0.0, 0.0)
                                    in
                                      loopY (oy + 1, sumYRe + wy * zRe, sumYIm + wy * zIm)
                                    end
                                end
                            val (yRe, yIm) = loopY (0, 0.0, 0.0)
                          in
                            loopX (ox + 1, sumXRe + wx * yRe, sumXIm + wx * yIm)
                          end
                      end
                  val (re, im) = loopX (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
      | _ =>
          let
            val tmpWx = RealArray.array (stride, 0.0)
            val tmpWy = RealArray.array (stride, 0.0)
            val tmpWz = RealArray.array (stride, 0.0)
            fun lp j =
              if j >= m then ()
              else
                let
                  val gx0 = fillTemp1d (scX, hx, nfx, w, beta, j, tmpWx)
                  val gy0 = fillTemp1d (scY, hy, nfy, w, beta, j, tmpWy)
                  val gz0 = fillTemp1d (scZ, hz, nfz, w, beta, j, tmpWz)
                  fun loopX (ox, sumXRe, sumXIm) =
                    if ox > w then (sumXRe, sumXIm)
                    else
                      let
                        val wx = RealArray.sub (tmpWx, ox)
                      in
                        if Real.== (wx, 0.0) then loopX (ox + 1, sumXRe, sumXIm)
                        else
                          let
                            val rawX = gx0 + ox
                            val gx = if rawX >= nfx then rawX - nfx else rawX
                            val xOff = gx * nfyz
                            fun loopY (oy, sumYRe, sumYIm) =
                              if oy > w then (sumYRe, sumYIm)
                              else
                                let
                                  val wy = RealArray.sub (tmpWy, oy)
                                in
                                  if Real.== (wy, 0.0) then loopY (oy + 1, sumYRe, sumYIm)
                                  else
                                    let
                                      val rawY = gy0 + oy
                                      val gy = if rawY >= nfy then rawY - nfy else rawY
                                      val xyOff = xOff + gy * nfz
                                      fun loopZ (oz, zRe, zIm) =
                                        if oz > w then (zRe, zIm)
                                        else
                                          let
                                            val wz = RealArray.sub (tmpWz, oz)
                                          in
                                            if Real.== (wz, 0.0) then loopZ (oz + 1, zRe, zIm)
                                            else
                                              let
                                                val rawZ = gz0 + oz
                                                val gz = if rawZ >= nfz then rawZ - nfz else rawZ
                                                val p = 2 * (xyOff + gz)
                                              in
                                                loopZ (oz + 1,
                                                       zRe + RealArray.sub (grid, p) * wz,
                                                       zIm + RealArray.sub (grid, p + 1) * wz)
                                              end
                                          end
                                      val (zRe, zIm) = loopZ (0, 0.0, 0.0)
                                    in
                                      loopY (oy + 1, sumYRe + wy * zRe, sumYIm + wy * zIm)
                                    end
                                end
                            val (yRe, yIm) = loopY (0, 0.0, 0.0)
                          in
                            loopX (ox + 1, sumXRe + wx * yRe, sumXIm + wx * yIm)
                          end
                      end
                  val (re, im) = loopX (0, 0.0, 0.0)
                in
                  RealArray.update (dstArr, dstBase + 2 * j, re);
                  RealArray.update (dstArr, dstBase + 2 * j + 1, im);
                  lp (j + 1)
                end
          in
            lp 0
          end
    end

  fun execPlan3d1 (Plan3D p : plan3d) (c : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan3d1"
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [#m p], c)
      val nx = #nx p
      val ny = #ny p
      val nz = #nz p
      val outShape = batchShape @ [nx, ny, nz]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if #m p = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val nfx = #nfx p
          val nfy = #nfy p
          val nfz = #nfz p
          val nfyz = nfy * nfz
          val nfTotal = nfx * nfyz
          val nxHalf = nx div 2
          val nyHalf = ny div 2
          val nzHalf = nz div 2
          val invDx = #invDeconvX p
          val invDy = #invDeconvY p
          val invDz = #invDeconvZ p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val scX = FftPlan.allocScratch (#fftPlanX p)
          val scY = FftPlan.allocScratch (#fftPlanY p)
          val scZ = FftPlan.allocScratch (#fftPlanZ p)
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val lineZ = RealArray.array (2 * nfz, 0.0)
          val nxyz = nx * ny * nz
          val nyz = ny * nz
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * (#m p)
                val outBase = 2 * b * nxyz
                val () = zeroRealArr (grid, 2 * nfTotal)
                val () = spread3d (#scX p, nfx, #scY p, nfy, #scZ p, nfz,
                                   #w p, #beta p, cVec, cBase, #m p, grid)
                val () = fft3dGrid (#fftPlanX p, scX, nfx, #fftPlanY p, scY, nfy,
                                    #fftPlanZ p, scZ, nfz, #forward p, grid, lineX, lineY, lineZ)
                fun loopX ix =
                  if ix >= nx then ()
                  else
                    let
                      val gx = (ix - nxHalf) mod nfx
                      val dx = RealVector.sub (invDx, ix)
                      val gxOff = gx * nfyz
                      val oxOff = outBase + 2 * ix * nyz
                      fun loopY iy =
                        if iy >= ny then ()
                        else
                          let
                            val gy = (iy - nyHalf) mod nfy
                            val dxy = dx * RealVector.sub (invDy, iy)
                            val gxyOff = gxOff + gy * nfz
                            val oxyOff = oxOff + 2 * iy * nz
                            fun loopZ iz =
                              if iz >= nz then ()
                              else
                                let
                                  val gz = (iz - nzHalf) mod nfz
                                  val d = dxy * RealVector.sub (invDz, iz)
                                  val gp = 2 * (gxyOff + gz)
                                  val op_ = oxyOff + 2 * iz
                                in
                                  RealArray.update (outArr, op_, RealArray.sub (grid, gp) * d);
                                  RealArray.update (outArr, op_ + 1, RealArray.sub (grid, gp + 1) * d);
                                  loopZ (iz + 1)
                                end
                          in
                            loopZ 0;
                            loopY (iy + 1)
                          end
                    in
                      loopY 0;
                      loopX (ix + 1)
                    end
              in
                loopX 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  fun execPlan3d2 (Plan3D p : plan3d) (f : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Nufft.execPlan3d2"
      val nx = #nx p
      val ny = #ny p
      val nz = #nz p
      val (batchShape, batchElems, _, fVec) = extractBatchComplex (ctx, "f", [nx, ny, nz], f)
      val outShape = batchShape @ [#m p]
      val outElems = checkOutputElems (ctx, #limits p, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else
        let
          val nfx = #nfx p
          val nfy = #nfy p
          val nfz = #nfz p
          val nfyz = nfy * nfz
          val nfTotal = nfx * nfyz
          val nxHalf = nx div 2
          val nyHalf = ny div 2
          val nzHalf = nz div 2
          val invDx = #invDeconvX p
          val invDy = #invDeconvY p
          val invDz = #invDeconvZ p
          val outArr = RealArray.array (2 * outElems, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val scX = FftPlan.allocScratch (#fftPlanX p)
          val scY = FftPlan.allocScratch (#fftPlanY p)
          val scZ = FftPlan.allocScratch (#fftPlanZ p)
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val lineZ = RealArray.array (2 * nfz, 0.0)
          val nxyz = nx * ny * nz
          val nyz = ny * nz
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val fBase = 2 * b * nxyz
                val outBase = 2 * b * (#m p)
                val () = zeroRealArr (grid, 2 * nfTotal)
                fun loopX ix =
                  if ix >= nx then ()
                  else
                    let
                      val gx = (ix - nxHalf) mod nfx
                      val dx = RealVector.sub (invDx, ix)
                      val gxOff = gx * nfyz
                      val fxOff = fBase + 2 * ix * nyz
                      fun loopY iy =
                        if iy >= ny then ()
                        else
                          let
                            val gy = (iy - nyHalf) mod nfy
                            val dxy = dx * RealVector.sub (invDy, iy)
                            val gxyOff = gxOff + gy * nfz
                            val fxyOff = fxOff + 2 * iy * nz
                            fun loopZ iz =
                              if iz >= nz then ()
                              else
                                let
                                  val gz = (iz - nzHalf) mod nfz
                                  val d = dxy * RealVector.sub (invDz, iz)
                                  val gp = 2 * (gxyOff + gz)
                                  val fp = fxyOff + 2 * iz
                                in
                                  RealArray.update (grid, gp, RealVector.sub (fVec, fp) * d);
                                  RealArray.update (grid, gp + 1, RealVector.sub (fVec, fp + 1) * d);
                                  loopZ (iz + 1)
                                end
                          in
                            loopZ 0;
                            loopY (iy + 1)
                          end
                    in
                      loopY 0;
                      loopX (ix + 1)
                    end
                val () = loopX 0
                val () = fft3dGrid (#fftPlanX p, scX, nfx, #fftPlanY p, scY, nfy,
                                    #fftPlanZ p, scZ, nfz, #forward p, grid, lineX, lineY, lineZ)
                val () = interp3d (#scX p, nfx, #scY p, nfy, #scZ p, nfz,
                                   #w p, #beta p, grid, outArr, outBase, #m p)
              in
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  (* ---- Direct Type 1 & Type 2 Entry Points ---- *)

  fun nufft1d1 (cfg : config) {x : Tensor.f64, c : Tensor.c128, n : int} : Tensor.c128 =
    execPlan1d1 (makePlan1d cfg {x = x, n = n}) c

  fun nufft1d2 (cfg : config) {x : Tensor.f64, f : Tensor.c128} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft1d2"
      val (_, _, dims, _) = inferModeDims (ctx, 1, f)
      val n = hd dims
    in
      execPlan1d2 (makePlan1d cfg {x = x, n = n}) f
    end

  fun nufft2d1 (cfg : config)
               {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128, nx : int, ny : int} : Tensor.c128 =
    execPlan2d1 (makePlan2d cfg {x = x, y = y, nx = nx, ny = ny}) c

  fun nufft2d2 (cfg : config) {x : Tensor.f64, y : Tensor.f64, f : Tensor.c128} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft2d2"
      val (_, _, dims, _) = inferModeDims (ctx, 2, f)
      val (nx, ny) = case dims of [a, b] => (a, b) | _ => (0, 0)
    in
      execPlan2d2 (makePlan2d cfg {x = x, y = y, nx = nx, ny = ny}) f
    end

  fun nufft3d1 (cfg : config)
               {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128,
                nx : int, ny : int, nz : int} : Tensor.c128 =
    execPlan3d1 (makePlan3d cfg {x = x, y = y, z = z, nx = nx, ny = ny, nz = nz}) c

  fun nufft3d2 (cfg : config)
               {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, f : Tensor.c128} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft3d2"
      val (_, _, dims, _) = inferModeDims (ctx, 3, f)
      val (nx, ny, nz) = case dims of [a, b, c] => (a, b, c) | _ => (0, 0, 0)
    in
      execPlan3d2 (makePlan3d cfg {x = x, y = y, z = z, nx = nx, ny = ny, nz = nz}) f
    end

  (* ---- Type 3 (NU -> NU): Shifted & Rescaled Spread -> Oversampled Type 2 ---- *)

  fun minMaxVec (v : RealVector.vector) : real * real =
    let
      val n = RealVector.length v
      fun lp (i, mn, mx) =
        if i >= n then (mn, mx)
        else
          let val x = RealVector.sub (v, i)
          in lp (i + 1, Real.min (mn, x), Real.max (mx, x)) end
      val x0 = RealVector.sub (v, 0)
    in
      lp (1, x0, x0)
    end

  type type3_axis = {
    x0 : real,
    s0 : real,
    gamma : real,
    nModes : int,
    nf : int,
    xPrime : RealVector.vector,
    sPrime : RealVector.vector,
    invDeconv2 : RealVector.vector,
    invDeconv1S : RealVector.vector
  }

  fun setupType3Axis (ctx : string, lim : FftError.limits, sigma : real, w : int,
                      glPsi : RealVector.vector,
                      xv : RealVector.vector, sv : RealVector.vector) : type3_axis =
    let
      val (xMin, xMax) = minMaxVec xv
      val (sMin, sMax) = minMaxVec sv
      val x0 = 0.5 * (xMin + xMax)
      val halfX = 0.5 * (xMax - xMin)
      val s0 = 0.5 * (sMin + sMax)
      val halfS = 0.5 * (sMax - sMin)
      val gamma =
        if halfS <= 0.0 then Real.max (1.0, halfX)
        else (Math.pi / sigma) / (halfS * 1.10)
      val xp = halfX / gamma
      val maxAllowedInf =
        IntInf.min (#maxNufftGrid lim, IntInf.min (#maxElements lim, maxRealArrCplxInf))
      val maxAllowedReal = Real.fromLargeInt maxAllowedInf
      val nModesReal0 = Real.realCeil (2.0 * xp) + Real.fromInt w + 4.0
      val nModesReal = Real.max (4.0, nModesReal0)
      val () =
        if not (Real.isFinite nModesReal) orelse nModesReal > maxAllowedReal
           orelse nModesReal > Real.fromLargeInt maxIntInf then
          FftError.fail (FftError.LimitExceeded, ctx,
            "Type-3 mode grid size exceeds NUFFT limits")
        else ()
      val nModes0 = Real.ceil nModesReal
      val nModes = if nModes0 mod 2 = 1 then nModes0 + 1 else nModes0
      val nf = chooseOversampledSize (ctx, lim, sigma, w, nModes)
      val xPrime = RealVector.tabulate (RealVector.length xv, fn j =>
        (RealVector.sub (xv, j) - x0) / gamma)
      val sPrime = RealVector.tabulate (RealVector.length sv, fn m =>
        gamma * (RealVector.sub (sv, m) - s0))
      val invDeconv2 = computeInvDeconv1d (w, glPsi, nModes, nf)
      val halfW = 0.5 * Real.fromInt w
      val invDeconv1S = RealVector.tabulate (RealVector.length sv, fn m =>
        let
          val sp = RealVector.sub (sPrime, m)
          val d = halfW * hatPsiAt (glPsi, sp * halfW)
        in
          1.0 / d
        end)
    in
      {
        x0 = x0,
        s0 = s0,
        gamma = gamma,
        nModes = nModes,
        nf = nf,
        xPrime = xPrime,
        sPrime = sPrime,
        invDeconv2 = invDeconv2,
        invDeconv1S = invDeconv1S
      }
    end

  fun nufft1d3 (cfg : config) {x : Tensor.f64, c : Tensor.c128, s : Tensor.f64} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft1d3"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val sv = extractCoord1d (ctx, "s", s)
      val m = RealVector.length xv
      val nOut = RealVector.length sv
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [m], c)
      val outShape = batchShape @ [nOut]
      val outElems = checkOutputElems (ctx, lim, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if m = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val glPsi = makeGlPsiWeights beta
          val ax = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, xv, sv)
          val nModes = #nModes ax
          val nf = #nf ax
          val _ = checkGridProdInf (ctx, lim, [nf])
          val fftPlan = FftPlan.planC128WithLimits lim nf
          val sc = FftPlan.allocScratch fftPlan
          val isign = case #sign cfg of PosI => 1.0 | NegI => ~1.0
          val forward = (#sign cfg = NegI)
          val execOpts = {forward = forward, norm = FftPlan.Unnormalized}
          val s0 = #s0 ax
          val x0 = #x0 ax
          val xPrime = #xPrime ax
          val sPrime = #sPrime ax
          val invD2 = #invDeconv2 ax
          val invD1 = #invDeconv1S ax
          val preCos = RealVector.tabulate (m, fn j => Math.cos (isign * s0 * RealVector.sub (xv, j)))
          val preSin = RealVector.tabulate (m, fn j => Math.sin (isign * s0 * RealVector.sub (xv, j)))
          val postCos = RealVector.tabulate (nOut, fn k => Math.cos (isign * (RealVector.sub (sv, k) - s0) * x0))
          val postSin = RealVector.tabulate (nOut, fn k => Math.sin (isign * (RealVector.sub (sv, k) - s0) * x0))
          val fk = RealArray.array (2 * nModes, 0.0)
          val grid = RealArray.array (2 * nf, 0.0)
          val outArr = RealArray.array (2 * outElems, 0.0)
          val halfW = 0.5 * Real.fromInt w
          val invHalfW = 1.0 / halfW
          val nHalf = nModes div 2
          val scGrid = buildSpreadCoords (lim, 1, sPrime, nf, w, beta)
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * m
                val outBase = 2 * b * nOut
                val () = zeroRealArr (fk, 2 * nModes)
                fun spreadJ j =
                  if j >= m then ()
                  else
                    let
                      val cr = RealVector.sub (cVec, cBase + 2 * j)
                      val ci = RealVector.sub (cVec, cBase + 2 * j + 1)
                      val pc = RealVector.sub (preCos, j)
                      val ps = RealVector.sub (preSin, j)
                      val tr = cr * pc - ci * ps
                      val ti = cr * ps + ci * pc
                      val xj = RealVector.sub (xPrime, j)
                      val kStart = Real.ceil (xj - halfW)
                      fun inner off =
                        if off > w then ()
                        else
                          let
                            val k = kStart + off
                            val z = (Real.fromInt k - xj) * invHalfW
                            val idx = k + nHalf
                          in
                            if idx >= 0 andalso idx < nModes andalso Real.abs z <= 1.0 then
                              let
                                val wt = esKernel (beta, z)
                                val p = 2 * idx
                              in
                                RealArray.update (fk, p, RealArray.sub (fk, p) + tr * wt);
                                RealArray.update (fk, p + 1, RealArray.sub (fk, p + 1) + ti * wt);
                                inner (off + 1)
                              end
                            else inner (off + 1)
                          end
                    in
                      inner 0;
                      spreadJ (j + 1)
                    end
                val () = spreadJ 0
                val () = zeroRealArr (grid, 2 * nf)
                fun loadMode ix =
                  if ix >= nModes then ()
                  else
                    let
                      val k = ix - nHalf
                      val g = k mod nf
                      val d = RealVector.sub (invD2, ix)
                    in
                      RealArray.update (grid, 2 * g, RealArray.sub (fk, 2 * ix) * d);
                      RealArray.update (grid, 2 * g + 1, RealArray.sub (fk, 2 * ix + 1) * d);
                      loadMode (ix + 1)
                    end
                val () = loadMode 0
                val () = FftPlan.execC128InPlace (fftPlan, sc) execOpts grid
                val () = interp1d (scGrid, nf, w, beta, grid, outArr, outBase, nOut)
                fun postScale k =
                  if k >= nOut then ()
                  else
                    let
                      val p = outBase + 2 * k
                      val d = RealVector.sub (invD1, k)
                      val fr = RealArray.sub (outArr, p) * d
                      val fi = RealArray.sub (outArr, p + 1) * d
                      val pc = RealVector.sub (postCos, k)
                      val ps = RealVector.sub (postSin, k)
                    in
                      RealArray.update (outArr, p, fr * pc - fi * ps);
                      RealArray.update (outArr, p + 1, fr * ps + fi * pc);
                      postScale (k + 1)
                    end
              in
                postScale 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  fun nufft2d3 (cfg : config)
               {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128,
                s : Tensor.f64, t : Tensor.f64} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft2d3"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val yv = extractCoord1d (ctx, "y", y)
      val sv = extractCoord1d (ctx, "s", s)
      val tv = extractCoord1d (ctx, "t", t)
      val m = RealVector.length xv
      val nOut = RealVector.length sv
      val () =
        if RealVector.length yv <> m then
          FftError.fail (FftError.ShapeMismatch, ctx, "x and y must have equal length")
        else if RealVector.length tv <> nOut then
          FftError.fail (FftError.ShapeMismatch, ctx, "s and t must have equal length")
        else ()
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [m], c)
      val outShape = batchShape @ [nOut]
      val outElems = checkOutputElems (ctx, lim, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if m = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val glPsi = makeGlPsiWeights beta
          val axX = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, xv, sv)
          val axY = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, yv, tv)
          val nMx = #nModes axX
          val nMy = #nModes axY
          val nfx = #nf axX
          val nfy = #nf axY
          val _ = checkGridProdInf (ctx, lim, [nMx, nMy])
          val nfTotal = checkGridProdInf (ctx, lim, [nfx, nfy])
          val fftPlanX = FftPlan.planC128WithLimits lim nfx
          val fftPlanY = FftPlan.planC128WithLimits lim nfy
          val scX = FftPlan.allocScratch fftPlanX
          val scY = FftPlan.allocScratch fftPlanY
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val isign = case #sign cfg of PosI => 1.0 | NegI => ~1.0
          val forward = (#sign cfg = NegI)
          val s0 = #s0 axX
          val t0 = #s0 axY
          val x0 = #x0 axX
          val y0 = #x0 axY
          val xPrime = #xPrime axX
          val yPrime = #xPrime axY
          val sPrime = #sPrime axX
          val tPrime = #sPrime axY
          val invD2x = #invDeconv2 axX
          val invD2y = #invDeconv2 axY
          val invD1x = #invDeconv1S axX
          val invD1y = #invDeconv1S axY
          val preCos = RealVector.tabulate (m, fn j =>
            Math.cos (isign * (s0 * RealVector.sub (xv, j) + t0 * RealVector.sub (yv, j))))
          val preSin = RealVector.tabulate (m, fn j =>
            Math.sin (isign * (s0 * RealVector.sub (xv, j) + t0 * RealVector.sub (yv, j))))
          val postCos = RealVector.tabulate (nOut, fn k =>
            Math.cos (isign * ((RealVector.sub (sv, k) - s0) * x0
                               + (RealVector.sub (tv, k) - t0) * y0)))
          val postSin = RealVector.tabulate (nOut, fn k =>
            Math.sin (isign * ((RealVector.sub (sv, k) - s0) * x0
                               + (RealVector.sub (tv, k) - t0) * y0)))
          val fk = RealArray.array (2 * nMx * nMy, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val outArr = RealArray.array (2 * outElems, 0.0)
          val halfW = 0.5 * Real.fromInt w
          val invHalfW = 1.0 / halfW
          val nHx = nMx div 2
          val nHy = nMy div 2
          val stride = w + 1
          val tmpWx = RealArray.array (stride, 0.0)
          val tmpWy = RealArray.array (stride, 0.0)
          val scGridX = buildSpreadCoords (lim, 2, sPrime, nfx, w, beta)
          val scGridY = buildSpreadCoords (lim, 2, tPrime, nfy, w, beta)
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * m
                val outBase = 2 * b * nOut
                val () = zeroRealArr (fk, 2 * nMx * nMy)
                fun spreadJ j =
                  if j >= m then ()
                  else
                    let
                      val cr = RealVector.sub (cVec, cBase + 2 * j)
                      val ci = RealVector.sub (cVec, cBase + 2 * j + 1)
                      val pc = RealVector.sub (preCos, j)
                      val ps = RealVector.sub (preSin, j)
                      val tr = cr * pc - ci * ps
                      val ti = cr * ps + ci * pc
                      val xj = RealVector.sub (xPrime, j)
                      val yj = RealVector.sub (yPrime, j)
                      val kxStart = Real.ceil (xj - halfW)
                      val kyStart = Real.ceil (yj - halfW)
                      fun fillW (start, coord, tmp) off =
                        if off > w then ()
                        else
                          let
                            val z = (Real.fromInt (start + off) - coord) * invHalfW
                            val wt = if Real.abs z <= 1.0 then esKernel (beta, z) else 0.0
                          in
                            RealArray.update (tmp, off, wt);
                            fillW (start, coord, tmp) (off + 1)
                          end
                      val () = fillW (kxStart, xj, tmpWx) 0
                      val () = fillW (kyStart, yj, tmpWy) 0
                      fun loopX ox =
                        if ox > w then ()
                        else
                          let
                            val wx = RealArray.sub (tmpWx, ox)
                            val ix = kxStart + ox + nHx
                          in
                            if Real.== (wx, 0.0) orelse ix < 0 orelse ix >= nMx then
                              loopX (ox + 1)
                            else
                              let
                                val rowOff = ix * nMy
                                val cwxRe = tr * wx
                                val cwxIm = ti * wx
                                fun loopY oy =
                                  if oy > w then ()
                                  else
                                    let
                                      val wy = RealArray.sub (tmpWy, oy)
                                      val iy = kyStart + oy + nHy
                                    in
                                      if Real.== (wy, 0.0) orelse iy < 0 orelse iy >= nMy then
                                        loopY (oy + 1)
                                      else
                                        let
                                          val p = 2 * (rowOff + iy)
                                        in
                                          RealArray.update (fk, p, RealArray.sub (fk, p) + cwxRe * wy);
                                          RealArray.update (fk, p + 1, RealArray.sub (fk, p + 1) + cwxIm * wy);
                                          loopY (oy + 1)
                                        end
                                    end
                              in
                                loopY 0;
                                loopX (ox + 1)
                              end
                          end
                    in
                      loopX 0;
                      spreadJ (j + 1)
                    end
                val () = spreadJ 0
                val () = zeroRealArr (grid, 2 * nfTotal)
                fun loadX ix =
                  if ix >= nMx then ()
                  else
                    let
                      val gx = (ix - nHx) mod nfx
                      val dx = RealVector.sub (invD2x, ix)
                      val gRow = gx * nfy
                      val fRow = 2 * ix * nMy
                      fun loadY iy =
                        if iy >= nMy then ()
                        else
                          let
                            val gy = (iy - nHy) mod nfy
                            val d = dx * RealVector.sub (invD2y, iy)
                            val gp = 2 * (gRow + gy)
                            val fp = fRow + 2 * iy
                          in
                            RealArray.update (grid, gp, RealArray.sub (fk, fp) * d);
                            RealArray.update (grid, gp + 1, RealArray.sub (fk, fp + 1) * d);
                            loadY (iy + 1)
                          end
                    in
                      loadY 0;
                      loadX (ix + 1)
                    end
                val () = loadX 0
                val () = fft2dGrid (fftPlanX, scX, nfx, fftPlanY, scY, nfy,
                                    forward, grid, lineX, lineY)
                val () = interp2d (scGridX, nfx, scGridY, nfy, w, beta, grid, outArr, outBase, nOut)
                fun postScale k =
                  if k >= nOut then ()
                  else
                    let
                      val p = outBase + 2 * k
                      val d = RealVector.sub (invD1x, k) * RealVector.sub (invD1y, k)
                      val fr = RealArray.sub (outArr, p) * d
                      val fi = RealArray.sub (outArr, p + 1) * d
                      val pc = RealVector.sub (postCos, k)
                      val ps = RealVector.sub (postSin, k)
                    in
                      RealArray.update (outArr, p, fr * pc - fi * ps);
                      RealArray.update (outArr, p + 1, fr * ps + fi * pc);
                      postScale (k + 1)
                    end
              in
                postScale 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end

  fun nufft3d3 (cfg : config)
               {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128,
                s : Tensor.f64, t : Tensor.f64, u : Tensor.f64} : Tensor.c128 =
    let
      val ctx = "Nufft.nufft3d3"
      val (w, beta) = validateConfig (ctx, cfg)
      val lim = #limits cfg
      val xv = extractCoord1d (ctx, "x", x)
      val yv = extractCoord1d (ctx, "y", y)
      val zv = extractCoord1d (ctx, "z", z)
      val sv = extractCoord1d (ctx, "s", s)
      val tv = extractCoord1d (ctx, "t", t)
      val uv = extractCoord1d (ctx, "u", u)
      val m = RealVector.length xv
      val nOut = RealVector.length sv
      val () =
        if RealVector.length yv <> m orelse RealVector.length zv <> m then
          FftError.fail (FftError.ShapeMismatch, ctx, "x, y, and z must have equal length")
        else if RealVector.length tv <> nOut orelse RealVector.length uv <> nOut then
          FftError.fail (FftError.ShapeMismatch, ctx, "s, t, and u must have equal length")
        else ()
      val (batchShape, batchElems, _, cVec) = extractBatchComplex (ctx, "c", [m], c)
      val outShape = batchShape @ [nOut]
      val outElems = checkOutputElems (ctx, lim, outShape)
    in
      if outElems = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.fromList [])
      else if m = 0 then
        Tensor.fromComplex128RealVector (outShape, RealVector.tabulate (2 * outElems, fn _ => 0.0))
      else
        let
          val glPsi = makeGlPsiWeights beta
          val axX = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, xv, sv)
          val axY = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, yv, tv)
          val axZ = setupType3Axis (ctx, lim, #upsampFac cfg, w, glPsi, zv, uv)
          val nMx = #nModes axX
          val nMy = #nModes axY
          val nMz = #nModes axZ
          val nMyz = nMy * nMz
          val nfx = #nf axX
          val nfy = #nf axY
          val nfz = #nf axZ
          val nfyz = nfy * nfz
          val nMTotal = checkGridProdInf (ctx, lim, [nMx, nMy, nMz])
          val nfTotal = checkGridProdInf (ctx, lim, [nfx, nfy, nfz])
          val fftPlanX = FftPlan.planC128WithLimits lim nfx
          val fftPlanY = FftPlan.planC128WithLimits lim nfy
          val fftPlanZ = FftPlan.planC128WithLimits lim nfz
          val scX = FftPlan.allocScratch fftPlanX
          val scY = FftPlan.allocScratch fftPlanY
          val scZ = FftPlan.allocScratch fftPlanZ
          val lineX = RealArray.array (2 * nfx, 0.0)
          val lineY = RealArray.array (2 * nfy, 0.0)
          val lineZ = RealArray.array (2 * nfz, 0.0)
          val isign = case #sign cfg of PosI => 1.0 | NegI => ~1.0
          val forward = (#sign cfg = NegI)
          val s0 = #s0 axX
          val t0 = #s0 axY
          val u0 = #s0 axZ
          val x0 = #x0 axX
          val y0 = #x0 axY
          val z0 = #x0 axZ
          val xPrime = #xPrime axX
          val yPrime = #xPrime axY
          val zPrime = #xPrime axZ
          val sPrime = #sPrime axX
          val tPrime = #sPrime axY
          val uPrime = #sPrime axZ
          val invD2x = #invDeconv2 axX
          val invD2y = #invDeconv2 axY
          val invD2z = #invDeconv2 axZ
          val invD1x = #invDeconv1S axX
          val invD1y = #invDeconv1S axY
          val invD1z = #invDeconv1S axZ
          val preCos = RealVector.tabulate (m, fn j =>
            Math.cos (isign * (s0 * RealVector.sub (xv, j)
                               + t0 * RealVector.sub (yv, j)
                               + u0 * RealVector.sub (zv, j))))
          val preSin = RealVector.tabulate (m, fn j =>
            Math.sin (isign * (s0 * RealVector.sub (xv, j)
                               + t0 * RealVector.sub (yv, j)
                               + u0 * RealVector.sub (zv, j))))
          val postCos = RealVector.tabulate (nOut, fn k =>
            Math.cos (isign * ((RealVector.sub (sv, k) - s0) * x0
                               + (RealVector.sub (tv, k) - t0) * y0
                               + (RealVector.sub (uv, k) - u0) * z0)))
          val postSin = RealVector.tabulate (nOut, fn k =>
            Math.sin (isign * ((RealVector.sub (sv, k) - s0) * x0
                               + (RealVector.sub (tv, k) - t0) * y0
                               + (RealVector.sub (uv, k) - u0) * z0)))
          val fk = RealArray.array (2 * nMTotal, 0.0)
          val grid = RealArray.array (2 * nfTotal, 0.0)
          val outArr = RealArray.array (2 * outElems, 0.0)
          val halfW = 0.5 * Real.fromInt w
          val invHalfW = 1.0 / halfW
          val nHx = nMx div 2
          val nHy = nMy div 2
          val nHz = nMz div 2
          val stride = w + 1
          val tmpWx = RealArray.array (stride, 0.0)
          val tmpWy = RealArray.array (stride, 0.0)
          val tmpWz = RealArray.array (stride, 0.0)
          val scGridX = buildSpreadCoords (lim, 3, sPrime, nfx, w, beta)
          val scGridY = buildSpreadCoords (lim, 3, tPrime, nfy, w, beta)
          val scGridZ = buildSpreadCoords (lim, 3, uPrime, nfz, w, beta)
          fun runBatch b =
            if b >= batchElems then ()
            else
              let
                val cBase = 2 * b * m
                val outBase = 2 * b * nOut
                val () = zeroRealArr (fk, 2 * nMTotal)
                fun spreadJ j =
                  if j >= m then ()
                  else
                    let
                      val cr = RealVector.sub (cVec, cBase + 2 * j)
                      val ci = RealVector.sub (cVec, cBase + 2 * j + 1)
                      val pc = RealVector.sub (preCos, j)
                      val ps = RealVector.sub (preSin, j)
                      val tr = cr * pc - ci * ps
                      val ti = cr * ps + ci * pc
                      val xj = RealVector.sub (xPrime, j)
                      val yj = RealVector.sub (yPrime, j)
                      val zj = RealVector.sub (zPrime, j)
                      val kxStart = Real.ceil (xj - halfW)
                      val kyStart = Real.ceil (yj - halfW)
                      val kzStart = Real.ceil (zj - halfW)
                      fun fillW (start, coord, tmp) off =
                        if off > w then ()
                        else
                          let
                            val zVal = (Real.fromInt (start + off) - coord) * invHalfW
                            val wt = if Real.abs zVal <= 1.0 then esKernel (beta, zVal) else 0.0
                          in
                            RealArray.update (tmp, off, wt);
                            fillW (start, coord, tmp) (off + 1)
                          end
                      val () = fillW (kxStart, xj, tmpWx) 0
                      val () = fillW (kyStart, yj, tmpWy) 0
                      val () = fillW (kzStart, zj, tmpWz) 0
                      fun loopX ox =
                        if ox > w then ()
                        else
                          let
                            val wx = RealArray.sub (tmpWx, ox)
                            val ix = kxStart + ox + nHx
                          in
                            if Real.== (wx, 0.0) orelse ix < 0 orelse ix >= nMx then
                              loopX (ox + 1)
                            else
                              let
                                val xOff = ix * nMyz
                                val cxRe = tr * wx
                                val cxIm = ti * wx
                                fun loopY oy =
                                  if oy > w then ()
                                  else
                                    let
                                      val wy = RealArray.sub (tmpWy, oy)
                                      val iy = kyStart + oy + nHy
                                    in
                                      if Real.== (wy, 0.0) orelse iy < 0 orelse iy >= nMy then
                                        loopY (oy + 1)
                                      else
                                        let
                                          val xyOff = xOff + iy * nMz
                                          val cxyRe = cxRe * wy
                                          val cxyIm = cxIm * wy
                                          fun loopZ oz =
                                            if oz > w then ()
                                            else
                                              let
                                                val wz = RealArray.sub (tmpWz, oz)
                                                val iz = kzStart + oz + nHz
                                              in
                                                if Real.== (wz, 0.0) orelse iz < 0 orelse iz >= nMz then
                                                  loopZ (oz + 1)
                                                else
                                                  let
                                                    val p = 2 * (xyOff + iz)
                                                  in
                                                    RealArray.update (fk, p, RealArray.sub (fk, p) + cxyRe * wz);
                                                    RealArray.update (fk, p + 1, RealArray.sub (fk, p + 1) + cxyIm * wz);
                                                    loopZ (oz + 1)
                                                  end
                                              end
                                        in
                                          loopZ 0;
                                          loopY (oy + 1)
                                        end
                                    end
                              in
                                loopY 0;
                                loopX (ox + 1)
                              end
                          end
                    in
                      loopX 0;
                      spreadJ (j + 1)
                    end
                val () = spreadJ 0
                val () = zeroRealArr (grid, 2 * nfTotal)
                fun loadX ix =
                  if ix >= nMx then ()
                  else
                    let
                      val gx = (ix - nHx) mod nfx
                      val dx = RealVector.sub (invD2x, ix)
                      val gxOff = gx * nfyz
                      val fxOff = 2 * ix * nMyz
                      fun loadY iy =
                        if iy >= nMy then ()
                        else
                          let
                            val gy = (iy - nHy) mod nfy
                            val dxy = dx * RealVector.sub (invD2y, iy)
                            val gxyOff = gxOff + gy * nfz
                            val fxyOff = fxOff + 2 * iy * nMz
                            fun loadZ iz =
                              if iz >= nMz then ()
                              else
                                let
                                  val gz = (iz - nHz) mod nfz
                                  val d = dxy * RealVector.sub (invD2z, iz)
                                  val gp = 2 * (gxyOff + gz)
                                  val fp = fxyOff + 2 * iz
                                in
                                  RealArray.update (grid, gp, RealArray.sub (fk, fp) * d);
                                  RealArray.update (grid, gp + 1, RealArray.sub (fk, fp + 1) * d);
                                  loadZ (iz + 1)
                                end
                          in
                            loadZ 0;
                            loadY (iy + 1)
                          end
                    in
                      loadY 0;
                      loadX (ix + 1)
                    end
                val () = loadX 0
                val () = fft3dGrid (fftPlanX, scX, nfx, fftPlanY, scY, nfy,
                                    fftPlanZ, scZ, nfz, forward, grid, lineX, lineY, lineZ)
                val () = interp3d (scGridX, nfx, scGridY, nfy, scGridZ, nfz,
                                   w, beta, grid, outArr, outBase, nOut)
                fun postScale k =
                  if k >= nOut then ()
                  else
                    let
                      val p = outBase + 2 * k
                      val d = RealVector.sub (invD1x, k)
                              * RealVector.sub (invD1y, k)
                              * RealVector.sub (invD1z, k)
                      val fr = RealArray.sub (outArr, p) * d
                      val fi = RealArray.sub (outArr, p + 1) * d
                      val pc = RealVector.sub (postCos, k)
                      val ps = RealVector.sub (postSin, k)
                    in
                      RealArray.update (outArr, p, fr * pc - fi * ps);
                      RealArray.update (outArr, p + 1, fr * ps + fi * pc);
                      postScale (k + 1)
                    end
              in
                postScale 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromComplex128RealVector (outShape, RealArray.vector outArr)
        end
    end
end
