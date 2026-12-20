# structure Flac

[RFC 9639 Free Lossless Audio Codec (FLAC &amp; Ogg FLAC)](../README.md) &rsaquo; Audio and MIDI &rsaquo; [Structures](../structures.md) &rsaquo; **Flac**

|  |  |
| --- | --- |
| Signature | [`FLAC`](../sig/FLAC.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/flac/flac.sml](../../../../lib/flac/flac.sml) |

## Synopsis

```sml
structure Flac :> FLAC
```

IETF RFC 9639 Native FLAC &amp; Ogg FLAC codec (docs/plans/lib/flac.md, M2-M5).

## Members

What each means is on [`FLAC`](../sig/FLAC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`application_block`](../sig/FLAC.md#type-application_block) | `{data : Word8Vector.vector, id : string}` |
| datatype | [`container`](../sig/FLAC.md#type-container) | `NativeFlac` &#124; `OggFlac` |
| type | [`cuesheet`](../sig/FLAC.md#type-cuesheet) | `{isCompactDisc : bool, leadInSamples : IntInf.int, mediaCatalogNumber : string, tracks : cuesheet_track list}` |
| type | [`cuesheet_index`](../sig/FLAC.md#type-cuesheet_index) | `{number : int, offset : IntInf.int}` |
| type | [`cuesheet_track`](../sig/FLAC.md#type-cuesheet_track) | `{indices : cuesheet_index list, isAudio : bool, isrc : string, number : int, offset : IntInf.int, preEmphasis : bool}` |
| type | [`document`](../sig/FLAC.md#type-document) | `{audio : Audio.t, header : header_info, metadata : metadata}` |
| type | [`encode_options`](../sig/FLAC.md#type-encode_options) | `{bitsPerSample : int option, blockSize : int option, container : container, emitSeekTable : bool, level : int, metadata : metadata, verify : bool}` |
| datatype | [`error_code`](../sig/FLAC.md#type-error_code) | `InvalidSignature` &#124; `InvalidMetadata` &#124; `InvalidFrame` &#124; `BadCrc` &#124; `BadMd5` &#124; `UnsupportedFormat` &#124; `TruncatedData` &#124; `LimitExceeded` |
| type | [`header_info`](../sig/FLAC.md#type-header_info) | `{audioOffset : int, channelLayout : Audio.channel_layout, container : container, streamInfo : stream_info}` |
| type | [`limits`](../sig/FLAC.md#type-limits) | `{maxBlockSize : int, maxChannels : int, maxDataBytes : int, maxMetadataBlocks : int, maxMetadataBytes : int, maxSampleRate : int, maxTotalSamples : int, mode : parse_mode, verifyMd5 : bool}` |
| type | [`metadata`](../sig/FLAC.md#type-metadata) | `{applications : application_block list, cuesheet : cuesheet option, paddingBytes : int, pictures : picture list, rawBlocks : raw_block list, seekTable : seek_point list, vorbisComment : {comments : (string * string) list, vendor : string} option}` |
| datatype | [`parse_mode`](../sig/FLAC.md#type-parse_mode) | `Strict` &#124; `Lenient` |
| type | [`picture`](../sig/FLAC.md#type-picture) | `{colorDepth : int, data : Word8Vector.vector, description : string, height : int, indexedColors : int, mimeType : string, pictureType : int, width : int}` |
| type | [`raw_block`](../sig/FLAC.md#type-raw_block) | `{blockType : int, data : Word8Vector.vector}` |
| type | [`seek_point`](../sig/FLAC.md#type-seek_point) | `{frameSamples : int, sampleNumber : IntInf.int, streamOffset : IntInf.int}` |
| type | [`stream_info`](../sig/FLAC.md#type-stream_info) | `{bitsPerSample : int, channels : int, maxBlockSize : int, maxFrameSize : int, md5 : Word8Vector.vector, minBlockSize : int, minFrameSize : int, sampleRate : int, totalSamples : IntInf.int}` |
| exception | [`FlacError`](../sig/FLAC.md#exn-flacerror) | `of {code : error_code, message : string, offset : int option}` |
| val | [`computePcmMd5`](../sig/FLAC.md#val-computepcmmd5) | `{bitsPerSample : int} -> Audio.t -> Word8Vector.vector` |
| val | [`decode`](../sig/FLAC.md#val-decode) | `Word8Vector.vector -> Audio.t` |
| val | [`decodeDocument`](../sig/FLAC.md#val-decodedocument) | `Word8Vector.vector -> document` |
| val | [`decodeDocumentFile`](../sig/FLAC.md#val-decodedocumentfile) | `string -> document` |
| val | [`decodeDocumentFileWithLimits`](../sig/FLAC.md#val-decodedocumentfilewithlimits) | `limits -> string -> document` |
| val | [`decodeDocumentWithLimits`](../sig/FLAC.md#val-decodedocumentwithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`decodeFile`](../sig/FLAC.md#val-decodefile) | `string -> Audio.t` |
| val | [`decodeFileWithLimits`](../sig/FLAC.md#val-decodefilewithlimits) | `limits -> string -> Audio.t` |
| val | [`decodeWithLimits`](../sig/FLAC.md#val-decodewithlimits) | `limits -> Word8Vector.vector -> Audio.t` |
| val | [`defaultEncodeOptions`](../sig/FLAC.md#val-defaultencodeoptions) | `encode_options` |
| val | [`defaultLimits`](../sig/FLAC.md#val-defaultlimits) | `limits` |
| val | [`defaultMetadata`](../sig/FLAC.md#val-defaultmetadata) | `metadata` |
| val | [`encode`](../sig/FLAC.md#val-encode) | `Audio.t -> Word8Vector.vector` |
| val | [`encodeFile`](../sig/FLAC.md#val-encodefile) | `string -> Audio.t -> unit` |
| val | [`encodeFileWith`](../sig/FLAC.md#val-encodefilewith) | `encode_options -> string -> Audio.t -> unit` |
| val | [`encodeWith`](../sig/FLAC.md#val-encodewith) | `encode_options -> Audio.t -> Word8Vector.vector` |
| val | [`inspectHeader`](../sig/FLAC.md#val-inspectheader) | `Word8Vector.vector -> header_info` |
| val | [`strictLimits`](../sig/FLAC.md#val-strictlimits) | `limits` |
| val | [`updateMetadata`](../sig/FLAC.md#val-updatemetadata) | `{bytes : Word8Vector.vector, metadata : metadata} -> Word8Vector.vector` |
| val | [`updateMetadataAtomic`](../sig/FLAC.md#val-updatemetadataatomic) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataFile`](../sig/FLAC.md#val-updatemetadatafile) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataWith`](../sig/FLAC.md#val-updatemetadatawith) | `(metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`writeAtomic`](../sig/FLAC.md#val-writeatomic) | `string -> Audio.t -> unit` |
| val | [`writeAtomicWith`](../sig/FLAC.md#val-writeatomicwith) | `encode_options -> string -> Audio.t -> unit` |
| val | [`writeFile`](../sig/FLAC.md#val-writefile) | `string -> Audio.t -> unit` |
| val | [`writeFileWith`](../sig/FLAC.md#val-writefilewith) | `encode_options -> string -> Audio.t -> unit` |

---

<sub>Generated by runedoc from lib/flac/flac.sml; do not edit.</sub>
