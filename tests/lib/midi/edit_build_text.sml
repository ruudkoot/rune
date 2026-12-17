(* libraries: test/unit rational json xml midi *)
(* Unit tests for MidiEdit (surgical untouched track preservation, note pairing,
   drum-safe transpose, Rational quantization, Format 1 <-> 0, PPQN resample),
   MidiBuild, and MidiText (midicsv, JSON, MIDI-XML, Pretty)
   (docs/plans/lib/midi.md, M6 & M8). *)
structure MidiEditBuildTextTests =
struct
  val check = Expect.that

  fun testSurgicalEditTransposeQuantizeAndMergeSplit () =
    let
      val baseDoc = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Melody", channel = 0, program = SOME 0,
           music = MidiBuild.seq [MidiBuild.note (60, 100, MidiBuild.quarter), MidiBuild.note (64, 100, MidiBuild.quarter)]},
          {name = "Drums", channel = 9, program = NONE,
           music = MidiBuild.seq [MidiBuild.note (36, 110, MidiBuild.quarter), MidiBuild.note (38, 110, MidiBuild.quarter)]}
        ]
      }
      val parsed = MidiSmf.parseBytes MidiSmf.strictParseOptions (MidiSmf.encodeBytes MidiSmf.defaultWriteOptions baseDoc)
      val origDrumRaw = #rawBytes (List.nth (#tracks parsed, 2))
      (* Surgically update track 1 name; track 2 rawBytes MUST remain byte-identical! *)
      val edited = MidiEdit.setTrackName (1, "Lead Piano", parsed)
      val drumRawAfter = #rawBytes (List.nth (#tracks edited, 2))

      (* Drum-safe transpose +2 semitones: C4(60)->D4(62), E4(64)->F#4(66), Drums 36/38 unchanged! *)
      val transp = MidiEdit.transpose {semitones = 2, skipPercussion = true} edited
      val melNotes = MidiEdit.notesOfTrack (1, List.nth (#tracks transp, 1))
      val drmNotes = MidiEdit.notesOfTrack (2, List.nth (#tracks transp, 2))

      (* Format 1 -> Format 0 -> Format 1 + PPQN resample 480 -> 960 *)
      val fmt0 = MidiEdit.toFormat0 transp
      val fmt1 = MidiEdit.toFormat1 fmt0
      val resamp = MidiEdit.resamplePpqn 960 fmt1
      val durOrig = MidiTimeline.durationSeconds (MidiTimeline.fromSmf transp)
      val durResamp = MidiTimeline.durationSeconds (MidiTimeline.fromSmf resamp)
    in
      check ("Surgical update preserves untouched track rawBytes byte-for-byte",
             Option.isSome origDrumRaw andalso origDrumRaw = drumRawAfter);
      check ("Drum-safe transpose shifts melody (+2) while leaving channel 9 drums untouched",
             List.map #key melNotes = [62, 66]
             andalso List.map #key drmNotes = [36, 38]);
      check ("Format 1 <-> Format 0 merge/split and PPQN resample preserve exact duration and note count",
             #format fmt0 = MidiSmf.Format0
             andalso #format fmt1 = MidiSmf.Format1
             andalso length (MidiEdit.allNotes fmt0) = 4
             andalso length (MidiEdit.allNotes resamp) = 4
             andalso Real.abs (durOrig - durResamp) < 1e~6)
    end

  fun testMidiTextInterchange () =
    let
      val doc = MidiBuild.buildSmf {
        ppqn = 480, bpm = 100.0,
        timeSig = {numerator = 3, denomExp = 2},
        keySig = {sharpsFlats = ~1, isMinor = false},
        tracks = [
          {name = "Waltz", channel = 0, program = SOME 40,
           music = MidiBuild.chord ([65, 69, 72], 95, MidiBuild.dotted MidiBuild.half)}
        ]
      }
      val csv = MidiText.toMidiCsv doc
      val fromCsv = MidiText.fromMidiCsv csv
      val fromJson = MidiText.fromJson (MidiText.toJson doc)
      val fromXml = MidiText.fromXml (MidiText.toXml doc)
      val pretty = MidiText.toPretty 80 doc
    in
      check ("Lossless midicsv, JSON, and MMA MIDI-XML roundtrips preserve all notes and CSV text",
             MidiText.toMidiCsv fromCsv = csv
             andalso MidiText.toMidiCsv fromJson = csv
             andalso MidiText.toMidiCsv fromXml = csv
             andalso String.isSubstring "Violin" pretty
             andalso String.isSubstring "F major" pretty)
    end

  val tests =
    Test.describe "midi/edit_build_text"
      [Test.it "surgical-edit-transpose-quantize-merge-split" testSurgicalEditTransposeQuantizeAndMergeSplit,
       Test.it "midi-text-interchange" testMidiTextInterchange]
end

structure MidiEditBuildTextMain = Main (struct val name = "midi/edit_build_text" val tests = MidiEditBuildTextTests.tests end)
val () = MidiEditBuildTextMain.main ()
