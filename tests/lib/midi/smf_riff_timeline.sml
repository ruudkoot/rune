(* libraries: test/unit binary encoding rational midi *)
(* Unit tests for MidiSmf (Format 0/1/2, PPQN & SMPTE, Shift-JIS text, strict
   vs lenient), MidiRiff (RIFF-RMID + INFO), and MidiTimeline (exact Rational
   beats/bars/multi-tempo seconds) (docs/plans/lib/midi.md, M4-M5). *)
structure MidiSmfRiffTimelineTests =
struct
  val check = Expect.that
  structure M = MidiMsg
  structure S = MidiSmf

  fun testSmfRiffAndMultiTempoTimeline () =
    let
      (* Build a 2-track Format 1 SMF with tempo change at beat 2 (120 BPM -> 60 BPM) *)
      val doc = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Piano", channel = 0, program = SOME 0,
           music = MidiBuild.seq [
             MidiBuild.note (60, 100, MidiBuild.quarter),
             MidiBuild.note (64, 100, MidiBuild.quarter),
             MidiBuild.Tempo 60.0,
             MidiBuild.note (67, 100, MidiBuild.half)
           ]},
          {name = "Drums", channel = 9, program = NONE,
           music = MidiBuild.loop (4, MidiBuild.note (36, 110, MidiBuild.quarter))}
        ]
      }
      val bytes = S.encodeBytes S.defaultWriteOptions doc
      val parsed = S.parseBytes S.strictParseOptions bytes
      val tl = MidiTimeline.fromSmf parsed
      (* Beat 0..2 at 120 BPM = 1.0s; Beat 2..4 at 60 BPM = 2.0s => total 3.0s! *)
      val durS = MidiTimeline.durationSeconds tl
      val bbt = MidiTimeline.tickToBarBeatTick (tl, IntInf.fromInt 960)

      (* Wrap in RIFF-RMID with INFO metadata and auto-detect via MidiRiff.parseAny *)
      val rmid : MidiRiff.rmid = {
        smf = parsed,
        info = {
          name = SOME "Test Piece", artist = SOME "Rune Composer", product = NONE,
          subject = NONE, copyright = SOME "2026", comment = NONE,
          software = SOME "lib/midi", created = NONE, genre = SOME "Classical",
          keywords = NONE, engineer = NONE, technician = NONE, source = NONE,
          medium = NONE, commissioned = NONE, track = NONE, extra = []
        },
        extraChunks = [{fourcc = "XTRA", data = Byte.stringToBytes "preserved"}]
      }
      val rmiBytes = MidiRiff.encodeRmid S.defaultWriteOptions rmid
      val rmiParsed = MidiRiff.parseRmid S.defaultParseOptions rmiBytes
      val autoSmf = MidiRiff.parseAny S.defaultParseOptions rmiBytes

      (* SMPTE 25fps x 40 ticks/frame = 1000 ticks/sec *)
      val smpteDoc : S.smf = {
        format = S.Format0,
        division = S.Smpte {rate = M.Fps25, ticksPerFrame = 40},
        tracks = [S.makeTrack [
          {delta = 0, tick = IntInf.fromInt 0, event = M.SmfChannel (M.NoteOn {channel = 0, key = 60, velocity = 100})},
          {delta = 1000, tick = IntInf.fromInt 1000, event = M.SmfChannel (M.NoteOff {channel = 0, key = 60, velocity = 0})},
          {delta = 0, tick = IntInf.fromInt 1000, event = M.SmfMeta M.MetaEndOfTrack}
        ]],
        extraChunks = []
      }
      val smpteParsed = S.parseBytes S.strictParseOptions (S.encodeBytes S.defaultWriteOptions smpteDoc)
      val smpteDur = MidiTimeline.durationSeconds (MidiTimeline.fromSmf smpteParsed)
    in
      check ("Multi-tempo Format 1 SMF timeline exact duration (1.0s + 2.0s = 3.0s) and bar:beat:tick",
             Real.abs (durS - 3.0) < 1e~6
             andalso #bar bbt = 1 andalso #beat bbt = 3 andalso #tick bbt = 0
             andalso MidiTimeline.tickToBeat (tl, IntInf.fromInt 720) = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2));
      check ("RIFF-RMID encodes/decodes INFO metadata, extra chunks, and MidiRiff.parseAny",
             MidiRiff.isRmid rmiBytes
             andalso #name (#info rmiParsed) = SOME "Test Piece"
             andalso #artist (#info rmiParsed) = SOME "Rune Composer"
             andalso length (#extraChunks rmiParsed) = 1
             andalso length (#tracks autoSmf) = 3);
      check ("SMPTE 25fps x 40 tpf = 1000 ticks/sec exact duration 1.0s",
             Real.abs (smpteDur - 1.0) < 1e~6)
    end

  fun testShiftJisMetaAndStrictVsLenient () =
    let
      (* Shift-JIS encoded Japanese word "ピアノ" (Piano): 83 73 83 41 83 6D *)
      val sjisBytes = Word8Vector.fromList [0wx83, 0wx73, 0wx83, 0wx41, 0wx83, 0wx6D]
      val doc : S.smf = {
        format = S.Format0, division = S.Ppqn 480,
        tracks = [S.makeTrack [
          {delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta (M.MetaText {kind = M.TrackName, raw = sjisBytes, text = ""})},
          {delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta M.MetaEndOfTrack}
        ]],
        extraChunks = []
      }
      val raw = S.encodeBytes S.defaultWriteOptions doc
      val parsed = S.parseBytes S.defaultParseOptions raw
      val decodedTxt =
        case #events (hd (#tracks parsed)) of
          {event = M.SmfMeta (M.MetaText {text, ...}), ...} :: _ => text
        | _ => ""
      val expectedUtf8 = Encoding.decodeBytes (Encoding.ShiftJis, sjisBytes)

      (* Missing EOT rejected in Strict mode, recovered in Lenient mode *)
      val noEot = S.encodeBytes {runningStatus = true, ensureEndOfTrack = false} {
        format = S.Format0, division = S.Ppqn 480,
        tracks = [S.makeTrack [{delta = 0, tick = IntInf.fromInt 0, event = M.SmfChannel (M.NoteOn {channel = 0, key = 60, velocity = 90})}]],
        extraChunks = []
      }
      val strictRej = (ignore (S.parseBytes S.strictParseOptions noEot); false) handle MidiError.Error _ => true
      val lenientOk = length (#events (hd (#tracks (S.parseBytes S.defaultParseOptions noEot)))) = 1
    in
      check ("SMF text meta event auto-decodes Shift-JIS via lib/encoding", decodedTxt = expectedUtf8);
      check ("Strict mode rejects missing EOT while Lenient mode recovers cleanly", strictRej andalso lenientOk)
    end

  fun testLargeTrackOnAndRiffErrorWrap () =
    let
      (* Bug #29: O(N) large-track delta recompute + encode/parse *)
      val evs = List.tabulate (10000, fn i => {
        delta = 0,
        tick = IntInf.fromInt (i * 12),
        event = M.SmfChannel (M.NoteOn {channel = 0, key = 60 + (i mod 24), velocity = 80})
      })
      val withDeltas = S.recomputeDeltas (evs @ [{delta = 0, tick = IntInf.fromInt 120000, event = M.SmfMeta M.MetaEndOfTrack}])
      val doc : S.smf = {
        format = S.Format0, division = S.Ppqn 480,
        tracks = [S.makeTrack withDeltas],
        extraChunks = []
      }
      val parsed = S.parseBytes S.defaultParseOptions (S.encodeBytes S.defaultWriteOptions doc)

      (* Bug #31: malformed RIFF wraps RiffError cleanly into MidiError.Error *)
      val badRiff = Word8Vector.fromList [0wx52, 0wx49, 0wx46, 0wx46, 0wxFF, 0wxFF, 0wxFF, 0wxFF]
      val riffErrWrapped =
        (ignore (MidiRiff.parseRmid S.strictParseOptions badRiff); false)
        handle MidiError.Error _ => true

      (* B7: MidiSmf.parseFile bounded read rejects files larger than maxFileBytes *)
      val midPath = OS.FileSys.tmpName () ^ ".mid"
      val () = S.writeFile S.defaultWriteOptions midPath doc
      val tightOpts : S.parse_options = {
        mode = S.Strict,
        textEncoding = NONE,
        limits = {
          maxFileBytes = 32,
          maxTracks = #maxTracks MidiLimits.strict,
          maxEventsPerTrack = #maxEventsPerTrack MidiLimits.strict,
          maxTotalEvents = #maxTotalEvents MidiLimits.strict,
          maxSysExBytes = #maxSysExBytes MidiLimits.strict,
          maxMetaBytes = #maxMetaBytes MidiLimits.strict,
          maxChunkBytes = #maxChunkBytes MidiLimits.strict,
          maxUnknownChunks = #maxUnknownChunks MidiLimits.strict,
          maxUmpPackets = #maxUmpPackets MidiLimits.strict,
          maxRiffDepth = #maxRiffDepth MidiLimits.strict
        }
      }
      val midBoundedRej =
        (ignore (S.parseFile tightOpts midPath); false)
        handle MidiError.Error _ => true
      val () = (OS.FileSys.remove midPath handle _ => ())
    in
      check ("10,000-event SMF track recomputeDeltas/encode/parse preserves event count",
             length (#events (hd (#tracks parsed))) = 10001);
      check ("Malformed RIFF-RMID raises MidiError.Error cleanly", riffErrWrapped);
      check ("B7: MidiSmf.parseFile enforces maxFileBytes bounded file read", midBoundedRej)
    end

  val tests =
    Test.describe "midi/smf_riff_timeline"
      [Test.it "smf-riff-and-multi-tempo-timeline" testSmfRiffAndMultiTempoTimeline,
       Test.it "shiftjis-meta-and-strict-vs-lenient" testShiftJisMetaAndStrictVsLenient,
       Test.it "large-track-and-riff-error-wrap" testLargeTrackOnAndRiffErrorWrap]
end

structure MidiSmfRiffTimelineMain = Main (struct val name = "midi/smf_riff_timeline" val tests = MidiSmfRiffTimelineTests.tests end)
val () = MidiSmfRiffTimelineMain.main ()
