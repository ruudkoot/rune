(* Standard MIDI File (SMF 1.0 Formats 0, 1, and 2) binary reader, streaming
   track event decoder, and lossless writer with PPQN & SMPTE divisions,
   Running Status, multi-packet SysEx, `lib/encoding` text decoding, and
   unknown chunk preservation.

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_RIFF`, `MIDI_TIMELINE`, `MIDI_EDIT` *)
signature MIDI_SMF =
sig
  (* Standard MIDI File format type (`MThd` format field). *)
  datatype smf_format =
      Format0 (* Single multi-channel track *)
    | Format1 (* Multiple synchronous tracks *)
    | Format2 (* Multiple independent sequential tracks *)

  (* Header time division (`MThd` division word). *)
  datatype division =
      Ppqn of int (* Ticks per quarter note (`1..32767`) *)
    | Smpte of {rate : MidiMsg.smpte_rate, ticksPerFrame : int}

  (* Timestamped track event carrying delta ticks, absolute tick, and payload. *)
  type track_event = {
    delta : int,
    tick : IntInf.int,
    event : MidiMsg.smf_event
  }

  (* Parsed SMF `MTrk` track retaining raw source bytes for lossless surgical edits. *)
  type track = {
    events : track_event list,
    rawBytes : Word8Vector.vector option
  }

  (* Preserved non-`MTrk` chunk inside an SMF file. *)
  type raw_chunk = {
    fourcc : string,
    data : Word8Vector.vector
  }

  (* Complete Standard MIDI File representation. *)
  type smf = {
    format : smf_format,
    division : division,
    tracks : track list,
    extraChunks : raw_chunk list
  }

  (* Parsing strictness mode (`Strict` enforces spec; `Lenient` recovers real-world `.mid` quirks). *)
  datatype parse_mode = Strict | Lenient

  (* Options controlling SMF binary parsing. *)
  type parse_options = {
    mode : parse_mode,
    textEncoding : Encoding.scheme option, (* NONE = UTF-8 -> Shift-JIS -> Win1252 auto *)
    limits : MidiLimits.limits
  }

  (* Options controlling SMF binary encoding. *)
  type write_options = {
    runningStatus : bool,
    ensureEndOfTrack : bool
  }

  (* Default lenient parse options (`Lenient`, auto text encoding, `MidiLimits.defaults`). *)
  val defaultParseOptions : parse_options

  (* Strict specification parse options (`Strict`, UTF-8, `MidiLimits.defaults`). *)
  val strictParseOptions : parse_options

  (* Default write options (`runningStatus = true`, `ensureEndOfTrack = true`). *)
  val defaultWriteOptions : write_options

  (* `parseBytes opts bytes` parses an SMF binary buffer into `smf`. *)
  val parseBytes : parse_options -> Word8Vector.vector -> smf

  (* `parseFile opts path` reads and parses SMF file `path`. *)
  val parseFile : parse_options -> string -> smf

  (* `encodeBytes opts smf` serializes `smf` to a Standard MIDI File binary vector. *)
  val encodeBytes : write_options -> smf -> Word8Vector.vector

  (* `writeFile opts path smf` writes `smf` to file `path`. *)
  val writeFile : write_options -> string -> smf -> unit

  (* `streamTrackEvents opts trackPayload emit` streams events from one raw `MTrk` payload in O(1) memory. *)
  val streamTrackEvents : parse_options -> Word8Vector.vector -> (track_event -> unit) -> unit

  (* `makeTrack events` constructs a track from absolute-tick-sorted or delta-encoded `events` (clearing cached raw bytes). *)
  val makeTrack : track_event list -> track

  (* `recomputeDeltas events` recomputes delta ticks from monotonic `tick` fields, sorting ties stably. *)
  val recomputeDeltas : track_event list -> track_event list

  (* `recomputeTicks events` recomputes cumulative `tick` fields from `delta` fields. *)
  val recomputeTicks : track_event list -> track_event list
end
