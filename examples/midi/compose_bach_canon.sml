(* Compose a 2-voice polyphonic canon with exact Rational.t durations via
   MidiBuild and export SMF, RIFF-RMID, midicsv, and MMA MIDI-XML. *)
structure ComposeBachCanon =
struct
  fun main () =
    let
      val subject = MidiBuild.seq [
        MidiBuild.note (60, 96, MidiBuild.quarter),
        MidiBuild.note (62, 92, MidiBuild.eighth),
        MidiBuild.note (64, 96, MidiBuild.eighth),
        MidiBuild.note (65, 94, MidiBuild.quarter),
        MidiBuild.note (67, 100, MidiBuild.quarter)
      ]
      val smf = MidiBuild.buildSmf {
        ppqn = 480, bpm = 108.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Soprano", channel = 0, program = SOME 6, music = MidiBuild.loop (2, subject)},
          {name = "Alto", channel = 1, program = SOME 40, music = MidiBuild.seq [MidiBuild.rest MidiBuild.half, subject]}
        ]
      }
      val midB = MidiSmf.encodeBytes MidiSmf.defaultWriteOptions smf
      val csv = MidiText.toMidiCsv smf
      val xmlStr = Xml.toString (MidiText.toXml smf)
    in
      if length (MidiEdit.allNotes smf) <> 15 then
        raise Fail "compose_bach_canon: expected 15 notes"
      else
        print ("midi/compose_bach_canon: smf=" ^ Int.toString (Word8Vector.length midB) ^ "B"
               ^ " midicsv=" ^ Int.toString (String.size csv) ^ "B"
               ^ " xml=" ^ Int.toString (String.size xmlStr) ^ "B\n")
    end
end

val () = ComposeBachCanon.main ()
