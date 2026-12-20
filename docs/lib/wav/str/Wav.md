# structure Wav

[WAVE, WAVEFORMATEXTENSIBLE, RF64, and Broadcast Wave Codec](../README.md) &rsaquo; Audio and MIDI &rsaquo; [Structures](../structures.md) &rsaquo; **Wav**

|  |  |
| --- | --- |
| Signature | [`WAV`](../sig/WAV.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/wav/wav.sml](../../../../lib/wav/wav.sml) |

## Synopsis

```sml
structure Wav :> WAV
```

Microsoft RIFF WAVE, WAVEFORMATEXTENSIBLE, EBU Tech 3306 RF64, and Broadcast
Wave (BWF) codec (docs/plans/lib/audio.md, M5-M7).

## Members

What each means is on [`WAV`](../sig/WAV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bext`](../sig/WAV.md#type-bext) | `{codingHistory : string, description : string, loudnessRange : int option, loudnessValue : int option, maxMomentaryLoudness : int option, maxShortTermLoudness : int option, maxTruePeakLevel : int option, originationDate : string, originationTime : string, originator : string, originatorReference : string, timeReference : IntInf.int, umid : Word8Vector.vector, version : int}` |
| datatype | [`container`](../sig/WAV.md#type-container) | `RiffWave` &#124; `Rf64Wave` |
| type | [`cue_point`](../sig/WAV.md#type-cue_point) | `{blockStart : int, chunkStart : int, dataChunkId : string, id : int, label : string option, note : string option, position : int, sampleLength : int option, sampleOffset : int}` |
| type | [`document`](../sig/WAV.md#type-document) | `{audio : Audio.t, header : header_info, metadata : metadata}` |
| type | [`encode_options`](../sig/WAV.md#type-encode_options) | `{blockAlign : int option, container : container option, emitPeak : bool, encoding : encoding, extensible : bool option, metadata : metadata}` |
| datatype | [`encoding`](../sig/WAV.md#type-encoding) | `Pcm` &#124; `IeeeFloat` &#124; `ALaw` &#124; `MuLaw` &#124; `ImaAdpcm` &#124; `MsAdpcm` |
| datatype | [`error_code`](../sig/WAV.md#type-error_code) | `InvalidHeader` &#124; `MissingFmt` &#124; `MissingData` &#124; `InvalidFmt` &#124; `UnsupportedEncoding` &#124; `InvalidChunk` &#124; `TruncatedData` &#124; `LimitExceeded` |
| type | [`header_info`](../sig/WAV.md#type-header_info) | `{bitsPerSample : int, blockAlign : int, byteRate : int, channelLayout : Audio.channel_layout, channelMask : Word32.word, channels : int, container : container, dataBytes : IntInf.int, encoding : encoding, extensible : bool, frameCount : IntInf.int, sampleRate : int, validBitsPerSample : int}` |
| type | [`instrument`](../sig/WAV.md#type-instrument) | `{fineTuneCents : int, gainDb : int, highNote : int, highVelocity : int, lowNote : int, lowVelocity : int, unshiftedNote : int}` |
| type | [`limits`](../sig/WAV.md#type-limits) | `{maxChannels : int, maxChunks : int, maxDataBytes : int, maxFrames : int, maxMetadataBytes : int, maxSampleRate : int, mode : parse_mode}` |
| datatype | [`loop_type`](../sig/WAV.md#type-loop_type) | `LoopForward` &#124; `LoopAlternating` &#124; `LoopBackward` &#124; `LoopOther` |
| type | [`metadata`](../sig/WAV.md#type-metadata) | `{axml : string option, bext : bext option, cues : cue_point list, id3 : Word8Vector.vector option, info : {artist : string option, comment : string option, commissioned : string option, copyright : string option, created : string option, engineer : string option, extra : (string * string) list, genre : string option, keywords : string option, medium : string option, name : string option, product : string option, software : string option, source : string option, subject : string option, technician : string option, track : string option} option, instrument : instrument option, ixml : string option, peak : peak option, rawChunks : {data : Word8Vector.vector, fourcc : string} list, sampler : sampler option, xmp : Word8Vector.vector option}` |
| datatype | [`parse_mode`](../sig/WAV.md#type-parse_mode) | `Strict` &#124; `Lenient` |
| type | [`peak`](../sig/WAV.md#type-peak) | `{channels : peak_entry list, timestamp : Word32.word, version : int}` |
| type | [`peak_entry`](../sig/WAV.md#type-peak_entry) | `{position : int, value : real}` |
| type | [`sampler`](../sig/WAV.md#type-sampler) | `{loops : sampler_loop list, manufacturer : int, midiPitchFraction : Word32.word, midiUnityNote : int, product : int, samplePeriodNs : int, smpteFormat : int, smpteOffset : int}` |
| type | [`sampler_loop`](../sig/WAV.md#type-sampler_loop) | `{endFrame : int, fraction : int, id : int, loopType : loop_type, playCount : int, startFrame : int}` |
| exception | [`WavError`](../sig/WAV.md#exn-waverror) | `of {code : error_code, message : string, offset : int option}` |
| val | [`computePeak`](../sig/WAV.md#val-computepeak) | `Audio.t -> peak` |
| val | [`decode`](../sig/WAV.md#val-decode) | `Word8Vector.vector -> Audio.t` |
| val | [`decodeDocument`](../sig/WAV.md#val-decodedocument) | `Word8Vector.vector -> document` |
| val | [`decodeDocumentFile`](../sig/WAV.md#val-decodedocumentfile) | `string -> document` |
| val | [`decodeDocumentFileWithLimits`](../sig/WAV.md#val-decodedocumentfilewithlimits) | `limits -> string -> document` |
| val | [`decodeDocumentWithLimits`](../sig/WAV.md#val-decodedocumentwithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`decodeFile`](../sig/WAV.md#val-decodefile) | `string -> Audio.t` |
| val | [`decodeFileWithLimits`](../sig/WAV.md#val-decodefilewithlimits) | `limits -> string -> Audio.t` |
| val | [`decodeWithLimits`](../sig/WAV.md#val-decodewithlimits) | `limits -> Word8Vector.vector -> Audio.t` |
| val | [`defaultEncodeOptions`](../sig/WAV.md#val-defaultencodeoptions) | `encode_options` |
| val | [`defaultLimits`](../sig/WAV.md#val-defaultlimits) | `limits` |
| val | [`defaultMetadata`](../sig/WAV.md#val-defaultmetadata) | `metadata` |
| val | [`encode`](../sig/WAV.md#val-encode) | `Audio.t -> Word8Vector.vector` |
| val | [`encodeFile`](../sig/WAV.md#val-encodefile) | `string -> Audio.t -> unit` |
| val | [`encodeFileWith`](../sig/WAV.md#val-encodefilewith) | `encode_options -> string -> Audio.t -> unit` |
| val | [`encodeWith`](../sig/WAV.md#val-encodewith) | `encode_options -> Audio.t -> Word8Vector.vector` |
| val | [`inspectHeader`](../sig/WAV.md#val-inspectheader) | `Word8Vector.vector -> header_info` |
| val | [`strictLimits`](../sig/WAV.md#val-strictlimits) | `limits` |
| val | [`updateMetadata`](../sig/WAV.md#val-updatemetadata) | `{bytes : Word8Vector.vector, metadata : metadata} -> Word8Vector.vector` |
| val | [`updateMetadataAtomic`](../sig/WAV.md#val-updatemetadataatomic) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataFile`](../sig/WAV.md#val-updatemetadatafile) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataWith`](../sig/WAV.md#val-updatemetadatawith) | `(metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`writeAtomic`](../sig/WAV.md#val-writeatomic) | `string -> Audio.t -> unit` |
| val | [`writeAtomicWith`](../sig/WAV.md#val-writeatomicwith) | `encode_options -> string -> Audio.t -> unit` |
| val | [`writeFile`](../sig/WAV.md#val-writefile) | `string -> Audio.t -> unit` |
| val | [`writeFileWith`](../sig/WAV.md#val-writefilewith) | `encode_options -> string -> Audio.t -> unit` |

---

<sub>Generated by runedoc from lib/wav/wav.sml; do not edit.</sub>
