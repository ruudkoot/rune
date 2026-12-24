(* Per-layer key/value attention cache supporting FP32, FP16, and Q8_0
   storage with copy-on-write prefix rollback and sliding-window eviction.

   External equivalents: llama.cpp `llama_kv_cache`, HuggingFace `DynamicCache` /
   `QuantizedCache`.

   Area: Machine learning, NLP, and vision *)
signature LLM_KV_CACHE =
sig
  (* Storage precision for cached key and value tensors. *)
  datatype kv_dtype =
      KvF32  (* 32-bit IEEE binary32 storage. *)
    | KvF16  (* 16-bit IEEE binary16 storage (2x memory reduction). *)
    | KvQ8_0 (* 8-bit block-quantized storage (up to 4x memory reduction). *)

  (* Immutable per-layer KV cache handle with copy-on-write prefix branching. *)
  type t

  (* `create opts` allocates an empty KV cache for `numLayers` layers up to `maxSeqLen`.

     Raises: `NnError` with `InvalidArgument` on non-positive dimensions. *)
  val create : {
    numLayers : int,
    numKvHeads : int,
    headDim : int,
    maxSeqLen : int,
    kvDtype : kv_dtype
  } -> t

  (* `seqLen cache` returns the current number of cached token positions. *)
  val seqLen : t -> int

  (* `maxSeqLen cache` returns the maximum capacity in tokens of `cache`. *)
  val maxSeqLen : t -> int

  (* `kvDtype cache` returns the storage dtype of `cache`. *)
  val kvDtype : t -> kv_dtype

  (* `numLayers cache` returns the number of transformer layers in `cache`. *)
  val numLayers : t -> int

  (* `numKvHeads cache` returns the number of cached KV heads per layer. *)
  val numKvHeads : t -> int

  (* `headDim cache` returns the head dimension of `cache`. *)
  val headDim : t -> int

  (* `append layerIdx (k, v) cache` appends `[numKvHeads, newTokens, headDim]` tensors to `layerIdx`.

     Note: `seqLen` advances once `layerIdx = numLayers cache - 1` is appended,
     or call `advance newTokens cache` explicitly after updating layers.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `LimitExceeded`. *)
  val append : int -> Tensor.f32 * Tensor.f32 -> t -> t

  (* `getLayer layerIdx cache` returns `[numKvHeads, seqLen, headDim]` `(k, v)` tensors for `layerIdx`.

     Raises: `NnError` with `InvalidArgument` if `layerIdx` is out of range. *)
  val getLayer : int -> t -> Tensor.f32 * Tensor.f32

  (* `truncateTo newLen cache` rewinds `cache` length to `newLen` for prefix rollback.

     Raises: `NnError` with `InvalidArgument` if `newLen < 0` or `newLen > seqLen cache`. *)
  val truncateTo : int -> t -> t

  (* `slideWindow keepLen cache` retains only the most recent `keepLen` token positions.

     Raises: `NnError` with `InvalidArgument` if `keepLen < 0`. *)
  val slideWindow : int -> t -> t

  (* `reset cache` clears all cached positions back to length `0`. *)
  val reset : t -> t
end
