(* Sans-I/O 1-byte-chunk-invariant MIDI 1.0 wire stream parser and serializer
   with Running Status, mid-message/mid-SysEx Real-Time interleaving, and
   SysEx length caps.

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_SYSEX`, `MIDI_PROFILE` *)
signature MIDI_WIRE =
sig
  (* Immutable streaming MIDI 1.0 wire parser state. *)
  type parser

  (* `newParser limits` initializes a fresh MIDI 1.0 wire parser with SysEx size cap `#maxSysExBytes limits`. *)
  val newParser : MidiLimits.limits -> parser

  (* `feed (p, slice)` parses any complete messages from `slice`, returning `(p', messages)`.

     Preserves Running Status and SysEx assembly across arbitrary chunk boundaries
     and mid-message Real-Time bytes (`0xF8..0xFF`).

     Raises: `MidiError.Error` (`LimitExceeded`) if a SysEx exceeds `#maxSysExBytes`. *)
  val feed : parser * Word8VectorSlice.slice -> parser * MidiMsg.wire_msg list

  (* `parseBytes limits bytes` parses all MIDI 1.0 wire messages from `bytes`. *)
  val parseBytes : MidiLimits.limits -> Word8Vector.vector -> MidiMsg.wire_msg list

  (* `encodeMsg msg` serializes a single `MidiMsg.wire_msg` to MIDI 1.0 wire bytes. *)
  val encodeMsg : MidiMsg.wire_msg -> Word8Vector.vector

  (* `encodeStream {runningStatus} msgs` serializes `msgs` to wire bytes, optionally compressing consecutive identical channel statuses with Running Status. *)
  val encodeStream : {runningStatus : bool} -> MidiMsg.wire_msg list -> Word8Vector.vector
end
