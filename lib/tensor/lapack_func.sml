(* Internal pure-SML LAPACK Part 3b kernels: Higham (2005/2009) scaling-and-squaring
   Pade matrix exponential (expm), Bjorck-Hammarling Schur square root (sqrtm),
   inverse scaling-and-squaring Schur logarithm (logm), matrixPower, polar decomposition,
   and Bartels-Stewart Sylvester / continuous & discrete Lyapunov equations. *)
structure LapackFunc =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal
  structure C = LapackCore
  structure S = LapackSpectral
  structure Q = LapackQz

  val machEps : real = C.machEps

  fun cScale (s : real, {re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    {re = s * re, im = s * im}

  (* ---- Higham (2005/2009) Scaling-and-Squaring Pade Matrix Exponential ---- *)

  fun padeCoeffs (m : int) : RealVector.vector =
    let
      val arr = RealArray.array (m + 1, 1.0)
      fun step k =
        if k > m then ()
        else
          let
            val prev = RealArray.sub (arr, k - 1)
            val num = Real.fromInt (m - k + 1)
            val den = Real.fromInt ((2 * m - k + 1) * k)
          in
            RealArray.update (arr, k, prev * num / den);
            step (k + 1)
          end
      val () = step 1
    in
      RealArray.vector arr
    end

  fun matOneNormF64 (n : int, a : Tensor.f64) : real =
    let
      val absA = Tensor.abs a
      val colSums = Tensor.sum {axes = SOME [0], keepdims = false} absA
    in
      if n = 0 then 0.0 else Tensor.item (Tensor.max {axes = NONE, keepdims = false} colSums)
    end

  fun matOneNormC128 (n : int, a : Tensor.c128) : real =
    let
      val absA = Tensor.absC128 a
      val colSums = Tensor.sum {axes = SOME [0], keepdims = false} absA
    in
      if n = 0 then 0.0 else Tensor.item (Tensor.max {axes = NONE, keepdims = false} colSums)
    end

  fun expmPadeF64 (m : int, a : Tensor.f64) : Tensor.f64 =
    let
      val n = I.dim (a, 0)
      val id = Tensor.identity TensorDtype.f64 n
      val b = padeCoeffs m
      fun sc k mat = Tensor.mul (Tensor.scalar TensorDtype.f64 (RealVector.sub (b, k)), mat)
      val a2 = Blas.matmul (a, a)
    in
      if m = 3 orelse m = 5 orelse m = 7 orelse m = 9 then
        let
          fun buildPowers (k, cur, acc) =
            if k > m then List.rev acc
            else buildPowers (k + 2, Blas.matmul (cur, a2), cur :: acc)
          val powers = id :: buildPowers (2, a2, [])
          fun sumOdd (ps, k, acc) =
            case ps of
              [] => acc
            | p :: rest =>
                if k > m then acc
                else sumOdd (rest, k + 2, Tensor.add (acc, sc k p))
          fun sumEven (ps, k, acc) =
            case ps of
              [] => acc
            | p :: rest =>
                if k > m then acc
                else sumEven (rest, k + 2, Tensor.add (acc, sc k p))
          val u = Blas.matmul (a, sumOdd (powers, 1, Tensor.zeros TensorDtype.f64 [n, n]))
          val v = sumEven (powers, 0, Tensor.zeros TensorDtype.f64 [n, n])
        in
          C.solve2DF64 (Tensor.sub (v, u), Tensor.add (v, u))
        end
      else
        (* m = 13 Paterson-Stockmeyer evaluation *)
        let
          val a4 = Blas.matmul (a2, a2)
          val a6 = Blas.matmul (a2, a4)
          val uHi = Tensor.add (Tensor.add (sc 13 a6, sc 11 a4), sc 9 a2)
          val uLo = Tensor.add (Tensor.add (Tensor.add (sc 7 a6, sc 5 a4), sc 3 a2), sc 1 id)
          val u = Blas.matmul (a, Tensor.add (Blas.matmul (a6, uHi), uLo))
          val vHi = Tensor.add (Tensor.add (sc 12 a6, sc 10 a4), sc 8 a2)
          val vLo = Tensor.add (Tensor.add (Tensor.add (sc 6 a6, sc 4 a4), sc 2 a2), sc 0 id)
          val v = Tensor.add (Blas.matmul (a6, vHi), vLo)
        in
          C.solve2DF64 (Tensor.sub (v, u), Tensor.add (v, u))
        end
    end

  fun expmPadeC128 (m : int, a : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
      val id = Tensor.identity TensorDtype.c128 n
      val b = padeCoeffs m
      fun sc k mat = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = RealVector.sub (b, k), im = 0.0}, mat)
      val a2 = Blas.matmul (a, a)
    in
      if m = 3 orelse m = 5 orelse m = 7 orelse m = 9 then
        let
          fun buildPowers (k, cur, acc) =
            if k > m then List.rev acc
            else buildPowers (k + 2, Blas.matmul (cur, a2), cur :: acc)
          val powers = id :: buildPowers (2, a2, [])
          fun sumTerms (ps, k, acc) =
            case ps of
              [] => acc
            | p :: rest =>
                if k > m then acc
                else sumTerms (rest, k + 2, Tensor.add (acc, sc k p))
          val u = Blas.matmul (a, sumTerms (powers, 1, Tensor.zeros TensorDtype.c128 [n, n]))
          val v = sumTerms (powers, 0, Tensor.zeros TensorDtype.c128 [n, n])
        in
          C.solve2DC128 (Tensor.sub (v, u), Tensor.add (v, u))
        end
      else
        let
          val a4 = Blas.matmul (a2, a2)
          val a6 = Blas.matmul (a2, a4)
          val uHi = Tensor.add (Tensor.add (sc 13 a6, sc 11 a4), sc 9 a2)
          val uLo = Tensor.add (Tensor.add (Tensor.add (sc 7 a6, sc 5 a4), sc 3 a2), sc 1 id)
          val u = Blas.matmul (a, Tensor.add (Blas.matmul (a6, uHi), uLo))
          val vHi = Tensor.add (Tensor.add (sc 12 a6, sc 10 a4), sc 8 a2)
          val vLo = Tensor.add (Tensor.add (Tensor.add (sc 6 a6, sc 4 a4), sc 2 a2), sc 0 id)
          val v = Tensor.add (Blas.matmul (a6, vHi), vLo)
        in
          C.solve2DC128 (Tensor.sub (v, u), Tensor.add (v, u))
        end
    end

  val theta3 : real = 1.495585217958292e~2
  val theta5 : real = 2.539398330063230e~1
  val theta7 : real = 9.504178996162932e~1
  val theta9 : real = 2.097847961257068
  val theta13 : real = 5.371920351148152

  fun expm2DF64 (a : Tensor.f64) : Tensor.f64 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          val nrm = matOneNormF64 (n, a)
          fun sqLoop (s, mat) = if s <= 0 then mat else sqLoop (s - 1, Blas.matmul (mat, mat))
        in
          if nrm <= theta3 then expmPadeF64 (3, a)
          else if nrm <= theta5 then expmPadeF64 (5, a)
          else if nrm <= theta7 then expmPadeF64 (7, a)
          else if nrm <= theta9 then expmPadeF64 (9, a)
          else
            let
              val s = Real.ceil (Math.ln (nrm / theta13) / Math.ln 2.0)
              val sClamped = Int.max (0, s)
              val scale = Math.pow (2.0, Real.fromInt (~sClamped))
              val aS = Tensor.mul (Tensor.scalar TensorDtype.f64 scale, a)
              val r = expmPadeF64 (13, aS)
            in
              sqLoop (sClamped, r)
            end
        end
    end

  fun expm2DC128 (a : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val nrm = matOneNormC128 (n, a)
          fun sqLoop (s, mat) = if s <= 0 then mat else sqLoop (s - 1, Blas.matmul (mat, mat))
        in
          if nrm <= theta3 then expmPadeC128 (3, a)
          else if nrm <= theta5 then expmPadeC128 (5, a)
          else if nrm <= theta7 then expmPadeC128 (7, a)
          else if nrm <= theta9 then expmPadeC128 (9, a)
          else
            let
              val s = Real.ceil (Math.ln (nrm / theta13) / Math.ln 2.0)
              val sClamped = Int.max (0, s)
              val scale = Math.pow (2.0, Real.fromInt (~sClamped))
              val aS = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = scale, im = 0.0}, a)
              val r = expmPadeC128 (13, aS)
            in
              sqLoop (sClamped, r)
            end
        end
    end

  (* ---- Bjorck-Hammarling Triangular Square Root & Principal sqrtm ---- *)

  fun triSqrtC128 (n : int, tArr : RealArray.array) : RealArray.array =
    let
      val uArr = RealArray.array (2 * n * n, 0.0)
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val () =
        let fun dLoop i = if i >= n then () else (setZ (uArr, i, i, Q.cSqrt (getZ (tArr, i, i))); dLoop (i + 1))
        in dLoop 0 end
      fun diagK k =
        if k >= n then ()
        else
          let
            fun rowI i =
              if i >= n - k then ()
              else
                let
                  val j = i + k
                  fun sumP (p, acc) =
                    if p >= j then acc
                    else sumP (p + 1, C.cAdd (acc, C.cMul (getZ (uArr, i, p), getZ (uArr, p, j))))
                  val num = C.cSub (getZ (tArr, i, j), sumP (i + 1, C.cZero ()))
                  val den = C.cAdd (getZ (uArr, i, i), getZ (uArr, j, j))
                  val uij =
                    if C.cAbs den <= 1.0e~300 then C.cZero ()
                    else C.cDiv (num, den)
                in
                  setZ (uArr, i, j, uij);
                  rowI (i + 1)
                end
          in
            rowI 0;
            diagK (k + 1)
          end
      val () = diagK 1
    in
      uArr
    end

  fun sqrtm2DC128 (a : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val {t, z, ...} = Q.schurComplex2DC128 a
          val tArr = S.c128ToArr t
          val uArr = triSqrtC128 (n, tArr)
          val uT = S.c128ArrToTensor (n, n, uArr)
          val zH = Tensor.conj (I.permute (z, [1, 0]))
        in
          Blas.matmul (Blas.matmul (z, uT), zH)
        end
    end

  (* ---- Inverse Scaling-and-Squaring Schur Matrix Logarithm (logm) ---- *)

  (* 8-point Gauss-Legendre nodes & weights mapped to [0, 1] *)
  val glNodes8 : real list =
    [0.019855071751231884, 0.10166676129318663, 0.2372337950418355, 0.40828267875217506,
     0.5917173212478249,   0.7627662049581645,  0.8983332387068134, 0.9801449282487681]
  val glWeights8 : real list =
    [0.05061426814518813, 0.11119051722668723, 0.15685332293894364, 0.18134189168918098,
     0.18134189168918098, 0.15685332293894364, 0.11119051722668723, 0.05061426814518813]

  fun cLn ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    let
      val r = C.cHypot (re, im)
    in
      if Real.== (r, 0.0) then
        TensorError.fail (TensorError.SingularMatrix, "logm: matrix is singular (zero eigenvalue)")
      else
        {re = Math.ln r, im = Math.atan2 (im, re)}
    end

  fun logm2DC128 (a : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val {t, z, ...} = Q.schurComplex2DC128 a
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
          val tArr0 = S.c128ToArr t
          (* Check non-singularity on diagonal of T *)
          val () =
            let fun chk i = if i >= n then () else
                  if C.cAbs (getZ (tArr0, i, i)) <= 1.0e~300 then
                    TensorError.fail (TensorError.SingularMatrix, "logm: matrix is singular")
                  else chk (i + 1)
            in chk 0 end

          fun normMinusI (arr : RealArray.array) : real =
            let
              fun colMax (c, best) =
                if c >= n then best
                else
                  let
                    fun sumR (r, acc) =
                      if r >= n then acc
                      else
                        let val z = getZ (arr, r, c)
                            val d = if r = c then C.cSub (z, C.cOne ()) else z
                        in sumR (r + 1, acc + C.cAbs d) end
                  in colMax (c + 1, Real.max (best, sumR (0, 0.0))) end
            in colMax (0, 0.0) end

          fun scaleLoop (s : int, curArr : RealArray.array) : int * RealArray.array =
            if normMinusI curArr <= 0.25 orelse s >= 40 then (s, curArr)
            else scaleLoop (s + 1, triSqrtC128 (n, curArr))
          val (sPow, tRootArr) = scaleLoop (0, tArr0)
          val tRoot = S.c128ArrToTensor (n, n, tRootArr)
          val id = Tensor.identity TensorDtype.c128 n
          val x = Tensor.sub (tRoot, id)

          (* Upper-triangular solve (I + node * X) * Y = X *)
          fun solveUpper (node : real) : Tensor.c128 =
            let
              val mMat = Tensor.add (id, Tensor.mul (Tensor.scalar TensorDtype.c128 {re = node, im = 0.0}, x))
              val res = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = C.cOne ()} (mMat, x)
            in
              res
            end
          val logRootInit = ListPair.foldl (fn (nd, wt, acc) =>
            Tensor.add (acc, Tensor.mul (Tensor.scalar TensorDtype.c128 {re = wt, im = 0.0}, solveUpper nd)))
            (Tensor.zeros TensorDtype.c128 [n, n]) (glNodes8, glWeights8)

          (* Replace diagonal with exact cLn(tRoot[i, i]) for maximal precision *)
          val logArr = S.c128ToArr logRootInit
          val () =
            let fun fixD i = if i >= n then () else (setZ (logArr, i, i, cLn (getZ (tRootArr, i, i))); fixD (i + 1))
            in fixD 0 end
          val scale2 = Math.pow (2.0, Real.fromInt sPow)
          val logT = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = scale2, im = 0.0}, S.c128ArrToTensor (n, n, logArr))
          val zH = Tensor.conj (I.permute (z, [1, 0]))
        in
          Blas.matmul (Blas.matmul (z, logT), zH)
        end
    end

  (* ---- Matrix Power, Polar Decomposition, Sylvester & Lyapunov ---- *)

  fun matrixPower2D (a : 'a Tensor.t, k : int) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val n = I.dim (a, 0)
      fun powPos (base : 'a Tensor.t, e : int, acc : 'a Tensor.t) : 'a Tensor.t =
        if e = 0 then acc
        else
          let
            val acc' = if e mod 2 = 1 then Blas.matmul (acc, base) else acc
            val e' = e div 2
          in
            if e' = 0 then acc'
            else powPos (Blas.matmul (base, base), e', acc')
          end
      val id = Tensor.identity dt n
    in
      if k = 0 then id
      else if k > 0 then powPos (a, k, id)
      else
        let
          val isC = D.isComplex (D.id dt)
          val aInv =
            if isC then
              Tensor.cast dt (C.solve2DC128 (Tensor.cast TensorDtype.c128 a, Tensor.identity TensorDtype.c128 n))
            else
              Tensor.cast dt (C.solve2DF64 (Tensor.cast TensorDtype.f64 a, Tensor.identity TensorDtype.f64 n))
        in
          if k = ~1 then aInv
          else
            (* Handle even Int.minInt cleanly *)
            let
              val half = Int.~ (k div 2)
              val odd = if k mod 2 <> 0 then true else false
              val pHalf = powPos (aInv, half, id)
              val pSq = Blas.matmul (pHalf, pHalf)
            in
              if odd then Blas.matmul (pSq, aInv) else pSq
            end
        end
    end

  fun polar2D (side : Blas.side, a : 'a Tensor.t) : {u : 'a Tensor.t, p : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
    in
      if m = 0 orelse n = 0 then
        let val pDim = case side of Blas.Right => n | Blas.Left => m
        in {u = Tensor.zeros dt [m, n], p = Tensor.zeros dt [pDim, pDim]} end
      else if isC then
        let
          val mat = I.reshape (aC128, [m, n])
          val {u = uS, s, vh} = S.svd2DC128 (true, C.SvdReduced, C.SvdBidiagQr, mat)
          val u = Blas.matmul (uS, vh)
          val sDiag = Tensor.cast TensorDtype.c128 (Tensor.tabulate TensorDtype.f64 ([k, 1], fn [i, _] => Tensor.get (s, [i]) | _ => 0.0))
          val p =
            case side of
              Blas.Right => Blas.matmul (Tensor.conj (I.permute (vh, [1, 0])), Tensor.mul (sDiag, vh))
            | Blas.Left => Blas.matmul (uS, Tensor.mul (sDiag, Tensor.conj (I.permute (uS, [1, 0]))))
        in
          {u = Tensor.cast dt u, p = Tensor.cast dt p}
        end
      else
        let
          val mat = I.reshape (a64, [m, n])
          val {u = uS, s, vh} = S.svd2DF64 (true, C.SvdReduced, C.SvdBidiagQr, mat)
          val u = Blas.matmul (uS, vh)
          val sCol = Tensor.tabulate TensorDtype.f64 ([k, 1], fn [i, _] => Tensor.get (s, [i]) | _ => 0.0)
          val p =
            case side of
              Blas.Right => Blas.matmul (I.permute (vh, [1, 0]), Tensor.mul (sCol, vh))
            | Blas.Left => Blas.matmul (uS, Tensor.mul (sCol, I.permute (uS, [1, 0])))
        in
          {u = Tensor.cast dt u, p = Tensor.cast dt p}
        end
    end

  (* ---- Bartels-Stewart Sylvester & Lyapunov Equations ---- *)

  fun sylvester2DC128 (a : Tensor.c128, b : Tensor.c128, c : Tensor.c128) : Tensor.c128 =
    let
      val m = I.dim (a, 0)
      val n = I.dim (b, 0)
    in
      if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.c128 [m, n]
      else
        let
          val {t = sMat, z = uMat, ...} = Q.schurComplex2DC128 a
          val {t = tMat, z = vMat, ...} = Q.schurComplex2DC128 b
          val uH = Tensor.conj (I.permute (uMat, [1, 0]))
          val vH = Tensor.conj (I.permute (vMat, [1, 0]))
          val fMat = Blas.matmul (Blas.matmul (uH, c), vMat)
          val sArr = S.c128ToArr sMat
          val tArr = S.c128ToArr tMat
          val yArr = S.c128ToArr fMat
          fun getZ (arr, cols, r, col) = let val p = 2 * (r * cols + col) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, cols, r, col, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * cols + col) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

          fun solveCol j =
            if j >= n then ()
            else
              let
                val tjj = getZ (tArr, n, j, j)
                fun solveRow i =
                  if i < 0 then ()
                  else
                    let
                      fun sumS (k, acc) = if k >= m then acc else sumS (k + 1, C.cAdd (acc, C.cMul (getZ (sArr, m, i, k), getZ (yArr, n, k, j))))
                      fun sumT (l, acc) = if l >= j then acc else sumT (l + 1, C.cAdd (acc, C.cMul (getZ (yArr, n, i, l), getZ (tArr, n, l, j))))
                      val rhs = C.cSub (getZ (yArr, n, i, j), C.cAdd (sumS (i + 1, C.cZero ()), sumT (0, C.cZero ())))
                      val sii = getZ (sArr, m, i, i)
                      val diag = C.cAdd (sii, tjj)
                      val () =
                        if C.cAbs diag <= machEps * Real.max (1.0, C.cAbs sii + C.cAbs tjj) then
                          TensorError.fail (TensorError.SingularMatrix, "sylvester: spectra of A and -B overlap")
                        else ()
                    in
                      setZ (yArr, n, i, j, C.cDiv (rhs, diag));
                      solveRow (i - 1)
                    end
              in
                solveRow (m - 1);
                solveCol (j + 1)
              end
          val () = solveCol 0
          val yMat = S.c128ArrToTensor (m, n, yArr)
        in
          Blas.matmul (Blas.matmul (uMat, yMat), vH)
        end
    end

  fun lyapunovDiscrete2DC128 (a : Tensor.c128, q : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val {t = sMat, z = uMat, ...} = Q.schurComplex2DC128 a
          val uH = Tensor.conj (I.permute (uMat, [1, 0]))
          val fMat = Blas.matmul (Blas.matmul (uH, q), uMat)
          val sArr = S.c128ToArr sMat
          val yArr = S.c128ToArr fMat
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

          fun loopI i =
            if i < 0 then ()
            else
              let
                fun loopJ j =
                  if j < 0 then ()
                  else
                    let
                      val sii = getZ (sArr, i, i)
                      val sjjC = C.cConj (getZ (sArr, j, j))
                      fun sumPQ (p, acc) =
                        if p >= n then acc
                        else
                          let
                            val sip = getZ (sArr, i, p)
                            fun sumQ (qv, accQ) =
                              if qv >= n then accQ
                              else if p = i andalso qv = j then sumQ (qv + 1, accQ)
                              else
                                let val term = C.cMul (C.cMul (sip, getZ (yArr, p, qv)), C.cConj (getZ (sArr, j, qv)))
                                in sumQ (qv + 1, C.cAdd (accQ, term)) end
                          in
                            sumPQ (p + 1, sumQ (j, acc))
                          end
                      val rhs = C.cAdd (getZ (yArr, i, j), sumPQ (i, C.cZero ()))
                      val diag = C.cSub (C.cOne (), C.cMul (sii, sjjC))
                      val () =
                        if C.cAbs diag <= machEps * Real.max (1.0, C.cAbs sii * C.cAbs sjjC) then
                          TensorError.fail (TensorError.SingularMatrix, "lyapunovDiscrete: conjugate-reciprocal eigenvalue pair encountered")
                        else ()
                    in
                      setZ (yArr, i, j, C.cDiv (rhs, diag));
                      loopJ (j - 1)
                    end
              in
                loopJ (n - 1);
                loopI (i - 1)
              end
          val () = loopI (n - 1)
          val yMat = S.c128ArrToTensor (n, n, yArr)
        in
          Blas.matmul (Blas.matmul (uMat, yMat), uH)
        end
    end
end
