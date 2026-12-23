(* Adaptive QUADPACK QAGS/QAGI 21-point Gauss-Kronrod quadrature with Wynn
   epsilon-algorithm extrapolation, plus Golub-Welsch Gaussian quadrature.

   Implements: INTEGRATE *)
structure Integrate :> INTEGRATE =
struct
  datatype bound =
      Finite of real
    | NegInf
    | PosInf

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

  val defaultQuadOpts : quad_opts = {
    absTol = 1.0e~10,
    relTol = 1.0e~10,
    maxSubdivisions = 100
  }

  val epsMach = 2.2204460492503131e~16
  val uflow = 2.2250738585072014e~308
  val oflow = 1.7976931348623157e308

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

  fun evalFinite (g : real -> real, x : real) : real =
    let val y = g x
    in if Real.isFinite y then y else raise Domain end

  fun gk21 (g : real -> real, a : real, b : real) =
    let
      val center = 0.5 * (a + b)
      val halfLen = 0.5 * (b - a)
      val dHalfLen = Real.abs halfLen
      val fc = evalFinite (g, center)
      val fv1 = Array.array (11, 0.0)
      val fv2 = Array.array (11, 0.0)
      fun sample (j, resk, resabs, resg) =
        if j > 10 then (resk, resabs, resg)
        else
          let
            val absc = halfLen * Vector.sub (xgk, j)
            val f1 = evalFinite (g, center - absc)
            val f2 = evalFinite (g, center + absc)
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

  (* Wynn's epsilon algorithm (QUADPACK dqelg) for sequence acceleration. *)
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
          val res = ref (Array.sub (epstab, n + 2))
          val absErr = ref oflow
          val limExp = 50
          fun outer i =
            if i > newElm then ()
            else
              let
                val k2 = !k1 - 1
                val k3 = !k1 - 2
                val e0 = Array.sub (epstab, k3)
                val e1 = Array.sub (epstab, k2)
                val e2 = !res
                val e1Abs = Real.abs e1
                val delta2 = e2 - e1
                val err2 = Real.abs delta2
                val tol2 = Real.max (Real.abs e2, e1Abs) * epsMach
                val delta3 = e1 - e0
                val err3 = Real.abs delta3
                val tol3 = Real.max (e1Abs, Real.abs e0) * epsMach
              in
                if err2 <= tol2 andalso err3 <= tol3 then
                  (res := Array.sub (epstab, k2 + 2);
                   absErr := err2 + err3;
                   absErr := Real.max (!absErr, 5.0 * epsMach * Real.abs (!res)))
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
                              (absErr := errNow; res := resNext)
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
          val result = !res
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

  fun qagsCore (g : real -> real, a : real, b : real, absTol : real, relTol : real, maxSub : int) : quad_result =
    let
      val first = gk21 (g, a, b)
      val evals = ref 21
      val tol0 = Real.max (absTol, relTol * Real.abs (#value first))
    in
      if #absError first <= tol0 andalso Real.abs (#absError first - #resasc first) > 1.0e~30 then
        {value = #value first, absError = #absError first, evaluations = 21, converged = true}
      else if #absError first <= tol0 then
        {value = #value first, absError = #absError first, evaluations = 21, converged = true}
      else if maxSub <= 1 then
        {value = #value first, absError = #absError first, evaluations = 21, converged = false}
      else
        let
          val alist = Array.array (maxSub, 0.0)
          val blist = Array.array (maxSub, 0.0)
          val rlist = Array.array (maxSub, 0.0)
          val elist = Array.array (maxSub, 0.0)
          val level = Array.array (maxSub, 0)
          val noSplit = Array.array (maxSub, false)

          val () = Array.update (alist, 0, a)
          val () = Array.update (blist, 0, b)
          val () = Array.update (rlist, 0, #value first)
          val () = Array.update (elist, 0, #absError first)
          val () = Array.update (level, 0, 0)

          val nIntervals = ref 1
          val area = ref (#value first)
          val errSum = ref (#absError first)
          val maxLevel = ref 0
          val nrmax = ref 0

          val epstab = Array.array (54, 0.0)
          val res3la = Array.array (3, 0.0)
          val epsN = ref 0
          val epsCalls = ref 0
          val () = Array.update (epstab, 0, #value first)
          val resEps = ref (#value first)
          val errEps = ref oflow

          val small = 0.375 * Real.abs (b - a)
          val done = ref false
          val finalVal = ref (#value first)
          val finalErr = ref (#absError first)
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

          fun step () =
            if !done then ()
            else if !nIntervals >= maxSub then
              let
                val tolA = Real.max (absTol, relTol * Real.abs (!area))
                val tolE = Real.max (absTol, relTol * Real.abs (!resEps))
              in
                done := true;
                if !errEps < !errSum then
                  (finalVal := !resEps; finalErr := !errEps; conv := (!errEps <= tolE))
                else
                  (finalVal := !area; finalErr := !errSum; conv := (!errSum <= tolA))
              end
            else
              let
                val idx = pickMaxInterval ()
              in
                if idx < 0 then
                  let
                    val tolA = Real.max (absTol, relTol * Real.abs (!area))
                    val tolE = Real.max (absTol, relTol * Real.abs (!resEps))
                  in
                    done := true;
                    if !errEps < !errSum then
                      (finalVal := !resEps; finalErr := !errEps; conv := (!errEps <= tolE))
                    else
                      (finalVal := !area; finalErr := !errSum; conv := (!errSum <= tolA))
                  end
                else
                  let
                    val a1 = Array.sub (alist, idx)
                    val b2 = Array.sub (blist, idx)
                    val a2 = 0.5 * (a1 + b2)
                    val b1 = a2
                    val width = Real.abs (b2 - a1)
                    val minWidth = 100.0 * epsMach * Real.max (Real.abs a1, Real.abs b2)
                  in
                    if width <= minWidth orelse Real.== (a2, a1) orelse Real.== (a2, b2) then
                      (Array.update (noSplit, idx, true);
                       step ())
                    else
                      let
                        val q1 = gk21 (g, a1, b1)
                        val q2 = gk21 (g, a2, b2)
                        val () = evals := !evals + 42
                        val oldVal = Array.sub (rlist, idx)
                        val oldErr = Array.sub (elist, idx)
                        val oldLev = Array.sub (level, idx)
                        val newArea12 = #value q1 + #value q2
                        val newErr12 = #absError q1 + #absError q2
                        val () = area := !area + (newArea12 - oldVal)
                        val () = errSum := !errSum + (newErr12 - oldErr)
                        val newLev = oldLev + 1
                        val newIdx = !nIntervals
                        val () = nIntervals := newIdx + 1

                        val () =
                          if #absError q2 > #absError q1 then
                            (Array.update (alist, idx, a2);
                             Array.update (blist, idx, b2);
                             Array.update (rlist, idx, #value q2);
                             Array.update (elist, idx, #absError q2);
                             Array.update (level, idx, newLev);
                             Array.update (alist, newIdx, a1);
                             Array.update (blist, newIdx, b1);
                             Array.update (rlist, newIdx, #value q1);
                             Array.update (elist, newIdx, #absError q1);
                             Array.update (level, newIdx, newLev))
                          else
                            (Array.update (alist, idx, a1);
                             Array.update (blist, idx, b1);
                             Array.update (rlist, idx, #value q1);
                             Array.update (elist, idx, #absError q1);
                             Array.update (level, idx, newLev);
                             Array.update (alist, newIdx, a2);
                             Array.update (blist, newIdx, b2);
                             Array.update (rlist, newIdx, #value q2);
                             Array.update (elist, newIdx, #absError q2);
                             Array.update (level, newIdx, newLev))

                        val errTol = Real.max (absTol, relTol * Real.abs (!area))
                      in
                        if !errSum <= errTol then
                          (done := true;
                           finalVal := !area;
                           finalErr := !errSum;
                           conv := true)
                        else
                          let
                            val () =
                              if newLev > !maxLevel andalso !nIntervals >= 3 then
                                let
                                  val () = maxLevel := newLev
                                  val en = !epsN + 1
                                in
                                  if en < 50 then
                                    (epsN := en;
                                     Array.update (epstab, en, !area);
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
                              else if width < small andalso oldLev = !maxLevel then
                                (* Also feed Wynn table when deepest level narrows slowly *)
                                let val en = !epsN + 1
                                in
                                  if en < 50 andalso !nrmax = 0 then
                                    (nrmax := 1;
                                     epsN := en;
                                     Array.update (epstab, en, !area);
                                     if en >= 2 then
                                       let
                                         val (re, ae) = wynnEpsilon (epstab, epsN, res3la, epsCalls)
                                       in
                                         resEps := re;
                                         errEps := ae
                                       end
                                     else ())
                                  else nrmax := 0
                                end
                              else ()
                            val epsTol = Real.max (absTol, relTol * Real.abs (!resEps))
                          in
                            if !epsCalls >= 3 andalso !errEps <= epsTol andalso !errEps < 0.5 * !errSum then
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

  fun validateQuadOpts ({absTol, relTol, maxSubdivisions} : quad_opts) : unit =
    if not (Real.isFinite absTol) orelse absTol < 0.0
       orelse not (Real.isFinite relTol) orelse relTol < 0.0
       orelse maxSubdivisions <= 0 then
      raise Domain
    else ()

  fun quad (opts : quad_opts) (f : real -> real, a : bound, b : bound) : quad_result =
    let
      val () = validateQuadOpts opts
      val () =
        (case a of Finite x => if Real.isFinite x then () else raise Domain | _ => ();
         case b of Finite y => if Real.isFinite y then () else raise Domain | _ => ())
      val {absTol, relTol, maxSubdivisions} = opts
      fun negateRes (r : quad_result) : quad_result =
        {value = ~(#value r),
         absError = #absError r,
         evaluations = #evaluations r,
         converged = #converged r}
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
            negateRes (qagsCore (f, y, x, absTol, relTol, maxSubdivisions))
      | (Finite x, PosInf) =>
          let
            fun g t =
              let val xVal = x + (1.0 - t) / t
              in f xVal / (t * t) end
          in
            qagsCore (g, 0.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (PosInf, Finite x) =>
          negateRes (quad opts (f, Finite x, PosInf))
      | (NegInf, Finite y) =>
          let
            fun g t =
              let val xVal = y - (1.0 - t) / t
              in f xVal / (t * t) end
          in
            qagsCore (g, 0.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (Finite y, NegInf) =>
          negateRes (quad opts (f, NegInf, Finite y))
      | (NegInf, PosInf) =>
          let
            fun g t =
              let
                val denom = (1.0 - t) * (1.0 + t)
                val xVal = t / denom
                val jac = (1.0 + t * t) / (denom * denom)
              in
                f xVal * jac
              end
          in
            qagsCore (g, ~1.0, 1.0, absTol, relTol, maxSubdivisions)
          end
      | (PosInf, NegInf) =>
          negateRes (quad opts (f, NegInf, PosInf))
    end

  (* ---- Golub-Welsch Gaussian Quadrature ---- *)

  fun golubWelsch (n : int, diagFn : int -> real, offDiagFn : int -> real, logMu0 : real) =
    if n = 1 then
      {nodes = RealVector.fromList [diagFn 0],
       weights = RealVector.fromList [Math.exp logMu0]}
    else
      let
        val arr = RealArray.array (n * n, 0.0)
        fun fill i =
          if i >= n then ()
          else
            (RealArray.update (arr, i * n + i, diagFn i);
             if i + 1 < n then
               let val b = offDiagFn i
               in
                 RealArray.update (arr, i * n + (i + 1), b);
                 RealArray.update (arr, (i + 1) * n + i, b)
               end
             else ();
             fill (i + 1))
        val () = fill 0
        val jMat = Tensor.fromRealVector ([n, n], RealArray.vector arr)
        val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} jMat
        val nodes = Tensor.toRealVector values
        val weights = RealVector.tabulate (n, fn j =>
          let val v0 = Real.abs (Tensor.get (vectors, [0, j]))
          in
            if Real.== (v0, 0.0) then 0.0
            else Math.exp (logMu0 + 2.0 * Math.ln v0)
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
    if n <= 0 then raise Domain
    else
      symmetrizeRule (golubWelsch (
        n,
        fn _ => 0.0,
        fn k =>
          let val m = Real.fromInt (k + 1)
          in m / Math.sqrt (4.0 * m * m - 1.0) end,
        Math.ln 2.0
      ))

  fun gaussHermite (n : int) =
    if n <= 0 then raise Domain
    else
      symmetrizeRule (golubWelsch (
        n,
        fn _ => 0.0,
        fn k => Math.sqrt (0.5 * Real.fromInt (k + 1)),
        0.5 * Math.ln Math.pi
      ))

  fun gaussLaguerre (n : int, alpha : real) =
    if n <= 0 orelse not (Real.isFinite alpha) orelse alpha <= ~1.0 then
      raise Domain
    else
      golubWelsch (
        n,
        fn k => 2.0 * Real.fromInt k + alpha + 1.0,
        fn k =>
          let val fk1 = Real.fromInt (k + 1)
          in Math.sqrt (fk1 * (fk1 + alpha)) end,
        Special.lgamma (alpha + 1.0)
      )
end
