(* libraries: test/unit collections pretty random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `Wavelet`,
   `FftPretty`, and `FftRepl`. *)
structure FftWaveletPrettyTests =
struct
  structure E = FftError
  structure Wv = Wavelet
  structure Fp = FftPretty
  structure Fr = FftRepl
  structure P = FftPlan
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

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

  (* ---- 1. Wavelet Filter Banks, Border Modes, 1D/2D DWT, SWT & Packets ---- *)

  fun testWaveletDwtSwtAndPackets () =
    let
      val biorPairs = [
        (1, 1), (1, 3), (1, 5),
        (2, 2), (2, 4), (2, 6), (2, 8),
        (3, 1), (3, 3), (3, 5), (3, 7), (3, 9),
        (4, 4), (5, 5), (6, 8)
      ]
      val families =
        [Wv.Haar, Wv.Db 1, Wv.Db 4, Wv.Db 10, Wv.Db 20,
         Wv.Sym 2, Wv.Sym 4, Wv.Sym 8, Wv.Sym 20,
         Wv.Coif 1, Wv.Coif 3, Wv.Coif 5,
         Wv.Dmey]
        @ List.map Wv.Bior biorPairs
        @ List.map Wv.Rbio biorPairs
      val customHaar = Wv.CustomBank {
        name = "myhaar",
        decLo = #decLo (Wv.filters Wv.Haar),
        decHi = #decHi (Wv.filters Wv.Haar),
        recLo = #recLo (Wv.filters Wv.Haar),
        recHi = #recHi (Wv.filters Wv.Haar)
      }
      val allFamilies = families @ [customHaar]
      val borderModes = [
        Wv.Zero, Wv.Constant, Wv.Symmetric, Wv.Reflect,
        Wv.Periodic, Wv.Periodization, Wv.Smooth
      ]

      val x1 = T.fromList D.f64 ([64], deterministicF64 (0w1101, 64))
      val xOdd = T.fromList D.f64 ([65], deterministicF64 (0w1102, 65))

      (* Single-level DWT/IDWT PR across all families (with Symmetric) & all 7 border modes (with Db 4) *)
      val famPrOk =
        List.all (fn fam =>
          let
            val bank = Wv.filters fam
            val flen = Wv.filterLength fam
            val {cA, cD} = Wv.dwt {wavelet = fam, mode = Wv.Symmetric, limits = E.defaultLimits} x1
            val rec1 = Wv.idwt {wavelet = fam, mode = Wv.Symmetric, limits = E.defaultLimits} {cA = SOME cA, cD = SOME cD}
            val tol = case fam of Wv.Dmey => 1.0e~2 | _ => 1.0e~9
          in
            Vector.length (#decLo bank) = flen
            andalso T.allClose {rtol = tol, atol = tol, equalNan = false} (rec1, x1)
          end) allFamilies

      val modePrOk =
        List.all (fn md =>
          let
            val {cA, cD} = Wv.dwt {wavelet = Wv.Db 4, mode = md, limits = E.defaultLimits} x1
            val rec1 = Wv.idwt {wavelet = Wv.Db 4, mode = md, limits = E.defaultLimits} {cA = SOME cA, cD = SOME cD}
            val coeffs = Wv.wavedec {wavelet = Wv.Db 4, mode = md, level = SOME 3, limits = E.defaultLimits} x1
            val recM = Wv.waverec {wavelet = Wv.Db 4, mode = md, limits = E.defaultLimits} coeffs
            (* Odd-length periodization requires slicing back to original length 65 *)
            val cOdd = Wv.dwt {wavelet = Wv.Db 4, mode = md, limits = E.defaultLimits} xOdd
            val rOdd = Wv.idwt {wavelet = Wv.Db 4, mode = md, limits = E.defaultLimits}
                         {cA = SOME (#cA cOdd), cD = SOME (#cD cOdd)}
            val rOddTrim = T.slice (rOdd, [T.Range {start = SOME 0, stop = SOME 65, step = NONE}])
          in
            T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (rec1, x1)
            andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (recM, x1)
            andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (rOddTrim, xOdd)
          end) borderModes

      (* upcoef linearity: upcoef(Approx, cA) + upcoef(Detail, cD) matches idwt interior *)
      val {cA = cA1, cD = cD1} = Wv.dwt {wavelet = Wv.Haar, mode = Wv.Periodic, limits = E.defaultLimits} x1
      val upA = Wv.upcoef {part = Wv.Approx, wavelet = Wv.Haar, level = 1, take = SOME 64, limits = E.defaultLimits} cA1
      val upD = Wv.upcoef {part = Wv.Detail, wavelet = Wv.Haar, level = 1, take = SOME 64, limits = E.defaultLimits} cD1
      val upSum = T.add (upA, upD)

      (* 1D SWT / ISWT *)
      val swtC = Wv.swt {wavelet = Wv.Sym 4, level = SOME 3, startLevel = 0, limits = E.defaultLimits} x1
      val swtRec = Wv.iswt {wavelet = Wv.Sym 4, limits = E.defaultLimits} swtC

      (* Wavelet Packets: wpdec, wprec, wpNode, wpPaths, wpBestBasis, wpReconstructFrom *)
      val wpt = Wv.wpdec {wavelet = Wv.Db 2, mode = Wv.Symmetric, maxLevel = SOME 3, limits = E.defaultLimits} x1
      val wptRec = Wv.wprec wpt
      val paths3 = Wv.wpPaths wpt 3
      val bestSh = Wv.wpBestBasis wpt Wv.ShannonEntropy
      val bestLg = Wv.wpBestBasis wpt Wv.LogEnergyEntropy
      val bestTh = Wv.wpBestBasis wpt (Wv.ThresholdEntropy 0.1)
      val bestNp = Wv.wpBestBasis wpt (Wv.NormEntropy 1.5)
      val leafOv = List.map (fn p => (p, Wv.wpNode wpt p)) bestSh
      val wptBestRec = Wv.wpReconstructFrom wpt leafOv

      (* 2D DWT / WAVEDEC / SWT *)
      val img = T.fromList D.f64 ([32, 32], deterministicF64 (0w1103, 1024))
      val d2 = Wv.dwt2 {wavelet = Wv.Bior (4, 4), mode = Wv.Symmetric, limits = E.defaultLimits} img
      val imgRec1 = Wv.idwt2 {wavelet = Wv.Bior (4, 4), mode = Wv.Symmetric, limits = E.defaultLimits}
                      {cA = SOME (#cA d2), cH = SOME (#cH d2), cV = SOME (#cV d2), cD = SOME (#cD d2)}
      val dec2 = Wv.wavedec2 {wavelet = Wv.Db 4, mode = Wv.Reflect, level = SOME 2, limits = E.defaultLimits} img
      val imgRecM = Wv.waverec2 {wavelet = Wv.Db 4, mode = Wv.Reflect, limits = E.defaultLimits} dec2
      val swt2C = Wv.swt2 {wavelet = Wv.Haar, level = SOME 2, startLevel = 0, limits = E.defaultLimits} img
      val imgSwtRec = Wv.iswt2 {wavelet = Wv.Haar, limits = E.defaultLimits} swt2C
    in
      check ("Wavelet 1D DWT/IDWT PR across Haar/Db1..20/Sym2..20/Coif1..5/Bior*/Rbio*/Dmey/Custom", famPrOk);
      check ("Wavelet 1D DWT/wavedec PR across all 7 border modes", modePrOk);
      check ("Wavelet upcoef & maxLevel",
        Wv.dwtMaxLevel {dataLen = 100, wavelet = Wv.Db 4} = 3
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (upSum, x1));
      check ("Wavelet 1D SWT / ISWT PR",
        List.length swtC = 3
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (swtRec, x1));
      check ("Wavelet Packet wpdec/wprec/wpBestBasis/wpReconstructFrom",
        Wv.wpLevel wpt = 3
        andalso List.length paths3 = 8
        andalso not (List.null bestLg) andalso not (List.null bestTh) andalso not (List.null bestNp)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (wptRec, x1)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (wptBestRec, x1));
      check ("Wavelet 2D dwt2/wavedec2/swt2 PR",
        T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (imgRec1, img)
        andalso T.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (imgRecM, img)
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (imgSwtRec, img));
      expectFftErr ("Unsupported Db 99 raises UnsupportedWavelet", E.UnsupportedWavelet,
        fn () => Wv.filters (Wv.Db 99))
    end

  (* ---- 2. Wavelet Denoising & FFT-Accelerated CWT / COI ---- *)

  fun testWaveletDenoiseAndCwt () =
    let
      val n = 256
      val clean1 = T.tabulate D.f64 ([n], fn [i] =>
        let val t = Real.fromInt i / Real.fromInt n
        in Math.sin (twoPi * 3.0 * t) + 0.5 * Math.cos (twoPi * 7.0 * t) end | _ => 0.0)
      val noise1 = T.mul (T.scalar D.f64 0.25, T.fromList D.f64 ([n], deterministicF64 (0w1201, n)))
      val noisy1 = T.add (clean1, noise1)
      val rules = [Wv.VisuShrink, Wv.BayesShrink, Wv.SureShrink, Wv.FixedThreshold 0.15]
      fun mse (a, b) =
        let val d = T.sub (a, b)
        in T.get (T.mean {axes = NONE, keepdims = false} (T.mul (d, d)), []) end
      val mseNoisy1 = mse (noisy1, clean1)
      val den1Ok =
        List.all (fn rule =>
          let
            val dn = Wv.denoise1d {
              wavelet = Wv.Sym 6, mode = Wv.Symmetric, level = SOME 3,
              rule = rule, threshMode = Wv.Soft, limits = E.defaultLimits
            } noisy1
          in
            T.shape dn = [n] andalso mse (dn, clean1) < mseNoisy1
          end) rules

      val clean2 = T.tabulate D.f64 ([32, 32], fn [r, c] =>
        Math.sin (twoPi * Real.fromInt r / 32.0) * Math.cos (twoPi * Real.fromInt c / 32.0) | _ => 0.0)
      val noise2 = T.mul (T.scalar D.f64 0.1, T.fromList D.f64 ([32, 32], deterministicF64 (0w1202, 1024)))
      val noisy2 = T.add (clean2, noise2)
      val dn2 = Wv.denoise2d {
        wavelet = Wv.Sym 4, mode = Wv.Symmetric, level = SOME 2,
        rule = Wv.BayesShrink, threshMode = Wv.Soft, limits = E.defaultLimits
      } noisy2

      (* Threshold Soft / Hard *)
      val thIn = T.fromList D.f64 ([4], [~2.5, ~0.5, 0.5, 2.5])
      val thSoft = Wv.threshold Wv.Soft 1.0 thIn
      val thHard = Wv.threshold Wv.Hard 1.0 thIn

      (* CWT across all 6 wavelets + scaleToFrequency + COI *)
      val dt = 0.01 (* fs = 100 Hz *)
      val scales = T.fromList D.f64 ([8], [2.0, 4.0, 6.0, 8.0, 12.0, 16.0, 24.0, 32.0])
      val toneCwt = T.tabulate D.f64 ([256], fn [i] =>
        Math.cos (twoPi * 12.5 * Real.fromInt i * dt) | _ => 0.0)
      val cwtFams = [
        Wv.Morlet 6.0,
        Wv.ComplexMorlet {bw = 1.5, centerFreq = 1.0},
        Wv.Ricker,
        Wv.Paul 4,
        Wv.Dog 2,
        Wv.Shannon {bw = 1.0, centerFreq = 1.5}
      ]
      val cwtOk =
        List.all (fn cw =>
          let
            val {coeffs, frequencies, coi} = Wv.cwt {wavelet = cw, scales = scales, dt = dt, limits = E.defaultLimits} toneCwt
            val freqs2 = Wv.scaleToFrequency {wavelet = cw, scales = scales, dt = dt}
            val coi2 = Wv.coi {wavelet = cw, n = 256, dt = dt}
          in
            T.shape coeffs = [8, 256]
            andalso T.shape frequencies = [8]
            andalso T.shape coi = [256]
            andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (frequencies, freqs2)
            andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (coi, coi2)
          end) cwtFams
      (* ComplexMorlet centerFreq=1.0 -> f = 1.0 / (scale * dt); at scale=8.0, dt=0.01 -> 12.5 Hz (index 3) *)
      val {coeffs = cMor, ...} = Wv.cwt {
        wavelet = Wv.ComplexMorlet {bw = 1.5, centerFreq = 1.0},
        scales = scales, dt = dt, limits = E.defaultLimits
      } toneCwt
      val peakAtScale8 = C.abs (T.get (cMor, [3, 128]))
      val offAtScale2 = C.abs (T.get (cMor, [0, 128]))
    in
      check ("threshold Soft & Hard",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (thSoft, T.fromList D.f64 ([4], [~1.5, 0.0, 0.0, 1.5]))
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (thHard, T.fromList D.f64 ([4], [~2.5, 0.0, 0.0, 2.5])));
      check ("denoise1d (Visu/Bayes/Sure/Fixed) & denoise2d reduce MSE",
        den1Ok andalso mse (dn2, clean2) < mse (noisy2, clean2));
      check ("CWT across all 6 wavelets, scaleToFrequency, COI & tone localization",
        cwtOk andalso peakAtScale8 > 3.0 * offAtScale2)
    end

  (* ---- 3. FftPretty & FftRepl Formatters ---- *)

  fun testPrettyAndRepl () =
    let
      val cPlan = P.planC128 24
      val rPlan = P.planRfft 16
      val cztPl = Harmonic.cztPlan {n = 8, m = SOME 4, w = NONE, a = C.one, limits = E.defaultLimits}
      val nu1 = Nufft.makePlan1d Nufft.defaultConfig {x = T.fromList D.f64 ([4], [0.0, 1.0, ~1.0, 2.0]), n = 8}
      val nu2 = Nufft.makePlan2d Nufft.defaultConfig {
        x = T.fromList D.f64 ([3], [0.0, 1.0, ~1.0]),
        y = T.fromList D.f64 ([3], [0.5, ~0.5, 1.0]),
        nx = 4, ny = 4
      }
      val nu3 = Nufft.makePlan3d Nufft.defaultConfig {
        x = T.fromList D.f64 ([2], [0.0, 1.0]),
        y = T.fromList D.f64 ([2], [0.0, 1.0]),
        z = T.fromList D.f64 ([2], [0.0, 1.0]),
        nx = 4, ny = 4, nz = 4
      }
      val wpT = Wv.wpdec {wavelet = Wv.Haar, mode = Wv.Periodic, maxLevel = SOME 2, limits = E.defaultLimits}
                  (T.ones D.f64 [8])
      val pConv = FftConv.PartitionedConv.init {ir = T.ones D.f64 [4], blockSize = 8, limits = E.defaultLimits}
      val sAna = Stft.StftStream.initAnalyzer Stft.defaultStftOpts
      val sSyn = Stft.StftStream.initSynthesizer Stft.defaultIstftOpts

      val wmHann = Fp.computeWindowMetrics {kind = SpectralWindow.Hann, n = 16, sym = SpectralWindow.Periodic, noverlap = SOME 8}
      val wmBox = Fp.computeWindowMetrics {kind = SpectralWindow.Boxcar, n = 16, sym = SpectralWindow.Periodic, noverlap = SOME 8}
      val wmCmp = Fp.formatWindowComparison [wmHann, wmBox]

      val pkFreqs = T.fromList D.f64 ([5], [0.0, 100.0, 200.0, 300.0, 400.0])
      val pkSpec = T.fromList D.f64 ([5], [0.1, 4.0, 0.2, 2.0, 0.1])
      val peaks = Fp.extractPeaks {freqs = pkFreqs, spectrum = pkSpec, isPower = false, maxPeaks = 5, minDb = NONE}
      val pkTable = Fp.formatSpectrumPeaks {freqs = pkFreqs, spectrum = pkSpec, isPower = false, maxPeaks = 2, minDb = NONE}

      (* FftRepl pretty hooks at depth=0 and depth=1 *)
      val origReplOpts = Fr.getPrintOptions ()
      val () = Fr.setPrintOptions {precision = 3, maxRows = 10, lineWidth = 80, unicode = false}
      val pDepth0 = Fr.prettyC128Plan 0 () cPlan
      val pDepth1 = Fr.prettyC128Plan 1 () cPlan
      val pRfft1 = Fr.prettyRfftPlan 1 () rPlan
      val pWp1 = Fr.prettyWpTree 1 () wpT
      val pPc1 = Fr.prettyPartitionedConv 1 () pConv
      val pAna1 = Fr.prettyStftAnalyzer 1 () sAna
      val pSyn1 = Fr.prettyStftSynthesizer 1 () sSyn
      val pNu1 = Fr.prettyNufftPlan1d 1 () nu1
      val pNu2 = Fr.prettyNufftPlan2d 1 () nu2
      val pNu3 = Fr.prettyNufftPlan3d 1 () nu3
      val pCzt1 = Fr.prettyCztPlan 1 () cztPl
      val () = Fr.installPrinters ()
      val () = Fr.setPrintOptions origReplOpts

      fun isDots (Compiler.PrettyBlock (_, _, _, [Compiler.PrettyString "..."])) = true
        | isDots _ = false
      fun nonEmptyPretty (Compiler.PrettyBlock (_, _, _, xs)) = not (List.null xs)
        | nonEmptyPretty _ = true
    in
      check ("FftPretty label & descriptor formatters",
        Fp.algorithmToString P.SplitRadix = "SplitRadix"
        andalso Fp.normToString P.Ortho = "Ortho"
        andalso Fp.windowKindToString (SpectralWindow.GeneralGaussian {p = 2.0, sigma = 3.0}) <> ""
        andalso Fp.windowKindToString SpectralWindow.Povey = "Povey"
        andalso Fp.symmetryToString SpectralWindow.Periodic = "Periodic"
        andalso Fp.waveletFamilyToString (Wv.Db 4) = "db4"
        andalso Fp.borderModeToString Wv.Symmetric = "Symmetric"
        andalso String.isSubstring "n=24" (Fp.formatC128Plan cPlan)
        andalso String.isSubstring "n=16" (Fp.formatRfftPlan rPlan)
        andalso String.isSubstring "LimitExceeded" (Fp.formatErrorCode E.LimitExceeded)
        andalso String.isSubstring "maxRank=" (Fp.formatLimits E.defaultLimits)
        andalso String.isSubstring "pure-sml" (Fp.formatBackend FftBackend.pureBackend)
        andalso String.isSubstring "n=8" (Fp.formatCztPlan cztPl)
        andalso String.isSubstring "NufftPlan1D" (Fp.formatNufftPlan1d nu1)
        andalso String.isSubstring "NufftPlan2D" (Fp.formatNufftPlan2d nu2)
        andalso String.isSubstring "NufftPlan3D" (Fp.formatNufftPlan3d nu3)
        andalso String.isSubstring "taps=8" (Fp.formatWaveletFamily (Wv.Db 4))
        andalso String.isSubstring "WaveletPacketTree" (Fp.formatWpTree wpT)
        andalso String.isSubstring "PartitionedConv" (Fp.formatPartitionedConv pConv)
        andalso String.isSubstring "StftStream.analyzer" (Fp.formatStftAnalyzer sAna)
        andalso String.isSubstring "StftStream.synthesizer" (Fp.formatStftSynthesizer sSyn));
      check ("FftPretty window metrics, comparison & peak extraction",
        #cola wmHann = SOME true andalso #nola wmHann = SOME true
        andalso String.isSubstring "Hann" wmCmp andalso String.isSubstring "Boxcar" wmCmp
        andalso List.length peaks = 2
        andalso #bin (List.nth (peaks, 0)) = 1
        andalso #bin (List.nth (peaks, 1)) = 3
        andalso String.isSubstring "100.0000" pkTable);
      check ("FftRepl Compiler.pretty hooks at depth 0 and 1",
        isDots pDepth0
        andalso List.all nonEmptyPretty [pDepth1, pRfft1, pWp1, pPc1, pAna1, pSyn1, pNu1, pNu2, pNu3, pCzt1])
    end

  fun testAuditRegressions () =
    let
      (* 1. Wavelet.cwt Dog(1) and Dog(3) sign parity vs exact time-domain impulse response *)
      val n = 256
      val t0 = 128
      val s = 8.0
      val impulse = T.tabulate D.f64 ([n], fn [i] => if i = t0 then 1.0 else 0.0 | _ => 0.0)
      val scales = T.fromList D.f64 ([1], [s])
      val {coeffs = cDog1, ...} = Wv.cwt {wavelet = Wv.Dog 1, scales = scales, dt = 1.0, limits = E.defaultLimits} impulse
      val {coeffs = cDog3, ...} = Wv.cwt {wavelet = Wv.Dog 3, scales = scales, dt = 1.0, limits = E.defaultLimits} impulse
      val sqrtS = Math.sqrt s
      val norm1 = Math.sqrt (0.5 * Math.sqrt Math.pi) * sqrtS
      val norm3 = Math.sqrt (1.875 * Math.sqrt Math.pi) * sqrtS
      val dog1Err =
        List.foldl Real.max 0.0
          (List.tabulate (n, fn i =>
            let
              val eta = Real.fromInt (t0 - i) / s
              val expected = (~eta * Math.exp (~0.5 * eta * eta)) / norm1
              val got = #re (T.get (cDog1, [0, i]))
            in
              Real.abs (got - expected)
            end))
      val dog3Err =
        List.foldl Real.max 0.0
          (List.tabulate (n, fn i =>
            let
              val eta = Real.fromInt (t0 - i) / s
              val expected = ((3.0 * eta - eta * eta * eta) * Math.exp (~0.5 * eta * eta)) / norm3
              val got = #re (T.get (cDog3, [0, i]))
            in
              Real.abs (got - expected)
            end))

      (* 2. FftPretty.extractPeaks dbFromMag avoids premature squaring underflow at 1e-200 *)
      val tinyFreqs = T.fromList D.f64 ([3], [10.0, 20.0, 30.0])
      val tinySpec = T.fromList D.f64 ([3], [1.0e~210, 1.0e~200, 1.0e~210])
      val tinyPeaks = Fp.extractPeaks {
        freqs = tinyFreqs, spectrum = tinySpec, isPower = false, maxPeaks = 3, minDb = NONE
      }
      val tinyDbOk =
        List.length tinyPeaks = 1
        andalso #bin (List.hd tinyPeaks) = 1
        andalso approx (1.0e~9, #powerDb (List.hd tinyPeaks), ~4000.0)
    in
      check ("Wavelet.cwt Dog(1) impulse response matches exact time-domain sign", dog1Err < 1.0e~12);
      check ("Wavelet.cwt Dog(3) impulse response matches exact time-domain sign", dog3Err < 1.0e~12);
      expectFftErr ("Wavelet.coi enforces defaultLimits on huge n", E.LimitExceeded,
        fn () => Wv.coi {wavelet = Wv.Morlet 6.0, n = 200000000, dt = 0.01});
      check ("FftPretty.extractPeaks dbFromMag exact at 1e-200 (-4000 dB)", tinyDbOk)
    end

  val tests =
    Test.describe "fft/wavelet-pretty"
      [Test.it "wavelet-families-modes-1d-2d-swt-packets" (wrapDiag testWaveletDwtSwtAndPackets),
       Test.it "wavelet-denoise-and-cwt-coi" (wrapDiag testWaveletDenoiseAndCwt),
       Test.it "fft-pretty-and-repl-hooks" (wrapDiag testPrettyAndRepl),
       Test.it "audit-regressions" (wrapDiag testAuditRegressions)]
end

structure FftWaveletPrettyTestsMain =
  Main (struct val name = "fft/wavelet-pretty" val tests = FftWaveletPrettyTests.tests end)
val () = FftWaveletPrettyTestsMain.main ()
