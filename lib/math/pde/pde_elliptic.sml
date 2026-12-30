(* 2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast
   Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP)
   for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel
   V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` + `SparseKrylov`).

   Implements: PDE_ELLIPTIC *)
structure PdeElliptic :> PDE_ELLIPTIC =
struct
  datatype fast_bc =
      FastDirichlet
    | FastNeumann
    | FastPeriodic

  datatype bc_2d =
      Dirichlet2d of real * real -> real
    | Neumann2d of real * real -> real
    | Robin2d of real * real -> {alpha : real, beta : real, gamma : real}

  datatype bc_3d =
      Dirichlet3d of real * real * real -> real
    | Neumann3d of real * real * real -> real
    | Robin3d of real * real * real -> {alpha : real, beta : real, gamma : real}

  datatype mg_cycle =
      VCycle
    | WCycle

  datatype elliptic_solver =
      GeometricMg of mg_cycle
    | AlgebraicMg
    | StoneSip
    | DirectSparse

  type sip_options = {
    alpha : real,
    cyclicAlpha : bool,
    omega : real,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  type mg_options = {
    solver : elliptic_solver,
    preSmooth : int,
    postSmooth : int,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  type stencil_2d = {
    nx : int,
    ny : int,
    aS : Tensor.f64,
    aW : Tensor.f64,
    aP : Tensor.f64,
    aE : Tensor.f64,
    aN : Tensor.f64,
    rhs : Tensor.f64
  }

  type stencil_3d = {
    nx : int,
    ny : int,
    nz : int,
    aB : Tensor.f64,
    aS : Tensor.f64,
    aW : Tensor.f64,
    aP : Tensor.f64,
    aE : Tensor.f64,
    aN : Tensor.f64,
    aT : Tensor.f64,
    rhs : Tensor.f64
  }

  type elliptic_2d = {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    a : real * real -> real,
    bx : real * real -> real,
    by : real * real -> real,
    c : real * real -> real,
    f : real * real -> real,
    leftBc : bc_2d,
    rightBc : bc_2d,
    bottomBc : bc_2d,
    topBc : bc_2d
  }

  type elliptic_3d = {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    zMin : real,
    zMax : real,
    nx : int,
    ny : int,
    nz : int,
    a : real * real * real -> real,
    bx : real * real * real -> real,
    by : real * real * real -> real,
    bz : real * real * real -> real,
    c : real * real * real -> real,
    f : real * real * real -> real,
    xMinBc : bc_3d,
    xMaxBc : bc_3d,
    yMinBc : bc_3d,
    yMaxBc : bc_3d,
    zMinBc : bc_3d,
    zMaxBc : bc_3d
  }

  type result_2d = {
    method : string,
    nx : int,
    ny : int,
    u : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  type result_3d = {
    method : string,
    nx : int,
    ny : int,
    nz : int,
    u : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  val defaultSipOptions : sip_options = {
    alpha = 0.92,
    cyclicAlpha = true,
    omega = 1.0,
    tol = 1.0e~10,
    maxIter = 500,
    limits = NONE
  }

  val defaultMgOptions : mg_options = {
    solver = GeometricMg VCycle,
    preSmooth = 2,
    postSmooth = 2,
    tol = 1.0e~10,
    maxIter = 200,
    limits = NONE
  }

  (* ---- 1. O(N log N) 2D & 3D FFT/DCT/DST Fast Poisson & Helmholtz (d03fa) ---- *)

  fun axisInfo (ctx : string, name : string, lo : real, hi : real, n : int, bc : fast_bc)
               : {h : real, activeLen : int, offset : int, eigs : RealVector.vector} =
    let
      val () = PdeInternal.checkSpan (ctx ^ " " ^ name, lo, hi)
      val minN = case bc of FastDirichlet => 3 | FastNeumann => 2 | FastPeriodic => 2
      val () =
        if n < minN then
          PdeError.fail (PdeError.InvalidDomain,
            ctx ^ ": axis " ^ name ^ " requires n >= " ^ Int.toString minN)
        else ()
      val h =
        case bc of
          FastPeriodic => (hi - lo) / Real.fromInt n
        | _ => (hi - lo) / Real.fromInt (n - 1)
      val activeLen = case bc of FastDirichlet => n - 2 | _ => n
      val offset = case bc of FastDirichlet => 1 | _ => 0
      val invH2 = 1.0 / (h * h)
      val eigs = RealVector.tabulate (activeLen, fn k =>
        let
          val theta =
            case bc of
              FastDirichlet => PdeInternal.pi * Real.fromInt (k + 1) / (2.0 * Real.fromInt (activeLen + 1))
            | FastNeumann => PdeInternal.pi * Real.fromInt k / (2.0 * Real.fromInt (activeLen - 1))
            | FastPeriodic => PdeInternal.pi * Real.fromInt k / Real.fromInt activeLen
          val s = Math.sin theta
        in
          4.0 * invH2 * s * s
        end)
    in
      {h = h, activeLen = activeLen, offset = offset, eigs = eigs}
    end

  fun applyRealAxisFwd (bc : fast_bc, ax : int, x : Tensor.f64) : Tensor.f64 =
    case bc of
      FastDirichlet =>
        Dct.dstOpts {kind = Dct.Type1, n = NONE, axis = ax, norm = FftPlan.Backward, limits = FftError.defaultLimits} x
    | FastNeumann =>
        Dct.dctOpts {kind = Dct.Type1, n = NONE, axis = ax, norm = FftPlan.Backward, limits = FftError.defaultLimits} x
    | FastPeriodic => x

  fun applyRealAxisInv (bc : fast_bc, ax : int, x : Tensor.f64) : Tensor.f64 =
    case bc of
      FastDirichlet =>
        Dct.idstOpts {kind = Dct.Type1, n = NONE, axis = ax, norm = FftPlan.Backward, limits = FftError.defaultLimits} x
    | FastNeumann =>
        Dct.idctOpts {kind = Dct.Type1, n = NONE, axis = ax, norm = FftPlan.Backward, limits = FftError.defaultLimits} x
    | FastPeriodic => x

  fun f64ToC128 (x : Tensor.f64) : Tensor.c128 =
    let
      val shp = Tensor.shape x
      val rv = Tensor.toRealVector x
      val n = RealVector.length rv
      val cv = RealVector.tabulate (2 * n, fn k =>
        if k mod 2 = 0 then RealVector.sub (rv, k div 2) else 0.0)
    in
      Tensor.fromComplex128RealVector (shp, cv)
    end

  fun c128RealPart (z : Tensor.c128) : Tensor.f64 =
    let
      val shp = Tensor.shape z
      val cv = Tensor.toComplex128RealVector z
      val n = RealVector.length cv div 2
      val rv = RealVector.tabulate (n, fn i => RealVector.sub (cv, 2 * i))
    in
      Tensor.fromRealVector (shp, rv)
    end

  fun solveFastPoisson2d {xMin, xMax, yMin, yMax, nx, ny, lambda, xBc, yBc, rhs,
                          xMinVals, xMaxVals, yMinVals, yMaxVals, limits} : result_2d =
    let
      val ctx = "PdeElliptic.solveFastPoisson2d"
      val lim = PdeInternal.resolveLimits limits
      val () = PdeInternal.checkFiniteReal (ctx ^ " lambda", lambda)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx * ny)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (nx * ny * 64))
      val () =
        if Tensor.shape rhs = [ny, nx] then ()
        else PdeError.fail (PdeError.InvalidDomain, ctx ^ ": rhs must have shape [ny, nx]")
      val rhsVec = Tensor.toRealVector rhs
      val () = PdeInternal.checkFiniteVec (ctx ^ " rhs", rhsVec)

      val axX = axisInfo (ctx, "x", xMin, xMax, nx, xBc)
      val axY = axisInfo (ctx, "y", yMin, yMax, ny, yBc)
      val hx = #h axX  val hy = #h axY
      val mx = #activeLen axX  val my = #activeLen axY
      val ox = #offset axX  val oy = #offset axY

      fun resolveBnd (name : string, opt : RealVector.vector option, len : int) : RealVector.vector =
        case opt of
          NONE => PdeInternal.vecZero len
        | SOME v => (PdeInternal.checkVecLen (ctx ^ " " ^ name, len, v); v)

      val bXMin = resolveBnd ("xMinVals", xMinVals, ny)
      val bXMax = resolveBnd ("xMaxVals", xMaxVals, ny)
      val bYMin = resolveBnd ("yMinVals", yMinVals, nx)
      val bYMax = resolveBnd ("yMaxVals", yMaxVals, nx)

      (* Build active RHS array of shape [my, mx] with boundary lifting *)
      val actArr = RealArray.array (my * mx, 0.0)
      val invHx2 = 1.0 / (hx * hx)
      val invHy2 = 1.0 / (hy * hy)
      fun fillAct jj =
        if jj >= my then ()
        else
          let
            val j = jj + oy
            fun lpI ii =
              if ii >= mx then ()
              else
                let
                  val i = ii + ox
                  val f0 = RealVector.sub (rhsVec, j * nx + i)
                  val f1 =
                    case xBc of
                      FastDirichlet =>
                        f0 + (if ii = 0 then RealVector.sub (bXMin, j) * invHx2 else 0.0)
                           + (if ii = mx - 1 then RealVector.sub (bXMax, j) * invHx2 else 0.0)
                    | FastNeumann =>
                        f0 + (if ii = 0 then 2.0 * RealVector.sub (bXMin, j) / hx else 0.0)
                           + (if ii = mx - 1 then 2.0 * RealVector.sub (bXMax, j) / hx else 0.0)
                    | FastPeriodic => f0
                  val f2 =
                    case yBc of
                      FastDirichlet =>
                        f1 + (if jj = 0 then RealVector.sub (bYMin, i) * invHy2 else 0.0)
                           + (if jj = my - 1 then RealVector.sub (bYMax, i) * invHy2 else 0.0)
                    | FastNeumann =>
                        f1 + (if jj = 0 then 2.0 * RealVector.sub (bYMin, i) / hy else 0.0)
                           + (if jj = my - 1 then 2.0 * RealVector.sub (bYMax, i) / hy else 0.0)
                    | FastPeriodic => f1
                in
                  RealArray.update (actArr, jj * mx + ii, f2);
                  lpI (ii + 1)
                end
          in lpI 0; fillAct (jj + 1) end
      val () = fillAct 0
      val actTen = Tensor.fromRealVector ([my, mx], RealArray.vector actArr)

      val pureNull =
        (xBc <> FastDirichlet) andalso (yBc <> FastDirichlet) andalso Real.abs lambda <= 1.0e~14

      val eigX = #eigs axX
      val eigY = #eigs axY

      val solActVec = PdeInternal.wrapFft (ctx, fn () =>
        let
          (* Step 1: Forward real DCT/DST transforms on non-periodic axes *)
          val t1 = applyRealAxisFwd (yBc, 0, actTen)
          val t2 = applyRealAxisFwd (xBc, 1, t1)
          val hasPer = (xBc = FastPeriodic) orelse (yBc = FastPeriodic)
          val tDiv =
            if not hasPer then
              let
                val tv = Tensor.toRealVector t2
                val out = RealVector.tabulate (my * mx, fn idx =>
                  let
                    val ky = idx div mx
                    val kx = idx mod mx
                    val denom = RealVector.sub (eigY, ky) + RealVector.sub (eigX, kx) + lambda
                  in
                    if ky = 0 andalso kx = 0 andalso pureNull then 0.0
                    else if Real.abs denom <= 1.0e~14 then
                      PdeError.fail (PdeError.SingularSystem, ctx ^ ": Helmholtz resonance at mode (" ^ Int.toString ky ^ "," ^ Int.toString kx ^ ")")
                    else RealVector.sub (tv, idx) / denom
                  end)
              in Tensor.fromRealVector ([my, mx], out) end
            else
              let
                val z0 = f64ToC128 t2
                val z1 = if yBc = FastPeriodic then
                           Fft.fftOpts {n = NONE, axis = 0, norm = FftPlan.Backward, limits = FftError.defaultLimits} z0
                         else z0
                val z2 = if xBc = FastPeriodic then
                           Fft.fftOpts {n = NONE, axis = 1, norm = FftPlan.Backward, limits = FftError.defaultLimits} z1
                         else z1
                val zv = Tensor.toComplex128RealVector z2
                val outC = RealVector.tabulate (2 * my * mx, fn k =>
                  let
                    val idx = k div 2
                    val ky = idx div mx
                    val kx = idx mod mx
                    val denom = RealVector.sub (eigY, ky) + RealVector.sub (eigX, kx) + lambda
                  in
                    if ky = 0 andalso kx = 0 andalso pureNull then 0.0
                    else if Real.abs denom <= 1.0e~14 then
                      PdeError.fail (PdeError.SingularSystem, ctx ^ ": Helmholtz resonance at mode (" ^ Int.toString ky ^ "," ^ Int.toString kx ^ ")")
                    else RealVector.sub (zv, k) / denom
                  end)
                val zDiv = Tensor.fromComplex128RealVector ([my, mx], outC)
                val z3 = if xBc = FastPeriodic then
                           Fft.ifftOpts {n = NONE, axis = 1, norm = FftPlan.Backward, limits = FftError.defaultLimits} zDiv
                         else zDiv
                val z4 = if yBc = FastPeriodic then
                           Fft.ifftOpts {n = NONE, axis = 0, norm = FftPlan.Backward, limits = FftError.defaultLimits} z3
                         else z3
              in c128RealPart z4 end
          val t3 = applyRealAxisInv (xBc, 1, tDiv)
          val t4 = applyRealAxisInv (yBc, 0, t3)
        in
          Tensor.toRealVector t4
        end)

      (* Assemble full [ny, nx] grid including Dirichlet boundary values *)
      val uArr = RealArray.array (ny * nx, 0.0)
      val () =
        if xBc = FastDirichlet then
          let fun lp j = if j >= ny then () else (
                RealArray.update (uArr, j * nx, RealVector.sub (bXMin, j));
                RealArray.update (uArr, j * nx + nx - 1, RealVector.sub (bXMax, j));
                lp (j + 1))
          in lp 0 end
        else ()
      val () =
        if yBc = FastDirichlet then
          let fun lp i = if i >= nx then () else (
                RealArray.update (uArr, i, RealVector.sub (bYMin, i));
                RealArray.update (uArr, (ny - 1) * nx + i, RealVector.sub (bYMax, i));
                lp (i + 1))
          in lp 0 end
        else ()
      fun copyAct jj =
        if jj >= my then ()
        else
          let fun lp ii = if ii >= mx then () else (
                RealArray.update (uArr, (jj + oy) * nx + (ii + ox), RealVector.sub (solActVec, jj * mx + ii));
                lp (ii + 1))
          in lp 0; copyAct (jj + 1) end
      val () = copyAct 0

      (* Exact discrete 5-point residual norm over active nodes *)
      fun uAt (j, i) = RealArray.sub (uArr, j * nx + i)
      fun resLoop (jj, ii, acc) =
        if jj >= my then Math.sqrt acc
        else if ii >= mx then resLoop (jj + 1, 0, acc)
        else
          let
            val j = jj + oy
            val i = ii + ox
            val uc = uAt (j, i)
            val lapX =
              case xBc of
                FastDirichlet => (uAt (j, i - 1) - 2.0 * uc + uAt (j, i + 1)) * invHx2
              | FastNeumann =>
                  if i = 0 then (2.0 * uAt (j, 1) - 2.0 * uc + 2.0 * hx * RealVector.sub (bXMin, j)) * invHx2
                  else if i = nx - 1 then (2.0 * uAt (j, nx - 2) - 2.0 * uc + 2.0 * hx * RealVector.sub (bXMax, j)) * invHx2
                  else (uAt (j, i - 1) - 2.0 * uc + uAt (j, i + 1)) * invHx2
              | FastPeriodic =>
                  (uAt (j, (i + nx - 1) mod nx) - 2.0 * uc + uAt (j, (i + 1) mod nx)) * invHx2
            val lapY =
              case yBc of
                FastDirichlet => (uAt (j - 1, i) - 2.0 * uc + uAt (j + 1, i)) * invHy2
              | FastNeumann =>
                  if j = 0 then (2.0 * uAt (1, i) - 2.0 * uc + 2.0 * hy * RealVector.sub (bYMin, i)) * invHy2
                  else if j = ny - 1 then (2.0 * uAt (ny - 2, i) - 2.0 * uc + 2.0 * hy * RealVector.sub (bYMax, i)) * invHy2
                  else (uAt (j - 1, i) - 2.0 * uc + uAt (j + 1, i)) * invHy2
              | FastPeriodic =>
                  (uAt ((j + ny - 1) mod ny, i) - 2.0 * uc + uAt ((j + 1) mod ny, i)) * invHy2
            val r = ~(lapX + lapY) + lambda * uc - RealVector.sub (rhsVec, j * nx + i)
          in
            resLoop (jj, ii + 1, acc + r * r)
          end
      val resNorm = if pureNull then 0.0 else resLoop (0, 0, 0.0)
    in
      {
        method = "Fast Poisson/Helmholtz 2D (FFT/DCT/DST)",
        nx = nx,
        ny = ny,
        u = Tensor.fromRealVector ([ny, nx], RealArray.vector uArr),
        residualNorm = resNorm,
        iterations = 1,
        converged = true
      }
    end

  fun solveFastPoisson3d {xMin, xMax, yMin, yMax, zMin, zMax, nx, ny, nz, lambda,
                          xBc, yBc, zBc, rhs, xMinFace, xMaxFace, yMinFace, yMaxFace,
                          zMinFace, zMaxFace, limits} : result_3d =
    let
      val ctx = "PdeElliptic.solveFastPoisson3d"
      val lim = PdeInternal.resolveLimits limits
      val () = PdeInternal.checkFiniteReal (ctx ^ " lambda", lambda)
      val () = PdeInternal.checkGridNodes (lim, ctx, nx * ny * nz)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (nx * ny * nz * 64))
      val () =
        if Tensor.shape rhs = [nz, ny, nx] then ()
        else PdeError.fail (PdeError.InvalidDomain, ctx ^ ": rhs must have shape [nz, ny, nx]")
      val rhsVec = Tensor.toRealVector rhs
      val () = PdeInternal.checkFiniteVec (ctx ^ " rhs", rhsVec)

      val axX = axisInfo (ctx, "x", xMin, xMax, nx, xBc)
      val axY = axisInfo (ctx, "y", yMin, yMax, ny, yBc)
      val axZ = axisInfo (ctx, "z", zMin, zMax, nz, zBc)
      val hx = #h axX  val hy = #h axY  val hz = #h axZ
      val mx = #activeLen axX  val my = #activeLen axY  val mz = #activeLen axZ
      val ox = #offset axX  val oy = #offset axY  val oz = #offset axZ

      fun resolveFace (name : string, opt : Tensor.f64 option, s0 : int, s1 : int) : RealVector.vector =
        case opt of
          NONE => PdeInternal.vecZero (s0 * s1)
        | SOME t =>
            let
              val () =
                if Tensor.shape t = [s0, s1] then ()
                else PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": " ^ name ^ " shape mismatch")
              val v = Tensor.toRealVector t
              val () = PdeInternal.checkFiniteVec (ctx ^ " " ^ name, v)
            in v end

      val fXMin = resolveFace ("xMinFace", xMinFace, nz, ny)
      val fXMax = resolveFace ("xMaxFace", xMaxFace, nz, ny)
      val fYMin = resolveFace ("yMinFace", yMinFace, nz, nx)
      val fYMax = resolveFace ("yMaxFace", yMaxFace, nz, nx)
      val fZMin = resolveFace ("zMinFace", zMinFace, ny, nx)
      val fZMax = resolveFace ("zMaxFace", zMaxFace, ny, nx)

      val actArr = RealArray.array (mz * my * mx, 0.0)
      val invHx2 = 1.0 / (hx * hx)
      val invHy2 = 1.0 / (hy * hy)
      val invHz2 = 1.0 / (hz * hz)

      fun fillZ kk =
        if kk >= mz then ()
        else
          let
            val k = kk + oz
            fun fillY jj =
              if jj >= my then ()
              else
                let
                  val j = jj + oy
                  fun fillX ii =
                    if ii >= mx then ()
                    else
                      let
                        val i = ii + ox
                        val f0 = RealVector.sub (rhsVec, (k * ny + j) * nx + i)
                        val f1 =
                          case xBc of
                            FastDirichlet =>
                              f0 + (if ii = 0 then RealVector.sub (fXMin, k * ny + j) * invHx2 else 0.0)
                                 + (if ii = mx - 1 then RealVector.sub (fXMax, k * ny + j) * invHx2 else 0.0)
                          | FastNeumann =>
                              f0 + (if ii = 0 then 2.0 * RealVector.sub (fXMin, k * ny + j) / hx else 0.0)
                                 + (if ii = mx - 1 then 2.0 * RealVector.sub (fXMax, k * ny + j) / hx else 0.0)
                          | FastPeriodic => f0
                        val f2 =
                          case yBc of
                            FastDirichlet =>
                              f1 + (if jj = 0 then RealVector.sub (fYMin, k * nx + i) * invHy2 else 0.0)
                                 + (if jj = my - 1 then RealVector.sub (fYMax, k * nx + i) * invHy2 else 0.0)
                          | FastNeumann =>
                              f1 + (if jj = 0 then 2.0 * RealVector.sub (fYMin, k * nx + i) / hy else 0.0)
                                 + (if jj = my - 1 then 2.0 * RealVector.sub (fYMax, k * nx + i) / hy else 0.0)
                          | FastPeriodic => f1
                        val f3 =
                          case zBc of
                            FastDirichlet =>
                              f2 + (if kk = 0 then RealVector.sub (fZMin, j * nx + i) * invHz2 else 0.0)
                                 + (if kk = mz - 1 then RealVector.sub (fZMax, j * nx + i) * invHz2 else 0.0)
                          | FastNeumann =>
                              f2 + (if kk = 0 then 2.0 * RealVector.sub (fZMin, j * nx + i) / hz else 0.0)
                                 + (if kk = mz - 1 then 2.0 * RealVector.sub (fZMax, j * nx + i) / hz else 0.0)
                          | FastPeriodic => f2
                      in
                        RealArray.update (actArr, (kk * my + jj) * mx + ii, f3);
                        fillX (ii + 1)
                      end
                in fillX 0; fillY (jj + 1) end
          in fillY 0; fillZ (kk + 1) end
      val () = fillZ 0

      val actTen = Tensor.fromRealVector ([mz, my, mx], RealArray.vector actArr)
      val pureNull =
        (xBc <> FastDirichlet) andalso (yBc <> FastDirichlet) andalso (zBc <> FastDirichlet)
        andalso Real.abs lambda <= 1.0e~14
      val eigX = #eigs axX
      val eigY = #eigs axY
      val eigZ = #eigs axZ
      val plane = my * mx

      val solActVec = PdeInternal.wrapFft (ctx, fn () =>
        let
          val t1 = applyRealAxisFwd (zBc, 0, actTen)
          val t2 = applyRealAxisFwd (yBc, 1, t1)
          val t3 = applyRealAxisFwd (xBc, 2, t2)
          val hasPer = (xBc = FastPeriodic) orelse (yBc = FastPeriodic) orelse (zBc = FastPeriodic)
          val tDiv =
            if not hasPer then
              let
                val tv = Tensor.toRealVector t3
                val out = RealVector.tabulate (mz * plane, fn idx =>
                  let
                    val kz = idx div plane
                    val rem = idx mod plane
                    val ky = rem div mx
                    val kx = rem mod mx
                    val denom = RealVector.sub (eigZ, kz) + RealVector.sub (eigY, ky) + RealVector.sub (eigX, kx) + lambda
                  in
                    if kz = 0 andalso ky = 0 andalso kx = 0 andalso pureNull then 0.0
                    else if Real.abs denom <= 1.0e~14 then
                      PdeError.fail (PdeError.SingularSystem, ctx ^ ": 3D Helmholtz resonance")
                    else RealVector.sub (tv, idx) / denom
                  end)
              in Tensor.fromRealVector ([mz, my, mx], out) end
            else
              let
                val z0 = f64ToC128 t3
                val z1 = if zBc = FastPeriodic then Fft.fftOpts {n = NONE, axis = 0, norm = FftPlan.Backward, limits = FftError.defaultLimits} z0 else z0
                val z2 = if yBc = FastPeriodic then Fft.fftOpts {n = NONE, axis = 1, norm = FftPlan.Backward, limits = FftError.defaultLimits} z1 else z1
                val z3 = if xBc = FastPeriodic then Fft.fftOpts {n = NONE, axis = 2, norm = FftPlan.Backward, limits = FftError.defaultLimits} z2 else z2
                val zv = Tensor.toComplex128RealVector z3
                val outC = RealVector.tabulate (2 * mz * plane, fn k =>
                  let
                    val idx = k div 2
                    val kz = idx div plane
                    val rem = idx mod plane
                    val ky = rem div mx
                    val kx = rem mod mx
                    val denom = RealVector.sub (eigZ, kz) + RealVector.sub (eigY, ky) + RealVector.sub (eigX, kx) + lambda
                  in
                    if kz = 0 andalso ky = 0 andalso kx = 0 andalso pureNull then 0.0
                    else if Real.abs denom <= 1.0e~14 then
                      PdeError.fail (PdeError.SingularSystem, ctx ^ ": 3D Helmholtz resonance")
                    else RealVector.sub (zv, k) / denom
                  end)
                val zDiv = Tensor.fromComplex128RealVector ([mz, my, mx], outC)
                val z4 = if xBc = FastPeriodic then Fft.ifftOpts {n = NONE, axis = 2, norm = FftPlan.Backward, limits = FftError.defaultLimits} zDiv else zDiv
                val z5 = if yBc = FastPeriodic then Fft.ifftOpts {n = NONE, axis = 1, norm = FftPlan.Backward, limits = FftError.defaultLimits} z4 else z4
                val z6 = if zBc = FastPeriodic then Fft.ifftOpts {n = NONE, axis = 0, norm = FftPlan.Backward, limits = FftError.defaultLimits} z5 else z5
              in c128RealPart z6 end
          val t4 = applyRealAxisInv (xBc, 2, tDiv)
          val t5 = applyRealAxisInv (yBc, 1, t4)
          val t6 = applyRealAxisInv (zBc, 0, t5)
        in
          Tensor.toRealVector t6
        end)

      val uArr = RealArray.array (nz * ny * nx, 0.0)
      val () =
        if xBc = FastDirichlet then
          let
            fun lpK k = if k >= nz then () else (
              let fun lpJ j = if j >= ny then () else (
                    RealArray.update (uArr, (k * ny + j) * nx, RealVector.sub (fXMin, k * ny + j));
                    RealArray.update (uArr, (k * ny + j) * nx + nx - 1, RealVector.sub (fXMax, k * ny + j));
                    lpJ (j + 1))
              in lpJ 0; lpK (k + 1) end)
          in lpK 0 end
        else ()
      val () =
        if yBc = FastDirichlet then
          let
            fun lpK k = if k >= nz then () else (
              let fun lpI i = if i >= nx then () else (
                    RealArray.update (uArr, (k * ny) * nx + i, RealVector.sub (fYMin, k * nx + i));
                    RealArray.update (uArr, (k * ny + ny - 1) * nx + i, RealVector.sub (fYMax, k * nx + i));
                    lpI (i + 1))
              in lpI 0; lpK (k + 1) end)
          in lpK 0 end
        else ()
      val () =
        if zBc = FastDirichlet then
          let
            fun lpJ j = if j >= ny then () else (
              let fun lpI i = if i >= nx then () else (
                    RealArray.update (uArr, j * nx + i, RealVector.sub (fZMin, j * nx + i));
                    RealArray.update (uArr, ((nz - 1) * ny + j) * nx + i, RealVector.sub (fZMax, j * nx + i));
                    lpI (i + 1))
              in lpI 0; lpJ (j + 1) end)
          in lpJ 0 end
        else ()

      fun copyZ kk =
        if kk >= mz then ()
        else
          let
            fun copyY jj =
              if jj >= my then ()
              else
                let fun copyX ii = if ii >= mx then () else (
                      RealArray.update (uArr, ((kk + oz) * ny + (jj + oy)) * nx + (ii + ox),
                        RealVector.sub (solActVec, (kk * my + jj) * mx + ii));
                      copyX (ii + 1))
                in copyX 0; copyY (jj + 1) end
          in copyY 0; copyZ (kk + 1) end
      val () = copyZ 0

      fun uAt (k, j, i) = RealArray.sub (uArr, (k * ny + j) * nx + i)
      fun resNormLoop (kk, jj, ii, acc) =
        if kk >= mz then Math.sqrt acc
        else if jj >= my then resNormLoop (kk + 1, 0, 0, acc)
        else if ii >= mx then resNormLoop (kk, jj + 1, 0, acc)
        else
          let
            val k = kk + oz  val j = jj + oy  val i = ii + ox
            val uc = uAt (k, j, i)
            val lx =
              case xBc of
                FastDirichlet => (uAt (k, j, i - 1) - 2.0 * uc + uAt (k, j, i + 1)) * invHx2
              | FastNeumann =>
                  if i = 0 then (2.0 * uAt (k, j, 1) - 2.0 * uc + 2.0 * hx * RealVector.sub (fXMin, k * ny + j)) * invHx2
                  else if i = nx - 1 then (2.0 * uAt (k, j, nx - 2) - 2.0 * uc + 2.0 * hx * RealVector.sub (fXMax, k * ny + j)) * invHx2
                  else (uAt (k, j, i - 1) - 2.0 * uc + uAt (k, j, i + 1)) * invHx2
              | FastPeriodic => (uAt (k, j, (i + nx - 1) mod nx) - 2.0 * uc + uAt (k, j, (i + 1) mod nx)) * invHx2
            val ly =
              case yBc of
                FastDirichlet => (uAt (k, j - 1, i) - 2.0 * uc + uAt (k, j + 1, i)) * invHy2
              | FastNeumann =>
                  if j = 0 then (2.0 * uAt (k, 1, i) - 2.0 * uc + 2.0 * hy * RealVector.sub (fYMin, k * nx + i)) * invHy2
                  else if j = ny - 1 then (2.0 * uAt (k, ny - 2, i) - 2.0 * uc + 2.0 * hy * RealVector.sub (fYMax, k * nx + i)) * invHy2
                  else (uAt (k, j - 1, i) - 2.0 * uc + uAt (k, j + 1, i)) * invHy2
              | FastPeriodic => (uAt (k, (j + ny - 1) mod ny, i) - 2.0 * uc + uAt (k, (j + 1) mod ny, i)) * invHy2
            val lz =
              case zBc of
                FastDirichlet => (uAt (k - 1, j, i) - 2.0 * uc + uAt (k + 1, j, i)) * invHz2
              | FastNeumann =>
                  if k = 0 then (2.0 * uAt (1, j, i) - 2.0 * uc + 2.0 * hz * RealVector.sub (fZMin, j * nx + i)) * invHz2
                  else if k = nz - 1 then (2.0 * uAt (nz - 2, j, i) - 2.0 * uc + 2.0 * hz * RealVector.sub (fZMax, j * nx + i)) * invHz2
                  else (uAt (k - 1, j, i) - 2.0 * uc + uAt (k + 1, j, i)) * invHz2
              | FastPeriodic => (uAt ((k + nz - 1) mod nz, j, i) - 2.0 * uc + uAt ((k + 1) mod nz, j, i)) * invHz2
            val r = ~(lx + ly + lz) + lambda * uc - RealVector.sub (rhsVec, (k * ny + j) * nx + i)
          in
            resNormLoop (kk, jj, ii + 1, acc + r * r)
          end
      val resNorm = if pureNull then 0.0 else resNormLoop (0, 0, 0, 0.0)
    in
      {
        method = "Fast Poisson/Helmholtz 3D (FFT/DCT/DST)",
        nx = nx,
        ny = ny,
        nz = nz,
        u = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector uArr),
        residualNorm = resNorm,
        iterations = 1,
        converged = true
      }
    end

  (* ---- 2. Stone's Strongly Implicit Procedure (SIP) 2D & 3D (d03ea/eb/ec) ---- *)

  fun checkSipOpts (ctx : string, opts : sip_options, lim : PdeLimits.t) : unit =
    let
      val () = PdeInternal.checkTimeSteps (lim, ctx, #maxIter opts)
    in
      if not (Real.isFinite (#alpha opts)) orelse #alpha opts < 0.0 orelse #alpha opts >= 1.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": alpha must be in [0.0, 1.0)")
      else if not (Real.isFinite (#omega opts)) orelse #omega opts <= 0.0 orelse #omega opts > 2.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": omega must be in (0.0, 2.0]")
      else if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tol must be positive")
      else ()
    end

  fun solveSip2d (opts : sip_options) (st : stencil_2d) : result_2d =
    let
      val ctx = "PdeElliptic.solveSip2d"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkSipOpts (ctx, opts, lim)
      val nx = #nx st  val ny = #ny st
      val () =
        if nx < 2 orelse ny < 2 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx and ny must be >= 2")
        else ()
      val n = nx * ny
      val () = PdeInternal.checkGridNodes (lim, ctx, n)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (n * 96))
      val shp = [ny, nx]
      fun getVec (name, t) =
        let
          val () = if Tensor.shape t = shp then () else PdeError.fail (PdeError.InvalidDomain, ctx ^ ": " ^ name ^ " shape mismatch")
          val v = Tensor.toRealVector t
          val () = PdeInternal.checkFiniteVec (ctx ^ " " ^ name, v)
        in v end
      val aS = getVec ("aS", #aS st)
      val aW = getVec ("aW", #aW st)
      val aP = getVec ("aP", #aP st)
      val aE = getVec ("aE", #aE st)
      val aN = getVec ("aN", #aN st)
      val rhs = getVec ("rhs", #rhs st)

      val rhsNorm = Real.max (1.0, PdeInternal.vecNorm2 rhs)
      val lS = RealArray.array (n, 0.0)
      val lW = RealArray.array (n, 0.0)
      val lP = RealArray.array (n, 0.0)
      val uE = RealArray.array (n, 0.0)
      val uN = RealArray.array (n, 0.0)
      val u = RealArray.array (n, 0.0)
      val r = RealArray.array (n, 0.0)
      val y = RealArray.array (n, 0.0)
      val delta = RealArray.array (n, 0.0)

      fun factorAlpha (alp : real) : unit =
        let
          fun lpJ j =
            if j >= ny then ()
            else
              let
                fun lpI i =
                  if i >= nx then ()
                  else
                    let
                      val k = j * nx + i
                      val ueS = if j > 0 then RealArray.sub (uE, k - nx) else 0.0
                      val unS = if j > 0 then RealArray.sub (uN, k - nx) else 0.0
                      val ueW = if i > 0 then RealArray.sub (uE, k - 1) else 0.0
                      val unW = if i > 0 then RealArray.sub (uN, k - 1) else 0.0
                      val ls = RealVector.sub (aS, k) / (1.0 + alp * ueS)
                      val lw = RealVector.sub (aW, k) / (1.0 + alp * unW)
                      val p1 = alp * ls * ueS
                      val p2 = alp * lw * unW
                      val lp = RealVector.sub (aP, k) + p1 + p2 - ls * unS - lw * ueW
                      val () =
                        if not (Real.isFinite lp) orelse Real.abs lp <= 1.0e~30 then
                          PdeError.fail (PdeError.SingularSystem, ctx ^ ": zero SIP pivot at (" ^ Int.toString i ^ "," ^ Int.toString j ^ ")")
                        else ()
                      val ue = (RealVector.sub (aE, k) - p1) / lp
                      val un = (RealVector.sub (aN, k) - p2) / lp
                    in
                      RealArray.update (lS, k, ls);
                      RealArray.update (lW, k, lw);
                      RealArray.update (lP, k, lp);
                      RealArray.update (uE, k, ue);
                      RealArray.update (uN, k, un);
                      lpI (i + 1)
                    end
              in lpI 0; lpJ (j + 1) end
        in lpJ 0 end

      val alphaMax = #alpha opts
      val cycleLen = 5
      fun alphaForIter iter =
        if not (#cyclicAlpha opts) then alphaMax
        else
          let
            val m = iter mod cycleLen
            val frac = Real.fromInt m / Real.fromInt (cycleLen - 1)
          in
            1.0 - Math.pow (1.0 - alphaMax, frac)
          end

      val () = if not (#cyclicAlpha opts) then factorAlpha alphaMax else ()

      fun computeResidual () : real =
        let
          fun lpJ (j, acc) =
            if j >= ny then Math.sqrt acc
            else
              let
                fun lpI (i, acc2) =
                  if i >= nx then lpJ (j + 1, acc2)
                  else
                    let
                      val k = j * nx + i
                      val au =
                        RealVector.sub (aP, k) * RealArray.sub (u, k)
                        + (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                        + (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                        + (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                        + (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                      val rk = RealVector.sub (rhs, k) - au
                    in
                      RealArray.update (r, k, rk);
                      lpI (i + 1, acc2 + rk * rk)
                    end
              in lpI (0, acc) end
        in lpJ (0, 0.0) end

      fun iterate (iter : int) : int * real * bool =
        let
          val resNorm = computeResidual ()
        in
          if resNorm <= #tol opts * rhsNorm then (iter, resNorm, true)
          else if iter >= #maxIter opts then (iter, resNorm, false)
          else
            let
              val () = if #cyclicAlpha opts then factorAlpha (alphaForIter iter) else ()
              (* Forward solve L y = r *)
              fun fwd k =
                if k >= n then ()
                else
                  let
                    val j = k div nx
                    val i = k mod nx
                    val s =
                      RealArray.sub (r, k)
                      - (if j > 0 then RealArray.sub (lS, k) * RealArray.sub (y, k - nx) else 0.0)
                      - (if i > 0 then RealArray.sub (lW, k) * RealArray.sub (y, k - 1) else 0.0)
                  in
                    RealArray.update (y, k, s / RealArray.sub (lP, k));
                    fwd (k + 1)
                  end
              (* Backward solve U delta = y *)
              fun bwd k =
                if k < 0 then ()
                else
                  let
                    val j = k div nx
                    val i = k mod nx
                    val d =
                      RealArray.sub (y, k)
                      - (if i < nx - 1 then RealArray.sub (uE, k) * RealArray.sub (delta, k + 1) else 0.0)
                      - (if j < ny - 1 then RealArray.sub (uN, k) * RealArray.sub (delta, k + nx) else 0.0)
                  in
                    RealArray.update (delta, k, d);
                    RealArray.update (u, k, RealArray.sub (u, k) + #omega opts * d);
                    bwd (k - 1)
                  end
              val () = fwd 0
              val () = bwd (n - 1)
            in
              iterate (iter + 1)
            end
        end

      val (iters, finalRes, conv) = iterate 0
    in
      {
        method = "Stone SIP 2D",
        nx = nx,
        ny = ny,
        u = Tensor.fromRealVector ([ny, nx], RealArray.vector u),
        residualNorm = finalRes,
        iterations = iters,
        converged = conv
      }
    end

  fun solveSip3d (opts : sip_options) (st : stencil_3d) : result_3d =
    let
      val ctx = "PdeElliptic.solveSip3d"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkSipOpts (ctx, opts, lim)
      val nx = #nx st  val ny = #ny st  val nz = #nz st
      val () =
        if nx < 2 orelse ny < 2 orelse nz < 2 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx, ny, nz must be >= 2")
        else ()
      val plane = nx * ny
      val n = plane * nz
      val () = PdeInternal.checkGridNodes (lim, ctx, n)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (n * 128))
      val shp = [nz, ny, nx]
      fun getVec (name, t) =
        let
          val () = if Tensor.shape t = shp then () else PdeError.fail (PdeError.InvalidDomain, ctx ^ ": " ^ name ^ " shape mismatch")
          val v = Tensor.toRealVector t
          val () = PdeInternal.checkFiniteVec (ctx ^ " " ^ name, v)
        in v end
      val aB = getVec ("aB", #aB st)
      val aS = getVec ("aS", #aS st)
      val aW = getVec ("aW", #aW st)
      val aP = getVec ("aP", #aP st)
      val aE = getVec ("aE", #aE st)
      val aN = getVec ("aN", #aN st)
      val aT = getVec ("aT", #aT st)
      val rhs = getVec ("rhs", #rhs st)

      val rhsNorm = Real.max (1.0, PdeInternal.vecNorm2 rhs)
      val lB = RealArray.array (n, 0.0)
      val lS = RealArray.array (n, 0.0)
      val lW = RealArray.array (n, 0.0)
      val lP = RealArray.array (n, 0.0)
      val uE = RealArray.array (n, 0.0)
      val uN = RealArray.array (n, 0.0)
      val uT = RealArray.array (n, 0.0)
      val u = RealArray.array (n, 0.0)
      val r = RealArray.array (n, 0.0)
      val y = RealArray.array (n, 0.0)
      val delta = RealArray.array (n, 0.0)

      fun factorAlpha (alp : real) : unit =
        let
          fun lpK l =
            if l >= nz then ()
            else
              let
                fun lpJ j =
                  if j >= ny then ()
                  else
                    let
                      fun lpI i =
                        if i >= nx then ()
                        else
                          let
                            val k = (l * ny + j) * nx + i
                            val ueB = if l > 0 then RealArray.sub (uE, k - plane) else 0.0
                            val unB = if l > 0 then RealArray.sub (uN, k - plane) else 0.0
                            val utB = if l > 0 then RealArray.sub (uT, k - plane) else 0.0
                            val ueS = if j > 0 then RealArray.sub (uE, k - nx) else 0.0
                            val unS = if j > 0 then RealArray.sub (uN, k - nx) else 0.0
                            val utS = if j > 0 then RealArray.sub (uT, k - nx) else 0.0
                            val ueW = if i > 0 then RealArray.sub (uE, k - 1) else 0.0
                            val unW = if i > 0 then RealArray.sub (uN, k - 1) else 0.0
                            val utW = if i > 0 then RealArray.sub (uT, k - 1) else 0.0

                            val lb = RealVector.sub (aB, k) / (1.0 + alp * (ueB + unB))
                            val ls = RealVector.sub (aS, k) / (1.0 + alp * (ueS + utS))
                            val lw = RealVector.sub (aW, k) / (1.0 + alp * (unW + utW))

                            val pBE = alp * lb * ueB
                            val pBN = alp * lb * unB
                            val pSE = alp * ls * ueS
                            val pST = alp * ls * utS
                            val pWN = alp * lw * unW
                            val pWT = alp * lw * utW

                            val lp =
                              RealVector.sub (aP, k) + pBE + pBN + pSE + pST + pWN + pWT
                              - lb * utB - ls * unS - lw * ueW
                            val () =
                              if not (Real.isFinite lp) orelse Real.abs lp <= 1.0e~30 then
                                PdeError.fail (PdeError.SingularSystem, ctx ^ ": zero 3D SIP pivot")
                              else ()
                            val ue = (RealVector.sub (aE, k) - pBE - pSE) / lp
                            val un = (RealVector.sub (aN, k) - pBN - pWN) / lp
                            val ut = (RealVector.sub (aT, k) - pST - pWT) / lp
                          in
                            RealArray.update (lB, k, lb);
                            RealArray.update (lS, k, ls);
                            RealArray.update (lW, k, lw);
                            RealArray.update (lP, k, lp);
                            RealArray.update (uE, k, ue);
                            RealArray.update (uN, k, un);
                            RealArray.update (uT, k, ut);
                            lpI (i + 1)
                          end
                    in lpI 0; lpJ (j + 1) end
              in lpJ 0; lpK (l + 1) end
        in lpK 0 end

      val alphaMax = #alpha opts
      val cycleLen = 5
      fun alphaForIter iter =
        if not (#cyclicAlpha opts) then alphaMax
        else 1.0 - Math.pow (1.0 - alphaMax, Real.fromInt (iter mod cycleLen) / Real.fromInt (cycleLen - 1))

      val () = if not (#cyclicAlpha opts) then factorAlpha alphaMax else ()

      fun computeResidual () : real =
        let
          fun lpK (l, acc) =
            if l >= nz then Math.sqrt acc
            else
              let
                fun lpJ (j, acc1) =
                  if j >= ny then lpK (l + 1, acc1)
                  else
                    let
                      fun lpI (i, acc2) =
                        if i >= nx then lpJ (j + 1, acc2)
                        else
                          let
                            val k = (l * ny + j) * nx + i
                            val au =
                              RealVector.sub (aP, k) * RealArray.sub (u, k)
                              + (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                              + (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                              + (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                              + (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                              + (if l > 0 then RealVector.sub (aB, k) * RealArray.sub (u, k - plane) else 0.0)
                              + (if l < nz - 1 then RealVector.sub (aT, k) * RealArray.sub (u, k + plane) else 0.0)
                            val rk = RealVector.sub (rhs, k) - au
                          in
                            RealArray.update (r, k, rk);
                            lpI (i + 1, acc2 + rk * rk)
                          end
                    in lpI (0, acc1) end
              in lpJ (0, acc) end
        in lpK (0, 0.0) end

      fun iterate (iter : int) : int * real * bool =
        let val resNorm = computeResidual ()
        in
          if resNorm <= #tol opts * rhsNorm then (iter, resNorm, true)
          else if iter >= #maxIter opts then (iter, resNorm, false)
          else
            let
              val () = if #cyclicAlpha opts then factorAlpha (alphaForIter iter) else ()
              fun fwd k =
                if k >= n then ()
                else
                  let
                    val l = k div plane
                    val rem = k mod plane
                    val j = rem div nx
                    val i = rem mod nx
                    val s =
                      RealArray.sub (r, k)
                      - (if l > 0 then RealArray.sub (lB, k) * RealArray.sub (y, k - plane) else 0.0)
                      - (if j > 0 then RealArray.sub (lS, k) * RealArray.sub (y, k - nx) else 0.0)
                      - (if i > 0 then RealArray.sub (lW, k) * RealArray.sub (y, k - 1) else 0.0)
                  in
                    RealArray.update (y, k, s / RealArray.sub (lP, k));
                    fwd (k + 1)
                  end
              fun bwd k =
                if k < 0 then ()
                else
                  let
                    val l = k div plane
                    val rem = k mod plane
                    val j = rem div nx
                    val i = rem mod nx
                    val d =
                      RealArray.sub (y, k)
                      - (if i < nx - 1 then RealArray.sub (uE, k) * RealArray.sub (delta, k + 1) else 0.0)
                      - (if j < ny - 1 then RealArray.sub (uN, k) * RealArray.sub (delta, k + nx) else 0.0)
                      - (if l < nz - 1 then RealArray.sub (uT, k) * RealArray.sub (delta, k + plane) else 0.0)
                  in
                    RealArray.update (delta, k, d);
                    RealArray.update (u, k, RealArray.sub (u, k) + #omega opts * d);
                    bwd (k - 1)
                  end
              val () = fwd 0
              val () = bwd (n - 1)
            in iterate (iter + 1) end
        end

      val (iters, finalRes, conv) = iterate 0
    in
      {
        method = "Stone SIP 3D",
        nx = nx,
        ny = ny,
        nz = nz,
        u = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector u),
        residualNorm = finalRes,
        iterations = iters,
        converged = conv
      }
    end

  (* ---- 3. General 2D & 3D Elliptic Discretization (d03ee / d03ef) ---- *)

  fun stencil2dToSparse (st : stencil_2d) : SparseMat.f64 =
    let
      val nx = #nx st  val ny = #ny st
      val n = nx * ny
      val aS = Tensor.toRealVector (#aS st)
      val aW = Tensor.toRealVector (#aW st)
      val aP = Tensor.toRealVector (#aP st)
      val aE = Tensor.toRealVector (#aE st)
      val aN = Tensor.toRealVector (#aN st)
      val b = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun lpJ j =
        if j >= ny then ()
        else
          let
            fun lpI i =
              if i >= nx then ()
              else
                let val k = j * nx + i
                    val vS = RealVector.sub (aS, k)
                    val vW = RealVector.sub (aW, k)
                    val vP = RealVector.sub (aP, k)
                    val vE = RealVector.sub (aE, k)
                    val vN = RealVector.sub (aN, k)
                in
                  if j > 0 andalso Real.abs vS > 0.0 then SparseBuild.CooBuilder.push (b, k, k - nx, vS) else ();
                  if i > 0 andalso Real.abs vW > 0.0 then SparseBuild.CooBuilder.push (b, k, k - 1, vW) else ();
                  SparseBuild.CooBuilder.push (b, k, k, vP);
                  if i < nx - 1 andalso Real.abs vE > 0.0 then SparseBuild.CooBuilder.push (b, k, k + 1, vE) else ();
                  if j < ny - 1 andalso Real.abs vN > 0.0 then SparseBuild.CooBuilder.push (b, k, k + nx, vN) else ();
                  lpI (i + 1)
                end
          in lpI 0; lpJ (j + 1) end
      val () = lpJ 0
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum b
    end

  fun stencil3dToSparse (st : stencil_3d) : SparseMat.f64 =
    let
      val nx = #nx st  val ny = #ny st  val nz = #nz st
      val plane = nx * ny
      val n = plane * nz
      val aB = Tensor.toRealVector (#aB st)
      val aS = Tensor.toRealVector (#aS st)
      val aW = Tensor.toRealVector (#aW st)
      val aP = Tensor.toRealVector (#aP st)
      val aE = Tensor.toRealVector (#aE st)
      val aN = Tensor.toRealVector (#aN st)
      val aT = Tensor.toRealVector (#aT st)
      val b = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun lpK l =
        if l >= nz then ()
        else
          let
            fun lpJ j =
              if j >= ny then ()
              else
                let
                  fun lpI i =
                    if i >= nx then ()
                    else
                      let val k = (l * ny + j) * nx + i
                          val vB = RealVector.sub (aB, k)
                          val vS = RealVector.sub (aS, k)
                          val vW = RealVector.sub (aW, k)
                          val vP = RealVector.sub (aP, k)
                          val vE = RealVector.sub (aE, k)
                          val vN = RealVector.sub (aN, k)
                          val vT = RealVector.sub (aT, k)
                      in
                        if l > 0 andalso Real.abs vB > 0.0 then SparseBuild.CooBuilder.push (b, k, k - plane, vB) else ();
                        if j > 0 andalso Real.abs vS > 0.0 then SparseBuild.CooBuilder.push (b, k, k - nx, vS) else ();
                        if i > 0 andalso Real.abs vW > 0.0 then SparseBuild.CooBuilder.push (b, k, k - 1, vW) else ();
                        SparseBuild.CooBuilder.push (b, k, k, vP);
                        if i < nx - 1 andalso Real.abs vE > 0.0 then SparseBuild.CooBuilder.push (b, k, k + 1, vE) else ();
                        if j < ny - 1 andalso Real.abs vN > 0.0 then SparseBuild.CooBuilder.push (b, k, k + nx, vN) else ();
                        if l < nz - 1 andalso Real.abs vT > 0.0 then SparseBuild.CooBuilder.push (b, k, k + plane, vT) else ();
                        lpI (i + 1)
                      end
                in lpI 0; lpJ (j + 1) end
          in lpJ 0; lpK (l + 1) end
      val () = lpK 0
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum b
    end

  fun assemble2dWithLimits (lim : PdeLimits.t) (prob : elliptic_2d) : {stencil : stencil_2d, matrix : SparseMat.f64, rhs : Tensor.f64} =
    let
      val ctx = "PdeElliptic.assemble2d"
      val nx = #nx prob  val ny = #ny prob
      val () = PdeInternal.checkSpan (ctx ^ " x", #xMin prob, #xMax prob)
      val () = PdeInternal.checkSpan (ctx ^ " y", #yMin prob, #yMax prob)
      val () = if nx < 3 orelse ny < 3 then PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx and ny must be >= 3") else ()
      val n = nx * ny
      val () = PdeInternal.checkGridNodes (lim, ctx, n)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (n * 96))
      val hx = (#xMax prob - #xMin prob) / Real.fromInt (nx - 1)
      val hy = (#yMax prob - #yMin prob) / Real.fromInt (ny - 1)
      val invHx2 = 1.0 / (hx * hx)
      val invHy2 = 1.0 / (hy * hy)

      val aS = RealArray.array (n, 0.0)
      val aW = RealArray.array (n, 0.0)
      val aP = RealArray.array (n, 0.0)
      val aE = RealArray.array (n, 0.0)
      val aN = RealArray.array (n, 0.0)
      val rhs = RealArray.array (n, 0.0)

      fun dirVal (i, j, x, y) : real option =
        let
          fun asDir (Dirichlet2d g) = SOME (g (x, y)) | asDir _ = NONE
        in
          if i = 0 then
            (case asDir (#leftBc prob) of SOME v => SOME v
             | NONE => if j = 0 then asDir (#bottomBc prob) else if j = ny - 1 then asDir (#topBc prob) else NONE)
          else if i = nx - 1 then
            (case asDir (#rightBc prob) of SOME v => SOME v
             | NONE => if j = 0 then asDir (#bottomBc prob) else if j = ny - 1 then asDir (#topBc prob) else NONE)
          else if j = 0 then asDir (#bottomBc prob)
          else if j = ny - 1 then asDir (#topBc prob)
          else NONE
        end

      fun lpJ j =
        if j >= ny then ()
        else
          let
            val y = #yMin prob + Real.fromInt j * hy
            fun lpI i =
              if i >= nx then ()
              else
                let
                  val x = #xMin prob + Real.fromInt i * hx
                  val k = j * nx + i
                in
                  case dirVal (i, j, x, y) of
                    SOME gv => (
                      PdeInternal.checkFiniteReal (ctx ^ " dirichlet", gv);
                      RealArray.update (aP, k, 1.0);
                      RealArray.update (rhs, k, gv);
                      lpI (i + 1)
                    )
                  | NONE =>
                      let
                        val aC = (#a prob) (x, y)
                        val bxC = (#bx prob) (x, y)
                        val byC = (#by prob) (x, y)
                        val cC = (#c prob) (x, y)
                        val fC = (#f prob) (x, y)
                        val () = (
                          PdeInternal.checkFiniteReal (ctx ^ " a", aC);
                          PdeInternal.checkFiniteReal (ctx ^ " bx", bxC);
                          PdeInternal.checkFiniteReal (ctx ^ " by", byC);
                          PdeInternal.checkFiniteReal (ctx ^ " c", cC);
                          PdeInternal.checkFiniteReal (ctx ^ " f", fC)
                        )
                        (* X-direction coefficients *)
                        val (wX, pX, eX, rX) =
                          if i > 0 andalso i < nx - 1 then
                            let
                              val aW0 = (#a prob) (x - 0.5 * hx, y)
                              val aE0 = (#a prob) (x + 0.5 * hx, y)
                              val pe = Real.abs bxC * hx
                            in
                              if pe <= 2.0 * Real.max (1.0e~14, Real.abs aC) then
                                (~aW0 * invHx2 - bxC / (2.0 * hx),
                                 (aW0 + aE0) * invHx2,
                                 ~aE0 * invHx2 + bxC / (2.0 * hx),
                                 0.0)
                              else if bxC > 0.0 then
                                (~aW0 * invHx2 - bxC / hx, (aW0 + aE0) * invHx2 + bxC / hx, ~aE0 * invHx2, 0.0)
                              else
                                (~aW0 * invHx2, (aW0 + aE0) * invHx2 - bxC / hx, ~aE0 * invHx2 + bxC / hx, 0.0)
                            end
                          else if i = 0 then
                            let
                              val aE0 = (#a prob) (x + 0.5 * hx, y)
                            in
                              case #leftBc prob of
                                Neumann2d gFn =>
                                  let val g = gFn (x, y)
                                  in (0.0, 2.0 * aE0 * invHx2, ~2.0 * aE0 * invHx2, (2.0 * aE0 / hx + bxC) * g) end
                              | Robin2d rFn =>
                                  let val {alpha, beta, gamma} = rFn (x, y)
                                  in
                                    if Real.abs beta < 1.0e~14 then
                                      (0.0, alpha, 0.0, gamma)
                                    else
                                      let val q = alpha / beta val s = gamma / beta
                                      in (0.0, 2.0 * aE0 * invHx2 + (2.0 * aE0 / hx + bxC) * q,
                                          ~2.0 * aE0 * invHx2, (2.0 * aE0 / hx + bxC) * s) end
                                  end
                              | Dirichlet2d _ => (0.0, 0.0, 0.0, 0.0)
                            end
                          else
                            let
                              val aW0 = (#a prob) (x - 0.5 * hx, y)
                            in
                              case #rightBc prob of
                                Neumann2d gFn =>
                                  let val g = gFn (x, y)
                                  in (~2.0 * aW0 * invHx2, 2.0 * aW0 * invHx2, 0.0, (2.0 * aW0 / hx - bxC) * g) end
                              | Robin2d rFn =>
                                  let val {alpha, beta, gamma} = rFn (x, y)
                                  in
                                    if Real.abs beta < 1.0e~14 then
                                      (0.0, alpha, 0.0, gamma)
                                    else
                                      let val q = alpha / beta val s = gamma / beta
                                      in (~2.0 * aW0 * invHx2, 2.0 * aW0 * invHx2 + (2.0 * aW0 / hx - bxC) * q,
                                          0.0, (2.0 * aW0 / hx - bxC) * s) end
                                  end
                              | Dirichlet2d _ => (0.0, 0.0, 0.0, 0.0)
                            end

                        (* Y-direction coefficients *)
                        val (sY, pY, nY, rY) =
                          if j > 0 andalso j < ny - 1 then
                            let
                              val aS0 = (#a prob) (x, y - 0.5 * hy)
                              val aN0 = (#a prob) (x, y + 0.5 * hy)
                              val pe = Real.abs byC * hy
                            in
                              if pe <= 2.0 * Real.max (1.0e~14, Real.abs aC) then
                                (~aS0 * invHy2 - byC / (2.0 * hy),
                                 (aS0 + aN0) * invHy2,
                                 ~aN0 * invHy2 + byC / (2.0 * hy),
                                 0.0)
                              else if byC > 0.0 then
                                (~aS0 * invHy2 - byC / hy, (aS0 + aN0) * invHy2 + byC / hy, ~aN0 * invHy2, 0.0)
                              else
                                (~aS0 * invHy2, (aS0 + aN0) * invHy2 - byC / hy, ~aN0 * invHy2 + byC / hy, 0.0)
                            end
                          else if j = 0 then
                            let
                              val aN0 = (#a prob) (x, y + 0.5 * hy)
                            in
                              case #bottomBc prob of
                                Neumann2d gFn =>
                                  let val g = gFn (x, y)
                                  in (0.0, 2.0 * aN0 * invHy2, ~2.0 * aN0 * invHy2, (2.0 * aN0 / hy + byC) * g) end
                              | Robin2d rFn =>
                                  let val {alpha, beta, gamma} = rFn (x, y)
                                  in
                                    if Real.abs beta < 1.0e~14 then (0.0, alpha, 0.0, gamma)
                                    else
                                      let val q = alpha / beta val s = gamma / beta
                                      in (0.0, 2.0 * aN0 * invHy2 + (2.0 * aN0 / hy + byC) * q,
                                          ~2.0 * aN0 * invHy2, (2.0 * aN0 / hy + byC) * s) end
                                  end
                              | Dirichlet2d _ => (0.0, 0.0, 0.0, 0.0)
                            end
                          else
                            let
                              val aS0 = (#a prob) (x, y - 0.5 * hy)
                            in
                              case #topBc prob of
                                Neumann2d gFn =>
                                  let val g = gFn (x, y)
                                  in (~2.0 * aS0 * invHy2, 2.0 * aS0 * invHy2, 0.0, (2.0 * aS0 / hy - byC) * g) end
                              | Robin2d rFn =>
                                  let val {alpha, beta, gamma} = rFn (x, y)
                                  in
                                    if Real.abs beta < 1.0e~14 then (0.0, alpha, 0.0, gamma)
                                    else
                                      let val q = alpha / beta val s = gamma / beta
                                      in (~2.0 * aS0 * invHy2, 2.0 * aS0 * invHy2 + (2.0 * aS0 / hy - byC) * q,
                                          0.0, (2.0 * aS0 / hy - byC) * s) end
                                  end
                              | Dirichlet2d _ => (0.0, 0.0, 0.0, 0.0)
                            end
                      in
                        RealArray.update (aS, k, sY);
                        RealArray.update (aW, k, wX);
                        RealArray.update (aP, k, pX + pY + cC);
                        RealArray.update (aE, k, eX);
                        RealArray.update (aN, k, nY);
                        RealArray.update (rhs, k, fC + rX + rY);
                        lpI (i + 1)
                      end
                end
          in lpI 0; lpJ (j + 1) end
      val () = lpJ 0
      val st : stencil_2d = {
        nx = nx, ny = ny,
        aS = Tensor.fromRealVector ([ny, nx], RealArray.vector aS),
        aW = Tensor.fromRealVector ([ny, nx], RealArray.vector aW),
        aP = Tensor.fromRealVector ([ny, nx], RealArray.vector aP),
        aE = Tensor.fromRealVector ([ny, nx], RealArray.vector aE),
        aN = Tensor.fromRealVector ([ny, nx], RealArray.vector aN),
        rhs = Tensor.fromRealVector ([ny, nx], RealArray.vector rhs)
      }
      val mat = stencil2dToSparse st
      val rhs1d = Tensor.fromRealVector ([n], RealArray.vector rhs)
    in
      {stencil = st, matrix = mat, rhs = rhs1d}
    end

  fun assemble2d prob = assemble2dWithLimits PdeLimits.default prob

  fun assemble3dWithLimits (lim : PdeLimits.t) (prob : elliptic_3d) : {stencil : stencil_3d, matrix : SparseMat.f64, rhs : Tensor.f64} =
    let
      val ctx = "PdeElliptic.assemble3d"
      val nx = #nx prob  val ny = #ny prob  val nz = #nz prob
      val () = PdeInternal.checkSpan (ctx ^ " x", #xMin prob, #xMax prob)
      val () = PdeInternal.checkSpan (ctx ^ " y", #yMin prob, #yMax prob)
      val () = PdeInternal.checkSpan (ctx ^ " z", #zMin prob, #zMax prob)
      val () =
        if nx < 3 orelse ny < 3 orelse nz < 3 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx, ny, nz must be >= 3")
        else ()
      val n = nx * ny * nz
      val () = PdeInternal.checkGridNodes (lim, ctx, n)
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (n * 128))
      val hx = (#xMax prob - #xMin prob) / Real.fromInt (nx - 1)
      val hy = (#yMax prob - #yMin prob) / Real.fromInt (ny - 1)
      val hz = (#zMax prob - #zMin prob) / Real.fromInt (nz - 1)
      val invHx2 = 1.0 / (hx * hx)
      val invHy2 = 1.0 / (hy * hy)
      val invHz2 = 1.0 / (hz * hz)

      val aB = RealArray.array (n, 0.0)
      val aS = RealArray.array (n, 0.0)
      val aW = RealArray.array (n, 0.0)
      val aP = RealArray.array (n, 0.0)
      val aE = RealArray.array (n, 0.0)
      val aN = RealArray.array (n, 0.0)
      val aT = RealArray.array (n, 0.0)
      val rhs = RealArray.array (n, 0.0)

      fun dirVal (i, j, l, x, y, z) : real option =
        let
          fun asDir (Dirichlet3d g) = SOME (g (x, y, z)) | asDir _ = NONE
          val cands =
            (if i = 0 then [asDir (#xMinBc prob)] else [])
            @ (if i = nx - 1 then [asDir (#xMaxBc prob)] else [])
            @ (if j = 0 then [asDir (#yMinBc prob)] else [])
            @ (if j = ny - 1 then [asDir (#yMaxBc prob)] else [])
            @ (if l = 0 then [asDir (#zMinBc prob)] else [])
            @ (if l = nz - 1 then [asDir (#zMaxBc prob)] else [])
          fun firstSome [] = NONE
            | firstSome (SOME v :: _) = SOME v
            | firstSome (NONE :: rs) = firstSome rs
        in firstSome cands end

      fun axis1d (idx : int, nDim : int, h : real, invH2 : real,
                  aC : real, bC : real, aMinus : real, aPlus : real,
                  loBc : bc_3d, hiBc : bc_3d, x : real, y : real, z : real) : real * real * real * real =
        if idx > 0 andalso idx < nDim - 1 then
          let val pe = Real.abs bC * h
          in
            if pe <= 2.0 * Real.max (1.0e~14, Real.abs aC) then
              (~aMinus * invH2 - bC / (2.0 * h), (aMinus + aPlus) * invH2, ~aPlus * invH2 + bC / (2.0 * h), 0.0)
            else if bC > 0.0 then
              (~aMinus * invH2 - bC / h, (aMinus + aPlus) * invH2 + bC / h, ~aPlus * invH2, 0.0)
            else
              (~aMinus * invH2, (aMinus + aPlus) * invH2 - bC / h, ~aPlus * invH2 + bC / h, 0.0)
          end
        else if idx = 0 then
          (case loBc of
             Neumann3d gFn =>
               let val g = gFn (x, y, z)
               in (0.0, 2.0 * aPlus * invH2, ~2.0 * aPlus * invH2, (2.0 * aPlus / h + bC) * g) end
           | Robin3d rFn =>
               let val {alpha, beta, gamma} = rFn (x, y, z)
               in
                 if Real.abs beta < 1.0e~14 then (0.0, alpha, 0.0, gamma)
                 else
                   let val q = alpha / beta val s = gamma / beta
                   in (0.0, 2.0 * aPlus * invH2 + (2.0 * aPlus / h + bC) * q,
                       ~2.0 * aPlus * invH2, (2.0 * aPlus / h + bC) * s) end
               end
           | Dirichlet3d _ => (0.0, 0.0, 0.0, 0.0))
        else
          (case hiBc of
             Neumann3d gFn =>
               let val g = gFn (x, y, z)
               in (~2.0 * aMinus * invH2, 2.0 * aMinus * invH2, 0.0, (2.0 * aMinus / h - bC) * g) end
           | Robin3d rFn =>
               let val {alpha, beta, gamma} = rFn (x, y, z)
               in
                 if Real.abs beta < 1.0e~14 then (0.0, alpha, 0.0, gamma)
                 else
                   let val q = alpha / beta val s = gamma / beta
                   in (~2.0 * aMinus * invH2, 2.0 * aMinus * invH2 + (2.0 * aMinus / h - bC) * q,
                       0.0, (2.0 * aMinus / h - bC) * s) end
               end
           | Dirichlet3d _ => (0.0, 0.0, 0.0, 0.0))

      fun lpK l =
        if l >= nz then ()
        else
          let
            val z = #zMin prob + Real.fromInt l * hz
            fun lpJ j =
              if j >= ny then ()
              else
                let
                  val y = #yMin prob + Real.fromInt j * hy
                  fun lpI i =
                    if i >= nx then ()
                    else
                      let
                        val x = #xMin prob + Real.fromInt i * hx
                        val k = (l * ny + j) * nx + i
                      in
                        case dirVal (i, j, l, x, y, z) of
                          SOME gv => (
                            PdeInternal.checkFiniteReal (ctx ^ " dirichlet", gv);
                            RealArray.update (aP, k, 1.0);
                            RealArray.update (rhs, k, gv);
                            lpI (i + 1)
                          )
                        | NONE =>
                            let
                              val aC = (#a prob) (x, y, z)
                              val bxC = (#bx prob) (x, y, z)
                              val byC = (#by prob) (x, y, z)
                              val bzC = (#bz prob) (x, y, z)
                              val cC = (#c prob) (x, y, z)
                              val fC = (#f prob) (x, y, z)
                              val (wX, pX, eX, rX) = axis1d (i, nx, hx, invHx2, aC, bxC,
                                if i > 0 then (#a prob) (x - 0.5 * hx, y, z) else aC,
                                if i < nx - 1 then (#a prob) (x + 0.5 * hx, y, z) else aC,
                                #xMinBc prob, #xMaxBc prob, x, y, z)
                              val (sY, pY, nY, rY) = axis1d (j, ny, hy, invHy2, aC, byC,
                                if j > 0 then (#a prob) (x, y - 0.5 * hy, z) else aC,
                                if j < ny - 1 then (#a prob) (x, y + 0.5 * hy, z) else aC,
                                #yMinBc prob, #yMaxBc prob, x, y, z)
                              val (bZ, pZ, tZ, rZ) = axis1d (l, nz, hz, invHz2, aC, bzC,
                                if l > 0 then (#a prob) (x, y, z - 0.5 * hz) else aC,
                                if l < nz - 1 then (#a prob) (x, y, z + 0.5 * hz) else aC,
                                #zMinBc prob, #zMaxBc prob, x, y, z)
                            in
                              RealArray.update (aB, k, bZ);
                              RealArray.update (aS, k, sY);
                              RealArray.update (aW, k, wX);
                              RealArray.update (aP, k, pX + pY + pZ + cC);
                              RealArray.update (aE, k, eX);
                              RealArray.update (aN, k, nY);
                              RealArray.update (aT, k, tZ);
                              RealArray.update (rhs, k, fC + rX + rY + rZ);
                              lpI (i + 1)
                            end
                      end
                in lpI 0; lpJ (j + 1) end
          in lpJ 0; lpK (l + 1) end
      val () = lpK 0

      val st : stencil_3d = {
        nx = nx, ny = ny, nz = nz,
        aB = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aB),
        aS = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aS),
        aW = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aW),
        aP = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aP),
        aE = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aE),
        aN = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aN),
        aT = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector aT),
        rhs = Tensor.fromRealVector ([nz, ny, nx], RealArray.vector rhs)
      }
      val mat = stencil3dToSparse st
      val rhs1d = Tensor.fromRealVector ([n], RealArray.vector rhs)
    in
      {stencil = st, matrix = mat, rhs = rhs1d}
    end

  fun assemble3d prob = assemble3dWithLimits PdeLimits.default prob

  (* ---- 4. Algebraic Multigrid + Krylov Wrapper (`solveAmg`) ---- *)

  fun solveAmg {tol : real, maxIter : int, amgOptions : SparsePrecond.amg_options option}
               {matrix : SparseMat.f64, rhs : Tensor.f64, symmetric : bool} =
    let
      val ctx = "PdeElliptic.solveAmg"
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tol must be positive")
        else if maxIter <= 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": maxIter must be positive")
        else ()
      val amgOpts = case amgOptions of SOME a => a | NONE => SparsePrecond.defaultAmgOptions
      val res = PdeInternal.wrapSparse (ctx, fn () =>
        let
          val h = SparsePrecond.setupAmg amgOpts matrix
          val pre = SparsePrecond.amgAsLinearOp h
          val linA = LinearOp.fromSparse matrix
          val kOpts : SparseKrylov.options = {
            rtol = tol,
            atol = tol * 1.0e~2,
            maxIter = maxIter,
            restart = 40,
            outerK = 3,
            s = 4,
            ell = 2,
            damp = 0.0,
            btol = tol,
            conlim = 1.0e8,
            precondSide = SparseKrylov.Left,
            callback = NONE
          }
        in
          if symmetric then
            SparseKrylov.cg kOpts {a = linA, b = rhs, x0 = NONE, precond = SOME pre}
          else
            SparseKrylov.gmres kOpts {a = linA, b = rhs, x0 = NONE, precond = SOME pre}
        end)
    in
      {
        solution = #solution res,
        residualNorm = #residualNorm res,
        iterations = #iterations res,
        converged = #converged res
      }
    end

  (* ---- 5. Geometric Red-Black Gauss-Seidel V/W-Cycle Multigrid (2D & 3D) ---- *)

  type mg_level_2d = {
    nx : int,
    ny : int,
    aS : RealVector.vector,
    aW : RealVector.vector,
    aP : RealVector.vector,
    aE : RealVector.vector,
    aN : RealVector.vector,
    sparse : SparseMat.f64 option
  }

  fun rbGaussSeidel2d (lvl : mg_level_2d, u : RealArray.array, f : RealVector.vector, sweeps : int) : unit =
    let
      val nx = #nx lvl  val ny = #ny lvl
      val aS = #aS lvl  val aW = #aW lvl  val aP = #aP lvl  val aE = #aE lvl  val aN = #aN lvl
      fun sweepColor color =
        let
          fun lpJ j =
            if j >= ny then ()
            else
              let
                fun lpI i =
                  if i >= nx then ()
                  else (
                    if (i + j) mod 2 = color then
                      let
                        val k = j * nx + i
                        val diag = RealVector.sub (aP, k)
                        val sum =
                          RealVector.sub (f, k)
                          - (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                          - (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                          - (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                          - (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                      in
                        if Real.abs diag > 1.0e~30 then
                          RealArray.update (u, k, sum / diag)
                        else ()
                      end
                    else ();
                    lpI (i + 1)
                  )
              in lpI 0; lpJ (j + 1) end
        in lpJ 0 end
      fun lp s = if s >= sweeps then () else (sweepColor 0; sweepColor 1; lp (s + 1))
    in lp 0 end

  fun residual2d (lvl : mg_level_2d, u : RealArray.array, f : RealVector.vector) : RealVector.vector * real =
    let
      val nx = #nx lvl  val ny = #ny lvl
      val n = nx * ny
      val aS = #aS lvl  val aW = #aW lvl  val aP = #aP lvl  val aE = #aE lvl  val aN = #aN lvl
      val r = RealArray.array (n, 0.0)
      fun lpJ (j, acc) =
        if j >= ny then (RealArray.vector r, Math.sqrt acc)
        else
          let
            fun lpI (i, acc2) =
              if i >= nx then lpJ (j + 1, acc2)
              else
                let
                  val k = j * nx + i
                  val au =
                    RealVector.sub (aP, k) * RealArray.sub (u, k)
                    + (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                    + (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                    + (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                    + (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                  val rk = RealVector.sub (f, k) - au
                in
                  RealArray.update (r, k, rk);
                  lpI (i + 1, acc2 + rk * rk)
                end
          in lpI (0, acc) end
    in lpJ (0, 0.0) end

  (* Full-weighting 9-point restriction from (2*m+1) x (2*k+1) fine grid to (m+1) x (k+1) coarse grid *)
  fun restrict2d (fnx : int, fny : int, cnx : int, cny : int, rFine : RealVector.vector) : RealVector.vector =
    let
      val rCoarse = RealArray.array (cnx * cny, 0.0)
      fun rf (i, j) = RealVector.sub (rFine, j * fnx + i)
      fun lpJ jc =
        if jc >= cny then ()
        else
          let
            val jf = 2 * jc
            fun lpI ic =
              if ic >= cnx then ()
              else
                let
                  val ifi = 2 * ic
                  val v =
                    if ic = 0 orelse ic = cnx - 1 orelse jc = 0 orelse jc = cny - 1 then
                      rf (ifi, jf)
                    else
                      0.25 * rf (ifi, jf)
                      + 0.125 * (rf (ifi - 1, jf) + rf (ifi + 1, jf) + rf (ifi, jf - 1) + rf (ifi, jf + 1))
                      + 0.0625 * (rf (ifi - 1, jf - 1) + rf (ifi + 1, jf - 1) + rf (ifi - 1, jf + 1) + rf (ifi + 1, jf + 1))
                in
                  RealArray.update (rCoarse, jc * cnx + ic, v);
                  lpI (ic + 1)
                end
          in lpI 0; lpJ (jc + 1) end
      val () = lpJ 0
    in
      RealArray.vector rCoarse
    end

  (* Bilinear prolongation adding coarse correction eCoarse onto fine u *)
  fun prolongAdd2d (fnx : int, fny : int, cnx : int, cny : int,
                    eCoarse : RealArray.array, uFine : RealArray.array) : unit =
    let
      fun ec (ic, jc) = RealArray.sub (eCoarse, jc * cnx + ic)
      fun lpJ jf =
        if jf >= fny then ()
        else
          let
            val jc = jf div 2
            val oddJ = jf mod 2 = 1
            fun lpI ifi =
              if ifi >= fnx then ()
              else
                let
                  val ic = ifi div 2
                  val oddI = ifi mod 2 = 1
                  val corr =
                    if not oddI andalso not oddJ then ec (ic, jc)
                    else if oddI andalso not oddJ then 0.5 * (ec (ic, jc) + ec (ic + 1, jc))
                    else if not oddI andalso oddJ then 0.5 * (ec (ic, jc) + ec (ic, jc + 1))
                    else 0.25 * (ec (ic, jc) + ec (ic + 1, jc) + ec (ic, jc + 1) + ec (ic + 1, jc + 1))
                  val k = jf * fnx + ifi
                in
                  RealArray.update (uFine, k, RealArray.sub (uFine, k) + corr);
                  lpI (ifi + 1)
                end
          in lpI 0; lpJ (jf + 1) end
    in lpJ 0 end

  fun makeHomogProb2d (prob : elliptic_2d, nx : int, ny : int) : elliptic_2d =
    let
      fun zeroBc (Dirichlet2d _) = Dirichlet2d (fn _ => 0.0)
        | zeroBc (Neumann2d _) = Neumann2d (fn _ => 0.0)
        | zeroBc (Robin2d rFn) = Robin2d (fn p => let val {alpha, beta, ...} = rFn p in {alpha = alpha, beta = beta, gamma = 0.0} end)
    in
      {
        xMin = #xMin prob, xMax = #xMax prob,
        yMin = #yMin prob, yMax = #yMax prob,
        nx = nx, ny = ny,
        a = #a prob, bx = #bx prob, by = #by prob, c = #c prob,
        f = fn _ => 0.0,
        leftBc = zeroBc (#leftBc prob),
        rightBc = zeroBc (#rightBc prob),
        bottomBc = zeroBc (#bottomBc prob),
        topBc = zeroBc (#topBc prob)
      }
    end

  fun solveGeomMg2d (ctx : string, opts : mg_options, cyc : mg_cycle, lim : PdeLimits.t, prob : elliptic_2d) : result_2d =
    let
      val maxLevs = #maxRefinementLevels lim
      fun buildHierarchy (lev : int, curProb : elliptic_2d, acc : mg_level_2d list) : mg_level_2d vector =
        let
          val {stencil, matrix, ...} = assemble2dWithLimits lim curProb
          val nx = #nx stencil  val ny = #ny stencil
          val canCoarsen =
            (lev + 1 < maxLevs)
            andalso (nx >= 5) andalso (ny >= 5)
            andalso ((nx - 1) mod 2 = 0) andalso ((ny - 1) mod 2 = 0)
          val lvl : mg_level_2d = {
            nx = nx, ny = ny,
            aS = Tensor.toRealVector (#aS stencil),
            aW = Tensor.toRealVector (#aW stencil),
            aP = Tensor.toRealVector (#aP stencil),
            aE = Tensor.toRealVector (#aE stencil),
            aN = Tensor.toRealVector (#aN stencil),
            sparse = if canCoarsen then NONE else SOME matrix
          }
        in
          if canCoarsen then
            buildHierarchy (lev + 1, makeHomogProb2d (curProb, (nx + 1) div 2, (ny + 1) div 2), lvl :: acc)
          else
            Vector.fromList (List.rev (lvl :: acc))
        end

      val {rhs = rhsFineTen, ...} = assemble2dWithLimits lim prob
      val rhsFine = Tensor.toRealVector rhsFineTen
      val levels = buildHierarchy (0, prob, [])
      val nLevs = Vector.length levels
      val nFine = #nx prob * #ny prob
      val uFine = RealArray.array (nFine, 0.0)
      val rhsNorm = Real.max (1.0, PdeInternal.vecNorm2 rhsFine)
      val gammaCyc = case cyc of VCycle => 1 | WCycle => 2

      fun mgCycle (lev : int, u : RealArray.array, f : RealVector.vector) : unit =
        let
          val lvl = Vector.sub (levels, lev)
        in
          if lev = nLevs - 1 then
            let
              val mat = Option.valOf (#sparse lvl)
              val n = #nx lvl * #ny lvl
              val sol = Tensor.toRealVector (PdeInternal.wrapSparse (ctx, fn () =>
                SparseDirect.solve SparseDirect.defaultOptions (mat, Tensor.fromRealVector ([n], f))))
              fun cp k = if k >= n then () else (RealArray.update (u, k, RealVector.sub (sol, k)); cp (k + 1))
            in cp 0 end
          else
            let
              val () = rbGaussSeidel2d (lvl, u, f, #preSmooth opts)
              val (res, _) = residual2d (lvl, u, f)
              val nextLvl = Vector.sub (levels, lev + 1)
              val rCoarse = restrict2d (#nx lvl, #ny lvl, #nx nextLvl, #ny nextLvl, res)
              val eCoarse = RealArray.array (#nx nextLvl * #ny nextLvl, 0.0)
              fun subCycles g =
                if g >= gammaCyc then ()
                else (mgCycle (lev + 1, eCoarse, rCoarse); subCycles (g + 1))
              val () = subCycles 0
              val () = prolongAdd2d (#nx lvl, #ny lvl, #nx nextLvl, #ny nextLvl, eCoarse, u)
              val () = rbGaussSeidel2d (lvl, u, f, #postSmooth opts)
            in () end
        end

      val fineLvl = Vector.sub (levels, 0)
      fun outerLoop iter =
        let val (_, resNorm) = residual2d (fineLvl, uFine, rhsFine)
        in
          if resNorm <= #tol opts * rhsNorm then (iter, resNorm, true)
          else if iter >= #maxIter opts then (iter, resNorm, false)
          else (mgCycle (0, uFine, rhsFine); outerLoop (iter + 1))
        end

      val (iters, resNorm, conv) = outerLoop 0
      val cycName = case cyc of VCycle => "V-cycle" | WCycle => "W-cycle"
    in
      {
        method = "Geometric Multigrid 2D (" ^ cycName ^ ")",
        nx = #nx prob,
        ny = #ny prob,
        u = Tensor.fromRealVector ([#ny prob, #nx prob], RealArray.vector uFine),
        residualNorm = resNorm,
        iterations = iters,
        converged = conv
      }
    end

  (* 3D Geometric Red-Black Gauss-Seidel V/W-Cycle Multigrid *)
  type mg_level_3d = {
    nx : int,
    ny : int,
    nz : int,
    aB : RealVector.vector,
    aS : RealVector.vector,
    aW : RealVector.vector,
    aP : RealVector.vector,
    aE : RealVector.vector,
    aN : RealVector.vector,
    aT : RealVector.vector,
    sparse : SparseMat.f64 option
  }

  fun rbGaussSeidel3d (lvl : mg_level_3d, u : RealArray.array, f : RealVector.vector, sweeps : int) : unit =
    let
      val nx = #nx lvl  val ny = #ny lvl  val nz = #nz lvl
      val plane = nx * ny
      val aB = #aB lvl  val aS = #aS lvl  val aW = #aW lvl  val aP = #aP lvl
      val aE = #aE lvl  val aN = #aN lvl  val aT = #aT lvl
      fun sweepColor color =
        let
          fun lpK l =
            if l >= nz then ()
            else
              let
                fun lpJ j =
                  if j >= ny then ()
                  else
                    let
                      fun lpI i =
                        if i >= nx then ()
                        else (
                          if (i + j + l) mod 2 = color then
                            let
                              val k = (l * ny + j) * nx + i
                              val diag = RealVector.sub (aP, k)
                              val sum =
                                RealVector.sub (f, k)
                                - (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                                - (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                                - (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                                - (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                                - (if l > 0 then RealVector.sub (aB, k) * RealArray.sub (u, k - plane) else 0.0)
                                - (if l < nz - 1 then RealVector.sub (aT, k) * RealArray.sub (u, k + plane) else 0.0)
                            in
                              if Real.abs diag > 1.0e~30 then RealArray.update (u, k, sum / diag) else ()
                            end
                          else ();
                          lpI (i + 1)
                        )
                    in lpI 0; lpJ (j + 1) end
              in lpJ 0; lpK (l + 1) end
        in lpK 0 end
      fun lp s = if s >= sweeps then () else (sweepColor 0; sweepColor 1; lp (s + 1))
    in lp 0 end

  fun residual3d (lvl : mg_level_3d, u : RealArray.array, f : RealVector.vector) : RealVector.vector * real =
    let
      val nx = #nx lvl  val ny = #ny lvl  val nz = #nz lvl
      val plane = nx * ny  val n = plane * nz
      val aB = #aB lvl  val aS = #aS lvl  val aW = #aW lvl  val aP = #aP lvl
      val aE = #aE lvl  val aN = #aN lvl  val aT = #aT lvl
      val r = RealArray.array (n, 0.0)
      fun lpK (l, acc) =
        if l >= nz then (RealArray.vector r, Math.sqrt acc)
        else
          let
            fun lpJ (j, acc1) =
              if j >= ny then lpK (l + 1, acc1)
              else
                let
                  fun lpI (i, acc2) =
                    if i >= nx then lpJ (j + 1, acc2)
                    else
                      let
                        val k = (l * ny + j) * nx + i
                        val au =
                          RealVector.sub (aP, k) * RealArray.sub (u, k)
                          + (if i > 0 then RealVector.sub (aW, k) * RealArray.sub (u, k - 1) else 0.0)
                          + (if i < nx - 1 then RealVector.sub (aE, k) * RealArray.sub (u, k + 1) else 0.0)
                          + (if j > 0 then RealVector.sub (aS, k) * RealArray.sub (u, k - nx) else 0.0)
                          + (if j < ny - 1 then RealVector.sub (aN, k) * RealArray.sub (u, k + nx) else 0.0)
                          + (if l > 0 then RealVector.sub (aB, k) * RealArray.sub (u, k - plane) else 0.0)
                          + (if l < nz - 1 then RealVector.sub (aT, k) * RealArray.sub (u, k + plane) else 0.0)
                        val rk = RealVector.sub (f, k) - au
                      in
                        RealArray.update (r, k, rk);
                        lpI (i + 1, acc2 + rk * rk)
                      end
                in lpI (0, acc1) end
          in lpJ (0, acc) end
    in lpK (0, 0.0) end

  (* 27-point full-weighting 3D restriction *)
  fun restrict3d (fnx : int, fny : int, fnz : int, cnx : int, cny : int, cnz : int,
                  rFine : RealVector.vector) : RealVector.vector =
    let
      val rCoarse = RealArray.array (cnx * cny * cnz, 0.0)
      fun rf (i, j, l) = RealVector.sub (rFine, (l * fny + j) * fnx + i)
      fun wt d = if d = 0 then 0.5 else 0.25
      fun lpL lc =
        if lc >= cnz then ()
        else
          let
            val lf = 2 * lc
            fun lpJ jc =
              if jc >= cny then ()
              else
                let
                  val jf = 2 * jc
                  fun lpI ic =
                    if ic >= cnx then ()
                    else
                      let
                        val ifi = 2 * ic
                        val v =
                          if ic = 0 orelse ic = cnx - 1 orelse jc = 0 orelse jc = cny - 1 orelse lc = 0 orelse lc = cnz - 1 then
                            rf (ifi, jf, lf)
                          else
                            let
                              fun sumL (dl, accL) =
                                if dl > 1 then accL
                                else
                                  let
                                    val wl = wt dl
                                    fun sumJ (dj, accJ) =
                                      if dj > 1 then sumL (dl + 1, accJ)
                                      else
                                        let
                                          val wj = wl * wt dj
                                          fun sumI (di, accI) =
                                            if di > 1 then sumJ (dj + 1, accI)
                                            else sumI (di + 1, accI + wj * wt di * rf (ifi + di, jf + dj, lf + dl))
                                        in sumI (~1, accJ) end
                                  in sumJ (~1, accL) end
                            in sumL (~1, 0.0) end
                      in
                        RealArray.update (rCoarse, (lc * cny + jc) * cnx + ic, v);
                        lpI (ic + 1)
                      end
                in lpI 0; lpJ (jc + 1) end
          in lpJ 0; lpL (lc + 1) end
      val () = lpL 0
    in
      RealArray.vector rCoarse
    end

  (* Trilinear prolongation adding coarse correction onto fine 3D array *)
  fun prolongAdd3d (fnx : int, fny : int, fnz : int, cnx : int, cny : int, cnz : int,
                    eCoarse : RealArray.array, uFine : RealArray.array) : unit =
    let
      fun ec (ic, jc, lc) = RealArray.sub (eCoarse, (lc * cny + jc) * cnx + ic)
      fun lpL lf =
        if lf >= fnz then ()
        else
          let
            val lc = lf div 2  val ol = lf mod 2
            val l1 = if ol = 1 then lc + 1 else lc
            fun lpJ jf =
              if jf >= fny then ()
              else
                let
                  val jc = jf div 2  val oj = jf mod 2
                  val j1 = if oj = 1 then jc + 1 else jc
                  fun lpI ifi =
                    if ifi >= fnx then ()
                    else
                      let
                        val ic = ifi div 2  val oi = ifi mod 2
                        val i1 = if oi = 1 then ic + 1 else ic
                        val corr =
                          0.125 * (
                            ec (ic, jc, lc) + ec (i1, jc, lc)
                            + ec (ic, j1, lc) + ec (i1, j1, lc)
                            + ec (ic, jc, l1) + ec (i1, jc, l1)
                            + ec (ic, j1, l1) + ec (i1, j1, l1))
                        val k = (lf * fny + jf) * fnx + ifi
                      in
                        RealArray.update (uFine, k, RealArray.sub (uFine, k) + corr);
                        lpI (ifi + 1)
                      end
                in lpI 0; lpJ (jf + 1) end
          in lpJ 0; lpL (lf + 1) end
    in lpL 0 end

  fun makeHomogProb3d (prob : elliptic_3d, nx : int, ny : int, nz : int) : elliptic_3d =
    let
      fun zeroBc (Dirichlet3d _) = Dirichlet3d (fn _ => 0.0)
        | zeroBc (Neumann3d _) = Neumann3d (fn _ => 0.0)
        | zeroBc (Robin3d rFn) = Robin3d (fn p => let val {alpha, beta, ...} = rFn p in {alpha = alpha, beta = beta, gamma = 0.0} end)
    in
      {
        xMin = #xMin prob, xMax = #xMax prob,
        yMin = #yMin prob, yMax = #yMax prob,
        zMin = #zMin prob, zMax = #zMax prob,
        nx = nx, ny = ny, nz = nz,
        a = #a prob, bx = #bx prob, by = #by prob, bz = #bz prob, c = #c prob,
        f = fn _ => 0.0,
        xMinBc = zeroBc (#xMinBc prob), xMaxBc = zeroBc (#xMaxBc prob),
        yMinBc = zeroBc (#yMinBc prob), yMaxBc = zeroBc (#yMaxBc prob),
        zMinBc = zeroBc (#zMinBc prob), zMaxBc = zeroBc (#zMaxBc prob)
      }
    end

  fun solveGeomMg3d (ctx : string, opts : mg_options, cyc : mg_cycle, lim : PdeLimits.t, prob : elliptic_3d) : result_3d =
    let
      val maxLevs = #maxRefinementLevels lim
      fun buildHierarchy (lev : int, curProb : elliptic_3d, acc : mg_level_3d list) : mg_level_3d vector =
        let
          val {stencil, matrix, ...} = assemble3dWithLimits lim curProb
          val nx = #nx stencil  val ny = #ny stencil  val nz = #nz stencil
          val canCoarsen =
            (lev + 1 < maxLevs)
            andalso (nx >= 5) andalso (ny >= 5) andalso (nz >= 5)
            andalso ((nx - 1) mod 2 = 0) andalso ((ny - 1) mod 2 = 0) andalso ((nz - 1) mod 2 = 0)
          val lvl : mg_level_3d = {
            nx = nx, ny = ny, nz = nz,
            aB = Tensor.toRealVector (#aB stencil),
            aS = Tensor.toRealVector (#aS stencil),
            aW = Tensor.toRealVector (#aW stencil),
            aP = Tensor.toRealVector (#aP stencil),
            aE = Tensor.toRealVector (#aE stencil),
            aN = Tensor.toRealVector (#aN stencil),
            aT = Tensor.toRealVector (#aT stencil),
            sparse = if canCoarsen then NONE else SOME matrix
          }
        in
          if canCoarsen then
            buildHierarchy (lev + 1, makeHomogProb3d (curProb, (nx + 1) div 2, (ny + 1) div 2, (nz + 1) div 2), lvl :: acc)
          else
            Vector.fromList (List.rev (lvl :: acc))
        end

      val {rhs = rhsFineTen, ...} = assemble3dWithLimits lim prob
      val rhsFine = Tensor.toRealVector rhsFineTen
      val levels = buildHierarchy (0, prob, [])
      val nLevs = Vector.length levels
      val nFine = #nx prob * #ny prob * #nz prob
      val uFine = RealArray.array (nFine, 0.0)
      val rhsNorm = Real.max (1.0, PdeInternal.vecNorm2 rhsFine)
      val gammaCyc = case cyc of VCycle => 1 | WCycle => 2

      fun mgCycle (lev : int, u : RealArray.array, f : RealVector.vector) : unit =
        let val lvl = Vector.sub (levels, lev)
        in
          if lev = nLevs - 1 then
            let
              val mat = Option.valOf (#sparse lvl)
              val n = #nx lvl * #ny lvl * #nz lvl
              val sol = Tensor.toRealVector (PdeInternal.wrapSparse (ctx, fn () =>
                SparseDirect.solve SparseDirect.defaultOptions (mat, Tensor.fromRealVector ([n], f))))
              fun cp k = if k >= n then () else (RealArray.update (u, k, RealVector.sub (sol, k)); cp (k + 1))
            in cp 0 end
          else
            let
              val () = rbGaussSeidel3d (lvl, u, f, #preSmooth opts)
              val (res, _) = residual3d (lvl, u, f)
              val nextLvl = Vector.sub (levels, lev + 1)
              val rCoarse = restrict3d (#nx lvl, #ny lvl, #nz lvl, #nx nextLvl, #ny nextLvl, #nz nextLvl, res)
              val eCoarse = RealArray.array (#nx nextLvl * #ny nextLvl * #nz nextLvl, 0.0)
              fun subCycles g = if g >= gammaCyc then () else (mgCycle (lev + 1, eCoarse, rCoarse); subCycles (g + 1))
              val () = subCycles 0
              val () = prolongAdd3d (#nx lvl, #ny lvl, #nz lvl, #nx nextLvl, #ny nextLvl, #nz nextLvl, eCoarse, u)
              val () = rbGaussSeidel3d (lvl, u, f, #postSmooth opts)
            in () end
        end

      val fineLvl = Vector.sub (levels, 0)
      fun outerLoop iter =
        let val (_, resNorm) = residual3d (fineLvl, uFine, rhsFine)
        in
          if resNorm <= #tol opts * rhsNorm then (iter, resNorm, true)
          else if iter >= #maxIter opts then (iter, resNorm, false)
          else (mgCycle (0, uFine, rhsFine); outerLoop (iter + 1))
        end

      val (iters, resNorm, conv) = outerLoop 0
      val cycName = case cyc of VCycle => "V-cycle" | WCycle => "W-cycle"
    in
      {
        method = "Geometric Multigrid 3D (" ^ cycName ^ ")",
        nx = #nx prob,
        ny = #ny prob,
        nz = #nz prob,
        u = Tensor.fromRealVector ([#nz prob, #ny prob, #nx prob], RealArray.vector uFine),
        residualNorm = resNorm,
        iterations = iters,
        converged = conv
      }
    end

  (* ---- 6. High-Level General 2D & 3D Elliptic Dispatchers (d03ed / d03ua) ---- *)

  fun checkMgOpts (ctx : string, opts : mg_options, lim : PdeLimits.t) : unit =
    let
      val () = PdeInternal.checkTimeSteps (lim, ctx, #maxIter opts)
    in
      if #preSmooth opts < 0 orelse #postSmooth opts < 0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": preSmooth and postSmooth must be non-negative")
      else if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tol must be positive")
      else ()
    end

  fun solve2d (opts : mg_options) (prob : elliptic_2d) : result_2d =
    let
      val ctx = "PdeElliptic.solve2d"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkMgOpts (ctx, opts, lim)
    in
      case #solver opts of
        GeometricMg cyc => solveGeomMg2d (ctx, opts, cyc, lim, prob)
      | StoneSip =>
          let
            val {stencil, ...} = assemble2dWithLimits lim prob
            val sipOpts : sip_options = {
              alpha = 0.92, cyclicAlpha = true, omega = 1.0,
              tol = #tol opts, maxIter = #maxIter opts, limits = SOME lim
            }
          in solveSip2d sipOpts stencil end
      | AlgebraicMg =>
          let
            val {matrix, rhs, ...} = assemble2dWithLimits lim prob
            val r = solveAmg {tol = #tol opts, maxIter = #maxIter opts, amgOptions = NONE}
                             {matrix = matrix, rhs = rhs, symmetric = false}
          in
            {
              method = "Algebraic Multigrid 2D (AMG-GMRES)",
              nx = #nx prob, ny = #ny prob,
              u = Tensor.fromRealVector ([#ny prob, #nx prob], Tensor.toRealVector (#solution r)),
              residualNorm = #residualNorm r,
              iterations = #iterations r,
              converged = #converged r
            }
          end
      | DirectSparse =>
          let
            val {matrix, rhs, ...} = assemble2dWithLimits lim prob
            val sol = PdeInternal.wrapSparse (ctx, fn () =>
              SparseDirect.solve SparseDirect.defaultOptions (matrix, rhs))
            val ax = PdeInternal.wrapSparse (ctx, fn () => LinearOp.matvec (LinearOp.fromSparse matrix, sol))
            val rVec = RealVector.tabulate (RealVector.length (Tensor.toRealVector rhs), fn i =>
              RealVector.sub (Tensor.toRealVector rhs, i) - RealVector.sub (Tensor.toRealVector ax, i))
          in
            {
              method = "Direct Sparse 2D",
              nx = #nx prob, ny = #ny prob,
              u = Tensor.fromRealVector ([#ny prob, #nx prob], Tensor.toRealVector sol),
              residualNorm = PdeInternal.vecNorm2 rVec,
              iterations = 1,
              converged = true
            }
          end
    end

  fun solve3d (opts : mg_options) (prob : elliptic_3d) : result_3d =
    let
      val ctx = "PdeElliptic.solve3d"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkMgOpts (ctx, opts, lim)
    in
      case #solver opts of
        GeometricMg cyc => solveGeomMg3d (ctx, opts, cyc, lim, prob)
      | StoneSip =>
          let
            val {stencil, ...} = assemble3dWithLimits lim prob
            val sipOpts : sip_options = {
              alpha = 0.92, cyclicAlpha = true, omega = 1.0,
              tol = #tol opts, maxIter = #maxIter opts, limits = SOME lim
            }
          in solveSip3d sipOpts stencil end
      | AlgebraicMg =>
          let
            val {matrix, rhs, ...} = assemble3dWithLimits lim prob
            val r = solveAmg {tol = #tol opts, maxIter = #maxIter opts, amgOptions = NONE}
                             {matrix = matrix, rhs = rhs, symmetric = false}
          in
            {
              method = "Algebraic Multigrid 3D (AMG-GMRES)",
              nx = #nx prob, ny = #ny prob, nz = #nz prob,
              u = Tensor.fromRealVector ([#nz prob, #ny prob, #nx prob], Tensor.toRealVector (#solution r)),
              residualNorm = #residualNorm r,
              iterations = #iterations r,
              converged = #converged r
            }
          end
      | DirectSparse =>
          let
            val {matrix, rhs, ...} = assemble3dWithLimits lim prob
            val sol = PdeInternal.wrapSparse (ctx, fn () =>
              SparseDirect.solve SparseDirect.defaultOptions (matrix, rhs))
            val ax = PdeInternal.wrapSparse (ctx, fn () => LinearOp.matvec (LinearOp.fromSparse matrix, sol))
            val rVec = RealVector.tabulate (RealVector.length (Tensor.toRealVector rhs), fn i =>
              RealVector.sub (Tensor.toRealVector rhs, i) - RealVector.sub (Tensor.toRealVector ax, i))
          in
            {
              method = "Direct Sparse 3D",
              nx = #nx prob, ny = #ny prob, nz = #nz prob,
              u = Tensor.fromRealVector ([#nz prob, #ny prob, #nx prob], Tensor.toRealVector sol),
              residualNorm = PdeInternal.vecNorm2 rVec,
              iterations = 1,
              converged = true
            }
          end
    end
end
