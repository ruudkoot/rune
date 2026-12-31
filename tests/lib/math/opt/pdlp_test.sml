(* libraries: test/unit math/opt tensor sparse *)
(* Comprehensive unit and algorithmic verification suite for `OptPdlp`
   (`lib/math/opt`):
   - LP solves across L2, LInf, and LInfComponentwise optimality norms
   - AdaptiveLinesearch, MalitskyPock, and ConstantStep step-size rules
   - AdaptiveRestart, FixedFrequency, NoRestart, and Halpern anchoring
   - Diagonal convex QP with exact KKT stationarity (`q*x + c - A^T y - z = 0`)
   - Maximize sense for LP and diagonal concave QP
   - Two-sided range constraints (lower-active, upper-active, interior) and equalities
   - Certified Farkas primal-infeasibility dual rays
   - Certified dual-infeasibility / unbounded primal recession rays
   - Warm-starting via `solveFromStart`
   - Medium-large sparse transportation LP (`n = 100`) cross-checked vs `OptLp`
   - `OptLimits.strict` bomb bounds, empty/degenerate cases, and error diagnostics *)
structure OptPdlpTest =
struct
  val check = Expect.that

  val inf = Real.posInf
  val ninf = Real.negInf

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun spMat (r : int, c : int, trips : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}

  fun dot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun normInf (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, mx) =
        if i >= n then mx
        else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
    in
      loop (0, 0.0)
    end

  fun spmvSafe (a : SparseMat.f64, x : RealVector.vector) : RealVector.vector =
    let val (m, n) = SparseMat.shape a
    in
      if m = 0 then RealVector.fromList []
      else if n = 0 then RealVector.tabulate (m, fn _ => 0.0)
      else SparseMat.matVecReal (a, x)
    end

  fun spmvTSafe (a : SparseMat.f64, y : RealVector.vector) : RealVector.vector =
    let val (m, n) = SparseMat.shape a
    in
      if n = 0 then RealVector.fromList []
      else if m = 0 then RealVector.tabulate (n, fn _ => 0.0)
      else SparseMat.matVecTReal (a, y)
    end

  (* Independent KKT stationarity residual: ||q*x + c - A^T y - z||_inf. *)
  fun kktStationarityErr (prob : OptPdlp.problem, sol : OptPdlp.solution) : real =
    let
      val n = RealVector.length (#c prob)
      val aty = spmvTSafe (#a prob, #y sol)
      fun loop (j, mx) =
        if j >= n then mx
        else
          let
            val qxj =
              case #q prob of
                NONE => 0.0
              | SOME qv => RealVector.sub (qv, j) * RealVector.sub (#x sol, j)
            val err = Real.abs (qxj + RealVector.sub (#c prob, j)
                                - RealVector.sub (aty, j)
                                - RealVector.sub (#reducedCosts sol, j))
          in
            loop (j + 1, Real.max (mx, err))
          end
    in
      loop (0, 0.0)
    end

  (* Independent primal feasibility violation (constraints + variable bounds). *)
  fun primalViolation (prob : OptPdlp.problem, x : RealVector.vector) : real =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val ax = spmvSafe (#a prob, x)
      fun rowLoop (i, mx) =
        if i >= m then mx
        else
          let
            val v = RealVector.sub (ax, i)
            val lo = RealVector.sub (#rowLower prob, i)
            val hi = RealVector.sub (#rowUpper prob, i)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in rowLoop (i + 1, Real.max (mx, Real.max (v1, v2))) end
      fun colLoop (j, mx) =
        if j >= n then mx
        else
          let
            val v = RealVector.sub (x, j)
            val lo = RealVector.sub (#colLower prob, j)
            val hi = RealVector.sub (#colUpper prob, j)
            val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
          in colLoop (j + 1, Real.max (mx, Real.max (v1, v2))) end
    in
      colLoop (0, rowLoop (0, 0.0))
    end

  (* Independent Farkas certificate verifier for primal infeasibility. *)
  fun verifyFarkasRay (prob : OptPdlp.problem, yRay : RealVector.vector, tol : real) : bool =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val yNorm = normInf yRay
      fun checkDualCone i =
        if i >= m then true
        else
          let
            val yi = RealVector.sub (yRay, i)
            val lo = RealVector.sub (#rowLower prob, i)
            val hi = RealVector.sub (#rowUpper prob, i)
            val ok1 = Real.isFinite hi orelse yi >= ~1.0e~12
            val ok2 = Real.isFinite lo orelse yi <= 1.0e~12
          in ok1 andalso ok2 andalso checkDualCone (i + 1) end
      val aty = spmvTSafe (#a prob, yRay)
      fun rowObj (i, acc) =
        if i >= m then acc
        else
          let
            val yi = RealVector.sub (yRay, i)
            val lo = RealVector.sub (#rowLower prob, i)
            val hi = RealVector.sub (#rowUpper prob, i)
            val acc' =
              if yi > 0.0 andalso Real.isFinite lo then acc + lo * yi
              else if yi < 0.0 andalso Real.isFinite hi then acc + hi * yi
              else acc
          in rowObj (i + 1, acc') end
      fun colCheck (j, corr, maxInf) =
        if j >= n then (corr, maxInf)
        else
          let
            val rj = ~(RealVector.sub (aty, j))
            val lo = RealVector.sub (#colLower prob, j)
            val hi = RealVector.sub (#colUpper prob, j)
          in
            if rj > 0.0 then
              if Real.isFinite lo then colCheck (j + 1, corr + lo * rj, maxInf)
              else colCheck (j + 1, corr, Real.max (maxInf, rj))
            else if rj < 0.0 then
              if Real.isFinite hi then colCheck (j + 1, corr + hi * rj, maxInf)
              else colCheck (j + 1, corr, Real.max (maxInf, ~rj))
            else colCheck (j + 1, corr, maxInf)
          end
      val (corr, maxInf) = colCheck (0, 0.0, 0.0)
      val rayObj = rowObj (0, 0.0) + corr
    in
      approx (1.0e~6, yNorm, 1.0) andalso
      checkDualCone 0 andalso
      rayObj > 0.0 andalso
      maxInf / rayObj <= tol
    end

  (* Independent recession ray verifier for dual infeasibility / unboundedness. *)
  fun verifyRecessionRay (prob : OptPdlp.problem, dRay : RealVector.vector, tol : real) : bool =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val dNorm = normInf dRay
      val sign = if #sense prob = OptLp.Maximize then ~1.0 else 1.0
      val linObj = sign * dot (#c prob, dRay)
      val qMax =
        case #q prob of
          NONE => 0.0
        | SOME qv =>
            let
              fun loop (j, mx) =
                if j >= n then mx
                else loop (j + 1, Real.max (mx, Real.abs (RealVector.sub (qv, j) * RealVector.sub (dRay, j))))
            in loop (0, 0.0) end
      fun colCone j =
        if j >= n then true
        else
          let
            val dj = RealVector.sub (dRay, j)
            val lo = RealVector.sub (#colLower prob, j)
            val hi = RealVector.sub (#colUpper prob, j)
            val ok1 = (not (Real.isFinite lo)) orelse dj >= ~1.0e~12
            val ok2 = (not (Real.isFinite hi)) orelse dj <= 1.0e~12
          in ok1 andalso ok2 andalso colCone (j + 1) end
      val ad = spmvSafe (#a prob, dRay)
      fun rowInf (i, mx) =
        if i >= m then mx
        else
          let
            val v = RealVector.sub (ad, i)
            val lo = RealVector.sub (#rowLower prob, i)
            val hi = RealVector.sub (#rowUpper prob, i)
            val v1 = if Real.isFinite lo then Real.max (0.0, ~v) else 0.0
            val v2 = if Real.isFinite hi then Real.max (0.0, v) else 0.0
          in rowInf (i + 1, Real.max (mx, Real.max (v1, v2))) end
      val maxInf = rowInf (0, 0.0)
    in
      approx (1.0e~6, dNorm, 1.0) andalso
      colCone 0 andalso
      linObj < 0.0 andalso
      maxInf / (~linObj) <= tol andalso
      qMax / (~linObj) <= tol
    end

  fun withNorm (norm : OptPdlp.optimality_norm) : OptPdlp.options =
    let val d = OptPdlp.defaultOptions
    in {
      norm = norm,
      epsPrimalAbs = #epsPrimalAbs d,
      epsPrimalRel = #epsPrimalRel d,
      epsDualAbs = #epsDualAbs d,
      epsDualRel = #epsDualRel d,
      epsGapAbs = #epsGapAbs d,
      epsGapRel = #epsGapRel d,
      epsPrimalInfeas = #epsPrimalInfeas d,
      epsDualInfeas = #epsDualInfeas d,
      stepRule = #stepRule d,
      restartScheme = #restartScheme d,
      ruizIters = #ruizIters d,
      usePockChambolle = #usePockChambolle d,
      pockChambolleAlpha = #pockChambolleAlpha d,
      halpernWeight = #halpernWeight d,
      maxIter = #maxIter d,
      maxKktPasses = #maxKktPasses d,
      checkInterval = #checkInterval d,
      limits = #limits d
    } end

  fun withStepAndRestart (sr : OptPdlp.step_rule, rs : OptPdlp.restart_scheme,
                          hw : real, maxIt : int, lim : OptLimits.t) : OptPdlp.options =
    let val d = OptPdlp.defaultOptions
    in {
      norm = #norm d,
      epsPrimalAbs = #epsPrimalAbs d,
      epsPrimalRel = #epsPrimalRel d,
      epsDualAbs = #epsDualAbs d,
      epsDualRel = #epsDualRel d,
      epsGapAbs = #epsGapAbs d,
      epsGapRel = #epsGapRel d,
      epsPrimalInfeas = #epsPrimalInfeas d,
      epsDualInfeas = #epsDualInfeas d,
      stepRule = sr,
      restartScheme = rs,
      ruizIters = #ruizIters d,
      usePockChambolle = #usePockChambolle d,
      pockChambolleAlpha = #pockChambolleAlpha d,
      halpernWeight = hw,
      maxIter = maxIt,
      maxKktPasses = maxIt * 3,
      checkInterval = 32,
      limits = lim
    } end

  (* ================================================================
     1. LP Optimal Solves Across All 3 Optimality Norms & `solveLp`
     ================================================================ *)

  fun testNormsAndSolveLp () : unit =
    let
      (* Refinery Blend LP (8 vars, 5 cons), exact HiGHS optimum = 2016.875 *)
      val lpBlend : OptLp.problem = {
        sense = OptLp.Minimize,
        c = vec [12.0, 15.0, 10.0, 8.5, 14.0, 9.0, 11.5, 13.0],
        objOffset = 0.0,
        a = spMat (5, 8, [
          (0,0,1.0),(0,1,1.0),(0,2,1.0),(0,3,1.0),
          (1,4,1.0),(1,5,1.0),(1,6,1.0),(1,7,1.0),
          (2,0,0.04),(2,1,0.02),(2,2,0.05),(2,3,0.06),(2,4,0.03),(2,5,0.07),(2,6,0.02),(2,7,0.01),
          (3,0,0.90),(3,1,0.95),(3,2,0.85),(3,3,0.80),(3,4,0.92),(3,5,0.78),(3,6,0.94),(3,7,0.96),
          (4,0,1.0),(4,2,1.0),(4,4,1.0),(4,6,1.0)
        ]),
        rowLower = vec [100.0, 80.0, ninf, 160.0, ninf],
        rowUpper = vec [100.0, 80.0, 6.2, inf, 110.0],
        colLower = vec [5.0, 0.0, 0.0, 10.0, 0.0, 5.0, 0.0, 0.0],
        colUpper = vec [50.0, 60.0, 40.0, 50.0, 45.0, 35.0, 50.0, 40.0]
      }
      val sL2 = OptPdlp.solveLp (withNorm OptPdlp.L2) lpBlend
      val sLInf = OptPdlp.solveLp (withNorm OptPdlp.LInf) lpBlend
      val sComp = OptPdlp.solveLp (withNorm OptPdlp.LInfComponentwise) lpBlend

      val probBlend : OptPdlp.problem = {
        sense = OptLp.Minimize, q = NONE, c = #c lpBlend, objOffset = 100.5,
        a = #a lpBlend, rowLower = #rowLower lpBlend, rowUpper = #rowUpper lpBlend,
        colLower = #colLower lpBlend, colUpper = #colUpper lpBlend
      }
      val sOff = OptPdlp.solve OptPdlp.defaultOptions probBlend
    in
      check ("Blend LP L2 optimal", #status sL2 = OptLp.Optimal);
      check ("Blend LP L2 obj = 2016.875", approx (1.0e~2, #objVal sL2, 2016.875));
      check ("Blend LP L2 strong duality", approx (1.0e~2, #objVal sL2, #dualObjVal sL2));
      check ("Blend LP L2 zero rays", not (isSome (#infeasibleRay sL2)) andalso not (isSome (#unboundedRay sL2)));
      check ("Blend LP LInf optimal", #status sLInf = OptLp.Optimal);
      check ("Blend LP LInf obj = 2016.875", approx (1.0e~2, #objVal sLInf, 2016.875));
      check ("Blend LP LInfComponentwise optimal", #status sComp = OptLp.Optimal);
      check ("Blend LP LInfComponentwise obj = 2016.875", approx (1.0e~2, #objVal sComp, 2016.875));
      check ("Blend LP objOffset applied to primal and dual obj",
        #status sOff = OptLp.Optimal andalso
        approx (1.0e~2, #objVal sOff, 2117.375) andalso
        approx (1.0e~2, #dualObjVal sOff, 2117.375));
      check ("Blend LP exact stationarity", kktStationarityErr (probBlend, sOff) < 1.0e~10);
      check ("Blend LP primal feasibility", primalViolation (probBlend, #x sOff) < 1.0e~3)
    end

  (* ================================================================
     2. Step Rules, Restart Schemes, Rescaling, and Halpern Anchoring
     ================================================================ *)

  fun testStepRulesAndRestarts () : unit =
    let
      (* Min -3 x0 - 2 x1 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0
         Exact optimum: x = [20, 60], obj = -180.0, y = [-1, -1, 0] *)
      val prob : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [~3.0, ~2.0],
        objOffset = 0.0,
        a = spMat (3, 2, [(0,0,2.0),(0,1,1.0),(1,0,1.0),(1,1,1.0),(2,0,1.0)]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sAd = OptPdlp.solve (withStepAndRestart (OptPdlp.AdaptiveLinesearch, OptPdlp.AdaptiveRestart, 0.0, 5000, OptLimits.default)) prob
      val sMp = OptPdlp.solve (withStepAndRestart (OptPdlp.MalitskyPock, OptPdlp.AdaptiveRestart, 0.0, 5000, OptLimits.default)) prob
      val sCs = OptPdlp.solve (withStepAndRestart (OptPdlp.ConstantStep, OptPdlp.AdaptiveRestart, 0.0, 5000, OptLimits.default)) prob
      val sFx = OptPdlp.solve (withStepAndRestart (OptPdlp.AdaptiveLinesearch, OptPdlp.FixedFrequency 32, 0.0, 5000, OptLimits.default)) prob
      val d0 = OptPdlp.defaultOptions
      val noRestartLpOpts : OptPdlp.options = {
        norm = #norm d0, epsPrimalAbs = 1.0e~3, epsPrimalRel = 1.0e~3,
        epsDualAbs = 1.0e~3, epsDualRel = 1.0e~3,
        epsGapAbs = 1.0e~3, epsGapRel = 1.0e~3,
        epsPrimalInfeas = #epsPrimalInfeas d0, epsDualInfeas = #epsDualInfeas d0,
        stepRule = OptPdlp.AdaptiveLinesearch, restartScheme = OptPdlp.NoRestart,
        ruizIters = #ruizIters d0, usePockChambolle = #usePockChambolle d0,
        pockChambolleAlpha = #pockChambolleAlpha d0, halpernWeight = 0.0,
        maxIter = 10000, maxKktPasses = 30000, checkInterval = 64,
        limits = OptLimits.default
      }
      val sNo = OptPdlp.solve noRestartLpOpts prob
      val sHp = OptPdlp.solve (withStepAndRestart (OptPdlp.AdaptiveLinesearch, OptPdlp.AdaptiveRestart, 0.5, 5000, OptLimits.default)) prob

      val d = OptPdlp.defaultOptions
      val noScaleOpts : OptPdlp.options = {
        norm = #norm d, epsPrimalAbs = #epsPrimalAbs d, epsPrimalRel = #epsPrimalRel d,
        epsDualAbs = #epsDualAbs d, epsDualRel = #epsDualRel d,
        epsGapAbs = #epsGapAbs d, epsGapRel = #epsGapRel d,
        epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
        stepRule = OptPdlp.AdaptiveLinesearch, restartScheme = OptPdlp.AdaptiveRestart,
        ruizIters = 0, usePockChambolle = false, pockChambolleAlpha = 1.0,
        halpernWeight = 0.0, maxIter = 5000, maxKktPasses = 15000, checkInterval = 32,
        limits = OptLimits.default
      }
      val sUnscaled = OptPdlp.solve noScaleOpts prob
      val pcAlphaOpts : OptPdlp.options = {
        norm = #norm d, epsPrimalAbs = #epsPrimalAbs d, epsPrimalRel = #epsPrimalRel d,
        epsDualAbs = #epsDualAbs d, epsDualRel = #epsDualRel d,
        epsGapAbs = #epsGapAbs d, epsGapRel = #epsGapRel d,
        epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
        stepRule = OptPdlp.AdaptiveLinesearch, restartScheme = OptPdlp.AdaptiveRestart,
        ruizIters = 5, usePockChambolle = true, pockChambolleAlpha = 0.5,
        halpernWeight = 0.0, maxIter = 5000, maxKktPasses = 15000, checkInterval = 32,
        limits = OptLimits.default
      }
      val sPcAlpha = OptPdlp.solve pcAlphaOpts prob

      fun checkProdSol (label : string, s : OptPdlp.solution) : unit =
        (check (label ^ " optimal", #status s = OptLp.Optimal);
         check (label ^ " obj = -180", approx (1.0e~3, #objVal s, ~180.0));
         check (label ^ " x = [20, 60]",
           approx (1.0e~2, RealVector.sub (#x s, 0), 20.0) andalso
           approx (1.0e~2, RealVector.sub (#x s, 1), 60.0));
         check (label ^ " kktPasses >= iterations", #kktPasses s >= #iterations s))
    in
      checkProdSol ("AdaptiveLinesearch", sAd);
      checkProdSol ("MalitskyPock", sMp);
      checkProdSol ("ConstantStep", sCs);
      checkProdSol ("FixedFrequency 32", sFx);
      check ("NoRestart optimal with 0 restarts",
        #status sNo = OptLp.Optimal andalso #restarts sNo = 0 andalso
        approx (1.0, #objVal sNo, ~180.0));
      checkProdSol ("Halpern weight 0.5", sHp);
      checkProdSol ("Unscaled", sUnscaled);
      checkProdSol ("Pock-Chambolle alpha=0.5", sPcAlpha)
    end

  (* ================================================================
     3. Diagonal Convex QP with Exact KKT Check (`q*x + c - A^T y - z = 0`)
     ================================================================ *)

  fun testDiagonalQp () : unit =
    let
      (* Min 0.5*(2 x0^2 + 4 x1^2 + 6 x2^2) - 6 x0 - 10 x1 + 5 x2
         s.t. x0 + x1 + x2 = 3, x0 + 2 x1 <= 4, 0 <= x <= 5
         Exact analytical optimum: x = [2, 1, 0], y = [2, -4], z = [0, 0, 3], obj = -16.0 *)
      val qpProb : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = SOME (vec [2.0, 4.0, 6.0]),
        c = vec [~6.0, ~10.0, 5.0],
        objOffset = 0.0,
        a = spMat (2, 3, [(0,0,1.0),(0,1,1.0),(0,2,1.0),(1,0,1.0),(1,1,2.0)]),
        rowLower = vec [3.0, ninf],
        rowUpper = vec [3.0, 4.0],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [5.0, 5.0, 5.0]
      }
      val sAd = OptPdlp.solve OptPdlp.defaultOptions qpProb
      val sMp = OptPdlp.solve (withStepAndRestart (OptPdlp.MalitskyPock, OptPdlp.AdaptiveRestart, 0.0, 5000, OptLimits.default)) qpProb
      val sCs = OptPdlp.solve (withStepAndRestart (OptPdlp.ConstantStep, OptPdlp.AdaptiveRestart, 0.0, 5000, OptLimits.default)) qpProb
      val sNoQp = OptPdlp.solve (withStepAndRestart (OptPdlp.AdaptiveLinesearch, OptPdlp.NoRestart, 0.0, 5000, OptLimits.default)) qpProb

      fun verifyQp (label : string, s : OptPdlp.solution) : unit =
        (check (label ^ " optimal", #status s = OptLp.Optimal);
         check (label ^ " obj = -16.0", approx (1.0e~3, #objVal s, ~16.0));
         check (label ^ " dualObj = -16.0", approx (1.0e~3, #dualObjVal s, ~16.0));
         check (label ^ " x = [2, 1, 0]",
           approx (1.0e~3, RealVector.sub (#x s, 0), 2.0) andalso
           approx (1.0e~3, RealVector.sub (#x s, 1), 1.0) andalso
           approx (1.0e~3, RealVector.sub (#x s, 2), 0.0));
         check (label ^ " y = [2, -4]",
           approx (1.0e~2, RealVector.sub (#y s, 0), 2.0) andalso
           approx (1.0e~2, RealVector.sub (#y s, 1), ~4.0));
         check (label ^ " reducedCosts = [0, 0, 3]",
           approx (1.0e~2, RealVector.sub (#reducedCosts s, 0), 0.0) andalso
           approx (1.0e~2, RealVector.sub (#reducedCosts s, 1), 0.0) andalso
           approx (1.0e~2, RealVector.sub (#reducedCosts s, 2), 3.0));
         check (label ^ " exact KKT q*x + c - A^T y - z = 0",
           kktStationarityErr (qpProb, s) < 1.0e~11);
         check (label ^ " primal feasible", primalViolation (qpProb, #x s) < 1.0e~4))
    in
      verifyQp ("Diagonal QP Adaptive", sAd);
      verifyQp ("Diagonal QP MalitskyPock", sMp);
      verifyQp ("Diagonal QP ConstantStep", sCs);
      verifyQp ("Diagonal QP NoRestart", sNoQp);
      check ("Diagonal QP NoRestart records 0 restarts", #restarts sNoQp = 0)
    end

  (* ================================================================
     4. Maximize Sense (LP & Concave QP) + Two-Sided Range & Equality Constraints
     ================================================================ *)

  fun testMaximizeAndTwoSidedRanges () : unit =
    let
      (* Maximize LP: max 3 x0 + 2 x1 + 5.0 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0
         Exact: x = [20, 60], y = [1, 1, 0], z = [0, 0], obj = 185.0 *)
      val maxLp : OptPdlp.problem = {
        sense = OptLp.Maximize,
        q = NONE,
        c = vec [3.0, 2.0],
        objOffset = 5.0,
        a = spMat (3, 2, [(0,0,2.0),(0,1,1.0),(1,0,1.0),(1,1,1.0),(2,0,1.0)]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sMaxLp = OptPdlp.solve OptPdlp.defaultOptions maxLp

      (* Maximize concave diagonal QP: max -0.5*(2 x0^2 + 4 x1^2) + 4 x0 + 6 x1
         s.t. x0 + x1 = 2, x >= 0. Exact: x = [1, 1], y = [2], z = [0, 0], obj = 7.0 *)
      val maxQp : OptPdlp.problem = {
        sense = OptLp.Maximize,
        q = SOME (vec [~2.0, ~4.0]),
        c = vec [4.0, 6.0],
        objOffset = 0.0,
        a = spMat (1, 2, [(0,0,1.0),(0,1,1.0)]),
        rowLower = vec [2.0],
        rowUpper = vec [2.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sMaxQp = OptPdlp.solve OptPdlp.defaultOptions maxQp

      (* Two-sided range + equality LP:
         Min x0 - 2 x1 + 5 x2
         s.t. 1 <= x0 + x1 <= 4         (upper-active -> y0 = -3)
              2 <= x1 + x2 <= 5         (lower-active -> y1 = +1)
              x0 + x2 = 3               (equality -> y2 = +4)
              0 <= x0 + x1 + x2 <= 10   (interior -> y3 = 0)
              0 <= x0, x1, x2 <= 10
         Exact unique optimum: x = [2.5, 1.5, 0.5], y = [-3, 1, 4, 0], obj = 2.0 *)
      val rangeLp : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [1.0, ~2.0, 5.0],
        objOffset = 0.0,
        a = spMat (4, 3, [
          (0,0,1.0),(0,1,1.0),
          (1,1,1.0),(1,2,1.0),
          (2,0,1.0),(2,2,1.0),
          (3,0,1.0),(3,1,1.0),(3,2,1.0)
        ]),
        rowLower = vec [1.0, 2.0, 3.0, 0.0],
        rowUpper = vec [4.0, 5.0, 3.0, 10.0],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [10.0, 10.0, 10.0]
      }
      val sRange = OptPdlp.solve OptPdlp.defaultOptions rangeLp
    in
      check ("Maximize LP optimal", #status sMaxLp = OptLp.Optimal);
      check ("Maximize LP obj = 185.0", approx (1.0e~3, #objVal sMaxLp, 185.0));
      check ("Maximize LP positive shadow prices y = [1, 1, 0]",
        approx (1.0e~2, RealVector.sub (#y sMaxLp, 0), 1.0) andalso
        approx (1.0e~2, RealVector.sub (#y sMaxLp, 1), 1.0) andalso
        approx (1.0e~2, RealVector.sub (#y sMaxLp, 2), 0.0));
      check ("Maximize LP stationarity", kktStationarityErr (maxLp, sMaxLp) < 1.0e~11);

      check ("Maximize concave QP optimal", #status sMaxQp = OptLp.Optimal);
      check ("Maximize concave QP obj = 7.0", approx (1.0e~3, #objVal sMaxQp, 7.0));
      check ("Maximize concave QP x = [1, 1]",
        approx (1.0e~3, RealVector.sub (#x sMaxQp, 0), 1.0) andalso
        approx (1.0e~3, RealVector.sub (#x sMaxQp, 1), 1.0));
      check ("Maximize concave QP KKT q*x + c - A^T y - z = 0",
        kktStationarityErr (maxQp, sMaxQp) < 1.0e~11);

      check ("Two-sided range LP optimal", #status sRange = OptLp.Optimal);
      check ("Two-sided range LP obj = 2.0", approx (1.0e~3, #objVal sRange, 2.0));
      check ("Two-sided range LP x = [2.5, 1.5, 0.5]",
        approx (1.0e~3, RealVector.sub (#x sRange, 0), 2.5) andalso
        approx (1.0e~3, RealVector.sub (#x sRange, 1), 1.5) andalso
        approx (1.0e~3, RealVector.sub (#x sRange, 2), 0.5));
      check ("Two-sided range LP duals y = [-3, 1, 4, 0]",
        approx (1.0e~2, RealVector.sub (#y sRange, 0), ~3.0) andalso
        approx (1.0e~2, RealVector.sub (#y sRange, 1), 1.0) andalso
        approx (1.0e~2, RealVector.sub (#y sRange, 2), 4.0) andalso
        approx (1.0e~2, RealVector.sub (#y sRange, 3), 0.0));
      check ("Two-sided range LP stationarity", kktStationarityErr (rangeLp, sRange) < 1.0e~11)
    end

  (* ================================================================
     5. Primal-Infeasible Farkas Dual Rays & Unbounded Recession Rays
     ================================================================ *)

  fun testInfeasibilityAndUnboundedRays () : unit =
    let
      (* Primal infeasible LP 1: x0 + x1 <= 2 and x0 + x1 >= 5, x >= 0 *)
      val inf1 : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [1.0, 1.0],
        objOffset = 0.0,
        a = spMat (2, 2, [(0,0,1.0),(0,1,1.0),(1,0,1.0),(1,1,1.0)]),
        rowLower = vec [ninf, 5.0],
        rowUpper = vec [2.0, inf],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sInf1 = OptPdlp.solve OptPdlp.defaultOptions inf1

      (* Primal infeasible LP 2 (box-bounded vars): x0 + x1 + x2 >= 10, 0 <= x <= 2 *)
      val inf2 : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [1.0, 2.0, 3.0],
        objOffset = 0.0,
        a = spMat (1, 3, [(0,0,1.0),(0,1,1.0),(0,2,1.0)]),
        rowLower = vec [10.0],
        rowUpper = vec [inf],
        colLower = vec [0.0, 0.0, 0.0],
        colUpper = vec [2.0, 2.0, 2.0]
      }
      val sInf2 = OptPdlp.solve OptPdlp.defaultOptions inf2

      (* Unbounded Minimize LP: min -x0 - 2 x1 s.t. x0 - x1 <= 1, x >= 0 *)
      val unbMin : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [~1.0, ~2.0],
        objOffset = 0.0,
        a = spMat (1, 2, [(0,0,1.0),(0,1,~1.0)]),
        rowLower = vec [ninf],
        rowUpper = vec [1.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sUnbMin = OptPdlp.solve OptPdlp.defaultOptions unbMin

      (* Unbounded Maximize LP: max 2 x0 + x1 s.t. -x0 + x1 <= 2, x >= 0 *)
      val unbMax : OptPdlp.problem = {
        sense = OptLp.Maximize,
        q = NONE,
        c = vec [2.0, 1.0],
        objOffset = 0.0,
        a = spMat (1, 2, [(0,0,~1.0),(0,1,1.0)]),
        rowLower = vec [ninf],
        rowUpper = vec [2.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sUnbMax = OptPdlp.solve OptPdlp.defaultOptions unbMax

      (* Unbounded semi-definite diagonal QP: min 0.5*(0*x0^2 + 2*x1^2) - x0 + x1 s.t. x0 - x1 >= 0, x >= 0 *)
      val unbQp : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = SOME (vec [0.0, 2.0]),
        c = vec [~1.0, 1.0],
        objOffset = 0.0,
        a = spMat (1, 2, [(0,0,1.0),(0,1,~1.0)]),
        rowLower = vec [0.0],
        rowUpper = vec [inf],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sUnbQp = OptPdlp.solve OptPdlp.defaultOptions unbQp
    in
      check ("Infeasible LP 1 detected", #status sInf1 = OptLp.Infeasible);
      check ("Infeasible LP 1 certified Farkas ray",
        case #infeasibleRay sInf1 of
          SOME r => verifyFarkasRay (inf1, r, 1.0e~6)
        | NONE => false);
      check ("Infeasible LP 2 detected", #status sInf2 = OptLp.Infeasible);
      check ("Infeasible LP 2 certified Farkas ray",
        case #infeasibleRay sInf2 of
          SOME r => verifyFarkasRay (inf2, r, 1.0e~6)
        | NONE => false);

      check ("Unbounded Minimize LP detected", #status sUnbMin = OptLp.Unbounded);
      check ("Unbounded Minimize LP certified recession ray",
        case #unboundedRay sUnbMin of
          SOME d => verifyRecessionRay (unbMin, d, 1.0e~6)
        | NONE => false);
      check ("Unbounded Maximize LP detected", #status sUnbMax = OptLp.Unbounded);
      check ("Unbounded Maximize LP certified recession ray",
        case #unboundedRay sUnbMax of
          SOME d => verifyRecessionRay (unbMax, d, 1.0e~6)
        | NONE => false);
      check ("Unbounded diagonal QP detected", #status sUnbQp = OptLp.Unbounded);
      check ("Unbounded diagonal QP certified recession ray",
        case #unboundedRay sUnbQp of
          SOME d => verifyRecessionRay (unbQp, d, 1.0e~6)
        | NONE => false)
    end

  (* ================================================================
     6. Warm-Start `solveFromStart`
     ================================================================ *)

  fun testWarmStart () : unit =
    let
      val maxLp : OptPdlp.problem = {
        sense = OptLp.Maximize,
        q = NONE,
        c = vec [3.0, 2.0],
        objOffset = 0.0,
        a = spMat (3, 2, [(0,0,2.0),(0,1,1.0),(1,0,1.0),(1,1,1.0),(2,0,1.0)]),
        rowLower = vec [ninf, ninf, ninf],
        rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0],
        colUpper = vec [inf, inf]
      }
      val sCold = OptPdlp.solve OptPdlp.defaultOptions maxLp
      val sExactWarm = OptPdlp.solveFromStart OptPdlp.defaultOptions
                         {x0 = vec [20.0, 60.0], y0 = vec [1.0, 1.0, 0.0]} maxLp
      val sReuseWarm = OptPdlp.solveFromStart OptPdlp.defaultOptions
                         {x0 = #x sCold, y0 = #y sCold} maxLp
      val xNear = RealVector.map (fn v => v + 0.05) (#x sCold)
      val yNear = RealVector.map (fn v => v + 0.02) (#y sCold)
      val sNearWarm = OptPdlp.solveFromStart OptPdlp.defaultOptions
                        {x0 = xNear, y0 = yNear} maxLp
    in
      check ("WarmStart cold optimal", #status sCold = OptLp.Optimal andalso #iterations sCold > 0);
      check ("WarmStart exact optimal terminates in 0 iterations",
        #status sExactWarm = OptLp.Optimal andalso #iterations sExactWarm = 0 andalso
        approx (1.0e~10, #objVal sExactWarm, 180.0));
      check ("WarmStart reusing cold solution terminates rapidly",
        #status sReuseWarm = OptLp.Optimal andalso #iterations sReuseWarm <= #iterations sCold andalso
        approx (1.0e~3, #objVal sReuseWarm, 180.0));
      check ("WarmStart near-optimal converges cleanly",
        #status sNearWarm = OptLp.Optimal andalso
        approx (1.0e~3, #objVal sNearWarm, 180.0))
    end

  (* ================================================================
     7. Medium-Large Sparse Transportation LP (`n = 100`, `m = 20`, `nnz = 200`)
     ================================================================ *)

  fun testMediumSparseTransportation () : unit =
    let
      val nSrc = 10
      val nDst = 10
      val n = nSrc * nDst
      val m = nSrc + nDst
      val supplies = Vector.fromList [10.0, 15.0, 20.0, 25.0, 10.0, 15.0, 20.0, 25.0, 15.0, 15.0]
      val demands = Vector.fromList [18.0, 12.0, 22.0, 18.0, 15.0, 20.0, 14.0, 16.0, 17.0, 18.0]
      val cVec = RealVector.tabulate (n, fn k =>
        let
          val i = k div nDst
          val j = k mod nDst
          val raw = ((i * 7 + j * 13 + i * j * 3) mod 29) + 2
        in Real.fromInt raw end)
      val trips =
        let
          fun loop (k, acc) =
            if k >= n then acc
            else
              let
                val i = k div nDst
                val j = k mod nDst
              in
                loop (k + 1, (i, k, 1.0) :: (nSrc + j, k, 1.0) :: acc)
              end
        in loop (0, []) end
      val rhs = RealVector.tabulate (m, fn r =>
        if r < nSrc then Vector.sub (supplies, r)
        else Vector.sub (demands, r - nSrc))
      val lpTrans : OptLp.problem = {
        sense = OptLp.Minimize,
        c = cVec,
        objOffset = 0.0,
        a = spMat (m, n, trips),
        rowLower = rhs,
        rowUpper = rhs,
        colLower = RealVector.tabulate (n, fn _ => 0.0),
        colUpper = RealVector.tabulate (n, fn _ => inf)
      }
      val sRef = OptLp.solve OptLp.defaultOptions lpTrans
      val sPdlp = OptPdlp.solveLp OptPdlp.defaultOptions lpTrans
      val probTrans : OptPdlp.problem = {
        sense = OptLp.Minimize, q = NONE, c = cVec, objOffset = 0.0,
        a = #a lpTrans, rowLower = rhs, rowUpper = rhs,
        colLower = #colLower lpTrans, colUpper = #colUpper lpTrans
      }
    in
      check ("Transportation LP (n=100) OptLp oracle optimal", #status sRef = OptLp.Optimal);
      check ("Transportation LP (n=100) OptPdlp optimal", #status sPdlp = OptLp.Optimal);
      check ("Transportation LP (n=100) OptPdlp matches OptLp objective",
        approx (1.0e~2, #objVal sPdlp, #objVal sRef));
      check ("Transportation LP (n=100) strong duality",
        approx (1.0e~2, #objVal sPdlp, #dualObjVal sPdlp));
      check ("Transportation LP (n=100) primal feasibility",
        primalViolation (probTrans, #x sPdlp) < 1.0e~3);
      check ("Transportation LP (n=100) exact stationarity",
        kktStationarityErr (probTrans, sPdlp) < 1.0e~10)
    end

  (* ================================================================
     8. Empty/Degenerate Cases, `OptLimits.strict` Bombs & Error Diagnostics
     ================================================================ *)

  fun testLimitsBombsAndErrors () : unit =
    let
      (* m = 0 separable diagonal convex QP: min 0.5*(2 x0^2 + 4 x1^2) - 4 x0 - 12 x1
         on [0, 1] x [0, 5] -> exact x = [1, 3], obj = 1 + 18 - 4 - 36 = -21.0 *)
      val sepQp : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = SOME (vec [2.0, 4.0]),
        c = vec [~4.0, ~12.0],
        objOffset = 0.0,
        a = SparseMat.empty TensorDtype.f64 (0, 2),
        rowLower = vec [],
        rowUpper = vec [],
        colLower = vec [0.0, 0.0],
        colUpper = vec [1.0, 5.0]
      }
      val sSep = OptPdlp.solve OptPdlp.defaultOptions sepQp

      (* n = 0 infeasible row *)
      val emptyInf : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = vec [],
        objOffset = 0.0,
        a = SparseMat.empty TensorDtype.f64 (1, 0),
        rowLower = vec [2.0],
        rowUpper = vec [5.0],
        colLower = vec [],
        colUpper = vec []
      }
      val sEmptyInf = OptPdlp.solve OptPdlp.defaultOptions emptyInf

      (* Strict limits: maxVars = 1000 bomb rejected pre-allocation *)
      val strict = OptLimits.strict
      val strictOpts : OptPdlp.options =
        withStepAndRestart (OptPdlp.AdaptiveLinesearch, OptPdlp.AdaptiveRestart, 0.0, 1000, strict)
      val tooManyVars = #maxVars strict + 1
      val bombProb : OptPdlp.problem = {
        sense = OptLp.Minimize,
        q = NONE,
        c = RealVector.tabulate (tooManyVars, fn _ => 1.0),
        objOffset = 0.0,
        a = SparseMat.empty TensorDtype.f64 (1, tooManyVars),
        rowLower = vec [0.0],
        rowUpper = vec [1.0],
        colLower = RealVector.tabulate (tooManyVars, fn _ => 0.0),
        colUpper = RealVector.tabulate (tooManyVars, fn _ => 1.0)
      }

      (* Tight iteration and KKT-pass budgets *)
      val d = OptPdlp.defaultOptions
      val tightIterLim : OptLimits.t = {
        maxVars = 100, maxCons = 100, maxNnz = 1000, maxSdpDim = 16,
        maxIter = 5, maxFuncEvals = 100, maxBbNodes = 100, maxBytes = IntInf.fromInt 1024
      }
      val tightIterOpts : OptPdlp.options = {
        norm = #norm d, epsPrimalAbs = 1.0e~12, epsPrimalRel = 1.0e~12,
        epsDualAbs = 1.0e~12, epsDualRel = 1.0e~12,
        epsGapAbs = 1.0e~12, epsGapRel = 1.0e~12,
        epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
        stepRule = OptPdlp.AdaptiveLinesearch, restartScheme = OptPdlp.AdaptiveRestart,
        ruizIters = 5, usePockChambolle = true, pockChambolleAlpha = 1.0,
        halpernWeight = 0.0, maxIter = 1000, maxKktPasses = 1000, checkInterval = 64,
        limits = tightIterLim
      }
      val tightKktOpts : OptPdlp.options = {
        norm = #norm d, epsPrimalAbs = 1.0e~12, epsPrimalRel = 1.0e~12,
        epsDualAbs = 1.0e~12, epsDualRel = 1.0e~12,
        epsGapAbs = 1.0e~12, epsGapRel = 1.0e~12,
        epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
        stepRule = OptPdlp.ConstantStep, restartScheme = OptPdlp.NoRestart,
        ruizIters = 5, usePockChambolle = true, pockChambolleAlpha = 1.0,
        halpernWeight = 0.0, maxIter = 1000, maxKktPasses = 4, checkInterval = 64,
        limits = OptLimits.strict
      }
      val smallLp : OptPdlp.problem = {
        sense = OptLp.Minimize, q = NONE, c = vec [~3.0, ~2.0], objOffset = 0.0,
        a = spMat (3, 2, [(0,0,2.0),(0,1,1.0),(1,0,1.0),(1,1,1.0),(2,0,1.0)]),
        rowLower = vec [ninf, ninf, ninf], rowUpper = vec [100.0, 80.0, 40.0],
        colLower = vec [0.0, 0.0], colUpper = vec [inf, inf]
      }
      val sTightIter = OptPdlp.solve tightIterOpts smallLp
      val sTightKkt = OptPdlp.solve tightKktOpts smallLp
    in
      check ("Separable m=0 QP optimal", #status sSep = OptLp.Optimal andalso #iterations sSep = 0);
      check ("Separable m=0 QP obj = -21.0, x = [1, 3]",
        approx (1.0e~10, #objVal sSep, ~21.0) andalso
        approx (1.0e~10, RealVector.sub (#x sSep, 0), 1.0) andalso
        approx (1.0e~10, RealVector.sub (#x sSep, 1), 3.0));
      check ("Empty n=0 infeasible row certified",
        #status sEmptyInf = OptLp.Infeasible andalso
        (case #infeasibleRay sEmptyInf of SOME r => approx (1.0e~10, RealVector.sub (r, 0), 1.0) | NONE => false));
      check ("OptLimits.maxIter caps iterations cleanly",
        #status sTightIter = OptLp.MaxIter andalso #iterations sTightIter = 5);
      check ("maxKktPasses caps KKT passes cleanly",
        #status sTightKkt = OptLp.MaxIter andalso #kktPasses sTightKkt = 4);

      expectsCode ("OptLimits.strict rejects exceeding maxVars", OptError.LimitExceeded,
        fn () => OptPdlp.solve strictOpts bombProb);
      expectsCode ("Rejects negative q for Minimize", OptError.NonConvexProblem,
        fn () => OptPdlp.solve d {
          sense = OptLp.Minimize, q = SOME (vec [~1.0, 2.0]), c = vec [0.0, 0.0],
          objOffset = 0.0, a = SparseMat.empty TensorDtype.f64 (0, 2),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [0.0, 0.0], colUpper = vec [1.0, 1.0]
        });
      expectsCode ("Rejects positive q for Maximize", OptError.NonConvexProblem,
        fn () => OptPdlp.solve d {
          sense = OptLp.Maximize, q = SOME (vec [1.0, ~2.0]), c = vec [0.0, 0.0],
          objOffset = 0.0, a = SparseMat.empty TensorDtype.f64 (0, 2),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [0.0, 0.0], colUpper = vec [1.0, 1.0]
        });
      expectsCode ("Rejects inverted col bounds", OptError.InvalidModel,
        fn () => OptPdlp.solve d {
          sense = OptLp.Minimize, q = NONE, c = vec [1.0], objOffset = 0.0,
          a = SparseMat.empty TensorDtype.f64 (0, 1),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [5.0], colUpper = vec [2.0]
        });
      expectsCode ("Rejects inverted row bounds", OptError.InvalidModel,
        fn () => OptPdlp.solve d {
          sense = OptLp.Minimize, q = NONE, c = vec [1.0], objOffset = 0.0,
          a = spMat (1, 1, [(0,0,1.0)]),
          rowLower = vec [5.0], rowUpper = vec [2.0],
          colLower = vec [0.0], colUpper = vec [10.0]
        });
      expectsCode ("Rejects NaN objective", OptError.NonFiniteInput,
        fn () => OptPdlp.solve d {
          sense = OptLp.Minimize, q = NONE, c = vec [0.0 / 0.0], objOffset = 0.0,
          a = SparseMat.empty TensorDtype.f64 (0, 1),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [0.0], colUpper = vec [1.0]
        });
      expectsCode ("Rejects q length mismatch", OptError.ShapeMismatch,
        fn () => OptPdlp.solve d {
          sense = OptLp.Minimize, q = SOME (vec [1.0]), c = vec [1.0, 2.0], objOffset = 0.0,
          a = SparseMat.empty TensorDtype.f64 (0, 2),
          rowLower = vec [], rowUpper = vec [],
          colLower = vec [0.0, 0.0], colUpper = vec [1.0, 1.0]
        });
      expectsCode ("Rejects start x0 length mismatch", OptError.ShapeMismatch,
        fn () => OptPdlp.solveFromStart d {x0 = vec [0.0], y0 = vec [0.0, 0.0, 0.0]} smallLp);
      expectsCode ("Rejects invalid pockChambolleAlpha", OptError.InvalidConfig,
        fn () => OptPdlp.solve {
          norm = #norm d, epsPrimalAbs = #epsPrimalAbs d, epsPrimalRel = #epsPrimalRel d,
          epsDualAbs = #epsDualAbs d, epsDualRel = #epsDualRel d,
          epsGapAbs = #epsGapAbs d, epsGapRel = #epsGapRel d,
          epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
          stepRule = #stepRule d, restartScheme = #restartScheme d,
          ruizIters = #ruizIters d, usePockChambolle = true, pockChambolleAlpha = 2.5,
          halpernWeight = 0.0, maxIter = 100, maxKktPasses = 100, checkInterval = 16,
          limits = OptLimits.default
        } smallLp);
      expectsCode ("Rejects FixedFrequency 0", OptError.InvalidConfig,
        fn () => OptPdlp.solve {
          norm = #norm d, epsPrimalAbs = #epsPrimalAbs d, epsPrimalRel = #epsPrimalRel d,
          epsDualAbs = #epsDualAbs d, epsDualRel = #epsDualRel d,
          epsGapAbs = #epsGapAbs d, epsGapRel = #epsGapRel d,
          epsPrimalInfeas = #epsPrimalInfeas d, epsDualInfeas = #epsDualInfeas d,
          stepRule = #stepRule d, restartScheme = OptPdlp.FixedFrequency 0,
          ruizIters = #ruizIters d, usePockChambolle = true, pockChambolleAlpha = 1.0,
          halpernWeight = 0.0, maxIter = 100, maxKktPasses = 100, checkInterval = 16,
          limits = OptLimits.default
        } smallLp)
    end

  val tests =
    Test.describe "math/opt/pdlp"
      [Test.it "norms-and-solve-lp" testNormsAndSolveLp,
       Test.it "step-rules-and-restarts" testStepRulesAndRestarts,
       Test.it "diagonal-convex-qp" testDiagonalQp,
       Test.it "maximize-and-two-sided-ranges" testMaximizeAndTwoSidedRanges,
       Test.it "infeasibility-and-unbounded-rays" testInfeasibilityAndUnboundedRays,
       Test.it "warm-start" testWarmStart,
       Test.it "medium-sparse-transportation" testMediumSparseTransportation,
       Test.it "limits-bombs-and-errors" testLimitsBombsAndErrors]
end

structure OptPdlpTestMain =
  Main (struct val name = "math/opt/pdlp" val tests = OptPdlpTest.tests end)
val () = OptPdlpTestMain.main ()
