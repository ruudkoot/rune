(* Series convergence acceleration (Wynn epsilon, Levin u/t/d, van Wijngaarden
   Euler), Clenshaw Chebyshev summation, and numerical inverse Laplace
   transforms (Fixed Talbot, de Hoog-Knight-Stokes Crump qd, and Weeks
   Laguerre-FFT). *)

(* Implements: SERIES *)
structure Series :> SERIES =
struct
  type accel_result = {
    value : real,
    absError : real,
    termsUsed : int,
    converged : bool
  }

  type laplace_result = {
    value : real,
    absError : real,
    evaluations : int,
    converged : bool
  }

  val epsMach = FloatConst.machineEps
  val oflow = FloatConst.maxFinite
  val uflow = FloatConst.minNormalPos

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, whereName, "non-finite real value")

  fun checkFiniteVec (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else MathError.raiseError (MathError.Domain, whereName, "non-finite vector entry")

  fun checkFiniteC (whereName : string, z : Complex.t) : Complex.t =
    if Complex.isFinite z then z
    else MathError.raiseError (MathError.Domain, whereName, "non-finite complex value")

  (* ---- Wynn's epsilon algorithm ---- *)

  fun wynnEpsilon (partialSums : RealVector.vector) : accel_result =
    let
      val nFull = RealVector.length partialSums
      val () =
        if nFull = 0 then
          MathError.raiseError (MathError.Domain, "Series.wynnEpsilon", "empty partial-sum vector")
        else checkFiniteVec ("Series.wynnEpsilon", partialSums)
    in
      if nFull = 1 then
        {value = RealVector.sub (partialSums, 0), absError = oflow, termsUsed = 1, converged = false}
      else
        let
          (* Keep at most the trailing 80 partial sums to bound memory and avoid roundoff blowup *)
          val maxN = 80
          val offset = if nFull > maxN then nFull - maxN else 0
          val n = nFull - offset
          val sLast = RealVector.sub (partialSums, nFull - 1)
          val sPrev = RealVector.sub (partialSums, nFull - 2)
          val baseDiff = Real.abs (sLast - sPrev)
          val bestVal = ref sLast
          val bestErr = ref baseDiff
          val bestTerms = ref nFull

          val colPrev2 = RealArray.array (n, 0.0)
          val colPrev1 = RealArray.tabulate (n, fn i => RealVector.sub (partialSums, offset + i))

          fun buildCol (m : int, prev2 : RealArray.array, prev1 : RealArray.array) =
            if m >= n then ()
            else
              let
                val len = n - m
                val cur = RealArray.array (len, 0.0 / 0.0)
                val anyFinite = ref false
                fun fill k =
                  if k >= len then ()
                  else
                    let
                      val e0 = RealArray.sub (prev1, k)
                      val e1 = RealArray.sub (prev1, k + 1)
                      val ePrev = RealArray.sub (prev2, k + 1)
                    in
                      if Real.isFinite e0 andalso Real.isFinite e1 andalso Real.isFinite ePrev then
                        let
                          val diff = e1 - e0
                          val scale = Real.max (Real.abs e0, Real.abs e1)
                        in
                          if Real.abs diff <= 2.0 * epsMach * scale + uflow then
                            (* Converged on this diagonal! *)
                            (if (m mod 2) = 1 then
                               let
                                 val errEst = Real.abs diff + 4.0 * epsMach * scale
                               in
                                 if errEst < !bestErr then
                                   (bestVal := e1; bestErr := errEst; bestTerms := offset + k + m + 1)
                                 else ()
                               end
                             else ();
                             fill (k + 1))
                          else
                            let
                              val v = ePrev + 1.0 / diff
                            in
                              if Real.isFinite v then
                                (RealArray.update (cur, k, v);
                                 anyFinite := true)
                              else ();
                              fill (k + 1)
                            end
                        end
                      else
                        fill (k + 1)
                    end
                val () = fill 0
                val () =
                  if (m mod 2) = 0 then
                    let
                      fun checkEven k =
                        if k >= len then ()
                        else
                          let
                            val v = RealArray.sub (cur, k)
                            val vp = RealArray.sub (prev2, k + 1)
                          in
                            if Real.isFinite v andalso Real.isFinite vp then
                              let
                                val errVert = Real.abs (v - vp)
                                val errHoriz =
                                  if k > 0 andalso Real.isFinite (RealArray.sub (cur, k - 1)) then
                                    Real.abs (v - RealArray.sub (cur, k - 1))
                                  else errVert
                                val errEst = Real.max (Real.max (errVert, errHoriz), 4.0 * epsMach * Real.abs v)
                              in
                                if errEst < !bestErr then
                                  (bestVal := v; bestErr := errEst; bestTerms := offset + k + m + 1)
                                else ()
                              end
                            else ();
                            checkEven (k + 1)
                          end
                    in
                      checkEven 0
                    end
                  else ()
              in
                if !anyFinite then buildCol (m + 1, prev1, cur)
                else ()
              end
          val () = buildCol (1, colPrev2, colPrev1)
          val bv = !bestVal
          val be = !bestErr
          val tol = 1.0e~4 * Real.max (1.0, Real.abs bv)
          val isConv =
            Real.isFinite bv andalso Real.isFinite be
            andalso be <= tol
            andalso (be <= 1.0e~12 * Real.max (1.0, Real.abs bv) orelse be <= 0.5 * baseDiff + 1.0e~14)
        in
          {value = bv, absError = be, termsUsed = !bestTerms, converged = isConv}
        end
    end

  (* ---- Levin u-, t-, and d-transforms (Weniger overflow-free recursion) ---- *)

  datatype levin_variant = LevinU | LevinT | LevinD

  fun levinCore (whereName : string, variant : levin_variant, terms : RealVector.vector) : accel_result =
    let
      val nFull = RealVector.length terms
      val () =
        if nFull = 0 then
          MathError.raiseError (MathError.Domain, whereName, "empty terms vector")
        else checkFiniteVec (whereName, terms)
      (* Compensated partial sums of all terms *)
      val pSums = RealArray.array (nFull, 0.0)
      fun buildSums (i, s, c) =
        if i >= nFull then ()
        else
          let
            val t = RealVector.sub (terms, i)
            val (s', e) = DotAcc.twoSum (s, t)
            val c' = c + e
          in
            RealArray.update (pSums, i, s' + c');
            buildSums (i + 1, s', c')
          end
      val () = buildSums (0, 0.0, 0.0)
      val rawSum = RealArray.sub (pSums, nFull - 1)
    in
      if nFull = 1 then
        {value = rawSum, absError = Real.abs rawSum, termsUsed = 1, converged = false}
      else
        let
          (* Effective available indices for Levin table *)
          val mAvail = case variant of LevinD => nFull - 1 | _ => nFull
          val maxM = 60
          val startIdx = if mAvail > maxM then mAvail - maxM else 0
          val m = mAvail - startIdx
          val beta = 1.0

          (* Filter non-zero remainders from the trailing window *)
          val sArr = RealArray.array (m, 0.0)
          val wArr = RealArray.array (m, 0.0)
          val idxArr = Array.array (m, 0)
          fun collect (k, cnt) =
            if k >= m then cnt
            else
              let
                val j = startIdx + k
                val w =
                  case variant of
                    LevinU => (Real.fromInt j + beta) * RealVector.sub (terms, j)
                  | LevinT => RealVector.sub (terms, j)
                  | LevinD => RealVector.sub (terms, j + 1)
              in
                if Real.abs w > uflow then
                  (RealArray.update (sArr, cnt, RealArray.sub (pSums, j));
                   RealArray.update (wArr, cnt, w);
                   Array.update (idxArr, cnt, j);
                   collect (k + 1, cnt + 1))
                else
                  collect (k + 1, cnt)
              end
          val len = collect (0, 0)
        in
          if len <= 1 then
            let
              val err = Real.abs (RealVector.sub (terms, nFull - 1))
            in
              {value = rawSum, absError = err, termsUsed = nFull,
               converged = err <= 1.0e~12 * Real.max (1.0, Real.abs rawSum)}
            end
          else
            let
              (* Shift partial sums by sShift = S_{len-1} to eliminate O(1) constant cancellation *)
              val sShift = RealArray.sub (sArr, len - 1)
              val numArr = RealArray.tabulate (len, fn i =>
                (RealArray.sub (sArr, i) - sShift) / RealArray.sub (wArr, i))
              val denArr = RealArray.tabulate (len, fn i => 1.0 / RealArray.sub (wArr, i))
              (* Propagated noise weights for roundoff error estimation *)
              val nNoise = RealArray.tabulate (len, fn i =>
                Real.abs (RealArray.sub (sArr, i) - sShift) / Real.abs (RealArray.sub (wArr, i)))
              val dNoise = RealArray.tabulate (len, fn i => Real.abs (1.0 / RealArray.sub (wArr, i)))

              val lastTermErr = Real.abs (RealVector.sub (terms, nFull - 1))
              val bestVal = ref rawSum
              val bestErr = ref lastTermErr
              val bestTerms = ref nFull

              (* Build orders k = 1 .. len - 1 and scan all columns j for minimum trunc + roundoff error *)
              fun stepOrder (k : int, num : RealArray.array, den : RealArray.array,
                             nNs : RealArray.array, dNs : RealArray.array) =
                if k >= len then ()
                else
                  let
                    val curLen = len - k
                    val numNext = RealArray.array (curLen, 0.0)
                    val denNext = RealArray.array (curLen, 0.0)
                    val nNsNext = RealArray.array (curLen, 0.0)
                    val dNsNext = RealArray.array (curLen, 0.0)
                    val fk = Real.fromInt k
                    fun fill j =
                      if j >= curLen then ()
                      else
                        let
                          val bnj = beta + Real.fromInt (Array.sub (idxArr, j))
                          val ratio =
                            if k = 1 then 1.0
                            else
                              let
                                val bnjk = bnj + fk
                                val f1 = bnj / bnjk
                                val f2 = (bnjk - 1.0) / bnjk
                              in
                                if k = 2 then f1
                                else f1 * Math.pow (f2, Real.fromInt (k - 2))
                              end
                          val nVal = RealArray.sub (num, j + 1) - ratio * RealArray.sub (num, j)
                          val dVal = RealArray.sub (den, j + 1) - ratio * RealArray.sub (den, j)
                          val nnVal = RealArray.sub (nNs, j + 1) + Real.abs ratio * RealArray.sub (nNs, j)
                          val dnVal = RealArray.sub (dNs, j + 1) + Real.abs ratio * RealArray.sub (dNs, j)
                        in
                          RealArray.update (numNext, j, nVal);
                          RealArray.update (denNext, j, dVal);
                          RealArray.update (nNsNext, j, nnVal);
                          RealArray.update (dNsNext, j, dnVal);
                          if k >= 2 andalso Real.isFinite nVal andalso Real.isFinite dVal
                             andalso Real.abs dVal > uflow then
                            let
                              val corr = nVal / dVal
                              val est = sShift + corr
                            in
                              if Real.isFinite est then
                                let
                                  val dP1 = RealArray.sub (den, j + 1)
                                  val dP0 = RealArray.sub (den, j)
                                  val prev1 =
                                    if Real.abs dP1 > uflow then sShift + RealArray.sub (num, j + 1) / dP1
                                    else est
                                  val prev2 =
                                    if Real.abs dP0 > uflow then sShift + RealArray.sub (num, j) / dP0
                                    else prev1
                                  val truncErr = Real.max (Real.abs (est - prev1), Real.abs (est - prev2))
                                  val roundErr =
                                    0.5 * epsMach * ((nnVal + Real.abs corr * dnVal) / Real.abs dVal)
                                    + 4.0 * epsMach * Real.max (1.0, Real.abs est)
                                  val totErr = truncErr + roundErr
                                in
                                  if Real.isFinite totErr andalso totErr < !bestErr then
                                    (bestVal := est; bestErr := totErr; bestTerms := startIdx + j + k + 1)
                                  else ()
                                end
                              else ()
                            end
                          else ();
                          fill (j + 1)
                        end
                    val () = fill 0
                  in
                    stepOrder (k + 1, numNext, denNext, nNsNext, dNsNext)
                  end
              val () = stepOrder (1, numArr, denArr, nNoise, dNoise)
              val bv = !bestVal
              val be = !bestErr
              val tol = 1.0e~4 * Real.max (1.0, Real.abs bv)
              val isConv =
                Real.isFinite bv andalso Real.isFinite be
                andalso be <= tol
                andalso (be <= 1.0e~12 * Real.max (1.0, Real.abs bv) orelse be <= 0.5 * lastTermErr + 1.0e~14)
            in
              {value = bv, absError = be, termsUsed = !bestTerms, converged = isConv}
            end
        end
    end

  fun levinU terms = levinCore ("Series.levinU", LevinU, terms)
  fun levinT terms = levinCore ("Series.levinT", LevinT, terms)
  fun levinD terms = levinCore ("Series.levinD", LevinD, terms)

  (* ---- Van Wijngaarden / Euler alternating series transform ---- *)

  fun eulerAlt (terms : RealVector.vector) : accel_result =
    let
      val n = RealVector.length terms
      val () =
        if n = 0 then
          MathError.raiseError (MathError.Domain, "Series.eulerAlt", "empty terms vector")
        else checkFiniteVec ("Series.eulerAlt", terms)
    in
      if n = 1 then
        let val t0 = RealVector.sub (terms, 0)
        in {value = t0, absError = Real.abs t0, termsUsed = 1, converged = Real.== (t0, 0.0)} end
      else
        let
          val wksp = RealArray.array (n + 1, 0.0)
          val () = RealArray.update (wksp, 0, RealVector.sub (terms, 0))
          val sumRef = ref (0.5 * RealVector.sub (terms, 0))
          val ntRef = ref 0
          val lastDelta = ref (Real.abs (RealVector.sub (terms, 0)))
          val prevDelta = ref (!lastDelta)

          fun step j =
            if j >= n then ()
            else
              let
                val term = RealVector.sub (terms, j)
                val nt = !ntRef
                val tmpRef = ref (RealArray.sub (wksp, 0))
                val () = RealArray.update (wksp, 0, term)
                fun avgLoop k =
                  if k > nt then ()
                  else
                    let
                      val prev = !tmpRef
                      val cur = RealArray.sub (wksp, k)
                      val nextVal = 0.5 * (RealArray.sub (wksp, k - 1) + prev)
                    in
                      tmpRef := cur;
                      RealArray.update (wksp, k, nextVal);
                      avgLoop (k + 1)
                    end
                val () = avgLoop 1
                val top = 0.5 * (RealArray.sub (wksp, nt) + !tmpRef)
                val () = RealArray.update (wksp, nt + 1, top)
                val contrib =
                  if Real.abs top <= Real.abs (RealArray.sub (wksp, nt)) then
                    (ntRef := nt + 1; 0.5 * top)
                  else
                    top
              in
                sumRef := !sumRef + contrib;
                prevDelta := !lastDelta;
                lastDelta := Real.abs contrib;
                step (j + 1)
              end
          val () = step 1
          val v = !sumRef
          val err = Real.max (Real.max (!lastDelta, !prevDelta), 4.0 * epsMach * Real.abs v)
          val tol = 1.0e~4 * Real.max (1.0, Real.abs v)
          val isConv =
            Real.isFinite v andalso Real.isFinite err
            andalso err <= tol
            andalso err <= 0.5 * Real.abs (RealVector.sub (terms, 0)) + 1.0e~14
        in
          {value = v, absError = err, termsUsed = n, converged = isConv}
        end
    end

  (* ---- Clenshaw Chebyshev series evaluation ---- *)

  fun chebEvalUnit (coeffs : RealVector.vector, t : real) : real =
    let
      val () = checkFiniteVec ("Series.chebEvalUnit", coeffs)
      val _ = checkFinite ("Series.chebEvalUnit", t)
      val n = RealVector.length coeffs
    in
      if n = 0 then 0.0
      else if n = 1 then RealVector.sub (coeffs, 0)
      else
        let
          val twoT = 2.0 * t
          fun loop (k, b1, b2) =
            if k < 1 then
              RealVector.sub (coeffs, 0) + t * b1 - b2
            else
              loop (k - 1, RealVector.sub (coeffs, k) + twoT * b1 - b2, b1)
        in
          loop (n - 1, 0.0, 0.0)
        end
    end

  fun chebEval {coeffs : RealVector.vector, a : real, b : real, x : real} : real =
    let
      val () = checkFiniteVec ("Series.chebEval", coeffs)
      val a0 = checkFinite ("Series.chebEval", a)
      val b0 = checkFinite ("Series.chebEval", b)
      val x0 = checkFinite ("Series.chebEval", x)
      val () =
        if a0 >= b0 then
          MathError.raiseError (MathError.Domain, "Series.chebEval", "requires a < b")
        else ()
      val t = (2.0 * x0 - (a0 + b0)) / (b0 - a0)
    in
      chebEvalUnit (coeffs, t)
    end

  (* ---- Internal radix-2 Cooley-Tukey FFT (for Weeks method) ---- *)

  fun nextPow2 (k : int) : int =
    let
      fun lp p = if p >= k then p else lp (p * 2)
    in lp 1 end

  (* In-place forward complex FFT of power-of-two length n: X[k] = sum_m x[m] * exp(-2*pi*i*k*m/n). *)
  fun fftRadix2 (re : RealArray.array, im : RealArray.array, n : int) : unit =
    let
      (* Bit-reversal permutation *)
      fun bitRev (i, j) =
        if i >= n then ()
        else
          let
            val () =
              if i < j then
                let
                  val tr = RealArray.sub (re, i)
                  val ti = RealArray.sub (im, i)
                in
                  RealArray.update (re, i, RealArray.sub (re, j));
                  RealArray.update (im, i, RealArray.sub (im, j));
                  RealArray.update (re, j, tr);
                  RealArray.update (im, j, ti)
                end
              else ()
            fun adv (bit, jj) =
              if bit = 0 orelse jj < bit then jj + bit
              else adv (bit div 2, jj - bit)
          in
            bitRev (i + 1, adv (n div 2, j))
          end
      val () = bitRev (0, 0)

      fun stages len =
        if len > n then ()
        else
          let
            val half = len div 2
            val ang = ~(FloatConst.twoPi / Real.fromInt len)
            val wStepR = Math.cos ang
            val wStepI = Math.sin ang
            fun blocks start =
              if start >= n then ()
              else
                let
                  fun butterflies (k, wr, wi) =
                    if k >= half then ()
                    else
                      let
                        val uIdx = start + k
                        val vIdx = uIdx + half
                        val vr = RealArray.sub (re, vIdx)
                        val vi = RealArray.sub (im, vIdx)
                        val tr = wr * vr - wi * vi
                        val ti = wr * vi + wi * vr
                        val ur = RealArray.sub (re, uIdx)
                        val ui = RealArray.sub (im, uIdx)
                      in
                        RealArray.update (re, uIdx, ur + tr);
                        RealArray.update (im, uIdx, ui + ti);
                        RealArray.update (re, vIdx, ur - tr);
                        RealArray.update (im, vIdx, ui - ti);
                        butterflies (k + 1, wr * wStepR - wi * wStepI, wr * wStepI + wi * wStepR)
                      end
                in
                  butterflies (0, 1.0, 0.0);
                  blocks (start + len)
                end
          in
            blocks 0;
            stages (len * 2)
          end
    in
      stages 2
    end

  (* ---- Numerical Inverse Laplace Transform ---- *)

  (* 1. Abate-Valko (2004) Fixed Talbot contour quadrature. *)
  fun inverseLaplaceTalbot {f : Complex.t -> Complex.t, t : real, shift : real, m : int} : laplace_result =
    let
      val whereName = "Series.inverseLaplaceTalbot"
      val t0 = checkFinite (whereName, t)
      val sh = checkFinite (whereName, shift)
      val () =
        if t0 <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "time t must be positive")
        else if m < 4 then
          MathError.raiseError (MathError.Domain, whereName, "contour points m must be at least 4")
        else ()
      val evals = ref 0
      fun evalF z =
        let
          val zShifted = Complex.rect (#re z + sh, #im z)
          val v = f zShifted
          val () = evals := !evals + 1
        in
          checkFiniteC (whereName, v)
        end

      fun talbotRun (mPts : int) : real =
        let
          val fm = Real.fromInt mPts
          val r = (2.0 * fm) / (5.0 * t0)
          val f0 = evalF (Complex.fromReal r)
          val sum0 = 0.5 * Math.exp (r * t0) * #re f0
          fun loop (k, acc) =
            if k >= mPts then acc
            else
              let
                val theta = (Real.fromInt k * FloatConst.pi) / fm
                val cotT = Math.cos theta / Math.sin theta
                val s = Complex.rect (r * theta * cotT, r * theta)
                val sigma = theta + (theta * cotT - 1.0) * cotT
                val expTs = Complex.exp (Complex.scale (t0, s))
                val fs = evalF s
                val prod = Complex.mul (Complex.mul (expTs, fs), Complex.rect (1.0, sigma))
              in
                loop (k + 1, acc + #re prod)
              end
          val raw = (r / fm) * loop (1, sum0)
        in
          Math.exp (sh * t0) * raw
        end

      val vMain = talbotRun m
      val mCheck = Int.max (4, m - 2)
      val vCheck = talbotRun mCheck
      val err = Real.max (Real.abs (vMain - vCheck), 8.0 * epsMach * Real.abs vMain)
      val conv = Real.isFinite vMain andalso Real.isFinite err andalso err <= 1.0e~4 * Real.max (1.0, Real.abs vMain)
    in
      {value = vMain, absError = err, evaluations = !evals, converged = conv}
    end

  (* 2. de Hoog-Knight-Stokes (1982) quotient-difference Crump method (NAG c06la). *)
  fun inverseLaplaceCrump {f : Complex.t -> Complex.t, t : real, alpha : real, tol : real, maxTerms : int} : laplace_result =
    let
      val whereName = "Series.inverseLaplaceCrump"
      val t0 = checkFinite (whereName, t)
      val alp = checkFinite (whereName, alpha)
      val tol0 = checkFinite (whereName, tol)
      val () =
        if t0 <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "time t must be positive")
        else if tol0 <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "tolerance must be positive")
        else if maxTerms < 4 then
          MathError.raiseError (MathError.Domain, whereName, "maxTerms must be at least 4")
        else ()
      val m = Int.min (maxTerms, 64)
      val nPts = 2 * m + 1
      val halfPer = 2.0 * t0
      val logTol = Real.max (~25.0, Real.min (~2.0, Math.ln (Real.max (tol0, 1.0e~12))))
      val gamma = alp - logTol / (2.0 * halfPer)
      val evals = ref 0
      val a = Array.tabulate (nPts, fn k =>
        let
          val omega = (Real.fromInt k * FloatConst.pi) / halfPer
          val fk = checkFiniteC (whereName, f (Complex.rect (gamma, omega)))
          val () = evals := !evals + 1
        in
          if k = 0 then Complex.scale (0.5, fk) else fk
        end)

      val z = Complex.polar (1.0, FloatConst.pi * t0 / halfPer) (* = i since halfPer = 2*t0 *)
      val prefactor = Math.exp (gamma * t0) / halfPer

      (* Complex Wynn epsilon fallback if qd table encounters a zero divisor *)
      fun complexWynnFallback () =
        let
          val sArr = Array.array (nPts, Complex.zero)
          fun buildS (k, zk, acc) =
            if k >= nPts then ()
            else
              let val acc' = Complex.add (acc, Complex.mul (Array.sub (a, k), zk))
              in
                Array.update (sArr, k, acc');
                buildS (k + 1, Complex.mul (zk, z), acc')
              end
          val () = buildS (0, Complex.one, Complex.zero)
          val p2 = Array.array (nPts, Complex.zero)
          val bestV = ref (prefactor * #re (Array.sub (sArr, nPts - 1)))
          val bestE = ref oflow
          fun step (ord, prev2, prev1) =
            if ord >= nPts then ()
            else
              let
                val len = nPts - ord
                val cur = Array.array (len, Complex.rect (0.0 / 0.0, 0.0 / 0.0))
                val anyOk = ref false
                fun fill k =
                  if k >= len then ()
                  else
                    let
                      val e0 = Array.sub (prev1, k)
                      val e1 = Array.sub (prev1, k + 1)
                      val ep = Array.sub (prev2, k + 1)
                    in
                      if Complex.isFinite e0 andalso Complex.isFinite e1 andalso Complex.isFinite ep then
                        let val d = Complex.sub (e1, e0)
                        in
                          if Complex.abs d > 1.0e~300 then
                            let val v = Complex.add (ep, Complex.divide (Complex.one, d))
                            in
                              if Complex.isFinite v then (Array.update (cur, k, v); anyOk := true) else ()
                            end
                          else ()
                        end
                      else ();
                      fill (k + 1)
                    end
                val () = fill 0
                val () =
                  if (ord mod 2) = 0 andalso len >= 1 then
                    let
                      val v = Array.sub (cur, len - 1)
                      val vp = Array.sub (prev2, len)
                    in
                      if Complex.isFinite v andalso Complex.isFinite vp then
                        let
                          val rv = prefactor * #re v
                          val err = Real.abs (rv - prefactor * #re vp)
                        in
                          if err < !bestE then (bestV := rv; bestE := err) else ()
                        end
                      else ()
                    end
                  else ()
              in
                if !anyOk then step (ord + 1, prev1, cur) else ()
              end
          val () = step (1, p2, sArr)
          val bv = !bestV
          val be = Real.max (!bestE, 8.0 * epsMach * Real.abs bv)
        in
          {value = bv, absError = be, evaluations = !evals,
           converged = Real.isFinite bv andalso be <= Real.max (tol0, 1.0e~6 * Real.max (1.0, Real.abs bv))}
        end

      (* Rutishauser quotient-difference algorithm *)
      val ePrev = Array.array (nPts, Complex.zero)
      val qPrev = Array.array (nPts - 1, Complex.zero)
      val dCoeff = Array.array (nPts, Complex.zero)
      val () = Array.update (dCoeff, 0, Array.sub (a, 0))
      val qdOk = ref true

      fun initQ k =
        if k >= nPts - 1 then ()
        else
          let
            val ak = Array.sub (a, k)
          in
            if Complex.abs ak <= 1.0e~300 then qdOk := false
            else Array.update (qPrev, k, Complex.divide (Array.sub (a, k + 1), ak));
            initQ (k + 1)
          end
      val () = initQ 0
      val () = if !qdOk then Array.update (dCoeff, 1, Complex.neg (Array.sub (qPrev, 0))) else ()

      fun buildQd (r : int, eCur : Complex.t array, qCur : Complex.t array) =
        if not (!qdOk) orelse r > m then ()
        else
          let
            val eLen = nPts - 2 * r
            val eNext = Array.array (eLen, Complex.zero)
            fun fillE k =
              if k >= eLen then ()
              else
                let
                  val v = Complex.add (Complex.sub (Array.sub (qCur, k + 1), Array.sub (qCur, k)),
                                       Array.sub (eCur, k + 1))
                in
                  if Complex.isFinite v then Array.update (eNext, k, v) else qdOk := false;
                  fillE (k + 1)
                end
            val () = fillE 0
            val () =
              if !qdOk then Array.update (dCoeff, 2 * r, Complex.neg (Array.sub (eNext, 0))) else ()
          in
            if not (!qdOk) orelse r = m then ()
            else
              let
                val qLen = eLen - 1
                val qNext = Array.array (qLen, Complex.zero)
                fun fillQ k =
                  if k >= qLen then ()
                  else
                    let
                      val ek = Array.sub (eNext, k)
                    in
                      if Complex.abs ek <= 1.0e~300 then qdOk := false
                      else
                        let
                          val v = Complex.mul (Array.sub (qCur, k + 1),
                                               Complex.divide (Array.sub (eNext, k + 1), ek))
                        in
                          if Complex.isFinite v then Array.update (qNext, k, v) else qdOk := false
                        end;
                      fillQ (k + 1)
                    end
                val () = fillQ 0
                val () =
                  if !qdOk then Array.update (dCoeff, 2 * r + 1, Complex.neg (Array.sub (qNext, 0))) else ()
              in
                buildQd (r + 1, eNext, qNext)
              end
          end
      val () = if !qdOk then buildQd (1, ePrev, qPrev) else ()
    in
      if not (!qdOk) then
        complexWynnFallback ()
      else
        let
          (* Evaluate continued fraction convergents A_j / B_j with rescaling to prevent overflow *)
          val convVals = Array.array (nPts + 1, 0.0)
          fun evalCF (j, aPrev2, bPrev2, aPrev1, bPrev1) =
            if j >= nPts then (aPrev2, bPrev2, aPrev1, bPrev1)
            else
              let
                val dz = Complex.mul (Array.sub (dCoeff, j), z)
                val aj = Complex.add (aPrev1, Complex.mul (dz, aPrev2))
                val bj = Complex.add (bPrev1, Complex.mul (dz, bPrev2))
                val scale = Real.max (Complex.abs aj, Complex.abs bj)
                val (aPrev1', bPrev1', aj', bj') =
                  if scale > 1.0e100 orelse (scale > 0.0 andalso scale < 1.0e~100) then
                    let val inv = 1.0 / scale
                    in
                      (Complex.scale (inv, aPrev1), Complex.scale (inv, bPrev1),
                       Complex.scale (inv, aj), Complex.scale (inv, bj))
                    end
                  else
                    (aPrev1, bPrev1, aj, bj)
                val qj = Complex.divide (aj', bj')
                val () = Array.update (convVals, j, prefactor * #re qj)
              in
                evalCF (j + 1, aPrev1', bPrev1', aj', bj')
              end
          val d0 = Array.sub (dCoeff, 0)
          val () = Array.update (convVals, 0, prefactor * #re d0)
          val (aLast2, bLast2, aLast1, bLast1) =
            evalCF (1, Complex.zero, Complex.one, d0, Complex.one)
          (* de Hoog accelerated last term remainder *)
          val d2m1 = Array.sub (dCoeff, 2 * m - 1)
          val d2m = Array.sub (dCoeff, 2 * m)
          val h2m = Complex.scale (0.5, Complex.add (Complex.one, Complex.mul (Complex.sub (d2m1, d2m), z)))
          val h2mSq = Complex.mul (h2m, h2m)
          val vFinal =
            if Complex.abs h2mSq > 1.0e~300 then
              let
                val rad = Complex.sqrt (Complex.add (Complex.one, Complex.divide (Complex.mul (d2m, z), h2mSq)))
                val r2m = Complex.mul (Complex.neg h2m, Complex.sub (Complex.one, rad))
                val aStar = Complex.add (aLast1, Complex.mul (r2m, aLast2))
                val bStar = Complex.add (bLast1, Complex.mul (r2m, bLast2))
                val cand = prefactor * #re (Complex.divide (aStar, bStar))
              in
                if Real.isFinite cand then cand else Array.sub (convVals, nPts - 1)
              end
            else
              Array.sub (convVals, nPts - 1)
          val vPrev1 = Array.sub (convVals, nPts - 1)
          val vPrev2 = Array.sub (convVals, nPts - 2)
          val err = Real.max (Real.max (Real.abs (vFinal - vPrev1), Real.abs (vFinal - vPrev2)),
                              8.0 * epsMach * Real.abs vFinal)
          val ok = Real.isFinite vFinal andalso Real.isFinite err
        in
          if not ok then complexWynnFallback ()
          else
            {value = vFinal,
             absError = err,
             evaluations = !evals,
             converged = err <= Real.max (10.0 * tol0, 1.0e~5 * Real.max (1.0, Real.abs vFinal))}
        end
    end

  (* 3. Weeks (1966) Laguerre-series FFT expansion (NAG c06lb). *)
  fun inverseLaplaceWeeks {f : Complex.t -> Complex.t, t : real,
                           sigma : real option, b : real option, n : int} : laplace_result =
    let
      val whereName = "Series.inverseLaplaceWeeks"
      val t0 = checkFinite (whereName, t)
      val () =
        if t0 <= 0.0 then
          MathError.raiseError (MathError.Domain, whereName, "time t must be positive")
        else if n < 4 then
          MathError.raiseError (MathError.Domain, whereName, "Laguerre term count n must be at least 4")
        else ()
      val sigmaVal =
        case sigma of
          SOME s => checkFinite (whereName, s)
        | NONE => Real.max (0.1, Real.min (2.0 / t0, 1.0 / t0 + 0.5))
      val bScale =
        case b of
          SOME bv =>
            let val bv' = checkFinite (whereName, bv)
            in
              if bv' <= 0.0 then
                MathError.raiseError (MathError.Domain, whereName, "Laguerre scale b must be positive")
              else bv'
            end
        | NONE => Real.max (1.0, 2.5 / t0)

      val mPow = nextPow2 (Int.max (n, 16))
      val fftLen = 2 * mPow
      val re = RealArray.array (fftLen, 0.0)
      val im = RealArray.array (fftLen, 0.0)
      val evals = ref 0

      (* Sample g(theta_j) on midpoint angles theta_j = (2*j + 1)*pi/(2*mPow), using conjugate symmetry *)
      fun sample j =
        if j >= mPow then ()
        else
          let
            val theta = (Real.fromInt (2 * j + 1) * FloatConst.pi) / Real.fromInt fftLen
            val halfT = 0.5 * theta
            val cotHalf = Math.cos halfT / Math.sin halfT
            val s = Complex.rect (sigmaVal, bScale * cotHalf)
            val fs = checkFiniteC (whereName, f s)
            val () = evals := !evals + 1
            val mult = Complex.rect (bScale, bScale * cotHalf)
            val gVal = Complex.mul (mult, fs)
            val symIdx = fftLen - 1 - j
          in
            RealArray.update (re, j, #re gVal);
            RealArray.update (im, j, #im gVal);
            RealArray.update (re, symIdx, #re gVal);
            RealArray.update (im, symIdx, ~(#im gVal));
            sample (j + 1)
          end
      val () = sample 0
      val () = fftRadix2 (re, im, fftLen)

      (* Extract Laguerre coefficients a_k = (1 / fftLen) * Re(exp(-i*k*pi/fftLen) * FFT[k]) *)
      val invLen = 1.0 / Real.fromInt fftLen
      val aCoeff = RealArray.tabulate (n, fn k =>
        let
          val phase = ~(Real.fromInt k * FloatConst.pi) * invLen
          val c = Math.cos phase
          val s = Math.sin phase
          val xr = RealArray.sub (re, k)
          val xi = RealArray.sub (im, k)
        in
          invLen * (c * xr - s * xi)
        end)

      (* Evaluate sum_{k=0}^{mTerms-1} a_k * L_k(2*b*t) via Clenshaw's recurrence *)
      val xArg = 2.0 * bScale * t0
      val expFactor = Math.exp ((sigmaVal - bScale) * t0)
      fun evalLaguerreSum (mTerms : int) : real =
        let
          fun clenshaw (k, u1, u2) =
            if k < 0 then u1
            else
              let
                val fk = Real.fromInt k
                val alphaK = (2.0 * fk + 1.0 - xArg) / (fk + 1.0)
                val betaKp1 = ~((fk + 1.0) / (fk + 2.0))
                val uk = RealArray.sub (aCoeff, k) + alphaK * u1 + betaKp1 * u2
              in
                clenshaw (k - 1, uk, u1)
              end
        in
          expFactor * clenshaw (mTerms - 1, 0.0, 0.0)
        end

      val vMain = evalLaguerreSum n
      val nHalf = Int.max (2, n - Int.max (2, n div 4))
      val vPrev = evalLaguerreSum nHalf
      val tailMag =
        let
          val tailStart = Int.max (0, n - 4)
          fun maxTail (k, best) =
            if k >= n then best
            else maxTail (k + 1, Real.max (best, Real.abs (RealArray.sub (aCoeff, k))))
        in
          Math.exp (sigmaVal * t0) * maxTail (tailStart, 0.0)
        end
      val err = Real.max (Real.max (Real.abs (vMain - vPrev), tailMag), 8.0 * epsMach * Real.abs vMain)
      val conv = Real.isFinite vMain andalso Real.isFinite err andalso err <= 1.0e~4 * Real.max (1.0, Real.abs vMain)
    in
      {value = vMain, absError = err, evaluations = !evals, converged = conv}
    end
end
