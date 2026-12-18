(* Complete MIDI 1.0 message model: Channel Voice, Channel Mode, System Common,
   System Real-Time, System Exclusive, all 16+ Standard MIDI File Meta Events,
   14-bit value packing, and pitch-name helpers.

   Area: Audio and MIDI

   See also: `MIDI_GM`, `MIDI_SYSEX`, `MIDI_WIRE`, `MIDI_SMF` *)
signature MIDI_MSG =
sig
  (* SMPTE frame-rate codes used in MTC and SMF SMPTE offset/division. *)
  datatype smpte_rate =
      Fps24
    | Fps25
    | Fps29_97Drop
    | Fps30

  (* Decoded SMPTE timecode `(rate, hours, minutes, seconds, frames, subframes)`. *)
  type smpte_time = {
    rate : smpte_rate,
    hours : int,
    minutes : int,
    seconds : int,
    frames : int,
    subframes : int
  }

  (* MIDI 1.0 Channel Voice and Channel Mode messages (`0x80..0xEF`). *)
  datatype channel_msg =
      NoteOff of {channel : int, key : int, velocity : int}
    | NoteOn of {channel : int, key : int, velocity : int}
    | PolyPressure of {channel : int, key : int, pressure : int}
    | ControlChange of {channel : int, controller : int, value : int}
    | ProgramChange of {channel : int, program : int}
    | ChannelPressure of {channel : int, pressure : int}
    | PitchBend of {channel : int, value : int} (* unsigned 14-bit 0..16383, center 8192 *)

  (* MIDI 1.0 System Common (`0xF1..0xF6`) and System Real-Time (`0xF8..0xFF`) messages. *)
  datatype system_msg =
      MtcQuarterFrame of {msgType : int, nibble : int}
    | SongPosition of int (* 14-bit MIDI beats 0..16383 *)
    | SongSelect of int   (* 0..127 *)
    | TuneRequest
    | TimingClock
    | Start
    | Continue
    | Stop
    | ActiveSensing
    | SystemReset

  (* Complete MIDI 1.0 wire message. *)
  datatype wire_msg =
      ChannelMsg of channel_msg
    | SystemMsg of system_msg
    | SysEx of Word8Vector.vector (* payload between 0xF0 and 0xF7, excluding both *)

  (* Standard MIDI File text-bearing meta event kinds (`0x01..0x09`). *)
  datatype text_kind =
      TextEvent        (* 0x01 *)
    | Copyright        (* 0x02 *)
    | TrackName        (* 0x03 *)
    | InstrumentName   (* 0x04 *)
    | Lyric            (* 0x05 *)
    | Marker           (* 0x06 *)
    | CuePoint         (* 0x07 *)
    | ProgramName      (* 0x08, RP-019 *)
    | DeviceName       (* 0x09, RP-019 *)

  (* Complete Standard MIDI File Meta Event (`0xFF tag len data`). *)
  datatype meta_event =
      MetaSequenceNumber of int option
    | MetaText of {kind : text_kind, raw : Word8Vector.vector, text : string}
    | MetaChannelPrefix of int
    | MetaPort of int
    | MetaEndOfTrack
    | MetaTempo of int (* microseconds per quarter note, 1..16777215 *)
    | MetaSmpteOffset of smpte_time
    | MetaTimeSignature of {
        numerator : int,
        denomExp : int,         (* denominator = 2^denomExp *)
        clocksPerClick : int,   (* MIDI clocks per metronome click, typically 24 *)
        thirtySecondsPerQuarter : int (* typically 8 *)
      }
    | MetaKeySignature of {sharpsFlats : int, isMinor : bool} (* -7..+7 *)
    | MetaSequencerSpecific of Word8Vector.vector
    | MetaUnknown of {tag : int, data : Word8Vector.vector}

  (* Standard MIDI File track event payload (`MTrk`). *)
  datatype smf_event =
      SmfChannel of channel_msg
    | SmfSysEx of Word8Vector.vector    (* F0-framed SysEx payload, without leading F0 or trailing F7 *)
    | SmfEscape of Word8Vector.vector   (* F7 continuation / arbitrary raw escape bytes *)
    | SmfMeta of meta_event

  (* ---- Packing, Validation & Musical Helpers ---- *)

  (* `pitchBendCenter` is the 14-bit neutral pitch-bend value (`8192`). *)
  val pitchBendCenter : int

  (* `pack14 {msb, lsb}` combines two 7-bit bytes into an unsigned 14-bit integer (`0..16383`).

     Example: `MidiMsg.pack14 {msb = 64, lsb = 0} = 8192` *)
  val pack14 : {msb : int, lsb : int} -> int

  (* `unpack14 v` splits an unsigned 14-bit integer into `{msb, lsb}` (each `0..127`).

     Example: `MidiMsg.unpack14 8192 = {msb = 64, lsb = 0}` *)
  val unpack14 : int -> {msb : int, lsb : int}

  (* `signedPitchBend v` converts unsigned 14-bit pitch bend (`0..16383`) to signed (`~8192..8191`).

     Example: `MidiMsg.signedPitchBend 8192 = 0` *)
  val signedPitchBend : int -> int

  (* `unsignedPitchBend s` converts signed pitch bend (`~8192..8191`) to unsigned (`0..16383`). *)
  val unsignedPitchBend : int -> int

  (* `bpmToMicros bpm` converts beats-per-minute to SMF microseconds per quarter note.

     Example: `MidiMsg.bpmToMicros 120.0 = 500000` *)
  val bpmToMicros : real -> int

  (* `microsToBpm us` converts SMF microseconds per quarter note to beats-per-minute. *)
  val microsToBpm : int -> real

  (* `noteName key` formats MIDI key number `0..127` as scientific pitch name (`C4 = 60`).

     Example: `MidiMsg.noteName 60 = SOME "C4" andalso MidiMsg.noteName 69 = SOME "A4"` *)
  val noteName : int -> string option

  (* `parseNoteName s` parses scientific pitch names (`"C4"`, `"F#3"`, `"Bb5"`, `"C-1"`) into MIDI key `0..127`.

     Example: `MidiMsg.parseNoteName "C4" = SOME 60 andalso MidiMsg.parseNoteName "Bb3" = SOME 58` *)
  val parseNoteName : string -> int option

  (* `keySignatureName {sharpsFlats, isMinor}` returns the human-readable key name (e.g. `"C major"`, `"A minor"`, `"Bb major"`).

     Example: `MidiMsg.keySignatureName {sharpsFlats = 0, isMinor = false} = "C major"` *)
  val keySignatureName : {sharpsFlats : int, isMinor : bool} -> string

  (* `isNoteOff msg` returns `true` for `NoteOff` OR `NoteOn` with `velocity = 0`. *)
  val isNoteOff : channel_msg -> bool

  (* `channelOf msg` returns the 0-based channel (`0..15`) of `msg`. *)
  val channelOf : channel_msg -> int

  (* `statusByte msg` returns the MIDI 1.0 status byte (`0x80..0xEF`) of `msg`. *)
  val statusByte : channel_msg -> Word8.word

  (* `textKindTag k` returns the SMF meta tag byte (`0x01..0x09`) of `k`. *)
  val textKindTag : text_kind -> int

  (* `textKindFromTag tag` maps SMF meta tag `0x01..0x09` to `SOME text_kind`. *)
  val textKindFromTag : int -> text_kind option

  (* `metaText (kind, s)` builds a UTF-8 `MetaText` meta event. *)
  val metaText : text_kind * string -> meta_event

  (* `smpteRateFps r` returns the nominal frame rate of `r` (`24.0`, `25.0`, `29.97`, `30.0`). *)
  val smpteRateFps : smpte_rate -> real

  (* `isValidChannelMsg msg` checks that channel (`0..15`) and all data values are in valid MIDI 1.0 ranges. *)
  val isValidChannelMsg : channel_msg -> bool
end
