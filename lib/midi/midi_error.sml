(* Structured diagnostics for lib/midi (docs/plans/lib/midi.md, M2).

   Implements: MIDI_ERROR *)
structure MidiError :> MIDI_ERROR =
struct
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

  type error = {
    kind : kind,
    code : string,
    offset : int option,
    track : int option,
    message : string
  }

  exception Error of error

  fun fail (kind, code, message) =
    raise Error {kind = kind, code = code, offset = NONE, track = NONE, message = message}

  fun failAt (kind, code, offset, track, message) =
    raise Error {kind = kind, code = code, offset = offset, track = track, message = message}

  fun kindToString k =
    case k of
      SyntaxError => "syntax-error"
    | TruncatedInput => "truncated-input"
    | InvalidVlq => "invalid-vlq"
    | InvalidStatus => "invalid-status"
    | InvalidDataByte => "invalid-data-byte"
    | InvalidChunk => "invalid-chunk"
    | InvalidChecksum => "invalid-checksum"
    | InvalidUmp => "invalid-ump"
    | InvalidClip => "invalid-clip"
    | InvalidEdit => "invalid-edit"
    | LimitExceeded => "limit-exceeded"
    | IoError => "io-error"

  fun toString ({code, offset, track, message, ...} : error) : string =
    let
      val loc =
        (case track of SOME t => " trk=" ^ Int.toString t | NONE => "")
        ^ (case offset of SOME off => " @" ^ Int.toString off | NONE => "")
    in "[" ^ code ^ "]" ^ loc ^ " " ^ message end
end
