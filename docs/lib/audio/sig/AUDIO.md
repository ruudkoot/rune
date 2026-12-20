# signature AUDIO

[In-Memory Audio Containers, Format Conversion, and Resampling](../README.md) &rsaquo; Audio and MIDI &rsaquo; **AUDIO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 81 of 81 entries documented |
| Tests | not listed |
| Source | [lib/audio/audio\_sig.sml](../../../../lib/audio/audio_sig.sml) |

## Synopsis

```sml
signature AUDIO
structure Audio :> AUDIO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Audio`](../str/Audio.md) | Immutable unboxed strided audio buffers, scoped mutable sample buffers, lossless frame/channel operations, and signal metrics (docs/plans/lib/audio.md, M2). | [lib/audio/audio.sml](../../../../lib/audio/audio.sml) |

Immutable unboxed strided audio buffers, scoped mutable sample buffers,
orthogonal sample-format, packing, and speaker-layout descriptors, lossless
discrete frame/channel operations, and signal quality metrics.

Counterpart to `IMAGE`: each [`Audio.t`](#type-t) stores samples in a contiguous unboxed
[`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) with explicit byte `offset` and `planeStride`, enabling
O(1) zero-copy [`sliceFrames`](#val-sliceframes) for [`Interleaved`](#con-interleaved) buffers and O(1) zero-copy
[`extractChannel`](#val-extractchannel) for [`Planar`](#con-planar) buffers. Multi-byte PCM and IEEE-754 formats
are stored in little-endian byte order.

## Contents

[Types](#types) &middot;
[Format, Layout, and Timing Queries](#format-layout-and-timing-queries) &middot;
[Construction and Raw Byte Access](#construction-and-raw-byte-access) &middot;
[Sample Access and Pure Functional Traversal](#sample-access-and-pure-functional-traversal) &middot;
[Lossless Discrete Structural Operations](#lossless-discrete-structural-operations) &middot;
[Signal Metrics](#signal-metrics) &middot;
[Scoped Mutable Sample Buffer](#scoped-mutable-sample-buffer)

## Interface

<pre>
signature AUDIO =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-sample_format">sample_format</a> =
      <a href="#con-u8">U8</a>
    | <a href="#con-s8">S8</a>
    | <a href="#con-s16">S16</a>
    | <a href="#con-s24">S24</a>
    | <a href="#con-s24in32">S24In32</a>
    | <a href="#con-s32">S32</a>
    | <a href="#con-f32">F32</a>
    | <a href="#con-f64">F64</a>
  datatype <a href="#type-packing">packing</a> =
      <a href="#con-interleaved">Interleaved</a>
    | <a href="#con-planar">Planar</a>
  datatype <a href="#type-speaker">speaker</a> =
      <a href="#con-frontleft">FrontLeft</a> | <a href="#con-frontright">FrontRight</a> | <a href="#con-frontcenter">FrontCenter</a> | <a href="#con-lowfrequency">LowFrequency</a>
    | <a href="#con-backleft">BackLeft</a> | <a href="#con-backright">BackRight</a> | <a href="#con-frontleftofcenter">FrontLeftOfCenter</a> | <a href="#con-frontrightofcenter">FrontRightOfCenter</a>
    | <a href="#con-backcenter">BackCenter</a> | <a href="#con-sideleft">SideLeft</a> | <a href="#con-sideright">SideRight</a> | <a href="#con-topcenter">TopCenter</a>
    | <a href="#con-topfrontleft">TopFrontLeft</a> | <a href="#con-topfrontcenter">TopFrontCenter</a> | <a href="#con-topfrontright">TopFrontRight</a>
    | <a href="#con-topbackleft">TopBackLeft</a> | <a href="#con-topbackcenter">TopBackCenter</a> | <a href="#con-topbackright">TopBackRight</a>
    | <a href="#con-unknownspeaker">UnknownSpeaker</a>
  datatype <a href="#type-channel_layout">channel_layout</a> =
      <a href="#con-mono">Mono</a>
    | <a href="#con-stereo">Stereo</a>
    | <a href="#con-quad">Quad</a>
    | <a href="#con-surround51">Surround51</a>
    | <a href="#con-surround51side">Surround51Side</a>
    | <a href="#con-surround71">Surround71</a>
    | <a href="#con-customspeakers">CustomSpeakers</a> of speaker list
    | <a href="#con-discrete">Discrete</a> of int
  type <a href="#type-frame_range">frame_range</a> = {
    <a href="#fld-frame_range.start">start</a> : int,
    <a href="#fld-frame_range.length">length</a> : int
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidsamplerate">InvalidSampleRate</a>
    | <a href="#con-invalidchannellayout">InvalidChannelLayout</a>
    | <a href="#con-invalidframecount">InvalidFrameCount</a>
    | <a href="#con-invalidstride">InvalidStride</a>
    | <a href="#con-invalidbuffersize">InvalidBufferSize</a>
    | <a href="#con-incompatiblespec">IncompatibleSpec</a>
    | <a href="#con-outofbounds">OutOfBounds</a>
  exception <a href="#exn-audioerror">AudioError</a> of {<a href="#fld-audioerror.code">code</a> : error_code, <a href="#fld-audioerror.message">message</a> : string}
  val <a href="#val-framecount">frameCount</a> : t -&gt; int
  val <a href="#val-samplerate">sampleRate</a> : t -&gt; int
  val <a href="#val-sampleformat">sampleFormat</a> : t -&gt; sample_format
  val <a href="#val-channellayout">channelLayout</a> : t -&gt; channel_layout
  val <a href="#val-channelcount">channelCount</a> : t -&gt; int
  val <a href="#val-packing">packing</a> : t -&gt; packing
  val <a href="#val-bytespersample">bytesPerSample</a> : sample_format -&gt; int
  val <a href="#val-bitspersample">bitsPerSample</a> : sample_format -&gt; int
  val <a href="#val-isfloatformat">isFloatFormat</a> : sample_format -&gt; bool
  val <a href="#val-bytesperframe">bytesPerFrame</a> : t -&gt; int
  val <a href="#val-layoutchannelcount">layoutChannelCount</a> : channel_layout -&gt; int
  val <a href="#val-speakersof">speakersOf</a> : channel_layout -&gt; speaker list
  val <a href="#val-speakermask">speakerMask</a> : channel_layout -&gt; Word32.word
  val <a href="#val-layoutfrommask">layoutFromMask</a> : int * Word32.word -&gt; channel_layout
  val <a href="#val-defaultlayout">defaultLayout</a> : int -&gt; channel_layout
  val <a href="#val-iscompact">isCompact</a> : t -&gt; bool
  val <a href="#val-durationrational">durationRational</a> : t -&gt; Rational.t
  val <a href="#val-durationseconds">durationSeconds</a> : t -&gt; real
  val <a href="#val-timetoframe">timeToFrame</a> : int * real -&gt; int
  val <a href="#val-frametotime">frameToTime</a> : int * int -&gt; real
  val <a href="#val-silence">silence</a> : {
    <a href="#fld-silence.frames">frames</a> : int, <a href="#fld-silence.samplerate">sampleRate</a> : int, <a href="#fld-silence.format">format</a> : sample_format,
    <a href="#fld-silence.layout">layout</a> : channel_layout, <a href="#fld-silence.packing">packing</a> : packing
  } -&gt; t
  val <a href="#val-frombytes">fromBytes</a> : {
    <a href="#fld-frombytes.frames">frames</a> : int, <a href="#fld-frombytes.samplerate">sampleRate</a> : int, <a href="#fld-frombytes.format">format</a> : sample_format,
    <a href="#fld-frombytes.layout">layout</a> : channel_layout, <a href="#fld-frombytes.packing">packing</a> : packing,
    <a href="#fld-frombytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-fromstridedbytes">fromStridedBytes</a> : {
    <a href="#fld-fromstridedbytes.frames">frames</a> : int, <a href="#fld-fromstridedbytes.offset">offset</a> : int, <a href="#fld-fromstridedbytes.planestride">planeStride</a> : int,
    <a href="#fld-fromstridedbytes.samplerate">sampleRate</a> : int, <a href="#fld-fromstridedbytes.format">format</a> : sample_format,
    <a href="#fld-fromstridedbytes.layout">layout</a> : channel_layout, <a href="#fld-fromstridedbytes.packing">packing</a> : packing,
    <a href="#fld-fromstridedbytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-rawbytes">rawBytes</a> : t -&gt; {<a href="#fld-rawbytes.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-rawbytes.offset">offset</a> : int, <a href="#fld-rawbytes.planestride">planeStride</a> : int}
  val <a href="#val-tocompactbytes">toCompactBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-frameslice">frameSlice</a> : t * frame_range -&gt; Word8VectorSlice.slice
  val <a href="#val-channelplaneslice">channelPlaneSlice</a> : t * int -&gt; Word8VectorSlice.slice
  val <a href="#val-getsamplef64">getSampleF64</a> : t * int * int -&gt; real
  val <a href="#val-getframef64">getFrameF64</a> : t * int -&gt; real vector
  val <a href="#val-getsamples16">getSampleS16</a> : t * int * int -&gt; int
  val <a href="#val-tabulate">tabulate</a> : {
    <a href="#fld-tabulate.frames">frames</a> : int, <a href="#fld-tabulate.samplerate">sampleRate</a> : int, <a href="#fld-tabulate.format">format</a> : sample_format,
    <a href="#fld-tabulate.layout">layout</a> : channel_layout, <a href="#fld-tabulate.packing">packing</a> : packing
  } -&gt; (int * int -&gt; real) -&gt; t
  val <a href="#val-mapsamples">mapSamples</a> : (int * int * real -&gt; real) -&gt; t -&gt; t
  val <a href="#val-foldframes">foldFrames</a> : (int * real vector * 'a -&gt; 'a) -&gt; 'a -&gt; t -&gt; 'a
  val <a href="#val-sliceframes">sliceFrames</a> : t * frame_range -&gt; t
  val <a href="#val-cropframes">cropFrames</a> : t * frame_range -&gt; t
  val <a href="#val-concat">concat</a> : t list -&gt; t
  val <a href="#val-reverse">reverse</a> : t -&gt; t
  val <a href="#val-extractchannel">extractChannel</a> : t * int -&gt; t
  val <a href="#val-splitchannels">splitChannels</a> : t -&gt; t vector
  val <a href="#val-mergechannels">mergeChannels</a> : {<a href="#fld-mergechannels.layout">layout</a> : channel_layout, <a href="#fld-mergechannels.channels">channels</a> : t list} -&gt; t
  val <a href="#val-repack">repack</a> : packing -&gt; t -&gt; t
  val <a href="#val-retagsamplerate">retagSampleRate</a> : int -&gt; t -&gt; t
  val <a href="#val-retagchannellayout">retagChannelLayout</a> : channel_layout -&gt; t -&gt; t
  val <a href="#val-peakamplitude">peakAmplitude</a> : t -&gt; real
  val <a href="#val-peakdbfs">peakDbfs</a> : t -&gt; real
  val <a href="#val-rms">rms</a> : t -&gt; real
  val <a href="#val-rmsdbfs">rmsDbfs</a> : t -&gt; real
  val <a href="#val-dcoffset">dcOffset</a> : t * int -&gt; real
  val <a href="#val-issilent">isSilent</a> : {<a href="#fld-issilent.threshold">threshold</a> : real} -&gt; t -&gt; bool
  val <a href="#val-clippedcount">clippedCount</a> : t -&gt; int
  val <a href="#val-snrdb">snrDb</a> : t * t -&gt; real
  val <a href="#val-psnrdb">psnrDb</a> : t * t -&gt; real
  val <a href="#val-maxsampledifff64">maxSampleDiffF64</a> : t * t -&gt; real
  structure <a href="#str-buffer">Buffer</a> :
  sig
    type <a href="#type-buffer.buffer">buffer</a>
    val <a href="#val-buffer.create">create</a> : {
      <a href="#fld-buffer.create.frames">frames</a> : int, <a href="#fld-buffer.create.samplerate">sampleRate</a> : int, <a href="#fld-buffer.create.format">format</a> : sample_format,
      <a href="#fld-buffer.create.layout">layout</a> : channel_layout, <a href="#fld-buffer.create.packing">packing</a> : packing
    } -&gt; buffer
    val <a href="#val-buffer.fromaudio">fromAudio</a> : t -&gt; buffer
    val <a href="#val-buffer.withbuffer">withBuffer</a> : {
      <a href="#fld-buffer.withbuffer.frames">frames</a> : int, <a href="#fld-buffer.withbuffer.samplerate">sampleRate</a> : int, <a href="#fld-buffer.withbuffer.format">format</a> : sample_format,
      <a href="#fld-buffer.withbuffer.layout">layout</a> : channel_layout, <a href="#fld-buffer.withbuffer.packing">packing</a> : packing
    } -&gt; (buffer -&gt; unit) -&gt; t
    val <a href="#val-buffer.snapshot">snapshot</a> : buffer -&gt; t
    val <a href="#val-buffer.framecount">frameCount</a> : buffer -&gt; int
    val <a href="#val-buffer.samplerate">sampleRate</a> : buffer -&gt; int
    val <a href="#val-buffer.sampleformat">sampleFormat</a> : buffer -&gt; sample_format
    val <a href="#val-buffer.channellayout">channelLayout</a> : buffer -&gt; channel_layout
    val <a href="#val-buffer.channelcount">channelCount</a> : buffer -&gt; int
    val <a href="#val-buffer.packing">packing</a> : buffer -&gt; packing
    val <a href="#val-buffer.rawarray">rawArray</a> : buffer -&gt; {<a href="#fld-buffer.rawarray.bytes">bytes</a> : Word8Array.array, <a href="#fld-buffer.rawarray.offset">offset</a> : int, <a href="#fld-buffer.rawarray.planestride">planeStride</a> : int}
    val <a href="#val-buffer.getsamplef64">getSampleF64</a> : buffer * int * int -&gt; real
    val <a href="#val-buffer.setsamplef64">setSampleF64</a> : buffer * int * int * real -&gt; unit
    val <a href="#val-buffer.getsamples16">getSampleS16</a> : buffer * int * int -&gt; int
    val <a href="#val-buffer.setsamples16">setSampleS16</a> : buffer * int * int * int -&gt; unit
    val <a href="#val-buffer.fillsilence">fillSilence</a> : buffer -&gt; unit
    val <a href="#val-buffer.copyframerangefrom">copyFrameRangeFrom</a> : buffer * int * Word8VectorSlice.slice -&gt; unit
    val <a href="#val-buffer.mixinto">mixInto</a> : {<a href="#fld-buffer.mixinto.dst">dst</a> : buffer, <a href="#fld-buffer.mixinto.dstframe">dstFrame</a> : int, <a href="#fld-buffer.mixinto.gain">gain</a> : real, <a href="#fld-buffer.mixinto.src">src</a> : t} -&gt; unit
  end
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable, validated audio clip backed by an unboxed byte vector.

### <a name="type-sample_format"></a>`sample_format`

```sml
datatype sample_format =
    U8
  | S8
  | S16
  | S24
  | S24In32
  | S32
  | F32
  | F64
```

Unboxed per-sample byte storage format (little-endian for multi-byte types).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-u8"></a>`U8` |  | 1-byte unsigned 8-bit PCM (`0..255`, silence `128`). |
| <a name="con-s8"></a>`S8` |  | 1-byte signed two's-complement 8-bit PCM (`~128..127`). |
| <a name="con-s16"></a>`S16` |  | 2-byte LE signed 16-bit PCM (`~32768..32767`). |
| <a name="con-s24"></a>`S24` |  | 3-byte LE packed signed 24-bit PCM (`~8388608..8388607`). |
| <a name="con-s24in32"></a>`S24In32` |  | 4-byte LE container with 24-bit MSB-aligned signed PCM (low byte `0`). |
| <a name="con-s32"></a>`S32` |  | 4-byte LE signed 32-bit PCM (`~2147483648..2147483647`). |
| <a name="con-f32"></a>`F32` |  | 4-byte LE IEEE-754 binary32 float (nominal `[-1.0, +1.0]`). |
| <a name="con-f64"></a>`F64` |  | 8-byte LE IEEE-754 binary64 double (nominal `[-1.0, +1.0]`). |

### <a name="type-packing"></a>`packing`

```sml
datatype packing =
    Interleaved
  | Planar
```

Channel sample arrangement in memory.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interleaved"></a>`Interleaved` |  | Frame-major: `[f0c0, f0c1, ..., f1c0, f1c1, ...]`. |
| <a name="con-planar"></a>`Planar` |  | Channel-major: `[ch0: f0..f(N-1), ch1: f0..f(N-1), ...]`. |

### <a name="type-speaker"></a>`speaker`

```sml
datatype speaker =
    FrontLeft | FrontRight | FrontCenter | LowFrequency
  | BackLeft | BackRight | FrontLeftOfCenter | FrontRightOfCenter
  | BackCenter | SideLeft | SideRight | TopCenter
  | TopFrontLeft | TopFrontCenter | TopFrontRight
  | TopBackLeft | TopBackCenter | TopBackRight
  | UnknownSpeaker
```

Standard Microsoft `WAVEFORMATEXTENSIBLE` / ITU-R BS.2051 speaker positions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-frontleft"></a>`FrontLeft` |  |  |
| <a name="con-frontright"></a>`FrontRight` |  |  |
| <a name="con-frontcenter"></a>`FrontCenter` |  |  |
| <a name="con-lowfrequency"></a>`LowFrequency` |  |  |
| <a name="con-backleft"></a>`BackLeft` |  |  |
| <a name="con-backright"></a>`BackRight` |  |  |
| <a name="con-frontleftofcenter"></a>`FrontLeftOfCenter` |  |  |
| <a name="con-frontrightofcenter"></a>`FrontRightOfCenter` |  |  |
| <a name="con-backcenter"></a>`BackCenter` |  |  |
| <a name="con-sideleft"></a>`SideLeft` |  |  |
| <a name="con-sideright"></a>`SideRight` |  |  |
| <a name="con-topcenter"></a>`TopCenter` |  |  |
| <a name="con-topfrontleft"></a>`TopFrontLeft` |  |  |
| <a name="con-topfrontcenter"></a>`TopFrontCenter` |  |  |
| <a name="con-topfrontright"></a>`TopFrontRight` |  |  |
| <a name="con-topbackleft"></a>`TopBackLeft` |  |  |
| <a name="con-topbackcenter"></a>`TopBackCenter` |  |  |
| <a name="con-topbackright"></a>`TopBackRight` |  |  |
| <a name="con-unknownspeaker"></a>`UnknownSpeaker` |  |  |

### <a name="type-channel_layout"></a>`channel_layout`

```sml
datatype channel_layout =
    Mono
  | Stereo
  | Quad
  | Surround51
  | Surround51Side
  | Surround71
  | CustomSpeakers of speaker list
  | Discrete of int
```

Semantic channel configuration, supporting both speaker layouts and arbitrary discrete channel counts (`1..65535`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mono"></a>`Mono` |  | 1 channel ([`FrontCenter`](#con-frontcenter)). |
| <a name="con-stereo"></a>`Stereo` |  | 2 channels ([`FrontLeft`](#con-frontleft), [`FrontRight`](#con-frontright)). |
| <a name="con-quad"></a>`Quad` |  | 4 channels (`FL`, `FR`, `BL`, `BR`). |
| <a name="con-surround51"></a>`Surround51` |  | 6 channels (`FL`, `FR`, `FC`, `LFE`, `BL`, `BR`). |
| <a name="con-surround51side"></a>`Surround51Side` |  | 6 channels (`FL`, `FR`, `FC`, `LFE`, `SL`, `SR`). |
| <a name="con-surround71"></a>`Surround71` |  | 8 channels (`FL`, `FR`, `FC`, `LFE`, `BL`, `BR`, `SL`, `SR`). |
| <a name="con-customspeakers"></a>`CustomSpeakers` | `speaker list` | Explicit speaker assignment list (`1..65535` channels). |
| <a name="con-discrete"></a>`Discrete` | `int` | Unassigned discrete channels (`1..65535`). |

### <a name="type-frame_range"></a>`frame_range`

```sml
type frame_range = {
  start : int,
  length : int
}
```

Contiguous half-open frame range `[start, start + length)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame_range.start"></a>`start` | `int` | First frame index (`>= 0`). |
| <a name="fld-frame_range.length"></a>`length` | `int` | Number of frames (`>= 0`). |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidSampleRate
  | InvalidChannelLayout
  | InvalidFrameCount
  | InvalidStride
  | InvalidBufferSize
  | IncompatibleSpec
  | OutOfBounds
```

Structured diagnostic categories carried by [`AudioError`](#exn-audioerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidsamplerate"></a>`InvalidSampleRate` |  | Sample rate is non-positive (`<= 0`). |
| <a name="con-invalidchannellayout"></a>`InvalidChannelLayout` |  | Channel count is `< 1` or `> 65535`. |
| <a name="con-invalidframecount"></a>`InvalidFrameCount` |  | Frame count or range length is negative or overflows. |
| <a name="con-invalidstride"></a>`InvalidStride` |  | Plane stride is smaller than `frameCount * bytesPerSample`. |
| <a name="con-invalidbuffersize"></a>`InvalidBufferSize` |  | Backing buffer cannot cover the requested audio region. |
| <a name="con-incompatiblespec"></a>`IncompatibleSpec` |  | Operation requires matching sample rate, format, or channel count. |
| <a name="con-outofbounds"></a>`OutOfBounds` |  | Frame index, channel index, or range lies outside the clip. |

### <a name="exn-audioerror"></a>`AudioError`

```sml
exception AudioError of {code : error_code, message : string}
```

Raised on invalid audio descriptors, buffer lengths, strides, or coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-audioerror.code"></a>`code` | `error_code` |  |
| <a name="fld-audioerror.message"></a>`message` | `string` |  |

## Format, Layout, and Timing Queries

### <a name="val-framecount"></a>`frameCount`

```sml
val frameCount : t -> int
```

`frameCount a` returns the number of sample frames per channel in `a`.

**Example** `frameCount (silence {frames = 100, sampleRate = 48000, format = S16, layout = Stereo, packing = Interleaved}) = 100`

### <a name="val-samplerate"></a>`sampleRate`

```sml
val sampleRate : t -> int
```

`sampleRate a` returns the sampling frequency of `a` in Hertz (`> 0`).

### <a name="val-sampleformat"></a>`sampleFormat`

```sml
val sampleFormat : t -> sample_format
```

`sampleFormat a` returns the unboxed [`sample_format`](#type-sample_format) of `a`.

### <a name="val-channellayout"></a>`channelLayout`

```sml
val channelLayout : t -> channel_layout
```

`channelLayout a` returns the semantic [`channel_layout`](#type-channel_layout) of `a`.

### <a name="val-channelcount"></a>`channelCount`

```sml
val channelCount : t -> int
```

`channelCount a` returns the number of channels in `a` (`>= 1`).

### <a name="val-packing"></a>`packing`

```sml
val packing : t -> packing
```

`packing a` returns [`Interleaved`](#con-interleaved) or [`Planar`](#con-planar).

### <a name="val-bytespersample"></a>`bytesPerSample`

```sml
val bytesPerSample : sample_format -> int
```

`bytesPerSample fmt` returns the byte width of one sample in `fmt` (`1`, `2`, `3`, `4`, or `8`).

**Example** `bytesPerSample U8 = 1 andalso bytesPerSample S24 = 3 andalso bytesPerSample F64 = 8`

### <a name="val-bitspersample"></a>`bitsPerSample`

```sml
val bitsPerSample : sample_format -> int
```

`bitsPerSample fmt` returns the valid bit depth of `fmt` (`8`, `16`, `24`, `32`, or `64`).

### <a name="val-isfloatformat"></a>`isFloatFormat`

```sml
val isFloatFormat : sample_format -> bool
```

`isFloatFormat fmt` is `true` for [`F32`](#con-f32) and [`F64`](#con-f64), `false` for integer PCM formats.

### <a name="val-bytesperframe"></a>`bytesPerFrame`

```sml
val bytesPerFrame : t -> int
```

`bytesPerFrame a` returns `channelCount a * bytesPerSample (sampleFormat a)`.

### <a name="val-layoutchannelcount"></a>`layoutChannelCount`

```sml
val layoutChannelCount : channel_layout -> int
```

`layoutChannelCount lay` returns the channel count described by `lay`.

### <a name="val-speakersof"></a>`speakersOf`

```sml
val speakersOf : channel_layout -> speaker list
```

`speakersOf lay` returns the ordered speaker list of `lay`.

### <a name="val-speakermask"></a>`speakerMask`

```sml
val speakerMask : channel_layout -> Word32.word
```

`speakerMask lay` returns the 32-bit Microsoft `WAVEFORMATEXTENSIBLE` `dwChannelMask` for `lay` (`0w0` for [`Discrete`](#con-discrete)).

**Example** `speakerMask Stereo = 0wx3 andalso speakerMask Surround51 = 0wx3F`

### <a name="val-layoutfrommask"></a>`layoutFromMask`

```sml
val layoutFromMask : int * Word32.word -> channel_layout
```

`layoutFromMask (channels, mask)` decodes a `WAVEFORMATEXTENSIBLE` `(channels, dwChannelMask)` pair into a [`channel_layout`](#type-channel_layout).

**Example** `layoutFromMask (6, 0wx3F) = Surround51 andalso layoutFromMask (2, 0wx3) = Stereo`

### <a name="val-defaultlayout"></a>`defaultLayout`

```sml
val defaultLayout : int -> channel_layout
```

`defaultLayout channels` returns the standard speaker [`channel_layout`](#type-channel_layout) for `channels` (`1..8`), or `Discrete channels` (`9..65535`).

**Raises** [`AudioError`](#exn-audioerror) ([`InvalidChannelLayout`](#con-invalidchannellayout)) if `channels < 1` or `channels > 65535`.

**Example** `defaultLayout 1 = Mono andalso defaultLayout 2 = Stereo andalso defaultLayout 6 = Surround51`

### <a name="val-iscompact"></a>`isCompact`

```sml
val isCompact : t -> bool
```

`isCompact a` is whether `a` starts at offset `0`, uses minimal stride, and fills its backing vector exactly.

### <a name="val-durationrational"></a>`durationRational`

```sml
val durationRational : t -> Rational.t
```

`durationRational a` returns the exact clip duration in seconds as `frameCount / sampleRate`.

**Example** `durationRational (silence {frames = 44100, sampleRate = 44100, format = S16, layout = Mono, packing = Interleaved}) = Rational.one`

### <a name="val-durationseconds"></a>`durationSeconds`

```sml
val durationSeconds : t -> real
```

`durationSeconds a` returns the clip duration in seconds as IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-timetoframe"></a>`timeToFrame`

```sml
val timeToFrame : int * real -> int
```

`timeToFrame (sampleRate, sec)` converts seconds to the nearest non-negative frame index.

### <a name="val-frametotime"></a>`frameToTime`

```sml
val frameToTime : int * int -> real
```

`frameToTime (sampleRate, frame)` converts a frame index to seconds.

## Construction and Raw Byte Access

### <a name="val-silence"></a>`silence`

```sml
val silence : {
  frames : int, sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing
} -> t
```

`silence {frames, sampleRate, format, layout, packing}` allocates a compact silent audio clip.

Writes `0x80` bytes for [`U8`](#con-u8) and `0x00` bytes for all signed/float formats.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-silence.frames"></a>`frames` | `int` |  |
| <a name="fld-silence.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-silence.format"></a>`format` | `sample_format` |  |
| <a name="fld-silence.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-silence.packing"></a>`packing` | `packing` |  |

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : {
  frames : int, sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing,
  bytes : Word8Vector.vector
} -> t
```

`fromBytes {frames, sampleRate, format, layout, packing, bytes}` builds a compact audio clip from raw bytes.

**Raises** [`AudioError`](#exn-audioerror) if the descriptor or byte length is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombytes.frames"></a>`frames` | `int` |  |
| <a name="fld-frombytes.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-frombytes.format"></a>`format` | `sample_format` |  |
| <a name="fld-frombytes.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-frombytes.packing"></a>`packing` | `packing` |  |
| <a name="fld-frombytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-fromstridedbytes"></a>`fromStridedBytes`

```sml
val fromStridedBytes : {
  frames : int, offset : int, planeStride : int,
  sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing,
  bytes : Word8Vector.vector
} -> t
```

`fromStridedBytes {frames, offset, planeStride, sampleRate, format, layout, packing, bytes}` creates a zero-copy view over a strided buffer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstridedbytes.frames"></a>`frames` | `int` |  |
| <a name="fld-fromstridedbytes.offset"></a>`offset` | `int` |  |
| <a name="fld-fromstridedbytes.planestride"></a>`planeStride` | `int` |  |
| <a name="fld-fromstridedbytes.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-fromstridedbytes.format"></a>`format` | `sample_format` |  |
| <a name="fld-fromstridedbytes.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-fromstridedbytes.packing"></a>`packing` | `packing` |  |
| <a name="fld-fromstridedbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-rawbytes"></a>`rawBytes`

```sml
val rawBytes : t -> {bytes : Word8Vector.vector, offset : int, planeStride : int}
```

`rawBytes a` returns the backing byte vector, starting byte `offset`, and `planeStride` in O(1) without copying.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rawbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-rawbytes.offset"></a>`offset` | `int` |  |
| <a name="fld-rawbytes.planestride"></a>`planeStride` | `int` |  |

### <a name="val-tocompactbytes"></a>`toCompactBytes`

```sml
val toCompactBytes : t -> Word8Vector.vector
```

`toCompactBytes a` returns a tightly packed byte vector of `a` (O(1) when `isCompact a` holds).

### <a name="val-frameslice"></a>`frameSlice`

```sml
val frameSlice : t * frame_range -> Word8VectorSlice.slice
```

`frameSlice (a, range)` returns a zero-copy byte slice of `range` for an [`Interleaved`](#con-interleaved) clip.

**Raises** [`AudioError`](#exn-audioerror) if `a` is [`Planar`](#con-planar) or `range` is out of bounds.

### <a name="val-channelplaneslice"></a>`channelPlaneSlice`

```sml
val channelPlaneSlice : t * int -> Word8VectorSlice.slice
```

`channelPlaneSlice (a, ch)` returns a zero-copy byte slice of channel `ch` for a [`Planar`](#con-planar) clip.

**Raises** [`AudioError`](#exn-audioerror) if `a` is [`Interleaved`](#con-interleaved) or `ch` is out of bounds.

## Sample Access and Pure Functional Traversal

### <a name="val-getsamplef64"></a>`getSampleF64`

```sml
val getSampleF64 : t * int * int -> real
```

`getSampleF64 (a, frame, ch)` reads sample `(frame, ch)` normalized to [`real`](../../basis/sig/REAL.md#val-fromint) (`[-1.0, +1.0]` nominal).

**Raises** [`AudioError`](#exn-audioerror) ([`OutOfBounds`](#con-outofbounds)) if `frame` or `ch` is out of bounds.

### <a name="val-getframef64"></a>`getFrameF64`

```sml
val getFrameF64 : t * int -> real vector
```

`getFrameF64 (a, frame)` reads all channel samples of `frame` as a `real vector`.

### <a name="val-getsamples16"></a>`getSampleS16`

```sml
val getSampleS16 : t * int * int -> int
```

`getSampleS16 (a, frame, ch)` reads sample `(frame, ch)` quantized to signed 16-bit `int` (`~32768..32767`).

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : {
  frames : int, sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing
} -> (int * int -> real) -> t
```

`tabulate {frames, sampleRate, format, layout, packing} f` builds a clip by evaluating `f (frame, ch)` for every sample.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tabulate.frames"></a>`frames` | `int` |  |
| <a name="fld-tabulate.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-tabulate.format"></a>`format` | `sample_format` |  |
| <a name="fld-tabulate.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-tabulate.packing"></a>`packing` | `packing` |  |

### <a name="val-mapsamples"></a>`mapSamples`

```sml
val mapSamples : (int * int * real -> real) -> t -> t
```

`mapSamples f a` applies `f (frame, ch, sample)` to every sample, preserving all audio descriptors.

### <a name="val-foldframes"></a>`foldFrames`

```sml
val foldFrames : (int * real vector * 'a -> 'a) -> 'a -> t -> 'a
```

`foldFrames f init a` folds `f (frame, samplesVec, acc)` from frame `0` to `frameCount a - 1`.

## Lossless Discrete Structural Operations

### <a name="val-sliceframes"></a>`sliceFrames`

```sml
val sliceFrames : t * frame_range -> t
```

`sliceFrames (a, range)` returns a sub-clip covering `range` (O(1) zero-copy when `a` is [`Interleaved`](#con-interleaved)).

**Raises** [`AudioError`](#exn-audioerror) ([`OutOfBounds`](#con-outofbounds) or [`InvalidFrameCount`](#con-invalidframecount)) if `range` lies outside `a`.

### <a name="val-cropframes"></a>`cropFrames`

```sml
val cropFrames : t * frame_range -> t
```

`cropFrames (a, range)` copies `range` into a fresh compact audio clip.

### <a name="val-concat"></a>`concat`

```sml
val concat : t list -> t
```

`concat clips` concatenates a non-empty list of clips sharing sample rate, format, and channel layout.

**Raises** [`AudioError`](#exn-audioerror) if `clips` is empty or specs differ.

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : t -> t
```

`reverse a` reverses frame order losslessly on raw sample bytes.

### <a name="val-extractchannel"></a>`extractChannel`

```sml
val extractChannel : t * int -> t
```

`extractChannel (a, ch)` extracts channel `ch` as a [`Mono`](#con-mono) clip (O(1) zero-copy when `a` is [`Planar`](#con-planar)).

### <a name="val-splitchannels"></a>`splitChannels`

```sml
val splitChannels : t -> t vector
```

`splitChannels a` splits an N-channel clip into a vector of N [`Mono`](#con-mono) clips.

### <a name="val-mergechannels"></a>`mergeChannels`

```sml
val mergeChannels : {layout : channel_layout, channels : t list} -> t
```

`mergeChannels {layout, channels}` merges matching single-channel clips into one multi-channel clip.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mergechannels.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-mergechannels.channels"></a>`channels` | `t list` |  |

### <a name="val-repack"></a>`repack`

```sml
val repack : packing -> t -> t
```

`repack p a` losslessly converts `a` between [`Interleaved`](#con-interleaved) and [`Planar`](#con-planar) packing.

### <a name="val-retagsamplerate"></a>`retagSampleRate`

```sml
val retagSampleRate : int -> t -> t
```

`retagSampleRate rate a` returns a zero-copy view of `a` retagged with sample rate `rate`.

### <a name="val-retagchannellayout"></a>`retagChannelLayout`

```sml
val retagChannelLayout : channel_layout -> t -> t
```

`retagChannelLayout lay a` returns a zero-copy view of `a` retagged with same-count layout `lay`.

## Signal Metrics

### <a name="val-peakamplitude"></a>`peakAmplitude`

```sml
val peakAmplitude : t -> real
```

`peakAmplitude a` returns the maximum absolute sample amplitude across all frames and channels (`0.0` if empty).

### <a name="val-peakdbfs"></a>`peakDbfs`

```sml
val peakDbfs : t -> real
```

`peakDbfs a` returns `20 * log10(peakAmplitude a)` ([`Real.negInf`](../../basis/sig/REAL.md#val-neginf) for digital silence).

### <a name="val-rms"></a>`rms`

```sml
val rms : t -> real
```

`rms a` returns the root-mean-square amplitude across all samples (`0.0` if empty).

### <a name="val-rmsdbfs"></a>`rmsDbfs`

```sml
val rmsDbfs : t -> real
```

`rmsDbfs a` returns `20 * log10(rms a)` ([`Real.negInf`](../../basis/sig/REAL.md#val-neginf) for digital silence).

### <a name="val-dcoffset"></a>`dcOffset`

```sml
val dcOffset : t * int -> real
```

`dcOffset (a, ch)` returns the arithmetic mean of samples in channel `ch`.

### <a name="val-issilent"></a>`isSilent`

```sml
val isSilent : {threshold : real} -> t -> bool
```

`isSilent {threshold} a` returns `true` iff `peakAmplitude a <= threshold`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issilent.threshold"></a>`threshold` | `real` |  |

### <a name="val-clippedcount"></a>`clippedCount`

```sml
val clippedCount : t -> int
```

`clippedCount a` counts samples whose absolute magnitude reaches or exceeds `1.0` (or integer min/max full scale).

### <a name="val-snrdb"></a>`snrDb`

```sml
val snrDb : t * t -> real
```

`snrDb (reference, test)` computes Signal-to-Noise Ratio in dB between two same-length, same-channel clips ([`Real.posInf`](../../basis/sig/REAL.md#val-posinf) if identical).

### <a name="val-psnrdb"></a>`psnrDb`

```sml
val psnrDb : t * t -> real
```

`psnrDb (reference, test)` computes Peak Signal-to-Noise Ratio in dB relative to full scale `1.0` ([`Real.posInf`](../../basis/sig/REAL.md#val-posinf) if identical).

### <a name="val-maxsampledifff64"></a>`maxSampleDiffF64`

```sml
val maxSampleDiffF64 : t * t -> real
```

`maxSampleDiffF64 (a, b)` returns the maximum absolute normalized sample difference between two same-length, same-channel clips.

## Scoped Mutable Sample Buffer

### <a name="str-buffer"></a>`Buffer`

Scoped mutable audio buffer backed by [`Word8Array.array`](../../basis/sig/MONO_ARRAY.md#val-array) for synthesis, mixing, and codec decoding.

#### <a name="type-buffer.buffer"></a>`buffer`

```sml
type buffer
```

A mutable, compactly packed audio sample buffer.

#### <a name="val-buffer.create"></a>`create`

```sml
val create : {
  frames : int, sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing
} -> buffer
```

`create {frames, sampleRate, format, layout, packing}` allocates a silent mutable audio buffer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.create.frames"></a>`frames` | `int` |  |
| <a name="fld-buffer.create.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-buffer.create.format"></a>`format` | `sample_format` |  |
| <a name="fld-buffer.create.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-buffer.create.packing"></a>`packing` | `packing` |  |

#### <a name="val-buffer.fromaudio"></a>`fromAudio`

```sml
val fromAudio : t -> buffer
```

`fromAudio a` copies the active samples of `a` into a fresh compact mutable buffer.

#### <a name="val-buffer.withbuffer"></a>`withBuffer`

```sml
val withBuffer : {
  frames : int, sampleRate : int, format : sample_format,
  layout : channel_layout, packing : packing
} -> (buffer -> unit) -> t
```

`withBuffer spec f` allocates a fresh mutable silent buffer for `spec`, invokes `f`, and returns the resulting compact immutable [`Audio.t`](#type-t).

**Example** `let val a = withBuffer {frames = 4, sampleRate = 48000, format = S16, layout = Mono, packing = Interleaved} (fn b => setSampleF64 (b, 0, 0, 0.5)) in Audio.frameCount a = 4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.withbuffer.frames"></a>`frames` | `int` |  |
| <a name="fld-buffer.withbuffer.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-buffer.withbuffer.format"></a>`format` | `sample_format` |  |
| <a name="fld-buffer.withbuffer.layout"></a>`layout` | `channel_layout` |  |
| <a name="fld-buffer.withbuffer.packing"></a>`packing` | `packing` |  |

#### <a name="val-buffer.snapshot"></a>`snapshot`

```sml
val snapshot : buffer -> t
```

`snapshot buf` copies `buf` into an immutable [`Audio.t`](#type-t) while leaving `buf` writable.

#### <a name="val-buffer.framecount"></a>`frameCount`

```sml
val frameCount : buffer -> int
```

`frameCount buf` returns the number of frames in `buf`.

#### <a name="val-buffer.samplerate"></a>`sampleRate`

```sml
val sampleRate : buffer -> int
```

`sampleRate buf` returns the sample rate of `buf` in Hertz.

#### <a name="val-buffer.sampleformat"></a>`sampleFormat`

```sml
val sampleFormat : buffer -> sample_format
```

`sampleFormat buf` returns the [`sample_format`](#type-sample_format) of `buf`.

#### <a name="val-buffer.channellayout"></a>`channelLayout`

```sml
val channelLayout : buffer -> channel_layout
```

`channelLayout buf` returns the [`channel_layout`](#type-channel_layout) of `buf`.

#### <a name="val-buffer.channelcount"></a>`channelCount`

```sml
val channelCount : buffer -> int
```

`channelCount buf` returns the channel count of `buf`.

#### <a name="val-buffer.packing"></a>`packing`

```sml
val packing : buffer -> packing
```

`packing buf` returns the [`packing`](#val-buffer.packing) of `buf`.

#### <a name="val-buffer.rawarray"></a>`rawArray`

```sml
val rawArray : buffer -> {bytes : Word8Array.array, offset : int, planeStride : int}
```

`rawArray buf` returns the backing [`Word8Array.array`](../../basis/sig/MONO_ARRAY.md#val-array), byte `offset`, and `planeStride` in O(1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.rawarray.bytes"></a>`bytes` | `Word8Array.array` |  |
| <a name="fld-buffer.rawarray.offset"></a>`offset` | `int` |  |
| <a name="fld-buffer.rawarray.planestride"></a>`planeStride` | `int` |  |

#### <a name="val-buffer.getsamplef64"></a>`getSampleF64`

```sml
val getSampleF64 : buffer * int * int -> real
```

`getSampleF64 (buf, frame, ch)` reads sample `(frame, ch)` from `buf` as [`real`](../../basis/sig/REAL.md#val-fromint).

#### <a name="val-buffer.setsamplef64"></a>`setSampleF64`

```sml
val setSampleF64 : buffer * int * int * real -> unit
```

`setSampleF64 (buf, frame, ch, x)` writes normalized sample `x` to `(frame, ch)` of `buf`.

#### <a name="val-buffer.getsamples16"></a>`getSampleS16`

```sml
val getSampleS16 : buffer * int * int -> int
```

`getSampleS16 (buf, frame, ch)` reads sample `(frame, ch)` as signed 16-bit `int`.

#### <a name="val-buffer.setsamples16"></a>`setSampleS16`

```sml
val setSampleS16 : buffer * int * int * int -> unit
```

`setSampleS16 (buf, frame, ch, s)` writes signed 16-bit sample `s` (`~32768..32767`) to `(frame, ch)`.

#### <a name="val-buffer.fillsilence"></a>`fillSilence`

```sml
val fillSilence : buffer -> unit
```

`fillSilence buf` resets every sample in `buf` to digital silence.

#### <a name="val-buffer.copyframerangefrom"></a>`copyFrameRangeFrom`

```sml
val copyFrameRangeFrom : buffer * int * Word8VectorSlice.slice -> unit
```

`copyFrameRangeFrom (buf, dstStart, slice)` copies raw interleaved frame bytes into `buf` starting at frame `dstStart`.

#### <a name="val-buffer.mixinto"></a>`mixInto`

```sml
val mixInto : {dst : buffer, dstFrame : int, gain : real, src : t} -> unit
```

`mixInto {dst, dstFrame, gain, src}` additively mixes `src * gain` into `dst` starting at `dstFrame`.

**Raises** [`AudioError`](#exn-audioerror) ([`IncompatibleSpec`](#con-incompatiblespec)) if `src` and `dst` have differing sample rates or channel counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.mixinto.dst"></a>`dst` | `buffer` |  |
| <a name="fld-buffer.mixinto.dstframe"></a>`dstFrame` | `int` |  |
| <a name="fld-buffer.mixinto.gain"></a>`gain` | `real` |  |
| <a name="fld-buffer.mixinto.src"></a>`src` | `t` |  |

## See also

[`AUDIO_CONVERT`](../sig/AUDIO_CONVERT.md), [`AUDIO_RESAMPLE`](../sig/AUDIO_RESAMPLE.md), `RATIONAL`

---

<sub>Generated by runedoc from lib/audio/audio\_sig.sml; do not edit.</sub>
