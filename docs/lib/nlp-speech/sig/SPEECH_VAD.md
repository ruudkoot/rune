# signature SPEECH_VAD

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_VAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_vad\_sig.sml](../../../../lib/nlp/speech/speech_vad_sig.sml) |

## Synopsis

```sml
signature SPEECH_VAD
structure SpeechVad :> SPEECH_VAD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechVad`](../str/SpeechVad.md) | Multi-feature adaptive voice activity detection (VAD) over Audio.t. | [lib/nlp/speech/speech\_vad.sml](../../../../lib/nlp/speech/speech_vad.sml) |

Multi-feature adaptive voice activity detection (VAD) over [`Audio.t`](../../audio/sig/AUDIO.md#type-t).

Combines short-time energy, zero-crossing rate, Wiener spectral flatness,
and an adaptive noise floor with onset/hangover hysteresis.

## Interface

<pre>
signature SPEECH_VAD =
sig
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.framems">frameMs</a> : int,
    <a href="#fld-options.hopms">hopMs</a> : int,
    <a href="#fld-options.energythresholddb">energyThresholdDb</a> : real,
    <a href="#fld-options.flatnessmax">flatnessMax</a> : real,
    <a href="#fld-options.zcrmin">zcrMin</a> : real,
    <a href="#fld-options.zcrmax">zcrMax</a> : real,
    <a href="#fld-options.onsetframes">onsetFrames</a> : int,
    <a href="#fld-options.hangoverframes">hangoverFrames</a> : int,
    <a href="#fld-options.minspeechms">minSpeechMs</a> : int,
    <a href="#fld-options.minsilencems">minSilenceMs</a> : int
  }
  type <a href="#type-segment">segment</a> = {
    <a href="#fld-segment.startsec">startSec</a> : real,
    <a href="#fld-segment.endsec">endSec</a> : real,
    <a href="#fld-segment.startframe">startFrame</a> : int,
    <a href="#fld-segment.endframe">endFrame</a> : int,
    <a href="#fld-segment.meanenergydb">meanEnergyDb</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-framemask">frameMask</a> : options -&gt; Audio.t -&gt; {
    <a href="#fld-framemask.active">active</a> : bool vector,
    <a href="#fld-framemask.hopsec">hopSec</a> : real,
    <a href="#fld-framemask.frameenergydb">frameEnergyDb</a> : real vector
  }
  val <a href="#val-detect">detect</a> : options -&gt; Audio.t -&gt; segment list
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {
  frameMs : int,
  hopMs : int,
  energyThresholdDb : real,
  flatnessMax : real,
  zcrMin : real,
  zcrMax : real,
  onsetFrames : int,
  hangoverFrames : int,
  minSpeechMs : int,
  minSilenceMs : int
}
```

Configuration for multi-feature adaptive voice activity detection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.framems"></a>`frameMs` | `int` | Analysis frame length in milliseconds (`> 0`). |
| <a name="fld-options.hopms"></a>`hopMs` | `int` | Frame hop size in milliseconds (`> 0`). |
| <a name="fld-options.energythresholddb"></a>`energyThresholdDb` | `real` | Minimum dB margin above adaptive noise floor. |
| <a name="fld-options.flatnessmax"></a>`flatnessMax` | `real` | Maximum Wiener spectral flatness (`0..1`) for speech frames. |
| <a name="fld-options.zcrmin"></a>`zcrMin` | `real` | Minimum zero-crossing rate (`0..1`) for active frames. |
| <a name="fld-options.zcrmax"></a>`zcrMax` | `real` | Maximum zero-crossing rate (`0..1`) before rejecting broadband hiss. |
| <a name="fld-options.onsetframes"></a>`onsetFrames` | `int` | Consecutive raw-active frames needed to enter speech state. |
| <a name="fld-options.hangoverframes"></a>`hangoverFrames` | `int` | Trailing inactive frames held active before leaving speech state. |
| <a name="fld-options.minspeechms"></a>`minSpeechMs` | `int` | Minimum retained speech segment duration in milliseconds. |
| <a name="fld-options.minsilencems"></a>`minSilenceMs` | `int` | Minimum silence gap in milliseconds before splitting segments. |

### <a name="type-segment"></a>`segment`

```sml
type segment = {
  startSec : real,
  endSec : real,
  startFrame : int,
  endFrame : int,
  meanEnergyDb : real
}
```

Timestamped detected speech interval in seconds and sample frames.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment.startsec"></a>`startSec` | `real` | Segment start time in seconds. |
| <a name="fld-segment.endsec"></a>`endSec` | `real` | Segment end time in seconds. |
| <a name="fld-segment.startframe"></a>`startFrame` | `int` | Segment start sample index (`>= 0`). |
| <a name="fld-segment.endframe"></a>`endFrame` | `int` | Segment exclusive end sample index. |
| <a name="fld-segment.meanenergydb"></a>`meanEnergyDb` | `real` | Arithmetic mean frame energy in dBFS over the segment. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default VAD parameters tuned for conversational speech (`30 ms` frame, `10 ms` hop).

**Example** `#frameMs SpeechVad.defaultOptions = 30 andalso #hopMs SpeechVad.defaultOptions = 10`

### <a name="val-framemask"></a>`frameMask`

```sml
val frameMask : options -> Audio.t -> {
  active : bool vector,
  hopSec : real,
  frameEnergyDb : real vector
}
```

`frameMask opts audio` returns per-frame speech activity, hop duration in seconds, and frame dBFS energy.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid options or if `audio` exceeds resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-framemask.active"></a>`active` | `bool vector` |  |
| <a name="fld-framemask.hopsec"></a>`hopSec` | `real` |  |
| <a name="fld-framemask.frameenergydb"></a>`frameEnergyDb` | `real vector` |  |

### <a name="val-detect"></a>`detect`

```sml
val detect : options -> Audio.t -> segment list
```

`detect opts audio` returns hysteresis-smoothed, merged timestamped speech segments.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) on invalid options or if `audio` exceeds resource limits.

**Example** `null (SpeechVad.detect SpeechVad.defaultOptions (Audio.silence {frames = 3200, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}))`

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_FEATURE`](../sig/SPEECH_FEATURE.md), `AUDIO`

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_vad\_sig.sml; do not edit.</sub>
