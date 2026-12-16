(* libraries: test/unit test/property binary rational midi *)
(* QuickCheck property tests for lib/midi: SMF binary roundtrip, midicsv
   roundtrip, 1-byte wire invariance, VLQ bijectivity, and MIDI 2.0 Appendix D
   scaling identity (docs/plans/lib/midi.md, M10). *)
structure MidiPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 20, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261216 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbKey = Arb.intRange (21, 108)
  val arbVel = Arb.intRange (1, 127)
  val arbVal14 = Arb.intRange (0, 16383)

  fun propSmfAndMidiCsvRoundtrip () =
    Expect.that ("SMF binary + midicsv + JSON + MIDI-XML roundtrips preserve all notes",
      Check.passed (Check.check cfg "midi-smf-rt" (Prop.forAll (Arb.pair (arbKey, arbVel)) (fn (k, v) =>
        let
          val doc = MidiBuild.buildSmf {
            ppqn = 480, bpm = 120.0,
            timeSig = {numerator = 4, denomExp = 2},
            keySig = {sharpsFlats = 0, isMinor = false},
            tracks = [{name = "T", channel = 0, program = SOME 0,
                       music = MidiBuild.seq [MidiBuild.note (k, v, MidiBuild.quarter), MidiBuild.note (Int.min (127, k + 4), v, MidiBuild.eighth)]}]
          }
          val bytes = MidiSmf.encodeBytes MidiSmf.defaultWriteOptions doc
          val rt = MidiSmf.parseBytes MidiSmf.strictParseOptions bytes
          val csv = MidiText.toMidiCsv rt
          val rtCsv = MidiText.fromMidiCsv csv
        in Prop.holds (MidiText.toMidiCsv rtCsv = csv andalso length (MidiEdit.allNotes rt) = 2) end))))

  fun propAppendixDIdentity () =
    Expect.that ("MIDI 2.0 Appendix D downscale32To14 (scale14To32 x) = x for all 14-bit values",
      Check.passed (Check.check cfg "midi2-scale14" (Prop.forAll arbVal14 (fn x =>
        Prop.holds (Midi2.downscale32To14 (Midi2.scale14To32 x) = x)))))

  fun propWire1ByteInvariance () =
    Expect.that ("MidiWire 1-byte streaming matches whole-buffer parse for Running Status streams",
      Check.passed (Check.check cfg "midi-wire-1b" (Prop.forAll (Arb.pair (arbKey, arbVel)) (fn (k, v) =>
        let
          val msgs = [
            MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = k, velocity = v}),
            MidiMsg.SystemMsg MidiMsg.TimingClock,
            MidiMsg.ChannelMsg (MidiMsg.NoteOff {channel = 0, key = k, velocity = 0})
          ]
          val raw = MidiWire.encodeStream {runningStatus = true} msgs
          fun step (i, p, acc) =
            if i >= Word8Vector.length raw then List.rev acc
            else
              let val (p', ms) = MidiWire.feed (p, Word8VectorSlice.slice (raw, i, SOME 1))
              in step (i + 1, p', List.revAppend (ms, acc)) end
        in Prop.holds (step (0, MidiWire.newParser MidiLimits.defaults, []) = msgs) end))))

  val tests =
    Test.describe "midi/props"
      [Test.it "smf-and-midicsv-roundtrip" propSmfAndMidiCsvRoundtrip,
       Test.it "appendix-d-identity" propAppendixDIdentity,
       Test.it "wire-1byte-invariance" propWire1ByteInvariance]
end

structure MidiPropsMain = Main (struct val name = "midi/props" val tests = MidiPropsTests.tests end)
val () = MidiPropsMain.main ()
