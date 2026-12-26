# signature SPEECH_LIMITS

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_limits\_sig.sml](../../../../lib/nlp/speech/speech_limits_sig.sml) |

## Synopsis

```sml
signature SPEECH_LIMITS
structure SpeechLimits :> SPEECH_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechLimits`](../str/SpeechLimits.md) | Pre-allocation and decoding resource bounds shared across `lib/nlp/speech` and `lib/nn/whisper`. | [lib/nlp/speech/speech\_limits.sml](../../../../lib/nlp/speech/speech_limits.sml) |

Pre-allocation and decoding resource bounds shared across `lib/nlp/speech`
and `lib/nn/whisper` to guard against oversized audio, STFT, SSML, and
model bombs.

**Equivalents** [`NlpLimits`](../../nlp/str/NlpLimits.md), `NnLimits`, and [`FftLimits`](../../fft/str/FftLimits.md) resource guards;
`whisper.cpp` / ONNX Runtime deserialization bounds.

## Interface

<pre>
signature SPEECH_LIMITS =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.maxaudioframes">maxAudioFrames</a> : int,
    <a href="#fld-t.maxsamplerate">maxSampleRate</a> : int,
    <a href="#fld-t.maxfftsize">maxFftSize</a> : int,
    <a href="#fld-t.maxmodelbytes">maxModelBytes</a> : IntInf.int,
    <a href="#fld-t.maxtensors">maxTensors</a> : int,
    <a href="#fld-t.maxssmldepth">maxSsmlDepth</a> : int,
    <a href="#fld-t.maxbeamwidth">maxBeamWidth</a> : int,
    <a href="#fld-t.maxdecodetokens">maxDecodeTokens</a> : int
  }
  type <a href="#type-limits">limits</a> = t
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-validate">validate</a> : t -&gt; unit
  val <a href="#val-checkcap">checkCap</a> : string * int * int -&gt; unit
  val <a href="#val-checkcapinf">checkCapInf</a> : string * IntInf.int * IntInf.int -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {
  maxAudioFrames : int,
  maxSampleRate : int,
  maxFftSize : int,
  maxModelBytes : IntInf.int,
  maxTensors : int,
  maxSsmlDepth : int,
  maxBeamWidth : int,
  maxDecodeTokens : int
}
```

Adversarial resource caps enforced before large audio, SSML, or model allocations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.maxaudioframes"></a>`maxAudioFrames` | `int` | Maximum audio sample frames per channel. |
| <a name="fld-t.maxsamplerate"></a>`maxSampleRate` | `int` | Maximum allowed sample rate in Hz. |
| <a name="fld-t.maxfftsize"></a>`maxFftSize` | `int` | Maximum FFT/STFT window size in samples. |
| <a name="fld-t.maxmodelbytes"></a>`maxModelBytes` | `IntInf.int` | Maximum neural/acoustic model, ARPA, or subtitle payload in bytes. |
| <a name="fld-t.maxtensors"></a>`maxTensors` | `int` | Maximum number of tensors in a loaded model. |
| <a name="fld-t.maxssmldepth"></a>`maxSsmlDepth` | `int` | Maximum XML element nesting depth in SSML. |
| <a name="fld-t.maxbeamwidth"></a>`maxBeamWidth` | `int` | Maximum beam width for CTC or Whisper decoding. |
| <a name="fld-t.maxdecodetokens"></a>`maxDecodeTokens` | `int` | Maximum output tokens or subtitle segments per utterance. |

### <a name="type-limits"></a>`limits`

```sml
type limits = t
```

Backwards-compatible alias for [`t`](#type-t).

### <a name="val-default"></a>`default`

```sml
val default : t
```

Production defaults handling 30s-10min audio and Whisper models safely.

**Example** `#maxFftSize SpeechLimits.default >= 16384`

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Tighter limits intended for untrusted inputs and adversarial bomb tests in 16 MiB heaps.

**Example** `#maxFftSize SpeechLimits.strict < #maxFftSize SpeechLimits.default`

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Generous positive resource bounds for trusted large-scale speech workloads.

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `LimitExceeded` if any cap is `<= 0`.

**Example** `SpeechLimits.validate SpeechLimits.default = ()`

### <a name="val-checkcap"></a>`checkCap`

```sml
val checkCap : string * int * int -> unit
```

`checkCap (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `LimitExceeded` when `actual` is negative or exceeds `cap`.

**Example** `SpeechLimits.checkCap ("fft", 4096, 400) = ()`

### <a name="val-checkcapinf"></a>`checkCapInf`

```sml
val checkCapInf : string * IntInf.int * IntInf.int -> unit
```

`checkCapInf (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap` at [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) precision.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `LimitExceeded` when `actual` is negative or exceeds `cap`.

**Example** `SpeechLimits.checkCapInf ("modelBytes", IntInf.fromInt 4096, IntInf.fromInt 400) = ()`

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), `NLP_LIMITS`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_limits\_sig.sml; do not edit.</sub>
