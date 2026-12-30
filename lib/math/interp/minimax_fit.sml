(* Discrete L1 and L-infinity linear fitting (Barrodale-Roberts / Barrodale-Phillips
   simplex with `FloatSimplex` optimality certification) and continuous
   Chebyshev minimax polynomial approximation via the second Remez exchange
   algorithm with exact equioscillation certificates.

   Implements: MINIMAX_FIT *)
structure MinimaxFit :> MINIMAX_FIT =
struct
  type l1_result = {
    coeffs : RealVector.vector,
    l1Norm : real,
    residuals : RealVector.vector,
    rank : int,
    iterations : int
  }

  type linf_result = {
    coeffs : RealVector.vector,
    maxError : real,
    residuals : RealVector.vector,
    rank : int,
    iterations : int
  }

  type linf_poly_result = {
    poly : ChebFit.poly1d,
    maxError : real,
    residuals : RealVector.vector,
    iterations : int
  }

  type remez_result = {
    poly : ChebFit.poly1d,
    maxError : real,
    levelError : real,
    referenceNodes : RealVector.vector,
    referenceErrors : RealVector.vector,
    iterations : int,
    converged : bool
  }

  val pi : real = FloatConst.pi

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in lim end

  fun validateDesign (whereName : string, design : Tensor.f64, rhs : RealVector.vector,
                      lim : InterpLimits.t) : int * int * RealVector.vector =
    case Tensor.shape design of
      [m, n] =>
        let
          val () =
            if m < 1 orelse n < 1 then
              InterpError.fail (InterpError.InsufficientData, whereName ^ ": design matrix must have positive dimensions")
            else if RealVector.length rhs <> m then
              InterpError.fail (InterpError.InvalidInput, whereName ^ ": rhs length must equal design rows")
            else if m > #maxNodes lim orelse n > #maxNodes lim then
              InterpError.fail (InterpError.LimitExceeded, whereName ^ ": matrix dimension exceeds maxNodes")
            else ()
          val aFlat = Tensor.toRealVector design
          val () =
            if RealVector.all Real.isFinite aFlat andalso RealVector.all Real.isFinite rhs then ()
            else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite entry in design or rhs")
        in
          (m, n, aFlat)
        end
    | _ => InterpError.fail (InterpError.InvalidInput, whereName ^ ": design must be a 2-D [m, n] tensor")

  fun computeResiduals (m : int, n : int, aFlat : RealVector.vector,
                        rhs : RealVector.vector, coeffs : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (m, fn i =>
      let
        fun dot (j, acc) =
          if j >= n then acc
          else dot (j + 1, acc + RealVector.sub (aFlat, i * n + j) * RealVector.sub (coeffs, j))
      in
        RealVector.sub (rhs, i) - dot (0, 0.0)
      end)

  (* ---- Discrete L1 Linear Fitting: Barrodale-Roberts (ACM TOMS 478) ---- *)

  fun fitL1 {design : Tensor.f64, rhs : RealVector.vector, limits : InterpLimits.t option} : l1_result =
    let
      val lim = resolveLimits limits
      val (m, n, aFlat) = validateDesign ("MinimaxFit.fitL1", design, rhs, lim)
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt m, IntInf.fromInt (n + 1)), #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.fitL1: tableau exceeds maxCells")
        else ()
      val maxIter = #maxIter lim
      val tol = 1.0e~10

      val tArr = RealArray.tabulate (m * n, fn idx => RealVector.sub (aFlat, idx))
      val bArr = RealArray.tabulate (m, fn i => RealVector.sub (rhs, i))
      val rowParam = Array.array (m, NONE : int option)
      val colParam = Array.tabulate (n, fn j => SOME j)
      val paramSign = RealArray.array (n, 1.0)
      val colDropped = Array.array (n, false)

      fun getT (i, j) = RealArray.sub (tArr, i * n + j)
      fun setT (i, j, v) = RealArray.update (tArr, i * n + j, v)

      fun negateRow i =
        let fun lp j = if j >= n then () else (setT (i, j, ~(getT (i, j))); lp (j + 1))
        in RealArray.update (bArr, i, ~(RealArray.sub (bArr, i))); lp 0 end

      fun negateCol j =
        let
          val () =
            case Array.sub (colParam, j) of
              SOME pIdx => RealArray.update (paramSign, pIdx, ~(RealArray.sub (paramSign, pIdx)))
            | NONE => ()
          fun lp i = if i >= m then () else (setT (i, j, ~(getT (i, j))); lp (i + 1))
        in
          lp 0
        end

      val () =
        let fun lp i = if i >= m then () else (if RealArray.sub (bArr, i) < 0.0 then negateRow i else (); lp (i + 1))
        in lp 0 end

      fun colCost j =
        let
          fun lp (i, acc) =
            if i >= m then acc
            else
              case Array.sub (rowParam, i) of
                SOME _ => lp (i + 1, acc)
              | NONE => lp (i + 1, acc + getT (i, j))
        in lp (0, 0.0) end

      fun pivot (p : int, s : int) : real =
        let
          val piv = getT (p, s)
          val invPiv = 1.0 / piv
          val bp = RealArray.sub (bArr, p) * invPiv
          val () = RealArray.update (bArr, p, bp)
          fun scaleRow j =
            if j >= n then ()
            else (setT (p, j, if j = s then invPiv else getT (p, j) * invPiv); scaleRow (j + 1))
          val () = scaleRow 0
          fun elimRow i =
            if i >= m then ()
            else if i = p then elimRow (i + 1)
            else
              let val tis = getT (i, s)
              in
                if Real.== (tis, 0.0) then elimRow (i + 1)
                else
                  let
                    val () = RealArray.update (bArr, i, RealArray.sub (bArr, i) - tis * bp)
                    fun updJ j =
                      if j >= n then ()
                      else
                        (if j = s then setT (i, s, ~(tis * invPiv))
                         else setT (i, j, getT (i, j) - tis * getT (p, j));
                         updJ (j + 1))
                  in
                    updJ 0;
                    elimRow (i + 1)
                  end
              end
          val () = elimRow 0
          val oldCol = Array.sub (colParam, s)
          val oldRow = Array.sub (rowParam, p)
          val () = Array.update (rowParam, p, oldCol)
          val () = Array.update (colParam, s, oldRow)
          fun fixDrift i =
            if i >= m then ()
            else
              (case Array.sub (rowParam, i) of
                 SOME _ => ()
               | NONE =>
                   let val bi = RealArray.sub (bArr, i)
                   in if bi < ~1.0e~11 then negateRow i
                      else if bi < 0.0 then RealArray.update (bArr, i, 0.0)
                      else () end;
               fixDrift (i + 1))
        in
          fixDrift 0;
          Real.abs bp
        end

      fun selectPivotRow (s : int, threshold : real, initCost : real, useBland : bool) : int option =
        let
          fun collect (i, acc) =
            if i >= m then acc
            else
              case Array.sub (rowParam, i) of
                SOME _ => collect (i + 1, acc)
              | NONE =>
                  let val v = getT (i, s)
                  in
                    if v > tol then collect (i + 1, (i, RealArray.sub (bArr, i) / v, v) :: acc)
                    else collect (i + 1, acc)
                  end
          val cands = collect (0, [])
        in
          if List.null cands then NONE
          else
            let
              val arr = Array.fromList cands
              val () = ArraySort.sort (fn ((i1, r1, _), (i2, r2, _)) =>
                case Real.compare (r1, r2) of
                  EQUAL => Int.compare (i1, i2)
                | ord => ord) arr
              val len = Array.length arr
            in
              if useBland then SOME (#1 (Array.sub (arr, 0)))
              else
                let
                  fun walk (k, curC) =
                    let val (rowIdx, _, pivV) = Array.sub (arr, k)
                    in
                      if k = len - 1 orelse curC - 2.0 * pivV <= threshold + tol then
                        SOME rowIdx
                      else
                        (negateRow rowIdx;
                         walk (k + 1, curC - 2.0 * pivV))
                    end
                in
                  walk (0, initCost)
                end
            end
        end

      val iterRef = ref 0
      val rankRef = ref 0

      (* Stage 1: Pivot linearly independent parameter columns into basis. *)
      fun stage1 () : unit =
        if !iterRef >= maxIter then
          InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.fitL1: Stage 1 iteration limit exceeded")
        else
          let
            fun findBest (j, bestJ, bestAbs, bestRaw) =
              if j >= n then (bestJ, bestAbs, bestRaw)
              else if Array.sub (colDropped, j) then findBest (j + 1, bestJ, bestAbs, bestRaw)
              else
                case Array.sub (colParam, j) of
                  NONE => findBest (j + 1, bestJ, bestAbs, bestRaw)
                | SOME _ =>
                    let val c = colCost j
                        val ac = Real.abs c
                    in
                      if ac > bestAbs then findBest (j + 1, j, ac, c)
                      else findBest (j + 1, bestJ, bestAbs, bestRaw)
                    end
            val (s, _, rawC) = findBest (0, ~1, ~1.0, 0.0)
          in
            if s < 0 then ()
            else
              let
                val () = if rawC < 0.0 then negateCol s else ()
                val cPos = Real.abs rawC
              in
                case selectPivotRow (s, 0.0, cPos, false) of
                  SOME p =>
                    (ignore (pivot (p, s));
                     iterRef := !iterRef + 1;
                     rankRef := !rankRef + 1;
                     stage1 ())
                | NONE =>
                    let val () = negateCol s
                    in
                      case selectPivotRow (s, 0.0, 0.0, true) of
                        SOME p =>
                          (ignore (pivot (p, s));
                           iterRef := !iterRef + 1;
                           rankRef := !rankRef + 1;
                           stage1 ())
                      | NONE =>
                          (Array.update (colDropped, s, true);
                           stage1 ())
                    end
              end
          end

      val () = stage1 ()

      (* Stage 2: Optimize over non-basic residual columns until |c_j| <= 1 + tol. *)
      fun stage2 (degenStreak : int) : unit =
        if !iterRef >= maxIter then
          InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.fitL1: Stage 2 iteration limit exceeded")
        else
          let
            val useBland = degenStreak >= 6
            fun findEnter (j, bestJ, bestAbs, bestRaw) =
              if j >= n then (bestJ, bestAbs, bestRaw)
              else if Array.sub (colDropped, j) then findEnter (j + 1, bestJ, bestAbs, bestRaw)
              else
                case Array.sub (colParam, j) of
                  SOME _ => findEnter (j + 1, bestJ, bestAbs, bestRaw)
                | NONE =>
                    let val c = colCost j
                        val ac = Real.abs c
                    in
                      if ac > 1.0 + tol then
                        if useBland then (j, ac, c)
                        else if ac > bestAbs then findEnter (j + 1, j, ac, c)
                        else findEnter (j + 1, bestJ, bestAbs, bestRaw)
                      else findEnter (j + 1, bestJ, bestAbs, bestRaw)
                    end
            val (s, _, rawC) = findEnter (0, ~1, 1.0 + tol, 0.0)
          in
            if s < 0 then ()
            else
              let
                val () = if rawC < 0.0 then negateCol s else ()
                val cPos = Real.abs rawC
              in
                case selectPivotRow (s, 1.0, cPos, useBland) of
                  NONE => ()
                | SOME p =>
                    let
                      val step = pivot (p, s)
                      val () = iterRef := !iterRef + 1
                    in
                      stage2 (if step <= 1.0e~13 then degenStreak + 1 else 0)
                    end
              end
          end

      val () = stage2 0

      val xArr = RealArray.array (n, 0.0)
      val () =
        let
          fun lp i =
            if i >= m then ()
            else
              (case Array.sub (rowParam, i) of
                 SOME j => RealArray.update (xArr, j, RealArray.sub (paramSign, j) * RealArray.sub (bArr, i))
               | NONE => ();
               lp (i + 1))
        in lp 0 end
      val coeffs = RealArray.vector xArr
      val residuals = computeResiduals (m, n, aFlat, rhs, coeffs)
      val l1Norm = RealVector.foldl (fn (r, acc) => acc + Real.abs r) 0.0 residuals
    in
      {coeffs = coeffs, l1Norm = l1Norm, residuals = residuals, rank = !rankRef, iterations = !iterRef}
    end

  (* ---- Discrete L-infinity Linear Fitting: Barrodale-Phillips Dual Simplex (ACM TOMS 495) ---- *)

  fun fitLinf {design : Tensor.f64, rhs : RealVector.vector, limits : InterpLimits.t option} : linf_result =
    let
      val lim = resolveLimits limits
      val (m, n, aFlat) = validateDesign ("MinimaxFit.fitLinf", design, rhs, lim)
      val nRows = n + 2        (* rows 0..n-1: A^T(u - v) + a = 0; row n: 1^T(u+v) + s = 1; row n+1: obj *)
      val nCols = 2 * m + n + 2 (* cols 0..m-1: u; m..2m-1: v; 2m..2m+n-1: a; 2m+n: s; 2m+n+1: RHS *)
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt nRows, IntInf.fromInt nCols), #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.fitLinf: dual simplex tableau exceeds maxCells")
        else ()
      val maxIter = #maxIter lim
      val tol = 1.0e~11
      val tab = RealArray.array (nRows * nCols, 0.0)
      fun get (r, c) = RealArray.sub (tab, r * nCols + c)
      fun set (r, c, v) = RealArray.update (tab, r * nCols + c, v)

      val rhsCol = 2 * m + n + 1
      val sCol = 2 * m + n
      val aCol0 = 2 * m
      val objRow = n + 1

      (* Populate dual LP tableau:
         row j (0..n-1): sum_i A[i,j] u_i - sum_i A[i,j] v_i + a_j = 0
         row n:          sum_i u_i + sum_i v_i + s = 1
         row n+1 (obj):  z - sum_i y_i u_i + sum_i y_i v_i = 0 *)
      val () =
        let
          fun fillI i =
            if i >= m then ()
            else
              let
                fun fillJ j =
                  if j >= n then ()
                  else
                    let val aij = RealVector.sub (aFlat, i * n + j)
                    in
                      set (j, i, aij);
                      set (j, m + i, ~aij);
                      fillJ (j + 1)
                    end
                val yi = RealVector.sub (rhs, i)
              in
                fillJ 0;
                set (n, i, 1.0);
                set (n, m + i, 1.0);
                set (objRow, i, ~yi);
                set (objRow, m + i, yi);
                fillI (i + 1)
              end
          fun fillArt j =
            if j >= n then ()
            else (set (j, aCol0 + j, 1.0); fillArt (j + 1))
        in
          fillI 0;
          fillArt 0;
          set (n, sCol, 1.0);
          set (n, rhsCol, 1.0)
        end

      val basis = Array.tabulate (n + 1, fn r => if r < n then aCol0 + r else sCol)

      fun pivot (pr : int, pc : int) : unit =
        let
          val piv = get (pr, pc)
          val invPiv = 1.0 / piv
          fun scaleC c =
            if c >= nCols then ()
            else (set (pr, c, get (pr, c) * invPiv); scaleC (c + 1))
          val () = scaleC 0
          val () = set (pr, pc, 1.0)
          fun elimR r =
            if r >= nRows then ()
            else if r = pr then elimR (r + 1)
            else
              let val f = get (r, pc)
              in
                if Real.== (f, 0.0) then elimR (r + 1)
                else
                  let
                    fun updC c =
                      if c >= nCols then ()
                      else (set (r, c, get (r, c) - f * get (pr, c)); updC (c + 1))
                  in
                    updC 0;
                    set (r, pc, 0.0);
                    elimR (r + 1)
                  end
              end
        in
          elimR 0;
          Array.update (basis, pr, pc)
        end

      val iterRef = ref 0
      val rankRef = ref 0

      (* Stage 1: Eliminate artificial variables a_0 .. a_{n-1} from basis (all have RHS = 0). *)
      val () =
        let
          fun elimArt r =
            if r >= n then ()
            else
              let
                fun bestCol (c, bestC, bestAbs) =
                  if c >= 2 * m then (bestC, bestAbs)
                  else
                    let val v = get (r, c)
                        val av = Real.abs v
                    in
                      (* Prefer positive entry; note u_i and v_i have opposite signs so max |v| has a positive twin. *)
                      if v > tol andalso av > bestAbs then bestCol (c + 1, c, av)
                      else bestCol (c + 1, bestC, bestAbs)
                    end
                val (pc, _) = bestCol (0, ~1, tol)
              in
                if pc >= 0 then
                  (pivot (r, pc);
                   iterRef := !iterRef + 1;
                   rankRef := !rankRef + 1)
                else ();
                elimArt (r + 1)
              end
        in
          elimArt 0
        end

      (* Stage 2: Primal simplex maximizing z = sum y_i (u_i - v_i) over columns 0..2m-1 and sCol.
         Artificial columns a_0..a_{n-1} are never allowed to re-enter. *)
      fun stage2 (degenStreak : int) : unit =
        if !iterRef >= maxIter then
          InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.fitLinf: simplex iteration limit exceeded")
        else
          let
            val useBland = degenStreak >= 8
            fun checkCol (c, bestC, bestVal) =
              let val rc = get (objRow, c)
              in
                if rc < ~tol then
                  if useBland then (c, rc, true)
                  else if rc < bestVal then (c, rc, false)
                  else (bestC, bestVal, false)
                else (bestC, bestVal, false)
              end
            fun scanUV (c, bestC, bestVal) =
              if c >= 2 * m then
                let val (bc, bv, _) = checkCol (sCol, bestC, bestVal) in (bc, bv) end
              else
                let val (bc, bv, stopNow) = checkCol (c, bestC, bestVal)
                in if stopNow then (bc, bv) else scanUV (c + 1, bc, bv) end
            val (pc, _) = scanUV (0, ~1, ~tol)
          in
            if pc < 0 then ()
            else
              let
                (* Minimum ratio test over rows 0..n (skip any rank-deficient artificial row still in basis). *)
                fun findLeave (r, bestR, bestRatio, bestBasisVar) =
                  if r > n then bestR
                  else if Array.sub (basis, r) >= aCol0 andalso Array.sub (basis, r) < sCol then
                    findLeave (r + 1, bestR, bestRatio, bestBasisVar)
                  else
                    let val a = get (r, pc)
                    in
                      if a > tol then
                        let
                          val rhsR = Real.max (0.0, get (r, rhsCol))
                          val ratio = rhsR / a
                          val bVar = Array.sub (basis, r)
                          val better =
                            if bestR < 0 then true
                            else if ratio < bestRatio - 1.0e~13 then true
                            else if Real.abs (ratio - bestRatio) <= 1.0e~13 then
                              if useBland then bVar < bestBasisVar
                              else a > get (bestR, pc)
                            else false
                        in
                          if better then findLeave (r + 1, r, ratio, bVar)
                          else findLeave (r + 1, bestR, bestRatio, bestBasisVar)
                        end
                      else findLeave (r + 1, bestR, bestRatio, bestBasisVar)
                    end
                val pr = findLeave (0, ~1, Real.posInf, 0)
              in
                if pr < 0 then
                  InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.fitLinf: unbounded dual LP")
                else
                  let
                    val step = get (pr, rhsCol) / get (pr, pc)
                    val () = pivot (pr, pc)
                    val () = iterRef := !iterRef + 1
                  in
                    stage2 (if step <= 1.0e~13 then degenStreak + 1 else 0)
                  end
              end
          end

      val () = stage2 0

      (* Shadow prices pi_j = tab[objRow, aCol0 + j] are the exact optimal primal parameters x_j! *)
      val coeffs = RealVector.tabulate (n, fn j => get (objRow, aCol0 + j))
      val residuals = computeResiduals (m, n, aFlat, rhs, coeffs)
      val maxErr = RealVector.foldl (fn (r, mx) => Real.max (mx, Real.abs r)) 0.0 residuals
    in
      {coeffs = coeffs, maxError = maxErr, residuals = residuals, rank = !rankRef, iterations = !iterRef}
    end

  (* ---- Discrete L-infinity Polynomial Fit in Chebyshev Basis (`e02al`) ---- *)

  fun evalChebRow (deg : int, u : real) : RealVector.vector =
    let
      val arr = RealArray.array (deg + 1, 0.0)
      val () = RealArray.update (arr, 0, 1.0)
      val () = if deg >= 1 then RealArray.update (arr, 1, u) else ()
      val twoU = 2.0 * u
      fun lp k =
        if k > deg then ()
        else (RealArray.update (arr, k, twoU * RealArray.sub (arr, k - 1) - RealArray.sub (arr, k - 2)); lp (k + 1))
      val () = lp 2
    in
      RealArray.vector arr
    end

  fun fitLinfPoly {xs : RealVector.vector, ys : RealVector.vector, degree : int,
                   domain : (real * real) option, limits : InterpLimits.t option} : linf_poly_result =
    let
      val lim = resolveLimits limits
      val m = RealVector.length xs
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "MinimaxFit.fitLinfPoly: empty data")
        else if RealVector.length ys <> m then
          InterpError.fail (InterpError.InvalidInput, "MinimaxFit.fitLinfPoly: xs and ys length mismatch")
        else if degree < 0 then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.fitLinfPoly: degree must be non-negative")
        else if degree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.fitLinfPoly: degree exceeds maxDegree")
        else if not (RealVector.all Real.isFinite xs andalso RealVector.all Real.isFinite ys) then
          InterpError.fail (InterpError.NonFiniteInput, "MinimaxFit.fitLinfPoly: non-finite input")
        else ()
      val (xMin, xMax) =
        let
          fun lp (i, mn, mx) =
            if i >= m then (mn, mx)
            else let val x = RealVector.sub (xs, i) in lp (i + 1, Real.min (mn, x), Real.max (mx, x)) end
        in lp (1, RealVector.sub (xs, 0), RealVector.sub (xs, 0)) end
      val (a, b) = Option.getOpt (domain, if xMin < xMax then (xMin, xMax) else (xMin - 1.0, xMax + 1.0))
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) orelse a >= b then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.fitLinfPoly: require finite domain a < b")
        else ()
      val n = degree + 1
      val aArr = RealArray.array (m * n, 0.0)
      fun fill i =
        if i >= m then ()
        else
          let
            val u = (2.0 * RealVector.sub (xs, i) - (a + b)) / (b - a)
            val row = evalChebRow (degree, u)
            fun cp j = if j >= n then () else (RealArray.update (aArr, i * n + j, RealVector.sub (row, j)); cp (j + 1))
          in cp 0; fill (i + 1) end
      val () = fill 0
      val {coeffs, maxError, residuals, iterations, ...} =
        fitLinf {design = Tensor.fromRealVector ([m, n], RealArray.vector aArr), rhs = ys, limits = SOME lim}
      val poly = ChebFit.fromCoeffs1d {coeffs = coeffs, a = a, b = b}
    in
      {poly = poly, maxError = maxError, residuals = residuals, iterations = iterations}
    end

  (* ---- Continuous Second Remez Exchange Algorithm (`e02al`) ---- *)

  (* Golden-section maximization of scalar function g on [lo, hi]. *)
  fun maximize1d (g : real -> real, lo0 : real, hi0 : real) : real * real =
    let
      val phi = 0.5 * (Math.sqrt 5.0 - 1.0)
      val c0 = hi0 - phi * (hi0 - lo0)
      val d0 = lo0 + phi * (hi0 - lo0)
      fun loop (lo, hi, c, fc, d, fd, it) =
        if it >= 80 orelse hi - lo <= 1.0e~14 * Real.max (1.0, Real.abs lo + Real.abs hi) then
          let
            val xm = 0.5 * (lo + hi)
            val fm = g xm
            val flo = g lo
            val fhi = g hi
          in
            if flo >= fm andalso flo >= fhi then (lo, flo)
            else if fhi >= fm andalso fhi >= flo then (hi, fhi)
            else (xm, fm)
          end
        else if fc >= fd then
          let
            val newC = d - phi * (d - lo)
          in
            loop (lo, d, newC, g newC, c, fc, it + 1)
          end
        else
          let
            val newD = c + phi * (hi - c)
          in
            loop (c, hi, d, fd, newD, g newD, it + 1)
          end
    in
      loop (lo0, hi0, c0, g c0, d0, g d0, 0)
    end

  (* Bisect root of continuous function g on [lo, hi] where g(lo) * g(hi) <= 0. *)
  fun bisectZero (g : real -> real, lo0 : real, flo0 : real, hi0 : real, fhi0 : real) : real =
    let
      fun loop (lo, flo, hi, fhi, it) =
        if it >= 70 orelse hi - lo <= 1.0e~14 * Real.max (1.0, Real.abs lo + Real.abs hi) then
          0.5 * (lo + hi)
        else
          let
            val mid = 0.5 * (lo + hi)
            val fmid = g mid
          in
            if Real.== (fmid, 0.0) then mid
            else if (flo > 0.0 andalso fmid > 0.0) orelse (flo < 0.0 andalso fmid < 0.0) then
              loop (mid, fmid, hi, fhi, it + 1)
            else
              loop (lo, flo, mid, fmid, it + 1)
          end
    in
      loop (lo0, flo0, hi0, fhi0, 0)
    end

  fun remez {f : real -> real, a : real, b : real, degree : int,
             tol : real option, maxIter : int option, limits : InterpLimits.t option} : remez_result =
    let
      val lim = resolveLimits limits
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "MinimaxFit.remez: non-finite interval bounds")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.remez: require a < b")
        else if degree < 0 then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.remez: degree must be non-negative")
        else if degree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.remez: degree exceeds maxDegree")
        else ()
      val effTol = Option.getOpt (tol, 1.0e~11)
      val effMaxIter = Int.min (#maxIter lim, Option.getOpt (maxIter, 100))
      val () =
        if not (Real.isFinite effTol) orelse effTol <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.remez: tol must be positive and finite")
        else if effMaxIter < 1 then
          InterpError.fail (InterpError.InvalidConfig, "MinimaxFit.remez: maxIter must be >= 1")
        else ()

      fun evalF x =
        let val y = f x
        in
          if Real.isFinite y then y
          else InterpError.fail (InterpError.NonFiniteInput, "MinimaxFit.remez: function returned non-finite value")
        end

      val nRef = degree + 2
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)

      (* Degree 0 special case: best constant approximation is 0.5 * (min f + max f). *)
      fun solveDeg0 () : remez_result =
        let
          val nGrid = 256
          fun scan (i, xMn, fMn, xMx, fMx) =
            if i > nGrid then (xMn, fMn, xMx, fMx)
            else
              let
                val x = a + (b - a) * (Real.fromInt i / Real.fromInt nGrid)
                val y = evalF x
                val (nMnX, nMnF) = if y < fMn then (x, y) else (xMn, fMn)
                val (nMxX, nMxF) = if y > fMx then (x, y) else (xMx, fMx)
              in scan (i + 1, nMnX, nMnF, nMxX, nMxF) end
          val fA = evalF a
          val (xMn0, _, xMx0, _) = scan (1, a, fA, a, fA)
          val step = (b - a) / Real.fromInt nGrid
          val (xMn, negFMn) = maximize1d (fn x => ~(evalF x), Real.max (a, xMn0 - step), Real.min (b, xMn0 + step))
          val (xMx, fMx) = maximize1d (evalF, Real.max (a, xMx0 - step), Real.min (b, xMx0 + step))
          val fMn = ~negFMn
          val c0 = 0.5 * (fMn + fMx)
          val err = 0.5 * (fMx - fMn)
          val poly = ChebFit.fromCoeffs1d {coeffs = RealVector.fromList [c0], a = a, b = b}
          val (n0, n1) = if xMn <= xMx then (xMn, xMx) else (xMx, xMn)
        in
          {
            poly = poly,
            maxError = err,
            levelError = err,
            referenceNodes = RealVector.fromList [n0, n1],
            referenceErrors = RealVector.fromList [evalF n0 - c0, evalF n1 - c0],
            iterations = 1,
            converged = true
          }
        end
    in
      if degree = 0 then solveDeg0 ()
      else
        let
          (* Initialize reference nodes to Chebyshev-Lobatto extrema on [a, b]. *)
          val initNodes = RealVector.tabulate (nRef, fn k =>
            if k = 0 then a
            else if k = nRef - 1 then b
            else mid - half * Math.cos ((Real.fromInt k * pi) / Real.fromInt (nRef - 1)))

          fun solveTrial (nodes : RealVector.vector) : ChebFit.poly1d * real =
            let
              val mArr = RealArray.array (nRef * nRef, 0.0)
              val rhsArr = RealArray.array (nRef, 0.0)
              fun fill k =
                if k >= nRef then ()
                else
                  let
                    val xk = RealVector.sub (nodes, k)
                    val uk = (2.0 * xk - (a + b)) / (b - a)
                    val row = evalChebRow (degree, uk)
                    fun cp j =
                      if j > degree then ()
                      else (RealArray.update (mArr, k * nRef + j, RealVector.sub (row, j)); cp (j + 1))
                    val alt = if k mod 2 = 0 then 1.0 else ~1.0
                  in
                    cp 0;
                    RealArray.update (mArr, k * nRef + (degree + 1), alt);
                    RealArray.update (rhsArr, k, evalF xk);
                    fill (k + 1)
                  end
              val () = fill 0
              val sol =
                Lapack.solve (Tensor.fromRealVector ([nRef, nRef], RealArray.vector mArr),
                              Tensor.fromRealVector ([nRef], RealArray.vector rhsArr))
                handle TensorError.Error _ =>
                         InterpError.fail (InterpError.SingularSystem, "MinimaxFit.remez: singular Remez linear system")
              val sv = Tensor.toRealVector sol
              val cVec = RealVector.tabulate (degree + 1, fn j => RealVector.sub (sv, j))
              val levE = RealVector.sub (sv, degree + 1)
            in
              (ChebFit.fromCoeffs1d {coeffs = cVec, a = a, b = b}, levE)
            end

          (* Find maximum of sgn * err(x) on [lo, hi] via dense scan + golden-section refinement. *)
          fun findBracketExtremum (errFn : real -> real, sgn : real, lo : real, hi : real, hint : real) : real * real =
            let
              val g = fn x => sgn * errFn x
              val nSub = 24
              val step = (hi - lo) / Real.fromInt nSub
              fun scan (i, bestX, bestV) =
                if i > nSub then (bestX, bestV)
                else
                  let
                    val x = if i = nSub then hi else lo + Real.fromInt i * step
                    val v = g x
                  in
                    if v > bestV then scan (i + 1, x, v) else scan (i + 1, bestX, bestV)
                  end
              val (bx0, bv0) = scan (0, hint, g hint)
              val (bx, bv) = maximize1d (g, Real.max (lo, bx0 - step), Real.min (hi, bx0 + step))
            in
              if bv >= bv0 then (bx, errFn bx) else (bx0, errFn bx0)
            end

          (* Global scan for true ||err||_inf on [a, b]. *)
          fun findGlobalMaxAbs (errFn : real -> real) : real * real =
            let
              val nScan = Int.max (256, 32 * nRef)
              val step = (b - a) / Real.fromInt nScan
              fun scan (i, bx, bAbs) =
                if i > nScan then (bx, bAbs)
                else
                  let
                    val x = if i = nScan then b else a + Real.fromInt i * step
                    val ax = Real.abs (errFn x)
                  in
                    if ax > bAbs then scan (i + 1, x, ax) else scan (i + 1, bx, bAbs)
                  end
              val (x0, _) = scan (0, a, Real.abs (errFn a))
              val sgn = if errFn x0 >= 0.0 then 1.0 else ~1.0
              val (xRef, _) = maximize1d (fn x => sgn * errFn x, Real.max (a, x0 - step), Real.min (b, x0 + step))
              val eRef = errFn xRef
              val e0 = errFn x0
            in
              if Real.abs eRef >= Real.abs e0 then (xRef, eRef) else (x0, e0)
            end

          (* Single-point Remez insertion ensuring xStar is in the alternating reference set. *)
          fun insertGlobalMax (nodes : RealVector.vector, errs : RealVector.vector,
                               xStar : real, eStar : real) : RealVector.vector * RealVector.vector =
            let
              val sameSign = fn (u, v) => (u >= 0.0 andalso v >= 0.0) orelse (u < 0.0 andalso v < 0.0)
              fun posOf k =
                if k >= nRef then nRef
                else if xStar < RealVector.sub (nodes, k) then k
                else posOf (k + 1)
              val pos = posOf 0
              fun replaceAt idx =
                (RealVector.tabulate (nRef, fn k => if k = idx then xStar else RealVector.sub (nodes, k)),
                 RealVector.tabulate (nRef, fn k => if k = idx then eStar else RealVector.sub (errs, k)))
            in
              if pos = 0 then
                if sameSign (eStar, RealVector.sub (errs, 0)) then replaceAt 0
                else
                  (RealVector.tabulate (nRef, fn k => if k = 0 then xStar else RealVector.sub (nodes, k - 1)),
                   RealVector.tabulate (nRef, fn k => if k = 0 then eStar else RealVector.sub (errs, k - 1)))
              else if pos = nRef then
                if sameSign (eStar, RealVector.sub (errs, nRef - 1)) then replaceAt (nRef - 1)
                else
                  (RealVector.tabulate (nRef, fn k => if k = nRef - 1 then xStar else RealVector.sub (nodes, k + 1)),
                   RealVector.tabulate (nRef, fn k => if k = nRef - 1 then eStar else RealVector.sub (errs, k + 1)))
              else
                (* Between nodes[pos - 1] and nodes[pos]: replace the neighbor with the same error sign. *)
                if sameSign (eStar, RealVector.sub (errs, pos - 1)) then replaceAt (pos - 1)
                else replaceAt pos
            end

          val fScale =
            let
              fun scan (i, mx) =
                if i > 32 then Real.max (1.0, mx)
                else scan (i + 1, Real.max (mx, Real.abs (evalF (a + (b - a) * (Real.fromInt i / 32.0)))))
            in scan (0, 0.0) end

          fun loop (nodes : RealVector.vector, iter : int) : remez_result =
            let
              val (poly, levE) = solveTrial nodes
              val errFn = fn x => evalF x - ChebFit.eval1d (poly, x)
              val absE = Real.abs levE
              val (xStar, eStar) = findGlobalMaxAbs errFn
              val maxErr = Real.abs eStar
            in
              if maxErr <= 1.0e~14 * fScale then
                {
                  poly = poly,
                  maxError = maxErr,
                  levelError = absE,
                  referenceNodes = nodes,
                  referenceErrors = RealVector.tabulate (nRef, fn k => errFn (RealVector.sub (nodes, k))),
                  iterations = iter + 1,
                  converged = true
                }
              else if (maxErr - absE) <= effTol * Real.max (1.0, maxErr) then
                {
                  poly = poly,
                  maxError = maxErr,
                  levelError = absE,
                  referenceNodes = nodes,
                  referenceErrors = RealVector.tabulate (nRef, fn k => errFn (RealVector.sub (nodes, k))),
                  iterations = iter + 1,
                  converged = true
                }
              else if iter + 1 >= effMaxIter then
                {
                  poly = poly,
                  maxError = maxErr,
                  levelError = absE,
                  referenceNodes = nodes,
                  referenceErrors = RealVector.tabulate (nRef, fn k => errFn (RealVector.sub (nodes, k))),
                  iterations = iter + 1,
                  converged = false
                }
              else
                let
                  val sgn0 = if levE >= 0.0 then 1.0 else ~1.0
                  (* Locate the degree + 1 sign-change zeros between consecutive reference points. *)
                  val zeros = RealVector.tabulate (degree + 1, fn k =>
                    let
                      val xL = RealVector.sub (nodes, k)
                      val xR = RealVector.sub (nodes, k + 1)
                      val eL = errFn xL
                      val eR = errFn xR
                    in
                      if eL * eR <= 0.0 then bisectZero (errFn, xL, eL, xR, eR)
                      else 0.5 * (xL + xR)
                    end)
                  (* Maximize sgn_k * errFn on each of the nRef bracket intervals. *)
                  val pairs = Vector.tabulate (nRef, fn k =>
                    let
                      val bLo = if k = 0 then a else RealVector.sub (zeros, k - 1)
                      val bHi = if k = nRef - 1 then b else RealVector.sub (zeros, k)
                      val sgnK = if k mod 2 = 0 then sgn0 else ~sgn0
                    in
                      findBracketExtremum (errFn, sgnK, bLo, bHi, RealVector.sub (nodes, k))
                    end)
                  val candNodes0 = RealVector.tabulate (nRef, fn k => #1 (Vector.sub (pairs, k)))
                  val candErrs0 = RealVector.tabulate (nRef, fn k => #2 (Vector.sub (pairs, k)))
                  val maxCand = RealVector.foldl (fn (e, mx) => Real.max (mx, Real.abs e)) 0.0 candErrs0
                  val (nextNodes, _) =
                    if maxErr > maxCand * (1.0 + 1.0e~10) then
                      insertGlobalMax (candNodes0, candErrs0, xStar, eStar)
                    else
                      (candNodes0, candErrs0)
                  (* Guard against duplicate nodes from degenerate exchange. *)
                  fun distinctOk k =
                    if k >= nRef then true
                    else RealVector.sub (nextNodes, k) > RealVector.sub (nextNodes, k - 1) + 1.0e~14 * (b - a)
                         andalso distinctOk (k + 1)
                in
                  if distinctOk 1 then loop (nextNodes, iter + 1)
                  else
                    {
                      poly = poly,
                      maxError = maxErr,
                      levelError = absE,
                      referenceNodes = nodes,
                      referenceErrors = RealVector.tabulate (nRef, fn k => errFn (RealVector.sub (nodes, k))),
                      iterations = iter + 1,
                      converged = (maxErr - absE) <= 10.0 * effTol * Real.max (1.0, maxErr)
                    }
                end
            end
        in
          loop (initNodes, 0)
        end
    end

  (* ---- Exact `FloatSimplex` LP Optimality Certificates ---- *)

  fun verifyOptimumL1 {design : Tensor.f64, rhs : RealVector.vector} : real =
    let
      val (m, n, aFlat) = validateDesign ("MinimaxFit.verifyOptimumL1", design, rhs, InterpLimits.default)
      val st = FloatSimplex.create ()
      val xVars = Vector.tabulate (n, fn _ => FloatSimplex.freshVar st)
      val uVars = Vector.tabulate (m, fn _ => FloatSimplex.freshVar st)
      fun addRow i =
        if i >= m then ()
        else
          let
            val ui = Vector.sub (uVars, i)
            val yi = RealVector.sub (rhs, i)
            val termsPos =
              (~1.0, ui) :: List.tabulate (n, fn j => (RealVector.sub (aFlat, i * n + j), Vector.sub (xVars, j)))
            val termsNeg =
              (~1.0, ui) :: List.tabulate (n, fn j => (~(RealVector.sub (aFlat, i * n + j)), Vector.sub (xVars, j)))
            val _ = FloatSimplex.addConstraint (st, ([(1.0, ui)], 0.0), FloatSimplex.Ge)
            val _ = FloatSimplex.addConstraint (st, (termsPos, ~yi), FloatSimplex.Le)
            val _ = FloatSimplex.addConstraint (st, (termsNeg, yi), FloatSimplex.Le)
          in
            addRow (i + 1)
          end
      val () = addRow 0
      val obj : FloatSimplex.lin = (List.tabulate (m, fn i => (1.0, Vector.sub (uVars, i))), 0.0)
    in
      case FloatSimplex.inf (st, obj) of
        FloatSimplex.Optimal (v, _) => v
      | _ => InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.verifyOptimumL1: LP did not return Optimal")
    end
    handle FloatSimplex.BudgetExceeded msg =>
             InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.verifyOptimumL1: " ^ msg)
         | Domain =>
             InterpError.fail (InterpError.NonFiniteInput, "MinimaxFit.verifyOptimumL1: non-finite LP input")

  fun verifyOptimumLinf {design : Tensor.f64, rhs : RealVector.vector} : real =
    let
      val (m, n, aFlat) = validateDesign ("MinimaxFit.verifyOptimumLinf", design, rhs, InterpLimits.default)
      val st = FloatSimplex.create ()
      val xVars = Vector.tabulate (n, fn _ => FloatSimplex.freshVar st)
      val hVar = FloatSimplex.freshVar st
      val _ = FloatSimplex.addConstraint (st, ([(1.0, hVar)], 0.0), FloatSimplex.Ge)
      fun addRow i =
        if i >= m then ()
        else
          let
            val yi = RealVector.sub (rhs, i)
            val termsPos =
              (~1.0, hVar) :: List.tabulate (n, fn j => (RealVector.sub (aFlat, i * n + j), Vector.sub (xVars, j)))
            val termsNeg =
              (~1.0, hVar) :: List.tabulate (n, fn j => (~(RealVector.sub (aFlat, i * n + j)), Vector.sub (xVars, j)))
            val _ = FloatSimplex.addConstraint (st, (termsPos, ~yi), FloatSimplex.Le)
            val _ = FloatSimplex.addConstraint (st, (termsNeg, yi), FloatSimplex.Le)
          in
            addRow (i + 1)
          end
      val () = addRow 0
    in
      case FloatSimplex.inf (st, ([(1.0, hVar)], 0.0)) of
        FloatSimplex.Optimal (v, _) => v
      | _ => InterpError.fail (InterpError.ConvergenceFailure, "MinimaxFit.verifyOptimumLinf: LP did not return Optimal")
    end
    handle FloatSimplex.BudgetExceeded msg =>
             InterpError.fail (InterpError.LimitExceeded, "MinimaxFit.verifyOptimumLinf: " ^ msg)
         | Domain =>
             InterpError.fail (InterpError.NonFiniteInput, "MinimaxFit.verifyOptimumLinf: non-finite LP input")
end
