(* Display-only REPL configuration and `Compiler.addPrettyPrinter` hooks for
   `NlpDoc.t` and `NlpParse.tree`, plus Wadler-Lindig formatters for
   `NlpEval.classification_report`, activated upon `rune-repl --library nlp`.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_PARSE`, `NLP_EVAL`, `Pretty`, `Compiler` *)
signature NLP_REPL =
sig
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
