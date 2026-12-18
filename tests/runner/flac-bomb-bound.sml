(* 16 MiB fixed-heap adversarial FLAC/Ogg bomb & O(1)-memory streaming proof
   (docs/plans/lib/flac.md, M7: lib/flac/@bomb-bound). *)
structure FlacBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let val rej = (f (); false) handle Flac.FlacError _ => true
    in if rej then () else raise Fail ("flac-bomb-bound: expected rejection for " ^ label) end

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

      (* 1. Wrong signature *)
      val () = expectReject ("wrong signature", fn () => ignore (Flac.decodeWithLimits lim (Byte.stringToBytes "NOPE0000")))

      (* 2. Truncated STREAMINFO *)
      val () = expectReject ("truncated STREAMINFO", fn () => ignore (Flac.decodeWithLimits lim (Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wx80, 0wx00, 0wx00, 0wx22, 0w0, 0w0])))

      (* 3. Forged 10 MiB metadata block bomb (> maxMetadataBytes=128KiB) *)
      val metaBomb = Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wx81, 0wxA0, 0wx00, 0wx00, 0w0, 0w0]
      val () = expectReject ("10 MiB metadata block bomb", fn () => ignore (Flac.decodeWithLimits lim metaBomb))

      (* 4. Forbidden metadata block type 127 *)
      val type127 = Word8Vector.fromList [0wx66, 0wx4C, 0wx61, 0wx43, 0wxFF, 0wx00, 0wx00, 0wx00]
      val () = expectReject ("forbidden metadata type 127", fn () => ignore (Flac.decodeWithLimits lim type127))

      (* 5. Corrupted frame CRC-16 *)
      val badCrc16 =
        let val a = Word8Array.tabulate (Word8Vector.length goodFlac, fn i => Word8Vector.sub (goodFlac, i))
            val () = Word8Array.update (a, Word8Vector.length goodFlac - 1, Word8.xorb (Word8Array.sub (a, Word8Vector.length goodFlac - 1), 0w1))
        in Word8Array.vector a end
      val () = expectReject ("corrupted frame CRC-16", fn () => ignore (Flac.decodeWithLimits lim badCrc16))

      (* 6. Corrupted STREAMINFO MD5 *)
      val badMd5 =
        let val a = Word8Array.tabulate (Word8Vector.length goodFlac, fn i => Word8Vector.sub (goodFlac, i))
            val () = Word8Array.update (a, 4 + 4 + 18, Word8.xorb (Word8Array.sub (a, 26), 0wxFF))
        in Word8Array.vector a end
      val () = expectReject ("corrupted STREAMINFO MD5", fn () => ignore (Flac.decodeWithLimits lim badMd5))

      (* 7. Corrupted Ogg FLAC CRC-32 *)
      val goodOgg = Flac.encodeWith {container = Flac.OggFlac, level = 0, blockSize = SOME 256, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} goodClip
      val badOgg =
        let val a = Word8Array.tabulate (Word8Vector.length goodOgg, fn i => Word8Vector.sub (goodOgg, i))
            val () = Word8Array.update (a, Word8Vector.length goodOgg - 1, Word8.xorb (Word8Array.sub (a, Word8Vector.length goodOgg - 1), 0w1))
        in Word8Array.vector a end
      val () = expectReject ("corrupted Ogg FLAC CRC-32", fn () => ignore (Flac.decodeWithLimits lim badOgg))

      (* 8. Truncated frame mid-stream *)
      val truncFrame = Word8VectorSlice.vector (Word8VectorSlice.slice (goodFlac, 0, SOME (Word8Vector.length goodFlac - 10)))
      val () = expectReject ("truncated FLAC frame", fn () => ignore (Flac.decodeWithLimits lim truncFrame))

      (* 9. O(1)-memory streaming proof: stream-encode & stream-decode 524,288 stereo S16 frames inside 16 MiB heap! *)
      val tmpP = OS.FileSys.tmpName ()
      val blk = Audio.tabulate {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.4 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 880.0) * Real.fromInt i / 48000.0))
      val wr = FlacStream.openWriter {path = tmpP, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, level = 0, blockSize = SOME 4096, metadata = Flac.defaultMetadata}
      fun wrLoop 0 = () | wrLoop k = (FlacStream.writeFrames (wr, blk); wrLoop (k - 1))
      val () = wrLoop 128
      val () = FlacStream.closeWriter wr
      val seen = FlacStream.foldFrames Flac.strictLimits tmpP (fn (b, acc) => acc + Audio.frameCount b) 0
      val () = OS.FileSys.remove tmpP
      val () = if seen <> 524288 then raise Fail ("flac-bomb-bound: expected 524288 frames, got " ^ Int.toString seen) else ()
    in
      print "PASS flac-bomb-bound (8 adversarial FLAC/Ogg bombs rejected + 524288 streamed FLAC frames in 16 MiB heap)\n"
    end
end

val () = FlacBombBound.run ()
