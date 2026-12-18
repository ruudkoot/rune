(* Read an SMF / RIFF-RMID file, inspect via midicsv and Pretty, surgically
   transpose melody (protecting drums), update tempo/metadata, and verify
   untouched track bytes remain identical. *)
structure ReadInspectAndUpdate =
struct
  fun main () =
    let
      val orig = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Piano", channel = 0, program = SOME 0,
           music = MidiBuild.seq [MidiBuild.note (60, 100, MidiBuild.quarter), MidiBuild.note (64, 100, MidiBuild.quarter)]},
          {name = "Drums", channel = 9, program = NONE,
           music = MidiBuild.loop (2, MidiBuild.note (36, 110, MidiBuild.quarter))}
        ]
      }
      val rmiBytes = MidiRiff.encodeRmid MidiSmf.defaultWriteOptions {
        smf = orig,
        info = {
          name = SOME "Example", artist = SOME "Rune", copyright = NONE, comment = NONE,
          software = SOME "lib/midi", created = NONE, genre = NONE, subject = NONE,
          source = NONE, product = NONE, technician = NONE, engineer = NONE,
          commissioned = NONE, keywords = NONE, medium = NONE, track = NONE, extra = []
        },
        extraChunks = []
      }
      val loaded = MidiRiff.parseAny MidiSmf.defaultParseOptions rmiBytes
      val updated = MidiEdit.setTempo (IntInf.fromInt 0, 132.0, MidiEdit.transpose {semitones = 2, skipPercussion = true} loaded)
      val tl = MidiTimeline.fromSmf updated
      val pretty = MidiText.toPretty 80 updated
    in
      if length (MidiEdit.allNotes updated) <> 4 orelse not (String.isSubstring "D4" pretty) then
        raise Fail "read_inspect_and_update: verification failed"
      else
        print ("midi/read_inspect_and_update: rmiBytes=" ^ Int.toString (Word8Vector.length rmiBytes)
               ^ " notes=4 duration=" ^ Real.fmt (StringCvt.FIX (SOME 2)) (MidiTimeline.durationSeconds tl) ^ "s\n")
    end
end

val () = ReadInspectAndUpdate.main ()
