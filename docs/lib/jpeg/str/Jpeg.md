# structure Jpeg

[JPEG Codec](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Jpeg**

|  |  |
| --- | --- |
| Signature | [`JPEG`](../sig/JPEG.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/jpeg/jpeg.sml](../../../../lib/jpeg/jpeg.sml) |

## Synopsis

```sml
structure Jpeg :> JPEG
```

## Members

What each means is on [`JPEG`](../sig/JPEG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`adobe`](../sig/JPEG.md#type-adobe) | `{flags0 : int, flags1 : int, transform : int, version : int}` |
| datatype | [`dct_method`](../sig/JPEG.md#type-dct_method) | `FastIntLlm` &#124; `FloatReference` |
| type | [`decode_options`](../sig/JPEG.md#type-decode_options) | `{applyExifOrientation : bool, dct : dct_method, limits : limits, upsampling : upsampling}` |
| type | [`document`](../sig/JPEG.md#type-document) | `{image : Image.t, info : header_info}` |
| type | [`encode_options`](../sig/JPEG.md#type-encode_options) | `{customQuantTables : {chroma : int vector, luma : int vector} option, dct : dct_method, metadata : metadata, optimizeHuffman : bool, progressive : bool, quality : int, restartInterval : int, subsampling : subsampling}` |
| datatype | [`error_code`](../sig/JPEG.md#type-error_code) | `InvalidMarker` &#124; `InvalidFrame` &#124; `InvalidScan` &#124; `InvalidHuffmanTable` &#124; `InvalidQuantTable` &#124; `InvalidRestartMarker` &#124; `UnsupportedArithmeticCoding` &#124; `UnsupportedHierarchicalMode` &#124; `UnsupportedPrecision` &#124; `UnsupportedImageLayout` &#124; `LimitExceeded` &#124; `TruncatedData` |
| type | [`header_info`](../sig/JPEG.md#type-header_info) | `{components : int, height : int, metadata : metadata, mode : mode, precision : int, subsampling : subsampling option, width : int}` |
| type | [`jfif`](../sig/JPEG.md#type-jfif) | `{units : int, versionMajor : int, versionMinor : int, xDensity : int, yDensity : int}` |
| type | [`limits`](../sig/JPEG.md#type-limits) | `{maxHeight : int, maxMetadataBytes : int, maxPixels : int, maxScans : int, maxWidth : int}` |
| type | [`metadata`](../sig/JPEG.md#type-metadata) | `{adobe : adobe option, comments : string list, exif : Exif.t option, icc : Icc.profile option, jfif : jfif option, rawAppMarkers : raw_app_marker list}` |
| datatype | [`mode`](../sig/JPEG.md#type-mode) | `Baseline` &#124; `ExtendedSequential` &#124; `Progressive` &#124; `Lossless` |
| type | [`raw_app_marker`](../sig/JPEG.md#type-raw_app_marker) | `{data : Word8Vector.vector, marker : int}` |
| datatype | [`subsampling`](../sig/JPEG.md#type-subsampling) | `Sub444` &#124; `Sub422` &#124; `Sub420` &#124; `Sub440` &#124; `Grayscale` |
| datatype | [`upsampling`](../sig/JPEG.md#type-upsampling) | `FancyTriangle` &#124; `BoxNearest` |
| exception | [`JpegError`](../sig/JPEG.md#exn-jpegerror) | `of {code : error_code, message : string, offset : int option}` |
| val | [`decode`](../sig/JPEG.md#val-decode) | `Word8Vector.vector -> Image.t` |
| val | [`decodeDocument`](../sig/JPEG.md#val-decodedocument) | `decode_options -> Word8Vector.vector -> document` |
| val | [`decodeDocumentDefault`](../sig/JPEG.md#val-decodedocumentdefault) | `Word8Vector.vector -> document` |
| val | [`decodeDocumentFile`](../sig/JPEG.md#val-decodedocumentfile) | `decode_options -> string -> document` |
| val | [`decodeDocumentFileWithLimits`](../sig/JPEG.md#val-decodedocumentfilewithlimits) | `limits -> string -> document` |
| val | [`decodeDocumentWithLimits`](../sig/JPEG.md#val-decodedocumentwithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`decodeFile`](../sig/JPEG.md#val-decodefile) | `string -> Image.t` |
| val | [`decodeFileWith`](../sig/JPEG.md#val-decodefilewith) | `decode_options -> string -> Image.t` |
| val | [`decodeFileWithLimits`](../sig/JPEG.md#val-decodefilewithlimits) | `limits -> string -> Image.t` |
| val | [`decodeWith`](../sig/JPEG.md#val-decodewith) | `decode_options -> Word8Vector.vector -> Image.t` |
| val | [`decodeWithLimits`](../sig/JPEG.md#val-decodewithlimits) | `limits -> Word8Vector.vector -> Image.t` |
| val | [`defaultDecodeOptions`](../sig/JPEG.md#val-defaultdecodeoptions) | `decode_options` |
| val | [`defaultEncodeOptions`](../sig/JPEG.md#val-defaultencodeoptions) | `encode_options` |
| val | [`defaultLimits`](../sig/JPEG.md#val-defaultlimits) | `limits` |
| val | [`defaultMetadata`](../sig/JPEG.md#val-defaultmetadata) | `metadata` |
| val | [`encode`](../sig/JPEG.md#val-encode) | `Image.t -> Word8Vector.vector` |
| val | [`encodeWith`](../sig/JPEG.md#val-encodewith) | `encode_options -> Image.t -> Word8Vector.vector` |
| val | [`inspectHeader`](../sig/JPEG.md#val-inspectheader) | `Word8Vector.vector -> header_info` |
| val | [`inspectHeaderFile`](../sig/JPEG.md#val-inspectheaderfile) | `string -> header_info` |
| val | [`updateMetadata`](../sig/JPEG.md#val-updatemetadata) | `(metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`updateMetadataAtomic`](../sig/JPEG.md#val-updatemetadataatomic) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataFile`](../sig/JPEG.md#val-updatemetadatafile) | `(metadata -> metadata) -> string -> unit` |
| val | [`writeAtomic`](../sig/JPEG.md#val-writeatomic) | `string -> Image.t -> unit` |
| val | [`writeAtomicWith`](../sig/JPEG.md#val-writeatomicwith) | `encode_options -> string -> Image.t -> unit` |
| val | [`writeFile`](../sig/JPEG.md#val-writefile) | `string -> Image.t -> unit` |
| val | [`writeFileWith`](../sig/JPEG.md#val-writefilewith) | `encode_options -> string -> Image.t -> unit` |

---

<sub>Generated by runedoc from lib/jpeg/jpeg.sml; do not edit.</sub>
