# structure Audio

[In-Memory Audio Containers, Format Conversion, and Resampling](../README.md) &rsaquo; Audio and MIDI &rsaquo; [Structures](../structures.md) &rsaquo; **Audio**

|  |  |
| --- | --- |
| Signature | [`AUDIO`](../sig/AUDIO.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/audio/audio.sml](../../../../lib/audio/audio.sml) |

## Synopsis

```sml
structure Audio :> AUDIO
```

Immutable unboxed strided audio buffers, scoped mutable sample buffers,
lossless frame/channel operations, and signal metrics
(docs/plans/lib/audio.md, M2).

## Members

What each means is on [`AUDIO`](../sig/AUDIO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`channel_layout`](../sig/AUDIO.md#type-channel_layout) | `Mono` &#124; `Stereo` &#124; `Quad` &#124; `Surround51` &#124; `Surround51Side` &#124; `Surround71` &#124; `CustomSpeakers` &#124; `Discrete` |
| datatype | [`error_code`](../sig/AUDIO.md#type-error_code) | `InvalidSampleRate` &#124; `InvalidChannelLayout` &#124; `InvalidFrameCount` &#124; `InvalidStride` &#124; `InvalidBufferSize` &#124; `IncompatibleSpec` &#124; `OutOfBounds` |
| type | [`frame_range`](../sig/AUDIO.md#type-frame_range) | `{length : int, start : int}` |
| datatype | [`packing`](../sig/AUDIO.md#type-packing) | `Interleaved` &#124; `Planar` |
| datatype | [`sample_format`](../sig/AUDIO.md#type-sample_format) | `U8` &#124; `S8` &#124; `S16` &#124; `S24` &#124; `S24In32` &#124; `S32` &#124; `F32` &#124; `F64` |
| datatype | [`speaker`](../sig/AUDIO.md#type-speaker) | `FrontLeft` &#124; `FrontRight` &#124; `FrontCenter` &#124; `LowFrequency` &#124; `BackLeft` &#124; `BackRight` &#124; `FrontLeftOfCenter` &#124; `FrontRightOfCenter` &#124; `BackCenter` &#124; `SideLeft` &#124; `SideRight` &#124; `TopCenter` &#124; `TopFrontLeft` &#124; `TopFrontCenter` &#124; `TopFrontRight` &#124; `TopBackLeft` &#124; `TopBackCenter` &#124; `TopBackRight` &#124; `UnknownSpeaker` |
| type | [`t`](../sig/AUDIO.md#type-t) | *a type of its own* |
| exception | [`AudioError`](../sig/AUDIO.md#exn-audioerror) | `of {code : error_code, message : string}` |
| val | [`bitsPerSample`](../sig/AUDIO.md#val-bitspersample) | `sample_format -> int` |
| val | [`bytesPerFrame`](../sig/AUDIO.md#val-bytesperframe) | `t -> int` |
| val | [`bytesPerSample`](../sig/AUDIO.md#val-bytespersample) | `sample_format -> int` |
| val | [`channelCount`](../sig/AUDIO.md#val-channelcount) | `t -> int` |
| val | [`channelLayout`](../sig/AUDIO.md#val-channellayout) | `t -> channel_layout` |
| val | [`channelPlaneSlice`](../sig/AUDIO.md#val-channelplaneslice) | `t * int -> Word8VectorSlice.slice` |
| val | [`clippedCount`](../sig/AUDIO.md#val-clippedcount) | `t -> int` |
| val | [`concat`](../sig/AUDIO.md#val-concat) | `t list -> t` |
| val | [`cropFrames`](../sig/AUDIO.md#val-cropframes) | `t * frame_range -> t` |
| val | [`dcOffset`](../sig/AUDIO.md#val-dcoffset) | `t * int -> real` |
| val | [`defaultLayout`](../sig/AUDIO.md#val-defaultlayout) | `int -> channel_layout` |
| val | [`durationRational`](../sig/AUDIO.md#val-durationrational) | `t -> Rational.t` |
| val | [`durationSeconds`](../sig/AUDIO.md#val-durationseconds) | `t -> real` |
| val | [`extractChannel`](../sig/AUDIO.md#val-extractchannel) | `t * int -> t` |
| val | [`foldFrames`](../sig/AUDIO.md#val-foldframes) | `(int * real vector * 'a -> 'a) -> 'a -> t -> 'a` |
| val | [`frameCount`](../sig/AUDIO.md#val-framecount) | `t -> int` |
| val | [`frameSlice`](../sig/AUDIO.md#val-frameslice) | `t * frame_range -> Word8VectorSlice.slice` |
| val | [`frameToTime`](../sig/AUDIO.md#val-frametotime) | `int * int -> real` |
| val | [`fromBytes`](../sig/AUDIO.md#val-frombytes) | `{bytes : Word8Vector.vector, format : sample_format, frames : int, layout : channel_layout, packing : packing, sampleRate : int} -> t` |
| val | [`fromStridedBytes`](../sig/AUDIO.md#val-fromstridedbytes) | `{bytes : Word8Vector.vector, format : sample_format, frames : int, layout : channel_layout, offset : int, packing : packing, planeStride : int, sampleRate : int} -> t` |
| val | [`getFrameF64`](../sig/AUDIO.md#val-getframef64) | `t * int -> real vector` |
| val | [`getSampleF64`](../sig/AUDIO.md#val-getsamplef64) | `t * int * int -> real` |
| val | [`getSampleS16`](../sig/AUDIO.md#val-getsamples16) | `t * int * int -> int` |
| val | [`isCompact`](../sig/AUDIO.md#val-iscompact) | `t -> bool` |
| val | [`isFloatFormat`](../sig/AUDIO.md#val-isfloatformat) | `sample_format -> bool` |
| val | [`isSilent`](../sig/AUDIO.md#val-issilent) | `{threshold : real} -> t -> bool` |
| val | [`layoutChannelCount`](../sig/AUDIO.md#val-layoutchannelcount) | `channel_layout -> int` |
| val | [`layoutFromMask`](../sig/AUDIO.md#val-layoutfrommask) | `int * Word32.word -> channel_layout` |
| val | [`mapSamples`](../sig/AUDIO.md#val-mapsamples) | `(int * int * real -> real) -> t -> t` |
| val | [`maxSampleDiffF64`](../sig/AUDIO.md#val-maxsampledifff64) | `t * t -> real` |
| val | [`mergeChannels`](../sig/AUDIO.md#val-mergechannels) | `{channels : t list, layout : channel_layout} -> t` |
| val | [`packing`](../sig/AUDIO.md#val-packing) | `t -> packing` |
| val | [`peakAmplitude`](../sig/AUDIO.md#val-peakamplitude) | `t -> real` |
| val | [`peakDbfs`](../sig/AUDIO.md#val-peakdbfs) | `t -> real` |
| val | [`psnrDb`](../sig/AUDIO.md#val-psnrdb) | `t * t -> real` |
| val | [`rawBytes`](../sig/AUDIO.md#val-rawbytes) | `t -> {bytes : Word8Vector.vector, offset : int, planeStride : int}` |
| val | [`repack`](../sig/AUDIO.md#val-repack) | `packing -> t -> t` |
| val | [`retagChannelLayout`](../sig/AUDIO.md#val-retagchannellayout) | `channel_layout -> t -> t` |
| val | [`retagSampleRate`](../sig/AUDIO.md#val-retagsamplerate) | `int -> t -> t` |
| val | [`reverse`](../sig/AUDIO.md#val-reverse) | `t -> t` |
| val | [`rms`](../sig/AUDIO.md#val-rms) | `t -> real` |
| val | [`rmsDbfs`](../sig/AUDIO.md#val-rmsdbfs) | `t -> real` |
| val | [`sampleFormat`](../sig/AUDIO.md#val-sampleformat) | `t -> sample_format` |
| val | [`sampleRate`](../sig/AUDIO.md#val-samplerate) | `t -> int` |
| val | [`silence`](../sig/AUDIO.md#val-silence) | `{format : sample_format, frames : int, layout : channel_layout, packing : packing, sampleRate : int} -> t` |
| val | [`sliceFrames`](../sig/AUDIO.md#val-sliceframes) | `t * frame_range -> t` |
| val | [`snrDb`](../sig/AUDIO.md#val-snrdb) | `t * t -> real` |
| val | [`speakerMask`](../sig/AUDIO.md#val-speakermask) | `channel_layout -> Word32.word` |
| val | [`speakersOf`](../sig/AUDIO.md#val-speakersof) | `channel_layout -> speaker list` |
| val | [`splitChannels`](../sig/AUDIO.md#val-splitchannels) | `t -> t vector` |
| val | [`tabulate`](../sig/AUDIO.md#val-tabulate) | `{format : sample_format, frames : int, layout : channel_layout, packing : packing, sampleRate : int} -> (int * int -> real) -> t` |
| val | [`timeToFrame`](../sig/AUDIO.md#val-timetoframe) | `int * real -> int` |
| val | [`toCompactBytes`](../sig/AUDIO.md#val-tocompactbytes) | `t -> Word8Vector.vector` |
| structure | [`Buffer`](../str/Audio.Buffer.md) |  |

---

<sub>Generated by runedoc from lib/audio/audio.sml; do not edit.</sub>
