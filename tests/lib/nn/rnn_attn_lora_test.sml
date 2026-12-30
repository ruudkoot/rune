(* libraries: test/unit test/property random tensor autograd nn *)
(* Black-box GradCheck, parity, KV-cache, and QuickCheck tests for NnRnn,
   NnAttention (tiled Flash SDPA vs sdpaNaive, RoPE 2 layouts x 5 scalings,
   ALiBi, MHA/GQA KV-cache), NnTransformer (Encoder/Decoder), and NnLora
   (merge/unmerge & freezeBase). *)
structure NnRnnAttnLoraTests =
struct
  structure Rnn = NnRnn
  structure Att = NnAttention
  structure Tr = NnTransformer
  structure Lora = NnLora
  structure L = NnLayer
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

  fun wtLoss v =
    let
      val w = A.const (T.tabulate D.f64 (A.shape v, fn idx =>
        Real.fromInt (List.foldl (fn (i, acc) => acc * 2 + i) 1 idx) * 0.01))
    in
      A.sum {axes = NONE, keepdims = false} (A.mul (v, w))
    end

  fun testNnRnn () =
    let
      val g0 = Random.fromSeed 0wx11223344
      val ctx = C.eval g0
      val (inSz, hidSz) = (3, 2)
      val xCell = T.fromList D.f64 ([2, inSz], [0.4, ~0.3, 0.7, ~0.5, 0.2, 0.8])
      val hxCell = T.fromList D.f64 ([2, hidSz], [0.1, ~0.2, 0.3, ~0.1])
      val cxCell = T.fromList D.f64 ([2, hidSz], [~0.2, 0.4, 0.1, ~0.3])

      fun mkMat (r, c, s) = T.tabulate D.f64 ([r, c], fn [i, j] =>
        Real.fromInt (i * 3 - j + s) * 0.05 | _ => 0.0)
      fun mkVec (n, s) = T.tabulate D.f64 ([n], fn [i] =>
        Real.fromInt (i + s) * 0.05 | _ => 0.0)

      (* Multi-layer bidirectional RNN/LSTM/GRU *)
      val rnnMod = Rnn.rnn {inputSize = 3, hiddenSize = 2, numLayers = 2,
                            nonlinearity = Rnn.RnnTanh, bias = true,
                            bidirectional = true, dropout = 0.0, batchFirst = true}
      val (pRnn, (), g1) = #init rnnMod D.f64 g0
      val lstmMod = Rnn.lstm {inputSize = 3, hiddenSize = 2, numLayers = 2,
                              bias = true, bidirectional = true, dropout = 0.0, batchFirst = false}
      val (pLstm, (), g2) = #init lstmMod D.f64 g1
      val gruMod = Rnn.gru {inputSize = 3, hiddenSize = 2, numLayers = 2,
                            bias = true, bidirectional = true, dropout = 0.0, batchFirst = true}
      val (pGru, (), _) = #init gruMod D.f64 g2

      val xSeqBF = T.tabulate D.f64 ([2, 3, 3], fn [b, t, d] =>
        Real.fromInt (b * 5 + t * 3 - d) * 0.1 | _ => 0.0)
      val xSeqTB = T.tabulate D.f64 ([3, 2, 3], fn [t, b, d] =>
        Real.fromInt (t * 5 + b * 3 - d) * 0.1 | _ => 0.0)

      val (_, gRnnTree) = PT.valueAndGradTree (fn vt =>
        let val (y, (), _) = #apply rnnMod (vt, (), ctx, A.const xSeqBF)
        in wtLoss y end) pRnn
      val (_, gLstmTree) = PT.valueAndGradTree (fn vt =>
        let val (y, (), _) = #apply lstmMod (vt, (), ctx, A.const xSeqTB)
        in wtLoss y end) pLstm
      val (_, gGruTree) = PT.valueAndGradTree (fn vt =>
        let val (y, (), _) = #apply gruMod (vt, (), ctx, A.const xSeqBF)
        in wtLoss y end) pGru
    in
      checkGrad64 ("Rnn.rnnCell Tanh",
        fn [vx, vh, wih, whh, bih, bhh] =>
          wtLoss (Rnn.rnnCell {nonlinearity = Rnn.RnnTanh}
                    {input = vx, hx = vh, weightIh = wih, weightHh = whh,
                     biasIh = SOME bih, biasHh = SOME bhh})
         | _ => raise Fail "arity",
        [xCell, hxCell, mkMat (hidSz, inSz, 1), mkMat (hidSz, hidSz, 2),
         mkVec (hidSz, 1), mkVec (hidSz, ~1)]);
      checkGrad64 ("Rnn.rnnCell Relu",
        fn [vx, vh, wih, whh] =>
          wtLoss (Rnn.rnnCell {nonlinearity = Rnn.RnnRelu}
                    {input = vx, hx = vh, weightIh = wih, weightHh = whh,
                     biasIh = NONE, biasHh = NONE})
         | _ => raise Fail "arity",
        [T.full D.f64 ([2, inSz], 0.5), T.full D.f64 ([2, hidSz], 0.4),
         T.full D.f64 ([hidSz, inSz], 0.2), T.full D.f64 ([hidSz, hidSz], 0.15)]);
      checkGrad64 ("Rnn.lstmCell",
        fn [vx, vh, vc, wih, whh, bih, bhh] =>
          let val (hy, cy) = Rnn.lstmCell {input = vx, hx = vh, cx = vc,
                                           weightIh = wih, weightHh = whh,
                                           biasIh = SOME bih, biasHh = SOME bhh}
          in A.add (wtLoss hy, wtLoss cy) end
         | _ => raise Fail "arity",
        [xCell, hxCell, cxCell, mkMat (4 * hidSz, inSz, 1), mkMat (4 * hidSz, hidSz, 2),
         mkVec (4 * hidSz, 0), mkVec (4 * hidSz, 1)]);
      checkGrad64 ("Rnn.gruCell",
        fn [vx, vh, wih, whh, bih, bhh] =>
          wtLoss (Rnn.gruCell {input = vx, hx = vh, weightIh = wih, weightHh = whh,
                               biasIh = SOME bih, biasHh = SOME bhh})
         | _ => raise Fail "arity",
        [xCell, hxCell, mkMat (3 * hidSz, inSz, 1), mkMat (3 * hidSz, hidSz, 2),
         mkVec (3 * hidSz, 0), mkVec (3 * hidSz, ~1)]);
      checkGrad64 ("Rnn.rnn 2-layer bidirectional input",
        fn [vx] => wtLoss (#1 (#apply rnnMod (PT.constVarTree pRnn, (), ctx, vx))) | _ => raise Fail "arity",
        [xSeqBF]);
      checkGrad64 ("Rnn.lstm 2-layer bidirectional input",
        fn [vx] => wtLoss (#1 (#apply lstmMod (PT.constVarTree pLstm, (), ctx, vx))) | _ => raise Fail "arity",
        [xSeqTB]);
      checkGrad64 ("Rnn.gru 2-layer bidirectional input",
        fn [vx] => wtLoss (#1 (#apply gruMod (PT.constVarTree pGru, (), ctx, vx))) | _ => raise Fail "arity",
        [xSeqBF]);
      check ("Rnn multi-layer parameter gradients populated",
        PT.size gRnnTree = PT.size pRnn
        andalso PT.size gLstmTree = PT.size pLstm
        andalso PT.size gGruTree = PT.size pGru);
      Expect.raises ("Rnn.rnnCell bad bias shape raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (Rnn.rnnCell {nonlinearity = Rnn.RnnTanh}
                           {input = A.const xCell, hx = A.const hxCell,
                            weightIh = A.const (mkMat (hidSz, inSz, 1)),
                            weightHh = A.const (mkMat (hidSz, hidSz, 2)),
                            biasIh = SOME (A.const (T.zeros D.f64 [hidSz + 1])),
                            biasHh = NONE}))
    end

  fun testSdpaRopeAlibiAndKvCache () =
    let
      val g0 = Random.fromSeed 0wx55667788
      val ctxEval = C.eval g0
      val ctxTrain = C.train g0

      (* 1. Tiled Flash SDPA vs sdpaNaive parity across non-causal+mask, causal+GQA, slidingWindow *)
      val q = T.tabulate D.f64 ([2, 4, 5, 4], fn [b, h, s, d] =>
        Real.fromInt ((b * 13 + h * 7 + s * 5 - d * 3) mod 11 - 5) * 0.15 | _ => 0.0)
      val k = T.tabulate D.f64 ([2, 2, 6, 4], fn [b, h, s, d] =>
        Real.fromInt ((b * 11 + h * 5 + s * 3 - d * 2) mod 9 - 4) * 0.15 | _ => 0.0)
      val v = T.tabulate D.f64 ([2, 2, 6, 3], fn [b, h, s, d] =>
        Real.fromInt ((b * 7 + h * 3 + s * 2 + d) mod 7 - 3) * 0.2 | _ => 0.0)
      val mask = T.tabulate D.f64 ([1, 1, 5, 6], fn [_, _, i, j] =>
        if j > i + 2 then ~1.0e9 else 0.0 | _ => 0.0)

      fun checkSdpaParity (tag, causal, winOpt, maskOpt) =
        let
          val tiledOpts : Att.sdpa_opts = {
            scale = NONE, causal = causal, slidingWindow = winOpt,
            dropoutP = 0.0, blockSizeQ = SOME 2, blockSizeKv = SOME 3
          }
          val (yF, gsF) = A.valueAndGradList (fn [vq, vk, vv] =>
            wtLoss (Att.sdpa tiledOpts {q = vq, k = vk, v = vv, mask = maskOpt})
            | _ => raise Fail "arity") [q, k, v]
          val (yN, gsN) = A.valueAndGradList (fn [vq, vk, vv] =>
            wtLoss (Att.sdpaNaive {scale = NONE, causal = causal, slidingWindow = winOpt}
                      {q = vq, k = vk, v = vv, mask = maskOpt})
            | _ => raise Fail "arity") [q, k, v]
        in
          check ("SDPA tiled vs naive parity (" ^ tag ^ ")",
            approx (1.0e~12, T.item yF, T.item yN)
            andalso vecApprox (1.0e~12, List.nth (gsF, 0), List.nth (gsN, 0))
            andalso vecApprox (1.0e~12, List.nth (gsF, 1), List.nth (gsN, 1))
            andalso vecApprox (1.0e~12, List.nth (gsF, 2), List.nth (gsN, 2)))
        end

      val () = checkSdpaParity ("mask+GQA", false, NONE, SOME mask)
      val () = checkSdpaParity ("causal+GQA", true, NONE, NONE)
      val () = checkSdpaParity ("slidingWindow=2", true, SOME 2, NONE)

      (* SDPA GradCheck + dropout + backend hook *)
      val qSmall = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] =>
        Real.fromInt (h * 5 + s * 3 - d) * 0.15 | _ => 0.0)
      val kSmall = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] =>
        Real.fromInt (h * 3 - s * 2 + d) * 0.15 | _ => 0.0)
      val vSmall = T.tabulate D.f64 ([1, 2, 3, 4], fn [_, h, s, d] =>
        Real.fromInt (h * 2 + s - d + 1) * 0.15 | _ => 0.0)
      val sdpaCalls = ref 0
      val sdpaHook : B.backend = {
        name = "sdpa-hook",
        conv2dForward = fn _ => NONE,
        sdpaForward = fn _ => (sdpaCalls := !sdpaCalls + 1; NONE),
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val () = B.withBackend sdpaHook (fn () =>
        ignore (Att.sdpa Att.defaultSdpaOpts {q = A.const qSmall, k = A.const kSmall, v = A.const vSmall, mask = NONE}))
      val (yDropSdpa, _) = Att.sdpaWithCtx {
        scale = NONE, causal = false, slidingWindow = NONE,
        dropoutP = 0.3, blockSizeQ = SOME 2, blockSizeKv = SOME 2
      } ctxTrain {q = A.const qSmall, k = A.const kSmall, v = A.const vSmall, mask = NONE}

      (* 2. RoPE across both layouts & all 5 scalings *)
      val scalings = [
        ("Standard", Att.Standard),
        ("LinearPI", Att.LinearPI 2.0),
        ("NtkAware", Att.NtkAware 2.0),
        ("YaRN", Att.YaRN {factor = 2.0, origMaxPos = 8, betaFast = 32.0, betaSlow = 1.0, mscale = 1.0}),
        ("Llama3", Att.Llama3 {factor = 2.0, lowFreqFactor = 1.0, highFreqFactor = 4.0, origMaxPos = 8})
      ]
      val xRope = T.fromList D.f64 ([1, 2, 3, 4], List.tabulate (24, fn i => Real.fromInt (i - 10) * 0.15))
      val posIds = T.fromList D.i64 ([3], List.map Int64.fromInt [2, 0, 5])
      val () = List.app (fn layout =>
        List.app (fn (sname, sc) =>
          let
            val rc = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 16,
                                    base = 10000.0, layout = layout, scaling = sc}
            val yr = A.primal (Att.applyRope {cache = rc, posOffset = 1, seqAxis = SOME 2} (A.const xRope))
            val yp = A.primal (Att.applyRopePositions {cache = rc, positions = posIds, seqAxis = SOME 2} (A.const xRope))
            val normIn = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (xRope, xRope)))
            val normOut = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (yr, yr)))
            val msc = Att.ropeMscale rc
          in
            check ("RoPE " ^ sname ^ " norm preservation & mscale>0",
              Att.ropeLayout rc = layout
              andalso msc > 0.0
              andalso approx (1.0e~12, normIn, normOut)
              andalso T.shape yp = [1, 2, 3, 4])
          end) scalings) [Att.Interleaved, Att.SplitHalf]

      val rcMain = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 16,
                                  base = 10000.0, layout = Att.Interleaved, scaling = Att.Standard}

      (* 3. ALiBi, sinusoidalPosEnc, learnedPosEmb *)
      val slopes4 = Att.alibiSlopes 4
      val biasAlibi = Att.alibiBias D.f64 {numHeads = 4, seqLenQ = 3, seqLenK = 3}
      val sinPe = Att.sinusoidalPosEnc D.f64 {maxLen = 6, dModel = 4}
      val lpe = Att.learnedPosEmb {maxLen = 6, dModel = 4}
      val (pLpe, g1) = #init lpe D.f64 g0
      val lpeOut = #lookup lpe (PT.constVarTree pLpe, T.fromList D.i64 ([3], List.map Int64.fromInt [0, 2, 4]))

      (* 4. MHA GQA + RoPE KV-cache incremental step == prefill *)
      val mhaCfg : Att.mha_config = {
        embedDim = 8, numHeads = 2, numKvHeads = 1, bias = true,
        causal = true, dropoutP = 0.0, slidingWindow = NONE,
        rope = SOME rcMain, useAlibi = false
      }
      val mha = Att.multiHeadAttention mhaCfg
      val (pMha, _) = #init mha D.f64 g1
      val xFull = T.tabulate D.f64 ([2, 3, 8], fn [b, t, d] =>
        Real.fromInt (b * 7 + t * 5 - d) * 0.1 | _ => 0.0)
      val vtMha = PT.constVarTree pMha
      val (yPrefill, kvFull, _) = #apply mha (vtMha, NONE, ctxEval, {
        query = A.const xFull, key = A.const xFull, value = A.const xFull,
        mask = NONE, posOffset = 0
      })
      fun stepTok (t, kvOpt) =
        let
          val xt = T.slice (xFull, [T.All, T.Range {start = SOME t, stop = SOME (t + 1), step = NONE}, T.All])
          val (yt, kv', _) = #apply mha (vtMha, kvOpt, ctxEval, {
            query = A.const xt, key = A.const xt, value = A.const xt,
            mask = NONE, posOffset = t
          })
        in
          (A.primal yt, kv')
        end
      val (y0, kv0) = stepTok (0, NONE)
      val (y1, kv1) = stepTok (1, kv0)
      val (y2, _) = stepTok (2, kv1)
      val yInc = T.concat {axis = 1} [y0, y1, y2]

      (* 5. sdpaNaive all-negInf masked row in forward & backward -> zero NaNs *)
      val qInf = T.fromList D.f64 ([1, 1, 2, 2], [0.5, ~0.2, 0.3, 0.7])
      val kInf = T.fromList D.f64 ([1, 1, 2, 2], [0.4, 0.1, ~0.6, 0.2])
      val vInf = T.fromList D.f64 ([1, 1, 2, 2], [1.0, ~2.0, 0.5, 1.5])
      val allInfMask = T.fromList D.f64 ([1, 1, 2, 2], [0.0, 0.0, ~1.0 / 0.0, ~1.0 / 0.0])
      val yInfFwd = A.primal (Att.sdpaNaive {scale = NONE, causal = false, slidingWindow = NONE}
        {q = A.const qInf, k = A.const kInf, v = A.const vInf, mask = SOME allInfMask})
      val (yInfLoss, gsInf) = A.valueAndGradList (fn [vq, vk, vv] =>
        wtLoss (Att.sdpaNaive {scale = NONE, causal = false, slidingWindow = NONE}
          {q = vq, k = vk, v = vv, mask = SOME allInfMask})
        | _ => raise Fail "arity") [qInf, kInf, vInf]
      val (yInfTiledLoss, gsInfTiled) = A.valueAndGradList (fn [vq, vk, vv] =>
        wtLoss (Att.sdpa Att.defaultSdpaOpts
          {q = vq, k = vk, v = vv, mask = SOME allInfMask})
        | _ => raise Fail "arity") [qInf, kInf, vInf]
      val nanRowMask = T.fromList D.f64 ([1, 1, 2, 2], [0.0, 0.0, 0.0 / 0.0, 0.0 / 0.0])
      val yNanTiled = A.primal (Att.sdpa Att.defaultSdpaOpts
        {q = A.const qInf, k = A.const kInf, v = A.const vInf, mask = SOME nanRowMask})
      val yNanNaive = A.primal (Att.sdpaNaive {scale = NONE, causal = false, slidingWindow = NONE}
        {q = A.const qInf, k = A.const kInf, v = A.const vInf, mask = SOME nanRowMask})
    in
      check ("SDPA backend hook & dropout", !sdpaCalls = 1 andalso A.shape yDropSdpa = [1, 2, 3, 4]);
      check ("sdpa & sdpaNaive all -Inf row zero NaNs; NaN mask propagates NaN",
        List.all Real.isFinite (T.toList yInfFwd)
        andalso Real.isFinite (T.item yInfLoss)
        andalso List.all (fn g => List.all Real.isFinite (T.toList g)) gsInf
        andalso Real.isFinite (T.item yInfTiledLoss)
        andalso List.all (fn g => List.all Real.isFinite (T.toList g)) gsInfTiled
        andalso Real.isNan (T.get (yNanTiled, [0, 0, 1, 0]))
        andalso Real.isNan (T.get (yNanNaive, [0, 0, 1, 0])));
      checkGrad64 ("SDPA tiled with dropout GradCheck",
        fn [vq, vk, vv] =>
          wtLoss (#1 (Att.sdpaWithCtx {scale = NONE, causal = false, slidingWindow = NONE,
                                       dropoutP = 0.3, blockSizeQ = SOME 2, blockSizeKv = SOME 2}
                                      ctxTrain {q = vq, k = vk, v = vv, mask = NONE}))
         | _ => raise Fail "arity",
        [qSmall, kSmall, vSmall]);
      Expect.raises ("ropeCache Llama3 non-positive lowFreqFactor raises InvalidArgument",
        isErr E.InvalidArgument,
        fn () => ignore (Att.ropeCache {
          headDim = 4, rotaryDim = NONE, maxSeqLen = 16, base = 10000.0,
          layout = Att.Interleaved,
          scaling = Att.Llama3 {factor = 2.0, lowFreqFactor = 0.0, highFreqFactor = 4.0, origMaxPos = 8}
        }));
      Expect.raises ("MHA mismatched query/key rank raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (#apply mha (vtMha, NONE, ctxEval, {
          query = A.const (T.zeros D.f64 [3, 8]),
          key = A.const (T.zeros D.f64 [1, 3, 8]),
          value = A.const (T.zeros D.f64 [1, 3, 8]),
          mask = NONE, posOffset = 0
        })));
      checkGrad64 ("SDPA tiled GradCheck",
        fn [vq, vk, vv] =>
          wtLoss (Att.sdpa {scale = NONE, causal = true, slidingWindow = NONE,
                            dropoutP = 0.0, blockSizeQ = SOME 2, blockSizeKv = SOME 2}
                           {q = vq, k = vk, v = vv, mask = NONE})
         | _ => raise Fail "arity",
        [qSmall, kSmall, vSmall]);
      checkGrad64 ("RoPE applyRope GradCheck",
        fn [vx] => wtLoss (Att.applyRope {cache = rcMain, posOffset = 2, seqAxis = SOME 2} vx)
         | _ => raise Fail "arity",
        [xRope]);
      check ("ALiBi slopes/bias, sinusoidalPosEnc, learnedPosEmb",
        Vector.length slopes4 = 4
        andalso T.shape biasAlibi = [1, 4, 3, 3]
        andalso T.shape sinPe = [6, 4]
        andalso A.shape lpeOut = [3, 4]);
      check ("MHA GQA + RoPE KV-cache incremental == prefill (< 1e-12)",
        Option.isSome kvFull
        andalso vecApprox (1.0e~12, A.primal yPrefill, yInc));
      checkGrad64 ("MHA GradCheck",
        fn [vx] =>
          let val (y, _, _) = #apply mha (vtMha, NONE, ctxEval, {
            query = vx, key = vx, value = vx, mask = NONE, posOffset = 0
          })
          in wtLoss y end
         | _ => raise Fail "arity",
        [xFull])
    end

  fun testTransformerAndLora () =
    let
      val g0 = Random.fromSeed 0wxAABBCCDD
      val ctxEval = C.eval g0
      val rc = Att.ropeCache {headDim = 4, rotaryDim = NONE, maxSeqLen = 16,
                              base = 10000.0, layout = Att.SplitHalf, scaling = Att.Standard}
      val encCfg : Tr.layer_config = {
        dModel = 8, nHead = 2, nKvHead = 1, dimFeedforward = 12,
        dropout = 0.0, normKind = Tr.NormRms, activation = Tr.FfnSwiglu,
        preNorm = true, bias = false, eps = 1.0e~5, causal = true,
        slidingWindow = NONE, rope = SOME rc, useAlibi = false
      }
      val decCfg : Tr.layer_config = {
        dModel = 8, nHead = 2, nKvHead = 2, dimFeedforward = 12,
        dropout = 0.0, normKind = Tr.NormLayer, activation = Tr.FfnGeglu,
        preNorm = false, bias = true, eps = 1.0e~5, causal = true,
        slidingWindow = NONE, rope = NONE, useAlibi = false
      }
      val enc = Tr.transformerEncoder {numLayers = 2, finalNorm = true, layer = encCfg}
      val (pEnc, g1) = #init enc D.f64 g0
      val dec = Tr.transformerDecoder {numLayers = 2, finalNorm = true, layer = decCfg}
      val (pDec, g2) = #init dec D.f64 g1

      val xEnc = T.tabulate D.f64 ([2, 3, 8], fn [b, t, d] =>
        Real.fromInt (b * 5 + t * 3 - d) * 0.1 | _ => 0.0)
      val xMem = T.tabulate D.f64 ([2, 4, 8], fn [b, t, d] =>
        Real.fromInt (b * 3 - t * 2 + d) * 0.1 | _ => 0.0)

      (* Encoder KV-cache incremental == prefill *)
      val vtEnc = PT.constVarTree pEnc
      val (yEncPre, _, _) = #apply enc (vtEnc, NONE, ctxEval, {src = A.const xEnc, mask = NONE, posOffset = 0})
      fun encStep (t, kvsOpt) =
        let
          val xt = T.slice (xEnc, [T.All, T.Range {start = SOME t, stop = SOME (t + 1), step = NONE}, T.All])
          val (yt, kvs', _) = #apply enc (vtEnc, kvsOpt, ctxEval, {src = A.const xt, mask = NONE, posOffset = t})
        in
          (A.primal yt, SOME kvs')
        end
      val (ye0, kve0) = encStep (0, NONE)
      val (ye1, kve1) = encStep (1, kve0)
      val (ye2, _) = encStep (2, kve1)
      val yEncInc = T.concat {axis = 1} [ye0, ye1, ye2]

      (* LoRA *)
      val loraMod = Lora.loraLinear {inFeatures = 6, outFeatures = 4, rank = 2, alpha = 4.0, dropout = 0.0, bias = true}
      val (pLora0, (), _) = #init loraMod D.f64 g2
      (* Set non-zero lora_B so adapter contribution is tested *)
      val loraBVal = T.tabulate D.f64 ([4, 2], fn [i, j] => Real.fromInt (i + j + 1) * 0.1 | _ => 0.0)
      val pLora = PT.insert (pLora0, "lora_B", loraBVal)
      val xLo = T.tabulate D.f64 ([2, 6], fn [i, j] => Real.fromInt (i * 3 - j + 1) * 0.15 | _ => 0.0)
      val (yLora, (), _) = #apply loraMod (PT.constVarTree pLora, (), ctxEval, A.const xLo)

      val mergedTree = Lora.mergeWeights {rank = 2, alpha = 4.0} pLora
      val unmergedTree = Lora.unmergeWeights {rank = 2, alpha = 4.0} mergedTree
      val linMod = L.linear {inFeatures = 6, outFeatures = 4, bias = true}
      val baseOnly = PT.filter (fn (k, _) => not (Lora.isLoraKey k)) mergedTree
      val (yMerged, (), _) = #apply linMod (PT.constVarTree baseOnly, (), ctxEval, A.const xLo)
      val (_, gLora) = PT.valueAndGradTree (fn vt =>
        wtLoss (#1 (#apply loraMod (vt, (), ctxEval, A.const xLo)))) pLora
      val frozenG = Lora.freezeBase gLora
    in
      check ("TransformerEncoder KV-cache incremental == prefill",
        vecApprox (1.0e~12, A.primal yEncPre, yEncInc));
      checkGrad64 ("TransformerEncoder GradCheck",
        fn [vx] => wtLoss (#1 (#apply enc (vtEnc, NONE, ctxEval, {src = vx, mask = NONE, posOffset = 0})))
         | _ => raise Fail "arity",
        [xEnc]);
      checkGrad64 ("TransformerDecoder GradCheck",
        fn [vt, vm] => wtLoss (#1 (#apply dec (PT.constVarTree pDec, NONE, ctxEval,
                                     {tgt = vt, memory = vm, tgtMask = NONE, memoryMask = NONE, posOffset = 0})))
         | _ => raise Fail "arity",
        [xEnc, xMem]);
      check ("LoRA mergeWeights equivalence & unmerge round-trip & freezeBase",
        vecApprox (1.0e~13, A.primal yLora, A.primal yMerged)
        andalso vecApprox (1.0e~14, PT.lookup (unmergedTree, "weight"), PT.lookup (pLora, "weight"))
        andalso PT.keys (Lora.extractAdapter pLora) = ["lora_A", "lora_B"]
        andalso PT.keys (Lora.trainableMask pLora) = ["lora_A", "lora_B"]
        andalso vecApprox (1.0e~14, PT.lookup (frozenG, "weight"), T.zeros D.f64 [4, 6])
        andalso not (vecApprox (1.0e~8, PT.lookup (frozenG, "lora_B"), T.zeros D.f64 [4, 2])));
      checkGrad64 ("LoRA input GradCheck",
        fn [vx] => wtLoss (#1 (#apply loraMod (PT.constVarTree pLora, (), ctxEval, vx)))
         | _ => raise Fail "arity",
        [xLo]);
      Expect.raises ("LoRA loraApply mismatched rank raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => ignore (Lora.loraApply {rank = 3, alpha = 4.0, dropout = 0.0}
                           (PT.constVarTree pLora, ctxEval, A.const xLo)));
      Expect.raises ("LoRA mergeWeights orphan lora_B raises MissingParameter", isErr E.MissingParameter,
        fn () => ignore (Lora.mergeWeights {rank = 2, alpha = 4.0}
                           (PT.remove (pLora, "lora_A"))))
    end

  fun testQuickCheckEquivarianceLaws () =
    let
      val rc = Att.ropeCache {headDim = 6, rotaryDim = NONE, maxSeqLen = 32,
                              base = 10000.0, layout = Att.Interleaved, scaling = Att.Standard}
      val genPos = Gen.triple (Gen.intRange (0, 12), Gen.intRange (0, 12), Gen.intRange (1, 10000))
      fun showPos (m, n, s) = "m=" ^ Int.toString m ^ " n=" ^ Int.toString n ^ " s=" ^ Int.toString s
    in
      runProp ("rope-relative-position-invariance", 40,
        Prop.forAllGen (genPos, showPos) (fn (m, n, seed) =>
          let
            val g0 = Random.fromSeed (Word64.fromInt seed)
            val (q, g1) = T.randUniform {low = ~1.0, high = 1.0} [1, 1, 1, 6] g0
            val (k, _) = T.randUniform {low = ~1.0, high = 1.0} [1, 1, 1, 6] g1
            val (mHi, nLo, signDiff) = if m >= n then (m, n, m - n) else (n, m, n - m)
            val qm = A.primal (Att.applyRope {cache = rc, posOffset = mHi, seqAxis = SOME 2} (A.const q))
            val kn = A.primal (Att.applyRope {cache = rc, posOffset = nLo, seqAxis = SOME 2} (A.const k))
            val qd = A.primal (Att.applyRope {cache = rc, posOffset = signDiff, seqAxis = SOME 2} (A.const q))
            val dot1 = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (qm, kn)))
            val dot2 = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (qd, k)))
            val nq0 = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (q, q)))
            val nq1 = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (qm, qm)))
          in
            Prop.holds (approx (1.0e~12, dot1, dot2) andalso approx (1.0e~12, nq0, nq1))
          end))
    end

  val tests =
    Test.describe "nn/rnn-attn-lora"
      [Test.it "rnn-lstm-gru-gradcheck" testNnRnn,
       Test.it "sdpa-rope-alibi-mha-kv-cache" testSdpaRopeAlibiAndKvCache,
       Test.it "transformer-and-lora" testTransformerAndLora,
       Test.it "quickcheck-rope-equivariance" testQuickCheckEquivarianceLaws]
end

structure NnRnnAttnLoraTestsMain =
  Main (struct val name = "nn/rnn-attn-lora" val tests = NnRnnAttnLoraTests.tests end)
val () = NnRnnAttnLoraTestsMain.main ()
