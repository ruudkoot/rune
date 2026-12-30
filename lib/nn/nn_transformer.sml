(* Transformer encoder/decoder layers and multi-layer stacks with Pre/Post-Norm,
   LayerNorm/RMSNorm, GQA/MQA, RoPE/ALiBi, SwiGLU/GeGLU FFN, and KV-cache.

   Implements: NN_TRANSFORMER *)
structure NnTransformer :> NN_TRANSFORMER =
struct
  structure A = Autograd

  datatype norm_kind = NormLayer | NormRms
  datatype ffn_activation = FfnRelu | FfnGelu | FfnSilu | FfnSwiglu | FfnGeglu

  type layer_config = {
    dModel : int,
    nHead : int,
    nKvHead : int,
    dimFeedforward : int,
    dropout : real,
    normKind : norm_kind,
    activation : ffn_activation,
    preNorm : bool,
    bias : bool,
    eps : real,
    causal : bool,
    slidingWindow : int option,
    rope : NnAttention.rope_cache option,
    useAlibi : bool
  }

  fun validateLayerCfg (opName : string, cfg : layer_config) : unit =
    if #dModel cfg <= 0 orelse #nHead cfg <= 0 orelse #nKvHead cfg <= 0
       orelse #dimFeedforward cfg <= 0 then
      NnError.argError (opName, "dModel, nHead, nKvHead, and dimFeedforward must be positive")
    else if #dModel cfg mod #nHead cfg <> 0 then
      NnError.argError (opName, "dModel must be divisible by nHead")
    else if #nHead cfg mod #nKvHead cfg <> 0 then
      NnError.argError (opName, "nHead must be divisible by nKvHead")
    else if not (Real.isFinite (#dropout cfg))
            orelse #dropout cfg < 0.0 orelse #dropout cfg >= 1.0 then
      NnError.argError (opName, "dropout must be in [0.0, 1.0)")
    else if not (Real.isFinite (#eps cfg)) orelse #eps cfg <= 0.0 then
      NnError.argError (opName, "eps must be finite and positive")
    else
      case #slidingWindow cfg of
        NONE => ()
      | SOME w =>
          if w <= 0 then NnError.argError (opName, "slidingWindow must be positive")
          else ()

  fun makeNorm (cfg : layer_config) : ('a, unit) NnLayer.module =
    case #normKind cfg of
      NormLayer =>
        NnNorm.layerNorm {normalizedShape = [#dModel cfg], eps = #eps cfg, elementwiseAffine = true}
    | NormRms =>
        NnNorm.rmsNorm {normalizedShape = [#dModel cfg], eps = #eps cfg,
                        elementwiseAffine = true, offset = 0.0}

  fun applyFfnAct (act : ffn_activation) (x : 'a A.var) : 'a A.var =
    case act of
      FfnRelu => NnActivation.relu x
    | FfnGelu => NnActivation.gelu x
    | FfnSilu => NnActivation.silu x
    | FfnSwiglu => NnActivation.swiglu x
    | FfnGeglu => NnActivation.geglu x

  fun ffnHiddenDim (cfg : layer_config) : int =
    case #activation cfg of
      FfnSwiglu => 2 * #dimFeedforward cfg
    | FfnGeglu => 2 * #dimFeedforward cfg
    | _ => #dimFeedforward cfg

  fun makeSelfAttnCfg (cfg : layer_config) : NnAttention.mha_config = {
    embedDim = #dModel cfg,
    numHeads = #nHead cfg,
    numKvHeads = #nKvHead cfg,
    bias = #bias cfg,
    causal = #causal cfg,
    dropoutP = #dropout cfg,
    slidingWindow = #slidingWindow cfg,
    rope = #rope cfg,
    useAlibi = #useAlibi cfg
  }

  fun makeCrossAttnCfg (cfg : layer_config) : NnAttention.mha_config = {
    embedDim = #dModel cfg,
    numHeads = #nHead cfg,
    numKvHeads = #nKvHead cfg,
    bias = #bias cfg,
    causal = false,
    dropoutP = #dropout cfg,
    slidingWindow = NONE,
    rope = NONE,
    useAlibi = false
  }

  fun runFfn (lin1 : ('a, unit) NnLayer.module, lin2 : ('a, unit) NnLayer.module,
              act : ffn_activation, dropP : real,
              vt : 'a ParamTree.var_tree, ctx : NnContext.t, x : 'a A.var)
    : 'a A.var * NnContext.t =
    let
      val (h0, (), ctx1) = #apply lin1 (ParamTree.subVarTree "linear1" vt, (), ctx, x)
      val h1 = applyFfnAct act h0
      val (h2, ctx2) = NnLayer.dropoutFn dropP (ctx1, h1)
      val (out, (), ctx3) = #apply lin2 (ParamTree.subVarTree "linear2" vt, (), ctx2, h2)
    in
      (out, ctx3)
    end

  fun transformerEncoderLayer (cfg : layer_config) =
    let
      val opName = "NnTransformer.transformerEncoderLayer"
      val () = validateLayerCfg (opName, cfg)
      val selfAttn = NnAttention.multiHeadAttention (makeSelfAttnCfg cfg)
      val norm1 = makeNorm cfg
      val norm2 = makeNorm cfg
      val lin1 = NnLayer.linear {inFeatures = #dModel cfg,
                                 outFeatures = ffnHiddenDim cfg, bias = #bias cfg}
      val lin2 = NnLayer.linear {inFeatures = #dimFeedforward cfg,
                                 outFeatures = #dModel cfg, bias = #bias cfg}

      fun initFn dt g0 =
        let
          val (ap, g1) = #init selfAttn dt g0
          val (n1, (), g2) = #init norm1 dt g1
          val (n2, (), g3) = #init norm2 dt g2
          val (l1, (), g4) = #init lin1 dt g3
          val (l2, (), g5) = #init lin2 dt g4
          val pt =
            List.foldl ParamTree.merge ParamTree.empty [
              ParamTree.prefix "self_attn" ap,
              ParamTree.prefix "norm1" n1,
              ParamTree.prefix "norm2" n2,
              ParamTree.prefix "linear1" l1,
              ParamTree.prefix "linear2" l2
            ]
        in
          (pt, g5)
        end

      fun applyFn (vt, kvOpt, ctx0, {src, mask, posOffset}) =
        if #preNorm cfg then
          let
            val (xNorm1, (), ctx1) = #apply norm1 (ParamTree.subVarTree "norm1" vt, (), ctx0, src)
            val (attnOut, nextKv, ctx2) =
              #apply selfAttn (ParamTree.subVarTree "self_attn" vt, kvOpt, ctx1,
                               {query = xNorm1, key = xNorm1, value = xNorm1,
                                mask = mask, posOffset = posOffset})
            val (attnDrop, ctx3) = NnLayer.dropoutFn (#dropout cfg) (ctx2, attnOut)
            val h1 = A.add (src, attnDrop)
            val (hNorm2, (), ctx4) = #apply norm2 (ParamTree.subVarTree "norm2" vt, (), ctx3, h1)
            val (ffnOut, ctx5) = runFfn (lin1, lin2, #activation cfg, #dropout cfg, vt, ctx4, hNorm2)
            val (ffnDrop, ctx6) = NnLayer.dropoutFn (#dropout cfg) (ctx5, ffnOut)
          in
            (A.add (h1, ffnDrop), nextKv, ctx6)
          end
        else
          let
            val (attnOut, nextKv, ctx1) =
              #apply selfAttn (ParamTree.subVarTree "self_attn" vt, kvOpt, ctx0,
                               {query = src, key = src, value = src,
                                mask = mask, posOffset = posOffset})
            val (attnDrop, ctx2) = NnLayer.dropoutFn (#dropout cfg) (ctx1, attnOut)
            val (h1, (), ctx3) =
              #apply norm1 (ParamTree.subVarTree "norm1" vt, (), ctx2, A.add (src, attnDrop))
            val (ffnOut, ctx4) = runFfn (lin1, lin2, #activation cfg, #dropout cfg, vt, ctx3, h1)
            val (ffnDrop, ctx5) = NnLayer.dropoutFn (#dropout cfg) (ctx4, ffnOut)
            val (h2, (), ctx6) =
              #apply norm2 (ParamTree.subVarTree "norm2" vt, (), ctx5, A.add (h1, ffnDrop))
          in
            (h2, nextKv, ctx6)
          end
    in
      {init = initFn, apply = applyFn}
    end

  fun transformerEncoderLayerModule (cfg : layer_config)
    : ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module =
    let
      val blk = transformerEncoderLayer cfg
    in
      {
        init = (fn dt => fn g =>
          let val (pt, g') = #init blk dt g
          in (pt, NONE, g') end),
        apply = (fn (vt, kvOpt, ctx, x) =>
          let
            val posOffset =
              case kvOpt of
                NONE => 0
              | SOME (kPrev, _) =>
                  case Tensor.shape kPrev of
                    [_, _, kl, _] => kl
                  | _ => NnError.shapeError ("NnTransformer.transformerEncoderLayerModule",
                           "KV-cache key must be 4-D [B, H_kv, L, D]")
            val (y, nextKv, ctx') =
              #apply blk (vt, kvOpt, ctx, {src = x, mask = NONE, posOffset = posOffset})
            val outState = if NnContext.isTrain ctx then NONE else nextKv
          in
            (y, outState, ctx')
          end)
      }
    end

  fun transformerDecoderLayer (cfg : layer_config) =
    let
      val opName = "NnTransformer.transformerDecoderLayer"
      val () = validateLayerCfg (opName, cfg)
      val selfAttn = NnAttention.multiHeadAttention (makeSelfAttnCfg cfg)
      val crossAttn = NnAttention.multiHeadAttention (makeCrossAttnCfg cfg)
      val norm1 = makeNorm cfg
      val norm2 = makeNorm cfg
      val norm3 = makeNorm cfg
      val lin1 = NnLayer.linear {inFeatures = #dModel cfg,
                                 outFeatures = ffnHiddenDim cfg, bias = #bias cfg}
      val lin2 = NnLayer.linear {inFeatures = #dimFeedforward cfg,
                                 outFeatures = #dModel cfg, bias = #bias cfg}

      fun initFn dt g0 =
        let
          val (sa, g1) = #init selfAttn dt g0
          val (ca, g2) = #init crossAttn dt g1
          val (n1, (), g3) = #init norm1 dt g2
          val (n2, (), g4) = #init norm2 dt g3
          val (n3, (), g5) = #init norm3 dt g4
          val (l1, (), g6) = #init lin1 dt g5
          val (l2, (), g7) = #init lin2 dt g6
          val pt =
            List.foldl ParamTree.merge ParamTree.empty [
              ParamTree.prefix "self_attn" sa,
              ParamTree.prefix "cross_attn" ca,
              ParamTree.prefix "norm1" n1,
              ParamTree.prefix "norm2" n2,
              ParamTree.prefix "norm3" n3,
              ParamTree.prefix "linear1" l1,
              ParamTree.prefix "linear2" l2
            ]
        in
          (pt, g7)
        end

      fun applyFn (vt, kvOpt, ctx0, {tgt, memory, tgtMask, memoryMask, posOffset}) =
        if #preNorm cfg then
          let
            val (tNorm1, (), ctx1) = #apply norm1 (ParamTree.subVarTree "norm1" vt, (), ctx0, tgt)
            val (saOut, nextKv, ctx2) =
              #apply selfAttn (ParamTree.subVarTree "self_attn" vt, kvOpt, ctx1,
                               {query = tNorm1, key = tNorm1, value = tNorm1,
                                mask = tgtMask, posOffset = posOffset})
            val (saDrop, ctx3) = NnLayer.dropoutFn (#dropout cfg) (ctx2, saOut)
            val h1 = A.add (tgt, saDrop)

            val (hNorm2, (), ctx4) = #apply norm2 (ParamTree.subVarTree "norm2" vt, (), ctx3, h1)
            val (caOut, _, ctx5) =
              #apply crossAttn (ParamTree.subVarTree "cross_attn" vt, NONE, ctx4,
                                {query = hNorm2, key = memory, value = memory,
                                 mask = memoryMask, posOffset = 0})
            val (caDrop, ctx6) = NnLayer.dropoutFn (#dropout cfg) (ctx5, caOut)
            val h2 = A.add (h1, caDrop)

            val (hNorm3, (), ctx7) = #apply norm3 (ParamTree.subVarTree "norm3" vt, (), ctx6, h2)
            val (ffnOut, ctx8) = runFfn (lin1, lin2, #activation cfg, #dropout cfg, vt, ctx7, hNorm3)
            val (ffnDrop, ctx9) = NnLayer.dropoutFn (#dropout cfg) (ctx8, ffnOut)
          in
            (A.add (h2, ffnDrop), nextKv, ctx9)
          end
        else
          let
            val (saOut, nextKv, ctx1) =
              #apply selfAttn (ParamTree.subVarTree "self_attn" vt, kvOpt, ctx0,
                               {query = tgt, key = tgt, value = tgt,
                                mask = tgtMask, posOffset = posOffset})
            val (saDrop, ctx2) = NnLayer.dropoutFn (#dropout cfg) (ctx1, saOut)
            val (h1, (), ctx3) =
              #apply norm1 (ParamTree.subVarTree "norm1" vt, (), ctx2, A.add (tgt, saDrop))

            val (caOut, _, ctx4) =
              #apply crossAttn (ParamTree.subVarTree "cross_attn" vt, NONE, ctx3,
                                {query = h1, key = memory, value = memory,
                                 mask = memoryMask, posOffset = 0})
            val (caDrop, ctx5) = NnLayer.dropoutFn (#dropout cfg) (ctx4, caOut)
            val (h2, (), ctx6) =
              #apply norm2 (ParamTree.subVarTree "norm2" vt, (), ctx5, A.add (h1, caDrop))

            val (ffnOut, ctx7) = runFfn (lin1, lin2, #activation cfg, #dropout cfg, vt, ctx6, h2)
            val (ffnDrop, ctx8) = NnLayer.dropoutFn (#dropout cfg) (ctx7, ffnOut)
            val (h3, (), ctx9) =
              #apply norm3 (ParamTree.subVarTree "norm3" vt, (), ctx8, A.add (h2, ffnDrop))
          in
            (h3, nextKv, ctx9)
          end
    in
      {init = initFn, apply = applyFn}
    end

  fun transformerEncoder {numLayers : int, finalNorm : bool, layer : layer_config} =
    let
      val opName = "NnTransformer.transformerEncoder"
      val () =
        if numLayers <= 0 then NnError.argError (opName, "numLayers must be positive")
        else validateLayerCfg (opName, layer)
      val blk = transformerEncoderLayer layer
      val normMod = makeNorm layer

      fun initFn dt g0 =
        let
          fun loop (l, accTree, g) =
            if l >= numLayers then (accTree, g)
            else
              let
                val (lp, g') = #init blk dt g
                val pfx = ParamTree.prefix ("layers." ^ Int.toString l) lp
              in
                loop (l + 1, ParamTree.merge (accTree, pfx), g')
              end
          val (layersTree, g1) = loop (0, ParamTree.empty, g0)
        in
          if finalNorm then
            let val (np, (), g2) = #init normMod dt g1
            in (ParamTree.merge (layersTree, ParamTree.prefix "norm" np), g2) end
          else (layersTree, g1)
        end

      fun applyFn (vt, kvListOpt, ctx0, {src, mask, posOffset}) =
        let
          val kvs =
            case kvListOpt of
              NONE => List.tabulate (numLayers, fn _ => NONE)
            | SOME xs =>
                if List.length xs = numLayers then xs
                else NnError.argError (opName, "kvCache list length must match numLayers")
          fun loop (_, [], curCtx, curX, accKvs) = (curX, List.rev accKvs, curCtx)
            | loop (l, kv :: rest, curCtx, curX, accKvs) =
                let
                  val subVt = ParamTree.subVarTree ("layers." ^ Int.toString l) vt
                  val (y, nextKv, nextCtx) =
                    #apply blk (subVt, kv, curCtx,
                                {src = curX, mask = mask, posOffset = posOffset})
                in
                  loop (l + 1, rest, nextCtx, y, nextKv :: accKvs)
                end
          val (out0, nextKvs, ctx1) = loop (0, kvs, ctx0, src, [])
        in
          if finalNorm then
            let val (out1, (), ctx2) = #apply normMod (ParamTree.subVarTree "norm" vt, (), ctx1, out0)
            in (out1, nextKvs, ctx2) end
          else (out0, nextKvs, ctx1)
        end
    in
      {init = initFn, apply = applyFn}
    end

  fun transformerDecoder {numLayers : int, finalNorm : bool, layer : layer_config} =
    let
      val opName = "NnTransformer.transformerDecoder"
      val () =
        if numLayers <= 0 then NnError.argError (opName, "numLayers must be positive")
        else validateLayerCfg (opName, layer)
      val blk = transformerDecoderLayer layer
      val normMod = makeNorm layer

      fun initFn dt g0 =
        let
          fun loop (l, accTree, g) =
            if l >= numLayers then (accTree, g)
            else
              let
                val (lp, g') = #init blk dt g
                val pfx = ParamTree.prefix ("layers." ^ Int.toString l) lp
              in
                loop (l + 1, ParamTree.merge (accTree, pfx), g')
              end
          val (layersTree, g1) = loop (0, ParamTree.empty, g0)
        in
          if finalNorm then
            let val (np, (), g2) = #init normMod dt g1
            in (ParamTree.merge (layersTree, ParamTree.prefix "norm" np), g2) end
          else (layersTree, g1)
        end

      fun applyFn (vt, kvListOpt, ctx0, {tgt, memory, tgtMask, memoryMask, posOffset}) =
        let
          val kvs =
            case kvListOpt of
              NONE => List.tabulate (numLayers, fn _ => NONE)
            | SOME xs =>
                if List.length xs = numLayers then xs
                else NnError.argError (opName, "kvCache list length must match numLayers")
          fun loop (_, [], curCtx, curX, accKvs) = (curX, List.rev accKvs, curCtx)
            | loop (l, kv :: rest, curCtx, curX, accKvs) =
                let
                  val subVt = ParamTree.subVarTree ("layers." ^ Int.toString l) vt
                  val (y, nextKv, nextCtx) =
                    #apply blk (subVt, kv, curCtx,
                                {tgt = curX, memory = memory, tgtMask = tgtMask,
                                 memoryMask = memoryMask, posOffset = posOffset})
                in
                  loop (l + 1, rest, nextCtx, y, nextKv :: accKvs)
                end
          val (out0, nextKvs, ctx1) = loop (0, kvs, ctx0, tgt, [])
        in
          if finalNorm then
            let val (out1, (), ctx2) = #apply normMod (ParamTree.subVarTree "norm" vt, (), ctx1, out0)
            in (out1, nextKvs, ctx2) end
          else (out0, nextKvs, ctx1)
        end
    in
      {init = initFn, apply = applyFn}
    end
end
