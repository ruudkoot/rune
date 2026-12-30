(* libraries: test/unit binary midi *)
(* Unit tests for MidiGm, MidiMsg, MidiSysEx, MidiWire (1-byte invariance,
   Running Status, mid-message Real-Time interleaving), and MidiProfile
   (RPN, NRPN, MPE) (docs/plans/lib/midi.md, M2-M3). *)
structure MidiMsgSysExWireTests =
struct
  val check = Expect.that
  structure M = MidiMsg

  fun testGmAndMsgHelpers () =
    (check ("GM1/GM2/CC catalogs and pitch names",
            MidiGm.programName 0 = SOME "Acoustic Grand Piano"
            andalso MidiGm.percussionName 36 = SOME "Bass Drum 1"
            andalso MidiGm.gm2ProgramName {bankMsb = 121, bankLsb = 1, program = 0} = SOME "Wide Acoustic Grand"
            andalso MidiGm.controllerName 64 = SOME "Damper Pedal (Sustain)"
            andalso M.noteName 60 = SOME "C4"
            andalso M.parseNoteName "F#3" = SOME 54
            andalso M.parseNoteName "Bb4" = SOME 70);
     check ("14-bit packing, pitch bend center, BPM <-> microseconds",
            M.pack14 (M.unpack14 8192) = 8192
            andalso M.signedPitchBend 8192 = 0
            andalso M.bpmToMicros 120.0 = 500000
            andalso Real.abs (M.microsToBpm 500000 - 120.0) < 1e~9))

  fun testWire1ByteAndRtInterleaving () =
    let
      (* Running status NoteOn + mid-message TimingClock 0xF8 + mid-SysEx ActiveSensing 0xFE! *)
      val raw = Word8Vector.fromList [
        0wx90, 0wx3C, 0wxF8, 0wx64,       (* NoteOn ch0 C4 vel 100 with Clock interleaved! *)
        0wx40, 0wx50,                     (* Running status NoteOn ch0 E4 vel 80 *)
        0wxF0, 0wx7E, 0wxFE, 0wx7F, 0wx09, 0wx01, 0wxF7, (* GM1 On SysEx with ActiveSensing inside! *)
        0wxF2, 0wx00, 0wx40               (* Song Position Pointer = 8192 *)
      ]
      val whole = MidiWire.parseBytes MidiLimits.defaults raw
      (* Feed 1 byte at a time *)
      fun feed1By1 (i, p, acc) =
        if i >= Word8Vector.length raw then List.rev acc
        else
          let val (p', ms) = MidiWire.feed (p, Word8VectorSlice.slice (raw, i, SOME 1))
          in feed1By1 (i + 1, p', List.revAppend (ms, acc)) end
      val chunked = feed1By1 (0, MidiWire.newParser MidiLimits.defaults, [])
      val encRun = MidiWire.encodeStream {runningStatus = true} whole
      val decRun = MidiWire.parseBytes MidiLimits.defaults encRun
    in
      check ("MidiWire 1-byte invariance, Running Status, and mid-message/mid-SysEx Real-Time interleaving",
             whole = chunked
             andalso length whole = 6
             andalso List.nth (whole, 0) = M.SystemMsg M.TimingClock
             andalso List.nth (whole, 1) = M.ChannelMsg (M.NoteOn {channel = 0, key = 60, velocity = 100})
             andalso List.nth (whole, 2) = M.ChannelMsg (M.NoteOn {channel = 0, key = 64, velocity = 80})
             andalso List.nth (whole, 3) = M.SystemMsg M.ActiveSensing
             andalso decRun = whole)
    end

  fun testUniversalSysExAndMtc () =
    let
      val gm2 = MidiSysEx.encode (MidiSysEx.Gm2SystemOn {deviceId = 0x7F})
      val mmc = MidiSysEx.encode (MidiSysEx.Mmc {deviceId = 0x7F, cmd = MidiSysEx.MmcPlay})
      val mtsEntries = Vector.tabulate (128, fn k => {semitone = k, fraction = if k = 69 then 0 else 100})
      val mtsBulk = MidiSysEx.encode (MidiSysEx.MtsBulkDump {deviceId = 0x7F, program = 0, name = "JustIntonation", entries = mtsEntries})
      val mtsDec = MidiSysEx.decode mtsBulk

      (* Corrupt MTS Bulk Dump checksum must raise InvalidChecksum *)
      val badArr = Word8Array.tabulate (Word8Vector.length mtsBulk, fn i => Word8Vector.sub (mtsBulk, i))
      val () = Word8Array.update (badArr, 405, Word8.xorb (Word8Array.sub (badArr, 405), 0wx01))
      val ckFail =
        (ignore (MidiSysEx.decode (Word8Array.vector badArr)); false)
        handle MidiError.Error {kind = MidiError.InvalidChecksum, ...} => true | _ => false

      (* MTC 8-piece Quarter-Frame assembly -> 01:02:03:04 at 25fps *)
      val qfs = [
        {msgType = 0, nibble = 4}, {msgType = 1, nibble = 0},
        {msgType = 2, nibble = 3}, {msgType = 3, nibble = 0},
        {msgType = 4, nibble = 2}, {msgType = 5, nibble = 0},
        {msgType = 6, nibble = 1}, {msgType = 7, nibble = 2} (* rate bits 01 -> 25fps *)
      ]
      val (_, mtcOpt) = List.foldl (fn (qf, (a, _)) => MidiSysEx.feedMtcQuarterFrame (a, qf)) (MidiSysEx.newMtcAssembler (), NONE) qfs
    in
      check ("Universal SysEx roundtrip (GM2, MMC, MTS Bulk 406B + XOR checksum)",
             MidiSysEx.decode gm2 = MidiSysEx.Gm2SystemOn {deviceId = 0x7F}
             andalso MidiSysEx.decode mmc = MidiSysEx.Mmc {deviceId = 0x7F, cmd = MidiSysEx.MmcPlay}
             andalso (case mtsDec of MidiSysEx.MtsBulkDump {program = 0, ...} => true | _ => false)
             andalso ckFail);
      check ("MTC 8-piece Quarter-Frame assembler reconstructs SMPTE 01:02:03:04 @ 25fps",
             case mtcOpt of
               SOME {rate = M.Fps25, hours = 1, minutes = 2, seconds = 3, frames = 4, ...} => true
             | _ => false)
    end

  fun testRpnNrpnAndMpe () =
    let
      val seq = MidiProfile.encodePitchBendSensitivity {channel = 2, semitones = 12, cents = 50}
      val (_, evsRev) = List.foldl (fn (cm, (st, acc)) =>
        let val (st', eOpt) = MidiProfile.feedParam (st, cm)
        in (st', case eOpt of SOME e => e :: acc | NONE => acc) end) (MidiProfile.newParamState (), []) seq
      val mpe0 = MidiProfile.newMpe {lowerMembers = 3, upperMembers = 2}
      val (mpe1, chA) = MidiProfile.allocateVoice (mpe0, MidiProfile.LowerZone, 60)
      val (mpe2, chB) = MidiProfile.allocateVoice (mpe1, MidiProfile.LowerZone, 64)
      val _ = MidiProfile.releaseVoice (mpe2, Option.valOf chA, 60)
    in
      check ("RPN 0,0 Pitch Bend Sensitivity (12 semitones, 50 cents) roundtrip",
             List.exists (fn MidiProfile.RpnPitchBendSensitivity {channel = 2, semitones = 12, cents = 50} => true | _ => false) evsRev);
      check ("MPE Lower/Upper zones allocate distinct member channels",
             MidiProfile.memberChannels (mpe0, MidiProfile.LowerZone) = [1, 2, 3]
             andalso MidiProfile.memberChannels (mpe0, MidiProfile.UpperZone) = [14, 13]
             andalso chA = SOME 1 andalso chB = SOME 2)
    end

  fun testAuditRegressions () =
    let
      val nanR = 0.0 / 0.0
      val bpmSafe =
        M.bpmToMicros nanR = 500000
        andalso M.bpmToMicros Real.posInf = 500000
        andalso M.bpmToMicros 1e~30 = 16777215
        andalso M.bpmToMicros ~10.0 = 500000
      val noteParseStrict =
        M.parseNoteName "C4xyz" = NONE
        andalso M.parseNoteName "C 4" = NONE
        andalso M.parseNoteName "C-1" = SOME 0
        andalso M.parseNoteName "G9" = SOME 127
        andalso M.parseNoteName "G#9" = NONE

      val mtsSafe =
        MidiSysEx.hzToMtsEntry nanR = {semitone = 0, fraction = 0}
        andalso MidiSysEx.hzToMtsEntry Real.posInf = {semitone = 0, fraction = 0}
        andalso MidiSysEx.hzToMtsEntry (MidiSysEx.mtsEntryToHz {semitone = 127, fraction = 16383}) = {semitone = 127, fraction = 16383}

      (* MPE dual-zone must never overlap channels when lowerMembers + upperMembers > 14 *)
      val mpeDual = MidiProfile.newMpe {lowerMembers = 8, upperMembers = 7}
      val loChs = MidiProfile.memberChannels (mpeDual, MidiProfile.LowerZone)
      val hiChs = MidiProfile.memberChannels (mpeDual, MidiProfile.UpperZone)
      val noOverlap = not (List.exists (fn c => List.exists (fn h => c = h) hiChs) loChs)

      (* RPN -> NRPN switch must not leak stale RPN LSB *)
      val p0 = MidiProfile.newParamState ()
      val (p1, _) = MidiProfile.feedParam (p0, M.ControlChange {channel = 0, controller = 101, value = 0})
      val (p2, _) = MidiProfile.feedParam (p1, M.ControlChange {channel = 0, controller = 100, value = 5})
      val (p3, _) = MidiProfile.feedParam (p2, M.ControlChange {channel = 0, controller = 99, value = 127})
      val (_, leakEv) = MidiProfile.feedParam (p3, M.ControlChange {channel = 0, controller = 6, value = 42})

      (* Wire encoder clamps data bytes >= 128 to valid 7-bit range *)
      val clampedBytes = MidiWire.encodeMsg (M.ChannelMsg (M.NoteOn {channel = 0, key = 200, velocity = 250}))
      val clampedParsed = MidiWire.parseBytes MidiLimits.defaults clampedBytes
    in
      check ("MidiMsg bpmToMicros NaN/Inf/underflow safe and parseNoteName rejects trailing junk",
             bpmSafe andalso noteParseStrict);
      check ("MidiSysEx hzToMtsEntry handles NaN/Inf and max 127.99994 roundtrips", mtsSafe);
      check ("MPE dual-zone channels are disjoint and RPN->NRPN switch clears stale LSB",
             length loChs = 8 andalso length hiChs = 6 andalso noOverlap andalso not (Option.isSome leakEv));
      check ("MidiWire encoder clamps out-of-range data bytes to 7-bit",
             clampedParsed = [M.ChannelMsg (M.NoteOn {channel = 0, key = 127, velocity = 127})])
    end

  val tests =
    Test.describe "midi/msg_sysex_wire"
      [Test.it "gm-and-msg-helpers" testGmAndMsgHelpers,
       Test.it "wire-1byte-and-rt-interleaving" testWire1ByteAndRtInterleaving,
       Test.it "universal-sysex-and-mtc" testUniversalSysExAndMtc,
       Test.it "rpn-nrpn-and-mpe" testRpnNrpnAndMpe,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MidiMsgSysExWireMain = Main (struct val name = "midi/msg_sysex_wire" val tests = MidiMsgSysExWireTests.tests end)
val () = MidiMsgSysExWireMain.main ()
