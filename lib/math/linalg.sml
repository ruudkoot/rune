(* Dense real linear algebra: partial-pivot LU, SPD Cholesky, Householder QR,
   closed-form 2x2 SVD, general cyclic Jacobi symmetric eigensolver, PSD lower
   factorization, and Thomas tridiagonal solver. *)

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

  (* ---- SPD Cholesky factor and solver ---- *)

  fun choleskyFactor ({nrows, ncols, data} : mat) : mat =
    if nrows <> ncols then
      raise DimensionMismatch "choleskyFactor: requires square matrix"
    else if nrows = 0 then
      {nrows = 0, ncols = 0, data = Vector.fromList []}
    else
      let
        val n = nrows
        fun aSub (i, j) = Vector.sub (data, i * n + j)
        fun checkSym i =
          if i >= n then ()
          else
            let
              val aii = aSub (i, i)
              val () =
                if not (Real.isFinite aii) then
                  raise SingularMatrix "choleskyFactor: non-finite entry"
                else ()
              fun inner j =
                if j >= n then ()
                else
                  let
                    val aij = aSub (i, j)
                    val aji = aSub (j, i)
                    val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                  in
                    if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                      raise SingularMatrix "choleskyFactor: non-finite entry"
                    else if Real.abs (aij - aji) > 1.0e~10 * scale then
                      raise SingularMatrix "choleskyFactor: matrix is not symmetric"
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
                        raise SingularMatrix "choleskyFactor: matrix is not positive definite"
                      else (lSet (i, i, Math.sqrt s); factorCol (j + 1))
                    else
                      (lSet (i, j, s / lGet (j, j)); factorCol (j + 1))
                  end
            in
              factorCol 0;
              factorRow (i + 1)
            end
        val () = factorRow 0
      in
        {nrows = n, ncols = n, data = Array.vector lArr}
      end

  fun solveCholesky (aMat as {nrows, ncols, ...} : mat, b : real vector) : real vector =
    if nrows <> ncols orelse Vector.length b <> nrows then
      raise DimensionMismatch "solveCholesky: requires square matrix and matching rhs"
    else if nrows = 0 then
      Vector.fromList []
    else
      let
        val n = nrows
        val {data = lData, ...} = choleskyFactor aMat
        fun lGet (i, j) = Vector.sub (lData, i * n + j)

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

  (* ---- Thin Householder QR factorization ---- *)

  fun qrFactor ({nrows, ncols, data} : mat) : {q : mat, r : mat} =
    if nrows < ncols then
      raise DimensionMismatch "qrFactor: requires rows >= cols"
    else if ncols = 0 then
      {q = {nrows = nrows, ncols = 0, data = Vector.fromList []},
       r = {nrows = 0, ncols = 0, data = Vector.fromList []}}
    else
      let
        val m = nrows
        val n = ncols
        val total = m * n
        val () =
          let
            fun chk k =
              if k >= total then ()
              else if not (Real.isFinite (Vector.sub (data, k))) then
                raise SingularMatrix "qrFactor: non-finite matrix entry"
              else chk (k + 1)
          in chk 0 end

        val rArr = Array.tabulate (total, fn k => Vector.sub (data, k))
        fun rGet (i, j) = Array.sub (rArr, i * n + j)
        fun rSet (i, j, v) = Array.update (rArr, i * n + j, v)

        (* Store reflector vectors v_k (length m - k) and scales tau_k for backward Q accumulation. *)
        val vs : real vector array = Array.array (n, Vector.fromList [])
        val taus : real array = Array.array (n, 0.0)

        fun qrStep k =
          if k >= n then ()
          else
            let
              fun maxAbs (i, mx) =
                if i >= m then mx
                else maxAbs (i + 1, Real.max (mx, Real.abs (rGet (i, k))))
              val scale = maxAbs (k, 0.0)
            in
              if scale <= 1.0e~300 then
                let
                  fun zeroCol i =
                    if i >= m then ()
                    else (rSet (i, k, 0.0); zeroCol (i + 1))
                in
                  zeroCol (k + 1);
                  qrStep (k + 1)
                end
              else
                let
                  fun sumSq (i, acc) =
                    if i >= m then acc
                    else
                      let val u = rGet (i, k) / scale
                      in sumSq (i + 1, acc + u * u) end
                  val sigma = scale * Math.sqrt (sumSq (k, 0.0))
                  val rkk = rGet (k, k)
                  val alpha = if rkk >= 0.0 then ~sigma else sigma
                  val vk0 = rkk - alpha
                  val len = m - k
                  val vVec = Vector.tabulate (len, fn idx =>
                    if idx = 0 then vk0 else rGet (k + idx, k))
                  fun vNormSq (idx, acc) =
                    if idx >= len then acc
                    else
                      let val u = Vector.sub (vVec, idx) / scale
                      in vNormSq (idx + 1, acc + u * u) end
                  val vSq = scale * scale * vNormSq (0, 0.0)
                in
                  if vSq <= 1.0e~300 then
                    qrStep (k + 1)
                  else
                    let
                      val tau = 2.0 / vSq
                      val () = Array.update (vs, k, vVec)
                      val () = Array.update (taus, k, tau)
                      val () = rSet (k, k, alpha)
                      fun zeroCol i =
                        if i >= m then ()
                        else (rSet (i, k, 0.0); zeroCol (i + 1))
                      val () = zeroCol (k + 1)
                      fun applyCols j =
                        if j >= n then ()
                        else
                          let
                            fun dot (idx, acc) =
                              if idx >= len then acc
                              else dot (idx + 1, acc + Vector.sub (vVec, idx) * rGet (k + idx, j))
                            val s = tau * dot (0, 0.0)
                            fun upd idx =
                              if idx >= len then ()
                              else
                                (rSet (k + idx, j, rGet (k + idx, j) - s * Vector.sub (vVec, idx));
                                 upd (idx + 1))
                          in
                            upd 0;
                            applyCols (j + 1)
                          end
                      val () = applyCols (k + 1)
                    in
                      qrStep (k + 1)
                    end
                end
            end

        val () = qrStep 0

        (* Accumulate thin Q (m x n) backward from H_0 * H_1 * ... * H_{n-1} * I_{m x n}. *)
        val qArr = Array.tabulate (total, fn idx =>
          if idx div n = idx mod n then 1.0 else 0.0)
        fun qGet (i, j) = Array.sub (qArr, i * n + j)
        fun qSet (i, j, v) = Array.update (qArr, i * n + j, v)

        fun accumQ k =
          if k < 0 then ()
          else
            let
              val tau = Array.sub (taus, k)
            in
              if tau <= 0.0 then accumQ (k - 1)
              else
                let
                  val vVec = Array.sub (vs, k)
                  val len = Vector.length vVec
                  fun applyQCol j =
                    if j >= n then ()
                    else
                      let
                        fun dot (idx, acc) =
                          if idx >= len then acc
                          else dot (idx + 1, acc + Vector.sub (vVec, idx) * qGet (k + idx, j))
                        val s = tau * dot (0, 0.0)
                        fun upd idx =
                          if idx >= len then ()
                          else
                            (qSet (k + idx, j, qGet (k + idx, j) - s * Vector.sub (vVec, idx));
                             upd (idx + 1))
                      in
                        upd 0;
                        applyQCol (j + 1)
                      end
                in
                  applyQCol k;
                  accumQ (k - 1)
                end
            end
        val () = accumQ (n - 1)

        val qMat : mat = {nrows = m, ncols = n, data = Array.vector qArr}
        val rMat : mat = tabulate (n, n, fn (i, j) => if j < i then 0.0 else rGet (i, j))
      in
        {q = qMat, r = rMat}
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

  (* ---- General cyclic Jacobi symmetric n x n eigensolver ---- *)

  fun symEigen ({nrows, ncols, data} : mat) =
    if nrows <> ncols then
      raise DimensionMismatch "symEigen: requires square matrix"
    else if nrows = 0 then
      {values = Vector.fromList [], vectors = identity 0}
    else
      let
        val n = nrows
        fun raw (i, j) = Vector.sub (data, i * n + j)
        val () =
          let
            fun chk i =
              if i >= n then ()
              else
                let
                  val aii = raw (i, i)
                  val () =
                    if not (Real.isFinite aii) then
                      raise SingularMatrix "symEigen: non-finite entry"
                    else ()
                  fun inner j =
                    if j >= n then ()
                    else
                      let
                        val aij = raw (i, j)
                        val aji = raw (j, i)
                        val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                      in
                        if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                          raise SingularMatrix "symEigen: non-finite entry"
                        else if Real.abs (aij - aji) > 1.0e~9 * scale then
                          raise SingularMatrix "symEigen: matrix is not symmetric"
                        else inner (j + 1)
                      end
                in
                  inner (i + 1);
                  chk (i + 1)
                end
          in
            chk 0
          end
      in
        if n = 1 then
          {values = Vector.fromList [raw (0, 0)], vectors = identity 1}
        else
          let
            val a = Array.tabulate (n * n, fn k =>
              let
                val i = k div n
                val j = k mod n
              in
                0.5 * (raw (i, j) + raw (j, i))
              end)
            val v = Array.tabulate (n * n, fn k =>
              if (k div n) = (k mod n) then 1.0 else 0.0)
            fun aGet (i, j) = Array.sub (a, i * n + j)
            fun aSet (i, j, x) = Array.update (a, i * n + j, x)
            fun vGet (i, j) = Array.sub (v, i * n + j)
            fun vSet (i, j, x) = Array.update (v, i * n + j, x)

            fun scanStats () =
              let
                fun go (p, q, maxOff, maxDiag) =
                  if p >= n then (maxOff, maxDiag)
                  else if q >= n then go (p + 1, p + 2, maxOff, maxDiag)
                  else
                    let
                      val md = if q = p + 1 then Real.max (maxDiag, Real.abs (aGet (p, p))) else maxDiag
                      val mo = Real.max (maxOff, Real.abs (aGet (p, q)))
                    in
                      go (p, q + 1, mo, md)
                    end
                val (mo, md0) = go (0, 1, 0.0, 0.0)
              in
                (mo, Real.max (md0, Real.abs (aGet (n - 1, n - 1))))
              end

            fun rotatePair (p : int, q : int) =
              let
                val apq = aGet (p, q)
                val app = aGet (p, p)
                val aqq = aGet (q, q)
                val scale = Real.max (1.0, Real.abs app + Real.abs aqq)
              in
                if Real.abs apq <= 1.0e~16 * scale orelse Real.== (apq, 0.0) then ()
                else
                  let
                    val diff = aqq - app
                    val t =
                      if Real.abs apq < 1.0e~100 * Real.abs diff then
                        apq / diff
                      else
                        let
                          val theta = 0.5 * diff / apq
                          val tMag = 1.0 / (Real.abs theta + Math.sqrt (1.0 + theta * theta))
                        in
                          if theta < 0.0 then ~tMag else tMag
                        end
                    val c = 1.0 / Math.sqrt (1.0 + t * t)
                    val s = t * c
                    val tau = s / (1.0 + c)
                    val h = t * apq
                    val () = aSet (p, p, app - h)
                    val () = aSet (q, q, aqq + h)
                    val () = aSet (p, q, 0.0)
                    val () = aSet (q, p, 0.0)
                    fun updA r =
                      if r >= n then ()
                      else if r = p orelse r = q then updA (r + 1)
                      else
                        let
                          val g = aGet (r, p)
                          val hh = aGet (r, q)
                          val np = g - s * (hh + g * tau)
                          val nq = hh + s * (g - hh * tau)
                        in
                          aSet (r, p, np);
                          aSet (p, r, np);
                          aSet (r, q, nq);
                          aSet (q, r, nq);
                          updA (r + 1)
                        end
                    fun updV r =
                      if r >= n then ()
                      else
                        let
                          val g = vGet (r, p)
                          val hh = vGet (r, q)
                        in
                          vSet (r, p, g - s * (hh + g * tau));
                          vSet (r, q, hh + s * (g - hh * tau));
                          updV (r + 1)
                        end
                  in
                    updA 0;
                    updV 0
                  end
              end

            fun doSweep (p, q) =
              if p >= n - 1 then ()
              else if q >= n then doSweep (p + 1, p + 2)
              else (rotatePair (p, q); doSweep (p, q + 1))

            fun loop sweep =
              if sweep >= 120 then ()
              else
                let
                  val (maxOff, maxDiag) = scanStats ()
                in
                  if maxOff <= 1.0e~15 * Real.max (1.0, maxDiag) then ()
                  else (doSweep (0, 1); loop (sweep + 1))
                end
            val () = loop 0

            val evals = Vector.tabulate (n, fn i => aGet (i, i))
            val order = Array.tabulate (n, fn i => i)
            val () = ArraySort.sort (fn (i, j) =>
              Real.compare (Vector.sub (evals, i), Vector.sub (evals, j))) order
            val vals = Vector.tabulate (n, fn k => Vector.sub (evals, Array.sub (order, k)))
            val vecs = tabulate (n, n, fn (i, j) => vGet (i, Array.sub (order, j)))
          in
            {values = vals, vectors = vecs}
          end
      end

  (* ---- PSD lower-triangular factor (Cholesky with Spectral-QR fallback) ---- *)

  fun psdLowerFactor (m as {nrows, ncols, data} : mat) : mat =
    if nrows <> ncols then
      raise DimensionMismatch "psdLowerFactor: requires square matrix"
    else if nrows = 0 then
      identity 0
    else
      let
        val n = nrows
        fun raw (i, j) = Vector.sub (data, i * n + j)
        val () =
          let
            fun chk i =
              if i >= n then ()
              else
                let
                  val aii = raw (i, i)
                  val () =
                    if not (Real.isFinite aii) then
                      raise SingularMatrix "psdLowerFactor: non-finite entry"
                    else ()
                  fun inner j =
                    if j >= n then ()
                    else
                      let
                        val aij = raw (i, j)
                        val aji = raw (j, i)
                        val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                      in
                        if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                          raise SingularMatrix "psdLowerFactor: non-finite entry"
                        else if Real.abs (aij - aji) > 1.0e~9 * scale then
                          raise SingularMatrix "psdLowerFactor: matrix is not symmetric"
                        else inner (j + 1)
                      end
                in
                  inner (i + 1);
                  chk (i + 1)
                end
          in
            chk 0
          end
      in
        if n = 1 then
          tabulate (1, 1, fn _ => Math.sqrt (Real.max (0.0, raw (0, 0))))
        else
          let
            fun sGet (i, j) = 0.5 * (raw (i, j) + raw (j, i))
            fun maxDiagLoop (i, mx) =
              if i >= n then mx
              else maxDiagLoop (i + 1, Real.max (mx, Real.abs (raw (i, i))))
            val diagScale = Real.max (1.0, maxDiagLoop (0, 0.0))

            (* 1. Fast path: standard Cholesky for strictly positive-definite matrices. *)
            val lArr : real array = Array.array (n * n, 0.0)
            fun lGet (i, j) = Array.sub (lArr, i * n + j)
            fun lSet (i, j, x) = Array.update (lArr, i * n + j, x)

            fun tryCholRow i =
              if i >= n then true
              else
                let
                  fun colLoop j =
                    if j >= i then true
                    else
                      let
                        fun dot (k, acc) =
                          if k >= j then acc
                          else dot (k + 1, acc + lGet (i, k) * lGet (j, k))
                        val ljj = lGet (j, j)
                      in
                        if ljj <= 1.0e~12 * Math.sqrt diagScale then false
                        else (lSet (i, j, (sGet (i, j) - dot (0, 0.0)) / ljj); colLoop (j + 1))
                      end
                in
                  if not (colLoop 0) then false
                  else
                    let
                      fun diagDot (k, acc) =
                        if k >= i then acc
                        else
                          let val v = lGet (i, k)
                          in diagDot (k + 1, acc + v * v) end
                      val d = sGet (i, i) - diagDot (0, 0.0)
                    in
                      if not (Real.isFinite d) orelse d <= 1.0e~13 * diagScale then false
                      else (lSet (i, i, Math.sqrt d); tryCholRow (i + 1))
                    end
                end

            fun reconMaxErr () : real =
              let
                fun go (i, j, best) =
                  if i >= n then best
                  else if j >= n then go (i + 1, 0, best)
                  else
                    let
                      val kMax = Int.min (i, j)
                      fun dot (k, acc) =
                        if k > kMax then acc
                        else dot (k + 1, acc + lGet (i, k) * lGet (j, k))
                      val err = Real.abs (dot (0, 0.0) - sGet (i, j))
                    in
                      go (i, j + 1, Real.max (best, err))
                    end
              in
                go (0, 0, 0.0)
              end

            val fastOk = tryCholRow 0 andalso reconMaxErr () < 1.0e~13 * diagScale
          in
            if fastOk then
              {nrows = n, ncols = n, data = Array.vector lArr}
            else
              (* 2. Exact Spectral-QR lower-triangular factor:
                    B = V * diag(sqrt(max(lambda, 0))), QR(B^T) = Q * R, L = (D * R)^T. *)
              let
                val {values = vals, vectors = vMat} = symEigen m
                val bt = tabulate (n, n, fn (k, j) =>
                  Math.sqrt (Real.max (0.0, Vector.sub (vals, k))) * sub (vMat, j, k))
                val {r = rMat, ...} = qrFactor bt
                val rowSign = Vector.tabulate (n, fn i =>
                  if sub (rMat, i, i) < 0.0 then ~1.0 else 1.0)
              in
                tabulate (n, n, fn (i, j) =>
                  if j <= i then Vector.sub (rowSign, j) * sub (rMat, j, i)
                  else 0.0)
              end
          end
      end

  (* ---- O(n) Thomas tridiagonal linear solver ---- *)

  fun solveTridiagonal {lower : real vector, diag : real vector, upper : real vector, rhs : real vector} : real vector =
    let
      val n = Vector.length diag
      val expectedOff = if n <= 1 then 0 else n - 1
      val () =
        if Vector.length rhs <> n
           orelse Vector.length lower <> expectedOff
           orelse Vector.length upper <> expectedOff then
          raise DimensionMismatch "solveTridiagonal: expected length n for diag/rhs and max(0, n - 1) for lower/upper"
        else ()
    in
      if n = 0 then Vector.fromList []
      else
        let
          val cPrime = Array.array (n, 0.0)
          val dPrime = Array.array (n, 0.0)
          val x = Array.array (n, 0.0)
          val d0 = Vector.sub (diag, 0)
          val r0 = Vector.sub (rhs, 0)
          val () =
            if Real.== (d0, 0.0) orelse not (Real.isFinite d0) orelse not (Real.isFinite r0) then
              raise SingularMatrix "solveTridiagonal: singular or non-finite pivot"
            else ()
          val () =
            if n > 1 then
              let val u0 = Vector.sub (upper, 0)
              in
                if not (Real.isFinite u0) then
                  raise SingularMatrix "solveTridiagonal: non-finite upper diagonal"
                else Array.update (cPrime, 0, u0 / d0)
              end
            else ()
          val () = Array.update (dPrime, 0, r0 / d0)
          fun fwd i =
            if i >= n then ()
            else
              let
                val li = Vector.sub (lower, i - 1)
                val di = Vector.sub (diag, i)
                val ri = Vector.sub (rhs, i)
                val denom = di - li * Array.sub (cPrime, i - 1)
                val () =
                  if Real.== (denom, 0.0) orelse not (Real.isFinite denom) orelse not (Real.isFinite ri) then
                    raise SingularMatrix "solveTridiagonal: singular or non-finite pivot"
                  else ()
              in
                if i < n - 1 then
                  let val ui = Vector.sub (upper, i)
                  in
                    if not (Real.isFinite ui) then
                      raise SingularMatrix "solveTridiagonal: non-finite upper diagonal"
                    else Array.update (cPrime, i, ui / denom)
                  end
                else ();
                Array.update (dPrime, i, (ri - li * Array.sub (dPrime, i - 1)) / denom);
                fwd (i + 1)
              end
          val () = fwd 1
          val xn = Array.sub (dPrime, n - 1)
          val () =
            if not (Real.isFinite xn) then
              raise SingularMatrix "solveTridiagonal: non-finite solution"
            else Array.update (x, n - 1, xn)
          fun bwd i =
            if i < 0 then ()
            else
              let
                val xi = Array.sub (dPrime, i) - Array.sub (cPrime, i) * Array.sub (x, i + 1)
              in
                if not (Real.isFinite xi) then
                  raise SingularMatrix "solveTridiagonal: non-finite solution"
                else (Array.update (x, i, xi); bwd (i - 1))
              end
          val () = bwd (n - 2)
        in
          Array.vector x
        end
    end
end
