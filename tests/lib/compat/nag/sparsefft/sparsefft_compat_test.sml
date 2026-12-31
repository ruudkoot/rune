(* libraries: test/unit random math/algebra math/float tensor sparse fft compat/nag/sparsefft *)
(* End-to-end acceptance suite exercising all four NAG Mark 31.1 chapters in
   `lib/compat/nag/sparsefft`: NagC06 (FFT/DCT/DST/conv/FGT), NagC09
   (1D/2D/3D DWT/MODWT/CWT/Beylkin/packets/lifting), NagF11 (sparse LU/Chol,
   Additive Schwarz/RAS, Krylov, reverse-comm, SCS), and NagF12 (ARPACK,
   FEAST, sparse QEP/PEP, reverse-comm). *)
structure NagSparseFftCompatTest =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure SM = SparseMat
  structure LO = LinearOp
  structure SP = SparsePrecond
  structure SK = SparseKrylov
  structure SKR = SparseKrylovRev
  structure SE = SparseEigen

  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun testNagC06 () : unit =
    let
      val x = T.fromList D.f64 ([8], [1.0, ~2.0, 3.0, 0.5, ~1.5, 2.5, 0.0, 4.0])
      val fx = NagC06.c06pa x
      val rx = NagC06.c06pb (SOME 8) fx
      val () = check ("C06 c06pa/c06pb real 1-D FFT roundtrip", froF64 (T.sub (x, rx)) < 1.0e~12)
      val z = T.cast D.c128 x
      val fz = NagC06.c06pc {forward = true} z
      val rz = NagC06.nag_fft_complex_1d {forward = false} fz
      val () = check ("C06 c06pc complex 1-D FFT roundtrip",
        T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (T.sub (z, rz))) < 1.0e~12)
      val a = T.fromList D.f64 ([4], [1.0, 2.0, 3.0, 4.0])
      val b = T.fromList D.f64 ([4], [0.5, 0.0, ~0.5, 1.0])
      val conv1 = NagC06.c06fk (a, b)
      val conv2 = NagC06.nag_circular_convolution (a, b)
      val () = check ("C06 c06fk matches alias", froF64 (T.sub (conv1, conv2)) < 1.0e~15)
      val qd = NagC06.c06hd (NagC06.c06hd a)
      val () = check ("C06 c06hd ortho DCT-IV is self-inverse", froF64 (T.sub (qd, a)) < 1.0e~12)
      val srcs = T.fromList D.f64 ([5], [~1.0, ~0.5, 0.0, 0.5, 1.0])
      val wts = T.fromList D.f64 ([5], [1.0, 2.0, ~1.0, 0.5, 1.5])
      val tgts = T.fromList D.f64 ([3], [~0.2, 0.3, 0.8])
      val g1 = NagC06.c06sa (Fgt.defaultOptions {h = 0.7, eps = 1.0e~9}) {sources = srcs, weights = wts, targets = tgts}
      val g2 = NagC06.nag_fast_gauss_transform_direct {h = 0.7, limits = FftError.defaultLimits} {sources = srcs, weights = wts, targets = tgts}
      val () = check ("C06 c06sa FGT matches c06sb direct", froF64 (T.sub (g1, g2)) < 1.0e~9)
    in () end

  fun testNagC09 () : unit =
    let
      val bank = NagC09.c09aa Wavelet.Beylkin
      val () = check ("C09 c09aa Beylkin 18 taps", Vector.length (#decLo bank) = 18)
      val x1 = T.fromList D.f64 ([13], [1.0, 2.0, 1.5, ~0.5, 0.2, 3.0, ~1.0, 0.7, 2.1, ~0.4, 1.2, 0.9, ~0.8])
      val m1 = NagC09.c09da {wavelet = Wavelet.Db 2, level = SOME 2, limits = FftError.defaultLimits} x1
      val r1 = NagC09.c09db {wavelet = Wavelet.Db 2, limits = FftError.defaultLimits} m1
      val () = check ("C09 c09da/c09db 1-D MODWT roundtrip", froF64 (T.sub (x1, r1)) < 1.0e~12)
      val vol = T.fromRealVector ([4, 4, 4], RealVector.tabulate (64, fn i => Real.fromInt (i + 1) * 0.25))
      val d3 = NagC09.c09fa {wavelet = Wavelet.Db 2, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} vol
      val r3 = NagC09.nag_idwt_3d {wavelet = Wavelet.Db 2, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} {
        aaa = SOME (#aaa d3), aad = SOME (#aad d3), ada = SOME (#ada d3), add = SOME (#add d3),
        daa = SOME (#daa d3), dad = SOME (#dad d3), dda = SOME (#dda d3), ddd = SOME (#ddd d3)
      }
      val () = check ("C09 c09fa/c09fb 3-D DWT roundtrip", froF64 (T.sub (vol, r3)) < 1.0e~12)
      val dec3 = NagC09.c09fc {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, level = SOME 2, limits = FftError.defaultLimits} vol
      val rec3 = NagC09.c09fd {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} dec3
      val () = check ("C09 c09fc/c09fd 3-D multilevel roundtrip", froF64 (T.sub (vol, rec3)) < 1.0e~12)
      val img = T.fromRealVector ([8, 8], RealVector.tabulate (64, fn i => Math.sin (Real.fromInt i * 0.4)))
      val wp2 = NagC09.c09ga {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, maxLevel = SOME 2, limits = FftError.defaultLimits} img
      val () = check ("C09 c09ga/c09gb/c09gc 2-D packets",
        froF64 (T.sub (img, NagC09.c09gb wp2)) < 1.0e~12
        andalso List.length (NagC09.c09gc wp2 Wavelet.ShannonEntropy) >= 1)
      val xi = T.fromList D.i64 ([9], List.map Int64.fromInt [3, ~5, 12, 0, ~7, 8, 4, ~2, 9])
      val () = check ("C09 c09ha/c09hb and c09hc/c09hd lossless lifting",
        T.toList (NagC09.c09hb (NagC09.c09ha xi)) = T.toList xi
        andalso T.toList (NagC09.c09hd (NagC09.c09hc xi)) = T.toList xi)
    in () end

  fun testNagF11 () : unit =
    let
      (* 6x6 SPD tridiagonal *)
      val a = SM.fromTriplets D.f64 {rows = 6, cols = 6, entries = [
        (0,0,4.0),(0,1,~1.0),(1,0,~1.0),(1,1,4.0),(1,2,~1.0),
        (2,1,~1.0),(2,2,4.0),(2,3,~1.0),(3,2,~1.0),(3,3,4.0),
        (3,4,~1.0),(4,3,~1.0),(4,4,4.0),(4,5,~1.0),(5,4,~1.0),(5,5,4.0)
      ]}
      val b = T.fromList D.f64 ([6], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val xLu = NagF11.f11me SparseLu.defaultOptions (a, b)
      val xCh = NagF11.f11jb SparseChol.defaultOptions (a, b)
      val () = check ("F11 f11me LU matches f11jb Chol", froF64 (T.sub (xLu, xCh)) < 1.0e~12)
      val () = check ("F11 f11mg condest > 1.0", NagF11.f11mg a > 1.0)

      (* SCS symmetric-storage matvec f11xe / f11zb *)
      val triLo = NagF11.f11zb {uplo = Lapack.Lower} a
      val yFull = NagF11.f11xa (a, b)
      val yScs = NagF11.f11xe {uplo = Lapack.Lower} (triLo, b)
      val () = check ("F11 f11xe SCS matvec matches full matvec", froF64 (T.sub (yFull, yScs)) < 1.0e~13)

      (* Additive Schwarz f11dd/f11de + reverse-comm CG f11gd/f11ge/f11gf *)
      val sp = NagF11.f11dd SP.defaultSchwarzOptions a
      val opA = LO.fromSparse a
      val revOpts = SKR.defaultOptions SKR.Cg
      fun drive act =
        case act of
          SKR.Done r => r
        | SKR.NeedMatVec {state, input} =>
            let val _ = NagF11.f11gf state
            in drive (NagF11.f11ge state (SKR.MatVecResult (LO.matvec (opA, input)))) end
        | SKR.NeedPrecond {state, input} =>
            drive (NagF11.f11ge state (SKR.PrecondResult (NagF11.f11de (sp, input))))
        | SKR.Monitor {state, ...} =>
            drive (NagF11.f11ge state SKR.Continue)
      val resCg = drive (NagF11.f11gd revOpts {b = b, x0 = NONE})
      val () = check ("F11 f11gd/f11ge/f11gf reverse-comm CG matches LU",
        #converged resCg andalso froF64 (T.sub (#solution resCg, xLu)) < 1.0e~7)
    in () end

  fun testNagF12 () : unit =
    let
      val a = SM.fromTriplets D.f64 {rows = 8, cols = 8, entries =
        List.concat (List.tabulate (8, fn i =>
          (i, i, 4.0)
          :: (if i + 1 < 8 then [(i, i + 1, ~1.0), (i + 1, i, ~1.0)] else [])))}
      val fRes = NagF12.f12jb NagF12.f12ja {a = a, emin = 2.5, emax = 5.5}
      val () = check ("F12 f12jb FEAST Hermitian converges with interior eigenvalues",
        #converged fRes andalso #count fRes >= 2
        andalso T.item (T.max {axes = NONE, keepdims = false} (#residuals fRes)) < 1.0e~9)
      val qRes = NagF12.f12ka SE.defaultPepOptions {
        m = SM.eye D.f64 8, c = SM.scale (0.5, SM.eye D.f64 8), k = a
      }
      val () = check ("F12 f12ka sparse QEP converges with small backward error",
        #converged qRes andalso T.item (T.max {axes = NONE, keepdims = false} (#backwardErrors qRes)) < 1.0e~9)
      val arOpts = SE.defaultArnoldiOptions 8
      val arSymOpts = {
        n = 8, k = 2, which = SE.LM, symmetric = true, generalized = false,
        tol = 1.0e~8, maxIter = 100, ncv = SOME 6, sigma = NONE,
        seed = 0wx11, limits = #limits arOpts
      }
      fun driveAr act =
        case act of
          SE.ArnoldiDone r => r
        | SE.ArnoldiNeedOp {state, input} => driveAr (NagF12.f12ad state (SE.ArnoldiOpResult (SM.matVec (a, input))))
        | SE.ArnoldiNeedB {state, input} => driveAr (NagF12.f12ad state (SE.ArnoldiBResult input))
      val arRes = driveAr (NagF12.f12ac arSymOpts D.f64)
      val () = check ("F12 f12ac/f12ad reverse-comm Arnoldi converges",
        #converged arRes andalso T.size (#values arRes) = 2)
    in () end

  val tests =
    Test.describe "compat/nag/sparsefft"
      [Test.it "nag-c06-fft-dct-conv-fgt" testNagC06,
       Test.it "nag-c09-1d-2d-3d-wavelets-modwt-lifting" testNagC09,
       Test.it "nag-f11-sparse-direct-schwarz-krylov-rev" testNagF11,
       Test.it "nag-f12-arpack-feast-sparse-qep" testNagF12]
end

structure NagSparseFftCompatTestMain =
  Main (struct val name = "compat/nag/sparsefft" val tests = NagSparseFftCompatTest.tests end)
val () = NagSparseFftCompatTestMain.main ()
