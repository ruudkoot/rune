(* Standalone Rune-only example:
   Compares FP64, FP32, PTQ INT8/INT4 (MinMax vs Entropy calibration),
   QAT STE fine-tuning (NnQuant.fakeQuantize), and GGUF Q4_K / Q6_K / TQ2_0
   fused GgufQuant.matMul accuracy and memory footprint on a trained MLP block. *)
structure QuantizationPtqQatExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure PT = ParamTree
  structure Q = NnQuant
  structure GQ = GgufQuant
  structure Opt = NnOptim

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("quantization_ptq_qat failed: " ^ msg)

  fun fmt (digits : int) (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | "--out" :: _ :: rest => parseArgs rest
    | arg :: rest =>
        if String.isPrefix "--out=" arg then parseArgs rest
        else raise Fail ("unknown argument: " ^ arg)

  (* Synthetic 4-class [N, 256] features with distinct block signatures *)
  fun makeData (nSamples : int, seed : Word64.word) : T.f64 * T.i64 =
    let
      val (noise, _) = T.randNormal {mean = 0.0, std = 0.25} [nSamples, 256] (Random.fromSeed seed)
      val signal = T.tabulate D.f64 ([nSamples, 256], fn [i, j] =>
        let
          val cls = i mod 4
          val blk = j div 64
        in
          if blk = cls then 1.0 else ~0.2
        end
        | _ => 0.0)
      val x = T.add (signal, noise)
      val y = T.tabulate D.i64 ([nSamples], fn [i] => Int64.fromInt (i mod 4) | _ => 0)
    in
      (x, y)
    end

  fun accuracy (logits : T.f64, targets : T.i64) : real =
    let
      val n = List.hd (T.shape logits)
      val preds = T.argmax {axis = SOME 1, keepdims = false} logits
      fun lp (i, ok) =
        if i >= n then ok
        else lp (i + 1, if T.get (preds, [i]) = T.get (targets, [i]) then ok + 1 else ok)
    in
      Real.fromInt (lp (0, 0)) / Real.fromInt n
    end

  fun rmse (a : T.f64, b : T.f64) : real =
    let
      val d = T.sub (a, b)
      val mse = T.item (T.mean {axes = NONE, keepdims = false} (T.mul (d, d)))
    in
      Math.sqrt mse
    end

  fun forwardMlp (w1 : T.f64, b1 : T.f64, w2 : T.f64, b2 : T.f64, x : T.f64) : T.f64 =
    let
      val h0 = T.add (Blas.matmul (x, T.transpose2d w1), b1)
      val h = T.maximum (h0, T.zerosLike h0)
    in
      T.add (Blas.matmul (h, T.transpose2d w2), b2)
    end

  fun runExample () : unit =
    let
      val inDim = 256
      val hidDim = 256
      val outDim = 4

      val _ = print "=== 1. Train Baseline FP64 MLP (256 -> 256 -> 4) ===\n"
      val (xTrain, yTrain) = makeData (24, 0w11)
      val (xTest, yTest) = makeData (16, 0w22)

      val g0 = Random.fromSeed 0wx888888
      val (w1_0, g1) = NnInit.kaimingUniform {mode = NnInit.FanIn, nonlinearity = NnInit.ReLU}
                         D.f64 [hidDim, inDim] g0
      val b1_0 = NnInit.zeros D.f64 [hidDim]
      val (w2_0, _) = NnInit.xavierUniform {gain = 1.0} D.f64 [outDim, hidDim] g1
      val b2_0 = NnInit.zeros D.f64 [outDim]
      val params0 = PT.fromList [("w1", w1_0), ("b1", b1_0), ("w2", w2_0), ("b2", b2_0)]

      val optim = Opt.adamW {lr = 0.02, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 1.0e~4}
      val optSt0 = Opt.init optim params0

      fun lossFn (vt : real PT.var_tree) : A.f64 =
        let
          val vw1 = PT.lookupVar (vt, "w1")
          val vb1 = PT.lookupVar (vt, "b1")
          val vw2 = PT.lookupVar (vt, "w2")
          val vb2 = PT.lookupVar (vt, "b2")
          val h = A.relu (A.add (A.matmul (A.const xTrain, A.transpose2d vw1), vb1))
          val logits = A.add (A.matmul (h, A.transpose2d vw2), vb2)
        in
          NnLoss.crossEntropy {
            labelSmoothing = 0.0, ignoreIndex = NONE,
            classWeights = NONE, reduction = NnLoss.Mean
          } (logits, yTrain)
        end

      fun trainLoop (step, p, st) =
        if step >= 25 then p
        else
          let
            val (_, grads) = PT.valueAndGradTree lossFn p
            val (p', st') = Opt.step optim (grads, p, st)
          in
            trainLoop (step + 1, p', st')
          end

      val trained = trainLoop (0, params0, optSt0)
      val w1 = PT.lookup (trained, "w1")
      val b1 = PT.lookup (trained, "b1")
      val w2 = PT.lookup (trained, "w2")
      val b2 = PT.lookup (trained, "b2")

      val logitsF64 = forwardMlp (w1, b1, w2, b2, xTest)
      val accF64 = accuracy (logitsF64, yTest)
      val w1BytesF64 = Word8Vector.length (Tensor.toCompactBytes w1)
      val _ = print ("  FP64   | acc=" ^ fmt 2 (accF64 * 100.0) ^ "% | rmse=0.000000"
                     ^ " | w1_bytes=" ^ Int.toString w1BytesF64 ^ "\n")
      val () = need (accF64 >= 0.99, "FP64 baseline accuracy < 100%")

      (* FP32 reference *)
      val w1F32 = T.cast D.f32 w1
      val b1F32 = T.cast D.f32 b1
      val w2F32 = T.cast D.f32 w2
      val b2F32 = T.cast D.f32 b2
      val xTestF32 = T.cast D.f32 xTest
      val hF32 = T.maximum (T.add (Blas.matmul (xTestF32, T.transpose2d w1F32), b1F32),
                            T.zeros D.f32 [16, hidDim])
      val logitsF32 = T.add (Blas.matmul (hF32, T.transpose2d w2F32), b2F32)
      val logitsF32As64 = T.cast D.f64 logitsF32
      val rmseF32 = rmse (logitsF64, logitsF32As64)
      val accF32 = accuracy (logitsF32As64, yTest)
      val w1BytesF32 = Word8Vector.length (Tensor.toCompactBytes w1F32)
      val _ = print ("  FP32   | acc=" ^ fmt 2 (accF32 * 100.0) ^ "% | rmse=" ^ fmt 6 rmseF32
                     ^ " | w1_bytes=" ^ Int.toString w1BytesF32 ^ "\n")
      val () = need (rmseF32 < 1.0e~4, "FP32 RMSE too large")

      val _ = print "=== 2. PTQ INT8 / INT4 (MinMax vs Entropy Calibration) ===\n"
      fun evalPtq (label : string, qdt : Q.qdtype, useEntropy : bool, bytesEst : int) : real =
        let
          val scheme = Q.PerChannel 0
          val nBins = case qdt of Q.QInt4 => 16 | _ => 128
          val qp1 =
            if useEntropy then
              Q.calibrateEntropy {qdtype = qdt, symmetric = true, scheme = scheme, numBins = nBins} w1
            else
              Q.calibrateMinMax {qdtype = qdt, symmetric = true, scheme = scheme} w1
          val qp2 =
            if useEntropy then
              Q.calibrateEntropy {qdtype = qdt, symmetric = true, scheme = scheme, numBins = nBins} w2
            else
              Q.calibrateMinMax {qdtype = qdt, symmetric = true, scheme = scheme} w2
          val w1Dq = Q.dequantize D.f64 (Q.quantize qp1 w1)
          val w2Dq = Q.dequantize D.f64 (Q.quantize qp2 w2)
          val logitsQ = forwardMlp (w1Dq, b1, w2Dq, b2, xTest)
          val r = rmse (logitsF64, logitsQ)
          val a = accuracy (logitsQ, yTest)
          val _ = print ("  " ^ label ^ " | acc=" ^ fmt 2 (a * 100.0) ^ "% | rmse=" ^ fmt 6 r
                         ^ " | w1_bytes~" ^ Int.toString bytesEst ^ "\n")
        in
          r
        end

      val rmsePtq8Mm = evalPtq ("PTQ-I8-MM ", Q.QInt8, false, 256 * 256)
      val rmsePtq8Ent = evalPtq ("PTQ-I8-Ent", Q.QInt8, true, 256 * 256)
      val rmsePtq4Mm = evalPtq ("PTQ-I4-MM ", Q.QInt4, false, (256 * 256) div 2)
      val rmsePtq4Ent = evalPtq ("PTQ-I4-Ent", Q.QInt4, true, (256 * 256) div 2)
      val () = need (rmsePtq8Mm < 0.1 andalso rmsePtq8Ent < 0.1, "PTQ INT8 RMSE too high")
      val () = need (rmsePtq4Mm < 2.5 andalso rmsePtq4Ent < 2.5, "PTQ INT4 RMSE too high")

      val _ = print "=== 3. QAT STE Fine-Tuning (fakeQuantize INT4) ===\n"
      val qpQat1 = Q.calibrateMinMax {qdtype = Q.QInt4, symmetric = true, scheme = Q.PerChannel 0} w1
      val qpQat2 = Q.calibrateMinMax {qdtype = Q.QInt4, symmetric = true, scheme = Q.PerChannel 0} w2

      fun qatLossFn (vt : real PT.var_tree) : A.f64 =
        let
          val vw1 = Q.fakeQuantize qpQat1 (PT.lookupVar (vt, "w1"))
          val vb1 = PT.lookupVar (vt, "b1")
          val vw2 = Q.fakeQuantize qpQat2 (PT.lookupVar (vt, "w2"))
          val vb2 = PT.lookupVar (vt, "b2")
          val h = A.relu (A.add (A.matmul (A.const xTrain, A.transpose2d vw1), vb1))
          val logits = A.add (A.matmul (h, A.transpose2d vw2), vb2)
        in
          NnLoss.crossEntropy {
            labelSmoothing = 0.0, ignoreIndex = NONE,
            classWeights = NONE, reduction = NnLoss.Mean
          } (logits, yTrain)
        end

      val qatOptim = Opt.adamW {lr = 0.01, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0}
      val qatSt0 = Opt.init qatOptim trained
      val (qatLoss0, _) = PT.valueAndGradTree qatLossFn trained

      fun qatLoop (step, p, st) =
        if step >= 15 then p
        else
          let
            val (_, grads) = PT.valueAndGradTree qatLossFn p
            val (p', st') = Opt.step qatOptim (grads, p, st)
          in
            qatLoop (step + 1, p', st')
          end

      val qatTrained = qatLoop (0, trained, qatSt0)
      val (qatLossEnd, _) = PT.valueAndGradTree qatLossFn qatTrained
      val w1QatDq = Q.dequantize D.f64 (Q.quantize qpQat1 (PT.lookup (qatTrained, "w1")))
      val w2QatDq = Q.dequantize D.f64 (Q.quantize qpQat2 (PT.lookup (qatTrained, "w2")))
      val logitsQat = forwardMlp (w1QatDq, PT.lookup (qatTrained, "b1"),
                                  w2QatDq, PT.lookup (qatTrained, "b2"), xTest)
      val accQat = accuracy (logitsQat, yTest)
      val _ = print ("  QAT-I4 | loss: " ^ fmt 4 (T.item qatLoss0) ^ " -> " ^ fmt 5 (T.item qatLossEnd)
                     ^ " | acc=" ^ fmt 2 (accQat * 100.0) ^ "%\n")
      val () = need (T.item qatLossEnd <= T.item qatLoss0, "QAT STE loss did not improve")
      val () = need (accQat >= 0.99, "QAT INT4 test accuracy < 100%")

      val _ = print "=== 4. GGUF Q4_K / Q6_K / TQ2_0 Fused GgufQuant.matMul ===\n"
      fun evalGguf (label : string, qt : GQ.ggml_type) : real =
        let
          val qw1 = GQ.quantize qt w1F32
          val hPre = GQ.matMul (qw1, xTestF32)
          val hAct = T.maximum (T.add (hPre, b1F32), T.zeros D.f32 [16, hidDim])
          (* Compare fused matMul against FP32 matmul on layer 1 + full MLP *)
          val refHPre = Blas.matmul (xTestF32, T.transpose2d w1F32)
          val hRmse = rmse (T.cast D.f64 refHPre, T.cast D.f64 hPre)
          val logitsG = T.add (Blas.matmul (hAct, T.transpose2d w2F32), b2F32)
          val accG = accuracy (T.cast D.f64 logitsG, yTest)
          val nBytes = Word8Vector.length (#bytes qw1)
          val ratio = Real.fromInt w1BytesF32 / Real.fromInt nBytes
          val _ = print ("  " ^ label ^ " | acc=" ^ fmt 2 (accG * 100.0) ^ "% | h1_rmse=" ^ fmt 6 hRmse
                         ^ " | w1_bytes=" ^ Int.toString nBytes
                         ^ " (" ^ fmt 2 ratio ^ "x vs FP32)\n")
        in
          need (accG >= 0.99, label ^ " accuracy < 100%");
          hRmse
        end

      val rQ6k = evalGguf ("GGUF-Q6_K ", GQ.Q6_K)
      val rQ4k = evalGguf ("GGUF-Q4_K ", GQ.Q4_K)
      val rTq2 = evalGguf ("GGUF-TQ2_0", GQ.TQ2_0)
    in
      need (rQ6k < 0.05 andalso rQ4k < 0.2 andalso rTq2 < 2.0, "GGUF fused matMul error exceeded bounds")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: quantization_ptq_qat [--out DIR] [-h|--help]\n"
    | Run => (runExample (); print "quantization_ptq_qat OK!\n")
end
