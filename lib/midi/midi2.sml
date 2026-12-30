(* Complete MIDI 2.0: UMP (MT 0x0..0xF), Appendix D Scaling & Translation,
   MIDI-CI (M2-101-UM), and .midi2 Clip File (SMF2CLIP, M2-116-UM)
   (docs/plans/lib/midi.md, M7).

   Implements: MIDI2 *)
structure Midi2 :> MIDI2 =
struct
  structure M = MidiMsg
  structure S = MidiSmf
  structure W32 = Word32

  datatype ump =
      UmpNoop
    | UmpJrClock of int
    | UmpJrTimestamp of int
    | UmpDctpq of int
    | UmpDeltaClockstamp of int
    | UmpSystem of {group : int, msg : M.system_msg}
    | UmpMidi1Channel of {group : int, msg : M.channel_msg}
    | UmpSysEx7 of {group : int, status : int, data : Word8Vector.vector}
    | UmpMidi2NoteOff of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
    | UmpMidi2NoteOn of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
    | UmpMidi2PolyPressure of {group : int, channel : int, key : int, data32 : W32.word}
    | UmpMidi2ControlChange of {group : int, channel : int, controller : int, data32 : W32.word}
    | UmpMidi2ProgramChange of {group : int, channel : int, bankValid : bool, program : int, bankMsb : int, bankLsb : int}
    | UmpMidi2ChannelPressure of {group : int, channel : int, data32 : W32.word}
    | UmpMidi2PitchBend of {group : int, channel : int, data32 : W32.word}
    | UmpMidi2PerNotePitchBend of {group : int, channel : int, key : int, data32 : W32.word}
    | UmpMidi2RegisteredController of {group : int, channel : int, bank : int, index : int, data32 : W32.word}
    | UmpMidi2AssignableController of {group : int, channel : int, bank : int, index : int, data32 : W32.word}
    | UmpMidi2PerNoteController of {group : int, channel : int, key : int, assignable : bool, index : int, data32 : W32.word}
    | UmpMidi2PerNoteManagement of {group : int, channel : int, key : int, detach : bool, reset : bool}
    | UmpSysEx8 of {group : int, status : int, streamId : int, data : Word8Vector.vector}
    | UmpFlexTempo of {group : int, tenNsPerQuarter : W32.word}
    | UmpFlexTimeSig of {group : int, numerator : int, denominator : int, num32nds : int}
    | UmpFlexKeySig of {group : int, channel : int, sharpsFlats : int, tonicNote : int}
    | UmpFlexText of {group : int, channel : int, format : int, status : int, text : string}
    | UmpStartOfClip
    | UmpEndOfClip
    | UmpEndpointInfo of {numFunctionBlocks : int, midi2Capable : bool, midi1Capable : bool}
    | UmpRaw of W32.word list

  type clip_file = {
    dctpq : int,
    headerPackets : ump list,
    events : {delta : int, packet : ump} list
  }

  datatype ci_msg =
      CiDiscoveryRequest of {sourceMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
    | CiDiscoveryReply of {sourceMuid : int, destMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
    | CiProfileInquiry of {sourceMuid : int, destMuid : int, channel : int}
    | CiProfileSet of {sourceMuid : int, destMuid : int, channel : int, enable : bool, profileId : Word8Vector.vector}
    | CiPropertyExchange of {sourceMuid : int, destMuid : int, subId2 : int, requestId : int, header : Json.value, body : Json.value option}
    | CiProtocolNegotiation of {sourceMuid : int, destMuid : int, subId2 : int, protocolType : int, version : int}

  (* ---- MMA M2-104-UM Appendix D.3 Exact Scaling ---- *)

  fun scale7To16 (v0 : int) : int =
    let
      val v = Int.max (0, Int.min (127, v0))
      val base = Word.<< (Word.fromInt v, 0w9)
    in
      if v <= 64 then Word.toInt base
      else
        let val r = Word.andb (Word.fromInt v, 0wx3F)
        in Word.toInt (Word.orb (base, Word.orb (Word.<< (r, 0w3), Word.>> (r, 0w3)))) end
    end

  fun downscale16To7 (v : int) : int =
    Word.toInt (Word.>> (Word.fromInt (Int.max (0, Int.min (65535, v))), 0w9))

  fun scale7To32 (v0 : int) : W32.word =
    let
      val v = Int.max (0, Int.min (127, v0))
      val base = W32.<< (W32.fromInt v, 0w25)
    in
      if v <= 64 then base
      else
        let val r = W32.andb (W32.fromInt v, 0wx3F)
        in
          W32.orb (base,
            W32.orb (W32.<< (r, 0w19),
              W32.orb (W32.<< (r, 0w13),
                W32.orb (W32.<< (r, 0w7),
                  W32.orb (W32.<< (r, 0w1), W32.>> (r, 0w5))))))
        end
    end

  fun downscale32To7 (w : W32.word) : int = W32.toInt (W32.>> (w, 0w25))

  fun scale14To32 (v0 : int) : W32.word =
    let
      val v = Int.max (0, Int.min (16383, v0))
      val base = W32.<< (W32.fromInt v, 0w18)
    in
      if v <= 8192 then base
      else
        let val r = W32.andb (W32.fromInt v, 0wx1FFF)
        in W32.orb (base, W32.orb (W32.<< (r, 0w5), W32.>> (r, 0w8))) end
    end

  fun downscale32To14 (w : W32.word) : int = W32.toInt (W32.>> (w, 0w18))

  (* ---- UMP Bit Helpers ---- *)

  fun umpWordCount (mt : int) : int =
    case mt of
      0x0 => 1 | 0x1 => 1 | 0x2 => 1 | 0x6 => 1 | 0x7 => 1
    | 0x3 => 2 | 0x4 => 2 | 0x8 => 2 | 0x9 => 2 | 0xA => 2
    | 0xB => 3 | 0xC => 3
    | _   => 4 (* 0x5, 0xD, 0xE, 0xF *)

  fun w32FromBytes (b0, b1, b2, b3) : W32.word =
    W32.orb (W32.<< (W32.fromInt (b0 mod 256), 0w24),
      W32.orb (W32.<< (W32.fromInt (b1 mod 256), 0w16),
        W32.orb (W32.<< (W32.fromInt (b2 mod 256), 0w8), W32.fromInt (b3 mod 256))))

  fun byteOf (w : W32.word, idx : int) : int =
    W32.toInt (W32.andb (W32.>> (w, Word.fromInt ((3 - idx) * 8)), 0wxFF))

  fun vecByte (v, i) = if i < Word8Vector.length v then Word8.toInt (Word8Vector.sub (v, i)) else 0

  fun encodeUmp (pkt : ump) : W32.word list =
    case pkt of
      UmpNoop => [0w0]
    | UmpJrClock v => [w32FromBytes (0x00, 0x10, (v div 256) mod 256, v mod 256)]
    | UmpJrTimestamp v => [w32FromBytes (0x00, 0x20, (v div 256) mod 256, v mod 256)]
    | UmpDctpq v => [w32FromBytes (0x00, 0x30, (v div 256) mod 256, v mod 256)]
    | UmpDeltaClockstamp ticks =>
        let val t = Int.max (0, Int.min (0xFFFFF, ticks))
        in [W32.orb (0wx00400000, W32.fromInt t)] end
    | UmpSystem {group, msg} =>
        let
          val g = group mod 16
          val (st, d1, d2) =
            case msg of
              M.MtcQuarterFrame {msgType, nibble} => (0xF1, (msgType mod 8) * 16 + (nibble mod 16), 0)
            | M.SongPosition pos => let val {msb, lsb} = M.unpack14 pos in (0xF2, lsb, msb) end
            | M.SongSelect s => (0xF3, s, 0)
            | M.TuneRequest => (0xF6, 0, 0)
            | M.TimingClock => (0xF8, 0, 0)
            | M.Start => (0xFA, 0, 0)
            | M.Continue => (0xFB, 0, 0)
            | M.Stop => (0xFC, 0, 0)
            | M.ActiveSensing => (0xFE, 0, 0)
            | M.SystemReset => (0xFF, 0, 0)
        in [w32FromBytes (0x10 + g, st, d1, d2)] end
    | UmpMidi1Channel {group, msg} =>
        let
          val g = group mod 16
          val st = Word8.toInt (M.statusByte msg)
          val (d1, d2) =
            case msg of
              M.NoteOff {key, velocity, ...} => (key, velocity)
            | M.NoteOn {key, velocity, ...} => (key, velocity)
            | M.PolyPressure {key, pressure, ...} => (key, pressure)
            | M.ControlChange {controller, value, ...} => (controller, value)
            | M.ProgramChange {program, ...} => (program, 0)
            | M.ChannelPressure {pressure, ...} => (pressure, 0)
            | M.PitchBend {value, ...} => let val {msb, lsb} = M.unpack14 value in (lsb, msb) end
        in [w32FromBytes (0x20 + g, st, d1, d2)] end
    | UmpSysEx7 {group, status, data} =>
        let
          val n = Int.min (6, Word8Vector.length data)
          val b0 = 0x30 + (group mod 16)
          val b1 = (status mod 16) * 16 + n
        in
          [w32FromBytes (b0, b1, vecByte (data, 0), vecByte (data, 1)),
           w32FromBytes (vecByte (data, 2), vecByte (data, 3), vecByte (data, 4), vecByte (data, 5))]
        end
    | UmpMidi2NoteOff {group, channel, key, attrType, velocity16, attrData} =>
        [w32FromBytes (0x40 + (group mod 16), 0x80 + (channel mod 16), key mod 128, attrType mod 256),
         w32FromBytes ((velocity16 div 256) mod 256, velocity16 mod 256, (attrData div 256) mod 256, attrData mod 256)]
    | UmpMidi2NoteOn {group, channel, key, attrType, velocity16, attrData} =>
        [w32FromBytes (0x40 + (group mod 16), 0x90 + (channel mod 16), key mod 128, attrType mod 256),
         w32FromBytes ((velocity16 div 256) mod 256, velocity16 mod 256, (attrData div 256) mod 256, attrData mod 256)]
    | UmpMidi2PolyPressure {group, channel, key, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0xA0 + (channel mod 16), key mod 128, 0), data32]
    | UmpMidi2ControlChange {group, channel, controller, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0xB0 + (channel mod 16), controller mod 128, 0), data32]
    | UmpMidi2ProgramChange {group, channel, bankValid, program, bankMsb, bankLsb} =>
        [w32FromBytes (0x40 + (group mod 16), 0xC0 + (channel mod 16), 0, if bankValid then 1 else 0),
         w32FromBytes (program mod 128, 0, bankMsb mod 128, bankLsb mod 128)]
    | UmpMidi2ChannelPressure {group, channel, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0xD0 + (channel mod 16), 0, 0), data32]
    | UmpMidi2PitchBend {group, channel, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0xE0 + (channel mod 16), 0, 0), data32]
    | UmpMidi2PerNotePitchBend {group, channel, key, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0x60 + (channel mod 16), key mod 128, 0), data32]
    | UmpMidi2RegisteredController {group, channel, bank, index, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0x20 + (channel mod 16), bank mod 128, index mod 128), data32]
    | UmpMidi2AssignableController {group, channel, bank, index, data32} =>
        [w32FromBytes (0x40 + (group mod 16), 0x30 + (channel mod 16), bank mod 128, index mod 128), data32]
    | UmpMidi2PerNoteController {group, channel, key, assignable, index, data32} =>
        [w32FromBytes (0x40 + (group mod 16), (if assignable then 0x10 else 0x00) + (channel mod 16), key mod 128, index mod 256), data32]
    | UmpMidi2PerNoteManagement {group, channel, key, detach, reset} =>
        [w32FromBytes (0x40 + (group mod 16), 0xF0 + (channel mod 16), key mod 128, (if detach then 2 else 0) + (if reset then 1 else 0)), 0w0]
    | UmpSysEx8 {group, status, streamId, data} =>
        let
          val n = Int.min (13, Word8Vector.length data)
          val b0 = 0x50 + (group mod 16)
          val b1 = (status mod 16) * 16 + (n + 1)
        in
          [w32FromBytes (b0, b1, streamId mod 256, vecByte (data, 0)),
           w32FromBytes (vecByte (data, 1), vecByte (data, 2), vecByte (data, 3), vecByte (data, 4)),
           w32FromBytes (vecByte (data, 5), vecByte (data, 6), vecByte (data, 7), vecByte (data, 8)),
           w32FromBytes (vecByte (data, 9), vecByte (data, 10), vecByte (data, 11), vecByte (data, 12))]
        end
    | UmpFlexTempo {group, tenNsPerQuarter} =>
        [w32FromBytes (0xD0 + (group mod 16), 0x10, 0x00, 0x00), tenNsPerQuarter, 0w0, 0w0]
    | UmpFlexTimeSig {group, numerator, denominator, num32nds} =>
        [w32FromBytes (0xD0 + (group mod 16), 0x10, 0x00, 0x01),
         w32FromBytes (numerator mod 256, denominator mod 256, num32nds mod 256, 0), 0w0, 0w0]
    | UmpFlexKeySig {group, channel, sharpsFlats, tonicNote} =>
        let val sfNib = if sharpsFlats < 0 then 16 + sharpsFlats else sharpsFlats
        in [w32FromBytes (0xD0 + (group mod 16), channel mod 16, 0x00, 0x05),
            w32FromBytes ((sfNib mod 16) * 16 + (tonicNote mod 16), 0, 0, 0), 0w0, 0w0] end
    | UmpFlexText {group, channel, format, status, text} =>
        let val raw = Byte.stringToBytes text
        in
          [w32FromBytes (0xD0 + (group mod 16), (format mod 4) * 64 + (channel mod 16), 0x01, status mod 256),
           w32FromBytes (vecByte (raw, 0), vecByte (raw, 1), vecByte (raw, 2), vecByte (raw, 3)),
           w32FromBytes (vecByte (raw, 4), vecByte (raw, 5), vecByte (raw, 6), vecByte (raw, 7)),
           w32FromBytes (vecByte (raw, 8), vecByte (raw, 9), vecByte (raw, 10), vecByte (raw, 11))]
        end
    | UmpStartOfClip => [w32FromBytes (0xF0, 0x20, 0x00, 0x00), 0w0, 0w0, 0w0]
    | UmpEndOfClip => [w32FromBytes (0xF0, 0x21, 0x00, 0x00), 0w0, 0w0, 0w0]
    | UmpEndpointInfo {numFunctionBlocks, midi2Capable, midi1Capable} =>
        [w32FromBytes (0xF0, 0x01, 0x01, 0x01),
         w32FromBytes (numFunctionBlocks mod 128, 0, (if midi2Capable then 2 else 0) + (if midi1Capable then 1 else 0), 0),
         0w0, 0w0]
    | UmpRaw ws => ws

  fun decodeOneUmp (words : W32.word list) : ump =
    case words of
      [w0] =>
        let
          val mt = byteOf (w0, 0) div 16
          val g  = byteOf (w0, 0) mod 16
          val b1 = byteOf (w0, 1)
          val b2 = byteOf (w0, 2)
          val b3 = byteOf (w0, 3)
        in
          case mt of
            0x0 =>
              (case b1 div 16 of
                 0x0 => UmpNoop
               | 0x1 => UmpJrClock (b2 * 256 + b3)
               | 0x2 => UmpJrTimestamp (b2 * 256 + b3)
               | 0x3 => UmpDctpq (b2 * 256 + b3)
               | 0x4 => UmpDeltaClockstamp (W32.toInt (W32.andb (w0, 0wxFFFFF)))
               | _ => UmpRaw words)
          | 0x1 =>
              let
                val smOpt =
                  case b1 of
                    0xF1 => SOME (M.MtcQuarterFrame {msgType = (b2 div 16) mod 8, nibble = b2 mod 16})
                  | 0xF2 => SOME (M.SongPosition (M.pack14 {lsb = b2, msb = b3}))
                  | 0xF3 => SOME (M.SongSelect b2)
                  | 0xF6 => SOME M.TuneRequest
                  | 0xF8 => SOME M.TimingClock
                  | 0xFA => SOME M.Start
                  | 0xFB => SOME M.Continue
                  | 0xFC => SOME M.Stop
                  | 0xFE => SOME M.ActiveSensing
                  | 0xFF => SOME M.SystemReset
                  | _ => NONE
              in case smOpt of SOME sm => UmpSystem {group = g, msg = sm} | NONE => UmpRaw words end
          | 0x2 =>
              let
                val kind = b1 div 16
                val ch = b1 mod 16
                val cmOpt =
                  case kind of
                    0x8 => SOME (M.NoteOff {channel = ch, key = b2, velocity = b3})
                  | 0x9 => SOME (M.NoteOn {channel = ch, key = b2, velocity = b3})
                  | 0xA => SOME (M.PolyPressure {channel = ch, key = b2, pressure = b3})
                  | 0xB => SOME (M.ControlChange {channel = ch, controller = b2, value = b3})
                  | 0xC => SOME (M.ProgramChange {channel = ch, program = b2})
                  | 0xD => SOME (M.ChannelPressure {channel = ch, pressure = b2})
                  | 0xE => SOME (M.PitchBend {channel = ch, value = M.pack14 {lsb = b2, msb = b3}})
                  | _ => NONE
              in case cmOpt of SOME cm => UmpMidi1Channel {group = g, msg = cm} | NONE => UmpRaw words end
          | _ => UmpRaw words
        end
    | [w0, w1] =>
        let
          val mt = byteOf (w0, 0) div 16
          val g  = byteOf (w0, 0) mod 16
          val b1 = byteOf (w0, 1)
          val b2 = byteOf (w0, 2)
          val b3 = byteOf (w0, 3)
        in
          case mt of
            0x3 =>
              let
                val st = b1 div 16
                val sz = Int.min (6, b1 mod 16)
                val all = [b2, b3, byteOf (w1, 0), byteOf (w1, 1), byteOf (w1, 2), byteOf (w1, 3)]
              in UmpSysEx7 {group = g, status = st, data = Word8Vector.fromList (List.map Word8.fromInt (List.take (all, sz)))} end
          | 0x4 =>
              let val op4 = b1 div 16 val ch = b1 mod 16
              in
                case op4 of
                  0x8 => UmpMidi2NoteOff {group = g, channel = ch, key = b2, attrType = b3, velocity16 = byteOf (w1, 0) * 256 + byteOf (w1, 1), attrData = byteOf (w1, 2) * 256 + byteOf (w1, 3)}
                | 0x9 => UmpMidi2NoteOn {group = g, channel = ch, key = b2, attrType = b3, velocity16 = byteOf (w1, 0) * 256 + byteOf (w1, 1), attrData = byteOf (w1, 2) * 256 + byteOf (w1, 3)}
                | 0xA => UmpMidi2PolyPressure {group = g, channel = ch, key = b2, data32 = w1}
                | 0xB => UmpMidi2ControlChange {group = g, channel = ch, controller = b2, data32 = w1}
                | 0xC => UmpMidi2ProgramChange {group = g, channel = ch, bankValid = (b3 mod 2 = 1), program = byteOf (w1, 0), bankMsb = byteOf (w1, 2), bankLsb = byteOf (w1, 3)}
                | 0xD => UmpMidi2ChannelPressure {group = g, channel = ch, data32 = w1}
                | 0xE => UmpMidi2PitchBend {group = g, channel = ch, data32 = w1}
                | 0x6 => UmpMidi2PerNotePitchBend {group = g, channel = ch, key = b2, data32 = w1}
                | 0x2 => UmpMidi2RegisteredController {group = g, channel = ch, bank = b2, index = b3, data32 = w1}
                | 0x3 => UmpMidi2AssignableController {group = g, channel = ch, bank = b2, index = b3, data32 = w1}
                | 0x0 => UmpMidi2PerNoteController {group = g, channel = ch, key = b2, assignable = false, index = b3, data32 = w1}
                | 0x1 => UmpMidi2PerNoteController {group = g, channel = ch, key = b2, assignable = true, index = b3, data32 = w1}
                | 0xF => UmpMidi2PerNoteManagement {group = g, channel = ch, key = b2, detach = ((b3 div 2) mod 2 = 1), reset = (b3 mod 2 = 1)}
                | _ => UmpRaw words
              end
          | _ => UmpRaw words
        end
    | [w0, w1, w2, w3] =>
        let
          val mt = byteOf (w0, 0) div 16
          val g  = byteOf (w0, 0) mod 16
          val b1 = byteOf (w0, 1)
          val b2 = byteOf (w0, 2)
          val b3 = byteOf (w0, 3)
        in
          case mt of
            0x5 =>
              let
                val st = b1 div 16
                val sz = Int.max (0, Int.min (13, (b1 mod 16) - 1))
                val all = [b3, byteOf (w1, 0), byteOf (w1, 1), byteOf (w1, 2), byteOf (w1, 3),
                           byteOf (w2, 0), byteOf (w2, 1), byteOf (w2, 2), byteOf (w2, 3),
                           byteOf (w3, 0), byteOf (w3, 1), byteOf (w3, 2), byteOf (w3, 3)]
              in UmpSysEx8 {group = g, status = st, streamId = b2, data = Word8Vector.fromList (List.map Word8.fromInt (List.take (all, sz)))} end
          | 0xD =>
              if b2 = 0x00 andalso b3 = 0x00 then UmpFlexTempo {group = g, tenNsPerQuarter = w1}
              else if b2 = 0x00 andalso b3 = 0x01 then UmpFlexTimeSig {group = g, numerator = byteOf (w1, 0), denominator = byteOf (w1, 1), num32nds = byteOf (w1, 2)}
              else if b2 = 0x00 andalso b3 = 0x05 then
                let val sfRaw = byteOf (w1, 0) div 16
                    val sf = if sfRaw >= 8 then sfRaw - 16 else sfRaw
                in UmpFlexKeySig {group = g, channel = b1 mod 16, sharpsFlats = sf, tonicNote = byteOf (w1, 0) mod 16} end
              else if b2 = 0x01 then
                let
                  val bs = [byteOf (w1, 0), byteOf (w1, 1), byteOf (w1, 2), byteOf (w1, 3),
                            byteOf (w2, 0), byteOf (w2, 1), byteOf (w2, 2), byteOf (w2, 3),
                            byteOf (w3, 0), byteOf (w3, 1), byteOf (w3, 2), byteOf (w3, 3)]
                  val nonZero = List.filter (fn c => c <> 0) bs
                in UmpFlexText {group = g, channel = b1 mod 16, format = b1 div 64, status = b3, text = String.implode (List.map Char.chr nonZero)} end
              else UmpRaw words
          | 0xF =>
              if b1 = 0x20 then UmpStartOfClip
              else if b1 = 0x21 then UmpEndOfClip
              else if b1 = 0x01 then
                UmpEndpointInfo {numFunctionBlocks = byteOf (w1, 0) mod 128, midi2Capable = ((byteOf (w1, 2) div 2) mod 2 = 1), midi1Capable = (byteOf (w1, 2) mod 2 = 1)}
              else UmpRaw words
          | _ => UmpRaw words
        end
    | _ => UmpRaw words

  fun encodeUmpBytes (pkts : ump list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (Int.max (16, length pkts * 8))
      val () = List.app (fn p => List.app (fn w => ByteBuf.pushU32BE (buf, w)) (encodeUmp p)) pkts
    in ByteBuf.toVector buf end

  fun decodeUmpBytes (lim : MidiLimits.limits) (bytes : Word8Vector.vector) : ump list =
    let
      val n = Word8Vector.length bytes
      val () =
        if n mod 4 <> 0 then MidiError.fail (MidiError.InvalidUmp, "MIDI2-UMP-ALIGN", "UMP byte length must be multiple of 4")
        else if n > #maxFileBytes lim then MidiError.fail (MidiError.LimitExceeded, "MIDI2-UMP-SIZE", "UMP stream exceeds maxFileBytes")
        else ()
      val maxPkts = #maxUmpPackets lim
      fun lp (off, cnt, acc) =
        if off >= n then List.rev acc
        else if cnt >= maxPkts then MidiError.fail (MidiError.LimitExceeded, "MIDI2-UMP-MAX", "UMP packet count exceeds maxUmpPackets")
        else
          let
            val w0 = Binary.getU32BE (bytes, off)
            val mt = byteOf (w0, 0) div 16
            val wc = umpWordCount mt
          in
            if off + wc * 4 > n then
              MidiError.failAt (MidiError.TruncatedInput, "MIDI2-UMP-TRUNC", SOME off, NONE, "truncated UMP packet")
            else
              let val ws = List.tabulate (wc, fn k => Binary.getU32BE (bytes, off + k * 4))
              in lp (off + wc * 4, cnt + 1, decodeOneUmp ws :: acc) end
          end
    in lp (0, 0, []) end

  (* ---- Bidirectional MIDI 1.0 <-> MIDI 2.0 Translation ---- *)

  fun midi1ToUmp {group, upgradeToMidi2} (msg : M.wire_msg) : ump list =
    case msg of
      M.SystemMsg sm => [UmpSystem {group = group, msg = sm}]
    | M.SysEx payload =>
        let
          val n = Word8Vector.length payload
          fun chunk (off, acc) =
            let
              val rem = n - off
              val take = Int.min (6, rem)
              val sl = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, off, SOME take))
              val st =
                if off = 0 andalso take = rem then 0 (* Complete *)
                else if off = 0 then 1 (* Start *)
                else if off + take >= n then 3 (* End *)
                else 2 (* Continue *)
            in
              if off + take >= n then List.rev (UmpSysEx7 {group = group, status = st, data = sl} :: acc)
              else chunk (off + take, UmpSysEx7 {group = group, status = st, data = sl} :: acc)
            end
        in if n = 0 then [UmpSysEx7 {group = group, status = 0, data = payload}] else chunk (0, []) end
    | M.ChannelMsg cm =>
        if not upgradeToMidi2 then [UmpMidi1Channel {group = group, msg = cm}]
        else
          case cm of
            M.NoteOff {channel, key, velocity} =>
              [UmpMidi2NoteOff {group = group, channel = channel, key = key, attrType = 0, velocity16 = scale7To16 velocity, attrData = 0}]
          | M.NoteOn {channel, key, velocity} =>
              if velocity = 0 then
                [UmpMidi2NoteOff {group = group, channel = channel, key = key, attrType = 0, velocity16 = 0, attrData = 0}]
              else
                [UmpMidi2NoteOn {group = group, channel = channel, key = key, attrType = 0, velocity16 = scale7To16 velocity, attrData = 0}]
          | M.PolyPressure {channel, key, pressure} =>
              [UmpMidi2PolyPressure {group = group, channel = channel, key = key, data32 = scale7To32 pressure}]
          | M.ControlChange {channel, controller, value} =>
              [UmpMidi2ControlChange {group = group, channel = channel, controller = controller, data32 = scale7To32 value}]
          | M.ProgramChange {channel, program} =>
              [UmpMidi2ProgramChange {group = group, channel = channel, bankValid = false, program = program, bankMsb = 0, bankLsb = 0}]
          | M.ChannelPressure {channel, pressure} =>
              [UmpMidi2ChannelPressure {group = group, channel = channel, data32 = scale7To32 pressure}]
          | M.PitchBend {channel, value} =>
              [UmpMidi2PitchBend {group = group, channel = channel, data32 = scale14To32 value}]

  fun umpToMidi1 (pkt : ump) : M.wire_msg list =
    case pkt of
      UmpSystem {msg, ...} => [M.SystemMsg msg]
    | UmpMidi1Channel {msg, ...} => [M.ChannelMsg msg]
    | UmpSysEx7 {status = 0, data, ...} => [M.SysEx data]
    | UmpMidi2NoteOff {channel, key, velocity16, ...} =>
        [M.ChannelMsg (M.NoteOff {channel = channel, key = key, velocity = downscale16To7 velocity16})]
    | UmpMidi2NoteOn {channel, key, velocity16, ...} =>
        let val v7 = Int.max (1, downscale16To7 velocity16)
        in [M.ChannelMsg (M.NoteOn {channel = channel, key = key, velocity = if velocity16 = 0 then 0 else v7})] end
    | UmpMidi2PolyPressure {channel, key, data32, ...} =>
        [M.ChannelMsg (M.PolyPressure {channel = channel, key = key, pressure = downscale32To7 data32})]
    | UmpMidi2ControlChange {channel, controller, data32, ...} =>
        [M.ChannelMsg (M.ControlChange {channel = channel, controller = controller, value = downscale32To7 data32})]
    | UmpMidi2ProgramChange {channel, bankValid, program, bankMsb, bankLsb, ...} =>
        (if bankValid then
           [M.ChannelMsg (M.ControlChange {channel = channel, controller = 0, value = bankMsb}),
            M.ChannelMsg (M.ControlChange {channel = channel, controller = 32, value = bankLsb})]
         else [])
        @ [M.ChannelMsg (M.ProgramChange {channel = channel, program = program})]
    | UmpMidi2ChannelPressure {channel, data32, ...} =>
        [M.ChannelMsg (M.ChannelPressure {channel = channel, pressure = downscale32To7 data32})]
    | UmpMidi2PitchBend {channel, data32, ...} =>
        [M.ChannelMsg (M.PitchBend {channel = channel, value = downscale32To14 data32})]
    | _ => []

  (* ---- MIDI 2.0 Clip File (.midi2 / SMF2CLIP, MMA M2-116-UM) ---- *)

  val clipMagic = "SMF2CLIP"

  fun isClipFile (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 8))) = clipMagic

  fun parseClipBytes (lim : MidiLimits.limits) (v : Word8Vector.vector) : clip_file =
    if Word8Vector.length v > #maxFileBytes lim then
      MidiError.failAt (MidiError.LimitExceeded, "MIDI2-CLIP-SIZE", SOME 0, NONE, "MIDI 2.0 Clip exceeds maxFileBytes")
    else if not (isClipFile v) then
      MidiError.failAt (MidiError.InvalidClip, "MIDI2-CLIP-HDR", SOME 0, NONE, "expected SMF2CLIP header")
    else
      let
        val body = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 8, NONE))
        val pkts = decodeUmpBytes lim body
        val dctpqRef = ref 480
        val hdrRev = ref ([] : ump list)
        val evsRev = ref ([] : {delta : int, packet : ump} list)
        val inClip = ref false
        val pendingDelta = ref 0
        val maxIntV = Option.getOpt (Int.maxInt, 1073741823)
        fun addSat (a, b) = if b > maxIntV - a then maxIntV else a + b
        val () = List.app (fn p =>
          case p of
            UmpDctpq d => (dctpqRef := Int.max (1, d); if not (!inClip) then hdrRev := p :: !hdrRev else ())
          | UmpStartOfClip => inClip := true
          | UmpEndOfClip => inClip := false
          | UmpDeltaClockstamp dc => pendingDelta := addSat (!pendingDelta, Int.max (0, dc))
          | other =>
              if !inClip then (evsRev := {delta = !pendingDelta, packet = other} :: !evsRev; pendingDelta := 0)
              else hdrRev := other :: !hdrRev) pkts
      in {dctpq = !dctpqRef, headerPackets = List.rev (!hdrRev), events = List.rev (!evsRev)} end

  fun encodeClipBytes ({dctpq, headerPackets, events} : clip_file) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val () = ByteBuf.pushString (buf, clipMagic)
      fun pushP p = List.app (fn w => ByteBuf.pushU32BE (buf, w)) (encodeUmp p)
      fun pushDelta d =
        let
          fun lp rem =
            if rem <= 0xFFFFF then pushP (UmpDeltaClockstamp rem)
            else (pushP (UmpDeltaClockstamp 0xFFFFF); lp (rem - 0xFFFFF))
        in lp (Int.max (0, d)) end
      val hasDctpq = List.exists (fn UmpDctpq _ => true | _ => false) headerPackets
      val () = if hasDctpq then () else pushP (UmpDctpq (Int.max (1, Int.min (65535, dctpq))))
      val () = List.app pushP headerPackets
      val () = pushP UmpStartOfClip
      val () = List.app (fn {delta, packet} =>
        (pushDelta delta; pushP packet)) events
      val () = pushP (UmpDeltaClockstamp 0)
      val () = pushP UmpEndOfClip
    in ByteBuf.toVector buf end

  fun smfToClip {upgradeToMidi2} (doc : S.smf) : clip_file =
    let
      val merged = MidiEdit.toFormat0 doc
      val ppqn = case #division doc of S.Ppqn p => Int.max (1, Int.min (32767, p)) | S.Smpte _ => 480
      val evs = case #tracks merged of trk :: _ => #events trk | [] => []
      val outRev = ref ([] : {delta : int, packet : ump} list)
      val pendingD = ref 0
      val maxIntV = Option.getOpt (Int.maxInt, 1073741823)
      fun addSat (a, b) = if b > maxIntV - a then maxIntV else a + b
      fun splitFlexText (text : string) : ump list =
        let val n = String.size text
        in
          if n <= 12 then [UmpFlexText {group = 0, channel = 0, format = 0, status = 0x01, text = text}]
          else
            let
              fun chunk (off, acc) =
                let
                  val take = Int.min (12, n - off)
                  val piece = String.substring (text, off, take)
                  val fmt =
                    if off = 0 then 1
                    else if off + take >= n then 3
                    else 2
                  val pkt = UmpFlexText {group = 0, channel = 0, format = fmt, status = 0x01, text = piece}
                in
                  if off + take >= n then List.rev (pkt :: acc)
                  else chunk (off + take, pkt :: acc)
                end
            in chunk (0, []) end
        end
      val () = List.app (fn {delta, event, ...} =>
        let
          val () = pendingD := addSat (!pendingD, Int.max (0, delta))
          fun emitPkts ps =
            List.app (fn p => (outRev := {delta = !pendingD, packet = p} :: !outRev; pendingD := 0)) ps
        in
          case event of
            M.SmfChannel cm => emitPkts (midi1ToUmp {group = 0, upgradeToMidi2 = upgradeToMidi2} (M.ChannelMsg cm))
          | M.SmfSysEx sx => emitPkts (midi1ToUmp {group = 0, upgradeToMidi2 = upgradeToMidi2} (M.SysEx sx))
          | M.SmfMeta (M.MetaTempo us) =>
              let val clampedUs = Int.max (1, Int.min (16777215, us))
              in emitPkts [UmpFlexTempo {group = 0, tenNsPerQuarter = W32.fromInt (clampedUs * 100)}] end
          | M.SmfMeta (M.MetaTimeSignature {numerator, denomExp, thirtySecondsPerQuarter, ...}) =>
              let
                fun p2 0 = 1 | p2 k = 2 * p2 (k - 1)
                val de = Int.max (0, Int.min (7, denomExp))
              in emitPkts [UmpFlexTimeSig {group = 0, numerator = numerator, denominator = p2 de, num32nds = thirtySecondsPerQuarter}] end
          | M.SmfMeta (M.MetaKeySignature {sharpsFlats, ...}) =>
              emitPkts [UmpFlexKeySig {group = 0, channel = 0, sharpsFlats = sharpsFlats, tonicNote = 0}]
          | M.SmfMeta (M.MetaText {text, ...}) =>
              emitPkts (splitFlexText text)
          | _ => ()
        end) evs
    in {dctpq = ppqn, headerPackets = [UmpDctpq ppqn], events = List.rev (!outRev)} end

  fun clipToSmf ({dctpq, events, ...} : clip_file) : S.smf =
    let
      val evsRev = ref ([] : S.track_event list)
      val curTick = ref (IntInf.fromInt 0)
      val sxAcc = ref (NONE : (IntInf.int * Word8Vector.vector list) option)
      val txtAcc = ref (NONE : (IntInf.int * string list) option)
      fun pushEvAt (tk, ev) = evsRev := {delta = 0, tick = tk, event = ev} :: !evsRev
      fun pushEv ev = pushEvAt (!curTick, ev)
      val () = List.app (fn {delta, packet} =>
        (curTick := IntInf.+ (!curTick, IntInf.fromInt (Int.max (0, delta)));
         case packet of
           UmpFlexTempo {tenNsPerQuarter, ...} =>
             let
               val usInf = IntInf.div (W32.toLargeInt tenNsPerQuarter, IntInf.fromInt 100)
               val us = IntInf.toInt (IntInf.max (IntInf.fromInt 1, IntInf.min (IntInf.fromInt 16777215, usInf)))
             in pushEv (M.SmfMeta (M.MetaTempo us)) end
         | UmpFlexTimeSig {numerator, denominator, num32nds, ...} =>
             let fun log2 (d, k) = if d <= 1 then k else log2 (d div 2, k + 1)
             in pushEv (M.SmfMeta (M.MetaTimeSignature {numerator = Int.max (1, numerator), denomExp = log2 (Int.max (1, denominator), 0), clocksPerClick = 24, thirtySecondsPerQuarter = num32nds})) end
         | UmpFlexKeySig {sharpsFlats, ...} =>
             pushEv (M.SmfMeta (M.MetaKeySignature {sharpsFlats = sharpsFlats, isMinor = false}))
         | UmpFlexText {format, text, ...} =>
             (case format of
                0 => (txtAcc := NONE; pushEv (M.SmfMeta (M.metaText (M.TextEvent, text))))
              | 1 => txtAcc := SOME (!curTick, [text])
              | 2 =>
                  (case !txtAcc of
                     SOME (tk, xs) => txtAcc := SOME (tk, text :: xs)
                   | NONE => ())
              | 3 =>
                  (case !txtAcc of
                     SOME (tk, xs) =>
                       (txtAcc := NONE;
                        pushEvAt (tk, M.SmfMeta (M.metaText (M.TextEvent, String.concat (List.rev (text :: xs))))))
                   | NONE => ())
              | _ => pushEv (M.SmfMeta (M.metaText (M.TextEvent, text))))
         | UmpSysEx7 {status, data, ...} =>
             (case status of
                0 => (sxAcc := NONE; pushEv (M.SmfSysEx data))
              | 1 => sxAcc := SOME (!curTick, [data])
              | 2 =>
                  (case !sxAcc of
                     SOME (tk, xs) => sxAcc := SOME (tk, data :: xs)
                   | NONE => ())
              | 3 =>
                  (case !sxAcc of
                     SOME (tk, xs) =>
                       (sxAcc := NONE;
                        pushEvAt (tk, M.SmfSysEx (Word8Vector.concat (List.rev (data :: xs)))))
                   | NONE => ())
              | _ => ())
         | other =>
             List.app (fn M.ChannelMsg cm => pushEv (M.SmfChannel cm)
                        | M.SysEx sx => pushEv (M.SmfSysEx sx)
                        | M.SystemMsg _ => ()) (umpToMidi1 other))) events
      val body = S.recomputeDeltas (List.rev (!evsRev))
      val endT = case List.rev body of {tick, ...} :: _ => tick | [] => IntInf.fromInt 0
      val trk = S.makeTrack (body @ [{delta = 0, tick = endT, event = M.SmfMeta M.MetaEndOfTrack}])
    in {format = S.Format0, division = S.Ppqn (Int.max (1, Int.min (32767, dctpq))), tracks = [trk], extraChunks = []} end

  (* ---- MIDI-CI (Capability Inquiry, MMA M2-101-UM) ---- *)

  fun push28Lsb (buf, v) =
    (ByteBuf.pushIntByte (buf, v mod 128);
     ByteBuf.pushIntByte (buf, (v div 128) mod 128);
     ByteBuf.pushIntByte (buf, (v div 16384) mod 128);
     ByteBuf.pushIntByte (buf, (v div 2097152) mod 128))

  fun get28Lsb (v, i) =
    vecByte (v, i) + vecByte (v, i + 1) * 128 + vecByte (v, i + 2) * 16384 + vecByte (v, i + 3) * 2097152

  fun encodeCi (msg : ci_msg) : Word8Vector.vector =
    let
      val b = ByteBuf.new 64
      fun p x = ByteBuf.pushIntByte (b, x)
      fun pushHdr (dev, subId2, srcMuid, dstMuid) =
        (p 0x7E; p dev; p 0x0D; p subId2; p 0x02; push28Lsb (b, srcMuid); push28Lsb (b, dstMuid))
      fun pushMfr3 m =
        case m of
          MidiSysEx.MfrShort x => (p x; p 0; p 0)
        | MidiSysEx.MfrExtended (x, y) => (p 0; p x; p y)
        | _ => (p 0x7D; p 0; p 0)
    in
      case msg of
        CiDiscoveryRequest {sourceMuid, manufacturer, family, model, version, ciCategory, maxSysEx} =>
          (pushHdr (0x7F, 0x70, sourceMuid, 0x0FFFFFFF);
           pushMfr3 manufacturer;
           p (family mod 128); p ((family div 128) mod 128);
           p (model mod 128); p ((model div 128) mod 128);
           let fun pad4 i = if i >= 4 then () else (p (vecByte (version, i)); pad4 (i + 1)) in pad4 0 end;
           p ciCategory; push28Lsb (b, maxSysEx); ByteBuf.toVector b)
      | CiDiscoveryReply {sourceMuid, destMuid, manufacturer, family, model, version, ciCategory, maxSysEx} =>
          (pushHdr (0x7F, 0x71, sourceMuid, destMuid);
           pushMfr3 manufacturer;
           p (family mod 128); p ((family div 128) mod 128);
           p (model mod 128); p ((model div 128) mod 128);
           let fun pad4 i = if i >= 4 then () else (p (vecByte (version, i)); pad4 (i + 1)) in pad4 0 end;
           p ciCategory; push28Lsb (b, maxSysEx); ByteBuf.toVector b)
      | CiProfileInquiry {sourceMuid, destMuid, channel} =>
          (pushHdr (channel, 0x20, sourceMuid, destMuid); ByteBuf.toVector b)
      | CiProfileSet {sourceMuid, destMuid, channel, enable, profileId} =>
          (pushHdr (channel, if enable then 0x22 else 0x23, sourceMuid, destMuid);
           let fun pad5 i = if i >= 5 then () else (p (vecByte (profileId, i)); pad5 (i + 1)) in pad5 0 end;
           ByteBuf.toVector b)
      | CiPropertyExchange {sourceMuid, destMuid, subId2, requestId, header, body} =>
          let
            val hBytes = Byte.stringToBytes (Json.encode header)
            val bBytes = case body of SOME bv => Byte.stringToBytes (Json.encode bv) | NONE => Word8Vector.fromList []
            val hn = Word8Vector.length hBytes
            val bn = Word8Vector.length bBytes
          in
            pushHdr (0x7F, subId2, sourceMuid, destMuid);
            p requestId;
            p (hn mod 128); p ((hn div 128) mod 128);
            ByteBuf.pushBytes (b, hBytes);
            p 1; p 0; p 1; p 0; (* 1 chunk of 1 *)
            p (bn mod 128); p ((bn div 128) mod 128);
            ByteBuf.pushBytes (b, bBytes);
            ByteBuf.toVector b
          end
      | CiProtocolNegotiation {sourceMuid, destMuid, subId2, protocolType, version} =>
          (pushHdr (0x7F, subId2, sourceMuid, destMuid);
           p 1; p protocolType; p version; p 0; p 0; p 0; ByteBuf.toVector b)
    end

  fun decodeCi (v : Word8Vector.vector) : ci_msg option =
    let val n = Word8Vector.length v
    in
      if n < 13 orelse vecByte (v, 0) <> 0x7E orelse vecByte (v, 2) <> 0x0D then NONE
      else
        let
          val dev = vecByte (v, 1)
          val subId2 = vecByte (v, 3)
          val srcMuid = get28Lsb (v, 5)
          val dstMuid = get28Lsb (v, 9)
          fun readMfr3 off =
            if vecByte (v, off) = 0 then MidiSysEx.MfrExtended (vecByte (v, off + 1), vecByte (v, off + 2))
            else MidiSysEx.MfrShort (vecByte (v, off))
          fun sub (s, l) = Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (l, Int.max (0, n - s)))))
        in
          case subId2 of
            0x70 =>
              if n >= 29 then
                SOME (CiDiscoveryRequest {
                  sourceMuid = srcMuid, manufacturer = readMfr3 13,
                  family = vecByte (v, 16) + vecByte (v, 17) * 128,
                  model = vecByte (v, 18) + vecByte (v, 19) * 128,
                  version = sub (20, 4), ciCategory = vecByte (v, 24), maxSysEx = get28Lsb (v, 25)
                })
              else NONE
          | 0x71 =>
              if n >= 29 then
                SOME (CiDiscoveryReply {
                  sourceMuid = srcMuid, destMuid = dstMuid, manufacturer = readMfr3 13,
                  family = vecByte (v, 16) + vecByte (v, 17) * 128,
                  model = vecByte (v, 18) + vecByte (v, 19) * 128,
                  version = sub (20, 4), ciCategory = vecByte (v, 24), maxSysEx = get28Lsb (v, 25)
                })
              else NONE
          | 0x20 => SOME (CiProfileInquiry {sourceMuid = srcMuid, destMuid = dstMuid, channel = dev})
          | 0x22 => if n >= 18 then SOME (CiProfileSet {sourceMuid = srcMuid, destMuid = dstMuid, channel = dev, enable = true, profileId = sub (13, 5)}) else NONE
          | 0x23 => if n >= 18 then SOME (CiProfileSet {sourceMuid = srcMuid, destMuid = dstMuid, channel = dev, enable = false, profileId = sub (13, 5)}) else NONE
          | _ =>
              if subId2 >= 0x30 andalso subId2 <= 0x3F andalso n >= 16 then
                let
                  val reqId = vecByte (v, 13)
                  val hLen = vecByte (v, 14) + vecByte (v, 15) * 128
                in
                  if hLen > n - 20 then NONE
                  else
                    let
                      val hdrStr = Byte.bytesToString (sub (16, hLen))
                      val bOff = 16 + hLen + 4
                      val bodyRes =
                        if bOff + 2 <= n then
                          let val bLen = vecByte (v, bOff) + vecByte (v, bOff + 1) * 128
                          in
                            if bLen > n - bOff - 2 then NONE
                            else if bLen > 0 then SOME (SOME (Json.decode (Byte.bytesToString (sub (bOff + 2, bLen)))))
                            else SOME NONE
                          end
                        else SOME NONE
                    in
                      case bodyRes of
                        NONE => NONE
                      | SOME bodyOpt =>
                          SOME (CiPropertyExchange {sourceMuid = srcMuid, destMuid = dstMuid, subId2 = subId2, requestId = reqId,
                                                    header = Json.decode hdrStr, body = bodyOpt})
                    end
                end handle _ => NONE
              else if subId2 >= 0x10 andalso subId2 <= 0x13 andalso n >= 16 then
                SOME (CiProtocolNegotiation {sourceMuid = srcMuid, destMuid = dstMuid, subId2 = subId2,
                                             protocolType = vecByte (v, 14), version = vecByte (v, 15)})
              else NONE
        end
    end
end
