(* Structured diagnostic error codes, payload type, exception, and failure
   helpers for `lib/autograd`.

   Equivalents: PyTorch `RuntimeError` autograd diagnostics,
   JAX differentiation error checks.

   Area: Numerical computing and statistics *)
signature AUTOGRAD_ERROR =
sig
  (* Diagnostic error classification for forward- and reverse-mode AD. *)
  datatype error_code =
      NotScalarLoss       (* Reverse-mode `grad` called on a non-scalar output tensor. *)
    | TapeClosed          (* Operation or backward pass attempted on a closed tape. *)
    | DtypeMismatch       (* Operand dtypes do not match for an AD operation. *)
    | UnsupportedDtype    (* Operation does not support the given tensor dtype. *)
    | ShapeMismatch       (* Operand shapes are incompatible for an AD operation. *)
    | NonFiniteGradient   (* Non-finite (`NaN` or `Inf`) value encountered during differentiation. *)
    | DegenerateSpectrum  (* Nearly repeated eigenvalues or singular values caused numerical degeneracy. *)
    | GradCheckFailed     (* Finite-difference gradient verification exceeded tolerance. *)
    | InvalidArgument     (* Invalid configuration, axis, or parameter passed to AD. *)

  (* Structured error payload carried by `Error` and `AutogradError`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all automatic differentiation domain and graph errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception AutogradError of info

  (* `codeToString code` returns the canonical name of `code`. *)
  val codeToString : error_code -> string

  (* `message info` returns the diagnostic message string of `info`. *)
  val message : info -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `AutogradError {code = code, message = msg}`.

     Raises: `AutogradError` unconditionally. *)
  val fail : error_code * string -> 'a
end
