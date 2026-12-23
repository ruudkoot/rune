(* Standalone Rune-only example:
   Constructs tiny Llama-3, Gemma-2, and Mixtral-MoE weights, serializes:
   - Llama-3 (Q8_0 + Q4_K) and Mixtral-MoE (Q8_0) as GGUF v3 with embedded
     BPE NnTokenizer,
   - Gemma-2 as HuggingFace .safetensors + config.json + tokenizer.json,
   loads all three via LlmRuntime, and runs deterministic KV-cached streaming
   text generation with topP, minP, and mirostatV2 samplers. *)
structure LlmGgufSafetensorsExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure Q = GgufQuant
  structure G = Gguf

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("llm_gguf_safetensors failed: " ^ msg)

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun rmRec p =
        if (OS.FileSys.isDir p handle OS.SysErr _ => false) then
          let
            val ds = OS.FileSys.openDir p
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => ()
              | SOME nm =>
                  (if nm <> "." andalso nm <> ".." then rmRec (OS.Path.concat (p, nm)) else ();
                   lp ())
            val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
            val () = OS.FileSys.closeDir ds
          in
            OS.FileSys.rmDir p
          end
        else
          (OS.FileSys.remove p handle OS.SysErr _ => ())
      fun cleanup () = rmRec base handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | "--out" :: _ :: rest => parseArgs rest
    | arg :: rest =>
        if String.isPrefix "--out=" arg then parseArgs rest
        else raise Fail ("unknown argument: " ^ arg)

  (* 32-token byte-level BPE vocabulary covering BOS/EOS, GPT-2 space "Ġ", a..z, ".", "!", "," *)
  val vocabTokens : string list =
    ["<|begin_of_text|>", "<|end_of_text|>", "\196\160"]
    @ List.tabulate (26, fn i => String.str (Char.chr (Char.ord #"a" + i)))
    @ [".", "!", ","]

  val vocabMerges : string list =
    ["h e", "l l", "he ll", "r u", "n e"]

  fun randF32 (seed : Word64.word, shape : int list, std : real) : T.f32 =
    let
      val (t, _) = Tensor.randNormal {mean = 0.0, std = std} shape (Random.fromSeed seed)
    in
      Tensor.cast D.f32 t
    end

  fun onesF32 (shape : int list) : T.f32 =
    Tensor.ones D.f32 shape

  fun ggufTokMetadata () : (string * G.kv_value) list =
    [("tokenizer.ggml.model", G.KvString "gpt2"),
     ("tokenizer.ggml.pre", G.KvString "llama3"),
     ("tokenizer.ggml.tokens",
      G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString vocabTokens}),
     ("tokenizer.ggml.token_type",
      G.KvArray {elemType = G.KvTypeInt32,
                 items = List.tabulate (List.length vocabTokens, fn i =>
                   G.KvInt32 (Int32.fromInt (if i < 2 then 3 else 1)))}),
     ("tokenizer.ggml.merges",
      G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString vocabMerges}),
     ("tokenizer.ggml.bos_token_id", G.KvUInt32 0w0),
     ("tokenizer.ggml.eos_token_id", G.KvUInt32 0w1),
     ("tokenizer.ggml.add_bos_token", G.KvBool true)]

  fun writeHfTokenizerJson (path : string) : unit =
    let
      val (_, vocabObj) =
        List.foldl (fn (tok, (idx, acc)) =>
          (idx + 1, (tok, Json.int idx) :: acc)) (0, []) vocabTokens
      val root = Json.Object [
        ("version", Json.String "1.0"),
        ("normalizer", Json.Null),
        ("pre_tokenizer", Json.Object [
          ("type", Json.String "ByteLevel"),
          ("add_prefix_space", Json.Bool false)
        ]),
        ("added_tokens", Json.Array [
          Json.Object [("id", Json.int 0), ("content", Json.String "<|begin_of_text|>"), ("special", Json.Bool true)],
          Json.Object [("id", Json.int 1), ("content", Json.String "<|end_of_text|>"), ("special", Json.Bool true)]
        ]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object (List.rev vocabObj)),
          ("merges", Json.Array (List.map Json.String vocabMerges))
        ])
      ]
      val os = TextIO.openOut path
    in
      TextIO.output (os, Json.encode root ^ "\n");
      TextIO.closeOut os
    end

  fun runLlama3Gguf (tmpDir : string) : unit =
    let
      val _ = print "=== 1. Tiny Llama-3 (.gguf Q8_0 + Q4_K, embedded BPE, topP + Q8_0 KV-cache) ===\n"
      val path = OS.Path.concat (tmpDir, "llama3_tiny.gguf")
      val meta = [
        ("general.architecture", G.KvString "llama"),
        ("general.name", G.KvString "tiny-llama3"),
        ("llama.vocab_size", G.KvUInt32 0w32),
        ("llama.embedding_length", G.KvUInt32 0w32),
        ("llama.feed_forward_length", G.KvUInt32 0w256),
        ("llama.block_count", G.KvUInt32 0w1),
        ("llama.attention.head_count", G.KvUInt32 0w4),
        ("llama.attention.head_count_kv", G.KvUInt32 0w2),
        ("llama.attention.key_length", G.KvUInt32 0w8),
        ("llama.context_length", G.KvUInt32 0w32),
        ("llama.rope.freq_base", G.KvFloat32 (Real32.fromLarge IEEEReal.TO_NEAREST 500000.0)),
        ("llama.attention.layer_norm_rms_epsilon", G.KvFloat32 (Real32.fromLarge IEEEReal.TO_NEAREST 1.0e~5))
      ] @ ggufTokMetadata ()

      val weights = [
        ("token_embd.weight", Q.quantize Q.Q8_0 (randF32 (0w101, [32, 32], 0.2))),
        ("blk.0.attn_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("blk.0.attn_q.weight", Q.quantize Q.Q8_0 (randF32 (0w102, [32, 32], 0.1))),
        ("blk.0.attn_k.weight", Q.quantize Q.Q8_0 (randF32 (0w103, [16, 32], 0.1))),
        ("blk.0.attn_v.weight", Q.quantize Q.Q8_0 (randF32 (0w104, [16, 32], 0.1))),
        ("blk.0.attn_output.weight", Q.quantize Q.Q8_0 (randF32 (0w105, [32, 32], 0.1))),
        ("blk.0.ffn_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("blk.0.ffn_gate.weight", Q.quantize Q.Q8_0 (randF32 (0w106, [256, 32], 0.1))),
        ("blk.0.ffn_up.weight", Q.quantize Q.Q8_0 (randF32 (0w107, [256, 32], 0.1))),
        ("blk.0.ffn_down.weight", Q.quantize Q.Q4_K (randF32 (0w108, [32, 256], 0.1))),
        ("output_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("output.weight", Q.quantize Q.Q8_0 (randF32 (0w109, [32, 32], 0.2)))
      ]
      val () = G.writeFile (path, {metadata = meta, tensors = weights})

      val lim = NnLimits.defaultLimits
      val model = LlmRuntime.loadGguf lim path
      val tok = Option.valOf (LlmRuntime.tokenizer model)
      val samplerTopP : LlmSampler.config = {
        greedy = false, temperature = 0.8, topK = 0, topP = 0.9,
        minP = 0.0, typicalP = 1.0, mirostatV2 = NONE,
        repetitionPenalty = 1.05, frequencyPenalty = 0.0, presencePenalty = 0.0,
        penaltyLastN = 16, logitBias = [(1, ~1.0e6)]
      }
      val streamed = ref []
      val res1 = LlmRuntime.generateText {
        model = model, tokenizer = SOME tok, prompt = "hello rune",
        maxTokens = 6, sampler = samplerTopP,
        kvDtype = LlmKvCache.KvQ8_0, rng = Random.fromSeed 0w77,
        onText = SOME (fn chunk => (streamed := chunk :: !streamed; true))
      }
      val res2 = LlmRuntime.generateText {
        model = model, tokenizer = SOME tok, prompt = "hello rune",
        maxTokens = 6, sampler = samplerTopP,
        kvDtype = LlmKvCache.KvQ8_0, rng = Random.fromSeed 0w77,
        onText = NONE
      }
      val streamedText = String.concat (List.rev (!streamed))
      val _ = print ("  Llama-3 generated (" ^ Int.toString (#generatedTokens (#stats res1))
                     ^ " tokens): \"" ^ #text res1 ^ "\"\n")
    in
      need (#tokens res1 = #tokens res2, "Llama-3 generation must be deterministic");
      need (streamedText = #text res1, "Llama-3 streaming callback mismatch");
      need (#generatedTokens (#stats res1) = 6, "expected 6 Llama-3 generated tokens")
    end

  fun runGemma2Safetensors (tmpDir : string) : unit =
    let
      val _ = print "=== 2. Tiny Gemma-2 (HF .safetensors + config.json + tokenizer.json, minP + F16 KV-cache) ===\n"
      val dir = OS.Path.concat (tmpDir, "gemma2_hf")
      val () = OS.FileSys.mkDir dir
      val cfgJson = Json.Object [
        ("model_type", Json.String "gemma2"),
        ("vocab_size", Json.int 32),
        ("hidden_size", Json.int 32),
        ("intermediate_size", Json.int 64),
        ("num_hidden_layers", Json.int 2),
        ("num_attention_heads", Json.int 4),
        ("num_key_value_heads", Json.int 2),
        ("head_dim", Json.int 8),
        ("max_position_embeddings", Json.int 32),
        ("rms_norm_eps", Json.Number "1.0e-6"),
        ("rope_theta", Json.Number "10000.0"),
        ("sliding_window", Json.int 16),
        ("attn_logit_softcapping", Json.Number "50.0"),
        ("final_logit_softcapping", Json.Number "30.0"),
        ("tie_word_embeddings", Json.Bool true),
        ("bos_token_id", Json.int 0),
        ("eos_token_id", Json.int 1)
      ]
      val osCfg = TextIO.openOut (OS.Path.concat (dir, "config.json"))
      val () = (TextIO.output (osCfg, Json.encode cfgJson ^ "\n"); TextIO.closeOut osCfg)
      val () = writeHfTokenizerJson (OS.Path.concat (dir, "tokenizer.json"))

      fun layerTensors (l : int, s : Word64.word) =
        let val p = "model.layers." ^ Int.toString l ^ "."
        in [
          (p ^ "input_layernorm.weight", DynTensor.F32 (Tensor.zeros D.f32 [32])),
          (p ^ "post_attention_layernorm.weight", DynTensor.F32 (Tensor.zeros D.f32 [32])),
          (p ^ "pre_feedforward_layernorm.weight", DynTensor.F32 (Tensor.zeros D.f32 [32])),
          (p ^ "post_feedforward_layernorm.weight", DynTensor.F32 (Tensor.zeros D.f32 [32])),
          (p ^ "self_attn.q_proj.weight", DynTensor.F32 (randF32 (s + 0w1, [32, 32], 0.1))),
          (p ^ "self_attn.k_proj.weight", DynTensor.F32 (randF32 (s + 0w2, [16, 32], 0.1))),
          (p ^ "self_attn.v_proj.weight", DynTensor.F32 (randF32 (s + 0w3, [16, 32], 0.1))),
          (p ^ "self_attn.o_proj.weight", DynTensor.F32 (randF32 (s + 0w4, [32, 32], 0.1))),
          (p ^ "mlp.gate_proj.weight", DynTensor.F32 (randF32 (s + 0w5, [64, 32], 0.1))),
          (p ^ "mlp.up_proj.weight", DynTensor.F32 (randF32 (s + 0w6, [64, 32], 0.1))),
          (p ^ "mlp.down_proj.weight", DynTensor.F32 (randF32 (s + 0w7, [32, 64], 0.1)))
        ] end

      val stTensors =
        [("model.embed_tokens.weight", DynTensor.F32 (randF32 (0w200, [32, 32], 0.15))),
         ("model.norm.weight", DynTensor.F32 (Tensor.zeros D.f32 [32]))]
        @ layerTensors (0, 0w210)
        @ layerTensors (1, 0w220)
      val () = TensorSafetensors.writeFile (OS.Path.concat (dir, "model.safetensors"), {
        metadata = [("format", "pt")],
        tensors = stTensors
      })

      val lim = NnLimits.defaultLimits
      val model = LlmRuntime.loadSafetensorsDir lim dir
      val samplerMinP : LlmSampler.config = {
        greedy = false, temperature = 0.7, topK = 0, topP = 1.0,
        minP = 0.05, typicalP = 1.0, mirostatV2 = NONE,
        repetitionPenalty = 1.0, frequencyPenalty = 0.1, presencePenalty = 0.0,
        penaltyLastN = 16, logitBias = [(1, ~1.0e6)]
      }
      val res1 = LlmRuntime.generateText {
        model = model, tokenizer = NONE, prompt = "rune ai",
        maxTokens = 6, sampler = samplerMinP,
        kvDtype = LlmKvCache.KvF16, rng = Random.fromSeed 0w88, onText = NONE
      }
      val res2 = LlmRuntime.generateText {
        model = model, tokenizer = NONE, prompt = "rune ai",
        maxTokens = 6, sampler = samplerMinP,
        kvDtype = LlmKvCache.KvF16, rng = Random.fromSeed 0w88, onText = NONE
      }
      val _ = print ("  Gemma-2 generated (" ^ Int.toString (#generatedTokens (#stats res1))
                     ^ " tokens): \"" ^ #text res1 ^ "\"\n")
    in
      need (#tokens res1 = #tokens res2, "Gemma-2 generation must be deterministic");
      need (#generatedTokens (#stats res1) = 6, "expected 6 Gemma-2 generated tokens")
    end

  fun runMixtralMoeGguf (tmpDir : string) : unit =
    let
      val _ = print "=== 3. Tiny Mixtral-MoE (.gguf Q8_0, 4 experts top-2, mirostatV2) ===\n"
      val path = OS.Path.concat (tmpDir, "mixtral_tiny.gguf")
      val meta = [
        ("general.architecture", G.KvString "llama"),
        ("general.name", G.KvString "tiny-mixtral-moe"),
        ("llama.vocab_size", G.KvUInt32 0w32),
        ("llama.embedding_length", G.KvUInt32 0w32),
        ("llama.feed_forward_length", G.KvUInt32 0w64),
        ("llama.block_count", G.KvUInt32 0w1),
        ("llama.attention.head_count", G.KvUInt32 0w4),
        ("llama.attention.head_count_kv", G.KvUInt32 0w2),
        ("llama.attention.key_length", G.KvUInt32 0w8),
        ("llama.context_length", G.KvUInt32 0w32),
        ("llama.expert_count", G.KvUInt32 0w4),
        ("llama.expert_used_count", G.KvUInt32 0w2),
        ("llama.norm_topk_prob", G.KvBool true)
      ] @ ggufTokMetadata ()

      fun expertWeights e =
        let
          val es = Int.toString e
          val sd = Word64.fromInt (320 + e * 10)
        in [
          ("blk.0.ffn_gate." ^ es ^ ".weight", Q.quantize Q.Q8_0 (randF32 (sd + 0w1, [64, 32], 0.1))),
          ("blk.0.ffn_up." ^ es ^ ".weight", Q.quantize Q.Q8_0 (randF32 (sd + 0w2, [64, 32], 0.1))),
          ("blk.0.ffn_down." ^ es ^ ".weight", Q.quantize Q.Q8_0 (randF32 (sd + 0w3, [32, 64], 0.1)))
        ] end

      val weights = [
        ("token_embd.weight", Q.quantize Q.Q8_0 (randF32 (0w301, [32, 32], 0.2))),
        ("blk.0.attn_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("blk.0.attn_q.weight", Q.quantize Q.Q8_0 (randF32 (0w302, [32, 32], 0.1))),
        ("blk.0.attn_k.weight", Q.quantize Q.Q8_0 (randF32 (0w303, [16, 32], 0.1))),
        ("blk.0.attn_v.weight", Q.quantize Q.Q8_0 (randF32 (0w304, [16, 32], 0.1))),
        ("blk.0.attn_output.weight", Q.quantize Q.Q8_0 (randF32 (0w305, [32, 32], 0.1))),
        ("blk.0.ffn_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("blk.0.ffn_gate_inp.weight", Q.quantize Q.F32 (randF32 (0w306, [4, 32], 0.2))),
        ("output_norm.weight", Q.quantize Q.F32 (onesF32 [32])),
        ("output.weight", Q.quantize Q.Q8_0 (randF32 (0w307, [32, 32], 0.2)))
      ] @ expertWeights 0 @ expertWeights 1 @ expertWeights 2 @ expertWeights 3

      val () = G.writeFile (path, {metadata = meta, tensors = weights})
      val lim = NnLimits.defaultLimits
      val model = LlmRuntime.loadGguf lim path
      val samplerMiro : LlmSampler.config = {
        greedy = false, temperature = 0.8, topK = 0, topP = 1.0,
        minP = 0.0, typicalP = 1.0, mirostatV2 = SOME {tau = 3.0, eta = 0.1},
        repetitionPenalty = 1.0, frequencyPenalty = 0.0, presencePenalty = 0.0,
        penaltyLastN = 16, logitBias = [(1, ~1.0e6)]
      }
      val res = LlmRuntime.generateText {
        model = model, tokenizer = NONE, prompt = "hello",
        maxTokens = 6, sampler = samplerMiro,
        kvDtype = LlmKvCache.KvF32, rng = Random.fromSeed 0w99, onText = NONE
      }
      val _ = print ("  Mixtral-MoE generated (" ^ Int.toString (#generatedTokens (#stats res))
                     ^ " tokens): \"" ^ #text res ^ "\"\n")
    in
      need (#generatedTokens (#stats res) = 6, "expected 6 Mixtral-MoE generated tokens")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: llm_gguf_safetensors [--out DIR] [-h|--help]\n"
    | Run => (withTempDir (fn d =>
                (runLlama3Gguf d; runGemma2Safetensors d; runMixtralMoeGguf d));
              print "llm_gguf_safetensors OK!\n")
end
