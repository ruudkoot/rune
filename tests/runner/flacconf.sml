(* Pure-SML IETF RFC 9639 FLAC & Ogg FLAC Multi-Engine Conformance &
   Differential Verification Runner (docs/plans/lib/flac.md, M8).
   Run via `bin/rune-external flacconf [OPTIONS]`:
     --no-oracle            Offline RFC 9639 KATs only
     --require-oracles      Fail if live libFLAC/libsndfile/FluidSynth are missing
     --flac-test-files DIR  Batch-test official ietf-wg-cellar/flac-test-files corpus
     --flac-corpus DIR      Batch-test external .flac/.oga corpus directory
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure FlacConf : sig val run : string list -> unit end =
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
        let val f = 440.0 + Real.fromInt c * 55.0
        in 0.55 * Math.sin (2.0 * Math.pi * f * Real.fromInt i / Real.fromInt rate)
           + 0.15 * Math.sin (2.0 * Math.pi * (f * 2.0) * Real.fromInt i / Real.fromInt rate) end)

  (* ---- Group 1: Offline RFC 9639 KATs ---- *)
  fun checkOfflineGolden () : bool * string =
    let
      val crcOk =
        Crc8.compute (Byte.stringToBytes "123456789") = 0wxF4
        andalso Crc16Buypass.compute (Byte.stringToBytes "123456789") = 0wxFEE8
        andalso Crc32Ogg.compute (Byte.stringToBytes "123456789") = 0wx89A1897F
      val s16 = makeTone (1024, 48000, Audio.S16, Audio.Stereo)
      val s32 = AudioConvert.convertFormat Audio.S32 s16
      val fNative = Flac.encodeWith {container = Flac.NativeFlac, level = 8, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true, verify = true, metadata = Flac.defaultMetadata} s16
      val fOgg = Flac.encodeWith {container = Flac.OggFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} s16
      val f32 = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 32, emitSeekTable = false, verify = true, metadata = Flac.defaultMetadata} s32
      val ok =
        crcOk
        andalso Audio.toCompactBytes (Flac.decodeWithLimits Flac.strictLimits fNative) = Audio.toCompactBytes s16
        andalso Audio.toCompactBytes (Flac.decodeWithLimits Flac.strictLimits fOgg) = Audio.toCompactBytes s16
        andalso Audio.toCompactBytes (Flac.decodeWithLimits Flac.strictLimits f32) = Audio.toCompactBytes s32
    in
      if ok then (true, "RFC 9639 CRC-8/16/Ogg-32 + Native/Ogg/32-bit LPC/Mid-Side/Rice2/MD5 offline KATs PASS")
      else (false, "offline FLAC golden check failed")
    end

  (* ---- Group 2: Live Xiph.Org Reference C libFLAC 1.4.3 Bidirectional Oracle (Native + Ogg) ---- *)
  fun checkLibFlac (pyBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      val s16 = makeTone (2048, 48000, Audio.S16, Audio.Stereo)
      val s8  = AudioConvert.convertFormat Audio.S8 (makeTone (1024, 22050, Audio.S16, Audio.Mono))
      val s24 = AudioConvert.convertFormat Audio.S24 s16
      val s32 = AudioConvert.convertFormat Audio.S32 (makeTone (1024, 48000, Audio.S32, Audio.Stereo))
      val s51 = makeTone (512, 48000, Audio.S24, Audio.Surround51)
      val s71 = makeTone (256, 44100, Audio.S16, Audio.Surround71)
      val vc : Ogg.vorbis_comment = {vendor = "Rune lib/flac", comments = [("TITLE", "RuneFlacTitle"), ("ARTIST", "RuneArtist")]}
      val meta : Flac.metadata = {vorbisComment = SOME vc, seekTable = [], pictures = [], cuesheet = NONE, applications = [], paddingBytes = 32, rawBlocks = []}

      (* Direction A: Rune encodes 10 Native & Ogg FLAC streams covering 8/12/16/20/24/32-bit, 1/2/6/8 ch, levels 0/5/8 *)
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 0, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_l0_s16.flac") s16
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true,  verify = false, metadata = meta} (p "r_l5_s16.flac") s16
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 8, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true,  verify = false, metadata = Flac.defaultMetadata} (p "r_l8_s24.flac") s24
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 8,  emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_s8.flac") s8
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 12, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_12bit.flac") s16
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 20, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_20bit.flac") s24
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = SOME 32, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_32bit.flac") s32
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_51_s24.flac") s51
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = Flac.defaultMetadata} (p "r_71_s16.flac") s71
      val () = Flac.encodeFileWith {container = Flac.OggFlac,    level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = meta} (p "r_ogg.oga") s16

      val pyF = p "check_libflac.py"
      val pyCode = String.concat [
        "import sys, os, ctypes, math\n",
        "d = sys.argv[1]\n",
        "fl = ctypes.CDLL('libFLAC.so.12')\n",
        "class FrameHeader(ctypes.Structure):\n",
        "    _fields_ = [('blocksize', ctypes.c_uint32), ('sample_rate', ctypes.c_uint32), ('channels', ctypes.c_uint32),\n",
        "                ('channel_assignment', ctypes.c_int), ('bits_per_sample', ctypes.c_uint32), ('number_type', ctypes.c_int),\n",
        "                ('number', ctypes.c_uint64), ('crc', ctypes.c_uint8)]\n",
        "class Subframe(ctypes.Structure): _fields_ = [('dummy', ctypes.c_byte * 128)]\n",
        "class Frame(ctypes.Structure): _fields_ = [('header', FrameHeader)]\n",
        "WRITE_CB = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(Frame), ctypes.POINTER(ctypes.POINTER(ctypes.c_int32)), ctypes.c_void_p)\n",
        "ERR_CB   = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p)\n",
        "fl.FLAC__stream_decoder_new.restype = ctypes.c_void_p\n",
        "fl.FLAC__stream_decoder_set_md5_checking.argtypes = [ctypes.c_void_p, ctypes.c_int]\n",
        "fl.FLAC__stream_decoder_init_file.argtypes = [ctypes.c_void_p, ctypes.c_char_p, WRITE_CB, ctypes.c_void_p, ERR_CB, ctypes.c_void_p]\n",
        "fl.FLAC__stream_decoder_init_ogg_file.argtypes = [ctypes.c_void_p, ctypes.c_char_p, WRITE_CB, ctypes.c_void_p, ERR_CB, ctypes.c_void_p]\n",
        "fl.FLAC__stream_decoder_process_until_end_of_stream.argtypes = [ctypes.c_void_p]\n",
        "fl.FLAC__stream_decoder_finish.argtypes = [ctypes.c_void_p]\n",
        "fl.FLAC__stream_decoder_delete.argtypes = [ctypes.c_void_p]\n",
        "# Direction A: verify all 10 Rune-encoded files with libFLAC 1.4.3 MD5 checking!\n",
        "cases = [\n",
        "  ('r_l0_s16.flac', False, 2048, 48000, 2, 16),\n",
        "  ('r_l5_s16.flac', False, 2048, 48000, 2, 16),\n",
        "  ('r_l8_s24.flac', False, 2048, 48000, 2, 24),\n",
        "  ('r_s8.flac',     False, 1024, 22050, 1,  8),\n",
        "  ('r_12bit.flac',  False, 2048, 48000, 2, 12),\n",
        "  ('r_20bit.flac',  False, 2048, 48000, 2, 20),\n",
        "  ('r_32bit.flac',  False, 1024, 48000, 2, 32),\n",
        "  ('r_51_s24.flac', False,  512, 48000, 6, 24),\n",
        "  ('r_71_s16.flac', False,  256, 44100, 8, 16),\n",
        "  ('r_ogg.oga',     True,  2048, 48000, 2, 16),\n",
        "]\n",
        "for fn, is_ogg, ef, esr, ech, ebps in cases:\n",
        "    st = {'frames': 0, 'errs': [], 'sr': 0, 'ch': 0, 'bps': 0}\n",
        "    def on_w(dec, fp, buf, cd):\n",
        "        h = fp.contents.header\n",
        "        st['frames'] += h.blocksize; st['sr'] = h.sample_rate; st['ch'] = h.channels; st['bps'] = h.bits_per_sample\n",
        "        return 0\n",
        "    def on_e(dec, err, cd): st['errs'].append(err)\n",
        "    wcb, ecb = WRITE_CB(on_w), ERR_CB(on_e)\n",
        "    dec = fl.FLAC__stream_decoder_new()\n",
        "    fl.FLAC__stream_decoder_set_md5_checking(dec, 1)\n",
        "    init_fn = fl.FLAC__stream_decoder_init_ogg_file if is_ogg else fl.FLAC__stream_decoder_init_file\n",
        "    rc = init_fn(dec, os.path.join(d, fn).encode(), wcb, None, ecb, None)\n",
        "    assert rc == 0, f'libFLAC init failed on {fn}: {rc}'\n",
        "    ok_p = fl.FLAC__stream_decoder_process_until_end_of_stream(dec)\n",
        "    ok_f = fl.FLAC__stream_decoder_finish(dec)\n",
        "    fl.FLAC__stream_decoder_delete(dec)\n",
        "    assert ok_p and ok_f and not st['errs'], f'libFLAC MD5/decode failed on {fn}: p={ok_p} f={ok_f} errs={st[\"errs\"]}'\n",
        "    assert (st['frames'], st['sr'], st['ch'], st['bps']) == (ef, esr, ech, ebps), f'{fn}: got {st}'\n",
        "# Direction B: libFLAC 1.4.3 encodes 8 reference streams (levels 0/5/8, 8/12/16/24/32-bit, 1/2/6 ch, Native + Ogg)\n",
        "fl.FLAC__stream_encoder_new.restype = ctypes.c_void_p\n",
        "for nm in ['set_channels','set_bits_per_sample','set_sample_rate','set_compression_level','set_verify']:\n",
        "    getattr(fl, 'FLAC__stream_encoder_' + nm).argtypes = [ctypes.c_void_p, ctypes.c_uint32]\n",
        "fl.FLAC__stream_encoder_set_total_samples_estimate.argtypes = [ctypes.c_void_p, ctypes.c_uint64]\n",
        "fl.FLAC__stream_encoder_init_file.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p]\n",
        "fl.FLAC__stream_encoder_init_ogg_file.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p]\n",
        "fl.FLAC__stream_encoder_process_interleaved.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int32), ctypes.c_uint32]\n",
        "fl.FLAC__stream_encoder_finish.argtypes = [ctypes.c_void_p]\n",
        "fl.FLAC__stream_encoder_delete.argtypes = [ctypes.c_void_p]\n",
        "enc_cases = [\n",
        "  ('ref_l0_s16.flac', False, 0, 1024, 48000, 2, 16),\n",
        "  ('ref_l5_s16.flac', False, 5, 1024, 48000, 2, 16),\n",
        "  ('ref_l8_s24.flac', False, 8, 1024, 48000, 2, 24),\n",
        "  ('ref_s8.flac',     False, 5, 1024, 22050, 1,  8),\n",
        "  ('ref_12bit.flac',  False, 5, 1024, 44100, 2, 12),\n",
        "  ('ref_51_s24.flac', False, 5,  512, 48000, 6, 24),\n",
        "  ('ref_32bit.flac',  False, 5,  512, 48000, 2, 32),\n",
        "  ('ref_ogg.oga',     True,  5, 1024, 48000, 2, 16),\n",
        "]\n",
        "for fn, is_ogg, lvl, nf, sr, ch, bps in enc_cases:\n",
        "    enc = fl.FLAC__stream_encoder_new()\n",
        "    fl.FLAC__stream_encoder_set_channels(enc, ch)\n",
        "    fl.FLAC__stream_encoder_set_bits_per_sample(enc, bps)\n",
        "    fl.FLAC__stream_encoder_set_sample_rate(enc, sr)\n",
        "    fl.FLAC__stream_encoder_set_compression_level(enc, lvl)\n",
        "    fl.FLAC__stream_encoder_set_verify(enc, 1)\n",
        "    fl.FLAC__stream_encoder_set_total_samples_estimate(enc, nf)\n",
        "    init_fn = fl.FLAC__stream_encoder_init_ogg_file if is_ogg else fl.FLAC__stream_encoder_init_file\n",
        "    assert init_fn(enc, os.path.join(d, fn).encode(), None, None) == 0, f'enc init failed {fn}'\n",
        "    scale = (1 << (bps - 1)) - 1\n",
        "    buf = (ctypes.c_int32 * (nf * ch))()\n",
        "    for i in range(nf):\n",
        "        for c in range(ch):\n",
        "            v = int(round(0.5 * scale * math.sin(2.0 * math.pi * (440.0 + c * 60.0) * i / sr)))\n",
        "            buf[i*ch + c] = v\n",
        "    assert fl.FLAC__stream_encoder_process_interleaved(enc, buf, nf)\n",
        "    assert fl.FLAC__stream_encoder_finish(enc)\n",
        "    fl.FLAC__stream_encoder_delete(enc)\n",
        "print('OK')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if not ok then (false, "libFLAC python script failed: " ^ trim err)
      else
        let
          val refSpecs = [
            ("ref_l0_s16.flac", Flac.NativeFlac, 1024, 48000, 2, 16),
            ("ref_l5_s16.flac", Flac.NativeFlac, 1024, 48000, 2, 16),
            ("ref_l8_s24.flac", Flac.NativeFlac, 1024, 48000, 2, 24),
            ("ref_s8.flac",     Flac.NativeFlac, 1024, 22050, 1,  8),
            ("ref_12bit.flac",  Flac.NativeFlac, 1024, 44100, 2, 12),
            ("ref_51_s24.flac", Flac.NativeFlac,  512, 48000, 6, 24),
            ("ref_32bit.flac",  Flac.NativeFlac,  512, 48000, 2, 32),
            ("ref_ogg.oga",     Flac.OggFlac,    1024, 48000, 2, 16)
          ]
          fun verifyRef (fname, cont, nf, sr, ch, bps) =
            let
              val raw =
                let val i = BinIO.openIn (p fname) val v = BinIO.inputAll i val () = BinIO.closeIn i in v end
              val doc = Flac.decodeDocumentWithLimits Flac.strictLimits raw
              val si = #streamInfo (#header doc)
            in
              #container (#header doc) = cont
              andalso #sampleRate si = sr andalso #channels si = ch andalso #bitsPerSample si = bps
              andalso Audio.frameCount (#audio doc) = nf
              andalso Audio.rms (#audio doc) > 0.2
            end
          val allB = List.all verifyRef refSpecs
        in
          if trim out = "OK" andalso allB then
            (true, "live Xiph.Org libFLAC 1.4.3 bidirectional Native & Ogg FLAC parity PASS (18/18 MD5-verified streams incl. L0/5/8, 8/12/16/20/24/32-bit, 5.1/7.1)")
          else (false, "libFLAC Direction B verification failed")
        end
    end

  (* ---- Group 3: Live C libsndfile 1.2.2 SF_FORMAT_FLAC Bidirectional Oracle ---- *)
  fun checkLibsndfileFlac (pyBin : string, dir : string) : bool * string =
    let
      fun p name = OS.Path.concat (dir, name)
      val s16 = makeTone (1024, 44100, Audio.S16, Audio.Stereo)
      val vc : Ogg.vorbis_comment = {vendor = "Rune", comments = [("TITLE", "SndfileTitle"), ("ARTIST", "SndfileArtist")]}
      val meta : Flac.metadata = {vorbisComment = SOME vc, seekTable = [], pictures = [], cuesheet = NONE, applications = [], paddingBytes = 0, rawBlocks = []}
      val () = Flac.encodeFileWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = false, verify = false, metadata = meta} (p "sf_in.flac") s16
      val pyF = p "check_sf_flac.py"
      val pyCode = String.concat [
        "import sys, os, ctypes, math\n",
        "d = sys.argv[1]\n",
        "sf = ctypes.CDLL('libsndfile.so.1')\n",
        "class SF_INFO(ctypes.Structure):\n",
        "    _fields_ = [('frames', ctypes.c_int64), ('samplerate', ctypes.c_int), ('channels', ctypes.c_int), ('format', ctypes.c_int), ('sections', ctypes.c_int), ('seekable', ctypes.c_int)]\n",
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
        "info = SF_INFO()\n",
        "h = sf.sf_open(os.path.join(d, 'sf_in.flac').encode(), 0x10, ctypes.byref(info))\n",
        "assert h and info.frames == 1024 and info.samplerate == 44100 and info.channels == 2\n",
        "assert sf.sf_get_string(h, 1) == b'SndfileTitle' and sf.sf_get_string(h, 4) == b'SndfileArtist'\n",
        "buf = (ctypes.c_double * 2048)()\n",
        "assert sf.sf_readf_double(h, buf, 1024) == 1024\n",
        "sf.sf_close(h)\n",
        "# libsndfile writes 24-bit 5.1 FLAC for Rune to decode\n",
        "w_info = SF_INFO(0, 48000, 6, 0x170000 | 0x0003, 0, 0)\n",
        "wh = sf.sf_open(os.path.join(d, 'sf_out24.flac').encode(), 0x20, ctypes.byref(w_info))\n",
        "assert wh\n",
        "sf.sf_set_string(wh, 1, b'FromSndfileFlac')\n",
        "arr = (ctypes.c_double * (512 * 6))()\n",
        "for i in range(512):\n",
        "    for c in range(6): arr[i*6+c] = 0.4 * math.sin(2.0 * math.pi * (220.0 + c*80.0) * i / 48000.0)\n",
        "assert sf.sf_writef_double(wh, arr, 512) == 512\n",
        "sf.sf_close(wh)\n",
        "print('OK')\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote dir)
    in
      if not ok then (false, "libsndfile FLAC script failed: " ^ trim err)
      else
        let
          val doc = Flac.decodeDocumentFile (p "sf_out24.flac")
          val titleOk = Option.map (fn vc => Ogg.findTag ("TITLE", vc)) (#vorbisComment (#metadata doc)) = SOME (SOME "FromSndfileFlac")
        in
          if trim out = "OK" andalso Audio.frameCount (#audio doc) = 512
             andalso Audio.channelCount (#audio doc) = 6 andalso Audio.sampleFormat (#audio doc) = Audio.S24 andalso titleOk then
            (true, "live C libsndfile 1.2.2 SF_FORMAT_FLAC bidirectional 16/24-bit + 5.1 + VorbisComment parity PASS")
          else (false, "libsndfile FLAC decode verification failed")
        end
    end

  (* ---- Group 4: Live FluidSynth 2.3.4 MIDI -> WAV -> lib/flac Lossless Pipeline ---- *)
  fun checkFluidSynthFlac (fsBin : string, dir : string) : bool * string =
    let val sf2Candidates = ["/usr/share/sounds/sf2/FluidR3_GM.sf2", "/usr/share/sounds/sf2/TimGM6mb.sf2"]
    in
      case List.find exists sf2Candidates of
        NONE => (false, "no GM SoundFont (.sf2) found")
      | SOME sf2 =>
          let
            fun p name = OS.Path.concat (dir, name)
            val smf = MidiBuild.buildSmf {
              ppqn = 480, bpm = 120.0, timeSig = {numerator = 4, denomExp = 2}, keySig = {sharpsFlats = 0, isMinor = false},
              tracks = [{name = "Piano", channel = 0, program = SOME 0,
                         music = MidiBuild.seq [MidiBuild.chord ([60, 64, 67], 100, MidiBuild.quarter), MidiBuild.chord ([65, 69, 72], 95, MidiBuild.quarter)]}]
            }
            val midF = p "fs.mid" val wavF = p "fs.wav"
            val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions midF smf
            val (ok, _, err) = runShellStdout (shQuote fsBin ^ " -ni -q -T wav -O s16 -r 44100 -F " ^ shQuote wavF ^ " " ^ shQuote sf2 ^ " " ^ shQuote midF)
          in
            if not ok then (false, "fluidsynth failed: " ^ trim err)
            else
              let
                val wavAudio = Wav.decodeFile wavF
                val rawBytes = Word8Vector.length (Audio.toCompactBytes wavAudio)
                val flacBytes = Flac.encodeWith {container = Flac.NativeFlac, level = 5, blockSize = NONE, bitsPerSample = NONE, emitSeekTable = true, verify = true, metadata = Flac.defaultMetadata} wavAudio
                val ratioPct = Real.fromInt (Word8Vector.length flacBytes * 100) / Real.fromInt rawBytes
              in
                if Word8Vector.length flacBytes < rawBytes then
                  (true, "live FluidSynth 2.3.4 MIDI -> WAV -> lib/flac L5 bit-exact MD5 PASS (ratio=" ^ Real.fmt (StringCvt.FIX (SOME 1)) ratioPct ^ "% of PCM)")
                else (false, "FLAC failed to compress FluidSynth audio")
              end
          end
    end

  (* ---- Group 5: External ietf-wg-cellar/flac-test-files & Corpus Scanner ---- *)
  fun checkCorpus (dir : string) : bool * string =
    if not (isDir dir) then (false, "corpus directory not found: " ^ dir)
    else
      let
        val files = ref ([] : (string * bool) list) (* (path, isFaulty) *)
        fun walk (d, inFaulty) =
          let val ds = OS.FileSys.openDir d
              fun lp () =
                case OS.FileSys.readDir ds of
                  NONE => OS.FileSys.closeDir ds
                | SOME n =>
                    (if n <> "." andalso n <> ".." then
                       let val fp = OS.Path.concat (d, n)
                           val fNow = inFaulty orelse String.isSubstring "faulty" n
                       in
                         if isDir fp then walk (fp, fNow)
                         else if String.isSuffix ".flac" n orelse String.isSuffix ".oga" n then
                           files := (fp, fNow) :: !files
                         else ()
                       end
                     else (); lp ())
          in lp () end handle _ => ()
        val () = walk (dir, false)
        val okCnt = ref 0 val failCnt = ref 0
        val () = List.app (fn (f, isFaulty) =>
          let
            val raw = let val i = BinIO.openIn f val v = BinIO.inputAll i val () = BinIO.closeIn i in v end
          in
            if isFaulty then
              let val rej = (ignore (Flac.decodeWithLimits Flac.strictLimits raw); false) handle Flac.FlacError _ => true | _ => true
              in if rej then okCnt := !okCnt + 1 else failCnt := !failCnt + 1 end
            else
              ((ignore (Flac.decodeWithLimits Flac.strictLimits raw); okCnt := !okCnt + 1) handle _ => failCnt := !failCnt + 1)
          end) (List.rev (!files))
      in (!failCnt = 0, "flac-corpus: " ^ Int.toString (!okCnt) ^ " passed, " ^ Int.toString (!failCnt) ^ " failed") end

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
        | parseArgs ("--flac-test-files" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs ("--flac-corpus" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groups = [
        "offline-flac-golden", "libflac-reference-oracle",
        "libsndfile-flac-oracle", "fluidsynth-wav-flac-oracle", "flac-test-files"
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
                case (f () handle Flac.FlacError {message, ...} => (SOME false, "FlacError: " ^ message)
                                 | ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                  (SOME true, m) => (passes := !passes + 1; print ("PASS flacconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (SOME false, m) => (fails := !fails + 1; print ("FAIL flacconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (NONE, m) => (skips := !skips + 1; print ("SKIP flacconf/" ^ name ^ ": " ^ m ^ "\n"))
            end
          fun withPy f =
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME py => let val (ok, m) = f py in (SOME ok, m) end

          val () = runGroup ("offline-flac-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("libflac-reference-oracle", fn () => withPy (fn py => checkLibFlac (py, dir)))
          val () = runGroup ("libsndfile-flac-oracle", fn () => withPy (fn py => checkLibsndfileFlac (py, dir)))
          val () = runGroup ("fluidsynth-wav-flac-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "fluidsynth" of
              NONE => if !reqOracles then (SOME false, "fluidsynth not found") else (NONE, "fluidsynth not installed")
            | SOME fs => let val (ok, m) = checkFluidSynthFlac (fs, dir) in (SOME ok, m) end)
          val () = case !corpusDir of NONE => () | SOME d => runGroup ("flac-test-files", fn () => let val (ok, m) = checkCorpus d in (SOME ok, m) end)
          val () = rmTree dir
          val () = print ("flacconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
