(* Constant-memory sequential ZIP streaming writer and pull-based reader.

   Writes arbitrarily large archives to seekable files or non-seekable pipes
   (automatically switching to Data Descriptors and ZIP64 when needed), copies
   unmodified entries raw with zero recompression, and reads sequential ZIP
   streams including signatured and signatureless 32/64-bit Data Descriptors
   across Store, Deflate, Deflate64, BZip2, LZMA (EOPM), and Zstd.

   Area: Compression and archives *)
signature ZIP_STREAM =
sig
  (* Mutable streaming archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential archive reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Local-header metadata available immediately when `nextEntry` yields an entry. *)
  type local_entry_info = {
    name : string,
    rawName : Word8Vector.vector,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    extra : ZipFormat.extra_field list,
    hasDataDescriptor : bool
  }

  (* Summary returned by `finishReader` after reading the Central Directory. *)
  type stream_summary = {
    entriesRead : int,
    comment : string,
    centralDirectoryVerified : bool
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming ZIP archive writer writing to `sink`. *)
  val newWriter : Zip.write_options -> ByteSink.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming ZIP archive writer. *)
  val writeToFile : Zip.write_options -> string -> writer

  (* `writeToOutstream opts outs` wraps a non-seekable `BinIO.outstream` as a streaming ZIP archive writer. *)
  val writeToOutstream : Zip.write_options -> BinIO.outstream -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the written ZIP bytes.

     Example: `let val (w, done) = writeToBytes Zip.defaultWriteOptions in addEntry w (Zip.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Zip.entryCount (Zip.openBytes (done ())) end = 1` *)
  val writeToBytes : Zip.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Zip.entry_header * Word8Vector.vector -> unit

  (* `addStoredRaw w {name, data, dosTime}` writes an uncompressed entry with zero extra fields and no Data Descriptor (ODF/EPUB offset-30 `mimetype`). *)
  val addStoredRaw : writer -> {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} -> unit

  (* `addDirectory w name` writes an empty directory entry (appending `/` if absent). *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a POSIX symbolic link entry pointing to `target`. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `beginEntry w hdr` begins streaming a new entry into `w`. *)
  val beginEntry : writer -> Zip.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses and streams uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's compressed stream and writes its Data Descriptor or backpatches its Local File Header. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` streams compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Zip.archive * Zip.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating entry name, comment, timestamps, mode, or extra fields. *)
  val copyRawEntryWith :
    writer -> Zip.archive * Zip.entry * {
      name : string option,
      comment : string option,
      mtime : DateTime.instant option,
      unixMode : Word32.word option,
      extra : ZipFormat.extra_field list option
    } -> unit

  (* `finishWriter w` writes the Central Directory, optional ZIP64 EOCD/Locator, and EOCD, then flushes and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader ---- *)

  (* `newReader opts pullChunk` creates a sequential pull-based ZIP reader over chunk producer `pullChunk`. *)
  val newReader : Zip.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull-based ZIP reader over `BinIO.instream`. *)
  val readFromInstream : Zip.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull-based ZIP reader over `data`. *)
  val readFromBytes : Zip.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next Local File Header in `r`, returning `NONE` at the Central Directory. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the Local File Header metadata of `se`. *)
  val entryInfo : stream_entry -> local_entry_info

  (* `setPassword (se, pw)` supplies the decryption password for encrypted stream entry `se` prior to reading chunks. *)
  val setPassword : stream_entry * string -> unit

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at entry EOF, verifying CRC-32 and Data Descriptor). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` advances past any unread bytes (and Data Descriptor) of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` reads the trailing Central Directory and EOCD and audits them against the streamed entries. *)
  val finishReader : reader -> stream_summary
end
