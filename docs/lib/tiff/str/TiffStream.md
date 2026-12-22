# structure TiffStream

[TIFF 6.0 and BigTIFF](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **TiffStream**

|  |  |
| --- | --- |
| Signature | [`TIFF_STREAM`](../sig/TIFF_STREAM.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/tiff/tiff\_stream.sml](../../../../lib/tiff/tiff_stream.sml) |

## Synopsis

```sml
structure TiffStream :> TIFF_STREAM
```

## Members

What each means is on [`TIFF_STREAM`](../sig/TIFF_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`band_data`](../sig/TIFF_STREAM.md#type-band_data) | `BandU8` &#124; `BandS8` &#124; `BandU16` &#124; `BandS16` &#124; `BandU32` &#124; `BandS32` &#124; `BandF32` &#124; `BandF64` |
| type | [`raw_bands`](../sig/TIFF_STREAM.md#type-raw_bands) | `{bands : Tiff.band_data vector, height : int, planar : bool, samplesPerPixel : int, width : int}` |
| type | [`reader`](../sig/TIFF_STREAM.md#type-reader) | *a type of its own* |
| type | [`tile_geom`](../sig/TIFF_STREAM.md#type-tile_geom) | `{tileHeight : int, tileWidth : int, tilesX : int, tilesY : int}` |
| type | [`tiled_reader`](../sig/TIFF_STREAM.md#type-tiled_reader) | *a type of its own* |
| type | [`tiled_write_options`](../sig/TIFF_STREAM.md#type-tiled_write_options) | `{bigTiff : bool, byteOrder : Binary.order, compression : Tiff.compression, dpi : {x : real, y : real} option, exif : Exif.t option, extraTags : {bytes : Word8Vector.vector, count : int, fieldType : int, tag : int} list, icc : Icc.profile option, ifdsBeforeData : bool, orientation : int option, photometric : int, planar : bool, predictor : Tiff.predictor, tileHeight : int, tileWidth : int}` |
| type | [`tiled_writer`](../sig/TIFF_STREAM.md#type-tiled_writer) | *a type of its own* |
| type | [`writer`](../sig/TIFF_STREAM.md#type-writer) | *a type of its own* |
| val | [`closeReader`](../sig/TIFF_STREAM.md#val-closereader) | `reader -> unit` |
| val | [`closeTiledReader`](../sig/TIFF_STREAM.md#val-closetiledreader) | `tiled_reader -> unit` |
| val | [`closeTiledWriter`](../sig/TIFF_STREAM.md#val-closetiledwriter) | `tiled_writer -> unit` |
| val | [`closeWriter`](../sig/TIFF_STREAM.md#val-closewriter) | `writer -> unit` |
| val | [`foldStrips`](../sig/TIFF_STREAM.md#val-foldstrips) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int} -> string -> (Image.t * 'a -> 'a) -> 'a -> 'a` |
| val | [`openReader`](../sig/TIFF_STREAM.md#val-openreader) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int} -> string -> reader` |
| val | [`openTiledReader`](../sig/TIFF_STREAM.md#val-opentiledreader) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int} -> string -> tiled_reader` |
| val | [`openTiledReaderFromSource`](../sig/TIFF_STREAM.md#val-opentiledreaderfromsource) | `{maxHeight : int, maxMetadataBytes : int, maxPages : int, maxPixels : int, maxWidth : int} -> ByteSource.source -> tiled_reader` |
| val | [`openTiledWriter`](../sig/TIFF_STREAM.md#val-opentiledwriter) | `{pages : {bitsPerSample : int, height : int, options : tiled_write_options, sampleFormat : int, samplesPerPixel : int, width : int} list, path : string} -> tiled_writer` |
| val | [`openTiledWriterToSink`](../sig/TIFF_STREAM.md#val-opentiledwritertosink) | `{pages : {bitsPerSample : int, height : int, options : tiled_write_options, sampleFormat : int, samplesPerPixel : int, width : int} list, sink : ByteSink.sink} -> tiled_writer` |
| val | [`openWriter`](../sig/TIFF_STREAM.md#val-openwriter) | `{alpha : Image.alpha_mode, colorSpace : Image.color_space, height : int, layout : Image.pixel_layout, options : {bigTiff : bool, byteOrder : Binary.order, compression : Tiff.compression, dpi : {x : real, y : real} option, exif : Exif.t option, extraTags : {bytes : Word8Vector.vector, count : int, fieldType : int, tag : int} list, icc : Icc.profile option, jpegQuality : int, orientation : int option, predictor : Tiff.predictor, storage : Tiff.storage}, path : string, width : int} -> writer` |
| val | [`readStrip`](../sig/TIFF_STREAM.md#val-readstrip) | `reader -> Image.t option` |
| val | [`readTile`](../sig/TIFF_STREAM.md#val-readtile) | `tiled_reader * int * int * int -> Image.t` |
| val | [`readTileBands`](../sig/TIFF_STREAM.md#val-readtilebands) | `tiled_reader * int * int * int -> raw_bands` |
| val | [`readWindow`](../sig/TIFF_STREAM.md#val-readwindow) | `tiled_reader * int * {height : int, width : int, x : int, y : int} -> Image.t` |
| val | [`readWindowBands`](../sig/TIFF_STREAM.md#val-readwindowbands) | `tiled_reader * int * {height : int, width : int, x : int, y : int} -> raw_bands` |
| val | [`readerByteOrder`](../sig/TIFF_STREAM.md#val-readerbyteorder) | `reader -> Binary.order` |
| val | [`readerDpi`](../sig/TIFF_STREAM.md#val-readerdpi) | `reader -> {x : real, y : real} option` |
| val | [`readerExif`](../sig/TIFF_STREAM.md#val-readerexif) | `reader -> Exif.t option` |
| val | [`readerHeader`](../sig/TIFF_STREAM.md#val-readerheader) | `reader -> {bitsPerSample : int vector, compression : Tiff.compression, height : int, orientation : int option, photometric : int, planar : bool, sampleFormat : int, samplesPerPixel : int, tiled : bool, width : int}` |
| val | [`readerIcc`](../sig/TIFF_STREAM.md#val-readericc) | `reader -> Icc.profile option` |
| val | [`readerInfo`](../sig/TIFF_STREAM.md#val-readerinfo) | `reader -> {bitsPerSample : int vector, compression : Tiff.compression, height : int, orientation : int option, photometric : int, planar : bool, sampleFormat : int, samplesPerPixel : int, tiled : bool, width : int}` |
| val | [`rowsWritten`](../sig/TIFF_STREAM.md#val-rowswritten) | `writer -> int` |
| val | [`stripsRemaining`](../sig/TIFF_STREAM.md#val-stripsremaining) | `reader -> int` |
| val | [`tileGeometry`](../sig/TIFF_STREAM.md#val-tilegeometry) | `tiled_reader * int -> tile_geom option` |
| val | [`tiledPageCount`](../sig/TIFF_STREAM.md#val-tiledpagecount) | `tiled_reader -> int` |
| val | [`tiledPageInfo`](../sig/TIFF_STREAM.md#val-tiledpageinfo) | `tiled_reader * int -> {bitsPerSample : int vector, compression : Tiff.compression, height : int, orientation : int option, photometric : int, planar : bool, sampleFormat : int, samplesPerPixel : int, tiled : bool, width : int}` |
| val | [`tiledPageRawTags`](../sig/TIFF_STREAM.md#val-tiledpagerawtags) | `tiled_reader * int -> {bytes : Word8Vector.vector, count : int, fieldType : int, tag : int} list` |
| val | [`writeStrip`](../sig/TIFF_STREAM.md#val-writestrip) | `writer * Image.t -> unit` |
| val | [`writeTile`](../sig/TIFF_STREAM.md#val-writetile) | `tiled_writer * int * int * int * Image.t -> unit` |
| val | [`writeTileBands`](../sig/TIFF_STREAM.md#val-writetilebands) | `tiled_writer * int * int * int * raw_bands -> unit` |

---

<sub>Generated by runedoc from lib/tiff/tiff\_stream.sml; do not edit.</sub>
