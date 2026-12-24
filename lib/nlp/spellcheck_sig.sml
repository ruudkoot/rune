(* Unified spellchecking over SymSpell, BK-tree, Hunspell dictionaries, and
   `NlpDoc.t` documents.

   Area: Machine learning, NLP, and vision

   See also: `NLP_SIMILARITY`, `HUNSPELL`, `NLP_DOC`, `NLP_SPAN` *)
signature SPELLCHECK =
sig
  (* SymSpell symmetric-delete approximate dictionary index. *)
  type symspell

  (* Ranked candidate returned by `lookupSymSpell`. *)
  type symspell_hit = {
    term : string,
    distance : int,
    frequency : int
  }

  (* Edit-distance metric for `bktree`. *)
  datatype metric =
      Levenshtein         (* Standard Levenshtein distance. *)
    | DamerauLevenshtein  (* Unrestricted Damerau-Levenshtein distance. *)
    | Osa                 (* Optimal String Alignment distance. *)

  (* Burkhard-Keller metric tree for approximate string lookup. *)
  type bktree

  (* Candidate returned by `lookupBkTree`. *)
  type bktree_hit = {
    term : string,
    distance : int
  }

  (* Unified spellchecker backed by Hunspell or a frequency list plus user words. *)
  type checker

  (* Misspelling diagnostic aligned to a byte span in an `NlpDoc.t`. *)
  type diagnostic = {
    span : NlpSpan.byte_span,
    token : string,
    suggestions : string list
  }

  (* `buildSymSpell {maxEditDistance, prefixLength} entries` builds a SymSpell index from `(term, frequency)` pairs.

     Raises: `NlpError.Error` with `Format` if `maxEditDistance < 0` or `prefixLength < 1`.

     Example: `let val ss = Spellcheck.buildSymSpell {maxEditDistance = 2, prefixLength = 7} [("hello", 100)] in length (Spellcheck.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 5} "helo") = 1 end` *)
  val buildSymSpell : {maxEditDistance : int, prefixLength : int} -> (string * int) list -> symspell

  (* `lookupSymSpell ss {maxEditDistance, maxSuggestions} query` finds terms within `maxEditDistance`, ranked by distance then frequency.

     Raises: `NlpError.Error` with `Format` if `maxEditDistance < 0` or exceeds the index's built distance.

     Example: `let val ss = Spellcheck.buildSymSpell {maxEditDistance = 2, prefixLength = 7} [("their", 50), ("there", 100)] in #term (hd (Spellcheck.lookupSymSpell ss {maxEditDistance = 1, maxSuggestions = 2} "ther")) = "there" end` *)
  val lookupSymSpell : symspell -> {maxEditDistance : int, maxSuggestions : int} -> string -> symspell_hit list

  (* `buildBkTree m words` builds a BK-tree over `words` using metric `m`.

     Example: `let val bk = Spellcheck.buildBkTree Spellcheck.Levenshtein ["book", "books", "cake"] in length (Spellcheck.lookupBkTree bk {maxDistance = 1, maxSuggestions = 5} "boook") >= 1 end` *)
  val buildBkTree : metric -> string list -> bktree

  (* `lookupBkTree bk {maxDistance, maxSuggestions} query` returns sorted terms within `maxDistance` under `bk`'s metric.

     Raises: `NlpError.Error` with `Format` if `maxDistance < 0`.

     Example: `let val bk = Spellcheck.buildBkTree Spellcheck.DamerauLevenshtein ["ca", "abc"] in #term (hd (Spellcheck.lookupBkTree bk {maxDistance = 2, maxSuggestions = 2} "abc")) = "abc" end` *)
  val lookupBkTree : bktree -> {maxDistance : int, maxSuggestions : int} -> string -> bktree_hit list

  (* `fromHunspell dict` wraps a loaded `Hunspell.dict` as a unified `checker`. *)
  val fromHunspell : Hunspell.dict -> checker

  (* `fromFrequencyList opts entries` builds a SymSpell-backed `checker` from `(term, frequency)` pairs.

     Raises: `NlpError.Error` with `Format` if `opts` bounds are invalid.

     Example: `Spellcheck.check (Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("rune", 10)]) "rune"` *)
  val fromFrequencyList : {maxEditDistance : int, prefixLength : int} -> (string * int) list -> checker

  (* `addUserWords words chk` returns `chk` extended with custom dictionary `words`.

     Example: `let val c = Spellcheck.fromFrequencyList {maxEditDistance = 1, prefixLength = 5} [] in Spellcheck.check (Spellcheck.addUserWords ["sml"] c) "sml" end` *)
  val addUserWords : string list -> checker -> checker

  (* `check chk word` returns `true` if `word` is accepted by `chk`.

     Example: `not (Spellcheck.check (Spellcheck.fromFrequencyList {maxEditDistance = 1, prefixLength = 5} [("cat", 1)]) "cta")` *)
  val check : checker -> string -> bool

  (* `suggest chk {maxSuggestions} word` returns up to `maxSuggestions` ranked spelling corrections for `word`.

     Example: `Spellcheck.suggest (Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("world", 10)]) {maxSuggestions = 3} "wrld" = ["world"]` *)
  val suggest : checker -> {maxSuggestions : int} -> string -> string list

  (* `checkDoc chk {maxSuggestions} doc` checks word tokens in `doc` and returns span-aligned misspelling diagnostics.

     Example: `let val c = Spellcheck.fromFrequencyList {maxEditDistance = 2, prefixLength = 7} [("hello", 10), ("world", 10)] in length (Spellcheck.checkDoc c {maxSuggestions = 2} (NlpDoc.empty "Hello, wrld!")) = 1 end` *)
  val checkDoc : checker -> {maxSuggestions : int} -> NlpDoc.t -> diagnostic list
end
