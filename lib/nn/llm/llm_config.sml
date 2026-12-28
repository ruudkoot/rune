(* Declarative transformer architecture descriptor for multi-family LLM
   inference, parsed from GGUF metadata or HuggingFace config.json.

   Implements: LLM_CONFIG *)
structure LlmConfig :> LLM_CONFIG =
struct
  datatype arch =
      Llama
    | Mistral
    | Qwen2
    | Gemma
    | Gemma2
    | Phi3
    | Gpt2
    | GptNeoX
    | MixtralMoe
    | QwenMoe

  type t = {
    arch : arch,
    vocabSize : int,
    hiddenSize : int,
    intermediateSize : int,
    numLayers : int,
    numHeads : int,
    numKvHeads : int,
    headDim : int,
    maxPositionEmbeddings : int,
    rmsNormEps : real,
    ropeTheta : real,
    ropeLayout : NnAttention.rope_layout,
    ropeScaling : NnAttention.rope_scaling,
    partialRotaryFactor : real,
    slidingWindow : int option,
    slidingWindowEvery : int option,
    attnLogitSoftcap : real option,
    finalLogitSoftcap : real option,
    embedScale : real,
    normOffset : real,
    qkvBias : bool,
    mlpBias : bool,
    tieWordEmbeddings : bool,
    numExperts : int option,
    numExpertsPerTok : int option,
    sharedExpertIntermediateSize : int option,
    normTopkProb : bool,
    parallelResidual : bool,
    hasPrePostNorm : bool,
    bosTokenId : int option,
    eosTokenIds : int list
  }

  fun archName (a : arch) : string =
    case a of
      Llama => "llama"
    | Mistral => "mistral"
    | Qwen2 => "qwen2"
    | Gemma => "gemma"
    | Gemma2 => "gemma2"
    | Phi3 => "phi3"
    | Gpt2 => "gpt2"
    | GptNeoX => "gpt_neox"
    | MixtralMoe => "mixtral"
    | QwenMoe => "qwen2_moe"

  fun parseArch (s : string) : arch option =
    case String.map Char.toLower s of
      "llama" => SOME Llama
    | "llamaforcausallm" => SOME Llama
    | "mistral" => SOME Mistral
    | "mistralforcausallm" => SOME Mistral
    | "qwen2" => SOME Qwen2
    | "qwen2_5" => SOME Qwen2
    | "qwen2forcausallm" => SOME Qwen2
    | "gemma" => SOME Gemma
    | "gemmaforcausallm" => SOME Gemma
    | "gemma2" => SOME Gemma2
    | "gemma2forcausallm" => SOME Gemma2
    | "phi3" => SOME Phi3
    | "phi3forcausallm" => SOME Phi3
    | "gpt2" => SOME Gpt2
    | "gpt2lmheadmodel" => SOME Gpt2
    | "gpt_neox" => SOME GptNeoX
    | "gptneox" => SOME GptNeoX
    | "gptneoxforcausallm" => SOME GptNeoX
    | "mixtral" => SOME MixtralMoe
    | "mixtralforcausallm" => SOME MixtralMoe
    | "qwen2_moe" => SOME QwenMoe
    | "qwen2moe" => SOME QwenMoe
    | "qwen_moe" => SOME QwenMoe
    | "qwen2moeforcausallm" => SOME QwenMoe
    | _ => NONE

  fun validateRopeScaling (opName : string, rs : NnAttention.rope_scaling) : unit =
    case rs of
      NnAttention.Standard => ()
    | NnAttention.LinearPI f =>
        if not (Real.isFinite f) orelse f <= 0.0 then
          NnError.argError (opName, "LinearPI rope scaling factor must be finite and positive")
        else ()
    | NnAttention.NtkAware a =>
        if not (Real.isFinite a) orelse a <= 0.0 then
          NnError.argError (opName, "NtkAware rope scaling alpha must be finite and positive")
        else ()
    | NnAttention.YaRN {factor, origMaxPos, betaFast, betaSlow, mscale} =>
        if not (Real.isFinite factor) orelse factor <= 0.0
           orelse origMaxPos <= 0
           orelse not (Real.isFinite betaFast) orelse betaFast <= 0.0
           orelse not (Real.isFinite betaSlow) orelse betaSlow <= 0.0
           orelse not (Real.isFinite mscale) orelse mscale <= 0.0 then
          NnError.argError (opName, "invalid YaRN rope scaling parameters")
        else ()
    | NnAttention.Llama3 {factor, lowFreqFactor, highFreqFactor, origMaxPos} =>
        if not (Real.isFinite factor) orelse factor <= 0.0
           orelse origMaxPos <= 0
           orelse not (Real.isFinite lowFreqFactor) orelse lowFreqFactor <= 0.0
           orelse not (Real.isFinite highFreqFactor) orelse highFreqFactor <= lowFreqFactor then
          NnError.argError (opName, "invalid Llama3 rope scaling parameters")
        else ()

  fun validateConfig (opName : string, c : t) : t =
    let
      val () =
        if #vocabSize c <= 0 then NnError.argError (opName, "vocabSize must be positive")
        else if #hiddenSize c <= 0 then NnError.argError (opName, "hiddenSize must be positive")
        else if #intermediateSize c <= 0 then NnError.argError (opName, "intermediateSize must be positive")
        else if #numLayers c <= 0 then NnError.argError (opName, "numLayers must be positive")
        else if #numHeads c <= 0 then NnError.argError (opName, "numHeads must be positive")
        else if #numKvHeads c <= 0 orelse #numHeads c mod #numKvHeads c <> 0 then
          NnError.argError (opName, "numHeads must be positive and divisible by numKvHeads")
        else if #headDim c <= 0 then NnError.argError (opName, "headDim must be positive")
        else if #maxPositionEmbeddings c <= 0 then
          NnError.argError (opName, "maxPositionEmbeddings must be positive")
        else if not (Real.isFinite (#rmsNormEps c)) orelse #rmsNormEps c <= 0.0 then
          NnError.argError (opName, "rmsNormEps must be finite and positive")
        else if not (Real.isFinite (#ropeTheta c))
                orelse (if #arch c = Gpt2 then #ropeTheta c <= 0.0 else #ropeTheta c <= 1.0) then
          NnError.argError (opName, "ropeTheta must be finite and > 1.0")
        else if not (Real.isFinite (#partialRotaryFactor c))
                orelse #partialRotaryFactor c <= 0.0 orelse #partialRotaryFactor c > 1.0 then
          NnError.argError (opName, "partialRotaryFactor must be in (0, 1]")
        else if not (Real.isFinite (#embedScale c)) orelse #embedScale c <= 0.0 then
          NnError.argError (opName, "embedScale must be finite and positive")
        else if not (Real.isFinite (#normOffset c)) then
          NnError.argError (opName, "normOffset must be finite")
        else ()
      val () = validateRopeScaling (opName, #ropeScaling c)
      val () =
        case #slidingWindow c of
          NONE => ()
        | SOME w =>
            if w <= 0 then NnError.argError (opName, "slidingWindow must be positive") else ()
      val () =
        case #slidingWindowEvery c of
          NONE => ()
        | SOME p =>
            if p <= 0 then NnError.argError (opName, "slidingWindowEvery must be positive") else ()
      val () =
        case #attnLogitSoftcap c of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) orelse s <= 0.0 then
              NnError.argError (opName, "attnLogitSoftcap must be finite and positive")
            else ()
      val () =
        case #finalLogitSoftcap c of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) orelse s <= 0.0 then
              NnError.argError (opName, "finalLogitSoftcap must be finite and positive")
            else ()
      val () =
        case #numExperts c of
          NONE => ()
        | SOME n =>
            if n <= 0 then NnError.argError (opName, "numExperts must be positive") else ()
      val () =
        case (#numExpertsPerTok c, #numExperts c) of
          (NONE, _) => ()
        | (SOME k, NONE) =>
            if k <= 0 then NnError.argError (opName, "numExpertsPerTok must be positive") else ()
        | (SOME k, SOME n) =>
            if k <= 0 orelse k > n then
              NnError.argError (opName, "numExpertsPerTok must be in [1, numExperts]")
            else ()
      val () =
        case #sharedExpertIntermediateSize c of
          NONE => ()
        | SOME s =>
            if s <= 0 then NnError.argError (opName, "sharedExpertIntermediateSize must be positive") else ()
    in
      c
    end

  fun fromGguf (hdr : Gguf.header) : t =
    let
      val opName = "LlmConfig.fromGguf"
      val rawArch =
        case Gguf.getString hdr "general.architecture" of
          SOME s => s
        | NONE => NnError.paramError (opName, "missing GGUF key 'general.architecture'")
      val baseArch =
        case parseArch rawArch of
          SOME a => a
        | NONE => NnError.unsupportedError (opName, "unsupported GGUF architecture '" ^ rawArch ^ "'")
      fun gInt suffix = Gguf.getInt hdr (rawArch ^ "." ^ suffix)
      fun gReal suffix = Gguf.getReal hdr (rawArch ^ "." ^ suffix)
      fun gStr suffix = Gguf.getString hdr (rawArch ^ "." ^ suffix)
      fun gBool suffix = Gguf.getBool hdr (rawArch ^ "." ^ suffix)

      val expertCount = gInt "expert_count"
      val arch =
        case (baseArch, expertCount) of
          (Llama, SOME n) => if n > 1 then MixtralMoe else Llama
        | (Qwen2, SOME n) => if n > 1 then QwenMoe else Qwen2
        | _ => baseArch

      val vocabSize =
        case gInt "vocab_size" of
          SOME v => v
        | NONE =>
            (case Gguf.getStringArray hdr "tokenizer.ggml.tokens" of
               SOME ts => List.length ts
             | NONE => NnError.paramError (opName, "missing vocab_size and tokenizer.ggml.tokens"))
      val hiddenSize =
        case gInt "embedding_length" of
          SOME h => h
        | NONE => NnError.paramError (opName, "missing " ^ rawArch ^ ".embedding_length")
      val numLayers =
        case gInt "block_count" of
          SOME n => n
        | NONE => NnError.paramError (opName, "missing " ^ rawArch ^ ".block_count")
      val numHeads =
        case gInt "attention.head_count" of
          SOME n => n
        | NONE => NnError.paramError (opName, "missing " ^ rawArch ^ ".attention.head_count")
      val () =
        if hiddenSize <= 0 then NnError.argError (opName, "hiddenSize must be positive")
        else if numHeads <= 0 then NnError.argError (opName, "numHeads must be positive")
        else ()
      val numKvHeads = Option.getOpt (gInt "attention.head_count_kv", numHeads)
      val headDim = Option.getOpt (gInt "attention.key_length", hiddenSize div numHeads)
      val () =
        if headDim <= 0 then NnError.argError (opName, "headDim must be positive") else ()
      val intermediateSize = Option.getOpt (gInt "feed_forward_length", 4 * hiddenSize)
      val maxPos = Option.getOpt (gInt "context_length", 2048)

      val eps =
        case gReal "attention.layer_norm_rms_epsilon" of
          SOME e => e
        | NONE => Option.getOpt (gReal "attention.layer_norm_epsilon", 1e~5)

      val ropeTheta =
        Option.getOpt (gReal "rope.freq_base",
          case arch of Qwen2 => 1000000.0 | QwenMoe => 1000000.0 | _ => 10000.0)

      val partialRotary =
        case gInt "rope.dimension_count" of
          SOME rd => Real.fromInt rd / Real.fromInt headDim
        | NONE => (case arch of GptNeoX => 0.25 | _ => 1.0)

      val ropeLayout =
        case arch of
          Gemma => NnAttention.SplitHalf
        | Gemma2 => NnAttention.SplitHalf
        | Qwen2 => NnAttention.SplitHalf
        | QwenMoe => NnAttention.SplitHalf
        | Phi3 => NnAttention.SplitHalf
        | GptNeoX => NnAttention.SplitHalf
        | _ => NnAttention.Interleaved

      val ropeScaling =
        case gStr "rope.scaling.type" of
          SOME "linear" =>
            NnAttention.LinearPI (Option.getOpt (gReal "rope.scaling.factor", 1.0))
        | SOME "yarn" =>
            NnAttention.YaRN {
              factor = Option.getOpt (gReal "rope.scaling.factor", 1.0),
              origMaxPos = Option.getOpt (gInt "rope.scaling.original_context_length", maxPos),
              betaFast = 32.0,
              betaSlow = 1.0,
              mscale = Option.getOpt (gReal "rope.scaling.attn_factor", 1.0)
            }
        | _ => NnAttention.Standard

      val slidingWindow =
        case gInt "attention.sliding_window" of
          SOME w => SOME w
        | NONE => (case arch of Mistral => SOME 4096 | Gemma2 => SOME 4096 | _ => NONE)
      val slidingWindowEvery =
        case arch of Gemma2 => SOME 2 | _ => NONE
      val attnSoftcap =
        case gReal "attn_logit_softcapping" of
          SOME c => SOME c
        | NONE => (case arch of Gemma2 => SOME 50.0 | _ => NONE)
      val finalSoftcap =
        case gReal "final_logit_softcapping" of
          SOME c => SOME c
        | NONE => (case arch of Gemma2 => SOME 30.0 | _ => NONE)

      val embedScale =
        case arch of
          Gemma => Math.sqrt (Real.fromInt hiddenSize)
        | Gemma2 => Math.sqrt (Real.fromInt hiddenSize)
        | _ => 1.0
      val normOffset =
        case arch of
          Gemma => 1.0
        | Gemma2 => 1.0
        | _ => 0.0

      val qkvBias =
        case arch of
          Qwen2 => true
        | QwenMoe => true
        | Gpt2 => true
        | GptNeoX => true
        | _ => false
      val mlpBias =
        case arch of
          Gpt2 => true
        | GptNeoX => true
        | _ => false

      val hasOutputWeight = Option.isSome (Gguf.findTensor hdr "output.weight")
      val tieEmbeddings = not hasOutputWeight

      val numExpertsPerTok =
        case gInt "expert_used_count" of
          SOME k => SOME k
        | NONE => (case arch of MixtralMoe => SOME 2 | QwenMoe => SOME 4 | _ => NONE)
      val sharedExpSize = gInt "expert_shared_feed_forward_length"
      val normTopkProb =
        case gBool "norm_topk_prob" of
          SOME b => b
        | NONE => (arch = MixtralMoe)
      val parallelRes =
        Option.getOpt (gBool "use_parallel_residual", arch = GptNeoX)

      val bosId = Gguf.getInt hdr "tokenizer.ggml.bos_token_id"
      val eosIds =
        case Gguf.getInt hdr "tokenizer.ggml.eos_token_id" of
          SOME e => [e]
        | NONE => []
    in
      validateConfig (opName, {
        arch = arch,
        vocabSize = vocabSize,
        hiddenSize = hiddenSize,
        intermediateSize = intermediateSize,
        numLayers = numLayers,
        numHeads = numHeads,
        numKvHeads = numKvHeads,
        headDim = headDim,
        maxPositionEmbeddings = maxPos,
        rmsNormEps = eps,
        ropeTheta = ropeTheta,
        ropeLayout = ropeLayout,
        ropeScaling = ropeScaling,
        partialRotaryFactor = partialRotary,
        slidingWindow = slidingWindow,
        slidingWindowEvery = slidingWindowEvery,
        attnLogitSoftcap = attnSoftcap,
        finalLogitSoftcap = finalSoftcap,
        embedScale = embedScale,
        normOffset = normOffset,
        qkvBias = qkvBias,
        mlpBias = mlpBias,
        tieWordEmbeddings = tieEmbeddings,
        numExperts = expertCount,
        numExpertsPerTok = numExpertsPerTok,
        sharedExpertIntermediateSize = sharedExpSize,
        normTopkProb = normTopkProb,
        parallelResidual = parallelRes,
        hasPrePostNorm = (arch = Gemma2),
        bosTokenId = bosId,
        eosTokenIds = eosIds
      })
    end

  fun fromHfJson (jsonText : string) : t =
    let
      val opName = "LlmConfig.fromHfJson"
      val jLim : JsonConfig.limits = {
        maxDepth = SOME 64,
        maxStringBytes = SOME 1048576,
        maxNumberBytes = SOME 128,
        maxArrayItems = SOME 65536,
        maxObjectMembers = SOME 65536,
        maxInputBytes = SOME 16777216,
        maxPatchCopyNodes = SOME 65536
      }
      val cfgJson = JsonConfig.withLimits jLim JsonConfig.default
      val root =
        Json.parseWith cfgJson jsonText
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            NnError.limitError (opName, "config.json exceeded limits: " ^ #message err)
          else
            NnError.formatError (opName, "malformed config.json: " ^ #message err)
      fun jInt k = Option.mapPartial Json.toInt (Json.getField (k, root))
      fun jReal k = Option.mapPartial Json.toReal (Json.getField (k, root))
      fun jBool k = Option.mapPartial Json.toBool (Json.getField (k, root))
      fun jStr k = Option.mapPartial Json.toStringVal (Json.getField (k, root))

      val arch =
        case jStr "model_type" of
          SOME mt =>
            (case parseArch mt of
               SOME a => a
             | NONE => NnError.unsupportedError (opName, "unsupported HF model_type '" ^ mt ^ "'"))
        | NONE =>
            (case Option.mapPartial Json.toArray (Json.getField ("architectures", root)) of
               SOME (aVal :: _) =>
                 (case Option.mapPartial parseArch (Json.toStringVal aVal) of
                    SOME a => a
                  | NONE => NnError.unsupportedError (opName, "unsupported HF architecture"))
             | _ => NnError.paramError (opName, "config.json missing 'model_type'"))

      fun reqInt (keys : string list, name : string) : int =
        case List.mapPartial jInt keys of
          (x :: _) => x
        | [] => NnError.paramError (opName, "config.json missing '" ^ name ^ "'")

      val vocabSize = reqInt (["vocab_size"], "vocab_size")
      val hiddenSize = reqInt (["hidden_size", "n_embd"], "hidden_size")
      val numLayers = reqInt (["num_hidden_layers", "n_layer"], "num_hidden_layers")
      val numHeads = reqInt (["num_attention_heads", "n_head"], "num_attention_heads")
      val () =
        if hiddenSize <= 0 then NnError.argError (opName, "hiddenSize must be positive")
        else if numHeads <= 0 then NnError.argError (opName, "numHeads must be positive")
        else ()
      val numKvHeads = Option.getOpt (jInt "num_key_value_heads", numHeads)
      val headDim = Option.getOpt (jInt "head_dim", hiddenSize div numHeads)
      val intermediateSize =
        case List.mapPartial jInt ["intermediate_size", "n_inner"] of
          (x :: _) => x
        | [] => 4 * hiddenSize
      val maxPos =
        case List.mapPartial jInt ["max_position_embeddings", "n_positions"] of
          (x :: _) => x
        | [] => 2048

      val eps =
        case List.mapPartial jReal ["rms_norm_eps", "layer_norm_eps", "layer_norm_epsilon"] of
          (e :: _) => e
        | [] => 1e~5

      val ropeTheta =
        Option.getOpt (jReal "rope_theta",
          case arch of Qwen2 => 1000000.0 | QwenMoe => 1000000.0 | _ => 10000.0)

      val partialRotary =
        case List.mapPartial jReal ["partial_rotary_factor", "rotary_pct"] of
          (p :: _) => p
        | [] => (case arch of GptNeoX => 0.25 | _ => 1.0)

      val ropeLayout = NnAttention.SplitHalf

      val ropeScaling =
        case Json.getField ("rope_scaling", root) of
          SOME rs =>
            if Json.isNull rs then NnAttention.Standard
            else
              let
                val rType =
                  case Option.mapPartial Json.toStringVal (Json.getField ("rope_type", rs)) of
                    SOME s => SOME s
                  | NONE => Option.mapPartial Json.toStringVal (Json.getField ("type", rs))
                fun rReal k = Option.mapPartial Json.toReal (Json.getField (k, rs))
                fun rInt k = Option.mapPartial Json.toInt (Json.getField (k, rs))
              in
                case rType of
                  SOME "linear" => NnAttention.LinearPI (Option.getOpt (rReal "factor", 1.0))
                | SOME "yarn" =>
                    NnAttention.YaRN {
                      factor = Option.getOpt (rReal "factor", 1.0),
                      origMaxPos = Option.getOpt (rInt "original_max_position_embeddings", maxPos),
                      betaFast = Option.getOpt (rReal "beta_fast", 32.0),
                      betaSlow = Option.getOpt (rReal "beta_slow", 1.0),
                      mscale = Option.getOpt (rReal "mscale", 1.0)
                    }
                | SOME "llama3" =>
                    NnAttention.Llama3 {
                      factor = Option.getOpt (rReal "factor", 8.0),
                      lowFreqFactor = Option.getOpt (rReal "low_freq_factor", 1.0),
                      highFreqFactor = Option.getOpt (rReal "high_freq_factor", 4.0),
                      origMaxPos = Option.getOpt (rInt "original_max_position_embeddings", 8192)
                    }
                | _ => NnAttention.Standard
              end
        | NONE => NnAttention.Standard

      val slidingWindow = jInt "sliding_window"
      val slidingWindowEvery = case arch of Gemma2 => SOME 2 | _ => NONE
      val attnSoftcap = jReal "attn_logit_softcapping"
      val finalSoftcap = jReal "final_logit_softcapping"

      val embedScale =
        case arch of
          Gemma => Math.sqrt (Real.fromInt hiddenSize)
        | Gemma2 => Math.sqrt (Real.fromInt hiddenSize)
        | _ => 1.0
      val normOffset =
        case arch of
          Gemma => 1.0
        | Gemma2 => 1.0
        | _ => 0.0

      val qkvBias =
        case jBool "attention_bias" of
          SOME b => b
        | NONE =>
            (case arch of Qwen2 => true | QwenMoe => true | Gpt2 => true | GptNeoX => true | _ => false)
      val mlpBias =
        case jBool "mlp_bias" of
          SOME b => b
        | NONE => (arch = Gpt2 orelse arch = GptNeoX)

      val tieEmbeddings =
        Option.getOpt (jBool "tie_word_embeddings",
          arch = Gemma orelse arch = Gemma2 orelse arch = Gpt2)

      val numExperts =
        case List.mapPartial jInt ["num_local_experts", "num_experts"] of
          (n :: _) => SOME n
        | [] => (case arch of MixtralMoe => SOME 8 | QwenMoe => SOME 60 | _ => NONE)
      val numExpertsPerTok =
        case jInt "num_experts_per_tok" of
          SOME k => SOME k
        | NONE => (case arch of MixtralMoe => SOME 2 | QwenMoe => SOME 4 | _ => NONE)
      val sharedExpSize = jInt "shared_expert_intermediate_size"
      val normTopkProb =
        Option.getOpt (jBool "norm_topk_prob", arch = MixtralMoe)
      val parallelRes =
        Option.getOpt (jBool "use_parallel_residual", arch = GptNeoX)

      val bosId = jInt "bos_token_id"
      val eosIds =
        case Json.getField ("eos_token_id", root) of
          SOME (Json.Array xs) => List.mapPartial Json.toInt xs
        | SOME v => (case Json.toInt v of SOME i => [i] | NONE => [])
        | NONE => []
    in
      validateConfig (opName, {
        arch = arch,
        vocabSize = vocabSize,
        hiddenSize = hiddenSize,
        intermediateSize = intermediateSize,
        numLayers = numLayers,
        numHeads = numHeads,
        numKvHeads = numKvHeads,
        headDim = headDim,
        maxPositionEmbeddings = maxPos,
        rmsNormEps = eps,
        ropeTheta = ropeTheta,
        ropeLayout = ropeLayout,
        ropeScaling = ropeScaling,
        partialRotaryFactor = partialRotary,
        slidingWindow = slidingWindow,
        slidingWindowEvery = slidingWindowEvery,
        attnLogitSoftcap = attnSoftcap,
        finalLogitSoftcap = finalSoftcap,
        embedScale = embedScale,
        normOffset = normOffset,
        qkvBias = qkvBias,
        mlpBias = mlpBias,
        tieWordEmbeddings = tieEmbeddings,
        numExperts = numExperts,
        numExpertsPerTok = numExpertsPerTok,
        sharedExpertIntermediateSize = sharedExpSize,
        normTopkProb = normTopkProb,
        parallelResidual = parallelRes,
        hasPrePostNorm = (arch = Gemma2),
        bosTokenId = bosId,
        eosTokenIds = eosIds
      })
    end

  fun fromHfFile (path : string) : t =
    let
      val text =
        FileIo.readTextBounded (IntInf.fromInt 16777216, path)
        handle FileIo.FileTooLarge _ =>
          NnError.limitError ("LlmConfig.fromHfFile", "config.json exceeds 16 MiB bound")
             | IO.Io e =>
          NnError.ioError ("LlmConfig.fromHfFile", "cannot read '" ^ path ^ "': " ^ #name e)
    in
      fromHfJson text
    end
end
