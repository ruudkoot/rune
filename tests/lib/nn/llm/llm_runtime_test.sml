(* libraries: test/unit random unicode io binary json tensor tensor/io nn nn/llm *)
(* Black-box acceptance tests for LlmConfig, LlmKvCache (KvF32/KvF16/KvQ8_0,
   truncateTo, slideWindow), LlmSampler (greedy/topK/topP/minP/typicalP/
   mirostatV2/grammarMask/penalties), LlmRuntime across all 10 families +
   loadGguf + loadSafetensorsDir + generate/generateText, and NnCheckpoint. *)
structure LlmRuntimeTests =
struct
  structure Cfg = LlmConfig
  structure KV = LlmKvCache
  structure Samp = LlmSampler
  structure RT = LlmRuntime
  structure Ckpt = NnCheckpoint
  structure Tok = NnTokenizer
  structure GQ = GgufQuant
  structure G = Gguf
  structure E = NnError
  structure L = NnLimits
  structure PT = ParamTree
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun f32Approx (eps, t1 : T.f32, t2 : T.f32) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, r32To64 a, r32To64 b)) (T.toList t1, T.toList t2)

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

  fun jInt n = Json.Number (if n < 0 then "-" ^ Int.toString (~n) else Int.toString n)

  fun mkF32Qt (shp : int list, seed : int) : GQ.qtensor =
    let
      val t = T.tabulate D.f32 (shp, fn idx =>
        let
          val code = List.foldl (fn (v, acc) => acc * 7 + v) seed idx
        in
          r32 (Math.sin (Real.fromInt code * 0.37) * 0.25)
        end)
    in
      GQ.quantize GQ.F32 t
    end

  fun mkOnesQt (shp : int list) : GQ.qtensor =
    GQ.quantize GQ.F32 (T.ones D.f32 shp)

  fun mkZerosQt (shp : int list) : GQ.qtensor =
    GQ.quantize GQ.F32 (T.zeros D.f32 shp)

  fun baseCfg (arch : Cfg.arch) : Cfg.t = {
    arch = arch,
    vocabSize = 8,
    hiddenSize = 8,
    intermediateSize = 12,
    numLayers = 2,
    numHeads = 2,
    numKvHeads = if arch = Cfg.Gpt2 orelse arch = Cfg.GptNeoX orelse arch = Cfg.Gemma2 then 2 else 1,
    headDim = 4,
    maxPositionEmbeddings = 16,
    rmsNormEps = 1.0e~5,
    ropeTheta = 10000.0,
    ropeLayout = NnAttention.Interleaved,
    ropeScaling = NnAttention.Standard,
    partialRotaryFactor = if arch = Cfg.GptNeoX then 0.5 else 1.0,
    slidingWindow = if arch = Cfg.Mistral orelse arch = Cfg.Gemma2 then SOME 2 else NONE,
    slidingWindowEvery = if arch = Cfg.Gemma2 then SOME 2 else NONE,
    attnLogitSoftcap = if arch = Cfg.Gemma2 then SOME 50.0 else NONE,
    finalLogitSoftcap = if arch = Cfg.Gemma2 then SOME 30.0 else NONE,
    embedScale = if arch = Cfg.Gemma orelse arch = Cfg.Gemma2 then Math.sqrt 8.0 else 1.0,
    normOffset = if arch = Cfg.Gemma orelse arch = Cfg.Gemma2 then 1.0 else 0.0,
    qkvBias = (arch = Cfg.Qwen2 orelse arch = Cfg.QwenMoe orelse arch = Cfg.Gpt2 orelse arch = Cfg.GptNeoX),
    mlpBias = (arch = Cfg.Gpt2 orelse arch = Cfg.GptNeoX),
    tieWordEmbeddings = (arch = Cfg.Gemma orelse arch = Cfg.Gemma2 orelse arch = Cfg.Gpt2),
    numExperts = case arch of Cfg.MixtralMoe => SOME 3 | Cfg.QwenMoe => SOME 2 | _ => NONE,
    numExpertsPerTok = case arch of Cfg.MixtralMoe => SOME 2 | Cfg.QwenMoe => SOME 1 | _ => NONE,
    sharedExpertIntermediateSize = if arch = Cfg.QwenMoe then SOME 12 else NONE,
    normTopkProb = true,
    parallelResidual = (arch = Cfg.GptNeoX),
    hasPrePostNorm = (arch = Cfg.Gemma2),
    bosTokenId = SOME 1,
    eosTokenIds = [2]
  }

  fun buildWeightsForCfg (cfg : Cfg.t) : (string * GQ.qtensor) list =
    let
      val v = #vocabSize cfg
      val h = #hiddenSize cfg
      val inter = #intermediateSize cfg
      val qDim = #numHeads cfg * #headDim cfg
      val kvDim = #numKvHeads cfg * #headDim cfg
      val nLayers = #numLayers cfg
      val arch = #arch cfg

      val common =
        if arch = Cfg.Gpt2 then
          [("transformer.wte.weight", mkF32Qt ([v, h], 11)),
           ("transformer.wpe.weight", mkF32Qt ([16, h], 13)),
           ("transformer.ln_f.weight", mkOnesQt [h]),
           ("transformer.ln_f.bias", mkZerosQt [h])]
        else if arch = Cfg.GptNeoX then
          [("gpt_neox.embed_in.weight", mkF32Qt ([v, h], 17)),
           ("gpt_neox.final_layer_norm.weight", mkOnesQt [h]),
           ("gpt_neox.final_layer_norm.bias", mkZerosQt [h]),
           ("output.weight", mkF32Qt ([v, h], 19))]
        else
          [("token_embd.weight", mkF32Qt ([v, h], 23)),
           ("output_norm.weight", mkOnesQt [h])]
          @ (if #tieWordEmbeddings cfg then [] else [("output.weight", mkF32Qt ([v, h], 29))])

      fun layerWeights l =
        let
          val ls = Int.toString l
          val s = l * 31 + 5
        in
          case arch of
            Cfg.Gpt2 =>
              [("transformer.h." ^ ls ^ ".ln_1.weight", mkOnesQt [h]),
               ("transformer.h." ^ ls ^ ".ln_1.bias", mkZerosQt [h]),
               ("transformer.h." ^ ls ^ ".attn.c_attn.weight", mkF32Qt ([qDim + 2 * kvDim, h], s + 1)),
               ("transformer.h." ^ ls ^ ".attn.c_attn.bias", mkF32Qt ([qDim + 2 * kvDim], s + 2)),
               ("transformer.h." ^ ls ^ ".attn.c_proj.weight", mkF32Qt ([h, qDim], s + 3)),
               ("transformer.h." ^ ls ^ ".attn.c_proj.bias", mkF32Qt ([h], s + 4)),
               ("transformer.h." ^ ls ^ ".ln_2.weight", mkOnesQt [h]),
               ("transformer.h." ^ ls ^ ".ln_2.bias", mkZerosQt [h]),
               ("transformer.h." ^ ls ^ ".mlp.c_fc.weight", mkF32Qt ([inter, h], s + 5)),
               ("transformer.h." ^ ls ^ ".mlp.c_fc.bias", mkF32Qt ([inter], s + 6)),
               ("transformer.h." ^ ls ^ ".mlp.c_proj.weight", mkF32Qt ([h, inter], s + 7)),
               ("transformer.h." ^ ls ^ ".mlp.c_proj.bias", mkF32Qt ([h], s + 8))]
          | Cfg.GptNeoX =>
              [("gpt_neox.layers." ^ ls ^ ".input_layernorm.weight", mkOnesQt [h]),
               ("gpt_neox.layers." ^ ls ^ ".input_layernorm.bias", mkZerosQt [h]),
               ("gpt_neox.layers." ^ ls ^ ".attention.query_key_value.weight", mkF32Qt ([qDim + 2 * kvDim, h], s + 1)),
               ("gpt_neox.layers." ^ ls ^ ".attention.query_key_value.bias", mkF32Qt ([qDim + 2 * kvDim], s + 2)),
               ("gpt_neox.layers." ^ ls ^ ".attention.dense.weight", mkF32Qt ([h, qDim], s + 3)),
               ("gpt_neox.layers." ^ ls ^ ".attention.dense.bias", mkF32Qt ([h], s + 4)),
               ("gpt_neox.layers." ^ ls ^ ".post_attention_layernorm.weight", mkOnesQt [h]),
               ("gpt_neox.layers." ^ ls ^ ".post_attention_layernorm.bias", mkZerosQt [h]),
               ("gpt_neox.layers." ^ ls ^ ".mlp.dense_h_to_4h.weight", mkF32Qt ([inter, h], s + 5)),
               ("gpt_neox.layers." ^ ls ^ ".mlp.dense_h_to_4h.bias", mkF32Qt ([inter], s + 6)),
               ("gpt_neox.layers." ^ ls ^ ".mlp.dense_4h_to_h.weight", mkF32Qt ([h, inter], s + 7)),
               ("gpt_neox.layers." ^ ls ^ ".mlp.dense_4h_to_h.bias", mkF32Qt ([h], s + 8))]
          | _ =>
              let
                val norms =
                  [("blk." ^ ls ^ ".attn_norm.weight", mkOnesQt [h]),
                   ("blk." ^ ls ^ ".ffn_norm.weight", mkOnesQt [h])]
                  @ (if #hasPrePostNorm cfg then
                       [("blk." ^ ls ^ ".post_attention_norm.weight", mkOnesQt [h]),
                        ("blk." ^ ls ^ ".post_ffw_norm.weight", mkOnesQt [h])]
                     else [])
                val attn =
                  if arch = Cfg.Phi3 then
                    [("blk." ^ ls ^ ".attn_qkv.weight", mkF32Qt ([qDim + 2 * kvDim, h], s + 1)),
                     ("blk." ^ ls ^ ".attn_output.weight", mkF32Qt ([h, qDim], s + 2))]
                  else
                    [("blk." ^ ls ^ ".attn_q.weight", mkF32Qt ([qDim, h], s + 1)),
                     ("blk." ^ ls ^ ".attn_k.weight", mkF32Qt ([kvDim, h], s + 2)),
                     ("blk." ^ ls ^ ".attn_v.weight", mkF32Qt ([kvDim, h], s + 3)),
                     ("blk." ^ ls ^ ".attn_output.weight", mkF32Qt ([h, qDim], s + 4))]
                    @ (if #qkvBias cfg then
                         [("blk." ^ ls ^ ".attn_q.bias", mkF32Qt ([qDim], s + 5)),
                          ("blk." ^ ls ^ ".attn_k.bias", mkF32Qt ([kvDim], s + 6)),
                          ("blk." ^ ls ^ ".attn_v.bias", mkF32Qt ([kvDim], s + 7))]
                       else [])
                val mlp =
                  case #numExperts cfg of
                    SOME nExp =>
                      let
                        val router = [("blk." ^ ls ^ ".ffn_gate_inp.weight", mkF32Qt ([nExp, h], s + 9))]
                        val exps = List.concat (List.tabulate (nExp, fn e =>
                          let val es = Int.toString e
                          in
                            [("blk." ^ ls ^ ".ffn_gate." ^ es ^ ".weight", mkF32Qt ([inter, h], s + 10 + e * 3)),
                             ("blk." ^ ls ^ ".ffn_up." ^ es ^ ".weight", mkF32Qt ([inter, h], s + 11 + e * 3)),
                             ("blk." ^ ls ^ ".ffn_down." ^ es ^ ".weight", mkF32Qt ([h, inter], s + 12 + e * 3))]
                          end))
                        val shared =
                          case #sharedExpertIntermediateSize cfg of
                            SOME sh =>
                              [("blk." ^ ls ^ ".ffn_gate_shexp.weight", mkF32Qt ([sh, h], s + 40)),
                               ("blk." ^ ls ^ ".ffn_up_shexp.weight", mkF32Qt ([sh, h], s + 41)),
                               ("blk." ^ ls ^ ".ffn_down_shexp.weight", mkF32Qt ([h, sh], s + 42)),
                               ("blk." ^ ls ^ ".ffn_gate_inp_shexp.weight", mkF32Qt ([1, h], s + 43))]
                          | NONE => []
                      in
                        router @ exps @ shared
                      end
                  | NONE =>
                      if arch = Cfg.Phi3 then
                        [("blk." ^ ls ^ ".ffn_up.weight", mkF32Qt ([2 * inter, h], s + 10)),
                         ("blk." ^ ls ^ ".ffn_down.weight", mkF32Qt ([h, inter], s + 11))]
                      else
                        [("blk." ^ ls ^ ".ffn_gate.weight", mkF32Qt ([inter, h], s + 10)),
                         ("blk." ^ ls ^ ".ffn_up.weight", mkF32Qt ([inter, h], s + 11)),
                         ("blk." ^ ls ^ ".ffn_down.weight", mkF32Qt ([h, inter], s + 12))]
              in
                norms @ attn @ mlp
              end
        end
    in
      common @ List.concat (List.tabulate (nLayers, layerWeights))
    end

  fun testConfigKvCacheAndSampler () =
    let
      val allArches = [
        Cfg.Llama, Cfg.Mistral, Cfg.Qwen2, Cfg.Gemma, Cfg.Gemma2,
        Cfg.Phi3, Cfg.Gpt2, Cfg.GptNeoX, Cfg.MixtralMoe, Cfg.QwenMoe
      ]
      val () = List.app (fn a =>
        check ("LlmConfig archName/parseArch " ^ Cfg.archName a,
          Cfg.parseArch (Cfg.archName a) = SOME a)) allArches

      (* KV cache across KvF32, KvF16, KvQ8_0 *)
      val k0 = T.tabulate D.f32 ([2, 2, 4], fn [h, t, d] => r32 (Real.fromInt (h * 5 + t * 3 - d) * 0.25) | _ => r32 0.0)
      val v0 = T.tabulate D.f32 ([2, 2, 4], fn [h, t, d] => r32 (Real.fromInt (h * 3 - t + d + 1) * 0.25) | _ => r32 0.0)
      val k1 = T.tabulate D.f32 ([2, 1, 4], fn [h, _, d] => r32 (Real.fromInt (h + d + 2) * 0.25) | _ => r32 0.0)
      val v1 = T.tabulate D.f32 ([2, 1, 4], fn [h, _, d] => r32 (Real.fromInt (h * 2 - d) * 0.25) | _ => r32 0.0)

      val () = List.app (fn (kdt, tol) =>
        let
          val c0 = KV.create {numLayers = 2, numKvHeads = 2, headDim = 4, maxSeqLen = 8, kvDtype = kdt}
          val c1 = KV.append 0 (k0, v0) c0
          val c2 = KV.append 1 (k0, v0) c1
          val c3 = KV.append 0 (k1, v1) c2
          val c4 = KV.append 1 (k1, v1) c3
          val (rk, rv) = KV.getLayer 0 c4
          val cTrunc = KV.truncateTo 2 c4
          val cSlide = KV.slideWindow 2 c4
          val (sk, _) = KV.getLayer 0 cSlide
          val cReset = KV.reset c4
        in
          check ("LlmKvCache append/truncate/slide/reset",
            KV.kvDtype c0 = kdt
            andalso KV.numLayers c0 = 2
            andalso KV.numKvHeads c0 = 2
            andalso KV.headDim c0 = 4
            andalso KV.maxSeqLen c0 = 8
            andalso KV.seqLen c2 = 2
            andalso KV.seqLen c4 = 3
            andalso T.shape rk = [2, 3, 4] andalso T.shape rv = [2, 3, 4]
            andalso KV.seqLen cTrunc = 2
            andalso KV.seqLen cSlide = 2
            andalso f32Approx (tol, T.slice (sk, [T.All, T.Idx 1]), T.slice (k1, [T.All, T.Idx 0]))
            andalso KV.seqLen cReset = 0)
        end) [(KV.KvF32, 1.0e~6), (KV.KvF16, 5.0e~3), (KV.KvQ8_0, 0.05)]

      (* Sampler: greedy, penalties, logitBias, grammarMask, topK/topP/minP/typicalP, mirostatV2 *)
      val logits = T.fromList D.f32 ([6], List.map r32 [0.1, 2.5, 1.8, 0.5, ~1.0, 0.2])
      val g0 = Random.fromSeed 0wxABCDEF01
      val (tokGreedy, _) = Samp.sample Samp.greedyConfig
        {logits = logits, history = Vector.fromList [], mirostatState = NONE, grammarMask = NONE} g0
      val (tokGram, _) = Samp.sample Samp.greedyConfig
        {logits = logits, history = Vector.fromList [], mirostatState = NONE,
         grammarMask = SOME (fn id => id = 3 orelse id = 4)} g0
      val (tokPen, _) = Samp.sample {
        greedy = true, temperature = 1.0, topK = 0, topP = 1.0, minP = 0.0, typicalP = 1.0,
        mirostatV2 = NONE, repetitionPenalty = 10.0, frequencyPenalty = 2.0,
        presencePenalty = 2.0, penaltyLastN = 4, logitBias = [(4, 5.0)]
      } {logits = logits, history = Vector.fromList [1, 1, 2], mirostatState = NONE, grammarMask = NONE} g0

      val stMir = ref 5.0
      val stochCfg : Samp.config = {
        greedy = false, temperature = 0.8, topK = 4, topP = 0.9, minP = 0.05, typicalP = 0.95,
        mirostatV2 = SOME {tau = 2.0, eta = 0.2},
        repetitionPenalty = 1.1, frequencyPenalty = 0.1, presencePenalty = 0.1,
        penaltyLastN = 8, logitBias = []
      }
      val (tokMir1, g1) = Samp.sample stochCfg
        {logits = logits, history = Vector.fromList [0], mirostatState = SOME stMir, grammarMask = NONE} g0
      val stMir2 = ref 5.0
      val (tokMir2, _) = Samp.sample stochCfg
        {logits = logits, history = Vector.fromList [0], mirostatState = SOME stMir2, grammarMask = NONE} g0

      (* Regression checks: topP=0.5 / typicalP=0.5 select strictly {0}, +Inf & tiny temp select 0 *)
      val peakedLogits = T.fromList D.f32 ([3], List.map r32 [2.0, 0.0, 0.0])
      fun mkPConfig (tp, typ, temp) : Samp.config = {
        greedy = false, temperature = temp, topK = 0, topP = tp, minP = 0.0, typicalP = typ,
        mirostatV2 = NONE, repetitionPenalty = 1.0, frequencyPenalty = 0.0,
        presencePenalty = 0.0, penaltyLastN = 0, logitBias = []
      }
      val seeds20 = List.tabulate (20, fn i => Random.fromSeed (Word64.fromInt (1000 + i)))
      val topPStrict0 = List.all (fn rng =>
        #1 (Samp.sample (mkPConfig (0.5, 1.0, 1.0))
             {logits = peakedLogits, history = Vector.fromList [], mirostatState = NONE, grammarMask = NONE} rng) = 0) seeds20
      val typPStrict0 = List.all (fn rng =>
        #1 (Samp.sample (mkPConfig (1.0, 0.5, 1.0))
             {logits = peakedLogits, history = Vector.fromList [], mirostatState = NONE, grammarMask = NONE} rng) = 0) seeds20
      val infLogits = T.fromList D.f32 ([3], [r32 (1.0 / 0.0), r32 0.0, r32 0.0])
      val (tokPosInf, _) = Samp.sample (mkPConfig (1.0, 1.0, 1.0))
        {logits = infLogits, history = Vector.fromList [], mirostatState = NONE, grammarMask = NONE} g0
      val bigLogits = T.fromList D.f32 ([3], List.map r32 [100.0, 1.0, 0.0])
      val (tokTinyTemp, _) = Samp.sample (mkPConfig (1.0, 1.0, 1.0e~308))
        {logits = bigLogits, history = Vector.fromList [], mirostatState = NONE, grammarMask = NONE} g0
    in
      check ("LlmSampler greedy/grammarMask/penalties/logitBias/mirostatV2 deterministic",
        tokGreedy = 1
        andalso tokGram = 3
        andalso tokPen = 4
        andalso tokMir1 = tokMir2
        andalso tokMir1 >= 0 andalso tokMir1 < 6
        andalso approx (1.0e~12, !stMir, !stMir2)
        andalso not (Real.== (r32To64 (T.item (T.slice (logits, [T.Idx 0]))), 99.0))
        andalso (let val _ = g1 in true end));
      check ("LlmSampler topP=0.5 / typicalP=0.5 strictly {0}, posInf & temp=1e-308 select 0",
        topPStrict0 andalso typPStrict0 andalso tokPosInf = 0 andalso tokTinyTemp = 0)
    end

  fun testAll10FamiliesPrefillDecodeAndGenerate () =
    let
      val allArches = [
        Cfg.Llama, Cfg.Mistral, Cfg.Qwen2, Cfg.Gemma, Cfg.Gemma2,
        Cfg.Phi3, Cfg.Gpt2, Cfg.GptNeoX, Cfg.MixtralMoe, Cfg.QwenMoe
      ]
      val g0 = Random.fromSeed 0wx2468ACE0
      val () = List.app (fn a =>
        let
          val cfg = baseCfg a
          val m = RT.fromWeightMap cfg NONE (buildWeightsForCfg cfg)
          val kvPre = RT.newKvCache KV.KvF32 16 m
          val (logPre, _) = RT.forward (m, kvPre, [1, 3, 5])
          val kv0 = RT.newKvCache KV.KvF32 16 m
          val (_, kv1) = RT.forward (m, kv0, [1, 3])
          val (logInc, _) = RT.forward (m, kv1, [5])
          val genOut = RT.generate {
            model = m, prompt = [1, 3], maxTokens = 3, stopTokens = [],
            sampler = Samp.greedyConfig, kvDtype = KV.KvF32, rng = g0, onToken = NONE
          }
        in
          check ("LlmRuntime " ^ Cfg.archName a ^ " prefill==decode & generate",
            T.shape logPre = [8]
            andalso f32Approx (2.0e~5, logPre, logInc)
            andalso List.length (#tokens genOut) = 3
            andalso #promptTokens (#stats genOut) = 2
            andalso #generatedTokens (#stats genOut) = 3
            andalso #totalTokens (#stats genOut) = 5)
        end) allArches

      (* Test KvF16 & KvQ8_0 in generate on Llama *)
      val mLlama = RT.fromWeightMap (baseCfg Cfg.Llama) NONE (buildWeightsForCfg (baseCfg Cfg.Llama))
      val genF16 = RT.generate {
        model = mLlama, prompt = [1, 2], maxTokens = 2, stopTokens = [],
        sampler = Samp.greedyConfig, kvDtype = KV.KvF16, rng = g0, onToken = NONE
      }
      val genQ8 = RT.generate {
        model = mLlama, prompt = [1, 2], maxTokens = 2, stopTokens = [],
        sampler = Samp.greedyConfig, kvDtype = KV.KvQ8_0, rng = g0, onToken = NONE
      }
    in
      check ("LlmRuntime generate with KvF16 & KvQ8_0",
        List.length (#tokens genF16) = 2 andalso List.length (#tokens genQ8) = 2)
    end

  fun testGgufSafetensorsLoadAndCheckpoint () =
    let
      (* 1. Write & loadGguf with embedded ByteBpe tokenizer and generateText *)
      val tokStrings = ["<unk>", "<s>", "</s>", "a", "b", "c", "d", "e"]
      val cfgLlama = baseCfg Cfg.Llama
      val wtsLlama = buildWeightsForCfg cfgLlama
      val noEosGreedy : Samp.config = {
        greedy = true, temperature = 1.0, topK = 0, topP = 1.0, minP = 0.0, typicalP = 1.0,
        mirostatV2 = NONE, repetitionPenalty = 1.0, frequencyPenalty = 0.0,
        presencePenalty = 0.0, penaltyLastN = 0, logitBias = [(2, ~100.0)]
      }
      val ggufPath = "/tmp/test_llama_tiny.gguf"
      val () = G.writeFile (ggufPath, {
        metadata = [
          ("general.architecture", G.KvString "llama"),
          ("llama.vocab_size", G.KvUInt32 (Word32.fromInt 8)),
          ("llama.embedding_length", G.KvUInt32 (Word32.fromInt 8)),
          ("llama.feed_forward_length", G.KvUInt32 (Word32.fromInt 12)),
          ("llama.block_count", G.KvUInt32 (Word32.fromInt 2)),
          ("llama.attention.head_count", G.KvUInt32 (Word32.fromInt 2)),
          ("llama.attention.head_count_kv", G.KvUInt32 (Word32.fromInt 1)),
          ("llama.context_length", G.KvUInt32 (Word32.fromInt 16)),
          ("llama.attention.layer_norm_rms_epsilon", G.KvFloat32 (r32 1.0e~5)),
          ("llama.rope.freq_base", G.KvFloat32 (r32 10000.0)),
          ("tokenizer.ggml.model", G.KvString "gpt2"),
          ("tokenizer.ggml.pre", G.KvString "gpt2"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString tokStrings}),
          ("tokenizer.ggml.merges", G.KvArray {elemType = G.KvTypeString, items = []}),
          ("tokenizer.ggml.token_type", G.KvArray {elemType = G.KvTypeInt32, items = [
            G.KvInt32 2, G.KvInt32 3, G.KvInt32 3, G.KvInt32 1, G.KvInt32 1, G.KvInt32 1, G.KvInt32 1, G.KvInt32 1
          ]}),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 (Word32.fromInt 1)),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 (Word32.fromInt 2)),
          ("tokenizer.ggml.add_bos_token", G.KvBool true)
        ],
        tensors = wtsLlama
      })
      val mGguf = RT.loadGguf L.defaultLimits ggufPath
      val g0 = Random.fromSeed 0wx99887766
      val streamed = ref ""
      val resGguf = RT.generateText {
        model = mGguf, tokenizer = NONE, prompt = "abc",
        maxTokens = 3, sampler = noEosGreedy, kvDtype = KV.KvF32,
        rng = g0, onText = SOME (fn s => (streamed := !streamed ^ s; true))
      }
      val () = OS.FileSys.remove ggufPath handle _ => ()

      (* 2. Write & loadSafetensorsDir for Gpt2 *)
      val hfDir = "/tmp/test_gpt2_hf_dir"
      fun rmRf d = ignore (OS.Process.system ("rm -rf '" ^ d ^ "'"))
      val () = rmRf hfDir
      val () = OS.FileSys.mkDir hfDir
      val cfgJson = Json.Object [
        ("model_type", Json.String "gpt2"),
        ("vocab_size", jInt 8),
        ("n_embd", jInt 8),
        ("n_inner", jInt 12),
        ("n_layer", jInt 2),
        ("n_head", jInt 2),
        ("n_positions", jInt 16),
        ("layer_norm_epsilon", Json.Number "1e-5"),
        ("tie_word_embeddings", Json.Bool true),
        ("bos_token_id", jInt 1),
        ("eos_token_id", jInt 2)
      ]
      val tokJson = Json.Object [
        ("pre_tokenizer", Json.Object [("type", Json.String "ByteLevel"), ("add_prefix_space", Json.Bool false)]),
        ("decoder", Json.Object [("type", Json.String "ByteLevel")]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object (List.tabulate (8, fn i => (List.nth (tokStrings, i), jInt i)))),
          ("merges", Json.Array [])
        ])
      ]
      fun writeStr (path, s) =
        let val os = TextIO.openOut path
        in TextIO.output (os, s); TextIO.closeOut os end
      val () = writeStr (hfDir ^ "/config.json", Json.encode cfgJson)
      val () = writeStr (hfDir ^ "/tokenizer.json", Json.encode tokJson)
      val gpt2DynTensors = List.map (fn (name, qt) =>
        (name, DynTensor.pack (GQ.dequantizeF32 qt))) (buildWeightsForCfg (baseCfg Cfg.Gpt2))
      val () = TensorSafetensors.writeFile (hfDir ^ "/model.safetensors", {metadata = [], tensors = gpt2DynTensors})
      val mHf = RT.loadSafetensorsDir L.defaultLimits hfDir
      val resHf = RT.generateText {
        model = mHf, tokenizer = NONE, prompt = "ab",
        maxTokens = 2, sampler = Samp.greedyConfig, kvDtype = KV.KvF32,
        rng = g0, onText = NONE
      }
      val () = rmRf hfDir

      (* 3. NnCheckpoint TensorBundle ("RNN1") round-trip, magic/limits & legacy fallback *)
      val ckptPrefix = "/tmp/test_nn_ckpt_prefix"
      val () = (OS.FileSys.remove ckptPrefix handle _ => ();
                OS.FileSys.remove (ckptPrefix ^ ".safetensors") handle _ => ();
                OS.FileSys.remove (ckptPrefix ^ ".json") handle _ => ())
      val pSave = PT.fromList [
        ("w", T.fromList D.f64 ([2, 2], [1.0, ~2.0, 3.5, 4.25])),
        ("b", T.fromList D.f64 ([2], [0.5, ~0.75]))
      ]
      val () = Ckpt.save {
        path = ckptPrefix,
        params = pSave,
        metadata = [("run", Json.String "m13"), ("lr", Json.Number "0.001")],
        epoch = 7,
        step = 1234
      }
      val bundleSpec : TensorBundle.format_spec = {
        magic = "RNN1", version = 1, formatName = "NnCheckpoint"
      }
      val bundleSrc = ByteSource.fromFile ckptPrefix
      val bundleHdr =
        TensorBundle.inspectSource bundleSpec (L.toTensorLimits L.defaultLimits) bundleSrc
        before ByteSource.close bundleSrc
      val ckLoaded = Ckpt.load L.defaultLimits D.f64 ckptPrefix
      val tightHdrLim : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 1000000, maxHeaderBytes = 4,
        maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
        maxEntries = 100, maxRank = 8, maxArrayLen = 100,
        maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
      }
      val sidecarAbsent =
        not (OS.FileSys.access (ckptPrefix ^ ".safetensors", []))
        andalso not (OS.FileSys.access (ckptPrefix ^ ".json", []))
      val () = OS.FileSys.remove ckptPrefix handle _ => ()

      (* 4. Scaled RoPE (LinearPI + SplitHalf) prefill == decode parity *)
      val cfgScaled = {
        arch = Cfg.Llama, vocabSize = 8, hiddenSize = 8, intermediateSize = 12,
        numLayers = 2, numHeads = 2, numKvHeads = 1, headDim = 4,
        maxPositionEmbeddings = 16, rmsNormEps = 1.0e~5, ropeTheta = 10000.0,
        ropeLayout = NnAttention.SplitHalf,
        ropeScaling = NnAttention.LinearPI 2.0,
        partialRotaryFactor = 1.0, slidingWindow = NONE, slidingWindowEvery = NONE,
        attnLogitSoftcap = NONE, finalLogitSoftcap = NONE,
        embedScale = 1.0, normOffset = 0.0, qkvBias = false, mlpBias = false,
        tieWordEmbeddings = false, numExperts = NONE, numExpertsPerTok = NONE,
        sharedExpertIntermediateSize = NONE, normTopkProb = true,
        parallelResidual = false, hasPrePostNorm = false,
        bosTokenId = SOME 1, eosTokenIds = [2]
      }
      val mScaled = RT.fromWeightMap cfgScaled NONE (buildWeightsForCfg cfgScaled)
      val (scLogPre, _) = RT.forward (mScaled, RT.newKvCache KV.KvF32 16 mScaled, [1, 3, 5])
      val (_, scKv1) = RT.forward (mScaled, RT.newKvCache KV.KvF32 16 mScaled, [1, 3])
      val (scLogInc, _) = RT.forward (mScaled, scKv1, [5])
    in
      check ("loadGguf & generateText with streaming",
        #arch (RT.config mGguf) = Cfg.Llama
        andalso Option.isSome (RT.tokenizer mGguf)
        andalso #text resGguf = !streamed
        andalso List.length (#tokens resGguf) = 3);
      check ("loadSafetensorsDir (Gpt2) & generateText",
        #arch (RT.config mHf) = Cfg.Gpt2
        andalso Option.isSome (RT.tokenizer mHf)
        andalso List.length (#tokens resHf) = 2);
      check ("NnCheckpoint save/load TensorBundle RNN1 round-trip",
        #magic bundleHdr = "RNN1"
        andalso #version bundleHdr = 1
        andalso sidecarAbsent
        andalso #epoch ckLoaded = 7
        andalso #step ckLoaded = 1234
        andalso PT.keys (#params ckLoaded) = ["b", "w"]
        andalso List.length (#metadata ckLoaded) = 2
        andalso ListPair.all Real.== (T.toList (PT.lookup (#params ckLoaded, "w")), T.toList (PT.lookup (pSave, "w")))
        andalso ListPair.all Real.== (T.toList (PT.lookup (#params ckLoaded, "b")), T.toList (PT.lookup (pSave, "b"))));
      check ("LlmRuntime LinearPI scaled RoPE prefill==decode",
        f32Approx (2.0e~5, scLogPre, scLogInc));
      Expect.raises ("NnCheckpoint maxHeaderBytes bomb raises LimitExceeded",
        isErr E.LimitExceeded,
        fn () =>
          let
            val p2 = "/tmp/test_nn_ckpt_bomb"
            val () = Ckpt.save {path = p2, params = pSave, metadata = [], epoch = 1, step = 1}
          in
            (ignore (Ckpt.load tightHdrLim D.f64 p2)
             handle ex => (OS.FileSys.remove p2 handle _ => (); raise ex))
          end)
    end

  val tests =
    Test.describe "llm/runtime"
      [Test.it "config-kvcache-and-sampler" testConfigKvCacheAndSampler,
       Test.it "all-10-families-prefill-decode-and-generate" testAll10FamiliesPrefillDecodeAndGenerate,
       Test.it "loadGguf-loadSafetensorsDir-and-NnCheckpoint" testGgufSafetensorsLoadAndCheckpoint]
end

structure LlmRuntimeTestsMain =
  Main (struct val name = "llm/runtime" val tests = LlmRuntimeTests.tests end)
val () = LlmRuntimeTestsMain.main ()
