(* Constant-memory scanline-streaming PNG-3 file reader and writer.

   Streams sequential PNG images row-by-row in O(width) memory without
   buffering full uncompressed canvases or `IDAT` payloads. Interlaced Adam7
   inputs are decoded seamlessly on `openReader` and yielded in strips.

   Area: Graphics

   See also: `PNG`, `IMAGE` *)
signature PNG_STREAM =
sig
  (* Streaming PNG file reader positioned at the image scanlines. *)
  type reader

  (* Streaming PNG file writer supporting incremental scanline strip writes. *)
  type writer

  (* `openReader limits path` opens a PNG file, validates its signature, `IHDR`, and pre-`IDAT` metadata without loading `IDAT`, and returns a streaming `reader`.

     Raises: `Png.PngError` on malformed headers, ordering errors, or limit violations. *)
  val openReader : Png.limits -> string -> reader

  (* `readerHeader r` returns the `Png.header_info` parsed when `r` was opened. *)
  val readerHeader : reader -> Png.header_info

  (* `readerMetadata r` returns the pre-`IDAT` `Png.metadata` parsed when `r` was opened. *)
  val readerMetadata : reader -> Png.metadata

  (* `rowsRemaining r` returns the number of unread scanline rows left in `r`. *)
  val rowsRemaining : reader -> int

  (* `readRows (r, maxRows)` reads up to `maxRows` scanline rows from `r` into a compact `Image.t`, returning `NONE` at end-of-image.

     Raises: `Domain` if `maxRows <= 0`, or `Png.PngError` on malformed `IDAT`/ZLIB/CRC data.

     Example: `let val img = Image.fromBytes {width = 2, height = 3, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, Word8.fromInt)} val p = "/tmp/rune_png_stream_ex.png" val () = Png.writeFile p img val r = openReader Png.defaultLimits p val s1 = readRows (r, 2) val s2 = readRows (r, 2) val s3 = readRows (r, 2) val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 2 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 1 andalso not (Option.isSome s3) end` *)
  val readRows : reader * int -> Image.t option

  (* `closeReader r` closes the underlying binary file handle (idempotent). *)
  val closeReader : reader -> unit

  (* `foldRows limits {path, stripHeight} f init` folds `f (strip, acc)` over every non-empty horizontal strip of `path` and always closes the file. *)
  val foldRows : Png.limits -> {path : string, stripHeight : int} -> (Image.t * 'a -> 'a) -> 'a -> 'a

  (* `openWriter spec` opens `path` for streaming sequential PNG output of dimensions `width x height`.

     Writes the PNG signature, `IHDR`, and pre-`IDAT` metadata chunks immediately.

     Raises: `Png.PngError` if dimensions are non-positive or `#interlace (#options spec)` is true.

     Example: `let val p = "/tmp/rune_png_stream_wr.png" val strip = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20]} val w = openWriter {path = p, width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, options = Png.defaultEncodeOptions} val () = writeRows (w, strip) val () = writeRows (w, strip) val () = closeWriter w val img = Png.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.height img = 2 andalso Image.width img = 2 end` *)
  val openWriter : {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    options : Png.encode_options
  } -> writer

  (* `writeRows (w, strip)` appends all scanline rows of `strip` to `w`.

     Raises: `Png.PngError` if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed. *)
  val writeRows : writer * Image.t -> unit

  (* `rowsWritten w` returns the total scanline rows written to `w` so far. *)
  val rowsWritten : writer -> int

  (* `closeWriter w` finishes the ZLIB stream, writes any remaining `IDAT` and `IEND` chunks, and closes `w`.

     Raises: `Png.PngError` (`TruncatedData`) if fewer than `height` rows were written before closing. *)
  val closeWriter : writer -> unit
end
