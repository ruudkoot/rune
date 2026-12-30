(* Initial-value ODE solvers: RK23, RK45, DOP853, variable-order Adams (1-12),
   stiff BDF (1-5), L-stable RadauIIA5, symplectic integrators, dense output,
   and Brent-localized multi-event detection.

   Implements: IVP *)
structure Ivp :> IVP =
struct
  structure I = DiffEqInternal

  datatype method =
      RK23
    | RK45
    | DOP853
    | Adams
    | Bdf
    | RadauIIA5
    | StormerVerlet
    | Yoshida4
    | ImplicitMidpoint

  datatype jacobian =
      FiniteDiffDense
    | FiniteDiffBanded of {ml : int, mu : int}
    | FiniteDiffSparse of SparseMat.bool_t
    | AnalyticDense of real * RealVector.vector -> Tensor.f64
    | AnalyticBanded of {ml : int, mu : int, eval : real * RealVector.vector -> Tensor.f64}
    | AnalyticSparse of real * RealVector.vector -> SparseMat.f64
    | MatrixFreeJvp of {
        jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        precond : (real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option
      }

  datatype mass_matrix =
      MassIdentity
    | MassConstantDense of Tensor.f64
    | MassConstantSparse of SparseMat.f64
    | MassStateDense of real * RealVector.vector -> Tensor.f64
    | MassStateSparse of real * RealVector.vector -> SparseMat.f64

  datatype event_direction =
      Rising
    | Falling
    | Both

  type event_spec = {
    name : string,
    g : real * RealVector.vector -> real,
    direction : event_direction,
    terminal : bool
  }

  type event_hit = {
    name : string,
    index : int,
    t : real,
    y : RealVector.vector
  }

  datatype status =
      Completed
    | TerminatedByEvent of string
    | StepLimitReached
    | StepUnderflow
    | ConvergenceFailed
    | StiffnessDetected

  type stats = {
    stepsAccepted : int,
    stepsRejected : int,
    rhsEvals : int,
    jacEvals : int,
    luDecomps : int,
    linearSolves : int
  }

  type options = {
    method : method,
    rtol : real,
    atol : real,
    atolVec : RealVector.vector option,
    initialStep : real option,
    minStep : real,
    maxStep : real option,
    maxOrder : int option,
    stiffCheck : bool,
    limits : DiffEqLimits.t option
  }

  type solution = {
    status : status,
    method : method,
    t0 : real,
    tEnd : real,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    eval : real -> RealVector.vector,
    events : event_hit vector,
    stats : stats
  }

  val defaultOptions : options = {
    method = RK45,
    rtol = 1.0e~6,
    atol = 1.0e~9,
    atolVec = NONE,
    initialStep = NONE,
    minStep = 1.0e~14,
    maxStep = NONE,
    maxOrder = NONE,
    stiffCheck = false,
    limits = NONE
  }

  fun methodName m =
    case m of
      RK23 => "RK23"
    | RK45 => "RK45"
    | DOP853 => "DOP853"
    | Adams => "Adams"
    | Bdf => "Bdf"
    | RadauIIA5 => "RadauIIA5"
    | StormerVerlet => "StormerVerlet"
    | Yoshida4 => "Yoshida4"
    | ImplicitMidpoint => "ImplicitMidpoint"

  fun statusName s =
    case s of
      Completed => "Completed"
    | TerminatedByEvent nm => "TerminatedByEvent(" ^ nm ^ ")"
    | StepLimitReached => "StepLimitReached"
    | StepUnderflow => "StepUnderflow"
    | ConvergenceFailed => "ConvergenceFailed"
    | StiffnessDetected => "StiffnessDetected"

  (* ---- Dense output segment representation (immutable, zero ref) ---- *)

  datatype dense_seg =
      SegHermite of {
        t0 : real, h : real,
        y0 : RealVector.vector, f0 : RealVector.vector,
        y1 : RealVector.vector, f1 : RealVector.vector
      }
    | SegPoly of {
        t0 : real, h : real,
        y0 : RealVector.vector,
        coeffs : RealVector.vector vector
      }
    | SegDopri5 of {
        t0 : real, h : real,
        r1 : RealVector.vector, r2 : RealVector.vector,
        r3 : RealVector.vector, r4 : RealVector.vector,
        r5 : RealVector.vector
      }
    | SegDop853 of {
        t0 : real, h : real,
        f0 : RealVector.vector, f1 : RealVector.vector,
        f2 : RealVector.vector, f3 : RealVector.vector,
        f4 : RealVector.vector, f5 : RealVector.vector,
        f6 : RealVector.vector, f7 : RealVector.vector
      }

  fun evalSegment (seg : dense_seg, t : real) : RealVector.vector =
    case seg of
      SegHermite {t0, h, y0, f0, y1, f1} =>
        I.evalCubicHermite (t0, h, y0, f0, y1, f1, t)
    | SegPoly {t0, h, y0, coeffs} =>
        let
          val s = if Real.== (h, 0.0) then 0.0 else (t - t0) / h
          val k = Vector.length coeffs
          val n = RealVector.length y0
        in
          RealVector.tabulate (n, fn i =>
            let
              fun horner (j, acc) =
                if j < 0 then RealVector.sub (y0, i) + s * acc
                else horner (j - 1, RealVector.sub (Vector.sub (coeffs, j), i) + s * acc)
            in
              if k = 0 then RealVector.sub (y0, i)
              else horner (k - 1, 0.0)
            end)
        end
    | SegDopri5 {t0, h, r1, r2, r3, r4, r5} =>
        let
          val s = if Real.== (h, 0.0) then 0.0 else (t - t0) / h
          val s1 = 1.0 - s
          val n = RealVector.length r1
        in
          RealVector.tabulate (n, fn i =>
            RealVector.sub (r1, i)
            + s * (RealVector.sub (r2, i)
              + s1 * (RealVector.sub (r3, i)
                + s * (RealVector.sub (r4, i)
                  + s1 * RealVector.sub (r5, i)))))
        end
    | SegDop853 {t0, h, f0, f1, f2, f3, f4, f5, f6, f7} =>
        let
          val s = if Real.== (h, 0.0) then 0.0 else (t - t0) / h
          val s1 = 1.0 - s
          val n = RealVector.length f0
        in
          RealVector.tabulate (n, fn i =>
            RealVector.sub (f0, i)
            + s * (RealVector.sub (f1, i)
              + s1 * (RealVector.sub (f2, i)
                + s * (RealVector.sub (f3, i)
                  + s1 * (RealVector.sub (f4, i)
                    + s * (RealVector.sub (f5, i)
                      + s1 * (RealVector.sub (f6, i)
                        + s * RealVector.sub (f7, i))))))))
        end

  fun buildEval (ts : RealVector.vector, ys : RealVector.vector vector, segs : dense_seg vector)
      : real -> RealVector.vector =
    if Vector.length segs = 0 then
      let val y0 = Vector.sub (ys, 0) in fn _ => y0 end
    else
      fn t =>
        let
          val () = I.checkFiniteReal ("Ivp.eval", t)
          val idx = I.findSegment (ts, t)
          val idxClamped = Int.max (0, Int.min (Vector.length segs - 1, idx))
        in
          evalSegment (Vector.sub (segs, idxClamped), t)
        end

  (* ---- Event checking along a single accepted step ---- *)

  fun dirMatches (dir : event_direction, g0 : real, g1 : real) : bool =
    case dir of
      Rising => g0 < 0.0 andalso g1 >= 0.0
    | Falling => g0 > 0.0 andalso g1 <= 0.0
    | Both => (g0 < 0.0 andalso g1 >= 0.0) orelse (g0 > 0.0 andalso g1 <= 0.0)

  fun sortEvents (forward : bool, xs : (event_hit * bool) list) : (event_hit * bool) list =
    let
      fun earlier ((a : event_hit, _), (b : event_hit, _)) =
        if forward then #t a <= #t b else #t a >= #t b
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if earlier (x, y) then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun detectStepEvents (events : event_spec list, forward : bool,
                        ta : real, ya : RealVector.vector,
                        tb : real, yb : RealVector.vector,
                        seg : dense_seg)
      : event_hit list * (event_hit * string) option =
    if List.null events then ([], NONE)
    else
      let
        fun scan ([], _, acc) = acc
          | scan (ev :: rest, idx, acc) =
              let
                val g0 = #g ev (ta, ya)
                val g1 = #g ev (tb, yb)
                val () = I.checkFiniteReal ("Ivp event " ^ #name ev, g0)
                val () = I.checkFiniteReal ("Ivp event " ^ #name ev, g1)
              in
                if dirMatches (#direction ev, g0, g1) then
                  let
                    val tHit = I.brentEventRoot (fn t => #g ev (t, evalSegment (seg, t)), ta, tb, g0, g1)
                    val yHit = evalSegment (seg, tHit)
                    val hit : event_hit = {name = #name ev, index = idx, t = tHit, y = yHit}
                  in
                    scan (rest, idx + 1, (hit, #terminal ev) :: acc)
                  end
                else
                  scan (rest, idx + 1, acc)
              end
        val raw = scan (events, 0, [])
      in
        if List.null raw then ([], NONE)
        else
          let
            val sorted = sortEvents (forward, raw)
            fun takeUntilTerminal ([], acc) = (List.rev acc, NONE)
              | takeUntilTerminal ((hit, isTerm) :: rest, acc) =
                  if isTerm then (List.rev (hit :: acc), SOME (hit, #name hit))
                  else takeUntilTerminal (rest, hit :: acc)
          in
            takeUntilTerminal (sorted, [])
          end
      end

  (* ---- Mass matrix abstraction ---- *)

  datatype mass_eval =
      MIdent
    | MConstDense of RealVector.vector * I.dense_lu option
    | MConstSparse of SparseMat.f64 * real SparseLu.factor option
    | MVarDense of real * RealVector.vector -> RealVector.vector
    | MVarSparse of real * RealVector.vector -> SparseMat.f64

  fun prepareMass (n : int, m : mass_matrix, needInverse : bool) : mass_eval =
    case m of
      MassIdentity => MIdent
    | MassConstantDense t =>
        let
          val flat = I.tensorToFlatMat ("Ivp mass", t, n, n)
          val luOpt = if needInverse then SOME (I.denseLuFactor (n, flat)) else NONE
        in
          MConstDense (flat, luOpt)
        end
    | MassConstantSparse sm =>
        let
          val () =
            if SparseMat.shape sm <> (n, n) then
              DiffEqError.fail (DiffEqError.DimensionMismatch, "Ivp: sparse mass matrix shape mismatch")
            else ()
          val csr = SparseMat.toCsr sm
          val facOpt = if needInverse then SOME (I.sparseLuFactorF64 csr) else NONE
        in
          MConstSparse (csr, facOpt)
        end
    | MassStateDense f =>
        MVarDense (fn (t, y) => I.tensorToFlatMat ("Ivp mass(t,y)", f (t, y), n, n))
    | MassStateSparse f =>
        MVarSparse (fn (t, y) =>
          let
            val sm = f (t, y)
            val () =
              if SparseMat.shape sm <> (n, n) then
                DiffEqError.fail (DiffEqError.DimensionMismatch, "Ivp: state-dependent sparse mass shape mismatch")
              else ()
          in
            SparseMat.toCsr sm
          end)

  fun applyMass (me : mass_eval, n : int, t : real, y : RealVector.vector, v : RealVector.vector)
      : RealVector.vector =
    case me of
      MIdent => v
    | MConstDense (flat, _) => I.denseMatVec (flat, n, v)
    | MConstSparse (sm, _) => SparseMat.matVecReal (sm, v)
    | MVarDense f => I.denseMatVec (f (t, y), n, v)
    | MVarSparse f => SparseMat.matVecReal (f (t, y), v)

  fun solveMass (me : mass_eval, n : int, t : real, y : RealVector.vector, rhs : RealVector.vector)
      : RealVector.vector =
    case me of
      MIdent => rhs
    | MConstDense (_, SOME lu) => I.denseLuSolve (lu, rhs)
    | MConstDense (flat, NONE) => I.denseLuSolve (I.denseLuFactor (n, flat), rhs)
    | MConstSparse (_, SOME fac) => I.sparseLuSolveF64 (fac, rhs)
    | MConstSparse (sm, NONE) => I.sparseLuSolveF64 (I.sparseLuFactorF64 sm, rhs)
    | MVarDense f => I.denseLuSolve (I.denseLuFactor (n, f (t, y)), rhs)
    | MVarSparse f => I.sparseLuSolveF64 (I.sparseLuFactorF64 (f (t, y)), rhs)

  fun massDenseAt (me : mass_eval, n : int, t : real, y : RealVector.vector) : RealVector.vector =
    case me of
      MIdent =>
        RealVector.tabulate (n * n, fn idx => if idx div n = idx mod n then 1.0 else 0.0)
    | MConstDense (flat, _) => flat
    | MConstSparse (sm, _) =>
        Tensor.toRealVector (Tensor.contiguous (SparseMat.toTensor sm))
    | MVarDense f => f (t, y)
    | MVarSparse f =>
        Tensor.toRealVector (Tensor.contiguous (SparseMat.toTensor (f (t, y))))

  fun massSparseAt (me : mass_eval, n : int, t : real, y : RealVector.vector) : SparseMat.f64 option =
    case me of
      MIdent => NONE
    | MConstSparse (sm, _) => SOME sm
    | MVarSparse f => SOME (f (t, y))
    | MConstDense (flat, _) =>
        SOME (SparseMat.fromTensor {tol = 0.0} (Tensor.fromRealVector ([n, n], flat)))
    | MVarDense f =>
        SOME (SparseMat.fromTensor {tol = 0.0} (Tensor.fromRealVector ([n, n], f (t, y))))

  (* ---- Linear pencil solver for `c * M - J` (and complex `(a + i*b) * M - J`) ---- *)

  datatype real_factor =
      RfDense of I.dense_lu
    | RfBanded of I.band_lu
    | RfSparse of real SparseLu.factor
    | RfMatrixFree of {
        t : real, y : RealVector.vector, c : real,
        jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        precond : (RealVector.vector -> RealVector.vector) option,
        me : mass_eval
      }

  datatype complex_factor =
      CfDense of I.complex_lu
    | CfBanded of I.band_complex_lu
    | CfSparse of TensorDtype.complex128 SparseLu.factor
    | CfMatrixFree of {
        t : real, y : RealVector.vector, alpha : real, beta : real,
        jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        me : mass_eval
      }

  datatype jac_cache =
      JcDense of RealVector.vector
    | JcBanded of int * int * RealVector.vector
    | JcSparse of SparseMat.f64
    | JcMatrixFree of {
        t : real, y : RealVector.vector,
        jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        precond : (real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option
      }

  fun computeJac (n : int, jacSpec : jacobian, coloringOpt : I.sparse_coloring option,
                  rhs : real * RealVector.vector -> RealVector.vector,
                  t : real, y : RealVector.vector, f0 : RealVector.vector)
      : jac_cache * int =
    case jacSpec of
      FiniteDiffDense =>
        let val (jMat, evals) = I.fdDenseJacobian (fn yy => rhs (t, yy), y, f0)
        in (JcDense jMat, evals) end
    | FiniteDiffBanded {ml, mu} =>
        let val (ab, evals) = I.fdBandedJacobian (fn yy => rhs (t, yy), y, f0, ml, mu)
        in (JcBanded (ml, mu, ab), evals) end
    | FiniteDiffSparse _ =>
        let
          val col = case coloringOpt of SOME c => c | NONE => DiffEqError.fail (DiffEqError.InvalidConfig, "missing sparse coloring")
          val (sm, evals) = I.fdSparseJacobian (col, fn yy => rhs (t, yy), y, f0)
        in
          (JcSparse sm, evals)
        end
    | AnalyticDense jf =>
        (JcDense (I.tensorToFlatMat ("Ivp AnalyticDense", jf (t, y), n, n)), 0)
    | AnalyticBanded {ml, mu, eval} =>
        (JcBanded (ml, mu, I.tensorToFlatMat ("Ivp AnalyticBanded", eval (t, y), ml + mu + 1, n)), 0)
    | AnalyticSparse jf =>
        let
          val sm = jf (t, y)
          val () =
            if SparseMat.shape sm <> (n, n) then
              DiffEqError.fail (DiffEqError.DimensionMismatch, "Ivp AnalyticSparse: shape mismatch")
            else ()
        in
          (JcSparse (SparseMat.toCsr sm), 0)
        end
    | MatrixFreeJvp {jvp, precond} =>
        (JcMatrixFree {t = t, y = y, jvp = jvp, precond = precond}, 0)

  fun factorRealPencil (n : int, c : real, me : mass_eval, jc : jac_cache,
                        t : real, y : RealVector.vector) : real_factor =
    case jc of
      JcDense jMat =>
        let
          val w =
            case me of
              MIdent =>
                RealVector.tabulate (n * n, fn idx =>
                  let val r = idx div n val col = idx mod n
                  in (if r = col then c else 0.0) - RealVector.sub (jMat, idx) end)
            | _ =>
                let val mMat = massDenseAt (me, n, t, y)
                in RealVector.tabulate (n * n, fn idx =>
                     c * RealVector.sub (mMat, idx) - RealVector.sub (jMat, idx)) end
        in
          RfDense (I.denseLuFactor (n, w))
        end
    | JcBanded (ml, mu, jAb) =>
        let
          val rows = ml + mu + 1
          val wAb =
            case me of
              MIdent =>
                RealVector.tabulate (rows * n, fn idx =>
                  let val br = idx div n
                  in (if br = mu then c else 0.0) - RealVector.sub (jAb, idx) end)
            | _ =>
                let val mMat = massDenseAt (me, n, t, y)
                in
                  RealVector.tabulate (rows * n, fn idx =>
                    let
                      val br = idx div n
                      val col = idx mod n
                      val row = col + br - mu
                      val mVal =
                        if row >= 0 andalso row < n then RealVector.sub (mMat, row * n + col)
                        else 0.0
                    in
                      c * mVal - RealVector.sub (jAb, idx)
                    end)
                end
        in
          RfBanded (I.bandLuFactor (n, ml, mu, wAb))
        end
    | JcSparse jSm =>
        let
          val mOpt = massSparseAt (me, n, t, y)
          val wSm =
            case mOpt of
              NONE =>
                SparseMat.axpby {alpha = c, a = SparseMat.eye TensorDtype.f64 n, beta = ~1.0, b = jSm}
            | SOME mSm =>
                SparseMat.axpby {alpha = c, a = mSm, beta = ~1.0, b = jSm}
        in
          RfSparse (I.sparseLuFactorF64 wSm)
        end
    | JcMatrixFree {t = tj, y = yj, jvp, precond} =>
        let
          val pFn =
            case precond of
              NONE => NONE
            | SOME pf => SOME (pf (tj, yj, 1.0 / c))
        in
          RfMatrixFree {t = tj, y = yj, c = c, jvp = jvp, precond = pFn, me = me}
        end

  fun solveRealPencil (n : int, rf : real_factor, b : RealVector.vector, gmresTol : real)
      : RealVector.vector =
    case rf of
      RfDense lu => I.denseLuSolve (lu, b)
    | RfBanded blu => I.bandLuSolve (blu, b)
    | RfSparse slu => I.sparseLuSolveF64 (slu, b)
    | RfMatrixFree {t, y, c, jvp, precond, me} =>
        I.gmresSolveF64 (n,
          fn v => I.vecSub (I.vecScale (c, applyMass (me, n, t, y, v)), jvp (t, y, v)),
          precond, b, gmresTol, Int.min (200, 4 * n + 20))

  fun factorComplexPencil (n : int, alpha : real, beta : real, me : mass_eval, jc : jac_cache,
                           t : real, y : RealVector.vector) : complex_factor =
    case jc of
      JcDense jMat =>
        let
          val (wRe, wIm) =
            case me of
              MIdent =>
                (RealVector.tabulate (n * n, fn idx =>
                   (if idx div n = idx mod n then alpha else 0.0) - RealVector.sub (jMat, idx)),
                 RealVector.tabulate (n * n, fn idx =>
                   if idx div n = idx mod n then beta else 0.0))
            | _ =>
                let val mMat = massDenseAt (me, n, t, y)
                in
                  (RealVector.tabulate (n * n, fn idx =>
                     alpha * RealVector.sub (mMat, idx) - RealVector.sub (jMat, idx)),
                   RealVector.tabulate (n * n, fn idx =>
                     beta * RealVector.sub (mMat, idx)))
                end
        in
          CfDense (I.complexLuFactor (n, wRe, wIm))
        end
    | JcBanded (ml, mu, jAb) =>
        let
          val rows = ml + mu + 1
          val (wRe, wIm) =
            case me of
              MIdent =>
                (RealVector.tabulate (rows * n, fn idx =>
                   (if idx div n = mu then alpha else 0.0) - RealVector.sub (jAb, idx)),
                 RealVector.tabulate (rows * n, fn idx =>
                   if idx div n = mu then beta else 0.0))
            | _ =>
                let val mMat = massDenseAt (me, n, t, y)
                in
                  (RealVector.tabulate (rows * n, fn idx =>
                     let
                       val br = idx div n val col = idx mod n val row = col + br - mu
                       val mv = if row >= 0 andalso row < n then RealVector.sub (mMat, row * n + col) else 0.0
                     in alpha * mv - RealVector.sub (jAb, idx) end),
                   RealVector.tabulate (rows * n, fn idx =>
                     let
                       val br = idx div n val col = idx mod n val row = col + br - mu
                       val mv = if row >= 0 andalso row < n then RealVector.sub (mMat, row * n + col) else 0.0
                     in beta * mv end))
                end
        in
          CfBanded (I.bandComplexLuFactor (n, ml, mu, wRe, wIm))
        end
    | JcSparse jSm =>
        let
          val mOpt = massSparseAt (me, n, t, y)
          val wSm = I.sparseComplexPencil (n, alpha, beta, mOpt, jSm)
        in
          CfSparse (I.sparseLuFactorC128 wSm)
        end
    | JcMatrixFree {t = tj, y = yj, jvp, ...} =>
        CfMatrixFree {t = tj, y = yj, alpha = alpha, beta = beta, jvp = jvp, me = me}

  fun solveComplexPencil (n : int, cf : complex_factor,
                          bRe : RealVector.vector, bIm : RealVector.vector, gmresTol : real)
      : RealVector.vector * RealVector.vector =
    case cf of
      CfDense lu => I.complexLuSolve (lu, bRe, bIm)
    | CfBanded blu => I.bandComplexLuSolve (blu, bRe, bIm)
    | CfSparse slu => I.sparseLuSolveC128 (slu, bRe, bIm)
    | CfMatrixFree {t, y, alpha, beta, jvp, me} =>
        let
          val b2 = RealVector.tabulate (2 * n, fn i =>
            if i < n then RealVector.sub (bRe, i) else RealVector.sub (bIm, i - n))
          fun mv2 v =
            let
              val vr = RealVector.tabulate (n, fn i => RealVector.sub (v, i))
              val vi = RealVector.tabulate (n, fn i => RealVector.sub (v, n + i))
              val mvr = applyMass (me, n, t, y, vr)
              val mvi = applyMass (me, n, t, y, vi)
              val jvr = jvp (t, y, vr)
              val jvi = jvp (t, y, vi)
              val outR = RealVector.tabulate (n, fn i =>
                alpha * RealVector.sub (mvr, i) - RealVector.sub (jvr, i) - beta * RealVector.sub (mvi, i))
              val outI = RealVector.tabulate (n, fn i =>
                beta * RealVector.sub (mvr, i) + alpha * RealVector.sub (mvi, i) - RealVector.sub (jvi, i))
            in
              RealVector.tabulate (2 * n, fn i =>
                if i < n then RealVector.sub (outR, i) else RealVector.sub (outI, i - n))
            end
          val x2 = I.gmresSolveF64 (2 * n, mv2, NONE, b2, gmresTol, Int.min (300, 6 * n + 30))
        in
          (RealVector.tabulate (n, fn i => RealVector.sub (x2, i)),
           RealVector.tabulate (n, fn i => RealVector.sub (x2, n + i)))
        end

  (* ---- Build final immutable solution record from reversed accumulators ---- *)

  fun finishSolution (meth : method, st : status, t0 : real,
                      tsRev : real list, ysRev : RealVector.vector list,
                      segsRev : dense_seg list, evsRev : event_hit list,
                      accSteps : int, rejSteps : int, rhsC : int, jacC : int, luC : int, linC : int)
      : solution =
    let
      val ts = RealVector.fromList (List.rev tsRev)
      val ys = Vector.fromList (List.rev ysRev)
      val segs = Vector.fromList (List.rev segsRev)
      val evs = Vector.fromList (List.rev evsRev)
      val tEnd = RealVector.sub (ts, RealVector.length ts - 1)
    in
      {
        status = st,
        method = meth,
        t0 = t0,
        tEnd = tEnd,
        ts = ts,
        ys = ys,
        eval = buildEval (ts, ys, segs),
        events = evs,
        stats = {
          stepsAccepted = accSteps,
          stepsRejected = rejSteps,
          rhsEvals = rhsC,
          jacEvals = jacC,
          luDecomps = luC,
          linearSolves = linC
        }
      }
    end

  (* ========================================================================
     1. Explicit Runge-Kutta Solvers: RK23, RK45, and DOP853
     ======================================================================== *)

  fun solveRK23 (opts : options, lim : DiffEqLimits.t,
                 fEval : real * RealVector.vector -> RealVector.vector,
                 t0 : real, t1 : real, y0 : RealVector.vector,
                 events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxSteps = #maxSteps lim
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (32 * n + 64)

      val f0 = fEval (t0, y0)
      val () = I.checkFiniteVec ("Ivp.RK23 rhs(t0, y0)", f0)
      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let val (h, e) = I.selectInitialStep (f0, y0, fEval, t0, t1, 3, rtol, atol, atolVec, maxStep)
            in (h, 1 + e) end

      fun loop (t, y, k1, h, accSteps, rejSteps, rhsC, bytesUsed, tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (RK23, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (RK23, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.RK23: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (RK23, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
              else
                let
                  val y2 = I.vecAxpy (0.5 * hStep, k1, y)
                  val k2 = fEval (t + 0.5 * hStep, y2)
                  val y3 = I.vecAxpy (0.75 * hStep, k2, y)
                  val k3 = fEval (t + 0.75 * hStep, y3)
                  val yNew = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * (
                      (2.0 / 9.0) * RealVector.sub (k1, i)
                      + (1.0 / 3.0) * RealVector.sub (k2, i)
                      + (4.0 / 9.0) * RealVector.sub (k3, i)))
                  val tNew = t + hStep
                  val k4 = fEval (tNew, yNew)
                  val rhsC' = rhsC + 3
                  val errV = RealVector.tabulate (n, fn i =>
                    hStep * (
                      (~5.0 / 72.0) * RealVector.sub (k1, i)
                      + (1.0 / 12.0) * RealVector.sub (k2, i)
                      + (1.0 / 9.0) * RealVector.sub (k3, i)
                      - (1.0 / 8.0) * RealVector.sub (k4, i)))
                  val err = I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                in
                  if not (Real.isFinite err) orelse not (Real.isFinite (I.vecNormInf yNew)) then
                    let val hNext = 0.25 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishSolution (RK23, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps + 1, rhsC', 0, 0, 0)
                      else
                        loop (t, y, k1, hNext, accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                    end
                  else if err <= 1.0 then
                    let
                      val seg = SegHermite {t0 = t, h = hStep, y0 = y, f0 = k1, y1 = yNew, f1 = k4}
                      val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                      val evsR' = List.revAppend (hits, evsR)
                      val fac =
                        if err <= 1.0e~12 then 5.0
                        else Real.min (5.0, Real.max (0.2, 0.9 * Math.pow (err, ~1.0 / 3.0)))
                      val hNext = dir * Real.min (maxStep, Real.abs hStep * fac)
                    in
                      case termOpt of
                        SOME (hit, nm) =>
                          finishSolution (RK23, TerminatedByEvent nm, t0,
                            #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                            accSteps + 1, rejSteps, rhsC', 0, 0, 0)
                      | NONE =>
                          loop (tNew, yNew, k4, hNext, accSteps + 1, rejSteps, rhsC',
                                IntInf.+ (bytesUsed, stepBytes),
                                tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                    end
                  else
                    let
                      val fac = Real.max (0.2, Real.min (0.8, 0.9 * Math.pow (err, ~1.0 / 3.0)))
                      val hNext = hStep * fac
                    in
                      loop (t, y, k1, hNext, accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                    end
                end
            end
        end
    in
      loop (t0, y0, f0, hInit, 0, 0, initRhs, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  fun solveRK45 (opts : options, lim : DiffEqLimits.t,
                 fEval : real * RealVector.vector -> RealVector.vector,
                 t0 : real, t1 : real, y0 : RealVector.vector,
                 events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxSteps = #maxSteps lim
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (40 * n + 64)

      val f0 = fEval (t0, y0)
      val () = I.checkFiniteVec ("Ivp.RK45 rhs(t0, y0)", f0)
      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let val (h, e) = I.selectInitialStep (f0, y0, fEval, t0, t1, 5, rtol, atol, atolVec, maxStep)
            in (h, 1 + e) end

      val d1 = ~12715105075.0 / 11282082432.0
      val d3 = 87487479700.0 / 32700410799.0
      val d4 = ~10690763975.0 / 1880347072.0
      val d5 = 701980252875.0 / 199316789632.0
      val d6 = ~1453857185.0 / 822651844.0
      val d7 = 69997945.0 / 29380423.0

      fun loop (t, y, k1, h, errPrev, accSteps, rejSteps, rhsC, bytesUsed, tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (RK45, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (RK45, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.RK45: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (RK45, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
              else
                let
                  val y2 = RealVector.tabulate (n, fn i => RealVector.sub (y, i) + hStep * 0.2 * RealVector.sub (k1, i))
                  val k2 = fEval (t + 0.2 * hStep, y2)
                  val y3 = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * ((3.0 / 40.0) * RealVector.sub (k1, i) + (9.0 / 40.0) * RealVector.sub (k2, i)))
                  val k3 = fEval (t + 0.3 * hStep, y3)
                  val y4 = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * (
                      (44.0 / 45.0) * RealVector.sub (k1, i)
                      - (56.0 / 15.0) * RealVector.sub (k2, i)
                      + (32.0 / 9.0) * RealVector.sub (k3, i)))
                  val k4 = fEval (t + 0.8 * hStep, y4)
                  val y5 = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * (
                      (19372.0 / 6561.0) * RealVector.sub (k1, i)
                      - (25360.0 / 2187.0) * RealVector.sub (k2, i)
                      + (64448.0 / 6561.0) * RealVector.sub (k3, i)
                      - (212.0 / 729.0) * RealVector.sub (k4, i)))
                  val k5 = fEval (t + (8.0 / 9.0) * hStep, y5)
                  val y6 = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * (
                      (9017.0 / 3168.0) * RealVector.sub (k1, i)
                      - (355.0 / 33.0) * RealVector.sub (k2, i)
                      + (46732.0 / 5247.0) * RealVector.sub (k3, i)
                      + (49.0 / 176.0) * RealVector.sub (k4, i)
                      - (5103.0 / 18656.0) * RealVector.sub (k5, i)))
                  val tNew = t + hStep
                  val k6 = fEval (tNew, y6)
                  val yNew = RealVector.tabulate (n, fn i =>
                    RealVector.sub (y, i) + hStep * (
                      (35.0 / 384.0) * RealVector.sub (k1, i)
                      + (500.0 / 1113.0) * RealVector.sub (k3, i)
                      + (125.0 / 192.0) * RealVector.sub (k4, i)
                      - (2187.0 / 6784.0) * RealVector.sub (k5, i)
                      + (11.0 / 84.0) * RealVector.sub (k6, i)))
                  val k7 = fEval (tNew, yNew)
                  val rhsC' = rhsC + 6
                  val errV = RealVector.tabulate (n, fn i =>
                    hStep * (
                      (71.0 / 57600.0) * RealVector.sub (k1, i)
                      - (71.0 / 16695.0) * RealVector.sub (k3, i)
                      + (71.0 / 1920.0) * RealVector.sub (k4, i)
                      - (17253.0 / 339200.0) * RealVector.sub (k5, i)
                      + (22.0 / 525.0) * RealVector.sub (k6, i)
                      - (1.0 / 40.0) * RealVector.sub (k7, i)))
                  val err = I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                in
                  if not (Real.isFinite err) orelse not (Real.isFinite (I.vecNormInf yNew)) then
                    let val hNext = 0.25 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishSolution (RK45, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps + 1, rhsC', 0, 0, 0)
                      else
                        loop (t, y, k1, hNext, errPrev, accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                    end
                  else if err <= 1.0 then
                    let
                      val r2 = I.vecSub (yNew, y)
                      val r3 = RealVector.tabulate (n, fn i => hStep * RealVector.sub (k1, i) - RealVector.sub (r2, i))
                      val r4 = RealVector.tabulate (n, fn i =>
                        RealVector.sub (r2, i) - hStep * RealVector.sub (k7, i) - RealVector.sub (r3, i))
                      val r5 = RealVector.tabulate (n, fn i =>
                        hStep * (
                          d1 * RealVector.sub (k1, i)
                          + d3 * RealVector.sub (k3, i)
                          + d4 * RealVector.sub (k4, i)
                          + d5 * RealVector.sub (k5, i)
                          + d6 * RealVector.sub (k6, i)
                          + d7 * RealVector.sub (k7, i)))
                      val seg = SegDopri5 {t0 = t, h = hStep, r1 = y, r2 = r2, r3 = r3, r4 = r4, r5 = r5}
                      val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                      val evsR' = List.revAppend (hits, evsR)
                      val fac =
                        if err <= 1.0e~14 then 6.0
                        else
                          let
                            val raw = 0.9 * Math.pow (err, ~0.14) * Math.pow (Real.max (errPrev, 1.0e~4), 0.08)
                          in
                            Real.min (6.0, Real.max (0.2, raw))
                          end
                      val hNext = dir * Real.min (maxStep, Real.abs hStep * fac)
                    in
                      case termOpt of
                        SOME (hit, nm) =>
                          finishSolution (RK45, TerminatedByEvent nm, t0,
                            #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                            accSteps + 1, rejSteps, rhsC', 0, 0, 0)
                      | NONE =>
                          loop (tNew, yNew, k7, hNext, Real.max (err, 1.0e~4),
                                accSteps + 1, rejSteps, rhsC', IntInf.+ (bytesUsed, stepBytes),
                                tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                    end
                  else
                    let
                      val fac = Real.max (0.2, Real.min (0.8, 0.9 * Math.pow (err, ~0.2)))
                      val hNext = hStep * fac
                    in
                      loop (t, y, k1, hNext, errPrev, accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                    end
                end
            end
        end
    in
      loop (t0, y0, f0, hInit, 1.0e~4, 0, 0, initRhs, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  (* Hairer-Norsett-Wanner DOP853 (12-stage order 8(5,3) + 3 dense-output stages + stiffness detector) *)
  fun solveDOP853 (opts : options, lim : DiffEqLimits.t,
                   fEval : real * RealVector.vector -> RealVector.vector,
                   t0 : real, t1 : real, y0 : RealVector.vector,
                   events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val stiffCheck = #stiffCheck opts
      val maxSteps = #maxSteps lim
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (64 * n + 64)

      val cV = RealVector.fromList [
        0.0, 0.05260015195876773, 0.0789002279381516, 0.1183503419072274,
        0.2816496580927726, 0.3333333333333333, 0.25, 0.3076923076923077,
        0.6512820512820513, 0.6, 0.8571428571428571, 1.0,
        1.0, 0.1, 0.2, 0.7777777777777778
      ]

      val aRows : (int * real) list vector = Vector.fromList [
        [],
        [(0, 0.05260015195876773)],
        [(0, 0.0197250569845379), (1, 0.0591751709536137)],
        [(0, 0.02958758547680685), (2, 0.08876275643042054)],
        [(0, 0.2413651341592667), (2, ~0.8845494793282861), (3, 0.924834003261792)],
        [(0, 0.037037037037037035), (3, 0.17082860872947386), (4, 0.12546768756682242)],
        [(0, 0.037109375), (3, 0.17025221101954405), (4, 0.06021653898045596), (5, ~0.017578125)],
        [(0, 0.03709200011850479), (3, 0.17038392571223998), (4, 0.10726203044637328), (5, ~0.015319437748624402), (6, 0.008273789163814023)],
        [(0, 0.6241109587160757), (3, ~3.3608926294469414), (4, ~0.868219346841726), (5, 27.59209969944671), (6, 20.154067550477894), (7, ~43.48988418106996)],
        [(0, 0.47766253643826434), (3, ~2.4881146199716677), (4, ~0.590290826836843), (5, 21.230051448181193), (6, 15.279233632882423), (7, ~33.28821096898486), (8, ~0.020331201708508627)],
        [(0, ~0.9371424300859873), (3, 5.186372428844064), (4, 1.0914373489967295), (5, ~8.149787010746927), (6, ~18.52006565999696), (7, 22.739487099350505), (8, 2.4936055526796523), (9, ~3.0467644718982196)],
        [(0, 2.273310147516538), (3, ~10.53449546673725), (4, ~2.0008720582248625), (5, ~17.9589318631188), (6, 27.94888452941996), (7, ~2.8589982771350235), (8, ~8.87285693353063), (9, 12.360567175794303), (10, 0.6433927460157636)],
        [(0, 0.054293734116568765), (5, 4.450312892752409), (6, 1.8915178993145003), (7, ~5.801203960010585), (8, 0.3111643669578199), (9, ~0.1521609496625161), (10, 0.20136540080403034), (11, 0.04471061572777259)],
        [(0, 0.056167502283047954), (6, 0.25350021021662483), (7, ~0.2462390374708025), (8, ~0.12419142326381637), (9, 0.15329179827876568), (10, 0.00820105229563469), (11, 0.007567897660545699), (12, ~0.008298)],
        [(0, 0.03183464816350214), (5, 0.028300909672366776), (6, 0.053541988307438566), (7, ~0.05492374857139099), (10, ~0.00010834732869724932), (11, 0.0003825710908356584), (12, ~0.00034046500868740456), (13, 0.1413124436746325)],
        [(0, ~0.42889630158379194), (5, ~4.697621415361164), (6, 7.683421196062599), (7, 4.06898981839711), (8, 0.3567271874552811), (12, ~0.0013990241651590145), (13, 2.9475147891527724), (14, ~9.15095847217987)]
      ]

      val e5Terms : (int * real) list = [
        (0, 0.01312004499419488), (5, ~1.2251564463762044), (6, ~0.4957589496572502),
        (7, 1.6643771824549864), (8, ~0.35032884874997366), (9, 0.3341791187130175),
        (10, 0.08192320648511571), (11, ~0.022355307863886294)
      ]

      val e3Terms : (int * real) list = [
        (0, ~0.18980075407240762), (5, 4.450312892752409), (6, 1.8915178993145003),
        (7, ~5.801203960010585), (8, ~0.4226823213237919), (9, ~0.1521609496625161),
        (10, 0.20136540080403034), (11, 0.02265179219836082)
      ]

      val dRows : (int * real) list vector = Vector.fromList [
        [(0, ~8.428938276109013), (5, 0.5667149535193777), (6, ~3.0689499459498917), (7, 2.38466765651207), (8, 2.117034582445028), (9, ~0.871391583777973), (10, 2.2404374302607883), (11, 0.6315787787694688), (12, ~0.08899033645133331), (13, 18.148505520854727), (14, ~9.194632392478356), (15, ~4.436036387594894)],
        [(0, 10.427508642579134), (5, 242.28349177525817), (6, 165.20045171727028), (7, ~374.5467547226902), (8, ~22.113666853125306), (9, 7.733432668472264), (10, ~30.674084731089398), (11, ~9.332130526430229), (12, 15.697238121770845), (13, ~31.139403219565178), (14, ~9.35292435884448), (15, 35.81684148639408)],
        [(0, 19.985053242002433), (5, ~387.0373087493518), (6, ~189.17813819516758), (7, 527.8081592054236), (8, ~11.57390253995963), (9, 6.8812326946963), (10, ~1.0006050966910838), (11, 0.7777137798053443), (12, ~2.778205752353508), (13, ~60.19669523126412), (14, 84.32040550667716), (15, 11.99229113618279)],
        [(0, ~25.69393346270375), (5, ~154.18974869023643), (6, ~231.5293791760455), (7, 357.6391179106141), (8, 93.40532418362432), (9, ~37.45832313645163), (10, 104.0996495089623), (11, 29.8402934266605), (12, ~43.53345659001114), (13, 96.32455395918828), (14, ~39.17726167561544), (15, ~149.72683625798564)]
      ]

      fun linComb (ks : RealVector.vector array, terms : (int * real) list, scale : real) : RealVector.vector =
        RealVector.tabulate (n, fn i =>
          let
            fun sum ([], acc) = scale * acc
              | sum ((j, w) :: rest, acc) = sum (rest, acc + w * RealVector.sub (Array.sub (ks, j), i))
          in
            sum (terms, 0.0)
          end)

      fun linCombPlusY (y : RealVector.vector, ks : RealVector.vector array,
                        terms : (int * real) list, h : real) : RealVector.vector =
        RealVector.tabulate (n, fn i =>
          let
            fun sum ([], acc) = RealVector.sub (y, i) + h * acc
              | sum ((j, w) :: rest, acc) = sum (rest, acc + w * RealVector.sub (Array.sub (ks, j), i))
          in
            sum (terms, 0.0)
          end)

      val f0 = fEval (t0, y0)
      val () = I.checkFiniteVec ("Ivp.DOP853 rhs(t0, y0)", f0)
      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let val (h, e) = I.selectInitialStep (f0, y0, fEval, t0, t1, 8, rtol, atol, atolVec, maxStep)
            in (h, 1 + e) end

      val ks = Array.array (16, f0)

      fun loop (t, y, k0, h, errPrev, stiffCount, accSteps, rejSteps, rhsC, bytesUsed, tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (DOP853, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (DOP853, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.DOP853: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (DOP853, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
              else
                let
                  val () = Array.update (ks, 0, k0)
                  val y11Ref = ref y
                  fun runStage s =
                    if s >= 12 then ()
                    else
                      let
                        val ysS = linCombPlusY (y, ks, Vector.sub (aRows, s), hStep)
                        val () = if s = 11 then y11Ref := ysS else ()
                        val kS = fEval (t + RealVector.sub (cV, s) * hStep, ysS)
                      in
                        Array.update (ks, s, kS);
                        runStage (s + 1)
                      end
                  val () = runStage 1
                  val yNew = linCombPlusY (y, ks, Vector.sub (aRows, 12), hStep)
                  val tNew = t + hStep
                  val err5V = linComb (ks, e5Terms, hStep)
                  val err3V = linComb (ks, e3Terms, hStep)
                  val e5 = I.wrmsNorm (err5V, y, yNew, rtol, atol, atolVec)
                  val e3 = I.wrmsNorm (err3V, y, yNew, rtol, atol, atolVec)
                  val denom = e5 * e5 + 0.01 * e3 * e3
                  val err =
                    if not (Real.isFinite denom) then denom
                    else if denom <= 0.0 then 0.0
                    else (e5 * e5) / Math.sqrt denom
                  val rhsC1 = rhsC + 11
                in
                  if not (Real.isFinite err) orelse not (Real.isFinite (I.vecNormInf yNew)) then
                    let val hNext = 0.25 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishSolution (DOP853, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps + 1, rhsC1, 0, 0, 0)
                      else
                        loop (t, y, k0, hNext, errPrev, stiffCount, accSteps, rejSteps + 1, rhsC1, bytesUsed, tsR, ysR, segsR, evsR)
                    end
                  else if err <= 1.0 then
                    let
                      val k12 = fEval (tNew, yNew)
                      val () = Array.update (ks, 12, k12)
                      (* Hairer stiffness detector comparing stages 11 & 12 at c=1.0 *)
                      val stiffCount' =
                        if stiffCheck then
                          let
                            val dy11 = I.vecNorm2 (I.vecSub (yNew, !y11Ref))
                            val dk11 = I.vecNorm2 (I.vecSub (k12, Array.sub (ks, 11)))
                            val hlamb = if dy11 > 1.0e~300 then Real.abs hStep * (dk11 / dy11) else 0.0
                          in
                            if hlamb > 6.1 then stiffCount + 1 else Int.max (0, stiffCount - 1)
                          end
                        else 0
                      (* Compute 3 extra stages (13, 14, 15) for 7th-order dense output *)
                      fun runExtra s =
                        if s >= 16 then ()
                        else
                          let
                            val ysS = linCombPlusY (y, ks, Vector.sub (aRows, s), hStep)
                            val kS = fEval (t + RealVector.sub (cV, s) * hStep, ysS)
                          in
                            Array.update (ks, s, kS);
                            runExtra (s + 1)
                          end
                      val () = runExtra 13
                      val rhsC2 = rhsC1 + 4
                      val f1 = I.vecSub (yNew, y)
                      val f2 = RealVector.tabulate (n, fn i => hStep * RealVector.sub (k0, i) - RealVector.sub (f1, i))
                      val f3 = RealVector.tabulate (n, fn i =>
                        RealVector.sub (f1, i) - hStep * RealVector.sub (k12, i) - RealVector.sub (f2, i))
                      val f4 = linComb (ks, Vector.sub (dRows, 0), hStep)
                      val f5 = linComb (ks, Vector.sub (dRows, 1), hStep)
                      val f6 = linComb (ks, Vector.sub (dRows, 2), hStep)
                      val f7 = linComb (ks, Vector.sub (dRows, 3), hStep)
                      val seg = SegDop853 {
                        t0 = t, h = hStep, f0 = y, f1 = f1, f2 = f2, f3 = f3,
                        f4 = f4, f5 = f5, f6 = f6, f7 = f7
                      }
                      val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                      val evsR' = List.revAppend (hits, evsR)
                      val fac =
                        if err <= 1.0e~16 then 6.0
                        else
                          let
                            val raw = 0.9 * Math.pow (err, ~1.0 / 8.0) * Math.pow (Real.max (errPrev, 1.0e~4), 0.0)
                          in
                            Real.min (6.0, Real.max (0.2, raw))
                          end
                      val hNext = dir * Real.min (maxStep, Real.abs hStep * fac)
                    in
                      case termOpt of
                        SOME (hit, nm) =>
                          finishSolution (DOP853, TerminatedByEvent nm, t0,
                            #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                            accSteps + 1, rejSteps, rhsC2, 0, 0, 0)
                      | NONE =>
                          if stiffCheck andalso stiffCount' >= 15 then
                            finishSolution (DOP853, StiffnessDetected, t0,
                              tNew :: tsR, yNew :: ysR, seg :: segsR, evsR',
                              accSteps + 1, rejSteps, rhsC2, 0, 0, 0)
                          else
                            loop (tNew, yNew, k12, hNext, Real.max (err, 1.0e~4), stiffCount',
                                  accSteps + 1, rejSteps, rhsC2, IntInf.+ (bytesUsed, stepBytes),
                                  tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                    end
                  else
                    let
                      val fac = Real.max (0.2, Real.min (0.8, 0.9 * Math.pow (err, ~1.0 / 8.0)))
                      val hNext = hStep * fac
                    in
                      loop (t, y, k0, hNext, errPrev, stiffCount, accSteps, rejSteps + 1, rhsC1, bytesUsed, tsR, ysR, segsR, evsR)
                    end
                end
            end
        end
    in
      loop (t0, y0, f0, hInit, 1.0e~4, 0, 0, 0, initRhs, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  (* ========================================================================
     2. Variable-Order Variable-Step Adams-Bashforth-Moulton (orders 1-12)
     ======================================================================== *)

  (* Build variable-step Newton divided differences of derivative history:
     `histT[0] = t_n, histT[1] = t_{n-1}, ..., histT[m-1] = t_{n-m+1}`
     Returns `phi[j] = f[t_n, ..., t_{n-j}]` for `j = 0 .. m-1`. *)
  fun dividedDiffs (n : int, m : int, histT : real vector, histF : RealVector.vector vector)
      : RealVector.vector vector =
    let
      val tbl = Array.tabulate (m, fn i => Vector.sub (histF, i))
      val out = Array.array (m, Vector.sub (histF, 0))
      fun level j =
        if j >= m then ()
        else
          let
            fun col i =
              if i >= m - j then ()
              else
                let
                  val dt = Vector.sub (histT, i) - Vector.sub (histT, i + j)
                  val invDt = 1.0 / dt
                  val vHi = Array.sub (tbl, i)
                  val vLo = Array.sub (tbl, i + 1)
                  val dd = RealVector.tabulate (n, fn r =>
                    (RealVector.sub (vHi, r) - RealVector.sub (vLo, r)) * invDt)
                in
                  Array.update (tbl, i, dd);
                  col (i + 1)
                end
            val () = col 0
            val () = Array.update (out, j, Array.sub (tbl, 0))
          in
            level (j + 1)
          end
      val () = level 1
    in
      Array.vector out
    end

  (* Compute polynomial basis `q_j(s) = prod_{i=0}^{j-1} (s + (t_n - histT[i]))`
     in power basis `sum_r c[r] s^r`, its integral `g_j = int_0^h q_j(s) ds`,
     value `q_j(h)`, and error integral `e_j = int_0^h (s - h) q_{j-1}(s) ds`. *)
  fun adamsBasis (k : int, tN : real, h : real, histT : real vector)
      : {g : real vector, qh : real vector, errInt : real vector, qPolys : real vector vector} =
    let
      val gArr = Array.array (k + 1, 0.0)
      val qhArr = Array.array (k + 1, 1.0)
      val eArr = Array.array (k + 1, 0.0)
      val polys = Array.array (k + 1, Vector.fromList [1.0])

      fun evalPoly (p : real vector, s : real) : real =
        let
          val d = Vector.length p
          fun lp (r, acc) = if r < 0 then acc else lp (r - 1, Vector.sub (p, r) + s * acc)
        in
          lp (d - 1, 0.0)
        end

      fun intPoly (p : real vector, s : real) : real =
        let
          val d = Vector.length p
          fun lp (r, pow, acc) =
            if r >= d then acc
            else lp (r + 1, pow * s, acc + Vector.sub (p, r) * pow / Real.fromInt (r + 1))
        in
          lp (0, s, 0.0)
        end

      fun intShifted (p : real vector, s : real) : real =
        let
          val d = Vector.length p
          fun lp (r, pow, acc) =
            if r >= d then acc
            else
              let
                val c = Vector.sub (p, r)
                val term = c * (pow * s / Real.fromInt (r + 2) - s * pow / Real.fromInt (r + 1))
              in
                lp (r + 1, pow * s, acc + term)
              end
        in
          lp (0, s, 0.0)
        end

      val () = Array.update (gArr, 0, h)
      val () = Array.update (qhArr, 0, 1.0)
      val () = Array.update (eArr, 0, ~0.5 * h * h)

      fun build j =
        if j > k then ()
        else
          let
            val prev = Array.sub (polys, j - 1)
            val xi = tN - Vector.sub (histT, j - 1)
            val pLen = Vector.length prev
            val next = Vector.tabulate (pLen + 1, fn r =>
              let
                val a = if r < pLen then xi * Vector.sub (prev, r) else 0.0
                val b = if r > 0 then Vector.sub (prev, r - 1) else 0.0
              in
                a + b
              end)
          in
            Array.update (polys, j, next);
            Array.update (gArr, j, intPoly (next, h));
            Array.update (qhArr, j, evalPoly (next, h));
            Array.update (eArr, j, intShifted (prev, h));
            build (j + 1)
          end
      val () = build 1
    in
      {g = Array.vector gArr, qh = Array.vector qhArr, errInt = Array.vector eArr, qPolys = Array.vector polys}
    end

  fun solveAdams (opts : options, lim : DiffEqLimits.t,
                  fEval : real * RealVector.vector -> RealVector.vector,
                  t0 : real, t1 : real, y0 : RealVector.vector,
                  events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxOrd =
        case #maxOrder opts of
          NONE => 12
        | SOME mo =>
            if mo < 1 orelse mo > 12 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.Adams: maxOrder must be in 1..12")
            else mo
      val maxSteps = #maxSteps lim
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (32 * n + 64)

      val f0 = fEval (t0, y0)
      val () = I.checkFiniteVec ("Ivp.Adams rhs(t0, y0)", f0)
      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let val (h, e) = I.selectInitialStep (f0, y0, fEval, t0, t1, 2, rtol, atol, atolVec, maxStep)
            in (h, 1 + e) end

      fun takeList (xs, m) =
        if m <= 0 then []
        else case xs of [] => [] | x :: r => x :: takeList (r, m - 1)

      fun loop (t, y, histT : real list, histF : RealVector.vector list,
                ord : int, h : real, hold : int,
                accSteps, rejSteps, rhsC, bytesUsed, tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (Adams, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (Adams, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.Adams: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (Adams, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, 0, 0, 0)
              else
                let
                  val histLen = List.length histT
                  val k = Int.min (ord, histLen) (* Predictor order k >= 1, corrector order k+1 *)
                  val htV = Vector.fromList (takeList (histT, Int.min (histLen, k + 1)))
                  val hfV = Vector.fromList (takeList (histF, Int.min (histLen, k + 1)))
                  val phis = dividedDiffs (n, Vector.length htV, htV, hfV)
                  val basis = adamsBasis (k, t, hStep, htV)
                  val gV = #g basis
                  val qhV = #qh basis
                  val errIntV = #errInt basis

                  (* Adams-Bashforth predictor y_p and P_{k-1}(t_{n+1}) *)
                  val yPred = RealVector.tabulate (n, fn i =>
                    let
                      fun sum (j, acc) =
                        if j >= k then RealVector.sub (y, i) + acc
                        else sum (j + 1, acc + Vector.sub (gV, j) * RealVector.sub (Vector.sub (phis, j), i))
                    in
                      sum (0, 0.0)
                    end)
                  val fPred = RealVector.tabulate (n, fn i =>
                    let
                      fun sum (j, acc) =
                        if j >= k then acc
                        else sum (j + 1, acc + Vector.sub (qhV, j) * RealVector.sub (Vector.sub (phis, j), i))
                    in
                      sum (0, 0.0)
                    end)
                  val gammaK = Vector.sub (gV, k) / Vector.sub (qhV, k)
                  val tNew = t + hStep

                  (* Functional corrector iteration (PECE / PEC^m E) *)
                  fun corrIter (iter, yCur, fCur, rhsCnt) =
                    let
                      val yNext = RealVector.tabulate (n, fn i =>
                        RealVector.sub (yPred, i) + gammaK * (RealVector.sub (fCur, i) - RealVector.sub (fPred, i)))
                      val diff = I.wrmsNorm (I.vecSub (yNext, yCur), y, yNext, rtol, atol, atolVec)
                    in
                      if not (Real.isFinite diff) orelse not (Real.isFinite (I.vecNormInf yNext)) then
                        (false, yNext, fCur, rhsCnt)
                      else if diff <= 0.05 then
                        let val fFinal = fEval (tNew, yNext)
                        in (true, yNext, fFinal, rhsCnt + 1) end
                      else if iter >= 4 then
                        (false, yNext, fCur, rhsCnt)
                      else
                        let val fNext = fEval (tNew, yNext)
                        in corrIter (iter + 1, yNext, fNext, rhsCnt + 1) end
                    end
                  val f0Corr = fEval (tNew, yPred)
                  val (convOk, yNew, fNew, rhsC') = corrIter (1, yPred, f0Corr, rhsC + 1)
                in
                  if not convOk then
                    loop (t, y, histT, histF, Int.max (1, ord - 1), 0.5 * hStep, 0,
                          accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                  else
                    let
                      (* Divided difference f[t_{n+1}, t_n, ..., t_{n-k+1}] *)
                      val qkH = Vector.sub (qhV, k)
                      val ddK = RealVector.tabulate (n, fn i =>
                        (RealVector.sub (fNew, i) - RealVector.sub (fPred, i)) / qkH)
                      (* Local truncation error of order-(k+1) corrector:
                         If we have k+1 past points, compute dd_{k+1} = (dd_k - phi_k) / (t_{n+1} - t_{n-k});
                         else fall back to predictor-corrector difference scaled by error factor. *)
                      val err =
                        if Vector.length phis > k then
                          let
                            val dtSpan = tNew - Vector.sub (htV, k)
                            val errCoeff = Vector.sub (errIntV, k) / dtSpan
                            val phiK = Vector.sub (phis, k)
                            val errV = RealVector.tabulate (n, fn i =>
                              errCoeff * (RealVector.sub (ddK, i) - RealVector.sub (phiK, i)))
                          in
                            I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                          end
                        else
                          let
                            val errV = RealVector.tabulate (n, fn i =>
                              0.5 * (RealVector.sub (yNew, i) - RealVector.sub (yPred, i)))
                          in
                            I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                          end
                    in
                      if not (Real.isFinite err) then
                        loop (t, y, histT, histF, Int.max (1, ord - 1), 0.25 * hStep, 0,
                              accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                      else if err <= 1.0 then
                        let
                          val fN = List.hd histF
                          val seg = SegHermite {t0 = t, h = hStep, y0 = y, f0 = fN, y1 = yNew, f1 = fNew}
                          val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                          val evsR' = List.revAppend (hits, evsR)
                          val histT' = takeList (tNew :: histT, maxOrd + 2)
                          val histF' = takeList (fNew :: histF, maxOrd + 2)
                          val pEff = k + 1
                          val facCur =
                            if err <= 1.0e~16 then 2.0
                            else Real.min (2.0, Real.max (0.2, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (pEff + 1))))
                          (* Order selection when hold >= k+1 *)
                          val (ordNext, facBest, holdNext) =
                            if hold >= k + 1 then
                              let
                                (* Estimate error at order k-1 (if k > 1) *)
                                val facDown =
                                  if k > 1 then
                                    let
                                      val eDownV = RealVector.tabulate (n, fn i =>
                                        Vector.sub (errIntV, k - 1) * RealVector.sub (Vector.sub (phis, k - 1), i))
                                      val eDown = I.wrmsNorm (eDownV, y, yNew, rtol, atol, atolVec)
                                    in
                                      if eDown <= 1.0e~16 then 2.0
                                      else Real.min (2.0, 0.9 * Math.pow (eDown, ~1.0 / Real.fromInt k))
                                    end
                                  else 0.0
                                (* Estimate raising order to k+1 (if k < maxOrd and enough history) *)
                                val facUp =
                                  if k < maxOrd andalso List.length histT' > k + 1 then
                                    let
                                      val htUp = Vector.fromList (takeList (histT', k + 2))
                                      val hfUp = Vector.fromList (takeList (histF', k + 2))
                                      val phiUp = dividedDiffs (n, k + 2, htUp, hfUp)
                                      val ddTop = Vector.sub (phiUp, k + 1)
                                      val eUpV = RealVector.tabulate (n, fn i =>
                                        Math.pow (Real.abs hStep, Real.fromInt (k + 2)) / Real.fromInt (k + 2) * RealVector.sub (ddTop, i))
                                      val eUp = I.wrmsNorm (eUpV, y, yNew, rtol, atol, atolVec)
                                    in
                                      if eUp <= 1.0e~16 then 2.0
                                      else Real.min (2.0, 0.85 * Math.pow (eUp, ~1.0 / Real.fromInt (k + 3)))
                                    end
                                  else 0.0
                              in
                                if facUp > 1.15 * facCur andalso facUp >= facDown then (k + 1, facUp, 0)
                                else if facDown > 1.15 * facCur then (k - 1, facDown, 0)
                                else (ord, facCur, hold + 1)
                              end
                            else if k < maxOrd andalso List.length histT' > k andalso accSteps < maxOrd andalso err < 0.25 then
                              (Int.min (maxOrd, ord + 1), facCur, 0)
                            else
                              (ord, facCur, hold + 1)
                          val hNext = dir * Real.min (maxStep, Real.abs hStep * facBest)
                        in
                          case termOpt of
                            SOME (hit, nm) =>
                              finishSolution (Adams, TerminatedByEvent nm, t0,
                                #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                                accSteps + 1, rejSteps, rhsC', 0, 0, 0)
                          | NONE =>
                              loop (tNew, yNew, histT', histF', ordNext, hNext, holdNext,
                                    accSteps + 1, rejSteps, rhsC', IntInf.+ (bytesUsed, stepBytes),
                                    tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                        end
                      else
                        let
                          val pEff = k + 1
                          val fac = Real.max (0.2, Real.min (0.7, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (pEff + 1))))
                          val ordNext = if rejSteps > 0 andalso ord > 1 then ord - 1 else ord
                        in
                          loop (t, y, histT, histF, ordNext, hStep * fac, 0,
                                accSteps, rejSteps + 1, rhsC', bytesUsed, tsR, ysR, segsR, evsR)
                        end
                    end
                end
            end
        end
    in
      loop (t0, y0, [t0], [f0], 1, hInit, 0, 0, 0, initRhs, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  (* ========================================================================
     3. Stiff Variable-Order Variable-Step BDF (orders 1-5)
     ======================================================================== *)

  (* Evaluate degree-(m-1) Newton interpolating polynomial and its derivative at `tEval`
     through `histT[0..m-1]` and `histY[0..m-1]`. *)
  fun evalInterpAndDeriv (n : int, m : int, histT : real vector, histY : RealVector.vector vector,
                          tEval : real) : RealVector.vector * RealVector.vector =
    if m <= 1 then (Vector.sub (histY, 0), I.vecZero n)
    else
      let
        val phis = dividedDiffs (n, m, histT, histY)
        (* Horner evaluation of Newton polynomial and its derivative:
           p(t) = phi_0 + (t - t_0)(phi_1 + (t - t_1)(...)) *)
        fun evalAt i =
          let
            fun horner (j, pVal, dpVal) =
              if j < 0 then (pVal, dpVal)
              else
                let
                  val dt = tEval - Vector.sub (histT, j)
                  val phiJ = RealVector.sub (Vector.sub (phis, j), i)
                  val dpNew = pVal + dt * dpVal
                  val pNew = phiJ + dt * pVal
                in
                  horner (j - 1, pNew, dpNew)
                end
            val top = RealVector.sub (Vector.sub (phis, m - 1), i)
          in
            horner (m - 2, top, 0.0)
          end
        val pArr = RealArray.array (n, 0.0)
        val dpArr = RealArray.array (n, 0.0)
        fun fill i =
          if i >= n then ()
          else
            let val (pv, dpv) = evalAt i
            in RealArray.update (pArr, i, pv); RealArray.update (dpArr, i, dpv); fill (i + 1) end
        val () = fill 0
      in
        (RealArray.vector pArr, RealArray.vector dpArr)
      end

  fun solveBdf (opts : options, lim : DiffEqLimits.t,
                rhs : real * RealVector.vector -> RealVector.vector,
                jacSpec : jacobian, mass : mass_matrix,
                t0 : real, t1 : real, y0 : RealVector.vector,
                events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxOrd =
        case #maxOrder opts of
          NONE => 5
        | SOME mo =>
            if mo < 1 orelse mo > 5 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.Bdf: maxOrder must be in 1..5")
            else mo
      val maxSteps = #maxSteps lim
      val maxNewton = Int.min (12, #maxNewtonIter lim)
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (32 * n + 64)

      val () =
        case jacSpec of
          FiniteDiffDense => I.checkBytes (lim, "Ivp.Bdf dense Jacobian", IntInf.* (IntInf.fromInt 8, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
        | AnalyticDense _ => I.checkBytes (lim, "Ivp.Bdf dense Jacobian", IntInf.* (IntInf.fromInt 8, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
        | _ => ()

      val coloringOpt =
        case jacSpec of
          FiniteDiffSparse pat => SOME (I.buildSparseColoring pat)
        | _ => NONE

      val me = prepareMass (n, mass, false)
      val f0 = rhs (t0, y0)
      val () = I.checkFiniteVec ("Ivp.Bdf rhs(t0, y0)", f0)
      val yp0 =
        (solveMass (me, n, t0, y0, f0))
        handle DiffEqError.Error _ => f0

      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let
              val d0 = I.wrmsNorm (y0, y0, y0, rtol, atol, atolVec)
              val d1 = I.wrmsNorm (yp0, y0, y0, rtol, atol, atolVec)
              val h0 = if d0 < 1.0e~5 orelse d1 < 1.0e~5 then 1.0e~6 else 0.01 * (d0 / d1)
              val h0 = Real.min (Real.min (h0, Real.abs (t1 - t0)), maxStep)
              val h0 = if not (Real.isFinite h0) orelse h0 <= 0.0 then Real.min (1.0e~6, Real.abs (t1 - t0)) else h0
            in
              (dir * h0, 1)
            end

      val isStateMass =
        case mass of MassStateDense _ => true | MassStateSparse _ => true | _ => false

      fun takeList (xs, m) =
        if m <= 0 then []
        else case xs of [] => [] | x :: r => x :: takeList (r, m - 1)

      fun loop (t, y, yp, histT : real list, histY : RealVector.vector list,
                ord : int, h : real, hold : int,
                jacOpt : jac_cache option, rfOpt : (real * real_factor) option,
                accSteps, rejSteps, rhsC, jacC, luC, linC, bytesUsed,
                tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (Bdf, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (Bdf, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.Bdf: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (Bdf, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
              else
                let
                  val tNew = t + hStep
                  val histLen = List.length histT
                  val k = Int.min (ord, histLen)
                  val htK = Vector.fromList (takeList (histT, k))
                  val hyK = Vector.fromList (takeList (histY, k))
                  val (qVal, qDeriv) = evalInterpAndDeriv (n, k, htK, hyK, tNew)
                  (* Variable-step BDF leading coefficient alpha_s = sum_{j=0}^{k-1} 1/(t_{n+1} - t_{n-j}) *)
                  val alphaS =
                    let
                      fun sum (j, acc) =
                        if j >= k then acc
                        else sum (j + 1, acc + 1.0 / (tNew - Vector.sub (htK, j)))
                    in
                      sum (0, 0.0)
                    end
                  (* Degree-k predictor for initial guess & LTE (uses k+1 points if available) *)
                  val (yPred, hasFullPred, dtSpanPred) =
                    if histLen >= k + 1 then
                      let
                        val htP = Vector.fromList (takeList (histT, k + 1))
                        val hyP = Vector.fromList (takeList (histY, k + 1))
                        val (ypV, _) = evalInterpAndDeriv (n, k + 1, htP, hyP, tNew)
                      in
                        (ypV, true, tNew - Vector.sub (htP, k))
                      end
                    else
                      (I.vecAxpy (hStep, yp, y), false, 2.0 * hStep)

                  val newtonTol = Real.max (10.0 * I.eps / rtol, Real.min (0.03, Math.pow (rtol, 0.5))) * 0.1

                  fun residualOf yCur =
                    let
                      val yDot = RealVector.tabulate (n, fn i =>
                        RealVector.sub (qDeriv, i) + alphaS * (RealVector.sub (yCur, i) - RealVector.sub (qVal, i)))
                      val myDot = applyMass (me, n, tNew, yCur, yDot)
                      val fVal = rhs (tNew, yCur)
                    in
                      (I.vecSub (myDot, fVal), yDot, fVal)
                    end

                  fun ensureFactor (forceJac : bool, jO, rO, yAt, fAt, rC, jC, lC) =
                    let
                      val needJac =
                        forceJac orelse isStateMass orelse (case jO of NONE => true | SOME _ => false)
                      val (jc, rC1, jC1) =
                        if needJac then
                          case (isStateMass, jacSpec) of
                            (true, FiniteDiffDense) =>
                              (* Include d(M(t,y) y')/dy directly via FD of residual! *)
                              let
                                val (res0, _, _) = residualOf yAt
                                val (jRes, evs) = I.fdDenseJacobian (fn yy => #1 (residualOf yy), yAt, res0)
                                (* Store as fake -J with alpha_s=0 by factoring directly below *)
                                val negJ = I.vecScale (~1.0, jRes)
                              in
                                (JcDense negJ, rC + evs + 1, jC + 1)
                              end
                          | _ =>
                              let val (jNew, evs) = computeJac (n, jacSpec, coloringOpt, rhs, tNew, yAt, fAt)
                              in (jNew, rC + evs, jC + 1) end
                        else
                          (valOf jO, rC, jC)
                      val needLu =
                        needJac orelse (case rO of
                          NONE => true
                        | SOME (aPrev, _) => Real.abs (alphaS / aPrev - 1.0) > 0.2)
                      val (rf, lC1) =
                        if needLu then
                          case (isStateMass, jacSpec, jc) of
                            (true, FiniteDiffDense, JcDense negJ) =>
                              (RfDense (I.denseLuFactor (n, I.vecScale (~1.0, negJ))), lC + 1)
                          | _ =>
                              (factorRealPencil (n, alphaS, me, jc, tNew, yAt), lC + 1)
                        else
                          (#2 (valOf rO), lC)
                    in
                      (SOME jc, SOME (alphaS, rf), rf, rC1, jC1, lC1)
                    end

                  fun runNewton (yInitN, jO, rO, jacFresh, rC, jC, lC, sC) =
                    let
                      val (res0, yDot0, f0N) = residualOf yInitN
                      val (jO1, rO1, rf, rC1, jC1, lC1) =
                        ensureFactor (false, jO, rO, yInitN, f0N, rC + 1, jC, lC)
                      val gmresTol = Real.min (1.0e~2 * newtonTol, 1.0e~8)

                      fun iterN (it, yCur, resCur, yDotCur, prevNorm, rfCur, jOC, rOC, fresh, rc, jc, lc, sc) =
                        let
                          val negRes = I.vecScale (~1.0, resCur)
                          val dy = solveRealPencil (n, rfCur, negRes, gmresTol)
                          val sc1 = sc + 1
                          val yNext = I.vecAdd (yCur, dy)
                          val dyNorm = I.wrmsNorm (dy, y, yNext, rtol, atol, atolVec)
                        in
                          if not (Real.isFinite dyNorm) orelse not (Real.isFinite (I.vecNormInf yNext)) then
                            if not fresh then
                              let
                                val (_, _, fRef) = residualOf yInitN
                                val (jO2, rO2, rf2, rc2, jc2, lc2) =
                                  ensureFactor (true, jOC, rOC, yInitN, fRef, rc + 1, jc, lc)
                              in
                                iterN (0, yInitN, res0, yDot0, 0.0, rf2, jO2, rO2, true, rc2, jc2, lc2, sc1)
                              end
                            else (false, yCur, yDotCur, jOC, rOC, rc, jc, lc, sc1)
                          else
                            let
                              val rate = if it > 0 andalso prevNorm > 0.0 then dyNorm / prevNorm else 0.0
                              val converged =
                                dyNorm <= newtonTol
                                orelse (it > 0 andalso rate < 1.0 andalso (rate / (1.0 - rate)) * dyNorm <= newtonTol)
                              val (resNext, yDotNext, fNext) = residualOf yNext
                              val rc2 = rc + 1
                            in
                              if converged then
                                (true, yNext, yDotNext, jOC, rOC, rc2, jc, lc, sc1)
                              else if it + 1 >= maxNewton orelse (it > 0 andalso rate >= 0.9) then
                                if not fresh then
                                  let
                                    val (jO2, rO2, rf2, rc3, jc2, lc2) =
                                      ensureFactor (true, jOC, rOC, yInitN, fNext, rc2, jc, lc)
                                  in
                                    iterN (0, yInitN, res0, yDot0, 0.0, rf2, jO2, rO2, true, rc3, jc2, lc2, sc1)
                                  end
                                else
                                  (false, yNext, yDotNext, jOC, rOC, rc2, jc, lc, sc1)
                              else
                                iterN (it + 1, yNext, resNext, yDotNext, dyNorm, rfCur, jOC, rOC, fresh, rc2, jc, lc, sc1)
                            end
                        end
                    in
                      iterN (0, yInitN, res0, yDot0, 0.0, rf, jO1, rO1, jacFresh, rC1, jC1, lC1, sC)
                    end
                    handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                      (false, yInitN, yp, NONE, NONE, rC, jC, lC, sC)

                  val (convOk, yNew, ypNew, jacO', rfO', rhsC', jacC', luC', linC') =
                    runNewton (yPred, jacOpt, rfOpt, false, rhsC, jacC, luC, linC)
                in
                  if not convOk then
                    let
                      val hNext = 0.5 * hStep
                      val ordNext = Int.max (1, ord - 1)
                    in
                      if Real.abs hNext < minStep then
                        finishSolution (Bdf, ConvergenceFailed, t0, tsR, ysR, segsR, evsR,
                          accSteps, rejSteps + 1, rhsC', jacC', luC', linC')
                      else
                        loop (t, y, yp, histT, histY, ordNext, hNext, 0,
                              NONE, NONE, accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, segsR, evsR)
                    end
                  else
                    let
                      val lteScale =
                        if hasFullPred then 1.0 / (alphaS * dtSpanPred)
                        else 0.5
                      val errV = I.vecScale (lteScale, I.vecSub (yNew, yPred))
                      val err = I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                    in
                      if not (Real.isFinite err) then
                        loop (t, y, yp, histT, histY, Int.max (1, ord - 1), 0.25 * hStep, 0,
                              NONE, NONE, accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, segsR, evsR)
                      else if err <= 1.0 then
                        let
                          val seg = SegHermite {t0 = t, h = hStep, y0 = y, f0 = yp, y1 = yNew, f1 = ypNew}
                          val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                          val evsR' = List.revAppend (hits, evsR)
                          val histT' = takeList (tNew :: histT, maxOrd + 3)
                          val histY' = takeList (yNew :: histY, maxOrd + 3)
                          val facCur =
                            if err <= 1.0e~14 then 4.0
                            else Real.min (4.0, Real.max (0.2, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (k + 1))))
                          (* Order selection across k-1, k, k+1 after holding for k+1 steps *)
                          val (ordNext, facBest, holdNext) =
                            if hold >= k + 1 then
                              let
                                val htAll = Vector.fromList histT'
                                val hyAll = Vector.fromList histY'
                                val mAll = Vector.length htAll
                                val dds = dividedDiffs (n, Int.min (mAll, k + 3), htAll, hyAll)
                                val facDown =
                                  if k > 1 andalso Vector.length dds > k then
                                    let
                                      val eD = I.wrmsNorm (
                                        I.vecScale (Math.pow (Real.abs hStep, Real.fromInt k) / Real.fromInt k, Vector.sub (dds, k)),
                                        y, yNew, rtol, atol, atolVec)
                                    in
                                      if eD <= 1.0e~14 then 4.0
                                      else Real.min (4.0, 0.9 * Math.pow (eD, ~1.0 / Real.fromInt k))
                                    end
                                  else 0.0
                                val facUp =
                                  if k < maxOrd andalso Vector.length dds > k + 2 then
                                    let
                                      val eU = I.wrmsNorm (
                                        I.vecScale (Math.pow (Real.abs hStep, Real.fromInt (k + 2)) / Real.fromInt (k + 2), Vector.sub (dds, k + 2)),
                                        y, yNew, rtol, atol, atolVec)
                                    in
                                      if eU <= 1.0e~14 then 4.0
                                      else Real.min (4.0, 0.85 * Math.pow (eU, ~1.0 / Real.fromInt (k + 2)))
                                    end
                                  else 0.0
                              in
                                if facUp > 1.15 * facCur andalso facUp >= facDown then (k + 1, facUp, 0)
                                else if facDown > 1.15 * facCur then (k - 1, facDown, 0)
                                else (k, facCur, hold + 1)
                              end
                            else if k < maxOrd andalso List.length histT' >= k + 1 andalso accSteps < maxOrd andalso err < 0.25 then
                              (k + 1, facCur, 0)
                            else
                              (k, facCur, hold + 1)
                          val hNext = dir * Real.min (maxStep, Real.abs hStep * facBest)
                        in
                          case termOpt of
                            SOME (hit, nm) =>
                              finishSolution (Bdf, TerminatedByEvent nm, t0,
                                #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                                accSteps + 1, rejSteps, rhsC', jacC', luC', linC')
                          | NONE =>
                              loop (tNew, yNew, ypNew, histT', histY', ordNext, hNext, holdNext,
                                    jacO', rfO', accSteps + 1, rejSteps, rhsC', jacC', luC', linC',
                                    IntInf.+ (bytesUsed, stepBytes),
                                    tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                        end
                      else
                        let
                          val fac = Real.max (0.2, Real.min (0.7, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (k + 1))))
                        in
                          loop (t, y, yp, histT, histY, k, hStep * fac, 0,
                                jacO', rfO', accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                                bytesUsed, tsR, ysR, segsR, evsR)
                        end
                    end
                end
            end
        end
    in
      loop (t0, y0, yp0, [t0], [y0], 1, hInit, 0, NONE, NONE,
            0, 0, initRhs, 0, 0, 0, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  (* ========================================================================
     4. Hairer-Wanner RadauIIA5 (3-stage 5th-order L-stable IRK)
     ======================================================================== *)

  fun solveRadauIIA5 (opts : options, lim : DiffEqLimits.t,
                      rhs : real * RealVector.vector -> RealVector.vector,
                      jacSpec : jacobian, mass : mass_matrix,
                      t0 : real, t1 : real, y0 : RealVector.vector,
                      events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxSteps = #maxSteps lim
      val maxNewton = Int.min (10, #maxNewtonIter lim)
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (40 * n + 64)

      val () =
        case jacSpec of
          FiniteDiffDense => I.checkBytes (lim, "Ivp.RadauIIA5 dense Jacobian", IntInf.* (IntInf.fromInt 24, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
        | AnalyticDense _ => I.checkBytes (lim, "Ivp.RadauIIA5 dense Jacobian", IntInf.* (IntInf.fromInt 24, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))
        | _ => ()

      val coloringOpt =
        case jacSpec of
          FiniteDiffSparse pat => SOME (I.buildSparseColoring pat)
        | _ => NONE

      val me = prepareMass (n, mass, false)
      val f0 = rhs (t0, y0)
      val () = I.checkFiniteVec ("Ivp.RadauIIA5 rhs(t0, y0)", f0)

      val (hInit, initRhs) =
        case #initialStep opts of
          SOME h0 => (dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep)), 1)
        | NONE =>
            let
              val yp0 = (solveMass (me, n, t0, y0, f0)) handle DiffEqError.Error _ => f0
              val d0 = I.wrmsNorm (y0, y0, y0, rtol, atol, atolVec)
              val d1 = I.wrmsNorm (yp0, y0, y0, rtol, atol, atolVec)
              val h0 = if d0 < 1.0e~5 orelse d1 < 1.0e~5 then 1.0e~6 else 0.01 * (d0 / d1)
              val h0 = Real.min (Real.min (h0, Real.abs (t1 - t0)), maxStep)
              val h0 = if not (Real.isFinite h0) orelse h0 <= 0.0 then Real.min (1.0e~6, Real.abs (t1 - t0)) else h0
            in
              (dir * h0, 1)
            end

      (* Hairer-Wanner RadauIIA5 exact constants *)
      val c1 = 0.15505102572168222
      val c2 = 0.6449489742783178
      val muReal = 3.637834252744496
      val muAlpha = 2.6810828736277523
      val muBeta = ~3.050430199247411

      val e1 = ~10.048809399827414
      val e2 = 1.382142733160748
      val e3 = ~0.3333333333333333

      val t00 = 0.09443876248897524   val t01 = ~0.1412552950209542  val t02 = 0.03002919410514742
      val t10 = 0.2502131229653333    val t11 = 0.20412935229379994  val t12 = ~0.3829421127572619
      val t20 = 1.0                   val t21 = 1.0                  val t22 = 0.0

      val ti00 = 4.178718591551904    val ti01 = 0.32768282076106237 val ti02 = 0.5233764454994495
      val ti10 = ~4.178718591551904   val ti11 = ~0.32768282076106237 val ti12 = 0.47662355450055044
      val ti20 = 0.5028726349457868   val ti21 = ~2.571926949855605  val ti22 = 0.5960392048282249

      val p00 = 10.048809399827414    val p01 = ~25.62959144707664   val p02 = 15.580782047249224
      val p10 = ~1.382142733160748    val p11 = 10.296258113743303   val p12 = ~8.914115380582556
      val p20 = 0.3333333333333333    val p21 = ~2.6666666666666665  val p22 = 3.3333333333333335

      val newtonTol = Real.max (10.0 * I.eps / rtol, Real.min (0.03, Math.pow (rtol, 0.5)))

      fun evalCollocPoly (q1, q2, q3, s) =
        RealVector.tabulate (n, fn i =>
          s * (RealVector.sub (q1, i) + s * (RealVector.sub (q2, i) + s * RealVector.sub (q3, i))))

      fun loop (t, y, fCur, h, prevQOpt : (real * RealVector.vector * RealVector.vector * RealVector.vector) option,
                jacOpt : jac_cache option, facOpt : (real * real_factor * complex_factor) option,
                accSteps, rejSteps, rhsC, jacC, luC, linC, bytesUsed,
                tsR, ysR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishSolution (RadauIIA5, Completed, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if accSteps + rejSteps >= maxSteps then
            finishSolution (RadauIIA5, StepLimitReached, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.RadauIIA5: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishSolution (RadauIIA5, StepUnderflow, t0, tsR, ysR, segsR, evsR, accSteps, rejSteps, rhsC, jacC, luC, linC)
              else
                let
                  val invH = 1.0 / hStep
                  val gmresTol = Real.min (1.0e~2 * newtonTol, 1.0e~9)
                  val isStateMass =
                    case mass of MassStateDense _ => true | MassStateSparse _ => true | _ => false

                  fun getFactors (forceJac, jO, fO, rc, jc, lc) =
                    let
                      val needJac = forceJac orelse isStateMass orelse (case jO of NONE => true | SOME _ => false)
                      val (jCache, rc1, jc1) =
                        if needJac then
                          let val (jNew, evs) = computeJac (n, jacSpec, coloringOpt, rhs, t, y, fCur)
                          in (jNew, rc + evs, jc + 1) end
                        else
                          (valOf jO, rc, jc)
                      val needLu =
                        needJac orelse (case fO of
                          NONE => true
                        | SOME (hOld, _, _) => Real.abs (hStep / hOld - 1.0) > 0.15)
                      val (rf, cf, lc1) =
                        if needLu then
                          (factorRealPencil (n, muReal * invH, me, jCache, t, y),
                           factorComplexPencil (n, muAlpha * invH, muBeta * invH, me, jCache, t, y),
                           lc + 2)
                        else
                          let val (_, rF, cF) = valOf fO in (rF, cF, lc) end
                    in
                      (SOME jCache, SOME (hStep, rf, cf), rf, cf, rc1, jc1, lc1)
                    end

                  (* Initial stage guess from previous collocation polynomial or zero *)
                  val (z1Init, z2Init, z3Init) =
                    case prevQOpt of
                      NONE => (I.vecZero n, I.vecZero n, I.vecZero n)
                    | SOME (hPrev, q1, q2, q3) =>
                        let val r = hStep / hPrev
                        in
                          (evalCollocPoly (q1, q2, q3, 1.0 + c1 * r),
                           evalCollocPoly (q1, q2, q3, 1.0 + c2 * r),
                           evalCollocPoly (q1, q2, q3, 1.0 + r))
                        end
                  (* Subtract z3_prev (= q1 + q2 + q3) because previous poly was relative to y_{n-1}! *)
                  val (z1_0, z2_0, z3_0) =
                    case prevQOpt of
                      NONE => (z1Init, z2Init, z3Init)
                    | SOME (_, q1, q2, q3) =>
                        let val zEndPrev = evalCollocPoly (q1, q2, q3, 1.0)
                        in (I.vecSub (z1Init, zEndPrev), I.vecSub (z2Init, zEndPrev), I.vecSub (z3Init, zEndPrev)) end

                  fun toW (z1, z2, z3) =
                    (RealVector.tabulate (n, fn i => ti00 * RealVector.sub (z1, i) + ti01 * RealVector.sub (z2, i) + ti02 * RealVector.sub (z3, i)),
                     RealVector.tabulate (n, fn i => ti10 * RealVector.sub (z1, i) + ti11 * RealVector.sub (z2, i) + ti12 * RealVector.sub (z3, i)),
                     RealVector.tabulate (n, fn i => ti20 * RealVector.sub (z1, i) + ti21 * RealVector.sub (z2, i) + ti22 * RealVector.sub (z3, i)))

                  fun toZ (w1, w2, w3) =
                    (RealVector.tabulate (n, fn i => t00 * RealVector.sub (w1, i) + t01 * RealVector.sub (w2, i) + t02 * RealVector.sub (w3, i)),
                     RealVector.tabulate (n, fn i => t10 * RealVector.sub (w1, i) + t11 * RealVector.sub (w2, i) + t12 * RealVector.sub (w3, i)),
                     RealVector.tabulate (n, fn i => t20 * RealVector.sub (w1, i) + t21 * RealVector.sub (w2, i) + t22 * RealVector.sub (w3, i)))

                  fun runNewton (jO, fO, rc, jc, lc, sc) =
                    let
                      val (jO1, fO1, rf0, cf0, rc1, jc1, lc1) = getFactors (false, jO, fO, rc, jc, lc)
                      val (w1_0, w2_0, w3_0) = toW (z1_0, z2_0, z3_0)

                      fun iterN (it, z1, z2, z3, w1, w2, w3, prevNorm, rfC, cfC, jOC, fOC, fresh, rcC, jcC, lcC, scC) =
                        let
                          val y1 = I.vecAdd (y, z1)
                          val y2 = I.vecAdd (y, z2)
                          val y3 = I.vecAdd (y, z3)
                          val f1 = rhs (t + c1 * hStep, y1)
                          val f2 = rhs (t + c2 * hStep, y2)
                          val f3 = rhs (t + hStep, y3)
                          val rcN = rcC + 3
                          val (r1, r2, r3) =
                            if not isStateMass then
                              let
                                val (ft1, ft2, ft3) = toW (f1, f2, f3)
                                val mw1 = applyMass (me, n, t, y, w1)
                                val mw2 = applyMass (me, n, t, y, w2)
                                val mw3 = applyMass (me, n, t, y, w3)
                              in
                                (RealVector.tabulate (n, fn i =>
                                   RealVector.sub (ft1, i) - (muReal * invH) * RealVector.sub (mw1, i)),
                                 RealVector.tabulate (n, fn i =>
                                   RealVector.sub (ft2, i) - invH * (muAlpha * RealVector.sub (mw2, i) - muBeta * RealVector.sub (mw3, i))),
                                 RealVector.tabulate (n, fn i =>
                                   RealVector.sub (ft3, i) - invH * (muBeta * RealVector.sub (mw2, i) + muAlpha * RealVector.sub (mw3, i))))
                              end
                            else
                              let
                                (* Exact stage residual f_i - (1/h) M(t_i, y_i) (A^{-1} Z)_i *)
                                val az1 = RealVector.tabulate (n, fn i =>
                                  3.224744871391587 * RealVector.sub (z1, i)
                                  + 1.1678400846904058 * RealVector.sub (z2, i)
                                  - 0.253197264742181 * RealVector.sub (z3, i))
                                val az2 = RealVector.tabulate (n, fn i =>
                                  ~3.567840084690405 * RealVector.sub (z1, i)
                                  + 0.7752551286084116 * RealVector.sub (z2, i)
                                  + 1.0531972647421808 * RealVector.sub (z3, i))
                                val az3 = RealVector.tabulate (n, fn i =>
                                  5.531972647421805 * RealVector.sub (z1, i)
                                  - 7.531972647421808 * RealVector.sub (z2, i)
                                  + 5.0 * RealVector.sub (z3, i))
                                val rs1 = I.vecSub (f1, I.vecScale (invH, applyMass (me, n, t + c1 * hStep, y1, az1)))
                                val rs2 = I.vecSub (f2, I.vecScale (invH, applyMass (me, n, t + c2 * hStep, y2, az2)))
                                val rs3 = I.vecSub (f3, I.vecScale (invH, applyMass (me, n, t + hStep, y3, az3)))
                              in
                                toW (rs1, rs2, rs3)
                              end
                          val dw1 = solveRealPencil (n, rfC, r1, gmresTol)
                          val (dw2, dw3) = solveComplexPencil (n, cfC, r2, r3, gmresTol)
                          val scN = scC + 2
                          val (dz1, dz2, dz3) = toZ (dw1, dw2, dw3)
                          val z1' = I.vecAdd (z1, dz1)
                          val z2' = I.vecAdd (z2, dz2)
                          val z3' = I.vecAdd (z3, dz3)
                          val w1' = I.vecAdd (w1, dw1)
                          val w2' = I.vecAdd (w2, dw2)
                          val w3' = I.vecAdd (w3, dw3)
                          val d1 = I.wrmsNorm (dz1, y, y3, rtol, atol, atolVec)
                          val d2 = I.wrmsNorm (dz2, y, y3, rtol, atol, atolVec)
                          val d3 = I.wrmsNorm (dz3, y, y3, rtol, atol, atolVec)
                          val dNorm = Math.sqrt ((d1 * d1 + d2 * d2 + d3 * d3) / 3.0)
                        in
                          if not (Real.isFinite dNorm) then
                            if not fresh then
                              let val (jO2, fO2, rf2, cf2, rc2, jc2, lc2) = getFactors (true, jOC, fOC, rcN, jcC, lcC)
                              in iterN (0, z1_0, z2_0, z3_0, w1_0, w2_0, w3_0, 0.0, rf2, cf2, jO2, fO2, true, rc2, jc2, lc2, scN) end
                            else
                              (false, z1', z2', z3', rfC, jOC, fOC, rcN, jcC, lcC, scN, 1.0)
                          else
                            let
                              val rate = if it > 0 andalso prevNorm > 0.0 then dNorm / prevNorm else 0.0
                              val conv =
                                dNorm <= newtonTol
                                orelse (it > 0 andalso rate < 1.0 andalso (rate / (1.0 - rate)) * dNorm <= newtonTol)
                            in
                              if conv then
                                (true, z1', z2', z3', rfC, jOC, fOC, rcN, jcC, lcC, scN, rate)
                              else if it + 1 >= maxNewton orelse (it > 0 andalso rate >= 0.9) then
                                if not fresh then
                                  let val (jO2, fO2, rf2, cf2, rc2, jc2, lc2) = getFactors (true, jOC, fOC, rcN, jcC, lcC)
                                  in iterN (0, z1_0, z2_0, z3_0, w1_0, w2_0, w3_0, 0.0, rf2, cf2, jO2, fO2, true, rc2, jc2, lc2, scN) end
                                else
                                  (false, z1', z2', z3', rfC, jOC, fOC, rcN, jcC, lcC, scN, rate)
                              else
                                iterN (it + 1, z1', z2', z3', w1', w2', w3', dNorm, rfC, cfC, jOC, fOC, fresh, rcN, jcC, lcC, scN)
                            end
                        end
                    in
                      iterN (0, z1_0, z2_0, z3_0, w1_0, w2_0, w3_0, 0.0, rf0, cf0, jO1, fO1, false, rc1, jc1, lc1, sc)
                    end
                    handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                      (false, z1_0, z2_0, z3_0,
                       RfMatrixFree {t = t, y = y, c = 1.0, jvp = fn _ => y, precond = NONE, me = MIdent},
                       NONE, NONE, rc, jc, lc, sc, 1.0)

                  val (convOk, z1, z2, z3, rfUsed, jacO', facO', rhsC', jacC', luC', linC', convRate) =
                    runNewton (jacOpt, facOpt, rhsC, jacC, luC, linC)
                in
                  if not convOk then
                    let val hNext = 0.5 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishSolution (RadauIIA5, ConvergenceFailed, t0, tsR, ysR, segsR, evsR,
                          accSteps, rejSteps + 1, rhsC', jacC', luC', linC')
                      else
                        loop (t, y, fCur, hNext, prevQOpt, NONE, NONE,
                              accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, segsR, evsR)
                    end
                  else
                    let
                      val yNew = I.vecAdd (y, z3)
                      val tNew = t + hStep
                      (* Hairer-Wanner embedded error estimate using existing real LU factor *)
                      val ez = RealVector.tabulate (n, fn i =>
                        e1 * RealVector.sub (z1, i) + e2 * RealVector.sub (z2, i) + e3 * RealVector.sub (z3, i))
                      val mez = applyMass (me, n, t, y, ez)
                      val errRhs = I.vecAxpy (invH, mez, fCur)
                      val errV = solveRealPencil (n, rfUsed, errRhs, gmresTol)
                      val linC2 = linC' + 1
                      val err = I.wrmsNorm (errV, y, yNew, rtol, atol, atolVec)
                    in
                      if not (Real.isFinite err) orelse not (Real.isFinite (I.vecNormInf yNew)) then
                        loop (t, y, fCur, 0.25 * hStep, prevQOpt, NONE, NONE,
                              accSteps, rejSteps + 1, rhsC', jacC', luC', linC2,
                              bytesUsed, tsR, ysR, segsR, evsR)
                      else if err <= 1.0 then
                        let
                          val fNew = rhs (tNew, yNew)
                          val rhsC2 = rhsC' + 1
                          (* Collocation cubic dense-output coefficients Q1, Q2, Q3 *)
                          val q1 = RealVector.tabulate (n, fn i =>
                            p00 * RealVector.sub (z1, i) + p10 * RealVector.sub (z2, i) + p20 * RealVector.sub (z3, i))
                          val q2 = RealVector.tabulate (n, fn i =>
                            p01 * RealVector.sub (z1, i) + p11 * RealVector.sub (z2, i) + p21 * RealVector.sub (z3, i))
                          val q3 = RealVector.tabulate (n, fn i =>
                            p02 * RealVector.sub (z1, i) + p12 * RealVector.sub (z2, i) + p22 * RealVector.sub (z3, i))
                          val seg = SegPoly {t0 = t, h = hStep, y0 = y, coeffs = Vector.fromList [q1, q2, q3]}
                          val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                          val evsR' = List.revAppend (hits, evsR)
                          val fac =
                            if err <= 1.0e~16 then 5.0
                            else Real.min (5.0, Real.max (0.2, 0.9 * Math.pow (err, ~0.25)))
                          (* Reuse Jacobian if Newton converged quickly *)
                          val jacNext = if convRate > 0.005 then NONE else jacO'
                          val facNext =
                            if isSome jacNext andalso fac >= 1.0 andalso fac <= 1.2 then facO'
                            else NONE
                          val hNext =
                            if isSome facNext then hStep
                            else dir * Real.min (maxStep, Real.abs hStep * fac)
                        in
                          case termOpt of
                            SOME (hit, nm) =>
                              finishSolution (RadauIIA5, TerminatedByEvent nm, t0,
                                #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                                accSteps + 1, rejSteps, rhsC2, jacC', luC', linC2)
                          | NONE =>
                              loop (tNew, yNew, fNew, hNext, SOME (hStep, q1, q2, q3), jacNext, facNext,
                                    accSteps + 1, rejSteps, rhsC2, jacC', luC', linC2,
                                    IntInf.+ (bytesUsed, stepBytes),
                                    tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
                        end
                      else
                        let
                          val fac = Real.max (0.2, Real.min (0.7, 0.9 * Math.pow (err, ~0.25)))
                        in
                          loop (t, y, fCur, hStep * fac, prevQOpt, jacO', NONE,
                                accSteps, rejSteps + 1, rhsC', jacC', luC', linC2,
                                bytesUsed, tsR, ysR, segsR, evsR)
                        end
                    end
                end
            end
        end
    in
      loop (t0, y0, f0, hInit, NONE, NONE, NONE, 0, 0, initRhs, 0, 0, 0, IntInf.fromInt 0, [t0], [y0], [], [])
    end

  (* ========================================================================
     5. Symplectic Integrators: StormerVerlet, Yoshida4, ImplicitMidpoint
     ======================================================================== *)

  val yoshidaW1 : real = 1.3512071919596578
  val yoshidaW0 : real = ~1.7024143839193153

  fun verletSubstep (m : int,
                     dq : RealVector.vector -> RealVector.vector,
                     dp : RealVector.vector -> RealVector.vector,
                     h : real, q : RealVector.vector, p : RealVector.vector)
      : RealVector.vector * RealVector.vector * int =
    let
      val f0 = dp q
      val pHalf = I.vecAxpy (0.5 * h, f0, p)
      val vHalf = dq pHalf
      val qNew = I.vecAxpy (h, vHalf, q)
      val f1 = dp qNew
      val pNew = I.vecAxpy (0.5 * h, f1, pHalf)
    in
      (qNew, pNew, 3)
    end

  fun solveHamiltonian {dq, dp, t0, t1, q0, p0, step, method, limits} : solution =
    let
      val lim = I.resolveLimits limits
      val () = I.checkFiniteReal ("Ivp.solveHamiltonian t0", t0)
      val () = I.checkFiniteReal ("Ivp.solveHamiltonian t1", t1)
      val () = I.checkFiniteReal ("Ivp.solveHamiltonian step", step)
      val () = I.checkFiniteVec ("Ivp.solveHamiltonian q0", q0)
      val () = I.checkFiniteVec ("Ivp.solveHamiltonian p0", p0)
      val m = RealVector.length q0
      val () = I.checkDim ("Ivp.solveHamiltonian p0", m, RealVector.length p0)
      val () = I.checkStateDim (lim, "Ivp.solveHamiltonian", 2 * m)
      val () =
        if step <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solveHamiltonian: step must be positive")
        else ()
      val () =
        case method of
          StormerVerlet => ()
        | Yoshida4 => ()
        | _ => DiffEqError.fail (DiffEqError.InvalidConfig,
                 "Ivp.solveHamiltonian: method must be StormerVerlet or Yoshida4")

      fun pack (q, p) =
        RealVector.tabulate (2 * m, fn i =>
          if i < m then RealVector.sub (q, i) else RealVector.sub (p, i - m))

      val span = Real.abs (t1 - t0)
      val dir = if t1 >= t0 then 1.0 else ~1.0
      val nSteps = if Real.== (span, 0.0) then 0 else Int.max (1, Real.ceil (span / step))
      val () =
        if nSteps > #maxSteps lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.solveHamiltonian: required steps exceed maxSteps")
        else ()
      val () = I.checkBytes (lim, "Ivp.solveHamiltonian", IntInf.fromInt ((nSteps + 1) * (32 * (2 * m) + 64)))

      val y0 = pack (q0, p0)
      val f0 = pack (dq p0, dp q0)

      fun loop (k, t, q, p, yPrev, fPrev, rhsC, tsR, ysR, segsR) =
        if k >= nSteps then
          finishSolution (method, Completed, t0, tsR, ysR, segsR, [], k, 0, rhsC, 0, 0, 0)
        else
          let
            val hStep = if k = nSteps - 1 then t1 - t else dir * step
            val (qNew, pNew, evs) =
              case method of
                StormerVerlet => verletSubstep (m, dq, dp, hStep, q, p)
              | _ =>
                  let
                    val (q1, p1, e1) = verletSubstep (m, dq, dp, yoshidaW1 * hStep, q, p)
                    val (q2, p2, e2) = verletSubstep (m, dq, dp, yoshidaW0 * hStep, q1, p1)
                    val (q3, p3, e3) = verletSubstep (m, dq, dp, yoshidaW1 * hStep, q2, p2)
                  in
                    (q3, p3, e1 + e2 + e3)
                  end
            val tNew = t + hStep
            val yNew = pack (qNew, pNew)
            val fNew = pack (dq pNew, dp qNew)
            val () = I.checkFiniteVec ("Ivp.solveHamiltonian state", yNew)
            val seg = SegHermite {t0 = t, h = hStep, y0 = yPrev, f0 = fPrev, y1 = yNew, f1 = fNew}
          in
            loop (k + 1, tNew, qNew, pNew, yNew, fNew, rhsC + evs + 2,
                  tNew :: tsR, yNew :: ysR, seg :: segsR)
          end
    in
      loop (0, t0, q0, p0, y0, f0, 2, [t0], [y0], [])
    end

  fun solveSymplecticCanonical (opts : options, lim : DiffEqLimits.t,
                                rhs : real * RealVector.vector -> RealVector.vector,
                                t0 : real, t1 : real, y0 : RealVector.vector,
                                events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val () =
        if n mod 2 <> 0 then
          DiffEqError.fail (DiffEqError.InvalidInput,
            "Ivp." ^ methodName (#method opts) ^ ": canonical state dimension must be even (2*m for (q, p))")
        else ()
      val m = n div 2
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val span = Real.abs (t1 - t0)
      val step =
        case #initialStep opts of
          SOME h => Real.abs h
        | NONE =>
            case #maxStep opts of
              SOME h => Real.abs h
            | NONE => if Real.== (span, 0.0) then 1.0 else span / 1000.0
      val nSteps = if Real.== (span, 0.0) then 0 else Int.max (1, Real.ceil (span / step))
      val () =
        if nSteps > #maxSteps lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp symplectic: required steps exceed maxSteps")
        else ()
      val () = I.checkBytes (lim, "Ivp symplectic", IntInf.fromInt ((nSteps + 1) * (32 * n + 64)))

      fun split y =
        (RealVector.tabulate (m, fn i => RealVector.sub (y, i)),
         RealVector.tabulate (m, fn i => RealVector.sub (y, m + i)))
      fun pack (q, p) =
        RealVector.tabulate (n, fn i => if i < m then RealVector.sub (q, i) else RealVector.sub (p, i - m))

      fun dqAt t p =
        let val fv = rhs (t, pack (I.vecZero m, p))
        in RealVector.tabulate (m, fn i => RealVector.sub (fv, i)) end
      fun dpAt t q =
        let val fv = rhs (t, pack (q, I.vecZero m))
        in RealVector.tabulate (m, fn i => RealVector.sub (fv, m + i)) end

      val (q0, p0) = split y0
      val f0 = rhs (t0, y0)
      val () = I.checkFiniteVec ("Ivp symplectic rhs(t0, y0)", f0)

      fun loop (k, t, q, p, yPrev, fPrev, rhsC, tsR, ysR, segsR, evsR) =
        if k >= nSteps then
          finishSolution (#method opts, Completed, t0, tsR, ysR, segsR, evsR, k, 0, rhsC, 0, 0, 0)
        else
          let
            val hStep = if k = nSteps - 1 then t1 - t else dir * step
            val tMid = t + 0.5 * hStep
            val (qNew, pNew, evs) =
              case #method opts of
                StormerVerlet => verletSubstep (m, dqAt tMid, dpAt tMid, hStep, q, p)
              | _ =>
                  let
                    val (q1, p1, e1) = verletSubstep (m, dqAt tMid, dpAt tMid, yoshidaW1 * hStep, q, p)
                    val (q2, p2, e2) = verletSubstep (m, dqAt tMid, dpAt tMid, yoshidaW0 * hStep, q1, p1)
                    val (q3, p3, e3) = verletSubstep (m, dqAt tMid, dpAt tMid, yoshidaW1 * hStep, q2, p2)
                  in
                    (q3, p3, e1 + e2 + e3)
                  end
            val tNew = t + hStep
            val yNew = pack (qNew, pNew)
            val fNew = rhs (tNew, yNew)
            val seg = SegHermite {t0 = t, h = hStep, y0 = yPrev, f0 = fPrev, y1 = yNew, f1 = fNew}
            val (hits, termOpt) = detectStepEvents (events, forward, t, yPrev, tNew, yNew, seg)
            val evsR' = List.revAppend (hits, evsR)
          in
            case termOpt of
              SOME (hit, nm) =>
                finishSolution (#method opts, TerminatedByEvent nm, t0,
                  #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR', k + 1, 0, rhsC + evs + 1, 0, 0, 0)
            | NONE =>
                loop (k + 1, tNew, qNew, pNew, yNew, fNew, rhsC + evs + 1,
                      tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
          end
    in
      loop (0, t0, q0, p0, y0, f0, 1, [t0], [y0], [], [])
    end

  fun solveImplicitMidpoint (opts : options, lim : DiffEqLimits.t,
                             rhs : real * RealVector.vector -> RealVector.vector,
                             jacSpec : jacobian, mass : mass_matrix,
                             t0 : real, t1 : real, y0 : RealVector.vector,
                             events : event_spec list) : solution =
    let
      val n = RealVector.length y0
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val span = Real.abs (t1 - t0)
      val step =
        case #initialStep opts of
          SOME h => Real.abs h
        | NONE =>
            case #maxStep opts of
              SOME h => Real.abs h
            | NONE => if Real.== (span, 0.0) then 1.0 else span / 500.0
      val nSteps = if Real.== (span, 0.0) then 0 else Int.max (1, Real.ceil (span / step))
      val () =
        if nSteps > #maxSteps lim then
          DiffEqError.fail (DiffEqError.LimitExceeded, "Ivp.ImplicitMidpoint: required steps exceed maxSteps")
        else ()
      val () = I.checkBytes (lim, "Ivp.ImplicitMidpoint", IntInf.fromInt ((nSteps + 1) * (32 * n + 64)))
      val coloringOpt =
        case jacSpec of FiniteDiffSparse pat => SOME (I.buildSparseColoring pat) | _ => NONE
      val me = prepareMass (n, mass, false)
      val f0 = rhs (t0, y0)
      val () = I.checkFiniteVec ("Ivp.ImplicitMidpoint rhs(t0, y0)", f0)
      val yp0 = (solveMass (me, n, t0, y0, f0)) handle DiffEqError.Error _ => f0
      val maxNewton = Int.min (20, #maxNewtonIter lim)
      val nTol = Real.min (1.0e~11, 0.01 * #rtol opts)

      fun loop (k, t, y, yp, rhsC, jacC, luC, linC, tsR, ysR, segsR, evsR) =
        if k >= nSteps then
          finishSolution (ImplicitMidpoint, Completed, t0, tsR, ysR, segsR, evsR, k, 0, rhsC, jacC, luC, linC)
        else
          let
            val hStep = if k = nSteps - 1 then t1 - t else dir * step
            val tMid = t + 0.5 * hStep
            val cMid = 2.0 / hStep
            (* Solve M*(yNew - y)/h - f(tMid, 0.5*(y + yNew)) = 0
               Let yMid = 0.5*(y + yNew), so (yNew - y)/h = (2/h)*(yMid - y):
               G(yMid) = (2/h) * M * (yMid - y) - f(tMid, yMid) = 0 *)
            val yMid0 = I.vecAxpy (0.5 * hStep, yp, y)
            val fMid0 = rhs (tMid, yMid0)
            val (jCache, jEvals) = computeJac (n, jacSpec, coloringOpt, rhs, tMid, yMid0, fMid0)
            val rf = factorRealPencil (n, cMid, me, jCache, tMid, yMid0)

            fun iterM (it, yMid, fMid, rc, sc) =
              let
                val lhs = applyMass (me, n, tMid, yMid, I.vecScale (cMid, I.vecSub (yMid, y)))
                val res = I.vecSub (lhs, fMid)
                val dy = solveRealPencil (n, rf, I.vecScale (~1.0, res), 1.0e~12)
                val yMid' = I.vecAdd (yMid, dy)
                val dn = I.wrmsNorm (dy, y, yMid', #rtol opts, #atol opts, #atolVec opts)
              in
                if not (Real.isFinite dn) then (false, yMid', rc, sc + 1)
                else if dn <= nTol orelse I.vecNormInf dy <= 1.0e~13 * (1.0 + I.vecNormInf yMid') then
                  (true, yMid', rc, sc + 1)
                else if it + 1 >= maxNewton then
                  (dn <= 1.0e~6, yMid', rc, sc + 1)
                else
                  iterM (it + 1, yMid', rhs (tMid, yMid'), rc + 1, sc + 1)
              end

            val (convOk, yMidSol, rc1, sc1) = iterM (0, yMid0, fMid0, rhsC + 1 + jEvals, linC)
          in
            if not convOk then
              finishSolution (ImplicitMidpoint, ConvergenceFailed, t0, tsR, ysR, segsR, evsR,
                k, 1, rc1, jacC + 1, luC + 1, sc1)
            else
              let
                val tNew = t + hStep
                val yNew = RealVector.tabulate (n, fn i => 2.0 * RealVector.sub (yMidSol, i) - RealVector.sub (y, i))
                val fNew = rhs (tNew, yNew)
                val ypNew = (solveMass (me, n, tNew, yNew, fNew)) handle DiffEqError.Error _ => fNew
                val seg = SegHermite {t0 = t, h = hStep, y0 = y, f0 = yp, y1 = yNew, f1 = ypNew}
                val (hits, termOpt) = detectStepEvents (events, forward, t, y, tNew, yNew, seg)
                val evsR' = List.revAppend (hits, evsR)
              in
                case termOpt of
                  SOME (hit, nm) =>
                    finishSolution (ImplicitMidpoint, TerminatedByEvent nm, t0,
                      #t hit :: tsR, #y hit :: ysR, seg :: segsR, evsR',
                      k + 1, 0, rc1 + 1, jacC + 1, luC + 1, sc1)
                | NONE =>
                    loop (k + 1, tNew, yNew, ypNew, rc1 + 1, jacC + 1, luC + 1, sc1,
                          tNew :: tsR, yNew :: ysR, seg :: segsR, evsR')
              end
          end
    in
      loop (0, t0, y0, yp0, 1, 0, 0, 0, [t0], [y0], [], [])
    end

  (* ========================================================================
     Public Entry Point `solve`
     ======================================================================== *)

  fun solve (opts : options) {rhs, t0, t1, y0, jacobian, mass, events} : solution =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = I.checkFiniteReal ("Ivp.solve t0", t0)
      val () = I.checkFiniteReal ("Ivp.solve t1", t1)
      val () = I.checkFiniteVec ("Ivp.solve y0", y0)
      val n = RealVector.length y0
      val () = I.checkStateDim (lim, "Ivp.solve", n)
      val () = I.checkTolerances ("Ivp.solve", #rtol opts, #atol opts, #atolVec opts, n)
      val () =
        if not (Real.isFinite (#minStep opts)) orelse #minStep opts < 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solve: minStep must be non-negative and finite")
        else ()
      val () =
        case #maxStep opts of
          NONE => ()
        | SOME ms =>
            if not (Real.isFinite ms) orelse ms <= 0.0 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solve: maxStep must be positive and finite")
            else ()
      val () =
        case #initialStep opts of
          NONE => ()
        | SOME h0 =>
            if not (Real.isFinite h0) orelse h0 <= 0.0 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solve: initialStep must be positive and finite")
            else ()
      val () =
        case jacobian of
          FiniteDiffBanded {ml, mu} =>
            if ml < 0 orelse mu < 0 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solve: bandwidths ml and mu must be non-negative")
            else ()
        | AnalyticBanded {ml, mu, ...} =>
            if ml < 0 orelse mu < 0 then
              DiffEqError.fail (DiffEqError.InvalidConfig, "Ivp.solve: bandwidths ml and mu must be non-negative")
            else ()
        | FiniteDiffSparse pat =>
            if SparseMat.shape pat <> (n, n) then
              DiffEqError.fail (DiffEqError.DimensionMismatch, "Ivp.solve: sparsity pattern shape mismatch")
            else ()
        | _ => ()

      (* Validate rhs length once *)
      fun checkedRhs (t, y) =
        let
          val fy = rhs (t, y)
          val () = I.checkDim ("Ivp.solve rhs", n, RealVector.length fy)
        in
          fy
        end
    in
      if Real.== (t0, t1) then
        finishSolution (#method opts, Completed, t0, [t0], [y0], [], [], 0, 0, 0, 0, 0, 0)
      else
        case #method opts of
          RK23 =>
            let
              val me = prepareMass (n, mass, true)
              val fEff = case me of MIdent => checkedRhs | _ => (fn (t, y) => solveMass (me, n, t, y, checkedRhs (t, y)))
            in
              solveRK23 (opts, lim, fEff, t0, t1, y0, events)
            end
        | RK45 =>
            let
              val me = prepareMass (n, mass, true)
              val fEff = case me of MIdent => checkedRhs | _ => (fn (t, y) => solveMass (me, n, t, y, checkedRhs (t, y)))
            in
              solveRK45 (opts, lim, fEff, t0, t1, y0, events)
            end
        | DOP853 =>
            let
              val me = prepareMass (n, mass, true)
              val fEff = case me of MIdent => checkedRhs | _ => (fn (t, y) => solveMass (me, n, t, y, checkedRhs (t, y)))
            in
              solveDOP853 (opts, lim, fEff, t0, t1, y0, events)
            end
        | Adams =>
            let
              val me = prepareMass (n, mass, true)
              val fEff = case me of MIdent => checkedRhs | _ => (fn (t, y) => solveMass (me, n, t, y, checkedRhs (t, y)))
            in
              solveAdams (opts, lim, fEff, t0, t1, y0, events)
            end
        | Bdf =>
            solveBdf (opts, lim, checkedRhs, jacobian, mass, t0, t1, y0, events)
        | RadauIIA5 =>
            solveRadauIIA5 (opts, lim, checkedRhs, jacobian, mass, t0, t1, y0, events)
        | StormerVerlet =>
            solveSymplecticCanonical (opts, lim, checkedRhs, t0, t1, y0, events)
        | Yoshida4 =>
            solveSymplecticCanonical (opts, lim, checkedRhs, t0, t1, y0, events)
        | ImplicitMidpoint =>
            solveImplicitMidpoint (opts, lim, checkedRhs, jacobian, mass, t0, t1, y0, events)
    end
end
