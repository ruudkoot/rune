(* Pure-SML FITS 4.0 container reader, validator, writer, tile-compression
   engine (`RICE_1`, `GZIP_1`, `GZIP_2`, `PLIO_1`, `HCOMPRESS_1`), `.fits.gz`
   wrapper, `CHECKSUM`/`DATASUM` verifier, and lossless surgical HDU editor.

   Area: Science and engineering *)
signature FITS =
sig
  (* ---- Header Cards & Values ---- *)

  (* Typed FITS 4.0 header keyword value. *)
  datatype card_value =
      ValLogical of bool
    | ValInt of IntInf.int     (* Exact 64-bit or big integer keyword value. *)
    | ValReal of real
    | ValComplex of Complex.t
    | ValString of string      (* Supports multi-card `CONTINUE` long strings. *)
    | ValEmpty                 (* Keyword present with no value indicator or blank value. *)

  (* Single logical FITS header record (preserving raw 80-byte cards for lossless surgical re-emission). *)
  datatype card =
      KeyCard of {
        keyword : string,      (* Standard 1..8-char uppercase keyword or ESO `HIERARCH ...` key. *)
        value : card_value,
        comment : string option
      }
    | CommentCard of string    (* `COMMENT` commentary card. *)
    | HistoryCard of string    (* `HISTORY` provenance card. *)
    | BlankCard of string      (* Blank-keyword commentary card. *)

  (* Ordered immutable FITS header preserving card order, comments, and `CONTINUE` continuations. *)
  type header

  (* ---- Tile Compression Configuration ---- *)

  (* All standard FITS 4.0 Tile-Compressed Image / Table compression algorithms (`ZCMPTYPE`). *)
  datatype tile_compression =
      TileNoCompress   (* `NOCOMPRESS` *)
    | TileGzip1        (* `GZIP_1` (standard RFC 1952 gzip per tile via `lib/compress`). *)
    | TileGzip2        (* `GZIP_2` (byte-plane shuffled gzip per tile for float/int arrays). *)
    | TileRice1 of {blockSize : int, bytePix : int} (* `RICE_1` Golomb-Rice coding (`blockSize = 16|32`). *)
    | TilePlio1        (* `PLIO_1` IRAF pixel-list run-length coding. *)
    | TileHcompress1 of {scale : real, smooth : bool} (* `HCOMPRESS_1` 2D Haar wavelet + quadtree bitplane coding. *)

  (* Quantization dither method (`ZQUANTIZ`) for floating-point tile compression. *)
  datatype tile_quantize =
      QuantNone
    | QuantSubtractiveDither1 of {qLevel : real, seed : int}
    | QuantSubtractiveDither2 of {qLevel : real, seed : int}

  (* Full tile compression specification for writing `CompressedImageHdu`. *)
  type tile_config = {
    compression : tile_compression,
    tileShape : int list option, (* `ZTILEn`; defaults to row-by-row `[NAXIS1, 1, ...]`. *)
    quantize : tile_quantize
  }

  (* ---- HDUs & FITS Document ---- *)

  (* Kind of FITS Header-Data Unit. *)
  datatype hdu_kind =
      Primary
    | ImageExt
    | AsciiTableExt
    | BinTableExt
    | CompressedImageExt
    | CompressedTableExt
    | UnknownExt of string

  (* Light-weight HDU directory entry produced by O(1) `inspectSource` without decoding payloads. *)
  type hdu_summary = {
    index : int,
    kind : hdu_kind,
    extname : string option,
    extver : int option,
    header : header,
    headerOffset : IntInf.int,
    headerBytes : IntInf.int,
    dataOffset : IntInf.int,
    dataBytes : IntInf.int,
    paddedDataBytes : IntInf.int
  }

  (* Materialized FITS HDU payload. *)
  datatype hdu_data =
      NoData
    | ImageData of FitsArray.t
    | TableData of FitsTable.t
    | RawData of Word8Vector.vector

  (* Complete FITS HDU combining header metadata and payload. *)
  type hdu = {
    kind : hdu_kind,
    header : header,
    data : hdu_data
  }

  (* Complete multi-HDU FITS document (`Primary` at index 0 followed by 0 or more extensions). *)
  type document = hdu vector

  (* Decoding/validation options. *)
  type read_options = {
    limits : AstroError.limits,
    strict : bool,           (* Reject non-standard cards, unpadded blocks, or invalid `TFORM`. *)
    verifyChecksums : bool,  (* Verify `DATASUM` and `CHECKSUM` whenever present. *)
    autoGunzip : bool,       (* Transparently gunzip `.fits.gz` streams via `lib/compress`. *)
    decompressTiles : bool   (* Automatically decode `ZIMAGE` tile-compressed HDUs into `ImageData`. *)
  }

  (* Writing options. *)
  type write_options = {
    writeChecksums : bool,   (* Compute and emit `DATASUM` and `CHECKSUM` on every HDU. *)
    gzipOutput : bool        (* Wrap emitted FITS stream in RFC 1952 gzip via `lib/compress`. *)
  }

  (* ---- Header Operations ---- *)

  (* Empty FITS header. *)
  val emptyHeader : header

  (* `headerFromCards cards` constructs an immutable FITS header from `cards`. *)
  val headerFromCards : card list -> header

  (* `headerCards hdr` returns all logical cards of `hdr` in order. *)
  val headerCards : header -> card list

  (* `getCard (hdr, key)` finds the first `KeyCard` matching uppercase/HIERARCH `key`. *)
  val getCard : header * string -> (card_value * string option) option

  (* `getString (hdr, key)` extracts a trimmed string value for `key`. *)
  val getString : header * string -> string option

  (* `getInt (hdr, key)` extracts an `int` value for `key`. *)
  val getInt : header * string -> int option

  (* `getInt64 (hdr, key)` extracts an `Int64.int` value for `key`. *)
  val getInt64 : header * string -> Int64.int option

  (* `getReal (hdr, key)` extracts a `real` (coercing integer values) for `key`. *)
  val getReal : header * string -> real option

  (* `getBool (hdr, key)` extracts a logical `bool` value for `key`. *)
  val getBool : header * string -> bool option

  (* `setCard (hdr, key, value, comment)` updates `key` in place if present, or appends it. *)
  val setCard : header * string * card_value * string option -> header

  (* `addComment (hdr, text)` appends a `COMMENT` card. *)
  val addComment : header * string -> header

  (* `addHistory (hdr, text)` appends a `HISTORY` card. *)
  val addHistory : header * string -> header

  (* `removeCard (hdr, key)` deletes all cards matching `key`. *)
  val removeCard : header * string -> header

  (* ---- HDU Builders & Queries ---- *)

  (* `primaryHdu (hdr, arrOpt)` constructs a Primary HDU with optional image array `arrOpt`. *)
  val primaryHdu : header * FitsArray.t option -> hdu

  (* `imageHdu (extname, hdr, arr)` constructs an `IMAGE` extension HDU. *)
  val imageHdu : string option * header * FitsArray.t -> hdu

  (* `compressedImageHdu (extname, hdr, cfg, arr)` constructs a tile-compressed `ZIMAGE` extension HDU. *)
  val compressedImageHdu : string option * header * tile_config * FitsArray.t -> hdu

  (* `asciiTableHdu (extname, hdr, tbl)` constructs an ASCII `TABLE` extension HDU. *)
  val asciiTableHdu : string option * header * FitsTable.t -> hdu

  (* `binTableHdu (extname, hdr, tbl)` constructs a binary `BINTABLE` extension HDU. *)
  val binTableHdu : string option * header * FitsTable.t -> hdu

  (* `findHdu (doc, extname)` returns the first HDU whose `EXTNAME` matches `extname` (case-insensitive). *)
  val findHdu : document * string -> (int * hdu) option

  (* `findHduVersion (doc, extname, extver)` finds an HDU by `(EXTNAME, EXTVER)`. *)
  val findHduVersion : document * string * int -> (int * hdu) option

  (* ---- Inspection, Reading, Writing & Surgical Editing ---- *)

  (* Default lenient/observatory read options (`defaultLimits`, `autoGunzip = true`, `decompressTiles = true`). *)
  val defaultReadOptions : read_options

  (* Default write options (`writeChecksums = false`, `gzipOutput = false`). *)
  val defaultWriteOptions : write_options

  (* `inspectSource opts src` scans all HDU headers and byte offsets of `src` in O(1) payload memory. *)
  val inspectSource : read_options -> ByteSource.source -> hdu_summary vector

  (* `readHduFromSource opts (src, summary)` materializes a single HDU identified by `summary`. *)
  val readHduFromSource : read_options -> ByteSource.source * hdu_summary -> hdu

  (* `readSource opts src` parses a full FITS (or `.fits.gz`) document from `src`. *)
  val readSource : read_options -> ByteSource.source -> document

  (* `readBytes opts bytes` parses a full FITS document from an in-memory byte vector. *)
  val readBytes : read_options -> Word8Vector.vector -> document

  (* `readFile opts path` reads a FITS file from disk using `ByteSource.fromFile`. *)
  val readFile : read_options -> string -> document

  (* `writeSink opts (doc, sink)` encodes `doc` to 2,880-byte-aligned FITS blocks on `sink`. *)
  val writeSink : write_options -> document * ByteSink.sink -> unit

  (* `writeBytes opts doc` encodes `doc` into a `Word8Vector.vector`. *)
  val writeBytes : write_options -> document -> Word8Vector.vector

  (* `writeFile opts (path, doc)` writes `doc` atomically to `path`. *)
  val writeFile : write_options -> string * document -> unit

  (* `updateHeaders {opts, src, dst, transforms}` performs lossless surgical FITS header updates from `src` to `dst`.

     Copies untouched HDU payload bytes verbatim via `ByteSink.copyRange` without decoding or re-encoding pixel/table payloads. *)
  val updateHeaders : {
    opts : read_options,
    src : ByteSource.source,
    dst : ByteSink.sink,
    transforms : (int * (header -> header)) list
  } -> unit

  (* ---- FITS Checksum Utilities & Pretty Printing ---- *)

  (* `datasum bytes` computes the FITS 32-bit 1's-complement data checksum (`DATASUM`). *)
  val datasum : Word8Vector.vector -> Word32.word

  (* `encodeChecksum word` encodes a 32-bit complement checksum as the standard 16-char ASCII `CHECKSUM` string. *)
  val encodeChecksum : Word32.word -> string

  (* `headerToPretty hdr` formats `hdr` as a readable `Pretty.doc`. *)
  val headerToPretty : header -> unit Pretty.doc
end
