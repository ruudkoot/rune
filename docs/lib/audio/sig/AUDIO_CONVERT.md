# signature AUDIO_CONVERT

[In-Memory Audio Containers, Format Conversion, and Resampling](../README.md) &rsaquo; Audio and MIDI &rsaquo; **AUDIO_CONVERT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/audio/audio\_convert\_sig.sml](../../../../lib/audio/audio_convert_sig.sml) |

## Synopsis

```sml
signature AUDIO_CONVERT
structure AudioConvert :> AUDIO_CONVERT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AudioConvert`](../str/AudioConvert.md) | Sample-format conversion with deterministic dithering, ITU-R BS.775 channel remixing, and amplitude/mixing utilities (docs/plans/lib/audio.md, M3). | [lib/audio/audio\_convert.sml](../../../../lib/audio/audio_convert.sml) |

Sample-format conversion with deterministic dithering, ITU-R BS.775 channel
remixing, and stateless amplitude/gain/fading/mixing utilities over [`Audio.t`](../sig/AUDIO.md#type-t).

Counterpart to `IMAGE_CONVERT`.

## Contents

[Types](#types) &middot;
[Sample-Format &amp; Packing Conversion](#sample-format--packing-conversion) &middot;
[Channel Remixing (ITU-R BS.775 Downmix / Upmix / Matrix)](#channel-remixing-itu-r-bs775-downmix--upmix--matrix) &middot;
[Stateless Amplitude, Mixing &amp; Trimming Utilities](#stateless-amplitude-mixing--trimming-utilities)

## Interface

<pre>
signature AUDIO_CONVERT =
sig
  datatype <a href="#type-dither">dither</a> =
      <a href="#con-truncate">Truncate</a>
    | <a href="#con-roundnearest">RoundNearest</a>
    | <a href="#con-rpdf">Rpdf</a>
    | <a href="#con-tpdf">Tpdf</a>
    | <a href="#con-tpdfhighpass">TpdfHighPass</a>
  datatype <a href="#type-scale_mode">scale_mode</a> =
      <a href="#con-asymmetricfullscale">AsymmetricFullScale</a>
    | <a href="#con-symmetric">Symmetric</a>
  datatype <a href="#type-fade_curve">fade_curve</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-equalpower">EqualPower</a>
    | <a href="#con-cosine">Cosine</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.format">format</a> : Audio.sample_format,
    <a href="#fld-options.packing">packing</a> : Audio.packing,
    <a href="#fld-options.dither">dither</a> : dither,
    <a href="#fld-options.scale">scale</a> : scale_mode,
    <a href="#fld-options.seed">seed</a> : Word64.word option
  }
  val <a href="#val-convertformat">convertFormat</a> : Audio.sample_format -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-convertwith">convertWith</a> : options -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-remixmatrix">remixMatrix</a> : {<a href="#fld-remixmatrix.layout">layout</a> : Audio.channel_layout, <a href="#fld-remixmatrix.matrix">matrix</a> : real list list} -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-remixchannels">remixChannels</a> : Audio.channel_layout -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-tomono">toMono</a> : Audio.t -&gt; Audio.t
  val <a href="#val-tostereo">toStereo</a> : Audio.t -&gt; Audio.t
  val <a href="#val-applygainlinear">applyGainLinear</a> : real -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-applygaindb">applyGainDb</a> : real -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-normalizepeak">normalizePeak</a> : {<a href="#fld-normalizepeak.targetdbfs">targetDbfs</a> : real} -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-removedcoffset">removeDcOffset</a> : Audio.t -&gt; Audio.t
  val <a href="#val-fadein">fadeIn</a> : {<a href="#fld-fadein.frames">frames</a> : int, <a href="#fld-fadein.curve">curve</a> : fade_curve} -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-fadeout">fadeOut</a> : {<a href="#fld-fadeout.frames">frames</a> : int, <a href="#fld-fadeout.curve">curve</a> : fade_curve} -&gt; Audio.t -&gt; Audio.t
  val <a href="#val-mix">mix</a> : (real * Audio.t) list -&gt; Audio.t
  val <a href="#val-trimsilence">trimSilence</a> : {<a href="#fld-trimsilence.threshold">threshold</a> : real} -&gt; Audio.t -&gt; Audio.t
end
</pre>

## Types

### <a name="type-dither"></a>`dither`

```sml
datatype dither =
    Truncate
  | RoundNearest
  | Rpdf
  | Tpdf
  | TpdfHighPass
```

Quantization and dithering strategy when narrowing precision into an integer PCM format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-truncate"></a>`Truncate` |  | Truncate toward zero without dithering. |
| <a name="con-roundnearest"></a>`RoundNearest` |  | Deterministic nearest-level rounding without dithering. |
| <a name="con-rpdf"></a>`Rpdf` |  | Rectangular PDF dither (`[-0.5, +0.5)` LSB). |
| <a name="con-tpdf"></a>`Tpdf` |  | Triangular PDF dither (`[-1.0, +1.0)` LSB, studio standard). |
| <a name="con-tpdfhighpass"></a>`TpdfHighPass` |  | High-pass TPDF dither with first-order noise-shaping error feedback. |

### <a name="type-scale_mode"></a>`scale_mode`

```sml
datatype scale_mode =
    AsymmetricFullScale
  | Symmetric
```

Integer PCM full-scale mapping convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-asymmetricfullscale"></a>`AsymmetricFullScale` |  | Standard `libsndfile`/FFmpeg scale (`-1.0 = -2^(N-1)`, `+1.0` clamps to `2^(N-1)-1`). |
| <a name="con-symmetric"></a>`Symmetric` |  | Symmetric scale (`+/-1.0 = +/-(2^(N-1)-1)`). |

### <a name="type-fade_curve"></a>`fade_curve`

```sml
datatype fade_curve =
    Linear
  | EqualPower
  | Cosine
```

Fade envelope curve shape for [`fadeIn`](#val-fadein) and [`fadeOut`](#val-fadeout).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  | Linear amplitude ramp `t`. |
| <a name="con-equalpower"></a>`EqualPower` |  | Quarter-sine / quarter-cosine constant-power curve. |
| <a name="con-cosine"></a>`Cosine` |  | Raised-cosine S-curve `0.5 * (1 - cos(pi * t))`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  format : Audio.sample_format,
  packing : Audio.packing,
  dither : dither,
  scale : scale_mode,
  seed : Word64.word option
}
```

Full configuration record for [`convertWith`](#val-convertwith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.format"></a>`format` | `Audio.sample_format` | Target sample format. |
| <a name="fld-options.packing"></a>`packing` | `Audio.packing` | Target channel packing (`Interleaved` or `Planar`). |
| <a name="fld-options.dither"></a>`dither` | `dither` | Quantization / dithering strategy. |
| <a name="fld-options.scale"></a>`scale` | `scale_mode` | Integer PCM scaling convention. |
| <a name="fld-options.seed"></a>`seed` | `Word64.word option` | Optional deterministic PRNG seed (`NONE` uses fixed default seed). |

## Sample-Format &amp; Packing Conversion

### <a name="val-convertformat"></a>`convertFormat`

```sml
val convertFormat : Audio.sample_format -> Audio.t -> Audio.t
```

`convertFormat fmt a` converts `a` to `fmt` preserving packing and channel layout using [`RoundNearest`](#con-roundnearest) and [`AsymmetricFullScale`](#con-asymmetricfullscale).

**Example** `let val a = Audio.tabulate {frames = 4, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} (fn (i, _) => Real.fromInt i * 0.25) val b = convertFormat Audio.S16 a in Audio.sampleFormat b = Audio.S16 andalso Audio.maxSampleDiffF64 (a, b) < 1.0e~4 end`

### <a name="val-convertwith"></a>`convertWith`

```sml
val convertWith : options -> Audio.t -> Audio.t
```

`convertWith opts a` converts `a` with explicit format, packing, dithering, scaling, and optional PRNG seed.

## Channel Remixing (ITU-R BS.775 Downmix / Upmix / Matrix)

### <a name="val-remixmatrix"></a>`remixMatrix`

```sml
val remixMatrix : {layout : Audio.channel_layout, matrix : real list list} -> Audio.t -> Audio.t
```

`remixMatrix {layout, matrix} a` remixes `a` through an explicit `dstChannels x srcChannels` gain matrix.

**Raises** [`Audio.AudioError`](../sig/AUDIO.md#exn-audioerror) (`IncompatibleSpec`) if matrix dimensions do not match `layout` and `Audio.channelCount a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-remixmatrix.layout"></a>`layout` | `Audio.channel_layout` |  |
| <a name="fld-remixmatrix.matrix"></a>`matrix` | `real list list` |  |

### <a name="val-remixchannels"></a>`remixChannels`

```sml
val remixChannels : Audio.channel_layout -> Audio.t -> Audio.t
```

`remixChannels targetLayout a` converts `a` to `targetLayout` using standard ITU-R BS.775 / ATSC A/52 downmix and upmix rules.

Supports `Mono <-> Stereo`, `Quad -> Stereo/Mono`, `Surround51/51Side -> Stereo/Mono`, `Surround71 -> Surround51/Stereo/Mono`, and arbitrary discrete folddowns.

### <a name="val-tomono"></a>`toMono`

```sml
val toMono : Audio.t -> Audio.t
```

`toMono a` mixes `a` down to a `Mono` clip using `remixChannels Audio.Mono`.

### <a name="val-tostereo"></a>`toStereo`

```sml
val toStereo : Audio.t -> Audio.t
```

`toStereo a` converts `a` to a `Stereo` clip using `remixChannels Audio.Stereo`.

## Stateless Amplitude, Mixing &amp; Trimming Utilities

### <a name="val-applygainlinear"></a>`applyGainLinear`

```sml
val applyGainLinear : real -> Audio.t -> Audio.t
```

`applyGainLinear gain a` multiplies every sample of `a` by linear factor `gain`.

### <a name="val-applygaindb"></a>`applyGainDb`

```sml
val applyGainDb : real -> Audio.t -> Audio.t
```

`applyGainDb db a` scales every sample of `a` by `10^(db / 20)`.

### <a name="val-normalizepeak"></a>`normalizePeak`

```sml
val normalizePeak : {targetDbfs : real} -> Audio.t -> Audio.t
```

`normalizePeak {targetDbfs} a` scales `a` so its peak reaches `targetDbfs` (returns `a` unchanged if silent).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalizepeak.targetdbfs"></a>`targetDbfs` | `real` |  |

### <a name="val-removedcoffset"></a>`removeDcOffset`

```sml
val removeDcOffset : Audio.t -> Audio.t
```

`removeDcOffset a` subtracts each channel's arithmetic mean DC offset independently.

### <a name="val-fadein"></a>`fadeIn`

```sml
val fadeIn : {frames : int, curve : fade_curve} -> Audio.t -> Audio.t
```

`fadeIn {frames, curve} a` applies a fade-in ramp over the first `frames` frames of `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fadein.frames"></a>`frames` | `int` |  |
| <a name="fld-fadein.curve"></a>`curve` | `fade_curve` |  |

### <a name="val-fadeout"></a>`fadeOut`

```sml
val fadeOut : {frames : int, curve : fade_curve} -> Audio.t -> Audio.t
```

`fadeOut {frames, curve} a` applies a fade-out ramp over the last `frames` frames of `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fadeout.frames"></a>`frames` | `int` |  |
| <a name="fld-fadeout.curve"></a>`curve` | `fade_curve` |  |

### <a name="val-mix"></a>`mix`

```sml
val mix : (real * Audio.t) list -> Audio.t
```

`mix tracks` sums `(gain, clip)` pairs sharing sample rate and channel count into one clip of length equal to the longest track.

**Raises** [`Audio.AudioError`](../sig/AUDIO.md#exn-audioerror) (`IncompatibleSpec`) if `tracks` is empty or sample rates/channel counts differ.

### <a name="val-trimsilence"></a>`trimSilence`

```sml
val trimSilence : {threshold : real} -> Audio.t -> Audio.t
```

`trimSilence {threshold} a` trims leading and trailing frames whose peak across all channels is `<= threshold`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trimsilence.threshold"></a>`threshold` | `real` |  |

## See also

[`AUDIO`](../sig/AUDIO.md), [`AUDIO_RESAMPLE`](../sig/AUDIO_RESAMPLE.md), `RANDOM`

---

<sub>Generated by runedoc from lib/audio/audio\_convert\_sig.sml; do not edit.</sub>
