(* libraries: test/unit test/property random tensor *)
(* Black-box residual & property tests for Lapack Part 2 (M7):
   svd2x2, svd/svdvals (SvdBidiagQr & SvdJacobi, SvdReduced & SvdFull, tall/wide
   Chan R-SVD, graded 1e-14, repeated, zero-size, F64/F32/C128/C64, batched 3D+),
   pinv (4 Moore-Penrose axioms), matrixRank/cond/matrixNorm, lstsq,
   eigh/eigvalsh (Upper/Lower unused-triangle check, Wilkinson 21x21, Hermitian),
   eighGen (all 3 itypes), NonFiniteInput, and withBackend hooks. *)
structure TensorLapackSpectralTests =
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

  fun realListApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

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

  fun diagFromVecF64 (m : int, n : int, s : T.f64) : T.f64 =
    let val k = T.dim (s, 0)
    in
      T.tabulate D.f64 ([m, n], fn [i, j] =>
        if i = j andalso i < k then T.get (s, [i]) else 0.0 | _ => 0.0)
    end

  fun diagFromRealVecC128 (m : int, n : int, s : T.f64) : T.c128 =
    let val k = T.dim (s, 0)
    in
      T.tabulate D.c128 ([m, n], fn [i, j] =>
        if i = j andalso i < k then {re = T.get (s, [i]), im = 0.0} else {re = 0.0, im = 0.0}
      | _ => {re = 0.0, im = 0.0})
    end

  fun isDescendingNonNeg (s : T.f64) : bool =
    let
      val xs = T.toList s
      fun loop [] = true
        | loop [x] = x >= 0.0
        | loop (x :: y :: rest) = x >= y andalso y >= 0.0 andalso loop (y :: rest)
    in
      loop xs
    end

  fun isAscending (w : T.f64) : bool =
    let
      val xs = T.toList w
      fun loop [] = true
        | loop [_] = true
        | loop (x :: y :: rest) = x <= y + 1.0e~12 andalso loop (y :: rest)
    in
      loop xs
    end

  fun testSvd2x2 () =
    let
      fun check2x2 (label, a, b, c, d, scaleTol) =
        let
          val {u = (u00, u01, u10, u11), s1, s2, vt = (v00, v01, v10, v11)} =
            L.svd2x2 (a, b, c, d)
          val u = T.fromList D.f64 ([2, 2], [u00, u01, u10, u11])
          val sm = T.fromList D.f64 ([2, 2], [s1, 0.0, 0.0, s2])
          val vt = T.fromList D.f64 ([2, 2], [v00, v01, v10, v11])
          val m = T.fromList D.f64 ([2, 2], [a, b, c, d])
          val recM = B.matmul (B.matmul (u, sm), vt)
          val sc = Real.max (1.0, froF64 m)
        in
          check (label ^ " s1 >= s2 >= 0", s1 >= s2 andalso s2 >= 0.0);
          check (label ^ " U^T U = I & Vt Vt^T = I",
            relErrF64 (B.matmul (T.transpose u, u), T.identity D.f64 2) <= 50.0
            andalso relErrF64 (B.matmul (vt, T.transpose vt), T.identity D.f64 2) <= 50.0);
          check (label ^ " U S Vt = M",
            froF64 (T.sub (recM, m)) <= scaleTol * sc * eps64)
        end
    in
      check2x2 ("diagonal", 3.0, 0.0, 0.0, ~5.0, 50.0);
      check2x2 ("general", 1.5, ~2.5, 4.0, 0.75, 50.0);
      check2x2 ("zero", 0.0, 0.0, 0.0, 0.0, 50.0);
      check2x2 ("extreme 1e200 scaling", 3.0e200, 1.0e200, ~2.0e200, 4.0e200, 50.0)
    end

  fun testSvdAndSvdvals () =
    let
      val g0 = Random.fromSeed 0wx5356445F54455354
      val (aTall, g1) = T.randUniform {low = ~2.0, high = 2.0} [40, 10] g0
      val (aWide, g2) = T.randUniform {low = ~2.0, high = 2.0} [10, 40] g1
      val (aSq, g3) = T.randUniform {low = ~2.0, high = 2.0} [6, 6] g2
      val (aBat, g4) = T.randUniform {low = ~2.0, high = 2.0} [2, 5, 4] g3

      fun checkSvdF64 (label, mode, algo, a) =
        let
          val (m, n) = case T.shape a of [r, c] => (r, c) | _ => (0, 0)
          val k = Int.min (m, n)
          val {u, s, vh} = L.svd {mode = mode, algo = algo} a
          val (um, un) = case mode of L.SvdReduced => (m, k) | L.SvdFull => (m, m)
          val (vm, vn) = case mode of L.SvdReduced => (k, n) | L.SvdFull => (n, n)
          val sm = diagFromVecF64 (un, vm, s)
          val recA = B.matmul (B.matmul (u, sm), vh)
          val sv = L.svdvals a
        in
          check (label ^ " shapes & descending s",
            T.shape u = [um, un] andalso T.shape s = [k] andalso T.shape vh = [vm, vn]
            andalso isDescendingNonNeg s
            andalso realListApprox (1.0e~11 * Real.max (1.0, froF64 a), T.toList sv, T.toList s));
          check (label ^ " orthogonality & reconstruction",
            relErrF64 (B.matmul (T.transpose u, u), T.identity D.f64 un) <= 200.0
            andalso relErrF64 (B.matmul (vh, T.transpose vh), T.identity D.f64 vm) <= 200.0
            andalso relErrF64 (recA, a) <= 200.0)
        end

      (* Graded tiny singular values 1.0, 1e-7, 1e-14 *)
      val (qL0, g5) = T.randUniform {low = ~1.0, high = 1.0} [4, 4] g4
      val (qR0, _) = T.randUniform {low = ~1.0, high = 1.0} [4, 4] g5
      val qL = #q (L.qr {mode = L.QrComplete} qL0)
      val qR = #q (L.qr {mode = L.QrComplete} qR0)
      val sGraded = T.fromList D.f64 ([4], [1.0, 1.0e~7, 1.0e~14, 0.0])
      val aGraded = B.matmul (B.matmul (qL, diagFromVecF64 (4, 4, sGraded)), qR)
      val {s = sGrBidiag, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} aGraded
      val {s = sGrJacobi, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} aGraded

      (* Repeated singular values: 2.0, 2.0, 0.5, 0.5 *)
      val aRep = B.matmul (B.matmul (qL, diagFromVecF64 (4, 4, T.fromList D.f64 ([4], [2.0, 2.0, 0.5, 0.5]))), qR)
      val {u = uRep, s = sRep, vh = vhRep} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} aRep

      (* Zero & zero-size *)
      val z44 = T.zeros D.f64 [4, 4]
      val z03 = T.zeros D.f64 [0, 3]
      val z30 = T.zeros D.f64 [3, 0]
      val z00 = T.zeros D.f64 [0, 0]
      val {u = zu, s = zs, vh = zvh} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} z44
      val {u = u03, s = s03, vh = vh03} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} z03
      val {u = u30, s = s30, vh = vh30} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} z30

      (* C128 BidiagQr & Jacobi *)
      val aC = T.fromList D.c128 ([3, 2], [
        {re = 1.0, im = 2.0}, {re = ~1.0, im = 0.5},
        {re = 0.0, im = 1.5}, {re = 2.0, im = ~1.0},
        {re = ~0.5, im = 0.0}, {re = 1.0, im = 1.0}
      ])
      val {u = uC, s = sC, vh = vhC} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} aC
      val {u = uCJ, s = sCJ, vh = vhCJ} = L.svd {mode = L.SvdReduced, algo = L.SvdJacobi} aC

      (* F32 & C64 *)
      val a32 = T.cast D.f32 aSq
      val {u = u32, s = s32, vh = vh32} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} a32
      val rec32 = B.matmul (B.matmul (u32, T.cast D.f32 (diagFromVecF64 (6, 6, s32))), vh32)
      val err32 = froF64 (T.sub (T.cast D.f64 rec32, T.cast D.f64 a32)) / (froF64 (T.cast D.f64 a32) * eps32)

      val aC64 = T.cast D.c64 aC
      val {u = u64, s = s64, vh = vh64} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} aC64
      val rec64 = B.matmul (B.matmul (u64, T.cast D.c64 (diagFromRealVecC128 (2, 2, s64))), vh64)
      val err64 = froC128 (T.sub (T.cast D.c128 rec64, T.cast D.c128 aC64)) / (froC128 (T.cast D.c128 aC64) * eps32)

      (* Batched 3D *)
      val {u = bu, s = bs, vh = bvh} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} aBat
      val bReconErr =
        List.foldl Real.max 0.0 (List.tabulate (2, fn bi =>
          let
            val ai = T.slice (aBat, [T.Idx bi])
            val ui = T.slice (bu, [T.Idx bi])
            val si = T.slice (bs, [T.Idx bi])
            val vhi = T.slice (bvh, [T.Idx bi])
          in
            relErrF64 (B.matmul (B.matmul (ui, diagFromVecF64 (4, 4, si)), vhi), ai)
          end))
    in
      checkSvdF64 ("tall 40x10 Reduced BidiagQr", L.SvdReduced, L.SvdBidiagQr, aTall);
      checkSvdF64 ("tall 40x10 Full BidiagQr", L.SvdFull, L.SvdBidiagQr, aTall);
      checkSvdF64 ("wide 10x40 Reduced BidiagQr", L.SvdReduced, L.SvdBidiagQr, aWide);
      checkSvdF64 ("wide 10x40 Full BidiagQr", L.SvdFull, L.SvdBidiagQr, aWide);
      checkSvdF64 ("square 6x6 Reduced Jacobi", L.SvdReduced, L.SvdJacobi, aSq);
      checkSvdF64 ("square 6x6 Full Jacobi", L.SvdFull, L.SvdJacobi, aSq);
      check ("graded singular values [1, 1e-7, 1e-14, 0]",
        realListApprox (1.0e~12, T.toList sGrBidiag, [1.0, 1.0e~7, 1.0e~14, 0.0])
        andalso realListApprox (1.0e~12, T.toList sGrJacobi, [1.0, 1.0e~7, 1.0e~14, 0.0]));
      check ("repeated singular values reconstruction",
        realListApprox (1.0e~12, T.toList sRep, [2.0, 2.0, 0.5, 0.5])
        andalso relErrF64 (B.matmul (B.matmul (uRep, diagFromVecF64 (4, 4, sRep)), vhRep), aRep) <= 200.0);
      check ("zero and zero-size SVDs",
        realListApprox (1.0e~14, T.toList zs, [0.0, 0.0, 0.0, 0.0])
        andalso relErrF64 (B.matmul (T.transpose zu, zu), T.identity D.f64 4) <= 50.0
        andalso relErrF64 (B.matmul (zvh, T.transpose zvh), T.identity D.f64 4) <= 50.0
        andalso T.shape u03 = [0, 0] andalso T.shape s03 = [0] andalso T.shape vh03 = [3, 3]
        andalso T.shape u30 = [3, 0] andalso T.shape s30 = [0] andalso T.shape vh30 = [0, 0]
        andalso T.shape (L.svdvals z00) = [0]);
      check ("C128 SVD Full BidiagQr & Reduced Jacobi",
        relErrC128 (B.matmul (T.conj (T.transpose uC), uC), T.identity D.c128 3) <= 100.0
        andalso relErrC128 (B.matmul (B.matmul (uC, diagFromRealVecC128 (3, 2, sC)), vhC), aC) <= 100.0
        andalso relErrC128 (B.matmul (B.matmul (uCJ, diagFromRealVecC128 (2, 2, sCJ)), vhCJ), aC) <= 100.0
        andalso realListApprox (1.0e~12, T.toList sC, T.toList sCJ));
      check ("F32 & C64 SVD residuals scaled by Real32 eps",
        err32 <= 100.0 andalso err64 <= 100.0);
      check ("batched 3D SVD", T.shape bs = [2, 4] andalso bReconErr <= 100.0)
    end

  fun testPinvRankCondNormLstsq () =
    let
      (* Rank-2 5x3 F64 matrix *)
      val u52 = T.fromList D.f64 ([5, 2], [1.0, 0.0, 2.0, ~1.0, 3.0, 1.0, 4.0, 2.0, 5.0, 0.0])
      val v23 = T.fromList D.f64 ([2, 3], [0.5, 1.0, ~0.5, 1.0, 2.0, 0.5])
      val aR2 = B.matmul (u52, v23)
      val apR2 = L.pinv {rcond = NONE} aR2
      val aaP = B.matmul (aR2, apR2)
      val apA = B.matmul (apR2, aR2)

      (* Rank-2 3x5 C128 matrix *)
      val c32 = T.fromList D.c128 ([3, 2], [
        {re = 1.0, im = 1.0}, {re = 0.0, im = 2.0},
        {re = 2.0, im = ~1.0}, {re = 1.0, im = 0.0},
        {re = 0.0, im = 1.0}, {re = ~1.0, im = 1.0}
      ])
      val c25 = T.fromList D.c128 ([2, 5], [
        {re = 1.0, im = 0.0}, {re = 0.0, im = 1.0}, {re = 2.0, im = ~1.0}, {re = 1.0, im = 1.0}, {re = ~1.0, im = 0.0},
        {re = 0.5, im = 0.5}, {re = ~1.0, im = 0.0}, {re = 0.0, im = 2.0}, {re = 1.0, im = ~1.0}, {re = 2.0, im = 1.0}
      ])
      val aCR2 = B.matmul (c32, c25)
      val apCR2 = L.pinv {rcond = NONE} aCR2
      val caaP = B.matmul (aCR2, apCR2)
      val capA = B.matmul (apCR2, aCR2)

      (* matrixRank, cond, matrixNorm on Hilbert 6x6 and singular *)
      val hilb6 = T.tabulate D.f64 ([6, 6], fn [i, j] => 1.0 / Real.fromInt (i + j + 1) | _ => 0.0)
      val sing = T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 4.0])
      val mNormEx = T.fromList D.f64 ([2, 2], [1.0, ~2.0, 3.0, 4.0])
      val svEx = L.svdvals mNormEx

      (* lstsq: overdetermined, underdetermined min-norm, rank-deficient, C128 *)
      val aOver = T.fromList D.f64 ([4, 2], [1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0])
      val bOver = T.fromList D.f64 ([4], [2.1, 3.9, 6.2, 7.8])
      val lsOver = L.lstsq {rcond = NONE} (aOver, bOver)
      val resVecOver = T.sub (B.mv (aOver, #solution lsOver), bOver)
      val normEqOver = B.mv (T.transpose aOver, resVecOver)

      val aUnder = T.fromList D.f64 ([1, 2], [1.0, 1.0])
      val bUnder = T.fromList D.f64 ([1, 1], [2.0])
      val lsUnder = L.lstsq {rcond = NONE} (aUnder, bUnder) (* min-norm solution is [1, 1]^T *)

      val bR2 = T.fromList D.f64 ([5, 2], [1.0, 0.0, 0.0, 1.0, 2.0, 1.0, ~1.0, 2.0, 3.0, ~1.0])
      val lsR2 = L.lstsq {rcond = NONE} (aR2, bR2)
      val normEqR2 = B.matmul (T.transpose aR2, T.sub (B.matmul (aR2, #solution lsR2), bR2))

      val bC3 = T.fromList D.c128 ([3], [{re = 1.0, im = 0.0}, {re = 0.0, im = 1.0}, {re = 1.0, im = ~1.0}])
      val lsC = L.lstsq {rcond = NONE} (aCR2, bC3)
      val normEqC = B.mv (T.conj (T.transpose aCR2), T.sub (B.mv (aCR2, #solution lsC), bC3))
    in
      check ("pinv 4 Moore-Penrose axioms on rank-2 5x3 F64",
        relErrF64 (B.matmul (aaP, aR2), aR2) <= 200.0
        andalso relErrF64 (B.matmul (apA, apR2), apR2) <= 200.0
        andalso relErrF64 (T.transpose aaP, aaP) <= 200.0
        andalso relErrF64 (T.transpose apA, apA) <= 200.0);
      check ("pinv 4 Moore-Penrose axioms on rank-2 3x5 C128",
        relErrC128 (B.matmul (caaP, aCR2), aCR2) <= 200.0
        andalso relErrC128 (B.matmul (capA, apCR2), apCR2) <= 200.0
        andalso relErrC128 (T.conj (T.transpose caaP), caaP) <= 200.0
        andalso relErrC128 (T.conj (T.transpose capA), capA) <= 200.0);
      check ("matrixRank on full/rank2/zero",
        T.item (L.matrixRank {tol = NONE} hilb6) = Int64.fromInt 6
        andalso T.item (L.matrixRank {tol = NONE} aR2) = Int64.fromInt 2
        andalso T.item (L.matrixRank {tol = NONE} (T.zeros D.f64 [3, 4])) = Int64.fromInt 0);
      check ("cond on Hilbert 6x6 and singular",
        T.item (L.cond {norm = L.NormTwo} hilb6) > 1.0e7
        andalso approx (1.0e~10, T.item (L.cond {norm = L.NormOne} hilb6),
                        T.item (L.matrixNorm L.NormOne hilb6) * T.item (L.matrixNorm L.NormOne (L.inv hilb6)))
        andalso approx (1.0e~10, T.item (L.cond {norm = L.NormFro} mNormEx),
                        T.item (L.matrixNorm L.NormFro mNormEx) * T.item (L.matrixNorm L.NormFro (L.inv mNormEx)))
        andalso Real.== (T.item (L.cond {norm = L.NormTwo} sing), Real.posInf));
      check ("all 5 matrixNorm kinds",
        approx (1.0e~13, T.item (L.matrixNorm L.NormFro mNormEx), Math.sqrt 30.0)
        andalso approx (1.0e~14, T.item (L.matrixNorm L.NormOne mNormEx), 6.0)
        andalso approx (1.0e~14, T.item (L.matrixNorm L.NormInf mNormEx), 7.0)
        andalso approx (1.0e~13, T.item (L.matrixNorm L.NormTwo mNormEx), T.get (svEx, [0]))
        andalso approx (1.0e~13, T.item (L.matrixNorm L.NormNuclear mNormEx), T.get (svEx, [0]) + T.get (svEx, [1])));
      check ("lstsq overdetermined, underdetermined min-norm, rank-deficient, C128",
        froF64 normEqOver <= 1.0e~12
        andalso T.item (#rank lsOver) = Int64.fromInt 2
        andalso realListApprox (1.0e~13, T.toList (#solution lsUnder), [1.0, 1.0])
        andalso froF64 normEqR2 <= 1.0e~11
        andalso T.item (#rank lsR2) = Int64.fromInt 2
        andalso froC128 normEqC <= 1.0e~12)
    end

  fun testEighAndEighGen () =
    let
      (* Upper vs Lower ignoring opposite triangle *)
      val symU = T.fromList D.f64 ([3, 3], [
        6.0, ~2.0, 2.0,
        9999.0, 3.0, ~1.0,
        9999.0, 9999.0, 3.0
      ])
      val symL = T.fromList D.f64 ([3, 3], [
        6.0, 9999.0, 9999.0,
        ~2.0, 3.0, 9999.0,
        2.0, ~1.0, 3.0
      ])
      val symFull = T.fromList D.f64 ([3, 3], [
        6.0, ~2.0, 2.0,
        ~2.0, 3.0, ~1.0,
        2.0, ~1.0, 3.0
      ])
      val {values = wU, vectors = vU} = L.eigh {uplo = L.Upper} symU
      val {values = wL, vectors = vL} = L.eigh {uplo = L.Lower} symL

      (* Repeated eigenvalues rotated by orthogonal Q *)
      val g0 = Random.fromSeed 0wx454947485F544553
      val (r4, _) = T.randUniform {low = ~1.0, high = 1.0} [4, 4] g0
      val q4 = #q (L.qr {mode = L.QrComplete} r4)
      val dRep = T.fromList D.f64 ([4, 4], [
        ~2.0, 0.0, 0.0, 0.0,
        0.0, ~2.0, 0.0, 0.0,
        0.0, 0.0, 5.0, 0.0,
        0.0, 0.0, 0.0, 5.0
      ])
      val aRep = B.matmul (B.matmul (q4, dRep), T.transpose q4)
      val {values = wRep, vectors = vRep} = L.eigh {uplo = L.Lower} aRep

      (* Wilkinson 21x21 matrix W_21^+ *)
      val wilk = T.tabulate D.f64 ([21, 21], fn [i, j] =>
        if i = j then Real.fromInt (Int.abs (i - 10))
        else if Int.abs (i - j) = 1 then 1.0
        else 0.0 | _ => 0.0)
      val {values = wWilk, vectors = vWilk} = L.eigh {uplo = L.Lower} wilk
      val wWilkOnly = L.eigvalsh {uplo = L.Upper} wilk

      (* C128 Hermitian with garbage upper triangle *)
      val hermL = T.fromList D.c128 ([2, 2], [
        {re = 3.0, im = 999.0}, {re = 9999.0, im = 9999.0},
        {re = 1.0, im = ~2.0}, {re = 4.0, im = 999.0}
      ])
      val hermFull = T.fromList D.c128 ([2, 2], [
        {re = 3.0, im = 0.0}, {re = 1.0, im = 2.0},
        {re = 1.0, im = ~2.0}, {re = 4.0, im = 0.0}
      ])
      val {values = wH, vectors = vH} = L.eigh {uplo = L.Lower} hermL

      (* F32, C64, batched 3D *)
      val {values = w32, vectors = v32} = L.eigh {uplo = L.Lower} (T.cast D.f32 symFull)
      val {values = w64, vectors = v64} = L.eigh {uplo = L.Lower} (T.cast D.c64 hermFull)
      val batSym = T.stack {axis = 0} [symFull, B.scal (2.0, symFull)]
      val {values = bw, vectors = bv} = L.eigh {uplo = L.Lower} batSym

      (* Generalized symmetric/Hermitian EVD: all 3 itypes *)
      val spdB = T.fromList D.f64 ([3, 3], [
        4.0, 1.0, 0.0,
        1.0, 3.0, ~0.5,
        0.0, ~0.5, 2.0
      ])
      fun checkEighGenF64 (label, itype, up) =
        let
          val {values = w, vectors = v} = L.eighGen {uplo = up, itype = itype} (symFull, spdB)
          val dw = diagFromVecF64 (3, 3, w)
          val errRes =
            case itype of
              L.AxEqLambdaBx =>
                relErrF64 (B.matmul (symFull, v), B.matmul (B.matmul (spdB, v), dw))
            | L.ABxEqLambdaX =>
                relErrF64 (B.matmul (B.matmul (symFull, spdB), v), B.matmul (v, dw))
            | L.BAxEqLambdaX =>
                relErrF64 (B.matmul (B.matmul (spdB, symFull), v), B.matmul (v, dw))
        in
          check (label ^ " ascending & residual <= 200",
            isAscending w andalso errRes <= 200.0)
        end
      val spdHC = T.fromList D.c128 ([2, 2], [
        {re = 5.0, im = 0.0}, {re = 1.0, im = ~1.0},
        {re = 1.0, im = 1.0}, {re = 4.0, im = 0.0}
      ])
      val {values = wHC, vectors = vHC} =
        L.eighGen {uplo = L.Upper, itype = L.AxEqLambdaBx} (hermFull, spdHC)
      val indefB = T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 1.0])
    in
      check ("eigh Upper & Lower ignore unused triangle & match",
        realListApprox (1.0e~13, T.toList wU, T.toList wL)
        andalso isAscending wU
        andalso relErrF64 (B.matmul (symFull, vU), B.matmul (vU, diagFromVecF64 (3, 3, wU))) <= 100.0
        andalso relErrF64 (B.matmul (T.transpose vU, vU), T.identity D.f64 3) <= 100.0
        andalso relErrF64 (B.matmul (symFull, vL), B.matmul (vL, diagFromVecF64 (3, 3, wL))) <= 100.0);
      check ("eigh repeated eigenvalues",
        realListApprox (1.0e~12, T.toList wRep, [~2.0, ~2.0, 5.0, 5.0])
        andalso relErrF64 (B.matmul (aRep, vRep), B.matmul (vRep, diagFromVecF64 (4, 4, wRep))) <= 100.0
        andalso relErrF64 (B.matmul (T.transpose vRep, vRep), T.identity D.f64 4) <= 100.0);
      check ("Wilkinson 21x21 residual & eigvalsh match",
        isAscending wWilk
        andalso realListApprox (1.0e~11, T.toList wWilk, T.toList wWilkOnly)
        andalso approx (1.0e~11, T.get (wWilk, [20]), 10.74619418290339)
        andalso relErrF64 (B.matmul (wilk, vWilk), B.matmul (vWilk, diagFromVecF64 (21, 21, wWilk))) <= 300.0
        andalso relErrF64 (B.matmul (T.transpose vWilk, vWilk), T.identity D.f64 21) <= 300.0);
      check ("C128 Hermitian eigh ignores unused triangle",
        isAscending wH
        andalso relErrC128 (B.matmul (hermFull, vH), B.matmul (vH, diagFromRealVecC128 (2, 2, wH))) <= 100.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose vH), vH), T.identity D.c128 2) <= 100.0);
      check ("F32 & C64 & batched 3D eigh",
        froF64 (T.sub (T.cast D.f64 (B.matmul (T.cast D.f32 symFull, v32)),
                       T.cast D.f64 (B.matmul (v32, T.cast D.f32 (diagFromVecF64 (3, 3, w32))))))
        <= 100.0 * froF64 symFull * eps32
        andalso froC128 (T.sub (T.cast D.c128 (B.matmul (T.cast D.c64 hermFull, v64)),
                                T.cast D.c128 (B.matmul (v64, T.cast D.c64 (diagFromRealVecC128 (2, 2, w64))))))
        <= 100.0 * froC128 hermFull * eps32
        andalso T.shape bw = [2, 3] andalso T.shape bv = [2, 3, 3]
        andalso realListApprox (1.0e~12, T.toList (T.slice (bw, [T.Idx 1])),
                                List.map (fn x => 2.0 * x) (T.toList wL)));
      checkEighGenF64 ("eighGen Ax=lBx Lower", L.AxEqLambdaBx, L.Lower);
      checkEighGenF64 ("eighGen Ax=lBx Upper", L.AxEqLambdaBx, L.Upper);
      checkEighGenF64 ("eighGen ABx=lx Lower", L.ABxEqLambdaX, L.Lower);
      checkEighGenF64 ("eighGen BAx=lx Upper", L.BAxEqLambdaX, L.Upper);
      check ("eighGen C128 Hermitian",
        isAscending wHC
        andalso relErrC128 (B.matmul (hermFull, vHC),
                            B.matmul (B.matmul (spdHC, vHC), diagFromRealVecC128 (2, 2, wHC))) <= 100.0);
      expectErr ("eighGen non-SPD B raises NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (T.identity D.f64 2, indefB))
    end

  fun testNonFiniteAndSpectralBackends () =
    let
      val nan = Real.posInf - Real.posInf
      val nanMat = T.fromList D.f64 ([2, 2], [1.0, 0.0, nan, 2.0])
      val infMat = T.fromList D.f64 ([2, 2], [1.0, Real.posInf, 0.0, 2.0])
      val svdCalls = ref 0
      val zsvdCalls = ref 0
      val syevdCalls = ref 0
      val zheevdCalls = ref 0
      val pure = L.pureBackend
      val mock : L.backend = {
        name = "mock-spectral",
        minDim = 3,
        dgetrf = NONE, dpotrf = NONE, dgeqrf = NONE,
        dgesvd = SOME (fn (_, a) =>
          (svdCalls := !svdCalls + 1;
           let val n = T.dim (a, 0)
           in {u = T.identity D.f64 n, s = T.full D.f64 ([n], 7.0), vh = T.identity D.f64 n} end)),
        dsyevd = SOME (fn (_, a) =>
          (syevdCalls := !syevdCalls + 1;
           let val n = T.dim (a, 0)
           in {values = T.full D.f64 ([n], 9.0), vectors = T.identity D.f64 n} end)),
        dgees = NONE, dgeev = NONE, dgges = NONE, dggev = NONE,
        zgesvd = SOME (fn (_, a) =>
          (zsvdCalls := !zsvdCalls + 1;
           let val n = T.dim (a, 0)
           in {u = T.identity D.c128 n, s = T.full D.f64 ([n], 11.0), vh = T.identity D.c128 n} end)),
        zheevd = SOME (fn (_, a) =>
          (zheevdCalls := !zheevdCalls + 1;
           let val n = T.dim (a, 0)
           in {values = T.full D.f64 ([n], 13.0), vectors = T.identity D.c128 n} end)),
        zgeev = NONE
      }
      val m3 = T.identity D.f64 3
      val m3c = T.identity D.c128 3
    in
      expectErr ("svd NaN raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} nanMat);
      expectErr ("eigh Inf raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.eigh {uplo = L.Lower} infMat);
      expectErr ("lstsq NaN raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.lstsq {rcond = NONE} (nanMat, T.ones D.f64 [2]));
      expectErr ("eighGen Inf B raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (T.identity D.f64 2, infMat));
      L.withBackend mock (fn () =>
        let
          val _ = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} (T.identity D.f64 2)
          val () = check ("below minDim=3 uses pure", !svdCalls = 0)
          val {s = s1, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} m3
          val {values = v1, ...} = L.eigh {uplo = L.Lower} m3
          val {s = s2, ...} = L.svd {mode = L.SvdReduced, algo = L.SvdBidiagQr} m3c
          val {values = v2, ...} = L.eigh {uplo = L.Lower} m3c
        in
          check ("dgesvd/dsyevd/zgesvd/zheevd hooks invoked at minDim=3",
            !svdCalls = 1 andalso Real.== (T.get (s1, [0]), 7.0)
            andalso !syevdCalls = 1 andalso Real.== (T.get (v1, [0]), 9.0)
            andalso !zsvdCalls = 1 andalso Real.== (T.get (s2, [0]), 11.0)
            andalso !zheevdCalls = 1 andalso Real.== (T.get (v2, [0]), 13.0))
        end);
      check ("withBackend restored pureBackend", #name (L.currentBackend ()) = #name pure)
    end

  fun testAuditRegressions () =
    let
      (* 1. svd2x2 catastrophic cancellation fix on diag(1, 1e-14) and diag(1, 1e-100) *)
      val r14 = L.svd2x2 (1.0, 0.0, 0.0, 1.0e~14)
      val r100 = L.svd2x2 (1.0, 0.0, 0.0, 1.0e~100)
      val rRot = L.svd2x2 (0.6, ~0.8e~14, 0.8, 0.6e~14)

      (* 2. bidiagSvds preserves tiny singular values & tiny sub-blocks *)
      val graded = T.fromList D.f64 ([3, 3], [
        1.0, 0.0, 0.0,
        0.0, 1.0e~17, 0.0,
        0.0, 0.0, 1.0e~17
      ])
      val sGraded = L.svdvals graded
      val subBlock = T.fromList D.f64 ([3, 3], [
        1.0, 0.0, 0.0,
        0.0, 1.0e~200, 1.0e~200,
        0.0, 0.0, 1.0e~200
      ])
      val sSub = L.svdvals subBlock

      (* 3. jacobiSVDC128 negative-real apq sign fix *)
      val negApqC = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 0.0}, {re = ~1.0, im = 0.0},
        {re = 1.0, im = 0.0}, {re = 1.0, im = 0.0}
      ])
      val {u = uJc, s = sJc, vh = vhJc} = L.svd {mode = L.SvdFull, algo = L.SvdJacobi} negApqC
      val negApqRecon = B.matmul (B.matmul (uJc, diagFromRealVecC128 (2, 2, sJc)), vhJc)

      (* 4. jacobiSVD rank-deficient U orthogonality (F64 & C128) *)
      val rank1F = T.fromList D.f64 ([4, 4], [
        1.0, 2.0, 3.0, 4.0,
        2.0, 4.0, 6.0, 8.0,
        3.0, 6.0, 9.0, 12.0,
        4.0, 8.0, 12.0, 16.0
      ])
      val {u = uR1, ...} = L.svd {mode = L.SvdFull, algo = L.SvdJacobi} rank1F
      val rank1C = T.cast D.c128 rank1F
      val {u = uR1C, ...} = L.svd {mode = L.SvdFull, algo = L.SvdJacobi} rank1C

      (* 5. pinv & lstsq with rcond = SOME 0.0 on singular matrix (no 1/0 = Inf) *)
      val sing2 = T.fromList D.f64 ([2, 2], [2.0, 0.0, 0.0, 0.0])
      val pZeroRcond = L.pinv {rcond = SOME 0.0} sing2
      val lsZeroRcond = L.lstsq {rcond = SOME 0.0} (sing2, T.fromList D.f64 ([2], [4.0, 1.0]))
      val nan = Real.posInf - Real.posInf

      (* 6. cond on zero matrix returns +Inf (not NaN) for all norms, and extreme scales *)
      val z2 = T.zeros D.f64 [2, 2]
      val c1Zero = T.item (L.cond {norm = L.NormOne} z2)
      val cInfZero = T.item (L.cond {norm = L.NormInf} z2)
      val cFroZero = T.item (L.cond {norm = L.NormFro} z2)
      val cNucZero = T.item (L.cond {norm = L.NormNuclear} z2)
      val cHuge = T.item (L.cond {norm = L.NormOne} (T.mul (T.scalar D.f64 1.0e307, T.identity D.f64 2)))
      val cTiny = T.item (L.cond {norm = L.NormOne} (T.mul (T.scalar D.f64 1.0e~320, T.identity D.f64 2)))

      (* 7. eighGen ignores sentinel entries in unused triangle *)
      val aPoisonLower = T.fromList D.f64 ([2, 2], [4.0, 1.0e9, 1.0, 3.0])
      val bSpd2 = T.fromList D.f64 ([2, 2], [2.0, 0.0, 0.0, 2.0])
      val aClean = T.fromList D.f64 ([2, 2], [4.0, 1.0, 1.0, 3.0])
      val wClean = #values (L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (aClean, bSpd2))
      val wPois = #values (L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (aPoisonLower, bSpd2))
    in
      check ("svd2x2 avoids catastrophic cancellation on 1e-14 and 1e-100",
        approx (1.0e~26, #s2 r14, 1.0e~14)
        andalso Real.abs (#s2 r100 - 1.0e~100) <= 1.0e~112
        andalso Real.abs (#s2 rRot - 1.0e~14) <= 1.0e~26);
      check ("bidiagSvds preserves 1e-17 and 1e-200 singular values",
        Real.abs (T.get (sGraded, [1]) - 1.0e~17) <= 1.0e~29
        andalso Real.abs (T.get (sGraded, [2]) - 1.0e~17) <= 1.0e~29
        andalso Real.isFinite (T.get (sSub, [1])) andalso T.get (sSub, [1]) > 1.0e~200);
      check ("jacobiSVDC128 converges for negative-real apq",
        relErrC128 (negApqRecon, negApqC) <= 100.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose uJc), uJc), T.identity D.c128 2) <= 100.0);
      check ("jacobiSVD rank-deficient U stays orthonormal (F64 & C128)",
        relErrF64 (B.matmul (T.transpose uR1, uR1), T.identity D.f64 4) <= 100.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose uR1C), uR1C), T.identity D.c128 4) <= 100.0);
      check ("pinv/lstsq rcond=0 on singular matrix stays finite & matrixRank tol<0 ignores 0",
        approx (1.0e~14, T.get (pZeroRcond, [0, 0]), 0.5)
        andalso approx (1.0e~14, T.get (pZeroRcond, [1, 1]), 0.0)
        andalso approx (1.0e~14, T.get (#solution lsZeroRcond, [0]), 2.0)
        andalso approx (1.0e~14, T.get (#solution lsZeroRcond, [1]), 0.0)
        andalso T.item (L.matrixRank {tol = SOME ~1.0} z2) = Int64.fromInt 0);
      check ("cond on zero matrix is +Inf (not NaN) and scale-invariant at 1e307/1e-320",
        Real.== (c1Zero, Real.posInf) andalso Real.== (cInfZero, Real.posInf)
        andalso Real.== (cFroZero, Real.posInf) andalso Real.== (cNucZero, Real.posInf)
        andalso approx (1.0e~12, cHuge, 1.0) andalso approx (1.0e~12, cTiny, 1.0));
      check ("eighGen Lower ignores sentinel upper triangle of A",
        realListApprox (1.0e~12, T.toList wPois, T.toList wClean));
      expectErr ("pinv NaN rcond raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.pinv {rcond = SOME nan} sing2);
      expectErr ("matrixRank NaN tol raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.matrixRank {tol = SOME nan} sing2);
      expectErr ("lstsq NaN rcond raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.lstsq {rcond = SOME nan} (sing2, T.ones D.f64 [2]));
      expectErr ("lstsq 0D scalar rhs raises ShapeMismatch", E.ShapeMismatch,
        fn () => L.lstsq {rcond = NONE} (sing2, T.scalar D.f64 1.0))
    end

  val tests =
    Test.describe "tensor/lapack_spectral"
      [Test.it "svd2x2" testSvd2x2,
       Test.it "svd-and-svdvals" testSvdAndSvdvals,
       Test.it "pinv-rank-cond-norm-lstsq" testPinvRankCondNormLstsq,
       Test.it "eigh-and-eighGen" testEighAndEighGen,
       Test.it "nonfinite-and-spectral-backends" testNonFiniteAndSpectralBackends,
       Test.it "audit-regressions" testAuditRegressions]
end

structure TensorLapackSpectralTestsMain =
  Main (struct val name = "tensor/lapack_spectral" val tests = TensorLapackSpectralTests.tests end)
val () = TensorLapackSpectralTestsMain.main ()
