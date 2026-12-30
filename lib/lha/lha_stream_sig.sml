(* Constant-memory sequential LHA streaming writer and pull-based reader.

   Supports seek-backpatching, bounded pipe buffering, zero-recompression raw
   entry copying, and 1-byte-chunk-invariant streaming reads across Levels 0-3.

   Area: Compression and archives *)
signature LHA_STREAM =
sig
  (* Mutable streaming LHA archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential LHA archive reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader` after reaching the End-Of-Archive byte. *)
  type stream_summary = {
    entriesRead : int,
    trailingBytes : IntInf.int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming LHA writer targeting `sink`.

     Backpatches headers on seekable sinks, or buffers one entry up to
     `maxStreamBufferBytes` on non-seekable pipes. *)
  val newWriter : Lha.write_options -> ByteSink.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming LHA writer. *)
  val writeToFile : Lha.write_options -> string -> writer

  (* `writeToOutstream opts outs` wraps a non-seekable `BinIO.outstream` as a streaming LHA writer. *)
  val writeToOutstream : Lha.write_options -> BinIO.outstream -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the LHA bytes.

     Example: `let val (w, done) = writeToBytes Lha.defaultWriteOptions in addEntry w (Lha.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Lha.entryCount (Lha.openBytes (done ())) end = 1` *)
  val writeToBytes : Lha.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Lha.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes an `-lhd-` directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a Unix `-lhd-` `S_IFLNK` `name|target` symlink entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `beginEntry w hdr` begins streaming a new entry into `w`. *)
  val beginEntry : writer -> Lha.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream, writes/backpatches its header and CRC-16-IBM, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` copies compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Lha.archive * Lha.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, header level, comment, timestamps, mode, or extended headers. *)
  val copyRawEntryWith :
    writer -> Lha.archive * Lha.entry * {
      name : string option,
      level : LhaFormat.header_level option,
      comment : string option,
      mtime : DateTime.instant option,
      unixMode : Word32.word option,
      extraHeaders : LhaFormat.ext_header list option
    } -> unit

  (* `finishWriter w` writes the trailing `0x00` EOA byte, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader ---- *)

  (* `newReader opts pullChunk` creates a sequential pull-based LHA reader over `pullChunk`. *)
  val newReader : Lha.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull-based LHA reader over `BinIO.instream`. *)
  val readFromInstream : Lha.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull-based LHA reader over `data`. *)
  val readFromBytes : Lha.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next member header in `r`, returning `NONE` at the `0x00` EOA byte. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the parsed `LhaFormat.header` of `se`. *)
  val entryInfo : stream_entry -> LhaFormat.header

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at EOF, verifying CRC-16-IBM and size). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread compressed bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` finishes reading to EOA and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
