(* Constant-memory sequential ARJ streaming writer (including multi-volume
   splitting and zero-recompression raw entry copying) and pull-based reader.

   Area: Compression and archives *)
signature ARJ_STREAM =
sig
  (* Mutable streaming single-volume ARJ writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential ARJ reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader` after consuming the End-Of-Archive marker. *)
  type stream_summary = {
    entriesRead : int,
    mainHeader : ArjFormat.main_header,
    trailingBytes : IntInf.int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming ARJ writer targeting `sink`.

     Backpatches local headers on seekable sinks, or buffers one entry up to
     `maxStreamBufferBytes` on non-seekable pipes. *)
  val newWriter : Arj.write_options -> ByteSink.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming ARJ writer. *)
  val writeToFile : Arj.write_options -> string -> writer

  (* `writeToOutstream opts outs` wraps a non-seekable `BinIO.outstream` as a streaming ARJ writer. *)
  val writeToOutstream : Arj.write_options -> BinIO.outstream -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the ARJ bytes.

     Example: `let val (w, done) = writeToBytes Arj.defaultWriteOptions in addEntry w (Arj.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Arj.entryCount (Arj.openBytes (done ())) end = 1` *)
  val writeToBytes : Arj.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Arj.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes an `ArjFormat.Directory` entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes an `ArjFormat.UnixSpecial` entry carrying a `'U'` `UxSymlink` extended header. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addChapterMark w {chapter, mtime}` writes an ARJ 2.50+ `<<<NNN>>>` chapter marker header. *)
  val addChapterMark : writer -> {chapter : int, mtime : DateTime.instant option} -> unit

  (* `beginEntry w hdr` begins streaming a new entry into `w`. *)
  val beginEntry : writer -> Arj.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses (and encrypts if configured) slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream, writes/backpatches its local header and CRC-32, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` copies compressed bytes of single-fragment entry `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Arj.archive * Arj.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, comment, timestamps, mode, chapter range, or extended headers. *)
  val copyRawEntryWith :
    writer -> Arj.archive * Arj.entry * {
      name : string option,
      comment : string option,
      mtime : DateTime.instant option,
      fileMode : Word32.word option,
      firstChapter : int option,
      lastChapter : int option,
      extendedHeaders : ArjFormat.ext_header list option
    } -> unit

  (* `finishWriter w` writes the 4-byte EOA marker, backpatches main-header metadata on seekable sinks, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* `writeVolumes opts {maxVolumeBytes, openVolumeSink, entries}` streams entries across multiple volumes.

     Invokes `openVolumeSink volIndex` for each volume (`0, 1, 2, ...`) and returns the volume count. *)
  val writeVolumes : Arj.write_options -> {
    maxVolumeBytes : IntInf.int,
    openVolumeSink : int -> ByteSink.sink,
    entries : Arj.entry_spec list
  } -> int

  (* ---- Streaming Pull Reader ---- *)

  (* `newReader opts pullChunk` creates a sequential pull-based ARJ reader over `pullChunk`. *)
  val newReader : Arj.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull-based ARJ reader over `BinIO.instream`. *)
  val readFromInstream : Arj.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull-based ARJ reader over `data`. *)
  val readFromBytes : Arj.read_options -> Word8Vector.vector -> reader

  (* `mainHeader r` returns the parsed Archive Main Header of `r`. *)
  val mainHeader : reader -> ArjFormat.main_header

  (* `nextEntry r` advances to the next Local File Header in `r`, returning `NONE` at the EOA marker. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the parsed Local File Header of `se`. *)
  val entryInfo : stream_entry -> ArjFormat.local_header

  (* `setPassword (se, pw)` supplies the decryption password for encrypted stream entry `se` prior to reading chunks. *)
  val setPassword : stream_entry * string -> unit

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at entry EOF, verifying CRC-32 and exact size). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread compressed bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` asserts the EOA marker was reached and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
