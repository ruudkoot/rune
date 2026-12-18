(* Structured MathML parsing, validation, Content MathML, intent, layout, and
   evaluation errors.

   Area: XML and Web

   See also: `MATHML_LIMITS`, `MATHML_TYPES`, `MATHML_VALIDATE` *)
signature MATHML_ERROR =
sig
  (* Machine-distinguishable category of a MathML failure. *)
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

  (* Diagnostic payload with error category, stable short code, optional XML source span, and message. *)
  type error = {
    kind : kind,
    code : string,
    span : XmlPos.span option,
    message : string
  }

  (* Raised on MathML parse, validation, intent, share-cycle, layout, evaluation, or resource-limit errors. *)
  exception Error of error

  (* `fail (kind, code, message)` raises `Error` with `span = NONE`. *)
  val fail : kind * string * string -> 'a

  (* `failAt (kind, code, span, message)` raises `Error` attached to XML source `span`. *)
  val failAt : kind * string * XmlPos.span option * string -> 'a

  (* `toString err` formats `err` as `"[CODE] message"`.

     Example: `MathmlError.toString {kind = MathmlError.IntentError, code = "MML-INTENT", span = NONE, message = "bad"} = "[MML-INTENT] bad"` *)
  val toString : error -> string
end
