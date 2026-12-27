(* Zero-tensor 1D root-finding, bounded 1D scalar minimization, and multivariate
   nonlinear optimization: safeguarded Brent, Brent minimization,
   Levenberg-Marquardt nonlinear least squares, Nelder-Mead simplex search,
   L-BFGS, L-BFGS-B, OWL-QN, and Polak-Ribiere+ conjugate gradient. *)

(* Implements: OPTIMIZE *)
structure Optimize :> OPTIMIZE =
struct
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  type min1d_result = {
    argMin : real,
    value : real,
    iterations : int,
    converged : bool
  }

  type opt_result = {
    params : real vector,
    objective : real,
    iterations : int,
    converged : bool
  }

  val epsMach = 2.220446049250313e~16

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite value")

  fun checkFiniteVec (whereName : string, v : real vector) : unit =
    let
      val n = Vector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (Vector.sub (v, i))) then
          MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")
        else loop (i + 1)
    in
      loop 0
    end

  fun vecSumSq (v : real vector) : real =
    Vector.foldl (fn (x : real, acc : real) => acc + x * x) 0.0 v

  fun vecNormInf (v : real vector) : real =
    Vector.foldl (fn (x : real, acc : real) => Real.max (acc, Real.abs x)) 0.0 v

  fun vecNorm2 (v : real vector) : real =
    let
      val scale = vecNormInf v
    in
      if Real.== (scale, 0.0) then 0.0
      else
        let
          val inv = 1.0 / scale
          val s = Vector.foldl (fn (x : real, acc : real) =>
            let val u = x * inv in acc + u * u end) 0.0 v
        in
          scale * Math.sqrt s
        end
    end

  fun vecDot (a : real vector, b : real vector) : real =
    let
      val n = Vector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Vector.sub (a, i) * Vector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun vecAdd (a : real vector, b : real vector) : real vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun vecSub (a : real vector, b : real vector) : real vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun vecScale (s : real, v : real vector) : real vector =
    Vector.map (fn x => s * x) v

  fun vecAddScaled (a : real vector, s : real, b : real vector) : real vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + s * Vector.sub (b, i))

  fun isAllFiniteVec (v : real vector) : bool =
    Vector.all Real.isFinite v

  fun perturbVec (u : real vector, j : int, delta : real) : real vector =
    Vector.tabulate (Vector.length u, fn i =>
      if i = j then Vector.sub (u, i) + delta else Vector.sub (u, i))

  (* ---- Safeguarded Brent-Dekker 1D root finder ---- *)

  fun brent {f : real -> real, a : real, b : real, tol : real, maxIter : int} : root_result =
    let
      val a0 = checkFinite ("Optimize.brent", a)
      val b0 = checkFinite ("Optimize.brent", b)
      val tol0 = checkFinite ("Optimize.brent", tol)
      val () =
        if tol0 < 0.0 then
          MathError.raiseError (MathError.Domain, "Optimize.brent", "negative tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "Optimize.brent", "negative maxIter")
        else ()
      val fa0 = checkFinite ("Optimize.brent", f a0)
      val fb0 = checkFinite ("Optimize.brent", f b0)
    in
      if Real.== (fa0, 0.0) then
        {root = a0, value = fa0, iterations = 0, converged = true}
      else if Real.== (fb0, 0.0) then
        {root = b0, value = fb0, iterations = 0, converged = true}
      else if (fa0 > 0.0 andalso fb0 > 0.0) orelse (fa0 < 0.0 andalso fb0 < 0.0) then
        MathError.raiseError (MathError.Domain, "Optimize.brent", "root is not bracketed")
      else
        let
          fun loop (
              iter : int,
              ax : real, fa : real,
              bx : real, fb : real,
              cx : real, fc : real,
              d : real, e : real
            ) : root_result =
            let
              val (c1, fc1, d1, e1) =
                if (fb > 0.0 andalso fc > 0.0) orelse (fb < 0.0 andalso fc < 0.0) then
                  (ax, fa, bx - ax, bx - ax)
                else
                  (cx, fc, d, e)
              val (a2, fa2, b2, fb2, c2, fc2) =
                if Real.abs fc1 < Real.abs fb then
                  (bx, fb, c1, fc1, bx, fb)
                else
                  (ax, fa, bx, fb, c1, fc1)
              val tol1 = 2.0 * epsMach * Real.abs b2 + 0.5 * tol0
              val xm = 0.5 * (c2 - b2)
            in
              if Real.abs xm <= tol1 orelse Real.== (fb2, 0.0) then
                {root = b2, value = fb2, iterations = iter, converged = true}
              else if iter >= maxIter then
                {root = b2, value = fb2, iterations = iter, converged = false}
              else
                let
                  val (d2, e2) =
                    if Real.abs e1 >= tol1 andalso Real.abs fa2 > Real.abs fb2 then
                      let
                        val s = fb2 / fa2
                        val (pRaw, qRaw) =
                          if Real.== (a2, c2) then
                            (2.0 * xm * s, 1.0 - s)
                          else
                            let
                              val q0 = fa2 / fc2
                              val r0 = fb2 / fc2
                            in
                              (s * (2.0 * xm * q0 * (q0 - r0) - (b2 - a2) * (r0 - 1.0)),
                               (q0 - 1.0) * (r0 - 1.0) * (s - 1.0))
                            end
                        val (p, q) =
                          if pRaw > 0.0 then (pRaw, ~qRaw)
                          else (~pRaw, qRaw)
                        val cond1 = 2.0 * p < 3.0 * xm * q - Real.abs (tol1 * q)
                        val cond2 = 2.0 * p < Real.abs (e1 * q)
                      in
                        if cond1 andalso cond2 then (p / q, d1)
                        else (xm, xm)
                      end
                    else
                      (xm, xm)
                  val bNext =
                    if Real.abs d2 > tol1 then b2 + d2
                    else b2 + (if xm > 0.0 then tol1 else ~tol1)
                  val fbNext = checkFinite ("Optimize.brent", f bNext)
                in
                  loop (iter + 1, b2, fb2, bNext, fbNext, c2, fc2, d2, e2)
                end
            end
        in
          loop (0, a0, fa0, b0, fb0, a0, fa0, b0 - a0, b0 - a0)
        end
    end

  (* ---- Safeguarded Brent (1973, Ch. 5) 1D bounded minimization ---- *)

  fun brentMin {f : real -> real, a : real, b : real, tol : real, maxIter : int} : min1d_result =
    let
      val a0 = checkFinite ("Optimize.brentMin", a)
      val b0 = checkFinite ("Optimize.brentMin", b)
      val tol0 = checkFinite ("Optimize.brentMin", tol)
      val () =
        if a0 >= b0 then
          MathError.raiseError (MathError.Domain, "Optimize.brentMin", "require a < b")
        else if tol0 <= 0.0 then
          MathError.raiseError (MathError.Domain, "Optimize.brentMin", "tolerance must be positive")
        else if maxIter <= 0 then
          MathError.raiseError (MathError.Domain, "Optimize.brentMin", "maxIter must be positive")
        else ()
      val cgold = 0.3819660112501051 (* (3 - sqrt 5) / 2 *)
      val xInit = a0 + cgold * (b0 - a0)
      val fxInit = checkFinite ("Optimize.brentMin", f xInit)
      fun loop (iter : int, lo : real, hi : real,
                x : real, fx : real,
                w : real, fw : real,
                v : real, fv : real,
                d : real, e : real) : min1d_result =
        let
          val xm = 0.5 * (lo + hi)
          val tol1 = 2.0 * epsMach * Real.abs x + 0.5 * tol0
          val tol2 = 2.0 * tol1
        in
          if Real.abs (x - xm) <= tol2 - 0.5 * (hi - lo) then
            {argMin = x, value = fx, iterations = iter, converged = true}
          else if iter >= maxIter then
            {argMin = x, value = fx, iterations = iter, converged = false}
          else
            let
              val paraOpt =
                if Real.abs e > tol1 then
                  let
                    val r = (x - w) * (fx - fv)
                    val q0 = (x - v) * (fx - fw)
                    val p0 = (x - v) * q0 - (x - w) * r
                    val q1 = 2.0 * (q0 - r)
                    val (p, q) = if q1 > 0.0 then (~p0, q1) else (p0, ~q1)
                  in
                    if Real.abs p < Real.abs (0.5 * q * e)
                       andalso p > q * (lo - x)
                       andalso p < q * (hi - x) then
                      let
                        val dCand = p / q
                        val uCand = x + dCand
                        val dFinal =
                          if uCand - lo < tol2 orelse hi - uCand < tol2 then
                            if xm - x >= 0.0 then tol1 else ~tol1
                          else dCand
                      in
                        SOME (dFinal, d)
                      end
                    else NONE
                  end
                else NONE
              val (dNext, eNext) =
                case paraOpt of
                  SOME (d', e') => (d', e')
                | NONE =>
                    let val e' = if x >= xm then lo - x else hi - x
                    in (cgold * e', e') end
              val u =
                if Real.abs dNext >= tol1 then x + dNext
                else x + (if dNext >= 0.0 then tol1 else ~tol1)
              val fu = checkFinite ("Optimize.brentMin", f u)
            in
              if fu <= fx then
                let
                  val (lo', hi') = if u >= x then (x, hi) else (lo, x)
                in
                  loop (iter + 1, lo', hi', u, fu, x, fx, w, fw, dNext, eNext)
                end
              else
                let
                  val (lo', hi') = if u < x then (u, hi) else (lo, u)
                in
                  if fu <= fw orelse Real.== (w, x) then
                    loop (iter + 1, lo', hi', x, fx, u, fu, w, fw, dNext, eNext)
                  else if fu <= fv orelse Real.== (v, x) orelse Real.== (v, w) then
                    loop (iter + 1, lo', hi', x, fx, w, fw, u, fu, dNext, eNext)
                  else
                    loop (iter + 1, lo', hi', x, fx, w, fw, v, fv, dNext, eNext)
                end
            end
        end
    in
      loop (0, a0, b0, xInit, fxInit, xInit, fxInit, xInit, fxInit, 0.0, 0.0)
    end

  fun solveSmallLu (mat : RealArray.array, rhs : RealArray.array, sz : int) : RealArray.array option =
    if sz = 0 then SOME (RealArray.array (0, 0.0))
    else
      let
        val lu = RealArray.tabulate (sz * sz, fn i => RealArray.sub (mat, i))
        val b = RealArray.tabulate (sz, fn i => RealArray.sub (rhs, i))
        val maxScale =
          let
            fun lp (k, mx) =
              if k >= sz * sz then mx
              else lp (k + 1, Real.max (mx, Real.abs (RealArray.sub (lu, k))))
          in lp (0, 0.0) end
      in
        if not (Real.isFinite maxScale) orelse maxScale <= 1.0e~300 then NONE
        else
          let
            val epsPiv = 1.0e~14 * maxScale
            fun elim col =
              if col >= sz then true
              else
                let
                  fun findPiv (r, bestR, bestV) =
                    if r >= sz then (bestR, bestV)
                    else
                      let val v = Real.abs (RealArray.sub (lu, r * sz + col))
                      in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                  val (pivRow, pivVal) = findPiv (col, col, ~1.0)
                in
                  if not (Real.isFinite pivVal) orelse pivVal <= epsPiv then false
                  else
                    let
                      val () =
                        if pivRow <> col then
                          let
                            fun sw j =
                              if j >= sz then ()
                              else
                                let
                                  val ia = col * sz + j
                                  val ib = pivRow * sz + j
                                  val t = RealArray.sub (lu, ia)
                                in
                                  RealArray.update (lu, ia, RealArray.sub (lu, ib));
                                  RealArray.update (lu, ib, t);
                                  sw (j + 1)
                                end
                            val tb = RealArray.sub (b, col)
                          in
                            sw col;
                            RealArray.update (b, col, RealArray.sub (b, pivRow));
                            RealArray.update (b, pivRow, tb)
                          end
                        else ()
                      val piv = RealArray.sub (lu, col * sz + col)
                      fun subRows r =
                        if r >= sz then ()
                        else
                          let
                            val fac = RealArray.sub (lu, r * sz + col) / piv
                            fun subCols j =
                              if j >= sz then ()
                              else
                                (RealArray.update (lu, r * sz + j,
                                   RealArray.sub (lu, r * sz + j) - fac * RealArray.sub (lu, col * sz + j));
                                 subCols (j + 1))
                          in
                            if not (Real.== (fac, 0.0)) then
                              (subCols (col + 1);
                               RealArray.update (b, r, RealArray.sub (b, r) - fac * RealArray.sub (b, col)))
                            else ();
                            subRows (r + 1)
                          end
                    in
                      subRows (col + 1);
                      elim (col + 1)
                    end
                end
          in
            if not (elim 0) then NONE
            else
              let
                val x = RealArray.array (sz, 0.0)
                fun bwd r =
                  if r < 0 then ()
                  else
                    let
                      val rowOff = r * sz
                      fun sumCols (j, acc) =
                        if j >= sz then acc
                        else sumCols (j + 1, acc + RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
                      val v = (RealArray.sub (b, r) - sumCols (r + 1, 0.0)) / RealArray.sub (lu, rowOff + r)
                    in
                      RealArray.update (x, r, v);
                      bwd (r - 1)
                    end
              in
                bwd (sz - 1);
                if RealArray.all Real.isFinite x then SOME x else NONE
              end
          end
      end

  (* ---- Levenberg-Marquardt nonlinear least squares ---- *)

  fun levenbergMarquardt {
      residuals : real vector -> real vector,
      initial : real vector,
      tol : real,
      maxIter : int
    } : opt_result =
    let
      val dim = Vector.length initial
      val () =
        if dim = 0 then
          MathError.raiseError (MathError.Domain, "Optimize.levenbergMarquardt", "empty initial vector")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, "Optimize.levenbergMarquardt", "invalid tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "Optimize.levenbergMarquardt", "negative maxIter")
        else checkFiniteVec ("Optimize.levenbergMarquardt", initial)
      val r0 = residuals initial
      val nRes = Vector.length r0
      val () =
        if nRes = 0 then
          MathError.raiseError (MathError.Domain, "Optimize.levenbergMarquardt", "empty residual vector")
        else checkFiniteVec ("Optimize.levenbergMarquardt", r0)
      val sse0 = checkFinite ("Optimize.levenbergMarquardt", vecSumSq r0)
      val invN = 1.0 / Real.fromInt nRes

      fun evalResidualsStrict (u : real vector) : real vector =
        let
          val rv = residuals u
          val () =
            if Vector.length rv <> nRes then
              MathError.raiseError (MathError.DimensionMismatch, "Optimize.levenbergMarquardt",
                "inconsistent residual vector length")
            else checkFiniteVec ("Optimize.levenbergMarquardt", rv)
        in
          rv
        end

      fun loop (iter : int, u : real vector, r : real vector, sse : real, lambda : real) : opt_result =
        if Math.sqrt (sse * invN) <= tol then
          {params = u, objective = 0.5 * sse, iterations = iter, converged = true}
        else if iter >= maxIter then
          {params = u, objective = 0.5 * sse, iterations = iter, converged = false}
        else
          let
            val jacCols = Vector.tabulate (dim, fn j =>
              let
                val uj = Vector.sub (u, j)
                val h = 1.0e~6 * Real.max (1.0, Real.abs uj)
                val rP = evalResidualsStrict (perturbVec (u, j, h))
                val rM = evalResidualsStrict (perturbVec (u, j, ~h))
                val inv2h = 0.5 / h
              in
                Vector.tabulate (nRes, fn i => (Vector.sub (rP, i) - Vector.sub (rM, i)) * inv2h)
              end)
            val aData = Array.array (dim * dim, 0.0)
            val negGrad = Array.array (dim, 0.0)
            fun fillNormal j =
              if j >= dim then ()
              else
                let
                  val colJ = Vector.sub (jacCols, j)
                  fun dotWith (other : real vector) =
                    let
                      fun go (i, acc) =
                        if i >= nRes then acc
                        else go (i + 1, acc + Vector.sub (colJ, i) * Vector.sub (other, i))
                    in go (0, 0.0) end
                  val () = Array.update (negGrad, j, ~(dotWith r))
                  fun fillRow k =
                    if k >= dim then ()
                    else
                      let val v = dotWith (Vector.sub (jacCols, k))
                      in
                        Array.update (aData, j * dim + k, v);
                        Array.update (aData, k * dim + j, v);
                        fillRow (k + 1)
                      end
                in
                  fillRow j;
                  fillNormal (j + 1)
                end
            val () = fillNormal 0
            val rhs = Vector.tabulate (dim, fn j => Array.sub (negGrad, j))
            val gradInf = vecNormInf rhs
          in
            if gradInf < 1.0e~15 then
              {params = u, objective = 0.5 * sse, iterations = iter, converged = true}
            else
              let
                fun tryStep (tries : int, lam : real) : (real vector * real vector * real * real) option =
                  if tries >= 10 orelse lam > 1.0e12 then NONE
                  else
                    let
                      val mat = RealArray.tabulate (dim * dim, fn k =>
                        let
                          val row = k div dim
                          val col = k mod dim
                          val base = Array.sub (aData, k)
                        in
                          if row = col then base + lam * Real.max (1.0, base)
                          else base
                        end)
                      val rhsArr = RealArray.tabulate (dim, fn i => Vector.sub (rhs, i))
                      val stepOpt : real vector option =
                        case solveSmallLu (mat, rhsArr, dim) of
                          NONE => NONE
                        | SOME sol => SOME (Vector.tabulate (dim, fn i => RealArray.sub (sol, i)))
                    in
                      case stepOpt of
                        NONE => tryStep (tries + 1, lam * 10.0)
                      | SOME delta =>
                          let
                            val uCand = vecAdd (u, delta)
                            val rCand = residuals uCand
                            val sseCand =
                              if Vector.length rCand <> nRes then Real.posInf
                              else vecSumSq rCand
                          in
                            if Real.isFinite sseCand andalso sseCand < sse then
                              SOME (uCand, rCand, sseCand, lam)
                            else
                              tryStep (tries + 1, lam * 10.0)
                          end
                    end
              in
                case tryStep (0, lambda) of
                  NONE =>
                    {params = u, objective = 0.5 * sse, iterations = iter,
                     converged = gradInf <= tol orelse Math.sqrt (sse * invN) <= tol}
                | SOME (uNew, rNew, sseNew, lamUsed) =>
                    let
                      val stepMag = vecNormInf (Vector.tabulate (dim, fn j =>
                        Vector.sub (uNew, j) - Vector.sub (u, j)))
                      val relImp = (sse - sseNew) / Real.max (1.0e~16, sse)
                    in
                      if stepMag < tol * (1.0 + vecNormInf u) andalso relImp < tol then
                        {params = uNew, objective = 0.5 * sseNew, iterations = iter + 1, converged = true}
                      else
                        loop (iter + 1, uNew, rNew, sseNew, Real.max (1.0e~9, lamUsed * 0.3))
                    end
              end
          end
    in
      loop (0, initial, r0, sse0, 1.0e~3)
    end

  (* ---- Nelder-Mead derivative-free simplex search ---- *)

  fun nelderMead {
      objective : real vector -> real,
      initial : real vector,
      step : real vector,
      tol : real,
      maxIter : int
    } : opt_result =
    let
      val dim = Vector.length initial
      val () =
        if dim = 0 then
          MathError.raiseError (MathError.Domain, "Optimize.nelderMead", "empty initial vector")
        else if Vector.length step <> dim then
          MathError.raiseError (MathError.DimensionMismatch, "Optimize.nelderMead",
            "step length does not match initial vector")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, "Optimize.nelderMead", "invalid tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "Optimize.nelderMead", "negative maxIter")
        else
          (checkFiniteVec ("Optimize.nelderMead", initial);
           checkFiniteVec ("Optimize.nelderMead", step))

      fun evalObj (u : real vector) : real =
        checkFinite ("Optimize.nelderMead", objective u)

      val nVerts = dim + 1
      val f0 = evalObj initial
      val verts : (real vector * real) array = Array.array (nVerts, (initial, f0))
      fun initV i =
        if i >= dim then ()
        else
          let
            val si = Vector.sub (step, i)
            val h =
              if Real.== (si, 0.0) then
                0.05 * Real.max (1.0, Real.abs (Vector.sub (initial, i)))
              else si
            val v = perturbVec (initial, i, h)
          in
            Array.update (verts, i + 1, (v, evalObj v));
            initV (i + 1)
          end
      val () = initV 0

      fun cmpVert ((_, a : real), (_, b : real)) = Real.compare (a, b)

      fun centroid () : real vector =
        let val invDim = 1.0 / Real.fromInt dim
        in
          Vector.tabulate (dim, fn j =>
            let
              fun sum (i, acc) =
                if i >= dim then acc * invDim
                else sum (i + 1, acc + Vector.sub (#1 (Array.sub (verts, i)), j))
            in sum (0, 0.0) end)
        end

      fun linComb (a : real, va : real vector, b : real, vb : real vector) : real vector =
        Vector.tabulate (dim, fn j => a * Vector.sub (va, j) + b * Vector.sub (vb, j))

      fun simplexDiam (bestU : real vector) : real =
        let
          fun go (i, mx) =
            if i >= nVerts then mx
            else
              let
                val ui = #1 (Array.sub (verts, i))
                fun diffInf (j, d) =
                  if j >= dim then d
                  else diffInf (j + 1, Real.max (d, Real.abs (Vector.sub (ui, j) - Vector.sub (bestU, j))))
              in
                go (i + 1, Real.max (mx, diffInf (0, 0.0)))
              end
        in
          go (1, 0.0)
        end

      fun loop iter =
        let
          val () = ArraySort.sort cmpVert verts
          val (bestU, bestF) = Array.sub (verts, 0)
          val (worstU, worstF) = Array.sub (verts, dim)
          val (_, secondWorstF) = Array.sub (verts, dim - 1)
          val xTol = Math.sqrt tol * (1.0 + vecNormInf bestU)
        in
          if (worstF - bestF) <= tol andalso simplexDiam bestU <= xTol then
            {params = bestU, objective = bestF, iterations = iter, converged = true}
          else if iter >= maxIter then
            {params = bestU, objective = bestF, iterations = iter, converged = false}
          else
            let
              val c = centroid ()
              val uRefl = linComb (2.0, c, ~1.0, worstU)
              val fRefl = evalObj uRefl
            in
              if fRefl < bestF then
                let
                  val uExp = linComb (~1.0, c, 2.0, uRefl)
                  val fExp = evalObj uExp
                in
                  if fExp < fRefl then Array.update (verts, dim, (uExp, fExp))
                  else Array.update (verts, dim, (uRefl, fRefl));
                  loop (iter + 1)
                end
              else if fRefl < secondWorstF then
                (Array.update (verts, dim, (uRefl, fRefl)); loop (iter + 1))
              else
                let
                  val (uContr, fContr) =
                    if fRefl < worstF then
                      let val uc = linComb (0.5, c, 0.5, uRefl) in (uc, evalObj uc) end
                    else
                      let val uc = linComb (0.5, c, 0.5, worstU) in (uc, evalObj uc) end
                in
                  if fContr < Real.min (fRefl, worstF) then
                    (Array.update (verts, dim, (uContr, fContr)); loop (iter + 1))
                  else
                    let
                      fun shrink i =
                        if i >= nVerts then ()
                        else
                          let
                            val ui = #1 (Array.sub (verts, i))
                            val us = linComb (0.5, bestU, 0.5, ui)
                          in
                            Array.update (verts, i, (us, evalObj us));
                            shrink (i + 1)
                          end
                    in
                      shrink 1;
                      loop (iter + 1)
                    end
                end
            end
        end
    in
      loop 0
    end

  (* ---- Unboxed RealVector / RealArray helpers ---- *)

  fun rvToBoxed (v : RealVector.vector) : real vector =
    Vector.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))

  fun boxedToRv (v : real vector) : RealVector.vector =
    RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun checkFiniteRv (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")

  fun rvNormInf (v : RealVector.vector) : real =
    RealVector.foldl (fn (x : real, acc : real) => Real.max (acc, Real.abs x)) 0.0 v

  fun rvNorm2 (v : RealVector.vector) : real =
    let
      val scale = rvNormInf v
    in
      if Real.== (scale, 0.0) then 0.0
      else
        let
          val inv = 1.0 / scale
          val s = RealVector.foldl (fn (x : real, acc : real) =>
            let val u = x * inv in acc + u * u end) 0.0 v
        in
          scale * Math.sqrt s
        end
    end

  fun rvDot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun rvSub (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) - RealVector.sub (b, i))

  fun rvScale (s : real, v : RealVector.vector) : RealVector.vector =
    RealVector.map (fn x => s * x) v

  fun rvAddScaled (a : RealVector.vector, s : real, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) + s * RealVector.sub (b, i))

  fun arrDot (a : RealArray.array, b : RealArray.array, n : int) : real =
    let
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealArray.sub (a, i) * RealArray.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun clampVal (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* ---- Safeguarded strong Wolfe line search over RealVector.vector ---- *)

  fun strongWolfeSearchRv {
      whereName : string,
      objective : RealVector.vector -> real,
      grad : RealVector.vector -> RealVector.vector,
      dim : int,
      x0 : RealVector.vector,
      f0 : real,
      g0 : RealVector.vector,
      p : RealVector.vector,
      dphi0 : real,
      c1 : real,
      c2 : real,
      alphaInit : real
    } : (real * RealVector.vector * real * RealVector.vector) option =
    let
      val alphaMax = 1.0e8 * Real.max (1.0, alphaInit)
      val curThresh = ~c2 * dphi0

      fun evalSafe (alpha : real) : (RealVector.vector * real * RealVector.vector) option =
        let
          val x = rvAddScaled (x0, alpha, p)
          val f = objective x
          val g = grad x
          val () =
            if RealVector.length g <> dim then
              MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
            else ()
        in
          if Real.isFinite f andalso RealVector.all Real.isFinite g then SOME (x, f, g)
          else NONE
        end

      fun interpStep (aLo : real, phiLo : real, dphiLo : real,
                      aHi : real, phiHi : real, dphiHi : real) : real =
        let
          val lo = Real.min (aLo, aHi)
          val hi = Real.max (aLo, aHi)
          val span = hi - lo
          val mid = 0.5 * (lo + hi)
          val loSafe = lo + 0.1 * span
          val hiSafe = hi - 0.1 * span
          val cand =
            if not (Real.isFinite phiLo) orelse not (Real.isFinite phiHi)
               orelse not (Real.isFinite dphiLo) orelse not (Real.isFinite dphiHi)
               orelse Real.abs (aHi - aLo) <= 1.0e~300 then
              mid
            else
              let
                val d1 = dphiLo + dphiHi - 3.0 * (phiLo - phiHi) / (aLo - aHi)
                val disc = d1 * d1 - dphiLo * dphiHi
              in
                if Real.isFinite d1 andalso Real.isFinite disc andalso disc >= 0.0 then
                  let
                    val d2Raw = Math.sqrt disc
                    val d2 = if aHi < aLo then ~d2Raw else d2Raw
                    val denom = dphiHi - dphiLo + 2.0 * d2
                  in
                    if Real.abs denom > 1.0e~300 then
                      aHi - (aHi - aLo) * ((dphiHi + d2 - d1) / denom)
                    else
                      mid
                  end
                else
                  mid
              end
        in
          if Real.isFinite cand andalso cand >= loSafe andalso cand <= hiSafe then cand
          else mid
        end

      fun zoom (iter : int,
                aLo : real, xLo : RealVector.vector, phiLo : real, gLo : RealVector.vector, dphiLo : real,
                aHi : real, xHi : RealVector.vector, phiHi : real, gHi : RealVector.vector, dphiHi : real)
               : (real * RealVector.vector * real * RealVector.vector) option =
        if iter >= 50 orelse Real.abs (aHi - aLo) <= 1.0e~15 * Real.max (1.0, Real.max (aLo, aHi)) then
          if aLo > 0.0 andalso Real.isFinite phiLo andalso phiLo <= f0 + c1 * aLo * dphi0 then
            SOME (aLo, xLo, phiLo, gLo)
          else
            NONE
        else
          let
            val aJ = interpStep (aLo, phiLo, dphiLo, aHi, phiHi, dphiHi)
          in
            case evalSafe aJ of
              NONE =>
                zoom (iter + 1, aLo, xLo, phiLo, gLo, dphiLo,
                      aJ, xHi, Real.posInf, gHi, 0.0)
            | SOME (xJ, phiJ, gJ) =>
                let
                  val dphiJ = rvDot (gJ, p)
                in
                  if phiJ > f0 + c1 * aJ * dphi0 orelse phiJ >= phiLo then
                    zoom (iter + 1, aLo, xLo, phiLo, gLo, dphiLo,
                          aJ, xJ, phiJ, gJ, dphiJ)
                  else if Real.abs dphiJ <= curThresh then
                    SOME (aJ, xJ, phiJ, gJ)
                  else if dphiJ * (aHi - aLo) >= 0.0 then
                    zoom (iter + 1, aJ, xJ, phiJ, gJ, dphiJ,
                          aLo, xLo, phiLo, gLo, dphiLo)
                  else
                    zoom (iter + 1, aJ, xJ, phiJ, gJ, dphiJ,
                          aHi, xHi, phiHi, gHi, dphiHi)
                end
          end

      fun bracket (step : int, shrinks : int,
                   aPrev : real, xPrev : RealVector.vector, phiPrev : real, gPrev : RealVector.vector, dphiPrev : real,
                   aCurr : real) : (real * RealVector.vector * real * RealVector.vector) option =
        if step >= 40 then
          if aPrev > 0.0 then SOME (aPrev, xPrev, phiPrev, gPrev) else NONE
        else
          case evalSafe aCurr of
            NONE =>
              if shrinks >= 50 orelse aCurr <= 1.0e~15 then
                if step = 0 then
                  MathError.raiseError (MathError.Domain, whereName, "non-finite objective or gradient")
                else if aPrev > 0.0 then
                  SOME (aPrev, xPrev, phiPrev, gPrev)
                else
                  NONE
              else if step = 0 then
                bracket (0, shrinks + 1, aPrev, xPrev, phiPrev, gPrev, dphiPrev, 0.5 * aCurr)
              else
                zoom (0, aPrev, xPrev, phiPrev, gPrev, dphiPrev,
                      aCurr, xPrev, Real.posInf, gPrev, 0.0)
          | SOME (xCurr, phiCurr, gCurr) =>
              let
                val dphiCurr = rvDot (gCurr, p)
              in
                if phiCurr > f0 + c1 * aCurr * dphi0 orelse (step > 0 andalso phiCurr >= phiPrev) then
                  zoom (0, aPrev, xPrev, phiPrev, gPrev, dphiPrev,
                        aCurr, xCurr, phiCurr, gCurr, dphiCurr)
                else if Real.abs dphiCurr <= curThresh then
                  SOME (aCurr, xCurr, phiCurr, gCurr)
                else if dphiCurr >= 0.0 then
                  zoom (0, aCurr, xCurr, phiCurr, gCurr, dphiCurr,
                        aPrev, xPrev, phiPrev, gPrev, dphiPrev)
                else if aCurr >= alphaMax then
                  SOME (aCurr, xCurr, phiCurr, gCurr)
                else
                  bracket (step + 1, shrinks, aCurr, xCurr, phiCurr, gCurr, dphiCurr,
                           Real.min (alphaMax, 2.0 * aCurr))
              end
    in
      bracket (0, 0, 0.0, x0, f0, g0, dphi0, alphaInit)
    end

  (* ---- Limited-memory BFGS (Nocedal-Wright two-loop recursion, unboxed core) ---- *)

  fun lbfgsCore {
      whereName : string,
      objective : RealVector.vector -> real,
      grad : RealVector.vector -> RealVector.vector,
      initial : RealVector.vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      val dim = RealVector.length initial
      val () =
        if dim = 0 then MathError.raiseError (MathError.Domain, whereName, "empty initial input")
        else if historySize < 1 then
          MathError.raiseError (MathError.Domain, whereName, "historySize must be >= 1")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid gradTol")
        else if not (Real.isFinite stepTol) orelse stepTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid stepTol")
        else checkFiniteRv (whereName, initial)

      val m = Int.max (1, historySize)
      val f0 = checkFinite (whereName, objective initial)
      val g0 = grad initial
      val () =
        if RealVector.length g0 <> dim then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
        else checkFiniteRv (whereName, g0)

      fun takePrefix (0, _) = []
        | takePrefix (_, []) = []
        | takePrefix (k, x :: xs) = x :: takePrefix (k - 1, xs)

      fun twoLoopDir (g : RealVector.vector, hist : (RealVector.vector * RealVector.vector * real) list, gamma : real) : RealVector.vector =
        let
          fun bwd ([], q, revAlphas) = (q, revAlphas)
            | bwd ((s, y, rho) :: rest, q, revAlphas) =
                let
                  val a = rho * rvDot (s, q)
                  val qNext = rvAddScaled (q, ~a, y)
                in
                  bwd (rest, qNext, (a, s, y, rho) :: revAlphas)
                end
          val (qFinal, revAlphas) = bwd (hist, g, [])
          val r0 = rvScale (gamma, qFinal)
          fun fwd ([], r) = r
            | fwd ((a, s, y, rho) :: rest, r) =
                let
                  val b = rho * rvDot (y, r)
                  val rNext = rvAddScaled (r, a - b, s)
                in
                  fwd (rest, rNext)
                end
          val rFinal = fwd (revAlphas, r0)
        in
          rvScale (~1.0, rFinal)
        end

      fun loop (iter : int,
                x : RealVector.vector, f : real, g : RealVector.vector,
                hist : (RealVector.vector * RealVector.vector * real) list,
                gamma : real) =
        if rvNormInf g <= gradTol then
          {params = x, objective = f, iterations = iter, converged = true}
        else if iter >= maxIter then
          {params = x, objective = f, iterations = iter, converged = false}
        else
          let
            val pCand = twoLoopDir (g, hist, gamma)
            val dCand = rvDot (g, pCand)
            val (p, usedHist) =
              if Real.isFinite dCand andalso dCand < 0.0 then (pCand, not (null hist))
              else (rvScale (~1.0, g), false)
            val dphi0 = rvDot (g, p)
            val alphaInit =
              if usedHist then 1.0
              else
                let val gn = rvNorm2 g
                in if gn > 1.0 then 1.0 / gn else 1.0 end
            val lsRes =
              strongWolfeSearchRv {
                whereName = whereName,
                objective = objective,
                grad = grad,
                dim = dim,
                x0 = x,
                f0 = f,
                g0 = g,
                p = p,
                dphi0 = dphi0,
                c1 = 1.0e~4,
                c2 = 0.9,
                alphaInit = alphaInit
              }
            val lsFinal =
              case lsRes of
                SOME _ => lsRes
              | NONE =>
                  if not usedHist then NONE
                  else
                    let
                      val pSteep = rvScale (~1.0, g)
                      val dSteep = rvDot (g, pSteep)
                      val gn = rvNorm2 g
                      val a0 = if gn > 1.0 then 1.0 / gn else 1.0
                    in
                      strongWolfeSearchRv {
                        whereName = whereName,
                        objective = objective,
                        grad = grad,
                        dim = dim,
                        x0 = x,
                        f0 = f,
                        g0 = g,
                        p = pSteep,
                        dphi0 = dSteep,
                        c1 = 1.0e~4,
                        c2 = 0.9,
                        alphaInit = a0
                      }
                    end
          in
            case lsFinal of
              NONE =>
                {params = x, objective = f, iterations = iter,
                 converged = rvNormInf g <= gradTol}
            | SOME (_, xNext, fNext, gNext) =>
                let
                  val s = rvSub (xNext, x)
                  val y = rvSub (gNext, g)
                  val sInf = rvNormInf s
                  val gInf = rvNormInf gNext
                in
                  if gInf <= gradTol orelse sInf <= stepTol then
                    {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                  else
                    let
                      val ys = rvDot (y, s)
                      val normY = rvNorm2 y
                      val normS = rvNorm2 s
                      val baseHist = if usedHist then hist else []
                      val (nextHist, nextGamma) =
                        if Real.isFinite ys andalso normY > 0.0 andalso normS > 0.0
                           andalso ys > 1.0e~14 * normY * normS then
                          let
                            val rho = 1.0 / ys
                            val gam = ys / (normY * normY)
                            val h' = takePrefix (m, (s, y, rho) :: baseHist)
                          in
                            if Real.isFinite rho andalso Real.isFinite gam andalso gam > 0.0 then
                              (h', gam)
                            else
                              ([], 1.0)
                          end
                        else
                          ([], 1.0)
                    in
                      loop (iter + 1, xNext, fNext, gNext, nextHist, nextGamma)
                    end
                end
          end
    in
      loop (0, initial, f0, g0, [], 1.0)
    end

  fun lbfgs {
      objective : real vector -> real,
      grad : real vector -> real vector,
      initial : real vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val res =
        lbfgsCore {
          whereName = "lbfgs",
          objective = fn rv => objective (rvToBoxed rv),
          grad = fn rv => boxedToRv (grad (rvToBoxed rv)),
          initial = boxedToRv initial,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = rvToBoxed (#params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  (* ---- Small dense linear helpers for L-BFGS-B compact matrix ---- *)

  fun matVecSmall (mat : RealArray.array, v : RealArray.array, sz : int) : RealArray.array =
    let
      val out = RealArray.array (sz, 0.0)
      fun rowLoop i =
        if i >= sz then ()
        else
          let
            val rowOff = i * sz
            fun colLoop (j, acc) =
              if j >= sz then acc
              else colLoop (j + 1, acc + RealArray.sub (mat, rowOff + j) * RealArray.sub (v, j))
          in
            RealArray.update (out, i, colLoop (0, 0.0));
            rowLoop (i + 1)
          end
    in
      rowLoop 0;
      out
    end

  fun invertSmall (mat : RealArray.array, sz : int) : RealArray.array option =
    if sz = 0 then SOME (RealArray.array (0, 0.0))
    else
      let
        val lu = RealArray.tabulate (sz * sz, fn i => RealArray.sub (mat, i))
        val inv = RealArray.tabulate (sz * sz, fn k => if k div sz = k mod sz then 1.0 else 0.0)
        val maxScale =
          let
            fun lp (k, mx) =
              if k >= sz * sz then mx
              else lp (k + 1, Real.max (mx, Real.abs (RealArray.sub (lu, k))))
          in lp (0, 0.0) end
      in
        if not (Real.isFinite maxScale) orelse maxScale <= 1.0e~300 then NONE
        else
          let
            val epsPiv = 1.0e~14 * maxScale
            fun elim col =
              if col >= sz then true
              else
                let
                  fun findPiv (r, bestR, bestV) =
                    if r >= sz then (bestR, bestV)
                    else
                      let val v = Real.abs (RealArray.sub (lu, r * sz + col))
                      in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                  val (pivRow, pivVal) = findPiv (col, col, ~1.0)
                in
                  if not (Real.isFinite pivVal) orelse pivVal <= epsPiv then false
                  else
                    let
                      val () =
                        if pivRow <> col then
                          let
                            fun sw j =
                              if j >= sz then ()
                              else
                                let
                                  val a = col * sz + j
                                  val b = pivRow * sz + j
                                  val t1 = RealArray.sub (lu, a)
                                  val t2 = RealArray.sub (inv, a)
                                in
                                  RealArray.update (lu, a, RealArray.sub (lu, b));
                                  RealArray.update (lu, b, t1);
                                  RealArray.update (inv, a, RealArray.sub (inv, b));
                                  RealArray.update (inv, b, t2);
                                  sw (j + 1)
                                end
                          in sw 0 end
                        else ()
                      val invPiv = 1.0 / RealArray.sub (lu, col * sz + col)
                      fun scaleRow j =
                        if j >= sz then ()
                        else
                          (RealArray.update (lu, col * sz + j, RealArray.sub (lu, col * sz + j) * invPiv);
                           RealArray.update (inv, col * sz + j, RealArray.sub (inv, col * sz + j) * invPiv);
                           scaleRow (j + 1))
                      val () = scaleRow 0
                      fun subRows r =
                        if r >= sz then ()
                        else if r = col then subRows (r + 1)
                        else
                          let
                            val fac = RealArray.sub (lu, r * sz + col)
                            fun subCols j =
                              if j >= sz then ()
                              else
                                (RealArray.update (lu, r * sz + j,
                                   RealArray.sub (lu, r * sz + j) - fac * RealArray.sub (lu, col * sz + j));
                                 RealArray.update (inv, r * sz + j,
                                   RealArray.sub (inv, r * sz + j) - fac * RealArray.sub (inv, col * sz + j));
                                 subCols (j + 1))
                          in
                            if not (Real.== (fac, 0.0)) then subCols 0 else ();
                            subRows (r + 1)
                          end
                    in
                      subRows 0;
                      elim (col + 1)
                    end
                end
          in
            if elim 0 andalso RealArray.all Real.isFinite inv then SOME inv
            else NONE
          end
      end

  fun solveSmall (mat : RealArray.array, rhs : RealArray.array, sz : int) : RealArray.array option =
    if sz = 0 then SOME (RealArray.array (0, 0.0))
    else
      let
        val lu = RealArray.tabulate (sz * sz, fn i => RealArray.sub (mat, i))
        val b = RealArray.tabulate (sz, fn i => RealArray.sub (rhs, i))
        val maxScale =
          let
            fun lp (k, mx) =
              if k >= sz * sz then mx
              else lp (k + 1, Real.max (mx, Real.abs (RealArray.sub (lu, k))))
          in lp (0, 0.0) end
      in
        if not (Real.isFinite maxScale) orelse maxScale <= 1.0e~300 then NONE
        else
          let
            val epsPiv = 1.0e~14 * maxScale
            fun elim col =
              if col >= sz then true
              else
                let
                  fun findPiv (r, bestR, bestV) =
                    if r >= sz then (bestR, bestV)
                    else
                      let val v = Real.abs (RealArray.sub (lu, r * sz + col))
                      in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                  val (pivRow, pivVal) = findPiv (col, col, ~1.0)
                in
                  if not (Real.isFinite pivVal) orelse pivVal <= epsPiv then false
                  else
                    let
                      val () =
                        if pivRow <> col then
                          let
                            fun sw j =
                              if j >= sz then ()
                              else
                                let
                                  val ia = col * sz + j
                                  val ib = pivRow * sz + j
                                  val t = RealArray.sub (lu, ia)
                                in
                                  RealArray.update (lu, ia, RealArray.sub (lu, ib));
                                  RealArray.update (lu, ib, t);
                                  sw (j + 1)
                                end
                            val tb = RealArray.sub (b, col)
                          in
                            sw col;
                            RealArray.update (b, col, RealArray.sub (b, pivRow));
                            RealArray.update (b, pivRow, tb)
                          end
                        else ()
                      val piv = RealArray.sub (lu, col * sz + col)
                      fun subRows r =
                        if r >= sz then ()
                        else
                          let
                            val fac = RealArray.sub (lu, r * sz + col) / piv
                            fun subCols j =
                              if j >= sz then ()
                              else
                                (RealArray.update (lu, r * sz + j,
                                   RealArray.sub (lu, r * sz + j) - fac * RealArray.sub (lu, col * sz + j));
                                 subCols (j + 1))
                          in
                            if not (Real.== (fac, 0.0)) then
                              (subCols (col + 1);
                               RealArray.update (b, r, RealArray.sub (b, r) - fac * RealArray.sub (b, col)))
                            else ();
                            subRows (r + 1)
                          end
                    in
                      subRows (col + 1);
                      elim (col + 1)
                    end
                end
          in
            if not (elim 0) then NONE
            else
              let
                val x = RealArray.array (sz, 0.0)
                fun bwd r =
                  if r < 0 then ()
                  else
                    let
                      val rowOff = r * sz
                      fun sumCols (j, acc) =
                        if j >= sz then acc
                        else sumCols (j + 1, acc + RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
                      val v = (RealArray.sub (b, r) - sumCols (r + 1, 0.0)) / RealArray.sub (lu, rowOff + r)
                    in
                      RealArray.update (x, r, v);
                      bwd (r - 1)
                    end
              in
                bwd (sz - 1);
                if RealArray.all Real.isFinite x then SOME x else NONE
              end
          end
      end

  (* ---- L-BFGS-B (Byrd-Lu-Nocedal-Zhu 1995, unboxed core) ---- *)

  fun lbfgsBCore {
      whereName : string,
      objective : RealVector.vector -> real,
      grad : RealVector.vector -> RealVector.vector,
      initial : RealVector.vector,
      lo : RealVector.vector,
      hi : RealVector.vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      val dim = RealVector.length initial
      val () =
        if dim = 0 then MathError.raiseError (MathError.Domain, whereName, "empty initial input")
        else if historySize < 1 then
          MathError.raiseError (MathError.Domain, whereName, "historySize must be >= 1")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid gradTol")
        else if not (Real.isFinite stepTol) orelse stepTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid stepTol")
        else checkFiniteRv (whereName, initial)

      val m = Int.max (1, historySize)
      val x0 = RealVector.tabulate (dim, fn i =>
        clampVal (RealVector.sub (initial, i), RealVector.sub (lo, i), RealVector.sub (hi, i)))
      val f0 = checkFinite (whereName, objective x0)
      val g0 = grad x0
      val () =
        if RealVector.length g0 <> dim then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
        else checkFiniteRv (whereName, g0)

      fun clampVec (v : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (dim, fn i =>
          clampVal (RealVector.sub (v, i), RealVector.sub (lo, i), RealVector.sub (hi, i)))

      fun projGradNormInf (x : RealVector.vector, g : RealVector.vector) : real =
        let
          fun lp (i, mx) =
            if i >= dim then mx
            else
              let
                val xi = RealVector.sub (x, i)
                val gi = RealVector.sub (g, i)
                val p = clampVal (xi - gi, RealVector.sub (lo, i), RealVector.sub (hi, i))
              in
                lp (i + 1, Real.max (mx, Real.abs (p - xi)))
              end
        in
          lp (0, 0.0)
        end

      fun dropOldest (maxLen : int, xs : 'a list) : 'a list =
        let val len = List.length xs
        in if len <= maxLen then xs else List.drop (xs, len - maxLen) end

      (* Compute search direction using Generalized Cauchy Point + Subspace Minimization. *)
      fun computeDirection (x : RealVector.vector,
                            g : RealVector.vector,
                            histPairs : (RealVector.vector * RealVector.vector) list,
                            theta : real) : RealVector.vector * RealVector.vector * bool =
        let
          val k = List.length histPairs
          val sArr = Array.tabulate (k, fn j => #1 (List.nth (histPairs, j)))
          val yArr = Array.tabulate (k, fn j => #2 (List.nth (histPairs, j)))
          val twoK = 2 * k

          val compactOpt =
            if k = 0 then SOME (RealArray.array (0, 0.0), RealArray.array (0, 0.0))
            else
              let
                val kMat = RealArray.array (twoK * twoK, 0.0)
                fun fillI i =
                  if i >= k then ()
                  else
                    let
                      val si = Array.sub (sArr, i)
                      val yi = Array.sub (yArr, i)
                      val () = RealArray.update (kMat, i * twoK + i, ~(rvDot (si, yi)))
                      fun fillJ j =
                        if j >= i then ()
                        else
                          let val sy = rvDot (si, Array.sub (yArr, j))
                          in
                            RealArray.update (kMat, (k + i) * twoK + j, sy);
                            RealArray.update (kMat, j * twoK + (k + i), sy);
                            fillJ (j + 1)
                          end
                      val () = fillJ 0
                      fun fillS j =
                        if j >= k then ()
                        else
                          let val ss = theta * rvDot (si, Array.sub (sArr, j))
                          in
                            RealArray.update (kMat, (k + i) * twoK + (k + j), ss);
                            RealArray.update (kMat, (k + j) * twoK + (k + i), ss);
                            fillS (j + 1)
                          end
                    in
                      fillS i;
                      fillI (i + 1)
                    end
                val () = fillI 0
              in
                case invertSmall (kMat, twoK) of
                  SOME mMat => SOME (kMat, mMat)
                | NONE => NONE
              end
        in
          case compactOpt of
            NONE =>
              (* Singular compact matrix: signal caller to reset history and use steepest descent *)
              (x, x, false)
          | SOME (kMat, mMat) =>
              let
                fun fillWRow (b : int, dst : RealArray.array) : unit =
                  let
                    fun lp j =
                      if j >= k then ()
                      else
                        (RealArray.update (dst, j, RealVector.sub (Array.sub (yArr, j), b));
                         RealArray.update (dst, k + j, theta * RealVector.sub (Array.sub (sArr, j), b));
                         lp (j + 1))
                  in
                    lp 0
                  end

                (* Step 1: Generalized Cauchy Point *)
                val xcArr = RealArray.tabulate (dim, fn i => RealVector.sub (x, i))
                val dArr = RealArray.array (dim, 0.0)
                val active = Array.array (dim, false)
                val breaks = ref ([] : (real * int) list)
                val f1Init = ref 0.0

                fun initCoords i =
                  if i >= dim then ()
                  else
                    let
                      val xi = RealVector.sub (x, i)
                      val gi = RealVector.sub (g, i)
                      val li = RealVector.sub (lo, i)
                      val ui = RealVector.sub (hi, i)
                    in
                      if Real.== (li, ui) orelse Real.== (gi, 0.0) then
                        ()
                      else if gi < 0.0 then
                        if Real.isFinite ui then
                          let val ti = (xi - ui) / gi
                          in
                            if not (Real.isFinite ti) then
                              (RealArray.update (dArr, i, ~gi);
                               Array.update (active, i, true);
                               f1Init := !f1Init - gi * gi)
                            else if ti > 0.0 then
                              (RealArray.update (dArr, i, ~gi);
                               Array.update (active, i, true);
                               f1Init := !f1Init - gi * gi;
                               breaks := (ti, i) :: !breaks)
                            else ()
                          end
                        else
                          (RealArray.update (dArr, i, ~gi);
                           Array.update (active, i, true);
                           f1Init := !f1Init - gi * gi)
                      else
                        if Real.isFinite li then
                          let val ti = (xi - li) / gi
                          in
                            if not (Real.isFinite ti) then
                              (RealArray.update (dArr, i, ~gi);
                               Array.update (active, i, true);
                               f1Init := !f1Init - gi * gi)
                            else if ti > 0.0 then
                              (RealArray.update (dArr, i, ~gi);
                               Array.update (active, i, true);
                               f1Init := !f1Init - gi * gi;
                               breaks := (ti, i) :: !breaks)
                            else ()
                          end
                        else
                          (RealArray.update (dArr, i, ~gi);
                           Array.update (active, i, true);
                           f1Init := !f1Init - gi * gi);
                      initCoords (i + 1)
                    end
                val () = initCoords 0

                val sortedBreaks =
                  ListSort.sort (fn ((t1, i1), (t2, i2)) =>
                    case Real.compare (t1, t2) of
                      EQUAL => Int.compare (i1, i2)
                    | ord => ord) (!breaks)

                val pVec = RealArray.array (twoK, 0.0)
                val cVec = RealArray.array (twoK, 0.0)
                val () =
                  if twoK > 0 then
                    let
                      fun lp j =
                        if j >= k then ()
                        else
                          let
                            val sj = Array.sub (sArr, j)
                            val yj = Array.sub (yArr, j)
                            fun dotLoop (i, accY, accS) =
                              if i >= dim then (accY, accS)
                              else if Array.sub (active, i) then
                                let val di = RealArray.sub (dArr, i)
                                in dotLoop (i + 1, accY + RealVector.sub (yj, i) * di, accS + RealVector.sub (sj, i) * di) end
                              else dotLoop (i + 1, accY, accS)
                            val (dy, ds) = dotLoop (0, 0.0, 0.0)
                          in
                            RealArray.update (pVec, j, dy);
                            RealArray.update (pVec, k + j, theta * ds);
                            lp (j + 1)
                          end
                    in lp 0 end
                  else ()

                val f1 = ref (!f1Init)
                val f2Init =
                  if twoK = 0 then ~theta * (!f1Init)
                  else
                    let val mp = matVecSmall (mMat, pVec, twoK)
                    in ~theta * (!f1Init) - arrDot (pVec, mp, twoK) end
                val f2 = ref (if Real.isFinite f2Init then f2Init else ~theta * (!f1Init))
                val tPrev = ref 0.0
                val wb = RealArray.array (twoK, 0.0)

                fun addScaledArr (dst : RealArray.array, s : real, src : RealArray.array, n : int) =
                  let fun lp i = if i >= n then () else (RealArray.update (dst, i, RealArray.sub (dst, i) + s * RealArray.sub (src, i)); lp (i + 1))
                  in lp 0 end

                fun finalizeActive tFinal =
                  let
                    fun lp i =
                      if i >= dim then ()
                      else
                        (if Array.sub (active, i) then
                           RealArray.update (xcArr, i,
                             clampVal (RealVector.sub (x, i) + tFinal * RealArray.sub (dArr, i),
                                       RealVector.sub (lo, i), RealVector.sub (hi, i)))
                         else ();
                         lp (i + 1))
                  in lp 0 end

                fun walkBreaks [] =
                      let
                        val dtOpt =
                          if !f1 < 0.0 andalso !f2 > 1.0e~30 * Real.max (1.0, Real.abs (!f1)) then
                            ~(!f1) / (!f2)
                          else if !f1 < 0.0 then 1.0
                          else 0.0
                      in
                        if twoK > 0 andalso dtOpt > 0.0 then addScaledArr (cVec, dtOpt, pVec, twoK) else ();
                        finalizeActive (!tPrev + dtOpt)
                      end
                  | walkBreaks ((tb, b) :: rest) =
                      let
                        val dt = tb - !tPrev
                        val dtOpt =
                          if !f2 > 1.0e~30 * Real.max (1.0, Real.abs (!f1)) then ~(!f1) / (!f2)
                          else Real.posInf
                      in
                        if dt > 0.0 andalso !f1 < 0.0 andalso dtOpt < dt then
                          (if twoK > 0 then addScaledArr (cVec, dtOpt, pVec, twoK) else ();
                           finalizeActive (!tPrev + dtOpt))
                        else
                          let
                            val () = if twoK > 0 andalso dt > 0.0 then addScaledArr (cVec, dt, pVec, twoK) else ()
                            val () = f1 := !f1 + dt * (!f2)
                            val () = tPrev := tb
                            val gb = RealVector.sub (g, b)
                            val xb = RealVector.sub (x, b)
                            val boundVal = if gb > 0.0 then RealVector.sub (lo, b) else RealVector.sub (hi, b)
                            val () = RealArray.update (xcArr, b, boundVal)
                            val () = Array.update (active, b, false)
                            val zb = boundVal - xb
                            val () =
                              if twoK = 0 then
                                (f1 := !f1 + gb * gb + theta * gb * zb;
                                 f2 := !f2 - theta * gb * gb)
                              else
                                let
                                  val () = fillWRow (b, wb)
                                  val mc = matVecSmall (mMat, cVec, twoK)
                                  val mp = matVecSmall (mMat, pVec, twoK)
                                  val mw = matVecSmall (mMat, wb, twoK)
                                  val wMc = arrDot (wb, mc, twoK)
                                  val wMp = arrDot (wb, mp, twoK)
                                  val wMw = arrDot (wb, mw, twoK)
                                in
                                  f1 := !f1 + gb * gb + theta * gb * zb - gb * wMc;
                                  f2 := !f2 - theta * gb * gb - 2.0 * gb * wMp - gb * gb * wMw;
                                  addScaledArr (pVec, gb, wb, twoK)
                                end
                            val nextAfterTie =
                              case rest of
                                [] => true
                              | (tbNext, _) :: _ => tbNext > !tPrev
                          in
                            if nextAfterTie andalso !f1 >= 0.0 then
                              finalizeActive (!tPrev)
                            else
                              walkBreaks rest
                          end
                      end

                val () = walkBreaks sortedBreaks
                val xcVec = RealArray.vector xcArr

                (* Step 2: Subspace Minimization over free variables at x^c *)
                val freeList =
                  let
                    fun collect (i, acc) =
                      if i >= dim then List.rev acc
                      else
                        let val xci = RealVector.sub (xcVec, i)
                        in
                          if RealVector.sub (lo, i) < xci andalso xci < RealVector.sub (hi, i) then
                            collect (i + 1, i :: acc)
                          else
                            collect (i + 1, acc)
                        end
                  in collect (0, []) end
                val nFree = List.length freeList
              in
                if nFree = 0 then
                  (xcVec, xcVec, true)
                else
                  let
                    val freeArr = Array.fromList freeList
                    val rc = RealArray.array (nFree, 0.0)
                    val mc =
                      if twoK > 0 then matVecSmall (mMat, cVec, twoK)
                      else RealArray.array (0, 0.0)
                    val utu = RealArray.array (twoK * twoK, 0.0)
                    val rhs = RealArray.array (twoK, 0.0)

                    fun buildFree j =
                      if j >= nFree then ()
                      else
                        let
                          val i = Array.sub (freeArr, j)
                          val baseGrad = RealVector.sub (g, i) + theta * (RealVector.sub (xcVec, i) - RealVector.sub (x, i))
                        in
                          if twoK = 0 then
                            RealArray.update (rc, j, baseGrad)
                          else
                            let
                              val () = fillWRow (i, wb)
                              val wMc = arrDot (wb, mc, twoK)
                              val rj = baseGrad - wMc
                              val () = RealArray.update (rc, j, rj)
                              fun accR1 r1 =
                                if r1 >= twoK then ()
                                else
                                  let
                                    val w1 = RealArray.sub (wb, r1)
                                    val () = RealArray.update (rhs, r1, RealArray.sub (rhs, r1) + w1 * rj)
                                    fun accR2 r2 =
                                      if r2 >= twoK then ()
                                      else
                                        (RealArray.update (utu, r1 * twoK + r2,
                                           RealArray.sub (utu, r1 * twoK + r2) + w1 * RealArray.sub (wb, r2));
                                         accR2 (r2 + 1))
                                  in
                                    accR2 r1;
                                    accR1 (r1 + 1)
                                  end
                            in
                              accR1 0
                            end;
                          buildFree (j + 1)
                        end
                    val () = buildFree 0

                    val du = RealArray.array (nFree, 0.0)
                    val invTheta = 1.0 / theta
                    val () =
                      if twoK = 0 then
                        let fun lp j = if j >= nFree then () else (RealArray.update (du, j, ~(RealArray.sub (rc, j)) * invTheta); lp (j + 1))
                        in lp 0 end
                      else
                        let
                          val aMat = RealArray.array (twoK * twoK, 0.0)
                          fun fillA r1 =
                            if r1 >= twoK then ()
                            else
                              let
                                fun fillB r2 =
                                  if r2 >= twoK then ()
                                  else
                                    let
                                      val uVal = RealArray.sub (utu, r1 * twoK + r2)
                                      val v = RealArray.sub (kMat, r1 * twoK + r2) - invTheta * uVal
                                    in
                                      RealArray.update (aMat, r1 * twoK + r2, v);
                                      RealArray.update (aMat, r2 * twoK + r1, v);
                                      fillB (r2 + 1)
                                    end
                              in
                                fillB r1;
                                fillA (r1 + 1)
                              end
                          val () = fillA 0
                        in
                          case solveSmall (aMat, rhs, twoK) of
                            NONE =>
                              let fun lp j = if j >= nFree then () else (RealArray.update (du, j, ~(RealArray.sub (rc, j)) * invTheta); lp (j + 1))
                              in lp 0 end
                          | SOME v =>
                              let
                                val invTheta2 = invTheta * invTheta
                                fun lp j =
                                  if j >= nFree then ()
                                  else
                                    let
                                      val i = Array.sub (freeArr, j)
                                      val () = fillWRow (i, wb)
                                      val uv = arrDot (wb, v, twoK)
                                    in
                                      RealArray.update (du, j, ~(RealArray.sub (rc, j)) * invTheta - uv * invTheta2);
                                      lp (j + 1)
                                    end
                              in
                                lp 0
                              end
                        end

                    (* Enforce box constraints on subspace step x^c + alphaStar * du *)
                    fun findAlphaMax (j, am) =
                      if j >= nFree then am
                      else
                        let
                          val i = Array.sub (freeArr, j)
                          val dj = RealArray.sub (du, j)
                          val xci = RealVector.sub (xcVec, i)
                        in
                          if dj < ~1.0e~300 then
                            let val li = RealVector.sub (lo, i)
                            in
                              if Real.isFinite li then
                                findAlphaMax (j + 1, Real.min (am, Real.max (0.0, (li - xci) / dj)))
                              else findAlphaMax (j + 1, am)
                            end
                          else if dj > 1.0e~300 then
                            let val ui = RealVector.sub (hi, i)
                            in
                              if Real.isFinite ui then
                                findAlphaMax (j + 1, Real.min (am, Real.max (0.0, (ui - xci) / dj)))
                              else findAlphaMax (j + 1, am)
                            end
                          else findAlphaMax (j + 1, am)
                        end
                    val alphaStar = findAlphaMax (0, 1.0)
                    val xBarArr = RealArray.tabulate (dim, fn i => RealVector.sub (xcVec, i))
                    fun applySub j =
                      if j >= nFree then ()
                      else
                        let
                          val i = Array.sub (freeArr, j)
                          val v = RealVector.sub (xcVec, i) + alphaStar * RealArray.sub (du, j)
                        in
                          RealArray.update (xBarArr, i, clampVal (v, RealVector.sub (lo, i), RealVector.sub (hi, i)));
                          applySub (j + 1)
                        end
                    val () = applySub 0
                  in
                    (RealArray.vector xBarArr, xcVec, true)
                  end
              end
        end

      fun projSteepestDir (x : RealVector.vector, g : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (dim, fn i =>
          let
            val xi = RealVector.sub (x, i)
            val gi = RealVector.sub (g, i)
            val li = RealVector.sub (lo, i)
            val ui = RealVector.sub (hi, i)
          in
            if Real.== (li, ui) then 0.0
            else if gi > 0.0 andalso xi <= li then 0.0
            else if gi < 0.0 andalso xi >= ui then 0.0
            else ~gi
          end)

      fun maxFeasibleStep (x : RealVector.vector, p : RealVector.vector) : real =
        let
          fun lp (i, bd) =
            if i >= dim then bd
            else
              let
                val pi = RealVector.sub (p, i)
                val xi = RealVector.sub (x, i)
              in
                if pi < ~1.0e~300 then
                  let val li = RealVector.sub (lo, i)
                  in
                    if Real.isFinite li then
                      let val r = (li - xi) / pi
                      in lp (i + 1, if r >= 0.0 then Real.min (bd, r) else bd) end
                    else lp (i + 1, bd)
                  end
                else if pi > 1.0e~300 then
                  let val ui = RealVector.sub (hi, i)
                  in
                    if Real.isFinite ui then
                      let val r = (ui - xi) / pi
                      in lp (i + 1, if r >= 0.0 then Real.min (bd, r) else bd) end
                    else lp (i + 1, bd)
                  end
                else lp (i + 1, bd)
              end
        in
          lp (0, 1.0e8)
        end

      fun boundedLineSearch (x0 : RealVector.vector, f0 : real, g0 : RealVector.vector,
                             p : RealVector.vector, dphi0 : real,
                             alphaMax : real, alphaInit : real)
                            : (real * RealVector.vector * real * RealVector.vector) option =
        let
          val c1 = 1.0e~4
          val c2 = 0.9
          val curThresh = ~c2 * dphi0

          fun evalSafe alpha =
            let
              val x = clampVec (rvAddScaled (x0, alpha, p))
              val f = objective x
              val g = grad x
                val () =
                  if RealVector.length g <> dim then
                    MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
                  else ()
              in
                if Real.isFinite f andalso RealVector.all Real.isFinite g then SOME (x, f, g)
                else NONE
              end

            fun interpStep (aLo, phiLo, dphiLo, aHi, phiHi, dphiHi) =
              let
                val loA = Real.min (aLo, aHi)
                val hiA = Real.max (aLo, aHi)
                val span = hiA - loA
                val mid = 0.5 * (loA + hiA)
                val loSafe = loA + 0.1 * span
                val hiSafe = hiA - 0.1 * span
                val cand =
                  if not (Real.isFinite phiLo) orelse not (Real.isFinite phiHi)
                     orelse not (Real.isFinite dphiLo) orelse not (Real.isFinite dphiHi)
                     orelse Real.abs (aHi - aLo) <= 1.0e~300 then
                    mid
                  else
                    let
                      val d1 = dphiLo + dphiHi - 3.0 * (phiLo - phiHi) / (aLo - aHi)
                      val disc = d1 * d1 - dphiLo * dphiHi
                    in
                      if Real.isFinite d1 andalso Real.isFinite disc andalso disc >= 0.0 then
                        let
                          val d2Raw = Math.sqrt disc
                          val d2 = if aHi < aLo then ~d2Raw else d2Raw
                          val denom = dphiHi - dphiLo + 2.0 * d2
                        in
                          if Real.abs denom > 1.0e~300 then
                            aHi - (aHi - aLo) * ((dphiHi + d2 - d1) / denom)
                          else mid
                        end
                      else mid
                    end
              in
                if Real.isFinite cand andalso cand >= loSafe andalso cand <= hiSafe then cand
                else mid
              end

            fun approxWolfeOk (xC, fC, gC, dphiC) =
              fC <= f0 + 1.0e~13 * Real.abs f0
              andalso Real.abs dphiC <= curThresh
              andalso projGradNormInf (xC, gC) < 0.5 * projGradNormInf (x0, g0)

            fun zoom (iter, aLo, xLo, phiLo, gLo, dphiLo, aHi, xHi, phiHi, gHi, dphiHi) =
              if iter >= 40 orelse Real.abs (aHi - aLo) <= 1.0e~15 * Real.max (1.0, Real.max (aLo, aHi)) then
                if aLo > 0.0 andalso Real.isFinite phiLo andalso phiLo <= f0 + c1 * aLo * dphi0 then
                  SOME (aLo, xLo, phiLo, gLo)
                else NONE
              else
                let val aJ = interpStep (aLo, phiLo, dphiLo, aHi, phiHi, dphiHi)
                in
                  case evalSafe aJ of
                    NONE => zoom (iter + 1, aLo, xLo, phiLo, gLo, dphiLo, aJ, xHi, Real.posInf, gHi, 0.0)
                  | SOME (xJ, phiJ, gJ) =>
                      let val dphiJ = rvDot (gJ, p)
                      in
                        if phiJ <= f0 + c1 * aJ * dphi0 andalso Real.abs dphiJ <= curThresh then
                          SOME (aJ, xJ, phiJ, gJ)
                        else if approxWolfeOk (xJ, phiJ, gJ, dphiJ) then
                          SOME (aJ, xJ, phiJ, gJ)
                        else if phiJ > f0 + c1 * aJ * dphi0 orelse phiJ >= phiLo then
                          zoom (iter + 1, aLo, xLo, phiLo, gLo, dphiLo, aJ, xJ, phiJ, gJ, dphiJ)
                        else if dphiJ * (aHi - aLo) >= 0.0 then
                          zoom (iter + 1, aJ, xJ, phiJ, gJ, dphiJ, aLo, xLo, phiLo, gLo, dphiLo)
                        else
                          zoom (iter + 1, aJ, xJ, phiJ, gJ, dphiJ, aHi, xHi, phiHi, gHi, dphiHi)
                      end
                end

            fun bracket (step, shrinks, aPrev, xPrev, phiPrev, gPrev, dphiPrev, aCurr) =
              if step >= 35 then
                if aPrev > 0.0 then SOME (aPrev, xPrev, phiPrev, gPrev) else NONE
              else
                case evalSafe aCurr of
                  NONE =>
                    if shrinks >= 45 orelse aCurr <= 1.0e~15 then
                      if step = 0 then
                        MathError.raiseError (MathError.Domain, whereName, "non-finite objective or gradient")
                      else if aPrev > 0.0 then SOME (aPrev, xPrev, phiPrev, gPrev)
                      else NONE
                    else if step = 0 then
                      bracket (0, shrinks + 1, aPrev, xPrev, phiPrev, gPrev, dphiPrev, 0.5 * aCurr)
                    else
                      zoom (0, aPrev, xPrev, phiPrev, gPrev, dphiPrev, aCurr, xPrev, Real.posInf, gPrev, 0.0)
                | SOME (xCurr, phiCurr, gCurr) =>
                    let val dphiCurr = rvDot (gCurr, p)
                    in
                      if phiCurr <= f0 + c1 * aCurr * dphi0 andalso Real.abs dphiCurr <= curThresh then
                        SOME (aCurr, xCurr, phiCurr, gCurr)
                      else if approxWolfeOk (xCurr, phiCurr, gCurr, dphiCurr) then
                        SOME (aCurr, xCurr, phiCurr, gCurr)
                      else if phiCurr > f0 + c1 * aCurr * dphi0 orelse (step > 0 andalso phiCurr >= phiPrev) then
                        zoom (0, aPrev, xPrev, phiPrev, gPrev, dphiPrev, aCurr, xCurr, phiCurr, gCurr, dphiCurr)
                      else if dphiCurr >= 0.0 then
                        zoom (0, aCurr, xCurr, phiCurr, gCurr, dphiCurr, aPrev, xPrev, phiPrev, gPrev, dphiPrev)
                      else if aCurr >= alphaMax then
                        (* Box boundary reached with negative directional derivative: valid constrained step *)
                        SOME (aCurr, xCurr, phiCurr, gCurr)
                      else
                        bracket (step + 1, shrinks, aCurr, xCurr, phiCurr, gCurr, dphiCurr,
                                 Real.min (alphaMax, 2.0 * aCurr))
                    end

            fun armijoBacktrack (step, a) =
              if step >= 50 orelse a <= 1.0e~16 then NONE
              else
                case evalSafe a of
                  NONE => armijoBacktrack (step + 1, 0.5 * a)
                | SOME (xC, fC, gC) =>
                    let val actStep = rvSub (xC, x0)
                        val slope = rvDot (g0, actStep)
                    in
                      if slope < 0.0 andalso fC <= f0 + c1 * slope then SOME (a, xC, fC, gC)
                      else armijoBacktrack (step + 1, 0.5 * a)
                    end
          in
            case bracket (0, 0, 0.0, x0, f0, g0, dphi0, Real.min (alphaMax, alphaInit)) of
              SOME res => SOME res
            | NONE => armijoBacktrack (0, Real.min (alphaMax, alphaInit))
          end

        fun projBacktrack (x0 : RealVector.vector, f0 : real, g0 : RealVector.vector)
                          : (real * RealVector.vector * real * RealVector.vector) option =
          let
            val gn = rvNorm2 g0
            val a0 = if gn > 1.0 then 1.0 / gn else 1.0
            fun lp (step, a) =
              if step >= 60 orelse a <= 1.0e~18 then NONE
              else
                let
                  val xC = clampVec (rvAddScaled (x0, ~a, g0))
                  val s = rvSub (xC, x0)
                  val slope = rvDot (g0, s)
                  val fC = objective xC
                  val gC = grad xC
                  val () =
                    if RealVector.length gC <> dim then
                      MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
                    else ()
              in
                if Real.isFinite fC andalso RealVector.all Real.isFinite gC
                   andalso slope < 0.0 andalso fC <= f0 + 1.0e~4 * slope then
                  SOME (a, xC, fC, gC)
                else
                  lp (step + 1, 0.5 * a)
              end
        in
          lp (0, a0)
        end

      fun loop (iter : int,
                x : RealVector.vector, f : real, g : RealVector.vector,
                histPairs : (RealVector.vector * RealVector.vector) list,
                theta : real) =
        let val pgInf = projGradNormInf (x, g)
        in
          if pgInf <= gradTol then
            {params = x, objective = f, iterations = iter, converged = true}
          else if iter >= maxIter then
            {params = x, objective = f, iterations = iter, converged = false}
          else
            let
              val (xBar, xc, okCompact) = computeDirection (x, g, histPairs, theta)
              val pCand = rvSub (xBar, x)
              val dCand = rvDot (g, pCand)
              val (p, usedHist, resetNow) =
                if okCompact andalso Real.isFinite dCand andalso dCand < 0.0 then
                  (pCand, not (null histPairs), false)
                else
                  let
                    val pc = rvSub (xc, x)
                    val dc = rvDot (g, pc)
                  in
                    if okCompact andalso Real.isFinite dc andalso dc < 0.0 then
                      (pc, not (null histPairs), false)
                    else
                      (projSteepestDir (x, g), false, true)
                  end
              val dphi0 = rvDot (g, p)
              val lsRes =
                if Real.isFinite dphi0 andalso dphi0 < 0.0 then
                  let
                    val alphaBd = Real.max (1.0, maxFeasibleStep (x, p))
                    val alphaInit =
                      if usedHist then 1.0
                      else
                        let val pn = rvNorm2 p
                        in if pn > 1.0 then Real.min (1.0, 1.0 / pn) else 1.0 end
                  in
                    boundedLineSearch (x, f, g, p, dphi0, alphaBd, alphaInit)
                  end
                else NONE
              val lsFinal =
                case lsRes of
                  SOME _ => lsRes
                | NONE =>
                    if usedHist then
                      let
                        val ps = projSteepestDir (x, g)
                        val ds = rvDot (g, ps)
                        val alphaBd = maxFeasibleStep (x, ps)
                      in
                        if Real.isFinite ds andalso ds < 0.0 andalso alphaBd > 0.0 then
                          let
                            val pn = rvNorm2 ps
                            val a0 = if pn > 1.0 then Real.min (alphaBd, 1.0 / pn) else Real.min (alphaBd, 1.0)
                          in
                            case boundedLineSearch (x, f, g, ps, ds, alphaBd, a0) of
                              SOME r => SOME r
                            | NONE => projBacktrack (x, f, g)
                          end
                        else projBacktrack (x, f, g)
                      end
                    else projBacktrack (x, f, g)
            in
              case lsFinal of
                NONE =>
                  {params = x, objective = f, iterations = iter,
                   converged = projGradNormInf (x, g) <= gradTol}
              | SOME (_, xNext, fNext, gNext) =>
                  let
                    val s = rvSub (xNext, x)
                    val y = rvSub (gNext, g)
                    val sInf = rvNormInf s
                    val pgNext = projGradNormInf (xNext, gNext)
                  in
                    if pgNext <= gradTol orelse sInf <= stepTol then
                      {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                    else
                      let
                        val ys = rvDot (y, s)
                        val normY = rvNorm2 y
                        val normS = rvNorm2 s
                        val basePairs = if resetNow then [] else histPairs
                        val (nextPairs, nextTheta) =
                          if Real.isFinite ys andalso normY > 0.0 andalso normS > 0.0
                             andalso ys > 1.0e~14 * normY * normS then
                            let
                              val yy = normY * normY
                              val th = yy / ys
                            in
                              if Real.isFinite th andalso th > 0.0 then
                                (dropOldest (m, basePairs @ [(s, y)]), th)
                              else (basePairs, theta)
                            end
                          else
                            (basePairs, theta)
                      in
                        loop (iter + 1, xNext, fNext, gNext, nextPairs, nextTheta)
                      end
                  end
            end
        end
    in
      loop (0, x0, f0, g0, [], 1.0)
    end

  fun lbfgsB {
      objective : real vector -> real,
      grad : real vector -> real vector,
      initial : real vector,
      lower : real option vector,
      upper : real option vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val dim = Vector.length initial
      val () =
        if dim = 0 then
          MathError.raiseError (MathError.Domain, "Optimize.lbfgsB", "empty initial vector")
        else if Vector.length lower <> dim then
          MathError.raiseError (MathError.DimensionMismatch, "Optimize.lbfgsB",
            "lower bounds length mismatch")
        else if Vector.length upper <> dim then
          MathError.raiseError (MathError.DimensionMismatch, "Optimize.lbfgsB",
            "upper bounds length mismatch")
        else ()
      val loRv = RealVector.tabulate (dim, fn i =>
        case Vector.sub (lower, i) of
          NONE => Real.negInf
        | SOME v =>
            if Real.isNan v orelse Real.== (v, Real.posInf) then
              MathError.raiseError (MathError.Domain, "Optimize.lbfgsB", "invalid lower bound")
            else v)
      val hiRv = RealVector.tabulate (dim, fn i =>
        case Vector.sub (upper, i) of
          NONE => Real.posInf
        | SOME v =>
            if Real.isNan v orelse Real.== (v, Real.negInf) then
              MathError.raiseError (MathError.Domain, "Optimize.lbfgsB", "invalid upper bound")
            else v)
      val () =
        let
          fun chk i =
            if i >= dim then ()
            else if RealVector.sub (loRv, i) > RealVector.sub (hiRv, i) then
              MathError.raiseError (MathError.Domain, "Optimize.lbfgsB",
                "lower bound exceeds upper bound")
            else chk (i + 1)
        in chk 0 end
      val res =
        lbfgsBCore {
          whereName = "lbfgsB",
          objective = fn rv => objective (rvToBoxed rv),
          grad = fn rv => boxedToRv (grad (rvToBoxed rv)),
          initial = boxedToRv initial,
          lo = loRv,
          hi = hiRv,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = rvToBoxed (#params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  (* ---- Andrew-Gao (2007) Orthant-Wise L-BFGS (OWL-QN, unboxed core) ---- *)

  fun owlqnCore {
      whereName : string,
      objective : RealVector.vector -> real,
      grad : RealVector.vector -> RealVector.vector,
      initial : RealVector.vector,
      l1Weights : RealVector.vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      val dim = RealVector.length initial
      val () =
        if dim = 0 then MathError.raiseError (MathError.Domain, whereName, "empty initial input")
        else if RealVector.length l1Weights <> dim then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "l1Weights length mismatch")
        else if historySize < 1 then
          MathError.raiseError (MathError.Domain, whereName, "historySize must be >= 1")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid gradTol")
        else if not (Real.isFinite stepTol) orelse stepTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid stepTol")
        else
          (checkFiniteRv (whereName, initial);
           if RealVector.all (fn w => Real.isFinite w andalso w >= 0.0) l1Weights then ()
           else
             MathError.raiseError (MathError.Domain, whereName,
               "l1Weights must be finite and non-negative"))

      val m = Int.max (1, historySize)

      fun l1Penalty (x : RealVector.vector) : real =
        let
          fun lp (i, acc) =
            if i >= dim then acc
            else lp (i + 1, acc + RealVector.sub (l1Weights, i) * Real.abs (RealVector.sub (x, i)))
        in lp (0, 0.0) end

      fun evalRegObj (x : RealVector.vector) : real * real =
        let
          val f = checkFinite (whereName, objective x)
          val tot = checkFinite (whereName, f + l1Penalty x)
        in
          (tot, f)
        end

      fun evalGradSafe (x : RealVector.vector) : RealVector.vector =
        let
          val g = grad x
          val () =
            if RealVector.length g <> dim then
              MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
            else checkFiniteRv (whereName, g)
        in g end

      fun pseudoGrad (x : RealVector.vector, g : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (dim, fn i =>
          let
            val xi = RealVector.sub (x, i)
            val gi = RealVector.sub (g, i)
            val wi = RealVector.sub (l1Weights, i)
          in
            if xi > 0.0 then gi + wi
            else if xi < 0.0 then gi - wi
            else if gi + wi < 0.0 then gi + wi
            else if gi - wi > 0.0 then gi - wi
            else 0.0
          end)

      fun takePrefix (0, _) = []
        | takePrefix (_, []) = []
        | takePrefix (k, x :: xs) = x :: takePrefix (k - 1, xs)

      fun twoLoopDir (v : RealVector.vector, hist : (RealVector.vector * RealVector.vector * real) list, gamma : real) : RealVector.vector =
        let
          fun bwd ([], q, revAlphas) = (q, revAlphas)
            | bwd ((s, y, rho) :: rest, q, revAlphas) =
                let
                  val a = rho * rvDot (s, q)
                  val qNext = rvAddScaled (q, ~a, y)
                in
                  bwd (rest, qNext, (a, s, y, rho) :: revAlphas)
                end
          val (qFinal, revAlphas) = bwd (hist, v, [])
          val r0 = rvScale (gamma, qFinal)
          fun fwd ([], r) = r
            | fwd ((a, s, y, rho) :: rest, r) =
                let
                  val b = rho * rvDot (y, r)
                  val rNext = rvAddScaled (r, a - b, s)
                in
                  fwd (rest, rNext)
                end
        in
          fwd (revAlphas, r0)
        end

      val (fReg0, _) = evalRegObj initial
      val g0 = evalGradSafe initial

      fun loop (iter : int,
                x : RealVector.vector, fReg : real, g : RealVector.vector,
                hist : (RealVector.vector * RealVector.vector * real) list,
                gamma : real) =
        let
          val pg = pseudoGrad (x, g)
          val pgInf = rvNormInf pg
        in
          if pgInf <= gradTol then
            {params = x, objective = fReg, iterations = iter, converged = true}
          else if iter >= maxIter then
            {params = x, objective = fReg, iterations = iter, converged = false}
          else
            let
              (* Negative pseudo-gradient v = -pg *)
              val v = rvScale (~1.0, pg)
              val pRaw = twoLoopDir (v, hist, gamma)
              (* Constrain search direction to orthant of v *)
              val pProj = RealVector.tabulate (dim, fn i =>
                let
                  val pi = RealVector.sub (pRaw, i)
                  val vi = RealVector.sub (v, i)
                in
                  if pi * vi > 0.0 then pi else 0.0
                end)
              val pvDot = rvDot (pProj, v)
              val (p, usedHist) =
                if Real.isFinite pvDot andalso pvDot > 0.0 then (pProj, not (null hist))
                else (v, false)

              (* Active orthant xi[i] *)
              val xi = RealVector.tabulate (dim, fn i =>
                let
                  val xVal = RealVector.sub (x, i)
                  val vVal = RealVector.sub (v, i)
                in
                  if xVal > 0.0 then 1.0
                  else if xVal < 0.0 then ~1.0
                  else if vVal > 0.0 then 1.0
                  else if vVal < 0.0 then ~1.0
                  else 0.0
                end)

              fun projectOrthant (z : RealVector.vector) : RealVector.vector =
                RealVector.tabulate (dim, fn i =>
                  let val zi = RealVector.sub (z, i)
                      val xii = RealVector.sub (xi, i)
                  in if zi * xii > 0.0 then zi else 0.0 end)

              fun backtrack (dir : RealVector.vector, aInit : real) =
                let
                  fun tryStep (step : int, a : real) =
                    if step >= 60 orelse a <= 1.0e~18 then NONE
                    else
                      let
                        val xTrial = projectOrthant (rvAddScaled (x, a, dir))
                        val fSmooth = objective xTrial
                        val fTrial = fSmooth + l1Penalty xTrial
                        val sTrial = rvSub (xTrial, x)
                        val dirDeriv = rvDot (pg, sTrial)
                      in
                        if Real.isFinite fTrial andalso dirDeriv < 0.0
                           andalso fTrial <= fReg + 1.0e~4 * dirDeriv then
                          let
                            val gTrial = grad xTrial
                            val () =
                              if RealVector.length gTrial <> dim then
                                MathError.raiseError (MathError.DimensionMismatch, whereName,
                                  "gradient length mismatch")
                              else ()
                          in
                            if RealVector.all Real.isFinite gTrial then
                              SOME (xTrial, fTrial, gTrial)
                            else
                              tryStep (step + 1, 0.5 * a)
                          end
                        else
                          tryStep (step + 1, 0.5 * a)
                      end
                in
                  tryStep (0, aInit)
                end

              val alphaInit =
                if usedHist then 1.0
                else
                  let val pn = rvNorm2 p
                  in if pn > 1.0 then 1.0 / pn else 1.0 end

              val lsRes =
                case backtrack (p, alphaInit) of
                  SOME r => SOME r
                | NONE =>
                    if not usedHist then NONE
                    else
                      let val vn = rvNorm2 v
                          val a0 = if vn > 1.0 then 1.0 / vn else 1.0
                      in backtrack (v, a0) end
            in
              case lsRes of
                NONE =>
                  {params = x, objective = fReg, iterations = iter,
                   converged = pgInf <= gradTol}
              | SOME (xNext, fNext, gNext) =>
                  let
                    val s = rvSub (xNext, x)
                    val y = rvSub (gNext, g)
                    val sInf = rvNormInf s
                    val pgNextInf = rvNormInf (pseudoGrad (xNext, gNext))
                  in
                    if pgNextInf <= gradTol orelse sInf <= stepTol then
                      {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                    else
                      let
                        val ys = rvDot (y, s)
                        val normY = rvNorm2 y
                        val normS = rvNorm2 s
                        val baseHist = if usedHist then hist else []
                        val (nextHist, nextGamma) =
                          if Real.isFinite ys andalso normY > 0.0 andalso normS > 0.0
                             andalso ys > 1.0e~14 * normY * normS then
                            let
                              val rho = 1.0 / ys
                              val gam = ys / (normY * normY)
                              val h' = takePrefix (m, (s, y, rho) :: baseHist)
                            in
                              if Real.isFinite rho andalso Real.isFinite gam andalso gam > 0.0 then
                                (h', gam)
                              else (baseHist, gamma)
                            end
                          else (baseHist, gamma)
                      in
                        loop (iter + 1, xNext, fNext, gNext, nextHist, nextGamma)
                      end
                  end
            end
        end
    in
      loop (0, initial, fReg0, g0, [], 1.0)
    end

  fun owlqn {
      objective : real vector -> real,
      grad : real vector -> real vector,
      initial : real vector,
      l1Weights : real vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val res =
        owlqnCore {
          whereName = "owlqn",
          objective = fn rv => objective (rvToBoxed rv),
          grad = fn rv => boxedToRv (grad (rvToBoxed rv)),
          initial = boxedToRv initial,
          l1Weights = boxedToRv l1Weights,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = rvToBoxed (#params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  (* ---- Polak-Ribiere+ nonlinear conjugate gradient with Powell restart ---- *)

  fun conjugateGradientCore {
      whereName : string,
      objective : RealVector.vector -> real,
      grad : RealVector.vector -> RealVector.vector,
      initial : RealVector.vector,
      gradTol : real,
      maxIter : int
    } : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      val dim = RealVector.length initial
      val () =
        if dim = 0 then MathError.raiseError (MathError.Domain, whereName, "empty initial input")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid gradTol")
        else checkFiniteRv (whereName, initial)

      val f0 = checkFinite (whereName, objective initial)
      val g0 = grad initial
      val () =
        if RealVector.length g0 <> dim then
          MathError.raiseError (MathError.DimensionMismatch, whereName, "gradient length mismatch")
        else checkFiniteRv (whereName, g0)

      fun loop (iter : int,
                x : RealVector.vector, f : real, g : RealVector.vector,
                p : RealVector.vector, isRestart : bool, prevSlopeAlpha : real) =
        if rvNormInf g <= gradTol then
          {params = x, objective = f, iterations = iter, converged = true}
        else if iter >= maxIter then
          {params = x, objective = f, iterations = iter, converged = false}
        else
          let
            val dCand = rvDot (g, p)
            val (dir, dphi0, restarted) =
              if Real.isFinite dCand andalso dCand < 0.0 then (p, dCand, isRestart)
              else
                let val pSteep = rvScale (~1.0, g)
                in (pSteep, rvDot (g, pSteep), true) end
            val alphaInit =
              if restarted orelse not (Real.isFinite prevSlopeAlpha) orelse prevSlopeAlpha <= 0.0 then
                let val gn = rvNorm2 g
                in if gn > 1.0 then 1.0 / gn else 1.0 end
              else
                let val aCand = prevSlopeAlpha / dphi0
                in
                  if Real.isFinite aCand andalso aCand > 0.0 then
                    Real.max (1.0e~4, Real.min (10.0, aCand))
                  else 1.0
                end
            val lsRes =
              strongWolfeSearchRv {
                whereName = whereName,
                objective = objective,
                grad = grad,
                dim = dim,
                x0 = x,
                f0 = f,
                g0 = g,
                p = dir,
                dphi0 = dphi0,
                c1 = 1.0e~4,
                c2 = 0.1,
                alphaInit = alphaInit
              }
            val lsFinal =
              case lsRes of
                SOME _ => lsRes
              | NONE =>
                  if restarted then NONE
                  else
                    let
                      val pSteep = rvScale (~1.0, g)
                      val dSteep = rvDot (g, pSteep)
                      val gn = rvNorm2 g
                      val a0 = if gn > 1.0 then 1.0 / gn else 1.0
                    in
                      strongWolfeSearchRv {
                        whereName = whereName,
                        objective = objective,
                        grad = grad,
                        dim = dim,
                        x0 = x,
                        f0 = f,
                        g0 = g,
                        p = pSteep,
                        dphi0 = dSteep,
                        c1 = 1.0e~4,
                        c2 = 0.1,
                        alphaInit = a0
                      }
                    end
          in
            case lsFinal of
              NONE =>
                {params = x, objective = f, iterations = iter,
                 converged = rvNormInf g <= gradTol}
            | SOME (alphaUsed, xNext, fNext, gNext) =>
                if rvNormInf gNext <= gradTol then
                  {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                else
                  let
                    val gg = rvDot (g, g)
                    val gNextSq = rvDot (gNext, gNext)
                    val gNextG = rvDot (gNext, g)
                    val powellRestart = Real.abs gNextG >= 0.2 * gNextSq
                    val beta =
                      if powellRestart orelse gg <= 0.0 then 0.0
                      else
                        let val betaPr = (gNextSq - gNextG) / gg
                        in
                          if Real.isFinite betaPr andalso betaPr > 0.0 then betaPr
                          else 0.0
                        end
                    val pNext =
                      if Real.== (beta, 0.0) then rvScale (~1.0, gNext)
                      else rvAddScaled (rvScale (~1.0, gNext), beta, dir)
                    val dNext = rvDot (gNext, pNext)
                    val (pUse, rUse) =
                      if Real.isFinite dNext andalso dNext < 0.0 then
                        (pNext, Real.== (beta, 0.0))
                      else
                        (rvScale (~1.0, gNext), true)
                  in
                    loop (iter + 1, xNext, fNext, gNext, pUse, rUse, alphaUsed * dphi0)
                  end
          end
      val p0 = rvScale (~1.0, g0)
    in
      loop (0, initial, f0, g0, p0, true, 0.0)
    end

  fun conjugateGradient {
      objective : real vector -> real,
      grad : real vector -> real vector,
      initial : real vector,
      gradTol : real,
      maxIter : int
    } : opt_result =
    let
      val res =
        conjugateGradientCore {
          whereName = "Optimize.conjugateGradient",
          objective = fn rv => objective (rvToBoxed rv),
          grad = fn rv => boxedToRv (grad (rvToBoxed rv)),
          initial = boxedToRv initial,
          gradTol = gradTol,
          maxIter = maxIter
        }
    in
      {params = rvToBoxed (#params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end
end
