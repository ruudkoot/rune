(* Internal pure-SML LAPACK Part 2 kernels: 2x2 SVD, Chan's R-SVD +
   Householder bidiagonalization + Golub-Kahan-Demmel-Kahan QR SVD,
   one-sided Jacobi SVD, pinv, rank, cond, matrix norms, lstsq, and
   Householder tridiagonalization + implicit QL symmetric/Hermitian &
   generalized EVD. *)
structure LapackSpectral =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal
  structure C = LapackCore

  val machEps : real = C.machEps
  val f32Eps : real = 1.1920928955078125e~7

  fun dtypeEps (dt : 'a TensorDtype.dtype) : real =
    case D.id dt of
      D.F32 => f32Eps
    | D.C64 => f32Eps
    | _ => machEps

  fun givensReal (f : real, g : real) : real * real * real =
    if Real.== (g, 0.0) then
      if f >= 0.0 then (1.0, 0.0, f) else (~1.0, 0.0, ~f)
    else if Real.== (f, 0.0) then
      if g >= 0.0 then (0.0, 1.0, g) else (0.0, ~1.0, ~g)
    else
      let
        val af = Real.abs f
        val ag = Real.abs g
      in
        if af > ag then
          let
            val t = g / f
            val tt = Math.sqrt (1.0 + t * t)
            val r = af * tt
            val cs = if f >= 0.0 then 1.0 / tt else ~1.0 / tt
            val sn = cs * t
          in
            (cs, sn, r)
          end
        else
          let
            val t = f / g
            val tt = Math.sqrt (1.0 + t * t)
            val r = ag * tt
            val sn = if g >= 0.0 then 1.0 / tt else ~1.0 / tt
            val cs = sn * t
          in
            (cs, sn, r)
          end
      end

  fun givensAbs (f : real, g : real) : real * real * real =
    if Real.== (g, 0.0) then
      (if f >= 0.0 then 1.0 else ~1.0, 0.0, Real.abs f)
    else if Real.== (f, 0.0) then
      (0.0, if g >= 0.0 then 1.0 else ~1.0, Real.abs g)
    else
      let
        val r = C.cHypot (f, g)
      in
        (f / r, g / r, r)
      end

  (* ---- Exact 2x2 Real SVD ---- *)

  fun svd2x2 (a : real, b : real, c : real, d : real) =
    let
      val m = Real.max (Real.max (Real.abs a, Real.abs b), Real.max (Real.abs c, Real.abs d))
    in
      if not (Real.isFinite m) then
        TensorError.fail (TensorError.NonFiniteInput, "svd2x2: non-finite entry")
      else if Real.== (m, 0.0) then
        {u = (1.0, 0.0, 0.0, 1.0), s1 = 0.0, s2 = 0.0, vt = (1.0, 0.0, 0.0, 1.0)}
      else
        let
          val sa = a / m
          val sb = b / m
          val sc = c / m
          val sd = d / m
          val e = 0.5 * (sa + sd)
          val f = 0.5 * (sa - sd)
          val g = 0.5 * (sc + sb)
          val h = 0.5 * (sc - sb)
          val q = C.cHypot (e, h)
          val r = C.cHypot (f, g)
          val qr = q + r
          val det = sa * sd - sb * sc
          val s1 = qr * m
          val s2 = if qr > 0.0 then Real.min (s1, (Real.abs det / qr) * m) else 0.0
          val a1 = Math.atan2 (g, f)
          val a2 = Math.atan2 (h, e)
          val theta = 0.5 * (a1 - a2)
          val phi = 0.5 * (a1 + a2)
          val cp = Math.cos phi
          val sp = Math.sin phi
          val ct = Math.cos theta
          val st = Math.sin theta
          val sgn = if det >= 0.0 then 1.0 else ~1.0
        in
          {u = (cp, ~sp * sgn, sp, cp * sgn),
           s1 = s1,
           s2 = s2,
           vt = (ct, st, ~st, ct)}
        end
    end

  (* ---- Complex & Real Array Matrix Helpers ---- *)

  fun mkEyeF64Arr (n : int) : RealArray.array =
    let
      val arr = RealArray.array (n * n, 0.0)
      fun loop i = if i >= n then () else (RealArray.update (arr, i * n + i, 1.0); loop (i + 1))
      val () = loop 0
    in
      arr
    end

  fun mkEyeC128Arr (n : int) : RealArray.array =
    let
      val arr = RealArray.array (2 * n * n, 0.0)
      fun loop i = if i >= n then () else (RealArray.update (arr, 2 * (i * n + i), 1.0); loop (i + 1))
      val () = loop 0
    in
      arr
    end

  fun f64ArrToTensor (m : int, n : int, arr : RealArray.array) : Tensor.f64 =
    I.makeRaw {dtype = TensorDtype.f64, shape = [m, n], strides = [n, 1],
               offset = 0, size = m * n, cap = m * n, store = D.SReal64 (RealArray.vector arr)}

  fun c128ArrToTensor (m : int, n : int, arr : RealArray.array) : Tensor.c128 =
    I.makeRaw {dtype = TensorDtype.c128, shape = [m, n], strides = [n, 1],
               offset = 0, size = m * n, cap = m * n, store = D.SReal64 (RealArray.vector arr)}

  fun f64ToArr (a : Tensor.f64) : RealArray.array =
    let
      val v = I.toRealVector a
      val arr = RealArray.array (RealVector.length v, 0.0)
      val () = RealArray.copyVec {src = v, dst = arr, di = 0}
    in
      arr
    end

  fun c128ToArr (a : Tensor.c128) : RealArray.array =
    let
      val v = case I.store (I.contiguous a) of D.SReal64 rv => rv | _ => RealVector.fromList []
      val arr = RealArray.array (RealVector.length v, 0.0)
      val () = RealArray.copyVec {src = v, dst = arr, di = 0}
    in
      arr
    end

  fun scaledF64Norm (len : int, getAt : int -> real) : real =
    let
      fun findMax (i, mx) =
        if i >= len then mx
        else findMax (i + 1, Real.max (mx, Real.abs (getAt i)))
      val mx = findMax (0, 0.0)
    in
      if Real.== (mx, 0.0) then 0.0
      else
        let
          fun sumSq (i, s) =
            if i >= len then mx * Math.sqrt s
            else let val x = getAt i / mx in sumSq (i + 1, s + x * x) end
        in
          sumSq (0, 0.0)
        end
    end

  fun scaledC128Norm (len : int, getAt : int -> TensorDtype.complex128) : real =
    let
      fun findMax (i, mx) =
        if i >= len then mx
        else findMax (i + 1, Real.max (mx, C.cAbs (getAt i)))
      val mx = findMax (0, 0.0)
    in
      if Real.== (mx, 0.0) then 0.0
      else
        let
          fun sumSq (i, s) =
            if i >= len then mx * Math.sqrt s
            else
              let val {re, im} = getAt i
                  val r = re / mx and m = im / mx
              in sumSq (i + 1, s + r * r + m * m) end
        in
          sumSq (0, 0.0)
        end
    end

  fun scaleDownF64Arr (len : int, arr : RealArray.array) : real =
    let
      fun findMax (i, mx) =
        if i >= len then mx
        else findMax (i + 1, Real.max (mx, Real.abs (RealArray.sub (arr, i))))
      val mx = findMax (0, 0.0)
      val () =
        if Real.== (mx, 0.0) orelse Real.== (mx, 1.0) then ()
        else
          let fun lp i = if i >= len then () else (RealArray.update (arr, i, RealArray.sub (arr, i) / mx); lp (i + 1))
          in lp 0 end
    in
      mx
    end

  fun scaleDownC128Arr (nElems : int, arr : RealArray.array) : real =
    let
      fun findMax (i, mx) =
        if i >= nElems then mx
        else
          let val p = 2 * i
              val a = C.cHypot (RealArray.sub (arr, p), RealArray.sub (arr, p + 1))
          in findMax (i + 1, Real.max (mx, a)) end
      val mx = findMax (0, 0.0)
      val () =
        if Real.== (mx, 0.0) orelse Real.== (mx, 1.0) then ()
        else
          let fun lp i = if i >= 2 * nElems then () else (RealArray.update (arr, i, RealArray.sub (arr, i) / mx); lp (i + 1))
          in lp 0 end
    in
      mx
    end

  fun scaleDownF64Tensor (a : Tensor.f64) : real * Tensor.f64 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val arr = f64ToArr a
      val mx = scaleDownF64Arr (m * n, arr)
    in
      (mx, if Real.== (mx, 0.0) orelse Real.== (mx, 1.0) then a else f64ArrToTensor (m, n, arr))
    end

  fun scaleDownC128Tensor (a : Tensor.c128) : real * Tensor.c128 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val arr = c128ToArr a
      val mx = scaleDownC128Arr (m * n, arr)
    in
      (mx, if Real.== (mx, 0.0) orelse Real.== (mx, 1.0) then a else c128ArrToTensor (m, n, arr))
    end

  fun rescaleF64Tensor (s : real, v : Tensor.f64) : Tensor.f64 =
    if Real.== (s, 1.0) then v
    else
      let
        val shp = I.shape v
        val rv = I.toRealVector v
        val scaled = RealVector.map (fn x => x * s) rv
        val len = RealVector.length scaled
      in
        I.makeRaw {dtype = TensorDtype.f64, shape = shp, strides = [1], offset = 0,
                   size = len, cap = len, store = D.SReal64 scaled}
      end

  (* ---- Implicit Symmetric Tridiagonal QL Iteration (tql2 / tql1) ---- *)

  fun tridiagQLF64 (wantVecs : bool, n : int, d : RealArray.array, e : RealArray.array,
                    z : RealArray.array, isComplexZ : bool) : unit =
    if n <= 1 then ()
    else
      let
        val () = RealArray.update (e, n - 1, 0.0)
        fun outer l =
          if l >= n then ()
          else
            let
              fun iterLoop iter =
                let
                  fun findM m =
                    if m >= n - 1 then m
                    else
                      let
                        val tst = Real.abs (RealArray.sub (d, m)) + Real.abs (RealArray.sub (d, m + 1))
                        val em = Real.abs (RealArray.sub (e, m))
                      in
                        if not (Real.isFinite em) orelse not (Real.isFinite tst) then
                          TensorError.fail (TensorError.ConvergenceFailure, "eigh: non-finite intermediate value in tridiagonal QL")
                        else if em <= machEps * tst orelse Real.== (em, 0.0) then m
                        else findM (m + 1)
                      end
                  val m = findM l
                in
                  if m = l then ()
                  else if iter >= 80 * n then
                    TensorError.fail (TensorError.ConvergenceFailure, "eigh: tridiagonal QL iteration did not converge")
                  else
                    let
                      val dl = RealArray.sub (d, l)
                      val dl1 = RealArray.sub (d, l + 1)
                      val el = RealArray.sub (e, l)
                      val g0 = (dl1 - dl) / (2.0 * el)
                      val r0 = C.cHypot (g0, 1.0)
                      val denom = g0 + (if g0 >= 0.0 then r0 else ~r0)
                      val gInit = RealArray.sub (d, m) - dl + el / denom

                      fun inner (i, sPrev, cPrev, pPrev, gCur) =
                        if i < l then (pPrev, gCur, true)
                        else
                          let
                            val ei = RealArray.sub (e, i)
                            val f = sPrev * ei
                            val b = cPrev * ei
                            val r = C.cHypot (f, gCur)
                            val () = RealArray.update (e, i + 1, r)
                          in
                            if Real.== (r, 0.0) then
                              (RealArray.update (d, i + 1, RealArray.sub (d, i + 1) - pPrev);
                               RealArray.update (e, m, 0.0);
                               (0.0, 0.0, false))
                            else
                              let
                                val s = f / r
                                val c = gCur / r
                                val g1 = RealArray.sub (d, i + 1) - pPrev
                                val r2 = (RealArray.sub (d, i) - g1) * s + 2.0 * c * b
                                val p = s * r2
                                val () = RealArray.update (d, i + 1, g1 + p)
                                val gNext = c * r2 - b
                                val () =
                                  if not wantVecs then ()
                                  else if isComplexZ then
                                    let
                                      fun updRow k =
                                        if k >= n then ()
                                        else
                                          let
                                            val p0 = 2 * (k * n + i)
                                            val p1 = p0 + 2
                                            val z0r = RealArray.sub (z, p0)
                                            val z0i = RealArray.sub (z, p0 + 1)
                                            val z1r = RealArray.sub (z, p1)
                                            val z1i = RealArray.sub (z, p1 + 1)
                                          in
                                            RealArray.update (z, p1, s * z0r + c * z1r);
                                            RealArray.update (z, p1 + 1, s * z0i + c * z1i);
                                            RealArray.update (z, p0, c * z0r - s * z1r);
                                            RealArray.update (z, p0 + 1, c * z0i - s * z1i);
                                            updRow (k + 1)
                                          end
                                    in updRow 0 end
                                  else
                                    let
                                      fun updRow k =
                                        if k >= n then ()
                                        else
                                          let
                                            val idx0 = k * n + i
                                            val z0 = RealArray.sub (z, idx0)
                                            val z1 = RealArray.sub (z, idx0 + 1)
                                          in
                                            RealArray.update (z, idx0 + 1, s * z0 + c * z1);
                                            RealArray.update (z, idx0, c * z0 - s * z1);
                                            updRow (k + 1)
                                          end
                                    in updRow 0 end
                              in
                                inner (i - 1, s, c, p, gNext)
                              end
                          end
                      val (pFin, gFin, ok) = inner (m - 1, 1.0, 1.0, 0.0, gInit)
                      val () =
                        if ok then
                          (RealArray.update (d, l, RealArray.sub (d, l) - pFin);
                           RealArray.update (e, l, gFin);
                           RealArray.update (e, m, 0.0))
                        else ()
                    in
                      iterLoop (iter + 1)
                    end
                end
            in
              iterLoop 0;
              outer (l + 1)
            end
      in
        outer 0
      end

  fun sortEigAscending (n : int, d : RealArray.array, z : RealArray.array, wantVecs : bool, isComplexZ : bool) =
    let
      fun sel i =
        if i >= n - 1 then ()
        else
          let
            fun findMin (j, bestJ, bestV) =
              if j >= n then bestJ
              else
                let val v = RealArray.sub (d, j)
                in if v < bestV then findMin (j + 1, j, v) else findMin (j + 1, bestJ, bestV) end
            val k = findMin (i + 1, i, RealArray.sub (d, i))
            val () =
              if k <> i then
                let
                  val tmp = RealArray.sub (d, i)
                  val () = RealArray.update (d, i, RealArray.sub (d, k))
                  val () = RealArray.update (d, k, tmp)
                  val () =
                    if not wantVecs then ()
                    else if isComplexZ then
                      let
                        fun sw r = if r >= n then () else
                          let
                            val p1 = 2 * (r * n + i)
                            val p2 = 2 * (r * n + k)
                            val tr = RealArray.sub (z, p1)
                            val ti = RealArray.sub (z, p1 + 1)
                          in
                            RealArray.update (z, p1, RealArray.sub (z, p2));
                            RealArray.update (z, p1 + 1, RealArray.sub (z, p2 + 1));
                            RealArray.update (z, p2, tr);
                            RealArray.update (z, p2 + 1, ti);
                            sw (r + 1)
                          end
                      in sw 0 end
                    else
                      let
                        fun sw r = if r >= n then () else
                          let
                            val p1 = r * n + i
                            val p2 = r * n + k
                            val t = RealArray.sub (z, p1)
                          in
                            RealArray.update (z, p1, RealArray.sub (z, p2));
                            RealArray.update (z, p2, t);
                            sw (r + 1)
                          end
                      in sw 0 end
                in () end
              else ()
          in
            sel (i + 1)
          end
    in
      sel 0
    end

  (* ---- Householder Tridiagonalization & eigh/eigvalsh ---- *)

  fun eigh2DF64 (wantVecs : bool, up : C.uplo, a : Tensor.f64)
    : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigh: matrix must be square") else ()
      val bk = C.currentBackend ()
    in
      case (n >= #minDim bk, #dsyevd bk) of
        (true, SOME cb) => cb (up, a)
      | _ =>
          if n = 0 then
            {values = Tensor.zeros TensorDtype.f64 [0],
             vectors = Tensor.zeros TensorDtype.f64 (if wantVecs then [0, 0] else [0, 0])}
          else
            let
              val work = f64ToArr a
              (* Symmetrize according to uplo *)
              val () =
                let
                  fun symI i = if i >= n then () else
                    let
                      fun symJ j = if j >= i then () else
                        (case up of
                           C.Lower => RealArray.update (work, j * n + i, RealArray.sub (work, i * n + j))
                         | C.Upper => RealArray.update (work, i * n + j, RealArray.sub (work, j * n + i));
                         symJ (j + 1))
                    in symJ 0; symI (i + 1) end
                in symI 0 end

              val scaleA = scaleDownF64Arr (n * n, work)
            in
              if Real.== (scaleA, 0.0) then
                {values = Tensor.zeros TensorDtype.f64 [n],
                 vectors = if wantVecs then Tensor.identity TensorDtype.f64 n else Tensor.zeros TensorDtype.f64 [0, 0]}
              else
                let
                  val d = RealArray.array (n, 0.0)
                  val e = RealArray.array (n, 0.0)
                  val betas = RealArray.array (n, 0.0)
                  val pVec = RealArray.array (n, 0.0)

                  fun triStep k =
                    if k >= n - 2 then ()
                    else
                      let
                        val len = n - 1 - k
                        val normX = scaledF64Norm (len, fn dIdx => RealArray.sub (work, (k + 1 + dIdx) * n + k))
                      in
                    if Real.== (normX, 0.0) then
                      (RealArray.update (e, k, 0.0);
                       RealArray.update (betas, k, 0.0);
                       triStep (k + 1))
                    else
                      let
                        val x0 = RealArray.sub (work, (k + 1) * n + k)
                        val sigma = if x0 >= 0.0 then normX else ~normX
                        val v0 = x0 + sigma
                        val () = RealArray.update (work, (k + 1) * n + k, 1.0)
                        fun scaleV (i, v2) =
                          if i >= n then v2
                          else
                            let val vi = RealArray.sub (work, i * n + k) / v0
                            in RealArray.update (work, i * n + k, vi); scaleV (i + 1, v2 + vi * vi) end
                        val v2 = scaleV (k + 2, 1.0)
                        val beta = 2.0 / v2
                        val () = RealArray.update (betas, k, beta)
                        val () = RealArray.update (e, k, ~sigma)

                        (* p = beta * A2 * v *)
                        fun calcP i =
                          if i >= n then ()
                          else
                            let
                              fun dot (j, acc) =
                                if j >= n then acc
                                else dot (j + 1, acc + RealArray.sub (work, i * n + j) * RealArray.sub (work, j * n + k))
                            in
                              RealArray.update (pVec, i, beta * dot (k + 1, 0.0));
                              calcP (i + 1)
                            end
                        val () = calcP (k + 1)

                        fun dotVP (i, acc) =
                          if i >= n then acc
                          else dotVP (i + 1, acc + RealArray.sub (work, i * n + k) * RealArray.sub (pVec, i))
                        val alpha = 0.5 * beta * dotVP (k + 1, 0.0)
                        fun makeW i =
                          if i >= n then ()
                          else (RealArray.update (pVec, i, RealArray.sub (pVec, i) - alpha * RealArray.sub (work, i * n + k));
                                makeW (i + 1))
                        val () = makeW (k + 1)

                        (* A2 <- A2 - v*w^T - w*v^T *)
                        fun updI i =
                          if i >= n then ()
                          else
                            let
                              val vi = RealArray.sub (work, i * n + k)
                              val wi = RealArray.sub (pVec, i)
                              fun updJ j =
                                if j > i then ()
                                else
                                  let
                                    val vj = RealArray.sub (work, j * n + k)
                                    val wj = RealArray.sub (pVec, j)
                                    val nv = RealArray.sub (work, i * n + j) - vi * wj - wi * vj
                                  in
                                    RealArray.update (work, i * n + j, nv);
                                    RealArray.update (work, j * n + i, nv);
                                    updJ (j + 1)
                                  end
                            in updJ (k + 1); updI (i + 1) end
                        val () = updI (k + 1)
                        val _ = len
                      in
                        triStep (k + 1)
                      end
                  end
              val () = triStep 0
              val () =
                let fun fillD i = if i >= n then () else (RealArray.update (d, i, RealArray.sub (work, i * n + i)); fillD (i + 1))
                in fillD 0 end
              val () = if n >= 2 then RealArray.update (e, n - 2, RealArray.sub (work, (n - 1) * n + (n - 2))) else ()

              val z = if wantVecs then mkEyeF64Arr n else RealArray.array (0, 0.0)
              val () =
                if not wantVecs then ()
                else
                  let
                    fun accum k =
                      if k < 0 then ()
                      else
                        let
                          val beta = RealArray.sub (betas, k)
                        in
                          if Real.== (beta, 0.0) then accum (k - 1)
                          else
                            let
                              fun updCol c =
                                if c >= n then ()
                                else
                                  let
                                    fun dot (i, acc) =
                                      if i >= n then acc
                                      else dot (i + 1, acc + RealArray.sub (work, i * n + k) * RealArray.sub (z, i * n + c))
                                    val sc = beta * dot (k + 1, 0.0)
                                    fun subV i =
                                      if i >= n then ()
                                      else (RealArray.update (z, i * n + c, RealArray.sub (z, i * n + c) - sc * RealArray.sub (work, i * n + k));
                                            subV (i + 1))
                                  in
                                    subV (k + 1);
                                    updCol (c + 1)
                                  end
                            in
                              updCol (k + 1);
                              accum (k - 1)
                            end
                        end
                  in
                    accum (n - 3)
                  end

              val () = tridiagQLF64 (wantVecs, n, d, e, z, false)
              val () = sortEigAscending (n, d, z, wantVecs, false)
              val () =
                if Real.== (scaleA, 1.0) then ()
                else let fun sc i = if i >= n then () else (RealArray.update (d, i, RealArray.sub (d, i) * scaleA); sc (i + 1))
                     in sc 0 end
            in
              {values = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1],
                                   offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector d)},
               vectors = if wantVecs then f64ArrToTensor (n, n, z) else Tensor.zeros TensorDtype.f64 [0, 0]}
            end
            end
    end

  fun eigh2DC128 (wantVecs : bool, up : C.uplo, a : Tensor.c128)
    : {values : Tensor.f64, vectors : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigh: matrix must be square") else ()
      val bk = C.currentBackend ()
    in
      case (n >= #minDim bk, #zheevd bk) of
        (true, SOME cb) => cb (up, a)
      | _ =>
          if n = 0 then
            {values = Tensor.zeros TensorDtype.f64 [0],
             vectors = Tensor.zeros TensorDtype.c128 [0, 0]}
          else
            let
              val work = c128ToArr a
              fun getZ (arr, r, c) =
                let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
              fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) =
                let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

              (* Hermitianize according to uplo *)
              val () =
                let
                  fun symI i = if i >= n then () else
                    let
                      val () = setZ (work, i, i, {re = #re (getZ (work, i, i)), im = 0.0})
                      fun symJ j = if j >= i then () else
                        (case up of
                           C.Lower => setZ (work, j, i, C.cConj (getZ (work, i, j)))
                         | C.Upper => setZ (work, i, j, C.cConj (getZ (work, j, i)));
                         symJ (j + 1))
                    in symJ 0; symI (i + 1) end
                in symI 0 end

              val scaleA = scaleDownC128Arr (n * n, work)
            in
              if Real.== (scaleA, 0.0) then
                {values = Tensor.zeros TensorDtype.f64 [n],
                 vectors = if wantVecs then Tensor.identity TensorDtype.c128 n else Tensor.zeros TensorDtype.c128 [0, 0]}
              else
                let
                  val d = RealArray.array (n, 0.0)
                  val eC = Array.array (n, C.cZero ())
                  val betas = RealArray.array (n, 0.0)
                  val pVec = Array.array (n, C.cZero ())

                  fun triStep k =
                    if k >= n - 2 then ()
                    else
                      let
                        val normX = scaledC128Norm (n - 1 - k, fn dIdx => getZ (work, k + 1 + dIdx, k))
                      in
                    if Real.== (normX, 0.0) then
                      (Array.update (eC, k, C.cZero ());
                       RealArray.update (betas, k, 0.0);
                       triStep (k + 1))
                    else
                      let
                        val x0 = getZ (work, k + 1, k)
                        val ax0 = C.cAbs x0
                        val phase =
                          if Real.== (ax0, 0.0) then C.cOne ()
                          else {re = #re x0 / ax0, im = #im x0 / ax0}
                        val sigma = {re = #re phase * normX, im = #im phase * normX}
                        val v0 = C.cAdd (x0, sigma)
                        val () = setZ (work, k + 1, k, C.cOne ())
                        fun scaleV (i, v2) =
                          if i >= n then v2
                          else
                            let
                              val vi = C.cDiv (getZ (work, i, k), v0)
                              val () = setZ (work, i, k, vi)
                            in
                              scaleV (i + 1, v2 + #re vi * #re vi + #im vi * #im vi)
                            end
                        val v2 = scaleV (k + 2, 1.0)
                        val beta = 2.0 / v2
                        val () = RealArray.update (betas, k, beta)
                        val () = Array.update (eC, k, C.cNeg sigma)

                        fun calcP i =
                          if i >= n then ()
                          else
                            let
                              fun dot (j, acc) =
                                if j >= n then acc
                                else dot (j + 1, C.cAdd (acc, C.cMul (getZ (work, i, j), getZ (work, j, k))))
                              val pi = dot (k + 1, C.cZero ())
                            in
                              Array.update (pVec, i, {re = beta * #re pi, im = beta * #im pi});
                              calcP (i + 1)
                            end
                        val () = calcP (k + 1)

                        fun dotVP (i, acc) =
                          if i >= n then acc
                          else dotVP (i + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (work, i, k)), Array.sub (pVec, i))))
                        val alpha = 0.5 * beta * #re (dotVP (k + 1, C.cZero ()))
                        fun makeW i =
                          if i >= n then ()
                          else
                            let
                              val vi = getZ (work, i, k)
                              val pi = Array.sub (pVec, i)
                            in
                              Array.update (pVec, i, C.cSub (pi, {re = alpha * #re vi, im = alpha * #im vi}));
                              makeW (i + 1)
                            end
                        val () = makeW (k + 1)

                        fun updI i =
                          if i >= n then ()
                          else
                            let
                              val vi = getZ (work, i, k)
                              val wi = Array.sub (pVec, i)
                              fun updJ j =
                                if j > i then ()
                                else
                                  let
                                    val vj = getZ (work, j, k)
                                    val wj = Array.sub (pVec, j)
                                    val sub1 = C.cMul (vi, C.cConj wj)
                                    val sub2 = C.cMul (wi, C.cConj vj)
                                    val nv = C.cSub (C.cSub (getZ (work, i, j), sub1), sub2)
                                  in
                                    if i = j then
                                      setZ (work, i, i, {re = #re nv, im = 0.0})
                                    else
                                      (setZ (work, i, j, nv);
                                       setZ (work, j, i, C.cConj nv));
                                    updJ (j + 1)
                                  end
                            in updJ (k + 1); updI (i + 1) end
                        val () = updI (k + 1)
                      in
                        triStep (k + 1)
                      end
                  end
              val () = triStep 0
              val () =
                let fun fillD i = if i >= n then () else (RealArray.update (d, i, #re (getZ (work, i, i))); fillD (i + 1))
                in fillD 0 end
              val () = if n >= 2 then Array.update (eC, n - 2, getZ (work, n - 1, n - 2)) else ()

              (* Convert complex subdiagonal eC[0..n-2] to real e[0..n-2] via diagonal unitary S *)
              val e = RealArray.array (n, 0.0)
              val sDiag = Array.array (n, C.cOne ())
              val () =
                let
                  fun phLoop k =
                    if k >= n - 1 then ()
                    else
                      let
                        val ck = Array.sub (eC, k)
                        val ak = C.cAbs ck
                        val () = RealArray.update (e, k, ak)
                        val sk = Array.sub (sDiag, k)
                        val nextS =
                          if Real.== (ak, 0.0) then sk
                          else C.cMul (sk, {re = #re ck / ak, im = #im ck / ak})
                        val () = Array.update (sDiag, k + 1, nextS)
                      in
                        phLoop (k + 1)
                      end
                in
                  phLoop 0
                end

              val z = if wantVecs then mkEyeC128Arr n else RealArray.array (0, 0.0)
              val () =
                if not wantVecs then ()
                else
                  let
                    (* Initialize Z to S diagonal unitary, then apply Householder reflectors from left *)
                    fun initS i = if i >= n then () else (setZ (z, i, i, Array.sub (sDiag, i)); initS (i + 1))
                    val () = initS 0
                    fun accum k =
                      if k < 0 then ()
                      else
                        let
                          val beta = RealArray.sub (betas, k)
                        in
                          if Real.== (beta, 0.0) then accum (k - 1)
                          else
                            let
                              fun updCol c =
                                if c >= n then ()
                                else
                                  let
                                    fun dot (i, acc) =
                                      if i >= n then acc
                                      else dot (i + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (work, i, k)), getZ (z, i, c))))
                                    val sc0 = dot (k + 1, C.cZero ())
                                    val sc = {re = beta * #re sc0, im = beta * #im sc0}
                                    fun subV i =
                                      if i >= n then ()
                                      else
                                        (setZ (z, i, c, C.cSub (getZ (z, i, c), C.cMul (sc, getZ (work, i, k))));
                                         subV (i + 1))
                                  in
                                    subV (k + 1);
                                    updCol (c + 1)
                                  end
                            in
                              updCol (k + 1);
                              accum (k - 1)
                            end
                        end
                  in
                    accum (n - 3)
                  end

              val () = tridiagQLF64 (wantVecs, n, d, e, z, true)
              val () = sortEigAscending (n, d, z, wantVecs, true)
              val () =
                if Real.== (scaleA, 1.0) then ()
                else let fun sc i = if i >= n then () else (RealArray.update (d, i, RealArray.sub (d, i) * scaleA); sc (i + 1))
                     in sc 0 end
            in
              {values = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1],
                                   offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector d)},
               vectors = if wantVecs then c128ArrToTensor (n, n, z) else Tensor.zeros TensorDtype.c128 [0, 0]}
            end
            end
    end

  (* ---- Golub-Kahan / Demmel-Kahan Bidiagonal QR SVD ---- *)

  fun bidiagSvds (wantU : bool, wantVt : bool, mU : int, nV : int, k : int,
                  d : RealArray.array, e : RealArray.array,
                  uArr : RealArray.array, vtArr : RealArray.array, isComplex : bool) : unit =
    if k = 0 then ()
    else if k = 1 then
      let
        val d0 = RealArray.sub (d, 0)
      in
        if d0 < 0.0 then
          (RealArray.update (d, 0, ~d0);
           if wantU then
             if isComplex then
               let fun negR r = if r >= mU then () else
                     let val p = 2 * (r * k + 0)
                     in RealArray.update (uArr, p, ~(RealArray.sub (uArr, p)));
                        RealArray.update (uArr, p + 1, ~(RealArray.sub (uArr, p + 1)));
                        negR (r + 1) end
               in negR 0 end
             else
               let fun negR r = if r >= mU then () else
                     let val p = r * k
                     in RealArray.update (uArr, p, ~(RealArray.sub (uArr, p))); negR (r + 1) end
               in negR 0 end
           else ())
        else ()
      end
    else
      let
        (* Scale active bidiagonal entries by max element to prevent squaring overflow/underflow *)
        val maxVal =
          let
            fun scan (i, mx) =
              if i >= k then mx
              else
                let
                  val ad = Real.abs (RealArray.sub (d, i))
                  val ae = if i < k - 1 then Real.abs (RealArray.sub (e, i)) else 0.0
                in scan (i + 1, Real.max (mx, Real.max (ad, ae))) end
          in scan (0, 0.0) end
        val () =
          if Real.== (maxVal, 0.0) then ()
          else
            let
              fun sc i = if i >= k then () else
                (RealArray.update (d, i, RealArray.sub (d, i) / maxVal);
                 if i < k - 1 then RealArray.update (e, i, RealArray.sub (e, i) / maxVal) else ();
                 sc (i + 1))
              val () = sc 0

              val tol = 16.0 * machEps

              fun rotColsU (i : int, j : int, cs : real, sn : real) =
                if not wantU then ()
                else if isComplex then
                  let
                    fun loop r = if r >= mU then () else
                      let
                        val p0 = 2 * (r * k + i)
                        val p1 = 2 * (r * k + j)
                        val u0r = RealArray.sub (uArr, p0) and u0i = RealArray.sub (uArr, p0 + 1)
                        val u1r = RealArray.sub (uArr, p1) and u1i = RealArray.sub (uArr, p1 + 1)
                      in
                        RealArray.update (uArr, p0, cs * u0r + sn * u1r);
                        RealArray.update (uArr, p0 + 1, cs * u0i + sn * u1i);
                        RealArray.update (uArr, p1, ~sn * u0r + cs * u1r);
                        RealArray.update (uArr, p1 + 1, ~sn * u0i + cs * u1i);
                        loop (r + 1)
                      end
                  in loop 0 end
                else
                  let
                    fun loop r = if r >= mU then () else
                      let
                        val p0 = r * k + i and p1 = r * k + j
                        val u0 = RealArray.sub (uArr, p0) and u1 = RealArray.sub (uArr, p1)
                      in
                        RealArray.update (uArr, p0, cs * u0 + sn * u1);
                        RealArray.update (uArr, p1, ~sn * u0 + cs * u1);
                        loop (r + 1)
                      end
                  in loop 0 end

              fun rotRowsVt (i : int, j : int, cs : real, sn : real) =
                if not wantVt then ()
                else if isComplex then
                  let
                    fun loop c = if c >= nV then () else
                      let
                        val p0 = 2 * (i * nV + c)
                        val p1 = 2 * (j * nV + c)
                        val v0r = RealArray.sub (vtArr, p0) and v0i = RealArray.sub (vtArr, p0 + 1)
                        val v1r = RealArray.sub (vtArr, p1) and v1i = RealArray.sub (vtArr, p1 + 1)
                      in
                        RealArray.update (vtArr, p0, cs * v0r + sn * v1r);
                        RealArray.update (vtArr, p0 + 1, cs * v0i + sn * v1i);
                        RealArray.update (vtArr, p1, ~sn * v0r + cs * v1r);
                        RealArray.update (vtArr, p1 + 1, ~sn * v0i + cs * v1i);
                        loop (c + 1)
                      end
                  in loop 0 end
                else
                  let
                    fun loop c = if c >= nV then () else
                      let
                        val p0 = i * nV + c and p1 = j * nV + c
                        val v0 = RealArray.sub (vtArr, p0) and v1 = RealArray.sub (vtArr, p1)
                      in
                        RealArray.update (vtArr, p0, cs * v0 + sn * v1);
                        RealArray.update (vtArr, p1, ~sn * v0 + cs * v1);
                        loop (c + 1)
                      end
                  in loop 0 end

              (* Zero out e[p] when d[p] = 0 by left rotations against rows p+1..iHigh *)
              fun chaseZeroDiag (p : int, iHigh : int) =
                let
                  fun chase (j, bulge) =
                    if j > iHigh then ()
                    else
                      let
                        val dj = RealArray.sub (d, j)
                        val (cs, sn, r) = givensReal (dj, bulge)
                        val () = RealArray.update (d, j, r)
                        val () = rotColsU (j, p, cs, sn) (* Wait: left rot between rows p and j *)
                      in
                        if j < iHigh then
                          let
                            val ej = RealArray.sub (e, j)
                            val nextBulge = ~sn * ej
                          in
                            RealArray.update (e, j, cs * ej);
                            chase (j + 1, nextBulge)
                          end
                        else ()
                      end
                  val bulge0 = RealArray.sub (e, p)
                  val () = RealArray.update (e, p, 0.0)
                in
                  (* Left Givens between row j and row p:
                     G * [bulge at (p, j); d[j] at (j, j)] -> [0; r]
                     row_p_new = cs*row_p - sn*row_j => U col_p' = cs*col_p - sn*col_j, col_j' = sn*col_p + cs*col_j
                     Using (cs, sn, r) = givensReal(dj, bulge) puts r at (j, j) with col_j' = cs*col_j + sn*col_p! *)
                  chase (p + 1, bulge0)
                end

              (* Main sweep loop *)
              fun mainLoop (iHigh : int, iter : int) =
                if iHigh <= 0 then ()
                else
                  let
                    val em1 = Real.abs (RealArray.sub (e, iHigh - 1))
                    val thresh = tol * (Real.abs (RealArray.sub (d, iHigh - 1)) + Real.abs (RealArray.sub (d, iHigh)))
                  in
                    if not (Real.isFinite em1) orelse not (Real.isFinite thresh) then
                      TensorError.fail (TensorError.ConvergenceFailure, "svd: non-finite intermediate value in bidiagonal QR")
                    else if em1 <= thresh orelse Real.== (em1, 0.0) then
                      (RealArray.update (e, iHigh - 1, 0.0);
                       mainLoop (iHigh - 1, 0))
                    else if iter >= 80 * k then
                      TensorError.fail (TensorError.ConvergenceFailure, "svd: bidiagonal QR did not converge")
                    else
                      let
                        fun findLow j =
                          if j <= 0 then 0
                          else
                            let
                              val ej = Real.abs (RealArray.sub (e, j - 1))
                              val t = tol * (Real.abs (RealArray.sub (d, j - 1)) + Real.abs (RealArray.sub (d, j)))
                            in
                              if ej <= t orelse Real.== (ej, 0.0) then
                                (RealArray.update (e, j - 1, 0.0); j)
                              else findLow (j - 1)
                            end
                        val iLow = findLow (iHigh - 1)
                        fun findZeroD j =
                          if j >= iHigh then NONE
                          else
                            let
                              val adj = Real.abs (RealArray.sub (d, j))
                              val aej = Real.abs (RealArray.sub (e, j))
                            in
                              if Real.== (adj, 0.0) orelse adj <= machEps * aej then SOME j
                              else findZeroD (j + 1)
                            end
                      in
                        case findZeroD iLow of
                          SOME p => (chaseZeroDiag (p, iHigh); mainLoop (iHigh, iter + 1))
                        | NONE =>
                            let
                              val dm1 = RealArray.sub (d, iHigh - 1)
                              val dm = RealArray.sub (d, iHigh)
                              val ehm1 = RealArray.sub (e, iHigh - 1)
                              val ehm2 = if iHigh - 1 > iLow then RealArray.sub (e, iHigh - 2) else 0.0
                              val d0 = RealArray.sub (d, iLow)
                              val e0 = RealArray.sub (e, iLow)
                              val subMax =
                                Real.max (Real.max (Real.abs dm1, Real.abs dm),
                                Real.max (Real.max (Real.abs ehm1, Real.abs ehm2),
                                          Real.max (Real.abs d0, Real.abs e0)))
                              (* Estimate smallest singular value in [iLow .. iHigh] for zero-shift switch *)
                              val useZeroShift =
                                let
                                  val absDm = Real.abs dm
                                  val absD0 = Real.abs d0
                                in
                                  Real.== (subMax, 0.0)
                                  orelse (iter > 0 andalso iter mod 10 = 0)
                                  orelse absDm <= 1.0e~4 * absD0
                                  orelse absD0 <= 1.0e~4 * absDm
                                end
                              val (f0, g0) =
                                if useZeroShift then
                                  (d0, e0)
                                else
                                  let
                                    (* Scale locally by subMax so tiny sub-blocks (e.g. 1e-200) never underflow squaring *)
                                    val sdm1 = dm1 / subMax
                                    val sdm = dm / subMax
                                    val sehm1 = ehm1 / subMax
                                    val sehm2 = ehm2 / subMax
                                    val sd0 = d0 / subMax
                                    val se0 = e0 / subMax
                                    val t11 = sdm1 * sdm1 + sehm2 * sehm2
                                    val t12 = sdm1 * sehm1
                                    val t22 = sdm * sdm + sehm1 * sehm1
                                    val delta = 0.5 * (t11 - t22)
                                    val mu =
                                      if Real.== (t12, 0.0) then t22
                                      else
                                        let
                                          val sq = C.cHypot (delta, t12)
                                          val denom = delta + (if delta >= 0.0 then sq else ~sq)
                                        in
                                          t22 - (t12 * t12) / denom
                                        end
                                  in
                                    (sd0 * sd0 - mu, sd0 * se0)
                                  end

                              fun sweep (i, f, g) =
                                if i >= iHigh then ()
                                else
                                  let
                                    val (cs, sn, r1) = givensReal (f, g)
                                    val () = if i > iLow then RealArray.update (e, i - 1, r1) else ()
                                    val di = RealArray.sub (d, i)
                                    val ei = RealArray.sub (e, i)
                                    val di1 = RealArray.sub (d, i + 1)
                                    val f1 = cs * di + sn * ei
                                    val eiNew = ~sn * di + cs * ei
                                    val g1 = sn * di1
                                    val di1New = cs * di1
                                    val () = rotRowsVt (i, i + 1, cs, sn)

                                    val (cosl, sinl, r2) = givensReal (f1, g1)
                                    val () = RealArray.update (d, i, r2)
                                    val f2 = cosl * eiNew + sinl * di1New
                                    val di1Fin = ~sinl * eiNew + cosl * di1New
                                    val () = RealArray.update (d, i + 1, di1Fin)
                                    val () = rotColsU (i, i + 1, cosl, sinl)
                                  in
                                    if i < iHigh - 1 then
                                      let
                                        val ei1 = RealArray.sub (e, i + 1)
                                        val g2 = sinl * ei1
                                        val () = RealArray.update (e, i + 1, cosl * ei1)
                                      in
                                        sweep (i + 1, f2, g2)
                                      end
                                    else
                                      RealArray.update (e, i, f2)
                                  end
                            in
                              sweep (iLow, f0, g0);
                              mainLoop (iHigh, iter + 1)
                            end
                      end
                  end
              val () = mainLoop (k - 1, 0)

              (* Canonicalize signs and rescale back by maxVal *)
              fun canonSigns i =
                if i >= k then ()
                else
                  let
                    val di = RealArray.sub (d, i)
                    val () =
                      if di < 0.0 then
                        (RealArray.update (d, i, ~di * maxVal);
                         if wantU then
                           if isComplex then
                             let fun negR r = if r >= mU then () else
                                   let val p = 2 * (r * k + i)
                                   in RealArray.update (uArr, p, ~(RealArray.sub (uArr, p)));
                                      RealArray.update (uArr, p + 1, ~(RealArray.sub (uArr, p + 1)));
                                      negR (r + 1) end
                             in negR 0 end
                           else
                             let fun negR r = if r >= mU then () else
                                   let val p = r * k + i
                                   in RealArray.update (uArr, p, ~(RealArray.sub (uArr, p))); negR (r + 1) end
                             in negR 0 end
                         else ())
                      else RealArray.update (d, i, di * maxVal)
                  in
                    canonSigns (i + 1)
                  end
              val () = canonSigns 0

              (* Sort singular values descending, permuting U columns and V^H rows *)
              fun sortDesc i =
                if i >= k - 1 then ()
                else
                  let
                    fun findMax (j, bj, bv) =
                      if j >= k then bj
                      else let val v = RealArray.sub (d, j)
                           in if v > bv then findMax (j + 1, j, v) else findMax (j + 1, bj, bv) end
                    val best = findMax (i + 1, i, RealArray.sub (d, i))
                    val () =
                      if best <> i then
                        let
                          val t = RealArray.sub (d, i)
                          val () = RealArray.update (d, i, RealArray.sub (d, best))
                          val () = RealArray.update (d, best, t)
                          val () =
                            if not wantU then ()
                            else if isComplex then
                              let fun sw r = if r >= mU then () else
                                    let val p1 = 2 * (r * k + i) and p2 = 2 * (r * k + best)
                                        val tr = RealArray.sub (uArr, p1) and ti = RealArray.sub (uArr, p1 + 1)
                                    in RealArray.update (uArr, p1, RealArray.sub (uArr, p2));
                                       RealArray.update (uArr, p1 + 1, RealArray.sub (uArr, p2 + 1));
                                       RealArray.update (uArr, p2, tr);
                                       RealArray.update (uArr, p2 + 1, ti);
                                       sw (r + 1) end
                              in sw 0 end
                            else
                              let fun sw r = if r >= mU then () else
                                    let val p1 = r * k + i and p2 = r * k + best
                                        val tv = RealArray.sub (uArr, p1)
                                    in RealArray.update (uArr, p1, RealArray.sub (uArr, p2));
                                       RealArray.update (uArr, p2, tv);
                                       sw (r + 1) end
                              in sw 0 end
                          val () =
                            if not wantVt then ()
                            else if isComplex then
                              let fun sw c = if c >= nV then () else
                                    let val p1 = 2 * (i * nV + c) and p2 = 2 * (best * nV + c)
                                        val tr = RealArray.sub (vtArr, p1) and ti = RealArray.sub (vtArr, p1 + 1)
                                    in RealArray.update (vtArr, p1, RealArray.sub (vtArr, p2));
                                       RealArray.update (vtArr, p1 + 1, RealArray.sub (vtArr, p2 + 1));
                                       RealArray.update (vtArr, p2, tr);
                                       RealArray.update (vtArr, p2 + 1, ti);
                                       sw (c + 1) end
                              in sw 0 end
                            else
                              let fun sw c = if c >= nV then () else
                                    let val p1 = i * nV + c and p2 = best * nV + c
                                        val tv = RealArray.sub (vtArr, p1)
                                    in RealArray.update (vtArr, p1, RealArray.sub (vtArr, p2));
                                       RealArray.update (vtArr, p2, tv);
                                       sw (c + 1) end
                              in sw 0 end
                        in () end
                      else ()
                  in
                    sortDesc (i + 1)
                  end
              val () = sortDesc 0
            in
              ()
            end
      in
        ()
      end

  (* ---- Householder Bidiagonalization (m >= n >= 1) ---- *)

  fun bidiagQRSVDF64 (wantUV : bool, mode : C.svd_mode, a : Tensor.f64)
    : {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      (* m >= n >= 1 *)
      val k = n
      val work = f64ToArr a
      val d = RealArray.array (k, 0.0)
      val e = RealArray.array (k, 0.0)
      val tauQ = RealArray.array (k, 0.0)
      val tauP = RealArray.array (k, 0.0)

      fun reduce j =
        if j >= n then ()
        else
          let
            (* Left Householder on col j, rows j..m-1 *)
            val nrmL = scaledF64Norm (m - j, fn idx => RealArray.sub (work, (j + idx) * n + j))
            val () =
              if Real.== (nrmL, 0.0) then
                (RealArray.update (d, j, 0.0); RealArray.update (tauQ, j, 0.0))
              else
                let
                  val x0 = RealArray.sub (work, j * n + j)
                  val sigma = if x0 >= 0.0 then nrmL else ~nrmL
                  val v0 = x0 + sigma
                  val () = RealArray.update (work, j * n + j, 1.0)
                  fun sc (i, v2) =
                    if i >= m then v2
                    else let val vi = RealArray.sub (work, i * n + j) / v0
                         in RealArray.update (work, i * n + j, vi); sc (i + 1, v2 + vi * vi) end
                  val beta = 2.0 / sc (j + 1, 1.0)
                  val () = RealArray.update (tauQ, j, beta)
                  val () = RealArray.update (d, j, ~sigma)
                  (* Apply (I - beta v v^T) from left to cols j+1..n-1 *)
                  fun appCol c =
                    if c >= n then ()
                    else
                      let
                        fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealArray.sub (work, i * n + j) * RealArray.sub (work, i * n + c))
                        val sc = beta * dot (j, 0.0)
                        fun upd i = if i >= m then () else
                          (RealArray.update (work, i * n + c, RealArray.sub (work, i * n + c) - sc * RealArray.sub (work, i * n + j));
                           upd (i + 1))
                      in upd j; appCol (c + 1) end
                in appCol (j + 1) end

            (* Right Householder on row j, cols j+1..n-1 *)
            val () =
              if j >= n - 1 then ()
              else
                let
                  val nrmR = scaledF64Norm (n - (j + 1), fn idx => RealArray.sub (work, j * n + (j + 1 + idx)))
                in
                  if Real.== (nrmR, 0.0) then
                    (RealArray.update (e, j, 0.0); RealArray.update (tauP, j, 0.0))
                  else
                    let
                      val x0 = RealArray.sub (work, j * n + (j + 1))
                      val sigma = if x0 >= 0.0 then nrmR else ~nrmR
                      val v0 = x0 + sigma
                      val () = RealArray.update (work, j * n + (j + 1), 1.0)
                      fun sc (c, v2) =
                        if c >= n then v2
                        else let val vc = RealArray.sub (work, j * n + c) / v0
                             in RealArray.update (work, j * n + c, vc); sc (c + 1, v2 + vc * vc) end
                      val beta = 2.0 / sc (j + 2, 1.0)
                      val () = RealArray.update (tauP, j, beta)
                      val () = RealArray.update (e, j, ~sigma)
                      (* Apply (I - beta v v^T) from right to rows j+1..m-1 *)
                      fun appRow r =
                        if r >= m then ()
                        else
                          let
                            fun dot (c, acc) = if c >= n then acc else dot (c + 1, acc + RealArray.sub (work, r * n + c) * RealArray.sub (work, j * n + c))
                            val sc = beta * dot (j + 1, 0.0)
                            fun upd c = if c >= n then () else
                              (RealArray.update (work, r * n + c, RealArray.sub (work, r * n + c) - sc * RealArray.sub (work, j * n + c));
                               upd (c + 1))
                          in upd (j + 1); appRow (r + 1) end
                    in appRow (j + 1) end
                end
          in
            reduce (j + 1)
          end
      val () = reduce 0

      val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
      val uArr =
        if not wantUV then RealArray.array (0, 0.0)
        else
          let
            val arr = RealArray.array (m * uCols, 0.0)
            fun initI i = if i >= uCols then () else (RealArray.update (arr, i * uCols + i, 1.0); initI (i + 1))
            val () = initI 0
            fun accum j =
              if j < 0 then ()
              else
                let
                  val beta = RealArray.sub (tauQ, j)
                in
                  if Real.== (beta, 0.0) then accum (j - 1)
                  else
                    let
                      fun updC c =
                        if c >= uCols then ()
                        else
                          let
                            fun dot (i, acc) =
                              if i >= m then acc
                              else dot (i + 1, acc + (if i = j then 1.0 else RealArray.sub (work, i * n + j)) * RealArray.sub (arr, i * uCols + c))
                            val sc = beta * dot (j, 0.0)
                            fun subV i =
                              if i >= m then ()
                              else
                                let val vi = if i = j then 1.0 else RealArray.sub (work, i * n + j)
                                in RealArray.update (arr, i * uCols + c, RealArray.sub (arr, i * uCols + c) - sc * vi); subV (i + 1) end
                          in subV j; updC (c + 1) end
                    in updC j; accum (j - 1) end
                end
            val () = accum (k - 1)
          in arr end

      val vtArr =
        if not wantUV then RealArray.array (0, 0.0)
        else
          let
            val arr = mkEyeF64Arr n
            fun accum j =
              if j < 0 then ()
              else
                let
                  val beta = RealArray.sub (tauP, j)
                in
                  if Real.== (beta, 0.0) then accum (j - 1)
                  else
                    let
                      fun updC c =
                        if c >= n then ()
                        else
                          let
                            fun dot (r, acc) =
                              if r >= n then acc
                              else dot (r + 1, acc + (if r = j + 1 then 1.0 else RealArray.sub (work, j * n + r)) * RealArray.sub (arr, r * n + c))
                            val sc = beta * dot (j + 1, 0.0)
                            fun subV r =
                              if r >= n then ()
                              else
                                let val vr = if r = j + 1 then 1.0 else RealArray.sub (work, j * n + r)
                                in RealArray.update (arr, r * n + c, RealArray.sub (arr, r * n + c) - sc * vr); subV (r + 1) end
                          in subV (j + 1); updC (c + 1) end
                    in updC (j + 1); accum (j - 1) end
                end
            val () = accum (k - 2)
            (* accum computed V_B = H_0 * ... * H_{k-2}; transpose in place to get V_B^T *)
            fun trI r = if r >= n then () else
              let fun trJ c = if c >= n then () else
                    let val p1 = r * n + c and p2 = c * n + r
                        val tmp = RealArray.sub (arr, p1)
                    in RealArray.update (arr, p1, RealArray.sub (arr, p2));
                       RealArray.update (arr, p2, tmp);
                       trJ (c + 1) end
              in trJ (r + 1); trI (r + 1) end
            val () = trI 0
          in arr end

      (* Note: in uArr (m x uCols), rotColsU indexes column i via (r * k + i), so we pass uCompact = [m, k] or handle uCols = m *)
      (* Cleanest: bidiagSvds operates on first k columns of uArr; copy U[:, 0..k-1] if SvdFull! *)
      val uWork =
        if not wantUV then uArr
        else if uCols = k then uArr
        else RealArray.tabulate (m * k, fn idx => RealArray.sub (uArr, (idx div k) * uCols + (idx mod k)))
      val () = bidiagSvds (wantUV, wantUV, m, n, k, d, e, uWork, vtArr, false)
      val () =
        if wantUV andalso uCols > k then
          let
            fun cp r = if r >= m then () else
              let fun cpC c = if c >= k then () else
                    (RealArray.update (uArr, r * uCols + c, RealArray.sub (uWork, r * k + c)); cpC (c + 1))
              in cpC 0; cp (r + 1) end
          in cp 0 end
        else ()
    in
      {u = if wantUV then f64ArrToTensor (m, uCols, if uCols = k then uWork else uArr) else Tensor.zeros TensorDtype.f64 [0, 0],
       s = I.makeRaw {dtype = TensorDtype.f64, shape = [k], strides = [1], offset = 0, size = k, cap = k, store = D.SReal64 (RealArray.vector d)},
       vh = if wantUV then f64ArrToTensor (n, n, vtArr) else Tensor.zeros TensorDtype.f64 [0, 0]}
    end

  fun bidiagQRSVDC128 (wantUV : bool, mode : C.svd_mode, a : Tensor.c128)
    : {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      (* m >= n >= 1 *)
      val k = n
      val work = c128ToArr a
      fun getZ (arr, cols, r, c) =
        let val p = 2 * (r * cols + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, cols, r, c, {re, im} : TensorDtype.complex128) =
        let val p = 2 * (r * cols + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

      val dC = Array.array (k, C.cZero ())
      val eC = Array.array (k, C.cZero ())
      val tauQ = RealArray.array (k, 0.0)
      val tauP = RealArray.array (k, 0.0)

      fun reduce j =
        if j >= n then ()
        else
          let
            val nrmL = scaledC128Norm (m - j, fn idx => getZ (work, n, j + idx, j))
            val () =
              if Real.== (nrmL, 0.0) then
                (Array.update (dC, j, C.cZero ()); RealArray.update (tauQ, j, 0.0))
              else
                let
                  val x0 = getZ (work, n, j, j)
                  val ax0 = C.cAbs x0
                  val ph = if Real.== (ax0, 0.0) then C.cOne () else {re = #re x0 / ax0, im = #im x0 / ax0}
                  val sigma = {re = #re ph * nrmL, im = #im ph * nrmL}
                  val v0 = C.cAdd (x0, sigma)
                  val () = setZ (work, n, j, j, C.cOne ())
                  fun sc (i, v2) =
                    if i >= m then v2
                    else let val vi = C.cDiv (getZ (work, n, i, j), v0)
                         in setZ (work, n, i, j, vi); sc (i + 1, v2 + #re vi * #re vi + #im vi * #im vi) end
                  val beta = 2.0 / sc (j + 1, 1.0)
                  val () = RealArray.update (tauQ, j, beta)
                  val () = Array.update (dC, j, C.cNeg sigma)
                  (* Apply (I - beta v v^H) from left to cols j+1..n-1 *)
                  fun appCol c =
                    if c >= n then ()
                    else
                      let
                        fun dot (i, acc) =
                          if i >= m then acc
                          else dot (i + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (work, n, i, j)), getZ (work, n, i, c))))
                        val sc0 = dot (j, C.cZero ())
                        val scZ = {re = beta * #re sc0, im = beta * #im sc0}
                        fun upd i = if i >= m then () else
                          (setZ (work, n, i, c, C.cSub (getZ (work, n, i, c), C.cMul (scZ, getZ (work, n, i, j))));
                           upd (i + 1))
                      in upd j; appCol (c + 1) end
                in appCol (j + 1) end

            val () =
              if j >= n - 1 then ()
              else
                let
                  val nrmR = scaledC128Norm (n - (j + 1), fn idx => getZ (work, n, j, j + 1 + idx))
                in
                  if Real.== (nrmR, 0.0) then
                    (Array.update (eC, j, C.cZero ()); RealArray.update (tauP, j, 0.0))
                  else
                    let
                      (* We store row Householder vector v (with H_R = I - beta v v^H applied from RIGHT, so x * H_R = -sig e_0).
                         Note x * (I - beta v v^H) = x - beta (x v) v^H: here v = conj(x) + conj(sig) e_0,
                         OR store v_conj = x + sig e_0 in work[j, j+1..] and apply (I - beta v v^H) where v = conj(v_conj)!
                         With v_r = conj(work[j, r]), (x * v) = sum x_c * conj(v_conj_c) and x_c -= beta * (x*v) * v_conj_c! *)
                      val x0 = getZ (work, n, j, j + 1)
                      val ax0 = C.cAbs x0
                      val ph = if Real.== (ax0, 0.0) then C.cOne () else {re = #re x0 / ax0, im = #im x0 / ax0}
                      val sigma = {re = #re ph * nrmR, im = #im ph * nrmR}
                      val v0 = C.cAdd (x0, sigma)
                      val () = setZ (work, n, j, j + 1, C.cOne ())
                      fun sc (c, v2) =
                        if c >= n then v2
                        else let val vc = C.cDiv (getZ (work, n, j, c), v0)
                             in setZ (work, n, j, c, vc); sc (c + 1, v2 + #re vc * #re vc + #im vc * #im vc) end
                      val beta = 2.0 / sc (j + 2, 1.0)
                      val () = RealArray.update (tauP, j, beta)
                      val () = Array.update (eC, j, C.cNeg sigma)
                      fun appRow r =
                        if r >= m then ()
                        else
                          let
                            fun dot (c, acc) =
                              if c >= n then acc
                              else dot (c + 1, C.cAdd (acc, C.cMul (getZ (work, n, r, c), C.cConj (getZ (work, n, j, c)))))
                            val sc0 = dot (j + 1, C.cZero ())
                            val scZ = {re = beta * #re sc0, im = beta * #im sc0}
                            fun upd c = if c >= n then () else
                              (setZ (work, n, r, c, C.cSub (getZ (work, n, r, c), C.cMul (scZ, getZ (work, n, j, c))));
                               upd (c + 1))
                          in upd (j + 1); appRow (r + 1) end
                    in appRow (j + 1) end
                end
          in
            reduce (j + 1)
          end
      val () = reduce 0

      (* Phase diagonalization D_L^H B D_R = real upper bidiagonal (d, e) *)
      val d = RealArray.array (k, 0.0)
      val e = RealArray.array (k, 0.0)
      val lDiag = Array.array (k, C.cOne ())
      val rDiag = Array.array (k, C.cOne ())
      val () =
        let
          fun ph i =
            if i >= k then ()
            else
              let
                val ri = Array.sub (rDiag, i)
                val dr = C.cMul (Array.sub (dC, i), ri)
                val adr = C.cAbs dr
                val () = RealArray.update (d, i, adr)
                val li = if Real.== (adr, 0.0) then C.cOne () else {re = #re dr / adr, im = #im dr / adr}
                val () = Array.update (lDiag, i, li)
                val () =
                  if i < k - 1 then
                    let
                      val ei = Array.sub (eC, i)
                      val aei = C.cAbs ei
                      val () = RealArray.update (e, i, aei)
                      val nextR =
                        if Real.== (aei, 0.0) then C.cOne ()
                        else
                          let val prod = C.cMul (li, C.cConj ei)
                          in {re = #re prod / aei, im = #im prod / aei} end
                    in
                      Array.update (rDiag, i + 1, nextR)
                    end
                  else ()
              in
                ph (i + 1)
              end
        in
          ph 0
        end

      val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
      val uArr =
        if not wantUV then RealArray.array (0, 0.0)
        else
          let
            val arr = RealArray.array (2 * m * uCols, 0.0)
            fun initI i = if i >= uCols then () else
              (setZ (arr, uCols, i, i, if i < k then Array.sub (lDiag, i) else C.cOne ());
               initI (i + 1))
            val () = initI 0
            fun accum j =
              if j < 0 then ()
              else
                let val beta = RealArray.sub (tauQ, j)
                in
                  if Real.== (beta, 0.0) then accum (j - 1)
                  else
                    let
                      fun updC c =
                        if c >= uCols then ()
                        else
                          let
                            fun dot (i, acc) =
                              if i >= m then acc
                              else
                                let val vi = if i = j then C.cOne () else getZ (work, n, i, j)
                                in dot (i + 1, C.cAdd (acc, C.cMul (C.cConj vi, getZ (arr, uCols, i, c)))) end
                            val sc0 = dot (j, C.cZero ())
                            val scZ = {re = beta * #re sc0, im = beta * #im sc0}
                            fun subV i =
                              if i >= m then ()
                              else
                                let val vi = if i = j then C.cOne () else getZ (work, n, i, j)
                                in setZ (arr, uCols, i, c, C.cSub (getZ (arr, uCols, i, c), C.cMul (scZ, vi)));
                                   subV (i + 1) end
                          in subV j; updC (c + 1) end
                    in updC j; accum (j - 1) end
                end
            val () = accum (k - 1)
          in arr end

      val vtArr =
        if not wantUV then RealArray.array (0, 0.0)
        else
          let
            val arr = RealArray.array (2 * n * n, 0.0)
            (* Accumulate V_B^H = D_R^H * H_{k-2} * ... * H_0, i.e., start with D_R^H and multiply H_j on the RIGHT!
               Since H_R(j) had row vector v = conj(work[j, j+1..]), H_R(j)^H = H_R(j) applied to V^H on the right:
               row_r <- row_r - beta * (row_r * conj(v)) * v^T = row_r - beta * (row_r * v_stored) * conj(v_stored)
               Wait: check! Earlier x' = x - beta * (x * conj(v_stored)) * v_stored, so H_R(j) as column op (right-mult):
               (x * H_R) * (H_R * V^H) = x * V^H, so V^H_new = H_R * V^H: left-mult on V^H!
               With D_R^H on the LEFT of V_B^H: apply H_j from the LEFT first (accumulating V_B^H), then multiply row i by conj(rDiag[i])! *)
            fun initI i = if i >= n then () else (setZ (arr, n, i, i, C.cOne ()); initI (i + 1))
            val () = initI 0
            fun accum j =
              if j < 0 then ()
              else
                let val beta = RealArray.sub (tauP, j)
                in
                  if Real.== (beta, 0.0) then accum (j - 1)
                  else
                    let
                      fun updC c =
                        if c >= n then ()
                        else
                          let
                            (* Multiply H_R(j) from the LEFT on col c of V^H:
                               Recall H_R(j) applied from right on row y gave y_new = y - beta (y * conj(vs)) * vs.
                               As matrix M: M_{a, b} = delta_{a, b} - beta * conj(vs_a) * vs_b.
                               Wait: (y M)_b = y_b - beta (sum_a y_a conj(vs_a)) vs_b -> M_{a,b} = delta_{ab} - beta conj(vs_a) vs_b.
                               Check M^2 = I: sum_b conj(vs_a) vs_b conj(vs_b) vs_c = ||vs||^2 conj(vs_a) vs_c! And M^H = M!
                               So (M * col)_a = col_a - beta * conj(vs_a) * (sum_b vs_b * col_b)! *)
                            fun dot (b, acc) =
                              if b >= n then acc
                              else
                                let val vsb = if b = j + 1 then C.cOne () else getZ (work, n, j, b)
                                in dot (b + 1, C.cAdd (acc, C.cMul (vsb, getZ (arr, n, b, c)))) end
                            val sc0 = dot (j + 1, C.cZero ())
                            val scZ = {re = beta * #re sc0, im = beta * #im sc0}
                            fun subV a =
                              if a >= n then ()
                              else
                                let val vsa = if a = j + 1 then C.cOne () else getZ (work, n, j, a)
                                in setZ (arr, n, a, c, C.cSub (getZ (arr, n, a, c), C.cMul (scZ, C.cConj vsa)));
                                   subV (a + 1) end
                          in subV (j + 1); updC (c + 1) end
                    in updC (j + 1); accum (j - 1) end
                end
            val () = accum (k - 2)
            (* accum computed V_B = H_0 * ... * H_{k-2}; conjugate-transpose in place to get V_B^H *)
            fun adjI r = if r >= n then () else
              let
                val () = setZ (arr, n, r, r, C.cConj (getZ (arr, n, r, r)))
                fun adjJ c = if c >= n then () else
                  let val z1 = getZ (arr, n, r, c)
                      val z2 = getZ (arr, n, c, r)
                  in setZ (arr, n, r, c, C.cConj z2);
                     setZ (arr, n, c, r, C.cConj z1);
                     adjJ (c + 1) end
              in adjJ (r + 1); adjI (r + 1) end
            val () = adjI 0
            (* Left-multiply by D_R^H *)
            fun applyDR i = if i >= k then () else
              let
                val cr = C.cConj (Array.sub (rDiag, i))
                fun lp c = if c >= n then () else (setZ (arr, n, i, c, C.cMul (cr, getZ (arr, n, i, c))); lp (c + 1))
              in lp 0; applyDR (i + 1) end
            val () = applyDR 0
          in arr end

      val uWork =
        if not wantUV then uArr
        else if uCols = k then uArr
        else
          let
            val cw = RealArray.array (2 * m * k, 0.0)
            fun cp r = if r >= m then () else
              let fun cpC c = if c >= k then () else (setZ (cw, k, r, c, getZ (uArr, uCols, r, c)); cpC (c + 1))
              in cpC 0; cp (r + 1) end
          in cp 0; cw end
      val () = bidiagSvds (wantUV, wantUV, m, n, k, d, e, uWork, vtArr, true)
      val () =
        if wantUV andalso uCols > k then
          let
            fun cp r = if r >= m then () else
              let fun cpC c = if c >= k then () else (setZ (uArr, uCols, r, c, getZ (uWork, k, r, c)); cpC (c + 1))
              in cpC 0; cp (r + 1) end
          in cp 0 end
        else ()
    in
      {u = if wantUV then c128ArrToTensor (m, uCols, if uCols = k then uWork else uArr) else Tensor.zeros TensorDtype.c128 [0, 0],
       s = I.makeRaw {dtype = TensorDtype.f64, shape = [k], strides = [1], offset = 0, size = k, cap = k, store = D.SReal64 (RealArray.vector d)},
       vh = if wantUV then c128ArrToTensor (n, n, vtArr) else Tensor.zeros TensorDtype.c128 [0, 0]}
    end

  (* ---- One-Sided Jacobi SVD (m >= n >= 1, Demmel-Veselic) ---- *)

  fun jacobiSVDF64 (wantUV : bool, mode : C.svd_mode, a : Tensor.f64)
    : {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val wArr = f64ToArr a
      val vArr = mkEyeF64Arr n
      val tol = 4.0 * machEps
      val maxSweeps = 60

      fun colNorm (arr, cols, c) =
        scaledF64Norm (m, fn r => RealArray.sub (arr, r * cols + c))

      fun sweeps sw =
        if sw >= maxSweeps then ()
        else
          let
            val changed = ref false
            fun loopP p =
              if p >= n - 1 then ()
              else
                let
                  fun loopQ q =
                    if q >= n then ()
                    else
                      let
                        val nrmP = colNorm (wArr, n, p)
                        val nrmQ = colNorm (wArr, n, q)
                        val mx = Real.max (nrmP, nrmQ)
                      in
                        if Real.== (nrmP, 0.0) orelse Real.== (nrmQ, 0.0) then loopQ (q + 1)
                        else
                          let
                            val u = nrmP / mx
                            val v = nrmQ / mx
                            val app = u * u
                            val aqq = v * v
                            val apq =
                              let fun lp (r, acc) = if r >= m then acc
                                    else lp (r + 1, acc + (RealArray.sub (wArr, r * n + p) / mx) * (RealArray.sub (wArr, r * n + q) / mx))
                              in lp (0, 0.0) end
                            val prod = u * v
                          in
                            if Real.abs apq > tol * prod andalso prod > 0.0 then
                              let
                                val () = changed := true
                                val tau = (aqq - app) / (2.0 * apq)
                                val t = if tau >= 0.0 then 1.0 / (tau + Math.sqrt (1.0 + tau * tau))
                                        else ~1.0 / (~tau + Math.sqrt (1.0 + tau * tau))
                                val c = 1.0 / Math.sqrt (1.0 + t * t)
                                val s = t * c
                                fun rotW r = if r >= m then () else
                                  let val xp = RealArray.sub (wArr, r * n + p)
                                      val xq = RealArray.sub (wArr, r * n + q)
                                  in RealArray.update (wArr, r * n + p, c * xp - s * xq);
                                     RealArray.update (wArr, r * n + q, s * xp + c * xq);
                                     rotW (r + 1) end
                                fun rotV r = if r >= n then () else
                                  let val xp = RealArray.sub (vArr, r * n + p)
                                      val xq = RealArray.sub (vArr, r * n + q)
                                  in RealArray.update (vArr, r * n + p, c * xp - s * xq);
                                     RealArray.update (vArr, r * n + q, s * xp + c * xq);
                                     rotV (r + 1) end
                              in
                                rotW 0; rotV 0; loopQ (q + 1)
                              end
                            else loopQ (q + 1)
                          end
                      end
                in loopQ (p + 1); loopP (p + 1) end
          in
            loopP 0;
            if !changed then sweeps (sw + 1) else ()
          end
      val () = sweeps 0

      val sArr = RealArray.tabulate (n, fn j => colNorm (wArr, n, j))
      (* Sort descending *)
      val order = Array.tabulate (n, fn i => i)
      val () =
        let
          fun sel i = if i >= n - 1 then () else
            let
              fun fm (j, bj, bv) = if j >= n then bj else
                let val v = RealArray.sub (sArr, Array.sub (order, j))
                in if v > bv then fm (j + 1, j, v) else fm (j + 1, bj, bv) end
              val best = fm (i + 1, i, RealArray.sub (sArr, Array.sub (order, i)))
              val tmp = Array.sub (order, i)
            in Array.update (order, i, Array.sub (order, best)); Array.update (order, best, tmp); sel (i + 1) end
        in sel 0 end

      val sSorted = RealArray.tabulate (n, fn i => RealArray.sub (sArr, Array.sub (order, i)))
      val uCols = case mode of C.SvdFull => m | C.SvdReduced => n
      val uArr = RealArray.array (m * uCols, 0.0)
      val vtArr = RealArray.array (n * n, 0.0)

      val () =
        if not wantUV then ()
        else
          let
            fun fillCol j =
              if j >= n then ()
              else
                let
                  val src = Array.sub (order, j)
                  val sj = RealArray.sub (sArr, src)
                  val () =
                    if sj > 0.0 then
                      let fun cp r = if r >= m then () else
                            (RealArray.update (uArr, r * uCols + j, RealArray.sub (wArr, r * n + src) / sj);
                             cp (r + 1))
                      in cp 0 end
                    else ()
                  fun cpV c = if c >= n then () else
                    (RealArray.update (vtArr, j * n + c, RealArray.sub (vArr, c * n + src)); cpV (c + 1))
                in
                  cpV 0; fillCol (j + 1)
                end
            val () = fillCol 0

            (* Re-orthogonalize all U columns against prior columns (preserving true orthogonal
               tiny-singular-value directions while replacing parallel rounding noise via basis completion). *)
            fun orthoFrom (jStart, colLimit) =
              let
                fun projectAgainstPrev (j : int) =
                  let
                    fun proj prev =
                      if prev >= j then ()
                      else
                        let
                          fun dot (r, acc) = if r >= m then acc else
                            dot (r + 1, acc + RealArray.sub (uArr, r * uCols + prev) * RealArray.sub (uArr, r * uCols + j))
                          val d = dot (0, 0.0)
                          fun sub r = if r >= m then () else
                            (RealArray.update (uArr, r * uCols + j, RealArray.sub (uArr, r * uCols + j) - d * RealArray.sub (uArr, r * uCols + prev));
                             sub (r + 1))
                        in sub 0; proj (prev + 1) end
                  in
                    proj 0; proj 0
                  end
                fun fillK j =
                  if j >= colLimit then ()
                  else
                    let
                      val nrm0 = colNorm (uArr, uCols, j)
                      val okExisting =
                        if nrm0 > 0.5 then
                          (if j > 0 then projectAgainstPrev j else ();
                           let val nrm1 = colNorm (uArr, uCols, j)
                           in
                             if nrm1 > 0.1 then
                               (let fun sc r = if r >= m then () else (RealArray.update (uArr, r * uCols + j, RealArray.sub (uArr, r * uCols + j) / nrm1); sc (r + 1))
                                in sc 0 end; true)
                             else false
                           end)
                        else false
                    in
                      if okExisting then fillK (j + 1)
                      else
                        let
                          fun tryBasis b =
                            if b >= m then ()
                            else
                              let
                                fun init r = if r >= m then () else
                                  (RealArray.update (uArr, r * uCols + j, if r = b then 1.0 else 0.0); init (r + 1))
                                val () = init 0
                                val () = projectAgainstPrev j
                                val nn = colNorm (uArr, uCols, j)
                              in
                                if nn > 0.1 then
                                  let fun sc r = if r >= m then () else (RealArray.update (uArr, r * uCols + j, RealArray.sub (uArr, r * uCols + j) / nn); sc (r + 1))
                                  in sc 0 end
                                else tryBasis (b + 1)
                              end
                        in tryBasis 0; fillK (j + 1) end
                    end
              in fillK jStart end
          in
            orthoFrom (0, uCols)
          end
    in
      {u = if wantUV then f64ArrToTensor (m, uCols, uArr) else Tensor.zeros TensorDtype.f64 [0, 0],
       s = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1], offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector sSorted)},
       vh = if wantUV then f64ArrToTensor (n, n, vtArr) else Tensor.zeros TensorDtype.f64 [0, 0]}
    end

  fun jacobiSVDC128 (wantUV : bool, mode : C.svd_mode, a : Tensor.c128)
    : {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val wArr = c128ToArr a
      val vArr = mkEyeC128Arr n
      fun getZ (arr, cols, r, c) =
        let val p = 2 * (r * cols + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, cols, r, c, {re, im} : TensorDtype.complex128) =
        let val p = 2 * (r * cols + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

      val tol = 4.0 * machEps
      val maxSweeps = 60

      fun colNorm (arr, cols, c) =
        scaledC128Norm (m, fn r => getZ (arr, cols, r, c))

      fun sweeps sw =
        if sw >= maxSweeps then ()
        else
          let
            val changed = ref false
            fun loopP p =
              if p >= n - 1 then ()
              else
                let
                  fun loopQ q =
                    if q >= n then ()
                    else
                      let
                        val nrmP = colNorm (wArr, n, p)
                        val nrmQ = colNorm (wArr, n, q)
                        val mx = Real.max (nrmP, nrmQ)
                      in
                        if Real.== (nrmP, 0.0) orelse Real.== (nrmQ, 0.0) then loopQ (q + 1)
                        else
                          let
                            val u = nrmP / mx
                            val v = nrmQ / mx
                            val app = u * u
                            val aqq = v * v
                            val apq =
                              let fun lp (r, acc) = if r >= m then acc else
                                    let val zp = getZ (wArr, n, r, p)
                                        val zq = getZ (wArr, n, r, q)
                                        val sp = {re = #re zp / mx, im = #im zp / mx}
                                        val sq = {re = #re zq / mx, im = #im zq / mx}
                                    in lp (r + 1, C.cAdd (acc, C.cMul (C.cConj sp, sq))) end
                              in lp (0, C.cZero ()) end
                            val aapq = C.cAbs apq
                            val prod = u * v
                          in
                            if aapq > tol * prod andalso prod > 0.0 then
                              let
                                val () = changed := true
                                val ph = {re = #re apq / aapq, im = ~(#im apq) / aapq}
                                val () =
                                  if Real.abs (#im apq) > 0.0 orelse #re apq < 0.0 then
                                    let
                                      fun phW r = if r >= m then () else (setZ (wArr, n, r, q, C.cMul (ph, getZ (wArr, n, r, q))); phW (r + 1))
                                      fun phV r = if r >= n then () else (setZ (vArr, n, r, q, C.cMul (ph, getZ (vArr, n, r, q))); phV (r + 1))
                                    in phW 0; phV 0 end
                                  else ()
                                val tau = (aqq - app) / (2.0 * aapq)
                                val t = if tau >= 0.0 then 1.0 / (tau + Math.sqrt (1.0 + tau * tau))
                                        else ~1.0 / (~tau + Math.sqrt (1.0 + tau * tau))
                                val c = 1.0 / Math.sqrt (1.0 + t * t)
                                val s = t * c
                                fun rotW r = if r >= m then () else
                                  let val xp = getZ (wArr, n, r, p)
                                      val xq = getZ (wArr, n, r, q)
                                  in setZ (wArr, n, r, p, {re = c * #re xp - s * #re xq, im = c * #im xp - s * #im xq});
                                     setZ (wArr, n, r, q, {re = s * #re xp + c * #re xq, im = s * #im xp + c * #im xq});
                                     rotW (r + 1) end
                                fun rotV r = if r >= n then () else
                                  let val xp = getZ (vArr, n, r, p)
                                      val xq = getZ (vArr, n, r, q)
                                  in setZ (vArr, n, r, p, {re = c * #re xp - s * #re xq, im = c * #im xp - s * #im xq});
                                     setZ (vArr, n, r, q, {re = s * #re xp + c * #re xq, im = s * #im xp + c * #im xq});
                                     rotV (r + 1) end
                              in
                                rotW 0; rotV 0; loopQ (q + 1)
                              end
                            else loopQ (q + 1)
                          end
                      end
                in loopQ (p + 1); loopP (p + 1) end
          in
            loopP 0;
            if !changed then sweeps (sw + 1) else ()
          end
      val () = sweeps 0

      val sArr = RealArray.tabulate (n, fn j => colNorm (wArr, n, j))
      val order = Array.tabulate (n, fn i => i)
      val () =
        let
          fun sel i = if i >= n - 1 then () else
            let
              fun fm (j, bj, bv) = if j >= n then bj else
                let val v = RealArray.sub (sArr, Array.sub (order, j))
                in if v > bv then fm (j + 1, j, v) else fm (j + 1, bj, bv) end
              val best = fm (i + 1, i, RealArray.sub (sArr, Array.sub (order, i)))
              val tmp = Array.sub (order, i)
            in Array.update (order, i, Array.sub (order, best)); Array.update (order, best, tmp); sel (i + 1) end
        in sel 0 end

      val sSorted = RealArray.tabulate (n, fn i => RealArray.sub (sArr, Array.sub (order, i)))
      val uCols = case mode of C.SvdFull => m | C.SvdReduced => n
      val uArr = RealArray.array (2 * m * uCols, 0.0)
      val vtArr = RealArray.array (2 * n * n, 0.0)

      val () =
        if not wantUV then ()
        else
          let
            fun fillCol j =
              if j >= n then ()
              else
                let
                  val src = Array.sub (order, j)
                  val sj = RealArray.sub (sArr, src)
                  val () =
                    if sj > 0.0 then
                      let fun cp r = if r >= m then () else
                            let val wv = getZ (wArr, n, r, src)
                            in setZ (uArr, uCols, r, j, {re = #re wv / sj, im = #im wv / sj}); cp (r + 1) end
                      in cp 0 end
                    else ()
                  fun cpV c = if c >= n then () else
                    (setZ (vtArr, n, j, c, C.cConj (getZ (vArr, n, c, src))); cpV (c + 1))
                in
                  cpV 0; fillCol (j + 1)
                end
            val () = fillCol 0

            fun fillZeroAndComp j =
              if j >= uCols then ()
              else
                let
                  fun projectAgainstPrev () =
                    let
                      fun proj prev =
                        if prev >= j then ()
                        else
                          let
                            fun dot (r, acc) = if r >= m then acc else
                              dot (r + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (uArr, uCols, r, prev)), getZ (uArr, uCols, r, j))))
                            val d = dot (0, C.cZero ())
                            fun sub r = if r >= m then () else
                              (setZ (uArr, uCols, r, j, C.cSub (getZ (uArr, uCols, r, j), C.cMul (d, getZ (uArr, uCols, r, prev))));
                               sub (r + 1))
                          in sub 0; proj (prev + 1) end
                    in proj 0; proj 0 end
                  val nrm0 = colNorm (uArr, uCols, j)
                  val okExisting =
                    if nrm0 > 0.5 then
                      (if j > 0 then projectAgainstPrev () else ();
                       let val nrm1 = colNorm (uArr, uCols, j)
                       in
                         if nrm1 > 0.1 then
                           (let fun sc r = if r >= m then () else
                                  let val v = getZ (uArr, uCols, r, j)
                                  in setZ (uArr, uCols, r, j, {re = #re v / nrm1, im = #im v / nrm1}); sc (r + 1) end
                            in sc 0 end; true)
                         else false
                       end)
                    else false
                in
                  if okExisting then fillZeroAndComp (j + 1)
                  else
                    let
                      fun tryBasis b =
                        if b >= m then ()
                        else
                          let
                            fun init r = if r >= m then () else
                              (setZ (uArr, uCols, r, j, if r = b then C.cOne () else C.cZero ()); init (r + 1))
                            val () = init 0
                            val () = projectAgainstPrev ()
                            val nn = colNorm (uArr, uCols, j)
                          in
                            if nn > 0.1 then
                              let fun sc r = if r >= m then () else
                                    let val v = getZ (uArr, uCols, r, j)
                                    in setZ (uArr, uCols, r, j, {re = #re v / nn, im = #im v / nn}); sc (r + 1) end
                              in sc 0 end
                            else tryBasis (b + 1)
                          end
                    in tryBasis 0; fillZeroAndComp (j + 1) end
                end
          in
            fillZeroAndComp 0
          end
    in
      {u = if wantUV then c128ArrToTensor (m, uCols, uArr) else Tensor.zeros TensorDtype.c128 [0, 0],
       s = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1], offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector sSorted)},
       vh = if wantUV then c128ArrToTensor (n, n, vtArr) else Tensor.zeros TensorDtype.c128 [0, 0]}
    end

  (* ---- Chan's R-SVD + Wide Transpose Dispatch ---- *)

  fun svd2DF64 (wantUV : bool, mode : C.svd_mode, algo : C.svd_algo, a : Tensor.f64)
    : {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
      val bk = C.currentBackend ()
    in
      case (wantUV andalso k >= #minDim bk, #dgesvd bk) of
        (true, SOME cb) => cb (mode, a)
      | _ =>
          if m = 0 orelse n = 0 then
            let
              val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
              val vhRows = case mode of C.SvdFull => n | C.SvdReduced => k
            in
              {u = if wantUV then I.slice (Tensor.identity TensorDtype.f64 m, [I.All, I.Range {start = SOME 0, stop = SOME uCols, step = SOME 1}])
                   else Tensor.zeros TensorDtype.f64 [0, 0],
               s = Tensor.zeros TensorDtype.f64 [0],
               vh = if wantUV then I.slice (Tensor.identity TensorDtype.f64 n, [I.Range {start = SOME 0, stop = SOME vhRows, step = SOME 1}, I.All])
                    else Tensor.zeros TensorDtype.f64 [0, 0]}
            end
          else if m < n then
            let
              val aT = I.permute (a, [1, 0])
              val {u = vtT, s, vh = uT} = svd2DF64 (wantUV, mode, algo, aT)
            in
              {u = if wantUV then I.permute (uT, [1, 0]) else Tensor.zeros TensorDtype.f64 [0, 0],
               s = s,
               vh = if wantUV then I.permute (vtT, [1, 0]) else Tensor.zeros TensorDtype.f64 [0, 0]}
            end
          else
            let
              val (scaleA, aSc) = scaleDownF64Tensor a
            in
              if Real.== (scaleA, 0.0) then
                let
                  val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
                  val vhRows = case mode of C.SvdFull => n | C.SvdReduced => k
                in
                  {u = if wantUV then I.slice (Tensor.identity TensorDtype.f64 m, [I.All, I.Range {start = SOME 0, stop = SOME uCols, step = SOME 1}])
                       else Tensor.zeros TensorDtype.f64 [0, 0],
                   s = Tensor.zeros TensorDtype.f64 [k],
                   vh = if wantUV then I.slice (Tensor.identity TensorDtype.f64 n, [I.Range {start = SOME 0, stop = SOME vhRows, step = SOME 1}, I.All])
                        else Tensor.zeros TensorDtype.f64 [0, 0]}
                end
              else
                let
                  fun coreSvd (md, mat) =
                    case algo of
                      C.SvdJacobi => jacobiSVDF64 (wantUV, md, mat)
                    | C.SvdBidiagQr => bidiagQRSVDF64 (wantUV, md, mat)
                  val {u, s = sSc, vh} =
                    if 10 * m >= 16 * n andalso n >= 1 then
                      if not wantUV then
                        let val {r, ...} = C.qr2DF64 (C.QrROnly, aSc)
                        in coreSvd (C.SvdReduced, r) end
                      else
                        let
                          val qMode = case mode of C.SvdFull => C.QrComplete | C.SvdReduced => C.QrReduced
                          val {q, r} = C.qr2DF64 (qMode, aSc)
                          val rTop = I.slice (r, [I.Range {start = SOME 0, stop = SOME n, step = SOME 1}, I.All])
                          val {u = uR, s, vh} = coreSvd (C.SvdReduced, rTop)
                          val u =
                            case mode of
                              C.SvdReduced => Blas.matmul (q, uR)
                            | C.SvdFull =>
                                let
                                  val q1 = I.slice (q, [I.All, I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
                                  val q2 = I.slice (q, [I.All, I.Range {start = SOME n, stop = SOME m, step = SOME 1}])
                                  val u1 = Blas.matmul (q1, uR)
                                in
                                  Tensor.concat {axis = 1} [u1, q2]
                                end
                        in
                          {u = u, s = s, vh = vh}
                        end
                    else
                      coreSvd (mode, aSc)
                in
                  {u = u, s = rescaleF64Tensor (scaleA, sSc), vh = vh}
                end
            end
    end

  fun svd2DC128 (wantUV : bool, mode : C.svd_mode, algo : C.svd_algo, a : Tensor.c128)
    : {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
      val bk = C.currentBackend ()
    in
      case (wantUV andalso k >= #minDim bk, #zgesvd bk) of
        (true, SOME cb) => cb (mode, a)
      | _ =>
          if m = 0 orelse n = 0 then
            let
              val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
              val vhRows = case mode of C.SvdFull => n | C.SvdReduced => k
            in
              {u = if wantUV then I.slice (Tensor.identity TensorDtype.c128 m, [I.All, I.Range {start = SOME 0, stop = SOME uCols, step = SOME 1}])
                   else Tensor.zeros TensorDtype.c128 [0, 0],
               s = Tensor.zeros TensorDtype.f64 [0],
               vh = if wantUV then I.slice (Tensor.identity TensorDtype.c128 n, [I.Range {start = SOME 0, stop = SOME vhRows, step = SOME 1}, I.All])
                    else Tensor.zeros TensorDtype.c128 [0, 0]}
            end
          else if m < n then
            let
              val aH = Tensor.conj (I.permute (a, [1, 0]))
              val {u = vtH, s, vh = uH} = svd2DC128 (wantUV, mode, algo, aH)
            in
              {u = if wantUV then Tensor.conj (I.permute (uH, [1, 0])) else Tensor.zeros TensorDtype.c128 [0, 0],
               s = s,
               vh = if wantUV then Tensor.conj (I.permute (vtH, [1, 0])) else Tensor.zeros TensorDtype.c128 [0, 0]}
            end
          else
            let
              val (scaleA, aSc) = scaleDownC128Tensor a
            in
              if Real.== (scaleA, 0.0) then
                let
                  val uCols = case mode of C.SvdFull => m | C.SvdReduced => k
                  val vhRows = case mode of C.SvdFull => n | C.SvdReduced => k
                in
                  {u = if wantUV then I.slice (Tensor.identity TensorDtype.c128 m, [I.All, I.Range {start = SOME 0, stop = SOME uCols, step = SOME 1}])
                       else Tensor.zeros TensorDtype.c128 [0, 0],
                   s = Tensor.zeros TensorDtype.f64 [k],
                   vh = if wantUV then I.slice (Tensor.identity TensorDtype.c128 n, [I.Range {start = SOME 0, stop = SOME vhRows, step = SOME 1}, I.All])
                        else Tensor.zeros TensorDtype.c128 [0, 0]}
                end
              else
                let
                  fun coreSvd (md, mat) =
                    case algo of
                      C.SvdJacobi => jacobiSVDC128 (wantUV, md, mat)
                    | C.SvdBidiagQr => bidiagQRSVDC128 (wantUV, md, mat)
                  val {u, s = sSc, vh} =
                    if 10 * m >= 16 * n andalso n >= 1 then
                      if not wantUV then
                        let val {r, ...} = C.qr2DC128 (C.QrROnly, aSc)
                        in coreSvd (C.SvdReduced, r) end
                      else
                        let
                          val qMode = case mode of C.SvdFull => C.QrComplete | C.SvdReduced => C.QrReduced
                          val {q, r} = C.qr2DC128 (qMode, aSc)
                          val rTop = I.slice (r, [I.Range {start = SOME 0, stop = SOME n, step = SOME 1}, I.All])
                          val {u = uR, s, vh} = coreSvd (C.SvdReduced, rTop)
                          val u =
                            case mode of
                              C.SvdReduced => Blas.matmul (q, uR)
                            | C.SvdFull =>
                                let
                                  val q1 = I.slice (q, [I.All, I.Range {start = SOME 0, stop = SOME n, step = SOME 1}])
                                  val q2 = I.slice (q, [I.All, I.Range {start = SOME n, stop = SOME m, step = SOME 1}])
                                  val u1 = Blas.matmul (q1, uR)
                                in
                                  Tensor.concat {axis = 1} [u1, q2]
                                end
                        in
                          {u = u, s = s, vh = vh}
                        end
                    else
                      coreSvd (mode, aSc)
                in
                  {u = u, s = rescaleF64Tensor (scaleA, sSc), vh = vh}
                end
            end
    end

  (* ---- Pinverse, Rank, Matrix Norm, Condition Number, Least Squares ---- *)

  fun pinv2DF64 (eps : real, rcondOpt : real option, a : Tensor.f64) : Tensor.f64 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
    in
      if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 [n, m]
      else
        let
          val {u, s, vh} = svd2DF64 (true, C.SvdReduced, C.SvdBidiagQr, a)
          val k = Int.min (m, n)
          val sv = I.toRealVector s
          val sMax = if k > 0 then RealVector.sub (sv, 0) else 0.0
          val rc = case rcondOpt of SOME r => r | NONE => Real.fromInt (Int.max (m, n)) * eps
          val cutoff = rc * sMax
          val sInv = Tensor.tabulate TensorDtype.f64 ([k, 1], fn [i, _] =>
            let val si = RealVector.sub (sv, i)
            in if si > 0.0 andalso si > cutoff then 1.0 / si else 0.0 end | _ => 0.0)
          val sInvUH = Tensor.mul (sInv, I.permute (u, [1, 0]))
        in
          Blas.matmul (I.permute (vh, [1, 0]), sInvUH)
        end
    end

  fun pinv2DC128 (eps : real, rcondOpt : real option, a : Tensor.c128) : Tensor.c128 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
    in
      if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.c128 [n, m]
      else
        let
          val {u, s, vh} = svd2DC128 (true, C.SvdReduced, C.SvdBidiagQr, a)
          val k = Int.min (m, n)
          val sv = I.toRealVector s
          val sMax = if k > 0 then RealVector.sub (sv, 0) else 0.0
          val rc = case rcondOpt of SOME r => r | NONE => Real.fromInt (Int.max (m, n)) * eps
          val cutoff = rc * sMax
          val sInv = Tensor.tabulate TensorDtype.c128 ([k, 1], fn [i, _] =>
            let val si = RealVector.sub (sv, i)
            in if si > 0.0 andalso si > cutoff then {re = 1.0 / si, im = 0.0} else C.cZero () end | _ => C.cZero ())
          val sInvUH = Tensor.mul (sInv, Tensor.conj (I.permute (u, [1, 0])))
        in
          Blas.matmul (Tensor.conj (I.permute (vh, [1, 0])), sInvUH)
        end
    end

  fun lstsq2DF64 (eps : real, rcondOpt : real option, a : Tensor.f64, b : Tensor.f64)
    : {solution : Tensor.f64, residuals : Tensor.f64, rank : Int64.int, singularValues : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val nrhs = case I.shape b of [_, c] => c | _ => 0
      val k = Int.min (m, n)
    in
      if k = 0 then
        {solution = Tensor.zeros TensorDtype.f64 [n, nrhs],
         residuals = Tensor.zeros TensorDtype.f64 [0],
         rank = Int64.fromInt 0,
         singularValues = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          val {u, s, vh} = svd2DF64 (true, C.SvdReduced, C.SvdBidiagQr, a)
          val sv = I.toRealVector s
          val sMax = RealVector.sub (sv, 0)
          val rc = case rcondOpt of SOME r => r | NONE => Real.fromInt (Int.max (m, n)) * eps
          val cutoff = rc * sMax
          val rk =
            let fun cnt (i, c) =
                  if i >= k then c
                  else let val si = RealVector.sub (sv, i)
                       in if si > 0.0 andalso si > cutoff then cnt (i + 1, c + 1) else cnt (i + 1, c) end
            in cnt (0, 0) end
          val uTb = Blas.matmul (I.permute (u, [1, 0]), b)
          val sInv = Tensor.tabulate TensorDtype.f64 ([k, 1], fn [i, _] =>
            let val si = RealVector.sub (sv, i)
            in if si > 0.0 andalso si > cutoff then 1.0 / si else 0.0 end | _ => 0.0)
          val scaled = Tensor.mul (sInv, uTb)
          val sol = Blas.matmul (I.permute (vh, [1, 0]), scaled)
          val residuals =
            if m > n andalso rk = n then
              let
                val res = Tensor.sub (b, Blas.matmul (a, sol))
                val sq = Tensor.mul (res, res)
              in
                Tensor.sum {axes = SOME [0], keepdims = false} sq
              end
            else Tensor.zeros TensorDtype.f64 [0]
        in
          {solution = sol, residuals = residuals, rank = Int64.fromInt rk, singularValues = s}
        end
    end

  fun lstsq2DC128 (eps : real, rcondOpt : real option, a : Tensor.c128, b : Tensor.c128)
    : {solution : Tensor.c128, residuals : Tensor.f64, rank : Int64.int, singularValues : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val nrhs = case I.shape b of [_, c] => c | _ => 0
      val k = Int.min (m, n)
    in
      if k = 0 then
        {solution = Tensor.zeros TensorDtype.c128 [n, nrhs],
         residuals = Tensor.zeros TensorDtype.f64 [0],
         rank = Int64.fromInt 0,
         singularValues = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          val {u, s, vh} = svd2DC128 (true, C.SvdReduced, C.SvdBidiagQr, a)
          val sv = I.toRealVector s
          val sMax = RealVector.sub (sv, 0)
          val rc = case rcondOpt of SOME r => r | NONE => Real.fromInt (Int.max (m, n)) * eps
          val cutoff = rc * sMax
          val rk =
            let fun cnt (i, c) =
                  if i >= k then c
                  else let val si = RealVector.sub (sv, i)
                       in if si > 0.0 andalso si > cutoff then cnt (i + 1, c + 1) else cnt (i + 1, c) end
            in cnt (0, 0) end
          val uHb = Blas.matmul (Tensor.conj (I.permute (u, [1, 0])), b)
          val sInv = Tensor.tabulate TensorDtype.c128 ([k, 1], fn [i, _] =>
            let val si = RealVector.sub (sv, i)
            in if si > 0.0 andalso si > cutoff then {re = 1.0 / si, im = 0.0} else C.cZero () end | _ => C.cZero ())
          val scaled = Tensor.mul (sInv, uHb)
          val sol = Blas.matmul (Tensor.conj (I.permute (vh, [1, 0])), scaled)
          val residuals =
            if m > n andalso rk = n then
              let
                val res = Tensor.sub (b, Blas.matmul (a, sol))
                val absRes = Tensor.absC128 res
                val sq = Tensor.mul (absRes, absRes)
              in
                Tensor.sum {axes = SOME [0], keepdims = false} sq
              end
            else Tensor.zeros TensorDtype.f64 [0]
        in
          {solution = sol, residuals = residuals, rank = Int64.fromInt rk, singularValues = s}
        end
    end

  (* ---- Generalized Symmetric / Hermitian EVD ---- *)

  fun eighGen2DF64 (up : C.uplo, itype : C.gen_eig_type, a : Tensor.f64, b : Tensor.f64)
    : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val (mb, nb) = case I.shape b of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n orelse mb <> nb orelse m <> mb then
                 TensorError.fail (TensorError.ShapeMismatch, "eighGen: matrices must be square of identical size")
               else ()
    in
      if n = 0 then {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        let
          val aSym =
            let
              val work = f64ToArr a
              fun symI i = if i >= n then () else
                let fun symJ j = if j >= i then () else
                      (case up of
                         C.Lower => RealArray.update (work, j * n + i, RealArray.sub (work, i * n + j))
                       | C.Upper => RealArray.update (work, i * n + j, RealArray.sub (work, j * n + i));
                       symJ (j + 1))
                in symJ 0; symI (i + 1) end
            in symI 0; f64ArrToTensor (n, n, work) end
          val factor = C.potrf2DF64 (up, b)
          fun symm m = Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (m, I.permute (m, [1, 0])))
          fun triSolve (u, tr, matA, matB) =
            let val bu = case u of C.Lower => Blas.Lower | C.Upper => Blas.Upper
            in Blas.trsm {side = Blas.Left, uplo = bu, trans = tr, diag = Blas.NonUnit, alpha = 1.0} (matA, matB) end
        in
          case (itype, up) of
            (C.AxEqLambdaBx, C.Lower) =>
              let
                val y = triSolve (C.Lower, Blas.NoTrans, factor, aSym)
                val c = symm (I.permute (triSolve (C.Lower, Blas.NoTrans, factor, I.permute (y, [1, 0])), [1, 0]))
                val {values, vectors = z} = eigh2DF64 (true, C.Lower, c)
                val x = triSolve (C.Lower, Blas.Trans, factor, z)
              in {values = values, vectors = x} end
          | (C.AxEqLambdaBx, C.Upper) =>
              let
                val y = triSolve (C.Upper, Blas.Trans, factor, aSym)
                val c = symm (I.permute (triSolve (C.Upper, Blas.Trans, factor, I.permute (y, [1, 0])), [1, 0]))
                val {values, vectors = z} = eigh2DF64 (true, C.Upper, c)
                val x = triSolve (C.Upper, Blas.NoTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.ABxEqLambdaX, C.Lower) =>
              let
                val c = symm (Blas.matmul (Blas.matmul (I.permute (factor, [1, 0]), aSym), factor))
                val {values, vectors = z} = eigh2DF64 (true, C.Lower, c)
                val x = triSolve (C.Lower, Blas.Trans, factor, z)
              in {values = values, vectors = x} end
          | (C.ABxEqLambdaX, C.Upper) =>
              let
                val c = symm (Blas.matmul (Blas.matmul (factor, aSym), I.permute (factor, [1, 0])))
                val {values, vectors = z} = eigh2DF64 (true, C.Upper, c)
                val x = triSolve (C.Upper, Blas.NoTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.BAxEqLambdaX, C.Lower) =>
              let
                val c = symm (Blas.matmul (Blas.matmul (I.permute (factor, [1, 0]), aSym), factor))
                val {values, vectors = z} = eigh2DF64 (true, C.Lower, c)
                val x = Blas.matmul (factor, z)
              in {values = values, vectors = x} end
          | (C.BAxEqLambdaX, C.Upper) =>
              let
                val c = symm (Blas.matmul (Blas.matmul (factor, aSym), I.permute (factor, [1, 0])))
                val {values, vectors = z} = eigh2DF64 (true, C.Upper, c)
                val x = Blas.matmul (I.permute (factor, [1, 0]), z)
              in {values = values, vectors = x} end
        end
    end

  fun eighGen2DC128 (up : C.uplo, itype : C.gen_eig_type, a : Tensor.c128, b : Tensor.c128)
    : {values : Tensor.f64, vectors : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val (mb, nb) = case I.shape b of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n orelse mb <> nb orelse m <> mb then
                 TensorError.fail (TensorError.ShapeMismatch, "eighGen: matrices must be square of identical size")
               else ()
    in
      if n = 0 then {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val aHerm =
            let
              val work = c128ToArr a
              fun getZ (r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (work, p), im = RealArray.sub (work, p + 1)} end
              fun setZ (r, c, {re, im} : TensorDtype.complex128) =
                let val p = 2 * (r * n + c) in RealArray.update (work, p, re); RealArray.update (work, p + 1, im) end
              fun symI i = if i >= n then () else
                let
                  val () = setZ (i, i, {re = #re (getZ (i, i)), im = 0.0})
                  fun symJ j = if j >= i then () else
                    (case up of
                       C.Lower => setZ (j, i, C.cConj (getZ (i, j)))
                     | C.Upper => setZ (i, j, C.cConj (getZ (j, i)));
                     symJ (j + 1))
                in symJ 0; symI (i + 1) end
            in symI 0; c128ArrToTensor (n, n, work) end
          val factor = C.potrf2DC128 (up, b)
          fun herm m = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 0.5, im = 0.0},
                                   Tensor.add (m, Tensor.conj (I.permute (m, [1, 0]))))
          fun conjT m = Tensor.conj (I.permute (m, [1, 0]))
          fun triSolve (u, tr, matA, matB) =
            let val bu = case u of C.Lower => Blas.Lower | C.Upper => Blas.Upper
            in Blas.trsm {side = Blas.Left, uplo = bu, trans = tr, diag = Blas.NonUnit, alpha = C.cOne ()} (matA, matB) end
        in
          case (itype, up) of
            (C.AxEqLambdaBx, C.Lower) =>
              let
                val y = triSolve (C.Lower, Blas.NoTrans, factor, aHerm)
                val c = herm (conjT (triSolve (C.Lower, Blas.NoTrans, factor, conjT y)))
                val {values, vectors = z} = eigh2DC128 (true, C.Lower, c)
                val x = triSolve (C.Lower, Blas.ConjTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.AxEqLambdaBx, C.Upper) =>
              let
                val y = triSolve (C.Upper, Blas.ConjTrans, factor, aHerm)
                val c = herm (conjT (triSolve (C.Upper, Blas.ConjTrans, factor, conjT y)))
                val {values, vectors = z} = eigh2DC128 (true, C.Upper, c)
                val x = triSolve (C.Upper, Blas.NoTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.ABxEqLambdaX, C.Lower) =>
              let
                val c = herm (Blas.matmul (Blas.matmul (conjT factor, aHerm), factor))
                val {values, vectors = z} = eigh2DC128 (true, C.Lower, c)
                val x = triSolve (C.Lower, Blas.ConjTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.ABxEqLambdaX, C.Upper) =>
              let
                val c = herm (Blas.matmul (Blas.matmul (factor, aHerm), conjT factor))
                val {values, vectors = z} = eigh2DC128 (true, C.Upper, c)
                val x = triSolve (C.Upper, Blas.NoTrans, factor, z)
              in {values = values, vectors = x} end
          | (C.BAxEqLambdaX, C.Lower) =>
              let
                val c = herm (Blas.matmul (Blas.matmul (conjT factor, aHerm), factor))
                val {values, vectors = z} = eigh2DC128 (true, C.Lower, c)
                val x = Blas.matmul (factor, z)
              in {values = values, vectors = x} end
          | (C.BAxEqLambdaX, C.Upper) =>
              let
                val c = herm (Blas.matmul (Blas.matmul (factor, aHerm), conjT factor))
                val {values, vectors = z} = eigh2DC128 (true, C.Upper, c)
                val x = Blas.matmul (conjT factor, z)
              in {values = values, vectors = x} end
        end
    end
end
