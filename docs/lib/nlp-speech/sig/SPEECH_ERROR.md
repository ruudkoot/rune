# signature SPEECH_ERROR

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_error\_sig.sml](../../../../lib/nlp/speech/speech_error_sig.sml) |

## Synopsis

```sml
signature SPEECH_ERROR
structure SpeechError :> SPEECH_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechError`](../str/SpeechError.md) | Structured diagnostic error codes and exception for `lib/nlp/speech` and `lib/nn/whisper`. | [lib/nlp/speech/speech\_error.sml](../../../../lib/nlp/speech/speech_error.sml) |

Structured diagnostic error codes and exception shared across `lib/nlp/speech`
and `lib/nn/whisper`.

**Equivalents** [`NlpError`](../../nlp/str/NlpError.md), `StatsError`, and `NnError`; Kaldi / Whisper /
ONNX Runtime error status codes.

## Interface

<pre>
signature SPEECH_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-audioformat">AudioFormat</a>
    | <a href="#con-modelformat">ModelFormat</a>
    | <a href="#con-quantization">Quantization</a>
    | <a href="#con-ssmlsyntax">SsmlSyntax</a>
    | <a href="#con-phoneme">Phoneme</a>
    | <a href="#con-decode">Decode</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-backenderror">BackendError</a>
  type <a href="#type-category">category</a> = error_code
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-categorytostring">categoryToString</a> : category -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-exntostring">exnToString</a> : exn -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    AudioFormat
  | ModelFormat
  | Quantization
  | SsmlSyntax
  | Phoneme
  | Decode
  | LimitExceeded
  | BackendError
```

Machine-readable classification of errors raised across `lib/nlp/speech` and `lib/nn/whisper`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-audioformat"></a>`AudioFormat` |  | Invalid sample rate, frame count, channel count, or FFT dimension. |
| <a name="con-modelformat"></a>`ModelFormat` |  | Corrupted or unsupported model file, header, or metadata. |
| <a name="con-quantization"></a>`Quantization` |  | Unsupported or malformed tensor quantization block format. |
| <a name="con-ssmlsyntax"></a>`SsmlSyntax` |  | Malformed W3C SSML 1.1 markup or disallowed nesting. |
| <a name="con-phoneme"></a>`Phoneme` |  | Unknown phoneme symbol or invalid phonetic transcription. |
| <a name="con-decode"></a>`Decode` |  | Decoding failure, invalid token ID, or subtitle syntax error. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Audio, FFT, tensor, or model size exceeded [`SpeechLimits.t`](../sig/SPEECH_LIMITS.md#type-t). |
| <a name="con-backenderror"></a>`BackendError` |  | External or pluggable synthesis/recognition backend failure. |

### <a name="type-category"></a>`category`

```sml
type category = error_code
```

Backwards-compatible alias for [`error_code`](#type-error_code).

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured diagnostic payload carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on format, limit, synthesis, or decoding errors in `lib/nlp/speech`.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString c` returns the canonical constructor name of `c`.

**Example** `SpeechError.codeToString SpeechError.LimitExceeded = "LimitExceeded"`

### <a name="val-categorytostring"></a>`categoryToString`

```sml
val categoryToString : category -> string
```

`categoryToString c` is a backwards-compatible alias for `codeToString c`.

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format err` renders `{code, message}` as `"[<codeToString>] <message>"`.

**Example** `SpeechError.format {code = SpeechError.AudioFormat, message = "bad rate"} = "[AudioFormat] bad rate"`

### <a name="val-exntostring"></a>`exnToString`

```sml
val exnToString : exn -> string
```

`exnToString ex` formats [`Error`](#exn-error) payloads via [`format`](#val-format) and other exceptions via [`General.exnMessage`](../../basis/sig/GENERAL.md#val-exnmessage).

**Example** `SpeechError.exnToString (SpeechError.Error {code = SpeechError.Decode, message = "eof"}) = "[Decode] eof"`

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (code, msg)` raises `Error {code = code, message = msg}`.

**Raises** [`SpeechError.Error`](#exn-error) always.

## See also

[`SPEECH_LIMITS`](../sig/SPEECH_LIMITS.md), [`SPEECH_FEATURE`](../sig/SPEECH_FEATURE.md), [`SPEECH_VAD`](../sig/SPEECH_VAD.md), `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_error\_sig.sml; do not edit.</sub>
