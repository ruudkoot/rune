# structure Tiff

[TIFF 6.0 and BigTIFF](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Tiff**

|  |  |
| --- | --- |
| Signature | [`TIFF`](../sig/TIFF.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/tiff/tiff.sml](../../../../lib/tiff/tiff.sml) |

## Synopsis

```sml
structure Tiff :> TIFF
```

## Members

What each means is on [`TIFF`](../sig/TIFF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`band_data`](../sig/TIFF.md#type-band_data) | `BandU8` &#124; `BandS8` &#124; `BandU16` &#124; `BandS16` &#124; `BandU32` &#124; `BandS32` &#124; `BandF32` &#124; `BandF64` |
| datatype | [`byte_order`](../sig/TIFF.md#type-byte_order) | `BigEndian` &#124; `LittleEndian` |
| datatype | [`compression`](../sig/TIFF.md#type-compression) | `Uncompressed` &#124; `Ccitt1D` &#124; `CcittGroup3` &#124; `CcittGroup4` &#124; `Lzw` &#124; `Jpeg` &#124; `Deflate` &#124; `PackBits` |
| type | [`document`](../sig/TIFF.md#type-document) | `{bigTiff : bool, byteOrder : Binary.order, pages : page vector}` |
| type | [`encode_options`](../sig/TIFF.md#type-encode_options) | `{bigTiff : bool, byteOrder : Binary.order, compression : compression, dpi : {x : real, y : real} option, exif : Exif.t option, extraTags : raw_tag list, icc : Icc.profile option, jpegQuality : int, orientation : int option, predictor : predictor, storage : storage}` |
| datatype | [`error_code`](../sig/TIFF.md#type-error_code) | `InvalidHeader` &#124; `InvalidIfd` &#124; `CyclicIfd` &#124; `MissingRequiredTag` &#124; `UnsupportedCompression` &#124; `UnsupportedLegacyJpeg6` &#124; `UnsupportedPhotometric` &#124; `UnsupportedBitDepth` &#124; `DecompressionFailed` &#124; `LimitExceeded` &#124; `TruncatedData` |
| type | [`limits`](../sig/TIFF.md#type-limits) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int}` |
| type | [`metadata`](../sig/TIFF.md#type-metadata) | `{dpi : {x : real, y : real} option, exif : Exif.t option, extraTags : raw_tag list, icc : Icc.profile option, orientation : int option}` |
| type | [`page`](../sig/TIFF.md#type-page) | `{dpi : {x : real, y : real} option, exif : Exif.t option, icc : Icc.profile option, image : Image.t, info : page_info, rawTags : raw_tag list}` |
| type | [`page_info`](../sig/TIFF.md#type-page_info) | `{bitsPerSample : int vector, compression : compression, height : int, orientation : int option, photometric : int, planar : bool, sampleFormat : int, samplesPerPixel : int, tiled : bool, width : int}` |
| datatype | [`predictor`](../sig/TIFF.md#type-predictor) | `PredNone` &#124; `PredHorizontal` &#124; `PredFloatingPoint` |
| type | [`raw_bands`](../sig/TIFF.md#type-raw_bands) | `{bands : band_data vector, height : int, planar : bool, samplesPerPixel : int, width : int}` |
| type | [`raw_tag`](../sig/TIFF.md#type-raw_tag) | `{bytes : Word8Vector.vector, count : int, fieldType : int, tag : int}` |
| datatype | [`storage`](../sig/TIFF.md#type-storage) | `Strips` &#124; `Tiles` |
| exception | [`TiffError`](../sig/TIFF.md#exn-tifferror) | `of {code : error_code, message : string, offset : int option}` |
| val | [`decode`](../sig/TIFF.md#val-decode) | `Word8Vector.vector -> Image.t` |
| val | [`decodeDocument`](../sig/TIFF.md#val-decodedocument) | `Word8Vector.vector -> document` |
| val | [`decodeDocumentFile`](../sig/TIFF.md#val-decodedocumentfile) | `string -> document` |
| val | [`decodeDocumentFileWithLimits`](../sig/TIFF.md#val-decodedocumentfilewithlimits) | `limits -> string -> document` |
| val | [`decodeDocumentWithLimits`](../sig/TIFF.md#val-decodedocumentwithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`decodeFile`](../sig/TIFF.md#val-decodefile) | `string -> Image.t` |
| val | [`decodeFileWithLimits`](../sig/TIFF.md#val-decodefilewithlimits) | `limits -> string -> Image.t` |
| val | [`decodeWithLimits`](../sig/TIFF.md#val-decodewithlimits) | `limits -> Word8Vector.vector -> Image.t` |
| val | [`defaultEncodeOptions`](../sig/TIFF.md#val-defaultencodeoptions) | `encode_options` |
| val | [`defaultLimits`](../sig/TIFF.md#val-defaultlimits) | `limits` |
| val | [`encode`](../sig/TIFF.md#val-encode) | `Image.t -> Word8Vector.vector` |
| val | [`encodeDocument`](../sig/TIFF.md#val-encodedocument) | `(encode_options * Image.t) list -> Word8Vector.vector` |
| val | [`encodeWith`](../sig/TIFF.md#val-encodewith) | `encode_options -> Image.t -> Word8Vector.vector` |
| val | [`extractRawBilevelG4`](../sig/TIFF.md#val-extractrawbilevelg4) | `Word8Vector.vector -> {blackIs1 : bool, data : Word8Vector.vector, height : int, width : int} option` |
| val | [`inspectHeaders`](../sig/TIFF.md#val-inspectheaders) | `Word8Vector.vector -> page_info vector` |
| val | [`inspectHeadersFile`](../sig/TIFF.md#val-inspectheadersfile) | `string -> page_info vector` |
| val | [`updateMetadata`](../sig/TIFF.md#val-updatemetadata) | `(metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`updateMetadataAtomic`](../sig/TIFF.md#val-updatemetadataatomic) | `(metadata -> metadata) -> string -> unit` |
| val | [`updateMetadataFile`](../sig/TIFF.md#val-updatemetadatafile) | `(metadata -> metadata) -> string -> unit` |
| val | [`writeAtomic`](../sig/TIFF.md#val-writeatomic) | `string -> Image.t -> unit` |
| val | [`writeAtomicWith`](../sig/TIFF.md#val-writeatomicwith) | `encode_options -> string -> Image.t -> unit` |
| val | [`writeDocumentAtomic`](../sig/TIFF.md#val-writedocumentatomic) | `string -> (encode_options * Image.t) list -> unit` |
| val | [`writeDocumentFile`](../sig/TIFF.md#val-writedocumentfile) | `string -> (encode_options * Image.t) list -> unit` |
| val | [`writeFile`](../sig/TIFF.md#val-writefile) | `string -> Image.t -> unit` |
| val | [`writeFileWith`](../sig/TIFF.md#val-writefilewith) | `encode_options -> string -> Image.t -> unit` |

---

<sub>Generated by runedoc from lib/tiff/tiff.sml; do not edit.</sub>
