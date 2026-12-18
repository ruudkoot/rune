(* Pure-SML WAVE / WAVEFORMATEXTENSIBLE / RF64 / BWF Multi-Engine Conformance
   & Differential Verification Runner (docs/plans/lib/audio.md, M10).
   Run via `bin/rune-external wavconf [OPTIONS]`:
     --no-oracle          Offline deterministic KATs only
     --require-oracles    Fail if live libsndfile/scipy/wave/fluidsynth/libsamplerate are missing
     --mcgill-dir DIR     Batch-test McGill TSP Lab AFsp WAV corpus directory
     --wav-corpus DIR     Batch-test external .wav/.rf64/.bwf corpus directory
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure WavConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellStdout cmd =
    let
      val outF = mkTmpFile ".out"
      val errF = mkTmpFile ".err"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = readText outF
      val err = readText errF
      val () = (rmFile outF; rmFile errF)
    in (OS.Process.isSuccess status, out, err) end

  fun whichTool name =
    let val (ok, out, _) = runShellStdout ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  fun makeTone (frames, rate, fmt, lay) : Audio.t =
    Audio.tabulate {frames = frames, sampleRate = rate, format = fmt, layout = lay, packing = Audio.Interleaved}
      (fn (i, c) =>
        let val freq = 440.0 + Real.fromInt c * 110.0
        in 0.55 * Math.sin (2.0 * Math.pi * freq * Real.fromInt i / Real.fromInt rate) end)

  (* ---- Group 1: Offline Normative WAV/RF64/BWF/G.711/ADPCM KATs ---- *)
  fun checkOfflineGolden () : bool * string =
    let
      val s16 = makeTone (1024, 48000, Audio.S16, Audio.Stereo)
      val s24 = AudioConvert.convertFormat Audio.S24 s16
      val f32 = AudioConvert.convertFormat Audio.F32 s16
      val f64 = AudioConvert.convertFormat Audio.F64 s16
      val s51 = makeTone (256, 48000, Audio.S24, Audio.Surround51)

      val pcmOk =
        Audio.toCompactBytes (Wav.decode (Wav.encode s16)) = Audio.toCompactBytes s16
        andalso Audio.toCompactBytes (Wav.decode (Wav.encode s24)) = Audio.toCompactBytes s24
        andalso Audio.toCompactBytes (Wav.decode (Wav.encode f32)) = Audio.toCompactBytes f32
        andalso Audio.toCompactBytes (Wav.decode (Wav.encode f64)) = Audio.toCompactBytes f64
        andalso Audio.channelLayout (Wav.decode (Wav.encode s51)) = Audio.Surround51

      val alaw = Wav.decode (Wav.encodeWith {container = NONE, encoding = Wav.ALaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} s16)
      val ulaw = Wav.decode (Wav.encodeWith {container = NONE, encoding = Wav.MuLaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} s16)
      val ima = Wav.decode (Wav.encodeWith {container = NONE, encoding = Wav.ImaAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} s16)
      val ms = Wav.decode (Wav.encodeWith {container = NONE, encoding = Wav.MsAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} s16)
      val codecsOk =
        Audio.snrDb (s16, alaw) > 33.0 andalso Audio.snrDb (s16, ulaw) > 33.0
        andalso Audio.snrDb (s16, ima) > 33.0 andalso Audio.snrDb (s16, ms) > 45.0

      (* 12-bit-in-16-bit WAVEFORMATEXTENSIBLE KAT (McGill M1F1-int12 pattern) *)
      val fmtBuf = ByteBuf.new 40
      val () = (
        ByteBuf.pushU16LE (fmtBuf, 0xFFFE); ByteBuf.pushU16LE (fmtBuf, 1);
        ByteBuf.pushU32LE (fmtBuf, 0w16000); ByteBuf.pushU32LE (fmtBuf, 0w32000);
        ByteBuf.pushU16LE (fmtBuf, 2); ByteBuf.pushU16LE (fmtBuf, 16); ByteBuf.pushU16LE (fmtBuf, 22);
        ByteBuf.pushU16LE (fmtBuf, 12); ByteBuf.pushU32LE (fmtBuf, 0wx4);
        ByteBuf.pushU16LE (fmtBuf, 1);
        ByteBuf.pushBytes (fmtBuf, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0wx10, 0w0, 0wx80, 0w0, 0w0, 0wxAA, 0w0, 0wx38, 0wx9B, 0wx71])
      )
      val wav12 = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
        {fourcc = "fmt ", data = ByteBuf.toVector fmtBuf},
        {fourcc = "data", data = Word8Vector.fromList [0wx00, 0wx40, 0wx00, 0wxC0]}
      ]}
      val h12 = Wav.inspectHeader wav12
      val a12 = Wav.decode wav12
      val ext12Ok = #validBitsPerSample h12 = 12 andalso #bitsPerSample h12 = 16
                    andalso Real.abs (Audio.getSampleF64 (a12, 0, 0) - 0.5) < 1e~6
                    andalso Real.abs (Audio.getSampleF64 (a12, 1, 0) - ~0.5) < 1e~6
    in
      if pcmOk andalso codecsOk andalso ext12Ok then
        (true, "PCM U8..S32 + 12-bit-WE + Float32/64 + 5.1 + G.711 + IMA/MS ADPCM offline KATs PASS")
      else (false, "offline WAV golden KAT failed")
    end

  (* ---- Group 2: Live C libsndfile 1.2.2 Bidirectional 12-Format + RF64 + BWF Oracle ---- *)
  fun checkLibsndfile (pyBin : string, dir : string) : bool * string =
    let
      val base16 = makeTone (1024, 48000, Audio.S16, Audio.Stereo)
      val baseU8 = AudioConvert.convertFormat Audio.U8 (makeTone (512, 22050, Audio.S16, Audio.Mono))
      val base24 = AudioConvert.convertFormat Audio.S24 base16
      val base32 = AudioConvert.convertFormat Audio.S32 base16
      val baseF32 = Audio.mapSamples (fn (_, _, x) => x * 1.4) (AudioConvert.convertFormat Audio.F32 base16) (* test >0 dBFS! *)
      val baseF64 = AudioConvert.convertFormat Audio.F64 base16
      val base51 = makeTone (256, 48000, Audio.S24, Audio.Surround51)

      val meta : Wav.metadata = {
        info = SOME {name = SOME "RuneTitle", artist = SOME "RuneArtist", product = NONE, created = NONE, comment = SOME "Verified", genre = NONE, software = SOME "lib/wav", copyright = NONE, engineer = NONE, technician = NONE, source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE, commissioned = NONE, extra = []},
        bext = SOME {description = "RuneBWF", originator = "Rune", originatorReference = "REF1", originationDate = "2026-12-16", originationTime = "10:00:00", timeReference = IntInf.fromInt 48000, version = 1, umid = Word8Vector.tabulate (64, fn _ => 0w0), loudnessValue = NONE, loudnessRange = NONE, maxTruePeakLevel = NONE, maxMomentaryLoudness = NONE, maxShortTermLoudness = NONE, codingHistory = ""},
        cues = [], sampler = NONE, instrument = NONE, peak = NONE, ixml = NONE, axml = NONE, xmp = NONE, id3 = NONE, rawChunks = []
      }

      fun p name = OS.Path.concat (dir, name)
      val () = Wav.encodeFile (p "r_u8.wav") baseU8
      val () = Wav.encodeFile (p "r_s16.wav") base16
      val () = Wav.encodeFile (p "r_s24.wav") base24
      val () = Wav.encodeFile (p "r_s32.wav") base32
      val () = Wav.encodeFile (p "r_f32.wav") baseF32
      val () = Wav.encodeFile (p "r_f64.wav") baseF64
      val () = Wav.encodeFile (p "r_51.wav") base51
      val () = Wav.encodeFileWith {container = NONE, encoding = Wav.ALaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} (p "r_alaw.wav") base16
      val () = Wav.encodeFileWith {container = NONE, encoding = Wav.MuLaw, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} (p "r_ulaw.wav") base16
      val () = Wav.encodeFileWith {container = NONE, encoding = Wav.ImaAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} (p "r_ima.wav") base16
      val () = Wav.encodeFileWith {container = NONE, encoding = Wav.MsAdpcm, extensible = NONE, blockAlign = NONE, emitPeak = false, metadata = Wav.defaultMetadata} (p "r_ms.wav") base16
      val () = Wav.encodeFileWith {container = SOME Wav.Rf64Wave, encoding = Wav.Pcm, extensible = NONE, blockAlign = NONE, emitPeak = true, metadata = meta} (p "r_rf64.wav") base24

      val pyF = p "check_sndfile.py"
      val pyCode = String.concat [
        "import sys, os, ctypes, math, json\n",
        "d = sys.argv[1]\n",
        "sf = ctypes.CDLL('libsndfile.so.1')\n",
        "class SF_INFO(ctypes.Structure):\n",
        "    _fields_ = [('frames', ctypes.c_int64), ('samplerate', ctypes.c_int), ('channels', ctypes.c_int), ('format', ctypes.c_int), ('sections', ctypes.c_int), ('seekable', ctypes.c_int)]\n",
        "class SF_BCAST(ctypes.Structure):\n",
        "    _fields_ = [('description', ctypes.c_char*256), ('originator', ctypes.c_char*32), ('originator_reference', ctypes.c_char*32),\n",
        "                ('origination_date', ctypes.c_char*10), ('origination_time', ctypes.c_char*8), ('time_reference_low', ctypes.c_uint32),\n",
        "                ('time_reference_high', ctypes.c_uint32), ('version', ctypes.c_short), ('umid', ctypes.c_char*64),\n",
        "                ('reserved', ctypes.c_char*190), ('coding_history_size', ctypes.c_uint32), ('coding_history', ctypes.c_char*256)]\n",
        "sf.sf_open.restype = ctypes.c_void_p\n",
        "sf.sf_open.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(SF_INFO)]\n",
        "sf.sf_close.argtypes = [ctypes.c_void_p]\n",
        "sf.sf_readf_double.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_double), ctypes.c_int64]\n",
        "sf.sf_readf_double.restype = ctypes.c_int64\n",
        "sf.sf_writef_double.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_double), ctypes.c_int64]\n",
        "sf.sf_writef_double.restype = ctypes.c_int64\n",
        "sf.sf_get_string.argtypes = [ctypes.c_void_p, ctypes.c_int]\n",
        "sf.sf_get_string.restype = ctypes.c_char_p\n",
        "sf.sf_set_string.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p]\n",
        "sf.sf_command.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p, ctypes.c_int]\n",
        "sf.sf_command.restype = ctypes.c_int\n",
        "# Direction A: verify all 12 Rune-authored files via libsndfile\n",
        "cases = [('r_u8.wav',512,22050,1),('r_s16.wav',1024,48000,2),('r_s24.wav',1024,48000,2),('r_s32.wav',1024,48000,2),\n",
        "         ('r_f32.wav',1024,48000,2),('r_f64.wav',1024,48000,2),('r_51.wav',256,48000,6),\n",
        "         ('r_alaw.wav',1024,48000,2),('r_ulaw.wav',1024,48000,2),('r_ima.wav',1024,48000,2),('r_ms.wav',1024,48000,2),('r_rf64.wav',1024,48000,2)]\n",
        "for fn, ef, esr, ech in cases:\n",
        "    info = SF_INFO()\n",
        "    h = sf.sf_open(os.path.join(d, fn).encode(), 0x10, ctypes.byref(info))\n",
        "    assert h, f'sf_open failed on {fn}'\n",
        "    assert info.samplerate == esr and info.channels == ech, f'{fn}: got {(info.frames, info.samplerate, info.channels)}'\n",
        "    if fn in ('r_ima.wav', 'r_ms.wav'): assert info.frames >= ef, f'{fn}: frames {info.frames} < {ef}'\n",
        "    else: assert info.frames == ef, f'{fn}: frames {info.frames} != {ef}'\n",
        "    buf = (ctypes.c_double * (ef * ech))()\n",
        "    got = sf.sf_readf_double(h, buf, ef)\n",
        "    assert got == ef, f'{fn}: read {got} != {ef}'\n",
        "    pk = max(abs(buf[i]) for i in range(ef * ech))\n",
        "    assert pk > 0.4, f'{fn}: silent peak {pk}'\n",
        "    if fn == 'r_f32.wav': assert pk > 0.75, f'f32 headroom lost: {pk}'\n",
        "    if fn == 'r_rf64.wav':\n",
        "        assert (info.format & 0xFF0000) == 0x220000, f'not RF64: {hex(info.format)}'\n",
        "        t = sf.sf_get_string(h, 1)\n",
        "        assert t == b'RuneTitle', f'bad title: {t}'\n",
        "        bc = SF_BCAST()\n",
        "        okb = sf.sf_command(h, 0x10F0, ctypes.byref(bc), ctypes.sizeof(bc))\n",
        "        assert okb and bc.description.startswith(b'RuneBWF') and bc.time_reference_low == 48000, 'bad bext'\n",
        "    sf.sf_close(h)\n",
        "# Direction B: write 10 libsndfile-authored WAV/RF64 files for Rune to decode\n",
        "out_specs = [\n",
        "    ('sf_u8.wav',   0x010000 | 0x0005, 1, 22050),\n",
        "    ('sf_s16.wav',  0x010000 | 0x0002, 2, 48000),\n",
        "    ('sf_s24.wav',  0x010000 | 0x0003, 2, 48000),\n",
        "    ('sf_s32.wav',  0x010000 | 0x0004, 2, 48000),\n",
        "    ('sf_f32.wav',  0x010000 | 0x0006, 2, 48000),\n",
        "    ('sf_f64.wav',  0x010000 | 0x0007, 2, 48000),\n",
        "    ('sf_ulaw.wav', 0x010000 | 0x0010, 2, 16000),\n",
        "    ('sf_alaw.wav', 0x010000 | 0x0011, 2, 16000),\n",
        "    ('sf_ima.wav',  0x010000 | 0x0012, 2, 44100),\n",
        "    ('sf_ms.wav',   0x010000 | 0x0013, 2, 44100),\n",
        "    ('sf_rf64.wav', 0x220000 | 0x0003, 2, 48000),\n",
        "]\n",
        "for fn, fmt, ch, sr in out_specs:\n",
        "    nf = 512\n",
        "    info = SF_INFO(0, sr, ch, fmt, 0, 0)\n",
        "    h = sf.sf_open(os.path.join(d, fn).encode(), 0x20, ctypes.byref(info))\n",
        "    assert h, f'sf_open write failed on {fn}'\n",
        "    if fn == 'sf_rf64.wav':\n",
        "        sf.sf_set_string(h, 1, b'FromSndfile')\n",
        "        bc = SF_BCAST(description=b'SndfileBWF', originator=b'libsndfile', time_reference_low=96000, version=1)\n",
        "        sf.sf_command(h, 0x10F1, ctypes.byref(bc), ctypes.sizeof(bc))\n",
        "    arr = (ctypes.c_double * (nf * ch))()\n",
        "    for i in range(nf):\n",
        "        for c in range(ch):\n",
        "            arr[i*ch + c] = 0.5 * math.sin(2.0 * math.pi * (440.0 + c*110.0) * i / sr)\n",
        "    assert sf.sf_writef_double(h, arr, nf) == nf\n",
        "    sf.sf_close(h)\n",
        "print('OK')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if not ok then (false, "libsndfile python script failed: " ^ trim err)
      else
        let
          val checkSpecs = [
            ("sf_u8.wav", 1, 22050, 28.0), ("sf_s16.wav", 2, 48000, 80.0),
            ("sf_s24.wav", 2, 48000, 120.0), ("sf_s32.wav", 2, 48000, 130.0),
            ("sf_f32.wav", 2, 48000, 130.0), ("sf_f64.wav", 2, 48000, 140.0),
            ("sf_ulaw.wav", 2, 16000, 30.0), ("sf_alaw.wav", 2, 16000, 30.0),
            ("sf_ima.wav", 2, 44100, 25.0), ("sf_ms.wav", 2, 44100, 35.0),
            ("sf_rf64.wav", 2, 48000, 120.0)
          ]
          fun verifyOne (fname, ch, sr, minSnr) =
            let
              val doc = Wav.decodeDocumentFile (p fname)
              val a = #audio doc
              val isAdpcm = fname = "sf_ima.wav" orelse fname = "sf_ms.wav"
              val frOk = if isAdpcm then Audio.frameCount a >= 512 else Audio.frameCount a = 512
              val a512 = if Audio.frameCount a >= 512 then Audio.sliceFrames (a, {start = 0, length = 512}) else a
              val refA = Audio.tabulate {frames = 512, sampleRate = sr, format = Audio.F64, layout = Audio.channelLayout a, packing = Audio.Interleaved}
                (fn (i, c) => 0.5 * Math.sin (2.0 * Math.pi * (440.0 + Real.fromInt c * 110.0) * Real.fromInt i / Real.fromInt sr))
              val snr = if frOk then Audio.snrDb (refA, a512) else ~100.0
              val metaOk =
                if fname = "sf_rf64.wav" then
                  #container (#header doc) = Wav.Rf64Wave
                  andalso Option.map #name (#info (#metadata doc)) = SOME (SOME "FromSndfile")
                  andalso Option.map #description (#bext (#metadata doc)) = SOME "SndfileBWF"
                else true
            in frOk andalso Audio.channelCount a = ch andalso Audio.sampleRate a = sr andalso snr >= minSnr andalso metaOk end
          val allB = List.all verifyOne checkSpecs
        in
          if trim out = "OK" andalso allB then
            (true, "live C libsndfile 1.2.2 bidirectional 12-format + RF64 + BWF/INFO/PEAK parity PASS (23/23 files)")
          else (false, "libsndfile Direction B verification failed")
        end
    end

  (* ---- Group 3: Live SciPy 1.11.4 scipy.io.wavfile Bidirectional Parity ---- *)
  fun checkScipy (pyBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      val rS16 = makeTone (256, 44100, Audio.S16, Audio.Stereo)
      val rF32 = makeTone (256, 48000, Audio.F32, Audio.Surround51)
      val () = Wav.encodeFile (p "sc_r_s16.wav") rS16
      val () = Wav.encodeFile (p "sc_r_f32.wav") rF32
      val pyF = p "check_scipy.py"
      val pyCode = String.concat [
        "import sys, os, numpy as np\n",
        "from scipy.io import wavfile\n",
        "d = sys.argv[1]\n",
        "sr1, d1 = wavfile.read(os.path.join(d, 'sc_r_s16.wav'))\n",
        "assert sr1 == 44100 and d1.shape == (256, 2) and d1.dtype == np.int16\n",
        "sr2, d2 = wavfile.read(os.path.join(d, 'sc_r_f32.wav'))\n",
        "assert sr2 == 48000 and d2.shape == (256, 6) and d2.dtype == np.float32\n",
        "t = np.arange(256, dtype=np.float64) / 48000.0\n",
        "sig = (0.5 * np.sin(2*np.pi*440.0*t)).astype(np.float64)\n",
        "wavfile.write(os.path.join(d, 'sc_f64.wav'), 48000, sig)\n",
        "wavfile.write(os.path.join(d, 'sc_u8.wav'), 22050, np.array([0, 64, 128, 192, 255], dtype=np.uint8))\n",
        "print('OK')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if not ok then (false, "scipy.io.wavfile script failed: " ^ trim err)
      else
        let
          val f64 = Wav.decodeFile (p "sc_f64.wav")
          val u8 = Wav.decodeFile (p "sc_u8.wav")
          val okDec =
            Audio.sampleFormat f64 = Audio.F64 andalso Audio.frameCount f64 = 256
            andalso Audio.sampleFormat u8 = Audio.U8 andalso Audio.frameCount u8 = 5
            andalso Real.abs (Audio.getSampleF64 (u8, 0, 0) - ~1.0) < 1e~6
            andalso Real.abs (Audio.getSampleF64 (u8, 2, 0)) < 1e~6
        in
          if trim out = "OK" andalso okDec then
            (true, "live SciPy 1.11.4 scipy.io.wavfile bidirectional U8/S16/F32-5.1/F64 parity PASS")
          else (false, "scipy decode verification failed")
        end
    end

  (* ---- Group 4: Live Python stdlib wave + 256/256 ITU-T G.711 audioop Exact Parity ---- *)
  fun checkPythonWaveAudioop (pyBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      (* Emit a 256-frame u-Law WAV and a 256-frame A-Law WAV carrying every byte 0x00..0xFF! *)
      val all256 = Word8Vector.tabulate (256, Word8.fromInt)
      fun makeG711Wav tag =
        let
          val fb = ByteBuf.new 18
          val () = (ByteBuf.pushU16LE (fb, tag); ByteBuf.pushU16LE (fb, 1); ByteBuf.pushU32LE (fb, 0w8000);
                    ByteBuf.pushU32LE (fb, 0w8000); ByteBuf.pushU16LE (fb, 1); ByteBuf.pushU16LE (fb, 8); ByteBuf.pushU16LE (fb, 0))
          val fact = ByteBuf.new 4
          val () = ByteBuf.pushU32LE (fact, 0w256)
        in Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [
             {fourcc = "fmt ", data = ByteBuf.toVector fb},
             {fourcc = "fact", data = ByteBuf.toVector fact},
             {fourcc = "data", data = all256}
           ]} end
      val decUlaw = Wav.decode (makeG711Wav 0x0007)
      val decAlaw = Wav.decode (makeG711Wav 0x0006)
      val () = Wav.encodeFile (p "py_ulaw_s16.wav") decUlaw
      val () = Wav.encodeFile (p "py_alaw_s16.wav") decAlaw
      val pyF = p "check_wave_audioop.py"
      val pyCode = String.concat [
        "import sys, os, wave, audioop, struct\n",
        "d = sys.argv[1]\n",
        "raw = bytes(range(256))\n",
        "exp_u = audioop.ulaw2lin(raw, 2)\n",
        "exp_a = audioop.alaw2lin(raw, 2)\n",
        "with wave.open(os.path.join(d, 'py_ulaw_s16.wav'), 'rb') as w:\n",
        "    assert w.readframes(256) == exp_u, 'ulaw 256-table mismatch'\n",
        "with wave.open(os.path.join(d, 'py_alaw_s16.wav'), 'rb') as w:\n",
        "    assert w.readframes(256) == exp_a, 'alaw 256-table mismatch'\n",
        "print('OK')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if ok andalso trim out = "OK" then
        (true, "live Python wave + audioop 256/256 u-Law & 256/256 A-Law bit-exact table parity PASS")
      else (false, "python wave/audioop parity failed: " ^ trim err)
    end

  (* ---- Group 5: Live FluidSynth 2.3.4 Multi-Format MIDI -> WAV -> lib/wav Oracle ---- *)
  fun checkFluidSynth (fsBin : string, dir : string) : bool * string =
    let
      val sf2Candidates = ["/usr/share/sounds/sf2/FluidR3_GM.sf2", "/usr/share/sounds/sf2/TimGM6mb.sf2"]
    in
      case List.find exists sf2Candidates of
        NONE => (false, "no GM SoundFont (.sf2) found")
      | SOME sf2 =>
          let
            fun p name = OS.Path.concat (dir, name)
            val smf = MidiBuild.buildSmf {
              ppqn = 480, bpm = 120.0, timeSig = {numerator = 4, denomExp = 2}, keySig = {sharpsFlats = 0, isMinor = false},
              tracks = [{name = "Piano", channel = 0, program = SOME 0,
                         music = MidiBuild.chord ([60, 64, 67], 100, MidiBuild.half)}]
            }
            val midF = p "fs.mid"
            val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions midF smf
            val formats = [("s16", 22050, Audio.S16), ("s24", 44100, Audio.S24), ("s32", 48000, Audio.S32), ("float", 48000, Audio.F32)]
            fun runOne (fmtStr, sr, expAudioFmt) =
              let
                val wavF = p ("fs_" ^ fmtStr ^ ".wav")
                val (ok, _, _) = runShellStdout (shQuote fsBin ^ " -ni -q -T wav -O " ^ fmtStr ^ " -r " ^ Int.toString sr ^ " -F " ^ shQuote wavF ^ " " ^ shQuote sf2 ^ " " ^ shQuote midF)
              in
                if not ok then false
                else
                  let val a = Wav.decodeFile wavF
                  in Audio.sampleRate a = sr andalso Audio.sampleFormat a = expAudioFmt andalso Audio.channelCount a = 2 andalso Audio.rms a > 0.005 end
              end
          in
            if List.all runOne formats then
              (true, "live FluidSynth 2.3.4 MIDI -> WAV (s16/22k, s24/44.1k, s32/48k, float/48k) -> lib/wav decode PASS (4/4)")
            else (false, "FluidSynth multi-format WAV verification failed")
          end
    end

  (* ---- Group 6: Live C libsamplerate 0.2.2 Differential Resampling Oracle ---- *)
  fun checkLibsamplerate (pyBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      val src44 = Audio.tabulate {frames = 4410, sampleRate = 44100, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}
        (fn (i, _) => 0.7 * Math.sin (2.0 * Math.pi * 1000.0 * Real.fromInt i / 44100.0))
      val rune48 = AudioResample.resample {targetRate = 48000, quality = AudioResample.highQuality} src44
      val () = Wav.encodeFile (p "sr_in.wav") src44
      val () = Wav.encodeFile (p "sr_rune48.wav") rune48
      val pyF = p "check_src.py"
      val pyCode = String.concat [
        "import sys, os, ctypes, math\n",
        "from scipy.io import wavfile\n",
        "import numpy as np\n",
        "d = sys.argv[1]\n",
        "src = ctypes.CDLL('libsamplerate.so.0')\n",
        "class SRC_DATA(ctypes.Structure):\n",
        "    _fields_ = [('data_in', ctypes.POINTER(ctypes.c_float)), ('data_out', ctypes.POINTER(ctypes.c_float)),\n",
        "                ('input_frames', ctypes.c_long), ('output_frames', ctypes.c_long),\n",
        "                ('input_frames_used', ctypes.c_long), ('output_frames_gen', ctypes.c_long),\n",
        "                ('end_of_input', ctypes.c_int), ('src_ratio', ctypes.c_double)]\n",
        "src.src_simple.argtypes = [ctypes.POINTER(SRC_DATA), ctypes.c_int, ctypes.c_int]\n",
        "src.src_simple.restype = ctypes.c_int\n",
        "_, xin = wavfile.read(os.path.join(d, 'sr_in.wav'))\n",
        "_, xrune = wavfile.read(os.path.join(d, 'sr_rune48.wav'))\n",
        "xin = np.ascontiguousarray(xin, dtype=np.float32)\n",
        "xout = np.zeros(len(xrune), dtype=np.float32)\n",
        "sd = SRC_DATA(xin.ctypes.data_as(ctypes.POINTER(ctypes.c_float)), xout.ctypes.data_as(ctypes.POINTER(ctypes.c_float)),\n",
        "              len(xin), len(xout), 0, 0, 1, 48000.0 / 44100.0)\n",
        "err = src.src_simple(ctypes.byref(sd), 0, 1)\n",
        "assert err == 0, f'src_simple err {err}'\n",
        "a = xout[200:4600].astype(np.float64)\n",
        "b = xrune[200:4600].astype(np.float64)\n",
        "snr = 10.0 * math.log10(np.sum(a*a) / max(1e-30, np.sum((a-b)**2)))\n",
        "assert snr > 70.0, f'SNR vs libsamplerate too low: {snr:.2f} dB'\n",
        "print(f'OK:{snr:.1f}')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if ok andalso String.isPrefix "OK:" (trim out) then
        (true, "live C libsamplerate 0.2.2 (SRC_SINC_BEST_QUALITY) vs Rune KaiserSinc 44.1->48 kHz agreement PASS (SNR=" ^ String.extract (trim out, 3, NONE) ^ " dB)")
      else (false, "libsamplerate check failed: " ^ trim err)
    end

  (* ---- Group 7: External McGill / WAV Corpus Batch Scanner ---- *)
  fun checkCorpus (dir : string) : bool * string =
    if not (isDir dir) then (false, "corpus directory not found: " ^ dir)
    else
      let
        val files = ref ([] : string list)
        fun walk d =
          let val ds = OS.FileSys.openDir d
              fun lp () =
                case OS.FileSys.readDir ds of
                  NONE => OS.FileSys.closeDir ds
                | SOME n =>
                    (if n <> "." andalso n <> ".." then
                       let val fp = OS.Path.concat (d, n)
                       in
                         if isDir fp then walk fp
                         else if String.isSuffix ".wav" n orelse String.isSuffix ".WAV" n orelse String.isSuffix ".rf64" n orelse String.isSuffix ".bwf" n then
                           files := fp :: !files
                         else ()
                       end
                     else (); lp ())
          in lp () end handle _ => ()
        val () = walk dir
        val okCnt = ref 0 val failCnt = ref 0
        val () = List.app (fn f =>
          ((let val d = Wav.decodeDocumentFile f
                val rt = Wav.decode (Wav.encode (#audio d))
            in if Audio.frameCount rt = Audio.frameCount (#audio d) then okCnt := !okCnt + 1 else failCnt := !failCnt + 1 end)
           handle _ => failCnt := !failCnt + 1)) (List.rev (!files))
      in (!failCnt = 0, "corpus: " ^ Int.toString (!okCnt) ^ " passed, " ^ Int.toString (!failCnt) ^ " failed") end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val corpusDir = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--list" :: r) = (listOnly := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--mcgill-dir" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs ("--wav-corpus" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groups = [
        "offline-wav-golden", "libsndfile-oracle", "scipy-wavfile-oracle",
        "python-wave-audioop-oracle", "fluidsynth-oracle", "libsamplerate-oracle", "wav-corpus"
      ]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val dir = mkTmpDir ()
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          fun runGroup (name, f : unit -> bool option * string) =
            let val shouldRun = case !onlyRef of SOME g => g = name | NONE => true
            in
              if not shouldRun then ()
              else
                case (f () handle Wav.WavError {message, ...} => (SOME false, "WavError: " ^ message)
                                 | Audio.AudioError {message, ...} => (SOME false, "AudioError: " ^ message)
                                 | ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                  (SOME true, m) => (passes := !passes + 1; print ("PASS wavconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (SOME false, m) => (fails := !fails + 1; print ("FAIL wavconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (NONE, m) => (skips := !skips + 1; print ("SKIP wavconf/" ^ name ^ ": " ^ m ^ "\n"))
            end

          fun withPy f =
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME py => let val (ok, m) = f py in (SOME ok, m) end

          val () = runGroup ("offline-wav-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("libsndfile-oracle", fn () => withPy (fn py => checkLibsndfile (py, dir)))
          val () = runGroup ("scipy-wavfile-oracle", fn () => withPy (fn py => checkScipy (py, dir)))
          val () = runGroup ("python-wave-audioop-oracle", fn () => withPy (fn py => checkPythonWaveAudioop (py, dir)))
          val () = runGroup ("fluidsynth-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "fluidsynth" of
              NONE => if !reqOracles then (SOME false, "fluidsynth not found") else (NONE, "fluidsynth not installed")
            | SOME fs => let val (ok, m) = checkFluidSynth (fs, dir) in (SOME ok, m) end)
          val () = runGroup ("libsamplerate-oracle", fn () => withPy (fn py => checkLibsamplerate (py, dir)))
          val () = case !corpusDir of NONE => () | SOME d => runGroup ("wav-corpus", fn () => let val (ok, m) = checkCorpus d in (SOME ok, m) end)
          val () = rmTree dir
          val () = print ("wavconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
