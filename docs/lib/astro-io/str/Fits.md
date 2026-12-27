# structure Fits

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **Fits**

|  |  |
| --- | --- |
| Signature | [`FITS`](../sig/FITS.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/astro/io/fits.sml](../../../../lib/astro/io/fits.sml) |

## Synopsis

```sml
structure Fits :> FITS
```

Pure-SML FITS 4.0 container reader, validator, writer, tile-compression
engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz`
wrapper, [`CHECKSUM`](../../checksum/sig/CHECKSUM.md)/`DATASUM` verifier, and lossless surgical HDU editor.

## Members

What each means is on [`FITS`](../sig/FITS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`card`](../sig/FITS.md#type-card) | `KeyCard` &#124; `CommentCard` &#124; `HistoryCard` &#124; `BlankCard` |
| datatype | [`card_value`](../sig/FITS.md#type-card_value) | `ValLogical` &#124; `ValInt` &#124; `ValReal` &#124; `ValComplex` &#124; `ValString` &#124; `ValEmpty` |
| type | [`document`](../sig/FITS.md#type-document) | `hdu vector` |
| type | [`hdu`](../sig/FITS.md#type-hdu) | `{data : hdu_data, header : header, kind : hdu_kind}` |
| datatype | [`hdu_data`](../sig/FITS.md#type-hdu_data) | `NoData` &#124; `ImageData` &#124; `TableData` &#124; `RawData` |
| datatype | [`hdu_kind`](../sig/FITS.md#type-hdu_kind) | `Primary` &#124; `ImageExt` &#124; `AsciiTableExt` &#124; `BinTableExt` &#124; `CompressedImageExt` &#124; `CompressedTableExt` &#124; `UnknownExt` |
| type | [`hdu_summary`](../sig/FITS.md#type-hdu_summary) | `{dataBytes : IntInf.int, dataOffset : IntInf.int, extname : string option, extver : int option, header : header, headerBytes : IntInf.int, headerOffset : IntInf.int, index : int, kind : hdu_kind, paddedDataBytes : IntInf.int}` |
| type | [`header`](../sig/FITS.md#type-header) | *a type of its own* |
| type | [`read_options`](../sig/FITS.md#type-read_options) | `{autoGunzip : bool, decompressTiles : bool, limits : {maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int}, strict : bool, verifyChecksums : bool}` |
| datatype | [`tile_compression`](../sig/FITS.md#type-tile_compression) | `TileNoCompress` &#124; `TileGzip1` &#124; `TileGzip2` &#124; `TileRice1` &#124; `TilePlio1` &#124; `TileHcompress1` |
| type | [`tile_config`](../sig/FITS.md#type-tile_config) | `{compression : tile_compression, quantize : tile_quantize, tileShape : int list option}` |
| datatype | [`tile_quantize`](../sig/FITS.md#type-tile_quantize) | `QuantNone` &#124; `QuantSubtractiveDither1` &#124; `QuantSubtractiveDither2` |
| type | [`write_options`](../sig/FITS.md#type-write_options) | `{gzipOutput : bool, writeChecksums : bool}` |
| val | [`addComment`](../sig/FITS.md#val-addcomment) | `header * string -> header` |
| val | [`addHistory`](../sig/FITS.md#val-addhistory) | `header * string -> header` |
| val | [`asciiTableHdu`](../sig/FITS.md#val-asciitablehdu) | `string option * header * FitsTable.t -> hdu` |
| val | [`binTableHdu`](../sig/FITS.md#val-bintablehdu) | `string option * header * FitsTable.t -> hdu` |
| val | [`compressedImageHdu`](../sig/FITS.md#val-compressedimagehdu) | `string option * header * tile_config * FitsArray.t -> hdu` |
| val | [`datasum`](../sig/FITS.md#val-datasum) | `Word8Vector.vector -> Word32.word` |
| val | [`defaultReadOptions`](../sig/FITS.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/FITS.md#val-defaultwriteoptions) | `write_options` |
| val | [`emptyHeader`](../sig/FITS.md#val-emptyheader) | `header` |
| val | [`encodeChecksum`](../sig/FITS.md#val-encodechecksum) | `Word32.word -> string` |
| val | [`findHdu`](../sig/FITS.md#val-findhdu) | `document * string -> (int * hdu) option` |
| val | [`findHduVersion`](../sig/FITS.md#val-findhduversion) | `document * string * int -> (int * hdu) option` |
| val | [`getBool`](../sig/FITS.md#val-getbool) | `header * string -> bool option` |
| val | [`getCard`](../sig/FITS.md#val-getcard) | `header * string -> (card_value * string option) option` |
| val | [`getInt`](../sig/FITS.md#val-getint) | `header * string -> int option` |
| val | [`getInt64`](../sig/FITS.md#val-getint64) | `header * string -> Int64.int option` |
| val | [`getReal`](../sig/FITS.md#val-getreal) | `header * string -> real option` |
| val | [`getString`](../sig/FITS.md#val-getstring) | `header * string -> string option` |
| val | [`headerCards`](../sig/FITS.md#val-headercards) | `header -> card list` |
| val | [`headerFromCards`](../sig/FITS.md#val-headerfromcards) | `card list -> header` |
| val | [`headerToPretty`](../sig/FITS.md#val-headertopretty) | `header -> unit Pretty.doc` |
| val | [`imageHdu`](../sig/FITS.md#val-imagehdu) | `string option * header * FitsArray.t -> hdu` |
| val | [`inspectSource`](../sig/FITS.md#val-inspectsource) | `read_options -> ByteSource.source -> hdu_summary vector` |
| val | [`primaryHdu`](../sig/FITS.md#val-primaryhdu) | `header * FitsArray.t option -> hdu` |
| val | [`readBytes`](../sig/FITS.md#val-readbytes) | `read_options -> Word8Vector.vector -> document` |
| val | [`readFile`](../sig/FITS.md#val-readfile) | `read_options -> string -> document` |
| val | [`readHduFromSource`](../sig/FITS.md#val-readhdufromsource) | `read_options -> ByteSource.source * hdu_summary -> hdu` |
| val | [`readSource`](../sig/FITS.md#val-readsource) | `read_options -> ByteSource.source -> document` |
| val | [`removeCard`](../sig/FITS.md#val-removecard) | `header * string -> header` |
| val | [`setCard`](../sig/FITS.md#val-setcard) | `header * string * card_value * string option -> header` |
| val | [`updateHeaders`](../sig/FITS.md#val-updateheaders) | `{dst : ByteSink.sink, opts : read_options, src : ByteSource.source, transforms : (int * (header -> header)) list} -> unit` |
| val | [`writeBytes`](../sig/FITS.md#val-writebytes) | `write_options -> document -> Word8Vector.vector` |
| val | [`writeFile`](../sig/FITS.md#val-writefile) | `write_options -> string * document -> unit` |
| val | [`writeSink`](../sig/FITS.md#val-writesink) | `write_options -> document * ByteSink.sink -> unit` |

---

<sub>Generated by runedoc from lib/astro/io/fits.sml; do not edit.</sub>
