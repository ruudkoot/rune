# signature FLAC

[RFC 9639 Free Lossless Audio Codec (FLAC &amp; Ogg FLAC)](../README.md) &rsaquo; Audio and MIDI &rsaquo; **FLAC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/flac/flac\_sig.sml](../../../../lib/flac/flac_sig.sml) |

## Synopsis

```sml
signature FLAC
structure Flac :> FLAC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Flac`](../str/Flac.md) | IETF RFC 9639 Native FLAC &amp; Ogg FLAC codec (docs/plans/lib/flac.md, M2-M5). | [lib/flac/flac.sml](../../../../lib/flac/flac.sml) |

IETF RFC 9639 Free Lossless Audio Codec (FLAC) and RFC 9639 section 10 Ogg
FLAC reader, O(1) header inspector, compression-level 0..8 lossless encoder,
complete metadata codec, and surgical metadata updater over `lib/audio`,
`lib/ogg`, `lib/compress`, and `lib/digest`.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Non-Decoding Header Inspection &amp; Decoding](#non-decoding-header-inspection--decoding) &middot;
[Encoding &amp; Surgical Metadata Update](#encoding--surgical-metadata-update)

## Interface

<pre>
signature FLAC =
sig
  datatype <a href="#type-container">container</a> =
      <a href="#con-nativeflac">NativeFlac</a>
    | <a href="#con-oggflac">OggFlac</a>
  datatype <a href="#type-parse_mode">parse_mode</a> =
      <a href="#con-strict">Strict</a>
    | <a href="#con-lenient">Lenient</a>
  type <a href="#type-stream_info">stream_info</a> = {
    <a href="#fld-stream_info.minblocksize">minBlockSize</a> : int,
    <a href="#fld-stream_info.maxblocksize">maxBlockSize</a> : int,
    <a href="#fld-stream_info.minframesize">minFrameSize</a> : int,
    <a href="#fld-stream_info.maxframesize">maxFrameSize</a> : int,
    <a href="#fld-stream_info.samplerate">sampleRate</a> : int,
    <a href="#fld-stream_info.channels">channels</a> : int,
    <a href="#fld-stream_info.bitspersample">bitsPerSample</a> : int,
    <a href="#fld-stream_info.totalsamples">totalSamples</a> : IntInf.int,
    <a href="#fld-stream_info.md5">md5</a> : Word8Vector.vector
  }
  type <a href="#type-seek_point">seek_point</a> = {
    <a href="#fld-seek_point.samplenumber">sampleNumber</a> : IntInf.int,
    <a href="#fld-seek_point.streamoffset">streamOffset</a> : IntInf.int,
    <a href="#fld-seek_point.framesamples">frameSamples</a> : int
  }
  type <a href="#type-application_block">application_block</a> = {
    <a href="#fld-application_block.id">id</a> : string,
    <a href="#fld-application_block.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-cuesheet_index">cuesheet_index</a> = {
    <a href="#fld-cuesheet_index.offset">offset</a> : IntInf.int,
    <a href="#fld-cuesheet_index.number">number</a> : int
  }
  type <a href="#type-cuesheet_track">cuesheet_track</a> = {
    <a href="#fld-cuesheet_track.offset">offset</a> : IntInf.int,
    <a href="#fld-cuesheet_track.number">number</a> : int,
    <a href="#fld-cuesheet_track.isrc">isrc</a> : string,
    <a href="#fld-cuesheet_track.isaudio">isAudio</a> : bool,
    <a href="#fld-cuesheet_track.preemphasis">preEmphasis</a> : bool,
    <a href="#fld-cuesheet_track.indices">indices</a> : cuesheet_index list
  }
  type <a href="#type-cuesheet">cuesheet</a> = {
    <a href="#fld-cuesheet.mediacatalognumber">mediaCatalogNumber</a> : string,
    <a href="#fld-cuesheet.leadinsamples">leadInSamples</a> : IntInf.int,
    <a href="#fld-cuesheet.iscompactdisc">isCompactDisc</a> : bool,
    <a href="#fld-cuesheet.tracks">tracks</a> : cuesheet_track list
  }
  type <a href="#type-picture">picture</a> = {
    <a href="#fld-picture.picturetype">pictureType</a> : int,
    <a href="#fld-picture.mimetype">mimeType</a> : string,
    <a href="#fld-picture.description">description</a> : string,
    <a href="#fld-picture.width">width</a> : int,
    <a href="#fld-picture.height">height</a> : int,
    <a href="#fld-picture.colordepth">colorDepth</a> : int,
    <a href="#fld-picture.indexedcolors">indexedColors</a> : int,
    <a href="#fld-picture.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-raw_block">raw_block</a> = {
    <a href="#fld-raw_block.blocktype">blockType</a> : int,
    <a href="#fld-raw_block.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.vorbiscomment">vorbisComment</a> : Ogg.vorbis_comment option,
    <a href="#fld-metadata.seektable">seekTable</a> : seek_point list,
    <a href="#fld-metadata.pictures">pictures</a> : picture list,
    <a href="#fld-metadata.cuesheet">cuesheet</a> : cuesheet option,
    <a href="#fld-metadata.applications">applications</a> : application_block list,
    <a href="#fld-metadata.paddingbytes">paddingBytes</a> : int,
    <a href="#fld-metadata.rawblocks">rawBlocks</a> : raw_block list
  }
  type <a href="#type-header_info">header_info</a> = {
    <a href="#fld-header_info.container">container</a> : container,
    <a href="#fld-header_info.streaminfo">streamInfo</a> : stream_info,
    <a href="#fld-header_info.channellayout">channelLayout</a> : Audio.channel_layout,
    <a href="#fld-header_info.audiooffset">audioOffset</a> : int
  }
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.header">header</a> : header_info,
    <a href="#fld-document.audio">audio</a> : Audio.t,
    <a href="#fld-document.metadata">metadata</a> : metadata
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.mode">mode</a> : parse_mode,
    <a href="#fld-limits.verifymd5">verifyMd5</a> : bool,
    <a href="#fld-limits.maxchannels">maxChannels</a> : int,
    <a href="#fld-limits.maxsamplerate">maxSampleRate</a> : int,
    <a href="#fld-limits.maxblocksize">maxBlockSize</a> : int,
    <a href="#fld-limits.maxtotalsamples">maxTotalSamples</a> : int,
    <a href="#fld-limits.maxdatabytes">maxDataBytes</a> : int,
    <a href="#fld-limits.maxmetadatabytes">maxMetadataBytes</a> : int,
    <a href="#fld-limits.maxmetadatablocks">maxMetadataBlocks</a> : int
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.container">container</a> : container,
    <a href="#fld-encode_options.level">level</a> : int,
    <a href="#fld-encode_options.blocksize">blockSize</a> : int option,
    <a href="#fld-encode_options.bitspersample">bitsPerSample</a> : int option,
    <a href="#fld-encode_options.emitseektable">emitSeekTable</a> : bool,
    <a href="#fld-encode_options.verify">verify</a> : bool,
    <a href="#fld-encode_options.metadata">metadata</a> : metadata
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidsignature">InvalidSignature</a>
    | <a href="#con-invalidmetadata">InvalidMetadata</a>
    | <a href="#con-invalidframe">InvalidFrame</a>
    | <a href="#con-badcrc">BadCrc</a>
    | <a href="#con-badmd5">BadMd5</a>
    | <a href="#con-unsupportedformat">UnsupportedFormat</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
  exception <a href="#exn-flacerror">FlacError</a> of {<a href="#fld-flacerror.code">code</a> : error_code, <a href="#fld-flacerror.offset">offset</a> : int option, <a href="#fld-flacerror.message">message</a> : string}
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
  val <a href="#val-computepcmmd5">computePcmMd5</a> : {<a href="#fld-computepcmmd5.bitspersample">bitsPerSample</a> : int} -&gt; Audio.t -&gt; Word8Vector.vector
end
</pre>

## Types

### <a name="type-container"></a>`container`

```sml
datatype container =
    NativeFlac
  | OggFlac
```

Container wrapper carrying the FLAC stream.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nativeflac"></a>`NativeFlac` |  | Native `.flac` stream beginning with `"fLaC"`. |
| <a name="con-oggflac"></a>`OggFlac` |  | RFC 9639 section 10 `.oga`/`.ogg` stream wrapped in RFC 3533 Ogg pages. |

### <a name="type-parse_mode"></a>`parse_mode`

```sml
datatype parse_mode =
    Strict
  | Lenient
```

Parsing strictness for CRC-8/CRC-16/MD5 and non-standard prefixes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  | Reject CRC-8, CRC-16, MD5 mismatches, negative LPC shifts, and ID3 prefixes. |
| <a name="con-lenient"></a>`Lenient` |  | Tolerate leading ID3v2 tags, non-fatal CRC issues, or trailing truncation. |

### <a name="type-stream_info"></a>`stream_info`

```sml
type stream_info = {
  minBlockSize : int,
  maxBlockSize : int,
  minFrameSize : int,
  maxFrameSize : int,
  sampleRate : int,
  channels : int,
  bitsPerSample : int,
  totalSamples : IntInf.int,
  md5 : Word8Vector.vector
}
```

RFC 9639 section 8.2 `STREAMINFO` block (metadata type 0).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_info.minblocksize"></a>`minBlockSize` | `int` |  |
| <a name="fld-stream_info.maxblocksize"></a>`maxBlockSize` | `int` |  |
| <a name="fld-stream_info.minframesize"></a>`minFrameSize` | `int` |  |
| <a name="fld-stream_info.maxframesize"></a>`maxFrameSize` | `int` |  |
| <a name="fld-stream_info.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-stream_info.channels"></a>`channels` | `int` |  |
| <a name="fld-stream_info.bitspersample"></a>`bitsPerSample` | `int` |  |
| <a name="fld-stream_info.totalsamples"></a>`totalSamples` | `IntInf.int` |  |
| <a name="fld-stream_info.md5"></a>`md5` | `Word8Vector.vector` |  |

### <a name="type-seek_point"></a>`seek_point`

```sml
type seek_point = {
  sampleNumber : IntInf.int,
  streamOffset : IntInf.int,
  frameSamples : int
}
```

One entry in a `SEEKTABLE` metadata block (type 3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seek_point.samplenumber"></a>`sampleNumber` | `IntInf.int` |  |
| <a name="fld-seek_point.streamoffset"></a>`streamOffset` | `IntInf.int` |  |
| <a name="fld-seek_point.framesamples"></a>`frameSamples` | `int` |  |

### <a name="type-application_block"></a>`application_block`

```sml
type application_block = {
  id : string,
  data : Word8Vector.vector
}
```

One `APPLICATION` metadata block (type 2, 4-byte ID + payload).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-application_block.id"></a>`id` | `string` |  |
| <a name="fld-application_block.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-cuesheet_index"></a>`cuesheet_index`

```sml
type cuesheet_index = {
  offset : IntInf.int,
  number : int
}
```

One index point inside a `CUESHEET` track.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cuesheet_index.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-cuesheet_index.number"></a>`number` | `int` |  |

### <a name="type-cuesheet_track"></a>`cuesheet_track`

```sml
type cuesheet_track = {
  offset : IntInf.int,
  number : int,
  isrc : string,
  isAudio : bool,
  preEmphasis : bool,
  indices : cuesheet_index list
}
```

One track inside a `CUESHEET` metadata block (type 5).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cuesheet_track.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-cuesheet_track.number"></a>`number` | `int` |  |
| <a name="fld-cuesheet_track.isrc"></a>`isrc` | `string` |  |
| <a name="fld-cuesheet_track.isaudio"></a>`isAudio` | `bool` |  |
| <a name="fld-cuesheet_track.preemphasis"></a>`preEmphasis` | `bool` |  |
| <a name="fld-cuesheet_track.indices"></a>`indices` | `cuesheet_index list` |  |

### <a name="type-cuesheet"></a>`cuesheet`

```sml
type cuesheet = {
  mediaCatalogNumber : string,
  leadInSamples : IntInf.int,
  isCompactDisc : bool,
  tracks : cuesheet_track list
}
```

RFC 9639 section 8.7 `CUESHEET` metadata block (type 5).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cuesheet.mediacatalognumber"></a>`mediaCatalogNumber` | `string` |  |
| <a name="fld-cuesheet.leadinsamples"></a>`leadInSamples` | `IntInf.int` |  |
| <a name="fld-cuesheet.iscompactdisc"></a>`isCompactDisc` | `bool` |  |
| <a name="fld-cuesheet.tracks"></a>`tracks` | `cuesheet_track list` |  |

### <a name="type-picture"></a>`picture`

```sml
type picture = {
  pictureType : int,
  mimeType : string,
  description : string,
  width : int,
  height : int,
  colorDepth : int,
  indexedColors : int,
  data : Word8Vector.vector
}
```

RFC 9639 section 8.8 `PICTURE` cover-art metadata block (type 6).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-picture.picturetype"></a>`pictureType` | `int` |  |
| <a name="fld-picture.mimetype"></a>`mimeType` | `string` |  |
| <a name="fld-picture.description"></a>`description` | `string` |  |
| <a name="fld-picture.width"></a>`width` | `int` |  |
| <a name="fld-picture.height"></a>`height` | `int` |  |
| <a name="fld-picture.colordepth"></a>`colorDepth` | `int` |  |
| <a name="fld-picture.indexedcolors"></a>`indexedColors` | `int` |  |
| <a name="fld-picture.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-raw_block"></a>`raw_block`

```sml
type raw_block = {
  blockType : int,
  data : Word8Vector.vector
}
```

Preserved unrecognized metadata block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_block.blocktype"></a>`blockType` | `int` |  |
| <a name="fld-raw_block.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  vorbisComment : Ogg.vorbis_comment option,
  seekTable : seek_point list,
  pictures : picture list,
  cuesheet : cuesheet option,
  applications : application_block list,
  paddingBytes : int,
  rawBlocks : raw_block list
}
```

Complete collection of FLAC metadata blocks (excluding mandatory `STREAMINFO`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.vorbiscomment"></a>`vorbisComment` | `Ogg.vorbis_comment option` |  |
| <a name="fld-metadata.seektable"></a>`seekTable` | `seek_point list` |  |
| <a name="fld-metadata.pictures"></a>`pictures` | `picture list` |  |
| <a name="fld-metadata.cuesheet"></a>`cuesheet` | `cuesheet option` |  |
| <a name="fld-metadata.applications"></a>`applications` | `application_block list` |  |
| <a name="fld-metadata.paddingbytes"></a>`paddingBytes` | `int` |  |
| <a name="fld-metadata.rawblocks"></a>`rawBlocks` | `raw_block list` |  |

### <a name="type-header_info"></a>`header_info`

```sml
type header_info = {
  container : container,
  streamInfo : stream_info,
  channelLayout : Audio.channel_layout,
  audioOffset : int
}
```

Decoded header information returned in O(1) by [`inspectHeader`](#val-inspectheader) and carried on [`document`](#type-document).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_info.container"></a>`container` | `container` |  |
| <a name="fld-header_info.streaminfo"></a>`streamInfo` | `stream_info` |  |
| <a name="fld-header_info.channellayout"></a>`channelLayout` | `Audio.channel_layout` |  |
| <a name="fld-header_info.audiooffset"></a>`audioOffset` | `int` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  header : header_info,
  audio : Audio.t,
  metadata : metadata
}
```

Complete decoded FLAC document combining header, lossless audio clip, and all metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.header"></a>`header` | `header_info` |  |
| <a name="fld-document.audio"></a>`audio` | `Audio.t` |  |
| <a name="fld-document.metadata"></a>`metadata` | `metadata` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  mode : parse_mode,
  verifyMd5 : bool,
  maxChannels : int,
  maxSampleRate : int,
  maxBlockSize : int,
  maxTotalSamples : int,
  maxDataBytes : int,
  maxMetadataBytes : int,
  maxMetadataBlocks : int
}
```

Pre-allocation resource bounds enforced against untrusted FLAC / Ogg FLAC inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.mode"></a>`mode` | `parse_mode` |  |
| <a name="fld-limits.verifymd5"></a>`verifyMd5` | `bool` |  |
| <a name="fld-limits.maxchannels"></a>`maxChannels` | `int` |  |
| <a name="fld-limits.maxsamplerate"></a>`maxSampleRate` | `int` |  |
| <a name="fld-limits.maxblocksize"></a>`maxBlockSize` | `int` |  |
| <a name="fld-limits.maxtotalsamples"></a>`maxTotalSamples` | `int` |  |
| <a name="fld-limits.maxdatabytes"></a>`maxDataBytes` | `int` |  |
| <a name="fld-limits.maxmetadatabytes"></a>`maxMetadataBytes` | `int` |  |
| <a name="fld-limits.maxmetadatablocks"></a>`maxMetadataBlocks` | `int` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  container : container,
  level : int,
  blockSize : int option,
  bitsPerSample : int option,
  emitSeekTable : bool,
  verify : bool,
  metadata : metadata
}
```

Complete encoder configuration for [`encodeWith`](#val-encodewith) and [`encodeFileWith`](#val-encodefilewith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.container"></a>`container` | `container` | [`NativeFlac`](#con-nativeflac) or [`OggFlac`](#con-oggflac). |
| <a name="fld-encode_options.level"></a>`level` | `int` | Compression level `0..8` (`5` default). |
| <a name="fld-encode_options.blocksize"></a>`blockSize` | `int option` | Optional explicit blocksize (`16..65535`); `NONE` uses level preset. |
| <a name="fld-encode_options.bitspersample"></a>`bitsPerSample` | `int option` | Optional explicit bit depth (`4..32`); `NONE` matches `Audio.sampleFormat`. |
| <a name="fld-encode_options.emitseektable"></a>`emitSeekTable` | `bool` | Emit a `SEEKTABLE` block indexing encoded frames. |
| <a name="fld-encode_options.verify"></a>`verify` | `bool` | Self-verify decoded MD5 matches input samples (`flac --verify`). |
| <a name="fld-encode_options.metadata"></a>`metadata` | `metadata` | Metadata blocks to embed. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidSignature
  | InvalidMetadata
  | InvalidFrame
  | BadCrc
  | BadMd5
  | UnsupportedFormat
  | TruncatedData
  | LimitExceeded
```

Structured diagnostic categories carried by [`FlacError`](#exn-flacerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidsignature"></a>`InvalidSignature` |  | Missing `"fLaC"` or Ogg FLAC header. |
| <a name="con-invalidmetadata"></a>`InvalidMetadata` |  | Missing/malformed `STREAMINFO` or metadata block. |
| <a name="con-invalidframe"></a>`InvalidFrame` |  | Malformed frame header, subframe, predictor, or residual. |
| <a name="con-badcrc"></a>`BadCrc` |  | Frame header CRC-8, footer CRC-16, or Ogg CRC-32 mismatch. |
| <a name="con-badmd5"></a>`BadMd5` |  | Decoded PCM MD5 digest disagreed with `STREAMINFO.md5`. |
| <a name="con-unsupportedformat"></a>`UnsupportedFormat` |  | Unsupported channel count, sample rate, or bit depth. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Input stream ended prematurely. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Stream exceeded [`limits`](#type-limits). |

### <a name="exn-flacerror"></a>`FlacError`

```sml
exception FlacError of {code : error_code, offset : int option, message : string}
```

Raised on malformed FLAC/Ogg FLAC input, CRC/MD5 failures, or security limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flacerror.code"></a>`code` | `error_code` |  |
| <a name="fld-flacerror.offset"></a>`offset` | `int option` |  |
| <a name="fld-flacerror.message"></a>`message` | `string` |  |

## Defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default lenient limits (MD5 verified, 8 ch, 655350 Hz, 65535 blocksize, 134M samples, 256 MiB data, 16 MiB metadata).

**Example** `#verifyMd5 defaultLimits andalso #maxChannels defaultLimits = 8`

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Strict limits enforcing CRC-8, CRC-16, MD5, and RFC 9639 structural rules.

**Example** `#mode strictLimits = Strict andalso #verifyMd5 strictLimits`

### <a name="val-defaultmetadata"></a>`defaultMetadata`

```sml
val defaultMetadata : metadata
```

Empty metadata record with no comments, pictures, cuesheet, seekpoints, or padding.

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default encoder options ([`NativeFlac`](#con-nativeflac), level `5`, auto blocksize &amp; bit depth, seektable off, verify off).

## Non-Decoding Header Inspection &amp; Decoding

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> header_info
```

`inspectHeader bytes` parses `STREAMINFO` and metadata headers in O(1) without decoding audio frames.

Auto-detects both Native FLAC (`"fLaC"`) and Ogg FLAC (`"OggS"`).

**Example** `let val a = Audio.silence {frames = 64, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved} val h = inspectHeader (encode a) in #sampleRate (#streamInfo h) = 48000 andalso #channels (#streamInfo h) = 2 end`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> Audio.t
```

`decode bytes` decodes a Native or Ogg FLAC byte vector into [`Audio.t`](../../audio/sig/AUDIO.md#type-t) using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodewithlimits"></a>`decodeWithLimits`

```sml
val decodeWithLimits : limits -> Word8Vector.vector -> Audio.t
```

`decodeWithLimits limits bytes` decodes a Native or Ogg FLAC byte vector enforcing `limits`.

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : Word8Vector.vector -> document
```

`decodeDocument bytes` decodes header, audio, and all metadata blocks using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodedocumentwithlimits"></a>`decodeDocumentWithLimits`

```sml
val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document
```

`decodeDocumentWithLimits limits bytes` decodes a full FLAC/Ogg FLAC document enforcing `limits`.

### <a name="val-decodefile"></a>`decodeFile`

```sml
val decodeFile : string -> Audio.t
```

`decodeFile path` reads and decodes a `.flac` or `.oga` file from disk using [`defaultLimits`](#val-defaultlimits).

### <a name="val-decodefilewithlimits"></a>`decodeFileWithLimits`

```sml
val decodeFileWithLimits : limits -> string -> Audio.t
```

`decodeFileWithLimits limits path` reads and decodes a `.flac` or `.oga` file enforcing `limits` and bounded file I/O.

### <a name="val-decodedocumentfile"></a>`decodeDocumentFile`

```sml
val decodeDocumentFile : string -> document
```

`decodeDocumentFile path` reads and decodes a full `.flac` or `.oga` document from disk.

### <a name="val-decodedocumentfilewithlimits"></a>`decodeDocumentFileWithLimits`

```sml
val decodeDocumentFileWithLimits : limits -> string -> document
```

`decodeDocumentFileWithLimits limits path` reads and decodes a full `.flac` or `.oga` document enforcing `limits` and bounded file I/O.

## Encoding &amp; Surgical Metadata Update

### <a name="val-encode"></a>`encode`

```sml
val encode : Audio.t -> Word8Vector.vector
```

`encode audio` encodes `audio` as a lossless Native FLAC stream at compression level `5`.

**Example** `let val a = Audio.tabulate {frames = 32, sampleRate = 48000, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved} (fn (i, _) => Real.fromInt i / 64.0) in Audio.toCompactBytes (decode (encode a)) = Audio.toCompactBytes a end`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_options -> Audio.t -> Word8Vector.vector
```

`encodeWith opts audio` encodes `audio` with explicit container, compression level, blocksize, bit depth, seektable, verification, and metadata.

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

`updateMetadata {bytes, metadata}` rewrites metadata blocks in a Native FLAC buffer.

Preserves `STREAMINFO` and every encoded audio frame byte-for-byte without
re-encoding audio samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updatemetadata.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-updatemetadata.metadata"></a>`metadata` | `metadata` |  |

### <a name="val-updatemetadatawith"></a>`updateMetadataWith`

```sml
val updateMetadataWith : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector
```

`updateMetadataWith f bytes` transforms existing Native FLAC metadata in `bytes` via `f` while preserving audio frames.

### <a name="val-updatemetadatafile"></a>`updateMetadataFile`

```sml
val updateMetadataFile : (metadata -> metadata) -> string -> unit
```

`updateMetadataFile f path` rewrites metadata in the Native FLAC file at `path` via `f`.

### <a name="val-updatemetadataatomic"></a>`updateMetadataAtomic`

```sml
val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
```

`updateMetadataAtomic f path` crash-atomically updates metadata in the Native FLAC file at `path` via `f`.

### <a name="val-computepcmmd5"></a>`computePcmMd5`

```sml
val computePcmMd5 : {bitsPerSample : int} -> Audio.t -> Word8Vector.vector
```

`computePcmMd5 {bitsPerSample} audio` computes the normative RFC 9639 16-byte MD5 signature of `audio`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-computepcmmd5.bitspersample"></a>`bitsPerSample` | `int` |  |

## See also

`AUDIO`, `OGG`, [`FLAC_STREAM`](../sig/FLAC_STREAM.md), `MD5`

---

<sub>Generated by runedoc from lib/flac/flac\_sig.sml; do not edit.</sub>
