(* Constant-memory 7z streaming writer and single-pass solid-block pull reader.

   Supports seek-backpatched SignatureHeader, solid and non-solid folder
   streaming, zero-recompression raw folder copying, and lazy single-folder
   sequential reading.

   Area: Compression and archives *)
signature SEVEN_ZIP_STREAM =
sig
  (* Mutable streaming 7z archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable single-pass sequential 7z reader (decodes each solid block once). *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader`. *)
  type stream_summary = {
    entriesRead : int,
    foldersDecoded : int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming 7z writer targeting `sink`.

     Writes a placeholder 32-byte `SignatureHeader` on seekable sinks and
     backpatches it with the final footer header offset/size/CRCs in
     `finishWriter`. *)
  val newWriter : SevenZip.write_options -> ByteSink.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming 7z writer. *)
  val writeToFile : SevenZip.write_options -> string -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the 7z bytes.

     Example: `let val (w, done) = writeToBytes SevenZip.defaultWriteOptions in addEntry w (SevenZip.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; SevenZip.entryCount (SevenZip.openBytes (done ())) end = 1` *)
  val writeToBytes : SevenZip.write_options -> writer * (unit -> Word8Vector.vector)

  (* `writeToOutstream opts out` returns a streaming 7z writer targeting `out`. *)
  val writeToOutstream : SevenZip.write_options -> BinIO.outstream -> writer

  (* `addEntry w (hdr, data)` writes one whole entry to `w` (grouping into solid folders per `#solid opts`). *)
  val addEntry : writer -> SevenZip.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes a directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a POSIX `S_IFLNK` symlink entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addAntiItem w name` writes a 7z `kAnti` deletion marker entry. *)
  val addAntiItem : writer -> string -> unit

  (* `beginEntry w hdr` begins streaming uncompressed chunks of a new entry into `w`. *)
  val beginEntry : writer -> SevenZip.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream and records its CRC-32 and size. *)
  val endEntry : entry_writer -> unit

  (* `flushSolidFolder w` closes any currently open solid folder so subsequent entries start a fresh folder. *)
  val flushSolidFolder : writer -> unit

  (* `copyRawFolder w {archive, folderIndex, entries}` copies a folder's raw packed bytes from `archive` with zero recompression.

     Attaches updated `entry_header` metadata for each member of that folder. *)
  val copyRawFolder :
    writer -> {
      archive : SevenZip.archive,
      folderIndex : int,
      entries : (SevenZip.entry * SevenZip.entry_header) list
    } -> unit

  (* `finishWriter w` closes any open folder, emits the footer header, backpatches `SignatureHeader`, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Single-Pass Solid Sequential Pull Reader ---- *)

  (* `newReader arch` creates a sequential pull reader over `arch` that decodes each solid block at most once. *)
  val newReader : SevenZip.archive -> reader

  (* `readFromBytes opts data` opens `data` and wraps it as a sequential pull reader. *)
  val readFromBytes : SevenZip.read_options -> Word8Vector.vector -> reader

  (* `readFromFile opts path` opens the 7z file at `path` and wraps it as a sequential pull reader. *)
  val readFromFile : SevenZip.read_options -> string -> reader

  (* `readFromSource opts src` opens `src` and wraps it as a sequential pull reader. *)
  val readFromSource : SevenZip.read_options -> ByteSource.source -> reader

  (* `readFromInstream opts ins` reads all bytes from `ins` and wraps them as a sequential pull reader. *)
  val readFromInstream : SevenZip.read_options -> BinIO.instream -> reader

  (* `nextEntry r` advances to the next entry in folder-sequential order, returning `NONE` at EOF. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the `SevenZip.entry` metadata of `se`. *)
  val entryInfo : stream_entry -> SevenZip.entry

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (verifying CRC-32 at EOF). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread bytes of `se` (advancing cleanly inside a solid block). *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` finishes and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
