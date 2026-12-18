(* Structured error kinds, byte/track/tick context, and exception helpers for `lib/midi`.

   Area: Audio and MIDI

   See also: `MIDI_LIMITS`, `MIDI_SMF` *)
signature MIDI_ERROR =
sig
  (* Category of a MIDI parse, encode, edit, or protocol error. *)
  datatype kind =
      SyntaxError
    | TruncatedInput
    | InvalidVlq
    | InvalidStatus
    | InvalidDataByte
    | InvalidChunk
    | InvalidChecksum
    | InvalidUmp
    | InvalidClip
    | InvalidEdit
    | LimitExceeded
    | IoError

  (* Detailed diagnostic payload carried by `Error`. *)
  type error = {
    kind : kind,
    code : string,
    offset : int option,
    track : int option,
    message : string
  }

  (* Raised on any MIDI parse, validation, edit, or limit failure. *)
  exception Error of error

  (* `fail (kind, code, msg)` raises `Error` without offset or track context. *)
  val fail : kind * string * string -> 'a

  (* `failAt (kind, code, offset, track, msg)` raises `Error` with explicit byte offset and track index. *)
  val failAt : kind * string * int option * int option * string -> 'a

  (* `kindToString k` returns a lowercase name for `k`.

     Example: `MidiError.kindToString MidiError.InvalidVlq = "invalid-vlq"` *)
  val kindToString : kind -> string

  (* `toString e` formats `e` as a concise single-line diagnostic string.

     Example: `MidiError.toString {kind = MidiError.InvalidVlq, code = "MIDI-VLQ", offset = SOME 12, track = NONE, message = "overflow"} = "[MIDI-VLQ] @12 overflow"` *)
  val toString : error -> string
end
