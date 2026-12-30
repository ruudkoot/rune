(* libraries: test/unit random pretty tensor autograd nn *)
(* Black-box GradCheck & acceptance tests for NnActivation (all 21 activations),
   NnLayer (linear, bilinear, embedding w/ paddingIdx, dropout/2d, combinators,
   checkpointed, summary), NnConv (conv1d/2d/3d, convTranspose1d/2d, pools,
   upsample), and NnNorm (batchNorm1d/2d Train vs Eval, layerNorm, rmsNorm,
   groupNorm, instanceNorm). *)
structure NnLayersConvNormTests =
struct
  structure Act = NnActivation
  structure L = NnLayer
  structure Conv = NnConv
  structure Norm = NnNorm
  structure C = NnContext
  structure PT = ParamTree
  structure B = NnBackend
  structure E = NnError
  structure A = Autograd
  structure GC = GradCheck
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun checkGrad64 (name : string, f : A.f64 list -> A.f64, xs : T.f64 list) : unit =
    let
      val res = GC.check GC.defaultOpts f xs
    in
      check (name ^ " GradCheck",
        #ok res andalso #maxAbsErr res <= 1.0e~7)
    end

  fun testAllActivations () =
    let
      (* Inputs chosen away from piecewise kinks (0, 6, -3, 3) *)
      val x = T.fromList D.f64 ([2, 4], [0.4, ~0.7, 1.2, ~1.5, 0.9, ~0.3, 1.8, ~0.9])
      val w = T.fromList D.f64 ([2, 4], [0.3, ~0.6, 0.8, 0.5, ~0.4, 0.7, ~0.2, 1.1])
      val xHalf = T.fromList D.f64 ([2, 2], [0.5, ~0.4, 1.1, ~0.8])
      val wHalf = T.fromList D.f64 ([2, 2], [0.7, ~0.5, 0.3, 0.9])
      val pW = T.fromList D.f64 ([4], [0.25, 0.1, 0.4, ~0.15])
      fun weighted wT v = A.sum {axes = NONE, keepdims = false} (A.mul (v, A.const wT))
      val actCases = [
        ("relu", Act.relu),
        ("relu6", Act.relu6),
        ("leakyRelu", Act.leakyRelu {negativeSlope = 0.1}),
        ("elu", Act.elu {alpha = 1.1}),
        ("selu", Act.selu),
        ("geluExact", Act.geluExact),
        ("geluTanh", Act.geluTanh),
        ("gelu", Act.gelu),
        ("silu", Act.silu),
        ("sigmoid", Act.sigmoid),
        ("hardsigmoid", Act.hardsigmoid),
        ("hardswish", Act.hardswish),
        ("tanh", Act.tanh),
        ("softplus", Act.softplus),
        ("softplusWith", Act.softplusWith {beta = 1.5, threshold = 10.0}),
        ("mish", Act.mish),
        ("softmax", Act.softmax {axis = 1}),
        ("logSoftmax", Act.logSoftmax {axis = 1})
      ]
      val () = List.app (fn (name, actFn) =>
        checkGrad64 ("Act." ^ name, fn [vx] => weighted w (actFn vx) | _ => raise Fail "arity", [x]))
        actCases

      val g0 = Random.fromSeed 0wx42424242
      val stMod = Act.stateless Act.mish
      val (pSt, (), g1) = #init stMod D.f64 g0
      val prMod = Act.preluModule {numParameters = 4, init = 0.25}
      val (pPr, (), _) = #init prMod D.f64 g1

      (* Extreme +/-1000, +/-1e160, +/-inf backward stability (no 0*inf=NaN) + NaN propagation *)
      val xExtreme = T.fromList D.f64 ([4], [~1000.0, ~1.0e160, 1000.0, 1.0e160])
      val xInfs = T.fromList D.f64 ([2], [Real.negInf, Real.posInf])
      val xNan = T.fromList D.f64 ([2], [0.0 / 0.0, 1.0])
      fun checkExtremeAct (name, actFn) =
        let
          val (y1, g1) = A.valueAndGrad (fn vx => A.sum {axes = NONE, keepdims = false} (actFn vx)) xExtreme
          val gInf = A.grad (fn vx => A.sum {axes = NONE, keepdims = false} (actFn vx)) xInfs
          val gNan = A.grad (fn vx => A.sum {axes = NONE, keepdims = false} (actFn vx)) xNan
        in
          check ("Act." ^ name ^ " extreme/inf/NaN stability",
            Real.isFinite (T.item y1)
            andalso List.all Real.isFinite (T.toList g1)
            andalso List.all Real.isFinite (T.toList gInf)
            andalso Real.isNan (T.get (gNan, [0]))
            andalso Real.isFinite (T.get (gNan, [1])))
        end
      val () = List.app checkExtremeAct [
        ("geluExact", Act.geluExact),
        ("geluTanh", Act.geluTanh),
        ("silu", Act.silu),
        ("mish", Act.mish),
        ("elu", Act.elu {alpha = 1.0}),
        ("leakyRelu", Act.leakyRelu {negativeSlope = 0.0}),
        ("hardsigmoid", Act.hardsigmoid),
        ("hardswish", Act.hardswish),
        ("softplusWith", Act.softplusWith {beta = 1.0, threshold = 20.0})
      ]
      (* Higher-order grad of elu & geluTanh at x = 1000.0 (double-where prevents 0*inf=NaN) *)
      val xHi = T.fromList D.f64 ([2], [~1000.0, 1000.0])
      val d2Elu = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.gradWithGraph (fn z => A.sum {axes = NONE, keepdims = false} (Act.elu {alpha = 1.0} z)) vx)) xHi
      val d2GeluTanh = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false}
          (A.gradWithGraph (fn z => A.sum {axes = NONE, keepdims = false} (Act.geluTanh z)) vx)) xHi
    in
      check ("Act.elu & geluTanh 2nd derivative finite at +/-1000",
        vecApprox (1.0e~12, d2Elu, T.zeros D.f64 [2])
        andalso vecApprox (1.0e~12, d2GeluTanh, T.zeros D.f64 [2]));
      checkGrad64 ("Act.prelu",
        fn [vx, vw] => weighted w (Act.prelu {weight = vw, input = vx}) | _ => raise Fail "arity",
        [x, pW]);
      checkGrad64 ("Act.swiglu",
        fn [vx] => weighted wHalf (Act.swiglu vx) | _ => raise Fail "arity",
        [x]);
      checkGrad64 ("Act.geglu",
        fn [vx] => weighted wHalf (Act.geglu vx) | _ => raise Fail "arity",
        [x]);
      check ("Act.stateless & preluModule",
        PT.isEmpty pSt
        andalso PT.keys pPr = ["weight"]
        andalso T.shape (PT.lookup (pPr, "weight")) = [4])
    end

  fun testNnLayersAndCombinators () =
    let
      val g0 = Random.fromSeed 0wx1020304050607080
      val ctxTrain = C.train g0
      val ctxEval = C.eval g0

      (* Linear & Bilinear *)
      val lin = L.linear {inFeatures = 3, outFeatures = 2, bias = true}
      val (pLin, (), g1) = #init lin D.f64 g0
      val xLin = T.fromList D.f64 ([2, 3], [0.4, ~0.5, 0.8, ~0.2, 0.7, ~0.6])
      val wOut2 = T.fromList D.f64 ([2, 2], [0.5, ~0.3, 0.9, 0.4])

      val bil = L.bilinear {in1Features = 3, in2Features = 2, outFeatures = 2, bias = true}
      val (pBil, g2) = #init bil D.f64 g1
      val xB1 = T.fromList D.f64 ([2, 3], [0.3, ~0.4, 0.6, 0.8, ~0.1, 0.2])
      val xB2 = T.fromList D.f64 ([2, 2], [0.5, ~0.2, ~0.6, 0.7])

      (* Embedding with paddingIdx = SOME 0 *)
      val emb = L.embedding {numEmbeddings = 4, embeddingDim = 3, paddingIdx = SOME 0}
      val (pEmb, g3) = #init emb D.f64 g2
      val embIdx = T.fromList D.i64 ([2, 2], List.map Int64.fromInt [0, 2, 1, 2])
      val embW = PT.lookup (pEmb, "weight")
      val wEmbOut = T.tabulate D.f64 ([2, 2, 3], fn [i, j, k] =>
        Real.fromInt (i * 5 + j * 3 - k + 1) * 0.2 | _ => 0.0)
      val gEmb = A.grad (fn vw =>
        A.sum {axes = NONE, keepdims = false}
          (A.mul (L.embeddingLookup {paddingIdx = SOME 0} (vw, embIdx), A.const wEmbOut))) embW

      (* Dropout & Dropout2d Train vs Eval *)
      val xDrop = T.fromList D.f64 ([2, 2, 2, 2], List.tabulate (16, fn i => Real.fromInt (i + 1) * 0.25))
      val (yDropEval, _) = L.dropoutFn 0.5 (ctxEval, A.const xDrop)
      val (yDropTrain, _) = L.dropoutFn 0.5 (ctxTrain, A.const xDrop)
      val (yD2dTrain, _) = L.dropout2dFn 0.5 (ctxTrain, A.const xDrop)
      val gDropEval = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false} (#1 (L.dropoutFn 0.5 (ctxEval, vx)))) xDrop

      (* Combinators: sequential, pair, liftUnit, sequentialState, residual, parallelAdd, parallelConcat, checkpointed *)
      val seqNet = L.sequential [
        L.linear {inFeatures = 3, outFeatures = 4, bias = true},
        Act.stateless Act.gelu,
        L.residual (L.linear {inFeatures = 4, outFeatures = 4, bias = true}),
        L.checkpointed (L.linear {inFeatures = 4, outFeatures = 4, bias = true}),
        L.dropout 0.25
      ]
      val (pSeq, (), g4) = #init seqNet D.f64 g3
      val parAddMod = L.parallelAdd (L.identity, L.lambda (fn v => A.scale (0.5, v)))
      val (pParAdd, ((), ()), _) = #init parAddMod D.f64 g4

      (* Checkpointed dropout PRNG replay parity:
         forward (noGrad) matches valueAndGrad forward & deterministic layer matches uncheckpointed *)
      val dropMod = L.dropout 0.4
      val dropCkpt = L.checkpointed dropMod
      val yDropNoGrad = A.noGrad (fn () =>
        A.primal (#1 (#apply dropCkpt (PT.constVarTree PT.empty, (), ctxTrain, A.const xLin))))
      val (yDr2, gsDr2) = A.valueAndGrad (fn vx =>
        A.sum {axes = NONE, keepdims = false} (#1 (#apply dropCkpt (PT.constVarTree PT.empty, (), ctxTrain, vx)))) xLin
      val linCkpt = L.checkpointed lin
      val (yLinPlain, gLinPlain) = PT.valueAndGradTree (fn vt =>
        A.sum {axes = NONE, keepdims = false} (#1 (#apply lin (vt, (), ctxEval, A.const xLin)))) pLin
      val (yLinCkpt, gLinCkpt) = PT.valueAndGradTree (fn vt =>
        A.sum {axes = NONE, keepdims = false} (#1 (#apply linCkpt (vt, (), ctxEval, A.const xLin)))) pLin

      (* pair + liftUnit + sequentialState + parallelConcat + flatten *)
      val stMod = L.sequentialState [
        L.liftUnit (L.linear {inFeatures = 3, outFeatures = 3, bias = true}),
        Norm.batchNorm1d {numFeatures = 3, eps = 1.0e~5, momentum = 0.1, affine = true}
      ]
      val (pStMod, st0, g5) = #init stMod D.f64 g4
      val pairMod = L.pair (L.linear {inFeatures = 3, outFeatures = 3, bias = true},
                            Norm.batchNorm1d {numFeatures = 3, eps = 1.0e~5, momentum = 0.1, affine = true})
      val (pPair, ((), bnSt0), _) = #init pairMod D.f64 g5
      val catMod = L.parallelConcat 1 (L.linear {inFeatures = 3, outFeatures = 2, bias = false},
                                       L.linear {inFeatures = 3, outFeatures = 3, bias = false})
      val (pCat, ((), ()), _) = #init catMod D.f64 g0
      val flatV = L.flattenFn {startAxis = 1, endAxis = 2} (A.const (T.zeros D.f64 [2, 3, 4]))
      val sumDoc = Pretty.layout 80 (L.summary pSeq)
    in
      checkGrad64 ("Layer.linear",
        fn [vx, vw, vb] =>
          A.sum {axes = NONE, keepdims = false}
            (A.mul (A.add (A.matmul (vx, A.transpose2d vw), vb), A.const wOut2))
         | _ => raise Fail "arity",
        [xLin, PT.lookup (pLin, "weight"), PT.lookup (pLin, "bias")]);
      let
        val (lossLin, gLinTree) = PT.valueAndGradTree (fn vt =>
          let val (y, (), _) = #apply lin (vt, (), ctxEval, A.const xLin)
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, A.const wOut2)) end) pLin
        val resLin = GC.check GC.defaultOpts (fn [vx] =>
          let val (y, (), _) = #apply lin (PT.constVarTree pLin, (), ctxEval, vx)
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, A.const wOut2)) end
          | _ => raise Fail "arity") [xLin]
      in
        check ("Layer.linear valueAndGradTree & input GradCheck",
          Real.isFinite (T.item lossLin)
          andalso PT.keys gLinTree = ["bias", "weight"]
          andalso #ok resLin andalso #maxAbsErr resLin <= 1.0e~7)
      end;
      checkGrad64 ("Layer.bilinearApply",
        fn [vx1, vx2] =>
          A.sum {axes = NONE, keepdims = false}
            (A.mul (L.bilinearApply (PT.constVarTree pBil, vx1, vx2), A.const wOut2))
         | _ => raise Fail "arity",
        [xB1, xB2]);
      check ("Layer.embedding paddingIdx=0 zeros row 0 & keeps row 1,2",
        T.shape embW = [4, 3]
        andalso vecApprox (1.0e~12, T.slice (gEmb, [T.Idx 0]), T.zeros D.f64 [3])
        andalso not (vecApprox (1.0e~6, T.slice (gEmb, [T.Idx 2]), T.zeros D.f64 [3])));
      check ("Layer.dropout & dropout2d Eval vs Train",
        vecApprox (1.0e~14, A.primal yDropEval, xDrop)
        andalso vecApprox (1.0e~14, gDropEval, T.ones D.f64 [2, 2, 2, 2])
        andalso List.exists (fn v => Real.== (v, 0.0)) (T.toList (A.primal yDropTrain))
        andalso List.exists (fn v => Real.== (v, 0.0)) (T.toList (A.primal yD2dTrain)));
      (* Dropout p=1.0 & p=0.0 edge cases including +/-inf inputs (no 0*inf=NaN) *)
      let
        val xInfDrop = T.fromList D.f64 ([1, 2, 2, 2], [
          Real.posInf, Real.negInf, 1.0, ~2.0,
          Real.negInf, Real.posInf, 3.0, ~4.0
        ])
        val (yDrop1, gDrop1) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false} (#1 (L.dropoutFn 1.0 (ctxTrain, vx)))) xInfDrop
        val (yDrop2d1, gDrop2d1) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false} (#1 (L.dropout2dFn 1.0 (ctxTrain, vx)))) xInfDrop
        val (yDrop0, _) = L.dropoutFn 0.0 (ctxTrain, A.const xDrop)
      in
        check ("Layer.dropout p=1.0 on +/-inf gives exact 0 and 0 grad; p=0.0 is identity",
          approx (1.0e~14, T.item yDrop1, 0.0)
          andalso vecApprox (1.0e~14, gDrop1, T.zeros D.f64 [1, 2, 2, 2])
          andalso approx (1.0e~14, T.item yDrop2d1, 0.0)
          andalso vecApprox (1.0e~14, gDrop2d1, T.zeros D.f64 [1, 2, 2, 2])
          andalso vecApprox (1.0e~14, A.primal yDrop0, xDrop))
      end;
      check ("Layer.checkpointed deterministic parity & dropout PRNG replay",
        vecApprox (1.0e~14, yDropNoGrad, xLin) = false
        andalso List.length (T.toList gsDr2) = 6
        andalso approx (1.0e~14, T.item yLinPlain, T.item yLinCkpt)
        andalso vecApprox (1.0e~14, PT.lookup (gLinPlain, "weight"), PT.lookup (gLinCkpt, "weight"))
        andalso vecApprox (1.0e~14, PT.lookup (gLinPlain, "bias"), PT.lookup (gLinCkpt, "bias"))
        andalso approx (1.0e~14, T.item yDr2,
                  T.item (T.sum {axes = NONE, keepdims = false} yDropNoGrad)));
      let
        val (ySeq, gSeq) = PT.valueAndGradTree (fn vt =>
          let val (y, (), _) = #apply seqNet (vt, (), ctxEval, A.const xLin)
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, y)) end) pSeq
        val (ySt, _, _) = #apply stMod (PT.constVarTree pStMod, st0, ctxTrain, A.const xLin)
        val (yPr, ((), bnSt1), _) = #apply pairMod (PT.constVarTree pPair, ((), bnSt0), ctxTrain, A.const xLin)
        val (yPar, ((), ()), _) = #apply parAddMod (PT.constVarTree pParAdd, ((), ()), ctxEval, A.const xLin)
        val (yCat, ((), ()), _) = #apply catMod (PT.constVarTree pCat, ((), ()), ctxEval, A.const xLin)
      in
        check ("Layer combinators (sequential/pair/sequentialState/parallelAdd/parallelConcat/flatten/summary)",
          Real.isFinite (T.item ySeq)
          andalso PT.size gSeq = PT.size pSeq
          andalso A.shape ySt = [2, 3]
          andalso A.shape yPr = [2, 3]
          andalso vecApprox (1.0e~14, A.primal yPar, T.mul (T.scalar D.f64 1.5, xLin))
          andalso PT.keys bnSt1 = ["num_batches_tracked", "running_mean", "running_var"]
          andalso A.shape yCat = [2, 5]
          andalso A.shape flatV = [2, 12]
          andalso not (null sumDoc))
      end
    end

  fun testNnConvolutionsAndPools () =
    let
      (* Conv1d with groups=2, dilation=2 *)
      val x1 = T.tabulate D.f64 ([2, 4, 7], fn [n, c, l] =>
        Real.fromInt (n * 5 + c * 3 - l) * 0.15 | _ => 0.0)
      val w1 = T.tabulate D.f64 ([4, 2, 3], fn [oC, iC, k] =>
        Real.fromInt (oC * 3 + iC - k + 1) * 0.15 | _ => 0.0)
      val b1 = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])

      (* Conv2d with groups=2, dilation=(2, 1), padding=(1, 1), stride=(1, 2) *)
      val x2 = T.tabulate D.f64 ([1, 2, 5, 5], fn [_, c, h, w] =>
        Real.fromInt (c * 7 + h * 3 - w) * 0.12 | _ => 0.0)
      val w2 = T.tabulate D.f64 ([4, 1, 2, 3], fn [oC, _, kh, kw] =>
        Real.fromInt (oC * 3 + kh - kw + 1) * 0.15 | _ => 0.0)
      val b2 = T.fromList D.f64 ([4], [0.2, ~0.1, 0.05, 0.3])

      (* Conv3d *)
      val x3 = T.tabulate D.f64 ([1, 2, 3, 3, 4], fn [_, c, d, h, w] =>
        Real.fromInt (c * 5 + d * 3 + h - w) * 0.1 | _ => 0.0)
      val w3 = T.tabulate D.f64 ([2, 2, 2, 2, 2], fn [oC, iC, kd, kh, kw] =>
        Real.fromInt (oC * 3 + iC + kd - kh + kw) * 0.1 | _ => 0.0)
      val b3 = T.fromList D.f64 ([2], [0.15, ~0.25])

      (* ConvTranspose1d & ConvTranspose2d *)
      val ct1X = T.tabulate D.f64 ([1, 2, 4], fn [_, c, l] => Real.fromInt (c * 3 + l + 1) * 0.2 | _ => 0.0)
      val ct1W = T.tabulate D.f64 ([2, 3, 3], fn [iC, oC, k] => Real.fromInt (iC * 2 + oC - k) * 0.15 | _ => 0.0)
      val ct1B = T.fromList D.f64 ([3], [0.1, ~0.1, 0.2])

      val ct2X = T.tabulate D.f64 ([1, 2, 3, 3], fn [_, c, h, w] => Real.fromInt (c * 5 + h - w) * 0.15 | _ => 0.0)
      val ct2W = T.tabulate D.f64 ([2, 2, 2, 2], fn [iC, oC, kh, kw] => Real.fromInt (iC + oC + kh - kw) * 0.15 | _ => 0.0)
      val ct2B = T.fromList D.f64 ([2], [0.2, ~0.3])

      (* Distinct pool inputs so maxPool argmax does not jump under eps = 1e-6 *)
      val p1X = T.tabulate D.f64 ([1, 2, 6], fn [_, c, l] =>
        Real.fromInt (c * 13 + l * 3) * 0.2 | _ => 0.0)
      val p2X = T.tabulate D.f64 ([1, 2, 4, 5], fn [_, c, h, w] =>
        Real.fromInt (c * 29 + h * 11 + w * 2) * 0.15 | _ => 0.0)

      fun sqLoss v = A.scale (0.05, A.sum {axes = NONE, keepdims = false} (A.mul (v, v)))
      fun wtLoss v =
        let
          val w = A.const (T.tabulate D.f64 (A.shape v, fn idx =>
            Real.fromInt (List.foldl (fn (i, acc) => acc * 3 + i) 1 idx) * 0.002))
        in
          A.sum {axes = NONE, keepdims = false} (A.mul (v, w))
        end

      (* Backend conv2dForward hook check *)
      val hookCalls = ref 0
      val hookBk : B.backend = {
        name = "conv2d-hook",
        conv2dForward = fn _ => (hookCalls := !hookCalls + 1; NONE),
        sdpaForward = fn _ => NONE,
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val () = B.withBackend hookBk (fn () =>
        ignore (Conv.conv2dFn {stride = (1, 1), padding = (0, 0), dilation = (1, 1), groups = 1}
                              {input = A.const x2, weight = A.const (T.ones D.f64 [2, 2, 2, 2]), bias = NONE}))
    in
      check ("NnBackend conv2dForward hook consulted", !hookCalls = 1);
      checkGrad64 ("Conv.conv1dFn groups=2 dilation=2",
        fn [vx, vw, vb] => wtLoss (Conv.conv1dFn {stride = 2, padding = 1, dilation = 2, groups = 2}
                                                 {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity",
        [x1, w1, b1]);
      checkGrad64 ("Conv.conv2dFn groups=2 dilation=(2,1)",
        fn [vx, vw, vb] => wtLoss (Conv.conv2dFn {stride = (1, 2), padding = (1, 1), dilation = (2, 1), groups = 2}
                                                 {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity",
        [x2, w2, b2]);
      checkGrad64 ("Conv.conv3dFn",
        fn [vx, vw, vb] => wtLoss (Conv.conv3dFn {stride = (1, 1, 2), padding = (0, 1, 0), dilation = (1, 1, 1), groups = 1}
                                                 {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity",
        [x3, w3, b3]);
      checkGrad64 ("Conv.convTranspose1dFn outputPadding=1",
        fn [vx, vw, vb] => wtLoss (Conv.convTranspose1dFn {stride = 2, padding = 1, outputPadding = 1, dilation = 1, groups = 1}
                                                          {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity",
        [ct1X, ct1W, ct1B]);
      checkGrad64 ("Conv.convTranspose2dFn outputPadding=(1,0)",
        fn [vx, vw, vb] => wtLoss (Conv.convTranspose2dFn {stride = (2, 1), padding = (0, 1), outputPadding = (1, 0), dilation = (1, 1), groups = 1}
                                                          {input = vx, weight = vw, bias = SOME vb})
         | _ => raise Fail "arity",
        [ct2X, ct2W, ct2B]);
      checkGrad64 ("Conv.maxPool1d & maxPool2d",
        fn [vx1, vx2] =>
          A.add (wtLoss (Conv.maxPool1dFn {kernel = 2, stride = 2, padding = 0, dilation = 1, ceilMode = false} vx1),
                 wtLoss (Conv.maxPool2dFn {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = true} vx2))
         | _ => raise Fail "arity",
        [p1X, p2X]);
      checkGrad64 ("Conv.avgPool1d/2d & adaptiveAvgPool1d/2d",
        fn [vx1, vx2] =>
          let
            val a1 = Conv.avgPool1dFn {kernel = 3, stride = 1, padding = 1, ceilMode = false, countIncludePad = false} vx1
            val a2 = Conv.avgPool2dFn {kernel = (2, 2), stride = (1, 2), padding = (1, 0), ceilMode = true, countIncludePad = true} vx2
            val ad1 = Conv.adaptiveAvgPool1dFn {outputLen = 3} vx1
            val ad2 = Conv.adaptiveAvgPool2dFn {outputSize = (2, 3)} vx2
          in
            A.add (A.add (wtLoss a1, wtLoss a2), A.add (sqLoss ad1, sqLoss ad2))
          end
         | _ => raise Fail "arity",
        [p1X, p2X]);
      checkGrad64 ("Conv.upsampleNearest2d & upsampleBilinear2d",
        fn [vx2] =>
          let
            val uN = Conv.upsampleNearest2dFn {outputSize = (6, 8)} vx2
            val uB1 = Conv.upsampleBilinear2dFn {outputSize = (7, 7), alignCorners = true} vx2
            val uB0 = Conv.upsampleBilinear2dFn {outputSize = (6, 7), alignCorners = false} vx2
          in
            A.add (wtLoss uN, A.add (wtLoss uB1, wtLoss uB0))
          end
         | _ => raise Fail "arity",
        [p2X]);

      (* Exact PyTorch oracle regressions:
         1) avgPool1d/2d ceilMode=true + countIncludePad=true uses min(inLen + pad, start + k)
         2) upsampleBilinear2d alignCorners=false to 1x1 samples center (8.5), not corner (1.0)
         3) maxPool1d/2d NaN propagation, ties to first index, and kernel=1 padding>0 rejection *)
      let
        val xAvg1 = T.fromList D.f64 ([1, 1, 4], [1.0, 2.0, 3.0, 4.0])
        val yAvg1 = A.primal (Conv.avgPool1dFn {kernel = 3, stride = 2, padding = 1,
                                                ceilMode = true, countIncludePad = true} (A.const xAvg1))
        val xAvg2 = T.fromList D.f64 ([1, 1, 4, 4], List.tabulate (16, fn i => Real.fromInt (i + 1)))
        val yAvg2 = A.primal (Conv.avgPool2dFn {kernel = (3, 3), stride = (2, 2), padding = (1, 1),
                                                ceilMode = true, countIncludePad = true} (A.const xAvg2))
        val yBil1False = A.primal (Conv.upsampleBilinear2dFn {outputSize = (1, 1), alignCorners = false} (A.const xAvg2))
        val yBil1True = A.primal (Conv.upsampleBilinear2dFn {outputSize = (1, 1), alignCorners = true} (A.const xAvg2))
        val xMaxNan = T.fromList D.f64 ([1, 1, 4], [1.0, 0.0 / 0.0, 3.0, 2.0])
        val yMaxNan = A.primal (Conv.maxPool1dFn {kernel = 2, stride = 2, padding = 0, dilation = 1, ceilMode = false} (A.const xMaxNan))
        val xTie = T.fromList D.f64 ([1, 1, 4], [5.0, 5.0, 2.0, 2.0])
        val gTie = A.grad (fn vx =>
          A.sum {axes = NONE, keepdims = false}
            (Conv.maxPool1dFn {kernel = 2, stride = 2, padding = 0, dilation = 1, ceilMode = false} vx)) xTie
      in
        check ("avgPool1d/2d ceilMode+countIncludePad exact denominator oracle",
          vecApprox (1.0e~12, yAvg1, T.fromList D.f64 ([1, 1, 3], [1.0, 3.0, 2.0]))
          andalso approx (1.0e~12, T.get (yAvg2, [0, 0, 2, 2]), 4.0));
        checkGrad64 ("avgPool1d ceilMode+countIncludePad GradCheck",
          fn [vx] => wtLoss (Conv.avgPool1dFn {kernel = 3, stride = 2, padding = 1,
                                               ceilMode = true, countIncludePad = true} vx)
           | _ => raise Fail "arity",
          [xAvg1]);
        check ("upsampleBilinear2d 4x4->1x1 alignCorners false=8.5 vs true=1.0",
          approx (1.0e~12, T.get (yBil1False, [0, 0, 0, 0]), 8.5)
          andalso approx (1.0e~12, T.get (yBil1True, [0, 0, 0, 0]), 1.0));
        check ("maxPool1d propagates NaN & routes tie gradient to first index",
          Real.isNan (T.get (yMaxNan, [0, 0, 0]))
          andalso approx (1.0e~12, T.get (yMaxNan, [0, 0, 1]), 3.0)
          andalso vecApprox (1.0e~12, gTie, T.fromList D.f64 ([1, 1, 4], [1.0, 0.0, 1.0, 0.0])));
        Expect.raises ("maxPool1d kernel=1 padding=1 raises InvalidArgument", isErr E.InvalidArgument,
          fn () => ignore (Conv.maxPool1dFn {kernel = 1, stride = 1, padding = 1, dilation = 1, ceilMode = false} (A.const xAvg1)))
      end
    end

  fun testNnNorms () =
    let
      val g0 = Random.fromSeed 0wx99887766
      val ctxTrain = C.train g0
      val ctxEval = C.eval g0

      val xBn = T.tabulate D.f64 ([3, 4, 2, 2], fn [n, c, h, w] =>
        Real.fromInt (n * 7 + c * 3 + h * 2 - w) * 0.25 | _ => 0.0)
      val rMean = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])
      val rVar = T.fromList D.f64 ([4], [1.2, 0.8, 1.5, 0.9])
      val gamma4 = T.fromList D.f64 ([4], [1.1, 0.8, 1.3, 0.9])
      val beta4 = T.fromList D.f64 ([4], [0.2, ~0.3, 0.1, 0.4])
      val wOutBn = T.tabulate D.f64 ([3, 4, 2, 2], fn [n, c, h, w] =>
        Real.fromInt (n * 3 - c + h * 5 + w + 1) * 0.1 | _ => 0.0)

      val bn2Mod = Norm.batchNorm2d {numFeatures = 4, eps = 1.0e~5, momentum = 0.2, affine = true}
      val (pBn, st0, _) = #init bn2Mod D.f64 g0
      val (_, stAfterTrain, _) = #apply bn2Mod (PT.constVarTree pBn, st0, ctxTrain, A.const xBn)
      val (_, stAfterEval, _) = #apply bn2Mod (PT.constVarTree pBn, stAfterTrain, ctxEval, A.const xBn)

      val xLn = T.tabulate D.f64 ([2, 3, 4], fn [n, s, d] =>
        Real.fromInt (n * 5 + s * 3 - d) * 0.2 | _ => 0.0)
      val wOutLn = T.tabulate D.f64 ([2, 3, 4], fn [n, s, d] =>
        Real.fromInt (n + s * 2 - d + 1) * 0.15 | _ => 0.0)
      val wGn = T.fromList D.f64 ([4], [0.9, 1.2, 0.7, 1.1])
      val bGn = T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1])
    in
      check ("BatchNorm2d Train updates running stats; Eval preserves them",
        T.item (PT.lookup (stAfterTrain, "num_batches_tracked")) > 0.5
        andalso not (vecApprox (1.0e~9, PT.lookup (st0, "running_mean"), PT.lookup (stAfterTrain, "running_mean")))
        andalso vecApprox (1.0e~14, PT.lookup (stAfterTrain, "running_mean"), PT.lookup (stAfterEval, "running_mean"))
        andalso vecApprox (1.0e~14, PT.lookup (stAfterTrain, "running_var"), PT.lookup (stAfterEval, "running_var")));

      checkGrad64 ("Norm.batchNormFn training=true",
        fn [vx, vg, vb] =>
          let val (y, _, _) = Norm.batchNormFn {training = true, momentum = 0.1, eps = 1.0e~5}
                                {input = vx, runningMean = rMean, runningVar = rVar,
                                 weight = SOME vg, bias = SOME vb}
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, A.const wOutBn)) end
         | _ => raise Fail "arity",
        [xBn, gamma4, beta4]);

      checkGrad64 ("Norm.batchNormFn training=false",
        fn [vx, vg, vb] =>
          let val (y, _, _) = Norm.batchNormFn {training = false, momentum = 0.1, eps = 1.0e~5}
                                {input = vx, runningMean = rMean, runningVar = rVar,
                                 weight = SOME vg, bias = SOME vb}
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, A.const wOutBn)) end
         | _ => raise Fail "arity",
        [xBn, gamma4, beta4]);

      checkGrad64 ("Norm.layerNormFn & rmsNormFn (offset=0 and offset=1)",
        fn [vx, vg, vb] =>
          let
            val ln = Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5}
                       {input = vx, weight = SOME vg, bias = SOME vb}
            val rn0 = Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 0.0}
                        {input = vx, weight = SOME vg}
            val rn1 = Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 1.0}
                        {input = vx, weight = SOME vg}
          in
            A.sum {axes = NONE, keepdims = false}
              (A.mul (A.add (ln, A.add (rn0, rn1)), A.const wOutLn))
          end
         | _ => raise Fail "arity",
        [xLn, wGn, bGn]);

      checkGrad64 ("Norm.groupNormFn & instanceNormFn",
        fn [vx, vg, vb] =>
          let
            val gn = Norm.groupNormFn {numGroups = 2, eps = 1.0e~5}
                       {input = vx, weight = SOME vg, bias = SOME vb}
            val inn = Norm.instanceNormFn {eps = 1.0e~5}
                        {input = vx, weight = SOME vg, bias = SOME vb}
          in
            A.sum {axes = NONE, keepdims = false}
              (A.mul (A.add (gn, inn), A.const wOutBn))
          end
         | _ => raise Fail "arity",
        [xBn, gamma4, beta4]);

      (* Extreme-scale (1e200) & zero-variance stability across LayerNorm, RMSNorm, BatchNorm *)
      let
        val xHuge = T.fromList D.f64 ([1, 4], [1.0e200, 2.0e200, 3.0e200, 4.0e200])
        val xConst = T.fromList D.f64 ([1, 4], [5.0, 5.0, 5.0, 5.0])
        val w4 = T.fromList D.f64 ([1, 4], [1.0, ~2.0, 3.0, ~4.0])
        val (yLnH, gLnH) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false}
            (A.mul (Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5}
                      {input = vx, weight = NONE, bias = NONE}, A.const w4))) xHuge
        val (yRmsH, gRmsH) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false}
            (A.mul (Norm.rmsNormFn {normalizedShape = [4], eps = 1.0e~5, offset = 0.0}
                      {input = vx, weight = NONE}, A.const w4))) xHuge
        val (yLnZ, gLnZ) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false}
            (A.mul (Norm.layerNormFn {normalizedShape = [4], eps = 1.0e~5}
                      {input = vx, weight = NONE, bias = NONE}, A.const w4))) xConst
        val xBnHuge = T.fromList D.f64 ([2, 2], [1.0e200, ~1.0e200, 3.0e200, 1.0e200])
        val (yBnH, gBnH) = A.valueAndGrad (fn vx =>
          let val (y, _, _) = Norm.batchNormFn {training = true, momentum = 0.1, eps = 1.0e~5}
                                {input = vx, runningMean = T.zeros D.f64 [2],
                                 runningVar = T.ones D.f64 [2], weight = NONE, bias = NONE}
          in A.sum {axes = NONE, keepdims = false} (A.mul (y, A.const (T.fromList D.f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])))) end) xBnHuge
      in
        check ("Norm LayerNorm/RMSNorm/BatchNorm overflow-safe at 1e200 & zero-variance",
          Real.isFinite (T.item yLnH) andalso List.all Real.isFinite (T.toList gLnH)
          andalso Real.isFinite (T.item yRmsH) andalso List.all Real.isFinite (T.toList gRmsH)
          andalso approx (1.0e~12, T.item yLnZ, 0.0) andalso List.all Real.isFinite (T.toList gLnZ)
          andalso Real.isFinite (T.item yBnH) andalso List.all Real.isFinite (T.toList gBnH));
        Expect.raises ("BatchNorm eval negative runningVar raises NumericalError", isErr E.NumericalError,
          fn () => ignore (Norm.batchNormFn {training = false, momentum = 0.1, eps = 1.0e~5}
                             {input = A.const xBn, runningMean = rMean,
                              runningVar = T.full D.f64 ([4], ~1.0), weight = NONE, bias = NONE}))
      end
    end

  val tests =
    Test.describe "nn/layers-conv-norm"
      [Test.it "all-21-activations" testAllActivations,
       Test.it "layers-and-combinators" testNnLayersAndCombinators,
       Test.it "conv1d-2d-3d-transpose-pools-upsample" testNnConvolutionsAndPools,
       Test.it "norms-batch-layer-rms-group-instance" testNnNorms]
end

structure NnLayersConvNormTestsMain =
  Main (struct val name = "nn/layers-conv-norm" val tests = NnLayersConvNormTests.tests end)
val () = NnLayersConvNormTestsMain.main ()
