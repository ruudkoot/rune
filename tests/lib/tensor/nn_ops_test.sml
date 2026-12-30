(* libraries: test/unit random rational tensor *)
(* Black-box M1 acceptance & adjoint tests for F16/BF16 Blas (gemm, gemmInto,
   matmul, bmm, dot including K >= 512 F64-accumulation accuracy and 0-size
   edge cases) and 1-D / 3-D im2col/col2im (exact outputs, F64/F32/F16/BF16 +
   Rational adjoint identity, 0-batch, and TensorError validation). *)
structure TensorNnOpsTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure T = Tensor
  structure M = Tensor.Mut
  structure B = Blas
  structure Q = Rational

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ulpDist16 (w1 : Word16.word, w2 : Word16.word) : int =
    let
      val mag1 = Word16.toInt (Word16.andb (w1, 0wx7FFF))
      val mag2 = Word16.toInt (Word16.andb (w2, 0wx7FFF))
      val s1 = Word16.andb (w1, 0wx8000)
      val s2 = Word16.andb (w2, 0wx8000)
    in
      if mag1 = 0 andalso mag2 = 0 then 0
      else if s1 = s2 then Int.abs (mag1 - mag2)
      else mag1 + mag2
    end

  fun isErr (expected : E.error_code) (E.TensorError {code, ...}) = code = expected
    | isErr _ _ = false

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

  fun checkHalfUlp (label, fromReal : real -> 'a, toBits : 'a -> Word16.word, isFinite : 'a -> bool,
                    actual : 'a T.t, ref64 : T.f64, maxUlp : int) =
    let
      val act = T.toList actual
      val exp64 = T.toList ref64
      val ok =
        T.shape actual = T.shape ref64
        andalso List.length act = List.length exp64
        andalso ListPair.all (fn (a, r) =>
          isFinite a andalso ulpDist16 (toBits a, toBits (fromReal r)) <= maxUlp) (act, exp64)
    in
      check (label, ok)
    end

  fun testHalfBlasSuite (tag : string, dt : 'a D.dtype,
                         fromReal : real -> 'a, toReal : 'a -> real,
                         toBits : 'a -> Word16.word, isFinite : 'a -> bool,
                         tinyA : real, tinyB : real, exactLargeSum : real) =
    let
      fun mkTensor (shp, f) = T.tabulate dt (shp, f)
      fun toF64 t = T.tabulate D.f64 (T.shape t, fn idx => toReal (T.get (t, idx)))

      (* 1. All 4 transpose combinations with alpha <> 1, beta <> 0 *)
      val modes = [(B.NoTrans, B.NoTrans), (B.Trans, B.NoTrans),
                   (B.NoTrans, B.Trans), (B.Trans, B.Trans)]
      val alpha = fromReal 1.5
      val beta = fromReal ~0.5
      val () = List.app (fn (ta, tb) =>
        let
          val shpA = case ta of B.NoTrans => [3, 4] | _ => [4, 3]
          val shpB = case tb of B.NoTrans => [4, 5] | _ => [5, 4]
          val a = mkTensor (shpA, fn [i, j] => fromReal (Real.fromInt (i * 5 - j + 1) * 0.25) | _ => fromReal 0.0)
          val b = mkTensor (shpB, fn [i, j] => fromReal (Real.fromInt (j * 3 - i + 2) * 0.25) | _ => fromReal 0.0)
          val c0 = mkTensor ([3, 5], fn [i, j] => fromReal (Real.fromInt (i + j + 1) * 0.5) | _ => fromReal 0.0)
          val res = B.gemm {transA = ta, transB = tb, alpha = alpha, a = a, b = b, beta = beta, c = SOME c0}
          val mC = M.thaw c0
          val () = B.gemmInto {transA = ta, transB = tb, alpha = alpha, a = a, b = b, beta = beta, c = mC}
          val ref64 = naiveGemmF64 (ta, tb, toReal alpha, toF64 a, toF64 b, toReal beta, SOME (toF64 c0))
        in
          checkHalfUlp (tag ^ " gemm transpose/alpha/beta", fromReal, toBits, isFinite, res, ref64, 0);
          checkHalfUlp (tag ^ " gemmInto transpose/alpha/beta", fromReal, toBits, isFinite, M.freeze mC, ref64, 0)
        end) modes

      (* 2. Non-unit strided views (sliced + transposed) *)
      val aFull = mkTensor ([6, 8], fn [i, j] => fromReal (Real.fromInt (i + j - 4) * 0.25) | _ => fromReal 0.0)
      val bFull = mkTensor ([8, 6], fn [i, j] => fromReal (Real.fromInt (i * 2 - j) * 0.25) | _ => fromReal 0.0)
      val aView = T.slice (aFull, [T.Range {start = SOME 0, stop = SOME 6, step = SOME 2},
                                   T.Range {start = SOME 1, stop = SOME 8, step = SOME 2}])
      val bView = T.slice (bFull, [T.Range {start = SOME 1, stop = SOME 8, step = SOME 2},
                                   T.Range {start = SOME 0, stop = SOME 6, step = SOME 2}])
      val resView = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 1.0,
                            a = aView, b = bView, beta = fromReal 0.0, c = NONE}
      val refView = naiveGemmF64 (B.NoTrans, B.NoTrans, 1.0, toF64 aView, toF64 bView, 0.0, NONE)

      (* 3a. Large K = 513 exact F64-accumulation cancellation/swallowing test:
             1.0 + 512 * (tinyA * tinyB), where 1.0 + tinyA*tinyB rounds back to 1.0 in 16-bit *)
      val kLarge = 513
      val bigA = mkTensor ([2, kLarge], fn [_, k] =>
        if k = 0 then fromReal 1.0 else fromReal tinyA | _ => fromReal 0.0)
      val bigB = mkTensor ([kLarge, 2], fn [k, _] =>
        if k = 0 then fromReal 1.0 else fromReal tinyB | _ => fromReal 0.0)
      val bigOut = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 1.0,
                           a = bigA, b = bigB, beta = fromReal 0.0, c = NONE}
      val bigRef = T.tabulate D.f64 ([2, 2], fn _ => exactLargeSum)

      (* 3b. Large K = 512 general mixed-sign GEMM against F64 reference within 1 ULP *)
      val g0 = Random.fromSeed 0wxA1B2C3D416512001
      val (rA64, g1) = T.randUniform {low = ~1.5, high = 1.5} [5, 512] g0
      val (rB64, _) = T.randUniform {low = ~1.5, high = 1.5} [512, 4] g1
      val rA = mkTensor ([5, 512], fn idx => fromReal (T.get (rA64, idx)))
      val rB = mkTensor ([512, 4], fn idx => fromReal (T.get (rB64, idx)))
      val rOut = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 0.75,
                         a = rA, b = rB, beta = fromReal 0.0, c = NONE}
      val rRef = naiveGemmF64 (B.NoTrans, B.NoTrans, 0.75, toF64 rA, toF64 rB, 0.0, NONE)

      (* 4. matmul: 1D-1D, 1D-2D, 2D-1D, and 4-D broadcast *)
      val v1 = mkTensor ([3], fn [i] => fromReal (Real.fromInt (i + 1)) | _ => fromReal 0.0)
      val v2 = mkTensor ([3], fn [i] => fromReal (Real.fromInt (i + 4)) | _ => fromReal 0.0)
      val m23 = mkTensor ([2, 3], fn [i, j] => fromReal (Real.fromInt (i * 3 + j + 1)) | _ => fromReal 0.0)
      val m32 = mkTensor ([3, 2], fn [i, j] => fromReal (Real.fromInt (i * 2 + j + 1)) | _ => fromReal 0.0)
      val mm11 = B.matmul (v1, v2)
      val mm12 = B.matmul (v1, m32)
      val mm21 = B.matmul (m23, v1)
      val ndA = mkTensor ([2, 1, 3, 4], fn [b, _, i, k] =>
        fromReal (Real.fromInt (b + i - k) * 0.5) | _ => fromReal 0.0)
      val ndB = mkTensor ([1, 3, 4, 2], fn [_, c, k, j] =>
        fromReal (Real.fromInt (c + k + j) * 0.25) | _ => fromReal 0.0)
      val mmND = B.matmul (ndA, ndB)
      val ndA01 = T.slice (ndA, [T.Idx 1, T.Idx 0])
      val ndB12 = T.slice (ndB, [T.Idx 0, T.Idx 2])
      val mmND12 = B.matmul (ndA01, ndB12)
      val mmNDSlice = T.slice (mmND, [T.Idx 1, T.Idx 2])

      (* 5. bmm: [3, 4, 5] x [3, 5, 2] *)
      val bmA = mkTensor ([3, 4, 5], fn [b, i, k] =>
        fromReal (Real.fromInt (b * 3 + i - k) * 0.25) | _ => fromReal 0.0)
      val bmB = mkTensor ([3, 5, 2], fn [b, k, j] =>
        fromReal (Real.fromInt (b + k * 2 - j) * 0.5) | _ => fromReal 0.0)
      val bmOut = B.bmm (bmA, bmB)
      val bmB1 = B.matmul (T.slice (bmA, [T.Idx 1]), T.slice (bmB, [T.Idx 1]))

      (* 6. dot: contiguous, non-unit stride, and K=0 *)
      val dvA = mkTensor ([6], fn [i] => fromReal (Real.fromInt (i + 1) * 0.5) | _ => fromReal 0.0)
      val dvB = mkTensor ([6], fn [i] => fromReal (Real.fromInt (6 - i) * 0.5) | _ => fromReal 0.0)
      val dvAS = T.slice (dvA, [T.Range {start = SOME 0, stop = SOME 6, step = SOME 2}])
      val dvBS = T.slice (dvB, [T.Range {start = SOME 1, stop = SOME 6, step = SOME 2}])
      val dotContig = B.dot (dvA, dvB)
      val dotStride = B.dot (dvAS, dvBS)
      val dotEmpty = B.dot (T.zeros dt [0], T.zeros dt [0])
      val dotBigA = mkTensor ([kLarge], fn [k] => if k = 0 then fromReal 1.0 else fromReal tinyA | _ => fromReal 0.0)
      val dotBigB = mkTensor ([kLarge], fn [k] => if k = 0 then fromReal 1.0 else fromReal tinyB | _ => fromReal 0.0)
      val dotBig = B.dot (dotBigA, dotBigB)

      (* 7. 0-size and K=0 edge cases *)
      val k0C = mkTensor ([2, 3], fn [i, j] => fromReal (Real.fromInt (i + j + 2)) | _ => fromReal 0.0)
      val k0Gemm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 2.0,
                           a = T.zeros dt [2, 0], b = T.zeros dt [0, 3],
                           beta = fromReal 0.5, c = SOME k0C}
      val k0Ref = T.tabulate D.f64 ([2, 3], fn idx => 0.5 * toReal (T.get (k0C, idx)))
      val m0Gemm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 1.0,
                           a = T.zeros dt [0, 3], b = T.zeros dt [3, 2],
                           beta = fromReal 0.0, c = NONE}
      val n0Gemm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = fromReal 1.0,
                           a = T.zeros dt [2, 3], b = T.zeros dt [3, 0],
                           beta = fromReal 0.0, c = NONE}
      val bmmB0 = B.bmm (T.zeros dt [0, 2, 3], T.zeros dt [0, 3, 4])
      val bmmK0 = B.bmm (T.zeros dt [2, 3, 0], T.zeros dt [2, 0, 4])
      val mmK0 = B.matmul (T.zeros dt [2, 0], T.zeros dt [0, 3])
    in
      checkHalfUlp (tag ^ " non-unit strided gemm", fromReal, toBits, isFinite, resView, refView, 0);
      checkHalfUlp (tag ^ " K=513 exact F64-accum gemm", fromReal, toBits, isFinite, bigOut, bigRef, 0);
      checkHalfUlp (tag ^ " K=512 random gemm within 1 ULP", fromReal, toBits, isFinite, rOut, rRef, 1);
      check (tag ^ " matmul 1D/2D/ND",
        T.shape mm11 = [] andalso approx (1.0e~6, toReal (T.item mm11), 32.0)
        andalso T.shape mm12 = [2]
        andalso ListPair.all Real.== (List.map toReal (T.toList mm12), [22.0, 28.0])
        andalso T.shape mm21 = [2]
        andalso ListPair.all Real.== (List.map toReal (T.toList mm21), [14.0, 32.0])
        andalso T.shape mmND = [2, 3, 3, 2]
        andalso List.map toBits (T.toList mmNDSlice) = List.map toBits (T.toList mmND12));
      check (tag ^ " bmm batch match",
        T.shape bmOut = [3, 4, 2]
        andalso List.map toBits (T.toList (T.slice (bmOut, [T.Idx 1]))) = List.map toBits (T.toList bmB1));
      check (tag ^ " dot contig/strided/empty/K=513",
        approx (1.0e~6, toReal dotContig, 14.0)
        andalso approx (1.0e~6, toReal dotStride, 4.75)
        andalso toBits dotEmpty = toBits (fromReal 0.0)
        andalso ulpDist16 (toBits dotBig, toBits (fromReal exactLargeSum)) = 0);
      checkHalfUlp (tag ^ " K=0 gemm preserves beta*C", fromReal, toBits, isFinite, k0Gemm, k0Ref, 0);
      check (tag ^ " 0-size gemm/bmm/matmul shapes & zeros",
        T.shape m0Gemm = [0, 2] andalso T.shape n0Gemm = [2, 0]
        andalso T.shape bmmB0 = [0, 2, 4]
        andalso T.shape bmmK0 = [2, 3, 4]
        andalso List.all (fn x => toBits x = toBits (fromReal 0.0)) (T.toList bmmK0)
        andalso T.shape mmK0 = [2, 3]
        andalso List.all (fn x => toBits x = toBits (fromReal 0.0)) (T.toList mmK0))
    end

  fun testBlasHalfDtypes () =
    (testHalfBlasSuite ("F16", D.f16, F16.fromReal, F16.toReal, F16.toBits, F16.isFinite,
                        0.015625, 0.0078125, 1.0625);
     testHalfBlasSuite ("BF16", D.bf16, BF16.fromReal, BF16.toReal, BF16.toBits, BF16.isFinite,
                        0.03125, 0.015625, 1.25))

  fun dotF64From (toReal : 'a -> real) (a : 'a T.t, b : 'a T.t) : real =
    ListPair.foldl (fn (x, y, acc) => acc + toReal x * toReal y) 0.0 (T.toList a, T.toList b)

  fun testIm2Col1dAdjointDtype (tag : string, dt : 'a D.dtype,
                                 fromReal : real -> 'a, toReal : 'a -> real, eps : real) =
    let
      val cfgs = [
        (* (batched?, n, c, l, kernel, stride, padding, dilation) *)
        (false, 1, 2, 7, 3, 1, 0, 1),
        (true,  2, 3, 9, 3, 2, 1, 2),
        (true,  2, 2, 6, 4, 2, 2, 1)
      ]
    in
      List.app (fn (batched, n, c, l, k, s, p, d) =>
        let
          val xShp = if batched then [n, c, l] else [c, l]
          val x = T.tabulate dt (xShp, fn idx =>
            let
              val code = List.foldl (fn (v, acc) => acc * 5 + v) 1 idx
            in
              fromReal (Real.fromInt ((code mod 7) - 3) * 0.25)
            end)
          val col = T.im2col1d {kernel = k, stride = s, padding = p, dilation = d} x
          val lOut = (l + 2 * p - (d * (k - 1) + 1)) div s + 1
          val expColShp = if batched then [n, c * k, lOut] else [c * k, lOut]
          val g = T.tabulate dt (T.shape col, fn idx =>
            let
              val code = List.foldl (fn (v, acc) => acc * 3 + v) 2 idx
            in
              fromReal (Real.fromInt ((code mod 5) - 2) * 0.5)
            end)
          val recX = T.col2im1d {outputLen = l, kernel = k, stride = s, padding = p, dilation = d} g
          val lhs = dotF64From toReal (col, g)
          val rhs = dotF64From toReal (x, recX)
        in
          check (tag ^ " im2col1d/col2im1d shape & adjoint",
            T.shape col = expColShp
            andalso T.shape recX = xShp
            andalso approx (eps, lhs, rhs))
        end) cfgs
    end

  fun testIm2Col1dAndCol2Im1d () =
    let
      (* Exact output check on [C=2, L=5], k=3, s=2, p=1, d=1 -> L_out=3 *)
      val xExact = T.fromList D.f64 ([2, 5], [
        1.0, 2.0, 3.0, 4.0, 5.0,
        6.0, 7.0, 8.0, 9.0, 10.0
      ])
      val colExact = T.im2col1d {kernel = 3, stride = 2, padding = 1, dilation = 1} xExact
      val expExact = [
        0.0, 2.0, 4.0,
        1.0, 3.0, 5.0,
        2.0, 4.0, 0.0,
        0.0, 7.0, 9.0,
        6.0, 8.0, 10.0,
        7.0, 9.0, 0.0
      ]
      (* Non-contiguous strided slice input *)
      val xBig = T.tabulate D.f64 ([2, 4, 12], fn [n, c, l] =>
        Real.fromInt (n * 19 + c * 7 + l - 5) * 0.125 | _ => 0.0)
      val xSlice = T.slice (xBig, [T.All, T.Range {start = SOME 0, stop = SOME 4, step = SOME 2},
                                  T.Range {start = SOME 1, stop = SOME 11, step = SOME 2}])
      val colSlice = T.im2col1d {kernel = 2, stride = 1, padding = 1, dilation = 2} xSlice
      val gSlice = T.tabulate D.f64 (T.shape colSlice, fn [n, ck, l] =>
        Real.fromInt (n * 11 + ck * 3 - l) * 0.25 | _ => 0.0)
      val recSlice = T.col2im1d {outputLen = 5, kernel = 2, stride = 1, padding = 1, dilation = 2} gSlice
      (* Exact Rational adjoint *)
      val xQ = T.tabulate D.rational ([2, 2, 7], fn [n, c, l] =>
        Q.make (IntInf.fromInt (1 + n * 13 + c * 5 + l), IntInf.fromInt 7) | _ => Q.zero)
      val colQ = T.im2col1d {kernel = 3, stride = 2, padding = 1, dilation = 2} xQ
      val gQ = T.tabulate D.rational (T.shape colQ, fn [n, ck, l] =>
        Q.make (IntInf.fromInt (2 + n * 7 + ck * 3 - l), IntInf.fromInt 5) | _ => Q.zero)
      val recQ = T.col2im1d {outputLen = 7, kernel = 3, stride = 2, padding = 1, dilation = 2} gQ
      val lhsQ = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (colQ, gQ)))
      val rhsQ = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (xQ, recQ)))
      (* 0-batch [0, C, L] *)
      val xZero = T.zeros D.f32 [0, 3, 6]
      val colZero = T.im2col1d {kernel = 3, stride = 1, padding = 1, dilation = 1} xZero
      val recZero = T.col2im1d {outputLen = 6, kernel = 3, stride = 1, padding = 1, dilation = 1} colZero
    in
      check ("im2col1d exact values [2,5]",
        T.shape colExact = [6, 3]
        andalso ListPair.all (fn (a, b) => Real.== (a, b)) (T.toList colExact, expExact));
      check ("im2col1d/col2im1d non-contiguous slice F64 adjoint",
        T.shape recSlice = [2, 2, 5]
        andalso approx (1.0e~12, dotF64From (fn x => x) (colSlice, gSlice),
                        dotF64From (fn x => x) (xSlice, recSlice)));
      check ("im2col1d/col2im1d exact Rational adjoint",
        T.shape recQ = [2, 2, 7] andalso lhsQ = rhsQ);
      check ("im2col1d/col2im1d 0-batch [0,3,6]",
        T.shape colZero = [0, 9, 6] andalso T.shape recZero = [0, 3, 6]);
      testIm2Col1dAdjointDtype ("F64", D.f64, fn x => x, fn x => x, 1.0e~12);
      testIm2Col1dAdjointDtype ("F32", D.f32, r32, r32To64, 1.0e~5);
      testIm2Col1dAdjointDtype ("F16", D.f16, F16.fromReal, F16.toReal, 1.0e~12);
      testIm2Col1dAdjointDtype ("BF16", D.bf16, BF16.fromReal, BF16.toReal, 1.0e~12);
      (* Error codes *)
      Expect.raises ("im2col1d stride <= 0", isErr E.InvalidStride,
        fn () => T.im2col1d {kernel = 3, stride = 0, padding = 0, dilation = 1} xExact);
      Expect.raises ("im2col1d dilation <= 0", isErr E.InvalidStride,
        fn () => T.im2col1d {kernel = 3, stride = 1, padding = 0, dilation = 0} xExact);
      Expect.raises ("col2im1d stride <= 0", isErr E.InvalidStride,
        fn () => T.col2im1d {outputLen = 5, kernel = 3, stride = ~1, padding = 0, dilation = 1} colExact);
      Expect.raises ("im2col1d kernel <= 0", isErr E.InvalidShape,
        fn () => T.im2col1d {kernel = 0, stride = 1, padding = 0, dilation = 1} xExact);
      Expect.raises ("im2col1d padding < 0", isErr E.InvalidShape,
        fn () => T.im2col1d {kernel = 3, stride = 1, padding = ~1, dilation = 1} xExact);
      Expect.raises ("im2col1d kernel > padded L", isErr E.InvalidShape,
        fn () => T.im2col1d {kernel = 8, stride = 1, padding = 0, dilation = 1} xExact);
      Expect.raises ("col2im1d outputLen < 0", isErr E.InvalidShape,
        fn () => T.col2im1d {outputLen = ~1, kernel = 3, stride = 1, padding = 1, dilation = 1} colExact);
      Expect.raises ("im2col1d wrong rank 1D", isErr E.ShapeMismatch,
        fn () => T.im2col1d {kernel = 3, stride = 1, padding = 1, dilation = 1} (T.zeros D.f64 [5]));
      Expect.raises ("im2col1d wrong rank 4D", isErr E.ShapeMismatch,
        fn () => T.im2col1d {kernel = 3, stride = 1, padding = 1, dilation = 1} (T.zeros D.f64 [1, 2, 3, 5]));
      Expect.raises ("col2im1d C*k not divisible by k", isErr E.ShapeMismatch,
        fn () => T.col2im1d {outputLen = 5, kernel = 4, stride = 2, padding = 1, dilation = 1} colExact);
      Expect.raises ("col2im1d L mismatch", isErr E.ShapeMismatch,
        fn () => T.col2im1d {outputLen = 9, kernel = 3, stride = 2, padding = 1, dilation = 1} colExact);
      let
        val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
      in
        Expect.raises ("im2col1d huge dilation avoids Int overflow", isErr E.InvalidShape,
          fn () => T.im2col1d {kernel = 3, stride = 1, padding = 0, dilation = maxI} xExact);
        Expect.raises ("im2col1d huge padding raises LimitExceeded", isErr E.LimitExceeded,
          fn () => T.im2col1d {kernel = 3, stride = 1, padding = maxI, dilation = 1} xExact)
      end
    end

  fun testIm2Col3dAdjointDtype (tag : string, dt : 'a D.dtype,
                                 fromReal : real -> 'a, toReal : 'a -> real, eps : real) =
    let
      val cfgs = [
        (* (batched?, n, c, (d, h, w), (kd, kh, kw), (sd, sh, sw), (pd, ph, pw), (dd, dh, dw)) *)
        (false, 1, 2, (3, 4, 4), (2, 2, 2), (1, 2, 1), (0, 1, 0), (1, 1, 2)),
        (true,  2, 2, (4, 4, 5), (2, 3, 2), (2, 1, 2), (1, 1, 0), (1, 1, 2))
      ]
    in
      List.app (fn (batched, n, c, (d, h, w), (kd, kh, kw), (sd, sh, sw), (pd, ph, pw), (dd, dh, dw)) =>
        let
          val xShp = if batched then [n, c, d, h, w] else [c, d, h, w]
          val x = T.tabulate dt (xShp, fn idx =>
            let
              val code = List.foldl (fn (v, acc) => acc * 3 + v) 1 idx
            in
              fromReal (Real.fromInt ((code mod 5) - 2) * 0.25)
            end)
          val col = T.im2col3d {kernel = (kd, kh, kw), stride = (sd, sh, sw),
                                padding = (pd, ph, pw), dilation = (dd, dh, dw)} x
          val dOut = (d + 2 * pd - (dd * (kd - 1) + 1)) div sd + 1
          val hOut = (h + 2 * ph - (dh * (kh - 1) + 1)) div sh + 1
          val wOut = (w + 2 * pw - (dw * (kw - 1) + 1)) div sw + 1
          val lOut = dOut * hOut * wOut
          val cCol = c * kd * kh * kw
          val expColShp = if batched then [n, cCol, lOut] else [cCol, lOut]
          val g = T.tabulate dt (T.shape col, fn idx =>
            let
              val code = List.foldl (fn (v, acc) => acc * 5 + v) 2 idx
            in
              fromReal (Real.fromInt ((code mod 5) - 2) * 0.5)
            end)
          val recX = T.col2im3d {outputSize = (d, h, w), kernel = (kd, kh, kw), stride = (sd, sh, sw),
                                 padding = (pd, ph, pw), dilation = (dd, dh, dw)} g
          val lhs = dotF64From toReal (col, g)
          val rhs = dotF64From toReal (x, recX)
        in
          check (tag ^ " im2col3d/col2im3d shape & adjoint",
            T.shape col = expColShp
            andalso T.shape recX = xShp
            andalso approx (eps, lhs, rhs))
        end) cfgs
    end

  fun testIm2Col3dAndCol2Im3d () =
    let
      (* Exact 4-D [C=1, D=2, H=2, W=3], k=(2,2,2), s=(1,1,1), p=(0,0,0), d=(1,1,1) -> L_out = 1*1*2 = 2 *)
      val xExact = T.tabulate D.f64 ([1, 2, 2, 3], fn [_, d, h, w] =>
        Real.fromInt (d * 6 + h * 3 + w + 1) | _ => 0.0)
      val colExact = T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1),
                                 padding = (0, 0, 0), dilation = (1, 1, 1)} xExact
      val expExact = [
        1.0, 2.0,
        2.0, 3.0,
        4.0, 5.0,
        5.0, 6.0,
        7.0, 8.0,
        8.0, 9.0,
        10.0, 11.0,
        11.0, 12.0
      ]
      (* Exact Rational adjoint on 5-D *)
      val xQ = T.tabulate D.rational ([2, 2, 3, 4, 4], fn [n, c, d, h, w] =>
        Q.make (IntInf.fromInt (1 + n * 17 + c * 11 + d * 7 + h * 3 + w), IntInf.fromInt 7) | _ => Q.zero)
      val cfgQ = {kernel = (2, 2, 2), stride = (1, 2, 1), padding = (0, 1, 1), dilation = (1, 1, 2)}
      val colQ = T.im2col3d cfgQ xQ
      val gQ = T.tabulate D.rational (T.shape colQ, fn [n, ck, l] =>
        Q.make (IntInf.fromInt (3 + n * 5 + ck * 2 - l), IntInf.fromInt 5) | _ => Q.zero)
      val recQ = T.col2im3d {outputSize = (3, 4, 4), kernel = #kernel cfgQ, stride = #stride cfgQ,
                             padding = #padding cfgQ, dilation = #dilation cfgQ} gQ
      val lhsQ = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (colQ, gQ)))
      val rhsQ = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (xQ, recQ)))
      (* 0-batch [0, C, D, H, W] *)
      val xZero = T.zeros D.f64 [0, 2, 3, 4, 4]
      val colZero = T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1),
                                padding = (0, 0, 0), dilation = (1, 1, 1)} xZero
      val recZero = T.col2im3d {outputSize = (3, 4, 4), kernel = (2, 2, 2), stride = (1, 1, 1),
                                padding = (0, 0, 0), dilation = (1, 1, 1)} colZero
    in
      check ("im2col3d exact values [1,2,2,3]",
        T.shape colExact = [8, 2]
        andalso ListPair.all (fn (a, b) => Real.== (a, b)) (T.toList colExact, expExact));
      check ("im2col3d/col2im3d exact Rational adjoint",
        T.shape recQ = [2, 2, 3, 4, 4] andalso lhsQ = rhsQ);
      check ("im2col3d/col2im3d 0-batch [0,2,3,4,4]",
        T.shape colZero = [0, 16, 18] andalso T.shape recZero = [0, 2, 3, 4, 4]);
      testIm2Col3dAdjointDtype ("F64", D.f64, fn x => x, fn x => x, 1.0e~12);
      testIm2Col3dAdjointDtype ("F32", D.f32, r32, r32To64, 1.0e~5);
      testIm2Col3dAdjointDtype ("F16", D.f16, F16.fromReal, F16.toReal, 1.0e~12);
      testIm2Col3dAdjointDtype ("BF16", D.bf16, BF16.fromReal, BF16.toReal, 1.0e~12);
      (* Error codes *)
      Expect.raises ("im2col3d stride <= 0", isErr E.InvalidStride,
        fn () => T.im2col3d {kernel = (2, 2, 2), stride = (1, 0, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} xExact);
      Expect.raises ("im2col3d dilation <= 0", isErr E.InvalidStride,
        fn () => T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 0)} xExact);
      Expect.raises ("col2im3d stride <= 0", isErr E.InvalidStride,
        fn () => T.col2im3d {outputSize = (2, 2, 3), kernel = (2, 2, 2), stride = (0, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} colExact);
      Expect.raises ("im2col3d kernel <= 0", isErr E.InvalidShape,
        fn () => T.im2col3d {kernel = (2, 0, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} xExact);
      Expect.raises ("im2col3d padding < 0", isErr E.InvalidShape,
        fn () => T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, ~1, 0), dilation = (1, 1, 1)} xExact);
      Expect.raises ("im2col3d kernel > padded D", isErr E.InvalidShape,
        fn () => T.im2col3d {kernel = (3, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} xExact);
      Expect.raises ("col2im3d negative outputSize", isErr E.InvalidShape,
        fn () => T.col2im3d {outputSize = (2, ~1, 3), kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} colExact);
      Expect.raises ("im2col3d wrong rank 3D", isErr E.ShapeMismatch,
        fn () => T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} (T.zeros D.f64 [2, 2, 3]));
      Expect.raises ("im2col3d wrong rank 6D", isErr E.ShapeMismatch,
        fn () => T.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} (T.zeros D.f64 [1, 1, 2, 2, 2, 3]));
      Expect.raises ("col2im3d C*kVol not divisible", isErr E.ShapeMismatch,
        fn () => T.col2im3d {outputSize = (2, 2, 3), kernel = (2, 2, 3), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} colExact);
      Expect.raises ("col2im3d L mismatch", isErr E.ShapeMismatch,
        fn () => T.col2im3d {outputSize = (3, 3, 3), kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)} colExact)
    end

  val tests =
    Test.describe "tensor/nn-ops"
      [Test.it "f16-bf16-blas" testBlasHalfDtypes,
       Test.it "im2col1d-col2im1d" testIm2Col1dAndCol2Im1d,
       Test.it "im2col3d-col2im3d" testIm2Col3dAndCol2Im3d]
end

structure TensorNnOpsTestsMain =
  Main (struct val name = "tensor/nn-ops" val tests = TensorNnOpsTests.tests end)
val () = TensorNnOpsTestsMain.main ()
