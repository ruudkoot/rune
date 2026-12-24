(* Pure Standard ML '97 Hunspell `.aff`/`.dic` morphological spellchecker,
   compound validator, stemmer, analyzer, and ranked suggester.

   Area: Machine learning, NLP, and vision

   See also: `NLP_LIMITS`, `NLP_ERROR`, `NLP_SIMILARITY`, `SPELLCHECK` *)
signature HUNSPELL =
sig
  (* Loaded Hunspell dictionary and affix rules. *)
  type dict

  (* Morphological derivation analysis returned by `analyze`. *)
  type morph_analysis = {
    stem : string,
    prefixes : string list,
    suffixes : string list,
    fields : (string * string) list
  }

  (* `loadStrings {limits, aff, dic}` parses Hunspell `.aff` and `.dic` text under resource caps `limits`.

     Raises: `NlpError.Error` with `Affix`, `Format`, `Utf8`, or `LimitExceeded` on invalid or oversized inputs.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SET UTF-8\n", dic = "1\nhello\n"} in Hunspell.check d "hello" end` *)
  val loadStrings : {limits : NlpLimits.t, aff : string, dic : string} -> dict

  (* `loadFiles {limits, affPath, dicPath}` loads plain or `.gz` Hunspell `.aff` and `.dic` files under `limits`.

     Raises: `NlpError.Error` on I/O, decompression, format, or resource-limit violations. *)
  val loadFiles : {limits : NlpLimits.t, affPath : string, dicPath : string} -> dict

  (* `addWord (d, word)` returns a dictionary extending `d` with bare root `word`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "", dic = "0\n"} in Hunspell.check (Hunspell.addWord (d, "rune")) "rune" end` *)
  val addWord : dict * string -> dict

  (* `addWordWithAffix (d, word, example)` adds `word` inheriting the affix flags of `example` in `d`.

     Raises: `NlpError.Error` with `Vocab` if `example` is not found in `d`. *)
  val addWordWithAffix : dict * string * string -> dict

  (* `check d word` returns `true` iff `word` is accepted by `d` via direct, affixed, case-folded, or compound rules.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in Hunspell.check d "cats" end` *)
  val check : dict -> string -> bool

  (* `suggest d {maxSuggestions} word` returns ranked spelling corrections for `word`, capped by `maxSuggestions`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "TRY esia\n", dic = "1\ntest\n"} in List.exists (fn s => s = "test") (Hunspell.suggest d {maxSuggestions = 5} "tset") end` *)
  val suggest : dict -> {maxSuggestions : int} -> string -> string list

  (* `stem d word` returns deduplicated dictionary stems matching `word`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in Hunspell.stem d "cats" = ["cat"] end` *)
  val stem : dict -> string -> string list

  (* `analyze d word` returns all valid morphological analyses of `word` under `d`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} in length (Hunspell.analyze d "cats") >= 1 end` *)
  val analyze : dict -> string -> morph_analysis list

  (* `generate d (word, example)` inflects `word` analogously to the morphological form of `example`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "2\ncat/S\ndog/S\n"} in Hunspell.generate d ("dog", "cats") = ["dogs"] end` *)
  val generate : dict -> string * string -> string list
end
