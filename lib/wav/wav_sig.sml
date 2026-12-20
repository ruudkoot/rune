(* Microsoft RIFF WAVE, WAVEFORMATEXTENSIBLE, EBU Tech 3306 RF64, and EBU Tech
   3285 Broadcast Wave (BWF) reader, O(1) header inspector, writer, metadata
   codec, and surgical metadata updater over `lib/riff` and `lib/audio`.

   Counterpart to `PNG`. Supports linear PCM (8/12/16/20/24/32-bit), IEEE-754
   float (32/64-bit), ITU-T G.711 A-Law and u-Law, IMA/DVI ADPCM (mono and
   multi-channel), Microsoft ADPCM (mono and stereo), `fact`, `LIST/INFO`,
   `bext` v0/v1/v2, `cue `+`LIST/adtl`, `smpl`, `inst`, `PEAK`, `iXML`, `aXML`,
   `_PMX` (XMP), `id3 `, and preserved unknown chunks.

   Area: Audio and MIDI

   See also: `AUDIO`, `RIFF`, `WAV_STREAM` *)
signature WAV =
sig
  (* ---- Types ---- *)

  (* Top-level WAV container format. *)
  datatype container =
      RiffWave  (* Standard 32-bit RIFF `WAVE` container (`<= 4 GiB`). *)
    | Rf64Wave  (* EBU Tech 3306 64-bit `RF64`/`BW64` container with `ds64`. *)

  (* Audio sample encoding carried by the WAV `fmt ` chunk. *)
  datatype encoding =
      Pcm        (* `0x0001` Linear PCM (`U8`, `S16`, `S24`, `S24In32`, `S32`, or non-byte valid bits). *)
    | IeeeFloat  (* `0x0003` IEEE-754 floating-point (`F32`, `F64`). *)
    | ALaw       (* `0x0006` ITU-T G.711 8-bit A-Law logarithmic companding. *)
    | MuLaw      (* `0x0007` ITU-T G.711 8-bit u-Law logarithmic companding. *)
    | ImaAdpcm   (* `0x0011` IMA / DVI 4-bit ADPCM block compression. *)
    | MsAdpcm    (* `0x0002` Microsoft 4-bit adaptive predictor ADPCM block compression. *)

  (* Parsing strictness policy for malformed chunks or truncated data. *)
  datatype parse_mode =
      Strict   (* Reject truncated `data`, missing pad bytes, or `fmt `/`fact` inconsistencies. *)
    | Lenient  (* Tolerate truncated final chunks, missing trailing pad bytes, or `0xFFFFFFFF` sizes. *)

  (* EBU Tech 3285 Broadcast Wave Format (`bext` v0/v1/v2) metadata record. *)
  type bext = {
    description : string,              (* Up to 256-byte ASCII sound description. *)
    originator : string,               (* Up to 32-byte ASCII originator name. *)
    originatorReference : string,      (* Up to 32-byte ASCII unique reference. *)
    originationDate : string,          (* `YYYY-MM-DD` creation date. *)
    originationTime : string,          (* `HH:MM:SS` creation time. *)
    timeReference : IntInf.int,        (* 64-bit sample offset since midnight. *)
    version : int,                     (* BWF version (`0`, `1`, or `2`). *)
    umid : Word8Vector.vector,         (* 64-byte SMPTE 330M UMID (v1+). *)
    loudnessValue : int option,        (* Integrated loudness in 0.01 LUFS (v2). *)
    loudnessRange : int option,        (* Loudness range in 0.01 LU (v2). *)
    maxTruePeakLevel : int option,     (* Maximum true peak in 0.01 dBTP (v2). *)
    maxMomentaryLoudness : int option, (* Maximum momentary loudness in 0.01 LUFS (v2). *)
    maxShortTermLoudness : int option, (* Maximum short-term loudness in 0.01 LUFS (v2). *)
    codingHistory : string             (* Free-form ASCII coding history text. *)
  }

  (* Cue marker / region point combining `cue ` and `LIST/adtl` (`labl`, `note`, `ltxt`). *)
  type cue_point = {
    id : int,
    position : int,
    dataChunkId : string,
    chunkStart : int,
    blockStart : int,
    sampleOffset : int,
    label : string option,
    note : string option,
    sampleLength : int option
  }

  (* Loop playback direction inside a `smpl` sampler chunk. *)
  datatype loop_type = LoopForward | LoopAlternating | LoopBackward | LoopOther of int

  (* One loop region inside a `smpl` sampler chunk. *)
  type sampler_loop = {
    id : int,
    loopType : loop_type,
    startFrame : int,
    endFrame : int,
    fraction : int,
    playCount : int
  }

  (* WAV `smpl` MIDI sampler metadata chunk. *)
  type sampler = {
    manufacturer : int,
    product : int,
    samplePeriodNs : int,
    midiUnityNote : int,
    midiPitchFraction : Word32.word,
    smpteFormat : int,
    smpteOffset : int,
    loops : sampler_loop list
  }

  (* WAV `inst` MIDI instrument zone metadata chunk. *)
  type instrument = {
    unshiftedNote : int,
    fineTuneCents : int,
    gainDb : int,
    lowNote : int,
    highNote : int,
    lowVelocity : int,
    highVelocity : int
  }

  (* Per-channel peak amplitude and frame index inside a `PEAK` chunk. *)
  type peak_entry = {value : real, position : int}

  (* WAV `PEAK` chunk record. *)
  type peak = {
    version : int,
    timestamp : Word32.word,
    channels : peak_entry list
  }

  (* Complete collection of parsed or writable WAV metadata chunks. *)
  type metadata = {
    info : Riff.info option,           (* Optional `LIST/INFO` tags. *)
    bext : bext option,                (* Optional EBU Tech 3285 Broadcast Wave `bext` chunk. *)
    cues : cue_point list,             (* `cue ` + `LIST/adtl` markers and regions. *)
    sampler : sampler option,          (* Optional `smpl` MIDI sampler & loop metadata. *)
    instrument : instrument option,    (* Optional `inst` MIDI instrument zone metadata. *)
    peak : peak option,                (* Optional `PEAK` per-channel peak amplitude chunk. *)
    ixml : string option,              (* Optional `iXML` broadcast XML string. *)
    axml : string option,              (* Optional `aXML` EBU ADM XML string. *)
    xmp : Word8Vector.vector option,   (* Optional `_PMX` Adobe XMP RDF/XML packet bytes. *)
    id3 : Word8Vector.vector option,   (* Optional `id3 ` / `ID3 ` raw tag payload bytes. *)
    rawChunks : Riff.raw_chunk list    (* Preserved unknown chunks in stream order. *)
  }

  (* Decoded WAV header fields returned in O(1) by `inspectHeader` and stored on `document`. *)
  type header_info = {
    container : container,           (* `RiffWave` or `Rf64Wave`. *)
    encoding : encoding,             (* Sample encoding (`Pcm`, `IeeeFloat`, `ALaw`, `MuLaw`, `ImaAdpcm`, `MsAdpcm`). *)
    extensible : bool,               (* True when `fmt ` uses `WAVEFORMATEXTENSIBLE` (`0xFFFE`). *)
    channels : int,                  (* Number of audio channels (`1..65535`). *)
    channelLayout : Audio.channel_layout, (* Resolved speaker layout or `Discrete`. *)
    channelMask : Word32.word,       (* Raw `dwChannelMask` (`0w0` if non-extensible). *)
    sampleRate : int,                (* Sampling frequency in Hz (`> 0`). *)
    bitsPerSample : int,             (* Container bit depth per sample. *)
    validBitsPerSample : int,        (* Valid significant bits per sample (may be `< bitsPerSample` for extensible PCM). *)
    blockAlign : int,                (* Byte alignment of one sample frame or ADPCM block. *)
    byteRate : int,                  (* Nominal stream byte rate (`bytes/sec`). *)
    frameCount : IntInf.int,         (* Total sample frames per channel. *)
    dataBytes : IntInf.int           (* Byte length of the `data` chunk payload. *)
  }

  (* Full decoded WAV document combining header, audio clip, and all metadata. *)
  type document = {
    header : header_info,
    audio : Audio.t,
    metadata : metadata
  }

  (* Pre-allocation resource bounds enforced against untrusted WAV / RF64 inputs. *)
  type limits = {
    mode : parse_mode,
    maxChannels : int,
    maxSampleRate : int,
    maxFrames : int,
    maxDataBytes : int,
    maxMetadataBytes : int,
    maxChunks : int
  }

  (* Complete encoder configuration for `encodeWith` and `encodeFileWith`. *)
  type encode_options = {
    container : container option, (* `NONE` selects `RiffWave` (or `Rf64Wave` if >4 GiB); `SOME` forces container. *)
    encoding : encoding,          (* Target sample encoding (`Pcm`, `IeeeFloat`, `ALaw`, `MuLaw`, `ImaAdpcm`, `MsAdpcm`). *)
    extensible : bool option,     (* `NONE` auto-selects `WAVEFORMATEXTENSIBLE` for >2ch, `S24In32`, or custom speakers. *)
    blockAlign : int option,      (* Optional explicit block alignment in bytes for ADPCM encoders. *)
    emitPeak : bool,              (* When true, computes and emits a `PEAK` chunk automatically. *)
    metadata : metadata           (* Metadata chunks to embed in the WAV file. *)
  }

  (* Structured diagnostic categories carried by `WavError`. *)
  datatype error_code =
      InvalidHeader       (* Not a valid `RIFF`/`RF64` `WAVE` file. *)
    | MissingFmt          (* Missing required `fmt ` chunk. *)
    | MissingData         (* Missing required `data` chunk. *)
    | InvalidFmt          (* Malformed `fmt ` fields (zero channels, rate, blockAlign, invalid bit depth). *)
    | UnsupportedEncoding (* Unrecognized or unsupported `wFormatTag` / `SubFormat` GUID. *)
    | InvalidChunk        (* Malformed RIFF/RF64/`fact`/ADPCM/metadata chunk structure. *)
    | TruncatedData       (* Input stream ended prematurely before declared bytes completed. *)
    | LimitExceeded       (* Channels, sample rate, frames, data bytes, or metadata exceeded `limits`. *)

  (* Raised on malformed WAV/RF64 input, unsupported codecs, or security limit violations. *)
  exception WavError of {code : error_code, offset : int option, message : string}

  (* ---- Defaults ---- *)

  (* Default lenient limits (64 channels, 768 kHz, 134M frames, 256 MiB data, 16 MiB metadata, 4096 chunks).

     Example: `#mode defaultLimits = Lenient andalso #maxChannels defaultLimits = 64` *)
  val defaultLimits : limits

  (* Strict limits rejecting truncated `data`, missing alignment pad bytes, and invalid `fact` counts.

     Example: `#mode strictLimits = Strict` *)
  val strictLimits : limits

  (* Empty metadata record with all optional fields `NONE` and empty cue/raw chunk lists.

     Example: `null (#cues defaultMetadata) andalso null (#rawChunks defaultMetadata)` *)
  val defaultMetadata : metadata

  (* Default encoding options (auto RIFF/RF64, `Pcm` or `IeeeFloat` matching `Audio.sampleFormat`, auto extensible, empty metadata). *)
  val defaultEncodeOptions : encode_options

  (* ---- Non-Decoding Inspection & Decoding ---- *)

  (* `inspectHeader bytes` validates the RIFF/RF64 header, `fmt `, `fact`, and `data` bounds in O(1) without decoding samples.

     Raises: `WavError` on invalid WAV structure or unsupported format tag.

     Example: `let val a = Audio.silence {frames = 10, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved} val h = inspectHeader (encode a) in #sampleRate h = 48000 andalso #channels h = 2 andalso #frameCount h = IntInf.fromInt 10 end` *)
  val inspectHeader : Word8Vector.vector -> header_info

  (* `decode bytes` decodes a WAV/RF64 byte vector into `Audio.t` using `defaultLimits`.

     Raises: `WavError` on malformed input or limit violations. *)
  val decode : Word8Vector.vector -> Audio.t

  (* `decodeWithLimits limits bytes` decodes a WAV/RF64 byte vector enforcing `limits` before allocating sample buffers. *)
  val decodeWithLimits : limits -> Word8Vector.vector -> Audio.t

  (* `decodeDocument bytes` decodes header, audio, and all metadata chunks using `defaultLimits`. *)
  val decodeDocument : Word8Vector.vector -> document

  (* `decodeDocumentWithLimits limits bytes` decodes a full WAV/RF64 document enforcing `limits`. *)
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document

  (* `decodeFile path` reads and decodes a WAV/RF64 file from disk using `defaultLimits`. *)
  val decodeFile : string -> Audio.t

  (* `decodeFileWithLimits limits path` reads and decodes a WAV/RF64 file enforcing `limits` and bounded file I/O. *)
  val decodeFileWithLimits : limits -> string -> Audio.t

  (* `decodeDocumentFile path` reads and decodes a full WAV/RF64 document from disk using `defaultLimits`. *)
  val decodeDocumentFile : string -> document

  (* `decodeDocumentFileWithLimits limits path` reads and decodes a full WAV/RF64 document enforcing `limits` and bounded file I/O. *)
  val decodeDocumentFileWithLimits : limits -> string -> document

  (* ---- Encoding & Surgical Metadata Update ---- *)

  (* `encode audio` encodes `audio` to a WAV byte vector matching `Audio.sampleFormat audio` (`Pcm` or `IeeeFloat`).

     Example: `let val a = Audio.silence {frames = 4, sampleRate = 44100, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved} val b = decode (encode a) in Audio.frameCount b = 4 andalso Audio.sampleRate b = 44100 end` *)
  val encode : Audio.t -> Word8Vector.vector

  (* `encodeWith opts audio` encodes `audio` with explicit container, encoding, extensible flag, ADPCM block alignment, peak emission, and metadata. *)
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

  (* `updateMetadata {bytes, metadata}` rewrites metadata chunks in a WAV/RF64 buffer.

     Preserves the `fmt ` and raw `data` chunks byte-for-byte without decoding
     or re-encoding audio samples. *)
  val updateMetadata : {bytes : Word8Vector.vector, metadata : metadata} -> Word8Vector.vector

  (* `updateMetadataWith f bytes` transforms existing WAV/RF64 metadata in `bytes` via `f` while preserving audio samples. *)
  val updateMetadataWith : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector

  (* `updateMetadataFile f path` rewrites metadata in the WAV/RF64 file at `path` in-place via `f`. *)
  val updateMetadataFile : (metadata -> metadata) -> string -> unit

  (* `updateMetadataAtomic f path` crash-atomically updates metadata in the WAV/RF64 file at `path` via `f`. *)
  val updateMetadataAtomic : (metadata -> metadata) -> string -> unit

  (* `computePeak audio` computes a `PEAK` chunk record containing each channel's maximum absolute amplitude and frame index. *)
  val computePeak : Audio.t -> peak
end
