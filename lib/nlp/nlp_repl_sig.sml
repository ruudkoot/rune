(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `NlpDoc.t`, `Tokenizer.encoding`, and `NlpParse.tree`, plus
   Wadler-Lindig formatters for `NlpEval.classification_report`, activated upon
   `rune-repl --library nlp` or `:load nlp`.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `TOKENIZER`, `NLP_PARSE`, `NLP_EVAL`, `Pretty`, `Compiler` *)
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

  (* `prettyEncoding enc` formats `enc` as a `unit Pretty.doc` using `!ascii` and `!maxTokens`.

     Example: `let val tok = Tokenizer.fromParts NlpLimits.strict {normalizer = NONE, preTokenizer = SOME Tokenizer.PreWhitespace, model = Tokenizer.ModelWordLevel {vocab = [("a", 0), ("<unk>", 1)], unkToken = "<unk>"}, postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE} val enc = Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "a" in String.isSubstring "Encoding:" (Pretty.render 80 (NlpRepl.prettyEncoding enc)) end` *)
  val prettyEncoding : Tokenizer.encoding -> unit Pretty.doc

  (* `prettyParseTree tree` formats constituency `tree` as a `unit Pretty.doc` using `!ascii`.

     Example: `String.isSubstring "NP" (Pretty.render 80 (NlpRepl.prettyParseTree (NlpParse.Node ("NP", [NlpParse.Leaf ("NN", "dog")]))))` *)
  val prettyParseTree : NlpParse.tree -> unit Pretty.doc

  (* `prettyEval rep` formats classification report `rep` as a `unit Pretty.doc` using `!ascii`.

     Example: `String.isSubstring "Eval:" (Pretty.render 80 (NlpRepl.prettyEval (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]})))` *)
  val prettyEval : NlpEval.classification_report -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for `NlpDoc.t`,
     `Tokenizer.encoding`, and `NlpParse.tree`.

     In batch programs compiled by `rune` without a REPL, this is a zero-cost no-op.

     Example: `(NlpRepl.installPrinters (); true)` *)
  val installPrinters : unit -> unit
end
