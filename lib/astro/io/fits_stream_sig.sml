(* Constant-memory $O(1)$ streaming FITS 4.0 reader and writer over
   `ByteSource.source` and `ByteSink.sink`, supporting huge multi-GB images,
   tile-compressed `ZIMAGE` streams, and multi-million-row `BINTABLE` catalogs
   within a fixed heap budget.

   Area: Science and engineering *)
signature FITS_STREAM =
sig
  (* ---- Streaming Reader ---- *)

  (* Open random-access streaming FITS reader holding only HDU header directory metadata. *)
  type reader

  (* `openReader opts src` scans HDU directory metadata from `src` in $O(1)$ data memory. *)
  val openReader : Fits.read_options -> ByteSource.source -> reader

  (* `hduCount r` returns the number of HDUs indexed in `r`. *)
  val hduCount : reader -> int

  (* `hduSummary (r, idx)` returns the `Fits.hdu_summary` for HDU `idx`. *)
  val hduSummary : reader * int -> Fits.hdu_summary

  (* `streamImageRows {reader, hduIndex, chunkRows}` streams a 2D `IMAGE` or `ZIMAGE` HDU row-strip by row-strip.

     Invokes callback `(startRow, chunk)` in $O(\text{width} \times \text{chunkRows})$ memory. *)
  val streamImageRows : {
    reader : reader,
    hduIndex : int,
    chunkRows : int
  } -> (int * FitsArray.t -> unit) -> unit

  (* `streamTableRows {reader, hduIndex, chunkRows}` streams a `TABLE` or `BINTABLE` HDU row-chunk by row-chunk.

     Invokes callback `(startRow, chunk)` in $O(\text{chunkRows})$ memory. *)
  val streamTableRows : {
    reader : reader,
    hduIndex : int,
    chunkRows : int
  } -> (int * FitsTable.t -> unit) -> unit

  (* `closeReader r` closes the underlying `ByteSource` of `r` (idempotent). *)
  val closeReader : reader -> unit

  (* ---- Streaming Writer ---- *)

  (* Sequential/seekable streaming FITS multi-HDU writer with automatic 2,880-byte block padding and incremental `DATASUM`/`CHECKSUM` accumulation. *)
  type writer

  (* Active handle for streaming pixel rows into an open `IMAGE` HDU. *)
  type image_stream

  (* Active handle for streaming table chunks into an open `BINTABLE` HDU. *)
  type table_stream

  (* `openWriter opts sink` creates a streaming FITS writer over `sink`. *)
  val openWriter : Fits.write_options -> ByteSink.sink -> writer

  (* `writePrimaryEmpty (w, hdr)` writes a header-only `NAXIS = 0` Primary HDU. *)
  val writePrimaryEmpty : writer * Fits.header -> unit

  (* `beginImage {writer, isPrimary, extname, header, bitpix, shape, scaling}` opens an `IMAGE` HDU for streaming row/slab writes. *)
  val beginImage : {
    writer : writer,
    isPrimary : bool,
    extname : string option,
    header : Fits.header,
    bitpix : FitsArray.bitpix,
    shape : int list,
    scaling : FitsArray.scaling
  } -> image_stream

  (* `writeImageChunk (s, arr)` writes the next sequential slab `arr` (matching inner axes) into `s`. *)
  val writeImageChunk : image_stream * FitsArray.t -> unit

  (* `finishImage s` pads the final 2,880-byte FITS block and backpatches `DATASUM`/`CHECKSUM` if seekable. *)
  val finishImage : image_stream -> unit

  (* `beginBinTable {writer, extname, header, schema, expectedRows}` opens a `BINTABLE` HDU for streaming row chunks.

     Backpatches `NAXIS2` on `finishBinTable` if `expectedRows = NONE` and sink is seekable. *)
  val beginBinTable : {
    writer : writer,
    extname : string option,
    header : Fits.header,
    schema : FitsTable.column_spec list,
    expectedRows : int option
  } -> table_stream

  (* `writeTableChunk (s, tbl)` appends rows of `tbl` to `s`. *)
  val writeTableChunk : table_stream * FitsTable.t -> unit

  (* `finishBinTable s` flushes VLA heap bytes, pads to 2,880 bytes, and backpatches `NAXIS2`/`PCOUNT`/`CHECKSUM`. *)
  val finishBinTable : table_stream -> unit

  (* `closeWriter w` flushes and closes `w` (idempotent). *)
  val closeWriter : writer -> unit
end
