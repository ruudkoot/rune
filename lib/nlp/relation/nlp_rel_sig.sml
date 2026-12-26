(* Bidirectional columnar DataFrame bridges between `lib/nlp`,
   `lib/nlp/speech`, and `lib/relation` (`Rel.t`), exposing typed `RelCol`
   witnesses and round-trip conversions for documents, CoNLL-U sentences,
   entities, TF-IDF matrices, n-grams, language predictions, Hunspell
   diagnostics, and speech transcripts.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_CORPUS`, `NLP_STATS`, `LANG_DETECT`, `HUNSPELL`,
   `SPEECH_TRANSCRIPT`, `REL`, `REL_COL` *)
signature NLP_REL =
sig
  (* ---- Shared Typed Column Witnesses ---- *)

  (* 0-based document index column witness (`"doc_id"`). *)
  val colDocId : int RelCol.col

  (* 0-based sentence index column witness (`"sent_id"`). *)
  val colSentId : int RelCol.col

  (* 1-based token identifier column witness (`"token_id"`). *)
  val colTokenId : int RelCol.col

  (* Surface token form column witness (`"form"`). *)
  val colForm : string RelCol.col

  (* Lemmatized token form column witness (`"lemma"`). *)
  val colLemma : string RelCol.col

  (* Universal POS tag column witness (`"upos"`). *)
  val colUpos : string RelCol.col

  (* Language-specific POS tag column witness (`"xpos"`). *)
  val colXpos : string RelCol.col

  (* Pipe-delimited morphological features column witness (`"feats"`). *)
  val colFeats : string RelCol.col

  (* Dependency head token index column witness (`"head"`). *)
  val colHead : int RelCol.col

  (* Universal dependency relation label column witness (`"deprel"`). *)
  val colDeprel : string RelCol.col

  (* 0-based inclusive UTF-8 byte start offset column witness (`"start_byte"`). *)
  val colStartByte : int RelCol.col

  (* 0-based exclusive UTF-8 byte end offset column witness (`"end_byte"`). *)
  val colEndByte : int RelCol.col

  (* Entity or category label column witness (`"label"`). *)
  val colLabel : string RelCol.col

  (* Numeric confidence or association score column witness (`"score"`). *)
  val colScore : real RelCol.col

  (* Vocabulary term column witness (`"term"`). *)
  val colTerm : string RelCol.col

  (* Space-joined n-gram string column witness (`"ngram"`). *)
  val colNgram : string RelCol.col

  (* Integer frequency or document-frequency count column witness (`"count"`). *)
  val colCount : int RelCol.col

  (* TF-IDF weight column witness (`"tfidf"`). *)
  val colTfidf : real RelCol.col

  (* ISO 639-1 or BCP-47 language code column witness (`"lang"`). *)
  val colLang : string RelCol.col

  (* ISO 15924 script code column witness (`"script"`). *)
  val colScript : string RelCol.col

  (* Boolean validity or reliability flag column witness (`"valid"`). *)
  val colValid : bool RelCol.col

  (* Comma-separated spelling suggestions column witness (`"suggestions"`). *)
  val colSuggestions : string RelCol.col

  (* Speech transcript segment identifier column witness (`"segment_id"`). *)
  val colSegmentId : int RelCol.col

  (* Speech segment start time in seconds column witness (`"start_sec"`). *)
  val colStartSec : real RelCol.col

  (* Speech segment end time in seconds column witness (`"end_sec"`). *)
  val colEndSec : real RelCol.col

  (* Speaker or voice label column witness (`"speaker"`). *)
  val colSpeaker : string RelCol.col

  (* Text or transcript cue payload column witness (`"text"`). *)
  val colText : string RelCol.col

  (* ---- Document & CoNLL-U Bidirectional Bridges ---- *)

  (* `tokensToRel doc` converts tokens of `doc` into a columnar `Rel.t`.

     Emits columns `sent_id`, `token_id`, `form`, `lemma`, `upos`, `xpos`,
     `feats`, `head`, `deprel`, `start_byte`, `end_byte`, and `space_after`.

     Example: `Rel.nrows (NlpRel.tokensToRel (NlpDoc.empty "hi")) = 0` *)
  val tokensToRel : NlpDoc.t -> Rel.t

  (* `relToDoc rel` reconstructs an `NlpDoc.t` from a token relation containing `form`.

     Optional `sent_id`, `token_id`, `lemma`, `upos`, `xpos`, `feats`, `head`,
     `deprel`, `start_byte`, `end_byte`, and `space_after` columns are preserved
     when present.

     Raises: `NlpError.Error` with `Format` on missing `form`, type mismatches,
     null required cells, or invalid byte spans.

     Example: `Vector.length (NlpDoc.tokens (NlpRel.relToDoc (NlpRel.tokensToRel (NlpDoc.empty "hi")))) = 0` *)
  val relToDoc : Rel.t -> NlpDoc.t

  (* `conlluToRel sents` converts CoNLL-U v2 sentences `sents` into a columnar `Rel.t`.

     Emits `sent_id`, `sent_key`, `text`, `token_id`, `conllu_id`, `form`, `lemma`,
     `upos`, `xpos`, `feats`, `head`, `deprel`, `deps`, and `misc`.

     Example: `Rel.nrows (NlpRel.conlluToRel (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n")) = 1` *)
  val conlluToRel : NlpCorpus.conllu_sentence list -> Rel.t

  (* `relToConllu rel` reconstructs CoNLL-U v2 sentences from a relation containing `form`.

     Raises: `NlpError.Error` with `Format` on missing `form`, invalid
     `conllu_id` or `head` values, type mismatches, or null required cells.

     Example: `List.length (NlpRel.relToConllu (NlpRel.conlluToRel (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n"))) = 1` *)
  val relToConllu : Rel.t -> NlpCorpus.conllu_sentence list

  (* ---- Linguistic Annotation, Statistics & Diagnostics Bridges ---- *)

  (* `entitiesToRel doc` converts named entities of `doc` into a columnar `Rel.t`.

     Emits `sent_id`, `label`, `text`, `start_byte`, `end_byte`, `start_token`,
     `end_token`, and `score`.

     Example: `Rel.nrows (NlpRel.entitiesToRel (NlpDoc.empty "hello")) = 0` *)
  val entitiesToRel : NlpDoc.t -> Rel.t

  (* `tfidfToRel (model, mat)` converts non-zero entries of sparse TF-IDF matrix `mat` to a `Rel.t`.

     Emits `doc_id`, `term`, `count` (document frequency), and `tfidf` weights.

     Raises: `NlpError.Error` with `Format` if `mat` column count mismatches
     `model`'s vocabulary size.

     Example: `let val (m, x) = NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions [["a", "b"], ["a"]] in Rel.nrows (NlpRel.tfidfToRel (m, x)) = 3 end` *)
  val tfidfToRel : NlpStats.tfidf_model * NlpStats.csr_matrix -> Rel.t

  (* `ngramsToRel n tokens` counts contiguous `n`-grams in `tokens` into a `(ngram, count)` `Rel.t`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `Rel.nrows (NlpRel.ngramsToRel 2 ["a", "b", "c"]) = 2` *)
  val ngramsToRel : int -> string list -> Rel.t

  (* `langDetectToRel preds` converts language-detection predictions `preds` into a `Rel.t`.

     Emits `lang`, `iso639_3`, `script`, `score`, and `valid`.

     Example: `Rel.nrows (NlpRel.langDetectToRel (LangDetect.detectTopK LangDetect.defaultDetector 2 "Hello world from Rune.")) >= 1` *)
  val langDetectToRel : LangDetect.prediction list -> Rel.t

  (* `hunspellToRel dict {maxSuggestions} words` evaluates `words` against `dict` into a `Rel.t`.

     Emits `form`, `valid`, `lemma`, and `suggestions`.

     Raises: `NlpError.Error` with `Format` if `maxSuggestions < 0`.

     Example: `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SET UTF-8\n", dic = "1\nhello\n"} in Rel.nrows (NlpRel.hunspellToRel d {maxSuggestions = 3} ["hello", "helo"]) = 2 end` *)
  val hunspellToRel : Hunspell.dict -> {maxSuggestions : int} -> string list -> Rel.t

  (* ---- Speech Transcript Bidirectional Bridges ---- *)

  (* `transcriptToRel tr` converts segments of speech transcript `tr` into a `Rel.t`.

     Emits `segment_id`, `start_sec`, `end_sec`, `speaker`, `text`, `score`, and `lang`.

     Example: `Rel.nrows (NlpRel.transcriptToRel SpeechTranscript.empty) = 0` *)
  val transcriptToRel : SpeechTranscript.t -> Rel.t

  (* `relToTranscript rel` reconstructs a `SpeechTranscript.t` from a relation with `start_sec`, `end_sec`, and `text`.

     Optional `segment_id`, `speaker`, `score`, and `lang` columns are preserved
     when present.

     Raises: `NlpError.Error` with `Format` on missing columns, invalid
     timestamps or confidences, type mismatches, or null required cells.

     Example: `List.length (SpeechTranscript.segments (NlpRel.relToTranscript (NlpRel.transcriptToRel SpeechTranscript.empty))) = 0` *)
  val relToTranscript : Rel.t -> SpeechTranscript.t
end
