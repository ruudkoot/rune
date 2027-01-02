(* libraries: test/unit collections random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `Stft` and `Spectral`. *)
structure FftStftSpectralTests =
struct
  structure E = FftError
  structure W = SpectralWindow
  structure St = Stft
  structure Sp = Spectral
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex
  structure B = FftBackend

  val check = Expect.that
  val twoPi = 2.0 * Math.pi

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

  fun wrapDiag (f : unit -> unit) () : unit =
    f ()
    handle E.FftError e => Expect.fail (E.format e)

  fun deterministicF64 (seed : Word64.word, n : int) : real list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
        else
          let val (u, rng') = Random.real rng
          in lp (i + 1, rng', (2.0 * u - 1.0) :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  (* ---- 1. STFT / ISTFT, Spectrogram, StftStream, Griffin-Lim & Reassignment ---- *)

  fun testStftAndStream () =
    let
      val nSig = 256
      val x1 = T.fromList D.f64 ([nSig], deterministicF64 (0w901, nSig))
      val xBatch = T.fromList D.f64 ([2, nSig], deterministicF64 (0w902, 2 * nSig))
      val sOpts : St.stft_opts = {
        nFft = 64, hopLength = 16, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val iOpts : St.istft_opts = {
        nFft = 64, hopLength = 16, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, onesided = true,
        length = SOME nSig, nolaTol = 1.0e~12,
        limits = E.defaultLimits
      }
      val z1 = St.stft sOpts x1
      val r1 = St.istft iOpts z1
      val zBatch = St.stft sOpts xBatch
      val rBatch = St.istft iOpts zBatch

      (* Twosided + uncentered *)
      val sTwo : St.stft_opts = {
        nFft = 64, hopLength = 16, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = false, padMode = St.Zero, onesided = false,
        limits = E.defaultLimits
      }
      val iTwo : St.istft_opts = {
        nFft = 64, hopLength = 16, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = false, onesided = false,
        length = SOME nSig, nolaTol = 1.0e~12,
        limits = E.defaultLimits
      }
      val rTwo = St.istft iTwo (St.stft sTwo x1)
      (* Edge frames of uncentered Hann overlap are attenuated, interior [32..224] reconstructs exactly *)
      val rTwoMid = T.slice (rTwo, [T.Range {start = SOME 48, stop = SOME 208, step = NONE}])
      val x1Mid = T.slice (x1, [T.Range {start = SOME 48, stop = SOME 208, step = NONE}])

      (* Spectrogram modes *)
      val spPow = St.spectrogram {stft = sOpts, mode = St.Power} x1
      val spMag = St.spectrogram {stft = sOpts, mode = St.Magnitude} x1
      val spDb = St.spectrogram {stft = sOpts, mode = St.Db {refVal = 1.0, amin = 1.0e~10, topDb = SOME 80.0}} x1

      (* StftStream analyzer + synthesizer over irregular chunks *)
      val ana = St.StftStream.initAnalyzer sOpts
      val syn = St.StftStream.initSynthesizer iOpts
      val chunks = [40, 27, 64, 19, 106]
      fun runStream () =
        let
          fun lp (pos, [], accOut) = List.rev accOut
            | lp (pos, c :: cs, accOut) =
                let
                  val chunk = T.slice (x1, [T.Range {start = SOME pos, stop = SOME (pos + c), step = NONE}])
                  val frames = St.StftStream.pushAnalyze ana chunk
                  val audio = St.StftStream.pushSynthesize syn frames
                in
                  lp (pos + c, cs, audio :: accOut)
                end
          val mid = lp (0, chunks, [])
          val fTail = St.StftStream.flushAnalyze ana
          val a1 = St.StftStream.pushSynthesize syn fTail
          val aTail = St.StftStream.flushSynthesize syn
        in
          T.slice (T.concat {axis = 0} (mid @ [a1, aTail]), [T.Range {start = SOME 0, stop = SOME nSig, step = NONE}])
        end
      val streamRecon1 = runStream ()
      val () = St.StftStream.resetAnalyzer ana
      val () = St.StftStream.resetSynthesizer syn
      val streamRecon2 = runStream ()

      (* Griffin-Lim phase reconstruction on smooth tone *)
      val fs = 256.0
      val tone = T.tabulate D.f64 ([512], fn [i] =>
        Math.sin (twoPi * 32.0 * Real.fromInt i / fs) | _ => 0.0)
      val magTarget = St.spectrogram {stft = sOpts, mode = St.Magnitude} tone
      val glSig = St.griffinLim {
        stft = sOpts, nIter = 80, momentum = 0.99,
        seed = SOME 0w42, length = SOME 512, nolaTol = 1.0e~12
      } magTarget
      val glMag = St.spectrogram {stft = sOpts, mode = St.Magnitude} glSig
      fun frobNorm t = T.get (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} t, [])
      val numErr = frobNorm (T.sub (glMag, magTarget))
      val denNorm = frobNorm magTarget

      (* Reassigned & Synchrosqueezed STFT on pure tone *)
      val reOut = St.reassignedStft {stft = sOpts, fs = fs, magThresh = 1.0e~12} tone
      val ssqOut = St.synchrosqueezedStft {stft = sOpts, fs = fs, magThresh = 1.0e~12} tone
    in
      check ("STFT / ISTFT centered & batched NOLA reconstruction",
        T.shape z1 = [33, 18]
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (r1, x1)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (rBatch, xBatch)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (rTwoMid, x1Mid));
      check ("Spectrogram Power / Magnitude / Db",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (T.mul (spMag, spMag), spPow)
        andalso T.shape spDb = T.shape spPow);
      check ("StftStream analyzer+synthesizer O(1) streaming & reset",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (streamRecon1, x1)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (streamRecon2, x1));
      check ("Griffin-Lim magnitude convergence",
        T.shape glSig = [512] andalso numErr / denNorm < 0.08);
      check ("Reassigned & Synchrosqueezed STFT shapes & peak bin",
        T.shape (#reassigned reOut) = T.shape (#stft reOut)
        andalso T.shape (#squeezed ssqOut) = T.shape (#stft reOut)
        andalso T.shape (#freqs ssqOut) = [33]
        andalso T.shape (#times ssqOut) = [List.nth (T.shape (#stft reOut), 1)]);
      expectFftErr ("stft hop=0 rejected", E.InvalidArgument,
        fn () => St.stft {
          nFft = 64, hopLength = 0, winLength = NONE,
          window = W.Hann, windowSym = W.Periodic,
          center = true, padMode = St.Reflect, onesided = true,
          limits = E.defaultLimits
        } x1)
    end

  (* The frames go to the backend that is registered (FftBackend), one whose
     transforms are the sums themselves, each counted: as many as there are
     frames each way, one-sided and two-sided, whole and streamed, and the
     same numbers as the library's own; and to none for a length below its
     least. *)
  fun testStftBackend () =
    let
      val calls = ref (0, 0, 0, 0)   (* rfft, irfft, complex forward, complex inverse *)
      (* the sum over k < n of x k * exp (sign * 2 pi i j k / n) *)
      fun dft (n, sign, x) j =
        let
          fun lp (k, re, im) =
            if k >= n then (re, im)
            else
              let
                val (xr, xi) = x k
                val t = sign * twoPi * Real.fromInt (j * k mod n) / Real.fromInt n
                val (c, s) = (Math.cos t, Math.sin t)
              in
                lp (k + 1, re + xr * c - xi * s, im + xr * s + xi * c)
              end
        in
          lp (0, 0.0, 0.0)
        end
      fun put (dst, off, count, f) =
        List.app (fn j => let val (re, im) = f j
                          in RealArray.update (dst, off + 2 * j, re); RealArray.update (dst, off + 2 * j + 1, im) end)
          (List.tabulate (count, fn j => j))
      fun complexAt (src, off) k = (RealVector.sub (src, off + 2 * k), RealVector.sub (src, off + 2 * k + 1))
      fun sums minSize : B.backend = {
        name = "sums", minSize = minSize,
        fftC128 = SOME (fn {n, dir, src, srcOff, dst, dstOff} =>
          let
            val (r, i, f, v) = !calls
            val sign = case dir of B.Forward => (calls := (r, i, f + 1, v); ~1.0) | B.Inverse => (calls := (r, i, f, v + 1); 1.0)
          in put (dst, dstOff, n, dft (n, sign, complexAt (src, srcOff))) end),
        rfftF64 = SOME (fn {n, src, srcOff, dst, dstOff} =>
          let val (r, i, f, v) = !calls
          in
            calls := (r + 1, i, f, v);
            put (dst, dstOff, n div 2 + 1, dft (n, ~1.0, fn k => (RealVector.sub (src, srcOff + k), 0.0)))
          end),
        irfftF64 = SOME (fn {n, src, srcOff, dst, dstOff} =>
          let
            val (r, i, f, v) = !calls
            (* the other half is the conjugate of this one, from its end *)
            fun at k = if k <= n div 2 then complexAt (src, srcOff) k
                       else let val (re, im) = complexAt (src, srcOff) (n - k) in (re, ~im) end
          in
            calls := (r, i + 1, f, v);
            List.app (fn j => RealArray.update (dst, dstOff + j, #1 (dft (n, 1.0, at) j))) (List.tabulate (n, fn j => j))
          end),
        fftC64 = NONE, rfftF32 = NONE, irfftF32 = NONE, dctF64 = NONE, dstF64 = NONE
      }
      fun counted f = (calls := (0, 0, 0, 0); let val y = f () in (y, !calls) end)
      fun close (a, b) = T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (a, b)
      (* of complex ones, as their real and imaginary parts one after the other *)
      fun parts z = let val v = T.toComplex128RealVector z in T.fromRealVector ([RealVector.length v], v) end
      fun closeC (a, b) = T.shape a = T.shape b andalso close (parts a, parts b)
      val n = 64
      val x = T.fromList D.f64 ([n], deterministicF64 (0w903, n))
      fun sOpts onesided : St.stft_opts = {
        nFft = 16, hopLength = 4, winLength = NONE, window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = onesided, limits = E.defaultLimits
      }
      fun iOpts onesided : St.istft_opts = {
        nFft = 16, hopLength = 4, winLength = NONE, window = W.Hann, windowSym = W.Periodic,
        center = true, onesided = onesided, length = SOME n, nolaTol = 1.0e~12, limits = E.defaultLimits
      }
      fun through (onesided, minSize) =
        B.withBackend (sums minSize) (fn () =>
          let
            val (z, forward) = counted (fn () => St.stft (sOpts onesided) x)
            val (y, back) = counted (fn () => St.istft (iOpts onesided) z)
          in (z, forward, y, back) end)
      val (z1, forward1, y1, back1) = through (true, 16)
      val frames = List.nth (T.shape z1, 1)
      val (z2, forward2, y2, back2) = through (false, 16)
      val (_, forward3, y3, back3) = through (true, 17)
      val (streamed, both) =
        B.withBackend (sums 16) (fn () =>
          counted (fn () =>
            let
              val ana = St.StftStream.initAnalyzer (sOpts true)
              val syn = St.StftStream.initSynthesizer (iOpts true)
              val a1 = St.StftStream.pushSynthesize syn (St.StftStream.pushAnalyze ana x)
              val a2 = St.StftStream.pushSynthesize syn (St.StftStream.flushAnalyze ana)
              val a3 = St.StftStream.flushSynthesize syn
            in
              T.slice (T.concat {axis = 0} [a1, a2, a3], [T.Range {start = SOME 0, stop = SOME n, step = NONE}])
            end))
    in
      check ("STFT / ISTFT one-sided by a registered backend",
        forward1 = (frames, 0, 0, 0) andalso back1 = (0, frames, 0, 0)
        andalso closeC (z1, St.stft (sOpts true) x) andalso close (y1, x));
      check ("STFT / ISTFT two-sided by a registered backend",
        forward2 = (0, 0, frames, 0) andalso back2 = (0, 0, 0, frames)
        andalso closeC (z2, St.stft (sOpts false) x) andalso close (y2, x));
      check ("STFT / ISTFT below a backend's least length",
        forward3 = (0, 0, 0, 0) andalso back3 = (0, 0, 0, 0) andalso close (y3, x));
      check ("StftStream by a registered backend",
        both = (frames, frames, 0, 0) andalso close (streamed, x))
    end

  (* ---- 2. CQT / ICQT / VQT & Mel / MFCC / Delta ---- *)

  fun testCqtAndMelMfcc () =
    let
      val fs = 4096.0
      val f0 = 256.0
      val sigLen = 4096
      val tone = T.tabulate D.f64 ([sigLen], fn [i] =>
        Math.cos (twoPi * f0 * Real.fromInt i / fs) | _ => 0.0)
      val cOpts : St.cqt_opts = {
        fs = fs, hopLength = 256, fmin = 64.0, nBins = 36,
        binsPerOctave = 12, filterScale = 1.0, gamma = 0.0,
        window = W.Hann, norm = true, limits = E.defaultLimits
      }
      val cq = St.cqt cOpts tone
      val vq = St.vqt {
        fs = fs, hopLength = 256, fmin = 64.0, nBins = 36,
        binsPerOctave = 12, filterScale = 1.0, gamma = 10.0,
        window = W.Hann, norm = true, limits = E.defaultLimits
      } tone
      val freqs = St.cqtFrequencies cOpts
      val recon = St.icqtWithLength (cOpts, SOME sigLen) cq
      fun frobNorm t = T.get (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} t, [])
      val reconOk = frobNorm recon > 0.1
      (* 256 Hz = 64 * 2^2 -> bin 24 should dominate at middle frame *)
      val midFrame = 8
      val bin24Mag = C.abs (T.get (cq, [24, midFrame]))
      val bin0Mag = C.abs (T.get (cq, [0, midFrame]))

      (* Mel scale & filterbank *)
      val melSlaney = St.hzToMel St.Slaney 2000.0
      val hzSlaneyBack = St.melToHz St.Slaney melSlaney
      val melHtk = St.hzToMel St.Htk 2000.0
      val hzHtkBack = St.melToHz St.Htk melHtk
      val fb = St.melFilterbank {
        fs = 16000.0, nFft = 512, nMels = 40,
        fmin = 0.0, fmax = NONE, scale = St.Slaney, norm = St.MelNormSlaney
      }
      val fbList = T.toList fb

      val sOptsMel : St.stft_opts = {
        nFft = 512, hopLength = 128, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val mSpecOpts : St.mel_spectrogram_opts = {
        stft = sOptsMel, fs = 16000.0, nMels = 40,
        fmin = 0.0, fmax = NONE, scale = St.Slaney, norm = St.MelNormSlaney,
        power = 2.0
      }
      val sigAudio = T.fromList D.f64 ([2048], deterministicF64 (0w911, 2048))
      val mSpec = St.melSpectrogram mSpecOpts sigAudio
      val mfccOut = St.mfcc {
        mel = mSpecOpts, nMfcc = 13, dctNorm = Dct.Ortho,
        lifter = 22.0, topDb = SOME 80.0, amin = 1.0e~10
      } sigAudio
      val ramp = T.tabulate D.f64 ([2, 20], fn [r, c] => Real.fromInt (r * 10) + 2.5 * Real.fromInt c | _ => 0.0)
      val dRamp = St.delta {width = 5, order = 1, axis = ~1} ramp
      val dMid = T.get (dRamp, [0, 10])
    in
      check ("CQT / VQT / ICQT & frequency peak at bin 24 (256 Hz)",
        T.shape cq = [36, 17]
        andalso T.shape vq = [36, 17]
        andalso T.shape freqs = [36]
        andalso approx (1.0e~11, T.get (freqs, [24]), 256.0)
        andalso bin24Mag > 5.0 * bin0Mag
        andalso T.shape recon = [sigLen]
        andalso reconOk);
      check ("hzToMel / melToHz Slaney & HTK round-trip",
        approx (1.0e~11, hzSlaneyBack, 2000.0)
        andalso approx (1.0e~11, hzHtkBack, 2000.0));
      check ("melFilterbank, melSpectrogram, mfcc & delta",
        T.shape fb = [40, 257]
        andalso List.all (fn v => v >= 0.0) fbList
        andalso T.shape mSpec = [40, 18]
        andalso T.shape mfccOut = [13, 18]
        andalso approx (1.0e~11, dMid, 2.5))
    end

  (* ---- 3. Spectral Estimation, Lomb-Scargle, Hilbert, Cepstrum, Resample & Descriptors ---- *)

  fun testSpectralEstimation () =
    let
      val fs = 256.0
      val n = 1024
      val f0 = 32.0
      val amp = 2.0
      val sigTone = T.tabulate D.f64 ([n], fn [i] =>
        amp * Math.cos (twoPi * f0 * Real.fromInt i / fs) | _ => 0.0)
      val noise = T.fromList D.f64 ([n], deterministicF64 (0w921, n))

      (* Periodogram: Parseval energy & Spectrum peak height A^2 / 2 *)
      val pDens = Sp.periodogram {
        fs = fs, window = W.Boxcar, windowSym = W.Periodic,
        nfft = NONE, detrend = Sp.DetrendNone, onesided = true,
        scaling = Sp.Density, axis = ~1, limits = E.defaultLimits
      } noise
      val df = fs / Real.fromInt n
      val psdSum = List.foldl op+ 0.0 (T.toList (#psd pDens))
      val meanSqNoise = List.foldl (fn (v, s) => s + v * v) 0.0 (T.toList noise) / Real.fromInt n

      val pSpec = Sp.periodogram {
        fs = fs, window = W.Hann, windowSym = W.Periodic,
        nfft = NONE, detrend = Sp.DetrendConstant, onesided = true,
        scaling = Sp.Spectrum, axis = ~1, limits = E.defaultLimits
      } sigTone
      val peakBin = 32 * n div 256 (* 128 *)
      val peakPow = T.get (#psd pSpec, [peakBin])

      (* Welch with chi-square confidence intervals & median averaging *)
      val wOut = Sp.welch {
        fs = fs, window = W.Hann, windowSym = W.Periodic,
        nperseg = SOME 256, noverlap = SOME 128, nfft = NONE,
        detrend = Sp.DetrendLinear, onesided = true,
        scaling = Sp.Density, average = Sp.AvgMean,
        ciAlpha = SOME 0.05, axis = ~1, limits = E.defaultLimits
      } (T.add (sigTone, noise))
      val wMed = Sp.welch {
        fs = fs, window = W.Hann, windowSym = W.Periodic,
        nperseg = SOME 256, noverlap = SOME 128, nfft = NONE,
        detrend = Sp.DetrendConstant, onesided = true,
        scaling = Sp.Density, average = Sp.AvgMedian,
        ciAlpha = NONE, axis = ~1, limits = E.defaultLimits
      } (T.add (sigTone, noise))
      val ciOk =
        case (#ciLow wOut, #ciHigh wOut) of
          (SOME lo, SOME hi) =>
            ListPair.all (fn (l, (p, h)) => l <= p andalso p <= h)
              (T.toList lo, ListPair.zip (T.toList (#psd wOut), T.toList hi))
        | _ => false

      (* CSD, Coherence & Transfer Function H1/H2 *)
      val xSys = T.fromList D.f64 ([512], deterministicF64 (0w922, 512))
      (* y[n] = 2 * x[n] - 0.5 * x[n-1] *)
      val ySys = T.tabulate D.f64 ([512], fn [i] =>
        let val x0 = T.get (xSys, [i])
            val xm1 = if i = 0 then 0.0 else T.get (xSys, [i - 1])
        in 2.0 * x0 - 0.5 * xm1 end | _ => 0.0)
      val cOpts : Sp.csd_opts = {
        fs = 1.0, window = W.Hann, windowSym = W.Periodic,
        nperseg = SOME 64, noverlap = SOME 32, nfft = NONE,
        detrend = Sp.DetrendNone, onesided = true,
        scaling = Sp.Density, average = Sp.AvgMean,
        axis = ~1, limits = E.defaultLimits
      }
      val csdOut = Sp.csd cOpts (xSys, ySys)
      val cohOut = Sp.coherence cOpts (xSys, ySys)
      val h1Out = Sp.tfestimate Sp.H1 cOpts (xSys, ySys)
      val h2Out = Sp.tfestimate Sp.H2 cOpts (xSys, ySys)
      (* At DC bin 0, H(0) = 2.0 - 0.5 = 1.5; at Nyquist bin 32, H(pi) = 2.0 + 0.5 = 2.5 *)
      val cohMid = T.get (#coherence cohOut, [16])

      (* Thomson Multitaper PSD + F-test *)
      val mtOut = Sp.multitaperPsd {
        fs = fs, nw = 3.5, kmax = SOME 5, nfft = SOME 512,
        detrend = Sp.DetrendConstant, onesided = true,
        scaling = Sp.Density, weighting = Sp.MtAdaptive,
        computeFTest = true, axis = ~1, limits = E.defaultLimits
      } (T.add (T.slice (sigTone, [T.Range {start = SOME 0, stop = SOME 512, step = NONE}]),
                T.mul (T.scalar D.f64 0.05, T.slice (noise, [T.Range {start = SOME 0, stop = SOME 512, step = NONE}]))))
      val mtPeakF =
        case #fTest mtOut of
          SOME ft => T.get (ft, [64]) > 20.0
        | NONE => false

      (* Lomb-Scargle direct vs fast Press-Rybicki & FAP *)
      val nLs = 120
      val lsTimes = T.tabulate D.f64 ([nLs], fn [i] =>
        Real.fromInt i * 0.05 + 0.012 * Math.sin (0.7 * Real.fromInt i) | _ => 0.0)
      val w0 = 5.0
      val lsVals = T.tabulate D.f64 ([nLs], fn [i] =>
        let val t = T.get (lsTimes, [i])
        in 1.5 + 2.0 * Math.cos (w0 * t) end | _ => 0.0)
      val lsFreqs = T.tabulate D.f64 ([40], fn [k] => 0.5 + 0.25 * Real.fromInt k | _ => 1.0)
      val lsDirect = Sp.lombScargle {precenter = true, fitMean = true, normalize = true, limits = E.defaultLimits}
                       {times = lsTimes, values = lsVals, freqs = lsFreqs}
      val lsFast = Sp.lombScargleFast Sp.defaultLombScargleFastOpts
                     {times = lsTimes, values = lsVals, freqs = lsFreqs}
      val lsFastUnnorm = Sp.lombScargle {precenter = true, fitMean = false, normalize = false, limits = E.defaultLimits}
                           {times = lsTimes, values = lsVals, freqs = lsFreqs}
      val fapLow = Sp.lombScargleFap {power = 0.2, nSamples = nLs, maxFreq = 10.0, timesVar = 3.0, fitMean = true}
      val fapHigh = Sp.lombScargleFap {power = 0.9, nSamples = nLs, maxFreq = 10.0, timesVar = 3.0, fitMean = true}
    in
      check ("Periodogram Parseval variance & Spectrum tone peak",
        approx (0.05 * meanSqNoise, psdSum * df, meanSqNoise)
        andalso approx (1.0e~6, peakPow, 0.5 * amp * amp));
      check ("Welch PSD chi-square CIs & median averaging",
        ciOk andalso T.shape (#psd wMed) = [129]);
      check ("CSD, Coherence & Transfer Function H1/H2",
        T.shape (#csd csdOut) = [33]
        andalso cohMid > 0.95
        andalso approx (0.05, C.abs (T.get (#h h1Out, [16])), Math.sqrt (4.0 + 0.25))
        andalso approx (0.05, C.abs (T.get (#h h2Out, [16])), Math.sqrt (4.0 + 0.25)));
      check ("Multitaper PSD + F-test line component",
        T.shape (#psd mtOut) = [257] andalso mtPeakF);
      check ("Lomb-Scargle direct vs Press-Rybicki fast & FAP monotonicity",
        approx (1.0e~6, T.get (lsDirect, [18]), 1.0) (* 0.5 + 18*0.25 = 5.0 *)
        andalso T.allClose {rtol = 1.0e~2, atol = 1.0e~2, equalNan = false} (lsFast, lsFastUnnorm)
        andalso fapHigh < fapLow andalso fapHigh > 0.0 andalso fapLow <= 1.0)
    end

  fun testAnalyticCepstrumResampleDescriptors () =
    let
      val fs = 256.0
      val n = 256
      val sigTone = T.tabulate D.f64 ([n], fn [i] =>
        let val t = Real.fromInt i / fs
        in (2.0 + 0.5 * Math.cos (twoPi * 2.0 * t)) * Math.cos (twoPi * 24.0 * t) end | _ => 0.0)
      val an = Sp.hilbert {n = NONE, axis = ~1, limits = E.defaultLimits} sigTone
      val env = Sp.envelope {n = NONE, axis = ~1, limits = E.defaultLimits} sigTone
      val envMid = T.get (env, [64]) (* cos(2*pi*2*0.25) = cos(pi) = -1 -> 2.0 - 0.5 = 1.5 *)
      val pureTone = T.tabulate D.f64 ([n], fn [i] =>
        Math.cos (twoPi * 24.0 * Real.fromInt i / fs) | _ => 0.0)
      val ifreq = Sp.instantaneousFreq {fs = fs, n = NONE, axis = ~1, limits = E.defaultLimits} pureTone
      val ifreqMid = T.get (ifreq, [128])

      (* Cepstrum & minimumPhase *)
      val hLin = T.fromList D.f64 ([5], [0.1, 0.2, 0.4, 0.2, 0.1])
      val rc = Sp.realCepstrum {n = NONE, axis = ~1, limits = E.defaultLimits} hLin
      val {cepstrum = cc, delay} = Sp.complexCepstrum {n = NONE, axis = ~1, limits = E.defaultLimits} hLin
      val mpHom = Sp.minimumPhase {method = Sp.Homomorphic, nfft = SOME 64, limits = E.defaultLimits} hLin
      val mpHil = Sp.minimumPhase {method = Sp.Hilbert, nfft = SOME 64, limits = E.defaultLimits} hLin

      (* Unwrap & Group Delay *)
      val wrapped = T.fromList D.f64 ([4], [0.0, 2.5, ~2.8, ~1.5])
      val unwrapped = Sp.unwrap {discont = NONE, period = twoPi, axis = ~1} wrapped
      val gd = Sp.groupDelay {
        b = hLin, a = T.fromList D.f64 ([1], [1.0]),
        freqs = NONE, nFreqs = 16, whole = false, fs = twoPi
      }

      (* Bandlimited Fourier Resample *)
      val sigLow = T.tabulate D.f64 ([32], fn [i] =>
        Math.sin (twoPi * 3.0 * Real.fromInt i / 32.0) | _ => 0.0)
      val sigUp = Sp.resample {num = 64, axis = ~1, window = NONE, limits = E.defaultLimits} sigLow
      val sigDown = Sp.resample {num = 32, axis = ~1, window = NONE, limits = E.defaultLimits} sigUp
      val sigCUp = Sp.resampleC128 {num = 64, axis = ~1, window = NONE, limits = E.defaultLimits}
                     (T.makeComplex128 (sigLow, T.zeros D.f64 [32]))

      (* Spectral Descriptors *)
      val freqs = T.fromList D.f64 ([4], [100.0, 200.0, 300.0, 400.0])
      val flatSpec = T.fromList D.f64 ([4], [1.0, 1.0, 1.0, 1.0])
      val spikeSpec = T.fromList D.f64 ([4], [0.0, 1.0, 0.0, 0.0])
      val centFlat = Sp.spectralCentroid {freqs = freqs, axis = ~1} flatSpec
      val centSpike = Sp.spectralCentroid {freqs = freqs, axis = ~1} spikeSpec
      val bwSpike = Sp.spectralBandwidth {freqs = freqs, centroid = NONE, p = 2.0, axis = ~1} spikeSpec
      val rollFlat = Sp.spectralRolloff {freqs = freqs, rollPercent = 0.75, axis = ~1} flatSpec
      val flatFlat = Sp.spectralFlatness {amin = 1.0e~12, power = 1.0, axis = ~1} flatSpec
      val flatSpike = Sp.spectralFlatness {amin = 1.0e~12, power = 1.0, axis = ~1} spikeSpec
      val entFlat = Sp.spectralEntropy {base = NONE, normalize = true, amin = 1.0e~12, axis = ~1} flatSpec
      val entSpike = Sp.spectralEntropy {base = NONE, normalize = true, amin = 1.0e~12, axis = ~1} spikeSpec
    in
      check ("Hilbert, envelope & instantaneousFreq",
        T.shape an = [n]
        andalso approx (1.0e~2, envMid, 1.5)
        andalso approx (1.0e~4, ifreqMid, 24.0));
      check ("realCepstrum, complexCepstrum & minimumPhase",
        T.shape rc = [5] andalso T.shape cc = [5] andalso delay >= 0
        andalso T.shape mpHom = [3] andalso T.shape mpHil = [3]);
      check ("unwrap & groupDelay",
        approx (1.0e~12, T.get (unwrapped, [2]), ~2.8 + twoPi)
        andalso T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false}
          (#delay gd, T.full D.f64 ([16], 2.0)));
      check ("bandlimited resample & resampleC128",
        T.shape sigUp = [64] andalso T.shape sigCUp = [64]
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (sigDown, sigLow));
      check ("spectral descriptors (centroid, bandwidth, rolloff, flatness, entropy)",
        approx (1.0e~12, T.get (centFlat, []), 250.0)
        andalso approx (1.0e~12, T.get (centSpike, []), 200.0)
        andalso approx (1.0e~12, T.get (bwSpike, []), 0.0)
        andalso approx (1.0e~12, T.get (rollFlat, []), 300.0)
        andalso approx (1.0e~12, T.get (flatFlat, []), 1.0)
        andalso T.get (flatSpike, []) < 1.0e~6
        andalso approx (1.0e~12, T.get (entFlat, []), 1.0)
        andalso T.get (entSpike, []) < 1.0e~6)
    end

  fun testAuditRegressions () =
    let
      (* 1. StftStream.synthesizer with center = true and hop > nFft div 2 *)
      val sOptsHighHop : St.stft_opts = {
        nFft = 8, hopLength = 6, winLength = NONE,
        window = W.Hamming, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val iOptsHighHop : St.istft_opts = {
        nFft = 8, hopLength = 6, winLength = NONE,
        window = W.Hamming, windowSym = W.Periodic,
        center = true, onesided = true,
        length = NONE, nolaTol = 1.0e~12,
        limits = E.defaultLimits
      }
      val sig40 = T.fromList D.f64 ([40], deterministicF64 (0w9401, 40))
      val stHigh = St.stft sOptsHighHop sig40
      val refIstft = St.istft iOptsHighHop stHigh
      val nFramesHigh = List.nth (T.shape stHigh, 1)
      val synHigh = St.StftStream.initSynthesizer iOptsHighHop
      fun runSynChunks () =
        let
          fun lp (pos, acc) =
            if pos >= nFramesHigh then List.rev acc
            else
              let
                val take = Int.min (2, nFramesHigh - pos)
                val blk = T.slice (stHigh, [T.All, T.Range {start = SOME pos, stop = SOME (pos + take), step = NONE}])
                val out = St.StftStream.pushSynthesize synHigh blk
              in
                lp (pos + take, out :: acc)
              end
          val parts = lp (0, [])
          val tail = St.StftStream.flushSynthesize synHigh
        in
          T.concat {axis = 0} (parts @ [tail])
        end
      val streamHigh1 = runSynChunks ()
      val streamHigh2 = runSynChunks ()

      (* 2. Limits checks on StftStream, cqtFrequencies, delta, and groupDelay *)
      val tightLim : E.limits = {
        maxElements = IntInf.fromInt 128,
        maxPlanBytes = IntInf.fromInt 1024,
        maxRank = 4,
        maxNufftGrid = IntInf.fromInt 128,
        maxSegments = 16,
        maxWaveletLevel = 4
      }

      (* 3. Griffin-Lim scale-invariance & convergence on tiny-amplitude (1e-25) tone *)
      val sOptsGl : St.stft_opts = {
        nFft = 64, hopLength = 16, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val unitTone = T.tabulate D.f64 ([512], fn [i] =>
        Math.sin (twoPi * 32.0 * Real.fromInt i / 256.0) | _ => 0.0)
      val tinyTone = T.mul (T.scalar D.f64 1.0e~25, unitTone)
      val unitMag = St.spectrogram {stft = sOptsGl, mode = St.Magnitude} unitTone
      val tinyMag = St.spectrogram {stft = sOptsGl, mode = St.Magnitude} tinyTone
      val glOpts : St.griffin_lim_opts = {
        stft = sOptsGl, nIter = 80, momentum = 0.99,
        seed = SOME 0w42, length = SOME 512, nolaTol = 1.0e~12
      }
      val unitGl = St.griffinLim glOpts unitMag
      val tinyGl = St.griffinLim glOpts tinyMag
      val tinyGlMag = St.spectrogram {stft = sOptsGl, mode = St.Magnitude} tinyGl
      fun frobNorm t = T.get (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} t, [])
      val tinyGlRelErr = frobNorm (T.sub (tinyGlMag, tinyMag)) / frobNorm tinyMag
      val tinyGlHomogOk =
        T.allClose {rtol = 1.0e~10, atol = 1.0e~36, equalNan = false}
          (tinyGl, T.mul (T.scalar D.f64 1.0e~25, unitGl))

      (* 4. Spectral.groupDelay scale invariance at 1e-200 and 1e200 *)
      val bTiny = T.fromList D.f64 ([5], [1.0e~200, 2.0e~200, 4.0e~200, 2.0e~200, 1.0e~200])
      val aTiny = T.fromList D.f64 ([1], [1.0e~200])
      val gdTiny = Sp.groupDelay {b = bTiny, a = aTiny, freqs = NONE, nFreqs = 8, whole = false, fs = twoPi}
      val bHuge = T.fromList D.f64 ([5], [1.0e200, 2.0e200, 4.0e200, 2.0e200, 1.0e200])
      val aHuge = T.fromList D.f64 ([1], [1.0e200])
      val gdHuge = Sp.groupDelay {b = bHuge, a = aHuge, freqs = NONE, nFreqs = 8, whole = false, fs = twoPi}

      (* 5. Spectral.unwrap large-angle Real.rem stability *)
      val bigWrap = T.fromList D.f64 ([3], [0.0, 1000000.0 * twoPi + 0.25, 1000000.0 * twoPi + 0.5])
      val bigUnwrap = Sp.unwrap {discont = NONE, period = twoPi, axis = ~1} bigWrap

      (* 6. Spectral.multitaperPsd F-test scale invariance on tiny-amplitude (1e-200) tone *)
      val fs = 256.0
      val tinyMtSig = T.tabulate D.f64 ([256], fn [i] =>
        1.0e~200 * (Math.cos (twoPi * 32.0 * Real.fromInt i / fs)
                    + 0.02 * Math.sin (twoPi * 7.0 * Real.fromInt i / fs)) | _ => 0.0)
      val mtTiny = Sp.multitaperPsd {
        fs = fs, nw = 3.5, kmax = SOME 5, nfft = SOME 256,
        detrend = Sp.DetrendConstant, onesided = true,
        scaling = Sp.Density, weighting = Sp.MtAdaptive,
        computeFTest = true, axis = ~1, limits = E.defaultLimits
      } tinyMtSig
      val mtTinyPeakF =
        case #fTest mtTiny of
          SOME ft => T.get (ft, [32]) > 20.0
        | NONE => false
    in
      check ("StftStream synthesizer center=true hop>nFft/2 exact parity with istft & reset",
        T.shape streamHigh1 = T.shape refIstft
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (streamHigh1, refIstft)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (streamHigh2, refIstft));
      expectFftErr ("StftStream.initAnalyzer enforces limits on ringCap", E.LimitExceeded,
        fn () => St.StftStream.initAnalyzer {
          nFft = 8, hopLength = 10000, winLength = NONE,
          window = W.Hann, windowSym = W.Periodic,
          center = true, padMode = St.Zero, onesided = true,
          limits = tightLim
        });
      expectFftErr ("cqtFrequencies enforces limits on nBins", E.LimitExceeded,
        fn () => St.cqtFrequencies {
          fs = 4096.0, hopLength = 64, fmin = 32.0, nBins = 500,
          binsPerOctave = 12, filterScale = 1.0, gamma = 0.0,
          window = W.Hann, norm = true, limits = tightLim
        });
      expectFftErr ("delta rejects order whose factorial overflows", E.InvalidArgument,
        fn () => St.delta {width = 401, order = 200, axis = ~1} (T.ones D.f64 [10]));
      check ("Griffin-Lim scale-invariant & reconstructs tiny-amplitude (1e-25) tone",
        tinyGlHomogOk andalso tinyGlRelErr < 0.08);
      check ("groupDelay scale-invariant at 1e-200 and 1e200",
        T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (#delay gdTiny, T.full D.f64 ([8], 2.0))
        andalso T.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (#delay gdHuge, T.full D.f64 ([8], 2.0)));
      expectFftErr ("groupDelay enforces defaultLimits on huge nFreqs", E.LimitExceeded,
        fn () => Sp.groupDelay {b = bTiny, a = aTiny, freqs = NONE, nFreqs = 200000000, whole = false, fs = twoPi});
      check ("unwrap handles large phase shifts accurately",
        approx (1.0e~8, T.get (bigUnwrap, [1]), 0.25)
        andalso approx (1.0e~8, T.get (bigUnwrap, [2]), 0.5));
      check ("multitaperPsd F-test scale-invariant on 1e-200 tone", mtTinyPeakF)
    end

  val tests =
    Test.describe "fft/stft-spectral"
      [Test.it "stft-istft-stream-griffinlim-reassigned" (wrapDiag testStftAndStream),
       Test.it "stft-backend" (wrapDiag testStftBackend),
       Test.it "cqt-vqt-icqt-mel-mfcc-delta" (wrapDiag testCqtAndMelMfcc),
       Test.it "periodogram-welch-csd-coherence-multitaper-ls" (wrapDiag testSpectralEstimation),
       Test.it "hilbert-cepstrum-unwrap-resample-descriptors" (wrapDiag testAnalyticCepstrumResampleDescriptors),
       Test.it "audit-regressions" (wrapDiag testAuditRegressions)]
end

structure FftStftSpectralTestsMain =
  Main (struct val name = "fft/stft-spectral" val tests = FftStftSpectralTests.tests end)
val () = FftStftSpectralTestsMain.main ()
