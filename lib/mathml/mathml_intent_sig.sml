(* W3C MathML 4.0 `intent` and `arg` expression parser, `$ref` binding
   validator, Core Intent Properties, and ClearSpeak / SimpleSpeak accessible
   speech synthesis.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_VALIDATE` *)
signature MATHML_INTENT =
sig
  (* Parsed W3C MathML 4.0 `intent` expression AST. *)
  datatype intent_expr =
      Concept of {name : string, properties : string list}
    | Literal of string
    | ArgRef of {name : string, properties : string list}
    | Apply of {head : intent_expr, args : intent_expr list, properties : string list}

  (* Accessibility speech verbosity style for `toSpeech`. *)
  datatype speech_style = SimpleSpeak | ClearSpeak

  (* `parseWith limits s` parses a MathML 4.0 `intent` attribute string under `limits`.

     Raises: `MathmlError.Error` (`IntentError` or `LimitExceeded`) on malformed syntax or excessive nesting. *)
  val parseWith : MathmlLimits.limits -> string -> intent_expr

  (* `parse s` parses a MathML 4.0 `intent` attribute string under `MathmlLimits.defaults`.

     Example: `case MathmlIntent.parse "power($x, 2)" of MathmlIntent.Apply _ => true | _ => false` *)
  val parse : string -> intent_expr

  (* `toString expr` formats `expr` back to canonical MathML 4.0 `intent` syntax.

     Example: `MathmlIntent.toString (MathmlIntent.parse "open-interval($a, $b)") = "open-interval($a, $b)"` *)
  val toString : intent_expr -> string

  (* `referencedArgs expr` returns all `$name` argument names referenced inside `expr` in left-to-right order. *)
  val referencedArgs : intent_expr -> string list

  (* `collectDeclaredArgs node` returns all `arg="..."` attribute names declared on descendants of `node` (stopping at nested `intent` scopes). *)
  val collectDeclaredArgs : MathmlTypes.node -> (string * MathmlTypes.node) list

  (* `validateNode node` validates `intent` syntax and `$arg` bindings across `node`, returning diagnostic messages. *)
  val validateNode : MathmlLimits.limits -> MathmlTypes.node -> string list

  (* `toSpeech {style} node` synthesizes accessible natural-language speech text for `node`, honoring MathML 4.0 `intent`/`arg` expressions and Core Intent Properties. *)
  val toSpeech : {style : speech_style} -> MathmlTypes.node -> string

  (* `documentToSpeech {style} doc` synthesizes accessible speech for an entire MathML `document`. *)
  val documentToSpeech : {style : speech_style} -> MathmlTypes.document -> string
end
