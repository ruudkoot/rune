(* Differential-algebraic equation (DAE) solvers: Petzold DASSL / SUNDIALS IDA
   variable-order (1-5) BDF, Brown-Hindmarsh-Petzold consistent initial-
   condition Newton projection, and Hairer-Wanner RadauIIA5 for index-1/2/3
   implicit and singular mass-matrix DAEs.

   Implements: DAE *)
structure Dae :> DAE =
struct
  structure I = DiffEqInternal

  datatype method =
      BdfDassl
    | RadauIIA5

  datatype var_kind =
      Differential
    | Algebraic
    | Index2
    | Index3

  datatype jacobian =
      DaeFiniteDiffDense
    | DaeFiniteDiffBanded of {ml : int, mu : int}
    | DaeFiniteDiffSparse of SparseMat.bool_t
    | DaeAnalyticDense of real * RealVector.vector * RealVector.vector * real -> Tensor.f64
    | DaeAnalyticSparse of real * RealVector.vector * RealVector.vector * real -> SparseMat.f64

  type ic_result = {
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    residualNorm : real,
    iterations : int,
    converged : bool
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
    excludeAlgebraic : bool,
    computeConsistentIC : bool,
    limits : DiffEqLimits.t option
  }

  type solution = {
    status : Ivp.status,
    method : method,
    t0 : real,
    tEnd : real,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    yps : RealVector.vector vector,
    eval : real -> RealVector.vector,
    evalDeriv : real -> RealVector.vector,
    events : Ivp.event_hit vector,
    stats : Ivp.stats
  }

  val defaultOptions : options = {
    method = BdfDassl,
    rtol = 1.0e~6,
    atol = 1.0e~9,
    atolVec = NONE,
    initialStep = NONE,
    minStep = 1.0e~14,
    maxStep = NONE,
    maxOrder = NONE,
    excludeAlgebraic = true,
    computeConsistentIC = true,
    limits = NONE
  }

  fun methodName m =
    case m of
      BdfDassl => "BdfDassl"
    | RadauIIA5 => "RadauIIA5"

  fun isDiff Differential = true
    | isDiff _ = false

  fun indexScale (hAbs : real, vk : var_kind) : real =
    case vk of
      Differential => 1.0
    | Algebraic => 1.0
    | Index2 => hAbs
    | Index3 => hAbs * hAbs

  (* ---- Dense output & event helpers ---- *)

  type hermite_seg = {
    t0 : real, h : real,
    y0 : RealVector.vector, yp0 : RealVector.vector,
    y1 : RealVector.vector, yp1 : RealVector.vector
  }

  fun buildEvaluators (ts : RealVector.vector, ys : RealVector.vector vector,
                       yps : RealVector.vector vector, segs : hermite_seg vector)
      : (real -> RealVector.vector) * (real -> RealVector.vector) =
    if Vector.length segs = 0 then
      let
        val y0 = Vector.sub (ys, 0)
        val yp0 = Vector.sub (yps, 0)
      in
        (fn t => (I.checkFiniteReal ("Dae.eval", t); y0),
         fn t => (I.checkFiniteReal ("Dae.evalDeriv", t); yp0))
      end
    else
      let
        fun evalY t =
          let
            val () = I.checkFiniteReal ("Dae.eval", t)
            val idx = Int.max (0, Int.min (Vector.length segs - 1, I.findSegment (ts, t)))
            val {t0, h, y0, yp0, y1, yp1} = Vector.sub (segs, idx)
          in
            I.evalCubicHermite (t0, h, y0, yp0, y1, yp1, t)
          end
        fun evalYp t =
          let
            val () = I.checkFiniteReal ("Dae.evalDeriv", t)
            val idx = Int.max (0, Int.min (Vector.length segs - 1, I.findSegment (ts, t)))
            val {t0, h, y0, yp0, y1, yp1} = Vector.sub (segs, idx)
          in
            I.evalCubicHermiteDeriv (t0, h, y0, yp0, y1, yp1, t)
          end
      in
        (evalY, evalYp)
      end

  fun dirMatches (dir : Ivp.event_direction, g0 : real, g1 : real) : bool =
    case dir of
      Ivp.Rising => g0 < 0.0 andalso g1 >= 0.0
    | Ivp.Falling => g0 > 0.0 andalso g1 <= 0.0
    | Ivp.Both => (g0 < 0.0 andalso g1 >= 0.0) orelse (g0 > 0.0 andalso g1 <= 0.0)

  fun detectEvents (events : Ivp.event_spec list, forward : bool,
                    seg : hermite_seg) : Ivp.event_hit list * (Ivp.event_hit * string) option =
    if List.null events then ([], NONE)
    else
      let
        val {t0 = ta, h, y0 = ya, yp0 = ypa, y1 = yb, yp1 = ypb} = seg
        val tb = ta + h
        fun evalSeg t = I.evalCubicHermite (ta, h, ya, ypa, yb, ypb, t)
        fun scan ([], _, acc) = acc
          | scan (ev :: rest, idx, acc) =
              let
                val g0 = #g ev (ta, ya)
                val g1 = #g ev (tb, yb)
              in
                if dirMatches (#direction ev, g0, g1) then
                  let
                    val tHit = I.brentEventRoot (fn t => #g ev (t, evalSeg t), ta, tb, g0, g1)
                    val hit : Ivp.event_hit = {name = #name ev, index = idx, t = tHit, y = evalSeg tHit}
                  in
                    scan (rest, idx + 1, (hit, #terminal ev) :: acc)
                  end
                else
                  scan (rest, idx + 1, acc)
              end
        val raw = scan (events, 0, [])
        fun earlier ((a : Ivp.event_hit, _), (b : Ivp.event_hit, _)) =
          if forward then #t a <= #t b else #t a >= #t b
        fun insert (x, []) = [x]
          | insert (x, y :: ys) = if earlier (x, y) then x :: y :: ys else y :: insert (x, ys)
        val sorted = List.foldl insert [] raw
        fun takeTerm ([], acc) = (List.rev acc, NONE)
          | takeTerm ((hit, isT) :: rest, acc) =
              if isT then (List.rev (hit :: acc), SOME (hit, #name hit))
              else takeTerm (rest, hit :: acc)
      in
        takeTerm (sorted, [])
      end

  fun finishDae (meth : method, st : Ivp.status, t0 : real,
                 tsR : real list, ysR : RealVector.vector list, ypsR : RealVector.vector list,
                 segsR : hermite_seg list, evsR : Ivp.event_hit list,
                 accSteps, rejSteps, rhsC, jacC, luC, linC) : solution =
    let
      val ts = RealVector.fromList (List.rev tsR)
      val ys = Vector.fromList (List.rev ysR)
      val yps = Vector.fromList (List.rev ypsR)
      val segs = Vector.fromList (List.rev segsR)
      val evs = Vector.fromList (List.rev evsR)
      val (evY, evYp) = buildEvaluators (ts, ys, yps, segs)
    in
      {
        status = st,
        method = meth,
        t0 = t0,
        tEnd = RealVector.sub (ts, RealVector.length ts - 1),
        ts = ts,
        ys = ys,
        yps = yps,
        eval = evY,
        evalDeriv = evYp,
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

  (* ---- Variable-step Newton interpolation & divided differences ---- *)

  fun dividedDiffs (n : int, m : int, histT : real vector, histY : RealVector.vector vector)
      : RealVector.vector vector =
    let
      val tbl = Array.tabulate (m, fn i => Vector.sub (histY, i))
      val out = Array.array (m, Vector.sub (histY, 0))
      fun level j =
        if j >= m then ()
        else
          let
            fun col i =
              if i >= m - j then ()
              else
                let
                  val invDt = 1.0 / (Vector.sub (histT, i) - Vector.sub (histT, i + j))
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

  fun evalInterpAndDeriv (n : int, m : int, histT : real vector, histY : RealVector.vector vector,
                          tEval : real) : RealVector.vector * RealVector.vector =
    if m <= 1 then (Vector.sub (histY, 0), I.vecZero n)
    else
      let
        val phis = dividedDiffs (n, m, histT, histY)
        val pArr = RealArray.array (n, 0.0)
        val dpArr = RealArray.array (n, 0.0)
        fun fill i =
          if i >= n then ()
          else
            let
              fun horner (j, pv, dpv) =
                if j < 0 then (pv, dpv)
                else
                  let
                    val dt = tEval - Vector.sub (histT, j)
                    val phiJ = RealVector.sub (Vector.sub (phis, j), i)
                  in
                    horner (j - 1, phiJ + dt * pv, pv + dt * dpv)
                  end
              val (pv, dpv) = horner (m - 2, RealVector.sub (Vector.sub (phis, m - 1), i), 0.0)
            in
              RealArray.update (pArr, i, pv);
              RealArray.update (dpArr, i, dpv);
              fill (i + 1)
            end
        val () = fill 0
      in
        (RealArray.vector pArr, RealArray.vector dpArr)
      end

  (* ---- Brown-Hindmarsh-Petzold Consistent IC Solver ---- *)

  fun solveConsistentIC {residual, t0, y0, yp0, varKinds, jacobian, tol, limits} : ic_result =
    let
      val lim = I.resolveLimits limits
      val () = I.checkFiniteReal ("Dae.solveConsistentIC t0", t0)
      val () = I.checkFiniteVec ("Dae.solveConsistentIC y0", y0)
      val () = I.checkFiniteVec ("Dae.solveConsistentIC yp0", yp0)
      val n = RealVector.length y0
      val () = I.checkStateDim (lim, "Dae.solveConsistentIC", n)
      val () = I.checkDim ("Dae.solveConsistentIC yp0", n, RealVector.length yp0)
      val () = I.checkDim ("Dae.solveConsistentIC varKinds", n, Vector.length varKinds)
      val () =
        if not (Real.isFinite tol) orelse tol <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Dae.solveConsistentIC: tol must be positive and finite")
        else ()

      val coloringOpt =
        case jacobian of
          DaeFiniteDiffSparse pat => SOME (I.buildSparseColoring pat)
        | _ => NONE

      fun unpackU (u : RealVector.vector) : RealVector.vector * RealVector.vector =
        (RealVector.tabulate (n, fn i =>
           if isDiff (Vector.sub (varKinds, i)) then RealVector.sub (y0, i) else RealVector.sub (u, i)),
         RealVector.tabulate (n, fn i =>
           if isDiff (Vector.sub (varKinds, i)) then RealVector.sub (u, i) else RealVector.sub (yp0, i)))

      val uInit = RealVector.tabulate (n, fn i =>
        if isDiff (Vector.sub (varKinds, i)) then RealVector.sub (yp0, i) else RealVector.sub (y0, i))

      fun evalG u =
        let
          val (yy, yyp) = unpackU u
          val r = residual (t0, yy, yyp)
          val () = I.checkDim ("Dae.solveConsistentIC residual", n, RealVector.length r)
          val () = I.checkFiniteVec ("Dae.solveConsistentIC residual", r)
        in
          r
        end

      fun solveStep (u, gVal) : RealVector.vector =
        let
          val (yy, yyp) = unpackU u
          val negG = I.vecScale (~1.0, gVal)
        in
          case jacobian of
            DaeFiniteDiffDense =>
              let val (jMat, _) = I.fdDenseJacobian (evalG, u, gVal)
              in I.denseLuSolve (I.denseLuFactor (n, jMat), negG) end
          | DaeFiniteDiffBanded {ml, mu} =>
              let val (ab, _) = I.fdBandedJacobian (evalG, u, gVal, ml, mu)
              in I.bandLuSolve (I.bandLuFactor (n, ml, mu, ab), negG) end
          | DaeFiniteDiffSparse _ =>
              let val (sm, _) = I.fdSparseJacobian (valOf coloringOpt, evalG, u, gVal)
              in I.sparseLuSolveF64 (I.sparseLuFactorF64 sm, negG) end
          | DaeAnalyticDense jf =>
              let
                val j0 = I.tensorToFlatMat ("Dae IC jac(0)", jf (t0, yy, yyp, 0.0), n, n)
                val j1 = I.tensorToFlatMat ("Dae IC jac(1)", jf (t0, yy, yyp, 1.0), n, n)
                val gMat = RealVector.tabulate (n * n, fn idx =>
                  let val c = idx mod n
                  in
                    if isDiff (Vector.sub (varKinds, c)) then
                      RealVector.sub (j1, idx) - RealVector.sub (j0, idx)
                    else
                      RealVector.sub (j0, idx)
                  end)
              in
                I.denseLuSolve (I.denseLuFactor (n, gMat), negG)
              end
          | DaeAnalyticSparse jf =>
              let
                val j0 = SparseMat.toCsr (jf (t0, yy, yyp, 0.0))
                val j1 = SparseMat.toCsr (jf (t0, yy, yyp, 1.0))
                val jYp = SparseMat.subMat (j1, j0)
                val diffMask = Tensor.tabulate TensorDtype.f64 ([n], fn [c] =>
                  if isDiff (Vector.sub (varKinds, c)) then 1.0 else 0.0 | _ => 0.0)
                val algMask = Tensor.tabulate TensorDtype.f64 ([n], fn [c] =>
                  if isDiff (Vector.sub (varKinds, c)) then 0.0 else 1.0 | _ => 0.0)
                val gSm = SparseMat.add (SparseMat.scaleCols (jYp, diffMask), SparseMat.scaleCols (j0, algMask))
              in
                I.sparseLuSolveF64 (I.sparseLuFactorF64 gSm, negG)
              end
        end

      val maxIt = #maxNewtonIter lim
      fun loop (it, u, gVal) =
        let
          val gInf = I.vecNormInf gVal
          val g2 = I.vecNorm2 gVal
        in
          if gInf <= tol then
            let val (yy, yyp) = unpackU u
            in {y0 = yy, yp0 = yyp, residualNorm = gInf, iterations = it, converged = true} end
          else if it >= maxIt then
            let val (yy, yyp) = unpackU u
            in {y0 = yy, yp0 = yyp, residualNorm = gInf, iterations = it, converged = false} end
          else
            let
              val du = solveStep (u, gVal)
              val duInf = I.vecNormInf du
              (* Armijo backtracking line search on ||G||_2 *)
              fun lineSearch (lam, tries) =
                let
                  val uTry = I.vecAxpy (lam, du, u)
                  val gTry = evalG uTry
                  val gTry2 = I.vecNorm2 gTry
                in
                  if gTry2 <= (1.0 - 1.0e~4 * lam) * g2 orelse tries >= 12 then (uTry, gTry)
                  else lineSearch (0.5 * lam, tries + 1)
                end
              val (uNext, gNext) = lineSearch (1.0, 0)
            in
              if I.vecNormInf gNext <= tol orelse duInf <= 1.0e~14 * (1.0 + I.vecNormInf uNext) then
                let val (yy, yyp) = unpackU uNext
                    val rInf = I.vecNormInf gNext
                in {y0 = yy, yp0 = yyp, residualNorm = rInf, iterations = it + 1, converged = rInf <= Real.max (tol, 1.0e~9)} end
              else
                loop (it + 1, uNext, gNext)
            end
        end
    in
      loop (0, uInit, evalG uInit)
    end

  (* ---- Implicit DAE Pencil Factorization for `G = dF/dy + cj * dF/dy'` ---- *)

  datatype dae_factor =
      DfDense of I.dense_lu
    | DfBanded of I.band_lu
    | DfSparse of real SparseLu.factor

  fun factorDaePencil (n : int, jacSpec : jacobian, coloringOpt : I.sparse_coloring option,
                       resOfY : RealVector.vector -> RealVector.vector,
                       t : real, y : RealVector.vector, yp : RealVector.vector,
                       cj : real, r0 : RealVector.vector) : dae_factor * int =
    case jacSpec of
      DaeFiniteDiffDense =>
        let val (jMat, evs) = I.fdDenseJacobian (resOfY, y, r0)
        in (DfDense (I.denseLuFactor (n, jMat)), evs) end
    | DaeFiniteDiffBanded {ml, mu} =>
        let val (ab, evs) = I.fdBandedJacobian (resOfY, y, r0, ml, mu)
        in (DfBanded (I.bandLuFactor (n, ml, mu, ab)), evs) end
    | DaeFiniteDiffSparse _ =>
        let val (sm, evs) = I.fdSparseJacobian (valOf coloringOpt, resOfY, y, r0)
        in (DfSparse (I.sparseLuFactorF64 sm), evs) end
    | DaeAnalyticDense jf =>
        let val flat = I.tensorToFlatMat ("Dae AnalyticDense", jf (t, y, yp, cj), n, n)
        in (DfDense (I.denseLuFactor (n, flat)), 0) end
    | DaeAnalyticSparse jf =>
        let
          val sm = jf (t, y, yp, cj)
          val () =
            if SparseMat.shape sm <> (n, n) then
              DiffEqError.fail (DiffEqError.DimensionMismatch, "Dae AnalyticSparse: shape mismatch")
            else ()
        in
          (DfSparse (I.sparseLuFactorF64 (SparseMat.toCsr sm)), 0)
        end

  fun solveDaePencil (df : dae_factor, b : RealVector.vector) : RealVector.vector =
    case df of
      DfDense lu => I.denseLuSolve (lu, b)
    | DfBanded blu => I.bandLuSolve (blu, b)
    | DfSparse slu => I.sparseLuSolveF64 (slu, b)

  (* ---- 1. Petzold DASSL / SUNDIALS IDA Variable-Order (1-5) BDF ---- *)

  fun solveBdfDassl (opts : options, lim : DiffEqLimits.t,
                     residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
                     t0 : real, t1 : real,
                     yInit : RealVector.vector, ypInit : RealVector.vector,
                     varKinds : var_kind vector, jacSpec : jacobian,
                     events : Ivp.event_spec list) : solution =
    let
      val n = RealVector.length yInit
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
              DiffEqError.fail (DiffEqError.InvalidConfig, "Dae.BdfDassl: maxOrder must be in 1..5")
            else mo
      val maxSteps = #maxSteps lim
      val maxNewton = Int.min (12, #maxNewtonIter lim)
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (32 * n + 64)

      val includeMask = Vector.tabulate (n, fn i =>
        if #excludeAlgebraic opts then isDiff (Vector.sub (varKinds, i)) else true)
      val hasAnyIncluded = Vector.exists (fn b => b) includeMask
      val errMask = if hasAnyIncluded then includeMask else Vector.tabulate (n, fn _ => true)

      val coloringOpt =
        case jacSpec of
          DaeFiniteDiffSparse pat => SOME (I.buildSparseColoring pat)
        | _ => NONE

      (* Consistent initial condition projection if enabled *)
      val r0Raw = residual (t0, yInit, ypInit)
      val () = I.checkFiniteVec ("Dae residual(t0, y0, yp0)", r0Raw)
      val (y0, yp0) =
        if #computeConsistentIC opts andalso I.vecNormInf r0Raw > 1.0e~11 * (1.0 + I.vecNormInf yInit + I.vecNormInf ypInit) then
          let
            val ic = solveConsistentIC {
              residual = residual, t0 = t0, y0 = yInit, yp0 = ypInit,
              varKinds = varKinds, jacobian = jacSpec,
              tol = Real.min (1.0e~11, 0.01 * atol + 1.0e~12),
              limits = SOME lim
            }
          in
            if #converged ic orelse #residualNorm ic <= 1.0e~6 * (1.0 + I.vecNormInf (#y0 ic)) then
              (#y0 ic, #yp0 ic)
            else
              DiffEqError.fail (DiffEqError.InconsistentInitial,
                "Dae.solve: consistent IC projection failed with residual " ^ Real.toString (#residualNorm ic))
          end
        else
          (yInit, ypInit)

      val hInit =
        case #initialStep opts of
          SOME h0 => dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep))
        | NONE =>
            let
              val ypNorm = I.wrmsNormMasked (yp0, y0, y0, rtol, atol, atolVec, errMask)
              val h0 = if ypNorm <= 1.0e~12 then 1.0e~5 else Real.min (0.01 / ypNorm, 1.0e~3)
              val h0 = Real.min (Real.min (h0, Real.abs (t1 - t0)), maxStep)
              val h0 = Real.max (h0, Real.min (1.0e~7, Real.abs (t1 - t0)))
            in
              dir * h0
            end

      fun takeList (xs, m) =
        if m <= 0 then []
        else case xs of [] => [] | x :: r => x :: takeList (r, m - 1)

      fun loop (t, y, yp, histT : real list, histY : RealVector.vector list,
                ord : int, h : real, hold : int,
                facOpt : (real * dae_factor) option,
                accSteps, rejSteps, rhsC, jacC, luC, linC, bytesUsed,
                tsR, ysR, ypsR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishDae (BdfDassl, Ivp.Completed, t0, tsR, ysR, ypsR, segsR, evsR,
                       accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if accSteps + rejSteps >= maxSteps then
            finishDae (BdfDassl, Ivp.StepLimitReached, t0, tsR, ysR, ypsR, segsR, evsR,
                       accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Dae.BdfDassl: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishDae (BdfDassl, Ivp.StepUnderflow, t0, tsR, ysR, ypsR, segsR, evsR,
                           accSteps, rejSteps, rhsC, jacC, luC, linC)
              else
                let
                  val tNew = t + hStep
                  val histLen = List.length histT
                  val k = Int.min (ord, histLen)
                  val htK = Vector.fromList (takeList (histT, k))
                  val hyK = Vector.fromList (takeList (histY, k))
                  val (qVal, qDeriv) = evalInterpAndDeriv (n, k, htK, hyK, tNew)
                  val cj =
                    let
                      fun sum (j, acc) =
                        if j >= k then acc
                        else sum (j + 1, acc + 1.0 / (tNew - Vector.sub (htK, j)))
                    in
                      sum (0, 0.0)
                    end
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

                  fun ypOfY yCur =
                    RealVector.tabulate (n, fn i =>
                      RealVector.sub (qDeriv, i) + cj * (RealVector.sub (yCur, i) - RealVector.sub (qVal, i)))

                  fun resOfY yCur = residual (tNew, yCur, ypOfY yCur)

                  fun getFactor (forceNew, fO, yAt, rAt, rc, jc, lc) =
                    let
                      val needNew =
                        forceNew orelse (case fO of
                          NONE => true
                        | SOME (cjOld, _) => Real.abs (cj / cjOld - 1.0) > 0.25)
                    in
                      if needNew then
                        let
                          val (df, evs) = factorDaePencil (n, jacSpec, coloringOpt, resOfY, tNew, yAt, ypOfY yAt, cj, rAt)
                        in
                          (SOME (cj, df), df, rc + evs, jc + 1, lc + 1)
                        end
                      else
                        (fO, #2 (valOf fO), rc, jc, lc)
                    end

                  fun runNewton (fO, rc, jc, lc, sc) =
                    let
                      val r0 = resOfY yPred
                      val (fO1, df0, rc1, jc1, lc1) = getFactor (false, fO, yPred, r0, rc + 1, jc, lc)
                      fun iterN (it, yCur, rCur, prevNorm, dfCur, fOC, fresh, rcC, jcC, lcC, scC) =
                        let
                          val dy = solveDaePencil (dfCur, I.vecScale (~1.0, rCur))
                          val sc1 = scC + 1
                          val yNext = I.vecAdd (yCur, dy)
                          val dyNorm = I.wrmsNorm (dy, y, yNext, rtol, atol, atolVec)
                        in
                          if not (Real.isFinite dyNorm) orelse not (Real.isFinite (I.vecNormInf yNext)) then
                            if not fresh then
                              let val (fO2, df2, rc2, jc2, lc2) = getFactor (true, fOC, yPred, r0, rcC, jcC, lcC)
                              in iterN (0, yPred, r0, 0.0, df2, fO2, true, rc2, jc2, lc2, sc1) end
                            else
                              (false, yCur, ypOfY yCur, fOC, rcC, jcC, lcC, sc1)
                          else
                            let
                              val rate = if it > 0 andalso prevNorm > 0.0 then dyNorm / prevNorm else 0.0
                              val conv =
                                dyNorm <= newtonTol
                                orelse (it > 0 andalso rate < 1.0 andalso (rate / (1.0 - rate)) * dyNorm <= newtonTol)
                              val rNext = resOfY yNext
                              val rc2 = rcC + 1
                            in
                              if conv then
                                (true, yNext, ypOfY yNext, fOC, rc2, jcC, lcC, sc1)
                              else if it + 1 >= maxNewton orelse (it > 0 andalso rate >= 0.9) then
                                if not fresh then
                                  let val (fO2, df2, rc3, jc2, lc2) = getFactor (true, fOC, yPred, r0, rc2, jcC, lcC)
                                  in iterN (0, yPred, r0, 0.0, df2, fO2, true, rc3, jc2, lc2, sc1) end
                                else
                                  (false, yNext, ypOfY yNext, fOC, rc2, jcC, lcC, sc1)
                              else
                                iterN (it + 1, yNext, rNext, dyNorm, dfCur, fOC, fresh, rc2, jcC, lcC, sc1)
                            end
                        end
                    in
                      iterN (0, yPred, r0, 0.0, df0, fO1, false, rc1, jc1, lc1, sc)
                    end
                    handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                      (false, yPred, yp, NONE, rc, jc, lc, sc)

                  val (convOk, yNew, ypNew, facO', rhsC', jacC', luC', linC') =
                    runNewton (facOpt, rhsC, jacC, luC, linC)
                in
                  if not convOk then
                    let
                      val hNext = 0.25 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishDae (BdfDassl, Ivp.ConvergenceFailed, t0, tsR, ysR, ypsR, segsR, evsR,
                                   accSteps, rejSteps + 1, rhsC', jacC', luC', linC')
                      else
                        loop (t, y, yp, histT, histY, Int.max (1, ord - 1), hNext, 0, NONE,
                              accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                    end
                  else
                    let
                      val lteScale = if hasFullPred then 1.0 / (cj * dtSpanPred) else 0.5
                      val errV = I.vecScale (lteScale, I.vecSub (yNew, yPred))
                      val err = I.wrmsNormMasked (errV, y, yNew, rtol, atol, atolVec, errMask)
                    in
                      if not (Real.isFinite err) then
                        loop (t, y, yp, histT, histY, Int.max (1, ord - 1), 0.25 * hStep, 0, NONE,
                              accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                      else if err <= 1.0 then
                        let
                          val seg : hermite_seg = {t0 = t, h = hStep, y0 = y, yp0 = yp, y1 = yNew, yp1 = ypNew}
                          val (hits, termOpt) = detectEvents (events, forward, seg)
                          val evsR' = List.revAppend (hits, evsR)
                          val histT' = takeList (tNew :: histT, maxOrd + 3)
                          val histY' = takeList (yNew :: histY, maxOrd + 3)
                          val facCur =
                            if err <= 1.0e~14 then 4.0
                            else Real.min (4.0, Real.max (0.2, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (k + 1))))
                          val (ordNext, facBest, holdNext) =
                            if hold >= k + 1 then
                              let
                                val htAll = Vector.fromList histT'
                                val hyAll = Vector.fromList histY'
                                val dds = dividedDiffs (n, Int.min (Vector.length htAll, k + 3), htAll, hyAll)
                                val facDown =
                                  if k > 1 andalso Vector.length dds > k then
                                    let
                                      val eD = I.wrmsNormMasked (
                                        I.vecScale (Math.pow (Real.abs hStep, Real.fromInt k) / Real.fromInt k, Vector.sub (dds, k)),
                                        y, yNew, rtol, atol, atolVec, errMask)
                                    in
                                      if eD <= 1.0e~14 then 4.0
                                      else Real.min (4.0, 0.9 * Math.pow (eD, ~1.0 / Real.fromInt k))
                                    end
                                  else 0.0
                                val facUp =
                                  if k < maxOrd andalso Vector.length dds > k + 2 then
                                    let
                                      val eU = I.wrmsNormMasked (
                                        I.vecScale (Math.pow (Real.abs hStep, Real.fromInt (k + 2)) / Real.fromInt (k + 2), Vector.sub (dds, k + 2)),
                                        y, yNew, rtol, atol, atolVec, errMask)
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
                              let val ypHit = I.evalCubicHermiteDeriv (t, hStep, y, yp, yNew, ypNew, #t hit)
                              in
                                finishDae (BdfDassl, Ivp.TerminatedByEvent nm, t0,
                                  #t hit :: tsR, #y hit :: ysR, ypHit :: ypsR, seg :: segsR, evsR',
                                  accSteps + 1, rejSteps, rhsC', jacC', luC', linC')
                              end
                          | NONE =>
                              loop (tNew, yNew, ypNew, histT', histY', ordNext, hNext, holdNext, facO',
                                    accSteps + 1, rejSteps, rhsC', jacC', luC', linC',
                                    IntInf.+ (bytesUsed, stepBytes),
                                    tNew :: tsR, yNew :: ysR, ypNew :: ypsR, seg :: segsR, evsR')
                        end
                      else
                        let
                          val fac = Real.max (0.2, Real.min (0.7, 0.9 * Math.pow (err, ~1.0 / Real.fromInt (k + 1))))
                        in
                          loop (t, y, yp, histT, histY, k, hStep * fac, 0, facO',
                                accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                                bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                        end
                    end
                end
            end
        end
    in
      loop (t0, y0, yp0, [t0], [y0], 1, hInit, 0, NONE,
            0, 0, 1, 0, 0, 0, IntInf.fromInt 0, [t0], [y0], [yp0], [], [])
    end

  (* ---- 2. Hairer-Wanner RadauIIA5 DAE Mode (Index 1, 2, and 3) ---- *)

  fun solveRadauDaeCore (opts : options, lim : DiffEqLimits.t,
                         n : int,
                         (* Stage residual -F(t, y, y'), plus pencil builder for M and J *)
                         evalNegF : real * RealVector.vector * RealVector.vector -> RealVector.vector,
                         evalMJ : real * RealVector.vector * RealVector.vector -> RealVector.vector * RealVector.vector * int,
                         t0 : real, t1 : real,
                         y0 : RealVector.vector, yp0 : RealVector.vector,
                         varKinds : var_kind vector,
                         events : Ivp.event_spec list) : solution =
    let
      val forward = t1 >= t0
      val dir = if forward then 1.0 else ~1.0
      val maxStep = case #maxStep opts of SOME m => m | NONE => Real.abs (t1 - t0)
      val minStep = #minStep opts
      val rtol = #rtol opts
      val atol = #atol opts
      val atolVec = #atolVec opts
      val maxSteps = #maxSteps lim
      val maxNewton = Int.min (12, #maxNewtonIter lim)
      val maxBytes = #maxBytes lim
      val stepBytes = IntInf.fromInt (40 * n + 64)

      val () = I.checkBytes (lim, "Dae.RadauIIA5 dense work",
                 IntInf.* (IntInf.fromInt 24, IntInf.* (IntInf.fromInt n, IntInf.fromInt n)))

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

      fun wrmsIndexScaled (v : RealVector.vector, yA : RealVector.vector, yB : RealVector.vector, hAbs : real) : real =
        let
          fun lp (i, acc) =
            if i >= n then Math.sqrt (acc / Real.fromInt n)
            else
              let
                val ai = case atolVec of SOME av => RealVector.sub (av, i) | NONE => atol
                val yr = Real.max (Real.abs (RealVector.sub (yA, i)), Real.abs (RealVector.sub (yB, i)))
                val sc = Real.max (1.0e~300, ai + rtol * yr)
                val idxFac = indexScale (hAbs, Vector.sub (varKinds, i))
                val r = (RealVector.sub (v, i) * idxFac) / sc
              in
                lp (i + 1, acc + r * r)
              end
        in
          lp (0, 0.0)
        end

      fun toW (z1, z2, z3) =
        (RealVector.tabulate (n, fn i => ti00 * RealVector.sub (z1, i) + ti01 * RealVector.sub (z2, i) + ti02 * RealVector.sub (z3, i)),
         RealVector.tabulate (n, fn i => ti10 * RealVector.sub (z1, i) + ti11 * RealVector.sub (z2, i) + ti12 * RealVector.sub (z3, i)),
         RealVector.tabulate (n, fn i => ti20 * RealVector.sub (z1, i) + ti21 * RealVector.sub (z2, i) + ti22 * RealVector.sub (z3, i)))

      fun toZ (w1, w2, w3) =
        (RealVector.tabulate (n, fn i => t00 * RealVector.sub (w1, i) + t01 * RealVector.sub (w2, i) + t02 * RealVector.sub (w3, i)),
         RealVector.tabulate (n, fn i => t10 * RealVector.sub (w1, i) + t11 * RealVector.sub (w2, i) + t12 * RealVector.sub (w3, i)),
         RealVector.tabulate (n, fn i => t20 * RealVector.sub (w1, i) + t21 * RealVector.sub (w2, i) + t22 * RealVector.sub (w3, i)))

      fun evalCollocPoly (q1, q2, q3, s) =
        RealVector.tabulate (n, fn i =>
          s * (RealVector.sub (q1, i) + s * (RealVector.sub (q2, i) + s * RealVector.sub (q3, i))))

      val hInit =
        case #initialStep opts of
          SOME h0 => dir * Real.min (Real.abs h0, Real.min (Real.abs (t1 - t0), maxStep))
        | NONE => dir * Real.min (1.0e~4, Real.min (Real.abs (t1 - t0), maxStep))

      fun loop (t, y, yp, h, prevQOpt : (real * RealVector.vector * RealVector.vector * RealVector.vector) option,
                mjOpt : (RealVector.vector * RealVector.vector) option,
                facOpt : (real * I.dense_lu * I.complex_lu) option,
                accSteps, rejSteps, rhsC, jacC, luC, linC, bytesUsed,
                tsR, ysR, ypsR, segsR, evsR) =
        let
          val rem = t1 - t
        in
          if Real.abs rem <= 1.0e~15 * Real.max (1.0, Real.max (Real.abs t0, Real.abs t1)) then
            finishDae (RadauIIA5, Ivp.Completed, t0, tsR, ysR, ypsR, segsR, evsR,
                       accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if accSteps + rejSteps >= maxSteps then
            finishDae (RadauIIA5, Ivp.StepLimitReached, t0, tsR, ysR, ypsR, segsR, evsR,
                       accSteps, rejSteps, rhsC, jacC, luC, linC)
          else if IntInf.> (bytesUsed, maxBytes) then
            DiffEqError.fail (DiffEqError.LimitExceeded, "Dae.RadauIIA5: trajectory exceeded maxBytes")
          else
            let
              val hStep =
                if Real.abs h > Real.abs rem then rem
                else if Real.abs h > maxStep then dir * maxStep
                else h
            in
              if Real.abs hStep < minStep andalso Real.abs rem > minStep then
                finishDae (RadauIIA5, Ivp.StepUnderflow, t0, tsR, ysR, ypsR, segsR, evsR,
                           accSteps, rejSteps, rhsC, jacC, luC, linC)
              else
                let
                  val invH = 1.0 / hStep
                  val hAbs = Real.abs hStep

                  fun getFactors (forceMJ, mjO, fO, rc, jc, lc) =
                    let
                      val needMJ = forceMJ orelse (case mjO of NONE => true | SOME _ => false)
                      val ((mMat, jMat), rc1, jc1) =
                        if needMJ then
                          let val (mm, jj, evs) = evalMJ (t, y, yp)
                          in ((mm, jj), rc + evs, jc + 1) end
                        else
                          (valOf mjO, rc, jc)
                      val needLu =
                        needMJ orelse (case fO of
                          NONE => true
                        | SOME (hOld, _, _) => Real.abs (hStep / hOld - 1.0) > 0.15)
                      val (rf, cf, lc1) =
                        if needLu then
                          let
                            val wReal = RealVector.tabulate (n * n, fn idx =>
                              (muReal * invH) * RealVector.sub (mMat, idx) - RealVector.sub (jMat, idx))
                            val wRe = RealVector.tabulate (n * n, fn idx =>
                              (muAlpha * invH) * RealVector.sub (mMat, idx) - RealVector.sub (jMat, idx))
                            val wIm = RealVector.tabulate (n * n, fn idx =>
                              (muBeta * invH) * RealVector.sub (mMat, idx))
                          in
                            (I.denseLuFactor (n, wReal), I.complexLuFactor (n, wRe, wIm), lc + 2)
                          end
                        else
                          let val (_, rF, cF) = valOf fO in (rF, cF, lc) end
                    in
                      (SOME (mMat, jMat), SOME (hStep, rf, cf), mMat, rf, cf, rc1, jc1, lc1)
                    end

                  val (z1_0, z2_0, z3_0) =
                    case prevQOpt of
                      NONE => (I.vecZero n, I.vecZero n, I.vecZero n)
                    | SOME (hPrev, q1, q2, q3) =>
                        let
                          val r = hStep / hPrev
                          val zEndPrev = evalCollocPoly (q1, q2, q3, 1.0)
                        in
                          (I.vecSub (evalCollocPoly (q1, q2, q3, 1.0 + c1 * r), zEndPrev),
                           I.vecSub (evalCollocPoly (q1, q2, q3, 1.0 + c2 * r), zEndPrev),
                           I.vecSub (evalCollocPoly (q1, q2, q3, 1.0 + r), zEndPrev))
                        end

                  fun stageDerivs (z1, z2, z3) =
                    (RealVector.tabulate (n, fn i => invH * (
                       3.224744871391587 * RealVector.sub (z1, i)
                       + 1.1678400846904058 * RealVector.sub (z2, i)
                       - 0.253197264742181 * RealVector.sub (z3, i))),
                     RealVector.tabulate (n, fn i => invH * (
                       ~3.567840084690405 * RealVector.sub (z1, i)
                       + 0.7752551286084116 * RealVector.sub (z2, i)
                       + 1.0531972647421808 * RealVector.sub (z3, i))),
                     RealVector.tabulate (n, fn i => invH * (
                       5.531972647421805 * RealVector.sub (z1, i)
                       - 7.531972647421808 * RealVector.sub (z2, i)
                       + 5.0 * RealVector.sub (z3, i))))

                  fun runNewton (mjO, fO, rc, jc, lc, sc) =
                    let
                      val (mjO1, fO1, mMat0, rf0, cf0, rc1, jc1, lc1) = getFactors (false, mjO, fO, rc, jc, lc)

                      fun iterN (it, z1, z2, z3, prevNorm, mMatC, rfC, cfC, mjOC, fOC, fresh, rcC, jcC, lcC, scC) =
                        let
                          val (yp1, yp2, yp3) = stageDerivs (z1, z2, z3)
                          val rs1 = evalNegF (t + c1 * hStep, I.vecAdd (y, z1), yp1)
                          val rs2 = evalNegF (t + c2 * hStep, I.vecAdd (y, z2), yp2)
                          val rs3 = evalNegF (t + hStep, I.vecAdd (y, z3), yp3)
                          val rcN = rcC + 3
                          val (r1, r2, r3) = toW (rs1, rs2, rs3)
                          val dw1 = I.denseLuSolve (rfC, r1)
                          val (dw2, dw3) = I.complexLuSolve (cfC, r2, r3)
                          val scN = scC + 2
                          val (dz1, dz2, dz3) = toZ (dw1, dw2, dw3)
                          val z1' = I.vecAdd (z1, dz1)
                          val z2' = I.vecAdd (z2, dz2)
                          val z3' = I.vecAdd (z3, dz3)
                          val yEnd = I.vecAdd (y, z3')
                          val d1 = wrmsIndexScaled (dz1, y, yEnd, hAbs)
                          val d2 = wrmsIndexScaled (dz2, y, yEnd, hAbs)
                          val d3 = wrmsIndexScaled (dz3, y, yEnd, hAbs)
                          val dNorm = Math.sqrt ((d1 * d1 + d2 * d2 + d3 * d3) / 3.0)
                        in
                          if not (Real.isFinite dNorm) then
                            if not fresh then
                              let val (mjO2, fO2, mMat2, rf2, cf2, rc2, jc2, lc2) = getFactors (true, mjOC, fOC, rcN, jcC, lcC)
                              in iterN (0, z1_0, z2_0, z3_0, 0.0, mMat2, rf2, cf2, mjO2, fO2, true, rc2, jc2, lc2, scN) end
                            else
                              (false, z1', z2', z3', mMatC, rfC, mjOC, fOC, rcN, jcC, lcC, scN, 1.0)
                          else
                            let
                              val rate = if it > 0 andalso prevNorm > 0.0 then dNorm / prevNorm else 0.0
                              val conv =
                                dNorm <= newtonTol
                                orelse (it > 0 andalso rate < 1.0 andalso (rate / (1.0 - rate)) * dNorm <= newtonTol)
                            in
                              if conv then
                                (true, z1', z2', z3', mMatC, rfC, mjOC, fOC, rcN, jcC, lcC, scN, rate)
                              else if it + 1 >= maxNewton orelse (it > 0 andalso rate >= 0.9) then
                                if not fresh then
                                  let val (mjO2, fO2, mMat2, rf2, cf2, rc2, jc2, lc2) = getFactors (true, mjOC, fOC, rcN, jcC, lcC)
                                  in iterN (0, z1_0, z2_0, z3_0, 0.0, mMat2, rf2, cf2, mjO2, fO2, true, rc2, jc2, lc2, scN) end
                                else
                                  (false, z1', z2', z3', mMatC, rfC, mjOC, fOC, rcN, jcC, lcC, scN, rate)
                              else
                                iterN (it + 1, z1', z2', z3', dNorm, mMatC, rfC, cfC, mjOC, fOC, fresh, rcN, jcC, lcC, scN)
                            end
                        end
                    in
                      iterN (0, z1_0, z2_0, z3_0, 0.0, mMat0, rf0, cf0, mjO1, fO1, false, rc1, jc1, lc1, sc)
                    end
                    handle DiffEqError.Error {code = DiffEqError.SingularJacobian, ...} =>
                      (false, z1_0, z2_0, z3_0, I.vecZero (n * n),
                       I.denseLuFactor (1, RealVector.fromList [1.0]),
                       NONE, NONE, rc, jc, lc, sc, 1.0)

                  val (convOk, z1, z2, z3, mMatUsed, rfUsed, mjO', facO', rhsC', jacC', luC', linC', convRate) =
                    runNewton (mjOpt, facOpt, rhsC, jacC, luC, linC)
                in
                  if not convOk then
                    let val hNext = 0.5 * hStep
                    in
                      if Real.abs hNext < minStep then
                        finishDae (RadauIIA5, Ivp.ConvergenceFailed, t0, tsR, ysR, ypsR, segsR, evsR,
                                   accSteps, rejSteps + 1, rhsC', jacC', luC', linC')
                      else
                        loop (t, y, yp, hNext, prevQOpt, NONE, NONE,
                              accSteps, rejSteps + 1, rhsC', jacC', luC', linC',
                              bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                    end
                  else
                    let
                      val yNew = I.vecAdd (y, z3)
                      val tNew = t + hStep
                      val (_, _, ypNew) = stageDerivs (z1, z2, z3)
                      val ez = RealVector.tabulate (n, fn i =>
                        e1 * RealVector.sub (z1, i) + e2 * RealVector.sub (z2, i) + e3 * RealVector.sub (z3, i))
                      val mez = I.denseMatVec (mMatUsed, n, ez)
                      val f0AtY = evalNegF (t, y, I.vecZero n)
                      val errRhs = I.vecAxpy (invH, mez, f0AtY)
                      val errV0 = I.denseLuSolve (rfUsed, errRhs)
                      val err0 = wrmsIndexScaled (errV0, y, yNew, hAbs)
                      (* Hairer-Wanner RADAU5 stabilized error estimate on first/rejected step *)
                      val (err, rhsC2, linC2) =
                        if err0 > 1.0 andalso (accSteps = 0 orelse rejSteps > 0) then
                          let
                            val fStab = evalNegF (t, I.vecAdd (y, errV0), I.vecZero n)
                            val errV1 = I.denseLuSolve (rfUsed, I.vecAxpy (invH, mez, fStab))
                          in
                            (wrmsIndexScaled (errV1, y, yNew, hAbs), rhsC' + 2, linC' + 2)
                          end
                        else
                          (err0, rhsC' + 1, linC' + 1)
                    in
                      if not (Real.isFinite err) orelse not (Real.isFinite (I.vecNormInf yNew)) then
                        loop (t, y, yp, 0.25 * hStep, prevQOpt, NONE, NONE,
                              accSteps, rejSteps + 1, rhsC2, jacC', luC', linC2,
                              bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                      else if err <= 1.0 then
                        let
                          val q1 = RealVector.tabulate (n, fn i =>
                            p00 * RealVector.sub (z1, i) + p10 * RealVector.sub (z2, i) + p20 * RealVector.sub (z3, i))
                          val q2 = RealVector.tabulate (n, fn i =>
                            p01 * RealVector.sub (z1, i) + p11 * RealVector.sub (z2, i) + p21 * RealVector.sub (z3, i))
                          val q3 = RealVector.tabulate (n, fn i =>
                            p02 * RealVector.sub (z1, i) + p12 * RealVector.sub (z2, i) + p22 * RealVector.sub (z3, i))
                          val seg : hermite_seg = {t0 = t, h = hStep, y0 = y, yp0 = yp, y1 = yNew, yp1 = ypNew}
                          val (hits, termOpt) = detectEvents (events, forward, seg)
                          val evsR' = List.revAppend (hits, evsR)
                          val fac =
                            if err <= 1.0e~16 then 5.0
                            else Real.min (5.0, Real.max (0.2, 0.9 * Math.pow (err, ~0.25)))
                          val mjNext = if convRate > 0.005 then NONE else mjO'
                          val facNext =
                            if isSome mjNext andalso fac >= 1.0 andalso fac <= 1.2 then facO'
                            else NONE
                          val hNext =
                            if isSome facNext then hStep
                            else dir * Real.min (maxStep, hAbs * fac)
                        in
                          case termOpt of
                            SOME (hit, nm) =>
                              let val ypHit = I.evalCubicHermiteDeriv (t, hStep, y, yp, yNew, ypNew, #t hit)
                              in
                                finishDae (RadauIIA5, Ivp.TerminatedByEvent nm, t0,
                                  #t hit :: tsR, #y hit :: ysR, ypHit :: ypsR, seg :: segsR, evsR',
                                  accSteps + 1, rejSteps, rhsC2, jacC', luC', linC2)
                              end
                          | NONE =>
                              loop (tNew, yNew, ypNew, hNext, SOME (hStep, q1, q2, q3), mjNext, facNext,
                                    accSteps + 1, rejSteps, rhsC2, jacC', luC', linC2,
                                    IntInf.+ (bytesUsed, stepBytes),
                                    tNew :: tsR, yNew :: ysR, ypNew :: ypsR, seg :: segsR, evsR')
                        end
                      else
                        let
                          val fac = Real.max (0.2, Real.min (0.7, 0.9 * Math.pow (err, ~0.25)))
                        in
                          loop (t, y, yp, hStep * fac, prevQOpt, mjO', NONE,
                                accSteps, rejSteps + 1, rhsC2, jacC', luC', linC2,
                                bytesUsed, tsR, ysR, ypsR, segsR, evsR)
                        end
                    end
                end
            end
        end
    in
      loop (t0, y0, yp0, hInit, NONE, NONE, NONE, 0, 0, 0, 0, 0, 0, IntInf.fromInt 0, [t0], [y0], [yp0], [], [])
    end

  (* ---- Public Entry Points `solve` and `solveMassMatrix` ---- *)

  fun validateCommon (opts : options, t0 : real, t1 : real, y0 : RealVector.vector) : DiffEqLimits.t * int =
    let
      val lim = I.resolveLimits (#limits opts)
      val () = I.checkFiniteReal ("Dae t0", t0)
      val () = I.checkFiniteReal ("Dae t1", t1)
      val () = I.checkFiniteVec ("Dae y0", y0)
      val n = RealVector.length y0
      val () = I.checkStateDim (lim, "Dae", n)
      val () = I.checkTolerances ("Dae", #rtol opts, #atol opts, #atolVec opts, n)
      val () =
        if not (Real.isFinite (#minStep opts)) orelse #minStep opts < 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, "Dae: minStep must be non-negative and finite")
        else ()
    in
      (lim, n)
    end

  fun solve (opts : options) {residual, t0, t1, y0, yp0, varKinds, jacobian, events} : solution =
    let
      val (lim, n) = validateCommon (opts, t0, t1, y0)
      val () = I.checkFiniteVec ("Dae.solve yp0", yp0)
      val () = I.checkDim ("Dae.solve yp0", n, RealVector.length yp0)
      val vks =
        case varKinds of
          SOME v => (I.checkDim ("Dae.solve varKinds", n, Vector.length v); v)
        | NONE => Vector.tabulate (n, fn _ => Differential)
      fun checkedRes (t, y, yp) =
        let
          val r = residual (t, y, yp)
          val () = I.checkDim ("Dae.solve residual", n, RealVector.length r)
        in
          r
        end
    in
      if Real.== (t0, t1) then
        finishDae (#method opts, Ivp.Completed, t0, [t0], [y0], [yp0], [], [], 0, 0, 0, 0, 0, 0)
      else
        case #method opts of
          BdfDassl =>
            solveBdfDassl (opts, lim, checkedRes, t0, t1, y0, yp0, vks, jacobian, events)
        | RadauIIA5 =>
            let
              (* Project IC first if requested *)
              val r0Raw = checkedRes (t0, y0, yp0)
              val (yStart, ypStart) =
                if #computeConsistentIC opts andalso I.vecNormInf r0Raw > 1.0e~11 * (1.0 + I.vecNormInf y0 + I.vecNormInf yp0) then
                  let
                    val ic = solveConsistentIC {
                      residual = checkedRes, t0 = t0, y0 = y0, yp0 = yp0,
                      varKinds = vks, jacobian = jacobian,
                      tol = Real.min (1.0e~11, 0.01 * #atol opts + 1.0e~12),
                      limits = SOME lim
                    }
                  in
                    if #converged ic orelse #residualNorm ic <= 1.0e~6 * (1.0 + I.vecNormInf (#y0 ic)) then
                      (#y0 ic, #yp0 ic)
                    else
                      DiffEqError.fail (DiffEqError.InconsistentInitial,
                        "Dae.solve(RadauIIA5): inconsistent initial condition")
                  end
                else
                  (y0, yp0)

              fun evalMJ (t, y, yp) =
                case jacobian of
                  DaeAnalyticDense jf =>
                    let
                      val jY = I.tensorToFlatMat ("Dae.Radau J_y", jf (t, y, yp, 0.0), n, n)
                      val jSum = I.tensorToFlatMat ("Dae.Radau J_1", jf (t, y, yp, 1.0), n, n)
                      val mMat = I.vecSub (jSum, jY)
                      val jMat = I.vecScale (~1.0, jY)
                    in
                      (mMat, jMat, 0)
                    end
                | DaeAnalyticSparse jf =>
                    let
                      val j0 = Tensor.toRealVector (Tensor.contiguous (SparseMat.toTensor (jf (t, y, yp, 0.0))))
                      val j1 = Tensor.toRealVector (Tensor.contiguous (SparseMat.toTensor (jf (t, y, yp, 1.0))))
                    in
                      (I.vecSub (j1, j0), I.vecScale (~1.0, j0), 0)
                    end
                | _ =>
                    let
                      val f0 = checkedRes (t, y, yp)
                      val (jY, ev1) = I.fdDenseJacobian (fn yy => checkedRes (t, yy, yp), y, f0)
                      val (mMat, ev2) = I.fdDenseJacobian (fn yyp => checkedRes (t, y, yyp), yp, f0)
                    in
                      (mMat, I.vecScale (~1.0, jY), 1 + ev1 + ev2)
                    end
            in
              solveRadauDaeCore (opts, lim, n,
                fn (t, y, yp) => I.vecScale (~1.0, checkedRes (t, y, yp)),
                evalMJ, t0, t1, yStart, ypStart, vks, events)
            end
    end

  fun solveMassMatrix (opts : options) {mass, rhs, t0, t1, y0, varKinds, jacobian, events} : solution =
    let
      val (lim, n) = validateCommon (opts, t0, t1, y0)
      val mFlat = I.tensorToFlatMat ("Dae.solveMassMatrix mass", mass, n, n)
      val vks =
        case varKinds of
          SOME v => (I.checkDim ("Dae.solveMassMatrix varKinds", n, Vector.length v); v)
        | NONE =>
            (* Auto-detect zero rows of mass matrix as Algebraic *)
            Vector.tabulate (n, fn r =>
              let
                fun rowZero c =
                  if c >= n then true
                  else if Real.abs (RealVector.sub (mFlat, r * n + c)) > 0.0 then false
                  else rowZero (c + 1)
              in
                if rowZero 0 then Algebraic else Differential
              end)
      fun checkedRhs (t, y) =
        let
          val fy = rhs (t, y)
          val () = I.checkDim ("Dae.solveMassMatrix rhs", n, RealVector.length fy)
        in
          fy
        end
      val f0 = checkedRhs (t0, y0)
      val () = I.checkFiniteVec ("Dae.solveMassMatrix rhs(t0, y0)", f0)
      (* Initial yp0 guess: for diagonal nonzero mass entries use f0[i]/M[i,i], else 0 *)
      val yp0Guess = RealVector.tabulate (n, fn i =>
        let val mii = RealVector.sub (mFlat, i * n + i)
        in if isDiff (Vector.sub (vks, i)) andalso Real.abs mii > 1.0e~15 then RealVector.sub (f0, i) / mii else 0.0 end)
    in
      if Real.== (t0, t1) then
        finishDae (#method opts, Ivp.Completed, t0, [t0], [y0], [yp0Guess], [], [], 0, 0, 1, 0, 0, 0)
      else
        case #method opts of
          BdfDassl =>
            let
              fun res (t, y, yp) = I.vecSub (I.denseMatVec (mFlat, n, yp), checkedRhs (t, y))
              val daeJac =
                case jacobian of
                  Ivp.AnalyticDense jf =>
                    DaeAnalyticDense (fn (t, y, _, cj) =>
                      let
                        val jFlat = I.tensorToFlatMat ("Dae.solveMassMatrix jac", jf (t, y), n, n)
                        val gFlat = RealVector.tabulate (n * n, fn idx =>
                          cj * RealVector.sub (mFlat, idx) - RealVector.sub (jFlat, idx))
                      in
                        Tensor.fromRealVector ([n, n], gFlat)
                      end)
                | Ivp.FiniteDiffBanded b => DaeFiniteDiffBanded b
                | Ivp.FiniteDiffSparse p => DaeFiniteDiffSparse p
                | _ => DaeFiniteDiffDense
            in
              solveBdfDassl (opts, lim, res, t0, t1, y0, yp0Guess, vks, daeJac, events)
            end
        | RadauIIA5 =>
            let
              fun evalNegF (t, y, yp) =
                I.vecSub (checkedRhs (t, y), I.denseMatVec (mFlat, n, yp))
              fun evalMJ (t, y, _) =
                case jacobian of
                  Ivp.AnalyticDense jf =>
                    (mFlat, I.tensorToFlatMat ("Dae.solveMassMatrix jac", jf (t, y), n, n), 0)
                | Ivp.AnalyticSparse jf =>
                    (mFlat, Tensor.toRealVector (Tensor.contiguous (SparseMat.toTensor (jf (t, y)))), 0)
                | _ =>
                    let
                      val fy = checkedRhs (t, y)
                      val (jMat, evs) = I.fdDenseJacobian (fn yy => checkedRhs (t, yy), y, fy)
                    in
                      (mFlat, jMat, 1 + evs)
                    end
            in
              solveRadauDaeCore (opts, lim, n, evalNegF, evalMJ, t0, t1, y0, yp0Guess, vks, events)
            end
    end
end
