(* Window functions (scipy.signal.windows catalog plus Planck-taper, Sine,
   Kaiser-Bessel-Derived, Vorbis, and Custom), Slepian DPSS tapers via
   `Lapack.eigh`, window figures of merit, and COLA/NOLA overlap checks.

   Implements: SPECTRAL_WINDOW *)
structure SpectralWindow :> SPECTRAL_WINDOW =
struct
  datatype symmetry = Periodic | Symmetric

  datatype window_kind =
      Boxcar
    | Triangular
    | Bartlett
    | Hann
    | Hamming
    | Blackman
    | BlackmanHarris
    | Nuttall
    | FlatTop
    | BartlettHann
    | Bohman
    | Parzen
    | Cosine
    | Tukey of real
    | Kaiser of real
    | Gaussian of real
    | GeneralGaussian of {p : real, sigma : real}
    | GeneralHamming of real
    | GeneralCosine of real list
    | DolphChebyshev of real
    | Lanczos
    | Exponential of {center : real option, tau : real}
    | Taylor of {nbar : int, sll : real, norm : bool}
    | PlancksTaper of real
    | Sine
    | Kbd of real
    | Vorbis
    | Custom of Tensor.f64

  val twoPi : real = 2.0 * Math.pi

  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen

  (* ---- Validation & Numerical Helpers ---- *)

  fun checkFiniteReal (ctx : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else FftError.fail (FftError.NonFiniteInput, ctx, label ^ " must be finite")

  fun checkWindowLimits (ctx : string, lim : FftError.limits, n : int, extraBytesInf : IntInf.int) : unit =
    let
      val nInf = IntInf.fromInt n
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "window length must be positive, got " ^ Int.toString n)
      else if IntInf.> (nInf, #maxElements lim) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "window length " ^ Int.toString n ^ " exceeds maxElements ("
          ^ IntInf.toString (#maxElements lim) ^ ")")
      else if IntInf.> (extraBytesInf, #maxPlanBytes lim) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "window workspace " ^ IntInf.toString extraBytesInf
          ^ " bytes exceeds maxPlanBytes (" ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
      else if IntInf.> (nInf, maxRealVecInf) orelse IntInf.> (nInf, maxRealArrInf) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "window length " ^ Int.toString n ^ " exceeds RealVector/RealArray maxLen")
      else ()
    end

  fun validateWindowTensor (ctx : string, w : Tensor.f64) : RealVector.vector =
    if Tensor.rank w <> 1 then
      FftError.fail (FftError.InvalidShape, ctx,
        "window must be a 1-D tensor, got rank " ^ Int.toString (Tensor.rank w))
    else
      let
        val n = Tensor.size w
      in
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "window tensor must be non-empty")
        else
          let
            val v = Tensor.toRealVector w
            fun chk i =
              if i >= n then ()
              else if Real.isFinite (RealVector.sub (v, i)) then chk (i + 1)
              else FftError.fail (FftError.NonFiniteInput, ctx,
                "window contains non-finite value at index " ^ Int.toString i)
            val () = chk 0
          in
            v
          end
      end

  fun acoshReal (x : real) : real =
    if x > 1.0e8 then Math.ln (2.0 * x)
    else if x - 1.0 < 0.01 then
      let val t = x - 1.0
      in Special.log1p (t + Math.sqrt (t * (t + 2.0))) end
    else
      Math.ln (x + Math.sqrt (x * x - 1.0))

  fun coshReal (x : real) : real =
    0.5 * (Math.exp x + Math.exp (~x))

  fun clampUnit (x : real) : real =
    if x > 1.0 then 1.0 else if x < ~1.0 then ~1.0 else x

  fun sigmoidNeg (z : real) : real =
    if z > 700.0 then 0.0
    else if z < ~700.0 then 1.0
    else 1.0 / (Math.exp z + 1.0)

  fun besselI0eLarge (ax : real) : real =
    let
      val inv8x = 1.0 / (8.0 * ax)
      fun asymp (k, term, sum, prev) =
        if k > 40 then sum
        else
          let
            val odd = Real.fromInt (2 * k - 1)
            val term' = term * odd * odd * inv8x / Real.fromInt k
            val sum' = sum + term'
          in
            if term' <= 1.0e~16 * sum' then sum'
            else if k > 2 andalso term' > prev then sum
            else asymp (k + 1, term', sum', term')
          end
      val s = asymp (1, 1.0, 1.0, 1.0)
    in
      s / Math.sqrt (twoPi * ax)
    end

  fun besselI0Ratio (arg : real, beta : real) : real =
    let
      val aArg = Real.abs arg
      val aBeta = Real.abs beta
    in
      if aBeta < 700.0 then
        Special.besselI0 arg / Special.besselI0 beta
      else if aArg < 20.0 then
        let
          val diff = ~aBeta
        in
          if diff < ~745.0 then 0.0
          else (Special.besselI0 arg / besselI0eLarge aBeta) * Math.exp diff
        end
      else
        let
          val diff = aArg - aBeta
        in
          if diff < ~745.0 then 0.0
          else (besselI0eLarge aArg / besselI0eLarge aBeta) * Math.exp diff
        end
    end

  fun neumaierSum (n : int, f : int -> real) : real =
    let
      fun loop (i, s, c) =
        if i >= n then s + c
        else
          let
            val x = f i
            val t = s + x
            val c' = if Real.abs s >= Real.abs x then c + ((s - t) + x) else c + ((x - t) + s)
          in
            loop (i + 1, t, c')
          end
    in
      loop (0, 0.0, 0.0)
    end

  (* ---- Window Generation ---- *)

  fun makeVec (n : int, f : int -> real) : Tensor.f64 =
    Tensor.fromRealVector ([n], RealVector.tabulate (n, f))

  fun generalCosineWindow (n : int, mExt : int, coeffs : real list) : Tensor.f64 =
    let
      val cv = Vector.fromList coeffs
      val nc = Vector.length cv
      val mMinus1 = Real.fromInt (mExt - 1)
    in
      makeVec (n, fn i =>
        let
          val fac = Real.fromInt (2 * i - (mExt - 1)) * Math.pi / mMinus1
          fun sumCos (k, acc) =
            if k >= nc then acc
            else sumCos (k + 1, acc + Vector.sub (cv, k) * Math.cos (Real.fromInt k * fac))
        in
          sumCos (0, 0.0)
        end)
    end

  fun kaiserArray (mExt : int, beta : real) : RealArray.array =
    if mExt = 1 then RealArray.array (1, 1.0)
    else
      let
        val alpha = 0.5 * Real.fromInt (mExt - 1)
      in
        RealArray.tabulate (mExt, fn i =>
          let
            val t = (Real.fromInt i - alpha) / alpha
            val rad = Real.max (0.0, 1.0 - t * t)
            val arg = beta * Math.sqrt rad
          in
            besselI0Ratio (arg, beta)
          end)
      end

  fun dolphChebyshevWindow (lim : FftError.limits, n : int, mExt : int, at : real) : Tensor.f64 =
    let
      val order = Real.fromInt (mExt - 1)
      val absAt = Real.abs at
      val target = Math.pow (10.0, absAt / 20.0)
      val beta = coshReal (acoshReal target / order)
      val mReal = Real.fromInt mExt
      val isOdd = (mExt mod 2) = 1
      val negSign = if isOdd then 1.0 else ~1.0
      val pArr = RealArray.array (2 * mExt, 0.0)
      fun fillP k =
        if k >= mExt then ()
        else
          let
            val angle = Math.pi * Real.fromInt k / mReal
            val xv = beta * Math.cos angle
            val pv =
              if xv > 1.0 then coshReal (order * acoshReal xv)
              else if xv < ~1.0 then negSign * coshReal (order * acoshReal (~xv))
              else Math.cos (order * Math.acos (clampUnit xv))
          in
            if isOdd then
              (RealArray.update (pArr, 2 * k, pv);
               RealArray.update (pArr, 2 * k + 1, 0.0))
            else
              let
                val ph = Math.pi * Real.fromInt k / mReal
              in
                RealArray.update (pArr, 2 * k, pv * Math.cos ph);
                RealArray.update (pArr, 2 * k + 1, pv * Math.sin ph)
              end;
            fillP (k + 1)
          end
      val () = fillP 0
      val plan = FftPlan.planC128WithLimits lim mExt
      val scratch = FftPlan.allocScratch plan
      val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Unnormalized} pArr
      val wFull = RealArray.array (mExt, 0.0)
      val () =
        if isOdd then
          let
            val half = (mExt + 1) div 2
            fun fill i =
              if i >= mExt then ()
              else
                let
                  val src = if i < half - 1 then half - 1 - i else i - (half - 1)
                in
                  RealArray.update (wFull, i, RealArray.sub (pArr, 2 * src));
                  fill (i + 1)
                end
          in
            fill 0
          end
        else
          let
            val half = mExt div 2 + 1
            val leftLen = half - 1
            fun fill i =
              if i >= mExt then ()
              else
                let
                  val src = if i < leftLen then (half - 1) - i else (i - leftLen) + 1
                in
                  RealArray.update (wFull, i, RealArray.sub (pArr, 2 * src));
                  fill (i + 1)
                end
          in
            fill 0
          end
      fun findMax (i, mx) =
        if i >= mExt then mx
        else findMax (i + 1, Real.max (mx, RealArray.sub (wFull, i)))
      val wMax = findMax (0, RealArray.sub (wFull, 0))
    in
      makeVec (n, fn i => RealArray.sub (wFull, i) / wMax)
    end

  fun taylorWindow (n : int, mExt : int, nbar : int, sll : real, doNorm : bool) : Tensor.f64 =
    let
      val bigB = Math.pow (10.0, sll / 20.0)
      val bigA = acoshReal bigB / Math.pi
      val bigA2 = bigA * bigA
      val nbarR = Real.fromInt nbar
      val s2 = (nbarR * nbarR) / (bigA2 + (nbarR - 0.5) * (nbarR - 0.5))
      val fmCount = nbar - 1
      val fm = RealArray.tabulate (fmCount, fn mi =>
        let
          val m = mi + 1
          val m2 = Real.fromInt m * Real.fromInt m
          val sgn = if mi mod 2 = 0 then 1.0 else ~1.0
          fun prodNum (k, acc) =
            if k >= nbar then acc
            else
              let
                val km = Real.fromInt k - 0.5
                val term = 1.0 - (m2 / s2) / (bigA2 + km * km)
              in
                prodNum (k + 1, acc * term)
              end
          fun prodDen (k, acc) =
            if k >= nbar then acc
            else if k = m then prodDen (k + 1, acc)
            else
              let val k2 = Real.fromInt k * Real.fromInt k
              in prodDen (k + 1, acc * (1.0 - m2 / k2)) end
        in
          (sgn * prodNum (1, 1.0)) / (2.0 * prodDen (1, 1.0))
        end)
      val mReal = Real.fromInt mExt
      fun evalW x =
        let
          val argBase = twoPi * (x - 0.5 * mReal + 0.5) / mReal
          fun sumF (mi, acc) =
            if mi >= fmCount then acc
            else
              let val m = Real.fromInt (mi + 1)
              in sumF (mi + 1, acc + RealArray.sub (fm, mi) * Math.cos (m * argBase)) end
        in
          1.0 + 2.0 * sumF (0, 0.0)
        end
      val scale = if doNorm then 1.0 / evalW (0.5 * Real.fromInt (mExt - 1)) else 1.0
    in
      makeVec (n, fn i => scale * evalW (Real.fromInt i))
    end

  fun plancksTaperWindow (n : int, mExt : int, eps : real) : Tensor.f64 =
    if Real.== (eps, 0.0) then
      Tensor.ones TensorDtype.f64 [n]
    else
      let
        val mMinus1 = Real.fromInt (mExt - 1)
        val kLim = eps * mMinus1
      in
        makeVec (n, fn i =>
          if i = 0 orelse i = mExt - 1 then 0.0
          else
            let
              val ri = Real.fromInt i
            in
              if ri < kLim then
                let val z = kLim * (1.0 / ri + 1.0 / (ri - kLim))
                in sigmoidNeg z end
              else if ri > mMinus1 - kLim then
                let
                  val rj = mMinus1 - ri
                  val z = kLim * (1.0 / rj + 1.0 / (rj - kLim))
                in
                  sigmoidNeg z
                end
              else 1.0
            end)
      end

  fun windowWithLimits (lim : FftError.limits) (kind : window_kind, n : int, sym : symmetry) : Tensor.f64 =
    let
      val ctx = "SpectralWindow.window"
      val () =
        case kind of
          Custom t =>
            let
              val () = checkWindowLimits (ctx, lim, n, IntInf.fromInt 0)
              val v = validateWindowTensor (ctx, t)
            in
              if RealVector.length v <> n then
                FftError.fail (FftError.ShapeMismatch, ctx,
                  "Custom window length " ^ Int.toString (RealVector.length v)
                  ^ " does not match requested length " ^ Int.toString n)
              else ()
            end
        | _ => checkWindowLimits (ctx, lim, n, IntInf.* (IntInf.fromInt 8, IntInf.fromInt n))
      val mExt = case sym of Symmetric => n | Periodic => n + 1
    in
      case kind of
        Custom t => Tensor.contiguous t
      | Kbd beta =>
          let
            val () = checkFiniteReal (ctx, "Kbd beta", beta)
            val () =
              case sym of
                Periodic =>
                  FftError.fail (FftError.InvalidArgument, ctx,
                    "Kaiser-Bessel-Derived window is only defined for Symmetric mode")
              | Symmetric => ()
            val () =
              if n mod 2 <> 0 then
                FftError.fail (FftError.InvalidLength, ctx,
                  "Kaiser-Bessel-Derived window requires an even length, got " ^ Int.toString n)
              else ()
            val halfN = n div 2
            val kw = kaiserArray (halfN + 1, beta)
            val csum = RealArray.array (halfN + 1, 0.0)
            fun accum (i, acc) =
              if i > halfN then acc
              else
                let val s = acc + RealArray.sub (kw, i)
                in RealArray.update (csum, i, s); accum (i + 1, s) end
            val total = accum (0, 0.0)
          in
            makeVec (n, fn i =>
              let val idx = if i < halfN then i else n - 1 - i
              in Math.sqrt (RealArray.sub (csum, idx) / total) end)
          end
      | Exponential {center, tau} =>
          let
            val () = checkFiniteReal (ctx, "Exponential tau", tau)
            val () =
              if tau <= 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "Exponential tau must be positive")
              else ()
            val () =
              case center of
                SOME c =>
                  let
                    val () = checkFiniteReal (ctx, "Exponential center", c)
                  in
                    case sym of
                      Symmetric =>
                        FftError.fail (FftError.InvalidArgument, ctx,
                          "Exponential center must be NONE for Symmetric windows")
                    | Periodic => ()
                  end
              | NONE => ()
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else
              let
                val c = case center of SOME v => v | NONE => 0.5 * Real.fromInt (mExt - 1)
              in
                makeVec (n, fn i => Math.exp (~(Real.abs (Real.fromInt i - c)) / tau))
              end
          end
      | Tukey alpha =>
          let
            val () = checkFiniteReal (ctx, "Tukey alpha", alpha)
          in
            if n = 1 orelse alpha <= 0.0 then Tensor.ones TensorDtype.f64 [n]
            else if alpha >= 1.0 then generalCosineWindow (n, mExt, [0.5, 0.5])
            else
              let
                val mMinus1 = Real.fromInt (mExt - 1)
                val width = Real.floor (0.5 * alpha * mMinus1)
              in
                makeVec (n, fn i =>
                  if i <= width then
                    0.5 * (1.0 + Math.cos (Math.pi * (~1.0 + 2.0 * Real.fromInt i / alpha / mMinus1)))
                  else if i < mExt - 1 - width then
                    1.0
                  else
                    0.5 * (1.0 + Math.cos (Math.pi * (~2.0 / alpha + 1.0 + 2.0 * Real.fromInt i / alpha / mMinus1))))
              end
          end
      | Kaiser beta =>
          let
            val () = checkFiniteReal (ctx, "Kaiser beta", beta)
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else
              let val kw = kaiserArray (mExt, beta)
              in makeVec (n, fn i => RealArray.sub (kw, i)) end
          end
      | Gaussian std =>
          let
            val () = checkFiniteReal (ctx, "Gaussian std", std)
            val () =
              if std <= 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "Gaussian std must be positive")
              else ()
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else
              let
                val half = 0.5 * Real.fromInt (mExt - 1)
                val sig2 = 2.0 * std * std
              in
                makeVec (n, fn i =>
                  let val d = Real.fromInt i - half
                  in Math.exp (~(d * d) / sig2) end)
              end
          end
      | GeneralGaussian {p, sigma} =>
          let
            val () = checkFiniteReal (ctx, "GeneralGaussian p", p)
            val () = checkFiniteReal (ctx, "GeneralGaussian sigma", sigma)
            val () =
              if p <= 0.0 orelse sigma <= 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "GeneralGaussian p and sigma must be positive")
              else ()
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else
              let
                val half = 0.5 * Real.fromInt (mExt - 1)
                val exp2p = 2.0 * p
              in
                makeVec (n, fn i =>
                  let val d = Real.abs ((Real.fromInt i - half) / sigma)
                  in
                    if Real.== (d, 0.0) then 1.0
                    else Math.exp (~0.5 * Math.pow (d, exp2p))
                  end)
              end
          end
      | GeneralHamming alpha =>
          let val () = checkFiniteReal (ctx, "GeneralHamming alpha", alpha)
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else generalCosineWindow (n, mExt, [alpha, 1.0 - alpha])
          end
      | GeneralCosine coeffs =>
          let
            val () = List.app (fn a => checkFiniteReal (ctx, "GeneralCosine coefficient", a)) coeffs
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else generalCosineWindow (n, mExt, coeffs)
          end
      | DolphChebyshev at =>
          let
            val () = checkFiniteReal (ctx, "DolphChebyshev at", at)
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else dolphChebyshevWindow (lim, n, mExt, at)
          end
      | Taylor {nbar, sll, norm} =>
          let
            val () = checkFiniteReal (ctx, "Taylor sll", sll)
            val () =
              if nbar < 1 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "Taylor nbar must be >= 1, got " ^ Int.toString nbar)
              else if sll < 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "Taylor sll must be non-negative")
              else ()
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else taylorWindow (n, mExt, nbar, sll, norm)
          end
      | PlancksTaper eps =>
          let
            val () = checkFiniteReal (ctx, "PlancksTaper epsilon", eps)
            val () =
              if eps < 0.0 orelse eps > 0.5 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "PlancksTaper epsilon must lie in [0.0, 0.5]")
              else ()
          in
            if n = 1 then Tensor.ones TensorDtype.f64 [1]
            else plancksTaperWindow (n, mExt, eps)
          end
      | _ =>
          if n = 1 then Tensor.ones TensorDtype.f64 [1]
          else
            case kind of
              Boxcar => Tensor.ones TensorDtype.f64 [n]
            | Triangular =>
                let val mReal = Real.fromInt mExt
                in
                  if mExt mod 2 = 0 then
                    let val half = mExt div 2
                    in
                      makeVec (n, fn i =>
                        let val k = if i < half then i + 1 else mExt - i
                        in Real.fromInt (2 * k - 1) / mReal end)
                    end
                  else
                    let val half = (mExt + 1) div 2
                    in
                      makeVec (n, fn i =>
                        let val k = if i < half then i + 1 else mExt - i
                        in Real.fromInt (2 * k) / (mReal + 1.0) end)
                    end
                end
            | Bartlett =>
                let val mMinus1 = Real.fromInt (mExt - 1)
                in
                  makeVec (n, fn i =>
                    if 2 * i <= mExt - 1 then 2.0 * Real.fromInt i / mMinus1
                    else 2.0 - 2.0 * Real.fromInt i / mMinus1)
                end
            | Hann => generalCosineWindow (n, mExt, [0.5, 0.5])
            | Hamming => generalCosineWindow (n, mExt, [0.54, 0.46])
            | Blackman => generalCosineWindow (n, mExt, [0.42, 0.5, 0.08])
            | BlackmanHarris => generalCosineWindow (n, mExt, [0.35875, 0.48829, 0.14128, 0.01168])
            | Nuttall => generalCosineWindow (n, mExt, [0.3635819, 0.4891775, 0.1365995, 0.0106411])
            | FlatTop =>
                generalCosineWindow (n, mExt,
                  [0.21557895, 0.41663158, 0.277263158, 0.083578947, 0.006947368])
            | BartlettHann =>
                let val mMinus1 = Real.fromInt (mExt - 1)
                in
                  makeVec (n, fn i =>
                    let val fac = Real.abs (Real.fromInt i / mMinus1 - 0.5)
                    in 0.62 - 0.48 * fac + 0.38 * Math.cos (twoPi * fac) end)
                end
            | Bohman =>
                let val mMinus1 = Real.fromInt (mExt - 1)
                in
                  makeVec (n, fn i =>
                    if i = 0 orelse i = mExt - 1 then 0.0
                    else
                      let
                        val fac = Real.abs (2.0 * Real.fromInt i / mMinus1 - 1.0)
                      in
                        (1.0 - fac) * Math.cos (Math.pi * fac)
                        + (1.0 / Math.pi) * Math.sin (Math.pi * fac)
                      end)
                end
            | Parzen =>
                let
                  val center = 0.5 * Real.fromInt (mExt - 1)
                  val quarter = 0.25 * Real.fromInt (mExt - 1)
                  val halfM = 0.5 * Real.fromInt mExt
                in
                  makeVec (n, fn i =>
                    let
                      val an = Real.abs (Real.fromInt i - center)
                      val r = an / halfM
                    in
                      if an <= quarter then 1.0 - 6.0 * r * r + 6.0 * r * r * r
                      else
                        let val u = 1.0 - r
                        in 2.0 * u * u * u end
                    end)
                end
            | Cosine =>
                let val mReal = Real.fromInt mExt
                in makeVec (n, fn i => Math.sin (Math.pi / mReal * (Real.fromInt i + 0.5))) end
            | Sine =>
                let val mReal = Real.fromInt mExt
                in makeVec (n, fn i => Math.sin (Math.pi / mReal * (Real.fromInt i + 0.5))) end
            | Vorbis =>
                let val mReal = Real.fromInt mExt
                in
                  makeVec (n, fn i =>
                    let val s = Math.sin (Math.pi * (Real.fromInt i + 0.5) / mReal)
                    in Math.sin (0.5 * Math.pi * s * s) end)
                end
            | Lanczos =>
                let val mMinus1 = Real.fromInt (mExt - 1)
                in
                  makeVec (n, fn i =>
                    if mExt mod 2 = 1 andalso i = (mExt - 1) div 2 then 1.0
                    else
                      let
                        val j = if 2 * i >= mExt then i else mExt - 1 - i
                      in
                        Special.sincPi (2.0 * Real.fromInt j / mMinus1 - 1.0)
                      end)
                end
            | _ => Tensor.ones TensorDtype.f64 [n]
    end

  fun window (args : window_kind * int * symmetry) : Tensor.f64 =
    windowWithLimits FftError.defaultLimits args

  (* ---- Slepian / DPSS Tapers via Lapack.eigh ---- *)

  fun dpssWithLimits (lim : FftError.limits)
                     {n : int, nw : real, kmax : int, sym : symmetry}
    : {tapers : Tensor.f64, ratios : Tensor.f64} =
    let
      val ctx = "SpectralWindow.dpss"
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "dpss length n must be positive, got " ^ Int.toString n)
        else ()
      val () = checkFiniteReal (ctx, "nw", nw)
      val () =
        if nw <= 0.0 orelse nw >= 0.5 * Real.fromInt n then
          FftError.fail (FftError.InvalidArgument, ctx,
            "dpss requires 0 < nw < n / 2")
        else if kmax < 1 orelse kmax > n then
          FftError.fail (FftError.InvalidArgument, ctx,
            "dpss requires 1 <= kmax <= n")
        else ()
      val mExt = case sym of Symmetric => n | Periodic => n + 1
      val mInf = IntInf.fromInt mExt
      val matElems = IntInf.* (mInf, mInf)
      val matBytes = IntInf.* (IntInf.fromInt 8, matElems)
      val () =
        if IntInf.> (matElems, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "dpss matrix elements " ^ IntInf.toString matElems
            ^ " exceed maxElements (" ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (matBytes, #maxPlanBytes lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "dpss workspace " ^ IntInf.toString matBytes
            ^ " bytes exceeds maxPlanBytes (" ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
        else if IntInf.> (matElems, maxRealVecInf) orelse IntInf.> (matElems, maxRealArrInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "dpss matrix exceeds RealVector/RealArray maxLen")
        else ()
      val wBand = nw / Real.fromInt mExt
      val cos2PiW = Math.cos (twoPi * wBand)
      val tArr = RealArray.array (mExt * mExt, 0.0)
      val () =
        let
          fun fill t =
            if t >= mExt then ()
            else
              let
                val c = 0.5 * Real.fromInt (mExt - 1 - 2 * t)
                val () = RealArray.update (tArr, t * mExt + t, c * c * cos2PiW)
                val () =
                  if t + 1 < mExt then
                    let
                      val e = 0.5 * Real.fromInt ((t + 1) * (mExt - 1 - t))
                    in
                      RealArray.update (tArr, t * mExt + (t + 1), e);
                      RealArray.update (tArr, (t + 1) * mExt + t, e)
                    end
                  else ()
              in
                fill (t + 1)
              end
        in
          fill 0
        end
      val matT = Tensor.fromRealVector ([mExt, mExt], RealArray.vector tArr)
      val {values = _, vectors} = Lapack.eigh {uplo = Lapack.Upper} matT
      val vecData = Tensor.toRealVector vectors

      val useN = FftPlan.nextFastLen (2 * mExt - 1)
      val rPlan = FftPlan.planRfftWithLimits lim useN
      val rScratch = FftPlan.allocRfftScratch rPlan
      val halfUse = useN div 2 + 1
      val padArr = RealArray.array (useN, 0.0)
      val specArr = RealArray.array (2 * halfUse, 0.0)
      val acfArr = RealArray.array (useN, 0.0)
      val rVec = RealArray.tabulate (mExt, fn m =>
        if m = 0 then 2.0 * wBand
        else 4.0 * wBand * Special.sincPi (2.0 * wBand * Real.fromInt m))

      val tapersArr = RealArray.array (kmax * n, 0.0)
      val ratiosArr = RealArray.array (kmax, 0.0)
      val vWork = RealArray.array (mExt, 0.0)

      fun processTaper k =
        if k >= kmax then ()
        else
          let
            val col = mExt - 1 - k
            fun load i =
              if i >= mExt then ()
              else
                (RealArray.update (vWork, i, RealVector.sub (vecData, i * mExt + col));
                 load (i + 1))
            val () = load 0
            val sgnMetric =
              if k mod 2 = 0 then
                neumaierSum (mExt, fn i => RealArray.sub (vWork, i))
              else
                neumaierSum (mExt, fn i =>
                  Real.fromInt (mExt - 1 - 2 * i) * RealArray.sub (vWork, i))
            val () =
              if sgnMetric < 0.0 then
                let
                  fun neg i =
                    if i >= mExt then ()
                    else (RealArray.update (vWork, i, ~(RealArray.sub (vWork, i))); neg (i + 1))
                in
                  neg 0
                end
              else ()

            (* Copy into zero-padded buffer and compute autocorrelation via RFFT *)
            fun copyPad i =
              if i >= mExt then ()
              else (RealArray.update (padArr, i, RealArray.sub (vWork, i)); copyPad (i + 1))
            fun zeroPad i =
              if i >= useN then ()
              else (RealArray.update (padArr, i, 0.0); zeroPad (i + 1))
            val () = copyPad 0
            val () = zeroPad mExt
            val () =
              FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                {src = RealArray.vector padArr, dst = specArr}
            fun powerSpec j =
              if j >= halfUse then ()
              else
                let
                  val re = RealArray.sub (specArr, 2 * j)
                  val im = RealArray.sub (specArr, 2 * j + 1)
                in
                  RealArray.update (specArr, 2 * j, re * re + im * im);
                  RealArray.update (specArr, 2 * j + 1, 0.0);
                  powerSpec (j + 1)
                end
            val () = powerSpec 0
            val () =
              FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
                {src = RealArray.vector specArr, dst = acfArr}
            val rawRatio = neumaierSum (mExt, fn m =>
              RealArray.sub (acfArr, m) * RealArray.sub (rVec, m))
            val ratio =
              if rawRatio < 0.0 then 0.0
              else if rawRatio > 1.0 then 1.0
              else rawRatio
            val () = RealArray.update (ratiosArr, k, ratio)

            val rowOff = k * n
            fun storeOut i =
              if i >= n then ()
              else (RealArray.update (tapersArr, rowOff + i, RealArray.sub (vWork, i));
                    storeOut (i + 1))
            val () = storeOut 0
          in
            processTaper (k + 1)
          end
      val () = processTaper 0
    in
      {
        tapers = Tensor.fromRealVector ([kmax, n], RealArray.vector tapersArr),
        ratios = Tensor.fromRealVector ([kmax], RealArray.vector ratiosArr)
      }
    end

  fun dpss (args : {n : int, nw : real, kmax : int, sym : symmetry})
    : {tapers : Tensor.f64, ratios : Tensor.f64} =
    dpssWithLimits FftError.defaultLimits args

  (* ---- Window Figures of Merit & Overlap Constraints ---- *)

  fun coherentGain (w : Tensor.f64) : real =
    let
      val v = validateWindowTensor ("SpectralWindow.coherentGain", w)
      val n = RealVector.length v
      val sumW = neumaierSum (n, fn i => RealVector.sub (v, i))
    in
      sumW / Real.fromInt n
    end

  fun enbw (w : Tensor.f64) : real =
    let
      val ctx = "SpectralWindow.enbw"
      val v = validateWindowTensor (ctx, w)
      val n = RealVector.length v
      val sumW = neumaierSum (n, fn i => RealVector.sub (v, i))
    in
      if Real.== (sumW, 0.0) then
        FftError.fail (FftError.InvalidArgument, ctx,
          "window coherent sum is zero; ENBW is undefined")
      else
        let
          val sumW2 = neumaierSum (n, fn i =>
            let val x = RealVector.sub (v, i) in x * x end)
        in
          (Real.fromInt n * sumW2) / (sumW * sumW)
        end
    end

  fun processingGain (w : Tensor.f64) : real =
    let
      val ctx = "SpectralWindow.processingGain"
      val v = validateWindowTensor (ctx, w)
      val n = RealVector.length v
      val sumW = neumaierSum (n, fn i => RealVector.sub (v, i))
      val sumW2 = neumaierSum (n, fn i =>
        let val x = RealVector.sub (v, i) in x * x end)
    in
      if Real.== (sumW, 0.0) orelse Real.== (sumW2, 0.0) then
        FftError.fail (FftError.InvalidArgument, ctx,
          "window sum or energy is zero; processingGain is undefined")
      else
        10.0 * Math.log10 ((sumW * sumW) / sumW2)
    end

  fun scallopingLoss (w : Tensor.f64) : real =
    let
      val ctx = "SpectralWindow.scallopingLoss"
      val v = validateWindowTensor (ctx, w)
      val n = RealVector.length v
      val sumW = neumaierSum (n, fn i => RealVector.sub (v, i))
    in
      if Real.== (sumW, 0.0) then
        FftError.fail (FftError.InvalidArgument, ctx,
          "window coherent sum is zero; scallopingLoss is undefined")
      else
        let
          val step = Math.pi / Real.fromInt n
          val reSum = neumaierSum (n, fn i =>
            RealVector.sub (v, i) * Math.cos (step * Real.fromInt i))
          val imSum = neumaierSum (n, fn i =>
            ~(RealVector.sub (v, i) * Math.sin (step * Real.fromInt i)))
          val halfBinMag = Special.hypot (reSum, imSum)
          val ratio = halfBinMag / Real.abs sumW
        in
          if Real.<= (ratio, 0.0) then Real.posInf
          else ~20.0 * Math.log10 ratio
        end
    end

  fun sortArrayInPlace (arr : RealArray.array) : unit =
    let
      val n = RealArray.length arr
      fun insert (i, key) =
        let
          fun shift j =
            if j < 0 then RealArray.update (arr, 0, key)
            else
              let val x = RealArray.sub (arr, j)
              in
                if x > key then (RealArray.update (arr, j + 1, x); shift (j - 1))
                else RealArray.update (arr, j + 1, key)
              end
        in
          shift (i - 1)
        end
      fun loop i =
        if i >= n then ()
        else (insert (i, RealArray.sub (arr, i)); loop (i + 1))
    in
      loop 1
    end

  fun checkCola {window = w : Tensor.f64, nperseg : int, noverlap : int, tol : real} : bool =
    let
      val ctx = "SpectralWindow.checkCola"
      val () =
        if nperseg < 1 then
          FftError.fail (FftError.InvalidLength, ctx,
            "nperseg must be >= 1, got " ^ Int.toString nperseg)
        else if noverlap < 0 orelse noverlap >= nperseg then
          FftError.fail (FftError.InvalidArgument, ctx,
            "noverlap must satisfy 0 <= noverlap < nperseg")
        else ()
      val () = checkFiniteReal (ctx, "tol", tol)
      val () =
        if tol < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "tol must be non-negative")
        else ()
      val v = validateWindowTensor (ctx, w)
      val () =
        if RealVector.length v <> nperseg then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "window length " ^ Int.toString (RealVector.length v)
            ^ " does not match nperseg " ^ Int.toString nperseg)
        else ()
      val step = nperseg - noverlap
      val binsums = RealArray.array (step, 0.0)
      fun accum i =
        if i >= nperseg then ()
        else
          let val r = i mod step
          in RealArray.update (binsums, r, RealArray.sub (binsums, r) + RealVector.sub (v, i));
             accum (i + 1)
          end
      val () = accum 0
      val sorted = RealArray.tabulate (step, fn i => RealArray.sub (binsums, i))
      val () = sortArrayInPlace sorted
      val med =
        if step mod 2 = 1 then RealArray.sub (sorted, step div 2)
        else 0.5 * (RealArray.sub (sorted, step div 2 - 1) + RealArray.sub (sorted, step div 2))
      fun maxDev (i, mx) =
        if i >= step then mx
        else maxDev (i + 1, Real.max (mx, Real.abs (RealArray.sub (binsums, i) - med)))
    in
      maxDev (0, 0.0) < tol
    end

  fun checkNola {window = w : Tensor.f64, nperseg : int, noverlap : int, tol : real} : bool =
    let
      val ctx = "SpectralWindow.checkNola"
      val () =
        if nperseg < 1 then
          FftError.fail (FftError.InvalidLength, ctx,
            "nperseg must be >= 1, got " ^ Int.toString nperseg)
        else if noverlap < 0 orelse noverlap >= nperseg then
          FftError.fail (FftError.InvalidArgument, ctx,
            "noverlap must satisfy 0 <= noverlap < nperseg")
        else ()
      val () = checkFiniteReal (ctx, "tol", tol)
      val () =
        if tol < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "tol must be non-negative")
        else ()
      val v = validateWindowTensor (ctx, w)
      val () =
        if RealVector.length v <> nperseg then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "window length " ^ Int.toString (RealVector.length v)
            ^ " does not match nperseg " ^ Int.toString nperseg)
        else ()
      val step = nperseg - noverlap
      val binsums = RealArray.array (step, 0.0)
      fun accum i =
        if i >= nperseg then ()
        else
          let
            val r = i mod step
            val x = RealVector.sub (v, i)
          in
            RealArray.update (binsums, r, RealArray.sub (binsums, r) + x * x);
            accum (i + 1)
          end
      val () = accum 0
      fun minVal (i, mn) =
        if i >= step then mn
        else minVal (i + 1, Real.min (mn, RealArray.sub (binsums, i)))
    in
      minVal (1, RealArray.sub (binsums, 0)) > tol
    end
end
