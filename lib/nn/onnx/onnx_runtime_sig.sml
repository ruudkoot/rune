(* Pure Standard ML ONNX inference runtime session supporting ~140 standard,
   quantized INT8, recurrent, attention, and control-flow operators across
   opsets 11-21 with pluggable `NnBackend` and custom-op dispatch.

   External equivalents: ONNX Runtime (onnxruntime.InferenceSession),
   Rust `ort::Session` / `tract`.

   Area: Machine learning, NLP, and vision *)
signature ONNX_RUNTIME =
sig
  (* Compiled, topologically sorted ONNX execution session. *)
  type session

  (* User-registered custom operator callback `(attrs, inputs) -> outputs`. *)
  type custom_op = (string * Onnx.attribute) list -> DynTensor.t list -> DynTensor.t list

  (* `createSession lim m` validates, topologically sorts, and compiles `m` into a session.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, or `UnsupportedOp`. *)
  val createSession : NnLimits.limits -> Onnx.model -> session

  (* `inputs sess` returns the model graph's declared input value descriptors. *)
  val inputs : session -> Onnx.value_info list

  (* `outputs sess` returns the model graph's declared output value descriptors. *)
  val outputs : session -> Onnx.value_info list

  (* `run sess feeds` evaluates `sess` on named `(name, tensor)` inputs and returns declared outputs.

     Consults `registerCustomOp` overrides first, then `NnBackend.currentBackend ()`
     `#onnxEvalNode`, then built-in pure-SML operator implementations.

     Raises: `NnError` with `MissingParameter`, `ShapeMismatch`, `DtypeMismatch`,
     `InvalidArgument`, `LimitExceeded`, or `UnsupportedOp`. *)
  val run : session -> (string * DynTensor.t) list -> (string * DynTensor.t) list

  (* `supportedOps ()` returns the sorted list of built-in ONNX operator names. *)
  val supportedOps : unit -> string list

  (* `registerCustomOp {domain, opType} f sess` binds custom operator `f` on `sess`. *)
  val registerCustomOp : {domain : string, opType : string} -> custom_op -> session -> session
end
