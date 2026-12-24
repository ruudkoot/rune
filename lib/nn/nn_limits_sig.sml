(* Pre-allocation resource limits and tensor size validation for `lib/nn`
   and downstream ONNX, GGUF, tokenizer, and LLM runtimes.

   External equivalents: TensorError.limits, ONNX Runtime / llama.cpp
   deserialization bounds.

   Area: Machine learning, NLP, and vision *)
signature NN_LIMITS =
sig
  (* Resource bounds enforced before decoding graphs, weights, or vocabularies. *)
  type limits = {
    maxProtoDepth : int,         (* Maximum protobuf message nesting depth. *)
    maxMetadataDepth : int,      (* Maximum nested metadata array or JSON depth. *)
    maxNodes : int,              (* Maximum graph nodes or layers. *)
    maxTensorBytes : IntInf.int, (* Maximum single or total tensor byte size. *)
    maxHeaderBytes : int,        (* Maximum checkpoint or model header byte size. *)
    maxStringBytes : int,        (* Maximum single string or key byte length. *)
    maxElements : IntInf.int,    (* Maximum element count for any single tensor. *)
    maxEntries : int,            (* Maximum tensor or metadata entry count. *)
    maxRank : int,               (* Maximum tensor rank (number of dimensions). *)
    maxArrayLen : int,           (* Maximum metadata array length. *)
    maxTokens : int,             (* Maximum vocabulary token count. *)
    maxMerges : int,             (* Maximum BPE merge rule count. *)
    maxKvSeqLen : int            (* Maximum KV-cache sequence length. *)
  }

  (* Default resource bounds permitting large models while blocking bomb payloads. *)
  val defaultLimits : limits

  (* Conservative resource bounds suitable for untrusted inputs and capped heaps. *)
  val strictLimits : limits

  (* `toTensorLimits lim` converts `lim` into a `TensorError.limits` record. *)
  val toTensorLimits : limits -> TensorError.limits

  (* `validateTensorSize lim shape elemBytes` checks rank, overflow, elements, and bytes.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on bad inputs,
     or `LimitExceeded` when any bound in `lim` is violated. *)
  val validateTensorSize : limits -> int list -> int -> unit
end
