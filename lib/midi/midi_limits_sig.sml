(* Explicit adversarial DoS and memory bounds for SMF, RIFF-RMID, wire stream,
   SysEx, MIDI 2.0 UMP, and `.midi2` Clip File codecs.

   Area: Audio and MIDI

   See also: `MIDI_ERROR` *)
signature MIDI_LIMITS =
sig
  (* Resource caps enforced across all `lib/midi` decoders and editors. *)
  type limits = {
    maxFileBytes : int,
    maxTracks : int,
    maxEventsPerTrack : int,
    maxTotalEvents : int,
    maxSysExBytes : int,
    maxMetaBytes : int,
    maxChunkBytes : int,
    maxUnknownChunks : int,
    maxUmpPackets : int,
    maxRiffDepth : int
  }

  (* Production defaults safe for untrusted `.mid`/`.rmi`/`.midi2` inputs.

     Example: `#maxTracks MidiLimits.defaults >= 256` *)
  val defaults : limits

  (* Tight limits for untrusted endpoints and adversarial bomb testing.

     Example: `#maxFileBytes MidiLimits.strict < #maxFileBytes MidiLimits.defaults` *)
  val strict : limits

  (* High-ceiling limits for trusted large orchestral scores. *)
  val generous : limits
end
