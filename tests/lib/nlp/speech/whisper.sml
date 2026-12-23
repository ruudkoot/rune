(* libraries: test/unit collections binary json audio math/float tensor tensor/io nlp nlp/speech *)
(* Unit tests for lib/nlp/speech Part 4: SpeechWhisper (M16). *)
structure SpeechWhisperTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure SE = SpeechError
  structure SW = SpeechWhisper
  structure ST = SpeechTranscript

  fun isCat cat (SE.Error {category = c, ...}) = c = cat
    | isCat _ _ = false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun f16Bits (x : real) : int =
    Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal x))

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

  fun tensorToRealList (t : Real32.real Tensor.t) : real list =
    let
      val raw = Tensor.toCompactBytes (Tensor.contiguous t)
      val n = Tensor.size t
    in
      List.tabulate (n, fn i => BinaryFloat.getF32LE (raw, i * 4))
    end

  fun mkSineAudio (freqHz : real, durSec : real, sr : int) : Audio.t =
    let
      val n = Real.round (durSec * Real.fromInt sr)
      val srR = Real.fromInt sr
    in
      Audio.tabulate {
        frames = n,
        sampleRate = sr,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved
      } (fn (i, _) => 0.4 * Math.sin (2.0 * Math.pi * freqHz * Real.fromInt i / srR))
    end

  (* ---- Quantized Block Encoders for Testing ---- *)

  fun encodeF32Block (xs : real list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (4 * List.length xs)
      val () = List.app (fn x => ByteBuf.pushF32LE (b, x)) xs
    in
      ByteBuf.toVector b
    end

  fun encodeF16Block (xs : real list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (2 * List.length xs)
      val () = List.app (fn x => ByteBuf.pushU16LE (b, f16Bits x)) xs
    in
      ByteBuf.toVector b
    end

  fun encodeQ8_0Block (d : real, qs : int list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 34
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val () = List.app (fn q =>
        let val u = if q < 0 then 256 + q else q
        in ByteBuf.pushIntByte (b, u) end) qs
    in
      ByteBuf.toVector b
    end

  fun encodeQ4_0Block (d : real, qs : int list) : Word8Vector.vector =
    (* qs has 32 signed integers in ~8..7; GGML stores j in low nibble, j+16 in high nibble *)
    let
      val b = ByteBuf.new 18
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val v = Vector.fromList qs
      fun loop j =
        if j >= 16 then ()
        else
          let
            val lo = Vector.sub (v, j) + 8
            val hi = Vector.sub (v, j + 16) + 8
          in
            ByteBuf.pushIntByte (b, lo + 16 * hi);
            loop (j + 1)
          end
    in
      loop 0;
      ByteBuf.toVector b
    end

  fun encodeQ4_1Block (d : real, m : real, qs : int list) : Word8Vector.vector =
    (* qs has 32 unsigned integers in 0..15 *)
    let
      val b = ByteBuf.new 20
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val () = ByteBuf.pushU16LE (b, f16Bits m)
      val v = Vector.fromList qs
      fun loop j =
        if j >= 16 then ()
        else
          let
            val lo = Vector.sub (v, j)
            val hi = Vector.sub (v, j + 16)
          in
            ByteBuf.pushIntByte (b, lo + 16 * hi);
            loop (j + 1)
          end
    in
      loop 0;
      ByteBuf.toVector b
    end

  fun buildGgufPayload (version : int) : Word8Vector.vector * real list * real list * real list * real list * real list =
    let
      val f32Vals = [~1.25, 0.0, 2.5, ~3.75, 0.5, 1.0, ~0.25, 4.0]
      val f16Vals = [~0.5, 0.25, 1.5, ~2.0, 3.0, 0.0, ~0.125, 0.75]
      val q8Scale = 0.25
      val q8Ints = List.tabulate (32, fn j => j - 16)
      val q8Expected = List.map (fn q => q8Scale * Real.fromInt q) q8Ints
      val q40Scale = 0.5
      val q40Ints = List.tabulate (32, fn j => (j mod 15) - 7)
      val q40Expected = List.map (fn q => q40Scale * Real.fromInt q) q40Ints
      val q41Scale = 0.25
      val q41Min = ~1.5
      val q41Ints = List.tabulate (32, fn j => (j * 3 + 1) mod 16)
      val q41Expected = List.map (fn q => q41Scale * Real.fromInt q + q41Min) q41Ints

      val pF32 = encodeF32Block f32Vals
      val pF16 = encodeF16Block f16Vals
      val pQ8 = encodeQ8_0Block (q8Scale, q8Ints)
      val pQ40 = encodeQ4_0Block (q40Scale, q40Ints)
      val pQ41 = encodeQ4_1Block (q41Scale, q41Min, q41Ints)

      fun align32 n = ((n + 31) div 32) * 32
      val off0 = 0
      val off1 = align32 (off0 + Word8Vector.length pF32)
      val off2 = align32 (off1 + Word8Vector.length pF16)
      val off3 = align32 (off2 + Word8Vector.length pQ8)
      val off4 = align32 (off3 + Word8Vector.length pQ40)

      val buf = ByteBuf.new 512
      val () = ByteBuf.pushString (buf, "GGUF")
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt version)
      val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 5)  (* tensor_count *)
      val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 12) (* kv_count *)

      val () = pushGgufKvU32 (buf, "general.alignment", 32)
      val () = pushGgufKvU32 (buf, "whisper.encoder.mel_count", 80)
      val () = pushGgufKvU32 (buf, "whisper.encoder.context_length", 4)
      val () = pushGgufKvU32 (buf, "whisper.encoder.embedding_length", 8)
      val () = pushGgufKvU32 (buf, "whisper.encoder.attention.head_count", 2)
      val () = pushGgufKvU32 (buf, "whisper.encoder.block_count", 1)
      val () = pushGgufKvU32 (buf, "whisper.decoder.context_length", 8)
      val () = pushGgufKvU32 (buf, "whisper.decoder.embedding_length", 8)
      val () = pushGgufKvU32 (buf, "whisper.decoder.attention.head_count", 2)
      val () = pushGgufKvU32 (buf, "whisper.decoder.block_count", 1)
      val () = pushGgufKvU32 (buf, "whisper.vocab_size", 4)
      val () = pushGgufKvStrArr (buf, "tokenizer.ggml.tokens", [
        "<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"
      ])

      val () = pushGgufTensorInfo (buf, "w_f32", [4, 2], 0, off0)
      val () = pushGgufTensorInfo (buf, "w_f16", [4, 2], 1, off1)
      val () = pushGgufTensorInfo (buf, "w_q8_0", [16, 2], 8, off2)
      val () = pushGgufTensorInfo (buf, "w_q4_0", [16, 2], 2, off3)
      val () = pushGgufTensorInfo (buf, "w_q4_1", [16, 2], 3, off4)

      val () = ByteBuf.padAlign (buf, 32)
      val dataBase = ByteBuf.length buf
      val () = ByteBuf.pushBytes (buf, pF32)
      val () = ByteBuf.pushZeros (buf, (dataBase + off1) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pF16)
      val () = ByteBuf.pushZeros (buf, (dataBase + off2) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pQ8)
      val () = ByteBuf.pushZeros (buf, (dataBase + off3) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pQ40)
      val () = ByteBuf.pushZeros (buf, (dataBase + off4) - ByteBuf.length buf)
      val () = ByteBuf.pushBytes (buf, pQ41)
    in
      (ByteBuf.toVector buf, f32Vals, f16Vals, q8Expected, q40Expected, q41Expected)
    end

  fun allClose (xs : real list, ys : real list, tol : real) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (a, b, tol)) (xs, ys)

  fun testGgufV2V3AndDequant () =
    let
      val (bytes3, expF32, expF16, expQ8, expQ40, expQ41) = buildGgufPayload 3
      val (bytes2, _, _, _, _, _) = buildGgufPayload 2
      val m3 = SW.loadGgufWithLimits SE.strict bytes3
      val m2 = SW.loadGgufBytes bytes2

      val tmpPath = "/tmp/rune_m16_test_" ^ Int.toString (Word8Vector.length bytes3) ^ ".gguf"
      val () =
        let val os = BinIO.openOut tmpPath
        in BinIO.output (os, bytes3); BinIO.closeOut os end
      val mFile = SW.loadGgufFile tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()

      val cfg = SW.modelConfig m3
      val tF32 = valOf (SW.getTensor (m3, "w_f32"))
      val tF16 = valOf (SW.getTensor (m3, "w_f16"))
      val tQ8 = valOf (SW.getTensor (m3, "w_q8_0"))
      val tQ40 = valOf (SW.getTensor (m3, "w_q4_0"))
      val tQ41 = valOf (SW.getTensor (m3, "w_q4_1"))
    in
      check ("gguf v3 metadata parsed",
        #nMels cfg = 80 andalso #nAudioCtx cfg = 4 andalso #nAudioState cfg = 8
        andalso #nVocab cfg = 4 andalso SW.modelVocabSize m3 = 4);
      check ("gguf v2 and file loader succeed",
        SW.modelVocabSize m2 = 4 andalso SW.modelVocabSize mFile = 4);
      check ("gguf C-order shape reversal [4,2]->[2,4] and [16,2]->[2,16]",
        Tensor.shape tF32 = [2, 4] andalso Tensor.shape tQ8 = [2, 16]);
      check ("gguf F32 exact", allClose (tensorToRealList tF32, expF32, 1e~6));
      check ("gguf F16 exact", allClose (tensorToRealList tF16, expF16, 1e~3));
      check ("gguf Q8_0 dequantizes accurately", allClose (tensorToRealList tQ8, expQ8, 1e~4));
      check ("gguf Q4_0 split-half dequantizes accurately", allClose (tensorToRealList tQ40, expQ40, 1e~4));
      check ("gguf Q4_1 split-half dequantizes accurately", allClose (tensorToRealList tQ41, expQ41, 1e~4))
    end

  (* ---- Legacy GGML (whisper.cpp ggml & ggjt) ---- *)

  fun testLegacyGgml () =
    let
      val q8Scale = 0.5
      val q8Ints = List.tabulate (32, fn j => j - 10)
      val q8Expected = List.map (fn q => q8Scale * Real.fromInt q) q8Ints

      fun mkLegacy (magic : string, withVer : bool) : Word8Vector.vector =
        let
          val buf = ByteBuf.new 256
          val () = ByteBuf.pushString (buf, magic)
          val () = if withVer then ByteBuf.pushU32LE (buf, 0w2) else ()
          (* 11 hparams *)
          val () = List.app (fn v => ByteBuf.pushU32LE (buf, Word32.fromInt v))
            [4, 4, 8, 2, 1, 8, 8, 2, 1, 80, 0]
          (* mel filters: 2 x 2 *)
          val () = ByteBuf.pushU32LE (buf, 0w2)
          val () = ByteBuf.pushU32LE (buf, 0w2)
          val () = List.app (fn x => ByteBuf.pushF32LE (buf, x)) [1.0, 2.0, 3.0, 4.0]
          (* vocab: 4 tokens *)
          val () = ByteBuf.pushU32LE (buf, 0w4)
          val () = List.app (fn s => (
            ByteBuf.pushU32LE (buf, Word32.fromInt (String.size s));
            ByteBuf.pushString (buf, s)
          )) ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "ok"]
          (* 1 Q8_0 tensor "test.q8" [32] *)
          val tName = "test.q8"
          val () = ByteBuf.pushU32LE (buf, 0w1)
          val () = ByteBuf.pushU32LE (buf, Word32.fromInt (String.size tName))
          val () = ByteBuf.pushU32LE (buf, 0w8)
          val () = ByteBuf.pushU32LE (buf, 0w32)
          val () = ByteBuf.pushString (buf, tName)
          val () = if magic = "tjgg" then ByteBuf.padAlign (buf, 32) else ()
          val () = ByteBuf.pushBytes (buf, encodeQ8_0Block (q8Scale, q8Ints))
        in
          ByteBuf.toVector buf
        end

      val mRaw = SW.loadGgufWithLimits SE.strict (mkLegacy ("lmgg", false))
      val mJt = SW.loadGgufWithLimits SE.strict (mkLegacy ("tjgg", true))
      val t1 = valOf (SW.getTensor (mRaw, "test.q8"))
      val t2 = valOf (SW.getTensor (mJt, "test.q8"))
    in
      check ("legacy ggml (0x67676d6c) loads config & Q8_0",
        #nAudioState (SW.modelConfig mRaw) = 8
        andalso allClose (tensorToRealList t1, q8Expected, 1e~4));
      check ("legacy ggjt loads aligned Q8_0",
        allClose (tensorToRealList t2, q8Expected, 1e~4))
    end

  (* ---- HuggingFace .safetensors + config.json + tokenizer.json ---- *)

  fun testSafetensorsLoading () =
    let
      val nVocab = 8
      val dModel = 8
      val tokEmb = Tensor.zeros TensorDtype.f16 [nVocab, dModel]
      val posEmb = Tensor.zeros TensorDtype.f32 [8, dModel]
      val conv1W = Tensor.zeros TensorDtype.f16 [dModel, 80, 3]
      val conv1B = Tensor.zeros TensorDtype.f32 [dModel]
      val conv2W = Tensor.zeros TensorDtype.f32 [dModel, dModel, 3]
      val conv2B = Tensor.zeros TensorDtype.f32 [dModel]

      val weightsBytes = TensorSafetensors.encode {
        metadata = [("format", "pt")],
        tensors = [
          ("model.decoder.embed_tokens.weight", DynTensor.pack tokEmb),
          ("model.decoder.embed_positions.weight", DynTensor.pack posEmb),
          ("model.encoder.conv1.weight", DynTensor.pack conv1W),
          ("model.encoder.conv1.bias", DynTensor.pack conv1B),
          ("model.encoder.conv2.weight", DynTensor.pack conv2W),
          ("model.encoder.conv2.bias", DynTensor.pack conv2B)
        ]
      }

      val configJson =
        "{\"num_mel_bins\":80,\"max_source_positions\":4,\"d_model\":8,"
        ^ "\"encoder_attention_heads\":2,\"encoder_layers\":1,"
        ^ "\"max_target_positions\":8,\"decoder_attention_heads\":2,"
        ^ "\"decoder_layers\":1,\"vocab_size\":8}"

      val tokenizerJson =
        "{\"version\":\"1.0\",\"added_tokens\":["
        ^ "{\"id\":0,\"content\":\"<|endoftext|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":1,\"content\":\"<|startoftranscript|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":2,\"content\":\"<|en|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":3,\"content\":\"<|transcribe|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":4,\"content\":\"<|notimestamps|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true}"
        ^ "],\"normalizer\":null,\"pre_tokenizer\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":false},"
        ^ "\"post_processor\":null,\"decoder\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":false},"
        ^ "\"model\":{\"type\":\"BPE\",\"unk_token\":\"<|endoftext|>\",\"vocab\":{"
        ^ "\"<|endoftext|>\":0,\"<|startoftranscript|>\":1,\"<|en|>\":2,\"<|transcribe|>\":3,\"<|notimestamps|>\":4,"
        ^ "\"hello\":5,\"\\u0120world\":6,\"!\":7},\"merges\":[]}}"

      val mMem = SW.loadSafetensorsWithLimits SE.strict {
        weightsBytes = weightsBytes,
        configJson = configJson,
        tokenizerJson = tokenizerJson
      }

      val wPath = "/tmp/rune_m16_model.safetensors"
      val cPath = "/tmp/rune_m16_config.json"
      val tPath = "/tmp/rune_m16_tokenizer.json"
      val () = (
        let val os = BinIO.openOut wPath in BinIO.output (os, weightsBytes); BinIO.closeOut os end;
        let val os = TextIO.openOut cPath in TextIO.output (os, configJson); TextIO.closeOut os end;
        let val os = TextIO.openOut tPath in TextIO.output (os, tokenizerJson); TextIO.closeOut os end
      )
      val mDisk = SW.loadSafetensors {
        weightsPath = wPath,
        configJsonPath = cPath,
        tokenizerJsonPath = tPath
      }
      val () = (
        OS.FileSys.remove wPath handle _ => ();
        OS.FileSys.remove cPath handle _ => ();
        OS.FileSys.remove tPath handle _ => ()
      )
      val cfg = SW.modelConfig mDisk
      val audio = mkSineAudio (440.0, 0.25, 16000)
      val encOut = SW.encodeAudio mDisk audio
      val langRes = SW.detectLanguage mDisk audio
    in
      check ("safetensors mem & disk config match",
        #nVocab cfg = 8 andalso #nAudioState cfg = 8 andalso SW.modelVocabSize mMem = 8);
      check ("safetensors encoder output shape [4, 8]", Tensor.shape encOut = [4, 8]);
      check ("safetensors detectLanguage returns 'en'", #language langRes = "en")
    end

  (* ---- Synthetic Mini-Whisper Forward, KV-Cache, Timestamps & Beam Search ---- *)

  fun mkUnitVec (d : int, iPos : int, iNeg : int) : real list =
    List.tabulate (d, fn k =>
      if k = iPos then 1.0 else if k = iNeg then ~1.0 else 0.0)

  fun testMiniWhisperForwardDecodeAndBeam () =
    let
      (* Build an 8-dim synthetic mini-Whisper model with 16 tokens where:
         - Non-zero encoder Conv1/Conv2/SelfAttn/MLP produce meaningful encoder states
         - CrossAttn projects encoder states to bias <|en|> over <|fr|>
         - Autoregressive KV-cached decoder emits:
             <|0.00|> "hello" <|1.00|> <|1.00|> "\196\160world" <|2.00|> <|endoftext|>
         - And a second beam-search model tests beamWidth=2 beating greedy beamWidth=1! *)
      val d = 8
      val nMels = 80
      val nAudioCtx = 4
      val nTextCtx = 12
      val nVocab = 16

      val vocab = Vector.fromList [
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
        "\196\160world",         (* 11 *)
        "alpha",                 (* 12 *)
        "beta",                  (* 13 *)
        "gamma",                 (* 14 *)
        "delta"                  (* 15 *)
      ]

      val cfg : SW.config = {
        nMels = nMels,
        nAudioCtx = nAudioCtx,
        nAudioState = d,
        nAudioHead = 2,
        nAudioLayer = 1,
        nTextCtx = nTextCtx,
        nTextState = d,
        nTextHead = 2,
        nTextLayer = 1,
        nVocab = nVocab
      }

      (* Encoder conv1/conv2 + layer0 non-zero weights *)
      val conv1W = Tensor.fromList TensorDtype.f32 ([d, nMels, 3],
        List.tabulate (d * nMels * 3, fn i =>
          if i mod 19 = 0 then r32 0.05 else r32 0.0))
      val conv1B = Tensor.full TensorDtype.f32 ([d], r32 0.1)
      val conv2W = Tensor.fromList TensorDtype.f32 ([d, d, 3],
        List.tabulate (d * d * 3, fn i =>
          if i mod 11 = 0 then r32 0.1 else r32 0.0))
      val conv2B = Tensor.full TensorDtype.f32 ([d], r32 0.05)

      (* Cross-attention: bias K/V toward dim 2 (<|en|>) so SOT step predicts "en" *)
      val crossValBias = Tensor.fromList TensorDtype.f32 ([d], List.map r32 [0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0])
      val crossOutW = Tensor.fromList TensorDtype.f32 ([d, d],
        List.tabulate (d * d, fn idx =>
          let val r = idx div d val c = idx mod d
          in if r = c then r32 1.0 else r32 0.0 end))

      (* Token embeddings & positional embeddings using orthogonal / structured patterns:
         Look at layerNorm(tokEmb[prev] + posEmb[pos]) projected by projOut:
         We make decPosEmb[pos] strongly point along the desired next token direction in projOut!
         Specifically, assign distinct directions in R^8:
           dim 0 = +1/-1 -> id 7 (<|0.00|>) / id 8 (<|1.00|>)
           dim 1 = +1/-1 -> id 10 ("hello") / id 11 (" world")
           dim 2 = +1/-1 -> id 2 (<|en|>) / id 3 (<|fr|>)
           dim 3 = +1/-1 -> id 9 (<|2.00|>) / id 0 (<|endoftext|>)
      *)
      fun zeroRow () = List.tabulate (d, fn _ => 0.0)
      fun rowAt (idx : int, sign : real) : real list =
        List.tabulate (d, fn k => if k = idx then sign else 0.0)

      (* Small tokEmb so posEmb + cross-attn dominates cleanly, while still exercising tokEmb *)
      val tokEmbRows = [
        List.map (fn x => 0.2 * x) (rowAt (3, ~1.0)), (* 0: eot *)
        zeroRow (),                                   (* 1: sot -> relies on cross-attn for lang! *)
        List.map (fn x => 0.1 * x) (rowAt (2, 1.0)),  (* 2: en *)
        List.map (fn x => 0.1 * x) (rowAt (2, ~1.0)), (* 3: fr *)
        zeroRow (),                                   (* 4: transcribe *)
        zeroRow (),                                   (* 5: translate *)
        zeroRow (),                                   (* 6: notimestamps *)
        List.map (fn x => 0.1 * x) (rowAt (0, 1.0)),  (* 7: <|0.00|> *)
        List.map (fn x => 0.1 * x) (rowAt (0, ~1.0)), (* 8: <|1.00|> *)
        List.map (fn x => 0.1 * x) (rowAt (3, 1.0)),  (* 9: <|2.00|> *)
        List.map (fn x => 0.1 * x) (rowAt (1, 1.0)),  (* 10: hello *)
        List.map (fn x => 0.1 * x) (rowAt (1, ~1.0)), (* 11: _world *)
        zeroRow (),                                   (* 12: alpha *)
        zeroRow (),                                   (* 13: beta *)
        zeroRow (),                                   (* 14: gamma *)
        zeroRow ()                                    (* 15: delta *)
      ]
      val decTokEmb = Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat tokEmbRows))

      (* projOut[tok] has +8.0 on its target axis, -8.0 on opposite *)
      val projOutRows = [
        List.map (fn x => 8.0 * x) (rowAt (3, ~1.0)), (* 0: eot *)
        zeroRow (),                                   (* 1 *)
        List.map (fn x => 8.0 * x) (rowAt (2, 1.0)),  (* 2: en *)
        List.map (fn x => 8.0 * x) (rowAt (2, ~1.0)), (* 3: fr *)
        zeroRow (),                                   (* 4 *)
        zeroRow (),                                   (* 5 *)
        zeroRow (),                                   (* 6 *)
        List.map (fn x => 8.0 * x) (rowAt (0, 1.0)),  (* 7: <|0.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (0, ~1.0)), (* 8: <|1.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (3, 1.0)),  (* 9: <|2.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (1, 1.0)),  (* 10: hello *)
        List.map (fn x => 8.0 * x) (rowAt (1, ~1.0)), (* 11: _world *)
        zeroRow (), zeroRow (), zeroRow (), zeroRow ()
      ]
      val projOut = Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat projOutRows))

      (* Prompt is [1 (<|startoftranscript|>), 2 (<|en|>), 4 (<|transcribe|>)] at pos 0, 1, 2.
         Pos 2 predicts tok 0 (<|0.00|>),
         Pos 3 predicts tok 1 ("hello"),
         Pos 4 predicts tok 2 (<|1.00|>),
         Pos 5 predicts tok 3 (<|1.00|>),
         Pos 6 predicts tok 4 ("_world"),
         Pos 7 predicts tok 5 (<|2.00|>),
         Pos 8 predicts tok 6 (<|endoftext|>). *)
      val decPosRows = [
        rowAt (2, 0.2), (* pos 0: slight en bias, reinforced by crossAttn *)
        zeroRow (),     (* pos 1 *)
        rowAt (0, 5.0), (* pos 2 -> <|0.00|> *)
        rowAt (1, 5.0), (* pos 3 -> hello *)
        rowAt (0, ~5.0),(* pos 4 -> <|1.00|> *)
        rowAt (0, ~5.0),(* pos 5 -> <|1.00|> *)
        rowAt (1, ~5.0),(* pos 6 -> _world *)
        rowAt (3, 5.0), (* pos 7 -> <|2.00|> *)
        rowAt (3, ~5.0),(* pos 8 -> <|endoftext|> *)
        zeroRow (), zeroRow (), zeroRow ()
      ]
      val decPosEmb = Tensor.fromList TensorDtype.f32 ([nTextCtx, d], List.map r32 (List.concat decPosRows))

      (* Non-zero self-attention & MLP weights in encoder and decoder to exercise all layers *)
      val smallDiag = Tensor.fromList TensorDtype.f32 ([d, d],
        List.tabulate (d * d, fn idx =>
          if idx div d = idx mod d then r32 0.05 else r32 0.0))

      val model = SW.buildSyntheticModel {
        config = cfg,
        vocab = vocab,
        weights = [
          ("model.encoder.conv1.weight", conv1W),
          ("model.encoder.conv1.bias", conv1B),
          ("model.encoder.conv2.weight", conv2W),
          ("model.encoder.conv2.bias", conv2B),
          ("model.encoder.layers.0.self_attn.q_proj.weight", smallDiag),
          ("model.encoder.layers.0.self_attn.k_proj.weight", smallDiag),
          ("model.encoder.layers.0.self_attn.v_proj.weight", smallDiag),
          ("model.encoder.layers.0.self_attn.out_proj.weight", smallDiag),
          ("model.decoder.embed_tokens.weight", decTokEmb),
          ("model.decoder.embed_positions.weight", decPosEmb),
          ("model.decoder.layers.0.self_attn.q_proj.weight", smallDiag),
          ("model.decoder.layers.0.self_attn.k_proj.weight", smallDiag),
          ("model.decoder.layers.0.self_attn.v_proj.weight", smallDiag),
          ("model.decoder.layers.0.self_attn.out_proj.weight", smallDiag),
          ("model.decoder.layers.0.encoder_attn.v_proj.bias", crossValBias),
          ("model.decoder.layers.0.encoder_attn.out_proj.weight", crossOutW),
          ("proj_out.weight", projOut)
        ]
      }

      val audio = mkSineAudio (440.0, 0.5, 16000)
      val langDet = SW.detectLanguage model audio
      val trTs = SW.transcribe model SW.defaultOptions audio
      val segs = ST.segments trTs

      val noTsOpts : SW.decode_options = {
        language = SOME "en",
        task = SW.Transcribe,
        beamWidth = 1,
        temperature = 0.0,
        maxDecodeTokens = 6,
        timestamps = false
      }
      val trNoTs = SW.transcribe model noTsOpts audio

      (* Now test Beam Search (beamWidth = 2) beating Greedy (beamWidth = 1):
         Prompt [1 (<|startoftranscript|>), 2 (<|en|>), 4 (<|transcribe|>), 6 (<|notimestamps|>)] (len 4).
         At pos 3 (last prompt token), decPosEmb[3] gives:
           dim 4 = +0.5 -> alpha (12) gets slightly higher logit (0.5 * 8 = 4.0) vs
           dim 5 = +0.47 -> beta (13) gets (0.47 * 8 = 3.76).
         So greedy picks alpha (12) at step 0!
         At step 1 (pos 4), token embedding enters residual stream:
           tokEmb[alpha=12] points along dim 7 = +5.0 -> uniform low logit across 14/15/0
           tokEmb[beta=13] points along dim 6 = +5.0 -> gamma (14) gets huge logit (10.0) -> P(gamma) ~ 1.0!
           And tokEmb[gamma=14] at pos 5 points along dim 3 = -5.0 -> eot (0)!
         So greedy path [alpha, ...] has much lower 2-step log-prob than beam path [beta, gamma, eot]! *)
      val beamTokRows = [
        rowAt (3, ~5.0), (* 0: eot *)
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (),      (* 12: alpha -> zero residual so step 1 has uniform log-prob -ln(16) *)
        rowAt (6, 5.0),  (* 13: beta  -> pushes strongly to gamma! *)
        rowAt (3, ~5.0), (* 14: gamma -> pushes strongly to eot! *)
        zeroRow ()
      ]
      val beamProjRows = [
        List.map (fn x => 10.0 * x) (rowAt (3, ~1.0)), (* 0: eot *)
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        [0.0, 0.0, 0.0, 0.0, 8.0, 0.0, 0.0, 0.0], (* 12: alpha *)
        [0.0, 0.0, 0.0, 0.0, 0.0, 8.0, 0.0, 0.0], (* 13: beta *)
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 12.0, 0.0],(* 14: gamma *)
        zeroRow ()
      ]
      val beamPosRows = [
        zeroRow (), zeroRow (), zeroRow (),
        [0.0, 0.0, 0.0, 0.0, 1.0, 0.99, 0.0, 0.0], (* pos 3: alpha slightly > beta *)
        zeroRow (),
        rowAt (3, ~1.0), (* pos 5 -> help terminate after gamma *)
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow ()
      ]
      val beamModel = SW.buildSyntheticModel {
        config = cfg,
        vocab = vocab,
        weights = [
          ("model.decoder.embed_tokens.weight",
            Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat beamTokRows))),
          ("model.decoder.embed_positions.weight",
            Tensor.fromList TensorDtype.f32 ([nTextCtx, d], List.map r32 (List.concat beamPosRows))),
          ("proj_out.weight",
            Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat beamProjRows)))
        ]
      }
      val greedyBeamTr = SW.transcribe beamModel {
        language = SOME "en", task = SW.Transcribe,
        beamWidth = 1, temperature = 1.0, maxDecodeTokens = 3, timestamps = false
      } audio
      val searchBeamTr = SW.transcribe beamModel {
        language = SOME "en", task = SW.Transcribe,
        beamWidth = 2, temperature = 1.0, maxDecodeTokens = 3, timestamps = false
      } audio
    in
      check ("detectLanguage selects 'en' with probability > 0.5",
        #language langDet = "en" andalso #probability langDet > 0.5);
      check ("transcribe extracts 2 timestamped segments", List.length segs = 2);
      check ("transcribe segment 0 [0.00, 1.00] 'hello'",
        case segs of
          s0 :: s1 :: _ =>
            approx (#startSec s0, 0.0, 1e~6)
            andalso approx (#endSec s0, 1.0, 1e~6)
            andalso #text s0 = "hello"
            andalso approx (#startSec s1, 1.0, 1e~6)
            andalso approx (#endSec s1, 2.0, 1e~6)
            andalso #text s1 = " world"
        | _ => false);
      check ("transcribe fullText = 'hello world'", ST.fullText trTs = "hello world");
      check ("transcribe language tag = SOME 'en'", ST.language trTs = SOME "en");
      check ("transcribe timestamps=false emits 1 segment",
        List.length (ST.segments trNoTs) = 1);
      check ("greedy beamWidth=1 picks 'alpha...'",
        String.isPrefix "alpha" (ST.fullText greedyBeamTr));
      check ("beam search beamWidth=2 beats greedy with 'betagamma'",
        ST.fullText searchBeamTr = "betagamma")
    end

  (* ---- Pluggable ASR_BACKEND Registry ---- *)

  fun testBackendHook () =
    let
      val cfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4
      }
      val m = SW.buildSyntheticModel {
        config = cfg,
        vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"],
        weights = []
      }
      val audio = mkSineAudio (220.0, 0.1, 16000)
      val mockTr = ST.fromSegments {
        language = SOME "nl",
        segments = [{id = 0, startSec = 0.0, endSec = 0.1, text = "mock backend",
                     speaker = NONE, confidence = SOME 0.99, words = []}]
      }
      val mockBackend : SW.asr_backend = {
        name = "mock-asr",
        transcribe = fn _ => fn _ => fn _ => SOME mockTr
      }
      val fallthroughBackend : SW.asr_backend = {
        name = "fallthrough-asr",
        transcribe = fn _ => fn _ => fn _ => NONE
      }

      val insideRes =
        SW.withBackend mockBackend (fn () =>
          ST.fullText (SW.transcribe m SW.defaultOptions audio))
      val () =
        (SW.withBackend mockBackend (fn () => raise Fail "boom")
         handle Fail _ => ())
      val afterExnRes =
        SW.withBackend fallthroughBackend (fn () =>
          ST.language (SW.transcribe m SW.defaultOptions audio))
    in
      check ("withBackend overrides transcribe", insideRes = "mock backend");
      check ("withBackend restores on exception and fallthrough works", afterExnRes = NONE)
    end

  (* ---- Adversarial Bombs & Error Handling ---- *)

  fun testBombsAndErrors () =
    let
      (* 1. 10^9 tensor count bomb in GGUF v3 *)
      val tensorBombBuf = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (tensorBombBuf, "GGUF");
        ByteBuf.pushU32LE (tensorBombBuf, 0w3);
        ByteBuf.pushU64LE (tensorBombBuf, IntInf.fromInt 1000000000);
        ByteBuf.pushU64LE (tensorBombBuf, IntInf.fromInt 0)
      )

      (* 2. 10^12 element tensor shape bomb in GGUF v3 ([1000000, 1000000]) *)
      val shapeBombBuf = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (shapeBombBuf, "GGUF");
        ByteBuf.pushU32LE (shapeBombBuf, 0w3);
        ByteBuf.pushU64LE (shapeBombBuf, IntInf.fromInt 1);
        ByteBuf.pushU64LE (shapeBombBuf, IntInf.fromInt 0);
        pushGgufTensorInfo (shapeBombBuf, "bomb", [1000000, 1000000], 0, 0)
      )

      (* 3. 10^9 metadata KV count bomb *)
      val kvBombBuf = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (kvBombBuf, "GGUF");
        ByteBuf.pushU32LE (kvBombBuf, 0w3);
        ByteBuf.pushU64LE (kvBombBuf, IntInf.fromInt 0);
        ByteBuf.pushU64LE (kvBombBuf, IntInf.fromInt 1000000000)
      )

      (* 4. Metadata array count bomb *)
      val arrBombBuf = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (arrBombBuf, "GGUF");
        ByteBuf.pushU32LE (arrBombBuf, 0w3);
        ByteBuf.pushU64LE (arrBombBuf, IntInf.fromInt 0);
        ByteBuf.pushU64LE (arrBombBuf, IntInf.fromInt 1);
        pushGgufStr (arrBombBuf, "bomb_arr");
        ByteBuf.pushU32LE (arrBombBuf, 0w9);
        ByteBuf.pushU32LE (arrBombBuf, 0w4);
        ByteBuf.pushU64LE (arrBombBuf, IntInf.fromInt 1000000000)
      )

      (* 5. Unsupported quantization type *)
      val badQuantBuf = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (badQuantBuf, "GGUF");
        ByteBuf.pushU32LE (badQuantBuf, 0w3);
        ByteBuf.pushU64LE (badQuantBuf, IntInf.fromInt 1);
        ByteBuf.pushU64LE (badQuantBuf, IntInf.fromInt 0);
        pushGgufTensorInfo (badQuantBuf, "bad", [32], 99, 0)
      )

      (* 6. Bad magic *)
      val badMagic = Byte.stringToBytes "NOPE\000\000\000\000\000\000\000\000"

      val cfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4
      }
      val m = SW.buildSyntheticModel {
        config = cfg,
        vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"],
        weights = []
      }
      val audio = mkSineAudio (220.0, 0.1, 16000)
    in
      raises ("GGUF 10^9 tensor count bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SE.strict (ByteBuf.toVector tensorBombBuf));
      raises ("GGUF 10^12 tensor shape bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SE.strict (ByteBuf.toVector shapeBombBuf));
      raises ("GGUF 10^9 metadata KV bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SE.strict (ByteBuf.toVector kvBombBuf));
      raises ("GGUF metadata array count bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SE.strict (ByteBuf.toVector arrBombBuf));
      raises ("GGUF unsupported quantization type rejected", isCat SE.Quantization, fn () =>
        SW.loadGgufBytes (ByteBuf.toVector badQuantBuf));
      raises ("GGUF invalid magic rejected", isCat SE.ModelFormat, fn () =>
        SW.loadGgufBytes badMagic);
      raises ("transcribe rejects beamWidth > maxBeamWidth", isCat SE.LimitExceeded, fn () =>
        SW.transcribeWithLimits SE.strict m {
          language = NONE, task = SW.Transcribe, beamWidth = 32,
          temperature = 0.0, maxDecodeTokens = 8, timestamps = false
        } audio)
    end

  val tests =
    Test.describe "nlp/speech/whisper"
      [Test.it "gguf-v2-v3-and-dequant" testGgufV2V3AndDequant,
       Test.it "legacy-ggml" testLegacyGgml,
       Test.it "safetensors-loading" testSafetensorsLoading,
       Test.it "mini-whisper-forward-decode-beam" testMiniWhisperForwardDecodeAndBeam,
       Test.it "asr-backend-hook" testBackendHook,
       Test.it "bombs-and-errors" testBombsAndErrors]
end

structure SpeechWhisperMain = Main (struct val name = "nlp/speech/whisper" val tests = SpeechWhisperTests.tests end)
val () = SpeechWhisperMain.main ()
