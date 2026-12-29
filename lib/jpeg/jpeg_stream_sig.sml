(* Constant-memory MCU-row streaming JPEG file reader and writer.

   Streams single-scan sequential Baseline (`SOF0`) and Extended Sequential
   (`SOF1`) JPEG files MCU-row by MCU-row in O(width) memory without buffering
   full canvases or compressed scan streams. Progressive (`SOF2`), Lossless
   (`SOF3`), DNL (`height = 0`), and multi-scan files are decoded seamlessly
   via `Jpeg.decodeDocumentWithLimits` and yielded in horizontal strips.

   Area: Graphics

   See also: `JPEG`, `IMAGE` *)
signature JPEG_STREAM =
sig
  (* Streaming JPEG file reader positioned at the image scanlines. *)
  type reader

  (* Streaming JPEG file writer supporting incremental scanline strip writes. *)
  type writer

  (* `openReader limits path` opens a JPEG file and validates its header without buffering scan payloads.

     Parses SOI, metadata, quantization/Huffman tables, and SOF under `limits`, returning a streaming `reader`.

     Raises: `Jpeg.JpegError` on malformed headers, unsupported modes, or limit violations. *)
  val openReader : Jpeg.limits -> string -> reader

  (* `readerInfo r` returns the `Jpeg.header_info` parsed when `r` was opened. *)
  val readerInfo : reader -> Jpeg.header_info

  (* `readerHeader r` is an alias for `readerInfo r`. *)
  val readerHeader : reader -> Jpeg.header_info

  (* `rowsRemaining r` returns the number of unread scanline rows left in `r`. *)
  val rowsRemaining : reader -> int

  (* `readRows (r, maxRows)` reads up to `maxRows` scanline rows from `r` into a compact `Image.t`, returning `NONE` at end-of-image.

     Raises: `Domain` if `maxRows <= 0`, or `Jpeg.JpegError` on malformed scan data.

     Example: `let val img = Image.fromBytes {width = 16, height = 16, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (768, fn _ => 0w120)} val p = "/tmp/rune_jpg_stream_ex.jpg" val () = Jpeg.writeFile p img val r = openReader Jpeg.defaultLimits p val s1 = readRows (r, 8) val s2 = readRows (r, 8) val s3 = readRows (r, 8) val () = closeReader r val () = OS.FileSys.remove p handle _ => () in Option.isSome s1 andalso Image.height (Option.valOf s1) = 8 andalso Option.isSome s2 andalso Image.height (Option.valOf s2) = 8 andalso not (Option.isSome s3) end` *)
  val readRows : reader * int -> Image.t option

  (* `closeReader r` closes the underlying binary file handle (idempotent). *)
  val closeReader : reader -> unit

  (* `foldRows limits {path, stripHeight} f init` folds `f (strip, acc)` over every non-empty horizontal strip of `path` and always closes the file. *)
  val foldRows : Jpeg.limits -> {path : string, stripHeight : int} -> (Image.t * 'a -> 'a) -> 'a -> 'a

  (* `openWriter spec` opens `path` for single-pass MCU-row streaming Baseline (`SOF0`) JPEG output of dimensions `width x height`.

     Uses standard ITU-T T.81 Annex K.3 Huffman tables so scan bytes stream directly to disk in O(width) memory.

     Raises: `Jpeg.JpegError` if dimensions are outside `1..65535`, `#progressive (#options spec)` is true, or options/metadata are invalid.

     Example: `let val p = "/tmp/rune_jpg_stream_wr.jpg" val strip = Image.fromBytes {width = 8, height = 4, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.tabulate (32, fn _ => 0w100)} val w = openWriter {path = p, width = 8, height = 8, layout = Image.Gray8, colorSpace = Image.SGray, options = Jpeg.defaultEncodeOptions} val () = writeRows (w, strip) val () = writeRows (w, strip) val () = closeWriter w val img = Jpeg.decodeFile p val () = OS.FileSys.remove p handle _ => () in Image.width img = 8 andalso Image.height img = 8 end` *)
  val openWriter : {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    options : Jpeg.encode_options
  } -> writer

  (* `writeRows (w, strip)` appends all scanline rows of `strip` to `w`.

     Raises: `Jpeg.JpegError` if `strip` width differs from `w`, remaining height is exceeded, or `w` is closed. *)
  val writeRows : writer * Image.t -> unit

  (* `rowsWritten w` returns the total scanline rows written to `w` so far. *)
  val rowsWritten : writer -> int

  (* `closeWriter w` pads and encodes any buffered final MCU row, flushes the entropy bit writer, writes `EOI` (`0xFF 0xD9`), and closes `w`.

     Raises: `Jpeg.JpegError` (`TruncatedData`) if fewer than `height` rows were written before closing. *)
  val closeWriter : writer -> unit
end
