(* Atomic `TensorBundle` (`"RNN1"` JSON + `.safetensors`) training checkpoint
   persistence for `ParamTree.t` parameters and structured training state.

   Equivalents: `safetensors` + JSON training state, HuggingFace Trainer
   checkpoints.

   Area: Machine learning, NLP, and vision *)
signature NN_CHECKPOINT =
sig
  (* `save opts` atomically writes a `TensorBundle` (`"RNN1"`) checkpoint containing `params`, `metadata`, `epoch`, and `step` to `path`.

     Raises: `NnError` with `InvalidArgument`, `UnsupportedOp`, or `IoError`. *)
  val save : {
    path : string,
    params : 'a ParamTree.t,
    metadata : (string * Json.value) list,
    epoch : int,
    step : int
  } -> unit

  (* `load lim dt path` loads and validates a `TensorBundle` (`"RNN1"`) checkpoint at `path` under `lim`.

     Falls back to legacy `<path>.json` + `<path>.safetensors` pairs when `path` is absent.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `DtypeMismatch`, `UnsupportedOp`, or `IoError`. *)
  val load :
    NnLimits.limits -> 'a TensorDtype.dtype -> string
    -> {params : 'a ParamTree.t,
        metadata : (string * Json.value) list,
        epoch : int,
        step : int}
end
