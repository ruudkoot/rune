(* Microsoft RIFF-RMID (`.rmi`) container reader and writer with `LIST`/`INFO`
   metadata tags, lossless extra chunk preservation, and unified SMF/RMID
   auto-detection.

   Area: Data formats

   See also: `MIDI_SMF`, `MIDI_EDIT` *)
signature MIDI_RIFF =
sig
  (* RIFF `LIST`/`INFO` metadata fields carried by `.rmi` files. *)
  type riff_info = {
    name : string option,       (* INAM *)
    artist : string option,     (* IART *)
    copyright : string option,  (* ICOP *)
    comment : string option,    (* ICMT *)
    software : string option,   (* ISFT *)
    created : string option,    (* ICRD *)
    genre : string option,      (* IGNR *)
    extraInfo : (string * string) list
  }

  (* Complete RIFF-RMID document wrapping an `MidiSmf.smf` plus `INFO` and extra chunks. *)
  type rmid = {
    smf : MidiSmf.smf,
    info : riff_info,
    extraChunks : MidiSmf.raw_chunk list
  }

  (* Empty `riff_info` record. *)
  val emptyInfo : riff_info

  (* `isRmid bytes` returns `true` iff `bytes` starts with a `RIFF....RMID` header. *)
  val isRmid : Word8Vector.vector -> bool

  (* `parseRmid opts bytes` parses a RIFF-RMID container into `rmid`. *)
  val parseRmid : MidiSmf.parse_options -> Word8Vector.vector -> rmid

  (* `encodeRmid opts doc` serializes `doc` into a compliant `RIFF`/`RMID` binary buffer. *)
  val encodeRmid : MidiSmf.write_options -> rmid -> Word8Vector.vector

  (* `parseAny opts bytes` auto-detects and parses either a raw `.mid` SMF or a `.rmi` RIFF-RMID file into `MidiSmf.smf`. *)
  val parseAny : MidiSmf.parse_options -> Word8Vector.vector -> MidiSmf.smf
end
