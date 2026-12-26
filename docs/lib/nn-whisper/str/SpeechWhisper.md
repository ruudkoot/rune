# structure SpeechWhisper

[Whisper Speech Recognition Model](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **SpeechWhisper**

|  |  |
| --- | --- |
| Signature | [`SPEECH_WHISPER`](../sig/SPEECH_WHISPER.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/nn/whisper/speech\_whisper.sml](../../../../lib/nn/whisper/speech_whisper.sml) |

## Synopsis

```sml
structure SpeechWhisper :> SPEECH_WHISPER
```

Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 (with K-quants) &amp;
legacy GGML binary reader via [`Gguf`](../../nn-llm/str/Gguf.md)/[`GgufQuant`](../../nn-llm/str/GgufQuant.md), HuggingFace `.safetensors`
loader, [`LlmKvCache`](../../nn-llm/str/LlmKvCache.md) greedy/beam decoding, [`NnOps`](../../nn/str/NnOps.md) forward kernels,
[`TokenizerStream`](../../nlp-tokenizers/str/TokenizerStream.md) decoding, language detection, and canonical [`asr_backend`](../sig/SPEECH_WHISPER.md#type-asr_backend).

## Members

What each means is on [`SPEECH_WHISPER`](../sig/SPEECH_WHISPER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`asr_backend`](../sig/SPEECH_WHISPER.md#type-asr_backend) | `{name : string, transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t option}` |
| type | [`config`](../sig/SPEECH_WHISPER.md#type-config) | `{nAudioCtx : int, nAudioHead : int, nAudioLayer : int, nAudioState : int, nMels : int, nTextCtx : int, nTextHead : int, nTextLayer : int, nTextState : int, nVocab : int}` |
| type | [`decode_options`](../sig/SPEECH_WHISPER.md#type-decode_options) | `{beamWidth : int, language : string option, maxDecodeTokens : int, task : task, temperature : real, timestamps : bool}` |
| type | [`model`](../sig/SPEECH_WHISPER.md#type-model) | *a type of its own* |
| datatype | [`task`](../sig/SPEECH_WHISPER.md#type-task) | `Transcribe` &#124; `Translate` |
| val | [`buildSyntheticModel`](../sig/SPEECH_WHISPER.md#val-buildsyntheticmodel) | `{config : config, vocab : string vector, weights : (string * Real32.real Tensor.t) list} -> model` |
| val | [`currentBackend`](../sig/SPEECH_WHISPER.md#val-currentbackend) | `unit -> asr_backend` |
| val | [`defaultOptions`](../sig/SPEECH_WHISPER.md#val-defaultoptions) | `decode_options` |
| val | [`detectLanguage`](../sig/SPEECH_WHISPER.md#val-detectlanguage) | `model -> Audio.t -> {language : string, probability : real, topK : (string * real) list}` |
| val | [`detectLanguageWithLimits`](../sig/SPEECH_WHISPER.md#val-detectlanguagewithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> model -> Audio.t -> {language : string, probability : real, topK : (string * real) list}` |
| val | [`encodeAudio`](../sig/SPEECH_WHISPER.md#val-encodeaudio) | `model -> Audio.t -> Real32.real Tensor.t` |
| val | [`getTensor`](../sig/SPEECH_WHISPER.md#val-gettensor) | `model * string -> Real32.real Tensor.t option` |
| val | [`loadGgufBytes`](../sig/SPEECH_WHISPER.md#val-loadggufbytes) | `Word8Vector.vector -> model` |
| val | [`loadGgufFile`](../sig/SPEECH_WHISPER.md#val-loadgguffile) | `string -> model` |
| val | [`loadGgufFileWithLimits`](../sig/SPEECH_WHISPER.md#val-loadgguffilewithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> model` |
| val | [`loadGgufWithLimits`](../sig/SPEECH_WHISPER.md#val-loadggufwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> Word8Vector.vector -> model` |
| val | [`loadSafetensors`](../sig/SPEECH_WHISPER.md#val-loadsafetensors) | `{configJsonPath : string, tokenizerJsonPath : string, weightsPath : string} -> model` |
| val | [`loadSafetensorsBytes`](../sig/SPEECH_WHISPER.md#val-loadsafetensorsbytes) | `{configJson : string, tokenizerJson : string, weightsBytes : Word8Vector.vector} -> model` |
| val | [`loadSafetensorsWithLimits`](../sig/SPEECH_WHISPER.md#val-loadsafetensorswithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> {configJson : string, tokenizerJson : string, weightsBytes : Word8Vector.vector} -> model` |
| val | [`modelConfig`](../sig/SPEECH_WHISPER.md#val-modelconfig) | `model -> config` |
| val | [`modelVocabSize`](../sig/SPEECH_WHISPER.md#val-modelvocabsize) | `model -> int` |
| val | [`pureBackend`](../sig/SPEECH_WHISPER.md#val-purebackend) | `asr_backend` |
| val | [`registerBackend`](../sig/SPEECH_WHISPER.md#val-registerbackend) | `asr_backend -> unit` |
| val | [`tensorNames`](../sig/SPEECH_WHISPER.md#val-tensornames) | `model -> string list` |
| val | [`transcribe`](../sig/SPEECH_WHISPER.md#val-transcribe) | `model -> decode_options -> Audio.t -> SpeechTranscript.t` |
| val | [`transcribeWithLimits`](../sig/SPEECH_WHISPER.md#val-transcribewithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> model -> decode_options -> Audio.t -> SpeechTranscript.t` |
| val | [`withBackend`](../sig/SPEECH_WHISPER.md#val-withbackend) | `asr_backend -> (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/nn/whisper/speech\_whisper.sml; do not edit.</sub>
