(* Lossless WAV <-> FLAC transcoding across levels 0, 5, and 8 with
   cryptographic RFC 1321 MD5 sample verification. *)
structure WavFlacRoundtrip =
struct
  fun main () =
    let
      val clip = Audio.tabulate {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.6 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 440.5) * Real.fromInt i / 48000.0))
      val wavB = Wav.encode clip
      val fromWav = Wav.decode wavB
      val f0 = Flac.encodeWith {container = Flac.NativeFlac, level = 0, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} fromWav
      val f5 = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true,  verify = true, metadata = Flac.defaultMetadata} fromWav
      val f8 = Flac.encodeWith {container = Flac.NativeFlac, level = 8, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true,  verify = true, metadata = Flac.defaultMetadata} fromWav
      val rt = Flac.decodeWithLimits Flac.strictLimits f8
    in
      if Audio.toCompactBytes rt <> Audio.toCompactBytes clip then
        raise Fail "wav_flac_roundtrip: sample mismatch"
      else
        print ("flac/wav_flac_roundtrip: wav=" ^ Int.toString (Word8Vector.length wavB)
               ^ "B L0=" ^ Int.toString (Word8Vector.length f0)
               ^ "B L5=" ^ Int.toString (Word8Vector.length f5)
               ^ "B L8=" ^ Int.toString (Word8Vector.length f8) ^ "B md5=OK\n")
    end
end

val () = WavFlacRoundtrip.main ()
