(* MIDI 1.0 channel, system, SysEx, and SMF meta event data model
   (docs/plans/lib/midi.md, M2).

   Implements: MIDI_MSG *)
structure MidiMsg :> MIDI_MSG =
struct
  datatype smpte_rate = Fps24 | Fps25 | Fps29_97Drop | Fps30

  type smpte_time = {
    rate : smpte_rate,
    hours : int,
    minutes : int,
    seconds : int,
    frames : int,
    subframes : int
  }

  datatype channel_msg =
      NoteOff of {channel : int, key : int, velocity : int}
    | NoteOn of {channel : int, key : int, velocity : int}
    | PolyPressure of {channel : int, key : int, pressure : int}
    | ControlChange of {channel : int, controller : int, value : int}
    | ProgramChange of {channel : int, program : int}
    | ChannelPressure of {channel : int, pressure : int}
    | PitchBend of {channel : int, value : int}

  datatype system_msg =
      MtcQuarterFrame of {msgType : int, nibble : int}
    | SongPosition of int
    | SongSelect of int
    | TuneRequest
    | TimingClock
    | Start
    | Continue
    | Stop
    | ActiveSensing
    | SystemReset

  datatype wire_msg =
      ChannelMsg of channel_msg
    | SystemMsg of system_msg
    | SysEx of Word8Vector.vector

  datatype text_kind =
      TextEvent
    | Copyright
    | TrackName
    | InstrumentName
    | Lyric
    | Marker
    | CuePoint
    | ProgramName
    | DeviceName

  datatype meta_event =
      MetaSequenceNumber of int option
    | MetaText of {kind : text_kind, raw : Word8Vector.vector, text : string}
    | MetaChannelPrefix of int
    | MetaPort of int
    | MetaEndOfTrack
    | MetaTempo of int
    | MetaSmpteOffset of smpte_time
    | MetaTimeSignature of {
        numerator : int,
        denomExp : int,
        clocksPerClick : int,
        thirtySecondsPerQuarter : int
      }
    | MetaKeySignature of {sharpsFlats : int, isMinor : bool}
    | MetaSequencerSpecific of Word8Vector.vector
    | MetaUnknown of {tag : int, data : Word8Vector.vector}

  datatype smf_event =
      SmfChannel of channel_msg
    | SmfSysEx of Word8Vector.vector
    | SmfEscape of Word8Vector.vector
    | SmfMeta of meta_event

  val pitchBendCenter = 8192

  fun pack14 {msb, lsb} = (msb mod 128) * 128 + (lsb mod 128)
  fun unpack14 v =
    let val c = Int.max (0, Int.min (16383, v))
    in {msb = c div 128, lsb = c mod 128} end

  fun signedPitchBend v = v - 8192
  fun unsignedPitchBend s = Int.max (0, Int.min (16383, s + 8192))

  fun bpmToMicros bpm =
    if not (Real.isFinite bpm) orelse bpm <= 0.0 then 500000
    else
      let val us = 60000000.0 / bpm
      in
        if not (Real.isFinite us) orelse us >= 16777215.0 then 16777215
        else if us <= 1.0 then 1
        else Real.round us
      end

  fun microsToBpm us =
    if us <= 0 then 120.0 else 60000000.0 / Real.fromInt us

  val pitchClasses = Vector.fromList ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

  fun noteName k =
    if k < 0 orelse k > 127 then NONE
    else
      let
        val pc = Vector.sub (pitchClasses, k mod 12)
        val oct = (k div 12) - 1
        val octStr = if oct < 0 then "-" ^ Int.toString (~oct) else Int.toString oct
      in SOME (pc ^ octStr) end

  fun parseNoteName raw =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n < 2 then NONE
      else
        let
          val basePc =
            case Ascii.toUpperChar (String.sub (s, 0)) of
              #"C" => SOME 0 | #"D" => SOME 2 | #"E" => SOME 4 | #"F" => SOME 5
            | #"G" => SOME 7 | #"A" => SOME 9 | #"B" => SOME 11 | _ => NONE
        in
          case basePc of
            NONE => NONE
          | SOME pc0 =>
              let
                val (acc, idx) =
                  case String.sub (s, 1) of
                    #"#" => (1, 2)
                  | #"b" => (~1, 2)
                  | #"B" => (~1, 2)
                  | _ => (0, 1)
                val octTxt = String.extract (s, idx, NONE)
                val octLen = String.size octTxt
                val (isNeg, dStart) =
                  if octLen > 0 andalso String.sub (octTxt, 0) = #"-" then (true, 1) else (false, 0)
                fun allDigits i =
                  if i >= octLen then true
                  else if Char.isDigit (String.sub (octTxt, i)) then allDigits (i + 1)
                  else false
              in
                if dStart >= octLen orelse not (allDigits dStart) then NONE
                else
                  let
                    val smlOct = if isNeg then "~" ^ String.extract (octTxt, 1, NONE) else octTxt
                  in
                    case (Int.fromString smlOct handle Overflow => NONE) of
                      NONE => NONE
                    | SOME oct =>
                        if oct < ~1 orelse oct > 9 then NONE
                        else
                          let val key = (oct + 1) * 12 + pc0 + acc
                          in if key >= 0 andalso key <= 127 then SOME key else NONE end
                  end
              end
        end
    end

  fun keySignatureName {sharpsFlats, isMinor} =
    let
      val maj = Vector.fromList ["Cb", "Gb", "Db", "Ab", "Eb", "Bb", "F", "C", "G", "D", "A", "E", "B", "F#", "C#"]
      val min = Vector.fromList ["Ab", "Eb", "Bb", "F", "C", "G", "D", "A", "E", "B", "F#", "C#", "G#", "D#", "A#"]
      val idx = sharpsFlats + 7
    in
      if idx >= 0 andalso idx <= 14 then
        Vector.sub (if isMinor then min else maj, idx) ^ (if isMinor then " minor" else " major")
      else "unknown"
    end

  fun isNoteOff (NoteOff _) = true
    | isNoteOff (NoteOn {velocity = 0, ...}) = true
    | isNoteOff _ = false

  fun channelOf m =
    case m of
      NoteOff {channel, ...} => channel
    | NoteOn {channel, ...} => channel
    | PolyPressure {channel, ...} => channel
    | ControlChange {channel, ...} => channel
    | ProgramChange {channel, ...} => channel
    | ChannelPressure {channel, ...} => channel
    | PitchBend {channel, ...} => channel

  fun statusByte m =
    let
      val (hi, ch) =
        case m of
          NoteOff {channel, ...} => (0x80, channel)
        | NoteOn {channel, ...} => (0x90, channel)
        | PolyPressure {channel, ...} => (0xA0, channel)
        | ControlChange {channel, ...} => (0xB0, channel)
        | ProgramChange {channel, ...} => (0xC0, channel)
        | ChannelPressure {channel, ...} => (0xD0, channel)
        | PitchBend {channel, ...} => (0xE0, channel)
    in Word8.fromInt (hi + (ch mod 16)) end

  fun textKindTag k =
    case k of
      TextEvent => 0x01 | Copyright => 0x02 | TrackName => 0x03 | InstrumentName => 0x04
    | Lyric => 0x05 | Marker => 0x06 | CuePoint => 0x07 | ProgramName => 0x08 | DeviceName => 0x09

  fun textKindFromTag t =
    case t of
      0x01 => SOME TextEvent | 0x02 => SOME Copyright | 0x03 => SOME TrackName | 0x04 => SOME InstrumentName
    | 0x05 => SOME Lyric | 0x06 => SOME Marker | 0x07 => SOME CuePoint | 0x08 => SOME ProgramName | 0x09 => SOME DeviceName
    | _ => NONE

  fun metaText (k, s) = MetaText {kind = k, raw = Byte.stringToBytes s, text = s}

  fun smpteRateFps Fps24 = 24.0
    | smpteRateFps Fps25 = 25.0
    | smpteRateFps Fps29_97Drop = 29.97
    | smpteRateFps Fps30 = 30.0

  fun in7 x = x >= 0 andalso x <= 127
  fun inCh c = c >= 0 andalso c <= 15

  fun isValidChannelMsg m =
    case m of
      NoteOff {channel, key, velocity} => inCh channel andalso in7 key andalso in7 velocity
    | NoteOn {channel, key, velocity} => inCh channel andalso in7 key andalso in7 velocity
    | PolyPressure {channel, key, pressure} => inCh channel andalso in7 key andalso in7 pressure
    | ControlChange {channel, controller, value} => inCh channel andalso in7 controller andalso in7 value
    | ProgramChange {channel, program} => inCh channel andalso in7 program
    | ChannelPressure {channel, pressure} => inCh channel andalso in7 pressure
    | PitchBend {channel, value} => inCh channel andalso value >= 0 andalso value <= 16383
end
