(* Sans-I/O 1-byte-invariant MIDI 1.0 wire parser and serializer
   (docs/plans/lib/midi.md, M3).

   Implements: MIDI_WIRE *)
structure MidiWire :> MIDI_WIRE =
struct
  structure M = MidiMsg

  datatype parse_mode =
      Idle
    | CollectData of {status : int, expected : int, got : int list}
    | InSysEx of {bytesRev : Word8.word list, count : int}

  type parser = {
    runningStatus : int option,
    mode : parse_mode,
    maxSysEx : int
  }

  fun newParser (lim : MidiLimits.limits) : parser = {
    runningStatus = NONE,
    mode = Idle,
    maxSysEx = #maxSysExBytes lim
  }

  fun dataCountForStatus (st : int) : int =
    if st >= 0x80 andalso st <= 0xBF then 2
    else if st >= 0xC0 andalso st <= 0xDF then 1
    else if st >= 0xE0 andalso st <= 0xEF then 2
    else if st = 0xF1 orelse st = 0xF3 then 1
    else if st = 0xF2 then 2
    else 0

  fun buildChannelMsg (st : int, d1 : int, d2 : int) : M.wire_msg =
    let
      val kind = st div 16
      val ch = st mod 16
    in
      case kind of
        0x8 => M.ChannelMsg (M.NoteOff {channel = ch, key = d1, velocity = d2})
      | 0x9 => M.ChannelMsg (M.NoteOn {channel = ch, key = d1, velocity = d2})
      | 0xA => M.ChannelMsg (M.PolyPressure {channel = ch, key = d1, pressure = d2})
      | 0xB => M.ChannelMsg (M.ControlChange {channel = ch, controller = d1, value = d2})
      | 0xC => M.ChannelMsg (M.ProgramChange {channel = ch, program = d1})
      | 0xD => M.ChannelMsg (M.ChannelPressure {channel = ch, pressure = d1})
      | 0xE => M.ChannelMsg (M.PitchBend {channel = ch, value = M.pack14 {lsb = d1, msb = d2}})
      | _ => M.SystemMsg M.TuneRequest
    end

  fun finishMessage (st : int, gotRev : int list) : M.wire_msg option =
    case (st, List.rev gotRev) of
      (0xF1, [d1]) => SOME (M.SystemMsg (M.MtcQuarterFrame {msgType = (d1 div 16) mod 8, nibble = d1 mod 16}))
    | (0xF2, [d1, d2]) => SOME (M.SystemMsg (M.SongPosition (M.pack14 {lsb = d1, msb = d2})))
    | (0xF3, [d1]) => SOME (M.SystemMsg (M.SongSelect d1))
    | (_, [d1]) => if st >= 0xC0 andalso st <= 0xDF then SOME (buildChannelMsg (st, d1, 0)) else NONE
    | (_, [d1, d2]) => if st >= 0x80 andalso st <= 0xEF then SOME (buildChannelMsg (st, d1, d2)) else NONE
    | _ => NONE

  fun feedOne (p as {runningStatus, mode, maxSysEx} : parser, bW : Word8.word) : parser * M.wire_msg option =
    let val b = Word8.toInt bW
    in
      (* System Real-Time 0xF8..0xFF: always emitted immediately, never alters Running Status or SysEx *)
      if b >= 0xF8 then
        let
          val msgOpt =
            case b of
              0xF8 => SOME (M.SystemMsg M.TimingClock)
            | 0xFA => SOME (M.SystemMsg M.Start)
            | 0xFB => SOME (M.SystemMsg M.Continue)
            | 0xFC => SOME (M.SystemMsg M.Stop)
            | 0xFE => SOME (M.SystemMsg M.ActiveSensing)
            | 0xFF => SOME (M.SystemMsg M.SystemReset)
            | _ => NONE
        in (p, msgOpt) end
      else if b >= 0x80 then
        (* Status byte 0x80..0xF7 *)
        let
          val emittedSysEx =
            case mode of
              InSysEx {bytesRev, ...} =>
                if b = 0xF7 then SOME (M.SysEx (Word8Vector.fromList (List.rev bytesRev)))
                else NONE
            | _ => NONE
        in
          if b = 0xF7 then
            ({runningStatus = NONE, mode = Idle, maxSysEx = maxSysEx}, emittedSysEx)
          else if b = 0xF0 then
            ({runningStatus = NONE, mode = InSysEx {bytesRev = [], count = 0}, maxSysEx = maxSysEx}, NONE)
          else if b = 0xF6 then
            ({runningStatus = NONE, mode = Idle, maxSysEx = maxSysEx}, SOME (M.SystemMsg M.TuneRequest))
          else if b >= 0xF1 andalso b <= 0xF5 then
            let val exp = dataCountForStatus b
            in
              if exp = 0 then ({runningStatus = NONE, mode = Idle, maxSysEx = maxSysEx}, NONE)
              else ({runningStatus = NONE, mode = CollectData {status = b, expected = exp, got = []}, maxSysEx = maxSysEx}, NONE)
            end
          else
            (* Channel Voice 0x80..0xEF sets Running Status *)
            let val exp = dataCountForStatus b
            in ({runningStatus = SOME b, mode = CollectData {status = b, expected = exp, got = []}, maxSysEx = maxSysEx}, NONE) end
        end
      else
        (* Data byte 0x00..0x7F *)
        case mode of
          InSysEx {bytesRev, count} =>
            if count + 1 > maxSysEx then
              MidiError.fail (MidiError.LimitExceeded, "MIDI-WIRE-SYSEX", "wire SysEx exceeded maxSysExBytes")
            else
              ({runningStatus = runningStatus, mode = InSysEx {bytesRev = bW :: bytesRev, count = count + 1}, maxSysEx = maxSysEx}, NONE)
        | CollectData {status, expected, got} =>
            let val got' = b :: got
            in
              if length got' >= expected then
                ({runningStatus = runningStatus, mode = Idle, maxSysEx = maxSysEx}, finishMessage (status, got'))
              else
                ({runningStatus = runningStatus, mode = CollectData {status = status, expected = expected, got = got'}, maxSysEx = maxSysEx}, NONE)
            end
        | Idle =>
            (* Apply Running Status if present *)
            (case runningStatus of
               NONE => (p, NONE)
             | SOME st =>
                 let val exp = dataCountForStatus st
                 in
                   if exp = 1 then
                     (p, finishMessage (st, [b]))
                   else if exp = 2 then
                     ({runningStatus = runningStatus, mode = CollectData {status = st, expected = 2, got = [b]}, maxSysEx = maxSysEx}, NONE)
                   else (p, NONE)
                 end)
    end

  fun feed (p0 : parser, sl : Word8VectorSlice.slice) : parser * M.wire_msg list =
    let
      val n = Word8VectorSlice.length sl
      fun lp (i, p, acc) =
        if i >= n then (p, List.rev acc)
        else
          let val (p', mOpt) = feedOne (p, Word8VectorSlice.sub (sl, i))
          in lp (i + 1, p', case mOpt of SOME m => m :: acc | NONE => acc) end
    in lp (0, p0, []) end

  fun parseBytes lim v = #2 (feed (newParser lim, Word8VectorSlice.full v))

  fun pushWireMsg (useRunning : bool, runRef : Word8.word option ref, buf : ByteBuf.t, msg : M.wire_msg) : unit =
    let
      fun pushStatus (st : Word8.word, isChan : bool) =
        if isChan andalso useRunning andalso !runRef = SOME st then ()
        else
          (ByteBuf.pushByte (buf, st);
           runRef := (if isChan then SOME st else NONE))
    in
      case msg of
        M.ChannelMsg cm =>
          let val st = M.statusByte cm
          in
            pushStatus (st, true);
            case cm of
              M.NoteOff {key, velocity, ...} => (ByteBuf.pushIntByte (buf, key); ByteBuf.pushIntByte (buf, velocity))
            | M.NoteOn {key, velocity, ...} => (ByteBuf.pushIntByte (buf, key); ByteBuf.pushIntByte (buf, velocity))
            | M.PolyPressure {key, pressure, ...} => (ByteBuf.pushIntByte (buf, key); ByteBuf.pushIntByte (buf, pressure))
            | M.ControlChange {controller, value, ...} => (ByteBuf.pushIntByte (buf, controller); ByteBuf.pushIntByte (buf, value))
            | M.ProgramChange {program, ...} => ByteBuf.pushIntByte (buf, program)
            | M.ChannelPressure {pressure, ...} => ByteBuf.pushIntByte (buf, pressure)
            | M.PitchBend {value, ...} =>
                let val {msb, lsb} = M.unpack14 value
                in ByteBuf.pushIntByte (buf, lsb); ByteBuf.pushIntByte (buf, msb) end
          end
      | M.SystemMsg sm =>
          (case sm of
             M.MtcQuarterFrame {msgType, nibble} =>
               (pushStatus (0wxF1, false); ByteBuf.pushIntByte (buf, (msgType mod 8) * 16 + (nibble mod 16)))
           | M.SongPosition pos =>
               let val {msb, lsb} = M.unpack14 pos
               in pushStatus (0wxF2, false); ByteBuf.pushIntByte (buf, lsb); ByteBuf.pushIntByte (buf, msb) end
           | M.SongSelect song =>
               (pushStatus (0wxF3, false); ByteBuf.pushIntByte (buf, song))
           | M.TuneRequest => pushStatus (0wxF6, false)
           (* Real-Time bytes do NOT clear Running Status *)
           | M.TimingClock => ByteBuf.pushByte (buf, 0wxF8)
           | M.Start => ByteBuf.pushByte (buf, 0wxFA)
           | M.Continue => ByteBuf.pushByte (buf, 0wxFB)
           | M.Stop => ByteBuf.pushByte (buf, 0wxFC)
           | M.ActiveSensing => ByteBuf.pushByte (buf, 0wxFE)
           | M.SystemReset => ByteBuf.pushByte (buf, 0wxFF))
      | M.SysEx payload =>
          (pushStatus (0wxF0, false);
           ByteBuf.pushBytes (buf, payload);
           ByteBuf.pushByte (buf, 0wxF7))
    end

  fun encodeStream {runningStatus} msgs =
    let
      val buf = ByteBuf.new (Int.max (16, length msgs * 3))
      val runRef = ref (NONE : Word8.word option)
      val () = List.app (fn m => pushWireMsg (runningStatus, runRef, buf, m)) msgs
    in ByteBuf.toVector buf end

  fun encodeMsg msg = encodeStream {runningStatus = false} [msg]
end
