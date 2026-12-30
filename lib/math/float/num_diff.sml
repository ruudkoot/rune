(* High-order 1D numerical differentiation via Lyness-Moler / Neville
   extrapolation (up to order 14, NAG d04aa), multivariate Richardson
   gradient/Jacobian/Hessian, complex-step differentiation, and uniform/
   non-uniform Savitzky-Golay polynomial filters via Householder QR. *)

(* Implements: NUM_DIFF *)
structure NumDiff :> NUM_DIFF =
struct
  type deriv_result = {
    derivs : RealVector.vector,
    errors : RealVector.vector,
    evaluations : int
  }

  type scalar_deriv = {
    value : real,
    absError : real,
    evaluations : int
  }

  type grad_result = {
    value : RealVector.vector,
    absError : RealVector.vector,
    evaluations : int
  }

  type matrix_deriv = {
    value : RealVector.vector vector,
    absError : RealVector.vector vector,
    evaluations : int
  }

  val epsMach = FloatConst.machineEps
  val oflow = FloatConst.maxFinite

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite real value")

  fun checkFiniteVec (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")

  fun checkStepOpt (whereName : string, stepOpt : real option) : real option =
    case stepOpt of
      NONE => NONE
    | SOME h =>
        let val h0 = checkFinite (whereName, h)
        in
          if h0 <= 0.0 then
            MathError.raiseError (MathError.Domain, whereName, "step must be positive")
          else SOME h0
        end

  fun factorial (k : int) : real =
    let
      fun loop (i, acc) =
        if i > k then acc
        else loop (i + 1, acc * Real.fromInt i)
    in
      loop (2, 1.0)
    end

  (* ---- High-order 1D differentiation up to order 14 (Lyness-Moler / NAG d04aa) ---- *)

  fun derivHighOrder {f : real -> real, x : real, maxOrder : int, step : real} : deriv_result =
    let
      val whereName = "NumDiff.derivHighOrder"
      val x0 = checkFinite (whereName, x)
      val hBase = checkFinite (whereName, step)
      val () =
        if maxOrder < 1 orelse maxOrder > 14 then
          MathError.raiseError (MathError.Domain, whereName, "maxOrder must be between 1 and 14")
        else if hBase <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "step must be positive")
        else ()

      (* 12 positive Chebyshev nodes (25 evaluations including x0):
         h_k = hBase * cos((2*(mPairs - 1 - k) + 1)*pi / (4*mPairs)) strictly ascending in (0, hBase). *)
      val mPairs = 12
      val fx0 = checkFinite (whereName, f x0)
      val uArr = RealArray.array (mPairs, 0.0)
      val evenY = RealArray.array (mPairs, 0.0)
      val oddY = RealArray.array (mPairs, 0.0)
      val evenNoise = RealArray.array (mPairs, 0.0)
      val oddNoise = RealArray.array (mPairs, 0.0)

      fun samplePairs k =
        if k >= mPairs then ()
        else
          let
            val theta = Real.fromInt (2 * (mPairs - 1 - k) + 1) * FloatConst.pi / Real.fromInt (4 * mPairs)
            val hk = hBase * Math.cos theta
            val fp = checkFinite (whereName, f (x0 + hk))
            val fm = checkFinite (whereName, f (x0 - hk))
            val uk = hk * hk
            val mag = Real.max (Real.abs fp, Real.abs fm)
            (* Subtract fx0 from even part to eliminate degree-0 cancellation for order >= 2 *)
            val ev = 0.5 * ((fp - fx0) + (fm - fx0))
            val od = 0.5 * (fp - fm) / hk
          in
            RealArray.update (uArr, k, uk);
            RealArray.update (evenY, k, ev);
            RealArray.update (oddY, k, od);
            RealArray.update (evenNoise, k, epsMach * Real.max (mag, Real.abs fx0));
            RealArray.update (oddNoise, k, epsMach * mag / hk);
            samplePairs (k + 1)
          end
      val () = samplePairs 0

      (* Build full Lyness-Moler Neville Maclaurin-coefficient table T[i, j, r] and
         propagated roundoff table E[i, j, r] for r = 0..maxR.
         Here T[i, j, r] is [u^r] of the degree-j polynomial through u_{i-j}..u_i. *)
      fun nevilleTable (yVec : RealArray.array, nVec : RealArray.array, maxR : int)
          : {vals : RealArray.array, errs : RealArray.array} =
        let
          val n = mPairs
          val rDim = maxR + 1
          (* Indexing: ((i * n + j) * rDim + r) *)
          val tTab = RealArray.array (n * n * rDim, 0.0)
          val eTab = RealArray.array (n * n * rDim, 0.0)
          fun idx (i, j, r) = (i * n + j) * rDim + r

          fun initBase i =
            if i >= n then ()
            else
              (RealArray.update (tTab, idx (i, 0, 0), RealArray.sub (yVec, i));
               RealArray.update (eTab, idx (i, 0, 0), RealArray.sub (nVec, i));
               initBase (i + 1))
          val () = initBase 0

          fun fillJ j =
            if j >= n then ()
            else
              let
                val rLim = Int.min (j, maxR)
                fun fillI i =
                  if i >= n then ()
                  else
                    let
                      val ui = RealArray.sub (uArr, i)
                      val uimj = RealArray.sub (uArr, i - j)
                      val denom = ui - uimj
                      val invD = 1.0 / denom
                      fun fillR r =
                        if r > rLim then ()
                        else
                          let
                            val t1 = RealArray.sub (tTab, idx (i - 1, j - 1, r))
                            val t2 = RealArray.sub (tTab, idx (i, j - 1, r))
                            val e1 = RealArray.sub (eTab, idx (i - 1, j - 1, r))
                            val e2 = RealArray.sub (eTab, idx (i, j - 1, r))
                            val (t1m, t2m, e1m, e2m) =
                              if r = 0 then (0.0, 0.0, 0.0, 0.0)
                              else
                                (RealArray.sub (tTab, idx (i - 1, j - 1, r - 1)),
                                 RealArray.sub (tTab, idx (i, j - 1, r - 1)),
                                 RealArray.sub (eTab, idx (i - 1, j - 1, r - 1)),
                                 RealArray.sub (eTab, idx (i, j - 1, r - 1)))
                            val tNew = (ui * t1 - uimj * t2 + (t2m - t1m)) * invD
                            val eNew = (Real.abs ui * e1 + Real.abs uimj * e2 + e2m + e1m) * Real.abs invD
                          in
                            RealArray.update (tTab, idx (i, j, r), tNew);
                            RealArray.update (eTab, idx (i, j, r), eNew);
                            fillR (r + 1)
                          end
                    in
                      fillR 0;
                      fillI (i + 1)
                    end
              in
                fillI j;
                fillJ (j + 1)
              end
          val () = fillJ 1

          (* For each power r = 0..maxR, select (i, j) with j >= r + 1 minimizing truncErr + 4*roundErr *)
          val outVals = RealArray.array (rDim, 0.0)
          val outErrs = RealArray.array (rDim, oflow)
          fun selectR r =
            if r > maxR then ()
            else
              let
                val bestV = ref (RealArray.sub (tTab, idx (r, r, r)))
                val bestE = ref oflow
                fun scanJ j =
                  if j >= n then ()
                  else
                    let
                      fun scanI i =
                        if i >= n then ()
                        else
                          let
                            val v = RealArray.sub (tTab, idx (i, j, r))
                            val vp1 = RealArray.sub (tTab, idx (i, j - 1, r))
                            val vp2 = RealArray.sub (tTab, idx (i - 1, j - 1, r))
                            val truncE = Real.max (Real.abs (v - vp1), Real.abs (v - vp2))
                            val roundE = RealArray.sub (eTab, idx (i, j, r))
                            val totE = truncE + 4.0 * roundE
                          in
                            if Real.isFinite v andalso Real.isFinite totE andalso totE < !bestE then
                              (bestV := v; bestE := totE)
                            else ();
                            scanI (i + 1)
                          end
                    in
                      scanI j;
                      scanJ (j + 1)
                    end
                val () = scanJ (r + 1)
              in
                RealArray.update (outVals, r, !bestV);
                RealArray.update (outErrs, r, !bestE);
                selectR (r + 1)
              end
          val () = selectR 0
        in
          {vals = outVals, errs = outErrs}
        end

      val maxEvenR = maxOrder div 2
      val maxOddR = (maxOrder - 1) div 2
      val evenRes =
        if maxEvenR >= 1 then nevilleTable (evenY, evenNoise, maxEvenR)
        else {vals = RealArray.array (1, 0.0), errs = RealArray.array (1, 0.0)}
      val oddRes = nevilleTable (oddY, oddNoise, maxOddR)

      val derivs = RealVector.tabulate (maxOrder, fn idx0 =>
        let
          val order = idx0 + 1
          val fac = factorial order
        in
          if (order mod 2) = 1 then
            fac * RealArray.sub (#vals oddRes, order div 2)
          else
            fac * RealArray.sub (#vals evenRes, order div 2)
        end)
      val errors = RealVector.tabulate (maxOrder, fn idx0 =>
        let
          val order = idx0 + 1
          val fac = factorial order
        in
          if (order mod 2) = 1 then
            fac * RealArray.sub (#errs oddRes, order div 2)
          else
            fac * RealArray.sub (#errs evenRes, order div 2)
        end)
    in
      {derivs = derivs, errors = errors, evaluations = 2 * mPairs + 1}
    end

  (* ---- Richardson-extrapolated 1st & 2nd derivatives (Ridders-style) ---- *)

  fun deriv1d {f : real -> real, x : real, step : real option, order : int} : scalar_deriv =
    let
      val whereName = "NumDiff.deriv1d"
      val x0 = checkFinite (whereName, x)
      val hOpt = checkStepOpt (whereName, step)
      val () =
        if order <> 1 andalso order <> 2 then
          MathError.raiseError (MathError.Domain, whereName, "order must be 1 or 2")
        else ()
      val evals = ref 0
      fun evalAt z =
        let val v = checkFinite (whereName, f z)
        in evals := !evals + 1; v end
      val scale = Real.max (Real.abs x0, 1.0)
      val h0 =
        case hOpt of
          SOME h => h
        | NONE =>
            if order = 1 then 1.0e~4 * scale else 1.0e~3 * scale
      val fx0 = if order = 2 then evalAt x0 else 0.0
      fun rawDiff h =
        let
          val fp = evalAt (x0 + h)
          val fm = evalAt (x0 - h)
        in
          if order = 1 then (fp - fm) / (2.0 * h)
          else ((fp - fx0) + (fm - fx0)) / (h * h)
        end
      (* 4-level Neville/Richardson table with step factor 2.0 (O(h^2) -> O(h^4) -> O(h^6) -> O(h^8)) *)
      val levels = 4
      val tab = RealArray.array (levels * levels, 0.0)
      val bestV = ref 0.0
      val bestE = ref oflow
      fun runLevel (i, h) =
        if i >= levels then ()
        else
          let
            val d0 = rawDiff h
            val () = RealArray.update (tab, i * levels, d0)
            val () = if i = 0 then bestV := d0 else ()
            fun extrap (j, fac) =
              if j > i then ()
              else
                let
                  val tCur = RealArray.sub (tab, i * levels + j - 1)
                  val tPrev = RealArray.sub (tab, (i - 1) * levels + j - 1)
                  val v = (fac * tCur - tPrev) / (fac - 1.0)
                  val () = RealArray.update (tab, i * levels + j, v)
                  val err = Real.max (Real.abs (v - tCur), Real.abs (v - tPrev))
                  val roundFloor =
                    if order = 1 then 4.0 * epsMach * Real.max (1.0, Real.abs v) / h
                    else 8.0 * epsMach * Real.max (1.0, Real.abs v) / (h * h)
                  val tot = err + roundFloor
                in
                  if Real.isFinite v andalso tot < !bestE then
                    (bestV := v; bestE := tot)
                  else ();
                  extrap (j + 1, fac * 4.0)
                end
          in
            extrap (1, 4.0);
            runLevel (i + 1, 0.5 * h)
          end
      val () = runLevel (0, h0)
    in
      {value = !bestV, absError = !bestE, evaluations = !evals}
    end

  (* ---- Multivariate Richardson gradient, Jacobian, and Hessian ---- *)

  fun perturb (x : RealVector.vector, j : int, delta : real) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn i =>
      if i = j then RealVector.sub (x, i) + delta else RealVector.sub (x, i))

  fun perturb2 (x : RealVector.vector, i1 : int, d1 : real, i2 : int, d2 : real) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn k =>
      if k = i1 then RealVector.sub (x, k) + d1
      else if k = i2 then RealVector.sub (x, k) + d2
      else RealVector.sub (x, k))

  fun gradient {f : RealVector.vector -> real, x : RealVector.vector, step : real option} : grad_result =
    let
      val whereName = "NumDiff.gradient"
      val n = RealVector.length x
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "input vector x must be non-empty")
        else checkFiniteVec (whereName, x)
      val hOpt = checkStepOpt (whereName, step)
      val evals = ref 0
      fun evalF v =
        let val y = checkFinite (whereName, f v)
        in evals := !evals + 1; y end
      val gArr = RealArray.array (n, 0.0)
      val eArr = RealArray.array (n, 0.0)
      fun coord j =
        if j >= n then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val h1 =
              case hOpt of
                SOME h => h
              | NONE => 1.0e~4 * Real.max (Real.abs xj, 1.0)
            val h2 = 0.5 * h1
            val d1 = (evalF (perturb (x, j, h1)) - evalF (perturb (x, j, ~h1))) / (2.0 * h1)
            val d2 = (evalF (perturb (x, j, h2)) - evalF (perturb (x, j, ~h2))) / (2.0 * h2)
            val rich = (4.0 * d2 - d1) / 3.0
            val err = Real.abs (rich - d2) + 4.0 * epsMach * Real.max (1.0, Real.abs rich) / h2
          in
            RealArray.update (gArr, j, rich);
            RealArray.update (eArr, j, err);
            coord (j + 1)
          end
      val () = coord 0
    in
      {value = RealArray.vector gArr, absError = RealArray.vector eArr, evaluations = !evals}
    end

  fun jacobian {f : RealVector.vector -> RealVector.vector, x : RealVector.vector, step : real option} : matrix_deriv =
    let
      val whereName = "NumDiff.jacobian"
      val n = RealVector.length x
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "input vector x must be non-empty")
        else checkFiniteVec (whereName, x)
      val hOpt = checkStepOpt (whereName, step)
      val evals = ref 0
      val fx0 = f x
      val () = evals := 1
      val m = RealVector.length fx0
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, whereName, "output vector must be non-empty")
        else checkFiniteVec (whereName, fx0)
      fun evalF v =
        let
          val y = f v
          val () = evals := !evals + 1
        in
          if RealVector.length y <> m then
            MathError.raiseError (MathError.DimensionMismatch, whereName, "inconsistent output vector length")
          else (checkFiniteVec (whereName, y); y)
        end

      val jMat = RealArray.array (m * n, 0.0)
      val eMat = RealArray.array (m * n, 0.0)
      fun col j =
        if j >= n then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val h1 =
              case hOpt of
                SOME h => h
              | NONE => 1.0e~4 * Real.max (Real.abs xj, 1.0)
            val h2 = 0.5 * h1
            val fp1 = evalF (perturb (x, j, h1))
            val fm1 = evalF (perturb (x, j, ~h1))
            val fp2 = evalF (perturb (x, j, h2))
            val fm2 = evalF (perturb (x, j, ~h2))
            val inv2h1 = 0.5 / h1
            val inv2h2 = 0.5 / h2
            fun fillRows i =
              if i >= m then ()
              else
                let
                  val d1 = (RealVector.sub (fp1, i) - RealVector.sub (fm1, i)) * inv2h1
                  val d2 = (RealVector.sub (fp2, i) - RealVector.sub (fm2, i)) * inv2h2
                  val rich = (4.0 * d2 - d1) / 3.0
                  val err = Real.abs (rich - d2) + 4.0 * epsMach * Real.max (1.0, Real.abs rich) / h2
                in
                  RealArray.update (jMat, i * n + j, rich);
                  RealArray.update (eMat, i * n + j, err);
                  fillRows (i + 1)
                end
          in
            fillRows 0;
            col (j + 1)
          end
      val () = col 0
      val valRows = Vector.tabulate (m, fn i =>
        RealVector.tabulate (n, fn j => RealArray.sub (jMat, i * n + j)))
      val errRows = Vector.tabulate (m, fn i =>
        RealVector.tabulate (n, fn j => RealArray.sub (eMat, i * n + j)))
    in
      {value = valRows, absError = errRows, evaluations = !evals}
    end

  fun hessian {f : RealVector.vector -> real, x : RealVector.vector, step : real option} : matrix_deriv =
    let
      val whereName = "NumDiff.hessian"
      val n = RealVector.length x
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "input vector x must be non-empty")
        else checkFiniteVec (whereName, x)
      val hOpt = checkStepOpt (whereName, step)
      val evals = ref 0
      fun evalF v =
        let val y = checkFinite (whereName, f v)
        in evals := !evals + 1; y end
      val fx0 = evalF x
      val hSteps = RealVector.tabulate (n, fn i =>
        case hOpt of
          SOME h => h
        | NONE => 2.0e~3 * Real.max (Real.abs (RealVector.sub (x, i)), 1.0))

      val hMat = RealArray.array (n * n, 0.0)
      val eMat = RealArray.array (n * n, 0.0)

      (* Diagonal entries with Richardson extrapolation (h and h/2) *)
      fun diag i =
        if i >= n then ()
        else
          let
            val h1 = RealVector.sub (hSteps, i)
            val h2 = 0.5 * h1
            val fp1 = evalF (perturb (x, i, h1))
            val fm1 = evalF (perturb (x, i, ~h1))
            val fp2 = evalF (perturb (x, i, h2))
            val fm2 = evalF (perturb (x, i, ~h2))
            val d1 = ((fp1 - fx0) + (fm1 - fx0)) / (h1 * h1)
            val d2 = ((fp2 - fx0) + (fm2 - fx0)) / (h2 * h2)
            val rich = (4.0 * d2 - d1) / 3.0
            val err = Real.abs (rich - d2) + 8.0 * epsMach * Real.max (1.0, Real.abs fx0) / (h2 * h2)
          in
            RealArray.update (hMat, i * n + i, rich);
            RealArray.update (eMat, i * n + i, err);
            diag (i + 1)
          end
      val () = diag 0

      (* Symmetric off-diagonal entries with Richardson extrapolation *)
      fun offI i =
        if i >= n then ()
        else
          let
            val hi1 = RealVector.sub (hSteps, i)
            val hi2 = 0.5 * hi1
            fun offJ j =
              if j >= n then ()
              else
                let
                  val hj1 = RealVector.sub (hSteps, j)
                  val hj2 = 0.5 * hj1
                  val fpp1 = evalF (perturb2 (x, i, hi1, j, hj1))
                  val fpm1 = evalF (perturb2 (x, i, hi1, j, ~hj1))
                  val fmp1 = evalF (perturb2 (x, i, ~hi1, j, hj1))
                  val fmm1 = evalF (perturb2 (x, i, ~hi1, j, ~hj1))
                  val d1 = ((fpp1 - fpm1) - (fmp1 - fmm1)) / (4.0 * hi1 * hj1)

                  val fpp2 = evalF (perturb2 (x, i, hi2, j, hj2))
                  val fpm2 = evalF (perturb2 (x, i, hi2, j, ~hj2))
                  val fmp2 = evalF (perturb2 (x, i, ~hi2, j, hj2))
                  val fmm2 = evalF (perturb2 (x, i, ~hi2, j, ~hj2))
                  val d2 = ((fpp2 - fpm2) - (fmp2 - fmm2)) / (4.0 * hi2 * hj2)

                  val rich = (4.0 * d2 - d1) / 3.0
                  val err = Real.abs (rich - d2) + 8.0 * epsMach * Real.max (1.0, Real.abs fx0) / (hi2 * hj2)
                in
                  RealArray.update (hMat, i * n + j, rich);
                  RealArray.update (hMat, j * n + i, rich);
                  RealArray.update (eMat, i * n + j, err);
                  RealArray.update (eMat, j * n + i, err);
                  offJ (j + 1)
                end
          in
            offJ (i + 1);
            offI (i + 1)
          end
      val () = offI 0

      val valRows = Vector.tabulate (n, fn i =>
        RealVector.tabulate (n, fn j => RealArray.sub (hMat, i * n + j)))
      val errRows = Vector.tabulate (n, fn i =>
        RealVector.tabulate (n, fn j => RealArray.sub (eMat, i * n + j)))
    in
      {value = valRows, absError = errRows, evaluations = !evals}
    end

  (* ---- Complex-step derivative ---- *)

  fun complexStepDeriv {f : Complex.t -> Complex.t, x : real, step : real option} : real =
    let
      val whereName = "NumDiff.complexStepDeriv"
      val x0 = checkFinite (whereName, x)
      val h =
        case checkStepOpt (whereName, step) of
          SOME hv => hv
        | NONE => 1.0e~30 * Real.max (Real.abs x0, 1.0)
      val res = f (Complex.rect (x0, h))
    in
      if Complex.isFinite res then
        let val d = #im res / h
        in checkFinite (whereName, d) end
      else
        MathError.raiseError (MathError.Domain, whereName, "function returned non-finite complex value")
    end

  (* ---- Savitzky-Golay weights and filtering (Householder QR) ---- *)

  fun savitzkyGolayWeights {nodes : RealVector.vector, evalAt : real,
                            polyOrder : int, derivOrder : int} : RealVector.vector =
    let
      val whereName = "NumDiff.savitzkyGolayWeights"
      val m = RealVector.length nodes
      val xStar = checkFinite (whereName, evalAt)
      val () =
        if m = 0 then
          MathError.raiseError (MathError.Domain, whereName, "nodes vector must be non-empty")
        else checkFiniteVec (whereName, nodes)
      val () =
        if polyOrder < 0 orelse derivOrder < 0 orelse derivOrder > polyOrder orelse polyOrder >= m then
          MathError.raiseError (MathError.Domain, whereName,
            "requires 0 <= derivOrder <= polyOrder < length nodes")
        else ()
      val p = polyOrder + 1
      (* Shift and scale nodes t_j = (nodes[j] - xStar) / s *)
      val scale =
        RealVector.foldl (fn (xj, acc) => Real.max (acc, Real.abs (xj - xStar))) 0.0 nodes
      val () =
        if polyOrder > 0 andalso Real.== (scale, 0.0) then
          MathError.raiseError (MathError.Singular, whereName, "nodes are coincident")
        else ()
      val s = if Real.== (scale, 0.0) then 1.0 else scale

      (* Build Vandermonde V (m x p) with V[j, k] = t_j^k *)
      val vMat = RealArray.array (m * p, 0.0)
      fun fillV j =
        if j >= m then ()
        else
          let
            val tj = (RealVector.sub (nodes, j) - xStar) / s
            fun fillK (k, pw) =
              if k >= p then ()
              else
                (RealArray.update (vMat, j * p + k, pw);
                 fillK (k + 1, pw * tj))
          in
            fillK (0, 1.0);
            fillV (j + 1)
          end
      val () = fillV 0

      (* Thin Householder QR: V = Q * R where Q is m x m (accumulated) or store Householder vectors *)
      val houseV = Array.tabulate (p, fn _ => RealArray.array (m, 0.0))
      val houseBeta = RealArray.array (p, 0.0)
      fun qrCol k =
        if k >= p then ()
        else
          let
            fun maxCol (i, best) =
              if i >= m then best
              else maxCol (i + 1, Real.max (best, Real.abs (RealArray.sub (vMat, i * p + k))))
            val sm = maxCol (k, 0.0)
          in
            if Real.== (sm, 0.0) then
              MathError.raiseError (MathError.Singular, whereName, "rank-deficient Vandermonde matrix")
            else
              let
                val inv = 1.0 / sm
                val vk = Array.sub (houseV, k)
                fun ss (i, acc) =
                  if i >= m then acc
                  else
                    let val u = RealArray.sub (vMat, i * p + k) * inv
                    in RealArray.update (vk, i, u); ss (i + 1, acc + u * u) end
                val nrm = Math.sqrt (ss (k, 0.0))
                val v0 = RealArray.sub (vk, k)
                val alpha = if v0 >= 0.0 then ~nrm else nrm
                val () = RealArray.update (vk, k, v0 - alpha)
                fun vSq (i, acc) =
                  if i >= m then acc
                  else let val vi = RealArray.sub (vk, i) in vSq (i + 1, acc + vi * vi) end
                val vtv = vSq (k, 0.0)
                val beta = if Real.== (vtv, 0.0) then 0.0 else 2.0 / vtv
                val () = RealArray.update (houseBeta, k, beta)
                fun applyCols j =
                  if j >= p then ()
                  else
                    let
                      fun dot (i, acc) =
                        if i >= m then acc
                        else dot (i + 1, acc + RealArray.sub (vk, i) * RealArray.sub (vMat, i * p + j))
                      val tau = beta * dot (k, 0.0)
                      fun upd i =
                        if i >= m then ()
                        else
                          (RealArray.update (vMat, i * p + j,
                             RealArray.sub (vMat, i * p + j) - tau * RealArray.sub (vk, i));
                           upd (i + 1))
                    in
                      upd k;
                      applyCols (j + 1)
                    end
              in
                applyCols k;
                qrCol (k + 1)
              end
          end
      val () = qrCol 0

      (* Solve R^T * z = (derivOrder! / s^derivOrder) * e_{derivOrder} *)
      val z = RealArray.array (m, 0.0)
      val rhsScale = factorial derivOrder / Math.pow (s, Real.fromInt derivOrder)
      fun fwdSub k =
        if k >= p then ()
        else
          let
            val rkk = RealArray.sub (vMat, k * p + k)
            val () =
              if Real.abs rkk <= 1.0e~14 then
                MathError.raiseError (MathError.Singular, whereName, "singular Vandermonde system")
              else ()
            fun dot (j, acc) =
              if j >= k then acc
              else dot (j + 1, acc + RealArray.sub (vMat, j * p + k) * RealArray.sub (z, j))
            val b = if k = derivOrder then rhsScale else 0.0
          in
            RealArray.update (z, k, (b - dot (0, 0.0)) / rkk);
            fwdSub (k + 1)
          end
      val () = fwdSub 0

      (* Apply w = Q * z = H_0 * H_1 * ... * H_{p-1} * z *)
      fun applyQ k =
        if k < 0 then ()
        else
          let
            val vk = Array.sub (houseV, k)
            val beta = RealArray.sub (houseBeta, k)
            fun dot (i, acc) =
              if i >= m then acc
              else dot (i + 1, acc + RealArray.sub (vk, i) * RealArray.sub (z, i))
            val tau = beta * dot (k, 0.0)
            fun upd i =
              if i >= m then ()
              else
                (RealArray.update (z, i, RealArray.sub (z, i) - tau * RealArray.sub (vk, i));
                 upd (i + 1))
          in
            upd k;
            applyQ (k - 1)
          end
      val () = applyQ (p - 1)
    in
      RealArray.vector z
    end

  fun savitzkyGolay {ys : RealVector.vector, windowLength : int,
                     polyOrder : int, derivOrder : int, delta : real} : RealVector.vector =
    let
      val whereName = "NumDiff.savitzkyGolay"
      val n = RealVector.length ys
      val d0 = checkFinite (whereName, delta)
      val () = checkFiniteVec (whereName, ys)
      val () =
        if windowLength < 1 orelse (windowLength mod 2) = 0 orelse windowLength > n then
          MathError.raiseError (MathError.Domain, whereName,
            "windowLength must be an odd integer in [1, length ys]")
        else if d0 <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "delta must be positive")
        else if polyOrder < 0 orelse derivOrder < 0 orelse derivOrder > polyOrder orelse polyOrder >= windowLength then
          MathError.raiseError (MathError.Domain, whereName,
            "requires 0 <= derivOrder <= polyOrder < windowLength")
        else ()
      val half = windowLength div 2
      val baseNodes = RealVector.tabulate (windowLength, fn j => Real.fromInt j * d0)
      val centerW = savitzkyGolayWeights {
        nodes = baseNodes,
        evalAt = Real.fromInt half * d0,
        polyOrder = polyOrder,
        derivOrder = derivOrder
      }
      val leftWs = Vector.tabulate (half, fn i =>
        savitzkyGolayWeights {
          nodes = baseNodes,
          evalAt = Real.fromInt i * d0,
          polyOrder = polyOrder,
          derivOrder = derivOrder
        })
      val rightWs = Vector.tabulate (half, fn k =>
        savitzkyGolayWeights {
          nodes = baseNodes,
          evalAt = Real.fromInt (half + 1 + k) * d0,
          polyOrder = polyOrder,
          derivOrder = derivOrder
        })
      fun applyWin (w : RealVector.vector, start : int) : real =
        let
          fun loop (j, acc) =
            if j >= windowLength then acc
            else loop (j + 1, acc + RealVector.sub (w, j) * RealVector.sub (ys, start + j))
        in
          loop (0, 0.0)
        end
    in
      RealVector.tabulate (n, fn i =>
        if i < half then
          applyWin (Vector.sub (leftWs, i), 0)
        else if i >= n - half then
          applyWin (Vector.sub (rightWs, i - (n - half)), n - windowLength)
        else
          applyWin (centerW, i - half))
    end

  fun savitzkyGolayNonUniform {xs : RealVector.vector, ys : RealVector.vector,
                               windowLength : int, polyOrder : int, derivOrder : int} : RealVector.vector =
    let
      val whereName = "NumDiff.savitzkyGolayNonUniform"
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "xs and ys must have equal length")
        else if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "input vectors must be non-empty")
        else
          (checkFiniteVec (whereName, xs); checkFiniteVec (whereName, ys))
      val () =
        if windowLength < 1 orelse (windowLength mod 2) = 0 orelse windowLength > n then
          MathError.raiseError (MathError.Domain, whereName,
            "windowLength must be an odd integer in [1, length xs]")
        else if polyOrder < 0 orelse derivOrder < 0 orelse derivOrder > polyOrder orelse polyOrder >= windowLength then
          MathError.raiseError (MathError.Domain, whereName,
            "requires 0 <= derivOrder <= polyOrder < windowLength")
        else ()
      val () =
        if n >= 2 then
          let
            val asc = RealVector.sub (xs, 1) > RealVector.sub (xs, 0)
            fun checkMono i =
              if i >= n then ()
              else
                let
                  val a = RealVector.sub (xs, i - 1)
                  val b = RealVector.sub (xs, i)
                in
                  if (asc andalso b > a) orelse (not asc andalso b < a) then checkMono (i + 1)
                  else MathError.raiseError (MathError.Domain, whereName, "xs must be strictly monotonic")
                end
          in
            checkMono 1
          end
        else ()
      val half = windowLength div 2
    in
      RealVector.tabulate (n, fn i =>
        let
          val start =
            if i < half then 0
            else if i >= n - half then n - windowLength
            else i - half
          val winX = RealVector.tabulate (windowLength, fn j => RealVector.sub (xs, start + j))
          val w = savitzkyGolayWeights {
            nodes = winX,
            evalAt = RealVector.sub (xs, i),
            polyOrder = polyOrder,
            derivOrder = derivOrder
          }
          fun dot (j, acc) =
            if j >= windowLength then acc
            else dot (j + 1, acc + RealVector.sub (w, j) * RealVector.sub (ys, start + j))
        in
          dot (0, 0.0)
        end)
    end
end
