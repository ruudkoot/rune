(* MathmlError: Structured error categories and helpers (docs/plans/lib/mathml.md, M2).

   Implements: MATHML_ERROR *)
structure MathmlError :> MATHML_ERROR =
struct
  datatype kind =
      XmlError
    | SchemaError
    | AttributeError
    | EntityError
    | ContentError
    | IntentError
    | ShareCycle
    | LayoutError
    | EvalError
    | LimitExceeded

  type error = {
    kind : kind,
    code : string,
    span : XmlPos.span option,
    message : string
  }

  exception Error of error

  fun fail (kind, code, message) =
    raise Error {kind = kind, code = code, span = NONE, message = message}

  fun failAt (kind, code, span, message) =
    raise Error {kind = kind, code = code, span = span, message = message}

  fun toString ({code, message, ...} : error) : string =
    "[" ^ code ^ "] " ^ message
end
