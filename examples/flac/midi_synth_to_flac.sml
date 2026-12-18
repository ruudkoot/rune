(* End-to-end pure-SML bridge: compose with lib/midi, synthesize into lib/audio,
   and encode lossless 24-bit FLAC with Vorbis Comments and MD5 verification. *)
structure MidiSynthToFlac =
struct
  fun main () =
    let
      val smf = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0, timeSig = {numerator = 4, denomExp = 2}, keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [{name = "Lead", channel = 0, program = SOME 0,
                   music = MidiBuild.seq [MidiBuild.note (60, 100, MidiBuild.eighth), MidiBuild.note (64, 100, MidiBuild.eighth), MidiBuild.note (67, 100, MidiBuild.quarter)]}]
      }
      val tl = MidiTimeline.fromSmf smf
      val notes = MidiEdit.allNotes smf
      val sr = 22050
      val totalFr = Audio.timeToFrame (sr, MidiTimeline.durationSeconds tl + 0.05)
      val buf = Audio.Buffer.create {frames = totalFr, sampleRate = sr, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
      val () = List.app (fn nt =>
        let
          val f0 = Audio.timeToFrame (sr, MidiTimeline.tickToSeconds (tl, #onTick nt))
          val f1 = Int.min (totalFr, Audio.timeToFrame (sr, MidiTimeline.tickToSeconds (tl, IntInf.+ (#onTick nt, #durationTicks nt))))
          val hz = MidiTimeline.noteToHz {a4Hz = 440.0, tuning = NONE} (#key nt)
          val len = Int.max (1, f1 - f0)
          fun lp i =
            if i >= len then ()
            else
              let
                val t = Real.fromInt i / Real.fromInt sr
                val s = 0.3 * Math.sin (2.0 * Math.pi * hz * t)
                val idx = f0 + i
              in
                Audio.Buffer.setSampleF64 (buf, idx, 0, Audio.Buffer.getSampleF64 (buf, idx, 0) + s);
                Audio.Buffer.setSampleF64 (buf, idx, 1, Audio.Buffer.getSampleF64 (buf, idx, 1) + s);
                lp (i + 1)
              end
        in lp 0 end) notes
      val s24 = AudioConvert.convertFormat Audio.S24 (Audio.Buffer.snapshot buf)
      val flacB = Flac.encodeWith {
        container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 24, emitSeekTable = true, verify = true,
        metadata = {vorbisComment = SOME {vendor = "Rune", comments = [("TITLE", "MIDI to FLAC")]}, seekTable = [], pictures = [], cuesheet = NONE, applications = [], paddingBytes = 0, rawBlocks = []}
      } s24
      val rawLen = Word8Vector.length (Audio.toCompactBytes s24)
    in
      if Word8Vector.length flacB >= rawLen then
        raise Fail "midi_synth_to_flac: FLAC did not compress"
      else
        print ("flac/midi_synth_to_flac: raw24=" ^ Int.toString rawLen ^ "B flac=" ^ Int.toString (Word8Vector.length flacB) ^ "B md5=OK\n")
    end
end

val () = MidiSynthToFlac.main ()
