(* Stateful MIDI 1.0 Registered Parameter Number (RPN), Non-Registered Parameter
   Number (NRPN), and MIDI Polyphonic Expression (MPE, MMA 2018) state machines.

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_WIRE` *)
signature MIDI_PROFILE =
sig
  (* Decoded RPN / NRPN parameter update emitted by the parameter decoder. *)
  datatype param_event =
      RpnPitchBendSensitivity of {channel : int, semitones : int, cents : int}
    | RpnFineTuning of {channel : int, value14 : int}
    | RpnCoarseTuning of {channel : int, semitones : int}
    | RpnTuningProgram of {channel : int, program : int}
    | RpnTuningBank of {channel : int, bank : int}
    | RpnModDepthRange of {channel : int, value14 : int}
    | RpnMpeConfig of {channel : int, memberChannels : int}
    | RpnRaw of {channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}
    | NrpnRaw of {channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}

  (* Immutable per-channel RPN/NRPN decoder state across all 16 MIDI channels. *)
  type param_state

  (* `newParamState ()` initializes clean RPN/NRPN state across channels `0..15`. *)
  val newParamState : unit -> param_state

  (* `feedParam (st, msg)` processes a `ControlChange` message, returning `(st', SOME param_event)` when Data Entry updates the selected RPN/NRPN. *)
  val feedParam : param_state * MidiMsg.channel_msg -> param_state * param_event option

  (* `encodeRpn {channel, msb, lsb, dataMsb, dataLsb, sendNull}` emits the CC sequence (`101`, `100`, `6`, optional `38`, optional RPN Null `127/127`). *)
  val encodeRpn : {
    channel : int,
    msb : int,
    lsb : int,
    dataMsb : int,
    dataLsb : int option,
    sendNull : bool
  } -> MidiMsg.channel_msg list

  (* `encodeNrpn {channel, msb, lsb, dataMsb, dataLsb, sendNull}` emits the NRPN CC sequence (`99`, `98`, `6`, optional `38`, optional RPN Null). *)
  val encodeNrpn : {
    channel : int,
    msb : int,
    lsb : int,
    dataMsb : int,
    dataLsb : int option,
    sendNull : bool
  } -> MidiMsg.channel_msg list

  (* `encodePitchBendSensitivity {channel, semitones, cents}` builds the RPN `0,0` CC sequence. *)
  val encodePitchBendSensitivity : {channel : int, semitones : int, cents : int} -> MidiMsg.channel_msg list

  (* ---- MPE (MIDI Polyphonic Expression, MMA 2018) ---- *)

  (* MPE Zone selector (`LowerZone` master channel `0`, `UpperZone` master channel `15`). *)
  datatype mpe_zone = LowerZone | UpperZone

  (* Immutable MPE configuration and polyphonic channel voice allocator state. *)
  type mpe_state

  (* `newMpe {lowerMembers, upperMembers}` initializes MPE zones (`0..15` member channels; Lower + Upper `<= 14`). *)
  val newMpe : {lowerMembers : int, upperMembers : int} -> mpe_state

  (* `encodeMpeConfig (zone, memberCount)` builds the MPE Configuration Message (MCM, RPN `0,6`) on the zone's master channel. *)
  val encodeMpeConfig : mpe_zone * int -> MidiMsg.channel_msg list

  (* `memberChannels (st, zone)` returns the list of 0-based member channels active in `zone`. *)
  val memberChannels : mpe_state * mpe_zone -> int list

  (* `allocateVoice (st, zone, key)` allocates an MPE member channel for `key`, returning `(st', SOME channel)` or `(st, NONE)` if `zone` is disabled. *)
  val allocateVoice : mpe_state * mpe_zone * int -> mpe_state * int option

  (* `releaseVoice (st, channel, key)` marks `(channel, key)` inactive for reuse by `allocateVoice`. *)
  val releaseVoice : mpe_state * int * int -> mpe_state
end
