(* Constant-memory strip-streaming TIFF 6.0 and BigTIFF file reader and writer.

   Streams single-plane strip-based TIFF and BigTIFF files strip-by-strip in
   O(rowsPerStrip * width) memory over `ByteSource` and `ByteSink`. Tiled,
   planar, or subsampled YCbCr inputs are decoded seamlessly via
   `Tiff.decodeDocumentFileWithLimits` on `openReader` and yielded in
   horizontal strips.

   Area: Graphics

   See also: `TIFF`, `IMAGE` *)
signature TIFF_STREAM =
sig
  (* Streaming TIFF/BigTIFF file reader positioned at IFD0 image strips. *)
  type reader

  (* Streaming TIFF/BigTIFF file writer supporting incremental strip writes. *)
  type writer

  (* `openReader limits path` opens a TIFF or BigTIFF file via `ByteSource.fromFile`
     and validates IFD0 and strip bounds.

     Avoids loading strip payloads eagerly.

     Raises: `Tiff.TiffError` on malformed headers, cyclic IFDs, missing tags, or limit violations. *)
  val openReader : Tiff.limits -> string -> reader

  (* `readerInfo r` returns the `Tiff.page_info` parsed from IFD0 when `r` was opened. *)
  val readerInfo : reader -> Tiff.page_info

  (* `readerHeader r` is an alias for `readerInfo r`. *)
  val readerHeader : reader -> Tiff.page_info

  (* `readerByteOrder r` returns the container byte order (`LittleEndian` or `BigEndian`). *)
  val readerByteOrder : reader -> Tiff.byte_order

  (* `readerExif r` returns the parsed Exif metadata attached to IFD0, if any. *)
  val readerExif : reader -> Exif.t option

  (* `readerIcc r` returns the parsed ICC profile attached to IFD0, if any. *)
  val readerIcc : reader -> Icc.profile option

  (* `readerDpi r` returns the resolved physical DPI from IFD0, if present. *)
  val readerDpi : reader -> {x : real, y : real} option

  (* `stripsRemaining r` returns the number of unread horizontal strips remaining in `r`. *)
  val stripsRemaining : reader -> int

  (* `readStrip r` reads, decompresses, and unpacks the next horizontal strip into an `Image.t`, returning `NONE` when all strips have been read.

     Raises: `Tiff.TiffError` on truncated/corrupt strip data or decompression failure.

     Example: `let val img = Image.fromBytes {width = 2, height = 4, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.tabulate (8, Word8.fromInt)} val opts = {byteOrder = Tiff.LittleEndian, bigTiff = false, compression = Tiff.Deflate, predictor = Tiff.PredNone, storage = Tiff.Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} val p = "/tmp/rune_tiff_stream_ex.tif" val () = Tiff.writeFileWith opts p img val r = openReader Tiff.defaultLimits p val s1 = readStrip r val s2 = readStrip r val s3 = readStrip r val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 2 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 2 andalso not (Option.isSome s3) end` *)
  val readStrip : reader -> Image.t option

  (* `closeReader r` closes the underlying `ByteSource.source` handle (idempotent). *)
  val closeReader : reader -> unit

  (* `foldStrips limits path f init` folds `f (strip, acc)` over every strip of page 0 of `path` and always closes the file. *)
  val foldStrips : Tiff.limits -> string -> (Image.t * 'a -> 'a) -> 'a -> 'a

  (* `openWriter spec` opens `path` via `ByteSink.toFile` for streaming strip-based TIFF or BigTIFF output.

     Writes the header placeholder immediately, streams each compressed strip directly to disk in O(rowsPerStrip * width) memory, and emits IFD0 plus patches the first-IFD offset on `closeWriter`.

     Raises: `Tiff.TiffError` if dimensions are non-positive or `#storage (#options spec)` specifies `Tiles` instead of `Strips`.

     Example: `let val p = "/tmp/rune_tiff_stream_wr.tif" val strip = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, Word8.fromInt)} val opts = {byteOrder = Tiff.LittleEndian, bigTiff = false, compression = Tiff.Uncompressed, predictor = Tiff.PredNone, storage = Tiff.Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} val w = openWriter {path = p, width = 2, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, options = opts} val () = writeStrip (w, strip) val () = writeStrip (w, strip) val () = closeWriter w val out = Tiff.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.height out = 4 andalso Image.width out = 2 end` *)
  val openWriter : {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    options : Tiff.encode_options
  } -> writer

  (* `writeStrip (w, strip)` buffers/compresses `strip` rows and writes complete strips directly to disk.

     Raises: `Tiff.TiffError` if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed. *)
  val writeStrip : writer * Image.t -> unit

  (* `rowsWritten w` returns the total scanline rows passed to `w` so far. *)
  val rowsWritten : writer -> int

  (* `closeWriter w` flushes any trailing partial strip, writes IFD0 (and optional Exif sub-IFDs), patches the header first-IFD offset, and closes `w`.

     Raises: `Tiff.TiffError` (`TruncatedData`) if fewer than `height` rows were written before closing. *)
  val closeWriter : writer -> unit

  (* ---- Random-access multi-IFD tiled reader and writer ---- *)

  (* Typed single-band sample storage re-exported from `Tiff.band_data`. *)
  datatype band_data = datatype Tiff.band_data

  (* Arbitrary N-band raw raster sample container re-exported from `Tiff.raw_bands`. *)
  type raw_bands = Tiff.raw_bands

  (* Random-access multi-IFD TIFF/BigTIFF reader supporting O(1) tile and window decoding. *)
  type tiled_reader

  (* Streaming multi-IFD tiled TIFF/BigTIFF writer supporting COG IFD-before-data layout. *)
  type tiled_writer

  (* Tile grid dimensions for a tiled TIFF page. *)
  type tile_geom = {
    tileWidth : int,   (* Width of each tile in pixels. *)
    tileHeight : int,  (* Height of each tile in pixels. *)
    tilesX : int,      (* Number of tiles across the image width. *)
    tilesY : int       (* Number of tiles down the image height. *)
  }

  (* Page-level options for `openTiledWriter` and `openTiledWriterToSink`. *)
  type tiled_write_options = {
    byteOrder : Tiff.byte_order,
    bigTiff : bool,
    compression : Tiff.compression,
    predictor : Tiff.predictor,
    tileWidth : int,
    tileHeight : int,
    photometric : int,
    planar : bool,
    ifdsBeforeData : bool,
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : Tiff.raw_tag list
  }

  (* `openTiledReader lim path` opens `path` and parses all IFDs lazily without reading pixel payloads.

     Raises: `Tiff.TiffError` on invalid headers, cyclic IFDs, truncated tables, or limit violations. *)
  val openTiledReader : Tiff.limits -> string -> tiled_reader

  (* `openTiledReaderFromSource lim src` parses all IFDs lazily from `src` without reading pixel payloads.

     Raises: `Tiff.TiffError` on invalid headers, cyclic IFDs, truncated tables, or limit violations. *)
  val openTiledReaderFromSource : Tiff.limits -> ByteSource.source -> tiled_reader

  (* `tiledPageCount r` returns the number of IFD pages in `r`. *)
  val tiledPageCount : tiled_reader -> int

  (* `tiledPageInfo (r, pageIdx)` returns the `Tiff.page_info` for page `pageIdx`.

     Raises: `Tiff.TiffError` if `pageIdx` is out of range. *)
  val tiledPageInfo : tiled_reader * int -> Tiff.page_info

  (* `tiledPageRawTags (r, pageIdx)` returns all non-structural raw tags (including GeoTIFF tags) of page `pageIdx`.

     Raises: `Tiff.TiffError` if `pageIdx` is out of range. *)
  val tiledPageRawTags : tiled_reader * int -> Tiff.raw_tag list

  (* `tileGeometry (r, pageIdx)` returns `SOME` tile geometry for tiled IFDs, or `NONE` for strip IFDs.

     Raises: `Tiff.TiffError` if `pageIdx` is out of range. *)
  val tileGeometry : tiled_reader * int -> tile_geom option

  (* `readTile (r, pageIdx, tx, ty)` decodes tile `(tx, ty)` of page `pageIdx` into an `Image.t`.

     Reads only the byte range for tile `(tx, ty)`.

     Raises: `Tiff.TiffError` if closed, out of range, non-tiled, or `samplesPerPixel > 4`. *)
  val readTile : tiled_reader * int * int * int -> Image.t

  (* `readTileBands (r, pageIdx, tx, ty)` decodes tile `(tx, ty)` of page `pageIdx` into N-band `raw_bands`.

     Supports arbitrary `samplesPerPixel >= 1` and reads only the byte range for tile `(tx, ty)`.

     Raises: `Tiff.TiffError` if closed, out of range, non-tiled, or decompression fails. *)
  val readTileBands : tiled_reader * int * int * int -> raw_bands

  (* `readWindow (r, pageIdx, rect)` decodes sub-region `rect` using only intersecting tiles or strips.

     Reads O(tiles in window) byte ranges without decoding the full page.

     Raises: `Tiff.TiffError` if closed, out of range, exceeds `maxPixels`, or `samplesPerPixel > 4`. *)
  val readWindow : tiled_reader * int * Image.rect -> Image.t

  (* `readWindowBands (r, pageIdx, rect)` decodes sub-region `rect` into N-band `raw_bands` via O(tiles in window) I/O.

     Supports arbitrary `samplesPerPixel >= 1` across tiled and strip IFDs.

     Raises: `Tiff.TiffError` if closed, out of range, exceeds `maxPixels`, or decompression fails. *)
  val readWindowBands : tiled_reader * int * Image.rect -> raw_bands

  (* `closeTiledReader r` closes the underlying `ByteSource.source` handle (idempotent). *)
  val closeTiledReader : tiled_reader -> unit

  (* `openTiledWriter spec` opens `path` via `ByteSink.toFile` for multi-IFD tiled TIFF or COG output.

     Raises: `Tiff.TiffError` if `pages` is empty or any page specification or option is invalid. *)
  val openTiledWriter : {
    path : string,
    pages : {width : int, height : int, samplesPerPixel : int,
             bitsPerSample : int, sampleFormat : int,
             options : tiled_write_options} list
  } -> tiled_writer

  (* `openTiledWriterToSink spec` initializes a multi-IFD tiled TIFF or COG writer over `sink`.

     Pre-allocates IFD tables upfront when `ifdsBeforeData = true` (requiring `ByteSink.isSeekable sink`).

     Raises: `Tiff.TiffError` if `pages` is empty, options are invalid, or `sink` is not seekable. *)
  val openTiledWriterToSink : {
    sink : ByteSink.sink,
    pages : {width : int, height : int, samplesPerPixel : int,
             bitsPerSample : int, sampleFormat : int,
             options : tiled_write_options} list
  } -> tiled_writer

  (* `writeTile (w, pageIdx, tx, ty, img)` encodes and writes `img` as tile `(tx, ty)` of page `pageIdx`.

     Raises: `Tiff.TiffError` if `w` is closed, coordinates are out of range, or `img` is incompatible. *)
  val writeTile : tiled_writer * int * int * int * Image.t -> unit

  (* `writeTileBands (w, pageIdx, tx, ty, bands)` encodes and writes raw `bands` as tile `(tx, ty)` of page `pageIdx`.

     Raises: `Tiff.TiffError` if `w` is closed, coordinates are out of range, or `bands` mismatches the page. *)
  val writeTileBands : tiled_writer * int * int * int * raw_bands -> unit

  (* `closeTiledWriter w` finalizes IFD tables (leaving unwritten tiles as `(0, 0)`) and closes `w`.

     Raises: `Tiff.TiffError` if a Classic TIFF exceeds 4 GiB or sink patching fails. *)
  val closeTiledWriter : tiled_writer -> unit
end
