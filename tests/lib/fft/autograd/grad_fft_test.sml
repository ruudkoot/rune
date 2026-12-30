(* libraries: test/unit collections random math/float tensor autograd fft *)
(* Black-box acceptance, 1st-order & 2nd-order conjugate-Wirtinger GradCheck
   tests for `GradFft` (`lib/fft/autograd`). *)
structure FftGradFftTests =
struct
  structure E = FftError
  structure A = Autograd
  structure GC = GradCheck
  structure GF = GradFft
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that

  fun wrapDiag (f : unit -> unit) () : unit =
    f ()
    handle E.FftError e => Expect.fail ("FftError: " ^ E.format e)
         | AutogradError.AutogradError e => Expect.fail ("AutogradError: " ^ AutogradError.format e)
         | TensorError.TensorError e => Expect.fail ("TensorError: " ^ TensorError.format e)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  val opts128 : GC.opts = {eps = 1.0e~6, rtol = 1.0e~4, atol = 1.0e~5, nondetTol = 1.0e~12}
  val opts64 : GC.opts = {eps = 1.0e~3, rtol = 1.0e~2, atol = 5.0e~3, nondetTol = 1.0e~5}
  val optsSec128 : GC.opts = {eps = 1.0e~4, rtol = 1.0e~3, atol = 1.0e~4, nondetTol = 1.0e~12}
  val optsSec64 : GC.opts = {eps = 5.0e~3, rtol = 3.0e~2, atol = 2.0e~2, nondetTol = 1.0e~4}

  fun detC128 (seed : Word64.word, shp : int list) : T.c128 =
    let
      val n = List.foldl op* 1 shp
      fun lp (i, rng, acc) =
        if i >= n then T.fromList D.c128 (shp, List.rev acc)
        else
          let
            val (u1, rng1) = Random.real rng
            val (u2, rng2) = Random.real rng1
          in
            lp (i + 1, rng2, C.rect (2.0 * u1 - 1.0, 2.0 * u2 - 1.0) :: acc)
          end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun detF64 (seed : Word64.word, shp : int list) : T.f64 =
    let
      val n = List.foldl op* 1 shp
      fun lp (i, rng, acc) =
        if i >= n then T.fromList D.f64 (shp, List.rev acc)
        else
          let val (u, rng') = Random.real rng
          in lp (i + 1, rng', (2.0 * u - 1.0) :: acc) end
    in
      lp (0, Random.fromSeed seed, [])
    end

  fun c128ToC64 (z : T.c128) : T.c64 =
    T.makeComplex64 (T.cast D.f32 (T.realPartC128 z), T.cast D.f32 (T.imagPartC128 z))

  (* Weighted non-isotropic real loss on complex variable:
     sum_k w_k * |z_k|^2 + Re(sum_k c_k * z_k) *)
  fun lossC128 (w : T.f64, c : T.c128) (z : A.c128) : A.f64 =
    let
      val s1 = A.sum {axes = NONE, keepdims = false} (A.mul (A.const w, A.absSqC128 z))
      val s2 = A.realPartC128 (A.sum {axes = NONE, keepdims = false} (A.mul (A.const c, z)))
    in
      A.add (s1, s2)
    end

  fun lossC64 (w : T.f32, c : T.c64) (z : A.c64) : A.f32 =
    let
      val s1 = A.sum {axes = NONE, keepdims = false} (A.mul (A.const w, A.absSqC64 z))
      val s2 = A.realPartC64 (A.sum {axes = NONE, keepdims = false} (A.mul (A.const c, z)))
    in
      A.add (s1, s2)
    end

  fun lossF64 (w : T.f64) (y : A.f64) : A.f64 =
    let
      val wy = A.mul (A.const w, y)
    in
      A.sum {axes = NONE, keepdims = false} (A.add (A.mul (wy, wy), wy))
    end

  fun lossF32 (w : T.f32) (y : A.f32) : A.f32 =
    let
      val wy = A.mul (A.const w, y)
    in
      A.sum {axes = NONE, keepdims = false} (A.add (A.mul (wy, wy), wy))
    end

  fun chk1stC128 (name : string, f : A.c128 -> A.f64, x : T.c128) : unit =
    let val res = GC.checkRealLoss opts128 (fn [v] => f v | _ => raise Fail "arity") [x]
    in check (name, #ok res andalso #maxAbsErr res <= 1.0e~4) end

  fun chk1stC64 (name : string, f : A.c64 -> A.f32, x : T.c64) : unit =
    let val res = GC.checkRealLoss opts64 (fn [v] => f v | _ => raise Fail "arity") [x]
    in check (name, #ok res andalso #maxAbsErr res <= 5.0e~2) end

  fun chk1stF64 (name : string, f : A.f64 -> A.f64, x : T.f64) : unit =
    let val res = GC.checkRealLoss opts128 (fn [v] => f v | _ => raise Fail "arity") [x]
    in check (name, #ok res andalso #maxAbsErr res <= 1.0e~4) end

  fun chk1stF32 (name : string, f : A.f32 -> A.f32, x : T.f32) : unit =
    let val res = GC.checkRealLoss opts64 (fn [v] => f v | _ => raise Fail "arity") [x]
    in check (name, #ok res andalso #maxAbsErr res <= 5.0e~2) end

  fun chk2nd (name : string, opts : GC.opts, f : 'a A.var -> 'b A.var, x : 'a T.t) : unit =
    let val res = GC.checkRealLossSecondOrder opts f x
    in check (name, #ok res) end

  (* ---- 1. C128 / C64 / RFFT / HFFT First-Order & Second-Order GradCheck ---- *)

  fun testDifferentiableFfts () =
    let
      val norms = [FftPlan.Backward, FftPlan.Ortho, FftPlan.Forward, FftPlan.Unnormalized]
      val xC128 = detC128 (0w101, [6])
      val w6 = T.fromList D.f64 ([6], [0.5, 1.2, 0.8, 1.5, 0.9, 1.1])
      val c6 = detC128 (0w102, [6])
      val xC128_2d = detC128 (0w103, [3, 4])
      val w34 = T.add (T.ones D.f64 [3, 4], T.mul (T.scalar D.f64 0.3, detF64 (0w104, [3, 4])))
      val c34 = detC128 (0w105, [3, 4])

      val () =
        List.app (fn nm =>
          let val o1 : Fft.opts1d = {n = NONE, axis = ~1, norm = nm, limits = E.defaultLimits}
          in
            chk1stC128 ("fftOpts", fn v => lossC128 (w6, c6) (GF.fftOpts o1 v), xC128);
            chk1stC128 ("ifftOpts", fn v => lossC128 (w6, c6) (GF.ifftOpts o1 v), xC128)
          end) norms

      val () = chk1stC128 ("fft2", fn v => lossC128 (w34, c34) (GF.fft2 v), xC128_2d)
      val () = chk1stC128 ("ifft2", fn v => lossC128 (w34, c34) (GF.ifft2 v), xC128_2d)
      val () = chk1stC128 ("fftn axes=[1,0]",
        fn v => lossC128 (w34, c34) (GF.fftn {s = NONE, axes = SOME [1, 0], norm = FftPlan.Ortho, limits = E.defaultLimits} v), xC128_2d)
      val () = chk1stC128 ("ifftn axes=[1,0]",
        fn v => lossC128 (w34, c34) (GF.ifftn {s = NONE, axes = SOME [1, 0], norm = FftPlan.Ortho, limits = E.defaultLimits} v), xC128_2d)

      (* C64 *)
      val xC64 = c128ToC64 xC128
      val w6_32 = T.cast D.f32 w6
      val c6_64 = c128ToC64 c6
      val () = chk1stC64 ("fftC64", fn v => lossC64 (w6_32, c6_64) (GF.fftC64 v), xC64)
      val () = chk1stC64 ("ifftC64", fn v => lossC64 (w6_32, c6_64) (GF.ifftC64 v), xC64)
      val () = chk1stC64 ("fftnC64",
        fn v => lossC64 (T.cast D.f32 w34, c128ToC64 c34)
                  (GF.fftnC64 {s = NONE, axes = SOME [0, 1], norm = FftPlan.Ortho, limits = E.defaultLimits} v),
        c128ToC64 xC128_2d)

      (* RFFT / IRFFT on BOTH even (n=6) and odd (n=5, 7) lengths across all 4 norms *)
      val xR6 = detF64 (0w201, [6])
      val wR4 = T.fromList D.f64 ([4], [0.6, 1.3, 0.9, 1.7])
      val cR4 = detC128 (0w202, [4])
      val xR5 = detF64 (0w203, [5])
      val wR3 = T.fromList D.f64 ([3], [0.7, 1.4, 1.1])
      val cR3 = detC128 (0w204, [3])
      val zSpec4 = detC128 (0w205, [4])
      val w5 = T.fromList D.f64 ([5], [0.8, 1.1, 0.5, 1.4, 0.9])

      val () =
        List.app (fn nm =>
          let val o1 : Fft.opts1d = {n = NONE, axis = ~1, norm = nm, limits = E.defaultLimits}
          in
            chk1stF64 ("rfft even n=6", fn v => lossC128 (wR4, cR4) (GF.rfftOpts o1 v), xR6);
            chk1stF64 ("rfft odd n=5", fn v => lossC128 (wR3, cR3) (GF.rfftOpts o1 v), xR5);
            chk1stC128 ("irfft even n=6",
              fn v => lossF64 w6 (GF.irfftOpts {n = SOME 6, axis = ~1, norm = nm, limits = E.defaultLimits} v), zSpec4);
            chk1stC128 ("irfft odd n=7",
              fn v => lossF64 (T.fromList D.f64 ([7], [0.5, 1.0, 1.5, 0.7, 1.2, 0.8, 1.3]))
                        (GF.irfftOpts {n = SOME 7, axis = ~1, norm = nm, limits = E.defaultLimits} v), zSpec4)
          end) norms

      (* rfft2 / irfft2 / rfftn / irfftn / hfft / ihfft *)
      val xR2d = detF64 (0w210, [3, 6])
      val wR2d = T.fromList D.f64 ([3, 4], List.tabulate (12, fn i => 0.5 + 0.1 * Real.fromInt i))
      val cR2d = detC128 (0w211, [3, 4])
      val () = chk1stF64 ("rfft2", fn v => lossC128 (wR2d, cR2d) (GF.rfft2 v), xR2d)
      val () = chk1stC128 ("irfft2",
        fn v => lossF64 w34 (GF.irfft2 (SOME (3, 4)) v), detC128 (0w212, [3, 3]))
      val () = chk1stF64 ("hfft / ihfft",
        fn v => lossF64 w6 (GF.hfft {n = SOME 6, axis = ~1, norm = FftPlan.Ortho, limits = E.defaultLimits}
                             (GF.ihfft {n = NONE, axis = ~1, norm = FftPlan.Ortho, limits = E.defaultLimits} v)),
        xR6)

      (* F32 <-> C64 RFFT / IRFFT / HFFT *)
      val () = chk1stF32 ("rfftF32", fn v => lossC64 (T.cast D.f32 wR4, c128ToC64 cR4) (GF.rfftF32 v), T.cast D.f32 xR6)
      val () = chk1stC64 ("irfftF32", fn v => lossF32 (T.cast D.f32 w5) (GF.irfftF32 (SOME 5) v), c128ToC64 cR3)
      val () = chk1stF32 ("ihfftF32 / hfftC64",
        fn v => lossF32 (T.cast D.f32 w6)
                  (GF.hfftC64 {n = SOME 6, axis = ~1, norm = FftPlan.Backward, limits = E.defaultLimits}
                     (GF.ihfftF32 {n = NONE, axis = ~1, norm = FftPlan.Backward, limits = E.defaultLimits} v)),
        T.cast D.f32 xR6)

      (* 2nd-order GradCheck on complex & real FFTs *)
      val () = chk2nd ("2nd-order fft C128", optsSec128, fn v => lossC128 (w6, c6) (GF.fft v), xC128)
      val () = chk2nd ("2nd-order ifft C128", optsSec128, fn v => lossC128 (w6, c6) (GF.ifft v), xC128)
      val () = chk2nd ("2nd-order fftC64", optsSec64, fn v => lossC64 (w6_32, c6_64) (GF.fftC64 v), xC64)
      val () = chk2nd ("2nd-order rfft even", optsSec128, fn v => lossC128 (wR4, cR4) (GF.rfft v), xR6)
      val () = chk2nd ("2nd-order rfft odd", optsSec128, fn v => lossC128 (wR3, cR3) (GF.rfft v), xR5)
      val () = chk2nd ("2nd-order irfft odd", optsSec128,
        fn v => lossF64 w5 (GF.irfft (SOME 5) v), detC128 (0w215, [3]))
    in
      ()
    end

  (* ---- 2. Differentiable DCT / DST, STFT / Mel, FFTConv & Wavelet ---- *)

  fun testDifferentiableDctStftConvWavelet () =
    let
      val kinds = [Dct.Type1, Dct.Type2, Dct.Type3, Dct.Type4]
      val x5 = detF64 (0w301, [5])
      val w5 = T.fromList D.f64 ([5], [0.7, 1.2, 0.9, 1.4, 0.6])
      val x2d = detF64 (0w302, [3, 4])
      val w2d = T.fromList D.f64 ([3, 4], List.tabulate (12, fn i => 0.4 + 0.1 * Real.fromInt i))

      val () =
        List.app (fn kd =>
          let val o1 : Dct.opts1d = {kind = kd, n = NONE, axis = ~1, norm = Dct.Ortho, limits = E.defaultLimits}
          in
            chk1stF64 ("dctOpts", fn v => lossF64 w5 (GF.dctOpts o1 v), x5);
            chk1stF64 ("idctOpts", fn v => lossF64 w5 (GF.idctOpts o1 v), x5);
            chk1stF64 ("dstOpts", fn v => lossF64 w5 (GF.dstOpts o1 v), x5);
            chk1stF64 ("idstOpts", fn v => lossF64 w5 (GF.idstOpts o1 v), x5)
          end) kinds

      val () = chk1stF64 ("dct2 / idct2", fn v => lossF64 w2d (GF.idct2 (GF.dct2 v)), x2d)
      val () = chk1stF64 ("dst2 / idst2", fn v => lossF64 w2d (GF.idst2 (GF.dst2 v)), x2d)
      val () = chk1stF32 ("dctF32", fn v => lossF32 (T.cast D.f32 w5) (GF.dctF32 v), T.cast D.f32 x5)
      val () = chk1stF32 ("dstF32", fn v => lossF32 (T.cast D.f32 w5) (GF.dstF32 v), T.cast D.f32 x5)

      (* STFT / ISTFT / Mel / LogMel *)
      val sOpts : Stft.stft_opts = {
        nFft = 8, hopLength = 4, winLength = NONE,
        window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic,
        center = true, padMode = Stft.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val iOpts : Stft.istft_opts = {
        nFft = 8, hopLength = 4, winLength = NONE,
        window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic,
        center = true, onesided = true, length = SOME 16, nolaTol = 1.0e~12,
        limits = E.defaultLimits
      }
      val xAudio = detF64 (0w310, [16])
      val stPrimal = Stft.stft sOpts xAudio
      val stShp = T.shape stPrimal
      val wSt = T.add (T.ones D.f64 stShp, T.mul (T.scalar D.f64 0.2, detF64 (0w311, stShp)))
      val cSt = detC128 (0w312, stShp)
      val () = chk1stF64 ("stft", fn v => lossC128 (wSt, cSt) (GF.stft sOpts v), xAudio)
      val () = chk1stC128 ("istft", fn v => lossF64 (T.ones D.f64 [16]) (GF.istft iOpts v), stPrimal)

      val melOpts : Stft.mel_spectrogram_opts = {
        stft = sOpts, fs = 1000.0, nMels = 4, fmin = 0.0, fmax = NONE,
        scale = Stft.Slaney, norm = Stft.MelNormSlaney, power = 2.0
      }
      val mPrimal = Stft.melSpectrogram melOpts xAudio
      val wMel = T.ones D.f64 (T.shape mPrimal)
      val () = chk1stF64 ("melSpectrogram", fn v => lossF64 wMel (GF.melSpectrogram melOpts v), xAudio)
      val () = chk1stF64 ("logMelSpectrogram",
        fn v => lossF64 wMel (GF.logMelSpectrogram {mel = melOpts, refVal = 1.0, amin = 1.0e~6, topDb = NONE} v),
        xAudio)

      (* fftConvolve wrt both signal and kernel *)
      val sig1 = detF64 (0w320, [7])
      val ker1 = detF64 (0w321, [4])
      val wConv = T.fromList D.f64 ([10], List.tabulate (10, fn i => 0.5 + 0.1 * Real.fromInt i))
      val resConvBoth = GC.checkRealLoss opts128
        (fn [a, b] => lossF64 wConv (GF.fftConvolve FftConv.Full (a, b)) | _ => raise Fail "arity")
        [sig1, ker1]
      val () = check ("fftConvolve Full wrt both signal & kernel", #ok resConvBoth)

      val img2 = detF64 (0w322, [4, 5])
      val ker2 = detF64 (0w323, [3, 2])
      val wConv2 = T.ones D.f64 [4, 5]
      val resConv2 = GC.checkRealLoss opts128
        (fn [a, b] => lossF64 wConv2 (GF.fftConvolve2d FftConv.Same (a, b)) | _ => raise Fail "arity")
        [img2, ker2]
      val () = check ("fftConvolve2d Same wrt both image & kernel", #ok resConv2)

      (* Wavelet DWT / IDWT / Wavedec / Waverec *)
      val xW = detF64 (0w330, [16])
      val wOpts1 = {wavelet = Wavelet.Db 2, mode = Wavelet.Symmetric, limits = E.defaultLimits}
      val wOptsM = {wavelet = Wavelet.Haar, mode = Wavelet.Periodic, level = SOME 2, limits = E.defaultLimits}
      val wOptsMr = {wavelet = Wavelet.Haar, mode = Wavelet.Periodic, limits = E.defaultLimits}
      val () = chk1stF64 ("dwt / idwt",
        fn v =>
          let val {cA, cD} = GF.dwt wOpts1 v
              val rec1 = GF.idwt wOpts1 {cA = SOME cA, cD = SOME cD}
          in A.add (lossF64 (T.ones D.f64 [16]) rec1,
                    A.mul (A.const (T.scalar D.f64 0.2), A.sum {axes = NONE, keepdims = false} (A.mul (cA, cA)))) end,
        xW)
      val () = chk1stF64 ("wavedec / waverec",
        fn v =>
          let val cs = GF.wavedec wOptsM v
              val recM = GF.waverec wOptsMr cs
          in lossF64 (T.ones D.f64 [16]) recM end,
        xW)

      (* 2nd-order checks on DCT, STFT (including Constant c padding), fftConvolve, Wavelet *)
      val () = chk2nd ("2nd-order dct", optsSec128, fn v => lossF64 w5 (GF.dct v), x5)
      val () = chk2nd ("2nd-order stft", optsSec128, fn v => lossC128 (wSt, cSt) (GF.stft sOpts v), xAudio)
      val sOptsConst : Stft.stft_opts = {
        nFft = 8, hopLength = 4, winLength = NONE,
        window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic,
        center = true, padMode = Stft.Constant 3.5, onesided = true,
        limits = E.defaultLimits
      }
      val () = chk1stF64 ("stft Constant 3.5 padding",
        fn v => lossC128 (wSt, cSt) (GF.stft sOptsConst v), xAudio)
      val () = chk2nd ("2nd-order stft Constant 3.5 padding", optsSec128,
        fn v => lossC128 (wSt, cSt) (GF.stft sOptsConst v), xAudio)
      val () = chk2nd ("2nd-order fftConvolve", optsSec128,
        fn v => lossF64 wConv (GF.fftConvolve FftConv.Full (v, A.const ker1)), sig1)
      val () = chk2nd ("2nd-order wavedec", optsSec128,
        fn v => lossF64 (T.ones D.f64 [16]) (GF.waverec wOptsMr (GF.wavedec wOptsM v)), xW)
      val tightLim : E.limits = {
        maxElements = IntInf.fromInt 10,
        maxPlanBytes = IntInf.fromInt 1024,
        maxRank = 2,
        maxNufftGrid = IntInf.fromInt 16,
        maxSegments = 4,
        maxWaveletLevel = 2
      }
      val () =
        Expect.raises ("GradFft.wavedec enforces maxElements without redundant Wavelet.wavedec",
          fn E.FftError {code = E.LimitExceeded, ...} => true | _ => false,
          fn () => GF.wavedec {wavelet = Wavelet.Haar, mode = Wavelet.Periodic,
                               level = SOME 2, limits = tightLim} (A.const xW))
    in
      ()
    end

  val tests =
    Test.describe "fft/autograd"
      [Test.it "differentiable-ffts-1st-and-2nd-order" (wrapDiag testDifferentiableFfts),
       Test.it "differentiable-dct-stft-conv-wavelet" (wrapDiag testDifferentiableDctStftConvWavelet)]
end

structure FftGradFftTestsMain =
  Main (struct val name = "fft/autograd" val tests = FftGradFftTests.tests end)
val () = FftGradFftTestsMain.main ()
