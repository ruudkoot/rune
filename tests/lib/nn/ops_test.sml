(* libraries: test/unit random math/float tensor autograd nn *)
(* Black-box unit and parity tests for `NnOps` (`NN_OPS`):
   - Activations: relu, gelu (exact & tanh), silu, sigmoid, softmax across F64/F32/F16/BF16
   - Linear (1D/2D/3D+, Blas.gemm, empty batch), embedding (paddingIdx +/-/OOB)
   - Conv1d & Conv2d (unbatched/batched, groups, dilation, stride, padding, NnBackend hook)
   - LayerNorm, RmsNorm, GroupNorm (with/without weight/bias, multi-axis weight)
   - RotaryEmbedding (interleaved vs split-half, offset, odd headDim rejection)
   - SinusoidalPosEmb & ScaledDotProductAttention (GQA, causal, mask, NnBackend hook) *)
structure NnOpsTests =
struct
  structure O = NnOps
  structure E = NnError
  structure B = NnBackend
  structure Act = NnActivation
  structure L = NnLayer
  structure Conv = NnConv
  structure Norm = NnNorm
  structure Att = NnAttention
  structure A = Autograd
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox64 (eps : real, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun vecApproxAny (eps : real, t1 : 'a T.t, t2 : 'a T.t) : bool =
    T.shape t1 = T.shape t2
    andalso D.id (T.dtype t1) = D.id (T.dtype t2)
    andalso vecApprox64 (eps, T.cast D.f64 t1, T.cast D.f64 t2)

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

  fun testActivationsAndDtypes () =
    let
      val x64 = T.fromList D.f64 ([2, 3], [~1.5, 0.0, 1.25, ~0.4, 0.8, 2.0])
      val x32 = T.cast D.f32 x64
      val x16 = T.cast D.f16 x64
      val xBf16 = T.cast D.bf16 x64

      val r64 = O.relu x64
      val gExact64 = O.gelu {approximate = false} x64
      val gTanh64 = O.gelu {approximate = true} x64
      val silu64 = O.silu x64
      val sig64 = O.sigmoid x64
      val sm64 = O.softmax {axis = ~1} x64

      val refRelu = A.primal (Act.relu (A.const x64))
      val refGeluEx = A.primal (Act.geluExact (A.const x64))
      val refGeluTanh = A.primal (Act.geluTanh (A.const x64))
      val refSilu = A.primal (Act.silu (A.const x64))
      val refSig = A.primal (Act.sigmoid (A.const x64))
      val refSm = A.primal (Act.softmax {axis = 1} (A.const x64))

      val r32 = O.relu x32
      val g32 = O.gelu {approximate = false} x32
      val silu32 = O.silu x32
      val sig32 = O.sigmoid x32
      val sm32 = O.softmax {axis = 1} x32

      val r16 = O.relu x16
      val g16 = O.gelu {approximate = true} x16
      val siluBf = O.silu xBf16
      val smBf = O.softmax {axis = 1} xBf16

      val xInt = T.fromList D.i32 ([2], [Int32.fromInt 1, Int32.fromInt 2])

      (* Extreme +/-1000, +/-1e160, +/-inf, NaN numerical stability *)
      val xExt = T.fromList D.f64 ([6], [~1000.0, ~1.0e160, 1000.0, 1.0e160, Real.negInf, Real.posInf])
      val gExExt = T.toList (O.gelu {approximate = false} xExt)
      val gTaExt = T.toList (O.gelu {approximate = true} xExt)
      val siExt = T.toList (O.silu xExt)
      val xNan = T.fromList D.f64 ([1], [0.0 / 0.0])
    in
      check ("NnOps extreme gelu/silu have no 0*inf=NaN and preserve NaN",
        approx (1.0e~12, List.nth (gExExt, 0), 0.0)
        andalso approx (1.0e~12, List.nth (gExExt, 1), 0.0)
        andalso approx (1.0e~12, List.nth (gExExt, 2), 1000.0)
        andalso approx (1.0e~12, List.nth (gExExt, 4), 0.0)
        andalso Real.== (List.nth (gExExt, 5), Real.posInf)
        andalso approx (1.0e~12, List.nth (gTaExt, 0), 0.0)
        andalso approx (1.0e~12, List.nth (gTaExt, 1), 0.0)
        andalso approx (1.0e~12, List.nth (gTaExt, 2), 1000.0)
        andalso approx (1.0e~12, List.nth (gTaExt, 4), 0.0)
        andalso Real.== (List.nth (gTaExt, 5), Real.posInf)
        andalso approx (1.0e~12, List.nth (siExt, 0), 0.0)
        andalso approx (1.0e~12, List.nth (siExt, 2), 1000.0)
        andalso approx (1.0e~12, List.nth (siExt, 4), 0.0)
        andalso Real.== (List.nth (siExt, 5), Real.posInf)
        andalso Real.isNan (T.item (O.gelu {approximate = false} xNan))
        andalso Real.isNan (T.item (O.gelu {approximate = true} xNan))
        andalso Real.isNan (T.item (O.silu xNan)));
      check ("NnOps activations F64 parity vs Autograd/NnActivation",
        vecApprox64 (1.0e~12, r64, refRelu)
        andalso vecApprox64 (1.0e~12, gExact64, refGeluEx)
        andalso vecApprox64 (1.0e~12, gTanh64, refGeluTanh)
        andalso vecApprox64 (1.0e~12, silu64, refSilu)
        andalso vecApprox64 (1.0e~12, sig64, refSig)
        andalso vecApprox64 (1.0e~12, sm64, refSm));
      check ("NnOps activations F32 preserve dtype and accuracy",
        D.id (T.dtype r32) = D.F32
        andalso vecApprox64 (1.0e~6, T.cast D.f64 r32, refRelu)
        andalso vecApprox64 (1.0e~6, T.cast D.f64 g32, refGeluEx)
        andalso vecApprox64 (1.0e~6, T.cast D.f64 silu32, refSilu)
        andalso vecApprox64 (1.0e~6, T.cast D.f64 sig32, refSig)
        andalso vecApprox64 (1.0e~6, T.cast D.f64 sm32, refSm));
      check ("NnOps activations F16 & BF16 preserve dtype and accuracy",
        D.id (T.dtype r16) = D.F16
        andalso D.id (T.dtype g16) = D.F16
        andalso D.id (T.dtype siluBf) = D.BF16
        andalso D.id (T.dtype smBf) = D.BF16
        andalso vecApprox64 (5.0e~3, T.cast D.f64 r16, refRelu)
        andalso vecApprox64 (5.0e~3, T.cast D.f64 g16, refGeluTanh)
        andalso vecApprox64 (2.0e~2, T.cast D.f64 siluBf, refSilu)
        andalso vecApprox64 (2.0e~2, T.cast D.f64 smBf, refSm));
      Expect.raises ("softmax out-of-range axis raises InvalidArgument",
        isErr E.InvalidArgument, fn () => ignore (O.softmax {axis = 2} x64));
      Expect.raises ("softmax on scalar raises InvalidArgument",
        isErr E.InvalidArgument, fn () => ignore (O.softmax {axis = 0} (T.scalar D.f64 1.0)));
      Expect.raises ("relu on int32 raises DtypeMismatch",
        isErr E.DtypeMismatch, fn () => ignore (O.relu xInt))
    end

  fun testLinearAndEmbedding () =
    let
      val w = T.fromList D.f64 ([3, 2], [1.0, 2.0, ~1.0, 0.5, 0.0, 3.0])
      val b = T.fromList D.f64 ([3], [0.5, ~1.0, 2.0])
      val x1d = T.fromList D.f64 ([2], [2.0, ~1.0])
      val x2d = T.fromList D.f64 ([2, 2], [2.0, ~1.0, 0.5, 4.0])
      val x3d = T.reshape (x2d, [1, 2, 2])
      val xEmpty = T.zeros D.f64 [0, 2]

      val y1 = O.linear {weight = w, bias = SOME b} x1d
      val y2 = O.linear {weight = w, bias = SOME b} x2d
      val y3 = O.linear {weight = w, bias = NONE} x3d
      val yEmpty = O.linear {weight = w, bias = SOME b} xEmpty

      val y1F32 = O.linear {weight = T.cast D.f32 w, bias = SOME (T.cast D.f32 b)} (T.cast D.f32 x2d)
      val y1F16 = O.linear {weight = T.cast D.f16 w, bias = SOME (T.cast D.f16 b)} (T.cast D.f16 x2d)

      (* Embedding *)
      val embW = T.fromList D.f64 ([4, 3], [
        1.0, 2.0, 3.0,
        4.0, 5.0, 6.0,
        7.0, 8.0, 9.0,
        10.0, 11.0, 12.0
      ])
      val idx = T.fromList D.i64 ([2, 2], List.map Int64.fromInt [0, 2, 3, 0])
      val embOut = O.embedding {paddingIdx = SOME 0} (embW, idx)
      val embNegPad = O.embedding {paddingIdx = SOME ~1} (embW, idx)
      val embEmpty = O.embedding {paddingIdx = SOME 0} (embW, T.zeros D.i64 [0])
      val embF32 = O.embedding {paddingIdx = SOME 1} (T.cast D.f32 embW, idx)
    in
      check ("NnOps.linear 1D/2D/3D/empty shapes & values",
        vecApprox64 (1.0e~12, y1, T.fromList D.f64 ([3], [0.5, ~3.5, ~1.0]))
        andalso vecApprox64 (1.0e~12, y2, T.fromList D.f64 ([2, 3], [0.5, ~3.5, ~1.0, 9.0, 0.5, 14.0]))
        andalso vecApprox64 (1.0e~12, y3, T.fromList D.f64 ([1, 2, 3], [0.0, ~2.5, ~3.0, 8.5, 1.5, 12.0]))
        andalso T.shape yEmpty = [0, 3]);
      check ("NnOps.linear F32 & F16 parity",
        D.id (T.dtype y1F32) = D.F32
        andalso D.id (T.dtype y1F16) = D.F16
        andalso vecApprox64 (1.0e~5, T.cast D.f64 y1F32, y2)
        andalso vecApprox64 (2.0e~2, T.cast D.f64 y1F16, y2));
      check ("NnOps.embedding paddingIdx positive, negative, empty & F32",
        vecApprox64 (1.0e~12, embOut, T.fromList D.f64 ([2, 2, 3], [
          0.0, 0.0, 0.0,  7.0, 8.0, 9.0,
          10.0, 11.0, 12.0,  0.0, 0.0, 0.0
        ]))
        andalso vecApprox64 (1.0e~12, embNegPad, T.fromList D.f64 ([2, 2, 3], [
          1.0, 2.0, 3.0,  7.0, 8.0, 9.0,
          0.0, 0.0, 0.0,  1.0, 2.0, 3.0
        ]))
        andalso T.shape embEmpty = [0, 3]
        andalso D.id (T.dtype embF32) = D.F32
        andalso vecApprox64 (1.0e~6, T.cast D.f64 embF32,
          T.fromList D.f64 ([2, 2, 3], [
            1.0, 2.0, 3.0,  7.0, 8.0, 9.0,
            10.0, 11.0, 12.0,  1.0, 2.0, 3.0
          ])));
      Expect.raises ("linear scalar input raises ShapeMismatch",
        isErr E.ShapeMismatch, fn () => ignore (O.linear {weight = w, bias = NONE} (T.scalar D.f64 1.0)));
      Expect.raises ("linear bad trailing dim raises ShapeMismatch",
        isErr E.ShapeMismatch, fn () => ignore (O.linear {weight = w, bias = NONE} (T.zeros D.f64 [2, 5])));
      Expect.raises ("linear bad bias shape raises ShapeMismatch",
        isErr E.ShapeMismatch, fn () => ignore (O.linear {weight = w, bias = SOME (T.zeros D.f64 [2])} x2d));
      Expect.raises ("embedding OOB index raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (O.embedding {paddingIdx = NONE} (embW, T.fromList D.i64 ([1], [Int64.fromInt 9]))));
      Expect.raises ("embedding invalid paddingIdx raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (O.embedding {paddingIdx = SOME 9} (embW, idx)))
    end

  fun testConv1dAndConv2d () =
    let
      val x1 = T.tabulate D.f64 ([2, 4, 7], fn [n, c, l] =>
        Real.fromInt (n * 5 + c * 3 - l) * 0.15 | _ => 0.0)
      val w1 = T.tabulate D.f64 ([4, 2, 3], fn [oC, iC, k] =>
        Real.fromInt (oC * 3 + iC - k + 1) * 0.15 | _ => 0.0)
      val b1 = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])
      val y1 = O.conv1d {stride = 2, padding = 1, dilation = 2, groups = 2} (x1, w1, SOME b1)
      val ref1 = A.primal (A.noGrad (fn () =>
        Conv.conv1dFn {stride = 2, padding = 1, dilation = 2, groups = 2}
          {input = A.const x1, weight = A.const w1, bias = SOME (A.const b1)}))

      (* Unbatched Conv1d & Conv2d *)
      val x1u = T.slice (x1, [T.Idx 0, T.All, T.All])
      val y1u = O.conv1d {stride = 2, padding = 1, dilation = 2, groups = 2} (x1u, w1, SOME b1)

      val x2 = T.tabulate D.f64 ([1, 2, 5, 5], fn [_, c, h, w] =>
        Real.fromInt (c * 7 + h * 3 - w) * 0.12 | _ => 0.0)
      val w2 = T.tabulate D.f64 ([4, 1, 2, 3], fn [oC, _, kh, kw] =>
        Real.fromInt (oC * 3 + kh - kw + 1) * 0.15 | _ => 0.0)
      val b2 = T.fromList D.f64 ([4], [0.2, ~0.1, 0.05, 0.3])
      val y2 = O.conv2d {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2} (x2, w2, SOME b2)
      val ref2 = A.primal (A.noGrad (fn () =>
        Conv.conv2dFn {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2}
          {input = A.const x2, weight = A.const w2, bias = SOME (A.const b2)}))
      val y2F32 = O.conv2d {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2}
                    (T.cast D.f32 x2, T.cast D.f32 w2, SOME (T.cast D.f32 b2))

      (* Backend conv2dForward hook returning SOME override *)
      val hookCalls = ref 0
      val customOut = T.full D.f64 ([1, 4, 5, 3], 42.0)
      val mockBk : B.backend = {
        name = "ops-conv2d-override",
        conv2dForward = fn {bias, ...} =>
          (hookCalls := !hookCalls + 1;
           if Option.isSome bias then SOME (DynTensor.pack customOut) else NONE),
        sdpaForward = fn _ => NONE,
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val y2Hook = B.withBackend mockBk (fn () =>
        O.conv2d {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2} (x2, w2, SOME b2))
    in
      check ("NnOps.conv1d batched & unbatched parity",
        vecApprox64 (1.0e~12, y1, ref1)
        andalso vecApprox64 (1.0e~12, y1u, T.slice (y1, [T.Idx 0, T.All, T.All])));
      check ("NnOps.conv2d F64 & F32 parity",
        vecApprox64 (1.0e~12, y2, ref2)
        andalso D.id (T.dtype y2F32) = D.F32
        andalso vecApprox64 (1.0e~5, T.cast D.f64 y2F32, ref2));
      check ("NnOps.conv2d dispatches through NnBackend #conv2dForward",
        !hookCalls = 1 andalso vecApprox64 (1.0e~12, y2Hook, customOut));
      Expect.raises ("conv1d stride<=0 raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (O.conv1d {stride = 0, padding = 0, dilation = 1, groups = 1} (x1, w1, NONE)));
      Expect.raises ("conv2d channel mismatch raises ShapeMismatch",
        isErr E.ShapeMismatch,
        fn () => ignore (O.conv2d {stride = (1, 1), padding = (0, 0), dilation = (1, 1), groups = 1} (x2, w2, NONE)))
    end

  fun testNorms () =
    let
      val xLn = T.tabulate D.f64 ([2, 3, 4], fn [n, s, d] =>
        Real.fromInt (n * 5 + s * 3 - d) * 0.2 | _ => 0.0)
      val w4 = T.fromList D.f64 ([4], [0.9, 1.2, 0.7, 1.1])
      val b4 = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])

      val yLn = O.layerNorm {eps = 1.0e~5, weight = SOME w4, bias = SOME b4} xLn
      val refLn = A.primal (A.noGrad (fn () =>
        Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5}
          {input = A.const xLn, weight = SOME (A.const w4), bias = SOME (A.const b4)}))
      val yLnNoAff = O.layerNorm {eps = 1.0e~5, weight = NONE, bias = NONE} xLn
      val refLnNoAff = A.primal (A.noGrad (fn () =>
        Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5}
          {input = A.const xLn, weight = NONE, bias = NONE}))
      val w2d = T.ones D.f64 [3, 4]
      val yLn2d = O.layerNorm {eps = 1.0e~5, weight = SOME w2d, bias = NONE} xLn
      val refLn2d = A.primal (A.noGrad (fn () =>
        Norm.layerNormFn {normalizedShape = [3, 4], eps = 1.0e~5}
          {input = A.const xLn, weight = SOME (A.const w2d), bias = NONE}))

      val yRms = O.rmsNorm {eps = 1.0e~5, weight = SOME w4} xLn
      val refRms = A.primal (A.noGrad (fn () =>
        Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 0.0}
          {input = A.const xLn, weight = SOME (A.const w4)}))
      val yRmsF32 = O.rmsNorm {eps = 1.0e~5, weight = SOME (T.cast D.f32 w4)} (T.cast D.f32 xLn)

      val xGn = T.tabulate D.f64 ([3, 4, 2, 2], fn [n, c, h, w] =>
        Real.fromInt (n * 7 + c * 3 + h * 2 - w) * 0.25 | _ => 0.0)
      val yGn = O.groupNorm {numGroups = 2, eps = 1.0e~5, weight = SOME w4, bias = SOME b4} xGn
      val refGn = A.primal (A.noGrad (fn () =>
        Norm.groupNormFn {numGroups = 2, eps = 1.0e~5}
          {input = A.const xGn, weight = SOME (A.const w4), bias = SOME (A.const b4)}))

      (* Overflow-safe LayerNorm & RMSNorm at scale = 1e200 *)
      val xHuge = T.fromList D.f64 ([1, 4], [1.0e200, 2.0e200, 3.0e200, 4.0e200])
      val yLnHuge = O.layerNorm {eps = 1.0e~5, weight = NONE, bias = NONE} xHuge
      val yRmsHuge = O.rmsNorm {eps = 1.0e~5, weight = NONE} xHuge
      val expLnHuge = T.fromList D.f64 ([1, 4], [
        ~1.5 / Math.sqrt 1.25, ~0.5 / Math.sqrt 1.25,
         0.5 / Math.sqrt 1.25,  1.5 / Math.sqrt 1.25
      ])
      val expRmsHuge = T.fromList D.f64 ([1, 4], [
        1.0 / Math.sqrt 7.5, 2.0 / Math.sqrt 7.5,
        3.0 / Math.sqrt 7.5, 4.0 / Math.sqrt 7.5
      ])
    in
      check ("NnOps.layerNorm & rmsNorm overflow-safe at 1e200",
        vecApprox64 (1.0e~12, yLnHuge, expLnHuge)
        andalso vecApprox64 (1.0e~12, yRmsHuge, expRmsHuge));
      check ("NnOps.layerNorm 1D, no-affine & 2D weight parity",
        vecApprox64 (1.0e~12, yLn, refLn)
        andalso vecApprox64 (1.0e~12, yLnNoAff, refLnNoAff)
        andalso vecApprox64 (1.0e~12, yLn2d, refLn2d));
      check ("NnOps.rmsNorm F64 & F32 parity",
        vecApprox64 (1.0e~12, yRms, refRms)
        andalso D.id (T.dtype yRmsF32) = D.F32
        andalso vecApprox64 (1.0e~5, T.cast D.f64 yRmsF32, refRms));
      check ("NnOps.groupNorm parity",
        vecApprox64 (1.0e~12, yGn, refGn));
      Expect.raises ("layerNorm eps<=0 raises InvalidArgument",
        isErr E.InvalidArgument, fn () => ignore (O.layerNorm {eps = 0.0, weight = NONE, bias = NONE} xLn));
      Expect.raises ("layerNorm bad weight shape raises ShapeMismatch",
        isErr E.ShapeMismatch, fn () => ignore (O.layerNorm {eps = 1.0e~5, weight = SOME (T.ones D.f64 [5]), bias = NONE} xLn));
      Expect.raises ("groupNorm non-divisible channels raises ShapeMismatch",
        isErr E.ShapeMismatch, fn () => ignore (O.groupNorm {numGroups = 3, eps = 1.0e~5, weight = NONE, bias = NONE} xGn))
    end

  fun testPositionalAndSdpa () =
    let
      val xRope = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] =>
        Real.fromInt (h * 7 + s * 3 - d) * 0.15 | _ => 0.0)
      val rcInter = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                                   layout = Att.Interleaved, scaling = Att.Standard}
      val rcSplit = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
                                   layout = Att.SplitHalf, scaling = Att.Standard}

      val yInter = O.rotaryEmbedding {theta = 10000.0, positionOffset = 2, interleaved = true} xRope
      val refInter = A.primal (Att.applyRope {cache = rcInter, posOffset = 2, seqAxis = NONE} (A.const xRope))
      val ySplit = O.rotaryEmbedding {theta = 10000.0, positionOffset = 1, interleaved = false} xRope
      val refSplit = A.primal (Att.applyRope {cache = rcSplit, posOffset = 1, seqAxis = NONE} (A.const xRope))

      val sinEmb = O.sinusoidalPosEmb {maxLen = 6, dim = 4, dtype = D.f64}
      val sinRef = Att.sinusoidalPosEnc D.f64 {maxLen = 6, dModel = 4}
      val sinF32 = O.sinusoidalPosEmb {maxLen = 4, dim = 8, dtype = D.f32}

      (* SDPA with GQA + causal + mask + NnBackend hook *)
      val q = T.tabulate D.f64 ([2, 4, 4, 4], fn [b, h, s, d] =>
        Real.fromInt ((b * 13 + h * 7 + s * 5 - d * 3) mod 11 - 5) * 0.15 | _ => 0.0)
      val k = T.tabulate D.f64 ([2, 2, 5, 4], fn [b, h, s, d] =>
        Real.fromInt ((b * 11 + h * 5 + s * 3 - d * 2) mod 9 - 4) * 0.15 | _ => 0.0)
      val v = T.tabulate D.f64 ([2, 2, 5, 3], fn [b, h, s, d] =>
        Real.fromInt ((b * 7 + h * 3 + s * 2 + d) mod 7 - 3) * 0.2 | _ => 0.0)
      val mask = T.tabulate D.f64 ([1, 1, 4, 5], fn [_, _, i, j] =>
        if j > i + 1 then ~1.0e9 else 0.0 | _ => 0.0)

      val ySdpa = O.scaledDotProductAttention {scale = NONE, mask = SOME mask, causal = true} (q, k, v)
      val refSdpa = A.primal (A.noGrad (fn () =>
        Att.sdpaNaive {scale = NONE, causal = true, slidingWindow = NONE}
          {q = A.const q, k = A.const k, v = A.const v, mask = SOME mask}))
      val ySdpaF32 = O.scaledDotProductAttention {scale = NONE, mask = NONE, causal = false}
                     (T.cast D.f32 q, T.cast D.f32 k, T.cast D.f32 v)
      val refSdpaF32 = A.primal (A.noGrad (fn () =>
        Att.sdpaNaive {scale = NONE, causal = false, slidingWindow = NONE}
          {q = A.const q, k = A.const k, v = A.const v, mask = NONE}))

      val sdpaHookCalls = ref 0
      val customSdpaOut = T.full D.f64 ([2, 4, 4, 3], 7.5)
      val customLse = T.zeros D.f64 [2, 4, 4]
      val sdpaHook : B.backend = {
        name = "ops-sdpa-override",
        conv2dForward = fn _ => NONE,
        sdpaForward = fn _ => (sdpaHookCalls := !sdpaHookCalls + 1;
                               SOME (DynTensor.pack customSdpaOut, DynTensor.pack customLse)),
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val ySdpaHook = B.withBackend sdpaHook (fn () =>
        O.scaledDotProductAttention {scale = NONE, mask = NONE, causal = false} (q, k, v))

      (* SDPA all -inf row -> zeros; NaN mask -> propagates NaN *)
      val q1 = T.fromList D.f64 ([1, 1, 2, 2], [0.5, ~0.2, 0.3, 0.7])
      val k1 = T.fromList D.f64 ([1, 1, 2, 2], [0.4, 0.1, ~0.6, 0.2])
      val v1 = T.fromList D.f64 ([1, 1, 2, 2], [1.0, ~2.0, 0.5, 1.5])
      val infRowMask = T.fromList D.f64 ([1, 1, 2, 2], [0.0, 0.0, Real.negInf, Real.negInf])
      val nanMask = T.fromList D.f64 ([1, 1, 2, 2], [0.0, 0.0, 0.0 / 0.0, 0.0 / 0.0])
      val yInfRow = O.scaledDotProductAttention {scale = NONE, mask = SOME infRowMask, causal = false} (q1, k1, v1)
      val yNanRow = O.scaledDotProductAttention {scale = NONE, mask = SOME nanMask, causal = false} (q1, k1, v1)
    in
      check ("NnOps.SDPA all -inf row -> zeros & NaN mask propagates NaN",
        vecApprox64 (1.0e~12, T.slice (yInfRow, [T.Idx 0, T.Idx 0, T.Idx 1, T.All]), T.zeros D.f64 [2])
        andalso Real.isNan (T.get (yNanRow, [0, 0, 1, 0]))
        andalso Real.isNan (T.get (yNanRow, [0, 0, 1, 1])));
      check ("NnOps.rotaryEmbedding interleaved & split-half parity",
        vecApprox64 (1.0e~12, yInter, refInter)
        andalso vecApprox64 (1.0e~12, ySplit, refSplit));
      check ("NnOps.sinusoidalPosEmb F64 parity & F32 dtype",
        vecApprox64 (1.0e~12, sinEmb, sinRef)
        andalso D.id (T.dtype sinF32) = D.F32
        andalso T.shape sinF32 = [4, 8]);
      check ("NnOps.scaledDotProductAttention GQA+causal+mask F64 & F32 parity",
        vecApprox64 (1.0e~12, ySdpa, refSdpa)
        andalso D.id (T.dtype ySdpaF32) = D.F32
        andalso vecApprox64 (1.0e~5, T.cast D.f64 ySdpaF32, refSdpaF32));
      check ("NnOps.scaledDotProductAttention dispatches through NnBackend #sdpaForward",
        !sdpaHookCalls = 1 andalso vecApprox64 (1.0e~12, ySdpaHook, customSdpaOut));
      Expect.raises ("rotaryEmbedding odd headDim raises ShapeMismatch",
        isErr E.ShapeMismatch,
        fn () => ignore (O.rotaryEmbedding {theta = 10000.0, positionOffset = 0, interleaved = false}
                           (T.zeros D.f64 [1, 2, 3])));
      Expect.raises ("sinusoidalPosEmb maxLen<=0 raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (O.sinusoidalPosEmb {maxLen = 0, dim = 4, dtype = D.f64}));
      Expect.raises ("sinusoidalPosEmb odd dim raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (O.sinusoidalPosEmb {maxLen = 4, dim = 3, dtype = D.f64}));
      Expect.raises ("SDPA mismatched headDim raises ShapeMismatch",
        isErr E.ShapeMismatch,
        fn () => ignore (O.scaledDotProductAttention {scale = NONE, mask = NONE, causal = false}
                           (T.zeros D.f64 [1, 2, 3, 4], T.zeros D.f64 [1, 2, 3, 5], T.zeros D.f64 [1, 2, 3, 4])))
    end

  val tests =
    Test.describe "nn/ops"
      [Test.it "activations-and-dtypes" testActivationsAndDtypes,
       Test.it "linear-and-embedding" testLinearAndEmbedding,
       Test.it "conv1d-and-conv2d" testConv1dAndConv2d,
       Test.it "layerNorm-rmsNorm-groupNorm" testNorms,
       Test.it "rotaryEmbedding-sinusoidal-sdpa" testPositionalAndSdpa]
end

structure NnOpsTestsMain =
  Main (struct val name = "nn/ops" val tests = NnOpsTests.tests end)
val () = NnOpsTestsMain.main ()
