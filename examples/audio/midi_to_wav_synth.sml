(* Pure-SML bridge between lib/midi and lib/audio + lib/wav: compose a melody
   with MidiBuild, evaluate exact timestamps via MidiTimeline, synthesize into
   Audio.Buffer, attach smpl/inst MIDI metadata, and write a playable WAV. *)
structure MidiToWavSynth =
struct
  fun main () =
    let
      val smf = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [{name = "Synth", channel = 0, program = SOME 0,
                   music = MidiBuild.seq [
                     MidiBuild.note (60, 100, MidiBuild.eighth),
                     MidiBuild.note (64, 100, MidiBuild.eighth),
                     MidiBuild.note (67, 100, MidiBuild.eighth),
                     MidiBuild.note (72, 110, MidiBuild.quarter)
                   ]}]
      }
      val tl = MidiTimeline.fromSmf smf
      val notes = MidiEdit.allNotes smf
      val sr = 22050
      val totalFrames = Audio.timeToFrame (sr, MidiTimeline.durationSeconds tl + 0.05)
      val buf = Audio.Buffer.create {frames = totalFrames, sampleRate = sr, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
      val () = List.app (fn nt =>
        let
          val f0 = Audio.timeToFrame (sr, MidiTimeline.tickToSeconds (tl, #onTick nt))
          val f1 = Int.min (totalFrames, Audio.timeToFrame (sr, MidiTimeline.tickToSeconds (tl, IntInf.+ (#onTick nt, #durationTicks nt))))
          val hz = MidiTimeline.noteToHz {a4Hz = 440.0, tuning = NONE} (#key nt)
          val amp = 0.25 * Real.fromInt (#onVelocity nt) / 127.0
          val len = Int.max (1, f1 - f0)
          fun lp i =
            if i >= len then ()
            else
              let
                val t = Real.fromInt i / Real.fromInt sr
                val env = Real.min (1.0, Real.fromInt i / 120.0) * Real.min (1.0, Real.fromInt (len - i) / 200.0)
                val s = amp * env * (Math.sin (2.0 * Math.pi * hz * t) + 0.35 * Math.sin (4.0 * Math.pi * hz * t))
                val idx = f0 + i
              in
                Audio.Buffer.setSampleF64 (buf, idx, 0, Audio.Buffer.getSampleF64 (buf, idx, 0) + s);
                Audio.Buffer.setSampleF64 (buf, idx, 1, Audio.Buffer.getSampleF64 (buf, idx, 1) + s);
                lp (i + 1)
              end
        in lp 0 end) notes
      val audio = AudioConvert.convertFormat Audio.S16 (AudioConvert.normalizePeak {targetDbfs = ~3.0} (Audio.Buffer.snapshot buf))
      val wavBytes = Wav.encodeWith {
        container = NONE, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = true,
        metadata = {
          info = SOME {name = SOME "MIDI Synth Arpeggio", artist = SOME "Rune", product = NONE, created = NONE, comment = NONE, genre = NONE, software = SOME "lib/midi + lib/wav", copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []},
          bext = NONE, cues = [],
          sampler = SOME {manufacturer = 0, product = 0, samplePeriodNs = 45351, midiUnityNote = 60, midiPitchFraction = 0w0, smpteFormat = 0, smpteOffset = 0, loops = []},
          instrument = NONE, peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
        }
      } audio
    in
      if Audio.rms audio < 0.05 orelse Word8Vector.length wavBytes < 10000 then
        raise Fail "midi_to_wav_synth: verification failed"
      else
        print ("audio/midi_to_wav_synth: notes=" ^ Int.toString (length notes)
               ^ " wavBytes=" ^ Int.toString (Word8Vector.length wavBytes)
               ^ " peak=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (Audio.peakDbfs audio) ^ "dBFS\n")
    end
end

val () = MidiToWavSynth.main ()
