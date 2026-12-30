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

  (* ====================================================================== *)
  (* Pillar 2 (P2.M4): sinm/cosm/sinhm/coshm, real matrix power A^p,        *)
  (* Davies-Higham Schur-Parlett funm, Al-Mohy-Higham Frechet derivatives   *)
  (* & Higham-Tisseur 1-norm condition estimators, and CARE/DARE Riccati.   *)
  (* ====================================================================== *)

  (* ---- Trigonometric & Hyperbolic Matrix Functions (`F01`, Al-Mohy-Higham-Relton) ---- *)

  fun sinCosm2DF64 (a : Tensor.f64) : {sin : Tensor.f64, cos : Tensor.f64} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {sin = Tensor.zeros TensorDtype.f64 [0, 0], cos = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        let
          val id = Tensor.identity TensorDtype.f64 n
          val (maxAbs, scaledNrm) = matOneNormScaledF64 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {sin = Tensor.zeros TensorDtype.f64 [n, n], cos = id}
          else
            let
              val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln 0.25) / Math.ln 2.0
              val s = Int.max (0, Real.ceil log2Ratio)
              val x = scaleByNegPow2F64 (a, s)
              val x2 = Blas.matmul (x, x)
              fun sc (c : real, m : Tensor.f64) = Tensor.mul (Tensor.scalar TensorDtype.f64 c, m)
              (* Horner evaluation of cos(X) = sum_{k=0}^8 (-1)^k X^{2k}/(2k)! and
                 sin(X) = X * sum_{k=0}^8 (-1)^k X^{2k}/(2k+1)! *)
              fun hornerCos (k, acc) =
                if k < 0 then acc
                else
                  let
                    val denom = Real.fromInt ((2 * k + 1) * (2 * k + 2))
                  in hornerCos (k - 1, Tensor.sub (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              fun hornerSin (k, acc) =
                if k < 0 then acc
                else
                  let
                    val denom = Real.fromInt ((2 * k + 2) * (2 * k + 3))
                  in hornerSin (k - 1, Tensor.sub (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              val c0 = hornerCos (7, id)
              val s0 = Blas.matmul (x, hornerSin (7, id))
              fun dbl (k, sk, ck) =
                if k <= 0 then {sin = sk, cos = ck}
                else
                  let
                    val sNext = sc (2.0, Blas.matmul (sk, ck))
                    val cNext = Tensor.sub (sc (2.0, Blas.matmul (ck, ck)), id)
                  in dbl (k - 1, sNext, cNext) end
            in
              dbl (s, s0, c0)
            end
        end
    end

  fun sinCosm2DC128 (a : Tensor.c128) : {sin : Tensor.c128, cos : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {sin = Tensor.zeros TensorDtype.c128 [0, 0], cos = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val id = Tensor.identity TensorDtype.c128 n
          val (maxAbs, scaledNrm) = matOneNormScaledC128 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {sin = Tensor.zeros TensorDtype.c128 [n, n], cos = id}
          else
            let
              val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln 0.25) / Math.ln 2.0
              val s = Int.max (0, Real.ceil log2Ratio)
              val x = scaleByNegPow2C128 (a, s)
              val x2 = Blas.matmul (x, x)
              fun sc (c : real, m : Tensor.c128) = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = c, im = 0.0}, m)
              fun hornerCos (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 1) * (2 * k + 2))
                  in hornerCos (k - 1, Tensor.sub (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              fun hornerSin (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 2) * (2 * k + 3))
                  in hornerSin (k - 1, Tensor.sub (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              val c0 = hornerCos (7, id)
              val s0 = Blas.matmul (x, hornerSin (7, id))
              fun dbl (k, sk, ck) =
                if k <= 0 then {sin = sk, cos = ck}
                else
                  let
                    val sNext = sc (2.0, Blas.matmul (sk, ck))
                    val cNext = Tensor.sub (sc (2.0, Blas.matmul (ck, ck)), id)
                  in dbl (k - 1, sNext, cNext) end
            in
              dbl (s, s0, c0)
            end
        end
    end

  fun sinhCoshm2DF64 (a : Tensor.f64) : {sinh : Tensor.f64, cosh : Tensor.f64} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {sinh = Tensor.zeros TensorDtype.f64 [0, 0], cosh = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        let
          val id = Tensor.identity TensorDtype.f64 n
          val (maxAbs, scaledNrm) = matOneNormScaledF64 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {sinh = Tensor.zeros TensorDtype.f64 [n, n], cosh = id}
          else
            let
              val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln 0.25) / Math.ln 2.0
              val s = Int.max (0, Real.ceil log2Ratio)
              val x = scaleByNegPow2F64 (a, s)
              val x2 = Blas.matmul (x, x)
              fun sc (c : real, m : Tensor.f64) = Tensor.mul (Tensor.scalar TensorDtype.f64 c, m)
              fun hornerCosh (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 1) * (2 * k + 2))
                  in hornerCosh (k - 1, Tensor.add (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              fun hornerSinh (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 2) * (2 * k + 3))
                  in hornerSinh (k - 1, Tensor.add (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              val c0 = hornerCosh (7, id)
              val s0 = Blas.matmul (x, hornerSinh (7, id))
              fun dbl (k, sk, ck) =
                if k <= 0 then {sinh = sk, cosh = ck}
                else
                  let
                    val sNext = sc (2.0, Blas.matmul (sk, ck))
                    val cNext = Tensor.sub (sc (2.0, Blas.matmul (ck, ck)), id)
                  in dbl (k - 1, sNext, cNext) end
            in
              dbl (s, s0, c0)
            end
        end
    end

  fun sinhCoshm2DC128 (a : Tensor.c128) : {sinh : Tensor.c128, cosh : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {sinh = Tensor.zeros TensorDtype.c128 [0, 0], cosh = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val id = Tensor.identity TensorDtype.c128 n
          val (maxAbs, scaledNrm) = matOneNormScaledC128 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {sinh = Tensor.zeros TensorDtype.c128 [n, n], cosh = id}
          else
            let
              val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln 0.25) / Math.ln 2.0
              val s = Int.max (0, Real.ceil log2Ratio)
              val x = scaleByNegPow2C128 (a, s)
              val x2 = Blas.matmul (x, x)
              fun sc (c : real, m : Tensor.c128) = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = c, im = 0.0}, m)
              fun hornerCosh (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 1) * (2 * k + 2))
                  in hornerCosh (k - 1, Tensor.add (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              fun hornerSinh (k, acc) =
                if k < 0 then acc
                else
                  let val denom = Real.fromInt ((2 * k + 2) * (2 * k + 3))
                  in hornerSinh (k - 1, Tensor.add (id, sc (1.0 / denom, Blas.matmul (x2, acc)))) end
              val c0 = hornerCosh (7, id)
              val s0 = Blas.matmul (x, hornerSinh (7, id))
              fun dbl (k, sk, ck) =
                if k <= 0 then {sinh = sk, cosh = ck}
                else
                  let
                    val sNext = sc (2.0, Blas.matmul (sk, ck))
                    val cNext = Tensor.sub (sc (2.0, Blas.matmul (ck, ck)), id)
                  in dbl (k - 1, sNext, cNext) end
            in
              dbl (s, s0, c0)
            end
        end
    end

  (* ---- Real Matrix Power A^p (`F01`, Higham-Lin Schur-Pade) ---- *)

  fun cExp ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    let val er = Math.exp re
    in {re = er * Math.cos im, im = er * Math.sin im} end

  fun matrixRealPower2DC128 (a : Tensor.c128, p : real) : Tensor.c128 =
    let
      val () = if not (Real.isFinite p) then TensorError.fail (TensorError.NonFiniteInput, "matrixRealPower: non-finite exponent") else ()
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else if Real.== (p, 0.0) then Tensor.identity TensorDtype.c128 n
      else if Real.abs p <= 1000000.0 andalso Real.== (p, Real.fromInt (Real.round p)) then
        matrixPower2D (a, Real.round p)
      else
        let
          val {t, z, ...} = Q.schurComplex2DC128 a
          fun getZ (arr, r, c) = let val pos = 2 * (r * n + c) in {re = RealArray.sub (arr, pos), im = RealArray.sub (arr, pos + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val pos = 2 * (r * n + c) in RealArray.update (arr, pos, re); RealArray.update (arr, pos + 1, im) end
          val tArr0 = S.c128ToArr t
          fun diagLogSum (i, acc) =
            if i >= n then acc
            else
              let val dAbs = C.cAbs (getZ (tArr0, i, i))
              in
                if Real.== (dAbs, 0.0) then
                  TensorError.fail (TensorError.SingularMatrix, "matrixRealPower: matrix is singular for non-integer exponent")
                else diagLogSum (i + 1, acc + Math.ln dAbs)
              end
          val logGeom = diagLogSum (0, 0.0) / Real.fromInt n
          fun maxAbsEntry arr =
            let fun lp (i, mx) = if i >= n * n then mx else lp (i + 1, Real.max (mx, C.cHypot (RealArray.sub (arr, 2 * i), RealArray.sub (arr, 2 * i + 1))))
            in lp (0, 0.0) end
          val maxT0 = maxAbsEntry tArr0
          val scaleLog = if Math.ln maxT0 - logGeom > 600.0 then Math.ln maxT0 - 600.0 else logGeom
          val halfFactor = Math.exp (~0.5 * scaleLog)
          val tScaled = RealArray.tabulate (2 * n * n, fn idx => (RealArray.sub (tArr0, idx) * halfFactor) * halfFactor)

          val kInt = if Real.abs p <= 1000000.0 then Real.round p else 0
          val qFrac = p - Real.fromInt kInt
          fun normMinusI arr =
            let
              fun colMax (c, best) = if c >= n then best else
                let
                  fun sumR (r, acc) = if r >= n then acc else
                    let val zv = getZ (arr, r, c) val d = if r = c then C.cSub (zv, C.cOne ()) else zv
                    in sumR (r + 1, acc + C.cAbs d) end
                in colMax (c + 1, Real.max (best, sumR (0, 0.0))) end
            in colMax (0, 0.0) end
          fun scaleLoop (s, curArr) =
            if normMinusI curArr <= 0.125 orelse s >= 52 then (s, curArr)
            else scaleLoop (s + 1, triSqrtC128 (maxAbsEntry curArr, n, curArr))
          val (sPow, tRootArr) = scaleLoop (0, tScaled)
          val tRoot = S.c128ArrToTensor (n, n, tRootArr)
          val id = Tensor.identity TensorDtype.c128 n
          val x = Tensor.sub (tRoot, id)
          (* Evaluate (I + X)^qFrac via degree-22 binomial Taylor Horner *)
          fun sc (c : real, m : Tensor.c128) = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = c, im = 0.0}, m)
          fun hornerBinom (j, acc) =
            if j <= 0 then acc
            else
              let val coef = (qFrac - Real.fromInt (j - 1)) / Real.fromInt j
              in hornerBinom (j - 1, Tensor.add (id, sc (coef, Blas.matmul (x, acc)))) end
          val u0 = hornerBinom (22, id)
          fun sqLoop (s, m) = if s <= 0 then m else sqLoop (s - 1, Blas.matmul (m, m))
          val tScQ = sqLoop (sPow, u0)
          val tQ = sc (Math.exp (qFrac * scaleLog), tScQ)
          val tP0 = if kInt = 0 then tQ else Blas.matmul (matrixPower2D (t, kInt), tQ)
          val tPArr = S.c128ToArr tP0
          val () =
            let fun fixD i = if i >= n then () else
                  let val lv = cLn (getZ (tArr0, i, i))
                  in setZ (tPArr, i, i, cExp (cScale (p, lv))); fixD (i + 1) end
            in fixD 0 end
          val tP = S.c128ArrToTensor (n, n, tPArr)
          val zH = Tensor.conj (I.permute (z, [1, 0]))
        in
          Blas.matmul (Blas.matmul (z, tP), zH)
        end
    end

  (* ---- Davies-Higham (2003) Schur-Parlett General Matrix Function (`funm`) ---- *)

  fun funm2DC128 (f : TensorDtype.complex128 -> TensorDtype.complex128,
                  derivOpt : (int * TensorDtype.complex128 -> TensorDtype.complex128) option,
                  a : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val {t = t0, z = z0, ...} = Q.schurComplex2DC128 a
          val tArr = S.c128ToArr t0
          val zArr = S.c128ToArr z0
          fun getZ (arr, cols, r, c) = let val p = 2 * (r * cols + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, cols, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * cols + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

          (* Step 1: Confluent-eigenvalue single-linkage clustering with delta = 0.1 *)
          val delta = 0.1
          val eig0 = Array.tabulate (n, fn i => getZ (tArr, n, i, i))
          val cid = Array.tabulate (n, fn i => i)
          val () =
            let
              fun merge i = if i >= n then () else
                let
                  fun inner j = if j >= n then () else
                    (if C.cAbs (C.cSub (Array.sub (eig0, i), Array.sub (eig0, j))) <= delta then
                       let
                         val ci = Array.sub (cid, i)
                         val cj = Array.sub (cid, j)
                         val keep = Int.min (ci, cj)
                         val drop = Int.max (ci, cj)
                         fun relabel k = if k >= n then () else
                           (if Array.sub (cid, k) = drop then Array.update (cid, k, keep) else (); relabel (k + 1))
                       in if ci <> cj then relabel 0 else () end
                     else ();
                     inner (j + 1))
                in inner (i + 1); merge (i + 1) end
            in merge 0 end

          (* Step 2: Reorder Schur form via Q.swapComplexSchur1x1 so equal cluster ids are contiguous *)
          val () =
            let
              fun pass i = if i >= n then () else
                let
                  fun bubble j =
                    if j <= 0 then ()
                    else if Array.sub (cid, j) < Array.sub (cid, j - 1) then
                      let
                        val tmp = Array.sub (cid, j)
                        val () = Array.update (cid, j, Array.sub (cid, j - 1))
                        val () = Array.update (cid, j - 1, tmp)
                        val () = Q.swapComplexSchur1x1 (n, tArr, zArr, j - 1)
                      in bubble (j - 1) end
                    else ()
                in bubble i; pass (i + 1) end
            in pass 1 end

          (* Build list of contiguous blocks (startIdx, blockSize) *)
          fun findBlocks (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val c = Array.sub (cid, i)
                fun scan j = if j < n andalso Array.sub (cid, j) = c then scan (j + 1) else j
                val jEnd = scan (i + 1)
              in findBlocks (jEnd, (i, jEnd - i) :: acc) end
          val blocks = Array.fromList (findBlocks (0, []))
          val nBlks = Array.length blocks

          val fArr = RealArray.array (2 * n * n, 0.0)
          fun copySubT (r0, c0, nr, nc) : RealArray.array =
            let
              val out = RealArray.array (2 * nr * nc, 0.0)
              fun lpR r = if r >= nr then () else
                let fun lpC c = if c >= nc then () else
                      (setZ (out, nc, r, c, getZ (tArr, n, r0 + r, c0 + c)); lpC (c + 1))
                in lpC 0; lpR (r + 1) end
            in lpR 0; out end
          fun writeSubF (r0, c0, nr, nc, sub : RealArray.array) : unit =
            let
              fun lpR r = if r >= nr then () else
                let fun lpC c = if c >= nc then () else
                      (setZ (fArr, n, r0 + r, c0 + c, getZ (sub, nc, r, c)); lpC (c + 1))
                in lpC 0; lpR (r + 1) end
            in lpR 0 end

          (* Step 3: Evaluate each diagonal cluster block F_kk = f(T_kk) *)
          fun evalDiagBlock (b0 : int, r : int) : unit =
            if r = 1 then
              let
                val fv = f (getZ (tArr, n, b0, b0))
                val () = if not (Real.isFinite (#re fv) andalso Real.isFinite (#im fv)) then
                           TensorError.fail (TensorError.NonFiniteInput, "funm: scalar function returned non-finite value")
                         else ()
              in setZ (fArr, n, b0, b0, fv) end
            else
              let
                val tBlk = S.c128ArrToTensor (r, r, copySubT (b0, b0, r, r))
                val sumEig =
                  let fun lp (i, acc) = if i >= r then acc else lp (i + 1, C.cAdd (acc, getZ (tArr, n, b0 + i, b0 + i)))
                  in lp (0, C.cZero ()) end
                val sigma = cScale (1.0 / Real.fromInt r, sumEig)
                val idR = Tensor.identity TensorDtype.c128 r
                val fBlkTen =
                  case derivOpt of
                    SOME derivFn =>
                      (* Exact Davies-Higham Taylor series sum_{k=0}^K (f^(k)(sigma)/k!) M^k *)
                      let
                        val mMat = Tensor.sub (tBlk, Tensor.mul (Tensor.scalar TensorDtype.c128 sigma, idR))
                        fun loop (k, fact, mPow, acc) =
                          if k >= 64 then acc
                          else
                            let
                              val dk = derivFn (k, sigma)
                              val coef = cScale (1.0 / fact, dk)
                              val term = Tensor.mul (Tensor.scalar TensorDtype.c128 coef, mPow)
                              val accNext = Tensor.add (acc, term)
                              val tNrm = Blas.geNorm Blas.MatNormInf term
                              val aNrm = Blas.geNorm Blas.MatNormInf accNext
                            in
                              if k >= r andalso tNrm <= machEps * Real.max (1.0, aNrm) then accNext
                              else
                                let
                                  val mNext = Blas.matmul (mPow, mMat)
                                in
                                  if Real.== (Blas.geNorm Blas.MatNormMax mNext, 0.0) then accNext
                                  else loop (k + 1, fact * Real.fromInt (k + 1), mNext, accNext)
                                end
                            end
                      in loop (0, 1.0, idR, Tensor.zeros TensorDtype.c128 [r, r]) end
                  | NONE =>
                      (* Matrix Cauchy contour integral (1/N) sum (z_j - sigma) f(z_j) (z_j I - T_kk)^{-1} *)
                      let
                        val maxEigDist =
                          let fun lp (i, mx) = if i >= r then mx else
                                lp (i + 1, Real.max (mx, C.cAbs (C.cSub (getZ (tArr, n, b0 + i, b0 + i), sigma))))
                          in lp (0, 0.0) end
                        val baseRad = Real.max (2.0 * maxEigDist + 1.0e~4,
                                                0.25 * Real.min (1.0, Real.max (0.04, C.cAbs sigma)))
                        val nPts = 64
                        fun tryRadius (rad : real, tries : int) : Tensor.c128 =
                          let
                            fun step (j, acc) =
                              if j >= nPts then SOME acc
                              else
                                let
                                  val theta = 2.0 * FloatConst.pi * Real.fromInt j / Real.fromInt nPts
                                  val dz = {re = rad * Math.cos theta, im = rad * Math.sin theta}
                                  val zj = C.cAdd (sigma, dz)
                                  val fz = f zj
                                in
                                  if not (Real.isFinite (#re fz) andalso Real.isFinite (#im fz)) then NONE
                                  else
                                    let
                                      val zIminusT = Tensor.sub (Tensor.mul (Tensor.scalar TensorDtype.c128 zj, idR), tBlk)
                                      val invM = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = C.cOne ()} (zIminusT, idR)
                                      val wt = C.cMul (dz, fz)
                                      val contrib = Tensor.mul (Tensor.scalar TensorDtype.c128 wt, invM)
                                    in step (j + 1, Tensor.add (acc, contrib)) end
                                end
                          in
                            case step (0, Tensor.zeros TensorDtype.c128 [r, r]) of
                              SOME tot => Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 1.0 / Real.fromInt nPts, im = 0.0}, tot)
                            | NONE =>
                                if tries > 0 andalso rad > 1.2 * maxEigDist + 1.0e~6 then
                                  tryRadius (0.5 * (rad + maxEigDist), tries - 1)
                                else
                                  TensorError.fail (TensorError.NonFiniteInput,
                                    "funm: scalar function non-finite on Cauchy contour around confluent block")
                          end
                      in tryRadius (baseRad, 10) end
                val fBlkArr = S.c128ToArr fBlkTen
                val () =
                  let fun fixD i = if i >= r then () else (setZ (fBlkArr, r, i, i, f (getZ (tArr, n, b0 + i, b0 + i))); fixD (i + 1))
                  in fixD 0 end
              in
                writeSubF (b0, b0, r, r, fBlkArr)
              end
          val () =
            let fun lp b = if b >= nBlks then () else (evalDiagBlock (Array.sub (blocks, b)); lp (b + 1))
            in lp 0 end

          (* Step 4: Block Parlett recurrence solving T_ii F_ij - F_ij T_jj = RHS_ij *)
          fun copySubF (r0, c0, nr, nc) : Tensor.c128 =
            Tensor.tabulate TensorDtype.c128 ([nr, nc], fn [r, c] => getZ (fArr, n, r0 + r, c0 + c) | _ => C.cZero ())
          fun copySubTTen (r0, c0, nr, nc) : Tensor.c128 =
            Tensor.tabulate TensorDtype.c128 ([nr, nc], fn [r, c] => getZ (tArr, n, r0 + r, c0 + c) | _ => C.cZero ())
          fun parlettJ j =
            if j >= nBlks then ()
            else
              let
                val (bj, rj) = Array.sub (blocks, j)
                val tjjArr = copySubT (bj, bj, rj, rj)
                val fjjTen = copySubF (bj, bj, rj, rj)
                fun parlettI i =
                  if i < 0 then ()
                  else
                    let
                      val (bi, ri) = Array.sub (blocks, i)
                      val tiiArr = copySubT (bi, bi, ri, ri)
                      val fiiTen = copySubF (bi, bi, ri, ri)
                      val tijTen = copySubTTen (bi, bj, ri, rj)
                      val rhs0 = Tensor.sub (Blas.matmul (fiiTen, tijTen), Blas.matmul (tijTen, fjjTen))
                      fun sumMid (k, acc) =
                        if k >= j then acc
                        else
                          let
                            val (bk, rk) = Array.sub (blocks, k)
                            val fik = copySubF (bi, bk, ri, rk)
                            val tkj = copySubTTen (bk, bj, rk, rj)
                            val tik = copySubTTen (bi, bk, ri, rk)
                            val fkj = copySubF (bk, bj, rk, rj)
                            val diff = Tensor.sub (Blas.matmul (fik, tkj), Blas.matmul (tik, fkj))
                          in sumMid (k + 1, Tensor.add (acc, diff)) end
                      val rhsTen = sumMid (i + 1, rhs0)
                      val fijArr = Q.solveComplexSchurSylvester (ri, tiiArr, rj, tjjArr, S.c128ToArr rhsTen)
                    in
                      writeSubF (bi, bj, ri, rj, fijArr);
                      parlettI (i - 1)
                    end
              in parlettI (j - 1); parlettJ (j + 1) end
          val () = parlettJ 1
          val fMat = S.c128ArrToTensor (n, n, fArr)
          val zMat = S.c128ArrToTensor (n, n, zArr)
          val zH = Tensor.conj (I.permute (zMat, [1, 0]))
        in
          Blas.matmul (Blas.matmul (zMat, fMat), zH)
        end
    end

  (* ---- Al-Mohy-Higham Frechet Derivatives & Higham-Tisseur 1-Norm Condition (`F01`) ---- *)

  fun expmPadeFrechetF64 (m : int, a : Tensor.f64, e : Tensor.f64) : {value : Tensor.f64, frechet : Tensor.f64} =
    let
      val n = I.dim (a, 0)
      val id = Tensor.identity TensorDtype.f64 n
      val b = padeCoeffs m
      fun sc (k, mat) = Tensor.mul (Tensor.scalar TensorDtype.f64 (RealVector.sub (b, k)), mat)
      val a2 = Blas.matmul (a, a)
      val m2 = Tensor.add (Blas.matmul (a, e), Blas.matmul (e, a))
      val (u, v, lu, lv) =
        if m = 3 orelse m = 5 orelse m = 7 orelse m = 9 then
          let
            fun buildP (k, ap, mp, accA, accM) =
              if k > m then (List.rev accA, List.rev accM)
              else if k + 2 > m then (List.rev (ap :: accA), List.rev (mp :: accM))
              else
                let
                  val apNext = Blas.matmul (ap, a2)
                  val mpNext = Tensor.add (Blas.matmul (ap, m2), Blas.matmul (mp, a2))
                in buildP (k + 2, apNext, mpNext, ap :: accA, mp :: accM) end
            val (aPows, mPows) = buildP (2, a2, m2, [id], [Tensor.zeros TensorDtype.f64 [n, n]])
            fun sumOdd (ps, k, acc) =
              case ps of [] => acc | p :: rest => if k > m then acc else sumOdd (rest, k + 2, Tensor.add (acc, sc (k, p)))
            fun sumEven (ps, k, acc) =
              case ps of [] => acc | p :: rest => if k > m then acc else sumEven (rest, k + 2, Tensor.add (acc, sc (k, p)))
            val zMat = Tensor.zeros TensorDtype.f64 [n, n]
            val uInner = sumOdd (aPows, 1, zMat)
            val luInner = sumOdd (mPows, 1, zMat)
            val u = Blas.matmul (a, uInner)
            val lu = Tensor.add (Blas.matmul (a, luInner), Blas.matmul (e, uInner))
            val v = sumEven (aPows, 0, zMat)
            val lv = sumEven (mPows, 0, zMat)
          in (u, v, lu, lv) end
        else
          (* m = 13 Paterson-Stockmeyer differentiated *)
          let
            val a4 = Blas.matmul (a2, a2)
            val a6 = Blas.matmul (a2, a4)
            val m4 = Tensor.add (Blas.matmul (a2, m2), Blas.matmul (m2, a2))
            val m6 = Tensor.add (Blas.matmul (a2, m4), Blas.matmul (m2, a4))
            val uHi = Tensor.add (Tensor.add (sc (13, a6), sc (11, a4)), sc (9, a2))
            val uLo = Tensor.add (Tensor.add (Tensor.add (sc (7, a6), sc (5, a4)), sc (3, a2)), sc (1, id))
            val w1 = Tensor.add (Blas.matmul (a6, uHi), uLo)
            val u = Blas.matmul (a, w1)
            val luHi = Tensor.add (Tensor.add (sc (13, m6), sc (11, m4)), sc (9, m2))
            val luLo = Tensor.add (Tensor.add (sc (7, m6), sc (5, m4)), sc (3, m2))
            val lw1 = Tensor.add (Tensor.add (Blas.matmul (a6, luHi), Blas.matmul (m6, uHi)), luLo)
            val lu = Tensor.add (Blas.matmul (a, lw1), Blas.matmul (e, w1))
            val vHi = Tensor.add (Tensor.add (sc (12, a6), sc (10, a4)), sc (8, a2))
            val vLo = Tensor.add (Tensor.add (Tensor.add (sc (6, a6), sc (4, a4)), sc (2, a2)), sc (0, id))
            val v = Tensor.add (Blas.matmul (a6, vHi), vLo)
            val lvHi = Tensor.add (Tensor.add (sc (12, m6), sc (10, m4)), sc (8, m2))
            val lvLo = Tensor.add (Tensor.add (sc (6, m6), sc (4, m4)), sc (2, m2))
            val lv = Tensor.add (Tensor.add (Blas.matmul (a6, lvHi), Blas.matmul (m6, vHi)), lvLo)
          in (u, v, lu, lv) end
      val lhs = Tensor.sub (v, u)
      val r = C.solve2DF64 (lhs, Tensor.add (v, u))
      val rhsL = Tensor.sub (Tensor.add (lv, lu), Blas.matmul (Tensor.sub (lv, lu), r))
      val l = C.solve2DF64 (lhs, rhsL)
    in
      {value = r, frechet = l}
    end

  fun expmPadeFrechetC128 (m : int, a : Tensor.c128, e : Tensor.c128) : {value : Tensor.c128, frechet : Tensor.c128} =
    let
      val n = I.dim (a, 0)
      val id = Tensor.identity TensorDtype.c128 n
      val b = padeCoeffs m
      fun sc (k, mat) = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = RealVector.sub (b, k), im = 0.0}, mat)
      val a2 = Blas.matmul (a, a)
      val m2 = Tensor.add (Blas.matmul (a, e), Blas.matmul (e, a))
      val (u, v, lu, lv) =
        if m = 3 orelse m = 5 orelse m = 7 orelse m = 9 then
          let
            fun buildP (k, ap, mp, accA, accM) =
              if k > m then (List.rev accA, List.rev accM)
              else if k + 2 > m then (List.rev (ap :: accA), List.rev (mp :: accM))
              else
                let
                  val apNext = Blas.matmul (ap, a2)
                  val mpNext = Tensor.add (Blas.matmul (ap, m2), Blas.matmul (mp, a2))
                in buildP (k + 2, apNext, mpNext, ap :: accA, mp :: accM) end
            val (aPows, mPows) = buildP (2, a2, m2, [id], [Tensor.zeros TensorDtype.c128 [n, n]])
            fun sumTerms (ps, k, acc) =
              case ps of [] => acc | p :: rest => if k > m then acc else sumTerms (rest, k + 2, Tensor.add (acc, sc (k, p)))
            val zMat = Tensor.zeros TensorDtype.c128 [n, n]
            val uInner = sumTerms (aPows, 1, zMat)
            val luInner = sumTerms (mPows, 1, zMat)
            val u = Blas.matmul (a, uInner)
            val lu = Tensor.add (Blas.matmul (a, luInner), Blas.matmul (e, uInner))
            val v = sumTerms (aPows, 0, zMat)
            val lv = sumTerms (mPows, 0, zMat)
          in (u, v, lu, lv) end
        else
          let
            val a4 = Blas.matmul (a2, a2)
            val a6 = Blas.matmul (a2, a4)
            val m4 = Tensor.add (Blas.matmul (a2, m2), Blas.matmul (m2, a2))
            val m6 = Tensor.add (Blas.matmul (a2, m4), Blas.matmul (m2, a4))
            val uHi = Tensor.add (Tensor.add (sc (13, a6), sc (11, a4)), sc (9, a2))
            val uLo = Tensor.add (Tensor.add (Tensor.add (sc (7, a6), sc (5, a4)), sc (3, a2)), sc (1, id))
            val w1 = Tensor.add (Blas.matmul (a6, uHi), uLo)
            val u = Blas.matmul (a, w1)
            val luHi = Tensor.add (Tensor.add (sc (13, m6), sc (11, m4)), sc (9, m2))
            val luLo = Tensor.add (Tensor.add (sc (7, m6), sc (5, m4)), sc (3, m2))
            val lw1 = Tensor.add (Tensor.add (Blas.matmul (a6, luHi), Blas.matmul (m6, uHi)), luLo)
            val lu = Tensor.add (Blas.matmul (a, lw1), Blas.matmul (e, w1))
            val vHi = Tensor.add (Tensor.add (sc (12, a6), sc (10, a4)), sc (8, a2))
            val vLo = Tensor.add (Tensor.add (Tensor.add (sc (6, a6), sc (4, a4)), sc (2, a2)), sc (0, id))
            val v = Tensor.add (Blas.matmul (a6, vHi), vLo)
            val lvHi = Tensor.add (Tensor.add (sc (12, m6), sc (10, m4)), sc (8, m2))
            val lvLo = Tensor.add (Tensor.add (sc (6, m6), sc (4, m4)), sc (2, m2))
            val lv = Tensor.add (Tensor.add (Blas.matmul (a6, lvHi), Blas.matmul (m6, vHi)), lvLo)
          in (u, v, lu, lv) end
      val lhs = Tensor.sub (v, u)
      val r = C.solve2DC128 (lhs, Tensor.add (v, u))
      val rhsL = Tensor.sub (Tensor.add (lv, lu), Blas.matmul (Tensor.sub (lv, lu), r))
      val l = C.solve2DC128 (lhs, rhsL)
    in
      {value = r, frechet = l}
    end

  fun expmFrechet2DF64 (a : Tensor.f64, e : Tensor.f64) : {value : Tensor.f64, frechet : Tensor.f64} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {value = Tensor.zeros TensorDtype.f64 [0, 0], frechet = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        let
          val (maxAbs, scaledNrm) = matOneNormScaledF64 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {value = Tensor.identity TensorDtype.f64 n, frechet = e}
          else
            let
              val nrm = maxAbs * scaledNrm
              fun sqLoop (s, r, l) =
                if s <= 0 then {value = r, frechet = l}
                else sqLoop (s - 1, Blas.matmul (r, r), Tensor.add (Blas.matmul (r, l), Blas.matmul (l, r)))
            in
              if Real.isFinite nrm andalso nrm <= theta3 then expmPadeFrechetF64 (3, a, e)
              else if Real.isFinite nrm andalso nrm <= theta5 then expmPadeFrechetF64 (5, a, e)
              else if Real.isFinite nrm andalso nrm <= theta7 then expmPadeFrechetF64 (7, a, e)
              else if Real.isFinite nrm andalso nrm <= theta9 then expmPadeFrechetF64 (9, a, e)
              else
                let
                  val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln theta13) / Math.ln 2.0
                  val sClamped = Int.max (0, Real.ceil log2Ratio)
                  val aS = scaleByNegPow2F64 (a, sClamped)
                  val eS = scaleByNegPow2F64 (e, sClamped)
                  val {value = r0, frechet = l0} = expmPadeFrechetF64 (13, aS, eS)
                in sqLoop (sClamped, r0, l0) end
            end
        end
    end

  fun expmFrechet2DC128 (a : Tensor.c128, e : Tensor.c128) : {value : Tensor.c128, frechet : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {value = Tensor.zeros TensorDtype.c128 [0, 0], frechet = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val (maxAbs, scaledNrm) = matOneNormScaledC128 (n, a)
        in
          if Real.== (maxAbs, 0.0) then {value = Tensor.identity TensorDtype.c128 n, frechet = e}
          else
            let
              val nrm = maxAbs * scaledNrm
              fun sqLoop (s, r, l) =
                if s <= 0 then {value = r, frechet = l}
                else sqLoop (s - 1, Blas.matmul (r, r), Tensor.add (Blas.matmul (r, l), Blas.matmul (l, r)))
            in
              if Real.isFinite nrm andalso nrm <= theta3 then expmPadeFrechetC128 (3, a, e)
              else if Real.isFinite nrm andalso nrm <= theta5 then expmPadeFrechetC128 (5, a, e)
              else if Real.isFinite nrm andalso nrm <= theta7 then expmPadeFrechetC128 (7, a, e)
              else if Real.isFinite nrm andalso nrm <= theta9 then expmPadeFrechetC128 (9, a, e)
              else
                let
                  val log2Ratio = (Math.ln maxAbs + Math.ln scaledNrm - Math.ln theta13) / Math.ln 2.0
                  val sClamped = Int.max (0, Real.ceil log2Ratio)
                  val aS = scaleByNegPow2C128 (a, sClamped)
                  val eS = scaleByNegPow2C128 (e, sClamped)
                  val {value = r0, frechet = l0} = expmPadeFrechetC128 (13, aS, eS)
                in sqLoop (sClamped, r0, l0) end
            end
        end
    end

  (* Helper: solve upper-triangular complex Lyapunov/Sylvester U * L + L * U = E *)
  fun solveTriPlusC128 (n : int, uArr : RealArray.array, eArr : RealArray.array) : RealArray.array =
    let
      val negU = RealArray.tabulate (2 * n * n, fn i => ~(RealArray.sub (uArr, i)))
    in
      Q.solveComplexSchurSylvester (n, uArr, n, negU, eArr)
    end

  fun sqrtmFrechet2DC128 (a : Tensor.c128, e : Tensor.c128) : {value : Tensor.c128, frechet : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {value = Tensor.zeros TensorDtype.c128 [0, 0], frechet = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val {t, z, ...} = Q.schurComplex2DC128 a
          val tArr = S.c128ToArr t
          val scaleT = S.scaleDownC128Arr (n * n, tArr)
          val () = if Real.== (scaleT, 0.0) then TensorError.fail (TensorError.SingularMatrix, "sqrtmFrechet: zero matrix has undefined Frechet derivative") else ()
          val uArr = triSqrtC128 (1.0, n, tArr)
          val rootScale = Math.sqrt scaleT
          val () =
            if Real.== (rootScale, 1.0) then ()
            else let fun sc i = if i >= 2 * n * n then () else (RealArray.update (uArr, i, RealArray.sub (uArr, i) * rootScale); sc (i + 1)) in sc 0 end
          val zH = Tensor.conj (I.permute (z, [1, 0]))
          val eTilde = Blas.matmul (Blas.matmul (zH, e), z)
          val lTildeArr = solveTriPlusC128 (n, uArr, S.c128ToArr eTilde)
          val uT = S.c128ArrToTensor (n, n, uArr)
          val lT = S.c128ArrToTensor (n, n, lTildeArr)
        in
          {value = Blas.matmul (Blas.matmul (z, uT), zH),
           frechet = Blas.matmul (Blas.matmul (z, lT), zH)}
        end
    end

  fun logmFrechet2DC128 (a : Tensor.c128, e : Tensor.c128) : {value : Tensor.c128, frechet : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then {value = Tensor.zeros TensorDtype.c128 [0, 0], frechet = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val {t, z, ...} = Q.schurComplex2DC128 a
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
          val tArr0 = S.c128ToArr t
          fun diagLogSum (i, acc) =
            if i >= n then acc
            else
              let val dAbs = C.cAbs (getZ (tArr0, i, i))
              in if Real.== (dAbs, 0.0) then TensorError.fail (TensorError.SingularMatrix, "logmFrechet: matrix is singular")
                 else diagLogSum (i + 1, acc + Math.ln dAbs) end
          val logGeom = diagLogSum (0, 0.0) / Real.fromInt n
          fun maxAbsEntry arr =
            let fun lp (i, mx) = if i >= n * n then mx else lp (i + 1, Real.max (mx, C.cHypot (RealArray.sub (arr, 2 * i), RealArray.sub (arr, 2 * i + 1))))
            in lp (0, 0.0) end
          val maxT0 = maxAbsEntry tArr0
          val scaleLog = if Math.ln maxT0 - logGeom > 600.0 then Math.ln maxT0 - 600.0 else logGeom
          val halfFactor = Math.exp (~0.5 * scaleLog)
          val tScaled = RealArray.tabulate (2 * n * n, fn idx => (RealArray.sub (tArr0, idx) * halfFactor) * halfFactor)
          val zH = Tensor.conj (I.permute (z, [1, 0]))
          val e0 = S.c128ToArr (Blas.matmul (Blas.matmul (zH, e), z))
          val eScaled = RealArray.tabulate (2 * n * n, fn idx => (RealArray.sub (e0, idx) * halfFactor) * halfFactor)

          fun normMinusI arr =
            let
              fun colMax (c, best) = if c >= n then best else
                let fun sumR (r, acc) = if r >= n then acc else
                          let val zv = getZ (arr, r, c) val d = if r = c then C.cSub (zv, C.cOne ()) else zv
                          in sumR (r + 1, acc + C.cAbs d) end
                in colMax (c + 1, Real.max (best, sumR (0, 0.0))) end
            in colMax (0, 0.0) end

          fun scaleLoop (s, curT, curE) =
            if normMinusI curT <= 0.25 orelse s >= 52 then (s, curT, curE)
            else
              let
                val nextT = triSqrtC128 (maxAbsEntry curT, n, curT)
                val nextE = solveTriPlusC128 (n, nextT, curE)
              in scaleLoop (s + 1, nextT, nextE) end
          val (sPow, tRootArr, eRootArr) = scaleLoop (0, tScaled, eScaled)
          val tRoot = S.c128ArrToTensor (n, n, tRootArr)
          val eRoot = S.c128ArrToTensor (n, n, eRootArr)
          val id = Tensor.identity TensorDtype.c128 n
          val x = Tensor.sub (tRoot, id)

          (* 8-point Gauss-Legendre rational quadrature for log(I+X) and its exact Frechet derivative *)
          val (logRoot, lRoot) =
            ListPair.foldl (fn (nd, wt, (accV, accL)) =>
              let
                val mMat = Tensor.add (id, Tensor.mul (Tensor.scalar TensorDtype.c128 {re = nd, im = 0.0}, x))
                val vTerm = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = C.cOne ()} (mMat, x)
                val leftE = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = C.cOne ()} (mMat, eRoot)
                val lTerm = Blas.trsm {side = Blas.Right, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = C.cOne ()} (mMat, leftE)
                val wSc = Tensor.scalar TensorDtype.c128 {re = wt, im = 0.0}
              in
                (Tensor.add (accV, Tensor.mul (wSc, vTerm)),
                 Tensor.add (accL, Tensor.mul (wSc, lTerm)))
              end)
              (Tensor.zeros TensorDtype.c128 [n, n], Tensor.zeros TensorDtype.c128 [n, n])
              (glNodes8, glWeights8)

          val scale2 = Math.pow (2.0, Real.fromInt sPow)
          val logArr = S.c128ToArr (Tensor.mul (Tensor.scalar TensorDtype.c128 {re = scale2, im = 0.0}, logRoot))
          val () = let fun fixD i = if i >= n then () else (setZ (logArr, i, i, cLn (getZ (tArr0, i, i))); fixD (i + 1)) in fixD 0 end
          val logT = S.c128ArrToTensor (n, n, logArr)
          val freT = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = scale2, im = 0.0}, lRoot)
        in
          {value = Blas.matmul (Blas.matmul (z, logT), zH),
           frechet = Blas.matmul (Blas.matmul (z, freT), zH)}
        end
    end

  fun expmCond2DF64 (a : Tensor.f64) : real =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then 0.0
      else
        let
          val aNorm = Blas.geNorm Blas.MatNormOne a
          val expA = expm2DF64 a
          val fNorm = Blas.geNorm Blas.MatNormOne expA
        in
          if Real.== (fNorm, 0.0) orelse Real.== (aNorm, 0.0) then 0.0
          else
            let
              val aT = I.permute (a, [1, 0])
              val dim = n * n
              fun applyOp v = I.toRealVector (#frechet (expmFrechet2DF64 (a, I.fromRealVector ([n, n], v))))
              fun applyAdj v = I.toRealVector (#frechet (expmFrechet2DF64 (aT, I.fromRealVector ([n, n], v))))
              val est = C.hagerHigham1NormReal (dim, applyOp, applyAdj)
            in est * aNorm / fNorm end
        end
    end

  fun logmCond2DC128 (a : Tensor.c128) : real =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then 0.0
      else
        let
          val aNorm = Blas.geNorm Blas.MatNormOne a
          val logA = logm2DC128 a
          val fNorm = Blas.geNorm Blas.MatNormOne logA
        in
          if Real.== (fNorm, 0.0) orelse Real.== (aNorm, 0.0) then 0.0
          else
            let
              val aH = Tensor.conj (I.permute (a, [1, 0]))
              val dim = n * n
              fun applyOp v = I.toVector (#frechet (logmFrechet2DC128 (a, I.fromList TensorDtype.c128 ([n, n], Vector.foldr op :: [] v))))
              fun applyAdj v = I.toVector (#frechet (logmFrechet2DC128 (aH, I.fromList TensorDtype.c128 ([n, n], Vector.foldr op :: [] v))))
              val est = C.hagerHigham1NormC128 (dim, applyOp, applyAdj)
            in est * aNorm / fNorm end
        end
    end

  fun sqrtmCond2DC128 (a : Tensor.c128) : real =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then 0.0
      else
        let
          val aNorm = Blas.geNorm Blas.MatNormOne a
          val sqA = sqrtm2DC128 a
          val fNorm = Blas.geNorm Blas.MatNormOne sqA
        in
          if Real.== (fNorm, 0.0) orelse Real.== (aNorm, 0.0) then 0.0
          else
            let
              val aH = Tensor.conj (I.permute (a, [1, 0]))
              val dim = n * n
              fun applyOp v = I.toVector (#frechet (sqrtmFrechet2DC128 (a, I.fromList TensorDtype.c128 ([n, n], Vector.foldr op :: [] v))))
              fun applyAdj v = I.toVector (#frechet (sqrtmFrechet2DC128 (aH, I.fromList TensorDtype.c128 ([n, n], Vector.foldr op :: [] v))))
              val est = C.hagerHigham1NormC128 (dim, applyOp, applyAdj)
            in est * aNorm / fNorm end
        end
    end

  (* ---- Algebraic Riccati Equations (`care` & `dare`: Laub Ordered Schur/QZ + Newton-Kleinman) ---- *)

  fun symF64 (m : Tensor.f64) : Tensor.f64 =
    Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (m, I.permute (m, [1, 0])))

  fun care2DF64 (a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, sOpt : Tensor.f64 option) : Tensor.f64 =
    let
      val () = C.checkFinite ("care", a)
      val () = C.checkFinite ("care", b)
      val () = C.checkFinite ("care", q)
      val () = C.checkFinite ("care", r)
      val () = case sOpt of SOME sm => C.checkFinite ("care", sm) | NONE => ()
      val n = case I.shape a of [r0, c0] => if r0 = c0 then r0 else TensorError.fail (TensorError.ShapeMismatch, "care: a must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "care: a must be 2-D")
      val (nb, m) = case I.shape b of [r0, c0] => (r0, c0) | _ => TensorError.fail (TensorError.ShapeMismatch, "care: b must be 2-D")
      val () =
        if nb <> n orelse I.shape q <> [n, n] orelse I.shape r <> [m, m] then
          TensorError.fail (TensorError.ShapeMismatch, "care: incompatible matrix dimensions")
        else
          case sOpt of
            SOME sm => if I.shape sm <> [n, m] then TensorError.fail (TensorError.ShapeMismatch, "care: s shape mismatch") else ()
          | NONE => ()
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          val qSym = symF64 q
          val rSym = symF64 r
          val rChol = C.potrf2DF64 (C.Lower, rSym)
          fun solveR rhs =
            let
              val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = 1.0} (rChol, rhs)
            in Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (rChol, y) end
          val bT = I.permute (b, [1, 0])
          val rInvBt = solveR bT
          val gMat = symF64 (Blas.matmul (b, rInvBt))
          val (aEff, qEff) =
            case sOpt of
              NONE => (a, qSym)
            | SOME sMat =>
                let
                  val rInvSt = solveR (I.permute (sMat, [1, 0]))
                in
                  (Tensor.sub (a, Blas.matmul (b, rInvSt)),
                   symF64 (Tensor.sub (qSym, Blas.matmul (sMat, rInvSt))))
                end
          (* 2n x 2n Hamiltonian H = [[A_eff, -G], [-Q_eff, -A_eff^T]] *)
          val n2 = 2 * n
          val hMat = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [i, j] =>
            if i < n andalso j < n then Tensor.get (aEff, [i, j])
            else if i < n andalso j >= n then ~(Tensor.get (gMat, [i, j - n]))
            else if i >= n andalso j < n then ~(Tensor.get (qEff, [i - n, j]))
            else ~(Tensor.get (aEff, [j - n, i - n])) | _ => 0.0)
          val {t = t0, z = z0, ...} = Q.schurReal2DF64 hMat
          val {z = zOrd, m = mStable, ...} = Q.trsenReal2DF64 (t0, z0, fn lam => #re lam < 0.0)
          val () =
            if mStable <> n then
              TensorError.fail (TensorError.SingularMatrix,
                "care: Hamiltonian does not have exactly n stable eigenvalues (found " ^ Int.toString mStable ^ ")")
            else ()
          val u11 = I.slice (zOrd, [I.Range {start = SOME 0, stop = SOME n, step = SOME 1},
                                    I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
          val u21 = I.slice (zOrd, [I.Range {start = SOME n, stop = SOME n2, step = SOME 1},
                                    I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
          val x0 = symF64 (I.permute (C.solve2DF64 (I.permute (u11, [1, 0]), I.permute (u21, [1, 0])), [1, 0]))
          (* Newton-Kleinman polishing *)
          fun residual x =
            let
              val atX = Blas.matmul (I.permute (aEff, [1, 0]), x)
              val xA = Blas.matmul (x, aEff)
              val xGx = Blas.matmul (Blas.matmul (x, gMat), x)
            in symF64 (Tensor.add (Tensor.sub (Tensor.add (atX, xA), xGx), qEff)) end
          val scaleRef = Blas.geNorm Blas.MatNormFro qEff + 1.0
          fun polish (iter, x, curResNorm) =
            if iter >= 4 orelse curResNorm <= 32.0 * machEps * (scaleRef + Blas.geNorm Blas.MatNormFro x) then x
            else
              let
                val res = residual x
                val aCl = Tensor.sub (aEff, Blas.matmul (gMat, x))
                val aClC = Tensor.cast TensorDtype.c128 aCl
                val aClTc = I.permute (aClC, [1, 0])
                val negResC = Tensor.cast TensorDtype.c128 (Tensor.neg res)
                val dx = symF64 (Tensor.realPartC128 (sylvester2DC128 (aClTc, aClC, negResC)))
                val xNext = symF64 (Tensor.add (x, dx))
                val nextNrm = Blas.geNorm Blas.MatNormFro (residual xNext)
              in
                if nextNrm < curResNorm then polish (iter + 1, xNext, nextNrm) else x
              end
          val r0Nrm = Blas.geNorm Blas.MatNormFro (residual x0)
        in
          polish (0, x0, r0Nrm)
        end
    end

  fun dare2DF64 (a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, sOpt : Tensor.f64 option) : Tensor.f64 =
    let
      val () = C.checkFinite ("dare", a)
      val () = C.checkFinite ("dare", b)
      val () = C.checkFinite ("dare", q)
      val () = C.checkFinite ("dare", r)
      val () = case sOpt of SOME sm => C.checkFinite ("dare", sm) | NONE => ()
      val n = case I.shape a of [r0, c0] => if r0 = c0 then r0 else TensorError.fail (TensorError.ShapeMismatch, "dare: a must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "dare: a must be 2-D")
      val (nb, m) = case I.shape b of [r0, c0] => (r0, c0) | _ => TensorError.fail (TensorError.ShapeMismatch, "dare: b must be 2-D")
      val () =
        if nb <> n orelse I.shape q <> [n, n] orelse I.shape r <> [m, m] then
          TensorError.fail (TensorError.ShapeMismatch, "dare: incompatible matrix dimensions")
        else
          case sOpt of
            SOME sm => if I.shape sm <> [n, m] then TensorError.fail (TensorError.ShapeMismatch, "dare: s shape mismatch") else ()
          | NONE => ()
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          val qSym = symF64 q
          val rSym = symF64 r
          val rChol = C.potrf2DF64 (C.Lower, rSym)
          fun solveR rhs =
            let
              val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = 1.0} (rChol, rhs)
            in Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (rChol, y) end
          val bT = I.permute (b, [1, 0])
          val aT = I.permute (a, [1, 0])
          val rInvBt = solveR bT
          val gMat = symF64 (Blas.matmul (b, rInvBt))
          val (aEff, qEff) =
            case sOpt of
              NONE => (a, qSym)
            | SOME sMat =>
                let
                  val rInvSt = solveR (I.permute (sMat, [1, 0]))
                in
                  (Tensor.sub (a, Blas.matmul (b, rInvSt)),
                   symF64 (Tensor.sub (qSym, Blas.matmul (sMat, rInvSt))))
                end
          (* 2n x 2n symplectic pencil: M = [[A_eff, 0], [-Q_eff, I]], L = [[I, G], [0, A_eff^T]] *)
          val n2 = 2 * n
          val mPen = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [i, j] =>
            if i < n andalso j < n then Tensor.get (aEff, [i, j])
            else if i >= n andalso j < n then ~(Tensor.get (qEff, [i - n, j]))
            else if i >= n andalso j = i then 1.0
            else 0.0 | _ => 0.0)
          val lPen = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [i, j] =>
            if i < n andalso j = i then 1.0
            else if i < n andalso j >= n then Tensor.get (gMat, [i, j - n])
            else if i >= n andalso j >= n then Tensor.get (aEff, [j - n, i - n])
            else 0.0 | _ => 0.0)
          val {aa, bb, q = qQz, z = zQz, ...} = Q.qzReal2DF64 (true, mPen, lPen)
          val {z = zOrd, m = mStable, ...} = Q.tgsenReal2DF64 (aa, bb, qQz, zQz, fn (al, be) => C.cAbs al < Real.abs be)
          val () =
            if mStable <> n then
              TensorError.fail (TensorError.SingularMatrix,
                "dare: symplectic pencil does not have exactly n stable eigenvalues (found " ^ Int.toString mStable ^ ")")
            else ()
          val u11 = I.slice (zOrd, [I.Range {start = SOME 0, stop = SOME n, step = SOME 1},
                                    I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
          val u21 = I.slice (zOrd, [I.Range {start = SOME n, stop = SOME n2, step = SOME 1},
                                    I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
          val x0 = symF64 (I.permute (C.solve2DF64 (I.permute (u11, [1, 0]), I.permute (u21, [1, 0])), [1, 0]))
          (* Newton-Kleinman discrete polishing *)
          fun gainAndRes x =
            let
              val btX = Blas.matmul (bT, x)
              val btXbPlusR = symF64 (Tensor.add (rSym, Blas.matmul (btX, b)))
              val btXa = Blas.matmul (btX, a)
              val rhsK = case sOpt of NONE => btXa | SOME sMat => Tensor.add (btXa, I.permute (sMat, [1, 0]))
              val kGain = C.solve2DF64 (btXbPlusR, rhsK)
              val atXa = Blas.matmul (Blas.matmul (aT, x), a)
              val lhsTerm = case sOpt of NONE => Blas.matmul (Blas.matmul (aT, x), b) | SOME sMat => Tensor.add (Blas.matmul (Blas.matmul (aT, x), b), sMat)
              val res = symF64 (Tensor.add (Tensor.sub (Tensor.sub (atXa, x), Blas.matmul (lhsTerm, kGain)), qSym))
            in (kGain, res) end
          val scaleRef = Blas.geNorm Blas.MatNormFro qSym + 1.0
          fun polish (iter, x, curResNorm) =
            if iter >= 4 orelse curResNorm <= 32.0 * machEps * (scaleRef + Blas.geNorm Blas.MatNormFro x) then x
            else
              let
                val (kGain, res) = gainAndRes x
                val aClT = I.permute (Tensor.sub (a, Blas.matmul (b, kGain)), [1, 0])
                val dx = symF64 (Tensor.realPartC128 (lyapunovDiscrete2DC128 (Tensor.cast TensorDtype.c128 aClT, Tensor.cast TensorDtype.c128 res)))
                val xNext = symF64 (Tensor.add (x, dx))
                val (_, nextRes) = gainAndRes xNext
                val nextNrm = Blas.geNorm Blas.MatNormFro nextRes
              in
                if nextNrm < curResNorm then polish (iter + 1, xNext, nextNrm) else x
              end
          val (_, r0) = gainAndRes x0
        in
          polish (0, x0, Blas.geNorm Blas.MatNormFro r0)
        end
    end
end
