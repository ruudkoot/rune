(* General MIDI Level 1 (128 melodic programs, 16 instrument families, 47 drum
   keys), General MIDI Level 2 bank catalog, and standard MIDI 1.0 Control
   Change (`0..127`) name tables.

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_SYSEX` *)
signature MIDI_GM =
sig
  (* `programName prog` returns the General MIDI 1 name of 0-based program `prog` (`0..127`).

     Example: `MidiGm.programName 0 = SOME "Acoustic Grand Piano" andalso MidiGm.programName 40 = SOME "Violin"` *)
  val programName : int -> string option

  (* `familyName prog` returns the GM1 instrument family name (`"Piano"`, `"Strings"`, etc.) for 0-based program `prog` (`0..127`).

     Example: `MidiGm.familyName 0 = SOME "Piano"` *)
  val familyName : int -> string option

  (* `percussionName note` returns the GM1 percussion instrument name on Channel 10 (0-based channel 9) for key `note` (`35..81`).

     Example: `MidiGm.percussionName 36 = SOME "Bass Drum 1" andalso MidiGm.percussionName 38 = SOME "Acoustic Snare"` *)
  val percussionName : int -> string option

  (* `gm2ProgramName {bankMsb, bankLsb, program}` returns the General MIDI Level 2 voice name (MSB `121` melodic / `120` percussion), falling back to GM1 when LSB is `0`.

     Example: `MidiGm.gm2ProgramName {bankMsb = 121, bankLsb = 1, program = 0} = SOME "Wide Acoustic Grand"` *)
  val gm2ProgramName : {bankMsb : int, bankLsb : int, program : int} -> string option

  (* `controllerName cc` returns the standard MIDI 1.0 name for Control Change number `cc` (`0..127`).

     Example: `MidiGm.controllerName 7 = SOME "Channel Volume (MSB)" andalso MidiGm.controllerName 64 = SOME "Damper Pedal (Sustain)"` *)
  val controllerName : int -> string option

  (* 0-based General MIDI percussion channel (`9`, corresponding to 1-based Channel 10). *)
  val percussionChannel : int

  (* GM2 melodic Bank Select MSB (`121` / `0x79`). *)
  val gm2MelodicBankMsb : int

  (* GM2 percussion Bank Select MSB (`120` / `0x78`). *)
  val gm2PercussionBankMsb : int
end
