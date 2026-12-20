# signature WAV_STREAM

[WAVE, WAVEFORMATEXTENSIBLE, RF64, and Broadcast Wave Codec](../README.md) &rsaquo; Audio and MIDI &rsaquo; **WAV_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/wav/wav\_stream\_sig.sml](../../../../lib/wav/wav_stream_sig.sml) |

## Synopsis

```sml
signature WAV_STREAM
structure WavStream :> WAV_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`WavStream`](../str/WavStream.md) | Constant-memory block-streaming WAVE and RF64 file reader and writer (docs/plans/lib/audio.md, M8). | [lib/wav/wav\_stream.sml](../../../../lib/wav/wav_stream.sml) |

Constant-memory block-streaming WAVE and EBU Tech 3306 RF64 file reader and
writer (docs/plans/lib/audio.md, M8).

Streams arbitrarily large PCM / IEEE Float WAV and RF64 files block-by-block
in O(blockFrames) memory, reserving a 28-byte `JUNK` header on write and
promoting it to `RF64` \+ `ds64` automatically when requested or when the
payload exceeds 4 GiB.

## Interface

<pre>
signature WAV_STREAM =
sig
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : Wav.limits -&gt; string -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; Wav.header_info
  val <a href="#val-framesremaining">framesRemaining</a> : reader -&gt; IntInf.int
  val <a href="#val-readframes">readFrames</a> : reader * int -&gt; Audio.t option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-foldframes">foldFrames</a> : Wav.limits -&gt; {<a href="#fld-foldframes.path">path</a> : string, <a href="#fld-foldframes.blockframes">blockFrames</a> : int} -&gt; (Audio.t * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-openwriter">openWriter</a> : {
    <a href="#fld-openwriter.path">path</a> : string,
    <a href="#fld-openwriter.samplerate">sampleRate</a> : int,
    <a href="#fld-openwriter.format">format</a> : Audio.sample_format,
    <a href="#fld-openwriter.layout">layout</a> : Audio.channel_layout,
    <a href="#fld-openwriter.rf64">rf64</a> : bool,
    <a href="#fld-openwriter.metadata">metadata</a> : Wav.metadata
  } -&gt; writer
  val <a href="#val-writeframes">writeFrames</a> : writer * Audio.t -&gt; unit
  val <a href="#val-frameswritten">framesWritten</a> : writer -&gt; IntInf.int
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Streaming WAV/RF64 file reader positioned at the `data` chunk.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming WAV/RF64 file writer supporting incremental block writes.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Wav.limits -> string -> reader
```

`openReader limits path` opens a WAV/RF64 file, validates its header without loading `data`, and returns a streaming [`reader`](#type-reader).

**Raises** [`Wav.WavError`](../sig/WAV.md#exn-waverror) on malformed headers, unsupported streaming encodings, or limit violations.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> Wav.header_info
```

`readerHeader r` returns the [`Wav.header_info`](../sig/WAV.md#type-header_info) parsed when `r` was opened.

### <a name="val-framesremaining"></a>`framesRemaining`

```sml
val framesRemaining : reader -> IntInf.int
```

`framesRemaining r` returns the number of unread sample frames left in `r`.

### <a name="val-readframes"></a>`readFrames`

```sml
val readFrames : reader * int -> Audio.t option
```

`readFrames (r, maxFrames)` reads up to `maxFrames` sample frames from `r` into a compact [`Audio.t`](../../audio/sig/AUDIO.md#type-t).

Returns `NONE` at end-of-data, if `r` is closed, or if `maxFrames <= 0`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying binary file handle (idempotent).

### <a name="val-foldframes"></a>`foldFrames`

```sml
val foldFrames : Wav.limits -> {path : string, blockFrames : int} -> (Audio.t * 'a -> 'a) -> 'a -> 'a
```

`foldFrames limits {path, blockFrames} f init` folds `f (block, acc)` over every non-empty block of `path` and always closes the file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldframes.path"></a>`path` | `string` |  |
| <a name="fld-foldframes.blockframes"></a>`blockFrames` | `int` |  |

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : {
  path : string,
  sampleRate : int,
  format : Audio.sample_format,
  layout : Audio.channel_layout,
  rf64 : bool,
  metadata : Wav.metadata
} -> writer
```

`openWriter spec` opens `path` for streaming linear PCM or IEEE Float WAV/RF64 output.

Reserves a 28-byte `JUNK` chunk immediately after the [`RIFF`](../../riff/sig/RIFF.md) header so [`closeWriter`](#val-closewriter) can patch either standard [`RIFF`](../../riff/sig/RIFF.md) or EBU Tech 3306 `RF64` (`ds64`) in-place.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.path"></a>`path` | `string` |  |
| <a name="fld-openwriter.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-openwriter.format"></a>`format` | `Audio.sample_format` |  |
| <a name="fld-openwriter.layout"></a>`layout` | `Audio.channel_layout` |  |
| <a name="fld-openwriter.rf64"></a>`rf64` | `bool` |  |
| <a name="fld-openwriter.metadata"></a>`metadata` | `Wav.metadata` |  |

### <a name="val-writeframes"></a>`writeFrames`

```sml
val writeFrames : writer * Audio.t -> unit
```

`writeFrames (w, clip)` appends all frames of `clip` to `w` (converting format/packing automatically if needed).

**Raises** [`Wav.WavError`](../sig/WAV.md#exn-waverror) if `clip` has mismatched sample rate or channel count or if `w` is closed.

### <a name="val-frameswritten"></a>`framesWritten`

```sml
val framesWritten : writer -> IntInf.int
```

`framesWritten w` returns the total frames written to `w` so far.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` appends any 2-byte pad byte, backpatches the [`RIFF`](../../riff/sig/RIFF.md)/`RF64` header sizes in-place, and closes `w`.

## See also

[`WAV`](../sig/WAV.md), `AUDIO`

---

<sub>Generated by runedoc from lib/wav/wav\_stream\_sig.sml; do not edit.</sub>
