# signature SPEECH_FEATURE

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_FEATURE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_feature\_sig.sml](../../../../lib/nlp/speech/speech_feature_sig.sml) |

## Synopsis

```sml
signature SPEECH_FEATURE
structure SpeechFeature :> SPEECH_FEATURE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechFeature`](../str/SpeechFeature.md) | Acoustic DSP transforms, Whisper-exact log-Mel spectrograms, MFCCs, YIN F0 pitch tracking, and Levinson-Durbin LPC/formant estimation backed by `lib/fft`. | [lib/nlp/speech/speech\_feature.sml](../../../../lib/nlp/speech/speech_feature.sml) |

Acoustic DSP transforms, Whisper-exact log-Mel spectrograms, MFCCs, YIN F0
pitch tracking, and Levinson-Durbin LPC/formant estimation over [`Audio.t`](../../audio/sig/AUDIO.md#type-t)
and [`Tensor.t`](../../tensor/sig/TENSOR.md#type-t) backed by `lib/fft`.

**Equivalents** `librosa.feature`, `torchaudio.transforms`, Kaldi `featbin`,
`whisper.audio.log_mel_spectrogram`.

## Interface

<pre>
signature SPEECH_FEATURE =
sig
  datatype <a href="#type-window_kind">window_kind</a> =
      <a href="#con-hann">Hann</a>
    | <a href="#con-hamming">Hamming</a>
    | <a href="#con-blackman">Blackman</a>
    | <a href="#con-povey">Povey</a>
    | <a href="#con-rect">Rect</a>
  datatype <a href="#type-mel_scale">mel_scale</a> =
      <a href="#con-slaney">Slaney</a>
    | <a href="#con-htk">Htk</a>
  val <a href="#val-window">window</a> : window_kind * int -&gt; real vector
  val <a href="#val-melfilterbank">melFilterbank</a> : {
    <a href="#fld-melfilterbank.nfft">nFft</a> : int,
    <a href="#fld-melfilterbank.nmels">nMels</a> : int,
    <a href="#fld-melfilterbank.samplerate">sampleRate</a> : int,
    <a href="#fld-melfilterbank.fmin">fmin</a> : real,
    <a href="#fld-melfilterbank.fmax">fmax</a> : real,
    <a href="#fld-melfilterbank.scale">scale</a> : mel_scale
  } -&gt; real Tensor.t
  val <a href="#val-stft">stft</a> : {
    <a href="#fld-stft.nfft">nFft</a> : int,
    <a href="#fld-stft.hoplength">hopLength</a> : int,
    <a href="#fld-stft.winlength">winLength</a> : int,
    <a href="#fld-stft.window">window</a> : window_kind,
    <a href="#fld-stft.center">center</a> : bool
  } -&gt; Audio.t -&gt; TensorDtype.complex128 Tensor.t
  val <a href="#val-stftwithlimits">stftWithLimits</a> : SpeechLimits.t -&gt; {
    <a href="#fld-stftwithlimits.nfft">nFft</a> : int,
    <a href="#fld-stftwithlimits.hoplength">hopLength</a> : int,
    <a href="#fld-stftwithlimits.winlength">winLength</a> : int,
    <a href="#fld-stftwithlimits.window">window</a> : window_kind,
    <a href="#fld-stftwithlimits.center">center</a> : bool
  } -&gt; Audio.t -&gt; TensorDtype.complex128 Tensor.t
  val <a href="#val-istft">istft</a> : {
    <a href="#fld-istft.hoplength">hopLength</a> : int,
    <a href="#fld-istft.winlength">winLength</a> : int,
    <a href="#fld-istft.window">window</a> : window_kind,
    <a href="#fld-istft.samplerate">sampleRate</a> : int,
    <a href="#fld-istft.center">center</a> : bool
  } -&gt; TensorDtype.complex128 Tensor.t -&gt; Audio.t
  val <a href="#val-griffinlim">griffinLim</a> : {
    <a href="#fld-griffinlim.niter">nIter</a> : int,
    <a href="#fld-griffinlim.hoplength">hopLength</a> : int,
    <a href="#fld-griffinlim.winlength">winLength</a> : int,
    <a href="#fld-griffinlim.window">window</a> : window_kind,
    <a href="#fld-griffinlim.samplerate">sampleRate</a> : int,
    <a href="#fld-griffinlim.seed">seed</a> : Word64.word
  } -&gt; real Tensor.t -&gt; Audio.t
  val <a href="#val-whisperlogmel">whisperLogMel</a> : {<a href="#fld-whisperlogmel.nmels">nMels</a> : int} -&gt; Audio.t -&gt; Real32.real Tensor.t
  val <a href="#val-whisperlogmelwithlimits">whisperLogMelWithLimits</a> : SpeechLimits.t -&gt; {<a href="#fld-whisperlogmelwithlimits.nmels">nMels</a> : int} -&gt; Audio.t -&gt; Real32.real Tensor.t
  val <a href="#val-mfcc">mfcc</a> : {
    <a href="#fld-mfcc.nmels">nMels</a> : int,
    <a href="#fld-mfcc.nmfcc">nMfcc</a> : int,
    <a href="#fld-mfcc.nfft">nFft</a> : int,
    <a href="#fld-mfcc.hoplength">hopLength</a> : int,
    <a href="#fld-mfcc.scale">scale</a> : mel_scale,
    <a href="#fld-mfcc.lifter">lifter</a> : real,
    <a href="#fld-mfcc.deltas">deltas</a> : bool,
    <a href="#fld-mfcc.cmvn">cmvn</a> : bool
  } -&gt; Audio.t -&gt; real Tensor.t
  val <a href="#val-pitchyin">pitchYin</a> : {
    <a href="#fld-pitchyin.framelength">frameLength</a> : int,
    <a href="#fld-pitchyin.hoplength">hopLength</a> : int,
    <a href="#fld-pitchyin.fmin">fmin</a> : real,
    <a href="#fld-pitchyin.fmax">fmax</a> : real,
    <a href="#fld-pitchyin.threshold">threshold</a> : real
  } -&gt; Audio.t -&gt; {f0Hz : real vector, voiced : bool vector}
  val <a href="#val-lpc">lpc</a> : {<a href="#fld-lpc.order">order</a> : int} -&gt; real vector -&gt; {coeffs : real vector, gain : real}
  val <a href="#val-formants">formants</a> : {<a href="#fld-formants.samplerate">sampleRate</a> : int, <a href="#fld-formants.order">order</a> : int} -&gt; real vector -&gt; {freqHz : real, bandwidthHz : real} list
end
</pre>

### <a name="type-window_kind"></a>`window_kind`

```sml
datatype window_kind =
    Hann
  | Hamming
  | Blackman
  | Povey
  | Rect
```

Analysis and synthesis window function shapes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hann"></a>`Hann` |  | Periodic raised-cosine Hann window. |
| <a name="con-hamming"></a>`Hamming` |  | Periodic Hamming window (`0.54 - 0.46 cos`). |
| <a name="con-blackman"></a>`Blackman` |  | Periodic 3-term Blackman window. |
| <a name="con-povey"></a>`Povey` |  | Kaldi Povey window (`Hann(n)^0.85`). |
| <a name="con-rect"></a>`Rect` |  | Rectangular unit boxcar window. |

### <a name="type-mel_scale"></a>`mel_scale`

```sml
datatype mel_scale =
    Slaney
  | Htk
```

Frequency warping scale for Mel filterbanks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-slaney"></a>`Slaney` |  | Auditory Toolbox / librosa / Whisper linear-log Mel scale with area normalization. |
| <a name="con-htk"></a>`Htk` |  | HTK logarithmic Mel scale (`2595 * log10(1 + f / 700)`) with unit peak filters. |

### <a name="val-window"></a>`window`

```sml
val window : window_kind * int -> real vector
```

`window (kind, n)` computes a length-`n` periodic DSP window vector via [`SpectralWindow.window`](../../fft/sig/SPECTRAL_WINDOW.md#val-window).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `n <= 0` or `n > #maxFftSize SpeechLimits.default`.

**Example** `Vector.length (SpeechFeature.window (SpeechFeature.Hann, 8)) = 8`

### <a name="val-melfilterbank"></a>`melFilterbank`

```sml
val melFilterbank : {
  nFft : int,
  nMels : int,
  sampleRate : int,
  fmin : real,
  fmax : real,
  scale : mel_scale
} -> real Tensor.t
```

`melFilterbank cfg` constructs an `[nMels, nFft div 2 + 1]` Mel filterbank matrix via [`Stft.melFilterbank`](../../fft/sig/STFT.md#val-melfilterbank).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid dimensions, sample rate, or frequency bounds.

**Example** `Tensor.shape (SpeechFeature.melFilterbank {nFft = 400, nMels = 80, sampleRate = 16000, fmin = 0.0, fmax = 8000.0, scale = SpeechFeature.Slaney}) = [80, 201]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-melfilterbank.nfft"></a>`nFft` | `int` |  |
| <a name="fld-melfilterbank.nmels"></a>`nMels` | `int` |  |
| <a name="fld-melfilterbank.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-melfilterbank.fmin"></a>`fmin` | `real` |  |
| <a name="fld-melfilterbank.fmax"></a>`fmax` | `real` |  |
| <a name="fld-melfilterbank.scale"></a>`scale` | `mel_scale` |  |

### <a name="val-stft"></a>`stft`

```sml
val stft : {
  nFft : int,
  hopLength : int,
  winLength : int,
  window : window_kind,
  center : bool
} -> Audio.t -> TensorDtype.complex128 Tensor.t
```

`stft cfg audio` computes the `[nFft div 2 + 1, nFrames]` STFT of `audio` via [`Stft.stft`](../../fft/sig/STFT.md#val-stft).

Multi-channel clips are mixed down to mono before framing.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid STFT parameters or exceeded resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stft.nfft"></a>`nFft` | `int` |  |
| <a name="fld-stft.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-stft.winlength"></a>`winLength` | `int` |  |
| <a name="fld-stft.window"></a>`window` | `window_kind` |  |
| <a name="fld-stft.center"></a>`center` | `bool` |  |

### <a name="val-stftwithlimits"></a>`stftWithLimits`

```sml
val stftWithLimits : SpeechLimits.t -> {
  nFft : int,
  hopLength : int,
  winLength : int,
  window : window_kind,
  center : bool
} -> Audio.t -> TensorDtype.complex128 Tensor.t
```

`stftWithLimits lim cfg audio` runs `stft cfg audio` under explicit resource bounds `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid STFT parameters or exceeded `lim` caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stftwithlimits.nfft"></a>`nFft` | `int` |  |
| <a name="fld-stftwithlimits.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-stftwithlimits.winlength"></a>`winLength` | `int` |  |
| <a name="fld-stftwithlimits.window"></a>`window` | `window_kind` |  |
| <a name="fld-stftwithlimits.center"></a>`center` | `bool` |  |

### <a name="val-istft"></a>`istft`

```sml
val istft : {
  hopLength : int,
  winLength : int,
  window : window_kind,
  sampleRate : int,
  center : bool
} -> TensorDtype.complex128 Tensor.t -> Audio.t
```

`istft cfg spec` reconstructs mono [`Audio.t`](../../audio/sig/AUDIO.md#type-t) via COLA overlap-add inverse STFT ([`Stft.istft`](../../fft/sig/STFT.md#val-istft)).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `spec` is not `[nFreqs, nFrames]` or parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-istft.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-istft.winlength"></a>`winLength` | `int` |  |
| <a name="fld-istft.window"></a>`window` | `window_kind` |  |
| <a name="fld-istft.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-istft.center"></a>`center` | `bool` |  |

### <a name="val-griffinlim"></a>`griffinLim`

```sml
val griffinLim : {
  nIter : int,
  hopLength : int,
  winLength : int,
  window : window_kind,
  sampleRate : int,
  seed : Word64.word
} -> real Tensor.t -> Audio.t
```

`griffinLim cfg mag` reconstructs mono [`Audio.t`](../../audio/sig/AUDIO.md#type-t) from magnitude spectrogram `mag`.

Delegates to [`Stft.griffinLim`](../../fft/sig/STFT.md#val-griffinlim) (pre-allocating [`FftPlan`](../../fft/str/FftPlan.md) once outside the iteration loop)
using deterministic Fast Griffin-Lim phase reconstruction seeded by `seed`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `mag` shape or reconstruction parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-griffinlim.niter"></a>`nIter` | `int` |  |
| <a name="fld-griffinlim.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-griffinlim.winlength"></a>`winLength` | `int` |  |
| <a name="fld-griffinlim.window"></a>`window` | `window_kind` |  |
| <a name="fld-griffinlim.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-griffinlim.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-whisperlogmel"></a>`whisperLogMel`

```sml
val whisperLogMel : {nMels : int} -> Audio.t -> Real32.real Tensor.t
```

`whisperLogMel {nMels} audio` computes Whisper-exact `[nMels, 3000]` float32 log-Mel features.

Resamples to 16 kHz mono, pads/trims to 30 s, and applies 400-pt Hann STFT at hop 160.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `nMels <= 0` or `audio` exceeds resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-whisperlogmel.nmels"></a>`nMels` | `int` |  |

### <a name="val-whisperlogmelwithlimits"></a>`whisperLogMelWithLimits`

```sml
val whisperLogMelWithLimits : SpeechLimits.t -> {nMels : int} -> Audio.t -> Real32.real Tensor.t
```

`whisperLogMelWithLimits lim {nMels} audio` runs [`whisperLogMel`](#val-whisperlogmel) enforcing `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `nMels <= 0` or `audio` exceeds `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-whisperlogmelwithlimits.nmels"></a>`nMels` | `int` |  |

### <a name="val-mfcc"></a>`mfcc`

```sml
val mfcc : {
  nMels : int,
  nMfcc : int,
  nFft : int,
  hopLength : int,
  scale : mel_scale,
  lifter : real,
  deltas : bool,
  cmvn : bool
} -> Audio.t -> real Tensor.t
```

`mfcc cfg audio` computes `[nMfcc, nFrames]` (or `[3 * nMfcc, nFrames]`) MFCC features.

Supports HTK/Slaney Mel scales, sinusoidal liftering, CMVN, and delta/delta-delta features.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid MFCC parameters or exceeded resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mfcc.nmels"></a>`nMels` | `int` |  |
| <a name="fld-mfcc.nmfcc"></a>`nMfcc` | `int` |  |
| <a name="fld-mfcc.nfft"></a>`nFft` | `int` |  |
| <a name="fld-mfcc.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-mfcc.scale"></a>`scale` | `mel_scale` |  |
| <a name="fld-mfcc.lifter"></a>`lifter` | `real` |  |
| <a name="fld-mfcc.deltas"></a>`deltas` | `bool` |  |
| <a name="fld-mfcc.cmvn"></a>`cmvn` | `bool` |  |

### <a name="val-pitchyin"></a>`pitchYin`

```sml
val pitchYin : {
  frameLength : int,
  hopLength : int,
  fmin : real,
  fmax : real,
  threshold : real
} -> Audio.t -> {f0Hz : real vector, voiced : bool vector}
```

`pitchYin cfg audio` estimates per-frame fundamental frequency `f0Hz` and `voiced` flags via YIN.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `frameLength`, `hopLength`, `fmin`, `fmax`, or `threshold` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pitchyin.framelength"></a>`frameLength` | `int` |  |
| <a name="fld-pitchyin.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-pitchyin.fmin"></a>`fmin` | `real` |  |
| <a name="fld-pitchyin.fmax"></a>`fmax` | `real` |  |
| <a name="fld-pitchyin.threshold"></a>`threshold` | `real` |  |

### <a name="val-lpc"></a>`lpc`

```sml
val lpc : {order : int} -> real vector -> {coeffs : real vector, gain : real}
```

`lpc {order} frame` solves Levinson-Durbin autocorrelation LPC of order `order`.

Returns `[a1, ..., ap]` for `A(z) = 1 + sum a_k z^-k` and residual `gain = sqrt(E_p)`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `order < 1` or `Vector.length frame <= order`.

**Example** `Vector.length (#coeffs (SpeechFeature.lpc {order = 4} (Vector.fromList [1.0, 0.5, 0.2, ~0.1, 0.0, 0.1]))) = 4`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lpc.order"></a>`order` | `int` |  |

### <a name="val-formants"></a>`formants`

```sml
val formants : {sampleRate : int, order : int} -> real vector -> {freqHz : real, bandwidthHz : real} list
```

`formants {sampleRate, order} frame` extracts sorted `{freqHz, bandwidthHz}` formant poles from LPC roots.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) if `sampleRate <= 0`, `order < 2`, or `Vector.length frame <= order`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formants.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-formants.order"></a>`order` | `int` |  |

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_LIMITS`](../sig/SPEECH_LIMITS.md), [`SPEECH_VAD`](../sig/SPEECH_VAD.md), `STFT`, `SPECTRAL_WINDOW`, `AUDIO`, `TENSOR`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_feature\_sig.sml; do not edit.</sub>
