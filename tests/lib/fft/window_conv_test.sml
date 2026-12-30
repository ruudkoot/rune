(* libraries: test/unit collections random math/float tensor *)
(* Black-box acceptance and mathematical identity tests for `SpectralWindow`
   and `FftConv`. *)
structure FftWindowConvTests =
struct
  structure E = FftError
  structure W = SpectralWindow
  structure FC = FftConv
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

  fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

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

  fun deterministicC128 (seed : Word64.word, n : int) : C.t list =
    let
      fun lp (i, rng, acc) =
        if i >= n then List.rev acc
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

  (* ---- 1. SpectralWindow: All 29 Windows, DPSS, Metrics & COLA/NOLA ---- *)

  fun testSpectralWindows () =
    let
      val n = 16
      val customVec = T.tabulate D.f64 ([n], fn [i] => 0.5 + 0.5 * Real.fromInt i / Real.fromInt (n - 1) | _ => 1.0)
      val allKinds = [
        W.Boxcar, W.Triangular, W.Bartlett, W.Hann, W.Povey, W.Hamming,
        W.Blackman, W.BlackmanHarris, W.Nuttall, W.FlatTop,
        W.BartlettHann, W.Bohman, W.Parzen, W.Cosine,
        W.Tukey 0.5, W.Kaiser 8.0, W.Gaussian 3.0,
        W.GeneralGaussian {p = 1.5, sigma = 4.0},
        W.GeneralHamming 0.6,
        W.GeneralCosine [0.5, 0.5],
        W.DolphChebyshev 60.0,
        W.Lanczos,
        W.Exponential {center = NONE, tau = 4.0},
        W.Taylor {nbar = 4, sll = 30.0, norm = true},
        W.PlancksTaper 0.2,
        W.Sine,
        W.Kbd 6.0,
        W.Vorbis,
        W.Custom customVec
      ]
      val all28Ok =
        List.all (fn kind =>
          let
            val syms =
              case kind of
                W.Kbd _ => [W.Symmetric]
              | _ => [W.Periodic, W.Symmetric]
          in
            List.all (fn sym =>
              let
                val w = W.window (kind, n, sym)
                val xs = T.toList w
                val symOk =
                  case (sym, kind) of
                    (W.Symmetric, W.Custom _) => true
                  | (W.Symmetric, _) =>
                      let val v = Vector.fromList xs
                      in List.all (fn i => approx (1.0e~12, Vector.sub (v, i), Vector.sub (v, n - 1 - i)))
                           (List.tabulate (n div 2, fn i => i))
                      end
                  | _ => true
              in
                T.shape w = [n]
                andalso List.all Real.isFinite xs
                andalso symOk
              end) syms
          end) allKinds

      (* Known analytical values & Princen-Bradley identity *)
      val wHann = W.window (W.Hann, 32, W.Periodic)
      val wPoveyPer = W.window (W.Povey, 32, W.Periodic)
      val wPoveySym = W.window (W.Povey, 32, W.Symmetric)
      val wHannSym = W.window (W.Hann, 32, W.Symmetric)
      val poveyPerOk =
        List.all (fn i =>
          let
            val h = T.get (wHann, [i])
            val expected = if h <= 0.0 then 0.0 else Math.pow (h, 0.85)
          in
            approx (1.0e~13, T.get (wPoveyPer, [i]), expected)
          end) (List.tabulate (32, fn i => i))
        andalso approx (1.0e~13, T.get (wPoveyPer, [0]), 0.0)
        andalso approx (1.0e~13, T.get (wPoveyPer, [16]), 1.0)
      val poveySymOk =
        List.all (fn i =>
          let
            val h = T.get (wHannSym, [i])
            val expected = if h <= 0.0 then 0.0 else Math.pow (h, 0.85)
          in
            approx (1.0e~13, T.get (wPoveySym, [i]), expected)
          end) (List.tabulate (32, fn i => i))
        andalso approx (1.0e~13, T.get (wPoveySym, [0]), 0.0)
        andalso approx (1.0e~13, T.get (wPoveySym, [31]), 0.0)
      val wBox = W.window (W.Boxcar, 100, W.Periodic)
      val wSine = W.window (W.Sine, 32, W.Symmetric)
      val wKbd = W.window (W.Kbd 5.0, 32, W.Symmetric)
      val wVorbis = W.window (W.Vorbis, 32, W.Symmetric)
      fun princenBradleyOk (w : T.f64) =
        let val m = 16
        in List.all (fn i =>
             let
               val a = T.get (w, [i])
               val b = T.get (w, [i + m])
             in
               approx (1.0e~13, a * a + b * b, 1.0)
             end) (List.tabulate (m, fn i => i))
        end

      (* DPSS Slepian tapers: V V^T = I_kmax & strictly decreasing concentration ratios *)
      val {tapers, ratios} = W.dpss {n = 32, nw = 3.5, kmax = 4, sym = W.Symmetric}
      val gram = Blas.matmul (tapers, T.transpose2d tapers)
      val eye4 = T.eye D.f64 {rows = 4, cols = 4, k = 0}
      val rList = T.toList ratios
      val ratiosOk =
        T.shape ratios = [4]
        andalso List.all (fn r => r > 0.0 andalso r < 1.0) rList
        andalso List.nth (rList, 0) > List.nth (rList, 1)
        andalso List.nth (rList, 1) > List.nth (rList, 2)
        andalso List.nth (rList, 2) > List.nth (rList, 3)

      (* COLA & NOLA checks *)
      val colaHann50 = W.checkCola {window = wHann, nperseg = 32, noverlap = 16, tol = 1.0e~10}
      val colaHann75 = W.checkCola {window = wHann, nperseg = 32, noverlap = 24, tol = 1.0e~10}
      val colaHannBad = W.checkCola {window = wHann, nperseg = 32, noverlap = 5, tol = 1.0e~10}
      val nolaHann50 = W.checkNola {window = wHann, nperseg = 32, noverlap = 16, tol = 1.0e~10}
      val nolaHann0 = W.checkNola {window = wHannSym, nperseg = 32, noverlap = 0, tol = 1.0e~10}
    in
      check ("All 29 SpectralWindow constructors x Periodic/Symmetric", all28Ok);
      check ("Povey window matches Hann^0.85 for Periodic and Symmetric",
        poveyPerOk andalso poveySymOk);
      check ("Window figures of merit & Princen-Bradley identity",
        approx (1.0e~13, W.coherentGain wHann, 0.5)
        andalso approx (1.0e~13, W.enbw wHann, 1.5)
        andalso approx (1.0e~12, W.processingGain wBox, 20.0)
        andalso W.scallopingLoss wBox > 3.9 andalso W.scallopingLoss wBox < 3.95
        andalso princenBradleyOk wSine andalso princenBradleyOk wKbd andalso princenBradleyOk wVorbis);
      check ("DPSS tapers orthonormal & concentration ratios ordered",
        T.shape tapers = [4, 32]
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (gram, eye4)
        andalso ratiosOk);
      check ("checkCola & checkNola positive and negative cases",
        colaHann50 andalso colaHann75 andalso not colaHannBad
        andalso nolaHann50 andalso not nolaHann0);
      expectFftErr ("dpss non-finite nw rejected", E.NonFiniteInput,
        fn () => W.dpss {n = 16, nw = 0.0 / 0.0, kmax = 2, sym = W.Symmetric});
      expectFftErr ("window n <= 0 rejected", E.InvalidLength,
        fn () => W.window (W.Hann, 0, W.Periodic));
      expectFftErr ("Kbd odd n rejected", E.InvalidLength,
        fn () => W.window (W.Kbd 4.0, 7, W.Symmetric));
      expectFftErr ("Kbd Periodic rejected", E.InvalidArgument,
        fn () => W.window (W.Kbd 4.0, 8, W.Periodic))
    end

  (* ---- 2. Direct Schoolbook 1D/2D Reference Convolution & Correlation ---- *)

  fun directConv1dC128 (mode : FC.conv_mode, a : C.t list, b : C.t list) : C.t list =
    let
      val va = Vector.fromList a
      val vb = Vector.fromList b
      val na = Vector.length va
      val nb = Vector.length vb
      val full =
        List.tabulate (na + nb - 1, fn n =>
          let
            fun lp (k, acc) =
              if k >= nb then acc
              else
                let val j = n - k
                in
                  if j >= 0 andalso j < na then
                    lp (k + 1, C.add (acc, C.mul (Vector.sub (va, j), Vector.sub (vb, k))))
                  else lp (k + 1, acc)
                end
          in
            lp (0, C.zero)
          end)
    in
      case mode of
        FC.Full => full
      | FC.Same =>
          let val start = (nb - 1) div 2
          in List.take (List.drop (full, start), na) end
      | FC.Valid =>
          let
            val lo = Int.min (na, nb) - 1
            val len = Int.max (na, nb) - Int.min (na, nb) + 1
          in
            List.take (List.drop (full, lo), len)
          end
      | FC.Circular =>
          List.tabulate (na, fn n =>
            let
              fun lp (k, acc) =
                if k >= na then acc
                else
                  let val j = (n - k) mod na
                  in lp (k + 1, C.add (acc, C.mul (Vector.sub (va, j), Vector.sub (vb, k)))) end
            in
              lp (0, C.zero)
            end)
    end

  fun directCorr1dC128 (mode : FC.conv_mode, a : C.t list, b : C.t list) : C.t list =
    let
      val bRevConj = List.rev (List.map C.conj b)
      val full = directConv1dC128 (FC.Full, a, bRevConj)
      val na = List.length a
      val nb = List.length b
    in
      case mode of
        FC.Full => full
      | FC.Same =>
          let val start = (nb - 1) div 2
          in List.take (List.drop (full, start), na) end
      | FC.Valid =>
          let
            val lo = Int.min (na, nb) - 1
            val len = Int.max (na, nb) - Int.min (na, nb) + 1
          in
            List.take (List.drop (full, lo), len)
          end
      | FC.Circular =>
          let
            val va = Vector.fromList a
            val vb = Vector.fromList b
          in
            List.tabulate (na, fn lag =>
              let
                fun lp (j, acc) =
                  if j >= na then acc
                  else
                    let val k = (j - lag) mod na
                    in lp (j + 1, C.add (acc, C.mul (Vector.sub (va, j), C.conj (Vector.sub (vb, k))))) end
              in
                lp (0, C.zero)
              end)
          end
    end

  fun testFftConvModesAndBlockMethods () =
    let
      val aList = deterministicF64 (0w701, 13)
      val bList = deterministicF64 (0w702, 7)
      val aEqList = deterministicF64 (0w703, 13)
      val a1 = T.fromList D.f64 ([13], aList)
      val b1 = T.fromList D.f64 ([7], bList)
      val bEq = T.fromList D.f64 ([13], aEqList)

      val aC = deterministicC128 (0w704, 11)
      val bC = deterministicC128 (0w705, 6)
      val bCEq = deterministicC128 (0w706, 11)
      val taC = T.fromList D.c128 ([11], aC)
      val tbC = T.fromList D.c128 ([6], bC)
      val tbCEq = T.fromList D.c128 ([11], bCEq)

      val modes = [FC.Full, FC.Same, FC.Valid, FC.Circular]
      val convCorr1dOk =
        List.all (fn md =>
          let
            val (rhsF64, rhsC128, rhsListC, bRawList) =
              case md of
                FC.Circular => (bEq, tbCEq, bCEq, aEqList)
              | _ => (b1, tbC, bC, bList)
            val cF64 = FC.convolve md (a1, rhsF64)
            val oaF64 = FC.oaConvolve md (a1, rhsF64)
            val osF64 = FC.osConvolve md (a1, rhsF64)
            val rF64 = FC.correlate md (a1, rhsF64)
            val cC = FC.convolveC128 md (taC, rhsC128)
            val oaC = FC.oaConvolveC128 md (taC, rhsC128)
            val osC = FC.osConvolveC128 md (taC, rhsC128)
            val rC = FC.correlateC128 md (taC, rhsC128)

            val refCF64 = T.realPartC128 (T.fromList D.c128 (T.shape cF64,
              directConv1dC128 (md, List.map C.fromReal aList, List.map C.fromReal bRawList)))
            val refRF64 = T.realPartC128 (T.fromList D.c128 (T.shape rF64,
              directCorr1dC128 (md, List.map C.fromReal aList, List.map C.fromReal bRawList)))
            val refCC = T.fromList D.c128 (T.shape cC, directConv1dC128 (md, aC, rhsListC))
            val refRC = T.fromList D.c128 (T.shape rC, directCorr1dC128 (md, aC, rhsListC))
          in
            T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (cF64, refCF64)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (oaF64, refCF64)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (osF64, refCF64)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (rF64, refRF64)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (cC, refCC)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (oaC, refCC)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (osC, refCC)
            andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (rC, refRC)
          end) modes

      (* 2D, ND broadcast, F32/C64 *)
      val a2 = T.fromList D.f64 ([4, 5], deterministicF64 (0w710, 20))
      val b2 = T.fromList D.f64 ([3, 2], deterministicF64 (0w711, 6))
      val c2Full = FC.convolve2d FC.Full (a2, b2)
      val c2Oa = FC.oaConvolveOpts {mode = FC.Same, axes = SOME [0, 1], blockSize = SOME 4, limits = E.defaultLimits} (a2, b2)
      val c2Same = FC.convolve2d FC.Same (a2, b2)
      val r2Same = FC.correlate2d FC.Same (a2, b2)
      val c2F32 = FC.convolve2dF32 FC.Full (T.cast D.f32 a2, T.cast D.f32 b2)
      val aBatch = T.stack {axis = 0} [a1, T.neg a1]
      val cBatch = FC.convolveNd {mode = FC.Full, axes = SOME [1], limits = E.defaultLimits} (aBatch, T.reshape (b1, [1, 7]))

      val a64 = T.makeComplex64 (T.cast D.f32 (T.realPartC128 taC), T.cast D.f32 (T.imagPartC128 taC))
      val b64 = T.makeComplex64 (T.cast D.f32 (T.realPartC128 tbC), T.cast D.f32 (T.imagPartC128 tbC))
      val c64Conv = FC.convolveC64 FC.Full (a64, b64)
      val c64Corr = FC.correlateC64 FC.Full (a64, b64)

      (* autocorr & xcorr *)
      val ac = FC.autocorr {maxLag = SOME 4, unbiased = false, normalize = true} a1
      val {lags, values = xc} = FC.xcorr {maxLag = SOME 5, normalize = true} (a1, b1)
    in
      check ("1D convolve/oaConvolve/osConvolve/correlate across Full/Same/Valid/Circular (F64 & C128)", convCorr1dOk);
      check ("2D, ND broadcast, F32 & C64 convolve/correlate",
        T.shape c2Full = [6, 6]
        andalso T.shape r2Same = [4, 5]
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (c2Oa, c2Same)
        andalso T.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (T.cast D.f64 c2F32, c2Full)
        andalso T.shape cBatch = [2, 19]
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
          (T.slice (cBatch, [T.Idx 1, T.All]), T.neg (T.slice (cBatch, [T.Idx 0, T.All])))
        andalso T.shape c64Conv = [16] andalso T.shape c64Corr = [16]);
      check ("autocorr & xcorr shapes and lag-0 normalization",
        T.shape ac = [5] andalso approx (1.0e~12, T.get (ac, [0]), 1.0)
        andalso T.shape lags = [11] andalso T.shape xc = [11]
        andalso T.get (lags, [0]) = Int64.fromInt ~5
        andalso T.get (lags, [10]) = Int64.fromInt 5)
    end

  fun testPartitionedConvAndDeconvolution () =
    let
      (* PartitionedConv parity across irregular block sizes + reset *)
      val ir = T.fromList D.f64 ([130], deterministicF64 (0w801, 130))
      val xFull = T.fromList D.f64 ([500], deterministicF64 (0w802, 500))
      val expectedFull = FC.oaConvolve FC.Full (xFull, ir)
      val st = FC.PartitionedConv.init {ir = ir, blockSize = 64, limits = E.defaultLimits}

      fun runStream () =
        let
          val chunkSizes = [64, 30, 100, 64, 17, 225]
          fun step (pos, [], acc) = List.rev acc
            | step (pos, sz :: rest, acc) =
                let
                  val blk = T.slice (xFull, [T.Range {start = SOME pos, stop = SOME (pos + sz), step = NONE}])
                  val out = FC.PartitionedConv.processBlock st blk
                in
                  step (pos + sz, rest, out :: acc)
                end
          val blocks = step (0, chunkSizes, [])
          val tail = FC.PartitionedConv.flush st
        in
          T.concat {axis = 0} (blocks @ [tail])
        end

      val streamOut1 = runStream ()
      val () = FC.PartitionedConv.reset st
      val streamOut2 = runStream ()

      (* 1-D & 2-D Wiener & Tikhonov deconvolution *)
      val sigClean = T.tabulate D.f64 ([64], fn [i] => Math.exp (~0.02 * Real.fromInt ((i - 32) * (i - 32))) | _ => 0.0)
      val psf1 = T.fromList D.f64 ([5], [0.1, 0.2, 0.4, 0.2, 0.1])
      val blurred1 = FC.convolve FC.Same (sigClean, psf1)
      val deconvW1 = FC.wienerDeconvolve {signal = blurred1, psf = psf1, nsr = 1.0e~12}
      val deconvT1 = FC.tikhonovDeconvolve {signal = blurred1, psf = psf1, lambda = 1.0e~12}

      val imgClean = T.tabulate D.f64 ([16, 16], fn [r, c] =>
        let val dr = Real.fromInt (r - 8) and dc = Real.fromInt (c - 8)
        in Math.exp (~0.5 * (dr * dr + dc * dc)) end | _ => 0.0)
      val psf2 = T.fromList D.f64 ([3, 3], [0.05, 0.1, 0.05, 0.1, 0.4, 0.1, 0.05, 0.1, 0.05])
      val blurred2 = FC.convolve2d FC.Same (imgClean, psf2)
      val deconvW2 = FC.wienerDeconvolve2d {image = blurred2, psf = psf2, nsr = 1.0e~12}
    in
      check ("PartitionedConv streaming parity & reset",
        T.shape streamOut1 = T.shape expectedFull
        andalso T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (streamOut1, expectedFull)
        andalso T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (streamOut2, streamOut1));
      check ("Wiener & Tikhonov deconvolution 1D/2D recovery",
        T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (deconvW1, sigClean)
        andalso T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (deconvT1, sigClean)
        andalso T.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (deconvW2, imgClean));
      expectFftErr ("wienerDeconvolve negative nsr rejected", E.InvalidArgument,
        fn () => FC.wienerDeconvolve {signal = blurred1, psf = psf1, nsr = ~0.1})
    end

  fun testAuditRegressions () =
    let
      (* 1. Large-sll Taylor window (asymptotic bigA avoids Math.pow overflow) *)
      val wTaylorHuge = W.window (W.Taylor {nbar = 4, sll = 7000.0, norm = true}, 16, W.Symmetric)
      val taylorOk =
        T.shape wTaylorHuge = [16]
        andalso List.all Real.isFinite (T.toList wTaylorHuge)
        andalso approx (1.0e~12, T.get (wTaylorHuge, [0]), T.get (wTaylorHuge, [15]))

      (* 2. Large-beta Kaiser & KBD windows (overflow-safe Bessel ratio) *)
      val wKaiserBig = W.window (W.Kaiser 800.0, 16, W.Symmetric)
      val wKbdBig = W.window (W.Kbd 800.0, 16, W.Symmetric)
      val besselBigOk =
        List.all Real.isFinite (T.toList wKaiserBig)
        andalso List.all Real.isFinite (T.toList wKbdBig)
        andalso approx (1.0e~12, T.get (wKbdBig, [0]) * T.get (wKbdBig, [0])
                                 + T.get (wKbdBig, [8]) * T.get (wKbdBig, [8]), 1.0)

      (* 3. Scale-invariant xcorr normalization at 1e200 and 1e-200 *)
      val xBig = T.fromList D.f64 ([5], [1.0e200, ~2.0e200, 3.0e200, ~1.0e200, 2.0e200])
      val xTiny = T.fromList D.f64 ([5], [1.0e~200, ~2.0e~200, 3.0e~200, ~1.0e~200, 2.0e~200])
      val {values = xcBig, ...} = FC.xcorr {maxLag = SOME 2, normalize = true} (xBig, xBig)
      val {values = xcTiny, ...} = FC.xcorr {maxLag = SOME 2, normalize = true} (xTiny, xTiny)
      val xcorrScaleOk =
        approx (1.0e~12, T.get (xcBig, [2]), 1.0)
        andalso approx (1.0e~12, T.get (xcTiny, [2]), 1.0)
    in
      check ("Taylor window sll=7000 finite and symmetric", taylorOk);
      check ("Kaiser & KBD beta=800 overflow-safe", besselBigOk);
      expectFftErr ("DolphChebyshev at=7000 raises InvalidArgument instead of NaN", E.InvalidArgument,
        fn () => W.window (W.DolphChebyshev 7000.0, 16, W.Symmetric));
      check ("xcorr normalize=true scale-invariant at 1e200 and 1e-200", xcorrScaleOk)
    end

  fun wrapDiag (f : unit -> unit) () : unit =
    f ()
    handle E.FftError e => Expect.fail (E.format e)

  val tests =
    Test.describe "fft/window-conv"
      [Test.it "spectral-windows-dpss-metrics-cola-nola" (wrapDiag testSpectralWindows),
       Test.it "fft-conv-correlate-oa-os-modes" (wrapDiag testFftConvModesAndBlockMethods),
       Test.it "partitioned-conv-and-deconvolution" (wrapDiag testPartitionedConvAndDeconvolution),
       Test.it "audit-regressions" (wrapDiag testAuditRegressions)]
end

structure FftWindowConvTestsMain =
  Main (struct val name = "fft/window-conv" val tests = FftWindowConvTests.tests end)
val () = FftWindowConvTestsMain.main ()
