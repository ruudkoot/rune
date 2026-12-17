(* Author an EBU Tech 3285 Broadcast Wave (bext v2 + R128 loudness), LIST/INFO,
   cue + labl regions, and smpl/inst MIDI loop chunks, then surgically update
   metadata without re-encoding raw PCM audio samples. *)
structure BwfMetadataUpdate =
struct
  fun main () =
    let
      val clip = Audio.tabulate {frames = 2400, sampleRate = 48000, format = Audio.S24, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * 440.0 * Real.fromInt i / 48000.0 + Real.fromInt c))
      val origBytes = Wav.encode clip
      val bext : Wav.bext = {
        description = "Broadcast Studio Master", originator = "Rune Audio",
        originatorReference = "RUNE-BWF-001", originationDate = "2026-12-16", originationTime = "09:30:00",
        timeReference = IntInf.fromInt 0, version = 2,
        umid = Word8Vector.tabulate (64, fn _ => 0w0),
        loudnessValue = SOME ~1400, loudnessRange = SOME 500, maxTruePeakLevel = SOME ~100,
        maxMomentaryLoudness = SOME ~1200, maxShortTermLoudness = SOME ~1300,
        codingHistory = "A=PCM,F=48000,W=24,M=stereo,T=Rune\r\n"
      }
      val meta : Wav.metadata = {
        info = SOME {name = SOME "Broadcast Take 1", artist = SOME "Rune Ensemble", product = NONE, created = SOME "2026-12-16", comment = NONE, genre = SOME "Classical", software = SOME "lib/wav", copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []},
        bext = SOME bext,
        cues = [{id = 1, position = 480, dataChunkId = "data", chunkStart = 0, blockStart = 0, sampleOffset = 480, label = SOME "Chorus", note = NONE, sampleLength = SOME 960}],
        sampler = SOME {manufacturer = 0, product = 0, samplePeriodNs = 20833, midiUnityNote = 69, midiPitchFraction = 0w0, smpteFormat = 0, smpteOffset = 0, loops = [{id = 1, loopType = Wav.LoopForward, startFrame = 480, endFrame = 1920, fraction = 0, playCount = 0}]},
        instrument = SOME {unshiftedNote = 69, fineTuneCents = 0, gainDb = 0, lowNote = 21, highNote = 108, lowVelocity = 1, highVelocity = 127},
        peak = SOME (Wav.computePeak clip),
        ixml = SOME "<BWFXML><PROJECT>RuneDemo</PROJECT></BWFXML>",
        axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
      }
      val updated = Wav.updateMetadata {bytes = origBytes, metadata = meta}
      val doc = Wav.decodeDocument updated
    in
      if Audio.toCompactBytes (#audio doc) <> Audio.toCompactBytes clip
         orelse not (Option.isSome (#bext (#metadata doc)))
         orelse length (#cues (#metadata doc)) <> 1 then
        raise Fail "bwf_metadata_update: verification failed"
      else
        print ("audio/bwf_metadata_update: bytes=" ^ Int.toString (Word8Vector.length updated) ^ " bextV2=true cues=1 pcmUnchanged=true\n")
    end
end

val () = BwfMetadataUpdate.main ()
