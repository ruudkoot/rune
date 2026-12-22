(* Standalone Rune-only example: Speech DSP Features (Whisper Log-Mel, MFCC,
   YIN F0, LPC), VAD, Classical ASR (DTW, HMM-GMM, CTC + ARPA LM), Synthetic
   Mini-Whisper GGUF Inference, and SRT/WebVTT Subtitles. *)
structure SpeechFeaturesAsrWhisperExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("speech_features_asr_whisper failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun makeSpeechLikeClip () : Audio.t =
    let
      val sr = 16000
      val frames = 16000 (* 1.0 s: silence + 160 Hz harmonic pulse + silence *)
      val twoPi = 2.0 * Math.pi
    in
      Audio.tabulate {
        frames = frames,
        sampleRate = sr,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved
      } (fn (i, _) =>
        let
          val t = Real.fromInt i / Real.fromInt sr
          val env =
            if t < 0.12 orelse t > 0.88 then 0.0
            else Math.sin (Math.pi * (t - 0.12) / 0.76)
          val f0 = 160.0
        in
          env * (0.45 * Math.sin (twoPi * f0 * t)
                 + 0.28 * Math.sin (twoPi * 2.0 * f0 * t)
                 + 0.18 * Math.sin (twoPi * 3.0 * f0 * t)
                 + 0.10 * Math.sin (twoPi * 5.0 * f0 * t))
        end)
    end

  fun runFeaturesAndVad (audio : Audio.t) : real Tensor.t =
    let
      val mel = SpeechFeature.whisperLogMel {nMels = 80} audio
      val mfcc = SpeechFeature.mfcc {
        nMels = 26, nMfcc = 13, nFft = 400, hopLength = 160,
        scale = SpeechFeature.Slaney, lifter = 22.0, deltas = true, cmvn = true
      } audio
      val yin = SpeechFeature.pitchYin {
        frameLength = 512, hopLength = 160, fmin = 70.0, fmax = 350.0, threshold = 0.15
      } audio
      val voicedF0s =
        List.mapPartial (fn i =>
          if Vector.sub (#voiced yin, i) then SOME (Vector.sub (#f0Hz yin, i)) else NONE)
          (List.tabulate (Vector.length (#voiced yin), fn i => i))
      val midFrame = Vector.tabulate (400, fn i =>
        Audio.getSampleF64 (audio, 4800 + i, 0))
      val lpcRes = SpeechFeature.lpc {order = 12} midFrame
      val formants = SpeechFeature.formants {sampleRate = 16000, order = 12} midFrame
      val vadSegs = SpeechVad.detect SpeechVad.defaultOptions audio

      val () = need (Tensor.shape mel = [80, 3000], "Whisper log-Mel shape must be [80, 3000]")
      val () = need (Tensor.shape mfcc = [39, 98] orelse List.hd (Tensor.shape mfcc) = 39,
                     "MFCC + deltas must have 39 rows")
      val () = need (not (List.null voicedF0s), "YIN should detect voiced frames")
      val meanF0 = List.foldl op+ 0.0 voicedF0s / Real.fromInt (List.length voicedF0s)
      val () = need (meanF0 > 140.0 andalso meanF0 < 180.0,
                     "YIN F0 estimate out of range: " ^ fmt2 meanF0)
      val () = need (Vector.length (#coeffs lpcRes) = 12 andalso not (List.null formants),
                     "LPC/formants failed")
      val () = need (List.length vadSegs = 1, "VAD should detect 1 speech interval")
    in
      print ("  Features & VAD: whisperLogMel=[80,3000], MFCC=["
             ^ String.concatWith "x" (List.map Int.toString (Tensor.shape mfcc))
             ^ "], meanF0=" ^ fmt2 meanF0 ^ " Hz, vadSegs=" ^ Int.toString (List.length vadSegs) ^ "\n");
      mfcc
    end

  fun runClassicalAsr () : unit =
    let
      (* 1. DTW recognition *)
      val tmplZero = Tensor.fromList TensorDtype.f64 ([2, 4], [0.0, 0.1, 0.0, 0.1, 0.0, 0.0, 0.1, 0.0])
      val tmplOne = Tensor.fromList TensorDtype.f64 ([2, 4], [1.0, 1.1, 1.0, 1.0, 0.9, 1.0, 1.1, 1.0])
      val query = Tensor.fromList TensorDtype.f64 ([2, 5], [1.0, 1.0, 1.1, 1.0, 1.0, 1.0, 0.9, 1.0, 1.0, 1.1])
      val dtwRes = SpeechAsr.recognizeDtw {bandWidth = SOME 2} [("zero", tmplZero), ("one", tmplOne)] query
      val () = need (#label dtwRes = "one", "DTW expected 'one'")

      (* 2. ARPA LM + HMM-GMM Viterbi *)
      val arpaText =
        "\\data\\\n" ^
        "ngram 1=3\n" ^
        "ngram 2=2\n\n" ^
        "\\1-grams:\n" ^
        "-0.5\thello\t-0.1\n" ^
        "-0.6\tworld\t-0.1\n" ^
        "-1.2\t<unk>\n\n" ^
        "\\2-grams:\n" ^
        "-0.2\thello world\n" ^
        "-0.9\tworld hello\n\n" ^
        "\\end\\\n"
      val lm = SpeechAsr.loadArpaString arpaText
      val gHello = SpeechAsr.makeGmm {
        weights = Vector.fromList [1.0],
        means = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0]),
        vars = Tensor.fromList TensorDtype.f64 ([1, 2], [0.5, 0.5])
      }
      val gWorld = SpeechAsr.makeGmm {
        weights = Vector.fromList [1.0],
        means = Tensor.fromList TensorDtype.f64 ([1, 2], [3.0, 3.0]),
        vars = Tensor.fromList TensorDtype.f64 ([1, 2], [0.5, 0.5])
      }
      fun mkSingleStateHmm (lbl, g) : SpeechAsr.word_hmm = {
        label = lbl,
        states = Vector.fromList [g],
        initLogProbs = Vector.fromList [0.0],
        transLogProbs = Tensor.fromList TensorDtype.f64 ([1, 1], [~0.1]),
        exitLogProbs = Vector.fromList [~0.5]
      }
      val obs = Tensor.fromList TensorDtype.f64 ([2, 4], [
        0.1, ~0.1, 3.1, 2.9,
        ~0.1, 0.1, 2.9, 3.1
      ])
      val hmmOpts : SpeechAsr.hmm_beam_options = {
        beamWidth = 8,
        beamThreshold = 50.0,
        lm = SOME lm,
        lmWeight = 1.0,
        wordInsertionPenalty = ~0.2
      }
      val hmmRes = SpeechAsr.hmmBeamDecode hmmOpts
        [mkSingleStateHmm ("hello", gHello), mkSingleStateHmm ("world", gWorld)] obs
      val () = need (#words hmmRes = ["hello", "world"], "HMM+ARPA beam decode mismatch")

      (* 3. CTC prefix beam search + ARPA LM shallow fusion *)
      val vocab = Vector.fromList ["-", "hello", "world"]
      val ctcLogProbs = Tensor.fromList TensorDtype.f64 ([4, 3], [
        ~4.0, ~0.05, ~4.0,
        ~0.05, ~4.0, ~4.0,
        ~4.0, ~4.0, ~0.05,
        ~0.05, ~4.0, ~4.0
      ])
      val ctcOpts : SpeechAsr.ctc_beam_options = {
        blankId = 0, beamWidth = 4, isLogits = false,
        lm = SOME lm, lmWeight = 0.5, wordInsertionBonus = 0.1,
        wordDelimiter = NONE
      }
      val ctcRes = SpeechAsr.ctcPrefixBeam ctcOpts vocab ctcLogProbs
      val () = need (#tokens (#best ctcRes) = ["hello", "world"], "CTC prefix beam mismatch")
    in
      print ("  Classical ASR: DTW=\"" ^ #label dtwRes
             ^ "\", HMM+ARPA=\"" ^ String.concatWith " " (#words hmmRes)
             ^ "\", CTC+ARPA=\"" ^ String.concatWith " " (#tokens (#best ctcRes)) ^ "\"\n")
    end

  fun pushGgufStr (b : ByteBuf.t, s : string) : unit =
    (ByteBuf.pushU64LE (b, IntInf.fromInt (String.size s));
     ByteBuf.pushString (b, s))

  fun pushGgufKvU32 (b : ByteBuf.t, k : string, v : int) : unit =
    (pushGgufStr (b, k);
     ByteBuf.pushU32LE (b, 0w4);
     ByteBuf.pushU32LE (b, Word32.fromInt v))

  fun pushGgufKvStrArr (b : ByteBuf.t, k : string, xs : string list) : unit =
    (pushGgufStr (b, k);
     ByteBuf.pushU32LE (b, 0w9);
     ByteBuf.pushU32LE (b, 0w8);
     ByteBuf.pushU64LE (b, IntInf.fromInt (List.length xs));
     List.app (fn s => pushGgufStr (b, s)) xs)

  fun pushGgufTensorInfo (b : ByteBuf.t, name : string, dims : int list, ggmlType : int, off : int) : unit =
    (pushGgufStr (b, name);
     ByteBuf.pushU32LE (b, Word32.fromInt (List.length dims));
     List.app (fn d => ByteBuf.pushU64LE (b, IntInf.fromInt d)) dims;
     ByteBuf.pushU32LE (b, Word32.fromInt ggmlType);
     ByteBuf.pushU64LE (b, IntInf.fromInt off))

  fun encodeF32Tensor (xs : real list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (4 * List.length xs)
      val () = List.app (fn x => ByteBuf.pushF32LE (b, x)) xs
    in
      ByteBuf.toVector b
    end

  fun buildSyntheticWhisperGguf () : Word8Vector.vector =
    let
      val d = 8
      val nMels = 80
      val nAudioCtx = 4
      val nTextCtx = 12
      val nVocab = 12
      val vocab = [
        "<|endoftext|>",         (* 0 *)
        "<|startoftranscript|>", (* 1 *)
        "<|en|>",                (* 2 *)
        "<|fr|>",                (* 3 *)
        "<|transcribe|>",        (* 4 *)
        "<|translate|>",         (* 5 *)
        "<|notimestamps|>",      (* 6 *)
        "<|0.00|>",              (* 7 *)
        "<|1.00|>",              (* 8 *)
        "<|2.00|>",              (* 9 *)
        "hello",                 (* 10 *)
        "\196\160world"          (* 11 *)
      ]
      fun zeroRow () = List.tabulate (d, fn _ => 0.0)
      fun rowAt (idx : int, sign : real) : real list =
        List.tabulate (d, fn k => if k = idx then sign else 0.0)

      val tokEmbRows = [
        List.map (fn x => 0.2 * x) (rowAt (3, ~1.0)),
        zeroRow (),
        List.map (fn x => 0.1 * x) (rowAt (2, 1.0)),
        List.map (fn x => 0.1 * x) (rowAt (2, ~1.0)),
        zeroRow (), zeroRow (), zeroRow (),
        List.map (fn x => 0.1 * x) (rowAt (0, 1.0)),
        List.map (fn x => 0.1 * x) (rowAt (0, ~1.0)),
        List.map (fn x => 0.1 * x) (rowAt (3, 1.0)),
        List.map (fn x => 0.1 * x) (rowAt (1, 1.0)),
        List.map (fn x => 0.1 * x) (rowAt (1, ~1.0))
      ]
      val projOutRows = [
        List.map (fn x => 8.0 * x) (rowAt (3, ~1.0)),
        zeroRow (),
        List.map (fn x => 8.0 * x) (rowAt (2, 1.0)),
        List.map (fn x => 8.0 * x) (rowAt (2, ~1.0)),
        zeroRow (), zeroRow (), zeroRow (),
        List.map (fn x => 8.0 * x) (rowAt (0, 1.0)),
        List.map (fn x => 8.0 * x) (rowAt (0, ~1.0)),
        List.map (fn x => 8.0 * x) (rowAt (3, 1.0)),
        List.map (fn x => 8.0 * x) (rowAt (1, 1.0)),
        List.map (fn x => 8.0 * x) (rowAt (1, ~1.0))
      ]
      val decPosRows = [
        rowAt (2, 0.2), zeroRow (),
        rowAt (0, 5.0), rowAt (1, 5.0),
        rowAt (0, ~5.0), rowAt (0, ~5.0),
        rowAt (1, ~5.0), rowAt (3, 5.0),
        rowAt (3, ~5.0), zeroRow (), zeroRow (), zeroRow ()
      ]
      val crossValBias = [0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0]
      val crossOutW = List.tabulate (d * d, fn idx =>
        if idx div d = idx mod d then 1.0 else 0.0)

      val pTok = encodeF32Tensor (List.concat tokEmbRows)
      val pPos = encodeF32Tensor (List.concat decPosRows)
      val pProj = encodeF32Tensor (List.concat projOutRows)
      val pBias = encodeF32Tensor crossValBias
      val pOut = encodeF32Tensor crossOutW

      fun align32 n = ((n + 31) div 32) * 32
      val off0 = 0
      val off1 = align32 (off0 + Word8Vector.length pTok)
      val off2 = align32 (off1 + Word8Vector.length pPos)
      val off3 = align32 (off2 + Word8Vector.length pProj)
      val off4 = align32 (off3 + Word8Vector.length pBias)

      val buf = ByteBuf.new 4096
      val () = ByteBuf.pushString (buf, "GGUF")
      val () = ByteBuf.pushU32LE (buf, 0w3)
      val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 5)
      val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 12)

      val () = pushGgufKvU32 (buf, "general.alignment", 32)
      val () = pushGgufKvU32 (buf, "whisper.encoder.mel_count", nMels)
      val () = pushGgufKvU32 (buf, "whisper.encoder.context_length", nAudioCtx)
      val () = pushGgufKvU32 (buf, "whisper.encoder.embedding_length", d)
      val () = pushGgufKvU32 (buf, "whisper.encoder.attention.head_count", 2)
      val () = pushGgufKvU32 (buf, "whisper.encoder.block_count", 1)
      val () = pushGgufKvU32 (buf, "whisper.decoder.context_length", nTextCtx)
      val () = pushGgufKvU32 (buf, "whisper.decoder.embedding_length", d)
      val () = pushGgufKvU32 (buf, "whisper.decoder.attention.head_count", 2)
      val () = pushGgufKvU32 (buf, "whisper.decoder.block_count", 1)
      val () = pushGgufKvU32 (buf, "whisper.vocab_size", nVocab)
      val () = pushGgufKvStrArr (buf, "tokenizer.ggml.tokens", vocab)

      (* GGUF dims are reversed relative to row-major Tensor shape *)
      val () = pushGgufTensorInfo (buf, "model.decoder.embed_tokens.weight", [d, nVocab], 0, off0)
      val () = pushGgufTensorInfo (buf, "model.decoder.embed_positions.weight", [d, nTextCtx], 0, off1)
      val () = pushGgufTensorInfo (buf, "proj_out.weight", [d, nVocab], 0, off2)
      val () = pushGgufTensorInfo (buf, "model.decoder.layers.0.encoder_attn.v_proj.bias", [d], 0, off3)
      val () = pushGgufTensorInfo (buf, "model.decoder.layers.0.encoder_attn.out_proj.weight", [d, d], 0, off4)

      val () = ByteBuf.padAlign (buf, 32)
      val dataBase = ByteBuf.length buf
      val () = ByteBuf.pushBytes (buf, pTok)
      val () = ByteBuf.pushZeros (buf, (dataBase + off1) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pPos)
      val () = ByteBuf.pushZeros (buf, (dataBase + off2) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pProj)
      val () = ByteBuf.pushZeros (buf, (dataBase + off3) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pBias)
      val () = ByteBuf.pushZeros (buf, (dataBase + off4) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pOut)
    in
      ByteBuf.toVector buf
    end

  fun runMiniWhisperAndSubtitles (audio : Audio.t) : unit =
    let
      val ggufBytes = buildSyntheticWhisperGguf ()
      val model = SpeechWhisper.loadGgufBytes ggufBytes
      val langPred = SpeechWhisper.detectLanguage model audio
      val tr = SpeechWhisper.transcribe model SpeechWhisper.defaultOptions audio
      val aligned = SpeechTranscript.alignWords tr
      val srt = SpeechTranscript.toSrtString aligned
      val vtt = SpeechTranscript.toVttString aligned
      val srtBack = SpeechTranscript.fromSrtString srt
      val vttBack = SpeechTranscript.fromVttString vtt

      val () = need (#language langPred = "en", "Whisper detectLanguage expected 'en'")
      val () = need (SpeechTranscript.fullText tr = "hello world",
                     "Whisper transcribe expected 'hello world', got " ^ SpeechTranscript.fullText tr)
      val () = need (SpeechTranscript.fullText srtBack = "hello world", "SRT round-trip failed")
      val () = need (SpeechTranscript.fullText vttBack = "hello world", "VTT round-trip failed")
    in
      print ("  Whisper GGUF & Subtitles: lang=" ^ #language langPred
             ^ " (" ^ fmt2 (#probability langPred) ^ "), text=\"" ^ SpeechTranscript.fullText tr
             ^ "\", words=" ^ Int.toString (List.length (SpeechTranscript.wordTimings aligned))
             ^ ", srtBytes=" ^ Int.toString (String.size srt)
             ^ ", vttBytes=" ^ Int.toString (String.size vtt) ^ "\n")
    end

  fun main () : unit =
    let
      val () = print "nlp/speech_features_asr_whisper:\n"
      val audio = makeSpeechLikeClip ()
      val _ = runFeaturesAndVad audio
      val () = runClassicalAsr ()
      val () = runMiniWhisperAndSubtitles audio
    in
      print "PASS nlp/speech_features_asr_whisper\n"
    end
end

val () = SpeechFeaturesAsrWhisperExample.main ()
