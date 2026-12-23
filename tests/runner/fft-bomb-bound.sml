(* M17 16 MiB fixed-heap adversarial bomb-resistance & O(1)-memory streaming proof
   for `lib/fft` (docs/plans/lib/fft.md, lib/fft/@bomb-bound). *)
structure FftBombBound =
struct
  structure E = FftError
  structure P = FftPlan
  structure F = Fft
  structure Nu = Nufft
  structure Nt = Ntt
  structure W = SpectralWindow
  structure FC = FftConv
  structure St = Stft
  structure Sp = Spectral
  structure Wv = Wavelet
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val limStrict : E.limits = E.strictLimits

  fun withLimits (override : {
    maxElements : IntInf.int option,
    maxPlanBytes : IntInf.int option,
    maxRank : int option,
    maxNufftGrid : IntInf.int option,
    maxSegments : int option,
    maxWaveletLevel : int option
  }) : E.limits = {
    maxElements = getOpt (#maxElements override, #maxElements limStrict),
    maxPlanBytes = getOpt (#maxPlanBytes override, #maxPlanBytes limStrict),
    maxRank = getOpt (#maxRank override, #maxRank limStrict),
    maxNufftGrid = getOpt (#maxNufftGrid override, #maxNufftGrid limStrict),
    maxSegments = getOpt (#maxSegments override, #maxSegments limStrict),
    maxWaveletLevel = getOpt (#maxWaveletLevel override, #maxWaveletLevel limStrict)
  }

  fun expectFft (label : string, pred : E.error_code -> bool, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn E.FftError {code, ...} => pred code | _ => false
    }

  fun isLimit (c : E.error_code) = c = E.LimitExceeded
  fun isInvalidLen (c : E.error_code) = c = E.InvalidLength
  fun isInvalidAx (c : E.error_code) = c = E.InvalidAxis
  fun isInvalidArg (c : E.error_code) = c = E.InvalidArgument
  fun isNonFinite (c : E.error_code) = c = E.NonFiniteInput
  fun isSingular (c : E.error_code) = c = E.SingularModulus

  fun sampleLiveBytes () : int =
    (Runtime.collect (); #live (Runtime.stats ()))

  fun fmtMiB (b : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (Real.fromInt b / 1048576.0)

  (* ---- Bomb 1: 1-D FFT n = 1,000,000,000 Pre-Allocation Bomb ---- *)

  fun testBomb1Fft1e9 () : bool =
    let
      val small = T.ones D.c128 [4]
      val r1 = expectFft ("fft-n-1e9", isLimit, fn () =>
        F.fftOpts {n = SOME 1000000000, axis = ~1, norm = P.Backward, limits = E.defaultLimits} small)
      val r2 = expectFft ("rfft-n-1e9", isLimit, fn () =>
        F.rfftOpts {n = SOME 1000000000, axis = ~1, norm = P.Backward, limits = E.defaultLimits} (T.ones D.f64 [4]))
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 2: N-D FFT 65536 x 65536 IntInf Overflow Bomb ---- *)

  fun testBomb2Fftn65536x65536 () : bool =
    let
      val small2d = T.ones D.c128 [2, 2]
      val r1 = expectFft ("fftn-65536x65536", isLimit, fn () =>
        F.fftn {s = SOME [65536, 65536], axes = SOME [0, 1], norm = P.Backward, limits = E.defaultLimits} small2d)
      val r2 = expectFft ("rfftn-65536x65536", isLimit, fn () =>
        F.rfftn {s = SOME [65536, 65536], axes = SOME [0, 1], norm = P.Backward, limits = E.defaultLimits} (T.ones D.f64 [2, 2]))
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 3: Bluestein 2N-Padded Plan maxPlanBytes Bomb ---- *)

  fun testBomb3BluesteinPlanBytes () : bool =
    let
      val tightPlanLim = withLimits {
        maxElements = SOME (IntInf.fromInt 1000000),
        maxPlanBytes = SOME (IntInf.fromInt 4096),
        maxRank = NONE,
        maxNufftGrid = NONE,
        maxSegments = NONE,
        maxWaveletLevel = NONE
      }
      (* Prime 2053 forces Bluestein with 2N-padded fftLen >= 4106 -> >> 4096 bytes *)
      val r1 = expectFft ("planC128-bluestein-maxPlanBytes", isLimit, fn () =>
        P.planC128WithLimits tightPlanLim 2053)
      val r2 = expectFft ("planRfft-bluestein-maxPlanBytes", isLimit, fn () =>
        P.planRfftWithLimits tightPlanLim 2053)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 4: NUFFT Extreme tol & Giant Grid Pre-Allocation Bomb ---- *)

  fun testBomb4NufftGridAndTol () : bool =
    let
      val x = T.fromList D.f64 ([4], [0.0, 1.0, ~1.0, 0.5])
      val y = T.fromList D.f64 ([4], [0.2, ~0.4, 0.8, ~1.1])
      val c = T.ones D.c128 [4]
      val r1 = expectFft ("nufft-tol-1e-20", isLimit, fn () =>
        Nu.configWithTol 1.0e~20)
      val r2 = expectFft ("nufft-2d-giant-grid-100000x100000", isLimit, fn () =>
        Nu.nufft2d1 Nu.defaultConfig {x = x, y = y, c = c, nx = 100000, ny = 100000})
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 5: STFT / Welch Invalid hop=0 & noverlap >= nperseg ---- *)

  fun testBomb5StftWelchInvalidStep () : bool =
    let
      val sig64 = T.ones D.f64 [64]
      val r1 = expectFft ("stft-hop-0", isInvalidArg, fn () =>
        St.stft {
          nFft = 16, hopLength = 0, winLength = NONE,
          window = W.Hann, windowSym = W.Periodic,
          center = true, padMode = St.Reflect, onesided = true,
          limits = limStrict
        } sig64)
      val r2 = expectFft ("welch-noverlap-ge-nperseg", isInvalidArg, fn () =>
        Sp.welch {
          fs = 1.0, window = W.Hann, windowSym = W.Periodic,
          nperseg = SOME 16, noverlap = SOME 16, nfft = NONE,
          detrend = Sp.DetrendConstant, onesided = true,
          scaling = Sp.Density, average = Sp.AvgMean,
          ciAlpha = NONE, axis = ~1, limits = limStrict
        } sig64)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 6: STFT / Welch Segment Flood (> maxSegments) ---- *)

  fun testBomb6SegmentFlood () : bool =
    let
      val tightSegLim = withLimits {
        maxElements = NONE,
        maxPlanBytes = NONE,
        maxRank = NONE,
        maxNufftGrid = NONE,
        maxSegments = SOME 4,
        maxWaveletLevel = NONE
      }
      val sig256 = T.ones D.f64 [256]
      val r1 = expectFft ("stft-maxSegments-flood", isLimit, fn () =>
        St.stft {
          nFft = 16, hopLength = 8, winLength = NONE,
          window = W.Hann, windowSym = W.Periodic,
          center = true, padMode = St.Reflect, onesided = true,
          limits = tightSegLim
        } sig256)
      val r2 = expectFft ("welch-maxSegments-flood", isLimit, fn () =>
        Sp.welch {
          fs = 1.0, window = W.Hann, windowSym = W.Periodic,
          nperseg = SOME 16, noverlap = SOME 8, nfft = NONE,
          detrend = Sp.DetrendConstant, onesided = true,
          scaling = Sp.Density, average = Sp.AvgMean,
          ciAlpha = NONE, axis = ~1, limits = tightSegLim
        } sig256)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 7: Wavelet Level Flood (> maxWaveletLevel) ---- *)

  fun testBomb7WaveletLevelBomb () : bool =
    let
      val sig64 = T.ones D.f64 [64]
      val r1 = expectFft ("wavedec-level-gt-maxWaveletLevel", isLimit, fn () =>
        Wv.wavedec {
          wavelet = Wv.Haar, mode = Wv.Periodic,
          level = SOME (#maxWaveletLevel limStrict + 1),
          limits = limStrict
        } sig64)
      val r2 = expectFft ("wpdec-level-gt-maxWaveletLevel", isLimit, fn () =>
        Wv.wpdec {
          wavelet = Wv.Haar, mode = Wv.Periodic,
          maxLevel = SOME (#maxWaveletLevel limStrict + 1),
          limits = limStrict
        } sig64)
    in
      Runtime.collect ();
      r1 andalso r2
    end

  (* ---- Bomb 8: NTT SingularModulus Rejections ---- *)

  fun testBomb8NttSingularModulus () : bool =
    let
      val r1 = expectFft ("ntt-composite-modulus", isSingular, fn () =>
        Nt.makeModulus {p = IntInf.fromInt 1000000001, root = NONE})
      val r2 = expectFft ("ntt-n-not-dividing-p-minus-1", isSingular, fn () =>
        Nt.nttWord64 Nt.prime998244353 (Vector.tabulate (13, fn i => Word64.fromInt i)))
      val r3 = expectFft ("ntt-bad-primitive-root", isSingular, fn () =>
        Nt.makeModulus {p = IntInf.fromInt 17, root = SOME (IntInf.fromInt 2)})
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3
    end

  (* ---- Bomb 9: InvalidLength (n <= 0) & InvalidAxis (out-of-range / duplicate) ---- *)

  fun testBomb9InvalidLenAndAxis () : bool =
    let
      val x2d = T.ones D.c128 [4, 4]
      val r1 = expectFft ("fft-n-0", isInvalidLen, fn () =>
        F.fftOpts {n = SOME 0, axis = ~1, norm = P.Backward, limits = limStrict} x2d)
      val r2 = expectFft ("fft-n-neg", isInvalidLen, fn () =>
        F.fftOpts {n = SOME ~3, axis = ~1, norm = P.Backward, limits = limStrict} x2d)
      val r3 = expectFft ("fft-axis-out-of-range", isInvalidAx, fn () =>
        F.fftOpts {n = NONE, axis = 3, norm = P.Backward, limits = limStrict} x2d)
      val r4 = expectFft ("fftn-duplicate-axes", isInvalidAx, fn () =>
        F.fftn {s = NONE, axes = SOME [0, 0], norm = P.Backward, limits = limStrict} x2d)
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3 andalso r4
    end

  (* ---- Bomb 10: NonFiniteInput (NaN / Inf) Rejections Across Spectral/NUFFT/DPSS ---- *)

  fun testBomb10NonFiniteInputs () : bool =
    let
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
      val xNan = T.fromList D.f64 ([8], [1.0, nan, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0])
      val xInf = T.fromList D.f64 ([8], [1.0, inf, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0])
      val magNan = T.fromList D.f64 ([5, 4], List.tabulate (20, fn i => if i = 3 then nan else 1.0))
      val sOpts : St.stft_opts = {
        nFft = 8, hopLength = 4, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = limStrict
      }
      val r1 = expectFft ("dpss-nan-nw", isNonFinite, fn () =>
        W.dpss {n = 16, nw = nan, kmax = 2, sym = W.Symmetric})
      val r2 = expectFft ("nufft-inf-coords", isNonFinite, fn () =>
        Nu.makePlan1d Nu.defaultConfig {x = xInf, n = 8})
      val r3 = expectFft ("griffinLim-nan-mag", isNonFinite, fn () =>
        St.griffinLim {stft = sOpts, nIter = 4, momentum = 0.9, seed = NONE, length = NONE, nolaTol = 1.0e~12} magNan)
      val r4 = expectFft ("lombScargle-nan-values", isNonFinite, fn () =>
        Sp.lombScargle Sp.defaultLombScargleOpts {
          times = T.fromList D.f64 ([8], List.tabulate (8, Real.fromInt)),
          values = xNan,
          freqs = T.fromList D.f64 ([2], [1.0, 2.0])
        })
      val r5 = expectFft ("welch-nan-detrend", isNonFinite, fn () =>
        Sp.welch {
          fs = 1.0, window = W.Hann, windowSym = W.Periodic,
          nperseg = SOME 4, noverlap = SOME 2, nfft = NONE,
          detrend = Sp.DetrendLinear, onesided = true,
          scaling = Sp.Density, average = Sp.AvgMean,
          ciAlpha = NONE, axis = ~1, limits = limStrict
        } xNan)
    in
      Runtime.collect ();
      r1 andalso r2 andalso r3 andalso r4 andalso r5
    end

  val stream1Info : string ref = ref ""
  val stream2Info : string ref = ref ""

  (* ---- Streaming Proof 1: >1,048,576-Sample PartitionedConv Against 4,096-Tap IR ---- *)

  fun testStream1PartitionedConv1MSamples () : bool =
    let
      val irLen = 4096
      val blockSize = 512
      val nBlocks = 2056 (* 2056 * 512 = 1,052,672 > 1,048,576 samples *)
      val totalSamples = nBlocks * blockSize
      (* Decaying geometric IR h[k] = 0.5 * (0.995)^k; sum_k h[k] has closed-form / local check *)
      val ir = T.tabulate D.f64 ([irLen], fn [k] =>
        let val rk = Real.fromInt k
        in Math.exp (~0.004 * rk) * Math.cos (0.15 * rk) * 0.01 end | _ => 0.0)
      fun sampleAt (idx : int) : real =
        let val r = Real.fromInt (idx mod 4096)
        in Math.sin (0.05 * r) + 0.4 * Math.cos (0.13 * r) end

      (* Spot-check reference via oaConvolve on two local segments of length 2 * irLen *)
      val segLen = 2 * irLen (* 8192 *)
      val segX0 = T.tabulate D.f64 ([segLen], fn [i] => sampleAt i | _ => 0.0)
      val ref0 = FC.oaConvolve FC.Full (segX0, ir)
      val startMid = (nBlocks div 2) * blockSize - irLen
      val segXMid = T.tabulate D.f64 ([segLen], fn [i] => sampleAt (startMid + i) | _ => 0.0)
      val refMid = FC.oaConvolve FC.Full (segXMid, ir)

      val st = FC.PartitionedConv.init {ir = ir, blockSize = blockSize, limits = E.defaultLimits}
      val maxErr = ref 0.0
      val peakLive = ref 0
      val blockArr = RealArray.array (blockSize, 0.0)

      fun step b =
        if b >= nBlocks then ()
        else
          let
            val base = b * blockSize
            fun fill i =
              if i >= blockSize then ()
              else (RealArray.update (blockArr, i, sampleAt (base + i)); fill (i + 1))
            val () = fill 0
            val blk = T.fromRealVector ([blockSize], RealArray.vector blockArr)
            val out = FC.PartitionedConv.processBlock st blk
            val () =
              if base + blockSize <= segLen then
                let
                  fun chk i =
                    if i >= blockSize then ()
                    else
                      let
                        val d = Real.abs (T.get (out, [i]) - T.get (ref0, [base + i]))
                      in
                        if d > !maxErr then maxErr := d else ();
                        chk (i + 1)
                      end
                in
                  chk 0
                end
              else if base >= startMid + irLen andalso base + blockSize <= startMid + segLen then
                let
                  val off = base - startMid
                  fun chk i =
                    if i >= blockSize then ()
                    else
                      let
                        val d = Real.abs (T.get (out, [i]) - T.get (refMid, [off + i]))
                      in
                        if d > !maxErr then maxErr := d else ();
                        chk (i + 1)
                      end
                in
                  chk 0
                end
              else ()
            val () =
              if b mod 256 = 0 then
                let val lv = sampleLiveBytes ()
                in if lv > !peakLive then peakLive := lv else () end
              else ()
          in
            step (b + 1)
          end
      val () = step 0
      val tail = FC.PartitionedConv.flush st
      val finalLive = sampleLiveBytes ()
      val () = if finalLive > !peakLive then peakLive := finalLive else ()
      val ok =
        totalSamples > 1048576
        andalso T.shape tail = [irLen - 1]
        andalso !maxErr < 1.0e~11
        andalso !peakLive < 8 * 1024 * 1024
    in
      stream1Info :=
        ("INFO fft-bomb-bound PartitionedConv: samples=" ^ Int.toString totalSamples
         ^ " maxErr=" ^ Real.toString (!maxErr)
         ^ " peakLive=" ^ fmtMiB (!peakLive) ^ " MiB\n");
      ok
    end

  (* ---- Streaming Proof 2: >1,048,576-Sample StftStream Analysis + Synthesis ---- *)

  fun testStream2Stft1MSamples () : bool =
    let
      val nFft = 512
      val hop = 128
      val chunkSize = 512
      val nChunks = 2056 (* 2056 * 512 = 1,052,672 > 1,048,576 samples *)
      val totalSamples = nChunks * chunkSize
      val sOpts : St.stft_opts = {
        nFft = nFft, hopLength = hop, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, padMode = St.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val iOpts : St.istft_opts = {
        nFft = nFft, hopLength = hop, winLength = NONE,
        window = W.Hann, windowSym = W.Periodic,
        center = true, onesided = true, length = NONE, nolaTol = 1.0e~12,
        limits = E.defaultLimits
      }
      fun sampleAt (idx : int) : real =
        let val r = Real.fromInt (idx mod 8192)
        in Math.cos (0.03 * r) + 0.6 * Math.sin (0.11 * r) end

      val ana = St.StftStream.initAnalyzer sOpts
      val syn = St.StftStream.initSynthesizer iOpts
      val chunkArr = RealArray.array (chunkSize, 0.0)
      val outCursor = ref 0
      val maxErr = ref 0.0
      val peakLive = ref 0

      fun checkEmitted (audio : T.f64) : unit =
        let
          val m = T.size audio
          val av = T.toRealVector audio
          val base = !outCursor
          fun lp i =
            if i >= m then ()
            else
              let
                val idx = base + i
              in
                if idx < totalSamples then
                  let val d = Real.abs (RealVector.sub (av, i) - sampleAt idx)
                  in if d > !maxErr then maxErr := d else () end
                else ();
                lp (i + 1)
              end
        in
          lp 0;
          outCursor := base + m
        end

      fun step c =
        if c >= nChunks then ()
        else
          let
            val base = c * chunkSize
            fun fill i =
              if i >= chunkSize then ()
              else (RealArray.update (chunkArr, i, sampleAt (base + i)); fill (i + 1))
            val () = fill 0
            val chunk = T.fromRealVector ([chunkSize], RealArray.vector chunkArr)
            val frames = St.StftStream.pushAnalyze ana chunk
            val audio = St.StftStream.pushSynthesize syn frames
            val () = checkEmitted audio
            val () =
              if c mod 256 = 0 then
                let val lv = sampleLiveBytes ()
                in if lv > !peakLive then peakLive := lv else () end
              else ()
          in
            step (c + 1)
          end
      val () = step 0
      val fTail = St.StftStream.flushAnalyze ana
      val () = checkEmitted (St.StftStream.pushSynthesize syn fTail)
      val () = checkEmitted (St.StftStream.flushSynthesize syn)
      val finalLive = sampleLiveBytes ()
      val () = if finalLive > !peakLive then peakLive := finalLive else ()
      val ok =
        totalSamples > 1048576
        andalso !outCursor >= totalSamples
        andalso !maxErr < 1.0e~13
        andalso !peakLive < 8 * 1024 * 1024
    in
      stream2Info :=
        ("INFO fft-bomb-bound StftStream: samples=" ^ Int.toString totalSamples
         ^ " emitted=" ^ Int.toString (!outCursor)
         ^ " maxErr=" ^ Real.toString (!maxErr)
         ^ " peakLive=" ^ fmtMiB (!peakLive) ^ " MiB\n");
      ok
    end

  fun run () : unit =
    let
      val liveStart = sampleLiveBytes ()
      val () = BombHarness.runSuite {
        suite = "fft-bomb-bound",
        checks = [
          ("fft-n-1e9-prealloc", testBomb1Fft1e9),
          ("fftn-65536x65536-overflow", testBomb2Fftn65536x65536),
          ("bluestein-maxPlanBytes", testBomb3BluesteinPlanBytes),
          ("nufft-tol-and-giant-grid", testBomb4NufftGridAndTol),
          ("stft-welch-invalid-hop-overlap", testBomb5StftWelchInvalidStep),
          ("stft-welch-maxSegments-flood", testBomb6SegmentFlood),
          ("wavelet-maxWaveletLevel-flood", testBomb7WaveletLevelBomb),
          ("ntt-singular-modulus", testBomb8NttSingularModulus),
          ("invalid-length-and-axis", testBomb9InvalidLenAndAxis),
          ("non-finite-input-rejections", testBomb10NonFiniteInputs),
          ("stream-partitioned-conv-1m-samples", testStream1PartitionedConv1MSamples),
          ("stream-stft-1m-samples", testStream2Stft1MSamples)
        ]
      }
      val liveEnd = sampleLiveBytes ()
    in
      print (!stream1Info ^ !stream2Info
             ^ "INFO fft-bomb-bound: liveStart=" ^ fmtMiB liveStart
             ^ " MiB liveEnd=" ^ fmtMiB liveEnd ^ " MiB\n")
    end
end

val () = FftBombBound.run ()
