(* Structured error codes, exception payload, and diagnostic helpers for `lib/nn`.

   Equivalents: PyTorch `RuntimeError` / `ValueError` diagnostics,
   JAX / Flax / ONNX Runtime status codes.

   Area: Machine learning, NLP, and vision *)
signature NN_ERROR =
sig
  (* Diagnostic error classification for neural networks, codecs, and runtimes. *)
  datatype error_code =
      ShapeMismatch     (* Tensor or layer shapes are incompatible. *)
    | DtypeMismatch     (* Tensor element dtypes do not match. *)
    | InvalidArgument   (* Invalid hyperparameter, axis, option, or state argument. *)
    | MissingParameter  (* Required parameter or buffer key is absent from a tree. *)
    | FormatError       (* Malformed checkpoint, ONNX, GGUF, or tokenizer payload. *)
    | LimitExceeded     (* Resource, rank, size, or depth bound exceeded. *)
    | UnsupportedOp     (* Requested operation or dtype is unsupported. *)
    | NumericalError    (* Non-finite, singular, or numerically invalid computation. *)
    | IoError           (* File system or stream I/O failure. *)

  (* Structured diagnostic payload carried by `Error` and `NnError`. *)
  type info = {code : error_code, opName : string, message : string}

  (* Uniform exception raised on neural-network, codec, and training errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception NnError of info

  (* `codeToString code` returns the canonical string name of `code`. *)
  val codeToString : error_code -> string

  (* `opName info` returns the operation name field of `info`. *)
  val opName : info -> string

  (* `message info` returns the diagnostic message field of `info`. *)
  val message : info -> string

  (* `format info` formats `info` as `"[<code>] <opName>: <message>"`. *)
  val format : info -> string

  (* `fail (code, opName, msg)` raises `Error {code = code, opName = opName, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string * string -> 'a

  (* `shapeError (opName, msg)` raises `NnError` with `ShapeMismatch`.

     Raises: `NnError` unconditionally. *)
  val shapeError : string * string -> 'a

  (* `dtypeError (opName, msg)` raises `NnError` with `DtypeMismatch`.

     Raises: `NnError` unconditionally. *)
  val dtypeError : string * string -> 'a

  (* `argError (opName, msg)` raises `NnError` with `InvalidArgument`.

     Raises: `NnError` unconditionally. *)
  val argError : string * string -> 'a

  (* `paramError (opName, msg)` raises `NnError` with `MissingParameter`.

     Raises: `NnError` unconditionally. *)
  val paramError : string * string -> 'a

  (* `formatError (opName, msg)` raises `NnError` with `FormatError`.

     Raises: `NnError` unconditionally. *)
  val formatError : string * string -> 'a

  (* `limitError (opName, msg)` raises `NnError` with `LimitExceeded`.

     Raises: `NnError` unconditionally. *)
  val limitError : string * string -> 'a

  (* `unsupportedError (opName, msg)` raises `NnError` with `UnsupportedOp`.

     Raises: `NnError` unconditionally. *)
  val unsupportedError : string * string -> 'a

  (* `numericalError (opName, msg)` raises `NnError` with `NumericalError`.

     Raises: `NnError` unconditionally. *)
  val numericalError : string * string -> 'a

  (* `ioError (opName, msg)` raises `NnError` with `IoError`.

     Raises: `NnError` unconditionally. *)
  val ioError : string * string -> 'a
end
