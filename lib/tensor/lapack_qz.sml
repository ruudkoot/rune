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
end
