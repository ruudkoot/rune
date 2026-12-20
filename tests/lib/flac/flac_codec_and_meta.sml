(* libraries: test/unit binary ogg audio flac *)
(* Unit tests for lib/flac: RFC 9639 levels 0..8, 8/12/16/20/24/32-bit,
   Mono/Stereo/5.1/7.1, all 7 metadata blocks, Ogg FLAC, surgical
   updateMetadata, and FlacStream seeking (docs/plans/lib/flac.md, M2-M7). *)
structure FlacCodecAndMetaTests =
struct
  val check = Expect.that

  fun testBitDepthsChannelsAndLevels () =
    let
      val s16 = Audio.tabulate {frames = 2048, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.65 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 442.0) * Real.fromInt i / 48000.0))
      val s8 = AudioConvert.convertFormat Audio.S8 s16
      val s24 = AudioConvert.convertFormat Audio.S24 s16
      val s32 = AudioConvert.convertFormat Audio.S32 s16
      val s51 = Audio.tabulate {frames = 512, sampleRate = 48000, format = Audio.S24, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (i, c) => 0.4 * Math.sin (Real.fromInt (i + c * 17) * 0.03))
      val s71 = Audio.tabulate {frames = 256, sampleRate = 44100, format = Audio.S16, layout = Audio.Surround71, packing = Audio.Interleaved}
        (fn (i, c) => 0.35 * Math.cos (Real.fromInt (i + c * 13) * 0.04))

      fun rtStrict lvl a =
        let val b = Flac.encodeWith {container = Flac.NativeFlac, level = lvl, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true, verify = true, metadata = Flac.defaultMetadata} a
        in Audio.toCompactBytes (Flac.decodeWithLimits Flac.strictLimits b) = Audio.toCompactBytes a end

      (* Bug #13: Full-scale 32-bit PCM alternating extreme samples (residuals exceed 31-bit int) *)
      val s32Ext = Audio.tabulate {frames = 256, sampleRate = 48000, format = Audio.S32, layout = Audio.Mono, packing = Audio.Interleaved}
        (fn (i, _) => if i mod 2 = 0 then 0.999999 else ~0.999999)

      (* Non-byte-multiple 12-bit and 20-bit FLAC streams *)
      val flac12 = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 12, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} s16
      val h12 = Flac.inspectHeader flac12
      val flac20 = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 20, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} s24
      val h20 = Flac.inspectHeader flac20

      (* Ogg FLAC roundtrip *)
      val oggB = Flac.encodeWith {container = Flac.OggFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} s51
      val oggDoc = Flac.decodeDocumentWithLimits Flac.strictLimits oggB
    in
      check ("Bit-exact lossless roundtrip across S8/S16/S24/S32, Mono/Stereo/5.1/7.1, and levels 0/3/5/8",
             rtStrict 0 s16 andalso rtStrict 3 s16 andalso rtStrict 5 s16 andalso rtStrict 8 s16
             andalso rtStrict 5 s8 andalso rtStrict 5 s24 andalso rtStrict 5 s32
             andalso rtStrict 0 s32Ext andalso rtStrict 5 s32Ext
             andalso rtStrict 5 s51 andalso rtStrict 5 s71);
      check ("12-bit & 20-bit non-byte-aligned FLAC streams and RFC 9639 Ogg FLAC 5.1 roundtrip strictly",
             #bitsPerSample (#streamInfo h12) = 12
             andalso #bitsPerSample (#streamInfo h20) = 20
             andalso #container (#header oggDoc) = Flac.OggFlac
             andalso Audio.channelLayout (#audio oggDoc) = Audio.Surround51
             andalso Audio.toCompactBytes (#audio oggDoc) = Audio.toCompactBytes s51)
    end

  fun testAllMetadataSurgicalUpdateAndSeek () =
    let
      val clip = Audio.tabulate {frames = 4096, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * (if c = 0 then 330.0 else 660.0) * Real.fromInt i / 48000.0))
      val vc : Ogg.vorbis_comment = {vendor = "Rune Test", comments = [("TITLE", "Etude"), ("ARTIST", "Rune")]}
      val pic : Flac.picture = {
        pictureType = 3, mimeType = "image/png", description = "Front Cover",
        width = 64, height = 64, colorDepth = 24, indexedColors = 0,
        data = Byte.stringToBytes "fake-png-bytes"
      }
      val cue : Flac.cuesheet = {
        mediaCatalogNumber = "1234567890123", leadInSamples = IntInf.fromInt 88200, isCompactDisc = true,
        tracks = [{offset = IntInf.fromInt 0, number = 1, isrc = "USRC17607839", isAudio = true, preEmphasis = false,
                   indices = [{offset = IntInf.fromInt 0, number = 1}]}]
      }
      val app : Flac.application_block = {id = "riff", data = Byte.stringToBytes "chunk"}
      val meta : Flac.metadata = {
        vorbisComment = SOME vc, seekTable = [], pictures = [pic], cuesheet = SOME cue,
        applications = [app], paddingBytes = 64, rawBlocks = []
      }
      val flacB = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = SOME 1024, bitsPerSample = NONE, emitSeekTable = true, verify = true, metadata = meta} clip
      val doc = Flac.decodeDocumentWithLimits Flac.strictLimits flacB
      val mOut = #metadata doc

      (* Surgical updateMetadata must keep encoded audio bytes identical *)
      val updMeta : Flac.metadata = {
        vorbisComment = SOME (Ogg.setTag ("TITLE", "Updated Etude", vc)),
        seekTable = #seekTable mOut, pictures = [], cuesheet = NONE, applications = [], paddingBytes = 16, rawBlocks = []
      }
      val updB = Flac.updateMetadata {bytes = flacB, metadata = updMeta}
      val updDoc = Flac.decodeDocumentWithLimits Flac.strictLimits updB

      (* FlacStream seekToSample exact mid-frame seek! *)
      val tmpP = OS.FileSys.tmpName ()
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = SOME 1024, bitsPerSample = NONE, emitSeekTable = true, verify = false, metadata = Flac.defaultMetadata} tmpP clip
      val r = FlacStream.openReader Flac.strictLimits tmpP
      val () = FlacStream.seekToSample (r, IntInf.fromInt 1500)
      val tail1 = Option.valOf (FlacStream.readFrame r)
      val () = FlacStream.closeReader r
      val () = OS.FileSys.remove tmpP
      val expSlice = Audio.cropFrames (clip, {start = 1500, length = Audio.frameCount tail1})
      (* B7 & API alignment: writeAtomic, updateMetadataFile, decodeFileWithLimits bounded read *)
      val tmpP2 = OS.FileSys.tmpName () ^ ".flac"
      val () = Flac.writeAtomic tmpP2 clip
      val () = Flac.updateMetadataFile (fn _ => updMeta) tmpP2
      val doc2 = Flac.decodeDocumentFile tmpP2
      val tightFlacLim : Flac.limits = {
        mode = Flac.Strict, verifyMd5 = true, maxChannels = 2, maxSampleRate = 48000,
        maxBlockSize = 64, maxTotalSamples = 1, maxDataBytes = 4, maxMetadataBytes = 4, maxMetadataBlocks = 2
      }
      val flacBoundedRej =
        (ignore (Flac.decodeFileWithLimits tightFlacLim tmpP2); false)
        handle Flac.FlacError {code = Flac.LimitExceeded, ...} => true | _ => false
      val () = (OS.FileSys.remove tmpP2 handle _ => ())
      (* Bug A & B: malformed VorbisComment wraps Ogg.OggError as FlacError; maxDataBytes enforced pre-alloc *)
      val flacSmallLim : Flac.limits = {
        mode = Flac.Lenient, verifyMd5 = false, maxChannels = 8, maxSampleRate = 655350,
        maxBlockSize = 65535, maxTotalSamples = 1000000, maxDataBytes = 64,
        maxMetadataBytes = 1048576, maxMetadataBlocks = 64
      }
      val pcmBytesRej =
        (ignore (Flac.decodeDocumentWithLimits flacSmallLim (Flac.encode clip)); false)
        handle Flac.FlacError {code = Flac.LimitExceeded, ...} => true | _ => false
      val validSmall = Flac.encode (Audio.silence {frames = 32, sampleRate = 48000, format = Audio.S16, layout = Audio.Mono, packing = Audio.Interleaved})
      (* Splice truncated type-4 VORBIS_COMMENT block right after STREAMINFO (42 bytes) *)
      val badVcStream = Word8Vector.concat [
        Word8Vector.tabulate (42, fn i =>
          if i = 4 then 0w0 else Word8Vector.sub (validSmall, i)),
        Word8Vector.fromList [0wx84, 0w0, 0w0, 0w2, 0w0, 0w0]
      ]
      val badVcWrapped =
        (ignore (Flac.inspectHeader badVcStream); false)
        handle Flac.FlacError _ => true
    in
      check ("All 7 FLAC metadata blocks (STREAMINFO, PADDING, APPLICATION, SEEKTABLE, VORBIS_COMMENT, CUESHEET, PICTURE) roundtrip",
             #vorbisComment mOut = SOME vc
             andalso length (#seekTable mOut) = 4
             andalso #pictures mOut = [pic]
             andalso #cuesheet mOut = SOME cue
             andalso #applications mOut = [app]
             andalso #paddingBytes mOut = 64);
      check ("Surgical updateMetadata updates Vorbis Comment while preserving audio bit-for-bit",
             Option.map (fn v => Ogg.findTag ("TITLE", v)) (#vorbisComment (#metadata updDoc)) = SOME (SOME "Updated Etude")
             andalso Audio.toCompactBytes (#audio updDoc) = Audio.toCompactBytes clip);
      check ("FlacStream seekToSample(1500) using SEEKTABLE returns exact bit-identical samples from frame 1500",
             Audio.frameCount tail1 = 548
             andalso Audio.toCompactBytes tail1 = Audio.toCompactBytes expSlice);
      check ("B7 & API: Flac writeAtomic, curried updateMetadataFile, and decodeFileWithLimits bounded read",
             Option.map (fn v => Ogg.findTag ("TITLE", v)) (#vorbisComment (#metadata doc2)) = SOME (SOME "Updated Etude")
             andalso flacBoundedRej);
      check ("Flac wraps Ogg.OggError in VorbisComment and enforces maxDataBytes pre-allocation",
             pcmBytesRej andalso badVcWrapped)
    end

  val tests =
    Test.describe "flac/flac_codec_and_meta"
      [Test.it "bit-depths-channels-and-levels" testBitDepthsChannelsAndLevels,
       Test.it "all-metadata-surgical-update-and-seek" testAllMetadataSurgicalUpdateAndSeek]
end

structure FlacCodecAndMetaMain = Main (struct val name = "flac/flac_codec_and_meta" val tests = FlacCodecAndMetaTests.tests end)
val () = FlacCodecAndMetaMain.main ()
