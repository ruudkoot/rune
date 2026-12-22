(* Dictionary-aware and rule-based lemmatization over UPOS tags and documents.

   Area: Machine learning, NLP, and vision

   See also: `STEMMER`, `NLP_DOC` *)
signature LEMMATIZER =
sig
  (* Coarse part-of-speech categories used to select lemmatization rules. *)
  datatype pos =
      Noun   (* Nominal words (`NOUN`, `PROPN`). *)
    | Verb   (* Verbal and auxiliary words (`VERB`, `AUX`). *)
    | Adj    (* Adjectives (`ADJ`). *)
    | Adv    (* Adverbs (`ADV`). *)
    | Other  (* Closed-class, punctuation, or unknown tags. *)

  (* `uposToPos tag` maps a Universal Dependencies POS tag string to `pos`.

     Example: `Lemmatizer.uposToPos "VERB" = Lemmatizer.Verb andalso Lemmatizer.uposToPos "PUNCT" = Lemmatizer.Other` *)
  val uposToPos : string -> pos

  (* `lemmatizeEnglish pos word` normalizes English `word` under `pos` using irregular exceptions and inflection rules.

     Example: `Lemmatizer.lemmatizeEnglish Lemmatizer.Verb "running" = "run"` *)
  val lemmatizeEnglish : pos -> string -> string

  (* `morphy {lookup} pos word` applies WordNet Morphy suffix detachment, returning the first base form accepted by `lookup`.

     Example: `Lemmatizer.morphy {lookup = fn (p, w) => p = Lemmatizer.Noun andalso w = "goose"} Lemmatizer.Noun "geese" = "goose"` *)
  val morphy : {lookup : pos * string -> bool} -> pos -> string -> string

  (* `fromStemFn stemFn pos word` adapts an external morphological stemmer (such as Hunspell) into a `pos -> string -> string` lemmatizer.

     Example: `Lemmatizer.fromStemFn (fn w => if w = "running" then ["run"] else []) Lemmatizer.Verb "running" = "run"` *)
  val fromStemFn : (string -> string list) -> pos -> string -> string

  (* `lemmatizeDoc lemmaFn doc` populates `#lemma` on every token in `doc` using `lemmaFn` and the token's `#upos` tag.

     Example: `Vector.length (NlpDoc.tokens (Lemmatizer.lemmatizeDoc Lemmatizer.lemmatizeEnglish (NlpDoc.empty "hi"))) = 0` *)
  val lemmatizeDoc : (pos -> string -> string) -> NlpDoc.t -> NlpDoc.t
end
