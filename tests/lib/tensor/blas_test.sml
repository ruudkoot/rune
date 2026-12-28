(* libraries: test/unit test/property random rational tensor *)
(* Black-box acceptance & property tests for Blas (Levels 1-3 across F64, F32,
   C128, C64, plus generic ring IntInf/Rational/GF(7), blocked GEMM edge sizes,
   all 8 trmm/trsm modes, batched matmul/bmm/mv, algebraic laws, and
   BLAS_BACKEND minFlops gating + exception unwind restoration). *)
structure TensorBlasTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure M = Tensor.Mut
  structure B = Blas
  structure Q = Rational

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun realListApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

  fun c128Approx (eps, a : D.complex128, b : D.complex128) =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun c128ListApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => c128Approx (eps, a, b)) (xs, ys)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x
  fun c64From64 ({re, im} : D.complex128) : D.complex64 = {re = r32 re, im = r32 im}
  fun c64To128 ({re, im} : D.complex64) : D.complex128 = {re = r32To64 re, im = r32To64 im}

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k = if k >= 7 then raise Div else if (a * k) mod 7 = 1 then k else find (k + 1)
        in
          find 1
        end
      val rops : int D.ring_ops = {
        zero = 0, one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      }
    in
      D.exactField ("GF(7)", {
        ring = rops,
        div = fn (a, b) => norm (a * inv b),
        inv = inv,
        isZero = fn a => norm a = 0,
        abs = NONE
      })
    end

  (* Naive F64 GEMM reference: C := alpha * op(A) * op(B) + beta * C *)
  fun naiveGemmF64 (transA, transB, alpha, a : T.f64, b : T.f64, beta, cOpt : T.f64 option) : T.f64 =
    let
      val (sa0, sa1) = case T.shape a of [r, c] => (r, c) | _ => raise Fail "bad A"
      val (sb0, sb1) = case T.shape b of [r, c] => (r, c) | _ => raise Fail "bad B"
      val (m, ka) = case transA of B.NoTrans => (sa0, sa1) | _ => (sa1, sa0)
      val (kb, n) = case transB of B.NoTrans => (sb0, sb1) | _ => (sb1, sb0)
      val () = if ka <> kb then raise Fail "k mismatch" else ()
      fun getA (i, p) = case transA of B.NoTrans => T.get (a, [i, p]) | _ => T.get (a, [p, i])
      fun getB (p, j) = case transB of B.NoTrans => T.get (b, [p, j]) | _ => T.get (b, [j, p])
    in
      T.tabulate D.f64 ([m, n], fn [i, j] =>
        let
          fun loop (p, acc) =
            if p >= ka then acc else loop (p + 1, acc + getA (i, p) * getB (p, j))
          val ab = loop (0, 0.0)
          val c0 = case cOpt of NONE => 0.0 | SOME c => T.get (c, [i, j])
        in
          alpha * ab + beta * c0
        end | _ => 0.0)
    end

  fun testLevel1AllDtypes () =
    let
      val x64 = T.fromList D.f64 ([3], [1.0, ~4.0, 2.0])
      val y64 = T.fromList D.f64 ([3], [10.0, 20.0, 30.0])
      val ax64 = B.axpy {alpha = 2.0, x = x64, y = y64}
      val mY = M.thaw y64
      val () = B.axpyInto {alpha = ~0.5, x = x64, y = mY}
      val sc64 = B.scal (3.0, x64)
      val huge = T.fromList D.f64 ([2], [3.0e200, 4.0e200])
      val tiny = T.fromList D.f64 ([2], [3.0e~200, 4.0e~200])
      val {c, s, r, z = _} = B.rotg (3.0, 4.0)
      val (rx, ry) = B.rot {c = c, s = s, x = T.fromList D.f64 ([2], [3.0, 1.0]), y = T.fromList D.f64 ([2], [4.0, 2.0])}
      (* F32 *)
      val x32 = T.fromList D.f32 ([3], [r32 1.0, r32 ~4.0, r32 2.0])
      val y32 = T.fromList D.f32 ([3], [r32 2.0, r32 3.0, r32 4.0])
      val ax32 = B.axpy {alpha = r32 2.0, x = x32, y = y32}
      (* C128: dot (unconjugated) vs vdot (conjugated!) *)
      val cx = T.fromList D.c128 ([2], [{re = 1.0, im = 2.0}, {re = 3.0, im = ~4.0}])
      val cy = T.fromList D.c128 ([2], [{re = 5.0, im = 6.0}, {re = ~1.0, im = 2.0}])
      val cDot = B.dot (cx, cy)
      val cVdot = B.vdot (cx, cy)
      (* C64 *)
      val c64x = T.fromList D.c64 ([2], [c64From64 {re = 1.0, im = 2.0}, c64From64 {re = 3.0, im = ~4.0}])
      val c64y = T.fromList D.c64 ([2], [c64From64 {re = 5.0, im = 6.0}, c64From64 {re = ~1.0, im = 2.0}])
      val c64Vdot = B.vdot (c64x, c64y)
      val c64Ax = B.axpy {alpha = c64From64 {re = 0.0, im = 1.0}, x = c64x, y = c64y}
    in
      check ("F64 axpy / axpyInto / scal",
        realListApprox (1.0e~14, T.toList ax64, [12.0, 12.0, 34.0])
        andalso realListApprox (1.0e~14, T.toList (M.freeze mY), [9.5, 22.0, 29.0])
        andalso realListApprox (1.0e~14, T.toList sc64, [3.0, ~12.0, 6.0]));
      check ("F64 nrm2 overflow/underflow-safe & asum & iamax",
        approx (1.0e186, B.nrm2 huge, 5.0e200)
        andalso approx (1.0e~214, B.nrm2 tiny, 5.0e~200)
        andalso approx (1.0e~14, B.nrm2 x64, Math.sqrt 21.0)
        andalso approx (1.0e~14, B.asum x64, 7.0)
        andalso B.iamax x64 = 1);
      check ("F64 rotg / rot",
        approx (1.0e~14, r, 5.0)
        andalso approx (1.0e~14, c * c + s * s, 1.0)
        andalso realListApprox (1.0e~14, T.toList rx, [5.0, 2.2])
        andalso realListApprox (1.0e~14, T.toList ry, [0.0, 0.4]));
      check ("F32 axpy / dot / nrm2 / asum / iamax",
        realListApprox (1.0e~6, List.map r32To64 (T.toList ax32), [4.0, ~5.0, 8.0])
        andalso approx (1.0e~6, r32To64 (B.dot (x32, y32)), ~2.0)
        andalso approx (1.0e~6, B.nrm2 x32, Math.sqrt 21.0)
        andalso approx (1.0e~6, B.asum x32, 7.0)
        andalso B.iamax x32 = 1);
      check ("C128 dot (unconj) vs vdot (conj) & asum & iamax & nrm2",
        (* dot: (1+2i)(5+6i) + (3-4i)(-1+2i) = (-7+16i) + (5+10i) = -2+26i *)
        c128Approx (1.0e~14, cDot, {re = ~2.0, im = 26.0})
        (* vdot: (1-2i)(5+6i) + (3+4i)(-1+2i) = (17-4i) + (-11+2i) = 6-2i *)
        andalso c128Approx (1.0e~14, cVdot, {re = 6.0, im = ~2.0})
        (* asum: (|1|+|2|) + (|3|+|-4|) = 10; iamax: index 1 (3+4=7 > 1+2=3) *)
        andalso approx (1.0e~14, B.asum cx, 10.0)
        andalso B.iamax cx = 1
        andalso approx (1.0e~14, B.nrm2 cx, Math.sqrt 30.0));
      check ("C64 vdot / axpy / nrm2",
        c128Approx (1.0e~5, c64To128 c64Vdot, {re = 6.0, im = ~2.0})
        andalso c128ListApprox (1.0e~5, List.map c64To128 (T.toList c64Ax), [{re = 3.0, im = 7.0}, {re = 3.0, im = 5.0}])
        andalso approx (1.0e~5, B.nrm2 c64x, Math.sqrt 30.0))
    end

  fun testLevel2AllDtypes () =
    let
      (* gemv across NoTrans/Trans/ConjTrans on C128 & F64 *)
      val aC = T.fromList D.c128 ([2, 3], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = ~1.0}, {re = 0.0, im = 2.0},
        {re = ~1.0, im = 0.0}, {re = 3.0, im = 1.0}, {re = 1.0, im = ~2.0}
      ])
      val xC3 = T.fromList D.c128 ([3], [{re = 1.0, im = 0.0}, {re = 0.0, im = 1.0}, {re = 2.0, im = ~1.0}])
      val xC2 = T.fromList D.c128 ([2], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 0.0}])
      val yC2 = T.fromList D.c128 ([2], [{re = 0.5, im = 0.5}, {re = ~1.0, im = 1.0}])
      val gvNT = B.gemv {trans = B.NoTrans, alpha = {re = 1.0, im = 0.0}, a = aC, x = xC3, beta = {re = 2.0, im = 0.0}, y = SOME yC2}
      val gvCT = B.gemv {trans = B.ConjTrans, alpha = {re = 1.0, im = 0.0}, a = aC, x = xC2, beta = {re = 0.0, im = 0.0}, y = NONE}
      (* Expected gvCT = A^H * xC2 *)
      val aH = T.conj (T.transpose aC)
      val expGvCT = B.mv (aH, xC2)

      (* symv / hemv ignoring opposite triangle (sentinel 9999.0) *)
      val symU = T.fromList D.f64 ([3, 3], [
        2.0, 3.0, ~1.0,
        9999.0, 5.0, 4.0,
        9999.0, 9999.0, 6.0
      ])
      val symL = T.fromList D.f64 ([3, 3], [
        2.0, 9999.0, 9999.0,
        3.0, 5.0, 9999.0,
        ~1.0, 4.0, 6.0
      ])
      val vx3 = T.fromList D.f64 ([3], [1.0, 2.0, ~1.0])
      val svU = B.symv {uplo = B.Upper, alpha = 1.0, a = symU, x = vx3, beta = 0.0, y = NONE}
      val svL = B.symv {uplo = B.Lower, alpha = 1.0, a = symL, x = vx3, beta = 0.0, y = NONE}
      (* A * [1, 2, -1]^T = [9, 9, 1]^T *)

      (* Hermitian matrix (Lower triangle used; Upper has sentinel 9999) *)
      val hermL = T.fromList D.c128 ([2, 2], [
        {re = 3.0, im = 999.0}, {re = 9999.0, im = 9999.0},
        {re = 1.0, im = ~2.0}, {re = 4.0, im = 999.0}
      ])
      val hvL = B.hemv {uplo = B.Lower, alpha = {re = 1.0, im = 0.0}, a = hermL, x = xC2, beta = {re = 0.0, im = 0.0}, y = NONE}
      (* H = [[3, 1+2i],[1-2i, 4]], H * [1-i, 2] = [(3-3i)+(2+4i), (1-2i)(1-i)+8] = [5+i, 7-3i] *)

      (* trmv / trsv round-trip across Upper/Lower, NoTrans/Trans/ConjTrans, UnitDiag/NonUnit *)
      val triC = T.fromList D.c128 ([3, 3], [
        {re = 2.0, im = 1.0}, {re = 1.0, im = ~1.0}, {re = 0.5, im = 0.5},
        {re = ~1.0, im = 2.0}, {re = 3.0, im = ~0.5}, {re = 2.0, im = 1.0},
        {re = 0.25, im = ~0.5}, {re = ~0.5, im = 1.0}, {re = 1.5, im = 2.0}
      ])
      val triRoundOk =
        List.all (fn uplo =>
          List.all (fn trans =>
            List.all (fn diag =>
              let
                val opts = {uplo = uplo, trans = trans, diag = diag}
                val y = B.trmv opts (triC, xC3)
                val xBack = B.trsv opts (triC, y)
              in
                c128ListApprox (1.0e~12, T.toList xBack, T.toList xC3)
              end) [B.NonUnit, B.UnitDiag]) [B.NoTrans, B.Trans, B.ConjTrans]) [B.Upper, B.Lower]

      (* ger, gerc, syr, her, syr2, her2 *)
      val gU = B.ger {alpha = {re = 1.0, im = 0.0}, x = xC2, y = xC3, a = NONE}
      val gC = B.gerc {alpha = {re = 1.0, im = 0.0}, x = xC2, y = xC3, a = NONE}
      val a0 = T.zeros D.f64 [3, 3]
      val syrR = B.syr {uplo = B.Upper, alpha = 2.0, x = vx3, a = a0}
      val syr2R = B.syr2 {uplo = B.Lower, alpha = 1.0, x = vx3, y = T.fromList D.f64 ([3], [2.0, 0.0, 1.0]), a = a0}
      val herR = B.her {uplo = B.Lower, alpha = 2.0, x = xC2, a = T.zeros D.c128 [2, 2]}
      val her2R = B.her2 {uplo = B.Upper, alpha = {re = 1.0, im = 1.0},
                          x = xC2, y = T.fromList D.c128 ([2], [{re = 0.0, im = 1.0}, {re = 1.0, im = ~1.0}]),
                          a = T.zeros D.c128 [2, 2]}
      (* F32 / C64 gemv & trsv smoke *)
      val f32M = T.fromList D.f32 ([2, 2], List.map r32 [2.0, 1.0, 0.0, 4.0])
      val f32V = T.fromList D.f32 ([2], [r32 5.0, r32 8.0])
      val f32Sol = B.trsv {uplo = B.Upper, trans = B.NoTrans, diag = B.NonUnit} (f32M, f32V)
    in
      check ("C128 gemv NoTrans & ConjTrans",
        (* A[0]*xC3 = (1+i)*1 + (2-i)*i + 2i*(2-i) = (1+i)+(1+2i)+(2+4i) = 4+7i; +2*(0.5+0.5i)=5+8i *)
        c128Approx (1.0e~13, T.get (gvNT, [0]), {re = 5.0, im = 8.0})
        andalso c128ListApprox (1.0e~13, T.toList gvCT, T.toList expGvCT));
      check ("F64 symv Upper & Lower ignore unused triangle",
        realListApprox (1.0e~14, T.toList svU, [9.0, 9.0, 1.0])
        andalso realListApprox (1.0e~14, T.toList svL, [9.0, 9.0, 1.0]));
      check ("C128 hemv Lower ignores unused triangle & imaginary diag",
        c128ListApprox (1.0e~13, T.toList hvL, [{re = 5.0, im = 1.0}, {re = 7.0, im = ~3.0}]));
      check ("C128 trsv inverts trmv across all 12 combinations", triRoundOk);
      check ("ger vs gerc conjugation difference",
        (* gU[0,1] = (1-i)*(0+i) = 1+i; gC[0,1] = (1-i)*(0-i) = -1-i *)
        c128Approx (1.0e~14, T.get (gU, [0, 1]), {re = 1.0, im = 1.0})
        andalso c128Approx (1.0e~14, T.get (gC, [0, 1]), {re = ~1.0, im = ~1.0}));
      check ("syr / syr2 / her / her2",
        approx (1.0e~14, T.get (syrR, [0, 2]), ~2.0)
        andalso approx (1.0e~14, T.get (syrR, [2, 0]), 0.0) (* lower untouched *)
        andalso approx (1.0e~14, T.get (syr2R, [2, 0]), ~1.0) (* 1*1 + (-1)*2 = -1 *)
        andalso c128Approx (1.0e~14, T.get (herR, [0, 0]), {re = 4.0, im = 0.0})
        andalso c128Approx (1.0e~14, T.get (herR, [1, 0]), {re = 4.0, im = 4.0})
        andalso approx (1.0e~14, #im (T.get (her2R, [0, 0])), 0.0));
      check ("F32 trsv",
        realListApprox (1.0e~5, List.map r32To64 (T.toList f32Sol), [1.5, 2.0]))
    end

  fun testLevel3GemmEdgeSizesAndGeneric () =
    let
      val g0 = Random.fromSeed 0wx1122334455667788
      fun mkMat (m, n, g) =
        let
          val (t, g1) = T.randUniform {low = ~2.0, high = 2.0} [m, n] g
        in
          (t, g1)
        end
      val edgeSizes = [
        (0, 4, 3), (4, 0, 3), (4, 3, 0),
        (1, 1, 1), (3, 5, 4), (4, 4, 4),
        (63, 65, 64), (65, 67, 70)
      ]
      fun checkEdge ((m, n, k), g) =
        let
          val (a, g1) = mkMat (m, k, g)
          val (b, g2) = mkMat (k, n, g1)
          val (c, g3) = mkMat (m, n, g2)
          val res = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.5, a = a, b = b, beta = ~2.5, c = SOME c}
          val refM = naiveGemmF64 (B.NoTrans, B.NoTrans, 1.5, a, b, ~2.5, SOME c)
          val mC = M.thaw c
          val () = B.gemmInto {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.5, a = a, b = b, beta = ~2.5, c = mC}
          val tol = 1.0e~10 * Real.fromInt (Int.max (1, k))
        in
          check ("F64 gemm (" ^ Int.toString m ^ "," ^ Int.toString n ^ "," ^ Int.toString k ^ ")",
            realListApprox (tol, T.toList res, T.toList refM));
          check ("F64 gemmInto (" ^ Int.toString m ^ "," ^ Int.toString n ^ "," ^ Int.toString k ^ ")",
            realListApprox (tol, T.toList (M.freeze mC), T.toList refM));
          g3
        end
      val gAfter = List.foldl checkEdge g0 edgeSizes

      (* 128 x 128 x 128 blocked GEMM vs analytical rank-2 product + non-zero beta *)
      val a128 = T.tabulate D.f64 ([128, 128], fn [i, k] =>
        if k = 0 then Real.fromInt (i + 1) * 0.01
        else if k = 1 then 1.0
        else 0.0 | _ => 0.0)
      val b128 = T.tabulate D.f64 ([128, 128], fn [k, j] =>
        if k = 0 then 2.0
        else if k = 1 then Real.fromInt (j + 1) * 0.01
        else 0.0 | _ => 0.0)
      val c128Init = T.full D.f64 ([128, 128], 10.0)
      val res128 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = a128, b = b128, beta = 0.5, c = SOME c128Init}
      val exp128 = T.tabulate D.f64 ([128, 128], fn [i, j] =>
        Real.fromInt (i + 1) * 0.02 + Real.fromInt (j + 1) * 0.01 + 5.0 | _ => 0.0)

      (* Non-contiguous strided views, transposes, C = SOME A aliasing, beta = 0.0/1.0/-2.5 *)
      val (bigA, gA) = mkMat (6, 8, gAfter)
      val (bigB, _) = mkMat (8, 6, gA)
      val aView = T.transpose (T.slice (bigA, [T.Range {start = SOME 1, stop = SOME 5, step = SOME 1},
                                              T.Range {start = SOME 0, stop = SOME 8, step = SOME 2}])) (* 4x4 non-contig *)
      val bView = T.slice (bigB, [T.Range {start = SOME 0, stop = SOME 8, step = SOME 2},
                                  T.Range {start = SOME 0, stop = SOME 4, step = SOME 1}]) (* 4x4 non-contig *)
      val gAlias = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = aView, b = bView, beta = 1.0, c = SOME aView}
      val gAliasRef = naiveGemmF64 (B.Trans, B.NoTrans, 1.0, aView, bView, 1.0, SOME aView)
      val gBeta0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 2.0, a = aView, b = bView, beta = 0.0, c = SOME aView}
      val gBeta0Ref = naiveGemmF64 (B.NoTrans, B.NoTrans, 2.0, aView, bView, 0.0, NONE)

      (* Mut.sliceView & Mut.transposeView in gemmInto *)
      val mBig = M.full D.f64 ([4, 4], 1.0)
      val mSub = M.transposeView (M.sliceView (mBig, [T.Range {start = SOME 1, stop = SOME 3, step = SOME 1},
                                                      T.Range {start = SOME 1, stop = SOME 3, step = SOME 1}]), [1, 0])
      val a2 = T.fromList D.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])
      val b2 = T.fromList D.f64 ([2, 2], [2.0, 0.0, 1.0, 3.0])
      val () = B.gemmInto {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = a2, b = b2, beta = 1.0, c = mSub}
      val mSnap = M.freeze mBig

      (* F32 / C128 / C64 panel-size (65x67x70) and exact generic rings (IntInf, Rational, GF(7)) *)
      val aF32 = T.tabulate D.f32 ([65, 70], fn [i, k] => r32 (Real.fromInt ((i + k) mod 5) * 0.25) | _ => r32 0.0)
      val bF32 = T.tabulate D.f32 ([70, 67], fn [k, j] => r32 (Real.fromInt ((k * 2 + j) mod 7) * 0.25) | _ => r32 0.0)
      val cF32 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = r32 1.0, a = aF32, b = bF32, beta = r32 0.0, c = NONE}
      val cF32Ref = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                            a = T.cast D.f64 aF32, b = T.cast D.f64 bF32, beta = 0.0, c = NONE}
      val cC128 = B.gemm {transA = B.ConjTrans, transB = B.NoTrans,
                          alpha = {re = 1.0, im = 1.0},
                          a = T.fromList D.c128 ([2, 2], [{re = 1.0, im = 1.0}, {re = 2.0, im = ~1.0}, {re = 0.0, im = 1.0}, {re = 1.0, im = 0.0}]),
                          b = T.fromList D.c128 ([2, 2], [{re = 1.0, im = 0.0}, {re = 0.0, im = 1.0}, {re = 2.0, im = 1.0}, {re = 1.0, im = ~1.0}]),
                          beta = {re = 0.0, im = 0.0}, c = NONE}
      val cC64 = B.gemm {transA = B.NoTrans, transB = B.NoTrans,
                         alpha = c64From64 {re = 1.0, im = 0.0},
                         a = T.fromList D.c64 ([1, 2], [c64From64 {re = 1.0, im = 2.0}, c64From64 {re = 3.0, im = ~1.0}]),
                         b = T.fromList D.c64 ([2, 1], [c64From64 {re = 2.0, im = 0.0}, c64From64 {re = 0.0, im = 1.0}]),
                         beta = c64From64 {re = 0.0, im = 0.0}, c = NONE}

      val zA = T.fromList D.intInf ([2, 2], [1000000000000, 2, 3, 4])
      val zB = T.fromList D.intInf ([2, 2], [5, 6, 7, 8])
      val zC = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = IntInf.fromInt 1, a = zA, b = zB, beta = IntInf.fromInt 0, c = NONE}
      val qA = T.fromList D.rational ([2, 2], [Q.make (1, 2), Q.make (1, 3), Q.make (1, 4), Q.make (1, 5)])
      val qB = T.fromList D.rational ([2, 2], [Q.make (2, 3), Q.one, Q.make (3, 4), Q.zero])
      val qC = B.matmul (qA, qB)
      val gf7 = mkGf7 ()
      val gA7 = T.fromList gf7 ([2, 2], [1, 2, 3, 4])
      val gB7 = T.fromList gf7 ([2, 2], [2, 0, 1, 5])
      val gC7 = B.matmul (gA7, gB7)
    in
      check ("F64 128x128x128 blocked GEMM",
        realListApprox (1.0e~11, T.toList res128, T.toList exp128));
      check ("F64 non-contiguous C=SOME A alias & beta=0.0",
        realListApprox (1.0e~12, T.toList gAlias, T.toList gAliasRef)
        andalso realListApprox (1.0e~12, T.toList gBeta0, T.toList gBeta0Ref));
      check ("F64 gemmInto Mut.transposeView(sliceView)",
        (* a2*b2 = [[4,6],[10,12]]; written transposed +1 into [1..2, 1..2] *)
        approx (1.0e~14, T.get (mSnap, [1, 1]), 5.0)
        andalso approx (1.0e~14, T.get (mSnap, [1, 2]), 11.0)
        andalso approx (1.0e~14, T.get (mSnap, [2, 1]), 7.0)
        andalso approx (1.0e~14, T.get (mSnap, [2, 2]), 13.0)
        andalso approx (1.0e~14, T.get (mSnap, [0, 0]), 1.0));
      check ("F32 65x67x70 blocked GEMM matches F64",
        realListApprox (1.0e~4, List.map r32To64 (T.toList cF32), T.toList cF32Ref));
      check ("C128 ConjTrans gemm & C64 gemm",
        (* A^H = [[1-i, -i],[2+i, 1]]; A^H*B[0,0] = (1-i)*1 + (-i)*(2+i) = 2-3i; *(1+i) = 5-i *)
        c128Approx (1.0e~13, T.get (cC128, [0, 0]), {re = 5.0, im = ~1.0})
        andalso c128Approx (1.0e~5, c64To128 (T.get (cC64, [0, 0])), {re = 3.0, im = 7.0}));
      check ("Exact generic ring GEMM/matmul (IntInf, Rational, GF(7))",
        T.toList zC = [5000000000014, 6000000000016, 43, 50]
        andalso T.toList qC = [Q.make (7, 12), Q.make (1, 2), Q.make (19, 60), Q.make (1, 4)]
        andalso T.toList gC7 = [4, 3, 3, 6])
    end

  fun testLevel3SymmHermSyrkTrmmTrsm () =
    let
      (* Upper/Lower symm ignoring opposite triangle *)
      val symU = T.fromList D.f64 ([3, 3], [
        2.0, 1.0, ~1.0,
        9999.0, 3.0, 2.0,
        9999.0, 9999.0, 4.0
      ])
      val symFull = T.fromList D.f64 ([3, 3], [
        2.0, 1.0, ~1.0,
        1.0, 3.0, 2.0,
        ~1.0, 2.0, 4.0
      ])
      val b3x2 = T.fromList D.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val b2x3 = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val smL = B.symm {side = B.Left, uplo = B.Upper, alpha = 1.5, a = symU, b = b3x2, beta = 0.0, c = NONE}
      val smR = B.symm {side = B.Right, uplo = B.Upper, alpha = 1.5, a = symU, b = b2x3, beta = 0.0, c = NONE}

      (* hemm Left & Right *)
      val hermU = T.fromList D.c128 ([2, 2], [
        {re = 2.0, im = 999.0}, {re = 1.0, im = ~2.0},
        {re = 9999.0, im = 9999.0}, {re = 5.0, im = 999.0}
      ])
      val hermFull = T.fromList D.c128 ([2, 2], [
        {re = 2.0, im = 0.0}, {re = 1.0, im = ~2.0},
        {re = 1.0, im = 2.0}, {re = 5.0, im = 0.0}
      ])
      val bc2x2 = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = ~1.0},
        {re = 0.0, im = 3.0}, {re = ~1.0, im = 2.0}
      ])
      val hmL = B.hemm {side = B.Left, uplo = B.Upper, alpha = {re = 1.0, im = 0.0}, a = hermU, b = bc2x2, beta = {re = 0.0, im = 0.0}, c = NONE}
      val hmR = B.hemm {side = B.Right, uplo = B.Upper, alpha = {re = 1.0, im = 0.0}, a = hermU, b = bc2x2, beta = {re = 0.0, im = 0.0}, c = NONE}
      val hmLRef = B.matmul (hermFull, bc2x2)
      val hmRRef = B.matmul (bc2x2, hermFull)

      (* syrk / herk / syr2k / her2k *)
      val sk = B.syrk {uplo = B.Upper, trans = B.NoTrans, alpha = 2.0, a = b3x2, beta = 0.0, c = NONE}
      val skRef = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 2.0, a = b3x2, b = b3x2, beta = 0.0, c = NONE}
      val hk = B.herk {uplo = B.Lower, trans = B.NoTrans, alpha = 2.0, a = bc2x2, beta = 0.0, c = NONE}
      val hkRef = B.gemm {transA = B.NoTrans, transB = B.ConjTrans, alpha = {re = 2.0, im = 0.0}, a = bc2x2, b = bc2x2, beta = {re = 0.0, im = 0.0}, c = NONE}
      val b3x2b = T.fromList D.f64 ([3, 2], [2.0, 1.0, 0.0, 3.0, 1.0, ~1.0])
      val sk2 = B.syr2k {uplo = B.Lower, trans = B.NoTrans, alpha = 1.0, a = b3x2, b = b3x2b, beta = 0.0, c = NONE}
      val sk2Ref = T.add (B.matmul (b3x2, T.transpose b3x2b), B.matmul (b3x2b, T.transpose b3x2))
      val bc2x2b = T.fromList D.c128 ([2, 2], [{re = 0.0, im = 1.0}, {re = 1.0, im = 1.0}, {re = ~1.0, im = 0.0}, {re = 2.0, im = ~1.0}])
      val hk2 = B.her2k {uplo = B.Upper, trans = B.NoTrans, alpha = {re = 1.0, im = ~1.0}, a = bc2x2, b = bc2x2b, beta = 0.0, c = NONE}
      val hk2Ref = T.add (
        B.gemm {transA = B.NoTrans, transB = B.ConjTrans, alpha = {re = 1.0, im = ~1.0}, a = bc2x2, b = bc2x2b, beta = {re = 0.0, im = 0.0}, c = NONE},
        B.gemm {transA = B.NoTrans, transB = B.ConjTrans, alpha = {re = 1.0, im = 1.0}, a = bc2x2b, b = bc2x2, beta = {re = 0.0, im = 0.0}, c = NONE})

      (* trmm & trsm across ALL 8 (side, uplo, trans) combinations + UnitDiag/NonUnit *)
      val tri3 = T.fromList D.f64 ([3, 3], [
        2.0, 1.5, ~0.5,
        3.0, 4.0, 1.0,
        ~1.0, 2.0, 5.0
      ])
      val b33 = T.fromList D.f64 ([3, 3], [
        1.0, 2.0, 3.0,
        4.0, 5.0, 6.0,
        7.0, 8.0, 9.0
      ])
      val trmmTrsmF64Ok =
        List.all (fn side =>
          List.all (fn uplo =>
            List.all (fn trans =>
              List.all (fn diag =>
                let
                  val m = B.trmm {side = side, uplo = uplo, trans = trans, diag = diag, alpha = 2.5} (tri3, b33)
                  val back = B.trsm {side = side, uplo = uplo, trans = trans, diag = diag, alpha = 0.4} (tri3, m)
                in
                  realListApprox (1.0e~12, T.toList back, T.toList b33)
                end) [B.NonUnit, B.UnitDiag]) [B.NoTrans, B.Trans]) [B.Upper, B.Lower]) [B.Left, B.Right]

      (* C128 trmm/trsm including ConjTrans *)
      val triC2 = T.fromList D.c128 ([2, 2], [
        {re = 2.0, im = 1.0}, {re = 1.0, im = ~1.0},
        {re = 0.5, im = 2.0}, {re = 3.0, im = ~1.0}
      ])
      val trmmTrsmC128Ok =
        List.all (fn side =>
          List.all (fn uplo =>
            List.all (fn trans =>
              let
                val m = B.trmm {side = side, uplo = uplo, trans = trans, diag = B.NonUnit, alpha = {re = 1.0, im = 0.0}} (triC2, bc2x2)
                val back = B.trsm {side = side, uplo = uplo, trans = trans, diag = B.NonUnit, alpha = {re = 1.0, im = 0.0}} (triC2, m)
              in
                c128ListApprox (1.0e~12, T.toList back, T.toList bc2x2)
              end) [B.NoTrans, B.Trans, B.ConjTrans]) [B.Upper, B.Lower]) [B.Left, B.Right]
    in
      check ("F64 symm Left & Right match full",
        realListApprox (1.0e~13, T.toList smL, T.toList (B.scal (1.5, B.matmul (symFull, b3x2))))
        andalso realListApprox (1.0e~13, T.toList smR, T.toList (B.scal (1.5, B.matmul (b2x3, symFull)))));
      check ("C128 hemm Left & Right match full",
        c128ListApprox (1.0e~13, T.toList hmL, T.toList hmLRef)
        andalso c128ListApprox (1.0e~13, T.toList hmR, T.toList hmRRef));
      check ("syrk Upper / herk Lower / syr2k Lower / her2k Upper",
        List.all (fn i => List.all (fn j =>
          (i > j orelse approx (1.0e~13, T.get (sk, [i, j]), T.get (skRef, [i, j])))) [0, 1, 2]) [0, 1, 2]
        andalso List.all (fn i => List.all (fn j =>
          (i < j orelse c128Approx (1.0e~13, T.get (hk, [i, j]), T.get (hkRef, [i, j])))) [0, 1]) [0, 1]
        andalso List.all (fn i => List.all (fn j =>
          (i < j orelse approx (1.0e~13, T.get (sk2, [i, j]), T.get (sk2Ref, [i, j])))) [0, 1, 2]) [0, 1, 2]
        andalso List.all (fn i => List.all (fn j =>
          (i > j orelse c128Approx (1.0e~13, T.get (hk2, [i, j]), T.get (hk2Ref, [i, j])))) [0, 1]) [0, 1]);
      check ("F64 trsm inverts trmm across all 16 (side,uplo,trans,diag) modes", trmmTrsmF64Ok);
      check ("C128 trsm inverts trmm across all 12 (side,uplo,trans) modes", trmmTrsmC128Ok)
    end

  fun testBatchedAndAlgebraicLaws () =
    let
      val v1 = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val v2 = T.fromList D.f64 ([3], [4.0, 5.0, 6.0])
      val m23 = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val m32 = T.fromList D.f64 ([3, 2], [1.0, 0.0, 0.0, 1.0, 1.0, 1.0])
      (* matmul 1D-1D, 1D-2D, 2D-1D, ND-broadcast *)
      val mm11 = B.matmul (v1, v2)
      val mm12 = B.matmul (v1, m32)
      val mm21 = B.matmul (m23, v1)
      val batchA = T.tabulate D.f64 ([2, 1, 3, 4], fn [b, _, i, k] => Real.fromInt (b * 10 + i + k) | _ => 0.0)
      val batchB = T.tabulate D.f64 ([1, 3, 4, 2], fn [_, c, k, j] => Real.fromInt (c * 5 + k - j) | _ => 0.0)
      val mmND = B.matmul (batchA, batchB)
      val bmmA = T.tabulate D.f64 ([2, 3, 4], fn [b, i, k] => Real.fromInt (b + i + k) | _ => 0.0)
      val bmmB = T.tabulate D.f64 ([2, 4, 2], fn [b, k, j] => Real.fromInt (b * 2 + k + j) | _ => 0.0)
      val bmmR = B.bmm (bmmA, bmmB)
      val mvR = B.mv (bmmA, T.fromList D.f64 ([2, 4], [1.0, 0.0, ~1.0, 2.0, 0.0, 1.0, 1.0, ~1.0]))

      (* Seeded property laws: (AB)C = A(BC) and (AB)^H = B^H A^H *)
      val g0 = Random.fromSeed 0wxABCD0123456789EF
      fun propLoop (0, _) = true
        | propLoop (iter, g) =
            let
              val (m, g1) = Random.int (1, 8) g
              val (k1, g2) = Random.int (1, 8) g1
              val (k2, g3) = Random.int (1, 8) g2
              val (n, g4) = Random.int (1, 8) g3
              val (a, g5) = T.randUniform {low = ~2.0, high = 2.0} [m, k1] g4
              val (b, g6) = T.randUniform {low = ~2.0, high = 2.0} [k1, k2] g5
              val (c, g7) = T.randUniform {low = ~2.0, high = 2.0} [k2, n] g6
              val lhs = B.matmul (B.matmul (a, b), c)
              val rhs = B.matmul (a, B.matmul (b, c))
              val abH = T.transpose (B.matmul (a, b))
              val bhah = B.matmul (T.transpose b, T.transpose a)
              val ok =
                realListApprox (1.0e~11, T.toList lhs, T.toList rhs)
                andalso realListApprox (1.0e~12, T.toList abH, T.toList bhah)
            in
              ok andalso propLoop (iter - 1, g7)
            end
      val cA = T.fromList D.c128 ([2, 3], [
        {re = 1.0, im = 2.0}, {re = ~1.0, im = 0.5}, {re = 2.0, im = ~1.0},
        {re = 0.0, im = 3.0}, {re = 1.5, im = ~2.0}, {re = 1.0, im = 1.0}
      ])
      val cB = T.fromList D.c128 ([3, 2], [
        {re = 2.0, im = ~1.0}, {re = 1.0, im = 0.0},
        {re = 0.5, im = 1.5}, {re = ~2.0, im = 1.0},
        {re = 1.0, im = ~2.0}, {re = 3.0, im = 0.5}
      ])
      val cAbH = T.conj (T.transpose (B.matmul (cA, cB)))
      val cBhAh = B.matmul (T.conj (T.transpose cB), T.conj (T.transpose cA))
    in
      check ("matmul 1D/2D/ND broadcast",
        T.shape mm11 = [] andalso approx (1.0e~14, T.item mm11, 32.0)
        andalso T.shape mm12 = [2] andalso realListApprox (1.0e~14, T.toList mm12, [4.0, 5.0])
        andalso T.shape mm21 = [2] andalso realListApprox (1.0e~14, T.toList mm21, [14.0, 32.0])
        andalso T.shape mmND = [2, 3, 3, 2]);
      check ("bmm & batched mv shapes & values",
        T.shape bmmR = [2, 3, 2]
        andalso approx (1.0e~14, T.get (bmmR, [1, 2, 1]),
                  T.get (B.matmul (T.slice (bmmA, [T.Idx 1]), T.slice (bmmB, [T.Idx 1])), [2, 1]))
        andalso T.shape mvR = [2, 3]
        andalso realListApprox (1.0e~14, T.toList mvR, [4.0, 6.0, 8.0, 1.0, 2.0, 3.0]));
      Expect.raises ("bmm rejects 2D", fn E.TensorError {code = E.ShapeMismatch, ...} => true | _ => false,
        fn () => B.bmm (m23, m32));
      check ("seeded associativity & transpose laws (25 cases)", propLoop (25, g0));
      check ("complex (AB)^H = B^H A^H",
        c128ListApprox (1.0e~13, T.toList cAbH, T.toList cBhAh))
    end

  fun testBackendHooks () =
    let
      val pure = B.pureBackend
      val calls = ref 0
      val lastDims = ref (0, 0, 0)
      val mock : B.backend = {
        name = "mock-accel",
        minFlops = IntInf.fromInt 1000,
        dgemm = SOME (fn args =>
          (calls := !calls + 1;
           lastDims := (#m args, #n args, #k args);
           RealArray.update (#c args, #cOff args, 777.0))),
        sgemm = NONE,
        zgemm = NONE,
        cgemm = NONE
      }
      val smallA = T.ones D.f64 [2, 2]
      val smallB = T.ones D.f64 [2, 2]
      val bigA = T.ones D.f64 [10, 10]
      val bigB = T.ones D.f64 [10, 10]
      exception Boom
      val innerName = ref ""
      val resSmall = ref (T.zeros D.f64 [1])
      val resBig = ref (T.zeros D.f64 [1])
    in
      check ("initial currentBackend is pureBackend",
        #name (B.currentBackend ()) = #name pure);
      B.withBackend mock (fn () =>
        (check ("withBackend sets mock", #name (B.currentBackend ()) = "mock-accel");
         resSmall := B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = smallA, b = smallB, beta = 0.0, c = NONE};
         check ("below minFlops uses pure-SML", !calls = 0 andalso approx (1.0e~14, T.get (!resSmall, [0, 0]), 2.0));
         resBig := B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bigA, b = bigB, beta = 0.0, c = NONE};
         check ("above minFlops invokes mock", !calls = 1 andalso !lastDims = (10, 10, 10)
           andalso approx (1.0e~14, T.get (!resBig, [0, 0]), 777.0));
         (* Nested withBackend *)
         B.withBackend pure (fn () =>
           innerName := #name (B.currentBackend ()));
         check ("nested withBackend restored mock",
           !innerName = #name pure andalso #name (B.currentBackend ()) = "mock-accel")));
      check ("withBackend restored pure after normal return",
        #name (B.currentBackend ()) = #name pure);
      (B.withBackend mock (fn () => raise Boom)) handle Boom => ();
      check ("withBackend restored pure after exception unwind",
        #name (B.currentBackend ()) = #name pure)
    end

  fun testAuditNumericalEdgeCases () =
    let
      val nan = 0.0 / 0.0
      val inf = Real.posInf
      val nan32 = r32 nan
      val inf32 = r32 inf
      val a2 = T.fromList D.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])
      val b2 = T.fromList D.f64 ([2, 2], [5.0, 6.0, 7.0, 8.0])
      val cNan = T.fromList D.f64 ([2, 2], [nan, inf, ~inf, nan])
      val aNan = T.fromList D.f64 ([2, 2], [nan, 1.0, inf, 2.0])

      (* beta = 0 zeroes C even when C has NaN/Inf; alpha = 0 ignores NaN/Inf in A/B *)
      val gBeta0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = a2, b = b2, beta = 0.0, c = SOME cNan}
      val gAlpha0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 0.0, a = aNan, b = b2, beta = 2.0, c = SOME a2}
      val gBoth0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 0.0, a = aNan, b = b2, beta = 0.0, c = SOME cNan}

      (* F32 & C64 alpha = 0 / beta = 0 NaN safety *)
      val a32Nan = T.fromList D.f32 ([2, 2], [nan32, r32 1.0, inf32, r32 2.0])
      val b32 = T.fromList D.f32 ([2, 2], List.map r32 [1.0, 2.0, 3.0, 4.0])
      val c32Nan = T.fromList D.f32 ([2, 2], [nan32, inf32, nan32, inf32])
      val g32Alpha0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = r32 0.0, a = a32Nan, b = b32, beta = r32 2.0, c = SOME b32}
      val g32Both0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = r32 0.0, a = a32Nan, b = b32, beta = r32 0.0, c = SOME c32Nan}

      val c64Nan = T.fromList D.c64 ([2, 2], List.tabulate (4, fn _ => c64From64 {re = nan, im = inf}))
      val c64One = T.fromList D.c64 ([2, 2], List.tabulate (4, fn _ => c64From64 {re = 1.0, im = 2.0}))
      val g64Both0 = B.gemm {transA = B.NoTrans, transB = B.NoTrans,
                             alpha = c64From64 {re = 0.0, im = 0.0}, a = c64Nan, b = c64One,
                             beta = c64From64 {re = 0.0, im = 0.0}, c = SOME c64Nan}

      (* axpy with alpha = 0 ignores NaN in x *)
      val yClean = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val xNan = T.fromList D.f64 ([3], [nan, inf, ~inf])
      val ax0 = B.axpy {alpha = 0.0, x = xNan, y = yClean}

      (* trsm with alpha = 0 ignores zero diagonal in A and NaN in B *)
      val aZeroDiag = T.zeros D.f64 [2, 2]
      val trsm0 = B.trsm {side = B.Left, uplo = B.Lower, trans = B.NoTrans, diag = B.NonUnit, alpha = 0.0} (aZeroDiag, cNan)

      (* nrm2: empty, near-maxFinite, subnormals, complex extreme, NaN/Inf order independence *)
      val nrmEmpty = B.nrm2 (T.zeros D.f64 [0])
      val nrmHuge = B.nrm2 (T.fromList D.f64 ([2], [1.0e308, 1.0e308]))
      val nrmSub = B.nrm2 (T.fromList D.f64 ([2], [1.0e~320, 1.0e~320]))
      val nrmNanInf = B.nrm2 (T.fromList D.f64 ([2], [nan, inf]))
      val nrmInfNan = B.nrm2 (T.fromList D.f64 ([2], [inf, nan]))
      val nrmInf = B.nrm2 (T.fromList D.f64 ([2], [1.0, inf]))
      val nrmC128Big = B.nrm2 (T.fromList D.c128 ([1], [{re = 3.0e200, im = 4.0e200}]))

      (* iamax: consistent NaN propagation regardless of position *)
      val im0 = B.iamax (T.fromList D.f64 ([3], [nan, 1.0, 5.0]))
      val im1 = B.iamax (T.fromList D.f64 ([3], [1.0, nan, 5.0]))
      val im2 = B.iamax (T.fromList D.f64 ([3], [1.0, 5.0, nan]))

      (* rotg near maxFinite (previously overflowed scale = aa + bb -> NaN) *)
      val rg1 = B.rotg (1.0e308, 9.0e307)
      val rg2 = B.rotg (1.5e308, 1.5e308)
      val rgSub = B.rotg (3.0e~320, 4.0e~320)

      (* Complex syrk with ConjTrans stays symmetric (A^T * A) *)
      val zA = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 1.0}, {re = 2.0, im = ~1.0},
        {re = 0.0, im = 2.0}, {re = 1.0, im = 3.0}
      ])
      val skC = B.syrk {uplo = B.Upper, trans = B.ConjTrans, alpha = {re = 1.0, im = 0.0}, a = zA,
                        beta = {re = 0.0, im = 0.0}, c = NONE}
      val skCRef = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = {re = 1.0, im = 0.0}, a = zA, b = zA,
                           beta = {re = 0.0, im = 0.0}, c = NONE}
    in
      check ("F64 gemm beta=0 zeroes NaN C, alpha=0 ignores NaN A",
        realListApprox (1.0e~12, T.toList gBeta0, [19.0, 22.0, 43.0, 50.0])
        andalso realListApprox (1.0e~12, T.toList gAlpha0, [2.0, 4.0, 6.0, 8.0])
        andalso realListApprox (1.0e~14, T.toList gBoth0, [0.0, 0.0, 0.0, 0.0]));
      check ("F32 & C64 gemm alpha=0 / beta=0 NaN safety",
        realListApprox (1.0e~5, List.map r32To64 (T.toList g32Alpha0), [2.0, 4.0, 6.0, 8.0])
        andalso realListApprox (1.0e~6, List.map r32To64 (T.toList g32Both0), [0.0, 0.0, 0.0, 0.0])
        andalso c128ListApprox (1.0e~6, List.map c64To128 (T.toList g64Both0),
                  List.tabulate (4, fn _ => {re = 0.0, im = 0.0})));
      check ("axpy alpha=0 ignores NaN x & trsm alpha=0 ignores zero diag / NaN B",
        realListApprox (1.0e~14, T.toList ax0, [1.0, 2.0, 3.0])
        andalso realListApprox (1.0e~14, T.toList trsm0, [0.0, 0.0, 0.0, 0.0]));
      check ("nrm2 empty, near-maxFinite, subnormals, complex big, NaN/Inf symmetry",
        Real.== (nrmEmpty, 0.0)
        andalso Real.isFinite nrmHuge andalso Real.abs (nrmHuge / 1.0e308 - Math.sqrt 2.0) < 1.0e~14
        andalso nrmSub > 0.0 andalso Real.isFinite nrmSub
        andalso Real.isNan nrmNanInf andalso Real.isNan nrmInfNan
        andalso (not (Real.isFinite nrmInf) andalso not (Real.isNan nrmInf) andalso nrmInf > 0.0)
        andalso Real.abs (nrmC128Big / 1.0e200 - 5.0) < 1.0e~13);
      check ("iamax propagates first NaN consistently across positions",
        im0 = 0 andalso im1 = 1 andalso im2 = 2);
      check ("rotg avoids overflow at 1e308 and preserves unit norm on subnormals",
        Real.isFinite (#r rg1) andalso approx (1.0e~14, #c rg1 * #c rg1 + #s rg1 * #s rg1, 1.0)
        andalso Real.isFinite (#c rg2) andalso Real.isFinite (#s rg2)
        andalso approx (1.0e~14, #c rg2 * #c rg2 + #s rg2 * #s rg2, 1.0)
        andalso approx (1.0e~12, #c rgSub * #c rgSub + #s rgSub * #s rgSub, 1.0));
      check ("complex syrk keeps symmetric A^T*A",
        c128Approx (1.0e~13, T.get (skC, [0, 0]), T.get (skCRef, [0, 0]))
        andalso c128Approx (1.0e~13, T.get (skC, [0, 1]), T.get (skCRef, [0, 1]))
        andalso c128Approx (1.0e~13, T.get (skC, [1, 1]), T.get (skCRef, [1, 1])))
    end

  val tests =
    Test.describe "tensor/blas"
      [Test.it "level1-all-dtypes" testLevel1AllDtypes,
       Test.it "level2-all-dtypes" testLevel2AllDtypes,
       Test.it "level3-gemm-edge-sizes-and-generic" testLevel3GemmEdgeSizesAndGeneric,
       Test.it "level3-symm-herm-syrk-trmm-trsm" testLevel3SymmHermSyrkTrmmTrsm,
       Test.it "batched-and-algebraic-laws" testBatchedAndAlgebraicLaws,
       Test.it "blas-backend-hooks" testBackendHooks,
       Test.it "audit-numerical-edge-cases" testAuditNumericalEdgeCases]
end

structure TensorBlasTestsMain =
  Main (struct val name = "tensor/blas" val tests = TensorBlasTests.tests end)
val () = TensorBlasTestsMain.main ()
