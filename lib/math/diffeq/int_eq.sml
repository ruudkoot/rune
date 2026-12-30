(* Integral equation solvers: linear nonsingular Fredholm 2nd-kind (smooth and
   split kernels via El-Gendi Chebyshev and Nystrom Gauss-Legendre with
   Atkinson refinement), linear and nonlinear Volterra 1st- and 2nd-kind
   (Gregory and Brunner collocation), and weakly-singular Abel 1st- and
   2nd-kind via Lubich fractional linear multistep BDF convolution quadrature
   (orders 2-6).

   Implements: INT_EQ *)
structure IntEq :> INT_EQ =
struct
  structure I = DiffEqInternal

  datatype fredholm_method =
      ElGendiChebyshev
    | NystromGaussLegendre

  datatype volterra_method =
      VolterraGregory of int
    | VolterraCollocation of int

  type solution = {
    method : string,
    xs : RealVector.vector,
    ys : RealVector.vector,
    eval : real -> real,
    maxResidual : real,
    nodes : int,
    converged : bool
  }

  type fredholm_options = {
    method : fredholm_method,
    nodes : int,
    tol : real,
    refine : bool,
    limits : DiffEqLimits.t option
  }

  type volterra_options = {
    method : volterra_method,
    steps : int,
    newtonTol : real,
    limits : DiffEqLimits.t option
  }

  type abel_options = {
    order : int,
    steps : int,
    newtonTol : real,
    limits : DiffEqLimits.t option
  }

  val defaultFredholmOptions : fredholm_options = {
    method = ElGendiChebyshev,
    nodes = 33,
    tol = 1.0e~10,
    refine = true,
    limits = NONE
  }

  val defaultVolterraOptions : volterra_options = {
    method = VolterraCollocation 2,
    steps = 64,
    newtonTol = 1.0e~12,
    limits = NONE
  }

  val defaultAbelOptions : abel_options = {
    order = 4,
    steps = 64,
    newtonTol = 1.0e~12,
    limits = NONE
  }

  fun validateInterval (ctx : string, a : real, b : real) : unit =
    (I.checkFiniteReal (ctx ^ " a", a);
     I.checkFiniteReal (ctx ^ " b", b);
     if b <= a then
       DiffEqError.fail (DiffEqError.InvalidInput, ctx ^ ": require a < b")
     else ())

  (* ========================================================================
     1. Fredholm 2nd-Kind: El-Gendi Chebyshev & Nystrom Gauss-Legendre
     ======================================================================== *)

  (* Build Chebyshev coefficients `c[0..m]` from values `ys[0..m]` on ascending
     Chebyshev-Lobatto nodes `u_j = -cos(j*pi/m)`, and return Clenshaw evaluator. *)
  fun chebEvalBuilder (a : real, b : real, ys : RealVector.vector) : real -> real =
    let
      val n = RealVector.length ys
      val m = n - 1
      val invM = 1.0 / Real.fromInt m
      val coeffs = RealVector.tabulate (n, fn k =>
        let
          val sgn = if k mod 2 = 0 then 1.0 else ~1.0
          val kf = Real.fromInt k
          fun lp (j, acc) =
            if j > m then sgn * 2.0 * invM * acc
            else
              let
                val w = if j = 0 orelse j = m then 0.5 else 1.0
                val ang = Real.fromInt j * kf * Math.pi * invM
              in
                lp (j + 1, acc + w * RealVector.sub (ys, j) * Math.cos ang)
              end
          val raw = lp (0, 0.0)
        in
          if k = 0 orelse k = m then 0.5 * raw else raw
        end)
      val mid = 0.5 * (a + b)
      val invHalf = 2.0 / (b - a)
    in
      fn x =>
        let
          val () = I.checkFiniteReal ("IntEq.eval", x)
          val u = (x - mid) * invHalf
          val twoU = 2.0 * u
          fun clenshaw (k, b1, b2) =
            if k <= 0 then RealVector.sub (coeffs, 0) + u * b1 - b2
            else clenshaw (k - 1, RealVector.sub (coeffs, k) + twoU * b1 - b2, b1)
        in
          if n = 1 then RealVector.sub (ys, 0)
          else clenshaw (m, 0.0, 0.0)
        end
    end

  fun solveFredholmOnce (meth : fredholm_method, lim : DiffEqLimits.t,
                         kernel : real * real -> real, g : real -> real,
                         lambda : real, a : real, b : real, n : int)
      : RealVector.vector * RealVector.vector * (real -> real) * real =
    let
      val () =
        if n < 2 then DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.fredholm2: nodes must be >= 2")
        else if n > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.fredholm2: nodes exceeds maxQuadNodes")
        else ()
      val () = I.checkBytes (lim, "IntEq.fredholm2 matrix",
                 IntInf.* (IntInf.fromInt 8, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
      val {nodes = uNodes, weights = uWeights} =
        case meth of
          ElGendiChebyshev => Integrate.clenshawCurtis n
        | NystromGaussLegendre => Integrate.gaussLegendre n
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
      val xs = RealVector.tabulate (n, fn i => mid + half * RealVector.sub (uNodes, i))
      val ws = RealVector.tabulate (n, fn i => half * RealVector.sub (uWeights, i))
      val gVec = RealVector.tabulate (n, fn i => g (RealVector.sub (xs, i)))
      val () = I.checkFiniteVec ("IntEq.fredholm2 g", gVec)
      val mat = RealVector.tabulate (n * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
          val kVal = kernel (RealVector.sub (xs, i), RealVector.sub (xs, j))
          val () = I.checkFiniteReal ("IntEq.fredholm2 kernel", kVal)
          val id = if i = j then 1.0 else 0.0
        in
          id - lambda * RealVector.sub (ws, j) * kVal
        end)
      val lu = I.denseLuFactor (n, mat)
      val ys = I.denseLuSolve (lu, gVec)
      val () = I.checkFiniteVec ("IntEq.fredholm2 solution", ys)

      val evalFn =
        case meth of
          ElGendiChebyshev => chebEvalBuilder (a, b, ys)
        | NystromGaussLegendre =>
            (fn x =>
              let
                val () = I.checkFiniteReal ("IntEq.fredholm2 eval", x)
                fun lp (j, acc) =
                  if j >= n then g x + lambda * acc
                  else lp (j + 1, acc + RealVector.sub (ws, j) * kernel (x, RealVector.sub (xs, j)) * RealVector.sub (ys, j))
              in
                lp (0, 0.0)
              end)

      (* Residual check at interior midpoints using high-order quadrature *)
      val checkN = Int.min (n, 9)
      val maxRes =
        let
          fun lp (i, mR) =
            if i >= checkN then mR
            else
              let
                val x = a + (b - a) * (Real.fromInt i + 0.5) / Real.fromInt checkN
                val yx = evalFn x
                fun quad (j, acc) =
                  if j >= n then acc
                  else quad (j + 1, acc + RealVector.sub (ws, j) * kernel (x, RealVector.sub (xs, j)) * RealVector.sub (ys, j))
                val r = Real.abs (yx - lambda * quad (0, 0.0) - g x)
              in
                lp (i + 1, Real.max (mR, r))
              end
        in
          lp (0, 0.0)
        end
    in
      (xs, ys, evalFn, maxRes)
    end

  fun fredholm2 (opts : fredholm_options) {kernel, g, lambda, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.fredholm2", a, b)
      val () = I.checkFiniteReal ("IntEq.fredholm2 lambda", lambda)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.fredholm2: tol must be positive and finite")
        else ()
      val meth = #method opts
      val methName =
        case meth of
          ElGendiChebyshev => "ElGendiChebyshev"
        | NystromGaussLegendre => "NystromGaussLegendre"
      val n0 = #nodes opts
      val (xs0, ys0, ev0, res0) = solveFredholmOnce (meth, lim, kernel, g, lambda, a, b, n0)
    in
      if not (#refine opts) then
        {method = methName, xs = xs0, ys = ys0, eval = ev0,
         maxResidual = res0, nodes = n0, converged = res0 <= #tol opts * 100.0 + 1.0e~12}
      else
        let
          fun nextN cur =
            case meth of
              ElGendiChebyshev => 2 * cur - 1
            | NystromGaussLegendre => 2 * cur
          fun refineLoop (curN, xsPrev, ysPrev, evPrev, resPrev) =
            let
              val nNext = nextN curN
            in
              if nNext > #maxQuadNodes lim orelse
                 IntInf.> (IntInf.* (IntInf.fromInt 8, IntInf.* (IntInf.fromInt nNext, IntInf.fromInt nNext)), #maxBytes lim) then
                {method = methName, xs = xsPrev, ys = ysPrev, eval = evPrev,
                 maxResidual = resPrev, nodes = curN, converged = resPrev <= #tol opts}
              else
                let
                  val (xsNew, ysNew, evNew, resNew) =
                    solveFredholmOnce (meth, lim, kernel, g, lambda, a, b, nNext)
                  (* Atkinson two-grid error estimate ||y_{2N} - y_N||_inf *)
                  val maxDiff =
                    let
                      val m = RealVector.length xsPrev
                      fun lp (i, d) =
                        if i >= m then d
                        else
                          let val x = RealVector.sub (xsPrev, i)
                          in lp (i + 1, Real.max (d, Real.abs (evNew x - RealVector.sub (ysPrev, i)))) end
                    in
                      lp (0, 0.0)
                    end
                  val estRes = Real.max (resNew, maxDiff)
                in
                  if maxDiff <= #tol opts * (1.0 + I.vecNormInf ysNew) then
                    {method = methName, xs = xsNew, ys = ysNew, eval = evNew,
                     maxResidual = estRes, nodes = nNext, converged = true}
                  else
                    refineLoop (nNext, xsNew, ysNew, evNew, estRes)
                end
            end
        in
          refineLoop (n0, xs0, ys0, ev0, res0)
        end
    end

  (* Build exact El-Gendi Chebyshev forward integration matrix B[i, j] = int_{-1}^{u_i} L_j(t) dt
     on ascending Chebyshev-Lobatto nodes u_j = -cos(j*pi/m), m = n - 1. *)
  fun elGendiForwardMatrix (n : int) : RealVector.vector =
    let
      val m = n - 1
      val invM = 1.0 / Real.fromInt m
      (* Precompute I_k(u_i) = int_{-1}^{u_i} T_k(t) dt for k = 0..m *)
      val intT = RealArray.array (n * n, 0.0)
      val () =
        let
          fun fillI i =
            if i >= n then ()
            else
              let
                val th = Real.fromInt i * Math.pi * invM
                val u = ~(Math.cos th)
                (* T_r(u) = (-1)^r cos(r * th) *)
                fun tVal r =
                  let val c = Math.cos (Real.fromInt r * th)
                  in if r mod 2 = 0 then c else ~c end
                fun fillK k =
                  if k >= n then ()
                  else
                    let
                      val v =
                        if k = 0 then u + 1.0
                        else if k = 1 then 0.5 * (u * u - 1.0)
                        else
                          let
                            val sP = if (k + 1) mod 2 = 0 then 1.0 else ~1.0
                            val sM = if (k - 1) mod 2 = 0 then 1.0 else ~1.0
                            val kp1 = Real.fromInt (2 * (k + 1))
                            val km1 = Real.fromInt (2 * (k - 1))
                          in
                            (tVal (k + 1) - sP) / kp1 - (tVal (k - 1) - sM) / km1
                          end
                    in
                      RealArray.update (intT, i * n + k, v);
                      fillK (k + 1)
                    end
              in
                fillK 0; fillI (i + 1)
              end
        in
          fillI 0
        end
    in
      RealVector.tabulate (n * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
          val epsJ = if j = 0 orelse j = m then 0.5 else 1.0
          val jf = Real.fromInt j
          fun sumK (k, acc) =
            if k >= n then (2.0 * invM) * epsJ * acc
            else
              let
                val epsK = if k = 0 orelse k = m then 0.5 else 1.0
                val sgnK = if k mod 2 = 0 then 1.0 else ~1.0
                val cosJK = Math.cos (jf * Real.fromInt k * Math.pi * invM)
                val ikUi = RealArray.sub (intT, i * n + k)
              in
                sumK (k + 1, acc + epsK * sgnK * cosJK * ikUi)
              end
        in
          sumK (0, 0.0)
        end)
    end

  fun solveFredholmSplitOnce (lim : DiffEqLimits.t,
                              kLower : real * real -> real, kUpper : real * real -> real,
                              g : real -> real, lambda : real, a : real, b : real, n : int)
      : RealVector.vector * RealVector.vector * (real -> real) * real =
    let
      val () =
        if n < 3 then DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.fredholm2Split: nodes must be >= 3")
        else if n > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.fredholm2Split: nodes exceeds maxQuadNodes")
        else ()
      val () = I.checkBytes (lim, "IntEq.fredholm2Split matrix",
                 IntInf.* (IntInf.fromInt 16, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
      val m = n - 1
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
      val xs = RealVector.tabulate (n, fn j =>
        mid - half * Math.cos (Real.fromInt j * Math.pi / Real.fromInt m))
      val bMat = elGendiForwardMatrix n
      val gVec = RealVector.tabulate (n, fn i => g (RealVector.sub (xs, i)))
      val () = I.checkFiniteVec ("IntEq.fredholm2Split g", gVec)
      val mat = RealVector.tabulate (n * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
          val xi = RealVector.sub (xs, i)
          val xj = RealVector.sub (xs, j)
          val bFwd = half * RealVector.sub (bMat, i * n + j)
          val bTot = half * RealVector.sub (bMat, m * n + j)
          val bBwd = bTot - bFwd
          val kl = kLower (xi, xj)
          val ku = kUpper (xi, xj)
          val () = I.checkFiniteReal ("IntEq.fredholm2Split kLower", kl)
          val () = I.checkFiniteReal ("IntEq.fredholm2Split kUpper", ku)
          val id = if i = j then 1.0 else 0.0
        in
          id - lambda * (bFwd * kl + bBwd * ku)
        end)
      val ys = I.denseLuSolve (I.denseLuFactor (n, mat), gVec)
      val () = I.checkFiniteVec ("IntEq.fredholm2Split solution", ys)
      val ev = chebEvalBuilder (a, b, ys)
      (* Verify residual at interior test points via Gauss-Legendre on [a, x] and [x, b] *)
      val {nodes = glN, weights = glW} = Integrate.gaussLegendre (Int.min (n, 16))
      val gn = RealVector.length glN
      fun quadOn (lo, hi, f) =
        let
          val md = 0.5 * (lo + hi) val hf = 0.5 * (hi - lo)
          fun lp (j, acc) =
            if j >= gn then hf * acc
            else lp (j + 1, acc + RealVector.sub (glW, j) * f (md + hf * RealVector.sub (glN, j)))
        in lp (0, 0.0) end
      val maxRes =
        let
          fun lp (i, mR) =
            if i >= 7 then mR
            else
              let
                val x = a + (b - a) * (Real.fromInt i + 0.5) / 7.0
                val i1 = quadOn (a, x, fn t => kLower (x, t) * ev t)
                val i2 = quadOn (x, b, fn t => kUpper (x, t) * ev t)
                val r = Real.abs (ev x - lambda * (i1 + i2) - g x)
              in
                lp (i + 1, Real.max (mR, r))
              end
        in
          lp (0, 0.0)
        end
    in
      (xs, ys, ev, maxRes)
    end

  fun fredholm2Split (opts : fredholm_options) {kLower, kUpper, g, lambda, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.fredholm2Split", a, b)
      val () = I.checkFiniteReal ("IntEq.fredholm2Split lambda", lambda)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.fredholm2Split: tol must be positive and finite")
        else ()
      val n0 = #nodes opts
      val (xs0, ys0, ev0, res0) = solveFredholmSplitOnce (lim, kLower, kUpper, g, lambda, a, b, n0)
    in
      if not (#refine opts) then
        {method = "ElGendiChebyshevSplit", xs = xs0, ys = ys0, eval = ev0,
         maxResidual = res0, nodes = n0, converged = res0 <= #tol opts * 100.0 + 1.0e~12}
      else
        let
          fun refLoop (curN, xsP, ysP, evP, resP) =
            let val nNext = 2 * curN - 1
            in
              if nNext > #maxQuadNodes lim orelse
                 IntInf.> (IntInf.* (IntInf.fromInt 16, IntInf.* (IntInf.fromInt nNext, IntInf.fromInt nNext)), #maxBytes lim) then
                {method = "ElGendiChebyshevSplit", xs = xsP, ys = ysP, eval = evP,
                 maxResidual = resP, nodes = curN, converged = resP <= #tol opts}
              else
                let
                  val (xsN, ysN, evN, resN) = solveFredholmSplitOnce (lim, kLower, kUpper, g, lambda, a, b, nNext)
                  val maxDiff =
                    let
                      val m = RealVector.length xsP
                      fun lp (i, d) =
                        if i >= m then d
                        else lp (i + 1, Real.max (d, Real.abs (evN (RealVector.sub (xsP, i)) - RealVector.sub (ysP, i))))
                    in lp (0, 0.0) end
                in
                  if maxDiff <= #tol opts * (1.0 + I.vecNormInf ysN) then
                    {method = "ElGendiChebyshevSplit", xs = xsN, ys = ysN, eval = evN,
                     maxResidual = Real.max (resN, maxDiff), nodes = nNext, converged = true}
                  else
                    refLoop (nNext, xsN, ysN, evN, Real.max (resN, maxDiff))
                end
            end
        in
          refLoop (n0, xs0, ys0, ev0, res0)
        end
    end

  (* ========================================================================
     2. Scalar Newton helper & piecewise polynomial interpolator
     ======================================================================== *)

  fun solveScalarNewton (f : real -> real, x0 : real, tol : real, maxIt : int) : real * bool =
    let
      fun loop (it, x) =
        let
          val fx = f x
          val () = I.checkFiniteReal ("IntEq scalar Newton", fx)
        in
          if Real.abs fx <= tol then (x, true)
          else if it >= maxIt then (x, Real.abs fx <= tol * 100.0)
          else
            let
              val dx = I.sqrtEps * Real.max (Real.abs x, 1.0)
              val df = (f (x + dx) - fx) / dx
              val () =
                if not (Real.isFinite df) orelse Real.abs df <= 1.0e~300 then
                  DiffEqError.fail (DiffEqError.SingularJacobian, "IntEq: singular scalar derivative in Newton solve")
                else ()
              val step = fx / df
              (* Damped step if residual grows *)
              fun damp (lam, tries) =
                let
                  val xT = x - lam * step
                  val fxT = f xT
                in
                  if (Real.isFinite fxT andalso Real.abs fxT < Real.abs fx) orelse tries >= 8 then xT
                  else damp (0.5 * lam, tries + 1)
                end
              val xNext = damp (1.0, 0)
            in
              if Real.abs (xNext - x) <= 1.0e~14 * (1.0 + Real.abs xNext) then
                (xNext, Real.abs (f xNext) <= tol * 100.0)
              else
                loop (it + 1, xNext)
            end
        end
    in
      loop (0, x0)
    end

  fun solveSmallNewton (m : int, f : RealVector.vector -> RealVector.vector,
                        x0 : RealVector.vector, tol : real, maxIt : int) : RealVector.vector * bool =
    let
      fun loop (it, x) =
        let
          val fx = f x
          val () = I.checkFiniteVec ("IntEq block Newton", fx)
          val rInf = I.vecNormInf fx
          val r2 = I.vecNorm2 fx
        in
          if rInf <= tol then (x, true)
          else if it >= maxIt then (x, rInf <= tol * 100.0)
          else
            let
              val (jMat, _) = I.fdDenseJacobian (f, x, fx)
              val dx = I.denseLuSolve (I.denseLuFactor (m, jMat), I.vecScale (~1.0, fx))
              fun damp (lam, tries) =
                let
                  val xT = I.vecAxpy (lam, dx, x)
                  val fxT = f xT
                  val r2T = I.vecNorm2 fxT
                in
                  if (Real.isFinite r2T andalso r2T < r2) orelse tries >= 8 then xT
                  else damp (0.5 * lam, tries + 1)
                end
              val xNext = damp (1.0, 0)
            in
              if I.vecNormInf dx <= 1.0e~14 * (1.0 + I.vecNormInf xNext) then
                (xNext, I.vecNormInf (f xNext) <= tol * 100.0)
              else
                loop (it + 1, xNext)
            end
        end
    in
      loop (0, x0)
    end

  (* Piecewise local cubic Lagrange evaluator on uniform/monotonic grid `(xs, ys)` *)
  fun gridLagrangeEval (xs : RealVector.vector, ys : RealVector.vector) : real -> real =
    let
      val n = RealVector.length xs
      val st = Int.min (n, 4)
    in
      fn x =>
        let
          val () = I.checkFiniteReal ("IntEq.eval", x)
          val seg = I.findSegment (xs, x)
          val j0 = Int.max (0, Int.min (n - st, seg - (st div 2) + 1))
          fun sumJ (j, acc) =
            if j >= st then acc
            else
              let
                val xj = RealVector.sub (xs, j0 + j)
                fun prod (l, p) =
                  if l >= st then p
                  else if l = j then prod (l + 1, p)
                  else prod (l + 1, p * (x - RealVector.sub (xs, j0 + l)) / (xj - RealVector.sub (xs, j0 + l)))
              in
                sumJ (j + 1, acc + RealVector.sub (ys, j0 + j) * prod (0, 1.0))
              end
        in
          sumJ (0, 0.0)
        end
    end

  (* ========================================================================
     3. Volterra 2nd-Kind: Brunner Collocation & Gregory Block Quadrature
     ======================================================================== *)

  fun solveVolterra2Colloc (lim : DiffEqLimits.t, m : int, steps : int, newtonTol : real,
                            kernel : real * real * real -> real, g : real -> real,
                            a : real, b : real) : solution =
    let
      val () =
        if m < 1 orelse m > 5 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra2: collocation stages m must be in 1..5")
        else ()
      val {nodes = uNodes, weights = uWeights} = Integrate.gaussLegendre m
      (* Map Gauss-Legendre [-1, 1] -> [0, 1] *)
      val cs = RealVector.tabulate (m, fn i => 0.5 * (RealVector.sub (uNodes, i) + 1.0))
      val bs = RealVector.tabulate (m, fn i => 0.5 * RealVector.sub (uWeights, i))
      val h = (b - a) / Real.fromInt steps
      val maxIt = #maxNewtonIter lim

      (* Precompute Lagrange basis values L_j(c_i * c_q) *)
      fun lagrangeAt (j : int, s : real) : real =
        let
          val cj = RealVector.sub (cs, j)
          fun prod (l, acc) =
            if l >= m then acc
            else if l = j then prod (l + 1, acc)
            else prod (l + 1, acc * (s - RealVector.sub (cs, l)) / (cj - RealVector.sub (cs, l)))
        in
          prod (0, 1.0)
        end

      val xs = RealVector.tabulate (steps + 1, fn i => a + Real.fromInt i * h)
      val ysArr = RealArray.array (steps + 1, 0.0)
      val () = RealArray.update (ysArr, 0, g a)
      val stageX = RealArray.array (steps * m, 0.0)
      val stageY = RealArray.array (steps * m, 0.0)
      val allConv = ref true

      fun stepLoop n =
        if n >= steps then ()
        else
          let
            val xn = a + Real.fromInt n * h
            val xni = RealVector.tabulate (m, fn i => xn + RealVector.sub (cs, i) * h)
            (* History integral from [a, xn] evaluated at each collocation node x_{n, i} *)
            val hist = RealVector.tabulate (m, fn i =>
              let
                val x = RealVector.sub (xni, i)
                fun lpR (r, acc) =
                  if r >= n then h * acc
                  else
                    let
                      fun lpJ (j, s) =
                        if j >= m then s
                        else
                          let
                            val idx = r * m + j
                            val kV = kernel (x, RealArray.sub (stageX, idx), RealArray.sub (stageY, idx))
                          in
                            lpJ (j + 1, s + RealVector.sub (bs, j) * kV)
                          end
                    in
                      lpR (r + 1, acc + lpJ (0, 0.0))
                    end
              in
                g x + lpR (0, 0.0)
              end)
            fun blockRes (yStage : RealVector.vector) : RealVector.vector =
              RealVector.tabulate (m, fn i =>
                let
                  val ci = RealVector.sub (cs, i)
                  val xi = RealVector.sub (xni, i)
                  fun quadQ (q, acc) =
                    if q >= m then ci * h * acc
                    else
                      let
                        val s = ci * RealVector.sub (cs, q)
                        val tq = xn + s * h
                        fun interpY (j, yAcc) =
                          if j >= m then yAcc
                          else interpY (j + 1, yAcc + lagrangeAt (j, s) * RealVector.sub (yStage, j))
                        val yq = interpY (0, 0.0)
                      in
                        quadQ (q + 1, acc + RealVector.sub (bs, q) * kernel (xi, tq, yq))
                      end
                in
                  RealVector.sub (yStage, i) - RealVector.sub (hist, i) - quadQ (0, 0.0)
                end)
            val yGuess = RealVector.tabulate (m, fn _ => RealArray.sub (ysArr, n))
            val (yStageSol, ok) = solveSmallNewton (m, blockRes, yGuess, newtonTol, maxIt)
            val () = if not ok then allConv := false else ()
            val () =
              let
                fun store j =
                  if j >= m then ()
                  else
                    (RealArray.update (stageX, n * m + j, RealVector.sub (xni, j));
                     RealArray.update (stageY, n * m + j, RealVector.sub (yStageSol, j));
                     store (j + 1))
              in
                store 0
              end
            (* Superconvergent nodal value y(x_{n+1}) *)
            val xNext = a + Real.fromInt (n + 1) * h
            val yNext =
              let
                fun lpR (r, acc) =
                  if r > n then g xNext + h * acc
                  else
                    let
                      fun lpJ (j, s) =
                        if j >= m then s
                        else
                          let val idx = r * m + j
                          in lpJ (j + 1, s + RealVector.sub (bs, j) * kernel (xNext, RealArray.sub (stageX, idx), RealArray.sub (stageY, idx))) end
                    in
                      lpR (r + 1, acc + lpJ (0, 0.0))
                    end
              in
                lpR (0, 0.0)
              end
            val () = RealArray.update (ysArr, n + 1, yNext)
          in
            stepLoop (n + 1)
          end

      val () = stepLoop 0
      val ys = RealArray.vector ysArr
      val sXVec = RealArray.vector stageX
      val sYVec = RealArray.vector stageY

      (* Iterated Brunner collocation (Nystrom) evaluator: uniformly O(h^(2m)) superconvergent everywhere! *)
      fun evalFn x =
        let
          val () = I.checkFiniteReal ("IntEq.volterra2 eval", x)
        in
          if Real.abs (x - a) <= 1.0e~15 * (1.0 + Real.abs a) then RealVector.sub (ys, 0)
          else if Real.abs (x - b) <= 1.0e~15 * (1.0 + Real.abs b) then RealVector.sub (ys, steps)
          else
            let
              val seg = Int.max (0, Int.min (steps - 1, I.findSegment (xs, x)))
              val xSeg = RealVector.sub (xs, seg)
              val dx = x - xSeg
              fun sumHist (r, acc) =
                if r >= seg then h * acc
                else
                  let
                    fun lpJ (j, s) =
                      if j >= m then s
                      else
                        let val idx = r * m + j
                        in lpJ (j + 1, s + RealVector.sub (bs, j) * kernel (x, RealVector.sub (sXVec, idx), RealVector.sub (sYVec, idx))) end
                  in sumHist (r + 1, acc + lpJ (0, 0.0)) end
              fun sumLoc (q, acc) =
                if q >= m then dx * acc
                else
                  let
                    val tq = xSeg + dx * RealVector.sub (cs, q)
                    val s = (tq - xSeg) / h
                    fun interpY (j, yAcc) =
                      if j >= m then yAcc
                      else interpY (j + 1, yAcc + lagrangeAt (j, s) * RealVector.sub (sYVec, seg * m + j))
                  in
                    sumLoc (q + 1, acc + RealVector.sub (bs, q) * kernel (x, tq, interpY (0, 0.0)))
                  end
            in
              g x + sumHist (0, 0.0) + sumLoc (0, 0.0)
            end
        end

      (* Check residual at the final point x = b *)
      val resEnd =
        let
          fun lpR (r, acc) =
            if r >= steps then h * acc
            else
              let
                fun lpJ (j, s) =
                  if j >= m then s
                  else
                    let val idx = r * m + j
                    in lpJ (j + 1, s + RealVector.sub (bs, j) * kernel (b, RealVector.sub (sXVec, idx), RealVector.sub (sYVec, idx))) end
              in lpR (r + 1, acc + lpJ (0, 0.0)) end
        in
          Real.abs (RealVector.sub (ys, steps) - g b - lpR (0, 0.0))
        end
    in
      {method = "VolterraCollocation(" ^ Int.toString m ^ ")",
       xs = xs, ys = ys, eval = evalFn, maxResidual = resEnd,
       nodes = steps + 1, converged = !allConv}
    end

  (* Exact Newton-Cotes / Lagrange weights for integrating from 0 to n using nodes 0..s *)
  fun lagrangeIntervalWeights (s : int, n : int) : RealVector.vector =
    let
      val {nodes = glN, weights = glW} = Integrate.gaussLegendre (Int.max (4, (s + 3) div 2 + 1))
      val gn = RealVector.length glN
      val half = 0.5 * Real.fromInt n
      val mid = half
    in
      RealVector.tabulate (s + 1, fn j =>
        let
          val jf = Real.fromInt j
          fun evalL u =
            let
              fun prod (l, acc) =
                if l > s then acc
                else if l = j then prod (l + 1, acc)
                else prod (l + 1, acc * (u - Real.fromInt l) / (jf - Real.fromInt l))
            in prod (0, 1.0) end
          fun quad (q, acc) =
            if q >= gn then half * acc
            else quad (q + 1, acc + RealVector.sub (glW, q) * evalL (mid + half * RealVector.sub (glN, q)))
        in
          quad (0, 0.0)
        end)
    end

  fun solveVolterra2Gregory (lim : DiffEqLimits.t, order : int, steps : int, newtonTol : real,
                             kernel : real * real * real -> real, g : real -> real,
                             a : real, b : real) : solution =
    let
      val () =
        if order < 2 orelse order > 5 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra2: Gregory order must be in 2..5")
        else ()
      val h = (b - a) / Real.fromInt steps
      val xs = RealVector.tabulate (steps + 1, fn i => a + Real.fromInt i * h)
      val ysArr = RealArray.array (steps + 1, 0.0)
      val () = RealArray.update (ysArr, 0, g a)
      val maxIt = #maxNewtonIter lim
      val allConv = ref true

      (* Gregory endpoint weights exact up to degree >= order-1 *)
      val wEnd : RealVector.vector =
        case order of
          2 => RealVector.fromList [0.5]
        | 3 => RealVector.fromList [3.0 / 8.0, 7.0 / 6.0, 23.0 / 24.0]
        | 4 => RealVector.fromList [3.0 / 8.0, 7.0 / 6.0, 23.0 / 24.0]
        | _ => RealVector.fromList [95.0 / 288.0, 317.0 / 240.0, 23.0 / 30.0, 793.0 / 720.0, 157.0 / 160.0]
      val mEnd = RealVector.length wEnd
      val startS = Int.min (steps, Int.max (order, 2 * mEnd - 1))

      (* Starting block y_1 .. y_{startS} via exact Lagrange quadrature + block Newton *)
      val wStart = Vector.tabulate (startS, fn idx => lagrangeIntervalWeights (startS, idx + 1))
      val () =
        if startS >= 1 then
          let
            val y0 = RealArray.sub (ysArr, 0)
            fun blockRes (u : RealVector.vector) : RealVector.vector =
              RealVector.tabulate (startS, fn idx =>
                let
                  val nStep = idx + 1
                  val xn = RealVector.sub (xs, nStep)
                  val wRow = Vector.sub (wStart, idx)
                  fun sumJ (j, acc) =
                    if j > startS then acc
                    else
                      let val yj = if j = 0 then y0 else RealVector.sub (u, j - 1)
                      in sumJ (j + 1, acc + RealVector.sub (wRow, j) * kernel (xn, RealVector.sub (xs, j), yj)) end
                in
                  RealVector.sub (u, idx) - g xn - h * sumJ (0, 0.0)
                end)
            val u0 = RealVector.tabulate (startS, fn idx => g (RealVector.sub (xs, idx + 1)))
            val (uSol, ok) = solveSmallNewton (startS, blockRes, u0, newtonTol, maxIt)
            val () = if not ok then allConv := false else ()
            fun cp i =
              if i >= startS then ()
              else (RealArray.update (ysArr, i + 1, RealVector.sub (uSol, i)); cp (i + 1))
          in
            cp 0
          end
        else ()

      (* March step-by-step for n = startS + 1 .. steps using Gregory weights *)
      val wDiag = RealVector.sub (wEnd, 0)
      fun gregWeight (n : int, j : int) : real =
        if j < mEnd then RealVector.sub (wEnd, j)
        else if n - j < mEnd then RealVector.sub (wEnd, n - j)
        else 1.0

      fun march n =
        if n > steps then ()
        else
          let
            val xn = RealVector.sub (xs, n)
            fun sumHist (j, acc) =
              if j >= n then g xn + h * acc
              else sumHist (j + 1, acc + gregWeight (n, j) * kernel (xn, RealVector.sub (xs, j), RealArray.sub (ysArr, j)))
            val baseVal = sumHist (0, 0.0)
            val (ySol, ok) =
              solveScalarNewton (fn yn => yn - baseVal - h * wDiag * kernel (xn, xn, yn),
                                 RealArray.sub (ysArr, n - 1), newtonTol, maxIt)
            val () = if not ok then allConv := false else ()
            val () = RealArray.update (ysArr, n, ySol)
          in
            march (n + 1)
          end
      val () = march (startS + 1)
      val ys = RealArray.vector ysArr
      val ev = gridLagrangeEval (xs, ys)
      val resEnd =
        let
          fun sumJ (j, acc) =
            if j > steps then h * acc
            else sumJ (j + 1, acc + gregWeight (steps, j) * kernel (b, RealVector.sub (xs, j), RealVector.sub (ys, j)))
        in
          Real.abs (RealVector.sub (ys, steps) - g b - sumJ (0, 0.0))
        end
    in
      {method = "VolterraGregory(" ^ Int.toString order ^ ")",
       xs = xs, ys = ys, eval = ev, maxResidual = resEnd,
       nodes = steps + 1, converged = !allConv}
    end

  fun volterra2 (opts : volterra_options) {kernel, g, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.volterra2", a, b)
      val steps = #steps opts
      val () =
        if steps < 1 then DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra2: steps must be >= 1")
        else if steps + 1 > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.volterra2: steps exceeds maxQuadNodes")
        else if not (Real.isFinite (#newtonTol opts)) orelse #newtonTol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra2: newtonTol must be positive and finite")
        else ()
    in
      case #method opts of
        VolterraCollocation m => solveVolterra2Colloc (lim, m, steps, #newtonTol opts, kernel, g, a, b)
      | VolterraGregory p => solveVolterra2Gregory (lim, p, steps, #newtonTol opts, kernel, g, a, b)
    end

  (* ========================================================================
     4. Volterra 1st-Kind: A-Stable Brunner Radau II Collocation
     ======================================================================== *)

  fun volterra1 (opts : volterra_options) {kernel, g, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.volterra1", a, b)
      val steps = #steps opts
      val () =
        if steps < 1 then DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra1: steps must be >= 1")
        else if steps + 1 > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.volterra1: steps exceeds maxQuadNodes")
        else ()
      val m =
        case #method opts of
          VolterraCollocation s =>
            if s < 1 orelse s > 5 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.volterra1: collocation stages must be in 1..5")
            else s
        | VolterraGregory p => Int.max (1, Int.min (5, p))
      val () =
        if Real.abs (kernel (a, a)) <= 1.0e~300 then
          DiffEqError.fail (DiffEqError.SingularJacobian, "IntEq.volterra1: kernel(a, a) = 0")
        else if Real.abs (g a) > 1.0e~6 * (1.0 + Real.abs (g b)) then
          DiffEqError.fail (DiffEqError.InconsistentInitial, "IntEq.volterra1: requires g(a) = 0")
        else ()

      (* Right Radau II nodes on (0, 1] via reflected `Integrate.gaussRadau` (c_m = 1.0 -> unconditional stability!) *)
      val {nodes = radU, weights = radW} = Integrate.gaussRadau m
      val cs = RealVector.tabulate (m, fn i => 0.5 * (1.0 - RealVector.sub (radU, m - 1 - i)))
      val bs = RealVector.tabulate (m, fn i => 0.5 * RealVector.sub (radW, m - 1 - i))
      val {nodes = glU, weights = glW} = Integrate.gaussLegendre (m + 1)
      val glN = RealVector.length glU
      val glC = RealVector.tabulate (glN, fn i => 0.5 * (RealVector.sub (glU, i) + 1.0))
      val glB = RealVector.tabulate (glN, fn i => 0.5 * RealVector.sub (glW, i))

      fun lagrangeAt (j : int, s : real) : real =
        let
          val cj = RealVector.sub (cs, j)
          fun prod (l, acc) =
            if l >= m then acc
            else if l = j then prod (l + 1, acc)
            else prod (l + 1, acc * (s - RealVector.sub (cs, l)) / (cj - RealVector.sub (cs, l)))
        in prod (0, 1.0) end

      val h = (b - a) / Real.fromInt steps
      val xs = RealVector.tabulate (steps + 1, fn i => a + Real.fromInt i * h)
      val ysArr = RealArray.array (steps + 1, 0.0)
      val stageX = RealArray.array (steps * m, 0.0)
      val stageY = RealArray.array (steps * m, 0.0)

      fun stepLoop n =
        if n >= steps then ()
        else
          let
            val xn = a + Real.fromInt n * h
            val xni = RealVector.tabulate (m, fn i => xn + RealVector.sub (cs, i) * h)
            (* Assemble m x m linear system A * Y_n = rhs *)
            val rhsV = RealVector.tabulate (m, fn i =>
              let
                val xi = RealVector.sub (xni, i)
                fun lpR (r, acc) =
                  if r >= n then g xi - h * acc
                  else
                    let
                      fun lpJ (j, s) =
                        if j >= m then s
                        else
                          let val idx = r * m + j
                          in lpJ (j + 1, s + RealVector.sub (bs, j) * kernel (xi, RealArray.sub (stageX, idx)) * RealArray.sub (stageY, idx)) end
                    in lpR (r + 1, acc + lpJ (0, 0.0)) end
              in
                lpR (0, 0.0)
              end)
            val mat = RealVector.tabulate (m * m, fn idx =>
              let
                val i = idx div m
                val j = idx mod m
                val ci = RealVector.sub (cs, i)
                val xi = RealVector.sub (xni, i)
                fun quadQ (q, acc) =
                  if q >= glN then ci * h * acc
                  else
                    let
                      val s = ci * RealVector.sub (glC, q)
                      val tq = xn + s * h
                    in
                      quadQ (q + 1, acc + RealVector.sub (glB, q) * kernel (xi, tq) * lagrangeAt (j, s))
                    end
              in
                quadQ (0, 0.0)
              end)
            val ySol = I.denseLuSolve (I.denseLuFactor (m, mat), rhsV)
            fun store j =
              if j >= m then ()
              else
                (RealArray.update (stageX, n * m + j, RealVector.sub (xni, j));
                 RealArray.update (stageY, n * m + j, RealVector.sub (ySol, j));
                 store (j + 1))
            val () = store 0
            val () = RealArray.update (ysArr, n + 1, RealVector.sub (ySol, m - 1))
          in
            stepLoop (n + 1)
          end

      val () = stepLoop 0
      (* Recover y(a) via Lagrange extrapolation from first interval stages *)
      val y0 =
        let
          fun lp (j, acc) =
            if j >= m then acc
            else lp (j + 1, acc + lagrangeAt (j, 0.0) * RealArray.sub (stageY, j))
        in
          lp (0, 0.0)
        end
      val () = RealArray.update (ysArr, 0, y0)
      val ys = RealArray.vector ysArr
      val sXVec = RealArray.vector stageX
      val sYVec = RealArray.vector stageY

      fun evalFn x =
        let
          val () = I.checkFiniteReal ("IntEq.volterra1 eval", x)
          val seg = Int.max (0, Int.min (steps - 1, I.findSegment (xs, x)))
          val s = (x - RealVector.sub (xs, seg)) / h
          fun lp (j, acc) =
            if j >= m then acc
            else lp (j + 1, acc + lagrangeAt (j, s) * RealVector.sub (sYVec, seg * m + j))
        in
          lp (0, 0.0)
        end

      val resEnd =
        let
          fun lpR (r, acc) =
            if r >= steps then h * acc
            else
              let
                fun lpJ (j, s) =
                  if j >= m then s
                  else
                    let val idx = r * m + j
                    in lpJ (j + 1, s + RealVector.sub (bs, j) * kernel (b, RealVector.sub (sXVec, idx)) * RealVector.sub (sYVec, idx)) end
              in lpR (r + 1, acc + lpJ (0, 0.0)) end
        in
          Real.abs (lpR (0, 0.0) - g b)
        end
    in
      {method = "Volterra1Radau(" ^ Int.toString m ^ ")",
       xs = xs, ys = ys, eval = evalFn, maxResidual = resEnd,
       nodes = steps + 1, converged = true}
    end

  (* ========================================================================
     5. Weakly-Singular Abel 1st & 2nd Kind: Lubich Fractional BDF (orders 2-6)
     ======================================================================== *)

  (* Exact BDF-p generating polynomial delta_p(z) = sum_{m=1}^p (1/m)(1 - z)^m = sum_{j=0}^p d_j z^j *)
  fun bdfGenPoly (p : int) : RealVector.vector =
    let
      val d = RealArray.array (p + 1, 0.0)
      fun addM m =
        if m > p then ()
        else
          let
            val invM = 1.0 / Real.fromInt m
            fun addK (k, binom, sgn) =
              if k > m then ()
              else
                (RealArray.update (d, k, RealArray.sub (d, k) + invM * binom * sgn);
                 addK (k + 1, binom * Real.fromInt (m - k) / Real.fromInt (k + 1), ~sgn))
          in
            addK (0, 1.0, 1.0);
            addM (m + 1)
          end
      val () = addM 1
    in
      RealArray.vector d
    end

  (* Exact Miller recurrence for Lubich fractional BDF convolution weights
     omega(z) = (delta_p(z))^(-beta) = sum_{k=0}^N omega_k z^k. *)
  fun lubichOmega (p : int, beta : real, nSteps : int) : RealVector.vector =
    let
      val d = bdfGenPoly p
      val d0 = RealVector.sub (d, 0)
      val om = RealArray.array (nSteps + 1, 0.0)
      val () = RealArray.update (om, 0, Math.pow (d0, ~beta))
      fun lp k =
        if k > nSteps then ()
        else
          let
            val limJ = Int.min (k, p)
            val kf = Real.fromInt k
            fun sumJ (j, acc) =
              if j > limJ then acc
              else
                let
                  val jf = Real.fromInt j
                  val coeff = jf * (1.0 - beta) - kf
                in
                  sumJ (j + 1, acc + coeff * RealVector.sub (d, j) * RealArray.sub (om, k - j))
                end
          in
            RealArray.update (om, k, sumJ (1, 0.0) / (kf * d0));
            lp (k + 1)
          end
      val () = lp 1
    in
      RealArray.vector om
    end

  fun powIntBase (j : int, gamma : real) : real =
    if j = 0 then
      if Real.== (gamma, 0.0) then 1.0 else 0.0
    else if Real.== (gamma, 0.0) then 1.0
    else Math.pow (Real.fromInt j, gamma)

  (* Build sorted unique exponent list for Lubich starting weights:
     Includes integer powers {0, 1, ..., p-1} plus fractional powers {j*beta < p-1}
     when well-separated from integers so BOTH smooth and singular Mittag-Leffler
     solutions achieve full O(h^p) convergence! *)
  fun lubichExponents (p : int, beta : real, maxCount : int, includeFractional : bool) : RealVector.vector =
    let
      val ints = List.tabulate (p, Real.fromInt)
      val fracs =
        if not includeFractional then []
        else
          let
            val top = Real.fromInt (p - 1)
            fun addFrac (j, acc) =
              let val g = Real.fromInt j * beta
              in
                if g >= top - 0.15 orelse List.length acc >= 3 then acc
                else
                  let
                    val tooClose = List.exists (fn e => Real.abs (e - g) < 0.15) (ints @ acc)
                  in
                    addFrac (j + 1, if tooClose then acc else g :: acc)
                  end
              end
          in
            addFrac (1, [])
          end
      fun insert (x : real, []) = [x]
        | insert (x, y :: ys) = if x <= y then x :: y :: ys else y :: insert (x, ys)
      val sorted = List.foldl insert [] (ints @ fracs)
      fun take (xs, m) = if m <= 0 then [] else case xs of [] => [] | h :: t => h :: take (t, m - 1)
    in
      RealVector.fromList (take (sorted, Int.min (maxCount, List.length sorted)))
    end

  fun abel2 (opts : abel_options) {alpha, kernel, g, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.abel2", a, b)
      val () = I.checkFiniteReal ("IntEq.abel2 alpha", alpha)
      val () =
        if alpha <= 0.0 orelse alpha >= 1.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel2: alpha must lie strictly in (0, 1)")
        else ()
      val p = #order opts
      val steps = #steps opts
      val () =
        if p < 2 orelse p > 6 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel2: order must be in 2..6")
        else if steps < p then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel2: steps must be >= order")
        else if steps + 1 > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.abel2: steps exceeds maxQuadNodes")
        else if not (Real.isFinite (#newtonTol opts)) orelse #newtonTol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel2: newtonTol must be positive and finite")
        else ()

      val beta = 1.0 - alpha
      val gamBeta = Special.gamma beta
      val h = (b - a) / Real.fromInt steps
      val scaleH = gamBeta * Math.pow (h, beta)
      val om = lubichOmega (p, beta, steps)
      val exps = lubichExponents (p, beta, Int.min (steps, p + 3), true)
      val nExp = RealVector.length exps
      val s = nExp - 1 (* Starting weights w_{n, j} for j = 0 .. s *)

      (* Pre-factor Vandermonde matrix V[m, j] = j^{gamma_m} (m, j = 0..s) ONCE! *)
      val vMat = RealVector.tabulate (nExp * nExp, fn idx =>
        powIntBase (idx mod nExp, RealVector.sub (exps, idx div nExp)))
      val vLu = I.denseLuFactor (nExp, vMat)
      val gamRatio = RealVector.tabulate (nExp, fn m =>
        let val gm = RealVector.sub (exps, m)
        in Special.gamma (gm + 1.0) / Special.gamma (gm + 1.0 + beta) end)

      fun startingWeightsAt (n : int) : RealVector.vector =
        let
          val rhs = RealVector.tabulate (nExp, fn m =>
            let
              val gm = RealVector.sub (exps, m)
              val exactM = RealVector.sub (gamRatio, m) * Math.pow (Real.fromInt n, gm + beta)
              fun convSum (j, acc) =
                if j > n then acc
                else convSum (j + 1, acc + RealVector.sub (om, n - j) * powIntBase (j, gm))
            in
              exactM - convSum (0, 0.0)
            end)
        in
          I.denseLuSolve (vLu, rhs)
        end

      val xs = RealVector.tabulate (steps + 1, fn i => a + Real.fromInt i * h)
      val ysArr = RealArray.array (steps + 1, 0.0)
      val y0 = g a
      val () = I.checkFiniteReal ("IntEq.abel2 g(a)", y0)
      val () = RealArray.update (ysArr, 0, y0)
      val maxIt = #maxNewtonIter lim
      val nTol = #newtonTol opts
      val allConv = ref true

      (* Solve starting block y_1 .. y_s simultaneously via damped Newton *)
      val wStartBlock = Vector.tabulate (s, fn idx => startingWeightsAt (idx + 1))
      val () =
        if s >= 1 then
          let
            fun blockRes (u : RealVector.vector) : RealVector.vector =
              RealVector.tabulate (s, fn idx =>
                let
                  val nStep = idx + 1
                  val xn = RealVector.sub (xs, nStep)
                  val wRow = Vector.sub (wStartBlock, idx)
                  fun sumJ (j, acc) =
                    if j > s then acc
                    else
                      let
                        val yj = if j = 0 then y0 else RealVector.sub (u, j - 1)
                        val wTot = RealVector.sub (wRow, j) + (if j <= nStep then RealVector.sub (om, nStep - j) else 0.0)
                      in
                        sumJ (j + 1, acc + wTot * kernel (xn, RealVector.sub (xs, j), yj))
                      end
                in
                  RealVector.sub (u, idx) - g xn - scaleH * sumJ (0, 0.0)
                end)
            val u0 = RealVector.tabulate (s, fn idx => g (RealVector.sub (xs, idx + 1)))
            val (uSol, ok) = solveSmallNewton (s, blockRes, u0, nTol, maxIt)
            val () = if not ok then allConv := false else ()
            fun cp i =
              if i >= s then ()
              else (RealArray.update (ysArr, i + 1, RealVector.sub (uSol, i)); cp (i + 1))
          in
            cp 0
          end
        else ()

      (* March step-by-step for n = s + 1 .. steps *)
      val om0 = RealVector.sub (om, 0)
      fun march n =
        if n > steps then ()
        else
          let
            val xn = RealVector.sub (xs, n)
            val wStart = startingWeightsAt n
            fun sumHist (j, acc) =
              if j >= n then g xn + scaleH * acc
              else
                let
                  val wj = RealVector.sub (om, n - j) + (if j <= s then RealVector.sub (wStart, j) else 0.0)
                  val kv = kernel (xn, RealVector.sub (xs, j), RealArray.sub (ysArr, j))
                in
                  sumHist (j + 1, acc + wj * kv)
                end
            val baseVal = sumHist (0, 0.0)
            val (ySol, ok) =
              solveScalarNewton (fn yn => yn - baseVal - scaleH * om0 * kernel (xn, xn, yn),
                                 RealArray.sub (ysArr, n - 1), nTol, maxIt)
            val () = if not ok then allConv := false else ()
            val () = RealArray.update (ysArr, n, ySol)
          in
            march (n + 1)
          end

      val () = march (s + 1)
      val ys = RealArray.vector ysArr
      val ev = gridLagrangeEval (xs, ys)

      val resEnd =
        let
          val wEnd = startingWeightsAt steps
          fun sumJ (j, acc) =
            if j > steps then scaleH * acc
            else
              let val wj = RealVector.sub (om, steps - j) + (if j <= s then RealVector.sub (wEnd, j) else 0.0)
              in sumJ (j + 1, acc + wj * kernel (b, RealVector.sub (xs, j), RealVector.sub (ys, j))) end
        in
          Real.abs (RealVector.sub (ys, steps) - g b - sumJ (0, 0.0))
        end
    in
      {method = "LubichAbel2BDF(" ^ Int.toString p ^ ")",
       xs = xs, ys = ys, eval = ev, maxResidual = resEnd,
       nodes = steps + 1, converged = !allConv}
    end

  (* Weakly-singular Abel 1st-kind via Lubich fractional BDF (open at j = 0) *)
  fun abel1 (opts : abel_options) {alpha, kernel, g, a, b} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateInterval ("IntEq.abel1", a, b)
      val () = I.checkFiniteReal ("IntEq.abel1 alpha", alpha)
      val () =
        if alpha <= 0.0 orelse alpha >= 1.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel1: alpha must lie strictly in (0, 1)")
        else ()
      val p = #order opts
      val steps = #steps opts
      val () =
        if p < 2 orelse p > 6 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel1: order must be in 2..6")
        else if steps < p then
          DiffEqError.fail (DiffEqError.InvalidConfig, "IntEq.abel1: steps must be >= order")
        else if steps + 1 > #maxQuadNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "IntEq.abel1: steps exceeds maxQuadNodes")
        else if Real.abs (kernel (a, a)) <= 1.0e~300 then
          DiffEqError.fail (DiffEqError.SingularJacobian, "IntEq.abel1: kernel(a, a) = 0")
        else ()

      val beta = 1.0 - alpha
      val gamBeta = Special.gamma beta
      val h = (b - a) / Real.fromInt steps
      val scaleH = gamBeta * Math.pow (h, beta)
      val om = lubichOmega (p, beta, steps)
      (* Open-at-0 starting weights w_{n, j} for j = 1..p matching integer powers 0..p-1 *)
      val s = p
      val vMat = RealVector.tabulate (s * s, fn idx =>
        let val m = idx div s val j = (idx mod s) + 1
        in powIntBase (j, Real.fromInt m) end)
      val vLu = I.denseLuFactor (s, vMat)
      val gamRatio = RealVector.tabulate (s, fn m =>
        let val mf = Real.fromInt m
        in Special.gamma (mf + 1.0) / Special.gamma (mf + 1.0 + beta) end)

      fun openStartingWeightsAt (n : int) : RealVector.vector =
        let
          val rhs = RealVector.tabulate (s, fn m =>
            let
              val mf = Real.fromInt m
              val exactM = RealVector.sub (gamRatio, m) * Math.pow (Real.fromInt n, mf + beta)
              fun convSum (j, acc) =
                if j > n then acc
                else convSum (j + 1, acc + RealVector.sub (om, n - j) * powIntBase (j, mf))
            in
              exactM - convSum (1, 0.0)
            end)
        in
          I.denseLuSolve (vLu, rhs)
        end

      val xs = RealVector.tabulate (steps + 1, fn i => a + Real.fromInt i * h)
      val ysArr = RealArray.array (steps + 1, 0.0)

      (* Solve s x s linear starting block for y_1 .. y_s *)
      val wRows = Vector.tabulate (s, fn idx => openStartingWeightsAt (idx + 1))
      val startMat = RealVector.tabulate (s * s, fn idx =>
        let
          val row = idx div s
          val col = idx mod s
          val nStep = row + 1
          val jNode = col + 1
          val wj = RealVector.sub (Vector.sub (wRows, row), col)
                   + (if jNode <= nStep then RealVector.sub (om, nStep - jNode) else 0.0)
        in
          scaleH * wj * kernel (RealVector.sub (xs, nStep), RealVector.sub (xs, jNode))
        end)
      val startRhs = RealVector.tabulate (s, fn row => g (RealVector.sub (xs, row + 1)))
      val yStart = I.denseLuSolve (I.denseLuFactor (s, startMat), startRhs)
      val () =
        let fun cp i = if i >= s then () else (RealArray.update (ysArr, i + 1, RealVector.sub (yStart, i)); cp (i + 1))
        in cp 0 end

      (* March linearly for n = s + 1 .. steps *)
      val om0 = RealVector.sub (om, 0)
      fun march n =
        if n > steps then ()
        else
          let
            val xn = RealVector.sub (xs, n)
            val wSt = openStartingWeightsAt n
            fun sumHist (j, acc) =
              if j >= n then acc
              else
                let
                  val wj = RealVector.sub (om, n - j) + (if j <= s then RealVector.sub (wSt, j - 1) else 0.0)
                in
                  sumHist (j + 1, acc + wj * kernel (xn, RealVector.sub (xs, j)) * RealArray.sub (ysArr, j))
                end
            val diag = scaleH * om0 * kernel (xn, xn)
            val () =
              if not (Real.isFinite diag) orelse Real.abs diag <= 1.0e~300 then
                DiffEqError.fail (DiffEqError.SingularJacobian, "IntEq.abel1: zero diagonal kernel(x, x)")
              else ()
            val yn = (g xn - scaleH * sumHist (1, 0.0)) / diag
            val () = RealArray.update (ysArr, n, yn)
          in
            march (n + 1)
          end
      val () = march (s + 1)

      (* Recover y(a) to O(h^p) by Lagrange extrapolation from y_1 .. y_s *)
      val y0 =
        let
          fun sumJ (j, acc) =
            if j > s then acc
            else
              let
                val jf = Real.fromInt j
                fun prod (l, pr) =
                  if l > s then pr
                  else if l = j then prod (l + 1, pr)
                  else prod (l + 1, pr * (~(Real.fromInt l)) / (jf - Real.fromInt l))
              in
                sumJ (j + 1, acc + RealArray.sub (ysArr, j) * prod (1, 1.0))
              end
        in
          sumJ (1, 0.0)
        end
      val () = RealArray.update (ysArr, 0, y0)
      val ys = RealArray.vector ysArr
      val ev = gridLagrangeEval (xs, ys)

      val resEnd =
        let
          val wEnd = openStartingWeightsAt steps
          fun sumJ (j, acc) =
            if j > steps then scaleH * acc
            else
              let val wj = RealVector.sub (om, steps - j) + (if j <= s then RealVector.sub (wEnd, j - 1) else 0.0)
              in sumJ (j + 1, acc + wj * kernel (b, RealVector.sub (xs, j)) * RealVector.sub (ys, j)) end
        in
          Real.abs (sumJ (1, 0.0) - g b)
        end
    in
      {method = "LubichAbel1BDF(" ^ Int.toString p ^ ")",
       xs = xs, ys = ys, eval = ev, maxResidual = resEnd,
       nodes = steps + 1, converged = true}
    end
end
