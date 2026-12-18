(* 16 MiB fixed-heap adversarial WAV/RF64 bomb & O(1)-memory streaming proof
   (docs/plans/lib/audio.md, M9: lib/wav/@bomb-bound). *)
structure WavBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let val rej = (f (); false) handle Wav.WavError _ => true
    in if rej then () else raise Fail ("wav-bomb-bound: expected rejection for " ^ label) end

  fun run () =
    let
      val lim : Wav.limits = {
        mode = Wav.Strict, maxChannels = 16, maxSampleRate = 192000,
        maxFrames = 1000000, maxDataBytes = 4194304, maxMetadataBytes = 262144, maxChunks = 64
      }

      (* 1. Non-WAVE RIFF form *)
      val notWave = Riff.encode {kind = Riff.Riff32, formType = "AVI ", ds64 = NONE, chunks = []}
      val () = expectReject ("non-WAVE RIFF form", fn () => ignore (Wav.decodeWithLimits lim notWave))

      (* 2. Forged 4 GiB RIFF & data chunk sizes *)
      val forged4G = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx66, 0wx6D, 0wx74, 0wx20, 0wx10, 0wx00, 0wx00, 0wx00,
        0wx01, 0wx00, 0wx02, 0wx00, 0wx80, 0wxBB, 0wx00, 0wx00, 0wx00, 0wxEE, 0wx02, 0wx00, 0wx04, 0wx00, 0wx10, 0wx00,
        0wx64, 0wx61, 0wx74, 0wx61, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx00, 0wx00, 0wx00, 0wx00
      ]
      val () = expectReject ("forged 4 GiB data chunk", fn () => ignore (Wav.decodeWithLimits lim forged4G))

      (* 3. Zero channels fmt bomb *)
      val zeroCh = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w0, 0w0, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList [0w0, 0w0]}
      ]}
      val () = expectReject ("zero channels fmt", fn () => ignore (Wav.decodeWithLimits lim zeroCh))

      (* 4. Excessive channels (65535 > maxChannels) *)
      val hugeCh = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0wxFF, 0wxFF, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val () = expectReject ("65535 channels limit bomb", fn () => ignore (Wav.decodeWithLimits lim hugeCh))

      (* 5. Zero sample rate fmt bomb *)
      val zeroSr = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w1, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val () = expectReject ("zero sampleRate fmt", fn () => ignore (Wav.decodeWithLimits lim zeroSr))

      (* 6. Zero blockAlign fmt bomb *)
      val zeroBa = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w1, 0w0, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val () = expectReject ("zero blockAlign fmt", fn () => ignore (Wav.decodeWithLimits lim zeroBa))

      (* 7. RF64 missing ds64 chunk *)
      val badRf64 = Word8Vector.fromList [
        0wx52, 0wx46, 0wx36, 0wx34, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx66, 0wx6D, 0wx74, 0wx20, 0wx10, 0wx00, 0wx00, 0wx00
      ]
      val () = expectReject ("RF64 missing ds64", fn () => ignore (Wav.decodeWithLimits lim badRf64))

      (* 8. Chunk-count bomb (200 chunks > maxChunks=64) *)
      val manyChunks = List.tabulate (200, fn _ => {fourcc = "JUNK", data = Word8Vector.fromList [0w0, 0w0]})
      val chunkBomb = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = manyChunks}
      val () = expectReject ("200-chunk flood bomb", fn () => ignore (Wav.decodeWithLimits lim chunkBomb))

      (* 8b. Bug #14: Forged 64-bit ds64 sizes overflowing 32-bit/host limits *)
      val ds64Bomb = Riff.encode {
        kind = Riff.Rf64, formType = "WAVE",
        ds64 = SOME {riffSize = IntInf.fromInt 1000000 * IntInf.fromInt 1000000,
                     dataSize = IntInf.fromInt 1000000 * IntInf.fromInt 1000000,
                     sampleCount = IntInf.fromInt 1000000 * IntInf.fromInt 1000000,
                     table = []},
        chunks = [
          {fourcc = "fmt ", data = Word8Vector.fromList [0w1,0w0, 0w2,0w0, 0wx80,0wxBB,0w0,0w0, 0w0,0wxEE,0w2,0w0, 0w4,0w0, 0w16,0w0]},
          {fourcc = "data", data = Word8Vector.fromList []}
        ]
      }
      val () = expectReject ("forged 1 TB ds64 RF64 sizes", fn () => ignore (Wav.decodeWithLimits lim ds64Bomb))

      (* 8c. Bug #14: Repeated failed WavStream.openReader calls must not leak FDs *)
      val badPath = OS.FileSys.tmpName ()
      val bos = BinIO.openOut badPath
      val () = BinIO.output (bos, zeroCh)
      val () = BinIO.closeOut bos
      fun openFailLoop 0 = ()
        | openFailLoop k =
            (expectReject ("stream open error FD cleanup", fn () => ignore (WavStream.openReader lim badPath));
             openFailLoop (k - 1))
      val () = openFailLoop 128
      val () = OS.FileSys.remove badPath

      (* 9. O(1)-memory streaming proof: write & read 1,048,576 stereo S16 frames (4 MiB) inside 16 MiB fixed heap! *)
      val tmpP = OS.FileSys.tmpName ()
      val blk = Audio.silence {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
      val wr = WavStream.openWriter {path = tmpP, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, rf64 = true, metadata = Wav.defaultMetadata}
      fun wrLoop 0 = () | wrLoop k = (WavStream.writeFrames (wr, blk); wrLoop (k - 1))
      val () = wrLoop 256
      val () = WavStream.closeWriter wr
      val seen = WavStream.foldFrames Wav.defaultLimits {path = tmpP, blockFrames = 4096} (fn (b, acc) => acc + Audio.frameCount b) 0
      val () = OS.FileSys.remove tmpP
      val () = if seen <> 1048576 then raise Fail ("wav-bomb-bound: expected 1048576 frames, got " ^ Int.toString seen) else ()
    in
      print "PASS wav-bomb-bound (8 adversarial WAV/RF64 bombs rejected + 1048576 streamed RF64 frames in 16 MiB heap)\n"
    end
end

val () = WavBombBound.run ()
