# signature WAV

[WAVE, WAVEFORMATEXTENSIBLE, RF64, and Broadcast Wave Codec](../README.md) &rsaquo; Audio and MIDI &rsaquo; **WAV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/wav/wav\_sig.sml](../../../../lib/wav/wav_sig.sml) |

## Synopsis

```sml
signature WAV
structure Wav :> WAV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wav`](../str/Wav.md) | Microsoft RIFF WAVE, WAVEFORMATEXTENSIBLE, EBU Tech 3306 RF64, and Broadcast Wave (BWF) codec (docs/plans/lib/audio.md, M5-M7). | [lib/wav/wav.sml](../../../../lib/wav/wav.sml) |

Microsoft RIFF WAVE, WAVEFORMATEXTENSIBLE, EBU Tech 3306 RF64, and EBU Tech
3285 Broadcast Wave (BWF) reader, O(1) header inspector, writer, metadata
codec, and surgical metadata updater over `lib/riff` and `lib/audio`.

Counterpart to `PNG`. Supports linear PCM (8/12/16/20/24/32-bit), IEEE-754
float (32/64-bit), ITU-T G.711 A-Law and u-Law, IMA/DVI ADPCM (mono and
multi-channel), Microsoft ADPCM (mono and stereo), `fact`, `LIST/INFO`,
[`bext`](#type-bext) v0/v1/v2, `cue`\+`LIST/adtl`, `smpl`, `inst`, `PEAK`, `iXML`, `aXML`,
`_PMX` (XMP), `id3`, and preserved unknown chunks.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Non-Decoding Inspection &amp; Decoding](#non-decoding-inspection--decoding) &middot;
[Encoding &amp; Surgical Metadata Update](#encoding--surgical-metadata-update)

## Interface

<pre>
signature WAV =
sig
  datatype <a href="#type-container">container</a> =
      <a href="#con-riffwave">RiffWave</a>
    | <a href="#con-rf64wave">Rf64Wave</a>
  datatype <a href="#type-encoding">encoding</a> =
      <a href="#con-pcm">Pcm</a>
    | <a href="#con-ieeefloat">IeeeFloat</a>
    | <a href="#con-alaw">ALaw</a>
    | <a href="#con-mulaw">MuLaw</a>
    | <a href="#con-imaadpcm">ImaAdpcm</a>
    | <a href="#con-msadpcm">MsAdpcm</a>
  datatype <a href="#type-parse_mode">parse_mode</a> =
      <a href="#con-strict">Strict</a>
    | <a href="#con-lenient">Lenient</a>
  type <a href="#type-bext">bext</a> = {
    <a href="#fld-bext.description">description</a> : string,
    <a href="#fld-bext.originator">originator</a> : string,
    <a href="#fld-bext.originatorreference">originatorReference</a> : string,
    <a href="#fld-bext.originationdate">originationDate</a> : string,
    <a href="#fld-bext.originationtime">originationTime</a> : string,
    <a href="#fld-bext.timereference">timeReference</a> : IntInf.int,
    <a href="#fld-bext.version">version</a> : int,
    <a href="#fld-bext.umid">umid</a> : Word8Vector.vector,
    <a href="#fld-bext.loudnessvalue">loudnessValue</a> : int option,
    <a href="#fld-bext.loudnessrange">loudnessRange</a> : int option,
    <a href="#fld-bext.maxtruepeaklevel">maxTruePeakLevel</a> : int option,
    <a href="#fld-bext.maxmomentaryloudness">maxMomentaryLoudness</a> : int option,
    <a href="#fld-bext.maxshorttermloudness">maxShortTermLoudness</a> : int option,
    <a href="#fld-bext.codinghistory">codingHistory</a> : string
  }
  type <a href="#type-cue_point">cue_point</a> = {
    <a href="#fld-cue_point.id">id</a> : int,
    <a href="#fld-cue_point.position">position</a> : int,
    <a href="#fld-cue_point.datachunkid">dataChunkId</a> : string,
    <a href="#fld-cue_point.chunkstart">chunkStart</a> : int,
    <a href="#fld-cue_point.blockstart">blockStart</a> : int,
    <a href="#fld-cue_point.sampleoffset">sampleOffset</a> : int,
    <a href="#fld-cue_point.label">label</a> : string option,
    <a href="#fld-cue_point.note">note</a> : string option,
    <a href="#fld-cue_point.samplelength">sampleLength</a> : int option
  }
  datatype <a href="#type-loop_type">loop_type</a> = <a href="#con-loopforward">LoopForward</a> | <a href="#con-loopalternating">LoopAlternating</a> | <a href="#con-loopbackward">LoopBackward</a> | <a href="#con-loopother">LoopOther</a> of int
  type <a href="#type-sampler_loop">sampler_loop</a> = {
    <a href="#fld-sampler_loop.id">id</a> : int,
    <a href="#fld-sampler_loop.looptype">loopType</a> : loop_type,
    <a href="#fld-sampler_loop.startframe">startFrame</a> : int,
    <a href="#fld-sampler_loop.endframe">endFrame</a> : int,
    <a href="#fld-sampler_loop.fraction">fraction</a> : int,
    <a href="#fld-sampler_loop.playcount">playCount</a> : int
  }
  type <a href="#type-sampler">sampler</a> = {
    <a href="#fld-sampler.manufacturer">manufacturer</a> : int,
    <a href="#fld-sampler.product">product</a> : int,
    <a href="#fld-sampler.sampleperiodns">samplePeriodNs</a> : int,
    <a href="#fld-sampler.midiunitynote">midiUnityNote</a> : int,
    <a href="#fld-sampler.midipitchfraction">midiPitchFraction</a> : Word32.word,
    <a href="#fld-sampler.smpteformat">smpteFormat</a> : int,
    <a href="#fld-sampler.smpteoffset">smpteOffset</a> : int,
    <a href="#fld-sampler.loops">loops</a> : sampler_loop list
  }
  type <a href="#type-instrument">instrument</a> = {
    <a href="#fld-instrument.unshiftednote">unshiftedNote</a> : int,
    <a href="#fld-instrument.finetunecents">fineTuneCents</a> : int,
    <a href="#fld-instrument.gaindb">gainDb</a> : int,
    <a href="#fld-instrument.lownote">lowNote</a> : int,
    <a href="#fld-instrument.highnote">highNote</a> : int,
    <a href="#fld-instrument.lowvelocity">lowVelocity</a> : int,
    <a href="#fld-instrument.highvelocity">highVelocity</a> : int
  }
  type <a href="#type-peak_entry">peak_entry</a> = {<a href="#fld-peak_entry.value">value</a> : real, <a href="#fld-peak_entry.position">position</a> : int}
  type <a href="#type-peak">peak</a> = {
    <a href="#fld-peak.version">version</a> : int,
    <a href="#fld-peak.timestamp">timestamp</a> : Word32.word,
    <a href="#fld-peak.channels">channels</a> : peak_entry list
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.info">info</a> : Riff.info option,
    <a href="#fld-metadata.bext">bext</a> : bext option,
    <a href="#fld-metadata.cues">cues</a> : cue_point list,
    <a href="#fld-metadata.sampler">sampler</a> : sampler option,
    <a href="#fld-metadata.instrument">instrument</a> : instrument option,
    <a href="#fld-metadata.peak">peak</a> : peak option,
    <a href="#fld-metadata.ixml">ixml</a> : string option,
    <a href="#fld-metadata.axml">axml</a> : string option,
    <a href="#fld-metadata.xmp">xmp</a> : Word8Vector.vector option,
    <a href="#fld-metadata.id3">id3</a> : Word8Vector.vector option,
    <a href="#fld-metadata.rawchunks">rawChunks</a> : Riff.raw_chunk list
  }
  type <a href="#type-header_info">header_info</a> = {
    <a href="#fld-header_info.container">container</a> : container,
    <a href="#fld-header_info.encoding">encoding</a> : encoding,
    <a href="#fld-header_info.extensible">extensible</a> : bool,
    <a href="#fld-header_info.channels">channels</a> : int,
    <a href="#fld-header_info.channellayout">channelLayout</a> : Audio.channel_layout,
    <a href="#fld-header_info.channelmask">channelMask</a> : Word32.word,
    <a href="#fld-header_info.samplerate">sampleRate</a> : int,
    <a href="#fld-header_info.bitspersample">bitsPerSample</a> : int,
    <a href="#fld-header_info.validbitspersample">validBitsPerSample</a> : int,
    <a href="#fld-header_info.blockalign">blockAlign</a> : int,
    <a href="#fld-header_info.byterate">byteRate</a> : int,
    <a href="#fld-header_info.framecount">frameCount</a> : IntInf.int,
    <a href="#fld-header_info.databytes">dataBytes</a> : IntInf.int
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.header">header</a> : header_info,
    <a href="#fld-document.audio">audio</a> : Audio.t,
    <a href="#fld-document.metadata">metadata</a> : metadata
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.mode">mode</a> : parse_mode,
    <a href="#fld-limits.maxchannels">maxChannels</a> : int,
    <a href="#fld-limits.maxsamplerate">maxSampleRate</a> : int,
    <a href="#fld-limits.maxframes">maxFrames</a> : int,
    <a href="#fld-limits.maxdatabytes">maxDataBytes</a> : int,
    <a href="#fld-limits.maxmetadatabytes">maxMetadataBytes</a> : int,
    <a href="#fld-limits.maxchunks">maxChunks</a> : int
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.container">container</a> : container option,
    <a href="#fld-encode_options.encoding">encoding</a> : encoding,
    <a href="#fld-encode_options.extensible">extensible</a> : bool option,
    <a href="#fld-encode_options.blockalign">blockAlign</a> : int option,
    <a href="#fld-encode_options.emitpeak">emitPeak</a> : bool,
    <a href="#fld-encode_options.metadata">metadata</a> : metadata
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-missingfmt">MissingFmt</a>
    | <a href="#con-missingdata">MissingData</a>
    | <a href="#con-invalidfmt">InvalidFmt</a>
    | <a href="#con-unsupportedencoding">UnsupportedEncoding</a>
    | <a href="#con-invalidchunk">InvalidChunk</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
  exception <a href="#exn-waverror">WavError</a> of {<a href="#fld-waverror.code">code</a> : error_code, <a href="#fld-waverror.offset">offset</a> : int option, <a href="#fld-waverror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-defaultmetadata">defaultMetadata</a> : metadata
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; header_info
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; Audio.t
  val <a href="#val-decodewithlimits">decodeWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; Audio.t
  val <a href="#val-decodedocument">decodeDocument</a> : Word8Vector.vector -&gt; document
  val <a href="#val-decodedocumentwithlimits">decodeDocumentWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-decodefile">decodeFile</a> : string -&gt; Audio.t
  val <a href="#val-decodefilewithlimits">decodeFileWithLimits</a> : limits -&gt; string -&gt; Audio.t
  val <a href="#val-decodedocumentfile">decodeDocumentFile</a> : string -&gt; document
  val <a href="#val-decodedocumentfilewithlimits">decodeDocumentFileWithLimits</a> : limits -&gt; string -&gt; document
  val <a href="#val-encode">encode</a> : Audio.t -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : encode_options -&gt; Audio.t -&gt; Word8Vector.vector
  val <a href="#val-encodefile">encodeFile</a> : string -&gt; Audio.t -&gt; unit
  val <a href="#val-encodefilewith">encodeFileWith</a> : encode_options -&gt; string -&gt; Audio.t -&gt; unit
  val <a href="#val-writefile">writeFile</a> : string -&gt; Audio.t -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : encode_options -&gt; string -&gt; Audio.t -&gt; unit
  val <a href="#val-writeatomic">writeAtomic</a> : string -&gt; Audio.t -&gt; unit
  val <a href="#val-writeatomicwith">writeAtomicWith</a> : encode_options -&gt; string -&gt; Audio.t -&gt; unit
  val <a href="#val-updatemetadata">updateMetadata</a> : {<a href="#fld-updatemetadata.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-updatemetadata.metadata">metadata</a> : metadata} -&gt; Word8Vector.vector
  val <a href="#val-updatemetadatawith">updateMetadataWith</a> : (metadata -&gt; metadata) -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-updatemetadatafile">updateMetadataFile</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
  val <a href="#val-updatemetadataatomic">updateMetadataAtomic</a> : (metadata -&gt; metadata) -&gt; string -&gt; unit
  val <a href="#val-computepeak">computePeak</a> : Audio.t -&gt; peak
end
</pre>

## Types

### <a name="type-container"></a>`container`

```sml
datatype container =
    RiffWave
  | Rf64Wave
```

Top-level WAV container format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-riffwave"></a>`RiffWave` |  | Standard 32-bit RIFF `WAVE` container (`<= 4 GiB`). |
| <a name="con-rf64wave"></a>`Rf64Wave` |  | EBU Tech 3306 64-bit `RF64`/`BW64` container with `ds64`. |

### <a name="type-encoding"></a>`encoding`

```sml
datatype encoding =
    Pcm
  | IeeeFloat
  | ALaw
  | MuLaw
  | ImaAdpcm
  | MsAdpcm
```

Audio sample encoding carried by the WAV `fmt` chunk.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pcm"></a>`Pcm` |  | `0x0001` Linear PCM (`U8`, `S16`, `S24`, `S24In32`, `S32`, or non-byte valid bits). |
| <a name="con-ieeefloat"></a>`IeeeFloat` |  | `0x0003` IEEE-754 floating-point (`F32`, `F64`). |
| <a name="con-alaw"></a>`ALaw` |  | `0x0006` ITU-T G.711 8-bit A-Law logarithmic companding. |
| <a name="con-mulaw"></a>`MuLaw` |  | `0x0007` ITU-T G.711 8-bit u-Law logarithmic companding. |
| <a name="con-imaadpcm"></a>`ImaAdpcm` |  | `0x0011` IMA / DVI 4-bit ADPCM block compression. |
| <a name="con-msadpcm"></a>`MsAdpcm` |  | `0x0002` Microsoft 4-bit adaptive predictor ADPCM block compression. |

### <a name="type-parse_mode"></a>`parse_mode`

```sml
datatype parse_mode =
    Strict
  | Lenient
```

Parsing strictness policy for malformed chunks or truncated data.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  | Reject truncated `data`, missing pad bytes, or `fmt`/`fact` inconsistencies. |
| <a name="con-lenient"></a>`Lenient` |  | Tolerate truncated final chunks, missing trailing pad bytes, or `0xFFFFFFFF` sizes. |

### <a name="type-bext"></a>`bext`

```sml
type bext = {
  description : string,
  originator : string,
  originatorReference : string,
  originationDate : string,
  originationTime : string,
  timeReference : IntInf.int,
  version : int,
  umid : Word8Vector.vector,
  loudnessValue : int option,
  loudnessRange : int option,
  maxTruePeakLevel : int option,
  maxMomentaryLoudness : int option,
  maxShortTermLoudness : int option,
  codingHistory : string
}
```

EBU Tech 3285 Broadcast Wave Format ([`bext`](#type-bext) v0/v1/v2) metadata record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bext.description"></a>`description` | `string` | Up to 256-byte ASCII sound description. |
| <a name="fld-bext.originator"></a>`originator` | `string` | Up to 32-byte ASCII originator name. |
| <a name="fld-bext.originatorreference"></a>`originatorReference` | `string` | Up to 32-byte ASCII unique reference. |
| <a name="fld-bext.originationdate"></a>`originationDate` | `string` | `YYYY-MM-DD` creation date. |
| <a name="fld-bext.originationtime"></a>`originationTime` | `string` | `HH:MM:SS` creation time. |
| <a name="fld-bext.timereference"></a>`timeReference` | `IntInf.int` | 64-bit sample offset since midnight. |
| <a name="fld-bext.version"></a>`version` | `int` | BWF version (`0`, `1`, or `2`). |
| <a name="fld-bext.umid"></a>`umid` | `Word8Vector.vector` | 64-byte SMPTE 330M UMID (v1+). |
| <a name="fld-bext.loudnessvalue"></a>`loudnessValue` | `int option` | Integrated loudness in 0.01 LUFS (v2). |
| <a name="fld-bext.loudnessrange"></a>`loudnessRange` | `int option` | Loudness range in 0.01 LU (v2). |
| <a name="fld-bext.maxtruepeaklevel"></a>`maxTruePeakLevel` | `int option` | Maximum true peak in 0.01 dBTP (v2). |
| <a name="fld-bext.maxmomentaryloudness"></a>`maxMomentaryLoudness` | `int option` | Maximum momentary loudness in 0.01 LUFS (v2). |
| <a name="fld-bext.maxshorttermloudness"></a>`maxShortTermLoudness` | `int option` | Maximum short-term loudness in 0.01 LUFS (v2). |
| <a name="fld-bext.codinghistory"></a>`codingHistory` | `string` | Free-form ASCII coding history text. |

### <a name="type-cue_point"></a>`cue_point`

```sml
type cue_point = {
  id : int,
  position : int,
  dataChunkId : string,
  chunkStart : int,
  blockStart : int,
  sampleOffset : int,
  label : string option,
  note : string option,
  sampleLength : int option
}
```

Cue marker / region point combining `cue` and `LIST/adtl` (`labl`, `note`, `ltxt`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cue_point.id"></a>`id` | `int` |  |
| <a name="fld-cue_point.position"></a>`position` | `int` |  |
| <a name="fld-cue_point.datachunkid"></a>`dataChunkId` | `string` |  |
| <a name="fld-cue_point.chunkstart"></a>`chunkStart` | `int` |  |
| <a name="fld-cue_point.blockstart"></a>`blockStart` | `int` |  |
| <a name="fld-cue_point.sampleoffset"></a>`sampleOffset` | `int` |  |
| <a name="fld-cue_point.label"></a>`label` | `string option` |  |
| <a name="fld-cue_point.note"></a>`note` | `string option` |  |
| <a name="fld-cue_point.samplelength"></a>`sampleLength` | `int option` |  |

### <a name="type-loop_type"></a>`loop_type`

```sml
datatype loop_type = LoopForward | LoopAlternating | LoopBackward | LoopOther of int
```

Loop playback direction inside a `smpl` sampler chunk.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-loopforward"></a>`LoopForward` |  |  |
| <a name="con-loopalternating"></a>`LoopAlternating` |  |  |
| <a name="con-loopbackward"></a>`LoopBackward` |  |  |
| <a name="con-loopother"></a>`LoopOther` | `int` |  |

### <a name="type-sampler_loop"></a>`sampler_loop`

```sml
type sampler_loop = {
  id : int,
  loopType : loop_type,
  startFrame : int,
  endFrame : int,
  fraction : int,
  playCount : int
}
```

One loop region inside a `smpl` sampler chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampler_loop.id"></a>`id` | `int` |  |
| <a name="fld-sampler_loop.looptype"></a>`loopType` | `loop_type` |  |
| <a name="fld-sampler_loop.startframe"></a>`startFrame` | `int` |  |
| <a name="fld-sampler_loop.endframe"></a>`endFrame` | `int` |  |
| <a name="fld-sampler_loop.fraction"></a>`fraction` | `int` |  |
| <a name="fld-sampler_loop.playcount"></a>`playCount` | `int` |  |

### <a name="type-sampler"></a>`sampler`

```sml
type sampler = {
  manufacturer : int,
  product : int,
  samplePeriodNs : int,
  midiUnityNote : int,
  midiPitchFraction : Word32.word,
  smpteFormat : int,
  smpteOffset : int,
  loops : sampler_loop list
}
```

WAV `smpl` MIDI sampler metadata chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampler.manufacturer"></a>`manufacturer` | `int` |  |
| <a name="fld-sampler.product"></a>`product` | `int` |  |
| <a name="fld-sampler.sampleperiodns"></a>`samplePeriodNs` | `int` |  |
| <a name="fld-sampler.midiunitynote"></a>`midiUnityNote` | `int` |  |
| <a name="fld-sampler.midipitchfraction"></a>`midiPitchFraction` | `Word32.word` |  |
| <a name="fld-sampler.smpteformat"></a>`smpteFormat` | `int` |  |
| <a name="fld-sampler.smpteoffset"></a>`smpteOffset` | `int` |  |
| <a name="fld-sampler.loops"></a>`loops` | `sampler_loop list` |  |

### <a name="type-instrument"></a>`instrument`

```sml
type instrument = {
  unshiftedNote : int,
  fineTuneCents : int,
  gainDb : int,
  lowNote : int,
  highNote : int,
  lowVelocity : int,
  highVelocity : int
}
```

WAV `inst` MIDI instrument zone metadata chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instrument.unshiftednote"></a>`unshiftedNote` | `int` |  |
| <a name="fld-instrument.finetunecents"></a>`fineTuneCents` | `int` |  |
| <a name="fld-instrument.gaindb"></a>`gainDb` | `int` |  |
| <a name="fld-instrument.lownote"></a>`lowNote` | `int` |  |
| <a name="fld-instrument.highnote"></a>`highNote` | `int` |  |
| <a name="fld-instrument.lowvelocity"></a>`lowVelocity` | `int` |  |
| <a name="fld-instrument.highvelocity"></a>`highVelocity` | `int` |  |

### <a name="type-peak_entry"></a>`peak_entry`

```sml
type peak_entry = {value : real, position : int}
```

Per-channel peak amplitude and frame index inside a `PEAK` chunk.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peak_entry.value"></a>`value` | `real` |  |
| <a name="fld-peak_entry.position"></a>`position` | `int` |  |

### <a name="type-peak"></a>`peak`

```sml
type peak = {
  version : int,
  timestamp : Word32.word,
  channels : peak_entry list
}
```

WAV `PEAK` chunk record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peak.version"></a>`version` | `int` |  |
| <a name="fld-peak.timestamp"></a>`timestamp` | `Word32.word` |  |
| <a name="fld-peak.channels"></a>`channels` | `peak_entry list` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  info : Riff.info option,
  bext : bext option,
  cues : cue_point list,
  sampler : sampler option,
  instrument : instrument option,
  peak : peak option,
  ixml : string option,
  axml : string option,
  xmp : Word8Vector.vector option,
  id3 : Word8Vector.vector option,
  rawChunks : Riff.raw_chunk list
}
```

Complete collection of parsed or writable WAV metadata chunks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.info"></a>`info` | `Riff.info option` | Optional `LIST/INFO` tags. |
| <a name="fld-metadata.bext"></a>`bext` | `bext option` | Optional EBU Tech 3285 Broadcast Wave [`bext`](#type-bext) chunk. |
| <a name="fld-metadata.cues"></a>`cues` | `cue_point list` | `cue` \+ `LIST/adtl` markers and regions. |
| <a name="fld-metadata.sampler"></a>`sampler` | `sampler option` | Optional `smpl` MIDI sampler &amp; loop metadata. |
| <a name="fld-metadata.instrument"></a>`instrument` | `instrument option` | Optional `inst` MIDI instrument zone metadata. |
| <a name="fld-metadata.peak"></a>`peak` | `peak option` | Optional `PEAK` per-channel peak amplitude chunk. |
| <a name="fld-metadata.ixml"></a>`ixml` | `string option` | Optional `iXML` broadcast XML string. |
| <a name="fld-metadata.axml"></a>`axml` | `string option` | Optional `aXML` EBU ADM XML string. |
| <a name="fld-metadata.xmp"></a>`xmp` | `Word8Vector.vector option` | Optional `_PMX` Adobe XMP RDF/XML packet bytes. |
| <a name="fld-metadata.id3"></a>`id3` | `Word8Vector.vector option` | Optional `id3` / `ID3` raw tag payload bytes. |
| <a name="fld-metadata.rawchunks"></a>`rawChunks` | `Riff.raw_chunk list` | Preserved unknown chunks in stream order. |

### <a name="type-header_info"></a>`header_info`

```sml
type header_info = {
  container : container,
  encoding : encoding,
  extensible : bool,
  channels : int,
  channelLayout : Audio.channel_layout,
  channelMask : Word32.word,
  sampleRate : int,
  bitsPerSample : int,
  validBitsPerSample : int,
  blockAlign : int,
  byteRate : int,
  frameCount : IntInf.int,
  dataBytes : IntInf.int
}
```

Decoded WAV header fields returned in O(1) by [`inspectHeader`](#val-inspectheader) and stored on [`document`](#type-document).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_info.container"></a>`container` | `container` | [`RiffWave`](#con-riffwave) or [`Rf64Wave`](#con-rf64wave). |
| <a name="fld-header_info.encoding"></a>`encoding` | `encoding` | Sample encoding ([`Pcm`](#con-pcm), [`IeeeFloat`](#con-ieeefloat), [`ALaw`](#con-alaw), [`MuLaw`](#con-mulaw), [`ImaAdpcm`](#con-imaadpcm), [`MsAdpcm`](#con-msadpcm)). |
| <a name="fld-header_info.extensible"></a>`extensible` | `bool` | True when `fmt` uses `WAVEFORMATEXTENSIBLE` (`0xFFFE`). |
| <a name="fld-header_info.channels"></a>`channels` | `int` | Number of audio channels (`1..65535`). |
| <a name="fld-header_info.channellayout"></a>`channelLayout` | `Audio.channel_layout` | Resolved speaker layout or `Discrete`. |
| <a name="fld-header_info.channelmask"></a>`channelMask` | `Word32.word` | Raw `dwChannelMask` (`0w0` if non-extensible). |
| <a name="fld-header_info.samplerate"></a>`sampleRate` | `int` | Sampling frequency in Hz (`> 0`). |
| <a name="fld-header_info.bitspersample"></a>`bitsPerSample` | `int` | Container bit depth per sample. |
| <a name="fld-header_info.validbitspersample"></a>`validBitsPerSample` | `int` | Valid significant bits per sample (may be `< bitsPerSample` for extensible PCM). |
| <a name="fld-header_info.blockalign"></a>`blockAlign` | `int` | Byte alignment of one sample frame or ADPCM block. |
| <a name="fld-header_info.byterate"></a>`byteRate` | `int` | Nominal stream byte rate (`bytes/sec`). |
| <a name="fld-header_info.framecount"></a>`frameCount` | `IntInf.int` | Total sample frames per channel. |
| <a name="fld-header_info.databytes"></a>`dataBytes` | `IntInf.int` | Byte length of the `data` chunk payload. |

### <a name="type-document"></a>`document`

```sml
type document = {
  header : header_info,
  audio : Audio.t,
  metadata : metadata
}
```

Full decoded WAV document combining header, audio clip, and all metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.header"></a>`header` | `header_info` |  |
| <a name="fld-document.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-document.metadata"></a>`metadata` | `metadata` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  mode : parse_mode,
  maxChannels : int,
  maxSampleRate : int,
  maxFrames : int,
  maxDataBytes : int,
  maxMetadataBytes : int,
  maxChunks : int
}
```

Pre-allocation resource bounds enforced against untrusted WAV / RF64 inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.mode"></a>`mode` | `parse_mode` |  |
| <a name="fld-limits.maxchannels"></a>`maxChannels` | `int` |  |
| <a name="fld-limits.maxsamplerate"></a>`maxSampleRate` | `int` |  |
| <a name="fld-limits.maxframes"></a>`maxFrames` | `int` |  |
| <a name="fld-limits.maxdatabytes"></a>`maxDataBytes` | `int` |  |
| <a name="fld-limits.maxmetadatabytes"></a>`maxMetadataBytes` | `int` |  |
| <a name="fld-limits.maxchunks"></a>`maxChunks` | `int` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  container : container option,
  encoding : encoding,
  extensible : bool option,
  blockAlign : int option,
  emitPeak : bool,
  metadata : metadata
}
```

Complete encoder configuration for [`encodeWith`](#val-encodewith) and [`encodeFileWith`](#val-encodefilewith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.container"></a>`container` | `container option` | `NONE` selects [`RiffWave`](#con-riffwave) (or [`Rf64Wave`](#con-rf64wave) if \>4 GiB); `SOME` forces container. |
| <a name="fld-encode_options.encoding"></a>`encoding` | `encoding` | Target sample encoding ([`Pcm`](#con-pcm), [`IeeeFloat`](#con-ieeefloat), [`ALaw`](#con-alaw), [`MuLaw`](#con-mulaw), [`ImaAdpcm`](#con-imaadpcm), [`MsAdpcm`](#con-msadpcm)). |
| <a name="fld-encode_options.extensible"></a>`extensible` | `bool option` | `NONE` auto-selects `WAVEFORMATEXTENSIBLE` for \>2ch, `S24In32`, or custom speakers. |
| <a name="fld-encode_options.blockalign"></a>`blockAlign` | `int option` | Optional explicit block alignment in bytes for ADPCM encoders. |
| <a name="fld-encode_options.emitpeak"></a>`emitPeak` | `bool` | When true, computes and emits a `PEAK` chunk automatically. |
| <a name="fld-encode_options.metadata"></a>`metadata` | `metadata` | Metadata chunks to embed in the WAV file. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | MissingFmt
  | MissingData
  | InvalidFmt
  | UnsupportedEncoding
  | InvalidChunk
  | TruncatedData
  | LimitExceeded
```

Structured diagnostic categories carried by [`WavError`](#exn-waverror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Not a valid `RIFF`/`RF64` `WAVE` file. |
| <a name="con-missingfmt"></a>`MissingFmt` |  | Missing required `fmt` chunk. |
| <a name="con-missingdata"></a>`MissingData` |  | Missing required `data` chunk. |
| <a name="con-invalidfmt"></a>`InvalidFmt` |  | Malformed `fmt` fields (zero channels, rate, blockAlign, invalid bit depth). |
| <a name="con-unsupportedencoding"></a>`UnsupportedEncoding` |  | Unrecognized or unsupported `wFormatTag` / `SubFormat` GUID. |
| <a name="con-invalidchunk"></a>`InvalidChunk` |  | Malformed RIFF/RF64/`fact`/ADPCM/metadata chunk structure. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input stream ended prematurely before declared bytes completed. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Channels, sample rate, frames, data bytes, or metadata exceeded [`limits`](#type-limits). |

### <a name="exn-waverror"></a>`WavError`

```sml
exception WavError of {code : error_code, offset : int option, message : string}
```

Raised on malformed WAV/RF64 input, unsupported codecs, or security limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waverror.code"></a>`code` | `error_code` |  |
| <a name="fld-waverror.offset"></a>`offset` | `int option` |  |
| <a name="fld-waverror.message"></a>`message` | `string` |  |

## Defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default lenient limits (64 channels, 768 kHz, 134M frames, 256 MiB data, 16 MiB metadata, 4096 chunks).

**Example** `#mode defaultLimits = Lenient andalso #maxChannels defaultLimits = 64`

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict limits rejecting truncated `data`, missing alignment pad bytes, and invalid `fact` counts.

**Example** `#mode strictLimits = Strict`

### <a name="val-defaultmetadata"></a>`defaultMetadata`

```sml
val defaultMetadata : metadata
```

Empty metadata record with all optional fields `NONE` and empty cue/raw chunk lists.

**Example** `null (#cues defaultMetadata) andalso null (#rawChunks defaultMetadata)`

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encoding options (auto RIFF/RF64, [`Pcm`](#con-pcm) or [`IeeeFloat`](#con-ieeefloat) matching [`Audio.sampleFormat`](../../audio/sig/AUDIO.md#val-sampleformat), auto extensible, empty metadata).

## Non-Decoding Inspection &amp; Decoding

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header_info
```

`inspectHeader bytes` validates the RIFF/RF64 header, `fmt`, `fact`, and `data` bounds in O(1) without decoding samples.

**Raises** [`WavError`](#exn-waverror) on invalid WAV structure or unsupported format tag.

**Example** `let val a = Audio.silence {frames = 10, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved} val h = inspectHeader (encode a) in #sampleRate h = 48000 andalso #channels h = 2 andalso #frameCount h = IntInf.fromInt 10 end`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> Audio.t
```

`decode bytes` decodes a WAV/RF64 byte vector into [`Audio.t`](../../audio/sig/AUDIO.md#type-t) using [`defaultLimits`](#val-defaultlimits).

**Raises** [`WavError`](#exn-waverror) on malformed input or limit violations.

### <a name="val-decodewithlimits"></a>`decodeWithLimits`

```sml
val decodeWithLimits : limits -> Word8Vector.vector -> Audio.t
```

`decodeWithLimits limits bytes` decodes a WAV/RF64 byte vector enforcing `limits` before allocating sample buffers.

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : Word8Vector.vector -> document
```

`decodeDocument bytes` decodes header, audio, and all metadata chunks using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodedocumentwithlimits"></a>`decodeDocumentWithLimits`

```sml
val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
```

`decodeDocumentWithLimits limits bytes` decodes a full WAV/RF64 document enforcing `limits`.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : string -> Audio.t
```

`decodeFile path` reads and decodes a WAV/RF64 file from disk using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodefilewithlimits"></a>`decodeFileWithLimits`

```sml
val decodeFileWithLimits : limits -> string -> Audio.t
```

`decodeFileWithLimits limits path` reads and decodes a WAV/RF64 file enforcing `limits` and bounded file I/O.

### <a name="val-decodedocumentfile"></a>`decodeDocumentFile`

```sml
val decodeDocumentFile : string -> document
```

`decodeDocumentFile path` reads and decodes a full WAV/RF64 document from disk using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodedocumentfilewithlimits"></a>`decodeDocumentFileWithLimits`

```sml
val decodeDocumentFileWithLimits : limits -> string -> document
```

`decodeDocumentFileWithLimits limits path` reads and decodes a full WAV/RF64 document enforcing `limits` and bounded file I/O.

## Encoding &amp; Surgical Metadata Update

### <a name="val-encode"></a>`encode`

```sml
val encode : Audio.t -> Word8Vector.vector
```

`encode audio` encodes `audio` to a WAV byte vector matching `Audio.sampleFormat audio` ([`Pcm`](#con-pcm) or [`IeeeFloat`](#con-ieeefloat)).

**Example** `let val a = Audio.silence {frames = 4, sampleRate = 44100, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved} val b = decode (encode a) in Audio.frameCount b = 4 andalso Audio.sampleRate b = 44100 end`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_options -> Audio.t -> Word8Vector.vector
```

`encodeWith opts audio` encodes `audio` with explicit container, encoding, extensible flag, ADPCM block alignment, peak emission, and metadata.

### <a name="val-encodefile"></a>`encodeFile`

```sml
val encodeFile : string -> Audio.t -> unit
```

`encodeFile path audio` writes `encode audio` directly to `path`.

### <a name="val-encodefilewith"></a>`encodeFileWith`

```sml
val encodeFileWith : encode_options -> string -> Audio.t -> unit
```

`encodeFileWith opts path audio` writes `encodeWith opts audio` directly to `path`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> Audio.t -> unit
```

`writeFile path audio` writes `encode audio` directly to `path`.

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : encode_options -> string -> Audio.t -> unit
```

`writeFileWith opts path audio` writes `encodeWith opts audio` directly to `path`.

### <a name="val-writeatomic"></a>`writeAtomic`

```sml
val writeAtomic : string -> Audio.t -> unit
```

`writeAtomic path audio` crash-atomically writes `encode audio` to `path`.

### <a name="val-writeatomicwith"></a>`writeAtomicWith`

```sml
val writeAtomicWith : encode_options -> string -> Audio.t -> unit
```

`writeAtomicWith opts path audio` crash-atomically writes `encodeWith opts audio` to `path`.

### <a name="val-updatemetadata"></a>`updateMetadata`

```sml
val updateMetadata : {bytes : Word8Vector.vector, metadata : metadata} -> Word8Vector.vector
```

`updateMetadata {bytes, metadata}` rewrites metadata chunks in a WAV/RF64 buffer.

Preserves the `fmt` and raw `data` chunks byte-for-byte without decoding
or re-encoding audio samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updatemetadata.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-updatemetadata.metadata"></a>`metadata` | `metadata` |  |

### <a name="val-updatemetadatawith"></a>`updateMetadataWith`

```sml
val updateMetadataWith : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector
```

`updateMetadataWith f bytes` transforms existing WAV/RF64 metadata in `bytes` via `f` while preserving audio samples.

### <a name="val-updatemetadatafile"></a>`updateMetadataFile`

```sml
val updateMetadataFile : (metadata -> metadata) -> string -> unit
```

`updateMetadataFile f path` rewrites metadata in the WAV/RF64 file at `path` in-place via `f`.

### <a name="val-updatemetadataatomic"></a>`updateMetadataAtomic`

```sml
val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
```

`updateMetadataAtomic f path` crash-atomically updates metadata in the WAV/RF64 file at `path` via `f`.

### <a name="val-computepeak"></a>`computePeak`

```sml
val computePeak : Audio.t -> peak
```

`computePeak audio` computes a `PEAK` chunk record containing each channel's maximum absolute amplitude and frame index.

## See also

`AUDIO`, `RIFF`, [`WAV_STREAM`](../sig/WAV_STREAM.md)

---

<sub>Generated by runedoc from lib/wav/wav\_sig.sml; do not edit.</sub>
