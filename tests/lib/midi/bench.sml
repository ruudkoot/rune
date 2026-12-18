(* libraries: test/unit rational midi *)
(* Deterministic micro-benchmark for lib/midi: compose, encode/parse SMF,
   surgical transpose/quantize, MIDI 2.0 Clip convert, and midicsv
   (docs/plans/lib/midi.md, M10). *)
structure MidiBench =
struct
  val check = Expect.that

  fun benchPipeline () =
    let
      val piece = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Piano", channel = 0, program = SOME 0,
           music = MidiBuild.loop (8, MidiBuild.arpeggio ([60, 64, 67, 72], 96, MidiBuild.eighth))}
        ]
      }
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val bytes = MidiSmf.encodeBytes MidiSmf.defaultWriteOptions piece
              val parsed = MidiSmf.parseBytes MidiSmf.strictParseOptions bytes
              val tr = MidiEdit.transpose {semitones = 2, skipPercussion = true} parsed
              val clip = Midi2.smfToClip {upgradeToMidi2 = true} tr
              val clipB = Midi2.encodeClipBytes clip
              val _ = MidiText.toMidiCsv tr
            in
              if Word8Vector.length clipB < 32 then ok := false else ();
              lp (k - 1)
            end
      val () = lp 25
    in
      check ("25x SMF encode/parse + surgical transpose + MIDI 2.0 Clip + midicsv pipeline", !ok)
    end

  val tests = Test.describe "midi/bench" [Test.it "midi-pipeline-25x" benchPipeline]
end

structure MidiBenchMain = Main (struct val name = "midi/bench" val tests = MidiBench.tests end)
val () = MidiBenchMain.main ()
