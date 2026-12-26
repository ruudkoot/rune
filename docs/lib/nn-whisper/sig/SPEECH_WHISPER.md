# signature SPEECH_WHISPER

[Whisper Speech Recognition Model](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_WHISPER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/nn/whisper/speech\_whisper\_sig.sml](../../../../lib/nn/whisper/speech_whisper_sig.sml) |

## Synopsis

```sml
signature SPEECH_WHISPER
structure SpeechWhisper :> SPEECH_WHISPER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechWhisper`](../str/SpeechWhisper.md) | Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 (with K-quants) &amp; legacy GGML binary reader via `Gguf`/`GgufQuant`, HuggingFace `.safetensors` loader, `LlmKvCache` greedy/beam decoding, `NnOps` forward kernels, `TokenizerStream` decoding, language detection, and canonical [`asr_backend`](#type-asr_backend). | [lib/nn/whisper/speech\_whisper.sml](../../../../lib/nn/whisper/speech_whisper.sml) |

Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 (with K-quants) &amp;
legacy GGML binary reader, HuggingFace `.safetensors` loader, [`LlmKvCache`](../../nn-llm/str/LlmKvCache.md)
greedy/beam decoding, [`NnOps`](../../nn/str/NnOps.md) forward kernels, [`TokenizerStream`](../../nlp-tokenizers/str/TokenizerStream.md) decoding,
language detection, and canonical [`asr_backend`](#type-asr_backend) hooks.

**Equivalents** OpenAI `whisper`; `whisper.cpp`; HuggingFace
`WhisperForConditionalGeneration`.

## Interface

<pre>
signature SPEECH_WHISPER =
sig
  datatype <a href="#type-task">task</a> =
      <a href="#con-transcribe">Transcribe</a>
    | <a href="#con-translate">Translate</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.nmels">nMels</a> : int,
    <a href="#fld-config.naudioctx">nAudioCtx</a> : int,
    <a href="#fld-config.naudiostate">nAudioState</a> : int,
    <a href="#fld-config.naudiohead">nAudioHead</a> : int,
    <a href="#fld-config.naudiolayer">nAudioLayer</a> : int,
    <a href="#fld-config.ntextctx">nTextCtx</a> : int,
    <a href="#fld-config.ntextstate">nTextState</a> : int,
    <a href="#fld-config.ntexthead">nTextHead</a> : int,
    <a href="#fld-config.ntextlayer">nTextLayer</a> : int,
    <a href="#fld-config.nvocab">nVocab</a> : int
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.language">language</a> : string option,
    <a href="#fld-decode_options.task">task</a> : task,
    <a href="#fld-decode_options.beamwidth">beamWidth</a> : int,
    <a href="#fld-decode_options.temperature">temperature</a> : real,
    <a href="#fld-decode_options.maxdecodetokens">maxDecodeTokens</a> : int,
    <a href="#fld-decode_options.timestamps">timestamps</a> : bool
  }
  type <a href="#type-model">model</a>
  type <a href="#type-asr_backend">asr_backend</a> = {
    <a href="#fld-asr_backend.name">name</a> : string,
    <a href="#fld-asr_backend.transcribe">transcribe</a> : model -&gt; decode_options -&gt; Audio.t -&gt; SpeechTranscript.t option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : decode_options
  val <a href="#val-modelconfig">modelConfig</a> : model -&gt; config
  val <a href="#val-modelvocabsize">modelVocabSize</a> : model -&gt; int
  val <a href="#val-tensornames">tensorNames</a> : model -&gt; string list
  val <a href="#val-gettensor">getTensor</a> : model * string -&gt; Real32.real Tensor.t option
  val <a href="#val-buildsyntheticmodel">buildSyntheticModel</a> : {
    <a href="#fld-buildsyntheticmodel.config">config</a> : config,
    <a href="#fld-buildsyntheticmodel.vocab">vocab</a> : string vector,
    <a href="#fld-buildsyntheticmodel.weights">weights</a> : (string * Real32.real Tensor.t) list
  } -&gt; model
  val <a href="#val-loadggufbytes">loadGgufBytes</a> : Word8Vector.vector -&gt; model
  val <a href="#val-loadggufwithlimits">loadGgufWithLimits</a> : SpeechError.limits -&gt; Word8Vector.vector -&gt; model
  val <a href="#val-loadgguffile">loadGgufFile</a> : string -&gt; model
  val <a href="#val-loadgguffilewithlimits">loadGgufFileWithLimits</a> : SpeechError.limits -&gt; string -&gt; model
  val <a href="#val-loadsafetensors">loadSafetensors</a> : {
    <a href="#fld-loadsafetensors.weightspath">weightsPath</a> : string,
    <a href="#fld-loadsafetensors.configjsonpath">configJsonPath</a> : string,
    <a href="#fld-loadsafetensors.tokenizerjsonpath">tokenizerJsonPath</a> : string
  } -&gt; model
  val <a href="#val-loadsafetensorsbytes">loadSafetensorsBytes</a> : {
    <a href="#fld-loadsafetensorsbytes.weightsbytes">weightsBytes</a> : Word8Vector.vector,
    <a href="#fld-loadsafetensorsbytes.configjson">configJson</a> : string,
    <a href="#fld-loadsafetensorsbytes.tokenizerjson">tokenizerJson</a> : string
  } -&gt; model
  val <a href="#val-loadsafetensorswithlimits">loadSafetensorsWithLimits</a> : SpeechError.limits -&gt; {
    <a href="#fld-loadsafetensorswithlimits.weightsbytes">weightsBytes</a> : Word8Vector.vector,
    <a href="#fld-loadsafetensorswithlimits.configjson">configJson</a> : string,
    <a href="#fld-loadsafetensorswithlimits.tokenizerjson">tokenizerJson</a> : string
  } -&gt; model
  val <a href="#val-encodeaudio">encodeAudio</a> : model -&gt; Audio.t -&gt; Real32.real Tensor.t
  val <a href="#val-detectlanguage">detectLanguage</a> : model -&gt; Audio.t -&gt; {
    <a href="#fld-detectlanguage.language">language</a> : string,
    <a href="#fld-detectlanguage.probability">probability</a> : real,
    <a href="#fld-detectlanguage.topk">topK</a> : (string * real) list
  }
  val <a href="#val-detectlanguagewithlimits">detectLanguageWithLimits</a> : SpeechError.limits -&gt; model -&gt; Audio.t -&gt; {
    <a href="#fld-detectlanguagewithlimits.language">language</a> : string,
    <a href="#fld-detectlanguagewithlimits.probability">probability</a> : real,
    <a href="#fld-detectlanguagewithlimits.topk">topK</a> : (string * real) list
  }
  val <a href="#val-transcribe">transcribe</a> : model -&gt; decode_options -&gt; Audio.t -&gt; SpeechTranscript.t
  val <a href="#val-transcribewithlimits">transcribeWithLimits</a> : SpeechError.limits -&gt; model -&gt; decode_options -&gt; Audio.t -&gt; SpeechTranscript.t
  val <a href="#val-purebackend">pureBackend</a> : asr_backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; asr_backend
  val <a href="#val-registerbackend">registerBackend</a> : asr_backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : asr_backend -&gt; (unit -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-task"></a>`task`

```sml
datatype task =
    Transcribe
  | Translate
```

Whisper inference task mode controlling prompt conditioning tokens.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transcribe"></a>`Transcribe` |  | Transcribe speech in the source language. |
| <a name="con-translate"></a>`Translate` |  | Translate non-English speech into English text. |

### <a name="type-config"></a>`config`

```sml
type config = {
  nMels : int,
  nAudioCtx : int,
  nAudioState : int,
  nAudioHead : int,
  nAudioLayer : int,
  nTextCtx : int,
  nTextState : int,
  nTextHead : int,
  nTextLayer : int,
  nVocab : int
}
```

Whisper encoder-decoder architectural hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.nmels"></a>`nMels` | `int` | Number of log-Mel frequency bins (`80` or `128`). |
| <a name="fld-config.naudioctx"></a>`nAudioCtx` | `int` | Maximum encoder context frames (`1500` for 30s clips). |
| <a name="fld-config.naudiostate"></a>`nAudioState` | `int` | Encoder hidden dimension (`d_model`). |
| <a name="fld-config.naudiohead"></a>`nAudioHead` | `int` | Number of encoder self-attention heads. |
| <a name="fld-config.naudiolayer"></a>`nAudioLayer` | `int` | Number of encoder Transformer blocks. |
| <a name="fld-config.ntextctx"></a>`nTextCtx` | `int` | Maximum decoder context length (`448` standard). |
| <a name="fld-config.ntextstate"></a>`nTextState` | `int` | Decoder hidden dimension (`d_model`). |
| <a name="fld-config.ntexthead"></a>`nTextHead` | `int` | Number of decoder self/cross-attention heads. |
| <a name="fld-config.ntextlayer"></a>`nTextLayer` | `int` | Number of decoder Transformer blocks. |
| <a name="fld-config.nvocab"></a>`nVocab` | `int` | Vocabulary size including Whisper special tokens. |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  language : string option,
  task : task,
  beamWidth : int,
  temperature : real,
  maxDecodeTokens : int,
  timestamps : bool
}
```

Options controlling Whisper decoding, language, beam search, and timestamps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.language"></a>`language` | `string option` | ISO-639-1 language code (`SOME "en"`), or `NONE` to auto-detect. |
| <a name="fld-decode_options.task"></a>`task` | `task` | Decoding task ([`Transcribe`](#con-transcribe) or [`Translate`](#con-translate)). |
| <a name="fld-decode_options.beamwidth"></a>`beamWidth` | `int` | Beam search width (`1` \= greedy, `> 1` \= beam search). |
| <a name="fld-decode_options.temperature"></a>`temperature` | `real` | Logit temperature (`0.0` \= greedy argmax, `> 0.0` \= scaled log-probs). |
| <a name="fld-decode_options.maxdecodetokens"></a>`maxDecodeTokens` | `int` | Maximum generated tokens per 30s window. |
| <a name="fld-decode_options.timestamps"></a>`timestamps` | `bool` | When `true`, emit timestamp tokens into timed transcript segments. |

### <a name="type-model"></a>`model`

```sml
type model
```

Loaded Whisper model weights, architecture config, and vocabulary/tokenizer.

### <a name="type-asr_backend"></a>`asr_backend`

```sml
type asr_backend = {
  name : string,
  transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t option
}
```

Pluggable external or native ASR backend overriding [`transcribe`](#val-transcribe).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asr_backend.name"></a>`name` | `string` |  |
| <a name="fld-asr_backend.transcribe"></a>`transcribe` | `model -> decode_options -> Audio.t -> SpeechTranscript.t option` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : decode_options
```

Default decoding options (`language = NONE`, [`Transcribe`](#con-transcribe), greedy `beamWidth = 1`, `timestamps = true`).

**Example** `#beamWidth SpeechWhisper.defaultOptions = 1 andalso #timestamps SpeechWhisper.defaultOptions`

### <a name="val-modelconfig"></a>`modelConfig`

```sml
val modelConfig : model -> config
```

`modelConfig m` returns the architectural hyperparameter record of `m`.

**Example** `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in #nMels (SpeechWhisper.modelConfig (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []})) = 80 end`

### <a name="val-modelvocabsize"></a>`modelVocabSize`

```sml
val modelVocabSize : model -> int
```

`modelVocabSize m` returns the vocabulary size of `m`.

**Example** `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in SpeechWhisper.modelVocabSize (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}) = 4 end`

### <a name="val-tensornames"></a>`tensorNames`

```sml
val tensorNames : model -> string list
```

`tensorNames m` returns the sorted list of tensor names stored in `m`.

**Example** `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in not (null (SpeechWhisper.tensorNames (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}))) end`

### <a name="val-gettensor"></a>`getTensor`

```sml
val getTensor : model * string -> Real32.real Tensor.t option
```

`getTensor (m, name)` returns `SOME tensor` if tensor `name` is present in `m`, or `NONE`.

**Example** `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in Option.isSome (SpeechWhisper.getTensor (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}, "decoder.embed_tokens.weight")) end`

### <a name="val-buildsyntheticmodel"></a>`buildSyntheticModel`

```sml
val buildSyntheticModel : {
  config : config,
  vocab : string vector,
  weights : (string * Real32.real Tensor.t) list
} -> model
```

`buildSyntheticModel {config, vocab, weights}` constructs a deterministic Whisper model for testing.

Missing weight tensors are initialized cleanly to zero/identity defaults.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` if `config` or `vocab` dimensions are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildsyntheticmodel.config"></a>`config` | `config` |  |
| <a name="fld-buildsyntheticmodel.vocab"></a>`vocab` | `string vector` |  |
| <a name="fld-buildsyntheticmodel.weights"></a>`weights` | `(string * Real32.real Tensor.t) list` |  |

### <a name="val-loadggufbytes"></a>`loadGgufBytes`

```sml
val loadGgufBytes : Word8Vector.vector -> model
```

`loadGgufBytes bytes` parses a GGUF v2/v3 or legacy GGML payload under [`SpeechError.defaults`](../../nlp-speech/sig/SPEECH_ERROR.md#val-defaults).

Dequantizes `F32`, `F16`, `BF16`, legacy quants (`Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`, `Q8_1`),
and K-quants (`Q2_K`..`Q8_K`, including `Q4_K`, `Q5_K`, `Q6_K`) via [`Gguf`](../../nn-llm/str/Gguf.md) and [`GgufQuant`](../../nn-llm/str/GgufQuant.md).

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on invalid data.

### <a name="val-loadggufwithlimits"></a>`loadGgufWithLimits`

```sml
val loadGgufWithLimits : SpeechError.limits -> Word8Vector.vector -> model
```

`loadGgufWithLimits lim bytes` parses GGUF v2/v3 or legacy GGML bytes enforcing `lim` pre-allocation.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on bomb/bad inputs.

### <a name="val-loadgguffile"></a>`loadGgufFile`

```sml
val loadGgufFile : string -> model
```

`loadGgufFile path` reads and parses a GGUF v2/v3 or legacy GGML model file from `path`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure.

### <a name="val-loadgguffilewithlimits"></a>`loadGgufFileWithLimits`

```sml
val loadGgufFileWithLimits : SpeechError.limits -> string -> model
```

`loadGgufFileWithLimits lim path` reads and parses a GGUF/GGML file from `path` enforcing `lim`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure.

### <a name="val-loadsafetensors"></a>`loadSafetensors`

```sml
val loadSafetensors : {
  weightsPath : string,
  configJsonPath : string,
  tokenizerJsonPath : string
} -> model
```

`loadSafetensors {weightsPath, configJsonPath, tokenizerJsonPath}` loads a HuggingFace Whisper model.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadsafetensors.weightspath"></a>`weightsPath` | `string` |  |
| <a name="fld-loadsafetensors.configjsonpath"></a>`configJsonPath` | `string` |  |
| <a name="fld-loadsafetensors.tokenizerjsonpath"></a>`tokenizerJsonPath` | `string` |  |

### <a name="val-loadsafetensorsbytes"></a>`loadSafetensorsBytes`

```sml
val loadSafetensorsBytes : {
  weightsBytes : Word8Vector.vector,
  configJson : string,
  tokenizerJson : string
} -> model
```

`loadSafetensorsBytes {weightsBytes, configJson, tokenizerJson}` loads a HuggingFace model from memory.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadsafetensorsbytes.weightsbytes"></a>`weightsBytes` | `Word8Vector.vector` |  |
| <a name="fld-loadsafetensorsbytes.configjson"></a>`configJson` | `string` |  |
| <a name="fld-loadsafetensorsbytes.tokenizerjson"></a>`tokenizerJson` | `string` |  |

### <a name="val-loadsafetensorswithlimits"></a>`loadSafetensorsWithLimits`

```sml
val loadSafetensorsWithLimits : SpeechError.limits -> {
  weightsBytes : Word8Vector.vector,
  configJson : string,
  tokenizerJson : string
} -> model
```

`loadSafetensorsWithLimits lim {weightsBytes, configJson, tokenizerJson}` loads with resource caps `lim`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadsafetensorswithlimits.weightsbytes"></a>`weightsBytes` | `Word8Vector.vector` |  |
| <a name="fld-loadsafetensorswithlimits.configjson"></a>`configJson` | `string` |  |
| <a name="fld-loadsafetensorswithlimits.tokenizerjson"></a>`tokenizerJson` | `string` |  |

### <a name="val-encodeaudio"></a>`encodeAudio`

```sml
val encodeAudio : model -> Audio.t -> Real32.real Tensor.t
```

`encodeAudio m audio` computes log-Mel features and runs the Whisper encoder to `[nAudioCtx, nAudioState]`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) on invalid audio or exceeded limits.

### <a name="val-detectlanguage"></a>`detectLanguage`

```sml
val detectLanguage : model -> Audio.t -> {
  language : string,
  probability : real,
  topK : (string * real) list
}
```

`detectLanguage m audio` predicts the spoken language distribution from the SOT decoder step.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) on audio, limit, or missing language-token errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectlanguage.language"></a>`language` | `string` |  |
| <a name="fld-detectlanguage.probability"></a>`probability` | `real` |  |
| <a name="fld-detectlanguage.topk"></a>`topK` | `(string * real) list` |  |

### <a name="val-detectlanguagewithlimits"></a>`detectLanguageWithLimits`

```sml
val detectLanguageWithLimits : SpeechError.limits -> model -> Audio.t -> {
  language : string,
  probability : real,
  topK : (string * real) list
}
```

`detectLanguageWithLimits lim m audio` predicts spoken language enforcing `lim`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) on audio, limit, or missing language-token errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectlanguagewithlimits.language"></a>`language` | `string` |  |
| <a name="fld-detectlanguagewithlimits.probability"></a>`probability` | `real` |  |
| <a name="fld-detectlanguagewithlimits.topk"></a>`topK` | `(string * real) list` |  |

### <a name="val-transcribe"></a>`transcribe`

```sml
val transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t
```

`transcribe m opts audio` runs the active [`asr_backend`](#type-asr_backend) hook or pure-SML Whisper decoding.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) on invalid options, audio, limits, or backend errors.

### <a name="val-transcribewithlimits"></a>`transcribeWithLimits`

```sml
val transcribeWithLimits : SpeechError.limits -> model -> decode_options -> Audio.t -> SpeechTranscript.t
```

`transcribeWithLimits lim m opts audio` runs [`transcribe`](#val-transcribe) enforcing resource caps `lim`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) on invalid options, audio, limits, or backend errors.

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : asr_backend
```

Built-in pure-SML Whisper ASR backend whose [`transcribe`](#val-transcribe) hook declines (`NONE`).

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> asr_backend
```

`currentBackend ()` returns the currently active Whisper ASR backend.

**Example** `#name (SpeechWhisper.currentBackend ()) = "pure-sml"`

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : asr_backend -> unit
```

`registerBackend backend` sets the global active Whisper ASR backend to `backend`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : asr_backend -> (unit -> 'a) -> 'a
```

`withBackend backend f` runs `f ()` with `backend` active, restoring the prior backend on return or raise.

**Example** `SpeechWhisper.withBackend {name = "noop", transcribe = fn _ => fn _ => fn _ => NONE} (fn () => true)`

## See also

`SPEECH_ERROR`, `SPEECH_FEATURE`, `SPEECH_TRANSCRIPT`, `GGUF`,
`GGUF_QUANT`, `LLM_KV_CACHE`, `NN_OPS`, `TOKENIZER`, `TOKENIZER_STREAM`

---

<sub>Generated by runedoc from lib/nn/whisper/speech\_whisper\_sig.sml; do not edit.</sub>
