(* 16 MiB fixed-heap adversarial FLAC/Ogg bomb & O(1)-memory streaming proof
   (docs/plans/lib/flac.md, M7: lib/flac/@bomb-bound). *)
structure FlacBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn Flac.FlacError _ => true | _ => false
    }

  fun run () =
    let
      val lim : Flac.limits = {
        mode = Flac.Strict, verifyMd5 = true, maxChannels = 8, maxSampleRate = 192000,
        maxBlockSize = 16384, maxTotalSamples = 2000000, maxDataBytes = 4194304,
        maxMetadataBytes = 131072, maxMetadataBlocks = 32
      }

      val goodClip = Audio.tabulate {frames = 256, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, _) => 0.4 * Math.sin (Real.fromInt i * 0.1))
      val goodFlac = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = SOME 256, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} goodClip

      (* 5. Corrupted frame CRC-16 *)
      val badCrc16 =
        let val a = Word8Array.tabulate (Word8Vector.length goodFlac, fn i => Word8Vector.sub (goodFlac, i))
            val () = Word8Array.update (a, Word8Vector.length goodFlac - 1, Word8.xorb (Word8Array.sub (a, Word8Vector.length goodFlac - 1), 0w1))
        in Word8Array.vector a end

      (* 6. Corrupted STREAMINFO MD5 *)
      val badMd5 =
        let val a = Word8Array.tabulate (Word8Vector.length goodFlac, fn i => Word8Vector.sub (goodFlac, i))
            val () = Word8Array.update (a, 4 + 4 + 18, Word8.xorb (Word8Array.sub (a, 26), 0wxFF))
        in Word8Array.vector a end

      (* 7. Corrupted Ogg FLAC CRC-32 *)
      val goodOgg = Flac.encodeWith {container = Flac.OggFlac, level = 0, blockSize = SOME 256, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} goodClip
      val badOgg =
        let val a = Word8Array.tabulate (Word8Vector.length goodOgg, fn i => Word8Vector.sub (goodOgg, i))
            val () = Word8Array.update (a, Word8Vector.length goodOgg - 1, Word8.xorb (Word8Array.sub (a, Word8Vector.length goodOgg - 1), 0w1))
        in Word8Array.vector a end

      (* 8. Truncated frame mid-stream *)
      val truncFrame = Word8VectorSlice.vector (Word8VectorSlice.slice (goodFlac, 0, SOME (Word8Vector.length goodFlac - 10)))

      (* 9. O(1)-memory streaming proof: stream-encode & stream-decode 524,288 stereo S16 frames inside 16 MiB heap! *)
      fun testStream () =
        let
          val tmpP = OS.FileSys.tmpName ()
          val seen =
            let
              val blk = Audio.tabulate {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
                (fn (i, c) => 0.4 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 880.0) * Real.fromInt i / 48000.0))
              val wr = FlacStream.openWriter {path = tmpP, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, level = 0, blockSize = SOME 4096, metadata = Flac.defaultMetadata}
              fun wrLoop 0 = () | wrLoop k = (FlacStream.writeFrames (wr, blk); wrLoop (k - 1))
              val () = wrLoop 128
              val () = FlacStream.closeWriter wr
            in
              FlacStream.foldFrames Flac.strictLimits tmpP (fn (b, acc) => acc + Audio.frameCount b) 0
            end
            handle ex => ((OS.FileSys.remove tmpP handle _ => ()); raise ex)
          val () = OS.FileSys.remove tmpP handle _ => ()
        in
          seen = 524288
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
          val tightLim : Flac.limits = {
            mode = Flac.Strict, verifyMd5 = true, maxChannels = 2, maxSampleRate = 48000,
            maxBlockSize = 4096, maxTotalSamples = 1024, maxDataBytes = 4096,
            maxMetadataBytes = 1024, maxMetadataBlocks = 8
          }
          val ok =
            (write20M ();
             BombHarness.expectReject {
               name = "flac-20mib-bounded-file",
               run = fn () => Flac.decodeFileWithLimits tightLim tmpP,
               isExpected = fn Flac.FlacError {code = Flac.LimitExceeded, ...} => true | _ => false
             })
            handle ex => ((OS.FileSys.remove tmpP handle _ => ()); raise ex)
          val () = OS.FileSys.remove tmpP handle _ => ()
        in
          ok
        end

      (* 11. Malformed VORBIS_COMMENT block must raise FlacError, never leak OggError *)
      val badVorbisCommentFlac =
        let
          val si = Word8Vector.concat [
            Word8Vector.fromList [
              0w0, 0w16, 0w0, 0w16, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0,
              0wx0A, 0wxC4, 0wx42, 0wxF0, 0w0, 0w0, 0w0, 0w0
            ],
            Word8Vector.tabulate (16, fn _ => 0w0)
          ]
          val b0 = Word8Vector.concat [Word8Vector.fromList [0w0, 0w0, 0w0, 0w34], si]
          val b1 = Word8Vector.fromList [0wx84, 0w0, 0w0, 0w4, 0wxFF, 0wxFF, 0w0, 0w0]
        in
          Word8Vector.concat [Byte.stringToBytes "fLaC", b0, b1]
        end

      (* 12. Constant-subframe FLAC bomb: ~2.5 KB input expanding to ~94 MB PCM (> 16 MiB heap) *)
      val constFrameBombFlac =
        let
          fun crc8 (v, s, len) =
            let
              fun step (b, c) =
                let
                  fun lp (0, x) = x
                    | lp (k, x) =
                        let val hi = Word8.andb (x, 0wx80) <> 0w0
                            val x1 = Word8.<< (x, 0w1)
                        in lp (k - 1, if hi then Word8.xorb (x1, 0wx07) else x1) end
                in lp (8, Word8.xorb (c, b)) end
              fun go (i, c) =
                if i >= s + len then c
                else go (i + 1, step (Word8Vector.sub (v, i), c))
            in go (s, 0w0) end
          fun crc16Buypass v =
            let
              fun step (b, c) =
                let
                  fun lp (0, x) = x
                    | lp (k, x) =
                        let val hi = Word32.andb (x, 0wx8000) <> 0w0
                            val x1 = Word32.andb (Word32.<< (x, 0w1), 0wxFFFF)
                        in lp (k - 1, if hi then Word32.xorb (x1, 0wx8005) else x1) end
                in lp (8, Word32.xorb (c, Word32.<< (Word32.fromInt (Word8.toInt b), 0w8))) end
              val n = Word8Vector.length v
              fun go (i, c) =
                if i >= n then c
                else go (i + 1, step (Word8Vector.sub (v, i), c))
            in go (0, 0w0) end
          fun mkFrame frameNum =
            let
              val hdrBase = Word8Vector.fromList [
                0wxFF, 0wxF8, 0wx79, 0wx7C, Word8.fromInt frameNum, 0wxFF, 0wxFF
              ]
              val hCrc = crc8 (hdrBase, 0, Word8Vector.length hdrBase)
              val hdr = Word8Vector.concat [hdrBase, Word8Vector.fromList [hCrc]]
              val body = Word8Vector.concat [hdr, Word8Vector.tabulate (32, fn _ => 0w0)]
              val fCrc = crc16Buypass body
            in
              Word8Vector.concat [
                body,
                Word8Vector.fromList [
                  Word8.fromInt (Word32.toInt (Word32.>> (fCrc, 0w8))),
                  Word8.fromInt (Word32.toInt (Word32.andb (fCrc, 0wxFF)))
                ]
              ]
            end
          val si = Word8Vector.concat [
            Word8Vector.fromList [
              0w0, 0w16, 0wxFF, 0wxFF, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0,
              0wx0A, 0wxC4, 0wx4F, 0wx70, 0w0, 0w0, 0w0, 0w0
            ],
            Word8Vector.tabulate (16, fn _ => 0w0)
          ]
          val meta = Word8Vector.concat [Word8Vector.fromList [0wx80, 0w0, 0w0, 0w34], si]
        in
          Word8Vector.concat (Byte.stringToBytes "fLaC" :: meta :: List.tabulate (60, mkFrame))
        end
    in
      BombHarness.runSuite {
        suite = "flac-bomb-bound",
        checks = [
          ("wrong-signature", fn () => checkReject ("wrong signature", fn () => Flac.decodeWithLimits lim (Byte.stringToBytes "NOPE0000"))),
          ("truncated-streaminfo", fn () => checkReject ("truncated STREAMINFO", fn () => Flac.decodeWithLimits lim (Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wx80, 0wx00, 0wx00, 0wx22, 0w0, 0w0]))),
          ("10mib-metadata-bomb", fn () => checkReject ("10 MiB metadata block bomb", fn () => Flac.decodeWithLimits lim (Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wx81, 0wxA0, 0wx00, 0wx00, 0w0, 0w0]))),
          ("forbidden-metadata-127", fn () => checkReject ("forbidden metadata type 127", fn () => Flac.decodeWithLimits lim (Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wxFF, 0wx00, 0wx00, 0wx00]))),
          ("corrupted-frame-crc16", fn () => checkReject ("corrupted frame CRC-16", fn () => Flac.decodeWithLimits lim badCrc16)),
          ("corrupted-streaminfo-md5", fn () => checkReject ("corrupted STREAMINFO MD5", fn () => Flac.decodeWithLimits lim badMd5)),
          ("corrupted-ogg-crc32", fn () => checkReject ("corrupted Ogg FLAC CRC-32", fn () => Flac.decodeWithLimits lim badOgg)),
          ("truncated-flac-frame", fn () => checkReject ("truncated FLAC frame", fn () => Flac.decodeWithLimits lim truncFrame)),
          ("stream-524288-frames", testStream),
          ("flac-bounded-file-read", testBoundedFileRead20M),
          ("malformed-vorbis-comment-no-leak", fn () => checkReject ("malformed VORBIS_COMMENT", fn () => Flac.decodeDocument badVorbisCommentFlac)),
          ("constant-frame-data-bytes-bomb", fn () => checkReject ("constant-frame 94MB output bomb", fn () => Flac.decode constFrameBombFlac))
        ]
      }
    end
end

val () = FlacBombBound.run ()
