# signature SPEECH_ERROR

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_error\_sig.sml](../../../../lib/nlp/speech/speech_error_sig.sml) |

## Synopsis

```sml
signature SPEECH_ERROR
structure SpeechError :> SPEECH_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechError`](../str/SpeechError.md) | Structured error categories and resource limits for lib/nlp/speech. | [lib/nlp/speech/speech\_error.sml](../../../../lib/nlp/speech/speech_error.sml) |

Structured error categories and resource limits for `lib/nlp/speech`.

## Interface

<pre>
signature SPEECH_ERROR =
sig
  datatype <a href="#type-category">category</a> =
      <a href="#con-audioformat">AudioFormat</a>
    | <a href="#con-modelformat">ModelFormat</a>
    | <a href="#con-quantization">Quantization</a>
    | <a href="#con-ssmlsyntax">SsmlSyntax</a>
    | <a href="#con-phoneme">Phoneme</a>
    | <a href="#con-decode">Decode</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-backenderror">BackendError</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxaudioframes">maxAudioFrames</a> : int,
    <a href="#fld-limits.maxsamplerate">maxSampleRate</a> : int,
    <a href="#fld-limits.maxfftsize">maxFftSize</a> : int,
    <a href="#fld-limits.maxmodelbytes">maxModelBytes</a> : int,
    <a href="#fld-limits.maxtensors">maxTensors</a> : int,
    <a href="#fld-limits.maxssmldepth">maxSsmlDepth</a> : int,
    <a href="#fld-limits.maxbeamwidth">maxBeamWidth</a> : int,
    <a href="#fld-limits.maxdecodetokens">maxDecodeTokens</a> : int
  }
  exception <a href="#exn-error">Error</a> of {<a href="#fld-error.category">category</a> : category, <a href="#fld-error.message">message</a> : string}
  val <a href="#val-defaults">defaults</a> : limits
  val <a href="#val-strict">strict</a> : limits
  val <a href="#val-categorytostring">categoryToString</a> : category -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.category">category</a> : category, <a href="#fld-format.message">message</a> : string} -&gt; string
  val <a href="#val-exntostring">exnToString</a> : exn -&gt; string
  val <a href="#val-fail">fail</a> : category * string -&gt; 'a
  val <a href="#val-validatelimits">validateLimits</a> : limits -&gt; unit
  val <a href="#val-checkcap">checkCap</a> : string * int * int -&gt; unit
end
</pre>

### <a name="type-category"></a>`category`

```sml
datatype category =
    AudioFormat
  | ModelFormat
  | Quantization
  | SsmlSyntax
  | Phoneme
  | Decode
  | LimitExceeded
  | BackendError
```

