(* Timed speech transcripts, SubRip (.srt) and WebVTT (.vtt) subtitle codecs,
   JSON serialization, forced word-timing alignment, and WER/CER evaluation.

   Area: Machine learning, NLP, and vision

   Equivalents: OpenAI `whisper` segments/JSON; `pysrt`; `webvtt-py`;
   `jiwer` WER/CER.

   See also: `SPEECH_ERROR`, `SPEECH_LIMITS`, `SPEECH_ASR`, `NLP_EVAL` *)
signature SPEECH_TRANSCRIPT =
sig
  (* Word-level timestamped recognition token within a transcript segment. *)
  type word_timing = {
    word : string,           (* Surface word text. *)
    startSec : real,         (* Word start time in seconds (`>= 0.0`). *)
    endSec : real,           (* Word end time in seconds (`>= startSec`). *)
    confidence : real option (* Optional recognition confidence in `[0.0, 1.0]`. *)
  }

  (* Timestamped utterance or subtitle cue segment with optional speaker and words. *)
  type segment = {
    id : int,                (* Segment index (`>= 0`). *)
    startSec : real,         (* Segment start time in seconds (`>= 0.0`). *)
    endSec : real,           (* Segment end time in seconds (`>= startSec`). *)
    text : string,           (* Transcript or cue text (may be multi-line). *)
    speaker : string option, (* Optional speaker or WebVTT voice label. *)
    confidence : real option, (* Optional segment confidence in `[0.0, 1.0]`. *)
    words : word_timing list (* Optional word-level timestamps within the segment. *)
  }

  (* Immutable timed transcript containing ordered segments and metadata. *)
  type t

  (* Empty transcript with zero duration and no language tag.

     Example: `null (SpeechTranscript.segments SpeechTranscript.empty)` *)
  val empty : t

  (* `fromSegments {language, segments}` constructs a transcript, inferring duration from segment ends.

     Raises: `SpeechError.Error` with `Decode` if any timestamp is negative, non-finite, or inverted.

     Example: `SpeechTranscript.fullText (SpeechTranscript.fromSegments {language = SOME "en", segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hello", speaker = NONE, confidence = NONE, words = []}]}) = "hello"` *)
  val fromSegments : {language : string option, segments : segment list} -> t

  (* `fromSegmentsWithDuration {language, durationSec, segments}` constructs a transcript with explicit duration.

     Raises: `SpeechError.Error` with `Decode` if `durationSec` or any segment timestamp is invalid.

     Example: `Real.abs (SpeechTranscript.durationSec (SpeechTranscript.fromSegmentsWithDuration {language = NONE, durationSec = 2.5, segments = []}) - 2.5) < 1e~9` *)
  val fromSegmentsWithDuration : {language : string option, durationSec : real, segments : segment list} -> t

  (* `segments tr` returns the ordered list of transcript segments in `tr`.

     Example: `List.length (SpeechTranscript.segments (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hi", speaker = NONE, confidence = NONE, words = []}]})) = 1` *)
  val segments : t -> segment list

  (* `language tr` returns the optional BCP-47/ISO language tag of `tr`.

     Example: `SpeechTranscript.language (SpeechTranscript.withLanguage (SOME "en") SpeechTranscript.empty) = SOME "en"` *)
  val language : t -> string option

  (* `withLanguage lang tr` returns `tr` with its language tag updated to `lang`.

     Example: `SpeechTranscript.language (SpeechTranscript.withLanguage (SOME "nl") SpeechTranscript.empty) = SOME "nl"` *)
  val withLanguage : string option -> t -> t

  (* `durationSec tr` returns the total transcript duration in seconds.

     Example: `SpeechTranscript.durationSec SpeechTranscript.empty < 1e~9` *)
  val durationSec : t -> real

  (* `fullText tr` concatenates non-empty segment texts separated by single spaces.

     Example: `SpeechTranscript.fullText (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 0.5, text = "hi", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 0.5, endSec = 1.0, text = "there", speaker = NONE, confidence = NONE, words = []}]}) = "hi there"` *)
  val fullText : t -> string

  (* `wordTimings tr` returns the flattened list of word timings across all segments of `tr`.

     Example: `null (SpeechTranscript.wordTimings SpeechTranscript.empty)` *)
  val wordTimings : t -> word_timing list

  (* `fromSrtString s` parses a SubRip (`.srt`) subtitle string under `SpeechLimits.default`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on malformed or oversized input.

     Example: `SpeechTranscript.fullText (SpeechTranscript.fromSrtString "1\n00:00:00,000 --> 00:00:01,500\nHello world\n") = "Hello world"` *)
  val fromSrtString : string -> t

  (* `fromSrtStringWithLimits lim s` parses a SubRip (`.srt`) string enforcing resource bounds `lim`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on invalid cues or exceeded bounds.

     Example: `List.length (SpeechTranscript.segments (SpeechTranscript.fromSrtStringWithLimits SpeechLimits.strict "1\n00:00:01,000 --> 00:00:02,000\nHi\n")) = 1` *)
  val fromSrtStringWithLimits : SpeechLimits.t -> string -> t

  (* `fromSrtFile path` reads and parses a SubRip (`.srt`) file from `path`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on I/O, limit, or syntax failure. *)
  val fromSrtFile : string -> t

  (* `toSrtString tr` formats `tr` as a SubRip (`.srt`) string with `HH:MM:SS,mmm` timestamps.

     Example: `String.isSubstring "00:00:00,000 --> 00:00:01,000" (SpeechTranscript.toSrtString (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "Hi", speaker = NONE, confidence = NONE, words = []}]}))` *)
  val toSrtString : t -> string

  (* `fromVttString s` parses a WebVTT (`.vtt`) subtitle string under `SpeechLimits.default`.

     Supports `MM:SS.mmm` and `HH:MM:SS.mmm` timestamps, `NOTE` blocks, and `<v Speaker>` voice tags.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on invalid WebVTT or exceeded bounds.

     Example: `SpeechTranscript.fullText (SpeechTranscript.fromVttString "WEBVTT\n\n00:00.000 --> 00:01.200\nHello\n") = "Hello"` *)
  val fromVttString : string -> t

  (* `fromVttStringWithLimits lim s` parses a WebVTT (`.vtt`) string enforcing resource bounds `lim`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on invalid WebVTT or exceeded bounds.

     Example: `SpeechTranscript.language (SpeechTranscript.fromVttStringWithLimits SpeechLimits.strict "WEBVTT\nLanguage: en\n\n00:00.000 --> 00:01.000\nHi\n") = SOME "en"` *)
  val fromVttStringWithLimits : SpeechLimits.t -> string -> t

  (* `fromVttFile path` reads and parses a WebVTT (`.vtt`) file from `path`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on I/O, limit, or syntax failure. *)
  val fromVttFile : string -> t

  (* `toVttString tr` formats `tr` as a WebVTT (`.vtt`) string with `<v Speaker>` voice tags.

     Example: `String.isPrefix "WEBVTT" (SpeechTranscript.toVttString SpeechTranscript.empty)` *)
  val toVttString : t -> string

  (* `fromJsonString s` parses a transcript from Whisper-compatible JSON under `SpeechLimits.default`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on malformed or oversized JSON.

     Example: `SpeechTranscript.fullText (SpeechTranscript.fromJsonString "{\"segments\":[{\"id\":0,\"start\":0.0,\"end\":1.0,\"text\":\"ok\"}]}") = "ok"` *)
  val fromJsonString : string -> t

  (* `fromJsonStringWithLimits lim s` parses a JSON transcript enforcing resource bounds `lim`.

     Raises: `SpeechError.Error` with `Decode` or `LimitExceeded` on malformed JSON or exceeded limits.

     Example: `SpeechTranscript.language (SpeechTranscript.fromJsonStringWithLimits SpeechLimits.strict "{\"language\":\"en\",\"segments\":[]}") = SOME "en"` *)
  val fromJsonStringWithLimits : SpeechLimits.t -> string -> t

  (* `toJsonString tr` serializes `tr` to a Whisper-compatible JSON object string.

     Example: `String.isSubstring "\"segments\"" (SpeechTranscript.toJsonString SpeechTranscript.empty)` *)
  val toJsonString : t -> string

  (* `alignSegmentWords seg` computes character-proportional word timestamps across `seg` when `words` is empty.

     Example: `List.length (SpeechTranscript.alignSegmentWords {id = 0, startSec = 0.0, endSec = 2.0, text = "hi there", speaker = NONE, confidence = NONE, words = []}) = 2` *)
  val alignSegmentWords : segment -> word_timing list

  (* `alignWords tr` populates missing `#words` lists on every segment of `tr` via `alignSegmentWords`.

     Example: `List.length (SpeechTranscript.wordTimings (SpeechTranscript.alignWords (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "one two", speaker = NONE, confidence = NONE, words = []}]}))) = 2` *)
  val alignWords : t -> t

  (* `sliceTime {startSec, endSec} tr` extracts and clips segments and word timings within `[startSec, endSec]`.

     Raises: `SpeechError.Error` with `Decode` if `startSec < 0.0` or `endSec < startSec`.

     Example: `List.length (SpeechTranscript.segments (SpeechTranscript.sliceTime {startSec = 1.0, endSec = 2.0} (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 0.5, text = "a", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 1.2, endSec = 1.8, text = "b", speaker = NONE, confidence = NONE, words = []}]}))) = 1` *)
  val sliceTime : {startSec : real, endSec : real} -> t -> t

  (* `shiftTime deltaSec tr` shifts all segment and word timestamps by `deltaSec`.

     Raises: `SpeechError.Error` with `Decode` if `deltaSec` is non-finite or shifts any time below `0.0`.

     Example: `Real.abs (#startSec (hd (SpeechTranscript.segments (SpeechTranscript.shiftTime 1.5 (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.5, endSec = 1.0, text = "a", speaker = NONE, confidence = NONE, words = []}]})))) - 2.0) < 1e~9` *)
  val shiftTime : real -> t -> t

  (* `mergeAdjacent {maxGapSec, sameSpeakerOnly} tr` merges consecutive segments separated by at most `maxGapSec`.

     Raises: `SpeechError.Error` with `Decode` if `maxGapSec < 0.0` or is non-finite.

     Example: `List.length (SpeechTranscript.segments (SpeechTranscript.mergeAdjacent {maxGapSec = 0.5, sameSpeakerOnly = true} (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "a", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 1.2, endSec = 2.0, text = "b", speaker = NONE, confidence = NONE, words = []}]}))) = 1` *)
  val mergeAdjacent : {maxGapSec : real, sameSpeakerOnly : bool} -> t -> t

  (* `evaluateWer {reference, hypothesis}` computes Word Error Rate over UAX #29 words of `reference` and `hypothesis`.

     Example: `Real.abs (#rate (SpeechTranscript.evaluateWer {reference = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the cat", speaker = NONE, confidence = NONE, words = []}]}, hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the dog", speaker = NONE, confidence = NONE, words = []}]}}) - 0.5) < 1e~9` *)
  val evaluateWer : {reference : t, hypothesis : t} -> NlpEval.error_rate_result

  (* `evaluateCer {reference, hypothesis}` computes Character Error Rate over full text of `reference` and `hypothesis`.

     Example: `Real.abs (#rate (SpeechTranscript.evaluateCer {reference = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "cat", speaker = NONE, confidence = NONE, words = []}]}, hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "car", speaker = NONE, confidence = NONE, words = []}]}}) - (1.0 / 3.0)) < 1e~9` *)
  val evaluateCer : {reference : t, hypothesis : t} -> NlpEval.error_rate_result

  (* `evaluateWerText {reference, hypothesis}` computes Word Error Rate comparing reference string `reference` to `hypothesis`.

     Example: `Real.abs (#rate (SpeechTranscript.evaluateWerText {reference = "one two", hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "one two", speaker = NONE, confidence = NONE, words = []}]}})) < 1e~9` *)
  val evaluateWerText : {reference : string, hypothesis : t} -> NlpEval.error_rate_result

  (* `evaluateCerText {reference, hypothesis}` computes Character Error Rate comparing reference string `reference` to `hypothesis`.

     Example: `Real.abs (#rate (SpeechTranscript.evaluateCerText {reference = "hi", hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hi", speaker = NONE, confidence = NONE, words = []}]}})) < 1e~9` *)
  val evaluateCerText : {reference : string, hypothesis : t} -> NlpEval.error_rate_result
end
