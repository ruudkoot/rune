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

  (* ====================================================================== *)
  (* Pillar 2 (P2.M3a): GQR/GRQ, gglse, ggglm, GSVD (ggsvd3), Banded EVD    *)
  (* (sbev), Tridiagonal MRRR/Bisection (stevr), Subset EVD (syevr/syevx).  *)
  (* ====================================================================== *)

  datatype eig_range =
      EigAll
    | EigValue of {vl : real, vu : real}
    | EigIndex of {il : int, iu : int}

  fun rqCompleteF64 (a : Tensor.f64) : {r : Tensor.f64, q : Tensor.f64} =
    let
      val aRevT = I.permute (Tensor.flip (a, [0]), [1, 0])
      val {q = q0, r = r0} = C.qr2DF64 (C.QrComplete, aRevT)
      val l = I.permute (r0, [1, 0])
      val ql = I.permute (q0, [1, 0])
    in
      {r = Tensor.contiguous (Tensor.flip (l, [0, 1])),
       q = Tensor.contiguous (Tensor.flip (ql, [0]))}
    end

  fun rqCompleteC128 (a : Tensor.c128) : {r : Tensor.c128, q : Tensor.c128} =
    let
      val aRevH = Tensor.conj (I.permute (Tensor.flip (a, [0]), [1, 0]))
      val {q = q0, r = r0} = C.qr2DC128 (C.QrComplete, aRevH)
      val l = Tensor.conj (I.permute (r0, [1, 0]))
      val ql = Tensor.conj (I.permute (q0, [1, 0]))
    in
      {r = Tensor.contiguous (Tensor.flip (l, [0, 1])),
       q = Tensor.contiguous (Tensor.flip (ql, [0]))}
    end

  (* ---- Generalized QR (`gqr`) & Generalized RQ (`grq`) ---- *)

  fun gqr2D (a : 'a Tensor.t, b : 'a Tensor.t)
    : {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("gqr", dt)
      val () = C.checkSameDtype ("gqr", a, b)
      val () = C.checkFinite ("gqr", a)
      val () = C.checkFinite ("gqr", b)
      val (na, ma) = case I.shape a of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "gqr: a must be 2-D")
      val (nb, pb) = case I.shape b of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "gqr: b must be 2-D")
      val () = if na <> nb then TensorError.fail (TensorError.ShapeMismatch, "gqr: a and b must have same number of rows") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
      val (_, b64, bC128) = C.upcastFloatOrComplex b
    in
      if isC then
        let
          val {q, r} = C.qr2DC128 (C.QrComplete, aC128)
          val qhB = Blas.matmul (Tensor.conj (I.permute (q, [1, 0])), bC128)
          val {r = t, q = z} = rqCompleteC128 qhB
        in
          {q = Tensor.cast dt q, r = Tensor.cast dt r, z = Tensor.cast dt z, t = Tensor.cast dt t}
        end
      else
        let
          val {q, r} = C.qr2DF64 (C.QrComplete, a64)
          val qtB = Blas.matmul (I.permute (q, [1, 0]), b64)
          val {r = t, q = z} = rqCompleteF64 qtB
        in
          {q = Tensor.cast dt q, r = Tensor.cast dt r, z = Tensor.cast dt z, t = Tensor.cast dt t}
        end
    end

  fun grq2D (a : 'a Tensor.t, b : 'a Tensor.t)
    : {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("grq", dt)
      val () = C.checkSameDtype ("grq", a, b)
      val () = C.checkFinite ("grq", a)
      val () = C.checkFinite ("grq", b)
      val (ma, na) = case I.shape a of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "grq: a must be 2-D")
      val (pb, nb) = case I.shape b of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "grq: b must be 2-D")
      val () = if na <> nb then TensorError.fail (TensorError.ShapeMismatch, "grq: a and b must have same number of columns") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
      val (_, b64, bC128) = C.upcastFloatOrComplex b
    in
      if isC then
        let
          val {r, q} = rqCompleteC128 aC128
          val bQh = Blas.matmul (bC128, Tensor.conj (I.permute (q, [1, 0])))
          val {q = z, r = t} = C.qr2DC128 (C.QrComplete, bQh)
        in
          {r = Tensor.cast dt r, q = Tensor.cast dt q, z = Tensor.cast dt z, t = Tensor.cast dt t}
        end
      else
        let
          val {r, q} = rqCompleteF64 a64
          val bQt = Blas.matmul (b64, I.permute (q, [1, 0]))
          val {q = z, r = t} = C.qr2DF64 (C.QrComplete, bQt)
        in
          {r = Tensor.cast dt r, q = Tensor.cast dt q, z = Tensor.cast dt z, t = Tensor.cast dt t}
        end
    end

  (* ---- Equality-Constrained LS (`gglse`) & Gauss-Markov (`ggglm`) ---- *)

  fun checkUpperDiagF64 (opName : string, u : Tensor.f64, n : int) : unit =
    let
      val tol = machEps * Real.max (1.0, Blas.geNorm Blas.MatNormMax u)
      fun chk i = if i >= n then () else
        if Real.abs (Tensor.get (u, [i, i])) <= tol then
          TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular triangular factor")
        else chk (i + 1)
    in chk 0 end

  fun checkUpperDiagC128 (opName : string, u : Tensor.c128, n : int) : unit =
    let
      val tol = machEps * Real.max (1.0, Blas.geNorm Blas.MatNormMax u)
      fun chk i = if i >= n then () else
        if C.cAbs (Tensor.get (u, [i, i])) <= tol then
          TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular triangular factor")
        else chk (i + 1)
    in chk 0 end

  fun gglse2D (a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("gglse", dt)
      val () = C.checkSameDtype ("gglse", a, b)
      val () = C.checkSameDtype ("gglse", a, c)
      val () = C.checkSameDtype ("gglse", a, d)
      val () = C.checkFinite ("gglse", a)
      val () = C.checkFinite ("gglse", b)
      val () = C.checkFinite ("gglse", c)
      val () = C.checkFinite ("gglse", d)
      val (m, n) = case I.shape a of [r, col] => (r, col) | _ => TensorError.fail (TensorError.ShapeMismatch, "gglse: a must be 2-D")
      val (p, nb) = case I.shape b of [r, col] => (r, col) | _ => TensorError.fail (TensorError.ShapeMismatch, "gglse: b must be 2-D")
      val nc = case I.shape c of [r] => r | _ => TensorError.fail (TensorError.ShapeMismatch, "gglse: c must be 1-D")
      val nd = case I.shape d of [r] => r | _ => TensorError.fail (TensorError.ShapeMismatch, "gglse: d must be 1-D")
      val () =
        if nb <> n orelse nc <> m orelse nd <> p then
          TensorError.fail (TensorError.ShapeMismatch, "gglse: incompatible dimensions")
        else if p > n orelse n > m + p then
          TensorError.fail (TensorError.ShapeMismatch, "gglse: requires p <= n <= m + p")
        else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
      val (_, b64, bC128) = C.upcastFloatOrComplex b
      val (_, c64, cC128) = C.upcastFloatOrComplex c
      val (_, d64, dC128) = C.upcastFloatOrComplex d
      val k = n - p
    in
      if n = 0 then Tensor.zeros dt [0]
      else if isC then
        let
          val {r = rB, q, z, t = tA} = grq2D (bC128, aC128)
          val y2 =
            if p = 0 then Tensor.zeros TensorDtype.c128 [0]
            else
              let
                val r12 = I.slice (rB, [I.All, I.Range {start = SOME k, stop = SOME n, step = SOME 1}])
                val () = checkUpperDiagC128 ("gglse", r12, p)
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (r12, dC128) end
          val y1 =
            if k = 0 then Tensor.zeros TensorDtype.c128 [0]
            else
              let
                val cTilde = Blas.mv (Tensor.conj (I.permute (z, [1, 0])), cC128)
                val c1 = I.slice (cTilde, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
                val t11 = I.slice (tA, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1},
                                        I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
                val () = checkUpperDiagC128 ("gglse", t11, k)
                val rhs1 =
                  if p = 0 then c1
                  else
                    let
                      val t12 = I.slice (tA, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1},
                                              I.Range {start = SOME k, stop = SOME n, step = SOME 1}])
                    in Tensor.sub (c1, Blas.mv (t12, y2)) end
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (t11, rhs1) end
          val y = Tensor.concat {axis = 0} [y1, y2]
          val x = Blas.mv (Tensor.conj (I.permute (q, [1, 0])), y)
        in Tensor.cast dt x end
      else
        let
          val {r = rB, q, z, t = tA} = grq2D (b64, a64)
          val y2 =
            if p = 0 then Tensor.zeros TensorDtype.f64 [0]
            else
              let
                val r12 = I.slice (rB, [I.All, I.Range {start = SOME k, stop = SOME n, step = SOME 1}])
                val () = checkUpperDiagF64 ("gglse", r12, p)
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (r12, d64) end
          val y1 =
            if k = 0 then Tensor.zeros TensorDtype.f64 [0]
            else
              let
                val cTilde = Blas.mv (I.permute (z, [1, 0]), c64)
                val c1 = I.slice (cTilde, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
                val t11 = I.slice (tA, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1},
                                        I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
                val () = checkUpperDiagF64 ("gglse", t11, k)
                val rhs1 =
                  if p = 0 then c1
                  else
                    let
                      val t12 = I.slice (tA, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1},
                                              I.Range {start = SOME k, stop = SOME n, step = SOME 1}])
                    in Tensor.sub (c1, Blas.mv (t12, y2)) end
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (t11, rhs1) end
          val y = Tensor.concat {axis = 0} [y1, y2]
          val x = Blas.mv (I.permute (q, [1, 0]), y)
        in Tensor.cast dt x end
    end

  fun ggglm2D (a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t) : {x : 'a Tensor.t, y : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("ggglm", dt)
      val () = C.checkSameDtype ("ggglm", a, b)
      val () = C.checkSameDtype ("ggglm", a, d)
      val () = C.checkFinite ("ggglm", a)
      val () = C.checkFinite ("ggglm", b)
      val () = C.checkFinite ("ggglm", d)
      val (n, m) = case I.shape a of [r, col] => (r, col) | _ => TensorError.fail (TensorError.ShapeMismatch, "ggglm: a must be 2-D")
      val (nb, p) = case I.shape b of [r, col] => (r, col) | _ => TensorError.fail (TensorError.ShapeMismatch, "ggglm: b must be 2-D")
      val nd = case I.shape d of [r] => r | _ => TensorError.fail (TensorError.ShapeMismatch, "ggglm: d must be 1-D")
      val () =
        if nb <> n orelse nd <> n then
          TensorError.fail (TensorError.ShapeMismatch, "ggglm: incompatible dimensions")
        else if m > n orelse n > m + p then
          TensorError.fail (TensorError.ShapeMismatch, "ggglm: requires m <= n <= m + p")
        else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
      val (_, b64, bC128) = C.upcastFloatOrComplex b
      val (_, d64, dC128) = C.upcastFloatOrComplex d
      val s = n - m
    in
      if n = 0 then {x = Tensor.zeros dt [m], y = Tensor.zeros dt [p]}
      else if isC then
        let
          val {q, r = rA, z, t = tB} = gqr2D (aC128, bC128)
          val dTilde = Blas.mv (Tensor.conj (I.permute (q, [1, 0])), dC128)
          val d1 = I.slice (dTilde, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
          val d2 = I.slice (dTilde, [I.Range {start = SOME m, stop = SOME n, step = SOME 1}])
          val u2 =
            if s = 0 then Tensor.zeros TensorDtype.c128 [0]
            else
              let
                val t22 = I.slice (tB, [I.Range {start = SOME m, stop = SOME n, step = SOME 1},
                                        I.Range {start = SOME (p - s), stop = SOME p, step = SOME 1}])
                val () = checkUpperDiagC128 ("ggglm", t22, s)
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (t22, d2) end
          val x =
            if m = 0 then Tensor.zeros TensorDtype.c128 [0]
            else
              let
                val r11 = I.slice (rA, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1},
                                        I.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
                val () = checkUpperDiagC128 ("ggglm", r11, m)
                val rhs1 =
                  if s = 0 then d1
                  else
                    let
                      val t12 = I.slice (tB, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1},
                                              I.Range {start = SOME (p - s), stop = SOME p, step = SOME 1}])
                    in Tensor.sub (d1, Blas.mv (t12, u2)) end
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (r11, rhs1) end
          val u = Tensor.concat {axis = 0} [Tensor.zeros TensorDtype.c128 [p - s], u2]
          val y = Blas.mv (Tensor.conj (I.permute (z, [1, 0])), u)
        in {x = Tensor.cast dt x, y = Tensor.cast dt y} end
      else
        let
          val {q, r = rA, z, t = tB} = gqr2D (a64, b64)
          val dTilde = Blas.mv (I.permute (q, [1, 0]), d64)
          val d1 = I.slice (dTilde, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
          val d2 = I.slice (dTilde, [I.Range {start = SOME m, stop = SOME n, step = SOME 1}])
          val u2 =
            if s = 0 then Tensor.zeros TensorDtype.f64 [0]
            else
              let
                val t22 = I.slice (tB, [I.Range {start = SOME m, stop = SOME n, step = SOME 1},
                                        I.Range {start = SOME (p - s), stop = SOME p, step = SOME 1}])
                val () = checkUpperDiagF64 ("ggglm", t22, s)
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (t22, d2) end
          val x =
            if m = 0 then Tensor.zeros TensorDtype.f64 [0]
            else
              let
                val r11 = I.slice (rA, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1},
                                        I.Range {start = SOME 0, stop = SOME m, step = SOME 1}])
                val () = checkUpperDiagF64 ("ggglm", r11, m)
                val rhs1 =
                  if s = 0 then d1
                  else
                    let
                      val t12 = I.slice (tB, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1},
                                              I.Range {start = SOME (p - s), stop = SOME p, step = SOME 1}])
                    in Tensor.sub (d1, Blas.mv (t12, u2)) end
              in Blas.trsv {uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit} (r11, rhs1) end
          val u = Tensor.concat {axis = 0} [Tensor.zeros TensorDtype.f64 [p - s], u2]
          val y = Blas.mv (I.permute (z, [1, 0]), u)
        in {x = Tensor.cast dt x, y = Tensor.cast dt y} end
    end

  (* ---- Generalized SVD (`ggsvd3`, Paige-Saunders / Bai-Zha + Van Loan CSD) ---- *)

  fun ggsvd3_2DF64 (a : Tensor.f64, b : Tensor.f64)
    : {u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
       c : Tensor.f64, s : Tensor.f64, r : Tensor.f64, k : int, l : int} =
    let
      val () = C.checkFinite ("ggsvd3", a)
      val () = C.checkFinite ("ggsvd3", b)
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "ggsvd3: a must be 2-D")
      val (p, nb) = case I.shape b of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "ggsvd3: b must be 2-D")
      val () = if nb <> n then TensorError.fail (TensorError.ShapeMismatch, "ggsvd3: a and b must have same number of columns") else ()
    in
      if n = 0 orelse (m = 0 andalso p = 0) then
        {u = Tensor.identity TensorDtype.f64 m,
         v = Tensor.identity TensorDtype.f64 p,
         q = Tensor.identity TensorDtype.f64 n,
         c = Tensor.zeros TensorDtype.f64 [0],
         s = Tensor.zeros TensorDtype.f64 [0],
         r = Tensor.zeros TensorDtype.f64 [0, 0],
         k = 0, l = 0}
      else
        let
          (* Step 1: Stack M = [A; B] and extract orthonormal column basis W = [W1; W2] of rank r *)
          val stacked = Tensor.concat {axis = 0} [a, b]
          val {u = uM, s = sM, vh = vhM} = svd2DF64 (true, C.SvdReduced, C.SvdBidiagQr, stacked)
          val s0 = if I.dim (sM, 0) > 0 then Tensor.get (sM, [0]) else 0.0
          val tolM = Real.fromInt (Int.max (m + p, n)) * machEps * s0
          val rMax = I.dim (sM, 0)
          fun countRank i = if i >= rMax then rMax else if Tensor.get (sM, [i]) > tolM then countRank (i + 1) else i
          val r = if Real.== (s0, 0.0) then 0 else countRank 0
        in
          if r = 0 then
            {u = Tensor.identity TensorDtype.f64 m,
             v = Tensor.identity TensorDtype.f64 p,
             q = Tensor.identity TensorDtype.f64 n,
             c = Tensor.zeros TensorDtype.f64 [0],
             s = Tensor.zeros TensorDtype.f64 [0],
             r = Tensor.zeros TensorDtype.f64 [0, 0],
             k = 0, l = 0}
          else
            let
              val w1 = I.slice (uM, [I.Range {start = SOME 0, stop = SOME m, step = SOME 1},
                                     I.Range {start = SOME 0, stop = SOME r, step = SOME 1}])
              val w2 = I.slice (uM, [I.Range {start = SOME m, stop = SOME (m + p), step = SOME 1},
                                     I.Range {start = SOME 0, stop = SOME r, step = SOME 1}])
              val sR = I.slice (sM, [I.Range {start = SOME 0, stop = SOME r, step = SOME 1}])
              val vhR = I.slice (vhM, [I.Range {start = SOME 0, stop = SOME r, step = SOME 1}, I.All])

              (* Step 2: Cosine-Sine Decomposition (Stewart / Van Loan):
                 Compute full SVD of W2 = V0 * S_desc * Z0^T, then reverse column order so
                 s_0 <= s_1 <= ... <= s_{r-1} (ascending sines => descending cosines c_0 >= ... >= c_{r-1}). *)
              val {u = v0, s = sBDesc, vh = z0T} = svd2DF64 (true, C.SvdFull, C.SvdBidiagQr, w2)
              val nsB = I.dim (sBDesc, 0)
              (* Pad sB to length r (zeros at front when p < r), ascending order *)
              val z0 = I.permute (z0T, [1, 0]) (* r x r *)
              (* Reverse columns of z0 so small/zero singular values of W2 come FIRST *)
              val zAsc = Tensor.flip (z0, [1])
              (* Exact s_i values in ascending order *)
              val sAscArr = RealArray.tabulate (r, fn i =>
                let val src = r - 1 - i
                in if src < nsB then Real.min (1.0, Tensor.get (sBDesc, [src])) else 0.0 end)
              val tolS = Real.fromInt (Int.max (m + p, r)) * machEps
              (* Count k: number of indices with s_i <= tolS (c_i = 1, s_i = 0) *)
              fun countK i = if i >= r then r else if RealArray.sub (sAscArr, i) <= tolS then countK (i + 1) else i
              val k = countK 0
              val l = r - k
              (* Cut index qCut: indices 0..qCut-1 have s_i <= 1/sqrt(2) (so c_i >= 1/sqrt(2)) *)
              val invSqrt2 = 1.0 / Math.sqrt 2.0
              fun countQ i = if i >= r then r else if RealArray.sub (sAscArr, i) <= invSqrt2 then countQ (i + 1) else i
              val qCut = countQ 0

              val aTot = Blas.matmul (w1, zAsc) (* m x r *)
              (* Step 2b: Left block [0 .. qCut-1] has well-conditioned cosines >= 0.707:
                 QR factorization of aTot[:, 0..qCut-1] yields orthogonal U_left and diagonal R_left *)
              val (uLeft, cLeftArr, signLeft) =
                if qCut = 0 then
                  (Tensor.identity TensorDtype.f64 m, RealArray.array (0, 0.0), RealArray.array (0, 1.0))
                else
                  let
                    val aLeft = I.slice (aTot, [I.All, I.Range {start = SOME 0, stop = SOME qCut, step = SOME 1}])
                    val {q = uL, r = rL} = C.qr2DF64 (C.QrComplete, aLeft)
                    val sgn = RealArray.tabulate (qCut, fn i =>
                      if Tensor.get (rL, [i, i]) < 0.0 then ~1.0 else 1.0)
                    val uLPos = Tensor.tabulate TensorDtype.f64 ([m, m], fn [i, j] =>
                      if j < qCut then RealArray.sub (sgn, j) * Tensor.get (uL, [i, j])
                      else Tensor.get (uL, [i, j]) | _ => 0.0)
                    val cL = RealArray.tabulate (qCut, fn i =>
                      Real.min (1.0, Real.abs (Tensor.get (rL, [i, i]))))
                  in (uLPos, cL, sgn) end

              (* Step 2c: Right block [qCut .. r-1] may have tiny cosines c_i < 0.707:
                 Project into orthogonal complement U_left[:, qCut..m-1] and compute exact SVD! *)
              val nRight = r - qCut
              val mRem = m - qCut
              val (uFinal, zFinal, cRightArr) =
                if nRight = 0 then (uLeft, zAsc, RealArray.array (0, 0.0))
                else if mRem <= 0 then
                  (* m <= qCut: remaining cosines are identically 0 *)
                  (uLeft, zAsc, RealArray.array (nRight, 0.0))
                else
                  let
                    val uRem = I.slice (uLeft, [I.All, I.Range {start = SOME qCut, stop = SOME m, step = SOME 1}])
                    val aR = I.slice (aTot, [I.All, I.Range {start = SOME qCut, stop = SOME r, step = SOME 1}])
                    val aProj = Blas.matmul (I.permute (uRem, [1, 0]), aR) (* mRem x nRight *)
                    val {u = uSub, s = cSub, vh = zSubT} = svd2DF64 (true, C.SvdFull, C.SvdBidiagQr, aProj)
                    val zSub = I.permute (zSubT, [1, 0]) (* nRight x nRight *)
                    (* Update U[:, qCut..m-1] := uRem * uSub *)
                    val uRightNew = Blas.matmul (uRem, uSub)
                    val uComb =
                      if qCut = 0 then uRightNew
                      else Tensor.concat {axis = 1} [
                        I.slice (uLeft, [I.All, I.Range {start = SOME 0, stop = SOME qCut, step = SOME 1}]),
                        uRightNew]
                    (* Update Z[:, qCut..r-1] := Z[:, qCut..r-1] * zSub *)
                    val zRNew = Blas.matmul (I.slice (zAsc, [I.All, I.Range {start = SOME qCut, stop = SOME r, step = SOME 1}]), zSub)
                    val zComb =
                      if qCut = 0 then zRNew
                      else Tensor.concat {axis = 1} [
                        I.slice (zAsc, [I.All, I.Range {start = SOME 0, stop = SOME qCut, step = SOME 1}]),
                        zRNew]
                    val ncSub = I.dim (cSub, 0)
                    val cR = RealArray.tabulate (nRight, fn i =>
                      if i < ncSub then Real.min (1.0, Tensor.get (cSub, [i])) else 0.0)
                  in (uComb, zComb, cR) end

              (* Step 2d: Build V (p x p) whose columns 0..l-1 match W2 * Z_final[:, k..r-1] = V[:, 0..l-1] * diag(s_k..s_{r-1}) *)
              val bActive =
                if l = 0 then Tensor.zeros TensorDtype.f64 [p, 0]
                else Blas.matmul (w2, I.slice (zFinal, [I.All, I.Range {start = SOME k, stop = SOME r, step = SOME 1}]))
              val (vFinal, sFinalArr) =
                if l = 0 then
                  (Tensor.identity TensorDtype.f64 p, RealArray.array (r, 0.0))
                else
                  let
                    (* bActive has l orthogonal columns with norms s_k .. s_{r-1} > tolS *)
                    val {q = vQ, r = vR} = C.qr2DF64 (C.QrComplete, bActive)
                    val vSgn = RealArray.tabulate (l, fn i => if Tensor.get (vR, [i, i]) < 0.0 then ~1.0 else 1.0)
                    val vPos = Tensor.tabulate TensorDtype.f64 ([p, p], fn [i, j] =>
                      if j < l then RealArray.sub (vSgn, j) * Tensor.get (vQ, [i, j])
                      else Tensor.get (vQ, [i, j]) | _ => 0.0)
                    val sArr = RealArray.tabulate (r, fn i =>
                      if i < k then 0.0
                      else Real.min (1.0, Real.abs (Tensor.get (vR, [i - k, i - k]))))
                  in (vPos, sArr) end

              val cFinalArr = RealArray.tabulate (r, fn i =>
                if i < k then 1.0
                else if i < qCut then RealArray.sub (cLeftArr, i)
                else RealArray.sub (cRightArr, i - qCut))

              (* Step 3: Form H = Z_final^T * diag(sR) * vhR (r x n) and take complete RQ: H = [0, R] * Q^T *)
              val sDiagVh = Tensor.tabulate TensorDtype.f64 ([r, n], fn [i, j] =>
                Tensor.get (sR, [i]) * Tensor.get (vhR, [i, j]) | _ => 0.0)
              val hMat = Blas.matmul (I.permute (zFinal, [1, 0]), sDiagVh) (* r x n *)
              val {r = rWide, q = qT} = rqCompleteF64 hMat
              val rTri = I.slice (rWide, [I.All, I.Range {start = SOME (n - r), stop = SOME n, step = SOME 1}])
              val qFinal = I.permute (qT, [1, 0])
              val _ = signLeft
            in
              {u = uFinal,
               v = vFinal,
               q = qFinal,
               c = I.fromRealVector ([r], RealArray.vector cFinalArr),
               s = I.fromRealVector ([r], RealArray.vector sFinalArr),
               r = Tensor.contiguous rTri,
               k = k,
               l = l}
            end
        end
    end

  (* ---- Banded Symmetric/Hermitian Eigensolver (`sbev` via Schwarz Bulge-Chasing) ---- *)

  fun sbev2DF64 (ab : real Blas.sym_banded) : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val {uplo, n, k, data} = ab
      val () = C.checkFinite ("sbev", data)
      val () =
        if n < 0 orelse k < 0 then TensorError.fail (TensorError.InvalidShape, "sbev: negative dimension or bandwidth")
        else
          case I.shape data of
            [r, c] => if r <> k + 1 orelse c <> n then TensorError.fail (TensorError.ShapeMismatch, "sbev: shape mismatch") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "sbev: data must be 2-D")
    in
      if n = 0 then {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.f64 [0, 0]}
      else if n = 1 then
        let
          val d0 = case uplo of Blas.Upper => Tensor.get (data, [k, 0]) | Blas.Lower => Tensor.get (data, [0, 0])
        in {values = I.fromRealVector ([1], RealVector.fromList [d0]), vectors = Tensor.identity TensorDtype.f64 1} end
      else if k = 0 then
        let
          val d = RealArray.tabulate (n, fn i => Tensor.get (data, [0, i]))
          val z = mkEyeF64Arr n
          val () = sortEigAscending (n, d, z, true, false)
        in {values = I.fromRealVector ([n], RealArray.vector d), vectors = f64ArrToTensor (n, n, z)} end
      else
        let
          (* Normalize to Lower symmetric band storage w[r, j] = A[j + r, j], 0 <= r <= k *)
          val kd = Int.min (k, n - 1)
          val w = RealArray.array ((kd + 1) * n, 0.0)
          fun getW (r, j) = if r < 0 orelse r > kd orelse j < 0 orelse j >= n then 0.0 else RealArray.sub (w, r * n + j)
          fun setW (r, j, v) = if r >= 0 andalso r <= kd andalso j >= 0 andalso j < n then RealArray.update (w, r * n + j, v) else ()
          fun getSym (i, j) = if i >= j then getW (i - j, j) else getW (j - i, i)
          fun setSym (i, j, v) = if i >= j then setW (i - j, j, v) else setW (j - i, i, v)
          val () =
            let
              fun cpJ j = if j >= n then () else
                let
                  fun cpR r = if r > kd orelse j + r >= n then () else
                    let
                      val v = case uplo of
                                Blas.Lower => Tensor.get (data, [r, j])
                              | Blas.Upper => Tensor.get (data, [k - r, j + r])
                    in setW (r, j, v); cpR (r + 1) end
                in cpR 0; cpJ (j + 1) end
            in cpJ 0 end
          val z = mkEyeF64Arr n
          (* Apply Givens similarity transformation in plane (p, q) (q = p + 1) to symmetric banded A & accumulate Q *)
          fun rotPlane (p : int, cs : real, sn : real, bulge : real ref, bulgeRow : int ref, bulgeCol : int ref) : unit =
            let
              val q = p + 1
              (* Update 2x2 diagonal block (p, q) *)
              val app = getSym (p, p)
              val aqq = getSym (q, q)
              val apq = getSym (q, p)
              val c2 = cs * cs and s2 = sn * sn and cs2 = 2.0 * cs * sn
              val () = setSym (p, p, c2 * app + cs2 * apq + s2 * aqq)
              val () = setSym (q, q, s2 * app - cs2 * apq + c2 * aqq)
              val () = setSym (q, p, (c2 - s2) * apq + cs * sn * (aqq - app))
              (* Update columns j < p within band: rows p and q *)
              val jLo = Int.max (0, p - kd)
              fun updLeft j =
                if j >= p then ()
                else
                  let
                    val apj = getSym (p, j)
                    val aqj = if q - j <= kd then getSym (q, j) else if p = !bulgeRow - 1 andalso j = !bulgeCol then !bulge else 0.0
                    val np = cs * apj + sn * aqj
                    val nq = ~sn * apj + cs * aqj
                  in
                    setSym (p, j, np);
                    if q - j <= kd then setSym (q, j, nq) else ();
                    updLeft (j + 1)
                  end
              val () = updLeft jLo
              (* Update rows i > q within band: cols p and q (may create bulge at (p + kd + 1, p)!) *)
              val iHi = Int.min (n - 1, q + kd)
              val () = bulge := 0.0
              fun updBelow i =
                if i > iHi then ()
                else
                  let
                    val aip = if i - p <= kd then getSym (i, p) else 0.0
                    val aiq = getSym (i, q)
                    val np = cs * aip + sn * aiq
                    val nq = ~sn * aip + cs * aiq
                  in
                    if i - p <= kd then setSym (i, p, np)
                    else (bulge := np; bulgeRow := i; bulgeCol := p);
                    setSym (i, q, nq);
                    updBelow (i + 1)
                  end
              val () = updBelow (q + 1)
              (* Accumulate into Q: cols p and q *)
              fun updQ r =
                if r >= n then ()
                else
                  let
                    val zp = RealArray.sub (z, r * n + p)
                    val zq = RealArray.sub (z, r * n + q)
                  in
                    RealArray.update (z, r * n + p, cs * zp + sn * zq);
                    RealArray.update (z, r * n + q, ~sn * zp + cs * zq);
                    updQ (r + 1)
                  end
            in
              updQ 0
            end

          (* Schwarz bulge-chasing reduction to tridiagonal: eliminate entries A[i, j] with i - j > 1 *)
          val bulge = ref 0.0
          val bulgeRow = ref 0
          val bulgeCol = ref 0
          fun chase () =
            let
              val b = !bulge
              val br = !bulgeRow
              val bc = !bulgeCol
            in
              if Real.== (b, 0.0) orelse br >= n then ()
              else
                let
                  val f = getSym (br - 1, bc)
                  val (cs, sn, _) = givensReal (f, b)
                  val () = rotPlane (br - 1, cs, sn, bulge, bulgeRow, bulgeCol)
                in
                  chase ()
                end
            end

          fun reduceCol j =
            if j >= n - 2 then ()
            else
              let
                fun elimR r =
                  if r < 2 then ()
                  else
                    let
                      val i = j + r
                      val () =
                        if i < n then
                          let
                            val g = getSym (i, j)
                          in
                            if Real.abs g > 0.0 then
                              let
                                val f = getSym (i - 1, j)
                                val (cs, sn, _) = givensReal (f, g)
                                val () = bulge := 0.0
                                val () = rotPlane (i - 1, cs, sn, bulge, bulgeRow, bulgeCol)
                                val () = setSym (i, j, 0.0)
                              in chase () end
                            else ()
                          end
                        else ()
                    in elimR (r - 1) end
              in elimR kd; reduceCol (j + 1) end
          val () = if kd >= 2 then reduceCol 0 else ()

          val d = RealArray.tabulate (n, fn i => getW (0, i))
          val e = RealArray.tabulate (n, fn i => if i < n - 1 then getW (1, i) else 0.0)
          val () = tridiagQLF64 (true, n, d, e, z, false)
          val () = sortEigAscending (n, d, z, true, false)
        in
          {values = I.fromRealVector ([n], RealArray.vector d),
           vectors = f64ArrToTensor (n, n, z)}
        end
    end

  fun sbev2D (ab : 'a Blas.sym_banded) : {values : Tensor.f64, vectors : 'a Tensor.t} =
    let
      val {uplo, n, k, data} = ab
      val dt = I.dtype data
      val () = C.checkSupportedFloatOrComplex ("sbev", dt)
      val () = C.checkFinite ("sbev", data)
      val (isC, d64, _) = C.upcastFloatOrComplex data
    in
      if isC then
        let
          (* Unpack Hermitian banded to full Hermitian and solve via Householder + QL *)
          val fullH = C.symBandedToFull (C.PackHermitian, ab)
          val {values, vectors} = eigh2DC128 (true, C.blasToUplo uplo, Tensor.cast TensorDtype.c128 fullH)
        in {values = values, vectors = Tensor.cast dt vectors} end
      else
        let
          val {values, vectors} = sbev2DF64 {uplo = uplo, n = n, k = k, data = d64}
        in {values = values, vectors = Tensor.cast dt vectors} end
    end

  (* ---- Tridiagonal Symmetric Eigensolver (`stevr`: Sturm Bisection + Dhillon-Parlett Twisted MRRR + Inverse Iter) ---- *)

  fun sturmCount (n : int, d : RealVector.vector, e2 : RealVector.vector, x : real) : int =
    let
      val safeZero = FloatConst.safeMin * 1.0e~6
      fun lp (i, prevQ, cnt) =
        if i >= n then cnt
        else
          let
            val di = RealVector.sub (d, i)
            val qi =
              if i = 0 then di - x
              else
                let
                  val denom = if Real.== (prevQ, 0.0) then ~safeZero else prevQ
                in (di - x) - RealVector.sub (e2, i - 1) / denom end
            val cnt' = if qi < 0.0 then cnt + 1 else cnt
          in
            lp (i + 1, qi, cnt')
          end
    in
      lp (0, 1.0, 0)
    end

  fun gershgorinBounds (n : int, d : RealVector.vector, e : RealVector.vector) : real * real =
    let
      fun lp (i, lo, hi) =
        if i >= n then (lo, hi)
        else
          let
            val di = RealVector.sub (d, i)
            val rLeft = if i > 0 then Real.abs (RealVector.sub (e, i - 1)) else 0.0
            val rRight = if i < n - 1 then Real.abs (RealVector.sub (e, i)) else 0.0
            val rad = rLeft + rRight
          in lp (i + 1, Real.min (lo, di - rad), Real.max (hi, di + rad)) end
      val (lo, hi) = lp (0, Real.posInf, Real.negInf)
      val span = Real.max (1.0, hi - lo)
    in
      (lo - 1.0e~6 * span - 1.0, hi + 1.0e~6 * span + 1.0)
    end

  fun bisectEigenvalue (n : int, d : RealVector.vector, e2 : RealVector.vector,
                        gLo : real, gHi : real, idx : int, abstol : real) : real =
    let
      fun lp (lo, hi, iter) =
        let
          val mid = 0.5 * (lo + hi)
          val tol = Real.max (abstol, 2.0 * machEps * (Real.abs lo + Real.abs hi) + FloatConst.safeMin)
        in
          if iter >= 120 orelse hi - lo <= tol orelse Real.== (mid, lo) orelse Real.== (mid, hi) then mid
          else
            let val cnt = sturmCount (n, d, e2, mid)
            in if cnt <= idx then lp (mid, hi, iter + 1) else lp (lo, mid, iter + 1) end
        end
    in
      lp (gLo, gHi, 0)
    end

  (* Dhillon-Parlett twisted factorization (N_r) + pivoted tridiagonal inverse-iteration polish on block [b0..b1] *)
  fun mrrrBlockEigvec (b0 : int, b1 : int, d : RealVector.vector, e : RealVector.vector,
                       lam : real, normT : real) : RealArray.array =
    let
      val m = b1 - b0 + 1
      val z = RealArray.array (m, 0.0)
    in
      if m = 1 then (RealArray.update (z, 0, 1.0); z)
      else
        let
          val pivMin = Real.max (FloatConst.safeMin, machEps * normT * 1.0e~2)
          (* Forward LDL^T of T - lam I *)
          val dPlus = RealArray.array (m, 0.0)
          val lPlus = RealArray.array (m - 1, 0.0)
          val () =
            let
              fun fwd i = if i >= m then () else
                let
                  val di = RealVector.sub (d, b0 + i) - lam
                  val dp =
                    if i = 0 then di
                    else
                      let
                        val prev = RealArray.sub (dPlus, i - 1)
                        val safeP = if Real.abs prev < FloatConst.safeMin then (if prev >= 0.0 then FloatConst.safeMin else ~FloatConst.safeMin) else prev
                        val ei = RealVector.sub (e, b0 + i - 1)
                        val li = ei / safeP
                        val () = RealArray.update (lPlus, i - 1, li)
                      in di - ei * li end
                in RealArray.update (dPlus, i, dp); fwd (i + 1) end
            in fwd 0 end
          (* Backward UDU^T of T - lam I *)
          val dMinus = RealArray.array (m, 0.0)
          val uMinus = RealArray.array (m - 1, 0.0)
          val () =
            let
              fun bwd i = if i < 0 then () else
                let
                  val di = RealVector.sub (d, b0 + i) - lam
                  val dm =
                    if i = m - 1 then di
                    else
                      let
                        val nxt = RealArray.sub (dMinus, i + 1)
                        val safeN = if Real.abs nxt < FloatConst.safeMin then (if nxt >= 0.0 then FloatConst.safeMin else ~FloatConst.safeMin) else nxt
                        val ei = RealVector.sub (e, b0 + i)
                        val ui = ei / safeN
                        val () = RealArray.update (uMinus, i, ui)
                      in di - ei * ui end
                in RealArray.update (dMinus, i, dm); bwd (i - 1) end
            in bwd (m - 1) end
          (* Pick optimal twist index r = argmin_k |gamma_k| *)
          fun gammaAt k =
            let
              val dk = RealVector.sub (d, b0 + k) - lam
              val tL = if k > 0 then RealVector.sub (e, b0 + k - 1) * RealArray.sub (lPlus, k - 1) else 0.0
              val tR = if k < m - 1 then RealVector.sub (e, b0 + k) * RealArray.sub (uMinus, k) else 0.0
            in Real.abs (dk - tL - tR) end
          fun findTwist (k, bestK, bestG) =
            if k >= m then bestK
            else let val g = gammaAt k in if g < bestG then findTwist (k + 1, k, g) else findTwist (k + 1, bestK, bestG) end
          val rTwist = findTwist (1, 0, gammaAt 0)
          (* Solve N_r z = 0 with z[rTwist] = 1 *)
          val () = RealArray.update (z, rTwist, 1.0)
          val () =
            let
              fun up i = if i < 0 then () else
                (RealArray.update (z, i, ~(RealArray.sub (lPlus, i)) * RealArray.sub (z, i + 1)); up (i - 1))
              fun dn i = if i >= m then () else
                (RealArray.update (z, i, ~(RealArray.sub (uMinus, i - 1)) * RealArray.sub (z, i - 1)); dn (i + 1))
            in up (rTwist - 1); dn (rTwist + 1) end
          fun normalize arr =
            let
              val nm = scaledF64Norm (m, fn i => RealArray.sub (arr, i))
            in
              if nm > 0.0 andalso Real.isFinite nm then
                let fun sc i = if i >= m then () else (RealArray.update (arr, i, RealArray.sub (arr, i) / nm); sc (i + 1))
                in sc 0 end
              else RealArray.update (arr, rTwist, 1.0)
            end
          val () = normalize z

          (* Pivoted tridiagonal solve (T - lam I) y = rhs with tiny-pivot guard for 1 step of inverse-iteration polish *)
          fun invIterStep () =
            let
              val dl = RealArray.tabulate (m - 1, fn i => RealVector.sub (e, b0 + i))
              val dm = RealArray.tabulate (m, fn i => RealVector.sub (d, b0 + i) - lam)
              val du = RealArray.tabulate (m - 1, fn i => RealVector.sub (e, b0 + i))
              val du2 = RealArray.array (m, 0.0)
              val rhs = RealArray.tabulate (m, fn i => RealArray.sub (z, i))
              fun fwd i = if i >= m - 1 then () else
                let
                  val di = RealArray.sub (dm, i)
                  val li = RealArray.sub (dl, i)
                in
                  if Real.abs di >= Real.abs li then
                    let
                      val safeD = if Real.abs di < pivMin then (if di >= 0.0 then pivMin else ~pivMin) else di
                      val f = li / safeD
                    in
                      RealArray.update (dm, i, safeD);
                      RealArray.update (dm, i + 1, RealArray.sub (dm, i + 1) - f * RealArray.sub (du, i));
                      RealArray.update (rhs, i + 1, RealArray.sub (rhs, i + 1) - f * RealArray.sub (rhs, i));
                      fwd (i + 1)
                    end
                  else
                    let
                      val f = di / li
                      val tmpU = RealArray.sub (du, i)
                      val r0 = RealArray.sub (rhs, i)
                      val r1 = RealArray.sub (rhs, i + 1)
                    in
                      RealArray.update (dm, i, li);
                      RealArray.update (du, i, RealArray.sub (dm, i + 1));
                      RealArray.update (dm, i + 1, tmpU - f * RealArray.sub (du, i));
                      if i + 1 < m - 1 then
                        (RealArray.update (du2, i, RealArray.sub (du, i + 1));
                         RealArray.update (du, i + 1, ~f * RealArray.sub (du, i + 1)))
                      else ();
                      RealArray.update (rhs, i, r1);
                      RealArray.update (rhs, i + 1, r0 - f * r1);
                      fwd (i + 1)
                    end
                end
              val () = fwd 0
              val dmLast = RealArray.sub (dm, m - 1)
              val safeLast = if Real.abs dmLast < pivMin then (if dmLast >= 0.0 then pivMin else ~pivMin) else dmLast
              val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) / safeLast)
              fun bwd i = if i < 0 then () else
                let
                  val s1 = RealArray.sub (du, i) * RealArray.sub (rhs, i + 1)
                  val s2 = if i + 2 < m then RealArray.sub (du2, i) * RealArray.sub (rhs, i + 2) else 0.0
                  val di = RealArray.sub (dm, i)
                  val safeD = if Real.abs di < pivMin then (if di >= 0.0 then pivMin else ~pivMin) else di
                in
                  RealArray.update (rhs, i, (RealArray.sub (rhs, i) - s1 - s2) / safeD);
                  bwd (i - 1)
                end
              val () = bwd (m - 2)
              fun cp i = if i >= m then () else (RealArray.update (z, i, RealArray.sub (rhs, i)); cp (i + 1))
            in cp 0; normalize z end
          val () = invIterStep ()
        in
          z
        end
    end

  fun stevr2DF64 (range : eig_range, abstolOpt : real option, diag : Tensor.f64, offDiag : Tensor.f64)
    : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val () = C.checkFinite ("stevr", diag)
      val () = C.checkFinite ("stevr", offDiag)
      val n = case I.shape diag of [r] => r | _ => TensorError.fail (TensorError.ShapeMismatch, "stevr: diag must be 1-D")
      val ne = case I.shape offDiag of [r] => r | _ => TensorError.fail (TensorError.ShapeMismatch, "stevr: offDiag must be 1-D")
      val () =
        if n > 0 andalso ne <> n - 1 then
          TensorError.fail (TensorError.ShapeMismatch, "stevr: offDiag must have length n - 1")
        else if n = 0 andalso ne <> 0 then
          TensorError.fail (TensorError.ShapeMismatch, "stevr: offDiag must be empty when diag is empty")
        else ()
    in
      if n = 0 then {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        case range of
          EigAll =>
            let
              val dArr = RealArray.tabulate (n, fn i => Tensor.get (diag, [i]))
              val eArr = RealArray.tabulate (n, fn i => if i < n - 1 then Tensor.get (offDiag, [i]) else 0.0)
              val zArr = mkEyeF64Arr n
              val () = tridiagQLF64 (true, n, dArr, eArr, zArr, false)
              val () = sortEigAscending (n, dArr, zArr, true, false)
            in
              {values = I.fromRealVector ([n], RealArray.vector dArr),
               vectors = f64ArrToTensor (n, n, zArr)}
            end
        | _ =>
            let
              val dVec = I.toRealVector diag
              val eVec = I.toRealVector offDiag
              val e2Vec = RealVector.tabulate (Int.max (0, n - 1), fn i =>
                let val v = RealVector.sub (eVec, i) in v * v end)
              val (gLo, gHi) = gershgorinBounds (n, dVec, eVec)
              val normT = Real.max (Real.abs gLo, Real.abs gHi)
              val abstol = case abstolOpt of SOME t => Real.max (0.0, t) | NONE => 2.0 * FloatConst.safeMin
              val (il, iu) =
                case range of
                  EigIndex {il = a, iu = b} =>
                    if a < 0 orelse b >= n orelse a > b then
                      TensorError.fail (TensorError.OutOfBounds, "stevr: invalid index range [il, iu]")
                    else (a, b)
                | EigValue {vl, vu} =>
                    if not (Real.isFinite vl) orelse not (Real.isFinite vu) orelse vl >= vu then
                      TensorError.fail (TensorError.InvalidShape, "stevr: invalid value range (vl, vu]")
                    else
                      let
                        val cLo = sturmCount (n, dVec, e2Vec, vl)
                        val cHi = sturmCount (n, dVec, e2Vec, vu)
                      in (cLo, cHi - 1) end
                | EigAll => (0, n - 1)
              val mCount = Int.max (0, iu - il + 1)
            in
              if mCount = 0 then
                {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.f64 [n, 0]}
              else
                let
                  (* Split tridiagonal matrix into unreduced blocks *)
                  fun findBlocks (start, acc) =
                    if start >= n then List.rev acc
                    else
                      let
                        fun scan i =
                          if i >= n - 1 then n - 1
                          else
                            let
                              val tst = Real.abs (RealVector.sub (dVec, i)) + Real.abs (RealVector.sub (dVec, i + 1))
                            in
                              if Real.abs (RealVector.sub (eVec, i)) <= machEps * tst then i
                              else scan (i + 1)
                            end
                        val endIdx = scan start
                      in findBlocks (endIdx + 1, (start, endIdx) :: acc) end
                  val blocks = findBlocks (0, [])
                  (* Compute eigenvalues per block via bisection + block eigenvectors via MRRR *)
                  val allPairs : (real * int * int * RealArray.array) list =
                    List.concat (List.map (fn (b0, b1) =>
                      let
                        val bm = b1 - b0 + 1
                        val bd = RealVector.tabulate (bm, fn i => RealVector.sub (dVec, b0 + i))
                        val be = RealVector.tabulate (Int.max (0, bm - 1), fn i => RealVector.sub (eVec, b0 + i))
                        val be2 = RealVector.tabulate (Int.max (0, bm - 1), fn i => let val v = RealVector.sub (be, i) in v * v end)
                        val (bLo, bHi) = gershgorinBounds (bm, bd, be)
                        (* Determine which local indices of this block fall in the requested global range *)
                        val (locLo, locHi) =
                          case range of
                            EigValue {vl, vu} => (sturmCount (bm, bd, be2, vl), sturmCount (bm, bd, be2, vu) - 1)
                          | _ => (0, bm - 1)
                        val locCnt = Int.max (0, locHi - locLo + 1)
                        val vals = List.tabulate (locCnt, fn t =>
                          bisectEigenvalue (bm, bd, be2, bLo, bHi, locLo + t, abstol))
                        (* Compute MRRR vectors and reorthogonalize against clustered block neighbors *)
                        val prevVecs = Array.array (locCnt, RealArray.array (0, 0.0))
                        val prevVals = RealArray.array (locCnt, 0.0)
                        val clusterTol = 1.0e~3 * Real.max (1.0, normT)
                        fun buildVec (t, lam) =
                          let
                            val v = mrrrBlockEigvec (b0, b1, dVec, eVec, lam, normT)
                            (* Reorthogonalize against prior eigenvectors in same block within clusterTol *)
                            fun reorth pass =
                              if pass >= 2 then ()
                              else
                                let
                                  fun lp k = if k >= t then () else
                                    if Real.abs (lam - RealArray.sub (prevVals, k)) <= clusterTol then
                                      let
                                        val pk = Array.sub (prevVecs, k)
                                        fun dot (i, acc) = if i >= bm then acc else dot (i + 1, acc + RealArray.sub (pk, i) * RealArray.sub (v, i))
                                        val c = dot (0, 0.0)
                                        fun sub i = if i >= bm then () else (RealArray.update (v, i, RealArray.sub (v, i) - c * RealArray.sub (pk, i)); sub (i + 1))
                                      in sub 0; lp (k + 1) end
                                    else lp (k + 1)
                                in lp 0; reorth (pass + 1) end
                            val () = reorth 0
                            val nm = scaledF64Norm (bm, fn i => RealArray.sub (v, i))
                            val () = if nm > 0.0 then
                                       let fun sc i = if i >= bm then () else (RealArray.update (v, i, RealArray.sub (v, i) / nm); sc (i + 1)) in sc 0 end
                                     else ()
                            val () = Array.update (prevVecs, t, v)
                            val () = RealArray.update (prevVals, t, lam)
                          in (lam, b0, b1, v) end
                        fun mapIdx (_, []) = []
                          | mapIdx (t, x :: xs) = buildVec (t, x) :: mapIdx (t + 1, xs)
                      in mapIdx (0, vals) end) blocks)

                  (* Sort merged pairs ascending by eigenvalue *)
                  val pairArr = Array.fromList allPairs
                  val total = Array.length pairArr
                  val () =
                    let
                      fun ins i = if i >= total then () else
                        let
                          val key = Array.sub (pairArr, i)
                          fun sh j =
                            if j >= 0 andalso #1 (Array.sub (pairArr, j)) > #1 key then
                              (Array.update (pairArr, j + 1, Array.sub (pairArr, j)); sh (j - 1))
                            else Array.update (pairArr, j + 1, key)
                        in sh (i - 1); ins (i + 1) end
                    in ins 1 end
                  val (takeLo, takeCnt) =
                    case range of
                      EigIndex _ => (il, mCount)
                    | EigValue _ => (0, total)
                    | EigAll => (0, total)
                  val valVec = RealVector.tabulate (takeCnt, fn t => #1 (Array.sub (pairArr, takeLo + t)))
                  val vecArr = RealArray.array (n * takeCnt, 0.0)
                  val () =
                    let
                      fun fillCol t = if t >= takeCnt then () else
                        let
                          val (_, b0, b1, bv) = Array.sub (pairArr, takeLo + t)
                          fun cp i = if i > b1 then () else
                            (RealArray.update (vecArr, i * takeCnt + t, RealArray.sub (bv, i - b0)); cp (i + 1))
                        in cp b0; fillCol (t + 1) end
                    in fillCol 0 end
                in
                  {values = I.fromRealVector ([takeCnt], valVec),
                   vectors = f64ArrToTensor (n, takeCnt, vecArr)}
                end
            end
    end

  (* ---- Subset Symmetric/Hermitian Eigensolver (`syevr` / `syevx`) ---- *)

  fun syevr2DF64 (up : C.uplo, range : eig_range, abstolOpt : real option, a : Tensor.f64)
    : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "syevr: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "syevr: matrix must be square") else ()
    in
      case range of
        EigAll => eigh2DF64 (true, up, a)
      | _ =>
          if n = 0 then {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros TensorDtype.f64 [0, 0]}
          else
            let
              (* Symmetrize according to uplo and Householder-tridiagonalize A = Q T Q^T *)
              val z = f64ToArr a
              val () =
                let
                  fun symI i = if i >= n then () else
                    let fun symJ j = if j >= i then () else
                          (case up of
                             C.Lower => RealArray.update (z, j * n + i, RealArray.sub (z, i * n + j))
                           | C.Upper => RealArray.update (z, i * n + j, RealArray.sub (z, j * n + i));
                           symJ (j + 1))
                    in symJ 0; symI (i + 1) end
                in symI 0 end
              val scale = scaleDownF64Arr (n * n, z)
            in
              if Real.== (scale, 0.0) then
                let
                  val dZero = Tensor.zeros TensorDtype.f64 [n]
                  val eZero = Tensor.zeros TensorDtype.f64 [Int.max (0, n - 1)]
                in stevr2DF64 (range, abstolOpt, dZero, eZero) end
              else
                let
                  (* Standard Householder tridiagonalization (Tred2) *)
                  val d = RealArray.array (n, 0.0)
                  val e = RealArray.array (n, 0.0)
                  fun tred i =
                    if i < 1 then ()
                    else
                      let
                        val l = i - 1
                        fun sumAbs (k, s) = if k > l then s else sumAbs (k + 1, s + Real.abs (RealArray.sub (z, i * n + k)))
                        val sc = sumAbs (0, 0.0)
                      in
                        if Real.== (sc, 0.0) then
                          (RealArray.update (e, i, RealArray.sub (z, i * n + l));
                           RealArray.update (d, i, 0.0);
                           tred (i - 1))
                        else
                          let
                            fun divSc (k, hAcc) = if k > l then hAcc else
                              let val v = RealArray.sub (z, i * n + k) / sc
                              in RealArray.update (z, i * n + k, v); divSc (k + 1, hAcc + v * v) end
                            val h0 = divSc (0, 0.0)
                            val f = RealArray.sub (z, i * n + l)
                            val g = if f >= 0.0 then ~(Math.sqrt h0) else Math.sqrt h0
                            val () = RealArray.update (e, i, sc * g)
                            val h = h0 - f * g
                            val () = RealArray.update (z, i * n + l, f - g)
                            fun computeP (j, fAcc) =
                              if j > l then fAcc
                              else
                                let
                                  val () = RealArray.update (z, j * n + i, RealArray.sub (z, i * n + j) / h)
                                  fun sum1 (k, s) = if k > j then s else sum1 (k + 1, s + RealArray.sub (z, j * n + k) * RealArray.sub (z, i * n + k))
                                  fun sum2 (k, s) = if k > l then s else sum2 (k + 1, s + RealArray.sub (z, k * n + j) * RealArray.sub (z, i * n + k))
                                  val gj = (sum1 (0, 0.0) + sum2 (j + 1, 0.0)) / h
                                  val () = RealArray.update (e, j, gj)
                                in computeP (j + 1, fAcc + gj * RealArray.sub (z, i * n + j)) end
                            val fVal = computeP (0, 0.0)
                            val hh = fVal / (h + h)
                            fun updA j = if j > l then () else
                              let
                                val fj = RealArray.sub (z, i * n + j)
                                val gj = RealArray.sub (e, j) - hh * fj
                                val () = RealArray.update (e, j, gj)
                                fun updK k = if k > j then () else
                                  (RealArray.update (z, j * n + k,
                                     RealArray.sub (z, j * n + k) - fj * RealArray.sub (e, k) - gj * RealArray.sub (z, i * n + k));
                                   updK (k + 1))
                              in updK 0; updA (j + 1) end
                            val () = updA 0
                            val () = RealArray.update (d, i, h)
                          in tred (i - 1) end
                      end
                  val () = tred (n - 1)
                  val () = RealArray.update (d, 0, 0.0)
                  val () = RealArray.update (e, 0, 0.0)
                  (* Accumulate Q *)
                  fun accum i =
                    if i >= n then ()
                    else
                      let
                        val l = i - 1
                        val () =
                          if not (Real.== (RealArray.sub (d, i), 0.0)) then
                            let
                              fun loopJ j = if j > l then () else
                                let
                                  fun dot (k, s) = if k > l then s else dot (k + 1, s + RealArray.sub (z, i * n + k) * RealArray.sub (z, k * n + j))
                                  val g = dot (0, 0.0)
                                  fun sub k = if k > l then () else
                                    (RealArray.update (z, k * n + j, RealArray.sub (z, k * n + j) - g * RealArray.sub (z, k * n + i));
                                     sub (k + 1))
                                in sub 0; loopJ (j + 1) end
                            in loopJ 0 end
                          else ()
                        val () = RealArray.update (d, i, RealArray.sub (z, i * n + i))
                        val () = RealArray.update (z, i * n + i, 1.0)
                        fun clr j = if j > l then () else (RealArray.update (z, i * n + j, 0.0); RealArray.update (z, j * n + i, 0.0); clr (j + 1))
                      in clr 0; accum (i + 1) end
                  val () = accum 0
                  (* Scale d and e back to original scale so EigValue {vl, vu} matches unscaled eigenvalues! *)
                  val dTen = I.fromRealVector ([n], RealVector.tabulate (n, fn i => scale * RealArray.sub (d, i)))
                  val eTen = I.fromRealVector ([Int.max (0, n - 1)], RealVector.tabulate (Int.max (0, n - 1), fn i => scale * RealArray.sub (e, i + 1)))
                  val {values, vectors = zTri} = stevr2DF64 (range, abstolOpt, dTen, eTen)
                  val qTen = f64ArrToTensor (n, n, z)
                  val vecs = if I.dim (zTri, 1) = 0 then Tensor.zeros TensorDtype.f64 [n, 0] else Blas.matmul (qTen, zTri)
                in
                  {values = values, vectors = vecs}
                end
            end
    end

  fun syevr2D (up : C.uplo, range : eig_range, abstolOpt : real option, a : 'a Tensor.t)
    : {values : Tensor.f64, vectors : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("syevr", dt)
      val () = C.checkFinite ("syevr", a)
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "syevr: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "syevr: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a
    in
      if not isC then
        let val {values, vectors} = syevr2DF64 (up, range, abstolOpt, a64)
        in {values = values, vectors = Tensor.cast dt vectors} end
      else
        case range of
          EigAll =>
            let val {values, vectors} = eigh2DC128 (true, up, aC128)
            in {values = values, vectors = Tensor.cast dt vectors} end
        | _ =>
            let
              (* Compute full Hermitian eigh and select exact requested subset *)
              val {values, vectors} = eigh2DC128 (true, up, aC128)
              val (il, iu) =
                case range of
                  EigIndex {il = lo, iu = hi} =>
                    if lo < 0 orelse hi >= n orelse lo > hi then
                      TensorError.fail (TensorError.OutOfBounds, "syevr: invalid index range")
                    else (lo, hi)
                | EigValue {vl, vu} =>
                    if not (Real.isFinite vl) orelse not (Real.isFinite vu) orelse vl >= vu then
                      TensorError.fail (TensorError.InvalidShape, "syevr: invalid value range")
                    else
                      let
                        fun findLo i = if i >= n then n else if Tensor.get (values, [i]) > vl then i else findLo (i + 1)
                        fun findHi i = if i < 0 then ~1 else if Tensor.get (values, [i]) <= vu then i else findHi (i - 1)
                      in (findLo 0, findHi (n - 1)) end
                | EigAll => (0, n - 1)
            in
              if iu < il then
                {values = Tensor.zeros TensorDtype.f64 [0], vectors = Tensor.zeros dt [n, 0]}
              else
                {values = I.slice (values, [I.Range {start = SOME il, stop = SOME (iu + 1), step = SOME 1}]),
                 vectors = Tensor.cast dt (I.slice (vectors, [I.All, I.Range {start = SOME il, stop = SOME (iu + 1), step = SOME 1}]))}
            end
    end
end
