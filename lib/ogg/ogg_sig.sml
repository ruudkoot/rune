(* IETF RFC 3533 Ogg page/packet framing (`OggS`) and shared Vorbis Comment
   UTF-8 metadata codec over `lib/binary`, `lib/unicode`, and `lib/checksum`.

   Shared identically by `lib/flac` (native `VORBIS_COMMENT` and RFC 9639
   section 10 Ogg FLAC) and future Ogg audio codecs.

   Area: Audio and MIDI

   See also: `CHECKSUM`, `BINARY`, `UTF8` *)
signature OGG =
sig
  (* ---- Types ---- *)

  (* One RFC 3533 Ogg page (`OggS`). *)
  type page = {
    continued : bool,            (* Header flag `0x01`: packet continues from previous page. *)
    bos : bool,                  (* Header flag `0x02`: Beginning Of Stream. *)
    eos : bool,                  (* Header flag `0x04`: End Of Stream. *)
    granulePos : IntInf.int,     (* Signed 64-bit codec granule position (`~1` = none). *)
    serial : Word32.word,        (* 32-bit logical bitstream serial number. *)
    pageSeq : Word32.word,       (* 32-bit monotonic page sequence number. *)
    segments : Word8Vector.vector list (* Laced segment payloads (`0..255` bytes each). *)
  }

  (* Complete logical Ogg packet reassembled across one or more segments/pages. *)
  type packet = {
    serial : Word32.word,        (* Logical bitstream serial number. *)
    granulePos : IntInf.int,     (* Granule position of the completing page (`~1` for earlier packets on a multi-packet page). *)
    bos : bool,                  (* True if packet began on a BOS page. *)
    eos : bool,                  (* True if packet ended on an EOS page. *)
    data : Word8Vector.vector    (* Reassembled packet bytes. *)
  }

  (* Shared Xiph Vorbis Comment UTF-8 metadata block (little-endian framing). *)
  type vorbis_comment = {
    vendor : string,                  (* UTF-8 vendor string (e.g. `"Rune lib/flac"`). *)
    comments : (string * string) list (* Ordered `(FIELD_NAME, value)` pairs. *)
  }

  (* Resource limits enforced while parsing Ogg streams. *)
  type limits = {
    verifyCrc : bool,      (* Validate Ogg CRC-32 (`0x04C11DB7`) on every page. *)
    maxPages : int,        (* Maximum number of pages accepted. *)
    maxPacketBytes : int   (* Maximum assembled size of any single packet. *)
  }

  (* Diagnostic categories carried by `OggError`. *)
  datatype error_code =
      InvalidCapture   (* Missing `"OggS"` capture pattern or unsupported version. *)
    | BadCrc           (* Ogg CRC-32 page checksum mismatch. *)
    | TruncatedData    (* Stream ended mid-page or mid-comment. *)
    | InvalidComment   (* Malformed Vorbis Comment block or invalid UTF-8. *)
    | LimitExceeded    (* Page count or packet byte size exceeded `limits`. *)

  (* Raised on malformed Ogg pages, CRC failures, malformed comments, or limit violations. *)
  exception OggError of {code : error_code, offset : int option, message : string}

  (* ---- Defaults ---- *)

  (* Default Ogg parsing limits (CRC verification enabled, 1,048,576 pages, 64 MiB max packet).

     Example: `#verifyCrc defaultLimits` *)
  val defaultLimits : limits

  (* Empty `vorbis_comment` with vendor `"Rune lib/ogg"` and empty comment list. *)
  val emptyComment : vorbis_comment

  (* ---- Ogg Page & Packet Codec (RFC 3533) ---- *)

  (* `isOgg bytes` returns `true` iff `bytes` starts with `"OggS"`.

     Example: `isOgg (Byte.stringToBytes "OggS\000") andalso not (isOgg (Byte.stringToBytes "fLaC"))` *)
  val isOgg : Word8Vector.vector -> bool

  (* `decodePages limits bytes` decodes every Ogg page in `bytes`, checking `"OggS"`, version 0, and CRC-32 when enabled.

     Raises: `OggError` on malformed pages, CRC failure, or limit violations. *)
  val decodePages : limits -> Word8Vector.vector -> page list

  (* `syncPages limits bytes` scans `bytes` for valid RFC 3533 `"OggS"` pages, skipping leading junk and resynchronizing past corrupted bytes or pages.

     Raises: `OggError` (`LimitExceeded`) if the number of recovered pages exceeds `maxPages`. *)
  val syncPages : limits -> Word8Vector.vector -> page list

  (* `encodePage page` serializes one RFC 3533 Ogg page with computed Ogg CRC-32.

     Raises: `OggError` (`LimitExceeded`) if `segments` exceeds 255 entries or any segment exceeds 255 bytes. *)
  val encodePage : page -> Word8Vector.vector

  (* `decodePackets limits bytes` decodes all Ogg pages and reassembles logical packets across segment/page boundaries.

     Raises: `OggError` on malformed pages, CRC failure, or limit violations. *)
  val decodePackets : limits -> Word8Vector.vector -> packet list

  (* `syncPackets limits bytes` recovers valid Ogg pages via capture-pattern resynchronization and reassembles complete logical packets.

     Orphaned continuations and packets broken by dropped pages are discarded.

     Raises: `OggError` (`LimitExceeded`) if page count or packet size exceeds `limits`. *)
  val syncPackets : limits -> Word8Vector.vector -> packet list

  (* `encodePackets {serial, packets}` packs `(granulePos, data)` packets into compliant RFC 3533 Ogg pages with BOS on page 0 and EOS on the final page.

     Example: `let val raw = encodePackets {serial = 0w1, packets = [(IntInf.fromInt 0, Byte.stringToBytes "hdr"), (IntInf.fromInt 100, Byte.stringToBytes "body")]} val pkts = decodePackets defaultLimits raw in length pkts = 2 andalso Byte.bytesToString (#data (hd pkts)) = "hdr" end` *)
  val encodePackets : {serial : Word32.word, packets : (IntInf.int * Word8Vector.vector) list} -> Word8Vector.vector

  (* ---- Shared Vorbis Comment Codec ---- *)

  (* `parseVorbisComment bytes` decodes a little-endian Vorbis Comment payload (used in FLAC metadata block type 4, Vorbis, and Opus).

     Raises: `OggError` (`InvalidComment` or `TruncatedData`) on malformed lengths. *)
  val parseVorbisComment : Word8Vector.vector -> vorbis_comment

  (* `encodeVorbisComment vc` serializes `vc` into canonical little-endian Vorbis Comment bytes.

     Raises: `OggError` (`InvalidComment`) if the vendor or any tag value is invalid UTF-8 or a field name violates RFC 9639 (`0x20..0x7D`, excluding `'='`).

     Example: `let val vc = {vendor = "Rune", comments = [("TITLE", "Aria"), ("ARTIST", "Bach")]} in parseVorbisComment (encodeVorbisComment vc) = vc end` *)
  val encodeVorbisComment : vorbis_comment -> Word8Vector.vector

  (* `findTag (name, vc)` performs ASCII case-insensitive lookup of the first tag matching `name`.

     Example: `findTag ("title", {vendor = "v", comments = [("TITLE", "Nocturne")]}) = SOME "Nocturne"` *)
  val findTag : string * vorbis_comment -> string option

  (* `findAllTags (name, vc)` returns all tag values matching `name` (ASCII case-insensitive) in order. *)
  val findAllTags : string * vorbis_comment -> string list

  (* `setTag (name, value, vc)` replaces all tags matching `name` (case-insensitive) with a single `(name, value)` entry. *)
  val setTag : string * string * vorbis_comment -> vorbis_comment

  (* `removeTag (name, vc)` removes all tags matching `name` (ASCII case-insensitive). *)
  val removeTag : string * vorbis_comment -> vorbis_comment
end
