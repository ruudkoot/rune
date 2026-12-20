(* 16 MiB fixed-heap adversarial WAV/RF64 bomb & O(1)-memory streaming proof
   (docs/plans/lib/audio.md, M9: lib/wav/@bomb-bound). *)
structure WavBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn Wav.WavError _ => true | _ => false
    }

  fun run () =
    let
      val lim : Wav.limits = {
        mode = Wav.Strict, maxChannels = 16, maxSampleRate = 192000,
        maxFrames = 1000000, maxDataBytes = 4194304, maxMetadataBytes = 262144, maxChunks = 64
      }

      val notWave = Riff.encode {kind = Riff.Riff32, formType = "AVI ", ds64 = NONE, chunks = []}
      val forged4G = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx66, 0wx6D, 0wx74, 0wx20, 0wx10, 0wx00, 0wx00, 0wx00,
        0wx01, 0wx00, 0wx02, 0wx00, 0wx80, 0wxBB, 0wx00, 0wx00, 0wx00, 0wxEE, 0wx02, 0wx00, 0wx04, 0wx00, 0wx10, 0wx00,
        0wx64, 0wx61, 0wx74, 0wx61, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx00, 0wx00, 0wx00, 0wx00
      ]
      val zeroCh = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w0, 0w0, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList [0w0, 0w0]}
      ]}
      val hugeCh = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0wxFF, 0wxFF, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val zeroSr = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w1, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w2, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val zeroBa = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w0, 0w1, 0w0, 0wx80, 0wxBB, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w16, 0w0]},
        {fourcc = "data", data = Word8Vector.fromList []}
      ]}
      val badRf64 = Word8Vector.fromList [
        0wx52, 0wx46, 0wx36, 0wx34, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx66, 0wx6D, 0wx74, 0wx20, 0wx10, 0wx00, 0wx00, 0wx00
      ]
      val manyChunks = List.tabulate (200, fn _ => {fourcc = "JUNK", data = Word8Vector.fromList [0w0, 0w0]})
      val chunkBomb = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = manyChunks}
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

      fun testOpenFailNoFdLeak () =
        let
          val badPath = OS.FileSys.tmpName ()
          val ok =
            let
              val bos = BinIO.openOut badPath
              val () = (BinIO.output (bos, zeroCh); BinIO.closeOut bos)
                handle ex => (BinIO.closeOut bos; raise ex)
              fun openFailLoop 0 = true
                | openFailLoop k =
                    checkReject ("stream open error FD cleanup", fn () => WavStream.openReader lim badPath)
                    andalso openFailLoop (k - 1)
            in
              openFailLoop 128
            end
            handle ex => ((OS.FileSys.remove badPath handle _ => ()); raise ex)
          val () = OS.FileSys.remove badPath handle _ => ()
        in
          ok
        end

      fun testStreamRf64 () =
        let
          val tmpP = OS.FileSys.tmpName ()
          val seen =
            let
              val blk = Audio.silence {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
              val wr = WavStream.openWriter {path = tmpP, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, rf64 = true, metadata = Wav.defaultMetadata}
              fun wrLoop 0 = () | wrLoop k = (WavStream.writeFrames (wr, blk); wrLoop (k - 1))
              val () = wrLoop 256
              val () = WavStream.closeWriter wr
            in
              WavStream.foldFrames Wav.defaultLimits {path = tmpP, blockFrames = 4096} (fn (b, acc) => acc + Audio.frameCount b) 0
            end
            handle ex => ((OS.FileSys.remove tmpP handle _ => ()); raise ex)
          val () = OS.FileSys.remove tmpP handle _ => ()
        in
          seen = 1048576
        end
      fun testBoundedFileRead20M () =
        let
          val tmpP = OS.FileSys.tmpName ()
          val chunk64k = Word8Vector.tabulate (65536, fn _ => 0w0)
          fun write20M () =
            let
              val os = BinIO.openOut tmpP
              fun lp 0 = () | lp k = (BinIO.output (os, chunk64k); lp (k - 1))
            in
              (lp 320; BinIO.closeOut os)
              handle ex => ((BinIO.closeOut os handle _ => ()); raise ex)
            end
          val tightLim : Wav.limits = {
            mode = Wav.Strict, maxChannels = 2, maxSampleRate = 48000,
            maxFrames = 1024, maxDataBytes = 4096, maxMetadataBytes = 1024, maxChunks = 16
          }
          val ok =
            (write20M ();
             BombHarness.expectReject {
               name = "wav-20mib-bounded-file",
               run = fn () => Wav.decodeFileWithLimits tightLim tmpP,
               isExpected = fn Wav.WavError {code = Wav.LimitExceeded, ...} => true | _ => false
             })
            handle ex => ((OS.FileSys.remove tmpP handle _ => ()); raise ex)
          val () = OS.FileSys.remove tmpP handle _ => ()
        in
          ok
        end
    in
      BombHarness.runSuite {
        suite = "wav-bomb-bound",
        checks = [
          ("non-wave-riff", fn () => checkReject ("non-WAVE RIFF form", fn () => Wav.decodeWithLimits lim notWave)),
          ("forged-4gib-data", fn () => checkReject ("forged 4 GiB data chunk", fn () => Wav.decodeWithLimits lim forged4G)),
          ("zero-channels-fmt", fn () => checkReject ("zero channels fmt", fn () => Wav.decodeWithLimits lim zeroCh)),
          ("65535-channels-bomb", fn () => checkReject ("65535 channels limit bomb", fn () => Wav.decodeWithLimits lim hugeCh)),
          ("zero-samplerate-fmt", fn () => checkReject ("zero sampleRate fmt", fn () => Wav.decodeWithLimits lim zeroSr)),
          ("zero-blockalign-fmt", fn () => checkReject ("zero blockAlign fmt", fn () => Wav.decodeWithLimits lim zeroBa)),
          ("rf64-missing-ds64", fn () => checkReject ("RF64 missing ds64", fn () => Wav.decodeWithLimits lim badRf64)),
          ("200-chunk-flood", fn () => checkReject ("200-chunk flood bomb", fn () => Wav.decodeWithLimits lim chunkBomb)),
          ("forged-1tb-ds64", fn () => checkReject ("forged 1 TB ds64 RF64 sizes", fn () => Wav.decodeWithLimits lim ds64Bomb)),
          ("stream-open-fd-cleanup", testOpenFailNoFdLeak),
          ("stream-1048576-rf64-frames", testStreamRf64),
          ("wav-bounded-file-read", testBoundedFileRead20M)
        ]
      }
    end
end

val () = WavBombBound.run ()
