# structure Png

[PNG Third Edition](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Png**

|  |  |
| --- | --- |
| Signature | [`PNG`](../sig/PNG.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/png/png.sml](../../../../lib/png/png.sml) |

## Synopsis

```sml
structure Png :> PNG
```

## Members

What each means is on [`PNG`](../sig/PNG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`animation`](../sig/PNG.md#type-animation) | `{defaultIsFirstFrame : bool, frames : {control : frame_control, subImage : Image.t} vector, numPlays : int}` |
| datatype | [`background`](../sig/PNG.md#type-background) | `BgGray` &#124; `BgRgb` &#124; `BgIndexed` |
| datatype | [`blend_op`](../sig/PNG.md#type-blend_op) | `BlendSource` &#124; `BlendOver` |
| type | [`cicp`](../sig/PNG.md#type-cicp) | `{fullRange : bool, matrix : int, primaries : int, transfer : int}` |
| type | [`clli`](../sig/PNG.md#type-clli) | `{maxCll : real, maxFall : real}` |
| datatype | [`dispose_op`](../sig/PNG.md#type-dispose_op) | `DisposeNone` &#124; `DisposeBackground` &#124; `DisposePrevious` |
| type | [`document`](../sig/PNG.md#type-document) | `{animation : animation option, header : header_info, image : Image.t, metadata : metadata}` |
| type | [`encode_options`](../sig/PNG.md#type-encode_options) | `{compression : Deflate.level, filter : filter_strategy, interlace : bool, metadata : metadata}` |
| datatype | [`error_code`](../sig/PNG.md#type-error_code) | `InvalidSignature` &#124; `InvalidChunk` &#124; `BadCrc` &#124; `InvalidHeader` &#124; `InvalidOrder` &#124; `UnknownCriticalChunk` &#124; `InvalidPalette` &#124; `InvalidFilter` &#124; `InvalidZlib` &#124; `InvalidApng` &#124; `LimitExceeded` &#124; `TruncatedData` &#124; `UnsupportedImageLayout` |
| datatype | [`filter_strategy`](../sig/PNG.md#type-filter_strategy) | `Adaptive` &#124; `FilterNone` &#124; `FilterSub` &#124; `FilterUp` &#124; `FilterAverage` &#124; `FilterPaeth` |
| type | [`frame_control`](../sig/PNG.md#type-frame_control) | `{blend : blend_op, delayDen : int, delayNum : int, dispose : dispose_op, height : int, seqNum : int, width : int, xOffset : int, yOffset : int}` |
| type | [`header_info`](../sig/PNG.md#type-header_info) | `{bitDepth : int, colorType : int, height : int, interlaced : bool, width : int}` |
| type | [`limits`](../sig/PNG.md#type-limits) | `{maxFrames : int, maxHeight : int, maxMetadataBytes : int, maxPixels : int, maxWidth : int}` |
| type | [`mdcv`](../sig/PNG.md#type-mdcv) | `{bx : real, by : real, gx : real, gy : real, maxLuminance : real, minLuminance : real, rx : real, ry : real, wx : real, wy : real}` |
| type | [`metadata`](../sig/PNG.md#type-metadata) | `{background : background option, chrm : {bx : real, by : real, gx : real, gy : real, rx : real, ry : real, wx : real, wy : real} option, cicp : cicp option, clli : clli option, exif : Exif.t option, gamma : real option, iccp : {name : string, profile : Icc.profile} option, mdcv : mdcv option, phys : phys option, rawChunks : raw_chunk list, sbit : sbit option, srgbIntent : Icc.rendering_intent option, texts : text_chunk list, time : time_stamp option, trnsKey : transparency_key option}` |
| type | [`phys`](../sig/PNG.md#type-phys) | `{meterUnit : bool, xPerUnit : int, yPerUnit : int}` |
| type | [`raw_chunk`](../sig/PNG.md#type-raw_chunk) | `{data : Word8Vector.vector, tag : string}` |
| type | [`sbit`](../sig/PNG.md#type-sbit) | `{channels : int vector}` |
| type | [`text_chunk`](../sig/PNG.md#type-text_chunk) | `{compressed : bool, keyword : string, languageTag : string option, text : string, translatedKeyword : string option}` |
| type | [`time_stamp`](../sig/PNG.md#type-time_stamp) | `{day : int, hour : int, minute : int, month : int, second : int, year : int}` |
| datatype | [`transparency_key`](../sig/PNG.md#type-transparency_key) | `TrnsGray` &#124; `TrnsRgb` |
| exception | [`PngError`](../sig/PNG.md#exn-pngerror) | `of {code : error_code, message : string, offset : int option}` |
| val | [`coalesceAnimation`](../sig/PNG.md#val-coalesceanimation) | `document -> {delayMs : real, image : Image.t} vector` |
| val | [`decode`](../sig/PNG.md#val-decode) | `Word8Vector.vector -> Image.t` |
| val | [`decodeDocument`](../sig/PNG.md#val-decodedocument) | `Word8Vector.vector -> document` |
| val | [`decodeDocumentFile`](../sig/PNG.md#val-decodedocumentfile) | `string -> document` |
| val | [`decodeDocumentFileWithLimits`](../sig/PNG.md#val-decodedocumentfilewithlimits) | `limits -> string -> document` |
| val | [`decodeDocumentWithLimits`](../sig/PNG.md#val-decodedocumentwithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`decodeFile`](../sig/PNG.md#val-decodefile) | `string -> Image.t` |
| val | [`decodeFileWithLimits`](../sig/PNG.md#val-decodefilewithlimits) | `limits -> string -> Image.t` |
| val | [`decodeWithLimits`](../sig/PNG.md#val-decodewithlimits) | `limits -> Word8Vector.vector -> Image.t` |
| val | [`defaultEncodeOptions`](../sig/PNG.md#val-defaultencodeoptions) | `encode_options` |
| val | [`defaultLimits`](../sig/PNG.md#val-defaultlimits) | `limits` |
| val | [`defaultMetadata`](../sig/PNG.md#val-defaultmetadata) | `metadata` |
| val | [`encode`](../sig/PNG.md#val-encode) | `Image.t -> Word8Vector.vector` |
| val | [`encodeAnimation`](../sig/PNG.md#val-encodeanimation) | `encode_options -> {frames : {delayDen : int, delayNum : int, image : Image.t} vector, numPlays : int, trimSubRects : bool} -> Word8Vector.vector` |
| val | [`encodeWith`](../sig/PNG.md#val-encodewith) | `encode_options -> Image.t -> Word8Vector.vector` |
| val | [`inspectHeader`](../sig/PNG.md#val-inspectheader) | `Word8Vector.vector -> header_info` |
| val | [`inspectHeaderFile`](../sig/PNG.md#val-inspectheaderfile) | `string -> header_info` |
| val | [`updateMetadata`](../sig/PNG.md#val-updatemetadata) | `(metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`updateMetadataAtomic`](../sig/PNG.md#val-updatemetadataatomic) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataFile`](../sig/PNG.md#val-updatemetadatafile) | `(metadata -> metadata) -> string -> unit` |
| val | [`writeAtomic`](../sig/PNG.md#val-writeatomic) | `string -> Image.t -> unit` |
| val | [`writeAtomicWith`](../sig/PNG.md#val-writeatomicwith) | `encode_options -> string -> Image.t -> unit` |
| val | [`writeFile`](../sig/PNG.md#val-writefile) | `string -> Image.t -> unit` |
| val | [`writeFileWith`](../sig/PNG.md#val-writefilewith) | `encode_options -> string -> Image.t -> unit` |

---

<sub>Generated by runedoc from lib/png/png.sml; do not edit.</sub>
