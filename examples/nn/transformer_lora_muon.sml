(* Standalone Rune-only example:
   1. Pre-trains a tiny causal RoPE + GQA + SwiGLU Transformer with
      NnOptim.multiTransform (Muon on 2-D hidden weights + AdamW on
      embeddings/norms) + NnSched.cosineWarmup.
   2. Saves a .safetensors + JSON checkpoint via NnCheckpoint.save and reloads it.
   3. Attaches NnLora adapters, fine-tunes only LoRA leaves (NnLora.freezeBase),
      merges weights (NnLora.mergeWeights), and verifies bit-identical merged
      inference. *)
structure TransformerLoraMuonExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure PT = ParamTree
  structure L = NnLayer
  structure Att = NnAttention
  structure Tr = NnTransformer
  structure Lora = NnLora
  structure C = NnContext
  structure Opt = NnOptim

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("transformer_lora_muon failed: " ^ msg)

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

  fun runExample () : unit =
    let
      val vocabSize = 8
      val dModel = 16
      val nHead = 4
      val nKvHead = 2
      val headDim = dModel div nHead
      val seqLen = 6
      val dimFfn = 32
      val loraRank = 4
      val loraAlpha = 8.0

      val rope = Att.ropeCache {
        headDim = headDim, rotaryDim = NONE, maxSeqLen = 16,
        base = 10000.0, layout = Att.SplitHalf, scaling = Att.Standard
      }
      val embMod = L.embedding {numEmbeddings = vocabSize, embeddingDim = dModel, paddingIdx = NONE}
      val trMod = Tr.transformerEncoder {
        numLayers = 1,
        finalNorm = true,
        layer = {
          dModel = dModel, nHead = nHead, nKvHead = nKvHead,
          dimFeedforward = dimFfn, dropout = 0.0,
          normKind = Tr.NormRms, activation = Tr.FfnSwiglu,
          preNorm = true, bias = false, eps = 1.0e~5,
          causal = true, slidingWindow = NONE, rope = SOME rope, useAlibi = false
        }
      }
      val headLin = L.linear {inFeatures = dModel, outFeatures = vocabSize, bias = false}

      val g0 = Random.fromSeed 0wx515151
      val (pEmb, g1) = #init embMod D.f64 g0
      val (pTr, g2) = #init trMod D.f64 g1
      val (pHead, _, g3) = #init headLin D.f64 g2
      val preParams0 = PT.merge (PT.prefix "emb" pEmb,
                         PT.merge (PT.prefix "tr" pTr, PT.prefix "head" pHead))

      (* Pretraining corpus: cyclic token shift (0->1->2->3->0..., 4->5->6->7->4...) *)
      val preInputs = T.fromList D.i64 ([2, seqLen], List.map Int64.fromInt [
        0, 1, 2, 3, 0, 1,
        4, 5, 6, 7, 4, 5
      ])
      val preTargets = T.fromList D.i64 ([2 * seqLen], List.map Int64.fromInt [
        1, 2, 3, 0, 1, 2,
        5, 6, 7, 4, 5, 6
      ])

      fun forwardBase (vt : real PT.var_tree, ctx : C.t, tokens : T.i64) : A.f64 * C.t =
        let
          val xEmb = #lookup embMod (PT.subVarTree "emb" vt, tokens)
          val (hOut, _, ctx1) = #apply trMod (PT.subVarTree "tr" vt, NONE, ctx,
                                              {src = xEmb, mask = NONE, posOffset = 0})
          val (logits, (), ctx2) = #apply headLin (PT.subVarTree "head" vt, (), ctx1, hOut)
        in
          (logits, ctx2)
        end

      fun preLossFn (ctx : C.t) (vt : real PT.var_tree) : A.f64 =
        let
          val (logits, _) = forwardBase (vt, ctx, preInputs)
          val flatLogits = A.reshape (logits, [2 * seqLen, vocabSize])
        in
          NnLoss.crossEntropy {
            labelSmoothing = 0.0, ignoreIndex = NONE,
            classWeights = NONE, reduction = NnLoss.Mean
          } (flatLogits, preTargets)
        end

      val _ = print "=== 1. Pre-train Causal RoPE+GQA+SwiGLU Transformer (Muon + AdamW + cosineWarmup) ===\n"
      fun selectOptim (k : string) : string =
        if String.isPrefix "emb." k
           orelse String.isSubstring "norm" k
           orelse String.isSuffix ".bias" k
        then "adamw"
        else "muon"

      val preSteps = 24
      val lrSched = NnSched.cosineWarmup {
        warmupSteps = 4, totalSteps = preSteps, baseLr = 0.05, minLr = 0.005
      }
      val preOptim = Opt.chain [
        Opt.multiTransform selectOptim [
          ("muon", Opt.muon {lr = 1.0, momentum = 0.85, nesterov = true, nsSteps = 5, weightDecay = 0.0}),
          ("adamw", Opt.adamW {lr = 1.0, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 1.0e~4})
        ],
        Opt.scaleBySchedule lrSched
      ]
      val preOptSt0 = Opt.init preOptim preParams0
      val ctxPre = C.train g3

      fun preTrainLoop (step, p, optSt, firstLossOpt) =
        let
          val (lossT, grads) = PT.valueAndGradTree (preLossFn ctxPre) p
          val lVal = T.item lossT
          val firstL = case firstLossOpt of NONE => lVal | SOME x => x
        in
          if step >= preSteps then (p, firstL, lVal)
          else
            let val (p', optSt') = Opt.step preOptim (grads, p, optSt)
            in preTrainLoop (step + 1, p', optSt', SOME firstL) end
        end

      val (preTrained, preL0, preLEnd) = preTrainLoop (0, preParams0, preOptSt0, NONE)
      val _ = print ("  Pre-train loss: " ^ fmt 4 preL0 ^ " -> " ^ fmt 5 preLEnd ^ "\n")
      val () = need (preLEnd < preL0 * 0.25 andalso preLEnd < 0.3, "pre-training loss did not converge")

      val _ = print "=== 2. Save & Reload Checkpoint via NnCheckpoint (.safetensors + JSON) ===\n"
      val lim = NnLimits.defaultLimits
      val reloadedPre =
        withTempDir (fn tmpDir =>
          let
            val ckptPath = OS.Path.concat (tmpDir, "tiny_rope_gqa")
            val () = NnCheckpoint.save {
              path = ckptPath,
              params = preTrained,
              metadata = [("arch", Json.String "rope_gqa_swiglu"), ("optimizer", Json.String "muon+adamw")],
              epoch = 1,
              step = preSteps
            }
            val loaded = NnCheckpoint.load lim D.f64 ckptPath
            val () = need (#epoch loaded = 1 andalso #step loaded = preSteps, "checkpoint epoch/step mismatch")
          in
            #params loaded
          end)

      val _ = print "=== 3. Attach NnLora Adapters, Fine-Tune Only LoRA Leaves (freezeBase) ===\n"
      val (loraA, g4) = NnInit.kaimingUniform
        {mode = NnInit.FanIn, nonlinearity = NnInit.LeakyReLU (Math.sqrt 5.0)}
        D.f64 [loraRank, dModel] (Random.fromSeed 0w999)
      val loraB = NnInit.zeros D.f64 [vocabSize, loraRank]
      val loraParams0 =
        PT.merge (reloadedPre, PT.fromList [("head.lora_A", loraA), ("head.lora_B", loraB)])

      (* Target adaptation task: reversed cyclic shift *)
      val ftInputs = T.fromList D.i64 ([2, seqLen], List.map Int64.fromInt [
        0, 1, 2, 3, 0, 1,
        4, 5, 6, 7, 4, 5
      ])
      val ftTargets = T.fromList D.i64 ([2 * seqLen], List.map Int64.fromInt [
        3, 0, 1, 2, 3, 0,
        7, 4, 5, 6, 7, 4
      ])

      fun forwardLora (vt : real PT.var_tree, ctx : C.t, tokens : T.i64) : A.f64 * C.t =
        let
          val xEmb = #lookup embMod (PT.subVarTree "emb" vt, tokens)
          val (hOut, _, ctx1) = #apply trMod (PT.subVarTree "tr" vt, NONE, ctx,
                                              {src = xEmb, mask = NONE, posOffset = 0})
          val (logits, ctx2) = Lora.loraApply {rank = loraRank, alpha = loraAlpha, dropout = 0.0}
                                 (PT.subVarTree "head" vt, ctx1, hOut)
        in
          (logits, ctx2)
        end

      fun ftLossFn (ctx : C.t) (vt : real PT.var_tree) : A.f64 =
        let
          val (logits, _) = forwardLora (vt, ctx, ftInputs)
          val flatLogits = A.reshape (logits, [2 * seqLen, vocabSize])
        in
          NnLoss.crossEntropy {
            labelSmoothing = 0.0, ignoreIndex = NONE,
            classWeights = NONE, reduction = NnLoss.Mean
          } (flatLogits, ftTargets)
        end

      val ftOptim = Opt.adamW {lr = 0.05, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0}
      val ftOptSt0 = Opt.init ftOptim loraParams0
      val ctxFt = C.train g4

      fun ftLoop (step, p, optSt, firstLossOpt) =
        let
          val (lossT, rawGrads) = PT.valueAndGradTree (ftLossFn ctxFt) p
          val grads = Lora.freezeBase rawGrads
          val lVal = T.item lossT
          val firstL = case firstLossOpt of NONE => lVal | SOME x => x
        in
          if step >= 25 then (p, firstL, lVal)
          else
            let val (p', optSt') = Opt.step ftOptim (grads, p, optSt)
            in ftLoop (step + 1, p', optSt', SOME firstL) end
        end

      val (ftParams, ftL0, ftLEnd) = ftLoop (0, loraParams0, ftOptSt0, NONE)

      (* Verify base weights did not move a single bit during LoRA fine-tuning *)
      val baseDiff =
        List.foldl (fn (k, acc) =>
          if Lora.isLoraKey k then acc
          else
            let
              val d = T.item (T.max {axes = NONE, keepdims = false}
                        (T.abs (T.sub (PT.lookup (reloadedPre, k), PT.lookup (ftParams, k)))))
            in if d > acc then d else acc end) 0.0 (PT.keys reloadedPre)

      val _ = print ("  LoRA fine-tune loss: " ^ fmt 4 ftL0 ^ " -> " ^ fmt 5 ftLEnd
                     ^ ", max base-weight drift = " ^ fmt 14 baseDiff ^ "\n")
      val () = need (ftLEnd < ftL0 * 0.3, "LoRA fine-tuning loss did not decrease")
      val () = need (Real.== (baseDiff, 0.0), "freezeBase allowed base weights to change")

      val _ = print "=== 4. Merge LoRA Weights & Verify Bit-Identical Inference ===\n"
      val mergedTree = Lora.mergeWeights {rank = loraRank, alpha = loraAlpha} ftParams
      val evalCtx = C.eval (Random.fromSeed 0w7)
      val (unmergedLogitsVar, _) = forwardLora (PT.constVarTree ftParams, evalCtx, ftInputs)
      val (mergedLogitsVar, _) = forwardBase (PT.constVarTree mergedTree, evalCtx, ftInputs)
      val mergeDiff = T.item (T.max {axes = NONE, keepdims = false}
                        (T.abs (T.sub (A.primal unmergedLogitsVar, A.primal mergedLogitsVar))))
      val _ = print ("  max |unmerged_LoRA - merged_Linear| = " ^ fmt 16 mergeDiff ^ "\n")
    in
      need (mergeDiff < 1.0e~13, "merged LoRA inference diverged from unmerged")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: transformer_lora_muon [--out DIR] [-h|--help]\n"
    | Run => (runExample (); print "transformer_lora_muon OK!\n")
end
