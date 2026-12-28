(* libraries: test/unit test/property random rational tensor sparse *)
(* Black-box acceptance and property tests for SparseMat algebra (Gustavson SpGEMM,
   SpADD/axpby, blocked SpMM vs SpMV vs Blas.matmul, kron/kronsum/bmat/hstack/
   vstack/blockDiag, sliceRows/sliceCols/permute, norms/trace), LinearOp algebra
   + onenormest, and SparseBackend.withBackend dispatch hooks. *)
structure SparseMatAlgebraTests =
struct
  structure E = SparseError
  structure SL = SparseLimits
  structure SBK = SparseBackend
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure SM = SparseMat
  structure LO = LinearOp
  structure Q = Rational

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun q (n : int, d : int) : Q.t = Q.make (IntInf.fromInt n, IntInf.fromInt d)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun tensorCloseF64 (eps : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso T.allClose {rtol = eps, atol = eps, equalNan = false} (a, b)

  fun tensorCloseC128 (eps : real) (a : T.c128, b : T.c128) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (x, y) => c128Approx (eps, x, y)) (T.toList a, T.toList b)

  fun tensorEqBy (eqFn : 'a * 'a -> bool) (a : 'a T.t, b : 'a T.t) : bool =
    T.shape a = T.shape b andalso ListPair.all eqFn (T.toList a, T.toList b)

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k =
            if k >= 7 then raise Div
            else if (a * k) mod 7 = 1 then k
            else find (k + 1)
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

  fun testSpGemmAndLimits () =
    let
      val a = SM.fromTriplets D.f64 {
        rows = 3, cols = 4,
        entries = [(0, 0, 1.0), (0, 2, ~2.0), (2, 1, 3.0), (2, 3, 4.0)]
      }
      val b = SM.fromTriplets D.f64 {
        rows = 4, cols = 2,
        entries = [(0, 0, 5.0), (2, 0, 2.5), (1, 1, ~1.0), (3, 1, 2.0), (2, 1, 0.5)]
      }
      val cSparse = SM.matMul (a, b)
      val cDense = B.matmul (SM.toTensor a, SM.toTensor b)

      (* Zero-row & mixed-format SpGEMM *)
      val cFromCscDia = SM.matMul (SM.toCsc a, SM.toDia b)

      (* Complex C128 SpGEMM *)
      val ca = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = 1.0, im = 2.0}), (0, 1, {re = 0.0, im = ~1.0}), (1, 1, {re = 3.0, im = 0.0})]
      }
      val cb = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 1, {re = 2.0, im = 1.0}), (1, 0, {re = 1.0, im = ~1.0}), (1, 1, {re = 0.5, im = 0.5})]
      }
      val ccSparse = SM.matMul (ca, cb)
      val ccDense = B.matmul (SM.toTensor ca, SM.toTensor cb)

      (* Exact Rational and GF(7) SpGEMM *)
      val qa = SM.fromTriplets D.rational {
        rows = 2, cols = 2,
        entries = [(0, 0, q (1, 2)), (0, 1, q (2, 3)), (1, 1, q (~3, 4))]
      }
      val qb = SM.fromTriplets D.rational {
        rows = 2, cols = 2,
        entries = [(0, 0, q (4, 5)), (1, 0, q (3, 2)), (1, 1, q (2, 9))]
      }
      val qcSparse = SM.matMul (qa, qb)
      val qcDense = B.matmul (SM.toTensor qa, SM.toTensor qb)

      val gf7 = mkGf7 ()
      val ga = SM.fromTriplets gf7 {rows = 2, cols = 2, entries = [(0, 0, 3), (0, 1, 5), (1, 1, 4)]}
      val gb = SM.fromTriplets gf7 {rows = 2, cols = 2, entries = [(0, 1, 2), (1, 0, 6), (1, 1, 3)]}
      val gcSparse = SM.matMul (ga, gb)
      val gcDense = B.matmul (SM.toTensor ga, SM.toTensor gb)

      (* Explicit structural zero cancellation in SpGEMM *)
      val za = SM.fromTriplets D.f64 {rows = 1, cols = 2, entries = [(0, 0, 2.0), (0, 1, ~2.0)]}
      val zb = SM.fromTriplets D.f64 {rows = 2, cols = 1, entries = [(0, 0, 3.0), (1, 0, 3.0)]}
      val zc = SM.matMul (za, zb)

      val tightLim : SL.t = {
        maxDim = 100,
        maxNnz = 2,
        maxFactorNnz = 100,
        maxDenseBytes = IntInf.fromInt 100000,
        maxFormatBytes = IntInf.fromInt 100000,
        maxTensorRank = 8,
        maxBlockSize = 16
      }
    in
      check ("F64 Gustavson SpGEMM matches Blas.matmul",
        tensorCloseF64 1.0e~12 (SM.toTensor cSparse, cDense));
      check ("Mixed CSC * DIA SpGEMM matches Blas.matmul",
        tensorCloseF64 1.0e~12 (SM.toTensor cFromCscDia, cDense));
      check ("C128 SpGEMM matches Blas.matmul",
        tensorCloseC128 1.0e~12 (SM.toTensor ccSparse, ccDense));
      check ("Rational SpGEMM matches Blas.matmul",
        tensorEqBy op = (SM.toTensor qcSparse, qcDense));
      check ("GF(7) SpGEMM matches Blas.matmul",
        tensorEqBy op = (SM.toTensor gcSparse, gcDense));
      check ("SpGEMM preserves cancelling structural zero",
        SM.nnz zc = 1 andalso Real.== (SM.sub (zc, 0, 0), 0.0));
      expectSparseErr ("matMulWithLimits enforces maxNnz LimitExceeded", E.LimitExceeded,
        fn () => SM.matMulWithLimits tightLim (a, b));
      expectSparseErr ("matMul dimension mismatch", E.DimensionMismatch,
        fn () => SM.matMul (b, a))
    end

  fun testSpAddAxpbyScaleHadamard () =
    let
      val a = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 2.0), (0, 2, ~1.0), (1, 1, 4.0), (2, 0, 3.0)]
      }
      val b = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, ~2.0), (0, 1, 5.0), (1, 1, 1.5), (2, 2, ~4.0)]
      }
      val sumAB = SM.add (a, b)
      val diffAB = SM.subMat (a, b)
      val linComb = SM.axpby {alpha = 2.0, a = SM.toCsc a, beta = ~3.0, b = SM.toCoo b}
      val scaledA = SM.scale (2.5, a)
      val negA = SM.neg a
      val hadAB = SM.hadamard (a, b)

      val da = SM.toTensor a
      val db = SM.toTensor b
      val expectedLin = T.map2 D.f64 (fn (x, y) => 2.0 * x - 3.0 * y) (da, db)
      val expectedHad = T.map2 D.f64 (fn (x, y) => x * y) (da, db)
    in
      check ("SpADD matches dense and preserves cancelling zero at (0,0)",
        SM.nnz sumAB = 6
        andalso Real.== (SM.sub (sumAB, 0, 0), 0.0)
        andalso tensorCloseF64 1.0e~13 (SM.toTensor sumAB, T.map2 D.f64 op + (da, db)));
      check ("subMat matches dense",
        tensorCloseF64 1.0e~13 (SM.toTensor diffAB, T.map2 D.f64 op - (da, db)));
      check ("axpby mixed CSC/COO matches dense",
        tensorCloseF64 1.0e~13 (SM.toTensor linComb, expectedLin));
      check ("scale & neg match dense",
        tensorCloseF64 1.0e~13 (SM.toTensor scaledA, T.map D.f64 (fn x => 2.5 * x) da)
        andalso tensorCloseF64 1.0e~13 (SM.toTensor negA, T.map D.f64 ~ da));
      check ("hadamard matches dense & has intersection nnz",
        SM.nnz hadAB = 2
        andalso tensorCloseF64 1.0e~13 (SM.toTensor hadAB, expectedHad))
    end

  fun testSpmvAndBlockedSpmmVsBlas () =
    let
      (* 4x6 F64 matrix divisible by (2, 2) and (2, 3) *)
      val denseA = T.fromList D.f64 ([4, 6], [
        1.0,  0.0,  2.0,  0.0, ~1.5,  0.0,
        0.0,  3.0,  0.0, ~4.0,  0.0,  2.0,
       ~2.0,  0.0,  0.5,  0.0,  1.0,  0.0,
        0.0,  1.5,  0.0,  2.5,  0.0, ~3.0
      ])
      val csrA = SM.fromTensor {tol = 0.0} denseA
      val formats = [
        ("Csr", SM.Csr), ("Csc", SM.Csc), ("Coo", SM.Coo),
        ("Bsr(2,2)", SM.Bsr (2, 2)), ("Bsc(2,3)", SM.Bsc (2, 3)), ("Dia", SM.Dia)
      ]
      val xVec = T.fromList D.f64 ([6], [1.0, ~2.0, 0.5, 3.0, ~1.0, 2.5])
      val yVec = T.fromList D.f64 ([4], [2.0, ~1.0, 0.25, 4.0])
      val xMat = T.fromList D.f64 ([6, 5], List.tabulate (30, fn i => Real.fromInt ((i mod 7) - 3) * 0.5))
      val yMat = T.fromList D.f64 ([4, 5], List.tabulate (20, fn i => Real.fromInt ((i mod 5) - 2) * 0.75))

      val refAx = B.gemv {trans = B.NoTrans, alpha = 1.0, a = denseA, x = xVec, beta = 0.0, y = NONE}
      val refATy = B.gemv {trans = B.Trans, alpha = 1.0, a = denseA, x = yVec, beta = 0.0, y = NONE}
      val refAX = B.matmul (denseA, xMat)
      val refATY = B.matmul (T.transpose denseA, yMat)

      (* C128 SpMV / SpMM with H vs T *)
      val denseCA = T.fromList D.c128 ([2, 3], [
        {re = 1.0, im = 2.0}, {re = 0.0, im = 0.0}, {re = ~1.0, im = 0.5},
        {re = 0.0, im = ~3.0}, {re = 2.0, im = 1.0}, {re = 0.0, im = 0.0}
      ])
      val csrCA = SM.fromTensor {tol = 0.0} denseCA
      val cyVec = T.fromList D.c128 ([2], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 0.5}])
      val cyMat = T.fromList D.c128 ([2, 2], [
        {re = 1.0, im = 0.5}, {re = ~1.0, im = 2.0},
        {re = 0.0, im = ~1.0}, {re = 3.0, im = ~0.5}
      ])
      val refCAHy = B.gemv {trans = B.ConjTrans, alpha = {re = 1.0, im = 0.0}, a = denseCA, x = cyVec, beta = {re = 0.0, im = 0.0}, y = NONE}
      val refCAHY = B.gemm {transA = B.ConjTrans, transB = B.NoTrans, alpha = {re = 1.0, im = 0.0}, a = denseCA, b = cyMat, beta = {re = 0.0, im = 0.0}, c = NONE}
    in
      List.app (fn (label, fmt) =>
        let
          val m = SM.convert fmt csrA
          val ax = SM.matVec (m, xVec)
          val axReal = SM.matVecReal (m, T.toRealVector xVec)
          val aty = SM.matVecT (m, yVec)
          val atyReal = SM.matVecTReal (m, T.toRealVector yVec)
          val spmm = SM.matMulDense (m, xMat)
          val spmmT = SM.matMulDenseT (m, yMat)
          (* Consistency: column j of SpMM equals SpMV on column j of X *)
          val col2 = T.slice (xMat, [T.All, T.Idx 2])
          val spmvCol2 = SM.matVec (m, col2)
          val spmmCol2 = T.slice (spmm, [T.All, T.Idx 2])
        in
          check (label ^ " matVec == Blas.gemv", tensorCloseF64 1.0e~12 (ax, refAx));
          check (label ^ " matVecReal == Blas.gemv",
            tensorCloseF64 1.0e~12 (T.fromRealVector ([4], axReal), refAx));
          check (label ^ " matVecT == Blas.gemv(Trans)", tensorCloseF64 1.0e~12 (aty, refATy));
          check (label ^ " matVecTReal == Blas.gemv(Trans)",
            tensorCloseF64 1.0e~12 (T.fromRealVector ([6], atyReal), refATy));
          check (label ^ " matMulDense == Blas.matmul", tensorCloseF64 1.0e~12 (spmm, refAX));
          check (label ^ " matMulDenseT == Blas.matmul(A^T, Y)", tensorCloseF64 1.0e~12 (spmmT, refATY));
          check (label ^ " SpMM col == SpMV col", tensorCloseF64 1.0e~12 (spmmCol2, spmvCol2))
        end) formats;

      check ("C128 matVecH == Blas.gemv(ConjTrans)",
        tensorCloseC128 1.0e~12 (SM.matVecH (csrCA, cyVec), refCAHy));
      check ("C128 matMulDenseH == Blas.gemm(ConjTrans)",
        tensorCloseC128 1.0e~12 (SM.matMulDenseH (csrCA, cyMat), refCAHY))
    end

  fun testBlockOpsKronSlicePermute () =
    let
      val a = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 0, 3.0)]
      }
      val b = SM.fromTriplets D.f64 {
        rows = 2, cols = 3,
        entries = [(0, 1, 4.0), (1, 0, ~1.0), (1, 2, 5.0)]
      }
      val bSq = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 2.0), (1, 1, ~3.0)]
      }
      val hs = SM.hstack [a, b]
      val vs = SM.vstack [a, SM.transpose bSq]
      val bd = SM.blockDiag [a, b]
      val bm = SM.bmat [[SOME a, NONE], [NONE, SOME bSq]]
      val kr = SM.kron (a, b)
      val ks = SM.kronsum (a, bSq)

      (* Expected dense kron(A, B) *)
      val da = SM.toTensor a
      val db = SM.toTensor b
      val expectedKron = T.tabulate D.f64 ([4, 6], fn [r, c] =>
        T.get (da, [r div 2, c div 3]) * T.get (db, [r mod 2, c mod 3])
      | _ => 0.0)
      (* Expected kronsum(A, B) = A (x) I_2 + I_2 (x) B *)
      val expectedKronsum =
        SM.toTensor (SM.add (SM.kron (a, SM.eye D.f64 2), SM.kron (SM.eye D.f64 2, bSq)))

      (* sliceRows, sliceCols, permute *)
      val m = SM.fromTriplets D.f64 {
        rows = 3, cols = 4,
        entries = [(0, 1, 10.0), (1, 0, 20.0), (1, 3, 30.0), (2, 2, 40.0)]
      }
      val sr = SM.sliceRows (m, Vector.fromList [2, 0, 2])
      val sc = SM.sliceCols (m, Vector.fromList [3, 1])
      val pm = SM.permute {
        rowPerm = SOME (Vector.fromList [2, 0, 1]),
        colPerm = SOME (Vector.fromList [1, 3, 0, 2])
      } m
      val expectedPm = T.tabulate D.f64 ([3, 4], fn [r, c] =>
        let
          val rp = Vector.fromList [2, 0, 1]
          val cp = Vector.fromList [1, 3, 0, 2]
        in
          SM.sub (m, Vector.sub (rp, r), Vector.sub (cp, c))
        end | _ => 0.0)

      val tril0 = SM.tril 0 m
      val triu1 = SM.triu 1 m
      val scaledR = SM.scaleRows (m, T.fromList D.f64 ([3], [2.0, ~1.0, 0.5]))
      val scaledC = SM.scaleCols (m, T.fromList D.f64 ([4], [1.0, 2.0, 3.0, 4.0]))
      val rNormSq = SM.rowNormsSq m
      val cNormSq = SM.colNormsSq m
    in
      check ("hstack shape and blocks",
        SM.shape hs = (2, 5)
        andalso Real.== (SM.sub (hs, 0, 1), 2.0)
        andalso Real.== (SM.sub (hs, 0, 3), 4.0)
        andalso Real.== (SM.sub (hs, 1, 4), 5.0));
      check ("vstack shape and blocks",
        SM.shape vs = (4, 2)
        andalso Real.== (SM.sub (vs, 2, 0), 2.0)
        andalso Real.== (SM.sub (vs, 3, 1), ~3.0));
      check ("blockDiag shape and blocks",
        SM.shape bd = (4, 5)
        andalso Real.== (SM.sub (bd, 0, 1), 2.0)
        andalso Real.== (SM.sub (bd, 3, 4), 5.0)
        andalso Real.== (SM.sub (bd, 0, 3), 0.0));
      check ("bmat matches blockDiag",
        tensorCloseF64 1.0e~13 (SM.toTensor bm, SM.toTensor (SM.blockDiag [a, bSq])));
      check ("kron matches dense Kronecker product",
        tensorCloseF64 1.0e~13 (SM.toTensor kr, expectedKron));
      check ("kronsum matches A(x)I + I(x)B",
        tensorCloseF64 1.0e~13 (SM.toTensor ks, expectedKronsum));
      expectSparseErr ("kronsum rejects non-square matrix", E.NotSquare,
        fn () => SM.kronsum (a, b));
      check ("sliceRows allows repeated/reordered rows",
        SM.shape sr = (3, 4)
        andalso Real.== (SM.sub (sr, 0, 2), 40.0)
        andalso Real.== (SM.sub (sr, 1, 1), 10.0)
        andalso Real.== (SM.sub (sr, 2, 2), 40.0));
      check ("sliceCols extracts columns in order",
        SM.shape sc = (3, 2)
        andalso Real.== (SM.sub (sc, 1, 0), 30.0)
        andalso Real.== (SM.sub (sc, 0, 1), 10.0));
      check ("permute matches A[p, q]",
        tensorCloseF64 1.0e~13 (SM.toTensor pm, expectedPm));
      expectSparseErr ("sliceRows out of bounds", E.IndexOutOfBounds,
        fn () => SM.sliceRows (m, Vector.fromList [3]));
      expectSparseErr ("permute non-bijective rowPerm", E.InvalidOption,
        fn () => SM.permute {rowPerm = SOME (Vector.fromList [0, 0, 1]), colPerm = NONE} m);
      check ("tril/triu",
        Real.== (SM.sub (tril0, 1, 0), 20.0)
        andalso Real.== (SM.sub (tril0, 0, 1), 0.0)
        andalso Real.== (SM.sub (triu1, 0, 1), 10.0)
        andalso Real.== (SM.sub (triu1, 2, 2), 0.0));
      check ("scaleRows/scaleCols",
        Real.== (SM.sub (scaledR, 0, 1), 20.0)
        andalso Real.== (SM.sub (scaledR, 1, 3), ~30.0)
        andalso Real.== (SM.sub (scaledC, 1, 3), 120.0));
      check ("rowNormsSq/colNormsSq",
        tensorCloseF64 1.0e~12 (rNormSq, T.fromList D.f64 ([3], [100.0, 1300.0, 1600.0]))
        andalso tensorCloseF64 1.0e~12 (cNormSq, T.fromList D.f64 ([4], [400.0, 100.0, 1600.0, 900.0])))
    end

  fun testNormsAndTrace () =
    let
      val m = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 1.0), (0, 2, ~4.0),
          (1, 1, ~2.0), (1, 2, 3.0),
          (2, 0, 5.0), (2, 1, 1.0)
        ]
      }
      val huge = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 3.0e200), (1, 1, 4.0e200)]
      }
      val tiny = SM.fromTriplets D.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 3.0e~200), (1, 1, 4.0e~200)]
      }
      val mc = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = 3.0, im = 4.0}), (1, 0, {re = 0.0, im = ~12.0})]
      }
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val mNanF64 = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, nan), (1, 1, 1.0)]}
      val mInfF64 = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 1.0), (1, 1, negInf)]}
      val mNanC128 = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = 1.0, im = nan}), (1, 1, {re = 2.0, im = 0.0})]
      }
      val mInfC128 = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = posInf, im = 0.0}), (1, 1, {re = 1.0, im = 0.0})]
      }
    in
      check ("F64 normFro/norm1/normInf/normMax/trace",
        approx (1.0e~12, SM.normFro m, Math.sqrt (1.0 + 16.0 + 4.0 + 9.0 + 25.0 + 1.0))
        andalso approx (1.0e~12, SM.norm1 m, 7.0)
        andalso approx (1.0e~12, SM.normInf m, 6.0)
        andalso approx (1.0e~12, SM.normMax m, 5.0)
        andalso approx (1.0e~12, SM.trace m, ~1.0));
      check ("overflow/underflow-safe normFro",
        approx (1.0e186, SM.normFro huge, 5.0e200)
        andalso approx (1.0e~214, SM.normFro tiny, 5.0e~200));
      check ("C128 normFro/norm1/normInf/normMax/trace",
        approx (1.0e~12, SM.normFro mc, 13.0)
        andalso approx (1.0e~12, SM.norm1 mc, 17.0)
        andalso approx (1.0e~12, SM.normInf mc, 12.0)
        andalso approx (1.0e~12, SM.normMax mc, 12.0)
        andalso c128Approx (1.0e~12, SM.trace mc, {re = 3.0, im = 4.0}));
      expectSparseErr ("F64 normFro rejects NaN", E.NonFiniteInput, fn () => SM.normFro mNanF64);
      expectSparseErr ("F64 norm1 rejects Inf", E.NonFiniteInput, fn () => SM.norm1 mInfF64);
      expectSparseErr ("F64 normInf rejects NaN", E.NonFiniteInput, fn () => SM.normInf mNanF64);
      expectSparseErr ("F64 normMax rejects Inf", E.NonFiniteInput, fn () => SM.normMax mInfF64);
      expectSparseErr ("C128 normFro rejects NaN", E.NonFiniteInput, fn () => SM.normFro mNanC128);
      expectSparseErr ("C128 norm1 rejects Inf", E.NonFiniteInput, fn () => SM.norm1 mInfC128);
      expectSparseErr ("C128 normInf rejects NaN", E.NonFiniteInput, fn () => SM.normInf mNanC128);
      expectSparseErr ("C128 normMax rejects Inf", E.NonFiniteInput, fn () => SM.normMax mInfC128)
    end

  fun testLinearOpAlgebraAndOnenormest () =
    let
      val aMat = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 2.0), (0, 1, ~1.0),
          (1, 0, 0.5), (1, 1, 3.0), (1, 2, ~2.0),
          (2, 1, 1.0), (2, 2, 4.0)
        ]
      }
      val bMat = T.fromList D.f64 ([3, 3], [
        1.0, 2.0, 0.0,
        0.0, ~1.0, 3.0,
        2.0, 0.0, 1.0
      ])
      val opA = LO.fromSparse aMat
      val opB = LO.fromDense bMat
      val opId = LO.identity D.f64 3
      val opZero = LO.zero D.f64 (3, 3)
      val opDiag = LO.fromDiag (T.fromList D.f64 ([3], [2.0, ~3.0, 0.5]))
      val opFn = LO.fromFn D.f64 {
        shape = (3, 3),
        matvec = fn v => SM.matVec (aMat, v),
        rmatvec = SOME (fn v => SM.matVecT (aMat, v)),
        matmat = NONE,
        rmatmat = NONE
      }

      val x = T.fromList D.f64 ([3], [1.0, ~2.0, 3.0])
      val X = T.fromList D.f64 ([3, 2], [1.0, 0.0, ~2.0, 1.0, 3.0, ~1.5])
      val dA = SM.toTensor aMat

      val opSum = LO.add (opA, opB)
      val opSub = LO.sub (opA, opB)
      val opScaled = LO.scale (2.5, opA)
      val opNeg = LO.neg opA
      val opComp = LO.compose (opA, opB)
      val opTrans = LO.transpose opA
      val opAdj = LO.adjoint opA
      val opPow0 = LO.pow (opA, 0)
      val opPow3 = LO.pow (opA, 3)
      val opShift = LO.shift (opA, 1.5)
      val opNorm = LO.normalEq opA

      val refComp = B.matmul (dA, bMat)
      val refPow3 = B.matmul (dA, B.matmul (dA, dA))
      val refShift = T.map2 D.f64 op - (dA, T.map D.f64 (fn v => 1.5 * v) (T.identity D.f64 3))
      val refNorm = B.matmul (T.transpose dA, dA)

      (* Complex adjoint vs transpose *)
      val cMat = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 0, {re = 1.0, im = 2.0}), (0, 1, {re = 3.0, im = ~1.0}), (1, 1, {re = 0.0, im = 4.0})]
      }
      val opC = LO.fromSparse cMat
      val cx = T.fromList D.c128 ([2], [{re = 1.0, im = ~1.0}, {re = 2.0, im = 0.5}])

      (* onenormest checks *)
      val estA = LO.onenormest {t = 2, maxIter = 8, seed = 0w12345} opA
      val trueNorm1A = SM.norm1 aMat
      val estDiag = LO.onenormest {t = 2, maxIter = 5, seed = 0w99} opDiag
      val permMat = SM.fromTriplets D.f64 {
        rows = 6, cols = 6,
        entries = [(0, 3, 1.0), (1, 5, ~7.0), (2, 0, 2.0), (3, 4, ~3.0), (4, 1, 4.0), (5, 2, ~5.0)]
      }
      val estPerm = LO.onenormest {t = 2, maxIter = 8, seed = 0w777} (LO.fromSparse permMat)
    in
      check ("LinearOp add/sub/scale/neg/zero/identity",
        tensorCloseF64 1.0e~12 (LO.matvec (opSum, x),
          B.gemv {trans = B.NoTrans, alpha = 1.0, a = T.map2 D.f64 op + (dA, bMat), x = x, beta = 0.0, y = NONE})
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opSub, x),
          B.gemv {trans = B.NoTrans, alpha = 1.0, a = T.map2 D.f64 op - (dA, bMat), x = x, beta = 0.0, y = NONE})
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opScaled, x),
          T.map D.f64 (fn v => 2.5 * v) (LO.matvec (opA, x)))
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opNeg, x),
          T.map D.f64 ~ (LO.matvec (opA, x)))
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opId, x), x)
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opZero, x), T.zeros D.f64 [3]));
      check ("LinearOp compose/transpose/adjoint/pow/shift/normalEq",
        tensorCloseF64 1.0e~12 (LO.matmat (opComp, X), B.matmul (refComp, X))
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opTrans, x), SM.matVecT (aMat, x))
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opAdj, x), SM.matVecT (aMat, x))
        andalso tensorCloseF64 1.0e~12 (LO.rmatvec (opTrans, x), SM.matVec (aMat, x))
        andalso tensorCloseF64 1.0e~12 (LO.matvec (opPow0, x), x)
        andalso tensorCloseF64 1.0e~12 (LO.matmat (opPow3, X), B.matmul (refPow3, X))
        andalso tensorCloseF64 1.0e~12 (LO.matmat (opShift, X), B.matmul (refShift, X))
        andalso tensorCloseF64 1.0e~12 (LO.matmat (opNorm, X), B.matmul (refNorm, X)));
      check ("LinearOp.fromFn fallback matmat/rmatmat",
        tensorCloseF64 1.0e~12 (LO.matmat (opFn, X), LO.matmat (opA, X))
        andalso tensorCloseF64 1.0e~12 (LO.rmatmat (opFn, X), LO.rmatmat (opA, X)));
      check ("LinearOp C128 adjoint vs transpose",
        tensorCloseC128 1.0e~12 (LO.matvec (LO.adjoint opC, cx), SM.matVecH (cMat, cx))
        andalso tensorCloseC128 1.0e~12 (LO.matvec (LO.transpose opC, cx), SM.matVecT (cMat, cx)));
      check ("onenormest lower-bounds and matches exact ||A||_1",
        estA <= trueNorm1A + 1.0e~12
        andalso approx (1.0e~12, estA, trueNorm1A)
        andalso approx (1.0e~12, estDiag, 3.0)
        andalso estPerm <= 7.0 + 1.0e~12
        andalso approx (1.0e~12, estPerm, 7.0))
    end

  fun testSparseBackendHooks () =
    let
      exception TestBoom
      val pure = SBK.pureBackend
      val spmvCalls = ref 0
      val spmmCalls = ref 0
      val spgemmCalls = ref 0
      val mock : SBK.backend = {
        name = "mock-sparse",
        minNnz = 3,
        minFlops = IntInf.fromInt 10,
        spmvF64 = fn (desc, _) =>
          (spmvCalls := !spmvCalls + 1;
           SOME (RealVector.tabulate (#nrows desc, fn _ => 99.0))),
        spmmF64 = fn (desc, x) =>
          (spmmCalls := !spmmCalls + 1;
           SOME (T.full D.f64 ([#nrows desc, T.dim (x, 1)], 88.0))),
        spgemmF64 = fn (aDesc, bDesc) =>
          (spgemmCalls := !spgemmCalls + 1;
           SOME {
             nrows = #nrows aDesc,
             ncols = #ncols bDesc,
             rowPtr = Vector.tabulate (#nrows aDesc + 1, fn i => if i = 0 then 0 else 1),
             colIdx = Vector.fromList [0],
             values = RealVector.fromList [77.0]
           }),
        cholSolveF64 = fn _ => NONE,
        luSolveF64 = fn _ => NONE,
        qrSolveF64 = fn _ => NONE,
        eigshF64 = fn _ => NONE,
        eigsF64 = fn _ => NONE
      }
      val declMock : SBK.backend = {
        name = "decline-sparse",
        minNnz = 1,
        minFlops = IntInf.fromInt 1,
        spmvF64 = fn _ => NONE,
        spmmF64 = fn _ => NONE,
        spgemmF64 = fn _ => NONE,
        cholSolveF64 = fn _ => NONE,
        luSolveF64 = fn _ => NONE,
        qrSolveF64 = fn _ => NONE,
        eigshF64 = fn _ => NONE,
        eigsF64 = fn _ => NONE
      }
      val smallA = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 3.0)]}
      val bigA = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, 1.0), (0, 1, 2.0), (1, 1, 3.0), (2, 2, 4.0)]
      }
      val xSmall = T.fromList D.f64 ([2], [5.0, 6.0])
      val xBig = T.fromList D.f64 ([3], [1.0, 1.0, 1.0])
      val matBig = T.ones D.f64 [3, 3]
    in
      check ("initial currentBackend is pureBackend",
        #name (SBK.currentBackend ()) = #name pure);
      SBK.withBackend mock (fn () =>
        let
          val resSmallVec = SM.matVec (smallA, xSmall)
          val () = check ("below minNnz uses pure-SML",
            !spmvCalls = 0 andalso approx (1.0e~12, T.get (resSmallVec, [0]), 10.0))
          val resBigVec = SM.matVec (bigA, xBig)
          val resBigMat = SM.matMulDense (bigA, matBig)
          val resBigGemm = SM.matMul (bigA, bigA)
          val innerName = ref ""
        in
          check ("above minNnz invokes spmvF64",
            !spmvCalls = 1 andalso Real.== (T.get (resBigVec, [0]), 99.0));
          check ("above minNnz/minFlops invokes spmmF64",
            !spmmCalls = 1 andalso Real.== (T.get (resBigMat, [0, 0]), 88.0));
          check ("above minNnz/minFlops invokes spgemmF64",
            !spgemmCalls = 1 andalso Real.== (SM.sub (resBigGemm, 0, 0), 77.0));
          SBK.withBackend declMock (fn () =>
            (innerName := #name (SBK.currentBackend ());
             check ("NONE fallback returns pure-SML result",
               Real.== (T.get (SM.matVec (bigA, xBig), [0]), 3.0))));
          check ("nested withBackend restores outer mock",
            !innerName = "decline-sparse"
            andalso #name (SBK.currentBackend ()) = "mock-sparse")
        end);
      check ("withBackend restores pureBackend on return",
        #name (SBK.currentBackend ()) = #name pure);
      (SBK.withBackend mock (fn () => raise TestBoom)) handle TestBoom => ();
      check ("withBackend restores pureBackend on exception unwind",
        #name (SBK.currentBackend ()) = #name pure)
    end

  fun testAlgebraLawsProperty () =
    let
      val gen = Gen.triple (Gen.intRange (2, 5), Gen.intRange (2, 5), Gen.intRange (1, 40000))
      fun show (m, n, s) =
        "m=" ^ Int.toString m ^ " n=" ^ Int.toString n ^ " s=" ^ Int.toString s
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = 30,
        maxSize = 50,
        maxDiscards = 150,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 6
      }
      fun randSparse (r, c, seed) =
        let
          val rng = Random.fromSeed seed
          val (vals, rng2) = Tensor.randUniform {low = ~3.0, high = 3.0} [r, c] rng
          val (mask, _) = Tensor.randUniform {low = 0.0, high = 1.0} [r, c] rng2
        in
          SM.fromTensor {tol = 0.0} (T.tabulate D.f64 ([r, c], fn [i, j] =>
            if T.get (mask, [i, j]) < 0.5 then T.get (vals, [i, j]) else 0.0
          | _ => 0.0))
        end
      val prop = Prop.forAllGen (gen, show) (fn (m, n, s) =>
        let
          val ws = Word64.fromInt s
          val a = randSparse (m, n, ws)
          val b = randSparse (m, n, ws + 0w17)
          val c = randSparse (n, m, ws + 0w31)
          val x = #1 (Tensor.randUniform {low = ~2.0, high = 2.0} [n] (Random.fromSeed (ws + 0w53)))
          val lhs1 = SM.matMul (SM.add (a, b), c)
          val rhs1 = SM.add (SM.matMul (a, c), SM.matMul (b, c))
          val lhs2 = SM.transpose (SM.matMul (a, c))
          val rhs2 = SM.matMul (SM.transpose c, SM.transpose a)
          val opSum = LO.add (LO.fromSparse a, LO.fromSparse b)
        in
          Prop.holds (
            tensorCloseF64 1.0e~11 (SM.toTensor lhs1, SM.toTensor rhs1)
            andalso tensorCloseF64 1.0e~11 (SM.toTensor lhs2, SM.toTensor rhs2)
            andalso tensorCloseF64 1.0e~11 (LO.matvec (opSum, x), SM.matVec (SM.add (a, b), x)))
        end)
      val res = Check.check cfg "sparse-algebra-laws" prop
    in
      check ("QuickCheck sparse algebra laws", Check.passed res)
    end

  fun testAuditAlgebraRegressions () =
    let
      (* 1. SpGEMM active-column compression avoids O(ncols) OOM when ncols >> nnz(B) *)
      val smallA = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 1, 2.5), (1, 0, ~3.0)]}
      val wideB = SM.fromTriplets D.f64 {
        rows = 2, cols = 50000000,
        entries = [(0, 1234567, 4.0), (1, 49999999, 6.0)]
      }
      val wideProd = SM.matMul (smallA, wideB)

      (* 2. matMulDense pre-allocation dense-bytes guard *)
      val tallCsc = SM.fromCsc D.f64 {
        rows = 50000000, cols = 1,
        colPtr = Vector.fromList [0, 0],
        rowIdx = Vector.fromList [],
        values = Vector.fromList []
      }

      (* 3. scaleRows / scaleCols C128 fast path *)
      val cm = SM.fromTriplets D.c128 {
        rows = 2, cols = 2,
        entries = [(0, 1, {re = 1.0, im = 2.0}), (1, 0, {re = 3.0, im = ~1.0})]
      }
      val wC = T.fromList D.c128 ([2], [{re = 0.0, im = 1.0}, {re = 2.0, im = 0.0}])
      val cmRowScaled = SM.scaleRows (cm, wC)
      val cmColScaled = SM.scaleCols (cm, wC)

      (* 4. 0x0, 0x3, 3x0 empty-dimension algebra edge cases *)
      val e30 = SM.empty D.f64 (3, 0)
      val e04 = SM.empty D.f64 (0, 4)
      val e34 = SM.matMul (e30, e04)
      val v0 = T.zeros D.f64 [0]
      val m02 = T.zeros D.f64 [0, 2]
    in
      check ("SpGEMM on 2x2 * 2x50M succeeds via active-column compression",
        SM.shape wideProd = (2, 50000000)
        andalso SM.nnz wideProd = 2
        andalso Real.== (SM.sub (wideProd, 0, 49999999), 15.0)
        andalso Real.== (SM.sub (wideProd, 1, 1234567), ~12.0));
      expectSparseErr ("matMulDense rejects huge dense output pre-allocation", E.LimitExceeded,
        fn () => SM.matMulDense (tallCsc, T.ones D.f64 [1, 10]));
      check ("C128 scaleRows & scaleCols fast paths",
        c128Approx (1.0e~12, SM.sub (cmRowScaled, 0, 1), {re = ~2.0, im = 1.0})
        andalso c128Approx (1.0e~12, SM.sub (cmRowScaled, 1, 0), {re = 6.0, im = ~2.0})
        andalso c128Approx (1.0e~12, SM.sub (cmColScaled, 0, 1), {re = 2.0, im = 4.0})
        andalso c128Approx (1.0e~12, SM.sub (cmColScaled, 1, 0), {re = 1.0, im = 3.0}));
      check ("0xN and Nx0 algebra edge cases",
        SM.shape e34 = (3, 4) andalso SM.nnz e34 = 0
        andalso T.shape (SM.matVec (e30, v0)) = [3]
        andalso T.shape (SM.matMulDense (e30, m02)) = [3, 2]
        andalso Real.== (SM.normFro e30, 0.0)
        andalso Real.== (SM.norm1 e04, 0.0)
        andalso Real.== (SM.normInf e30, 0.0)
        andalso Real.== (SM.trace e30, 0.0))
    end

  val tests =
    Test.describe "sparse/mat_algebra"
      [Test.it "spgemm-and-limits" testSpGemmAndLimits,
       Test.it "spadd-axpby-scale-hadamard" testSpAddAxpbyScaleHadamard,
       Test.it "spmv-and-blocked-spmm-vs-blas" testSpmvAndBlockedSpmmVsBlas,
       Test.it "block-ops-kron-slice-permute" testBlockOpsKronSlicePermute,
       Test.it "norms-and-trace" testNormsAndTrace,
       Test.it "linear-op-algebra-and-onenormest" testLinearOpAlgebraAndOnenormest,
       Test.it "sparse-backend-hooks" testSparseBackendHooks,
       Test.it "audit-algebra-regressions" testAuditAlgebraRegressions,
       Test.it "algebra-laws-property" testAlgebraLawsProperty]
end

structure SparseMatAlgebraTestsMain =
  Main (struct val name = "sparse/mat_algebra" val tests = SparseMatAlgebraTests.tests end)
val () = SparseMatAlgebraTestsMain.main ()
