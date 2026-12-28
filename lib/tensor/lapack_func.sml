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

  fun matOneNormScaledF64 (n : int, a : Tensor.f64) : real * real =
    if n = 0 then (0.0, 0.0)
    else
      let
        val absA = Tensor.abs a
        val maxAbs = Tensor.item (Tensor.max {axes = NONE, keepdims = false} absA)
      in
        if Real.== (maxAbs, 0.0) then (0.0, 0.0)
        else
          let
            val scaledAbs = Tensor.mul (Tensor.scalar TensorDtype.f64 (1.0 / maxAbs), absA)
            val colSums = Tensor.sum {axes = SOME [0], keepdims = false} scaledAbs
            val scaledNrm = Tensor.item (Tensor.max {axes = NONE, keepdims = false} colSums)
          in
            (maxAbs, scaledNrm)
          end
      end

  fun matOneNormScaledC128 (n : int, a : Tensor.c128) : real * real =
    if n = 0 then (0.0, 0.0)
    else
      let
        val absA = Tensor.absC128 a
        val maxAbs = Tensor.item (Tensor.max {axes = NONE, keepdims = false} absA)
      in
        if Real.== (maxAbs, 0.0) then (0.0, 0.0)
        else
          let
            val scaledAbs = Tensor.mul (Tensor.scalar TensorDtype.f64 (1.0 / maxAbs), absA)
            val colSums = Tensor.sum {axes = SOME [0], keepdims = false} scaledAbs
            val scaledNrm = Tensor.item (Tensor.max {axes = NONE, keepdims = false} colSums)
          in
            (maxAbs, scaledNrm)
          end
      end

  fun scaleByNegPow2F64 (a : Tensor.f64, negExp : int) : Tensor.f64 =
    if negExp <= 0 then a
    else if negExp <= 1020 then
      Tensor.mul (Tensor.scalar TensorDtype.f64 (Math.pow (2.0, Real.fromInt (~negExp))), a)
    else
      let
        val half = Tensor.mul (Tensor.scalar TensorDtype.f64 (Math.pow (2.0, ~512.0)), a)
      in
        scaleByNegPow2F64 (half, negExp - 512)
      end

  fun scaleByNegPow2C128 (a : Tensor.c128, negExp : int) : Tensor.c128 =
    if negExp <= 0 then a
    else if negExp <= 1020 then
      Tensor.mul (Tensor.scalar TensorDtype.c128 {re = Math.pow (2.0, Real.fromInt (~negExp)), im = 0.0}, a)
    else
      let
        val half = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = Math.pow (2.0, ~512.0), im = 0.0}, a)
      in
        scaleByNegPow2C128 (half, negExp - 512)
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
            else if k + 2 > m then List.rev (cur :: acc)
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
            else if k + 2 > m then List.rev (cur :: acc)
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
          val (maxAbs, scaledNrm) = matOneNormScaledF64 (n, a)
        in
          if Real.== (maxAbs, 0.0) then Tensor.identity TensorDtype.f64 n
          else
            let
              val nrm = maxAbs * scaledNrm
              fun sqLoop (s, mat) = if s <= 0 then mat else sqLoop (s - 1, Blas.matmul (mat, mat))
            in
              if Real.isFinite nrm andalso nrm <= theta3 then expmPadeF64 (3, a)
              else if Real.isFinite nrm andalso nrm <= theta5 then expmPadeF64 (5, a)
              else if Real.isFinite nrm andalso nrm <= theta7 then expmPadeF64 (7, a)
              else if Real.isFinite nrm andalso nrm <= theta9 then expmPadeF64 (9, a)
              else
                let
                  val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln theta13) / Math.ln 2.0
                  val sClamped = Int.max (0, Real.ceil log2Ratio)
                  val aS = scaleByNegPow2F64 (a, sClamped)
                  val r = expmPadeF64 (13, aS)
                in
                  sqLoop (sClamped, r)
                end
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
          val (maxAbs, scaledNrm) = matOneNormScaledC128 (n, a)
        in
          if Real.== (maxAbs, 0.0) then Tensor.identity TensorDtype.c128 n
          else
            let
              val nrm = maxAbs * scaledNrm
              fun sqLoop (s, mat) = if s <= 0 then mat else sqLoop (s - 1, Blas.matmul (mat, mat))
            in
              if Real.isFinite nrm andalso nrm <= theta3 then expmPadeC128 (3, a)
              else if Real.isFinite nrm andalso nrm <= theta5 then expmPadeC128 (5, a)
              else if Real.isFinite nrm andalso nrm <= theta7 then expmPadeC128 (7, a)
              else if Real.isFinite nrm andalso nrm <= theta9 then expmPadeC128 (9, a)
              else
                let
                  val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln theta13) / Math.ln 2.0
                  val sClamped = Int.max (0, Real.ceil log2Ratio)
                  val aS = scaleByNegPow2C128 (a, sClamped)
                  val r = expmPadeC128 (13, aS)
                in
                  sqLoop (sClamped, r)
                end
            end
        end
    end

  (* ---- Bjorck-Hammarling Triangular Square Root & Principal sqrtm ---- *)

  fun triSqrtC128 (tScale : real, n : int, tArr : RealArray.array) : RealArray.array =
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
                    if Real.== (C.cAbs den, 0.0) then
                      if C.cAbs num > 64.0 * machEps * tScale then
                        TensorError.fail (TensorError.SingularMatrix,
                          "sqrtm: matrix has no square root (singular defective block)")
                      else C.cZero ()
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
          val scaleT = S.scaleDownC128Arr (n * n, tArr)
        in
          if Real.== (scaleT, 0.0) then Tensor.zeros TensorDtype.c128 [n, n]
          else
            let
              val uArr = triSqrtC128 (1.0, n, tArr)
              val rootScale = Math.sqrt scaleT
              val () =
                if Real.== (rootScale, 1.0) then ()
                else
                  let fun sc i = if i >= 2 * n * n then () else (RealArray.update (uArr, i, RealArray.sub (uArr, i) * rootScale); sc (i + 1))
                  in sc 0 end
              val uT = S.c128ArrToTensor (n, n, uArr)
              val zH = Tensor.conj (I.permute (z, [1, 0]))
            in
              Blas.matmul (Blas.matmul (z, uT), zH)
            end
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
        let
          val arg =
            if Real.== (im, 0.0) then (if re < 0.0 then Math.pi else 0.0)
            else Math.atan2 (im, re)
        in
          {re = Math.ln r, im = arg}
        end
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
          (* Check non-singularity on diagonal of T and compute geometric mean scale *)
          fun diagLogSum (i, acc) =
            if i >= n then acc
            else
              let val dAbs = C.cAbs (getZ (tArr0, i, i))
              in
                if Real.== (dAbs, 0.0) then
                  TensorError.fail (TensorError.SingularMatrix, "logm: matrix is singular")
                else diagLogSum (i + 1, acc + Math.ln dAbs)
              end
          val logGeom = diagLogSum (0, 0.0) / Real.fromInt n
          fun maxAbsEntry (arr : RealArray.array) : real =
            let
              fun lp (idx, mx) =
                if idx >= n * n then mx
                else lp (idx + 1, Real.max (mx, C.cHypot (RealArray.sub (arr, 2 * idx), RealArray.sub (arr, 2 * idx + 1))))
            in lp (0, 0.0) end
          val maxT0 = maxAbsEntry tArr0
          (* Clamp scaling so off-diagonal entries cannot overflow while centering diagonal near 1 *)
          val maxLogT = Math.ln maxT0
          val scaleLog = if maxLogT - logGeom > 600.0 then maxLogT - 600.0 else logGeom
          val halfFactor = Math.exp (~0.5 * scaleLog)
          val tScaled = RealArray.tabulate (2 * n * n, fn idx =>
            (RealArray.sub (tArr0, idx) * halfFactor) * halfFactor)

          fun normMinusI (arr : RealArray.array) : real =
            let
              fun colMax (c, best) =
                if c >= n then best
                else
                  let
                    fun sumR (r, acc) =
                      if r >= n then acc
                      else
                        let val zv = getZ (arr, r, c)
                            val d = if r = c then C.cSub (zv, C.cOne ()) else zv
                        in sumR (r + 1, acc + C.cAbs d) end
                  in colMax (c + 1, Real.max (best, sumR (0, 0.0))) end
            in colMax (0, 0.0) end

          fun scaleLoop (s : int, curArr : RealArray.array) : int * RealArray.array =
            if normMinusI curArr <= 0.25 orelse s >= 52 then (s, curArr)
            else scaleLoop (s + 1, triSqrtC128 (maxAbsEntry curArr, n, curArr))
          val (sPow, tRootArr) = scaleLoop (0, tScaled)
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

          (* Scale by 2^sPow and replace diagonal with exact cLn(tArr0[i, i]) for full precision *)
          val scale2 = Math.pow (2.0, Real.fromInt sPow)
          val logArr = S.c128ToArr (Tensor.mul (Tensor.scalar TensorDtype.c128 {re = scale2, im = 0.0}, logRootInit))
          val () =
            let fun fixD i = if i >= n then () else (setZ (logArr, i, i, cLn (getZ (tArr0, i, i))); fixD (i + 1))
            in fixD 0 end
          val logT = S.c128ArrToTensor (n, n, logArr)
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
            (* Use quot/rem (truncating toward 0) so negative odd k and even Int.minInt are both exact *)
            let
              val half = Int.~ (Int.quot (k, 2))
              val odd = Int.rem (k, 2) <> 0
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
          val normS = S.scaledF64Norm (2 * m * m, fn idx => RealArray.sub (sArr, idx))
          val normT = S.scaledF64Norm (2 * n * n, fn idx => RealArray.sub (tArr, idx))
          val sTol = machEps * (normS + normT)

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
                      val diagTol = Real.max (sTol, machEps * (C.cAbs sii + C.cAbs tjj))
                      val () =
                        if C.cAbs diag <= diagTol then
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
          (* ysArr[p, j] = sum_{qv = j}^{n-1} Y[p, qv] * conj(S[j, qv]) for O(n^3) solve *)
          val ysArr = RealArray.array (2 * n * n, 0.0)
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

          fun loopI i =
            if i < 0 then ()
            else
              let
                val sii = getZ (sArr, i, i)
                val aSii = C.cAbs sii
                fun loopJ j =
                  if j < 0 then ()
                  else
                    let
                      val sjjC = C.cConj (getZ (sArr, j, j))
                      val aSjj = C.cAbs sjjC
                      fun sumBelow (p, acc) =
                        if p >= n then acc
                        else sumBelow (p + 1, C.cAdd (acc, C.cMul (getZ (sArr, i, p), getZ (ysArr, p, j))))
                      fun sumRow (qv, acc) =
                        if qv >= n then acc
                        else sumRow (qv + 1, C.cAdd (acc, C.cMul (getZ (yArr, i, qv), C.cConj (getZ (sArr, j, qv)))))
                      val accAll = C.cAdd (sumBelow (i + 1, C.cZero ()), C.cMul (sii, sumRow (j + 1, C.cZero ())))
                      val rhs = C.cAdd (getZ (yArr, i, j), accAll)
                      val yij =
                        if aSii > 1.0e150 andalso aSjj > 1.0e150 then
                          (* |sii * conj(sjj)| > 1e300 >> 1: avoid overflow in 1 - sii*conj(sjj) *)
                          C.cDiv (C.cDiv (rhs, sii), C.cNeg sjjC)
                        else
                          let
                            val diag = C.cSub (C.cOne (), C.cMul (sii, sjjC))
                            val () =
                              if C.cAbs diag <= machEps * Real.max (1.0, aSii * aSjj) then
                                TensorError.fail (TensorError.SingularMatrix,
                                  "lyapunovDiscrete: conjugate-reciprocal eigenvalue pair encountered")
                              else ()
                          in
                            C.cDiv (rhs, diag)
                          end
                    in
                      setZ (yArr, i, j, yij);
                      loopJ (j - 1)
                    end
                fun fillYS j =
                  if j >= n then ()
                  else
                    let
                      fun sumQ (qv, acc) =
                        if qv >= n then acc
                        else sumQ (qv + 1, C.cAdd (acc, C.cMul (getZ (yArr, i, qv), C.cConj (getZ (sArr, j, qv)))))
                    in
                      setZ (ysArr, i, j, sumQ (j, C.cZero ()));
                      fillYS (j + 1)
                    end
              in
                loopJ (n - 1);
                fillYS 0;
                loopI (i - 1)
              end
          val () = loopI (n - 1)
          val yMat = S.c128ArrToTensor (n, n, yArr)
        in
          Blas.matmul (Blas.matmul (uMat, yMat), uH)
        end
    end
end
