(* Scalar root-finding (geometric bracketing, Brent, Alefeld-Potra-Shi TOMS 748,
   safeguarded Newton and Halley) and zero-tensor dense nD nonlinear system
   solvers (MINPACK Powell hybrid dogleg hybrd/hybrj with QR Givens rank-1
   updates, Armijo damped Newton, Good/Bad Broyden, and Type-I/II Anderson). *)

(* Implements: ROOT_FIND *)
structure RootFind :> ROOT_FIND =
struct
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  type bracket_result = {
    a : real,
    b : real,
    fa : real,
    fb : real
  }

  type sys_result = {
    x : RealVector.vector,
    residual : RealVector.vector,
    residualNorm : real,
    iterations : int,
    evaluations : int,
    converged : bool
  }

  datatype broyden_kind =
      GoodBroyden
    | BadBroyden

  datatype anderson_kind =
      TypeI
    | TypeII

  val epsMach = FloatConst.machineEps
  val sqrtEps = Math.sqrt epsMach
  val minPos = FloatConst.minNormalPos

  (* ---- Shared validation and vector helpers ---- *)

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite real value")

  fun checkFiniteVec (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")

  fun sameSign (x : real, y : real) : bool =
    (x > 0.0 andalso y > 0.0) orelse (x < 0.0 andalso y < 0.0)

  fun norm2Vec (v : RealVector.vector) : real =
    let
      val sMax = RealVector.foldl (fn (x, acc) => Real.max (acc, Real.abs x)) 0.0 v
    in
      if Real.== (sMax, 0.0) then 0.0
      else
        let
          val inv = 1.0 / sMax
          val ss = RealVector.foldl (fn (x, acc) =>
            let val u = x * inv in acc + u * u end) 0.0 v
        in
          sMax * Math.sqrt ss
        end
    end

  fun norm2Arr (a : RealArray.array, start : int, len : int) : real =
    let
      fun findMax (i, best) =
        if i >= len then best
        else findMax (i + 1, Real.max (best, Real.abs (RealArray.sub (a, start + i))))
      val sMax = findMax (0, 0.0)
    in
      if Real.== (sMax, 0.0) then 0.0
      else
        let
          val inv = 1.0 / sMax
          fun sumSq (i, acc) =
            if i >= len then acc
            else
              let val u = RealArray.sub (a, start + i) * inv
              in sumSq (i + 1, acc + u * u) end
        in
          sMax * Math.sqrt (sumSq (0, 0.0))
        end
    end

  fun evalSys (whereName : string, f : RealVector.vector -> RealVector.vector,
               n : int, x : RealVector.vector, evalsRef : int ref) : RealVector.vector =
    let
      val fx = f x
      val () = evalsRef := !evalsRef + 1
    in
      if RealVector.length fx <> n then
        MathError.raiseError (MathError.DimensionMismatch, whereName,
          "system output dimension does not match input dimension")
      else
        (checkFiniteVec (whereName, fx); fx)
    end

  fun evalJacMat (whereName : string,
                  jacOpt : (RealVector.vector -> RealVector.vector vector) option,
                  f : RealVector.vector -> RealVector.vector,
                  n : int, x : RealVector.vector, fx : RealVector.vector,
                  central : bool, evalsRef : int ref) : RealArray.array =
    let
      val mat = RealArray.array (n * n, 0.0)
    in
      case jacOpt of
        SOME jacFn =>
          let
            val rows = jacFn x
            val () =
              if Vector.length rows <> n then
                MathError.raiseError (MathError.DimensionMismatch, whereName,
                  "Jacobian row count does not match input dimension")
              else ()
            fun fillRow i =
              if i >= n then ()
              else
                let
                  val row = Vector.sub (rows, i)
                  val () =
                    if RealVector.length row <> n then
                      MathError.raiseError (MathError.DimensionMismatch, whereName,
                        "Jacobian column count does not match input dimension")
                    else ()
                  fun fillCol j =
                    if j >= n then ()
                    else
                      let val v = checkFinite (whereName, RealVector.sub (row, j))
                      in
                        RealArray.update (mat, i * n + j, v);
                        fillCol (j + 1)
                      end
                in
                  fillCol 0;
                  fillRow (i + 1)
                end
          in
            fillRow 0;
            mat
          end
      | NONE =>
          let
            val hScale = if central then 6.0e~6 else sqrtEps
            fun fillCol j =
              if j >= n then ()
              else
                let
                  val xj = RealVector.sub (x, j)
                  val h = hScale * Real.max (Real.abs xj, 1.0)
                  val xPlus = RealVector.tabulate (n, fn k =>
                    if k = j then xj + h else RealVector.sub (x, k))
                  val hActual = RealVector.sub (xPlus, j) - xj
                  val fPlus = evalSys (whereName, f, n, xPlus, evalsRef)
                in
                  if central then
                    let
                      val xMinus = RealVector.tabulate (n, fn k =>
                        if k = j then xj - hActual else RealVector.sub (x, k))
                      val fMinus = evalSys (whereName, f, n, xMinus, evalsRef)
                      val inv2h = 0.5 / hActual
                      fun setRows i =
                        if i >= n then ()
                        else
                          (RealArray.update (mat, i * n + j,
                             (RealVector.sub (fPlus, i) - RealVector.sub (fMinus, i)) * inv2h);
                           setRows (i + 1))
                    in
                      setRows 0;
                      fillCol (j + 1)
                    end
                  else
                    let
                      val invh = 1.0 / hActual
                      fun setRows i =
                        if i >= n then ()
                        else
                          (RealArray.update (mat, i * n + j,
                             (RealVector.sub (fPlus, i) - RealVector.sub (fx, i)) * invh);
                           setRows (i + 1))
                    in
                      setRows 0;
                      fillCol (j + 1)
                    end
                end
          in
            fillCol 0;
            mat
          end
    end

  (* ---- Compact internal dense LU (partial pivoting) over RealArray ---- *)

  (* Solves A * x = b in-place on copies; returns SOME x or NONE if singular. *)
  fun luSolve (n : int, aMat : RealArray.array, bVec : RealArray.array) : RealArray.array option =
    let
      val lu = RealArray.tabulate (n * n, fn idx => RealArray.sub (aMat, idx))
      val rhs = RealArray.tabulate (n, fn i => RealArray.sub (bVec, i))
      fun elim k =
        if k >= n then true
        else
          let
            fun findPiv (i, bestI, bestV) =
              if i >= n then (bestI, bestV)
              else
                let val v = Real.abs (RealArray.sub (lu, i * n + k))
                in if v > bestV then findPiv (i + 1, i, v) else findPiv (i + 1, bestI, bestV) end
            val (piv, pivVal) = findPiv (k, k, ~1.0)
          in
            if pivVal <= minPos orelse not (Real.isFinite pivVal) then false
            else
              let
                val () =
                  if piv <> k then
                    let
                      fun swapCol j =
                        if j >= n then ()
                        else
                          let
                            val t = RealArray.sub (lu, k * n + j)
                          in
                            RealArray.update (lu, k * n + j, RealArray.sub (lu, piv * n + j));
                            RealArray.update (lu, piv * n + j, t);
                            swapCol (j + 1)
                          end
                      val tr = RealArray.sub (rhs, k)
                    in
                      swapCol k;
                      RealArray.update (rhs, k, RealArray.sub (rhs, piv));
                      RealArray.update (rhs, piv, tr)
                    end
                  else ()
                val diag = RealArray.sub (lu, k * n + k)
                fun elimRows i =
                  if i >= n then ()
                  else
                    let
                      val mult = RealArray.sub (lu, i * n + k) / diag
                      fun elimCols j =
                        if j >= n then ()
                        else
                          (RealArray.update (lu, i * n + j,
                             RealArray.sub (lu, i * n + j) - mult * RealArray.sub (lu, k * n + j));
                           elimCols (j + 1))
                    in
                      RealArray.update (lu, i * n + k, 0.0);
                      elimCols (k + 1);
                      RealArray.update (rhs, i, RealArray.sub (rhs, i) - mult * RealArray.sub (rhs, k));
                      elimRows (i + 1)
                    end
              in
                elimRows (k + 1);
                elim (k + 1)
              end
          end
    in
      if not (elim 0) then NONE
      else
        let
          val x = RealArray.array (n, 0.0)
          fun backSub i =
            if i < 0 then ()
            else
              let
                fun dot (j, acc) =
                  if j >= n then acc
                  else dot (j + 1, acc + RealArray.sub (lu, i * n + j) * RealArray.sub (x, j))
                val s = RealArray.sub (rhs, i) - dot (i + 1, 0.0)
              in
                RealArray.update (x, i, s / RealArray.sub (lu, i * n + i));
                backSub (i - 1)
              end
          val () = backSub (n - 1)
        in
          SOME x
        end
    end

  (* Matrix inversion via LU (for Broyden initial H0 = J0^{-1}). *)
  fun invertMatrix (n : int, aMat : RealArray.array) : RealArray.array option =
    let
      val lu = RealArray.tabulate (n * n, fn idx => RealArray.sub (aMat, idx))
      val inv = RealArray.tabulate (n * n, fn idx =>
        if (idx div n) = (idx mod n) then 1.0 else 0.0)
      fun elim k =
        if k >= n then true
        else
          let
            fun findPiv (i, bestI, bestV) =
              if i >= n then (bestI, bestV)
              else
                let val v = Real.abs (RealArray.sub (lu, i * n + k))
                in if v > bestV then findPiv (i + 1, i, v) else findPiv (i + 1, bestI, bestV) end
            val (piv, pivVal) = findPiv (k, k, ~1.0)
          in
            if pivVal <= 1.0e~14 orelse not (Real.isFinite pivVal) then false
            else
              let
                val () =
                  if piv <> k then
                    let
                      fun swapRow (arr, j) =
                        if j >= n then ()
                        else
                          let val t = RealArray.sub (arr, k * n + j)
                          in
                            RealArray.update (arr, k * n + j, RealArray.sub (arr, piv * n + j));
                            RealArray.update (arr, piv * n + j, t);
                            swapRow (arr, j + 1)
                          end
                    in
                      swapRow (lu, k);
                      swapRow (inv, 0)
                    end
                  else ()
                val invDiag = 1.0 / RealArray.sub (lu, k * n + k)
                fun scaleRow (arr, j) =
                  if j >= n then ()
                  else
                    (RealArray.update (arr, k * n + j, RealArray.sub (arr, k * n + j) * invDiag);
                     scaleRow (arr, j + 1))
                val () = scaleRow (lu, k)
                val () = scaleRow (inv, 0)
                fun elimOther i =
                  if i >= n then ()
                  else if i = k then elimOther (i + 1)
                  else
                    let
                      val mult = RealArray.sub (lu, i * n + k)
                      fun subRow (arr, j) =
                        if j >= n then ()
                        else
                          (RealArray.update (arr, i * n + j,
                             RealArray.sub (arr, i * n + j) - mult * RealArray.sub (arr, k * n + j));
                           subRow (arr, j + 1))
                    in
                      if not (Real.== (mult, 0.0)) then
                        (subRow (lu, k); subRow (inv, 0))
                      else ();
                      elimOther (i + 1)
                    end
              in
                elimOther 0;
                elim (k + 1)
              end
          end
    in
      if elim 0 then SOME inv else NONE
    end

  (* ---- 1D Root Finding ---- *)

  fun bracket {f : real -> real, a : real, b : real, factor : real, maxIter : int} : bracket_result option =
    let
      val a0 = checkFinite ("RootFind.bracket", a)
      val b0 = checkFinite ("RootFind.bracket", b)
      val fac = checkFinite ("RootFind.bracket", factor)
      val () =
        if Real.== (a0, b0) then
          MathError.raiseError (MathError.Domain, "RootFind.bracket", "initial bounds must be distinct")
        else if fac <= 1.0 then
          MathError.raiseError (MathError.Domain, "RootFind.bracket", "expansion factor must exceed 1.0")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "RootFind.bracket", "maxIter must be non-negative")
        else ()
      val (x1, x2) = if a0 < b0 then (a0, b0) else (b0, a0)
      val f1 = checkFinite ("RootFind.bracket", f x1)
      val f2 = checkFinite ("RootFind.bracket", f x2)
      fun loop (iter, lo, flo, hi, fhi) =
        if Real.== (flo, 0.0) orelse Real.== (fhi, 0.0) orelse not (sameSign (flo, fhi)) then
          SOME {a = lo, b = hi, fa = flo, fb = fhi}
        else if iter >= maxIter then
          NONE
        else
          let
            val span = hi - lo
          in
            if Real.abs flo < Real.abs fhi then
              let
                val lo' = lo - fac * span
              in
                if not (Real.isFinite lo') then NONE
                else loop (iter + 1, lo', checkFinite ("RootFind.bracket", f lo'), hi, fhi)
              end
            else
              let
                val hi' = hi + fac * span
              in
                if not (Real.isFinite hi') then NONE
                else loop (iter + 1, lo, flo, hi', checkFinite ("RootFind.bracket", f hi'))
              end
          end
    in
      loop (0, x1, f1, x2, f2)
    end

  fun brent spec = Optimize.brent spec

  (* Alefeld-Potra-Shi (1995) Algorithm 748 (ACM TOMS Vol. 21 No. 3, Algorithm 4.2). *)
  fun toms748 {f : real -> real, a : real, b : real, absTol : real, relTol : real, maxIter : int} : root_result =
    let
      val a0 = checkFinite ("RootFind.toms748", a)
      val b0 = checkFinite ("RootFind.toms748", b)
      val atol = checkFinite ("RootFind.toms748", absTol)
      val rtol = checkFinite ("RootFind.toms748", relTol)
      val () =
        if atol < 0.0 orelse rtol < 0.0 orelse (Real.== (atol, 0.0) andalso Real.== (rtol, 0.0)) then
          MathError.raiseError (MathError.Domain, "RootFind.toms748", "invalid tolerances")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "RootFind.toms748", "negative maxIter")
        else ()
      val (xLo, xHi) = if a0 <= b0 then (a0, b0) else (b0, a0)
      val fLo = checkFinite ("RootFind.toms748", f xLo)
      val fHi = checkFinite ("RootFind.toms748", f xHi)
    in
      if Real.== (fLo, 0.0) then
        {root = xLo, value = fLo, iterations = 0, converged = true}
      else if Real.== (fHi, 0.0) then
        {root = xHi, value = fHi, iterations = 0, converged = true}
      else if sameSign (fLo, fHi) then
        MathError.raiseError (MathError.Domain, "RootFind.toms748", "root is not bracketed")
      else
        let
          fun tolAt (lo, hi) =
            atol + rtol * Real.max (Real.abs lo, Real.abs hi)

          fun secant (lo, flo, hi, fhi) =
            let
              val c = lo - flo * ((hi - lo) / (fhi - flo))
              val eps = 2.0 * epsMach * Real.max (Real.abs lo, Real.abs hi)
            in
              if not (Real.isFinite c) orelse c <= lo + eps orelse c >= hi - eps then
                0.5 * (lo + hi)
              else c
            end

          (* k Newton steps on the interpolating quadratic through (lo, hi, d). *)
          fun newtonQuad (lo, flo, hi, fhi, d, fd, kSteps) =
            let
              val fba = (fhi - flo) / (hi - lo)
              val fdb = (fd - fhi) / (d - hi)
              val aQuad = (fdb - fba) / (d - lo)
            in
              if not (Real.isFinite aQuad) orelse Real.== (aQuad, 0.0) then
                secant (lo, flo, hi, fhi)
              else
                let
                  val c0 = if aQuad * flo > 0.0 then lo else hi
                  fun newtonStep (j, c) =
                    if j >= kSteps then c
                    else
                      let
                        val pc = flo + fba * (c - lo) + aQuad * (c - lo) * (c - hi)
                        val dpc = fba + aQuad * ((c - lo) + (c - hi))
                      in
                        if Real.== (dpc, 0.0) orelse not (Real.isFinite dpc) then c
                        else
                          let val c' = c - pc / dpc
                          in
                            if not (Real.isFinite c') then c
                            else newtonStep (j + 1, c')
                          end
                      end
                  val c = newtonStep (0, c0)
                  val eps = 2.0 * epsMach * Real.max (Real.abs lo, Real.abs hi)
                in
                  if not (Real.isFinite c) orelse c <= lo + eps orelse c >= hi - eps then
                    secant (lo, flo, hi, fhi)
                  else c
                end
            end

          (* Inverse cubic interpolation through (lo, hi, d, e). *)
          fun invCubic (lo, flo, hi, fhi, d, fd, e, fe) =
            let
              val q11 = (d - e) * fd / (fe - fd)
              val q21 = (hi - d) * fhi / (fd - fhi)
              val q31 = (lo - hi) * flo / (fhi - flo)
              val d21 = (hi - d) * fd / (fd - fhi)
              val d31 = (lo - hi) * fhi / (fhi - flo)
              val q22 = (d21 - q11) * fhi / (fe - fhi)
              val q32 = (d31 - q21) * flo / (fd - flo)
              val d32 = (d31 - q21) * fd / (fd - flo)
              val q33 = (d32 - q22) * flo / (fe - flo)
              val c = lo + q31 + q32 + q33
              val eps = 2.0 * epsMach * Real.max (Real.abs lo, Real.abs hi)
            in
              if Real.isFinite c andalso c > lo + eps andalso c < hi - eps then SOME c
              else NONE
            end

          fun distinct4 (f1, f2, f3, f4) =
            let
              fun neq (x, y) = Real.abs (x - y) > 1.0e~300
            in
              neq (f1, f2) andalso neq (f1, f3) andalso neq (f1, f4)
              andalso neq (f2, f3) andalso neq (f2, f4) andalso neq (f3, f4)
            end

          fun updateBracket (lo, flo, hi, fhi, c) =
            let
              val fc = checkFinite ("RootFind.toms748", f c)
            in
              if Real.== (fc, 0.0) then
                (c, 0.0, c, 0.0, lo, flo, true)
              else if sameSign (flo, fc) then
                (c, fc, hi, fhi, lo, flo, false)
              else
                (lo, flo, c, fc, hi, fhi, false)
            end

          fun bestEndpoint (lo, flo, hi, fhi) =
            if Real.abs flo <= Real.abs fhi then (lo, flo) else (hi, fhi)

          fun loop (iter, lo, flo, hi, fhi, d, fd, e, fe, hasE) =
            let
              val (rx, rfx) = bestEndpoint (lo, flo, hi, fhi)
              val tol = tolAt (lo, hi)
            in
              if hi - lo <= tol orelse Real.== (rfx, 0.0) then
                {root = rx, value = rfx, iterations = iter, converged = true}
              else if iter >= maxIter then
                {root = rx, value = rfx, iterations = iter, converged = false}
              else
                let
                  val width0 = hi - lo
                  (* Step 1: cubic (if 4 distinct points) else quadratic (2 Newton steps) *)
                  val c1 =
                    if hasE andalso distinct4 (flo, fhi, fd, fe) then
                      case invCubic (lo, flo, hi, fhi, d, fd, e, fe) of
                        SOME c => c
                      | NONE => newtonQuad (lo, flo, hi, fhi, d, fd, 2)
                    else
                      newtonQuad (lo, flo, hi, fhi, d, fd, 2)
                  val (lo1, flo1, hi1, fhi1, d1, fd1, hit1) = updateBracket (lo, flo, hi, fhi, c1)
                in
                  if hit1 then
                    {root = lo1, value = 0.0, iterations = iter + 1, converged = true}
                  else if hi1 - lo1 <= tolAt (lo1, hi1) then
                    let val (r1, rf1) = bestEndpoint (lo1, flo1, hi1, fhi1)
                    in {root = r1, value = rf1, iterations = iter + 1, converged = true} end
                  else
                    let
                      val (e1, fe1) = (d, fd)
                      (* Step 2: cubic else quadratic (3 Newton steps) *)
                      val c2 =
                        if distinct4 (flo1, fhi1, fd1, fe1) then
                          case invCubic (lo1, flo1, hi1, fhi1, d1, fd1, e1, fe1) of
                            SOME c => c
                          | NONE => newtonQuad (lo1, flo1, hi1, fhi1, d1, fd1, 3)
                        else
                          newtonQuad (lo1, flo1, hi1, fhi1, d1, fd1, 3)
                      val (lo2, flo2, hi2, fhi2, d2, fd2, hit2) = updateBracket (lo1, flo1, hi1, fhi1, c2)
                    in
                      if hit2 then
                        {root = lo2, value = 0.0, iterations = iter + 1, converged = true}
                      else if hi2 - lo2 <= tolAt (lo2, hi2) then
                        let val (r2, rf2) = bestEndpoint (lo2, flo2, hi2, fhi2)
                        in {root = r2, value = rf2, iterations = iter + 1, converged = true} end
                      else
                        let
                          val (e2, fe2) = (d1, fd1)
                          (* Step 3: double-length secant *)
                          val (u, fu) = bestEndpoint (lo2, flo2, hi2, fhi2)
                          val cSec = u - 2.0 * fu * ((hi2 - lo2) / (fhi2 - flo2))
                          val c3 =
                            if not (Real.isFinite cSec) orelse Real.abs (cSec - u) > 0.5 * (hi2 - lo2)
                               orelse cSec <= lo2 orelse cSec >= hi2 then
                              0.5 * (lo2 + hi2)
                            else cSec
                          val (lo3, flo3, hi3, fhi3, d3, fd3, hit3) = updateBracket (lo2, flo2, hi2, fhi2, c3)
                        in
                          if hit3 then
                            {root = lo3, value = 0.0, iterations = iter + 1, converged = true}
                          else if hi3 - lo3 <= 0.5 * width0 then
                            loop (iter + 1, lo3, flo3, hi3, fhi3, d3, fd3, d2, fd2, true)
                          else
                            (* Step 4: bisection safeguard *)
                            let
                              val mid = 0.5 * (lo3 + hi3)
                              val (lo4, flo4, hi4, fhi4, d4, fd4, hit4) = updateBracket (lo3, flo3, hi3, fhi3, mid)
                            in
                              if hit4 then
                                {root = lo4, value = 0.0, iterations = iter + 1, converged = true}
                              else
                                loop (iter + 1, lo4, flo4, hi4, fhi4, d4, fd4, d3, fd3, true)
                            end
                        end
                    end
                end
            end

          (* Iteration 1: secant step to initialize d *)
          val c0 = secant (xLo, fLo, xHi, fHi)
          val (lo1, flo1, hi1, fhi1, d1, fd1, hit0) = updateBracket (xLo, fLo, xHi, fHi, c0)
        in
          if hit0 then
            {root = lo1, value = 0.0, iterations = 1, converged = true}
          else if maxIter = 0 then
            let val (rx, rfx) = bestEndpoint (xLo, fLo, xHi, fHi)
            in {root = rx, value = rfx, iterations = 0, converged = (xHi - xLo <= tolAt (xLo, xHi))} end
          else
            loop (1, lo1, flo1, hi1, fhi1, d1, fd1, d1, fd1, false)
        end
    end

  fun newton1d {f : real -> real, df : real -> real, x0 : real,
                bracket : (real * real) option, absTol : real, relTol : real, maxIter : int} : root_result =
    let
      val xInit = checkFinite ("RootFind.newton1d", x0)
      val atol = checkFinite ("RootFind.newton1d", absTol)
      val rtol = checkFinite ("RootFind.newton1d", relTol)
      val () =
        if atol < 0.0 orelse rtol < 0.0 then
          MathError.raiseError (MathError.Domain, "RootFind.newton1d", "negative tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "RootFind.newton1d", "negative maxIter")
        else ()
    in
      case bracket of
        NONE =>
          let
            fun loop (iter, x) =
              let
                val fx = checkFinite ("RootFind.newton1d", f x)
                val tol = atol + rtol * Real.abs x
              in
                if Real.abs fx <= atol orelse Real.== (fx, 0.0) then
                  {root = x, value = fx, iterations = iter, converged = true}
                else if iter >= maxIter then
                  {root = x, value = fx, iterations = iter, converged = false}
                else
                  let
                    val dfx = checkFinite ("RootFind.newton1d", df x)
                  in
                    if Real.abs dfx <= minPos then
                      {root = x, value = fx, iterations = iter, converged = false}
                    else
                      let
                        val dx = fx / dfx
                        val xNew = x - dx
                      in
                        if not (Real.isFinite xNew) then
                          {root = x, value = fx, iterations = iter, converged = false}
                        else if Real.abs dx <= tol then
                          let val fxNew = checkFinite ("RootFind.newton1d", f xNew)
                          in {root = xNew, value = fxNew, iterations = iter + 1, converged = true} end
                        else
                          loop (iter + 1, xNew)
                      end
                  end
              end
          in
            loop (0, xInit)
          end
      | SOME (a, b) =>
          let
            val a0 = checkFinite ("RootFind.newton1d", a)
            val b0 = checkFinite ("RootFind.newton1d", b)
            val (lo0, hi0) = if a0 <= b0 then (a0, b0) else (b0, a0)
            val flo0 = checkFinite ("RootFind.newton1d", f lo0)
            val fhi0 = checkFinite ("RootFind.newton1d", f hi0)
          in
            if Real.== (flo0, 0.0) then {root = lo0, value = 0.0, iterations = 0, converged = true}
            else if Real.== (fhi0, 0.0) then {root = hi0, value = 0.0, iterations = 0, converged = true}
            else if sameSign (flo0, fhi0) then
              MathError.raiseError (MathError.Domain, "RootFind.newton1d", "bracket endpoints do not change sign")
            else
              let
                val xStart = if xInit > lo0 andalso xInit < hi0 then xInit else 0.5 * (lo0 + hi0)
                fun loop (iter, lo, flo, hi, fhi, x, dxOld) =
                  let
                    val fx = checkFinite ("RootFind.newton1d", f x)
                    val tol = atol + rtol * Real.max (Real.abs lo, Real.abs hi)
                    val (lo', flo', hi', fhi') =
                      if Real.== (fx, 0.0) then (x, 0.0, x, 0.0)
                      else if sameSign (flo, fx) then (x, fx, hi, fhi)
                      else (lo, flo, x, fx)
                  in
                    if Real.== (fx, 0.0) orelse hi' - lo' <= tol then
                      {root = x, value = fx, iterations = iter, converged = true}
                    else if iter >= maxIter then
                      {root = x, value = fx, iterations = iter, converged = false}
                    else
                      let
                        val dfx = checkFinite ("RootFind.newton1d", df x)
                        val outOfRange =
                          Real.abs dfx <= minPos
                          orelse ((x - hi') * dfx - fx) * ((x - lo') * dfx - fx) >= 0.0
                        val slowNewton = Real.abs (2.0 * fx) > Real.abs (dxOld * dfx)
                        val (xNew, dxNew) =
                          if outOfRange orelse slowNewton then
                            let val m = 0.5 * (lo' + hi')
                            in (m, Real.abs (m - x)) end
                          else
                            let val step = fx / dfx
                            in (x - step, Real.abs step) end
                      in
                        if dxNew <= tol then
                          let val fxNew = checkFinite ("RootFind.newton1d", f xNew)
                          in {root = xNew, value = fxNew, iterations = iter + 1, converged = true} end
                        else
                          loop (iter + 1, lo', flo', hi', fhi', xNew, dxNew)
                      end
                  end
              in
                loop (0, lo0, flo0, hi0, fhi0, xStart, hi0 - lo0)
              end
          end
    end

  fun halley1d {f : real -> real, df : real -> real, d2f : real -> real, x0 : real,
                bracket : (real * real) option, absTol : real, relTol : real, maxIter : int} : root_result =
    let
      val xInit = checkFinite ("RootFind.halley1d", x0)
      val atol = checkFinite ("RootFind.halley1d", absTol)
      val rtol = checkFinite ("RootFind.halley1d", relTol)
      val () =
        if atol < 0.0 orelse rtol < 0.0 then
          MathError.raiseError (MathError.Domain, "RootFind.halley1d", "negative tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, "RootFind.halley1d", "negative maxIter")
        else ()
      fun halleyStep (fx, dfx, d2fx) =
        let
          val denom = 2.0 * dfx * dfx - fx * d2fx
        in
          if Real.abs denom > 0.1 * dfx * dfx andalso Real.abs denom > minPos then
            SOME ((2.0 * fx * dfx) / denom)
          else if Real.abs dfx > minPos then
            SOME (fx / dfx)
          else
            NONE
        end
    in
      case bracket of
        NONE =>
          let
            fun loop (iter, x) =
              let
                val fx = checkFinite ("RootFind.halley1d", f x)
                val tol = atol + rtol * Real.abs x
              in
                if Real.abs fx <= atol orelse Real.== (fx, 0.0) then
                  {root = x, value = fx, iterations = iter, converged = true}
                else if iter >= maxIter then
                  {root = x, value = fx, iterations = iter, converged = false}
                else
                  let
                    val dfx = checkFinite ("RootFind.halley1d", df x)
                    val d2fx = checkFinite ("RootFind.halley1d", d2f x)
                  in
                    case halleyStep (fx, dfx, d2fx) of
                      NONE => {root = x, value = fx, iterations = iter, converged = false}
                    | SOME dx =>
                        let val xNew = x - dx
                        in
                          if not (Real.isFinite xNew) then
                            {root = x, value = fx, iterations = iter, converged = false}
                          else if Real.abs dx <= tol then
                            let val fxNew = checkFinite ("RootFind.halley1d", f xNew)
                            in {root = xNew, value = fxNew, iterations = iter + 1, converged = true} end
                          else
                            loop (iter + 1, xNew)
                        end
                  end
              end
          in
            loop (0, xInit)
          end
      | SOME (a, b) =>
          let
            val a0 = checkFinite ("RootFind.halley1d", a)
            val b0 = checkFinite ("RootFind.halley1d", b)
            val (lo0, hi0) = if a0 <= b0 then (a0, b0) else (b0, a0)
            val flo0 = checkFinite ("RootFind.halley1d", f lo0)
            val fhi0 = checkFinite ("RootFind.halley1d", f hi0)
          in
            if Real.== (flo0, 0.0) then {root = lo0, value = 0.0, iterations = 0, converged = true}
            else if Real.== (fhi0, 0.0) then {root = hi0, value = 0.0, iterations = 0, converged = true}
            else if sameSign (flo0, fhi0) then
              MathError.raiseError (MathError.Domain, "RootFind.halley1d", "bracket endpoints do not change sign")
            else
              let
                val xStart = if xInit > lo0 andalso xInit < hi0 then xInit else 0.5 * (lo0 + hi0)
                fun loop (iter, lo, flo, hi, fhi, x) =
                  let
                    val fx = checkFinite ("RootFind.halley1d", f x)
                    val tol = atol + rtol * Real.max (Real.abs lo, Real.abs hi)
                    val (lo', flo', hi', fhi') =
                      if Real.== (fx, 0.0) then (x, 0.0, x, 0.0)
                      else if sameSign (flo, fx) then (x, fx, hi, fhi)
                      else (lo, flo, x, fx)
                  in
                    if Real.== (fx, 0.0) orelse hi' - lo' <= tol then
                      {root = x, value = fx, iterations = iter, converged = true}
                    else if iter >= maxIter then
                      {root = x, value = fx, iterations = iter, converged = false}
                    else
                      let
                        val dfx = checkFinite ("RootFind.halley1d", df x)
                        val d2fx = checkFinite ("RootFind.halley1d", d2f x)
                        val cand =
                          case halleyStep (fx, dfx, d2fx) of
                            SOME dx =>
                              let val xn = x - dx
                              in if Real.isFinite xn andalso xn > lo' andalso xn < hi' then SOME (xn, Real.abs dx) else NONE end
                          | NONE => NONE
                        val (xNew, dxNew) =
                          case cand of
                            SOME p => p
                          | NONE =>
                              let val m = 0.5 * (lo' + hi')
                              in (m, Real.abs (m - x)) end
                      in
                        if dxNew <= tol then
                          let val fxNew = checkFinite ("RootFind.halley1d", f xNew)
                          in {root = xNew, value = fxNew, iterations = iter + 1, converged = true} end
                        else
                          loop (iter + 1, lo', flo', hi', fhi', xNew)
                      end
                  end
              in
                loop (0, lo0, flo0, hi0, fhi0, xStart)
              end
          end
    end

  (* ---- MINPACK QR, Givens rank-1 update, and Powell dogleg kernels ---- *)

  (* Householder QR factorization of row-major n x n matrix A:
     Produces explicit orthogonal Q (n x n), upper triangular R (n x n),
     and column norms colNorms (n). *)
  fun qrFactorFull (n : int, aMat : RealArray.array) : {q : RealArray.array, r : RealArray.array, colNorms : RealArray.array} =
    let
      val r = RealArray.tabulate (n * n, fn idx => RealArray.sub (aMat, idx))
      val q = RealArray.tabulate (n * n, fn idx =>
        if (idx div n) = (idx mod n) then 1.0 else 0.0)
      val colNorms = RealArray.array (n, 0.0)
      fun computeColNorms j =
        if j >= n then ()
        else
          let
            fun maxAbs (i, best) =
              if i >= n then best
              else maxAbs (i + 1, Real.max (best, Real.abs (RealArray.sub (aMat, i * n + j))))
            val sm = maxAbs (0, 0.0)
            val nrm =
              if Real.== (sm, 0.0) then 0.0
              else
                let
                  val inv = 1.0 / sm
                  fun ss (i, acc) =
                    if i >= n then acc
                    else let val u = RealArray.sub (aMat, i * n + j) * inv in ss (i + 1, acc + u * u) end
                in sm * Math.sqrt (ss (0, 0.0)) end
          in
            RealArray.update (colNorms, j, nrm);
            computeColNorms (j + 1)
          end
      val () = computeColNorms 0

      val v = RealArray.array (n, 0.0)
      fun step k =
        if k >= n - 1 then ()
        else
          let
            (* Compute norm of r[k..n-1, k] *)
            fun maxCol (i, best) =
              if i >= n then best
              else maxCol (i + 1, Real.max (best, Real.abs (RealArray.sub (r, i * n + k))))
            val sMax = maxCol (k, 0.0)
          in
            if Real.== (sMax, 0.0) then
              step (k + 1)
            else
              let
                val inv = 1.0 / sMax
                fun sumSq (i, acc) =
                  if i >= n then acc
                  else
                    let val u = RealArray.sub (r, i * n + k) * inv
                    in
                      RealArray.update (v, i, u);
                      sumSq (i + 1, acc + u * u)
                    end
                val nrm0 = Math.sqrt (sumSq (k, 0.0))
                val vk0 = RealArray.sub (v, k)
                val alpha = if vk0 >= 0.0 then ~nrm0 else nrm0
                val v0New = vk0 - alpha
                val () = RealArray.update (v, k, v0New)
                (* beta = 2 / (v^T v) *)
                fun vNormSq (i, acc) =
                  if i >= n then acc
                  else let val vi = RealArray.sub (v, i) in vNormSq (i + 1, acc + vi * vi) end
                val vtv = vNormSq (k, 0.0)
                val beta = if Real.== (vtv, 0.0) then 0.0 else 2.0 / vtv
                (* Apply H = I - beta * v * v^T from left to R[k..n-1, k..n-1] *)
                fun applyR j =
                  if j >= n then ()
                  else
                    let
                      fun dot (i, acc) =
                        if i >= n then acc
                        else dot (i + 1, acc + RealArray.sub (v, i) * RealArray.sub (r, i * n + j))
                      val tau = beta * dot (k, 0.0)
                      fun upd i =
                        if i >= n then ()
                        else
                          (RealArray.update (r, i * n + j,
                             RealArray.sub (r, i * n + j) - tau * RealArray.sub (v, i));
                           upd (i + 1))
                    in
                      upd k;
                      applyR (j + 1)
                    end
                val () = applyR k
                (* Zero strict subdiagonal of col k explicitly *)
                fun zeroSub i =
                  if i >= n then ()
                  else (RealArray.update (r, i * n + k, 0.0); zeroSub (i + 1))
                val () = zeroSub (k + 1)
                (* Accumulate Q <- Q * H (apply H from right to columns k..n-1 of Q) *)
                fun applyQ i =
                  if i >= n then ()
                  else
                    let
                      fun dot (j, acc) =
                        if j >= n then acc
                        else dot (j + 1, acc + RealArray.sub (q, i * n + j) * RealArray.sub (v, j))
                      val tau = beta * dot (k, 0.0)
                      fun upd j =
                        if j >= n then ()
                        else
                          (RealArray.update (q, i * n + j,
                             RealArray.sub (q, i * n + j) - tau * RealArray.sub (v, j));
                           upd (j + 1))
                    in
                      upd k;
                      applyQ (i + 1)
                    end
                val () = applyQ 0
              in
                step (k + 1)
              end
          end
      val () = step 0
    in
      {q = q, r = r, colNorms = colNorms}
    end

  fun givens (a : real, b : real) : real * real =
    if Real.== (b, 0.0) then (1.0, 0.0)
    else if Real.abs b >= Real.abs a then
      let
        val tau = a / b
        val s = 1.0 / Math.sqrt (1.0 + tau * tau)
      in
        (s * tau, s)
      end
    else
      let
        val tau = b / a
        val c = 1.0 / Math.sqrt (1.0 + tau * tau)
      in
        (c, c * tau)
      end

  (* Rank-1 QR update: given Q, upper-triangular R, u (length n), v (length n),
     computes Q', R' such that Q' * R' = Q * (R + u * v^T), updating Q, R, and qtf in-place! *)
  fun qrRank1Update (n : int, q : RealArray.array, r : RealArray.array,
                     qtf : RealArray.array, uVec : RealArray.array, vVec : RealArray.array) : unit =
    let
      val u = RealArray.tabulate (n, fn i => RealArray.sub (uVec, i))
      fun applyLeftGivens (i : int, j : int, c : real, s : real, colStart : int) =
        let
          (* Rotate rows i and j of R from colStart..n-1 *)
          fun rotR col =
            if col >= n then ()
            else
              let
                val ri = RealArray.sub (r, i * n + col)
                val rj = RealArray.sub (r, j * n + col)
              in
                RealArray.update (r, i * n + col, c * ri + s * rj);
                RealArray.update (r, j * n + col, ~s * ri + c * rj);
                rotR (col + 1)
              end
          (* Rotate columns i and j of Q (since Q' = Q * G^T) *)
          fun rotQ row =
            if row >= n then ()
            else
              let
                val qi = RealArray.sub (q, row * n + i)
                val qj = RealArray.sub (q, row * n + j)
              in
                RealArray.update (q, row * n + i, c * qi + s * qj);
                RealArray.update (q, row * n + j, ~s * qi + c * qj);
                rotQ (row + 1)
              end
          (* Rotate entries i and j of qtf = Q^T * f *)
          val fi = RealArray.sub (qtf, i)
          val fj = RealArray.sub (qtf, j)
        in
          rotR colStart;
          rotQ 0;
          RealArray.update (qtf, i, c * fi + s * fj);
          RealArray.update (qtf, j, ~s * fi + c * fj)
        end

      (* Pass 1: sweep bottom-up k = n-1 down to 1 to zero u[k] into u[k-1], making R upper Hessenberg *)
      fun sweepUp k =
        if k <= 0 then ()
        else
          let
            val uk = RealArray.sub (u, k)
          in
            if Real.== (uk, 0.0) then sweepUp (k - 1)
            else
              let
                val ukm1 = RealArray.sub (u, k - 1)
                val (c, s) = givens (ukm1, uk)
              in
                RealArray.update (u, k - 1, c * ukm1 + s * uk);
                RealArray.update (u, k, 0.0);
                applyLeftGivens (k - 1, k, c, s, k - 1);
                sweepUp (k - 1)
              end
          end
      val () = sweepUp (n - 1)

      (* Add u[0] * v^T to row 0 of R *)
      val u0 = RealArray.sub (u, 0)
      fun addRow0 j =
        if j >= n then ()
        else
          (RealArray.update (r, j, RealArray.sub (r, j) + u0 * RealArray.sub (vVec, j));
           addRow0 (j + 1))
      val () = addRow0 0

      (* Pass 2: sweep top-down k = 0..n-2 to eliminate subdiagonal R[k+1, k] *)
      fun sweepDown k =
        if k >= n - 1 then ()
        else
          let
            val sub = RealArray.sub (r, (k + 1) * n + k)
          in
            if Real.== (sub, 0.0) then sweepDown (k + 1)
            else
              let
                val diag = RealArray.sub (r, k * n + k)
                val (c, s) = givens (diag, sub)
              in
                applyLeftGivens (k, k + 1, c, s, k);
                RealArray.update (r, (k + 1) * n + k, 0.0);
                sweepDown (k + 1)
              end
          end
      val () = sweepDown 0
    in
      ()
    end

  (* MINPACK dogleg step: minimizes ||R * p + qtf||_2 subject to ||diag * p||_2 <= delta. *)
  fun computeDogleg (n : int, r : RealArray.array, diag : RealArray.array,
                     qtf : RealArray.array, delta : real) : RealArray.array =
    let
      (* 1. Gauss-Newton step: solve R * pGn = -qtf *)
      val pGn = RealArray.array (n, 0.0)
      fun backSub i =
        if i < 0 then ()
        else
          let
            fun dot (j, acc) =
              if j >= n then acc
              else dot (j + 1, acc + RealArray.sub (r, i * n + j) * RealArray.sub (pGn, j))
            val rhs = ~(RealArray.sub (qtf, i)) - dot (i + 1, 0.0)
            val rii = RealArray.sub (r, i * n + i)
            val denom =
              if Real.abs rii > epsMach then rii
              else
                let
                  fun maxRow (j, best) =
                    if j >= n then best
                    else maxRow (j + 1, Real.max (best, Real.abs (RealArray.sub (r, i * n + j))))
                  val m = maxRow (i, 0.0)
                in
                  if Real.== (m, 0.0) then epsMach else epsMach * m
                end
          in
            RealArray.update (pGn, i, rhs / denom);
            backSub (i - 1)
          end
      val () = backSub (n - 1)

      val dpGn = RealArray.tabulate (n, fn i => RealArray.sub (diag, i) * RealArray.sub (pGn, i))
      val qNorm = norm2Arr (dpGn, 0, n)
    in
      if qNorm <= delta then pGn
      else
        let
          (* 2. Scaled gradient g_s = D^{-1} * R^T * qtf *)
          val gs = RealArray.array (n, 0.0)
          fun compGs j =
            if j >= n then ()
            else
              let
                fun dot (i, acc) =
                  if i > j then acc
                  else dot (i + 1, acc + RealArray.sub (r, i * n + j) * RealArray.sub (qtf, i))
              in
                RealArray.update (gs, j, dot (0, 0.0) / RealArray.sub (diag, j));
                compGs (j + 1)
              end
          val () = compGs 0
          val gNorm = norm2Arr (gs, 0, n)
        in
          if Real.== (gNorm, 0.0) then
            let val scale = delta / qNorm
            in RealArray.tabulate (n, fn i => scale * RealArray.sub (pGn, i)) end
          else
            let
              (* Unit scaled steepest descent direction: u = gs / gNorm *)
              (* Compute ||R * D^{-1} * u||_2 *)
              val uUnscaled = RealArray.tabulate (n, fn j =>
                (RealArray.sub (gs, j) / gNorm) / RealArray.sub (diag, j))
              val ru = RealArray.array (n, 0.0)
              fun compRu i =
                if i >= n then ()
                else
                  let
                    fun dot (j, acc) =
                      if j >= n then acc
                      else dot (j + 1, acc + RealArray.sub (r, i * n + j) * RealArray.sub (uUnscaled, j))
                  in
                    RealArray.update (ru, i, dot (i, 0.0));
                    compRu (i + 1)
                  end
              val () = compRu 0
              val ruNorm = norm2Arr (ru, 0, n)
              (* Cauchy step length in scaled space: sgnorm = gNorm / ruNorm^2 *)
              val sgNorm =
                if ruNorm > 0.0 then (gNorm / ruNorm) / ruNorm else delta
            in
              if sgNorm >= delta then
                RealArray.tabulate (n, fn j => ~(delta * RealArray.sub (uUnscaled, j)))
              else
                let
                  (* Interpolate between scaled Cauchy point p_sd and scaled GN point dpGn *)
                  (* Solve ||p_sd + tau * (dpGn - p_sd)||_2 = delta *)
                  val dpSd = RealArray.tabulate (n, fn j => ~(sgNorm * (RealArray.sub (gs, j) / gNorm)))
                  fun dotDiff (j, aa, bb) =
                    if j >= n then (aa, bb)
                    else
                      let
                        val a = RealArray.sub (dpSd, j)
                        val d = RealArray.sub (dpGn, j) - a
                      in
                        dotDiff (j + 1, aa + d * d, bb + a * d)
                      end
                  val (dd, ad) = dotDiff (0, 0.0, 0.0)
                  val cTerm = delta * delta - sgNorm * sgNorm
                  val tau =
                    if Real.== (dd, 0.0) then 0.0
                    else
                      let
                        val disc = Real.max (0.0, ad * ad + dd * cTerm)
                        val t = (Math.sqrt disc - ad) / dd
                      in
                        Real.max (0.0, Real.min (1.0, t))
                      end
                in
                  RealArray.tabulate (n, fn j =>
                    (RealArray.sub (dpSd, j) + tau * (RealArray.sub (dpGn, j) - RealArray.sub (dpSd, j)))
                    / RealArray.sub (diag, j))
                end
            end
        end
    end

  (* ---- MINPACK Powell Hybrid Dogleg (hybrd / hybrj) ---- *)

  fun powellHybrid {f : RealVector.vector -> RealVector.vector,
                    jac : (RealVector.vector -> RealVector.vector vector) option,
                    x0 : RealVector.vector, tol : real, maxEval : int} : sys_result =
    let
      val whereName = "RootFind.powellHybrid"
      val n = RealVector.length x0
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "initial vector x0 must be non-empty")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid tolerance")
        else if maxEval < 1 then
          MathError.raiseError (MathError.Domain, whereName, "maxEval must be positive")
        else checkFiniteVec (whereName, x0)

      val evals = ref 0
      val fx0 = evalSys (whereName, f, n, x0, evals)
      val fn0 = norm2Vec fx0
    in
      if fn0 <= tol then
        {x = x0, residual = fx0, residualNorm = fn0, iterations = 0, evaluations = !evals, converged = true}
      else
        let
          val xCur = ref x0
          val fxCur = ref fx0
          val fnCur = ref fn0
          val diag = RealArray.array (n, 1.0)
          val deltaRef = ref 0.0
          val iterRef = ref 0
          val convRef = ref false
          val doneRef = ref false
          val nslow1 = ref 0
          val nslow2 = ref 0
          val firstOuter = ref true

          fun scaledNorm (v : RealVector.vector) : real =
            let
              val arr = RealArray.tabulate (n, fn i => RealArray.sub (diag, i) * RealVector.sub (v, i))
            in norm2Arr (arr, 0, n) end

          fun scaledNormArr (a : RealArray.array) : real =
            let
              val arr = RealArray.tabulate (n, fn i => RealArray.sub (diag, i) * RealArray.sub (a, i))
            in norm2Arr (arr, 0, n) end

          fun outerLoop () =
            if !doneRef orelse !evals >= maxEval then ()
            else
              let
                val jMat = evalJacMat (whereName, jac, f, n, !xCur, !fxCur, false, evals)
                val {q, r, colNorms} = qrFactorFull (n, jMat)
                val () =
                  if !firstOuter then
                    let
                      fun initDiag j =
                        if j >= n then ()
                        else
                          let val cn = RealArray.sub (colNorms, j)
                          in
                            RealArray.update (diag, j, if cn > 0.0 then cn else 1.0);
                            initDiag (j + 1)
                          end
                      val () = initDiag 0
                      val xNorm = scaledNorm (!xCur)
                    in
                      deltaRef := (if xNorm > 0.0 then 100.0 * xNorm else 100.0);
                      firstOuter := false
                    end
                  else
                    let
                      fun updDiag j =
                        if j >= n then ()
                        else
                          (RealArray.update (diag, j, Real.max (RealArray.sub (diag, j), RealArray.sub (colNorms, j)));
                           updDiag (j + 1))
                    in
                      updDiag 0
                    end

                (* qtf = Q^T * fxCur *)
                val qtf = RealArray.tabulate (n, fn i =>
                  let
                    fun dot (k, acc) =
                      if k >= n then acc
                      else dot (k + 1, acc + RealArray.sub (q, k * n + i) * RealVector.sub (!fxCur, k))
                  in dot (0, 0.0) end)

                val ncfail = ref 0
                val ncsuc = ref 0
                val jeval = ref true

                fun innerLoop () =
                  if !doneRef orelse !evals >= maxEval then ()
                  else
                    let
                      val () = iterRef := !iterRef + 1
                      val p = computeDogleg (n, r, diag, qtf, !deltaRef)
                      val pNorm = scaledNormArr p
                      val () =
                        if !iterRef = 1 then
                          deltaRef := Real.min (!deltaRef, pNorm)
                        else ()
                      val xNew = RealVector.tabulate (n, fn i =>
                        RealVector.sub (!xCur, i) + RealArray.sub (p, i))
                      val fxNew = evalSys (whereName, f, n, xNew, evals)
                      val fnNew = norm2Vec fxNew
                      val fnOld = !fnCur

                      (* Actual reduction *)
                      val actred =
                        if fnNew < fnOld then
                          let val r0 = fnNew / fnOld in 1.0 - r0 * r0 end
                        else ~1.0

                      (* Linear model prediction wa1 = qtf + R * p *)
                      val wa1 = RealArray.tabulate (n, fn i =>
                        let
                          fun dot (j, acc) =
                            if j >= n then acc
                            else dot (j + 1, acc + RealArray.sub (r, i * n + j) * RealArray.sub (p, j))
                        in RealArray.sub (qtf, i) + dot (i, 0.0) end)
                      val temp = norm2Arr (wa1, 0, n)
                      val prered =
                        if temp < fnOld then
                          let val r0 = temp / fnOld in 1.0 - r0 * r0 end
                        else 0.0

                      val ratio = if prered > 0.0 then actred / prered else 0.0

                      (* Update trust-region radius *)
                      val () =
                        if ratio < 0.1 then
                          (ncsuc := 0;
                           ncfail := !ncfail + 1;
                           deltaRef := 0.5 * !deltaRef)
                        else
                          (ncfail := 0;
                           ncsuc := !ncsuc + 1;
                           if ratio >= 0.5 orelse !ncsuc > 1 then
                             deltaRef := Real.max (!deltaRef, 2.0 * pNorm)
                           else ();
                           if Real.abs (ratio - 1.0) <= 0.1 then
                             deltaRef := 2.0 * pNorm
                           else ())

                      (* Compute Q^T * fxNew for Broyden update *)
                      val qtFxNew = RealArray.tabulate (n, fn i =>
                        let
                          fun dot (k, acc) =
                            if k >= n then acc
                            else dot (k + 1, acc + RealArray.sub (q, k * n + i) * RealVector.sub (fxNew, k))
                        in dot (0, 0.0) end)

                      (* Accept step if ratio >= 1e-4 *)
                      val accepted = ratio >= 1.0e~4
                      val () =
                        if accepted then
                          (xCur := xNew;
                           fxCur := fxNew;
                           fnCur := fnNew;
                           let
                             fun copyQtf i =
                               if i >= n then ()
                               else (RealArray.update (qtf, i, RealArray.sub (qtFxNew, i)); copyQtf (i + 1))
                           in copyQtf 0 end)
                        else ()

                      (* Progress monitoring *)
                      val () =
                        if actred < 0.001 then nslow1 := !nslow1 + 1 else nslow1 := 0
                      val () =
                        if !jeval then
                          (if actred < 0.01 then nslow2 := !nslow2 + 1 else nslow2 := 0)
                        else ()
                      val xNorm = scaledNorm (!xCur)
                    in
                      if !fnCur <= tol then
                        (convRef := true; doneRef := true)
                      else if !deltaRef <= epsMach * Real.max (1.0, xNorm) andalso !fnCur <= Real.max (tol, 1.0e~7) then
                        (convRef := (!fnCur <= Real.max (tol, 1.0e~7)); doneRef := true)
                      else if !nslow1 >= 15 orelse !nslow2 >= 8 then
                        doneRef := true
                      else if !ncfail >= 2 then
                        () (* Break to outer loop to recompute Jacobian *)
                      else
                        let
                          (* Rank-1 Broyden QR update: R <- R + u * v^T where
                             u = (Q^T * fxNew - (qtf_old + R * p)) / pNorm = (qtFxNew - wa1) / pNorm
                             v = (D^2 * p) / pNorm *)
                          val () =
                            if pNorm > minPos then
                              let
                                val uArr = RealArray.tabulate (n, fn i =>
                                  (RealArray.sub (qtFxNew, i) - RealArray.sub (wa1, i)) / pNorm)
                                val vArr = RealArray.tabulate (n, fn i =>
                                  let val di = RealArray.sub (diag, i)
                                  in (di * di * RealArray.sub (p, i)) / pNorm end)
                              in
                                qrRank1Update (n, q, r, qtf, uArr, vArr)
                              end
                            else ()
                          val () = jeval := false
                        in
                          innerLoop ()
                        end
                    end
              in
                innerLoop ();
                outerLoop ()
              end
          val () = outerLoop ()
        in
          {x = !xCur,
           residual = !fxCur,
           residualNorm = !fnCur,
           iterations = !iterRef,
           evaluations = !evals,
           converged = !convRef}
        end
    end

  (* ---- Damped Newton with Armijo backtracking line search ---- *)

  fun dampedNewton {f : RealVector.vector -> RealVector.vector,
                    jac : (RealVector.vector -> RealVector.vector vector) option,
                    x0 : RealVector.vector, tol : real, maxIter : int} : sys_result =
    let
      val whereName = "RootFind.dampedNewton"
      val n = RealVector.length x0
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "initial vector x0 must be non-empty")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else checkFiniteVec (whereName, x0)

      val evals = ref 0
      val fx0 = evalSys (whereName, f, n, x0, evals)
      val fn0 = norm2Vec fx0

      fun solveRegularized (jMat : RealArray.array, rhs : RealArray.array) : RealArray.array option =
        case luSolve (n, jMat, rhs) of
          SOME s => SOME s
        | NONE =>
            (* Damped normal-equation / diagonal regularization fallback *)
            let
              fun tryLambda (k, lam) =
                if k >= 6 then NONE
                else
                  let
                    val reg = RealArray.tabulate (n * n, fn idx =>
                      let
                        val i = idx div n
                        val j = idx mod n
                        val v = RealArray.sub (jMat, idx)
                      in if i = j then v + lam else v end)
                  in
                    case luSolve (n, reg, rhs) of
                      SOME s => SOME s
                    | NONE => tryLambda (k + 1, lam * 100.0)
                  end
            in
              tryLambda (0, 1.0e~6)
            end

      fun loop (iter, x, fx, fnrm) =
        if fnrm <= tol then
          {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = true}
        else if iter >= maxIter then
          {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = false}
        else
          let
            val jMat = evalJacMat (whereName, jac, f, n, x, fx, true, evals)
            val rhs = RealArray.tabulate (n, fn i => ~(RealVector.sub (fx, i)))
          in
            case solveRegularized (jMat, rhs) of
              NONE =>
                {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = false}
            | SOME step =>
                let
                  val phi0 = 0.5 * fnrm * fnrm
                  (* Armijo backtracking on phi(alpha) = 0.5 * ||f(x + alpha*step)||^2 *)
                  fun backtrack (k, alpha) =
                    let
                      val xTry = RealVector.tabulate (n, fn i =>
                        RealVector.sub (x, i) + alpha * RealArray.sub (step, i))
                      val fxTry = evalSys (whereName, f, n, xTry, evals)
                      val fnTry = norm2Vec fxTry
                      val phiTry = 0.5 * fnTry * fnTry
                    in
                      if phiTry <= (1.0 - 2.0e~4 * alpha) * phi0 orelse k >= 24 then
                        (xTry, fxTry, fnTry, fnTry < fnrm)
                      else
                        backtrack (k + 1, 0.5 * alpha)
                    end
                  val (xNew, fxNew, fnNew, improved) = backtrack (0, 1.0)
                in
                  if not improved andalso fnNew > fnrm then
                    {x = x, residual = fx, residualNorm = fnrm, iterations = iter + 1, evaluations = !evals, converged = false}
                  else
                    loop (iter + 1, xNew, fxNew, fnNew)
                end
          end
    in
      loop (0, x0, fx0, fn0)
    end

  (* ---- Good and Bad Broyden Quasi-Newton ---- *)

  fun broyden {f : RealVector.vector -> RealVector.vector, x0 : RealVector.vector,
               kind : broyden_kind, tol : real, maxIter : int} : sys_result =
    let
      val whereName = "RootFind.broyden"
      val n = RealVector.length x0
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "initial vector x0 must be non-empty")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else checkFiniteVec (whereName, x0)

      val evals = ref 0
      val fx0 = evalSys (whereName, f, n, x0, evals)
      val fn0 = norm2Vec fx0

      fun initInvJac (x, fx) =
        let
          val jMat = evalJacMat (whereName, NONE, f, n, x, fx, false, evals)
        in
          case invertMatrix (n, jMat) of
            SOME h => h
          | NONE => RealArray.tabulate (n * n, fn idx => if (idx div n) = (idx mod n) then 1.0 else 0.0)
        end

      fun matVec (mat : RealArray.array, v : RealVector.vector) : RealArray.array =
        RealArray.tabulate (n, fn i =>
          let
            fun dot (j, acc) =
              if j >= n then acc
              else dot (j + 1, acc + RealArray.sub (mat, i * n + j) * RealVector.sub (v, j))
          in dot (0, 0.0) end)

      fun matVecArr (mat : RealArray.array, v : RealArray.array) : RealArray.array =
        RealArray.tabulate (n, fn i =>
          let
            fun dot (j, acc) =
              if j >= n then acc
              else dot (j + 1, acc + RealArray.sub (mat, i * n + j) * RealArray.sub (v, j))
          in dot (0, 0.0) end)
    in
      if fn0 <= tol then
        {x = x0, residual = fx0, residualNorm = fn0, iterations = 0, evaluations = !evals, converged = true}
      else
        let
          val hRef = ref (initInvJac (x0, fx0))
          fun loop (iter, x, fx, fnrm, restarts) =
            if fnrm <= tol then
              {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = true}
            else if iter >= maxIter then
              {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = false}
            else
              let
                val h = !hRef
                val hf = matVec (h, fx)
                val step = RealArray.tabulate (n, fn i => ~(RealArray.sub (hf, i)))
                (* Simple backtracking line search accepting mild non-monotone progress *)
                fun ls (k, alpha) =
                  let
                    val xTry = RealVector.tabulate (n, fn i =>
                      RealVector.sub (x, i) + alpha * RealArray.sub (step, i))
                    val fxTry = evalSys (whereName, f, n, xTry, evals)
                    val fnTry = norm2Vec fxTry
                  in
                    if fnTry <= 0.9999 * fnrm orelse (k = 0 andalso fnTry <= 1.25 * fnrm) orelse k >= 16 then
                      (xTry, fxTry, fnTry, alpha)
                    else
                      ls (k + 1, 0.5 * alpha)
                  end
                val (xNew, fxNew, fnNew, alpha) = ls (0, 1.0)
                val sArr = RealArray.tabulate (n, fn i => alpha * RealArray.sub (step, i))
                val yArr = RealArray.tabulate (n, fn i =>
                  RealVector.sub (fxNew, i) - RealVector.sub (fx, i))
                val hy = matVecArr (h, yArr)
                val diff = RealArray.tabulate (n, fn i =>
                  RealArray.sub (sArr, i) - RealArray.sub (hy, i))
              in
                if (fnNew > 1.5 * fnrm orelse (alpha < 1.0e~2 andalso fnNew >= 0.9999 * fnrm))
                   andalso restarts < 12 then
                  (hRef := initInvJac (x, fx);
                   loop (iter + 1, x, fx, fnrm, restarts + 1))
                else
                  let
                    val updated =
                      case kind of
                        GoodBroyden =>
                          let
                            (* denom = s^T * H * y = s^T * hy *)
                            fun dotSHy (i, acc) =
                              if i >= n then acc
                              else dotSHy (i + 1, acc + RealArray.sub (sArr, i) * RealArray.sub (hy, i))
                            val denom = dotSHy (0, 0.0)
                          in
                            if Real.abs denom <= 1.0e~24 * (1.0 + norm2Arr (sArr, 0, n) * norm2Arr (hy, 0, n)) then
                              false
                            else
                              let
                                (* rowVec = s^T * H *)
                                val sH = RealArray.tabulate (n, fn j =>
                                  let
                                    fun dot (i, acc) =
                                      if i >= n then acc
                                      else dot (i + 1, acc + RealArray.sub (sArr, i) * RealArray.sub (h, i * n + j))
                                  in dot (0, 0.0) end)
                                val invD = 1.0 / denom
                                fun updRow i =
                                  if i >= n then ()
                                  else
                                    let
                                      val di = RealArray.sub (diff, i) * invD
                                      fun updCol j =
                                        if j >= n then ()
                                        else
                                          (RealArray.update (h, i * n + j,
                                             RealArray.sub (h, i * n + j) + di * RealArray.sub (sH, j));
                                           updCol (j + 1))
                                    in
                                      updCol 0;
                                      updRow (i + 1)
                                    end
                              in
                                updRow 0;
                                true
                              end
                          end
                      | BadBroyden =>
                          let
                            fun dotYY (i, acc) =
                              if i >= n then acc
                              else let val yi = RealArray.sub (yArr, i) in dotYY (i + 1, acc + yi * yi) end
                            val denom = dotYY (0, 0.0)
                          in
                            if denom <= 1.0e~28 then false
                            else
                              let
                                val invD = 1.0 / denom
                                fun updRow i =
                                  if i >= n then ()
                                  else
                                    let
                                      val di = RealArray.sub (diff, i) * invD
                                      fun updCol j =
                                        if j >= n then ()
                                        else
                                          (RealArray.update (h, i * n + j,
                                             RealArray.sub (h, i * n + j) + di * RealArray.sub (yArr, j));
                                           updCol (j + 1))
                                    in
                                      updCol 0;
                                      updRow (i + 1)
                                    end
                              in
                                updRow 0;
                                true
                              end
                          end
                    val () =
                      if not updated andalso restarts < 8 then
                        hRef := initInvJac (xNew, fxNew)
                      else ()
                  in
                    loop (iter + 1, xNew, fxNew, fnNew, if updated then restarts else restarts + 1)
                  end
              end
        in
          loop (0, x0, fx0, fn0, 0)
        end
    end

  (* ---- Type-I and Type-II Anderson Acceleration ---- *)

  (* Solves min_gamma ||A * gamma - b||_2 for A (n x k, column-major list of columns) via regularized normal/Householder QR. *)
  fun solveTallLS (n : int, k : int, cols : RealVector.vector array, b : RealVector.vector) : RealArray.array =
    let
      (* Householder QR on n x k matrix (k <= m, typically small) *)
      val rMat = RealArray.tabulate (n * k, fn idx =>
        let val i = idx div k; val j = idx mod k
        in RealVector.sub (Array.sub (cols, j), i) end)
      val rhs = RealArray.tabulate (n, fn i => RealVector.sub (b, i))
      val v = RealArray.array (n, 0.0)
      val steps = Int.min (n, k)
      fun qrStep col =
        if col >= steps then ()
        else
          let
            fun maxAbs (i, best) =
              if i >= n then best
              else maxAbs (i + 1, Real.max (best, Real.abs (RealArray.sub (rMat, i * k + col))))
            val sMax = maxAbs (col, 0.0)
          in
            if Real.== (sMax, 0.0) then qrStep (col + 1)
            else
              let
                val inv = 1.0 / sMax
                fun ss (i, acc) =
                  if i >= n then acc
                  else
                    let val u = RealArray.sub (rMat, i * k + col) * inv
                    in RealArray.update (v, i, u); ss (i + 1, acc + u * u) end
                val nrm0 = Math.sqrt (ss (col, 0.0))
                val v0 = RealArray.sub (v, col)
                val alpha = if v0 >= 0.0 then ~nrm0 else nrm0
                val () = RealArray.update (v, col, v0 - alpha)
                fun vNormSq (i, acc) =
                  if i >= n then acc
                  else let val vi = RealArray.sub (v, i) in vNormSq (i + 1, acc + vi * vi) end
                val vtv = vNormSq (col, 0.0)
                val beta = if Real.== (vtv, 0.0) then 0.0 else 2.0 / vtv
                fun applyCols j =
                  if j >= k then ()
                  else
                    let
                      fun dot (i, acc) =
                        if i >= n then acc
                        else dot (i + 1, acc + RealArray.sub (v, i) * RealArray.sub (rMat, i * k + j))
                      val tau = beta * dot (col, 0.0)
                      fun upd i =
                        if i >= n then ()
                        else
                          (RealArray.update (rMat, i * k + j,
                             RealArray.sub (rMat, i * k + j) - tau * RealArray.sub (v, i));
                           upd (i + 1))
                    in
                      upd col;
                      applyCols (j + 1)
                    end
                val () = applyCols col
                fun dotRhs (i, acc) =
                  if i >= n then acc
                  else dotRhs (i + 1, acc + RealArray.sub (v, i) * RealArray.sub (rhs, i))
                val tauB = beta * dotRhs (col, 0.0)
                fun updRhs i =
                  if i >= n then ()
                  else
                    (RealArray.update (rhs, i, RealArray.sub (rhs, i) - tauB * RealArray.sub (v, i));
                     updRhs (i + 1))
                val () = updRhs col
              in
                qrStep (col + 1)
              end
          end
      val () = qrStep 0
      (* Back-substitution with rank-deficiency tolerance *)
      fun maxDiag (i, best) =
        if i >= steps then best
        else maxDiag (i + 1, Real.max (best, Real.abs (RealArray.sub (rMat, i * k + i))))
      val dMax = maxDiag (0, 0.0)
      val cutoff = 1.0e~12 * Real.max (1.0, dMax)
      val gamma = RealArray.array (k, 0.0)
      fun backSub i =
        if i < 0 then ()
        else
          let
            val rii = RealArray.sub (rMat, i * k + i)
          in
            if Real.abs rii <= cutoff then
              (RealArray.update (gamma, i, 0.0); backSub (i - 1))
            else
              let
                fun dot (j, acc) =
                  if j >= k then acc
                  else dot (j + 1, acc + RealArray.sub (rMat, i * k + j) * RealArray.sub (gamma, j))
                val s = RealArray.sub (rhs, i) - dot (i + 1, 0.0)
              in
                RealArray.update (gamma, i, s / rii);
                backSub (i - 1)
              end
          end
      val () = backSub (steps - 1)
    in
      gamma
    end

  fun anderson {g : RealVector.vector -> RealVector.vector, x0 : RealVector.vector,
                kind : anderson_kind, m : int, beta : real, tol : real, maxIter : int} : sys_result =
    let
      val whereName = "RootFind.anderson"
      val n = RealVector.length x0
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, whereName, "initial vector x0 must be non-empty")
        else if m < 1 then
          MathError.raiseError (MathError.Domain, whereName, "history depth m must be at least 1")
        else if not (Real.isFinite beta) orelse beta <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "mixing parameter beta must be positive")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "invalid tolerance")
        else if maxIter < 0 then
          MathError.raiseError (MathError.Domain, whereName, "negative maxIter")
        else checkFiniteVec (whereName, x0)

      val evals = ref 0
      fun evalRes x =
        let
          val gx = evalSys (whereName, g, n, x, evals)
        in
          RealVector.tabulate (n, fn i => RealVector.sub (gx, i) - RealVector.sub (x, i))
        end

      val f0 = evalRes x0
      val fn0 = norm2Vec f0
      val zeroVec = RealVector.tabulate (n, fn _ => 0.0)
      val dXHist = Array.array (m, zeroVec)
      val dFHist = Array.array (m, zeroVec)

      fun solveTypeI (k : int, fCur : RealVector.vector) : RealArray.array =
        let
          (* Solve (dX^T * dF + reg*I) * gamma = dX^T * fCur *)
          val aMat = RealArray.array (k * k, 0.0)
          val rhs = RealArray.array (k, 0.0)
          fun fillI i =
            if i >= k then ()
            else
              let
                val xi = Array.sub (dXHist, i)
                val () = RealArray.update (rhs, i, DotAcc.dot2 (xi, fCur))
                fun fillJ j =
                  if j >= k then ()
                  else
                    let val v = DotAcc.dot2 (xi, Array.sub (dFHist, j))
                    in
                      RealArray.update (aMat, i * k + j, v);
                      fillJ (j + 1)
                    end
              in
                fillJ 0;
                fillI (i + 1)
              end
          val () = fillI 0
          (* Tiny Tikhonov regularization for stability *)
          val maxDiag =
            let
              fun md (i, b) =
                if i >= k then b
                else md (i + 1, Real.max (b, Real.abs (RealArray.sub (aMat, i * k + i))))
            in md (0, 0.0) end
          val reg = 1.0e~12 * Real.max (1.0, maxDiag)
          fun addReg i =
            if i >= k then ()
            else
              (RealArray.update (aMat, i * k + i, RealArray.sub (aMat, i * k + i) + reg);
               addReg (i + 1))
          val () = addReg 0
        in
          case luSolve (k, aMat, rhs) of
            SOME gVec => gVec
          | NONE => solveTallLS (n, k, dFHist, fCur)
        end

      fun loop (iter, x, fx, fnrm, histLen) =
        if fnrm <= tol then
          {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = true}
        else if iter >= maxIter then
          {x = x, residual = fx, residualNorm = fnrm, iterations = iter, evaluations = !evals, converged = false}
        else
          let
            val xNew =
              if histLen = 0 then
                RealVector.tabulate (n, fn i => RealVector.sub (x, i) + beta * RealVector.sub (fx, i))
              else
                let
                  val gamma =
                    case kind of
                      TypeII => solveTallLS (n, histLen, dFHist, fx)
                    | TypeI => solveTypeI (histLen, fx)
                  val cand = RealVector.tabulate (n, fn i =>
                    let
                      val base = RealVector.sub (x, i) + beta * RealVector.sub (fx, i)
                      fun accum (j, acc) =
                        if j >= histLen then acc
                        else
                          let
                            val gj = RealArray.sub (gamma, j)
                            val dxji = RealVector.sub (Array.sub (dXHist, j), i)
                            val dfji = RealVector.sub (Array.sub (dFHist, j), i)
                          in
                            accum (j + 1, acc + gj * (dxji + beta * dfji))
                          end
                    in
                      base - accum (0, 0.0)
                    end)
                in
                  if RealVector.all Real.isFinite cand then cand
                  else RealVector.tabulate (n, fn i => RealVector.sub (x, i) + beta * RealVector.sub (fx, i))
                end
            val fNew = evalRes xNew
            val fnNew = norm2Vec fNew
            val dx = RealVector.tabulate (n, fn i => RealVector.sub (xNew, i) - RealVector.sub (x, i))
            val df = RealVector.tabulate (n, fn i => RealVector.sub (fNew, i) - RealVector.sub (fx, i))
            (* Shift history queue if full *)
            val nextLen =
              if histLen < m then
                (Array.update (dXHist, histLen, dx);
                 Array.update (dFHist, histLen, df);
                 histLen + 1)
              else
                let
                  fun shift j =
                    if j >= m - 1 then ()
                    else
                      (Array.update (dXHist, j, Array.sub (dXHist, j + 1));
                       Array.update (dFHist, j, Array.sub (dFHist, j + 1));
                       shift (j + 1))
                in
                  shift 0;
                  Array.update (dXHist, m - 1, dx);
                  Array.update (dFHist, m - 1, df);
                  m
                end
          in
            loop (iter + 1, xNew, fNew, fnNew, nextLen)
          end
    in
      loop (0, x0, f0, fn0, 0)
    end
end
