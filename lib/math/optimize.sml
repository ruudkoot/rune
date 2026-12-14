(* 1D root-finding and unconstrained nonlinear optimization: safeguarded Brent,
   Levenberg-Marquardt nonlinear least squares, and Nelder-Mead simplex search. *)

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

  fun vecAdd (a : real vector, b : real vector) : real vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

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
end
