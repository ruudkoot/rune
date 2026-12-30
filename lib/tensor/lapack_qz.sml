(* Internal pure-SML LAPACK Part 3a kernels: Osborne/Parlett-Reinsch balancing,
   Householder Hessenberg reduction, Francis double-shift real Schur (gees),
   single-shift complex Schur (gees), Schur eigenvector back-substitution (trevc),
   general non-symmetric EVD (geev), Moler-Stewart QZ Hessenberg-Triangular
   reduction + implicit QZ iteration (gges), and generalized EVD (ggev). *)
structure LapackQz =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal
  structure C = LapackCore
  structure S = LapackSpectral

  val machEps : real = C.machEps

  fun cSqrt ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    if Real.== (im, 0.0) then
      if re >= 0.0 then {re = Math.sqrt re, im = 0.0}
      else {re = 0.0, im = Math.sqrt (~re)}
    else
      let
        val r = C.cHypot (re, im)
      in
        if re >= 0.0 then
          let val u = Math.sqrt (0.5 * (r + re))
          in {re = u, im = 0.5 * im / u} end
        else
          let val v = Math.sqrt (0.5 * (r - re))
              val vSigned = if im >= 0.0 then v else ~v
          in {re = 0.5 * im / vSigned, im = vSigned} end
      end

  fun cScale (s : real, {re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    {re = s * re, im = s * im}

  fun cGivens (f : TensorDtype.complex128, g : TensorDtype.complex128)
    : real * TensorDtype.complex128 * TensorDtype.complex128 =
    (* Returns (cs real >= 0, sn complex, r complex) with:
         cs * f + sn * g = r
         -(conj sn) * f + cs * g = 0
       and [[cs, sn], [-(conj sn), cs]] unitary *)
    let
      val af = C.cAbs f
      val ag = C.cAbs g
    in
      if Real.== (ag, 0.0) then (1.0, C.cZero (), f)
      else if Real.== (af, 0.0) then
        let
          val ph = {re = #re g / ag, im = ~(#im g) / ag}
        in
          (0.0, ph, {re = ag, im = 0.0})
        end
      else
        let
          val rAbs = C.cHypot (af, ag)
          val cs = af / rAbs
          val ff = {re = #re f / af, im = #im f / af}
          (* sn = cs * (f / |f|) * conj(g) / |f|? Check:
             Want -(conj sn) * f + cs * g = 0 => conj sn = cs * g / f => sn = cs * conj(g) / conj(f) = ff * conj(g) / rAbs!
             Check: cs * f + sn * g = (af/rAbs)*f + (f/|f| * conj(g)/rAbs)*g = (|f|^2 + |g|^2) / (|f| rAbs) * f = (rAbs / |f|) * f = rAbs * ff! *)
          val sn = C.cMul (ff, {re = #re g / rAbs, im = ~(#im g) / rAbs})
          val r = {re = rAbs * #re ff, im = rAbs * #im ff}
        in
          (cs, sn, r)
        end
    end

  (* ---- Balancing (gebal / gebak) ---- *)

  fun gebalF64 (n : int, h : RealArray.array) : RealArray.array =
    let
      val scale = RealArray.array (n, 1.0)
      val radix = 2.0
      val sqrdx = radix * radix
      val maxPasses = 50
      fun pass (iter : int) =
        if iter >= maxPasses then ()
        else
          let
            val converged = ref true
            fun loop i =
              if i >= n then ()
              else
                let
                  fun norms (j, c, r) =
                    if j >= n then (c, r)
                    else if j = i then norms (j + 1, c, r)
                    else norms (j + 1, c + Real.abs (RealArray.sub (h, j * n + i)),
                                      r + Real.abs (RealArray.sub (h, i * n + j)))
                  val (c0, r0) = norms (0, 0.0, 0.0)
                in
                  if not (Real.isFinite c0 andalso Real.isFinite r0)
                     orelse c0 <= 0.0 orelse r0 <= 0.0 then loop (i + 1)
                  else
                    let
                      val g = r0 / radix
                      fun stepUp (c, f) =
                        let
                          val cNext = c * sqrdx
                          val fNext = f * radix
                        in
                          if c < g andalso Real.isFinite cNext andalso Real.isFinite fNext then
                            stepUp (cNext, fNext)
                          else (c, f)
                        end
                      val (c1, f1) = stepUp (c0, 1.0)
                      val g2 = r0 * radix
                      fun stepDown (c, f) =
                        let
                          val cNext = c / sqrdx
                          val fNext = f / radix
                        in
                          if c >= g2 andalso cNext > 0.0 andalso fNext > 0.0 then
                            stepDown (cNext, fNext)
                          else (c, f)
                        end
                      val (c2, f2) = stepDown (c1, f1)
                      val invF = 1.0 / f2
                      val scNew = RealArray.sub (scale, i) * f2
                    in
                      if Real.isFinite c2 andalso Real.isFinite f2 andalso Real.isFinite invF
                         andalso Real.isFinite scNew andalso f2 > 0.0
                         andalso (c2 + r0) / f2 < 0.95 * (c0 + r0) then
                        let
                          val () = converged := false
                          fun scRow j = if j >= n then () else (RealArray.update (h, i * n + j, RealArray.sub (h, i * n + j) * invF); scRow (j + 1))
                          fun scCol j = if j >= n then () else (RealArray.update (h, j * n + i, RealArray.sub (h, j * n + i) * f2); scCol (j + 1))
                        in
                          RealArray.update (scale, i, scNew);
                          scRow 0; scCol 0;
                          loop (i + 1)
                        end
                      else loop (i + 1)
                    end
                end
            val () = loop 0
          in
            if !converged then () else pass (iter + 1)
          end
    in
      pass 0;
      scale
    end

  fun gebalC128 (n : int, h : RealArray.array) : RealArray.array =
    let
      val scale = RealArray.array (n, 1.0)
      val radix = 2.0
      val sqrdx = radix * radix
      val maxPasses = 50
      fun getZ (r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (h, p), im = RealArray.sub (h, p + 1)} end
      fun setZ (r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (h, p, re); RealArray.update (h, p + 1, im) end
      fun pass (iter : int) =
        if iter >= maxPasses then ()
        else
          let
            val converged = ref true
            fun loop i =
              if i >= n then ()
              else
                let
                  fun norms (j, c, r) =
                    if j >= n then (c, r)
                    else if j = i then norms (j + 1, c, r)
                    else norms (j + 1, c + C.cAbs (getZ (j, i)), r + C.cAbs (getZ (i, j)))
                  val (c0, r0) = norms (0, 0.0, 0.0)
                in
                  if not (Real.isFinite c0 andalso Real.isFinite r0)
                     orelse c0 <= 0.0 orelse r0 <= 0.0 then loop (i + 1)
                  else
                    let
                      val g = r0 / radix
                      fun stepUp (c, f) =
                        let
                          val cNext = c * sqrdx
                          val fNext = f * radix
                        in
                          if c < g andalso Real.isFinite cNext andalso Real.isFinite fNext then
                            stepUp (cNext, fNext)
                          else (c, f)
                        end
                      val (c1, f1) = stepUp (c0, 1.0)
                      val g2 = r0 * radix
                      fun stepDown (c, f) =
                        let
                          val cNext = c / sqrdx
                          val fNext = f / radix
                        in
                          if c >= g2 andalso cNext > 0.0 andalso fNext > 0.0 then
                            stepDown (cNext, fNext)
                          else (c, f)
                        end
                      val (c2, f2) = stepDown (c1, f1)
                      val invF = 1.0 / f2
                      val scNew = RealArray.sub (scale, i) * f2
                    in
                      if Real.isFinite c2 andalso Real.isFinite f2 andalso Real.isFinite invF
                         andalso Real.isFinite scNew andalso f2 > 0.0
                         andalso (c2 + r0) / f2 < 0.95 * (c0 + r0) then
                        let
                          val () = converged := false
                          fun scRow j = if j >= n then () else (setZ (i, j, cScale (invF, getZ (i, j))); scRow (j + 1))
                          fun scCol j = if j >= n then () else (setZ (j, i, cScale (f2, getZ (j, i))); scCol (j + 1))
                        in
                          RealArray.update (scale, i, scNew);
                          scRow 0; scCol 0;
                          loop (i + 1)
                        end
                      else loop (i + 1)
                    end
                end
            val () = loop 0
          in
            if !converged then () else pass (iter + 1)
          end
    in
      pass 0;
      scale
    end

  (* ---- Householder Upper Hessenberg Reduction (gehrd) ---- *)

  fun hessenbergF64 (wantZ : bool, n : int, h : RealArray.array) : RealArray.array =
    let
      val z = if wantZ then S.mkEyeF64Arr n else RealArray.array (0, 0.0)
    in
      if n <= 2 then z
      else
        let
          val betas = RealArray.array (n, 0.0)
          fun step k =
            if k >= n - 2 then ()
            else
              let
                val normX = S.scaledF64Norm (n - (k + 1), fn idx => RealArray.sub (h, (k + 1 + idx) * n + k))
              in
                if Real.== (normX, 0.0) then (RealArray.update (betas, k, 0.0); step (k + 1))
                else
                  let
                    val x0 = RealArray.sub (h, (k + 1) * n + k)
                    val sigma = if x0 >= 0.0 then normX else ~normX
                    val v0 = x0 + sigma
                    val () = RealArray.update (h, (k + 1) * n + k, 1.0)
                    fun sc (i, v2) = if i >= n then v2 else
                      let val vi = RealArray.sub (h, i * n + k) / v0
                      in RealArray.update (h, i * n + k, vi); sc (i + 1, v2 + vi * vi) end
                    val beta = 2.0 / sc (k + 2, 1.0)
                    val () = RealArray.update (betas, k, beta)

                    (* Left multiply H <- (I - beta v v^T) H on rows k+1..n-1, cols k+1..n-1 *)
                    fun leftCol c = if c >= n then () else
                      let
                        fun dot (i, acc) = if i >= n then acc else
                          dot (i + 1, acc + RealArray.sub (h, i * n + k) * RealArray.sub (h, i * n + c))
                        val s = beta * dot (k + 1, 0.0)
                        fun upd i = if i >= n then () else
                          (RealArray.update (h, i * n + c, RealArray.sub (h, i * n + c) - s * RealArray.sub (h, i * n + k));
                           upd (i + 1))
                      in upd (k + 1); leftCol (c + 1) end
                    val () = leftCol (k + 1)

                    (* Right multiply H <- H (I - beta v v^T) on rows 0..n-1, cols k+1..n-1 *)
                    fun rightRow r = if r >= n then () else
                      let
                        fun dot (c, acc) = if c >= n then acc else
                          dot (c + 1, acc + RealArray.sub (h, r * n + c) * RealArray.sub (h, c * n + k))
                        val s = beta * dot (k + 1, 0.0)
                        fun upd c = if c >= n then () else
                          (RealArray.update (h, r * n + c, RealArray.sub (h, r * n + c) - s * RealArray.sub (h, c * n + k));
                           upd (c + 1))
                      in upd (k + 1); rightRow (r + 1) end
                    val () = rightRow 0

                    (* Right multiply Z <- Z (I - beta v v^T) if wantZ *)
                    val () =
                      if not wantZ then ()
                      else
                        let
                          fun zRow r = if r >= n then () else
                            let
                              fun dot (c, acc) = if c >= n then acc else
                                dot (c + 1, acc + RealArray.sub (z, r * n + c) * RealArray.sub (h, c * n + k))
                              val s = beta * dot (k + 1, 0.0)
                              fun upd c = if c >= n then () else
                                (RealArray.update (z, r * n + c, RealArray.sub (z, r * n + c) - s * RealArray.sub (h, c * n + k));
                                 upd (c + 1))
                            in upd (k + 1); zRow (r + 1) end
                        in zRow 0 end

                    (* Restore col k of H: h[k+1, k] = ~sigma, h[k+2..n-1, k] = 0 *)
                    val () = RealArray.update (h, (k + 1) * n + k, ~sigma)
                    fun zeroCol i = if i >= n then () else (RealArray.update (h, i * n + k, 0.0); zeroCol (i + 1))
                    val () = zeroCol (k + 2)
                  in
                    step (k + 1)
                  end
              end
        in
          step 0;
          z
        end
    end

  fun hessenbergC128 (wantZ : bool, n : int, h : RealArray.array) : RealArray.array =
    let
      val z = if wantZ then S.mkEyeC128Arr n else RealArray.array (0, 0.0)
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
    in
      if n <= 2 then z
      else
        let
          fun step k =
            if k >= n - 2 then ()
            else
              let
                val normX = S.scaledC128Norm (n - (k + 1), fn idx => getZ (h, k + 1 + idx, k))
              in
                if Real.== (normX, 0.0) then step (k + 1)
                else
                  let
                    val x0 = getZ (h, k + 1, k)
                    val ax0 = C.cAbs x0
                    val ph = if Real.== (ax0, 0.0) then C.cOne () else {re = #re x0 / ax0, im = #im x0 / ax0}
                    val sigma = cScale (normX, ph)
                    val v0 = C.cAdd (x0, sigma)
                    val () = setZ (h, k + 1, k, C.cOne ())
                    fun sc (i, v2) = if i >= n then v2 else
                      let val vi = C.cDiv (getZ (h, i, k), v0)
                      in setZ (h, i, k, vi); sc (i + 1, v2 + #re vi * #re vi + #im vi * #im vi) end
                    val beta = 2.0 / sc (k + 2, 1.0)

                    (* Left: H <- (I - beta v v^H) H *)
                    fun leftCol c = if c >= n then () else
                      let
                        fun dot (i, acc) = if i >= n then acc else
                          dot (i + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (h, i, k)), getZ (h, i, c))))
                        val s = cScale (beta, dot (k + 1, C.cZero ()))
                        fun upd i = if i >= n then () else
                          (setZ (h, i, c, C.cSub (getZ (h, i, c), C.cMul (s, getZ (h, i, k)))); upd (i + 1))
                      in upd (k + 1); leftCol (c + 1) end
                    val () = leftCol (k + 1)

                    (* Right: H <- H (I - beta v v^H) *)
                    fun rightRow r = if r >= n then () else
                      let
                        fun dot (c, acc) = if c >= n then acc else
                          dot (c + 1, C.cAdd (acc, C.cMul (getZ (h, r, c), getZ (h, c, k))))
                        val s = cScale (beta, dot (k + 1, C.cZero ()))
                        fun upd c = if c >= n then () else
                          (setZ (h, r, c, C.cSub (getZ (h, r, c), C.cMul (s, C.cConj (getZ (h, c, k))))); upd (c + 1))
                      in upd (k + 1); rightRow (r + 1) end
                    val () = rightRow 0

                    val () =
                      if not wantZ then ()
                      else
                        let
                          fun zRow r = if r >= n then () else
                            let
                              fun dot (c, acc) = if c >= n then acc else
                                dot (c + 1, C.cAdd (acc, C.cMul (getZ (z, r, c), getZ (h, c, k))))
                              val s = cScale (beta, dot (k + 1, C.cZero ()))
                              fun upd c = if c >= n then () else
                                (setZ (z, r, c, C.cSub (getZ (z, r, c), C.cMul (s, C.cConj (getZ (h, c, k))))); upd (c + 1))
                            in upd (k + 1); zRow (r + 1) end
                        in zRow 0 end

                    val () = setZ (h, k + 1, k, C.cNeg sigma)
                    fun zeroCol i = if i >= n then () else (setZ (h, i, k, C.cZero ()); zeroCol (i + 1))
                    val () = zeroCol (k + 2)
                  in
                    step (k + 1)
                  end
              end
        in
          step 0;
          z
        end
    end

  (* ---- Standardized 2x2 Real Schur (dlanv2) ---- *)

  fun dlanv2 (a : real, b : real, c : real, d : real)
    : {a : real, b : real, c : real, d : real, cs : real, sn : real,
       wr1 : real, wi1 : real, wr2 : real, wi2 : real} =
    if Real.== (c, 0.0) then
      {a = a, b = b, c = 0.0, d = d, cs = 1.0, sn = 0.0, wr1 = a, wi1 = 0.0, wr2 = d, wi2 = 0.0}
    else if Real.== (b, 0.0) then
      {a = d, b = ~c, c = 0.0, d = a, cs = 0.0, sn = 1.0, wr1 = d, wi1 = 0.0, wr2 = a, wi2 = 0.0}
    else if Real.== (a, d) andalso (b >= 0.0) <> (c >= 0.0) then
      let val wi = Math.sqrt (Real.abs b) * Math.sqrt (Real.abs c)
      in {a = a, b = b, c = c, d = d, cs = 1.0, sn = 0.0, wr1 = a, wi1 = wi, wr2 = a, wi2 = ~wi} end
    else
      let
        val temp = a - d
        val p = 0.5 * temp
        val bcmax = Real.max (Real.abs b, Real.abs c)
        val bcmis = Real.min (Real.abs b, Real.abs c) * (if (b >= 0.0) = (c >= 0.0) then 1.0 else ~1.0)
        val scale = Real.max (Real.abs p, bcmax)
        val z = (p / scale) * p + (bcmax / scale) * bcmis
      in
        if z >= 4.0 * machEps * scale then
          let
            val z1 = p + (if p >= 0.0 then Math.sqrt scale * Math.sqrt z else ~(Math.sqrt scale * Math.sqrt z))
            val tau = C.cHypot (c, z1)
            val cs = z1 / tau
            val sn = c / tau
            val aa = cs * a + sn * c
            val bb = cs * b + sn * d
            val cc = ~sn * a + cs * c
            val dd = ~sn * b + cs * d
            val aOut = cs * aa + sn * bb
            val bOut = ~sn * aa + cs * bb
            val dOut = ~sn * cc + cs * dd
          in
            {a = aOut, b = bOut, c = 0.0, d = dOut, cs = cs, sn = sn,
             wr1 = aOut, wi1 = 0.0, wr2 = dOut, wi2 = 0.0}
          end
        else
          let
            val sigma = b + c
            val tau = C.cHypot (sigma, temp)
            val cs = if Real.== (tau, 0.0) then 1.0 else Math.sqrt (0.5 * (1.0 + Real.abs sigma / tau))
            val sn = if Real.== (tau, 0.0) then 0.0 else ~(p / (tau * cs)) * (if sigma >= 0.0 then 1.0 else ~1.0)
            val aa = a * cs + b * sn
            val bb = ~a * sn + b * cs
            val cc = c * cs + d * sn
            val dd = ~c * sn + d * cs
            val a1 = aa * cs + cc * sn
            val b1 = bb * cs + dd * sn
            val c1 = ~aa * sn + cc * cs
            val d1 = ~bb * sn + dd * cs
            val avg = 0.5 * (a1 + d1)
          in
            if (b1 >= 0.0) <> (c1 >= 0.0) then
              let val wi = Math.sqrt (Real.abs b1) * Math.sqrt (Real.abs c1)
              in {a = avg, b = b1, c = c1, d = avg, cs = cs, sn = sn,
                  wr1 = avg, wi1 = wi, wr2 = avg, wi2 = ~wi} end
            else if Real.== (c1, 0.0) then
              {a = a1, b = b1, c = 0.0, d = d1, cs = cs, sn = sn,
               wr1 = a1, wi1 = 0.0, wr2 = d1, wi2 = 0.0}
            else if Real.== (b1, 0.0) then
              {a = d1, b = ~c1, c = 0.0, d = a1, cs = ~sn, sn = cs,
               wr1 = d1, wi1 = 0.0, wr2 = a1, wi2 = 0.0}
            else
              let
                val temp2 = a1 - d1
                val p2 = 0.5 * temp2
                val sc2 = Real.max (Real.abs p2, Real.max (Real.abs b1, Real.abs c1))
                val sdisc2 =
                  if Real.== (sc2, 0.0) then 0.0
                  else
                    let
                      val sp = p2 / sc2
                      val sb = b1 / sc2
                      val sc = c1 / sc2
                    in
                      sc2 * Math.sqrt (Real.max (0.0, sp * sp + sb * sc))
                    end
                val z2 = p2 + (if p2 >= 0.0 then sdisc2 else ~sdisc2)
                val tau2 = C.cHypot (z2, c1)
                val cs2 = if Real.== (tau2, 0.0) then 1.0 else z2 / tau2
                val sn2 = if Real.== (tau2, 0.0) then 0.0 else c1 / tau2
                val aa2 = cs2 * a1 + sn2 * c1
                val bb2 = cs2 * b1 + sn2 * d1
                val cc2 = ~sn2 * a1 + cs2 * c1
                val dd2 = ~sn2 * b1 + cs2 * d1
                val aOut = cs2 * aa2 + sn2 * bb2
                val bOut = ~sn2 * aa2 + cs2 * bb2
                val dOut = ~sn2 * cc2 + cs2 * dd2
                val csTot = cs * cs2 - sn * sn2
                val snTot = sn * cs2 + cs * sn2
              in
                {a = aOut, b = bOut, c = 0.0, d = dOut, cs = csTot, sn = snTot,
                 wr1 = aOut, wi1 = 0.0, wr2 = dOut, wi2 = 0.0}
              end
          end
      end

  (* ---- Francis Double-Shift Real Schur (dgees) ---- *)

  fun schurRealArr (wantZ : bool, n : int, h : RealArray.array)
    : {t : RealArray.array, z : RealArray.array, vals : TensorDtype.complex128 array} =
    let
      val scaleH = S.scaleDownF64Arr (n * n, h)
      val z = hessenbergF64 (wantZ, n, h)
      val vals = Array.array (n, C.cZero ())
    in
      if n = 0 orelse Real.== (scaleH, 0.0) then {t = h, z = z, vals = vals}
      else if n = 1 then
        (RealArray.update (h, 0, RealArray.sub (h, 0) * scaleH);
         Array.update (vals, 0, {re = RealArray.sub (h, 0), im = 0.0});
         {t = h, z = z, vals = vals})
      else
        let
          val normH = S.scaledF64Norm (n * n, fn i => RealArray.sub (h, i))
          val smlnum = Real.max (1.0e~300, normH * machEps * 1.0e~3)

          fun qrLoop (iHigh : int, iter : int) =
            if iHigh < 0 then ()
            else
              let
                fun findLow i =
                  if i <= 0 then 0
                  else
                    let
                      val subVal = RealArray.sub (h, i * n + (i - 1))
                      val tst = Real.abs (RealArray.sub (h, (i - 1) * n + (i - 1))) + Real.abs (RealArray.sub (h, i * n + i))
                      val thresh = Real.max (smlnum, machEps * tst)
                    in
                      if not (Real.isFinite subVal andalso Real.isFinite tst) then
                        TensorError.fail (TensorError.ConvergenceFailure, "schurReal: non-finite intermediate value")
                      else if Real.abs subVal <= thresh then
                        (RealArray.update (h, i * n + (i - 1), 0.0); i)
                      else findLow (i - 1)
                    end
                val l = findLow iHigh
              in
                if l = iHigh then
                  (Array.update (vals, iHigh, {re = RealArray.sub (h, iHigh * n + iHigh), im = 0.0});
                   qrLoop (iHigh - 1, 0))
                else if l + 1 = iHigh then
                  let
                    val a = RealArray.sub (h, l * n + l)
                    val b = RealArray.sub (h, l * n + iHigh)
                    val c = RealArray.sub (h, iHigh * n + l)
                    val d = RealArray.sub (h, iHigh * n + iHigh)
                    val res = dlanv2 (a, b, c, d)
                    val () = RealArray.update (h, l * n + l, #a res)
                    val () = RealArray.update (h, l * n + iHigh, #b res)
                    val () = RealArray.update (h, iHigh * n + l, #c res)
                    val () = RealArray.update (h, iHigh * n + iHigh, #d res)
                    val cs = #cs res and sn = #sn res
                    (* Left rotation G^T = [[cs, sn], [-sn, cs]] on rows l, iHigh, cols iHigh+1..n-1 *)
                    fun rotRows col = if col >= n then () else
                      let val x = RealArray.sub (h, l * n + col)
                          val y = RealArray.sub (h, iHigh * n + col)
                      in RealArray.update (h, l * n + col, cs * x + sn * y);
                         RealArray.update (h, iHigh * n + col, ~sn * x + cs * y);
                         rotRows (col + 1) end
                    val () = rotRows (iHigh + 1)
                    (* Right rotation G = [[cs, -sn], [sn, cs]] on cols l, iHigh, rows 0..l-1 *)
                    fun rotCols row = if row >= l then () else
                      let val x = RealArray.sub (h, row * n + l)
                          val y = RealArray.sub (h, row * n + iHigh)
                      in RealArray.update (h, row * n + l, cs * x + sn * y);
                         RealArray.update (h, row * n + iHigh, ~sn * x + cs * y);
                         rotCols (row + 1) end
                    val () = rotCols 0
                    val () =
                      if not wantZ then ()
                      else
                        let fun rotZ row = if row >= n then () else
                              let val x = RealArray.sub (z, row * n + l)
                                  val y = RealArray.sub (z, row * n + iHigh)
                              in RealArray.update (z, row * n + l, cs * x + sn * y);
                                 RealArray.update (z, row * n + iHigh, ~sn * x + cs * y);
                                 rotZ (row + 1) end
                        in rotZ 0 end
                    val () = Array.update (vals, l, {re = #wr1 res, im = #wi1 res})
                    val () = Array.update (vals, iHigh, {re = #wr2 res, im = #wi2 res})
                  in
                    qrLoop (iHigh - 2, 0)
                  end
                else if iter >= 60 * n then
                  TensorError.fail (TensorError.ConvergenceFailure, "schurReal: QR iteration did not converge")
                else
                  let
                    val m = iHigh
                    val (s, p) =
                      if iter > 0 andalso (iter mod 10 = 0) then
                        let
                          val sDat = Real.abs (RealArray.sub (h, m * n + (m - 1))) + Real.abs (RealArray.sub (h, (m - 1) * n + (m - 2)))
                          val aa = 0.75 * sDat + RealArray.sub (h, m * n + m)
                          val bb = ~0.4375 * sDat
                          val cc = sDat
                          val dd = aa
                        in (aa + dd, aa * dd - bb * cc) end
                      else
                        let
                          val h11 = RealArray.sub (h, (m - 1) * n + (m - 1))
                          val h12 = RealArray.sub (h, (m - 1) * n + m)
                          val h21 = RealArray.sub (h, m * n + (m - 1))
                          val h22 = RealArray.sub (h, m * n + m)
                        in (h11 + h22, h11 * h22 - h12 * h21) end

                    fun findStart k =
                      if k <= l then l
                      else
                        let
                          val h00 = RealArray.sub (h, k * n + k)
                          val h01 = RealArray.sub (h, k * n + (k + 1))
                          val h10 = RealArray.sub (h, (k + 1) * n + k)
                          val h11 = RealArray.sub (h, (k + 1) * n + (k + 1))
                          val h21 = RealArray.sub (h, (k + 2) * n + (k + 1))
                          val q0 = h00 * (h00 - s) + p + h01 * h10
                          val q1 = h10 * (h00 + h11 - s)
                          val q2 = h10 * h21
                          val lhs = Real.abs (RealArray.sub (h, k * n + (k - 1))) * (Real.abs q1 + Real.abs q2)
                          val rhs = machEps * (Real.abs (RealArray.sub (h, (k - 1) * n + (k - 1))) + Real.abs h00 + Real.abs h11) * Real.abs q0
                        in
                          if lhs <= rhs andalso Real.abs q0 + Real.abs q1 + Real.abs q2 > 0.0 then k
                          else findStart (k - 1)
                        end
                    val kStart = findStart (iHigh - 2)

                    fun chase i =
                      if i >= iHigh then ()
                      else
                        let
                          val nr = Int.min (3, iHigh - i + 1)
                          val (x, y, zVal) =
                            if i = kStart then
                              let
                                val h00 = RealArray.sub (h, i * n + i)
                                val h01 = RealArray.sub (h, i * n + (i + 1))
                                val h10 = RealArray.sub (h, (i + 1) * n + i)
                                val h11 = RealArray.sub (h, (i + 1) * n + (i + 1))
                                val h21 = if nr = 3 then RealArray.sub (h, (i + 2) * n + (i + 1)) else 0.0
                              in
                                (h00 * (h00 - s) + p + h01 * h10,
                                 h10 * (h00 + h11 - s),
                                 h10 * h21)
                              end
                            else
                              (RealArray.sub (h, i * n + (i - 1)),
                               RealArray.sub (h, (i + 1) * n + (i - 1)),
                               if nr = 3 then RealArray.sub (h, (i + 2) * n + (i - 1)) else 0.0)
                          val nrm = if nr = 3 then S.scaledF64Norm (3, fn idx => if idx = 0 then x else if idx = 1 then y else zVal)
                                    else C.cHypot (x, y)
                        in
                          if Real.== (nrm, 0.0) then chase (i + 1)
                          else
                            let
                              val sigX = if x >= 0.0 then nrm else ~nrm
                              val v0 = x + sigX
                              val v1 = y / v0
                              val v2 = if nr = 3 then zVal / v0 else 0.0
                              val beta = 2.0 / (1.0 + v1 * v1 + v2 * v2)
                              val () =
                                if i > kStart then
                                  (RealArray.update (h, i * n + (i - 1), ~sigX);
                                   RealArray.update (h, (i + 1) * n + (i - 1), 0.0);
                                   if nr = 3 then RealArray.update (h, (i + 2) * n + (i - 1), 0.0) else ())
                                else ()

                              fun appLeft c = if c >= n then () else
                                let
                                  val a0 = RealArray.sub (h, i * n + c)
                                  val a1 = RealArray.sub (h, (i + 1) * n + c)
                                  val a2 = if nr = 3 then RealArray.sub (h, (i + 2) * n + c) else 0.0
                                  val d = beta * (a0 + v1 * a1 + v2 * a2)
                                in
                                  RealArray.update (h, i * n + c, a0 - d);
                                  RealArray.update (h, (i + 1) * n + c, a1 - d * v1);
                                  if nr = 3 then RealArray.update (h, (i + 2) * n + c, a2 - d * v2) else ();
                                  appLeft (c + 1)
                                end
                              val () = appLeft (if i > kStart then i else (if kStart > l then i - 1 else i))

                              val rowEnd = Int.min (iHigh, i + 3)
                              fun appRight r = if r > rowEnd then () else
                                let
                                  val a0 = RealArray.sub (h, r * n + i)
                                  val a1 = RealArray.sub (h, r * n + (i + 1))
                                  val a2 = if nr = 3 then RealArray.sub (h, r * n + (i + 2)) else 0.0
                                  val d = beta * (a0 + v1 * a1 + v2 * a2)
                                in
                                  RealArray.update (h, r * n + i, a0 - d);
                                  RealArray.update (h, r * n + (i + 1), a1 - d * v1);
                                  if nr = 3 then RealArray.update (h, r * n + (i + 2), a2 - d * v2) else ();
                                  appRight (r + 1)
                                end
                              val () = appRight (if wantZ then 0 else l)

                              val () =
                                if not wantZ then ()
                                else
                                  let fun appZ r = if r >= n then () else
                                        let
                                          val a0 = RealArray.sub (z, r * n + i)
                                          val a1 = RealArray.sub (z, r * n + (i + 1))
                                          val a2 = if nr = 3 then RealArray.sub (z, r * n + (i + 2)) else 0.0
                                          val d = beta * (a0 + v1 * a1 + v2 * a2)
                                        in
                                          RealArray.update (z, r * n + i, a0 - d);
                                          RealArray.update (z, r * n + (i + 1), a1 - d * v1);
                                          if nr = 3 then RealArray.update (z, r * n + (i + 2), a2 - d * v2) else ();
                                          appZ (r + 1)
                                        end
                                  in appZ 0 end
                            in
                              chase (i + 1)
                            end
                        end
                    val () = chase kStart
                  in
                    qrLoop (iHigh, iter + 1)
                  end
              end
          val () = qrLoop (n - 1, 0)
          (* Clean strictly sub-Hessenberg zeros and 1x1 block subdiagonals already zeroed *)
          fun clean r = if r >= n then () else
            let fun cl c = if c >= r - 1 then () else (RealArray.update (h, r * n + c, 0.0); cl (c + 1))
            in cl 0; clean (r + 1) end
          val () = clean 2
          val () =
            if Real.== (scaleH, 1.0) then ()
            else
              let
                fun scH i = if i >= n * n then () else (RealArray.update (h, i, RealArray.sub (h, i) * scaleH); scH (i + 1))
                fun scV i = if i >= n then () else (Array.update (vals, i, cScale (scaleH, Array.sub (vals, i))); scV (i + 1))
              in scH 0; scV 0 end
        in
          {t = h, z = z, vals = vals}
        end
    end

  (* ---- Single-Shift Complex Schur (zgees) ---- *)

  fun schurComplexArr (wantZ : bool, n : int, h : RealArray.array)
    : {t : RealArray.array, z : RealArray.array, vals : TensorDtype.complex128 array} =
    let
      val scaleH = S.scaleDownC128Arr (n * n, h)
      val z = hessenbergC128 (wantZ, n, h)
      val vals = Array.array (n, C.cZero ())
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
    in
      if n = 0 orelse Real.== (scaleH, 0.0) then {t = h, z = z, vals = vals}
      else if n = 1 then
        (RealArray.update (h, 0, RealArray.sub (h, 0) * scaleH);
         RealArray.update (h, 1, RealArray.sub (h, 1) * scaleH);
         Array.update (vals, 0, getZ (h, 0, 0));
         {t = h, z = z, vals = vals})
      else
        let
          val normH = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (h, i))
          val smlnum = Real.max (1.0e~300, normH * machEps * 1.0e~3)

          fun qrLoop (iHigh : int, iter : int) =
            if iHigh < 0 then ()
            else
              let
                fun findLow i =
                  if i <= 0 then 0
                  else
                    let
                      val subAbs = C.cAbs (getZ (h, i, i - 1))
                      val tst = C.cAbs (getZ (h, i - 1, i - 1)) + C.cAbs (getZ (h, i, i))
                      val thresh = Real.max (smlnum, machEps * tst)
                    in
                      if not (Real.isFinite subAbs andalso Real.isFinite tst) then
                        TensorError.fail (TensorError.ConvergenceFailure, "schurComplex: non-finite intermediate value")
                      else if subAbs <= thresh then
                        (setZ (h, i, i - 1, C.cZero ()); i)
                      else findLow (i - 1)
                    end
                val l = findLow iHigh
              in
                if l = iHigh then
                  (Array.update (vals, iHigh, getZ (h, iHigh, iHigh));
                   qrLoop (iHigh - 1, 0))
                else if iter >= 80 * n then
                  TensorError.fail (TensorError.ConvergenceFailure, "schurComplex: QR iteration did not converge")
                else
                  let
                    val m = iHigh
                    val shift =
                      if iter > 0 andalso (iter mod 10 = 0) then
                        let
                          val s = C.cAbs (getZ (h, m, m - 1)) + (if m - 1 > l then C.cAbs (getZ (h, m - 1, m - 2)) else 0.0)
                        in
                          C.cAdd (getZ (h, m, m), {re = 0.75 * s, im = ~0.4375 * s})
                        end
                      else
                        let
                          val a = getZ (h, m - 1, m - 1)
                          val b = getZ (h, m - 1, m)
                          val c = getZ (h, m, m - 1)
                          val d = getZ (h, m, m)
                          val halfTr = cScale (0.5, C.cAdd (a, d))
                          val diff = cScale (0.5, C.cSub (a, d))
                          val disc = cSqrt (C.cAdd (C.cMul (diff, diff), C.cMul (b, c)))
                          val l1 = C.cAdd (halfTr, disc)
                          val l2 = C.cSub (halfTr, disc)
                        in
                          if C.cAbs (C.cSub (l1, d)) <= C.cAbs (C.cSub (l2, d)) then l1 else l2
                        end

                    fun chase i =
                      if i >= iHigh then ()
                      else
                        let
                          val (f, g) =
                            if i = l then (C.cSub (getZ (h, l, l), shift), getZ (h, l + 1, l))
                            else (getZ (h, i, i - 1), getZ (h, i + 1, i - 1))
                          val (cs, sn, r) = cGivens (f, g)
                          val snC = C.cConj sn
                          val () =
                            if i > l then
                              (setZ (h, i, i - 1, r); setZ (h, i + 1, i - 1, C.cZero ()))
                            else ()
                          (* Left: G * H rows (i, i+1), cols i..n-1 *)
                          fun appLeft c = if c >= n then () else
                            let
                              val x = getZ (h, i, c)
                              val y = getZ (h, i + 1, c)
                            in
                              setZ (h, i, c, C.cAdd (cScale (cs, x), C.cMul (sn, y)));
                              setZ (h, i + 1, c, C.cSub (cScale (cs, y), C.cMul (snC, x)));
                              appLeft (c + 1)
                            end
                          val () = appLeft i

                          (* Right: H * G^H cols (i, i+1), rows 0..min(i+2, iHigh) *)
                          val rowEnd = Int.min (iHigh, i + 2)
                          fun appRight r = if r > rowEnd then () else
                            let
                              val x = getZ (h, r, i)
                              val y = getZ (h, r, i + 1)
                            in
                              setZ (h, r, i, C.cAdd (cScale (cs, x), C.cMul (snC, y)));
                              setZ (h, r, i + 1, C.cSub (cScale (cs, y), C.cMul (sn, x)));
                              appRight (r + 1)
                            end
                          val () = appRight 0

                          val () =
                            if not wantZ then ()
                            else
                              let fun appZ r = if r >= n then () else
                                    let
                                      val x = getZ (z, r, i)
                                      val y = getZ (z, r, i + 1)
                                    in
                                      setZ (z, r, i, C.cAdd (cScale (cs, x), C.cMul (snC, y)));
                                      setZ (z, r, i + 1, C.cSub (cScale (cs, y), C.cMul (sn, x)));
                                      appZ (r + 1)
                                    end
                              in appZ 0 end
                        in
                          chase (i + 1)
                        end
                    val () = chase l
                  in
                    qrLoop (iHigh, iter + 1)
                  end
              end
          val () = qrLoop (n - 1, 0)
          fun clean r = if r >= n then () else
            let fun cl c = if c >= r then () else (setZ (h, r, c, C.cZero ()); cl (c + 1))
            in cl 0; clean (r + 1) end
          val () = clean 1
          val () =
            if Real.== (scaleH, 1.0) then ()
            else
              let
                fun scH i = if i >= 2 * n * n then () else (RealArray.update (h, i, RealArray.sub (h, i) * scaleH); scH (i + 1))
                fun scV i = if i >= n then () else (Array.update (vals, i, cScale (scaleH, Array.sub (vals, i))); scV (i + 1))
              in scH 0; scV 0 end
        in
          {t = h, z = z, vals = vals}
        end
    end

  (* ---- Schur Eigenvector Back-Substitution (trevc) + Balancing Restore (gebak) ---- *)

  fun normalizeComplexCol (n : int, vec : TensorDtype.complex128 array) =
    let
      fun findMax (i, bestI, bestA) =
        if i >= n then bestI
        else
          let val a = C.cAbs (Array.sub (vec, i))
          in findMax (i + 1, if a > bestA then i else bestI, if a > bestA then a else bestA) end
      val bestI = findMax (0, 0, ~1.0)
      val nrm = S.scaledC128Norm (n, fn i => Array.sub (vec, i))
    in
      if Real.== (nrm, 0.0) then ()
      else
        let
          val m = Array.sub (vec, bestI)
          val am = C.cAbs m
          val ph = if Real.== (am, 0.0) then {re = 1.0, im = 0.0}
                   else {re = #re m / am, im = ~(#im m) / am}
          fun sc i = if i >= n then () else
            let val z = Array.sub (vec, i)
                val zn = {re = #re z / nrm, im = #im z / nrm}
            in Array.update (vec, i, C.cMul (ph, zn)); sc (i + 1) end
        in
          sc 0
        end
    end

  fun solve2x2ComplexScaled (m00 : TensorDtype.complex128, m01 : TensorDtype.complex128,
                             m10 : TensorDtype.complex128, m11 : TensorDtype.complex128,
                             r0 : TensorDtype.complex128, r1 : TensorDtype.complex128,
                             smin : real)
    : TensorDtype.complex128 * TensorDtype.complex128 =
    let
      val sc = Real.max (Real.max (C.cAbs m00, C.cAbs m01), Real.max (C.cAbs m10, C.cAbs m11))
    in
      if sc <= smin then
        let val sd = if smin > 0.0 then smin else 1.0e~300
        in (cScale (1.0 / sd, r0), cScale (1.0 / sd, r1)) end
      else
        let
          val invS = 1.0 / sc
          val a00 = cScale (invS, m00) and a01 = cScale (invS, m01)
          val a10 = cScale (invS, m10) and a11 = cScale (invS, m11)
          val b0 = cScale (invS, r0) and b1 = cScale (invS, r1)
          val det = C.cSub (C.cMul (a00, a11), C.cMul (a01, a10))
          val relMin = Real.max (machEps * 1.0e~2, smin * invS)
          val safeDet = if C.cAbs det < relMin then {re = relMin, im = 0.0} else det
        in
          (C.cDiv (C.cSub (C.cMul (a11, b0), C.cMul (a01, b1)), safeDet),
           C.cDiv (C.cSub (C.cMul (a00, b1), C.cMul (a10, b0)), safeDet))
        end
    end

  fun scaleDownComplexVec (len : int, x : TensorDtype.complex128 array) =
    let
      fun findMax (i, mx) =
        if i >= len then mx
        else findMax (i + 1, Real.max (mx, C.cAbs (Array.sub (x, i))))
      val mx = findMax (0, 0.0)
    in
      if mx > 0.0 andalso Real.isFinite mx andalso not (Real.== (mx, 1.0)) then
        let
          val inv = 1.0 / mx
          fun lp i = if i >= len then () else (Array.update (x, i, cScale (inv, Array.sub (x, i))); lp (i + 1))
        in lp 0 end
      else ()
    end

  fun eigvecsFromRealSchur (n : int, t : RealArray.array, z : RealArray.array,
                            vals : TensorDtype.complex128 array, balScale : RealArray.array)
    : Tensor.c128 =
    let
      val vOut = RealArray.array (2 * n * n, 0.0)
      fun setV (r, c, {re, im} : TensorDtype.complex128) =
        let val p = 2 * (r * n + c) in RealArray.update (vOut, p, re); RealArray.update (vOut, p + 1, im) end
      val normTVal = S.scaledF64Norm (n * n, fn i => RealArray.sub (t, i))
      val smin = Real.max (1.0e~300, machEps * normTVal * 1.0e~2)

      fun backSub (jEnd : int, lam : TensorDtype.complex128, x : TensorDtype.complex128 array, isComplexEig : bool) =
        let
          val () =
            let fun clr i = if i >= n then () else (Array.update (x, i, C.cZero ()); clr (i + 1))
            in clr 0 end
          val () =
            if isComplexEig then
              let
                (* 2x2 block at jEnd-1, jEnd *)
                val t01 = RealArray.sub (t, (jEnd - 1) * n + jEnd)
                val t10 = RealArray.sub (t, jEnd * n + (jEnd - 1))
                val t00 = RealArray.sub (t, (jEnd - 1) * n + (jEnd - 1))
                val t11 = RealArray.sub (t, jEnd * n + jEnd)
                val d0 = C.cSub ({re = t00, im = 0.0}, lam)
                val d1 = C.cSub ({re = t11, im = 0.0}, lam)
              in
                if Real.abs t01 >= Real.abs t10 then
                  (Array.update (x, jEnd - 1, {re = t01, im = 0.0});
                   Array.update (x, jEnd, C.cNeg d0))
                else
                  (Array.update (x, jEnd, {re = t10, im = 0.0});
                   Array.update (x, jEnd - 1, C.cNeg d1))
              end
            else
              Array.update (x, jEnd, C.cOne ())

          val startRow = if isComplexEig then jEnd - 2 else jEnd - 1
          fun solveUp i =
            if i < 0 then ()
            else if i > 0 andalso Real.abs (RealArray.sub (t, i * n + (i - 1))) > 0.0 then
              (* 2x2 block at rows (i-1, i) *)
              let
                val a00 = RealArray.sub (t, (i - 1) * n + (i - 1))
                val a01 = RealArray.sub (t, (i - 1) * n + i)
                val a10 = RealArray.sub (t, i * n + (i - 1))
                val a11 = RealArray.sub (t, i * n + i)
                fun rhsSum (r, c, acc) =
                  if c > jEnd then acc
                  else rhsSum (r, c + 1, C.cAdd (acc, cScale (RealArray.sub (t, r * n + c), Array.sub (x, c))))
                val r0 = C.cNeg (rhsSum (i - 1, i + 1, C.cZero ()))
                val r1 = C.cNeg (rhsSum (i, i + 1, C.cZero ()))
                val m00 = C.cSub ({re = a00, im = 0.0}, lam)
                val m11 = C.cSub ({re = a11, im = 0.0}, lam)
                val m01 = {re = a01, im = 0.0}
                val m10 = {re = a10, im = 0.0}
                val (xi0, xi1) = solve2x2ComplexScaled (m00, m01, m10, m11, r0, r1, smin)
              in
                Array.update (x, i - 1, xi0);
                Array.update (x, i, xi1);
                solveUp (i - 2)
              end
            else
              let
                fun rhsSum (c, acc) =
                  if c > jEnd then acc
                  else rhsSum (c + 1, C.cAdd (acc, cScale (RealArray.sub (t, i * n + c), Array.sub (x, c))))
                val r = C.cNeg (rhsSum (i + 1, C.cZero ()))
                val diag = C.cSub ({re = RealArray.sub (t, i * n + i), im = 0.0}, lam)
                val safeDiag = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
              in
                Array.update (x, i, C.cDiv (r, safeDiag));
                solveUp (i - 1)
              end
          val () = solveUp startRow
          val () = scaleDownComplexVec (jEnd + 1, x)

          (* Multiply by Z and undo balancing: vec[r] = balScale[r] * sum_k Z[r, k] * x[k] *)
          val vec = Array.array (n, C.cZero ())
          fun mulZ r =
            if r >= n then ()
            else
              let
                fun dot (k, acc) =
                  if k > jEnd then acc
                  else dot (k + 1, C.cAdd (acc, cScale (RealArray.sub (z, r * n + k), Array.sub (x, k))))
                val sc = RealArray.sub (balScale, r)
              in
                Array.update (vec, r, cScale (sc, dot (0, C.cZero ())));
                mulZ (r + 1)
              end
        in
          mulZ 0;
          normalizeComplexCol (n, vec);
          vec
        end

      val xTmp = Array.array (n, C.cZero ())
      fun loop j =
        if j >= n then ()
        else
          let
            val lam = Array.sub (vals, j)
            val isPair = j + 1 < n andalso Real.abs (RealArray.sub (t, (j + 1) * n + j)) > 0.0
          in
            if isPair then
              let
                val vec = backSub (j + 1, lam, xTmp, true)
                fun wr r = if r >= n then () else
                  let val z = Array.sub (vec, r)
                  in setV (r, j, z); setV (r, j + 1, C.cConj z); wr (r + 1) end
              in
                wr 0;
                loop (j + 2)
              end
            else
              let
                val vec = backSub (j, lam, xTmp, false)
                fun wr r = if r >= n then () else (setV (r, j, Array.sub (vec, r)); wr (r + 1))
              in
                wr 0;
                loop (j + 1)
              end
          end
      val () = loop 0
    in
      S.c128ArrToTensor (n, n, vOut)
    end

  fun eigvecsFromComplexSchur (n : int, t : RealArray.array, z : RealArray.array,
                               vals : TensorDtype.complex128 array, balScale : RealArray.array)
    : Tensor.c128 =
    let
      val vOut = RealArray.array (2 * n * n, 0.0)
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val normTVal = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (t, i))
      val smin = Real.max (1.0e~300, machEps * normTVal * 1.0e~2)
      val xTmp = Array.array (n, C.cZero ())
      val vec = Array.array (n, C.cZero ())

      fun loop j =
        if j >= n then ()
        else
          let
            val lam = Array.sub (vals, j)
            val () = let fun clr i = if i >= n then () else (Array.update (xTmp, i, C.cZero ()); clr (i + 1)) in clr 0 end
            val () = Array.update (xTmp, j, C.cOne ())
            fun solveUp i =
              if i < 0 then ()
              else
                let
                  fun rhs (c, acc) = if c > j then acc else rhs (c + 1, C.cAdd (acc, C.cMul (getZ (t, i, c), Array.sub (xTmp, c))))
                  val r = C.cNeg (rhs (i + 1, C.cZero ()))
                  val diag = C.cSub (getZ (t, i, i), lam)
                  val safeDiag = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                in
                  Array.update (xTmp, i, C.cDiv (r, safeDiag));
                  solveUp (i - 1)
                end
            val () = solveUp (j - 1)
            val () = scaleDownComplexVec (j + 1, xTmp)
            fun mulZ r = if r >= n then () else
              let
                fun dot (k, acc) = if k > j then acc else dot (k + 1, C.cAdd (acc, C.cMul (getZ (z, r, k), Array.sub (xTmp, k))))
                val sc = RealArray.sub (balScale, r)
              in
                Array.update (vec, r, cScale (sc, dot (0, C.cZero ())));
                mulZ (r + 1)
              end
            val () = mulZ 0
            val () = normalizeComplexCol (n, vec)
            fun wr r = if r >= n then () else (setZ (vOut, r, j, Array.sub (vec, r)); wr (r + 1))
          in
            wr 0;
            loop (j + 1)
          end
      val () = loop 0
    in
      S.c128ArrToTensor (n, n, vOut)
    end

  (* ---- Public-Core 2D Schur & EVD Drivers ---- *)

  fun schurReal2DF64 (a : Tensor.f64) : {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128} =
    let
      val n = I.dim (a, 0)
      val bk = C.currentBackend ()
    in
      case (n >= #minDim bk, #dgees bk) of
        (true, SOME cb) => cb a
      | _ =>
          if n = 0 then
            {t = Tensor.zeros TensorDtype.f64 [0, 0],
             z = Tensor.zeros TensorDtype.f64 [0, 0],
             values = Tensor.zeros TensorDtype.c128 [0]}
          else
            let
              val h = S.f64ToArr a
              val {t, z, vals} = schurRealArr (true, n, h)
              val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (vals, i) | _ => C.cZero ())
            in
              {t = S.f64ArrToTensor (n, n, t), z = S.f64ArrToTensor (n, n, z), values = valVec}
            end
    end

  fun schurComplex2DC128 (a : Tensor.c128) : {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then
        {t = Tensor.zeros TensorDtype.c128 [0, 0],
         z = Tensor.zeros TensorDtype.c128 [0, 0],
         values = Tensor.zeros TensorDtype.c128 [0]}
      else
        let
          val h = S.c128ToArr a
          val {t, z, vals} = schurComplexArr (true, n, h)
          val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (vals, i) | _ => C.cZero ())
        in
          {t = S.c128ArrToTensor (n, n, t), z = S.c128ArrToTensor (n, n, z), values = valVec}
        end
    end

  fun eigReal2DF64 (wantVecs : bool, a : Tensor.f64) : {values : Tensor.c128, vectors : Tensor.c128} =
    let
      val n = I.dim (a, 0)
      val bk = C.currentBackend ()
    in
      case (wantVecs andalso n >= #minDim bk, #dgeev bk) of
        (true, SOME cb) => cb a
      | _ =>
          if n = 0 then
            {values = Tensor.zeros TensorDtype.c128 [0],
             vectors = Tensor.zeros TensorDtype.c128 [0, 0]}
          else
            let
              val h = S.f64ToArr a
              val scaleA = S.scaleDownF64Arr (n * n, h)
              val bal = gebalF64 (n, h)
              val {t, z, vals} = schurRealArr (wantVecs, n, h)
              val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => cScale (scaleA, Array.sub (vals, i)) | _ => C.cZero ())
              val vecs = if wantVecs then eigvecsFromRealSchur (n, t, z, vals, bal) else Tensor.zeros TensorDtype.c128 [0, 0]
            in
              {values = valVec, vectors = vecs}
            end
    end

  fun eigComplex2DC128 (wantVecs : bool, a : Tensor.c128) : {values : Tensor.c128, vectors : Tensor.c128} =
    let
      val n = I.dim (a, 0)
      val bk = C.currentBackend ()
    in
      case (wantVecs andalso n >= #minDim bk, #zgeev bk) of
        (true, SOME cb) => cb a
      | _ =>
          if n = 0 then
            {values = Tensor.zeros TensorDtype.c128 [0],
             vectors = Tensor.zeros TensorDtype.c128 [0, 0]}
          else
            let
              val h = S.c128ToArr a
              val scaleA = S.scaleDownC128Arr (n * n, h)
              val bal = gebalC128 (n, h)
              val {t, z, vals} = schurComplexArr (wantVecs, n, h)
              val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => cScale (scaleA, Array.sub (vals, i)) | _ => C.cZero ())
              val vecs = if wantVecs then eigvecsFromComplexSchur (n, t, z, vals, bal) else Tensor.zeros TensorDtype.c128 [0, 0]
            in
              {values = valVec, vectors = vecs}
            end
    end

  (* ---- Moler-Stewart Generalized Schur / QZ Algorithm ---- *)

  fun qzReal2DF64 (wantQZ : bool, a : Tensor.f64, b : Tensor.f64)
    : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
       alpha : Tensor.c128, beta : Tensor.f64} =
    let
      val n = I.dim (a, 0)
      val bk = C.currentBackend ()
    in
      case (wantQZ andalso n >= #minDim bk, #dgges bk) of
        (true, SOME cb) => cb (a, b)
      | _ =>
          if n = 0 then
            {aa = Tensor.zeros TensorDtype.f64 [0, 0], bb = Tensor.zeros TensorDtype.f64 [0, 0],
             q = Tensor.zeros TensorDtype.f64 [0, 0], z = Tensor.zeros TensorDtype.f64 [0, 0],
             alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.f64 [0]}
          else if n = 1 then
            let
              val a0 = Tensor.get (a, [0, 0])
              val b0 = Tensor.get (b, [0, 0])
              val (sgn, bPos, aAdj) = if b0 < 0.0 then (~1.0, ~b0, ~a0) else (1.0, b0, a0)
            in
              {aa = Tensor.fromList TensorDtype.f64 ([1, 1], [aAdj]),
               bb = Tensor.fromList TensorDtype.f64 ([1, 1], [bPos]),
               q = Tensor.fromList TensorDtype.f64 ([1, 1], [sgn]),
               z = Tensor.identity TensorDtype.f64 1,
               alpha = Tensor.fromList TensorDtype.c128 ([1], [{re = aAdj, im = 0.0}]),
               beta = Tensor.fromList TensorDtype.f64 ([1], [bPos])}
            end
          else
            let
              (* Independently scale A and B to O(1) so QZ is invariant to extreme scales *)
              val aWork = S.f64ToArr a
              val bWork = S.f64ToArr b
              val scaleA = S.scaleDownF64Arr (n * n, aWork)
              val scaleB = S.scaleDownF64Arr (n * n, bWork)
            in
              if Real.== (scaleA, 0.0) andalso Real.== (scaleB, 0.0) then
                {aa = Tensor.zeros TensorDtype.f64 [n, n],
                 bb = Tensor.zeros TensorDtype.f64 [n, n],
                 q = if wantQZ then Tensor.identity TensorDtype.f64 n else Tensor.zeros TensorDtype.f64 [0, 0],
                 z = if wantQZ then Tensor.identity TensorDtype.f64 n else Tensor.zeros TensorDtype.f64 [0, 0],
                 alpha = Tensor.zeros TensorDtype.c128 [n],
                 beta = Tensor.zeros TensorDtype.f64 [n]}
              else if Real.== (scaleB, 0.0) then
                let
                  val {q = qA, r = rA} = C.qr2DF64 (C.QrComplete, S.f64ArrToTensor (n, n, aWork))
                  val rArr = S.f64ToArr rA
                  fun scR i = if i >= n * n then () else (RealArray.update (rArr, i, RealArray.sub (rArr, i) * scaleA); scR (i + 1))
                  val () = scR 0
                  val alphaVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => {re = RealArray.sub (rArr, i * n + i), im = 0.0} | _ => C.cZero ())
                in
                  {aa = S.f64ArrToTensor (n, n, rArr),
                   bb = Tensor.zeros TensorDtype.f64 [n, n],
                   q = if wantQZ then qA else Tensor.zeros TensorDtype.f64 [0, 0],
                   z = if wantQZ then Tensor.identity TensorDtype.f64 n else Tensor.zeros TensorDtype.f64 [0, 0],
                   alpha = alphaVec,
                   beta = Tensor.zeros TensorDtype.f64 [n]}
                end
              else if Real.== (scaleA, 0.0) then
                let
                  val {q = qB, r = rB} = C.qr2DF64 (C.QrComplete, S.f64ArrToTensor (n, n, bWork))
                  val rArr = S.f64ToArr rB
                  val zArr = if wantQZ then S.mkEyeF64Arr n else RealArray.array (0, 0.0)
                  val betaArr = RealArray.array (n, 0.0)
                  fun fixCol c =
                    if c >= n then ()
                    else
                      let
                        val d = RealArray.sub (rArr, c * n + c) * scaleB
                        val sgn = if d < 0.0 then ~scaleB else scaleB
                        fun lp r = if r >= n then () else
                          (RealArray.update (rArr, r * n + c, RealArray.sub (rArr, r * n + c) * sgn); lp (r + 1))
                      in
                        lp 0;
                        if d < 0.0 andalso wantQZ then RealArray.update (zArr, c * n + c, ~1.0) else ();
                        RealArray.update (betaArr, c, Real.abs d);
                        fixCol (c + 1)
                      end
                  val () = fixCol 0
                in
                  {aa = Tensor.zeros TensorDtype.f64 [n, n],
                   bb = S.f64ArrToTensor (n, n, rArr),
                   q = if wantQZ then qB else Tensor.zeros TensorDtype.f64 [0, 0],
                   z = if wantQZ then S.f64ArrToTensor (n, n, zArr) else Tensor.zeros TensorDtype.f64 [0, 0],
                   alpha = Tensor.zeros TensorDtype.c128 [n],
                   beta = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1], offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector betaArr)}}
                end
              else
                let
                  (* Step 1: QR factor B_s = Q_b * R_b, set H = Q_b^T A_s, T = R_b, Q = Q_b, Z = I *)
                  val aScaled = S.f64ArrToTensor (n, n, aWork)
                  val bScaled = S.f64ArrToTensor (n, n, bWork)
                  val {q = qInit, r = tInit} = C.qr2DF64 (C.QrComplete, bScaled)
                  val hInit = Blas.matmul (I.permute (qInit, [1, 0]), aScaled)
                  val hArr = S.f64ToArr hInit
                  val tArr = S.f64ToArr tInit
                  val qArr = if wantQZ then S.f64ToArr qInit else RealArray.array (0, 0.0)
                  val zArr = if wantQZ then S.mkEyeF64Arr n else RealArray.array (0, 0.0)

              fun rotLeft (r1, r2, cs, sn) =
                let
                  fun lp (arr, c) = if c >= n then () else
                    let val x = RealArray.sub (arr, r1 * n + c) and y = RealArray.sub (arr, r2 * n + c)
                    in RealArray.update (arr, r1 * n + c, cs * x + sn * y);
                       RealArray.update (arr, r2 * n + c, ~sn * x + cs * y);
                       lp (arr, c + 1) end
                  val () = lp (hArr, 0)
                  val () = lp (tArr, 0)
                in
                  if not wantQZ then ()
                  else
                    let fun lpQ r = if r >= n then () else
                          let val x = RealArray.sub (qArr, r * n + r1) and y = RealArray.sub (qArr, r * n + r2)
                          in RealArray.update (qArr, r * n + r1, cs * x + sn * y);
                             RealArray.update (qArr, r * n + r2, ~sn * x + cs * y);
                             lpQ (r + 1) end
                    in lpQ 0 end
                end

              fun rotRight (c1, c2, cs, sn) =
                let
                  fun lp (arr, r) = if r >= n then () else
                    let val x = RealArray.sub (arr, r * n + c1) and y = RealArray.sub (arr, r * n + c2)
                    in RealArray.update (arr, r * n + c1, cs * x + sn * y);
                       RealArray.update (arr, r * n + c2, ~sn * x + cs * y);
                       lp (arr, r + 1) end
                  val () = lp (hArr, 0)
                  val () = lp (tArr, 0)
                in
                  if not wantQZ then ()
                  else
                    let fun lpZ r = if r >= n then () else
                          let val x = RealArray.sub (zArr, r * n + c1) and y = RealArray.sub (zArr, r * n + c2)
                          in RealArray.update (zArr, r * n + c1, cs * x + sn * y);
                             RealArray.update (zArr, r * n + c2, ~sn * x + cs * y);
                             lpZ (r + 1) end
                    in lpZ 0 end
                end

              (* Hessenberg-Triangular reduction *)
              fun hessTri () =
                let
                  fun colJ j = if j >= n - 2 then () else
                    let
                      fun rowI i = if i <= j + 1 then () else
                        let
                          val (csL, snL, rL) = S.givensReal (RealArray.sub (hArr, (i - 1) * n + j), RealArray.sub (hArr, i * n + j))
                          val () = rotLeft (i - 1, i, csL, snL)
                          val () = RealArray.update (hArr, (i - 1) * n + j, rL)
                          val () = RealArray.update (hArr, i * n + j, 0.0)
                          val (csR, snR, _) = S.givensReal (RealArray.sub (tArr, i * n + i), RealArray.sub (tArr, i * n + (i - 1)))
                          (* Zero T[i, i-1] against T[i, i]:
                             want new col_{i-1} = csR * col_{i-1} + snR * col_i? Wait:
                             givensReal(f, g) gives cs * f + sn * g = r and -sn * f + cs * g = 0!
                             With f = T[i, i], g = T[i, i-1]:
                             -sn * T[i, i] + cs * T[i, i-1] = 0 -> new col_{i-1} = -sn * col_i + cs * col_{i-1}!
                             Check rotRight(i, i-1, csR, snR):
                             col'_i     = csR * col_i + snR * col_{i-1}
                             col'_{i-1} = -snR * col_i + csR * col_{i-1} => at row i, value is -snR*f + csR*g = 0! *)
                          val () = rotRight (i, i - 1, csR, snR)
                          val () = RealArray.update (tArr, i * n + (i - 1), 0.0)
                        in
                          rowI (i - 1)
                        end
                    in
                      rowI (n - 1);
                      colJ (j + 1)
                    end
                in colJ 0 end
              val () = hessTri ()

              val normH = S.scaledF64Norm (n * n, fn i => RealArray.sub (hArr, i))
              val normT = S.scaledF64Norm (n * n, fn i => RealArray.sub (tArr, i))
              val tolH = machEps * normH
              val tolT = machEps * normT

              val alphaArr = Array.array (n, C.cZero ())
              val betaArr = RealArray.array (n, 0.0)

              (* Push zero diagonal T[k, k] = 0 up to l and deflate H[l+1, l] *)
              fun deflateZeroT (l : int, iHigh : int, k : int) =
                let
                  fun pushUp j =
                    if j <= l then ()
                    else
                      let
                        val (csR, snR, _) = S.givensReal (RealArray.sub (tArr, (j - 1) * n + j), RealArray.sub (tArr, (j - 1) * n + (j - 1)))
                        val () = rotRight (j, j - 1, csR, snR)
                        val () = RealArray.update (tArr, (j - 1) * n + (j - 1), 0.0)
                        val () =
                          if j < iHigh then
                            let
                              val (csL, snL, _) = S.givensReal (RealArray.sub (hArr, j * n + (j - 1)), RealArray.sub (hArr, (j + 1) * n + (j - 1)))
                              val () = rotLeft (j, j + 1, csL, snL)
                              val () = RealArray.update (hArr, (j + 1) * n + (j - 1), 0.0)
                            in () end
                          else ()
                      in
                        pushUp (j - 1)
                      end
                  val () = pushUp k
                  (* Now T[l, l] = 0; apply left Givens to zero H[l+1, l] *)
                  val (csL, snL, _) = S.givensReal (RealArray.sub (hArr, l * n + l), RealArray.sub (hArr, (l + 1) * n + l))
                  val () = rotLeft (l, l + 1, csL, snL)
                  val () = RealArray.update (hArr, (l + 1) * n + l, 0.0)
                  val () = RealArray.update (tArr, l * n + l, 0.0)
                in
                  ()
                end

              (* Extract 1x1 eigenvalue at idx with non-negative beta *)
              fun record1x1 idx =
                let
                  val bi = RealArray.sub (tArr, idx * n + idx)
                  val ai = RealArray.sub (hArr, idx * n + idx)
                  val (ai', bi') =
                    if bi < 0.0 then
                      (let
                         fun negCol r = if r >= n then () else
                           (RealArray.update (hArr, r * n + idx, ~(RealArray.sub (hArr, r * n + idx)));
                            RealArray.update (tArr, r * n + idx, ~(RealArray.sub (tArr, r * n + idx)));
                            if wantQZ then RealArray.update (zArr, r * n + idx, ~(RealArray.sub (zArr, r * n + idx))) else ();
                            negCol (r + 1))
                       in negCol 0; (~ai, ~bi) end)
                    else (ai, bi)
                in
                  Array.update (alphaArr, idx, {re = ai', im = 0.0});
                  RealArray.update (betaArr, idx, bi')
                end

              (* Apply 3x3 Householder reflector on rows/cols i..i+2 *)
              fun house3 (x, y, zVal) =
                let
                  val nrm = S.scaledF64Norm (3, fn idx => if idx = 0 then x else if idx = 1 then y else zVal)
                in
                  if not (Real.isFinite nrm) then
                    TensorError.fail (TensorError.ConvergenceFailure, "qzReal: non-finite Householder norm")
                  else if Real.== (nrm, 0.0) then (0.0, 0.0, 0.0)
                  else
                    let val sg = if x >= 0.0 then nrm else ~nrm
                        val v0 = x + sg
                        val v1 = y / v0
                        val v2 = zVal / v0
                        val beta = 2.0 / (1.0 + v1 * v1 + v2 * v2)
                    in (beta, v1, v2) end
                end

              fun appH3Left (i, beta, v1, v2) =
                if Real.== (beta, 0.0) then ()
                else
                  let
                    fun lp (arr, c) = if c >= n then () else
                      let val a0 = RealArray.sub (arr, i * n + c)
                          val a1 = RealArray.sub (arr, (i + 1) * n + c)
                          val a2 = RealArray.sub (arr, (i + 2) * n + c)
                          val d = beta * (a0 + v1 * a1 + v2 * a2)
                      in RealArray.update (arr, i * n + c, a0 - d);
                         RealArray.update (arr, (i + 1) * n + c, a1 - d * v1);
                         RealArray.update (arr, (i + 2) * n + c, a2 - d * v2);
                         lp (arr, c + 1) end
                    val () = lp (hArr, 0)
                    val () = lp (tArr, 0)
                  in
                    if not wantQZ then ()
                    else
                      let fun lpQ r = if r >= n then () else
                            let val a0 = RealArray.sub (qArr, r * n + i)
                                val a1 = RealArray.sub (qArr, r * n + (i + 1))
                                val a2 = RealArray.sub (qArr, r * n + (i + 2))
                                val d = beta * (a0 + v1 * a1 + v2 * a2)
                            in RealArray.update (qArr, r * n + i, a0 - d);
                               RealArray.update (qArr, r * n + (i + 1), a1 - d * v1);
                               RealArray.update (qArr, r * n + (i + 2), a2 - d * v2);
                               lpQ (r + 1) end
                      in lpQ 0 end
                  end

              fun appH3Right (i, beta, v1, v2) =
                if Real.== (beta, 0.0) then ()
                else
                  let
                    fun lp (arr, r) = if r >= n then () else
                      let val a0 = RealArray.sub (arr, r * n + i)
                          val a1 = RealArray.sub (arr, r * n + (i + 1))
                          val a2 = RealArray.sub (arr, r * n + (i + 2))
                          val d = beta * (a0 + v1 * a1 + v2 * a2)
                      in RealArray.update (arr, r * n + i, a0 - d);
                         RealArray.update (arr, r * n + (i + 1), a1 - d * v1);
                         RealArray.update (arr, r * n + (i + 2), a2 - d * v2);
                         lp (arr, r + 1) end
                    val () = lp (hArr, 0)
                    val () = lp (tArr, 0)
                  in
                    if not wantQZ then ()
                    else
                      let fun lpZ r = if r >= n then () else
                            let val a0 = RealArray.sub (zArr, r * n + i)
                                val a1 = RealArray.sub (zArr, r * n + (i + 1))
                                val a2 = RealArray.sub (zArr, r * n + (i + 2))
                                val d = beta * (a0 + v1 * a1 + v2 * a2)
                            in RealArray.update (zArr, r * n + i, a0 - d);
                               RealArray.update (zArr, r * n + (i + 1), a1 - d * v1);
                               RealArray.update (zArr, r * n + (i + 2), a2 - d * v2);
                               lpZ (r + 1) end
                      in lpZ 0 end
                  end

              fun qzLoop (iLow : int, iHigh : int, iter : int) =
                if iLow >= iHigh then
                  if iLow = iHigh then record1x1 iLow else ()
                else
                  let
                    fun findLow i =
                      if i <= iLow then iLow
                      else
                        let val v = RealArray.sub (hArr, i * n + (i - 1))
                        in
                          if not (Real.isFinite v) then
                            TensorError.fail (TensorError.ConvergenceFailure, "qzReal: non-finite intermediate value")
                          else if Real.abs v <= tolH then
                            (RealArray.update (hArr, i * n + (i - 1), 0.0); i)
                          else findLow (i - 1)
                        end
                    val l = findLow iHigh
                  in
                    if l = iHigh then
                      (record1x1 iHigh; qzLoop (iLow, iHigh - 1, 0))
                    else
                      (* Check for zero diagonal in T on [l .. iHigh] *)
                      let
                        fun findZeroT j =
                          if j > iHigh then NONE
                          else
                            let val tj = RealArray.sub (tArr, j * n + j)
                            in
                              if not (Real.isFinite tj) then
                                TensorError.fail (TensorError.ConvergenceFailure, "qzReal: non-finite T diagonal")
                              else if Real.abs tj <= tolT then SOME j
                              else findZeroT (j + 1)
                            end
                      in
                        case findZeroT l of
                          SOME kZero =>
                            if kZero = iHigh then
                              let
                                val () = RealArray.update (tArr, iHigh * n + iHigh, 0.0)
                                val (csR, snR, _) = S.givensReal (RealArray.sub (hArr, iHigh * n + iHigh), RealArray.sub (hArr, iHigh * n + (iHigh - 1)))
                                val () = rotRight (iHigh, iHigh - 1, csR, snR)
                                val () = RealArray.update (hArr, iHigh * n + (iHigh - 1), 0.0)
                                val () = RealArray.update (tArr, iHigh * n + iHigh, 0.0)
                              in
                                record1x1 iHigh;
                                qzLoop (iLow, iHigh - 1, 0)
                              end
                            else
                              (RealArray.update (tArr, kZero * n + kZero, 0.0);
                               deflateZeroT (l, iHigh, kZero);
                               record1x1 l;
                               qzLoop (l + 1, iHigh, 0);
                               if l > iLow then qzLoop (iLow, l - 1, 0) else ())
                        | NONE =>
                            if l + 1 = iHigh then
                              (* 2x2 block: check discriminant of H2 * T2^-1 *)
                              let
                                val h00 = RealArray.sub (hArr, l * n + l)
                                val h01 = RealArray.sub (hArr, l * n + iHigh)
                                val h10 = RealArray.sub (hArr, iHigh * n + l)
                                val h11 = RealArray.sub (hArr, iHigh * n + iHigh)
                                val t00 = RealArray.sub (tArr, l * n + l)
                                val t01 = RealArray.sub (tArr, l * n + iHigh)
                                val t11 = RealArray.sub (tArr, iHigh * n + iHigh)
                                val m00 = h00 / t00
                                val m10 = h10 / t00
                                val m01 = (h01 - m00 * t01) / t11
                                val m11 = (h11 - m10 * t01) / t11
                                val tr = 0.5 * (m00 + m11)
                                val diff = 0.5 * (m00 - m11)
                                val disc = diff * diff + m01 * m10
                              in
                                if disc >= 0.0 then
                                  (* Split real 2x2 block using Wilkinson eigenvalue shift mu = tr +/- sqrt(disc) *)
                                  if iter >= 40 * n then
                                    TensorError.fail (TensorError.ConvergenceFailure, "qzReal: 2x2 split did not converge")
                                  else
                                    let
                                      val sq = Math.sqrt disc
                                      val l1 = tr + (if tr >= 0.0 then sq else ~sq)
                                      val l2 = if Real.== (l1, 0.0) then 0.0 else (m00 * m11 - m01 * m10) / l1
                                      val mu = if Real.abs (m11 - l1) <= Real.abs (m11 - l2) then l1 else l2
                                      val (csL, snL, _) = S.givensReal (h00 - mu * t00, h10)
                                      val () = rotLeft (l, iHigh, csL, snL)
                                      val (csR, snR, _) = S.givensReal (RealArray.sub (tArr, iHigh * n + iHigh), RealArray.sub (tArr, iHigh * n + l))
                                      val () = rotRight (iHigh, l, csR, snR)
                                      val () = RealArray.update (tArr, iHigh * n + l, 0.0)
                                    in
                                      qzLoop (iLow, iHigh, iter + 1)
                                    end
                                else
                                  let
                                    val wi = Math.sqrt (~disc)
                                    (* Canonicalize T diagonal >= 0 for both entries *)
                                    val () = if t00 < 0.0 then
                                      let fun ng r = if r >= n then () else
                                            (RealArray.update (hArr, r * n + l, ~(RealArray.sub (hArr, r * n + l)));
                                             RealArray.update (tArr, r * n + l, ~(RealArray.sub (tArr, r * n + l)));
                                             if wantQZ then RealArray.update (zArr, r * n + l, ~(RealArray.sub (zArr, r * n + l))) else ();
                                             ng (r + 1))
                                      in ng 0 end else ()
                                    val () = if t11 < 0.0 then
                                      let fun ng r = if r >= n then () else
                                            (RealArray.update (hArr, r * n + iHigh, ~(RealArray.sub (hArr, r * n + iHigh)));
                                             RealArray.update (tArr, r * n + iHigh, ~(RealArray.sub (tArr, r * n + iHigh)));
                                             if wantQZ then RealArray.update (zArr, r * n + iHigh, ~(RealArray.sub (zArr, r * n + iHigh))) else ();
                                             ng (r + 1))
                                      in ng 0 end else ()
                                    (* Compute exact eigenvalues of updated 2x2 *)
                                    val t00p = RealArray.sub (tArr, l * n + l)
                                    val t01p = RealArray.sub (tArr, l * n + iHigh)
                                    val t11p = RealArray.sub (tArr, iHigh * n + iHigh)
                                    val scaleB2 = Math.sqrt t00p * Math.sqrt t11p
                                    val h00p = RealArray.sub (hArr, l * n + l)
                                    val h01p = RealArray.sub (hArr, l * n + iHigh)
                                    val h10p = RealArray.sub (hArr, iHigh * n + l)
                                    val h11p = RealArray.sub (hArr, iHigh * n + iHigh)
                                    val trP = 0.5 * (h00p / t00p + (h11p - h10p * t01p / t00p) / t11p)
                                    val dfP = 0.5 * (h00p / t00p - (h11p - h10p * t01p / t00p) / t11p)
                                    val m01P = (h01p - (h00p / t00p) * t01p) / t11p
                                    val m10P = h10p / t00p
                                    val wiP = Math.sqrt (Real.max (0.0, ~(dfP * dfP + m01P * m10P)))
                                  in
                                    Array.update (alphaArr, l, {re = trP * scaleB2, im = wiP * scaleB2});
                                    Array.update (alphaArr, iHigh, {re = trP * scaleB2, im = ~wiP * scaleB2});
                                    RealArray.update (betaArr, l, scaleB2);
                                    RealArray.update (betaArr, iHigh, scaleB2);
                                    qzLoop (iLow, iHigh - 2, 0)
                                  end
                              end
                            else if iter >= 80 * n then
                              TensorError.fail (TensorError.ConvergenceFailure, "qzReal: QZ iteration did not converge")
                            else
                              (* Implicit double-shift QZ step on [l .. iHigh] *)
                              let
                                val m = iHigh
                                val (s, p) =
                                  if iter > 0 andalso (iter mod 10 = 0) then
                                    let
                                      val sDat = Real.abs (RealArray.sub (hArr, m * n + (m - 1))) + Real.abs (RealArray.sub (hArr, (m - 1) * n + (m - 2)))
                                      val aa = 0.75 * sDat + RealArray.sub (hArr, m * n + m) / RealArray.sub (tArr, m * n + m)
                                      val bb = ~0.4375 * sDat / RealArray.sub (tArr, (m - 1) * n + (m - 1))
                                      val cc = sDat / RealArray.sub (tArr, m * n + m)
                                    in (2.0 * aa, aa * aa - bb * cc) end
                                  else
                                    let
                                      val h11 = RealArray.sub (hArr, (m - 1) * n + (m - 1))
                                      val h12 = RealArray.sub (hArr, (m - 1) * n + m)
                                      val h21 = RealArray.sub (hArr, m * n + (m - 1))
                                      val h22 = RealArray.sub (hArr, m * n + m)
                                      val t11 = RealArray.sub (tArr, (m - 1) * n + (m - 1))
                                      val t12 = RealArray.sub (tArr, (m - 1) * n + m)
                                      val t22 = RealArray.sub (tArr, m * n + m)
                                      val m11 = h11 / t11
                                      val m21 = h21 / t11
                                      val m12 = (h12 - m11 * t12) / t22
                                      val m22 = (h22 - m21 * t12) / t22
                                    in (m11 + m22, m11 * m22 - m12 * m21) end

                                val t00 = RealArray.sub (tArr, l * n + l)
                                val t01 = RealArray.sub (tArr, l * n + (l + 1))
                                val t11 = RealArray.sub (tArr, (l + 1) * n + (l + 1))
                                val m00 = RealArray.sub (hArr, l * n + l) / t00
                                val m10 = RealArray.sub (hArr, (l + 1) * n + l) / t00
                                val m01 = (RealArray.sub (hArr, l * n + (l + 1)) - m00 * t01) / t11
                                val m11 = (RealArray.sub (hArr, (l + 1) * n + (l + 1)) - m10 * t01) / t11
                                val m21 = RealArray.sub (hArr, (l + 2) * n + (l + 1)) / t11

                                val v0 = m00 * m00 + m01 * m10 - s * m00 + p
                                val v1 = m10 * (m00 + m11 - s)
                                val v2 = m21 * m10

                                fun chase i =
                                  if i >= iHigh then ()
                                  else if i < iHigh - 1 then
                                    let
                                      val (x0, x1, x2) =
                                        if i = l then (v0, v1, v2)
                                        else (RealArray.sub (hArr, i * n + (i - 1)),
                                              RealArray.sub (hArr, (i + 1) * n + (i - 1)),
                                              RealArray.sub (hArr, (i + 2) * n + (i - 1)))
                                      val (bL, u1, u2) = house3 (x0, x1, x2)
                                      val () = appH3Left (i, bL, u1, u2)
                                      val () = if i > l then
                                        (RealArray.update (hArr, (i + 1) * n + (i - 1), 0.0);
                                         RealArray.update (hArr, (i + 2) * n + (i - 1), 0.0))
                                        else ()
                                      (* Zero T[i+2, i], T[i+2, i+1] against T[i+2, i+2] using 3x3 Householder on row i+2 *)
                                      val (bR, w1, w2) =
                                        let
                                          val y2 = RealArray.sub (tArr, (i + 2) * n + (i + 2))
                                          val y1 = RealArray.sub (tArr, (i + 2) * n + (i + 1))
                                          val y0 = RealArray.sub (tArr, (i + 2) * n + i)
                                          val nrm = S.scaledF64Norm (3, fn idx => if idx = 0 then y0 else if idx = 1 then y1 else y2)
                                        in
                                          if Real.== (nrm, 0.0) then (0.0, 0.0, 0.0)
                                          else
                                            let val sg = if y2 >= 0.0 then nrm else ~nrm
                                                val vLast = y2 + sg
                                                val a0 = y0 / vLast
                                                val a1 = y1 / vLast
                                                val b = 2.0 / (a0 * a0 + a1 * a1 + 1.0)
                                            in (b, a0, a1) end
                                        end
                                      (* Apply I - b [w1, w2, 1]^T [w1, w2, 1] from right on cols i..i+2 *)
                                      val () =
                                        if not (Real.== (bR, 0.0)) then
                                          let
                                            fun lp (arr, r) = if r >= n then () else
                                              let val c0 = RealArray.sub (arr, r * n + i)
                                                  val c1 = RealArray.sub (arr, r * n + (i + 1))
                                                  val c2 = RealArray.sub (arr, r * n + (i + 2))
                                                  val d = bR * (w1 * c0 + w2 * c1 + c2)
                                              in RealArray.update (arr, r * n + i, c0 - d * w1);
                                                 RealArray.update (arr, r * n + (i + 1), c1 - d * w2);
                                                 RealArray.update (arr, r * n + (i + 2), c2 - d);
                                                 lp (arr, r + 1) end
                                            val () = lp (hArr, 0)
                                            val () = lp (tArr, 0)
                                            val () = if wantQZ then lp (zArr, 0) else ()
                                          in () end
                                        else ()
                                      val () = RealArray.update (tArr, (i + 2) * n + i, 0.0)
                                      val () = RealArray.update (tArr, (i + 2) * n + (i + 1), 0.0)
                                      (* Zero T[i+1, i] against T[i+1, i+1] *)
                                      val (csR, snR, _) = S.givensReal (RealArray.sub (tArr, (i + 1) * n + (i + 1)), RealArray.sub (tArr, (i + 1) * n + i))
                                      val () = rotRight (i + 1, i, csR, snR)
                                      val () = RealArray.update (tArr, (i + 1) * n + i, 0.0)
                                    in
                                      chase (i + 1)
                                    end
                                  else
                                    (* Final 2x2 step at i = iHigh - 1 *)
                                    let
                                      val (csL, snL, _) = S.givensReal (RealArray.sub (hArr, i * n + (i - 1)), RealArray.sub (hArr, (i + 1) * n + (i - 1)))
                                      val () = rotLeft (i, i + 1, csL, snL)
                                      val () = RealArray.update (hArr, (i + 1) * n + (i - 1), 0.0)
                                      val (csR, snR, _) = S.givensReal (RealArray.sub (tArr, (i + 1) * n + (i + 1)), RealArray.sub (tArr, (i + 1) * n + i))
                                      val () = rotRight (i + 1, i, csR, snR)
                                      val () = RealArray.update (tArr, (i + 1) * n + i, 0.0)
                                    in
                                      ()
                                    end
                                val () = chase l
                              in
                                qzLoop (iLow, iHigh, iter + 1)
                              end
                      end
                  end
              val () = qzLoop (0, n - 1, 0)
              (* Clean subdiagonal T and sub-Hessenberg H *)
              fun clean r = if r >= n then () else
                let
                  fun clT c = if c >= r then () else (RealArray.update (tArr, r * n + c, 0.0); clT (c + 1))
                  fun clH c = if c >= r - 1 then () else (RealArray.update (hArr, r * n + c, 0.0); clH (c + 1))
                in clT 0; if r >= 2 then clH 0 else (); clean (r + 1) end
              val () = clean 1
              val () =
                if Real.== (scaleA, 1.0) then ()
                else
                  let
                    fun scH i = if i >= n * n then () else (RealArray.update (hArr, i, RealArray.sub (hArr, i) * scaleA); scH (i + 1))
                    fun scAl i = if i >= n then () else (Array.update (alphaArr, i, cScale (scaleA, Array.sub (alphaArr, i))); scAl (i + 1))
                  in scH 0; scAl 0 end
              val () =
                if Real.== (scaleB, 1.0) then ()
                else
                  let
                    fun scT i = if i >= n * n then () else (RealArray.update (tArr, i, RealArray.sub (tArr, i) * scaleB); scT (i + 1))
                    fun scBe i = if i >= n then () else (RealArray.update (betaArr, i, RealArray.sub (betaArr, i) * scaleB); scBe (i + 1))
                  in scT 0; scBe 0 end
                in
                  {aa = S.f64ArrToTensor (n, n, hArr),
                   bb = S.f64ArrToTensor (n, n, tArr),
                   q = if wantQZ then S.f64ArrToTensor (n, n, qArr) else Tensor.zeros TensorDtype.f64 [0, 0],
                   z = if wantQZ then S.f64ArrToTensor (n, n, zArr) else Tensor.zeros TensorDtype.f64 [0, 0],
                   alpha = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (alphaArr, i) | _ => C.cZero ()),
                   beta = I.makeRaw {dtype = TensorDtype.f64, shape = [n], strides = [1], offset = 0, size = n, cap = n, store = D.SReal64 (RealArray.vector betaArr)}}
                end
            end
    end

  fun qzComplex2DC128 (wantQZ : bool, a : Tensor.c128, b : Tensor.c128)
    : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
       alpha : Tensor.c128, beta : Tensor.c128} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then
        {aa = Tensor.zeros TensorDtype.c128 [0, 0], bb = Tensor.zeros TensorDtype.c128 [0, 0],
         q = Tensor.zeros TensorDtype.c128 [0, 0], z = Tensor.zeros TensorDtype.c128 [0, 0],
         alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.c128 [0]}
      else
        let
          val aWork = S.c128ToArr a
          val bWork = S.c128ToArr b
          val scaleA = S.scaleDownC128Arr (n * n, aWork)
          val scaleB = S.scaleDownC128Arr (n * n, bWork)
        in
          if Real.== (scaleA, 0.0) andalso Real.== (scaleB, 0.0) then
            {aa = Tensor.zeros TensorDtype.c128 [n, n],
             bb = Tensor.zeros TensorDtype.c128 [n, n],
             q = if wantQZ then Tensor.identity TensorDtype.c128 n else Tensor.zeros TensorDtype.c128 [0, 0],
             z = if wantQZ then Tensor.identity TensorDtype.c128 n else Tensor.zeros TensorDtype.c128 [0, 0],
             alpha = Tensor.zeros TensorDtype.c128 [n],
             beta = Tensor.zeros TensorDtype.c128 [n]}
          else if Real.== (scaleB, 0.0) then
            let
              val {q = qA, r = rA} = C.qr2DC128 (C.QrComplete, S.c128ArrToTensor (n, n, aWork))
              val rArr = S.c128ToArr rA
              fun scR i = if i >= 2 * n * n then () else (RealArray.update (rArr, i, RealArray.sub (rArr, i) * scaleA); scR (i + 1))
              val () = scR 0
              val alphaVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] =>
                let val p = 2 * (i * n + i) in {re = RealArray.sub (rArr, p), im = RealArray.sub (rArr, p + 1)} end | _ => C.cZero ())
            in
              {aa = S.c128ArrToTensor (n, n, rArr),
               bb = Tensor.zeros TensorDtype.c128 [n, n],
               q = if wantQZ then qA else Tensor.zeros TensorDtype.c128 [0, 0],
               z = if wantQZ then Tensor.identity TensorDtype.c128 n else Tensor.zeros TensorDtype.c128 [0, 0],
               alpha = alphaVec,
               beta = Tensor.zeros TensorDtype.c128 [n]}
            end
          else if Real.== (scaleA, 0.0) then
            let
              val {q = qB, r = rB} = C.qr2DC128 (C.QrComplete, S.c128ArrToTensor (n, n, bWork))
              val rArr = S.c128ToArr rB
              fun scR i = if i >= 2 * n * n then () else (RealArray.update (rArr, i, RealArray.sub (rArr, i) * scaleB); scR (i + 1))
              val () = scR 0
              val betaVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] =>
                let val p = 2 * (i * n + i) in {re = RealArray.sub (rArr, p), im = RealArray.sub (rArr, p + 1)} end | _ => C.cZero ())
            in
              {aa = Tensor.zeros TensorDtype.c128 [n, n],
               bb = S.c128ArrToTensor (n, n, rArr),
               q = if wantQZ then qB else Tensor.zeros TensorDtype.c128 [0, 0],
               z = if wantQZ then Tensor.identity TensorDtype.c128 n else Tensor.zeros TensorDtype.c128 [0, 0],
               alpha = Tensor.zeros TensorDtype.c128 [n],
               beta = betaVec}
            end
          else
            let
              val aScaled = S.c128ArrToTensor (n, n, aWork)
              val bScaled = S.c128ArrToTensor (n, n, bWork)
              val {q = qInit, r = tInit} = C.qr2DC128 (C.QrComplete, bScaled)
              val hInit = Blas.matmul (Tensor.conj (I.permute (qInit, [1, 0])), aScaled)
              val hArr = S.c128ToArr hInit
              val tArr = S.c128ToArr tInit
              val qArr = if wantQZ then S.c128ToArr qInit else RealArray.array (0, 0.0)
              val zArr = if wantQZ then S.mkEyeC128Arr n else RealArray.array (0, 0.0)

          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end

          fun rotLeft (r1, r2, cs, sn) =
            let
              val snC = C.cConj sn
              fun lp (arr, c) = if c >= n then () else
                let val x = getZ (arr, r1, c) and y = getZ (arr, r2, c)
                in setZ (arr, r1, c, C.cAdd (cScale (cs, x), C.cMul (sn, y)));
                   setZ (arr, r2, c, C.cSub (cScale (cs, y), C.cMul (snC, x)));
                   lp (arr, c + 1) end
              val () = lp (hArr, 0)
              val () = lp (tArr, 0)
            in
              if not wantQZ then ()
              else
                let fun lpQ r = if r >= n then () else
                      let val x = getZ (qArr, r, r1) and y = getZ (qArr, r, r2)
                      in setZ (qArr, r, r1, C.cAdd (cScale (cs, x), C.cMul (snC, y)));
                         setZ (qArr, r, r2, C.cSub (cScale (cs, y), C.cMul (sn, x)));
                         lpQ (r + 1) end
                in lpQ 0 end
            end

          fun rotRight (c1, c2, cs, sn) =
            (* Right rotation on cols (c1, c2) using G^H = [[cs, -conj sn], [sn, cs]]? Wait:
               Use same convention as cGivens: if cs * f + sn * g = r and -(conj sn)*f + cs * g = 0,
               putting 0 at col c2 against col c1:
               col'_1 = cs * col_1 + conj(sn) * col_2
               col'_2 = -sn * col_1 + cs * col_2!
               Wait: check! When we want to zero T[i, i-1] against T[i, i]:
               call rotRight(i, i-1, cs, sn) with (cs, sn) = cGivens(T[i, i], T[i, i-1]):
               col'_{i}   = cs * col_i + conj(sn) * col_{i-1}
               col'_{i-1} = -sn * col_i + cs * col_{i-1} -> wait: -sn*f + cs*g != 0 unless sn is real!
               Better: if col'_1 = cs * col_1 + sn * col_2 and col'_2 = -(conj sn)*col_1 + cs * col_2:
               Then at col'_2: -(conj sn)*f + cs*g = 0 when (cs, sn) = cGivens(f, g)!!
               Let's check unitarity of G = [[cs, -(conj sn)], [sn, cs]]:
               G * G^H: (0,0) = cs^2 + |sn|^2 = 1. (0,1) = cs*conj(sn) - conj(sn)*cs = 0! UNITARY!
               And Z_new = Z * G: col'_1 = cs * z_1 + sn * z_2, col'_2 = -(conj sn) * z_1 + cs * z_2! *)
            let
              val snC = C.cConj sn
              fun lp (arr, r) = if r >= n then () else
                let val x = getZ (arr, r, c1) and y = getZ (arr, r, c2)
                in setZ (arr, r, c1, C.cAdd (cScale (cs, x), C.cMul (sn, y)));
                   setZ (arr, r, c2, C.cSub (cScale (cs, y), C.cMul (snC, x)));
                   lp (arr, r + 1) end
              val () = lp (hArr, 0)
              val () = lp (tArr, 0)
            in
              if not wantQZ then ()
              else
                let fun lpZ r = if r >= n then () else
                      let val x = getZ (zArr, r, c1) and y = getZ (zArr, r, c2)
                      in setZ (zArr, r, c1, C.cAdd (cScale (cs, x), C.cMul (sn, y)));
                         setZ (zArr, r, c2, C.cSub (cScale (cs, y), C.cMul (snC, x)));
                         lpZ (r + 1) end
                in lpZ 0 end
            end

          (* Hessenberg-Triangular reduction *)
          fun hessTri () =
            let
              fun colJ j = if j >= n - 2 then () else
                let
                  fun rowI i = if i <= j + 1 then () else
                    let
                      val (csL, snL, rL) = cGivens (getZ (hArr, i - 1, j), getZ (hArr, i, j))
                      val () = rotLeft (i - 1, i, csL, snL)
                      val () = setZ (hArr, i - 1, j, rL)
                      val () = setZ (hArr, i, j, C.cZero ())
                      val (csR, snR, _) = cGivens (getZ (tArr, i, i), getZ (tArr, i, i - 1))
                      val () = rotRight (i, i - 1, csR, snR)
                      val () = setZ (tArr, i, i - 1, C.cZero ())
                    in
                      rowI (i - 1)
                    end
                in rowI (n - 1); colJ (j + 1) end
            in colJ 0 end
          val () = hessTri ()

          val normH = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (hArr, i))
          val normT = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (tArr, i))
          val tolH = machEps * normH
          val tolT = machEps * normT

          val alphaArr = Array.array (n, C.cZero ())
          val betaArr = Array.array (n, C.cZero ())

          fun record idx =
            (Array.update (alphaArr, idx, getZ (hArr, idx, idx));
             Array.update (betaArr, idx, getZ (tArr, idx, idx)))

          fun deflateZeroT (l : int, iHigh : int, k : int) =
            let
              fun pushUp j =
                if j <= l then ()
                else
                  let
                    val (csR, snR, _) = cGivens (getZ (tArr, j - 1, j), getZ (tArr, j - 1, j - 1))
                    val () = rotRight (j, j - 1, csR, snR)
                    val () = setZ (tArr, j - 1, j - 1, C.cZero ())
                    val () =
                      if j < iHigh then
                        let
                          val (csL, snL, _) = cGivens (getZ (hArr, j, j - 1), getZ (hArr, j + 1, j - 1))
                          val () = rotLeft (j, j + 1, csL, snL)
                          val () = setZ (hArr, j + 1, j - 1, C.cZero ())
                        in () end
                      else ()
                  in
                    pushUp (j - 1)
                  end
              val () = pushUp k
              val (csL, snL, _) = cGivens (getZ (hArr, l, l), getZ (hArr, l + 1, l))
              val () = rotLeft (l, l + 1, csL, snL)
              val () = setZ (hArr, l + 1, l, C.cZero ())
              val () = setZ (tArr, l, l, C.cZero ())
            in
              ()
            end

          fun qzLoop (iLow : int, iHigh : int, iter : int) =
            if iLow >= iHigh then
              if iLow = iHigh then record iLow else ()
            else
              let
                fun findLow i =
                  if i <= iLow then iLow
                  else
                    let val vAbs = C.cAbs (getZ (hArr, i, i - 1))
                    in
                      if not (Real.isFinite vAbs) then
                        TensorError.fail (TensorError.ConvergenceFailure, "qzComplex: non-finite intermediate value")
                      else if vAbs <= tolH then
                        (setZ (hArr, i, i - 1, C.cZero ()); i)
                      else findLow (i - 1)
                    end
                val l = findLow iHigh
              in
                if l = iHigh then (record iHigh; qzLoop (iLow, iHigh - 1, 0))
                else
                  let
                    fun findZeroT j =
                      if j > iHigh then NONE
                      else
                        let val tjAbs = C.cAbs (getZ (tArr, j, j))
                        in
                          if not (Real.isFinite tjAbs) then
                            TensorError.fail (TensorError.ConvergenceFailure, "qzComplex: non-finite T diagonal")
                          else if tjAbs <= tolT then SOME j
                          else findZeroT (j + 1)
                        end
                  in
                    case findZeroT l of
                      SOME kZero =>
                        if kZero = iHigh then
                          let
                            val () = setZ (tArr, iHigh, iHigh, C.cZero ())
                            val (csR, snR, _) = cGivens (getZ (hArr, iHigh, iHigh), getZ (hArr, iHigh, iHigh - 1))
                            val () = rotRight (iHigh, iHigh - 1, csR, snR)
                            val () = setZ (hArr, iHigh, iHigh - 1, C.cZero ())
                            val () = setZ (tArr, iHigh, iHigh, C.cZero ())
                          in
                            record iHigh; qzLoop (iLow, iHigh - 1, 0)
                          end
                        else
                          (setZ (tArr, kZero, kZero, C.cZero ());
                           deflateZeroT (l, iHigh, kZero);
                           record l;
                           qzLoop (l + 1, iHigh, 0);
                           if l > iLow then qzLoop (iLow, l - 1, 0) else ())
                    | NONE =>
                        if iter >= 80 * n then
                          TensorError.fail (TensorError.ConvergenceFailure, "qzComplex: QZ iteration did not converge")
                        else
                          let
                            val m = iHigh
                            val mu =
                              if iter > 0 andalso (iter mod 10 = 0) then
                                let val s = C.cAbs (getZ (hArr, m, m - 1)) + (if m - 1 > l then C.cAbs (getZ (hArr, m - 1, m - 2)) else 0.0)
                                in C.cAdd (C.cDiv (getZ (hArr, m, m), getZ (tArr, m, m)), {re = 0.75 * s, im = ~0.4375 * s}) end
                              else
                                let
                                  val t11 = getZ (tArr, m - 1, m - 1) and t12 = getZ (tArr, m - 1, m) and t22 = getZ (tArr, m, m)
                                  val m11 = C.cDiv (getZ (hArr, m - 1, m - 1), t11)
                                  val m21 = C.cDiv (getZ (hArr, m, m - 1), t11)
                                  val m12 = C.cDiv (C.cSub (getZ (hArr, m - 1, m), C.cMul (m11, t12)), t22)
                                  val m22 = C.cDiv (C.cSub (getZ (hArr, m, m), C.cMul (m21, t12)), t22)
                                  val hTr = cScale (0.5, C.cAdd (m11, m22))
                                  val df = cScale (0.5, C.cSub (m11, m22))
                                  val disc = cSqrt (C.cAdd (C.cMul (df, df), C.cMul (m12, m21)))
                                  val l1 = C.cAdd (hTr, disc) and l2 = C.cSub (hTr, disc)
                                in
                                  if C.cAbs (C.cSub (l1, m22)) <= C.cAbs (C.cSub (l2, m22)) then l1 else l2
                                end

                            fun chase i =
                              if i >= iHigh then ()
                              else
                                let
                                  val (f, g) =
                                    if i = l then
                                      (C.cSub (getZ (hArr, l, l), C.cMul (mu, getZ (tArr, l, l))), getZ (hArr, l + 1, l))
                                    else
                                      (getZ (hArr, i, i - 1), getZ (hArr, i + 1, i - 1))
                                  val (csL, snL, _) = cGivens (f, g)
                                  val () = rotLeft (i, i + 1, csL, snL)
                                  val () = if i > l then setZ (hArr, i + 1, i - 1, C.cZero ()) else ()
                                  val (csR, snR, _) = cGivens (getZ (tArr, i + 1, i + 1), getZ (tArr, i + 1, i))
                                  val () = rotRight (i + 1, i, csR, snR)
                                  val () = setZ (tArr, i + 1, i, C.cZero ())
                                in
                                  chase (i + 1)
                                end
                            val () = chase l
                          in
                            qzLoop (iLow, iHigh, iter + 1)
                          end
                  end
              end
          val () = qzLoop (0, n - 1, 0)
          fun clean r = if r >= n then () else
            let fun cl c = if c >= r then () else (setZ (hArr, r, c, C.cZero ()); setZ (tArr, r, c, C.cZero ()); cl (c + 1))
            in cl 0; clean (r + 1) end
          val () = clean 1
          val () =
            if Real.== (scaleA, 1.0) then ()
            else
              let
                fun scH i = if i >= 2 * n * n then () else (RealArray.update (hArr, i, RealArray.sub (hArr, i) * scaleA); scH (i + 1))
                fun scAl i = if i >= n then () else (Array.update (alphaArr, i, cScale (scaleA, Array.sub (alphaArr, i))); scAl (i + 1))
              in scH 0; scAl 0 end
          val () =
            if Real.== (scaleB, 1.0) then ()
            else
              let
                fun scT i = if i >= 2 * n * n then () else (RealArray.update (tArr, i, RealArray.sub (tArr, i) * scaleB); scT (i + 1))
                fun scBe i = if i >= n then () else (Array.update (betaArr, i, cScale (scaleB, Array.sub (betaArr, i))); scBe (i + 1))
              in scT 0; scBe 0 end
            in
              {aa = S.c128ArrToTensor (n, n, hArr),
               bb = S.c128ArrToTensor (n, n, tArr),
               q = if wantQZ then S.c128ArrToTensor (n, n, qArr) else Tensor.zeros TensorDtype.c128 [0, 0],
               z = if wantQZ then S.c128ArrToTensor (n, n, zArr) else Tensor.zeros TensorDtype.c128 [0, 0],
               alpha = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (alphaArr, i) | _ => C.cZero ()),
               beta = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (betaArr, i) | _ => C.cZero ())}
            end
        end
    end

  (* ---- Generalized Eigenvectors (tgevc) ---- *)

  fun eigGenReal2DF64 (a : Tensor.f64, b : Tensor.f64)
    : {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option} =
    let
      val n = I.dim (a, 0)
      val bk = C.currentBackend ()
    in
      case (n >= #minDim bk, #dggev bk) of
        (true, SOME cb) => cb (a, b)
      | _ =>
          if n = 0 then
            {alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.f64 [0],
             rightVectors = Tensor.zeros TensorDtype.c128 [0, 0],
             leftVectors = SOME (Tensor.zeros TensorDtype.c128 [0, 0])}
          else
            let
              val {aa, bb, q, z, alpha, beta} = qzReal2DF64 (true, a, b)
              val s = S.f64ToArr aa
              val t = S.f64ToArr bb
              val scaleS = S.scaleDownF64Arr (n * n, s)
              val scaleT = S.scaleDownF64Arr (n * n, t)
              val qArr = S.f64ToArr q
              val zArr = S.f64ToArr z
              val rOut = RealArray.array (2 * n * n, 0.0)
              val lOut = RealArray.array (2 * n * n, 0.0)
              fun setV (arr, r, c, {re, im} : TensorDtype.complex128) =
                let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
              val normS0 = S.scaledF64Norm (n * n, fn i => RealArray.sub (s, i))
              val normT0 = S.scaledF64Norm (n * n, fn i => RealArray.sub (t, i))
              val smin = Real.max (1.0e~300, machEps * (normS0 + normT0) * 1.0e~2)

              fun scalePair (al : TensorDtype.complex128, be : real) : TensorDtype.complex128 * real =
                let
                  val al1 = if scaleS > 0.0 then cScale (1.0 / scaleS, al) else C.cZero ()
                  val be1 = if scaleT > 0.0 then be / scaleT else 0.0
                  val abNorm = C.cHypot (C.cAbs al1, be1)
                in
                  if abNorm > 0.0 then (cScale (1.0 / abNorm, al1), be1 / abNorm)
                  else (C.cZero (), 0.0)
                end

              fun rightEig (jEnd, al : TensorDtype.complex128, be : real, isPair : bool) =
                let
                  val y = Array.array (n, C.cZero ())
                  val () =
                    if isPair then
                      let
                        val m00 = C.cSub (cScale (be, {re = RealArray.sub (s, (jEnd - 1) * n + (jEnd - 1)), im = 0.0}),
                                          cScale (RealArray.sub (t, (jEnd - 1) * n + (jEnd - 1)), al))
                        val m01 = C.cSub (cScale (be, {re = RealArray.sub (s, (jEnd - 1) * n + jEnd), im = 0.0}),
                                          cScale (RealArray.sub (t, (jEnd - 1) * n + jEnd), al))
                        val m10 = cScale (be, {re = RealArray.sub (s, jEnd * n + (jEnd - 1)), im = 0.0})
                        val m11 = C.cSub (cScale (be, {re = RealArray.sub (s, jEnd * n + jEnd), im = 0.0}),
                                          cScale (RealArray.sub (t, jEnd * n + jEnd), al))
                      in
                        if C.cAbs m01 >= C.cAbs m10 then
                          (Array.update (y, jEnd - 1, m01); Array.update (y, jEnd, C.cNeg m00))
                        else
                          (Array.update (y, jEnd, m10); Array.update (y, jEnd - 1, C.cNeg m11))
                      end
                    else Array.update (y, jEnd, C.cOne ())
                  val startRow = if isPair then jEnd - 2 else jEnd - 1
                  fun up i =
                    if i < 0 then ()
                    else if i > 0 andalso Real.abs (RealArray.sub (s, i * n + (i - 1))) > 0.0 then
                      let
                        fun rhs (r, c, acc) = if c > jEnd then acc else
                          let val coef = C.cSub (cScale (be, {re = RealArray.sub (s, r * n + c), im = 0.0}),
                                                 cScale (RealArray.sub (t, r * n + c), al))
                          in rhs (r, c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (y, c)))) end
                        val r0 = C.cNeg (rhs (i - 1, i + 1, C.cZero ()))
                        val r1 = C.cNeg (rhs (i, i + 1, C.cZero ()))
                        val m00 = C.cSub (cScale (be, {re = RealArray.sub (s, (i - 1) * n + (i - 1)), im = 0.0}), cScale (RealArray.sub (t, (i - 1) * n + (i - 1)), al))
                        val m01 = C.cSub (cScale (be, {re = RealArray.sub (s, (i - 1) * n + i), im = 0.0}), cScale (RealArray.sub (t, (i - 1) * n + i), al))
                        val m10 = cScale (be, {re = RealArray.sub (s, i * n + (i - 1)), im = 0.0})
                        val m11 = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + i), im = 0.0}), cScale (RealArray.sub (t, i * n + i), al))
                        val (yi0, yi1) = solve2x2ComplexScaled (m00, m01, m10, m11, r0, r1, smin)
                      in
                        Array.update (y, i - 1, yi0);
                        Array.update (y, i, yi1);
                        up (i - 2)
                      end
                    else
                      let
                        fun rhs (c, acc) = if c > jEnd then acc else
                          let val coef = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + c), im = 0.0}),
                                                 cScale (RealArray.sub (t, i * n + c), al))
                          in rhs (c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (y, c)))) end
                        val r0 = C.cNeg (rhs (i + 1, C.cZero ()))
                        val diag = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + i), im = 0.0}),
                                           cScale (RealArray.sub (t, i * n + i), al))
                        val sd = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                      in
                        Array.update (y, i, C.cDiv (r0, sd));
                        up (i - 1)
                      end
                  val () = up startRow
                  val () = scaleDownComplexVec (jEnd + 1, y)
                  val vec = Array.tabulate (n, fn r =>
                    let fun dot (k, acc) = if k > jEnd then acc else dot (k + 1, C.cAdd (acc, cScale (RealArray.sub (zArr, r * n + k), Array.sub (y, k))))
                    in dot (0, C.cZero ()) end)
                  val () = normalizeComplexCol (n, vec)
                in vec end

              fun leftEig (jStart, al : TensorDtype.complex128, be : real, isPair : bool) =
                let
                  val w = Array.array (n, C.cZero ())
                  val alC = C.cConj al
                  val () =
                    if isPair then
                      let
                        val m00 = C.cSub (cScale (be, {re = RealArray.sub (s, jStart * n + jStart), im = 0.0}),
                                          cScale (RealArray.sub (t, jStart * n + jStart), alC))
                        val m01 = cScale (be, {re = RealArray.sub (s, (jStart + 1) * n + jStart), im = 0.0})
                        val m10 = C.cSub (cScale (be, {re = RealArray.sub (s, jStart * n + (jStart + 1)), im = 0.0}),
                                          cScale (RealArray.sub (t, jStart * n + (jStart + 1)), alC))
                        val m11 = C.cSub (cScale (be, {re = RealArray.sub (s, (jStart + 1) * n + (jStart + 1)), im = 0.0}),
                                          cScale (RealArray.sub (t, (jStart + 1) * n + (jStart + 1)), alC))
                      in
                        if C.cAbs m01 >= C.cAbs m10 then
                          (Array.update (w, jStart, m01); Array.update (w, jStart + 1, C.cNeg m00))
                        else
                          (Array.update (w, jStart + 1, m10); Array.update (w, jStart, C.cNeg m11))
                      end
                    else Array.update (w, jStart, C.cOne ())
                  val startRow = if isPair then jStart + 2 else jStart + 1
                  fun dn i =
                    if i >= n then ()
                    else if i + 1 < n andalso Real.abs (RealArray.sub (s, (i + 1) * n + i)) > 0.0 then
                      let
                        fun rhs (r, c, acc) = if c >= i then acc else
                          let val coef = C.cSub (cScale (be, {re = RealArray.sub (s, c * n + r), im = 0.0}),
                                                 cScale (RealArray.sub (t, c * n + r), alC))
                          in rhs (r, c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (w, c)))) end
                        val r0 = C.cNeg (rhs (i, jStart, C.cZero ()))
                        val r1 = C.cNeg (rhs (i + 1, jStart, C.cZero ()))
                        val m00 = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + i), im = 0.0}), cScale (RealArray.sub (t, i * n + i), alC))
                        val m01 = cScale (be, {re = RealArray.sub (s, (i + 1) * n + i), im = 0.0})
                        val m10 = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + (i + 1)), im = 0.0}), cScale (RealArray.sub (t, i * n + (i + 1)), alC))
                        val m11 = C.cSub (cScale (be, {re = RealArray.sub (s, (i + 1) * n + (i + 1)), im = 0.0}), cScale (RealArray.sub (t, (i + 1) * n + (i + 1)), alC))
                        val (wi0, wi1) = solve2x2ComplexScaled (m00, m01, m10, m11, r0, r1, smin)
                      in
                        Array.update (w, i, wi0);
                        Array.update (w, i + 1, wi1);
                        dn (i + 2)
                      end
                    else
                      let
                        fun rhs (c, acc) = if c >= i then acc else
                          let val coef = C.cSub (cScale (be, {re = RealArray.sub (s, c * n + i), im = 0.0}),
                                                 cScale (RealArray.sub (t, c * n + i), alC))
                          in rhs (c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (w, c)))) end
                        val r0 = C.cNeg (rhs (jStart, C.cZero ()))
                        val diag = C.cSub (cScale (be, {re = RealArray.sub (s, i * n + i), im = 0.0}),
                                           cScale (RealArray.sub (t, i * n + i), alC))
                        val sd = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                      in
                        Array.update (w, i, C.cDiv (r0, sd));
                        dn (i + 1)
                      end
                  val () = dn startRow
                  val () = scaleDownComplexVec (n, w)
                  val vec = Array.tabulate (n, fn r =>
                    let fun dot (k, acc) = if k >= n then acc else dot (k + 1, C.cAdd (acc, cScale (RealArray.sub (qArr, r * n + k), Array.sub (w, k))))
                    in dot (jStart, C.cZero ()) end)
                  val () = normalizeComplexCol (n, vec)
                in vec end

              fun loop j =
                if j >= n then ()
                else
                  let
                    val (al0, be0) = scalePair (Tensor.get (alpha, [j]), Tensor.get (beta, [j]))
                    val isPair = j + 1 < n andalso Real.abs (RealArray.sub (s, (j + 1) * n + j)) > 0.0
                  in
                    if isPair then
                      let
                        val vr = rightEig (j + 1, al0, be0, true)
                        val vl = leftEig (j, al0, be0, true)
                        fun wr r = if r >= n then () else
                          (setV (rOut, r, j, Array.sub (vr, r)); setV (rOut, r, j + 1, C.cConj (Array.sub (vr, r)));
                           setV (lOut, r, j, Array.sub (vl, r)); setV (lOut, r, j + 1, C.cConj (Array.sub (vl, r)));
                           wr (r + 1))
                      in wr 0; loop (j + 2) end
                    else
                      let
                        val vr = rightEig (j, al0, be0, false)
                        val vl = leftEig (j, al0, be0, false)
                        fun wr r = if r >= n then () else
                          (setV (rOut, r, j, Array.sub (vr, r));
                           setV (lOut, r, j, Array.sub (vl, r));
                           wr (r + 1))
                      in wr 0; loop (j + 1) end
                  end
              val () = loop 0
            in
              {alpha = alpha, beta = beta,
               rightVectors = S.c128ArrToTensor (n, n, rOut),
               leftVectors = SOME (S.c128ArrToTensor (n, n, lOut))}
            end
    end

  fun eigGenComplex2DC128 (a : Tensor.c128, b : Tensor.c128)
    : {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option} =
    let
      val n = I.dim (a, 0)
    in
      if n = 0 then
        {alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.c128 [0],
         rightVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         leftVectors = SOME (Tensor.zeros TensorDtype.c128 [0, 0])}
      else
        let
          val {aa, bb, q, z, alpha, beta} = qzComplex2DC128 (true, a, b)
          val s = S.c128ToArr aa
          val t = S.c128ToArr bb
          val scaleS = S.scaleDownC128Arr (n * n, s)
          val scaleT = S.scaleDownC128Arr (n * n, t)
          val qArr = S.c128ToArr q
          val zArr = S.c128ToArr z
          val rOut = RealArray.array (2 * n * n, 0.0)
          val lOut = RealArray.array (2 * n * n, 0.0)
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
          val normS0 = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (s, i))
          val normT0 = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (t, i))
          val smin = Real.max (1.0e~300, machEps * (normS0 + normT0) * 1.0e~2)

          fun scalePair (al : TensorDtype.complex128, be : TensorDtype.complex128)
            : TensorDtype.complex128 * TensorDtype.complex128 =
            let
              val al1 = if scaleS > 0.0 then cScale (1.0 / scaleS, al) else C.cZero ()
              val be1 = if scaleT > 0.0 then cScale (1.0 / scaleT, be) else C.cZero ()
              val abNorm = C.cHypot (C.cAbs al1, C.cAbs be1)
            in
              if abNorm > 0.0 then (cScale (1.0 / abNorm, al1), cScale (1.0 / abNorm, be1))
              else (C.cZero (), C.cZero ())
            end

          fun loop j =
            if j >= n then ()
            else
              let
                val (al, be) = scalePair (Tensor.get (alpha, [j]), Tensor.get (beta, [j]))
                val y = Array.array (n, C.cZero ())
                val () = Array.update (y, j, C.cOne ())
                fun up i = if i < 0 then () else
                  let
                    fun rhs (c, acc) = if c > j then acc else
                      let val coef = C.cSub (C.cMul (be, getZ (s, i, c)), C.cMul (al, getZ (t, i, c)))
                      in rhs (c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (y, c)))) end
                    val r0 = C.cNeg (rhs (i + 1, C.cZero ()))
                    val diag = C.cSub (C.cMul (be, getZ (s, i, i)), C.cMul (al, getZ (t, i, i)))
                    val sd = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                  in Array.update (y, i, C.cDiv (r0, sd)); up (i - 1) end
                val () = up (j - 1)
                val () = scaleDownComplexVec (j + 1, y)
                val vr = Array.tabulate (n, fn r =>
                  let fun dot (k, acc) = if k > j then acc else dot (k + 1, C.cAdd (acc, C.cMul (getZ (zArr, r, k), Array.sub (y, k))))
                  in dot (0, C.cZero ()) end)
                val () = normalizeComplexCol (n, vr)

                val w = Array.array (n, C.cZero ())
                val () = Array.update (w, j, C.cOne ())
                val alC = C.cConj al and beC = C.cConj be
                fun dn i = if i >= n then () else
                  let
                    fun rhs (c, acc) = if c >= i then acc else
                      let val coef = C.cSub (C.cMul (beC, C.cConj (getZ (s, c, i))), C.cMul (alC, C.cConj (getZ (t, c, i))))
                      in rhs (c + 1, C.cAdd (acc, C.cMul (coef, Array.sub (w, c)))) end
                    val r0 = C.cNeg (rhs (j, C.cZero ()))
                    val diag = C.cSub (C.cMul (beC, C.cConj (getZ (s, i, i))), C.cMul (alC, C.cConj (getZ (t, i, i))))
                    val sd = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                  in Array.update (w, i, C.cDiv (r0, sd)); dn (i + 1) end
                val () = dn (j + 1)
                val () = scaleDownComplexVec (n, w)
                val vl = Array.tabulate (n, fn r =>
                  let fun dot (k, acc) = if k >= n then acc else dot (k + 1, C.cAdd (acc, C.cMul (getZ (qArr, r, k), Array.sub (w, k))))
                  in dot (j, C.cZero ()) end)
                val () = normalizeComplexCol (n, vl)

                fun wr r = if r >= n then () else
                  (setZ (rOut, r, j, Array.sub (vr, r)); setZ (lOut, r, j, Array.sub (vl, r)); wr (r + 1))
              in wr 0; loop (j + 1) end
          val () = loop 0
        in
          {alpha = alpha, beta = beta,
           rightVectors = S.c128ArrToTensor (n, n, rOut),
           leftVectors = SOME (S.c128ArrToTensor (n, n, lOut))}
        end
    end

  (* ====================================================================== *)
  (* Pillar 2 (P2.M3b): Ordered Real/Complex Schur (trsen), Ordered Real &  *)
  (* Complex QZ (tgsen), Left+Right EVD (eigBoth), Eigenvalue Condition     *)
  (* Numbers (trsna), and Quadratic/Polynomial Eigenvalue Problems (qep/pep)*)
  (* ====================================================================== *)

  (* Small real dense linear solver with complete pivoting (for 1..8 dim Sylvester/gen-Sylvester) *)
  fun solveSmallComplete (dim : int, aIn : RealArray.array, bIn : RealArray.array)
    : RealArray.array * real =
    let
      val a = RealArray.tabulate (dim * dim, fn i => RealArray.sub (aIn, i))
      val b = RealArray.tabulate (dim, fn i => RealArray.sub (bIn, i))
      val colPerm = Array.tabulate (dim, fn i => i)
      fun getA (r, c) = RealArray.sub (a, r * dim + c)
      fun setA (r, c, v) = RealArray.update (a, r * dim + c, v)
      val normA =
        let fun lp (i, mx) = if i >= dim * dim then mx else lp (i + 1, Real.max (mx, Real.abs (RealArray.sub (a, i))))
        in lp (0, 0.0) end
      val smin = Real.max (FloatConst.safeMin, machEps * normA)

      fun elim k =
        if k >= dim then ()
        else
          let
            fun findPiv (r, c, br, bc, bv) =
              if r >= dim then (br, bc, bv)
              else if c >= dim then findPiv (r + 1, k, br, bc, bv)
              else
                let val v = Real.abs (getA (r, c))
                in if v > bv then findPiv (r, c + 1, r, c, v) else findPiv (r, c + 1, br, bc, bv) end
            val (pr, pc, pv) = findPiv (k, k, k, k, ~1.0)
            val () =
              if pr <> k then
                let
                  fun swC j = if j >= dim then () else
                    let val t = getA (k, j) in setA (k, j, getA (pr, j)); setA (pr, j, t); swC (j + 1) end
                  val tb = RealArray.sub (b, k)
                in swC 0; RealArray.update (b, k, RealArray.sub (b, pr)); RealArray.update (b, pr, tb) end
              else ()
            val () =
              if pc <> k then
                let
                  fun swR i = if i >= dim then () else
                    let val t = getA (i, k) in setA (i, k, getA (i, pc)); setA (i, pc, t); swR (i + 1) end
                  val tp = Array.sub (colPerm, k)
                in swR 0; Array.update (colPerm, k, Array.sub (colPerm, pc)); Array.update (colPerm, pc, tp) end
              else ()
            val piv = getA (k, k)
            val safePiv = if Real.abs piv < smin then (if piv >= 0.0 then smin else ~smin) else piv
            val () = setA (k, k, safePiv)
            fun elimR i = if i >= dim then () else
              let
                val mult = getA (i, k) / safePiv
                fun elimC j = if j >= dim then () else (setA (i, j, getA (i, j) - mult * getA (k, j)); elimC (j + 1))
              in elimC (k + 1); RealArray.update (b, i, RealArray.sub (b, i) - mult * RealArray.sub (b, k)); elimR (i + 1) end
          in
            if pv > 0.0 then elimR (k + 1) else ();
            elim (k + 1)
          end
      val () = elim 0

      val xPerm = RealArray.array (dim, 0.0)
      val scaleRef = ref 1.0
      fun bwd k =
        if k < 0 then ()
        else
          let
            fun dot (j, acc) = if j >= dim then acc else dot (j + 1, acc + getA (k, j) * RealArray.sub (xPerm, j))
            val rhs = RealArray.sub (b, k) - dot (k + 1, 0.0)
            val d = getA (k, k)
            val safeD = if Real.abs d < smin then (if d >= 0.0 then smin else ~smin) else d
            val () =
              if Real.abs rhs > 1.0e10 * Real.abs safeD andalso Real.abs rhs > 0.0 then
                let
                  val sc = Real.abs safeD / Real.abs rhs
                  fun scArr i = if i >= dim then () else
                    (RealArray.update (b, i, RealArray.sub (b, i) * sc);
                     RealArray.update (xPerm, i, RealArray.sub (xPerm, i) * sc);
                     scArr (i + 1))
                in scArr 0; scaleRef := !scaleRef * sc end
              else ()
            val rhs2 = RealArray.sub (b, k) - dot (k + 1, 0.0)
          in
            RealArray.update (xPerm, k, rhs2 / safeD);
            bwd (k - 1)
          end
      val () = bwd (dim - 1)
      val xOut = RealArray.array (dim, 0.0)
      val () =
        let fun unp i = if i >= dim then () else (RealArray.update (xOut, Array.sub (colPerm, i), RealArray.sub (xPerm, i)); unp (i + 1))
        in unp 0 end
    in
      (xOut, !scaleRef)
    end

  (* Extract eigenvalues of real quasi-triangular Schur matrix T (n x n) *)
  fun eigsOfRealSchur (n : int, t : RealArray.array) : TensorDtype.complex128 array =
    let
      val vals = Array.array (n, C.cZero ())
      fun lp i =
        if i >= n then ()
        else if i + 1 < n andalso Real.abs (RealArray.sub (t, (i + 1) * n + i)) > 0.0 then
          let
            val a = RealArray.sub (t, i * n + i)
            val b = RealArray.sub (t, i * n + (i + 1))
            val c = RealArray.sub (t, (i + 1) * n + i)
            val d = RealArray.sub (t, (i + 1) * n + (i + 1))
            val r = dlanv2 (a, b, c, d)
          in
            Array.update (vals, i, {re = #wr1 r, im = #wi1 r});
            Array.update (vals, i + 1, {re = #wr2 r, im = #wi2 r});
            lp (i + 2)
          end
        else
          (Array.update (vals, i, {re = RealArray.sub (t, i * n + i), im = 0.0});
           lp (i + 1))
    in lp 0; vals end

  (* Solve triangular real Sylvester equation T11 * X - X * T22 = C (where T11 is m1 x m1, T22 is m2 x m2 real Schur) *)
  fun solveRealSchurSylvester (m1 : int, t11 : RealArray.array, m2 : int, t22 : RealArray.array,
                               cIn : RealArray.array) : RealArray.array =
    let
      val x = RealArray.tabulate (m1 * m2, fn i => RealArray.sub (cIn, i))
      fun getT1 (r, c) = RealArray.sub (t11, r * m1 + c)
      fun getT2 (r, c) = RealArray.sub (t22, r * m2 + c)
      fun getX (r, c) = RealArray.sub (x, r * m2 + c)
      fun setX (r, c, v) = RealArray.update (x, r * m2 + c, v)

      (* Partition T11 and T22 into 1x1 / 2x2 diagonal blocks *)
      fun blocksOf (m, getT) =
        let
          fun lp (i, acc) =
            if i >= m then List.rev acc
            else if i + 1 < m andalso Real.abs (getT (i + 1, i)) > 0.0 then lp (i + 2, (i, 2) :: acc)
            else lp (i + 1, (i, 1) :: acc)
        in lp (0, []) end
      val b1 = List.rev (blocksOf (m1, getT1)) (* bottom to top *)
      val b2 = blocksOf (m2, getT2) (* left to right *)

      val () =
        List.app (fn (l0, n2) =>
          List.app (fn (k0, n1) =>
            let
              (* RHS_kl = C_kl - sum_{p > k0+n1-1} T11[k, p] X[p, l] + sum_{q < l0} X[k, q] T22[q, l] *)
              val dim = n1 * n2
              val mat = RealArray.array (dim * dim, 0.0)
              val rhs = RealArray.array (dim, 0.0)
              fun idx (r, c) = r * n2 + c
              fun fillR r = if r >= n1 then () else
                let
                  fun fillC c = if c >= n2 then () else
                    let
                      fun sum1 (p, acc) = if p >= m1 then acc else sum1 (p + 1, acc + getT1 (k0 + r, p) * getX (p, l0 + c))
                      fun sum2 (q, acc) = if q >= l0 then acc else sum2 (q + 1, acc + getX (k0 + r, q) * getT2 (q, l0 + c))
                      val rv = getX (k0 + r, l0 + c) - sum1 (k0 + n1, 0.0) + sum2 (0, 0.0)
                      val () = RealArray.update (rhs, idx (r, c), rv)
                      val rowI = idx (r, c)
                      fun addT1 p = if p >= n1 then () else
                        (RealArray.update (mat, rowI * dim + idx (p, c),
                           RealArray.sub (mat, rowI * dim + idx (p, c)) + getT1 (k0 + r, k0 + p));
                         addT1 (p + 1))
                      fun subT2 q = if q >= n2 then () else
                        (RealArray.update (mat, rowI * dim + idx (r, q),
                           RealArray.sub (mat, rowI * dim + idx (r, q)) - getT2 (l0 + q, l0 + c));
                         subT2 (q + 1))
                    in addT1 0; subT2 0; fillC (c + 1) end
                in fillC 0; fillR (r + 1) end
              val () = fillR 0
              val (sol, sc) = solveSmallComplete (dim, mat, rhs)
              val invSc = if Real.== (sc, 0.0) then 1.0 else 1.0 / sc
              fun wrR r = if r >= n1 then () else
                let fun wrC c = if c >= n2 then () else
                      (setX (k0 + r, l0 + c, RealArray.sub (sol, idx (r, c)) * invSc); wrC (c + 1))
                in wrC 0; wrR (r + 1) end
            in wrR 0 end) b1) b2
    in
      x
    end

  (* Bai-Demmel direct block swap (`dlaexc`) on real Schur form (T, Z) at index j1 with sizes n1, n2 in {1, 2} *)
  fun swapRealSchurBlocks (n : int, t : RealArray.array, z : RealArray.array, j1 : int, n1 : int, n2 : int) : unit =
    let
      val nd = n1 + n2
      fun getT (r, c) = RealArray.sub (t, r * n + c)
      fun setT (r, c, v) = RealArray.update (t, r * n + c, v)
      val dArr = RealArray.tabulate (nd * nd, fn idx =>
        let val r = idx div nd val c = idx mod nd in getT (j1 + r, j1 + c) end)
      fun getD (r, c) = RealArray.sub (dArr, r * nd + c)
      (* Solve T11 * X - X * T22 = -T12 of size (n1 * n2) *)
      val dim = n1 * n2
      val sys = RealArray.array (dim * dim, 0.0)
      val rhs = RealArray.array (dim, 0.0)
      fun idx (r, c) = r * n2 + c
      val () =
        let
          fun lpR r = if r >= n1 then () else
            let fun lpC c = if c >= n2 then () else
                  let
                    val rowI = idx (r, c)
                    val () = RealArray.update (rhs, rowI, ~(getD (r, n1 + c)))
                    fun add1 p = if p >= n1 then () else
                      (RealArray.update (sys, rowI * dim + idx (p, c),
                         RealArray.sub (sys, rowI * dim + idx (p, c)) + getD (r, p)); add1 (p + 1))
                    fun sub2 q = if q >= n2 then () else
                      (RealArray.update (sys, rowI * dim + idx (r, q),
                         RealArray.sub (sys, rowI * dim + idx (r, q)) - getD (n1 + q, n1 + c)); sub2 (q + 1))
                  in add1 0; sub2 0; lpC (c + 1) end
            in lpC 0; lpR (r + 1) end
        in lpR 0 end
      val (xSol, sc) = solveSmallComplete (dim, sys, rhs)
      (* Form W = [X; sc * I_{n2}] (nd x n2) and compute complete QR -> Q_loc (nd x nd) *)
      val wTen = Tensor.tabulate TensorDtype.f64 ([nd, n2], fn [r, c] =>
        if r < n1 then RealArray.sub (xSol, idx (r, c))
        else if r - n1 = c then sc else 0.0 | _ => 0.0)
      val {q = qLoc0, ...} = C.qr2DF64 (C.QrComplete, wTen)
      val qLoc = S.f64ToArr qLoc0
      val dTen = S.f64ArrToTensor (nd, nd, dArr)
      val dRot = S.f64ToArr (Blas.matmul (Blas.matmul (I.permute (qLoc0, [1, 0]), dTen), qLoc0))
      (* Standardize any 2x2 diagonal block in dRot and fold rotation into qLoc *)
      fun stdBlock (off : int) =
        let
          val a = RealArray.sub (dRot, off * nd + off)
          val b = RealArray.sub (dRot, off * nd + (off + 1))
          val c = RealArray.sub (dRot, (off + 1) * nd + off)
          val d = RealArray.sub (dRot, (off + 1) * nd + (off + 1))
          val {a = a', b = b', c = c', d = d', cs, sn, ...} = dlanv2 (a, b, c, d)
          (* Apply G = [[cs, -sn], [sn, cs]] to cols (off, off+1) of qLoc *)
          fun updQ r = if r >= nd then () else
            let
              val q0 = RealArray.sub (qLoc, r * nd + off)
              val q1 = RealArray.sub (qLoc, r * nd + (off + 1))
            in
              RealArray.update (qLoc, r * nd + off, cs * q0 + sn * q1);
              RealArray.update (qLoc, r * nd + (off + 1), ~sn * q0 + cs * q1);
              updQ (r + 1)
            end
          val _ = (a', b', c', d')
        in updQ 0 end
      val () = if n2 = 2 then stdBlock 0 else ()
      val () = if n1 = 2 then stdBlock n2 else ()
      val qTen = S.f64ArrToTensor (nd, nd, qLoc)
      val qT = I.permute (qTen, [1, 0])
      (* Apply Q_loc^T from left on rows j1..j1+nd-1, cols j1..n-1 of T *)
      val colsRight = n - j1
      val tRowSlice = Tensor.tabulate TensorDtype.f64 ([nd, colsRight], fn [r, c] => getT (j1 + r, j1 + c) | _ => 0.0)
      val tRowUpd = Blas.matmul (qT, tRowSlice)
      val () =
        let fun wrR r = if r >= nd then () else
              let fun wrC c = if c >= colsRight then () else (setT (j1 + r, j1 + c, Tensor.get (tRowUpd, [r, c])); wrC (c + 1))
              in wrC 0; wrR (r + 1) end
        in wrR 0 end
      (* Apply Q_loc from right on rows 0..j1+nd-1, cols j1..j1+nd-1 of T *)
      val rowsTop = j1 + nd
      val tColSlice = Tensor.tabulate TensorDtype.f64 ([rowsTop, nd], fn [r, c] => getT (r, j1 + c) | _ => 0.0)
      val tColUpd = Blas.matmul (tColSlice, qTen)
      val () =
        let fun wrR r = if r >= rowsTop then () else
              let fun wrC c = if c >= nd then () else (setT (r, j1 + c, Tensor.get (tColUpd, [r, c])); wrC (c + 1))
              in wrC 0; wrR (r + 1) end
        in wrR 0 end
      (* Clean strict sub-blocks *)
      val () =
        let
          fun zR r = if r >= nd then () else
            let fun zC c = if c >= n2 then () else (setT (j1 + r, j1 + c, 0.0); zC (c + 1))
            in zC 0; zR (r + 1) end
        in zR n2 end
      val () =
        if n2 = 2 andalso Real.abs (getT (j1 + 1, j1)) <= machEps * (Real.abs (getT (j1, j1)) + Real.abs (getT (j1 + 1, j1 + 1))) then
          setT (j1 + 1, j1, 0.0)
        else ()
      val () =
        if n1 = 2 andalso Real.abs (getT (j1 + n2 + 1, j1 + n2)) <= machEps * (Real.abs (getT (j1 + n2, j1 + n2)) + Real.abs (getT (j1 + n2 + 1, j1 + n2 + 1))) then
          setT (j1 + n2 + 1, j1 + n2, 0.0)
        else ()
      (* Apply Q_loc from right on cols j1..j1+nd-1 of Z *)
      val zSlice = Tensor.tabulate TensorDtype.f64 ([n, nd], fn [r, c] => RealArray.sub (z, r * n + j1 + c) | _ => 0.0)
      val zUpd = Blas.matmul (zSlice, qTen)
      val () =
        let fun wrR r = if r >= n then () else
              let fun wrC c = if c >= nd then () else (RealArray.update (z, r * n + j1 + c, Tensor.get (zUpd, [r, c])); wrC (c + 1))
              in wrC 0; wrR (r + 1) end
        in wrR 0 end
    in
      ()
    end

  fun trsenReal2DF64 (tIn : Tensor.f64, zIn : Tensor.f64, select : TensorDtype.complex128 -> bool)
    : {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real} =
    let
      val () = C.checkFinite ("trsenReal", tIn)
      val () = C.checkFinite ("trsenReal", zIn)
      val (mt, n) = case I.shape tIn of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "trsenReal: t must be 2-D")
      val (mz, nz) = case I.shape zIn of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "trsenReal: z must be 2-D")
      val () = if mt <> n orelse mz <> n orelse nz <> n then
                 TensorError.fail (TensorError.ShapeMismatch, "trsenReal: t and z must be square of identical size")
               else ()
    in
      if n = 0 then
        {t = tIn, z = zIn, values = Tensor.zeros TensorDtype.c128 [0], m = 0, s = 1.0, sep = 0.0}
      else
        let
          val tArr = S.f64ToArr tIn
          val zArr = S.f64ToArr zIn
          fun blockSizeAt j = if j + 1 < n andalso Real.abs (RealArray.sub (tArr, (j + 1) * n + j)) > 0.0 then 2 else 1
          val vals0 = eigsOfRealSchur (n, tArr)
          (* Build initial block list: (startPos, size, selected) *)
          fun scanBlocks (j, acc) =
            if j >= n then List.rev acc
            else
              let
                val sz = blockSizeAt j
                val sel = if sz = 2 then select (Array.sub (vals0, j)) orelse select (Array.sub (vals0, j + 1))
                          else select (Array.sub (vals0, j))
              in scanBlocks (j + sz, (j, sz, sel) :: acc) end
          (* Bubble each selected block leftwards past all preceding unselected blocks *)
          fun moveBlockUp (curPos : int, targetPos : int) : int =
            let
              fun step pos =
                if pos <= targetPos then pos
                else
                  let
                    (* Find the block directly preceding pos *)
                    val prevStart =
                      if pos >= 2 andalso Real.abs (RealArray.sub (tArr, (pos - 1) * n + (pos - 2))) > 0.0 then pos - 2
                      else pos - 1
                    val n1 = pos - prevStart
                    val n2 = blockSizeAt pos
                    val () = swapRealSchurBlocks (n, tArr, zArr, prevStart, n1, n2)
                  in step prevStart end
            in step curPos end

          val initBlocks = scanBlocks (0, [])
          val mSel =
            List.foldl (fn ((origPos, sz, sel), nextTarget) =>
              if not sel then nextTarget
              else
                let
                  val _ = moveBlockUp (origPos, nextTarget)
                in nextTarget + sz end) 0 initBlocks

          val valsFinal = eigsOfRealSchur (n, tArr)
          (* Compute invariant subspace condition numbers s and sep *)
          val (sCond, sepCond) =
            if mSel = 0 orelse mSel = n then (1.0, 0.0)
            else
              let
                val n2 = n - mSel
                val t11 = RealArray.tabulate (mSel * mSel, fn idx => RealArray.sub (tArr, (idx div mSel) * n + (idx mod mSel)))
                val t22 = RealArray.tabulate (n2 * n2, fn idx => RealArray.sub (tArr, (mSel + idx div n2) * n + (mSel + idx mod n2)))
                val t12 = RealArray.tabulate (mSel * n2, fn idx => RealArray.sub (tArr, (idx div n2) * n + (mSel + idx mod n2)))
                val rSol = solveRealSchurSylvester (mSel, t11, n2, t22, t12)
                val rNorm = S.scaledF64Norm (mSel * n2, fn i => RealArray.sub (rSol, i))
                val sVal = 1.0 / C.cHypot (1.0, rNorm)
                (* Estimate sep(T11, T22) = 1 / ||(T11 kron I - I kron T22)^{-1}||_1 via Hager-Higham *)
                val t11T = RealArray.tabulate (mSel * mSel, fn idx => RealArray.sub (t11, (idx mod mSel) * mSel + (idx div mSel)))
                val t22T = RealArray.tabulate (n2 * n2, fn idx => RealArray.sub (t22, (idx mod n2) * n2 + (idx div n2)))
                val dimS = mSel * n2
                fun opSyl v = RealArray.vector (solveRealSchurSylvester (mSel, t11, n2, t22, RealArray.tabulate (dimS, fn i => RealVector.sub (v, i))))
                (* Adjoint of X |-> T11 X - X T22 is Y |-> T11^T Y - Y T22^T: reverse indices so lower triangular becomes upper triangular! *)
                fun flipArr (m, arr) = RealArray.tabulate (m * m, fn idx =>
                  let val r = idx div m val c = idx mod m in RealArray.sub (arr, (m - 1 - r) * m + (m - 1 - c)) end)
                val t11TF = flipArr (mSel, t11T)
                val t22TF = flipArr (n2, t22T)
                fun adjSyl v =
                  let
                    val vF = RealArray.tabulate (dimS, fn idx =>
                      let val r = idx div n2 val c = idx mod n2 in RealVector.sub (v, (mSel - 1 - r) * n2 + (n2 - 1 - c)) end)
                    val yF = solveRealSchurSylvester (mSel, t11TF, n2, t22TF, vF)
                  in
                    RealVector.tabulate (dimS, fn idx =>
                      let val r = idx div n2 val c = idx mod n2 in RealArray.sub (yF, (mSel - 1 - r) * n2 + (n2 - 1 - c)) end)
                  end
                val estInv = C.hagerHigham1NormReal (dimS, opSyl, adjSyl)
                val sepVal = if estInv > 0.0 andalso Real.isFinite estInv then 1.0 / estInv else 0.0
              in (sVal, sepVal) end
        in
          {t = S.f64ArrToTensor (n, n, tArr),
           z = S.f64ArrToTensor (n, n, zArr),
           values = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (valsFinal, i) | _ => C.cZero ()),
           m = mSel, s = sCond, sep = sepCond}
        end
    end

  (* Solve complex upper-triangular Sylvester equation T11 * X - X * T22 = C *)
  fun solveComplexSchurSylvester (m1 : int, t11 : RealArray.array, m2 : int, t22 : RealArray.array,
                                  cIn : RealArray.array) : RealArray.array =
    let
      val x = RealArray.tabulate (2 * m1 * m2, fn i => RealArray.sub (cIn, i))
      fun getZ (arr, cols, r, c) = let val p = 2 * (r * cols + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, cols, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * cols + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val smin = Real.max (FloatConst.safeMin, machEps * (S.scaledF64Norm (2 * m1 * m1, fn i => RealArray.sub (t11, i))
                                                        + S.scaledF64Norm (2 * m2 * m2, fn i => RealArray.sub (t22, i))))
      fun loopJ j = if j >= m2 then () else
        let
          val t22jj = getZ (t22, m2, j, j)
          fun loopI i = if i < 0 then () else
            let
              fun sum1 (k, acc) = if k >= m1 then acc else sum1 (k + 1, C.cAdd (acc, C.cMul (getZ (t11, m1, i, k), getZ (x, m2, k, j))))
              fun sum2 (l, acc) = if l >= j then acc else sum2 (l + 1, C.cAdd (acc, C.cMul (getZ (x, m2, i, l), getZ (t22, m2, l, j))))
              val rhs = C.cAdd (C.cSub (getZ (x, m2, i, j), sum1 (i + 1, C.cZero ())), sum2 (0, C.cZero ()))
              val d = C.cSub (getZ (t11, m1, i, i), t22jj)
              val safeD = if C.cAbs d < smin then {re = smin, im = 0.0} else d
            in setZ (x, m2, i, j, C.cDiv (rhs, safeD)); loopI (i - 1) end
        in loopI (m1 - 1); loopJ (j + 1) end
    in loopJ 0; x end

  fun swapComplexSchur1x1 (n : int, t : RealArray.array, z : RealArray.array, j : int) : unit =
    let
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val t11 = getZ (t, j, j)
      val t12 = getZ (t, j, j + 1)
      val t22 = getZ (t, j + 1, j + 1)
      (* G = [[cs, -sn], [conj(sn), cs]] where cGivens(t12, t22 - t11) gives G^H T G swapped! *)
      val (cs, sn, _) = cGivens (t12, C.cSub (t22, t11))
      val snC = C.cConj sn
      (* Left multiply rows (j, j+1) of T by G^H = [[cs, sn], [-conj(sn), cs]] for cols j..n-1 *)
      fun rotRows c = if c >= n then () else
        let
          val a = getZ (t, j, c)
          val b = getZ (t, j + 1, c)
        in
          setZ (t, j, c, C.cAdd (cScale (cs, a), C.cMul (sn, b)));
          setZ (t, j + 1, c, C.cAdd (C.cNeg (C.cMul (snC, a)), cScale (cs, b)));
          rotRows (c + 1)
        end
      val () = rotRows j
      (* Right multiply cols (j, j+1) of T (rows 0..j+1) and Z (rows 0..n-1) by G = [[cs, -sn], [conj(sn), cs]] *)
      fun rotCols (arr, rLim, r) = if r >= rLim then () else
        let
          val a = getZ (arr, r, j)
          val b = getZ (arr, r, j + 1)
        in
          setZ (arr, r, j, C.cAdd (cScale (cs, a), C.cMul (snC, b)));
          setZ (arr, r, j + 1, C.cAdd (C.cNeg (C.cMul (sn, a)), cScale (cs, b)));
          rotCols (arr, rLim, r + 1)
        end
    in
      rotCols (t, j + 2, 0);
      setZ (t, j + 1, j, C.cZero ());
      rotCols (z, n, 0)
    end

  fun trsenComplex2DC128 (tIn : Tensor.c128, zIn : Tensor.c128, select : TensorDtype.complex128 -> bool)
    : {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real} =
    let
      val () = C.checkFinite ("trsenComplex", tIn)
      val () = C.checkFinite ("trsenComplex", zIn)
      val (mt, n) = case I.shape tIn of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "trsenComplex: t must be 2-D")
      val (mz, nz) = case I.shape zIn of [r, c] => (r, c) | _ => TensorError.fail (TensorError.ShapeMismatch, "trsenComplex: z must be 2-D")
      val () = if mt <> n orelse mz <> n orelse nz <> n then
                 TensorError.fail (TensorError.ShapeMismatch, "trsenComplex: t and z must be square of identical size")
               else ()
    in
      if n = 0 then
        {t = tIn, z = zIn, values = Tensor.zeros TensorDtype.c128 [0], m = 0, s = 1.0, sep = 0.0}
      else
        let
          val tArr = S.c128ToArr tIn
          val zArr = S.c128ToArr zIn
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          val selFlags = Array.tabulate (n, fn i => select (getZ (tArr, i, i)))
          fun moveAll (i, mSel) =
            if i >= n then mSel
            else if not (Array.sub (selFlags, i)) then moveAll (i + 1, mSel)
            else
              let
                fun bubble pos = if pos <= mSel then () else (swapComplexSchur1x1 (n, tArr, zArr, pos - 1); bubble (pos - 1))
              in bubble i; moveAll (i + 1, mSel + 1) end
          val mSel = moveAll (0, 0)
          val vals = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => getZ (tArr, i, i) | _ => C.cZero ())
          val (sCond, sepCond) =
            if mSel = 0 orelse mSel = n then (1.0, 0.0)
            else
              let
                val n2 = n - mSel
                fun subBlock (r0, c0, nr, nc) =
                  let val out = RealArray.array (2 * nr * nc, 0.0)
                      fun lpR r = if r >= nr then () else
                        let fun lpC c = if c >= nc then () else
                              let val z = getZ (tArr, r0 + r, c0 + c) val p = 2 * (r * nc + c)
                              in RealArray.update (out, p, #re z); RealArray.update (out, p + 1, #im z); lpC (c + 1) end
                        in lpC 0; lpR (r + 1) end
                  in lpR 0; out end
                val t11 = subBlock (0, 0, mSel, mSel)
                val t22 = subBlock (mSel, mSel, n2, n2)
                val t12 = subBlock (0, mSel, mSel, n2)
                val rSol = solveComplexSchurSylvester (mSel, t11, n2, t22, t12)
                val rNorm = S.scaledF64Norm (2 * mSel * n2, fn i => RealArray.sub (rSol, i))
                val sVal = 1.0 / C.cHypot (1.0, rNorm)
                (* Hager-Higham 1-norm estimate of Sylvester inverse for sep *)
                val dimS = mSel * n2
                fun vecToArr v =
                  let val a = RealArray.array (2 * dimS, 0.0)
                      fun lp i = if i >= dimS then () else
                        let val z = Vector.sub (v, i) in RealArray.update (a, 2 * i, #re z); RealArray.update (a, 2 * i + 1, #im z); lp (i + 1) end
                  in lp 0; a end
                fun arrToVec a = Vector.tabulate (dimS, fn i => {re = RealArray.sub (a, 2 * i), im = RealArray.sub (a, 2 * i + 1)})
                fun opSyl v = arrToVec (solveComplexSchurSylvester (mSel, t11, n2, t22, vecToArr v))
                fun flipConjT (m, arr) =
                  let val out = RealArray.array (2 * m * m, 0.0)
                      fun lpR r = if r >= m then () else
                        let fun lpC c = if c >= m then () else
                              let val sp = 2 * ((m - 1 - c) * m + (m - 1 - r))
                                  val dp = 2 * (r * m + c)
                              in RealArray.update (out, dp, RealArray.sub (arr, sp));
                                 RealArray.update (out, dp + 1, ~(RealArray.sub (arr, sp + 1)));
                                 lpC (c + 1) end
                        in lpC 0; lpR (r + 1) end
                  in lpR 0; out end
                val t11HF = flipConjT (mSel, t11)
                val t22HF = flipConjT (n2, t22)
                fun adjSyl v =
                  let
                    val vF = RealArray.array (2 * dimS, 0.0)
                    fun fR r = if r >= mSel then () else
                      let fun fC c = if c >= n2 then () else
                            let val z = Vector.sub (v, (mSel - 1 - r) * n2 + (n2 - 1 - c))
                                val dp = 2 * (r * n2 + c)
                            in RealArray.update (vF, dp, #re z); RealArray.update (vF, dp + 1, #im z); fC (c + 1) end
                      in fC 0; fR (r + 1) end
                    val () = fR 0
                    val yF = solveComplexSchurSylvester (mSel, t11HF, n2, t22HF, vF)
                  in
                    Vector.tabulate (dimS, fn idx =>
                      let val r = idx div n2 val c = idx mod n2
                          val sp = 2 * ((mSel - 1 - r) * n2 + (n2 - 1 - c))
                      in {re = RealArray.sub (yF, sp), im = RealArray.sub (yF, sp + 1)} end)
                  end
                val estInv = C.hagerHigham1NormC128 (dimS, opSyl, adjSyl)
                val sepVal = if estInv > 0.0 andalso Real.isFinite estInv then 1.0 / estInv else 0.0
              in (sVal, sepVal) end
        in
          {t = S.c128ArrToTensor (n, n, tArr),
           z = S.c128ArrToTensor (n, n, zArr),
           values = vals, m = mSel, s = sCond, sep = sepCond}
        end
    end

  (* ---- Ordered Real & Complex QZ (`tgsenReal`, `tgsenComplex` via Kagstrom-Poromaa) ---- *)

  fun eigsOfRealQZ (n : int, aa : RealArray.array, bb : RealArray.array)
    : TensorDtype.complex128 array * RealArray.array =
    let
      val alpha = Array.array (n, C.cZero ())
      val beta = RealArray.array (n, 0.0)
      fun getA (r, c) = RealArray.sub (aa, r * n + c)
      fun getB (r, c) = RealArray.sub (bb, r * n + c)
      fun lp i =
        if i >= n then ()
        else if i + 1 < n andalso Real.abs (getA (i + 1, i)) > 0.0 then
          let
            val a00 = getA (i, i) and a01 = getA (i, i + 1)
            val a10 = getA (i + 1, i) and a11 = getA (i + 1, i + 1)
            val b00 = getB (i, i) and b01 = getB (i, i + 1)
            val b11 = getB (i + 1, i + 1)
            (* Eigenvalues of 2x2 pencil A - lam B when B is upper triangular:
               det(A - lam B) = (b00*b11) lam^2 - (a00*b11 + a11*b00 - a10*b01) lam + (a00*a11 - a01*a10) *)
            val p2 = b00 * b11
            val p1 = a00 * b11 + a11 * b00 - a10 * b01
            val p0 = a00 * a11 - a01 * a10
          in
            if Real.abs p2 > FloatConst.safeMin then
              let
                val halfB = 0.5 * p1 / p2
                val disc = halfB * halfB - p0 / p2
                val be = Math.sqrt (Real.abs p2)
              in
                if disc < 0.0 then
                  let val im = Math.sqrt (~disc)
                  in
                    Array.update (alpha, i, {re = halfB * be, im = im * be});
                    Array.update (alpha, i + 1, {re = halfB * be, im = ~(im * be)});
                    RealArray.update (beta, i, be);
                    RealArray.update (beta, i + 1, be)
                  end
                else
                  let val rt = Math.sqrt disc
                  in
                    Array.update (alpha, i, {re = (halfB + rt) * be, im = 0.0});
                    Array.update (alpha, i + 1, {re = (halfB - rt) * be, im = 0.0});
                    RealArray.update (beta, i, be);
                    RealArray.update (beta, i + 1, be)
                  end
              end
            else
              (Array.update (alpha, i, {re = a00, im = 0.0});
               Array.update (alpha, i + 1, {re = a11, im = 0.0});
               RealArray.update (beta, i, b00);
               RealArray.update (beta, i + 1, b11));
            lp (i + 2)
          end
        else
          (Array.update (alpha, i, {re = getA (i, i), im = 0.0});
           RealArray.update (beta, i, getB (i, i));
           lp (i + 1))
    in lp 0; (alpha, beta) end

  (* Kagstrom-Poromaa direct generalized Schur block swap (`dtgex2`) for n1, n2 in {1, 2} *)
  fun swapRealQZBlocks (n : int, aa : RealArray.array, bb : RealArray.array,
                        q : RealArray.array, z : RealArray.array, j1 : int, n1 : int, n2 : int) : unit =
    let
      val nd = n1 + n2
      fun getA (r, c) = RealArray.sub (aa, r * n + c)
      fun setA (r, c, v) = RealArray.update (aa, r * n + c, v)
      fun getB (r, c) = RealArray.sub (bb, r * n + c)
      fun setB (r, c, v) = RealArray.update (bb, r * n + c, v)
      val aLoc = Tensor.tabulate TensorDtype.f64 ([nd, nd], fn [r, c] => getA (j1 + r, j1 + c) | _ => 0.0)
      val bLoc = Tensor.tabulate TensorDtype.f64 ([nd, nd], fn [r, c] => getB (j1 + r, j1 + c) | _ => 0.0)
      (* Solve generalized Sylvester:
           A11 * R - L * A22 = -A12
           B11 * R - L * B22 = -B12
         Unknown vector: [R (n1*n2); L (n1*n2)], total dim = 2 * n1 * n2 <= 8 *)
      val blk = n1 * n2
      val dim = 2 * blk
      val sys = RealArray.array (dim * dim, 0.0)
      val rhs = RealArray.array (dim, 0.0)
      fun idxR (r, c) = r * n2 + c
      fun idxL (r, c) = blk + r * n2 + c
      val () =
        let
          fun lpR r = if r >= n1 then () else
            let fun lpC c = if c >= n2 then () else
                  let
                    val rowA = idxR (r, c)
                    val rowB = idxL (r, c)
                    val () = RealArray.update (rhs, rowA, ~(Tensor.get (aLoc, [r, n1 + c])))
                    val () = RealArray.update (rhs, rowB, ~(Tensor.get (bLoc, [r, n1 + c])))
                    fun add1 p = if p >= n1 then () else
                      (RealArray.update (sys, rowA * dim + idxR (p, c), RealArray.sub (sys, rowA * dim + idxR (p, c)) + Tensor.get (aLoc, [r, p]));
                       RealArray.update (sys, rowB * dim + idxR (p, c), RealArray.sub (sys, rowB * dim + idxR (p, c)) + Tensor.get (bLoc, [r, p]));
                       add1 (p + 1))
                    fun sub2 qIdx = if qIdx >= n2 then () else
                      (RealArray.update (sys, rowA * dim + idxL (r, qIdx), RealArray.sub (sys, rowA * dim + idxL (r, qIdx)) - Tensor.get (aLoc, [n1 + qIdx, n1 + c]));
                       RealArray.update (sys, rowB * dim + idxL (r, qIdx), RealArray.sub (sys, rowB * dim + idxL (r, qIdx)) - Tensor.get (bLoc, [n1 + qIdx, n1 + c]));
                       sub2 (qIdx + 1))
                  in add1 0; sub2 0; lpC (c + 1) end
            in lpC 0; lpR (r + 1) end
        in lpR 0 end
      val (sol, sc) = solveSmallComplete (dim, sys, rhs)
      val wRight = Tensor.tabulate TensorDtype.f64 ([nd, n2], fn [r, c] =>
        if r < n1 then RealArray.sub (sol, idxR (r, c)) else if r - n1 = c then sc else 0.0 | _ => 0.0)
      val wLeft = Tensor.tabulate TensorDtype.f64 ([nd, n2], fn [r, c] =>
        if r < n1 then RealArray.sub (sol, idxL (r, c)) else if r - n1 = c then sc else 0.0 | _ => 0.0)
      val {q = zLoc0, ...} = C.qr2DF64 (C.QrComplete, wRight)
      val {q = qLoc0, ...} = C.qr2DF64 (C.QrComplete, wLeft)
      val qLoc = S.f64ToArr qLoc0
      val zLoc = S.f64ToArr zLoc0
      val aRot = S.f64ToArr (Blas.matmul (Blas.matmul (I.permute (qLoc0, [1, 0]), aLoc), zLoc0))
      val bRot = S.f64ToArr (Blas.matmul (Blas.matmul (I.permute (qLoc0, [1, 0]), bLoc), zLoc0))

      (* Re-triangularize any 2x2 diagonal block of bRot (and flip negative diagonal of B into Q_loc) *)
      fun rotQCol (off : int, cs : real, sn : real) =
        let
          fun lp r = if r >= nd then () else
            let val c0 = RealArray.sub (qLoc, r * nd + off) val c1 = RealArray.sub (qLoc, r * nd + off + 1)
            in RealArray.update (qLoc, r * nd + off, cs * c0 + sn * c1);
               RealArray.update (qLoc, r * nd + off + 1, ~sn * c0 + cs * c1);
               lp (r + 1) end
          fun lpMat arr j = if j >= nd then () else
            let val r0 = RealArray.sub (arr, off * nd + j) val r1 = RealArray.sub (arr, (off + 1) * nd + j)
            in RealArray.update (arr, off * nd + j, cs * r0 + sn * r1);
               RealArray.update (arr, (off + 1) * nd + j, ~sn * r0 + cs * r1);
               lpMat arr (j + 1) end
        in lp 0; lpMat aRot 0; lpMat bRot 0 end

      fun triBBlock (off : int) =
        let
          val b00 = RealArray.sub (bRot, off * nd + off)
          val b10 = RealArray.sub (bRot, (off + 1) * nd + off)
        in
          if Real.abs b10 > 0.0 then
            let val (cs, sn, _) = S.givensReal (b00, b10)
            in rotQCol (off, cs, sn); RealArray.update (bRot, (off + 1) * nd + off, 0.0) end
          else ()
        end
      val () = if n2 = 2 then triBBlock 0 else ()
      val () = if n1 = 2 then triBBlock n2 else ()
      (* Ensure non-negative diagonal of bRot by sign-flipping rows via qLoc *)
      val () =
        let
          fun fixSign i = if i >= nd then () else
            if RealArray.sub (bRot, i * nd + i) < 0.0 then
              let
                fun flQ r = if r >= nd then () else (RealArray.update (qLoc, r * nd + i, ~(RealArray.sub (qLoc, r * nd + i))); flQ (r + 1))
                fun flM arr c = if c >= nd then () else (RealArray.update (arr, i * nd + c, ~(RealArray.sub (arr, i * nd + c))); flM arr (c + 1))
              in flQ 0; flM aRot 0; flM bRot 0; fixSign (i + 1) end
            else fixSign (i + 1)
        in fixSign 0 end

      val qTen = S.f64ArrToTensor (nd, nd, qLoc)
      val qT = I.permute (qTen, [1, 0])
      val zTen = S.f64ArrToTensor (nd, nd, zLoc)
      (* Apply Q_loc^T from left on rows j1..j1+nd-1, cols j1..n-1 of AA and BB *)
      val colsRight = n - j1
      fun updLeft (arr) =
        let
          val sl = Tensor.tabulate TensorDtype.f64 ([nd, colsRight], fn [r, c] => RealArray.sub (arr, (j1 + r) * n + j1 + c) | _ => 0.0)
          val upd = Blas.matmul (qT, sl)
          fun wrR r = if r >= nd then () else
            let fun wrC c = if c >= colsRight then () else (RealArray.update (arr, (j1 + r) * n + j1 + c, Tensor.get (upd, [r, c])); wrC (c + 1))
            in wrC 0; wrR (r + 1) end
        in wrR 0 end
      fun updRight (arr, rLim) =
        let
          val sl = Tensor.tabulate TensorDtype.f64 ([rLim, nd], fn [r, c] => RealArray.sub (arr, r * n + j1 + c) | _ => 0.0)
          val upd = Blas.matmul (sl, zTen)
          fun wrR r = if r >= rLim then () else
            let fun wrC c = if c >= nd then () else (RealArray.update (arr, r * n + j1 + c, Tensor.get (upd, [r, c])); wrC (c + 1))
            in wrC 0; wrR (r + 1) end
        in wrR 0 end
      fun updQCols () =
        let
          val sl = Tensor.tabulate TensorDtype.f64 ([n, nd], fn [r, c] => RealArray.sub (q, r * n + j1 + c) | _ => 0.0)
          val upd = Blas.matmul (sl, qTen)
          fun wrR r = if r >= n then () else
            let fun wrC c = if c >= nd then () else (RealArray.update (q, r * n + j1 + c, Tensor.get (upd, [r, c])); wrC (c + 1))
            in wrC 0; wrR (r + 1) end
        in wrR 0 end
      val () = updLeft aa
      val () = updLeft bb
      val () = updRight (aa, j1 + nd)
      val () = updRight (bb, j1 + nd)
      val () = updRight (z, n)
      val () = updQCols ()
      (* Zero strict lower parts of swapped blocks *)
      val () =
        let
          fun zR r = if r >= nd then () else
            let fun zC c = if c >= n2 then () else (setA (j1 + r, j1 + c, 0.0); setB (j1 + r, j1 + c, 0.0); zC (c + 1))
            in zC 0; zR (r + 1) end
          fun zBLow r = if r >= nd then () else
            let fun zC c = if c >= r then () else (setB (j1 + r, j1 + c, 0.0); zC (c + 1))
            in zC 0; zBLow (r + 1) end
        in zR n2; zBLow 1 end
      val () =
        if n2 = 2 andalso Real.abs (getA (j1 + 1, j1)) <= machEps * (Real.abs (getA (j1, j1)) + Real.abs (getA (j1 + 1, j1 + 1))) then
          setA (j1 + 1, j1, 0.0)
        else ()
      val () =
        if n1 = 2 andalso Real.abs (getA (j1 + n2 + 1, j1 + n2)) <= machEps * (Real.abs (getA (j1 + n2, j1 + n2)) + Real.abs (getA (j1 + n2 + 1, j1 + n2 + 1))) then
          setA (j1 + n2 + 1, j1 + n2, 0.0)
        else ()
    in
      ()
    end

  fun tgsenReal2DF64 (aaIn : Tensor.f64, bbIn : Tensor.f64, qIn : Tensor.f64, zIn : Tensor.f64,
                      select : TensorDtype.complex128 * real -> bool)
    : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
       alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real} =
    let
      val () = C.checkFinite ("tgsenReal", aaIn)
      val () = C.checkFinite ("tgsenReal", bbIn)
      val () = C.checkFinite ("tgsenReal", qIn)
      val () = C.checkFinite ("tgsenReal", zIn)
      val n = case I.shape aaIn of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "tgsenReal: aa must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "tgsenReal: aa must be 2-D")
      val () =
        if I.shape bbIn <> [n, n] orelse I.shape qIn <> [n, n] orelse I.shape zIn <> [n, n] then
          TensorError.fail (TensorError.ShapeMismatch, "tgsenReal: all four matrices must have shape [n, n]")
        else ()
    in
      if n = 0 then
        {aa = aaIn, bb = bbIn, q = qIn, z = zIn,
         alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.f64 [0],
         m = 0, pl = 1.0, pr = 1.0}
      else
        let
          val aa = S.f64ToArr aaIn
          val bb = S.f64ToArr bbIn
          val q = S.f64ToArr qIn
          val z = S.f64ToArr zIn
          fun blockSizeAt j = if j + 1 < n andalso Real.abs (RealArray.sub (aa, (j + 1) * n + j)) > 0.0 then 2 else 1
          val (al0, be0) = eigsOfRealQZ (n, aa, bb)
          fun scanBlocks (j, acc) =
            if j >= n then List.rev acc
            else
              let
                val sz = blockSizeAt j
                val sel =
                  if sz = 2 then
                    select (Array.sub (al0, j), RealArray.sub (be0, j))
                    orelse select (Array.sub (al0, j + 1), RealArray.sub (be0, j + 1))
                  else select (Array.sub (al0, j), RealArray.sub (be0, j))
              in scanBlocks (j + sz, (j, sz, sel) :: acc) end
          fun moveBlockUp (curPos : int, targetPos : int) : int =
            let
              fun step pos =
                if pos <= targetPos then pos
                else
                  let
                    val prevStart =
                      if pos >= 2 andalso Real.abs (RealArray.sub (aa, (pos - 1) * n + (pos - 2))) > 0.0 then pos - 2
                      else pos - 1
                    val n1 = pos - prevStart
                    val n2 = blockSizeAt pos
                    val () = swapRealQZBlocks (n, aa, bb, q, z, prevStart, n1, n2)
                  in step prevStart end
            in step curPos end
          val initBlocks = scanBlocks (0, [])
          val mSel =
            List.foldl (fn ((origPos, sz, sel), nextTarget) =>
              if not sel then nextTarget
              else let val _ = moveBlockUp (origPos, nextTarget) in nextTarget + sz end) 0 initBlocks
          val (alF, beF) = eigsOfRealQZ (n, aa, bb)
          (* Estimate pl, pr via generalized Sylvester (A11 R - L A22 = A12, B11 R - L B22 = B12) *)
          val (plVal, prVal) =
            if mSel = 0 orelse mSel = n then (1.0, 1.0)
            else
              let
                val n2 = n - mSel
                val rMat = RealArray.tabulate (mSel * n2, fn idx => RealArray.sub (aa, (idx div n2) * n + mSel + (idx mod n2)))
                val lMat = RealArray.tabulate (mSel * n2, fn idx => RealArray.sub (bb, (idx div n2) * n + mSel + (idx mod n2)))
                fun getR (r, c) = RealArray.sub (rMat, r * n2 + c)
                fun setR (r, c, v) = RealArray.update (rMat, r * n2 + c, v)
                fun getL (r, c) = RealArray.sub (lMat, r * n2 + c)
                fun setL (r, c, v) = RealArray.update (lMat, r * n2 + c, v)
                fun getA (r, c) = RealArray.sub (aa, r * n + c)
                fun getB (r, c) = RealArray.sub (bb, r * n + c)
                fun blocksOf (base, len) =
                  let fun lp (i, acc) = if i >= len then List.rev acc else
                        if i + 1 < len andalso Real.abs (getA (base + i + 1, base + i)) > 0.0 then lp (i + 2, (i, 2) :: acc)
                        else lp (i + 1, (i, 1) :: acc)
                  in lp (0, []) end
                val b1 = List.rev (blocksOf (0, mSel))
                val b2 = blocksOf (mSel, n2)
                val () =
                  List.app (fn (l0, s2) =>
                    List.app (fn (k0, s1) =>
                      let
                        val blk = s1 * s2
                        val dim = 2 * blk
                        val sys = RealArray.array (dim * dim, 0.0)
                        val rhs = RealArray.array (dim, 0.0)
                        fun iR (r, c) = r * s2 + c
                        fun iL (r, c) = blk + r * s2 + c
                        fun fR r = if r >= s1 then () else
                          let fun fC c = if c >= s2 then () else
                                let
                                  fun sum1 (p, aAcc, bAcc) = if p >= mSel then (aAcc, bAcc) else
                                    sum1 (p + 1, aAcc + getA (k0 + r, p) * getR (p, l0 + c),
                                                 bAcc + getB (k0 + r, p) * getR (p, l0 + c))
                                  fun sum2 (qv, aAcc, bAcc) = if qv >= l0 then (aAcc, bAcc) else
                                    sum2 (qv + 1, aAcc + getL (k0 + r, qv) * getA (mSel + qv, mSel + l0 + c),
                                                  bAcc + getL (k0 + r, qv) * getB (mSel + qv, mSel + l0 + c))
                                  val (sa1, sb1) = sum1 (k0 + s1, 0.0, 0.0)
                                  val (sa2, sb2) = sum2 (0, 0.0, 0.0)
                                  val rowA = iR (r, c)
                                  val rowB = iL (r, c)
                                  val () = RealArray.update (rhs, rowA, getR (k0 + r, l0 + c) - sa1 + sa2)
                                  val () = RealArray.update (rhs, rowB, getL (k0 + r, l0 + c) - sb1 + sb2)
                                  fun add1 p = if p >= s1 then () else
                                    (RealArray.update (sys, rowA * dim + iR (p, c), RealArray.sub (sys, rowA * dim + iR (p, c)) + getA (k0 + r, k0 + p));
                                     RealArray.update (sys, rowB * dim + iR (p, c), RealArray.sub (sys, rowB * dim + iR (p, c)) + getB (k0 + r, k0 + p));
                                     add1 (p + 1))
                                  fun sub2 qv = if qv >= s2 then () else
                                    (RealArray.update (sys, rowA * dim + iL (r, qv), RealArray.sub (sys, rowA * dim + iL (r, qv)) - getA (mSel + l0 + qv, mSel + l0 + c));
                                     RealArray.update (sys, rowB * dim + iL (r, qv), RealArray.sub (sys, rowB * dim + iL (r, qv)) - getB (mSel + l0 + qv, mSel + l0 + c));
                                     sub2 (qv + 1))
                                in add1 0; sub2 0; fC (c + 1) end
                          in fC 0; fR (r + 1) end
                        val () = fR 0
                        val (sol, sc) = solveSmallComplete (dim, sys, rhs)
                        val invSc = if Real.== (sc, 0.0) then 1.0 else 1.0 / sc
                        fun wR r = if r >= s1 then () else
                          let fun wC c = if c >= s2 then () else
                                (setR (k0 + r, l0 + c, RealArray.sub (sol, iR (r, c)) * invSc);
                                 setL (k0 + r, l0 + c, RealArray.sub (sol, iL (r, c)) * invSc);
                                 wC (c + 1))
                          in wC 0; wR (r + 1) end
                      in wR 0 end) b1) b2
                val nR = S.scaledF64Norm (mSel * n2, fn i => RealArray.sub (rMat, i))
                val nL = S.scaledF64Norm (mSel * n2, fn i => RealArray.sub (lMat, i))
              in (1.0 / C.cHypot (1.0, nL), 1.0 / C.cHypot (1.0, nR)) end
        in
          {aa = S.f64ArrToTensor (n, n, aa),
           bb = S.f64ArrToTensor (n, n, bb),
           q = S.f64ArrToTensor (n, n, q),
           z = S.f64ArrToTensor (n, n, z),
           alpha = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (alF, i) | _ => C.cZero ()),
           beta = I.fromRealVector ([n], RealArray.vector beF),
           m = mSel, pl = plVal, pr = prVal}
        end
    end

  fun swapComplexQZ1x1 (n : int, aa : RealArray.array, bb : RealArray.array,
                        q : RealArray.array, z : RealArray.array, j : int) : unit =
    let
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val a11 = getZ (aa, j, j) and a12 = getZ (aa, j, j + 1) and a22 = getZ (aa, j + 1, j + 1)
      val b11 = getZ (bb, j, j) and b12 = getZ (bb, j, j + 1) and b22 = getZ (bb, j + 1, j + 1)
      (* Right eigenvector for (a22, b22): [f, -g]^T where f = b22*a12 - a22*b12, g = b22*a11 - a22*b11 *)
      val f = C.cSub (C.cMul (b22, a12), C.cMul (a22, b12))
      val g = C.cSub (C.cMul (b22, a11), C.cMul (a22, b11))
      val (cz, sz, _) = cGivens (f, C.cNeg g)
      val szC = C.cConj sz
      (* Apply Z_loc = [[cz, -sz], [conj(sz), cz]] on right of AA, BB (rows 0..j+1) and Z (rows 0..n-1) *)
      fun rotRight (arr, rLim, r) = if r >= rLim then () else
        let
          val u = getZ (arr, r, j)
          val v = getZ (arr, r, j + 1)
        in
          setZ (arr, r, j, C.cAdd (cScale (cz, u), C.cMul (szC, v)));
          setZ (arr, r, j + 1, C.cAdd (C.cNeg (C.cMul (sz, u)), cScale (cz, v)));
          rotRight (arr, rLim, r + 1)
        end
      val () = rotRight (aa, j + 2, 0)
      val () = rotRight (bb, j + 2, 0)
      val () = rotRight (z, n, 0)
      (* Choose left unitary rotation Q_loc^H eliminating (j+1, j) from larger column of (AA, BB) *)
      val a0 = getZ (aa, j, j) and a1 = getZ (aa, j + 1, j)
      val b0 = getZ (bb, j, j) and b1 = getZ (bb, j + 1, j)
      val (cq, sq, _) =
        if C.cHypot (C.cAbs a0, C.cAbs a1) >= C.cHypot (C.cAbs b0, C.cAbs b1) then cGivens (a0, a1)
        else cGivens (b0, b1)
      val sqC = C.cConj sq
      (* Apply Q_loc^H = [[cq, sq], [-conj(sq), cq]] on left of AA, BB (cols j..n-1) *)
      fun rotLeft (arr, c) = if c >= n then () else
        let
          val u = getZ (arr, j, c)
          val v = getZ (arr, j + 1, c)
        in
          setZ (arr, j, c, C.cAdd (cScale (cq, u), C.cMul (sq, v)));
          setZ (arr, j + 1, c, C.cAdd (C.cNeg (C.cMul (sqC, u)), cScale (cq, v)));
          rotLeft (arr, c + 1)
        end
      val () = rotLeft (aa, j)
      val () = rotLeft (bb, j)
      val () = setZ (aa, j + 1, j, C.cZero ())
      val () = setZ (bb, j + 1, j, C.cZero ())
      (* Apply Q_loc = [[cq, -sq], [conj(sq), cq]] on right of Q *)
      fun rotQ r = if r >= n then () else
        let
          val u = getZ (q, r, j)
          val v = getZ (q, r, j + 1)
        in
          setZ (q, r, j, C.cAdd (cScale (cq, u), C.cMul (sqC, v)));
          setZ (q, r, j + 1, C.cAdd (C.cNeg (C.cMul (sq, u)), cScale (cq, v)));
          rotQ (r + 1)
        end
    in rotQ 0 end

  fun tgsenComplex2DC128 (aaIn : Tensor.c128, bbIn : Tensor.c128, qIn : Tensor.c128, zIn : Tensor.c128,
                          select : TensorDtype.complex128 * TensorDtype.complex128 -> bool)
    : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
       alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real} =
    let
      val () = C.checkFinite ("tgsenComplex", aaIn)
      val () = C.checkFinite ("tgsenComplex", bbIn)
      val () = C.checkFinite ("tgsenComplex", qIn)
      val () = C.checkFinite ("tgsenComplex", zIn)
      val n = case I.shape aaIn of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "tgsenComplex: aa must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "tgsenComplex: aa must be 2-D")
      val () =
        if I.shape bbIn <> [n, n] orelse I.shape qIn <> [n, n] orelse I.shape zIn <> [n, n] then
          TensorError.fail (TensorError.ShapeMismatch, "tgsenComplex: all four matrices must have shape [n, n]")
        else ()
    in
      if n = 0 then
        {aa = aaIn, bb = bbIn, q = qIn, z = zIn,
         alpha = Tensor.zeros TensorDtype.c128 [0], beta = Tensor.zeros TensorDtype.c128 [0],
         m = 0, pl = 1.0, pr = 1.0}
      else
        let
          val aa = S.c128ToArr aaIn
          val bb = S.c128ToArr bbIn
          val q = S.c128ToArr qIn
          val z = S.c128ToArr zIn
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          val selFlags = Array.tabulate (n, fn i => select (getZ (aa, i, i), getZ (bb, i, i)))
          fun moveAll (i, mSel) =
            if i >= n then mSel
            else if not (Array.sub (selFlags, i)) then moveAll (i + 1, mSel)
            else
              let
                fun bubble pos = if pos <= mSel then () else (swapComplexQZ1x1 (n, aa, bb, q, z, pos - 1); bubble (pos - 1))
              in bubble i; moveAll (i + 1, mSel + 1) end
          val mSel = moveAll (0, 0)
          val alpha = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => getZ (aa, i, i) | _ => C.cZero ())
          val beta = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => getZ (bb, i, i) | _ => C.cZero ())
          val (plVal, prVal) =
            if mSel = 0 orelse mSel = n then (1.0, 1.0)
            else
              let
                val n2 = n - mSel
                val rMat = Array.tabulate (mSel * n2, fn idx => getZ (aa, idx div n2, mSel + idx mod n2))
                val lMat = Array.tabulate (mSel * n2, fn idx => getZ (bb, idx div n2, mSel + idx mod n2))
                fun getR (r, c) = Array.sub (rMat, r * n2 + c)
                fun setR (r, c, v) = Array.update (rMat, r * n2 + c, v)
                fun getL (r, c) = Array.sub (lMat, r * n2 + c)
                fun setL (r, c, v) = Array.update (lMat, r * n2 + c, v)
                val smin = Real.max (FloatConst.safeMin, machEps * (S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (aa, i))
                                                                  + S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (bb, i))))
                fun lpJ j = if j >= n2 then () else
                  let
                    val a22 = getZ (aa, mSel + j, mSel + j)
                    val b22 = getZ (bb, mSel + j, mSel + j)
                    fun lpI i = if i < 0 then () else
                      let
                        fun sum1 (k, aAcc, bAcc) = if k >= mSel then (aAcc, bAcc) else
                          sum1 (k + 1, C.cAdd (aAcc, C.cMul (getZ (aa, i, k), getR (k, j))),
                                       C.cAdd (bAcc, C.cMul (getZ (bb, i, k), getR (k, j))))
                        fun sum2 (lv, aAcc, bAcc) = if lv >= j then (aAcc, bAcc) else
                          sum2 (lv + 1, C.cAdd (aAcc, C.cMul (getL (i, lv), getZ (aa, mSel + lv, mSel + j))),
                                        C.cAdd (bAcc, C.cMul (getL (i, lv), getZ (bb, mSel + lv, mSel + j))))
                        val (sa1, sb1) = sum1 (i + 1, C.cZero (), C.cZero ())
                        val (sa2, sb2) = sum2 (0, C.cZero (), C.cZero ())
                        val rhsA = C.cAdd (C.cSub (getR (i, j), sa1), sa2)
                        val rhsB = C.cAdd (C.cSub (getL (i, j), sb1), sb2)
                        val a11 = getZ (aa, i, i)
                        val b11 = getZ (bb, i, i)
                        val (rij, lij) = solve2x2ComplexScaled (a11, C.cNeg a22, b11, C.cNeg b22, rhsA, rhsB, smin)
                      in setR (i, j, rij); setL (i, j, lij); lpI (i - 1) end
                  in lpI (mSel - 1); lpJ (j + 1) end
                val () = lpJ 0
                val nR = S.scaledC128Norm (mSel * n2, fn i => Array.sub (rMat, i))
                val nL = S.scaledC128Norm (mSel * n2, fn i => Array.sub (lMat, i))
              in (1.0 / C.cHypot (1.0, nL), 1.0 / C.cHypot (1.0, nR)) end
        in
          {aa = S.c128ArrToTensor (n, n, aa), bb = S.c128ArrToTensor (n, n, bb),
           q = S.c128ArrToTensor (n, n, q), z = S.c128ArrToTensor (n, n, z),
           alpha = alpha, beta = beta, m = mSel, pl = plVal, pr = prVal}
        end
    end

  (* ---- Left + Right Eigenvectors (`eigBoth`) & Condition Numbers (`trsna`) ---- *)

  fun leftEigvecsFromRealSchur (n : int, t : RealArray.array, z : RealArray.array,
                                vals : TensorDtype.complex128 array, balScale : RealArray.array)
    : Tensor.c128 =
    let
      val uOut = RealArray.array (2 * n * n, 0.0)
      fun setU (r, c, {re, im} : TensorDtype.complex128) =
        let val p = 2 * (r * n + c) in RealArray.update (uOut, p, re); RealArray.update (uOut, p + 1, im) end
      val normTVal = S.scaledF64Norm (n * n, fn i => RealArray.sub (t, i))
      val smin = Real.max (1.0e~300, machEps * normTVal * 1.0e~2)

      (* Solve T^T y = conj(lam) y => (Z y)^H A = lam (Z y)^H *)
      fun fwdSub (jStart : int, lam : TensorDtype.complex128, isComplexEig : bool) =
        let
          val lamC = C.cConj lam
          val y = Array.array (n, C.cZero ())
          val () =
            if isComplexEig then
              let
                val t00 = RealArray.sub (t, jStart * n + jStart)
                val t01 = RealArray.sub (t, jStart * n + (jStart + 1))
                val t10 = RealArray.sub (t, (jStart + 1) * n + jStart)
                val t11 = RealArray.sub (t, (jStart + 1) * n + (jStart + 1))
                (* (T_block^T - lamC I) [y0; y1] = 0 => [[t00 - lamC, t10], [t01, t11 - lamC]] *)
                val d0 = C.cSub ({re = t00, im = 0.0}, lamC)
                val d1 = C.cSub ({re = t11, im = 0.0}, lamC)
              in
                if Real.abs t10 >= Real.abs t01 then
                  (Array.update (y, jStart, {re = t10, im = 0.0});
                   Array.update (y, jStart + 1, C.cNeg d0))
                else
                  (Array.update (y, jStart + 1, {re = t01, im = 0.0});
                   Array.update (y, jStart, C.cNeg d1))
              end
            else
              Array.update (y, jStart, C.cOne ())

          val startRow = if isComplexEig then jStart + 2 else jStart + 1
          fun solveDn i =
            if i >= n then ()
            else if i + 1 < n andalso Real.abs (RealArray.sub (t, (i + 1) * n + i)) > 0.0 then
              let
                val a00 = RealArray.sub (t, i * n + i)
                val a01 = RealArray.sub (t, i * n + (i + 1))
                val a10 = RealArray.sub (t, (i + 1) * n + i)
                val a11 = RealArray.sub (t, (i + 1) * n + (i + 1))
                fun rhsSum (colIdx, k, acc) =
                  if k >= i then acc
                  else rhsSum (colIdx, k + 1, C.cAdd (acc, cScale (RealArray.sub (t, k * n + colIdx), Array.sub (y, k))))
                val r0 = C.cNeg (rhsSum (i, jStart, C.cZero ()))
                val r1 = C.cNeg (rhsSum (i + 1, jStart, C.cZero ()))
                val m00 = C.cSub ({re = a00, im = 0.0}, lamC)
                val m01 = {re = a10, im = 0.0}
                val m10 = {re = a01, im = 0.0}
                val m11 = C.cSub ({re = a11, im = 0.0}, lamC)
                val (yi0, yi1) = solve2x2ComplexScaled (m00, m01, m10, m11, r0, r1, smin)
              in
                Array.update (y, i, yi0);
                Array.update (y, i + 1, yi1);
                solveDn (i + 2)
              end
            else
              let
                fun rhsSum (k, acc) =
                  if k >= i then acc
                  else rhsSum (k + 1, C.cAdd (acc, cScale (RealArray.sub (t, k * n + i), Array.sub (y, k))))
                val r = C.cNeg (rhsSum (jStart, C.cZero ()))
                val diag = C.cSub ({re = RealArray.sub (t, i * n + i), im = 0.0}, lamC)
                val safeDiag = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
              in
                Array.update (y, i, C.cDiv (r, safeDiag));
                solveDn (i + 1)
              end
          val () = solveDn startRow
          val () = scaleDownComplexVec (n, y)
          (* Multiply by Z and undo balancing: u[r] = (1 / balScale[r]) * sum_k Z[r, k] * y[k] *)
          val vec = Array.tabulate (n, fn r =>
            let
              fun dot (k, acc) =
                if k >= n then acc
                else dot (k + 1, C.cAdd (acc, cScale (RealArray.sub (z, r * n + k), Array.sub (y, k))))
              val sc = 1.0 / RealArray.sub (balScale, r)
            in cScale (sc, dot (jStart, C.cZero ())) end)
          val () = normalizeComplexCol (n, vec)
        in vec end

      fun loop j =
        if j >= n then ()
        else
          let
            val lam = Array.sub (vals, j)
            val isPair = j + 1 < n andalso Real.abs (RealArray.sub (t, (j + 1) * n + j)) > 0.0
          in
            if isPair then
              let
                val vec = fwdSub (j, lam, true)
                fun wr r = if r >= n then () else
                  let val v = Array.sub (vec, r)
                  in setU (r, j, v); setU (r, j + 1, C.cConj v); wr (r + 1) end
              in wr 0; loop (j + 2) end
            else
              let
                val vec = fwdSub (j, lam, false)
                fun wr r = if r >= n then () else (setU (r, j, Array.sub (vec, r)); wr (r + 1))
              in wr 0; loop (j + 1) end
          end
      val () = loop 0
    in
      S.c128ArrToTensor (n, n, uOut)
    end

  fun leftEigvecsFromComplexSchur (n : int, t : RealArray.array, z : RealArray.array,
                                   vals : TensorDtype.complex128 array, balScale : RealArray.array)
    : Tensor.c128 =
    let
      val uOut = RealArray.array (2 * n * n, 0.0)
      fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
      fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) = let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
      val normTVal = S.scaledF64Norm (2 * n * n, fn i => RealArray.sub (t, i))
      val smin = Real.max (1.0e~300, machEps * normTVal * 1.0e~2)

      fun loop j =
        if j >= n then ()
        else
          let
            val lamC = C.cConj (Array.sub (vals, j))
            val y = Array.array (n, C.cZero ())
            val () = Array.update (y, j, C.cOne ())
            fun solveDn i =
              if i >= n then ()
              else
                let
                  fun rhs (k, acc) = if k >= i then acc else
                    rhs (k + 1, C.cAdd (acc, C.cMul (C.cConj (getZ (t, k, i)), Array.sub (y, k))))
                  val r = C.cNeg (rhs (j, C.cZero ()))
                  val diag = C.cSub (C.cConj (getZ (t, i, i)), lamC)
                  val safeD = if C.cAbs diag < smin then {re = smin, im = 0.0} else diag
                in Array.update (y, i, C.cDiv (r, safeD)); solveDn (i + 1) end
            val () = solveDn (j + 1)
            val () = scaleDownComplexVec (n, y)
            val vec = Array.tabulate (n, fn r =>
              let
                fun dot (k, acc) = if k >= n then acc else
                  dot (k + 1, C.cAdd (acc, C.cMul (getZ (z, r, k), Array.sub (y, k))))
              in cScale (1.0 / RealArray.sub (balScale, r), dot (j, C.cZero ())) end)
            val () = normalizeComplexCol (n, vec)
            fun wr r = if r >= n then () else (setZ (uOut, r, j, Array.sub (vec, r)); wr (r + 1))
          in wr 0; loop (j + 1) end
      val () = loop 0
    in
      S.c128ArrToTensor (n, n, uOut)
    end

  fun eigBothReal2DF64 (a : Tensor.f64)
    : {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128} =
    let
      val () = C.checkFinite ("eigBoth", a)
      val n = case I.shape a of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "eigBoth: matrix must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "eigBoth: expected 2-D matrix")
    in
      if n = 0 then
        {values = Tensor.zeros TensorDtype.c128 [0],
         leftVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         rightVectors = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val h = S.f64ToArr a
          val balScale = gebalF64 (n, h)
          val {t, z, vals} = schurRealArr (true, n, h)
          val vr = eigvecsFromRealSchur (n, t, z, vals, balScale)
          val vl = leftEigvecsFromRealSchur (n, t, z, vals, balScale)
          val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (vals, i) | _ => C.cZero ())
        in
          {values = valVec, leftVectors = vl, rightVectors = vr}
        end
    end

  fun eigBothComplex2DC128 (a : Tensor.c128)
    : {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128} =
    let
      val () = C.checkFinite ("eigBothComplex", a)
      val n = case I.shape a of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "eigBothComplex: matrix must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "eigBothComplex: expected 2-D matrix")
    in
      if n = 0 then
        {values = Tensor.zeros TensorDtype.c128 [0],
         leftVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         rightVectors = Tensor.zeros TensorDtype.c128 [0, 0]}
      else
        let
          val h = S.c128ToArr a
          val balScale = gebalC128 (n, h)
          val {t, z, vals} = schurComplexArr (true, n, h)
          val vr = eigvecsFromComplexSchur (n, t, z, vals, balScale)
          val vl = leftEigvecsFromComplexSchur (n, t, z, vals, balScale)
          val valVec = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (vals, i) | _ => C.cZero ())
        in
          {values = valVec, leftVectors = vl, rightVectors = vr}
        end
    end

  fun trsnaReal2DF64 (tIn : Tensor.f64, zIn : Tensor.f64) : {s : Tensor.f64, sep : Tensor.f64} =
    let
      val () = C.checkFinite ("trsnaReal", tIn)
      val () = C.checkFinite ("trsnaReal", zIn)
      val n = case I.shape tIn of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "trsnaReal: t must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "trsnaReal: t must be 2-D")
      val () = if I.shape zIn <> [n, n] then TensorError.fail (TensorError.ShapeMismatch, "trsnaReal: z shape mismatch") else ()
    in
      if n = 0 then {s = Tensor.zeros TensorDtype.f64 [0], sep = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          val tArr = S.f64ToArr tIn
          val zArr = S.f64ToArr zIn
          val unitBal = RealArray.array (n, 1.0)
          val vals = eigsOfRealSchur (n, tArr)
          val vr = eigvecsFromRealSchur (n, tArr, zArr, vals, unitBal)
          val vl = leftEigvecsFromRealSchur (n, tArr, zArr, vals, unitBal)
          val sArr = RealArray.array (n, 0.0)
          val sepArr = RealArray.array (n, 0.0)
          fun computeOne j =
            if j >= n then ()
            else
              let
                val isPair = j + 1 < n andalso Real.abs (RealArray.sub (tArr, (j + 1) * n + j)) > 0.0
                fun dotUV col =
                  let fun lp (r, acc) = if r >= n then acc else
                        lp (r + 1, C.cAdd (acc, C.cMul (C.cConj (Tensor.get (vl, [r, col])), Tensor.get (vr, [r, col]))))
                  in Real.min (1.0, C.cAbs (lp (0, C.cZero ()))) end
                val sj = dotUV j
                (* Compute separation by swapping block at j to top-left on a fresh copy *)
                val sepJ =
                  if (isPair andalso n = 2) orelse n = 1 then 0.0
                  else
                    let
                      val tCp = S.f64ToArr tIn
                      val zCp = S.f64ToArr zIn
                      fun moveUp pos =
                        if pos <= 0 then ()
                        else
                          let
                            val prev = if pos >= 2 andalso Real.abs (RealArray.sub (tCp, (pos - 1) * n + (pos - 2))) > 0.0 then pos - 2 else pos - 1
                            val n1 = pos - prev
                            val n2 = if pos + 1 < n andalso Real.abs (RealArray.sub (tCp, (pos + 1) * n + pos)) > 0.0 then 2 else 1
                          in swapRealSchurBlocks (n, tCp, zCp, prev, n1, n2); moveUp prev end
                      val () = moveUp j
                      val blkSz = if isPair then 2 else 1
                      val rem = n - blkSz
                      val t11 = RealArray.tabulate (blkSz * blkSz, fn idx => RealArray.sub (tCp, (idx div blkSz) * n + (idx mod blkSz)))
                      val t22 = RealArray.tabulate (rem * rem, fn idx => RealArray.sub (tCp, (blkSz + idx div rem) * n + (blkSz + idx mod rem)))
                      val dimS = blkSz * rem
                      fun opSyl v = RealArray.vector (solveRealSchurSylvester (blkSz, t11, rem, t22, RealArray.tabulate (dimS, fn i => RealVector.sub (v, i))))
                      fun flipT (m, arr) = RealArray.tabulate (m * m, fn idx =>
                        let val r = idx div m val c = idx mod m in RealArray.sub (arr, (m - 1 - c) * m + (m - 1 - r)) end)
                      val t11TF = flipT (blkSz, t11)
                      val t22TF = flipT (rem, t22)
                      fun adjSyl v =
                        let
                          val vF = RealArray.tabulate (dimS, fn idx =>
                            let val r = idx div rem val c = idx mod rem in RealVector.sub (v, (blkSz - 1 - r) * rem + (rem - 1 - c)) end)
                          val yF = solveRealSchurSylvester (blkSz, t11TF, rem, t22TF, vF)
                        in RealVector.tabulate (dimS, fn idx =>
                             let val r = idx div rem val c = idx mod rem in RealArray.sub (yF, (blkSz - 1 - r) * rem + (rem - 1 - c)) end) end
                      val est = C.hagerHigham1NormReal (dimS, opSyl, adjSyl)
                    in if est > 0.0 andalso Real.isFinite est then 1.0 / est else 0.0 end
              in
                if isPair then
                  (RealArray.update (sArr, j, sj); RealArray.update (sArr, j + 1, sj);
                   RealArray.update (sepArr, j, sepJ); RealArray.update (sepArr, j + 1, sepJ);
                   computeOne (j + 2))
                else
                  (RealArray.update (sArr, j, sj); RealArray.update (sepArr, j, sepJ);
                   computeOne (j + 1))
              end
          val () = computeOne 0
        in
          {s = I.fromRealVector ([n], RealArray.vector sArr),
           sep = I.fromRealVector ([n], RealArray.vector sepArr)}
        end
    end

  fun trsnaComplex2DC128 (tIn : Tensor.c128, zIn : Tensor.c128) : {s : Tensor.f64, sep : Tensor.f64} =
    let
      val () = C.checkFinite ("trsnaComplex", tIn)
      val () = C.checkFinite ("trsnaComplex", zIn)
      val n = case I.shape tIn of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "trsnaComplex: t must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "trsnaComplex: t must be 2-D")
      val () = if I.shape zIn <> [n, n] then TensorError.fail (TensorError.ShapeMismatch, "trsnaComplex: z shape mismatch") else ()
    in
      if n = 0 then {s = Tensor.zeros TensorDtype.f64 [0], sep = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          val tArr = S.c128ToArr tIn
          val zArr = S.c128ToArr zIn
          val unitBal = RealArray.array (n, 1.0)
          fun getZ (arr, r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          val vals = Array.tabulate (n, fn i => getZ (tArr, i, i))
          val vr = eigvecsFromComplexSchur (n, tArr, zArr, vals, unitBal)
          val vl = leftEigvecsFromComplexSchur (n, tArr, zArr, vals, unitBal)
          val sArr = RealArray.array (n, 0.0)
          val sepArr = RealArray.array (n, 0.0)
          fun computeOne j =
            if j >= n then ()
            else
              let
                fun lp (r, acc) = if r >= n then acc else
                  lp (r + 1, C.cAdd (acc, C.cMul (C.cConj (Tensor.get (vl, [r, j])), Tensor.get (vr, [r, j]))))
                val sj = Real.min (1.0, C.cAbs (lp (0, C.cZero ())))
                val sepJ =
                  if n = 1 then 0.0
                  else
                    let
                      val tCp = S.c128ToArr tIn
                      val zCp = S.c128ToArr zIn
                      fun bubble pos = if pos <= 0 then () else (swapComplexSchur1x1 (n, tCp, zCp, pos - 1); bubble (pos - 1))
                      val () = bubble j
                      val rem = n - 1
                      val t11 = RealArray.array (2, 0.0)
                      val d0 = getZ (tCp, 0, 0)
                      val () = (RealArray.update (t11, 0, #re d0); RealArray.update (t11, 1, #im d0))
                      val t22 = RealArray.array (2 * rem * rem, 0.0)
                      val () =
                        let fun lpR r = if r >= rem then () else
                              let fun lpC c = if c >= rem then () else
                                    let val z = getZ (tCp, 1 + r, 1 + c) val p = 2 * (r * rem + c)
                                    in RealArray.update (t22, p, #re z); RealArray.update (t22, p + 1, #im z); lpC (c + 1) end
                              in lpC 0; lpR (r + 1) end
                        in lpR 0 end
                      fun vecToArr v =
                        let val a = RealArray.array (2 * rem, 0.0)
                            fun lp i = if i >= rem then () else
                              let val z = Vector.sub (v, i) in RealArray.update (a, 2 * i, #re z); RealArray.update (a, 2 * i + 1, #im z); lp (i + 1) end
                        in lp 0; a end
                      fun arrToVec a = Vector.tabulate (rem, fn i => {re = RealArray.sub (a, 2 * i), im = RealArray.sub (a, 2 * i + 1)})
                      fun opSyl v = arrToVec (solveComplexSchurSylvester (1, t11, rem, t22, vecToArr v))
                      val t11H = RealArray.fromList [#re d0, ~(#im d0)]
                      val t22HF = RealArray.array (2 * rem * rem, 0.0)
                      val () =
                        let fun lpR r = if r >= rem then () else
                              let fun lpC c = if c >= rem then () else
                                    let val sp = 2 * ((rem - 1 - c) * rem + (rem - 1 - r)) val dp = 2 * (r * rem + c)
                                    in RealArray.update (t22HF, dp, RealArray.sub (t22, sp));
                                       RealArray.update (t22HF, dp + 1, ~(RealArray.sub (t22, sp + 1))); lpC (c + 1) end
                              in lpC 0; lpR (r + 1) end
                        in lpR 0 end
                      fun adjSyl v =
                        let
                          val vF = vecToArr (Vector.tabulate (rem, fn i => Vector.sub (v, rem - 1 - i)))
                          val yF = solveComplexSchurSylvester (1, t11H, rem, t22HF, vF)
                        in Vector.tabulate (rem, fn i => let val p = 2 * (rem - 1 - i) in {re = RealArray.sub (yF, p), im = RealArray.sub (yF, p + 1)} end) end
                      val est = C.hagerHigham1NormC128 (rem, opSyl, adjSyl)
                    in if est > 0.0 andalso Real.isFinite est then 1.0 / est else 0.0 end
              in
                RealArray.update (sArr, j, sj);
                RealArray.update (sepArr, j, sepJ);
                computeOne (j + 1)
              end
          val () = computeOne 0
        in
          {s = I.fromRealVector ([n], RealArray.vector sArr),
           sep = I.fromRealVector ([n], RealArray.vector sepArr)}
        end
    end

  (* ---- Quadratic & Polynomial Eigenvalue Problems (`qep`, `pep`, `F02`) ---- *)

  fun qep2DF64 (mMat : Tensor.f64, cMat : Tensor.f64, kMat : Tensor.f64)
    : {alpha : Tensor.c128, beta : Tensor.f64,
       rightVectors : Tensor.c128, leftVectors : Tensor.c128,
       backwardErrors : Tensor.f64} =
    let
      val () = C.checkFinite ("qep", mMat)
      val () = C.checkFinite ("qep", cMat)
      val () = C.checkFinite ("qep", kMat)
      val n = case I.shape mMat of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "qep: M must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "qep: M must be 2-D")
      val () = if I.shape cMat <> [n, n] orelse I.shape kMat <> [n, n] then
                 TensorError.fail (TensorError.ShapeMismatch, "qep: M, C, K must have identical square shape [n, n]")
               else ()
      val n2 = 2 * n
    in
      if n = 0 then
        {alpha = Tensor.zeros TensorDtype.c128 [0],
         beta = Tensor.zeros TensorDtype.f64 [0],
         rightVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         leftVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         backwardErrors = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          (* Fan-Lin-Van Dooren optimal tropical scaling *)
          val nm = Blas.geNorm Blas.MatNormFro mMat
          val nc = Blas.geNorm Blas.MatNormFro cMat
          val nk = Blas.geNorm Blas.MatNormFro kMat
          val (gamma, delta) =
            if nm > 0.0 andalso nk > 0.0 then
              let
                val g = Math.sqrt (nk / nm)
                val d = 2.0 / (nk + nc * g)
              in (g, d) end
            else
              (1.0, 1.0 / Real.max (1.0, Real.max (nm, Real.max (nc, nk))))
          val sM = delta * gamma * gamma
          val sC = delta * gamma
          val sK = delta
          (* Companion pencil A_p = [[0, I], [-K_s, -C_s]], B_p = [[I, 0], [0, M_s]] *)
          val aPen = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [i, j] =>
            if i < n then (if j = n + i then 1.0 else 0.0)
            else if j < n then ~(sK * Tensor.get (kMat, [i - n, j]))
            else ~(sC * Tensor.get (cMat, [i - n, j - n])) | _ => 0.0)
          val bPen = Tensor.tabulate TensorDtype.f64 ([n2, n2], fn [i, j] =>
            if i < n then (if j = i then 1.0 else 0.0)
            else if j >= n then sM * Tensor.get (mMat, [i - n, j - n])
            else 0.0 | _ => 0.0)
          val {alpha = al0, beta = be0, rightVectors = vr0, leftVectors = vl0Opt} = eigGenReal2DF64 (aPen, bPen)
          val vl0 = case vl0Opt of SOME v => v | NONE => Tensor.zeros TensorDtype.c128 [n2, n2]
          val mC = Tensor.cast TensorDtype.c128 mMat
          val cC = Tensor.cast TensorDtype.c128 cMat
          val kC = Tensor.cast TensorDtype.c128 kMat
          val alOut = Array.array (n2, C.cZero ())
          val beOut = RealArray.array (n2, 0.0)
          val vrOut = RealArray.array (2 * n * n2, 0.0)
          val vlOut = RealArray.array (2 * n * n2, 0.0)
          val berrOut = RealArray.array (n2, 0.0)
          fun setCol (arr, col, vec : TensorDtype.complex128 array) =
            let fun lp r = if r >= n then () else
                  let val z = Array.sub (vec, r) val p = 2 * (r * n2 + col)
                  in RealArray.update (arr, p, #re z); RealArray.update (arr, p + 1, #im z); lp (r + 1) end
            in lp 0 end

          fun proc j =
            if j >= n2 then ()
            else
              let
                val alRaw = cScale (gamma, Tensor.get (al0, [j]))
                val beRaw = Tensor.get (be0, [j])
                val abNrm = C.cHypot (C.cAbs alRaw, Real.abs beRaw)
                val (alJ, beJ) =
                  if abNrm > 0.0 then (cScale (1.0 / abNrm, alRaw), beRaw / abNrm)
                  else (C.cZero (), 0.0)
                (* Pick larger half of right eigenvector [x; mu*x] *)
                val topV = Array.tabulate (n, fn i => Tensor.get (vr0, [i, j]))
                val botV = Array.tabulate (n, fn i => Tensor.get (vr0, [n + i, j]))
                val nTop = S.scaledC128Norm (n, fn i => Array.sub (topV, i))
                val nBot = S.scaledC128Norm (n, fn i => Array.sub (botV, i))
                val xVec = if nTop >= nBot then topV else botV
                val () = normalizeComplexCol (n, xVec)
                (* Bottom half of left eigenvector [u1; u2] satisfies u2^H (lam^2 M + lam C + K) = 0 *)
                val yVec = Array.tabulate (n, fn i => Tensor.get (vl0, [n + i, j]))
                val () = normalizeComplexCol (n, yVec)

                (* Compute Tisseur relative backward error & optional 1-step Newton polish for finite eigenpairs *)
                fun evalBerr (al : TensorDtype.complex128, be : real, xv : TensorDtype.complex128 array) : real =
                  let
                    val al2 = C.cMul (al, al)
                    val alBe = cScale (be, al)
                    val be2 = {re = be * be, im = 0.0}
                    val res = Array.tabulate (n, fn i =>
                      let
                        fun dot (c, acc) = if c >= n then acc else
                          let
                            val xc = Array.sub (xv, c)
                            val mij = Tensor.get (mMat, [i, c])
                            val cij = Tensor.get (cMat, [i, c])
                            val kij = Tensor.get (kMat, [i, c])
                            val p = C.cAdd (C.cAdd (cScale (mij, al2), cScale (cij, alBe)), cScale (kij, be2))
                          in dot (c + 1, C.cAdd (acc, C.cMul (p, xc))) end
                      in dot (0, C.cZero ()) end)
                    val rNrm = S.scaledC128Norm (n, fn i => Array.sub (res, i))
                    val xNrm = S.scaledC128Norm (n, fn i => Array.sub (xv, i))
                    val aAbs = C.cAbs al
                    val bAbs = Real.abs be
                    val denom = (aAbs * aAbs * nm + aAbs * bAbs * nc + bAbs * bAbs * nk) * xNrm
                  in
                    if denom > 0.0 then rNrm / denom else 0.0
                  end
                val berr0 = evalBerr (alJ, beJ, xVec)
                (* 1-step Rayleigh/Newton polish if finite and berr > 64*eps *)
                val (alFinal, beFinal, berrFinal) =
                  if Real.abs beJ > 1.0e~12 andalso berr0 > 64.0 * machEps then
                    let
                      val lam = cScale (1.0 / beJ, alJ)
                      val xTen = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (xVec, i) | _ => C.cZero ())
                      val yTen = Tensor.tabulate TensorDtype.c128 ([n], fn [i] => Array.sub (yVec, i) | _ => C.cZero ())
                      val mx = Blas.mv (mC, xTen)
                      val cx = Blas.mv (cC, xTen)
                      val kx = Blas.mv (kC, xTen)
                      (* Residual r = (lam^2 M + lam C + K) x, derivative d = (2 lam M + C) x *)
                      val lam2 = C.cMul (lam, lam)
                      fun dotY (v : Tensor.c128) =
                        let fun lp (i, acc) = if i >= n then acc else
                              lp (i + 1, C.cAdd (acc, C.cMul (C.cConj (Tensor.get (yTen, [i])), Tensor.get (v, [i]))))
                        in lp (0, C.cZero ()) end
                      val ym = dotY mx and yc = dotY cx and yk = dotY kx
                      val num = C.cAdd (C.cAdd (C.cMul (lam2, ym), C.cMul (lam, yc)), yk)
                      val den = C.cAdd (C.cMul (cScale (2.0, lam), ym), yc)
                    in
                      if C.cAbs den > machEps * (C.cAbs ym * C.cAbs lam + C.cAbs yc) then
                        let
                          val lamNew = C.cSub (lam, C.cDiv (num, den))
                          val scNew = C.cHypot (C.cAbs lamNew, 1.0)
                          val alNew = cScale (1.0 / scNew, lamNew)
                          val beNew = 1.0 / scNew
                          val berrNew = evalBerr (alNew, beNew, xVec)
                        in
                          if berrNew < berr0 then (alNew, beNew, berrNew) else (alJ, beJ, berr0)
                        end
                      else (alJ, beJ, berr0)
                    end
                  else (alJ, beJ, berr0)
              in
                Array.update (alOut, j, alFinal);
                RealArray.update (beOut, j, beFinal);
                setCol (vrOut, j, xVec);
                setCol (vlOut, j, yVec);
                RealArray.update (berrOut, j, berrFinal);
                proc (j + 1)
              end
          val () = proc 0
        in
          {alpha = Tensor.tabulate TensorDtype.c128 ([n2], fn [i] => Array.sub (alOut, i) | _ => C.cZero ()),
           beta = I.fromRealVector ([n2], RealArray.vector beOut),
           rightVectors = S.c128ArrToTensor (n, n2, vrOut),
           leftVectors = S.c128ArrToTensor (n, n2, vlOut),
           backwardErrors = I.fromRealVector ([n2], RealArray.vector berrOut)}
        end
    end

  fun pep2DF64 (coeffs : Tensor.f64 list)
    : {alpha : Tensor.c128, beta : Tensor.f64,
       rightVectors : Tensor.c128, backwardErrors : Tensor.f64} =
    let
      val d = List.length coeffs - 1
      val () = if d < 1 then TensorError.fail (TensorError.InvalidShape, "pep: requires at least 2 coefficient matrices [A_0, A_1, ...]") else ()
      val () = List.app (fn a => C.checkFinite ("pep", a)) coeffs
      val a0 = List.hd coeffs
      val n = case I.shape a0 of [r, c] => if r = c then r else TensorError.fail (TensorError.ShapeMismatch, "pep: matrices must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "pep: matrices must be 2-D")
      val () = List.app (fn a => if I.shape a <> [n, n] then TensorError.fail (TensorError.ShapeMismatch, "pep: all coefficient matrices must have shape [n, n]") else ()) coeffs
      val dn = d * n
    in
      if n = 0 then
        {alpha = Tensor.zeros TensorDtype.c128 [0],
         beta = Tensor.zeros TensorDtype.f64 [0],
         rightVectors = Tensor.zeros TensorDtype.c128 [0, 0],
         backwardErrors = Tensor.zeros TensorDtype.f64 [0]}
      else
        let
          val cArr = Array.fromList coeffs
          val norms = RealArray.tabulate (d + 1, fn k => Blas.geNorm Blas.MatNormFro (Array.sub (cArr, k)))
          val n0 = RealArray.sub (norms, 0)
          val nd = RealArray.sub (norms, d)
          val gamma = if n0 > 0.0 andalso nd > 0.0 then Math.pow (n0 / nd, 1.0 / Real.fromInt d) else 1.0
          val maxSc =
            let fun lp (k, mx, gPow) = if k > d then mx else lp (k + 1, Real.max (mx, RealArray.sub (norms, k) * gPow), gPow * gamma)
            in lp (0, 0.0, 1.0) end
          val delta = if maxSc > 0.0 then 1.0 / maxSc else 1.0
          val gPows = RealArray.tabulate (d + 1, fn k => delta * Math.pow (gamma, Real.fromInt k))
          (* Companion pencil (A_p, B_p) of size dn x dn *)
          val aPen = Tensor.tabulate TensorDtype.f64 ([dn, dn], fn [i, j] =>
            if i < (d - 1) * n then (if j = i + n then 1.0 else 0.0)
            else
              let
                val blk = j div n
                val col = j mod n
                val row = i - (d - 1) * n
              in ~(RealArray.sub (gPows, blk) * Tensor.get (Array.sub (cArr, blk), [row, col])) end | _ => 0.0)
          val bPen = Tensor.tabulate TensorDtype.f64 ([dn, dn], fn [i, j] =>
            if i < (d - 1) * n then (if j = i then 1.0 else 0.0)
            else if j >= (d - 1) * n then
              RealArray.sub (gPows, d) * Tensor.get (Array.sub (cArr, d), [i - (d - 1) * n, j - (d - 1) * n])
            else 0.0 | _ => 0.0)
          val {alpha = al0, beta = be0, rightVectors = vr0, ...} = eigGenReal2DF64 (aPen, bPen)
          val alOut = Array.array (dn, C.cZero ())
          val beOut = RealArray.array (dn, 0.0)
          val vrOut = RealArray.array (2 * n * dn, 0.0)
          val berrOut = RealArray.array (dn, 0.0)

          fun proc j =
            if j >= dn then ()
            else
              let
                val alRaw = cScale (gamma, Tensor.get (al0, [j]))
                val beRaw = Tensor.get (be0, [j])
                val abNrm = C.cHypot (C.cAbs alRaw, Real.abs beRaw)
                val (alJ, beJ) = if abNrm > 0.0 then (cScale (1.0 / abNrm, alRaw), beRaw / abNrm) else (C.cZero (), 0.0)
                (* Pick the block of size n with largest norm in vr0[:, j] *)
                fun bestBlk (b, bestB, bestN) =
                  if b >= d then bestB
                  else
                    let val nm = S.scaledC128Norm (n, fn i => Tensor.get (vr0, [b * n + i, j]))
                    in if nm > bestN then bestBlk (b + 1, b, nm) else bestBlk (b + 1, bestB, bestN) end
                val bIdx = bestBlk (0, 0, ~1.0)
                val xVec = Array.tabulate (n, fn i => Tensor.get (vr0, [bIdx * n + i, j]))
                val () = normalizeComplexCol (n, xVec)
                (* Homogeneous polynomial backward error:
                   P(al, be) = sum_{k=0}^d al^k * be^(d-k) * A_k *)
                val alPows = Array.array (d + 1, C.cOne ())
                val bePows = RealArray.array (d + 1, 1.0)
                val () =
                  let
                    fun mk k = if k > d then () else
                      (Array.update (alPows, k, C.cMul (Array.sub (alPows, k - 1), alJ));
                       RealArray.update (bePows, k, RealArray.sub (bePows, k - 1) * beJ);
                       mk (k + 1))
                  in mk 1 end
                val res = Array.tabulate (n, fn i =>
                  let
                    fun sumK (k, acc) =
                      if k > d then acc
                      else
                        let
                          val coef = cScale (RealArray.sub (bePows, d - k), Array.sub (alPows, k))
                          val ak = Array.sub (cArr, k)
                          fun dot (c, s) = if c >= n then s else
                            dot (c + 1, C.cAdd (s, cScale (Tensor.get (ak, [i, c]), Array.sub (xVec, c))))
                        in sumK (k + 1, C.cAdd (acc, C.cMul (coef, dot (0, C.cZero ())))) end
                  in sumK (0, C.cZero ()) end)
                val rNrm = S.scaledC128Norm (n, fn i => Array.sub (res, i))
                val xNrm = S.scaledC128Norm (n, fn i => Array.sub (xVec, i))
                val aAbs = C.cAbs alJ and bAbs = Real.abs beJ
                fun denSum (k, acc) = if k > d then acc else
                  denSum (k + 1, acc + Math.pow (aAbs, Real.fromInt k) * Math.pow (bAbs, Real.fromInt (d - k)) * RealArray.sub (norms, k))
                val denom = denSum (0, 0.0) * xNrm
                val berr = if denom > 0.0 then rNrm / denom else 0.0
                val () = Array.update (alOut, j, alJ)
                val () = RealArray.update (beOut, j, beJ)
                val () = RealArray.update (berrOut, j, berr)
                fun wr r = if r >= n then () else
                  let val z = Array.sub (xVec, r) val p = 2 * (r * dn + j)
                  in RealArray.update (vrOut, p, #re z); RealArray.update (vrOut, p + 1, #im z); wr (r + 1) end
              in wr 0; proc (j + 1) end
          val () = proc 0
        in
          {alpha = Tensor.tabulate TensorDtype.c128 ([dn], fn [i] => Array.sub (alOut, i) | _ => C.cZero ()),
           beta = I.fromRealVector ([dn], RealArray.vector beOut),
           rightVectors = S.c128ArrToTensor (n, dn, vrOut),
           backwardErrors = I.fromRealVector ([dn], RealArray.vector berrOut)}
        end
    end
end
