(* Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access
   codec, 64-bit virtual file offsets, `.gzi` index I/O, and transparent
   plain / GZIP / BGZF auto-detecting byte streams.

   Every BGZF block is an RFC 1952 GZIP member carrying the 6-byte `BC` extra
   subfield (`BSIZE = block_size - 1`) with uncompressed payload <= 65,536 bytes
   and compressed block size <= 65,536 bytes, terminated by the canonical 28-byte
   empty BGZF EOF marker.

   Area: Science and engineering *)
signature BIO_BGZF =
sig
  (* ---- Types ---- *)

  (* 64-bit BGZF virtual file offset: `(coffset << 16) | uoffset`. *)
  eqtype voffset

  (* Detected compression container format for auto-detecting readers. *)
  datatype stream_kind =
      Plain (* Uncompressed raw bytes. *)
    | Gzip  (* Standard RFC 1952 GZIP stream without BGZF `BC` subfield. *)
    | Bgzf  (* SAMv1 BGZF blocked GZIP stream supporting virtual-offset seeking. *)

  (* Single block mapping entry in a `.gzi` BGZF index. *)
  type gzi_entry = {
    compressedOffset : IntInf.int,
    uncompressedOffset : IntInf.int
  }

  (* Parsed `.gzi` BGZF random-access index. *)
  type gzi_index = {
    entries : gzi_entry vector
  }

  (* Mutable O(1)-memory BGZF reader supporting sequential reads and `seekVoffset`. *)
  type reader

  (* Mutable O(1)-memory BGZF writer tracking exact virtual offsets per write. *)
  type writer

  (* Mutable O(1)-memory transparent reader over plain, standard GZIP, or BGZF input. *)
  type auto_reader

  (* ---- Constants & Virtual Offsets ---- *)

  (* Maximum uncompressed bytes per BGZF block (`65536`). *)
  val maxBlockPayload : int

  (* Canonical 28-byte empty BGZF EOF marker block. *)
  val eofMarker : Word8Vector.vector

  (* `makeVoffset {coffset, uoffset}` packs compressed block offset `coffset` and intra-block offset `uoffset in 0..65535`.

     Raises: `BioError.BioError` with `Coordinate` if `coffset < 0`, `coffset >= 2^48`, or `uoffset` is out of range. *)
  val makeVoffset : {coffset : IntInf.int, uoffset : int} -> voffset

  (* `voffsetFromWord64 w` wraps raw 64-bit BGZF virtual offset `w`. *)
  val voffsetFromWord64 : Word64.word -> voffset

  (* `voffsetToWord64 v` returns the raw 64-bit encoding of `v`. *)
  val voffsetToWord64 : voffset -> Word64.word

  (* `voffsetCoffset v` extracts the 48-bit compressed block byte offset of `v`. *)
  val voffsetCoffset : voffset -> IntInf.int

  (* `voffsetUoffset v` extracts the 16-bit uncompressed intra-block byte offset of `v`. *)
  val voffsetUoffset : voffset -> int

  (* `compareVoffset (a, b)` compares virtual offsets in stream order. *)
  val compareVoffset : voffset * voffset -> order

  (* ---- Detection & One-Shot Helpers ---- *)

  (* `sniffKind prefix` inspects the leading header bytes to classify `Plain`, `Gzip`, or `Bgzf`. *)
  val sniffKind : Word8Vector.vector -> stream_kind

  (* `compress level data` compresses `data` into valid BGZF blocks terminated by `eofMarker`. *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress lim data` inflates all BGZF blocks in `data`, checking every CRC-32 and `maxBgzfDecompressedBytes`.

     Raises: `BioError.BioError` with `Codec`, `Checksum`, or `LimitExceeded`. *)
  val decompress : BioLimits.limits -> Word8Vector.vector -> Word8Vector.vector

  (* ---- Streaming & Random-Access BGZF Reader ---- *)

  (* `openReader lim src` opens a BGZF reader over seekable `ByteSource.source` `src` under caps `lim`.

     Raises: `BioError.BioError` if `src` does not begin with a valid BGZF block. *)
  val openReader : BioLimits.limits -> ByteSource.source -> reader

  (* `readBytes (r, n)` reads up to `n` uncompressed bytes from `r` (empty vector on EOF).

     Raises: `BioError.BioError` on corrupt blocks, CRC mismatch, or decompressed byte cap. *)
  val readBytes : reader * int -> Word8Vector.vector

  (* `readExact (r, n)` reads exactly `n` uncompressed bytes from `r`.

     Raises: `BioError.BioError` with `Format` if EOF occurs before `n` bytes are read. *)
  val readExact : reader * int -> Word8Vector.vector

  (* `readLine r` reads the next LF or CRLF terminated line (stripping line endings), or `NONE` at EOF.

     Raises: `BioError.BioError` with `LimitExceeded` if the line exceeds `#maxLineBytes`. *)
  val readLine : reader -> string option

  (* `currentVoffset r` returns the current BGZF virtual offset of `r`. *)
  val currentVoffset : reader -> voffset

  (* `seekVoffset (r, vo)` jumps `r` in O(1) directly to virtual offset `vo`.

     Raises: `BioError.BioError` with `Codec` or `Coordinate` if `vo` does not land on a valid BGZF block. *)
  val seekVoffset : reader * voffset -> unit

  (* `hasEofMarker r` checks in O(1) whether the underlying source ends with the 28-byte `eofMarker`. *)
  val hasEofMarker : reader -> bool

  (* `closeReader r` releases buffers and closes the underlying source (idempotent). *)
  val closeReader : reader -> unit

  (* ---- Streaming BGZF Writer ---- *)

  (* `openWriter {level, buildGzi} sink` opens a streaming BGZF writer writing to `sink`. *)
  val openWriter : {level : Deflate.level, buildGzi : bool} -> ByteSink.sink -> writer

  (* `writeBytes (w, bv)` appends uncompressed bytes `bv`, flushing BGZF blocks as needed. *)
  val writeBytes : writer * Word8Vector.vector -> unit

  (* `writeSlice (w, sl)` appends uncompressed slice `sl`. *)
  val writeSlice : writer * Word8VectorSlice.slice -> unit

  (* `writeString (w, s)` appends raw bytes of `s`. *)
  val writeString : writer * string -> unit

  (* `flushBlock w` forces the current buffered payload out as a complete BGZF block. *)
  val flushBlock : writer -> unit

  (* `writerVoffset w` returns the virtual offset where the next written byte will reside. *)
  val writerVoffset : writer -> voffset

  (* `finishWriter w` flushes any pending payload, emits `eofMarker`, closes `w`, and returns the built `.gzi` index when `buildGzi = true`. *)
  val finishWriter : writer -> gzi_index option

  (* ---- .gzi Index Codecs & Lookup ---- *)

  (* `decodeGzi bytes` parses a binary `.gzi` BGZF index.

     Raises: `BioError.BioError` with `Index` on malformed or non-monotonic entries. *)
  val decodeGzi : Word8Vector.vector -> gzi_index

  (* `encodeGzi idx` encodes `idx` to binary `.gzi` format. *)
  val encodeGzi : gzi_index -> Word8Vector.vector

  (* `buildGzi lim src` scans BGZF headers in `src` in O(1) memory to build a `.gzi` index. *)
  val buildGzi : BioLimits.limits -> ByteSource.source -> gzi_index

  (* `uncompressedToVoffset (idx, uoff)` maps an uncompressed 64-bit byte offset to its exact BGZF `voffset` via binary search.

     Raises: `BioError.BioError` with `Coordinate` if `uoff < 0`. *)
  val uncompressedToVoffset : gzi_index * IntInf.int -> voffset

  (* ---- Transparent Plain / GZIP / BGZF Auto-Detecting Reader ---- *)

  (* `openAutoReader lim src` detects `Plain`, `Gzip`, or `Bgzf` and returns a unified streaming reader. *)
  val openAutoReader : BioLimits.limits -> ByteSource.source -> auto_reader

  (* `autoKind r` returns the detected `stream_kind` of `r`. *)
  val autoKind : auto_reader -> stream_kind

  (* `autoReadBytes (r, n)` reads up to `n` uncompressed bytes from `r`. *)
  val autoReadBytes : auto_reader * int -> Word8Vector.vector

  (* `autoReadLine r` reads the next stripped text line from `r`, or `NONE` at EOF. *)
  val autoReadLine : auto_reader -> string option

  (* `autoClose r` closes `r` and its underlying `ByteSource.source`. *)
  val autoClose : auto_reader -> unit
end
