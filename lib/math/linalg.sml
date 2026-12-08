(* Dense real linear algebra: partial-pivot LU, SPD Cholesky, Householder QR
   least squares, closed-form 2x2 SVD, and Jacobi symmetric 3x3 eigensolver. *)

(* Implements: LIN_ALG *)
structure LinAlg :> LIN_ALG =
struct
  type mat = {nrows : int, ncols : int, data : real vector}

  exception SingularMatrix of string
  exception DimensionMismatch of string

  fun rows ({nrows, ...} : mat) = nrows
  fun cols ({ncols, ...} : mat) = ncols

  fun sub ({nrows, ncols, data} : mat, i : int, j : int) =
    if i < 0 orelse i >= nrows orelse j < 0 orelse j >= ncols then
      raise Subscript
    else
      Vector.sub (data, i * ncols + j)

  fun tabulate (r : int, c : int, f : int * int -> real) : mat =
    if r < 0 orelse c < 0 then
      raise DimensionMismatch "tabulate: negative matrix dimension"
    else
      {nrows = r,
       ncols = c,
       data = Vector.tabulate (r * c, fn k => f (k div c, k mod c))}

  fun fromRows (rs : real vector vector) : mat =
    let
      val r = Vector.length rs
    in
      if r = 0 then {nrows = 0, ncols = 0, data = Vector.fromList []}
      else
        let
          val c = Vector.length (Vector.sub (rs, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (rs, i)) <> c then
              raise DimensionMismatch "fromRows: ragged rows"
            else check (i + 1)
          val () = check 1
          val data = Vector.tabulate (r * c, fn k =>
            Vector.sub (Vector.sub (rs, k div c), k mod c))
        in
          {nrows = r, ncols = c, data = data}
        end
    end

  fun identity (n : int) : mat =
    if n < 0 then raise DimensionMismatch "identity: negative dimension"
    else tabulate (n, n, fn (i, j) => if i = j then 1.0 else 0.0)

  fun transpose ({nrows, ncols, data} : mat) : mat =
    {nrows = ncols,
     ncols = nrows,
     data = Vector.tabulate (nrows * ncols, fn k =>
       let
         val i = k div nrows
         val j = k mod nrows
       in
         Vector.sub (data, j * ncols + i)
       end)}

  fun matVec ({nrows, ncols, data} : mat, v : real vector) : real vector =
    if Vector.length v <> ncols then
      raise DimensionMismatch "matVec: incompatible dimensions"
    else
      Vector.tabulate (nrows, fn i =>
        let
          val base = i * ncols
          fun loop (j, acc) =
            if j >= ncols then acc
            else loop (j + 1, acc + Vector.sub (data, base + j) * Vector.sub (v, j))
        in
          loop (0, 0.0)
        end)

  fun matMul (a : mat, b : mat) : mat =
    if #ncols a <> #nrows b then
      raise DimensionMismatch "matMul: incompatible dimensions"
    else
      let
        val m = #nrows a
        val k = #ncols a
        val n = #ncols b
        val da = #data a
        val db = #data b
      in
        {nrows = m,
         ncols = n,
         data = Vector.tabulate (m * n, fn idx =>
           let
             val i = idx div n
             val j = idx mod n
             val baseA = i * k
             fun loop (p, acc) =
               if p >= k then acc
               else loop (p + 1, acc + Vector.sub (da, baseA + p) * Vector.sub (db, p * n + j))
           in
             loop (0, 0.0)
           end)}
      end

  fun hypot (x, y) =
    let
      val a = Real.abs x
      val b = Real.abs y
      val hi = Real.max (a, b)
      val lo = Real.min (a, b)
    in
      if Real.== (hi, 0.0) then 0.0
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
    end

  (* ---- Partial-pivot Gaussian elimination (LU) ---- *)

  fun solveLu ({nrows, ncols, data} : mat, b : real vector) : real vector =
    if nrows <> ncols orelse Vector.length b <> nrows then
      raise DimensionMismatch "solveLu: requires square matrix and matching rhs"
    else if nrows = 0 then
      Vector.fromList []
    else
      let
        val n = nrows
        val a = Array.tabulate (n * n, fn k => Vector.sub (data, k))
        val rhs = Array.tabulate (n, fn i => Vector.sub (b, i))
        fun get (i, j) = Array.sub (a, i * n + j)
        fun set (i, j, v) = Array.update (a, i * n + j, v)

        (* Infinity norm for relative singularity check. *)
        fun computeNorm (i, maxRow) =
          if i >= n then maxRow
          else
            let
              fun rowSum (j, s) =
                if j >= n then s
                else
                  let val v = get (i, j)
                  in
                    if not (Real.isFinite v) then
                      raise SingularMatrix "solveLu: non-finite matrix entry"
                    else rowSum (j + 1, s + Real.abs v)
                  end
            in
              computeNorm (i + 1, Real.max (maxRow, rowSum (0, 0.0)))
            end
        val normA = computeNorm (0, 0.0)
        val () =
          if Real.== (normA, 0.0) then
            raise SingularMatrix "solveLu: zero matrix"
          else ()
        val eps = 1.0e~15 * normA

        fun swapRows (r1, r2) =
          if r1 = r2 then ()
          else
            let
              fun swapCols j =
                if j >= n then ()
                else
                  let
                    val t = get (r1, j)
                  in
                    set (r1, j, get (r2, j));
                    set (r2, j, t);
                    swapCols (j + 1)
                  end
              val tr = Array.sub (rhs, r1)
            in
              swapCols 0;
              Array.update (rhs, r1, Array.sub (rhs, r2));
              Array.update (rhs, r2, tr)
            end

        fun elim k =
          if k >= n then ()
          else
            let
              fun findPivot (i, bestRow, bestVal) =
                if i >= n then (bestRow, bestVal)
                else
                  let val v = Real.abs (get (i, k))
                  in
                    if v > bestVal then findPivot (i + 1, i, v)
                    else findPivot (i + 1, bestRow, bestVal)
                  end
              val (pivRow, pivMag) = findPivot (k + 1, k, Real.abs (get (k, k)))
              val () =
                if not (Real.isFinite pivMag) orelse pivMag <= eps then
                  raise SingularMatrix "solveLu: singular or numerically singular matrix"
                else ()
              val () = swapRows (k, pivRow)
              val piv = get (k, k)
              fun elimRows i =
                if i >= n then ()
                else
                  let
                    val factor = get (i, k) / piv
                    val () = set (i, k, 0.0)
                    fun updateRow j =
                      if j >= n then ()
                      else (set (i, j, get (i, j) - factor * get (k, j)); updateRow (j + 1))
                  in
                    updateRow (k + 1);
                    Array.update (rhs, i, Array.sub (rhs, i) - factor * Array.sub (rhs, k));
                    elimRows (i + 1)
                  end
            in
              elimRows (k + 1);
              elim (k + 1)
            end

        val () = elim 0
        val x = Array.array (n, 0.0)
        fun backSub i =
          if i < 0 then ()
          else
            let
              fun dot (j, acc) =
                if j >= n then acc
                else dot (j + 1, acc + get (i, j) * Array.sub (x, j))
              val diag = get (i, i)
              val xi = (Array.sub (rhs, i) - dot (i + 1, 0.0)) / diag
            in
              if not (Real.isFinite xi) then
                raise SingularMatrix "solveLu: non-finite solution"
              else (Array.update (x, i, xi); backSub (i - 1))
            end
        val () = backSub (n - 1)
      in
        Array.vector x
      end

  (* ---- SPD Cholesky solver ---- *)

  fun solveCholesky ({nrows, ncols, data} : mat, b : real vector) : real vector =
    if nrows <> ncols orelse Vector.length b <> nrows then
      raise DimensionMismatch "solveCholesky: requires square matrix and matching rhs"
    else if nrows = 0 then
      Vector.fromList []
    else
      let
        val n = nrows
        fun aSub (i, j) = Vector.sub (data, i * n + j)
        (* Check symmetry *)
        fun checkSym i =
          if i >= n then ()
          else
            let
              fun inner j =
                if j >= n then ()
                else
                  let
                    val aij = aSub (i, j)
                    val aji = aSub (j, i)
                    val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                  in
                    if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                      raise SingularMatrix "solveCholesky: non-finite entry"
                    else if Real.abs (aij - aji) > 1.0e~10 * scale then
                      raise SingularMatrix "solveCholesky: matrix is not symmetric"
                    else inner (j + 1)
                  end
            in
              inner (i + 1);
              checkSym (i + 1)
            end
        val () = checkSym 0

        val lArr = Array.array (n * n, 0.0)
        fun lGet (i, j) = Array.sub (lArr, i * n + j)
        fun lSet (i, j, v) = Array.update (lArr, i * n + j, v)

        fun factorRow i =
          if i >= n then ()
          else
            let
              fun factorCol j =
                if j > i then ()
                else
                  let
                    fun sumK (k, acc) =
                      if k >= j then acc
                      else sumK (k + 1, acc + lGet (i, k) * lGet (j, k))
                    val s = aSub (i, j) - sumK (0, 0.0)
                  in
                    if i = j then
                      if not (Real.isFinite s) orelse s <= 0.0 then
                        raise SingularMatrix "solveCholesky: matrix is not positive definite"
                      else (lSet (i, i, Math.sqrt s); factorCol (j + 1))
                    else
                      (lSet (i, j, s / lGet (j, j)); factorCol (j + 1))
                  end
            in
              factorCol 0;
              factorRow (i + 1)
            end
        val () = factorRow 0

        (* Forward solve L y = b *)
        val y = Array.array (n, 0.0)
        fun fwd i =
          if i >= n then ()
          else
            let
              fun dot (j, acc) =
                if j >= i then acc
                else dot (j + 1, acc + lGet (i, j) * Array.sub (y, j))
            in
              Array.update (y, i, (Vector.sub (b, i) - dot (0, 0.0)) / lGet (i, i));
              fwd (i + 1)
            end
        val () = fwd 0

        (* Backward solve L^T x = y *)
        val x = Array.array (n, 0.0)
        fun bwd i =
          if i < 0 then ()
          else
            let
              fun dot (j, acc) =
                if j >= n then acc
                else dot (j + 1, acc + lGet (j, i) * Array.sub (x, j))
            in
              Array.update (x, i, (Array.sub (y, i) - dot (i + 1, 0.0)) / lGet (i, i));
              bwd (i - 1)
            end
        val () = bwd (n - 1)
      in
        Array.vector x
      end

  (* ---- Householder QR least squares ---- *)

  fun leastSquaresQr (aMat as {nrows, ncols, data} : mat, b : real vector) =
    if ncols <= 0 orelse nrows < ncols orelse Vector.length b <> nrows then
      raise DimensionMismatch "leastSquaresQr: requires m >= n >= 1 and matching rhs"
    else
      let
        val m = nrows
        val n = ncols
        val rArr = Array.tabulate (m * n, fn k => Vector.sub (data, k))
        val qtB = Array.tabulate (m, fn i => Vector.sub (b, i))
        fun rGet (i, j) = Array.sub (rArr, i * n + j)
        fun rSet (i, j, v) = Array.update (rArr, i * n + j, v)

        (* Overflow-safe subcolumn 2-norm *)
        fun colSubNorm (k, col) =
          let
            fun maxAbs (i, mx) =
              if i >= m then mx
              else
                let val v = Real.abs (rGet (i, col))
                in
                  if not (Real.isFinite v) then
                    raise SingularMatrix "leastSquaresQr: non-finite matrix entry"
                  else maxAbs (i + 1, Real.max (mx, v))
                end
            val scale = maxAbs (k, 0.0)
          in
            if Real.== (scale, 0.0) then 0.0
            else
              let
                fun sumSq (i, acc) =
                  if i >= m then acc
                  else
                    let val u = rGet (i, col) / scale
                    in sumSq (i + 1, acc + u * u) end
              in
                scale * Math.sqrt (sumSq (k, 0.0))
              end
          end

        fun maxColNormInit (j, mx) =
          if j >= n then mx
          else maxColNormInit (j + 1, Real.max (mx, colSubNorm (0, j)))
        val normScale = maxColNormInit (0, 0.0)
        val () =
          if Real.== (normScale, 0.0) then
            raise SingularMatrix "leastSquaresQr: zero design matrix"
          else ()
        val rankTol = 1.0e~14 * normScale

        val vBuf = Array.array (m, 0.0)

        fun qrStep k =
          if k >= n then ()
          else
            let
              val sigma = colSubNorm (k, k)
              val () =
                if sigma <= rankTol orelse not (Real.isFinite sigma) then
                  raise SingularMatrix "leastSquaresQr: rank-deficient design matrix"
                else ()
              val rkk = rGet (k, k)
              val alpha = if rkk >= 0.0 then ~sigma else sigma
              val vk = rkk - alpha
              val () = Array.update (vBuf, k, vk)
              fun fillV (i, vSq) =
                if i >= m then vSq
                else
                  let val vi = rGet (i, k)
                  in
                    Array.update (vBuf, i, vi);
                    fillV (i + 1, vSq + vi * vi)
                  end
              val vNormSq = fillV (k + 1, vk * vk)
              val tau = 2.0 / vNormSq
              (* Zero subdiagonal column k and set diagonal to alpha *)
              val () = rSet (k, k, alpha)
              fun zeroCol i =
                if i >= m then ()
                else (rSet (i, k, 0.0); zeroCol (i + 1))
              val () = zeroCol (k + 1)
              (* Apply reflector to remaining columns j = k+1 .. n-1 *)
              fun applyCols j =
                if j >= n then ()
                else
                  let
                    fun dot (i, acc) =
                      if i >= m then acc
                      else dot (i + 1, acc + Array.sub (vBuf, i) * rGet (i, j))
                    val s = tau * dot (k, 0.0)
                    fun upd i =
                      if i >= m then ()
                      else
                        (rSet (i, j, rGet (i, j) - s * Array.sub (vBuf, i));
                         upd (i + 1))
                  in
                    upd k;
                    applyCols (j + 1)
                  end
              val () = applyCols (k + 1)
              (* Apply reflector to qtB *)
              fun dotB (i, acc) =
                if i >= m then acc
                else dotB (i + 1, acc + Array.sub (vBuf, i) * Array.sub (qtB, i))
              val sb = tau * dotB (k, 0.0)
              fun updB i =
                if i >= m then ()
                else
                  (Array.update (qtB, i, Array.sub (qtB, i) - sb * Array.sub (vBuf, i));
                   updB (i + 1))
              val () = updB k
            in
              qrStep (k + 1)
            end

        val () = qrStep 0

        (* Extract upper n x n R and back-substitute *)
        val rMat : mat =
          tabulate (n, n, fn (i, j) => if j < i then 0.0 else rGet (i, j))
        val cArr = Array.array (n, 0.0)
        fun backSub i =
          if i < 0 then ()
          else
            let
              fun dot (j, acc) =
                if j >= n then acc
                else dot (j + 1, acc + rGet (i, j) * Array.sub (cArr, j))
              val diag = rGet (i, i)
              val () =
                if Real.abs diag <= rankTol orelse not (Real.isFinite diag) then
                  raise SingularMatrix "leastSquaresQr: singular R factor"
                else ()
            in
              Array.update (cArr, i, (Array.sub (qtB, i) - dot (i + 1, 0.0)) / diag);
              backSub (i - 1)
            end
        val () = backSub (n - 1)
        val coeffs = Array.vector cArr
        val fitted = matVec (aMat, coeffs)
        val residuals = Vector.tabulate (m, fn i => Vector.sub (b, i) - Vector.sub (fitted, i))
        val rss = Vector.foldl (fn (r, acc) => acc + r * r) 0.0 residuals
      in
        {coeffs = coeffs, residuals = residuals, rss = rss, rMatrix = rMat}
      end

  (* ---- Exact closed-form 2x2 SVD ---- *)

  fun svd2x2 (a : real, b : real, c : real, d : real) =
    let
      val e = 0.5 * (a + d)
      val f = 0.5 * (a - d)
      val g = 0.5 * (c + b)
      val h = 0.5 * (c - b)
      val q = hypot (e, h)
      val r = hypot (f, g)
      val s1 = q + r
      val s2 = Real.abs (q - r)
      val a1 = Math.atan2 (g, f)
      val a2 = Math.atan2 (h, e)
      val theta = 0.5 * (a1 - a2)
      val phi = 0.5 * (a1 + a2)
      val cp = Math.cos phi
      val sp = Math.sin phi
      val ct = Math.cos theta
      val st = Math.sin theta
      val sgn = if q >= r then 1.0 else ~1.0
    in
      {u = (cp, ~sp * sgn, sp, cp * sgn),
       s1 = s1,
       s2 = s2,
       vt = (ct, st, ~st, ct)}
    end

  (* ---- Cyclic Jacobi symmetric 3x3 eigensolver ---- *)

  fun symEigen3x3 ({nrows, ncols, data} : mat) =
    if nrows <> 3 orelse ncols <> 3 then
      raise DimensionMismatch "symEigen3x3: requires 3x3 matrix"
    else
      let
        fun raw (i, j) = Vector.sub (data, i * 3 + j)
        (* Validate finite & symmetric *)
        val () =
          let
            fun chk i =
              if i >= 3 then ()
              else
                let
                  fun inner j =
                    if j >= 3 then ()
                    else
                      let
                        val aij = raw (i, j)
                        val aji = raw (j, i)
                        val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                      in
                        if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                          raise SingularMatrix "symEigen3x3: non-finite entry"
                        else if Real.abs (aij - aji) > 1.0e~9 * scale then
                          raise SingularMatrix "symEigen3x3: matrix is not symmetric"
                        else inner (j + 1)
                      end
                in
                  inner 0;
                  chk (i + 1)
                end
          in
            chk 0
          end

        val a = Array.tabulate (9, fn k =>
          let
            val i = k div 3
            val j = k mod 3
          in
            0.5 * (raw (i, j) + raw (j, i))
          end)
        val v = Array.tabulate (9, fn k =>
          if (k div 3) = (k mod 3) then 1.0 else 0.0)
        fun aGet (i, j) = Array.sub (a, i * 3 + j)
        fun aSet (i, j, x) = Array.update (a, i * 3 + j, x)
        fun vGet (i, j) = Array.sub (v, i * 3 + j)
        fun vSet (i, j, x) = Array.update (v, i * 3 + j, x)

        fun rotate (p, q) =
          let
            val apq = aGet (p, q)
            val app = aGet (p, p)
            val aqq = aGet (q, q)
            val thresh = 1.0e~15 * (Real.abs app + Real.abs aqq)
          in
            if Real.abs apq <= thresh orelse Real.== (apq, 0.0) then ()
            else
              let
                val tau = (aqq - app) / (2.0 * apq)
                val t =
                  (if tau >= 0.0 then 1.0 else ~1.0)
                  / (Real.abs tau + Math.sqrt (1.0 + tau * tau))
                val c = 1.0 / Math.sqrt (1.0 + t * t)
                val s = t * c
                val r = 3 - p - q
                val arp = aGet (r, p)
                val arq = aGet (r, q)
                val arp' = c * arp - s * arq
                val arq' = s * arp + c * arq
              in
                aSet (p, p, app - t * apq);
                aSet (q, q, aqq + t * apq);
                aSet (p, q, 0.0);
                aSet (q, p, 0.0);
                aSet (r, p, arp');
                aSet (p, r, arp');
                aSet (r, q, arq');
                aSet (q, r, arq');
                let
                  fun updV i =
                    if i >= 3 then ()
                    else
                      let
                        val vip = vGet (i, p)
                        val viq = vGet (i, q)
                      in
                        vSet (i, p, c * vip - s * viq);
                        vSet (i, q, s * vip + c * viq);
                        updV (i + 1)
                      end
                in
                  updV 0
                end
              end
          end

        fun sweep iter =
          if iter >= 60 then ()
          else
            let
              val off = Real.abs (aGet (0, 1)) + Real.abs (aGet (0, 2)) + Real.abs (aGet (1, 2))
              val diag = Real.abs (aGet (0, 0)) + Real.abs (aGet (1, 1)) + Real.abs (aGet (2, 2))
            in
              if off <= 1.0e~15 * Real.max (1.0, diag) then ()
              else
                (rotate (0, 1);
                 rotate (0, 2);
                 rotate (1, 2);
                 sweep (iter + 1))
            end
        val () = sweep 0

        (* Sort eigenvalues ascending and reorder eigenvector columns *)
        val evals = Array.fromList [aGet (0, 0), aGet (1, 1), aGet (2, 2)]
        val order = Array.fromList [0, 1, 2]
        fun cmpSwap (i, j) =
          let
            val oi = Array.sub (order, i)
            val oj = Array.sub (order, j)
          in
            if Array.sub (evals, oi) > Array.sub (evals, oj) then
              (Array.update (order, i, oj); Array.update (order, j, oi))
            else ()
          end
        val () = (cmpSwap (0, 1); cmpSwap (1, 2); cmpSwap (0, 1))
        val vals = Vector.tabulate (3, fn k => Array.sub (evals, Array.sub (order, k)))
        val vecs = tabulate (3, 3, fn (i, j) => vGet (i, Array.sub (order, j)))
      in
        {values = vals, vectors = vecs}
      end
end
