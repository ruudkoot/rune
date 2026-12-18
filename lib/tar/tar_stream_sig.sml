(* Constant-memory non-seeking TAR streaming writer and 1-byte-chunk pull reader.

   Supports raw `.tar` and streaming `.tar.{gz,bz2,xz,zst,lz4}`, PAX 1.0 sparse
   entries, raw entry copying, and sequential pull reading directly off pipes.

   Area: Compression and archives *)
signature TAR_STREAM =
sig
  (* Mutable streaming TAR writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks in O(1) memory. *)
  type entry_writer

  (* Mutable pull-based sequential TAR reader (auto-detects outer compression). *)
  type reader

  (* Handle for reading one streamed entry's logical bytes sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader`. *)
  type stream_summary = {
    entriesRead : int,
    compression : TarCodec.compression
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a constant-memory streaming TAR writer targeting `sink` (seekable or non-seekable pipe). *)
  val newWriter : Tar.write_options -> ByteSink.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming TAR writer. *)
  val writeToFile : Tar.write_options -> string -> writer

  (* `writeToOutstream opts outs` wraps a non-seekable `BinIO.outstream` as a streaming TAR writer. *)
  val writeToOutstream : Tar.write_options -> BinIO.outstream -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the tarball bytes.

     Example: `let val (w, done) = writeToBytes Tar.defaultWriteOptions in addEntry w (Tar.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Tar.entryCount (Tar.openBytes (done ())) end = 1` *)
  val writeToBytes : Tar.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Tar.entry_header * Word8Vector.vector -> unit

  (* `addSparseEntry w {header, realSize, regions}` writes a GNU PAX 1.0 sparse file whose allocated data spans are `regions`. *)
  val addSparseEntry :
    writer -> {
      header : Tar.entry_header,
      realSize : IntInf.int,
      regions : {offset : IntInf.int, data : Word8Vector.vector} list
    } -> unit

  (* `addDirectory w name` writes a directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a symbolic link entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addHardlink w {name, target}` writes a hard link entry. *)
  val addHardlink : writer -> {name : string, target : string} -> unit

  (* `beginEntry w (hdr, size)` begins streaming exactly `size` uncompressed bytes in O(1) memory. *)
  val beginEntry : writer -> Tar.entry_header * IntInf.int -> entry_writer

  (* `writeChunk (ew, sl)` streams uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` asserts exact `size` bytes were written, emits 512-byte padding, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e, overrideOpt)` copies `e`'s payload directly from `arch` into `w` in constant memory with optional header override. *)
  val copyRawEntry : writer -> Tar.archive * Tar.entry * Tar.entry_header option -> unit

  (* `finishWriter w` emits the 1024-byte zero EOA trailer, finishes outer compression, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader (O(1) Memory, 1-Byte Chunk Invariant) ---- *)

  (* `newReader opts pullChunk` creates a sequential pull reader over `pullChunk` (auto-detecting outer compression from leading bytes). *)
  val newReader : Tar.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull reader over `BinIO.instream`. *)
  val readFromInstream : Tar.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull reader over `data`. *)
  val readFromBytes : Tar.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next member header in `r`, returning `NONE` at EOA. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the decoded `TarFormat.header` of `se`. *)
  val entryInfo : stream_entry -> TarFormat.header

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` logical bytes from `se` (expanding sparse holes in O(1) memory). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains all remaining logical bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread payload and padding bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` drains to EOA, verifies outer stream integrity/checksums, and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
