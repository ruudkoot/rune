(* Encode and decode 5.1 surround 24-bit audio in both Native FLAC and RFC 9639
   section 10 Ogg FLAC (.oga) over lib/ogg with WAVEFORMATEXTENSIBLE_CHANNEL_MASK. *)
structure OggFlacAndSurround =
struct
  fun main () =
    let
      val s51 = Audio.tabulate {frames = 512, sampleRate = 48000, format = Audio.S24, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (i, c) => 0.4 * Math.sin (2.0 * Math.pi * (200.0 + Real.fromInt c * 75.0) * Real.fromInt i / 48000.0))
      val oggB = Flac.encodeWith {
        container = Flac.OggFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = true,
        metadata = {vorbisComment = SOME {vendor = "Rune", comments = [("TITLE", "Surround 5.1")]}, seekTable = [], pictures = [], cuesheet = NONE, applications = [], paddingBytes = 0, rawBlocks = []}
      } s51
      val doc = Flac.decodeDocumentWithLimits Flac.strictLimits oggB
    in
      if #container (#header doc) <> Flac.OggFlac
         orelse Audio.channelLayout (#audio doc) <> Audio.Surround51
         orelse Audio.toCompactBytes (#audio doc) <> Audio.toCompactBytes s51 then
        raise Fail "ogg_flac_and_surround: verification failed"
      else
        print ("flac/ogg_flac_and_surround: ogaBytes=" ^ Int.toString (Word8Vector.length oggB) ^ " layout=5.1 bitExact=true\n")
    end
end

val () = OggFlacAndSurround.main ()
