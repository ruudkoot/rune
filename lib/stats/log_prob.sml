(* Differentiable scalar total log-probability functions over `Autograd.f64`
   for univariate, discrete-observation, and multivariate distributions.

   Implements: LOG_PROB *)
structure LogProb :> LOG_PROB =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure GL = GradLapack

  val twoPi = 2.0 * Math.pi
  val lnTwo = Math.ln 2.0
  val lnPi = Math.ln Math.pi
  val halfLnTwoPi = 0.5 * Math.ln twoPi
  val halfLnTwoOverPi = 0.5 * Math.ln (2.0 / Math.pi)
  val lnTwoOverPi = Math.ln (2.0 / Math.pi)

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.NotPositiveDefinite => StatsError.SingularMatrix
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | AutogradError.AutogradError {code, message} =>
             let
               val sc =
                 case code of
                   AutogradError.ShapeMismatch => StatsError.ShapeMismatch
                 | AutogradError.NonFiniteGradient => StatsError.NonFiniteInput
                 | AutogradError.DegenerateSpectrum => StatsError.SingularMatrix
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  fun scalarC (r : real) : A.f64 =
    A.const (T.scalar D.f64 r)

  fun sumAll (v : A.f64) : A.f64 =
    A.sum {axes = NONE, keepdims = false} v

  fun checkFiniteRealVec (name : string, t : T.f64) : RealVector.vector =
    if T.size t = 0 then
      StatsError.fail (StatsError.EmptyData, name ^ " must not be empty")
    else
      let
        val v = T.toRealVector t
        val n = RealVector.length v
        fun loop i =
          if i >= n then v
          else if not (Real.isFinite (RealVector.sub (v, i))) then
            StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
          else loop (i + 1)
      in
        loop 0
      end

  fun checkPosVar (name : string, v : A.f64) : unit =
    let
      val rv = checkFiniteRealVec (name, A.primal v)
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else if RealVector.sub (rv, i) <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, name ^ " must be > 0")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkNonNegVar (name : string, v : A.f64) : unit =
    let
      val rv = checkFiniteRealVec (name, A.primal v)
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else if RealVector.sub (rv, i) < 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, name ^ " must be >= 0")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkOpenUnitVar (name : string, v : A.f64) : unit =
    let
      val rv = checkFiniteRealVec (name, A.primal v)
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else
          let val x = RealVector.sub (rv, i)
          in
            if x <= 0.0 orelse x >= 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, name ^ " must lie in (0, 1)")
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun checkFiniteVar (name : string, v : A.f64) : unit =
    ignore (checkFiniteRealVec (name, A.primal v))

  fun isIntVal (x : real) : bool =
    Real.isFinite x andalso Real.abs (x - Real.realRound x) <= 1.0e~12

  fun checkBinaryTensor (name : string, t : T.f64) : unit =
    let
      val rv = checkFiniteRealVec (name, t)
      val n = RealVector.length rv
      fun loop i =
        if i >= n then ()
        else
          let val x = RealVector.sub (rv, i)
          in
            if Real.abs x <= 1.0e~12 orelse Real.abs (x - 1.0) <= 1.0e~12 then
              loop (i + 1)
            else
              StatsError.fail (StatsError.InvalidDistribution, name ^ " must be 0 or 1")
          end
    in
      loop 0
    end

  fun checkNonNegIntTensor (name : string, t : T.f64) : RealVector.vector =
    let
      val rv = checkFiniteRealVec (name, t)
      val n = RealVector.length rv
      fun loop i =
        if i >= n then rv
        else
          let val x = RealVector.sub (rv, i)
          in
            if not (isIntVal x) orelse x < ~1.0e~12 then
              StatsError.fail (StatsError.InvalidDistribution, name ^ " must contain non-negative integers")
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun checkLowerCholTensor (name : string, l : T.f64) : int =
    case T.shape l of
      [d, d2] =>
        if d <> d2 orelse d < 1 then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " must be square [d, d] with d >= 1")
        else
          let
            val lv = checkFiniteRealVec (name, l)
            fun chk (i, j) =
              if i >= d then d
              else if j >= d then chk (i + 1, 0)
              else
                let val v = RealVector.sub (lv, i * d + j)
                in
                  if j > i andalso Real.abs v > 1.0e~8 then
                    StatsError.fail (StatsError.InvalidDistribution, name ^ " must be lower triangular")
                  else if j = i andalso v <= 0.0 then
                    StatsError.fail (StatsError.InvalidDistribution, name ^ " diagonal must be > 0")
                  else chk (i, j + 1)
                end
          in
            chk (0, 0)
          end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be rank-2 [d, d]")

  fun extractDiagVar (m : A.f64, d : int) : A.f64 =
    let
      val eye = A.const (T.identity D.f64 d)
    in
      A.sum {axes = SOME [1], keepdims = false} (A.mul (m, eye))
    end

  fun multiGammaLog (d : int, a : real) : real =
    let
      val halfConst = 0.25 * Real.fromInt (d * (d - 1)) * lnPi
      fun loop (j, acc) =
        if j >= d then acc
        else loop (j + 1, acc + Special.lgamma (a - 0.5 * Real.fromInt j))
    in
      halfConst + loop (0, 0.0)
    end

  fun lkjLogZ (k : int, eta : real) : real =
    let
      val fk = Real.fromInt k
      fun loop (i, acc) =
        if i > k then acc
        else
          let val fi = Real.fromInt i
          in
            loop (i + 1, acc + 0.5 * (fi - 1.0) * lnPi
                             + Special.lgamma (0.5 * (fk - fi) + eta)
                             - Special.lgamma (0.5 * (fk - 1.0) + eta))
          end
    in
      loop (2, 0.0)
    end

  (* ---- Univariate Continuous ---- *)

  fun normal {mu, sigma} x =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("normal.mu", mu)
        val () = checkPosVar ("normal.sigma", sigma)
        val () = checkFiniteVar ("normal.x", x)
        val z = A.divOp (A.sub (x, mu), sigma)
        val lp = A.sub (A.sub (scalarC (~halfLnTwoPi), A.ln sigma),
                        A.scale (0.5, A.mul (z, z)))
      in
        sumAll lp
      end)

  fun studentT {df, loc, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("studentT.df", df)
        val () = checkFiniteVar ("studentT.loc", loc)
        val () = checkPosVar ("studentT.scale", scale)
        val () = checkFiniteVar ("studentT.x", x)
        val halfDf = A.scale (0.5, df)
        val halfDfP1 = A.scale (0.5, A.add (df, scalarC 1.0))
        val z = A.divOp (A.sub (x, loc), scale)
        val quad = A.divOp (A.mul (z, z), df)
        val normC = A.sub (A.sub (A.lgamma halfDfP1, A.lgamma halfDf),
                           A.add (A.scale (0.5, A.ln (A.scale (Math.pi, df))), A.ln scale))
        val lp = A.sub (normC, A.mul (halfDfP1, A.log1p quad))
      in
        sumAll lp
      end)

  fun halfNormal {sigma} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("halfNormal.sigma", sigma)
        val () = checkNonNegVar ("halfNormal.x", x)
        val z = A.divOp (x, sigma)
        val lp = A.sub (A.sub (scalarC halfLnTwoOverPi, A.ln sigma),
                        A.scale (0.5, A.mul (z, z)))
      in
        sumAll lp
      end)

  fun halfCauchy {scale} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("halfCauchy.scale", scale)
        val () = checkNonNegVar ("halfCauchy.x", x)
        val z = A.divOp (x, scale)
        val lp = A.sub (A.sub (scalarC lnTwoOverPi, A.ln scale),
                        A.log1p (A.mul (z, z)))
      in
        sumAll lp
      end)

  fun halfStudentT {df, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("halfStudentT.df", df)
        val () = checkPosVar ("halfStudentT.scale", scale)
        val () = checkNonNegVar ("halfStudentT.x", x)
        val halfDf = A.scale (0.5, df)
        val halfDfP1 = A.scale (0.5, A.add (df, scalarC 1.0))
        val z = A.divOp (x, scale)
        val quad = A.divOp (A.mul (z, z), df)
        val normC = A.sub (A.add (scalarC lnTwo, A.sub (A.lgamma halfDfP1, A.lgamma halfDf)),
                           A.add (A.scale (0.5, A.ln (A.scale (Math.pi, df))), A.ln scale))
        val lp = A.sub (normC, A.mul (halfDfP1, A.log1p quad))
      in
        sumAll lp
      end)

  fun exponential {rate} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("exponential.rate", rate)
        val () = checkNonNegVar ("exponential.x", x)
        val lp = A.sub (A.ln rate, A.mul (rate, x))
      in
        sumAll lp
      end)

  fun gamma {shape, rate} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("gamma.shape", shape)
        val () = checkPosVar ("gamma.rate", rate)
        val () = checkPosVar ("gamma.x", x)
        val lp = A.sub (A.add (A.mul (shape, A.ln rate),
                               A.mul (A.sub (shape, scalarC 1.0), A.ln x)),
                        A.add (A.lgamma shape, A.mul (rate, x)))
      in
        sumAll lp
      end)

  fun invGamma {shape, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("invGamma.shape", shape)
        val () = checkPosVar ("invGamma.scale", scale)
        val () = checkPosVar ("invGamma.x", x)
        val lp = A.sub (A.mul (shape, A.ln scale),
                        A.add (A.lgamma shape,
                               A.add (A.mul (A.add (shape, scalarC 1.0), A.ln x),
                                      A.divOp (scale, x))))
      in
        sumAll lp
      end)

  fun beta {alpha, beta = betaP} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("beta.alpha", alpha)
        val () = checkPosVar ("beta.beta", betaP)
        val () = checkOpenUnitVar ("beta.x", x)
        val t1 = A.mul (A.sub (alpha, scalarC 1.0), A.ln x)
        val t2 = A.mul (A.sub (betaP, scalarC 1.0), A.log1p (A.neg x))
        val lp = A.sub (A.add (t1, t2), A.lbeta (alpha, betaP))
      in
        sumAll lp
      end)

  fun logNormal {muLog, sigmaLog} x =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("logNormal.muLog", muLog)
        val () = checkPosVar ("logNormal.sigmaLog", sigmaLog)
        val () = checkPosVar ("logNormal.x", x)
        val lnx = A.ln x
        val z = A.divOp (A.sub (lnx, muLog), sigmaLog)
        val lp = A.sub (A.sub (scalarC (~halfLnTwoPi), A.add (A.ln sigmaLog, lnx)),
                        A.scale (0.5, A.mul (z, z)))
      in
        sumAll lp
      end)

  fun weibull {shape, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("weibull.shape", shape)
        val () = checkPosVar ("weibull.scale", scale)
        val () = checkPosVar ("weibull.x", x)
        val u = A.divOp (x, scale)
        val lnu = A.ln u
        val uk = A.exp (A.mul (shape, lnu))
        val lp = A.sub (A.add (A.sub (A.ln shape, A.ln scale),
                               A.mul (A.sub (shape, scalarC 1.0), lnu)),
                        uk)
      in
        sumAll lp
      end)

  fun laplace {loc, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("laplace.loc", loc)
        val () = checkPosVar ("laplace.scale", scale)
        val () = checkFiniteVar ("laplace.x", x)
        val lp = A.sub (A.neg (A.ln (A.scale (2.0, scale))),
                        A.divOp (A.abs (A.sub (x, loc)), scale))
      in
        sumAll lp
      end)

  fun cauchy {loc, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("cauchy.loc", loc)
        val () = checkPosVar ("cauchy.scale", scale)
        val () = checkFiniteVar ("cauchy.x", x)
        val z = A.divOp (A.sub (x, loc), scale)
        val lp = A.sub (scalarC (~lnPi),
                        A.add (A.ln scale, A.log1p (A.mul (z, z))))
      in
        sumAll lp
      end)

  fun logistic {loc, scale} x =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("logistic.loc", loc)
        val () = checkPosVar ("logistic.scale", scale)
        val () = checkFiniteVar ("logistic.x", x)
        val z = A.divOp (A.sub (x, loc), scale)
        val lp = A.sub (A.neg (A.add (A.softplus z, A.softplus (A.neg z))),
                        A.ln scale)
      in
        sumAll lp
      end)

  (* ---- Discrete-Observation ---- *)

  fun bernoulliLogit {logits} y =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("bernoulliLogit.logits", logits)
        val () = checkBinaryTensor ("bernoulliLogit.y", y)
        val yVar = A.const y
        val lp = A.sub (A.mul (yVar, logits), A.softplus logits)
      in
        sumAll lp
      end)

  fun binomialLogit {trials, logits} k =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("binomialLogit.logits", logits)
        val nv = checkNonNegIntTensor ("binomialLogit.trials", trials)
        val kv = checkNonNegIntTensor ("binomialLogit.k", k)
        val () =
          if T.shape trials <> T.shape k then
            StatsError.fail (StatsError.ShapeMismatch, "binomialLogit: trials and k shape mismatch")
          else ()
        val nElem = RealVector.length nv
        val combVec = RealVector.tabulate (nElem, fn i =>
          let
            val ni = Real.realRound (RealVector.sub (nv, i))
            val ki = Real.realRound (RealVector.sub (kv, i))
          in
            if ki > ni then
              StatsError.fail (StatsError.InvalidDistribution, "binomialLogit: k cannot exceed trials")
            else
              Special.lgamma (ni + 1.0) - Special.lgamma (ki + 1.0) - Special.lgamma (ni - ki + 1.0)
          end)
        val combVar = A.const (T.fromRealVector (T.shape k, combVec))
        val lp = A.add (combVar, A.sub (A.mul (A.const k, logits), A.mul (A.const trials, A.softplus logits)))
      in
        sumAll lp
      end)

  fun poissonLog {logRate} k =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("poissonLog.logRate", logRate)
        val kv = checkNonNegIntTensor ("poissonLog.k", k)
        val lgVec = RealVector.map (fn ki => Special.lgamma (Real.realRound ki + 1.0)) kv
        val lgVar = A.const (T.fromRealVector (T.shape k, lgVec))
        val lp = A.sub (A.sub (A.mul (A.const k, logRate), A.exp logRate), lgVar)
      in
        sumAll lp
      end)

  fun negBinLog {logMu, alpha} k =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("negBinLog.logMu", logMu)
        val () = checkPosVar ("negBinLog.alpha", alpha)
        val kv = checkNonNegIntTensor ("negBinLog.k", k)
        val kRounded = T.fromRealVector (T.shape k, RealVector.map Real.realRound kv)
        val lgKp1 = A.const (T.fromRealVector (T.shape k, RealVector.map (fn ki => Special.lgamma (Real.realRound ki + 1.0)) kv))
        val kVar = A.const kRounded
        val t = A.sub (logMu, A.ln alpha)
        val comb = A.sub (A.lgamma (A.add (kVar, alpha)), A.add (lgKp1, A.lgamma alpha))
        val dataTerm = A.sub (A.mul (kVar, t), A.mul (A.add (kVar, alpha), A.softplus t))
      in
        sumAll (A.add (comb, dataTerm))
      end)

  fun categoricalLogit {logits} k =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("categoricalLogit.logits", logits)
        val lShp = T.shape (A.primal logits)
        val rk = List.length lShp
        val () =
          if rk < 1 then
            StatsError.fail (StatsError.ShapeMismatch, "categoricalLogit.logits must have rank >= 1")
          else ()
        val numClasses = List.last lShp
        val () =
          if numClasses < 1 then
            StatsError.fail (StatsError.InvalidDistribution, "categoricalLogit requires >= 1 class")
          else ()
        val () =
          if T.size k = 0 then
            StatsError.fail (StatsError.EmptyData, "categoricalLogit.k must not be empty")
          else ()
        val kList = T.toList k
        val kInts = Vector.fromList (List.map (fn idx =>
          let val i = Int64.toInt idx
          in
            if i < 0 orelse i >= numClasses then
              StatsError.fail (StatsError.InvalidDistribution, "categoricalLogit class index out of range")
            else i
          end) kList)
      in
        if rk = 1 then
          let
            val kShp = T.shape k
            val () =
              case kShp of
                [] => ()
              | [_] => ()
              | _ => StatsError.fail (StatsError.ShapeMismatch, "categoricalLogit: k rank mismatch for 1-D logits")
            val lsm = A.logSoftmax {axis = 0} logits
            val picked = A.indexSelect {axis = 0} (lsm, kInts)
          in
            sumAll picked
          end
        else
          let
            val leadShp = List.take (lShp, rk - 1)
            val () =
              if T.shape k <> leadShp then
                StatsError.fail (StatsError.ShapeMismatch, "categoricalLogit: k shape mismatches logits leading dims")
              else ()
            val n = T.size k
            val logits2 = A.reshape (logits, [n, numClasses])
            val lsm = A.logSoftmax {axis = 1} logits2
            val idx2 = T.reshape (k, [n, 1])
            val picked = A.gather {axis = 1} (lsm, idx2)
          in
            sumAll picked
          end
      end)

  (* ---- Multivariate & Matrix ---- *)

  fun mvPrep (name : string, mean : A.f64, chol : A.f64, x : A.f64) : int * int * A.f64 =
    let
      val d = checkLowerCholTensor (name ^ ".chol", A.primal chol)
      val () = checkFiniteVar (name ^ ".mean", mean)
      val () = checkFiniteVar (name ^ ".x", x)
      val mShp = A.shape mean
      val () =
        case mShp of
          [dm] => if dm <> d then StatsError.fail (StatsError.ShapeMismatch, name ^ ".mean shape mismatch") else ()
        | [1, dm] => if dm <> d then StatsError.fail (StatsError.ShapeMismatch, name ^ ".mean shape mismatch") else ()
        | [nm, dm] => if dm <> d then StatsError.fail (StatsError.ShapeMismatch, name ^ ".mean shape mismatch") else ()
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ".mean must be [d] or [n, d]")
      val xShp = A.shape x
      val (nObs, diff2) =
        case xShp of
          [dx] =>
            if dx <> d then StatsError.fail (StatsError.ShapeMismatch, name ^ ".x shape mismatch")
            else (1, A.reshape (A.sub (x, mean), [1, d]))
        | [nx, dx] =>
            if dx <> d orelse nx < 1 then StatsError.fail (StatsError.ShapeMismatch, name ^ ".x shape mismatch")
            else (nx, A.sub (x, mean))
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ".x must be [d] or [n, d]")
    in
      (d, nObs, diff2)
    end

  fun mvNormalCholesky {mean, chol} x =
    translateBoundary (fn () =>
      let
        val (d, nObs, diff2) = mvPrep ("mvNormalCholesky", mean, chol, x)
        val z = GL.solveTriangular {upper = false, trans = false, unitDiag = false}
                  (chol, A.transpose2d diff2)
        val mahaSum = sumAll (A.mul (z, z))
        val diagL = extractDiagVar (chol, d)
        val logDetHalf = sumAll (A.ln diagL)
        val constC = Real.fromInt nObs * (~(Real.fromInt d) * halfLnTwoPi)
        val logDetTerm = A.scale (Real.fromInt nObs, logDetHalf)
      in
        A.sub (scalarC constC, A.add (logDetTerm, A.scale (0.5, mahaSum)))
      end)

  fun mvStudentTCholesky {df, mean, chol} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("mvStudentTCholesky.df", df)
        val () =
          if A.size df <> 1 then
            StatsError.fail (StatsError.ShapeMismatch, "mvStudentTCholesky.df must be scalar")
          else ()
        val dfSc = A.reshape (df, [])
        val (d, nObs, diff2) = mvPrep ("mvStudentTCholesky", mean, chol, x)
        val fd = Real.fromInt d
        val z = GL.solveTriangular {upper = false, trans = false, unitDiag = false}
                  (chol, A.transpose2d diff2)
        val qVec = A.sum {axes = SOME [0], keepdims = false} (A.mul (z, z)) (* [nObs] *)
        val halfDf = A.scale (0.5, dfSc)
        val halfDfPd = A.scale (0.5, A.add (dfSc, scalarC fd))
        val diagL = extractDiagVar (chol, d)
        val logDetHalf = sumAll (A.ln diagL)
        val normC = A.sub (A.sub (A.lgamma halfDfPd, A.lgamma halfDf),
                           A.add (A.scale (0.5 * fd, A.ln (A.scale (Math.pi, dfSc))), logDetHalf))
        val obsLp = A.sub (normC, A.mul (halfDfPd, A.log1p (A.divOp (qVec, dfSc))))
        val _ = nObs
      in
        sumAll obsLp
      end)

  fun dirichlet {alpha} x =
    translateBoundary (fn () =>
      let
        val () = checkPosVar ("dirichlet.alpha", alpha)
        val () = checkPosVar ("dirichlet.x", x)
        val aShp = A.shape alpha
        val k =
          case aShp of
            [ka] => if ka < 2 then StatsError.fail (StatsError.InvalidDistribution, "dirichlet requires k >= 2") else ka
          | _ => StatsError.fail (StatsError.ShapeMismatch, "dirichlet.alpha must be rank-1 [k]")
        val xPrimal = A.primal x
        val (nObs, x2) =
          case T.shape xPrimal of
            [kx] =>
              if kx <> k then StatsError.fail (StatsError.ShapeMismatch, "dirichlet.x shape mismatch")
              else (1, A.reshape (x, [1, k]))
          | [nx, kx] =>
              if kx <> k orelse nx < 1 then StatsError.fail (StatsError.ShapeMismatch, "dirichlet.x shape mismatch")
              else (nx, x)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "dirichlet.x must be [k] or [n, k]")
        val rowSums = T.toRealVector (T.sum {axes = SOME [1], keepdims = false} (A.primal x2))
        fun chkRows i =
          if i >= nObs then ()
          else if Real.abs (RealVector.sub (rowSums, i) - 1.0) > 1.0e~5 then
            StatsError.fail (StatsError.InvalidDistribution, "dirichlet.x rows must sum to 1")
          else chkRows (i + 1)
        val () = chkRows 0
        val logBetaAlpha = A.sub (sumAll (A.lgamma alpha), A.lgamma (sumAll alpha))
        val kernel = A.sum {axes = SOME [1], keepdims = false}
                       (A.mul (A.sub (alpha, scalarC 1.0), A.ln x2))
      in
        sumAll (A.sub (kernel, logBetaAlpha))
      end)

  fun multinomialLogit {logits} counts =
    translateBoundary (fn () =>
      let
        val () = checkFiniteVar ("multinomialLogit.logits", logits)
        val cv = checkNonNegIntTensor ("multinomialLogit.counts", counts)
        val lShp = A.shape logits
        val cShp = T.shape counts
        val rkL = List.length lShp
        val rkC = List.length cShp
        val () =
          if rkL < 1 orelse rkC < 1 then
            StatsError.fail (StatsError.ShapeMismatch, "multinomialLogit requires rank >= 1 tensors")
          else ()
        val k = List.last lShp
        val () =
          if k < 1 orelse List.last cShp <> k then
            StatsError.fail (StatsError.ShapeMismatch, "multinomialLogit class count mismatch")
          else ()
        val nRows = RealVector.length cv div k
        fun sumConst (r, acc) =
          if r >= nRows then acc
          else
            let
              val base = r * k
              fun row (j, nSum, lgSum) =
                if j >= k then Special.lgamma (nSum + 1.0) - lgSum
                else
                  let val cj = Real.realRound (RealVector.sub (cv, base + j))
                  in row (j + 1, nSum + cj, lgSum + Special.lgamma (cj + 1.0)) end
            in
              sumConst (r + 1, acc + row (0, 0.0, 0.0))
            end
        val constTerm = sumConst (0, 0.0)
        val lsm = A.logSoftmax {axis = rkL - 1} logits
        val dataTerm = sumAll (A.mul (A.const counts, lsm))
      in
        A.add (scalarC constTerm, dataTerm)
      end)

  fun wishartCholesky {df, scaleChol} cholX =
    translateBoundary (fn () =>
      let
        val d = checkLowerCholTensor ("wishartCholesky.scaleChol", A.primal scaleChol)
        val dx = checkLowerCholTensor ("wishartCholesky.cholX", A.primal cholX)
        val () =
          if dx <> d then StatsError.fail (StatsError.ShapeMismatch, "wishartCholesky matrix dimension mismatch")
          else ()
        val () =
          if not (Real.isFinite df) orelse df <= Real.fromInt (d - 1) then
            StatsError.fail (StatsError.InvalidDistribution, "wishartCholesky requires finite df > d - 1")
          else ()
        val fd = Real.fromInt d
        val w = GL.solveTriangular {upper = false, trans = false, unitDiag = false} (scaleChol, cholX)
        val trVal = sumAll (A.mul (w, w))
        val diagS = extractDiagVar (scaleChol, d)
        val diagX = extractDiagVar (cholX, d)
        val logDetS = A.scale (2.0, sumAll (A.ln diagS))
        val weightsX = T.tabulate D.f64 ([d], fn [i] => df - Real.fromInt (i + 1) | _ => 0.0)
        val logXTerm = sumAll (A.mul (A.const weightsX, A.ln diagX))
        val constC = fd * lnTwo - 0.5 * df * fd * lnTwo - multiGammaLog (d, 0.5 * df)
      in
        A.sub (A.add (scalarC constC, logXTerm),
               A.add (A.scale (0.5 * df, logDetS), A.scale (0.5, trVal)))
      end)

  fun invWishartCholesky {df, scaleChol} cholX =
    translateBoundary (fn () =>
      let
        val d = checkLowerCholTensor ("invWishartCholesky.scaleChol", A.primal scaleChol)
        val dx = checkLowerCholTensor ("invWishartCholesky.cholX", A.primal cholX)
        val () =
          if dx <> d then StatsError.fail (StatsError.ShapeMismatch, "invWishartCholesky matrix dimension mismatch")
          else ()
        val () =
          if not (Real.isFinite df) orelse df <= Real.fromInt (d - 1) then
            StatsError.fail (StatsError.InvalidDistribution, "invWishartCholesky requires finite df > d - 1")
          else ()
        val fd = Real.fromInt d
        val w = GL.solveTriangular {upper = false, trans = false, unitDiag = false} (cholX, scaleChol)
        val trVal = sumAll (A.mul (w, w))
        val diagS = extractDiagVar (scaleChol, d)
        val diagX = extractDiagVar (cholX, d)
        val logDetS = A.scale (2.0, sumAll (A.ln diagS))
        val weightsX = T.tabulate D.f64 ([d], fn [i] => df + Real.fromInt (i + 1) | _ => 0.0)
        val logXTerm = sumAll (A.mul (A.const weightsX, A.ln diagX))
        val constC = fd * lnTwo - 0.5 * df * fd * lnTwo - multiGammaLog (d, 0.5 * df)
      in
        A.sub (A.add (scalarC constC, A.scale (0.5 * df, logDetS)),
               A.add (logXTerm, A.scale (0.5, trVal)))
      end)

  fun lkjCholesky {eta} chol =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite eta) orelse eta <= 0.0 then
            StatsError.fail (StatsError.InvalidDistribution, "lkjCholesky requires finite eta > 0")
          else ()
        val d = checkLowerCholTensor ("lkjCholesky.chol", A.primal chol)
        val lv = T.toRealVector (A.primal chol)
        fun chkRows i =
          if i >= d then ()
          else
            let
              fun rsq (j, acc) =
                if j > i then acc
                else
                  let val v = RealVector.sub (lv, i * d + j)
                  in rsq (j + 1, acc + v * v) end
            in
              if Real.abs (rsq (0, 0.0) - 1.0) > 1.0e~5 then
                StatsError.fail (StatsError.InvalidDistribution, "lkjCholesky rows must have unit L2 norm")
              else chkRows (i + 1)
            end
        val () = chkRows 0
      in
        if d = 1 then scalarC 0.0
        else
          let
            val diagL = extractDiagVar (chol, d)
            val weights = T.tabulate D.f64 ([d], fn [i] =>
              if i = 0 then 0.0
              else Real.fromInt (d - (i + 1)) + 2.0 * eta - 2.0
              | _ => 0.0)
            val logTerm = sumAll (A.mul (A.const weights, A.ln diagL))
            val z = lkjLogZ (d, eta)
          in
            A.sub (logTerm, scalarC z)
          end
      end)
end