Machine-readable classification of errors raised across `lib/nlp/speech`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-audioformat"></a>`AudioFormat` |  | Invalid sample rate, frame count, channel count, or FFT dimension. |
| <a name="con-modelformat"></a>`ModelFormat` |  | Corrupted or unsupported model file, header, or metadata. |
| <a name="con-quantization"></a>`Quantization` |  | Unsupported or malformed tensor quantization block format. |
| <a name="con-ssmlsyntax"></a>`SsmlSyntax` |  | Malformed W3C SSML 1.1 markup or disallowed nesting. |
| <a name="con-phoneme"></a>`Phoneme` |  | Unknown phoneme symbol or invalid phonetic transcription. |
| <a name="con-decode"></a>`Decode` |  | Decoding failure, invalid token ID, or subtitle syntax error. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Audio, FFT, tensor, or model size exceeded [`limits`](#type-limits). |
| <a name="con-backenderror"></a>`BackendError` |  | External or pluggable synthesis/recognition backend failure. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxAudioFrames : int,
  maxSampleRate : int,
  maxFftSize : int,
  maxModelBytes : int,
  maxTensors : int,
  maxSsmlDepth : int,
  maxBeamWidth : int,
  maxDecodeTokens : int
}
```

Adversarial resource caps enforced before large audio or model allocations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxaudioframes"></a>`maxAudioFrames` | `int` | Maximum audio sample frames per channel. |
| <a name="fld-limits.maxsamplerate"></a>`maxSampleRate` | `int` | Maximum allowed sample rate in Hz. |
| <a name="fld-limits.maxfftsize"></a>`maxFftSize` | `int` | Maximum FFT/STFT window size in samples. |
| <a name="fld-limits.maxmodelbytes"></a>`maxModelBytes` | `int` | Maximum neural/acoustic model payload in bytes. |
| <a name="fld-limits.maxtensors"></a>`maxTensors` | `int` | Maximum number of tensors in a loaded model. |
| <a name="fld-limits.maxssmldepth"></a>`maxSsmlDepth` | `int` | Maximum XML element nesting depth in SSML. |
| <a name="fld-limits.maxbeamwidth"></a>`maxBeamWidth` | `int` | Maximum beam width for CTC or Whisper decoding. |
| <a name="fld-limits.maxdecodetokens"></a>`maxDecodeTokens` | `int` | Maximum output tokens per utterance. |

### <a name="exn-error"></a>`Error`

```sml
exception Error of {category : category, message : string}
```

Raised on format, limit, synthesis, or decoding errors in `lib/nlp/speech`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `category` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |

### <a name="val-defaults"></a>`defaults`

```sml
val defaults : limits
```

Production defaults handling 30s-10min audio and Whisper models safely.

**Example** `#maxFftSize SpeechError.defaults >= 16384`

### <a name="val-strict"></a>`strict`

```sml
val strict : limits
```

Tighter limits intended for untrusted inputs and adversarial bomb tests.

**Example** `#maxFftSize SpeechError.strict < #maxFftSize SpeechError.defaults`

### <a name="val-categorytostring"></a>`categoryToString`

```sml
val categoryToString : category -> string
```

`categoryToString c` returns the canonical constructor name of `c`.

**Example** `SpeechError.categoryToString SpeechError.LimitExceeded = "LimitExceeded"`

### <a name="val-format"></a>`format`

```sml
val format : {category : category, message : string} -> string
```

`format err` renders `{category, message}` as a single-line human diagnostic.

**Example** `SpeechError.format {category = SpeechError.AudioFormat, message = "bad rate"} = "AudioFormat: bad rate"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.category"></a>`category` | `category` |  |
| <a name="fld-format.message"></a>`message` | `string` |  |

### <a name="val-exntostring"></a>`exnToString`

```sml
val exnToString : exn -> string
```

`exnToString ex` formats [`Error`](#exn-error) payloads via [`format`](#val-format) and other exceptions via [`General.exnMessage`](../../basis/sig/GENERAL.md#val-exnmessage).

**Example** `SpeechError.exnToString (SpeechError.Error {category = SpeechError.Decode, message = "eof"}) = "Decode: eof"`

### <a name="val-fail"></a>`fail`

```sml
val fail : category * string -> 'a
```

`fail (cat, msg)` raises `Error {category = cat, message = msg}`.

**Raises** [`SpeechError.Error`](#exn-error) always.

### <a name="val-validatelimits"></a>`validateLimits`

```sml
val validateLimits : limits -> unit
```

`validateLimits lim` checks that every cap in `lim` is strictly positive.

**Raises** [`SpeechError.Error`](#exn-error) when any cap is zero or negative.

**Example** `SpeechError.validateLimits SpeechError.defaults = ()`

### <a name="val-checkcap"></a>`checkCap`

```sml
val checkCap : string * int * int -> unit
```

`checkCap (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap`.

**Raises** [`SpeechError.Error`](#exn-error) when `actual` is negative or exceeds `cap`.

**Example** `SpeechError.checkCap ("fft", 4096, 400) = ()`

## See also

[`SPEECH_FEATURE`](../sig/SPEECH_FEATURE.md), [`SPEECH_VAD`](../sig/SPEECH_VAD.md), `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_error\_sig.sml; do not edit.</sub>
