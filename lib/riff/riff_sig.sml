(* Microsoft RIFF, RIFX, and EBU Tech 3306 RF64 (`ds64`) container codec.

   Provides zero-copy scanning, strict/lenient parsing and encoding, recursive
   `LIST` container helpers, and `LIST/INFO` metadata over `lib/binary` and
   `lib/encoding`.

   Shared identically by `lib/wav` (`WAVE`) and `lib/midi` (`MidiRiff` `RMID`).

   Area: Audio and MIDI

   See also: `BINARY`, `BYTE_BUF`, `ENCODING` *)
signature RIFF =
sig
  (* ---- Types ---- *)

  (* Top-level RIFF container flavor and byte order. *)
  datatype container_kind =
      Riff32  (* Standard 32-bit little-endian `RIFF` container. *)
    | Rifx32  (* 32-bit big-endian `RIFX` container. *)
    | Rf64    (* EBU Tech 3306 64-bit little-endian `RF64` / `BW64` container. *)

  (* Parsing strictness for malformed chunk lengths or missing alignment pad bytes. *)
  datatype parse_mode =
      Strict   (* Reject truncated chunks, missing 2-byte pad bytes, or overflowing declared sizes. *)
    | Lenient  (* Tolerate missing final pad bytes and clamp truncated EOF chunks cleanly. *)

  (* Pre-allocation resource bounds enforced while scanning or parsing RIFF streams. *)
  type limits = {
    mode : parse_mode,  (* Strict or lenient chunk framing policy. *)
    maxFileBytes : int, (* Maximum accepted input byte length. *)
    maxChunkBytes : int,(* Maximum payload length of a single materialized chunk. *)
    maxChunks : int,    (* Maximum number of top-level or nested chunks accepted. *)
    maxDepth : int      (* Maximum `LIST` nesting depth accepted. *)
  }

  (* Zero-copy view of one RIFF chunk inside a backing byte vector. *)
  type chunk_view = {
    fourcc : string,      (* 4-character ASCII FourCC chunk tag. *)
    offset : int,         (* Byte offset of chunk payload inside the input vector. *)
    length : int,         (* Available payload byte length inside the input vector. *)
    size64 : IntInf.int   (* Effective 64-bit declared chunk size (applying `ds64` overrides). *)
  }

  (* Materialized RIFF chunk with its 4-byte ASCII tag and raw payload bytes. *)
  type raw_chunk = {
    fourcc : string,             (* 4-character ASCII FourCC chunk tag. *)
    data : Word8Vector.vector    (* Raw chunk payload bytes (excluding 8-byte header and pad byte). *)
  }

  (* EBU Tech 3306 `ds64` 64-bit chunk size override table for `RF64`/`BW64`. *)
  type ds64 = {
    riffSize : IntInf.int,                (* 64-bit size of the `RF64` container payload. *)
    dataSize : IntInf.int,                (* 64-bit size of the `data` chunk payload. *)
    sampleCount : IntInf.int,             (* 64-bit sample frame count (replaces `fact` in RF64). *)
    table : (string * IntInf.int) list    (* Extra `(fourcc, size64)` overrides for other >4 GiB chunks. *)
  }

  (* Decoded top-level RIFF header metadata returned by `inspectHeader` and `scanChunks`. *)
  type header_info = {
    kind : container_kind,     (* `Riff32`, `Rifx32`, or `Rf64`. *)
    formType : string,         (* 4-byte form type tag (e.g. `"WAVE"`, `"RMID"`, `"AVI "`). *)
    declaredSize : IntInf.int, (* Effective declared container payload size (64-bit for `RF64`). *)
    ds64 : ds64 option         (* Parsed `ds64` chunk when `kind = Rf64`. *)
  }

  (* Complete materialized RIFF document. *)
  type document = {
    kind : container_kind, (* Container flavor (`Riff32`, `Rifx32`, `Rf64`). *)
    formType : string,     (* 4-byte form type tag (e.g. `"WAVE"`, `"RMID"`). *)
    ds64 : ds64 option,    (* Optional `ds64` chunk for `RF64`. *)
    chunks : raw_chunk list (* Ordered top-level sub-chunks (excluding `ds64` header). *)
  }

  (* Canonical RIFF `LIST/INFO` textual metadata fields. *)
  type info = {
    name : string option,         (* `INAM` title / name. *)
    artist : string option,       (* `IART` artist / creator. *)
    product : string option,      (* `IPRD` product / album. *)
    created : string option,      (* `ICRD` creation date. *)
    comment : string option,      (* `ICMT` comment. *)
    genre : string option,        (* `IGNR` genre. *)
    software : string option,     (* `ISFT` creating software. *)
    copyright : string option,    (* `ICOP` copyright notice. *)
    engineer : string option,     (* `IENG` engineer. *)
    technician : string option,   (* `ITCH` technician. *)
    source : string option,       (* `ISRC` source. *)
    subject : string option,      (* `ISBJ` subject. *)
    keywords : string option,     (* `IKEY` keywords. *)
    medium : string option,       (* `IMED` original medium. *)
    track : string option,        (* `ITRK` / `IPRT` track number. *)
    commissioned : string option, (* `ICMS` commissioner. *)
    extra : (string * string) list (* Unrecognized `(fourcc, text)` INFO items in order. *)
  }

  (* Structured diagnostic categories carried by `RiffError`. *)
  datatype error_code =
      InvalidHeader  (* Missing or unrecognized `RIFF`/`RIFX`/`RF64`/`BW64` header. *)
    | InvalidChunk   (* Malformed chunk framing, `LIST` header, or odd-size pad byte violation. *)
    | InvalidDs64    (* Missing or malformed `ds64` chunk in an `RF64` stream. *)
    | InvalidFourcc  (* FourCC string is not exactly 4 bytes. *)
    | TruncatedData  (* Input ended before declared header or chunk bytes completed. *)
    | LimitExceeded  (* Input exceeded `maxFileBytes`, `maxChunkBytes`, `maxChunks`, or `maxDepth`. *)

  (* Raised on malformed RIFF/RF64 input, invalid FourCCs, or security limit violations. *)
  exception RiffError of {code : error_code, offset : int option, message : string}

  (* ---- Defaults ---- *)

  (* Default lenient pre-allocation limits (256 MiB file/chunk, 4096 chunks, depth 16).

     Example: `#mode defaultLimits = Lenient andalso #maxChunks defaultLimits = 4096` *)
  val defaultLimits : limits

  (* Strict pre-allocation limits rejecting truncation and missing 2-byte pad bytes.

     Example: `#mode strictLimits = Strict` *)
  val strictLimits : limits

  (* Empty `info` metadata record with all fields set to `NONE` and empty `extra`.

     Example: `not (Option.isSome (#name emptyInfo)) andalso null (#extra emptyInfo)` *)
  val emptyInfo : info

  (* `byteOrder kind` returns `Binary.BigEndian` for `Rifx32` and `Binary.LittleEndian` otherwise.

     Example: `byteOrder Riff32 = Binary.LittleEndian andalso byteOrder Rifx32 = Binary.BigEndian` *)
  val byteOrder : container_kind -> Binary.order

  (* ---- Header Inspection, Zero-Copy Scanning & Materialized Parsing ---- *)

  (* `inspectHeader bytes` validates the RIFF/RIFX/RF64 12-byte header (and `ds64` if `RF64`) in O(1).

     Raises: `RiffError` on invalid signature, truncation, or malformed `ds64`.

     Example: `let val raw = encode {kind = Riff32, formType = "WAVE", ds64 = NONE, chunks = []} val h = inspectHeader raw in #kind h = Riff32 andalso #formType h = "WAVE" end` *)
  val inspectHeader : Word8Vector.vector -> header_info

  (* `scanChunks limits bytes` validates the container header and returns zero-copy `chunk_view` descriptors for every top-level chunk.

     Applies `ds64` 64-bit size overrides automatically when `kind = Rf64` without copying chunk payloads.

     Raises: `RiffError` on malformed framing or limit violations. *)
  val scanChunks : limits -> Word8Vector.vector -> header_info * chunk_view list

  (* `parse limits bytes` parses a RIFF/RIFX/RF64 buffer into a materialized `document`.

     Raises: `RiffError` on malformed framing or limit violations. *)
  val parse : limits -> Word8Vector.vector -> document

  (* ---- Encoding & Chunk Framing ---- *)

  (* `pushChunk ord (buf, chunk)` appends one FourCC + 32-bit length + payload + optional 2-byte pad byte to `buf`.

     Raises: `RiffError` (`InvalidFourcc`) if `String.size (#fourcc chunk) <> 4`. *)
  val pushChunk : Binary.order -> ByteBuf.t * raw_chunk -> unit

  (* `encodeChunk ord chunk` encodes one standalone RIFF chunk with its 8-byte header and alignment pad byte. *)
  val encodeChunk : Binary.order -> raw_chunk -> Word8Vector.vector

  (* `encode doc` serializes `doc` into a compliant `RIFF`, `RIFX`, or `RF64` byte vector.

     Automatically emits the `ds64` chunk first when `kind = Rf64`.

     Raises: `RiffError` (`InvalidFourcc`) if `formType` or any chunk tag is not 4 bytes.

     Example: `let val b = encode {kind = Riff32, formType = "TEST", ds64 = NONE, chunks = [{fourcc = "data", data = Byte.stringToBytes "abc"}]} val d = parse strictLimits b in #formType d = "TEST" andalso length (#chunks d) = 1 end` *)
  val encode : document -> Word8Vector.vector

  (* ---- EBU Tech 3306 ds64 Helpers ---- *)

  (* `parseDs64 payload` decodes a `ds64` chunk payload (`>= 28` bytes).

     Raises: `RiffError` (`InvalidDs64`) on truncation or invalid table length. *)
  val parseDs64 : Word8Vector.vector -> ds64

  (* `encodeDs64 d` encodes a `ds64` record as a `{fourcc = "ds64", data}` chunk. *)
  val encodeDs64 : ds64 -> raw_chunk

  (* ---- LIST & LIST/INFO Metadata Helpers ---- *)

  (* `parseListChunks limits ord listPayload` decodes a `LIST` chunk payload into `(listType, subChunks)`. *)
  val parseListChunks : limits -> Binary.order -> Word8Vector.vector -> string * raw_chunk list

  (* `encodeListChunk ord (listType, subChunks)` builds a `LIST` chunk wrapping `listType` and `subChunks`. *)
  val encodeListChunk : Binary.order -> string * raw_chunk list -> raw_chunk

  (* `parseInfo listPayload` decodes a `LIST/INFO` payload (starting with `"INFO"`) into `info` using `lib/encoding`. *)
  val parseInfo : Word8Vector.vector -> info

  (* `encodeInfo info` encodes non-empty `info` fields as `SOME {fourcc = "LIST", ...}`, or `NONE` if all fields are empty.

     Example: `let val i = {name = SOME "Song", artist = SOME "Rune", product = NONE, created = NONE, comment = NONE, genre = NONE, software = NONE, copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []} val c = Option.valOf (encodeInfo i) val i2 = parseInfo (#data c) in #name i2 = SOME "Song" andalso #artist i2 = SOME "Rune" end` *)
  val encodeInfo : info -> raw_chunk option

  (* ---- Surgical Chunk Helpers ---- *)

  (* `findChunk (tag, chunks)` returns the first chunk matching `tag`, if any. *)
  val findChunk : string * raw_chunk list -> raw_chunk option

  (* `findChunks (tag, chunks)` returns all chunks matching `tag` in stream order. *)
  val findChunks : string * raw_chunk list -> raw_chunk list

  (* `replaceChunk (chunk, chunks)` replaces the first chunk with matching `fourcc`, or appends `chunk` if absent. *)
  val replaceChunk : raw_chunk * raw_chunk list -> raw_chunk list

  (* `removeChunks (tag, chunks)` removes every chunk whose `fourcc` equals `tag`. *)
  val removeChunks : string * raw_chunk list -> raw_chunk list

  (* `appendChunk (chunk, chunks)` appends `chunk` to the end of `chunks`. *)
  val appendChunk : raw_chunk * raw_chunk list -> raw_chunk list
end
