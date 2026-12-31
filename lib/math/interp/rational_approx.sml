(* Floating-point rational approximation: Gonnet-Guttel-Trefethen SVD-stabilized
   Robust Pade approximants (immune to Froissart doublets) and Nakatsukasa-Sete-
   Trefethen real and complex AAA barycentric rational approximants with exact
   pole, residue, and zero extraction.

   Implements: RATIONAL_APPROX *)
structure RationalApprox :> RATIONAL_APPROX =
struct
  datatype repr_kind =
      ReprPade
    | ReprAaa

  datatype real_repr =
      PadeRepr of {
        num : RealVector.vector,
        den : RealVector.vector
      }
    | AaaRepr of {
        nodes : RealVector.vector,
        values : RealVector.vector,
        weights : RealVector.vector,
        maxErr : real
      }

  datatype complex_repr =
      CPadeRepr of {
        num : Complex.t vector,
        den : Complex.t vector
      }
    | CAaaRepr of {
        nodes : Complex.t vector,
        values : Complex.t vector,
        weights : Complex.t vector,
        maxErr : real
      }

  type t = real_repr
  type complex_t = complex_repr

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in lim end

  fun trimPoly (v : RealVector.vector, tol : real) : RealVector.vector =
    let
      fun findLast i =
        if i <= 0 then 0
        else if Real.abs (RealVector.sub (v, i)) > tol then i
        else findLast (i - 1)
      val last = findLast (RealVector.length v - 1)
    in
      RealVector.tabulate (last + 1, fn i => RealVector.sub (v, i))
    end

  (* ---- SVD-Stabilized Robust Pade (Gonnet-Guttel-Trefethen 2013, `e02ra`) ---- *)

  fun pade {coeffs : RealVector.vector, numDeg : int, denDeg : int,
            tol : real option, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val () =
        if numDeg < 0 orelse denDeg < 0 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.pade: numDeg and denDeg must be non-negative")
        else if numDeg > #maxDegree lim orelse denDeg > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "RationalApprox.pade: degree exceeds maxDegree")
        else if RealVector.length coeffs < numDeg + denDeg + 1 then
          InterpError.fail (InterpError.InsufficientData,
            "RationalApprox.pade: need at least numDeg + denDeg + 1 Taylor coefficients")
        else if RealVector.all Real.isFinite coeffs then ()
        else InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.pade: non-finite Taylor coefficient")
      val effTol = Option.getOpt (tol, 1.0e~14)
      val () =
        if not (Real.isFinite effTol) orelse effTol < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.pade: tol must be finite and non-negative")
        else ()

      val len = numDeg + denDeg + 1
      val cMax =
        let
          fun lp (i, mx) = if i >= len then mx else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (coeffs, i))))
        in lp (0, 0.0) end
    in
      if Real.== (cMax, 0.0) then
        PadeRepr {num = RealVector.fromList [0.0], den = RealVector.fromList [1.0]}
      else
        let
          val cScaled = RealVector.tabulate (len, fn i => RealVector.sub (coeffs, i) / cMax)
          fun maxPrefix m =
            let fun lp (i, mx) = if i > m then mx else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (cScaled, i))))
            in lp (0, 0.0) end

          (* Build (m + n + 1) x (n + 1) lower-triangular Toeplitz matrix C. *)
          fun solveLoop (m : int, n : int) : RealVector.vector * RealVector.vector =
            if maxPrefix m <= effTol then
              (RealVector.fromList [0.0], RealVector.fromList [1.0])
            else if n = 0 then
              (RealVector.tabulate (m + 1, fn i => RealVector.sub (cScaled, i) * cMax),
               RealVector.fromList [1.0])
            else
              let
                (* Bottom n x (n + 1) Toeplitz block Chat[r, col] = c[m + 1 + r - col]. *)
                val cols = n + 1
                val chatArr = RealArray.array (n * cols, 0.0)
                fun fillChat r =
                  if r >= n then ()
                  else
                    let
                      fun fillC col =
                        if col >= cols then ()
                        else
                          let val idx = m + 1 + r - col
                              val v = if idx >= 0 andalso idx < len then RealVector.sub (cScaled, idx) else 0.0
                          in RealArray.update (chatArr, r * cols + col, v); fillC (col + 1) end
                    in fillC 0; fillChat (r + 1) end
                val () = fillChat 0
                val chatT = Tensor.fromRealVector ([n, cols], RealArray.vector chatArr)
                val {s, vh, ...} =
                  Lapack.svd {mode = Lapack.SvdFull, algo = Lapack.SvdBidiagQr} chatT
                  handle TensorError.Error _ =>
                           InterpError.fail (InterpError.SingularSystem, "RationalApprox.pade: SVD failed")
                val sVec = Tensor.toRealVector s
                val s0 = if RealVector.length sVec > 0 then RealVector.sub (sVec, 0) else 0.0
                val ts = effTol * Real.max (1.0, s0)
                fun countRank (i, acc) =
                  if i >= n then acc
                  else if RealVector.sub (sVec, i) > ts then countRank (i + 1, acc + 1)
                  else countRank (i + 1, acc)
                val rho = countRank (0, 0)
              in
                if rho < n then
                  (* Deflate Froissart defect delta = n - rho from both m and n. *)
                  let
                    val delta = n - rho
                    val nextM = Int.max (0, m - delta)
                  in
                    solveLoop (nextM, rho)
                  end
                else
                  let
                    (* Right singular vector in nullspace of n x (n+1) Chat is last row (row n) of V^H. *)
                    val bRaw = RealVector.tabulate (cols, fn col => Tensor.get (vh, [n, col]))
                    (* Numerator a = C[0..m, 0..n] * bRaw. *)
                    val aRaw = RealVector.tabulate (m + 1, fn i =>
                      let
                        fun dot (col, acc) =
                          if col > Int.min (i, n) then acc
                          else dot (col + 1, acc + RealVector.sub (cScaled, i - col) * RealVector.sub (bRaw, col))
                      in dot (0, 0.0) end)
                    (* Strip any leading common z^lam factor where b[0..lam-1] are near zero. *)
                    val bMax = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 bRaw
                    val bTol = effTol * Real.max (1.0, bMax)
                    fun findLead i =
                      if i >= cols then cols - 1
                      else if Real.abs (RealVector.sub (bRaw, i)) > bTol then i
                      else findLead (i + 1)
                    val lam = findLead 0
                    val bShift = RealVector.tabulate (cols - lam, fn j => RealVector.sub (bRaw, j + lam))
                    val aShiftLen = Int.max (1, m + 1 - lam)
                    val aShift = RealVector.tabulate (aShiftLen, fn j =>
                      if j + lam <= m then RealVector.sub (aRaw, j + lam) else 0.0)
                    val b0 = RealVector.sub (bShift, 0)
                    val bNorm = RealVector.tabulate (RealVector.length bShift, fn j => RealVector.sub (bShift, j) / b0)
                    val aNorm = RealVector.tabulate (RealVector.length aShift, fn j => (RealVector.sub (aShift, j) / b0) * cMax)
                    val aTrim = trimPoly (aNorm, effTol * cMax)
                    val bTrim = trimPoly (bNorm, effTol)
                  in
                    (aTrim, bTrim)
                  end
              end
          val (numV, denV) = solveLoop (numDeg, denDeg)
        in
          PadeRepr {num = numV, den = denV}
        end
    end

  fun fromPolyQuotient {num : RealVector.vector, den : RealVector.vector} : t =
    let
      val () =
        if RealVector.length num < 1 orelse RealVector.length den < 1 then
          InterpError.fail (InterpError.InvalidInput, "RationalApprox.fromPolyQuotient: empty numerator or denominator")
        else if not (RealVector.all Real.isFinite num andalso RealVector.all Real.isFinite den) then
          InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.fromPolyQuotient: non-finite coefficient")
        else if RealVector.all (fn x => Real.== (x, 0.0)) den then
          InterpError.fail (InterpError.InvalidInput, "RationalApprox.fromPolyQuotient: identically zero denominator")
        else ()
    in
      PadeRepr {num = num, den = den}
    end

  (* ---- Polynomial Companion Roots & Evaluation Helpers ---- *)

  fun evalRealPoly (c : RealVector.vector, x : real) : real =
    let
      val n = RealVector.length c
      fun horner (i, acc) = if i < 0 then acc else horner (i - 1, acc * x + RealVector.sub (c, i))
    in horner (n - 2, RealVector.sub (c, n - 1)) end

  fun evalRealPolyDeriv (c : RealVector.vector, x : real) : real =
    let
      val n = RealVector.length c
    in
      if n <= 1 then 0.0
      else
        let
          fun horner (i, acc) =
            if i < 1 then acc
            else horner (i - 1, acc * x + Real.fromInt i * RealVector.sub (c, i))
        in horner (n - 2, Real.fromInt (n - 1) * RealVector.sub (c, n - 1)) end
    end

  fun evalComplexPoly (c : Complex.t vector, z : Complex.t) : Complex.t =
    let
      val n = Vector.length c
      fun horner (i, acc) =
        if i < 0 then acc else horner (i - 1, Complex.add (Complex.mul (acc, z), Vector.sub (c, i)))
    in horner (n - 2, Vector.sub (c, n - 1)) end

  fun evalComplexPolyDeriv (c : Complex.t vector, z : Complex.t) : Complex.t =
    let
      val n = Vector.length c
    in
      if n <= 1 then Complex.zero
      else
        let
          fun horner (i, acc) =
            if i < 1 then acc
            else horner (i - 1, Complex.add (Complex.mul (acc, z), Complex.scale (Real.fromInt i, Vector.sub (c, i))))
        in horner (n - 2, Complex.scale (Real.fromInt (n - 1), Vector.sub (c, n - 1))) end
    end

  fun rootsOfRealPoly (c : RealVector.vector) : Complex.t vector =
    let
      val trimmed = trimPoly (c, 1.0e~15 * RealVector.foldl (fn (x, m) => Real.max (m, Real.abs x)) 1.0 c)
      val d = RealVector.length trimmed - 1
    in
      if d <= 0 then Vector.fromList []
      else if d = 1 then
        Vector.fromList [Complex.fromReal (~(RealVector.sub (trimmed, 0)) / RealVector.sub (trimmed, 1))]
      else
        let
          val lead = RealVector.sub (trimmed, d)
          val comp = RealArray.array (d * d, 0.0)
          fun fill i =
            if i >= d then ()
            else
              (if i > 0 then RealArray.update (comp, i * d + (i - 1), 1.0) else ();
               RealArray.update (comp, i * d + (d - 1), ~(RealVector.sub (trimmed, i) / lead));
               fill (i + 1))
          val () = fill 0
          val evs = Lapack.eigvals (Tensor.fromRealVector ([d, d], RealArray.vector comp))
          val evList = Tensor.toList evs
        in
          Vector.fromList (List.map (fn {re, im} => Complex.rect (re, im)) evList)
        end
    end

  (* ---- Generalized Eigenvalue Arrowhead Pencil for AAA Poles & Zeros ---- *)

  fun arrowheadRootsReal (nodes : RealVector.vector, weights : RealVector.vector) : Complex.t vector =
    let
      val m = RealVector.length nodes
    in
      if m <= 1 then Vector.fromList []
      else
        let
          val sz = m + 1
          val aArr = RealArray.array (sz * sz, 0.0)
          val bArr = RealArray.array (sz * sz, 0.0)
          fun fill k =
            if k >= m then ()
            else
              (RealArray.update (aArr, k + 1, RealVector.sub (weights, k));
               RealArray.update (aArr, (k + 1) * sz, 1.0);
               RealArray.update (aArr, (k + 1) * sz + (k + 1), RealVector.sub (nodes, k));
               RealArray.update (bArr, (k + 1) * sz + (k + 1), 1.0);
               fill (k + 1))
          val () = fill 0
          val {alpha, beta, ...} =
            Lapack.eigGen (Tensor.fromRealVector ([sz, sz], RealArray.vector aArr),
                           Tensor.fromRealVector ([sz, sz], RealArray.vector bArr))
          val aVec = Tensor.toVector alpha
          val bVec = Tensor.toRealVector beta
          fun collect (i, acc) =
            if i >= sz then Vector.fromList (List.rev acc)
            else
              let
                val al = Vector.sub (aVec, i)
                val bt = RealVector.sub (bVec, i)
                val alAbs = Complex.abs al
              in
                if Real.isFinite bt andalso Real.abs bt > 1.0e~12 * Real.max (1.0, alAbs) then
                  let val r = Complex.rect (#re al / bt, #im al / bt)
                  in if Complex.isFinite r then collect (i + 1, r :: acc) else collect (i + 1, acc) end
                else collect (i + 1, acc)
              end
        in
          collect (0, [])
        end
    end

  fun arrowheadRootsComplex (nodes : Complex.t vector, weights : Complex.t vector) : Complex.t vector =
    let
      val m = Vector.length nodes
    in
      if m <= 1 then Vector.fromList []
      else
        let
          val sz = m + 1
          val aArr = Array.array (sz * sz, {re = 0.0, im = 0.0} : TensorDtype.complex128)
          val bArr = Array.array (sz * sz, {re = 0.0, im = 0.0} : TensorDtype.complex128)
          fun toC128 (z : Complex.t) : TensorDtype.complex128 = {re = #re z, im = #im z}
          fun fill k =
            if k >= m then ()
            else
              (Array.update (aArr, k + 1, toC128 (Vector.sub (weights, k)));
               Array.update (aArr, (k + 1) * sz, {re = 1.0, im = 0.0});
               Array.update (aArr, (k + 1) * sz + (k + 1), toC128 (Vector.sub (nodes, k)));
               Array.update (bArr, (k + 1) * sz + (k + 1), {re = 1.0, im = 0.0});
               fill (k + 1))
          val () = fill 0
          val aT = Tensor.fromVector TensorDtype.c128 ([sz, sz], Array.vector aArr)
          val bT = Tensor.fromVector TensorDtype.c128 ([sz, sz], Array.vector bArr)
          val {alpha, beta, ...} = Lapack.eigGenComplex (aT, bT)
          val aVec = Tensor.toVector alpha
          val bVec = Tensor.toVector beta
          fun collect (i, acc) =
            if i >= sz then Vector.fromList (List.rev acc)
            else
              let
                val al = Vector.sub (aVec, i)
                val bt = Vector.sub (bVec, i)
                val alC = Complex.rect (#re al, #im al)
                val btC = Complex.rect (#re bt, #im bt)
              in
                if Complex.abs btC > 1.0e~12 * Real.max (1.0, Complex.abs alC) then
                  let val r = Complex.divide (alC, btC)
                  in if Complex.isFinite r then collect (i + 1, r :: acc) else collect (i + 1, acc) end
                else collect (i + 1, acc)
              end
        in
          collect (0, [])
        end
    end

  fun aaaResidueAt (nodes : Complex.t vector, values : Complex.t vector,
                    weights : Complex.t vector, p : Complex.t) : Complex.t =
    let
      val m = Vector.length nodes
      fun loop (k, num, dDen) =
        if k >= m then Complex.divide (num, dDen)
        else
          let
            val diff = Complex.sub (p, Vector.sub (nodes, k))
            val wk = Vector.sub (weights, k)
            val fk = Vector.sub (values, k)
            val t = Complex.divide (wk, diff)
            val t2 = Complex.divide (t, diff)
          in
            loop (k + 1, Complex.add (num, Complex.mul (t, fk)), Complex.sub (dDen, t2))
          end
    in
      loop (0, Complex.zero, Complex.zero)
    end

  (* ---- Real AAA Algorithm (Nakatsukasa-Sete-Trefethen 2018) ---- *)

  fun evalAaaReal (nodes : RealVector.vector, values : RealVector.vector,
                   weights : RealVector.vector, x : real) : real =
    let
      val m = RealVector.length nodes
      fun findHit k =
        if k >= m then NONE
        else if Real.abs (x - RealVector.sub (nodes, k)) <= 1.0e~15 * Real.max (1.0, Real.abs x) then SOME k
        else findHit (k + 1)
    in
      case findHit 0 of
        SOME k => RealVector.sub (values, k)
      | NONE =>
          let
            fun lp (k, num, den) =
              if k >= m then num / den
              else
                let val t = RealVector.sub (weights, k) / (x - RealVector.sub (nodes, k))
                in lp (k + 1, num + t * RealVector.sub (values, k), den + t) end
          in lp (0, 0.0, 0.0) end
    end

  fun evalAaaComplexRaw (nodes : Complex.t vector, values : Complex.t vector,
                         weights : Complex.t vector, z : Complex.t) : Complex.t =
    let
      val m = Vector.length nodes
      fun findHit k =
        if k >= m then NONE
        else if Complex.abs (Complex.sub (z, Vector.sub (nodes, k))) <= 1.0e~15 * Real.max (1.0, Complex.abs z) then SOME k
        else findHit (k + 1)
    in
      case findHit 0 of
        SOME k => Vector.sub (values, k)
      | NONE =>
          let
            fun lp (k, num, den) =
              if k >= m then Complex.divide (num, den)
              else
                let
                  val t = Complex.divide (Vector.sub (weights, k), Complex.sub (z, Vector.sub (nodes, k)))
                in
                  lp (k + 1, Complex.add (num, Complex.mul (t, Vector.sub (values, k))), Complex.add (den, t))
                end
          in lp (0, Complex.zero, Complex.zero) end
    end

  fun aaa {xs : RealVector.vector, ys : RealVector.vector, tol : real option,
           maxTerms : int option, cleanup : bool option, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val nPts = RealVector.length xs
      val () =
        if nPts < 1 then
          InterpError.fail (InterpError.InsufficientData, "RationalApprox.aaa: empty sample set")
        else if RealVector.length ys <> nPts then
          InterpError.fail (InterpError.InvalidInput, "RationalApprox.aaa: xs and ys length mismatch")
        else if nPts > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "RationalApprox.aaa: sample count exceeds maxNodes")
        else if not (RealVector.all Real.isFinite xs andalso RealVector.all Real.isFinite ys) then
          InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.aaa: non-finite sample value")
        else ()
      (* Check distinct nodes. *)
      val () =
        let
          val arr = Array.tabulate (nPts, fn i => RealVector.sub (xs, i))
          val () = ArraySort.sort Real.compare arr
          fun chk i =
            if i >= nPts then ()
            else if Real.== (Array.sub (arr, i), Array.sub (arr, i - 1)) then
              InterpError.fail (InterpError.DuplicateNodes, "RationalApprox.aaa: duplicate sample node")
            else chk (i + 1)
        in chk 1 end
      val effTol = Option.getOpt (tol, 1.0e~13)
      val effMax = Int.min (Int.min (nPts, #maxIter lim), Option.getOpt (maxTerms, Int.min (nPts, 100)))
      val doCleanup = Option.getOpt (cleanup, true)
      val () =
        if not (Real.isFinite effTol) orelse effTol < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.aaa: tol must be finite and non-negative")
        else if effMax < 1 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.aaa: maxTerms must be >= 1")
        else ()
      val fMax = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 ys
    in
      if Real.== (fMax, 0.0) orelse nPts = 1 then
        AaaRepr {
          nodes = RealVector.fromList [RealVector.sub (xs, 0)],
          values = RealVector.fromList [RealVector.sub (ys, 0)],
          weights = RealVector.fromList [1.0],
          maxErr = 0.0
        }
      else
        let
          fun solveLoewner (suppIdxs : int list) : RealVector.vector * real * int =
            let
              val m = List.length suppIdxs
              val suppArr = Vector.fromList suppIdxs
              val isSupp = Array.array (nPts, false)
              val () = List.app (fn idx => Array.update (isSupp, idx, true)) suppIdxs
              val remList =
                let fun lp (i, acc) = if i < 0 then acc else lp (i - 1, if Array.sub (isSupp, i) then acc else i :: acc)
                in lp (nPts - 1, []) end
              val nRem = List.length remList
            in
              if nRem = 0 then
                (RealVector.tabulate (m, fn _ => 1.0), 0.0, ~1)
              else
                let
                  val remVec = Vector.fromList remList
                  val aArr = RealArray.array (nRem * m, 0.0)
                  fun fillR r =
                    if r >= nRem then ()
                    else
                      let
                        val jIdx = Vector.sub (remVec, r)
                        val xj = RealVector.sub (xs, jIdx)
                        val yj = RealVector.sub (ys, jIdx)
                        fun fillC k =
                          if k >= m then ()
                          else
                            let
                              val sIdx = Vector.sub (suppArr, k)
                              val v = (yj - RealVector.sub (ys, sIdx)) / (xj - RealVector.sub (xs, sIdx))
                            in
                              RealArray.update (aArr, r * m + k, v);
                              fillC (k + 1)
                            end
                      in fillC 0; fillR (r + 1) end
                  val () = fillR 0
                  (* Note: when nRem < m, SvdFull gives m x m vh whose last row is in nullspace. *)
                  val mode = if nRem < m then Lapack.SvdFull else Lapack.SvdReduced
                  val {vh, ...} = Lapack.svd {mode = mode, algo = Lapack.SvdBidiagQr}
                    (Tensor.fromRealVector ([nRem, m], RealArray.vector aArr))
                  val lastRow = m - 1
                  val ws = RealVector.tabulate (m, fn k => Tensor.get (vh, [lastRow, k]))
                  val sNodes = RealVector.tabulate (m, fn k => RealVector.sub (xs, Vector.sub (suppArr, k)))
                  val sVals = RealVector.tabulate (m, fn k => RealVector.sub (ys, Vector.sub (suppArr, k)))
                  fun scanErr (r, mxE, mxIdx) =
                    if r >= nRem then (mxE, mxIdx)
                    else
                      let
                        val jIdx = Vector.sub (remVec, r)
                        val err = Real.abs (RealVector.sub (ys, jIdx) - evalAaaReal (sNodes, sVals, ws, RealVector.sub (xs, jIdx)))
                      in
                        if err > mxE then scanErr (r + 1, err, jIdx)
                        else scanErr (r + 1, mxE, mxIdx)
                      end
                  val (maxE, worstIdx) = scanErr (0, ~1.0, Vector.sub (remVec, 0))
                in
                  (ws, maxE, worstIdx)
                end
            end

          val meanY = RealVector.foldl op + 0.0 ys / Real.fromInt nPts
          val firstIdx =
            let
              fun lp (i, bestI, bestE) =
                if i >= nPts then bestI
                else
                  let val e = Real.abs (RealVector.sub (ys, i) - meanY)
                  in if e > bestE then lp (i + 1, i, e) else lp (i + 1, bestI, bestE) end
            in lp (0, 0, ~1.0) end

          fun greedy (supp : int list, step : int) : int list * RealVector.vector * real =
            let
              val (ws, err, nextIdx) = solveLoewner supp
            in
              if err <= effTol * fMax orelse step >= effMax orelse nextIdx < 0 then
                (supp, ws, err)
              else
                greedy (supp @ [nextIdx], step + 1)
            end

          val (supp0, ws0, err0) = greedy ([firstIdx], 1)

          (* Froissart doublet cleanup (up to 3 passes). *)
          fun cleanupLoop (supp : int list, ws : RealVector.vector, err : real, pass : int)
              : int list * RealVector.vector * real =
            if not doCleanup orelse pass >= 3 orelse List.length supp <= 2 then
              (supp, ws, err)
            else
              let
                val sVec = Vector.fromList supp
                val m = Vector.length sVec
                val sNodes = RealVector.tabulate (m, fn k => RealVector.sub (xs, Vector.sub (sVec, k)))
                val sVals = RealVector.tabulate (m, fn k => RealVector.sub (ys, Vector.sub (sVec, k)))
                val cNodes = Vector.tabulate (m, fn k => Complex.fromReal (RealVector.sub (sNodes, k)))
                val cVals = Vector.tabulate (m, fn k => Complex.fromReal (RealVector.sub (sVals, k)))
                val cWs = Vector.tabulate (m, fn k => Complex.fromReal (RealVector.sub (ws, k)))
                val pls = arrowheadRootsReal (sNodes, ws)
                val cleanTol = 1.0e~13 * fMax
                (* Collect support indices nearest to spurious poles with |res| < cleanTol. *)
                val dropFlags = Array.array (m, false)
                val anyDropRef = ref false
                val () =
                  Vector.app (fn p =>
                    let val res = aaaResidueAt (cNodes, cVals, cWs, p)
                    in
                      if Complex.abs res < cleanTol then
                        let
                          fun nearest (k, bk, bd) =
                            if k >= m then bk
                            else
                              let val d = Complex.abs (Complex.sub (p, Vector.sub (cNodes, k)))
                              in if d < bd then nearest (k + 1, k, d) else nearest (k + 1, bk, bd) end
                          val nk = nearest (0, 0, Real.posInf)
                        in
                          Array.update (dropFlags, nk, true);
                          anyDropRef := true
                        end
                      else ()
                    end) pls
              in
                if not (!anyDropRef) then (supp, ws, err)
                else
                  let
                    val kept =
                      let
                        fun lp (k, acc) =
                          if k < 0 then acc
                          else lp (k - 1, if Array.sub (dropFlags, k) then acc else Vector.sub (sVec, k) :: acc)
                      in lp (m - 1, []) end
                  in
                    if List.null kept then (supp, ws, err)
                    else
                      let val (nws, nerr, _) = solveLoewner kept
                      in cleanupLoop (kept, nws, nerr, pass + 1) end
                  end
              end

          val (finalSupp, finalWs, finalErr) = cleanupLoop (supp0, ws0, err0, 0)
          val sVec = Vector.fromList finalSupp
          val m = Vector.length sVec
        in
          AaaRepr {
            nodes = RealVector.tabulate (m, fn k => RealVector.sub (xs, Vector.sub (sVec, k))),
            values = RealVector.tabulate (m, fn k => RealVector.sub (ys, Vector.sub (sVec, k))),
            weights = finalWs,
            maxErr = finalErr
          }
        end
    end

  (* ---- Complex AAA Algorithm (Nakatsukasa-Sete-Trefethen 2018) ---- *)

  fun aaaComplex {zs : Complex.t vector, fs : Complex.t vector, tol : real option,
                  maxTerms : int option, cleanup : bool option, limits : InterpLimits.t option} : complex_t =
    let
      val lim = resolveLimits limits
      val nPts = Vector.length zs
      val () =
        if nPts < 1 then
          InterpError.fail (InterpError.InsufficientData, "RationalApprox.aaaComplex: empty sample set")
        else if Vector.length fs <> nPts then
          InterpError.fail (InterpError.InvalidInput, "RationalApprox.aaaComplex: zs and fs length mismatch")
        else if nPts > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "RationalApprox.aaaComplex: sample count exceeds maxNodes")
        else if not (Vector.all Complex.isFinite zs andalso Vector.all Complex.isFinite fs) then
          InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.aaaComplex: non-finite complex sample")
        else ()
      val () =
        let
          val arr = Array.tabulate (nPts, fn i => Vector.sub (zs, i))
          val () = ArraySort.sort (fn (a, b) =>
            case Real.compare (#re a, #re b) of
              EQUAL => Real.compare (#im a, #im b)
            | ord => ord) arr
          fun chk i =
            if i >= nPts then ()
            else if Complex.abs (Complex.sub (Array.sub (arr, i), Array.sub (arr, i - 1))) <= 1.0e~15 then
              InterpError.fail (InterpError.DuplicateNodes, "RationalApprox.aaaComplex: duplicate complex sample node")
            else chk (i + 1)
        in chk 1 end
      val effTol = Option.getOpt (tol, 1.0e~13)
      val effMax = Int.min (Int.min (nPts, #maxIter lim), Option.getOpt (maxTerms, Int.min (nPts, 100)))
      val doCleanup = Option.getOpt (cleanup, true)
      val () =
        if not (Real.isFinite effTol) orelse effTol < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.aaaComplex: tol must be finite and non-negative")
        else if effMax < 1 then
          InterpError.fail (InterpError.InvalidConfig, "RationalApprox.aaaComplex: maxTerms must be >= 1")
        else ()
      val fMax = Vector.foldl (fn (v, m) => Real.max (m, Complex.abs v)) 0.0 fs
    in
      if Real.== (fMax, 0.0) orelse nPts = 1 then
        CAaaRepr {
          nodes = Vector.fromList [Vector.sub (zs, 0)],
          values = Vector.fromList [Vector.sub (fs, 0)],
          weights = Vector.fromList [Complex.one],
          maxErr = 0.0
        }
      else
        let
          fun solveLoewnerC (suppIdxs : int list) : Complex.t vector * real * int =
            let
              val m = List.length suppIdxs
              val suppArr = Vector.fromList suppIdxs
              val isSupp = Array.array (nPts, false)
              val () = List.app (fn idx => Array.update (isSupp, idx, true)) suppIdxs
              val remList =
                let fun lp (i, acc) = if i < 0 then acc else lp (i - 1, if Array.sub (isSupp, i) then acc else i :: acc)
                in lp (nPts - 1, []) end
              val nRem = List.length remList
            in
              if nRem = 0 then
                (Vector.tabulate (m, fn _ => Complex.one), 0.0, ~1)
              else
                let
                  val remVec = Vector.fromList remList
                  val aArr = Array.array (nRem * m, {re = 0.0, im = 0.0} : TensorDtype.complex128)
                  fun fillR r =
                    if r >= nRem then ()
                    else
                      let
                        val jIdx = Vector.sub (remVec, r)
                        val zj = Vector.sub (zs, jIdx)
                        val fj = Vector.sub (fs, jIdx)
                        fun fillC k =
                          if k >= m then ()
                          else
                            let
                              val sIdx = Vector.sub (suppArr, k)
                              val v = Complex.divide (Complex.sub (fj, Vector.sub (fs, sIdx)),
                                                      Complex.sub (zj, Vector.sub (zs, sIdx)))
                            in
                              Array.update (aArr, r * m + k, {re = #re v, im = #im v});
                              fillC (k + 1)
                            end
                      in fillC 0; fillR (r + 1) end
                  val () = fillR 0
                  val mode = if nRem < m then Lapack.SvdFull else Lapack.SvdReduced
                  val {vh, ...} = Lapack.svd {mode = mode, algo = Lapack.SvdBidiagQr}
                    (Tensor.fromVector TensorDtype.c128 ([nRem, m], Array.vector aArr))
                  val lastRow = m - 1
                  (* Right singular vector v_m = conj(last row of V^H)! *)
                  val ws = Vector.tabulate (m, fn k =>
                    let val {re, im} = Tensor.get (vh, [lastRow, k])
                    in Complex.rect (re, ~im) end)
                  val sNodes = Vector.tabulate (m, fn k => Vector.sub (zs, Vector.sub (suppArr, k)))
                  val sVals = Vector.tabulate (m, fn k => Vector.sub (fs, Vector.sub (suppArr, k)))
                  fun scanErr (r, mxE, mxIdx) =
                    if r >= nRem then (mxE, mxIdx)
                    else
                      let
                        val jIdx = Vector.sub (remVec, r)
                        val err = Complex.abs (Complex.sub (Vector.sub (fs, jIdx),
                                    evalAaaComplexRaw (sNodes, sVals, ws, Vector.sub (zs, jIdx))))
                      in
                        if err > mxE then scanErr (r + 1, err, jIdx)
                        else scanErr (r + 1, mxE, mxIdx)
                      end
                  val (maxE, worstIdx) = scanErr (0, ~1.0, Vector.sub (remVec, 0))
                in
                  (ws, maxE, worstIdx)
                end
            end

          val meanF =
            let
              val sumF = Vector.foldl (fn (z, acc) => Complex.add (z, acc)) Complex.zero fs
            in Complex.scale (1.0 / Real.fromInt nPts, sumF) end
          val firstIdx =
            let
              fun lp (i, bestI, bestE) =
                if i >= nPts then bestI
                else
                  let val e = Complex.abs (Complex.sub (Vector.sub (fs, i), meanF))
                  in if e > bestE then lp (i + 1, i, e) else lp (i + 1, bestI, bestE) end
            in lp (0, 0, ~1.0) end

          fun greedy (supp : int list, step : int) : int list * Complex.t vector * real =
            let val (ws, err, nextIdx) = solveLoewnerC supp
            in
              if err <= effTol * fMax orelse step >= effMax orelse nextIdx < 0 then (supp, ws, err)
              else greedy (supp @ [nextIdx], step + 1)
            end

          val (supp0, ws0, err0) = greedy ([firstIdx], 1)

          fun cleanupC (supp, ws, err, pass) =
            if not doCleanup orelse pass >= 3 orelse List.length supp <= 2 then (supp, ws, err)
            else
              let
                val sVec = Vector.fromList supp
                val m = Vector.length sVec
                val sNodes = Vector.tabulate (m, fn k => Vector.sub (zs, Vector.sub (sVec, k)))
                val sVals = Vector.tabulate (m, fn k => Vector.sub (fs, Vector.sub (sVec, k)))
                val pls = arrowheadRootsComplex (sNodes, ws)
                val cleanTol = 1.0e~13 * fMax
                val dropFlags = Array.array (m, false)
                val anyDropRef = ref false
                val () =
                  Vector.app (fn p =>
                    if Complex.abs (aaaResidueAt (sNodes, sVals, ws, p)) < cleanTol then
                      let
                        fun nearest (k, bk, bd) =
                          if k >= m then bk
                          else
                            let val d = Complex.abs (Complex.sub (p, Vector.sub (sNodes, k)))
                            in if d < bd then nearest (k + 1, k, d) else nearest (k + 1, bk, bd) end
                        val nk = nearest (0, 0, Real.posInf)
                      in Array.update (dropFlags, nk, true); anyDropRef := true end
                    else ()) pls
              in
                if not (!anyDropRef) then (supp, ws, err)
                else
                  let
                    val kept =
                      let fun lp (k, acc) = if k < 0 then acc else
                            lp (k - 1, if Array.sub (dropFlags, k) then acc else Vector.sub (sVec, k) :: acc)
                      in lp (m - 1, []) end
                  in
                    if List.null kept then (supp, ws, err)
                    else
                      let val (nws, nerr, _) = solveLoewnerC kept
                      in cleanupC (kept, nws, nerr, pass + 1) end
                  end
              end

          val (finalSupp, finalWs, finalErr) = cleanupC (supp0, ws0, err0, 0)
          val sVec = Vector.fromList finalSupp
          val m = Vector.length sVec
        in
          CAaaRepr {
            nodes = Vector.tabulate (m, fn k => Vector.sub (zs, Vector.sub (sVec, k))),
            values = Vector.tabulate (m, fn k => Vector.sub (fs, Vector.sub (sVec, k))),
            weights = finalWs,
            maxErr = finalErr
          }
        end
    end

  fun toComplex (r : t) : complex_t =
    case r of
      PadeRepr {num, den} =>
        CPadeRepr {
          num = Vector.tabulate (RealVector.length num, fn i => Complex.fromReal (RealVector.sub (num, i))),
          den = Vector.tabulate (RealVector.length den, fn i => Complex.fromReal (RealVector.sub (den, i)))
        }
    | AaaRepr {nodes, values, weights, maxErr} =>
        CAaaRepr {
          nodes = Vector.tabulate (RealVector.length nodes, fn i => Complex.fromReal (RealVector.sub (nodes, i))),
          values = Vector.tabulate (RealVector.length values, fn i => Complex.fromReal (RealVector.sub (values, i))),
          weights = Vector.tabulate (RealVector.length weights, fn i => Complex.fromReal (RealVector.sub (weights, i))),
          maxErr = maxErr
        }

  (* ---- Inspection, Evaluation, Derivatives, Poles, Residues, Zeros ---- *)

  fun kind (r : t) : repr_kind =
    case r of
      PadeRepr _ => ReprPade
    | AaaRepr _ => ReprAaa

  fun degrees (r : t) : int * int =
    case r of
      PadeRepr {num, den} => (RealVector.length num - 1, RealVector.length den - 1)
    | AaaRepr {nodes, ...} =>
        let val d = Int.max (0, RealVector.length nodes - 1) in (d, d) end

  fun padeCoeffs (r : t) =
    case r of
      PadeRepr p => SOME p
    | AaaRepr _ => NONE

  fun aaaData (r : t) =
    case r of
      PadeRepr _ => NONE
    | AaaRepr {nodes, values, weights, ...} => SOME {nodes = nodes, values = values, weights = weights}

  fun maxError (r : t) : real =
    case r of
      PadeRepr _ => 0.0
    | AaaRepr {maxErr, ...} => maxErr

  fun eval (r : t, x : real) : real =
    let
      val () =
        if Real.isFinite x then ()
        else InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.eval: non-finite x")
    in
      case r of
        PadeRepr {num, den} => evalRealPoly (num, x) / evalRealPoly (den, x)
      | AaaRepr {nodes, values, weights, ...} => evalAaaReal (nodes, values, weights, x)
    end

  fun evalBatch (r : t, xs : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape xs
      val flat = Tensor.toRealVector xs
      val out = RealVector.tabulate (RealVector.length flat, fn i => eval (r, RealVector.sub (flat, i)))
    in
      Tensor.fromRealVector (shp, out)
    end

  fun evalComplex (r : complex_t, z : Complex.t) : Complex.t =
    case r of
      CPadeRepr {num, den} => Complex.divide (evalComplexPoly (num, z), evalComplexPoly (den, z))
    | CAaaRepr {nodes, values, weights, ...} => evalAaaComplexRaw (nodes, values, weights, z)

  fun evalRealAsComplex (r : t, z : Complex.t) : Complex.t =
    evalComplex (toComplex r, z)

  fun deriv (r : t, x : real) : real =
    let
      val () =
        if Real.isFinite x then ()
        else InterpError.fail (InterpError.NonFiniteInput, "RationalApprox.deriv: non-finite x")
    in
      case r of
        PadeRepr {num, den} =>
          let
            val p = evalRealPoly (num, x)
            val dp = evalRealPolyDeriv (num, x)
            val q = evalRealPoly (den, x)
            val dq = evalRealPolyDeriv (den, x)
          in
            (dp * q - p * dq) / (q * q)
          end
      | AaaRepr {nodes, values, weights, ...} =>
          let
            val m = RealVector.length nodes
            fun findHit k =
              if k >= m then NONE
              else if Real.abs (x - RealVector.sub (nodes, k)) <= 1.0e~15 * Real.max (1.0, Real.abs x) then SOME k
              else findHit (k + 1)
          in
            if m <= 1 then 0.0
            else
              case findHit 0 of
                SOME i =>
                  let
                    val xi = RealVector.sub (nodes, i)
                    val yi = RealVector.sub (values, i)
                    val wi = RealVector.sub (weights, i)
                    fun lp (j, acc) =
                      if j >= m then acc / wi
                      else if j = i then lp (j + 1, acc)
                      else lp (j + 1, acc + RealVector.sub (weights, j) * (RealVector.sub (values, j) - yi) / (xi - RealVector.sub (nodes, j)))
                  in lp (0, 0.0) end
              | NONE =>
                  let
                    val rx = evalAaaReal (nodes, values, weights, x)
                    fun lp (j, numAcc, s0) =
                      if j >= m then numAcc / s0
                      else
                        let
                          val dx = x - RealVector.sub (nodes, j)
                          val t = RealVector.sub (weights, j) / dx
                        in
                          lp (j + 1, numAcc + t * (rx - RealVector.sub (values, j)) / dx, s0 + t)
                        end
                  in lp (0, 0.0, 0.0) end
          end
    end

  fun poles (r : t) : Complex.t vector =
    case r of
      PadeRepr {den, ...} => rootsOfRealPoly den
    | AaaRepr {nodes, weights, ...} => arrowheadRootsReal (nodes, weights)

  fun zeros (r : t) : Complex.t vector =
    case r of
      PadeRepr {num, ...} => rootsOfRealPoly num
    | AaaRepr {nodes, values, weights, ...} =>
        let val wf = RealVector.tabulate (RealVector.length weights, fn k =>
              RealVector.sub (weights, k) * RealVector.sub (values, k))
        in arrowheadRootsReal (nodes, wf) end

  fun residues (r : t) : (Complex.t * Complex.t) vector =
    let val pls = poles r
    in
      case r of
        PadeRepr {num, den} =>
          let
            val cNum = Vector.tabulate (RealVector.length num, fn i => Complex.fromReal (RealVector.sub (num, i)))
            val cDen = Vector.tabulate (RealVector.length den, fn i => Complex.fromReal (RealVector.sub (den, i)))
          in
            Vector.map (fn p =>
              (p, Complex.divide (evalComplexPoly (cNum, p), evalComplexPolyDeriv (cDen, p)))) pls
          end
      | AaaRepr {nodes, values, weights, ...} =>
          let
            val cN = Vector.tabulate (RealVector.length nodes, fn i => Complex.fromReal (RealVector.sub (nodes, i)))
            val cV = Vector.tabulate (RealVector.length values, fn i => Complex.fromReal (RealVector.sub (values, i)))
            val cW = Vector.tabulate (RealVector.length weights, fn i => Complex.fromReal (RealVector.sub (weights, i)))
          in
            Vector.map (fn p => (p, aaaResidueAt (cN, cV, cW, p))) pls
          end
    end

  fun maxErrorComplex (r : complex_t) : real =
    case r of
      CPadeRepr _ => 0.0
    | CAaaRepr {maxErr, ...} => maxErr

  fun aaaComplexData (r : complex_t) =
    case r of
      CPadeRepr _ => NONE
    | CAaaRepr {nodes, values, weights, ...} => SOME {nodes = nodes, values = values, weights = weights}

  fun polesComplex (r : complex_t) : Complex.t vector =
    case r of
      CPadeRepr {den, ...} =>
        let val realDen = RealVector.tabulate (Vector.length den, fn i => #re (Vector.sub (den, i)))
        in rootsOfRealPoly realDen end
    | CAaaRepr {nodes, weights, ...} => arrowheadRootsComplex (nodes, weights)

  fun zerosComplex (r : complex_t) : Complex.t vector =
    case r of
      CPadeRepr {num, ...} =>
        let val realNum = RealVector.tabulate (Vector.length num, fn i => #re (Vector.sub (num, i)))
        in rootsOfRealPoly realNum end
    | CAaaRepr {nodes, values, weights, ...} =>
        let val wf = Vector.tabulate (Vector.length weights, fn k =>
              Complex.mul (Vector.sub (weights, k), Vector.sub (values, k)))
        in arrowheadRootsComplex (nodes, wf) end

  fun residuesComplex (r : complex_t) : (Complex.t * Complex.t) vector =
    let val pls = polesComplex r
    in
      case r of
        CPadeRepr {num, den} =>
          Vector.map (fn p =>
            (p, Complex.divide (evalComplexPoly (num, p), evalComplexPolyDeriv (den, p)))) pls
      | CAaaRepr {nodes, values, weights, ...} =>
          Vector.map (fn p => (p, aaaResidueAt (nodes, values, weights, p))) pls
    end
end
