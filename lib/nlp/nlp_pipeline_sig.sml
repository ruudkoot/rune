(* Composable functional NLP pipelines over `NlpDoc.t` integrating
   segmentation, language detection, lemmatization, POS/NER tagging, and dependency parsing.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_SEGMENT`, `LANG_DETECT`, `LEMMATIZER`, `HUNSPELL`, `NLP_TAG`, `NLP_PARSE` *)
signature NLP_PIPELINE =
sig
  (* Part-of-speech tagger backend supported by `withPosTagger`. *)
  datatype pos_tagger =
      PosPerceptron of NlpTag.perceptron_model  (* Averaged Structured Perceptron tagger. *)
    | PosHmm of NlpTag.hmm_model                (* First-order Hidden Markov Model tagger. *)
    | PosCrf of NlpTag.crf_model                (* First-order Linear-Chain CRF tagger. *)
    | PosCustom of string vector -> string vector (* Custom token-sequence tagger function. *)

  (* Named-entity recognizer backend supported by `withNerTagger`. *)
  datatype ner_tagger =
      NerPerceptron of NlpTag.scheme * NlpTag.perceptron_model (* Perceptron sequence NER with chunk scheme. *)
    | NerHmm of NlpTag.scheme * NlpTag.hmm_model               (* HMM sequence NER with chunk scheme. *)
    | NerCrf of NlpTag.scheme * NlpTag.crf_model               (* Linear-chain CRF NER with chunk scheme. *)
    | NerGazetteer of NlpTag.gazetteer                         (* Aho-Corasick gazetteer entity matcher. *)
    | NerRegex of (string * string) list                       (* `(pattern, label)` `Regex.PcreLite` rules. *)

  (* Immutable composable document-processing pipeline. *)
  type t

  (* Empty identity pipeline with no processing stages.

     Example: `NlpPipeline.stageNames NlpPipeline.empty = []` *)
  val empty : t

  (* `withStage (name, stageFn) pipe` appends a named `NlpDoc.t -> NlpDoc.t` stage to `pipe`.

     Example: `NlpPipeline.stageNames (NlpPipeline.withStage ("upper", fn d => NlpDoc.withProp ("k", "v") d) NlpPipeline.empty) = ["upper"]` *)
  val withStage : string * (NlpDoc.t -> NlpDoc.t) -> t -> t

  (* `withSegmenter punktOpt pipe` appends UAX #29 tokenization and Punkt or UAX #29 sentence segmentation to `pipe`.

     Example: `Vector.length (NlpDoc.tokens (NlpPipeline.run (NlpPipeline.withSegmenter NONE NlpPipeline.empty) "Hi there.")) = 3` *)
  val withSegmenter : NlpSegment.punkt_model option -> t -> t

  (* `withLangDetect det pipe` appends language identification using `det` to `pipe`.

     Example: `NlpDoc.language (NlpPipeline.run (NlpPipeline.withLangDetect LangDetect.defaultDetector NlpPipeline.empty) "The quick brown fox jumps over the lazy dog.") = SOME "en"` *)
  val withLangDetect : LangDetect.detector -> t -> t

  (* `withLemmatizer lemmaFn pipe` appends token lemmatization using `lemmaFn` to `pipe`.

     Example: `let val p = NlpPipeline.withLemmatizer Lemmatizer.lemmatizeEnglish (NlpPipeline.withPosTagger (NlpPipeline.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "VERB"))) (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "running"), 0)) = SOME "run" end` *)
  val withLemmatizer : (Lemmatizer.pos -> string -> string) -> t -> t

  (* `withMorphyLemmatizer {lookup} pipe` appends WordNet Morphy lemmatization backed by `lookup` to `pipe`.

     Example: `let val p = NlpPipeline.withMorphyLemmatizer {lookup = fn (_, w) => w = "goose"} (NlpPipeline.withPosTagger (NlpPipeline.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "NOUN"))) (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "geese"), 0)) = SOME "goose" end` *)
  val withMorphyLemmatizer : {lookup : Lemmatizer.pos * string -> bool} -> t -> t

  (* `withHunspellLemmatizer dict pipe` appends Hunspell morphological lemmatization using `dict` to `pipe`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} val p = NlpPipeline.withHunspellLemmatizer d (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "cats"), 0)) = SOME "cat" end` *)
  val withHunspellLemmatizer : Hunspell.dict -> t -> t

  (* `withPosTagger tagger pipe` appends part-of-speech tagging to `pipe`, setting `#upos` on every token.

     Example: `let val m = NlpTag.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["dog"], Vector.fromList ["NOUN"])] val p = NlpPipeline.withPosTagger (NlpPipeline.PosPerceptron m) (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in #upos (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "dog"), 0)) = SOME "NOUN" end` *)
  val withPosTagger : pos_tagger -> t -> t

  (* `withNerTagger tagger pipe` appends named-entity recognition to `pipe`, updating document entities.

     Raises: `NlpError.Error` with `Regex`, `Format`, or `LimitExceeded` when building a `NerRegex` stage with invalid rules.

     Example: `let val g = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("Paris", "LOC")] val p = NlpPipeline.withNerTagger (NlpPipeline.NerGazetteer g) (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in Vector.length (NlpDoc.entities (NlpPipeline.run p "Visit paris.")) = 1 end` *)
  val withNerTagger : ner_tagger -> t -> t

  (* `withDepParser model pipe` appends transition-based dependency parsing to `pipe`.

     Example: `let val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 2}}]} val m = NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 3, seed = 0w1} [d] val p = NlpPipeline.withDepParser m NlpPipeline.empty in #head (Vector.sub (NlpDoc.tokens (NlpPipeline.runDoc p d), 0)) = SOME 0 end` *)
  val withDepParser : NlpParse.dep_model -> t -> t

  (* `stageNames pipe` returns the stage names of `pipe` in execution order.

     Example: `NlpPipeline.stageNames (NlpPipeline.withLangDetect LangDetect.defaultDetector (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) = ["segment", "langDetect"]` *)
  val stageNames : t -> string list

  (* `runDoc pipe doc` runs every stage in `pipe` sequentially on `doc`.

     Raises: `NlpError.Error` if `doc` text exceeds `NlpLimits.defaults` or any stage fails.

     Example: `NlpDoc.text (NlpPipeline.runDoc NlpPipeline.empty (NlpDoc.empty "hi")) = "hi"` *)
  val runDoc : t -> NlpDoc.t -> NlpDoc.t

  (* `run pipe text` builds `NlpDoc.empty text` and executes `pipe` on it.

     Raises: `NlpError.Error` if `text` exceeds `NlpLimits.defaults` or any stage fails.

     Example: `NlpDoc.text (NlpPipeline.run NlpPipeline.empty "Rune") = "Rune"` *)
  val run : t -> string -> NlpDoc.t

  (* `runBatch pipe texts` runs `pipe` on every input string in `texts`, preserving order.

     Raises: `NlpError.Error` if any string exceeds `NlpLimits.defaults` or fails a stage.

     Example: `List.length (NlpPipeline.runBatch (NlpPipeline.withSegmenter NONE NlpPipeline.empty) ["One.", "Two."]) = 2` *)
  val runBatch : t -> string list -> NlpDoc.t list
end
