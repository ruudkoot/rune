(* Atomic HuggingFace `.safetensors` + JSON training checkpoint persistence
   for `ParamTree.t` parameters and structured training state.

   External equivalents: safetensors.torch.save_file + JSON training state,
   HuggingFace Trainer checkpoints.

   Area: Machine learning, NLP, and vision *)
signature NN_CHECKPOINT =
sig
  (* `save opts` atomically writes `<path>.safetensors` weights and `<path>.json` metadata.

     Raises: `NnError` with `InvalidArgument`, `UnsupportedOp`, or `IoError`. *)
  val save : {
    path : string,
    params : 'a ParamTree.t,
    metadata : (string * Json.value) list,
    epoch : int,
    step : int
  } -> unit

  (* `load lim dt path` loads and validates `<path>.safetensors` and `<path>.json` under `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `DtypeMismatch`, or `IoError`. *)
  val load :
    NnLimits.limits -> 'a TensorDtype.dtype -> string
    -> {params : 'a ParamTree.t,
        metadata : (string * Json.value) list,
        epoch : int,
        step : int}
end
