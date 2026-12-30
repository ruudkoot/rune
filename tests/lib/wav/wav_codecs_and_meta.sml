(* libraries: test/unit binary riff audio wav *)
(* Comprehensive unit tests for lib/wav: PCM 8/12/16/24/24in32/32, IEEE F32/F64,
   ITU-T G.711 A-Law & u-Law, IMA ADPCM, MS ADPCM, WAVEFORMATEXTENSIBLE, RF64,
   BWF bext v0/v1/v2, cue/adtl, smpl, inst, PEAK, iXML/aXML/_PMX, surgical
   updateMetadata, and WavStream (docs/plans/lib/audio.md, M5-M9). *)
structure WavCodecsAndMetaTests =
struct
  val check = Expect.that

  fun testAllEncodingsAndExtensible () =
    let
      val tone = Audio.tabulate {frames = 1024, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.6 * Math.sin (2.0 * Math.pi * (if c = 0 then 440.0 else 554.37) * Real.fromInt i / 48000.0))

      val u8 = AudioConvert.convertFormat Audio.U8 tone
      val s24 = AudioConvert.convertFormat Audio.S24 tone
      val s24i32 = AudioConvert.convertFormat Audio.S24In32 tone
      val s32 = AudioConvert.convertFormat Audio.S32 tone
      val f32 = AudioConvert.convertFormat Audio.F32 tone
      val f64 = AudioConvert.convertFormat Audio.F64 tone
      val s51 = Audio.tabulate {frames = 256, sampleRate = 48000, format = Audio.S24, layout = Audio.Surround51, packing = Audio.Interleaved}
        (fn (i, c) => 0.3 * Math.sin (Real.fromInt (i + c * 11) * 0.05))

      fun exactRt a = Audio.toCompactBytes a = Audio.toCompactBytes (Wav.decode (Wav.encode a))

      val alawB = Wav.encodeWith {container = NONE, encoding = Wav.ALaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} tone
      val ulawB = Wav.encodeWith {container = NONE, encoding = Wav.MuLaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} tone
      val imaB = Wav.encodeWith {container = NONE, encoding = Wav.ImaAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} tone
      val msB = Wav.encodeWith {container = NONE, encoding = Wav.MsAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} tone
      val h51 = Wav.inspectHeader (Wav.encode s51)
      val h24i32 = Wav.inspectHeader (Wav.encode s24i32)
    in
      check ("Lossless PCM U8/S16/S24/S24In32/S32 and IEEE F32/F64 + 5.1 WAVEFORMATEXTENSIBLE roundtrips",
             exactRt u8 andalso exactRt tone andalso exactRt s24 andalso exactRt s24i32
             andalso exactRt s32 andalso exactRt f32 andalso exactRt f64 andalso exactRt s51
             andalso #extensible h51 andalso #channelLayout h51 = Audio.Surround51
             andalso #extensible h24i32 andalso #validBitsPerSample h24i32 = 24 andalso #bitsPerSample h24i32 = 32);
      check ("G.711 A-Law/u-Law, IMA ADPCM, and MS ADPCM encode/decode with high SNR and exact frameCount",
             Audio.frameCount (Wav.decode alawB) = 1024 andalso Audio.snrDb (tone, Wav.decode alawB) > 33.0
             andalso Audio.frameCount (Wav.decode ulawB) = 1024 andalso Audio.snrDb (tone, Wav.decode ulawB) > 33.0
             andalso Audio.frameCount (Wav.decode imaB) = 1024 andalso Audio.snrDb (tone, Wav.decode imaB) > 33.0
             andalso Audio.frameCount (Wav.decode msB) = 1024 andalso Audio.snrDb (tone, Wav.decode msB) > 45.0)
    end

  fun testFullMetadataSurgicalUpdateAndStream () =
    let
      val clip = Audio.tabulate {frames = 512, sampleRate = 48000, format = Audio.S24, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.75 * Math.sin (2.0 * Math.pi * 440.0 * Real.fromInt i / 48000.0 + Real.fromInt c))
      val info : Riff.info = {
        name = SOME "Master Take", artist = SOME "Rune Studio", product = SOME "Album",
        created = SOME "2026-12-16", comment = SOME "24-bit BWF", genre = SOME "Orchestral",
        software = SOME "Rune lib/wav", copyright = SOME "2026", engineer = SOME "Bob",
        technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE,
        track = SOME "1", commissioned = NONE, extra = []
      }
      val bext : Wav.bext = {
        description = "BWF v2 test recording", originator = "Rune",
        originatorReference = "RUNE-001", originationDate = "2026-12-16", originationTime = "12:34:56",
        timeReference = IntInf.fromInt 172800000, version = 2,
        umid = Word8Vector.tabulate (64, fn i => Word8.fromInt (i mod 256)),
        loudnessValue = SOME ~1400, loudnessRange = SOME 650, maxTruePeakLevel = SOME ~100,
        maxMomentaryLoudness = SOME ~1100, maxShortTermLoudness = SOME ~1250,
        codingHistory = "A=PCM,F=48000,W=24,M=stereo,T=Rune\r\n"
      }
      val cues : Wav.cue_point list = [{
        id = 1, position = 128, dataChunkId = "data", chunkStart = 0, blockStart = 0, sampleOffset = 128,
        label = SOME "Intro", note = SOME "Cue note", sampleLength = SOME 256
      }]
      val smpl : Wav.sampler = {
        manufacturer = 0, product = 0, samplePeriodNs = 20833,
        midiUnityNote = 69, midiPitchFraction = 0w0, smpteFormat = 0, smpteOffset = 0,
        loops = [{id = 1, loopType = Wav.LoopForward, startFrame = 64, endFrame = 448, fraction = 0, playCount = 0}]
      }
      val inst : Wav.instrument = {
        unshiftedNote = 69, fineTuneCents = 0, gainDb = 0, lowNote = 21, highNote = 108, lowVelocity = 1, highVelocity = 127
      }
      val meta : Wav.metadata = {
        info = SOME info, bext = SOME bext, cues = cues, sampler = SOME smpl, instrument = SOME inst,
        peak = NONE, ixml = SOME "<BWFXML><PROJECT>Rune</PROJECT></BWFXML>",
        axml = SOME "<ebuCoreMain/>", xmp = SOME (Byte.stringToBytes "<x:xmpmeta/>"),
        id3 = SOME (Byte.stringToBytes "ID3dummy"),
        rawChunks = [{fourcc = "XUSR", data = Byte.stringToBytes "preserved"}]
      }

      val wavB = Wav.encodeWith {container = SOME Wav.Rf64Wave, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = true, metadata = meta} clip
      val doc = Wav.decodeDocument wavB
      val mOut = #metadata doc

      (* Surgical updateMetadata must leave raw data bytes byte-for-byte identical *)
      val newMeta : Wav.metadata = {
        info = SOME {name = SOME "Updated Title", artist = #artist info, product = NONE, created = NONE, comment = NONE, genre = NONE, software = NONE, copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []},
        bext = #bext mOut, cues = [], sampler = NONE, instrument = NONE, peak = NONE,
        ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
      }
      val updB = Wav.updateMetadata {bytes = wavB, metadata = newMeta}
      val updDoc = Wav.decodeDocument updB

      (* WavStream write + read for both RIFF and RF64 *)
      val p1 = OS.FileSys.tmpName ()
      val w1 = WavStream.openWriter {path = p1, sampleRate = 48000, format = Audio.S24, layout = Audio.Stereo, rf64 = false, metadata = Wav.defaultMetadata}
      val () = (WavStream.writeFrames (w1, clip); WavStream.writeFrames (w1, clip); WavStream.closeWriter w1)
      val acc1 = WavStream.foldFrames Wav.defaultLimits {path = p1, blockFrames = 300} (fn (b, xs) => b :: xs) []
      val full1 = Audio.concat (List.rev acc1)

      (* B7 & API alignment: writeAtomic, decodeFileWithLimits bounded read, curried updateMetadataFile, readFrames -> option *)
      val r1 = WavStream.openReader Wav.defaultLimits p1
      val chunkOpt1 = WavStream.readFrames (r1, 2000)
      val chunkOptEof = WavStream.readFrames (r1, 2000)
      val () = WavStream.closeReader r1
      val () = OS.FileSys.remove p1

      val p2 = OS.FileSys.tmpName () ^ ".wav"
      val () = Wav.writeAtomic p2 clip
      val () = Wav.updateMetadataFile (fn _ => newMeta) p2
      val doc2 = Wav.decodeDocumentFile p2
      val tightWavLim : Wav.limits = {
        mode = Wav.Lenient, maxChannels = 2, maxSampleRate = 48000,
        maxFrames = 1, maxDataBytes = 4, maxMetadataBytes = 4, maxChunks = 8
      }
      val boundedRej =
        (ignore (Wav.decodeFileWithLimits tightWavLim p2); false)
        handle Wav.WavError {code = Wav.LimitExceeded, ...} => true | _ => false
      val () = (OS.FileSys.remove p2 handle _ => ())
    in
      check ("RF64 full metadata (bext v2, LIST/INFO, cue+adtl, smpl, inst, PEAK, iXML, aXML, _PMX, id3, rawChunks) roundtrips",
             #container (#header doc) = Wav.Rf64Wave
             andalso #info mOut = SOME info
             andalso #bext mOut = SOME bext
             andalso #cues mOut = cues
             andalso #sampler mOut = SOME smpl
             andalso #instrument mOut = SOME inst
             andalso Option.isSome (#peak mOut)
             andalso #ixml mOut = #ixml meta
             andalso #axml mOut = #axml meta
             andalso #xmp mOut = #xmp meta
             andalso #id3 mOut = #id3 meta
             andalso #rawChunks mOut = #rawChunks meta);
      check ("Surgical updateMetadata rewrites INFO while preserving audio data bit-for-bit",
             Option.map #name (#info (#metadata updDoc)) = SOME (SOME "Updated Title")
             andalso Audio.toCompactBytes (#audio updDoc) = Audio.toCompactBytes clip);
      check ("WavStream block-streaming writer and foldFrames/readFrames option roundtrip bit-for-bit",
             Audio.frameCount full1 = 1024
             andalso Audio.toCompactBytes full1 = Audio.toCompactBytes (Audio.concat [clip, clip])
             andalso Option.isSome chunkOpt1 andalso not (Option.isSome chunkOptEof));
      check ("B7 & API: Wav writeAtomic, curried updateMetadataFile, and decodeFileWithLimits bounded read",
             Option.map #name (#info (#metadata doc2)) = SOME (SOME "Updated Title")
             andalso boundedRej)
    end

  fun testAuditRegressions () =
    let
      val clip = Audio.tabulate {frames = 64, sampleRate = 48000, format = Audio.S16, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) => 0.5 * Math.sin (Real.fromInt (i + c * 7) * 0.1))

      (* 1. RF64 updateMetadata shrinking AND growing metadata must strictly pass Wav.strictLimits *)
      val bigInfo : Riff.info = {
        name = SOME "Initial Long Broadcast Title", artist = SOME "Studio", product = NONE, created = NONE,
        comment = SOME (CharVector.tabulate (1024, fn _ => #"X")), genre = NONE, software = NONE, copyright = NONE,
        engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE,
        track = NONE, commissioned = NONE, extra = []
      }
      val rf64Big = Wav.encodeWith {
        container = SOME Wav.Rf64Wave, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = false,
        metadata = {
          info = SOME bigInfo, bext = NONE, cues = [], sampler = NONE, instrument = NONE,
          peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
        }
      } clip
      val rf64Shrunk = Wav.updateMetadata {bytes = rf64Big, metadata = Wav.defaultMetadata}
      val rf64Grown = Wav.updateMetadata {
        bytes = rf64Shrunk,
        metadata = {
          info = SOME bigInfo, bext = NONE, cues = [], sampler = NONE, instrument = NONE,
          peak = NONE, ixml = SOME (CharVector.tabulate (2048, fn _ => #"Y")), axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
        }
      }
      val shrunkDoc = Wav.decodeDocumentWithLimits Wav.strictLimits rf64Shrunk
      val grownDoc = Wav.decodeDocumentWithLimits Wav.strictLimits rf64Grown

      (* 2. Non-byte-multiple WAVEFORMATEXTENSIBLE 12-bit-in-16 masks dirty LSB padding bits *)
      val fmt12 = ByteBuf.new 40
      val () = (
        ByteBuf.pushU16LE (fmt12, 0xFFFE); ByteBuf.pushU16LE (fmt12, 1);
        ByteBuf.pushU32LE (fmt12, 0w16000); ByteBuf.pushU32LE (fmt12, 0w32000);
        ByteBuf.pushU16LE (fmt12, 2); ByteBuf.pushU16LE (fmt12, 16); ByteBuf.pushU16LE (fmt12, 22);
        ByteBuf.pushU16LE (fmt12, 12); ByteBuf.pushU32LE (fmt12, 0wx4);
        ByteBuf.pushU16LE (fmt12, 1);
        ByteBuf.pushBytes (fmt12, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0wx10, 0w0, 0wx80, 0w0, 0w0, 0wxAA, 0w0, 0wx38, 0wx9B, 0wx71])
      )
      (* Low 4 bits set to 0xF (garbage padding) on +0.5 (0x4000) and -0.5 (0xC000) *)
      val wav12Dirty = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = ByteBuf.toVector fmt12},
        {fourcc = "data", data = Word8Vector.fromList [0wx0F, 0wx40, 0wx0F, 0wxC0]}
      ]}
      val dec12 = Wav.decodeWithLimits Wav.strictLimits wav12Dirty
      val dirty12Masked =
        Real.abs (Audio.getSampleF64 (dec12, 0, 0) - 0.5) < 1e~9
        andalso Real.abs (Audio.getSampleF64 (dec12, 1, 0) - ~0.5) < 1e~9

      (* 3. BWF bext v2 undefined loudness sentinel (0x7FFF <-> NONE) *)
      val bextV2None : Wav.bext = {
        description = "v2 undef", originator = "Rune", originatorReference = "R2",
        originationDate = "2026-12-28", originationTime = "00:00:00",
        timeReference = IntInf.fromInt 0, version = 2,
        umid = Word8Vector.tabulate (64, fn _ => 0w0),
        loudnessValue = SOME ~1400, loudnessRange = NONE, maxTruePeakLevel = NONE,
        maxMomentaryLoudness = NONE, maxShortTermLoudness = NONE, codingHistory = ""
      }
      val bextWav = Wav.encodeWith {
        container = NONE, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = false,
        metadata = {
          info = NONE, bext = SOME bextV2None, cues = [], sampler = NONE, instrument = NONE,
          peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
        }
      } clip
      val bextDoc = Wav.decodeDocumentWithLimits Wav.strictLimits bextWav

      (* 4. ADPCM forged samplesPerBlock bomb, fact=0 bypass, bad blockAlign, and RIFX rejection *)
      val imaSpbBomb = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [
          0wx11, 0w0, 0w1, 0w0, 0wx40, 0wx1F, 0w0, 0w0, 0wx40, 0wx1F, 0w0, 0w0,
          0w4, 0w0, 0w4, 0w0, 0w2, 0w0, 0wxFF, 0wxFF
        ]},
        {fourcc = "data", data = Word8Vector.tabulate (40, fn _ => 0w0)}
      ]}
      val imaSpbRej =
        (ignore (Wav.decode imaSpbBomb); false)
        handle Wav.WavError {code = Wav.InvalidFmt, ...} => true | _ => false

      val imaFactZero = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [
          0wx11, 0w0, 0w1, 0w0, 0wx40, 0wx1F, 0w0, 0w0, 0wx40, 0wx1F, 0w0, 0w0,
          0w8, 0w0, 0w4, 0w0, 0w2, 0w0, 0w9, 0w0
        ]},
        {fourcc = "fact", data = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]},
        {fourcc = "data", data = Word8Vector.tabulate (80, fn _ => 0w0)}
      ]}
      val factZeroDec = Wav.decode imaFactZero

      val badImaOptsRej =
        (ignore (Wav.encodeWith {container = NONE, encoding = Wav.ImaAdpcm, extensible = NONE, blockAlign = SOME 7, emitPeak = false, metadata = Wav.defaultMetadata} clip); false)
        handle Wav.WavError {code = Wav.InvalidFmt, ...} => true | _ => false

      val rifxWave = Riff.encode {kind = Riff.Rifx32, formType = "WAVE", ds64 = NONE, chunks = []}
      val rifxRej =
        (ignore (Wav.decode rifxWave); false)
        handle Wav.WavError {code = Wav.InvalidHeader, ...} => true | _ => false

      (* 5. Strict unaligned PCM rejected; WavStream strict rejects truncated data & lenient clamps *)
      val unalignedPcm = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = Word8Vector.fromList [0w1,0w0, 0w2,0w0, 0wx80,0wxBB,0w0,0w0, 0w0,0wxEE,0w2,0w0, 0w4,0w0, 0w16,0w0]},
        {fourcc = "data", data = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]}
      ]}
      val unalignedRej =
        (ignore (Wav.decodeWithLimits Wav.strictLimits unalignedPcm); false)
        handle Wav.WavError {code = Wav.TruncatedData, ...} => true | _ => false

      val pTrunc = OS.FileSys.tmpName () ^ "_trunc.wav"
      val forged4G = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx66, 0wx6D, 0wx74, 0wx20, 0wx10, 0wx00, 0wx00, 0wx00,
        0wx01, 0wx00, 0wx02, 0wx00, 0wx80, 0wxBB, 0wx00, 0wx00, 0wx00, 0wxEE, 0wx02, 0wx00, 0wx04, 0wx00, 0wx10, 0wx00,
        0wx64, 0wx61, 0wx74, 0wx61, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx00, 0wx00, 0wx00, 0wx00
      ]
      val () =
        let val os = BinIO.openOut pTrunc
        in (BinIO.output (os, forged4G); BinIO.closeOut os) handle ex => ((BinIO.closeOut os handle _ => ()); raise ex) end
      val streamStrictTruncRej =
        (let val r = WavStream.openReader Wav.strictLimits pTrunc in WavStream.closeReader r; false end)
        handle Wav.WavError {code = Wav.TruncatedData, ...} => true | _ => false
      val streamLenientClamped =
        let
          val r = WavStream.openReader Wav.defaultLimits pTrunc
          val rem = WavStream.framesRemaining r
          val () = WavStream.closeReader r
        in rem = IntInf.fromInt 1 end
      val () = (OS.FileSys.remove pTrunc handle _ => ())

      (* 6. Many cues + adtl O(C+S) merge roundtrip *)
      val manyCues : Wav.cue_point list =
        List.tabulate (256, fn i => {
          id = i + 1, position = i * 4, dataChunkId = "data",
          chunkStart = 0, blockStart = 0, sampleOffset = i * 4,
          label = SOME ("M" ^ Int.toString i), note = SOME ("N" ^ Int.toString i), sampleLength = SOME 4
        })
      val cueWav = Wav.encodeWith {
        container = NONE, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = false,
        metadata = {
          info = NONE, bext = NONE, cues = manyCues, sampler = NONE, instrument = NONE,
          peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
        }
      } clip
      val cueDoc = Wav.decodeDocumentWithLimits Wav.strictLimits cueWav
    in
      check ("RF64 updateMetadata shrinking and growing passes strictLimits with bit-exact audio",
             #container (#header shrunkDoc) = Wav.Rf64Wave
             andalso #container (#header grownDoc) = Wav.Rf64Wave
             andalso Audio.toCompactBytes (#audio shrunkDoc) = Audio.toCompactBytes clip
             andalso Audio.toCompactBytes (#audio grownDoc) = Audio.toCompactBytes clip);
      check ("WAVEFORMATEXTENSIBLE 12-bit-in-16 masks dirty LSB padding bits and BWF v2 preserves NONE loudness",
             dirty12Masked andalso #bext (#metadata bextDoc) = SOME bextV2None);
      check ("ADPCM samplesPerBlock bomb, fact=0 cap, invalid encode blockAlign, and RIFX are handled safely",
             imaSpbRej andalso Audio.frameCount factZeroDec = 0 andalso badImaOptsRej andalso rifxRej);
      check ("Strict unaligned PCM rejected; WavStream enforces truncation in strict mode and clamps in lenient mode",
             unalignedRej andalso streamStrictTruncRej andalso streamLenientClamped);
      check ("256 cue points + LIST/adtl O(C+S) merge roundtrips losslessly",
             #cues (#metadata cueDoc) = manyCues)
    end

  val tests =
    Test.describe "wav/wav_codecs_and_meta"
      [Test.it "all-encodings-and-extensible" testAllEncodingsAndExtensible,
       Test.it "full-metadata-surgical-update-and-stream" testFullMetadataSurgicalUpdateAndStream,
       Test.it "audit-regressions" testAuditRegressions]
end

structure WavCodecsAndMetaMain = Main (struct val name = "wav/wav_codecs_and_meta" val tests = WavCodecsAndMetaTests.tests end)
val () = WavCodecsAndMetaMain.main ()
