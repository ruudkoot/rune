(* Transformer encoder/decoder layers and multi-layer stacks with Pre/Post-Norm,
   LayerNorm/RMSNorm, GQA/MQA, RoPE/ALiBi, SwiGLU/GeGLU FFN, and KV-cache.

   External equivalents: PyTorch torch.nn.TransformerEncoderLayer /
   TransformerDecoderLayer, HuggingFace Llama/Qwen/GPT decoder stacks.

   Area: Machine learning, NLP, and vision *)
signature NN_TRANSFORMER =
sig
  (* Normalization kind used at attention and FFN residual boundaries. *)
  datatype norm_kind =
      NormLayer  (* Standard `LayerNorm`. *)
    | NormRms    (* Root-mean-square `RMSNorm`. *)

  (* Feedforward hidden activation or gated linear unit variant. *)
  datatype ffn_activation =
      FfnRelu    (* Rectified linear unit. *)
    | FfnGelu    (* Exact Gaussian Error Linear Unit. *)
    | FfnSilu    (* Sigmoid Linear Unit (`Swish`). *)
    | FfnSwiglu  (* Gated SwiGLU (`silu(x1) * x2`, doubling projection width). *)
    | FfnGeglu   (* Gated GeGLU (`gelu(x1) * x2`, doubling projection width). *)

  (* Configuration record for a single Transformer encoder or decoder block. *)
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

  (* `transformerEncoderLayer cfg` builds a Transformer encoder layer with self-attention and FFN.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions or hyperparameters. *)
  val transformerEncoderLayer :
    layer_config
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
                -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}

  (* `transformerEncoderLayerModule cfg` wraps `transformerEncoderLayer cfg` as an `NnLayer.module`. *)
  val transformerEncoderLayerModule :
    layer_config -> ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module

  (* `transformerDecoderLayer cfg` builds a decoder layer with self-attention, cross-attention, and FFN.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions or hyperparameters. *)
  val transformerDecoderLayer :
    layer_config
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {tgt : 'a Autograd.var,
                   memory : 'a Autograd.var,
                   tgtMask : 'a Tensor.t option,
                   memoryMask : 'a Tensor.t option,
                   posOffset : int}
                -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}

  (* `transformerEncoder cfg` stacks `numLayers` encoder layers with optional final norm.

     Raises: `NnError` with `InvalidArgument` if `numLayers <= 0` or layer config is invalid. *)
  val transformerEncoder :
    {numLayers : int, finalNorm : bool, layer : layer_config}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option list option
                * NnContext.t
                * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
                -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}

  (* `transformerDecoder cfg` stacks `numLayers` decoder layers with optional final norm.

     Raises: `NnError` with `InvalidArgument` if `numLayers <= 0` or layer config is invalid. *)
  val transformerDecoder :
    {numLayers : int, finalNorm : bool, layer : layer_config}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option list option
                * NnContext.t
                * {tgt : 'a Autograd.var,
                   memory : 'a Autograd.var,
                   tgtMask : 'a Tensor.t option,
                   memoryMask : 'a Tensor.t option,
                   posOffset : int}
                -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}
end
