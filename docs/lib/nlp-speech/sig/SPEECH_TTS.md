# signature SPEECH_TTS

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_TTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_tts\_sig.sml](../../../../lib/nlp/speech/speech_tts_sig.sml) |

## Synopsis

```sml
signature SPEECH_TTS
structure SpeechTts :> SPEECH_TTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechTts`](../str/SpeechTts.md) | Pure-SML Klatt (1980) cascade/parallel formant TTS, TD-PSOLA diphone concatenative synthesis, SSML rendering, and pluggable TTS backend registry. | [lib/nlp/speech/speech\_tts.sml](../../../../lib/nlp/speech/speech_tts.sml) |

Pure-SML Klatt (1980) cascade/parallel formant TTS, TD-PSOLA diphone
concatenative synthesis, SSML rendering, and pluggable TTS backend registry.

## Interface

<pre>
signature SPEECH_TTS =
sig
  type <a href="#type-voice_params">voice_params</a> = {
    <a href="#fld-voice_params.samplerate">sampleRate</a> : int,
    <a href="#fld-voice_params.basepitchhz">basePitchHz</a> : real,
    <a href="#fld-voice_params.speakingrate">speakingRate</a> : real,
    <a href="#fld-voice_params.pitchrange">pitchRange</a> : real,
    <a href="#fld-voice_params.breathiness">breathiness</a> : real,
    <a href="#fld-voice_params.roughness">roughness</a> : real
  }
  type <a href="#type-tts_backend">tts_backend</a> = {
    <a href="#fld-tts_backend.name">name</a> : string,
    <a href="#fld-tts_backend.synthesize">synthesize</a> : voice_params -&gt; string -&gt; Audio.t option
  }
  type <a href="#type-diphone_unit">diphone_unit</a> = {
    <a href="#fld-diphone_unit.leftipa">leftIpa</a> : string,
    <a href="#fld-diphone_unit.rightipa">rightIpa</a> : string,
    <a href="#fld-diphone_unit.audio">audio</a> : Audio.t,
    <a href="#fld-diphone_unit.epochframes">epochFrames</a> : int vector,
    <a href="#fld-diphone_unit.boundaryframe">boundaryFrame</a> : int
  }
  type <a href="#type-diphone_bank">diphone_bank</a>
  val <a href="#val-defaultvoice">defaultVoice</a> : voice_params
  val <a href="#val-defaultdiphonebank">defaultDiphoneBank</a> : unit -&gt; diphone_bank
  val <a href="#val-makediphonebank">makeDiphoneBank</a> : diphone_unit list -&gt; diphone_bank
  val <a href="#val-synthesizeklattphonemes">synthesizeKlattPhonemes</a> : voice_params -&gt; SpeechPhoneme.phoneme list -&gt; Audio.t
  val <a href="#val-synthesizepsoladiphones">synthesizePsolaDiphones</a> : diphone_bank -&gt; voice_params -&gt; SpeechPhoneme.phoneme list -&gt; Audio.t
  val <a href="#val-synthesizetext">synthesizeText</a> : voice_params -&gt; string -&gt; Audio.t
  val <a href="#val-synthesizessml">synthesizeSsml</a> : voice_params -&gt; SpeechSsml.document -&gt; Audio.t
  val <a href="#val-purebackend">pureBackend</a> : tts_backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; tts_backend
  val <a href="#val-registerbackend">registerBackend</a> : tts_backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : tts_backend -&gt; (unit -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-voice_params"></a>`voice_params`

```sml
type voice_params = {
  sampleRate : int,
  basePitchHz : real,
  speakingRate : real,
  pitchRange : real,
  breathiness : real,
  roughness : real
}
```

Acoustic voice and prosody synthesis configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voice_params.samplerate"></a>`sampleRate` | `int` | Output sample rate in Hz (`8000..48000`, default `16000`). |
| <a name="fld-voice_params.basepitchhz"></a>`basePitchHz` | `real` | Baseline fundamental frequency F0 in Hz (`40.0..500.0`). |
| <a name="fld-voice_params.speakingrate"></a>`speakingRate` | `real` | Speaking rate multiplier (`1.0` \= normal, `> 1.0` faster). |
| <a name="fld-voice_params.pitchrange"></a>`pitchRange` | `real` | F0 intonation excursion multiplier (`>= 0.0`, `1.0` \= normal). |
| <a name="fld-voice_params.breathiness"></a>`breathiness` | `real` | Glottal aspiration mixing factor in `[0.0, 1.0]`. |
| <a name="fld-voice_params.roughness"></a>`roughness` | `real` | Glottal cycle jitter/shimmer factor in `[0.0, 1.0]`. |

### <a name="type-tts_backend"></a>`tts_backend`

```sml
type tts_backend = {
  name : string,
  synthesize : voice_params -> string -> Audio.t option
}
```

Pluggable external or neural TTS backend hook.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tts_backend.name"></a>`name` | `string` |  |
| <a name="fld-tts_backend.synthesize"></a>`synthesize` | `voice_params -> string -> Audio.t option` |  |

### <a name="type-diphone_unit"></a>`diphone_unit`

```sml
type diphone_unit = {
  leftIpa : string,
  rightIpa : string,
  audio : Audio.t,
  epochFrames : int vector,
  boundaryFrame : int
}
```

Recorded or synthesized diphone unit with pitch-epoch marks for TD-PSOLA.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diphone_unit.leftipa"></a>`leftIpa` | `string` |  |
| <a name="fld-diphone_unit.rightipa"></a>`rightIpa` | `string` |  |
| <a name="fld-diphone_unit.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-diphone_unit.epochframes"></a>`epochFrames` | `int vector` |  |
| <a name="fld-diphone_unit.boundaryframe"></a>`boundaryFrame` | `int` |  |

### <a name="type-diphone_bank"></a>`diphone_bank`

```sml
type diphone_bank
```

Indexed diphone inventory for TD-PSOLA concatenative synthesis.

### <a name="val-defaultvoice"></a>`defaultVoice`

```sml
val defaultVoice : voice_params
```

Default 16 kHz voice (`125.0 Hz` F0, `1.0` speaking rate, `1.0` pitch range).

**Example** `#sampleRate SpeechTts.defaultVoice = 16000`

### <a name="val-defaultdiphonebank"></a>`defaultDiphoneBank`

```sml
val defaultDiphoneBank : unit -> diphone_bank
```

`defaultDiphoneBank ()` returns a demand-populated TD-PSOLA diphone bank.

**Example** `Audio.sampleRate (SpeechTts.synthesizePsolaDiphones (SpeechTts.defaultDiphoneBank ()) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "ba")) = 16000`

### <a name="val-makediphonebank"></a>`makeDiphoneBank`

```sml
val makeDiphoneBank : diphone_unit list -> diphone_bank
```

`makeDiphoneBank units` indexes custom [`diphone_unit`](#type-diphone_unit) recordings into a [`diphone_bank`](#type-diphone_bank).

**Example** `Audio.frameCount (SpeechTts.synthesizePsolaDiphones (SpeechTts.makeDiphoneBank []) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "a")) > 0`

### <a name="val-synthesizeklattphonemes"></a>`synthesizeKlattPhonemes`

```sml
val synthesizeKlattPhonemes : voice_params -> SpeechPhoneme.phoneme list -> Audio.t
```

`synthesizeKlattPhonemes voice ps` synthesizes mono [`Audio.t`](../../audio/sig/AUDIO.md#type-t) from `ps` via Klatt (1980) formant synthesis.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` or `LimitExceeded` on invalid `voice` parameters.

**Example** `Audio.frameCount (SpeechTts.synthesizeKlattPhonemes SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "a")) > 0`

### <a name="val-synthesizepsoladiphones"></a>`synthesizePsolaDiphones`

```sml
val synthesizePsolaDiphones : diphone_bank -> voice_params -> SpeechPhoneme.phoneme list -> Audio.t
```

`synthesizePsolaDiphones bank voice ps` synthesizes `ps` via TD-PSOLA pitch-epoch overlap-add.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid `voice` parameters.

**Example** `Audio.frameCount (SpeechTts.synthesizePsolaDiphones (SpeechTts.defaultDiphoneBank ()) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "i")) > 0`

### <a name="val-synthesizetext"></a>`synthesizeText`

```sml
val synthesizeText : voice_params -> string -> Audio.t
```

`synthesizeText voice text` normalizes `text`, converts to phonemes, and synthesizes speech.

Consults registered [`tts_backend`](#type-tts_backend) hooks before falling back to Klatt synthesis.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid `voice` parameters or backend failure.

**Example** `Audio.frameCount (SpeechTts.synthesizeText SpeechTts.defaultVoice "hello") > 0`

### <a name="val-synthesizessml"></a>`synthesizeSsml`

```sml
val synthesizeSsml : voice_params -> SpeechSsml.document -> Audio.t
```

`synthesizeSsml voice doc` renders parsed SSML `doc` with prosody, breaks, and phoneme overrides.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid `voice` parameters.

**Example** `Audio.frameCount (SpeechTts.synthesizeSsml SpeechTts.defaultVoice (SpeechSsml.parse "<speak>hello</speak>")) > 0`

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : tts_backend
```

Built-in pure-SML Klatt/PSOLA backend whose `synthesize` hook declines (`NONE`).

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> tts_backend
```

`currentBackend ()` returns the currently active TTS backend.

**Example** `#name (SpeechTts.currentBackend ()) = "pure-sml"`

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : tts_backend -> unit
```

`registerBackend backend` sets the global active TTS backend to `backend`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : tts_backend -> (unit -> 'a) -> 'a
```

`withBackend backend f` runs `f ()` with `backend` active, restoring the prior backend on return or raise.

**Example** `SpeechTts.withBackend {name = "test", synthesize = fn _ => fn _ => NONE} (fn () => Audio.frameCount (SpeechTts.synthesizeText SpeechTts.defaultVoice "hi") > 0)`

## See also

[`SPEECH_PHONEME`](../sig/SPEECH_PHONEME.md), [`SPEECH_G2P`](../sig/SPEECH_G2P.md), [`SPEECH_SSML`](../sig/SPEECH_SSML.md), `AUDIO`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_tts\_sig.sml; do not edit.</sub>
