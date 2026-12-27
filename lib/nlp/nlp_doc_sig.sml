(* Immutable document container for text, tokens, sentences, entities, and metadata.

   Area: Machine learning and NLP

   See also: `NLP_SPAN`, `NLP_ERROR` *)
signature NLP_DOC =
sig
  (* Annotated token aligned to `NlpSpan.byte_span` with CoNLL-U morphosyntactic fields. *)
  type token = {
    id : int,
    form : string,
    span : NlpSpan.byte_span,
    lemma : string option,
    upos : string option,
    xpos : string option,
    feats : (string * string) list,
    head : int option,
    deprel : string option,
    spaceAfter : bool
  }

  (* Named entity mention over a half-open token interval `[startToken, endToken)`. *)
  type entity = {
    label : string,
    startToken : int,
    endToken : int,
    span : NlpSpan.byte_span,
    score : real
  }

  (* Sentence boundary over a half-open token interval `[startToken, endToken)`. *)
  type sentence = {
    startToken : int,
    endToken : int,
    span : NlpSpan.byte_span
  }

  (* Immutable annotated NLP document. *)
  type t

  (* `empty s` creates an unannotated document holding raw UTF-8 text `s`.

     Example: `NlpDoc.text (NlpDoc.empty "hi") = "hi"` *)
  val empty : string -> t

  (* `fromTokens {text, tokens, sentences}` builds a document from precomputed tokens and sentences.

     Raises: `NlpError.Error` with `Format` if token or sentence spans or indices are invalid. *)
  val fromTokens : {text : string, tokens : token vector, sentences : sentence vector} -> t

  (* `text doc` returns the raw UTF-8 text of `doc`.

     Example: `NlpDoc.text (NlpDoc.empty "Rune") = "Rune"` *)
  val text : t -> string

  (* `tokens doc` returns the dense token vector of `doc`. *)
  val tokens : t -> token vector

  (* `sentences doc` returns the sentence span vector of `doc`. *)
  val sentences : t -> sentence vector

  (* `entities doc` returns the named-entity span vector of `doc`. *)
  val entities : t -> entity vector

  (* `language doc` returns the optional BCP-47/ISO language tag of `doc`.

     Example: `NlpDoc.language (NlpDoc.withLanguage "en" (NlpDoc.empty "hi")) = SOME "en"` *)
  val language : t -> string option

  (* `props doc` returns all document metadata key-value pairs in ascending key order.

     Example: `NlpDoc.props (NlpDoc.withProp ("src", "wiki") (NlpDoc.empty "")) = [("src", "wiki")]` *)
  val props : t -> (string * string) list

  (* `prop (doc, k)` looks up metadata property `k` on `doc`.

     Example: `NlpDoc.prop (NlpDoc.withProp ("k", "v") (NlpDoc.empty ""), "k") = SOME "v"` *)
  val prop : t * string -> string option

  (* `withTokens toks doc` returns `doc` with its token vector replaced by `toks`.

     Raises: `NlpError.Error` with `Format` if any token span exceeds `text doc`
     or existing sentence/entity token ranges exceed `toks`. *)
  val withTokens : token vector -> t -> t

  (* `withSentences sents doc` returns `doc` with its sentence vector replaced by `sents`.

     Raises: `NlpError.Error` with `Format` if any sentence range or span is out of bounds. *)
  val withSentences : sentence vector -> t -> t

  (* `withEntities ents doc` returns `doc` with its entity vector replaced by `ents`.

     Raises: `NlpError.Error` with `Format` if any entity range or span is out of bounds. *)
  val withEntities : entity vector -> t -> t

  (* `withLanguage lang doc` sets the language tag of `doc` to `SOME lang`.

     Example: `NlpDoc.language (NlpDoc.withLanguage "nl" (NlpDoc.empty "hoi")) = SOME "nl"` *)
  val withLanguage : string -> t -> t

  (* `withProp (k, v) doc` returns `doc` with metadata property `k` set to `v`.

     Example: `NlpDoc.prop (NlpDoc.withProp ("a", "1") (NlpDoc.empty ""), "a") = SOME "1"` *)
  val withProp : string * string -> t -> t

  (* `sentenceTokens (doc, sentIdx)` returns the slice of tokens belonging to sentence `sentIdx`.

     Raises: `Subscript` if `sentIdx < 0` or `sentIdx >= Vector.length (sentences doc)`. *)
  val sentenceTokens : t * int -> token vector
end
