# structure SpeechTranscript

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **SpeechTranscript**

|  |  |
| --- | --- |
| Signature | [`SPEECH_TRANSCRIPT`](../sig/SPEECH_TRANSCRIPT.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_transcript.sml](../../../../lib/nlp/speech/speech_transcript.sml) |

## Synopsis

```sml
structure SpeechTranscript :> SPEECH_TRANSCRIPT
```

Timed speech transcripts, SubRip (.srt) and WebVTT (.vtt) subtitle codecs,
JSON serialization, forced word-timing alignment, and WER/CER evaluation.

## Members

What each means is on [`SPEECH_TRANSCRIPT`](../sig/SPEECH_TRANSCRIPT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`segment`](../sig/SPEECH_TRANSCRIPT.md#type-segment) | `{confidence : real option, endSec : real, id : int, speaker : string option, startSec : real, text : string, words : word_timing list}` |
| type | [`t`](../sig/SPEECH_TRANSCRIPT.md#type-t) | *a type of its own* |
| type | [`word_timing`](../sig/SPEECH_TRANSCRIPT.md#type-word_timing) | `{confidence : real option, endSec : real, startSec : real, word : string}` |
| val | [`alignSegmentWords`](../sig/SPEECH_TRANSCRIPT.md#val-alignsegmentwords) | `segment -> word_timing list` |
| val | [`alignWords`](../sig/SPEECH_TRANSCRIPT.md#val-alignwords) | `t -> t` |
| val | [`durationSec`](../sig/SPEECH_TRANSCRIPT.md#val-durationsec) | `t -> real` |
| val | [`empty`](../sig/SPEECH_TRANSCRIPT.md#val-empty) | `t` |
| val | [`evaluateCer`](../sig/SPEECH_TRANSCRIPT.md#val-evaluatecer) | `{hypothesis : t, reference : t} -> {alignment : NlpSimilarity.edit_op list, counts : {deletions : int, hits : int, insertions : int, refLen : int, substitutions : int}, rate : real}` |
| val | [`evaluateCerText`](../sig/SPEECH_TRANSCRIPT.md#val-evaluatecertext) | `{hypothesis : t, reference : string} -> {alignment : NlpSimilarity.edit_op list, counts : {deletions : int, hits : int, insertions : int, refLen : int, substitutions : int}, rate : real}` |
| val | [`evaluateWer`](../sig/SPEECH_TRANSCRIPT.md#val-evaluatewer) | `{hypothesis : t, reference : t} -> {alignment : NlpSimilarity.edit_op list, counts : {deletions : int, hits : int, insertions : int, refLen : int, substitutions : int}, rate : real}` |
| val | [`evaluateWerText`](../sig/SPEECH_TRANSCRIPT.md#val-evaluatewertext) | `{hypothesis : t, reference : string} -> {alignment : NlpSimilarity.edit_op list, counts : {deletions : int, hits : int, insertions : int, refLen : int, substitutions : int}, rate : real}` |
| val | [`fromJsonString`](../sig/SPEECH_TRANSCRIPT.md#val-fromjsonstring) | `string -> t` |
| val | [`fromJsonStringWithLimits`](../sig/SPEECH_TRANSCRIPT.md#val-fromjsonstringwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> t` |
| val | [`fromSegments`](../sig/SPEECH_TRANSCRIPT.md#val-fromsegments) | `{language : string option, segments : segment list} -> t` |
| val | [`fromSegmentsWithDuration`](../sig/SPEECH_TRANSCRIPT.md#val-fromsegmentswithduration) | `{durationSec : real, language : string option, segments : segment list} -> t` |
| val | [`fromSrtFile`](../sig/SPEECH_TRANSCRIPT.md#val-fromsrtfile) | `string -> t` |
| val | [`fromSrtString`](../sig/SPEECH_TRANSCRIPT.md#val-fromsrtstring) | `string -> t` |
| val | [`fromSrtStringWithLimits`](../sig/SPEECH_TRANSCRIPT.md#val-fromsrtstringwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> t` |
| val | [`fromVttFile`](../sig/SPEECH_TRANSCRIPT.md#val-fromvttfile) | `string -> t` |
| val | [`fromVttString`](../sig/SPEECH_TRANSCRIPT.md#val-fromvttstring) | `string -> t` |
| val | [`fromVttStringWithLimits`](../sig/SPEECH_TRANSCRIPT.md#val-fromvttstringwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> t` |
| val | [`fullText`](../sig/SPEECH_TRANSCRIPT.md#val-fulltext) | `t -> string` |
| val | [`language`](../sig/SPEECH_TRANSCRIPT.md#val-language) | `t -> string option` |
| val | [`mergeAdjacent`](../sig/SPEECH_TRANSCRIPT.md#val-mergeadjacent) | `{maxGapSec : real, sameSpeakerOnly : bool} -> t -> t` |
| val | [`segments`](../sig/SPEECH_TRANSCRIPT.md#val-segments) | `t -> segment list` |
| val | [`shiftTime`](../sig/SPEECH_TRANSCRIPT.md#val-shifttime) | `real -> t -> t` |
| val | [`sliceTime`](../sig/SPEECH_TRANSCRIPT.md#val-slicetime) | `{endSec : real, startSec : real} -> t -> t` |
| val | [`toJsonString`](../sig/SPEECH_TRANSCRIPT.md#val-tojsonstring) | `t -> string` |
| val | [`toSrtString`](../sig/SPEECH_TRANSCRIPT.md#val-tosrtstring) | `t -> string` |
| val | [`toVttString`](../sig/SPEECH_TRANSCRIPT.md#val-tovttstring) | `t -> string` |
| val | [`withLanguage`](../sig/SPEECH_TRANSCRIPT.md#val-withlanguage) | `string option -> t -> t` |
| val | [`wordTimings`](../sig/SPEECH_TRANSCRIPT.md#val-wordtimings) | `t -> word_timing list` |

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_transcript.sml; do not edit.</sub>
