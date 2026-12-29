(* libraries: test/unit test/property random tensor *)
(* Black-box backward-error residual & edge-case tests for Lapack Part 1 (M6):
   lu, solve, inv, det, slogdet, cholesky, choleskySolve, choleskyInv, ldlt,
   solveTriangular, solveTridiagonal, solveSpdTridiagonal, solveBanded,
   qr, qrPivoted, lq, rq across F64/F32/C128/C64, batched 3D+, zero-size,
   NonFiniteInput, and Lapack.withBackend minDim gating + exception unwind. *)
structure TensorLapackCoreTests =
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
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x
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
    let
      val diff = froF64 (T.sub (actual, expected))
      val denom = Real.max (1.0, froF64 expected)
    in
      diff / (denom * eps64)
    end

  fun relErrC128 (actual : T.c128, expected : T.c128) : real =
    let
      val diff = froC128 (T.sub (actual, expected))
      val denom = Real.max (1.0, froC128 expected)
    in
      diff / (denom * eps64)
    end

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun permuteRows (a : 'a T.t, p : T.i64) : 'a T.t =
    T.take {axis = SOME (~2)} (a, p)

  fun permuteCols (a : 'a T.t, p : T.i64) : 'a T.t =
    T.take {axis = SOME (~1)} (a, p)

  fun testLuSolveInvDetSlogdet () =
    let
      val g0 = Random.fromSeed 0wx4C555F5445535431
      val (a5, g1) = T.randUniform {low = ~3.0, high = 3.0} [5, 5] g0
      (* Force row pivoting with zero on [0,0] *)
      val aPiv = T.fromList D.f64 ([3, 3], [
        0.0, 2.0, 1.0,
        1.0, ~2.0, ~3.0,
        ~1.0, 1.0, 2.0
      ])
      val {p, l, u} = L.lu aPiv
      val pa = permuteRows (aPiv, p)
      val luProd = B.matmul (l, u)

      val {p = p5, l = l5, u = u5} = L.lu a5
      val pa5 = permuteRows (a5, p5)
      val lu5 = B.matmul (l5, u5)

      (* 1-D, 2-D, and batched 3-D solve *)
      val rhs1 = T.fromList D.f64 ([3], [~8.0, 0.0, 3.0])
      val sol1 = L.solve (aPiv, rhs1)
      val rhs2 = T.fromList D.f64 ([5, 2], List.tabulate (10, fn i => Real.fromInt (i + 1)))
      val sol2 = L.solve (a5, rhs2)

      val (batA, g2) = T.randUniform {low = ~2.0, high = 2.0} [2, 4, 4] g1
      val batA = T.add (batA, T.broadcastTo (B.scal (5.0, T.identity D.f64 4), [2, 4, 4]))
      val (batB, _) = T.randUniform {low = ~1.0, high = 1.0} [2, 4, 3] g2
      val batX = L.solve (batA, batB)
      val batAx = B.matmul (batA, batX)
      val {p = bp, l = bl, u = bu} = L.lu batA
      val bErrMax =
        List.foldl Real.max 0.0 (List.tabulate (2, fn bi =>
          let
            val ai = T.slice (batA, [T.Idx bi])
            val pi = T.slice (bp, [T.Idx bi])
            val li = T.slice (bl, [T.Idx bi])
            val ui = T.slice (bu, [T.Idx bi])
          in
            relErrF64 (B.matmul (li, ui), permuteRows (ai, pi))
          end))

      (* inv & det & slogdet *)
      val invA5 = L.inv a5
      val id5 = T.identity D.f64 5
      val invRes = froF64 (T.sub (B.matmul (a5, invA5), id5))
                   / (froF64 a5 * froF64 invA5 * eps64)

      (* Overflow-safe slogdet: diag(1e10) in 100x100 -> logabsdet = 1000 * ln(10) *)
      val bigDiag = B.scal (1.0e10, T.identity D.f64 100)
      val {sign = sBig, logabsdet = lBig} = L.slogdet bigDiag
      val sing = T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 4.0])
      val {sign = sSing, logabsdet = lSing} = L.slogdet sing

      (* C128 lu, solve, inv, det, slogdet *)
      val aC = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 2.0}, {re = 3.0, im = ~1.0},
        {re = 0.0, im = 1.0}, {re = 2.0, im = 1.0}
      ])
      val {p = pC, l = lC, u = uC} = L.lu aC
      val bC = T.fromList D.c128 ([2, 1], [{re = 1.0, im = 0.0}, {re = 0.0, im = 1.0}])
      val xC = L.solve (aC, bC)
      val detC = T.item (L.det aC)
      (* det([[1+2i, 3-i],[i, 2+i]]) = (1+2i)(2+i) - i(3-i) = (0+5i) - (1+3i) = -1+2i *)
      val {sign = sC, logabsdet = lCabs} = L.slogdet aC
      val sCVal = T.item sC
      val lCVal = T.item lCabs
    in
      check ("LU pivoted 3x3 backward error <= 50", relErrF64 (luProd, pa) <= 50.0);
      check ("LU 5x5 backward error <= 50", relErrF64 (lu5, pa5) <= 50.0);
      check ("LU batched 3D backward error <= 50", bErrMax <= 50.0);
      check ("solve 1D & 2D & batched 3D residuals",
        relErrF64 (B.mv (aPiv, sol1), rhs1) <= 50.0
        andalso relErrF64 (B.matmul (a5, sol2), rhs2) <= 100.0
        andalso relErrF64 (batAx, batB) <= 100.0);
      check ("inv residual ||A A^-1 - I|| / (||A|| ||A^-1|| eps) <= 50", invRes <= 50.0);
      check ("slogdet avoids overflow on 100x100 diag(1e10)",
        approx (1.0e~12, T.item sBig, 1.0)
        andalso approx (1.0e~9, T.item lBig, 1000.0 * Math.ln 10.0));
      check ("singular det = 0 & slogdet = (0, -inf)",
        Real.== (T.item (L.det sing), 0.0)
        andalso Real.== (T.item sSing, 0.0)
        andalso Real.== (T.item lSing, Real.negInf));
      expectErr ("solve singular raises SingularMatrix", E.SingularMatrix,
        fn () => L.solve (sing, T.ones D.f64 [2]));
      expectErr ("inv singular raises SingularMatrix", E.SingularMatrix,
        fn () => L.inv sing);
      check ("C128 lu, solve, det, slogdet",
        relErrC128 (B.matmul (lC, uC), permuteRows (aC, pC)) <= 50.0
        andalso relErrC128 (B.matmul (aC, xC), bC) <= 50.0
        andalso c128Approx (1.0e~13, detC, {re = ~1.0, im = 2.0})
        andalso c128Approx (1.0e~13,
          {re = #re sCVal * Math.exp lCVal, im = #im sCVal * Math.exp lCVal},
          detC))
    end

  fun testCholeskyAndLdlt () =
    let
      (* SPD 4x4 *)
      val spd = T.fromList D.f64 ([4, 4], [
        10.0, 2.0, ~1.0, 0.5,
        2.0, 8.0, 1.5, ~1.0,
        ~1.0, 1.5, 6.0, 2.0,
        0.5, ~1.0, 2.0, 5.0
      ])
      val lFac = L.cholesky {uplo = L.Lower} spd
      val uFac = L.cholesky {uplo = L.Upper} spd
      val rhs = T.fromList D.f64 ([4, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
      val xL = L.choleskySolve {uplo = L.Lower} (lFac, rhs)
      val xU = L.choleskySolve {uplo = L.Upper} (uFac, rhs)
      val invL = L.choleskyInv {uplo = L.Lower} lFac
      val invU = L.choleskyInv {uplo = L.Upper} uFac

      (* HPD C128 *)
      val hpd = T.fromList D.c128 ([2, 2], [
        {re = 5.0, im = 0.0}, {re = 1.0, im = 2.0},
        {re = 1.0, im = ~2.0}, {re = 6.0, im = 0.0}
      ])
      val hcL = L.cholesky {uplo = L.Lower} hpd
      val hcU = L.cholesky {uplo = L.Upper} hpd
      val hcInv = L.choleskyInv {uplo = L.Lower} hcL

      (* Non-SPD rejection *)
      val indef = T.fromList D.f64 ([2, 2], [1.0, 2.0, 2.0, 1.0])
      val negDef = T.fromList D.f64 ([2, 2], [~1.0, 0.0, 0.0, ~1.0])

      (* LDL^T Bunch-Kaufman forcing 2x2 pivot on zero-diagonal symmetric/Hermitian matrices *)
      val bk2 = T.fromList D.f64 ([2, 2], [0.0, 2.0, 2.0, 0.0])
      val bk3 = T.fromList D.f64 ([3, 3], [
        0.0, 2.0, 1.0,
        2.0, 0.0, 3.0,
        1.0, 3.0, 0.0
      ])
      fun checkLdltF64 (label, up, a) =
        let
          val {l, d, perm} = L.ldlt {uplo = up} a
          val pap = permuteCols (permuteRows (a, perm), perm)
          val recM = B.matmul (B.matmul (l, d), T.transpose l)
        in
          check (label ^ " P A P^T = L D L^T", relErrF64 (recM, pap) <= 50.0)
        end
      val bkC2 = T.fromList D.c128 ([2, 2], [
        {re = 0.0, im = 0.0}, {re = 1.0, im = 2.0},
        {re = 1.0, im = ~2.0}, {re = 0.0, im = 0.0}
      ])
      fun checkLdltC128 (label, up, a) =
        let
          val {l, d, perm} = L.ldlt {uplo = up} a
          val pap = permuteCols (permuteRows (a, perm), perm)
          val recM = B.matmul (B.matmul (l, d), T.conj (T.transpose l))
        in
          check (label ^ " P A P^H = L D L^H", relErrC128 (recM, pap) <= 50.0)
        end
    in
      check ("cholesky Lower/Upper reconstruction",
        relErrF64 (B.matmul (lFac, T.transpose lFac), spd) <= 50.0
        andalso relErrF64 (B.matmul (T.transpose uFac, uFac), spd) <= 50.0);
      check ("choleskySolve & choleskyInv Lower/Upper",
        relErrF64 (B.matmul (spd, xL), rhs) <= 50.0
        andalso relErrF64 (B.matmul (spd, xU), rhs) <= 50.0
        andalso relErrF64 (B.matmul (spd, invL), T.identity D.f64 4) <= 50.0
        andalso relErrF64 (B.matmul (spd, invU), T.identity D.f64 4) <= 50.0);
      check ("C128 HPD cholesky & choleskyInv",
        relErrC128 (B.matmul (hcL, T.conj (T.transpose hcL)), hpd) <= 50.0
        andalso relErrC128 (B.matmul (T.conj (T.transpose hcU), hcU), hpd) <= 50.0
        andalso relErrC128 (B.matmul (hpd, hcInv), T.identity D.c128 2) <= 50.0);
      expectErr ("cholesky indefinite raises NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => L.cholesky {uplo = L.Lower} indef);
      expectErr ("cholesky negative definite raises NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => L.cholesky {uplo = L.Upper} negDef);
      checkLdltF64 ("F64 ldlt Lower 2x2 zero diag", L.Lower, bk2);
      checkLdltF64 ("F64 ldlt Upper 2x2 zero diag", L.Upper, bk2);
      checkLdltF64 ("F64 ldlt Lower 3x3 zero diag", L.Lower, bk3);
      checkLdltF64 ("F64 ldlt Upper 3x3 zero diag", L.Upper, bk3);
      checkLdltC128 ("C128 ldlt Lower 2x2 zero diag", L.Lower, bkC2);
      checkLdltC128 ("C128 ldlt Upper 2x2 zero diag", L.Upper, bkC2)
    end

  fun testTriangularTridiagonalAndBanded () =
    let
      val tri = T.fromList D.f64 ([3, 3], [
        2.0, 1.5, ~0.5,
        3.0, 4.0, 1.0,
        ~1.0, 2.0, 5.0
      ])
      val rhs3 = T.fromList D.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val triOk =
        List.all (fn up =>
          List.all (fn tr =>
            List.all (fn ud =>
              let
                val blUp = case up of L.Upper => B.Upper | L.Lower => B.Lower
                val blDiag = if ud then B.UnitDiag else B.NonUnit
                val x = L.solveTriangular {uplo = up, trans = tr, unitDiag = ud} (tri, rhs3)
                val checkB = B.trmm {side = B.Left, uplo = blUp, trans = tr, diag = blDiag, alpha = 1.0} (tri, x)
              in
                relErrF64 (checkB, rhs3) <= 50.0
              end) [false, true]) [B.NoTrans, B.Trans]) [L.Upper, L.Lower]

      (* C128 ConjTrans solveTriangular *)
      val triC = T.fromList D.c128 ([2, 2], [
        {re = 2.0, im = 1.0}, {re = 1.0, im = ~1.0},
        {re = 0.5, im = 2.0}, {re = 3.0, im = ~1.0}
      ])
      val rhsC = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = 0.0},
        {re = ~1.0, im = 3.0}, {re = 0.0, im = ~2.0}
      ])
      val xTriC = L.solveTriangular {uplo = L.Upper, trans = B.ConjTrans, unitDiag = false} (triC, rhsC)
      val chkTriC = B.trmm {side = B.Left, uplo = B.Upper, trans = B.ConjTrans, diag = B.NonUnit, alpha = {re = 1.0, im = 0.0}} (triC, xTriC)

      (* Tridiagonal with zero diagonal forcing pivoting *)
      val dl = T.fromList D.f64 ([3], [1.0, 2.0, ~1.0])
      val d0 = T.fromList D.f64 ([4], [0.0, 0.0, 3.0, 2.0])
      val du = T.fromList D.f64 ([3], [2.0, ~1.0, 1.0])
      val tFull = T.fromList D.f64 ([4, 4], [
        0.0, 2.0, 0.0, 0.0,
        1.0, 0.0, ~1.0, 0.0,
        0.0, 2.0, 3.0, 1.0,
        0.0, 0.0, ~1.0, 2.0
      ])
      val tRhs = T.fromList D.f64 ([4, 2], [1.0, 0.0, 2.0, 1.0, 3.0, ~1.0, 4.0, 2.0])
      val tSol = L.solveTridiagonal {lower = dl, diag = d0, upper = du, rhs = tRhs}

      (* SPD tridiagonal *)
      val spdD = T.fromList D.f64 ([4], [4.0, 4.0, 4.0, 4.0])
      val spdOff = T.fromList D.f64 ([3], [~1.0, ~1.0, ~1.0])
      val spdFull = T.fromList D.f64 ([4, 4], [
        4.0, ~1.0, 0.0, 0.0,
        ~1.0, 4.0, ~1.0, 0.0,
        0.0, ~1.0, 4.0, ~1.0,
        0.0, 0.0, ~1.0, 4.0
      ])
      val spdSol = L.solveSpdTridiagonal {diag = spdD, offDiag = spdOff, rhs = tRhs}

      (* Banded kl = 2, ku = 1, 5x5 -> ab has shape [4, 5] with ab[ku + i - j, j] = A[i, j] *)
      val denseBand = T.fromList D.f64 ([5, 5], [
        2.0, 1.0, 0.0, 0.0, 0.0,
        ~1.0, 3.0, 2.0, 0.0, 0.0,
        0.5, ~2.0, 4.0, 1.0, 0.0,
        0.0, 1.0, ~1.0, 5.0, ~2.0,
        0.0, 0.0, 0.5, 2.0, 6.0
      ])
      val kl = 2
      val ku = 1
      val ab = T.tabulate D.f64 ([kl + ku + 1, 5], fn [r, j] =>
        let val i = r - ku + j
        in if i >= 0 andalso i < 5 then T.get (denseBand, [i, j]) else 0.0 end | _ => 0.0)
      val bRhs = T.fromList D.f64 ([5, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0])
      val bSol = L.solveBanded {kl = kl, ku = ku, ab = ab, rhs = bRhs}
    in
      check ("solveTriangular all 8 F64 modes", triOk);
      check ("solveTriangular C128 ConjTrans", relErrC128 (chkTriC, rhsC) <= 50.0);
      check ("solveTridiagonal with zero diagonal", relErrF64 (B.matmul (tFull, tSol), tRhs) <= 50.0);
      check ("solveSpdTridiagonal", relErrF64 (B.matmul (spdFull, spdSol), tRhs) <= 50.0);
      expectErr ("solveSpdTridiagonal non-SPD raises NotPositiveDefinite", E.NotPositiveDefinite,
        fn () => L.solveSpdTridiagonal {diag = T.fromList D.f64 ([2], [1.0, 1.0]),
                                        offDiag = T.fromList D.f64 ([1], [2.0]),
                                        rhs = T.ones D.f64 [2]});
      check ("solveBanded kl=2, ku=1", relErrF64 (B.matmul (denseBand, bSol), bRhs) <= 50.0)
    end

  fun testQrPivotedLqRq () =
    let
      val g0 = Random.fromSeed 0wx51525F4C515F5251
      val (aTall, g1) = T.randUniform {low = ~2.0, high = 2.0} [40, 35] g0 (* > qrBlock=32! *)
      val (aWide, g2) = T.randUniform {low = ~2.0, high = 2.0} [5, 8] g1
      val (aSq, g3) = T.randUniform {low = ~2.0, high = 2.0} [6, 6] g2
      val (aBat, _) = T.randUniform {low = ~2.0, high = 2.0} [2, 6, 4] g3

      fun checkQr (label, a) =
        let
          val (m, n) = case T.shape a of [r, c] => (r, c) | _ => (0, 0)
          val k = Int.min (m, n)
          val {q = qr, r = rr} = L.qr {mode = L.QrReduced} a
          val {q = qc, r = rc} = L.qr {mode = L.QrComplete} a
          val {q = qo, r = ro} = L.qr {mode = L.QrROnly} a
        in
          check (label ^ " QrReduced shapes/orthog/recon",
            T.shape qr = [m, k] andalso T.shape rr = [k, n]
            andalso relErrF64 (B.matmul (T.transpose qr, qr), T.identity D.f64 k) <= 100.0
            andalso relErrF64 (B.matmul (qr, rr), a) <= 100.0);
          check (label ^ " QrComplete shapes/orthog/recon",
            T.shape qc = [m, m] andalso T.shape rc = [m, n]
            andalso relErrF64 (B.matmul (T.transpose qc, qc), T.identity D.f64 m) <= 100.0
            andalso relErrF64 (B.matmul (qc, rc), a) <= 100.0);
          check (label ^ " QrROnly matches rr",
            T.shape qo = [0, 0] andalso T.shape ro = [k, n]
            andalso relErrF64 (ro, rr) <= 10.0)
        end

      (* Column-pivoted QR on rank-2 5x4 matrix *)
      val u2 = T.fromList D.f64 ([5, 2], [1.0, 0.0, 2.0, ~1.0, 3.0, 1.0, 4.0, 2.0, 5.0, 0.0])
      val v2 = T.fromList D.f64 ([2, 4], [0.1, 3.0, 0.5, 2.0, 0.2, ~1.0, 1.0, 4.0])
      val rank2 = B.matmul (u2, v2)
      val {q = pq, r = pr, perm = pperm} = L.qrPivoted {mode = L.QrReduced} rank2
      val aPerm = permuteCols (rank2, pperm)
      val diagDec =
        Real.abs (T.get (pr, [0, 0])) >= Real.abs (T.get (pr, [1, 1])) - 1.0e~12
        andalso Real.abs (T.get (pr, [1, 1])) >= Real.abs (T.get (pr, [2, 2])) - 1.0e~12
        andalso Real.abs (T.get (pr, [2, 2])) <= 1.0e~12

      (* LQ & RQ on tall, wide, square *)
      fun checkLqRq (label, a) =
        let
          val (m, n) = case T.shape a of [r, c] => (r, c) | _ => (0, 0)
          val k = Int.min (m, n)
          val {l = ll, q = lq} = L.lq {mode = L.QrReduced} a
          val {l = llc, q = lqc} = L.lq {mode = L.QrComplete} a
          val {l = llo, q = lqo} = L.lq {mode = L.QrROnly} a
          val {r = rr, q = rq} = L.rq {mode = L.QrReduced} a
          val {r = rrc, q = rqc} = L.rq {mode = L.QrComplete} a
        in
          check (label ^ " LQ Reduced/Complete/ROnly",
            T.shape ll = [m, k] andalso T.shape lq = [k, n]
            andalso relErrF64 (B.matmul (lq, T.transpose lq), T.identity D.f64 k) <= 100.0
            andalso relErrF64 (B.matmul (ll, lq), a) <= 100.0
            andalso T.shape llc = [m, n] andalso T.shape lqc = [n, n]
            andalso relErrF64 (B.matmul (llc, lqc), a) <= 100.0
            andalso T.shape lqo = [0, 0] andalso relErrF64 (llo, ll) <= 10.0);
          check (label ^ " RQ Reduced/Complete",
            T.shape rr = [m, k] andalso T.shape rq = [k, n]
            andalso relErrF64 (B.matmul (rq, T.transpose rq), T.identity D.f64 k) <= 100.0
            andalso relErrF64 (B.matmul (rr, rq), a) <= 100.0
            andalso T.shape rrc = [m, n] andalso T.shape rqc = [n, n]
            andalso relErrF64 (B.matmul (rrc, rqc), a) <= 100.0)
        end

      (* Batched 3D QR & C128 QR *)
      val {q = bq, r = br} = L.qr {mode = L.QrReduced} aBat
      val aC = T.fromList D.c128 ([3, 2], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = 0.0},
        {re = 0.0, im = 2.0}, {re = 1.0, im = ~1.0},
        {re = ~1.0, im = 0.5}, {re = 0.5, im = 1.5}
      ])
      val {q = qC, r = rC} = L.qr {mode = L.QrReduced} aC
    in
      checkQr ("tall 40x35 (blocked WY)", aTall);
      checkQr ("wide 5x8", aWide);
      checkQr ("square 6x6", aSq);
      check ("qrPivoted rank-2 5x4 reconstruction & decreasing |R_ii|",
        relErrF64 (B.matmul (pq, pr), aPerm) <= 100.0 andalso diagDec);
      checkLqRq ("tall 7x4", T.slice (aTall, [T.Range {start = SOME 0, stop = SOME 7, step = SOME 1},
                                              T.Range {start = SOME 0, stop = SOME 4, step = SOME 1}]));
      checkLqRq ("wide 5x8", aWide);
      checkLqRq ("square 6x6", aSq);
      check ("batched 3D QR reconstruction", relErrF64 (B.matmul (bq, br), aBat) <= 100.0);
      check ("C128 QR unitary & reconstruction",
        relErrC128 (B.matmul (T.conj (T.transpose qC), qC), T.identity D.c128 2) <= 50.0
        andalso relErrC128 (B.matmul (qC, rC), aC) <= 50.0)
    end

  fun testPrecisionZeroSizeNonFiniteAndBackend () =
    let
      (* F32 & C64 precision scaled by eps32 *)
      val a32 = T.fromList D.f32 ([2, 2], List.map r32 [4.0, 1.0, 1.0, 3.0])
      val b32 = T.fromList D.f32 ([2, 1], List.map r32 [1.0, 2.0])
      val x32 = L.solve (a32, b32)
      val r32Res = B.matmul (a32, x32)
      val f32Err = froF64 (T.sub (T.cast D.f64 r32Res, T.cast D.f64 b32)) / (froF64 (T.cast D.f64 b32) * eps32)

      val aC64 = T.fromList D.c64 ([2, 2], [
        c64From64 {re = 3.0, im = 1.0}, c64From64 {re = 1.0, im = ~1.0},
        c64From64 {re = 1.0, im = 1.0}, c64From64 {re = 4.0, im = ~2.0}
      ])
      val {q = q64, r = r64} = L.qr {mode = L.QrReduced} aC64
      val c64Recon = B.matmul (q64, r64)
      val c64Err = froC128 (T.sub (T.cast D.c128 c64Recon, T.cast D.c128 aC64))
                   / (froC128 (T.cast D.c128 aC64) * eps32)

      (* Zero-size matrices *)
      val z00 = T.zeros D.f64 [0, 0]
      val z03 = T.zeros D.f64 [0, 3]
      val z30 = T.zeros D.f64 [3, 0]
      val sol0 = L.solve (z00, T.zeros D.f64 [0])
      val {q = zq, r = zr} = L.qr {mode = L.QrComplete} z03
      val {q = zq2, r = zr2} = L.qr {mode = L.QrReduced} z30

      (* NonFiniteInput *)
      val nan = Real.posInf - Real.posInf
      val nanMat = T.fromList D.f64 ([2, 2], [1.0, 0.0, nan, 2.0])
      val infMat = T.fromList D.f64 ([2, 2], [1.0, Real.posInf, 0.0, 2.0])

      (* Backend hooks *)
      val pure = L.pureBackend
      val calls = ref 0
      val mock : L.backend = {
        name = "mock-lapack",
        minDim = 4,
        dgetrf = SOME (fn a =>
          (calls := !calls + 1;
           let val n = T.dim (a, 0)
           in {p = T.arangeInt {start = 0, stop = n, step = 1}, l = T.identity D.f64 n, u = T.full D.f64 ([n, n], 99.0)} end)),
        dpotrf = NONE, dgeqrf = NONE, dgesvd = NONE, dsyevd = NONE,
        dgees = NONE, dgeev = NONE, dgges = NONE, dggev = NONE,
        zgesvd = NONE, zheevd = NONE, zgeev = NONE
      }
      exception Kaboom
    in
      check ("F32 solve residual scaled by Real32 eps", f32Err <= 50.0);
      check ("C64 QR residual scaled by Real32 eps", c64Err <= 50.0);
      check ("zero-size solve & QR shapes",
        T.shape sol0 = [0]
        andalso T.shape zq = [0, 0] andalso T.shape zr = [0, 3]
        andalso T.shape zq2 = [3, 0] andalso T.shape zr2 = [0, 0]
        andalso Real.== (T.item (L.det z00), 1.0));
      expectErr ("lu NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.lu nanMat);
      expectErr ("solve Inf raises NonFiniteInput", E.NonFiniteInput, fn () => L.solve (infMat, T.ones D.f64 [2]));
      expectErr ("cholesky NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.cholesky {uplo = L.Lower} nanMat);
      expectErr ("qr Inf raises NonFiniteInput", E.NonFiniteInput, fn () => L.qr {mode = L.QrReduced} infMat);
      expectErr ("ldlt NaN raises NonFiniteInput", E.NonFiniteInput, fn () => L.ldlt {uplo = L.Lower} nanMat);
      L.withBackend mock (fn () =>
        let
          val _ = L.lu (T.identity D.f64 3)
          val () = check ("below minDim=4 uses pure", !calls = 0)
          val {u, ...} = L.lu (T.identity D.f64 4)
        in
          check ("at minDim=4 invokes mock", !calls = 1 andalso Real.== (T.get (u, [0, 0]), 99.0))
        end);
      check ("withBackend restored pureBackend", #name (L.currentBackend ()) = #name pure);
      (L.withBackend mock (fn () => raise Kaboom)) handle Kaboom => ();
      check ("withBackend restored pureBackend on exception", #name (L.currentBackend ()) = #name pure)
    end

  fun testAuditRegressions () =
    let
      (* 1. Extreme-scale Householder QR (1e307) avoids x0 - beta overflow to NaN *)
      val bigQr = T.fromList D.f64 ([2, 2], [1.0e307, 0.0, 1.0e307, 1.0e307])
      val {q = qBig, r = rBig} = L.qr {mode = L.QrReduced} bigQr
      val bigReconOk =
        relErrF64 (B.matmul (T.transpose qBig, qBig), T.identity D.f64 2) <= 50.0
        andalso froF64 (T.sub (B.matmul (qBig, rBig), bigQr)) <= (100.0 * eps64) * froF64 bigQr
      val bigQrC = T.fromList D.c128 ([2, 2], [
        {re = 1.0e307, im = 0.0}, {re = 0.0, im = 0.0},
        {re = 1.0e307, im = 0.0}, {re = 0.0, im = 1.0e307}
      ])
      val {q = qBigC, r = rBigC} = L.qr {mode = L.QrReduced} bigQrC
      val {q = qBigP, r = rBigP, perm = pBigP} = L.qrPivoted {mode = L.QrReduced} bigQrC
      val bigQrCOk =
        relErrC128 (B.matmul (T.conj (T.transpose qBigC), qBigC), T.identity D.c128 2) <= 50.0
        andalso froC128 (T.sub (B.matmul (qBigC, rBigC), bigQrC)) <= (100.0 * eps64) * froC128 bigQrC
        andalso T.shape qBigP = [2, 2] andalso T.shape rBigP = [2, 2] andalso T.shape pBigP = [2]

      (* 2. Extreme-scale Bunch-Kaufman LDL^T (2x2 pivot at 1e-200 and 1e200) *)
      val indefSmall = T.fromList D.f64 ([2, 2], [0.0, 1.0e~200, 1.0e~200, 0.0])
      val {l = ls, d = ds, perm = ps} = L.ldlt {uplo = L.Lower} indefSmall
      val recSmall = B.matmul (B.matmul (ls, ds), T.transpose ls)
      val permSmall = permuteCols (permuteRows (indefSmall, ps), ps)
      val indefBig = T.fromList D.f64 ([2, 2], [0.0, 1.0e200, 1.0e200, 0.0])
      val {l = lb, d = db, perm = pb} = L.ldlt {uplo = L.Lower} indefBig
      val recBig = B.matmul (B.matmul (lb, db), T.transpose lb)
      val permBig = permuteCols (permuteRows (indefBig, pb), pb)

      (* 3. Extreme-scale SPD tridiagonal solve at 1e200 avoids e^2 overflow *)
      val dBig = T.fromList D.f64 ([3], [4.0e200, 4.0e200, 4.0e200])
      val eBig = T.fromList D.f64 ([2], [1.0e200, 1.0e200])
      val rhsBig = T.fromList D.f64 ([3], [5.0e200, 6.0e200, 5.0e200])
      val xSpdBig = L.solveSpdTridiagonal {diag = dBig, offDiag = eBig, rhs = rhsBig}
      val spdBigOk =
        approx (1.0e~12, T.get (xSpdBig, [0]), 1.0)
        andalso approx (1.0e~12, T.get (xSpdBig, [1]), 1.0)
        andalso approx (1.0e~12, T.get (xSpdBig, [2]), 1.0)

      (* 4. Zero-diagonal solveTriangular check on F32 and C128 *)
      val singTri32 = T.fromList D.f32 ([2, 2], List.map r32 [1.0, 2.0, 0.0, 0.0])
      val rhs32 = T.fromList D.f32 ([2], List.map r32 [1.0, 2.0])

      (* 5. Malformed backend dgetrf permutation raises BackendFailure (not Subscript) *)
      val badBackend : L.backend = {
        name = "bad-perm",
        minDim = 2,
        dgetrf = SOME (fn _ => {p = T.fromList D.i64 ([2], [Int64.fromInt 0, Int64.fromInt 99]),
                                l = T.identity D.f64 2, u = T.identity D.f64 2}),
        dpotrf = NONE, dgeqrf = NONE, dgesvd = NONE, dsyevd = NONE,
        dgees = NONE, dgeev = NONE, dgges = NONE, dggev = NONE,
        zgesvd = NONE, zheevd = NONE, zgeev = NONE
      }
    in
      check ("extreme-scale 1e307 QR F64/C128 avoids Householder overflow",
        bigReconOk andalso bigQrCOk);
      check ("extreme-scale 1e-200 & 1e200 Bunch-Kaufman 2x2 pivot LDL^T",
        froF64 (T.sub (recSmall, permSmall)) <= (50.0 * eps64) * froF64 permSmall
        andalso froF64 (T.sub (recBig, permBig)) <= (50.0 * eps64) * froF64 permBig);
      check ("extreme-scale 1e200 solveSpdTridiagonal avoids e^2 overflow", spdBigOk);
      expectErr ("solve with 0D scalar rhs raises ShapeMismatch", E.ShapeMismatch,
        fn () => L.solve (T.identity D.f64 2, T.scalar D.f64 1.0));
      expectErr ("solveTriangular F32 zero diagonal raises SingularMatrix", E.SingularMatrix,
        fn () => L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (singTri32, rhs32));
      L.withBackend badBackend (fn () =>
        expectErr ("bad dgetrf backend permutation raises BackendFailure", E.BackendFailure,
          fn () => L.lu (T.identity D.f64 2)))
    end

  val tests =
    Test.describe "tensor/lapack_core"
      [Test.it "lu-solve-inv-det-slogdet" testLuSolveInvDetSlogdet,
       Test.it "cholesky-and-ldlt" testCholeskyAndLdlt,
       Test.it "triangular-tridiagonal-banded" testTriangularTridiagonalAndBanded,
       Test.it "qr-pivoted-lq-rq" testQrPivotedLqRq,
       Test.it "f32-c64-zerosize-nonfinite-backend" testPrecisionZeroSizeNonFiniteAndBackend,
       Test.it "audit-regressions" testAuditRegressions]
end

structure TensorLapackCoreTestsMain =
  Main (struct val name = "tensor/lapack_core" val tests = TensorLapackCoreTests.tests end)
val () = TensorLapackCoreTestsMain.main ()
