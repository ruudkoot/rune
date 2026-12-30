(* Regular and singular Sturm-Liouville eigenvalue problems
   `-(p(x) y')' + q(x) y = lambda * w(x) * y` via Pryce scaled Prufer angle
   shooting, interior split-point matching, asymptotic singular-endpoint
   truncation, and L2-normalized eigenfunctions.

   Implements: STURM_LIOUVILLE *)
structure SturmLiouville :> STURM_LIOUVILLE =
struct
  structure I = DiffEqInternal

  datatype endpoint =
      Finite of real
    | NegInf
    | PosInf

  datatype endpoint_bc =
      Regular of {alpha : real, beta : real}
    | SingularAuto
    | SingularTruncated of {cutoff : real}

  type problem = {
    p : real -> real,
    q : real -> real,
    w : real -> real,
    a : endpoint,
    b : endpoint,
    bcA : endpoint_bc,
    bcB : endpoint_bc
  }

  type options = {
    tol : real,
    splitPoint : real option,
    initialBracket : (real * real) option,
    outputNodes : int,
    limits : DiffEqLimits.t option
  }

  type eigenvalue_result = {
    index : int,
    lambda : real,
    estError : real,
    matchPoint : real,
    truncA : real,
    truncB : real,
    iterations : int,
    converged : bool
  }

  type eigenpair_result = {
    index : int,
    lambda : real,
    estError : real,
    matchPoint : real,
    truncA : real,
    truncB : real,
    xs : RealVector.vector,
    ys : RealVector.vector,
    pyps : RealVector.vector,
    eval : real -> real,
    evalPyDeriv : real -> real,
    l2Norm : real,
    iterations : int,
    converged : bool
  }

  val defaultOptions : options = {
    tol = 1.0e~8,
    splitPoint = NONE,
    initialBracket = NONE,
    outputNodes = 201,
    limits = NONE
  }

  fun validateProblem (prob : problem, opts : options, lim : DiffEqLimits.t, k : int) : unit =
    let
      val () =
        if k < 0 then
          DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: eigenvalue index k must be non-negative")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "SturmLiouville: tol must be positive and finite")
        else if #outputNodes opts < 2 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "SturmLiouville: outputNodes must be >= 2")
        else if #outputNodes opts > #maxMeshNodes lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "SturmLiouville: outputNodes exceeds maxMeshNodes")
        else ()
      val () =
        case (#a prob, #b prob) of
          (PosInf, _) => DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: left endpoint cannot be PosInf")
        | (_, NegInf) => DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: right endpoint cannot be NegInf")
        | (Finite xa, Finite xb) =>
            (I.checkFiniteReal ("SturmLiouville a", xa);
             I.checkFiniteReal ("SturmLiouville b", xb);
             if xb <= xa then DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: require a < b") else ())
        | (Finite xa, PosInf) => I.checkFiniteReal ("SturmLiouville a", xa)
        | (NegInf, Finite xb) => I.checkFiniteReal ("SturmLiouville b", xb)
        | (NegInf, PosInf) => ()
      fun chkReg (side, ep, bc) =
        case (ep, bc) of
          (NegInf, Regular _) =>
            DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: infinite " ^ side ^ " endpoint requires SingularAuto or SingularTruncated")
        | (PosInf, Regular _) =>
            DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: infinite " ^ side ^ " endpoint requires SingularAuto or SingularTruncated")
        | (_, Regular {alpha, beta}) =>
            (I.checkFiniteReal ("SturmLiouville alpha", alpha);
             I.checkFiniteReal ("SturmLiouville beta", beta);
             if Real.== (alpha, 0.0) andalso Real.== (beta, 0.0) then
               DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: alpha and beta cannot both be zero")
             else ())
        | (_, SingularTruncated {cutoff}) => I.checkFiniteReal ("SturmLiouville cutoff", cutoff)
        | (_, SingularAuto) => ()
      val () = chkReg ("left", #a prob, #bcA prob)
      val () = chkReg ("right", #b prob, #bcB prob)
    in
      ()
    end

  fun evalCoeff (prob : problem, x : real) : real * real * real =
    let
      val px = #p prob x
      val qx = #q prob x
      val wx = #w prob x
      val () =
        if not (Real.isFinite px) orelse not (Real.isFinite qx) orelse not (Real.isFinite wx) then
          DiffEqError.fail (DiffEqError.NonFiniteInput, "SturmLiouville: non-finite coefficient at x=" ^ Real.toString x)
        else if px <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: p(x) must be strictly positive on interior")
        else if wx <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: w(x) must be strictly positive on interior")
        else ()
    in
      (px, qx, wx)
    end

  (* Left BC angle theta_a in [0, pi) and right BC angle theta_b in (0, pi]
     for alpha * y + beta * (p y') = 0, y = r sin(theta), p y' = r S cos(theta). *)
  fun leftRegularAngle (alpha : real, beta : real, scaleS : real) : real =
    if Real.abs beta <= 1.0e~300 then 0.0
    else
      let
        val raw = Math.atan2 (~(beta * scaleS), alpha)
        val th = if raw < 0.0 then raw + Math.pi else raw
      in
        if th >= Math.pi then th - Math.pi else th
      end

  fun rightRegularAngle (alpha : real, beta : real, scaleS : real) : real =
    if Real.abs beta <= 1.0e~300 then Math.pi
    else
      let
        val raw = Math.atan2 (~(beta * scaleS), alpha)
        val th = if raw <= 0.0 then raw + Math.pi else raw
      in
        if th > Math.pi then th - Math.pi else th
      end

  (* Unified asymptotic singular-endpoint angle:
     - When p*(q - lambda*w) > 0: Frobenius / WKB decaying branch p*y' = +/- sqrt(p*(q - lambda*w)) * y
     - When finite singular and q - lambda*w <= 0: Taylor-regularized branch p*y' = +/- (q - lambda*w) * delta * y
     - When infinite and q - lambda*w <= 0: Dirichlet fallback. *)
  fun leftSingularAngle (prob : problem, ep : endpoint, xL : real, lam : real, scaleS : real) : real =
    let
      val (px, qx, wx) = evalCoeff (prob, xL)
      val diff = qx - lam * wx
    in
      if diff > 0.0 then
        let val s0 = Math.sqrt (px * diff)
        in Math.atan2 (scaleS, s0) end
      else
        case ep of
          Finite a0 =>
            let
              val delta = Real.max (0.0, xL - a0)
              (* p y' = diff * delta * y => (-diff * delta) y + p y' = 0 *)
              val alpha = ~(diff * delta)
            in
              leftRegularAngle (alpha, 1.0, scaleS)
            end
        | _ => 0.0
    end

  fun rightSingularAngle (prob : problem, ep : endpoint, xR : real, lam : real, scaleS : real) : real =
    let
      val (px, qx, wx) = evalCoeff (prob, xR)
      val diff = qx - lam * wx
    in
      if diff > 0.0 then
        let val s0 = Math.sqrt (px * diff)
        in Math.pi - Math.atan2 (scaleS, s0) end
      else
        case ep of
          Finite b0 =>
            let
              val delta = Real.max (0.0, b0 - xR)
              (* p y' = -diff * delta * y => (+diff * delta) y + p y' = 0 *)
              val alpha = diff * delta
            in
              rightRegularAngle (alpha, 1.0, scaleS)
            end
        | _ => Math.pi
    end

  fun bcAngleLeft (prob : problem, xL : real, lam : real, scaleS : real) : real =
    case #bcA prob of
      Regular {alpha, beta} => leftRegularAngle (alpha, beta, scaleS)
    | SingularAuto => leftSingularAngle (prob, #a prob, xL, lam, scaleS)
    | SingularTruncated _ => leftSingularAngle (prob, #a prob, xL, lam, scaleS)

  fun bcAngleRight (prob : problem, xR : real, lam : real, scaleS : real) : real =
    case #bcB prob of
      Regular {alpha, beta} => rightRegularAngle (alpha, beta, scaleS)
    | SingularAuto => rightSingularAngle (prob, #b prob, xR, lam, scaleS)
    | SingularTruncated _ => rightSingularAngle (prob, #b prob, xR, lam, scaleS)

  (* Estimate good Prufer scale S > 0 on [xL, xR] for a given reference lambda *)
  fun chooseScale (prob : problem, xL : real, xR : real, lam : real) : real =
    let
      val m = 17
      fun sample (i, acc) =
        if i >= m then acc
        else
          let
            val x = xL + (xR - xL) * (Real.fromInt i + 0.5) / Real.fromInt m
            val (px, qx, wx) = evalCoeff (prob, x)
            val v = px * Real.abs (lam * wx - qx)
          in
            sample (i + 1, acc + v)
          end
      val avg = sample (0, 0.0) / Real.fromInt m
      val s = Math.sqrt (Real.max (1.0, avg))
    in
      if Real.isFinite s andalso s > 0.0 then s else 1.0
    end

  (* Estimate lower bound for spectrum from min(q/w) on interior samples *)
  fun estimateLambdaShift (prob : problem, xL : real, xR : real) : real * real =
    let
      val m = 25
      fun lp (i, minQw, sumPinv, sumW) =
        if i >= m then (minQw, sumPinv / Real.fromInt m, sumW / Real.fromInt m)
        else
          let
            val x = xL + (xR - xL) * (Real.fromInt i + 0.5) / Real.fromInt m
            val (px, qx, wx) = evalCoeff (prob, x)
            val qw = qx / wx
          in
            lp (i + 1, if i = 0 orelse qw < minQw then qw else minQw,
                sumPinv + 1.0 / px, sumW + wx)
          end
      val (minQw, avgPinv, avgW) = lp (0, 0.0, 0.0, 0.0)
      val len = xR - xL
      val stepEst = Real.max (1.0, Math.pi * Math.pi / (len * len * avgPinv * avgW))
    in
      (minQw, stepEst)
    end

  (* Integrate scaled Prufer angle theta(x) from xStart to xEnd *)
  fun shootTheta (prob : problem, lim : DiffEqLimits.t,
                  xStart : real, xEnd : real, thStart : real,
                  lam : real, scaleS : real, tol : real) : real =
    let
      val rtol = Real.min (1.0e~9, Real.max (1.0e~13, 0.01 * tol))
      val atol = Real.min (1.0e~11, Real.max (1.0e~14, 0.001 * tol))
      val ivpOpts : Ivp.options = {
        method = Ivp.DOP853,
        rtol = rtol,
        atol = atol,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = SOME (0.25 * Real.abs (xEnd - xStart)),
        maxOrder = NONE,
        stiffCheck = false,
        limits = SOME lim
      }
      fun rhs (x, y) =
        let
          val th = RealVector.sub (y, 0)
          val c = Math.cos th
          val s = Math.sin th
          val (px, qx, wx) = evalCoeff (prob, x)
          val dth = (scaleS / px) * c * c + ((lam * wx - qx) / scaleS) * s * s
        in
          RealVector.fromList [dth]
        end
      val sol = Ivp.solve ivpOpts {
        rhs = rhs, t0 = xStart, t1 = xEnd,
        y0 = RealVector.fromList [thStart],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
    in
      RealVector.sub (Vector.sub (#ys sol, Vector.length (#ys sol) - 1), 0)
    end

  (* Solve eigenvalue index k on fixed finite interval [xL, xR] with fixed splitPoint xM *)
  fun solveOnInterval (prob : problem, opts : options, lim : DiffEqLimits.t,
                       k : int, xL : real, xR : real, xM : real, tol : real)
      : real * real * int * bool =
    let
      val target = Real.fromInt k * Math.pi
      val (minQw, stepEst) = estimateLambdaShift (prob, xL, xR)
      val lamGuess = minQw + Real.fromInt ((k + 1) * (k + 1)) * stepEst
      val scale0 = chooseScale (prob, xL, xR, lamGuess)

      fun missWithScale (scaleS : real) (lam : real) : real =
        let
          val thA = bcAngleLeft (prob, xL, lam, scaleS)
          val thB = bcAngleRight (prob, xR, lam, scaleS)
          val thL = shootTheta (prob, lim, xL, xM, thA, lam, scaleS, tol)
          val thR = shootTheta (prob, lim, xR, xM, thB, lam, scaleS, tol)
        in
          (thL - thR) - target
        end

      (* Find strictly sign-changing bracket [lo, hi] where miss(lo) <= 0 <= miss(hi) *)
      val (lo0, hi0, brackIt) =
        case #initialBracket opts of
          SOME (a, b) =>
            let val (l, h) = if a <= b then (a, b) else (b, a)
            in (l, h, 0) end
        | NONE =>
            let
              val f0 = missWithScale scale0
              val startLo = minQw - Real.max (1.0, stepEst)
              val startHi = lamGuess + Real.max (2.0, 2.0 * stepEst)
              fun pushLo (lo, step, it) =
                if it >= 40 then (lo, it)
                else if f0 lo <= 0.0 then (lo, it)
                else pushLo (lo - step, step * 2.0, it + 1)
              fun pushHi (hi, step, it) =
                if it >= 40 then (hi, it)
                else if f0 hi >= 0.0 then (hi, it)
                else pushHi (hi + step, step * 2.0, it + 1)
              val (loB, it1) = pushLo (startLo, Real.max (1.0, stepEst), 0)
              val (hiB, it2) = pushHi (Real.max (loB + 1.0, startHi), Real.max (2.0, 2.0 * stepEst), 0)
            in
              (loB, hiB, it1 + it2)
            end

      (* Refine scale once around midpoint of bracket and solve with Brent *)
      val scale1 = chooseScale (prob, xL, xR, 0.5 * (lo0 + hi0))
      val f1 = missWithScale scale1
      val fLo = f1 lo0
      val fHi = f1 hi0
      val (lo1, hi1) =
        if fLo <= 0.0 andalso fHi >= 0.0 then (lo0, hi0)
        else
          (* Re-expand slightly if scale shift nudged bracket *)
          let
            fun expLo (l, s, it) = if it >= 25 orelse f1 l <= 0.0 then l else expLo (l - s, 2.0 * s, it + 1)
            fun expHi (h, s, it) = if it >= 25 orelse f1 h >= 0.0 then h else expHi (h + s, 2.0 * s, it + 1)
            val span = Real.max (1.0, hi0 - lo0)
          in
            (expLo (lo0, span, 0), expHi (hi0, span, 0))
          end
      val brentTol = Real.max (1.0e~13 * (1.0 + Real.abs lo1 + Real.abs hi1), 0.1 * tol)
      val res = RootFind.brent {f = f1, a = lo1, b = hi1, tol = brentTol, maxIter = 80}
    in
      (#root res, Real.abs (#value res) + brentTol, brackIt + #iterations res, #converged res)
    end

  fun resolveSplit (prob : problem, opts : options, xL : real, xR : real) : real =
    case #splitPoint opts of
      SOME xm =>
        if xm > xL andalso xm < xR then xm
        else 0.5 * (xL + xR)
    | NONE => 0.5 * (xL + xR)

  fun solveEigenvalueCore (opts : options, prob : problem, k : int) : eigenvalue_result =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = validateProblem (prob, opts, lim, k)
      val tol = #tol opts

      val isAutoA = case #bcA prob of SingularAuto => true | _ => false
      val isAutoB = case #bcB prob of SingularAuto => true | _ => false

      fun baseBounds () : real * real =
        let
          val xL0 =
            case (#a prob, #bcA prob) of
              (Finite a0, Regular _) => a0
            | (_, SingularTruncated {cutoff}) => cutoff
            | (Finite a0, SingularAuto) =>
                (case #b prob of
                   Finite b0 => a0 + 1.0e~3 * (b0 - a0)
                 | PosInf => a0 + 1.0e~3
                 | NegInf => a0 + 1.0e~3)
            | (NegInf, SingularAuto) =>
                (case #b prob of
                   Finite b0 => b0 - 8.0
                 | _ => ~8.0)
            | _ => ~8.0
          val xR0 =
            case (#b prob, #bcB prob) of
              (Finite b0, Regular _) => b0
            | (_, SingularTruncated {cutoff}) => cutoff
            | (Finite b0, SingularAuto) =>
                (case #a prob of
                   Finite a0 => b0 - 1.0e~3 * (b0 - a0)
                 | _ => b0 - 1.0e~3)
            | (PosInf, SingularAuto) =>
                (case #a prob of
                   Finite a0 => a0 + 8.0
                 | _ => 8.0)
            | _ => 8.0
          val () =
            if xR0 <= xL0 then
              DiffEqError.fail (DiffEqError.InvalidInput, "SturmLiouville: truncated endpoints satisfy truncA >= truncB")
            else ()
        in
          (xL0, xR0)
        end

      val (xL0, xR0) = baseBounds ()
    in
      if not isAutoA andalso not isAutoB then
        let
          val xM = resolveSplit (prob, opts, xL0, xR0)
          val (lam, err, iters, conv) = solveOnInterval (prob, opts, lim, k, xL0, xR0, xM, tol)
        in
          {index = k, lambda = lam, estError = err, matchPoint = xM,
           truncA = xL0, truncB = xR0, iterations = iters, converged = conv}
        end
      else
        let
          fun shrinkLeft (xL, xR) =
            if not isAutoA then xL
            else
              case #a prob of
                Finite a0 => a0 + 0.1 * (xL - a0)
              | NegInf => xL - Real.max (4.0, 0.5 * (xR - xL))
              | PosInf => xL

          fun shrinkRight (xL, xR) =
            if not isAutoB then xR
            else
              case #b prob of
                Finite b0 => b0 - 0.1 * (b0 - xR)
              | PosInf => xR + Real.max (4.0, 0.5 * (xR - xL))
              | NegInf => xR

          val xM0 = resolveSplit (prob, opts, xL0, xR0)
          val (lam0, _, it0, _) = solveOnInterval (prob, opts, lim, k, xL0, xR0, xM0, Real.max (tol, 1.0e~6))

          fun refine (step, xL, xR, lamPrev, totIt) =
            let
              val xLNext = shrinkLeft (xL, xR)
              val xRNext = shrinkRight (xL, xR)
              val xM = resolveSplit (prob, opts, xLNext, xRNext)
              val subTol = Real.max (tol * 0.25, 1.0e~12)
              val (lamCur, _, itCur, convCur) = solveOnInterval (prob, opts, lim, k, xLNext, xRNext, xM, subTol)
              val diff = Real.abs (lamCur - lamPrev)
              val tot = totIt + itCur
              val relTol = tol * (1.0 + Real.abs lamCur)
            in
              if (convCur andalso diff <= relTol) orelse step >= 6 then
                {index = k, lambda = lamCur, estError = diff, matchPoint = xM,
                 truncA = xLNext, truncB = xRNext, iterations = tot,
                 converged = convCur andalso diff <= 10.0 * relTol}
              else
                refine (step + 1, xLNext, xRNext, lamCur, tot)
            end
        in
          refine (1, xL0, xR0, lam0, it0)
        end
    end

  fun eigenvalue (opts : options) (prob : problem) (k : int) : eigenvalue_result =
    solveEigenvalueCore (opts, prob, k)

  fun spectrum (opts : options) (prob : problem) (ks : int list) : eigenvalue_result list =
    List.map (fn k => solveEigenvalueCore (opts, prob, k)) ks

  (* Recover L2_w-normalized eigenfunction by integrating (theta, rho = ln r)
     from truncA -> matchPoint and truncB -> matchPoint and stitching cleanly. *)
  fun eigenpair (opts : options) (prob : problem) (k : int) : eigenpair_result =
    let
      val lim = I.resolveLimits (#limits opts)
      val evRes = solveEigenvalueCore (opts, prob, k)
      val lam = #lambda evRes
      val xL = #truncA evRes
      val xR = #truncB evRes
      val xM = #matchPoint evRes
      val scaleS = chooseScale (prob, xL, xR, lam)
      val tol = #tol opts
      val rtol = Real.min (1.0e~10, Real.max (1.0e~13, 0.01 * tol))
      val atol = Real.min (1.0e~12, Real.max (1.0e~14, 0.001 * tol))

      fun pruferRhs (x, state) =
        let
          val th = RealVector.sub (state, 0)
          val c = Math.cos th
          val s = Math.sin th
          val (px, qx, wx) = evalCoeff (prob, x)
          val aTerm = scaleS / px
          val bTerm = (lam * wx - qx) / scaleS
          val dth = aTerm * c * c + bTerm * s * s
          val drho = (aTerm - bTerm) * s * c
        in
          RealVector.fromList [dth, drho]
        end

      val ivpOpts : Ivp.options = {
        method = Ivp.DOP853,
        rtol = rtol,
        atol = atol,
        atolVec = NONE,
        initialStep = NONE,
        minStep = 1.0e~14,
        maxStep = SOME (0.1 * (xR - xL)),
        maxOrder = NONE,
        stiffCheck = false,
        limits = SOME lim
      }

      val thA = bcAngleLeft (prob, xL, lam, scaleS)
      val thB = bcAngleRight (prob, xR, lam, scaleS)
      val solL = Ivp.solve ivpOpts {
        rhs = pruferRhs, t0 = xL, t1 = xM,
        y0 = RealVector.fromList [thA, 0.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val solR = Ivp.solve ivpOpts {
        rhs = pruferRhs, t0 = xR, t1 = xM,
        y0 = RealVector.fromList [thB, 0.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val endL = Vector.sub (#ys solL, Vector.length (#ys solL) - 1)
      val endR = Vector.sub (#ys solR, Vector.length (#ys solR) - 1)
      val rhoShiftR = RealVector.sub (endL, 1) - RealVector.sub (endR, 1)
      val signR = if k mod 2 = 0 then 1.0 else ~1.0

      val mOut = #outputNodes opts
      val xs = RealVector.tabulate (mOut, fn i =>
        xL + (xR - xL) * Real.fromInt i / Real.fromInt (mOut - 1))

      (* Sample (theta, rho) and find max rho to avoid exp overflow *)
      val thArr = RealArray.array (mOut, 0.0)
      val rhoArr = RealArray.array (mOut, 0.0)
      val sgnArr = RealArray.array (mOut, 1.0)
      val maxRhoRef = ref Real.negInf
      val () =
        let
          fun fill i =
            if i >= mOut then ()
            else
              let
                val x = RealVector.sub (xs, i)
                val (st, rSh, sg) =
                  if x <= xM then (#eval solL x, 0.0, 1.0)
                  else (#eval solR x, rhoShiftR, signR)
                val th = RealVector.sub (st, 0)
                val rh = RealVector.sub (st, 1) + rSh
              in
                RealArray.update (thArr, i, th);
                RealArray.update (rhoArr, i, rh);
                RealArray.update (sgnArr, i, sg);
                if rh > !maxRhoRef then maxRhoRef := rh else ();
                fill (i + 1)
              end
        in
          fill 0
        end
      val maxRho = !maxRhoRef

      val rawYs = RealVector.tabulate (mOut, fn i =>
        let
          val r = Math.exp (RealArray.sub (rhoArr, i) - maxRho)
          val sg = RealArray.sub (sgnArr, i)
        in
          sg * r * Math.sin (RealArray.sub (thArr, i))
        end)
      val rawPyps = RealVector.tabulate (mOut, fn i =>
        let
          val r = Math.exp (RealArray.sub (rhoArr, i) - maxRho)
          val sg = RealArray.sub (sgnArr, i)
        in
          sg * r * scaleS * Math.cos (RealArray.sub (thArr, i))
        end)

      (* Compute w-weighted L2 norm via composite Simpson on the output grid *)
      val wySq = RealVector.tabulate (mOut, fn i =>
        let
          val x = RealVector.sub (xs, i)
          val y = RealVector.sub (rawYs, i)
          val (_, _, wx) = evalCoeff (prob, x)
        in
          wx * y * y
        end)
      val normSq = Integrate.simpson (xs, wySq)
      val rawNorm = Math.sqrt (Real.max (1.0e~300, normSq))
      val invNorm = 1.0 / rawNorm
      val ys = RealVector.map (fn v => v * invNorm) rawYs
      val pyps = RealVector.map (fn v => v * invNorm) rawPyps
      val yps = RealVector.tabulate (mOut, fn i =>
        let val (px, _, _) = evalCoeff (prob, RealVector.sub (xs, i))
        in RealVector.sub (pyps, i) / px end)
      val pypp = RealVector.tabulate (mOut, fn i =>
        let val (_, qx, wx) = evalCoeff (prob, RealVector.sub (xs, i))
        in (qx - lam * wx) * RealVector.sub (ys, i) end)

      fun evalScalarHermite (vals : RealVector.vector, derivs : RealVector.vector) (x : real) : real =
        let
          val () = I.checkFiniteReal ("SturmLiouville.eval", x)
          val i = Int.max (0, Int.min (mOut - 2, I.findSegment (xs, x)))
          val x0 = RealVector.sub (xs, i)
          val h = RealVector.sub (xs, i + 1) - x0
          val s = if Real.== (h, 0.0) then 0.0 else (x - x0) / h
          val s2 = s * s
          val s3 = s2 * s
        in
          (2.0 * s3 - 3.0 * s2 + 1.0) * RealVector.sub (vals, i)
          + (s3 - 2.0 * s2 + s) * h * RealVector.sub (derivs, i)
          + (~2.0 * s3 + 3.0 * s2) * RealVector.sub (vals, i + 1)
          + (s3 - s2) * h * RealVector.sub (derivs, i + 1)
        end
    in
      {
        index = #index evRes,
        lambda = lam,
        estError = #estError evRes,
        matchPoint = xM,
        truncA = xL,
        truncB = xR,
        xs = xs,
        ys = ys,
        pyps = pyps,
        eval = evalScalarHermite (ys, yps),
        evalPyDeriv = evalScalarHermite (pyps, pypp),
        l2Norm = 1.0,
        iterations = #iterations evRes,
        converged = #converged evRes
      }
    end
end
