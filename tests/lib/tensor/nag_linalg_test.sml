(* libraries: test/unit random math/float tensor *)
(* Comprehensive Pillar 2 dense linear algebra, matrix functions, and
   randomized NLA test suite covering Blas (`F06`/`F16`), Lapack
   (`F01`-`F05`/`F07`/`F08`), and RandLinAlg (`F10`) with backward-stability
   bounds, orthogonality checks, SciPy.linalg oracle cross-checks, and
   error/limit bounds. *)
structure TensorNagLinAlgTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure R = RandLinAlg

  val check = Expect.that
  val eps64 = FloatConst.machineEps

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun cApprox (tol : real, a : D.complex128, b : D.complex128) : bool =
    approx (tol, #re a, #re b) andalso approx (tol, #im a, #im b)

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun froC128 (a : T.c128) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (T.absC128 a))

  fun expectErr (label : string, codeExpected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label, fn E.Error {code, ...} => code = codeExpected | _ => false, f)

  (* ---- 1. P2.M1: Banded/Packed BLAS L2, Modified Givens & F16 Extended BLAS ---- *)

  fun testBlasBandedPackedAndF16 () : unit =
    let
      (* Modified Givens rotmg / rotm invariants *)
      val d1 = 2.5 and d2 = 4.0 and x1 = 3.0 and y1 = ~1.5
      val {d1 = d1', d2 = d2', x1 = x1', params} = B.rotmg {d1 = d1, d2 = d2, x1 = x1, y1 = y1}
      val xv = T.fromList D.f64 ([3], [x1, 1.0, ~2.0])
      val yv = T.fromList D.f64 ([3], [y1, 0.5, 3.0])
      val (xOut, yOut) = B.rotm {params = params, x = xv, y = yv}
      val () = check ("rotmg/rotm eliminates y[0]", approx (1.0e~12, T.get (yOut, [0]), 0.0))
      val () = check ("rotmg/rotm updates x[0] to x1'", approx (1.0e~12, T.get (xOut, [0]), x1'))
      (* Check weighted norm invariance d1*x^2 + d2*y^2 = d1'*x'^2 + d2'*y'^2 *)
      val lhs0 = d1 * x1 * x1 + d2 * y1 * y1
      val rhs0 = d1' * T.get (xOut, [0]) * T.get (xOut, [0]) + d2' * T.get (yOut, [0]) * T.get (yOut, [0])
      val lhs1 = d1 * 1.0 * 1.0 + d2 * 0.5 * 0.5
      val rhs1 = d1' * T.get (xOut, [1]) * T.get (xOut, [1]) + d2' * T.get (yOut, [1]) * T.get (yOut, [1])
      val () = check ("rotmg weighted norm invariant #0", approx (1.0e~12, lhs0, rhs0))
      val () = check ("rotmg weighted norm invariant #1", approx (1.0e~12, lhs1, rhs1))

      (* General banded gbmv (NoTrans and Trans) *)
      val aFull = T.fromList D.f64 ([4, 4], [
        2.0, 1.0, 0.0, 0.0,
        ~1.0, 3.0, 2.0, 0.0,
        0.5, ~2.0, 4.0, 1.5,
        0.0, 0.25, ~1.0, 5.0
      ])
      val ab = L.fullToBanded {kl = 2, ku = 1} aFull
      val x4 = T.fromList D.f64 ([4], [1.0, ~2.0, 0.5, 3.0])
      val y4 = T.fromList D.f64 ([4], [0.5, 1.0, ~1.0, 2.0])
      val rGbN = B.gbmv {trans = B.NoTrans, alpha = 2.0, a = ab, x = x4, beta = ~0.5, y = SOME y4}
      val rRefN = B.gemv {trans = B.NoTrans, alpha = 2.0, a = aFull, x = x4, beta = ~0.5, y = SOME y4}
      val rGbT = B.gbmv {trans = B.Trans, alpha = 1.5, a = ab, x = x4, beta = 1.0, y = SOME y4}
      val rRefT = B.gemv {trans = B.Trans, alpha = 1.5, a = aFull, x = x4, beta = 1.0, y = SOME y4}
      val () = check ("gbmv NoTrans matches gemv", froF64 (T.sub (rGbN, rRefN)) < 1.0e~13)
      val () = check ("gbmv Trans matches gemv", froF64 (T.sub (rGbT, rRefT)) < 1.0e~13)

      (* Symmetric banded sbmv, triangular banded tbmv / tbsv *)
      val sFull = T.fromList D.f64 ([4, 4], [
        4.0, ~1.0, 0.5, 0.0,
        ~1.0, 5.0, ~1.0, 0.25,
        0.5, ~1.0, 6.0, ~1.5,
        0.0, 0.25, ~1.5, 7.0
      ])
      val sbU = L.fullToSymBanded {uplo = L.Upper, k = 2} sFull
      val sbL = L.fullToSymBanded {uplo = L.Lower, k = 2} sFull
      val ySbU = B.sbmv {alpha = 1.0, a = sbU, x = x4, beta = 0.0, y = NONE}
      val ySbL = B.sbmv {alpha = 1.0, a = sbL, x = x4, beta = 0.0, y = NONE}
      val ySRef = B.mv (sFull, x4)
      val () = check ("sbmv Upper matches dense", froF64 (T.sub (ySbU, ySRef)) < 1.0e~13)
      val () = check ("sbmv Lower matches dense", froF64 (T.sub (ySbL, ySRef)) < 1.0e~13)
      val tbProd = B.tbmv {trans = B.NoTrans, diag = B.NonUnit} (sbU, x4)
      val tbSol = B.tbsv {trans = B.NoTrans, diag = B.NonUnit} (sbU, tbProd)
      val () = check ("tbsv(tbmv(x)) roundtrip Upper", froF64 (T.sub (tbSol, x4)) < 1.0e~13)
      val tbProdL = B.tbmv {trans = B.Trans, diag = B.NonUnit} (sbL, x4)
      val tbSolL = B.tbsv {trans = B.Trans, diag = B.NonUnit} (sbL, tbProdL)
      val () = check ("tbsv(tbmv(x)) roundtrip Lower Trans", froF64 (T.sub (tbSolL, x4)) < 1.0e~13)

      (* Complex Hermitian banded hbmv *)
      val hFull = T.fromList D.c128 ([3, 3], [
        {re = 4.0, im = 0.0}, {re = 1.0, im = ~2.0}, {re = 0.0, im = 0.0},
        {re = 1.0, im = 2.0}, {re = 5.0, im = 0.0}, {re = ~1.0, im = 0.5},
        {re = 0.0, im = 0.0}, {re = ~1.0, im = ~0.5}, {re = 6.0, im = 0.0}
      ])
      val hbU = L.fullToSymBanded {uplo = L.Upper, k = 1} hFull
      val xc = T.fromList D.c128 ([3], [{re = 1.0, im = 1.0}, {re = ~0.5, im = 2.0}, {re = 0.25, im = ~1.0}])
      val yhB = B.hbmv {alpha = {re = 1.0, im = 0.0}, a = hbU, x = xc, beta = {re = 0.0, im = 0.0}, y = NONE}
      val yhRef = B.mv (hFull, xc)
      val () = check ("hbmv Upper matches dense Hermitian", froC128 (T.sub (yhB, yhRef)) < 1.0e~13)

      (* Packed BLAS L2: spmv, hpmv, tpmv, tpsv, spr, hpr, spr2, hpr2 *)
      val apU = L.fullToPacked {uplo = L.Upper} sFull
      val apL = L.fullToPacked {uplo = L.Lower} sFull
      val () = check ("spmv Upper matches dense", froF64 (T.sub (B.spmv {alpha = 1.0, ap = apU, x = x4, beta = 0.0, y = NONE}, ySRef)) < 1.0e~13)
      val () = check ("spmv Lower matches dense", froF64 (T.sub (B.spmv {alpha = 1.0, ap = apL, x = x4, beta = 0.0, y = NONE}, ySRef)) < 1.0e~13)
      val tpSol = B.tpsv {trans = B.NoTrans, diag = B.NonUnit} (apL, B.tpmv {trans = B.NoTrans, diag = B.NonUnit} (apL, x4))
      val () = check ("tpsv(tpmv(x)) roundtrip Lower", froF64 (T.sub (tpSol, x4)) < 1.0e~13)
      val apUpd1 = B.spr {alpha = 2.0, x = x4, ap = apU}
      val sRefUpd1 = B.syr {uplo = B.Upper, alpha = 2.0, x = x4, a = sFull}
      val () = check ("spr matches syr", froF64 (T.sub (L.packedToFull {kind = L.PackSymmetric} apUpd1,
        L.packedToFull {kind = L.PackSymmetric} (L.fullToPacked {uplo = L.Upper} sRefUpd1))) < 1.0e~13)
      val apUpd2 = B.spr2 {alpha = 1.5, x = x4, y = y4, ap = apL}
      val sRefUpd2 = B.syr2 {uplo = B.Lower, alpha = 1.5, x = x4, y = y4, a = sFull}
      val () = check ("spr2 matches syr2", froF64 (T.sub (L.packedToFull {kind = L.PackSymmetric} apUpd2,
        L.packedToFull {kind = L.PackSymmetric} (L.fullToPacked {uplo = L.Lower} sRefUpd2))) < 1.0e~13)
      val hpU = L.fullToPacked {uplo = L.Upper} hFull
      val () = check ("hpmv matches dense", froC128 (T.sub (B.hpmv {alpha = {re = 1.0, im = 0.0}, ap = hpU, x = xc, beta = {re = 0.0, im = 0.0}, y = NONE}, yhRef)) < 1.0e~13)
      val hpR1 = B.hpr {alpha = 2.0, x = xc, ap = hpU}
      val hRefR1 = B.her {uplo = B.Upper, alpha = 2.0, x = xc, a = hFull}
      val () = check ("hpr matches her", froC128 (T.sub (L.packedToFull {kind = L.PackHermitian} hpR1,
        L.packedToFull {kind = L.PackHermitian} (L.fullToPacked {uplo = L.Upper} hRefR1))) < 1.0e~13)
      val hpR2 = B.hpr2 {alpha = {re = 1.0, im = 0.5}, x = xc, y = xc, ap = hpU}
      val hRefR2 = B.her2 {uplo = B.Upper, alpha = {re = 1.0, im = 0.5}, x = xc, y = xc, a = hFull}
      val () = check ("hpr2 matches her2", froC128 (T.sub (L.packedToFull {kind = L.PackHermitian} hpR2,
        L.packedToFull {kind = L.PackHermitian} (L.fullToPacked {uplo = L.Upper} hRefR2))) < 1.0e~13)

      (* F16 Extended precision dotEx / gemvEx (catastrophic cancellation test!) *)
      val cancelX = T.fromList D.f64 ([4], [1.0e16, 1.0, ~1.0e16, 2.0])
      val cancelY = T.fromList D.f64 ([4], [1.0, 1.0, 1.0, 1.0])
      val dEx2 = B.dotEx {prec = B.PrecDouble} (cancelX, cancelY)
      val dExE = B.dotEx {prec = B.PrecExact} (cancelX, cancelY)
      val () = check ("F16 dotEx PrecDouble cancels 1e16 exactly", approx (1.0e~14, dEx2, 3.0))
      val () = check ("F16 dotEx PrecExact cancels 1e16 exactly", Real.== (dExE, 3.0))
      val matEx = T.fromList D.f64 ([2, 4], [1.0e16, 1.0, ~1.0e16, 2.0, 1.0, 2.0, 3.0, 4.0])
      val mvEx = B.gemvEx {trans = B.NoTrans, alpha = 1.0, a = matEx, x = cancelY, beta = 0.0, y = NONE, prec = B.PrecExact}
      val () = check ("F16 gemvEx cancels 1e16 row exactly", approx (1.0e~14, T.get (mvEx, [0]), 3.0) andalso approx (1.0e~14, T.get (mvEx, [1]), 10.0))
      val dcEx = B.dotComplexEx {conj = true, prec = B.PrecExact} (xc, xc)
      val () = check ("F16 dotComplexEx conj exact real", approx (1.0e~13, #re dcEx, 7.3125) andalso approx (1.0e~14, #im dcEx, 0.0))
      val mvCEx = B.gemvComplexEx {trans = B.NoTrans, alpha = {re = 1.0, im = 0.0}, a = hFull, x = xc,
                                   beta = {re = 0.0, im = 0.0}, y = NONE, prec = B.PrecDouble}
      val () = check ("F16 gemvComplexEx matches dense", froC128 (T.sub (mvCEx, yhRef)) < 1.0e~13)
      val scMat = B.geScale {alpha = 2.0, beta = ~1.0, a = sFull, b = SOME sFull}
      val () = check ("F16 geScale 2A - A = A", froF64 (T.sub (scMat, sFull)) < 1.0e~14)
      val diagSc = B.geScaleDiag {side = B.Left, d = T.fromList D.f64 ([4], [2.0, 2.0, 2.0, 2.0]), a = sFull}
      val () = check ("F16 geScaleDiag Left", froF64 (T.sub (diagSc, B.scal (2.0, sFull))) < 1.0e~14)

      (* F16 norms, scaling, integer vector ops *)
      val () = check ("geNorm Max", approx (1.0e~14, B.geNorm B.MatNormMax sFull, 7.0))
      val () = check ("geNorm One", approx (1.0e~14, B.geNorm B.MatNormOne sFull, 9.0))
      val () = check ("geNorm Inf", approx (1.0e~14, B.geNorm B.MatNormInf sFull, 9.0))
      val iv = T.fromList D.i64 ([4], [Int64.fromInt 3, Int64.fromInt (~7), Int64.fromInt 5, Int64.fromInt (~2)])
      val jv = T.fromList D.i64 ([4], [Int64.fromInt 1, Int64.fromInt 2, Int64.fromInt (~1), Int64.fromInt 4])
      val () = check ("intSum", B.intSum iv = Int64.fromInt (~1))
      val () = check ("intAsum", B.intAsum iv = Int64.fromInt 17)
      val () = check ("intMaxVal", #index (B.intMaxVal iv) = 2 andalso #value (B.intMaxVal iv) = Int64.fromInt 5)
      val () = check ("intMinVal", #index (B.intMinVal iv) = 1 andalso #value (B.intMinVal iv) = Int64.fromInt (~7))
      val () = check ("intIamax", B.intIamax iv = 1)
      val () = check ("intDot", B.intDot (iv, jv) = Int64.fromInt (~24))
      val () = check ("intAxpy[1]", T.get (B.intAxpy {alpha = Int64.fromInt 2, x = iv, y = jv}, [1]) = Int64.fromInt (~12))
      val () = check ("intScal[2]", T.get (B.intScal (Int64.fromInt 3, iv), [2]) = Int64.fromInt 15)
    in () end

  (* ---- 2. P2.M2: RFP, Banded/Packed Factorizations, Expert Solvers, Toeplitz, Orth & Updates ---- *)

  fun testCoreExtensions () : unit =
    let
      (* RFP roundtrips for even n=4 and odd n=5, Upper/Lower, NoTrans/Trans *)
      val sym4 = T.fromList D.f64 ([4, 4], [
        4.0, 1.0, ~0.5, 0.2,
        1.0, 5.0, 0.3, ~0.4,
        ~0.5, 0.3, 6.0, 0.8,
        0.2, ~0.4, 0.8, 7.0
      ])
      val sym5 = T.fromList D.f64 ([5, 5], [
        5.0, 1.0, 0.2, ~0.1, 0.3,
        1.0, 6.0, ~0.4, 0.5, ~0.2,
        0.2, ~0.4, 7.0, 0.6, 0.1,
        ~0.1, 0.5, 0.6, 8.0, ~0.3,
        0.3, ~0.2, 0.1, ~0.3, 9.0
      ])
      val () = check ("RFP even Lower NoTrans roundtrip",
        froF64 (T.sub (L.rfpToFull {kind = L.PackSymmetric} (L.fullToRfp {transr = B.NoTrans, uplo = L.Lower} sym4), sym4)) < 1.0e~14)
      val () = check ("RFP even Upper Trans roundtrip",
        froF64 (T.sub (L.rfpToFull {kind = L.PackSymmetric} (L.fullToRfp {transr = B.Trans, uplo = L.Upper} sym4), sym4)) < 1.0e~14)
      val () = check ("RFP odd Lower NoTrans roundtrip",
        froF64 (T.sub (L.rfpToFull {kind = L.PackSymmetric} (L.fullToRfp {transr = B.NoTrans, uplo = L.Lower} sym5), sym5)) < 1.0e~14)
      val () = check ("RFP odd Upper Trans roundtrip",
        froF64 (T.sub (L.rfpToFull {kind = L.PackSymmetric} (L.fullToRfp {transr = B.Trans, uplo = L.Upper} sym5), sym5)) < 1.0e~14)

      (* Banded Cholesky pbtrf / pbtrs & bandedSlogdet / bandedSpdSlogdet *)
      val spdBand = T.fromList D.f64 ([4, 4], [
        4.0, ~1.0, 0.25, 0.0,
        ~1.0, 5.0, ~1.0, 0.25,
        0.25, ~1.0, 6.0, ~1.0,
        0.0, 0.25, ~1.0, 7.0
      ])
      val rhs4 = T.fromList D.f64 ([4], [1.0, ~2.0, 3.0, 4.0])
      val sbL = L.fullToSymBanded {uplo = L.Lower, k = 2} spdBand
      val sbU = L.fullToSymBanded {uplo = L.Upper, k = 2} spdBand
      val xPbL = L.pbtrs (L.pbtrf sbL, rhs4)
      val xPbU = L.pbtrs (L.pbtrf sbU, rhs4)
      val () = check ("pbtrf/pbtrs Lower residual", froF64 (T.sub (B.mv (spdBand, xPbL), rhs4)) < 1.0e~13)
      val () = check ("pbtrf/pbtrs Upper residual", froF64 (T.sub (B.mv (spdBand, xPbU), rhs4)) < 1.0e~13)
      val refSlog = L.slogdet spdBand
      val bSpdLog = L.bandedSpdSlogdet sbL
      val {sign = bSgn, logabsdet = bLog} = L.bandedSlogdet (L.fullToBanded {kl = 2, ku = 2} spdBand)
      val () = check ("bandedSpdSlogdet matches slogdet", approx (1.0e~12, bSpdLog, T.item (#logabsdet refSlog)))
      val () = check ("bandedSlogdet matches slogdet", approx (1.0e~12, bLog, T.item (#logabsdet refSlog)) andalso approx (1.0e~12, bSgn, T.item (#sign refSlog)))

      (* Packed Cholesky pptrf/pptrs and Packed Bunch-Kaufman sptrf/sptrs + hptrf/hptrs *)
      val xPp = L.pptrs (L.pptrf (L.fullToPacked {uplo = L.Lower} sym4), rhs4)
      val () = check ("pptrf/pptrs Lower residual", froF64 (T.sub (B.mv (sym4, xPp), rhs4)) < 1.0e~13)
      (* Indefinite symmetric matrix with zero diagonals forcing 2x2 Bunch-Kaufman pivots! *)
      val indef = T.fromList D.f64 ([4, 4], [
        0.0, 2.0, 1.0, ~1.0,
        2.0, 0.0, ~2.0, 3.0,
        1.0, ~2.0, 0.0, 4.0,
        ~1.0, 3.0, 4.0, 1.0
      ])
      val xSpL = L.sptrs (L.sptrf (L.fullToPacked {uplo = L.Lower} indef), rhs4)
      val xSpU = L.sptrs (L.sptrf (L.fullToPacked {uplo = L.Upper} indef), rhs4)
      val () = check ("sptrf/sptrs Lower indefinite residual", froF64 (T.sub (B.mv (indef, xSpL), rhs4)) < 1.0e~12)
      val () = check ("sptrf/sptrs Upper indefinite residual", froF64 (T.sub (B.mv (indef, xSpU), rhs4)) < 1.0e~12)
      val hermIndef = T.fromList D.c128 ([3, 3], [
        {re = 0.0, im = 0.0}, {re = 1.0, im = ~2.0}, {re = 2.0, im = 1.0},
        {re = 1.0, im = 2.0}, {re = 0.0, im = 0.0}, {re = ~1.0, im = 3.0},
        {re = 2.0, im = ~1.0}, {re = ~1.0, im = ~3.0}, {re = 1.0, im = 0.0}
      ])
      val bC3 = T.fromList D.c128 ([3], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 0.5}, {re = ~1.0, im = 3.0}])
      val xHp = L.hptrs (L.hptrf (L.fullToPacked {uplo = L.Lower} hermIndef), bC3)
      val xHpU = L.hptrs (L.hptrf (L.fullToPacked {uplo = L.Upper} hermIndef), bC3)
      val () = check ("hptrf/hptrs Lower Hermitian indefinite residual", froC128 (T.sub (B.mv (hermIndef, xHp), bC3)) < 1.0e~12)
      val () = check ("hptrf/hptrs Upper Hermitian indefinite residual", froC128 (T.sub (B.mv (hermIndef, xHpU), bC3)) < 1.0e~12)

      (* Equilibration, Hager-Higham gecon/pocon, and Expert gesvx/posvx/sysvx *)
      val badlyScaled = T.fromList D.f64 ([3, 3], [
        1.0e6, 2.0e6, ~1.0e6,
        1.0e~6, 3.0e~6, 2.0e~6,
        2.0, ~1.0, 5.0
      ])
      val bBad = T.fromList D.f64 ([3], [1.0e6, 6.0e~6, 6.0])
      val {rowcnd, colcnd, ...} = L.geequ badlyScaled
      val () = check ("geequ detects poor row scaling", rowcnd < 1.0e~10 andalso colcnd > 0.0)
      val geRes = L.gesvx {equilibrate = true} (badlyScaled, bBad)
      val () = check ("gesvx equilibrates badly scaled matrix", #equilibrated geRes)
      val () = check ("gesvx backward error tiny", T.get (#berr geRes, [0]) < 1.0e~13)
      val () = check ("gesvx residual accurate", froF64 (T.sub (B.mv (badlyScaled, #solution geRes), bBad)) < 1.0e~6)
      val poRes = L.posvx {uplo = L.Lower, equilibrate = true} (sym4, rhs4)
      val () = check ("posvx residual accurate", froF64 (T.sub (B.mv (sym4, #solution poRes), rhs4)) < 1.0e~13)
      val () = check ("posvx rcond matches pocon", approx (1.0e~10, #rcond poRes, L.pocon {uplo = L.Lower} sym4))
      val syRes = L.sysvx {uplo = L.Upper} (indef, rhs4)
      val () = check ("sysvx residual accurate", froF64 (T.sub (B.mv (indef, #solution syRes), rhs4)) < 1.0e~12)
      (* Regression: 12x12 zero-diagonal symmetric indefinite Thin-Plate Spline
         saddle-point system (9 2D centers + 3 affine polynomial terms). This
         exercises multi-step 2x2 Bunch-Kaufman row swaps after prior columns
         are factored in packedBkFactor2D (both Lower and Upper). *)
      val tpsPts =
        [(0.0, 0.0), (0.5, 0.0), (1.0, 0.0),
         (0.0, 0.5), (0.5, 0.5), (1.0, 0.5),
         (0.0, 1.0), (0.5, 1.0), (1.0, 1.0)]
      fun tpsPhi (dx : real, dy : real) : real =
        let val r2 = dx * dx + dy * dy
        in if r2 <= 0.0 then 0.0 else 0.5 * r2 * Math.ln r2 end
      val tpsMat =
        T.tabulate D.f64 ([12, 12], fn [i, j] =>
          if i < 9 andalso j < 9 then
            let val (xi, yi) = List.nth (tpsPts, i)
                val (xj, yj) = List.nth (tpsPts, j)
            in tpsPhi (xi - xj, yi - yj) end
          else if i < 9 andalso j >= 9 then
            let val (xi, yi) = List.nth (tpsPts, i)
            in case j - 9 of 0 => 1.0 | 1 => xi | _ => yi end
          else if i >= 9 andalso j < 9 then
            let val (xj, yj) = List.nth (tpsPts, j)
            in case i - 9 of 0 => 1.0 | 1 => xj | _ => yj end
          else 0.0
        | _ => 0.0)
      val tpsRhs =
        T.tabulate D.f64 ([12], fn [i] =>
          if i < 9 then
            let val (x, y) = List.nth (tpsPts, i)
            in x * x + y * y + 0.3 * x * y + 0.2 end
          else 0.0
        | _ => 0.0)
      val tpsSolL = L.sysvx {uplo = L.Lower} (tpsMat, tpsRhs)
      val tpsSolU = L.sysvx {uplo = L.Upper} (tpsMat, tpsRhs)
      val () = check ("sysvx 12x12 zero-diagonal TPS Lower residual < 1e-12",
        froF64 (T.sub (B.mv (tpsMat, #solution tpsSolL), tpsRhs)) < 1.0e~12)
      val () = check ("sysvx 12x12 zero-diagonal TPS Upper residual < 1e-12",
        froF64 (T.sub (B.mv (tpsMat, #solution tpsSolU), tpsRhs)) < 1.0e~12)
      val () = check ("gecon > 0 on nonsingular", L.gecon {norm = L.NormOne} sym4 > 0.1)

      (* Toeplitz Levinson-Durbin & Trench vs SciPy.linalg.solve_toeplitz *)
      val tc = T.fromList D.f64 ([4], [4.0, 1.0, ~0.5, 0.25])
      val tr = T.fromList D.f64 ([4], [4.0, ~0.75, 0.2, 0.1])
      val tb = T.fromList D.f64 ([4], [1.0, ~2.0, 3.0, 0.5])
      val xToep = L.solveToeplitz {firstCol = tc, firstRow = SOME tr, rhs = tb}
      val xToepSciPy = T.fromList D.f64 ([4], [0.14198446900313968, ~0.3720399520405369, 0.8346860702217992, ~0.1390505408732131])
      val () = check ("solveToeplitz nonsymmetric matches SciPy", froF64 (T.sub (xToep, xToepSciPy)) < 1.0e~13)
      val tInv = L.invToeplitz {firstCol = tc, firstRow = SOME tr}
      val () = check ("invToeplitz row 0 matches SciPy",
        approx (1.0e~13, T.get (tInv, [0, 0]), 0.239286882129783) andalso
        approx (1.0e~13, T.get (tInv, [0, 3]), ~0.008483826973741929))
      val () = check ("invToeplitz row 2 matches SciPy",
        approx (1.0e~13, T.get (tInv, [2, 0]), 0.03700641497696403) andalso
        approx (1.0e~13, T.get (tInv, [2, 2]), 0.22871665900130528))
      val xToepSym = L.solveToeplitz {firstCol = tc, firstRow = NONE, rhs = tb}
      val tSymInv = L.invToeplitz {firstCol = tc, firstRow = NONE}
      val () = check ("solveToeplitz symmetric matches invToeplitz * b",
        froF64 (T.sub (xToepSym, B.mv (tSymInv, tb))) < 1.0e~13)

      (* Orthogonalization orth (MGS+Reorth & Householder) on rank-deficient matrix *)
      val rkDef = T.fromList D.f64 ([4, 3], [
        1.0, 2.0, 3.0,
        2.0, 1.0, 3.0,
        3.0, 0.0, 3.0,
        4.0, ~1.0, 3.0
      ])
      val {q = qMgs, rank = rMgs} = L.orth {method = L.OrthMgsReorth, tol = NONE} rkDef
      val {q = qHh, rank = rHh} = L.orth {method = L.OrthHouseholder, tol = NONE} rkDef
      val () = check ("orth MGS rank = 2", rMgs = 2)
      val () = check ("orth Householder rank = 2", rHh = 2)
      val () = check ("orth MGS Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose qMgs, qMgs), T.identity D.f64 2)) < 1.0e~13)
      val () = check ("orth Householder Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose qHh, qHh), T.identity D.f64 2)) < 1.0e~13)

      (* Cholesky rank-1 update & orthogonal downdate *)
      val l0 = L.cholesky {uplo = L.Lower} sym4
      val uVec = T.fromList D.f64 ([4], [0.5, ~0.4, 0.3, 0.2])
      val lUp = L.cholUpdate {uplo = L.Lower} (l0, uVec)
      val aPlus = T.add (sym4, B.ger {alpha = 1.0, x = uVec, y = uVec, a = NONE})
      val () = check ("cholUpdate L L^T = A + u u^T", froF64 (T.sub (B.matmul (lUp, T.transpose lUp), aPlus)) < 1.0e~13)
      val lDn = L.cholDowndate {uplo = L.Lower} (lUp, uVec)
      val () = check ("cholDowndate recovers A", froF64 (T.sub (B.matmul (lDn, T.transpose lDn), sym4)) < 1.0e~12)
      val rChol0 = L.cholesky {uplo = L.Upper} sym4
      val rUp = L.cholUpdate {uplo = L.Upper} (rChol0, uVec)
      val rDn = L.cholDowndate {uplo = L.Upper} (rUp, uVec)
      val () = check ("cholUpdate/Downdate Upper roundtrip", froF64 (T.sub (B.matmul (T.transpose rDn, rDn), sym4)) < 1.0e~12)

      (* DGKS QR rank-1 update (full & economy), column insert & column delete *)
      val aRect = T.fromList D.f64 ([5, 3], [
        1.0, 2.0, ~1.0,
        0.5, ~1.0, 2.0,
        2.0, 0.5, 1.0,
        ~1.0, 1.5, 0.5,
        0.2, ~0.3, 1.5
      ])
      val {q = q0, r = r0} = L.qr {mode = L.QrComplete} aRect
      val u5 = T.fromList D.f64 ([5], [1.0, ~0.5, 0.3, 2.0, ~1.0])
      val v3 = T.fromList D.f64 ([3], [0.4, ~0.7, 1.2])
      val {q = q1, r = r1} = L.qrUpdate {q = q0, r = r0, u = u5, v = v3}
      val aUpd = T.add (aRect, B.ger {alpha = 1.0, x = u5, y = v3, a = NONE})
      val () = check ("qrUpdate Q R = A + u v^T", froF64 (T.sub (B.matmul (q1, r1), aUpd)) < 1.0e~12)
      val () = check ("qrUpdate Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose q1, q1), T.identity D.f64 5)) < 1.0e~12)
      val {q = qRed, r = rRed} = L.qr {mode = L.QrReduced} aRect
      val {q = qRed1, r = rRed1} = L.qrUpdate {q = qRed, r = rRed, u = u5, v = v3}
      val () = check ("qrUpdate economy Q R = A + u v^T", froF64 (T.sub (B.matmul (qRed1, rRed1), aUpd)) < 1.0e~12)
      val () = check ("qrUpdate economy Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose qRed1, qRed1), T.identity D.f64 3)) < 1.0e~12)
      val {q = qIns, r = rIns} = L.qrInsertCol {q = q0, r = r0, col = 1, v = u5}
      val {q = qDel, r = rDel} = L.qrDeleteCol {q = qIns, r = rIns, col = 1}
      val () = check ("qrDeleteCol(qrInsertCol) recovers A", froF64 (T.sub (B.matmul (qDel, rDel), aRect)) < 1.0e~12)
    in () end

  (* ---- 3. P2.M3: GQR/GRQ, GGLSE/GGGLM, GSVD, SBEV, STEVR, SYEVR, TRSEN/TGSEN, TRSNA, QEP/PEP ---- *)

  fun testSpectralAndQzExtensions () : unit =
    let
      (* GQR / GRQ / GGLSE / GGGLM *)
      val aLs = T.fromList D.f64 ([4, 4], [
        1.0, 2.0, ~1.0, 0.5,
        0.5, ~1.0, 2.0, 1.0,
        2.0, 0.0, 1.0, ~1.5,
        ~1.0, 1.5, 0.5, 2.0
      ])
      val bLs = T.fromList D.f64 ([2, 4], [
        1.0, 1.0, 1.0, 1.0,
        1.0, ~1.0, 2.0, 0.0
      ])
      val cLs = T.fromList D.f64 ([4], [1.0, 2.0, ~1.0, 3.0])
      val dLs = T.fromList D.f64 ([2], [2.0, 1.0])
      val xLse = L.gglse {a = aLs, b = bLs, c = cLs, d = dLs}
      val xLseRef = T.fromList D.f64 ([4], [0.0893262679788044, 0.2233156699470092, 0.5669947009841023, 1.1203633610900838])
      val () = check ("gglse satisfies B x = d", froF64 (T.sub (B.mv (bLs, xLse), dLs)) < 1.0e~13)
      val () = check ("gglse matches SciPy KKT solution", froF64 (T.sub (xLse, xLseRef)) < 1.0e~12)

      val aGlm = T.fromList D.f64 ([4, 2], [1.0, 0.5, 0.0, 1.0, 2.0, ~1.0, ~0.5, 1.5])
      val bGlm = T.fromList D.f64 ([4, 3], [1.0, 0.0, 0.5, 0.0, 1.0, ~0.5, 0.5, 0.5, 1.0, ~0.2, 0.3, 0.8])
      val dGlm = T.fromList D.f64 ([4], [1.0, ~1.0, 2.0, 0.5])
      val {x = xGlm, y = yGlm} = L.ggglm {a = aGlm, b = bGlm, d = dGlm}
      val () = check ("ggglm satisfies A x + B y = d", froF64 (T.sub (T.add (B.mv (aGlm, xGlm), B.mv (bGlm, yGlm)), dGlm)) < 1.0e~12)

      (* Generalized SVD ggsvd3 *)
      val aGsvd = T.fromList D.f64 ([4, 3], [
        1.0, 2.0, 3.0,
        4.0, 5.0, 6.0,
        7.0, 8.0, 10.0,
        ~1.0, 2.0, 1.0
      ])
      val bGsvd = T.fromList D.f64 ([2, 3], [
        1.0, ~1.0, 2.0,
        0.5, 2.0, ~1.0
      ])
      val {u = uG, v = vG, q = qG, c = cG, s = sG, r = rG, k = kG, l = lG} = L.ggsvd3 (aGsvd, bGsvd)
      val kl = kG + lG
      val () = check ("ggsvd3 U^T U = I", froF64 (T.sub (B.matmul (T.transpose uG, uG), T.identity D.f64 4)) < 1.0e~12)
      val () = check ("ggsvd3 V^T V = I", froF64 (T.sub (B.matmul (T.transpose vG, vG), T.identity D.f64 2)) < 1.0e~12)
      val () = check ("ggsvd3 Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose qG, qG), T.identity D.f64 3)) < 1.0e~12)
      val d1G = T.tabulate D.f64 ([4, kl], fn [i, j] => if i = j andalso i < kl then T.get (cG, [i]) else 0.0 | _ => 0.0)
      val d2G = T.tabulate D.f64 ([2, kl], fn [i, j] => if j >= kG andalso i = j - kG then T.get (sG, [j]) else 0.0 | _ => 0.0)
      val recA = B.matmul (B.matmul (uG, d1G), B.matmul (rG, T.transpose qG))
      val recB = B.matmul (B.matmul (vG, d2G), B.matmul (rG, T.transpose qG))
      val () = check ("ggsvd3 reconstructs A", froF64 (T.sub (recA, aGsvd)) < 1.0e~11)
      val () = check ("ggsvd3 reconstructs B", froF64 (T.sub (recB, bGsvd)) < 1.0e~11)
      val csOk = List.all (fn i =>
        let val ci = T.get (cG, [i]) val si = T.get (sG, [i])
        in approx (1.0e~12, ci * ci + si * si, 1.0) end) (List.tabulate (kl, fn i => i))
      val () = check ("ggsvd3 c_i^2 + s_i^2 = 1", csOk)

      (* Banded symmetric EVD sbev vs SciPy eigvals_banded *)
      val abBandData = T.fromList D.f64 ([3, 5], [
        4.0, 5.0, 6.0, 7.0, 8.0,
        ~1.0, ~1.0, ~1.0, ~1.0, 0.0,
        0.5, 0.5, 0.5, 0.0, 0.0
      ])
      val sb5 : real B.sym_banded = {uplo = B.Lower, n = 5, k = 2, data = abBandData}
      val {values = wBand, vectors = vBand} = L.sbev sb5
      val wBandRef = T.fromList D.f64 ([5], [3.3601516001900658, 4.615532889827207, 5.8583537374726085, 7.1040097839811125, 9.061951988529009])
      val fullBand5 = L.symBandedToFull {kind = L.PackSymmetric} sb5
      val () = check ("sbev eigenvalues match SciPy", froF64 (T.sub (wBand, wBandRef)) < 1.0e~12)
      val () = check ("sbev V^T V = I", froF64 (T.sub (B.matmul (T.transpose vBand, vBand), T.identity D.f64 5)) < 1.0e~12)
      val bandDiagW = T.tabulate D.f64 ([5, 5], fn [i, j] => if i = j then T.get (wBand, [i]) else 0.0 | _ => 0.0)
      val () = check ("sbev A V = V diag(w)", froF64 (T.sub (B.matmul (fullBand5, vBand), B.matmul (vBand, bandDiagW))) < 1.0e~11)

      (* Tridiagonal stevr & dense subset syevr/syevx *)
      val td = T.fromList D.f64 ([6], [2.0, 3.0, 4.0, 5.0, 6.0, 7.0])
      val te = T.fromList D.f64 ([5], [~1.0, ~1.0, ~1.0, ~1.0, ~1.0])
      val {values = wAll, ...} = L.stevr {range = L.EigAll, abstol = NONE} {diag = td, offDiag = te}
      val {values = wIdx, vectors = vIdx} = L.stevr {range = L.EigIndex {il = 1, iu = 3}, abstol = NONE} {diag = td, offDiag = te}
      val () = check ("stevr EigIndex count = 3", T.shape wIdx = [3])
      val () = check ("stevr EigIndex matches slice of EigAll",
        approx (1.0e~12, T.get (wIdx, [0]), T.get (wAll, [1])) andalso
        approx (1.0e~12, T.get (wIdx, [2]), T.get (wAll, [3])))
      val () = check ("stevr EigIndex V^T V = I", froF64 (T.sub (B.matmul (T.transpose vIdx, vIdx), T.identity D.f64 3)) < 1.0e~12)
      val {values = wSub, vectors = vSub} = L.syevr {uplo = L.Lower, range = L.EigValue {vl = 4.0, vu = 7.5}, abstol = NONE} fullBand5
      val () = check ("syevr EigValue selects exact 3 eigenvalues in (4.0, 7.5]",
        T.shape wSub = [3] andalso approx (1.0e~11, T.get (wSub, [0]), 4.615532889827207) andalso approx (1.0e~11, T.get (wSub, [2]), 7.1040097839811125))
      val () = check ("syevr V^T V = I", froF64 (T.sub (B.matmul (T.transpose vSub, vSub), T.identity D.f64 3)) < 1.0e~12)

      (* Ordered Real Schur trsenReal (mixing 1x1 and 2x2 blocks!) & trsnaReal & eigBoth *)
      val aMix = T.fromList D.f64 ([4, 4], [
        1.0, ~2.0, 0.5, 0.3,
        2.0, 1.0, ~0.4, 0.2,
        0.1, 0.2, ~3.0, 1.0,
        0.0, ~0.1, ~1.0, ~3.0
      ])
      val {t = t0, z = z0, ...} = L.schurReal aMix
      val {t = tOrd, z = zOrd, values = vOrd, m = mNeg, s = sSub, sep = sepSub} =
        L.trsenReal {t = t0, z = z0, select = fn lam => #re lam < 0.0}
      val () = check ("trsenReal selects m=2 negative-real eigenvalues", mNeg = 2)
      val () = check ("trsenReal top-left eigenvalues have Re < 0",
        #re (T.get (vOrd, [0])) < 0.0 andalso #re (T.get (vOrd, [1])) < 0.0 andalso
        #re (T.get (vOrd, [2])) > 0.0 andalso #re (T.get (vOrd, [3])) > 0.0)
      val () = check ("trsenReal Z T Z^T = A", froF64 (T.sub (B.matmul (B.matmul (zOrd, tOrd), T.transpose zOrd), aMix)) < 1.0e~12)
      val () = check ("trsenReal Z^T Z = I", froF64 (T.sub (B.matmul (T.transpose zOrd, zOrd), T.identity D.f64 4)) < 1.0e~12)
      val () = check ("trsenReal s in (0, 1] and sep > 0", sSub > 0.0 andalso sSub <= 1.000001 andalso sepSub > 0.0)
      val {s = sEig, sep = sepEig} = L.trsnaReal {t = tOrd, z = zOrd}
      val () = check ("trsnaReal s in (0, 1] and sep > 0",
        T.get (sEig, [0]) > 0.0 andalso T.get (sEig, [0]) <= 1.000001 andalso T.get (sepEig, [0]) > 0.0)

      (* Left + Right eigenvectors eigBoth *)
      val {values = ebVals, leftVectors = uBoth, rightVectors = vBoth} = L.eigBoth aMix
      val aMixC = T.cast D.c128 aMix
      val lamDiag = T.tabulate D.c128 ([4, 4], fn [i, j] => if i = j then T.get (ebVals, [i]) else {re = 0.0, im = 0.0} | _ => {re = 0.0, im = 0.0})
      val () = check ("eigBoth A V = V diag(lam)", froC128 (T.sub (B.matmul (aMixC, vBoth), B.matmul (vBoth, lamDiag))) < 1.0e~12)
      val uH = T.conj (T.transpose uBoth)
      val () = check ("eigBoth U^H A = diag(lam) U^H", froC128 (T.sub (B.matmul (uH, aMixC), B.matmul (lamDiag, uH))) < 1.0e~12)

      (* Complex trsenComplex, tgsenComplex, trsnaComplex, eigBothComplex *)
      val {t = tc0, z = zc0, ...} = L.schurComplex aMixC
      val {t = tcOrd, z = zcOrd, values = vcOrd, m = mcSel, s = scSub, sep = sepcSub} =
        L.trsenComplex {t = tc0, z = zc0, select = fn lam => #re lam < 0.0}
      val () = check ("trsenComplex selects m=2 and reconstructs A",
        mcSel = 2 andalso #re (T.get (vcOrd, [0])) < 0.0 andalso #re (T.get (vcOrd, [1])) < 0.0
        andalso scSub > 0.0 andalso sepcSub > 0.0
        andalso froC128 (T.sub (B.matmul (B.matmul (zcOrd, tcOrd), T.conj (T.transpose zcOrd)), aMixC)) < 1.0e~11)
      val {s = sCEig, sep = sepCEig} = L.trsnaComplex {t = tcOrd, z = zcOrd}
      val () = check ("trsnaComplex s in (0, 1] and sep > 0", T.get (sCEig, [0]) > 0.0 andalso T.get (sepCEig, [0]) > 0.0)
      val {values = ebcVals, leftVectors = ucBoth, rightVectors = vcBoth} = L.eigBothComplex aMixC
      val lamCDiag = T.tabulate D.c128 ([4, 4], fn [i, j] => if i = j then T.get (ebcVals, [i]) else {re = 0.0, im = 0.0} | _ => {re = 0.0, im = 0.0})
      val () = check ("eigBothComplex U^H A = diag(lam) U^H",
        froC128 (T.sub (B.matmul (T.conj (T.transpose ucBoth), aMixC), B.matmul (lamCDiag, T.conj (T.transpose ucBoth)))) < 1.0e~11)
      val {aa = aaC, bb = bbC, q = qC0, z = zC0, ...} = L.qzComplex (aMixC, T.identity D.c128 4)
      val {aa = aaCO, bb = bbCO, q = qCO, z = zCO, m = mQzC, pl = plC, pr = prC, ...} =
        L.tgsenComplex {aa = aaC, bb = bbC, q = qC0, z = zC0, select = fn (al, be) => #re (Complex.divide (al, be)) < 0.0}
      val () = check ("tgsenComplex selects m=2 and reconstructs pencil",
        mQzC = 2 andalso plC > 0.0 andalso prC > 0.0
        andalso froC128 (T.sub (B.matmul (B.matmul (qCO, aaCO), T.conj (T.transpose zCO)), aMixC)) < 1.0e~11
        andalso froC128 (T.sub (B.matmul (B.matmul (qCO, bbCO), T.conj (T.transpose zCO)), T.identity D.c128 4)) < 1.0e~11)

      (* QEP & Cubic PEP *)
      val mQ = T.fromList D.f64 ([2, 2], [2.0, 0.5, 0.5, 3.0])
      val cQ = T.fromList D.f64 ([2, 2], [1.0, ~0.2, ~0.2, 1.5])
      val kQ = T.fromList D.f64 ([2, 2], [4.0, 1.0, 1.0, 2.5])
      val {alpha = alQ, beta = beQ, backwardErrors = berrQ, ...} = L.qep {m = mQ, c = cQ, k = kQ}
      val maxBerrQ = T.item (T.max {axes = NONE, keepdims = false} berrQ)
      val () = check ("qep Tisseur backward errors < 1e-13", maxBerrQ < 1.0e~13)
      (* Verify eigenvalue matches SciPy (-0.29838969 +/- 0.84622396i, -0.24074074 +/- 1.37335211i) *)
      val foundSciPyQep = List.exists (fn j =>
        let val al = T.get (alQ, [j]) val be = T.get (beQ, [j])
            val lam = {re = #re al / be, im = #im al / be}
        in cApprox (1.0e~11, lam, {re = ~0.2983896919710898, im = 0.8462239557950326}) end) [0, 1, 2, 3]
      val () = check ("qep eigenvalues match SciPy", foundSciPyQep)

      val {backwardErrors = berrP, ...} = L.pep [kQ, cQ, mQ, T.identity D.f64 2]
      val () = check ("pep cubic backward errors < 1e-12", T.item (T.max {axes = NONE, keepdims = false} berrP) < 1.0e~12)
    in () end

  (* ---- 4. P2.M4: sinm/cosm/sinhm/coshm, Real Power, Schur-Parlett funm, Frechet & CARE/DARE ---- *)

  fun testMatrixFuncAndRiccati () : unit =
    let
      val a3 = T.fromList D.f64 ([3, 3], [
        0.8, 0.5, ~0.2,
        ~0.3, 1.1, 0.4,
        0.1, ~0.2, 0.9
      ])
      val e3 = T.fromList D.f64 ([3, 3], [
        0.2, ~0.1, 0.3,
        0.4, 0.0, ~0.2,
        ~0.1, 0.5, 0.1
      ])
      val {sin = sA, cos = cA} = L.sinCosm a3
      val {sinh = shA, cosh = chA} = L.sinhCoshm a3
      val () = check ("sinm matches SciPy diag & [0,1]",
        approx (1.0e~13, T.get (sA, [0, 0]), 0.7839288129302214) andalso
        approx (1.0e~13, T.get (sA, [1, 1]), 0.9897352128164332) andalso
        approx (1.0e~13, T.get (sA, [0, 1]), 0.28568495705258334))
      val () = check ("cosm matches SciPy diag & [1,2]",
        approx (1.0e~13, T.get (cA, [0, 0]), 0.7520822922352101) andalso
        approx (1.0e~13, T.get (cA, [1, 2]), ~0.368126037254518))
      val () = check ("sin^2(A) + cos^2(A) = I",
        froF64 (T.sub (T.add (B.matmul (sA, sA), B.matmul (cA, cA)), T.identity D.f64 3)) < 1.0e~13)
      val () = check ("sinhm matches SciPy diag",
        approx (1.0e~13, T.get (shA, [0, 0]), 0.8053125931861476) andalso
        approx (1.0e~13, T.get (shA, [2, 2]), 0.9747471233924606))
      val () = check ("coshm matches SciPy diag",
        approx (1.0e~13, T.get (chA, [0, 0]), 1.2198968415811229) andalso
        approx (1.0e~13, T.get (chA, [1, 1]), 1.4942340431890107))
      val () = check ("cosh^2(A) - sinh^2(A) = I",
        froF64 (T.sub (T.sub (B.matmul (chA, chA), B.matmul (shA, shA)), T.identity D.f64 3)) < 1.0e~12)

      (* Real matrix power A^p *)
      val aP35 = L.matrixRealPowerReal (a3, 0.35)
      val aPm07 = L.matrixRealPowerReal (a3, ~0.7)
      val () = check ("matrixRealPower A^0.35 matches SciPy",
        approx (1.0e~12, #re (T.get (aP35, [0, 0])), 0.9469093367760567) andalso
        approx (1.0e~12, #re (T.get (aP35, [0, 1])), 0.16888047305862564) andalso
        approx (1.0e~12, #re (T.get (aP35, [0, 2])), ~0.097506641609647))
      val () = check ("matrixRealPower A^-0.7 matches SciPy",
        approx (1.0e~12, #re (T.get (aPm07, [1, 0])), 0.2159956280265742) andalso
        approx (1.0e~12, #re (T.get (aPm07, [1, 1])), 0.8216110808827068))
      val () = check ("A^0.35 * A^0.65 = A",
        froC128 (T.sub (B.matmul (aP35, L.matrixRealPowerReal (a3, 0.65)), T.cast D.c128 a3)) < 1.0e~12)

      (* Davies-Higham Schur-Parlett funm (with and without explicit derivatives, including Jordan block!) *)
      fun cExp ({re, im} : D.complex128) : D.complex128 =
        let val er = Math.exp re in {re = er * Math.cos im, im = er * Math.sin im} end
      val fExpDeriv = L.funmReal {f = cExp, deriv = SOME (fn (_, z) => cExp z)} a3
      val fExpCauchy = L.funmReal {f = cExp, deriv = NONE} a3
      val expRef = T.cast D.c128 (L.expm a3)
      val () = check ("funm(exp, deriv) matches expm", froC128 (T.sub (fExpDeriv, expRef)) < 1.0e~12)
      val () = check ("funm(exp, Cauchy contour) matches expm", froC128 (T.sub (fExpCauchy, expRef)) < 1.0e~12)
      (* Defective 3x3 Jordan block [[2, 1, 0], [0, 2, 1], [0, 0, 2]]: exp(J) = e^2 [[1, 1, 0.5], [0, 1, 1], [0, 0, 1]] *)
      val jor3 = T.fromList D.f64 ([3, 3], [2.0, 1.0, 0.0, 0.0, 2.0, 1.0, 0.0, 0.0, 2.0])
      val fJor = L.funmReal {f = cExp, deriv = NONE} jor3
      val e2 = Math.exp 2.0
      val () = check ("funm(exp) on 3x3 Jordan block exact",
        approx (1.0e~11, #re (T.get (fJor, [0, 0])), e2) andalso
        approx (1.0e~11, #re (T.get (fJor, [0, 1])), e2) andalso
        approx (1.0e~11, #re (T.get (fJor, [0, 2])), 0.5 * e2))

      (* Frechet derivatives & condition numbers vs SciPy *)
      val {value = exV, frechet = exF} = L.expmFrechet (a3, e3)
      val () = check ("expmFrechet value matches expm", froF64 (T.sub (exV, L.expm a3)) < 1.0e~13)
      val () = check ("expmFrechet matches SciPy",
        approx (1.0e~12, T.get (exF, [0, 0]), 0.7551078853762377) andalso
        approx (1.0e~12, T.get (exF, [0, 1]), ~0.21114635885796604) andalso
        approx (1.0e~12, T.get (exF, [2, 1]), 1.1702755601340853))
      val {frechet = exFC, ...} = L.expmFrechetComplex (T.cast D.c128 a3, T.cast D.c128 e3)
      val () = check ("expmFrechetComplex matches real", froC128 (T.sub (exFC, T.cast D.c128 exF)) < 1.0e~12)
      val {sin = sAC, cos = cAC} = L.sinCosm (T.cast D.c128 a3)
      val () = check ("complex sinCosm matches real",
        froC128 (T.sub (sAC, T.cast D.c128 sA)) < 1.0e~12 andalso froC128 (T.sub (cAC, T.cast D.c128 cA)) < 1.0e~12)
      val {frechet = logF, ...} = L.logmFrechetReal (a3, e3)
      val () = check ("logmFrechet matches SciPy block formula",
        approx (1.0e~11, #re (T.get (logF, [0, 0])), 0.09570729241160789) andalso
        approx (1.0e~11, #re (T.get (logF, [0, 2])), 0.39407803814058356) andalso
        approx (1.0e~11, #re (T.get (logF, [2, 1])), 0.4730266338037963))
      val {frechet = sqF, ...} = L.sqrtmFrechetReal (a3, e3)
      val () = check ("sqrtmFrechet matches SciPy block formula",
        approx (1.0e~11, #re (T.get (sqF, [0, 0])), 0.07317977155343777) andalso
        approx (1.0e~11, #re (T.get (sqF, [0, 2])), 0.17755657354084547) andalso
        approx (1.0e~11, #re (T.get (sqF, [2, 1])), 0.24724210666184843))
      val cExp = L.expmCond a3
      val cLog = L.logmCond (T.cast D.c128 a3)
      val cSq = L.sqrtmCond (T.cast D.c128 a3)
      val () = check ("expmCond matches SciPy 1-norm cond within factor 1.2",
        cExp > 1.5 andalso cExp < 2.2)
      val () = check ("logmCond & sqrtmCond positive finite",
        Real.isFinite cLog andalso cLog > 0.0 andalso Real.isFinite cSq andalso cSq > 0.0)

      (* CARE & DARE Riccati solvers vs SciPy (including cross-term S and singular A!) *)
      val ac = T.fromList D.f64 ([3, 3], [~1.0, 0.5, 0.0, 0.0, ~2.0, 1.0, 0.2, ~0.3, ~1.5])
      val bc = T.fromList D.f64 ([3, 2], [1.0, 0.0, 0.0, 1.0, 0.5, ~0.5])
      val qc = T.fromList D.f64 ([3, 3], [2.0, 0.3, 0.0, 0.3, 1.5, ~0.2, 0.0, ~0.2, 3.0])
      val rc = T.fromList D.f64 ([2, 2], [1.5, 0.2, 0.2, 2.0])
      val sc = T.fromList D.f64 ([3, 2], [0.1, 0.0, ~0.1, 0.2, 0.0, 0.1])
      val xCare = L.care {a = ac, b = bc, q = qc, r = rc, s = NONE}
      val xCareS = L.care {a = ac, b = bc, q = qc, r = rc, s = SOME sc}
      val careRes = T.add (T.sub (T.add (B.matmul (T.transpose ac, xCare), B.matmul (xCare, ac)),
                                  B.matmul (B.matmul (xCare, bc), L.solve (rc, B.matmul (T.transpose bc, xCare)))), qc)
      val () = check ("CARE residual < 1e-12", froF64 careRes < 1.0e~12)
      val () = check ("CARE matches SciPy",
        approx (1.0e~11, T.get (xCare, [0, 0]), 0.7887099327920559) andalso
        approx (1.0e~11, T.get (xCare, [2, 2]), 0.8980987556791068))
      val () = check ("CARE with cross-term S matches SciPy",
        approx (1.0e~11, T.get (xCareS, [0, 0]), 0.7529807994156281) andalso
        approx (1.0e~11, T.get (xCareS, [0, 1]), 0.19677486914060338))

      (* DARE with singular A! *)
      val ad = T.fromList D.f64 ([3, 3], [0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, ~0.4, 0.8])
      val bd = T.fromList D.f64 ([3, 1], [0.0, 0.0, 1.0])
      val qd = T.fromList D.f64 ([3, 3], [1.0, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 3.0])
      val rd = T.fromList D.f64 ([1, 1], [0.5])
      val sd = T.fromList D.f64 ([3, 1], [0.1, ~0.05, 0.2])
      val xDare = L.dare {a = ad, b = bd, q = qd, r = rd, s = NONE}
      val xDareS = L.dare {a = ad, b = bd, q = qd, r = rd, s = SOME sd}
      val btX = B.matmul (T.transpose bd, xDare)
      val kD = L.solve (T.add (rd, B.matmul (btX, bd)), B.matmul (btX, ad))
      val dareRes = T.add (T.sub (T.sub (B.matmul (B.matmul (T.transpose ad, xDare), ad), xDare),
                                  B.matmul (B.matmul (B.matmul (T.transpose ad, xDare), bd), kD)), qd)
      val () = check ("DARE residual < 1e-11 (singular A)", froF64 dareRes < 1.0e~11)
      val () = check ("DARE matches SciPy",
        approx (1.0e~11, T.get (xDare, [0, 0]), 1.0) andalso
        approx (1.0e~11, T.get (xDare, [2, 2]), 6.350946663064923))
      val () = check ("DARE with cross-term S matches SciPy",
        approx (1.0e~11, T.get (xDareS, [1, 1]), 3.0376520916774257) andalso
        approx (1.0e~11, T.get (xDareS, [1, 0]), 0.0388816651956736))
    in () end

  (* ---- 5. P2.M5: RandLinAlg (`F10`: rsvd, dctProjection, randQb, nystrom) & Error Bounds ---- *)

  fun testRandLinAlgAndBombs () : unit =
    let
      val g0 = Random.fromSeed 0wxF10CA001
      (* Construct 24 x 18 matrix with exact rank 4 + tiny noise (1e-6) *)
      val (uRaw, g1) = T.randUniform {low = ~1.0, high = 1.0} [24, 4] g0
      val (vRaw, g2) = T.randUniform {low = ~1.0, high = 1.0} [18, 4] g1
      val {q = uTrue, ...} = L.qr {mode = L.QrReduced} uRaw
      val {q = vTrue, ...} = L.qr {mode = L.QrReduced} vRaw
      val sig4 = T.fromList D.f64 ([4, 4], [
        10.0, 0.0, 0.0, 0.0,
        0.0, 5.0, 0.0, 0.0,
        0.0, 0.0, 2.0, 0.0,
        0.0, 0.0, 0.0, 1.0
      ])
      val (noise, g3) = T.randUniform {low = ~1.0e~6, high = 1.0e~6} [24, 18] g2
      val aLowRank = T.add (B.matmul (B.matmul (uTrue, sig4), T.transpose vTrue), noise)
      val exactS = L.svdvals aLowRank

      (* Test all three sketch kinds: Gaussian, Rademacher, SRDCT *)
      val ({u = uG, s = sG, vt = vtG}, g4) = R.rsvd {rank = 4, oversample = 4, powerIter = 2, sketch = R.SketchGaussian} aLowRank g3
      val ({s = sRad, ...}, g5) = R.rsvd {rank = 4, oversample = 4, powerIter = 2, sketch = R.SketchRademacher} aLowRank g4
      val ({s = sDct, ...}, g6) = R.rsvd {rank = 4, oversample = 4, powerIter = 2, sketch = R.SketchSrdct} aLowRank g5
      val () = check ("rsvd Gaussian singular values match exact SVD",
        approx (1.0e~5, T.get (sG, [0]), T.get (exactS, [0])) andalso
        approx (1.0e~5, T.get (sG, [3]), T.get (exactS, [3])))
      val () = check ("rsvd Rademacher singular values match exact SVD",
        approx (1.0e~5, T.get (sRad, [0]), T.get (exactS, [0])) andalso
        approx (1.0e~5, T.get (sRad, [3]), T.get (exactS, [3])))
      val () = check ("rsvd SRDCT singular values match exact SVD",
        approx (1.0e~5, T.get (sDct, [0]), T.get (exactS, [0])) andalso
        approx (1.0e~5, T.get (sDct, [3]), T.get (exactS, [3])))
      val sDiagG = T.tabulate D.f64 ([4, 4], fn [i, j] => if i = j then T.get (sG, [i]) else 0.0 | _ => 0.0)
      val recG = B.matmul (B.matmul (uG, sDiagG), vtG)
      val () = check ("rsvd reconstruction matches Eckart-Young tail", froF64 (T.sub (aLowRank, recG)) < 1.0e~4)
      val () = check ("rsvd determinism for fixed Random.gen",
        froF64 (T.sub (sG, #s (#1 (R.rsvd {rank = 4, oversample = 4, powerIter = 2, sketch = R.SketchGaussian} aLowRank g3)))) < 1.0e~15)

      (* Fast SRDCT projection f10da *)
      val (proj, g7) = R.dctProjection {targetDim = 10} aLowRank g6
      val () = check ("dctProjection output shape [24, 10]", T.shape proj = [24, 10])
      val normOrig = froF64 aLowRank
      val normProj = froF64 proj
      val () = check ("dctProjection preserves Frobenius norm within JL factor",
        normProj > 0.3 * normOrig andalso normProj < 2.5 * normOrig)

      (* Adaptive randQb *)
      val ({q = qQb, b = bQb, rank = rkQb, residualNorm = resQb}, g8) =
        R.randQb {tol = 1.0e~4, maxRank = 12, blockSize = 2, powerIter = 1} aLowRank g7
      val () = check ("randQb achieves tolerance with low rank", rkQb <= 6 andalso resQb <= 1.0e~4 * normOrig)
      val () = check ("randQb Q^T Q = I", froF64 (T.sub (B.matmul (T.transpose qQb, qQb), T.identity D.f64 rkQb)) < 1.0e~12)
      val () = check ("randQb ||A - Q B||_F = residualNorm",
        approx (1.0e~11, froF64 (T.sub (aLowRank, B.matmul (qQb, bQb))), resQb))

      (* Stabilized SPSD Nystrom *)
      val spsdA = B.matmul (B.matmul (uTrue, sig4), T.transpose uTrue)
      val ({u = uNy, values = vNy}, _) = R.nystrom {rank = 4, oversample = 4} spsdA g8
      val nyDiag = T.tabulate D.f64 ([4, 4], fn [i, j] => if i = j then T.get (vNy, [i]) else 0.0 | _ => 0.0)
      val recNy = B.matmul (B.matmul (uNy, nyDiag), T.transpose uNy)
      val () = check ("nystrom recovers rank-4 SPSD matrix to 1e-10", froF64 (T.sub (spsdA, recNy)) < 1.0e~10)
      val () = check ("nystrom eigenvalues match [10, 5, 2, 1]",
        approx (1.0e~10, T.get (vNy, [0]), 10.0) andalso approx (1.0e~10, T.get (vNy, [3]), 1.0))

      (* Error & 16 MiB bomb / singular guards *)
      val sing2 = T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 4.0])
      val b2 = T.fromList D.f64 ([2], [1.0, 2.0])
      val () = expectErr ("gesvx singular raises SingularMatrix", E.SingularMatrix,
        fn () => L.gesvx {equilibrate = false} (sing2, b2))
      val () = expectErr ("rsvd rank=0 raises InvalidShape", E.InvalidShape,
        fn () => R.rsvd {rank = 0, oversample = 2, powerIter = 1, sketch = R.SketchGaussian} aLowRank g0)
      val () = expectErr ("dctProjection targetDim > n raises InvalidShape", E.InvalidShape,
        fn () => R.dctProjection {targetDim = 99} aLowRank g0)
      val () = expectErr ("cholDowndate indefinite raises NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => L.cholDowndate {uplo = L.Lower} (T.identity D.f64 2, T.fromList D.f64 ([2], [2.0, 0.0])))
      val () = expectErr ("bandedToFull oversized exceeds limit", E.LimitExceeded,
        fn () => L.bandedToFull {m = 50000, n = 50000, kl = 0, ku = 0, data = T.zeros D.f64 [1, 1]})
    in () end

  val tests =
    Test.describe "tensor/nag_linalg"
      [Test.it "blas-banded-packed-rotmg-f16" testBlasBandedPackedAndF16,
       Test.it "lapack-core-rfp-pbtrf-pptrf-bk-expert-toeplitz-orth-updates" testCoreExtensions,
       Test.it "lapack-spectral-gqr-gglse-ggsvd3-sbev-stevr-trsen-qep-pep" testSpectralAndQzExtensions,
       Test.it "lapack-func-trig-hyp-rpow-funm-frechet-care-dare" testMatrixFuncAndRiccati,
       Test.it "rand-linalg-f10-and-error-guards" testRandLinAlgAndBombs]
end

structure TensorNagLinAlgTestsMain =
  Main (struct val name = "tensor/nag_linalg" val tests = TensorNagLinAlgTests.tests end)
val () = TensorNagLinAlgTestsMain.main ()
