(* Grapheme-to-phoneme conversion (CMUdict + NRL/Elovitz English LTS rules)
   and spoken-form text normalization.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_PHONEME`, `SPEECH_SSML`, `SPEECH_TTS` *)
signature SPEECH_G2P =
sig
  (* Pronunciation dictionary mapping words to canonical phoneme sequences. *)
  type lexicon

  (* Empty pronunciation lexicon. *)
  val emptyLexicon : lexicon

  (* `defaultLexicon ()` returns the built-in English irregular/common pronunciation lexicon.

     Example: `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.defaultLexicon ()) "knight")` *)
  val defaultLexicon : unit -> lexicon

  (* `loadCmudictString text` parses a CMU Pronouncing Dictionary string into a `lexicon`.

     Supports `;;;` comments, stress digits (`0`/`1`/`2`), and `(N)` variant tags.

     Raises: `SpeechError.Error` with `Phoneme` on malformed phoneme entries.

     Example: `Option.map SpeechPhoneme.toArpaList (SpeechG2p.lookupLexicon (SpeechG2p.loadCmudictString "CAT  K AE1 T\n") "cat") = SOME ["K", "AE1", "T"]` *)
  val loadCmudictString : string -> lexicon

  (* `loadCmudict path` loads a CMU Pronouncing Dictionary file from `path`.

     Raises: `SpeechError.Error` on I/O, size limit, or phoneme parse errors. *)
  val loadCmudict : string -> lexicon

  (* `mergeLexicons (base, extra)` merges `extra` into `base`, with `extra` entries overriding.

     Example: `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.mergeLexicons (SpeechG2p.emptyLexicon, SpeechG2p.defaultLexicon ())) "the")` *)
  val mergeLexicons : lexicon * lexicon -> lexicon

  (* `lookupLexicon lex word` looks up `word` case-insensitively in `lex`.

     Example: `Option.isSome (SpeechG2p.lookupLexicon (SpeechG2p.defaultLexicon ()) "Through")` *)
  val lookupLexicon : lexicon -> string -> SpeechPhoneme.phoneme list option

  (* `wordToPhonemes lex word` converts a single English word to phonemes via `lex` or NRL LTS rules.

     Example: `SpeechPhoneme.toArpaList (SpeechG2p.wordToPhonemes (SpeechG2p.defaultLexicon ()) "knight") = ["N", "AY1", "T"]` *)
  val wordToPhonemes : lexicon -> string -> SpeechPhoneme.phoneme list

  (* `textToPhonemes lex text` normalizes spoken forms and converts `text` into phonemes with pauses.

     Example: `not (List.null (SpeechG2p.textToPhonemes (SpeechG2p.defaultLexicon ()) "Hello world!"))` *)
  val textToPhonemes : lexicon -> string -> SpeechPhoneme.phoneme list

  (* `wordToIpa lex word` converts a single word directly into an IPA string.

     Example: `SpeechG2p.wordToIpa (SpeechG2p.defaultLexicon ()) "cat" = "k\203\136\195\166t"` *)
  val wordToIpa : lexicon -> string -> string

  (* `textToIpa lex text` converts `text` into a space-separated IPA transcription.

     Example: `String.isSubstring "k\203\136\195\166t" (SpeechG2p.textToIpa (SpeechG2p.defaultLexicon ()) "cat")` *)
  val textToIpa : lexicon -> string -> string

  (* `numberToWords n` converts an integer `n` into spoken English cardinal words.

     Example: `SpeechG2p.numberToWords 42 = "forty two"` *)
  val numberToWords : IntInf.int -> string

  (* `ordinalToWords n` converts an integer `n` into spoken English ordinal words.

     Example: `SpeechG2p.ordinalToWords 21 = "twenty first"` *)
  val ordinalToWords : IntInf.int -> string

  (* `normalizeSpoken text` expands numbers, ordinals, years, times, currency, decimals, and abbreviations.

     Example: `SpeechG2p.normalizeSpoken "Dr. Lee paid $12.50 at 9:05." = "doctor Lee paid twelve dollars and fifty cents at nine oh five."` *)
  val normalizeSpoken : string -> string
end
