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
end
