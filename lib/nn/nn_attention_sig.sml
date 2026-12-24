(* Scaled dot-product attention (Flash-style tiled online softmax + analytic
   tiled backward), multi-head / grouped-query attention with KV-cache, RoPE
   (standard/PI/NTK/YaRN/Llama3), ALiBi, and positional encodings.

   External equivalents: PyTorch F.scaled_dot_product_attention / MultiheadAttention,
   FlashAttention (Dao et al. 2022), HuggingFace RoPE / ALiBi.

   Area: Machine learning, NLP, and vision *)
signature NN_ATTENTION =
sig
  (* ---- Scaled Dot-Product Attention (SDPA) ---- *)

  (* Configuration options for Flash-style tiled `sdpa`. *)
  type sdpa_opts = {
    scale : real option,        (* Attention scale factor (defaults to `1 / sqrt headDim`). *)
    causal : bool,              (* Enforce lower-triangular causal masking. *)
    slidingWindow : int option, (* Optional local sliding-window radius `W`. *)
    dropoutP : real,            (* Attention dropout probability in `[0, 1]`. *)
    blockSizeQ : int option,    (* Query tile height `Br` (defaults to `64`). *)
    blockSizeKv : int option    (* Key/value tile width `Bc` (defaults to `64`). *)
  }

  (* Default SDPA options (`scale = NONE`, `causal = false`, `dropoutP = 0.0`, 64x64 tiles). *)
  val defaultSdpaOpts : sdpa_opts

  (* `sdpa opts {q, k, v, mask}` computes memory-efficient tiled attention with GQA/MQA.

     Shapes: `q` is `[..., H_q, N_q, D]`, `k` is `[..., H_kv, N_k, D]`,
     `v` is `[..., H_kv, N_k, D_v]`. Consults `NnBackend` `#sdpaForward` when available.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val sdpa :
    sdpa_opts
    -> {q : 'a Autograd.var,
        k : 'a Autograd.var,
        v : 'a Autograd.var,
        mask : 'a Tensor.t option}
    -> 'a Autograd.var

  (* `sdpaWithCtx opts ctx args` runs tiled SDPA with context-controlled dropout PRNG.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val sdpaWithCtx :
    sdpa_opts -> NnContext.t
    -> {q : 'a Autograd.var,
        k : 'a Autograd.var,
        v : 'a Autograd.var,
        mask : 'a Tensor.t option}
    -> 'a Autograd.var * NnContext.t

  (* `sdpaNaive opts {q, k, v, mask}` evaluates unfused attention via `Autograd` ops.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val sdpaNaive :
    {scale : real option, causal : bool, slidingWindow : int option}
    -> {q : 'a Autograd.var,
        k : 'a Autograd.var,
        v : 'a Autograd.var,
        mask : 'a Tensor.t option}
    -> 'a Autograd.var

  (* ---- Rotary Position Embeddings (RoPE) ---- *)

  (* Pair layout convention for rotary embeddings. *)
  datatype rope_layout =
      Interleaved  (* Adjacent pairs `(2k, 2k+1)` (Llama / GGUF). *)
    | SplitHalf    (* Split halves `(k, k + rotaryDim/2)` (HuggingFace / GPT-NeoX / Qwen2). *)

  (* Context-extension frequency scaling method for RoPE. *)
  datatype rope_scaling =
      Standard                                                                     (* Unscaled base frequencies. *)
    | LinearPI of real                                                             (* Linear position interpolation by `factor`. *)
    | NtkAware of real                                                             (* NTK-aware base scaling by `alpha`. *)
    | YaRN of {factor : real, origMaxPos : int, betaFast : real,
               betaSlow : real, mscale : real}                                     (* YaRN frequency ramp scaling. *)
    | Llama3 of {factor : real, lowFreqFactor : real, highFreqFactor : real,
                 origMaxPos : int}                                                 (* Llama-3.1 smooth piecewise scaling. *)

  (* Precomputed cosine and sine frequency tables for rotary position embeddings. *)
  type rope_cache

  (* `ropeCache cfg` precomputes trigonometric tables up to `maxSeqLen`.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions, base, or scaling. *)
  val ropeCache :
    {headDim : int,
     rotaryDim : int option,
     maxSeqLen : int,
     base : real,
     layout : rope_layout,
     scaling : rope_scaling}
    -> rope_cache

  (* `ropeMscale cache` returns the YaRN attention temperature scale factor (`1.0` otherwise). *)
  val ropeMscale : rope_cache -> real

  (* `ropeLayout cache` returns the pairing layout (`Interleaved` or `SplitHalf`) of `cache`. *)
  val ropeLayout : rope_cache -> rope_layout

  (* `applyRope {cache, posOffset, seqAxis} x` rotates `x` with contiguous offsets from `posOffset`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument` if dims or positions exceed `cache`. *)
  val applyRope :
    {cache : rope_cache, posOffset : int, seqAxis : int option}
    -> 'a Autograd.var -> 'a Autograd.var

  (* `applyRopePositions {cache, positions, seqAxis} x` rotates `x` at explicit `positions`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val applyRopePositions :
    {cache : rope_cache, positions : Tensor.i64, seqAxis : int option}
    -> 'a Autograd.var -> 'a Autograd.var

  (* ---- ALiBi, Sinusoidal & Learned Positional Encodings ---- *)

  (* `alibiSlopes numHeads` computes the Press et al. geometric head slopes.

     Raises: `NnError` with `InvalidArgument` if `numHeads <= 0`. *)
  val alibiSlopes : int -> real vector

  (* `alibiBias dt {numHeads, seqLenQ, seqLenK}` returns `[1, numHeads, seqLenQ, seqLenK]` bias.

     Raises: `NnError` with `InvalidArgument` or `DtypeMismatch`. *)
  val alibiBias :
    'a TensorDtype.dtype -> {numHeads : int, seqLenQ : int, seqLenK : int} -> 'a Tensor.t

  (* `sinusoidalPosEnc dt {maxLen, dModel}` builds `[maxLen, dModel]` sinusoidal encodings.

     Raises: `NnError` with `InvalidArgument` or `DtypeMismatch`. *)
  val sinusoidalPosEnc : 'a TensorDtype.dtype -> {maxLen : int, dModel : int} -> 'a Tensor.t

  (* `learnedPosEmb {maxLen, dModel}` builds a learnable positional embedding table.

     Raises: `NnError` with `InvalidArgument` if `maxLen <= 0` or `dModel <= 0`. *)
  val learnedPosEmb :
    {maxLen : int, dModel : int}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        lookup : 'a ParamTree.var_tree * Tensor.i64 -> 'a Autograd.var}

  (* ---- Multi-Head & Grouped-Query Attention ---- *)

  (* Configuration for multi-head / grouped-query attention layers. *)
  type mha_config = {
    embedDim : int,             (* Total model embedding dimension. *)
    numHeads : int,             (* Number of query attention heads. *)
    numKvHeads : int,           (* Number of key/value heads (`numHeads mod numKvHeads = 0`). *)
    bias : bool,                (* Include projection biases on Q/K/V/Out. *)
    causal : bool,              (* Enable lower-triangular causal masking. *)
    dropoutP : real,            (* Attention dropout probability in `[0, 1]`. *)
    slidingWindow : int option, (* Optional sliding-window attention span. *)
    rope : rope_cache option,   (* Optional rotary position embedding cache. *)
    useAlibi : bool             (* Add ALiBi relative position biases to attention logits. *)
  }

  (* `multiHeadAttention cfg` builds an attention block supporting cross-attention and KV-cache.

     Raises: `NnError` with `InvalidArgument` on invalid head or embedding counts. *)
  val multiHeadAttention :
    mha_config
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {query : 'a Autograd.var,
                   key : 'a Autograd.var,
                   value : 'a Autograd.var,
                   mask : 'a Tensor.t option,
                   posOffset : int}
                -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}

  (* `selfAttention cfg` wraps `multiHeadAttention cfg` as a stateful `NnLayer.module` with KV-cache.

     Raises: `NnError` with `InvalidArgument` on invalid head or embedding counts. *)
  val selfAttention :
    mha_config -> ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module
end
