(* Stream-encode audio via FlacStream.openWriter with in-place STREAMINFO + MD5
   backpatching, then sample-accurately seekToSample and decode in O(1) memory. *)
structure StreamAndSeek =
struct
  fun main () =
    let
      val full = Audio.tabulate {frames = 8192, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 554.37) * Real.fromInt i / 48000.0))
      val tmpP = OS.FileSys.tmpName ()
      val wr = FlacStream.openWriter {path = tmpP, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, level = 5, blockSize = SOME 1024, metadata = Flac.defaultMetadata}
      val () = (
        FlacStream.writeFrames (wr, Audio.sliceFrames (full, {start = 0, length = 3000}));
        FlacStream.writeFrames (wr, Audio.sliceFrames (full, {start = 3000, length = 5192}));
        FlacStream.closeWriter wr
      )
      val r = FlacStream.openReader Flac.strictLimits tmpP
      val () = FlacStream.seekToSample (r, IntInf.fromInt 2500)
      val seg = Option.valOf (FlacStream.readFrame r)
      val () = FlacStream.closeReader r
      val rtFull = Flac.decodeFile tmpP
      val () = OS.FileSys.remove tmpP
      val expSeg = Audio.cropFrames (full, {start = 2500, length = Audio.frameCount seg})
    in
      if Audio.toCompactBytes rtFull <> Audio.toCompactBytes full
         orelse Audio.toCompactBytes seg <> Audio.toCompactBytes expSeg then
        raise Fail "stream_and_seek: verification failed"
      else
        print ("flac/stream_and_seek: streamed=8192 seekStart=2500 segFrames=" ^ Int.toString (Audio.frameCount seg) ^ " exact=true\n")
    end
end

val () = StreamAndSeek.main ()
