(* Display-only REPL configuration and pretty-printing hooks for NLP values.

   Installs `Compiler.addPrettyPrinter` hooks for `NlpDoc.t` and `NlpParse.tree`,
   plus Wadler-Lindig formatters for `NlpEval.classification_report`, activated
   upon `rune-repl --library nlp`.

   Area: Machine learning and NLP

   Equivalents: spaCy `Doc` / NLTK `Tree` pretty-printing; Poly/ML
   `PolyML.addPrettyPrinter`; `PrettyRepl`.

   See also: `NLP_DOC`, `NLP_PARSE`, `NLP_EVAL`, `PrettyRepl`, `Pretty`, `Compiler` *)
signature NLP_REPL =
sig
  (* Display options controlling token truncation, ASCII vs UTF-8 glyphs, and byte spans. *)
  type print_options = {
    maxTokens : int, (* Maximum tokens or entries displayed in REPL pretty output (`default: 24`). *)
    ascii : bool,    (* When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (`default: false`). *)
    showSpans : bool (* When `true`, show byte spans on formatted tokens and entities (`default: true`). *)
  }

  (* Default NLP REPL print options (`maxTokens = 24`, `ascii = false`, `showSpans = true`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL NLP print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and legacy toggle refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current synchronized REPL print options. *)
  val getPrintOptions : unit -> print_options

  (* Maximum tokens or entries displayed in REPL pretty output (default `24`). *)
  val maxTokens : int ref

  (* When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`). *)
  val ascii : bool ref

  (* When `true`, show byte spans on formatted tokens and entities (default `true`). *)
  val showSpans : bool ref

  (* `prettyDoc doc` formats `doc` as a `unit Pretty.doc` using the current REPL display refs.

     Example: `String.isSubstring "Doc:" (Pretty.render 80 (NlpRepl.prettyDoc (NlpSegment.segmentDoc NONE "Hello.")))` *)
  val prettyDoc : NlpDoc.t -> unit Pretty.doc

  (* `prettyParseTree tree` formats constituency `tree` as a `unit Pretty.doc` using `!ascii`.

     Example: `String.isSubstring "NP" (Pretty.render 80 (NlpRepl.prettyParseTree (NlpParse.Node ("NP", [NlpParse.Leaf ("NN", "dog")]))))` *)
  val prettyParseTree : NlpParse.tree -> unit Pretty.doc

  (* `prettyEval rep` formats classification report `rep` as a `unit Pretty.doc` using `!ascii`.

     Example: `String.isSubstring "Eval:" (Pretty.render 80 (NlpRepl.prettyEval (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]})))` *)
  val prettyEval : NlpEval.classification_report -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for `NlpDoc.t` and `NlpParse.tree`.

     In batch programs compiled by `rune` without a REPL, this is a zero-cost no-op.

     Example: `(NlpRepl.installPrinters (); true)` *)
  val installPrinters : unit -> unit
end
