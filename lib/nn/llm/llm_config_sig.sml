(* Declarative transformer architecture descriptor for multi-family LLM
   inference, parsed from GGUF metadata or HuggingFace config.json.

   External equivalents: HuggingFace transformers.PretrainedConfig,
   llama.cpp `llama_hparams`.

   Area: Machine learning, NLP, and vision *)
signature LLM_CONFIG =
sig
  (* Supported autoregressive transformer and MoE model families. *)
  datatype arch =
      Llama      (* Llama 1 / 2 / 3 dense RMSNorm + SwiGLU architecture. *)
    | Mistral    (* Mistral architecture with sliding-window causal attention. *)
    | Qwen2      (* Qwen2 / Qwen2.5 architecture with QKV attention biases. *)
    | Gemma      (* Gemma 1 architecture with `1 + w` RMSNorm, GeGLU, and embed scaling. *)
    | Gemma2     (* Gemma 2 with pre/post norms, alternating windows, and logit soft-capping. *)
    | Phi3       (* Phi-3 architecture with fused QKV and gate-up projections. *)
    | Gpt2       (* GPT-2 architecture with LayerNorm, GELU, and learned positional embeddings. *)
    | GptNeoX    (* GPT-NeoX architecture with LayerNorm, parallel residual, and partial RoPE. *)
    | MixtralMoe (* Mixtral sparse Mixture-of-Experts with top-k softmax routing. *)
    | QwenMoe    (* Qwen-MoE with top-k routing and gated shared expert. *)

  (* Unified transformer hyperparameter record covering all supported model families. *)
  type t = {
    arch : arch,                              (* Model architecture family. *)
    vocabSize : int,                          (* Vocabulary token count. *)
    hiddenSize : int,                         (* Model hidden dimension `d_model`. *)
    intermediateSize : int,                   (* FFN intermediate dimension. *)
    numLayers : int,                          (* Number of transformer decoder blocks. *)
    numHeads : int,                           (* Number of query attention heads. *)
    numKvHeads : int,                         (* Number of key/value heads (GQA/MQA). *)
    headDim : int,                            (* Per-head dimension `D`. *)
    maxPositionEmbeddings : int,              (* Maximum context length. *)
    rmsNormEps : real,                        (* Normalization epsilon (`RMSNorm` or `LayerNorm`). *)
    ropeTheta : real,                         (* Base frequency theta for RoPE. *)
    ropeLayout : NnAttention.rope_layout,     (* RoPE pairing convention (`Interleaved` or `SplitHalf`). *)
    ropeScaling : NnAttention.rope_scaling,   (* Context-extension RoPE frequency scaling. *)
    partialRotaryFactor : real,               (* Fraction of `headDim` rotated by RoPE in `(0, 1]`. *)
    slidingWindow : int option,               (* Optional sliding-window attention span. *)
    slidingWindowEvery : int option,          (* Optional layer period for sliding-window attention. *)
    attnLogitSoftcap : real option,           (* Optional attention logit soft-capping value. *)
    finalLogitSoftcap : real option,          (* Optional output logit soft-capping value. *)
    embedScale : real,                        (* Embedding multiplier (`sqrt(hiddenSize)` for Gemma). *)
    normOffset : real,                        (* Weight offset added inside RMSNorm (`1.0` for Gemma). *)
    qkvBias : bool,                           (* Whether Q/K/V projections carry additive biases. *)
    mlpBias : bool,                           (* Whether MLP projections carry additive biases. *)
    tieWordEmbeddings : bool,                 (* Whether output LM head shares `token_embd` weights. *)
    numExperts : int option,                  (* Total routed MoE experts per layer. *)
    numExpertsPerTok : int option,            (* Active top-k experts selected per token. *)
    sharedExpertIntermediateSize : int option,(* Optional shared MoE expert intermediate width. *)
    normTopkProb : bool,                      (* Normalize top-k router weights to sum to 1. *)
    parallelResidual : bool,                  (* Parallel attention + MLP residual (GPT-NeoX). *)
    hasPrePostNorm : bool,                    (* Separate pre- and post-norms on attn & FFN (Gemma2). *)
    bosTokenId : int option,                  (* Optional beginning-of-sequence token ID. *)
    eosTokenIds : int list                    (* End-of-sequence stop token IDs. *)
  }

  (* `archName a` returns the canonical lowercase architecture identifier for `a`. *)
  val archName : arch -> string

  (* `parseArch name` parses an architecture or HuggingFace `model_type` string into `arch`. *)
  val parseArch : string -> arch option

  (* `fromGguf hdr` extracts transformer hyperparameters from GGUF metadata `hdr`.

     Raises: `NnError` with `MissingParameter`, `FormatError`, or `UnsupportedOp`. *)
  val fromGguf : Gguf.header -> t

  (* `fromHfJson jsonText` parses HuggingFace config.json text into `LlmConfig.t`.

     Raises: `NnError` with `FormatError`, `MissingParameter`, or `UnsupportedOp`. *)
  val fromHfJson : string -> t

  (* `fromHfFile path` reads and parses HuggingFace config.json at `path`.

     Raises: `NnError` with `FormatError`, `MissingParameter`, `UnsupportedOp`, or `IoError`. *)
  val fromHfFile : string -> t
end
