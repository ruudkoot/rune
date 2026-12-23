(* Structured error categories and diagnostics for `lib/nlp`.

   Area: Machine learning, NLP, and vision

   See also: `NLP_LIMITS`, `NLP_SPAN` *)
signature NLP_ERROR =
sig
  (* Machine-readable classification of errors raised across `lib/nlp`. *)
  datatype category =
      Syntax        (* Malformed syntax in grammar, S-expression, or rule input. *)
    | Utf8          (* Invalid UTF-8 byte sequence or misaligned scalar offset. *)
    | Format        (* Corrupted or unsupported binary or text file format. *)
    | Vocab         (* Missing, duplicate, or out-of-range vocabulary token. *)
    | Regex         (* Invalid regular expression pattern or step limit exceeded. *)
    | Affix         (* Malformed Hunspell affix rule or dictionary entry. *)
    | Model         (* Incompatible or invalid statistical or neural model payload. *)
    | LimitExceeded (* Input or intermediate allocation exceeded `NlpLimits.t`. *)
    | Convergence   (* Iterative solver or EM trainer failed to converge. *)
    | Unsupported   (* Requested feature, preset, or version is unsupported. *)

  (* Diagnostic payload carried by `Error`, including optional source location. *)
  type info = {
    category : category,
    message : string,
    pos : SourcePos.pos option
  }

  (* Raised on parsing, encoding, resource-limit, or model errors in `lib/nlp`. *)
  exception Error of info

  (* `categoryToString c` returns the canonical constructor name of `c`.

     Example: `NlpError.categoryToString NlpError.LimitExceeded = "LimitExceeded"` *)
  val categoryToString : category -> string

  (* `format info` renders a diagnostic payload as a single-line human message.

     Example: `NlpError.format {category = NlpError.Syntax, message = "bad token", pos = NONE} = "Syntax: bad token"` *)
  val format : info -> string

  (* `exnToString ex` formats `Error` payloads via `format` and other exceptions via `General.exnMessage`.

     Example: `NlpError.exnToString (NlpError.Error {category = NlpError.Vocab, message = "missing", pos = NONE}) = "Vocab: missing"` *)
  val exnToString : exn -> string

  (* `fail (cat, msg)` raises `Error {category = cat, message = msg, pos = NONE}`.

     Raises: `NlpError.Error` always. *)
  val fail : category * string -> 'a

  (* `failAt (cat, msg, p)` raises `Error {category = cat, message = msg, pos = SOME p}`.

     Raises: `NlpError.Error` always. *)
  val failAt : category * string * SourcePos.pos -> 'a
end
