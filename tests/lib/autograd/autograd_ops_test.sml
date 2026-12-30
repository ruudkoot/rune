(* libraries: test/unit test/property random tensor autograd *)
(* Black-box acceptance, QuickCheck, and GradCheck tests for Autograd:
   Tape lifecycle, noGrad/stopGradient, error codes, un-broadcasting adjoints,
   elementwise/activations, reductions/softmax, views/indexing/conv patching,
   matmul/bmm/gemm/einsum, customVjp/customVjpMulti, cast, and F64/F32/F16/BF16
   gradient verification. *)
structure AutogradOpsTests =
struct
  structure E = AutogradError
  structure A = Autograd
  structure GC = GradCheck
  structure T = Tensor
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun isErr (expected : E.error_code) (E.AutogradError {code, ...}) = code = expected
    | isErr _ _ = false

  fun checkGrad64 (name : string, maxAbs : real, f : A.f64 list -> A.f64, xs : T.f64 list) : unit =
    let
      val res = GC.check GC.defaultOpts f xs
    in
      check (name ^ " GradCheck",
        #ok res andalso #maxAbsErr res <= maxAbs)
    end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun testTapeLifecycleNoGradAndErrors () =
    let
      val xT = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val yT = T.fromList D.f64 ([3], [4.0, 5.0, 6.0])
      val manualTape = A.newTape ()
      val v1 = A.variable manualTape xT
      val v2 = A.mul (v1, v1)
      val nodesBefore = A.nodeCount manualTape
      val noGradNodes = A.noGrad (fn () =>
        let
          val z = A.add (v1, v2)
          val n0 = A.nodeCount manualTape
          val innerEn = A.enableGrad (fn () =>
            let val w = A.mul (v1, A.const yT)
            in A.isGradEnabled () andalso A.isTracked w end)
        in
          check ("noGrad disables recording; enableGrad re-enables",
            not (A.isGradEnabled ()) andalso not (A.isTracked z) andalso innerEn);
          n0
        end)
      val sg = A.stopGradient v2
      val loss = A.sum {axes = NONE, keepdims = false} (A.add (v2, sg))
      val () = A.backward manualTape loss
      val gradV1 = A.gradOf manualTape v1
      val () = A.closeTape manualTape
      val closedNow = A.isClosed manualTape

      val cgCheck = A.withCreateGraph true (fn () => A.isCreateGraph ())
      val cConst = A.const xT
    in
      check ("Tape nodes & noGrad keeps 0 added nodes & stopGradient blocks flow",
        nodesBefore > 0
        andalso noGradNodes = nodesBefore
        andalso not (A.isTracked sg)
        andalso not (A.isTracked cConst)
        andalso A.isTracked v1
        andalso A.rank v1 = 1 andalso A.size v1 = 3 andalso A.shape v1 = [3]
        andalso D.id (A.dtype v1) = D.F64
        andalso vecApprox (1.0e~12, gradV1, T.fromList D.f64 ([3], [2.0, 4.0, 6.0]))
        andalso closedNow
        andalso cgCheck andalso not (A.isCreateGraph ()));
      Expect.raises ("variable on closed tape raises TapeClosed", isErr E.TapeClosed,
        fn () => A.variable manualTape xT);
      Expect.raises ("backward on closed tape raises TapeClosed", isErr E.TapeClosed,
        fn () => A.backward manualTape loss);
      Expect.raises ("grad on non-scalar raises NotScalarLoss", isErr E.NotScalarLoss,
        fn () => A.grad (fn v => A.mul (v, v)) xT);
      Expect.raises ("GradCheck.checkExn with bad customVjp raises GradCheckFailed", isErr E.GradCheckFailed,
        fn () => GC.checkExn GC.defaultOpts (fn [va] =>
          A.sum {axes = NONE, keepdims = false} (A.customVjp {
            forward = fn [pa] => (T.mul (pa, pa), fn g => [g]) | _ => raise Fail "arity"
          } [va]) | _ => raise Fail "arity") [xT]);
      Expect.raises ("GradCheck with empty xs raises InvalidArgument", isErr E.InvalidArgument,
        fn () => GC.check GC.defaultOpts (fn _ => A.const (T.scalar D.f64 0.0)) []);
      Expect.raises ("backwardWith shape mismatch raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => A.withTape (fn t =>
          A.backwardWith t (A.variable t xT, T.ones D.f64 [4])));
      Expect.raises ("im2col rejects rank < 3 with ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (A.im2col {kernel = (2, 2), stride = (1, 1), padding = (0, 0), dilation = (1, 1)}
                                   (A.const (T.ones D.f64 [2, 2]))));
      Expect.raises ("im2col3d rejects rank < 3 with ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (A.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)}
                                     (A.const (T.ones D.f64 [2, 2]))));
      Expect.raises ("im2col3d rejects rank 3 (< 4) with ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (A.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 1), padding = (0, 0, 0), dilation = (1, 1, 1)}
                                     (A.const (T.ones D.f64 [2, 2, 2]))));
      Expect.raises ("variable on int64 raises UnsupportedDtype", isErr E.UnsupportedDtype,
        fn () => A.withTape (fn t => ignore (A.variable t (T.zeros D.i64 [2]))))
    end

  fun testUnbroadcastAndElementwise () =
    let
      val a = T.fromList D.f64 ([3], [0.4, ~0.5, 0.7])
      val b = T.fromList D.f64 ([2, 3], [1.1, 1.3, 0.8, 0.9, 1.5, 1.2])
      val s = T.scalar D.f64 1.25
      val r13 = T.fromList D.f64 ([1, 3], [0.5, 0.8, 1.1])
      val r21 = T.fromList D.f64 ([2, 1], [1.4, 0.9])
      val cond = T.fromList D.bool ([2, 3], [true, false, true, false, true, false])
      val wt = T.fromList D.f64 ([2, 3], [0.3, 0.7, ~0.4, 1.2, ~0.6, 0.9])

      val posX = T.fromList D.f64 ([4], [0.3, 0.6, 0.9, 1.2])
      val w4 = T.fromList D.f64 ([4], [0.7, ~0.5, 1.1, ~0.3])
    in
      checkGrad64 ("un-broadcast rank-lift & size-1 axes", 1.0e~7,
        fn [va, vb, vs, vr13, vr21] =>
          let
            val t1 = A.divOp (A.mul (vs, A.add (va, vb)), A.sub (vr13, A.scale (~0.25, vr21)))
            val t2 = A.pow (A.add (vr13, A.const (T.full D.f64 ([1, 3], 1.5))), vr21)
            val t3 = A.maximum (A.minimum (vb, A.const (T.full D.f64 ([2, 3], 1.25))),
                                A.whereOp (cond, t1, t2))
          in
            A.sum {axes = NONE, keepdims = false} (A.mul (t3, A.const wt))
          end
         | _ => raise Fail "arity",
        [a, b, s, r13, r21]);

      checkGrad64 ("elementwise transcendentals & activations", 1.0e~7,
        fn [vx] =>
          let
            val c1 = A.const (T.ones D.f64 [4])
            val s1 = A.add (A.exp (A.scale (0.4, vx)), A.expm1 (A.scale (0.3, vx)))
            val s2 = A.add (A.ln (A.add (vx, c1)), A.log1p vx)
            val s3 = A.add (A.sqrt (A.add (vx, c1)), A.erf vx)
            val s4 = A.add (A.sin vx, A.add (A.cos vx, A.tan (A.scale (0.5, vx))))
            val s5 = A.add (A.tanh vx, A.add (A.sinh vx, A.cosh vx))
            val s6 = A.add (A.sigmoid vx, A.add (A.softplus vx, A.gelu vx))
            val s7 = A.add (A.silu vx, A.add (A.relu (A.sub (vx, A.const (T.full D.f64 ([4], 0.45)))),
                                              A.clip {min = SOME 0.4, max = SOME 1.0} (A.abs (A.neg vx))))
            val all = A.add (A.add (s1, s2), A.add (A.add (s3, s4), A.add (s5, A.add (s6, s7))))
          in
            A.sum {axes = NONE, keepdims = false} (A.mul (all, A.const w4))
          end
         | _ => raise Fail "arity",
        [posX])
    end

  fun testReductionsAndSoftmax () =
    let
      val x = T.fromList D.f64 ([2, 3], [0.5, ~1.2, 0.8, 1.4, ~0.3, 0.2])
      val w = T.fromList D.f64 ([2, 3], [0.7, ~0.4, 1.1, ~0.2, 0.9, 0.6])
      val wRow = T.fromList D.f64 ([2], [1.3, ~0.7])
      (* Tie-splitting check for max/min *)
      val tieX = T.fromList D.f64 ([4], [3.0, 1.0, 3.0, 1.0])
      val gMax = A.grad (fn v => A.max {axes = NONE, keepdims = false} v) tieX
      val gMin = A.grad (fn v => A.min {axes = NONE, keepdims = false} v) tieX
    in
      check ("max/min tie-splitting subgradients",
        vecApprox (1.0e~12, gMax, T.fromList D.f64 ([4], [0.5, 0.0, 0.5, 0.0]))
        andalso vecApprox (1.0e~12, gMin, T.fromList D.f64 ([4], [0.0, 0.5, 0.0, 0.5])));

      checkGrad64 ("sum/mean/variance/std/norm", 1.0e~7,
        fn [vx] =>
          let
            val s = A.sum {axes = SOME [1], keepdims = false} vx
            val m = A.mean {axes = SOME [1], keepdims = true} vx
            val v0 = A.variance {axes = SOME [1], keepdims = false, ddof = 0} vx
            val v1 = A.variance {axes = SOME [1], keepdims = false, ddof = 1} vx
            val sd = A.std {axes = SOME [1], keepdims = false, ddof = 0} vx
            val n2 = A.norm {kind = T.NormL2, axes = NONE, keepdims = false} vx
            val nf = A.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} vx
            val n1 = A.norm {kind = T.NormL1, axes = NONE, keepdims = false} vx
            val n3 = A.norm {kind = T.NormLp 3.0, axes = NONE, keepdims = false} vx
            val rTerms = A.add (A.mul (s, A.const wRow), A.add (v0, A.add (v1, sd)))
            val mTerm = A.sum {axes = NONE, keepdims = false} (A.mul (m, A.const w))
          in
            A.add (A.add (A.sum {axes = NONE, keepdims = false} rTerms, mTerm),
                   A.add (A.add (n2, nf), A.add (n1, n3)))
          end
         | _ => raise Fail "arity",
        [x]);

      checkGrad64 ("softmax/logSoftmax/logsumexp", 1.0e~7,
        fn [vx] =>
          let
            val sm = A.softmax {axis = 1} vx
            val lsm = A.logSoftmax {axis = 1} vx
            val lse = A.logsumexp {axes = SOME [1], keepdims = false} vx
          in
            A.add (A.sum {axes = NONE, keepdims = false} (A.mul (A.add (sm, lsm), A.const w)),
                   A.sum {axes = NONE, keepdims = false} (A.mul (lse, A.const wRow)))
          end
         | _ => raise Fail "arity",
        [x])
    end

  fun testViewsIndexingConvAndLinalg () =
    let
      val x234 = T.fromList D.f64 ([2, 3, 4], List.tabulate (24, fn i => Real.fromInt (i - 10) * 0.1))
      val xPad = T.fromList D.f64 ([2, 3], [0.5, ~0.2, 1.1, ~0.8, 0.4, 0.9])
      val xSq = T.fromList D.f64 ([3, 3], [0.3, ~0.5, 0.8, 1.2, ~0.1, 0.4, ~0.7, 0.6, 0.2])

      (* Matmul/BMM/Gemm/Einsum *)
      val mA = T.fromList D.f64 ([2, 3], [0.4, ~0.6, 0.8, 1.1, ~0.3, 0.5])
      val mB = T.fromList D.f64 ([3, 2], [0.5, 0.7, ~0.2, 0.9, 0.4, ~0.8])
      val mC = T.fromList D.f64 ([2, 2], [0.2, ~0.3, 0.6, 0.1])
      val bmA = T.fromList D.f64 ([2, 2, 3], List.tabulate (12, fn i => Real.fromInt (i - 5) * 0.15))
      val bmB = T.fromList D.f64 ([2, 3, 2], List.tabulate (12, fn i => Real.fromInt (6 - i) * 0.15))

      (* Gather / IndexSelect / ScatterAdd *)
      val gSrc = T.fromList D.f64 ([2, 4], [0.3, ~0.5, 0.7, 1.1, ~0.2, 0.6, ~0.9, 0.4])
      val gIdx = T.fromList D.i64 ([2, 3], List.map Int64.fromInt [3, 0, 2, 1, 1, 3])
      val isVec = Vector.fromList [2, 0, 2]
      val scDst = T.fromList D.f64 ([2, 4], List.tabulate (8, fn i => Real.fromInt i * 0.1))
      val scSrc = T.fromList D.f64 ([2, 3], [0.5, ~0.4, 0.8, 1.2, ~0.6, 0.3])

      (* Conv 1D / 2D / 3D *)
      val c1x = T.tabulate D.f64 ([2, 2, 5], fn [n, c, l] =>
        Real.fromInt (n * 7 + c * 3 - l) * 0.15 | _ => 0.0)
      val c2x = T.tabulate D.f64 ([1, 2, 4, 4], fn [_, c, h, w] =>
        Real.fromInt (c * 5 + h * 3 - w) * 0.15 | _ => 0.0)
      val c3x = T.tabulate D.f64 ([1, 2, 3, 3, 4], fn [_, c, d, h, w] =>
        Real.fromInt (c * 5 + d * 3 + h - w) * 0.1 | _ => 0.0)
    in
      checkGrad64 ("reshape/transpose/permute/squeeze/unsqueeze/slice/flip/concat/stack/split/chunk", 1.0e~7,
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
            val w = A.const (T.tabulate D.f64 (A.shape stk, fn idx =>
              Real.fromInt (List.foldl (fn (i, acc) => acc * 3 + i) 1 idx) * 0.1))
          in
            A.sum {axes = NONE, keepdims = false} (A.mul (stk, w))
          end
         | _ => raise Fail "arity",
        [x234]);

      checkGrad64 ("padConstant/triu/tril", 1.0e~7,
        fn [vp, vs] =>
          let
            val p = A.padConstant {widths = [(1, 1), (0, 2)], value = 2.0} vp
            val u = A.triu (vs, 1)
            val l = A.tril (vs, 0)
            val wp = A.const (T.tabulate D.f64 (A.shape p, fn [i, j] => Real.fromInt (i + j + 1) * 0.2 | _ => 0.0))
            val ws = A.const (T.tabulate D.f64 ([3, 3], fn [i, j] => Real.fromInt (i * 2 - j + 1) * 0.3 | _ => 0.0))
          in
            A.add (A.sum {axes = NONE, keepdims = false} (A.mul (p, wp)),
                   A.sum {axes = NONE, keepdims = false} (A.mul (A.add (u, l), ws)))
          end
         | _ => raise Fail "arity",
        [xPad, xSq]);

      checkGrad64 ("matmul/bmm/gemm/einsum", 1.0e~7,
        fn [va, vb, vc, vba, vbb] =>
          let
            val mm = A.matmul (va, vb)
            val gm = A.gemm {transA = Blas.Trans, transB = Blas.Trans, alpha = 1.5,
                             a = vb, b = va, beta = ~0.5, c = SOME vc}
            val bm = A.bmm (vba, vbb)
            val ei = A.einsum ("bik,bkj->bij", [vba, vbb])
            val w22 = A.const (T.fromList D.f64 ([2, 2], [0.5, ~0.3, 0.8, 1.1]))
            val w222 = A.const (T.tabulate D.f64 ([2, 2, 2], fn [b, i, j] =>
              Real.fromInt (b + i * 2 - j + 1) * 0.25 | _ => 0.0))
          in
            A.add (A.sum {axes = NONE, keepdims = false} (A.mul (A.add (mm, gm), w22)),
                   A.sum {axes = NONE, keepdims = false} (A.mul (A.add (bm, ei), w222)))
          end
         | _ => raise Fail "arity",
        [mA, mB, mC, bmA, bmB]);

      checkGrad64 ("gather/indexSelect/scatterAdd", 1.0e~7,
        fn [vg, vdst, vsrc] =>
          let
            val g = A.gather {axis = 1} (vg, gIdx)
            val isel = A.indexSelect {axis = 1} (vg, isVec)
            val sc = A.scatterAdd {axis = 1} {dst = vdst, index = gIdx, src = vsrc}
            val w23 = A.const (T.fromList D.f64 ([2, 3], [0.4, ~0.7, 0.2, 1.1, ~0.5, 0.8]))
            val w24 = A.const (T.tabulate D.f64 ([2, 4], fn [i, j] => Real.fromInt (i * 3 - j + 1) * 0.2 | _ => 0.0))
          in
            A.add (A.sum {axes = NONE, keepdims = false} (A.mul (A.add (g, isel), w23)),
                   A.sum {axes = NONE, keepdims = false} (A.mul (sc, w24)))
          end
         | _ => raise Fail "arity",
        [gSrc, scDst, scSrc]);

      checkGrad64 ("im2col1d/col2im1d/im2col/col2im/im2col3d/col2im3d", 1.0e~7,
        fn [v1, v2, v3] =>
          let
            val c1 = A.im2col1d {kernel = 3, stride = 2, padding = 1, dilation = 1} v1
            val r1 = A.col2im1d {outputLen = 5, kernel = 3, stride = 2, padding = 1, dilation = 1} c1
            val c2 = A.im2col {kernel = (2, 2), stride = (1, 2), padding = (1, 0), dilation = (1, 1)} v2
            val r2 = A.col2im {outputSize = (4, 4), kernel = (2, 2), stride = (1, 2), padding = (1, 0), dilation = (1, 1)} c2
            val c3 = A.im2col3d {kernel = (2, 2, 2), stride = (1, 1, 2), padding = (0, 1, 0), dilation = (1, 1, 1)} v3
            val r3 = A.col2im3d {outputSize = (3, 3, 4), kernel = (2, 2, 2), stride = (1, 1, 2), padding = (0, 1, 0), dilation = (1, 1, 1)} c3
            fun sqSum v = A.sum {axes = NONE, keepdims = false} (A.mul (v, v))
          in
            A.add (sqSum r1, A.add (sqSum r2, sqSum r3))
          end
         | _ => raise Fail "arity",
        [c1x, c2x, c3x])
    end

  fun testCustomVjpCastAndHalfDtypes () =
    let
      (* customVjp & customVjpMulti *)
      val x1 = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val x2 = T.fromList D.f64 ([3], [0.5, ~1.5, 2.5])
      val resSingle = GC.check GC.defaultOpts (fn [va] =>
        let
          val y = A.customVjp {
            forward = fn [pa] =>
              (T.mul (pa, pa), fn g => [T.mul (T.mul (T.scalar D.f64 2.0, pa), g)])
              | _ => raise Fail "arity"
          } [va]
        in
          A.sum {axes = NONE, keepdims = false} y
        end | _ => raise Fail "arity") [x1]
      val resMulti = GC.check GC.defaultOpts (fn [va, vb] =>
        let
          val outs = A.customVjpMulti {
            forward = fn [pa, pb] =>
              ([T.add (pa, pb), T.mul (pa, pb)],
               fn [ga, gb] => [T.add (ga, T.mul (pb, gb)), T.add (ga, T.mul (pa, gb))]
                | _ => raise Fail "arity")
              | _ => raise Fail "arity"
          } [va, vb]
        in
          A.sum {axes = NONE, keepdims = false} (A.add (List.nth (outs, 0), List.nth (outs, 1)))
        end | _ => raise Fail "arity") [x1, x2]

      (* cast F64 <-> F32 (GradCheck), and F64 <-> F16/BF16 (exact dyadic GradCheck + analytic grad) *)
      val optsCast32 : GC.opts = {eps = 1.0e~3, rtol = 5.0e~3, atol = 5.0e~3, nondetTol = 1.0e~6}
      val resCast32 = GC.check optsCast32 (fn [va] =>
        let val a32 = A.cast D.f32 va
        in A.sum {axes = NONE, keepdims = false} (A.cast D.f64 (A.mul (a32, a32))) end
        | _ => raise Fail "arity") [T.fromList D.f64 ([3], [0.5, 1.0, ~1.5])]
      val optsCastHalf : GC.opts = {eps = 0.0625, rtol = 5.0e~2, atol = 5.0e~2, nondetTol = 1.0e~4}
      val resCastHalf = GC.check optsCastHalf (fn [va] =>
        let
          val a16 = A.cast D.f16 va
          val abf = A.cast D.bf16 va
        in
          A.sum {axes = NONE, keepdims = false}
            (A.add (A.cast D.f64 (A.mul (a16, a16)), A.cast D.f64 (A.mul (abf, abf))))
        end | _ => raise Fail "arity") [T.fromList D.f64 ([3], [0.5, 1.0, ~1.5])]

      (* Native F32, F16, BF16 GradCheck *)
      val x32 = T.fromList D.f32 ([3], List.map r32 [0.4, ~0.7, 1.2])
      val opts32 : GC.opts = {eps = 1.0e~3, rtol = 5.0e~3, atol = 5.0e~3, nondetTol = 1.0e~6}
      val res32 = GC.check opts32 (fn [va] =>
        A.sum {axes = NONE, keepdims = false} (A.add (A.mul (va, va), A.tanh va))
        | _ => raise Fail "arity") [x32]

      val x16 = T.fromList D.f16 ([3], List.map F16.fromReal [0.5, 1.0, ~1.5])
      val opts16 : GC.opts = {eps = 0.0625, rtol = 5.0e~2, atol = 5.0e~2, nondetTol = 1.0e~4}
      val res16 = GC.check opts16 (fn [va] =>
        A.sum {axes = NONE, keepdims = false} (A.mul (va, va))
        | _ => raise Fail "arity") [x16]

      val xbf = T.fromList D.bf16 ([3], List.map BF16.fromReal [0.5, 1.0, ~1.5])
      val optsBf : GC.opts = {eps = 0.125, rtol = 1.0e~1, atol = 1.0e~1, nondetTol = 1.0e~4}
      val resBf = GC.check optsBf (fn [va] =>
        A.sum {axes = NONE, keepdims = false} (A.mul (va, va))
        | _ => raise Fail "arity") [xbf]
    in
      check ("customVjp & customVjpMulti",
        #ok resSingle andalso #maxAbsErr resSingle < 1.0e~7
        andalso #ok resMulti andalso #maxAbsErr resMulti < 1.0e~7);
      check ("cast F64<->F32/F16/BF16",
        #ok resCast32 andalso #maxAbsErr resCast32 < 5.0e~3
        andalso #ok resCastHalf andalso #maxAbsErr resCastHalf < 5.0e~2);
      check ("F32/F16/BF16 native GradCheck",
        #ok res32 andalso #ok res16 andalso #ok resBf)
    end

  fun testQuickCheckVjpAndUnbroadcast () =
    runProp ("vjp-linearity-and-unbroadcast-conservation", 50,
      Prop.forAllGen (Gen.intRange (1, 10000), Int.toString) (fn seed =>
        let
          val g0 = Random.fromSeed (Word64.fromInt seed)
          val (x, g1) = T.randUniform {low = ~1.5, high = 1.5} [2, 3] g0
          val (b, g2) = T.randUniform {low = ~1.5, high = 1.5} [3] g1
          val (u1, g3) = T.randUniform {low = ~1.0, high = 1.0} [2, 3] g2
          val (u2, _) = T.randUniform {low = ~1.0, high = 1.0} [2, 3] g3
          val (_, pb) = A.vjpList (fn [vx, vb] =>
            [A.tanh (A.add (vx, vb))] | _ => raise Fail "arity") [x, b]
          val (gx1, gb1) = case pb [u1] of [g1, g2] => (g1, g2) | _ => raise Fail "arity"
          val (gx2, gb2) = case pb [u2] of [g1, g2] => (g1, g2) | _ => raise Fail "arity"
          val (gxLin, gbLin) =
            case pb [T.add (u1, T.mul (T.scalar D.f64 0.5, u2))] of
              [g1, g2] => (g1, g2) | _ => raise Fail "arity"
          val gxExp = T.add (gx1, T.mul (T.scalar D.f64 0.5, gx2))
          val gbExp = T.add (gb1, T.mul (T.scalar D.f64 0.5, gb2))
          (* Un-broadcasting adjoint over [3] must equal sum along axis 0 of [2, 3] *)
          val sumAx0 = T.sum {axes = SOME [0], keepdims = false} gx1
        in
          Prop.holds (vecApprox (1.0e~12, gxLin, gxExp)
                      andalso vecApprox (1.0e~12, gbLin, gbExp)
                      andalso vecApprox (1.0e~12, gb1, sumAx0))
        end))

  fun testAuditRegressions () =
    let
      (* 1. 0 * Inf and 0 / 0 masking in whereOp with sqrt/ln/divOp/pow *)
      val xZero = T.fromList D.f64 ([2], [0.0, 4.0])
      val posMask = T.fromList D.bool ([2], [false, true])
      val gSqrtMask = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.whereOp (posMask, A.sqrt vx, A.const (T.zerosLike xZero)))) xZero
      val gLnMask = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.whereOp (posMask, A.ln vx, A.const (T.zerosLike xZero)))) xZero
      val gDivMask = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.whereOp (posMask, A.divOp (A.const (T.onesLike xZero), vx), A.const (T.zerosLike xZero)))) xZero
      val gPowMask = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.whereOp (posMask, A.pow (vx, A.const (T.full D.f64 ([2], 0.5))), A.const (T.zerosLike xZero)))) xZero

      (* 2. NaN propagation through relu, clip, maximum, minimum *)
      val nanVal = Real.posInf - Real.posInf
      val xNan = T.fromList D.f64 ([2], [nanVal, 1.5])
      val gReluNan = A.grad (fn vx => A.sum {axes = NONE, keepdims = false} (A.relu vx)) xNan
      val gClipNan = A.grad (fn vx => A.sum {axes = NONE, keepdims = false}
        (A.clip {min = SOME 0.0, max = SOME 2.0} vx)) xNan
      val gMaxNan = A.grad (fn vx => A.sum {axes = NONE, keepdims = false}
        (A.maximum (vx, A.const (T.fromList D.f64 ([2], [1.0, 1.0]))))) xNan
      val gMinNan = A.grad (fn vx => A.sum {axes = NONE, keepdims = false}
        (A.minimum (vx, A.const (T.fromList D.f64 ([2], [1.0, 1.0]))))) xNan

      (* 3. Cancellation-free tanh / sigmoid / gelu / silu at large |x| *)
      val gTanh25 = T.item (A.grad A.tanh (T.scalar D.f64 25.0))
      val expTanh25 = 4.0 * Math.exp (~50.0)
      val gSig35 = T.item (A.grad A.sigmoid (T.scalar D.f64 35.0))
      val expSig35 = Math.exp (~35.0)
      val gGeluNeg12 = T.item (A.grad A.gelu (T.scalar D.f64 (~12.0)))

      (* 4. Deep 2000-node tape backward (iterative tail-recursive) & diamond / reuse DAGs *)
      val gDeep = A.grad (fn vx =>
        let
          fun loop (0, acc) = acc
            | loop (k, acc) = loop (k - 1, A.add (acc, A.scale (0.001, vx)))
        in
          loop (2000, vx)
        end) (T.scalar D.f64 1.5)
      val mSq = T.fromList D.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])
      val gMatReuse = GC.check GC.defaultOpts (fn [va] =>
        A.sum {axes = NONE, keepdims = false} (A.matmul (va, va)) | _ => raise Fail "arity") [mSq]
      val gPowSelf = GC.check GC.defaultOpts (fn [vx] =>
        A.sum {axes = NONE, keepdims = false} (A.pow (vx, vx)) | _ => raise Fail "arity")
        [T.fromList D.f64 ([2], [1.5, 2.2])]
    in
      check ("0*Inf / 0/0 masking in whereOp(sqrt/ln/divOp/pow)",
        vecApprox (1.0e~12, gSqrtMask, T.fromList D.f64 ([2], [0.0, 0.25]))
        andalso vecApprox (1.0e~12, gLnMask, T.fromList D.f64 ([2], [0.0, 0.25]))
        andalso vecApprox (1.0e~12, gDivMask, T.fromList D.f64 ([2], [0.0, ~0.0625]))
        andalso vecApprox (1.0e~12, gPowMask, T.fromList D.f64 ([2], [0.0, 0.25])));
      check ("NaN propagation in relu/clip/maximum/minimum",
        Real.isNan (T.get (gReluNan, [0])) andalso approx (1.0e~12, T.get (gReluNan, [1]), 1.0)
        andalso Real.isNan (T.get (gClipNan, [0])) andalso approx (1.0e~12, T.get (gClipNan, [1]), 1.0)
        andalso Real.isNan (T.get (gMaxNan, [0])) andalso approx (1.0e~12, T.get (gMaxNan, [1]), 1.0)
        andalso Real.isNan (T.get (gMinNan, [0])) andalso approx (1.0e~12, T.get (gMinNan, [1]), 0.0));
      check ("cancellation-free tanh/sigmoid/gelu at large |x|",
        gTanh25 > 0.0 andalso Real.abs (gTanh25 - expTanh25) / expTanh25 < 1.0e~12
        andalso gSig35 > 0.0 andalso Real.abs (gSig35 - expSig35) / expSig35 < 1.0e~12
        andalso Real.isFinite gGeluNeg12);
      check ("deep 2000-node tape & same-variable reuse matmul(A,A) / pow(x,x)",
        approx (1.0e~9, T.item gDeep, 3.0)
        andalso #ok gMatReuse andalso #maxAbsErr gMatReuse < 1.0e~7
        andalso #ok gPowSelf andalso #maxAbsErr gPowSelf < 1.0e~7);
      Expect.raises ("permute rejects duplicate axis", isErr E.InvalidArgument,
        fn () => ignore (A.permute (A.const mSq, [0, 0])));
      Expect.raises ("permute rejects wrong axis count", isErr E.InvalidArgument,
        fn () => ignore (A.permute (A.const mSq, [0])));
      Expect.raises ("indexSelect rejects out-of-bounds axis", isErr E.InvalidArgument,
        fn () => ignore (A.indexSelect {axis = 5} (A.const mSq, Vector.fromList [0])));
      Expect.raises ("GradCheck.checkSecondOrder rejects eps <= 0", isErr E.InvalidArgument,
        fn () => ignore (GC.checkSecondOrder {eps = 0.0, rtol = 1.0e~3, atol = 1.0e~4, nondetTol = 1.0e~12}
          (fn v => A.sum {axes = NONE, keepdims = false} (A.mul (v, v))) xZero))
    end

  val tests =
    Test.describe "autograd/ops"
      [Test.it "tape-lifecycle-nograd-errors" testTapeLifecycleNoGradAndErrors,
       Test.it "unbroadcast-and-elementwise" testUnbroadcastAndElementwise,
       Test.it "reductions-and-softmax" testReductionsAndSoftmax,
       Test.it "views-indexing-conv-linalg" testViewsIndexingConvAndLinalg,
       Test.it "customvjp-cast-and-half-dtypes" testCustomVjpCastAndHalfDtypes,
       Test.it "quickcheck-vjp-linearity" testQuickCheckVjpAndUnbroadcast,
       Test.it "audit-regressions" testAuditRegressions]
end

structure AutogradOpsTestsMain =
  Main (struct val name = "autograd/ops" val tests = AutogradOpsTests.tests end)
val () = AutogradOpsTestsMain.main ()
