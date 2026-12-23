(* libraries: test/unit test/property random math/float tensor autograd *)
(* Black-box acceptance and GradCheck tests for native C128 and C64
   conjugate-Wirtinger automatic differentiation in Autograd and GradCheck. *)
structure AutogradComplexTests =
struct
  structure E = AutogradError
  structure A = Autograd
  structure GC = GradCheck
  structure AR = AutogradRepl
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun c128 (re : real, im : real) : D.complex128 = {re = re, im = im}
  fun c64 (re : real, im : real) : D.complex64 = {re = r32 re, im = r32 im}

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun c128Approx (eps : real, a : D.complex128, b : D.complex128) : bool =
    approx (eps, #re a, #re b) andalso approx (eps, #im a, #im b)

  fun vecC128Approx (eps : real, t1 : T.c128, t2 : T.c128) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => c128Approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun vecC64Approx (eps : real, t1 : T.c64, t2 : T.c64) : bool =
    vecC128Approx (eps, T.cast D.c128 t1, T.cast D.c128 t2)

  fun vecF64Approx (eps : real, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun isErr (expected : E.error_code) (E.AutogradError {code, ...}) = code = expected
    | isErr _ _ = false

  val opts128 : GC.opts = {eps = 1.0e~6, rtol = 1.0e~4, atol = 1.0e~6, nondetTol = 1.0e~12}
  val opts64 : GC.opts = {eps = 1.0e~3, rtol = 5.0e~3, atol = 5.0e~3, nondetTol = 1.0e~6}
  val optsSec128 : GC.opts = {eps = 1.0e~4, rtol = 1.0e~3, atol = 1.0e~4, nondetTol = 1.0e~12}
  val optsSec64 : GC.opts = {eps = 5.0e~3, rtol = 2.0e~2, atol = 2.0e~2, nondetTol = 1.0e~5}

  fun checkC128 (name : string, maxAbs : real, f : A.c128 list -> A.f64, xs : T.c128 list) : unit =
    let val res = GC.checkRealLoss opts128 f xs
    in check (name ^ " (C128 GradCheck)", #ok res andalso #maxAbsErr res <= maxAbs) end

  fun checkC64 (name : string, maxAbs : real, f : A.c64 list -> A.f32, xs : T.c64 list) : unit =
    let val res = GC.checkRealLoss opts64 f xs
    in check (name ^ " (C64 GradCheck)", #ok res andalso #maxAbsErr res <= maxAbs) end

  fun testErrorPrecedenceAndRealOrderedRejections () =
    let
      val zVec = T.fromList D.c128 ([2], [c128 (1.0, 2.0), c128 (~0.5, 1.5)])
      val zScalar = T.scalar D.c128 (c128 (1.0, ~2.0))
      val z64Scalar = T.scalar D.c64 (c64 (1.0, ~2.0))
      val z64Vec = T.fromList D.c64 ([2], [c64 (1.0, 2.0), c64 (~0.5, 1.5)])
      val iScalar = T.scalar D.i64 (Int64.fromInt 3)
      val fVec = T.fromList D.f64 ([2], [1.0, 2.0])
      val _ = z64Vec
    in
      (* 1. Precedence: size <> 1 -> NotScalarLoss BEFORE not isFloat -> UnsupportedDtype *)
      Expect.raises ("backward non-scalar complex raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => A.withTape (fn t => A.backward t (A.variable t zVec)));
      Expect.raises ("backward scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => A.withTape (fn t => A.backward t (A.variable t zScalar)));
      Expect.raises ("backwardVar non-scalar complex raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => A.withTape (fn t => A.backwardVar t (A.variable t zVec)));
      Expect.raises ("backwardVar scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => A.withTape (fn t => A.backwardVar t (A.variable t zScalar)));
      Expect.raises ("grad non-scalar complex raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => ignore (A.grad (fn v => A.mul (v, v)) zVec));
      Expect.raises ("grad scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => ignore (A.grad (fn v => A.mul (v, v)) zScalar));
      Expect.raises ("valueAndGrad non-scalar C64 raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => ignore (A.valueAndGrad (fn v => A.mul (v, v)) z64Vec));
      Expect.raises ("valueAndGrad scalar C64 raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => ignore (A.valueAndGrad (fn v => A.mul (v, v)) z64Scalar));
      Expect.raises ("valueAndGradList non-scalar complex raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => ignore (A.valueAndGradList (fn [v] => A.mul (v, v) | _ => raise Fail "arity") [zVec]));
      Expect.raises ("valueAndGradList scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => ignore (A.valueAndGradList (fn [v] => A.mul (v, v) | _ => raise Fail "arity") [zScalar]));
      Expect.raises ("hessian non-scalar complex raises NotScalarLoss first", isErr E.NotScalarLoss,
        fn () => ignore (A.hessian (fn v => A.mul (v, v)) zVec));
      Expect.raises ("hessian scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => ignore (A.hessian (fn v => A.mul (v, v)) zScalar));
      Expect.raises ("GradCheck.checkRealLoss non-scalar complex raises NotScalarLoss", isErr E.NotScalarLoss,
        fn () => ignore (GC.checkRealLoss opts128 (fn [v] => v | _ => raise Fail "arity") [zVec]));
      Expect.raises ("GradCheck.checkRealLoss scalar complex raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => ignore (GC.checkRealLoss opts128 (fn [v] => v | _ => raise Fail "arity") [zScalar]));
      Expect.raises ("backward non-scalar f64 raises NotScalarLoss", isErr E.NotScalarLoss,
        fn () => A.withTape (fn t => A.backward t (A.variable t fVec)));
      Expect.raises ("backward scalar i64 const raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => A.withTape (fn t => A.backward t (A.const iScalar)));

      (* 2. Strictly real-ordered ops must reject C128 / C64 with UnsupportedDtype *)
      Expect.raises ("relu rejects C128", isErr E.UnsupportedDtype, fn () => ignore (A.relu (A.const zVec)));
      Expect.raises ("sigmoid rejects C128", isErr E.UnsupportedDtype, fn () => ignore (A.sigmoid (A.const zVec)));
      Expect.raises ("softplus rejects C128", isErr E.UnsupportedDtype, fn () => ignore (A.softplus (A.const zVec)));
      Expect.raises ("gelu rejects C128", isErr E.UnsupportedDtype, fn () => ignore (A.gelu (A.const zVec)));
      Expect.raises ("silu rejects C128", isErr E.UnsupportedDtype, fn () => ignore (A.silu (A.const zVec)));
      Expect.raises ("clip rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.clip {min = SOME (c128 (0.0, 0.0)), max = NONE} (A.const zVec)));
      Expect.raises ("maximum rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.maximum (A.const zVec, A.const zVec)));
      Expect.raises ("minimum rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.minimum (A.const zVec, A.const zVec)));
      Expect.raises ("max rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.max {axes = NONE, keepdims = false} (A.const zVec)));
      Expect.raises ("min rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.min {axes = NONE, keepdims = false} (A.const zVec)));
      Expect.raises ("logsumexp rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.logsumexp {axes = NONE, keepdims = false} (A.const zVec)));
      Expect.raises ("softmax rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.softmax {axis = 0} (A.const zVec)));
      Expect.raises ("logSoftmax rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.logSoftmax {axis = 0} (A.const zVec)));
      Expect.raises ("erf rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.erf (A.const zVec)));
      Expect.raises ("variance rejects C128", isErr E.UnsupportedDtype,
        fn () => ignore (A.variance {axes = NONE, keepdims = false, ddof = 0} (A.const zVec)));
      Expect.raises ("std rejects C64", isErr E.UnsupportedDtype,
        fn () => ignore (A.std {axes = NONE, keepdims = false, ddof = 0} (A.const z64Vec)))
    end

  fun testWirtingerConventionsAndPrimitives () =
    let
      (* PyTorch conjugate-Wirtinger check:
         L(z) = Re(c * z) = cx*x - cy*y => g_z = conj(c) *)
      val z0 = T.fromList D.c128 ([2], [c128 (0.7, ~1.2), c128 (~0.4, 0.9)])
      val cConst = T.fromList D.c128 ([2], [c128 (2.0, 3.0), c128 (~1.5, 0.5)])
      val gLinear = A.grad (fn vz =>
        A.sum {axes = NONE, keepdims = false} (A.realPartC128 (A.mul (A.const cConst, vz)))) z0
      val expectedLinear = T.conj cConst

      (* L(z) = |z|^2 => g_z = 2*z *)
      val gAbsSq = A.grad (fn vz => A.sum {axes = NONE, keepdims = false} (A.absSqC128 vz)) z0
      val expectedAbsSq = T.mul (T.fullLike (z0, c128 (2.0, 0.0)), z0)

      (* Zero-point guard on absC128 and angleC128 *)
      val zZero = T.fromList D.c128 ([2], [c128 (0.0, 0.0), c128 (3.0, 4.0)])
      val gAbsZero = A.grad (fn vz => A.sum {axes = NONE, keepdims = false} (A.absC128 vz)) zZero
      val gAngZero = A.grad (fn vz => A.sum {axes = NONE, keepdims = false} (A.angleC128 vz)) zZero

      (* Exact C64 zero-point guard *)
      val z64Zero = T.fromList D.c64 ([2], [c64 (0.0, 0.0), c64 (3.0, 4.0)])
      val gAbs64Zero = A.grad (fn vz => A.sum {axes = NONE, keepdims = false} (A.absC64 vz)) z64Zero
      val gAng64Zero = A.grad (fn vz => A.sum {axes = NONE, keepdims = false} (A.angleC64 vz)) z64Zero

      val z128 = T.fromList D.c128 ([3], [c128 (0.8, ~0.5), c128 (~1.1, 0.6), c128 (0.4, 1.3)])
      val r128 = T.fromList D.f64 ([3], [0.5, ~0.3, 1.1])
      val i128 = T.fromList D.f64 ([1], [~0.7])
      val z64 = T.fromList D.c64 ([3], [c64 (0.8, ~0.5), c64 (~1.1, 0.6), c64 (0.4, 1.3)])
      val r64 = T.fromList D.f32 ([3], [r32 0.5, r32 ~0.3, r32 1.1])
      val i64 = T.fromList D.f32 ([1], [r32 ~0.7])
      val w3 = T.fromList D.f64 ([3], [0.6, ~0.9, 1.2])
      val w3_32 = T.fromList D.f32 ([3], [r32 0.6, r32 ~0.9, r32 1.2])
    in
      check ("conjugate-Wirtinger Re(c*z) grad == conj(c)",
        vecC128Approx (1.0e~12, gLinear, expectedLinear));
      check ("conjugate-Wirtinger absSqC128 grad == 2*z",
        vecC128Approx (1.0e~12, gAbsSq, expectedAbsSq));
      check ("absC128 zero guard",
        vecC128Approx (1.0e~12, gAbsZero, T.fromList D.c128 ([2], [c128 (0.0, 0.0), c128 (0.6, 0.8)])));
      check ("angleC128 zero guard & i*z/|z|^2",
        vecC128Approx (1.0e~12, gAngZero, T.fromList D.c128 ([2], [c128 (0.0, 0.0), c128 (~4.0 / 25.0, 3.0 / 25.0)])));
      check ("absC64 zero guard",
        vecC64Approx (1.0e~6, gAbs64Zero, T.fromList D.c64 ([2], [c64 (0.0, 0.0), c64 (0.6, 0.8)])));
      check ("angleC64 zero guard & i*z/|z|^2",
        vecC64Approx (1.0e~6, gAng64Zero, T.fromList D.c64 ([2], [c64 (0.0, 0.0), c64 (~4.0 / 25.0, 3.0 / 25.0)])));

      checkC128 ("conj/realPartC128/imagPartC128/absC128/absSqC128/angleC128", 1.0e~7,
        fn [vz] =>
          let
            val cz = A.conj vz
            val t = A.add (A.realPartC128 cz,
                      A.add (A.scale (0.7, A.imagPartC128 cz),
                        A.add (A.absC128 vz, A.add (A.absSqC128 vz, A.angleC128 vz))))
          in
            A.sum {axes = NONE, keepdims = false} (A.mul (t, A.const w3))
          end
         | _ => raise Fail "arity",
        [z128]);

      checkC64 ("conj/realPartC64/imagPartC64/absC64/absSqC64/angleC64", 5.0e~3,
        fn [vz] =>
          let
            val cz = A.conj vz
            val t = A.add (A.realPartC64 cz,
                      A.add (A.scale (r32 0.7, A.imagPartC64 cz),
                        A.add (A.absC64 vz, A.add (A.absSqC64 vz, A.angleC64 vz))))
          in
            A.sum {axes = NONE, keepdims = false} (A.mul (t, A.const w3_32))
          end
         | _ => raise Fail "arity",
        [z64]);

      let
        val mkRes128 = GC.checkRealLoss opts128 (fn [vr, vi] =>
          A.sum {axes = NONE, keepdims = false} (A.absSqC128 (A.makeComplex128 (vr, vi)))
          | _ => raise Fail "arity") [r128, i128]
        val mkRes64 = GC.checkRealLoss opts64 (fn [vr, vi] =>
          A.sum {axes = NONE, keepdims = false} (A.absSqC64 (A.makeComplex64 (vr, vi)))
          | _ => raise Fail "arity") [r64, i64]
      in
        check ("makeComplex128 broadcast GradCheck", #ok mkRes128 andalso #maxAbsErr mkRes128 < 1.0e~7);
        check ("makeComplex64 broadcast GradCheck", #ok mkRes64 andalso #maxAbsErr mkRes64 < 5.0e~3)
      end
    end

  fun testArithmeticPowTranscendentalsAndNorm () =
    let
      val a = T.fromList D.c128 ([2, 2], [c128 (1.2, 0.4), c128 (0.7, ~0.5), c128 (1.1, 0.8), c128 (~0.9, 0.6)])
      val b = T.fromList D.c128 ([2], [c128 (1.5, ~0.3), c128 (0.8, 0.6)])
      val w22 = T.fromList D.c128 ([2, 2], [c128 (0.4, ~0.7), c128 (~0.3, 0.9), c128 (1.1, 0.2), c128 (~0.6, ~0.4)])

      val zPowA = T.fromList D.c128 ([3], [c128 (1.3, 0.4), c128 (0.9, ~0.6), c128 (1.5, 0.3)])
      val zPowB = T.fromList D.c128 ([3], [c128 (1.2, 0.3), c128 (0.0, 0.0), c128 (~0.5, 0.7)])

      val zTr = T.fromList D.c128 ([3], [c128 (0.4, ~0.3), c128 (0.7, 0.2), c128 (~0.5, 0.4)])
      val zTr64 = T.cast D.c64 zTr

      val zNorm = T.fromList D.c128 ([3], [c128 (0.6, ~0.8), c128 (~1.2, 0.5), c128 (0.3, 0.9)])
      val zNorm64 = T.cast D.c64 zNorm
      val zNormZero = T.fromList D.c128 ([3], [c128 (0.0, 0.0), c128 (0.8, ~0.6), c128 (~0.4, 0.7)])
    in
      checkC128 ("add/sub/neg/mul/scale/divOp/abs", 1.0e~7,
        fn [va, vb] =>
          let
            val t1 = A.divOp (A.mul (va, vb), A.add (A.scale (c128 (0.5, ~0.2), va), A.const (T.full D.c128 ([2, 2], c128 (2.5, 0.3)))))
            val t2 = A.sub (A.abs va, A.neg vb)
            val tot = A.mul (A.add (t1, t2), A.const w22)
          in
            A.sum {axes = NONE, keepdims = false} (A.realPartC128 tot)
          end
         | _ => raise Fail "arity",
        [a, b]);

      checkC128 ("pow with complex base/exp and b=0", 1.0e~7,
        fn [va, vb] =>
          A.sum {axes = NONE, keepdims = false} (A.absSqC128 (A.pow (va, vb)))
         | _ => raise Fail "arity",
        [zPowA, zPowB]);

      checkC128 ("holomorphic transcendentals (exp/expm1/ln/log1p/sqrt/sin/cos/tan/sinh/cosh/tanh)", 1.0e~7,
        fn [vz] =>
          let
            val c2 = A.const (T.full D.c128 ([3], c128 (1.5, 0.4)))
            val s1 = A.add (A.exp (A.scale (c128 (0.4, 0.1), vz)), A.expm1 (A.scale (c128 (0.3, ~0.2), vz)))
            val s2 = A.add (A.ln (A.add (vz, c2)), A.log1p vz)
            val s3 = A.sqrt (A.add (vz, c2))
            val s4 = A.add (A.sin vz, A.add (A.cos vz, A.tan (A.scale (c128 (0.4, 0.0), vz))))
            val s5 = A.add (A.sinh vz, A.add (A.cosh vz, A.tanh vz))
            val all = A.add (A.add (s1, s2), A.add (s3, A.add (s4, s5)))
          in
            A.sum {axes = NONE, keepdims = false} (A.absSqC128 all)
          end
         | _ => raise Fail "arity",
        [zTr]);

      checkC64 ("C64 arithmetic + transcendentals", 1.0e~2,
        fn [vz] =>
          let
            val c2 = A.const (T.full D.c64 ([3], c64 (1.5, 0.4)))
            val y = A.add (A.exp vz, A.add (A.ln (A.add (vz, c2)), A.add (A.sin vz, A.tanh vz)))
          in
            A.sum {axes = NONE, keepdims = false} (A.absSqC64 y)
          end
         | _ => raise Fail "arity",
        [zTr64]);

      checkC128 ("sum/mean/norm (L1, L2, Fro, Inf, Lp=3)", 1.0e~7,
        fn [vz] =>
          let
            val s = A.sum {axes = NONE, keepdims = false} vz
            val m = A.mean {axes = NONE, keepdims = false} vz
            val n1 = A.norm {kind = T.NormL1, axes = NONE, keepdims = false} vz
            val n2 = A.norm {kind = T.NormL2, axes = NONE, keepdims = false} vz
            val nf = A.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} vz
            val ni = A.norm {kind = T.NormInf, axes = NONE, keepdims = false} vz
            val n3 = A.norm {kind = T.NormLp 3.0, axes = NONE, keepdims = false} vz
          in
            A.add (A.absSqC128 (A.add (s, m)),
                   A.realPartC128 (A.add (n1, A.add (n2, A.add (nf, A.add (ni, n3))))))
          end
         | _ => raise Fail "arity",
        [zNorm]);

      checkC128 ("norm Lp=0.5 with zero element", 1.0e~7,
        fn [vz] => A.realPartC128 (A.norm {kind = T.NormLp 0.5, axes = NONE, keepdims = false} vz)
         | _ => raise Fail "arity",
        [zNormZero]);

      checkC64 ("C64 norm & cast C64<->F32 & C64<->C128", 5.0e~3,
        fn [vz] =>
          let
            val n2 = A.norm {kind = T.NormL2, axes = NONE, keepdims = false} vz
            val z128 = A.cast D.c128 vz
            val f64Part = A.cast D.f64 (A.mul (z128, z128))
            val back32 = A.cast D.f32 f64Part
          in
            A.add (A.realPartC64 n2, A.sum {axes = NONE, keepdims = false} back32)
          end
         | _ => raise Fail "arity",
        [zNorm64])
    end

  fun testLinalgAndEinsum () =
    let
      val a23 = T.fromList D.c128 ([2, 3], [
        c128 (0.4, 0.2), c128 (~0.6, 0.5), c128 (0.8, ~0.3),
        c128 (1.1, ~0.4), c128 (~0.3, 0.7), c128 (0.5, 0.1)
      ])
      val b32 = T.fromList D.c128 ([3, 2], [
        c128 (0.5, ~0.2), c128 (0.7, 0.4),
        c128 (~0.2, 0.6), c128 (0.9, ~0.1),
        c128 (0.4, 0.3), c128 (~0.8, 0.5)
      ])
      val v1 = T.fromList D.c128 ([3], [c128 (0.5, ~0.3), c128 (~0.2, 0.8), c128 (0.7, 0.1)])
      val v2 = T.fromList D.c128 ([3], [c128 (~0.4, 0.6), c128 (0.9, ~0.2), c128 (0.3, 0.5)])
      val bmA = T.tabulate D.c128 ([2, 2, 3], fn [b, i, j] =>
        c128 (Real.fromInt (b + i - j) * 0.25, Real.fromInt (i - b + 1) * 0.2) | _ => c128 (0.0, 0.0))
      val bmB = T.tabulate D.c128 ([2, 3, 2], fn [b, i, j] =>
        c128 (Real.fromInt (j - i + b) * 0.2, Real.fromInt (b + j - 1) * 0.25) | _ => c128 (0.0, 0.0))

      val sqA = T.fromList D.c128 ([2, 2], [c128 (0.5, 0.3), c128 (~0.4, 0.7), c128 (0.8, ~0.2), c128 (~0.1, 0.6)])
      val sqB = T.fromList D.c128 ([2, 2], [c128 (~0.3, 0.5), c128 (0.9, ~0.4), c128 (0.2, 0.8), c128 (~0.6, ~0.1)])
      val sqC = T.fromList D.c128 ([2, 2], [c128 (0.2, ~0.3), c128 (0.6, 0.1), c128 (~0.5, 0.4), c128 (0.3, ~0.2)])
      val alpha = c128 (1.2, ~0.5)
      val beta = c128 (~0.3, 0.7)

      val transModes = [Blas.NoTrans, Blas.Trans, Blas.ConjTrans]
    in
      checkC128 ("matmul (1D@1D, 1D@2D, 2D@1D, 2D@2D, batched) + bmm", 1.0e~7,
        fn [va, vb, vv1, vv2, vba, vbb] =>
          let
            val d11 = A.matmul (vv1, vv2)
            val d12 = A.matmul (vv1, vb)
            val d21 = A.matmul (va, vv2)
            val d22 = A.matmul (va, vb)
            val bmmOut = A.bmm (vba, vbb)
            val bcastOut = A.matmul (va, vbb)
            fun lossC v = A.sum {axes = NONE, keepdims = false} (A.absSqC128 v)
          in
            A.add (lossC d11, A.add (lossC d12, A.add (lossC d21,
              A.add (lossC d22, A.add (lossC bmmOut, lossC bcastOut)))))
          end
         | _ => raise Fail "arity",
        [a23, b32, v1, v2, bmA, bmB]);

      List.app (fn ta =>
        List.app (fn tb =>
          let
            fun tStr Blas.NoTrans = "N" | tStr Blas.Trans = "T" | tStr Blas.ConjTrans = "H"
            val lbl = "gemm(" ^ tStr ta ^ "," ^ tStr tb ^ ")"
          in
            checkC128 (lbl, 1.0e~7,
              fn [va, vb, vc] =>
                let
                  val g1 = A.gemm {transA = ta, transB = tb, alpha = alpha, a = va, b = vb, beta = beta, c = SOME vc}
                  val g2 = A.gemm {transA = ta, transB = tb, alpha = alpha, a = va, b = vb, beta = beta, c = NONE}
                in
                  A.add (A.sum {axes = NONE, keepdims = false} (A.absSqC128 g1),
                         A.sum {axes = NONE, keepdims = false} (A.absSqC128 g2))
                end
               | _ => raise Fail "arity",
              [sqA, sqB, sqC])
          end) transModes) transModes;

      checkC128 ("einsum contractions + diagonal trace", 1.0e~7,
        fn [va, vb, vba, vbb, vsq] =>
          let
            val e1 = A.einsum ("ij,jk->ik", [va, vb])
            val e2 = A.einsum ("bik,bkj->bij", [vba, vbb])
            val e3 = A.einsum ("ii->", [vsq])
            val e4 = A.einsum ("ij,ij->", [vsq, vsq])
          in
            A.add (A.sum {axes = NONE, keepdims = false} (A.absSqC128 e1),
              A.add (A.sum {axes = NONE, keepdims = false} (A.absSqC128 e2),
                A.add (A.absSqC128 e3, A.absSqC128 e4)))
          end
         | _ => raise Fail "arity",
        [a23, b32, bmA, bmB, sqA]);

      checkC64 ("C64 matmul/bmm/gemm(ConjTrans)/einsum", 1.0e~2,
        fn [va, vb, vc] =>
          let
            val mm = A.matmul (va, vb)
            val gm = A.gemm {transA = Blas.ConjTrans, transB = Blas.Trans,
                             alpha = c64 (1.1, ~0.4), a = va, b = vb,
                             beta = c64 (0.2, 0.5), c = SOME vc}
            val ei = A.einsum ("ij,jk->ik", [va, vb])
          in
            A.sum {axes = NONE, keepdims = false} (A.absSqC64 (A.add (mm, A.add (gm, ei))))
          end
         | _ => raise Fail "arity",
        [T.cast D.c64 sqA, T.cast D.c64 sqB, T.cast D.c64 sqC])
    end

  fun testShapeIndexingAndConvOps () =
    let
      val x234 = T.tabulate D.c128 ([2, 3, 4], fn [i, j, k] =>
        c128 (Real.fromInt (i * 5 + j - k) * 0.15, Real.fromInt (k - j + 1) * 0.2) | _ => c128 (0.0, 0.0))
      val xPad = T.fromList D.c128 ([2, 3], [
        c128 (0.5, ~0.1), c128 (~0.2, 0.4), c128 (1.1, 0.3),
        c128 (~0.8, 0.2), c128 (0.4, ~0.5), c128 (0.9, 0.6)
      ])
      val xSq = T.tabulate D.c128 ([3, 3], fn [i, j] =>
        c128 (Real.fromInt (i - j + 1) * 0.3, Real.fromInt (i + j - 2) * 0.25) | _ => c128 (0.0, 0.0))
      val gSrc = T.tabulate D.c128 ([2, 4], fn [i, j] =>
        c128 (Real.fromInt (i + j) * 0.3, Real.fromInt (j - i) * 0.2) | _ => c128 (0.0, 0.0))
      val gIdx = T.fromList D.i64 ([2, 3], List.map Int64.fromInt [3, 0, 2, 1, 1, 3])
      val isVec = Vector.fromList [2, 0, 2]
      val scDst = T.tabulate D.c128 ([2, 4], fn [i, j] =>
        c128 (Real.fromInt i * 0.2, Real.fromInt j * ~0.1) | _ => c128 (0.0, 0.0))
      val scSrc = T.tabulate D.c128 ([2, 3], fn [i, j] =>
        c128 (Real.fromInt (i + 1) * 0.4, Real.fromInt (j - 1) * 0.3) | _ => c128 (0.0, 0.0))
      val c1x = T.tabulate D.c128 ([2, 2, 5], fn [n, c, l] =>
        c128 (Real.fromInt (n + c - l) * 0.15, Real.fromInt (l - c) * 0.1) | _ => c128 (0.0, 0.0))
      val c2x = T.tabulate D.c128 ([1, 2, 4, 4], fn [_, c, h, w] =>
        c128 (Real.fromInt (c + h - w) * 0.15, Real.fromInt (w - h) * 0.1) | _ => c128 (0.0, 0.0))
      val c3x = T.tabulate D.c128 ([1, 2, 3, 3, 4], fn [_, c, d, h, w] =>
        c128 (Real.fromInt (c + d + h - w) * 0.1, Real.fromInt (w - d) * 0.1) | _ => c128 (0.0, 0.0))
    in
      checkC128 ("reshape/transpose/permute/squeeze/unsqueeze/slice/flip/concat/stack/split/chunk", 1.0e~7,
        fn [vx] =>
          let
            val r = A.reshape (vx, [4, 6])
            val t = A.transpose r
            val t2 = A.transpose2d (A.reshape (t, [2, 2, 6]))
            val p = A.permute (t2, [1, 2, 0])
            val sq = A.squeeze (A.unsqueeze (p, 1), SOME [1])
            val sl = A.slice (sq, [T.Range {start = SOME 0, stop = SOME 6, step = SOME 2}, T.All, T.All])
            val fl = A.flip (sl, [0])
            val parts = A.split {axis = 0, sizes = [1, 2]} fl
            val cat = A.concat {axis = 0} parts
            val chks = A.chunk {axis = 0, chunks = 3} cat
            val stk = A.stack {axis = 0} chks
          in
            A.sum {axes = NONE, keepdims = false} (A.absSqC128 stk)
          end
         | _ => raise Fail "arity",
        [x234]);

      checkC128 ("padConstant/triu/tril/gather/indexSelect/scatterAdd", 1.0e~7,
        fn [vp, vs, vg, vdst, vsrc] =>
          let
            val p = A.padConstant {widths = [(1, 1), (0, 2)], value = c128 (1.0, ~0.5)} vp
            val u = A.triu (vs, 1)
            val l = A.tril (vs, 0)
            val g = A.gather {axis = 1} (vg, gIdx)
            val isel = A.indexSelect {axis = 1} (vg, isVec)
            val sc = A.scatterAdd {axis = 1} {dst = vdst, index = gIdx, src = vsrc}
            fun loss v = A.sum {axes = NONE, keepdims = false} (A.absSqC128 v)
          in
            A.add (loss p, A.add (loss (A.add (u, l)),
              A.add (loss (A.add (g, isel)), loss sc)))
          end
         | _ => raise Fail "arity",
        [xPad, xSq, gSrc, scDst, scSrc]);

      checkC128 ("im2col1d/col2im1d/im2col/col2im/im2col3d/col2im3d", 1.0e~7,
        fn [v1, v2, v3] =>
          let
            val r1 = A.col2im1d {outputLen = 5, kernel = 3, stride = 2, padding = 1, dilation = 1}
              (A.im2col1d {kernel = 3, stride = 2, padding = 1, dilation = 1} v1)
            val r2 = A.col2im {outputSize = (4, 4), kernel = (2, 2), stride = (1, 2), padding = (1, 0), dilation = (1, 1)}
              (A.im2col {kernel = (2, 2), stride = (1, 2), padding = (1, 0), dilation = (1, 1)} v2)
            val r3 = A.col2im3d {outputSize = (3, 3, 4), kernel = (2, 2, 2), stride = (1, 1, 2), padding = (0, 1, 0), dilation = (1, 1, 1)}
              (A.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 2), padding = (0, 1, 0), dilation = (1, 1, 1)} v3)
            fun loss v = A.sum {axes = NONE, keepdims = false} (A.absSqC128 v)
          in
            A.add (loss r1, A.add (loss r2, loss r3))
          end
         | _ => raise Fail "arity",
        [c1x, c2x, c3x])
    end

  fun testHigherOrderVjpJacrevAndRepl () =
    let
      val z = T.fromList D.c128 ([3], [c128 (0.6, ~0.4), c128 (~0.5, 0.7), c128 (0.8, 0.3)])
      val z64 = T.cast D.c64 z

      fun loss128 (vz : A.c128) : A.f64 =
        let
          val h = A.add (A.exp (A.scale (c128 (0.4, 0.1), vz)),
                    A.add (A.sin vz, A.mul (vz, A.conj vz)))
          val n2 = A.norm {kind = T.NormL2, axes = NONE, keepdims = false} vz
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.absSqC128 h),
                 A.add (A.sum {axes = NONE, keepdims = false} (A.angleC128 vz),
                        A.realPartC128 (A.mul (n2, n2))))
        end

      fun loss64 (vz : A.c64) : A.f32 =
        let
          val h = A.add (A.exp vz, A.sin vz)
        in
          A.add (A.sum {axes = NONE, keepdims = false} (A.absSqC64 h),
                 A.sum {axes = NONE, keepdims = false} (A.angleC64 vz))
        end

      val sec128 = GC.checkRealLossSecondOrder optsSec128 loss128 z
      val sec64 = GC.checkRealLossSecondOrder optsSec64 loss64 z64

      (* 2nd-order through matmul, gemm (ConjTrans), einsum, and vjpWithGraph *)
      val mA = T.fromList D.c128 ([2, 2], [c128 (0.5, 0.3), c128 (~0.4, 0.6), c128 (0.7, ~0.2), c128 (0.2, 0.5)])
      val mB = T.fromList D.c128 ([2, 2], [c128 (0.6, ~0.3), c128 (0.3, 0.4), c128 (~0.5, 0.2), c128 (0.8, ~0.1)])
      fun matLoss (va : A.c128) : A.f64 =
        let
          val (ys, pb) = A.vjpWithGraph (fn [x] =>
            [A.gemm {transA = Blas.ConjTrans, transB = Blas.NoTrans,
                     alpha = c128 (1.1, ~0.3), a = x, b = A.const mB,
                     beta = c128 (0.0, 0.0), c = NONE}]
            | _ => raise Fail "arity") [va]
          val gVars = pb [A.const (T.onesLike mA)]
          val ei = A.einsum ("ij,jk->ik", [hd ys, hd gVars])
        in
          A.sum {axes = NONE, keepdims = false} (A.absSqC128 ei)
        end
      val secMat = GC.checkRealLossSecondOrder optsSec128 matLoss mA

      (* Holomorphic jacrev: f(z) = z^2 + sin(z) => J_{i,i} = conj(2*z_i + cos(z_i)) *)
      val jRev = A.jacrev (fn vz => A.add (A.mul (vz, vz), A.sin vz)) z
      val dHolo = T.conj (T.add (T.mul (T.fullLike (z, c128 (2.0, 0.0)), z), T.cos z))
      val dList = T.toList dHolo
      val jExpected = T.tabulate D.c128 ([3, 3], fn [i, j] =>
        if i = j then List.nth (dList, i) else c128 (0.0, 0.0)
        | _ => c128 (0.0, 0.0))

      (* AutogradRepl prettyVar on C128 / C64 *)
      fun prettyToString (p : Compiler.pretty) : string =
        case p of
          Compiler.PrettyString s => s
        | Compiler.PrettyLineBreak => "\n"
        | Compiler.PrettyBlock (_, _, _, xs) => String.concat (List.map prettyToString xs)
        | _ => ""
      fun contains (sub : string, s : string) : bool =
        let
          val m = String.size sub
          val n = String.size s
          fun loop i =
            if i + m > n then false
            else if String.substring (s, i, m) = sub then true
            else loop (i + 1)
        in loop 0 end
      val s128 = A.withTape (fn t =>
        prettyToString (AR.prettyVar 3 (fn _ => Compiler.PrettyString "") (A.variable t z)))
      val s64 = prettyToString (AR.prettyVar 3 (fn _ => Compiler.PrettyString "") (A.const z64))
    in
      check ("2nd-order C128 GradCheck.checkRealLossSecondOrder",
        #ok sec128 andalso #maxAbsErr sec128 < 1.0e~3);
      check ("2nd-order C64 GradCheck.checkRealLossSecondOrder",
        #ok sec64 andalso #maxAbsErr sec64 < 5.0e~2);
      check ("2nd-order C128 vjpWithGraph + gemm(ConjTrans) + einsum",
        #ok secMat andalso #maxAbsErr secMat < 1.0e~3);
      check ("jacrev on holomorphic C128 map",
        T.shape jRev = [3, 3] andalso vecC128Approx (1.0e~12, jRev, jExpected));
      check ("AutogradRepl.prettyVar renders C128 & C64",
        contains ("complex128", s128) andalso contains ("j", s128)
        andalso contains ("complex64", s64) andalso contains ("j", s64))
    end

  val tests =
    Test.describe "autograd/complex"
      [Test.it "error-precedence-and-real-ordered-rejections" testErrorPrecedenceAndRealOrderedRejections,
       Test.it "wirtinger-conventions-and-primitives" testWirtingerConventionsAndPrimitives,
       Test.it "arithmetic-pow-transcendentals-and-norm" testArithmeticPowTranscendentalsAndNorm,
       Test.it "linalg-and-einsum" testLinalgAndEinsum,
       Test.it "shape-indexing-and-conv-ops" testShapeIndexingAndConvOps,
       Test.it "higher-order-vjp-jacrev-and-repl" testHigherOrderVjpJacrevAndRepl]
end

structure AutogradComplexTestsMain =
  Main (struct val name = "autograd/complex" val tests = AutogradComplexTests.tests end)
val () = AutogradComplexTestsMain.main ()
