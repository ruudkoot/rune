(* Private internal utilities shared across `lib/math/pde`: validation,
   resource-limit checks, unboxed RealVector/RealArray helpers, Thomas
   tridiagonal solver, banded and dense Gaussian elimination with partial
   pivoting, 1D linear interpolation, and cross-library error translation. *)
structure PdeInternal =
struct
  val pi : real = 3.14159265358979323846
  val eps : real = 2.2204460492503131e~16
  val sqrtEps : real = 1.4901161193847656e~8

  (* ---- Limits & Validation ---- *)

  fun resolveLimits (limOpt : PdeLimits.t option) : PdeLimits.t =
    let
      val lim = case limOpt of SOME l => l | NONE => PdeLimits.default
      val () = PdeLimits.validate lim
    in
      lim
    end

  fun toDiffEqLimits (lim : PdeLimits.t) : DiffEqLimits.t =
    {
      maxStateDim = Int.max (1, Int.min (10000000, #maxGridNodes lim * Int.max (1, #maxComponents lim))),
      maxSteps = #maxTimeSteps lim,
      maxMeshNodes = #maxGridNodes lim,
      maxNewtonIter = 50,
      maxQuadNodes = #maxGridNodes lim,
      maxBytes = #maxBytes lim
    }

  fun checkFiniteReal (ctx : string, x : real) : unit =
    if Real.isFinite x then ()
    else PdeError.fail (PdeError.NonFiniteInput, ctx ^ ": non-finite real value")

  fun checkFiniteVec (ctx : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else PdeError.fail (PdeError.NonFiniteInput, ctx ^ ": non-finite vector entry at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkFiniteArr (ctx : string, a : RealArray.array) : unit =
    let
      val n = RealArray.length a
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealArray.sub (a, i)) then loop (i + 1)
        else PdeError.fail (PdeError.NonFiniteInput, ctx ^ ": non-finite array entry at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkGridNodes (lim : PdeLimits.t, ctx : string, n : int) : unit =
    if n <= 0 then
      PdeError.fail (PdeError.InvalidDomain, ctx ^ ": grid node count must be positive")
    else if n > #maxGridNodes lim then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": grid node count " ^ Int.toString n ^ " exceeds maxGridNodes=" ^ Int.toString (#maxGridNodes lim))
    else ()

  fun checkElements (lim : PdeLimits.t, ctx : string, n : int) : unit =
    if n < 0 then
      PdeError.fail (PdeError.InvalidDomain, ctx ^ ": element count must be non-negative")
    else if n > #maxElements lim then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": element count " ^ Int.toString n ^ " exceeds maxElements=" ^ Int.toString (#maxElements lim))
    else ()

  fun checkComponents (lim : PdeLimits.t, ctx : string, n : int) : unit =
    if n <= 0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": component count must be positive")
    else if n > #maxComponents lim then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": component count " ^ Int.toString n ^ " exceeds maxComponents=" ^ Int.toString (#maxComponents lim))
    else ()

  fun checkTimeSteps (lim : PdeLimits.t, ctx : string, n : int) : unit =
    if n <= 0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": step count must be positive")
    else if n > #maxTimeSteps lim then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": step count " ^ Int.toString n ^ " exceeds maxTimeSteps=" ^ Int.toString (#maxTimeSteps lim))
    else ()

  fun checkLevels (lim : PdeLimits.t, ctx : string, n : int) : unit =
    if n <= 0 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": refinement levels must be positive")
    else if n > #maxRefinementLevels lim then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": refinement levels " ^ Int.toString n ^ " exceeds maxRefinementLevels=" ^ Int.toString (#maxRefinementLevels lim))
    else ()

  fun checkBytes (lim : PdeLimits.t, ctx : string, bytes : IntInf.int) : unit =
    if IntInf.> (bytes, #maxBytes lim) then
      PdeError.fail (PdeError.LimitExceeded,
        ctx ^ ": requested " ^ IntInf.toString bytes ^ " bytes exceeds maxBytes=" ^ IntInf.toString (#maxBytes lim))
    else ()

  fun checkVecLen (ctx : string, expected : int, v : RealVector.vector) : unit =
    let
      val got = RealVector.length v
    in
      if got = expected then checkFiniteVec (ctx, v)
      else PdeError.fail (PdeError.InvalidConfig,
        ctx ^ ": expected vector length " ^ Int.toString expected ^ ", got " ^ Int.toString got)
    end

  fun checkStrictGrid (ctx : string, xs : RealVector.vector, minLen : int) : unit =
    let
      val n = RealVector.length xs
      val () =
        if n < minLen then
          PdeError.fail (PdeError.InvalidDomain,
            ctx ^ ": grid requires at least " ^ Int.toString minLen ^ " points")
        else ()
      val () = checkFiniteVec (ctx, xs)
      fun loop i =
        if i >= n - 1 then ()
        else if RealVector.sub (xs, i + 1) <= RealVector.sub (xs, i) then
          PdeError.fail (PdeError.InvalidDomain,
            ctx ^ ": grid coordinates must be strictly increasing at index " ^ Int.toString i)
        else loop (i + 1)
    in
      loop 0
    end

  fun checkSpan (ctx : string, lo : real, hi : real) : unit =
    let
      val () = checkFiniteReal (ctx, lo)
      val () = checkFiniteReal (ctx, hi)
    in
      if hi <= lo then
        PdeError.fail (PdeError.InvalidDomain, ctx ^ ": upper bound must exceed lower bound")
      else ()
    end

  (* ---- Cross-library error translation ---- *)

  fun wrapDiffEq (ctx : string, f : unit -> 'a) : 'a =
    f ()
    handle DiffEqError.Error {code, message} =>
      let
        val pcode =
          case code of
            DiffEqError.InvalidConfig => PdeError.InvalidConfig
          | DiffEqError.InvalidInput => PdeError.InvalidDomain
          | DiffEqError.DimensionMismatch => PdeError.InvalidConfig
          | DiffEqError.SingularJacobian => PdeError.SingularSystem
          | DiffEqError.InconsistentInitial => PdeError.InvalidBoundary
          | DiffEqError.StepUnderflow => PdeError.ConvergenceFailure
          | DiffEqError.ConvergenceFailure => PdeError.ConvergenceFailure
          | DiffEqError.LimitExceeded => PdeError.LimitExceeded
          | DiffEqError.NonFiniteInput => PdeError.NonFiniteInput
      in
        PdeError.fail (pcode, ctx ^ ": " ^ message)
      end

  fun wrapSparse (ctx : string, f : unit -> 'a) : 'a =
    f ()
    handle SparseError.Error {code, message, ...} =>
      let
        val pcode =
          case code of
            SparseError.SingularMatrix => PdeError.SingularSystem
          | SparseError.NotPositiveDefinite => PdeError.SingularSystem
          | SparseError.NonFiniteInput => PdeError.NonFiniteInput
          | SparseError.LimitExceeded => PdeError.LimitExceeded
          | SparseError.FillLimitExceeded => PdeError.LimitExceeded
          | SparseError.Breakdown => PdeError.ConvergenceFailure
          | SparseError.ConvergenceFailure => PdeError.ConvergenceFailure
          | _ => PdeError.InvalidConfig
      in
        PdeError.fail (pcode, ctx ^ ": " ^ message)
      end

  fun wrapFft (ctx : string, f : unit -> 'a) : 'a =
    f ()
    handle FftError.FftError {code, message, ...} =>
      let
        val pcode =
          case code of
            FftError.LimitExceeded => PdeError.LimitExceeded
          | FftError.InvalidLength => PdeError.InvalidDomain
          | FftError.InvalidShape => PdeError.InvalidDomain
          | FftError.ShapeMismatch => PdeError.InvalidDomain
          | _ => PdeError.InvalidConfig
      in
        PdeError.fail (pcode, ctx ^ ": " ^ message)
      end

  (* ---- Unboxed vector & math helpers ---- *)

  fun vecZero (n : int) : RealVector.vector =
    RealVector.tabulate (n, fn _ => 0.0)

  fun vecNormInf (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, m) =
        if i >= n then m
        else
          let val a = Real.abs (RealVector.sub (v, i))
          in loop (i + 1, if a > m then a else m) end
    in
      loop (0, 0.0)
    end

  fun vecNorm2 (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, s) =
        if i >= n then Math.sqrt s
        else
          let val x = RealVector.sub (v, i)
          in loop (i + 1, s + x * x) end
    in
      loop (0, 0.0)
    end

  fun arrNorm2 (a : RealArray.array) : real =
    let
      val n = RealArray.length a
      fun loop (i, s) =
        if i >= n then Math.sqrt s
        else
          let val x = RealArray.sub (a, i)
          in loop (i + 1, s + x * x) end
    in
      loop (0, 0.0)
    end

  (* ---- 1D linear interpolation on strictly increasing grid ---- *)

  fun findInterval (xs : RealVector.vector, x : real) : int =
    let
      val n = RealVector.length xs
    in
      if x <= RealVector.sub (xs, 0) then 0
      else if x >= RealVector.sub (xs, n - 1) then n - 2
      else
        let
          fun bsearch (lo, hi) =
            if hi - lo <= 1 then lo
            else
              let val mid = (lo + hi) div 2
              in
                if RealVector.sub (xs, mid) <= x then bsearch (mid, hi)
                else bsearch (lo, mid)
              end
        in
          bsearch (0, n - 1)
        end
    end

  fun interp1dVec (xs : RealVector.vector, us : RealVector.vector vector) (x : real) : RealVector.vector =
    let
      val () = checkFiniteReal ("interp1dVec", x)
      val i = findInterval (xs, x)
      val x0 = RealVector.sub (xs, i)
      val x1 = RealVector.sub (xs, i + 1)
      val t = if x1 > x0 then (x - x0) / (x1 - x0) else 0.0
      val u0 = Vector.sub (us, i)
      val u1 = Vector.sub (us, i + 1)
      val m = RealVector.length u0
    in
      RealVector.tabulate (m, fn c =>
        (1.0 - t) * RealVector.sub (u0, c) + t * RealVector.sub (u1, c))
    end

  fun interp1dReal (xs : RealVector.vector, ys : RealVector.vector) (x : real) : real =
    let
      val () = checkFiniteReal ("interp1dReal", x)
      val i = findInterval (xs, x)
      val x0 = RealVector.sub (xs, i)
      val x1 = RealVector.sub (xs, i + 1)
      val t = if x1 > x0 then (x - x0) / (x1 - x0) else 0.0
    in
      (1.0 - t) * RealVector.sub (ys, i) + t * RealVector.sub (ys, i + 1)
    end

  (* ---- O(n) Thomas tridiagonal solver: a[i]*x[i-1] + b[i]*x[i] + c[i]*x[i+1] = d[i] ---- *)

  fun solveTridiag (ctx : string, a : RealArray.array, b : RealArray.array,
                    c : RealArray.array, d : RealArray.array) : RealArray.array =
    let
      val n = RealArray.length b
      val cp = RealArray.array (n, 0.0)
      val dp = RealArray.array (n, 0.0)
      val x = RealArray.array (n, 0.0)
      val b0 = RealArray.sub (b, 0)
      val () =
        if not (Real.isFinite b0) orelse Real.abs b0 <= 1.0e~30 then
          PdeError.fail (PdeError.SingularSystem, ctx ^ ": zero pivot at row 0")
        else ()
      val () = RealArray.update (cp, 0, if n > 1 then RealArray.sub (c, 0) / b0 else 0.0)
      val () = RealArray.update (dp, 0, RealArray.sub (d, 0) / b0)
      fun fwd i =
        if i >= n then ()
        else
          let
            val ai = RealArray.sub (a, i)
            val denom = RealArray.sub (b, i) - ai * RealArray.sub (cp, i - 1)
            val () =
              if not (Real.isFinite denom) orelse Real.abs denom <= 1.0e~30 then
                PdeError.fail (PdeError.SingularSystem, ctx ^ ": zero pivot at row " ^ Int.toString i)
              else ()
            val () = if i < n - 1 then RealArray.update (cp, i, RealArray.sub (c, i) / denom) else ()
            val () = RealArray.update (dp, i, (RealArray.sub (d, i) - ai * RealArray.sub (dp, i - 1)) / denom)
          in
            fwd (i + 1)
          end
      val () = fwd 1
      val () = RealArray.update (x, n - 1, RealArray.sub (dp, n - 1))
      fun bwd i =
        if i < 0 then ()
        else (
          RealArray.update (x, i, RealArray.sub (dp, i) - RealArray.sub (cp, i) * RealArray.sub (x, i + 1));
          bwd (i - 1)
        )
      val () = bwd (n - 2)
    in
      x
    end

  (* ---- Dense Gaussian elimination with partial pivoting (row-major flat array) ---- *)

  fun solveDense (ctx : string, n : int, mat : RealArray.array, rhs : RealArray.array) : RealArray.array =
    let
      val a = RealArray.tabulate (n * n, fn k => RealArray.sub (mat, k))
      val b = RealArray.tabulate (n, fn k => RealArray.sub (rhs, k))
      fun elim k =
        if k >= n then ()
        else
          let
            fun findPiv (i, bestI, bestV) =
              if i >= n then (bestI, bestV)
              else
                let val v = Real.abs (RealArray.sub (a, i * n + k))
                in
                  if v > bestV then findPiv (i + 1, i, v)
                  else findPiv (i + 1, bestI, bestV)
                end
            val (pRow, pVal) = findPiv (k, k, ~1.0)
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~15 then
                PdeError.fail (PdeError.SingularSystem, ctx ^ ": singular dense matrix at column " ^ Int.toString k)
              else ()
            val () =
              if pRow <> k then
                let
                  fun swapCols j =
                    if j >= n then ()
                    else
                      let
                        val t = RealArray.sub (a, k * n + j)
                      in
                        RealArray.update (a, k * n + j, RealArray.sub (a, pRow * n + j));
                        RealArray.update (a, pRow * n + j, t);
                        swapCols (j + 1)
                      end
                  val tb = RealArray.sub (b, k)
                in
                  swapCols k;
                  RealArray.update (b, k, RealArray.sub (b, pRow));
                  RealArray.update (b, pRow, tb)
                end
              else ()
            val piv = RealArray.sub (a, k * n + k)
            fun elimRow i =
              if i >= n then ()
              else
                let
                  val factor = RealArray.sub (a, i * n + k) / piv
                  fun updateCols j =
                    if j >= n then ()
                    else (
                      RealArray.update (a, i * n + j,
                        RealArray.sub (a, i * n + j) - factor * RealArray.sub (a, k * n + j));
                      updateCols (j + 1)
                    )
                in
                  if Real.abs factor > 0.0 then (
                    updateCols (k + 1);
                    RealArray.update (b, i, RealArray.sub (b, i) - factor * RealArray.sub (b, k))
                  ) else ();
                  elimRow (i + 1)
                end
          in
            elimRow (k + 1);
            elim (k + 1)
          end
      val () = elim 0
      val x = RealArray.array (n, 0.0)
      fun backSub i =
        if i < 0 then ()
        else
          let
            fun sumCols (j, acc) =
              if j >= n then acc
              else sumCols (j + 1, acc + RealArray.sub (a, i * n + j) * RealArray.sub (x, j))
            val s = sumCols (i + 1, 0.0)
          in
            RealArray.update (x, i, (RealArray.sub (b, i) - s) / RealArray.sub (a, i * n + i));
            backSub (i - 1)
          end
      val () = backSub (n - 1)
    in
      x
    end

  (* ---- Banded Gaussian elimination with partial pivoting (LAPACK band storage) ----
     Band array `ab` has `(2*ml + mu + 1) * n` entries, storing row `i`, col `j`
     at band row `ml + mu + i - j`, column `j` (0 <= j < n, max(0, j-mu) <= i <= min(n-1, j+ml)). *)

  fun solveBandedInPlace (ctx : string, n : int, ml : int, mu : int,
                          ab : RealArray.array, rhs : RealArray.array) : RealArray.array =
    let
      val ldab = 2 * ml + mu + 1
      val b = RealArray.tabulate (n, fn i => RealArray.sub (rhs, i))
      fun idx (row, col) = (ml + mu + row - col) * n + col
      fun get (row, col) = RealArray.sub (ab, idx (row, col))
      fun set (row, col, v) = RealArray.update (ab, idx (row, col), v)
      fun elim k =
        if k >= n then ()
        else
          let
            val iMax = Int.min (n - 1, k + ml)
            fun findPiv (i, bestI, bestV) =
              if i > iMax then (bestI, bestV)
              else
                let val v = Real.abs (get (i, k))
                in
                  if v > bestV then findPiv (i + 1, i, v)
                  else findPiv (i + 1, bestI, bestV)
                end
            val (pRow, pVal) = findPiv (k, k, ~1.0)
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~15 then
                PdeError.fail (PdeError.SingularSystem, ctx ^ ": singular banded matrix at column " ^ Int.toString k)
              else ()
            val jMax = Int.min (n - 1, k + ml + mu)
            val () =
              if pRow <> k then
                let
                  fun swapCols j =
                    if j > jMax then ()
                    else
                      let
                        val v1 = get (k, j)
                        val v2 = get (pRow, j)
                      in
                        set (k, j, v2);
                        set (pRow, j, v1);
                        swapCols (j + 1)
                      end
                  val tb = RealArray.sub (b, k)
                in
                  swapCols k;
                  RealArray.update (b, k, RealArray.sub (b, pRow));
                  RealArray.update (b, pRow, tb)
                end
              else ()
            val piv = get (k, k)
            fun elimRow i =
              if i > iMax then ()
              else
                let
                  val factor = get (i, k) / piv
                  fun updateCols j =
                    if j > jMax then ()
                    else (
                      set (i, j, get (i, j) - factor * get (k, j));
                      updateCols (j + 1)
                    )
                in
                  if Real.abs factor > 0.0 then (
                    updateCols (k + 1);
                    RealArray.update (b, i, RealArray.sub (b, i) - factor * RealArray.sub (b, k))
                  ) else ();
                  elimRow (i + 1)
                end
          in
            elimRow (k + 1);
            elim (k + 1)
          end
      val () = elim 0
      val x = RealArray.array (n, 0.0)
      fun backSub i =
        if i < 0 then ()
        else
          let
            val jMax = Int.min (n - 1, i + ml + mu)
            fun sumCols (j, acc) =
              if j > jMax then acc
              else sumCols (j + 1, acc + get (i, j) * RealArray.sub (x, j))
            val s = sumCols (i + 1, 0.0)
          in
            RealArray.update (x, i, (RealArray.sub (b, i) - s) / get (i, i));
            backSub (i - 1)
          end
      val () = backSub (n - 1)
      val _ = ldab
    in
      x
    end

  (* ---- Build banded FD Jacobian by Curtis-Powell-Reid graph coloring ---- *)

  fun buildBandedJac (n : int, ml : int, mu : int,
                      y : RealVector.vector, f0 : RealVector.vector,
                      evalF : RealVector.vector -> RealVector.vector) : RealArray.array =
    let
      val ldab = 2 * ml + mu + 1
      val ab = RealArray.array (ldab * n, 0.0)
      val width = ml + mu + 1
      val yWork = RealArray.tabulate (n, fn i => RealVector.sub (y, i))
      val hVec = RealArray.array (n, 0.0)
      fun colorLoop colOff =
        if colOff >= width then ()
        else
          let
            fun perturb j =
              if j >= n then ()
              else
                let
                  val yj = RealVector.sub (y, j)
                  val hj = sqrtEps * Real.max (1.0, Real.abs yj)
                in
                  RealArray.update (hVec, j, hj);
                  RealArray.update (yWork, j, yj + hj);
                  perturb (j + width)
                end
            val () = perturb colOff
            val fp = evalF (RealArray.vector yWork)
            fun restoreAndFill j =
              if j >= n then ()
              else
                let
                  val () = RealArray.update (yWork, j, RealVector.sub (y, j))
                  val hj = RealArray.sub (hVec, j)
                  val iLo = Int.max (0, j - mu)
                  val iHi = Int.min (n - 1, j + ml)
                  fun fillRows i =
                    if i > iHi then ()
                    else
                      let
                        val deriv = (RealVector.sub (fp, i) - RealVector.sub (f0, i)) / hj
                        val bandRow = ml + mu + i - j
                      in
                        RealArray.update (ab, bandRow * n + j, deriv);
                        fillRows (i + 1)
                      end
                in
                  fillRows iLo;
                  restoreAndFill (j + width)
                end
          in
            restoreAndFill colOff;
            colorLoop (colOff + 1)
          end
      val () = colorLoop 0
    in
      ab
    end
end
