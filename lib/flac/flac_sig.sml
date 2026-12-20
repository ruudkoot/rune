(* IETF RFC 9639 Free Lossless Audio Codec (FLAC) and RFC 9639 section 10 Ogg
   FLAC reader, O(1) header inspector, compression-level 0..8 lossless encoder,
   complete metadata codec, and surgical metadata updater over `lib/audio`,
   `lib/ogg`, `lib/compress`, and `lib/digest`.

   Area: Audio and MIDI

   See also: `AUDIO`, `OGG`, `FLAC_STREAM`, `MD5` *)
signature FLAC =
sig
  (* ---- Types ---- *)

  (* Container wrapper carrying the FLAC stream. *)
  datatype container =
      NativeFlac  (* Native `.flac` stream beginning with `"fLaC"`. *)
    | OggFlac     (* RFC 9639 section 10 `.oga`/`.ogg` stream wrapped in RFC 3533 Ogg pages. *)

  (* Parsing strictness for CRC-8/CRC-16/MD5 and non-standard prefixes. *)
  datatype parse_mode =
      Strict   (* Reject CRC-8, CRC-16, MD5 mismatches, negative LPC shifts, and ID3 prefixes. *)
    | Lenient  (* Tolerate leading ID3v2 tags, non-fatal CRC issues, or trailing truncation. *)

  (* RFC 9639 section 8.2 `STREAMINFO` block (metadata type 0). *)
  type stream_info = {
    minBlockSize : int,
    maxBlockSize : int,
    minFrameSize : int,
    maxFrameSize : int,
    sampleRate : int,
    channels : int,
    bitsPerSample : int,
    totalSamples : IntInf.int,
    md5 : Word8Vector.vector
  }

  (* One entry in a `SEEKTABLE` metadata block (type 3). *)
  type seek_point = {
    sampleNumber : IntInf.int,
    streamOffset : IntInf.int,
    frameSamples : int
  }

  (* One `APPLICATION` metadata block (type 2, 4-byte ID + payload). *)
  type application_block = {
    id : string,
    data : Word8Vector.vector
  }

  (* One index point inside a `CUESHEET` track. *)
  type cuesheet_index = {
    offset : IntInf.int,
    number : int
  }

  (* One track inside a `CUESHEET` metadata block (type 5). *)
  type cuesheet_track = {
    offset : IntInf.int,
    number : int,
    isrc : string,
    isAudio : bool,
    preEmphasis : bool,
    indices : cuesheet_index list
  }

  (* RFC 9639 section 8.7 `CUESHEET` metadata block (type 5). *)
  type cuesheet = {
    mediaCatalogNumber : string,
    leadInSamples : IntInf.int,
    isCompactDisc : bool,
    tracks : cuesheet_track list
  }

  (* RFC 9639 section 8.8 `PICTURE` cover-art metadata block (type 6). *)
  type picture = {
    pictureType : int,
    mimeType : string,
    description : string,
    width : int,
    height : int,
    colorDepth : int,
    indexedColors : int,
    data : Word8Vector.vector
  }

  (* Preserved unrecognized metadata block. *)
  type raw_block = {
    blockType : int,
    data : Word8Vector.vector
  }

  (* Complete collection of FLAC metadata blocks (excluding mandatory `STREAMINFO`). *)
  type metadata = {
    vorbisComment : Ogg.vorbis_comment option,
    seekTable : seek_point list,
    pictures : picture list,
    cuesheet : cuesheet option,
    applications : application_block list,
    paddingBytes : int,
    rawBlocks : raw_block list
  }

  (* Decoded header information returned in O(1) by `inspectHeader` and carried on `document`. *)
  type header_info = {
    container : container,
    streamInfo : stream_info,
    channelLayout : Audio.channel_layout,
    audioOffset : int
  }

  (* Complete decoded FLAC document combining header, lossless audio clip, and all metadata. *)
  type document = {
    header : header_info,
    audio : Audio.t,
    metadata : metadata
  }

  (* Pre-allocation resource bounds enforced against untrusted FLAC / Ogg FLAC inputs. *)
  type limits = {
    mode : parse_mode,
    verifyMd5 : bool,
    maxChannels : int,
    maxSampleRate : int,
    maxBlockSize : int,
    maxTotalSamples : int,
    maxDataBytes : int,
    maxMetadataBytes : int,
    maxMetadataBlocks : int
  }

  (* Complete encoder configuration for `encodeWith` and `encodeFileWith`. *)
  type encode_options = {
    container : container,        (* `NativeFlac` or `OggFlac`. *)
    level : int,                  (* Compression level `0..8` (`5` default). *)
    blockSize : int option,       (* Optional explicit blocksize (`16..65535`); `NONE` uses level preset. *)
    bitsPerSample : int option,   (* Optional explicit bit depth (`4..32`); `NONE` matches `Audio.sampleFormat`. *)
    emitSeekTable : bool,         (* Emit a `SEEKTABLE` block indexing encoded frames. *)
    verify : bool,                (* Self-verify decoded MD5 matches input samples (`flac --verify`). *)
    metadata : metadata           (* Metadata blocks to embed. *)
  }

  (* Structured diagnostic categories carried by `FlacError`. *)
  datatype error_code =
      InvalidSignature    (* Missing `"fLaC"` or Ogg FLAC header. *)
    | InvalidMetadata     (* Missing/malformed `STREAMINFO` or metadata block. *)
    | InvalidFrame        (* Malformed frame header, subframe, predictor, or residual. *)
    | BadCrc              (* Frame header CRC-8, footer CRC-16, or Ogg CRC-32 mismatch. *)
    | BadMd5              (* Decoded PCM MD5 digest disagreed with `STREAMINFO.md5`. *)
    | UnsupportedFormat   (* Unsupported channel count, sample rate, or bit depth. *)
    | TruncatedData       (* Input stream ended prematurely. *)
    | LimitExceeded       (* Stream exceeded `limits`. *)

  (* Raised on malformed FLAC/Ogg FLAC input, CRC/MD5 failures, or security limit violations. *)
  exception FlacError of {code : error_code, offset : int option, message : string}

  (* ---- Defaults ---- *)

  (* Default lenient limits (MD5 verified, 8 ch, 655350 Hz, 65535 blocksize, 134M samples, 256 MiB data, 16 MiB metadata).

     Example: `#verifyMd5 defaultLimits andalso #maxChannels defaultLimits = 8` *)
  val defaultLimits : limits

  (* Strict limits enforcing CRC-8, CRC-16, MD5, and RFC 9639 structural rules.

     Example: `#mode strictLimits = Strict andalso #verifyMd5 strictLimits` *)
  val strictLimits : limits

  (* Empty metadata record with no comments, pictures, cuesheet, seekpoints, or padding. *)
  val defaultMetadata : metadata

  (* Default encoder options (`NativeFlac`, level `5`, auto blocksize & bit depth, seektable off, verify off). *)
  val defaultEncodeOptions : encode_options

  (* ---- Non-Decoding Header Inspection & Decoding ---- *)

  (* `inspectHeader bytes` parses `STREAMINFO` and metadata headers in O(1) without decoding audio frames.

     Auto-detects both Native FLAC (`"fLaC"`) and Ogg FLAC (`"OggS"`).

     Example: `let val a = Audio.silence {frames = 64, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved} val h = inspectHeader (encode a) in #sampleRate (#streamInfo h) = 48000 andalso #channels (#streamInfo h) = 2 end` *)
  val inspectHeader : Word8Vector.vector -> header_info

  (* `decode bytes` decodes a Native or Ogg FLAC byte vector into `Audio.t` using `defaultLimits`. *)
  val decode : Word8Vector.vector -> Audio.t

  (* `decodeWithLimits limits bytes` decodes a Native or Ogg FLAC byte vector enforcing `limits`. *)
  val decodeWithLimits : limits -> Word8Vector.vector -> Audio.t

  (* `decodeDocument bytes` decodes header, audio, and all metadata blocks using `defaultLimits`. *)
  val decodeDocument : Word8Vector.vector -> document

  (* `decodeDocumentWithLimits limits bytes` decodes a full FLAC/Ogg FLAC document enforcing `limits`. *)
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document

  (* `decodeFile path` reads and decodes a `.flac` or `.oga` file from disk using `defaultLimits`. *)
  val decodeFile : string -> Audio.t

  (* `decodeFileWithLimits limits path` reads and decodes a `.flac` or `.oga` file enforcing `limits` and bounded file I/O. *)
  val decodeFileWithLimits : limits -> string -> Audio.t

  (* `decodeDocumentFile path` reads and decodes a full `.flac` or `.oga` document from disk. *)
  val decodeDocumentFile : string -> document

  (* `decodeDocumentFileWithLimits limits path` reads and decodes a full `.flac` or `.oga` document enforcing `limits` and bounded file I/O. *)
  val decodeDocumentFileWithLimits : limits -> string -> document

  (* ---- Encoding & Surgical Metadata Update ---- *)

  (* `encode audio` encodes `audio` as a lossless Native FLAC stream at compression level `5`.

     Example: `let val a = Audio.tabulate {frames = 32, sampleRate = 48000, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved} (fn (i, _) => Real.fromInt i / 64.0) in Audio.toCompactBytes (decode (encode a)) = Audio.toCompactBytes a end` *)
  val encode : Audio.t -> Word8Vector.vector

  (* `encodeWith opts audio` encodes `audio` with explicit container, compression level, blocksize, bit depth, seektable, verification, and metadata. *)
  val encodeWith : encode_options -> Audio.t -> Word8Vector.vector

  (* `encodeFile path audio` writes `encode audio` directly to `path`. *)
  val encodeFile : string -> Audio.t -> unit

  (* `encodeFileWith opts path audio` writes `encodeWith opts audio` directly to `path`. *)
  val encodeFileWith : encode_options -> string -> Audio.t -> unit

  (* `writeFile path audio` writes `encode audio` directly to `path`. *)
  val writeFile : string -> Audio.t -> unit

  (* `writeFileWith opts path audio` writes `encodeWith opts audio` directly to `path`. *)
  val writeFileWith : encode_options -> string -> Audio.t -> unit

  (* `writeAtomic path audio` crash-atomically writes `encode audio` to `path`. *)
  val writeAtomic : string -> Audio.t -> unit

  (* `writeAtomicWith opts path audio` crash-atomically writes `encodeWith opts audio` to `path`. *)
  val writeAtomicWith : encode_options -> string -> Audio.t -> unit

  (* `updateMetadata {bytes, metadata}` rewrites metadata blocks in a Native FLAC buffer.

     Preserves `STREAMINFO` and every encoded audio frame byte-for-byte without
     re-encoding audio samples. *)
  val updateMetadata : {bytes : Word8Vector.vector, metadata : metadata} -> Word8Vector.vector

  (* `updateMetadataWith f bytes` transforms existing Native FLAC metadata in `bytes` via `f` while preserving audio frames. *)
  val updateMetadataWith : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector

  (* `updateMetadataFile f path` rewrites metadata in the Native FLAC file at `path` via `f`. *)
  val updateMetadataFile : (metadata -> metadata) -> string -> unit

  (* `updateMetadataAtomic f path` crash-atomically updates metadata in the Native FLAC file at `path` via `f`. *)
  val updateMetadataAtomic : (metadata -> metadata) -> string -> unit

  (* `computePcmMd5 {bitsPerSample} audio` computes the normative RFC 9639 16-byte MD5 signature of `audio`. *)
  val computePcmMd5 : {bitsPerSample : int} -> Audio.t -> Word8Vector.vector
end
