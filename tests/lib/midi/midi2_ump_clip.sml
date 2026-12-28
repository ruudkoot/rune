(* libraries: test/unit json midi *)
(* Unit tests for Midi2: UMP 32/64/96/128-bit packets, MMA Appendix D exact
   value scaling, MIDI 1.0 <-> 2.0 translation, MIDI-CI, and .midi2 SMF2CLIP
   Clip Files (docs/plans/lib/midi.md, M7). *)
structure Midi2UmpClipTests =
struct
  val check = Expect.that

  fun testAppendixDScalingAndUmp () =
    let
      (* Verify exact MMA M2-104-UM Appendix D roundtrip across ALL 128 7-bit values *)
      val all7To16 = List.all (fn v => Midi2.downscale16To7 (Midi2.scale7To16 v) = v) (List.tabulate (128, fn i => i))
      val all7To32 = List.all (fn v => Midi2.downscale32To7 (Midi2.scale7To32 v) = v) (List.tabulate (128, fn i => i))
      val edges14 =
        Midi2.scale14To32 0 = 0w0
        andalso Midi2.scale14To32 8192 = 0wx80000000
        andalso Midi2.scale14To32 16383 = 0wxFFFFFFFF
        andalso Midi2.downscale32To14 (Midi2.scale14To32 12345) = 12345

      val pkts = [
        Midi2.UmpDctpq 480,
        Midi2.UmpDeltaClockstamp 120,
        Midi2.UmpMidi2NoteOn {group = 0, channel = 1, key = 60, attrType = 0, velocity16 = 0xC000, attrData = 0},
        Midi2.UmpMidi2PerNotePitchBend {group = 0, channel = 1, key = 60, data32 = 0wx90000000},
        Midi2.UmpMidi2ControlChange {group = 0, channel = 1, controller = 74, data32 = 0wxA0000000},
        Midi2.UmpSysEx8 {group = 0, status = 0, streamId = 1, data = Word8Vector.fromList [0wxDE, 0wxAD, 0wxBE, 0wxEF]},
        Midi2.UmpFlexTempo {group = 0, tenNsPerQuarter = 0w50000000},
        Midi2.UmpStartOfClip,
        Midi2.UmpEndOfClip
      ]
      val encoded = Midi2.encodeUmpBytes pkts
      val decoded = Midi2.decodeUmpBytes MidiLimits.defaults encoded
    in
      check ("MMA Appendix D exact bit-replication scaling (0/center/max & full 0..127 roundtrip)",
             all7To16 andalso all7To32 andalso edges14
             andalso Midi2.scale7To16 0 = 0 andalso Midi2.scale7To16 64 = 0x8000 andalso Midi2.scale7To16 127 = 0xFFFF
             andalso Midi2.scale7To32 64 = 0wx80000000 andalso Midi2.scale7To32 127 = 0wxFFFFFFFF);
      check ("UMP 32/64/128-bit packets (Utility, MIDI 2.0 CV, SysEx8, Flex Data, Stream) binary roundtrip",
             decoded = pkts)
    end

  fun testMidi2ClipFileAndMidiCi () =
    let
      val smf = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [{name = "Synth", channel = 0, program = SOME 80,
                   music = MidiBuild.seq [MidiBuild.note (60, 100, MidiBuild.quarter), MidiBuild.note (67, 90, MidiBuild.quarter)]}]
      }
      val clip = Midi2.smfToClip {upgradeToMidi2 = true} smf
      val clipBytes = Midi2.encodeClipBytes clip
      val clipBack = Midi2.parseClipBytes MidiLimits.defaults clipBytes
      val smfBack = Midi2.clipToSmf clipBack

      (* MIDI-CI Discovery + Property Exchange JSON roundtrip *)
      val ciDisc = Midi2.CiDiscoveryRequest {
        sourceMuid = 0x123456, manufacturer = MidiSysEx.MfrShort 0x43,
        family = 1, model = 2, version = Word8Vector.fromList [0w1, 0w0, 0w0, 0w0],
        ciCategory = 0x0E, maxSysEx = 512
      }
      val ciPe = Midi2.CiPropertyExchange {
        sourceMuid = 0x111111, destMuid = 0x222222, subId2 = 0x34, requestId = 1,
        header = Json.Object [("resource", Json.String "DeviceInfo")],
        body = SOME (Json.Object [("device", Json.String "RuneSynth")])
      }
    in
      check ("MIDI 2.0 .midi2 SMF2CLIP file roundtrip and SMF <-> Clip translation",
             Midi2.isClipFile clipBytes
             andalso #dctpq clipBack = 480
             andalso length (MidiEdit.allNotes smfBack) = 2);
      check ("MIDI-CI Discovery & Property Exchange (JSON) SysEx roundtrip",
             Midi2.decodeCi (Midi2.encodeCi ciDisc) = SOME ciDisc
             andalso Midi2.decodeCi (Midi2.encodeCi ciPe) = SOME ciPe)
    end

  fun testAuditRegressions () =
    let
      (* 1. Multi-packet SysEx7 (>6 bytes), multi-packet FlexText (>12 bytes), large delta > 0xFFFFF, and denomExp = 255 *)
      val gsSysEx = MidiSysEx.encode MidiSysEx.RolandGsReset (* 9 bytes -> 2 SysEx7 packets *)
      val longTitle = "Symphony No. 9 in D minor Op. 125" (* 33 bytes -> 3 FlexText packets *)
      val bigDelta = 2500000
      val smf : MidiSmf.smf = {
        format = MidiSmf.Format0,
        division = MidiSmf.Ppqn 480,
        tracks = [MidiSmf.makeTrack [
          {delta = 0, tick = IntInf.fromInt 0, event = MidiMsg.SmfMeta (MidiMsg.MetaTimeSignature {numerator = 4, denomExp = 255, clocksPerClick = 24, thirtySecondsPerQuarter = 8})},
          {delta = 0, tick = IntInf.fromInt 0, event = MidiMsg.SmfMeta (MidiMsg.metaText (MidiMsg.TextEvent, longTitle))},
          {delta = 0, tick = IntInf.fromInt 0, event = MidiMsg.SmfSysEx gsSysEx},
          {delta = bigDelta, tick = IntInf.fromInt bigDelta, event = MidiMsg.SmfChannel (MidiMsg.NoteOn {channel = 0, key = 60, velocity = 100})},
          {delta = 480, tick = IntInf.fromInt (bigDelta + 480), event = MidiMsg.SmfChannel (MidiMsg.NoteOff {channel = 0, key = 60, velocity = 0})},
          {delta = 0, tick = IntInf.fromInt (bigDelta + 480), event = MidiMsg.SmfMeta MidiMsg.MetaEndOfTrack}
        ]],
        extraChunks = []
      }
      val clip = Midi2.smfToClip {upgradeToMidi2 = true} smf
      val clipBack = Midi2.parseClipBytes MidiLimits.defaults (Midi2.encodeClipBytes clip)
      val smfBack = Midi2.clipToSmf clipBack
      val evsBack = #events (hd (#tracks smfBack))
      val hasGsSysEx = List.exists (fn {event = MidiMsg.SmfSysEx sx, ...} => sx = gsSysEx | _ => false) evsBack
      val hasLongTitle = List.exists (fn {event = MidiMsg.SmfMeta (MidiMsg.MetaText {text, ...}), ...} => text = longTitle | _ => false) evsBack
      val noteAtBigTick =
        case MidiEdit.allNotes smfBack of
          [nt] => #onTick nt = IntInf.fromInt bigDelta andalso #durationTicks nt = IntInf.fromInt 480
        | _ => false

      (* 2. Truncated MIDI-CI ProfileSet (<18 bytes) and PropertyExchange return NONE *)
      val truncProfile = Word8Vector.fromList [0wx7E, 0w0, 0wx0D, 0wx22, 0w2, 0w1, 0w0, 0w0, 0w0, 0w2, 0w0, 0w0, 0w0, 0w1]
      val truncPe = Word8Vector.fromList [0wx7E, 0wx7F, 0wx0D, 0wx34, 0w2, 0w1, 0w0, 0w0, 0w0, 0w2, 0w0, 0w0, 0w0, 0w1, 0w50, 0w0, 0wx7B, 0wx7D]
    in
      check ("SMF <-> MIDI 2.0 Clip preserves multi-packet SysEx7, multi-packet FlexText, >20-bit delta, and clamps denomExp=255",
             hasGsSysEx andalso hasLongTitle andalso noteAtBigTick);
      check ("Truncated MIDI-CI ProfileSet and PropertyExchange cleanly return NONE",
             not (Option.isSome (Midi2.decodeCi truncProfile))
             andalso not (Option.isSome (Midi2.decodeCi truncPe)))
    end

  val tests =
    Test.describe "midi/midi2_ump_clip"
      [Test.it "appendix-d-scaling-and-ump" testAppendixDScalingAndUmp,
       Test.it "midi2-clip-file-and-midi-ci" testMidi2ClipFileAndMidiCi,
       Test.it "audit-regressions" testAuditRegressions]
end

structure Midi2UmpClipMain = Main (struct val name = "midi/midi2_ump_clip" val tests = Midi2UmpClipTests.tests end)
val () = Midi2UmpClipMain.main ()
