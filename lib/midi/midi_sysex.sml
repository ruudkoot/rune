(* MIDI 1.0 System Exclusive codecs & MTC Quarter-Frame assembler
   (docs/plans/lib/midi.md, M2).

   Implements: MIDI_SYSEX *)
structure MidiSysEx :> MIDI_SYSEX =
struct
  structure M = MidiMsg

  datatype manufacturer_id =
      MfrShort of int
    | MfrExtended of int * int
    | UniversalNonRealTime
    | UniversalRealTime

  datatype mmc_cmd =
      MmcStop | MmcPlay | MmcDeferredPlay | MmcFastForward | MmcRewind
    | MmcRecordStrobe | MmcRecordExit | MmcRecordPause | MmcPause
    | MmcEject | MmcChase | MmcReset
    | MmcLocate of M.smpte_time
    | MmcUnknown of int * Word8Vector.vector

  type mts_entry = {semitone : int, fraction : int}

  datatype decoded =
      IdentityRequest of {deviceId : int}
    | IdentityReply of {deviceId : int, manufacturer : manufacturer_id, family : int, member : int, version : Word8Vector.vector}
    | Gm1SystemOn of {deviceId : int}
    | GmSystemOff of {deviceId : int}
    | Gm2SystemOn of {deviceId : int}
    | RolandGsReset
    | YamahaXgSystemOn
    | MasterVolume of {deviceId : int, value : int}
    | MasterBalance of {deviceId : int, value : int}
    | MasterFineTuning of {deviceId : int, value : int}
    | MasterCoarseTuning of {deviceId : int, semitones : int}
    | MtcFullFrame of {deviceId : int, time : M.smpte_time}
    | Mmc of {deviceId : int, cmd : mmc_cmd}
    | MtsSingleNote of {realtime : bool, deviceId : int, program : int, changes : (int * mts_entry) list}
    | MtsBulkDump of {deviceId : int, program : int, name : string, entries : mts_entry vector}
    | MtsScaleOctave1Byte of {realtime : bool, deviceId : int, channelMask : int, offsetsCents : int vector}
    | Msc of {deviceId : int, format : int, command : int, data : Word8Vector.vector}
    | VendorSysEx of {manufacturer : manufacturer_id, data : Word8Vector.vector}

  fun bAt (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  fun subVec (v, start, len) =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, start, SOME len))

  fun parseMfr (v, i) : (manufacturer_id * int) =
    let val n = Word8Vector.length v
    in
      if i >= n then (MfrShort 0, i)
      else
        let val b0 = bAt (v, i)
        in
          if b0 = 0x7E then (UniversalNonRealTime, i + 1)
          else if b0 = 0x7F then (UniversalRealTime, i + 1)
          else if b0 = 0x00 andalso i + 2 < n then (MfrExtended (bAt (v, i + 1), bAt (v, i + 2)), i + 3)
          else (MfrShort b0, i + 1)
        end
    end

  fun pushMfr (buf, m) =
    case m of
      MfrShort x => ByteBuf.pushIntByte (buf, x)
    | MfrExtended (a, b) => (ByteBuf.pushIntByte (buf, 0); ByteBuf.pushIntByte (buf, a); ByteBuf.pushIntByte (buf, b))
    | UniversalNonRealTime => ByteBuf.pushIntByte (buf, 0x7E)
    | UniversalRealTime => ByteBuf.pushIntByte (buf, 0x7F)

  fun rateOfBits r =
    case r of 0 => M.Fps24 | 1 => M.Fps25 | 2 => M.Fps29_97Drop | _ => M.Fps30

  fun bitsOfRate r =
    case r of M.Fps24 => 0 | M.Fps25 => 1 | M.Fps29_97Drop => 2 | M.Fps30 => 3

  fun decodeSmpte4 (hrByte, mn, sc, fr) : M.smpte_time = {
    rate = rateOfBits ((hrByte div 32) mod 4),
    hours = hrByte mod 32,
    minutes = mn,
    seconds = sc,
    frames = fr,
    subframes = 0
  }

  fun xorChecksum (v : Word8Vector.vector, start : int, stop : int) : int =
    let
      fun lp (i, acc) =
        if i >= stop then Word.toInt (Word.andb (acc, 0wx7F))
        else lp (i + 1, Word.xorb (acc, Word.fromInt (bAt (v, i))))
    in lp (start, 0w0) end

  val gsResetVec = Word8Vector.fromList [0wx41, 0wx10, 0wx42, 0wx12, 0wx40, 0wx00, 0wx7F, 0wx00, 0wx41]
  val xgOnVec    = Word8Vector.fromList [0wx43, 0wx10, 0wx4C, 0wx00, 0wx00, 0wx7E, 0wx00]

  fun decode (v : Word8Vector.vector) : decoded =
    let
      val n = Word8Vector.length v
    in
      if v = gsResetVec then RolandGsReset
      else if v = xgOnVec then YamahaXgSystemOn
      else if n >= 4 andalso (bAt (v, 0) = 0x7E orelse bAt (v, 0) = 0x7F) then
        let
          val isRt = (bAt (v, 0) = 0x7F)
          val dev = bAt (v, 1)
          val sub1 = bAt (v, 2)
          val sub2 = bAt (v, 3)
        in
          if not isRt andalso sub1 = 0x06 andalso sub2 = 0x01 andalso n = 4 then
            IdentityRequest {deviceId = dev}
          else if not isRt andalso sub1 = 0x06 andalso sub2 = 0x02 andalso n >= 12 then
            let
              val (mfr, off) = parseMfr (v, 4)
            in
              if off + 8 <= n then
                IdentityReply {
                  deviceId = dev,
                  manufacturer = mfr,
                  family = M.pack14 {lsb = bAt (v, off), msb = bAt (v, off + 1)},
                  member = M.pack14 {lsb = bAt (v, off + 2), msb = bAt (v, off + 3)},
                  version = subVec (v, off + 4, 4)
                }
              else VendorSysEx {manufacturer = UniversalNonRealTime, data = subVec (v, 1, n - 1)}
            end
          else if not isRt andalso sub1 = 0x09 andalso sub2 = 0x01 then Gm1SystemOn {deviceId = dev}
          else if not isRt andalso sub1 = 0x09 andalso sub2 = 0x02 then GmSystemOff {deviceId = dev}
          else if not isRt andalso sub1 = 0x09 andalso sub2 = 0x03 then Gm2SystemOn {deviceId = dev}
          else if isRt andalso sub1 = 0x04 andalso sub2 = 0x01 andalso n >= 6 then
            MasterVolume {deviceId = dev, value = M.pack14 {lsb = bAt (v, 4), msb = bAt (v, 5)}}
          else if isRt andalso sub1 = 0x04 andalso sub2 = 0x02 andalso n >= 6 then
            MasterBalance {deviceId = dev, value = M.pack14 {lsb = bAt (v, 4), msb = bAt (v, 5)}}
          else if isRt andalso sub1 = 0x04 andalso sub2 = 0x03 andalso n >= 6 then
            MasterFineTuning {deviceId = dev, value = M.pack14 {lsb = bAt (v, 4), msb = bAt (v, 5)}}
          else if isRt andalso sub1 = 0x04 andalso sub2 = 0x04 andalso n >= 6 then
            MasterCoarseTuning {deviceId = dev, semitones = bAt (v, 5) - 64}
          else if isRt andalso sub1 = 0x01 andalso sub2 = 0x01 andalso n >= 8 then
            MtcFullFrame {deviceId = dev, time = decodeSmpte4 (bAt (v, 4), bAt (v, 5), bAt (v, 6), bAt (v, 7))}
          else if isRt andalso sub1 = 0x06 then
            let
              val cmd =
                case sub2 of
                  0x01 => MmcStop | 0x02 => MmcPlay | 0x03 => MmcDeferredPlay
                | 0x04 => MmcFastForward | 0x05 => MmcRewind | 0x06 => MmcRecordStrobe
                | 0x07 => MmcRecordExit | 0x08 => MmcRecordPause | 0x09 => MmcPause
                | 0x0A => MmcEject | 0x0B => MmcChase | 0x0D => MmcReset
                | 0x44 =>
                    if n >= 11 andalso bAt (v, 4) = 0x06 andalso bAt (v, 5) = 0x01 then
                      MmcLocate {
                        rate = rateOfBits ((bAt (v, 6) div 32) mod 4),
                        hours = bAt (v, 6) mod 32,
                        minutes = bAt (v, 7),
                        seconds = bAt (v, 8),
                        frames = bAt (v, 9),
                        subframes = bAt (v, 10)
                      }
                    else MmcUnknown (sub2, subVec (v, 4, n - 4))
                | other => MmcUnknown (other, subVec (v, 4, n - 4))
            in Mmc {deviceId = dev, cmd = cmd} end
          else if sub1 = 0x08 andalso sub2 = 0x02 andalso n >= 6 then
            (* MTS Single Note Tuning Change *)
            let
              val prog = bAt (v, 4)
              val cnt = bAt (v, 5)
              fun rd (k, off, acc) =
                if k >= cnt orelse off + 4 > n then List.rev acc
                else
                  let
                    val kk = bAt (v, off)
                    val entry = {semitone = bAt (v, off + 1), fraction = M.pack14 {msb = bAt (v, off + 2), lsb = bAt (v, off + 3)}}
                  in rd (k + 1, off + 4, (kk, entry) :: acc) end
            in MtsSingleNote {realtime = isRt, deviceId = dev, program = prog, changes = rd (0, 6, [])} end
          else if not isRt andalso sub1 = 0x08 andalso sub2 = 0x01 andalso n = 406 then
            (* MTS Bulk Tuning Dump (406 bytes with XOR checksum at byte 405) *)
            let
              val expCk = xorChecksum (v, 0, 405)
              val gotCk = bAt (v, 405)
              val () =
                if expCk <> gotCk then
                  MidiError.fail (MidiError.InvalidChecksum, "MIDI-MTS-CKSUM",
                    "MTS Bulk Dump checksum mismatch")
                else ()
              val prog = bAt (v, 4)
              val nm = Byte.bytesToString (subVec (v, 5, 16))
              val entries = Vector.tabulate (128, fn k =>
                let val off = 21 + k * 3
                in {semitone = bAt (v, off), fraction = M.pack14 {msb = bAt (v, off + 1), lsb = bAt (v, off + 2)}} end)
            in MtsBulkDump {deviceId = dev, program = prog, name = nm, entries = entries} end
          else if sub1 = 0x08 andalso sub2 = 0x08 andalso n >= 19 then
            (* MTS Scale/Octave Tuning 1-Byte Form *)
            let
              val mask = bAt (v, 4) * 16384 + bAt (v, 5) * 128 + bAt (v, 6)
              val offs = Vector.tabulate (12, fn k => bAt (v, 7 + k) - 64)
            in MtsScaleOctave1Byte {realtime = isRt, deviceId = dev, channelMask = mask, offsetsCents = offs} end
          else if isRt andalso sub1 = 0x02 andalso n >= 5 then
            Msc {deviceId = dev, format = sub2, command = bAt (v, 4), data = subVec (v, 5, n - 5)}
          else
            VendorSysEx {
              manufacturer = if isRt then UniversalRealTime else UniversalNonRealTime,
              data = subVec (v, 1, n - 1)
            }
        end
      else
        let val (mfr, off) = parseMfr (v, 0)
        in VendorSysEx {manufacturer = mfr, data = subVec (v, off, n - off)} end
    end

  fun encode (d : decoded) : Word8Vector.vector =
    let
      val b = ByteBuf.new 32
      fun pByte x = ByteBuf.pushIntByte (b, x)
      fun p14LsbFirst v = let val {msb, lsb} = M.unpack14 v in pByte lsb; pByte msb end
      fun p14MsbFirst v = let val {msb, lsb} = M.unpack14 v in pByte msb; pByte lsb end
    in
      case d of
        IdentityRequest {deviceId} => (pByte 0x7E; pByte deviceId; pByte 0x06; pByte 0x01; ByteBuf.toVector b)
      | IdentityReply {deviceId, manufacturer, family, member, version} =>
          (pByte 0x7E; pByte deviceId; pByte 0x06; pByte 0x02; pushMfr (b, manufacturer);
           p14LsbFirst family; p14LsbFirst member;
           let fun pad4 i = if i >= 4 then () else (pByte (if i < Word8Vector.length version then bAt (version, i) else 0); pad4 (i + 1))
           in pad4 0 end;
           ByteBuf.toVector b)
      | Gm1SystemOn {deviceId} => (pByte 0x7E; pByte deviceId; pByte 0x09; pByte 0x01; ByteBuf.toVector b)
      | GmSystemOff {deviceId} => (pByte 0x7E; pByte deviceId; pByte 0x09; pByte 0x02; ByteBuf.toVector b)
      | Gm2SystemOn {deviceId} => (pByte 0x7E; pByte deviceId; pByte 0x09; pByte 0x03; ByteBuf.toVector b)
      | RolandGsReset => gsResetVec
      | YamahaXgSystemOn => xgOnVec
      | MasterVolume {deviceId, value} => (pByte 0x7F; pByte deviceId; pByte 0x04; pByte 0x01; p14LsbFirst value; ByteBuf.toVector b)
      | MasterBalance {deviceId, value} => (pByte 0x7F; pByte deviceId; pByte 0x04; pByte 0x02; p14LsbFirst value; ByteBuf.toVector b)
      | MasterFineTuning {deviceId, value} => (pByte 0x7F; pByte deviceId; pByte 0x04; pByte 0x03; p14LsbFirst value; ByteBuf.toVector b)
      | MasterCoarseTuning {deviceId, semitones} => (pByte 0x7F; pByte deviceId; pByte 0x04; pByte 0x04; pByte 0; pByte (Int.max (0, Int.min (127, semitones + 64))); ByteBuf.toVector b)
      | MtcFullFrame {deviceId, time} =>
          (pByte 0x7F; pByte deviceId; pByte 0x01; pByte 0x01;
           pByte (bitsOfRate (#rate time) * 32 + (#hours time mod 32));
           pByte (#minutes time); pByte (#seconds time); pByte (#frames time);
           ByteBuf.toVector b)
      | Mmc {deviceId, cmd} =>
          (pByte 0x7F; pByte deviceId; pByte 0x06;
           (case cmd of
              MmcStop => pByte 0x01 | MmcPlay => pByte 0x02 | MmcDeferredPlay => pByte 0x03
            | MmcFastForward => pByte 0x04 | MmcRewind => pByte 0x05 | MmcRecordStrobe => pByte 0x06
            | MmcRecordExit => pByte 0x07 | MmcRecordPause => pByte 0x08 | MmcPause => pByte 0x09
            | MmcEject => pByte 0x0A | MmcChase => pByte 0x0B | MmcReset => pByte 0x0D
            | MmcLocate t =>
                (pByte 0x44; pByte 0x06; pByte 0x01;
                 pByte (bitsOfRate (#rate t) * 32 + (#hours t mod 32));
                 pByte (#minutes t); pByte (#seconds t); pByte (#frames t); pByte (#subframes t))
            | MmcUnknown (c, data) => (pByte c; ByteBuf.pushBytes (b, data)));
           ByteBuf.toVector b)
      | MtsSingleNote {realtime, deviceId, program, changes} =>
          let
            val chs = if length changes > 127 then List.take (changes, 127) else changes
          in
            pByte (if realtime then 0x7F else 0x7E); pByte deviceId; pByte 0x08; pByte 0x02;
            pByte program; pByte (length chs);
            List.app (fn (k, {semitone, fraction}) => (pByte k; pByte semitone; p14MsbFirst fraction)) chs;
            ByteBuf.toVector b
          end
      | MtsBulkDump {deviceId, program, name, entries} =>
          let
            val () = (pByte 0x7E; pByte deviceId; pByte 0x08; pByte 0x01; pByte program)
            val nmBytes = Byte.stringToBytes name
            val () =
              let fun pad16 i = if i >= 16 then () else (pByte (if i < Word8Vector.length nmBytes then bAt (nmBytes, i) else 0x20); pad16 (i + 1))
              in pad16 0 end
            val () =
              let fun wr i = if i >= 128 then () else
                    let val {semitone, fraction} = if i < Vector.length entries then Vector.sub (entries, i) else {semitone = i, fraction = 0}
                    in pByte semitone; p14MsbFirst fraction; wr (i + 1) end
              in wr 0 end
            val pre = ByteBuf.toVector b
            val ck = xorChecksum (pre, 0, Word8Vector.length pre)
            val () = pByte ck
          in ByteBuf.toVector b end
      | MtsScaleOctave1Byte {realtime, deviceId, channelMask, offsetsCents} =>
          (pByte (if realtime then 0x7F else 0x7E); pByte deviceId; pByte 0x08; pByte 0x08;
           pByte ((channelMask div 16384) mod 4);
           pByte ((channelMask div 128) mod 128);
           pByte (channelMask mod 128);
           let fun wr i = if i >= 12 then () else
                 let val c = if i < Vector.length offsetsCents then Vector.sub (offsetsCents, i) else 0
                 in pByte (Int.max (0, Int.min (127, c + 64))); wr (i + 1) end
           in wr 0 end;
           ByteBuf.toVector b)
      | Msc {deviceId, format, command, data} =>
          (pByte 0x7F; pByte deviceId; pByte 0x02; pByte format; pByte command; ByteBuf.pushBytes (b, data); ByteBuf.toVector b)
      | VendorSysEx {manufacturer, data} =>
          (pushMfr (b, manufacturer); ByteBuf.pushBytes (b, data); ByteBuf.toVector b)
    end

  fun manufacturerName m =
    case m of
      MfrShort 0x01 => SOME "Sequential Circuits"
    | MfrShort 0x04 => SOME "Moog"
    | MfrShort 0x07 => SOME "Kurzweil"
    | MfrShort 0x0F => SOME "Ensoniq"
    | MfrShort 0x10 => SOME "Oberheim"
    | MfrShort 0x18 => SOME "E-mu"
    | MfrShort 0x40 => SOME "Kawai"
    | MfrShort 0x41 => SOME "Roland"
    | MfrShort 0x42 => SOME "Korg"
    | MfrShort 0x43 => SOME "Yamaha"
    | MfrShort 0x44 => SOME "Casio"
    | MfrShort 0x47 => SOME "Akai"
    | MfrShort 0x7D => SOME "Non-Commercial / Educational"
    | MfrExtended (0x00, 0x01) => SOME "Time Warner Interactive"
    | MfrExtended (0x00, 0x20) => SOME "Native Instruments"
    | MfrExtended (0x20, 0x29) => SOME "Focusrite / Novation"
    | MfrExtended (0x21, 0x09) => SOME "Native Instruments"
    | UniversalNonRealTime => SOME "Universal Non-Real-Time"
    | UniversalRealTime => SOME "Universal Real-Time"
    | _ => NONE

  fun mtsEntryToHz {semitone, fraction} : real =
    let val semi = Real.fromInt semitone + Real.fromInt fraction / 16384.0
    in 440.0 * Math.pow (2.0, (semi - 69.0) / 12.0) end

  fun hzToMtsEntry (hz : real) : mts_entry =
    if not (Real.isFinite hz) orelse hz <= 0.0 then {semitone = 0, fraction = 0}
    else
      let
        val exact = 69.0 + 12.0 * (Math.ln (hz / 440.0) / Math.ln 2.0)
        val maxSemi = 127.0 + 16383.0 / 16384.0
        val clamped =
          if not (Real.isFinite exact) then 0.0
          else Real.max (0.0, Real.min (maxSemi, exact))
        val semi = Real.floor clamped
        val frac = Int.max (0, Int.min (16383, Real.round ((clamped - Real.fromInt semi) * 16384.0)))
      in {semitone = semi, fraction = frac} end

  type mtc_assembler = {pieces : int vector, mask : int}

  fun newMtcAssembler () : mtc_assembler = {pieces = Vector.tabulate (8, fn _ => 0), mask = 0}

  fun feedMtcQuarterFrame ({pieces, mask} : mtc_assembler, {msgType, nibble}) =
    if msgType < 0 orelse msgType > 7 then ({pieces = pieces, mask = mask}, NONE)
    else
      let
        val pieces' = Vector.tabulate (8, fn i => if i = msgType then nibble mod 16 else Vector.sub (pieces, i))
        val bit = Word.toInt (Word.<< (0w1, Word.fromInt msgType))
        val mask' = Word.toInt (Word.orb (Word.fromInt mask, Word.fromInt bit))
      in
        if mask' = 0xFF andalso (msgType = 7 orelse msgType = 0) then
          let
            val p = fn i => Vector.sub (pieces', i)
            val frames = p 0 + p 1 * 16
            val seconds = p 2 + p 3 * 16
            val minutes = p 4 + p 5 * 16
            val hrRaw = p 6 + p 7 * 16
            val t : M.smpte_time = {
              rate = rateOfBits ((hrRaw div 32) mod 4),
              hours = hrRaw mod 32,
              minutes = minutes,
              seconds = seconds,
              frames = frames,
              subframes = 0
            }
          in ({pieces = pieces', mask = 0}, SOME t) end
        else ({pieces = pieces', mask = mask'}, NONE)
      end
end
