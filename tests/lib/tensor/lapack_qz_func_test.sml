(* libraries: test/unit test/property random tensor *)
(* Black-box residual & property tests for Lapack Part 3 (M8):
   schurReal/schurComplex/schurF32/schurC64, eig/eigvals/eigComplex/eigF32/eigC64,
   qzReal/qzComplex, eigGen/eigGenComplex (including singular B infinite eigs),
   expm, logm/logmReal, sqrtm/sqrtmReal, matrixPower, polar, sylvester,
   lyapunovContinuous, lyapunovDiscrete, NonFiniteInput, and withBackend hooks. *)
structure TensorLapackQzFuncTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack

  val check = Expect.that
  val eps64 = 2.220446049250313e~16
  val eps32 = 1.1920928955078125e~7

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun c64From64 ({re, im} : D.complex128) : D.complex64 = {re = r32 re, im = r32 im}

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps, a : D.complex128, b : D.complex128) =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun froC128 (a : T.c128) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (T.absC128 a))

  fun relErrF64 (actual : T.f64, expected : T.f64) : real =
    froF64 (T.sub (actual, expected)) / (Real.max (1.0, froF64 expected) * eps64)

  fun relErrC128 (actual : T.c128, expected : T.c128) : real =
    froC128 (T.sub (actual, expected)) / (Real.max (1.0, froC128 expected) * eps64)

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun cMag ({re, im} : D.complex128) : real = Math.sqrt (re * re + im * im)

  fun isRealQuasiTriangular (checkDlanv2 : bool) (t : T.f64) : bool =
    let
      val n = T.dim (t, 0)
      fun subZero i =
        if i >= n then true
        else
          let
            val belowOk =
              List.all (fn r => Real.abs (T.get (t, [r, i])) <= 1.0e~12 * Real.max (1.0, froF64 t))
                (List.tabulate (Int.max (0, n - i - 2), fn k => i + 2 + k))
            val noAdjSub =
              if i + 2 < n then
                not (Real.abs (T.get (t, [i + 1, i])) > 1.0e~12
                     andalso Real.abs (T.get (t, [i + 2, i + 1])) > 1.0e~12)
              else true
            val blockOk =
              if checkDlanv2 andalso i + 1 < n andalso Real.abs (T.get (t, [i + 1, i])) > 1.0e~12 then
                let
                  val t00 = T.get (t, [i, i])
                  val t11 = T.get (t, [i + 1, i + 1])
                  val t01 = T.get (t, [i, i + 1])
                  val t10 = T.get (t, [i + 1, i])
                  val sc = Real.max (1.0, froF64 t)
                in
                  Real.abs (t00 - t11) <= 1.0e~11 * sc andalso t01 * t10 < 0.0
                end
              else true
          in
            belowOk andalso noAdjSub andalso blockOk andalso subZero (i + 1)
          end
    in
      subZero 0
    end

  fun isUpperTriangularC128 (t : T.c128) : bool =
    let
      val n = T.dim (t, 0)
      val sc = Real.max (1.0, froC128 t)
    in
      List.all (fn i =>
        List.all (fn j =>
          if i > j then cMag (T.get (t, [i, j])) <= 1.0e~12 * sc else true)
          (List.tabulate (n, fn x => x)))
        (List.tabulate (n, fn x => x))
    end

  fun isUpperTriangularF64 (t : T.f64) : bool =
    let
      val n = T.dim (t, 0)
      val sc = Real.max (1.0, froF64 t)
    in
      List.all (fn i =>
        List.all (fn j =>
          if i > j then Real.abs (T.get (t, [i, j])) <= 1.0e~12 * sc else true)
          (List.tabulate (n, fn x => x)))
        (List.tabulate (n, fn x => x))
    end

  fun testSchurAndEig () =
    let
      (* Real 4x4 with both 1x1 real blocks and a 2x2 complex conjugate block *)
      val aReal = T.fromList D.f64 ([4, 4], [
        0.0, ~2.0, 1.0, 0.5,
        2.0, 0.0, ~1.0, 1.0,
        0.0, 0.0, 3.0, 1.5,
        0.0, 0.0, ~0.5, ~1.0
      ])
      val {t = tR, z = zR, values = wSchur} = L.schurReal aReal
      val {values = wEig, vectors = vEig} = L.eig aReal
      val wEigOnly = L.eigvals aReal
      val aRealC = T.cast D.c128 aReal
      val eigResMax =
        List.foldl Real.max 0.0 (List.tabulate (4, fn j =>
          let
            val vj = T.slice (vEig, [T.All, T.Idx j])
            val lj = T.get (wEig, [j])
            val av = B.mv (aRealC, vj)
            val lv = B.scal (lj, vj)
          in
            froC128 (T.sub (av, lv)) / (Real.max (1.0, froF64 aReal) * eps64)
          end))

      (* Defective 3x3 Jordan block: eigenvalues all ~2.0 *)
      val jordan = T.fromList D.f64 ([3, 3], [
        2.0, 1.0, 0.0,
        0.0, 2.0, 1.0,
        0.0, 0.0, 2.0
      ])
      val wJord = L.eigvals jordan

      (* Complex 3x3 Schur & EVD *)
      val aC = T.fromList D.c128 ([3, 3], [
        {re = 1.0, im = 2.0}, {re = 2.0, im = ~1.0}, {re = 0.0, im = 1.0},
        {re = ~1.0, im = 0.5}, {re = 3.0, im = 0.0}, {re = 1.0, im = ~2.0},
        {re = 0.5, im = ~1.0}, {re = ~1.0, im = 1.0}, {re = 2.0, im = 1.5}
      ])
      val {t = tC, z = zC, values = _} = L.schurComplex aC
      val {values = wC, vectors = vC} = L.eigComplex aC
      val wCOnly = L.eigvalsComplex aC
      val cEigResMax =
        List.foldl Real.max 0.0 (List.tabulate (3, fn j =>
          let
            val vj = T.slice (vC, [T.All, T.Idx j])
            val lj = T.get (wC, [j])
          in
            froC128 (T.sub (B.mv (aC, vj), B.scal (lj, vj))) / (Real.max (1.0, froC128 aC) * eps64)
          end))

      (* F32, C64, batched 3D Schur & Eig *)
      val {t = t32, z = z32, values = _} = L.schurF32 (T.cast D.f32 aReal)
      val errSchur32 = froF64 (T.sub (T.cast D.f64 (B.matmul (B.matmul (z32, t32), T.transpose z32)), aReal))
                       / (froF64 aReal * eps32)
      val {t = t64, z = z64, values = _} = L.schurC64 (T.cast D.c64 aC)
      val errSchur64 = froC128 (T.sub (T.cast D.c128 (B.matmul (B.matmul (z64, t64), T.conj (T.transpose z64))), aC))
                       / (froC128 aC * eps32)
      val {values = wF32, vectors = vF32} = L.eigF32 (T.cast D.f32 aReal)
      val {values = wC64, vectors = vC64} = L.eigC64 (T.cast D.c64 aC)
      val batA = T.stack {axis = 0} [aReal, B.scal (2.0, aReal)]
      val {t = bt, z = bz, values = _} = L.schurReal batA

      (* Dense n >= 6 (6x6 and 10x10) non-symmetric real schurReal + eig exercising Francis kStart > l *)
      val g0 = Random.fromSeed 0wx4652414E43495336
      val (dense6, g1) = T.randUniform {low = ~2.0, high = 2.0} [6, 6] g0
      val (dense10, _) = T.randUniform {low = ~2.0, high = 2.0} [10, 10] g1
      fun checkDenseRealSchurEig (label, n, a : T.f64) =
        let
          val {t, z, values = wS} = L.schurReal a
          val {values = wE, vectors = vE} = L.eig a
          val aC = T.cast D.c128 a
          val maxVecRes =
            List.foldl Real.max 0.0 (List.tabulate (n, fn j =>
              let
                val vj = T.slice (vE, [T.All, T.Idx j])
                val lj = T.get (wE, [j])
              in
                froC128 (T.sub (B.mv (aC, vj), B.scal (lj, vj)))
                / (Real.max (1.0, froF64 a) * eps64)
              end))
        in
          check (label ^ " schurReal & eig backward errors <= 200 eps",
            relErrF64 (B.matmul (B.matmul (z, t), T.transpose z), a) <= 200.0
            andalso relErrF64 (B.matmul (T.transpose z, z), T.identity D.f64 n) <= 200.0
            andalso isRealQuasiTriangular true t
            andalso T.shape wS = [n]
            andalso maxVecRes <= 200.0)
        end
    in
      check ("schurReal reconstruction, orthogonality, standardized dlanv2 quasi-triangular",
        relErrF64 (B.matmul (B.matmul (zR, tR), T.transpose zR), aReal) <= 200.0
        andalso relErrF64 (B.matmul (T.transpose zR, zR), T.identity D.f64 4) <= 200.0
        andalso isRealQuasiTriangular true tR
        andalso T.shape wSchur = [4]);
      check ("eig & eigvals residuals <= 200 eps",
        eigResMax <= 200.0
        andalso relErrC128 (wEig, wEigOnly) <= 50.0);
      check ("defective 3x3 Jordan block eigenvalue recovery",
        List.all (fn lam => cMag {re = #re lam - 2.0, im = #im lam} < 1.0e~4) (T.toList wJord));
      check ("schurComplex & eigComplex residuals <= 200 eps",
        relErrC128 (B.matmul (B.matmul (zC, tC), T.conj (T.transpose zC)), aC) <= 200.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose zC), zC), T.identity D.c128 3) <= 200.0
        andalso isUpperTriangularC128 tC
        andalso cEigResMax <= 200.0
        andalso relErrC128 (wC, wCOnly) <= 50.0);
      check ("schurF32, schurC64, eigF32, eigC64 & batched 3D schurReal",
        errSchur32 <= 200.0 andalso errSchur64 <= 200.0
        andalso T.shape wF32 = [4] andalso T.shape vF32 = [4, 4]
        andalso T.shape wC64 = [3] andalso T.shape vC64 = [3, 3]
        andalso T.shape bt = [2, 4, 4]
        andalso relErrF64 (B.matmul (B.matmul (bz, bt), T.transpose2d bz), batA) <= 200.0);
      checkDenseRealSchurEig ("dense 6x6", 6, dense6);
      checkDenseRealSchurEig ("dense 10x10", 10, dense10)
    end

  fun testQzAndEigGen () =
    let
      val aR = T.fromList D.f64 ([4, 4], [
        1.0, 2.0, ~1.0, 0.5,
        ~2.0, 1.0, 3.0, ~1.0,
        0.5, ~1.0, 2.0, 1.5,
        1.0, 0.0, ~0.5, 4.0
      ])
      val bR = T.fromList D.f64 ([4, 4], [
        2.0, 1.0, 0.0, ~0.5,
        0.5, 3.0, 1.0, 0.0,
        ~0.5, 0.0, 2.5, 1.0,
        0.0, 0.5, ~1.0, 3.0
      ])
      val {aa = sQ, bb = tQ, q = qQ, z = zQ, alpha = _, beta = _} = L.qzReal (aR, bR)
      val {alpha = alR, beta = beR, rightVectors = vrR, leftVectors = _} = L.eigGen (aR, bR)
      val aRc = T.cast D.c128 aR
      val bRc = T.cast D.c128 bR
      val eigGenRealMax =
        List.foldl Real.max 0.0 (List.tabulate (4, fn j =>
          let
            val vj = T.slice (vrR, [T.All, T.Idx j])
            val al = T.get (alR, [j])
            val be = T.get (beR, [j])
            val lhs = B.scal ({re = be, im = 0.0}, B.mv (aRc, vj))
            val rhs = B.scal (al, B.mv (bRc, vj))
            val sc = Real.max (1.0, Real.abs be * froF64 aR + cMag al * froF64 bR)
          in
            froC128 (T.sub (lhs, rhs)) / (sc * eps64)
          end))

      (* Singular B pencil -> at least one infinite eigenvalue with beta_i ~ 0 *)
      val bSing = T.fromList D.f64 ([3, 3], [
        2.0, 1.0, 0.0,
        0.0, 3.0, 0.0,
        0.0, 0.0, 0.0
      ])
      val aSing = T.fromList D.f64 ([3, 3], [
        1.0, 0.5, 2.0,
        ~1.0, 4.0, 1.0,
        0.0, 1.0, 5.0
      ])
      val {alpha = alS, beta = beS, rightVectors = vrS, leftVectors = _} = L.eigGen (aSing, bSing)
      val hasInfEig =
        List.exists (fn j =>
          Real.abs (T.get (beS, [j])) <= 1.0e~12 andalso cMag (T.get (alS, [j])) > 0.1)
          [0, 1, 2]
      val singPencilMax =
        List.foldl Real.max 0.0 (List.tabulate (3, fn j =>
          let
            val vj = T.slice (vrS, [T.All, T.Idx j])
            val al = T.get (alS, [j])
            val be = T.get (beS, [j])
            val lhs = B.scal ({re = be, im = 0.0}, B.mv (T.cast D.c128 aSing, vj))
            val rhs = B.scal (al, B.mv (T.cast D.c128 bSing, vj))
            val sc = Real.max (1.0, Real.abs be * froF64 aSing + cMag al * froF64 bSing)
          in
            froC128 (T.sub (lhs, rhs)) / (sc * eps64)
          end))

      (* Complex QZ & eigGenComplex *)
      val aCz = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = ~1.0},
        {re = 0.0, im = 2.0}, {re = 3.0, im = 0.5}
      ])
      val bCz = T.fromList D.c128 ([2, 2], [
        {re = 2.0, im = 0.0}, {re = 1.0, im = 1.0},
        {re = ~0.5, im = 0.5}, {re = 3.0, im = ~1.0}
      ])
      val {aa = sC, bb = tC, q = qC, z = zC, alpha = _, beta = _} = L.qzComplex (aCz, bCz)
      val {alpha = alC, beta = beC, rightVectors = vrC, leftVectors = _} = L.eigGenComplex (aCz, bCz)
      val eigGenCMax =
        List.foldl Real.max 0.0 (List.tabulate (2, fn j =>
          let
            val vj = T.slice (vrC, [T.All, T.Idx j])
            val al = T.get (alC, [j])
            val be = T.get (beC, [j])
            val lhs = B.scal (be, B.mv (aCz, vj))
            val rhs = B.scal (al, B.mv (bCz, vj))
            val sc = Real.max (1.0, cMag be * froC128 aCz + cMag al * froC128 bCz)
          in
            froC128 (T.sub (lhs, rhs)) / (sc * eps64)
          end))
    in
      check ("qzReal reconstruction, orthogonality & triangular forms",
        relErrF64 (B.matmul (B.matmul (qQ, sQ), T.transpose zQ), aR) <= 300.0
        andalso relErrF64 (B.matmul (B.matmul (qQ, tQ), T.transpose zQ), bR) <= 300.0
        andalso relErrF64 (B.matmul (T.transpose qQ, qQ), T.identity D.f64 4) <= 200.0
        andalso relErrF64 (B.matmul (T.transpose zQ, zQ), T.identity D.f64 4) <= 200.0
        andalso isRealQuasiTriangular false sQ andalso isUpperTriangularF64 tQ);
      check ("eigGen residual <= 300 eps", eigGenRealMax <= 300.0);
      check ("eigGen singular B preserves infinite eigenvalue (beta=0)",
        hasInfEig andalso singPencilMax <= 300.0);
      check ("qzComplex & eigGenComplex residuals <= 300 eps",
        relErrC128 (B.matmul (B.matmul (qC, sC), T.conj (T.transpose zC)), aCz) <= 300.0
        andalso relErrC128 (B.matmul (B.matmul (qC, tC), T.conj (T.transpose zC)), bCz) <= 300.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose qC), qC), T.identity D.c128 2) <= 200.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose zC), zC), T.identity D.c128 2) <= 200.0
        andalso isUpperTriangularC128 sC andalso isUpperTriangularC128 tC
        andalso eigGenCMax <= 300.0)
    end

  fun testMatrixFunctionsAndEquations () =
    let
      (* expm: zero, inverse exp(A)exp(-A)=I, commuting exp(A+B)=exp(A)exp(B), large norm > 20 *)
      val z3 = T.zeros D.f64 [3, 3]
      val aMat = T.fromList D.f64 ([3, 3], [
        0.5, ~1.0, 0.2,
        0.3, ~0.4, 0.8,
        ~0.1, 0.2, 0.7
      ])
      val expA = L.expm aMat
      val expNegA = L.expm (T.neg aMat)
      val commA = T.fromList D.f64 ([2, 2], [1.0, 2.0, 0.0, 1.0])
      val commB = T.fromList D.f64 ([2, 2], [3.0, ~1.0, 0.0, 3.0])
      val rot25 = T.fromList D.f64 ([2, 2], [0.0, ~25.0, 25.0, 0.0])
      val expRot25 = L.expm rot25
      val refRot25 = T.fromList D.f64 ([2, 2], [Math.cos 25.0, ~ (Math.sin 25.0), Math.sin 25.0, Math.cos 25.0])
      val aC = T.fromList D.c128 ([2, 2], [
        {re = 0.0, im = 1.0}, {re = 1.0, im = ~0.5},
        {re = 0.5, im = 0.5}, {re = ~0.5, im = 1.0}
      ])
      val expAC = L.expm aC
      val expNegAC = L.expm (T.neg aC)
      val exp32 = L.expm (T.cast D.f32 aMat)
      val exp32Err = froF64 (T.sub (T.cast D.f64 exp32, expA)) / (froF64 expA * eps32)

      (* logm & logmReal: SPD, rotation, negative real eigenvalues *)
      val spd = T.fromList D.f64 ([2, 2], [5.0, 2.0, 2.0, 3.0])
      val logSpd = L.logmReal spd
      val theta = 0.7
      val rotMat = T.fromList D.f64 ([2, 2], [Math.cos theta, ~ (Math.sin theta), Math.sin theta, Math.cos theta])
      val logRot = L.logmReal rotMat
      (* Rotated matrix with negative eigenvalues -2.0 and -3.0 *)
      val qRot = #q (L.qr {mode = L.QrComplete} (T.fromList D.f64 ([2, 2], [1.0, 2.0, ~1.0, 1.0])))
      val negEigReal = B.matmul (B.matmul (qRot, T.fromList D.f64 ([2, 2], [~2.0, 0.0, 0.0, ~3.0])), T.transpose qRot)
      val logNeg = L.logmReal negEigReal
      val logC = L.logm (B.matmul (aC, T.conj (T.transpose aC)))

      (* sqrtm & sqrtmReal: SPD, non-symmetric, negative real eigenvalues *)
      val sqSpd = L.sqrtmReal spd
      val nonSym = T.fromList D.f64 ([2, 2], [4.0, 1.0, 0.0, 9.0])
      val sqNonSym = L.sqrtmReal nonSym
      val sqNeg = L.sqrtmReal negEigReal
      val sqC = L.sqrtm (T.fromList D.c128 ([2, 2], [
        {re = 4.0, im = 1.0}, {re = 1.0, im = 0.5},
        {re = 0.0, im = ~0.5}, {re = 9.0, im = 2.0}
      ]))

      (* matrixPower: k = 0, 1, 4, -2 *)
      val mp0 = L.matrixPower (aMat, 0)
      val mp1 = L.matrixPower (aMat, 1)
      val mp4 = L.matrixPower (aMat, 4)
      val a2 = B.matmul (aMat, aMat)
      val mp4Ref = B.matmul (a2, a2)
      val mpNeg2 = L.matrixPower (aMat, ~2)
      val mpNeg2Ref = L.inv a2

      (* polar Left & Right on square and rectangular 5x3 F64 & C128 *)
      val rect53 = T.tabulate D.f64 ([5, 3], fn [i, j] => Real.fromInt ((i + 1) * (j + 2)) * 0.25 + (if i = j then 1.0 else 0.0) | _ => 0.0)
      val {u = uPolR, p = pPolR} = L.polar {side = B.Right} rect53
      val {u = uPolL, p = pPolL} = L.polar {side = B.Left} aMat
      val {u = uPolCR, p = pPolCR} = L.polar {side = B.Right} aC

      (* sylvester, lyapunovContinuous, lyapunovDiscrete *)
      val sA = T.fromList D.f64 ([3, 3], [~2.0, 1.0, 0.0, 0.0, ~3.0, 1.0, 0.5, 0.0, ~4.0])
      val sB = T.fromList D.f64 ([4, 4], [
        ~1.0, 0.5, 0.0, 0.0,
        ~0.5, ~1.0, 1.0, 0.0,
        0.0, 0.0, ~2.0, 0.5,
        0.0, 0.0, 0.0, ~3.0
      ])
      val sC = T.tabulate D.f64 ([3, 4], fn [i, j] => Real.fromInt (i * 3 - j + 1) | _ => 0.0)
      val sX = L.sylvester (sA, sB, sC)
      val qSym = T.fromList D.f64 ([3, 3], [2.0, 0.5, ~0.2, 0.5, 3.0, 0.4, ~0.2, 0.4, 1.5])
      val lyapC = L.lyapunovContinuous (sA, qSym)
      val stabA = B.scal (0.3, sA) (* spectral radius < 1? wait: sA has diag -2,-3,-4, so 0.1*sA has rho <= 0.45 < 1 *)
      val stabA = B.scal (0.1, sA)
      val lyapD = L.lyapunovDiscrete (stabA, qSym)
      val lyapCC = L.lyapunovContinuous (aC, B.matmul (aC, T.conj (T.transpose aC)))
    in
      check ("expm(0)=I, expm(A)expm(-A)=I, commuting, ||A||>20 scaling-squaring, C128, F32",
        relErrF64 (L.expm z3, T.identity D.f64 3) <= 50.0
        andalso relErrF64 (B.matmul (expA, expNegA), T.identity D.f64 3) <= 100.0
        andalso relErrF64 (L.expm (T.add (commA, commB)), B.matmul (L.expm commA, L.expm commB)) <= 100.0
        andalso relErrF64 (expRot25, refRot25) <= 200.0
        andalso relErrC128 (B.matmul (expAC, expNegAC), T.identity D.c128 2) <= 100.0
        andalso exp32Err <= 100.0);
      check ("logm & logmReal expm(logm(A)) = A (SPD, rotation, negative real eigs, C128)",
        relErrC128 (L.expm logSpd, T.cast D.c128 spd) <= 200.0
        andalso relErrC128 (L.expm logRot, T.cast D.c128 rotMat) <= 200.0
        andalso relErrC128 (L.expm logNeg, T.cast D.c128 negEigReal) <= 300.0
        andalso relErrC128 (L.expm logC, B.matmul (aC, T.conj (T.transpose aC))) <= 300.0);
      check ("sqrtm & sqrtmReal sqrtm(A)^2 = A (SPD, non-sym, negative eigs, C128)",
        relErrC128 (B.matmul (sqSpd, sqSpd), T.cast D.c128 spd) <= 200.0
        andalso relErrC128 (B.matmul (sqNonSym, sqNonSym), T.cast D.c128 nonSym) <= 200.0
        andalso relErrC128 (B.matmul (sqNeg, sqNeg), T.cast D.c128 negEigReal) <= 200.0
        andalso relErrC128 (B.matmul (sqC, sqC), T.fromList D.c128 ([2, 2], [
          {re = 4.0, im = 1.0}, {re = 1.0, im = 0.5},
          {re = 0.0, im = ~0.5}, {re = 9.0, im = 2.0}
        ])) <= 200.0);
      check ("matrixPower k = 0, 1, 4, -2",
        relErrF64 (mp0, T.identity D.f64 3) <= 50.0
        andalso relErrF64 (mp1, aMat) <= 50.0
        andalso relErrF64 (mp4, mp4Ref) <= 100.0
        andalso relErrF64 (mpNeg2, mpNeg2Ref) <= 100.0);
      check ("polar Right rectangular 5x3, Left square, C128",
        relErrF64 (B.matmul (uPolR, pPolR), rect53) <= 200.0
        andalso relErrF64 (B.matmul (T.transpose uPolR, uPolR), T.identity D.f64 3) <= 200.0
        andalso relErrF64 (T.transpose pPolR, pPolR) <= 100.0
        andalso relErrF64 (B.matmul (pPolL, uPolL), aMat) <= 200.0
        andalso relErrF64 (B.matmul (uPolL, T.transpose uPolL), T.identity D.f64 3) <= 200.0
        andalso relErrC128 (B.matmul (uPolCR, pPolCR), aC) <= 200.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose uPolCR), uPolCR), T.identity D.c128 2) <= 200.0);
      check ("sylvester, lyapunovContinuous & lyapunovDiscrete residuals <= 300 eps",
        relErrF64 (T.add (B.matmul (sA, sX), B.matmul (sX, sB)), sC) <= 300.0
        andalso relErrF64 (T.add (B.matmul (sA, lyapC), B.matmul (lyapC, T.transpose sA)), qSym) <= 300.0
        andalso relErrF64 (T.add (T.sub (B.matmul (B.matmul (stabA, lyapD), T.transpose stabA), lyapD), qSym), z3) <= 300.0
        andalso relErrC128 (T.add (B.matmul (aC, lyapCC), B.matmul (lyapCC, T.conj (T.transpose aC))),
                            B.matmul (aC, T.conj (T.transpose aC))) <= 300.0)
    end

  fun testNonFiniteAndM8Backends () =
    let
      val nan = Real.posInf - Real.posInf
      val nanMat = T.fromList D.f64 ([2, 2], [1.0, 0.0, nan, 2.0])
      val infMat = T.fromList D.f64 ([2, 2], [1.0, Real.posInf, 0.0, 2.0])
      val id2 = T.identity D.f64 2
      val cGees = ref 0
      val cGeev = ref 0
      val cGges = ref 0
      val cGgev = ref 0
      val cZgeev = ref 0
      val pure = L.pureBackend
      val mock : L.backend = {
        name = "mock-m8",
        minDim = 3,
        dgetrf = NONE, dpotrf = NONE, dgeqrf = NONE, dgesvd = NONE, dsyevd = NONE,
        dgees = SOME (fn a =>
          (cGees := !cGees + 1;
           let val n = T.dim (a, 0)
           in {t = T.full D.f64 ([n, n], 1.0), z = T.identity D.f64 n, values = T.zeros D.c128 [n]} end)),
        dgeev = SOME (fn a =>
          (cGeev := !cGeev + 1;
           let val n = T.dim (a, 0)
           in {values = T.full D.c128 ([n], {re = 5.0, im = 0.0}), vectors = T.identity D.c128 n} end)),
        dgges = SOME (fn (a, _) =>
          (cGges := !cGges + 1;
           let val n = T.dim (a, 0)
           in {aa = T.identity D.f64 n, bb = T.identity D.f64 n, q = T.identity D.f64 n,
               z = T.identity D.f64 n, alpha = T.zeros D.c128 [n], beta = T.ones D.f64 [n]} end)),
        dggev = SOME (fn (a, _) =>
          (cGgev := !cGgev + 1;
           let val n = T.dim (a, 0)
           in {alpha = T.full D.c128 ([n], {re = 3.0, im = 0.0}), beta = T.ones D.f64 [n],
               rightVectors = T.identity D.c128 n, leftVectors = NONE} end)),
        zgesvd = NONE, zheevd = NONE,
        zgeev = SOME (fn a =>
          (cZgeev := !cZgeev + 1;
           let val n = T.dim (a, 0)
           in {values = T.full D.c128 ([n], {re = 7.0, im = 0.0}), vectors = T.identity D.c128 n} end))
      }
      val m3 = T.identity D.f64 3
      val m3c = T.identity D.c128 3
    in
      expectErr ("schurReal NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.schurReal nanMat);
      expectErr ("eig Inf raises NonFiniteInput", E.NonFiniteInput, fn () => L.eig infMat);
      expectErr ("qzReal NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.qzReal (nanMat, id2));
      expectErr ("expm Inf raises NonFiniteInput", E.NonFiniteInput, fn () => L.expm infMat);
      expectErr ("sylvester NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.sylvester (id2, id2, nanMat));
      L.withBackend mock (fn () =>
        let
          val _ = L.schurReal id2
          val () = check ("below minDim=3 uses pure", !cGees = 0)
          val {t = tM, ...} = L.schurReal m3
          val {values = vM, ...} = L.eig m3
          val _ = L.qzReal (m3, m3)
          val {alpha = alM, ...} = L.eigGen (m3, m3)
          val {values = vzM, ...} = L.eigComplex m3c
        in
          check ("dgees/dgeev/dgges/dggev/zgeev hooks invoked at minDim=3",
            !cGees = 1 andalso Real.== (T.get (tM, [0, 0]), 1.0)
            andalso !cGeev = 1 andalso Real.== (#re (T.get (vM, [0])), 5.0)
            andalso !cGges = 1
            andalso !cGgev = 1 andalso Real.== (#re (T.get (alM, [0])), 3.0)
            andalso !cZgeev = 1 andalso Real.== (#re (T.get (vzM, [0])), 7.0))
        end);
      check ("withBackend restored pureBackend", #name (L.currentBackend ()) = #name pure)
    end

  fun testAuditRegressions () =
    let
      (* 1. matrixPower negative odd exponents k = -3, -5 (quot/rem fix vs SML div) *)
      val aPow = T.fromList D.f64 ([2, 2], [2.0, 1.0, 0.0, 3.0])
      val aInv = L.inv aPow
      val aInv3Ref = B.matmul (B.matmul (aInv, aInv), aInv)
      val aInv5Ref = B.matmul (aInv3Ref, B.matmul (aInv, aInv))
      val mpNeg3 = L.matrixPower (aPow, ~3)
      val mpNeg5 = L.matrixPower (aPow, ~5)

      (* 2. qzReal / qzComplex block-diagonal H with singular B at l > 0 (must not drop 0..l-1) *)
      val aBlk = T.fromList D.f64 ([4, 4], [
        1.0, 0.5, 0.0, 0.0,
        0.5, 2.0, 0.0, 0.0,
        0.0, 0.0, 3.0, 1.0,
        0.0, 0.0, 1.0, 4.0
      ])
      val bBlk = T.fromList D.f64 ([4, 4], [
        1.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0
      ])
      val {aa = aaBlk, bb = bbBlk, q = qBlk, z = zBlk, alpha = alBlk, beta = beBlk} = L.qzReal (aBlk, bBlk)
      val nzBetaBlk = List.length (List.filter (fn x => Real.abs x > 0.1) (T.toList beBlk))
      val {aa = aaBlkC, bb = bbBlkC, q = qBlkC, z = zBlkC, alpha = _, beta = beBlkC} =
        L.qzComplex (T.cast D.c128 aBlk, T.cast D.c128 bBlk)
      val nzBetaBlkC = List.length (List.filter (fn z => cMag z > 0.1) (T.toList beBlkC))

      (* 3. Zero-B and Zero-A QZ fast paths *)
      val z2 = T.zeros D.f64 [2, 2]
      val {aa = aaZB, bb = bbZB, q = qZB, z = zZB, beta = beZB, ...} = L.qzReal (aPow, z2)
      val {aa = aaZA, bb = bbZA, q = qZA, z = zZA, alpha = alZA, ...} = L.qzReal (z2, aPow)

      (* 4. expm overflow-safe 1-norm on nilpotent 1e308 and negative diagonal -1000 *)
      val nilpBig = T.fromList D.f64 ([2, 2], [0.0, 1.0e308, 0.0, 0.0])
      val expNilp = L.expm nilpBig
      val negDiag = T.fromList D.f64 ([2, 2], [~1000.0, 0.0, 0.0, ~1000.0])
      val expNeg = L.expm negDiag

      (* 5. sqrtm on zero matrix succeeds; defective nilpotent [[0, 1], [0, 0]] raises SingularMatrix *)
      val sqZero = L.sqrtmReal z2
      val nilpDef = T.fromList D.f64 ([2, 2], [0.0, 1.0, 0.0, 0.0])

      (* 6. logm extreme scales (1e-305, 1e-20, 1e100) and -0.0 imaginary branch cut *)
      val tiny305 = T.fromList D.f64 ([2, 2], [2.0e~305, 0.0, 0.0, 3.0e~305])
      val log305 = L.logmReal tiny305
      val tiny20 = T.fromList D.f64 ([2, 2], [2.0e~20, 1.0e~20, 0.0, 3.0e~20])
      val log20 = L.logmReal tiny20
      val huge100 = T.fromList D.f64 ([2, 2], [2.0e100, 1.0e100, 0.0, 3.0e100])
      val log100 = L.logmReal huge100
      val negZeroC = T.fromList D.c128 ([1, 1], [{re = ~2.0, im = ~0.0}])
      val logNegZero = L.logm negZeroC

      (* 7. sylvester on 1e-20 scaled Hurwitz matrices (no false SingularMatrix) *)
      val sA20 = T.fromList D.f64 ([2, 2], [~2.0e~20, 1.0e~20, 0.0, ~3.0e~20])
      val sB20 = T.fromList D.f64 ([2, 2], [~1.0e~20, 0.0, 0.0, ~2.0e~20])
      val sC20 = T.fromList D.f64 ([2, 2], [1.0e~20, 0.0, 0.0, 1.0e~20])
      val sX20 = L.sylvester (sA20, sB20, sC20)
      val sRes20 = froF64 (T.sub (T.add (B.matmul (sA20, sX20), B.matmul (sX20, sB20)), sC20))

      (* 8. lyapunovDiscrete 8x8 F64 exercising O(n^3) recurrence *)
      val g0 = Random.fromSeed 0wx4C594150554E4F56
      val (rawA8, g1) = T.randUniform {low = ~0.2, high = 0.2} [8, 8] g0
      val (rawQ8, _) = T.randUniform {low = ~1.0, high = 1.0} [8, 8] g1
      val q8 = T.add (rawQ8, T.transpose rawQ8)
      val x8 = L.lyapunovDiscrete (rawA8, q8)
      val res8 = froF64 (T.add (T.sub (B.matmul (B.matmul (rawA8, x8), T.transpose rawA8), x8), q8))
    in
      check ("matrixPower negative odd exponents k = -3, -5",
        relErrF64 (mpNeg3, aInv3Ref) <= 50.0
        andalso relErrF64 (mpNeg5, aInv5Ref) <= 50.0);
      check ("qzReal & qzComplex block-diagonal H with singular B preserves all 4 blocks",
        relErrF64 (B.matmul (B.matmul (qBlk, aaBlk), T.transpose zBlk), aBlk) <= 300.0
        andalso relErrF64 (B.matmul (B.matmul (qBlk, bbBlk), T.transpose zBlk), bBlk) <= 300.0
        andalso T.shape alBlk = [4] andalso nzBetaBlk = 3
        andalso relErrC128 (B.matmul (B.matmul (qBlkC, aaBlkC), T.conj (T.transpose zBlkC)), T.cast D.c128 aBlk) <= 300.0
        andalso relErrC128 (B.matmul (B.matmul (qBlkC, bbBlkC), T.conj (T.transpose zBlkC)), T.cast D.c128 bBlk) <= 300.0
        andalso nzBetaBlkC = 3);
      check ("qzReal handles B=0 and A=0 pencils exactly",
        relErrF64 (B.matmul (B.matmul (qZB, aaZB), T.transpose zZB), aPow) <= 100.0
        andalso froF64 bbZB <= 1.0e~15 andalso froF64 beZB <= 1.0e~15
        andalso relErrF64 (B.matmul (B.matmul (qZA, bbZA), T.transpose zZA), aPow) <= 100.0
        andalso froF64 aaZA <= 1.0e~15 andalso froC128 alZA <= 1.0e~15);
      check ("expm handles nilpotent 1e308 and -1000*I without Overflow/NaN",
        approx (1.0e~12, T.get (expNilp, [0, 0]), 1.0)
        andalso approx (1.0e~12, T.get (expNilp, [1, 1]), 1.0)
        andalso Real.abs (T.get (expNilp, [0, 1]) - 1.0e308) <= 1.0e296
        andalso froF64 expNeg <= 1.0e~300);
      check ("sqrtm on zero matrix returns zero", froC128 sqZero <= 1.0e~15);
      expectErr ("sqrtm on defective nilpotent [[0,1],[0,0]] raises SingularMatrix",
        E.SingularMatrix, fn () => L.sqrtmReal nilpDef);
      check ("logm extreme scales (1e-305, 1e-20, 1e100) and -0.0 branch cut",
        approx (1.0e~11, #re (T.get (log305, [0, 0])), Math.ln 2.0e~305)
        andalso approx (1.0e~11, #re (T.get (log305, [1, 1])), Math.ln 3.0e~305)
        andalso approx (1.0e~11, #re (T.get (log20, [0, 0])), Math.ln 2.0e~20)
        andalso approx (1.0e~11, #re (T.get (log20, [0, 1])), Math.ln 1.5)
        andalso approx (1.0e~11, #re (T.get (log100, [0, 0])), Math.ln 2.0e100)
        andalso approx (1.0e~11, #re (T.get (log100, [0, 1])), Math.ln 1.5)
        andalso approx (1.0e~12, #re (T.get (logNegZero, [0, 0])), Math.ln 2.0)
        andalso approx (1.0e~12, #im (T.get (logNegZero, [0, 0])), Math.pi));
      check ("sylvester on 1e-20 scaled matrices succeeds with tiny residual",
        sRes20 <= 300.0 * froF64 sC20 * eps64);
      check ("lyapunovDiscrete 8x8 O(n^3) residual <= 500 eps",
        res8 <= 500.0 * froF64 q8 * eps64);
      expectErr ("lyapunovContinuous 1D input raises ShapeMismatch",
        E.ShapeMismatch, fn () => L.lyapunovContinuous (T.ones D.f64 [3], T.ones D.f64 [3]))
    end

  val tests =
    Test.describe "tensor/lapack_qz_func"
      [Test.it "schur-and-eig" testSchurAndEig,
       Test.it "qz-and-eigGen" testQzAndEigGen,
       Test.it "matrix-functions-and-equations" testMatrixFunctionsAndEquations,
       Test.it "nonfinite-and-m8-backends" testNonFiniteAndM8Backends,
       Test.it "audit-regressions" testAuditRegressions]
end

structure TensorLapackQzFuncTestsMain =
  Main (struct val name = "tensor/lapack_qz_func" val tests = TensorLapackQzFuncTests.tests end)
val () = TensorLapackQzFuncTestsMain.main ()
