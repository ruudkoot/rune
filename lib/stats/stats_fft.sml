(* Internal unexported pure-SML binary64 Cooley-Tukey radix-2 and Bluestein
   arbitrary-N FFT, IFFT, real FFT, power spectrum, and O(N log N) linear
   autocovariance via zero-padded FFT. *)
structure StatsFft :
sig
  val fft : RealVector.vector * RealVector.vector -> RealVector.vector * RealVector.vector
  val ifft : RealVector.vector * RealVector.vector -> RealVector.vector * RealVector.vector
  val rfft : RealVector.vector -> RealVector.vector * RealVector.vector
  val powerSpectrum : RealVector.vector -> RealVector.vector
  val autocovarianceFft : RealVector.vector -> RealVector.vector
end =
struct
  val twoPi = 2.0 * Math.pi

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun isPowerOfTwo (n : int) : bool =
    n > 0 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun nextPowerOfTwo (n : int) : int =
    let
      fun loop p = if p >= n then p else loop (p * 2)
    in
      if n <= 1 then 1 else loop 1
    end

  (* In-place iterative Cooley-Tukey radix-2 FFT (dir = ~1.0 for forward, 1.0 for inverse). *)
  fun radix2InPlace (re : RealArray.array, im : RealArray.array, n : int, dir : real) : unit =
    let
      fun bitReverse (i, j) =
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
            fun nextBit (k, m) =
              if m > 0 andalso k >= m then nextBit (k - m, m div 2)
              else k + m
          in
            bitReverse (i + 1, nextBit (j, n div 2))
          end

      val () = bitReverse (0, 0)

      fun stageLoop len =
        if len > n then ()
        else
          let
            val half = len div 2
            val angle = dir * twoPi / Real.fromInt len
            val wlenRe = Math.cos angle
            val wlenIm = Math.sin angle
            fun blockLoop base =
              if base >= n then ()
              else
                let
                  fun butterfly (j, wRe, wIm) =
                    if j >= half then ()
                    else
                      let
                        val i0 = base + j
                        val i1 = i0 + half
                        val uRe = RealArray.sub (re, i0)
                        val uIm = RealArray.sub (im, i0)
                        val vRe = RealArray.sub (re, i1)
                        val vIm = RealArray.sub (im, i1)
                        val tRe = vRe * wRe - vIm * wIm
                        val tIm = vRe * wIm + vIm * wRe
                        val wRe' = wRe * wlenRe - wIm * wlenIm
                        val wIm' = wRe * wlenIm + wIm * wlenRe
                      in
                        RealArray.update (re, i0, uRe + tRe);
                        RealArray.update (im, i0, uIm + tIm);
                        RealArray.update (re, i1, uRe - tRe);
                        RealArray.update (im, i1, uIm - tIm);
                        butterfly (j + 1, wRe', wIm')
                      end
                in
                  butterfly (0, 1.0, 0.0);
                  blockLoop (base + len)
                end
          in
            blockLoop 0;
            stageLoop (len * 2)
          end
    in
      stageLoop 2
    end

  fun chirpAngle (k : int, n : int) : real =
    let
      val fk = IntInf.fromInt k
      val twoN = IntInf.fromInt (2 * n)
      val idx = IntInf.toInt (IntInf.mod (fk * fk, twoN))
    in
      Math.pi * Real.fromInt idx / Real.fromInt n
    end

  fun bluestein (reVec : RealVector.vector, imVec : RealVector.vector, n : int, dir : real) : RealVector.vector * RealVector.vector =
    let
      val m = nextPowerOfTwo (2 * n - 1)
      val aRe = RealArray.array (m, 0.0)
      val aIm = RealArray.array (m, 0.0)
      val bRe = RealArray.array (m, 0.0)
      val bIm = RealArray.array (m, 0.0)
      val cRe = RealArray.array (n, 0.0)
      val cIm = RealArray.array (n, 0.0)

      fun initChirp i =
        if i >= n then ()
        else
          let
            val ang = dir * chirpAngle (i, n)
            val wr = Math.cos ang
            val wi = Math.sin ang
            val xr = RealVector.sub (reVec, i)
            val xi = RealVector.sub (imVec, i)
          in
            RealArray.update (cRe, i, wr);
            RealArray.update (cIm, i, wi);
            (* a[i] = x[i] * conj(chirp[i]) for dir = -1; generally x[i] * exp(dir * i * pi * k^2 / n) *)
            RealArray.update (aRe, i, xr * wr - xi * wi);
            RealArray.update (aIm, i, xr * wi + xi * wr);
            (* b[i] = exp(-dir * i * pi * k^2 / n) *)
            RealArray.update (bRe, i, wr);
            RealArray.update (bIm, i, ~wi);
            if i > 0 then (
              RealArray.update (bRe, m - i, wr);
              RealArray.update (bIm, m - i, ~wi)
            ) else ();
            initChirp (i + 1)
          end
      val () = initChirp 0
      val () = radix2InPlace (aRe, aIm, m, ~1.0)
      val () = radix2InPlace (bRe, bIm, m, ~1.0)

      fun mulLoop i =
        if i >= m then ()
        else
          let
            val ar = RealArray.sub (aRe, i)
            val ai = RealArray.sub (aIm, i)
            val br = RealArray.sub (bRe, i)
            val bi = RealArray.sub (bIm, i)
          in
            RealArray.update (aRe, i, ar * br - ai * bi);
            RealArray.update (aIm, i, ar * bi + ai * br);
            mulLoop (i + 1)
          end
      val () = mulLoop 0
      val () = radix2InPlace (aRe, aIm, m, 1.0)

      val invM = 1.0 / Real.fromInt m
      val outRe = RealArray.array (n, 0.0)
      val outIm = RealArray.array (n, 0.0)
      fun finLoop i =
        if i >= n then ()
        else
          let
            val yr = RealArray.sub (aRe, i) * invM
            val yi = RealArray.sub (aIm, i) * invM
            val wr = RealArray.sub (cRe, i)
            val wi = RealArray.sub (cIm, i)
          in
            RealArray.update (outRe, i, yr * wr - yi * wi);
            RealArray.update (outIm, i, yr * wi + yi * wr);
            finLoop (i + 1)
          end
      val () = finLoop 0
    in
      (RealArray.vector outRe, RealArray.vector outIm)
    end

  fun fftCore (reVec : RealVector.vector, imVec : RealVector.vector, dir : real) : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length reVec
    in
      if n <> RealVector.length imVec then
        StatsError.fail (StatsError.ShapeMismatch, "StatsFft: real and imaginary lengths differ")
      else if n = 0 then
        StatsError.fail (StatsError.EmptyData, "StatsFft: empty input vector")
      else if n > #maxSamples StatsError.defaultLimits then
        StatsError.fail (StatsError.LimitExceeded, "StatsFft: input length exceeds maxSamples")
      else
        let
          val () = checkFiniteVec ("StatsFft.re", reVec)
          val () = checkFiniteVec ("StatsFft.im", imVec)
        in
          if n = 1 then (reVec, imVec)
          else if isPowerOfTwo n then
            let
              val reArr = RealArray.tabulate (n, fn i => RealVector.sub (reVec, i))
              val imArr = RealArray.tabulate (n, fn i => RealVector.sub (imVec, i))
              val () = radix2InPlace (reArr, imArr, n, dir)
            in
              (RealArray.vector reArr, RealArray.vector imArr)
            end
          else
            bluestein (reVec, imVec, n, dir)
        end
    end

  fun fft (reVec : RealVector.vector, imVec : RealVector.vector) : RealVector.vector * RealVector.vector =
    fftCore (reVec, imVec, ~1.0)

  fun ifft (reVec : RealVector.vector, imVec : RealVector.vector) : RealVector.vector * RealVector.vector =
    let
      val (outRe, outIm) = fftCore (reVec, imVec, 1.0)
      val n = RealVector.length outRe
      val invN = 1.0 / Real.fromInt n
    in
      (RealVector.map (fn x => x * invN) outRe,
       RealVector.map (fn x => x * invN) outIm)
    end

  fun rfft (x : RealVector.vector) : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length x
    in
      if n = 0 then
        StatsError.fail (StatsError.EmptyData, "StatsFft.rfft: empty input vector")
      else if n > #maxSamples StatsError.defaultLimits then
        StatsError.fail (StatsError.LimitExceeded, "StatsFft.rfft: input length exceeds maxSamples")
      else
        let
          val () = checkFiniteVec ("StatsFft.rfft", x)
          val half = n div 2 + 1
        in
          if n = 1 then (x, RealVector.fromList [0.0])
          else if n mod 2 = 0 then
            let
              (* Pack even/odd indices into length n/2 complex DFT for 2x speedup *)
              val m = n div 2
              val zRe = RealVector.tabulate (m, fn k => RealVector.sub (x, 2 * k))
              val zIm = RealVector.tabulate (m, fn k => RealVector.sub (x, 2 * k + 1))
              val (fRe, fIm) = fftCore (zRe, zIm, ~1.0)
              val outRe = RealArray.array (half, 0.0)
              val outIm = RealArray.array (half, 0.0)
              val f0r = RealVector.sub (fRe, 0)
              val f0i = RealVector.sub (fIm, 0)
              val () = RealArray.update (outRe, 0, f0r + f0i)
              val () = RealArray.update (outIm, 0, 0.0)
              val () = RealArray.update (outRe, m, f0r - f0i)
              val () = RealArray.update (outIm, m, 0.0)
              fun unpack k =
                if k >= m then ()
                else
                  let
                    val mk = m - k
                    val zkr = RealVector.sub (fRe, k)
                    val zki = RealVector.sub (fIm, k)
                    val zmkr = RealVector.sub (fRe, mk)
                    val zmki = RealVector.sub (fIm, mk)
                    val er = 0.5 * (zkr + zmkr)
                    val ei = 0.5 * (zki - zmki)
                    val or_ = 0.5 * (zki + zmki)
                    val oi = ~0.5 * (zkr - zmkr)
                    val ang = ~(twoPi * Real.fromInt k / Real.fromInt n)
                    val wr = Math.cos ang
                    val wi = Math.sin ang
                    val tr = or_ * wr - oi * wi
                    val ti = or_ * wi + oi * wr
                  in
                    RealArray.update (outRe, k, er + tr);
                    RealArray.update (outIm, k, ei + ti);
                    unpack (k + 1)
                  end
              val () = unpack 1
            in
              (RealArray.vector outRe, RealArray.vector outIm)
            end
          else
            let
              val zeros = RealVector.tabulate (n, fn _ => 0.0)
              val (fRe, fIm) = fftCore (x, zeros, ~1.0)
            in
              (RealVector.tabulate (half, fn k => RealVector.sub (fRe, k)),
               RealVector.tabulate (half, fn k => RealVector.sub (fIm, k)))
            end
        end
    end

  fun powerSpectrum (x : RealVector.vector) : RealVector.vector =
    let
      val (fRe, fIm) = rfft x
      val k = RealVector.length fRe
    in
      RealVector.tabulate (k, fn i =>
        let
          val r = RealVector.sub (fRe, i)
          val im = RealVector.sub (fIm, i)
        in
          r * r + im * im
        end)
    end

  (* Biased sample linear autocovariance gamma_hat(k) = (1/N) sum_{t=0}^{N-1-k} (x_t - mean)(x_{t+k} - mean)
     computed in O(N log N) via zero-padding to next power of 2 >= 2N. *)
  fun autocovarianceFft (x : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length x
    in
      if n = 0 then
        StatsError.fail (StatsError.EmptyData, "StatsFft.autocovarianceFft: empty input vector")
      else if n > #maxSamples StatsError.defaultLimits then
        StatsError.fail (StatsError.LimitExceeded, "StatsFft.autocovarianceFft: input length exceeds maxSamples")
      else
        let
          val () = checkFiniteVec ("StatsFft.autocovarianceFft", x)
          val sum = RealVector.foldl (op +) 0.0 x
          val mean = sum / Real.fromInt n
          val m = nextPowerOfTwo (2 * n)
          val reArr = RealArray.array (m, 0.0)
          val imArr = RealArray.array (m, 0.0)
          fun fill i =
            if i >= n then ()
            else (
              RealArray.update (reArr, i, RealVector.sub (x, i) - mean);
              fill (i + 1)
            )
          val () = fill 0
          val () = radix2InPlace (reArr, imArr, m, ~1.0)
          fun sqLoop i =
            if i >= m then ()
            else
              let
                val r = RealArray.sub (reArr, i)
                val im = RealArray.sub (imArr, i)
              in
                RealArray.update (reArr, i, r * r + im * im);
                RealArray.update (imArr, i, 0.0);
                sqLoop (i + 1)
              end
          val () = sqLoop 0
          val () = radix2InPlace (reArr, imArr, m, 1.0)
          val scale = 1.0 / (Real.fromInt m * Real.fromInt n)
        in
          RealVector.tabulate (n, fn k => RealArray.sub (reArr, k) * scale)
        end
    end
end
