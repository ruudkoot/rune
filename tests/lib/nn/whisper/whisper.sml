(* libraries: test/unit test/property collections binary audio math/float tensor tensor/io nlp nlp/tokenizers nlp/speech nn nn/llm nn/whisper *)
(* Unit and property tests for lib/nn/whisper (SpeechWhisper, M8 Wave 2B:
   Gguf/GgufQuant with Q4_K/Q5_K/Q6_K, LlmKvCache, NnOps/NnBackend, B37). *)
structure NnWhisperTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure SE = SpeechError
  structure SL = SpeechLimits
  structure SW = SpeechWhisper
  structure ST = SpeechTranscript
  structure GQ = GgufQuant
  structure NB = NnBackend

  fun isCat cat (SE.Error {code = c, ...}) = c = cat
    | isCat _ _ = false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun f16Bits (x : real) : int =
    Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal x))

  fun f16Round (x : real) : real =
    TensorDtype.Float16.toReal (TensorDtype.Float16.fromReal x)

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
      val m3 = SW.loadGgufWithLimits SL.strict bytes3
      val m2 = SW.loadGgufBytes bytes2

      val tmpPath = "/tmp/rune_m16_test_" ^ Int.toString (Word8Vector.length bytes3) ^ ".gguf"
      val () =
        let val os = BinIO.openOut tmpPath
        in BinIO.output (os, bytes3); BinIO.closeOut os end
      val mFile = SW.loadGgufFile tmpPath
        handle ex => (OS.FileSys.remove tmpPath handle _ => (); raise ex)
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

  (* ---- B23: K-Quant (Q4_K / Q5_K / Q6_K) Support in GGUF & Legacy GGML ---- *)

  fun testKQuantSupportB23 () =
    let
      val refVec = Tensor.tabulate TensorDtype.f32 ([256], fn idx =>
        case idx of
          [c] => r32 (Math.sin (Real.fromInt c * 0.05) * 1.5)
        | _ => r32 0.0)
      val refList = tensorToRealList refVec
      val qtQ4K = GQ.quantize GQ.Q4_K refVec
      val qtQ5K = GQ.quantize GQ.Q5_K refVec
      val qtQ6K = GQ.quantize GQ.Q6_K refVec

      val ggufBytes = Gguf.encode {
        metadata = [
          ("general.alignment", Gguf.KvUInt32 (Word32.fromInt 32)),
          ("whisper.encoder.mel_count", Gguf.KvUInt32 (Word32.fromInt 80)),
          ("whisper.encoder.context_length", Gguf.KvUInt32 (Word32.fromInt 4)),
          ("whisper.encoder.embedding_length", Gguf.KvUInt32 (Word32.fromInt 8)),
          ("whisper.encoder.attention.head_count", Gguf.KvUInt32 (Word32.fromInt 2)),
          ("whisper.encoder.block_count", Gguf.KvUInt32 (Word32.fromInt 1)),
          ("whisper.decoder.context_length", Gguf.KvUInt32 (Word32.fromInt 8)),
          ("whisper.decoder.embedding_length", Gguf.KvUInt32 (Word32.fromInt 8)),
          ("whisper.decoder.attention.head_count", Gguf.KvUInt32 (Word32.fromInt 2)),
          ("whisper.decoder.block_count", Gguf.KvUInt32 (Word32.fromInt 1)),
          ("whisper.vocab_size", Gguf.KvUInt32 (Word32.fromInt 4)),
          ("tokenizer.ggml.tokens", Gguf.KvArray {
            elemType = Gguf.KvTypeString,
            items = List.map Gguf.KvString ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"]
          })
        ],
        tensors = [("w_q4k", qtQ4K), ("w_q5k", qtQ5K), ("w_q6k", qtQ6K)]
      }
      val mGguf = SW.loadGgufWithLimits SL.strict ggufBytes

      fun maxAbsDiff (xs : real list, ys : real list) : real =
        ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (a - b))) 0.0 (xs, ys)

      val dQ4K = maxAbsDiff (refList, tensorToRealList (valOf (SW.getTensor (mGguf, "w_q4k"))))
      val dQ5K = maxAbsDiff (refList, tensorToRealList (valOf (SW.getTensor (mGguf, "w_q5k"))))
      val dQ6K = maxAbsDiff (refList, tensorToRealList (valOf (SW.getTensor (mGguf, "w_q6k"))))

      (* Also verify legacy GGML .bin supports K-quants via GgufQuant *)
      val legacyBuf = ByteBuf.new 512
      val () = ByteBuf.pushString (legacyBuf, "tjgg")
      val () = ByteBuf.pushU32LE (legacyBuf, 0w2)
      val () = List.app (fn v => ByteBuf.pushU32LE (legacyBuf, Word32.fromInt v))
        [4, 4, 8, 2, 1, 8, 8, 2, 1, 80, 0]
      val () = ByteBuf.pushU32LE (legacyBuf, 0w1)
      val () = ByteBuf.pushU32LE (legacyBuf, 0w1)
      val () = ByteBuf.pushF32LE (legacyBuf, 1.0)
      val () = ByteBuf.pushU32LE (legacyBuf, 0w4)
      val () = List.app (fn s => (
        ByteBuf.pushU32LE (legacyBuf, Word32.fromInt (String.size s));
        ByteBuf.pushString (legacyBuf, s)
      )) ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "ok"]
      val tName = "w_q6k_bin"
      val () = ByteBuf.pushU32LE (legacyBuf, 0w1)
      val () = ByteBuf.pushU32LE (legacyBuf, Word32.fromInt (String.size tName))
      val () = ByteBuf.pushU32LE (legacyBuf, Word32.fromInt (GQ.typeToId GQ.Q6_K))
      val () = ByteBuf.pushU32LE (legacyBuf, 0w256)
      val () = ByteBuf.pushString (legacyBuf, tName)
      val () = ByteBuf.padAlign (legacyBuf, 32)
      val () = ByteBuf.pushBytes (legacyBuf, #bytes qtQ6K)
      val mLegacy = SW.loadGgufWithLimits SL.strict (ByteBuf.toVector legacyBuf)
      val dLegacyQ6K = maxAbsDiff (refList, tensorToRealList (valOf (SW.getTensor (mLegacy, "w_q6k_bin"))))
    in
      check ("B23 GGUF Q4_K dequantizes accurately (< 0.25)", dQ4K < 0.25);
      check ("B23 GGUF Q5_K dequantizes accurately (< 0.15)", dQ5K < 0.15);
      check ("B23 GGUF Q6_K dequantizes accurately (< 0.08)", dQ6K < 0.08);
      check ("B23 legacy GGML Q6_K dequantizes accurately (< 0.08)", dLegacyQ6K < 0.08)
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

      val mRaw = SW.loadGgufWithLimits SL.strict (mkLegacy ("lmgg", false))
      val mJt = SW.loadGgufWithLimits SL.strict (mkLegacy ("tjgg", true))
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

      val mMem = SW.loadSafetensorsWithLimits SL.strict {
        weightsBytes = weightsBytes,
        configJson = configJson,
        tokenizerJson = tokenizerJson
      }

      val wPath = "/tmp/rune_m16_model.safetensors"
      val cPath = "/tmp/rune_m16_config.json"
      val tPath = "/tmp/rune_m16_tokenizer.json"
      fun cleanup () = (
        OS.FileSys.remove wPath handle _ => ();
        OS.FileSys.remove cPath handle _ => ();
        OS.FileSys.remove tPath handle _ => ()
      )
      val () = (
        let val os = BinIO.openOut wPath in BinIO.output (os, weightsBytes); BinIO.closeOut os end;
        let val os = TextIO.openOut cPath in TextIO.output (os, configJson); TextIO.closeOut os end;
        let val os = TextIO.openOut tPath in TextIO.output (os, tokenizerJson); TextIO.closeOut os end
      )
      val mDisk = SW.loadSafetensors {
        weightsPath = wPath,
        configJsonPath = cPath,
        tokenizerJsonPath = tPath
      } handle ex => (cleanup (); raise ex)
      val () = cleanup ()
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

  fun testMiniWhisperForwardDecodeAndBeam () =
    let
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

      val conv1W = Tensor.fromList TensorDtype.f32 ([d, nMels, 3],
        List.tabulate (d * nMels * 3, fn i =>
          if i mod 19 = 0 then r32 0.05 else r32 0.0))
      val conv1B = Tensor.full TensorDtype.f32 ([d], r32 0.1)
      val conv2W = Tensor.fromList TensorDtype.f32 ([d, d, 3],
        List.tabulate (d * d * 3, fn i =>
          if i mod 11 = 0 then r32 0.1 else r32 0.0))
      val conv2B = Tensor.full TensorDtype.f32 ([d], r32 0.05)

      val crossValBias = Tensor.fromList TensorDtype.f32 ([d], List.map r32 [0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0])
      val crossOutW = Tensor.fromList TensorDtype.f32 ([d, d],
        List.tabulate (d * d, fn idx =>
          let val r = idx div d val c = idx mod d
          in if r = c then r32 1.0 else r32 0.0 end))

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
        List.map (fn x => 0.1 * x) (rowAt (1, ~1.0)),
        zeroRow (), zeroRow (), zeroRow (), zeroRow ()
      ]
      val decTokEmb = Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat tokEmbRows))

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
        List.map (fn x => 8.0 * x) (rowAt (1, ~1.0)),
        zeroRow (), zeroRow (), zeroRow (), zeroRow ()
      ]
      val projOut = Tensor.fromList TensorDtype.f32 ([nVocab, d], List.map r32 (List.concat projOutRows))

      val decPosRows = [
        rowAt (2, 0.2),
        zeroRow (),
        rowAt (0, 5.0),
        rowAt (1, 5.0),
        rowAt (0, ~5.0),
        rowAt (0, ~5.0),
        rowAt (1, ~5.0),
        rowAt (3, 5.0),
        rowAt (3, ~5.0),
        zeroRow (), zeroRow (), zeroRow ()
      ]
      val decPosEmb = Tensor.fromList TensorDtype.f32 ([nTextCtx, d], List.map r32 (List.concat decPosRows))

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
      val sdpaCalls = ref 0
      val nnProbe : NB.backend = {
        name = "probe-nn",
        conv2dForward = fn _ => NONE,
        sdpaForward = fn _ => (sdpaCalls := !sdpaCalls + 1; NONE),
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val trTs = NB.withBackend nnProbe (fn () =>
        SW.transcribe model SW.defaultOptions audio)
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

      val beamTokRows = [
        rowAt (3, ~5.0),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (),
        rowAt (6, 5.0),
        rowAt (3, ~5.0),
        zeroRow ()
      ]
      val beamProjRows = [
        List.map (fn x => 10.0 * x) (rowAt (3, ~1.0)),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (),
        [0.0, 0.0, 0.0, 0.0, 8.0, 0.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 0.0, 0.0, 8.0, 0.0, 0.0],
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 12.0, 0.0],
        zeroRow ()
      ]
      val beamPosRows = [
        zeroRow (), zeroRow (), zeroRow (),
        [0.0, 0.0, 0.0, 0.0, 1.0, 0.99, 0.0, 0.0],
        zeroRow (),
        rowAt (3, ~1.0),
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
      check ("NnOps.scaledDotProductAttention dispatches through NnBackend", !sdpaCalls > 0);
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

  (* ---- Canonical Backend Registry (B37) ---- *)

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

      val initialName = #name (SW.currentBackend ())
      val () = SW.registerBackend mockBackend
      val regRes = ST.fullText (SW.transcribe m SW.defaultOptions audio)
      val () = SW.registerBackend SW.pureBackend
      val resetLang = ST.language (SW.transcribe m SW.defaultOptions audio)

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
      check ("B37 currentBackend starts as pure-sml",
        initialName = "pure-sml" andalso #name SW.pureBackend = "pure-sml");
      check ("B37 registerBackend activates and pureBackend resets",
        regRes = "mock backend" andalso resetLang = NONE);
      check ("B37 withBackend overrides transcribe", insideRes = "mock backend");
      check ("B37 withBackend restores on exception and fallthrough works", afterExnRes = NONE)
    end

  (* ---- Adversarial Bombs & Error Handling ---- *)

  fun testBombsAndErrors () =
    let
      val tensorBombBuf = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (tensorBombBuf, "GGUF");
        ByteBuf.pushU32LE (tensorBombBuf, 0w3);
        ByteBuf.pushU64LE (tensorBombBuf, IntInf.fromInt 1000000000);
        ByteBuf.pushU64LE (tensorBombBuf, IntInf.fromInt 0)
      )

      val shapeBombBuf = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (shapeBombBuf, "GGUF");
        ByteBuf.pushU32LE (shapeBombBuf, 0w3);
        ByteBuf.pushU64LE (shapeBombBuf, IntInf.fromInt 1);
        ByteBuf.pushU64LE (shapeBombBuf, IntInf.fromInt 0);
        pushGgufTensorInfo (shapeBombBuf, "bomb", [1000000, 1000000], 0, 0)
      )

      val kvBombBuf = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (kvBombBuf, "GGUF");
        ByteBuf.pushU32LE (kvBombBuf, 0w3);
        ByteBuf.pushU64LE (kvBombBuf, IntInf.fromInt 0);
        ByteBuf.pushU64LE (kvBombBuf, IntInf.fromInt 1000000000)
      )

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

      val badQuantBuf = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (badQuantBuf, "GGUF");
        ByteBuf.pushU32LE (badQuantBuf, 0w3);
        ByteBuf.pushU64LE (badQuantBuf, IntInf.fromInt 1);
        ByteBuf.pushU64LE (badQuantBuf, IntInf.fromInt 0);
        pushGgufTensorInfo (badQuantBuf, "bad", [32], 99, 0)
      )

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
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector tensorBombBuf));
      raises ("GGUF 10^12 tensor shape bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector shapeBombBuf));
      raises ("GGUF 10^9 metadata KV bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector kvBombBuf));
      raises ("GGUF metadata array count bomb rejected", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector arrBombBuf));
      raises ("GGUF unsupported quantization type rejected", isCat SE.Quantization, fn () =>
        SW.loadGgufBytes (ByteBuf.toVector badQuantBuf));
      raises ("GGUF invalid magic rejected", isCat SE.ModelFormat, fn () =>
        SW.loadGgufBytes badMagic);
      raises ("transcribe rejects beamWidth > maxBeamWidth", isCat SE.LimitExceeded, fn () =>
        SW.transcribeWithLimits SL.strict m {
          language = NONE, task = SW.Transcribe, beamWidth = 32,
          temperature = 0.0, maxDecodeTokens = 8, timestamps = false
        } audio)
    end

  (* ---- QuickCheck GGUF Quant/Dequant Bounds ---- *)

  fun propWhisperGgufQuantBounds () =
    let
      val propCfg : Check.config = {
        tests = 30,
        maxSize = 12,
        maxDiscards = 100,
        maxShrinks = 20,
        seed = SOME (0w20261223 : Word64.word),
        exhaustiveBelow = 0,
        smallScope = 8
      }
      fun genRealScaled (lo : int, hi : int, scale : real) : real Gen.gen =
        Gen.map (fn k => Real.fromInt k * scale) (Gen.intRange (lo, hi))
      val genBlockVals = Gen.listOf (Gen.return 32) (genRealScaled (~500, 500, 0.01))
      val genScale = genRealScaled (~200, 200, 0.01)
      val genMin = genRealScaled (~200, 200, 0.01)
      val genQCase = Gen.triple (genBlockVals, genScale, genMin)
      val arbQCase = {
        gen = genQCase,
        co = Co.int o (fn (xs, _, _) => List.length xs),
        show = fn (_, d, m) => "d=" ^ Real.toString d ^ " m=" ^ Real.toString m,
        eq = NONE
      }

      fun roundIntClamp (x : real, lo : int, hi : int) : int =
        let val r = Real.round x
        in if r < lo then lo else if r > hi then hi else r end

      fun checkQuant (xs, dRaw, mRaw) =
        let
          val maxAbs = List.foldl (fn (x, mx) => Real.max (mx, Real.abs x)) 0.0 xs
          val minVal = List.foldl Real.min (hd xs) (tl xs)
          val maxVal = List.foldl Real.max (hd xs) (tl xs)

          val dQ8 = if maxAbs < 1.0e~6 then 0.0 else maxAbs / 127.0
          val dQ8F16 = f16Round dQ8
          val q8Ints =
            if Real.abs dQ8F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp (x / dQ8F16, ~128, 127)) xs

          val dQ40 = if maxAbs < 1.0e~6 then 0.0 else maxAbs / 7.0
          val dQ40F16 = f16Round dQ40
          val q40Ints =
            if Real.abs dQ40F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp (x / dQ40F16, ~8, 7)) xs

          val span = maxVal - minVal
          val dQ41 = if span < 1.0e~6 then 0.0 else span / 15.0
          val dQ41F16 = f16Round dQ41
          val mQ41F16 = f16Round minVal
          val q41Ints =
            if Real.abs dQ41F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp ((x - mQ41F16) / dQ41F16, 0, 15)) xs

          val dRawF16 = f16Round dRaw
          val mRawF16 = f16Round mRaw
          val rawQ41Ints = List.tabulate (32, fn i => (i * 5 + 3) mod 16)

          val pF32 = encodeF32Block xs
          val pF16 = encodeF16Block xs
          val pQ8 = encodeQ8_0Block (dQ8, q8Ints)
          val pQ40 = encodeQ4_0Block (dQ40, q40Ints)
          val pQ41 = encodeQ4_1Block (dQ41, minVal, q41Ints)
          val pQ41Signed = encodeQ4_1Block (dRaw, mRaw, rawQ41Ints)

          fun align32 n = ((n + 31) div 32) * 32
          val off0 = 0
          val off1 = align32 (off0 + Word8Vector.length pF32)
          val off2 = align32 (off1 + Word8Vector.length pF16)
          val off3 = align32 (off2 + Word8Vector.length pQ8)
          val off4 = align32 (off3 + Word8Vector.length pQ40)
          val off5 = align32 (off4 + Word8Vector.length pQ41)

          val buf = ByteBuf.new 1024
          val () = ByteBuf.pushString (buf, "GGUF")
          val () = ByteBuf.pushU32LE (buf, 0w3)
          val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 6)
          val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 12)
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
            "<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "ok"
          ])
          val () = pushGgufTensorInfo (buf, "w_f32", [32], 0, off0)
          val () = pushGgufTensorInfo (buf, "w_f16", [32], 1, off1)
          val () = pushGgufTensorInfo (buf, "w_q8_0", [32], 8, off2)
          val () = pushGgufTensorInfo (buf, "w_q4_0", [32], 2, off3)
          val () = pushGgufTensorInfo (buf, "w_q4_1", [32], 3, off4)
          val () = pushGgufTensorInfo (buf, "w_q4_1s", [32], 3, off5)
          val () = ByteBuf.padAlign (buf, 32)
          val base = ByteBuf.length buf
          val () = ByteBuf.pushBytes (buf, pF32)
          val () = ByteBuf.pushZeros (buf, (base + off1) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pF16)
          val () = ByteBuf.pushZeros (buf, (base + off2) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ8)
          val () = ByteBuf.pushZeros (buf, (base + off3) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ40)
          val () = ByteBuf.pushZeros (buf, (base + off4) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ41)
          val () = ByteBuf.pushZeros (buf, (base + off5) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ41Signed)

          val model = SW.loadGgufWithLimits SL.strict (ByteBuf.toVector buf)
          val outF32 = tensorToRealList (valOf (SW.getTensor (model, "w_f32")))
          val outF16 = tensorToRealList (valOf (SW.getTensor (model, "w_f16")))
          val outQ8 = tensorToRealList (valOf (SW.getTensor (model, "w_q8_0")))
          val outQ40 = tensorToRealList (valOf (SW.getTensor (model, "w_q4_0")))
          val outQ41 = tensorToRealList (valOf (SW.getTensor (model, "w_q4_1")))
          val outQ41S = tensorToRealList (valOf (SW.getTensor (model, "w_q4_1s")))

          val allFinite =
            List.all (fn lst => List.all Real.isFinite lst)
              [outF32, outF16, outQ8, outQ40, outQ41, outQ41S]

          val f32Ok = ListPair.all (fn (a, b) => approx (a, b, 1.0e~6)) (xs, outF32)
          val f16Ok = ListPair.all (fn (a, b) =>
            approx (a, b, 0.002 * Real.abs a + 1.0e~3)) (xs, outF16)

          val q8StepTol = 0.55 * Real.abs dQ8F16 + 0.02
          val q8ExactOk = ListPair.all (fn (q, y) =>
            approx (dQ8F16 * Real.fromInt q, y, 1.0e~4)) (q8Ints, outQ8)
          val q8BoundOk = ListPair.all (fn (x, y) =>
            approx (x, y, q8StepTol)
            andalso y >= ~128.0 * Real.abs dQ8F16 - 1.0e~4
            andalso y <= 127.0 * Real.abs dQ8F16 + 1.0e~4) (xs, outQ8)

          val q40StepTol = 0.55 * Real.abs dQ40F16 + 0.02
          val q40ExactOk = ListPair.all (fn (q, y) =>
            approx (dQ40F16 * Real.fromInt q, y, 1.0e~4)) (q40Ints, outQ40)
          val q40BoundOk = ListPair.all (fn (x, y) =>
            approx (x, y, q40StepTol)
            andalso y >= ~8.0 * Real.abs dQ40F16 - 1.0e~4
            andalso y <= 7.0 * Real.abs dQ40F16 + 1.0e~4) (xs, outQ40)

          val q41StepTol = 0.55 * Real.abs dQ41F16 + 0.02
          val q41ExactOk = ListPair.all (fn (q, y) =>
            approx (dQ41F16 * Real.fromInt q + mQ41F16, y, 1.0e~4)) (q41Ints, outQ41)
          val q41BoundOk = ListPair.all (fn (x, y) =>
            approx (x, y, q41StepTol)
            andalso y >= mQ41F16 - 1.0e~4
            andalso y <= mQ41F16 + 15.0 * Real.abs dQ41F16 + 1.0e~4) (xs, outQ41)

          val sLo = Real.min (mRawF16, mRawF16 + 15.0 * dRawF16) - 1.0e~4
          val sHi = Real.max (mRawF16, mRawF16 + 15.0 * dRawF16) + 1.0e~4
          val q41SOk = ListPair.all (fn (q, y) =>
            approx (dRawF16 * Real.fromInt q + mRawF16, y, 1.0e~4)
            andalso y >= sLo andalso y <= sHi) (rawQ41Ints, outQ41S)
        in
          allFinite
          andalso f32Ok andalso f16Ok
          andalso q8ExactOk andalso q8BoundOk
          andalso q40ExactOk andalso q40BoundOk
          andalso q41ExactOk andalso q41BoundOk
          andalso q41SOk
        end
    in
      check ("SpeechWhisper GGUF F32/F16/Q8_0/Q4_0/Q4_1 quant/dequant bounds & finiteness",
        Check.passed (Check.check propCfg "whisper-gguf-quant-bounds"
          (Prop.forAll arbQCase (Prop.holds o checkQuant))))
    end

  (* ---- Audit Regression Tests: Audio Edge Cases, Sinusoids & 30s Chunking ---- *)

  fun testAudioEdgeCasesAndSinusoids () =
    let
      val d = 8
      val cfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = d, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 12, nTextState = d, nTextHead = 2, nTextLayer = 1, nVocab = 12
      }
      val vocab = Vector.fromList [
        "<|endoftext|>",         (* 0 *)
        "<|startoftranscript|>", (* 1 *)
        "<|en|>",                (* 2 *)
        "<|fr|>",                (* 3 *)
        "<|transcribe|>",        (* 4 *)
        "<|notimestamps|>",      (* 5 *)
        "<|0.00|>",              (* 6 *)
        "<|1.00|>",              (* 7 *)
        "<|2.00|>",              (* 8 *)
        "hello",                 (* 9 *)
        "\196\160world",         (* 10 *)
        "ok"                     (* 11 *)
      ]
      fun zeroRow () = List.tabulate (d, fn _ => 0.0)
      fun rowAt (idx : int, sign : real) : real list =
        List.tabulate (d, fn k => if k = idx then sign else 0.0)

      (* Pure sinusoid oracle model: zero conv/attn/mlp -> encOut = LayerNorm(sinusoids(4, 8)) *)
      val sinModel = SW.buildSyntheticModel {config = cfg, vocab = vocab, weights = []}
      val silence16k = Audio.silence {
        frames = 1600, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val empty16k = Audio.silence {
        frames = 0, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val empty44k = Audio.silence {
        frames = 0, sampleRate = 44100, format = Audio.F32,
        layout = Audio.Stereo, packing = Audio.Interleaved
      }
      val nanVal = 0.0 / 0.0
      val nanInfAudio = Audio.tabulate {
        frames = 800, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (i, _) =>
        if i mod 5 = 0 then nanVal
        else if i mod 5 = 1 then Real.posInf
        else if i mod 5 = 2 then Real.negInf
        else 0.1 * Math.sin (Real.fromInt i * 0.05))

      val encSil = SW.encodeAudio sinModel silence16k
      val encEmpty16 = SW.encodeAudio sinModel empty16k
      val encEmpty44 = SW.encodeAudio sinModel empty44k
      val encNan = SW.encodeAudio sinModel nanInfAudio
      val encVals = tensorToRealList encSil

      (* Python oracle LayerNorm(sinusoids(4, 8)) rows 0..3 *)
      val expSinLn = [
        ~0.999980, ~0.999980, ~0.999980, ~0.999980,  0.999980,  0.999980,  0.999980,  0.999980,
         0.654331, ~1.153298, ~1.253890, ~1.258561, ~0.030388,  1.012305,  1.014748,  1.014754,
         0.843041, ~0.650156, ~0.811781, ~0.819295, ~1.580608,  1.001023,  1.008879,  1.008896,
        ~0.223817, ~0.227407, ~0.432022, ~0.441551, ~1.972733,  1.089210,  1.104144,  1.104176
      ]

      val trEmpty = SW.transcribe sinModel SW.defaultOptions empty16k
      val trNan = SW.transcribe sinModel SW.defaultOptions nanInfAudio
      val langNan = SW.detectLanguage sinModel nanInfAudio

      (* >30s chunking test: 35s silence clip (560,000 frames @ 16kHz -> 2 windows: [0,30], [30,35]) *)
      val chunkProj = [
        List.map (fn x => 8.0 * x) (rowAt (3, ~1.0)), (* 0: eot *)
        zeroRow (),                                    (* 1: sot *)
        List.map (fn x => 8.0 * x) (rowAt (2, 1.0)),  (* 2: en *)
        List.map (fn x => 8.0 * x) (rowAt (2, ~1.0)), (* 3: fr *)
        zeroRow (), zeroRow (),                        (* 4, 5 *)
        List.map (fn x => 8.0 * x) (rowAt (0, 1.0)),  (* 6: <|0.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (0, ~1.0)), (* 7: <|1.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (3, 1.0)),  (* 8: <|2.00|> *)
        List.map (fn x => 8.0 * x) (rowAt (1, 1.0)),  (* 9: hello *)
        List.map (fn x => 8.0 * x) (rowAt (1, ~1.0)), (* 10:  world *)
        zeroRow ()                                     (* 11: ok *)
      ]
      val chunkPos = [
        rowAt (2, 1.0),    (* 0: sot -> en *)
        zeroRow (),        (* 1: en *)
        rowAt (0, 5.0),    (* 2: transcribe -> <|0.00|> *)
        rowAt (1, 5.0),    (* 3: <|0.00|> -> hello *)
        rowAt (0, ~5.0),   (* 4: hello -> <|1.00|> *)
        rowAt (3, ~5.0),   (* 5: <|1.00|> -> eot *)
        zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow (), zeroRow ()
      ]
      val chunkModel = SW.buildSyntheticModel {
        config = cfg,
        vocab = vocab,
        weights = [
          ("model.decoder.embed_positions.weight",
            Tensor.fromList TensorDtype.f32 ([12, d], List.map r32 (List.concat chunkPos))),
          ("proj_out.weight",
            Tensor.fromList TensorDtype.f32 ([12, d], List.map r32 (List.concat chunkProj)))
        ]
      }
      val longClip = Audio.silence {
        frames = 560000, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val trLongTs = SW.transcribe chunkModel SW.defaultOptions longClip
      val longSegs = ST.segments trLongTs
      val trLongNoTs = SW.transcribe chunkModel {
        language = SOME "en", task = SW.Transcribe, beamWidth = 1,
        temperature = 0.0, maxDecodeTokens = 4, timestamps = false
      } longClip
      val longNoTsSegs = ST.segments trLongNoTs
    in
      check ("encoder sinusoids match OpenAI Whisper formula",
        allClose (encVals, expSinLn, 1.0e~4));
      check ("empty 16kHz & 44.1kHz stereo audio encode finitely",
        List.all Real.isFinite (tensorToRealList encEmpty16)
        andalso List.all Real.isFinite (tensorToRealList encEmpty44));
      check ("NaN/+Inf/-Inf audio produces finite encoder & language detection",
        List.all Real.isFinite (tensorToRealList encNan)
        andalso Real.isFinite (#probability langNan)
        andalso approx (ST.durationSec trEmpty, 0.0, 1.0e~6)
        andalso approx (ST.durationSec trNan, 0.05, 1.0e~4));
      check (">30s audio (35s) chunks into 2 timestamped segments shifted by +30s",
        approx (ST.durationSec trLongTs, 35.0, 1.0e~4)
        andalso ST.language trLongTs = SOME "en"
        andalso
        (case longSegs of
           [s0, s1] =>
             #id s0 = 0 andalso approx (#startSec s0, 0.0, 1.0e~5) andalso approx (#endSec s0, 1.0, 1.0e~5)
             andalso #text s0 = "hello"
             andalso #id s1 = 1 andalso approx (#startSec s1, 30.0, 1.0e~5) andalso approx (#endSec s1, 31.0, 1.0e~5)
             andalso #text s1 = "hello"
         | _ => false));
      check (">30s audio with timestamps=false chunks into [0,30] and [30,35]",
        case longNoTsSegs of
          [s0, s1] =>
            #id s0 = 0 andalso approx (#startSec s0, 0.0, 1.0e~5) andalso approx (#endSec s0, 30.0, 1.0e~4)
            andalso #id s1 = 1 andalso approx (#startSec s1, 30.0, 1.0e~4) andalso approx (#endSec s1, 35.0, 1.0e~4)
        | _ => false)
    end

  (* ---- Audit Regression Tests: Timestamp Rules, Special Suppression & No-EOT Vocab ---- *)

  fun testTimestampRulesAndSuppression () =
    let
      val d = 8
      val vocab = Vector.fromList [
        "<|endoftext|>",         (* 0 *)
        "<|startoftranscript|>", (* 1 *)
        "<|transcribe|>",        (* 2 *)
        "<|nospeech|>",          (* 3 *)
        "<|0.00|>",              (* 4 *)
        "<|1.00|>",              (* 5 *)
        "<|2.00|>",              (* 6 *)
        "<|1.2.3|>",             (* 7: malformed timestamp -> suppressed special *)
        "hello",                 (* 8 *)
        "world",                 (* 9 *)
        "<|en|>",                (* 10 *)
        " "                      (* 11: blank token *)
      ]
      val cfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = d, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 12, nTextState = d, nTextHead = 2, nTextLayer = 1, nVocab = 12
      }
      fun zeroRow () = List.tabulate (d, fn _ => 0.0)
      val proj = [
        [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 0: eot *)
        zeroRow (), zeroRow (),
        [0.0, 5.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 3: nospeech *)
        [0.0, 0.0, 4.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 4: <|0.00|> *)
        [0.0, 0.0, 0.0, 5.0, 0.0, 0.0, 0.0, 0.0], (* 5: <|1.00|> *)
        [0.0, 0.0, 0.0, 0.0, 4.0, 0.0, 0.0, 0.0], (* 6: <|2.00|> *)
        [0.0, 0.0, 0.0, 0.0, 0.0, 6.0, 0.0, 0.0], (* 7: <|1.2.3|> *)
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 6.0, 0.0], (* 8: hello *)
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 6.0], (* 9: world *)
        zeroRow (), zeroRow ()
      ]
      val pos = [
        zeroRow (), zeroRow (),
        [0.0, 2.0, 2.0, 0.0, 0.0, 2.0, 2.0, 0.0], (* pos 2 -> step 0: tries hello/1.2.3/nospeech; forced <|0.00|> *)
        [0.0, 2.0, 0.0, 3.0, 0.0, 0.0, 2.0, 0.0], (* pos 3 -> step 1: tries <|1.00|>; forced hello *)
        [0.0, 0.0, 3.0, 0.0, 2.0, 0.0, 0.0, 0.0], (* pos 4 -> step 2: tries <|0.00|>; forced <|2.00|> *)
        [0.0, 0.0, 0.0, 3.0, 2.0, 0.0, 0.0, 3.0], (* pos 5 -> step 3: tries world/<|1.00|>; forced <|2.00|> *)
        [0.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 2.0], (* pos 6 -> step 4: tries 3rd ts; forced world *)
        [0.0, 0.0, 0.0, 3.0, 2.0, 0.0, 0.0, 0.0], (* pos 7 -> step 5: tries backwards <|1.00|>; forced <|2.00|> *)
        [4.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* pos 8 -> step 6: eot *)
        zeroRow (), zeroRow (), zeroRow ()
      ]
      val tsModel = SW.buildSyntheticModel {
        config = cfg,
        vocab = vocab,
        weights = [
          ("model.decoder.embed_positions.weight",
            Tensor.fromList TensorDtype.f32 ([12, d], List.map r32 (List.concat pos))),
          ("proj_out.weight",
            Tensor.fromList TensorDtype.f32 ([12, d], List.map r32 (List.concat proj)))
        ]
      }
      val audio = mkSineAudio (440.0, 0.1, 16000)
      val tr = SW.transcribe tsModel {
        language = SOME "en", task = SW.Transcribe, beamWidth = 1,
        temperature = 0.0, maxDecodeTokens = 10, timestamps = true
      } audio
      val segs = ST.segments tr

      (* No-EOT, empty-prompt model: token 0 must NOT be hijacked as EOT, and maxSteps must fit nTextCtx *)
      val noEotCfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = d, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 4, nTextState = d, nTextHead = 2, nTextLayer = 1, nVocab = 2
      }
      val noEotModel = SW.buildSyntheticModel {
        config = noEotCfg,
        vocab = Vector.fromList ["hello", "world"],
        weights = []
      }
      val trNoEot = SW.transcribe noEotModel {
        language = NONE, task = SW.Transcribe, beamWidth = 1,
        temperature = 0.0, maxDecodeTokens = 10, timestamps = false
      } audio
    in
      check ("ApplyTimestampRules enforces opening ts, pairing, monotonicity & special suppression",
        case segs of
          [s0, s1] =>
            approx (#startSec s0, 0.0, 1.0e~5)
            andalso approx (#endSec s0, 2.0, 1.0e~5)
            andalso #text s0 = "hello"
            andalso approx (#startSec s1, 2.0, 1.0e~5)
            andalso approx (#endSec s1, 2.0, 1.0e~5)
            andalso #text s1 = "world"
        | _ => false);
      check ("no-EOT empty-prompt vocab does not hijack token 0 or overflow nTextCtx",
        ST.fullText trNoEot = "hellohellohellohello")
    end

  (* ---- Audit Regression Tests: NaN/Inf Logits, Tiny Temp & Beam Length Normalization ---- *)

  fun testNanLogitsAndBeamLengthNorm () =
    let
      val d = 8
      val nan32 = r32 (0.0 / 0.0)
      val audio = mkSineAudio (440.0, 0.1, 16000)
      fun zeroRow () = List.tabulate (d, fn _ => 0.0)

      (* 1. Partial NaN logits: NaN in <|fr|> and "hello" rows must not crash or beat finite rows *)
      val vocab = Vector.fromList [
        "<|endoftext|>",         (* 0 *)
        "<|startoftranscript|>", (* 1 *)
        "<|en|>",                (* 2 *)
        "<|fr|>",                (* 3 *)
        "<|transcribe|>",        (* 4 *)
        "<|notimestamps|>",      (* 5 *)
        "hello",                 (* 6 *)
        "alpha"                  (* 7 *)
      ]
      val cfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = d, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 8, nTextState = d, nTextHead = 2, nTextLayer = 1, nVocab = 8
      }
      val partialNanProj = Tensor.fromList TensorDtype.f32 ([8, d], [
        r32 0.0, r32 0.0, r32 0.0, r32 4.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 0: eot *)
        r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 1: sot *)
        r32 4.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 2: en (finite) *)
        nan32,   r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 3: fr (NaN!) *)
        r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 4 *)
        r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 5 *)
        nan32,   r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, (* 6: hello (NaN!) *)
        r32 0.0, r32 4.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0, r32 0.0  (* 7: alpha (finite) *)
      ])
      val partialNanPos = Tensor.fromList TensorDtype.f32 ([8, d], List.map r32 (List.concat [
        [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 0: sot -> en *)
        zeroRow (), zeroRow (),
        [0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 3: notimestamps -> alpha *)
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0], (* 4: alpha -> eot *)
        zeroRow (), zeroRow (), zeroRow ()
      ]))
      val partialNanModel = SW.buildSyntheticModel {
        config = cfg, vocab = vocab,
        weights = [
          ("model.decoder.embed_positions.weight", partialNanPos),
          ("proj_out.weight", partialNanProj)
        ]
      }
      val langPartialNan = SW.detectLanguage partialNanModel audio
      val trPartialNanGreedy = SW.transcribe partialNanModel {
        language = SOME "en", task = SW.Transcribe, beamWidth = 1,
        temperature = 1.0e~12, maxDecodeTokens = 4, timestamps = false
      } audio
      val trPartialNanBeam = SW.transcribe partialNanModel {
        language = SOME "en", task = SW.Transcribe, beamWidth = 2,
        temperature = 1.0e~12, maxDecodeTokens = 4, timestamps = false
      } audio

      (* 2. All-NaN logits model: must raise SpeechError.Decode, never IEEEReal.Unordered *)
      val allNanModel = SW.buildSyntheticModel {
        config = cfg, vocab = vocab,
        weights = [
          ("model.decoder.layer_norm.weight", Tensor.full TensorDtype.f32 ([d], nan32))
        ]
      }

      (* 3. Beam search length normalization: confident 4-token utterance beats premature [EOT] *)
      val lenNormVocab = Vector.fromList [
        "<|endoftext|>",         (* 0 *)
        "<|startoftranscript|>", (* 1 *)
        "<|transcribe|>",        (* 2 *)
        "<|notimestamps|>",      (* 3 *)
        "alpha",                 (* 4 *)
        "beta",                  (* 5 *)
        "gamma",                 (* 6 *)
        "delta"                  (* 7 *)
      ]
      val lenNormProj = [
        [1.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],   (* 0: eot *)
        zeroRow (), zeroRow (), zeroRow (),
        [0.0, 1.85, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],  (* 4: alpha *)
        [0.0, 0.0, 0.85, 0.0, 0.0, 0.0, 0.0, 0.0],  (* 5: beta *)
        [0.0, 0.0, 0.0, 0.85, 0.0, 0.0, 0.0, 0.0],  (* 6: gamma *)
        [0.0, 0.0, 0.0, 0.0, 0.85, 0.0, 0.0, 0.0]   (* 7: delta *)
      ]
      val lenNormPos = [
        zeroRow (), zeroRow (),
        [1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],   (* pos 2 -> step 0 *)
        [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0],   (* pos 3 -> step 1 *)
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0],   (* pos 4 -> step 2 *)
        [0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0],   (* pos 5 -> step 3 *)
        [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],   (* pos 6 -> step 4 *)
        zeroRow ()
      ]
      val lenNormModel = SW.buildSyntheticModel {
        config = cfg, vocab = lenNormVocab,
        weights = [
          ("model.decoder.embed_positions.weight",
            Tensor.fromList TensorDtype.f32 ([8, d], List.map r32 (List.concat lenNormPos))),
          ("proj_out.weight",
            Tensor.fromList TensorDtype.f32 ([8, d], List.map r32 (List.concat lenNormProj)))
        ]
      }
      val trLenNorm = SW.transcribe lenNormModel {
        language = NONE, task = SW.Transcribe, beamWidth = 2,
        temperature = 1.0, maxDecodeTokens = 6, timestamps = false
      } audio

      (* Tiny nTextCtx where promptLen > nTextCtx *)
      val tinyCtxCfg : SW.config = {
        nMels = 80, nAudioCtx = 4, nAudioState = d, nAudioHead = 2, nAudioLayer = 1,
        nTextCtx = 2, nTextState = d, nTextHead = 2, nTextLayer = 1, nVocab = 8
      }
      val tinyCtxModel = SW.buildSyntheticModel {config = tinyCtxCfg, vocab = vocab, weights = []}
    in
      check ("partial NaN logits ignored in detectLanguage",
        #language langPartialNan = "en" andalso approx (#probability langPartialNan, 1.0, 1.0e~5));
      check ("partial NaN logits + tiny temp (1e-12) decode cleanly in greedy & beam",
        ST.fullText trPartialNanGreedy = "alpha" andalso ST.fullText trPartialNanBeam = "alpha");
      raises ("all-NaN logits rejected with Decode in detectLanguage", isCat SE.Decode, fn () =>
        SW.detectLanguage allNanModel audio);
      raises ("all-NaN logits rejected with Decode in greedy transcribe", isCat SE.Decode, fn () =>
        SW.transcribe allNanModel {
          language = SOME "en", task = SW.Transcribe, beamWidth = 1,
          temperature = 0.0, maxDecodeTokens = 4, timestamps = false
        } audio);
      raises ("all-NaN logits rejected with Decode in beam transcribe", isCat SE.Decode, fn () =>
        SW.transcribe allNanModel {
          language = SOME "en", task = SW.Transcribe, beamWidth = 2,
          temperature = 1.0, maxDecodeTokens = 4, timestamps = false
        } audio);
      check ("beam length normalization selects confident multi-token sequence over premature EOT",
        ST.fullText trLenNorm = "alphabetagammadelta");
      raises ("promptLen > nTextCtx rejected cleanly with Decode", isCat SE.Decode, fn () =>
        SW.transcribe tinyCtxModel {
          language = SOME "en", task = SW.Transcribe, beamWidth = 1,
          temperature = 0.0, maxDecodeTokens = 4, timestamps = false
        } audio);
      raises ("NaN temperature rejected with Decode", isCat SE.Decode, fn () =>
        SW.transcribe partialNanModel {
          language = SOME "en", task = SW.Transcribe, beamWidth = 1,
          temperature = 0.0 / 0.0, maxDecodeTokens = 4, timestamps = false
        } audio);
      raises ("unknown language code rejected with Decode", isCat SE.Decode, fn () =>
        SW.transcribe partialNanModel {
          language = SOME "zz", task = SW.Transcribe, beamWidth = 1,
          temperature = 0.0, maxDecodeTokens = 4, timestamps = false
        } audio)
    end

  (* ---- Audit Regression Tests: Loader Security, Config Bombs & Extra-Vocab Tolerance ---- *)

  fun testLoaderHardeningAndConfigBombs () =
    let
      (* 1. SpeechLimits.unlimited must not raise Overflow in toNnLimits *)
      val (gguf3, _, _, _, _, _) = buildGgufPayload 3
      val mUnlim = SW.loadGgufWithLimits SL.unlimited gguf3

      (* 2. Zero-tensor GGUF config bomb (nAudioLayer = 100000, d = 1024) *)
      val ggufCfgBomb = ByteBuf.new 256
      val () = (
        ByteBuf.pushString (ggufCfgBomb, "GGUF");
        ByteBuf.pushU32LE (ggufCfgBomb, 0w3);
        ByteBuf.pushU64LE (ggufCfgBomb, IntInf.fromInt 0);
        ByteBuf.pushU64LE (ggufCfgBomb, IntInf.fromInt 4);
        pushGgufKvU32 (ggufCfgBomb, "whisper.encoder.embedding_length", 1024);
        pushGgufKvU32 (ggufCfgBomb, "whisper.encoder.block_count", 100000);
        pushGgufKvU32 (ggufCfgBomb, "whisper.encoder.attention.head_count", 8);
        pushGgufKvU32 (ggufCfgBomb, "whisper.vocab_size", 4)
      )

      (* 3. Legacy GGML hparam layer bomb (rejected BEFORE reading filters/vocab/tensors) *)
      val ggmlCfgBomb = ByteBuf.new 128
      val () = (
        ByteBuf.pushString (ggmlCfgBomb, "lmgg");
        List.app (fn v => ByteBuf.pushU32LE (ggmlCfgBomb, Word32.fromInt v))
          [4, 4, 1024, 8, 100000, 8, 1024, 8, 1, 80, 0]
      )

      (* 4. Legacy GGML with whisper.cpp 2-D [d, 1] conv1.bias shape *)
      val ggmlConvBias2d = ByteBuf.new 256
      val () = (
        ByteBuf.pushString (ggmlConvBias2d, "lmgg");
        List.app (fn v => ByteBuf.pushU32LE (ggmlConvBias2d, Word32.fromInt v))
          [4, 4, 8, 2, 1, 8, 8, 2, 1, 80, 0];
        ByteBuf.pushU32LE (ggmlConvBias2d, 0w1);
        ByteBuf.pushU32LE (ggmlConvBias2d, 0w1);
        ByteBuf.pushF32LE (ggmlConvBias2d, 1.0);
        ByteBuf.pushU32LE (ggmlConvBias2d, 0w4);
        List.app (fn s => (
          ByteBuf.pushU32LE (ggmlConvBias2d, Word32.fromInt (String.size s));
          ByteBuf.pushString (ggmlConvBias2d, s)
        )) ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "ok"];
        let val tName = "encoder.conv1.bias"
        in
          ByteBuf.pushU32LE (ggmlConvBias2d, 0w2);
          ByteBuf.pushU32LE (ggmlConvBias2d, Word32.fromInt (String.size tName));
          ByteBuf.pushU32LE (ggmlConvBias2d, 0w0); (* F32 *)
          ByteBuf.pushU32LE (ggmlConvBias2d, 0w1); (* ne[0] = 1 *)
          ByteBuf.pushU32LE (ggmlConvBias2d, 0w8); (* ne[1] = 8 -> C-order [8, 1] *)
          ByteBuf.pushString (ggmlConvBias2d, tName);
          ByteBuf.pushBytes (ggmlConvBias2d, encodeF32Block [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8])
        end
      )
      val mConvBias2d = SW.loadGgufWithLimits SL.strict (ByteBuf.toVector ggmlConvBias2d)

      (* 5. SafeTensors config bombs & extra vocab padding (vocab_size > tokenizer vocab) *)
      val d = 8
      val stTokJson =
        "{\"version\":\"1.0\",\"added_tokens\":["
        ^ "{\"id\":0,\"content\":\"<|endoftext|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":1,\"content\":\"<|startoftranscript|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":2,\"content\":\"<|transcribe|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},"
        ^ "{\"id\":3,\"content\":\"<|notimestamps|>\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true}"
        ^ "],\"normalizer\":null,\"pre_tokenizer\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":false},"
        ^ "\"post_processor\":null,\"decoder\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":false},"
        ^ "\"model\":{\"type\":\"BPE\",\"unk_token\":\"<|endoftext|>\",\"vocab\":{"
        ^ "\"<|endoftext|>\":0,\"<|startoftranscript|>\":1,\"<|transcribe|>\":2,\"<|notimestamps|>\":3,"
        ^ "\"hi\":4},\"merges\":[]}}"
      (* Make proj_out strongly favor padding token id 6 (beyond tokenizer vocab 0..4) then hi (4) then eot (0) *)
      val extraProj = Tensor.fromList TensorDtype.f32 ([8, d], List.map r32 (List.concat [
        [0.0, 0.0, 8.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 0: eot *)
        List.tabulate (d, fn _ => 0.0),
        List.tabulate (d, fn _ => 0.0),
        List.tabulate (d, fn _ => 0.0),
        [0.0, 8.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 4: hi *)
        List.tabulate (d, fn _ => 0.0),
        [8.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* 6: <extra6> *)
        List.tabulate (d, fn _ => 0.0)
      ]))
      val extraPos = Tensor.fromList TensorDtype.f32 ([8, d], List.map r32 (List.concat [
        List.tabulate (d, fn _ => 0.0),
        List.tabulate (d, fn _ => 0.0),
        [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* pos 2 -> id 6 (<extra6>) *)
        [0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* pos 3 -> id 4 ("hi") *)
        [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0], (* pos 4 -> id 0 (eot) *)
        List.tabulate (d, fn _ => 0.0),
        List.tabulate (d, fn _ => 0.0),
        List.tabulate (d, fn _ => 0.0)
      ]))
      val stWeightsExtra = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("model.decoder.embed_tokens.weight", DynTensor.pack (Tensor.zeros TensorDtype.f32 [8, d])),
          ("model.decoder.embed_positions.weight", DynTensor.pack extraPos),
          ("proj_out.weight", DynTensor.pack extraProj)
        ]
      }
      val stCfgExtra =
        "{\"num_mel_bins\":80,\"max_source_positions\":4,\"d_model\":8,"
        ^ "\"encoder_attention_heads\":2,\"encoder_layers\":1,"
        ^ "\"max_target_positions\":8,\"decoder_attention_heads\":2,"
        ^ "\"decoder_layers\":1,\"vocab_size\":8}"
      val mStExtra = SW.loadSafetensorsWithLimits SL.strict {
        weightsBytes = stWeightsExtra, configJson = stCfgExtra, tokenizerJson = stTokJson
      }
      val trExtra = SW.transcribe mStExtra {
        language = NONE, task = SW.Transcribe, beamWidth = 1,
        temperature = 0.0, maxDecodeTokens = 4, timestamps = false
      } (mkSineAudio (440.0, 0.1, 16000))

      val stMinWeights = TensorSafetensors.encode {metadata = [], tensors = []}
      val stCfgBomb =
        "{\"num_mel_bins\":80,\"max_source_positions\":4,\"d_model\":1024,"
        ^ "\"encoder_attention_heads\":8,\"encoder_layers\":100000,"
        ^ "\"max_target_positions\":8,\"decoder_attention_heads\":8,"
        ^ "\"decoder_layers\":1,\"vocab_size\":5}"
      val stCfgHugeInt =
        "{\"d_model\":999999999999999999,\"vocab_size\":5}"
    in
      check ("loadGgufWithLimits SpeechLimits.unlimited succeeds without Overflow",
        SW.modelVocabSize mUnlim = 4);
      raises ("zero-tensor GGUF config layer bomb rejected with LimitExceeded", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector ggufCfgBomb));
      raises ("legacy GGML hparam layer bomb rejected with LimitExceeded", isCat SE.LimitExceeded, fn () =>
        SW.loadGgufWithLimits SL.strict (ByteBuf.toVector ggmlCfgBomb));
      check ("legacy GGML 2-D [d, 1] conv1.bias loads cleanly",
        SW.modelVocabSize mConvBias2d = 4);
      raises ("safetensors non-object config.json rejected with ModelFormat", isCat SE.ModelFormat, fn () =>
        SW.loadSafetensorsWithLimits SL.strict {
          weightsBytes = stMinWeights, configJson = "[]", tokenizerJson = stTokJson
        });
      raises ("safetensors huge integer config.json rejected with LimitExceeded", isCat SE.LimitExceeded, fn () =>
        SW.loadSafetensorsWithLimits SL.strict {
          weightsBytes = stMinWeights, configJson = stCfgHugeInt, tokenizerJson = stTokJson
        });
      raises ("safetensors config layer bomb rejected with LimitExceeded", isCat SE.LimitExceeded, fn () =>
        SW.loadSafetensorsWithLimits SL.strict {
          weightsBytes = stMinWeights, configJson = stCfgBomb, tokenizerJson = stTokJson
        });
      check ("safetensors extra padding vocab ID decoded without uncaught NlpError",
        ST.fullText trExtra = "hi")
    end

  val tests =
    Test.describe "nn/whisper/whisper"
      [Test.it "gguf-v2-v3-and-dequant" testGgufV2V3AndDequant,
       Test.it "k-quant-support-b23" testKQuantSupportB23,
       Test.it "legacy-ggml" testLegacyGgml,
       Test.it "safetensors-loading" testSafetensorsLoading,
       Test.it "mini-whisper-forward-decode-beam" testMiniWhisperForwardDecodeAndBeam,
       Test.it "asr-backend-hook" testBackendHook,
       Test.it "bombs-and-errors" testBombsAndErrors,
       Test.it "whisper-gguf-quant-bounds" propWhisperGgufQuantBounds,
       Test.it "audio-edge-cases-and-sinusoids" testAudioEdgeCasesAndSinusoids,
       Test.it "timestamp-rules-and-suppression" testTimestampRulesAndSuppression,
       Test.it "nan-logits-and-beam-length-norm" testNanLogitsAndBeamLengthNorm,
       Test.it "loader-hardening-and-config-bombs" testLoaderHardeningAndConfigBombs]
end

structure NnWhisperMain = Main (struct val name = "nn/whisper/whisper" val tests = NnWhisperTests.tests end)
val () = NnWhisperMain.main ()
