(* 1D root-finding and unconstrained nonlinear optimization: safeguarded Brent,
   Levenberg-Marquardt nonlinear least squares, Nelder-Mead simplex search,
   L-BFGS, and Polak-Ribiere+ nonlinear conjugate gradient. *)

(* Implements: OPTIMIZE *)
structure Optimize :> OPTIMIZE =
struct
  exception OptimizationError of string

  type root_result = {
    root : real,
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
    else raise OptimizationError (whereName ^ ": non-finite value")

  fun checkFiniteVec (whereName : string, v : real vector) : unit =
    let
      val n = Vector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (Vector.sub (v, i))) then
          raise OptimizationError (whereName ^ ": non-finite vector entry")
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
      val a0 = checkFinite ("brent", a)
      val b0 = checkFinite ("brent", b)
      val tol0 = checkFinite ("brent", tol)
      val () =
        if tol0 < 0.0 then raise OptimizationError "brent: negative tolerance"
        else if maxIter < 0 then raise OptimizationError "brent: negative maxIter"
        else ()
      val fa0 = checkFinite ("brent", f a0)
      val fb0 = checkFinite ("brent", f b0)
    in
      if Real.== (fa0, 0.0) then
        {root = a0, value = fa0, iterations = 0, converged = true}
      else if Real.== (fb0, 0.0) then
        {root = b0, value = fb0, iterations = 0, converged = true}
      else if (fa0 > 0.0 andalso fb0 > 0.0) orelse (fa0 < 0.0 andalso fb0 < 0.0) then
        raise OptimizationError "brent: root is not bracketed"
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
                  val fbNext = checkFinite ("brent", f bNext)
                in
                  loop (iter + 1, b2, fb2, bNext, fbNext, c2, fc2, d2, e2)
                end
            end
        in
          loop (0, a0, fa0, b0, fb0, a0, fa0, b0 - a0, b0 - a0)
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
        if dim = 0 then raise OptimizationError "levenbergMarquardt: empty initial vector"
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          raise OptimizationError "levenbergMarquardt: invalid tolerance"
        else if maxIter < 0 then
          raise OptimizationError "levenbergMarquardt: negative maxIter"
        else checkFiniteVec ("levenbergMarquardt", initial)
      val r0 = residuals initial
      val nRes = Vector.length r0
      val () =
        if nRes = 0 then raise OptimizationError "levenbergMarquardt: empty residual vector"
        else checkFiniteVec ("levenbergMarquardt", r0)
      val sse0 = checkFinite ("levenbergMarquardt", vecSumSq r0)
      val invN = 1.0 / Real.fromInt nRes

      fun evalResidualsStrict (u : real vector) : real vector =
        let
          val rv = residuals u
          val () =
            if Vector.length rv <> nRes then
              raise OptimizationError "levenbergMarquardt: inconsistent residual vector length"
            else checkFiniteVec ("levenbergMarquardt", rv)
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
                      val mat = LinAlg.tabulate (dim, dim, fn (row, col) =>
                        let val base = Array.sub (aData, row * dim + col)
                        in
                          if row = col then base + lam * Real.max (1.0, base)
                          else base
                        end)
                      val stepOpt : real vector option =
                        (SOME (LinAlg.solveLu (mat, rhs)))
                        handle LinAlg.SingularMatrix _ => NONE
                             | LinAlg.DimensionMismatch _ => NONE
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
        if dim = 0 then raise OptimizationError "nelderMead: empty initial vector"
        else if Vector.length step <> dim then
          raise OptimizationError "nelderMead: step length does not match initial vector"
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          raise OptimizationError "nelderMead: invalid tolerance"
        else if maxIter < 0 then
          raise OptimizationError "nelderMead: negative maxIter"
        else
          (checkFiniteVec ("nelderMead", initial);
           checkFiniteVec ("nelderMead", step))

      fun evalObj (u : real vector) : real =
        checkFinite ("nelderMead", objective u)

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

  (* ---- Safeguarded strong Wolfe line search (Nocedal-Wright Alg. 3.5 & 3.6) ---- *)

  fun strongWolfeSearch {
      whereName : string,
      objective : real vector -> real,
      grad : real vector -> real vector,
      dim : int,
      x0 : real vector,
      f0 : real,
      g0 : real vector,
      p : real vector,
      dphi0 : real,
      c1 : real,
      c2 : real,
      alphaInit : real
    } : (real * real vector * real * real vector) option =
    let
      val alphaMax = 1.0e8 * Real.max (1.0, alphaInit)
      val curThresh = ~c2 * dphi0

      fun evalSafe (alpha : real) : (real vector * real * real vector) option =
        let
          val x = vecAddScaled (x0, alpha, p)
          val f = objective x
          val g = grad x
          val () =
            if Vector.length g <> dim then
              raise OptimizationError (whereName ^ ": gradient vector length mismatch")
            else ()
        in
          if Real.isFinite f andalso isAllFiniteVec g then SOME (x, f, g)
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
                aLo : real, xLo : real vector, phiLo : real, gLo : real vector, dphiLo : real,
                aHi : real, xHi : real vector, phiHi : real, gHi : real vector, dphiHi : real)
               : (real * real vector * real * real vector) option =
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
                  val dphiJ = vecDot (gJ, p)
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
                   aPrev : real, xPrev : real vector, phiPrev : real, gPrev : real vector, dphiPrev : real,
                   aCurr : real) : (real * real vector * real * real vector) option =
        if step >= 40 then
          if aPrev > 0.0 then SOME (aPrev, xPrev, phiPrev, gPrev) else NONE
        else
          case evalSafe aCurr of
            NONE =>
              if shrinks >= 50 orelse aCurr <= 1.0e~15 then
                if step = 0 then
                  raise OptimizationError (whereName ^ ": non-finite objective or gradient")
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
                val dphiCurr = vecDot (gCurr, p)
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

  (* ---- Limited-memory BFGS (Nocedal-Wright two-loop recursion) ---- *)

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
      val dim = Vector.length initial
      val () =
        if dim = 0 then raise OptimizationError "lbfgs: empty initial vector"
        else if historySize < 1 then raise OptimizationError "lbfgs: historySize must be >= 1"
        else if maxIter < 0 then raise OptimizationError "lbfgs: negative maxIter"
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          raise OptimizationError "lbfgs: invalid gradTol"
        else if not (Real.isFinite stepTol) orelse stepTol < 0.0 then
          raise OptimizationError "lbfgs: invalid stepTol"
        else checkFiniteVec ("lbfgs", initial)

      val m = Int.max (1, historySize)
      val f0 = checkFinite ("lbfgs", objective initial)
      val g0 = grad initial
      val () =
        if Vector.length g0 <> dim then
          raise OptimizationError "lbfgs: gradient vector length mismatch"
        else checkFiniteVec ("lbfgs", g0)

      fun takePrefix (0, _) = []
        | takePrefix (_, []) = []
        | takePrefix (k, x :: xs) = x :: takePrefix (k - 1, xs)

      fun twoLoopDir (g : real vector, hist : (real vector * real vector * real) list, gamma : real) : real vector =
        let
          fun bwd ([], q, revAlphas) = (q, revAlphas)
            | bwd ((s, y, rho) :: rest, q, revAlphas) =
                let
                  val a = rho * vecDot (s, q)
                  val qNext = vecAddScaled (q, ~a, y)
                in
                  bwd (rest, qNext, (a, s, y, rho) :: revAlphas)
                end
          val (qFinal, revAlphas) = bwd (hist, g, [])
          val r0 = vecScale (gamma, qFinal)
          fun fwd ([], r) = r
            | fwd ((a, s, y, rho) :: rest, r) =
                let
                  val b = rho * vecDot (y, r)
                  val rNext = vecAddScaled (r, a - b, s)
                in
                  fwd (rest, rNext)
                end
          val rFinal = fwd (revAlphas, r0)
        in
          vecScale (~1.0, rFinal)
        end

      fun loop (iter : int,
                x : real vector, f : real, g : real vector,
                hist : (real vector * real vector * real) list,
                gamma : real) : opt_result =
        if vecNormInf g <= gradTol then
          {params = x, objective = f, iterations = iter, converged = true}
        else if iter >= maxIter then
          {params = x, objective = f, iterations = iter, converged = false}
        else
          let
            val pCand = twoLoopDir (g, hist, gamma)
            val dCand = vecDot (g, pCand)
            val (p, usedHist) =
              if Real.isFinite dCand andalso dCand < 0.0 then (pCand, not (null hist))
              else (vecScale (~1.0, g), false)
            val dphi0 = vecDot (g, p)
            val alphaInit =
              if usedHist then 1.0
              else
                let val gn = vecNorm2 g
                in if gn > 1.0 then 1.0 / gn else 1.0 end
            val lsRes =
              strongWolfeSearch {
                whereName = "lbfgs",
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
                      val pSteep = vecScale (~1.0, g)
                      val dSteep = vecDot (g, pSteep)
                      val gn = vecNorm2 g
                      val a0 = if gn > 1.0 then 1.0 / gn else 1.0
                    in
                      strongWolfeSearch {
                        whereName = "lbfgs",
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
                 converged = vecNormInf g <= gradTol}
            | SOME (_, xNext, fNext, gNext) =>
                let
                  val s = vecSub (xNext, x)
                  val y = vecSub (gNext, g)
                  val sInf = vecNormInf s
                  val gInf = vecNormInf gNext
                in
                  if gInf <= gradTol orelse sInf <= stepTol then
                    {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                  else
                    let
                      val ys = vecDot (y, s)
                      val normY = vecNorm2 y
                      val normS = vecNorm2 s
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

  (* ---- Polak-Ribiere+ nonlinear conjugate gradient with Powell restart ---- *)

  fun conjugateGradient {
      objective : real vector -> real,
      grad : real vector -> real vector,
      initial : real vector,
      gradTol : real,
      maxIter : int
    } : opt_result =
    let
      val dim = Vector.length initial
      val () =
        if dim = 0 then raise OptimizationError "conjugateGradient: empty initial vector"
        else if maxIter < 0 then raise OptimizationError "conjugateGradient: negative maxIter"
        else if not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          raise OptimizationError "conjugateGradient: invalid gradTol"
        else checkFiniteVec ("conjugateGradient", initial)

      val f0 = checkFinite ("conjugateGradient", objective initial)
      val g0 = grad initial
      val () =
        if Vector.length g0 <> dim then
          raise OptimizationError "conjugateGradient: gradient vector length mismatch"
        else checkFiniteVec ("conjugateGradient", g0)

      fun loop (iter : int,
                x : real vector, f : real, g : real vector,
                p : real vector, isRestart : bool, prevSlopeAlpha : real) : opt_result =
        if vecNormInf g <= gradTol then
          {params = x, objective = f, iterations = iter, converged = true}
        else if iter >= maxIter then
          {params = x, objective = f, iterations = iter, converged = false}
        else
          let
            val dCand = vecDot (g, p)
            val (dir, dphi0, restarted) =
              if Real.isFinite dCand andalso dCand < 0.0 then (p, dCand, isRestart)
              else
                let val pSteep = vecScale (~1.0, g)
                in (pSteep, vecDot (g, pSteep), true) end
            val alphaInit =
              if restarted orelse not (Real.isFinite prevSlopeAlpha) orelse prevSlopeAlpha <= 0.0 then
                let val gn = vecNorm2 g
                in if gn > 1.0 then 1.0 / gn else 1.0 end
              else
                let val aCand = prevSlopeAlpha / dphi0
                in
                  if Real.isFinite aCand andalso aCand > 0.0 then
                    Real.max (1.0e~4, Real.min (10.0, aCand))
                  else 1.0
                end
            val lsRes =
              strongWolfeSearch {
                whereName = "conjugateGradient",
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
                      val pSteep = vecScale (~1.0, g)
                      val dSteep = vecDot (g, pSteep)
                      val gn = vecNorm2 g
                      val a0 = if gn > 1.0 then 1.0 / gn else 1.0
                    in
                      strongWolfeSearch {
                        whereName = "conjugateGradient",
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
                 converged = vecNormInf g <= gradTol}
            | SOME (alphaUsed, xNext, fNext, gNext) =>
                if vecNormInf gNext <= gradTol then
                  {params = xNext, objective = fNext, iterations = iter + 1, converged = true}
                else
                  let
                    val gg = vecDot (g, g)
                    val gNextSq = vecDot (gNext, gNext)
                    val gNextG = vecDot (gNext, g)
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
                      if Real.== (beta, 0.0) then vecScale (~1.0, gNext)
                      else vecAddScaled (vecScale (~1.0, gNext), beta, dir)
                    val dNext = vecDot (gNext, pNext)
                    val (pUse, rUse) =
                      if Real.isFinite dNext andalso dNext < 0.0 then
                        (pNext, Real.== (beta, 0.0))
                      else
                        (vecScale (~1.0, gNext), true)
                  in
                    loop (iter + 1, xNext, fNext, gNext, pUse, rUse, alphaUsed * dphi0)
                  end
          end
      val p0 = vecScale (~1.0, g0)
    in
      loop (0, initial, f0, g0, p0, true, 0.0)
    end
end
