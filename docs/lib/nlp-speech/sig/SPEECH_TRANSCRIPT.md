# signature SPEECH_TRANSCRIPT

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_TRANSCRIPT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_transcript\_sig.sml](../../../../lib/nlp/speech/speech_transcript_sig.sml) |

## Synopsis

```sml
signature SPEECH_TRANSCRIPT
structure SpeechTranscript :> SPEECH_TRANSCRIPT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechTranscript`](../str/SpeechTranscript.md) | Timed speech transcripts, SubRip (.srt) and WebVTT (.vtt) subtitle codecs, JSON serialization, forced word-timing alignment, and WER/CER evaluation. | [lib/nlp/speech/speech\_transcript.sml](../../../../lib/nlp/speech/speech_transcript.sml) |

Timed speech transcripts, SubRip (.srt) and WebVTT (.vtt) subtitle codecs,
JSON serialization, forced word-timing alignment, and WER/CER evaluation.

**Equivalents** OpenAI `whisper` segments/JSON; `pysrt`; `webvtt-py`;
`jiwer` WER/CER.

## Interface

<pre>
signature SPEECH_TRANSCRIPT =
sig
  type <a href="#type-word_timing">word_timing</a> = {
    <a href="#fld-word_timing.word">word</a> : string,
    <a href="#fld-word_timing.startsec">startSec</a> : real,
    <a href="#fld-word_timing.endsec">endSec</a> : real,
    <a href="#fld-word_timing.confidence">confidence</a> : real option
  }
  type <a href="#type-segment">segment</a> = {
    <a href="#fld-segment.id">id</a> : int,
    <a href="#fld-segment.startsec">startSec</a> : real,
    <a href="#fld-segment.endsec">endSec</a> : real,
    <a href="#fld-segment.text">text</a> : string,
    <a href="#fld-segment.speaker">speaker</a> : string option,
    <a href="#fld-segment.confidence">confidence</a> : real option,
    <a href="#fld-segment.words">words</a> : word_timing list
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromsegments">fromSegments</a> : {<a href="#fld-fromsegments.language">language</a> : string option, <a href="#fld-fromsegments.segments">segments</a> : segment list} -&gt; t
  val <a href="#val-fromsegmentswithduration">fromSegmentsWithDuration</a> : {<a href="#fld-fromsegmentswithduration.language">language</a> : string option, <a href="#fld-fromsegmentswithduration.durationsec">durationSec</a> : real, <a href="#fld-fromsegmentswithduration.segments">segments</a> : segment list} -&gt; t
  val <a href="#val-segments">segments</a> : t -&gt; segment list
  val <a href="#val-language">language</a> : t -&gt; string option
  val <a href="#val-withlanguage">withLanguage</a> : string option -&gt; t -&gt; t
  val <a href="#val-durationsec">durationSec</a> : t -&gt; real
  val <a href="#val-fulltext">fullText</a> : t -&gt; string
  val <a href="#val-wordtimings">wordTimings</a> : t -&gt; word_timing list
  val <a href="#val-fromsrtstring">fromSrtString</a> : string -&gt; t
  val <a href="#val-fromsrtstringwithlimits">fromSrtStringWithLimits</a> : SpeechLimits.t -&gt; string -&gt; t
  val <a href="#val-fromsrtfile">fromSrtFile</a> : string -&gt; t
  val <a href="#val-tosrtstring">toSrtString</a> : t -&gt; string
  val <a href="#val-fromvttstring">fromVttString</a> : string -&gt; t
  val <a href="#val-fromvttstringwithlimits">fromVttStringWithLimits</a> : SpeechLimits.t -&gt; string -&gt; t
  val <a href="#val-fromvttfile">fromVttFile</a> : string -&gt; t
  val <a href="#val-tovttstring">toVttString</a> : t -&gt; string
  val <a href="#val-fromjsonstring">fromJsonString</a> : string -&gt; t
  val <a href="#val-fromjsonstringwithlimits">fromJsonStringWithLimits</a> : SpeechLimits.t -&gt; string -&gt; t
  val <a href="#val-tojsonstring">toJsonString</a> : t -&gt; string
  val <a href="#val-alignsegmentwords">alignSegmentWords</a> : segment -&gt; word_timing list
  val <a href="#val-alignwords">alignWords</a> : t -&gt; t
  val <a href="#val-slicetime">sliceTime</a> : {<a href="#fld-slicetime.startsec">startSec</a> : real, <a href="#fld-slicetime.endsec">endSec</a> : real} -&gt; t -&gt; t
  val <a href="#val-shifttime">shiftTime</a> : real -&gt; t -&gt; t
  val <a href="#val-mergeadjacent">mergeAdjacent</a> : {<a href="#fld-mergeadjacent.maxgapsec">maxGapSec</a> : real, <a href="#fld-mergeadjacent.samespeakeronly">sameSpeakerOnly</a> : bool} -&gt; t -&gt; t
  val <a href="#val-evaluatewer">evaluateWer</a> : {<a href="#fld-evaluatewer.reference">reference</a> : t, <a href="#fld-evaluatewer.hypothesis">hypothesis</a> : t} -&gt; NlpEval.error_rate_result
  val <a href="#val-evaluatecer">evaluateCer</a> : {<a href="#fld-evaluatecer.reference">reference</a> : t, <a href="#fld-evaluatecer.hypothesis">hypothesis</a> : t} -&gt; NlpEval.error_rate_result
  val <a href="#val-evaluatewertext">evaluateWerText</a> : {<a href="#fld-evaluatewertext.reference">reference</a> : string, <a href="#fld-evaluatewertext.hypothesis">hypothesis</a> : t} -&gt; NlpEval.error_rate_result
  val <a href="#val-evaluatecertext">evaluateCerText</a> : {<a href="#fld-evaluatecertext.reference">reference</a> : string, <a href="#fld-evaluatecertext.hypothesis">hypothesis</a> : t} -&gt; NlpEval.error_rate_result
end
</pre>

### <a name="type-word_timing"></a>`word_timing`

```sml
type word_timing = {
  word : string,
  startSec : real,
  endSec : real,
  confidence : real option
}
```

Word-level timestamped recognition token within a transcript segment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-word_timing.word"></a>`word` | `string` | Surface word text. |
| <a name="fld-word_timing.startsec"></a>`startSec` | `real` | Word start time in seconds (`>= 0.0`). |
| <a name="fld-word_timing.endsec"></a>`endSec` | `real` | Word end time in seconds (`>= startSec`). |
| <a name="fld-word_timing.confidence"></a>`confidence` | `real option` | Optional recognition confidence in `[0.0, 1.0]`. |

### <a name="type-segment"></a>`segment`

```sml
type segment = {
  id : int,
  startSec : real,
  endSec : real,
  text : string,
  speaker : string option,
  confidence : real option,
  words : word_timing list
}
```

Timestamped utterance or subtitle cue segment with optional speaker and words.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment.id"></a>`id` | `int` | Segment index (`>= 0`). |
| <a name="fld-segment.startsec"></a>`startSec` | `real` | Segment start time in seconds (`>= 0.0`). |
| <a name="fld-segment.endsec"></a>`endSec` | `real` | Segment end time in seconds (`>= startSec`). |
| <a name="fld-segment.text"></a>`text` | `string` | Transcript or cue text (may be multi-line). |
| <a name="fld-segment.speaker"></a>`speaker` | `string option` | Optional speaker or WebVTT voice label. |
| <a name="fld-segment.confidence"></a>`confidence` | `real option` | Optional segment confidence in `[0.0, 1.0]`. |
| <a name="fld-segment.words"></a>`words` | `word_timing list` | Optional word-level timestamps within the segment. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable timed transcript containing ordered segments and metadata.

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty transcript with zero duration and no language tag.

**Example** `null (SpeechTranscript.segments SpeechTranscript.empty)`

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : {language : string option, segments : segment list} -> t
```

`fromSegments {language, segments}` constructs a transcript, inferring duration from segment ends.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if any timestamp is negative, non-finite, or inverted.

**Example** `SpeechTranscript.fullText (SpeechTranscript.fromSegments {language = SOME "en", segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hello", speaker = NONE, confidence = NONE, words = []}]}) = "hello"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsegments.language"></a>`language` | `string option` |  |
| <a name="fld-fromsegments.segments"></a>`segments` | `segment list` |  |

### <a name="val-fromsegmentswithduration"></a>`fromSegmentsWithDuration`

```sml
val fromSegmentsWithDuration : {language : string option, durationSec : real, segments : segment list} -> t
```

`fromSegmentsWithDuration {language, durationSec, segments}` constructs a transcript with explicit duration.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `durationSec` or any segment timestamp is invalid.

**Example** `Real.abs (SpeechTranscript.durationSec (SpeechTranscript.fromSegmentsWithDuration {language = NONE, durationSec = 2.5, segments = []}) - 2.5) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsegmentswithduration.language"></a>`language` | `string option` |  |
| <a name="fld-fromsegmentswithduration.durationsec"></a>`durationSec` | `real` |  |
| <a name="fld-fromsegmentswithduration.segments"></a>`segments` | `segment list` |  |

### <a name="val-segments"></a>`segments`

```sml
val segments : t -> segment list
```

`segments tr` returns the ordered list of transcript segments in `tr`.

**Example** `List.length (SpeechTranscript.segments (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hi", speaker = NONE, confidence = NONE, words = []}]})) = 1`

### <a name="val-language"></a>`language`

```sml
val language : t -> string option
```

`language tr` returns the optional BCP-47/ISO language tag of `tr`.

**Example** `SpeechTranscript.language (SpeechTranscript.withLanguage (SOME "en") SpeechTranscript.empty) = SOME "en"`

### <a name="val-withlanguage"></a>`withLanguage`

```sml
val withLanguage : string option -> t -> t
```

`withLanguage lang tr` returns `tr` with its language tag updated to `lang`.

**Example** `SpeechTranscript.language (SpeechTranscript.withLanguage (SOME "nl") SpeechTranscript.empty) = SOME "nl"`

### <a name="val-durationsec"></a>`durationSec`

```sml
val durationSec : t -> real
```

`durationSec tr` returns the total transcript duration in seconds.

**Example** `SpeechTranscript.durationSec SpeechTranscript.empty < 1e~9`

### <a name="val-fulltext"></a>`fullText`

```sml
val fullText : t -> string
```

`fullText tr` concatenates non-empty segment texts separated by single spaces.

**Example** `SpeechTranscript.fullText (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 0.5, text = "hi", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 0.5, endSec = 1.0, text = "there", speaker = NONE, confidence = NONE, words = []}]}) = "hi there"`

### <a name="val-wordtimings"></a>`wordTimings`

```sml
val wordTimings : t -> word_timing list
```

`wordTimings tr` returns the flattened list of word timings across all segments of `tr`.

**Example** `null (SpeechTranscript.wordTimings SpeechTranscript.empty)`

### <a name="val-fromsrtstring"></a>`fromSrtString`

```sml
val fromSrtString : string -> t
```

`fromSrtString s` parses a SubRip (`.srt`) subtitle string under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on malformed or oversized input.

**Example** `SpeechTranscript.fullText (SpeechTranscript.fromSrtString "1\n00:00:00,000 --> 00:00:01,500\nHello world\n") = "Hello world"`

### <a name="val-fromsrtstringwithlimits"></a>`fromSrtStringWithLimits`

```sml
val fromSrtStringWithLimits : SpeechLimits.t -> string -> t
```

`fromSrtStringWithLimits lim s` parses a SubRip (`.srt`) string enforcing resource bounds `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on invalid cues or exceeded bounds.

**Example** `List.length (SpeechTranscript.segments (SpeechTranscript.fromSrtStringWithLimits SpeechLimits.strict "1\n00:00:01,000 --> 00:00:02,000\nHi\n")) = 1`

### <a name="val-fromsrtfile"></a>`fromSrtFile`

```sml
val fromSrtFile : string -> t
```

`fromSrtFile path` reads and parses a SubRip (`.srt`) file from `path`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on I/O, limit, or syntax failure.

### <a name="val-tosrtstring"></a>`toSrtString`

```sml
val toSrtString : t -> string
```

`toSrtString tr` formats `tr` as a SubRip (`.srt`) string with `HH:MM:SS,mmm` timestamps.

**Example** `String.isSubstring "00:00:00,000 --> 00:00:01,000" (SpeechTranscript.toSrtString (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "Hi", speaker = NONE, confidence = NONE, words = []}]}))`

### <a name="val-fromvttstring"></a>`fromVttString`

```sml
val fromVttString : string -> t
```

`fromVttString s` parses a WebVTT (`.vtt`) subtitle string under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

Supports `MM:SS.mmm` and `HH:MM:SS.mmm` timestamps, `NOTE` blocks, and `<v Speaker>` voice tags.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on invalid WebVTT or exceeded bounds.

**Example** `SpeechTranscript.fullText (SpeechTranscript.fromVttString "WEBVTT\n\n00:00.000 --> 00:01.200\nHello\n") = "Hello"`

### <a name="val-fromvttstringwithlimits"></a>`fromVttStringWithLimits`

```sml
val fromVttStringWithLimits : SpeechLimits.t -> string -> t
```

`fromVttStringWithLimits lim s` parses a WebVTT (`.vtt`) string enforcing resource bounds `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on invalid WebVTT or exceeded bounds.

**Example** `SpeechTranscript.language (SpeechTranscript.fromVttStringWithLimits SpeechLimits.strict "WEBVTT\nLanguage: en\n\n00:00.000 --> 00:01.000\nHi\n") = SOME "en"`

### <a name="val-fromvttfile"></a>`fromVttFile`

```sml
val fromVttFile : string -> t
```

`fromVttFile path` reads and parses a WebVTT (`.vtt`) file from `path`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on I/O, limit, or syntax failure.

### <a name="val-tovttstring"></a>`toVttString`

```sml
val toVttString : t -> string
```

`toVttString tr` formats `tr` as a WebVTT (`.vtt`) string with `<v Speaker>` voice tags.

**Example** `String.isPrefix "WEBVTT" (SpeechTranscript.toVttString SpeechTranscript.empty)`

### <a name="val-fromjsonstring"></a>`fromJsonString`

```sml
val fromJsonString : string -> t
```

`fromJsonString s` parses a transcript from Whisper-compatible JSON under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on malformed or oversized JSON.

**Example** `SpeechTranscript.fullText (SpeechTranscript.fromJsonString "{\"segments\":[{\"id\":0,\"start\":0.0,\"end\":1.0,\"text\":\"ok\"}]}") = "ok"`

### <a name="val-fromjsonstringwithlimits"></a>`fromJsonStringWithLimits`

```sml
val fromJsonStringWithLimits : SpeechLimits.t -> string -> t
```

`fromJsonStringWithLimits lim s` parses a JSON transcript enforcing resource bounds `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` or `LimitExceeded` on malformed JSON or exceeded limits.

**Example** `SpeechTranscript.language (SpeechTranscript.fromJsonStringWithLimits SpeechLimits.strict "{\"language\":\"en\",\"segments\":[]}") = SOME "en"`

### <a name="val-tojsonstring"></a>`toJsonString`

```sml
val toJsonString : t -> string
```

`toJsonString tr` serializes `tr` to a Whisper-compatible JSON object string.

**Example** `String.isSubstring "\"segments\"" (SpeechTranscript.toJsonString SpeechTranscript.empty)`

### <a name="val-alignsegmentwords"></a>`alignSegmentWords`

```sml
val alignSegmentWords : segment -> word_timing list
```

`alignSegmentWords seg` computes character-proportional word timestamps across `seg` when `words` is empty.

**Example** `List.length (SpeechTranscript.alignSegmentWords {id = 0, startSec = 0.0, endSec = 2.0, text = "hi there", speaker = NONE, confidence = NONE, words = []}) = 2`

### <a name="val-alignwords"></a>`alignWords`

```sml
val alignWords : t -> t
```

`alignWords tr` populates missing `#words` lists on every segment of `tr` via [`alignSegmentWords`](#val-alignsegmentwords).

**Example** `List.length (SpeechTranscript.wordTimings (SpeechTranscript.alignWords (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "one two", speaker = NONE, confidence = NONE, words = []}]}))) = 2`

### <a name="val-slicetime"></a>`sliceTime`

```sml
val sliceTime : {startSec : real, endSec : real} -> t -> t
```

`sliceTime {startSec, endSec} tr` extracts and clips segments and word timings within `[startSec, endSec]`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `startSec < 0.0` or `endSec < startSec`.

**Example** `List.length (SpeechTranscript.segments (SpeechTranscript.sliceTime {startSec = 1.0, endSec = 2.0} (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 0.5, text = "a", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 1.2, endSec = 1.8, text = "b", speaker = NONE, confidence = NONE, words = []}]}))) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slicetime.startsec"></a>`startSec` | `real` |  |
| <a name="fld-slicetime.endsec"></a>`endSec` | `real` |  |

### <a name="val-shifttime"></a>`shiftTime`

```sml
val shiftTime : real -> t -> t
```

`shiftTime deltaSec tr` shifts all segment and word timestamps by `deltaSec`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `deltaSec` is non-finite or shifts any time below `0.0`.

**Example** `Real.abs (#startSec (hd (SpeechTranscript.segments (SpeechTranscript.shiftTime 1.5 (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.5, endSec = 1.0, text = "a", speaker = NONE, confidence = NONE, words = []}]})))) - 2.0) < 1e~9`

### <a name="val-mergeadjacent"></a>`mergeAdjacent`

```sml
val mergeAdjacent : {maxGapSec : real, sameSpeakerOnly : bool} -> t -> t
```

`mergeAdjacent {maxGapSec, sameSpeakerOnly} tr` merges consecutive segments separated by at most `maxGapSec`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `maxGapSec < 0.0` or is non-finite.

**Example** `List.length (SpeechTranscript.segments (SpeechTranscript.mergeAdjacent {maxGapSec = 0.5, sameSpeakerOnly = true} (SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "a", speaker = NONE, confidence = NONE, words = []}, {id = 1, startSec = 1.2, endSec = 2.0, text = "b", speaker = NONE, confidence = NONE, words = []}]}))) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mergeadjacent.maxgapsec"></a>`maxGapSec` | `real` |  |
| <a name="fld-mergeadjacent.samespeakeronly"></a>`sameSpeakerOnly` | `bool` |  |

### <a name="val-evaluatewer"></a>`evaluateWer`

```sml
val evaluateWer : {reference : t, hypothesis : t} -> NlpEval.error_rate_result
```

`evaluateWer {reference, hypothesis}` computes Word Error Rate over UAX \#29 words of `reference` and `hypothesis`.

**Example** `Real.abs (#rate (SpeechTranscript.evaluateWer {reference = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the cat", speaker = NONE, confidence = NONE, words = []}]}, hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the dog", speaker = NONE, confidence = NONE, words = []}]}}) - 0.5) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatewer.reference"></a>`reference` | `t` |  |
| <a name="fld-evaluatewer.hypothesis"></a>`hypothesis` | `t` |  |

### <a name="val-evaluatecer"></a>`evaluateCer`

```sml
val evaluateCer : {reference : t, hypothesis : t} -> NlpEval.error_rate_result
```

`evaluateCer {reference, hypothesis}` computes Character Error Rate over full text of `reference` and `hypothesis`.

**Example** `Real.abs (#rate (SpeechTranscript.evaluateCer {reference = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "cat", speaker = NONE, confidence = NONE, words = []}]}, hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "car", speaker = NONE, confidence = NONE, words = []}]}}) - (1.0 / 3.0)) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatecer.reference"></a>`reference` | `t` |  |
| <a name="fld-evaluatecer.hypothesis"></a>`hypothesis` | `t` |  |

### <a name="val-evaluatewertext"></a>`evaluateWerText`

```sml
val evaluateWerText : {reference : string, hypothesis : t} -> NlpEval.error_rate_result
```

`evaluateWerText {reference, hypothesis}` computes Word Error Rate comparing reference string `reference` to `hypothesis`.

**Example** `Real.abs (#rate (SpeechTranscript.evaluateWerText {reference = "one two", hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "one two", speaker = NONE, confidence = NONE, words = []}]}})) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatewertext.reference"></a>`reference` | `string` |  |
| <a name="fld-evaluatewertext.hypothesis"></a>`hypothesis` | `t` |  |

### <a name="val-evaluatecertext"></a>`evaluateCerText`

```sml
val evaluateCerText : {reference : string, hypothesis : t} -> NlpEval.error_rate_result
```

`evaluateCerText {reference, hypothesis}` computes Character Error Rate comparing reference string `reference` to `hypothesis`.

**Example** `Real.abs (#rate (SpeechTranscript.evaluateCerText {reference = "hi", hypothesis = SpeechTranscript.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hi", speaker = NONE, confidence = NONE, words = []}]}})) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatecertext.reference"></a>`reference` | `string` |  |
| <a name="fld-evaluatecertext.hypothesis"></a>`hypothesis` | `t` |  |

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_LIMITS`](../sig/SPEECH_LIMITS.md), [`SPEECH_ASR`](../sig/SPEECH_ASR.md), `NLP_EVAL`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_transcript\_sig.sml; do not edit.</sub>
