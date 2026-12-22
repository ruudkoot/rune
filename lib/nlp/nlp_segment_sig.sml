(* Unicode word/sentence tokenization, unsupervised Punkt sentence boundary
   detection, and multi-language stopword lookup.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_SPAN`, `NLP_STATS` *)
signature NLP_SEGMENT =
sig
  (* Trained or prebuilt Punkt sentence boundary detector parameters. *)
  type punkt_model

  (* `wordBreakTokens s` tokenizes `s` using UAX #29 `WordBreak` segments,
     dropping pure-whitespace segments and preserving exact UTF-8 byte spans.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpSegment.wordBreakTokens "Hello, world!") = 4` *)
  val wordBreakTokens : string -> NlpDoc.token vector

  (* `wordBreakWords s` extracts word-content UAX #29 tokens from `s`, omitting
     whitespace and standalone punctuation.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpSegment.wordBreakWords "Hello, world!") = 2` *)
  val wordBreakWords : string -> NlpDoc.token vector

  (* `sentenceBreakSpans s` splits `s` into lossless byte spans using UAX #29
     `SentenceBreak` rules.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpSegment.sentenceBreakSpans "Hi! Bye.") = 2` *)
  val sentenceBreakSpans : string -> NlpSpan.byte_span vector

  (* `tokenizeWhitespace s` splits `s` on Unicode `White_Space` characters,
     returning tokens with exact UTF-8 byte spans.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpSegment.tokenizeWhitespace "  one   two\nthree ") = 3` *)
  val tokenizeWhitespace : string -> NlpDoc.token vector

  (* `tokenizeRegex pattern s` compiles `pattern` in `Regex.PcreLite` dialect
     and returns non-empty matches as tokens with exact UTF-8 byte spans.

     Raises: `NlpError.Error` with `Regex` if `pattern` is invalid or exceeds step limits,
     and `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpSegment.tokenizeRegex "\\w+" "a-b c") = 3` *)
  val tokenizeRegex : string -> string -> NlpDoc.token vector

  (* `tokenizeWithRegex re s` extracts non-empty matches of compiled regex `re`
     from `s` as tokens with exact UTF-8 byte spans.

     Raises: `NlpError.Error` with `Regex` on step-budget exhaustion, and
     `LimitExceeded` if `s` exceeds `NlpLimits.defaults`. *)
  val tokenizeWithRegex : Regex.regex -> string -> NlpDoc.token vector

  (* Prebuilt English Punkt model with common abbreviations, collocations, and
     sentence-starter parameters.

     Example: `Vector.length (NlpSegment.punktSentences NlpSegment.defaultPunktEnglish "Dr. Smith went to U.S.A. Yesterday.") = 2` *)
  val defaultPunktEnglish : punkt_model

  (* `trainPunkt docs` learns Punkt abbreviation, collocation, orthographic, and
     sentence-starter parameters unsupervised from raw corpus documents `docs`. *)
  val trainPunkt : string list -> punkt_model

  (* `punktSentences model s` detects sentence byte spans in `s` using `model`,
     trimming leading and trailing whitespace around each sentence.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `NlpSpan.slice ("Dr. Smith left. Next.", Vector.sub (NlpSegment.punktSentences NlpSegment.defaultPunktEnglish "Dr. Smith left. Next.", 0)) = "Dr. Smith left."` *)
  val punktSentences : punkt_model -> string -> NlpSpan.byte_span vector

  (* `punktAbbrevTypes model` returns the learned or configured lowercase
     abbreviation stems (without trailing periods) in ascending order. *)
  val punktAbbrevTypes : punkt_model -> string list

  (* `segmentDoc punktOpt s` builds an `NlpDoc.t` from `s` with UAX #29 tokens
     and sentences segmented by `punktOpt` (or UAX #29 `SentenceBreak` when `NONE`).

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Vector.length (NlpDoc.sentences (NlpSegment.segmentDoc (SOME NlpSegment.defaultPunktEnglish) "Mr. Lee left. Soon.")) = 2` *)
  val segmentDoc : punkt_model option -> string -> NlpDoc.t

  (* `stopwords lang` returns the curated stopword list for BCP-47/ISO 639-1
     language tag `lang`, or `[]` if `lang` is unsupported.

     Example: `not (List.null (NlpSegment.stopwords "en"))` *)
  val stopwords : string -> string list

  (* `isStopword lang word` checks case-insensitively whether `word` is a
     curated stopword for language `lang`.

     Example: `NlpSegment.isStopword "en" "The" andalso not (NlpSegment.isStopword "en" "algorithm")` *)
  val isStopword : string -> string -> bool

  (* Sorted list of ISO 639-1 language codes supported by `stopwords` and `isStopword`.

     Example: `List.length NlpSegment.supportedStopwordLanguages >= 30` *)
  val supportedStopwordLanguages : string list
end
