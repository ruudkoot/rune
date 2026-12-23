(* Acoustic DSP transforms, Whisper-exact log-Mel spectrograms, MFCCs, YIN F0
   pitch tracking, and Levinson-Durbin LPC/formant estimation.

   Implements: SPEECH_FEATURE *)
structure SpeechFeature :> SPEECH_FEATURE =
struct
  datatype window_kind =
      Hann
    | Hamming
    | Blackman
    | Povey
    | Rect

  datatype mel_scale =
      Slaney
    | Htk

  val twoPi = 2.0 * Math.pi

  fun failAudio msg = SpeechError.fail (SpeechError.AudioFormat, msg)

  (* ---- Window Generation ---- *)

  fun window (kind : window_kind, n : int) : real vector =
    let
      val () =
        if n <= 0 then failAudio ("window length must be positive, got " ^ Int.toString n)
        else SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, n)
      val nr = Real.fromInt n
    in
      if n = 1 then
        Vector.fromList [1.0]
      else
        case kind of
          Rect => Vector.tabulate (n, fn _ => 1.0)
        | Hann =>
            Vector.tabulate (n, fn k =>
              0.5 * (1.0 - Math.cos (twoPi * Real.fromInt k / nr)))
        | Hamming =>
            Vector.tabulate (n, fn k =>
              0.54 - 0.46 * Math.cos (twoPi * Real.fromInt k / nr))
        | Blackman =>
            Vector.tabulate (n, fn k =>
              let
                val a = twoPi * Real.fromInt k / nr
              in
                0.42 - 0.5 * Math.cos a + 0.08 * Math.cos (2.0 * a)
              end)
        | Povey =>
            Vector.tabulate (n, fn k =>
              let
                val h = 0.5 * (1.0 - Math.cos (twoPi * Real.fromInt k / nr))
              in
                if h <= 0.0 then 0.0 else Math.pow (h, 0.85)
              end)
    end

  fun padWindow (kind : window_kind, winLen : int, nFft : int) : RealVector.vector =
    let
      val () =
        if winLen <= 0 orelse winLen > nFft then
          failAudio ("winLength (" ^ Int.toString winLen ^ ") must satisfy 1 <= winLength <= nFft (" ^ Int.toString nFft ^ ")")
        else ()
      val w = window (kind, winLen)
      val leftPad = (nFft - winLen) div 2
    in
      RealVector.tabulate (nFft, fn i =>
        let
          val j = i - leftPad
        in
          if j >= 0 andalso j < winLen then Vector.sub (w, j) else 0.0
        end)
    end

  (* ---- Radix-2 & Bluestein FFT Engine ---- *)

  fun isPow2 (n : int) : bool =
    n > 0 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun nextPow2 (n : int) : int =
    let
      fun loop p = if p >= n then p else loop (p * 2)
    in
      loop 1
    end

  fun log2Pow2 (n : int) : int =
    let
      fun loop (k, acc) = if k <= 1 then acc else loop (k div 2, acc + 1)
    in
      loop (n, 0)
    end

  type radix2_plan = {
    size : int,
    bitrev : int vector,
    cosTab : RealVector.vector,
    sinTab : RealVector.vector
  }

  fun makeRadix2Plan (m : int) : radix2_plan =
    let
      val bits = log2Pow2 m
      val bitrev =
        Vector.tabulate (m, fn i =>
          let
            fun rev (k, x, acc) =
              if k >= bits then acc
              else rev (k + 1, x div 2, acc * 2 + (x mod 2))
          in
            rev (0, i, 0)
          end)
      val half = m div 2
      val mr = Real.fromInt m
      val cosTab = RealVector.tabulate (half, fn k => Math.cos (twoPi * Real.fromInt k / mr))
      val sinTab = RealVector.tabulate (half, fn k => ~(Math.sin (twoPi * Real.fromInt k / mr)))
    in
      {size = m, bitrev = bitrev, cosTab = cosTab, sinTab = sinTab}
    end

  fun execRadix2InPlace (plan : radix2_plan, forward : bool, re : RealArray.array, im : RealArray.array) : unit =
    let
      val m = #size plan
      val bitrev = #bitrev plan
      val cosTab = #cosTab plan
      val sinTab = #sinTab plan
      val sign = if forward then 1.0 else ~1.0

      fun permute i =
        if i >= m then ()
        else
          let
            val j = Vector.sub (bitrev, i)
          in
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
            else ();
            permute (i + 1)
          end

      fun stage len =
        if len > m then ()
        else
          let
            val halfLen = len div 2
            val step = m div len
            fun block start =
              if start >= m then ()
              else
                let
                  fun butterfly j =
                    if j >= halfLen then ()
                    else
                      let
                        val idx = j * step
                        val wr = RealVector.sub (cosTab, idx)
                        val wi = sign * RealVector.sub (sinTab, idx)
                        val i0 = start + j
                        val i1 = i0 + halfLen
                        val xr = RealArray.sub (re, i1)
                        val xi = RealArray.sub (im, i1)
                        val tr = wr * xr - wi * xi
                        val ti = wr * xi + wi * xr
                        val ur = RealArray.sub (re, i0)
                        val ui = RealArray.sub (im, i0)
                      in
                        RealArray.update (re, i0, ur + tr);
                        RealArray.update (im, i0, ui + ti);
                        RealArray.update (re, i1, ur - tr);
                        RealArray.update (im, i1, ui - ti);
                        butterfly (j + 1)
                      end
                in
                  butterfly 0;
                  block (start + len)
                end
          in
            block 0;
            stage (len * 2)
          end
    in
      permute 0;
      stage 2;
      if not forward then
        let
          val invM = 1.0 / Real.fromInt m
          fun scale i =
            if i >= m then ()
            else
              (RealArray.update (re, i, RealArray.sub (re, i) * invM);
               RealArray.update (im, i, RealArray.sub (im, i) * invM);
               scale (i + 1))
        in
          scale 0
        end
      else ()
    end

  datatype fft_plan =
      Trivial1
    | Radix2 of radix2_plan
    | Bluestein of {
        n : int,
        m : int,
        r2 : radix2_plan,
        wRe : RealVector.vector,
        wIm : RealVector.vector,
        bFftRe : RealVector.vector,
        bFftIm : RealVector.vector
      }

  fun makeFftPlan (n : int) : fft_plan =
    if n = 1 then Trivial1
    else if isPow2 n then Radix2 (makeRadix2Plan n)
    else
      let
        val m = nextPow2 (2 * n - 1)
        val r2 = makeRadix2Plan m
        val twoN = IntInf.fromInt (2 * n)
        val nr = Real.fromInt n
        val wRe =
          RealVector.tabulate (n, fn k =>
            let
              val kInf = IntInf.fromInt k
              val sqMod = IntInf.toInt (IntInf.mod (IntInf.* (kInf, kInf), twoN))
              val theta = ~(Math.pi * Real.fromInt sqMod / nr)
            in
              Math.cos theta
            end)
        val wIm =
          RealVector.tabulate (n, fn k =>
            let
              val kInf = IntInf.fromInt k
              val sqMod = IntInf.toInt (IntInf.mod (IntInf.* (kInf, kInf), twoN))
              val theta = ~(Math.pi * Real.fromInt sqMod / nr)
            in
              Math.sin theta
            end)
        val bRe = RealArray.array (m, 0.0)
        val bIm = RealArray.array (m, 0.0)
        val () = RealArray.update (bRe, 0, 1.0)
        fun fillB k =
          if k >= n then ()
          else
            let
              val wr = RealVector.sub (wRe, k)
              val wi = ~(RealVector.sub (wIm, k))
            in
              RealArray.update (bRe, k, wr);
              RealArray.update (bIm, k, wi);
              RealArray.update (bRe, m - k, wr);
              RealArray.update (bIm, m - k, wi);
              fillB (k + 1)
            end
        val () = fillB 1
        val () = execRadix2InPlace (r2, true, bRe, bIm)
      in
        Bluestein {
          n = n,
          m = m,
          r2 = r2,
          wRe = wRe,
          wIm = wIm,
          bFftRe = RealArray.vector bRe,
          bFftIm = RealArray.vector bIm
        }
      end

  type fft_scratch = {
    aRe : RealArray.array,
    aIm : RealArray.array
  }

  fun makeFftScratch (plan : fft_plan) : fft_scratch =
    case plan of
      Trivial1 => {aRe = RealArray.array (1, 0.0), aIm = RealArray.array (1, 0.0)}
    | Radix2 r2 => {aRe = RealArray.array (#size r2, 0.0), aIm = RealArray.array (#size r2, 0.0)}
    | Bluestein b => {aRe = RealArray.array (#m b, 0.0), aIm = RealArray.array (#m b, 0.0)}

  (* Executes 1-D FFT in-place on `re[0..n-1]`, `im[0..n-1]` using preallocated `scratch`. *)
  fun execFftInPlace (plan : fft_plan, scratch : fft_scratch, forward : bool,
                      re : RealArray.array, im : RealArray.array) : unit =
    case plan of
      Trivial1 => ()
    | Radix2 r2 => execRadix2InPlace (r2, forward, re, im)
    | Bluestein {n, m, r2, wRe, wIm, bFftRe, bFftIm} =>
        let
          val aRe = #aRe scratch
          val aIm = #aIm scratch
          fun conjInput i =
            if i >= n then ()
            else (RealArray.update (im, i, ~(RealArray.sub (im, i))); conjInput (i + 1))
          val () = if not forward then conjInput 0 else ()
          fun fillA k =
            if k >= n then ()
            else
              let
                val xr = RealArray.sub (re, k)
                val xi = RealArray.sub (im, k)
                val wr = RealVector.sub (wRe, k)
                val wi = RealVector.sub (wIm, k)
              in
                RealArray.update (aRe, k, xr * wr - xi * wi);
                RealArray.update (aIm, k, xr * wi + xi * wr);
                fillA (k + 1)
              end
          fun zeroTail k =
            if k >= m then ()
            else
              (RealArray.update (aRe, k, 0.0);
               RealArray.update (aIm, k, 0.0);
               zeroTail (k + 1))
          val () = fillA 0
          val () = zeroTail n
          val () = execRadix2InPlace (r2, true, aRe, aIm)
          fun mulB k =
            if k >= m then ()
            else
              let
                val ar = RealArray.sub (aRe, k)
                val ai = RealArray.sub (aIm, k)
                val br = RealVector.sub (bFftRe, k)
                val bi = RealVector.sub (bFftIm, k)
              in
                RealArray.update (aRe, k, ar * br - ai * bi);
                RealArray.update (aIm, k, ar * bi + ai * br);
                mulB (k + 1)
              end
          val () = mulB 0
          val () = execRadix2InPlace (r2, false, aRe, aIm)
          val invN = 1.0 / Real.fromInt n
          fun finish k =
            if k >= n then ()
            else
              let
                val cr = RealArray.sub (aRe, k)
                val ci = RealArray.sub (aIm, k)
                val wr = RealVector.sub (wRe, k)
                val wi = RealVector.sub (wIm, k)
                val yr = cr * wr - ci * wi
                val yi = cr * wi + ci * wr
              in
                if forward then
                  (RealArray.update (re, k, yr);
                   RealArray.update (im, k, yi))
                else
                  (RealArray.update (re, k, yr * invN);
                   RealArray.update (im, k, ~(yi * invN)));
                finish (k + 1)
              end
        in
          finish 0
        end

  (* ---- Half-Length Real FFT Plan ---- *)

  datatype rfft_plan =
      RfftEven of {
        n : int,
        halfN : int,
        cPlan : fft_plan,
        cScratch : fft_scratch,
        zRe : RealArray.array,
        zIm : RealArray.array,
        uCos : RealVector.vector,
        uSin : RealVector.vector
      }
    | RfftOdd of {
        n : int,
        cPlan : fft_plan,
        cScratch : fft_scratch,
        zRe : RealArray.array,
        zIm : RealArray.array
      }

  fun makeRfftPlan (n : int) : rfft_plan =
    if n mod 2 = 0 then
      let
        val halfN = n div 2
        val cPlan = makeFftPlan halfN
        val cScratch = makeFftScratch cPlan
        val nr = Real.fromInt n
      in
        RfftEven {
          n = n,
          halfN = halfN,
          cPlan = cPlan,
          cScratch = cScratch,
          zRe = RealArray.array (halfN, 0.0),
          zIm = RealArray.array (halfN, 0.0),
          uCos = RealVector.tabulate (halfN, fn k => Math.cos (twoPi * Real.fromInt k / nr)),
          uSin = RealVector.tabulate (halfN, fn k => ~(Math.sin (twoPi * Real.fromInt k / nr)))
        }
      end
    else
      let
        val cPlan = makeFftPlan n
      in
        RfftOdd {
          n = n,
          cPlan = cPlan,
          cScratch = makeFftScratch cPlan,
          zRe = RealArray.array (n, 0.0),
          zIm = RealArray.array (n, 0.0)
        }
      end

  (* Computes real-to-complex FFT of `input[0..n-1]`, writing bins `0 .. n div 2` into `outRe`, `outIm`. *)
  fun execRfft (plan : rfft_plan, getX : int -> real, outRe : RealArray.array, outIm : RealArray.array) : unit =
    case plan of
      RfftEven {halfN, cPlan, cScratch, zRe, zIm, uCos, uSin, ...} =>
        let
          fun pack k =
            if k >= halfN then ()
            else
              (RealArray.update (zRe, k, getX (2 * k));
               RealArray.update (zIm, k, getX (2 * k + 1));
               pack (k + 1))
          val () = pack 0
          val () = execFftInPlace (cPlan, cScratch, true, zRe, zIm)
          val z0r = RealArray.sub (zRe, 0)
          val z0i = RealArray.sub (zIm, 0)
          val () = RealArray.update (outRe, 0, z0r + z0i)
          val () = RealArray.update (outIm, 0, 0.0)
          val () = RealArray.update (outRe, halfN, z0r - z0i)
          val () = RealArray.update (outIm, halfN, 0.0)
          fun unpack k =
            if k >= halfN then ()
            else
              let
                val km = halfN - k
                val zr = RealArray.sub (zRe, k)
                val zi = RealArray.sub (zIm, k)
                val cr = RealArray.sub (zRe, km)
                val ci = RealArray.sub (zIm, km)
                val evenRe = 0.5 * (zr + cr)
                val evenIm = 0.5 * (zi - ci)
                val oddRe = 0.5 * (zi + ci)
                val oddIm = 0.5 * (cr - zr)
                val uc = RealVector.sub (uCos, k)
                val us = RealVector.sub (uSin, k)
                val twRe = oddRe * uc - oddIm * us
                val twIm = oddRe * us + oddIm * uc
              in
                RealArray.update (outRe, k, evenRe + twRe);
                RealArray.update (outIm, k, evenIm + twIm);
                unpack (k + 1)
              end
        in
          unpack 1
        end
    | RfftOdd {n, cPlan, cScratch, zRe, zIm} =>
        let
          val nBins = n div 2 + 1
          fun copyIn k =
            if k >= n then ()
            else
              (RealArray.update (zRe, k, getX k);
               RealArray.update (zIm, k, 0.0);
               copyIn (k + 1))
          val () = copyIn 0
          val () = execFftInPlace (cPlan, cScratch, true, zRe, zIm)
          fun copyOut k =
            if k >= nBins then ()
            else
              (RealArray.update (outRe, k, RealArray.sub (zRe, k));
               RealArray.update (outIm, k, RealArray.sub (zIm, k));
               copyOut (k + 1))
        in
          copyOut 0
        end

  (* ---- Public Tensor FFT / IFFT / RFFT / IRFFT ---- *)

  fun validateFftTensor (name : string, shp : int list) : int * int =
    case List.rev shp of
      [] => failAudio (name ^ ": expected tensor of rank >= 1, got scalar")
    | n :: rest =>
        if n <= 0 then failAudio (name ^ ": last dimension must be positive, got " ^ Int.toString n)
        else
          let
            val () = SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, n)
            val batches = List.foldl op * 1 rest
            val () = SpeechError.checkCap ("audioFrames", #maxAudioFrames SpeechError.defaults, batches * n)
          in
            (batches, n)
          end

  fun fftCore (forward : bool) (x : TensorDtype.complex128 Tensor.t) : TensorDtype.complex128 Tensor.t =
    let
      val shp = Tensor.shape x
      val (batches, n) = validateFftTensor (if forward then "fft" else "ifft", shp)
      val inVec = Tensor.toVector x
      val plan = makeFftPlan n
      val scratch = makeFftScratch plan
      val re = RealArray.array (n, 0.0)
      val im = RealArray.array (n, 0.0)
      val outArr = Array.array (batches * n, {re = 0.0, im = 0.0})

      fun runBatch b =
        if b >= batches then ()
        else
          let
            val base = b * n
            fun load k =
              if k >= n then ()
              else
                let
                  val {re = r, im = i} = Vector.sub (inVec, base + k)
                in
                  RealArray.update (re, k, r);
                  RealArray.update (im, k, i);
                  load (k + 1)
                end
            val () = load 0
            val () = execFftInPlace (plan, scratch, forward, re, im)
            fun store k =
              if k >= n then ()
              else
                (Array.update (outArr, base + k, {re = RealArray.sub (re, k), im = RealArray.sub (im, k)});
                 store (k + 1))
          in
            store 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromVector TensorDtype.c128 (shp, Array.vector outArr)
    end

  val fft = fftCore true
  val ifft = fftCore false

  fun rfft (x : real Tensor.t) : TensorDtype.complex128 Tensor.t =
    let
      val shp = Tensor.shape x
      val (batches, n) = validateFftTensor ("rfft", shp)
      val nBins = n div 2 + 1
      val outShp =
        case List.rev shp of
          _ :: revPrefix => List.rev (nBins :: revPrefix)
        | [] => [nBins]
      val inVec = Tensor.toRealVector x
      val plan = makeRfftPlan n
      val outRe = RealArray.array (nBins, 0.0)
      val outIm = RealArray.array (nBins, 0.0)
      val outArr = Array.array (batches * nBins, {re = 0.0, im = 0.0})

      fun runBatch b =
        if b >= batches then ()
        else
          let
            val inBase = b * n
            val outBase = b * nBins
            val () = execRfft (plan, fn k => RealVector.sub (inVec, inBase + k), outRe, outIm)
            fun store k =
              if k >= nBins then ()
              else
                (Array.update (outArr, outBase + k, {re = RealArray.sub (outRe, k), im = RealArray.sub (outIm, k)});
                 store (k + 1))
          in
            store 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromVector TensorDtype.c128 (outShp, Array.vector outArr)
    end

  fun irfft (n : int) (x : TensorDtype.complex128 Tensor.t) : real Tensor.t =
    let
      val () =
        if n <= 0 then failAudio ("irfft: output length must be positive, got " ^ Int.toString n)
        else SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, n)
      val shp = Tensor.shape x
      val (batches, nBinsIn) = validateFftTensor ("irfft", shp)
      val expectedBins = n div 2 + 1
      val () =
        if nBinsIn <> expectedBins then
          failAudio ("irfft: expected last dimension " ^ Int.toString expectedBins ^ ", got " ^ Int.toString nBinsIn)
        else ()
      val outShp =
        case List.rev shp of
          _ :: revPrefix => List.rev (n :: revPrefix)
        | [] => [n]
      val inVec = Tensor.toVector x
      val plan = makeFftPlan n
      val scratch = makeFftScratch plan
      val re = RealArray.array (n, 0.0)
      val im = RealArray.array (n, 0.0)
      val outArr = RealArray.array (batches * n, 0.0)
      val halfLimit = (n - 1) div 2

      fun runBatch b =
        if b >= batches then ()
        else
          let
            val inBase = b * expectedBins
            val outBase = b * n
            val c0 = Vector.sub (inVec, inBase)
            val () = RealArray.update (re, 0, #re c0)
            val () = RealArray.update (im, 0, 0.0)
            val () =
              if n mod 2 = 0 then
                let
                  val nyq = Vector.sub (inVec, inBase + expectedBins - 1)
                in
                  RealArray.update (re, n div 2, #re nyq);
                  RealArray.update (im, n div 2, 0.0)
                end
              else ()
            fun fillSym k =
              if k > halfLimit then ()
              else
                let
                  val c = Vector.sub (inVec, inBase + k)
                in
                  RealArray.update (re, k, #re c);
                  RealArray.update (im, k, #im c);
                  RealArray.update (re, n - k, #re c);
                  RealArray.update (im, n - k, ~(#im c));
                  fillSym (k + 1)
                end
            val () = fillSym 1
            val () = execFftInPlace (plan, scratch, false, re, im)
            fun store k =
              if k >= n then ()
              else
                (RealArray.update (outArr, outBase + k, RealArray.sub (re, k));
                 store (k + 1))
          in
            store 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector outArr)
    end

  (* ---- Mel Filterbank ---- *)

  fun hzToMel (scale : mel_scale) (f : real) : real =
    case scale of
      Htk => 2595.0 * Math.log10 (1.0 + f / 700.0)
    | Slaney =>
        let
          val fSp = 200.0 / 3.0
          val minLogHz = 1000.0
          val minLogMel = minLogHz / fSp
          val logStep = Math.ln 6.4 / 27.0
        in
          if f >= minLogHz then minLogMel + Math.ln (f / minLogHz) / logStep
          else f / fSp
        end

  fun melToHz (scale : mel_scale) (m : real) : real =
    case scale of
      Htk => 700.0 * (Math.pow (10.0, m / 2595.0) - 1.0)
    | Slaney =>
        let
          val fSp = 200.0 / 3.0
          val minLogHz = 1000.0
          val minLogMel = minLogHz / fSp
          val logStep = Math.ln 6.4 / 27.0
        in
          if m >= minLogMel then minLogHz * Math.exp (logStep * (m - minLogMel))
          else fSp * m
        end

  fun buildMelFilterbankRaw {nFft : int, nMels : int, sampleRate : int,
                             fmin : real, fmax : real, scale : mel_scale} : RealVector.vector =
    let
      val () =
        if nFft <= 0 then failAudio "melFilterbank: nFft must be positive"
        else SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, nFft)
      val () =
        if nMels <= 0 orelse nMels > 1024 then
          failAudio ("melFilterbank: nMels must be in 1..1024, got " ^ Int.toString nMels)
        else ()
      val () =
        if sampleRate <= 0 then failAudio "melFilterbank: sampleRate must be positive"
        else SpeechError.checkCap ("sampleRate", #maxSampleRate SpeechError.defaults, sampleRate)
      val nyquist = Real.fromInt sampleRate * 0.5
      val () =
        if fmin < 0.0 orelse fmin >= fmax orelse fmax > nyquist + 1.0e~6 then
          failAudio "melFilterbank: invalid [fmin, fmax] bounds"
        else ()
      val nBins = nFft div 2 + 1
      val df = Real.fromInt sampleRate / Real.fromInt nFft
      val fftFreqs = RealVector.tabulate (nBins, fn k => Real.fromInt k * df)
      val minMel = hzToMel scale fmin
      val maxMel = hzToMel scale fmax
      val nPoints = nMels + 2
      val melFreqs =
        RealVector.tabulate (nPoints, fn i =>
          let
            val m = minMel + (maxMel - minMel) * Real.fromInt i / Real.fromInt (nPoints - 1)
          in
            melToHz scale m
          end)
      val out = RealArray.array (nMels * nBins, 0.0)
      fun fillFilter i =
        if i >= nMels then ()
        else
          let
            val fLo = RealVector.sub (melFreqs, i)
            val fMid = RealVector.sub (melFreqs, i + 1)
            val fHi = RealVector.sub (melFreqs, i + 2)
            val dLo = fMid - fLo
            val dHi = fHi - fMid
            val enorm =
              case scale of
                Slaney => if fHi > fLo then 2.0 / (fHi - fLo) else 0.0
              | Htk => 1.0
            val rowOff = i * nBins
            fun fillBin k =
              if k >= nBins then ()
              else
                let
                  val fk = RealVector.sub (fftFreqs, k)
                  val lower = if dLo > 0.0 then (fk - fLo) / dLo else 0.0
                  val upper = if dHi > 0.0 then (fHi - fk) / dHi else 0.0
                  val w = Real.max (0.0, Real.min (lower, upper)) * enorm
                in
                  RealArray.update (out, rowOff + k, w);
                  fillBin (k + 1)
                end
          in
            fillBin 0;
            fillFilter (i + 1)
          end
      val () = fillFilter 0
    in
      RealArray.vector out
    end

  fun melFilterbank cfg =
    let
      val v = buildMelFilterbankRaw cfg
      val nBins = #nFft cfg div 2 + 1
    in
      Tensor.fromRealVector ([#nMels cfg, nBins], v)
    end

  (* ---- Audio Extraction & Reflect Padding ---- *)

  fun checkAudioLimits (lim : SpeechError.limits, a : Audio.t) : unit =
    (SpeechError.checkCap ("sampleRate", #maxSampleRate lim, Audio.sampleRate a);
     SpeechError.checkCap ("audioFrames", #maxAudioFrames lim, Audio.frameCount a))

  fun extractMono (a : Audio.t) : RealVector.vector =
    let
      val mono =
        if Audio.channelCount a = 1 then a
        else AudioConvert.toMono a
      val n = Audio.frameCount mono
    in
      if n = 0 then RealVector.fromList []
      else if Audio.sampleFormat mono = Audio.F32 andalso Audio.isCompact mono then
        let
          val bytes = #bytes (Audio.rawBytes mono)
        in
          RealVector.tabulate (n, fn i => BinaryFloat.getF32LE (bytes, i * 4))
        end
      else if Audio.sampleFormat mono = Audio.F64 andalso Audio.isCompact mono then
        let
          val bytes = #bytes (Audio.rawBytes mono)
        in
          RealVector.tabulate (n, fn i => BinaryFloat.getF64LE (bytes, i * 8))
        end
      else
        RealVector.tabulate (n, fn i => Audio.getSampleF64 (mono, i, 0))
    end

  fun reflectIndex (n : int, idx : int) : int =
    if n <= 1 then 0
    else
      let
        val period = 2 * (n - 1)
        val m = idx mod period
        val r = if m < 0 then m + period else m
      in
        if r < n then r else period - r
      end

  fun reflectPad (samples : RealVector.vector, pad : int) : RealVector.vector =
    let
      val n = RealVector.length samples
    in
      if n = 0 orelse pad <= 0 then samples
      else
        RealVector.tabulate (n + 2 * pad, fn i =>
          let
            val src = i - pad
          in
            if src >= 0 andalso src < n then RealVector.sub (samples, src)
            else RealVector.sub (samples, reflectIndex (n, src))
          end)
    end

  (* ---- STFT / ISTFT / Griffin-Lim ---- *)

  fun stftRaw (lim : SpeechError.limits,
               {nFft, hopLength, winLength, window = wKind, center},
               samples : RealVector.vector)
      : int * int * RealArray.array * RealArray.array =
    let
      val () =
        if nFft <= 0 then failAudio "stft: nFft must be positive"
        else SpeechError.checkCap ("fftSize", #maxFftSize lim, nFft)
      val () =
        if hopLength <= 0 then failAudio "stft: hopLength must be positive"
        else ()
      val win = padWindow (wKind, winLength, nFft)
      val padded = if center then reflectPad (samples, nFft div 2) else samples
      val paddedLen = RealVector.length padded
      val nFreqs = nFft div 2 + 1
      val nFrames = if paddedLen < nFft then 0 else 1 + (paddedLen - nFft) div hopLength
      val () = SpeechError.checkCap ("audioFrames", #maxAudioFrames lim, nFreqs * nFrames)
      val outRe = RealArray.array (nFreqs * nFrames, 0.0)
      val outIm = RealArray.array (nFreqs * nFrames, 0.0)
      val fRe = RealArray.array (nFreqs, 0.0)
      val fIm = RealArray.array (nFreqs, 0.0)
      val plan = makeRfftPlan nFft

      fun frameLoop t =
        if t >= nFrames then ()
        else
          let
            val start = t * hopLength
            val () = execRfft (
              plan,
              fn k => RealVector.sub (padded, start + k) * RealVector.sub (win, k),
              fRe, fIm
            )
            fun store f =
              if f >= nFreqs then ()
              else
                let
                  val idx = f * nFrames + t
                in
                  RealArray.update (outRe, idx, RealArray.sub (fRe, f));
                  RealArray.update (outIm, idx, RealArray.sub (fIm, f));
                  store (f + 1)
                end
          in
            store 0;
            frameLoop (t + 1)
          end
      val () = frameLoop 0
    in
      (nFreqs, nFrames, outRe, outIm)
    end

  fun stftWithLimits (lim : SpeechError.limits)
      (cfg as {nFft : int, hopLength : int, winLength : int, window : window_kind, center : bool})
      (a : Audio.t) : TensorDtype.complex128 Tensor.t =
    let
      val () = SpeechError.validateLimits lim
      val () = checkAudioLimits (lim, a)
      val samples = extractMono a
      val (nFreqs, nFrames, outRe, outIm) = stftRaw (lim, cfg, samples)
      val vec =
        Vector.tabulate (nFreqs * nFrames, fn idx =>
          {re = RealArray.sub (outRe, idx), im = RealArray.sub (outIm, idx)})
    in
      Tensor.fromVector TensorDtype.c128 ([nFreqs, nFrames], vec)
    end

  fun stft cfg a = stftWithLimits SpeechError.defaults cfg a

  fun istftRaw ({hopLength, winLength, window = wKind, center},
                nFreqs : int, nFrames : int,
                inRe : RealArray.array, inIm : RealArray.array) : RealVector.vector =
    let
      val () =
        if nFreqs < 2 then failAudio "istft: frequency bin count must be >= 2"
        else ()
      val nFft = 2 * (nFreqs - 1)
      val () = SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, nFft)
      val () =
        if hopLength <= 0 then failAudio "istft: hopLength must be positive"
        else ()
      val win = padWindow (wKind, winLength, nFft)
    in
      if nFrames = 0 then RealVector.fromList []
      else
        let
          val fullLen = nFft + (nFrames - 1) * hopLength
          val () = SpeechError.checkCap ("audioFrames", #maxAudioFrames SpeechError.defaults, fullLen)
          val out = RealArray.array (fullLen, 0.0)
          val winSq = RealArray.array (fullLen, 0.0)
          val plan = makeFftPlan nFft
          val scratch = makeFftScratch plan
          val re = RealArray.array (nFft, 0.0)
          val im = RealArray.array (nFft, 0.0)
          val halfLimit = (nFft - 1) div 2

          fun frameLoop t =
            if t >= nFrames then ()
            else
              let
                val () = RealArray.update (re, 0, RealArray.sub (inRe, t))
                val () = RealArray.update (im, 0, 0.0)
                val nyqIdx = (nFreqs - 1) * nFrames + t
                val () = RealArray.update (re, nFft div 2, RealArray.sub (inRe, nyqIdx))
                val () = RealArray.update (im, nFft div 2, 0.0)
                fun fillSym f =
                  if f > halfLimit then ()
                  else
                    let
                      val idx = f * nFrames + t
                      val rr = RealArray.sub (inRe, idx)
                      val ii = RealArray.sub (inIm, idx)
                    in
                      RealArray.update (re, f, rr);
                      RealArray.update (im, f, ii);
                      RealArray.update (re, nFft - f, rr);
                      RealArray.update (im, nFft - f, ~ii);
                      fillSym (f + 1)
                    end
                val () = fillSym 1
                val () = execFftInPlace (plan, scratch, false, re, im)
                val base = t * hopLength
                fun overlapAdd k =
                  if k >= nFft then ()
                  else
                    let
                      val wk = RealVector.sub (win, k)
                      val pos = base + k
                    in
                      RealArray.update (out, pos, RealArray.sub (out, pos) + RealArray.sub (re, k) * wk);
                      RealArray.update (winSq, pos, RealArray.sub (winSq, pos) + wk * wk);
                      overlapAdd (k + 1)
                    end
              in
                overlapAdd 0;
                frameLoop (t + 1)
              end
          val () = frameLoop 0

          fun normalize i =
            if i >= fullLen then ()
            else
              let
                val ws = RealArray.sub (winSq, i)
              in
                if ws > 1.0e~11 then RealArray.update (out, i, RealArray.sub (out, i) / ws)
                else ();
                normalize (i + 1)
              end
          val () = normalize 0

          val trimPad = if center then nFft div 2 else 0
          val trimLen = Int.max (0, fullLen - 2 * trimPad)
        in
          RealVector.tabulate (trimLen, fn i => RealArray.sub (out, trimPad + i))
        end
    end

  fun samplesToAudio (sampleRate : int, samples : RealVector.vector) : Audio.t =
    let
      val () =
        if sampleRate <= 0 then failAudio "sampleRate must be positive"
        else SpeechError.checkCap ("sampleRate", #maxSampleRate SpeechError.defaults, sampleRate)
      val n = RealVector.length samples
      val bytes = Word8Array.array (n * 4, 0w0)
      fun fill i =
        if i >= n then ()
        else
          (BinaryFloat.setF32LE (bytes, i * 4, RealVector.sub (samples, i));
           fill (i + 1))
      val () = fill 0
    in
      Audio.fromBytes {
        frames = n,
        sampleRate = sampleRate,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved,
        bytes = Word8Array.vector bytes
      }
    end

  fun istft {hopLength : int, winLength : int, window : window_kind, sampleRate : int, center : bool}
      (spec : TensorDtype.complex128 Tensor.t) : Audio.t =
    let
      val () =
        if sampleRate <= 0 then failAudio "istft: sampleRate must be positive"
        else SpeechError.checkCap ("sampleRate", #maxSampleRate SpeechError.defaults, sampleRate)
      val (nFreqs, nFrames) =
        case Tensor.shape spec of
          [nf, nt] => (nf, nt)
        | _ => failAudio "istft: expected 2-D spectrogram [nFreqs, nFrames]"
      val v = Tensor.toVector spec
      val len = nFreqs * nFrames
      val inRe = RealArray.array (len, 0.0)
      val inIm = RealArray.array (len, 0.0)
      fun load i =
        if i >= len then ()
        else
          let
            val {re, im} = Vector.sub (v, i)
          in
            RealArray.update (inRe, i, re);
            RealArray.update (inIm, i, im);
            load (i + 1)
          end
      val () = load 0
      val samples = istftRaw ({hopLength = hopLength, winLength = winLength, window = window, center = center},
                              nFreqs, nFrames, inRe, inIm)
    in
      samplesToAudio (sampleRate, samples)
    end

  fun splitMixNext (state : Word64.word) : Word64.word * real =
    let
      val s = state + 0wx9E3779B97F4A7C15
      val z0 = Word64.xorb (s, Word64.>> (s, 0w30)) * 0wxBF58476D1CE4E5B9
      val z1 = Word64.xorb (z0, Word64.>> (z0, 0w27)) * 0wx94D049BB133111EB
      val z = Word64.xorb (z1, Word64.>> (z1, 0w31))
      val mant = Word64.toLargeInt (Word64.>> (z, 0w11))
      val unit = Real.fromLargeInt mant / 9007199254740992.0
    in
      (s, unit)
    end

  fun griffinLim {nIter : int, hopLength : int, winLength : int, window : window_kind,
                  sampleRate : int, seed : Word64.word}
      (mag : real Tensor.t) : Audio.t =
    let
      val () =
        if nIter <= 0 then failAudio "griffinLim: nIter must be positive"
        else SpeechError.checkCap ("decodeTokens", #maxDecodeTokens SpeechError.defaults, nIter)
      val () =
        if sampleRate <= 0 then failAudio "griffinLim: sampleRate must be positive"
        else SpeechError.checkCap ("sampleRate", #maxSampleRate SpeechError.defaults, sampleRate)
      val (nFreqs, nFrames) =
        case Tensor.shape mag of
          [nf, nt] => (nf, nt)
        | _ => failAudio "griffinLim: expected 2-D magnitude spectrogram [nFreqs, nFrames]"
      val () = if nFreqs < 2 then failAudio "griffinLim: nFreqs must be >= 2" else ()
      val nFft = 2 * (nFreqs - 1)
      val () = SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, nFft)
      val () =
        if hopLength <= 0 then failAudio "griffinLim: hopLength must be positive"
        else ()
      val () = SpeechError.checkCap ("audioFrames", #maxAudioFrames SpeechError.defaults, nFreqs * nFrames)
      val magVec = Tensor.toRealVector mag
      val len = nFreqs * nFrames
    in
      if nFrames = 0 then samplesToAudio (sampleRate, RealVector.fromList [])
      else
        let
          val xRe = RealArray.array (len, 0.0)
          val xIm = RealArray.array (len, 0.0)
          val prevRe = RealArray.array (len, 0.0)
          val prevIm = RealArray.array (len, 0.0)
          val momentum = 0.99

          fun initPhase (i, st) =
            if i >= len then ()
            else
              let
                val (st', u) = splitMixNext st
                val angle = twoPi * u
                val m = Real.max (0.0, RealVector.sub (magVec, i))
              in
                RealArray.update (xRe, i, m * Math.cos angle);
                RealArray.update (xIm, i, m * Math.sin angle);
                initPhase (i + 1, st')
              end
          val () = initPhase (0, seed)

          val istftCfg = {hopLength = hopLength, winLength = winLength, window = window, center = true}
          val stftCfg = {nFft = nFft, hopLength = hopLength, winLength = winLength, window = window, center = true}

          fun iterLoop it =
            if it >= nIter then ()
            else
              let
                val y = istftRaw (istftCfg, nFreqs, nFrames, xRe, xIm)
                val (rf, rt, rRe, rIm) = stftRaw (SpeechError.defaults, stftCfg, y)
                val useLen = Int.min (len, rf * rt)
                fun updateIdx i =
                  if i >= useLen then ()
                  else
                    let
                      val rr = RealArray.sub (rRe, i)
                      val ri = RealArray.sub (rIm, i)
                      val tr =
                        if it = 0 then rr
                        else rr + momentum * (rr - RealArray.sub (prevRe, i))
                      val ti =
                        if it = 0 then ri
                        else ri + momentum * (ri - RealArray.sub (prevIm, i))
                      val norm = Math.sqrt (tr * tr + ti * ti)
                      val m = Real.max (0.0, RealVector.sub (magVec, i))
                    in
                      RealArray.update (prevRe, i, rr);
                      RealArray.update (prevIm, i, ri);
                      if norm > 1.0e~12 then
                        (RealArray.update (xRe, i, m * (tr / norm));
                         RealArray.update (xIm, i, m * (ti / norm)))
                      else
                        (RealArray.update (xRe, i, m);
                         RealArray.update (xIm, i, 0.0));
                      updateIdx (i + 1)
                    end
              in
                updateIdx 0;
                iterLoop (it + 1)
              end
          val () = iterLoop 0
          val finalSamples = istftRaw (istftCfg, nFreqs, nFrames, xRe, xIm)
        in
          samplesToAudio (sampleRate, finalSamples)
        end
    end

  (* ---- Whisper-Exact Log-Mel Spectrogram ---- *)

  fun whisperLogMelWithLimits (lim : SpeechError.limits) {nMels : int} (a : Audio.t) : Real32.real Tensor.t =
    let
      val () = SpeechError.validateLimits lim
      val () = checkAudioLimits (lim, a)
      val () =
        if nMels <= 0 orelse nMels > 1024 then
          failAudio ("whisperLogMel: nMels must be in 1..1024, got " ^ Int.toString nMels)
        else ()
      val nFft = 400
      val hopLength = 160
      val targetSamples = 480000
      val nFrames = 3000
      val pad = nFft div 2
      val () = SpeechError.checkCap ("fftSize", #maxFftSize lim, nFft)
      val () = SpeechError.checkCap ("audioFrames", #maxAudioFrames lim, targetSamples)

      val mono =
        if Audio.channelCount a = 1 then a
        else AudioConvert.toMono a
      val resampled =
        if Audio.sampleRate mono = 16000 then mono
        else AudioResample.resample {targetRate = 16000, quality = AudioResample.highQuality} mono
      val rawSamples = extractMono resampled
      val nCopy = Int.min (targetSamples, RealVector.length rawSamples)

      (* Zero-pad/trim to 480,000 samples first, then reflect-pad by 200 on each side. *)
      val padded = RealArray.array (targetSamples + 2 * pad, 0.0)
      fun copyIn i =
        if i >= nCopy then ()
        else (RealArray.update (padded, pad + i, RealVector.sub (rawSamples, i)); copyIn (i + 1))
      val () = copyIn 0
      fun padLeft k =
        if k >= pad then ()
        else
          (RealArray.update (padded, pad - 1 - k, RealArray.sub (padded, pad + 1 + k));
           padLeft (k + 1))
      fun padRight k =
        if k >= pad then ()
        else
          (RealArray.update (padded, pad + targetSamples + k, RealArray.sub (padded, pad + targetSamples - 2 - k));
           padRight (k + 1))
      val () = padLeft 0
      val () = padRight 0

      val win = padWindow (Hann, nFft, nFft)
      val nBins = nFft div 2 + 1
      val fb = buildMelFilterbankRaw {
        nFft = nFft, nMels = nMels, sampleRate = 16000,
        fmin = 0.0, fmax = 8000.0, scale = Slaney
      }

      (* Precompute sparse active bin ranges [lo, hi] per Mel row for fast dot product. *)
      val loBins = Array.array (nMels, nBins)
      val hiBins = Array.array (nMels, ~1)
      fun scanRange m =
        if m >= nMels then ()
        else
          let
            val rowOff = m * nBins
            fun findRange (k, lo, hi) =
              if k >= nBins then (lo, hi)
              else if RealVector.sub (fb, rowOff + k) > 0.0 then
                findRange (k + 1, Int.min (lo, k), Int.max (hi, k))
              else findRange (k + 1, lo, hi)
            val (lo, hi) = findRange (0, nBins, ~1)
          in
            Array.update (loBins, m, lo);
            Array.update (hiBins, m, hi);
            scanRange (m + 1)
          end
      val () = scanRange 0

      val plan = makeRfftPlan nFft
      val fRe = RealArray.array (nBins, 0.0)
      val fIm = RealArray.array (nBins, 0.0)
      val powSpec = RealArray.array (nBins, 0.0)
      val logMel = RealArray.array (nMels * nFrames, 0.0)
      val maxVal = ref ~1.0e30

      fun frameLoop t =
        if t >= nFrames then ()
        else
          let
            val start = t * hopLength
            val () = execRfft (
              plan,
              fn k => RealArray.sub (padded, start + k) * RealVector.sub (win, k),
              fRe, fIm
            )
            fun fillPow k =
              if k >= nBins then ()
              else
                let
                  val rr = RealArray.sub (fRe, k)
                  val ii = RealArray.sub (fIm, k)
                in
                  RealArray.update (powSpec, k, rr * rr + ii * ii);
                  fillPow (k + 1)
                end
            val () = fillPow 0

            fun melLoop m =
              if m >= nMels then ()
              else
                let
                  val lo = Array.sub (loBins, m)
                  val hi = Array.sub (hiBins, m)
                  val rowOff = m * nBins
                  fun dot (k, acc) =
                    if k > hi then acc
                    else dot (k + 1, acc + RealVector.sub (fb, rowOff + k) * RealArray.sub (powSpec, k))
                  val energy = if lo <= hi then dot (lo, 0.0) else 0.0
                  val clamped = if energy < 1.0e~10 then 1.0e~10 else energy
                  val lv = Math.log10 clamped
                in
                  if lv > !maxVal then maxVal := lv else ();
                  RealArray.update (logMel, m * nFrames + t, lv);
                  melLoop (m + 1)
                end
          in
            melLoop 0;
            frameLoop (t + 1)
          end
      val () = frameLoop 0

      val floorVal = !maxVal - 8.0
      val total = nMels * nFrames
      val bytes = Word8Array.array (total * 4, 0w0)
      fun packOut idx =
        if idx >= total then ()
        else
          let
            val v0 = RealArray.sub (logMel, idx)
            val v1 = if v0 < floorVal then floorVal else v0
            val v2 = (v1 + 4.0) * 0.25
          in
            BinaryFloat.setF32LE (bytes, idx * 4, v2);
            packOut (idx + 1)
          end
      val () = packOut 0
    in
      Tensor.fromBytes TensorDtype.f32 {
        shape = [nMels, nFrames],
        order = Tensor.COrder,
        bytes = Word8Array.vector bytes
      }
    end

  fun whisperLogMel cfg a = whisperLogMelWithLimits SpeechError.defaults cfg a

  (* ---- MFCC + Lifter + CMVN + Deltas ---- *)

  fun computeDelta (rows : int, cols : int, src : RealArray.array, dst : RealArray.array) : unit =
    let
      val halfW = 2
      val denom = 10.0 (* 2 * (1^2 + 2^2) *)
      fun clampCol c = if c < 0 then 0 else if c >= cols then cols - 1 else c
      fun rowLoop r =
        if r >= rows then ()
        else
          let
            val rowOff = r * cols
            fun colLoop t =
              if t >= cols then ()
              else
                let
                  val d1 = RealArray.sub (src, rowOff + clampCol (t + 1)) - RealArray.sub (src, rowOff + clampCol (t - 1))
                  val d2 = RealArray.sub (src, rowOff + clampCol (t + 2)) - RealArray.sub (src, rowOff + clampCol (t - 2))
                in
                  RealArray.update (dst, rowOff + t, (d1 + 2.0 * d2) / denom);
                  colLoop (t + 1)
                end
          in
            colLoop 0;
            rowLoop (r + 1)
          end
    in
      rowLoop 0
    end

  fun mfcc {nMels : int, nMfcc : int, nFft : int, hopLength : int, scale : mel_scale,
            lifter : real, deltas : bool, cmvn : bool} (a : Audio.t) : real Tensor.t =
    let
      val () = checkAudioLimits (SpeechError.defaults, a)
      val () =
        if nMfcc <= 0 orelse nMfcc > nMels then
          failAudio ("mfcc: nMfcc must satisfy 1 <= nMfcc <= nMels")
        else ()
      val samples = extractMono a
      val sr = Audio.sampleRate a
      val (nFreqs, nFrames, sRe, sIm) =
        stftRaw (SpeechError.defaults,
                 {nFft = nFft, hopLength = hopLength, winLength = nFft, window = Hann, center = true},
                 samples)
      val nRowsOut = if deltas then 3 * nMfcc else nMfcc
    in
      if nFrames = 0 then Tensor.zeros TensorDtype.f64 [nRowsOut, 0]
      else
        let
          val fb = buildMelFilterbankRaw {
            nFft = nFft, nMels = nMels, sampleRate = sr,
            fmin = 0.0, fmax = Real.fromInt sr * 0.5, scale = scale
          }
          (* Precompute orthonormal DCT-II matrix [nMfcc x nMels] *)
          val mReal = Real.fromInt nMels
          val s0 = Math.sqrt (1.0 / mReal)
          val sk = Math.sqrt (2.0 / mReal)
          val dct =
            RealVector.tabulate (nMfcc * nMels, fn idx =>
              let
                val k = idx div nMels
                val m = idx mod nMels
                val scaleK = if k = 0 then s0 else sk
              in
                scaleK * Math.cos (Math.pi * Real.fromInt k * (Real.fromInt m + 0.5) / mReal)
              end)
          val liftVec =
            RealVector.tabulate (nMfcc, fn k =>
              if lifter > 0.0 then 1.0 + 0.5 * lifter * Math.sin (Math.pi * Real.fromInt k / lifter)
              else 1.0)
          val logMelBuf = RealArray.array (nMels, 0.0)
          val cep = RealArray.array (nMfcc * nFrames, 0.0)

          fun frameLoop t =
            if t >= nFrames then ()
            else
              let
                fun melStep m =
                  if m >= nMels then ()
                  else
                    let
                      val rowOff = m * nFreqs
                      fun dot (f, acc) =
                        if f >= nFreqs then acc
                        else
                          let
                            val idx = f * nFrames + t
                            val rr = RealArray.sub (sRe, idx)
                            val ii = RealArray.sub (sIm, idx)
                          in
                            dot (f + 1, acc + RealVector.sub (fb, rowOff + f) * (rr * rr + ii * ii))
                          end
                      val e = dot (0, 0.0)
                      val le = Math.ln (if e < 1.0e~10 then 1.0e~10 else e)
                    in
                      RealArray.update (logMelBuf, m, le);
                      melStep (m + 1)
                    end
                val () = melStep 0

                fun dctStep k =
                  if k >= nMfcc then ()
                  else
                    let
                      val dOff = k * nMels
                      fun dot (m, acc) =
                        if m >= nMels then acc
                        else dot (m + 1, acc + RealVector.sub (dct, dOff + m) * RealArray.sub (logMelBuf, m))
                      val c = dot (0, 0.0) * RealVector.sub (liftVec, k)
                    in
                      RealArray.update (cep, k * nFrames + t, c);
                      dctStep (k + 1)
                    end
              in
                dctStep 0;
                frameLoop (t + 1)
              end
          val () = frameLoop 0

          val () =
            if cmvn then
              let
                val nfR = Real.fromInt nFrames
                fun normRow k =
                  if k >= nMfcc then ()
                  else
                    let
                      val rowOff = k * nFrames
                      fun sumLoop (t, acc) =
                        if t >= nFrames then acc
                        else sumLoop (t + 1, acc + RealArray.sub (cep, rowOff + t))
                      val mean = sumLoop (0, 0.0) / nfR
                      fun varLoop (t, acc) =
                        if t >= nFrames then acc
                        else
                          let val d = RealArray.sub (cep, rowOff + t) - mean
                          in varLoop (t + 1, acc + d * d) end
                      val std = Math.sqrt (varLoop (0, 0.0) / nfR)
                      val invStd = if std > 1.0e~12 then 1.0 / std else 1.0
                      fun applyNorm t =
                        if t >= nFrames then ()
                        else
                          (RealArray.update (cep, rowOff + t, (RealArray.sub (cep, rowOff + t) - mean) * invStd);
                           applyNorm (t + 1))
                    in
                      applyNorm 0;
                      normRow (k + 1)
                    end
              in
                normRow 0
              end
            else ()
        in
          if not deltas then
            Tensor.fromRealVector ([nMfcc, nFrames], RealArray.vector cep)
          else
            let
              val d1 = RealArray.array (nMfcc * nFrames, 0.0)
              val d2 = RealArray.array (nMfcc * nFrames, 0.0)
              val () = computeDelta (nMfcc, nFrames, cep, d1)
              val () = computeDelta (nMfcc, nFrames, d1, d2)
              val block = nMfcc * nFrames
              val full =
                RealVector.tabulate (3 * block, fn idx =>
                  if idx < block then RealArray.sub (cep, idx)
                  else if idx < 2 * block then RealArray.sub (d1, idx - block)
                  else RealArray.sub (d2, idx - 2 * block))
            in
              Tensor.fromRealVector ([3 * nMfcc, nFrames], full)
            end
        end
    end

  (* ---- YIN F0 Pitch Tracking ---- *)

  fun pitchYin {frameLength : int, hopLength : int, fmin : real, fmax : real, threshold : real}
      (a : Audio.t) : {f0Hz : real vector, voiced : bool vector} =
    let
      val () = checkAudioLimits (SpeechError.defaults, a)
      val sr = Audio.sampleRate a
      val srR = Real.fromInt sr
      val () =
        if frameLength < 4 orelse hopLength <= 0 then
          failAudio "pitchYin: frameLength must be >= 4 and hopLength > 0"
        else SpeechError.checkCap ("fftSize", #maxFftSize SpeechError.defaults, frameLength)
      val () =
        if fmin <= 0.0 orelse fmin >= fmax orelse fmax > srR * 0.5 then
          failAudio "pitchYin: invalid frequency bounds"
        else if threshold <= 0.0 orelse threshold >= 1.0 then
          failAudio "pitchYin: threshold must lie in (0, 1)"
        else ()
      val samples = extractMono a
      val nSamples = RealVector.length samples
      val halfW = frameLength div 2
      val tauMin = Int.max (1, Real.floor (srR / fmax))
      val tauMax = Int.min (halfW - 1, Real.ceil (srR / fmin))
      val () =
        if tauMin >= tauMax then
          failAudio "pitchYin: frameLength too short for requested fmin/fmax range"
        else ()
    in
      if nSamples < frameLength then
        {f0Hz = Vector.fromList [], voiced = Vector.fromList []}
      else
        let
          val nFrames = 1 + (nSamples - frameLength) div hopLength
          val diff = RealArray.array (tauMax + 1, 0.0)
          val cmndf = RealArray.array (tauMax + 1, 1.0)
          val f0Arr = Array.array (nFrames, 0.0)
          val voicedArr = Array.array (nFrames, false)

          fun frameLoop t =
            if t >= nFrames then ()
            else
              let
                val start = t * hopLength
                fun energyLoop (j, acc) =
                  if j >= halfW then acc
                  else
                    let val s = RealVector.sub (samples, start + j)
                    in energyLoop (j + 1, acc + s * s) end
                val energy = energyLoop (0, 0.0)
              in
                if energy < 1.0e~12 then
                  (Array.update (f0Arr, t, 0.0);
                   Array.update (voicedArr, t, false))
                else
                  let
                    val () = RealArray.update (cmndf, 0, 1.0)
                    fun computeCmndf (tau, runSum) =
                      if tau > tauMax then ()
                      else
                        let
                          fun sumDiff (j, acc) =
                            if j >= halfW then acc
                            else
                              let
                                val d = RealVector.sub (samples, start + j) - RealVector.sub (samples, start + j + tau)
                              in
                                sumDiff (j + 1, acc + d * d)
                              end
                          val dv = sumDiff (0, 0.0)
                          val rs = runSum + dv
                          val cv = if rs > 1.0e~18 then dv * Real.fromInt tau / rs else 1.0
                        in
                          RealArray.update (diff, tau, dv);
                          RealArray.update (cmndf, tau, cv);
                          computeCmndf (tau + 1, rs)
                        end
                    val () = computeCmndf (1, 0.0)

                    fun findDip tau =
                      if tau > tauMax then ~1
                      else if RealArray.sub (cmndf, tau) < threshold then
                        let
                          fun walkLocal u =
                            if u + 1 <= tauMax andalso RealArray.sub (cmndf, u + 1) < RealArray.sub (cmndf, u) then
                              walkLocal (u + 1)
                            else u
                        in
                          walkLocal tau
                        end
                      else findDip (tau + 1)

                    val tauHit = findDip tauMin
                  in
                    if tauHit < 0 then
                      (Array.update (f0Arr, t, 0.0);
                       Array.update (voicedArr, t, false))
                    else
                      let
                        val tauBetter =
                          if tauHit > 1 andalso tauHit < tauMax then
                            let
                              val s0 = RealArray.sub (cmndf, tauHit - 1)
                              val s1 = RealArray.sub (cmndf, tauHit)
                              val s2 = RealArray.sub (cmndf, tauHit + 1)
                              val denom = 2.0 * (2.0 * s1 - s2 - s0)
                            in
                              if Real.abs denom > 1.0e~12 then
                                let
                                  val delta = (s2 - s0) / denom
                                  val clamped = Real.max (~0.5, Real.min (0.5, delta))
                                in
                                  Real.fromInt tauHit + clamped
                                end
                              else Real.fromInt tauHit
                            end
                          else Real.fromInt tauHit
                      in
                        Array.update (f0Arr, t, srR / tauBetter);
                        Array.update (voicedArr, t, true)
                      end
                  end;
                frameLoop (t + 1)
              end
          val () = frameLoop 0
        in
          {f0Hz = Array.vector f0Arr, voiced = Array.vector voicedArr}
        end
    end

  (* ---- Levinson-Durbin LPC & Formants ---- *)

  fun lpc {order : int} (frame : real vector) : {coeffs : real vector, gain : real} =
    let
      val n = Vector.length frame
      val () =
        if order < 1 then failAudio "lpc: order must be >= 1"
        else if n <= order then failAudio "lpc: frame length must exceed order"
        else ()
      val r =
        RealVector.tabulate (order + 1, fn k =>
          let
            val lim = n - k
            fun sum (i, acc) =
              if i >= lim then acc
              else sum (i + 1, acc + Vector.sub (frame, i) * Vector.sub (frame, i + k))
          in
            sum (0, 0.0)
          end)
      val r0 = RealVector.sub (r, 0)
    in
      if r0 <= 1.0e~18 then
        {coeffs = Vector.tabulate (order, fn _ => 0.0), gain = 0.0}
      else
        let
          val a = RealArray.array (order + 1, 0.0)
          val aNext = RealArray.array (order + 1, 0.0)
          val () = RealArray.update (a, 0, 1.0)

          fun step (i, err) =
            if i > order then err
            else if err <= 1.0e~18 then err
            else
              let
                fun dot (j, acc) =
                  if j >= i then acc
                  else dot (j + 1, acc + RealArray.sub (a, j) * RealVector.sub (r, i - j))
                val lambda = ~(RealVector.sub (r, i) + dot (1, 0.0)) / err
                fun update j =
                  if j >= i then ()
                  else
                    (RealArray.update (aNext, j, RealArray.sub (a, j) + lambda * RealArray.sub (a, i - j));
                     update (j + 1))
                val () = update 1
                val () = RealArray.update (aNext, i, lambda)
                fun commit j =
                  if j > i then ()
                  else (RealArray.update (a, j, RealArray.sub (aNext, j)); commit (j + 1))
                val () = commit 1
                val errNext = err * (1.0 - lambda * lambda)
              in
                step (i + 1, errNext)
              end

          val finalErr = step (1, r0)
          val gain = Math.sqrt (Real.max (0.0, finalErr))
        in
          {
            coeffs = Vector.tabulate (order, fn i => RealArray.sub (a, i + 1)),
            gain = gain
          }
        end
    end

  fun polyRootsAberth (coeffs : real vector) : Complex.t list =
    let
      val p = Vector.length coeffs
      val z = Array.tabulate (p, fn k =>
        let
          val r = 0.85 + 0.1 * (Real.fromInt k / Real.fromInt (Int.max (1, p)))
          val theta = twoPi * Real.fromInt k / Real.fromInt p + 0.123456789
        in
          Complex.polar (r, theta)
        end)

      fun evalPolyDeriv (zj : Complex.t) : Complex.t * Complex.t =
        let
          fun loop (k, pv, dpv) =
            if k >= p then (pv, dpv)
            else
              let
                val ak = Complex.fromReal (Vector.sub (coeffs, k))
                val dpv' = Complex.add (Complex.mul (dpv, zj), pv)
                val pv' = Complex.add (Complex.mul (pv, zj), ak)
              in
                loop (k + 1, pv', dpv')
              end
        in
          loop (0, Complex.one, Complex.zero)
        end

      fun iterate it =
        if it >= 120 then ()
        else
          let
            val maxStep = ref 0.0
            fun updateRoot j =
              if j >= p then ()
              else
                let
                  val zj = Array.sub (z, j)
                  val (pv, dpv) = evalPolyDeriv zj
                in
                  if Complex.abs pv > 1.0e~13 andalso Complex.abs dpv > 1.0e~18 then
                    let
                      val w = Complex.divide (pv, dpv)
                      fun sumInv (m, acc) =
                        if m >= p then acc
                        else if m = j then sumInv (m + 1, acc)
                        else
                          let
                            val dz = Complex.sub (zj, Array.sub (z, m))
                          in
                            if Complex.abs dz > 1.0e~18 then
                              sumInv (m + 1, Complex.add (acc, Complex.divide (Complex.one, dz)))
                            else sumInv (m + 1, acc)
                          end
                      val s = sumInv (0, Complex.zero)
                      val denom = Complex.sub (Complex.one, Complex.mul (w, s))
                      val step =
                        if Complex.abs denom > 1.0e~18 then Complex.divide (w, denom)
                        else w
                      val sm = Complex.abs step
                    in
                      if sm > !maxStep then maxStep := sm else ();
                      Array.update (z, j, Complex.sub (zj, step))
                    end
                  else ();
                  updateRoot (j + 1)
                end
          in
            updateRoot 0;
            if !maxStep < 1.0e~11 then () else iterate (it + 1)
          end
      val () = iterate 0
    in
      Array.foldr op :: [] z
    end

  fun sortFormants (xs : {freqHz : real, bandwidthHz : real} list) =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if #freqHz x <= #freqHz y then x :: y :: ys
            else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun trimTrailingZeros (coeffs : real vector) : real vector =
    let
      fun findLast i =
        if i < 0 then 0
        else if Real.abs (Vector.sub (coeffs, i)) > 1.0e~18 then i + 1
        else findLast (i - 1)
      val len = findLast (Vector.length coeffs - 1)
    in
      Vector.tabulate (len, fn i => Vector.sub (coeffs, i))
    end

  fun formants {sampleRate : int, order : int} (frame : real vector) : {freqHz : real, bandwidthHz : real} list =
    let
      val () =
        if sampleRate <= 0 then failAudio "formants: sampleRate must be positive"
        else SpeechError.checkCap ("sampleRate", #maxSampleRate SpeechError.defaults, sampleRate)
      val () =
        if order < 2 then failAudio "formants: order must be >= 2"
        else ()
      val {coeffs, gain} = lpc {order = order} frame
      val trimmed = trimTrailingZeros coeffs
    in
      if gain <= 1.0e~18 orelse Vector.length trimmed < 2 then
        []
      else
        let
          val roots = polyRootsAberth trimmed
          val srR = Real.fromInt sampleRate
          val nyq = srR * 0.5
          fun keep (z : Complex.t, acc) =
            if #im z <= 1.0e~6 then acc
            else
              let
                val r = Complex.abs z
                val ang = Complex.arg z
                val freq = ang * srR / twoPi
                val bw = if r > 1.0e~12 then ~(Math.ln r) * srR / Math.pi else ~1.0
              in
                if freq > 50.0 andalso freq < nyq - 50.0 andalso bw > 0.0 then
                  {freqHz = freq, bandwidthHz = bw} :: acc
                else acc
              end
        in
          sortFormants (List.foldl keep [] roots)
        end
    end
end
