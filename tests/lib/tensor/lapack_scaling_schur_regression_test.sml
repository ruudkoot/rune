(* libraries: test/unit tensor *)
(* Regression tests for LAPACK scaling (1e-300 / 1e-200 underflow, 1e150 / 1e160
   overflow) and Francis double-shift Schur / eig bulge-chase integrity. *)
structure TensorLapackScalingSchurRegressionTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack

  val check = Expect.that
  val eps64 = 2.220446049250313e~16

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun froC128 (a : T.c128) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (T.absC128 a))

  fun approxRel (relTol : real, actual : real, expected : real) : bool =
    Real.isFinite actual andalso Real.isFinite expected
    andalso Real.abs (actual - expected) <= relTol * Real.max (1.0e~320, Real.abs expected)

  fun testSvdExtremeScaling () =
    let
      val base = T.fromList D.f64 ([3, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 10.0])
      val sRef = L.svdvals base
      val s0Ref = T.get (sRef, [0])

      (* 1. Subnormal 1e-300 and underflow-prone 1e-200 (F64 BidiagQr & Jacobi) *)
      val mSub = T.mul (T.scalar D.f64 1.0e~300, base)
      val sSubQr = L.svdvals mSub
      val {s = sSubJac, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} mSub

      val m200 = T.mul (T.scalar D.f64 1.0e~200, base)
      val s200Qr = L.svdvals m200
      val {s = s200Jac, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} m200

      (* 2. Tall Chan R-SVD path 1e-200 *)
      val tall = T.reshape (T.arange {start = 1.0, stop = 31.0, step = 1.0}, [10, 3])
      val sTallRef = T.get (L.svdvals tall, [0])
      val sTall200 = L.svdvals (T.mul (T.scalar D.f64 1.0e~200, tall))

      (* 3. Near-overflow 1e150 (Jacobi app*aqq) and 1e160 (BidiagQr & Jacobi) *)
      val m150 = T.mul (T.scalar D.f64 1.0e150, base)
      val {s = s150Jac, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} m150

      val m160 = T.mul (T.scalar D.f64 1.0e160, base)
      val s160Qr = L.svdvals m160
      val {s = s160Jac, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} m160

      (* 4. Complex C128 1e-200 & 1e160 *)
      val cBase = T.fromList D.c128 ([3, 3], [
        {re = 1.0, im = 0.5}, {re = 2.0, im = ~1.0}, {re = 0.0, im = 1.0},
        {re = 0.5, im = 2.0}, {re = ~1.0, im = 3.0}, {re = 2.0, im = 0.0},
        {re = 1.0, im = ~1.0}, {re = 0.5, im = 0.5}, {re = 4.0, im = ~2.0}
      ])
      val sC0Ref = T.get (L.svdvals cBase, [0])
      val sC200 = L.svdvals (T.mul (T.scalar D.c128 {re = 1.0e~200, im = 0.0}, cBase))
      val sC160 = L.svdvals (T.mul (T.scalar D.c128 {re = 1.0e160, im = 0.0}, cBase))
    in
      check ("svd 1e-300 BidiagQr recovers s[0]", approxRel (1.0e~10, T.get (sSubQr, [0]), 1.0e~300 * s0Ref));
      check ("svd 1e-300 Jacobi recovers s[0]", approxRel (1.0e~10, T.get (sSubJac, [0]), 1.0e~300 * s0Ref));
      check ("svd 1e-200 BidiagQr recovers s[0]", approxRel (1.0e~10, T.get (s200Qr, [0]), 1.0e~200 * s0Ref));
      check ("svd 1e-200 Jacobi recovers s[0]", approxRel (1.0e~10, T.get (s200Jac, [0]), 1.0e~200 * s0Ref));
      check ("svd tall 1e-200 recovers s[0]", approxRel (1.0e~10, T.get (sTall200, [0]), 1.0e~200 * sTallRef));
      check ("svd 1e150 Jacobi avoids app*aqq overflow", approxRel (1.0e~10, T.get (s150Jac, [0]), 1.0e150 * s0Ref));
      check ("svd 1e160 BidiagQr finite & accurate", approxRel (1.0e~10, T.get (s160Qr, [0]), 1.0e160 * s0Ref));
      check ("svd 1e160 Jacobi finite & accurate", approxRel (1.0e~10, T.get (s160Jac, [0]), 1.0e160 * s0Ref));
      check ("svd C128 1e-200 recovers s[0]", approxRel (1.0e~10, T.get (sC200, [0]), 1.0e~200 * sC0Ref));
      check ("svd C128 1e160 finite & accurate", approxRel (1.0e~10, T.get (sC160, [0]), 1.0e160 * sC0Ref))
    end

  fun testEighAndSchurExtremeScaling () =
    let
      val sym3 = T.fromList D.f64 ([3, 3], [2.0, 1.0, 0.5, 1.0, 3.0, 1.0, 0.5, 1.0, 4.0])
      val evRef = L.eigvalsh {uplo = L.Lower} sym3
      val ev0 = T.get (evRef, [0])

      val ev200 = L.eigvalsh {uplo = L.Lower} (T.mul (T.scalar D.f64 1.0e~200, sym3))
      val ev160 = L.eigvalsh {uplo = L.Lower} (T.mul (T.scalar D.f64 1.0e160, sym3))

      val a200 = T.mul (T.scalar D.f64 1.0e~200, sym3)
      val {t = t200, z = z200, ...} = L.schurReal a200
      val rec200 = froF64 (T.sub (B.matmul (B.matmul (z200, t200), T.transpose2d z200), a200))

      val a160 = T.mul (T.scalar D.f64 1.0e160, sym3)
      val {t = t160, z = z160, ...} = L.schurReal a160
      val rec160 = froF64 (T.sub (B.matmul (B.matmul (z160, t160), T.transpose2d z160), a160))
    in
      check ("eigh 1e-200 accurate", approxRel (1.0e~10, T.get (ev200, [0]), 1.0e~200 * ev0));
      check ("eigh 1e160 finite & accurate", approxRel (1.0e~10, T.get (ev160, [0]), 1.0e160 * ev0));
      check ("schurReal 1e-200 reconstruction", rec200 <= 1.0e~12 * froF64 a200);
      check ("schurReal 1e160 reconstruction", Real.isFinite rec160 andalso rec160 <= 1.0e~12 * froF64 a160)
    end

  fun testSchurEigInteriorStartIntegrity () =
    let
      (* Companion matrix of (x - 1)^4 triggers gebal + interior bulge start kStart > l *)
      val comp4 = T.fromList D.f64 ([4, 4], [
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 1.0,
        ~1.0, 4.0, ~6.0, 4.0
      ])
      val d = T.fromList D.f64 ([4], [1.0, 1.0, 1.0, 4.0])
      val dinv = T.fromList D.f64 ([4], [1.0, 1.0, 1.0, 0.25])
      val hBal = T.mul (Tensor.unsqueeze (dinv, 1), T.mul (comp4, Tensor.unsqueeze (d, 0)))
      val {t, z, ...} = L.schurReal hBal
      val schurErr = froF64 (T.sub (B.matmul (B.matmul (z, t), T.transpose2d z), hBal))
      val {values, vectors} = L.eig comp4
      val cA = T.cast D.c128 comp4
      val eigErr = froC128 (T.sub (B.matmul (cA, vectors), B.matmul (vectors, T.diag (values, 0))))
    in
      check ("schurReal balanced companion (x-1)^4 residual <= 500 eps",
        schurErr <= 500.0 * froF64 hBal * eps64);
      check ("eig companion (x-1)^4 backward residual <= 500 eps",
        eigErr <= 500.0 * froF64 comp4 * eps64)
    end

  fun testQzAndEigExtremeScaling () =
    let
      val a0 = T.fromList D.f64 ([3, 3], [
        1.0, 2.0, ~1.0,
        ~2.0, 1.0, 3.0,
        0.5, ~1.0, 2.0
      ])
      val b0 = T.fromList D.f64 ([3, 3], [
        2.0, 1.0, 0.0,
        0.5, 3.0, 1.0,
        ~0.5, 0.0, 2.5
      ])

      (* 1. Tiny 1e-20 real & complex QZ + eigGen (previously zeroed by scale-blind 1.0 floor) *)
      val a20 = T.mul (T.scalar D.f64 1.0e~20, a0)
      val b20 = T.mul (T.scalar D.f64 1.0e~20, b0)
      val {aa = s20, bb = t20, q = q20, z = z20, ...} = L.qzReal (a20, b20)
      val recA20 = froF64 (T.sub (B.matmul (B.matmul (q20, s20), T.transpose2d z20), a20))
      val recB20 = froF64 (T.sub (B.matmul (B.matmul (q20, t20), T.transpose2d z20), b20))
      val {alpha = al20, beta = be20, rightVectors = vr20, ...} = L.eigGen (a20, b20)
      val eigGen20Ok =
        List.all (fn j =>
          let
            val vj = T.slice (vr20, [T.All, T.Idx j])
            val al = T.get (al20, [j])
            val be = T.get (be20, [j])
            val lhs = B.scal ({re = be, im = 0.0}, B.mv (T.cast D.c128 a20, vj))
            val rhs = B.scal (al, B.mv (T.cast D.c128 b20, vj))
            val sc = Real.abs be * froF64 a20 + Math.sqrt (#re al * #re al + #im al * #im al) * froF64 b20
          in
            Real.isFinite sc andalso sc > 0.0 andalso froC128 (T.sub (lhs, rhs)) <= 500.0 * sc * eps64
          end) [0, 1, 2]

      (* 2. Mixed extreme scales A = 1e150 * a0, B = 1e-150 * b0 (real & complex QZ) *)
      val aHuge = T.mul (T.scalar D.f64 1.0e150, a0)
      val bTiny = T.mul (T.scalar D.f64 1.0e~150, b0)
      val {aa = sMix, bb = tMix, q = qMix, z = zMix, ...} = L.qzReal (aHuge, bTiny)
      val recAMix = froF64 (T.sub (B.matmul (B.matmul (qMix, sMix), T.transpose2d zMix), aHuge))
      val recBMix = froF64 (T.sub (B.matmul (B.matmul (qMix, tMix), T.transpose2d zMix), bTiny))
      val {aa = sMixC, bb = tMixC, q = qMixC, z = zMixC, ...} =
        L.qzComplex (T.cast D.c128 aHuge, T.cast D.c128 bTiny)
      val recAMixC = froC128 (T.sub (B.matmul (B.matmul (qMixC, sMixC), T.conj (T.transpose2d zMixC)), T.cast D.c128 aHuge))
      val recBMixC = froC128 (T.sub (B.matmul (B.matmul (qMixC, tMixC), T.conj (T.transpose2d zMixC)), T.cast D.c128 bTiny))

      (* 3. Tiny 1e-20 real eig with 2x2 complex block (dlanv2 + scaled 2x2 solve) *)
      val rot4 = T.mul (T.scalar D.f64 1.0e~20, T.fromList D.f64 ([4, 4], [
        0.0, ~2.0, 1.0, 0.5,
        2.0, 0.0, ~1.0, 1.0,
        0.0, 0.0, 3.0, 1.5,
        0.0, 0.0, ~0.5, ~1.0
      ]))
      val {values = wRot, vectors = vRot} = L.eig rot4
      val eigRotErr = froC128 (T.sub (B.matmul (T.cast D.c128 rot4, vRot), B.matmul (vRot, T.diag (wRot, 0))))

      (* 4. gebal termination on 1e308 entries (no stepUp/stepDown Inf loop) *)
      val hugeAll = T.fromList D.f64 ([2, 2], [1.0e308, 1.0e308, 1.0e308, 1.0e308])
      val wHugeAll = L.eigvals hugeAll
    in
      check ("qzReal & eigGen 1e-20 accurate without 1.0-floor zeroing",
        recA20 <= (500.0 * eps64) * froF64 a20
        andalso recB20 <= (500.0 * eps64) * froF64 b20
        andalso eigGen20Ok);
      check ("qzReal & qzComplex mixed extreme scales (1e150, 1e-150)",
        Real.isFinite recAMix andalso recAMix <= (500.0 * eps64) * froF64 aHuge
        andalso Real.isFinite recBMix andalso recBMix <= (500.0 * eps64) * froF64 bTiny
        andalso Real.isFinite recAMixC andalso recAMixC <= (500.0 * eps64) * froF64 aHuge
        andalso Real.isFinite recBMixC andalso recBMixC <= (500.0 * eps64) * froF64 bTiny);
      check ("eig 1e-20 with 2x2 complex block accurate",
        eigRotErr <= (500.0 * eps64) * froF64 rot4);
      check ("eigvals terminates cleanly on 1e308 matrix (gebal Inf guard)",
        T.shape wHugeAll = [2])
    end

  val tests =
    Test.describe "tensor/lapack_scaling_schur_regression"
      [Test.it "svd-extreme-scaling" testSvdExtremeScaling,
       Test.it "eigh-and-schur-extreme-scaling" testEighAndSchurExtremeScaling,
       Test.it "schur-eig-interior-start-integrity" testSchurEigInteriorStartIntegrity,
       Test.it "qz-and-eig-extreme-scaling" testQzAndEigExtremeScaling]
end

structure TensorLapackScalingSchurRegressionTestsMain =
  Main (struct
    val name = "tensor/lapack_scaling_schur_regression"
    val tests = TensorLapackScalingSchurRegressionTests.tests
  end)
val () = TensorLapackScalingSchurRegressionTestsMain.main ()
