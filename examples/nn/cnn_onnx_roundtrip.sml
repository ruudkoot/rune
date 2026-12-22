(* Standalone Rune-only example:
   Trains a Conv2d + BatchNorm2d + ReLU + MaxPool2d + Flatten + Linear classifier
   on synthetic 2-D geometric patterns (horizontal vs vertical bars), exports
   to .onnx via OnnxExport.exportSequential, optimizes at OnnxOpt.O2 (fusing
   Conv + BatchNormalization), encodes/decodes via Onnx, executes via
   OnnxRuntime.run, and asserts exact F64 logit parity (< 1e-12). *)
structure CnnOnnxRoundtripExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure PT = ParamTree
  structure L = NnLayer
  structure C = NnContext
  structure Opt = NnOptim

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cnn_onnx_roundtrip failed: " ^ msg)

  fun fmt (digits : int) (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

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

  (* Generate [N, 1, 8, 8] synthetic 2-D geometric bars:
     class 0 = horizontal bars at row r0, class 1 = vertical bars at col c0 *)
  fun makePatternDataset (nSamples : int, seedOffset : int) : T.f64 * T.i64 =
    let
      val x = T.tabulate D.f64 ([nSamples, 1, 8, 8], fn [i, _, r, c] =>
        let
          val cls = i mod 2
          val shift = ((i div 2 + seedOffset) mod 4) + 2
          val bg = Real.fromInt ((i * 7 + r * 3 + c * 5) mod 11) * 0.015
        in
          if cls = 0 then
            (if r = shift orelse r = shift + 1 then 1.0 + bg else bg)
          else
            (if c = shift orelse c = shift + 1 then 1.0 + bg else bg)
        end
        | _ => 0.0)
      val y = T.tabulate D.i64 ([nSamples], fn [i] => Int64.fromInt (i mod 2) | _ => 0)
    in
      (x, y)
    end

  fun accuracy (logits : T.f64, targets : T.i64) : real =
    let
      val n = List.hd (T.shape logits)
      val preds = T.argmax {axis = SOME 1, keepdims = false} logits
      fun count (i, ok) =
        if i >= n then ok
        else
          let
            val p = T.get (preds, [i])
            val t = T.get (targets, [i])
          in
            count (i + 1, if p = t then ok + 1 else ok)
          end
    in
      Real.fromInt (count (0, 0)) / Real.fromInt n
    end

  fun runExample () : unit =
    let
      val _ = print "=== 1. Train Conv2d + BatchNorm2d + MaxPool2d + Linear Classifier ===\n"
      val model =
        L.sequentialState [
          L.liftUnit (NnConv.conv2d {
            inChannels = 1, outChannels = 4, kernelSize = (3, 3),
            stride = (1, 1), padding = (1, 1), dilation = (1, 1),
            groups = 1, bias = true
          }),
          NnNorm.batchNorm2d {numFeatures = 4, eps = 1.0e~5, momentum = 0.2, affine = true},
          L.liftUnit (NnActivation.stateless NnActivation.relu),
          L.liftUnit (NnConv.maxPool2d {
            kernel = (2, 2), stride = (2, 2), padding = (0, 0),
            dilation = (1, 1), ceilMode = false
          }),
          L.liftUnit (L.flatten {startAxis = 1, endAxis = ~1}),
          L.liftUnit (L.linear {inFeatures = 64, outFeatures = 2, bias = true})
        ]

      val g0 = Random.fromSeed 0wx424242
      val (params0, states0, g1) = #init model D.f64 g0
      val (trainX, trainY) = makePatternDataset (16, 0)
      val (testX, testY) = makePatternDataset (4, 1)

      val optim = Opt.adamW {lr = 0.08, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 1.0e~4}
      val optSt0 = Opt.init optim params0
      val ctx0 = C.train g1

      fun trainLoop (step, p, sts, optSt, ctx, firstLossOpt) =
        if step >= 30 then (p, sts, Option.valOf firstLossOpt, 0.0)
        else
          let
            val nextStsRef = ref sts
            val nextCtxRef = ref ctx
            val (lossT, grads) = PT.valueAndGradTree (fn vt =>
              let
                val (logits, sts', ctx') = #apply model (vt, sts, ctx, A.const trainX)
                val () = nextStsRef := sts'
                val () = nextCtxRef := ctx'
              in
                NnLoss.crossEntropy {
                  labelSmoothing = 0.0, ignoreIndex = NONE,
                  classWeights = NONE, reduction = NnLoss.Mean
                } (logits, trainY)
              end) p
            val lVal = T.item lossT
            val firstL = case firstLossOpt of NONE => lVal | SOME x => x
            val (p', optSt') = Opt.step optim (grads, p, optSt)
          in
            if step = 29 then (p', !nextStsRef, firstL, lVal)
            else trainLoop (step + 1, p', !nextStsRef, optSt', !nextCtxRef, SOME firstL)
          end

      val (trainedParams, trainedStates, loss0, lossEnd) =
        trainLoop (0, params0, states0, optSt0, ctx0, NONE)

      val evalCtx = C.eval (Random.fromSeed 0w1)
      val (runeLogitsVar, _, _) =
        #apply model (PT.constVarTree trainedParams, trainedStates, evalCtx, A.const testX)
      val runeLogits = A.primal runeLogitsVar
      val testAcc = accuracy (runeLogits, testY)
      val _ = print ("  Training loss: " ^ fmt 4 loss0 ^ " -> " ^ fmt 5 lossEnd
                     ^ ", test acc = " ^ fmt 2 (testAcc * 100.0) ^ "%\n")
      val () = need (lossEnd < loss0 * 0.25 andalso lossEnd < 0.15, "CNN training loss did not converge")
      val () = need (testAcc >= 0.99, "CNN test accuracy < 100%")

      val _ = print "=== 2. ONNX Export + O2 Fusion + File Roundtrip + OnnxRuntime Parity ===\n"
      val bnState = List.nth (trainedStates, 1)
      val runMean = DynTensor.F64 (PT.lookup (bnState, "running_mean"))
      val runVar = DynTensor.F64 (PT.lookup (bnState, "running_var"))
      val specs = [
        OnnxExport.SpecConv2d {
          inChannels = 1, outChannels = 4, kernelSize = (3, 3),
          stride = (1, 1), padding = (1, 1), dilation = (1, 1),
          groups = 1, bias = true
        },
        OnnxExport.SpecBatchNorm2d {
          numFeatures = 4, eps = 1.0e~5, affine = true,
          runningMean = runMean, runningVar = runVar
        },
        OnnxExport.SpecRelu,
        OnnxExport.SpecMaxPool2d {
          kernel = (2, 2), stride = (2, 2), padding = (0, 0),
          dilation = (1, 1), ceilMode = false
        },
        OnnxExport.SpecFlatten {startAxis = 1, endAxis = ~1},
        OnnxExport.SpecLinear {inFeatures = 64, outFeatures = 2, bias = true}
      ]
      val rawModel =
        OnnxExport.exportSequential {
          opset = 17, modelName = "pattern_cnn", inputName = "input",
          inputShape = [4, 1, 8, 8], dtype = Onnx.DT_DOUBLE
        } specs trainedParams

      val optModel = OnnxOpt.optimize OnnxOpt.O2 rawModel
      val rawNodes = case #graph rawModel of SOME g => List.length (#node g) | NONE => 0
      val optNodes = case #graph optModel of SOME g => List.length (#node g) | NONE => 0

      val lim = NnLimits.defaultLimits
      val encodedBytes = Onnx.encode optModel
      val decodedMem = Onnx.decode lim encodedBytes
      val ortOutputs =
        withTempDir (fn tmpDir =>
          let
            val onnxPath = OS.Path.concat (tmpDir, "pattern_cnn.onnx")
            val () = Onnx.writeFile (onnxPath, decodedMem)
            val loaded = Onnx.readFile lim onnxPath
            val sess = OnnxRuntime.createSession lim loaded
          in
            OnnxRuntime.run sess [("input", DynTensor.F64 testX)]
          end)
      val ortLogits =
        case ortOutputs of
          [(_, dt)] => DynTensor.unpackExn D.f64 dt
        | _ => raise Fail "unexpected ONNXRuntime output count"
      val maxDiff = T.item (T.max {axes = NONE, keepdims = false}
                              (T.abs (T.sub (runeLogits, ortLogits))))
      val _ = print ("  ONNX nodes raw=" ^ Int.toString rawNodes
                     ^ " -> O2-fused=" ^ Int.toString optNodes
                     ^ ", bytes=" ^ Int.toString (Word8Vector.length encodedBytes)
                     ^ ", max |Rune - ORT| = " ^ fmt 14 maxDiff ^ "\n")
    in
      need (optNodes < rawNodes, "OnnxOpt.O2 should fuse Conv+BN or reduce nodes");
      need (maxDiff < 1.0e~12, "ONNXRuntime logit parity exceeded 1e-12")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: cnn_onnx_roundtrip [--out DIR] [-h|--help]\n"
    | Run => (runExample (); print "cnn_onnx_roundtrip OK!\n")
end
