(* Multi-family pure Standard ML autoregressive LLM inference runtime loading
   GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2,
   Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE.

   External equivalents: llama.cpp, HuggingFace `transformers`, `candle-transformers`.

   Area: Machine learning, NLP, and vision *)
signature LLM_RUNTIME =
sig
  (* Loaded quantized or float LLM weights, configuration, and optional tokenizer. *)
  type model

  (* Token count summary returned by autoregressive generation routines. *)
  type gen_stats = {
    promptTokens : int,    (* Number of input prompt tokens evaluated. *)
    generatedTokens : int, (* Number of new tokens sampled. *)
    totalTokens : int      (* Sum of prompt and generated tokens. *)
  }

  (* ---- Model Loading & Construction ---- *)

  (* `loadGguf lim path` loads a GGUF v2/v3 model at `path` under `lim` keeping weights quantized.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `MissingParameter`, or `IoError`. *)
  val loadGguf : NnLimits.limits -> string -> model

  (* `loadSafetensorsDir lim dir` loads HuggingFace config.json, `.safetensors`, and optional tokenizer.json.

     Supports both single model.safetensors and sharded model.safetensors.index.json
     with path-traversal validation and `NnLimits` bounds.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `MissingParameter`, or `IoError`. *)
  val loadSafetensorsDir : NnLimits.limits -> string -> model

  (* `fromWeightMap cfg tokOpt weights` constructs a `model` directly from named `GgufQuant.qtensor` weights.

     Raises: `NnError` with `InvalidArgument` if duplicate weight names are given. *)
  val fromWeightMap :
    LlmConfig.t -> NnTokenizer.t option -> (string * GgufQuant.qtensor) list -> model

  (* ---- Model Accessors & KV-Cache Allocation ---- *)

  (* `config m` returns the `LlmConfig.t` architecture descriptor of `m`. *)
  val config : model -> LlmConfig.t

  (* `tokenizer m` returns the embedded or loaded `NnTokenizer.t` of `m`, if present. *)
  val tokenizer : model -> NnTokenizer.t option

  (* `newKvCache kvDtype maxSeqLen m` allocates an empty `LlmKvCache.t` sized for `m`.

     Raises: `NnError` with `InvalidArgument` if `maxSeqLen <= 0`. *)
  val newKvCache : LlmKvCache.kv_dtype -> int -> model -> LlmKvCache.t

  (* ---- Prefill / Decode Forward & Autoregressive Generation ---- *)

  (* `forward (m, kv, tokenIds)` evaluates transformer layers over `tokenIds`, returning last-token `[vocabSize]` logits and updated `kv`.

     Supports both multi-token prefill and single-token autoregressive decode.

     Raises: `NnError` with `InvalidArgument`, `MissingParameter`, `ShapeMismatch`, or `LimitExceeded`. *)
  val forward : model * LlmKvCache.t * int list -> Tensor.f32 * LlmKvCache.t

  (* `generate opts` runs autoregressive token generation from `prompt` with optional `onToken` streaming callback.

     Stops on `maxTokens`, any token in `stopTokens`, or when `onToken` returns `false`.

     Raises: `NnError` with `InvalidArgument`, `MissingParameter`, `ShapeMismatch`, or `LimitExceeded`. *)
  val generate : {
    model : model,
    prompt : int list,
    maxTokens : int,
    stopTokens : int list,
    sampler : LlmSampler.config,
    kvDtype : LlmKvCache.kv_dtype,
    rng : Random.gen,
    onToken : (int -> bool) option
  } -> {
    tokens : int list,
    stats : gen_stats,
    rng : Random.gen
  }

  (* `generateText opts` tokenizes `prompt`, generates tokens with UTF-8-safe `onText` streaming, and returns decoded text.

     Raises: `NnError` with `MissingParameter` if `model` lacks a tokenizer, or runtime errors. *)
  val generateText : {
    model : model,
    tokenizer : NnTokenizer.t option,
    prompt : string,
    maxTokens : int,
    sampler : LlmSampler.config,
    kvDtype : LlmKvCache.kv_dtype,
    rng : Random.gen,
    onText : (string -> bool) option
  } -> {
    text : string,
    tokens : int list,
    stats : gen_stats,
    rng : Random.gen
  }
end
