(* 1D QUADPACK adaptive quadrature (QAGS, QAGI, QAGP, QAWO, QAWF, QAWC, QAWS),
   Golub-Welsch Gaussian/Clenshaw-Curtis/tanh-sinh and tabular rules (trapz,
   simpson, Gill-Miller d01ga), iterated 2D/3D quadrature, Genz-Malik degree-7
   adaptive cubature (d01fc), Smolyak sparse grids (d01es), and explicit-RNG
   Monte Carlo / QMC integration (d01gb, d01xb).

   Implements: INTEGRATE *)
structure Integrate :> INTEGRATE =
struct
  datatype bound =
      Finite of real
    | NegInf
    | PosInf

  datatype osc_weight =
      CosWeight
    | SinWeight

  datatype sparse_rule =
      NestedClenshawCurtis
    | KronrodPatterson

  type quad_opts = {
    absTol : real,
    relTol : real,
    maxSubdivisions : int
  }

  type quad_result = {
    value : real,
    absError : real,
    evaluations : int,
    converged : bool
  }

  type cubature_opts = {
    absTol : real,
    relTol : real,
    maxEval : int
  }

  type mc_result = {
    value : real,
    absError : real,
    evaluations : int,
    rng : Random.gen
  }

  val defaultQuadOpts : quad_opts = {
    absTol = 1.0e~10,
    relTol = 1.0e~10,
    maxSubdivisions = 100
  }

  val defaultCubatureOpts : cubature_opts = {
    absTol = 1.0e~8,
    relTol = 1.0e~8,
    maxEval = 100000
  }

  val epsMach = FloatConst.machineEps
  val uflow = FloatConst.minNormalPos
  val oflow = FloatConst.maxFinite
  val pi = FloatConst.pi

  (* 21-point Gauss-Kronrod (G10-K21) non-negative abscissae and weights on [-1, 1].
     Odd indices (1, 3, 5, 7, 9) are the positive 10-point Gauss nodes. *)
  val xgk : real vector = Vector.fromList [
    0.0,
    0.148874338981631211,
    0.294392862701460198,
    0.433395394129247191,
    0.562757134668604683,
    0.679409568299024406,
    0.780817726586416897,
    0.865063366688984511,
    0.930157491355708226,
    0.973906528517171720,
    0.995657163025808081
  ]

  val wgk : real vector = Vector.fromList [
    0.149445554002916906,
    0.147739104901338491,
    0.142775938577060081,
    0.134709217311473326,
    0.123491976262065851,
    0.109387158802297642,
    0.0931254545836976055,
    0.0750396748109199528,
    0.0547558965743519960,
    0.0325581623079647275,
    0.0116946388673718743
  ]

  (* Positive 10-point Gauss weights corresponding to xgk[1, 3, 5, 7, 9]. *)
  val wg : real vector = Vector.fromList [
    0.295524224714752870,
    0.269266719309996355,
    0.219086362515982044,
    0.149451349150580593,
    0.0666713443086881376
  ]

  (* Precomputed cos(m * pi / 24) for m = 0..47 (25-point Clenshaw-Curtis modified moments). *)
  val cosTab48 : RealVector.vector =
    RealVector.tabulate (48, fn m => Math.cos (Real.fromInt m * pi / 24.0))

  fun cosPi24 (m : int) : real =
    RealVector.sub (cosTab48, m mod 48)

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite real value")

  fun checkFiniteVec (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")

  fun evalFiniteNamed (whereName : string, g : real -> real, x : real) : real =
    let val y = g x
    in
      if Real.isFinite y then y
      else MathError.raiseError (MathError.Domain, whereName, "integrand returned non-finite value")
    end

  fun evalFinite (g : real -> real, x : real) : real =
    evalFiniteNamed ("Integrate.quad", g, x)

  fun validateQuadOptsNamed (whereName : string, {absTol, relTol, maxSubdivisions} : quad_opts) : unit =
    if not (Real.isFinite absTol) orelse absTol < 0.0
       orelse not (Real.isFinite relTol) orelse relTol < 0.0
       orelse maxSubdivisions <= 0 then
      MathError.raiseError (MathError.Domain, whereName, "invalid quadrature options")
    else ()

  fun validateQuadOpts opts = validateQuadOptsNamed ("Integrate.quad", opts)

  (* ---- Local 21-point Gauss-Kronrod rule ---- *)

  fun gk21Named (whereName : string, g : real -> real, a : real, b : real) =
    let
      val center = 0.5 * a + 0.5 * b
      val halfLen = 0.5 * b - 0.5 * a
      val dHalfLen = Real.abs halfLen
      val fc = evalFiniteNamed (whereName, g, center)
      val fv1 = Array.array (11, 0.0)
      val fv2 = Array.array (11, 0.0)
      fun sample (j, resk, resabs, resg) =
        if j > 10 then (resk, resabs, resg)
        else
          let
            val absc = halfLen * Vector.sub (xgk, j)
            val f1 = evalFiniteNamed (whereName, g, center - absc)
            val f2 = evalFiniteNamed (whereName, g, center + absc)
            val () = Array.update (fv1, j, f1)
            val () = Array.update (fv2, j, f2)
            val fsum = f1 + f2
            val w = Vector.sub (wgk, j)
            val resk' = resk + w * fsum
            val resabs' = resabs + w * (Real.abs f1 + Real.abs f2)
            val resg' =
              if (j mod 2) = 1 then
                resg + Vector.sub (wg, (j - 1) div 2) * fsum
              else
                resg
          in
            sample (j + 1, resk', resabs', resg')
          end
      val w0 = Vector.sub (wgk, 0)
      val (resk, resabs0, resg) = sample (1, w0 * fc, w0 * Real.abs fc, 0.0)
      val resmean = 0.5 * resk
      fun calcAsc (j, acc) =
        if j > 10 then acc
        else
          let
            val w = Vector.sub (wgk, j)
            val d1 = Real.abs (Array.sub (fv1, j) - resmean)
            val d2 = Real.abs (Array.sub (fv2, j) - resmean)
          in
            calcAsc (j + 1, acc + w * (d1 + d2))
          end
      val resasc0 = calcAsc (1, w0 * Real.abs (fc - resmean))
      val result = resk * halfLen
      val resabs = resabs0 * dHalfLen
      val resasc = resasc0 * dHalfLen
      val err0 = Real.abs ((resk - resg) * halfLen)
      val err1 =
        if not (Real.== (resasc, 0.0)) andalso not (Real.== (err0, 0.0)) then
          resasc * Real.min (1.0, Math.pow (200.0 * err0 / resasc, 1.5))
        else
          err0
      val err2 =
        if resabs > uflow / (50.0 * epsMach) then
          Real.max (err1, 50.0 * epsMach * resabs)
        else
          err1
    in
      {value = result, absError = err2, resabs = resabs, resasc = resasc}
    end

  fun gk21 (g, a, b) = gk21Named ("Integrate.quad", g, a, b)

  (* ---- Wynn's epsilon algorithm (QUADPACK dqelg) ---- *)

  fun wynnEpsilon (epstab : real array, nRef : int ref, res3la : real array, nCallsRef : int ref) : real * real =
    let
      val nCalls = !nCallsRef + 1
      val () = nCallsRef := nCalls
      val n = !nRef
    in
      if n < 2 then
        (Array.sub (epstab, n), oflow)
      else
        let
          val () = Array.update (epstab, n + 2, Array.sub (epstab, n))
          val newElm = n div 2
          val () = Array.update (epstab, n, oflow)
          val num = n + 1
          val k1 = ref n
          val bestRes = ref (Array.sub (epstab, n + 2))
          val absErr = ref oflow
          val limExp = 50
          fun outer i =
            if i > newElm then ()
            else
              let
                val k2 = !k1 - 1
                val k3 = !k1 - 2
                val resCur = Array.sub (epstab, !k1 + 2)
                val e0 = Array.sub (epstab, k3)
                val e1 = Array.sub (epstab, k2)
                val e2 = resCur
                val e1Abs = Real.abs e1
                val delta2 = e2 - e1
                val err2 = Real.abs delta2
                val tol2 = Real.max (Real.abs e2, e1Abs) * epsMach
                val delta3 = e1 - e0
                val err3 = Real.abs delta3
                val tol3 = Real.max (e1Abs, Real.abs e0) * epsMach
              in
                if err2 <= tol2 andalso err3 <= tol3 then
                  (bestRes := resCur;
                   absErr := Real.max (err2 + err3, 5.0 * epsMach * Real.abs resCur))
                else
                  let
                    val e3 = Array.sub (epstab, !k1)
                    val () = Array.update (epstab, !k1, e1)
                    val delta1 = e1 - e3
                    val err1 = Real.abs delta1
                    val tol1 = Real.max (e1Abs, Real.abs e3) * epsMach
                  in
                    if err1 <= tol1 orelse err2 <= tol2 orelse err3 <= tol3 then
                      nRef := i + i - 2
                    else
                      let
                        val ss = 1.0 / delta1 + 1.0 / delta2 - 1.0 / delta3
                        val epsInf = Real.abs (ss * e1)
                      in
                        if epsInf <= 1.0e~4 then
                          nRef := i + i - 2
                        else
                          let
                            val resNext = e1 + 1.0 / ss
                            val () = Array.update (epstab, !k1, resNext)
                            val () = k1 := !k1 - 2
                            val errNow = err2 + Real.abs (resNext - e2) + err3
                          in
                            if errNow <= !absErr then
                              (absErr := errNow; bestRes := resNext)
                            else ();
                            outer (i + 1)
                          end
                      end
                  end
              end
          val () = outer 1
          val nCur = !nRef
          val () =
            if nCur = limExp then
              nRef := 2 * (limExp div 2) - 1
            else ()
          val ib = if (num mod 2) = 1 then 1 else 2
          fun shift (i, j) =
            if j > newElm + 1 then ()
            else
              (Array.update (epstab, i, Array.sub (epstab, i + 2));
               shift (i + 2, j + 1))
          val () = if nCur >= 0 then shift (ib - 1, 1) else ()
          val nFin = !nRef
          val () =
            if num <> nFin + 1 then
              let
                val idx = num - nFin - 1
                fun copyShift (i, j) =
                  if j > nFin + 1 then ()
                  else
                    (Array.update (epstab, j - 1, Array.sub (epstab, i));
                     copyShift (i + 1, j + 1))
              in
                copyShift (idx, 1)
              end
            else ()
          val result = !bestRes
          val errFinal =
            if nCalls < 4 then
              (Array.update (res3la, nCalls - 1, result); oflow)
            else
              let
                val err3 =
                  Real.abs (result - Array.sub (res3la, 2))
                  + Real.abs (result - Array.sub (res3la, 1))
                  + Real.abs (result - Array.sub (res3la, 0))
              in
                Array.update (res3la, 0, Array.sub (res3la, 1));
                Array.update (res3la, 1, Array.sub (res3la, 2));
                Array.update (res3la, 2, result);
                Real.max (err3, 5.0 * epsMach * Real.abs result)
              end
        in
          (result, Real.max (errFinal, 5.0 * epsMach * Real.abs result))
        end
    end

  (* ---- Generic adaptive bisection driver with Wynn extrapolation (supports initial panels) ---- *)

  fun adaptivePanelsCore (
      panels : (real * real) vector,
      localRule : real * real -> {value : real, absError : real, resasc : real, evals : int},
      splitPoint : real * real -> real,
      absTol : real,
      relTol : real,
      maxSub : int,
      useWynn : bool
    ) : quad_result =
    let
      val initCount = Vector.length panels
      val cap = Int.max (initCount, maxSub)
      val alist = Array.array (cap, 0.0)
      val blist = Array.array (cap, 0.0)
      val rlist = Array.array (cap, 0.0)
      val elist = Array.array (cap, 0.0)
      val level = Array.array (cap, 0)
      val noSplit = Array.array (cap, false)

      val evals = ref 0
      val area = ref 0.0
      val errSum = ref 0.0
      val spanTotal = ref 0.0
      val anyBadAsc = ref false

      fun initPanels i =
        if i >= initCount then ()
        else
          let
            val (ai, bi) = Vector.sub (panels, i)
            val q = localRule (ai, bi)
          in
            Array.update (alist, i, ai);
            Array.update (blist, i, bi);
            Array.update (rlist, i, #value q);
            Array.update (elist, i, #absError q);
            Array.update (level, i, 0);
            evals := !evals + #evals q;
            area := !area + #value q;
            errSum := !errSum + #absError q;
            spanTotal := !spanTotal + Real.abs (bi - ai);
            if Real.== (#absError q, #resasc q) andalso not (Real.== (#absError q, 0.0)) then
              anyBadAsc := true
            else ();
            initPanels (i + 1)
          end
      val () = initPanels 0
      val tol0 = Real.max (absTol, relTol * Real.abs (!area))
    in
      if Real.== (!errSum, 0.0)
         orelse (!errSum <= tol0 andalso (initCount > 1 orelse not (!anyBadAsc))) then
        {value = !area, absError = !errSum, evaluations = !evals, converged = true}
      else if cap <= initCount then
        {value = !area, absError = !errSum, evaluations = !evals, converged = !errSum <= tol0}
      else
        let
          val nIntervals = ref initCount
          val maxLevel = ref 0
          val nrmax = ref 0

          val epstab = Array.array (54, 0.0)
          val res3la = Array.array (3, 0.0)
          val epsN = ref 0
          val epsCalls = ref 0
          val () = Array.update (epstab, 0, !area)
          val resEps = ref (!area)
          val errEps = ref oflow
          (* Track sequence contraction to reject anti-limit false convergence on non-integrable singularities *)
          val prevWynnArea = ref (!area)
          val prevWynnDiff = ref oflow
          val prevWynnErrSum = ref (!errSum)
          val wynnContracting = ref false

          val small = 0.375 * (!spanTotal)
          val done = ref false
          val finalVal = ref (!area)
          val finalErr = ref (!errSum)
          val conv = ref false

          fun pickMaxInterval () : int =
            let
              val m = !nIntervals
              fun scan (i, bestIdx, bestErr) =
                if i >= m then bestIdx
                else if Array.sub (noSplit, i) then scan (i + 1, bestIdx, bestErr)
                else
                  let val e = Array.sub (elist, i)
                  in
                    if e > bestErr then scan (i + 1, i, e)
                    else scan (i + 1, bestIdx, bestErr)
                  end
            in
              scan (0, ~1, ~1.0)
            end

          fun exactTotals () : real * real =
            let
              val m = !nIntervals
              fun lp (i, s, c, eSum) =
                if i >= m then (s + c, eSum)
                else
                  let
                    val v = Array.sub (rlist, i)
                    val t = s + v
                    val c' =
                      if Real.abs s >= Real.abs v then c + ((s - t) + v)
                      else c + ((v - t) + s)
                  in
                    lp (i + 1, t, c', eSum + Array.sub (elist, i))
                  end
            in
              lp (0, 0.0, 0.0, 0.0)
            end

          fun finish () =
            let
              val (areaExact, errExact) = exactTotals ()
              val tolA = Real.max (absTol, relTol * Real.abs areaExact)
              val tolE = Real.max (absTol, relTol * Real.abs (!resEps))
            in
              done := true;
              if useWynn andalso !wynnContracting andalso !epsCalls >= 3 andalso !errEps < errExact then
                (finalVal := !resEps; finalErr := !errEps; conv := (!errEps <= tolE))
              else
                (finalVal := areaExact; finalErr := errExact; conv := (errExact <= tolA))
            end

          fun step () =
            if !done then ()
            else if !nIntervals >= cap then
              finish ()
            else
              let
                val idx = pickMaxInterval ()
              in
                if idx < 0 then finish ()
                else
                  let
                    val a1 = Array.sub (alist, idx)
                    val b2 = Array.sub (blist, idx)
                    val mid = splitPoint (a1, b2)
                    val width = Real.abs (b2 - a1)
                    val minWidth = 100.0 * epsMach * Real.max (Real.abs a1, Real.abs b2)
                  in
                    if width <= minWidth orelse Real.== (mid, a1) orelse Real.== (mid, b2) then
                      (Array.update (noSplit, idx, true);
                       step ())
                    else
                      let
                        val q1 = localRule (a1, mid)
                        val q2 = localRule (mid, b2)
                        val () = evals := !evals + #evals q1 + #evals q2
                        val oldVal = Array.sub (rlist, idx)
                        val oldErr = Array.sub (elist, idx)
                        val oldLev = Array.sub (level, idx)
                        val newArea12 = #value q1 + #value q2
                        val newErr12 = #absError q1 + #absError q2
                        val () = area := !area + (newArea12 - oldVal)
                        val () = errSum := Real.max (0.0, !errSum + (newErr12 - oldErr))
                        val newLev = oldLev + 1
                        val newIdx = !nIntervals
                        val () = nIntervals := newIdx + 1

                        val () =
                          if #absError q2 > #absError q1 then
                            (Array.update (alist, idx, mid);
                             Array.update (blist, idx, b2);
                             Array.update (rlist, idx, #value q2);
                             Array.update (elist, idx, #absError q2);
                             Array.update (level, idx, newLev);
                             Array.update (alist, newIdx, a1);
                             Array.update (blist, newIdx, mid);
                             Array.update (rlist, newIdx, #value q1);
                             Array.update (elist, newIdx, #absError q1);
                             Array.update (level, newIdx, newLev))
                          else
                            (Array.update (alist, idx, a1);
                             Array.update (blist, idx, mid);
                             Array.update (rlist, idx, #value q1);
                             Array.update (elist, idx, #absError q1);
                             Array.update (level, idx, newLev);
                             Array.update (alist, newIdx, mid);
                             Array.update (blist, newIdx, b2);
                             Array.update (rlist, newIdx, #value q2);
                             Array.update (elist, newIdx, #absError q2);
                             Array.update (level, newIdx, newLev))

                        val errTol = Real.max (absTol, relTol * Real.abs (!area))
                      in
                        if !errSum <= errTol then
                          let
                            val (areaExact, errExact) = exactTotals ()
                            val errTolExact = Real.max (absTol, relTol * Real.abs areaExact)
                          in
                            area := areaExact;
                            errSum := errExact;
                            if errExact <= errTolExact then
                              (done := true;
                               finalVal := areaExact;
                               finalErr := errExact;
                               conv := true)
                            else
                              step ()
                          end
                        else if not useWynn then
                          step ()
                        else
                          let
                            fun pushWynn () =
                              let
                                val en = !epsN + 1
                                val curA = !area
                                val curDiff = Real.abs (curA - !prevWynnArea)
                                val curErrS = !errSum
                                val contracting =
                                  curDiff < 0.95 * (!prevWynnDiff)
                                  andalso curErrS <= 1.05 * (!prevWynnErrSum)
                              in
                                prevWynnArea := curA;
                                prevWynnDiff := curDiff;
                                prevWynnErrSum := curErrS;
                                wynnContracting := contracting;
                                if en < 50 then
                                  (epsN := en;
                                   Array.update (epstab, en, curA);
                                   if en >= 2 then
                                     let
                                       val (re, ae) = wynnEpsilon (epstab, epsN, res3la, epsCalls)
                                     in
                                       resEps := re;
                                       errEps := ae
                                     end
                                   else ())
                                else ()
                              end
                            val () =
                              if newLev > !maxLevel andalso !nIntervals >= 3 then
                                (maxLevel := newLev; pushWynn ())
                              else if width < small andalso oldLev = !maxLevel then
                                if !nrmax = 0 then (nrmax := 1; pushWynn ())
                                else nrmax := 0
                              else ()
                            val epsTol = Real.max (absTol, relTol * Real.abs (!resEps))
                          in
                            if !wynnContracting andalso !epsCalls >= 3
                               andalso !errEps <= epsTol andalso !errEps < 0.5 * !errSum then
                              (done := true;
                               finalVal := !resEps;
                               finalErr := !errEps;
                               conv := true)
                            else
                              step ()
                          end
                      end
                  end
              end
          val () = step ()
        in
          {value = !finalVal,
           absError = !finalErr,
           evaluations = !evals,
           converged = !conv}
        end
    end

  fun qagsCore (g : real -> real, a : real, b : real, absTol : real, relTol : real, maxSub : int) : quad_result =
    adaptivePanelsCore (
      Vector.fromList [(a, b)],
      fn (x, y) =>
        let val r = gk21 (g, x, y)
        in {value = #value r, absError = #absError r, resasc = #resasc r, evals = 21} end,
      fn (x, y) => 0.5 * x + 0.5 * y,
      absTol, relTol, maxSub, true
    )

  fun negateQuadRes (r : quad_result) : quad_result =
    {value = ~(#value r),
     absError = #absError r,
     evaluations = #evaluations r,
     converged = #converged r}

  (* ---- 1D QUADPACK QAGS / QAGI ---- *)

  fun quad (opts : quad_opts) (f : real -> real, a : bound, b : bound) : quad_result =
    let
      val () = validateQuadOpts opts
      val () =
        (case a of
           Finite x =>
             if Real.isFinite x then ()
             else MathError.raiseError (MathError.Domain, "Integrate.quad", "non-finite lower bound")
         | _ => ();
         case b of
           Finite y =>
             if Real.isFinite y then ()
             else MathError.raiseError (MathError.Domain, "Integrate.quad", "non-finite upper bound")
         | _ => ())
      val {absTol, relTol, maxSubdivisions} = opts
    in
      case (a, b) of
        (NegInf, NegInf) => {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      | (PosInf, PosInf) => {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      | (Finite x, Finite y) =>
          if Real.== (x, y) then
            {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
          else if x < y then
            qagsCore (f, x, y, absTol, relTol, maxSubdivisions)
          else
            negateQuadRes (qagsCore (f, y, x, absTol, relTol, maxSubdivisions))
      | (Finite x, PosInf) =>
          let
            fun g t =
              let
                val xVal = x + (1.0 - t) / t
                val fx = f xVal
              in
                if Real.== (fx, 0.0) then 0.0
                else (fx / t) / t
              end
          in
            qagsCore (g, 0.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (PosInf, Finite x) =>
          negateQuadRes (quad opts (f, Finite x, PosInf))
      | (NegInf, Finite y) =>
          let
            fun g t =
              let
                val xVal = y - (1.0 - t) / t
                val fx = f xVal
              in
                if Real.== (fx, 0.0) then 0.0
                else (fx / t) / t
              end
          in
            qagsCore (g, 0.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (Finite y, NegInf) =>
          negateQuadRes (quad opts (f, NegInf, Finite y))
      | (NegInf, PosInf) =>
          let
            fun g t =
              let
                val denom = (1.0 - t) * (1.0 + t)
                val xVal = t / denom
                val fx = f xVal
              in
                if Real.== (fx, 0.0) then 0.0
                else ((fx * (1.0 + t * t)) / denom) / denom
              end
          in
            qagsCore (g, ~1.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (PosInf, NegInf) =>
          negateQuadRes (quad opts (f, NegInf, PosInf))
    end

  (* ---- 1D QUADPACK QAGP (user interior breakpoints) ---- *)

  fun sortRealList (xs : real list) : real list =
    let
      fun insert (x : real, []) = [x]
        | insert (x, y :: ys) = if x <= y then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun dedupSorted (xs : real list) : real list =
    case xs of
      [] => []
    | [x] => [x]
    | x :: y :: rest =>
        if Real.== (x, y) then dedupSorted (y :: rest)
        else x :: dedupSorted (y :: rest)

  fun quadPoints (opts : quad_opts) (f : real -> real, a : real, b : real, points : RealVector.vector) : quad_result =
    let
      val whereName = "Integrate.quadPoints"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val b0 = checkFinite (whereName, b)
      val () = checkFiniteVec (whereName, points)
    in
      if Real.== (a0, b0) then
        {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else
        let
          val flipped = a0 > b0
          val (lo, hi) = if flipped then (b0, a0) else (a0, b0)
          val interior =
            RealVector.foldl (fn (p, acc) =>
              if p > lo andalso p < hi then p :: acc else acc) [] points
          val pts = dedupSorted (lo :: (sortRealList interior @ [hi]))
          fun makePanels (p1 :: p2 :: rest, acc) = makePanels (p2 :: rest, (p1, p2) :: acc)
            | makePanels (_, acc) = Vector.fromList (List.rev acc)
          val panels = makePanels (pts, [])
          val res =
            adaptivePanelsCore (
              panels,
              fn (x, y) =>
                let val r = gk21Named (whereName, f, x, y)
                in {value = #value r, absError = #absError r, resasc = #resasc r, evals = 21} end,
              fn (x, y) => 0.5 * x + 0.5 * y,
              #absTol opts, #relTol opts, #maxSubdivisions opts, true
            )
        in
          if flipped then negateQuadRes res else res
        end
    end

  (* ---- Shared 25-point Clenshaw-Curtis Chebyshev expansion (degree 24 + embedded degree 12) ---- *)

  fun cheb24Expand (whereName : string, f : real -> real, a : real, b : real)
      : {c24 : RealArray.array, c12 : RealArray.array} =
    let
      val c = 0.5 * a + 0.5 * b
      val h = 0.5 * b - 0.5 * a
      val y = RealArray.tabulate (25, fn j =>
        let
          val x =
            if j = 0 then b
            else if j = 24 then a
            else c + h * cosPi24 j
        in
          evalFiniteNamed (whereName, f, x)
        end)
      val y0Half = 0.5 * RealArray.sub (y, 0)
      val y24Half = 0.5 * RealArray.sub (y, 24)
      val c24 = RealArray.tabulate (25, fn k =>
        let
          val endSign = if (k mod 2) = 0 then y24Half else ~y24Half
          fun sumJ (j, acc) =
            if j >= 24 then acc
            else sumJ (j + 1, acc + RealArray.sub (y, j) * cosPi24 (j * k))
          val s = y0Half + endSign + sumJ (1, 0.0)
          val fac = if k = 0 orelse k = 24 then 1.0 / 24.0 else 1.0 / 12.0
        in
          fac * s
        end)
      val c12 = RealArray.tabulate (13, fn k =>
        let
          val endSign = if (k mod 2) = 0 then y24Half else ~y24Half
          fun sumJ (j, acc) =
            if j >= 12 then acc
            else sumJ (j + 1, acc + RealArray.sub (y, 2 * j) * cosPi24 (2 * j * k))
          val s = y0Half + endSign + sumJ (1, 0.0)
          val fac = if k = 0 orelse k = 12 then 1.0 / 12.0 else 1.0 / 6.0
        in
          fac * s
        end)
    in
      {c24 = c24, c12 = c12}
    end

  (* ---- 1D QUADPACK QAWO (oscillatory cos/sin) & QAWF (semi-infinite Fourier) ---- *)

  (* Shifted Chebyshev oscillatory modified moments:
     I[m] = integral_{-1}^1 T_{2m}(t) cos(theta*t) dt (m = 0..12)
     J[m] = integral_{-1}^1 T_{2m+1}(t) sin(theta*t) dt (m = 0..11) *)
  fun qawoMoments (theta : real) : RealArray.array * RealArray.array =
    let
      val mMax = 12
      val iArr = RealArray.array (mMax + 1, 0.0)
      val jArr = RealArray.array (mMax, 0.0)
      val sf = Math.sin theta
      val cf = Math.cos theta
      val t = theta
    in
      if t > 24.0 then
        let
          val dI = RealArray.array (mMax + 1, 0.0)
          val dJ = RealArray.array (mMax, 0.0)
          val () = RealArray.update (dJ, 0, 2.0 * sf / (t * t))
          val () = RealArray.update (dI, 1, 8.0 * cf / (t * t) - 8.0 * sf / (t * t * t))
          fun fwd m =
            if m >= mMax then ()
            else
              let
                val fm = Real.fromInt m
                val dj = (2.0 * fm + 1.0) * (RealArray.sub (dJ, m - 1) / (2.0 * fm - 1.0)
                           + (2.0 / t) * (RealArray.sub (dI, m) + 2.0 * sf / t))
                val () = RealArray.update (dJ, m, dj)
                val di = (2.0 * fm + 2.0) * (RealArray.sub (dI, m) / (2.0 * fm)
                           - (2.0 / t) * (dj - 2.0 * cf / t))
                val () = RealArray.update (dI, m + 1, di)
              in
                fwd (m + 1)
              end
          val () = fwd 1
          val () = RealArray.update (iArr, 0, 2.0 * sf / t)
          fun unshiftI m =
            if m > mMax then ()
            else (RealArray.update (iArr, m, RealArray.sub (dI, m) + 2.0 * sf / t); unshiftI (m + 1))
          fun unshiftJ m =
            if m >= mMax then ()
            else (RealArray.update (jArr, m, RealArray.sub (dJ, m) - 2.0 * cf / t); unshiftJ (m + 1))
        in
          unshiftI 1;
          unshiftJ 0;
          (iArr, jArr)
        end
      else
        let
          (* Tridiagonal boundary value problem with extra buffer for machine precision *)
          val nSys = mMax + 25
          val dl = RealArray.array (nSys, 0.0)
          val dm = RealArray.array (nSys, 0.0)
          val du = RealArray.array (nSys, 0.0)
          val rhs = RealArray.array (nSys, 0.0)
          val t2 = t * t
          val () = RealArray.update (dm, 0, ~(1.0 / 6.0) + 4.0 / t2)
          val () = RealArray.update (du, 0, 1.0 / 12.0)
          val () = RealArray.update (rhs, 0,
            (2.0 * sf / t) * (1.0 / 12.0 - 1.0 / 6.0) + 4.0 * cf / (3.0 * t2) - 4.0 * sf / (t2 * t))
          fun fillSys m =
            if m > nSys then ()
            else
              let
                val r = m - 1
                val fm = Real.fromInt m
                val twoM = 2.0 * fm
                val a = 1.0 / ((twoM - 2.0) * (twoM - 1.0))
                val b = ~2.0 / ((twoM - 1.0) * (twoM + 1.0)) + 4.0 / t2
                val c = 1.0 / ((twoM + 1.0) * (twoM + 2.0))
                val rh = (2.0 * sf / t) * (c - 1.0 / (twoM * (twoM + 1.0)) - 1.0 / (twoM * (twoM - 1.0)) + a)
                         + (4.0 * cf / t2) * (1.0 / (twoM + 1.0) - 1.0 / (twoM - 1.0))
              in
                RealArray.update (dl, r, a);
                RealArray.update (dm, r, b);
                RealArray.update (du, r, if m < nSys then c else 0.0);
                RealArray.update (rhs, r, rh);
                fillSys (m + 1)
              end
          val () = fillSys 2
          (* Thomas forward elimination *)
          fun thomasFwd i =
            if i >= nSys then ()
            else
              let
                val w = RealArray.sub (dl, i) / RealArray.sub (dm, i - 1)
              in
                RealArray.update (dm, i, RealArray.sub (dm, i) - w * RealArray.sub (du, i - 1));
                RealArray.update (rhs, i, RealArray.sub (rhs, i) - w * RealArray.sub (rhs, i - 1));
                thomasFwd (i + 1)
              end
          val () = thomasFwd 1
          val v = RealArray.array (nSys, 0.0)
          val () = RealArray.update (v, nSys - 1, RealArray.sub (rhs, nSys - 1) / RealArray.sub (dm, nSys - 1))
          fun thomasBack i =
            if i < 0 then ()
            else
              (RealArray.update (v, i,
                 (RealArray.sub (rhs, i) - RealArray.sub (du, i) * RealArray.sub (v, i + 1)) / RealArray.sub (dm, i));
               thomasBack (i - 1))
          val () = thomasBack (nSys - 2)
          val () = RealArray.update (iArr, 0, 2.0 * sf / t)
          fun copyI m =
            if m > mMax then ()
            else (RealArray.update (iArr, m, RealArray.sub (v, m - 1)); copyI (m + 1))
          val () = copyI 1
          val () = RealArray.update (jArr, 0, 2.0 * sf / t2 - 2.0 * cf / t)
          fun compJ m =
            if m >= mMax then ()
            else
              let
                val fm = Real.fromInt m
                val jv = ~(0.5 * t) * ((RealArray.sub (iArr, m + 1) - 2.0 * sf / t) / (2.0 * fm + 2.0)
                                       - (RealArray.sub (iArr, m) - 2.0 * sf / t) / (2.0 * fm))
              in
                RealArray.update (jArr, m, jv);
                compJ (m + 1)
              end
          val () = compJ 1
        in
          (iArr, jArr)
        end
    end

  fun quadOsc (opts : quad_opts) {f : real -> real, a : real, b : real, omega : real, weight : osc_weight} : quad_result =
    let
      val whereName = "Integrate.quadOsc"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val b0 = checkFinite (whereName, b)
      val w0 = checkFinite (whereName, omega)
    in
      if Real.== (a0, b0) then
        {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else if Real.== (w0, 0.0) then
        case weight of
          CosWeight => quad opts (f, Finite a0, Finite b0)
        | SinWeight => {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else
        let
          val flipped = a0 > b0
          val (lo, hi) = if flipped then (b0, a0) else (a0, b0)
          fun kernel x =
            case weight of
              CosWeight => f x * Math.cos (w0 * x)
            | SinWeight => f x * Math.sin (w0 * x)
          fun localOsc (x1 : real, x2 : real) =
            let
              val center = 0.5 * x1 + 0.5 * x2
              val halfLen = 0.5 * x2 - 0.5 * x1
              val theta = Real.abs w0 * halfLen
            in
              if theta <= 4.0 then
                let val r = gk21Named (whereName, kernel, x1, x2)
                in {value = #value r, absError = #absError r, resasc = #resasc r, evals = 21} end
              else
                let
                  val {c24, c12} = cheb24Expand (whereName, f, x1, x2)
                  val (iMom, jMom) = qawoMoments theta
                  val signW = if w0 >= 0.0 then 1.0 else ~1.0
                  fun dotEven (arr, maxM) =
                    let
                      fun lp (m, acc) =
                        if m > maxM then acc
                        else lp (m + 1, acc + RealArray.sub (arr, 2 * m) * RealArray.sub (iMom, m))
                    in lp (0, 0.0) end
                  fun dotOdd (arr, maxM) =
                    let
                      fun lp (m, acc) =
                        if m >= maxM then acc
                        else lp (m + 1, acc + RealArray.sub (arr, 2 * m + 1) * RealArray.sub (jMom, m))
                    in lp (0, 0.0) end
                  val cosWC = Math.cos (w0 * center)
                  val sinWC = Math.sin (w0 * center)
                  fun combine (ev, od) =
                    case weight of
                      CosWeight => halfLen * (cosWC * ev - signW * sinWC * od)
                    | SinWeight => halfLen * (sinWC * ev + signW * cosWC * od)
                  val res24 = combine (dotEven (c24, 12), dotOdd (c24, 12))
                  val res12 = combine (dotEven (c12, 6), dotOdd (c12, 6))
                  val err = Real.max (Real.abs (res24 - res12), 50.0 * epsMach * Real.abs res24)
                in
                  {value = res24, absError = err, resasc = 0.0, evals = 25}
                end
            end
          val res =
            adaptivePanelsCore (
              Vector.fromList [(lo, hi)],
              localOsc,
              fn (x, y) => 0.5 * x + 0.5 * y,
              #absTol opts, #relTol opts, #maxSubdivisions opts, true
            )
        in
          if flipped then negateQuadRes res else res
        end
    end

  fun quadFourier (opts : quad_opts) {f : real -> real, a : real, omega : real, weight : osc_weight} : quad_result =
    let
      val whereName = "Integrate.quadFourier"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val w0 = checkFinite (whereName, omega)
    in
      if Real.== (w0, 0.0) then
        case weight of
          CosWeight => quad opts (f, Finite a0, PosInf)
        | SinWeight => {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else
        let
          val {absTol, relTol, maxSubdivisions} = opts
          val cycle = pi / Real.abs w0
          val maxCycles = Int.min (maxSubdivisions, 60)
          val epstab = Array.array (54, 0.0)
          val res3la = Array.array (3, 0.0)
          val epsN = ref ~1
          val epsCalls = ref 0
          val evals = ref 0
          val subErrSum = ref 0.0
          val area = ref 0.0
          val bestVal = ref 0.0
          val bestErr = ref oflow
          val conv = ref false

          fun loop k =
            if k >= maxCycles orelse !conv then ()
            else
              let
                val c1 = a0 + Real.fromInt k * cycle
                val c2 = c1 + cycle
                val subTol = Real.max (0.1 * absTol * Math.pow (0.9, Real.fromInt k), 1.0e~14)
                val r = quadOsc {absTol = subTol, relTol = Real.max (0.1 * relTol, 1.0e~13),
                                 maxSubdivisions = Int.max (20, maxSubdivisions)}
                                {f = f, a = c1, b = c2, omega = w0, weight = weight}
                val () = evals := !evals + #evaluations r
                val () = area := !area + #value r
                val () = subErrSum := !subErrSum + #absError r
                val en = !epsN + 1
              in
                if en < 50 then
                  (epsN := en;
                   Array.update (epstab, en, !area);
                   if en >= 2 then
                     let
                       val (re, ae) = wynnEpsilon (epstab, epsN, res3la, epsCalls)
                       val totErr = ae + !subErrSum
                       val tol = Real.max (absTol, relTol * Real.abs re)
                     in
                       if Real.isFinite re andalso totErr < !bestErr then
                         (bestVal := re; bestErr := totErr)
                       else ();
                       if !epsCalls >= 3 andalso totErr <= tol then
                         (bestVal := re; bestErr := totErr; conv := true)
                       else ()
                     end
                   else
                     (bestVal := !area; bestErr := Real.abs (#value r) + !subErrSum))
                else ();
                (* Also accept direct convergence if cycles themselves decayed below tolerance *)
                if not (!conv) andalso k >= 4 then
                  let
                    val directErr = Real.abs (#value r) + !subErrSum
                    val tolD = Real.max (absTol, relTol * Real.abs (!area))
                  in
                    if directErr <= tolD then
                      (bestVal := !area; bestErr := directErr; conv := true)
                    else ()
                  end
                else ();
                loop (k + 1)
              end
          val () = loop 0
        in
          {value = !bestVal,
           absError = !bestErr,
           evaluations = !evals,
           converged = !conv}
        end
    end

  (* ---- 1D QUADPACK QAWC (Cauchy principal value) ---- *)

  fun cauchyMoments (u : real) : RealArray.array =
    let
      (* M_k(u) = P.V. integral_{-1}^1 T_k(t) / (t - u) dt for k = 0..24 *)
      val m = RealArray.array (25, 0.0)
      val m0 = Math.ln (Real.abs ((1.0 - u) / (1.0 + u)))
      val m1 = 2.0 + u * m0
      val () = RealArray.update (m, 0, m0)
      val () = RealArray.update (m, 1, m1)
      fun fill k =
        if k >= 24 then ()
        else
          let
            val intTk =
              if (k mod 2) = 0 then 2.0 / Real.fromInt (1 - k * k)
              else 0.0
            val mNext = 2.0 * u * RealArray.sub (m, k) - RealArray.sub (m, k - 1) + 2.0 * intTk
          in
            RealArray.update (m, k + 1, mNext);
            fill (k + 1)
          end
      val () = fill 1
    in
      m
    end

  fun quadCauchy (opts : quad_opts) {f : real -> real, a : real, b : real, c : real} : quad_result =
    let
      val whereName = "Integrate.quadCauchy"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val b0 = checkFinite (whereName, b)
      val c0 = checkFinite (whereName, c)
    in
      if Real.== (a0, b0) then
        {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else if Real.== (c0, a0) orelse Real.== (c0, b0) then
        MathError.raiseError (MathError.Domain, whereName, "Cauchy pole c cannot coincide with an endpoint")
      else
        let
          val flipped = a0 > b0
          val (lo, hi) = if flipped then (b0, a0) else (a0, b0)
        in
          if c0 < lo orelse c0 > hi then
            let val res = quad opts (fn x => f x / (x - c0), Finite lo, Finite hi)
            in if flipped then negateQuadRes res else res end
          else
            let
              fun localCauchy (x1 : real, x2 : real) =
                let
                  val mid = 0.5 * x1 + 0.5 * x2
                  val half = 0.5 * x2 - 0.5 * x1
                  val u = (c0 - mid) / half
                in
                  if c0 > x1 andalso c0 < x2 then
                    let
                      val {c24, c12} = cheb24Expand (whereName, f, x1, x2)
                      val moms = cauchyMoments u
                      fun dot (arr, lim) =
                        let
                          fun lp (k, acc) =
                            if k > lim then acc
                            else lp (k + 1, acc + RealArray.sub (arr, k) * RealArray.sub (moms, k))
                        in lp (0, 0.0) end
                      val r24 = dot (c24, 24)
                      val r12 = dot (c12, 12)
                      val err = Real.max (Real.abs (r24 - r12), 50.0 * epsMach * Real.abs r24)
                    in
                      {value = r24, absError = err, resasc = 0.0, evals = 25}
                    end
                  else
                    let val r = gk21Named (whereName, fn x => f x / (x - c0), x1, x2)
                    in {value = #value r, absError = #absError r, resasc = #resasc r, evals = 21} end
                end
              (* Avoid placing any bisection split point on top of c0! *)
              fun splitAvoidC (x1, x2) =
                let
                  val mid = 0.5 * x1 + 0.5 * x2
                in
                  if c0 > x1 andalso c0 < x2 andalso Real.abs (c0 - mid) < 0.05 * (x2 - x1) then
                    x1 + 0.375 * (x2 - x1)
                  else mid
                end
              val res =
                adaptivePanelsCore (
                  Vector.fromList [(lo, hi)],
                  localCauchy,
                  splitAvoidC,
                  #absTol opts, #relTol opts, #maxSubdivisions opts, false
                )
            in
              if flipped then negateQuadRes res else res
            end
        end
    end

  (* ---- 1D QUADPACK QAWS (algebraic-logarithmic endpoint singularities) ---- *)

  (* QUADPACK dqmomo modified moments:
     R[k] = integral_{-1}^1 (1+t)^alpha * T_k(t) dt
     Rp[k] = integral_{-1}^1 (1+t)^alpha * ln(1+t) * T_k(t) dt *)
  fun dqmomo (alpha : real) : RealArray.array * RealArray.array =
    let
      val r = RealArray.array (25, 0.0)
      val rp = RealArray.array (25, 0.0)
      val ln2 = FloatConst.ln2
      val twoA1 = Math.pow (2.0, alpha + 1.0)
      val r0 = twoA1 / (alpha + 1.0)
      val r1 = r0 * alpha / (alpha + 2.0)
      val r2 = twoA1 * (8.0 / (alpha + 3.0) - 8.0 / (alpha + 2.0) + 1.0 / (alpha + 1.0))
      val rp0 = r0 * (ln2 - 1.0 / (alpha + 1.0))
      val rp1 = rp0 * alpha / (alpha + 2.0) + r0 * 2.0 / ((alpha + 2.0) * (alpha + 2.0))
      val rp2 = ln2 * r2 + twoA1 * (~8.0 / ((alpha + 3.0) * (alpha + 3.0))
                                    + 8.0 / ((alpha + 2.0) * (alpha + 2.0))
                                    - 1.0 / ((alpha + 1.0) * (alpha + 1.0)))
      val () = RealArray.update (r, 0, r0)
      val () = RealArray.update (r, 1, r1)
      val () = RealArray.update (r, 2, r2)
      val () = RealArray.update (rp, 0, rp0)
      val () = RealArray.update (rp, 1, rp1)
      val () = RealArray.update (rp, 2, rp2)
      fun fill k =
        if k >= 24 then ()
        else
          let
            val fk = Real.fromInt k
            val km1 = fk - 1.0
            val kp1 = fk + 1.0
            val den = fk + 2.0 + alpha
            val rk = RealArray.sub (r, k)
            val rkm1 = RealArray.sub (r, k - 1)
            val rpk = RealArray.sub (rp, k)
            val rpkm1 = RealArray.sub (rp, k - 1)
            val rNext = (~2.0 * twoA1 / km1 - 2.0 * kp1 * rk + kp1 * (alpha + 2.0 - fk) / km1 * rkm1) / den
            val rpNext = (~rNext - 2.0 * twoA1 * ln2 / km1 - 2.0 * kp1 * rpk
                          + (kp1 / km1) * rkm1 + kp1 * (alpha + 2.0 - fk) / km1 * rpkm1) / den
          in
            RealArray.update (r, k + 1, rNext);
            RealArray.update (rp, k + 1, rpNext);
            fill (k + 1)
          end
      val () = fill 2
    in
      (r, rp)
    end

  fun quadAlgLog (opts : quad_opts)
      {f : real -> real, a : real, b : real, alpha : real, beta : real, mu : int, nu : int} : quad_result =
    let
      val whereName = "Integrate.quadAlgLog"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val b0 = checkFinite (whereName, b)
      val alp = checkFinite (whereName, alpha)
      val bet = checkFinite (whereName, beta)
      val () =
        if alp <= ~1.0 orelse bet <= ~1.0 then
          MathError.raiseError (MathError.Domain, whereName, "alpha and beta must both exceed -1.0")
        else if (mu <> 0 andalso mu <> 1) orelse (nu <> 0 andalso nu <> 1) then
          MathError.raiseError (MathError.Domain, whereName, "mu and nu must each be 0 or 1")
        else ()
    in
      if Real.== (a0, b0) then
        {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else if a0 > b0 then
        MathError.raiseError (MathError.Domain, whereName, "requires a <= b for algebraic-logarithmic weight")
      else
        let
          val (rA, rpA) = dqmomo alp
          val (rB, rpB) = dqmomo bet
          fun leftSmooth x =
            let
              val d = b0 - x
              val base = f x * Math.pow (d, bet)
            in
              if nu = 1 then base * Math.ln d else base
            end
          fun rightSmooth x =
            let
              val d = x - a0
              val base = f x * Math.pow (d, alp)
            in
              if mu = 1 then base * Math.ln d else base
            end
          fun fullIntegrand x =
            let
              val da = x - a0
              val db = b0 - x
              val p = f x * Math.pow (da, alp) * Math.pow (db, bet)
              val p1 = if mu = 1 then p * Math.ln da else p
            in
              if nu = 1 then p1 * Math.ln db else p1
            end
          fun localAlgLog (x1 : real, x2 : real) =
            let
              val h = 0.5 * (x2 - x1)
            in
              if Real.== (x1, a0) then
                let
                  val {c24, c12} = cheb24Expand (whereName, leftSmooth, x1, x2)
                  val scale = Math.pow (h, alp + 1.0)
                  val lnH = Math.ln h
                  fun evalSum (arr, lim) =
                    let
                      fun lp (k, s0, s1) =
                        if k > lim then (s0, s1)
                        else
                          let val ck = RealArray.sub (arr, k)
                          in lp (k + 1, s0 + ck * RealArray.sub (rA, k), s1 + ck * RealArray.sub (rpA, k)) end
                      val (s0, s1) = lp (0, 0.0, 0.0)
                    in
                      if mu = 1 then scale * (lnH * s0 + s1) else scale * s0
                    end
                  val r24 = evalSum (c24, 24)
                  val r12 = evalSum (c12, 12)
                  val err = Real.max (Real.abs (r24 - r12), 50.0 * epsMach * Real.abs r24)
                in
                  {value = r24, absError = err, resasc = 0.0, evals = 25}
                end
              else if Real.== (x2, b0) then
                let
                  val {c24, c12} = cheb24Expand (whereName, rightSmooth, x1, x2)
                  val scale = Math.pow (h, bet + 1.0)
                  val lnH = Math.ln h
                  fun evalSum (arr, lim) =
                    let
                      fun lp (k, s0, s1) =
                        if k > lim then (s0, s1)
                        else
                          let
                            val ck = RealArray.sub (arr, k)
                            val sg = if (k mod 2) = 0 then 1.0 else ~1.0
                          in
                            lp (k + 1, s0 + sg * ck * RealArray.sub (rB, k), s1 + sg * ck * RealArray.sub (rpB, k))
                          end
                      val (s0, s1) = lp (0, 0.0, 0.0)
                    in
                      if nu = 1 then scale * (lnH * s0 + s1) else scale * s0
                    end
                  val r24 = evalSum (c24, 24)
                  val r12 = evalSum (c12, 12)
                  val err = Real.max (Real.abs (r24 - r12), 50.0 * epsMach * Real.abs r24)
                in
                  {value = r24, absError = err, resasc = 0.0, evals = 25}
                end
              else
                let val r = gk21Named (whereName, fullIntegrand, x1, x2)
                in {value = #value r, absError = #absError r, resasc = #resasc r, evals = 21} end
            end
          val mid = 0.5 * a0 + 0.5 * b0
        in
          adaptivePanelsCore (
            Vector.fromList [(a0, mid), (mid, b0)],
            localAlgLog,
            fn (x, y) => 0.5 * x + 0.5 * y,
            #absTol opts, #relTol opts, #maxSubdivisions opts, false
          )
        end
    end

  (* ---- Golub-Welsch Gaussian Quadrature (pure symmetric tridiagonal QL) ---- *)

  fun hypot2 (x : real, y : real) : real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val hi = Real.max (ax, ay)
      val lo = Real.min (ax, ay)
    in
      if Real.== (hi, 0.0) then 0.0
      else if not (Real.isFinite hi) then hi
      else let val r = lo / hi in hi * Math.sqrt (1.0 + r * r) end
    end

  fun golubWelsch (n : int, diagFn : int -> real, offDiagFn : int -> real, logMu0 : real) =
    if n = 1 then
      {nodes = RealVector.fromList [diagFn 0],
       weights = RealVector.fromList [Math.exp logMu0]}
    else
      let
        val d = RealArray.tabulate (n, diagFn)
        val e = RealArray.tabulate (n, fn i => if i + 1 < n then offDiagFn i else 0.0)
        val v0 = RealArray.tabulate (n, fn i => if i = 0 then 1.0 else 0.0)
        fun isSmallOff (m : int) : bool =
          let
            val em = Real.abs (RealArray.sub (e, m))
            val dd = Real.abs (RealArray.sub (d, m)) + Real.abs (RealArray.sub (d, m + 1))
          in
            em <= epsMach * dd + uflow
          end
        fun findM l =
          if l >= n - 1 then n - 1
          else if isSmallOff l then l
          else findM (l + 1)
        fun qlStep (l : int, iter : int) =
          if l >= n - 1 then ()
          else
            let
              val mCur = findM l
            in
              if mCur = l then
                qlStep (l + 1, 0)
              else if iter >= 60 then
                MathError.raiseError (MathError.Precision, "Integrate.golubWelsch",
                  "symmetric tridiagonal QL eigensolver failed to converge")
              else
                let
                  val dl = RealArray.sub (d, l)
                  val dl1 = RealArray.sub (d, l + 1)
                  val el = RealArray.sub (e, l)
                  val g0 = (dl1 - dl) / (2.0 * el)
                  val r0 = hypot2 (g0, 1.0)
                  val gInit =
                    RealArray.sub (d, mCur) - dl + el / (g0 + (if g0 >= 0.0 then r0 else ~r0))
                  fun chase (i : int, s : real, c : real, p : real, g : real) =
                    if i < l then
                      (RealArray.update (d, l, RealArray.sub (d, l) - p);
                       RealArray.update (e, l, g);
                       RealArray.update (e, mCur, 0.0))
                    else
                      let
                        val ei = RealArray.sub (e, i)
                        val f = s * ei
                        val b = c * ei
                        val r = hypot2 (f, g)
                        val () = RealArray.update (e, i + 1, r)
                      in
                        if Real.== (r, 0.0) then
                          (RealArray.update (d, i + 1, RealArray.sub (d, i + 1) - p);
                           RealArray.update (e, mCur, 0.0))
                        else
                          let
                            val s' = f / r
                            val c' = g / r
                            val g1 = RealArray.sub (d, i + 1) - p
                            val r2 = (RealArray.sub (d, i) - g1) * s' + 2.0 * c' * b
                            val p' = s' * r2
                            val () = RealArray.update (d, i + 1, g1 + p')
                            val g' = c' * r2 - b
                            val fi = RealArray.sub (v0, i + 1)
                            val gi = RealArray.sub (v0, i)
                            val () = RealArray.update (v0, i + 1, s' * gi + c' * fi)
                            val () = RealArray.update (v0, i, c' * gi - s' * fi)
                          in
                            chase (i - 1, s', c', p', g')
                          end
                      end
                in
                  chase (mCur - 1, 1.0, 1.0, 0.0, gInit);
                  qlStep (l, iter + 1)
                end
            end
        val () = qlStep (0, 0)
        fun sortPairs i =
          if i >= n - 1 then ()
          else
            let
              fun findMin (j, bestJ, bestD) =
                if j >= n then bestJ
                else
                  let val dj = RealArray.sub (d, j)
                  in if dj < bestD then findMin (j + 1, j, dj) else findMin (j + 1, bestJ, bestD) end
              val k = findMin (i + 1, i, RealArray.sub (d, i))
            in
              if k <> i then
                let
                  val td = RealArray.sub (d, i)
                  val tv = RealArray.sub (v0, i)
                in
                  RealArray.update (d, i, RealArray.sub (d, k));
                  RealArray.update (d, k, td);
                  RealArray.update (v0, i, RealArray.sub (v0, k));
                  RealArray.update (v0, k, tv)
                end
              else ();
              sortPairs (i + 1)
            end
        val () = sortPairs 0
        val nodes = RealArray.vector d
        val weights = RealVector.tabulate (n, fn j =>
          let val w0 = Real.abs (RealArray.sub (v0, j))
          in
            if Real.== (w0, 0.0) then 0.0
            else Math.exp (logMu0 + 2.0 * Math.ln w0)
          end)
      in
        {nodes = nodes, weights = weights}
      end

  fun symmetrizeRule ({nodes, weights} : {nodes : RealVector.vector, weights : RealVector.vector}) =
    let
      val n = RealVector.length nodes
      val half = n div 2
      val outN = RealArray.array (n, 0.0)
      val outW = RealArray.array (n, 0.0)
      fun loop i =
        if i >= half then ()
        else
          let
            val j = n - 1 - i
            val x = 0.5 * (RealVector.sub (nodes, i) - RealVector.sub (nodes, j))
            val w = 0.5 * (RealVector.sub (weights, i) + RealVector.sub (weights, j))
          in
            RealArray.update (outN, i, x);
            RealArray.update (outN, j, ~x);
            RealArray.update (outW, i, w);
            RealArray.update (outW, j, w);
            loop (i + 1)
          end
      val () = loop 0
      val () =
        if (n mod 2) = 1 then
          (RealArray.update (outN, half, 0.0);
           RealArray.update (outW, half, RealVector.sub (weights, half)))
        else ()
    in
      {nodes = RealArray.vector outN, weights = RealArray.vector outW}
    end

  fun gaussLegendre (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussLegendre", "order n must be positive")
    else
      symmetrizeRule (golubWelsch (
        n,
        fn _ => 0.0,
        fn k =>
          let val m = Real.fromInt (k + 1)
          in m / Math.sqrt (4.0 * m * m - 1.0) end,
        FloatConst.ln2
      ))

  fun gaussHermite (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussHermite", "order n must be positive")
    else
      symmetrizeRule (golubWelsch (
        n,
        fn _ => 0.0,
        fn k => Math.sqrt (0.5 * Real.fromInt (k + 1)),
        0.5 * Math.ln pi
      ))

  fun gaussLaguerre (n : int, alpha : real) =
    if n <= 0 orelse not (Real.isFinite alpha) orelse alpha <= ~1.0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussLaguerre",
        "requires positive order n and finite alpha > -1.0")
    else
      golubWelsch (
        n,
        fn k => 2.0 * Real.fromInt k + alpha + 1.0,
        fn k =>
          let val fk1 = Real.fromInt (k + 1)
          in Math.sqrt (fk1 * (fk1 + alpha)) end,
        Special.lgamma (alpha + 1.0)
      )

  fun gaussJacobi (n : int, alpha : real, beta : real) =
    if n <= 0 orelse not (Real.isFinite alpha) orelse not (Real.isFinite beta)
       orelse alpha <= ~1.0 orelse beta <= ~1.0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussJacobi",
        "requires positive order n and finite alpha > -1.0, beta > -1.0")
    else
      let
        val ab = alpha + beta
        val logMu0 =
          (ab + 1.0) * FloatConst.ln2
          + Special.lgamma (alpha + 1.0)
          + Special.lgamma (beta + 1.0)
          - Special.lgamma (ab + 2.0)
        fun diagFn k =
          if k = 0 then (beta - alpha) / (ab + 2.0)
          else
            let val twoK = 2.0 * Real.fromInt k
            in (beta * beta - alpha * alpha) / ((twoK + ab) * (twoK + ab + 2.0)) end
        fun offDiagFn k =
          if k = 0 then
            (2.0 / (ab + 2.0)) * Math.sqrt (((alpha + 1.0) * (beta + 1.0)) / (ab + 3.0))
          else
            let
              val m = Real.fromInt (k + 1)
              val s = 2.0 * m + ab
            in
              (2.0 / s) * Math.sqrt ((m * (m + alpha) * (m + beta) * (m + ab)) / ((s - 1.0) * (s + 1.0)))
            end
        val raw = golubWelsch (n, diagFn, offDiagFn, logMu0)
      in
        if Real.== (alpha, beta) then symmetrizeRule raw else raw
      end

  fun gaussChebyshev1 (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussChebyshev1", "order n must be positive")
    else
      let
        val fnReal = Real.fromInt n
        val w = pi / fnReal
      in
        symmetrizeRule {
          nodes = RealVector.tabulate (n, fn k => ~(Math.cos (Real.fromInt (2 * k + 1) * pi / (2.0 * fnReal)))),
          weights = RealVector.tabulate (n, fn _ => w)
        }
      end

  fun gaussChebyshev2 (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussChebyshev2", "order n must be positive")
    else
      let
        val denom = Real.fromInt (n + 1)
        val fac = pi / denom
      in
        symmetrizeRule {
          nodes = RealVector.tabulate (n, fn k => ~(Math.cos (Real.fromInt (k + 1) * fac))),
          weights = RealVector.tabulate (n, fn k =>
            let val s = Math.sin (Real.fromInt (k + 1) * fac)
            in fac * s * s end)
        }
      end

  fun gaussLobatto (n : int) =
    if n < 2 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussLobatto", "order n must be at least 2")
    else if n = 2 then
      {nodes = RealVector.fromList [~1.0, 1.0], weights = RealVector.fromList [1.0, 1.0]}
    else
      let
        val inner = gaussJacobi (n - 2, 1.0, 1.0)
        val wEnd = 2.0 / Real.fromInt (n * (n - 1))
        val nodes = RealVector.tabulate (n, fn k =>
          if k = 0 then ~1.0
          else if k = n - 1 then 1.0
          else RealVector.sub (#nodes inner, k - 1))
        val weights = RealVector.tabulate (n, fn k =>
          if k = 0 orelse k = n - 1 then wEnd
          else
            let
              val x = RealVector.sub (#nodes inner, k - 1)
              val wj = RealVector.sub (#weights inner, k - 1)
            in
              wj / ((1.0 - x) * (1.0 + x))
            end)
      in
        symmetrizeRule {nodes = nodes, weights = weights}
      end

  fun gaussRadau (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.gaussRadau", "order n must be positive")
    else if n = 1 then
      {nodes = RealVector.fromList [~1.0], weights = RealVector.fromList [2.0]}
    else
      let
        val inner = gaussJacobi (n - 1, 0.0, 1.0)
        val w0 = 2.0 / Real.fromInt (n * n)
        val nodes = RealVector.tabulate (n, fn k =>
          if k = 0 then ~1.0 else RealVector.sub (#nodes inner, k - 1))
        val weights = RealVector.tabulate (n, fn k =>
          if k = 0 then w0
          else
            let
              val x = RealVector.sub (#nodes inner, k - 1)
              val wj = RealVector.sub (#weights inner, k - 1)
            in
              wj / (1.0 + x)
            end)
      in
        {nodes = nodes, weights = weights}
      end

  fun clenshawCurtis (n : int) =
    if n <= 0 then
      MathError.raiseError (MathError.Domain, "Integrate.clenshawCurtis", "order n must be positive")
    else if n = 1 then
      {nodes = RealVector.fromList [0.0], weights = RealVector.fromList [2.0]}
    else
      let
        val m = n - 1
        val fm = Real.fromInt m
        val halfM = m div 2
        val nodes = RealVector.tabulate (n, fn k => ~(Math.cos (Real.fromInt k * pi / fm)))
        val weights = RealVector.tabulate (n, fn k =>
          let
            val ck = if k = 0 orelse k = m then 1.0 else 2.0
            val theta2 = 2.0 * Real.fromInt k * pi / fm
            fun sumJ (j, acc) =
              if j > halfM then acc
              else
                let
                  val bj = if 2 * j = m then 1.0 else 2.0
                  val denom = Real.fromInt (4 * j * j - 1)
                in
                  sumJ (j + 1, acc + (bj / denom) * Math.cos (Real.fromInt j * theta2))
                end
          in
            (ck / fm) * (1.0 - sumJ (1, 0.0))
          end)
      in
        symmetrizeRule {nodes = nodes, weights = weights}
      end

  (* ---- Double-exponential Takahasi-Mori tanh-sinh quadrature ---- *)

  fun tanhSinh (opts : quad_opts) (f : real -> real, a : real, b : real) : quad_result =
    let
      val whereName = "Integrate.tanhSinh"
      val () = validateQuadOptsNamed (whereName, opts)
      val a0 = checkFinite (whereName, a)
      val b0 = checkFinite (whereName, b)
    in
      if Real.== (a0, b0) then
        {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
      else
        let
          val flipped = a0 > b0
          val (lo, hi) = if flipped then (b0, a0) else (a0, b0)
          val span = hi - lo
          val halfSpan = 0.5 * span
          val mid = 0.5 * lo + 0.5 * hi
          val {absTol, relTol, maxSubdivisions} = opts
          val maxLevels = Int.min (10, Int.max (3, maxSubdivisions))
          val halfPi = FloatConst.halfPi
          val evals = ref 0

          fun evalTerm (t : real) : real * bool =
            let
              val sh = Math.sinh t
              val ch = Math.cosh t
              val u = halfPi * sh
            in
              if u > 350.0 then (0.0, true)
              else
                let
                  (* Exact overflow- and cancellation-free formulas for u >= 0:
                     1 - tanh(u) = 2*e^(-2u)/(1 + e^(-2u)),
                     (pi/2)*cosh(t)/cosh^2(u) = 2*pi*cosh(t)*e^(-2u)/(1 + e^(-2u))^2 *)
                  val eM2u = Math.exp (~2.0 * u)
                  val denom = 1.0 + eM2u
                  val delta = (span * eM2u) / denom
                  val weight = (2.0 * pi * ch * eM2u) / (denom * denom)
                  val leftPt = lo + delta
                  val rightPt = hi - delta
                  val leftOk = delta > 0.0 andalso not (Real.== (leftPt, lo))
                  val rightOk = delta > 0.0 andalso not (Real.== (rightPt, hi))
                in
                  if (not leftOk andalso not rightOk) orelse Real.== (weight, 0.0) then
                    (0.0, true)
                  else
                    let
                      val fm =
                        if leftOk then
                          (evals := !evals + 1; evalFiniteNamed (whereName, f, leftPt))
                        else 0.0
                      val fp =
                        if rightOk then
                          (evals := !evals + 1; evalFiniteNamed (whereName, f, rightPt))
                        else 0.0
                      val term = halfSpan * weight * (fp + fm)
                    in
                      (term, false)
                    end
                end
            end

          val fMid = evalFiniteNamed (whereName, f, mid)
          val () = evals := 1
          val sum0 = halfSpan * halfPi * fMid

          (* Progressive refinement: level 0 uses h = 1.0 (j=1,2,...), level k uses h = 2^-k (odd j=1,3,5,...) *)
          fun sumSweep (h : real, stepJ : int, acc : real) : real =
            let
              fun lp (j, s, smallCnt) =
                let
                  val (term, stop) = evalTerm (Real.fromInt j * h)
                in
                  if stop then s
                  else
                    let
                      val s' = s + term
                      val smallNow = Real.abs term <= 1.0e~16 * Real.max (1.0, Real.abs s')
                    in
                      if smallNow andalso smallCnt >= 3 then s'
                      else lp (j + stepJ, s', if smallNow then smallCnt + 1 else 0)
                    end
                end
            in
              lp (1, acc, 0)
            end

          val s0 = 1.0 * sumSweep (1.0, 1, sum0)
          fun refine (lev, h, sPrev2, sPrev1, rawSum) =
            let
              val rawNew = sumSweep (h, 2, rawSum)
              val sCur = h * rawNew
              val d1 = Real.abs (sCur - sPrev1)
              val d2 = Real.abs (sCur - sPrev2)
              val errEst =
                if d1 <= 0.0 then 16.0 * epsMach * Real.abs sCur
                else if lev >= 2 andalso Real.isFinite d2 andalso d2 > d1 andalso d1 > 0.0 then
                  let
                    val lg1 = Math.ln d1 / FloatConst.ln10
                    val lg2 = Math.ln d2 / FloatConst.ln10
                    val qExp = if lg2 < 0.0 then (lg1 * lg1) / lg2 else lg1
                    val quadEst = if qExp < ~16.0 then 1.0e~16 else Math.pow (10.0, qExp)
                  in
                    Real.max (Real.min (d1, Real.max (quadEst, d1 * d1)), 16.0 * epsMach * Real.abs sCur)
                  end
                else
                  Real.max (d1, 16.0 * epsMach * Real.abs sCur)
              val tol = Real.max (absTol, relTol * Real.abs sCur)
            in
              if lev >= 2 andalso errEst <= tol then
                {value = sCur, absError = errEst, evaluations = !evals, converged = true}
              else if lev >= maxLevels then
                {value = sCur, absError = errEst, evaluations = !evals, converged = (errEst <= tol)}
              else
                refine (lev + 1, 0.5 * h, sPrev1, sCur, rawNew)
            end
          val res = refine (1, 0.5, oflow, s0, s0)
        in
          if flipped then negateQuadRes res else res
        end
    end

  (* ---- Tabular quadrature: trapz, simpson, Gill-Miller (NAG d01ga) ---- *)

  fun checkStrictlyMonotonic (whereName : string, xs : RealVector.vector) : unit =
    let
      val n = RealVector.length xs
    in
      if n < 2 then ()
      else
        let
          val x0 = RealVector.sub (xs, 0)
          val x1 = RealVector.sub (xs, 1)
          val () =
            if Real.== (x0, x1) then
              MathError.raiseError (MathError.Domain, whereName, "abscissae must be strictly monotonic")
            else ()
          val asc = x1 > x0
          fun lp i =
            if i >= n then ()
            else
              let
                val a = RealVector.sub (xs, i - 1)
                val b = RealVector.sub (xs, i)
              in
                if (asc andalso b > a) orelse (not asc andalso b < a) then lp (i + 1)
                else MathError.raiseError (MathError.Domain, whereName, "abscissae must be strictly monotonic")
              end
        in
          lp 2
        end
    end

  fun trapz (xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val whereName = "Integrate.trapz"
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "xs and ys must have equal length")
        else if n < 2 then
          MathError.raiseError (MathError.Domain, whereName, "requires at least 2 points")
        else (checkFiniteVec (whereName, xs); checkFiniteVec (whereName, ys))
      fun lp (i, s, c) =
        if i >= n - 1 then s + c
        else
          let
            val term = 0.5 * (RealVector.sub (xs, i + 1) - RealVector.sub (xs, i))
                       * (RealVector.sub (ys, i) + RealVector.sub (ys, i + 1))
            val (s', e) = DotAcc.twoSum (s, term)
          in
            lp (i + 1, s', c + e)
          end
    in
      lp (0, 0.0, 0.0)
    end

  fun simpson (xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val whereName = "Integrate.simpson"
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "xs and ys must have equal length")
        else if n < 2 then
          MathError.raiseError (MathError.Domain, whereName, "requires at least 2 points")
        else (checkFiniteVec (whereName, xs); checkFiniteVec (whereName, ys); checkStrictlyMonotonic (whereName, xs))
    in
      if n = 2 then trapz (xs, ys)
      else
        let
          (* Exact non-uniform quadratic Simpson over pairs [i, i+1, i+2] *)
          fun simpsonPair i =
            let
              val h0 = RealVector.sub (xs, i + 1) - RealVector.sub (xs, i)
              val h1 = RealVector.sub (xs, i + 2) - RealVector.sub (xs, i + 1)
              val hSum = h0 + h1
              val y0 = RealVector.sub (ys, i)
              val y1 = RealVector.sub (ys, i + 1)
              val y2 = RealVector.sub (ys, i + 2)
              val c0 = (2.0 - h1 / h0) * y0
              val c1 = (hSum * hSum / (h0 * h1)) * y1
              val c2 = (2.0 - h0 / h1) * y2
            in
              (hSum / 6.0) * (c0 + c1 + c2)
            end
          fun sumPairs (i, lim, acc) =
            if i + 2 >= lim then acc
            else sumPairs (i + 2, lim, acc + simpsonPair i)
        in
          if (n mod 2) = 1 then
            sumPairs (0, n, 0.0)
          else
            (* Even number of points: average left-adjusted and right-adjusted Simpson with exact quadratic end panel *)
            let
              fun endQuadLast () =
                let
                  val h0 = RealVector.sub (xs, n - 2) - RealVector.sub (xs, n - 3)
                  val h1 = RealVector.sub (xs, n - 1) - RealVector.sub (xs, n - 2)
                  val y0 = RealVector.sub (ys, n - 3)
                  val y1 = RealVector.sub (ys, n - 2)
                  val y2 = RealVector.sub (ys, n - 1)
                  val a = (2.0 * h1 * h1 + 3.0 * h0 * h1) / (6.0 * (h0 + h1))
                  val b = (h1 * h1 + 3.0 * h0 * h1) / (6.0 * h0)
                  val c = ~(h1 * h1 * h1) / (6.0 * h0 * (h0 + h1))
                in
                  a * y2 + b * y1 + c * y0
                end
              fun endQuadFirst () =
                let
                  val h0 = RealVector.sub (xs, 1) - RealVector.sub (xs, 0)
                  val h1 = RealVector.sub (xs, 2) - RealVector.sub (xs, 1)
                  val y0 = RealVector.sub (ys, 0)
                  val y1 = RealVector.sub (ys, 1)
                  val y2 = RealVector.sub (ys, 2)
                  val a = (2.0 * h0 * h0 + 3.0 * h0 * h1) / (6.0 * (h0 + h1))
                  val b = (h0 * h0 + 3.0 * h0 * h1) / (6.0 * h1)
                  val c = ~(h0 * h0 * h0) / (6.0 * h1 * (h0 + h1))
                in
                  a * y0 + b * y1 + c * y2
                end
              val r1 = sumPairs (0, n - 1, 0.0) + endQuadLast ()
              val r2 = endQuadFirst () + sumPairs (1, n, 0.0)
            in
              0.5 * (r1 + r2)
            end
        end
    end

  (* Gill & Miller (1972) 4th-order cubic finite-difference quadrature (NAG d01ga). *)
  fun gillMiller (xs : RealVector.vector, ys : RealVector.vector) : {value : real, absError : real} =
    let
      val whereName = "Integrate.gillMiller"
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "xs and ys must have equal length")
        else if n < 4 then
          MathError.raiseError (MathError.Domain, whereName, "Gill-Miller requires at least 4 points")
        else (checkFiniteVec (whereName, xs); checkFiniteVec (whereName, ys); checkStrictlyMonotonic (whereName, xs))

      fun x i = RealVector.sub (xs, i)
      fun y i = RealVector.sub (ys, i)

      (* Exact integral over [a, b] of cubic interpolating (x0,y0),(x1,y1),(x2,y2),(x3,y3) *)
      fun cubicPanel (i0 : int, a : real, b : real) : real * real =
        let
          val x0 = x i0; val x1 = x (i0 + 1); val x2 = x (i0 + 2); val x3 = x (i0 + 3)
          val y0 = y i0; val y1 = y (i0 + 1); val y2 = y (i0 + 2); val y3 = y (i0 + 3)
          val d01 = (y1 - y0) / (x1 - x0)
          val d12 = (y2 - y1) / (x2 - x1)
          val d23 = (y3 - y2) / (x3 - x2)
          val d012 = (d12 - d01) / (x2 - x0)
          val d123 = (d23 - d12) / (x3 - x1)
          val d0123 = (d123 - d012) / (x3 - x0)
          (* Integrate p(t) = y0 + d01*(t-x0) + d012*(t-x0)*(t-x1) + d0123*(t-x0)*(t-x1)*(t-x2) on [a, b]
             via 2-point Gauss-Legendre! Degree 3 is integrated 100% EXACTLY by 2-point Gauss-Legendre! *)
          val mid = 0.5 * (a + b)
          val half = 0.5 * (b - a)
          val s = half / Math.sqrt 3.0
          fun evalCubic t =
            y0 + (t - x0) * (d01 + (t - x1) * (d012 + (t - x2) * d0123))
          fun evalQuadTerm t =
            d0123 * (t - x0) * (t - x1) * (t - x2)
          val valCubic = half * (evalCubic (mid - s) + evalCubic (mid + s))
          val errTerm = half * (evalQuadTerm (mid - s) + evalQuadTerm (mid + s))
        in
          (valCubic, errTerm)
        end

      (* First panel [x_0, x_1] using (0, 1, 2, 3) *)
      val (vFirst, eFirst) = cubicPanel (0, x 0, x 1)
      (* Interior panels [x_i, x_{i+1}] for i = 1 .. n - 3 using centered stencil (i-1, i, i+1, i+2) *)
      fun interiorLoop (i, vAcc, eAcc) =
        if i > n - 3 then (vAcc, eAcc)
        else
          let
            val h1 = x i - x (i - 1)
            val h2 = x (i + 1) - x i
            val h3 = x (i + 2) - x (i + 1)
            val d1 = (y i - y (i - 1)) / h1
            val d2 = (y (i + 1) - y i) / h2
            val d3 = (y (i + 2) - y (i + 1)) / h3
            val dd1 = (d2 - d1) / (h1 + h2)
            val dd2 = (d3 - d2) / (h2 + h3)
            val hSum = h1 + h2 + h3
            val trap = 0.5 * h2 * (y i + y (i + 1))
            val corr = ~(h2 * h2 * h2 / 12.0) * (((2.0 * h3 + h2) * dd1 + (2.0 * h1 + h2) * dd2) / hSum)
            (* Difference between right and left quadratic estimates gives 4th-order error indicator *)
            val errPanel = ~(h2 * h2 * h2 / 12.0) * ((dd2 - dd1) * (h1 - h3) / hSum)
                           + (h2 * h2 * h2 / 12.0) * (dd2 - dd1) * (h2 / hSum)
          in
            interiorLoop (i + 1, vAcc + trap + corr, eAcc + errPanel)
          end
      val (vMid, eMid) = interiorLoop (1, vFirst, eFirst)
      (* Last panel [x_{n-2}, x_{n-1}] using (n-4, n-3, n-2, n-1) *)
      val (vLast, eLast) = cubicPanel (n - 4, x (n - 2), x (n - 1))
    in
      {value = vMid + vLast, absError = Real.abs (eMid + eLast)}
    end

  (* ---- Iterated 2D and 3D quadrature (NAG d01da) ---- *)

  fun dblQuad (opts : quad_opts)
      {f : real * real -> real, xMin : real, xMax : real, yMin : real -> real, yMax : real -> real} : quad_result =
    let
      val whereName = "Integrate.dblQuad"
      val () = validateQuadOptsNamed (whereName, opts)
      val x0 = checkFinite (whereName, xMin)
      val x1 = checkFinite (whereName, xMax)
      val innerOpts : quad_opts = {
        absTol = 0.25 * #absTol opts,
        relTol = 0.25 * #relTol opts,
        maxSubdivisions = #maxSubdivisions opts
      }
      val totalEvals = ref 0
      val innerErrMax = ref 0.0
      val allInnerConv = ref true
      fun outerFn x =
        let
          val ya = checkFinite (whereName, yMin x)
          val yb = checkFinite (whereName, yMax x)
          val r = quad innerOpts (fn y => f (x, y), Finite ya, Finite yb)
        in
          totalEvals := !totalEvals + #evaluations r;
          innerErrMax := Real.max (!innerErrMax, #absError r);
          if not (#converged r) then allInnerConv := false else ();
          #value r
        end
      val outerRes = quad opts (outerFn, Finite x0, Finite x1)
      val combErr = #absError outerRes + Real.abs (x1 - x0) * (!innerErrMax)
    in
      {value = #value outerRes,
       absError = combErr,
       evaluations = !totalEvals,
       converged = #converged outerRes andalso !allInnerConv}
    end

  fun tplQuad (opts : quad_opts)
      {f : real * real * real -> real, xMin : real, xMax : real,
       yMin : real -> real, yMax : real -> real,
       zMin : real * real -> real, zMax : real * real -> real} : quad_result =
    let
      val whereName = "Integrate.tplQuad"
      val () = validateQuadOptsNamed (whereName, opts)
      val x0 = checkFinite (whereName, xMin)
      val x1 = checkFinite (whereName, xMax)
      val innerOpts : quad_opts = {
        absTol = 0.25 * #absTol opts,
        relTol = 0.25 * #relTol opts,
        maxSubdivisions = #maxSubdivisions opts
      }
      val totalEvals = ref 0
      val innerErrMax = ref 0.0
      val allInnerConv = ref true
      fun outerFn x =
        let
          val ya = checkFinite (whereName, yMin x)
          val yb = checkFinite (whereName, yMax x)
          val r = dblQuad innerOpts {
            f = fn (y, z) => f (x, y, z),
            xMin = ya,
            xMax = yb,
            yMin = fn y => zMin (x, y),
            yMax = fn y => zMax (x, y)
          }
        in
          totalEvals := !totalEvals + #evaluations r;
          innerErrMax := Real.max (!innerErrMax, #absError r);
          if not (#converged r) then allInnerConv := false else ();
          #value r
        end
      val outerRes = quad opts (outerFn, Finite x0, Finite x1)
      val combErr = #absError outerRes + Real.abs (x1 - x0) * (!innerErrMax)
    in
      {value = #value outerRes,
       absError = combErr,
       evaluations = !totalEvals,
       converged = #converged outerRes andalso !allInnerConv}
    end

  (* ---- Genz-Malik (1980) degree-7 adaptive cubature (NAG d01fc) ---- *)

  fun validateBox (whereName : string, lower : RealVector.vector, upper : RealVector.vector) : int =
    let
      val d = RealVector.length lower
      val () =
        if RealVector.length upper <> d then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "lower and upper bounds must have equal length")
        else if d < 1 then
          MathError.raiseError (MathError.Domain, whereName, "dimension must be at least 1")
        else (checkFiniteVec (whereName, lower); checkFiniteVec (whereName, upper))
    in
      d
    end

  fun pow2Int (d : int) : int =
    let
      fun lp (k, acc) = if k <= 0 then acc else lp (k - 1, acc * 2)
    in lp (d, 1) end

  fun cubature (opts : cubature_opts)
      {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector} : quad_result =
    let
      val whereName = "Integrate.cubature"
      val {absTol, relTol, maxEval} = opts
      val () =
        if not (Real.isFinite absTol) orelse absTol < 0.0
           orelse not (Real.isFinite relTol) orelse relTol < 0.0
           orelse maxEval <= 0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid cubature options")
        else ()
      val d = validateBox (whereName, lower, upper)
      val () =
        if d > 15 then
          MathError.raiseError (MathError.Domain, whereName,
            "Genz-Malik cubature supports dimension 1 <= d <= 15")
        else ()
    in
      if d = 1 then
        let
          val lo = RealVector.sub (lower, 0)
          val hi = RealVector.sub (upper, 0)
        in
          quad {absTol = absTol, relTol = relTol, maxSubdivisions = Int.max (1, maxEval div 42)}
               (fn x => f (RealVector.fromList [x]), Finite lo, Finite hi)
        end
      else
        let
          (* Track sign flips if any lower[i] > upper[i], or zero volume if equal *)
          val signRef = ref 1.0
          val zeroVol = ref false
          val loArr = RealArray.array (d, 0.0)
          val hiArr = RealArray.array (d, 0.0)
          fun prep i =
            if i >= d then ()
            else
              let
                val a = RealVector.sub (lower, i)
                val b = RealVector.sub (upper, i)
              in
                if Real.== (a, b) then zeroVol := true
                else if a < b then (RealArray.update (loArr, i, a); RealArray.update (hiArr, i, b))
                else (signRef := ~(!signRef); RealArray.update (loArr, i, b); RealArray.update (hiArr, i, a));
                prep (i + 1)
              end
          val () = prep 0
        in
          if !zeroVol then
            {value = 0.0, absError = 0.0, evaluations = 0, converged = true}
          else
            let
              val twoPowD = pow2Int d
              val ptsPerRule = twoPowD + 2 * d * d + 2 * d + 1
              val fd = Real.fromInt d
              val lam2 = Math.sqrt (9.0 / 70.0)
              val lam4 = Math.sqrt (9.0 / 10.0)
              val lam5 = Math.sqrt (9.0 / 19.0)
              val w1 = (12824.0 - 9120.0 * fd + 400.0 * fd * fd) / 19683.0
              val w2 = 980.0 / 6561.0
              val w3 = (1820.0 - 400.0 * fd) / 19683.0
              val w4 = 200.0 / 19683.0
              val w5 = 6859.0 / (19683.0 * Real.fromInt twoPowD)
              val wp1 = (729.0 - 950.0 * fd + 50.0 * fd * fd) / 729.0
              val wp2 = 245.0 / 486.0
              val wp3 = (265.0 - 100.0 * fd) / 1458.0
              val wp4 = 25.0 / 729.0

              val evals = ref 0
              val ptBuf = RealArray.array (d, 0.0)

              fun evalPt () : real =
                let
                  val y = f (RealArray.vector ptBuf)
                  val () = evals := !evals + 1
                in
                  if Real.isFinite y then y
                  else MathError.raiseError (MathError.Domain, whereName, "integrand returned non-finite value")
                end

              (* Evaluate Genz-Malik degree-7/5 rule on hyper-rectangle (center, half) *)
              fun evalRegion (center : RealVector.vector, half : RealVector.vector) =
                let
                  fun setCenter () =
                    let
                      fun lp i =
                        if i >= d then ()
                        else (RealArray.update (ptBuf, i, RealVector.sub (center, i)); lp (i + 1))
                    in lp 0 end
                  val () = setCenter ()
                  val f0 = evalPt ()
                  (* Volume = prod_i (2 * half[i]) *)
                  val vol =
                    let
                      fun lp (i, acc) =
                        if i >= d then acc
                        else lp (i + 1, acc * 2.0 * RealVector.sub (half, i))
                    in lp (0, 1.0) end

                  (* Generators (+/- lam2, 0...) and (+/- lam4, 0...) + 4th divided differences *)
                  val sum2 = ref 0.0
                  val sum3 = ref 0.0
                  val bestAxis = ref 0
                  val maxDiv = ref ~1.0
                  fun axisLoop i =
                    if i >= d then ()
                    else
                      let
                        val ci = RealVector.sub (center, i)
                        val hi = RealVector.sub (half, i)
                        val () = RealArray.update (ptBuf, i, ci + lam2 * hi)
                        val fp2 = evalPt ()
                        val () = RealArray.update (ptBuf, i, ci - lam2 * hi)
                        val fm2 = evalPt ()
                        val s2i = fp2 + fm2
                        val () = RealArray.update (ptBuf, i, ci + lam4 * hi)
                        val fp4 = evalPt ()
                        val () = RealArray.update (ptBuf, i, ci - lam4 * hi)
                        val fm4 = evalPt ()
                        val s4i = fp4 + fm4
                        val () = RealArray.update (ptBuf, i, ci)
                        val div4 = Real.abs ((s4i - 2.0 * f0) - 7.0 * (s2i - 2.0 * f0))
                      in
                        sum2 := !sum2 + s2i;
                        sum3 := !sum3 + s4i;
                        if div4 > !maxDiv orelse (Real.== (div4, !maxDiv) andalso hi > RealVector.sub (half, !bestAxis)) then
                          (maxDiv := div4; bestAxis := i)
                        else ();
                        axisLoop (i + 1)
                      end
                  val () = axisLoop 0

                  (* Generator (+/- lam4, +/- lam4, 0...) *)
                  val sum4 = ref 0.0
                  fun pairI i =
                    if i >= d - 1 then ()
                    else
                      let
                        val ci = RealVector.sub (center, i)
                        val dxi = lam4 * RealVector.sub (half, i)
                        fun pairJ j =
                          if j >= d then ()
                          else
                            let
                              val cj = RealVector.sub (center, j)
                              val dxj = lam4 * RealVector.sub (half, j)
                              val () = RealArray.update (ptBuf, i, ci + dxi)
                              val () = RealArray.update (ptBuf, j, cj + dxj)
                              val v1 = evalPt ()
                              val () = RealArray.update (ptBuf, j, cj - dxj)
                              val v2 = evalPt ()
                              val () = RealArray.update (ptBuf, i, ci - dxi)
                              val v3 = evalPt ()
                              val () = RealArray.update (ptBuf, j, cj + dxj)
                              val v4 = evalPt ()
                              val () = RealArray.update (ptBuf, j, cj)
                            in
                              sum4 := !sum4 + (v1 + v2 + v3 + v4);
                              pairJ (j + 1)
                            end
                      in
                        pairJ (i + 1);
                        RealArray.update (ptBuf, i, ci);
                        pairI (i + 1)
                      end
                  val () = pairI 0

                  (* Generator (+/- lam5, ..., +/- lam5): 2^d corners *)
                  val sum5 = ref 0.0
                  fun corners coord =
                    if coord >= d then
                      sum5 := !sum5 + evalPt ()
                    else
                      let
                        val ci = RealVector.sub (center, coord)
                        val dx = lam5 * RealVector.sub (half, coord)
                      in
                        RealArray.update (ptBuf, coord, ci + dx);
                        corners (coord + 1);
                        RealArray.update (ptBuf, coord, ci - dx);
                        corners (coord + 1)
                      end
                  val () = corners 0

                  val res7 = vol * (w1 * f0 + w2 * (!sum2) + w3 * (!sum3) + w4 * (!sum4) + w5 * (!sum5))
                  val res5 = vol * (wp1 * f0 + wp2 * (!sum2) + wp3 * (!sum3) + wp4 * (!sum4))
                  (* Free embedded degree-3 null-rule safeguard (DCUHRE) against accidental zero crossing of |res7 - res5| *)
                  val w3Deg3 = 5.0 / 27.0
                  val w1Deg3 = 1.0 - 2.0 * fd * w3Deg3
                  val w2Deg3 = 35.0 / 27.0
                  val w1Deg3b = 1.0 - 2.0 * fd * w2Deg3
                  val res3a = vol * (w1Deg3 * f0 + w3Deg3 * (!sum3))
                  val res3b = vol * (w1Deg3b * f0 + w2Deg3 * (!sum2))
                  val e5 = Real.abs (res7 - res5)
                  val e3 = Real.max (Real.abs (res5 - res3a), Real.abs (res5 - res3b))
                  val refScale = Real.max (Real.abs res7, vol * Real.abs f0)
                  (* Dimensionally consistent O(h^8) safeguard matching degree-7 order against accidental zero of e5 *)
                  val quadGuard = if refScale > uflow then (e3 * e3) / refScale else 0.0
                  val rawErr = Real.max (e5, quadGuard)
                  val err = Real.max (rawErr, 16.0 * epsMach * Real.abs res7)
                in
                  {center = center, half = half, value = res7, absError = err, splitAxis = !bestAxis}
                end

              val initCenter = RealVector.tabulate (d, fn i => 0.5 * (RealArray.sub (loArr, i) + RealArray.sub (hiArr, i)))
              val initHalf = RealVector.tabulate (d, fn i => 0.5 * (RealArray.sub (hiArr, i) - RealArray.sub (loArr, i)))
            in
              if ptsPerRule > maxEval then
                {value = 0.0, absError = oflow, evaluations = 0, converged = false}
              else
                let
                  val first = evalRegion (initCenter, initHalf)
                  val maxRegions = Int.max (2, (maxEval div ptsPerRule) + 2)
                  val heap = Array.array (maxRegions, first)
                  val heapSize = ref 1

                  fun swap (i, j) =
                    let val t = Array.sub (heap, i)
                    in Array.update (heap, i, Array.sub (heap, j)); Array.update (heap, j, t) end

                  fun siftUp idx =
                    if idx <= 0 then ()
                    else
                      let val p = (idx - 1) div 2
                      in
                        if #absError (Array.sub (heap, idx)) > #absError (Array.sub (heap, p)) then
                          (swap (idx, p); siftUp p)
                        else ()
                      end

                  fun siftDown idx =
                    let
                      val sz = !heapSize
                      val l = 2 * idx + 1
                      val r = l + 1
                      val largest1 =
                        if l < sz andalso #absError (Array.sub (heap, l)) > #absError (Array.sub (heap, idx)) then l
                        else idx
                      val largest =
                        if r < sz andalso #absError (Array.sub (heap, r)) > #absError (Array.sub (heap, largest1)) then r
                        else largest1
                    in
                      if largest <> idx then (swap (idx, largest); siftDown largest)
                      else ()
                    end

                  fun push reg =
                    let val idx = !heapSize
                    in
                      Array.update (heap, idx, reg);
                      heapSize := idx + 1;
                      siftUp idx
                    end

                  fun popMax () =
                    let
                      val top = Array.sub (heap, 0)
                      val last = !heapSize - 1
                    in
                      heapSize := last;
                      if last > 0 then
                        (Array.update (heap, 0, Array.sub (heap, last));
                         siftDown 0)
                      else ();
                      top
                    end

                  val totalVal = ref (#value first)
                  val totalErr = ref (#absError first)

                  fun exactHeapTotals () =
                    let
                      val sz = !heapSize
                      fun lp (i, s, c, e) =
                        if i >= sz then (s + c, e)
                        else
                          let
                            val reg = Array.sub (heap, i)
                            val (s', er) = DotAcc.twoSum (s, #value reg)
                          in
                            lp (i + 1, s', c + er, e + #absError reg)
                          end
                    in lp (0, 0.0, 0.0, 0.0) end

                  fun loop () =
                    let
                      val tol = Real.max (absTol, relTol * Real.abs (!totalVal))
                    in
                      if !totalErr <= tol then true
                      else if !evals + 2 * ptsPerRule > maxEval orelse !heapSize + 1 >= maxRegions then false
                      else
                        let
                          val reg = popMax ()
                          val ax = #splitAxis reg
                          val halfAx = 0.5 * RealVector.sub (#half reg, ax)
                        in
                          if halfAx <= 16.0 * epsMach * Real.max (1.0, Real.abs (RealVector.sub (#center reg, ax))) then
                            (push reg; false)
                          else
                            let
                              val newHalf = RealVector.tabulate (d, fn i =>
                                if i = ax then halfAx else RealVector.sub (#half reg, i))
                              val cLeft = RealVector.tabulate (d, fn i =>
                                if i = ax then RealVector.sub (#center reg, i) - halfAx else RealVector.sub (#center reg, i))
                              val cRight = RealVector.tabulate (d, fn i =>
                                if i = ax then RealVector.sub (#center reg, i) + halfAx else RealVector.sub (#center reg, i))
                              val rLeft = evalRegion (cLeft, newHalf)
                              val rRight = evalRegion (cRight, newHalf)
                            in
                              totalVal := !totalVal + (#value rLeft + #value rRight - #value reg);
                              totalErr := Real.max (0.0, !totalErr + (#absError rLeft + #absError rRight - #absError reg));
                              push rLeft;
                              push rRight;
                              loop ()
                            end
                        end
                    end

                  val conv = loop ()
                  val (finV, finE) = exactHeapTotals ()
                in
                  {value = (!signRef) * finV,
                   absError = finE,
                   evaluations = !evals,
                   converged = conv}
                end
            end
        end
    end

  (* ---- Smolyak Sparse Grids (NAG d01es) over Nested Clenshaw-Curtis & Kronrod-Patterson ---- *)

  (* Verified 18-digit Gauss-Kronrod-Patterson nested non-negative nodes and weights (levels 1..5: n=1,3,7,15,31). *)
  val kpNodesPos : RealVector.vector vector = Vector.fromList [
    RealVector.fromList [0.0],
    RealVector.fromList [0.0, 0.774596669241483377],
    RealVector.fromList [0.0, 0.434243749346802558, 0.774596669241483377, 0.960491268708020283],
    RealVector.fromList [
      0.0, 0.223386686428966882, 0.434243749346802558, 0.621102946737226403,
      0.774596669241483377, 0.888459232872256999, 0.960491268708020283, 0.993831963212755022
    ],
    RealVector.fromList [
      0.0, 0.112488943133186626, 0.223386686428966882, 0.331135393257976833,
      0.434243749346802558, 0.531319743644375624, 0.621102946737226403, 0.702496206491527079,
      0.774596669241483377, 0.836725938168868736, 0.888459232872256999, 0.929654857429740057,
      0.960491268708020283, 0.981531149553740107, 0.993831963212755022, 0.999098124967667598
    ]
  ]

  val kpWeightsPos : RealVector.vector vector = Vector.fromList [
    RealVector.fromList [2.0],
    RealVector.fromList [0.888888888888888889, 0.555555555555555556],
    RealVector.fromList [0.450916538658474142, 0.401397414775962223, 0.268488089868333441, 0.104656226026467265],
    RealVector.fromList [
      0.225510499798206687, 0.219156858401587496, 0.200628529376989021, 0.171511909136391381,
      0.134415255243784220, 0.0929271953151245377, 0.0516032829970797397, 0.0170017196299402603
    ],
    RealVector.fromList [
      0.112755256720768692, 0.111956873020953457, 0.109578421055924638, 0.105669893580234810,
      0.100314278611795579, 0.0936271099812644736, 0.0857559200499903512, 0.0768796204990035310,
      0.0672077542959907035, 0.0569795094941233574, 0.0464628932617579865, 0.0359571033071293221,
      0.0258075980961766536, 0.0164460498543878109, 0.00843456573932110625, 0.00254478079156187442
    ]
  ]

  (* Build birth-layer nested 1D node descriptors up to level maxL (1-based birth level b = 1..maxL).
     Each entry {x, ws} holds coordinate x in [-1, 1] and ws[r - b] = weight at level r (r = b..maxL). *)
  fun buildBirthLayers (rule : sparse_rule, maxL : int) : {x : real, ws : RealVector.vector} vector vector =
    case rule of
      NestedClenshawCurtis =>
        let
          (* Precompute CC rules for levels 1..maxL (n_1 = 1, n_k = 2^(k-1) + 1) *)
          val ccRules = Vector.tabulate (maxL, fn r0 =>
            let val r = r0 + 1
            in clenshawCurtis (if r = 1 then 1 else pow2Int (r - 1) + 1) end)
          fun weightAt (r : int, j : int) =
            RealVector.sub (#weights (Vector.sub (ccRules, r - 1)), j)
          fun nodeAt (r : int, j : int) =
            RealVector.sub (#nodes (Vector.sub (ccRules, r - 1)), j)
          fun layer b =
            if b = 1 then
              (* x = 0.0: at level 1 idx=0; at level r>=2 idx=2^(r-2) *)
              Vector.fromList [{
                x = 0.0,
                ws = RealVector.tabulate (maxL, fn r0 =>
                  let val r = r0 + 1
                  in weightAt (r, if r = 1 then 0 else pow2Int (r - 2)) end)
              }]
            else if b = 2 then
              (* x = -1.0 (idx 0) and x = +1.0 (idx 2^(r-1)) *)
              let
                val wsEnd = RealVector.tabulate (maxL - 1, fn dr => weightAt (2 + dr, 0))
              in
                Vector.fromList [{x = ~1.0, ws = wsEnd}, {x = 1.0, ws = wsEnd}]
              end
            else
              (* Odd indices j = 1, 3, ..., 2^(b-1) - 1; at level r >= b sits at j * 2^(r - b) *)
              let
                val count = pow2Int (b - 2)
              in
                Vector.tabulate (count, fn p =>
                  let
                    val j = 2 * p + 1
                    val x = nodeAt (b, j)
                    val ws = RealVector.tabulate (maxL - b + 1, fn dr =>
                      weightAt (b + dr, j * pow2Int dr))
                  in
                    {x = x, ws = ws}
                  end)
              end
        in
          Vector.tabulate (maxL, fn b0 => layer (b0 + 1))
        end
    | KronrodPatterson =>
        let
          fun kpWeight (r : int, posIdx : int) =
            RealVector.sub (Vector.sub (kpWeightsPos, r - 1), posIdx)
          fun kpNode (r : int, posIdx : int) =
            RealVector.sub (Vector.sub (kpNodesPos, r - 1), posIdx)
          fun layer b =
            if b = 1 then
              Vector.fromList [{
                x = 0.0,
                ws = RealVector.tabulate (maxL, fn r0 => kpWeight (r0 + 1, 0))
              }]
            else
              (* Odd positive indices pIdx = 1, 3, ..., 2^(b-1) - 1; both -x and +x! *)
              let
                val posCount = pow2Int (b - 2)
              in
                Vector.tabulate (2 * posCount, fn q =>
                  let
                    val pIdx = 2 * (q div 2) + 1
                    val xAbs = kpNode (b, pIdx)
                    val x = if (q mod 2) = 0 then ~xAbs else xAbs
                    val ws = RealVector.tabulate (maxL - b + 1, fn dr =>
                      kpWeight (b + dr, pIdx * pow2Int dr))
                  in
                    {x = x, ws = ws}
                  end)
              end
        in
          Vector.tabulate (maxL, fn b0 => layer (b0 + 1))
        end

  fun sparseGrid {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector,
                  level : int, rule : sparse_rule, maxEval : int} : quad_result =
    let
      val whereName = "Integrate.sparseGrid"
      val d = validateBox (whereName, lower, upper)
      val () =
        if level < 1 then
          MathError.raiseError (MathError.Domain, whereName, "Smolyak level must be at least 1")
        else if maxEval < 1 then
          MathError.raiseError (MathError.Domain, whereName, "maxEval must be positive")
        else ()
      val () =
        case rule of
          KronrodPatterson =>
            if level > 5 then
              MathError.raiseError (MathError.Domain, whereName,
                "KronrodPatterson sparse grid supports levels 1..5")
            else ()
        | NestedClenshawCurtis =>
            if level > 10 then
              MathError.raiseError (MathError.Domain, whereName,
                "NestedClenshawCurtis sparse grid supports levels 1..10")
            else ()

      val layers = buildBirthLayers (rule, level)
      val layerCounts = Vector.tabulate (level, fn b0 => Real.fromInt (Vector.length (Vector.sub (layers, b0))))

      (* Exact unique node count DP in real arithmetic before any allocation/evaluation! *)
      val exactNodeCountReal =
        let
          val dp = RealArray.array (level, 0.0)
          val () = RealArray.update (dp, 0, 1.0)
          fun addDim coord =
            if coord >= d then ()
            else
              let
                val nextDp = RealArray.array (level, 0.0)
                fun fillS s =
                  if s >= level then ()
                  else
                    let
                      fun sumB (b0, acc) =
                        if b0 > s then acc
                        else sumB (b0 + 1, acc + RealArray.sub (dp, s - b0) * Vector.sub (layerCounts, b0))
                    in
                      RealArray.update (nextDp, s, sumB (0, 0.0));
                      fillS (s + 1)
                    end
                val () = fillS 0
                fun copyS s =
                  if s >= level then ()
                  else (RealArray.update (dp, s, RealArray.sub (nextDp, s)); copyS (s + 1))
              in
                copyS 0;
                addDim (coord + 1)
              end
          val () = addDim 0
          fun sumAll (s, acc) =
            if s >= level then acc
            else sumAll (s + 1, acc + RealArray.sub (dp, s))
        in
          sumAll (0, 0.0)
        end

      val () =
        if exactNodeCountReal > Real.fromInt maxEval then
          MathError.raiseError (MathError.Budget, whereName,
            "Smolyak sparse grid node count exceeds maxEval budget")
        else ()

      (* Precompute signed binomial coefficients (-1)^k * C(d - 1, k) for k = 0..level-1 *)
      val signedBinom = RealArray.array (level, 0.0)
      fun buildBinom (k, cur) =
        if k >= level then ()
        else
          let
            val v = if k <= d - 1 then cur else 0.0
            val () = RealArray.update (signedBinom, k, if (k mod 2) = 0 then v else ~v)
            val nextCur =
              if k + 1 <= d - 1 then cur * Real.fromInt (d - 1 - k) / Real.fromInt (k + 1)
              else 0.0
          in
            buildBinom (k + 1, nextCur)
          end
      val () = buildBinom (0, 1.0)

      val halfWidths = RealVector.tabulate (d, fn i => 0.5 * (RealVector.sub (upper, i) - RealVector.sub (lower, i)))
      val centers = RealVector.tabulate (d, fn i => 0.5 * (RealVector.sub (lower, i) + RealVector.sub (upper, i)))
      val jac = RealVector.foldl (op *) 1.0 halfWidths

      val ptBuf = RealArray.array (d, 0.0)
      val sumL = ref 0.0
      val compL = ref 0.0
      val sumLm1 = ref 0.0
      val compLm1 = ref 0.0
      val evals = ref 0

      (* Enumerate coordinates j = 0..d-1 tracking remaining slack rem = (level - 1) - sum_{i<j}(b_i - 1)
         and running weight-polynomial poly[0..rem]! *)
      fun enumCoord (j : int, rem : int, poly : RealVector.vector) : unit =
        if j = d then
          let
            val y = f (RealArray.vector ptBuf)
            val () =
              if Real.isFinite y then ()
              else MathError.raiseError (MathError.Domain, whereName, "integrand returned non-finite value")
            val () = evals := !evals + 1
            (* Smolyak weight at level L: sum_{e=0}^{rem} signedBinom[rem - e] * poly[e] *)
            fun accumW (e, lim, shift, acc) =
              if e > lim then acc
              else accumW (e + 1, lim, shift, acc + RealArray.sub (signedBinom, shift - e) * RealVector.sub (poly, e))
            val wL = accumW (0, rem, rem, 0.0)
            val (sL', eL') = DotAcc.twoSum (!sumL, wL * y)
            val () = (sumL := sL'; compL := !compL + eL')
          in
            if level >= 2 andalso rem >= 1 then
              let
                val wLm1 = accumW (0, rem - 1, rem - 1, 0.0)
                val (sM', eM') = DotAcc.twoSum (!sumLm1, wLm1 * y)
              in
                sumLm1 := sM';
                compLm1 := !compLm1 + eM'
              end
            else ()
          end
        else
          let
            val cj = RealVector.sub (centers, j)
            val hj = RealVector.sub (halfWidths, j)
            fun tryBirth b0 =
              if b0 > rem then ()
              else
                let
                  val remNext = rem - b0
                  val nodesB = Vector.sub (layers, b0)
                  val nNodes = Vector.length nodesB
                  fun tryNode p =
                    if p >= nNodes then ()
                    else
                      let
                        val {x, ws} = Vector.sub (nodesB, p)
                        val () = RealArray.update (ptBuf, j, cj + hj * x)
                        (* Convolve poly[0..remNext] with ws[0..remNext] truncated to length remNext + 1 *)
                        val nextPoly = RealVector.tabulate (remNext + 1, fn deg =>
                          let
                            fun conv (a, acc) =
                              if a > deg then acc
                              else conv (a + 1, acc + RealVector.sub (poly, a) * RealVector.sub (ws, deg - a))
                          in conv (0, 0.0) end)
                      in
                        enumCoord (j + 1, remNext, nextPoly);
                        tryNode (p + 1)
                      end
                in
                  tryNode 0;
                  tryBirth (b0 + 1)
                end
          in
            tryBirth 0
          end

      val initPoly = RealVector.tabulate (level, fn i => if i = 0 then 1.0 else 0.0)
      val () = enumCoord (0, level - 1, initPoly)
      val valL = jac * (!sumL + !compL)
      val valLm1 = jac * (!sumLm1 + !compLm1)
      val errEst =
        if level >= 2 then Real.max (Real.abs (valL - valLm1), 16.0 * epsMach * Real.abs valL)
        else 0.0
    in
      {value = valL,
       absError = errEst,
       evaluations = !evals,
       converged = true}
    end

  (* ---- Explicit-RNG Monte Carlo (d01gb) and randomized QMC (d01xb) ---- *)

  fun quadMc {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector,
              samples : int, antithetic : bool, rng : Random.gen} : mc_result =
    let
      val whereName = "Integrate.quadMc"
      val d = validateBox (whereName, lower, upper)
      val () =
        if samples < 1 then
          MathError.raiseError (MathError.Domain, whereName, "samples must be at least 1")
        else ()
      val spans = RealVector.tabulate (d, fn i => RealVector.sub (upper, i) - RealVector.sub (lower, i))
      val vol = RealVector.foldl (op *) 1.0 spans
      val rngRef = ref rng
      val evals = ref 0
      val xBuf1 = RealArray.array (d, 0.0)
      val xBuf2 = RealArray.array (d, 0.0)

      fun evalBuf buf =
        let
          val y = f (RealArray.vector buf)
          val () = evals := !evals + 1
        in
          if Real.isFinite y then y
          else MathError.raiseError (MathError.Domain, whereName, "integrand returned non-finite value")
        end

      val nGroups = if antithetic then Int.max (1, samples div 2) else samples
      fun run (k, mean, m2) =
        if k >= nGroups then (mean, m2)
        else
          let
            fun drawCoord i =
              if i >= d then ()
              else
                let
                  val (u, g') = Random.real (!rngRef)
                  val () = rngRef := g'
                  val lo = RealVector.sub (lower, i)
                  val sp = RealVector.sub (spans, i)
                in
                  RealArray.update (xBuf1, i, lo + sp * u);
                  if antithetic then RealArray.update (xBuf2, i, lo + sp * (1.0 - u)) else ();
                  drawCoord (i + 1)
                end
            val () = drawCoord 0
            val yk =
              if antithetic then 0.5 * (evalBuf xBuf1 + evalBuf xBuf2)
              else evalBuf xBuf1
            val fk = Real.fromInt (k + 1)
            val delta = yk - mean
            val mean' = mean + delta / fk
            val delta2 = yk - mean'
          in
            run (k + 1, mean', m2 + delta * delta2)
          end
      val (mean, m2) = run (0, 0.0, 0.0)
      val stdErr =
        if nGroups <= 1 then 0.0
        else
          let val variance = m2 / Real.fromInt (nGroups - 1)
          in Real.abs vol * Math.sqrt (variance / Real.fromInt nGroups) end
    in
      {value = vol * mean,
       absError = stdErr,
       evaluations = !evals,
       rng = !rngRef}
    end

  fun quadQmc {f : RealVector.vector -> real, lower : RealVector.vector, upper : RealVector.vector,
               samples : int, shifts : int, sequence : Qmc.sequence, rng : Random.gen} : mc_result =
    let
      val whereName = "Integrate.quadQmc"
      val d = validateBox (whereName, lower, upper)
      val () =
        if samples < 1 then
          MathError.raiseError (MathError.Domain, whereName, "samples must be at least 1")
        else if shifts < 1 then
          MathError.raiseError (MathError.Domain, whereName, "shifts must be at least 1")
        else ()
      val spans = RealVector.tabulate (d, fn i => RealVector.sub (upper, i) - RealVector.sub (lower, i))
      val vol = RealVector.foldl (op *) 1.0 spans
      val evals = ref 0
      val ptBuf = RealArray.array (d, 0.0)

      fun evalQmcPt (u : RealVector.vector) : real =
        let
          fun mapCoord i =
            if i >= d then ()
            else
              (RealArray.update (ptBuf, i, RealVector.sub (lower, i) + RealVector.sub (spans, i) * RealVector.sub (u, i));
               mapCoord (i + 1))
          val () = mapCoord 0
          val y = f (RealArray.vector ptBuf)
          val () = evals := !evals + 1
        in
          if Real.isFinite y then y
          else MathError.raiseError (MathError.Domain, whereName, "integrand returned non-finite value")
        end

      fun runShifts (sIdx, gCur, mean, m2) =
        if sIdx >= shifts then (gCur, mean, m2)
        else
          let
            val (gNext, gShift) = Random.split gCur
            val scramble =
              case sequence of
                Qmc.Sobol => Qmc.OwenScramble gShift
              | Qmc.Niederreiter => Qmc.OwenScramble gShift
              | _ => Qmc.DigitalShift gShift
            val q0 = Qmc.init {sequence = sequence, dim = d, scrambling = scramble, skip = 0}
            fun sumSamples (k, qState, acc, comp) =
              if k >= samples then (acc + comp) / Real.fromInt samples
              else
                let
                  val (u, qNext) = Qmc.next qState
                  val y = evalQmcPt u
                  val (acc', e) = DotAcc.twoSum (acc, y)
                in
                  sumSamples (k + 1, qNext, acc', comp + e)
                end
            val est = vol * sumSamples (0, q0, 0.0, 0.0)
            val fk = Real.fromInt (sIdx + 1)
            val delta = est - mean
            val mean' = mean + delta / fk
            val delta2 = est - mean'
          in
            runShifts (sIdx + 1, gNext, mean', m2 + delta * delta2)
          end
      val (gFinal, mean, m2) = runShifts (0, rng, 0.0, 0.0)
      val stdErr =
        if shifts <= 1 then 0.0
        else Math.sqrt ((m2 / Real.fromInt (shifts - 1)) / Real.fromInt shifts)
    in
      {value = mean,
       absError = stdErr,
       evaluations = !evals,
       rng = gFinal}
    end
end
