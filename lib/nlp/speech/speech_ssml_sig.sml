(* W3C SSML 1.1 parser, AST, and prosody-flattening engine over `lib/xml`.

   Area: Machine learning, NLP, and vision

   Equivalents: W3C SSML 1.1; `lib/xml` typed markup parsers.

   See also: `SPEECH_ERROR`, `SPEECH_LIMITS`, `SPEECH_PHONEME`, `SPEECH_G2P`, `SPEECH_TTS` *)
signature SPEECH_SSML =
sig
  (* Standardized SSML `<break>` strength levels. *)
  datatype break_strength =
      BreakNone | XWeak | Weak | Medium | Strong | XStrong

  (* Parsed `<break>` specification with optional explicit millisecond duration or strength. *)
  type break_spec = {
    timeMs : int option,
    strength : break_strength option
  }

  (* Standardized SSML `<emphasis>` levels. *)
  datatype emphasis_level =
      EmphStrong | EmphModerate | EmphNone | EmphReduced

  (* Relative or absolute prosodic overrides from `<prosody>`. *)
  type prosody_attrs = {
    rate : real option,
    pitchSemitones : real option,
    pitchHz : real option,
    volumeDb : real option
  }

  (* `<say-as>` `interpret-as` content categories. *)
  datatype say_as_kind =
      Characters | Digits | Cardinal | Ordinal | Date | Time | Telephone
    | SayAsOther of string

  (* Supported `<phoneme>` transcription alphabets. *)
  datatype phoneme_alphabet =
      IpaAlphabet
    | XSampaAlphabet

  (* Voice selection attributes carried by `<voice>`. *)
  type voice_attrs = {
    name : string option,
    gender : string option,
    language : string option,
    age : int option
  }

  (* AST node representing a W3C SSML 1.1 markup construct or text run. *)
  datatype node =
      TextNode of string
    | Paragraph of node list
    | Sentence of node list
    | Break of break_spec
    | Prosody of prosody_attrs * node list
    | Emphasis of emphasis_level * node list
    | SayAs of {interpretAs : say_as_kind, format : string option, text : string}
    | Phoneme of {alphabet : phoneme_alphabet, ph : string, text : string}
    | Sub of {alias : string, text : string}
    | Voice of voice_attrs * node list

  (* Parsed SSML 1.1 root `<speak>` document. *)
  type document = {
    version : string,
    lang : string option,
    nodes : node list
  }

  (* Effective accumulated prosody state attached to flattened synthesis segments. *)
  type prosody_state = {
    rate : real,
    pitchSemitones : real,
    pitchHz : real option,
    volumeDb : real,
    emphasis : emphasis_level,
    voice : voice_attrs option
  }

  (* Flattened synthesis item produced by `flatten`. *)
  datatype segment =
      TextSegment of {text : string, prosody : prosody_state}
    | PhonemeSegment of {phonemes : SpeechPhoneme.phoneme list, prosody : prosody_state}
    | PauseSegment of {durationMs : int}

  (* `parse xml` parses a W3C SSML 1.1 document string under `SpeechLimits.default`.

     Raises: `SpeechError.Error` with `SsmlSyntax` or `LimitExceeded`.

     Example: `#lang (SpeechSsml.parse "<speak xml:lang=\"en-US\">Hello</speak>") = SOME "en-US"` *)
  val parse : string -> document

  (* `parseWithLimits lim xml` parses an SSML 1.1 document enforcing `lim` bounds.

     Rejects entity-expansion bombs and element nesting exceeding `#maxSsmlDepth lim`.

     Raises: `SpeechError.Error` with `SsmlSyntax`, `Phoneme`, or `LimitExceeded`.

     Example: `List.length (#nodes (SpeechSsml.parseWithLimits SpeechLimits.strict "<speak><s>Hi</s></speak>")) = 1` *)
  val parseWithLimits : SpeechLimits.t -> string -> document

  (* `toPlainText doc` extracts spoken plain text (applying `<sub>` aliases and `<say-as>` expansions).

     Example: `SpeechSsml.toPlainText (SpeechSsml.parse "<speak><sub alias=\"World Wide Web\">WWW</sub></speak>") = "World Wide Web"` *)
  val toPlainText : document -> string

  (* `toXml doc` serializes `doc` back to canonical SSML 1.1 XML markup.

     Example: `String.isPrefix "<speak" (SpeechSsml.toXml (SpeechSsml.parse "<speak>hi</speak>"))` *)
  val toXml : document -> string

  (* `flatten doc` walks `doc` into an ordered list of prosody-annotated text, phoneme, and pause segments.

     Example: `List.length (SpeechSsml.flatten (SpeechSsml.parse "<speak>Hi<break time=\"200ms\"/>there</speak>")) = 3` *)
  val flatten : document -> segment list
end
