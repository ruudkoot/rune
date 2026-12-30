(* libraries: test/unit random math/float tensor compat/nag/linalg *)
(* End-to-end acceptance suite exercising all ten NAG Mark 31.1 dense linear
   algebra and randomized NLA compatibility facades in `lib/compat/nag/linalg`:
   NagF01, NagF02, NagF03, NagF04, NagF05, NagF06, NagF07, NagF08, NagF10,
   and NagF16. *)
structure NagLinAlgCompatTest =
struct
  structure D = TensorDtype
  structure T = Tensor

  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun testNagF01 () : unit =
    let
      val a = T.fromList D.f64 ([2, 2], [0.5, 0.2, ~0.1, 0.8])
      val e = T.fromList D.f64 ([2, 2], [0.1, ~0.2, 0.3, 0.0])
      val ex1 = NagF01.f01ec a
      val ex2 = NagF01.nag_real_mat_exp a
      val () = check ("F01 f01ec matches nag_real_mat_exp", froF64 (T.sub (ex1, ex2)) < 1.0e~15)
      val sA = NagF01.f01em a
      val cA = NagF01.f01el a
      val () = check ("F01 sin^2 + cos^2 = I",
        froF64 (T.sub (T.add (Blas.matmul (sA, sA), Blas.matmul (cA, cA)), T.identity D.f64 2)) < 1.0e~13)
      val shA = NagF01.f01ek a
      val chA = NagF01.f01eh a
      val () = check ("F01 cosh^2 - sinh^2 = I",
        froF64 (T.sub (T.sub (Blas.matmul (chA, chA), Blas.matmul (shA, shA)), T.identity D.f64 2)) < 1.0e~13)
      val {frechet = lf1, ...} = NagF01.f01gb (a, e)
      val {frechet = lf2, ...} = NagF01.nag_real_mat_exp_frechet (a, e)
      val () = check ("F01 f01gb matches nag_real_mat_exp_frechet", froF64 (T.sub (lf1, lf2)) < 1.0e~15)
      val () = check ("F01 f01ga expm cond > 0", NagF01.f01ga a > 0.0)
      val xCare = NagF01.f01ab {
        a = T.fromList D.f64 ([2, 2], [~1.0, 0.5, 0.0, ~2.0]),
        b = T.fromList D.f64 ([2, 1], [0.0, 1.0]),
        q = T.identity D.f64 2,
        r = T.fromList D.f64 ([1, 1], [1.0]),
        s = NONE
      }
      val () = check ("F01 f01ab CARE symmetric SPD", T.get (xCare, [0, 0]) > 0.0 andalso approx (1.0e~13, T.get (xCare, [0, 1]), T.get (xCare, [1, 0])))
      val ap = NagF01.f01za {uplo = Lapack.Lower} (T.identity D.f64 3)
      val () = check ("F01 packed roundtrip", froF64 (T.sub (NagF01.f01zb {kind = Lapack.PackSymmetric} ap, T.identity D.f64 3)) < 1.0e~15)
    in () end

  fun testNagF02ToF05 () : unit =
    let
      val sym = T.fromList D.f64 ([3, 3], [4.0, 1.0, 0.0, 1.0, 5.0, 1.0, 0.0, 1.0, 6.0])
      val {values = w1, ...} = NagF02.f02fa {uplo = Lapack.Lower} sym
      val {values = w2, ...} = NagF02.nag_real_symm_all_eigenvalues {uplo = Lapack.Lower} sym
      val () = check ("F02 f02fa matches alias", froF64 (T.sub (w1, w2)) < 1.0e~15)
      val {backwardErrors = qBerr, ...} = NagF02.f02jc {
        m = T.identity D.f64 2,
        c = T.fromList D.f64 ([2, 2], [1.0, 0.0, 0.0, 2.0]),
        k = T.fromList D.f64 ([2, 2], [3.0, 1.0, 1.0, 4.0])
      }
      val () = check ("F02 f02jc QEP backward error < 1e-13", T.item (T.max {axes = NONE, keepdims = false} qBerr) < 1.0e~13)

      val d1 = T.item (NagF03.f03af sym)
      val ld1 = NagF03.f03ae sym
      val () = check ("F03 f03ae matches ln(f03af)", approx (1.0e~12, ld1, Math.ln d1))

      val tc = T.fromList D.f64 ([3], [4.0, 1.0, ~0.5])
      val tb = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val xt = NagF04.f04ff {firstCol = tc, rhs = tb}
      val tInv = NagF04.f04fh {firstCol = tc, firstRow = NONE}
      val () = check ("F04 Toeplitz solve matches Trench inv * b", froF64 (T.sub (xt, Blas.mv (tInv, tb))) < 1.0e~13)
      val expRes = NagF04.f04bc {equilibrate = true} (sym, tb)
      val () = check ("F04 f04bc expert residual < 1e-13", froF64 (T.sub (Blas.mv (sym, #solution expRes), tb)) < 1.0e~13)

      val {q = qOrth, rank = rk} = NagF05.f05aa {tol = NONE} sym
      val () = check ("F05 f05aa full-rank orth", rk = 3 andalso froF64 (T.sub (Blas.matmul (T.transpose qOrth, qOrth), T.identity D.f64 3)) < 1.0e~13)
    in () end

  fun testNagF06ToF16 () : unit =
    let
      val x = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val y = T.fromList D.f64 ([3], [4.0, ~1.0, 2.0])
      val () = check ("F06 f06ea dot = 8", approx (1.0e~14, NagF06.f06ea (x, y), 8.0))
      val () = check ("F06 nag_drotg", approx (1.0e~14, #r (NagF06.nag_drotg (3.0, 4.0)), 5.0))

      val sym = T.fromList D.f64 ([3, 3], [5.0, 1.0, 0.0, 1.0, 4.0, 1.0, 0.0, 1.0, 3.0])
      val b = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val ap = NagF01.f01za {uplo = Lapack.Lower} sym
      val xPp = NagF07.f07ge (NagF07.f07gd ap, b)
      val () = check ("F07 packed Cholesky solve residual < 1e-13", froF64 (T.sub (Blas.mv (sym, xPp), b)) < 1.0e~13)
      val () = check ("F07 f07fg pocon > 0", NagF07.f07fg {uplo = Lapack.Lower} sym > 0.1)

      val {values = wSub, ...} = NagF08.f08fc {uplo = Lapack.Lower, range = Lapack.EigIndex {il = 0, iu = 1}, abstol = NONE} sym
      val () = check ("F08 f08fc subset count = 2", T.shape wSub = [2])
      val {t = tS, z = zS, ...} = NagF08.f08pa sym
      val {m = mOrd, ...} = NagF08.f08qa {t = tS, z = zS, select = fn lam => #re lam > 4.0}
      val () = check ("F08 f08qa ordered Schur count > 0", mOrd >= 1)

      val g0 = Random.fromSeed 0wxF10C09
      val (mat10, g1) = T.randUniform {low = ~1.0, high = 1.0} [12, 8] g0
      val ({s = sR, ...}, g2) = NagF10.f10ca {rank = 3, oversample = 2, powerIter = 1, sketch = RandLinAlg.SketchSrdct} mat10 g1
      val () = check ("F10 f10ca rsvd length = 3", T.shape sR = [3])
      val (pMat, _) = NagF10.f10da {targetDim = 4} mat10 g2
      val () = check ("F10 f10da dctProjection shape [12, 4]", T.shape pMat = [12, 4])

      val cx = T.fromList D.f64 ([4], [1.0e16, 2.0, ~1.0e16, 5.0])
      val cy = T.fromList D.f64 ([4], [1.0, 1.0, 1.0, 1.0])
      val () = check ("F16 f16ea exact cancellation", Real.== (NagF16.f16ea {prec = Blas.PrecExact} (cx, cy), 7.0))
      val iv = T.fromList D.i64 ([3], [Int64.fromInt 2, Int64.fromInt (~5), Int64.fromInt 3])
      val () = check ("F16 f16dc intAsum = 10", NagF16.f16dc iv = Int64.fromInt 10)
    in () end

  val tests =
    Test.describe "compat/nag/linalg"
      [Test.it "nag-f01-matrix-functions-riccati" testNagF01,
       Test.it "nag-f02-f03-f04-f05" testNagF02ToF05,
       Test.it "nag-f06-f07-f08-f10-f16" testNagF06ToF16]
end

structure NagLinAlgCompatTestMain =
  Main (struct val name = "compat/nag/linalg" val tests = NagLinAlgCompatTest.tests end)
val () = NagLinAlgCompatTestMain.main ()
