# signature FLAC_STREAM

[RFC 9639 Free Lossless Audio Codec (FLAC &amp; Ogg FLAC)](../README.md) &rsaquo; Audio and MIDI &rsaquo; **FLAC_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/flac/flac\_stream\_sig.sml](../../../../lib/flac/flac_stream_sig.sml) |

## Synopsis

```sml
signature FLAC_STREAM
structure FlacStream :> FLAC_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FlacStream`](../str/FlacStream.md) | Constant-memory frame-by-frame streaming Native FLAC reader (with SEEKTABLE sample-accurate seeking) and streaming writer with in-place STREAMINFO + MD5 backpatching (docs/plans/lib/flac.md, M6). | [lib/flac/flac\_stream.sml](../../../../lib/flac/flac_stream.sml) |

Constant-memory frame-by-frame streaming FLAC reader (with `SEEKTABLE`
sample-accurate seeking) and streaming FLAC writer with in-place
`STREAMINFO` \+ MD5 backpatching (docs/plans/lib/flac.md, M6).

## Interface

<pre>
signature FLAC_STREAM =
sig
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : Flac.limits -&gt; string -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; Flac.header_info
  val <a href="#val-readermetadata">readerMetadata</a> : reader -&gt; Flac.metadata
  val <a href="#val-currentsample">currentSample</a> : reader -&gt; IntInf.int
  val <a href="#val-readframe">readFrame</a> : reader -&gt; Audio.t option
  val <a href="#val-seektosample">seekToSample</a> : reader * IntInf.int -&gt; unit
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-foldframes">foldFrames</a> : Flac.limits -&gt; string -&gt; (Audio.t * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-openwriter">openWriter</a> : {
    <a href="#fld-openwriter.path">path</a> : string,
    <a href="#fld-openwriter.samplerate">sampleRate</a> : int,
    <a href="#fld-openwriter.format">format</a> : Audio.sample_format,
    <a href="#fld-openwriter.layout">layout</a> : Audio.channel_layout,
    <a href="#fld-openwriter.level">level</a> : int,
    <a href="#fld-openwriter.blocksize">blockSize</a> : int option,
    <a href="#fld-openwriter.metadata">metadata</a> : Flac.metadata
  } -&gt; writer
  val <a href="#val-writeframes">writeFrames</a> : writer * Audio.t -&gt; unit
  val <a href="#val-sampleswritten">samplesWritten</a> : writer -&gt; IntInf.int
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Streaming Native FLAC file reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Streaming Native FLAC file writer supporting incremental block writes.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : Flac.limits -> string -> reader
```

`openReader limits path` opens a Native FLAC file, parses its metadata headers without decoding audio frames, and returns a streaming [`reader`](#type-reader).

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> Flac.header_info
```

`readerHeader r` returns the [`Flac.header_info`](../sig/FLAC.md#type-header_info) parsed when `r` was opened.

### <a name="val-readermetadata"></a>`readerMetadata`

```sml
val readerMetadata : reader -> Flac.metadata
```

`readerMetadata r` returns the [`Flac.metadata`](../sig/FLAC.md#type-metadata) parsed when `r` was opened.

### <a name="val-currentsample"></a>`currentSample`

```sml
val currentSample : reader -> IntInf.int
```

`currentSample r` returns the 0-based sample index of the next frame to be read.

### <a name="val-readframe"></a>`readFrame`

```sml
val readFrame : reader -> Audio.t option
```

`readFrame r` decodes and returns the next FLAC frame as `SOME clip`, or `NONE` at end-of-stream.

### <a name="val-seektosample"></a>`seekToSample`

```sml
val seekToSample : reader * IntInf.int -> unit
```

`seekToSample (r, targetSample)` seeks `r` to `targetSample` using `SEEKTABLE` and frame sync.

Trims cleanly so the next [`readFrame`](#val-readframe) begins at exact sample `targetSample`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes the underlying binary file handle (idempotent).

### <a name="val-foldframes"></a>`foldFrames`

```sml
val foldFrames : Flac.limits -> string -> (Audio.t * 'a -> 'a) -> 'a -> 'a
```

`foldFrames limits path f init` folds `f (frameClip, acc)` over every frame of `path` in O(1) memory and always closes the file.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : {
  path : string,
  sampleRate : int,
  format : Audio.sample_format,
  layout : Audio.channel_layout,
  level : int,
  blockSize : int option,
  metadata : Flac.metadata
} -> writer
```

`openWriter spec` opens `path` for constant-memory streaming Native FLAC encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwriter.path"></a>`path` | `string` |  |
| <a name="fld-openwriter.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-openwriter.format"></a>`format` | `Audio.sample_format` |  |
| <a name="fld-openwriter.layout"></a>`layout` | `Audio.channel_layout` |  |
| <a name="fld-openwriter.level"></a>`level` | `int` |  |
| <a name="fld-openwriter.blocksize"></a>`blockSize` | `int option` |  |
| <a name="fld-openwriter.metadata"></a>`metadata` | `Flac.metadata` |  |

### <a name="val-writeframes"></a>`writeFrames`

```sml
val writeFrames : writer * Audio.t -> unit
```

`writeFrames (w, clip)` encodes and streams frames from `clip` into `w`, updating the running RFC 1321 MD5 digest.

### <a name="val-sampleswritten"></a>`samplesWritten`

```sml
val samplesWritten : writer -> IntInf.int
```

`samplesWritten w` returns the total sample frames written to `w` so far.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes any buffered partial block, backpatches `STREAMINFO` (totalSamples, min/maxFrameSize, MD5) in-place, and closes `w`.

## See also

[`FLAC`](../sig/FLAC.md), `AUDIO`

---

<sub>Generated by runedoc from lib/flac/flac\_stream\_sig.sml; do not edit.</sub>
