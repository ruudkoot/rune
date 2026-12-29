(* Stateful MIDI 1.0 RPN, NRPN, and MPE (MIDI Polyphonic Expression) engines
   (docs/plans/lib/midi.md, M3).

   Implements: MIDI_PROFILE *)
structure MidiProfile :> MIDI_PROFILE =
struct
  structure M = MidiMsg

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

  datatype active_kind = SelNone | SelRpn | SelNrpn

  type ch_state = {
    kind : active_kind,
    msb : int,
    lsb : int,
    dataMsb : int,
    dataLsb : int option
  }

  val emptyCh : ch_state = {kind = SelNone, msb = 127, lsb = 127, dataMsb = 0, dataLsb = NONE}

  type param_state = ch_state vector

  fun newParamState () : param_state = Vector.tabulate (16, fn _ => emptyCh)

  fun interpretRpn (ch : int, msb : int, lsb : int, dMsb : int, dLsbOpt : int option) : param_event =
    let val dLsb = Option.getOpt (dLsbOpt, 0)
    in
      case (msb, lsb) of
        (0, 0) => RpnPitchBendSensitivity {channel = ch, semitones = dMsb, cents = dLsb}
      | (0, 1) => RpnFineTuning {channel = ch, value14 = M.pack14 {msb = dMsb, lsb = dLsb}}
      | (0, 2) => RpnCoarseTuning {channel = ch, semitones = dMsb - 64}
      | (0, 3) => RpnTuningProgram {channel = ch, program = dMsb}
      | (0, 4) => RpnTuningBank {channel = ch, bank = dMsb}
      | (0, 5) => RpnModDepthRange {channel = ch, value14 = M.pack14 {msb = dMsb, lsb = dLsb}}
      | (0, 6) => RpnMpeConfig {channel = ch, memberChannels = dMsb}
      | _ => RpnRaw {channel = ch, msb = msb, lsb = lsb, dataMsb = dMsb, dataLsb = dLsbOpt}
    end

  fun feedParam (st : param_state, msg : M.channel_msg) : param_state * param_event option =
    case msg of
      M.ControlChange {channel, controller, value} =>
        if channel < 0 orelse channel > 15 then (st, NONE)
        else
          let
            val cur = Vector.sub (st, channel)
            fun upd ch' = Vector.tabulate (16, fn i => if i = channel then ch' else Vector.sub (st, i))
            fun emitFor (c : ch_state) =
              case #kind c of
                SelNone => NONE
              | SelRpn =>
                  if #msb c = 127 andalso #lsb c = 127 then NONE
                  else SOME (interpretRpn (channel, #msb c, #lsb c, #dataMsb c, #dataLsb c))
              | SelNrpn =>
                  if #msb c = 127 andalso #lsb c = 127 then NONE
                  else SOME (NrpnRaw {channel = channel, msb = #msb c, lsb = #lsb c, dataMsb = #dataMsb c, dataLsb = #dataLsb c})
          in
            case controller of
              101 =>
                let val lsb0 = if #kind cur = SelRpn then #lsb cur else 127
                in (upd {kind = SelRpn, msb = value, lsb = lsb0, dataMsb = 0, dataLsb = NONE}, NONE) end
            | 100 =>
                let val msb0 = if #kind cur = SelRpn then #msb cur else 127
                in (upd {kind = SelRpn, msb = msb0, lsb = value, dataMsb = 0, dataLsb = NONE}, NONE) end
            | 99  =>
                let val lsb0 = if #kind cur = SelNrpn then #lsb cur else 127
                in (upd {kind = SelNrpn, msb = value, lsb = lsb0, dataMsb = 0, dataLsb = NONE}, NONE) end
            | 98  =>
                let val msb0 = if #kind cur = SelNrpn then #msb cur else 127
                in (upd {kind = SelNrpn, msb = msb0, lsb = value, dataMsb = 0, dataLsb = NONE}, NONE) end
            | 6 =>
                let val c' = {kind = #kind cur, msb = #msb cur, lsb = #lsb cur, dataMsb = value, dataLsb = #dataLsb cur}
                in (upd c', emitFor c') end
            | 38 =>
                let val c' = {kind = #kind cur, msb = #msb cur, lsb = #lsb cur, dataMsb = #dataMsb cur, dataLsb = SOME value}
                in (upd c', emitFor c') end
            | 96 =>
                let val c' = {kind = #kind cur, msb = #msb cur, lsb = #lsb cur, dataMsb = Int.min (127, #dataMsb cur + 1), dataLsb = #dataLsb cur}
                in (upd c', emitFor c') end
            | 97 =>
                let val c' = {kind = #kind cur, msb = #msb cur, lsb = #lsb cur, dataMsb = Int.max (0, #dataMsb cur - 1), dataLsb = #dataLsb cur}
                in (upd c', emitFor c') end
            | _ => (st, NONE)
          end
    | _ => (st, NONE)

  fun encodeRpn {channel, msb, lsb, dataMsb, dataLsb, sendNull} =
    [M.ControlChange {channel = channel, controller = 101, value = msb},
     M.ControlChange {channel = channel, controller = 100, value = lsb},
     M.ControlChange {channel = channel, controller = 6, value = dataMsb}]
    @ (case dataLsb of SOME v => [M.ControlChange {channel = channel, controller = 38, value = v}] | NONE => [])
    @ (if sendNull then
         [M.ControlChange {channel = channel, controller = 101, value = 127},
          M.ControlChange {channel = channel, controller = 100, value = 127}]
       else [])

  fun encodeNrpn {channel, msb, lsb, dataMsb, dataLsb, sendNull} =
    [M.ControlChange {channel = channel, controller = 99, value = msb},
     M.ControlChange {channel = channel, controller = 98, value = lsb},
     M.ControlChange {channel = channel, controller = 6, value = dataMsb}]
    @ (case dataLsb of SOME v => [M.ControlChange {channel = channel, controller = 38, value = v}] | NONE => [])
    @ (if sendNull then
         [M.ControlChange {channel = channel, controller = 101, value = 127},
          M.ControlChange {channel = channel, controller = 100, value = 127}]
       else [])

  fun encodePitchBendSensitivity {channel, semitones, cents} =
    encodeRpn {channel = channel, msb = 0, lsb = 0, dataMsb = semitones, dataLsb = SOME cents, sendNull = true}

  (* ---- MPE ---- *)

  datatype mpe_zone = LowerZone | UpperZone

  type mpe_state = {
    lowerCount : int,
    upperCount : int,
    active : (int * int) list, (* (channel, key) *)
    rrCursor : int
  }

  fun newMpe {lowerMembers, upperMembers} : mpe_state =
    let
      val lo = Int.max (0, Int.min (15, lowerMembers))
      val maxHi = if lo = 0 then 15 else Int.max (0, 14 - lo)
      val hi = Int.max (0, Int.min (maxHi, upperMembers))
    in {lowerCount = lo, upperCount = hi, active = [], rrCursor = 0} end

  fun encodeMpeConfig (zone, memberCount) =
    let val master = case zone of LowerZone => 0 | UpperZone => 15
    in encodeRpn {channel = master, msb = 0, lsb = 6, dataMsb = Int.max (0, Int.min (15, memberCount)), dataLsb = NONE, sendNull = false} end

  fun memberChannels ({lowerCount, upperCount, ...} : mpe_state, zone) =
    case zone of
      LowerZone => List.tabulate (Int.min (15, lowerCount), fn i => 1 + i)
    | UpperZone => List.tabulate (Int.min (15, upperCount), fn i => 14 - i)

  fun allocateVoice (st as {lowerCount, upperCount, active, rrCursor} : mpe_state, zone, key) =
    let
      val chans = memberChannels (st, zone)
      val n = length chans
    in
      if n = 0 then (st, NONE)
      else
        let
          fun isBusy ch = List.exists (fn (c, _) => c = ch) active
          val r = rrCursor mod n
          val rotated = List.drop (chans, r) @ List.take (chans, r)
          val chosen =
            case List.find (not o isBusy) rotated of
              SOME c => c
            | NONE => hd rotated
          val active' = (chosen, key) :: List.filter (fn (c, k) => not (c = chosen andalso k = key)) active
        in
          ({lowerCount = lowerCount, upperCount = upperCount, active = active', rrCursor = (rrCursor + 1) mod n},
           SOME chosen)
        end
    end

  fun releaseVoice ({lowerCount, upperCount, active, rrCursor} : mpe_state, ch, key) =
    {lowerCount = lowerCount, upperCount = upperCount,
     active = List.filter (fn (c, k) => not (c = ch andalso k = key)) active,
     rrCursor = rrCursor}
end
