# signature NLP_VIZ_SPEECH

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_VIZ_SPEECH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_speech\_sig.sml](../../../../lib/nlp/viz/nlp_viz_speech_sig.sml) |

## Synopsis

```sml
signature NLP_VIZ_SPEECH
structure NlpVizSpeech :> NLP_VIZ_SPEECH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpVizSpeech`](../str/NlpVizSpeech.md) | Synchronized multi-tier speech visualization combining time-domain waveform, adaptive VAD spans, dB log-Mel spectrogram heatmap, overlaid YIN F0 contour, and Praat-style word and phoneme time-alignment tiers. | [lib/nlp/viz/nlp\_viz\_speech.sml](../../../../lib/nlp/viz/nlp_viz_speech.sml) |

Synchronized multi-tier speech visualization combining time-domain waveform,
adaptive VAD spans, dB log-Mel spectrogram heatmap, overlaid YIN F0 contour,
and Praat-style word and phoneme time-alignment tiers.

## Contents

[Types](#types) &middot;
[Defaults and acoustic feature helper](#defaults-and-acoustic-feature-helper) &middot;
[Multi-tier speech renderers](#multi-tier-speech-renderers)

## Interface

<pre>
signature NLP_VIZ_SPEECH =
sig
  type <a href="#type-phoneme_span">phoneme_span</a> = {
    <a href="#fld-phoneme_span.label">label</a> : string,
    <a href="#fld-phoneme_span.startsec">startSec</a> : real,
    <a href="#fld-phoneme_span.endsec">endSec</a> : real
  }
  type <a href="#type-speech_config">speech_config</a> = {
    <a href="#fld-speech_config.book">book</a> : FontBook.t,
    <a href="#fld-speech_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-speech_config.widthpt">widthPt</a> : real,
    <a href="#fld-speech_config.title">title</a> : string option,
    <a href="#fld-speech_config.showwaveform">showWaveform</a> : bool,
    <a href="#fld-speech_config.showspectrogram">showSpectrogram</a> : bool,
    <a href="#fld-speech_config.showf0">showF0</a> : bool,
    <a href="#fld-speech_config.showvad">showVad</a> : bool,
    <a href="#fld-speech_config.nfft">nFft</a> : int,
    <a href="#fld-speech_config.hoplength">hopLength</a> : int,
    <a href="#fld-speech_config.nmels">nMels</a> : int,
    <a href="#fld-speech_config.fminhz">fminHz</a> : real,
    <a href="#fld-speech_config.fmaxhz">fmaxHz</a> : real,
    <a href="#fld-speech_config.melscale">melScale</a> : SpeechFeature.mel_scale,
    <a href="#fld-speech_config.pitchrangehz">pitchRangeHz</a> : real * real,
    <a href="#fld-speech_config.vadoptions">vadOptions</a> : SpeechVad.options
  }
  val <a href="#val-defaultspeechconfig">defaultSpeechConfig</a> : FontBook.t -&gt; speech_config
  val <a href="#val-logmelspectrogram">logMelSpectrogram</a> : {
    <a href="#fld-logmelspectrogram.nfft">nFft</a> : int,
    <a href="#fld-logmelspectrogram.hoplength">hopLength</a> : int,
    <a href="#fld-logmelspectrogram.nmels">nMels</a> : int,
    <a href="#fld-logmelspectrogram.fminhz">fminHz</a> : real,
    <a href="#fld-logmelspectrogram.fmaxhz">fmaxHz</a> : real,
    <a href="#fld-logmelspectrogram.scale">scale</a> : SpeechFeature.mel_scale
  } -&gt; Audio.t -&gt; {
    frames : real vector vector,
    durationSec : real,
    minDb : real,
    maxDb : real
  }
  val <a href="#val-speechtodraw">speechToDraw</a> : speech_config -&gt; {
    <a href="#fld-speechtodraw.audio">audio</a> : Audio.t,
    <a href="#fld-speechtodraw.transcript">transcript</a> : SpeechTranscript.t option,
    <a href="#fld-speechtodraw.phonemes">phonemes</a> : phoneme_span list
  } -&gt; Draw.scene
  val <a href="#val-speechtopanel">speechToPanel</a> : speech_config -&gt; {
    <a href="#fld-speechtopanel.audio">audio</a> : Audio.t,
    <a href="#fld-speechtopanel.transcript">transcript</a> : SpeechTranscript.t option,
    <a href="#fld-speechtopanel.phonemes">phonemes</a> : phoneme_span list
  } -&gt; VizFigure.panel
  val <a href="#val-speechtosvg">speechToSvg</a> : speech_config -&gt; {
    <a href="#fld-speechtosvg.audio">audio</a> : Audio.t,
    <a href="#fld-speechtosvg.transcript">transcript</a> : SpeechTranscript.t option,
    <a href="#fld-speechtosvg.phonemes">phonemes</a> : phoneme_span list
  } -&gt; Svg.document
end
</pre>

## Types

### <a name="type-phoneme_span"></a>`phoneme_span`

```sml
type phoneme_span = {
  label : string,
  startSec : real,
  endSec : real
}
```

Time-aligned phoneme interval for Praat-style alignment tier rendering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phoneme_span.label"></a>`label` | `string` | IPA, ARPAbet, or X-SAMPA phoneme label. |
| <a name="fld-phoneme_span.startsec"></a>`startSec` | `real` | Interval start time in seconds (`>= 0.0`). |
| <a name="fld-phoneme_span.endsec"></a>`endSec` | `real` | Interval end time in seconds (`>= startSec`). |

### <a name="type-speech_config"></a>`speech_config`

```sml
type speech_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  widthPt : real,
  title : string option,
  showWaveform : bool,
  showSpectrogram : bool,
  showF0 : bool,
  showVad : bool,
  nFft : int,
  hopLength : int,
  nMels : int,
  fminHz : real,
  fmaxHz : real,
  melScale : SpeechFeature.mel_scale,
  pitchRangeHz : real * real,
  vadOptions : SpeechVad.options
}
```

Configuration for synchronized multi-tier speech figures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-speech_config.book"></a>`book` | `FontBook.t` | Font book for axis, tier, and colorbar labels. |
| <a name="fld-speech_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying spectrogram, F0, VAD, and tier colors. |
| <a name="fld-speech_config.widthpt"></a>`widthPt` | `real` | Output canvas width in typographic points. |
| <a name="fld-speech_config.title"></a>`title` | `string option` | Optional diagram heading rendered at the top. |
| <a name="fld-speech_config.showwaveform"></a>`showWaveform` | `bool` | Whether to render the amplitude waveform tier. |
| <a name="fld-speech_config.showspectrogram"></a>`showSpectrogram` | `bool` | Whether to render the dB log-Mel spectrogram tier. |
| <a name="fld-speech_config.showf0"></a>`showF0` | `bool` | Whether to overlay the YIN F0 contour on the spectrogram. |
| <a name="fld-speech_config.showvad"></a>`showVad` | `bool` | Whether to shade `SpeechVad.detect` intervals over the waveform. |
| <a name="fld-speech_config.nfft"></a>`nFft` | `int` | STFT FFT window size in samples (rounded up to power of 2 internally). |
| <a name="fld-speech_config.hoplength"></a>`hopLength` | `int` | STFT frame hop size in samples. |
| <a name="fld-speech_config.nmels"></a>`nMels` | `int` | Number of Mel filterbank bins along the frequency axis. |
| <a name="fld-speech_config.fminhz"></a>`fminHz` | `real` | Lower Mel filterbank frequency cutoff in Hz. |
| <a name="fld-speech_config.fmaxhz"></a>`fmaxHz` | `real` | Upper Mel filterbank frequency cutoff in Hz (`<= sampleRate / 2`). |
| <a name="fld-speech_config.melscale"></a>`melScale` | `SpeechFeature.mel_scale` | Mel frequency warping scale (`Slaney` or `Htk`). |
| <a name="fld-speech_config.pitchrangehz"></a>`pitchRangeHz` | `real * real` | Display vertical range `(f0MinHz, f0MaxHz)` for the F0 contour. |
| <a name="fld-speech_config.vadoptions"></a>`vadOptions` | `SpeechVad.options` | Voice activity detection options used when `showVad = true`. |

## Defaults and acoustic feature helper

### <a name="val-defaultspeechconfig"></a>`defaultSpeechConfig`

```sml
val defaultSpeechConfig : FontBook.t -> speech_config
```

`defaultSpeechConfig book` returns a `520 pt` wide multi-tier speech configuration using [`NlpVizTheme.light`](../sig/NLP_VIZ_THEME.md#val-light).

**Example** `#showSpectrogram (NlpVizSpeech.defaultSpeechConfig (FontBook.default ()))`

### <a name="val-logmelspectrogram"></a>`logMelSpectrogram`

```sml
val logMelSpectrogram : {
  nFft : int,
  hopLength : int,
  nMels : int,
  fminHz : real,
  fmaxHz : real,
  scale : SpeechFeature.mel_scale
} -> Audio.t -> {
  frames : real vector vector,
  durationSec : real,
  minDb : real,
  maxDb : real
}
```

`logMelSpectrogram cfg audio` computes `[nFrames][nMels]` dB log-Mel frames for `audio`.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` if `nFft`, `hopLength`, `nMels`, or frequency bounds are invalid.

**Example** `let val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val r = NlpVizSpeech.logMelSpectrogram {nFft = 256, hopLength = 128, nMels = 32, fminHz = 0.0, fmaxHz = 8000.0, scale = SpeechFeature.Slaney} a in Vector.length (#frames r) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logmelspectrogram.nfft"></a>`nFft` | `int` |  |
| <a name="fld-logmelspectrogram.hoplength"></a>`hopLength` | `int` |  |
| <a name="fld-logmelspectrogram.nmels"></a>`nMels` | `int` |  |
| <a name="fld-logmelspectrogram.fminhz"></a>`fminHz` | `real` |  |
| <a name="fld-logmelspectrogram.fmaxhz"></a>`fmaxHz` | `real` |  |
| <a name="fld-logmelspectrogram.scale"></a>`scale` | `SpeechFeature.mel_scale` |  |

## Multi-tier speech renderers

### <a name="val-speechtodraw"></a>`speechToDraw`

```sml
val speechToDraw : speech_config -> {
  audio : Audio.t,
  transcript : SpeechTranscript.t option,
  phonemes : phoneme_span list
} -> Draw.scene
```

`speechToDraw cfg input` renders a synchronized multi-tier speech [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) for `input`.

Combines waveform with VAD intervals, dB log-Mel spectrogram with overlaid
YIN F0 contour, and Praat-style word and phoneme alignment tiers over a
shared time axis.

**Raises** [`SpeechError.Error`](../../nlp-speech/sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` if `widthPt <= 0.0` or spectrogram parameters are invalid.

![Synchronized 4-tier speech display with waveform, VAD shading, log-Mel spectrogram, YIN F0, and word/phoneme tiers.](../fig/NLP_VIZ_SPEECH-val-speechtodraw-speech-multitier.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val sr = 16000
  val nFrames = 14400
  val twoPi = 2.0 * Math.pi
  fun mkSample (i, _) =
    let
      val t = Real.fromInt i / Real.fromInt sr
      val env =
        if t < 0.04 then 0.0
        else if t < 0.36 then
          let val u = (t - 0.04) / 0.32
          in Math.sin (Math.pi * u) end
        else if t < 0.44 then 0.0
        else if t < 0.84 then
          let val u = (t - 0.44) / 0.40
          in Math.sin (Math.pi * u) end
        else 0.0
      val f0 =
        if t < 0.40 then 145.0 + 35.0 * Math.sin (2.0 * Math.pi * t / 0.36)
        else 175.0 - 45.0 * ((t - 0.44) / 0.40)
      val voiced =
        0.45 * Math.sin (twoPi * f0 * t)
        + 0.32 * Math.sin (twoPi * 3.0 * f0 * t)
        + 0.22 * Math.sin (twoPi * 5.0 * f0 * t)
        + 0.14 * Math.sin (twoPi * 8.0 * f0 * t)
        + 0.08 * Math.sin (twoPi * 12.0 * f0 * t)
      val detNoise = 0.08 * Math.sin (Real.fromInt ((i * 73 + 19) mod 997))
    in
      env * (if t >= 0.44 andalso t <= 0.50 then 2.5 * detNoise + 0.3 * voiced else voiced)
    end
  val audio = Audio.tabulate {
    frames = nFrames, sampleRate = sr, format = Audio.F32,
    layout = Audio.Mono, packing = Audio.Interleaved
  } mkSample
  val tr = SpeechTranscript.fromSegments {
    language = SOME "en",
    segments = [
      {
        id = 0, startSec = 0.04, endSec = 0.36, text = "see",
        speaker = NONE, confidence = SOME 0.96,
        words = [{word = "see", startSec = 0.04, endSec = 0.36, confidence = SOME 0.96}]
      },
      {
        id = 1, startSec = 0.44, endSec = 0.84, text = "speech",
        speaker = NONE, confidence = SOME 0.94,
        words = [{word = "speech", startSec = 0.44, endSec = 0.84, confidence = SOME 0.94}]
      }
    ]
  }
  val phonemes : phoneme_span list = [
    {label = "s", startSec = 0.04, endSec = 0.14},
    {label = "i", startSec = 0.14, endSec = 0.36},
    {label = "s", startSec = 0.44, endSec = 0.51},
    {label = "p", startSec = 0.51, endSec = 0.58},
    {label = "i", startSec = 0.58, endSec = 0.72},
    {label = "t\202\131", startSec = 0.72, endSec = 0.84}
  ]
  val cfg0 = defaultSpeechConfig book
  val cfg : speech_config = {
    book = book,
    theme = #theme cfg0,
    widthPt = 480.0,
    title = SOME "Synchronized Speech Analysis: Waveform, VAD, Log-Mel + F0, Word & Phoneme Tiers",
    showWaveform = true,
    showSpectrogram = true,
    showF0 = true,
    showVad = true,
    nFft = 512,
    hopLength = 160,
    nMels = 48,
    fminHz = 50.0,
    fmaxHz = 8000.0,
    melScale = SpeechFeature.Slaney,
    pitchRangeHz = (60.0, 320.0),
    vadOptions = #vadOptions cfg0
  }
in
  speechToDraw cfg {audio = audio, transcript = SOME tr, phonemes = phonemes}
end
```

</details>

**Example** `let val book = FontBook.default () val a = Audio.silence {frames = 3200, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val sc = NlpVizSpeech.speechToDraw (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-speechtodraw.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-speechtodraw.transcript"></a>`transcript` | `SpeechTranscript.t option` |  |
| <a name="fld-speechtodraw.phonemes"></a>`phonemes` | `phoneme_span list` |  |

### <a name="val-speechtopanel"></a>`speechToPanel`

```sml
val speechToPanel : speech_config -> {
  audio : Audio.t,
  transcript : SpeechTranscript.t option,
  phonemes : phoneme_span list
} -> VizFigure.panel
```

`speechToPanel cfg input` lifts the synchronized multi-tier speech figure into a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

**Example** `let val book = FontBook.default () val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val p = NlpVizSpeech.speechToPanel (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} val comp = VizFigure.compile book (VizFigure.single p) in Vector.length (#panels comp) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-speechtopanel.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-speechtopanel.transcript"></a>`transcript` | `SpeechTranscript.t option` |  |
| <a name="fld-speechtopanel.phonemes"></a>`phonemes` | `phoneme_span list` |  |

### <a name="val-speechtosvg"></a>`speechToSvg`

```sml
val speechToSvg : speech_config -> {
  audio : Audio.t,
  transcript : SpeechTranscript.t option,
  phonemes : phoneme_span list
} -> Svg.document
```

`speechToSvg cfg input` renders the synchronized multi-tier speech figure directly into an [`Svg.document`](../../svg/sig/SVG.md#type-document).

**Example** `let val book = FontBook.default () val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val doc = NlpVizSpeech.speechToSvg (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} in Option.isSome (#viewBox (#root doc)) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-speechtosvg.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-speechtosvg.transcript"></a>`transcript` | `SpeechTranscript.t option` |  |
| <a name="fld-speechtosvg.phonemes"></a>`phonemes` | `phoneme_span list` |  |

## See also

[`NLP_VIZ_THEME`](../sig/NLP_VIZ_THEME.md), [`NLP_VIZ_PARSE`](../sig/NLP_VIZ_PARSE.md), `SPEECH_FEATURE`, `SPEECH_VAD`, `SPEECH_TRANSCRIPT`

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_speech\_sig.sml; do not edit.</sub>
